"""Deterministic IPC tests. No model, audio audition, or external provider."""
import hashlib
import json
from pathlib import Path
import tempfile
import sys
import unittest
import wave

sys.path.insert(0, str(Path(__file__).resolve().parent))
import worker


class WorkerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.payload = dict(text="A current of two amperes.", base="am_onyx",
                            secondary="am_michael", mix=.25, lang="en-us", speed=.85,
                            sentence_pause=.35, priority=2, created_ms=100)

    def queue(self, token, **changes):
        path = self.root / (token * 32 + ".request.json")
        worker.atomic_json(path, dict(self.payload, **changes))
        return path

    def render(self, data):
        self.assertEqual(data["text"], self.payload["text"])
        return b"\x00\x01" * 2400, 24000

    def test_successful_waveform_and_metrics(self):
        request = self.queue("a")
        worker.process_request(self.root, request, self.render)
        result = json.loads((self.root / ("a" * 32 + ".result.json")).read_text())
        self.assertTrue(result["ok"])
        self.assertEqual(result["audio_ms"], 100)
        with wave.open(str(self.root / ("a" * 32 + ".wav"))) as audio:
            self.assertEqual((audio.getnchannels(), audio.getsampwidth(), audio.getframerate(), audio.getnframes()), (1, 2, 24000, 2400))
        self.assertFalse(request.exists())

    def test_priority_and_fifo(self):
        low = self.queue("a", priority=1, created_ms=1)
        high = self.queue("b", priority=14, created_ms=20)
        earlier = self.queue("c", priority=14, created_ms=10)
        self.assertEqual(worker.next_request(self.root), earlier)
        earlier.unlink()
        self.assertEqual(worker.next_request(self.root), high)
        high.unlink()
        self.assertEqual(worker.next_request(self.root), low)

    def test_cancel_during_synthesis(self):
        request = self.queue("a")
        def cancel(data):
            (self.root / ("a" * 32 + ".cancel")).touch()
            return self.render(data)
        worker.process_request(self.root, request, cancel)
        self.assertEqual(list(self.root.iterdir()), [])

    def test_bad_voice_or_invalid_output(self):
        for changes, render in [({"base": "../../outside"}, self.render), ({}, lambda _: (b"\0", 24000)), ({"speed": float("nan")}, self.render)]:
            request = self.queue("a", **changes)
            worker.process_request(self.root, request, render)
            result = json.loads((self.root / ("a" * 32 + ".result.json")).read_text())
            self.assertFalse(result["ok"])
            self.assertFalse((self.root / ("a" * 32 + ".wav")).exists())
            self.assertFalse(request.exists())

    def test_independent_pitch_duration_and_timbre(self):
        try:
            import numpy as np
        except ImportError:
            self.skipTest("NumPy is included in the installed runtime")
        rate = 24000
        source = np.sin(2 * np.pi * 220 * np.arange(rate) / rate).astype(np.float32) * .2
        for pitch in [-1.5, -.5, .5, 1.5]:
            output = worker.shape_waveform(source, rate, dict(text="Hello", pitch_semitones=pitch), np)
            self.assertEqual(len(output), rate)
            peak = int(np.argmax(np.abs(np.fft.rfft(output * np.hanning(rate)))))
            self.assertLess(abs(peak - 220 * 2 ** (pitch / 12)), 5)
            self.assertTrue(np.isfinite(output).all())
        output = worker.shape_waveform(source, rate, dict(text="one two three four five six seven eight", lecture=True), np)
        self.assertEqual(len(output), round(1.5 * rate))
        high = np.sin(2 * np.pi * 4000 * np.arange(rate) / rate).astype(np.float32) * .2
        brighter = worker.shape_waveform(high, rate, dict(text="Hello", brightness_db=2), np)
        self.assertGreater(float(np.std(brighter)), float(np.std(high)))
        self.assertEqual(len(brighter), rate)

    def test_asset_hash_and_heartbeat(self):
        asset = self.root / "asset"
        asset.write_bytes(b"fixture")
        worker.verify_file(asset, hashlib.sha256(b"fixture").hexdigest())
        with self.assertRaises(ValueError):
            worker.verify_file(asset, "0" * 64)
        self.assertFalse(worker.parent_alive(self.root))
        (self.root / "heartbeat").touch()
        self.assertTrue(worker.parent_alive(self.root))


if __name__ == "__main__":
    unittest.main()
