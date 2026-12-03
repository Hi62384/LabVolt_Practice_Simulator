# Interactive educational presentation overhaul

## Verification status

Implementation and final verification are in progress. This report is a working
record until the final development checkpoint and merge are recorded. Do not
interpret intermediate preparation counts or successful component tests as
proof that every rendered classroom interaction has passed.

Baseline: `e7a637ece55c83eb6170cb3481c272cbaf40bae3` on `windows-launcher`.
Development branch: `codex/interactive-teaching-2026-12-02`.

The three historical debug files named in the request were not present in the
workspace. The supplied manual observations were used as reproduction evidence;
this report does not claim to have inspected those unavailable files.

## Root causes and changes

### Prepared material was structurally valid without being a useful lesson

The previous slide compiler checked element types, bounds and whether text fit.
It could accept a paragraph about charge flow without an explanatory conductor,
or repair a difficult composition by keeping its text alone. Narration and
visuals did not share a sufficiently precise timeline. Existing procedural
animations were a separate route rather than part of an ordinary prepared
presentation.

Version 2 presentation documents contain narration beats, stable element and
subelement references, progressive reveals, animation commands, optional
physical teacher actions and inspection intervals. A single accepted document
supplies the words and the visual schedule. The real audio/caption part-start
event selects the corresponding beat; an independent timer does not guess what
the teacher is saying. Completion checks the utterance receipt, every expected
beat, required visual work and the final processing interval before awarding
curriculum credit.

The implementation extends the existing slide compiler, classroom controller,
whiteboard and declarative animation player. It preserves the permanent source
curriculum, segment order, prerequisites, host authority, minisegment planning,
teacher knowledge and personality constraints, and assessment contracts.

The deterministic educational review rejects text-only presentations for
concepts that require the corresponding geometry, missing or hidden narration
references, invalid animation commands, misleading topology, incorrect numeric
equalities, recognized quantity/unit mismatches and graph claims that disagree
with the actual sampled function. It does not treat an optional author's
`claims` field as independent evidence. A worked example must contain actual
intermediate reasoning; a problem heading followed by the final answer is
insufficient. Rejected authored content is repaired from the authoritative
source and revalidated, with the original specification and rejection reasons
retained in private diagnostics.

These checks are bounded, domain-specific guards. They do not prove the semantic
correctness of every possible future generated explanation. Provider semantic
review remains part of the production path; the local HTTP fixture does not
establish a real model's review quality.

### Educational examples now connect visible objects to explanations

| Topic | Earlier failure mode | Updated explanation |
|---|---|---|
| Current and charge | A definition or static illustration without a coordinated counting explanation | A complete path and energy source, marked counting line, moving charge carriers, and opposite conventional-current/electron-drift arrows in the same wire |
| Ampere | A unit definition without a visible rate | Six illustrative one-coulomb packets cross the counting line in two seconds; the presentation works through `6 C / 2 s = 3 A` |
| Voltage | A verbal energy-per-charge definition; an intermediate prototype incorrectly used an uninterrupted ideal wire | Two points on opposite sides of a resistor, energy transfer per coulomb, and reversed voltage reference |
| Resistance | Implicit suggestion that current is consumed | Equal current arrows before and after the resistor, voltage across it, heat transfer and the fixed-temperature qualification |
| Sinusoidal AC | A few straight graph segments or uncoordinated narration | A rotating vector, sampled smooth sine curve, positive/negative checkpoints, pause/seek/resume, and an explicit statement that not all AC is sinusoidal |
| RMS | A compressed formula or signed average without heating meaning | Equal-time `+2 A` and `−2 A`, zero signed average, heating in both directions, squares, mean square, square root and comparison with steady `2 A` through the same fixed resistance |
| Series and parallel | Labels without clear nodes or a trustworthy topology | Traceable paths, explicit shared endpoints, component/current references and rejection of a supposed series example with a parallel bypass |
| Mathematics | Long source paragraphs styled as equations or final answers without working | Separate formula and meaning, source-matched diagrams and staged operations, with units, domains and qualifications preserved |

Reusable concept models also cover fields, transformers, storage components,
measurement, functions, triangles, algebraic areas, phase, probability and other
actual course topics. Static diagrams, parameterized demonstrations and moving
animations are reported separately; using the animation canvas does not itself
make a diagram animated.

