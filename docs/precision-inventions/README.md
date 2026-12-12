# Precision inventions and electromechanical simulation

Development branch: `dev/invention-workshop-17-overhaul`. Earlier verification evidence below is historical, not a claim about the current branch head.

This guide describes the precision invention editor, its engineering model, and the regression evidence shipped with it. The legacy invention runtime remains available for previously saved grid-based inventions. New precision designs use physical terminals, mechanical joints and actual circuit results.

## Try it in the game

1. Enter **Singleplayer** or **Host Game → Play**, then open the invention workshop's invention library.
2. Click **New invention** to enter the precision editor directly, with Build, Wire, Fluid and Simulate workspaces. There is no separate precision-creation button. **Engineering examples** and **Motor example** also open precision drafts without spending inventory or changing a saved revision. Existing grid blueprints are labeled legacy and use **Edit legacy**; compatible ones can be copied into precision without modifying the original.
3. Start with **Wired DC motor**. Select **Simulate**, run the simulation, and click its physical toggle switch. Select the motor to inspect winding current, voltage, RPM, torque and back EMF. Pause and reset restore a controlled starting point.
4. Open **2:1 gear reduction** or **Multistage gearbox**. The smaller gears drive the larger gears through physical shaft connections. Their solved angular speeds show the expected reduction and direction.
5. In **Build**, select a component and adjust its dimensions or functional parameters in the inspector. Geometry updates immediately. The magnet button controls optional positional snapping; surface placement remains available independently of its grid spacing.
6. In **Wire**, click two real terminals to make a cable. Click empty space while routing to add intermediate points. Double-click a completed cable to add a bend; drag its square handles to reroute it. Cable colors and thickness are cosmetic. Crossing cables do not create an electrical junction.
7. Try **PWM servo arm**, **PCB-controlled motor**, **Solenoid and return spring**, and **Player-assembled DC motor**. Operate their physical controls and inspect the actual resulting measurements. **Precision construction** demonstrates small details, arbitrary orientations, materials, grouping and joined blocks. **Wired rolling chassis** is a ninth example: close its switch to drive a connected free-moving chassis on player-built rubber rotors.
8. Save the draft, fabricate a copy through the existing inventory flow, and place it in the campus. The host runs its electrical and mechanical simulation. The owner can operate its inputs and retrieve it; nearby players receive its visible geometry and current observations.

The editor's secondary input panel also operates nested PCB switches, buttons, keypads, sliders, encoders, touch devices and programmable controllers. Manual rotary controls apply a bounded physical torque to supported shafts and mechanisms. Held inputs release when their control panel is removed.

## Workspaces

### Build

The catalogue combines the structural material library, parametric mechanisms, the authoritative electrical catalogue, and custom ICs/PCBs. The construction catalogue no longer exposes a saved-assembly insertion menu. Motors and servos appear under Electrical. Premade legacy wheels are absent from the new palette; a player can construct a rolling assembly from shafts, rotors and structural parts.

The editor retains one viewport and camera across ordinary edits and workspace transitions. Tools include selection, multi-selection, translation, arbitrary rotation, six-face resizing, symmetric Shift resizing, copy, delete, undo and redo. The scene tree mirrors organization, rigid joins and functional assemblies. Inspector changes are validated before replacing the draft, and a cancelled transform restores the previous state.

Rigid structural joins preserve constituent identities and materials while removing coincident internal faces. The mesh construction also handles partially covered faces, rotated contacts and very small components. Separating a join recovers the original constituent blocks.

Electrical geometric scaling changes the package and terminal locations, while electrical ratings remain controlled by the existing component property system. Custom component revisions are embedded and frozen so a later library edit cannot silently change a saved invention.

### Wire

Every wire has stable part-and-pin endpoints, a color, thickness and optional routing points. Bend points are visual routing data, not solver nodes. A shared terminal intentionally joins electrical connections; proximity and cable crossings do not.

Endpoints follow transformed and simulated parts. When both endpoints belong to a body that moves together, its intermediate routing follows that body's transform. Connections across moving joints remain attached while the cable changes shape. The model does not calculate cable tension or breakage.

### Fluid and Gas

Use the **Fluid** workspace to connect OUT to IN ports. Ordinary fluid connections must share the same medium; a fuel injector feeds a gas combustion chamber or piston. Turbine outlets are explicit directed joints. Pipe and hose size, valve opening, seals and the modeled pressure differential affect flow. The inspector exposes pressure and temperature ratings, leakage, reservoir fill and thermal relaxation.

