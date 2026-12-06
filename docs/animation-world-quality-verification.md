# Animation World quality and diagnostics verification

Verification date: 2026-12-06. Original reported build: `2ee09f0402edd0ff9f2ae992607f28c64a3eae21`. Development branch: `dev/animation-world-quality-diagnostics-20261206`.

## What this evidence establishes

The native renderer tests below exercised real Godot drawing, font layout, nested 3D viewports, isolated frame capture and deterministic reconstruction. The historical replay test used the actual retained provider responses from the four supplied failure reports. It did not replace those responses with ideal scenes or approve their educational content.

The new rendering regression scenes are explicitly authored engineering tests. The generation and UI fixtures use authored responses over a loopback HTTP provider and synthetic speech data. None of these tests is a fresh live model evaluation, a paid TTS trial, or evidence that the four original requests now generate complete approved explanations. The original source, review outcomes and preview status remain part of the record.

The implementation contracts are in [presentation evidence](../scripts/campus/academics/presentation_evidence.gd), [isolated rendered review](../scripts/campus/academics/rendered_presentation_review.gd), [diagnostic packages](../scripts/campus/academics/animation_world_diagnostics.gd), and the [Animation World interface](../scripts/campus/ui/animation_world.gd). The accompanying tests are [native rendering diagnostics](../tests/procedural_animation/test_rendering_diagnostics.gd), [historical replay](../tests/procedural_animation/test_recorded_rendering.gd), [native spatial behavior](../tests/procedural_animation/test_spatial_v2.gd), and [speech normalization](../tests/campus/ai/test_speech_transcript.gd).

## Test results

The final rendering run used Godot 4.5.1 Mono, .NET 8, the OpenGL compatibility renderer, software OpenGL and an isolated dummy Xorg display. Test processes had isolated user data and the Dummy audio driver. The three existing Linux CEF extension-loading messages were the only known environmental errors excluded by the runner; unexpected script, parse or runtime errors remained failures.

| Test | Result | Scope |
| --- | --- | --- |
| `test_rendering_diagnostics.gd`, native | PASS, 67 checks, 7.99 s | Actual unit text, outlines, arrow/text intersections, graph simulation clock, event selection, timing holds, complete contact-sheet thumbnails, isolated state, native cutaways, projected motion, and fresh 2D/3D frame reconstruction |
| `test_recorded_rendering.gd`, native | PASS, 31 checks, 11.59 s | All five available historical selected scenes; 18 full-resolution frames per scene; recorded audio/caption timeline mapping; retained source provenance |
| `test_spatial_v2.gd`, native | PASS, 57 checks, 2.11 s | Existing native spatial regression coverage |
| `test_rendering_diagnostics.gd`, headless | PASS, 46 checks | Compiler, geometric, timing and event-selection assertions; no claim of pixel rendering |
| `test_speech_transcript.gd`, headless | PASS | Safe equivalent forms accepted; changed words, values, units, signs, negation and extra speech rejected; precise short-utterance mismatch diagnostics |
| `git diff --check` | PASS | No whitespace errors in the checked working tree |
| `python -m py_compile tests/procedural_animation/run_native_checks.py` | PASS | Native test-runner syntax |
| Full debug ZIP, native | PASS, 83 checks | Successful, partial, semantically rejected and structurally failed runs; native 2D/3D evidence; malicious archives and payload references; byte-exact review-image import/re-export; final-write cancellation |
| Fresh-process ZIP replay, native | PASS, 19 checks | Actual imported source, graph values, clocks and camera/geometry; selected original JPEGs versus newly rendered frames with mean RGB error below 0.002 |
| Full debug ZIP and fresh replay, headless | PASS, 80 + 9 checks | Bounded archive/metadata admission and exact declarative replay; unavailable rendering explicitly recorded |
| Animation World UI, native | PASS, 121 checks | 1280×720 and 960×600 layouts; actual warning glyph pixels; readable inspector space; candidate inspection; export/import/re-export; original review evidence; saved speed; superseded-import race and empty imports |
| Animation World UI, headless | PASS, 112 checks | Same functional workbench interactions without claiming screenshot evidence |
| Menu startup, Singleplayer and Host Game | PASS, headless and native | Isolated saves, actual local Worker/relay, physical native pointer input, gameplay control and hosted room receipt |
| Generation / playback / reliability | PASS, 129 / 60 / 164 checks | Real loopback HTTP, authored provider/TTS fixtures, all 28 actual historical requests, scoped repair, targeted retry, cancellation, deadlines and evidence retention |
| Compiler/model regression | PASS, 107 checks | Formula bounds, curve normalization, derived dependencies, dual clocks, shared trajectories and numerical diagnostics |
| Geometry V2, native | PASS, 3,041 checks | Actual native geometry and bounds integration |
| Visual regression fixtures, native | PASS, 25 fixtures / 412 checks | Reported subjects plus unrelated-topic fixtures through the real renderer |
| Shared classroom presentation regressions | PASS, 10 suites | Fresh generation, minisegment plan, curriculum contract, semantic flexibility, educational slide, generated fixtures, interactive quality, audio receiver geometry, remote audio clock and presentation transport |
| Godot Mono compilation/import and .NET build | PASS | No unexpected project script/import errors; the full C# build reports only the pre-existing Kokoro WebRequest obsolescence warning |
| CI definition | Updated | Development and primary branch workflow includes original replays, native evidence, full ZIP safety/fresh replay, workbench, classroom and startup checks; remote outcomes are recorded on the associated GitHub run/PR |

