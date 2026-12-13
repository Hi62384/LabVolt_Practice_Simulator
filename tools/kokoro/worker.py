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
INT8_MODEL_HASH = "ae315a79b623f244700e4afb9246c46a26066782e049ba174bf3ba433970ee9c"
MODEL_HASH = FULL_MODEL_HASH
VOICES_HASH = "bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d"
TOKEN = re.compile(r"^[a-f0-9]{32}$")
VOICE = re.compile(r"^a[fm]_[a-z]+$")
MAX_REQUEST = 24000
MAX_PCM = 16000000
HEARTBEAT_GRACE = 45.0
IO_RETRY_DELAYS = (.01, .03, .08, .15)


def retry_io(operation):
    for delay in (*IO_RETRY_DELAYS, None):
        try:
            return operation()
        except PermissionError:
            if delay is None:
                raise
            time.sleep(delay)


def safe_unlink(path):
    # A cancelled request can race a Windows file handle held by the host.
    # Cleanup must never crash the otherwise healthy model process.
    try:
        retry_io(lambda: path.unlink(missing_ok=True))
    except OSError:
        return False
    return True


def atomic_json(path, value):
    temp = path.with_name(path.name + ".worker-tmp")
    retry_io(lambda: temp.write_text(json.dumps(value), encoding="utf-8"))
    try:
        retry_io(lambda: os.replace(temp, path))
    finally:
        safe_unlink(temp)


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
    bounded(data.get("pitch_semitones", 0), -2, 2)
    bounded(data.get("brightness_db", 0), -2.5, 2.5)
    bounded(data.get("dynamic_range", 1), .85, 1.15)
    if not isinstance(data.get("lecture", False), bool):
        raise ValueError("Invalid lecture flag")


def stretch_waveform(samples, target, np):
    """Waveform-similarity overlap/add. Preserve pitch while changing duration."""
    samples = np.asarray(samples, dtype=np.float32).reshape(-1)
    if target == len(samples):
        return samples.copy()
    if len(samples) < 960 or target < 960:
        return np.interp(np.linspace(0, len(samples) - 1, target), np.arange(len(samples)), samples).astype(np.float32)
    window, hop, search = 960, 480, 180
    output = np.zeros(target + window, dtype=np.float32)
    fade = np.linspace(0, 1, hop, dtype=np.float32)
    output[:window] = samples[:window]
    for pos in range(hop, target, hop):
        expected = min(max(0, round(pos * (len(samples) - window) / max(1, target - window))), len(samples) - window)
        lo = max(0, expected - search)
        hi = min(len(samples) - window, expected + search)
        reference = output[pos:pos + hop]
        segment = samples[lo:hi + hop]
        if len(segment) >= hop and float(np.dot(reference, reference)) > 1e-8:
            corr = np.correlate(segment, reference, mode="valid")
            energy = np.concatenate(([0.], np.cumsum(segment.astype(np.float64) ** 2)))
            norm = np.sqrt(np.maximum(energy[hop:] - energy[:-hop], 1e-10))
            score = corr / norm
            # Near ties prefer the predicted analysis position.
            score -= max(float(np.max(np.abs(score))), 1e-6) * .0001 * np.abs(np.arange(hi-lo+1) - (expected-lo))
            choice = lo + int(np.argmax(score))
        else:
            choice = expected
        frame = samples[choice:choice + window]
        output[pos:pos + hop] = reference * (1 - fade) + frame[:hop] * fade
        output[pos + hop:pos + window] = frame[hop:]
    return output[:target]


