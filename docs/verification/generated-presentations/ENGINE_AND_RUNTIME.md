# Procedural engine and classroom runtime verification

The procedural engine now supports generated, declarative compositions with measured motion, reusable geometry and deterministic checkpoints. Focused engine, transport and native first-frame regressions pass. The controlled real-Main benchmark also completed, but software rendering is slow in this environment and retained object growth across class cycles remains unexplained. This report distinguishes those observations from live-provider, scientific-model and target-hardware claims.

## Engine contract and scientific behavior

The existing version 1 architecture remains the entry point: `Document.compile`, `Document.quality_report`, `Playback.load_scene`, commands, checkpoints and the common canvas renderer. The generator consumes `Document.prompt_schema()` and the audit reads `Document.supported_capabilities()`. The [engine guide](../../../scripts/procedural_animation/README.md) contains the exact resource table and a working charge/current scene; the [document implementation](../../../scripts/procedural_animation/document.gd) is authoritative.

Scenes contain bounded data, never generated script. The limits include a 12,000-byte JSON document, 36 objects, 12 parameters, 12 measurements, a 1–180 second duration, 48 particles per source, 64 polyline vertices, and expressions of at most 144 characters with depth 8. Expressions expose approved numeric operations and constants without access to resources or arbitrary objects. The compiler additionally limits aggregate drawing complexity. General paths, groups, anchors, followers, keyframes, camera transforms, graphs, equations, tables, live values, electrical symbols and winding geometry share this contract.

Path motion uses normalized arc length. Detector measurements count actual events over `(start,end]`; sinusoidal motion accounts for reversals and excludes tangencies. Counters can distinguish net, forward, backward and total crossings. Stopwatches and derived quantities use the same simulation clock. A rate change records a piecewise history, preserving particle position and all previous crossings. Seeking and small-step playback agree, including across checkpoints and network transport. Replacing authoritative history clears cached measurement prefixes; it cannot silently reuse totals from a different history with the same length.

Measured values and dynamic captions share a formatter. It now builds scientific exponents explicitly because Godot's string formatter does not support `%e`. Regressions cover signed electron-scale values, very small and large magnitudes, rounding carry, zero, negative zero and nonfinite display fallbacks. The previously reported curriculum formatting error is absent from the clean rerun.

For a prepared presentation containing a single animation, the same focus transform governs both drawing and teacher-reference bounds. This expands the usable artwork without duplicating the title. Quality checks reject text-only scenes, undersized labels, several static bounds/overlap/contrast failures and unusable sampled graph domains. Explicit object visibility intervals are `[start,end)`; objects without an end remain visible at the final frame.

These tools do not solve arbitrary circuits, magnetic materials, transformer loading or logic propagation. The supplied topology, polarity, equations, units and ideal assumptions require source-grounded review. Larger charge packets must be identified as illustrative; direct electron charge counters enforce the elementary-charge magnitude. Derived expressions do not provide dimensional analysis. Followers use the authored path and do not track a simultaneously morphed route. Static quality checks and sampled graphs cannot certify every continuous parameter value or future AI composition. The [coverage report](COVERAGE.md) records separate composition and curriculum evidence.

## First visible frame before narration

`TeachingBoard.automatic_slide_ready(id)` previously checked renderer identity and visibility before the renderer had necessarily drawn. The native path now requires the relevant renderer's `draw` signal followed by `RenderingServer.frame_post_draw`. A generation and slide ID bind the receipt to that presentation. Hiding, clearing, replacing, deactivating, or revising the same slide invalidates it; invalidation also disconnects a pending observer. This adds no fixed delay.

The native regression uses the actual board and slide renderer, verifies immediate readiness is false, observes readiness still false during command submission, then reads actual red and replacement green pixels after the completed frame. It also tests interruption between draw and post-draw, disabled board viewports, unchanged refreshes and room reactivation. Native narration can proceed through the production zero-inspection gate only after the receipt. The trace records the initial configuration at frame 0 and acceptance at frame 1.

Headless sessions use an explicit `logical_headless` readiness mode and never claim a rendered frame. Their draw callback does not register a post-draw observer, because headless CanvasItem commands can occur without a subsequent rendered frame. Repeated headless revisions are covered separately. The native receipt verifies the board render target, not monitor scan-out or audible speaker output.

## Client audio projections