The rendering run wrote `verification/rendering-final/results.json` under the task verification directory. Each case has its own `native.log`. The historical replay directory contains `recorded-rendering-results.json` and, for each subject/scene, individual JPEGs, chronological contact sheets, and `motion-and-frames.json`. These are generated verification artifacts rather than checked-in replacement animations.

Final integration evidence is in `verification/animation-world-final`, `ui-inspector-final`, `ui-inspector-headless`, `review-evidence-native`, `review-evidence-headless`, `geometry-visual-native-final`, `shared-presentation-final`, and the isolated menu-startup directories. The package tests use a second Godot process with a fresh profile for replay. The UI checks also start a new generation during the import function's responsive frame yield, ensuring that a stale import cannot strand the new generation in its busy state.

### Reproducing the native rendering checks

Use an imported/built checkout and a compatible Godot Mono runtime:

```bash
python tests/procedural_animation/run_native_checks.py \
  --godot /path/to/Godot_mono \
  --dotnet-root /path/to/dotnet \
  --display 101 \
  --output /path/to/verification/rendering-final \
  --cases test_rendering_diagnostics test_recorded_rendering test_spatial_v2 \
  --timeout 160
```

`--display` starts a dedicated dummy Xorg instance. Omit it when a native display is already available, including under `xvfb-run`. Headless runs cannot supply native frame evidence and deliberately report that limitation.

## Historical sources and measured defects

The sanitized originals live in [the recorded failure fixtures](../tests/animation_world/recorded_failures). Several pretty-printed selected-candidate snapshots in the old reports replaced nested keyframes with the literal string `[depth limit]`. Those snapshots cannot be compiled safely. Complete provider/effective JSON strings survived elsewhere in the same reports, so each `reconstructed_candidates` entry identifies that retained payload by request ID and SHA-256 source reference. Original truncated records remain preserved. No missing keyframe values were guessed.

Five selected scenes were available for actual replay: one RLC scene, one cycloid scene, and all three tennis scenes. The failed induction-motor run had no safe selected preview. Its original source and errors remain regression inputs; the historical replay test does not fabricate a successful motor scene.

### Recorded generation baseline

These are the original reports' measurements, not newly generated results. Costs are the recorded estimates, not verified account charges.

