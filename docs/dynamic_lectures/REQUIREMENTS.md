# Dynamic lecture completion audit

Baseline: `7f2113be9978c8041daefb2bd4f4773446741e06` on `windows-launcher`.
The complete user-supplied specification is preserved in [SPECIFICATION.md](SPECIFICATION.md).
This is a working audit. A row is not verified merely because code exists.
Implementation details, evidence scope and measurements are recorded in
[VERIFICATION.md](VERIFICATION.md).

| Specification sections | Required outcome | Initial finding / verification gate |
| --- | --- | --- |
| 1–4 | Integrated, curriculum-driven lifecycle | Existing coverage coordinator present; formal offline/custom-duration routes still retain timed teaching. |
| 5, 10, 12–13 | Permanent distinct teaching profiles and extensible custom activities | Preferences embedded in lesson planner; audit all roster profiles and actual executors. |
| 6–7 | AI-authored meaningful ordered curriculum, trusted requirements and prerequisites | Existing request divides old stages through `segment_ends`; replace and validate independently. |
| 8–11, 24 | One-at-a-time weighted actions with coverage and repetition safeguards | Existing local selector; extend profiles/eligibility and verify statistical distributions. |
| 9, 15 | Every teaching method delivers grounded, understandable material | Verify actual delivery, directed questions, formula explanations and worked examples. |
| 14, 21 | Real between-segment events with limits, scoring and validated questions | Existing event infrastructure; audit missing modes, participant eligibility and teacher activities. |
| 16 | Completion-driven continuous narration | Existing speech lifecycle; verify cancellation, fallback, callback timing and bounded preparation. |
| 17–18 | Physical structured board operations and readable optional slides | Single replaceable note; extend stable objects, selective erasure, aligned marker paths and layouts. |
| 19–20 | Human/NPC questioning and exact interruption/resumption | Existing conversation and board pause systems; test every action and both entry routes. |
| 22 | Only actually delivered required facts count | Strengthen validated fact identity and reject undelivered/cancelled coverage. |
| 23 | Actual authored validated mixed assessments, math, fair marking and 1,200-second ordinary timer | MTH evidence excluded; incomplete/failed plans silently retain course-engine papers; delivery failures can consume assessment time. |
| 25 | Versioned user-data caches, useful prefetch, bounded requests and measured efficiency | Verify cache provenance, stale-response guards and diagnostics; never write runtime content to project resources. |
| 26 | Shared lecture coordination for formal/room classes | Shared plan exists; align readiness/distribution and remove inconsistent entry behavior. |
| 27 | Immersive, readable classroom UI | Native render verification at multiple sizes required. |
| 28 | Host authority, efficient safe snapshots and reconnect handling | Formal snapshot currently publishes activity wholesale; replace with public fields. |
| 29 | Preserve voice, memories, NPCs, labs, exams, progress and freeplay | Targeted existing regressions plus menu routes required. |
| 30 | Native gameplay, two peers, fixtures, failure and performance tests | Pending; fixture and live-provider evidence must be reported separately. |
| 31–32 | Complete integration and final acceptance audit | In progress; do not declare completion while material gaps remain. |

## Baseline checks

- Native C# build: passed with zero warnings and errors.
- Live provider credentials: not assumed available; local fixtures are not live OpenAI evidence.
- Original source files and unrelated changes are preserved. Development uses a dedicated branch with verified remote checkpoints.

## Implementation checkpoint (work in progress)

The current development branch contains the new source-backed topic generator,
prerequisite validator, actual authored assessment engine, independent C#
numerical validation, persistent content caches, permanent teacher profiles,
event registry and executors, structured board documents, and shared lifecycle
readiness/distribution rules. This checkpoint is **not final acceptance**.