Remote viewers select already-published cues using their own consumed PCM or caption cursor. Each projected Canvas checkpoint has wall-clock playback disabled. The receiver retains authoritative scene revisions, so parameter edits reload the actual renderer, and applies within-part edits only after the listener reaches their audio anchor. It reuses `Playback.advance` to preserve loop and conditional-stop behavior.

Repeated host checkpoints cannot replace an unheard cue's original measurement history. A bounded origin checkpoint also lets a late viewer reconstruct the earlier cue after the host has already looped. Preview and audible playback use the same origin history. Streaming buffer prefixes are not treated as final audio durations. A history correction at an unchanged paused clock now triggers one Canvas/viewport redraw; an identical checkpoint does not trigger another.

## Focused verification evidence

Every packaged log is scanned for engine errors, script errors and assertion failures; an exit code or PASS marker alone is insufficient. The three Linux CEF extension-loading errors are retained as explicit environment exclusions. [The engine manifest](evidence/engine/manifest.json) records each log's hash, markers, exclusions and provenance. Historical runs are identified rather than presented as rerun on every later source change.

| Verification | Result and scope | Evidence |
| --- | --- | --- |
| Measured motion and formatting | 72 checks; events, reversals, rate edits, history replacement, checkpoints, hierarchy and display values. A 48-carrier, 120-second analytic seek took 77 µs in this run. | [Log](evidence/engine/measured-motion-format.log) |
| Dynamic curriculum formatting rerun | Five courses, 50 weeks, 802 facts; clean strict error scan. Provider is mocked; this is not live generation evidence. | [Log](evidence/engine/dynamic-curriculum-format.log) |
| First-frame readiness, native | 26 checks on X11; actual board pixel readback and generation invalidation. Relevant file hashes matched before/after the run. | [Trace](evidence/engine/first-render-trace.json), [receipt](evidence/engine/first-render-verification.json), [log](evidence/engine/first-render-native.log) |
| First-frame readiness, headless | Eight checks; logical readiness and four repeated revisions without native observers. | [Log](evidence/engine/first-render-headless.log) |
| Client receiver and actual Canvas model | 49 checks; scene revisions, future anchors, exact endpoints, delayed/late-join loop history, conditional stops and history-only redraws. Deterministic local sample cursors, not a native PCM/network test. | [Log](evidence/engine/receiver-geometry.log), [trace](evidence/engine/receiver-geometry.json), [verification](evidence/engine/receiver-geometry-verification.json) |
| Measurement transport | 22 checks through real two-peer ENet plus question/late-join restoration; 3 C agrees after restoration. Full update 3,188 bytes, delta 1,188 bytes for this fixture. | [Log](evidence/engine/measurement-transport.log) |
| Presentation transport | 50 checks with three peers in one SceneTree; first document 13,700 bytes and repeated state 940 bytes for this fixture. | [Log](evidence/engine/presentation-transport.log) |
| Fresh generation cancellation/recovery | 40 checks with a mock provider, including retention during cancellation and explicit resume of only missing work. | [Log](evidence/engine/fresh-generation.log) |
| Existing board and presentation integration | Procedural board, educational slide and interactive runtime checks pass. These are focused integration tests, not full-Main acceptance. | [Board](evidence/engine/legacy-animation-board.log), [slide](evidence/engine/educational-slide.log), [runtime](evidence/engine/interactive-presentation-runtime.log) |

## Controlled real-Main runtime benchmark

The unchanged [existing benchmark](../../../tests/campus/academics/test_classroom_runtime_benchmark.gd) ran all 17 workload windows and eight cleanup cycles with its documented defaults: six seconds per window and a three-second final cleanup observation. It captured 1,352 frame intervals over 99.63 sampled seconds in 144.74 seconds of elapsed wall time. The class was ELM253/week 1/Mr Bro with six deterministic NPCs. Automatic lecture progression was held; local captions, board commands, context retrieval, a controlled sine animation, inspector/export paths and 4,981 synthetic 20 ms PCM blocks exercised production callers. Live AI, external TTS and microphone hardware were disabled.

The run used native X11, Godot 4.5.1 Mono, the Low graphics preset, `gl_compatibility`, Mesa llvmpipe/LLVM 19.1.7, an AMD EPYC 9V74 host and four software-render worker threads. Frame rate was uncapped. The actual viewport was **1280 × 720**; Main overrode the fixture's initial 960 × 540 request. The [captured classroom image](evidence/runtime/classroom.png) records the measured view.