| Original run | Requests | Elapsed seconds | Estimated USD | Selected historical scenes available |
| --- | ---: | ---: | ---: | ---: |
| Series RLC | 5 | 132.433 | 0.150143 | 1 of 3 |
| Tennis topspin | 13 | 294.525 | 0.259084 | 3 of 3, unvalidated overall |
| Rolling cycloid | 5 | 97.101 | 0.112741 | 1 of 3 |
| Induction motor | 5 | 154.274 | 0.176903 | 0 of 3 |
| **Total** | **28** | **678.333** | **0.698871** | **No fully approved run** |

No live provider key was available for this task. There is therefore no valid new-model before/after success-rate, request-cost or latency comparison. Local replay timings measure compiler, renderer and test execution; they must not be substituted for provider generation performance.

All five replayed scenes were explicitly marked `rendered_not_reapproved`. They used the recorded narration-part durations, pauses and playback speed. The capture produced **90 individual 1600 × 700 images**, plus captioned contact sheets and numerical motion samples.

### Series RLC

The original `rlc.vg` and `rlc.ig` graph objects were authored at 414 × 171 logical units. The graph renderer reserves 112 vertical units for titles, tick values and axis labels, leaving a 59-unit plot. In the actual 1600 × 700 presentation, each plot measured approximately **389.70 × 71.85 pixels**. This explains why valid graph objects could still present a visually shallow waveform. The mapping is preserved; the readability finding requests layout review or resizing and permits intentional secondary insets.

The four original current vectors reached only **32.89 displayed pixels** in the sampled sequence and legitimately approached zero during reversal. Their small size against the light wires was a visibility problem; making a quantitative vector longer would change its meaning. The renderer now supplies a contrasting halo around the same arrow geometry, preserving the endpoint and zero-vector behavior.

The frequency readout's original default width was 120 logical units; the actual font width of the full number and `Hz` was approximately 122. The native replay now records its full **148.57-pixel** width at a **36.53-pixel** displayed font size and visibly preserves `0.151 Hz` through `0.239 Hz`. The dedicated regression additionally uses a deliberately narrow 40-unit readout and checks actual native unit pixels beyond the previous clipping boundary.

This replay remains the historical first-scene preview. It does not establish that the missing resonance explanation, conditional phase relationships or complete requested concept coverage have been regenerated or approved.

### Tennis topspin

In the original third scene, `bounce.spin_left` crosses `bounce.spin_label`. The new evidence found approximately **30.52 square pixels** of shaft/head overlap in **19 samples**, between presentation times **57.653 and 61.759 seconds**, corresponding to scene time **2.105 to 3.895 seconds**. The check intersects the actual transformed arrow polygons with text bounds; it does not rely on a large diagonal-arrow bounding rectangle.

The same source contains an abrupt replay reset. At presentation time 76.8118 seconds / scene time 9.9, the gray marker is near `(873.07, 565.14)` pixels. At presentation time 77.0 seconds / scene time 10.0, it is near `(343.33, 479.89)`. That is about **536.56 pixels over 0.18824 seconds**, reported as **2850.46 pixels per second** for the marker and associated gray-ball parts. The following beat is named `replay`, but the old source has no explicit transition metadata. The report therefore flags the displacement for review instead of asserting that the intended physical bounce has that speed. Explicit new reset/replay transitions are excluded from ordinary physical velocity summaries.

The old report recorded two `speech_transcript_mismatch` failures for “Now compare two shots.” It did not retain the actual returned transcript or normalized tokens. The historical cause cannot be classified as incorrect speech, transcription, Unicode formatting or strict normalization from the available evidence. New failures retain bounded normalized expected/actual text, token counts, the first differing token and the exact acceptance rule. Formatting-only differences do not relax checks for changed numbers, signs, words or negation. Invisible separators are treated as boundaries so `not<separator>able` cannot silently become `notable`.

### Rolling cycloid

