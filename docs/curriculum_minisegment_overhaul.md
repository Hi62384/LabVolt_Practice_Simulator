# Curriculum and classroom overhaul: implementation and verification

This change replaces runtime generation of weekly lecture curricula with permanent course data, then generates and executes a complete teaching plan for one main segment at a time. Required educational content is independent of teacher personality. Personality controls how that content is taught. Completion depends on successful delivery receipts, with separate records for independent material, practice and demonstrated understanding.

The starting primary branch was `windows-launcher` at `ffe482029be8fe3813fa039ea227469b600a153a`. Work is preserved on `codex/predefined-curriculum-minisegments-20261201`. This report describes the implementation, observed verification, and remaining limits; detailed machine-readable evidence is linked below.

## 1. Confirmed causes and corresponding changes

| Confirmed mechanism | Change and resulting behavior |
| --- | --- |
| Existing authoritative packets were sent to AI to construct the weekly curriculum, although the course sequence was already known. | Permanent ordered curricula load directly from packaged data. The old whole-week request purpose, prompt, generated-curriculum cache and associated APIs were removed. |
| A method selection and one delivered paragraph could stand in for a broad instructional objective. | Main segments now contain separate conceptual, formula, application and misconception requirements. A complete validated minisegment plan covers those requirements before playback starts. Individual successful receipts determine progress. |
| Independently weighted activities could produce disconnected instruction. | Teacher traits and activity preferences inform the complete current-segment plan. Existing activity executors remain available; random per-packet selection is no longer the primary predefined-lecture planner. |
| Stale delivery identity could collide with a replacement plan's reused minisegment ID. | Each installed plan has a monotonic instance identity in addition to source, segment, minisegment and cursor guards. A cancelled or replaced action cannot complete the new plan. |
| Character context copied presentation geometry before attempting to reduce optional memories. Nested board geometry survived the reduction and exceeded the input budget. | Purpose-specific semantic projections preserve required educational content and character identity while excluding stroke geometry, rendered pages and duplicate state. The final serialized HTTP envelope is checked before dispatch. |
| The inspector populated hidden raw editors and eagerly built descendants of collapsed summaries. | Only the visible summary or explicitly requested raw view is built. Child rows are created on expansion, unchanged revisions are reused, event histories are paged, and temporary views are released on close. |
| Board placement relied on estimated space and a narrow fixed region; whole-page scaling reduced readability. | Placement measures actual glyph and ink bounds, excludes existing teacher and student ink, uses readable pagination, and respects the instructor's measured reach. |
| Manual speech was passed through onset detection without an explicitly armed turn; natural completion cut part of the recorded quiet tail. A four-second ring could not retain a ten-second stall. | Push-to-talk arms an authorized target-specific turn before onset detection, recorded quiet edges remain intact, and the capture ring is bounded at sixteen seconds. Existing release capture remains in place. |

The earlier user's private diagnostic exports were not present in this workspace. The reported 10.52-second freeze, 88,000-to-303,000 object rise and 0.87-to-2.84 GB memory rise were treated as observations to investigate, not independently reproduced historical measurements. The new controlled comparisons below establish the behavior of the exercised paths.

## 2. Permanent course data

The packaged [requirements catalog](../assets/campus/curricula/lecture_requirements.json), [concept projection](../scripts/campus/academics/curriculum_concept_catalog.gd) and [predefined curriculum loader](../scripts/campus/academics/predefined_curriculum.gd) cover all lecture-content weeks exposed by the five providers.

| Course | Content weeks | Main segments | Required teaching items | Concept explanations |
| --- | ---: | ---: | ---: | ---: |
| ELM253 | 11 | 48 | 229 | 120 |
| ETY155 | 12 | 41 | 169 | 81 |
| DGS266 | 8 | 24 | 88 | 47 |
| MTH147 | 9 | 38 | 136 | 63 |
| MTH255 | 10 | 38 | 180 | 89 |
| **Total** | **50** | **189** | **802** | **400** |

The 802 teaching items include concepts, formulas and relationships, applications and worked examples, and misconception corrections or recaps. The data retains the existing 130 main topic rows, 50 provider applications and nine MTH147 recaps. Requirements include substantive explanations, explicit prerequisites, terminology, relevant variables and units, completion criteria and source references. There are 212 references to relevant earlier concepts and 167 references supporting retained applications; these are educational relationships rather than an artificial dependency on every preceding paragraph.

