# Experimental local Kokoro provider (developer setup)

This checkpoint adds an opt-in CPU worker and host speech routing. It is not a
released launcher component. No third-party binaries, model, voice assets or
runtime have been redistributed. Do not present it as an installed game feature
until the packaging and runtime acceptance tests are complete.

* Set LABVOLT_SPEECH_PROVIDER=kokoro to select local classroom speech.
* Set LABVOLT_KOKORO_PYTHON to the full path to an isolated Python 3.12 executable
  with kokoro-onnx==0.6.0 and its dependencies installed.
* Set LABVOLT_KOKORO_MODEL and LABVOLT_KOKORO_VOICES to the full paths to
  kokoro-v1.0.int8.onnx and voices-v1.0.bin from the upstream model-files-v1.1
  release. The worker verifies the precise expected hashes before loading.
* LABVOLT_KOKORO_THREADS accepts 1–4 (default 1). LABVOLT_KOKORO_WORKER optionally
  specifies an absolute worker.py path for an external development installation.
* Remove LABVOLT_SPEECH_PROVIDER to use the original cloud provider.
  Local failures never silently invoke OpenAI. AI dialogue and STT retain their
  existing configuration and can still incur charges.

The voice assignments are versioned candidate blends; they have not been
auditioned. Emotion uses existing pace and mixer controls plus sentence pauses,
not native instruction following. Independent pitch/timbre processing and
character-voice studio support are unfinished. No live model or game benchmark
has yet been performed. Requests use a per-process local spool and cancellation
discards output; an already executing ONNX operation cannot be preempted.

## Deterministic worker verification

Run python tools/kokoro/test_worker.py from the repository root. These tests
use an injected synthetic waveform and validate the IPC, not ONNX inference.
The native profile and persistent-cache cases are registered in the existing
voice regression runner.

## Upstream and distribution review

- https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.1
- https://pypi.org/project/kokoro-onnx/0.6.0/
- https://huggingface.co/hexgrad/Kokoro-82M/blob/main/VOICES.md
- https://github.com/espeak-ng/espeak-ng

The upstream project identifies its Python implementation as MIT and the model
as Apache-2.0. eSpeak NG is GPL-3.0-or-later. These are not a completed
redistribution audit. Before launcher distribution, inventory and pin every
runtime and phonemizer dependency, verify the exact voice asset licensing,
collect all required notices and applicable corresponding source, verify
download and install integrity, and benchmark int8 against FP32 on target
Windows CPUs. The worker's model hash pins the selected int8 export; no speed
or quality advantage has been asserted without measurements.


### Host selection and performance limits
The game settings can explicitly select the local-only engine or cloud speech, or inherit the launcher default. Save the setting and restart. The CPU thread budget is 1–4. A missing or slow local engine never silently uses paid speech. The Windows runner measured 5.99–6.57 real-time factors for the original INT8 worker on two CPU threads; faster-than-real-time delivery has not been established. CI compares the pinned FP32 model separately before a production model choice is made. Local voices remain opt-in.
