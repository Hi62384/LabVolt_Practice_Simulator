# Action and event acceptance evidence

This ledger separates component fixtures from rendered gameplay and full network
runs. It accompanies [REQUIREMENTS.md](REQUIREMENTS.md) and
[VERIFICATION.md](VERIFICATION.md). The final local gates and external limits
are stated explicitly.

## Interruptions by teaching action

`test_lecture_interruptions.gd` executes the production faculty completion guard,
speech suspension/resumption and curriculum coverage functions for both formal
and room state bindings. Its initial run passes **324 assertions across 16
cases**. It uses actual speech-player nodes with synthetic PCM and controlled
completion callbacks, plus controlled visual completion clocks. It does not
pretend to be eight full rendered lectures.

Every case retains the pending action, already taught facts, current segment,
board object identities and presentation identity. Two simultaneous question
reservations hold teaching; clearing only one cannot resume it. The direct
answer finishes before the same suspended narration instance resumes, queued
speech survives, unfinished visuals prevent early coverage, and completing the
action twice cannot duplicate credit. Erasing and questions do not grant a new
fact. The following fact remains untaught when progression resumes.

| Required action | Executable fixture case | Additional integration evidence |
| --- | --- | --- |
| Verbal explanation | `explain`, both bindings | Real speech-player playback lifecycle; full native room class with concurrent typed questions |
| Physical writing | `write_board`, both bindings | Native physical board run 9; formal/room ENet board state and endpoint parity |
| Physical drawing | `draw_board`, both bindings | Native run 9 directly interrupts and resumes drawing |
| Physical erasing | `erase_board`, both bindings | Native marker/eraser tracking and selective erasure; 1,197 director/board-state checks reach object, region and full clearing while preserving relevant equations; final native region, protected replacement and whole-board clearing pass, with lifted travel measured separately from contact |
| Student questioning | `check` and `directed_question`, both bindings | Bounded answer window and question-scoped ready/clarify fixtures; native room participation |
| Worked example | `work_example`, both bindings | 262 current faculty/presentation integration assertions; final real-Main short physical calculation and complete four-page example pass; maximum marker error 5.262 mm |
| Presentation | `static_slide`, both bindings | Native readable slide; authoritative paging passes nested pause and skewed late-join fixtures plus real ENet projection; final native question pause/resume preserves the page and text reveal |
| Class event | Complete event lifecycle sweep below | Event clocks, nested question/unattended pauses and boundary resumption; native room events |

The component evidence is in [interruption-matrix.json](evidence/interruption-matrix.json).

### Other interruption paths

| Path | Evidence and limits |
| --- | --- |
| Concurrent human questions | Both full native room/formal host/guest typed questions; original facts retained and new actions follow their completion. |
| Repeated and overlapping interruptions | 380 actual queue/router/speech-player checks: bounded admission, accepted follow-ups, original action resumption, two admitted microphone recordings, cancellation/timeout and exclusion paths. Local PCM and replies; no hardware/live provider. |
| Raised hands | Existing event service and replicated hand-state checks; 34 production ordinary-queue checks across room/formal bindings; 11 actual public-projection/avatar-renderer checks, including the corrected formal gesture and identity/departure filters. Invitation speech and roster/position inputs are fixtures in these lightweight tests. |
| Direct conversation and queued speech | Production speech-player priority/suspension tests; voice route ownership, stale target and cancellation regressions. Typed questions run in the native class. |
| Microphone | Synthetic PCM capture/segmentation, routing, transcription protocol and per-peer duplicate protection; physical microphone and live transcription remain unavailable. |
| Disconnect and identity changes | Existing ENet event departure and assessment reconnect tests, stale voice context/ownership tests, and actual-Main MTH reconnect fixture. |
| Unattended lecture | Actual Main formal and room test: immediate suspension, exact resume, no grade changes, 120-second termination and room reuse. |

## Complete event lifecycle matrix

The 21-row sweep uses the real controller boundary selector, service, rounds,
shared work, scoring, NPC academic behavior, timer resolution, resource cleanup
and next-segment advancement. It passes **715 assertions**. Human identities,
clock and any necessary creative NPC prose are deterministic fixtures. Every
row tests observers/private fields, pause/resume, normal completion and return
to the next curriculum segment without granting that segment's facts or changing
official marks. Quiz variants execute all configured rounds.

The earlier `test_dynamic_classroom_events.gd` sweep primarily covers
preparation/start, authorization and cancellation. It is complementary to this
full lifecycle sweep, not a substitute for it. Generated question validity,
provider failure/retry, provenance, taught-only eligibility and cache reuse have
separate event-bank tests.