Current evidence includes all 50 lecture weeks across five courses passing
source coverage and grouping validation; 9,600 seeded teaching choices;
authored numerical, rubric, privacy, persistence and retry tests; and both
required menu Play routes through the actual local Worker relay. Both the
headless menu test and native pointer-input/render test passed without startup
script errors. Native rendering uses Linux llvmpipe software rendering; the
repository's three Windows-only CEF extension diagnostics are explicitly
recorded by the test runner.

Both native two-peer classroom routes have passed teaching, interruptions,
assessment distribution, both human submissions, actual NPC submissions,
grading, official progression and persistence. Final native progressive
presentation, worked-example, erasure and actual-Main combined lap checks also
pass. The corrected CI classroom/reconnect fixtures and both complete
injected-failure/retry lifecycles also pass. Final audit corrections wire all
21 curriculum specialties, invalidate changed teacher-profile caches, size the
curriculum output budget from measured token counts, and preserve real questions
during narration failure. A stale formal retry-status label correction, physical
fraction/power stroke verification and final menu checks remain open.
Rendered physical marker reach and classroom paper readability now pass native
checks; the remaining integrated gates and final acceptance audit remain open.
Model-content fixtures and mocked semantic review are never treated
as evidence of live OpenAI quality. No real OpenAI credentials were supplied to
these isolated test profiles.

## Detailed acceptance audit — current working state

The rows below cover every numbered section of the original specification.
“Fixture verified” means deterministic local data or a local HTTP provider;
it does not establish the quality of real model output, real speech synthesis
or microphone hardware. Final acceptance remains open until the integrated
gates below are complete.

