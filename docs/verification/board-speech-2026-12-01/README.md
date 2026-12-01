# Physical whiteboard and speech capture verification

## Scope and environment

This report covers the physical teaching surface, teacher marker contact and interruption continuity, and authorized microphone sample capture. The tests ran on Linux with Godot 4.5.1 Mono and .NET 8. Native images use the OpenGL compatibility renderer with software rendering at 1280 × 720. They do not establish Windows microphone permissions, hardware microphone quality, production transcription accuracy, or Windows GPU performance.

The starting implementation was `windows-launcher` commit `ffe482029be8fe3813fa039ea227469b600a153a`. Speech production changes are preserved in checkpoint `17a5fbbd795123e60c6633baa99a70e31d43eca8`; the board and integrated curriculum source is preserved in `48df1265ba4e9a4de0bd591cf340469275ad0af7`. The evidence includes subsequent test-only teardown and background-expectation fixes. The enclosing report records the final verification commit.

## Changes and confirmed failure mechanisms

### One measured physical board

The former fixed teaching strip and whole-page scaling used estimated space rather than the actual occupied ink. The replacement measures each stroke object's bounds, subtracts occupied rectangles, and places readable content within the remaining surface. It retains the existing physical whiteboard and transparent teaching overlay. Physical event text contains educational prompts and released explanations; timers, answer controls and scoreboards remain in the event interface.

Concise `board_text` is separate from the authoritative narrated `fact`. Text wraps using the font's actual glyph metrics and paginates at a fixed 38-pixel body size; overflow is not hidden by reducing the whole page. Educational diagrams use measured widget extents and a separate diagram page when necessary. A region that cannot fit readable content produces an explicit layout diagnostic instead of overlapping existing ink.

The instructor's actual shoulder height and arm-plus-marker reach constrain automatic note placement. The board can use reachable upper space for taller instructors without stretching the hand. Commands without pixel coordinates receive measured automatic placement. Explicit commands reject unrelated overlap. Related diagram parts may share an explicit group or connect existing object IDs.

Student ink remains on the authoritative interactive paper. Its normalized points and brush width are converted into physical teaching-canvas reservations by a revision-cached native helper. Appends only measure new paths; erase/replacement revisions recompute them. The lower notes panel is reserved too. A bounded dense-ink fallback combines reservations within horizontal bands. Player geometry is not copied into teacher documents or AI context.

Moving or replacing existing teacher ink now produces explicit erase, travel and rewrite phases. Pauses retain the active phase and reveal position. Retired source strokes exist only for the transition and do not leak into the settled document. The renderer finishes exact phase boundaries, including the final erased and rewritten states. Completing an erasure or move immediately releases the invisible original bounds and refreshes the educational page once, including a page previously hidden for lack of space.

### Authorized speech survives quiet edges and stalls

Production NPC push-to-talk previously fed the natural voice detector without explicitly arming a manual utterance. This could lose quiet first words and end a held turn during a pause. The router now arms the target-specific explicit turn when push-to-talk begins and keeps its original PCM through release. Natural conversations retain the permitted pre-roll before onset.

Natural voice completion previously discarded the portion of the silence window beyond half a second. The implementation now preserves the complete already-recorded 1.5-second detection window, including below-threshold final phonemes. This adds no waiting beyond the existing silence detector. The established 240-millisecond push-to-talk release capture remains in place.

The shared device's previous four-second ring was insufficient for the reported approximately ten-second main-thread stall. It is now a bounded 16-second AudioEffectCapture ring. Normal drains retain their existing block and time budgets, while an authorized release drains the queued final frames. Idle consumers still discard private audio. Diagnostics expose queue peak, backlog, processing duration, ring size and discarded samples.

The native resampler already preserved raw samples when noise-gate classification changed. Tests assert byte-for-byte equality with the gate on and off, rather than weakening the gate. Target selection, cancellation, mute, deduplication, one-turn duration caps and teacher/classmate routing remain tested independently.

## Test results

| Test or fixture | Result and evidence |
| --- | --- |
| Measured board layout | 227 checks passed. Covers 16 non-overlapping formula objects, reachable area, automatic/explicit commands, physical moves, complete paginated text and long headings, event/page pauses, student reservations, and immediate reuse after completed erasure. |
| Equation board strokes | 4,604 checks passed across 49 examples and 2,009 reveal states. |
| Progressive presentations | 280 checks passed. Retained all 1,812 characters across 23 worked-example pages, preserved ±120-second late-join clock offsets and pause/reveal state, and avoided rebuilds across 1,000 unchanged refreshes. |
| Whiteboard snapshot | Passed. |
| Teaching presentation overhaul | Passed with the updated physical-surface assertion: transparent/hidden page background and intact measured educational prompt. Persistent ink, pause clocks, classroom event privacy and practice interfaces remain asserted. |
| Authorized microphone capture | 14 checks passed through the production router with synthetic PCM, covering quiet PTT, complete natural tails, 30-second cap, teacher and classmate targets, cancellation and gate equality. |
| Microphone turn reliability | Passed: quiet PTT, long pauses, silence completion, worker PCM, cancellation and per-peer duplicate protection. |
| Microphone resampler boundaries | Passed. |
| Microphone capture lifecycle | Passed using a synthetic generator through the real AudioServer bus, including independent consumers, settings pause, ready-device handoff, bounded recovery and idle discard. |
| Voice target privacy | Passed. |
| Shared microphone | Passed, including the legacy 62-second continuous activity path. |
| Local microphone sample | Passed local synthetic record/playback and the fixture transcription path. |
| Main-thread audio stall | Passed with clean teardown: measured stall 10,523 ms; 462,848 queued input frames at 44,100 Hz; zero discarded frames; 335,854 delivered PCM bytes. The authorized explicit drain took 110.039 ms after the artificial stall. |
| Full default voice pipeline | All 37 cases passed, exit 0. The original run recorded two teardown warnings; both affected fixtures received targeted follow-up fixes and passed again. See the warning accounting below. |
| Native board contact | Passed the unchanged 6 cm criterion: four samples, maximum 0.000001922 m. |
| Native equation contact | Passed the unchanged 6 cm criterion: five samples, maximum 0.000002146 m. |
| Actual Main AC/DC teaching fixture | 73 checks passed; see `main-teaching.json` and the table below. |

