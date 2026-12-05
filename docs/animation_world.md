# Animation World

Animation World is a standalone debug workbench available from the main menu.
It runs one explanation through the production presentation composer, compiler,
semantic reviewer, slide renderer, and speech pipeline without entering a class.

## Use it

1. Open **Animation World (Debug)** on the main menu.
2. Use the same **OpenAI Setup** controls as Singleplayer/Host Game. Connect a
   key, select your text model, and select/enable speech output. **Accept** opens
   the workspace; **Enter Animation World** uses an existing configuration.
3. Choose an input mode:
   - **Animate my exact narration** preserves the supplied explanation, splitting
     it into synchronized narration beats. Whitespace and the existing spoken
     mathematical notation normalization may change.
   - **Explain and animate a topic** first writes a short explanation for your
     request, then sends that explanation through the same animation pipeline.
     Subjects are independent of the course catalog and may include fictional
     scenes, processes, everyday objects, or abstract relationships.
4. Enter your text and select **Submit**. The **AC example** button fills in the
   AC polarity/current explanation; **Any-topic example** supplies a request
   about tides.
5. Watch the animation and its matching subtitles. **Voice speed** defaults to
   **0.85×**. The voice model receives the rate as a synthesis parameter or,
   for Live/Realtime/audio-chat models, as a speaking-performance instruction.
   Playback pitch stays unchanged.
6. **Pause** freezes audio and animation together. **Stop** cancels this run.
   **Replay** uses the prepared presentation and already generated voice where
   available; changing speed generates matching speech again. A new **Submit**
   always creates a new presentation session.

Input is bounded to 4,000 characters. Exact-narration input needs at least 20
characters; use topic mode for a short subject. The production context budget
still applies, so unusually escape-heavy input can be rejected before a request
is sent. Generation has a four-minute total deadline, including provider queues.
The scene reports a rejected or failed composition explicitly. It does not
replace it with a stored course slide. These are procedural educational visuals
using the game's supported geometry and animation tools.

When speech is disabled or unavailable, the screen identifies the affected
part as captions-only and records the cause. Caption visibility supplies that
part's animation clock. During actual speech, the audio mixer position supplies
the clock; synthesis/queue latency never advances the animation.

## Debug report

Open **Debug report** during or after a run. The report includes:

- Submitted text, input mode, build/engine revision, and model/speed selections.
- Actual bounded generation prompts and replies, validation/review failures,
  request IDs, usage measurements where supplied, and timings.
- Compiled presentation data, narration beats, speech outcomes, caption
  fallback, pause/cancel events, playback clock, and cache use.

The report view is a snapshot. It updates when you open the tab or explicitly
select **Refresh**, so selection and scrolling remain stable. **Copy report**
copies selected text, or the displayed snapshot if nothing is selected.
**Export report** captures the current state as JSON and TXT, including up to
three earlier runs from this visit. **Open folder** opens
`user://animation_world_debug`. Credentials, request headers, callbacks, and raw
audio are excluded/redacted by the existing classroom debug sanitizer.

Stopping generation revokes playback immediately. When its HTTP cancellation
finishes, the returned diagnostics are retained in the matching run's report;
they cannot replace a newer animation. Opening API setup stops active work while
preserving the input and report. Leaving the screen cancels only its own work.

## Implementation

| Component | Responsibility |
| --- | --- |
| `scenes/AnimationWorld.tscn` | UI scene mounted by the main menu |
| `scripts/campus/ui/animation_world.gd` | Setup, input, preview, controls, stable report, export |
| `scripts/campus/academics/animation_world_generation.gd` | Fresh arbitrary-script/topic adapter and request evidence |
| `scripts/campus/academics/animation_world_generation_job.gd` | Request lifetime and cancellation independent of the UI lifetime |
| `scripts/campus/academics/animation_world_playback.gd` | Nonspatial narration, audio clock, cancellation, bounded replay cache |
| `segment_minisegment_plan.gd` | Scoped exact-script constraints; normal course planning keeps its existing behavior |

Generation and model discovery run on short-lived host-owned request nodes. Their
weak view guards cancel requests when a panel closes, then allow awaited
transport functions to finish before freeing those nodes. This prevents orphaned
coroutine states when repeatedly opening and closing the debug screen.

## Verification commands

Build/import with the repository's Godot 4.5.1 Mono and .NET 8 toolchain first.
Use fresh output directories so no user saves or real credentials are reused.

```sh
python3 tests/animation_world/run_tests.py \
  --godot /path/to/Godot_mono \
  --dotnet-root /path/to/dotnet \
  --output /tmp/labvolt-animation-world

python3 tests/menu_startup/run_menu_routes.py \
  --godot /path/to/Godot_mono \
  --dotnet-root /path/to/dotnet \
  --wrangler /path/to/node_modules/wrangler/bin/wrangler.js \
  --output /tmp/labvolt-animation-world-menu
```

The Animation World suite exercises real HTTP transport against authored model
responses and synthetic PCM audio. It verifies integration and failure handling,
not live AI composition quality or natural voice quality. The menu smoke uses
the real repository relay and covers both Play routes plus entry/return from the
debug scene. Native UI captures can be generated with the Animation World
runner's `--only ui --native` options (and `--xorg-display` on a configured Linux
software display). Linux lacks the repository's Windows-only CEF extension;
its specific startup errors are reported separately from unexpected failures.
