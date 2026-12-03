# Fresh generated teaching presentations

This overhaul makes the fixed curriculum the source for a **new, session-owned
AI composition**: minisegments, narration, diagrams, equations, and procedural
animation are generated together. A prepared presentation is displayed directly,
and its visual cues follow actual speech playback. Completed lesson presentations
are not loaded from a persistent content cache for a new class.

The implementation and the verification have different coverage. The production
generation contract reaches every shipped lecture requirement. Controlled
presentations, native captures, real PCM playback, and multiplayer tests exercise
representative behavior. No live model or paid voice service was available in
this environment, so this report does not claim that every possible generated
explanation has been scientifically or visually reviewed.

## Review map

| Record | What it establishes |
| --- | --- |
| [CI repair follow-up — 2026-12-03](CI_REPAIR_2026-12-03.md) | Confirmed CI causes, repaired source/fixture contracts, current local regression results and explicit pending full-class/Windows acceptance gates. |
| [Curriculum and visual coverage](COVERAGE.md) | Actual provider inventory, exhaustive source/prompt contracts, nine independent test compositions, native frames, explicit untested coverage. |
| [Engine and runtime](ENGINE_AND_RUNTIME.md) | Declarative engine, measured motion, transport, first-render receipts, numerical formatting, software-rendered Main benchmark and its source scope. |
| [Speech, startup and diagnostics](SPEECH_AND_STARTUP.md) | Provider scheduling/recovery, actual PCM clocks, interruption behavior, native menu routes, clipboard and inspection UI, retained earlier test attempts. |
| [Supplementary explanations](QUESTION_FAILURES.md) | Bounded visual repair, truthful failure/history handling, question first-frame gate and exact original-presentation restoration. |
| [Main multiplayer verification](MULTIPLAYER.md) | Two native Main scenes and real ENet, delayed guest PCM, failed preparation/retry, actual playback and concurrent questions. |
| [Reproduce the Main test](../../../tests/campus/academics/DYNAMIC_LECTURE_NETWORK.md) | Runner commands, controlled local HTTP provider, selected source subset and the limits of this integration fixture. |
| [Additional integration regressions](evidence/integration/manifest.json) | Actual prepared-audio endpoints, snapshot privacy, transport, scientific alternatives and character/question accounting. |

The evidence directories include raw logs, structured traces, native screenshots
and checksum manifests. Test-authored scenes and provider replies are identified
as fixtures. Source receipts distinguish pinned runs from hashes observed later
during packaging. Historical failures are retained where the evidence package
consolidates repeated attempts; a later PASS is not substituted into an earlier
log.

## Runtime generation and recovery

The authoritative course provider still owns the course, week, main segments,
required facts, examples, formulas, misconceptions, and prerequisites. These are
not generated anew. The production route is:

1. `presentation_generation.gd` creates a cryptographic session identity tied to
   the class owner and source revision. A different session clears old prepared
   presentation state. Resuming the exact active session preserves its work.
2. `segment_minisegment_plan.gd` divides each main segment into bounded source
   portions. Each portion supplies complete required text and prerequisites,
   including the source material from earlier portions, circuit resources and
   variable/unit definitions.
3. The model returns a session-matched plan with coordinated narration and
   declarative slides. Structural compilation, deterministic scientific/visual
   checks, and a separate semantic review must succeed before it becomes ready.
4. Preclass preparation works through the stages with concurrency limited to two.
   The class remains in preparation until its required stages are ready. Provider,
   validation, cancellation and timeout failures remain explicit.
5. Valid material is retained in an in-memory draft. Repair requests contain the
   missing or rejected requirements. A failed later portion, cancelled review,
   or manual retry does not discard accepted earlier work. A review outage can
   retry the review without regenerating already accepted content.

Each portion contains at most four facts; a stage supports up to eight portions.
The shipped inventory's largest stage contains ten facts in three portions. The
automatic generation/repair budget is two attempts per portion. An explicit
later retry is still possible, preserving the same session and valid draft.
Preparation deadlines are bounded according to stage count.