Native inspection found issues that structural tests missed: cramped parallel
circuit labels, colliding graph captions, a triangle label crossing its line,
and overlapping graph objects repainting one another's background. These are
treated as rendering defects rather than accepted because the document parsed.

The all-week source audit also found that broad word matching could select an
unrelated visual: “factoring” a current relationship chose an algebraic-area
diagram, a power triangle became a 3–4–5 geometry example, and a constrained
quadratic inherited a generic parabola. Electrical context now takes
precedence, and supported mathematical examples derive their parameters,
domains and results from the actual generated source. This includes degree
waveforms, complex powers, determinants, constrained extrema and rational
expression exclusions. Unsupported source forms are not assigned invented
numeric examples. Digital topics have their own bounded logic and timing
models instead of being routed through electrical-word coincidences.

The actual source is obtained through `Provider.lesson` before constructing
the permanent stages. A simpler curriculum catalogue omitted generated
applications and therefore could not establish full preparation coverage.
The preparation fixture now exercises those real applications as well as the
fixed concepts, for both contrasting teachers.

The controlled [before-and-after capture](before-after/comparison-summary.json)
feeds the same authoritative current-flow fact and minisegment input to e7 and
the updated renderer. The baseline has a static wire and full paragraph; the
updated presentation has a closed circuit, battery and resistive load, a
counting line, opposite direction arrows and four synchronized narration beats.
This is a reproducible fallback comparison, not a reconstruction of an
unavailable historical AI response.

![Baseline current-flow presentation](before-after/baseline/current-flow-board.png)

![Updated current-flow presentation](before-after/updated/current-flow-board.png)

### Questions and physical actions need their own ownership

The earlier drawing queue waited behind the lecture's suspended speech and
could start too late. The answering path could release the lecture before an
accepted drawing had been shown. The same pause conditions could also stop the
teacher's own approach or strokes.

A question visual transaction now captures class, generation, segment, request,
presentation, narration and animation checkpoints. Accepted physical drawing
work runs on its own owned route while ordinary instruction stays suspended.
The explanation accompanies drawing that has actually begun. Completion waits
for the actual board receipt and at least three seconds of visible inspection,
with follow-up questions retaining ownership. The prior lecture resumes from
its captured checkpoint only after that work resolves. Requested drawings are
retained in history rather than silently erased by restoration.

Physical presentation annotations similarly hold their exact narration part
until approach and strokes finish. A question can temporarily interrupt that
operation without releasing the annotation's separate hold. Generation-bound
ownership prevents an old slow route from writing into, releasing or crediting
a replacement presentation that reuses the same slide ID and beat index.

Native geometry verification then found that the original staged calculations
were top-aligned outside the teacher rig’s reachable writing band. Implicit
handwriting targets now use a reachable lower portion of their allocated
content cell, and actual glyph bounds are fitted within the target and the
measured reach intersection. The prepared text is suppressed only while its
owned handwriting exists; failed or erased ink restores it. Stage changes
filter active ink without deleting annotation history. The tested first-week
write targets fit both Mr Bro and Dr Volts, including signs and inequality
glyphs.

The native pass also exposed a notation mismatch: the algebra parser treated
the branch quantity `P1` as `P × 1`. Indexed engineering quantities now retain
their full source text through the physical glyph route, including explicit
multiplication and units. Ordinary fractions retain real numerator and
denominator geometry. The final native annotation fixture passed 284 checks
across six worked stages and 61 first-week write targets for both teachers.
It verifies stage ownership, reachable bounds, restored printed content after
erasure, and a circle around the actual handwritten denominator. The exact
capture hashes and images are in [annotation-native/summary.json](annotation-native/summary.json).

Physical references now use the compiled ink geometry, rather than the
different font geometry of the prepared equation. Host, guest and late joiner
receive the same bounded note metadata; unknown references have an explicit
whole-expression fallback diagnostic. The production paths for pointing,
circling, underlining and connecting share this resolver.

### Audio failures were too broad, and wall time was not playback evidence

