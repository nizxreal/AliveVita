#!/usr/bin/env python3
"""
ALIVE / smile Voice Assistant - Tanpa PyAudio
Menggunakan sounddevice (VAD ringan) + Edge-TTS + Schedule Runner.
"""

import os
import re
import time
import asyncio
import io
import wave
import datetime
from collections import deque
import numpy as np
import sounddevice as sd
import speech_recognition as sr
from firebase_client import FirebaseRTDB, describe_sensors
from llm_client import LLMClient
from intent import route_intent, local_answer
from dotenv import load_dotenv

load_dotenv()

SAMPLE_RATE = 16000
CHANNELS = 1
MAX_RECORD_SEC = 20.0
VOICE_ID = os.getenv("TTS_VOICE", "id-ID-GadisNeural")
TTS_RATE = os.getenv("TTS_RATE", "+5%")
TTS_PITCH = os.getenv("TTS_PITCH", "+0Hz")
TALKING_FLAG = "/tmp/smile_talking"
HOLD_FLAG = "/tmp/smile_talk_hold"
LISTENING_FLAG = "/tmp/smile_listening"

_recognizer = sr.Recognizer()
_cached_playback_dev = None
_cached_input_dev = None
_cached_sample_rate = None
_cached_sensor_context = ""


def _set_flag(path, active):
    try:
        if active:
            with open(path, "w") as f:
                f.write("1")
        elif os.path.exists(path):
            os.remove(path)
    except OSError:
        pass


def find_playback_device():
    """Cari ALSA playback device USB, fallback ke 'default'."""
    global _cached_playback_dev
    if _cached_playback_dev:
        return _cached_playback_dev
    try:
        import subprocess
        out = subprocess.check_output(["aplay", "-l"], text=True, stderr=subprocess.DEVNULL)
        for line in out.splitlines():
            m = re.search(r"card (\d+):.*USB.*device (\d+):", line, re.IGNORECASE)
            if m:
                _cached_playback_dev = f"plughw:{m.group(1)},{m.group(2)}"
                return _cached_playback_dev
    except Exception:
        pass
    _cached_playback_dev = "default"
    return _cached_playback_dev


def _set_talking(active: bool):
    try:
        if active:
            with open(TALKING_FLAG, "w") as f:
                f.write("1")
        elif os.path.exists(TALKING_FLAG):
            os.remove(TALKING_FLAG)
    except OSError:
        pass


