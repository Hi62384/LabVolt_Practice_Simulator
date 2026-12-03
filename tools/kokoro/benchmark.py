"""Measure actual CPU inference; no network calls or simulated audio."""
import argparse
import json
from pathlib import Path
import sys
import time
import wave

sys.path.insert(0, str(Path(__file__).resolve().parent))
import worker

SAMPLES = [
    ("mr_bro", "am_onyx", "am_michael", .28, .85, "Alright, check it out. Voltage is the difference between two points."),
    ("dr_volts", "am_echo", "am_puck", .32, .95, "Excellent observation! The capacitor stores energy in its electric field."),
    ("ms_bird_heart", "af_heart", "af_sarah", .20, .85, "Let's take our time. First, identify the known voltage and current."),
    ("chad", "am_fenrir", "am_michael", .24, 1.1, "Nice work! Now divide twelve volts by six ohms to find two amperes."),
]
def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--voices", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--threads", type=int, default=2, choices=range(1, 5))
    parser.add_argument("--fp32", action="store_true", help="Retained compatibility flag; FP32 is now the default")
    parser.add_argument("--int8", action="store_true")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    start = time.perf_counter()
    render = worker.render_engine(args.model, args.voices, args.threads, worker.INT8_MODEL_HASH if args.int8 else worker.MODEL_HASH)
    startup = time.perf_counter() - start
    results = []
    for identity, base, secondary, mix, speed, text in SAMPLES:
        request = dict(text=text, base=base, secondary=secondary, mix=mix, lang="en-us", speed=speed, sentence_pause=.35, priority=2,
                       pitch_semitones={"mr_bro":-1.1,"dr_volts":.4,"ms_bird_heart":.2,"chad":-.35}[identity],
                       brightness_db={"mr_bro":-1.2,"dr_volts":.8,"ms_bird_heart":-.3,"chad":.7}[identity], lecture=True)
        worker.validate(request)
        start = time.perf_counter()
        cpu = time.process_time()
        pcm, rate = render(request)
        elapsed = time.perf_counter() - start
        cpu = time.process_time() - cpu
        if rate != 24000 or len(pcm) <= 2400 or not any(pcm):
            raise RuntimeError("Missing or invalid real synthesis")
        duration = len(pcm) / (2 * rate)
        with wave.open(str(args.output / (identity + ".wav")), "wb") as audio:
            audio.setnchannels(1); audio.setsampwidth(2); audio.setframerate(rate); audio.writeframes(pcm)
        results.append(dict(identity=identity, seconds=elapsed, cpu_seconds=cpu, audio_seconds=duration,
                            real_time_factor=elapsed / duration, words_per_minute=len(text.split()) * 60 / duration,
                            peak_memory_bytes=worker.memory_bytes()))
    report = dict(precision="int8" if args.int8 else "fp32", threads=args.threads, model_load_seconds=startup, samples=results)
    (args.output / "metrics.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report))
if __name__ == "__main__":
    main()
