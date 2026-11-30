# Dynamic lecture verification and implementation report

## Acceptance status

This is a working verification ledger for the implementation based on
`7f2113be9978c8041daefb2bd4f4773446741e06`. Full native two-peer class completion,
failure recovery, and the last menu rerun are still in progress. Passing unit
tests or a successful development checkpoint do not close those gates.

The complete requirements are in [SPECIFICATION.md](SPECIFICATION.md); the
section-by-section audit is in [REQUIREMENTS.md](REQUIREMENTS.md).

## What changed

### Curriculum and teaching

The host supplies immutable course facts, objectives, definitions, formula
origins, units, examples and established prerequisites. The model authors
topic titles, learning goals, fact groupings and their educational order.
Validation reconstructs the technical content from trusted sources and rejects
missing facts, duplicates, unknown references, disconnected groups, stale
sources, inverted prerequisites and weakened educational depth. A curriculum
is no longer a list of cut points through the old six-stage presentation.

The director selects only its next action. Its inputs include remaining
knowledge, the teacher's permanent preferences, mood, resources, participation,
recent actions and clarification requests. A bounded nonprogress recovery
returns to required explanations without skipping facts. Optional topics use
previously established facts and cannot replace mandatory material.

Permanent profiles cover all 21 established teachers. Generated characters
derive preferences locally from their persistent traits. Examples include
Mr Bro's physical activities, Chad's product challenges, Dr Volts's predictions,
Stanley's quieter explanations and breaks, Brian's rapid questions and error
checks, Mr Stone's worked procedures and quizzes, and Ms Bird Heart's peer
tutoring. These preferences are data in the project; the game does not ask an
AI to choose weights, roll randomness or move a character.

Supported teaching actions are explanations, board writing, board drawing,
erasing, open questions, directed questions, worked examples, predictions,
analogies, personal stories, static presentations, comparisons, misconception
clarifications, supported physical demonstrations and teacher specialties.
The extension registry also supports a trusted procedural-animation callback.
It remains unavailable until a project module supplies a real executor and its
resources; model output cannot register executable code.

### Delivery and classroom presentation

Coverage requires successful presentation of a validated fact. Completed
audio, fully visible lecture captions and authoritative muted-audio timing are
distinguished from cancellation or output the student never received. Failed
presentation retries reuse the reviewed line and action. Three failures pause
preparation while preserving progress and expose the host's retry path.

The existing character voices, speech transport, mouth movement, positional
audio, conversations and microphone routing remain in use. Questions suspend
teaching rather than consuming its curriculum. Ready/clarify feedback is tied
to the active question; it cannot decrement a timer or grant taught coverage.

Boards now contain bounded objects with stable identities. Teachers approach
the writing region, track the marker/eraser to the animated path, retain earlier
objects and erase selected objects or regions. Drawing progress uses the
authoritative clock, including pause offsets. Static presentations have focused
layouts, reusable diagrams and overflow pages.

### Events and assessments

Events run at completed segment boundaries, with teacher preferences,
eligibility checks, repetition safeguards and occurrence limits. The event
registry includes individual practice, classroom quizzes, pop quizzes,
rapid-fire questions, trivia, board problems, group assignments, peer tutoring,
product challenges, demonstrations, practical challenges, prediction contests,
mistake spotting, beat-the-teacher problems, mystery circuits, duels, passing a
solution, team races, memory challenges, discussions, student presentations,
short breaks and ten classroom laps. Quiz content is generated and reviewed
against taught facts; scoring and routine participation are local.

Numerical demonstrations require the delivered formulas and topology rules,
including trusted earlier-week prerequisites. A keyword alone cannot unlock
untaught calculations. After physical activities, NPCs return through the
existing collision-checked navigator with bounded replanning for transient
obstructions. Reaching a real lap checkpoint resets consecutive navigation
failures; unrelated crossings do not accumulate into an unfair opt-out.

Ordinary AI-enabled lectures prepare actual authored assessments after
coverage completes. Incomplete or invalid AI papers do not silently become
course-engine papers. Explicit offline teaching retains its labelled trusted
offline assessment path. Official exams, extra assessment slots and labs keep
their existing policies.

Authored papers combine conceptual questions, calculations, formula
applications, explanations, scenarios and supported diagram interpretation.
The C# numerical validator independently computes keys for 45 bounded
operations. Structured explanation rubrics provide proportional partial
credit. A separate semantic review checks ambiguity, assumptions, distractors,
taught content, workload and difficulty. Its quality still requires live-model
verification; fixture reviews only test the integration contract.

Paper distribution is idempotent and does not start the ordinary 1,200-second
timer until usable papers are available. Reconnect preserves work and deadline.
Class completion waits for submitted human explanations to be graded. Three
failed authored grading attempts pause retries while retaining durable work;
only the host receives the Retry grading control. Existing grade identity,
retake and replay policies remain authoritative.