async def speak(text):
    """Generate suara dengan edge-tts streaming pipe ke ffmpeg -> aplay (minim delay disk I/O)."""
    print("[AI]:", text)
    temp_mp3 = "/tmp/temp_response.mp3"
    temp_wav = "/tmp/temp_response.wav"

    try:
        try:
            import edge_tts  # type: ignore[import-not-found]
            r_fd, w_fd = os.pipe()
            try:
                conv = await asyncio.create_subprocess_exec(
                    "ffmpeg", "-y", "-loglevel", "quiet",
                    "-f", "mp3", "-i", "pipe:0",
                    "-ac", "1", "-ar", "22050", "-f", "wav", "pipe:1",
                    stdin=asyncio.subprocess.PIPE,
                    stdout=w_fd,
                    stderr=asyncio.subprocess.DEVNULL,
                )
                play = await asyncio.create_subprocess_exec(
                    "aplay", "-q", "-D", find_playback_device(), "-",
                    stdin=r_fd,
                    stdout=asyncio.subprocess.DEVNULL,
                    stderr=asyncio.subprocess.DEVNULL,
                )
            finally:
                os.close(w_fd)
                os.close(r_fd)
            _set_talking(True)
            comm = edge_tts.Communicate(text, VOICE_ID, rate=TTS_RATE, pitch=TTS_PITCH)
            stream_gen = comm.stream()
            try:
                async for chunk in stream_gen:
                    if chunk.get("type") == "audio" and conv.stdin is not None:
                        try:
                            conv.stdin.write(chunk["data"])
                            await conv.stdin.drain()
                        except (BrokenPipeError, ConnectionError):
                            break
            finally:
                await stream_gen.aclose()
            if conv.stdin is not None and not conv.stdin.is_closing():
                conv.stdin.close()
            await asyncio.gather(conv.wait(), play.wait(), return_exceptions=True)
            return
        except ImportError:
            proc = await asyncio.create_subprocess_exec(
                "edge-tts", "--text", text, "--voice", VOICE_ID,
                "--rate", TTS_RATE, "--pitch", TTS_PITCH,
                "--write-media", temp_mp3,
                stdout=asyncio.subprocess.DEVNULL,
                stderr=asyncio.subprocess.DEVNULL,
            )
            await proc.wait()

        if os.path.exists(temp_mp3):
            conv = await asyncio.create_subprocess_exec(
                "ffmpeg", "-y", "-i", temp_mp3, "-ac", "1", "-ar", "22050", temp_wav,
                stdout=asyncio.subprocess.DEVNULL,
                stderr=asyncio.subprocess.DEVNULL,
            )
            if await conv.wait() == 0:
                _set_talking(True)
                play = await asyncio.create_subprocess_exec(
                    "aplay", "-q", "-D", find_playback_device(), temp_wav,
                    stdout=asyncio.subprocess.DEVNULL,
                    stderr=asyncio.subprocess.DEVNULL,
                )
                await play.wait()
    except Exception as e:
        print(f"(Gagal putar: {e})")
    finally:
        _set_talking(False)
        for f in (temp_mp3, temp_wav):
            try:
                if os.path.exists(f):
                    os.remove(f)
            except OSError:
                pass


def find_input_device():
    """Cari index device mic USB di sounddevice (di-cache agar cepat)."""
    global _cached_input_dev
    if _cached_input_dev is not None:
        return _cached_input_dev
    try:
        devices = sd.query_devices()
        for idx, dev in enumerate(devices):
            if dev.get("max_input_channels", 0) > 0 and "USB" in dev.get("name", ""):
                _cached_input_dev = idx
                return _cached_input_dev
        def_in = sd.default.device[0]
        _cached_input_dev = def_in if def_in != -1 else None
        return _cached_input_dev
    except Exception:
        return None


def _get_input_sample_rate(mic_idx):
    """Pilih 16kHz jika didukung mic (upload STT 2.75x lebih cepat), fallback 44100."""
    global _cached_sample_rate
    if _cached_sample_rate is not None:
        return _cached_sample_rate
    for sr_rate in (16000, 44100):
        try:
            sd.check_input_settings(device=mic_idx, samplerate=sr_rate, channels=CHANNELS, dtype="int16")
            _cached_sample_rate = sr_rate
            return sr_rate
        except Exception:
            continue
    _cached_sample_rate = 44100
    return _cached_sample_rate


def listen_hold_to_talk():
    """Rekam suara hanya selama tombol mic ditahan (HOLD_FLAG aktif), lalu kirim ke Google STT."""
    try:
        mic_idx = find_input_device()
        if mic_idx is None:
            print("(Mic input belum terdeteksi)")
            time.sleep(0.8)
            return None
        print("[Mendengarkan (tahan tombol mic)...]")
        rate = _get_input_sample_rate(mic_idx)
        chunk_samples = int(rate * 0.1)
        frames = []
        start_time = time.monotonic()

        with sd.InputStream(samplerate=rate, channels=CHANNELS, dtype="int16", device=mic_idx, blocksize=chunk_samples) as stream:
            while os.path.exists(HOLD_FLAG):
                if os.path.exists("/tmp/assistant_mic_muted"):
                    return None
                data, _ = stream.read(chunk_samples)
                frames.append(data.copy())
                if (time.monotonic() - start_time) >= MAX_RECORD_SEC:
                    break

        if len(frames) < 3:
            print("(Rekaman terlalu singkat)")
            return None

        recording = np.concatenate(frames, axis=0)
        wav_io = io.BytesIO()
        with wave.open(wav_io, "wb") as wf:
            wf.setnchannels(CHANNELS)
            wf.setsampwidth(2)
            wf.setframerate(rate)
            wf.writeframes(recording.tobytes())
        wav_io.seek(0)

        with sr.AudioFile(wav_io) as source:
            audio_data = _recognizer.record(source)
            text = _recognizer.recognize_google(audio_data, language="id-ID")
            print("[User]:", text)
            return text.lower()

    except sr.UnknownValueError:
        print("(Tidak terdengar jelas)")
        return None
    except sr.RequestError as e:
        print(f"(Gagal koneksi STT: {e})")
        return None
    except Exception as e:
        print(f"(Error: {e})")
        return None


