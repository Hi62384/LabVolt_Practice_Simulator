# Animator engine overhaul — verification record

Development branch: `dev/animator-engine-reliability-20261212`, based on
`3cee0514a9e8b9f0429fde5f25aaa09f98ea7c68` (`windows-launcher`). The first
published and independently fetched checkpoint is
`45232a0ed533cfe45c6d834cc77fcf36415bbd89`. The verified native-engine checkpoint is
`002cc8af0c2b4f201b0f6997f640d65672a23a50`.

## Result

All ten original provider responses from the collected December 11 reports now
compile into complete playable scenes. The final native replay passes **875
checks**, renders **321 frames** across **107 short visual cues**, and preserves
every spoken word. It checks both representative timing used before audio exists
and timing aligned to the four actual recorded utterance lengths. There are no
layout or choreography findings in those replays.

The engine owns construction, cue timing, connected mechanisms, measurements,
label progression and shared model state. The provider supplies a compact
semantic plan. Shorter visual cues retain continuous speech batching and do not
require an extra generation request or one TTS request per cue.

This is verified replay of actual prior provider JSON, with local native rendering.
It is not a new Luna generation, a measured live-provider bill, or independent
approval of every future subject. The manually authored reference library was
used to assess recognizable subjects, readable layouts, synchronized mechanism
and graph views, meaningful motion, and connected geometry.

## Recorded cases

The last two duration columns show the longest cue, not the full explanation.
New cue boundaries are estimated within the measured recorded utterance.

| Recorded run | Provider beats → engine cues | Exact words | Longest estimated cue | Longest audio-aligned cue |
|---|---:|---:|---:|---:|
| 23-03-29 | 5 → 9 | 96 | 5.4 s | — |
| 23-06-33 | 5 → 9 | 96 | 5.4 s | 6.0 s |
| 23-15-52 | 5 → 10 | 101 | 5.3 s | — |
| 23-17-09 | 1 → 9 | 101 | 6.4 s | 6.3 s |
| 23-17-46 | 5 → 12 | 125 | 6.0 s | — |
| 23-19-53 | 5 → 12 | 125 | 6.0 s | — |
| 23-20-13 | 5 → 12 | 125 | 6.0 s | — |
| 23-21-15 | 6 → 10 | 118 | 6.1 s | 5.9 s |
| 23-21-52 | 4 → 13 | 133 | 7.3 s | — |
| 23-22-54 | 9 → 11 | 118 | 6.1 s | 5.9 s |

The previously single-beat current example has a measured 38.3-second utterance.
The two resistance utterances last 46.65 seconds, and the playable copper example
lasts 42.3 seconds. No later successful retry substitutes for a failed primary.
The corpus contains no cue longer than 17 words after compilation.

Local compilation and checks took **145.68–364.24 ms per source**, with a
**264.66 ms median**, in the final diagnostic run. The complete native test took
29.53 seconds, including writing all frames. These timings exclude AI inference
and speech generation. Source JSON ranged from 1,300 to 3,627 bytes; the engine
expanded it into 31–77 objects and 7,730–15,729 bytes of renderer instructions.

Machine-readable results are in
[native-replay-summary.json](verification/animator-engine-20261212/native-replay-summary.json).
The exact original inputs remain in
[the regression corpus](../tests/procedural_animation/recorded_director_failures_20261211.json).

## Engine changes

- Pacing expands at most 12 provider beats into at most 40 runtime clauses,
  preserves exact narration, schedules each operation once, retains visible
  targets and maps repair errors to the original provider beat.
- Speech accepts the expanded cue count while keeping continuous utterance
  batching. The 101- and 118-word regressions each retain one utterance.
- Reusable material, atom, circuit, flux, ratio, AC and native assembly assets
  provide concrete geometry, semantic part cues and appropriate state changes.
- Qualitative resistance changes use continuous integrated carrier travel and
  opposing relative-flow/resistance indicators. They add no invented ampere or
  ohm readouts. Numerical measurements still derive from declared quantities.
- Counted flux always displays its carriers while a measurement advances. A
  display-only cumulative particle path cannot masquerade as measured crossings.
- Native mechanism and graph views share one model at readable sizes. Attached
  descendants inherit formula-driven motion, preserving placement, rotation,
  contact, and authored operations. Standalone primitives retain their old node
  budget; 18 independent parts still use 36 nodes.
- Sorted tracks, explicit state holds and interpolated start poses prevent
  same-time operation failures, premature reveals, disappearing captions and
  circuit/card collisions. Unit rows appear with their narrated concepts.
- Conservative local normalization accepts supported aliases, complete unit
  literals and unambiguous quantity identifiers. It preserves valid physical
  dependencies during recovery and records its work without mutating the source.
- Temporal validation rejects long unchanged explanations and repeated particle
  fields. It credits the first persistent teaching reveal once and rejects
  repeated blinking as progress. The next cue cannot disguise a static prior cue.
- Typography is checked through the actual 800 × 350 workbench renderer and its
  compressed reviewer image. Reusable labels, polarity signs and graph axes retain
  readable physical sizes after scaling; short labels and reflowed cards preserve
  the available space without relaxing the layout thresholds.