Client paper copies omit private keys, rubrics, numeric tasks and source
evidence. Early feedback withholds expected answers and complete solutions
while the class is still taking the assessment. Filtering also applies to grade
RPCs and reconnect records, not only the visible paper widget.

## Architecture

| Responsibility | Main implementation |
| --- | --- |
| Trusted requirements and prerequisites | `curriculum_sources.gd`, `teaching_anchors.gd` |
| Generated topic validation and persistent variants | `curriculum_validator.gd`, `curriculum_cache.gd` |
| Profiles, action extension and dynamic selection | `teaching_profiles.gd`, `teaching_actions.gd`, `class_lesson_plan.gd` |
| Actual presentation and coverage integration | `faculty.gd`, `teacher_speech_player.gd`, `lecture_runtime.gd` |
| Narration review and reusable candidates | `lecture_narration_review.gd`, `lecture_content_cache.gd` |
| Board documents, paths and rendering | `lesson_board_state.gd`, `board_primitives.gd`, `board_ink.gd`, `teaching_board.gd` |
| Event scheduling, execution and reviewed questions | `classroom_events/controller.gd`, `service.gd`, `event_registry.gd`, `event_question_bank.gd` |
| Authored papers and independent computation | `authored_assessment.gd`, `AssessmentNumerics.cs`, `explanation_grading.gd` |
| Formal/room lifecycle, privacy and progression | `school_session.gd`, `class_start/room_classes.gd` and existing course/gradebook adapters |

All generated content is stored under `user://` with source/content/review
versioning. Explanation caches retain up to four variants, with bounded file
count and size. Prefetch prepares interchangeable candidates, not an ordered
lecture script. Required content and active student conversations have priority
over optional background generation. Requests have bounded contexts, timeouts,
retries, cancellation guards and stale-response rejection.

## Established verification

| Test scope | Result | Interpretation |
| --- | --- | --- |
| Managed build | PASS, zero warnings/errors | Native .NET 8 / Godot 4.5.1 mono build |
| Curriculum source/grouping sweep | PASS, 50 weeks, 1,293 required facts | Five courses; alternate valid groupings and invalid dependency/group rejection |
| Seeded selection | PASS, 9,600 choices | 200 unique eight-action sequences per sampled teacher; distinct teacher distributions |
| Authored assessment correctness | PASS, 441 checks | 51 numerical cases across 45 operations; 39 direct existing-engine comparisons |
| Complete authored question-set sweep | PASS, 684 checks | 50 source contexts, 279 operation examples, 12 diagram contexts |
| Actual-Main math lifecycle | PASS, 695 checks | Formal MTH147 and room MTH255; simulated identities and delivered-teaching/provider fixtures |
| Generated event bank | PASS | Generation/review, persistence, reuse, stale replies, malformed replies, cancellation, bounded retries and watchdog |
| Event gameplay fixtures | PASS, 21 gameplay variants | Human/NPC participation, selected writer, scoring and pause/resume timelines; break/lap-specific tests are separate |
| Physical board in native Main | PASS | Quantitative marker/eraser tracking, retained objects, selective erasure, readable slide capture |
| Native assessment reader | PASS at 1,280 and 1,920 widths | Real Main and widgets; answer entry, diagrams, feedback, page navigation, zoom/pan |
| Dynamic student feedback | PASS, 16 checks | Both adapters; stale, duplicate and unauthorized requests rejected without changing time/coverage |
| NPC background request budget | PASS, 18 checks | Coverage-driven lessons retain audience, priority and request-budget rules |
| Recovery, retake/replay and privacy | PASS | Paper persistence, identity rebind, official attempt metadata, no stale replay inheritance, private snapshots |
| Voice and microphone regressions | PASS with fixtures | Speech player, queued voice, stale targets, provider protocol, catalog, transcription and capture plumbing |
| Runtime source-write check | PASS | 7,120 tracked files hashed; no tracked/untracked source changes; generated cache written under isolated user data |

The 50 assessment contexts include **46 ordinary lecture contexts and four
native exam topic contexts**. The latter four are schema/source compatibility
checks only; production keeps those exams on their native assessment route.

The math lifecycle test loads the actual Main scene and host services. It uses
controlled completed-delivery callbacks to reach assessment and simulated
identities to probe reconnect/privacy states. It does **not** replace the full
two-process teaching-through-completion tests.

## Numerical and rendering measurements

The isolated numerical comparison used the same scalar expressions across the
existing evaluator and both new C# caller paths:

| Caller path | Workload | Measured total |
| --- | --- | ---: |
| Existing math evaluator | 1,800 scalar expressions | 80.189 ms |
| C# scalar grading interface | The same 1,800 expressions | 18.868 ms |
| C# authoring interface, including result metadata | The same 1,800 expressions | 61.926 ms |
| Authored validation → compilation → grading | 200 mixed fixture papers | 74.599 ms |

