# Real Main classroom performance comparison

## Result and scope

The controlled native **Main scene** comparison passed on both the original
`ffe482029be8fe3813fa039ea227469b600a153a` and the final updated source snapshot.
The inspector's multi-second pauses and large retained text buffers are
reproduced in the original application and removed by the updated implementation.
Ordinary active-classroom frame rate remains in the same low range in this
software-rendered environment; the final observation is 12.56 FPS against
13.28 FPS originally. No general rendering-speed improvement is claimed. These results do not establish a target Windows
GPU frame rate or the performance of a live model/provider.

The final run also includes a second confirmed fix: collapsed summary rows now
create their children **when expanded**. An initial diagnostic pass found that
the first lazy-tab implementation still built about 24,000 hidden Tree items for
the complete authored curriculum. The final summary has approximately 550 more
engine objects than the closed classroom, rather than those 24,000 descendants.
The allocation regression verifies actual expansion and preserving expanded rows
after a refresh.

## Method

- Godot **4.5.1 Mono**, native X11, OpenGL compatibility renderer, Low preset,
  **1280 × 720** effective viewport, VSync disabled, uncapped engine frame rate.
- AMD EPYC 7763 host; **Mesa llvmpipe / LLVM 19.1.7 software rendering**. The
  engine's reported render CPU/GPU counters describe this software renderer;
  they are not hardware GPU measurements.
- Two complete, separate worktrees, with the original source at `ffe4820` and
  the final updated snapshot at `48df126` plus the completed-activity-counts
  prompt field. Each version's C# assembly was built from its own sources.
  Imported immutable assets were shared. All **32** changed runtime-file hashes
  in `source-snapshot.json` matched the final implementation worktree. The
  final-source build passed with zero warnings and zero errors.
- The same production Main scene, fixed seed, actual ELM253 Week 1 classroom
  creation and enrollment, Mr Bro, six seated classmates, fixed seated-view
  camera, eight board text objects, and the same authored electrical explanation.
  The saved screenshots confirm equivalent visible classroom content.
- Automatic lecture advancement is held to make the activity schedule
  reproducible. Actual NPC simulation, scene rendering, board validation and
  compilation, captions, context retrieval, debug recording, inspector controls,
  and report exports run through production code.
- Each class is seeded with 24 character-context events. Active windows request
  a local caption every 1.8 seconds, construct character context every 2.2 seconds,
  and alternate a real board edit every 2.4 seconds. Slow frames naturally delay
  these actions; exact completed action counts are recorded with each window.
- The unchanged production C# microphone processor receives synthetic 20 ms
  PCM blocks at a scheduled 50 Hz, with at most ten catch-up blocks per observed
  frame. This exercises numerical processing and the Godot/.NET boundary.
  It does not open a microphone, test device drivers, or prove capture-buffer
  preservation during a stall; that has a separate microphone-stall regression.
- Eleven four-second windows cover no lecture, active/paused closed inspector,
  opening and steady summary, paused summary, opening and steady raw JSON, paused
  raw JSON, export, and closing after export. A final three-second window follows
  eight complete class/inspector create/reset cycles. All heavy tests from other
  agents were held during the sequential comparison.
- No provider or hardware microphone is used. Synthetic fixture captions are
  rendered; live STT accuracy, TTS quality, multiplayer traffic, and full lesson
  completion are tested separately.

The original baseline comes from the earlier sequential paired run. After final
receipt, curriculum, and board-layout fixes, the updated side was measured again
in isolation against that retained baseline. This final-source follow-up is
**not an immediately adjacent pair**. Reuse checks verify the identical fixture
hash, workload, successful raw baseline report, engine, renderer, viewport,
processor, and class population. Other heavy jobs were stopped during measurement.
The earlier paired summary and its source identity remain in
`initial-pair-comparison.json` and `initial-source-snapshot.json`.

These are controlled observations, not a statistical benchmark campaign. Short
windows and software rendering make small differences noisy. The large inspector
stalls/allocation differences are also supported by isolated tests. The three-second
post-cleanup window measured 18.06 FPS in the final run versus 24.42 originally;
this observation is retained without inferring a cause from a single short window.

## Frame intervals and retained memory

Memory below is the Godot static-memory counter at the end of each window, in
decimal MB. It is not whole-process resident memory. FPS and p95 are computed
from actual observed frame intervals.

