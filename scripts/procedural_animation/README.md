# Procedural animation

Mount the renderer in a Control or in a SubViewport for a 3D display. Its 960 × 520 logical canvas fits the destination while preserving its aspect ratio.

For compact AI authoring, V2 [procedural construction](../../docs/procedural-construction.md)
adds inline custom recipes, parametric repetition, generated profiles and short
motion actions. It compiles into the same ordinary objects described below;
there is no dependency on a predefined library of subjects. See
[OpenAI setup](../../docs/openai-animation-setup.md) for the production connection.

## Author a scene

A version 1 scene contains a title, a duration in seconds, and objects with stable IDs. Artwork occupies logical coordinates `x=0..960, y=76..503`; the remaining space belongs to the standalone frame. Set loop for repeating motion. The optional parameters dictionary maps names to `[initial, minimum, maximum]`.

An object has an ID, a type, an origin (x and y), and relevant numeric properties such as radius, rotation, width, or alpha. A group can pass its transform and opacity to children. The layer controls draw order. Color and fill use RGB or RGBA hex notation.

Bindings let numeric properties refer to parameters, time in seconds (`t`), constants `pi` and `tau`, measurements, and approved math functions. A graph function uses `u` as the horizontal coordinate. Tracks use ordered `[time, value]` keyframes with linear or smooth interpolation. Each property accepts one binding or track. Objects can use progress to reveal text or trace curves. Labels can display parameters or measurements with `{name}`.

The [animation fixture](../../tests/procedural_animation/test_animation.gd) combines a rotating arrow, a moving marker, a plot, and an equation using the same general-purpose renderer.

## Bounded scene contract

`Document.prompt_schema()` provides the compact generation contract. `Document.supported_capabilities()` is the machine-readable capability vocabulary; callers should query it instead of maintaining another list. `Document.compile(raw)` performs structural validation and compilation. `Document.quality_report(raw)` adds deterministic visual checks and returns `{ok, issues:[{category, field, message}], capabilities}`.

| Resource | Bound |
| --- | --- |
| UTF-8 scene JSON | 12,000 bytes |
| Scene duration | 1–180 seconds |
| Objects / parameters / measurements / cues | 36 / 12 / 12 / 12 |
| Object or parameter ID | `[a-z][a-z0-9_]{0,23}` |
| Polyline vertices / particles per source | 64 / 48 |
| Animation channels per object / numeric keyframes per channel | 12 / 24 |
| Morph keyframes / table cells | 12 / 6 rows × 5 columns |
| Expression length / tokens / weighted operations / parenthesis depth | 1,024 characters / 256 / 128 / 16 |
| V2 shared derived calculations / explicit critical times | 32 / 32 |
| Live graph series / samples per series | 4 / 128 |
| Recorded motion changes per source, including initial state | 128 |

The compiler also enforces an aggregate rendering complexity budget. Expressions expose only numbers and allowlisted math functions, without objects, resources, or script execution. `Formula.diagnose` distinguishes syntax, unknown variables, unsupported functions and complexity limits. Evaluation distinguishes zero division, nonfinite results and values beyond ±1,000,000. Playback records `numeric_errors`; a renderer may draw a safe fallback, but the numerical review rejects that fallback as scientific evidence. Derived quantities retain invalid values instead of silently becoming zero. Use `pow(a,b)` for powers.

Geometry includes paths, polygons, rectangles, circles, ellipses, points, arcs, lines, arrows, grids, text, equations, value readouts, tables, graphs, coils and component symbols. A `group` supplies nested transforms/opacity and optional local `clip:[x,y,width,height]`. `anchor:{to,side,offset}` attaches an object to another object's bounds. `follow:{path,progress,rotate}` samples an authored polyline by normalized arc length. Follow, anchor and parent references must be acyclic. A camera can use the same positioning rules. Explicit visibility intervals are `[start,end)`; omitting `end` keeps the last frame visible.

## Version 2 composite geometry