Validation rejects unknown prerequisites, cycles, later-week prerequisites within the same course, incorrectly ordered requirements, omissions and changed main-segment order. Cross-course prerequisites are validated for reachability and cycles; their unrelated week numbers are not compared. Relevant earlier prerequisite text is supplied to the segment planner without claiming that the student mastered it. Thirteen explicit formula requirements close gaps in the existing summaries, including exponent/logarithm domains, determinants, complex arithmetic, trigonometric relationships, RC transients, decibel ratios and overlapping probability events.

The audit used the authoritative material actually present in the repository. Original document names remain provenance references; a reference does not mean a missing original PDF or slide deck was independently inspected. [The curriculum report](predefined_curricula.md) records source provenance, validation details, native exam contexts and retained laboratory behavior. MTH255's missing course metadata was also fixed so ordinary lectures consistently enter the predefined-curriculum path.

ELM253 Week 1 now has these fixed main segments:

1. Electrical quantities and measurement.
2. Circuit nodes and current paths.
3. Voltmeters, ammeters and safe connection.
4. Measurement range, resolution and accuracy.
5. Predicting current, power and parallel load.
6. Worked application and interpretation.

They contain 35 required teaching items. The first segment separately addresses charge, current, amperes, voltage and energy, resistance, measurement units, alternating current, RMS, an application and a misconception. A brief overview of voltage/current/resistance cannot satisfy all of them.

## 3. One complete teaching plan for the current segment

[`segment_minisegment_plan.gd`](../scripts/campus/academics/segment_minisegment_plan.gd) owns the plan contract. Its input includes the current segment's full requirements, relevant prerequisite material, actually delivered concept IDs, compact teacher traits and mood, supported executors, participants, clarification requests and completed activity counts. It does not generate the entire lecture at startup.

Each minisegment has a stable ID, method, educational purpose, ordered concept IDs, earlier-minisegment dependencies and complete narration. Optional fields contain concise board text, a supported diagram or validated procedural visual, actual independent material and a task, or a grounded practice question. The AI chooses the activity count and grouping; there is no fixed lecture duration or universal sequence. A structural safety bound permits up to 96 minisegments, with at most three connected teaching requirements in one minisegment. These are validation ceilings, not requested plan lengths.

Structural validation checks coverage, prerequisite order within and between minisegments, substantive explanations, supported actions, question grounding and usable independent material. A separate bounded semantic review receives the requirements and actual planned instruction. It must return an explicit decision for every reviewed item. Rejected plans receive precise feedback and retain valid portions where possible. Two failed generation attempts lead to a complete local plan built from the authoritative requirements; required material is never silently skipped.

The local fallback is also teacher-sensitive. Low-effort or low-knowledge teachers use source notes and accessible independent examples; more technical teachers use detailed explanations, formulas, examples and available drawings. All 189 stages were validated with both Mr Bro and Dr Volts, giving 378 complete local plans. These fallback plans use between one and eleven minisegments according to the material; that range is an observed result, not a hardcoded template.

### Delivery and adaptation

The concept ledger distinguishes planned content, generated content, delivered instruction, accessible independent material, assigned practice, attempted practice, unassessed understanding and requested clarification. Installing a plan earns no delivery credit. A question earns no teaching credit. Assigning an exercise does not prove an attempt, and an explanation does not prove understanding. Independent work contains the actual reading/example and a concrete task, displayed through the existing presentation system; its completion is gated by that presentation rather than a bare instruction to read.

A main segment advances only after its plan finishes and its required teaching receipts exist. Speech or visual failures, cancellations and obsolete callbacks cannot grant completion. Failed narration is bounded and recorded. Students can still complete a class after incorrect answers or declined participation; the game does not impose an artificial mastery gate.

Questions preserve the pending narration, board reveal and activity state. Clarifications are inserted into the remaining plan with revision history, leaving completed instruction intact. Insertion is limited to two clarifications per concept and twelve per plan. A question about an unsupported future concept cannot insert premature teaching credit. The actual classroom run for Dr Volts exercised an inserted clarification in the second segment, producing revision 2 while the other completed plans retained revision 1.

## 4. ELM253 Week 1 execution comparison

Two full Main-scene sessions used actual ENet host and guest processes, ordinary classroom admission, production presentation executors, concurrent human questions, a real classroom practice activity, authored assessment questions, grading and saved official progression. Mr Bro ran headless; Dr Volts additionally ran through native X11 rendering and physical board writing. Both peers in both runs exited successfully without unexpected engine or script errors.

