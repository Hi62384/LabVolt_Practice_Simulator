# Classroom AI context and inspector verification

## Confirmed causes

At baseline `ffe482029be8fe3813fa039ea227469b600a153a`, the character
request path copied the complete supplied context, then attempted to fit the
24,000-character input limit by removing entries from six top-level memory
arrays. That could not remove rendering geometry nested under
`teaching_step.board_note`. The preparation and provider-context paths also
duplicated this geometry before the request was rejected.

The classroom inspector created two `TextEdit` controls for every tab and
serialized/populated hidden raw editors during ordinary summary refreshes.
Large text buffers therefore incurred substantial CPU and engine-object costs
even when Raw JSON was disabled. The isolated measurement below demonstrates
temporary UI allocation and retention. It does **not** establish that every
reported classroom hitch or the entire application's memory growth had this
one cause.

## Changes

- `classroom_ai_context.gd` builds provider documents for planning, instructional
  delivery, ordinary conversation, academic questions, and visual generation.
  It preserves identity, current emotional and academic restrictions, the
  current message, required educational facts, units, and recent conversation.
  Board context contains semantic object IDs, labels/text, positions, bounds,
  and writing/erasing state. Rendering coordinates stay on the host.
- Context reduction removes complete optional retrieval entries rather than
  slicing JSON or required facts. Both the context input and the actual
  serialized HTTP envelope are measured. Character input remains limited to
  24,000 characters, instructions to 20,000, and their complete wire envelope
  to 44,000. Segment planning/review envelopes are limited to 24,000 characters.
  Required content that cannot fit causes an explicit error before dispatch.
- The inspector uses one visible expandable summary or one explicitly
  requested raw editor. Event pages contain at most 40 events. Raw text is
  bounded to 64,000 characters; larger material remains in full exports.
  Collapsed rows create their descendants only when expanded. Unchanged section
  revisions do not rebuild controls. Closing or hiding the window releases its
  temporary views.
- Routine live snapshots capture the visible section. Explicit capture and
  export still capture the complete diagnostic document. Low-cost overview
  and transition recording continues while the inspector is closed.
- Export serializes and writes a detached bounded snapshot on a worker thread.
  Worker code does not traverse scene nodes or live session dictionaries.
  Export sanitization removes unrelated conversation histories, personal
  records, credentials, audio buffers, and assessment answer keys.
- Segment diagnostics include generated plans, current minisegment, individual
  concept progress, delivered narration, validation, revision history, and
  fallback/generation state.

## Equivalent inspector fixture, before and after

Both runs used Godot **4.5.1 Mono** in headless mode, the same synthetic session,
100 medium-sized entries in each of the 15 sections, and 150 recorded events.
The baseline used the original inspector and log implementation from
`ffe4820`. The benchmark isolated UI rendering; report replay was not invoked.
The timings measure synchronous UI construction/refresh, not GPU frame rate.

| Measurement | Baseline | Updated |
| --- | ---: | ---: |
| Initial build, show, and refresh | 3,309.700 ms | 17.742 ms |
| Additional engine objects while open | 152,037 | 292 |
| Additional static memory while open | 1,045,247,348 bytes | 1,912,704 bytes |
| Raw editors allocated in summary mode | 15 | 0 |
| Ten unchanged refreshes, minimum–maximum | 38.823–49.841 ms | 0.007–0.073 ms |
| Additional objects after freeing inspector | 11 | 13 |

The final allocation regression additionally recorded 650 synthetic events, verified
the 600-event retention bound, exercised paging, explicit raw mode, tab changes,
an asynchronous focused export, expanded a large authored curriculum on demand,
preserved those expansions after refresh, and ran eight reopen/close cycles. The
object count after each close was exactly **1,746** in that final test run.

## Real Main comparison

The complete native, same-workload comparison against `ffe4820` is recorded in
[the Main performance report](verification/classroom-runtime-2026-12-01/README.md),
including raw frame samples, process/render/physics counters, source hashes,
screenshots, exports, and eight classroom/inspector cleanup cycles. The original paired runs passed, and the updated side was repeated on the exact
final runtime source against that earlier baseline. This final follow-up also
passed; it is not an immediately adjacent pair. This used native X11 and llvmpipe software rendering, with six seated
NPCs, actual board edits and captions, character context construction, and the
production C# PCM processor receiving synthetic audio.

