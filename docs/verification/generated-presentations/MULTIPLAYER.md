# Main multiplayer, preparation recovery and local audio clocks

The final run passed with **two native Main scenes, real loopback ENet, a local HTTP provider fixture, and actual Godot PCM playback**. It prepared seven selected ELM253 Week 1 requirements, delivered six through production completion receipts, crossed into the second main segment, and resumed the original narration after two concurrent human questions. The guest's verified audio clips were deliberately withheld for at least 450 ms. Its presentation clock remained frozen while its own audio was waiting.

This is integration evidence for a controlled source subset. The HTTP service returns test-authored presentation JSON, mocked semantic reviews, and synthetic one-second tones. No paid request, live model generation, real Kokoro inference, natural voice evaluation, or whole-week scientific validation was performed. Both processes use Godot's Dummy audio driver: their real mixer positions and consumed PCM frames are measured, but physical speaker output is not evaluated. The run exercises ordinary concurrent question answers; supplementary visual-question transactions have their own tests in [Supplementary explanations](QUESTION_FAILURES.md).

## Final result

The unchanged [runner result](evidence/network/main-result.json), [host metrics](evidence/network/host-metrics.json), and [guest metrics](evidence/network/guest-metrics.json) are preserved alongside a [compact derived summary](evidence/network/verification-summary.json).

| Check | Observed result |
| --- | --- |
| Host and guest execution | Both exit code 0, both expected PASS markers, no unexpected errors |
| Display and renderer | Both native X11; OpenGL compatibility; llvmpipe software Mesa; 1280 × 720, Low |
| Full runner wall time | 98.094 s |
| Source preparation | Seven strict compiled presentations, each with two narration beats, across two actual main segments |
| Preparation failure | Host remained in arrival with zero coverage and `presentation_repair_required`; guest sampled the failed state seven times |
| Recovery | One explicit retry; same session; accepted charge item and completed second segment retained; only missing requirements requested again |
| Actual instruction | Six production fact receipts; six guest presentations completed as audio; both beats observed for every completed presentation |
| Interruption | Three pauses and three resumes on each peer; both answers completed and original voltage narration serial 7 resumed |
| Controlled guest delay | 29 verified clips delayed; requested 450 ms; measured 461–549 ms |
| Guest waiting for local PCM | 38 actual-board samples; zero recorded scene-motion violations |
| Prepared-slide fixed inspection | **0 ms requested** |
| Real board readiness | 3,674 ms accumulated wall time, separately measured from fixed inspection |
| Software-rendered FPS | Host median 9, minimum 6; guest median 12, minimum 10 |

Three known Linux startup messages report that the Windows-only CEF GDExtension is unavailable. The runner lists these separately and rejects any additional engine or script errors. Full logs are retained as [host.log](evidence/network/host.log) and [guest.log](evidence/network/guest.log). Both peers exited normally before cleanup.

The FPS figures characterize this software-rendered environment and full scene workload. They are not a target-PC GPU benchmark or an improvement-versus-baseline result. HTTP request counts and usage fields in the raw metrics belong to the local fixture; they are not live generation latency or cost measurements.

## Actual source scope

The test selects seven of the 35 requirements in the shipped ELM253 Week 1 source. It preserves each selected fact dictionary unchanged, narrows objective membership inside a **test-only** source helper, and produces a distinct deterministic source version. Before Main starts, the exporter verifies equality with the original source facts, checks the prerequisite plan, and invokes the production strict presentation compiler. The [export validation](evidence/network/fixture-validation.json) records all seven successful builds.

| Actual source segment | Requirement suffix | Final representative run |
| --- | --- | --- |
| `objective:ELM253:1:quantities` | `concept:charge` | Prepared and delivered |
| `objective:ELM253:1:quantities` | `concept:current-and-charge-flow` | Prepared and delivered |
| `objective:ELM253:1:quantities` | `concept:ampere` | Prepared and delivered |
| `objective:ELM253:1:quantities` | `concept:voltage-and-energy` | Prepared and delivered; interrupted and resumed |
| `objective:ELM253:1:quantities` | `concept:resistance` | Prepared and delivered |
| `objective:ELM253:1:nodes` | `concept:electrical-node` | Prepared and delivered after the main-segment transition |
| `objective:ELM253:1:nodes` | `concept:series-path` | Prepared; representative stop occurred before delivery |

Each full requirement ID joins the segment ID and suffix with a colon. The source version used by all fresh requests was `b007a83dce3987be305c8932e0dda4040236442cc3e7f1ad308ec5eafb2da92e`.

