# Speech, startup and diagnostics evidence

This package preserves the latest passing results from **26 distinct speech tests**, a two-process localhost speech transport test, native and headless menu startup checks, and **20 native diagnostics UI checks**. It also consolidates **33 selected presentation, curriculum and interaction regression tests**. These are named verification collections, not a claim that the entire repository test suite or every AI-generated curriculum presentation has been validated.

The logs and structured reports are under `evidence/speech`, `evidence/startup`, `evidence/diagnostics` and `evidence/regressions`. Each directory has a provenance manifest with original filenames, timestamps, SHA-256 hashes, selected source hashes and explicit evidence limits. Question-specific traces remain in `evidence/questions`; the other summaries reference that canonical copy.

## Speech behavior

All 26 selected speech results exit successfully with a PASS marker. The logs cover the following contracts:

| Area | Evidence |
| --- | --- |
| Actual playback clock | `test_speech_audible_sync`, `test_prepared_presentation_audio_clock` and `test_speech_playback_frame_stall` exercise actual Godot PCM playback, ordered cues, final clip boundaries and delayed frame processing. The final prepared-presentation trace reports **0.75 seconds of audio and 0.75 seconds of animation**. |
| Stream starvation and recovery | `test_speech_live_rebuffer` checks consumed frames and freezes progress while audio is starved. `test_speech_chunk_recovery` covers a failed middle chunk, bounded retry, exact caption fallback for that chunk, later audio and stale completion rejection. |
| Interruptions and resumption | Playback lifecycle, voice deadline and question PCM tests cover exact pause/resume, cancellation and delayed completion. The question trace preserves the original **1.0-second** lecture through two supplements and a nested replacement; see `QUESTION_FAILURES.md`. |
| Scheduling and routing | Speech scheduler, segment pipeline, route lifecycle and realtime buffer tests cover concurrency, deduplication, cancellation, bounded retries, sentence order and identity/session guards. |
| Persistent provider state | Cache and Kokoro profile/worker tests cover provider isolation, bounded cache storage and worker recovery. The selected worker regression reports six completed interactions, one cancellation, one worker restart and zero paid fallback requests. The worker fixture does not establish live Kokoro synthesis quality. |
| Sentence and subtitle handling | Sentence-boundary tests cover mathematical variables, SI units, person initials, titles, decimals and streaming lookahead. Subtitle tests cover audibility, stability and preference changes. |
| Integration and timing | Teacher player, synthesizer, long-delivery, integration and character timing tests exercise actual adapters and lifecycle signals using controlled audio/transcripts. They do not measure a real microphone, remote model latency or subjective voice quality. |

`evidence/speech/summary.json` lists every selected test and all 56 input attempts. Ten earlier failed attempts remain visible, with their logs under `superseded/`. These include earlier type-inference errors, an invalid checkpoint field in a question fixture, the prepared-audio boundary failure, a preferences assertion and an earlier worker-recovery failure. Later passing runs supersede those results; the earlier failures are not represented as successful runs.

The compact traces retain 21 events and 16 presentation publications for the prepared presentation, and 23 events, six playback observations and three published parts for the audible synchronization case. They use deterministic scenes and audio. No live AI/TTS provider or physical speaker-output quality claim is made.

### Localhost speech transport

`evidence/speech/network/` preserves the host and client logs and summary for `test_speech_audio_network.gd`. Both real ENet processes passed. The fixture checks segmented private voice delivery, identical PCM, interruptions, cancellation, session guards and deferred failure. Its provider is synthetic. This transport test is separate from the full Main classroom scenario and does not establish guest rendering quality or internet latency.

## Actual menu startup

The startup runner starts the repository's actual `relay/worker.mjs` through local Wrangler and its Durable Object implementation, verifies relay health, then starts the real `Main.tscn`. It uses isolated test data. This is the production relay implementation running locally, not a simulated success response.

The final .NET Debug build completed successfully in **4.144 seconds**, with **zero errors and one existing SYSLIB0014 deprecation warning** for `WebRequest.Create` in `launcher/KokoroInstaller.cs`. The build used existing restored dependencies. Its 794 covered production/menu source inputs stayed unchanged during execution. The build log and before/after source hashes are retained under `evidence/startup/final-build/`.

| Run | Result and observed behavior |
| --- | --- |
| Final native X11 menu capture | PASS, exit 0; game process **39.234 seconds**, menu runner **45.337 seconds**, complete source-verification wrapper **45.516 seconds**. Real pointer events open Singleplayer and Host Game, press Play, enter gameplay, and return through Leave to Main Menu. Both routes enable the player and mount faculty/student systems. Host Game receives an actual ten-character local relay room code. All **798** covered production/menu/configuration/resource inputs and the compiled-DLL entry match before and after the run. |
| Earlier native X11 menu capture | PASS, exit 0; game process **58.448 seconds**, complete runner **64.580 seconds**. Preserved as historical implementation evidence under `menu-native/`; the final native run above supersedes it. |
| Earlier headless menu routes | PASS, exit 0; game process **19.138 seconds**, complete runner **24.173 seconds**. Checks menu controls and application state, including Play routes and settings subpages. This run does not provide framebuffer evidence. |