| Section | Required outcome and implementation | Evidence / remaining gate |
| --- | --- | --- |
| 1. Overall objective | Shared curriculum/director/coverage, event and authored assessment modules integrated with the actual game. | Both native cycles and final native presentation pass; final recovery checks remain open. Offline ordinary lectures also build trusted local dynamic curricula; five-course real-build entry regression passes. |
| 2. Scope | Preserve existing characters, courses, NPCs, voices, microphones and multiplayer through their established adapters. | Actual Main-scene tests and targeted regressions; final combined run pending. |
| 3. Inspection | Latest target/history, relevant dependencies, `AGENTS.md`, menu handoff and full original specification inspected. | Baseline `7f2113be`; recheck remote before final integration. |
| 4. Lifecycle | Valid curriculum → actual delivery → optional boundary event → prepared papers → timer → grading → completion. | Shared readiness/distribution fixtures, actual-Main MTH grading order and 421 authored automatic-expiry checks pass. Both native cycles pass; final-code recovery remains open. |
| 5. Permanent configuration | 21 authored teacher profiles, local future-character derivation, trusted facts/formulas, registries, primitives and templates. | Selection, movement and objective/event scoring are local; explanation rubrics use bounded AI review. Source-project runtime write probe passes; exported application persistence remains separate. |
| 6. Curriculum | AI authors topic titles, goals, fact groupings, capabilities and educational order. Immutable requirements prevent omissions, invented facts, stale sources and weakened depth. | All 50 weeks, 1,293 facts and alternate groupings pass. Final disconnected-topic rejection added. Real model quality requires credentials. |
| 7. Segments | Stable knowledge topics with objectives, prerequisites, depth, resources and mandatory/supplementary status. | Forged completion flags cannot bypass missing taught facts; both native routes teach all 27 required facts before assessment. |
| 8. Minisegment selection | Choose only the next action from remaining facts, mood, context, eligibility, weights and recent history. | 9,600 seeded selections plus coverage/randomness suites; no prefetched action sequence. |
| 9. Teaching methods | Explanations, board writing/drawing/erasure, open/directed questions, examples, predictions, analogies, stories, slides, comparisons, misconceptions, demos and specialties. | Native marker/eraser and both narration checks pass. Progressive worked-example visuals and interrupted slide paging pass 264 integration assertions, four real ENet cases and the final focused native capture. Future procedural actions require a trusted callable and resources. |
| 10. Probabilities | Permanent teacher-specific weights, context modifiers, resource filters, repetition penalties and bounded nonprogress. | Seeded statistical distributions and variable action counts verified. |
| 11. Randomized teaching examples | Vary methods and their order while preserving required knowledge. | Seeded variety/coverage tests pass; both full native lectures complete through real presentation. Their common regression seed intentionally tests entry-path parity. |
| 12. Personalities | All 21 established teachers have individually authored profiles consistent with their dossiers. | Local configuration verified; natural-language recognizability remains a live-provider check. |
| 13. Custom content | Optional teacher topics/lenses, extensible source/action/profile/event registration and real custom activities. | Ten-lap tracking and decline, entrepreneurial work, predictions, breaks, rapid questions, quizzes and tutoring fixture tested. |
| 14. Events | One optional event between completed segments; none before first/after final/consecutive; eligibility and occurrence limits. | 23 configured activities. The 715-check complete service lifecycle sweep covers normal human/NPC completion and resumption. Actual-Main ten-lap check passes both NPCs through all 41 checkpoints, human decline, normal closure and exact return to seating. |
| 15. Educational quality | First-principles definitions, terminology, units, formula origins, worked calculations, mistakes and applications. | Trusted anchors and first-introduction prerequisites; local equation checks plus bounded semantic review. Understandability of real model output unverified. |
| 16. Narration | Completion-driven incremental speech with existing voice, caption, mouth and positional systems. | Native testing exposed and fixed silent-presentation credit. Audio/visible-caption evidence, bounded retries and both full native narration cycles pass; natural speech quality remains external. |
| 17. Physical board | Walk to correct region, align tool and strokes, cumulative objects, notation/circuit drawings, selective/region erasure and exact resumption. | Native run 9 and final focused run pass. Final worked example: 39 marker samples, maximum 5.262 mm; region/replacement/full erasure: 157 contact samples, maximum 1.037 mm, with lifted travel recorded separately. Earlier misaligned captures are rejected and their causes fixed. |
| 18. Static presentations | Optional focused concept/formula/example/diagram/application/misconception layouts with paged overflow. | State identity, diagrams and paging fixtures pass. Native run 9 slide capture is readable and visually inspected. |
| 19. Questions | Typed/microphone/raised-hand interactions, human selection and NPC answers using existing dialogue/voice systems. | Both native two-peer typed interruption cycles pass. Weighted selection passes 7,253 checks; ordinary raised-hand queue passes 34 checks and formal gesture projection/rendering passes 11. Hardware microphone remains unavailable. |
| 20. Interruptions | Preserve action, facts, board and event state; reject stale responses; handle departure/unattended rooms. | 324 per-action checks across both state bindings plus cancellation, pause tokens, clock skew, voice routing and actual-Main 120-second unattended termination. See ACTION_EVIDENCE.md for scope; final focused native slide pause/resume and both full native class interruptions pass. |
| 21. Generated activities | Grounded reviewed question banks, taught-only selection, cache and local scoring. | Async fixture verifies generation+review, reuse, persistence, malformed/cancelled/stale responses, three bounded retries and watchdog. |
| 22. Coverage completion | Only validated facts with a completed delivered presentation count. | Fact/serial/revision checks; audio, caption, unseen-output and cancellation regressions pass. Both native full-coverage runs pass. |
| 23. Assessments | Actual mixed authored papers, independent math, structured rubrics, partial credit, private keys, 1,200-second ordinary timer and complete lifecycle. | 441 correctness, 684 all-context, 695 actual-Main MTH lifecycle, 421 automatic-expiry and 41 NPC-only lifecycle checks pass. Evaluation-copy bypass fixed; review cache version 3. Both native ENet cycles pass; final-code failure recovery remains open. |
| 24. Variety | Multiple valid curricula/content variants, different teacher/action/event distributions and no fixed sequence cache. | Local variety verified; real creative variation remains a live-provider check. |
| 25. Reliability/performance | Versioned user caches, interchangeable prefetch, priorities, cancellation, bounded contexts/retries and usage/latency diagnostics. | Full numerical caller comparisons recorded. Duplicate modern-board paths removed, with native pixel/endpoint parity and measured smaller snapshots. Full native request/latency/CPU/RSS/FPS/ENet measurements are recorded; fixture tokens are synthetic. All 50 curricula now fit purpose-scoped transport bounds. |
| 26. Architecture | Shared formal/room curriculum, coverage, presentation, assessment and readiness modules, with trusted registries. | Common adapters, extensions and both native lifecycle paths pass; final-code recovery remains open. |
| 27. UI | Existing first-person board/projector teaching, contextual controls and readable assessments. | Actual paper views inspected at 1,280×720 and 1,920×1,080; answer viewport and zoom/pan races fixed. Final classroom captures pass; final menu rerun pending. |
| 28. Multiplayer | Host authority, safe current-stage snapshots, private keys/rubrics, clock alignment, identity reconnect and stale rejection. | Privacy/clock/reconnect fixtures and both full native ENet classes pass. Final-source formal malformed-generation recovery passes with 8,961 guest privacy samples; room recovery remains open. |
| 29. Preservation | Existing memory, NPC, voice/microphone, labs, exams, gradebook, retake/replay and freeplay behavior. | Broad regressions pass; retake/replay fixes, native exam/extra-slot exclusions and configured timers verified. Updated actual-Main Freeplay handoff, all room AC lab evidence and real ENet event/paper reconnect pass. Local Piper is absent; fresh Windows playback remains external. |
| 30. Testing | Automated, actual native, two peers, failures, persistence and performance with honest provider labels. | Ongoing integrated checks; no live OpenAI key or physical microphone available. |
| 31. Development | Preserve unrelated changes, coherent remote checkpoints, no force push, target-only final integration. | Verified checkpoints `38efaa8`, `c3841d9`, `675bfc1`, `fa12122`, `06ae7bf`, `cef532f`, `38d03e0`, `8c741bf`; final target verification pending. |
| 32. Acceptance/report | No significant disconnected or unverified functionality concealed as complete. | Final acceptance not yet declared; final report must distinguish implementation, fixtures, native gameplay and external limits. |