Version 1 retains its original coordinate and layer-order contract. Version 2 permits 96 objects and 32 KB of JSON subject to a weighted complexity limit. `origin: "center"` positions the local geometry bounds center at `x,y`, while `pivot:[local_x,local_y]` positions a specified local point there. The two options are exclusive. A group can place its own pivot at a mechanical joint and its children automatically inherit the same transform. Named `sockets` are local geometry points; `anchor:{to:"beam",socket:"left",offset:[0,0],rotate:true}` places the attached object's pivot there, with an optional target-local offset and inherited rotation. Existing bounds-side anchors retain their world-space offsets. Omit x,y to attach exactly. `curve` on a path/polygon takes a start and up to eight cubic control/control/end triples; it is compiled once into continuous geometry for rendering and path following. `round_rect` takes a corner `radius`. Layers in v2 sort by effective numeric layer and then authored order. An object's effective layer is its local layer plus every ancestor group's layer; text/equation/value default to local layer 8, other objects to 0. An explicit child layer replaces its local default, so it can offset the group in either direction. For example, dots inside a group at layer 4 stay above an opaque wire at layer 2 even when the dots omit their own layer. The normal focus effect modifies object ink, not rectangular debug outlines. Set `Canvas.show_diagnostic_bounds` explicitly for developer-only inspection.

`Document.curve_examples()` is the tested source of ordinary polyline, quadratic, cubic and spline examples. Quadratic curves use `curve` containing a start followed by control/end pairs; splines use `curve` containing interpolation points. `normalize_authoring_scene` converts `points` or `curve_points` only when an explicit curve mode makes the interpretation unambiguous, records each change, and rejects conflicting geometry. Error records identify the scene, object, field, accepted representation and bounded repair scope.

### Shared models and trajectory agreement

V2 `derived` defines shared named calculations with optional units, meaning and physical bounds. For example, `derived:{omega:{expression:"tau*f",unit:"rad/s"},xl:{expression:"omega*l",unit:"ohm"}}` shares one model across indicators, graphs and 3D nodes. Definitions are ordered by dependencies automatically; undefined names, reserved names and cycles fail before rendering. Derived scene calculations cannot depend on graph coordinate `u`. Physical bounds verify values; they never change the model by clamping it.

A path can use `trajectory:{x:"radius*(u-sin(u))",y:"-radius*(1-cos(u))",from:0,to:6.283185307,samples:96}` instead of copied points. The bounded route is rebuilt only after parameter changes. A marker follows that same geometry with `follow:{path:"trail",progress:"t/4",mode:"parameter"}` while the path uses `progress_mode:"parameter"` and the same progress expression. The default `distance` mode continues to mean normalized arc length. The renderer converts parameter progress to the same sampled endpoint, preventing a marker from separating from its own trail. This is a sampled representation, not symbolic integration.

### Separate simulation and presentation clocks

Legacy `t` is the authored scene clock used for reveals and keyframes. V2 `sim_t` is mapped by `simulation:{clock:"scene"|"presentation",rate:1,offset:0,period:0}`. A zero period is unwrapped; a positive period loops only simulation time. `Playback.seek(scene_time,presentation_time)` accepts neutral audio-timeline seconds, before playback-speed scaling. A consumer can hold a diagram reveal while continuous motion progresses; the snapshot retains both clocks for deterministic pause, seek and replay. Deliberate time scaling should be explained through the optional simulation `label` and `unit`.

`transitions` explicitly records reset/replay, freeze/inspect, viewpoint, zoom, comparison, crossfade and return events. A transition does not invent a physical interpolation: authors still specify the visible state change. Finite-difference velocity/acceleration measurements are undefined across reset/return instants. `critical_times` adds event-aware sampling points for contacts, peaks or zero crossings. Caption/audio duration remains a separate consumer responsibility.

### Numerical and motion evidence

`Document.numerical_report` samples actual property evaluation at uniform times, visibility/keyframe boundaries, critical times and transition boundaries, plus individual parameter extremes. Failures defer dependent educational checks. It does not establish correctness over all continuous times or every combination of parameters.

V2 numerical relations support actual world positions, named sockets, world rotations, vector components/magnitudes, revealed path endpoints, graph cursors, readouts and spatial node channels. Absolute and relative tolerances are supported. Scene-second derivatives use bounded finite differences and exclude explicit resets. `Playback.diagnostic_sample()` serializes evaluated positions, transforms, visibility, bounds, attachments, graph cursors, path endpoints, numerical values, local spatial node state and all clocks. Motion speed should be computed from successive samples using their recorded presentation timestamps, rather than confusing authored scene seconds with displayed seconds.