Provider transport inherited simulation pause while its wall-clock deadline
continued. Realtime servicing now continues independently of game pause.
Speech recovery is per chunk: bounded recoverable retries, a specific exhausted
fallback, ordered later chunks, transcript and mathematical checks, voice
identity, cancellation and cache ownership remain intact. A failed middle chunk
does not poison every subsequent sentence. Hosts can replay already cached
audio or failure receipts to a joining peer without issuing duplicate synthesis.

The complete Mr Bro run also exposed a second issue: a 1,629.834 ms game-frame
stall let a wall-clock watchdog reject a completed WAV before Godot dispatched
its native finished signal. The original delivery correctly withheld credit
and retried that fact, so the eventual 35/35 receipts were valid, but the retry
was unnecessary. A real AudioStreamPlayer regression reproduces the race. The
fix allows a bounded signal-dispatch grace, credits only native completion,
still rejects a genuinely stuck player, and caps fixed-clip playback metrics at
the clip duration. Finished callbacks also check exact player identity so a
queued callback from a previous part cannot finish the next part sharing the
same utterance serial.

### Full-class diagnostics must outlive the inspector ring

The bounded inspector history is no longer the source of a complete export.
Every sanitized event goes to an append-only JSONL journal with a binary offset
index. A background writer batches records and flushes data and index before
reporting them written. The live inspector retains its small ring and builds
only visible controls. Full JSON, text and companion JSONL exports use the same
frozen capture boundary even while the class continues recording.

The waiting queue is bounded by 4,096 entries and a conservative 16 MiB
serialized-size estimate. One detached writer batch and container overhead can
also coexist; this is not a total-heap limit. Small-receipt bursts are not
rejected merely because a rendering stall delays the writer. Genuine queue or
storage failures are reported as incomplete evidence. API credentials and
private personal context remain redacted. Raw microphone audio remains a
separate explicit opt-in facility.

Immutable prepared content is sanitized once per plan identity/revision and
reused in diagnostic snapshots. Progress, receipts and failures are refreshed
each time. Compiled geometry and renderer nodes are reused for focus/playback
changes. A public rendering whitelist excludes raw host preparation evidence;
per-peer geometry baselines send compact state updates and request a reliable
full resynchronization when a client has lost its baseline.

### Assessment integration failure belonged to the fixture contract

The local fixture still parsed an older curriculum-envelope label. The actual
production request distinguished planned preparation evidence from delivered
evidence, causing fixture generation to fail and the test to observe fallback
questions. The fixture now parses the real envelope. Tests retain the
AI-authored-origin assertion and verify authorship, review, numerical checks,
human/NPC submission and persisted course results. Production assessments were
not replaced to make the fixture pass.

## Verification ledger

The environment is Godot 4.5.1 Mono with .NET 8 on Linux. C# builds passed with
zero warnings or errors, and the full asset import completed. Three exact
Windows-only CEF extension loading errors are reported as environment
exclusions; they do not establish Windows CEF functionality.

| Evidence | Verified result |
|---|---|
| Required real-relay Singleplayer and Host Game Play smoke | Passed at checkpoint 2; final-source rerun pending |
| Actual-source preparation | 1,784 presentations across all supported authored weeks of five courses, both teachers; zero invalid under the final source, graph-size and font-bounds gate |
| Educational quality fixtures | 409 checks; missing diagrams, wrong topology/units/graphs, final-only working, invisible references and clipped or unrenderable visuals are rejected |
| Delivery gate | 14 checks, including final inspection, question pause and no duplicate processing interval |
| Physical action ownership | 17 checks for write, underline, circle, connect, selective erase, slow approach, question interruption and generation replacement |
| Question visual transaction | 48 checks |
| Rich presentation transport | 50 checks with actual ENet host, guest and late joiner, room/formal routes, actual handwriting references and baseline-loss recovery |
| Embedded runtime | Smooth sampled sine, multiple focus targets, pause/seek/speed, expansion, exact restoration, annotations, late-join stage and renderer reuse |
| Measured board layout | 227 checks |
| Journal and export | More than 23 MB retained; 1,200-receipt blocked-worker burst; exact 1,200-event export boundary plus 40 later records; matching JSON/JSONL; reopen to 1,241 events; redaction, mutation isolation and honest storage failures |
| Inspector allocation | Reused prepared-content sanitization, fresh receipts, lazy visible controls, bounded raw editor and repeated open/close cleanup |
| Audio and provider protocol | Per-chunk recovery, transcript mismatch, stale routes, HTTP/WebSocket pause behavior, actual ENet cache replay and native-player frame-stall tests |
| Mr Bro full Main ELM253 | Six segments, 35/35 facts, host and guest, concurrent questions, 41 interactive presentations plus five classroom events, AI fixture assessment/review/grading and persisted completion |
| Contrasting teacher / final native drawings | Pending final run |
| Representative DC / mathematics Main | Pending final runs |