- Review packets use reversible tables for repeated engine geometry, exact cue
  narration, semantic identities and complete frame evidence. This avoids paying
  to repeat identical fields while preserving every value and diagnostic. The
  existing 22,000 encoded-character and 262,144 image-byte caps are unchanged.
  When a captured director scene still cannot fit, it remains a complete,
  unapproved preview with an explicit review-budget diagnostic; the engine does
  not silently replace available image review with source-only approval.

## Full workbench and review transport

The production generation path was also exercised in exact-script segment mode
with all ten first responses. The synthetic provider supplies only the original
composition, then deliberately rejects independent approval. Every case uses
one composition request, one local compile attempt, and one review request,
without a patch or replacement composition. Every original word survives in the
complete playable preview, and the deliberate rejection grants no approval.

The final headless suite passed **162 checks**. Its native counterpart passed
**218 checks** across **80 production frames**, including actual JPEG delivery
for every case. Review packets
decode back to the exact candidate and slide, and the complete frame evidence
matches its SHA-256 in the canonical JSON transport representation. A retained
fixture with real readability failures checks that compression also preserves
diagnostics when findings are present. Native frames have no layout errors, and
nonfinal endpoint captures remain inside their own narration windows.

Native review prompts span **17,878–21,955 encoded characters**, within the
unchanged **22,000** cap. JPEGs span **193,187–224,786 bytes**, within the unchanged
**262,144** cap. These are measured packet sizes from recorded-source replay,
not live-model token invoices. The separate overflow regression checks that an
oversized rendered review keeps its complete unapproved preview, makes no
substitute text-review request, and saves the budget diagnosis in the flushed
recovery journal.

The largest passing packet has 45 encoded characters of headroom. Larger
complete plans can still exceed the bounded review context; this is an explicit
unapproved-preview outcome, not a guarantee that every future plan fits.

The full-workbench summary is in
[workbench-replay-summary.json](verification/animator-engine-20261212/workbench-replay-summary.json).

## Verification completed locally

All listed engine tests used Godot 4.5.1 Mono.

| Verification | Result |
|---|---:|
| Original-source native replay, both timing modes | 875 checks passed; 10 cases; 321 frames |
| Semantic compiler regression, including native grips and novel mechanisms | 401 checks passed |
| Visual director mechanism regression | 201 checks passed |
| Authoring reliability | 83 checks passed |
| Semantic pacing | 58 checks passed |
| Choreography | 24 checks passed |
| Extended cue tracks and staging edge cases | 95 checks passed |
| Continuous illustrative flow and shared relative indicators | 59 checks passed |
| Director assets | 77 checks passed |
| Shared mechanism/graph, attachment, contact and node-budget tests | 100 checks passed |
| Native shared mechanism/graph fixture | 111 checks passed; 3 captured and inspected frames |
| Actual 800 × 350 workbench captures of current, voltage, AC and a generic mechanism/graph | 32 frames; zero layout findings; inspected compressed JPEGs |
| Paced speech batching | 15 checks passed |
| Presentation speech contract | 70 checks passed |
| Existing workbench transport/generation/playback/UI/reliability and semantic suites | 1,113 checks passed across 10 suites |
| First-response production generation, headless / native | 162 / 218 checks passed; all ten cases; exact transport round trips |
| Final semantic generation / semantic validation / segment plan after review changes | 85 / 85 checks passed; segment plan passed |
| Models / engine correctness / construction / line-label layout / composition | 126 / 293 / 96 / 71 / 124 checks passed |
| Reference packages / presentation evidence / presentation layout | 182 / 32 / 19 checks passed |
| Shared lecture, slide, speech-caller and speech-continuity suites | All five suites passed |
| Animation document transport through a real loopback HTTP provider fixture | Passed |
| Full C# build | 0 errors; 5 existing warnings |
| Main menu Singleplayer and Host Game, isolated profile and real local relay | Passed |
| Whitespace validation | `git diff --check` passed |

The full project on Linux reports three existing diagnostics because its CEF
extension is Windows-only. They are separated from application failures. The
speech-caller regression also reports an ObjectDB shutdown warning; its functional
assertions pass. Pure engine tests run in an isolated project without those
unrelated extension dependencies.

## Representative native frames

These are unchanged captures from the production renderer, not generated mockups.
The complete sequence is reproduced by `test_recorded_director_replay.gd` with
`LABVOLT_CAPTURE_VISUALS=1`; CI retains the full native evidence as artifacts.

![Copper wire cutaway](verification/animator-engine-20261212/copper-cutaway.png)

![Visible carriers and actual crossing measurements](verification/animator-engine-20261212/counted-current.png)

![Relative resistance and flow follow the same state](verification/animator-engine-20261212/resistance-change.png)

![AC source and graph use one clock](verification/animator-engine-20261212/dc-ac-shared-state.png)

![Native mechanism and graph use one model](verification/animator-engine-20261212/native-mechanism-graph.png)

## Acceptance limits

Fresh low-cost-model generation speed, token usage, price, TTS audibility and
held-out subject quality still require live provider runs. Offline tests do not
supply that evidence. Independent review remains required; a locally recovered
playable preview cannot grant itself scientific or visual approval.