**Provider boundary:** these runs used an authored local HTTP fixture, mocked semantic-review responses and one-second synthetic TTS tones. Runtime plan provenance is `ai` because it passed through the AI transport/validation path; this does not mean a live model authored the test response. They establish execution, sequencing, receipts, adaptation and transport, not live instructional quality or voice quality. Their elapsed times and rendering rates are not a controlled comparison of the teachers.

| Observed execution | Mr Bro | Dr Volts |
| --- | ---: | ---: |
| Identical main segment IDs | 6 | 6 |
| Identical required teaching item IDs and successful receipts | 35 / 35 | 35 / 35 |
| Completed minisegments, including activities/clarification | 42 | 37 |
| Notes consultations | 35 | 0 |
| Independent examples with displayed material | 6 | 0 |
| Detailed explanations | 0 | 34 |
| Physical board drawings | 0 | 2 |
| Individual practice activities | 1 | 1 |
| Assessment questions | 6 | 6 |
| Actual NPC assessment submissions | 1 | 4 |
| Official progression and persisted result | Passed | Passed |

The tested assessment responses intentionally differed: the host scored 91.67% and the guest 8.33%, matching independently calculated expected scores. Incorrect student responses did not prevent completion. [The comparison JSON](verification/curriculum-minisegments-2026-12-01/elm253-teacher-comparison.json) verifies identical segment and requirement IDs; the accompanying delivery reports preserve all executed plans and narration.

### Example complete first-segment plan

This is the **executed Dr Volts fixture plan**, not a claimed live-model result. Each row depends on the preceding instructional row where applicable; the complete stored plan retains exact stable IDs and narration.

| ID | Educational content | Executed activity |
| --- | --- | --- |
| m1 | Charge and coulombs | Detailed explanation |
| m2 | Current as charge crossing a point; closed conducting path | Conductor drawing and narration |
| m3 | Ampere and average-current relationship `I = ΔQ/Δt`, with units | Detailed explanation |
| m4 | Voltage as energy per charge; `1 V = 1 J/C` and sign convention | Detailed explanation |
| m5 | Resistance, ohms and energy transfer to heat | Detailed explanation |
| m6 | Measurements must identify quantity and unit | Detailed explanation |
| m7 | Alternating polarity/direction and instantaneous values | AC waveform drawing and narration |
| m8 | RMS procedure and equivalent heating in a fixed resistor | Detailed explanation |
| m9 | Distinguish `2 C / 1 s = 2 A` from `3 J/C = 3 V` | Detailed explanation of the worked example |
| m10 | Current is not consumed; RMS is not signed average or universally peak/√2 | Detailed explanation correcting the misconception |
| m11 | Apply the explained source material to a concrete question | Individual practice |

For example, m8's delivered narration explains squaring the instantaneous values, averaging over a cycle and taking the square root; it connects that procedure to why opposite signs cancel in an ordinary average but do not cancel heating. Mr Bro's corresponding first segment used ten note consultations, an independent worked example and a practice activity. The production schema also accepts valid connected multi-concept groupings; tests reject reversed prerequisites and superficially compressed coverage.

### Formal route and rejected-provider recovery

**Assessment policy update — December 3, 2026.** The following run records the
earlier explicit assessment retry. Commit
`9ac371dd8dbc0deea010450433b5621c2591b690` later introduced preclass candidates
and bounded source-validated local assessment recovery. Current full-source
failure injection verifies the explicitly labelled `validated_local` paper,
reconciliation with delivered facts, objective coverage and the ordinary
assessment lifecycle. It does not claim that the recovery paper is AI-authored.
Successful-provider runs still require AI-authored papers; a failed recovery
without a usable paper remains a failure. These assessment changes do not
relax fresh presentation generation or its separate explicit-retry scenario.

A separate complete formal Main/ENet run selected Bill teaching ETY155 Week 1 through the actual schedule. It passed all four main segments and 18/18 required teaching receipts. Two injected initial plan failures led to one complete validated local fallback; the remaining segments used the normal planned path. Three deliberately rejected assessment drafts were followed by one explicit preparation retry and a successful fourth draft. Both human grades matched expected results (83.33% and 16.67%), three NPCs submitted, and official progression and persistence passed. Both peers exited 0 naturally after 173.393 seconds, without cleanup termination or unexpected errors. The [formal result](verification/curriculum-minisegments-2026-12-01/ety155-formal-recovery-run.json) and delivery report retain the evidence. This run also used local provider fixtures and synthetic speech.

## 5. AI context, inspector and performance

