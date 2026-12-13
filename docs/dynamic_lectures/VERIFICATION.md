# Dynamic lecture verification and implementation report

## Acceptance status

The implementation and all available local acceptance gates pass for the
overhaul based on `7f2113be9978c8041daefb2bd4f4773446741e06`. All 32 specification
sections have been audited. Formal and room-started classes each pass a complete
native two-process multiplayer cycle and a separate complete headless
failure/retry cycle. Final focused corrections for curriculum profiles and cache
identity, bounded output requests, question recovery, mathematical strokes and
assessment status are independently verified. Both final isolated menu routes
pass headlessly and through native pointer/keyboard input after every game change.

Live OpenAI educational/voice quality, physical microphone capture and
representative hardware performance remain unverified. Windows CI on `af0d2853`
passes source/exported startup, exported persistence, all eight core lecture
suites, real exported Piper synthesis, real classroom Piper playback in all five
rooms, HTTP assessment and reconnect. The complete NPC and circuit workflows
also pass. Release packaging stopped at a pre-existing firmware acceptance
assertion, corrected below; its next Windows run is pending at publication.
Full-class runs retain their
original source scope; later focused tests cover the final corrections rather
than retroactively relabelling earlier full cycles.

The complete requirements are in [SPECIFICATION.md](SPECIFICATION.md); the
section-by-section audit is in [REQUIREMENTS.md](REQUIREMENTS.md).
Individual action/interruption and event evidence is mapped in
[ACTION_EVIDENCE.md](ACTION_EVIDENCE.md).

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

The final prompt audit found that the curriculum specialty still used the old
seven-teacher table. It now uses every permanent profile's `custom_segment`,
including registered overrides and profiles derived from a full generated
character. Only the relevant specialty fields are sent; activity weights stay
local. Versioned cache identity includes that current teaching context. The
173-check production prompt/cache/Faculty-request regression and the repeated
50-week curriculum sweep pass; see [curriculum-profiles.json](evidence/curriculum-profiles.json).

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

Provider failure or an empty narration reply previously caused question actions
to speak their trusted answer as a statement. Open questions, directed questions
and predictions now use local, topic-relevant fallback questions. Predictions
still ask for a prediction, and directed questions name the selected student.
The 462-check/36-case production Faculty regression verifies both adapters,
failure and valid response states, no answer leakage, the normal eight-second
answer window, no fact credit and no extra generation calls. See
[question-fallback.json](evidence/question-fallback.json).

The actual question queue previously accepted 202 continuously replenished
interruptions while never finishing its current teaching action. Ordinary
coverage-driven lectures now admit four interruptions per completed-action
interval, with at most two per identity. Accepted questions drain before the
unfinished action resumes; actual delivery renews the allowance. Natural voice
onset and submission share one reservation, and concurrent recording,
cancellation and timeout preserve other admitted students' turns. Manual turns
keep their distinct request IDs. Office hours, labs, native assessments and
general NPC conversations retain their existing policies.

Boards now contain bounded objects with stable identities. Teachers approach
the writing region, track the marker/eraser to the animated path, retain earlier
objects and erase selected objects or regions. Drawing progress uses the
authoritative clock, including pause offsets. Static presentations have focused
layouts, reusable diagrams and overflow pages.

The director now selects specific objects/equations, safe regions or the whole
board when clearing completed material. Current-topic notes and prerequisite
equations remain protected. Automatic replacement chooses an unrelated object;
a fully relevant board uses the existing visual fallback. This is exercised
through the actual selector and structured-board executor, not only through
otherwise unreachable erase APIs.

Worked examples now choose complete physical writing when their calculation fits
the board, or progressive pages for longer/unsupported notation. A failed safe
approach also falls back to complete progressive pages. The original selected
action remains a worked example. Host visual clocks survive interruptions and
late joining; coverage waits for the final page and the narration. Page timing
is not aligned to individual synthesized words.

Ordinary board writing also checks the complete content before choosing its
display; it no longer silently truncates a long fact at 90 characters. The host
and renderer share mathematical-expression recognition and fallback glyph
geometry, so mixed text, units and punctuation receive the correct stroke time.
Multi-object erasing and replacement include explicit lifted-tool travel phases
instead of jumping between separated objects. Accepted board approach routes
enter their hold state before the marker follows the first stroke.

Pure mathematical notation now shares compiled vector geometry with the physical
marker. Fraction numerators, denominators and bars, powers, lowercase variables,
Greek symbols and radicals are traced as strokes instead of exposed through a
horizontal clipping cursor. Layout uses the existing expression formatter once,
then bounded cached paths drive host timing and client rendering. Unsupported
complexity or unreadable scaling uses the complete presentation fallback. Exact
zero/full reveal explicitly removes or finishes all ink; approximate interior
updates cannot omit the last stroke.

Failed board approaches and unavailable demonstrations use explicit, complete
visual alternatives with truthful narration. Selected action history and actual
delivered method counts are recorded separately. A started demonstration carries
a host-only receipt; cancellation preserves its fact for retry rather than
crediting a demonstration that never completed.

Directed-question selection is local and weighted by volunteers, recent calls,
clarification requests, relevant observed difficulty, existing NPC proficiency
and teacher traits. Positive bounded weights and the no-repeat cycle preserve
opportunities for all eligible students. This changes attention, not academic
correctness or NPC knowledge.

Ordinary raised hands now use the same filtered peer projection for formal and
room-started classes. The avatar renderer includes the formal view, so a formal
volunteer's gesture is visible as well as being queued for an invitation.
Departed, completed and rebound identities cannot keep an old gesture raised.

### Events and assessments

