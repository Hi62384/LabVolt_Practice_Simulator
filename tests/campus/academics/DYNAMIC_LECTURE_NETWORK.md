# Fresh presentation integration through Main and ENet

`run_dynamic_lecture_network.py` starts two actual Main scenes with isolated user data, real ENet, and an explicitly local HTTP service. No real API key or paid request is involved. The service returns test-authored presentation JSON, explicitly mocked semantic review decisions, and one-second PCM tones. This verifies preparation, transport, rendering, playback ownership, and delivery receipts; it does not establish live model quality, voice quality, or whole-course scientific coverage.

The fresh fixture currently covers seven **unchanged source requirements** from ELM253 Week 1: charge, current and charge flow, ampere, voltage and energy, resistance, electrical node, and series path. They span the first two main segments. The test selects this source subset before production preparation begins. It never writes taught-fact receipts, completes a minisegment, or advances a lesson event manually. The arrival countdown and player movement are controlled by the harness.

```bash
python3 tests/campus/academics/run_dynamic_lecture_network.py \
  --godot /absolute/path/to/Godot_mono \
  --dotnet-root /absolute/path/to/dotnet \
  --output /absolute/path/to/evidence \
  --route room --native --xorg-display 124 \
  --course ELM253 --week 1 --teacher dr_volts \
  --representative --source-subset elm253-w1-quantities-nodes \
  --guest-audio-delay-ms 450 \
  --retry-failures --timeout 420
```

Use a free Xorg display and ports. The default ENet/HTTP ports are 26370 and 28773; both can be changed using the runner options. The command renders both peers. Add `--headless-guest` to keep only the host native. The native host is required for evidence of actual board-frame readiness and classroom screenshots. Headless logical readiness is explicitly different evidence. Both modes use the Dummy audio driver with real PCM mixer playback; physical speaker output is not evaluated.

`--guest-audio-delay-ms 450` installs a test-only `SpeechPlayer` subclass on the guest before it owns any speech. It preserves the real Faculty callbacks, ENet transfer validation, speech queue, PCM mixer, and renderer, while delaying only verified clip availability. The report checks the actual delay and requires a visible-board sample while local audio is waiting, with no animation advancement during that wait. The default delay is zero.

## What the supported fresh route checks

Before either peer starts, `export_dynamic_lecture_fixtures.gd` reads the actual source, preserves every selected fact dictionary unchanged, validates prerequisite order using `Predefined.from_source`, and builds each presentation using the production strict compiler. The HTTP fixture serves only these known concept IDs and returns the exact requested session, segment, and source identities. An unknown requirement fails explicitly.

With `--retry-failures`, the first quantities portion returns one valid composition and invalid remaining slides. Its automatic bounded repair also fails. The second main segment can finish concurrently. The host must remain in preclass preparation with no coverage or lesson delivery. The guest must observe that failed state. After an observable delay the test invokes the actual retry action, which must preserve the session, the valid first item, and the other prepared segment. HTTP request evidence proves that only the missing requirements are requested again. No fallback presentation is accepted.

The lecture must then deliver six source requirements through actual PCM and completed production minisegments, reach the second main segment, and expose both narration beats for each completed presentation on host and guest. Moving scenes must have an advancing clock. Two human questions interrupt an audible original part through the actual question queue. Both answers must finish and the original narration must resume without losing existing fact receipts.

Prepared direct slides must report **zero requested fixed inspection milliseconds**. Their separately reported readiness wall time can be nonzero because the real board must render. The fixture preserves playback events, gap reasons and durations, actual audio sample positions, native screenshots, and public scene observations for diagnosis.

## Output and limits

`result.json` records both peer exit codes, unexpected errors, source hashes, request counts, and focused retry evidence. Per-peer metrics include native PCM lifecycle events, presentation IDs and observed beats, real completion receipts, pause/resume counts, and board readiness. Passing markers alone are insufficient: both peers must exit successfully and have no unexpected errors.

The full-week, other-course, and assessment options predate this scoped fresh fixture. They are not covered by these seven authored payloads. The provider rejects missing fresh requirements instead of silently substituting the same seven presentations. Separate source/compiler, generated-scene, assessment, question, and speech tests provide their own explicitly labeled coverage.

`test_speech_nested_resume.gd` is the focused PCM regression for a full-Main defect this route exposed: one final question-owner release must survive both nested answer completions and restore the original narration. It also verifies that an automatic priority interruption does not release an unrelated manual pause.

`test_remote_presentation_audio_clock.gd` runs actual PCM, public slide transport, the receiver, and the real rendering canvas. It covers early host cues, delayed first audio, a missing middle clip, question pause/resume, exact final audio tails, older serial packets, and a native streaming buffer that grows from a quarter second to half a second. Its deterministic input timing does not claim network latency measurement or live speech quality.

The final both-native run, precise source receipts, selected screenshots, and historical defect excerpts are documented in [Main multiplayer verification](../../../docs/verification/generated-presentations/MULTIPLAYER.md).
