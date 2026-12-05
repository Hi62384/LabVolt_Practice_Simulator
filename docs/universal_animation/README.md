# Universal Animation Studio — development branch

**Status:** independently working, native-rendered engine foundation. The tested implementation at `984e05f36a55719391df53e940d22ba029901c16` passed 280 core assertions and rendered 85 frames from 17 demonstration programs. This is not the full requested universal-engine specification; see [verification and limitations](VERIFICATION.md). The new engine is isolated from all teacher, curriculum, lecture, narration and classroom code.

## Launch

Build the project's existing Godot 4.5.1 Mono solution, then open and run `res://scenes/universal_animation/Studio.tscn` (F6), or run the same scene from the Godot executable with `--path . res://scenes/universal_animation/Studio.tscn`. The normal Main scene and game launcher are unchanged.

The studio supplies a program editor, explicit Run and Clear, user-selected file import/export, 2D/3D/mixed view, play/pause, restart, 60 Hz frame steps, timeline seeking, playback speed, scene hierarchy, selected-object properties, variables/bindings, diagnostics, timing/FPS and a machine-readable registry. Capture frames writes nine equally spaced PNGs into a developer-selected directory; it needs a graphical display. The language itself cannot access those files.

## Language

One command per line. IDs are ASCII identifiers, globally unique. Full-line comments start with #. Properties are `name=value`; quote text containing whitespace with JSON double quotes. Arrays use JSON syntax. All angles are degrees except mathematical trig functions (radians). 2D coordinates are logical 1280×720 pixels, x right and y down; shape origins are centered. 3D coordinates are Godot world units. Numeric values, objects, expressions, geometry and expanded instructions are bounded.

```text
duration 8
var phase 0
bind phase = t*tau/4
create graph wave x=320 y=260 width=520 height=320 x_min=0 x_max=6.283185307179586 u_min=0 u_max=6.283185307179586 fn="sin(u)"
create marker tracer graph=wave color=ffd166
bind tracer.parameter = phase%tau
create value reading x=320 y=510 text="Amplitude" color=ffd166
bind reading.value = sin(phase)
create box block x=4 width=2 height=1 depth=1 color=84aaff
animate block.ry 0 360 0 8 linear
cue halfway 4
```

Use `AnimationSchema.Describe()` or `Describe("graph")` for the canonical JSON command and property registry, including defaults/ranges and approved math functions. The studio displays/copies it. Use `def name param ...`, body, `end`, then `call name arg ...` for local procedural constructors. `repeat 20 i` expands a bounded compile-time repetition. `@param@` is substitution in a constructor or repeat body, not arbitrary code. Bindings access scalar variables and numeric object properties by ID.property. Expressions support arithmetic, comparisons, short-circuit logic, powers, trig, logarithms, conditional `if`, deterministic `random(seed,index)`, and other registered math. `t` is the absolute clock; graph functions additionally receive `u`. Parametric graph x_fn and fn both use that same argument. Surface formulas accept static u and v. No general scripts, OS, network or arbitrary shaders. The compiler shares an eight-million-instruction budget for mathematical surface construction; the renderer has an aggregate 32,768 visual sample limit per draw in addition to object, vertex, index and expression limits.

Objects have parent hierarchies, numeric transforms, alpha/visibility, start/end lifetimes and color channels. Numeric tracks specify from, to, absolute start and duration, with linear, smooth, in or out easing. Tracks on separate properties run in parallel; sequential tracks on a property must not overlap. `progress` is implemented for path tracing, graph curves and label reveal; it is not yet a universal reveal operator. Material properties, primitive dimensions and transforms update in the 3D view. Static generated geometry (surface, extrude, lathe, tube, Bézier) is generated at compile time; geometry-construction arguments marked static cannot be animated. Scale and rotation can be animated instead. The current particle model follows a polyline by arc length; phase is an explicit parameter and rate is the coefficient of t, not an integral of varying velocity. For varying velocity bind phase to the integrated displacement and set rate=0. Connections attach to named anchor/object origins and update with their transforms. Cross-space parenting is rejected; screen and world coordinates are distinct. A root `projected` anchor with `target=<3D object ID>` instead follows the actual active camera projection of the 3D origin. Its 2D children use screen space and can be offset in logical pixels. It hides when the target is behind the camera; both 2D and 3D share the same aspect-preserving viewport. The 3D view selects the first valid main camera (`main=1`); mixed view composites it behind the 2D overlay.