The original preview was replayed with its recorded source and timeline. The marked point produced approximately **1284.44 pixels** of sampled travel and a maximum sampled speed of **185.95 pixels per actual presentation second**. The hub produced approximately **1010.02 pixels** of sampled travel and a maximum sampled speed of **93.32 pixels per second**. Stationary introductory and inspection intervals remained present. These measurements demonstrate why an origin-only or keyword-only movement test is insufficient; they are not independent proof of no-slip geometry or of an exact cusp occurring between samples.

The deterministic appearance regression verifies that dark tire fill can retain its artistic meaning while a contrasting outline makes its edge visible. The historical rejected repair is retained separately rather than rewritten into a clean teaching example.

### Three-phase induction motor

The historical source's curve/schema failures are covered by the compiler and repair regressions. There is no fabricated historical render. The native 3D regression is a separate authored engineering scene that verifies reusable hollow/open shells, a radial repeated assembly, a shaft, a unique moving marker and camera framing of complete groups. It is not a claim that the original AI response represented induction, slip or torque correctly.

## What the new renderer evidence records

Readout drawing and bounds use actual font metrics, including units and optional backgrounds/padding. Physical object bounds remain separate from visible outlines and source-polarity glyphs, so an appearance change does not move mechanical pivots or attachments. Polarity signs use fixed positions outside the source, change shape as well as color, and show neutral zero at zero voltage. Curved paths and arcs can expose a directional arrowhead at the actual revealed endpoint.

Frame selection reserves coverage across narration beats before filling the remaining budget with events. This was necessary: a priority-only implementation could spend most of an 18-frame budget on early label/keyframe reveals and omit later RLC beats. Additional candidates come from visibility boundaries, authored keyframes, inspection starts/ends and bounded numerical probes of scalar sign changes, vector reversals and extrema. `frame_selection` reports candidate counts, selected counts, uncovered beats, omitted candidates and probe limitations.

Individual frame metadata includes scene/beat identifiers, complete narration, validation status, source, resolution, presentation time, neutral timeline time, scene and simulation clocks, parameters, derived values, numerical errors, visible IDs, clipping and label/arrow overlap evidence. Captions on contact sheets include an excerpt when the full narration is too long; the complete wording remains in metadata.

The timeline preserves measured narration-part durations and per-part inspection holds. Actual presentation seconds account for playback rate. The physical demonstration clock excludes deliberate inspection holds and resumes continuously afterward. When no measured timeline exists, the export explicitly labels representative estimates.

Motion summaries use displayed pixels per actual presentation second. Native 3D captures include world positions, rotations, scale, visibility, the real camera, projected positions and framing checks. Native motion metrics use the selected native frames and include authored world units separately from displayed pixels.

Capture creates its own production renderer, players and viewports. It does not seek the live player, record the desktop, play speech or call a provider. Invalid structural source is refused; a semantic rejection does not prevent safe diagnostic capture. Cancellation and byte/frame limits are explicit.

### Fresh reconstruction comparison

The native test serializes the authored 2D source to JSON, parses it into a fresh source, recompiles it and creates a new renderer. It compares the first and last captured images against the original capture. The same process is repeated for the native 3D cutaway scene.

The assertion requires a **mean absolute RGB channel difference below 0.002**, sampling every fifth pixel in each direction after JPEG decoding, with matching image sizes. Thus the stated tolerance is **0.2% of the full channel range**, not a claim that every pixel is identical. Clock and parameter values are checked as well. A unique marker and a rotation rate that avoids symmetry at every frame interval make actual visible 3D motion testable. Both fresh reconstruction comparisons passed.

The separate end-to-end ZIP test also passed: a fresh Godot process imports the package, recompiles its selected scenes, reproduces the saved timing, and compares the first and last newly captured frames of both the planar and native 3D scenes against the original ZIP JPEGs using the same tolerance. Numerical positions, graph/readout values and clocks are compared with an absolute tolerance of 1e-6 or relative tolerance of 1e-9, whichever is larger.