The final [preparation report](preparation-final/summary.json) covers ELM253
weeks 1–11 (506 presentations), ETY155 weeks 1–12 (379), MTH147 weeks 1–9
(301), MTH255 weeks 1–10 (398), and DGS266 weeks 1–8 (200). Unsupported
weeks are skipped explicitly; this is not a claim of 14 authored lecture
weeks for every course. The different teacher methods yield 982 Mr Bro
presentations and 802 Dr Volts presentations.

The exclusive categories are 1,317 presentations with an embedded animation
canvas, 139 with a separate circuit/diagram, 101 equation-only and 227
text-only. Within the embedded set, 337 have actual motion and 102 have
validated parameters, overlapping in 54 presentations; 932 are static
embedded diagrams. An animation canvas is not counted as proof of motion.
The compressed complete source/beat/element report is retained beside the
summary, with its decompressed SHA-256 for verification.

The full Mr Bro run took 768.5 seconds. Its provider was a local HTTP fixture
with synthetic one-second audio. The two native-rendered-peer Dr Volts attempt
failed after 519.5 seconds with an ENet disconnect at roughly 3–4 software
rendered FPS. The guest lagged behind the host; cleanup errors appeared after
the disconnect assertion. No out-of-memory cause is claimed without evidence.
The failed attempt is retained separately from successful verification.

The canonical voice suite has passing evidence for all 40 cases with no
warnings in their latest results. The initial complete run passed 39/40; a
question-context fixture needed the real room/formal state dependencies, and a
synthetic microphone fixture retained its generator playback during teardown.
Both were corrected without changing production audio behavior, and only the
affected cases were rerun. The [consolidated manifest](voice-final/summary.json)
explicitly records that this is not a single clean full run; original failures,
baseline evidence and per-case provenance remain in the same directory.

Older regression failures were reproduced on the unchanged baseline before
fixture corrections. These include outdated school/class interfaces, stale
manual-conversation nonces, a missing selected actor, an identity-context
deduplication expectation, secondary-subject prior knowledge and an expectation
that completed narration should repeat. Positive privacy, selected-target,
knowledge and no-repetition assertions remain in the corrected tests.

## Performance measurements

The controlled Main comparison uses identical source inputs, six simulated
students, seed, camera, renderer, resolution, PCM, captions, context calls and
board commands in two isolated worktrees. It separates idle, instruction,
animation, drawing, questions, paused classes, inspector modes, export and
cleanup. Automatic progression is held to make operations comparable. The new
physical approach and staged v2 lesson are verified separately by gameplay and
component tests. Per-window operation counts must accompany timing comparisons.

Native software rendering is not a target-PC GPU benchmark. Window-entry time
is included in the first frame and also timed separately. Subsystem capture
snapshots are cumulative; their totals must not be presented as exclusive costs
for one window. Raw frame samples, environment metadata and logs are retained.

The first controlled native comparison used a 1280 × 720 logical viewport,
six NPCs, the OpenGL compatibility renderer and Mesa llvmpipe on the same Xeon
host. Each window ran for approximately six seconds. The short, software
rendered samples are observational and have limited tail-statistic resolution.
They show mixed frame timings; this report makes **no blanket FPS improvement
claim**. The updated run was taken during development before the final content
and physical-annotation corrections. The final-source follow-up is recorded
separately when complete.