## Numerical simulation, 2D camera and semantic placement

Use `state x 1`, `state v 0`, `derive x = v`, `derive v = -x` to specify a general coupled ODE. `simstep 0.005` sets the maximum RK4 timestep. Derivatives may reference states, immutable scalar variables and time; bindings can read the integrated states. The bounded trajectory is precomputed once (32 states, 20,000 steps and 12 million expression instructions) and interpolated when seeking. It is deterministic, but users must choose an appropriate timestep and model. It does not automatically resolve collisions or stiff equations.

`create camera2 cam x=640 y=360 zoom=1` provides a 2D pan, zoom and rotation camera; its numeric properties can be bound or animated. A root object with `screen=1` is unaffected by the 2D camera. Markers follow the graph coordinate space. `place ball right_of box 24` binds the target position to conservative, rotation-aware bounds for same-parent circles, polygons, ellipses, rectangles and graphs. Also supports `left_of`, `above`, `below` and `centered_on`. Arbitrary layout optimization and text collision detection are not yet implemented.

Mesh triangle lists use counterclockwise winding viewed from the outside. Arbitrary custom meshes, static mathematical surfaces, concave simple-profile extrusion, lathe and tube sweep are supported. No imported topic-specific assets. Mesh topology, realistic physics and scientific accuracy are not automatically inferred. The generated 3D mesh has smooth averaged normals; open lathe/tube ends are not automatically capped.

Graph annotations also support `create tangent line graph=g parameter=1 mode=tangent length=120`; `mode=normal` computes a mathematical normal using axis scales and `mode=secant` uses `parameter2`. All are clipped and transformed with the referenced graph, and use its camera coordinate space.

## Dynamic procedural geometry and fields

`curve` samples animated `x_fn` and `y_fn` expressions over `u_min..u_max`; formulas can reference `u`, time and scene variables. Use `closed=1` and `filled=1` for simple closed shapes. `cloud` evaluates positions, relative size and opacity from `x_fn`, `y_fn`, `size_fn` and `alpha_fn`; `i` is the particle index and `u` its normalized index. `field` evaluates a vector over a normalized [-1,1]×[-1,1] grid, with configurable dimensions, gain, max arrow length and resolution. Both are formula-driven visualizations, not a collision solver.

Custom meshes, surfaces, lathes, tubes and extrusions may specify `deform_x`, `deform_y`, `deform_z` formulas on the original vertex coordinates `x,y,z`; omitted axes are unchanged. Time and scalar dependencies can vary deformation. The native renderer rebuilds existing mesh surfaces and normals, with a total 8,192 dynamically deformed vertices per program. Topology remains fixed; singular or excessively large samples are diagnosed rather than silently substituted. A full mesh editor and remeshing are not provided.

## Structured mathematical notation

Create an equation object and named, independently animatable terms. The notation is a JSON tree, not a rendered image or raw LaTeX. The renderer measures the actual font, lays out terms, draws fraction bars, radical signs and brackets, and applies each term's transform/color/alpha/progress.

```text
create equation eq x=640 y=360 font=48 notation=["row","lhs","equal",["frac",["pow","base","power"],"den"]]
create term lhs parent=eq text="F"
create term equal parent=eq text="="
create term base parent=eq text="x"
create term power parent=eq text="2"
create term den parent=eq text="m"
animate base.alpha 0 1 0 2
```

