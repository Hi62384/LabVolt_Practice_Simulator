"""Experimental offline Kokoro CPU worker. No socket, HTTP or cloud fallback."""
import argparse
import hashlib
import importlib.metadata
import json
import math
import os
from pathlib import Path
import re
import time
import wave

VERSION = "0.6.1"
FULL_MODEL_HASH = "beb0d1848dee9a49da392cc3df26958d46cfa35d321edf434f52949153f0df3a"
MODEL_HASH = "ae315a79b623f244700e4afb9246c46a26066782e049ba174bf3ba433970ee9c"
VOICES_HASH = "bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d"
TOKEN = re.compile(r"^[a-f0-9]{32}$")
VOICE = re.compile(r"^a[fm]_[a-z]+$")
MAX_REQUEST = 24000
MAX_PCM = 16000000


def atomic_json(path, value):
    temp = path.with_name(path.name + ".worker-tmp")
    temp.write_text(json.dumps(value), encoding="utf-8")
    os.replace(temp, path)


def verify_file(path, expected):
    with path.open("rb") as source:
        actual = hashlib.file_digest(source, "sha256").hexdigest()
    if actual != expected:
        raise ValueError("Model or voice asset SHA-256 mismatch")


def read_request(path):
    if path.stat().st_size > MAX_REQUEST:
        raise ValueError("Oversized request")
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError("Invalid request")
    return data


def bounded(value, low, high):
    value = float(value)
    if not math.isfinite(value) or not low <= value <= high:
        raise ValueError("Invalid numeric parameter")
    return value


def validate(data):
    text = data["text"]
    if not isinstance(text, str) or not text.strip() or len(text) > 3200:
        raise ValueError("Invalid text")
    if not VOICE.fullmatch(data["base"]) or not VOICE.fullmatch(data["secondary"]):
        raise ValueError("Invalid voice")
    if data["lang"] != "en-us":
        raise ValueError("Unsupported language")
    bounded(data["mix"], 0, 1)
    bounded(data["speed"], .65, 1.25)
    bounded(data["sentence_pause"], .1, .65)
    bounded(data["priority"], 0, 14)


def render_engine(model, voices, threads, expected_hash=MODEL_HASH):
    verify_file(model, expected_hash)
    verify_file(voices, VOICES_HASH)
    if importlib.metadata.version("kokoro-onnx") != VERSION:
        raise RuntimeError("Incorrect kokoro-onnx package version")
    os.environ["OMP_NUM_THREADS"] = str(threads)
    os.environ["OPENBLAS_NUM_THREADS"] = str(threads)
    os.environ["MKL_NUM_THREADS"] = str(threads)
    os.environ["ONNX_PROVIDER"] = "CPUExecutionProvider"
    import numpy as np
    import onnxruntime as ort
    from kokoro_onnx import Kokoro

    options = ort.SessionOptions()
    options.intra_op_num_threads = threads
    options.inter_op_num_threads = 1
    options.execution_mode = ort.ExecutionMode.ORT_SEQUENTIAL
    session = ort.InferenceSession(str(model), sess_options=options, providers=["CPUExecutionProvider"])
    engine = Kokoro.from_session(session, str(voices))

    def render(data):
        blend = float(data["mix"])
        style = engine.get_voice_style(data["base"]) * (1 - blend)
        style += engine.get_voice_style(data["secondary"]) * blend
        samples, rate = engine.create(data["text"], voice=style, speed=float(data["speed"]),
                                      lang=data["lang"], sentence_pause=float(data["sentence_pause"]))
        if not np.isfinite(samples).all():
            raise ValueError("Non-finite waveform")
        pcm = (np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes()
        return pcm, int(rate)

    return render


def process_request(root, request, render):
    token = request.name.removesuffix(".request.json")
    if not TOKEN.fullmatch(token):
        return
    stem = root / token
    cancel = stem.with_suffix(".cancel")
    output = stem.with_suffix(".wav")
    temp = stem.with_suffix(".wav.tmp")
    result = stem.with_suffix(".result.json")
    try:
        if cancel.exists():
            return
        data = read_request(request)
        # Remove dialogue from disk before the expensive operation.
        request.unlink(missing_ok=True)
        validate(data)
        start = time.monotonic()
        pcm, rate = render(data)
        elapsed = time.monotonic() - start
        if rate != 24000 or not 0 < len(pcm) <= MAX_PCM or len(pcm) % 2:
            raise ValueError("Invalid PCM output")
        if cancel.exists():
            return
        with wave.open(str(temp), "wb") as wav:
            wav.setnchannels(1)
            wav.setsampwidth(2)
            wav.setframerate(rate)
            wav.writeframes(pcm)
        if cancel.exists():
            return
        os.replace(temp, output)
        duration = len(pcm) / (2 * rate)
        atomic_json(result, {"ok": True, "synthesis_ms": round(elapsed * 1000),
                             "audio_ms": round(duration * 1000), "real_time_factor": elapsed / duration})
    except Exception:
        # Never log private dialogue or environment paths.
        if not cancel.exists():
            atomic_json(result, {"ok": False, "code": "kokoro_render_failed"})
    finally:
        request.unlink(missing_ok=True)
        temp.unlink(missing_ok=True)
        if cancel.exists():
            output.unlink(missing_ok=True)
            result.unlink(missing_ok=True)
            cancel.unlink(missing_ok=True)


def next_request(root):
    candidates = []
    for request in root.glob("*.request.json"):
        if not TOKEN.fullmatch(request.name.removesuffix(".request.json")):
            continue
        try:
            data = read_request(request)
            priority = bounded(data.get("priority", 0), 0, 14)
            created = bounded(data.get("created_ms", 0), 0, 10**16)
            candidates.append((-priority, created, request.name, request))
        except Exception:
            candidates.append((0, 0, request.name, request))
    return min(candidates)[-1] if candidates else None


def parent_alive(root):
    try:
        return time.time() - (root / "heartbeat").stat().st_mtime < 30
    except OSError:
        return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--spool", type=Path)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--voices", type=Path, required=True)
    parser.add_argument("--threads", type=int, default=2, choices=range(1, 5))
    args = parser.parse_args()
    if args.self_test:
        try:
            render = render_engine(args.model, args.voices, args.threads)
            sample = dict(text="The current is two amperes.", base="am_onyx", secondary="am_michael", mix=.28,
                          lang="en-us", speed=.85, sentence_pause=.35, priority=2)
            validate(sample)
            pcm, rate = render(sample)
            return 0 if rate == 24000 and 2400 < len(pcm) <= MAX_PCM and any(pcm) else 1
        except Exception as error:
            print("Kokoro self-test failed:", type(error).__name__, str(error)[:300])
            return 1
    if args.spool is None:
        parser.error("--spool is required unless --self-test is used")
    root = args.spool
    try:
        render = render_engine(args.model, args.voices, args.threads)
        atomic_json(root / "ready.json", {"ok": True, "version": VERSION})
        while parent_alive(root):
            request = next_request(root)
            if request is None:
                time.sleep(.04)
            else:
                process_request(root, request, render)
    except Exception:
        atomic_json(root / "fatal.json", {"ok": False, "code": "kokoro_engine_unavailable"})
        return 1
    finally:
        for request in root.glob("*.request.json"):
            if TOKEN.fullmatch(request.name.removesuffix(".request.json")):
                request.unlink(missing_ok=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