| Window | Baseline median / p95 (ms) | Updated median / p95 (ms) | Frame samples, baseline / updated |
|---|---:|---:|---:|
| no lecture | 98.20 / 111.13 | 95.51 / 133.46 | 61 / 62 |
| idle classroom | 131.29 / 257.15 | 126.98 / 179.00 | 36 / 45 |
| instruction | 130.48 / 222.97 | 143.28 / 225.10 | 42 / 39 |
| animation | 130.15 / 183.33 | 128.94 / 257.44 | 45 / 40 |
| drawing | 134.29 / 160.88 | 135.95 / 182.01 | 45 / 42 |
| questions | 144.29 / 253.83 | 169.75 / 287.94 | 39 / 33 |
| active closed | 136.27 / 174.86 | 162.34 / 284.40 | 44 / 34 |
| paused closed | 111.92 / 162.47 | 125.10 / 219.14 | 53 / 45 |
| active summary | 160.60 / 234.65 | 155.29 / 205.69 | 36 / 37 |
| active summary steady | 173.30 / 244.93 | 160.74 / 268.44 | 35 / 35 |
| paused summary | 139.07 / 191.34 | 136.02 / 183.12 | 42 / 43 |
| active raw | 165.14 / 222.03 | 160.75 / 220.22 | 36 / 37 |
| active raw steady | 186.46 / 303.21 | 155.92 / 187.67 | 29 / 38 |
| paused raw | 136.14 / 175.97 | 138.61 / 161.67 | 43 / 43 |
| export | 160.74 / 237.37 | 152.59 / 185.32 | 36 / 40 |
| closed after export | 137.27 / 205.16 | 132.09 / 158.79 | 41 / 45 |
| after class cleanup | 101.35 / 127.73 | 99.15 / 117.79 | 30 / 30 |

Every active window performed four caption updates and three context requests
in each revision. Windows with physical board updates performed three each.
PCM blocks were generated by elapsed time and differ slightly; exact counts
are retained beside every timing window. There were 33 context probes per run.

The complete active-lecture diagnostic-capture caller averaged **4.417 ms →
2.253 ms** across 56 calls in each revision; its observed maximum was **122.406
ms → 24.488 ms**. These are cumulative active-class samples, not per-window
costs. Relationship-save dispatch averaged **0.511 ms → 0.589 ms** across seven
calls in each run; that already ran asynchronously in the baseline. Full Main
release left three nodes and zero orphan nodes in both revisions, with seven
additional retained resources and about 1.9 MB additional static memory in the
updated process. The complete samples and workload counts are in
[performance-initial/comparison.json](performance-initial/comparison.json),
[baseline-samples.json](performance-initial/baseline-samples.json) and
[updated-samples.json](performance-initial/updated-samples.json).

The isolated prepared-slide transport fixture measures 39,424 bytes for its raw
document, 11,748 bytes for the first public document and 796 bytes for a repeated
checkpoint. The repeated checkpoint is about 98% smaller than the raw document.
This is not a whole-game traffic reduction claim: the full Mr Bro host process
sent about 500 MB including avatar and all classroom traffic.

Relationship and dossier periodic writes already used background workers in
the baseline. This change does not claim to have invented that behavior or
remove memory updates to improve a benchmark. Their dispatch/flush costs remain
measured by the existing full caller path.

## Remaining verification limits

- No live AI or real voice-provider credentials were used. Local fixtures do
  not establish natural voice quality, real-model semantic judgment or provider
  reliability on the user's connection.
- Hardware microphone behavior, acoustic echo cancellation and target Windows
  GPU performance are not established by these Linux runs.
- Native board fixtures establish raster/layout behavior at their documented
  viewing distance. Headless tests cannot establish classroom readability.
- The deterministic semantic validator covers recognized domain relationships;
  arbitrary future content still needs semantic review and visual inspection.

## Published history

| Checkpoint | Commit |
|---|---|
| Coordinated presentation, interruption, audio and journal foundation | `4de5a4eaf2c37e9cb5db3daafaddd0e81ee7af28` |
| Teaching content, synchronization deltas and diagnostic caches | `a1198e48f549e9fa047366c7635187d1b3283c90` |
| Ownership, audio-watchdog and source-validation checkpoint | `69398270b36f91211db5360fb7d4d4498f80b6ba` |
| Final implementation and verification | Pending |
| Merge into `windows-launcher` | Pending |

Each published checkpoint is verified against its GitHub branch reference and
the exact local tree. The final completion message will include the pull
request, merge commit and observed primary-branch verification.