The runtime does not silently substitute an authored presentation, a generic
moving dot, a definition card, or independent reading when fresh generation
fails. Existing authored scenes and legacy executors remain for compatibility
and regression tests, but the normal fresh preparation path does not select
them. Persistent speech/model caches are separate from completed lesson content.

New attempts carry a fresh-composition instruction and a pedagogical approach
suggestion. The audit compares semantic composition fingerprints across
independent session receipts; coordinate, color, wording, and opaque-ID changes
alone do not establish novelty. With no live model sessions here, meaningful
cross-session output diversity remains unmeasured.

## Procedural engine and scientific safeguards

The model produces bounded data, not executable code. The local compiler accepts
safe mathematical expressions and declarative primitives, including paths,
polygons, graphs, groups, transforms, anchors, path-following motion, particles,
component symbols, coils, value readouts and camera motion. Authors can use
arbitrary object IDs and compositions; explicit semantic roles connect physical
roles to real geometry. External scripts, URLs and resource loading are not part
of the presentation language.

Measurement readouts can use elapsed time, actual particle crossings and derived
expressions. Parameter history is retained so changing a rate does not rewrite
the previously accumulated charge. Pause, seek, restoration and transport tests
check that counters follow simulated motion. The engine is a reusable drawing
and analytic motion system, not a general circuit solver or a complete
dimensional-analysis engine.

Validation rejects empty or unreadable geometry, excessive prepared text,
unresolved references, narration that differs from its beat text, and unchanged
artwork for a changing process. Numerical equalities and electrical units are
checked both in top-level equations and in labels embedded inside a scene.
Path-following carriers count as real motion. A single conducting electrical node
is validated as a node rather than incorrectly requiring parallel resistor loads.
Parallel/series circuit checks use explicit supplied topology; unfamiliar science
still requires subject review.

These guards catch concrete errors but cannot prove that an arbitrary generated
explanation is scientifically complete. Independent semantic review and retained
render evidence remain separate requirements. The coverage auditor does not
promote tool availability or a structurally valid slide into scientific coverage.

## Narration, rendering and questions

Prepared visuals appear directly. The teacher may point to actual current
geometry; handwriting is reserved for short explicitly requested live annotations.
The prepared-slide route no longer inserts mandatory 2.5-second waits before
and after each slide. Its requested fixed inspection interval is zero. Explicit
educational observation pauses are bounded and require a reason.

The first frame still has to exist. A native board records the matching renderer
draw and subsequent `frame_post_draw`, scoped to the current slide generation.
Hide, clear, replacement and deactivation invalidate that receipt. A headless
server uses a separately labeled logical-readiness result without claiming a
rendered frame. A missing board produces a bounded, visible failure.

Visual beats start at actual audible part events, or at the explicitly identified
caption/virtual-audio fallback. Simulation time comes from mixed playback
positions or consumed streaming PCM frames. A queued request, synthesis estimate
or arbitrary timer cannot advance a prepared demonstration. Completion captures
the exact final sample before the audio player resets its cursor.

The speech scheduler prepares a bounded two-sentence lookahead and publishes
parts in order. Buffer starvation freezes the audio-driven visual clock. Streaming
recovery waits for newly consumed audio before declaring progress. Kokoro worker
failures use bounded cooldown/restart ownership rather than a permanent failure
latch; a local provider failure does not silently enable paid fallback. Sentence
segmentation distinguishes mathematical variables and units from initials and
other abbreviations.

The real Main test exposed an additional nested-interruption defect: after two
answers, a release could resume the inner answer while leaving the original
lecture suspended. An explicit channel release now reaches all currently
suspended layers. An automatic priority restoration still preserves an unrelated
outer manual pause. Separate real PCM tests cover both behaviors.

Supplementary questions use `present` with coordinated narration and visuals.
Malformed proposals get one targeted repair. A rejected drawing or failed edit
produces an explicit response before conversation history is recorded. A new
explanation cannot bypass this contract through a standalone legacy `create`
scene. A valid original `action:null` remains permitted for an explanation that
does not need a new demonstration.