| Activity | Rounds | Human submissions | NPC submissions | Additional verified behavior |
| --- | ---: | ---: | ---: | --- |
| `practice` | 1 | 2 | 2 | wrong answer retry and final incorrect mark; timer resolution, feedback and resource release |
| `quiz` | 3 | 6 | 6 | speed points, streaks and leaderboard; timer resolution, feedback and resource release |
| `pop_quiz` | 1 | 2 | 2 | speed points, streaks and leaderboard; timer resolution, feedback and resource release |
| `rapid_fire` | 3 | 6 | 6 | speed points, streaks and leaderboard; timer resolution, feedback and resource release |
| `trivia` | 2 | 4 | 4 | speed points, streaks and leaderboard; timer resolution, feedback and resource release |
| `board` | 1 | 2 | 2 | selected writer and recorded board stroke; wrong answer retry and final incorrect mark; timer resolution, feedback and resource release |
| `group` | 1 | 2 | 2 | team notes, votes and NPC collaboration; wrong answer retry and final incorrect mark; timer resolution, feedback and resource release |
| `peer_tutoring` | 1 | 2 | 2 | team notes, votes and NPC collaboration; wrong answer retry and final incorrect mark; timer resolution, feedback and resource release |
| `entrepreneur` | 1 | 2 | 2 | team notes, votes and NPC collaboration; wrong answer retry and final incorrect mark; timer resolution, feedback and resource release |
| `demonstration` | 1 | 2 | 2 | timer resolution, feedback and resource release |
| `practical` | 1 | 2 | 2 | timer resolution, feedback and resource release |
| `prediction` | 1 | 2 | 2 | earliest correct winner and points; timer resolution, feedback and resource release |
| `mistake` | 1 | 2 | 2 | timer resolution, feedback and resource release |
| `teacher` | 1 | 2 | 2 | wrong answer retry and final incorrect mark; timer resolution, feedback and resource release |
| `mystery` | 1 | 2 | 2 | progressive clues; timer resolution, feedback and resource release |
| `duel` | 1 | 1 | 1 | human/NPC volunteers and locked competitors; earliest correct winner and points; timer resolution, feedback and resource release |
| `pass` | 1 | 2 | 1 | three sequential host-checked steps; timer resolution, feedback and resource release |
| `race` | 1 | 2 | 2 | earliest correct winner and points; timer resolution, feedback and resource release |
| `memory` | 1 | 2 | 2 | preview hidden then answer window; timer resolution, feedback and resource release |
| `discussion` | 1 | 2 | 2 | ungraded human/NPC explanations with speech dispatch; timer resolution, feedback and resource release |
| `presentation` | 1 | 2 | 2 | ungraded human/NPC explanations with speech dispatch; timer resolution, feedback and resource release |

The full machine-readable matrix is [event-lifecycle.json](evidence/event-lifecycle.json).

Short breaks have separate boundary, duration, pause/resume and occurrence-limit
checks. The ten-lap activity has actual Main checkpoint/distance tracking, human
decline, cancellation and collision-aware return checks. Its clean final combined
run passes: both NPCs complete all 41 checkpoints, return seated at their exact
destinations, and leave no pending return jobs. The human declines without
blocking normal round closure. The activity takes 392.437 seconds of its
598.261-second allowance. Recorded NPC distances are 507.265 m and 534.699 m;
the largest observed tick displacement is 2.681 m, with that tick's delta not
separately recorded. This is real Main headless physics/navigation with a local
NPC setup, not rendered exercise or live-provider evidence. See
[laps-native.json](evidence/laps-native.json). No physical event is considered
verified merely because its dialogue played.

## Mathematical writing follow-up

The modern board no longer clips pure formatted equations along a centerline.
Shared vector paths trace the numerator, denominator, fraction bar, powers,
lowercase variables and Greek symbols. The 4,604-check fixture covers 49
expressions and 2,009 reveal states, including exact completion after a
near-complete update and exact clearing after a near-empty update.

The native Main follow-up naturally completes both equations with every final
line endpoint present, freezes unfinished ink during a real faculty question
reservation, and resumes the same strokes. Its 72 marker-to-visible-ink contact
samples have maximum error 0.000003845 m. A fresh native ENet projection check
also passes all ten writing/drawing/erasure/replacement documents and four
presentation-clock cases. See [equation-native.json](evidence/equation-native.json)
and [compact-board-native.json](evidence/compact-board-native.json).

The current progressive-presentation fixture has 262 applicable assertions;
two former slide-only assertions no longer apply because the expanded glyph
library correctly writes their minus-sign example. The notation fixture covers
that supported physical path. Earlier measurements retain their original scope.