async def _run_pump_timed(db: FirebaseRTDB, target: str, duration: int):
    is_mist = "mist" in target.lower()
    setter = db.set_mist_pump if is_mist else db.set_water_pump
    try:
        await asyncio.to_thread(setter, True)
        remaining = duration
        while remaining > 0:
            step = min(5, remaining)
            await asyncio.sleep(step)
            remaining -= step
            if remaining > 0 and not await asyncio.to_thread(db.get_master):
                break
    except Exception as e:
        print(f"(Error jadwal pompa ON: {e})")
    finally:
        # Retry matikan pompa agar tidak tertinggal ON saat koneksi sempat putus
        for attempt in range(3):
            try:
                await asyncio.to_thread(setter, False)
                break
            except Exception as e:
                print(f"(Retry matikan pompa {attempt + 1}/3: {e})")
                await asyncio.sleep(2)


async def schedule_loop(db: FirebaseRTDB):
    """Jalankan jadwal penyiraman dari Firebase (/sips/schedules) saat mode AUTO."""
    global _cached_sensor_context
    last_triggered = {}
    while True:
        try:
            sensors = await asyncio.to_thread(db.get_sensors)
            if sensors:
                _cached_sensor_context = describe_sensors(sensors)

            now = datetime.datetime.now()
            hhmm = now.strftime("%H:%M")
            today = now.strftime("%Y-%m-%d")

            is_auto = await asyncio.to_thread(db.get_master)
            if is_auto:
                schedules = await asyncio.to_thread(db.get, "sips/schedules")
                if isinstance(schedules, dict):
                    for sid, item in schedules.items():
                        if not isinstance(item, dict) or not item.get("isEnabled", True):
                            continue
                        freq = str(item.get("frequency", "Setiap Hari"))
                        if freq == "2 Hari Sekali" and (now.date().toordinal() % 2 != 0):
                            continue
                        if item.get("time") == hhmm and last_triggered.get(sid) != f"{today} {hhmm}":
                            last_triggered[sid] = f"{today} {hhmm}"
                            duration = int(item.get("durationSeconds", 10) or 10)
                            target = str(item.get("target", "Water Pump"))
                            print(f"[Jadwal] Menjalankan {item.get('name', sid)} ({target}, {duration}s)")
                            asyncio.create_task(_run_pump_timed(db, target, max(1, min(duration, 120))))
        except Exception as e:
            print(f"(Error schedule_loop: {e})")
        await asyncio.sleep(20)