## Separate core performance measurement

The compiler/playback benchmark measures the actual caller path: `Playback.seek`, transformed poses and bounds, 97-point formula graph sampling, and particle geometry. It uses four retained fixture workloads (`c_flytrap`, `h_rabbit`, `m_rlc`, `p_rectifier`), 12 warm-up samples per scene, 240 measured samples per scene, 960 samples per round and five rounds, alternating baseline/current order.

The recorded median totals were **452.605 ms before** and **482.243 ms after** per 960 samples: approximately **0.472 ms → 0.502 ms per sample**, a **6.55% increase**, with checksum difference **0.0**. This is bounded added evaluator/diagnostic support cost, not a measured speedup. It does not measure live generation latency, provider cost, GPU frame time, the ZIP writer or large-scene export memory. The original result is `verification/model-benchmark/result.json`; its scope must remain separate from the native rendering timings above.

## Using the diagnostic package

1. Open Animation World's **Debug report**, or use the playback area's **Export Full Debug Package** button. Export records the currently selected playback or diagnostic candidate, its status and source, generation/repair history, timing and isolated visual evidence. Progress and **Cancel Export** remain available.
2. When export succeeds, use **Open Export Folder** and upload the single ZIP for investigation. The manifest lists file sizes, SHA-256 checksums, capture status, approval status and actual omissions. Ordinary bounded frame sampling is described in `visual_analysis.json`; it is distinct from a failed or dropped capture.
3. To reproduce it locally, choose **Import Debug Animation** and select the ZIP. The importer validates the package and recompiles the declarative source. Imported scenes remain diagnostic and receive no classroom credit. Playback uses retained timing and captions without calling speech or generation providers.
4. Use the timeline, pause/replay, previous/next beat, ±5 seconds and single-frame controls to inspect the state. **Scenes and Objects** exposes the scene ledger, source/state and exported measurements. **Compare candidates** lists retained versions for the selected scene; **Preview candidate** permits only structurally safe source and keeps an explicit diagnostic status. **Return to animation** restores the selected result.
5. **View Captured Frames** opens the package's optional local HTML viewer. It shows recorded images with narration, scene selection, timestamps and metadata. It does not recreate a native 3D engine. The ZIP also contains the viewer at `preview/playback.html` for use beside its extracted image files.

The archive includes exact selected animation data, timeline, summarized report, generation evidence, individual full-resolution JPEGs, contact sheets, review images and sampled visual analysis. **Audio is not included.** Native offline replay uses captions and the retained timing; no WAV/PCM, microphone recording or paid speech request is needed. The standalone frame viewer is an image sequence rather than an encoded video.

Import restores the original playback rate. The complete original scene ledger—including missing or blocked scenes—remains available, together with request/repair history. Re-export preserves the original report as provenance and retains original review JPEG bytes. The importer checks ZIP paths, file sizes/hashes, schema versions, JSON depth/node counts, image dimensions, safe source compilation and bounded reference expansion before accepting the package. It never opens imported HTML; **View Captured Frames** creates a new viewer from validated image data.

## Limits

Finite sampling cannot prove arbitrary mathematics, locate every contact or cusp exactly, resolve every high-frequency rotation, or establish that a projected 3D point is visible through an occluder. Interpolated sign-change times are estimates. Symmetric geometry can look unchanged even when its transform rotates. Graph and text findings are evidence for contextual review, not a replacement for educational or scientific judgment.

The original drafts still contain their historical omissions, rejected narration/geometry and unvalidated material. The historical replay verifies preservation and renderability, not a new approval. There were no fresh live model/TTS calls in the rendering work, so production success rate, quality, latency and spending improvements require separately identified live trials.

The native results were obtained in a Linux software-rendered environment. They do not establish Windows hardware frame rate, real speaker output or live speech quality. Existing Windows build/release checks remain applicable. Commit references, merge outcome and observed remote check status are recorded in the delivery report and GitHub history.