Opening the curriculum summary took **4,385.547 ms before / 176.161 ms final**;
switching to raw JSON took **4,635.319 / 22.312 ms**. In the separate steady raw
window, observed frame rate was **0.71 / 12.14 FPS**. Closing the inspector retained
about **2,354 / 618 MB** in Godot's static-memory counter. Both versions returned
to three nodes and zero orphan nodes after freeing Main.

Ordinary active-classroom FPS was **13.28 / 12.56** on this software renderer;
the large improvement concerns diagnostic overhead. The final observation
does not demonstrate higher ordinary rendering FPS. Eight cleanup cycles do not
prove that every possible long-running leak is absent. The detailed report
explicitly records the small remaining per-class object-count rise, bounded
session retention, remaining opening/export costs, and environment limitations.

These results demonstrate removal of the inspected allocation and refresh
problem. They do not predict the user's GPU FPS or prove that no other scene,
animation, audio, filesystem, or networking cost remains.

## Context and transport checks

A synthetic mature-memory fixture with 90 long retrieved memories and a
24-object board containing 9,216 geometry points produced:

| Measurement | Characters |
| --- | ---: |
| Original serialized context plus player message | 238,376 |
| Reduced semantic context plus player message | 22,152 |
| Actual final serialized HTTP envelope | 23,166 |

The test verifies preservation of the full current question, character identity,
personality, required explanations, formulas, variable definitions, units,
assessment restrictions, and semantic board state. It verifies that host
geometry and memory storage are unchanged by reduction. Additional negative
cases reject irreducible required facts and oversized instructions before any
request is sent. An escaping-heavy input tests optional-memory reduction against
the complete wire envelope; an escaping-heavy segment request verifies its
24,000-character serialized limit.

The six loopback HTTP groups pass: host client, teacher AI, evaluation, character
transport, character background generation, and text streaming. Their provider
responses and reported usage are authored fixtures. This is protocol, accounting,
and cancellation evidence, not live teaching-quality or real token-saving proof.

The transport suite contained seven stale assertions expecting obsolete extra
moderation calls and dialogue regeneration for a provider's optional emotion.
The unchanged `ffe4820` implementation failed the same seven assertions. The
tests now assert the current single joint request, host-owned final emotion,
separate assessment classification, and exact provider-reported usage.

## Integration and regression results

Passed with the production Godot Mono runtime:

- `test_semantic_context_budget.gd` — semantic reduction, immutable host data,
  exact wire sizes, escaping, and pre-dispatch rejection.
- `test_classroom_debug_allocation.gd` — lazy UI allocation, paging, retained
  memory bounds, asynchronous export, and repeated opening/closing.
- `test_classroom_performance_capture.gd` — frame aggregation, bounded history,
  export filtering/redaction, opt-in audio handling, and receipt replay.
- `test_lecture_debug_live.gd` — **422 checks, zero failures**, using the actual
  Main scene, ordinary and formal classrooms, delivered local narration,
  physical board edits, interruption/resumption, inspector controls, asynchronous
  exports, host/guest permissions, and input restoration.
- `test_character_interaction_pipeline.gd` — **72 checks**.
- `test_character_dossier_pipeline.gd` — **43 checks**.
- `test_character_request_accounting.gd`.
- `test_character_memory_summaries.gd` — **35 checks**.
- `test_teacher_hearing_context.gd`.
- `test_character_stream_progress.gd`.
- `run_natural_voice_gameplay.py` — **24 checks, zero failures**, real Main
  routing, character memory, and playback with synthetic PCM and a loopback
  STT/character/TTS provider.
- `run_speech_audio_network.py` — both host and client pass through actual ENet
  audio transport, with a synthetic speech provider.

Linux runs report the repository's Windows-only CEF extension as unavailable.
The passing runs above had no GDScript parse or runtime errors. No private
gameplay export, microphone recording, or live AI credential was used in these
tests. Real microphone accuracy, live generated educational quality, Windows
CEF operation, and seated-view visual quality require their respective
independent verification.