Crank disks support independent cylinder phases over a four-stroke cycle. Select a crank and piston and use the crank connection to align the slider-crank mechanism. Separate timed intake, exhaust, fuel and spark joints follow actual shaft angle. The runtime integrates cam openings over the traversed angular interval. Build a gas/pressure network around these components; combustion converts modeled finite fuel and oxygen into heat and pressure, and piston work is reflected into shaft torque. A turbine uses flow and pressure drop to produce bounded rotary torque. The pump is an externally powered pressure source, with its modeled power shown in the readings.

In Simulate, use reservoir refill, valve opening, ignition and manual shaft torque controls. Deployed fluid and fuel quantities, gas mixture, temperature and seal condition are saved per fabricated copy by the host; refilling restores its initial configured inventory. Refills currently have no separate economic cost.

### Flexible drives and attachment hooks

Mount universal attachment hooks on component surfaces. The same hooks can serve as electrical terminals and mechanical endpoints. Conductive host material electrically connects its mounted hooks. For a rope, first connect its origin and destination hooks, then add ordered `rope_guide` connections from the origin to up to six compatible coplanar pulleys. A rope pulls but does not push; spring and damper forces react on attached bodies. Configured maximum and break loads are modeled.

Use matching pulleys or sprockets for belt or chain connections. The model preserves ratios while engaged; excessive traction releases the ideal belt constraint and uses dissipative sliding forces, while chain overload breaks the connection until simulation reset. Gear resizing in Build retains compatible pitch and reflows supported shaft layouts, including bevel, face, internal, worm and rack meshes where valid. Invalid geometry is not committed.

### Simulate

Run, pause, reset, speed, camera fit and terminal-probe controls share the persistent viewport. Inputs operate the real circuit and device reducers. Measurements come from the existing electrical solver and the mechanical state, including voltage, current, power, speed, torque, angle, ratio, displacement, force and back EMF where supported. A probe rejects an undefined voltage between unrelated floating circuit islands.

Nested PCB content uses the same saved component identities as the existing circuit system. Supported LEDs and displays update from solved states; physical controls route to the correct nested component. Audio reuses the existing spatial circuit player and consumes solver waveform samples without replaying old samples across pause/resume.

The environment distinguishes the invention's internal connections from attachment to the world. Fixed fixtures hold their primary assembly in place. Free assemblies and unanchored components use the environment model described below. Reset restores the saved construction, electrical state, controller state and mechanism state; simulation never writes moving poses into the blueprint.

## Engineering implementation

### Circuit integration

`precision_electrical.gd` maps 3D terminals to the existing circuit topology. `precision_station.gd` extends the existing DC station without replacing its matrix solver, device stamps, digital/stateful models or firmware backends. Its companion sources remain live as mechanical back EMF and contact states change.

`precision_electrical_runtime.gd` owns the existing station and native firmware host. It observes every committed electrical interval, including partial progress from asynchronous native CPU execution. Polling pending work does not resubmit that time. Each committed interval supplies real averaged current/voltage to the mechanical side.

`precision_runtime.gd` orchestrates both systems. Ordinary electrical stepping is 2 kHz; current and voltage are integrated into a 500 Hz mechanical update. Native execution may commit shorter intervals when pin activity requires it. The runtime advances mechanics only for electrical time that actually committed. Excess work is bounded and reported as a slowed simulation instead of growing an unlimited catch-up queue.

DC motors use winding resistance and inductance, current-dependent torque and reciprocal back EMF. Generator and coil primitives can feed induced voltage back into the electrical circuit. A powered servo reads a valid PWM pulse stream and moves a loaded shaft; a voltage on an unwired signal pin does not invent a position command. Contacts and commutators alter real electrical connectivity.

### Mechanisms

`precision_mechanics.gd` compiles compatible shafts, bearings, fixed attachments, rotating payloads and gear engagement into constrained transmissions. The numerical transmission hot path is `PrecisionMechanicalKernel.cs`. `PrecisionEnvironmentKernel.cs` batches simple-body floor integration, friction, bounds and collision broad-phase work. Sleeping bodies and cached mechanical poses avoid repeated work. GDScript reference paths support numerical comparison and isolated non-Mono tests.

The catalogue includes spur, helical, bevel, worm, worm wheel, internal ring and rack gears. Engagement checks position, orientation, compatible module, dimensions and gear-specific constraints. Supported trains preserve direction and ratios, combine motors, reflect inertia and load, and report inconsistent or locked constraints. Worm drives honor the configured backdriving rule.