The harness controls the selected source, arrival countdown, player movement, question submissions, fixture failures, and clip delay. It **does not insert taught-fact credit, complete minisegments, or advance lesson events manually**. The production runtime must earn the six delivery receipts. The final metrics intentionally retain `completed: false`: this is a representative instruction run, not completion of the full curriculum or assessment. Assessment preparation occurs through the production route, but the full assessment is not exercised.

The provider recognizes only the explicitly exported concept IDs. Unsupported fresh requirements fail instead of receiving unrelated fixture content. None of these authored payloads are finished templates selected by production play.

## Failure and focused retry

The first quantities portion returns one acceptable charge presentation and invalid remaining slides. Its automatic repair also fails. In parallel, the nodes segment finishes successfully. The host must remain in preclass preparation with zero delivered facts, and the guest must observe that state.

After an observable wait, the test invokes the actual retry action. It checks that the accepted first item, the other prepared segment, and the generation session survive. The five recorded fresh-plan requests establish the progression: initial quantities request, concurrent nodes request, failed automatic quantities repair, successful missing-only quantities retry, and the remaining quantities portion. Charge appears only in the initial request; the nodes segment is generated once. Every request retains the same session and source identity. These request envelopes and retained IDs are in `fresh_generation_evidence` in the [runner result](evidence/network/main-result.json).

Once preparation succeeds, delivery uses the real Faculty, SpeechPlayer, classroom board, public network projection, receiver, and lesson runtime. The guest measures the actual `TeachingBoard.slide_state`, rather than treating an incoming host snapshot as proof of a rendered or locally audible cue.

## Delayed guest playback and precise tails

The test-only guest SpeechPlayer subclass delays the availability of already verified received clips. It retains the production queue, clip validation, audio mixer, Faculty lifecycle callbacks, and renderer. Wall-clock checks enforce the requested minimum delay even when a SceneTree timer wakes early. Every released clip's measured delay is recorded.

Published cues can arrive before the guest has PCM. The production receiver buffers their serial, part, animation origins, and motion history, then projects the cue that corresponds to the guest's actual local audio sample. Canvas wall-clock extrapolation is disabled. Missing clips and pauses freeze the scene, and exact part-completion lifecycle samples preserve the final audio tail. A later host cue cannot force a delayed guest to skip an unheard earlier beat.

The final Main run observed 38 visible-board samples during local audio waits and no motion violations. The harness creates `scene_motion_while_local_audio_waiting` only upon a violation; its absence in raw metrics means the asserted violation list remained empty. The positive sample counter establishes that the condition was actually exercised.

The separate [PCM regression result](evidence/network/pcm-result.json) and [receiver trace](evidence/network/remote-clock-trace.json) exercise tighter timing boundaries with actual `AudioStreamWAV`, streaming generator buffers, public slide projection, the receiver, and the real rendering canvas. All **32 receiver checks passed**. The nested interruption regression also passed.

| Focused scenario | Verified behavior |
| --- | --- |
| Two host cues published before first audio | No visible beat advances during the initial PCM wait; canvas wall-clock playback remains disabled |
| Missing second 0.24 s clip | First beat freezes at its exact 0.24 s tail; the next beat remains withheld |
| Pause and resume during the second clip | The scene retains the consumed sample position and resumes with local audio |
| Final clip completion | Rendered scene ends at exactly 0.48 s despite the player resetting its active cursor |
| Older serial packet after a new utterance | The selected active utterance remains current |
| Growing streaming buffer | A 0.25 s prefix grows to 0.50 s; all 12,000 frames at 24 kHz are consumed and the scene reaches 0.50 s |
| Two nested answers | One final question-owner release drains both answer layers and restores the original narration |
| Automatic priority interruption | Restoring the interrupted answer preserves an unrelated outer manual pause |

The trace's pre-audio entry has `beat: -1` and a hidden scene origin at 0.24 s. That stored origin is not audible progress or a revealed beat. The regression checks that the hidden preview remains fixed; it does not require every retained origin to be numerically zero.

Within-part control anchors, changed scene geometry, loop history, late-join reconstruction, and conditional stop cues have complementary actual-canvas tests documented in [Engine and runtime](ENGINE_AND_RUNTIME.md). They are separate from the six presentations delivered by this Main run.

## Defects found before the final pass

The [historical defect excerpts](evidence/network/earlier-defects.json) retain their original outcome and source provenance separately from the final passing reports.

