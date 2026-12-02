import asyncio
import subprocess
import os

async def test():
    text = "Halo, tes suara sistem."
    temp_audio = "temp_test.mp3"
    proc = await asyncio.create_subprocess_exec(
        "edge-tts", "--text", text, "--voice", "id-ID-GadisNeural",
        "--write-media", temp_audio,
        stdout=asyncio.subprocess.DEVNULL,
        stderr=asyncio.subprocess.DEVNULL
    )
    await proc.wait()
    if os.path.exists(temp_audio):
        temp_wav = "temp_test.wav"
        subprocess.run(["ffmpeg", "-y", "-i", temp_audio, "-ac", "1", "-ar", "44100", temp_wav], check=True)
        print("Playing via aplay...")
        subprocess.run(["aplay", "-D", "plughw:2,0", temp_wav], check=True)
        print("Done playing!")

asyncio.run(test())