Rotating payloads move with their connected shafts; housings stay stationary. Parametric mesh generation provides shaft/bearing geometry and approximate gear teeth. Winding, permanent magnet, magnetic core, contact and commutator primitives support player-constructed motors, generators and linear actuators. Guided cores stay connected to their guide while moving along their permitted axis.

### Environment

The default environment uses a bounded, upright planar rigid-body model: translation, gravity and yaw, with supported rotor/ground traction. In the Simulation environment inspector, **Full 3D body rotation** enables spatial angular inertia, pitch, roll and angular momentum on free assemblies. The optional spatial path uses compound inertia, point impulses and bounded contact iteration instead of the native upright kernel. Wheel contact uses friction-limited reaction impulses and reflected shaft inertia; it does not move an assembly by an unrelated A/B drive flag. Gear engagement between independent bodies is re-evaluated from their current geometry. A falling gear cannot remain connected to the original meshing location.

Swept bounds stop fast rotating payloads at their first floor or wall contact, including cases where a complete revolution would finish at an apparently clear pose. Translated body sweeps prevent crossing thin obstacles. Contact normal impulses are shared once across supporting contacts, so standing and landing friction do not change when feet are reordered or a passive shaft is added. Floor and body contacts stop supported penetrations. Deployed inventions additionally query campus obstruction geometry through an explicit runtime callback and use the actual placement floor height. Interaction distance, interest management and placement bounds follow the moving invention rather than its original construction center.

This is an educational lumped engineering model. It includes supported structural failure/deformation, material interactions, guided tension links, pressure/temperature and seal behavior, not general-purpose continuum simulation. It does **not** implement a general-purpose 3D continuous collision/manifold solver, exact tooth elasticity/wear, arbitrary three-dimensional rope entanglement, full computational fluid dynamics, detailed combustion chemistry, or finite-element magnetic fields. Spatial motion remains subject to the workshop bounds, velocity caps, and existing simplified joint constraints. Transmission torque and loss reports use the solved generalized-coordinate balance and a deterministic transmission tree; redundant closed loops do not have a uniquely resolved per-tooth force distribution. Geometry, force and material limits are approximations and remain explicit. Headless interaction timings measure CPU work, not guaranteed FPS on a player’s GPU.

### Persistence and multiplayer

Precision designs retain the version-2 structural format with strictly validated optional electrical, joint, definition and environment fields. Existing structural precision files continue to load. Copy/delete/reuse operations remap identities and preserve or prune internal wires and joints as appropriate. The saved design and simulation poses are separate objects.

Legacy grid inventions, their wheel components and their A/B drive behavior retain their existing editor/runtime path. Functional legacy designs are not silently converted into a different electrical model. Fabrication still uses the existing inventory authority and manufacture checks, including custom PCB validity.

Only the host creates deployed simulators. Input requests are checked for ownership, proximity, size and the actual input reducer's schema. Held nested controls have distinct canonical identities, bounded leases and release handling. Closing a view or retrieving an invention stops its holds and workers. Late joiners receive the current structure and simulation time.

Structures transfer on placement or interest changes. Subsequent 10 Hz updates contain changed poses and observations, not whole blueprints. Unchanged per-part poses, measurements, controls and cable bends are omitted; receivers merge the nested changes into their current state. Large valid structures are deduplicated and sent in bounded, atomically reassembled chunks. Motion is partitioned by invention so several large live designs cannot exceed a single aggregate packet cap. Other players receive visible package geometry and measurements without the owner's embedded circuit netlists, firmware or private debugger memory.

## Bounded resources

| Resource | Limit |
|---|---:|
| Precision components | 512 |
| Assembly groups | 128 |
| Saved precision blueprint | 1 MiB encoded budget |
| Mechanical joints | 1,024 |
| Electrical wires | 512 |
| Intermediate bends per wire | 32 |
| Expanded electrical solver primitives | 192 without native firmware; 96 with native firmware (384 matrix unknowns maximum) |
| Simultaneously deployed live circuit/precision inventions | 8 combined |
| One reassembled precision transfer | 2 MiB |
| Transfer chunks | 64 × 32 KiB |
| Pending transfers per client | 16, with 10-second expiry |
| Spatial circuit audio voices | 8 |

Existing custom-circuit limits also apply: eight nesting levels and the canonical custom circuit/PCB budgets. Component count and expanded solver-primitive count are different limits: one complicated IC can expand to several solver elements. Invalid or oversized designs receive a validation error rather than a partial circuit.