Events run at completed segment boundaries, with teacher preferences,
eligibility checks, repetition safeguards and occurrence limits. The event
registry includes individual practice, classroom quizzes, pop quizzes,
rapid-fire questions, trivia, board problems, group assignments, peer tutoring,
product challenges, demonstrations, practical challenges, prediction contests,
mistake spotting, beat-the-teacher problems, mystery circuits, duels, passing a
solution, individual speed races, team-scored quizzes, memory challenges, discussions, student presentations,
short breaks and ten classroom laps. Quiz content is prefetched and reviewed
against the planned trusted curriculum. A question becomes available only after
every cited fact has actually been delivered; scoring and routine participation
are local.

Numerical demonstrations require the delivered formulas and topology rules,
including trusted earlier-week prerequisites. A keyword alone cannot unlock
untaught calculations. After physical activities, NPCs return through the
existing collision-checked navigator with bounded replanning for transient
obstructions. Reaching a real lap checkpoint resets consecutive navigation
failures; unrelated crossings do not accumulate into an unfair opt-out.

The original verification described this assessment behavior: ordinary
AI-enabled lectures prepare actual authored assessments after
coverage completes. Incomplete or invalid AI papers do not silently become
course-engine papers. Explicit offline teaching retains its labelled trusted
offline assessment path. Official exams, extra assessment slots and labs keep
their existing policies.

**Current assessment policy — December 3, 2026.** Commit
`9ac371dd8dbc0deea010450433b5621c2591b690` added assessment candidate
preparation before predefined-curriculum lectures and reconciliation against
the material actually delivered before papers can be issued. After three
rejected provider attempts, an unavailable provider, or the bounded candidate
deadline, this route may prepare a source-validated local paper. Its provenance
is explicitly `validated_local`, its review method is
`deterministic_catalogue`, and `ai_authored_assessment` is false. It still uses
the `lecture.authored.v2` engine, requires at least six validated questions and
coverage of every required objective, and cannot start the assessment timer
before complete teaching coverage and usable papers. If a complete local paper
cannot be validated, preparation remains failed. This is a narrower,
machine-markable recovery format; it does not establish AI-authored mixed-paper
quality. The ordinary successful-provider integration still requires an
AI-authored paper. Full-source failure injection checks the bounded local
recovery; the separate source-subset scenario retains its explicit retry of
fresh presentation preparation.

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
failed authored grading attempts pause retries. Official submitted work remains
durably saved; practice/replay work stays queued for the active session.
Only the host receives the Retry grading control. Existing grade identity,
retake and replay policies remain authoritative. Successful formal distribution
also clears obsolete AI preparation/retry status, while pending and failed
preparation retain their status without consuming assessment time.

NPC-only learner groups pass through the same readiness gate even when an
unsigned observer is the only human present. Failed generation cannot start
their timer or silently leave a native paper in place. Their actual submitted
score and learning persist, while observers receive no paper or official mark.
Selected native extra exams retain their official slot and configured timer.

Authored client paper copies omit answer keys, private rubrics, numerical
solution tasks and private source identifiers. Early feedback withholds expected answers and complete solutions
while the class is still taking the assessment. Filtering also applies to grade
RPCs and reconnect records, not only the visible paper widget.

## Architecture

| Responsibility | Main implementation |
| --- | --- |
| Trusted requirements and prerequisites | `curriculum_sources.gd`, `curriculum_teaching_anchors.gd` |
| Generated topic validation and persistent variants | `curriculum_validator.gd`, `curriculum_cache.gd` |
| Profiles, action extension and dynamic selection | `teaching_profiles.gd`, `teaching_actions.gd`, `class_lesson_plan.gd` |
| Actual presentation and coverage integration | `faculty.gd`, `teacher_speech_player.gd`, `lecture_runtime.gd` |
| Narration review and reusable candidates | `lecture_narration_review.gd`, `lecture_content_cache.gd` |
| Board documents, paths and rendering | `lesson_board_state.gd`, `board_primitives.gd`, `board_equation_strokes.gd`, `board_ink.gd`, `teaching_board.gd` |
| Event scheduling, execution and reviewed questions | `classroom_events/controller.gd`, `service.gd`, `event_registry.gd`, `event_question_bank.gd` |
| Authored papers and independent computation | `authored_assessment.gd`, `AssessmentNumerics.cs`, `explanation_grading.gd` |
| Formal/room lifecycle, privacy and progression | `school_session.gd`, `class_start/room_classes.gd` and existing course/gradebook adapters |

All generated content is stored under `user://` with source/content/review
versioning. Explanation caches retain up to four variants, with bounded file
count and size. Prefetch prepares interchangeable candidates, not an ordered
lecture script. Required content and active student conversations have priority
over optional background generation. Requests have bounded contexts, timeouts,
retries, cancellation guards and stale-response rejection.
Structured curriculum replies allow up to 48,000 characters and authored
assessment replies up to 32,000, matching their validators; ordinary conversation
and review replies retain 16,000. The previous general limit rejected five valid
current course-week curricula. HTTP/SSE and both decoder paths now accept all 50
while rejecting oversized, malformed and incomplete responses.

Independent local tokenization also found that the valid 35,261-character
curriculum sample uses 9,040 `o200k_base` tokens, exceeding the old 7,500-token
request allowance. Curriculum generation now asks for compact JSON with a
bounded 10,000-token allowance. The actual Faculty request is regression-tested;
this token estimate does not measure real provider or reasoning-token usage.

## Established verification

