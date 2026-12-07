"""Reproduce an original, continuous spoken fixture without a cloud API.

FFmpeg with libflite is needed only to regenerate this checked-in fixture.
Playback tests use the WAV directly and require no installed speech engine.
"""
from pathlib import Path
import hashlib
import json
import subprocess
import wave

ROOT = Path(__file__).resolve().parent
PARTS = [
    "Watch the wheel turn while its axle moves with it.",
    "Both share the same center and the same rotation.",
    "At the end of one turn, the marks return to their starting positions.",
]


def main() -> None:
    path = ROOT / "continuous_explanation.wav"
    text = " ".join(PARTS)
    subprocess.run([
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i",
        f"flite=text='{text}':voice=slt", "-ac", "1", "-ar", "16000",
        "-c:a", "pcm_s16le", "-bitexact", "-y", str(path),
    ], check=True)
    with wave.open(str(path), "rb") as stream:
        frames = stream.getnframes()
        pcm = stream.readframes(frames)
    with wave.open(str(path), "wb") as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(16000)
        stream.writeframes(pcm)
    (ROOT / "manifest.json").write_text(json.dumps({
        "file": path.name, "text": text, "visual_parts": PARTS,
        "source": "Original LabVolt text, one continuous CMU Flite slt synthesis through FFmpeg",
        "format": "mono PCM16 WAV, 16000 Hz, canonical 44-byte header",
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "duration_seconds": frames / 16000,
        "frame_count": frames,
        "provider_calls": 0,
        "transcript_verification": "unavailable",
        "word_timestamps": "unavailable",
        "limitations": "Recorded synthetic speech exercises scheduling, pauses and PCM clocks; it does not certify cloud-provider diction, transcript or quality.",
    }, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