## Native spatial regions

Version 2 spatial objects render isolated Godot 3D worlds into the shared canvas. Native solids, lathe, extrusion, custom mesh, parametric surfaces, swept tubes, particles, glass and emissive materials, built-in clipping planes, labels, cameras, hierarchy, local pivots and parent sockets use the same time and parameter expressions as 2D artwork. The mesh is constructed once; frames sample transforms and bounded particles. Clipping planes discard surfaces rather than generating solid cross-section caps. See `Document.prompt_schema()` for the bounded syntax.

## Measurements from moving carriers

Directed particles supply `points`, `motion:"flow"` or `"oscillate"`, and a bounded `rate` in cycles per second. `phase` is a normalized path-position offset; oscillation `amplitude` is a fraction of path length. Flow traverses the entire polyline at constant arc-length speed. An open source replenishes carriers with distinct generation numbers. Open-path oscillation hides carriers beyond a terminal instead of wrapping them to the other end. `motion:"thermal"` provides a deterministic bounded illustration and cannot serve as a crossing source.

This small scene measures eight illustrative packets crossing a detector in four seconds. At 0.5 C per packet the result is 4 C, and the derived average current is 1 A:

```json
{
  "version": 1, "title": "Measure transferred charge", "duration": 4,
  "parameters": {"rate": [0.25, 0, 2]},
  "objects": [
    {"id":"wire","type":"path","x":140,"y":220,"points":[[0,0],[600,0]],"color":"82c8dc"},
    {"id":"carriers","type":"particles","x":140,"y":220,"points":[[0,0],[600,0]],"count":8,"motion":"flow","carrier":"packet","bindings":{"rate":"rate"}},
    {"id":"detector","type":"line","x":440,"y":170,"width":0,"height":100,"color":"ffc671"},
    {"id":"charge","type":"value","x":140,"y":350,"width":300,"text":"Illustrative packets","unit":"C","bindings":{"value":"q"}},
    {"id":"result","type":"value","x":540,"y":350,"width":300,"text":"Average current","unit":"A","bindings":{"value":"current"}}
  ],
  "measurements": [
    {"id":"q","type":"crossings","source":"carriers","at":0.5,"start":0,"end":4,"direction":"net","weight":0.5,"unit":"C"},
    {"id":"seconds","type":"elapsed","start":0,"end":4,"unit":"s"},
    {"id":"current","type":"derived","expression":"q/maxf(seconds,0.001)","unit":"A"}
  ]
}
```

Crossing measurements count actual detector events over `(start,end]`, excluding a carrier initially resting on the detector. `direction` selects `net`, `forward`, `backward` or `total`; optional signed `weight` converts events to a quantity. Sinusoidal counting includes reversals and excludes tangencies. Counts use analytic events, so a long seek and many small advances agree. `elapsed` uses the same simulation clock. `derived` may refer to parameters and earlier measurements. `distance` and `angle` use the transformed origins of `source` and `target`; distance is in logical pixels unless calibrated by a derived expression.

Change measured rates with parameter commands. Time-dependent motion-rate expressions, measured feedback into rate, and rate keyframes are rejected because they require a different integration model. Rate changes preserve carrier position and prior counts. A measurement's population/path cannot be rewritten after playback begins. Checkpoints retain the piecewise motion history, and authoritative history replacement invalidates cached crossing totals.

## Play, edit, and reuse

Load a dictionary with `Playback.load_scene` or validate JSON with `Document.parse`. Call `advance(delta)` from the consumer clock or seek to a specific time. The command API supports create, play, pause, seek, step, restart, speed, highlight, parameter, add, remove, update, duplicate, clear, and restore. An invalid edit preserves the live scene. Use `snapshot()` and `restore_checkpoint()` to transfer playback state. `snapshot(false)` shares the immutable scene dictionary for frequent in-process projections while copying mutable state. Its motion history must accompany compact network updates. The storage module saves explicitly named standalone checkpoints under the game's user-data directory.