Semantic projections retain exact required explanations, equations, variable meanings, units, current questions, personality and relevant restrictions. Optional memory entries are removed whole. Character input is bounded at 24,000 characters, instructions at 20,000, and the complete serialized envelope at 44,000. Segment plan/review envelopes are bounded at 24,000. Unavoidable excess required content produces a clear pre-dispatch error rather than truncation or repeated invalid requests.

The mature-memory/large-board fixture measured **238,376 characters before projection, 22,152 characters of semantic input and 23,166 characters in the final HTTP envelope**. The test verifies preservation of required content and immutable host geometry. Those are character measurements, not billed-token savings. Escaping-heavy inputs test the actual wire envelope, not just an estimate of its fields.

The inspector now exposes the fixed curriculum, current and completed plans, current execution, concept ledger, delivered narration, board actions, validation, personality, revisions and fallback reasons through expandable summaries. Large histories are paged at forty events; raw text is generated only on request and capped at 64,000 displayed characters. Full sanitized JSON/text and focused exports remain available. Export serialization and file writing operate on detached snapshots in a worker; scene objects remain on the main thread.

The final runtime was measured in an isolated native Main run against the retained
`ffe4820` baseline. All 32 recorded runtime-file hashes matched the implementation
worktree (`48df126` plus the final completed-activity-counts prompt field); the
engine, software renderer, viewport, fixture hash, workload, and population matched.
The baseline came from the earlier paired run, so this final-source follow-up is
**not an immediately adjacent comparison**.

| Measurement | Original baseline | Exact final runtime |
| --- | ---: | ---: |
| Open curriculum summary | 4,385.547 ms | 176.161 ms |
| Switch to raw JSON | 4,635.319 ms | 22.312 ms |
| Export button callback | 4,851.822 ms | 124.926 ms |
| Active raw inspector FPS | 0.71 | 12.14 |
| Active raw inspector p95 frame time | 2,214.79 ms | 92.86 ms |
| Static memory after closing inspector | 2,353.9 MB | 618.2 MB |
| Ordinary active classroom FPS | 13.28 | 12.56 |

The final run passed in 89.2 seconds. It demonstrates removal of the large
inspector allocation and refresh overhead; it does not demonstrate a general
rendering-speed improvement. Opening/export still have bounded main-thread costs
(the largest final export frame was 219.1 ms). Eight class cleanup cycles kept
29,870 nodes and zero orphan nodes, with a small 89-object increase per cycle
near the end. A similar increase existed in the baseline. Its allocation source
and long-duration bound remain unverified; this is not established as an unbounded
leak. The growth did not survive Main teardown: both versions returned to three
nodes, zero orphan nodes and similar residual object counts. Full samples, intermediate observations, source hashes,
screenshots, and limitations are in the
[Main performance report](verification/classroom-runtime-2026-12-01/README.md).


The isolated inspector allocation regression also passed eight reopen/close cycles with the same 1,746-object closed-state count each time. The full Main benchmark retains raw frame samples, frame percentiles, CPU/render/physics counters, objects, memory, nodes, cleanup cycles and source hashes. It distinguishes temporary UI allocation and retained resources from permanent leaks; short controlled runs do not prove the absence of every long-running leak.

See [context and inspector details](classroom_context_inspector_verification.md) and [the complete native performance report](verification/classroom-runtime-2026-12-01/README.md).

## 6. Physical whiteboard and microphone verification

The physical board remains one continuous writable surface. Actual glyph/ink extents drive placement and fixed-size pagination. Existing player strokes reserve space through a revision-cached C# occupancy helper; geometry is not duplicated into AI context. Erasing and moving ink releases the correct occupied regions once the transition completes. Automatic placement uses the teacher's shoulder and arm-plus-marker reach, and contact remains tied to the visible stroke.

Measured-layout, long text, equations, diagrams, event content, selective erasure, student ink, moves and interruption/resumption fixtures passed. Equation strokes passed 4,604 checks across 49 examples and 2,009 reveal states; progressive presentations passed 280 checks while retaining all 1,812 characters across 23 pages. The actual Main AC/DC teaching fixture passed 73 checks, including walking routes without collisions, continuous interrupted writing and contextual edits.

Native marker-contact tests retained the original six-centimeter acceptance limit and observed maximum errors below 0.000003 m. These are renderer/rig coordinate checks, not an independent claim of photorealistic arm animation. The seated images at 6.5 m and 9.5 m were inspected for legibility and overlap. The separate full ELM253 Dr Volts run exercised two physical educational drawings through the complete lecture.