async def main():
    global _cached_sensor_context
    _set_talking(False)
    _set_flag(LISTENING_FLAG, False)
    _set_flag(HOLD_FLAG, False)
    db = FirebaseRTDB()
    llm = LLMClient()
    switch_delay = 10.0
    last_fill_cmd_ts = 0.0
    last_drain_cmd_ts = 0.0
    print("=" * 60)
    print("ALIVE / smile AI VOICE ASSISTANT (Hold-to-Talk LCD)")
    print("Tahan tombol mic di LCD untuk mulai berbicara.")
    print("=" * 60)

    sched_task = asyncio.create_task(schedule_loop(db))
    await speak("Sistem ALIVE siap. Tahan tombol mic jika perlu bantuan.")

    try:
        while True:
            if os.path.exists("/tmp/assistant_mic_muted") or not os.path.exists(HOLD_FLAG):
                await asyncio.sleep(0.05)
                continue

            _set_flag(LISTENING_FLAG, True)
            try:
                user_input = await asyncio.to_thread(listen_hold_to_talk)
            finally:
                _set_flag(LISTENING_FLAG, False)
            if not user_input:
                continue

            intent = route_intent(user_input)

            if intent["type"] == "exit":
                await speak("Baik, sistem dinonaktifkan. Sampai jumpa!")
                break

            if intent["type"] == "stop_all":
                await asyncio.to_thread(db.stop_all_actuators)
                await speak("Semua pompa, solenoid, dan drainase dihentikan.")

            elif intent["type"] == "master":
                await asyncio.to_thread(db.set_master, intent["auto"])
                await speak("Sistem diubah ke mode otomatis." if intent["auto"] else "Sistem diubah ke mode manual.")

            elif intent["type"] == "actuator":
                if intent["target"] == "water":
                    await asyncio.to_thread(db.set_water_pump, intent["state"])
                    await speak("Pompa air penyiraman dinyalakan." if intent["state"] else "Pompa air penyiraman dimatikan.")
                elif intent["target"] == "fill":
                    wait_s = max(0.0, switch_delay - (time.monotonic() - last_fill_cmd_ts))
                    if last_fill_cmd_ts > 0 and wait_s > 0.2:
                        await speak(f"Menunggu jeda {int(round(wait_s))} detik sebelum mengubah solenoid isi air.")
                        await asyncio.sleep(wait_s)
                    await asyncio.to_thread(db.set_fill_valve, intent["state"])
                    last_fill_cmd_ts = time.monotonic()
                    await speak("Solenoid pengisian air dibuka." if intent["state"] else "Solenoid pengisian air ditutup.")
                else:
                    await asyncio.to_thread(db.set_mist_pump, intent["state"])
                    await speak("Pompa pengkabutan diaktifkan." if intent["state"] else "Pompa pengkabutan dimatikan.")

            elif intent["type"] == "drain":
                cmd = intent["cmd"]
                if cmd in ("open", "close"):
                    wait_s = max(0.0, switch_delay - (time.monotonic() - last_drain_cmd_ts))
                    if last_drain_cmd_ts > 0 and wait_s > 0.2:
                        await speak(f"Menunggu jeda {int(round(wait_s))} detik sebelum mengubah drainase.")
                        await asyncio.sleep(wait_s)
                await asyncio.to_thread(db.set_drain_cmd, cmd)
                if cmd in ("open", "close"):
                    last_drain_cmd_ts = time.monotonic()
                if cmd == "open":
                    await speak("Perintah buka drainase dikirim.")
                elif cmd == "close":
                    await speak("Perintah tutup drainase dikirim.")
                else:
                    await speak("Perintah hentikan drainase dikirim.")

            elif intent["type"] == "sensor":
                sensors = await asyncio.to_thread(db.get_sensors)
                await speak(describe_sensors(sensors))

            else:
                answer = await asyncio.to_thread(local_answer, intent, db)
                if answer:
                    await speak(answer)
                else:
                    sensor_context = _cached_sensor_context
                    if not sensor_context:
                        sensors = await asyncio.to_thread(db.get_sensors)
                        sensor_context = describe_sensors(sensors)
                        _cached_sensor_context = sensor_context
                    response = await asyncio.to_thread(llm.ask, user_input, sensor_context)
                    if response:
                        await speak(response)
                    elif llm.has_keys:
                        await speak("Maaf, koneksi asisten sedang bermasalah. Coba lagi sebentar ya.")
                    else:
                        await speak("Aku bisa ngobrol soal tanaman, sensor, tanah, dan penyiraman. Coba tanya kondisi tanaman ya.")
    finally:
        sched_task.cancel()
        _set_talking(False)
        _set_flag(LISTENING_FLAG, False)
        _set_flag(HOLD_FLAG, False)


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        _set_talking(False)
        print("\nProgram dihentikan.")