The supplementary slide waits for its first-frame receipt, speaks its own beats,
allows a short inspection, then restores the exact original presentation,
animation history, values, annotations, audio player and narration position.
Cancellation and nested replacement guard both the transaction and request ID.
Supplementary delivery does not create original curriculum fact credit.

## Guest playback synchronization

A host's audible moment can precede a guest's because PCM transport or buffering
is delayed. The old receiver could therefore animate while its own speech player
was still waiting. The new receiver buffers only already published cues, keyed
by speech serial and part. It releases them against the guest's actual local
audio/caption sample and preserves final-part endpoints from lifecycle events.

Each published cue carries the current animation origin and bounded motion
history. That lets a delayed or newly joined viewer reconstruct the cue even if
the host has since looped its scene. Scene revisions survive projection so the
renderer reloads changed geometry. Within-part interactive changes have a new
revision and actual sample anchor, so they cannot overwrite the earlier state
that a delayed viewer is still hearing.

The projected canvas is externally clocked: its own wall-clock interpolation is
disabled. The existing playback engine advances from local consumed samples,
preserving loop and stop-cue behavior. Unknown streaming durations remain
unknown; an initial PCM prefix does not become a permanent duration limit.
Host state, future narration instructions and assessment data are not copied into
the guest's private class state.

## Coverage and representative evidence

| Course | Lecture weeks | Production main segments | Requirements | Named concepts |
| --- | ---: | ---: | ---: | ---: |
| ELM253 | 11 | 48 | 229 | 120 |
| ETY155 | 12 | 41 | 169 | 81 |
| DGS266 | 8 | 24 | 88 | 47 |
| MTH147 | 9 | 38 | 136 | 63 |
| MTH255 | 10 | 38 | 180 | 89 |
| **Total** | **50** | **189** | **802** | **400** |

The exhaustive contract passes **45,644 assertions**, including 315 portions and
2,026 eligible-teacher prompt variants. All 50 source-resource records, including
12 circuit netlists, and 451 variables-and-units records survive the production
request route. Coverage accounting passes 1,647 checks. These totals describe
source routing, not 802 generated and visually approved presentations.

Nine independently composed test presentations pass 137 strict compiler and
scientific checks. Native capture provides 27 board frames and nine seated views:
charge/current measurement, transformer ratio, capacitor charging, inductor
current, balanced three-phase supply, branching DC, algebraic balance, complex
rotation and digital logic. Those fixtures cover nine selected requirements;
the other **793 requirements are not visually validated by those fixtures**.

![Representative native board captures](evidence/contact-sheet.png)

The Main integration fixture separately selects seven unchanged requirements
from the first two ELM253 Week 1 segments. It tests actual preparation and delivery
with a local controlled provider, not live AI. The runner must verify completed
production receipts rather than insert taught-fact credit itself. Its detailed
final results are preserved with the multiplayer evidence.

## Verification results

The final native startup and Main multiplayer runs used stable production
sources after the receiver and Canvas fixes. Earlier focused suites and the Main
performance benchmark retain their own source provenance; their results are not
relabelled as measurements of the final source tree.

| Gate | Observed result and scope |
| --- | --- |
| Final .NET Debug build | PASS, 4.144 seconds, zero errors and one existing `SYSLIB0014` warning. |
| Final native menu routes | PASS for actual pointer-operated Singleplayer and Host Game, using a real local relay. All 798 captured source/configuration/runtime entries stayed unchanged during the accepted run. |
| Full native Main host/guest | PASS in 98.09 seconds. Seven strict prepared facts; six actual delivered-fact receipts and six guest audio-complete presentations across two main segments, with both narration beats. No fixture inserted taught-fact credit. |
| Delayed guest playback | Twenty-nine clips became available 461–549 ms after scheduling. Thirty-eight samples of the actual board while local speech waited showed zero animation-motion violations. |
| Questions during Main playback | Three pause and three resume events on each peer; the interrupted original utterance completed after two concurrent answers. Targeted preparation retry retained accepted material. |
| Receiver geometry/history | 49 checks passed for scene revisions, local audio anchors, loops, late joins, conditional stops, measured histories and redraw invalidation. |
| Receiver actual PCM | 32 checks passed for delayed clips, future host cues, starvation, interruption, exact final samples, stale serials and growing streams. |
| New continuous regression selection | All nine opt-in cases pass through the existing isolated-data runner. The same selection is registered in the existing Windows `focused-lecture` CI job; this local result does not claim a completed remote CI run. |
| Presentation frame readiness | 26 native first-frame checks and eight separately labelled headless checks. Supplementary first-frame ownership/readiness passed 26 checks. |
| Speech and lecture regression records | Latest retained results include 26 distinct speech cases and 33 distinct lecture regression cases. Historical failed attempts are retained; these categories overlap other focused tests and are not summed into one test total. |
| Diagnostics UI | 20 native interaction checks, including selection, horizontal/vertical scroll retention, copy, explicit refresh, minimum-size usability and secret redaction. |