Authorized microphone tests passed quiet onset, quiet endings, natural pre-roll, retained release audio, exact PCM equality with classification gating on/off, target changes, cancellation, mute, one-turn deduplication and duration limits. A real AudioServer fixture deliberately blocked the main thread for **10.523 seconds**, retained **462,848 frames at 44.1 kHz**, recorded **zero discarded frames**, and delivered **335,854 PCM bytes** to the downstream capture path. This is synthetic audio through the production capture pipeline, not a hardware microphone recording or evidence of recognition accuracy.

[The board and speech report](verification/board-speech-2026-12-01/README.md) contains numeric evidence, screenshots, exact tests and the distinction between initial teardown warnings and clean targeted follow-ups. No private microphone recording, credential or user gameplay export is committed.

## 7. Verification inventory

| Area | Observed result |
| --- | --- |
| Permanent curriculum integrity | 2,746 checks across all 50 content weeks, 189 segments and 802 requirements. |
| Complete local plans | 378 plans: every segment with Mr Bro and Dr Volts. |
| Teacher invariance | 196 checks across all 21 profiles. |
| Assessment alignment | 555 checks, 50 authored fixture papers and 150 independently solved operations. |
| Minisegment state machine | Passed valid variable-size plans, inadequate-plan rejection, semantic repair feedback, cancellation/stale callbacks, no premature advance, exact interruption and bounded insertion. |
| Broad lecture components | All 35 selected cases passed; 33 passed initially and two stale expectations were corrected and passed targeted reruns. The separate live inspector case passed 422 checks. |
| Default voice regressions | All 37 cases passed. Two initial fixture teardown warnings received targeted cleanup follow-ups; retained verbose StringName diagnostics are documented. |
| HTTP protocol regressions | All six groups passed: host client, teacher AI, evaluation, character transport, background generation and text streaming. |
| Main natural voice | 24 checks passed with synthetic PCM and local STT/character/TTS responses. |
| Real ENet speech | Host and client passed actual multiplayer audio transport with a synthetic provider. |
| Formal recovery | ETY155: both peers passed, 18/18 receipts, bounded local fallback after two rejected plans, assessment recovery after three rejected drafts, saved progression. |
| Full ELM253 lectures | Mr Bro and Dr Volts: both peers passed, 35/35 receipts, all six segments, real assessment, official progression and persistence. |
| Curriculum/explanation restart | Separate write/read processes passed nine checks each; permanent data loaded locally and validated explanation variants survived restart. |
| Final menu smoke | Passed isolated Singleplayer and Host Game Play routes using the actual local Worker/DurableObject relay and native rendering; exit code 0, no unexpected errors. Button signals drive this fixture, so this result is not a new physical-pointer usability claim. |
| Native C# build | Matching Godot 4.5.1 Mono / .NET build passed with zero warnings and errors. |

On Linux, the runners explicitly identify the three exact startup errors for the repository's Windows-only CEF extension. All other script/engine errors, assertion failures, missing pass markers and timeouts fail verification. Software-renderer feature/V-Sync warnings remain environment messages. A pass marker alone was not accepted for the end-to-end runs: clean peer exits and result JSON were checked too.

## 8. Limitations and recovery references

The final evidence does not establish live AI pedagogical quality, real transcription accuracy, real TTS listening quality, Windows CEF behavior or hardware-GPU frame rate. The controlled Main benchmark is a short before/after comparison, not a many-hour soak test. Ordinary active-scene rendering remains expensive on this software renderer, so the inspector improvement must not be described as a general rendering fix. The native two-peer ELM253 run also ran concurrently with another integration test; its FPS is functional evidence only, not a performance benchmark.

Native exams and practical labs retain their existing academic paths. Automated receipt simulations cover every supported content week; complete networked lecture runs specifically cover ELM253 Week 1 and the ETY155 formal recovery case. Real original document availability and live classroom outcomes require their own verification.

Published intermediate checkpoints, each verified through GitHub before continuing:

- `a5e1ced07dfc1f0fe76b0d75c881f40228f92009` — bounded AI context and on-demand inspector views.
- `17a5fbbd795123e60c6633baa99a70e31d43eca8` — authorized microphone onset and quiet release capture.
- `48df1265ba4e9a4de0bd591cf340469275ad0af7` — permanent curricula, complete segment plans, delivery guards and unified physical teaching.

The final verification checkpoint and merge commit are available in the development branch history and the merge PR targeting `windows-launcher`. No history was force-pushed, and no unrelated branch changes were overwritten.
