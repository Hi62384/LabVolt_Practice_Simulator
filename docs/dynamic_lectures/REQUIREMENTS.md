# Dynamic lecture completion audit

Baseline: `7f2113be9978c8041daefb2bd4f4773446741e06` on `windows-launcher`.
The complete user-supplied specification is preserved in [SPECIFICATION.md](SPECIFICATION.md).
This is a working audit. A row is not verified merely because code exists.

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

The complete two-peer formal and room-started classroom runs are in progress.
Rendered physical marker reach, classroom paper readability, broad regression
checks and the final section-by-section acceptance audit are still being
completed. Model-content fixtures and mocked semantic review are never treated
as evidence of live OpenAI quality. No real OpenAI credentials were supplied to
these isolated test profiles.
