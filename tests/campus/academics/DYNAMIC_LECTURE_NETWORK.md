# Fresh presentation integration through Main and ENet

`run_dynamic_lecture_network.py` starts two actual Main scenes with isolated user data, real ENet, and an explicitly local HTTP service. No real API key or paid request is involved. The service returns test-authored presentation JSON, explicitly mocked semantic review decisions, and one-second PCM tones. This verifies preparation, transport, rendering, playback ownership, and delivery receipts; it does not establish live model quality, voice quality, or whole-course scientific coverage.

By default the fixture exports the complete selected course/week from the actual course provider, including its final worked-application objective. Week 1 contains 35 requirements in six segments for ELM253, 18 in four segments for ETY155, and 14 in four segments for MTH147. Reviewed source-specific teaching documents are converted into explicit provider responses **only inside the test exporter** and must pass the strict generated-presentation compiler and full-plan validator. The production fresh-generation path never loads these fixtures.

The optional `elm253-w1-quantities-nodes` subset covers seven **unchanged source requirements**: charge, current and charge flow, ampere, voltage and energy, resistance, electrical node, and series path. They span the first two main segments. The test selects this subset before production preparation begins. Neither route writes taught-fact receipts, completes a minisegment, or advances a lesson event manually. The arrival countdown and player movement are controlled by the harness.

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

Use a new output directory, a free Xorg display, and free ports. A nonempty route directory is rejected so old profiles, captures, or rendezvous markers cannot satisfy a later run. The default ENet/HTTP ports are 26370 and 28773; both can be changed using the runner options. The command renders both peers. Add `--headless-guest` to keep only the host native. The native host is required for evidence of actual board-frame readiness and classroom screenshots. Headless logical readiness is explicitly different evidence. Both modes use the Dummy audio driver with real PCM mixer playback; physical speaker output is not evaluated.

`--guest-audio-delay-ms 450` installs a test-only `SpeechPlayer` subclass on the guest before it owns any speech. It preserves the real Faculty callbacks, ENet transfer validation, speech queue, PCM mixer, and renderer, while delaying only verified clip availability. The report checks the actual delay and requires a visible-board sample while local audio is waiting, with no animation advancement during that wait. The default delay is zero.

## Source identity and preparation

Before either peer starts, `export_dynamic_lecture_fixtures.gd` reads the actual source, verifies every selected requirement against the production-normalized fact dictionary, validates prerequisite order using `Predefined.from_source`, and builds each presentation using the production strict compiler. Source normalization moves resource capabilities to their stage; the original source remains unchanged. Export admission requires exactly one source and validation record per selected ID. The HTTP fixture checks the complete source fingerprint when available, the exact text/title/kind/dependencies, and the requested session identity. An unknown or changed requirement fails explicitly.

## Retained-work retry subset

With both `--source-subset` and `--retry-failures`, the first quantities portion returns one valid composition and invalid remaining slides. Its automatic bounded repair also fails. The second main segment can finish concurrently. The host must remain in preclass preparation with no coverage or lesson delivery. The guest must observe that failed state. After an observable delay the test invokes the actual retry action, which must preserve the session, the valid first item, and the other prepared segment. HTTP request evidence proves that only the missing requirements are requested again. No fallback presentation is accepted.

The lecture must then deliver six source requirements through actual PCM and completed production minisegments, reach the second main segment, and expose both narration beats for each completed presentation on host and guest. Moving scenes must have an advancing clock. Two human questions interrupt an audible original part through the actual question queue. Both answers must finish and the original narration must resume without losing existing fact receipts.

Prepared direct slides must report **zero requested fixed inspection milliseconds**. Their separately reported readiness wall time can be nonzero because the real board must render. The fixture preserves playback events, gap reasons and durations, actual audio sample positions, native screenshots, and public scene observations for diagnosis.

## Complete classes and formal representatives

Omit `--representative` and `--source-subset` to complete the whole lecture and assessment. For example, use `--route room --course ELM253 --teacher mr_bro --timeout 1500`. Without failure injection the paper must be marked AI-authored. Add `--retry-failures` to exhaust three actual assessment-preparation attempts and verify the existing bounded local recovery policy for predefined curricula. That paper must be explicitly marked `validated_local`, pass deterministic catalogue review, and be reconciled against the actually delivered source. It is not counted as an AI-authored paper. This whole-course recovery requires no manual retry; explicit retained-work retry belongs to the separate fresh-presentation subset scenario. No assessment is distributed before a usable paper exists.

The complete route requires all source facts to have delivery receipts, both human assessment papers to arrive with the new twenty-minute timer, real early submissions and expected fixture grades, NPC submissions, official progression, and persisted results. `--teacher dr_volts --visual-questions` also requests series and parallel drawings plus a follow-up highlight through the real question queue, marker route, inspection clock, and exact presentation restoration.

Use `--route formal --course ETY155 --representative --timeout 360` or the corresponding MTH147 command for a shorter representative run. It prepares the complete selected source but stops after completed source-bearing graphical instruction and concurrent question resumption; it does not claim full delivery or assessment completion. Observation and capture use the actual board for the selected route: the formal school board or the room sign board. Metrics distinguish logical headless board state from native rendered captures.

## Output and limits

`result.json` records both peer exit codes, unexpected errors, source hashes, request counts, and focused retry evidence. Per-peer metrics include native PCM lifecycle events, presentation IDs and observed beats, real completion receipts, pause/resume counts, and board readiness. Passing markers alone are insufficient: both peers must exit successfully and have no unexpected errors.

Complete-course fixtures cover their own selected requirements rather than reusing the seven subset presentations. All responses and semantic judgments remain controlled test data. Full runtime coverage is not a live-model quality or scientific-review claim; separate source/compiler, generated-scene, assessment, question, and speech tests provide their own explicitly labeled coverage.

`test_speech_nested_resume.gd` is the focused PCM regression for a full-Main defect this route exposed: one final question-owner release must survive both nested answer completions and restore the original narration. It also verifies that an automatic priority interruption does not release an unrelated manual pause.

`test_remote_presentation_audio_clock.gd` runs actual PCM, public slide transport, the receiver, and the real rendering canvas. It covers early host cues, delayed first audio, a missing middle clip, question pause/resume, exact final audio tails, older serial packets, and a native streaming buffer that grows from a quarter second to half a second. Its deterministic input timing does not claim network latency measurement or live speech quality.

The final both-native run, precise source receipts, selected screenshots, and historical defect excerpts are documented in [Main multiplayer verification](../../../docs/verification/generated-presentations/MULTIPLAYER.md).