These include the GDScript/C# boundary. The existing 200-paper generation/grading
baseline took 14,829.697 ms, but uses a different question workload; it is not an
equivalent-paper speedup claim. AI latency is excluded from these CPU timings.

Native physical run 9 measured **979 marker samples**, with median error
0.00000191 m, p95 0.00000382 m and maximum 0.00949 m. Its **725 eraser samples**
had p95 error 0.01273 m. Assertions include large-error rejection; failed earlier
captures are not accepted evidence.

The full native board caller plus rendered frame measured median/p95
45.574/67.923 ms for the legacy single-note case and 47.055/71.087 ms for a
structured two-object document, 90 samples each. This is a realistic larger
document comparison on software Mesa, not an equivalent-workload acceleration
claim. The separate synchronous dispatch measurement excludes deferred stroke
pose work; the full-frame measurement includes it.

The public modern-board projection now omits redundant legacy trace aliases.
Two representative full school snapshots decreased from 30,232 to 27,584 bytes
and from 33,304 to 29,144 bytes (8.8% and 12.5%). A native ENet regression sent
six writing/drawing/erasing documents through both class adapters and verified
identical board pixels, ink fractions and marker/eraser endpoints, saving 8,728
serialized bytes across those packets. Host/internal and legacy-format fields
remain intact. These are sample-payload savings, not measured whole-session
bandwidth savings. Total ENet traffic includes the unchanged campus-wide chair
broadcast, avatars, speech and other existing systems.

Selected visual evidence: [physical writing](evidence/physical-writing.png),
[static presentation](evidence/static-presentation.png),
[math answer workspace](evidence/math-assessment.png), and
[circuit assessment](evidence/dc-assessment.png). Quantitative board results are
in [physical-teaching.json](evidence/physical-teaching.json).

Complete-lecture request counts, cache effectiveness, preparation/transition
latency, CPU, RSS, frame rate and ENet traffic will be added after the full runs.
Fixture token accounting is synthetic. Transition gaps can include intentional
board work, listening and class events; they are not automatically unexplained
speech silence.

## Remaining integrated gates and external limits

| Gate | Current state |
| --- | --- |
| Native formal class, two real ENet peers, NPCs, full teaching through grading | In progress |
| Native room-started class, two real ENet peers, NPCs, full teaching through grading | In progress |
| Full-class malformed-generation/manual-retry runs | In progress, local HTTP fixture |
| Actual ten-lap NPC activity and return to seating | Separate real ten-lap completions and obstructed-return checks established; final combined rerun pending |
| Final isolated menu smoke | Both Play routes passed; rerun after final integration fixes |
| Final native pointer-input menu check | Pending final code state |
| Live OpenAI authoring, semantic review, prose grading and natural voices | Unavailable: no live credentials supplied to isolated profiles |
| Physical microphone and representative hardware GPU | Unavailable in the execution environment |
| Windows exported application/CEF | Unverified: Windows command connector is disconnected; local project connector unavailable |

Native gameplay uses actual Main scenes in Godot 4.5.1 mono on Linux, with
OpenGL compatibility and Mesa software rendering. The runners explicitly
enumerate the repository's three Windows-only CEF extension diagnostics;
other engine/script errors fail checks. Full native peers share CPU resources
with verification work, so their observed frame rate is not a hardware GPU
performance claim.

Local HTTP fixtures supply generated JSON, mocked semantic judgments and a
one-second audio tone. The tone tests transport and playback lifecycle, not
natural synthesized speech. Automated drivers use existing game APIs and
network authority; native pointer-input and paper-widget tests provide separate
UI evidence. No local fixture result establishes a live model's educational
quality or real OpenAI latency/cost.

## Reproduction

Use an isolated output directory for each run. The documented menu runner
starts the actual repository Worker and DurableObject through Wrangler; see
[the menu handoff](../../tests/menu_startup/HANDOFF.md).

```sh
python3 tests/campus/academics/run_dynamic_lecture_network.py \
  --godot "$GODOT_MONO" --dotnet-root "$DOTNET_RUNTIME" \
  --output /tmp/labvolt-native --route both --timeout 2400 \
  --native --xorg-display 127

python3 tests/campus/academics/run_dynamic_lecture_network.py \
  --godot "$GODOT_MONO" --dotnet-root "$DOTNET_RUNTIME" \
  --output /tmp/labvolt-recovery --route both --timeout 2400 \
  --retry-failures --network-port 26372 --fixture-port 28775
```

The runner output labels fixture use and native/headless mode. Required game
progress is never granted by its timeout. It fails if the complete lifecycle
does not finish. Intermediate failed or deliberately aborted investigations are
retained separately and are not reported as passing runs.

## Publication

Verified development checkpoints: `38efaa8`, `c3841d9`, `675bfc1` on
`codex/dynamic-lecture-completion-20261129`. Final integration into
`windows-launcher` remains gated on the integrated results and final audit.
No changes are published to `main`.
