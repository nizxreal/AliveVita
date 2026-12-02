import asyncio
import io
import os
import subprocess
import wave

import numpy as np
import sounddevice as sd

from intent import get_intent, get_sensor_context
from llm_client import GeminiRotator

# Konfig
SAMPLE_RATE = 16000
DURATION = 3
CHANNELS = 1
VOICE_ID = "id-ID-GadisNeural"
TTS_RATE = "+5%"
TTS_PITCH = "+0Hz"

async def speak(text):
    print("[AI]:", text)
    temp_audio = "temp_response.mp3"
    
    proc = await asyncio.create_subprocess_exec(
        "/home/pi/.local/bin/edge-tts", "--text", text, "--voice", VOICE_ID,
        "--rate", TTS_RATE, "--pitch", TTS_PITCH,
        "--write-media", temp_audio,
        stdout=asyncio.subprocess.DEVNULL,
        stderr=asyncio.subprocess.DEVNULL
    )
    await proc.wait()
    
    if os.path.exists(temp_audio):
        try:
            temp_wav = "temp_response.wav"
            subprocess.run(["ffmpeg", "-y", "-i", temp_audio, "-ac", "1", "-ar", "44100", temp_wav],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
            
            # Pasang aplay ke DEFAULT device (system default), bukan device 1 input
            subprocess.run(["aplay", temp_wav],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
        except Exception as e:
            print(f"(Gagal putar: {e})")
        finally:
            for f in [temp_audio, "temp_response.wav"]:
                try:
                    os.remove(f)
                except:
                    pass

def listen_sounddevice():
    print("[Mendengarkan...]")
    try:
        # Release device lock setelah rekam
        recording = sd.rec(
            int(DURATION * SAMPLE_RATE),
            samplerate=SAMPLE_RATE,
            device=1,   # input device Lark M2 (hw:2,0)
            channels=CHANNELS,
            dtype=int16
        )
        sd.wait()
        
        # Segera stop stream dan release device lock
        sd.stop()
        
        volume_level = np.max(np.abs(recording))
        if volume_level < 300:
            print("(Suara terlalu pelan)")
            return None
        
        wav_io = io.BytesIO()
        with wave.open(wav_io, wb) as wf:
            wf.setnchannels(CHANNELS)
            wf.setsampwidth(2)
            wf.setframerate(SAMPLE_RATE)
            wf.writeframes(recording.tobytes())
        
        return wav_io.getvalue()
    except Exception as e:
        print(f"(Error rekam: {e})")
        return None

def process_with_llm(wav_bytes):
    try:
        import speech_recognition as sr
        r = sr.Recognizer()
        
        with io.BytesIO(wav_bytes) as audio_io:
            audio_io.seek(0)
            with sr.AudioFile(audio_io) as source:
                audio_data = r.record(source)
                text = r.recognize_google(audio_data, language="id-ID")
                print("[User]:", text)
                return text
    except sr.UnknownValueError:
        print("(Tidak terdengar jelas)")
        return None
    except Exception as e:
        print(f"(Error STT: {e})")
        return None

async def main():
    print("============================================================")
    print("smile AI VOICE ASSISTANT")
    print("Contoh: status tanaman, nyalakan pompa, keluar")
    print("============================================================")
    
    await speak("Sistem smile siap. Ada yang bisa saya bantu?")
    
    gemini = GeminiRotator()
    
    while True:
        wav = listen_sounddevice()
        if wav is None:
            continue
        
        text = process_with_llm(wav)
        if not text:
            continue
        
        intent = get_intent(text)
        if intent == "keluar":
            await speak("Sampai jumpa!")
            break
        elif intent == "status_tanaman":
            sensor_data = get_sensor_context()
            await speak(sensor_data)
        else:
            sensor_context = get_sensor_context()
            response = gemini.ask(text, sensor_context)
            if response:
                await speak(response)
            else:
                await speak("Maaf, sistem AI sedang sibuk. Coba lagi nanti.")

if __name__ == "__main__":
    asyncio.run(main())