## Verification evidence

The branch's CI workflow is `.github/workflows/circuit-invention-verification.yml`. It builds/imports Godot Mono, exercises the existing electrical/invention regression matrix and the precision fixtures, checks real native CPU execution, and runs actual Singleplayer and Host Game startup with the repository's local relay. The Linux fast job additionally verifies the reference mechanical path in an isolated non-Mono project.

| Area | Fixture |
|---|---|
| Precision transforms, validation, contacts and persistence | `precision_model_test.gd` |
| Gear geometry, transmission dynamics, C# equivalence and caller cost | `precision_mechanics_test.gd` |
| Catalogue parity, terminal topology and canonical solver reuse | `precision_electrical_test.gd` |
| Native CPU outputs, custom packages, digital devices, PWM and audio | `precision_electrical_devices_test.gd` |
| Complete example circuits, loads, back EMF, reset and async time conservation | `precision_coupling_test.gd` |
| Fluid pressure, seal leakage, per-copy persistence, timed cylinders, turbine and guided rope reactions | `precision_fluid_test.gd` |
| Gear placement CPU regression, fluid port clicks, compact inspector | `precision_ui_smoke_test.gd` |
| Free assemblies, ground contact, moving engagement and environment behavior | `precision_environment_test.gd` |
| Fast rotating payloads, first contact, full-turn sweeps and obstacle rollback | `precision_environment_ccd_test.gd` |
| Environment C#/reference equivalence, sleep/wake and full 512-part caller cost | `precision_environment_performance_test.gd` |
| Persistent editor resources and original construction operations | `precision_editor_test.gd`, `precision_ui_smoke_test.gd` |
| Workspace transitions, joining, inputs and model invariants | `precision_workspaces_test.gd` |
| Real ENet authority, late joining, privacy, large transfers and cleanup | `precision_world_test.gd` |
| Actual window mouse events and rendered screenshots | `precision_workspaces_visual_test.gd` |

All listed precision fixtures are under `tests/campus/circuit_studio/`. The existing regression run is recorded in [existing-regressions.json](existing-regressions.json): 62 suites passed on Godot 4.5.1 Mono and .NET 8.0.428. The final integrated run is recorded in [verification.json](verification.json): **12 precision suites, 660 assertions, all passing**, plus five affected existing integration suites rerun after the final changes. The final build and project import passed. Individual precision results were: model 42, mechanics 129, electrical 36, advanced electrical 57, coupling 105, environment 44, swept contact 48, environment equivalence/performance 45, multiplayer 81, workspaces 36, UI smoke 15, and editor 22. Both C# and GDScript paths are exercised where applicable.

Native evidence was captured with Godot 4.5.1 Mono using Mesa llvmpipe on Linux. The fixture dispatches actual window mouse events to select components, create a cable, add/drag/undo bends, operate a switch and nested PCB controls, apply manual torque, probe voltage, pause/reset and return to Build. Layouts were inspected at 1024×720, 1280×800 and 1600×900. This verifies the tested native renderer and input path; it does not establish a hardware-GPU performance target.

The repository's Windows-only CEF extension cannot load on this Linux runtime. Local log verification excludes exactly its three known extension-loader messages, and fails on other engine/script errors. Both actual Singleplayer and Host Game startup passed with the real local Worker/DurableObject relay, in headless and native rendered runs. See [startup-results.json](startup-results.json) and [native-results.json](native-results.json). A Host room-code/location-badge overlap discovered in the native capture was corrected; the native startup fixture now asserts nonoverlap and on-screen placement. The final incremental C# build and import produced no warnings; earlier full compilation reported the pre-existing obsolete-WebRequest warning in the Kokoro installer.

### Performance measurements

These measurements include the production caller and language-boundary costs, on this test host. They describe the fixtures rather than a hardware-independent frame-rate guarantee.

| Measured fixture | Final observed cost |
|---|---:|
| 128-motor mechanical advance | 0.110 ms per step |
| 128-motor advance, electrical feedback and periodic snapshot/poses | 0.485 ms per caller iteration |
| 512 sparse loose blocks, full runtime advance plus immutable snapshot, falling | 4.068 ms per frame |
| Same 512-block caller, settled | 3.407 ms per frame |
| Cached GDScript reference, falling / settled | 6.371 / 3.393 ms per frame |
| Stationary 512-shaft motion payload, before / after delta encoding | 272,852 / 92 bytes |
| Complete two-peer motion broadcast for that fixture | 2.323 ms |