### Assessment evidence established

The authored-paper sweep covers all 50 source weeks (46 ordinary lecture
contexts and four native exam topics used only for schema compatibility), 279 advertised numerical
operation examples and 12 diagram contexts with 684 assertions. The numerical
and marking suite has 441 assertions, 51 independent numerical oracle cases
spanning 45 operations and 39 comparisons with existing course/math code.
Further focused corrections can increase these counts; the final report will
identify its actual runs.

The final native paper-reader run passed in the real Main scene at two
resolutions, including prose answer entry, host persistence, circuit diagrams,
early-mark privacy, page navigation and supported zoom/pan. This is fixture
content, not evidence of live AI educational quality.

### External verification limits

No live OpenAI key was supplied to the isolated profiles, and `OPENAI_API_KEY`
is unavailable in the execution environment. Generated JSON, semantic reviews
and short audio tones used by repeatable tests are local fixtures. Real model
quality, natural speech quality, live token usage/latency and physical
microphone capture remain external checks.

The real local Piper check also remains unverified on Linux: the engine is not
installed, and the test reports movement without audio. No substitute audio or
skip was added. The Windows packaging/source lookup is intact and awaits its
fresh platform run.

Native graphics use Linux Mesa llvmpipe. Captures establish rendering and action
integration, not representative hardware GPU performance. The runners enumerate
the repository's three Windows-only CEF diagnostics; other engine/script errors
fail verification. The Windows launcher/CEF runtime requires a Windows host.
The connected Windows command tool reports a disconnected tunnel; the
local-project connector is also unavailable.
