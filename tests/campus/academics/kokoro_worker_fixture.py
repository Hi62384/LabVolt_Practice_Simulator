"""Local IPC recovery fixture: real child process, deterministic PCM, no model."""
import argparse
import json
import os
from pathlib import Path
import struct
import time
import wave


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--spool", type=Path, required=True)
    parser.add_argument("--model")
    parser.add_argument("--voices")
    parser.add_argument("--threads")
    args = parser.parse_args()
    root = args.spool
    while root.exists():
        for request in sorted(root.glob("*.request.json")):
            token = request.name.removesuffix(".request.json")
            data = json.loads(request.read_text())
            request.unlink(missing_ok=True)
            if data["text"] == "Fixture crash.":
                os._exit(17)
            if (root / (token + ".cancel")).exists():
                continue
            with wave.open(str(root / (token + ".wav")), "wb") as output:
                output.setnchannels(1)
                output.setsampwidth(2)
                output.setframerate(24000)
                output.writeframes(struct.pack("<h", 500) * 4800)
            target = root / (token + ".result.json")
            temporary = root / (token + ".temporary")
            temporary.write_text(json.dumps({"ok": True, "synthesis_ms": 1, "audio_ms": 200}))
            os.replace(temporary, target)
        time.sleep(.01)


if __name__ == "__main__":
    main()
