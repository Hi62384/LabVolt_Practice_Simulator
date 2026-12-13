# Supplementary question failure and recovery verification

The focused question failure regression passes **43 checks** through the actual character response pipeline, visual decoder, visual application and Faculty question handler. A separate **26-check readiness regression** verifies that the handler waits for the first-frame receipt before queuing a supplemental answer. The provider returns deterministic test replies. This verifies production control flow and error handling; it does not establish live model output quality.

The existing supplementary presentation audio test also passes with real PCM clips. It interrupts the original narration mid-sentence, presents two supplementary explanations including a nested replacement, and restores the original audio player and exact animation state. The original presentation still completes at **1.000000 seconds of its own audio and animation time**.

## Verified contracts

| Case | Verified result |
| --- | --- |
| Invalid `present` slide with otherwise usable speech | The checked decoder exposes validation errors. The character pipeline attempts one visual repair, then returns an explicit `visual_unavailable` result and a truthful recovery line. |
| Missing `action` or truncated visual JSON with recoverable speech | Recovered speech cannot conceal the malformed visual envelope. The visual response repairs once or fails explicitly. |
| Repair replaces the requested demonstration with `action:null` | The repair is rejected. Failure cannot be relabeled as an optional demonstration. |
| Original response explicitly uses `action:null` | A legitimate ordinary explanation without a new visual remains a one-request answer. |
| Valid repaired presentation | The accepted narration and visual come from the same corrected response. The original rejected claim is discarded. |
| Legacy `create` with a text-only scene or a moving scene | Legacy structural decoding remains available for explicit controls, but a newly generated question explanation must repair into the coordinated `present` contract. Both cases repair successfully into a validated presentation. |
| `update` addresses an absent object | Actual visual application fails, the teacher delivers an explicit recovery, and the original slide, simulation state and animation positions remain intact. |
| Failed generation or application records conversation history | The recorded teacher line equals the actual delivered recovery line. The unsupported original visual-success claim does not enter durable conversation history. No failed proposal strands a question transaction. |
| Priority-3 supplemental metadata with no private host transaction | The real `_show_reaction` path passes explicit `presentation_parts` and `part_pause_ms` to the speech queue for both provider-backed and caption-only delivery. |
| First-frame readiness before supplementary narration | A matching slide identity alone cannot release narration. The handler enters `preparing`, waits for the board receipt, and moves to `narrating` immediately when ready. Its production wait is capped at six seconds. Cancellation or timeout restores the original checkpoint; timeout delivers only an explicit failure response. |
| Replacement while waiting for the first frame | The wait snapshots both request and slide ownership. A nested question can reuse the transaction dictionary without allowing the obsolete wait to speak, remove the replacement or resume the original underneath it. |
| Successful supplements and nested replacement | Actual PCM playback, not provider submission time, advances the supplementary animation. Replacing a supplement cancels obsolete audio and rejects late clips. Final restoration preserves the original player, audio position, visible scene, parameters, prior annotations and curriculum progress. |

## Evidence and scope

The test-only harness stubs world routing, provider responses and final speech enqueueing for the failure test. It invokes the actual `CharacterInteraction.prepare/generate/record`, `Faculty._answer_question_inner`, `Faculty._show_reaction`, `Visuals.decode_checked` and `Visuals.apply`. The guest case supplies the same public-only state shape as a receiving client; it is not an ENet transport test. Full multiplayer transport and local audio rendering evidence belong to the separate runtime verification.

The readiness test uses the actual question handler and waiting/restoration code with a controlled board receipt. Only its timeout is accelerated. It proves that a normal transaction poll cannot advance a preparing explanation, that narration queues within one process frame of readiness, and that cancellation, missing readiness and reused-transaction replacement preserve ownership. Restored educational state is compared exactly; renderer/seek cache revision counters intentionally change when a checkpoint is rebuilt. Actual draw-receipt generation has its own native renderer regression, documented in `ENGINE_AND_RUNTIME.md`.

The PCM test executes the actual question transaction lifecycle and real speech player with short generated audio clips. It bypasses provider generation and physical teacher movement. These tests do not measure live AI generation costs or cover every curriculum visual.

The three final runs used Godot 4.5.1 Mono, the dummy audio driver, isolated test data directories and no remote AI provider. The failure, readiness and PCM tests finished in 4.290, 4.295 and 6.542 seconds respectively while running concurrently; these are execution times, not performance benchmarks. All exited successfully. Their only engine errors were the three existing startup messages for the unavailable Linux CEF extension; there were no GDScript or assertion errors.

Files:

- `tests/campus/academics/test_question_visual_failures.gd`: 43 focused checks.
- `tests/campus/academics/test_question_presentation_readiness.gd`: 26 first-frame waiting, restoration and ownership checks.
- `tests/campus/academics/test_question_presentation_audio_clock.gd`: real PCM interruption, replacement and exact restoration regression.
- `evidence/questions/question-visual-failures.json` and `.log`: structured cases and complete run log.
- `evidence/questions/question-presentation-audio-clock.json` and `.log`: speech lifecycle events, presentation state publications and complete run log.
- `evidence/questions/question-presentation-readiness.json` and `.log`: delayed readiness, cancelled owner, never-ready board and superseded transaction cases.
- Matching `*-run.json` files retain each final process exit code and elapsed runtime.
- `evidence/questions/manifest.json`: explicit provenance, run results, artifact checksums and source hashes observed immediately after verification.

## Reproduce

From the repository root, use a Godot Mono executable compatible with the project and a separate test user-data directory:

```bash
DOTNET_ROOT=/path/to/dotnet XDG_DATA_HOME=/tmp/labvolt-question-failures \
  LABVOLT_QUESTION_FAILURE_TRACE=/tmp/question-visual-failures.json \
  /path/to/godot-mono --headless --audio-driver Dummy --path . \
  --script res://tests/campus/academics/test_question_visual_failures.gd

DOTNET_ROOT=/path/to/dotnet XDG_DATA_HOME=/tmp/labvolt-question-pcm \
  LABVOLT_QUESTION_AUDIO_TRACE=/tmp/question-presentation-audio-clock.json \
  /path/to/godot-mono --headless --audio-driver Dummy --path . \
  --script res://tests/campus/academics/test_question_presentation_audio_clock.gd

DOTNET_ROOT=/path/to/dotnet XDG_DATA_HOME=/tmp/labvolt-question-readiness \
  LABVOLT_QUESTION_READINESS_TRACE=/tmp/question-presentation-readiness.json \
  /path/to/godot-mono --headless --audio-driver Dummy --path . \
  --script res://tests/campus/academics/test_question_presentation_readiness.gd
```