The native contact fixture required its curriculum-ready event before publishing a stage. Disabling the curriculum clock before that event correctly left the new lecture idle; explicitly delivering the event fixed the fixture without relaxing any contact assertions. A native contextual-arrow fixture also caught an overly conservative overlap margin during development. Validation now measures the actual stroked geometry and brush clearance, preserving a visible 10-pixel gap between adjacent shapes.

### Warning accounting and test cleanup

The original 37-case run is preserved unchanged in `voice-full-summary.json` and `voice-full/`. It reported ObjectDB exit warnings in `test_microphone_capture_lifecycle` and `test_voice_segment_benchmark`. These are not hidden by the suite's overall assertion PASS.

The microphone lifecycle test's verbose diagnostic identified stopped microphone/generator playback objects after its deliberate immediate device retries. The test now releases retained playback/stream references and allows AudioServer to retire the stopped streams while their bus still exists. Its targeted follow-up passed in 1.963 seconds with no warnings. The separate 10.52-second stall fixture also waits for normal source replacement before blocking gameplay and releases playback before destroying its capture bus; its final suite run has no warnings.

The voice benchmark's synthetic provider still had five 150-millisecond final-accounting coroutines outstanding when its fixture was freed. It now waits for the provider's pending count **after** recording the latency result, so the measured playback/latency assertions are unchanged. The saved verbose follow-up has its PASS marker and no ObjectDB, WAV, coroutine or timer leaked-instance warning. It still prints six unclaimed StringName diagnostics at engine shutdown: `correlation_id`, `request_id`, `_audio_ready`, `_cloud_audio_ready`, `delivered`, and `retry_count`. These remaining verbose diagnostics have not been promoted into a claim that every shutdown allocation is reclaimed. No production change was made for either fixture cleanup, and the full 37-case suite was not repeated after these targeted test-only fixes.

The physical-background follow-up passed in 2.412 seconds with no warnings. All three final board regressions also have no warnings. The only excluded engine errors are the three exact Linux messages for the repository's unavailable Windows CEF extension; the JSON records them explicitly.

### Actual Main physical teaching measurements

| Room | Marker/visible-ink samples | 95th percentile contact error | Maximum contact error | Moving route samples | Collision samples |
| --- | ---: | ---: | ---: | ---: | ---: |
| DC lab, Mr Phillips | 109 | 0.000000983 m | 0.000001020 m | 115 | 0 |
| AC lab, Mr Gusto | 107 | 0.000000983 m | 0.000001911 m | 194 | 0 |

Both rooms retained two settled objects, froze the exact interrupted reveal, resumed with continuous remaining time, and executed a contextual drawing only after the interrupted stroke completed. These are numerical contact measurements from the renderer and rig, not a claim about human-scale animation realism beyond the inspected images. The deterministic fixture's small loop/arrow is a contact and editing test, not a representative full lesson diagram.

The isolated seated board images were inspected at eye height 1.35 m and distances 6.5 m and 9.5 m. They show readable educational text, handwritten definitions and a fraction equation on one continuous white surface, with no overlap. The longer-distance sample is naturally smaller on screen. Images are evidence for those particular viewport and camera settings only.

The preserved captures are [the seated 6.5 m view](seated-6_5m.png), [the seated 9.5 m view](seated-9_5m.png), [the AC classroom contextual edit](ac-classroom-contextual-edit.png), and [the DC classroom contextual edit](dc-classroom-contextual-edit.png). Full numeric results are in [the Main fixture report](main-teaching.json), [the measured-page report](measured-board.json), and [the targeted verification report](targeted-results.json).

## Reproduction

Build the project with the repository's .NET SDK configuration. For each headless test, use an isolated `XDG_DATA_HOME` and run:

```sh
godot-mono --headless --path . --audio-driver Dummy --script res://tests/campus/academics/test_board_measured_layout.gd
godot-mono --headless --path . --audio-driver Dummy --script res://tests/campus/academics/test_microphone_authorized_capture.gd
godot-mono --headless --path . --audio-driver Dummy --script res://tests/campus/academics/test_microphone_frame_stall.gd
```

Use the same pattern for the existing regression filenames in the results JSON. Native tests require an X11 display:

```sh
godot-mono --path . --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/campus/academics/test_live_classroom_teachers.gd -- board-contact
godot-mono --path . --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/campus/academics/test_live_classroom_teachers.gd -- equation-contact
godot-mono --path . --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/campus/academics/render_lab_teaching.gd
LABVOLT_BOARD_RENDER_OUTPUT=/tmp/labvolt-board-render godot-mono --path . --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/campus/academics/render_board_measured.gd
```

Pass output is required in addition to exit status: Godot assertion/script errors can otherwise leave a misleading process result. Only the three known Linux startup errors for the unavailable Windows `cef_artifacts/gdcef.gdextension` are excluded. Unexpected script/resource errors fail the runner; teardown warnings are recorded separately and require inspection even when assertions pass. The synthetic stall intentionally blocks the test main thread for 10.52 seconds; do not run it during performance timing.

The screenshot and JSON evidence contains deterministic fixture content. No microphone recordings, credentials, user-data directories or local student identities are included.