Mount canvas.gd in the display container and call show_checkpoint(revision_key, snapshot). A new key reloads the specification. Later checkpoints with the same key can correct drift. The surface emits frame_changed so a 3D display can redraw when needed. The consumer owns proximity, input, and display policy.

## Classroom adapter

The room class host validates and reviews generated plans. The AI supplies typed data and commands. A playback belongs to its class. The host sends the scene when its revision changes or a player enters the room; later updates carry playback and measurement history. Each client calculates movement locally. Fresh prepared presentations use actual speech playback/caption progress as their authoritative clock. Question pauses preserve the clock, beat, parameters and history. Prepared documents belong to the current session and do not use the standalone named-scene cache.

For a prepared presentation containing one animation, `presentation_layout.gd` maps the same artwork region into the larger board area. Both rendering and teacher-reference bounds use that transform. The outer slide supplies the title, so the scene does not repeat its frame header.

## Scientific and verification limits

Component and winding tools draw supplied circuit/field relationships; they do not solve arbitrary circuits, magnetic materials, transformer loading or logic propagation. Formulas, topology, polarity, units, initial conditions and ideal assumptions need source-grounded review. For individual electrons, a direct charge counter requires the elementary-charge magnitude; larger packets must be labelled illustrative. Derived expressions do not perform dimensional analysis.

Particle paths and follower routes use their compiled authored geometry. Parent transforms may animate; following a simultaneously morphed route is not supported. A group clipping mask constrains drawing, not the underlying physical model. Geometric and event determinism do not establish scientific correctness of the supplied model.

Quality checks reject text-only scenes, unreadable small text, excessive labels, several static overlap/contrast/bounds problems, and unusable graph domains. Sampled finite graph checks do not prove correctness across every continuous parameter or camera position. Native frame sequences and seated-view inspection remain necessary. Fixture coverage is evidence for the tested composition, not evidence that every future AI response will pass.

Focused regressions are `test_measured_motion.gd` (analytic events, reversal, controls, checkpoints, hierarchy and renderer bounds) and `test_measurement_transport.gd` (production projections over ENet, question restoration and late join). The numerical kernels are bounded analytic calculations; the long-seek test reports their runtime without an environment-specific performance assertion. Any future expensive integration or solver belongs in C# under the repository performance policy.

### Native rendered review and replay

Fresh AI compositions may be reviewed using a bounded six-frame contact sheet captured from the production renderer, including native 3D regions. The semantic reviewer receives the original composition, narration, frame map and image together when the selected image-capable provider and graphical renderer are available. Review diagnostics explicitly distinguish image review, text-only fallback, and image-request failure. Untimed narration previews are estimates; they are not measured audio. The workbench replays its prepared audio manifest, supports source-clock seeking, and offers beat navigation and five-second playback skips.

Frame stepping in Animation World reconstructs the prepared source timeline at one 60 Hz playback frame per step, pauses audio, and makes no new provider request. Spatial node repairs can now edit only affected tracks, materials, attachments or transforms; untouched node fields are retained. JSON round trips support both integer-valued scene versions, not arbitrary fractional or string versions.

## Extended art and visual regression checks

V2 formula graphs may specify a `marker` (optional radius, color and guide) and numeric or animated `cursor`. The marker samples the actual formula. Quadratic and interpolated spline paths share compiled geometry with path followers and linked particles. A directed particle object can specify `route` pointing to a path instead of duplicating geometry; it inherits position, orientation, visibility and the path's revealed fraction. Crossing measurements require fixed route geometry. The `paint` descriptor offers bounded gradients, stripes, dots and weave. Native spatial material presets include metal, water, tissue and sediment; custom mesh nodes may specify equal-topology `morph_vertices` with a `deform` channel.

The test-only visual regression fixture file contains twelve independently authored capability examples: ten reported subject families and two additional topics. CI compiles, seeks and renders each at three representative times, checks selected numerical relationships and detects actual artwork movement, and publishes full PNGs and contact sheets. This is deterministic renderer evidence, not evidence of live model artistic or scientific accuracy. Production never reads these fixtures or uses them as fallback slides.