| Test scope | Result | Interpretation |
| --- | --- | --- |
| Managed build | PASS, zero warnings/errors | Native .NET 8 / Godot 4.5.1 mono build |
| Curriculum source/grouping sweep | PASS, 50 weeks, 1,293 required facts | Five courses; alternate valid groupings and invalid dependency/group rejection |
| Seeded selection | PASS, 9,600 choices | 200 unique eight-action sequences per sampled teacher; distinct teacher distributions |
| Authored assessment correctness | PASS, 441 checks | 51 numerical cases across 45 operations; 39 direct existing-engine comparisons |
| Complete authored question-set sweep | PASS, 684 checks | 50 source contexts, 279 operation examples, 12 diagram contexts |
| Actual-Main math lifecycle | PASS, 695 checks | Formal MTH147 and room MTH255; simulated identities and delivered-teaching/provider fixtures |
| Authored automatic expiration | PASS, 421 checks | Both production deadline paths; blank/partial work, late-edit rejection, durable pending work, grading/feedback, NPC submission and official progression; lightweight clock/provider fixtures |
| NPC-only assessment lifecycle | PASS, 41 checks | Actual room preparation/compiler and NPC due-clock grading; invalid generation, explicit retry, 1,200-second ordinary timer, learning persistence and completion, with local provider/completed-teaching fixtures |
| Generated event bank | PASS | Generation/review, persistence, reuse, stale replies, malformed replies, cancellation, bounded retries and watchdog |
| Initial event contract fixtures | PASS, 21 variants | Preparation/start, authorization, private views and cancellation; this alone does not prove every event's full round |
| Complete event lifecycle sweep | PASS, 715 checks / 21 variants | Real controller/service/rounds, two human identities and NPCs, complete quiz rounds, timers, scoring, completion, cleanup and next-segment resumption; deterministic clock/provider fixtures |
| Physical board in native Main | PASS | Quantitative marker/eraser tracking, retained objects, selective erasure, readable slide capture |
| Mathematical stroke geometry | PASS, 4,604 checks | 49 expressions, 2,009 reveal states, case/Greek preservation, real fraction/power paths, exact final and empty states, safe fallback and serialized geometry |
| Native mathematical writing | PASS | Real Main, naturally timed fraction/power and Greek equations, frozen/resumed unfinished strokes, exact 50/50 and 84/84 completed line endpoints, 72 marker-to-visible-ink contact samples |
| Curriculum teacher/request integration | PASS, 173 checks | All 21 profiles, generated full-character context, registered specialty override, profile-aware cache identity and actual Faculty output budget |
| Question narration failure | PASS, 462 checks / 36 cases | Both adapters, open/directed/prediction methods and six response states; no answer disclosure, no extra requests, bounded response window and no fact credit |
| Ten-lap activity in actual Main | PASS, both NPCs | All 41 checkpoints each, human decline, normal round closure and both NPCs seated at their exact destinations; headless physics/navigation, no provider |
| Native assessment reader | PASS at 1,280 and 1,920 widths | Real Main and widgets; answer entry, diagrams, feedback, page navigation, zoom/pan |
| Dynamic student feedback | PASS, 16 checks | Both adapters; stale, duplicate and unauthorized requests rejected without changing time/coverage |
| Weighted participant selection | PASS, 7,253 checks / 7,168 seeded choices | Actual faculty selector and profiles; volunteer/history/clarification/proficiency effects, eligibility, private state and no selection AI calls |
| Ordinary hand invitation queue | PASS, 34 checks / two bindings | Production queue and authorization; hold/resume, no-response interval, stale/departed identity handling; recorded invitation callback |
| Ordinary raised-hand rendering | PASS, 11 checks | Actual formal public projection and avatar renderer, room compatibility and identity/departure filters; local roster/position fixtures |
| Bounded question interruption | PASS, 380 checks | Actual faculty queue, speech player and microphone router; finite drain, original-action resume, two accepted recordings, cancellation/timeout, guest policy and legacy exclusions; local fixtures |
| Director-selected board clearing | PASS, 1,197 checks / 400 seeded choices | Object/equation, safe-region and full-board execution; relevant work retained, safe replacement, no coverage from erasure; focused native region/replacement/full clear now also passes |
| Per-action interruption matrix | PASS, 324 checks / 16 cases | Eight action types through both host state bindings; production speech and coverage, controlled completion clocks; rendered/network evidence is separate |
| Progressive presentation integration | PASS, 262 current checks plus four ENet cases | Actual faculty execution, complete long examples, pause/resume, skewed late joins, final-page gate and cheap unchanged refresh; final real-Main four-page and physical worked-example capture passes |
| Structured-response transport | PASS, 19 checks plus all 50 curricula | Purpose-scoped size limits, actual HTTP/SSE, both decode paths and preserved ordinary conversation bounds |
| NPC background request budget | PASS, 18 checks | Coverage-driven lessons retain audience, priority and request-budget rules |
| Recovery, retake/replay and privacy | PASS | Paper persistence, identity rebind, official attempt metadata, no stale replay inheritance, private snapshots |
| Voice and microphone regressions | PASS with fixtures | Speech player, queued voice, stale targets, provider protocol, catalog, transcription and capture plumbing |
| Runtime source-write check | PASS | 7,120 tracked files hashed; no tracked/untracked source changes; generated cache written under isolated user data |
| Cache restart | PASS in two source-runtime processes and two actual Windows exported processes | Persisted curriculum and three explanation variants survive restart; stale versions rejected. Both exported phases report `exported: true`, ten checks and 27 facts; the PCK remains unchanged. |
| Formal assessment ready status | PASS, 35 focused native checks plus original full HTTP test | Pending clock/paper gate, fresh 1,200-second deadline, cleared retry text, public privacy and rendered board/campus HUD; local author/review fixtures |
| Final menu routes | PASS headless and native | Both Singleplayer and Host Game after all game changes, actual local relay; headless signal route and native pointer/keyboard route separately recorded |
| Existing CI classroom regressions | PASS locally and in Windows CI on `af0d2853` | Actual-Main lab arrival/office-hours/departure and all room AC practical evidence, 17 ordinary/30 native assessment cases, clean HTTP assessment fixture, and real ENet reconnect pairs; Windows additionally passes real Piper playback in all five rooms |