def shape_waveform(samples, rate, data, np):
    """Mild independent pitch, rate and timbre shaping, not native emotional TTS."""
    samples = np.asarray(samples, dtype=np.float32).reshape(-1)
    original = len(samples)
    if original < 960:
        return samples.copy()
    target = original
    words = len(data["text"].split())
    if data.get("lecture", False) and words >= 8:
        wpm = words * 60 * rate / original
        desired = min(136., max(108., wpm))
        target = round(original * min(1.5, max(.85, wpm / desired)))
    pitch = float(data.get("pitch_semitones", 0))
    if abs(pitch) > .01:
        factor = 2 ** (pitch / 12)
        samples = np.interp(np.arange(max(960, round(original / factor))) * factor, np.arange(original), samples).astype(np.float32)
    shaped = stretch_waveform(samples, target, np)
    brightness = float(data.get("brightness_db", 0))
    if abs(brightness) > .01:
        pad = min(480, len(shaped)-1)
        padded = np.pad(shaped, pad, mode="reflect")
        frequencies = np.fft.rfftfreq(len(padded), 1 / rate)
        curve = frequencies**2 / (frequencies**2 + 1400.**2)
        spectrum = np.fft.rfft(padded) * 10 ** (brightness * curve / 20)
        shaped = np.fft.irfft(spectrum, n=len(padded))[pad:-pad].astype(np.float32)
    ratio = float(data.get("dynamic_range", 1))
    if abs(ratio - 1) > .01:
        # Slowly varying gain on 20 ms RMS windows; do not distort individual
        # waveform samples or amplify silence into background noise.
        hop = max(1, rate // 50)
        positions = np.arange(0, len(shaped), hop)
        levels = np.array([np.sqrt(np.mean(shaped[i:i+hop] ** 2)) for i in positions])
        active = levels[levels > .005]
        if len(active):
            reference = max(.005, float(np.median(active)))
            gains = np.clip((np.maximum(levels, .005) / reference) ** (ratio - 1), .8, 1.25)
            shaped *= np.interp(np.arange(len(shaped)), positions + hop / 2, gains).astype(np.float32)
    peak = float(np.max(np.abs(shaped)))
    if peak > .98:
        shaped *= .98 / peak
    return shaped


def memory_bytes():
    """Measured peak RSS / working set where the OS exposes it."""
    if os.name == "nt":
        import ctypes
        from ctypes import wintypes
        class MemoryCounters(ctypes.Structure):
            _fields_ = [("cb", wintypes.DWORD), ("PageFaultCount", wintypes.DWORD)] + [
                (name, ctypes.c_size_t) for name in (
                    "PeakWorkingSetSize", "WorkingSetSize", "QuotaPeakPagedPoolUsage",
                    "QuotaPagedPoolUsage", "QuotaPeakNonPagedPoolUsage", "QuotaNonPagedPoolUsage",
                    "PagefileUsage", "PeakPagefileUsage")]
        stats = MemoryCounters()
        stats.cb = ctypes.sizeof(stats)
        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.GetCurrentProcess.restype = wintypes.HANDLE
        psapi = ctypes.WinDLL("psapi", use_last_error=True)
        psapi.GetProcessMemoryInfo.argtypes = [wintypes.HANDLE, ctypes.POINTER(MemoryCounters), wintypes.DWORD]
        if psapi.GetProcessMemoryInfo(kernel.GetCurrentProcess(), ctypes.byref(stats), stats.cb):
            return int(stats.PeakWorkingSetSize)
        return None
    try:
        import resource
        import sys
        return int(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss) * (1 if sys.platform == "darwin" else 1024)
    except (ImportError, OSError):
        return None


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
        if not np.isfinite(samples).all() or not len(samples):
            raise ValueError("Non-finite or empty waveform")
        samples = shape_waveform(samples, rate, data, np)
        pcm = (np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes()
        return pcm, int(rate)

    return render


def process_request(root, request, render):
    token = request.name.removesuffix(".request.json")
    if not TOKEN.fullmatch(token):
        return
    stem = root / token
    cancel = stem.with_suffix(".cancel")
    claimed = stem.with_suffix(".processing.json")
    running = stem.with_suffix(".running.json")
    output = stem.with_suffix(".wav")
    temp = stem.with_suffix(".wav.tmp")
    result = stem.with_suffix(".result.json")
    # Move the request out of the pending queue before reading it. A host
    # cancelling the original filename can no longer race the claimed file.
    try:
        retry_io(lambda: os.replace(request, claimed))
    except OSError:
        return
    stage = "read"
    try:
        if cancel.exists():
            return
        data = read_request(claimed)
        safe_unlink(claimed)
        stage = "validation"
        validate(data)
        stage = "synthesis"
        atomic_json(running, {"started_ms": round(time.monotonic() * 1000)})
        start = time.monotonic()
        cpu_start = time.process_time()
        pcm, rate = render(data)
        elapsed = time.monotonic() - start
        cpu_elapsed = time.process_time() - cpu_start
        stage = "output"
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
        retry_io(lambda: os.replace(temp, output))
        duration = len(pcm) / (2 * rate)
        atomic_json(result, {"ok": True, "synthesis_ms": round(elapsed * 1000),
                             "audio_ms": round(duration * 1000), "real_time_factor": elapsed / duration,
                             "cpu_ms": round(cpu_elapsed * 1000), "peak_memory_bytes": memory_bytes()})
    except Exception as error:
        # Never publish private dialogue or arbitrary exception prose.
        if not cancel.exists():
            safe_unlink(output)
            try:
                atomic_json(result, {"ok": False, "code": "kokoro_render_failed",
                                     "stage": stage, "error_type": type(error).__name__})
            except OSError:
                # Host watchdog will recover this request; continue serving
                # subsequent requests instead of losing the entire worker.
                pass
    finally:
        for path in (claimed, running, temp):
            safe_unlink(path)
        if cancel.exists():
            for path in (output, result, cancel):
                safe_unlink(path)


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
        return time.time() - (root / "heartbeat").stat().st_mtime < HEARTBEAT_GRACE
    except OSError:
        return False


class HeartbeatLease:
    """A brief file-stat failure is not proof that the game has exited."""
    def __init__(self, root):
        self.root = root
        self.last_observed = time.monotonic() if parent_alive(root) else None

    def alive(self):
        try:
            age = time.time() - (self.root / "heartbeat").stat().st_mtime
            if age >= HEARTBEAT_GRACE:
                return False
            self.last_observed = time.monotonic() - max(0., age)
            return True
        except OSError:
            return self.last_observed is not None and time.monotonic() - self.last_observed < HEARTBEAT_GRACE


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--spool", type=Path)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--self-test-report", type=Path)
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--voices", type=Path, required=True)
    parser.add_argument("--threads", type=int, default=2, choices=range(1, 5))
    args = parser.parse_args()
    if args.self_test:
        try:
            load_started = time.monotonic()
            render = render_engine(args.model, args.voices, args.threads)
            load_ms = round((time.monotonic()-load_started)*1000)
            sample = dict(text="The current is two amperes.", base="am_onyx", secondary="am_michael", mix=.28,
                          lang="en-us", speed=.85, sentence_pause=.35, priority=2)
            validate(sample)
            started = time.monotonic()
            pcm, rate = render(sample)
            elapsed = time.monotonic()-started
            if rate != 24000 or not 2400 < len(pcm) <= MAX_PCM or not any(pcm):
                return 1
            if args.self_test_report:
                atomic_json(args.self_test_report, {"model_load_ms":load_ms,"synthesis_ms":round(elapsed*1000),
                            "real_time_factor":elapsed/(len(pcm)/(2*rate)),"peak_memory_bytes":memory_bytes(),"threads":args.threads})
            return 0
        except Exception as error:
            print("Kokoro self-test failed:", type(error).__name__, str(error)[:300])
            return 1
    if args.spool is None:
        parser.error("--spool is required unless --self-test is used")
    root = args.spool
    lease = HeartbeatLease(root)
    try:
        render = render_engine(args.model, args.voices, args.threads)
        atomic_json(root / "ready.json", {"ok": True, "version": VERSION})
        while lease.alive():
            request = next_request(root)
            if request is None:
                for marker in root.glob("*.cancel"):
                    if TOKEN.fullmatch(marker.stem):
                        try:
                            if time.time() - marker.stat().st_mtime > 120:safe_unlink(marker)
                        except OSError:pass
                time.sleep(.04)
            else:
                process_request(root, request, render)
    except Exception as error:
        try:
            atomic_json(root / "fatal.json", {"ok": False, "code": "kokoro_engine_unavailable",
                                             "error_type": type(error).__name__})
        except OSError:
            pass
        return 1
    finally:
        for request in root.glob("*.request.json"):
            if TOKEN.fullmatch(request.name.removesuffix(".request.json")):
                safe_unlink(request)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
