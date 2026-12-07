# Continuous educational narration

Animation World and procedural classroom presentations use separate contracts
for **visual cues** and **speech utterances**. Several visual cues can share one
continuous audio source. Ordinary dialogue callers continue using their existing
delivery policy and the existing cue lifecycle remains available to classroom
annotations, whiteboards and remote listeners.

## Preparation and exact input

`animation_narration.gd` groups adjacent visual cue texts in their original order.
A short scene uses one speech request. Longer scenes use bounded utterances at
complete cue boundaries, respecting the existing 1,600-character provider input
limit. An explicit inspection pause starts a new utterance. The planner verifies
that joining all utterance texts reproduces the complete narration after allowed
whitespace normalization. It never rewrites a value, unit, qualifier or word.

The synth preserves the original visual partition as a separate contract.
Duplicate listeners, prefetch, cache keys, failure receipts and replay use the
same grouping. Animation World prepares all scene audio before enabling its
complete seekable timeline. Classroom listeners prepare a whole continuous
utterance before starting it, preventing an interior cue from outrunning the
next received audio packet.

`speech_continuity.gd` maps each visual cue to a PCM range within the source
utterance. The existing reliable cue transport carries bounded metadata:
version, full-source SHA-256, first cue, cue count, total count, frame-aligned byte
sizes, alignment source and transcript-verification status. Receivers validate
the envelope, accept out-of-order pieces, reconstruct the complete source and
check its hash. Audio resources and runtime references never cross that wire.
Old packets without this metadata retain the existing independent-clip path.

## What timing evidence means

The full PCM duration is measured from the actual sample count and sample rate.
The audible cursor uses the native mixer position, time since the most recent
mix, output latency and the local playback rate. Visual cue time is the source
cursor minus that cue's source offset. The same cue time drives animation,
subtitles and classroom progress events.

Providers may supply a `speech_alignment` dictionary containing
`kind: "character_offsets"`, the exact utterance text and a bounded list of
`{offset, seconds}` points. A measured alignment is accepted only when every cue
start and the utterance endpoint are present, finite, monotonic, in range and
associated with the exact text. A malformed or incomplete mapping is rejected.

Without that evidence, cue boundaries are **estimates within the measured
utterance duration**. Text length and punctuation provide proportional weights.
The estimates partition the complete source duration without omitted audio,
gaps or duplicated PCM. They are not precise word or phoneme timestamps. Subtitle
pages use bounded text chunks and estimated timing within the current cue;
numbers, technical symbols and units remain intact.

Preserving exact TTS input does not prove that a provider spoke it accurately.
Existing provider transcript-integrity checks remain authoritative when their
technology supplies a transcript. The synth carries verified transcript
evidence through its caches. Otherwise reports explicitly say verification is
unavailable. No additional transcription request or paid model review is
introduced by this change.

## Controls, holds and failure recovery

Normal visual cue transitions reuse one native player and source. Pausing,
question interruption and global simulation pause freeze the relevant source
and cue clocks. Seeking reconstructs the visual state and positions the existing
prepared audio without requesting another performance. Replay and rate changes
reuse neutral-rate speech. Animation World's speed is applied locally, with its
existing isolated pitch-compensation effect.

Annotation ownership and inspection pauses remain intentional boundaries. A
known classroom annotation hold also bounds the native PCM source at the held
cue, so a stalled game thread cannot allow the audio thread to speak through
the inspection interval. Releasing the hold resumes the next cue at its source
offset. Native completion reconstructs any visual cue endpoints skipped during
a frame stall and credits each measured PCM range once.

A native endpoint arriving while Animation World is paused is retained for
resume. It does not advance the paused image, lose completion or replay the
finished narration. A corrupted final transport member leaves its pending slot
retryable. When a member is known to be missing, its whole incomplete continuous
utterance becomes explicit ordered caption fallback; a later independent
utterance remains eligible for normal audio. Closing a transfer cannot leave an
unfulfillable audio wait behind.

## UI and diagnostics

The Animation World stage uses a compact caption panel and has an **Enlarge
view** control. Playback controls remain accessible, and Escape restores the
editor. The report records actual stage pixels, authored dimensions, display
scale, enlarged-view state and caption size. **Validation details** opens the
complete scrollable reasons and timing evidence.

Generation and narration status remain distinct. The live narration layer is
available at `playback.validation` and merged into
`validation.layers.narration_playback` in the UI report. Other validation layers
are retained. Its evidence distinguishes pending preparation, measured prepared
PCM, completed PCM, mixed audio/caption fallback, caption-only failure and
audio-free diagnostic replay. It also records source provenance, native audio
starts, cue-alignment source and transcript-verification availability. A local
HTTP test fixture cannot be reported as real provider voice-quality evidence.

## Verification scope

The targeted suites include pure planning/alignment tests, production HTTP
requests with deterministic PCM, production synth and spatial player tests,
reliable transport reconstruction, native rendered UI checks, cue-local pause
and mute controls, interruption, held annotations during frame stalls, missing
audio, corrupt-packet retry, cancellation, seeks, replay and speed changes.

The recorded fixture in
`tests/campus/academics/continuous_narration_fixtures` contains 9.41 seconds of
original continuous spoken text synthesized locally with CMU Flite. It is
reproducible, hash recorded and used directly by the production synth/player
test. It adds speech articulation and sentence pauses to the deterministic tone
fixtures. It does **not** certify a cloud provider's naturalness, acoustic output
on a physical speaker or an independently transcribed exact performance.

Key tests:

- `tests/animation_world/test_narration.gd`
- `tests/animation_world/test_playback.gd`
- `tests/animation_world/test_ui.gd`
- `tests/campus/academics/test_speech_continuity.gd`
- `tests/campus/academics/test_speech_continuity_controls.gd`
- `tests/campus/academics/test_recorded_continuous_narration.gd`
- `tests/campus/academics/test_presentation_speech_callers.gd`

The shared tests can be selected by name with
`tests/campus/academics/run_voice_pipeline_tests.py --cases ...`. Use the
repository's Godot Mono build and an isolated test profile. Animation World
HTTP and native UI fixtures use `tests/animation_world/run_tests.py`. Production
provider auditions remain a separate, explicitly authorized acceptance step.