| Workload | Mean FPS | Median frame ms | P95 frame ms | Root render CPU mean ms | Static memory mean MiB |
| --- | ---: | ---: | ---: | ---: | ---: |
| No lecture | 16.95 | 57.29 | 73.75 | 40.58 | 565.36 |
| Instruction | 14.77 | 66.10 | 79.78 | 46.95 | 587.35 |
| Controlled animation | 14.15 | 70.17 | 85.72 | 48.91 | 588.63 |
| Questions | 14.49 | 67.86 | 78.39 | 47.60 | 589.14 |
| Active inspector, summary steady | 11.44 | 86.20 | 104.54 | 54.94 | 594.04 |
| Active inspector, raw steady | 12.14 | 80.83 | 96.82 | 51.75 | 596.70 |
| Export | 11.21 | 83.81 | 109.75 | 56.13 | 597.96 |
| After class cleanup | 18.48 | 53.15 | 61.91 | 36.76 | 604.20 |

The software-rendering cost is substantial. These are physical frame observations in this environment, without a baseline comparison or target-GPU prediction. Root rendering omits other viewports and setup; Godot's `TIME_PROCESS` monitor measures frame completion, not isolated script CPU work. Nested subsystem timers overlap and must not be summed. Short windows contain 56–104 frames, so the raw P99 and 0.1% tails often describe one frame.

Measured active-call means were 0.624 ms for `faculty_total`, 1.794 ms for `room_classes_total`, 0.418 ms for classroom simulation, 1.526 ms for publication, 0.325 ms for classroom views, 1.055 ms for student render/pose and 0.086 ms for speech playback. The 33 timed context probes averaged 3.727 ms and produced at most 12,601 characters. Inspector entry cost 228.446 ms, raw-view switching 31.275 ms and export preparation 77.782 ms. The corresponding summary and export windows included 398.680 ms and 262.649 ms maximum frames; class activation reached 803.759 ms. The full [summary](evidence/runtime/summary.json) preserves every window and operation.

Across cleanup cycles 1–8, nodes stayed at 29,870, resources at 1,127 and orphan nodes at zero. Retained engine objects nevertheless grew by 655 and static memory by 14.64 MiB. Objects continued growing after diagnostic sessions reached their cap of six; the allocation classes were not identified. After freeing Main, three nodes, zero orphans, 2,827 objects, 753 resources and 322.79 MiB remained, including caches and retained diagnostics. This verifies scene/node teardown, not absence of all memory leaks. [Raw measurements](evidence/runtime/result.json.gz) and [derived analysis](evidence/runtime/analysis.json) retain these limits.

## Source receipts and reproduction

The runtime benchmark captured HEAD `c5b039d4085289a0377cc0a95dacd898cd3ecdb0` plus the working-tree preparation-gap fix. Its [source receipt](evidence/runtime/source-receipt.json.gz) hashes all 1,784 relevant source files before/after; none changed during the run. It **predates the first-render receipt, numeric formatter, client audio receiver and history-only redraw fixes above**. Those later changes have their separate focused evidence; this report does not label the older performance measurement as a new measurement of them.

The new client caller has a separate small measurement: 200 warmed calls to `receiver.project` followed by actual `Canvas.show_checkpoint` took **13,114 µs total, or 65.57 µs per update**, with 64 retained cues and 32 utterance records. The resulting animation reached exactly four seconds and eight measured crossings. This includes receiver selection, bounded state copying, measurement evaluation and redraw scheduling. It excludes rasterization, PCM consumption, network transport and initial compilation, imposes no timing threshold, and is not included in the earlier real-Main benchmark. The receiver [trace](evidence/engine/receiver-geometry.json) retains the observations and limits.

The [runtime verification](evidence/runtime/verification.json) records the exact command and exclusions. The [single-run wrapper](evidence/runtime/run-final-benchmark.py) records Xorg setup, isolated user data and the existing runner helpers. Reproduce using the equivalent executable/tool paths, an available display, the same `seconds=6 cycles=8` arguments, and no simultaneous build/render/test workload. [Native engine output](evidence/runtime/engine.log) is retained.

Large raw JSON files are losslessly gzip-compressed. The [runtime artifact manifest](evidence/runtime/manifest.json) records both the packaged SHA-256 and the original bytes' SHA-256 and size, preserving the complete source receipt without duplicating it. The original capture hash list is also retained. No copying or compression is presented as a new test execution. Overall speech, startup, question and full-Main evidence is reported separately in [speech/startup](SPEECH_AND_STARTUP.md) and [question failures](QUESTION_FAILURES.md).