All accepted runtime logs were checked for unexpected engine and script errors.
The only environment exclusions were the three documented Linux CEF startup
messages. This is not a claim of Windows execution or live AI output quality.
The first local invocation of the new CI selection omitted the installed .NET
runtime environment and failed before entering any test. Its logs remain in
`evidence/integration/ci-environment-attempt`; the configured rerun is retained
separately and passed all nine cases.

## Costs, performance and remaining limits

**Live generation cost and latency were not measured.** No OpenAI API credential
was present, and no paid requests were made. A zero test bill is not a zero-cost
lecture estimate. Production request records preserve returned usage, request
identity, latency and locally estimated cost; missing usage remains unreported.
The fixed-budget tests and local HTTP fixture timings are not provider pricing
or live model performance evidence.

The full Main benchmark completed 17 workload windows and eight cleanup cycles
under Godot 4.5.1 Mono, native X11, Low settings, 1280 × 720, and llvmpipe software
rendering. Instruction averaged 14.77 FPS and the controlled animation 14.15 FPS;
root rendering itself consumed approximately 47–49 ms. This is not a target-PC
GPU forecast or an improvement-versus-baseline claim. The benchmark source
snapshot predates later receipt, formatting and receiver corrections, which have
their own focused tests. See the runtime report for raw intervals and exact
source provenance.

The later receiver test separately measured 200 warmed projection-and-Canvas
updates at 13,114 microseconds total, or 65.57 microseconds per update, with 64
retained cues and 32 utterance records. This excludes rasterization, PCM,
networking and initial compilation; it is not a frame-rate benchmark.

Eight cleanup cycles retained stable node/resource counts and zero orphan nodes,
but objects increased by 655 and static memory by 14.64 MiB. That observation
does not establish a specific leak or prove all retained state is bounded.
After Main teardown, three nodes and zero orphan nodes remained. Target hardware
profiling and longer allocation tracing would be needed for a stronger memory
or performance conclusion.

Other material limits are explicit:

- Native verification ran on Linux. The unavailable Windows-only CEF extension
  produced three recognized startup messages; any other engine/script error was
  treated separately. A native Windows execution was unavailable here.
- Synthetic PCM and a controlled worker prove timing/recovery contracts, not
  natural voice quality, physical-speaker output or real Kokoro model inference.
- Loopback ENet and injected delays exercise actual networking and receivers;
  they do not characterize every internet connection.
- Deterministic scientific checks, model semantic review, native rendering and
  whole-curriculum scientific coverage are distinct evidence categories.

## Recovery and publication

Work is preserved on `dev/ai-presentation-overhaul-20261203`. Verified published
checkpoints include:

- `d8e72aa85d58e71fd83c85e70b351bf188056aca` — procedural motion and scientific primitives.
- `c5b039d4085289a0377cc0a95dacd898cd3ecdb0` — fresh sessions, coordinated generation and audible timing.
- `9ee4c32a6bfb642fb008d6d3accfb56060ddc25e` — recovery, full curriculum contracts and question validation.

The final verification checkpoint and merge record are reported in the pull
request and final handoff. No force push or primary-branch history replacement
is part of this workflow.