The 50 assessment contexts include **46 ordinary lecture contexts and four
native exam topic contexts**. The latter four are schema/source compatibility
checks only; production keeps those exams on their native assessment route.

The math lifecycle test loads the actual Main scene and host services. It uses
controlled completed-delivery callbacks to reach assessment and simulated
identities to probe reconnect/privacy states. It does **not** replace the full
two-process teaching-through-completion tests.

The separate [automatic-expiration result](evidence/assessment-expiration.json)
drives the actual formal and room deadline functions. Each route rejects a late
edit at the exact deadline, saves both expired submissions, gives the blank paper
zero without an AI call, preserves partial work while the prose grader is
unavailable, then records 45.833% after the fixture awards 0.75 explanation credit
alongside two objective points across six questions. Class completion waits for
the grade; repeated ticks cannot duplicate grades, rewards or NPC outcomes.

The baseline Windows run `46348171855` stalled after an obsolete adaptive
classroom assertion: it expected a teacher to depart while Freeplay still made
that teacher available for office hours. The corrected fixture verifies the
legitimate handoff, then explicitly ends availability and verifies movement,
disabled interaction and departure. Existing reconnect fixtures now prepare
grounded taught questions and use the director-owned event service, preserving
their real disconnect, identity and paper checks. Watchdogs and prompt peer
termination turn failures into bounded results. The final local HTTP run drains
active work before teardown and exits without resource leaks. Exact scopes,
timings and log hashes are in [ci-regressions.json](evidence/ci-regressions.json).

The existing Windows release workflow now also invokes eight opt-in core lecture
cases through the unchanged isolated voice-test runner: curriculum, all-profile
request/cache integration, authored correctness, complete question-set sweep,
event lifecycle, question fallback, snapshot privacy and mathematical strokes.
The default 35 voice cases, 60-second case deadline and strict error handling
remain unchanged. The question-set case passes the running Python executable to
its local author fixture. The always-retained `lecture-regression-evidence`
artifact includes core logs/summary and exported cache logs. Python/YAML and
runner-contract checks pass, including rejected error output and timeouts; those
contract checks mock subprocess transport and do not count as an executed Windows
job. The individual component suites have their separate actual Godot results.
See [ci-core-runner.json](evidence/ci-core-runner.json).

Final menu evidence is recorded in [menu-headless.json](evidence/menu-headless.json)
and [menu-native.json](evidence/menu-native.json). The actual local Worker and
DurableObject relay is healthy in both runs. Game/total duration is
26.352/31.032 seconds headlessly and 92.270/97.195 seconds natively. Both processes
exit zero with no unexpected errors. Native captures for both gameplay routes
were visually inspected; the Host Game frame shows the received room code.

## Windows integration and CI fixture corrections

The first Windows runs tested published commit `e962e57`. They verified the
source and exported Singleplayer/Host Game routes with the actual local relay,
the exported C# solver, two-process exported cache persistence, all eight core
lecture suites and real exported Piper synthesis for all 21 authored teacher
profiles. Both cache processes report `exported: true`, ten checks, 27 facts and
three explanation variants. The resource pack hash remains unchanged. The core
lecture cases exit zero without warnings. These are actual Windows results;
their local HTTP/model fixtures remain explicitly labelled.

The three initial workflows nevertheless fail overall on their existing test
setups. Their failed status is preserved in
[windows-initial-verification.json](evidence/windows-initial-verification.json).
The follow-up corrects the verification harness without changing production game
code, deadlines, strict error handling or workflow triggers:

- Two lightweight School stubs now supply the neutral `phase` and `activity`
  fields read by the shared lecture coordinator. The timing case passes all 24
  checks, and two actual ENet peers complete the manual-conversation case.
- The actual-Main conversation fixture now follows the accepted-turn policy
  introduced before the overhaul in `21c2419`: closing the inspector preserves
  submitted work. It obtains the full admitted context, and tests real
  cancellation through authenticated identity invalidation and pruning. All 49
  checks pass in 18.719 seconds, including stale-UI, nonce, reservation and peer
  isolation, with the original deadlines unchanged.
- Both dynamic Python voice runners add the fixture's directory for its newly
  split sibling modules. The recorded-capture test passes three actual-Main
  turns in 35.037 seconds, with exactly three transcription, dialogue and speech
  requests, preserved follow-up memory, complete playback and released resources.
  The natural-voice game test also passes all 24 checks in 21.027 seconds. These
  use controlled input/provider data, not live recognition or a physical mic.
- The source classroom test previously expected Piper while leaving the normal
  OpenAI provider unconfigured. Its explicit test-only provider now delegates to
  the real bundled Piper renderer through the unchanged Faculty scheduler,
  route guards and positional player. The default Windows test requires real
  audio; missing engines/models remain failures. Locally, 64 component checks
  and a separately labelled controlled-waveform actual-Main run pass all five
  rooms. This does not change gameplay's provider or enable automatic fallback.