| Mode | Original FPS | Final FPS | Original p95 ms | Final p95 ms | Original MB | Final MB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| No lecture | 24.03 | 23.45 | 50.67 | 49.41 | 577.2 | 584.1 |
| Active, inspector closed | 13.28 | 12.56 | 94.74 | 82.06 | 602.0 | 613.0 |
| Paused, inspector closed | 18.50 | 19.16 | 67.21 | 59.74 | 600.8 | 611.8 |
| Open summary | No frame* | 11.50 | — | 107.20 | 2,027.9 | 617.6 |
| Active summary, steady | 10.87 | 11.85 | 113.97 | 96.41 | 2,029.8 | 618.9 |
| Paused summary | 16.38 | 16.06 | 66.35 | 74.61 | 2,030.7 | 617.9 |
| Open raw JSON | No frame* | 12.24 | — | 102.82 | 2,187.4 | 618.1 |
| Active raw JSON, steady | 0.71 | 12.14 | 2,214.79 | 92.86 | 2,230.2 | 619.5 |
| Paused raw JSON | 6.92 | 15.62 | 84.37 | 74.87 | 2,269.4 | 620.3 |
| Export | No frame* | 11.56 | — | 98.24 | 2,352.4 | 619.4 |
| Closed after export | 7.13 | 14.19 | 128.67 | 79.29 | 2,353.9 | 618.2 |
| After eight class cleanup cycles | 24.42 | 18.06 | 49.29 | 99.16 | 2,163.7 | 655.4 |

\* The synchronous entry callback exceeded the entire four-second measurement
window, so no frame was sampled. Its measured blocking latency is reported
below. No FPS has been invented for an empty sample set. The separate steady
raw window confirms that the original also stalled after opening, with three
frames over 4.196 seconds. Paused raw's low FPS includes one 2,342.7 ms frame;
its p95 alone would conceal that hitch.

| Synchronous UI operation | Original | Final |
| --- | ---: | ---: |
| Open inspector and select Curriculum summary | 4,385.547 ms | 176.161 ms |
| Switch to History and enable Raw JSON | 4,635.319 ms | 22.312 ms |
| Capture/export button callback | 4,851.822 ms | 124.926 ms |
| Close inspector | 7.920 ms | 6.163 ms |

Both exports completed successfully and reported their saved paths. The updated
export callback still prepares a detached snapshot on the main thread; file
serialization and writing then run on a worker. The updated opening/export
operations therefore retain bounded noticeable costs, rather than becoming
zero-cost operations. In this run the largest updated export frame was 219.1 ms.

The ordinary active classroom measured 12.56 FPS in the final run on llvmpipe. It has almost
the same draw-call count and similar reported render time in both versions. This run
supports the inspector/context improvements; it does not establish that all
application rendering or classroom startup hitches have been resolved.

## Engine counters

These are per-window means of Godot's sampled monitoring counters. Some timing
monitors retain a previous engine measurement across a phase boundary, so the
wall-clock frame samples and explicit operation timings above are the primary
latency evidence. Full min/max/mean counters and raw frame samples are preserved
in `baseline.json` and `updated.json`.

| Mode / version | Process ms | Physics ms | Render CPU ms | Reported render GPU ms | Draw calls | Objects | Nodes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| No lecture, original | 54.49 | 5.12 | 28.29 | 29.65 | 261.0 | 75,648 | 29,847 |
| No lecture, final | 60.09 | 11.91 | 30.26 | 31.86 | 261.0 | 75,462 | 29,783 |
| Active closed, original | 341.41 | 4.04 | 45.21 | 46.45 | 505.4 | 77,794 | 30,602 |
| Active closed, final | 306.42 | 4.60 | 49.02 | 49.95 | 505.3 | 77,610 | 30,539 |
| Active summary, steady, original | 419.09 | 4.02 | 56.45 | 54.66 | 575.5 | 243,852 | 30,863 |
| Active summary, steady, final | 101.20 | 4.34 | 53.10 | 54.26 | 627.0 | 78,169 | 30,637 |
| Active raw, steady, original | 4359.10 | 0.94 | 49.34 | 48.97 | 574.7 | 257,158 | 30,863 |
| Active raw, steady, final | 91.59 | 4.50 | 51.82 | 51.86 | 580.1 | 77,878 | 30,630 |
| Paused raw, original | 1319.67 | 1.19 | 53.06 | 54.37 | 574.0 | 260,548 | 30,863 |
| Paused raw, final | 87.09 | 1.69 | 51.84 | 53.55 | 580.0 | 77,878 | 30,630 |