Before caching, sleep handling and batched environment calculations, the 512-block caller measured 33.7 ms falling and 44.2 ms settled. The final observed costs are approximately eight and thirteen times lower, respectively. The native and reference numerical outputs agree in the regression tests; settled-path costs are effectively the same after sleeping work is skipped.

The stationary network payload reduction is 99.966%, excluding transport headers. A separate ENet assertion rotates all 512 shafts and verifies that every changed pose and reading arrives exactly. Dense articulated designs, numerous simultaneously active circuits and native firmware with very frequent pin transitions can cost more; the runtime bounds queued work and reports slowdown.

### Rendered evidence

![Build workspace and mechanical inspector](electromechanical-build-1280.png)

![1024-pixel wire workspace with cable bend editing](electromechanical-wire-1024.png)

![Simulate workspace with real measurements and probes](electromechanical-simulate-1280.png)

![Live custom PCB geometry, controls and solved readings](electromechanical-custom-pcb-inputs.png)

![Wired connected chassis moving on player-built rotors](electromechanical-rolling-vehicle-running.png)

## Reproduce the checks

Use the project-matched Godot **4.5.1 Mono** build, the .NET SDK, and a trusted Node executable for native firmware tests. Build the solution and import the project before running its scripts. Set `LABVOLT_TEST_NODE` to the absolute Node path and use disposable Godot user data, as described by `tests/menu_startup/HANDOFF.md`.

```sh
dotnet build CollegeSimulator.sln --configuration Debug
godot-mono --headless --path . --import
godot-mono --headless --path . --script res://tests/campus/circuit_studio/precision_coupling_test.gd
godot-mono --headless --path . --script res://tests/campus/circuit_studio/precision_environment_test.gd
godot-mono --headless --path . --script res://tests/campus/circuit_studio/precision_world_test.gd
godot-mono --path . --rendering-method gl_compatibility --audio-driver Dummy \
  --script res://tests/campus/circuit_studio/precision_workspaces_visual_test.gd
```

`godot-mono` above means the installed Mono executable, not a required binary filename. The real menu runner accepts its exact path and an installed Wrangler executable:

```sh
python tests/menu_startup/run_menu_routes.py \
  --godot /path/to/godot-mono \
  --wrangler /path/to/wrangler/bin/wrangler.js \
  --output /path/to/disposable/startup-results
```

For native startup verification, add `--native --script tests/menu_startup/render_gameplay_startup.gd --expected-pass 'MENU_STARTUP_RENDER PASS'`. The local runner supports `--xorg-display` for a configured Linux dummy display. Tests must report their pass marker and exit successfully without unexpected errors; a visible menu alone is not a pass.

### Simulation scalability development checkpoint

Additional opt-in modes in the environment inspector preserve existing designs by default:

- **Physical electrical cables:** uses installed route length plus 2% slack, a lumped elastic and damping constraint between different bodies, and an approximate effective stranded conductor area and strength. A mechanical break opens the actual solved electrical connection; reset restores the original blueprint. This is not a segmented cable collision, wrapping, or entanglement model. Cables on the same rigid body retain their original behavior. The slack arc is render-only.
- **Compressible / orifice flow:** changes nominal conductance into an effective passage area, models sonic choking and conservative gas enthalpy transport, and bounds liquid flow using pressure-dependent orifice loss. Existing thermodynamic, timing, leak, and combustion approximations remain. Existing inventions use the original flow calibration unless explicitly switched.
- **Work budgets:** interactive editor aims for 5 ms CPU per simulation advance; deployed inventions share a nominal 6 ms simulation budget with a per-invention 0.5 ms minimum. These are soft deadlines checked between committed steps, not hard frame-rate guarantees. Contact work, an expensive individual solve, snapshots, geometry/rendering and other campus systems may exceed the nominal budget. Physical elapsed time is deferred rather than lengthening the solver timestep; excess wall-clock backlog beyond 250 ms is tracked separately. Static DC netlists can reuse exact previous solutions, and circuits without an electrical network skip redundant empty electrical iterations. Finite-element solves use fair bounded scheduling; magnetic broadphase and wire render updates reuse unchanged calculations.

New regression coverage: spatial off-center impulses and floor support, cable tension and open-circuit failure, compressed-gas choking and conservation, larger DC circuits, and bounded clock accounting. Earlier verification results above refer to the prior implementation; this checkpoint requires new CI results and real hardware profiling. Do not treat historical 512-body benchmarks as a measurement of the new spatial path.
