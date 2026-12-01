# Curriculum, minisegment and complete classroom evidence

These artifacts contain deterministic fixtures and synthetic test identities. They do not contain private gameplay sessions, microphone recordings or live AI credentials. See the [implementation report](../../curriculum_minisegment_overhaul.md) for findings, architecture, test boundaries and limitations.

## Complete Main-scene runs

| Artifact prefix | Runtime and result |
| --- | --- |
| `elm253-mr_bro` | Headless Main, ordinary room, real ENet host/guest: six segments, 35/35 teaching receipts, 42 completed minisegments, assessment and saved official progression. Both peers exited 0. |
| `elm253-dr_volts` | Native X11 Main, ordinary room, real ENet host/guest: the same six segments and 35 requirements, 37 completed minisegments, two physical board drawings, one inserted clarification, assessment and saved official progression. Both peers exited 0. |
| `ety155-formal-recovery` | Headless Main, actual formal schedule selecting Bill, real ENet host/guest: four segments, 18/18 receipts. Two rejected plans recovered through a local fallback; three rejected assessment drafts recovered through one explicit retry. Both peers exited 0. |

For each prefix, `-run.json` contains the runner result, clean exit status, unexpected-error inspection, observed resource counters and provider request counts. `-delivery.json` contains the host's completed educational ledger, actual activity counts and full executed minisegment plans. `elm253-teacher-comparison.json` checks identical segment and requirement IDs across the two teachers.

The provider is a local HTTP fixture. Semantic-review decisions are mocked; TTS is a one-second synthetic tone. All classroom, board, interruption, activity, grading, persistence and ENet execution use the production code. Reported usage tokens are synthetic fixture accounting. These artifacts must not be presented as live-model teaching quality, real audio quality or billed API usage.

The ELM253 runs used different render modes and overlapped other integration work. Their elapsed times, FPS, memory and CPU numbers are functional diagnostic observations, not a controlled teacher-performance comparison. The separate [runtime benchmark](../classroom-runtime-2026-12-01/README.md) controls its comparison workload and isolates timing.

## Component evidence and corrected assertions

- `lecture-components-initial/`: the full 35-case initial selected lecture run, including its two preserved stale assertion failures and the 33 passing cases.
- `lecture-components-feedback-followup/`: the corrected predefined-provenance assertion, all 20 checks passing.
- [The board/speech evidence](../board-speech-2026-12-01/README.md): the corrected transparent physical-board assertion, passing without warnings, plus the independent native board and voice suites.
- `final-segment-bounds/`: final-source reruns of complete local plans and the minisegment state machine after adding completed activity counts to the planning context. Both pass without warnings. All 378 plans remain valid; maximum planning input is 14,823 characters, with local plan sizes from 1 to 11.
- `response-limits.log`: plan transport/JSON boundary and obsolete whole-week purpose rejection.
- `cache-restart.log`: separate write/read process verification for packaged curricula and retained explanation variants.
- `menu-startup-result.json`: final isolated Singleplayer and Host Game menu smoke with native rendering and the repository's actual local Worker/DurableObject relay. Passed with exit 0 and no unexpected errors. This fixture triggers button signals; it does not claim a new physical-pointer test.

The source's Windows-only CEF extension emits three known startup errors on Linux. The result files list those exact messages separately. Unexpected errors, assertion failures, missing pass markers and unsuccessful process exits remain failures. Software-renderer feature warnings are recorded in native logs.

## Reproduction

Use a built/imported Godot 4.5.1 Mono project with its matching .NET runtime. Replace the example executable paths; each output directory must be new so saves are isolated.

```sh
python3 tests/campus/academics/run_dynamic_lecture_network.py \
  --godot /path/to/Godot_mono --dotnet-root /path/to/dotnet \
  --route room --course ELM253 --teacher mr_bro --timeout 900 \
  --network-port 26371 --fixture-port 28774 --output /tmp/elm253-bro

python3 tests/campus/academics/run_dynamic_lecture_network.py \
  --godot /path/to/Godot_mono --dotnet-root /path/to/dotnet \
  --route room --course ELM253 --teacher dr_volts --timeout 900 \
  --native --xorg-display 121 \
  --network-port 26372 --fixture-port 28775 --output /tmp/elm253-volts

python3 tests/campus/academics/run_dynamic_lecture_network.py \
  --godot /path/to/Godot_mono --dotnet-root /path/to/dotnet \
  --route formal --retry-failures --timeout 900 \
  --network-port 26373 --fixture-port 28776 --output /tmp/formal-recovery
```

The runners launch host, guest and local provider in the same process network environment. No OpenAI key is needed. Keep performance timing separate from these integration runs.