Operators: `row`, `frac`, `pow`, `sub`, `root`, and `matrix` with rectangular row children. A `term` can display text or a formatted numerical value (`format=number`, `value`, `digits`, `unit`); animate each leaf separately. Layout is recalculated for variable text. Term offsets are local to their assigned layout positions, not scene anchors. No computer-algebra simplifier or LaTeX parser is implied.

## Networks, kinematics and multiple camera views

Connections accept `routing=direct|horizontal|vertical`, `directed=1`, a nonnegative numeric weight and optional flow dots (`count`, `flow`, `flow_phase`, `radius`). A `route` object with from/to anchor IDs performs weighted shortest-path traversal over currently visible connections, respecting directions; it highlights the selected path. `route_value` with target=route and metric=weight|distance|hops displays a live route measurement. The geometry routes are simple orthogonal or direct routes; there is no obstacle avoidance or automatic electrical circuit solver. Flow phase is analytical, as with path particles.

Use `ik_base(dx,dy,L1,L2,bend)` and `ik_joint(dx,dy,L1,L2,bend)` in bindings to solve a planar two-link chain. Local links extend along +X, both lengths must be positive, bend chooses an elbow side, and returned angles are in degrees. Out-of-reach targets are clamped to the reachable annulus. Arbitrary articulated hierarchies support forward kinematics; general multi-link or constrained IK is not included.

A second 3D camera can have `main=0`; create an `inset` with camera=that_camera, logical x/y, width and height. Up to four additional real viewports share the same 3D world, with independent perspective. Inset rectangles are screen-space UI regions; the 2D canvas overlays them. They do not support arbitrary rotated clipping masks.

## Headless and graphical tests

```sh
dotnet run --project tests/universal_animation/CoreTests.csproj -c Release
godot --headless --path . res://tests/universal_animation/native_probe.tscn
godot --path . res://tests/universal_animation/native_probe.tscn -- --capture=/absolute/output
godot --headless --path . res://tests/universal_animation/native_probe.tscn -- --program=/absolute/program.txt
```

The core tests run against the actual pure C# interpreter/runtime/geometry code, not a mock. The Godot probe constructs real 2D/3D nodes, samples multiple intermediate frames of multiple public-language demonstration programs, checks transforms and diagnostics, and (graphical mode) checks the yellow marker at its exact projected coordinates plus nonblank pixels. It exports five PNGs per included demonstration and a result JSON. The workflow also schedules the full game's compile/import, existing animation/lecture regressions and required Singleplayer/Host Game menu smoke. Successful pixel checks do not establish artistic quality; inspect the captures independently.

## Future integration boundary

A consumer creates an `AnimationRuntime(AnimationProgram.Compile(source))` and uses the view or renderer independently. `Seek`, `Advance`, `Synchronize(seconds,playing)`, `ExternalClock`, `SetCue` and `SeekCue` are the initial external synchronization API. Cue names can be rescheduled without reconstructing the program. A future speech adapter owns phrase-to-time mapping and supplies the actual clock; nothing here generates or plays narration. State is reconstructed deterministically from time, initial values, tracks, lifetimes and bindings.

## Known incomplete capabilities

This is a foundation, not a Blender/Manim replacement. The registry lists implemented data types and commands; some shared generic properties are not meaningful for every object kind. Extended mathematical notation and symbolic algebra, generalized automatic layout and overlap resolution, arbitrary graph operations/implicit plots, typed structured variables, custom numerical functions beyond local constructors, topology-changing dynamic geometry, robust geometry booleans, materials/effects, collision/contact physics and integrated particles with forces, obstacle-aware network routing, general joint constraints and multi-link IK, event-driven mutations, arbitrary multi-view composition, robust cancellation, large-scene performance optimization, quantitative validation of all subject demonstrations, independent blind/live AI generation testing and exhaustive visual-quality validation remain open. The existing classroom renderer remains the active game system.