1. **The original lesson could remain suspended after two answers.** In the earlier native-host run, serial 7 paused at 0.257033 s. The inner answers played, but the final release restored only one suspended layer. The original remained on the stack with no question owner, queued work, teacher route, or active audio to release it. Explicit channel release now marks all existing suspended layers; automatic priority restoration still respects independent manual holds. The focused PCM test and final Main run verify the correction.
2. **A guest could animate before hearing its own audio.** The focused pre-fix reproduction delivered a playing host checkpoint at 0.1 s while the actual local SpeechPlayer had no PCM. After a 359 ms local wait, the actual canvas had reached 0.599643 s. The new receiver derives progress from local consumed samples. The final delayed two-native-peer run closes the transport path as well as the focused renderer path.
3. **A headless guest could register duplicate post-draw observers.** A later run reached both functional PASS markers but correctly failed the runner's engine-error gate. Headless readiness now follows an explicit logical path and skips native post-draw observers; invalidation also disconnects pending native observers. Native first-frame readiness retains its actual draw receipt. The dedicated readiness suite covers both modes, and the final native run has no unexpected errors.

The growing-stream duration cap and receiver history/revision behavior were also corrected during the receiver work. The focused PCM and canvas regressions establish those boundaries without presenting them as separate live-provider findings.

## Native captures

These are captures of actual Main render targets. The board textures are the same surfaces displayed in the classroom, not independently rendered fixture previews. Capture metadata preserves the presentation ID, beat, chair, camera position, board distance, and visible/highlighted elements.

![Host classroom after the transition into circuit nodes](evidence/network/host-room.png)

The host sees the guest seated in the same classroom after the second main segment begins. [Host capture metadata](evidence/network/host-room-capture.json).

![Guest classroom with the electrical-node presentation](evidence/network/guest-room.png)

The delayed guest has completed the local audio for the electrical-node presentation. [Guest capture metadata](evidence/network/guest-room-capture.json).

![Guest board surface for the charge presentation](evidence/network/guest-charge-board.png)

The charge scene labels positive protons, mobile negative electrons, and the coulomb unit; the subtitle identifies the controlled verification fixture. [Charge capture metadata](evidence/network/guest-charge-capture.json).

![Guest board surface for the electrical-node presentation](evidence/network/guest-node-board.png)

The final node board shows the two conducting nodes and parallel component branches. These captures establish rendering of the selected authored scenes; they do not validate arbitrary model output.

## Reproduction and source identity

Run from the repository root with a built Mono project, Godot 4.5.1 Mono, an available Xorg server, and free ENet/HTTP ports:

```bash
python3 tests/campus/academics/run_dynamic_lecture_network.py \
  --godot /absolute/path/to/Godot_mono \
  --dotnet-root /absolute/path/to/dotnet \
  --output /absolute/path/to/qa-evidence/fresh-main-delayed-native \
  --route room --timeout 420 --retry-failures \
  --course ELM253 --week 1 --teacher dr_volts \
  --representative --source-subset elm253-w1-quantities-nodes \
  --network-port 26370 --fixture-port 28773 \
  --native --xorg-display 124 --guest-audio-delay-ms 450
```

Omitting `--headless-guest`, as above, renders both peers. The runner creates isolated user data, exports and validates the fixtures before launch, starts the local HTTP service, checks both peer results and errors, and cleans up its processes. See the [harness instructions](../../../tests/campus/academics/DYNAMIC_LECTURE_NETWORK.md) for scope and options.

The focused regressions can run without the full Main scene:

```bash
export DOTNET_ROOT=/absolute/path/to/dotnet
export PATH="$DOTNET_ROOT:$PATH"
GODOT_MONO=/absolute/path/to/Godot_mono

"$GODOT_MONO" --headless --audio-driver Dummy --path . \
  --script res://tests/campus/academics/test_speech_nested_resume.gd

LABVOLT_REMOTE_AUDIO_TRACE=/absolute/path/to/remote-clock-trace.json \
  "$GODOT_MONO" --headless --audio-driver Dummy --path . \
  --script res://tests/campus/academics/test_remote_presentation_audio_clock.gd
```

The base commit at launch was `9ee4c32a6bfb642fb008d6d3accfb56060ddc25e`, with working-tree changes. That commit alone does **not** identify the final tested code. Both peer launch receipts record the same **36 source-file SHA256 hashes**. The [source provenance](evidence/network/source-provenance.json) preserves those maps, the focused PCM hashes, the fixture export hash, and a separate packaging-time confirmation that all recorded hashes still match the working tree. The packaged [manifest](evidence/network/manifest.json) hashes every evidence file except itself and distinguishes unchanged copies from derived summaries.

This evidence establishes preparation, recovery, actual playback ownership, rendered cues, representative source delivery, and loopback replication for the selected route. Internet variability, all other courses and weeks, full assessment execution, natural audio output, live-model latency/cost, and arbitrary generated scientific correctness remain outside this run's scope.