## Context and cleanup observations

The first active window's largest constructed character context was **27,182
characters originally and 12,585 characters updated**, with the same teaching
facts, question, and semantic board content. Later updated contexts reached
12,588 characters. This measurement uses the actual character-interaction builder;
the separate semantic-budget regression verifies the final serialized HTTP
envelope, escaping, required-content preservation, and pre-dispatch rejection.

The final inspector released its temporary views on close: the window-end
object count fell from 77,878 in raw mode to 77,862 after close. The original
retained 266,982 objects and about 2.354 GB while hidden. The final value was
about 618 MB. The original still had about 2.164 GB after repeated class cleanup;
the final value was about 655 MB.

All eight final cleanup cycles retained **29,870 scene nodes and zero orphan
nodes**. Log retention reached its configured six sessions by cycle five.
Final static memory at cycles six through eight was **656.01, 656.65, and
657.00 MB**. The larger text buffers did not accumulate again, but object counts
still rose by 89 per cycle in this short tail (77,004 → 77,093 → 77,182). This
small class-lifecycle retention is not established as an unbounded leak; its
allocation source and long-duration bound remain unverified. Node/resource counts
were stable, and a similar small rise occurs in the original class lifecycle.
The growth did not survive Main teardown. Source inspection confirms explicit
bounds of six debug sessions, 600 events / 4 MB per session, 480 performance frames
per mode and 120 recorded spikes, plus cleanup of inspector views, departed models
and active class dictionaries. These bounds do not identify which engine object
classes account for the remaining rise; allocation-class traces were not captured.

After freeing Main, **both versions returned to three nodes with zero orphan
nodes**. Original/final remaining engine object counts were 2,786 / 2,800;
resource counts were 721 / 726. Resource caches and retained diagnostic sessions
remain, so static memory is not expected to return to zero.

## Reproduction and artifacts

Use two imported worktrees and build each C# project with the same .NET/Godot
version. Keep other render/build/test jobs idle during measurement. For a native
run this environment used an Xorg dummy display configured in
`/etc/X11/xorg.conf`; the launcher starts and cleans up that display itself.

```bash
python3 tests/campus/academics/run_classroom_runtime_benchmark.py \
  --godot /path/to/Godot_v4.5.1-stable_mono_linux.x86_64 \
  --dotnet-root /path/to/dotnet \
  --baseline /tmp/labvolt-runtime-baseline \
  --updated /tmp/labvolt-runtime-updated \
  --output /tmp/labvolt-main-comparison \
  --seconds 4 --cycles 8 --display 94
```

For this final-source follow-up, the same command used the final updated worktree
and `--reuse-baseline /tmp/labvolt-main-comparison-final`. That option verifies
fixture/workload identity and consistency between the saved successful baseline's
raw report and summary. It runs only the updated side, preserves the baseline
artifacts, and records baseline reuse explicitly in `comparison.json`.

The launcher copies the identical GDScript fixture into both worktrees, isolates
their user data, and rejects script errors or missing PASS markers. `--headless`
is available for functional sanity checks; headless results are not substitutes
for this native render comparison.

- `comparison.json`: compact paired timing/counter summary.
- `baseline.json`, `updated.json`: every frame interval, counters, operation
  latency, completed workload counts, subsystem instrumentation, and cleanup
  observations.
- `baseline-engine.log`, `updated-engine.log`: complete logs. Both report the
  known unavailable Windows CEF extension and compatibility-renderer warnings;
  neither has a GDScript parse/runtime error.
- `baseline-classroom.png`, `updated-classroom.png`: the native rendered views.
- `source-snapshot.json`: source identity for the exact final runtime snapshot.
- `initial-pair-comparison.json`, `initial-source-snapshot.json`: the earlier paired
  observation, retained separately from the final-source follow-up.
- `semantic-context-budget.log`, `context-regressions.json`: final semantic budget
  verification and retained markers from six HTTP and six conversation regressions.
- `inspector-before.log`, `inspector-after.log`, `inspector-allocation.log`: isolated
  before/after allocation evidence and the final lazy-tree regression.

An earlier diagnostic run is not used for the final table: it exposed repeated
identical board replacement commands, which the updated validator correctly
rejects as no-ops. The fixture was corrected to alternate actual board text,
and both final complete runs passed.