The final native artifacts are under `evidence/startup/final-native/`. Its strict error scan reports zero unexpected errors; only the three known Linux CEF startup messages are excluded. A preceding **31.935-second** native game run also passed its menu checks, but `presentation_audio_receiver.gd` changed during capture as a coordinated fix landed. That attempt failed the source-stability acceptance gate, was retained under `superseded-source-change/`, and was replaced by the stable final run. The final smoke ran after the receiver and Canvas history-redraw corrections, with a fresh isolated profile, Xorg display 127, relay port 18877 and inspector port 19877.

The native captures use X11 and llvmpipe, and include the startup menu plus both entered gameplay sessions. They establish that the real controls reach a rendered playable world. They are not a Windows rendering-performance benchmark, a live remote-hosting test or a classroom AI demonstration. The room code shown in the host image belongs to the isolated local test relay.

Native source: `tests/menu_startup/render_gameplay_startup.gd`. Route source: `tests/menu_startup/test_menu_routes.gd`. Runner: `tests/menu_startup/run_menu_routes.py`. Their hashes and the relay source hashes are recorded in `evidence/startup/manifest.json`.

## Diagnostics selection and clipboard

The native diagnostics test passes **20 checks** using the actual `Window`, read-only `TextEdit`, pointer events and native clipboard. Diagnostic content is deliberately controlled, with a changing revision and enough rows to exercise scrolling.

It verifies that selected text and horizontal/vertical scroll remain unchanged while automatic refresh would otherwise run; focused inspection stays stable even after deselection; and refresh resumes after focus leaves. Clicking Copy report copies the entire visible snapshot, freezes automatic refresh and shows “Copied report.” Later updates leave both the frozen view and clipboard unchanged. Explicit Refresh now updates the view without replacing previously copied clipboard contents.

The final report records a **62-character selection**, **10,896 copied characters**, and a starting scroll position of **55 horizontally and 35 vertically**. Controls remain accessible at the minimum 540 × 400 window size. The fixture also verifies that its deliberately supplied authorization field is removed from displayed and copied diagnostics. The package includes the copied-state and minimum-size screenshots, trace, logs and source hashes. The game process takes **6.325 seconds**, with **12.452 seconds** for the complete native runner.

Source: `tests/campus/academics/test_voice_diagnostics_ui.gd`; implementation: `scripts/campus/voice/voice_diagnostics.gd`.

## Related regressions and earlier failures

`evidence/regressions/summary.json` consolidates the latest result for each test from `presentation-core`, `presentation-core-final`, `fresh-and-questions`, `lecture-regressions-final` and `question-failure-regressions`, plus the clean targeted numeric-formatting rerun. Together they contain 43 attempts covering 33 distinct tests, with five earlier failed attempts preserved. The summary retains all attempts, selected artifacts, test-source hashes and non-CEF diagnostics. A later canonical question PCM run is referenced without duplicating its trace.

The retained tests cover fresh generation and bounded repair, compiled slides, physical annotation actions, question transactions, curriculum routing, interruption budgets, unattended lecture lifecycle, privacy, board snapshots and character response accounting. Some tests intentionally exercise legacy authored fixtures or compatibility controls. Their old fixture counts, including 178 prepared examples and 12 initial-curriculum quality fixtures, are not evidence that the new fresh-generation path has rendered every course concept. Exhaustive source routing and the nine representative rendered compositions are documented separately in `COVERAGE.md`.

One earlier `test_dynamic_curriculum` run emitted PASS with exit 0 but also logged an unsupported format-character error in `Playback.formatted_value`. The formatter now constructs explicit exponent notation instead of using unsupported `%e` formatting. The subsequent targeted rerun passes with a clean log; it is recorded as a separate attempt and selected as the final result. The original PASS-with-error remains preserved and flagged. Its replacement is backed by the engine verification receipt and strict log scan; that receipt did not separately retain a numeric process exit code.

## Provenance and limits

The selected speech, transport, startup, diagnostics and regression logs contain only the three known startup errors for the unavailable Linux CEF extension. Earlier errors remain visible in the attempt histories and retained logs. A bounded sensitive-value pattern scan found no credentials in the packaged text artifacts. User-data trees, identity keys, configuration files, character memory stores and relay databases were excluded.

Top-level source hashes were observed during packaging after the historical runs. They are not before-and-after source pins for those original executions. The final build and final native startup receipts separately retain actual before/after hashes, input scope and changed-during-run checks. The manifests preserve original artifact hashes and timestamps so results can be traced without claiming that later source edits were included in earlier tests. Screenshot evidence comes from the native framebuffer; deterministic test inputs are always identified as fixtures.

The reusable native runner accepts `--godot`, `--dotnet-root`, `--wrangler`, `--output`, `--native`, `--xorg-display`, `--script` and `--expected-pass`. Use `tests/menu_startup/render_gameplay_startup.gd` with `MENU_STARTUP_RENDER PASS` for native menu capture, or `tests/campus/academics/test_voice_diagnostics_ui.gd` with `VOICE_DIAGNOSTICS_UI PASS` for the diagnostics UI. Default arguments run the headless menu route check. Speech tests require Godot Mono and isolated test data; `run_speech_audio_network.py` runs the separate host/client transport fixture.