- An unchanged electronics audit fixture leaked its unparented `Projects` node
  after passing every assertion. The fixture and its 168-file dependency closure
  match the original baseline. One explicit `free()` makes its shutdown clean;
  its assertions and all electronics production sources remain untouched.

Local correction results and provenance are in
[windows-ci-followup.json](evidence/windows-ci-followup.json) and
[local-piper-fixture.json](evidence/local-piper-fixture.json). Earlier native menu
results still cover the exact game code because this follow-up changes only
verification fixtures and evidence.

### Second Windows run and remaining release assertion

The follow-up published `af0d2853b7e5ed9f4258b44c028ba679eecf9b6d` to both the
development and target branches. The [NPC workflow](https://github.com/Hi62384/LabVolt_Practice_Simulator/actions/runs/46399748088)
and [circuit/invention workflow](https://github.com/Hi62384/LabVolt_Practice_Simulator/actions/runs/46399748218)
both complete successfully. NPC verification includes startup, all 14 targeted
checks, HTTP/WebSocket protocols, the full 35-case voice suite, three manual ENet
iterations, networked speech audio, recorded capture and cleanup.

The [Windows release run](https://github.com/Hi62384/LabVolt_Practice_Simulator/actions/runs/46399748110)
repeats the source/exported menu, exported solver/cache, eight core lecture and
all-21-profile exported synthesis gates successfully. The corrected classroom
fixture passes real Piper playback in all five rooms through actual Faculty
routes: five requests, five completed WAVs, no failures or pending jobs, and no
network requests. Practical grading, adaptive classroom behavior, HTTP assessment
including ready-status clearing and request draining, and event/paper/voice ENet
checks also pass. These results close the previously open Windows lecture and
Piper integration gates; they do not establish live OpenAI quality or physical
microphone performance.

That release run then stops in the unchanged firmware acceptance fixture.
`run_acceptance.ps1` recognizes the old text `Compiler wall time exceeded`, while
`windows_sandbox.cs` throws `TimeoutException("Process wall time exceeded")`.
Both sources, the probe and the installer have identical Git blobs at the
original `7f2113be` baseline and `af0d2853`. Files, network isolation, output limits,
descendant cleanup and resource limits pass; the timeout assertion reports false.
The compiler pipeline is skipped because it depends on every boundary probe
passing, so its false flag is not a separate compiler failure. Archive checksums
and installation preparation succeed; launcher packaging and the final release
are not reached.

The correction changes only that acceptance assertion to inspect
`$_.Exception.GetBaseException() -is [System.TimeoutException]`. It preserves the
250 ms probe deadline, sandbox implementation and policy, executable, broker,
receipt checks and actual compiler execution. This workspace has not executed
the corrected Windows acceptance probe. The next release run remains pending at
publication; no successful package/release is claimed. Exact run IDs, probe flags,
baseline blob identities and the single downloaded log hash are recorded in
[windows-second-verification.json](evidence/windows-second-verification.json).

## Numerical and rendering measurements

The isolated numerical comparison used the same scalar expressions across the
existing evaluator and both new C# caller paths:

| Caller path | Workload | Measured total |
| --- | --- | ---: |
| Existing math evaluator | 1,800 scalar expressions | 80.189 ms |
| C# scalar grading interface | The same 1,800 expressions | 18.868 ms |
| C# authoring interface, including result metadata | The same 1,800 expressions | 61.926 ms |
| Authored validation → compilation → grading | 200 mixed fixture papers | 74.599 ms |

The first Windows core suite repeats the same comparison: 1,800 expressions take
110.234 ms through the existing evaluator, 13.782 ms through the C# scalar path
and 56.542 ms through C# authoring with metadata. Two hundred authored mixed
papers validate, compile and grade in 94.453 ms. The old different-paper workload
takes 16,807.522 ms; it remains a different-workload observation, not an equivalent
paper speedup. Exact data is preserved with the Windows evidence above.

These include the GDScript/C# boundary. The existing 200-paper generation/grading
baseline took 14,829.715 ms, but uses a different question workload; it is not an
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

The final focused native run passes all four worked-example pages, exact
question pause/resume and the complete final calculation. Its short physical
example has **39 marker samples**, median error 0.000000983 m, p95 0.00000213 m
and maximum **0.005262 m**. Region erasure retains the other equation; automatic
replacement preserves its protected neighbor; whole-board erasure clears both
objects. Across **157 eraser contact samples**, maximum error is **0.001037 m**.
The separate 113 lifted travel samples have maximum gap 0.027561 m; their tool
is intentionally off the board. A prior run with a 0.483 m marker gap failed and
was retained as failure evidence. It led to the shared geometry, route-hold and
lifted travel fixes; it is not included as a pass.

The final full caller plus rendered frame measured median/p95 75.913/126.987 ms
for a legacy single note and 61.219/99.064 ms for phased structured erasure,
90 samples each. The documents differ, and software-rendering variation is
large; these values are integration measurements, not an equivalent-workload
speedup claim. Results are in [progressive-native.json](evidence/progressive-native.json)
and [erasure-native.json](evidence/erasure-native.json), with the
[complete worked example](evidence/progressive-native.png) and
[lifted eraser travel](evidence/erasure-native.png).

The final mathematical-stroke run uses the same `P = V^2 / R` expression for
its previous clipping and new vector-path caller comparison. Over 90 frames per
mode, full caller plus render median/p95 is 54.875/64.141 ms for clipping and
48.807/59.247 ms for vector strokes. Synchronous CPU median/p95 is
0.621/1.565 ms and 0.584/1.264 ms respectively. The bounded layout is compiled
once; no new mathematical solving or heavy per-frame computation was added.
These are software-Mesa measurements, not a hardware-GPU speed guarantee.

Both native expressions reach exact reveal 1 with every final line endpoint
present (50/50 and 84/84), no partial segment and zero endpoint residual. The
actual marker-to-visible-ink error across 72 contact samples is at most
0.000003845 m. The 64 lifted samples are measured separately. An earlier native
attempt exposed the approximate-cache final-stroke defect and was rejected;
its local reproduction, exact endpoint fix and clean rerun are preserved.
See [equation-strokes.json](evidence/equation-strokes.json),
[equation-native.json](evidence/equation-native.json) and the
[completed mathematical board](evidence/equation-native.png).

The current progressive-presentation suite has 262 applicable assertions. Its
previous 264 count included two slide-only checks for a minus-sign example that
the expanded glyph library can now write physically; the new notation suite
checks that newly supported path. No applicable assertion was removed.

The public modern-board projection now omits redundant legacy trace aliases.
Two representative full school snapshots decreased from 30,232 to 27,584 bytes
and from 33,304 to 29,144 bytes (8.8% and 12.5%). A native ENet regression sent
ten writing/drawing/erasing/replacement documents through both class adapters and verified
identical board pixels, ink fractions and marker/eraser endpoints, saving 9,584
serialized bytes across those packets. Host/internal and legacy-format fields
remain intact. These are sample-payload savings, not measured whole-session
bandwidth savings. Total ENet traffic includes the unchanged campus-wide chair
broadcast, avatars, speech and other existing systems.

Selected visual evidence: [physical writing](evidence/physical-writing.png),
[static presentation](evidence/static-presentation.png),
[math answer workspace](evidence/math-assessment.png), and
[circuit assessment](evidence/dc-assessment.png). Quantitative board results are
in [physical-teaching.json](evidence/physical-teaching.json).

Fixture token accounting is synthetic. Transition gaps can include intentional
board work, listening and class events; they are not automatically unexplained
speech silence.

### Native room class measurements

The completed native room test used two actual ENet processes, a local HTTP
fixture and the real Main scene. It taught all **27 required facts in 17
segments**, completed **31 actions across 10 minisegment types**, exercised four
event types and received **two actual NPC submissions**. Both human assessments
were graded, the class closed and official progress persisted. The host scored
83.33%; the intentionally incorrect guest scored 16.67%.
All four host objective answers were correct and all four guest objective
answers were incorrect. The HTTP fixture deliberately returns half credit for
both explanation questions on each paper; the two aggregate scores therefore
test the grading pipeline, not a model's semantic judgment quality.

| Measurement | Observed value |
| --- | ---: |
| Whole runner wall time | 1,023.363 s |
| Class preparation | 1.469 s |
| First audio after observation began | 1.090 s |
| First required fact delivered | 40.966 s, including initial physical writing |
| Assessment generation/review | 649 ms / two fixture requests |
| Clock immediately after distribution | 1,199.708 s |
| Host early submission | 1,199.529 s remaining |
| Provider HTTP requests, entire session | 66 |
| Host / guest peak RSS | 2,015,920,128 / 2,007,678,976 bytes |
| Host / guest accumulated process CPU | 2,285.04 / 2,115.57 CPU-seconds |
| Host / guest median sampled FPS | 11 / 9 on software Mesa |
| Host sent / guest received, entire ENet process | 511,033,963 / 490,143,295 bytes |
| Public classroom snapshot, median / maximum | 27,736 / 31,760 bytes |

The 66 fixture requests comprise 13 ordinary responses, 31 speech requests,
one event bank, one curriculum, one assessment, two assessment reviews, two
explanation grades, eight narration reviews and seven explanation prefetches.
The director's `content_requests=31` counter counts action preparation,
including cache/local reuse; it is not 31 additional HTTP calls. Runtime cache
metrics record 14 reviewed prefetched variants. Synthetic session accounting
reports 5,782 input and 2,154 output tokens, with 2,368 cached tokens; these are
fixture values and cannot support a real OpenAI cost estimate.

The maximum sampled action-transition gap was 68.973 s. These timestamps include
physical writing, listening and event work, so they are not a measurement of
unexplained verbal silence. Software rendering, simultaneous native peers and
other verification work constrain these timings. The fixture's one-second tone
also cannot measure natural speech pacing.

The original data, exact process exits and known-environment diagnostics are in
[native-room.json](evidence/native-room.json). That record explicitly preserves
the earlier guest timer telemetry defect and stale sampled phase fields; the
runner's completion assertions passed independently. Later presentation fixes
are verified separately rather than attributed retroactively to this run.

### Native formal class measurements

The formal two-peer run also passed all 27 facts, 17 segments and 31 actions,
with ten action types, four event types and one actual NPC submission. Its
runner finished in **1,104.261 s**, with both processes exiting zero and no
cleanup required. The assessment clock began at **1,199.760 s** and the host
submitted with **1,198.006 s** remaining. Assessment preparation used two fixture
requests and 519 ms. Class preparation was 0.698 s; first audio was observed at
9.991 s and first completed fact at 40.392 s.

The formal session made **72 fixture HTTP requests**. Host/guest peak RSS was
2,009,579,520 / 1,991,254,016 bytes; process CPU was 2,489.98 / 2,495.21 seconds.
Host median sampled FPS was 10 on software Mesa. Host sent 518,729,449 ENet bytes;
the median/maximum public snapshot was 40,672 / 43,064 bytes. Maximum action
transition gap was 118.138 s, including events and physical activity.

Both full native routes deliberately use the same reproducible selection seed
for entry-path comparison. Their identical action sequence is not the variety
test; the 9,600-choice sweep and alternate curriculum structures establish that
separately. [native-formal.json](evidence/native-formal.json) preserves original
host/guest metrics and the fixture limitations. Final-code failure recovery and
focused presentation checks cover the later changes.

### Full formal failure/retry lifecycle

The integrated formal recovery cycle passes through the actual Main scene and two
real ENet peers in **headless mode**, with three NPC submissions. It naturally
delivers all 27 facts in 17 topics, completes 31 action presentations using nine
actual delivery methods, and runs five event types. The test injects three
invalid curriculum responses and three invalid assessment responses. Both
bounded failures preserve coverage and keep assessment time stopped; the real
host retry action succeeds twice. The usable paper starts at **1,200.0 seconds**,
and human submissions occur with 1,198.969 and 1,197.696 seconds remaining.

The exact expected fixture scores, 83.3333% and 16.6667%, are asserted. Both
students receive the fixture's fixed half credit on two explanation questions;
the four objective responses are checked against host-private keys. Independent
numerical correctness is established separately by the C# oracle suite. Official progression and
persistence pass. The guest's 8,961 recursive public-state/paper samples contain
no private keys, rubrics, numerical tasks or private curriculum; completed own
feedback remains permitted.

Both peers exit zero before cleanup with no unexpected errors. Wall time is
1,096.731 seconds. Median FPS is 60 for both headless peers, with peak RSS
1,038,639,104 / 1,002,369,024 bytes and cumulative CPU 516.05 / 366.00 seconds.
Host total ENet transmission is 631,934,948 bytes, including unchanged campus
traffic, and its classroom projection has median/max size 40,872 / 43,300 bytes.
The local fixture receives 84 requests; its token counts and one-second speech
tones are not live API usage or voice-quality evidence. Full metrics and hashes
are in [recovery-formal.json](evidence/recovery-formal.json).

Review of that completed state exposed a stale formal `ai_status` string after
a successful assessment retry. A pre-fix reproduction confirmed it. The ready
branch now clears obsolete status only after usable papers are distributed.
The original full actual-Main HTTP regression passes in 21.458 seconds with its
existing preparation/movement limits intact. A focused native test passes 35
checks in 31.327 seconds: no paper or running clock while preparation is pending,
two local author/review requests, zero cache hits, six usable questions, a fresh
1,200-second deadline, clean guest projection and cleared retry text.

The native board visibly reads “Assignment · 20:00” and the campus HUD reads
“20:00”. The legacy `school_world.timer_label` is correct in the scene tree but
is overlapped by existing course/time chips; this evidence does not claim that
older label is unobscured or that its layout was changed. The focused test uses
24 trusted MTH147 facts with completed-teaching callbacks and one real player;
it does not claim a new full lecture, NPC grading or two-peer replay. Rejected
wrapper/native attempts and the corrected fixture-order mistake remain labelled
in [formal-assessment-status.json](evidence/formal-assessment-status.json), with
[the accepted rendered frame](evidence/formal-assessment-ready.png).

### Full room failure/retry lifecycle

The companion room-started cycle also passes through real Main scenes and two
ENet processes in headless mode. It delivers all 27 facts across 17 topics,
completes 31 actions using nine actual delivery methods, and naturally runs
board, duel and quiz events. Both peers finish 45 audio clips. Three invalid
curricula and three invalid assessments recover through two ordinary host retry
actions, retaining taught material and keeping the assessment clock stopped.

Usable papers begin with 1,199.759/1,199.769 seconds for host/guest, and both
submit early with 1,199.641/1,199.371 seconds remaining. Exact expected fixture
grades are 83.3333% and 16.6667%; explanation credit is deliberately fixed at
one half by the fixture. Two NPC submissions, official progression and saved
progress pass. All 7,566 recursive guest samples omit private keys, rubrics,
numerical tasks and private curriculum.

Both processes exit zero before cleanup, with no script or unexpected errors.
Wall time is 979.990 seconds. Host/guest median headless FPS is 59/60; peak RSS
is 1,045,344,256/1,002,561,536 bytes, and accumulated CPU is 490.92/391.60 seconds.
Host ENet transmission totals 542,690,883 bytes across the complete campus
session. Its public classroom projection is 24,688 bytes median and 27,140 bytes
maximum. The local provider receives 91 requests. Full data and raw-file hashes
are in [recovery-room.json](evidence/recovery-room.json).

These complete recovery cycles precede the final focused question, curriculum
profile, status-label and mathematical-stroke corrections. Their logs retain
that exact scope; follow-up tests establish the later changes separately.

## Integrated gates and external limits

| Gate | Current state |
| --- | --- |
| Native formal class, two real ENet peers, NPCs, full teaching through grading | PASS: 27 facts, 31 actions, ten action types, four event types, one NPC submission, both human grades and official persistence |
| Native room-started class, two real ENet peers, NPCs, full teaching through grading | PASS: 27 facts, 31 actions, 10 action types, four event types, six questions, two NPC submissions, both human grades and official persistence |
| Full-class malformed-generation/manual-retry runs | PASS for both formal and room routes: each rejects three curricula and three assessments, completes two host retries, then teaches, grades and persists progression through real Main scenes and two ENet processes; local HTTP fixture |
| Formal status after successful retry | PASS: pre-fix reproduction, minimal ready-branch fix, full actual-Main HTTP regression and 35 focused native pending/ready/clock/privacy/status checks |
| Final native mathematical writing | PASS: real fraction/power and Greek/lowercase paths, exact completed endpoints, naturally timed delivery, pause/resume, 72 marker-contact samples and independent compact-board ENet parity |
| Final native worked-example/presentation delivery | PASS: four pages, complete final calculation, exact question pause/resume and physical example; marker maximum 5.262 mm. Earlier failed run retained and its causes corrected. |
| Final native region/replacement/whole-board erasure | PASS: protected equations retained, whole board cleared, lifted travel rendered, eraser contact maximum 1.037 mm |
| Actual ten-lap NPC activity and return to seating | PASS: both NPCs complete all 41 checkpoints, return seated with zero seat-distance error, and leave no pending return jobs; human decline and normal round closure verified in actual Main headless physics |
| Final isolated menu smoke | PASS after all game changes: Singleplayer and Host Game, actual Worker/DurableObject relay, 26.352 seconds game runtime, exit zero and no unexpected script errors |
| Final native pointer-input menu check | PASS after all game changes: actual pointer/keyboard Play routes, leave/reenter, player control, faculty mounting, online mode and room code; 92.270 seconds game runtime, images inspected |
| Existing classroom CI regressions | PASS locally and in Windows CI on `af0d2853`; corrected Freeplay, reconnect and provider fixtures retain production policies. Complete NPC and circuit/invention workflows also pass. |
| Live OpenAI authoring, semantic review, prose grading and natural voices | Unavailable: no live credentials supplied to isolated profiles |
| Real Piper synthesis/playback | PASS on Windows `af0d2853`: actual exported synthesis for all 21 teachers and real classroom WAV playback in all five rooms through the explicit test provider bridge. Local component/controlled-waveform checks retain their separate scope; natural voice quality still needs listening. |
| Physical microphone and representative hardware GPU | Unavailable in the execution environment |
| Exported application persistence and Windows startup | PASS in both Windows release runs: actual exported write/read processes, stale-version rejection, unchanged PCK and both source/exported menu routes. Interactive CEF browsing and representative Windows GPU performance are separate from headless startup. |
| Final Windows package/release | Pending rerun after the narrow pre-existing firmware timeout-assertion correction. The second run passes all preceding game/lecture gates but skips compiler execution and packaging when that assertion fails. |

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

These commands assume an imported project, its built C# assembly and the
Godot 4.5.1 Mono runtime. Set `GODOT_MONO` and `DOTNET_RUNTIME` to the installed
paths; set `DOTNET_ROOT` to the latter. On Linux, give each run a new
`XDG_DATA_HOME`; on Windows, use a new `APPDATA`. Keep test saves separate from
ordinary gameplay. The full network runner creates isolated host/guest profiles.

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

The focused numerical, curriculum, action and lifecycle suites are ordinary
SceneTree test scripts. For example:

```sh
XDG_DATA_HOME=/tmp/labvolt-curriculum-profile "$GODOT_MONO" --headless --path . \
  --script res://tests/campus/academics/test_dynamic_curriculum.gd

XDG_DATA_HOME=/tmp/labvolt-assessment-profile "$GODOT_MONO" --headless --path . \
  --script res://tests/campus/academics/test_authored_assessment.gd

XDG_DATA_HOME=/tmp/labvolt-event-profile "$GODOT_MONO" --headless --path . \
  --script res://tests/campus/academics/test_dynamic_event_lifecycle.gd
```

For the complete 50-paper assessment sweep, include the Python author fixture
argument; omitting it verifies the source contexts and advertised operations
only. The opt-in CI runner supplies this argument automatically.

```sh
XDG_DATA_HOME=/tmp/labvolt-assessment-sweep "$GODOT_MONO" --headless --path . \
  --script res://tests/campus/academics/test_assessment_curriculum.gd \
  -- author_fixture_python="$(command -v python3)"
```

The ordinary invocation pattern applies to
`test_authored_assessment_expiration.gd`, `test_npc_only_assessment.gd`,
`test_lecture_interruptions.gd`, `test_lecture_question_budget.gd`,
`test_lecture_student_selection.gd`, `test_lecture_erase_selection.gd` and
`test_progressive_presentations.gd`. They label their controlled inputs; their
results do not establish live model quality. The reconnect CI runner is
`run_classroom_events_network.py live-events assignment`, using the engine
path configured by that runner.

For rendered physical teaching, set `LABVOLT_TEACHING_OUTPUT` to a fresh absolute
directory and run `render_physical_teaching.gd` with a real display, the OpenGL
compatibility renderer and `-- presentation-only`. It writes the progressive
presentation and physical-erasure results plus full-scene and surface captures.
`test_live_classroom_laps.gd` runs actual Main physics headlessly; set
`LABVOLT_LAPS_OUTPUT` to a JSON path inside an existing fresh output directory.
It must show both NPCs completing all 41 checkpoints, seated return, normal
closure and human decline. Inspect exit codes, expected PASS markers and every
error line; a PASS marker alone is insufficient. The Linux runners permit only
the three exact documented Windows-only CEF extension diagnostics.

## Publication

Verified development checkpoints: `38efaa8`, `c3841d9`, `675bfc1`, `fa12122`,
`06ae7bf`, `cef532f`, `38d03e0`, `8c741bf`, `914b9cd`, `b20c0e8`, `e962e57` and `af0d2853` on
`codex/dynamic-lecture-completion-20261129`. The final local acceptance audit and
required menu routes pass. Publication first verifies the final development tree
on GitHub, then advances `windows-launcher` with an expected-SHA lease and no
force push. The original target was rechecked at `7f2113be` before integration,
then `e962e57` and the fixture follow-up `af0d2853` were verified on both
development and target branches; unrelated
local files are excluded. The final handoff supplies the resulting commit and
observed Windows workflow outcomes, which cannot be known before that push.
No changes are published to `main`.
