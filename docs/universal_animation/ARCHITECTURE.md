# Universal animation architecture

The engine is independent of the existing classroom animation system. Its scripts are in `scripts/universal_animation/`; the standalone studio scene is `res://scenes/universal_animation/Studio.tscn`. No lecture, curriculum, narration or game-launch route is replaced. The project compile list includes the new C# sources.

## Layers

- **Language and schema:** AnimationProgram and AnimationSchema expand bounded constructors/repetitions, validate typed object and property references, parse command arguments, and provide machine-readable command/type/property documentation. AnimationExpression implements an allowlisted scalar expression AST, not native script evaluation.
- **State:** AnimationRuntime reconstructs deterministic scene state at an absolute time. Numeric tracks, dependency-ordered bindings, lifetimes, hierarchy transforms, named cues, and a supplied external clock are separate from rendering. Dependency cycles and invalid targets are diagnosed. SimulationTrajectory precomputes a bounded fourth-order Runge-Kutta trajectory for user-defined coupled scalar equations.
- **Geometry:** ProceduralGeometry creates paths and triangle meshes; dynamic vertex deformation preserves topology. EquationLayout computes structural notation positions using font measurements. Graph mapping, marker coordinates, path sampling, and network route measurements share numerical kernels.
- **Presentation:** UniversalAnimationCanvas draws layered 2D geometry, graphs, notation, and labels. UniversalAnimationWorld owns native Godot meshes, cameras and lights in an isolated World3D. UniversalAnimationView composites the two, preserves aspect ratio and supports additional camera viewports sharing the same 3D world. Projected anchors convert actual 3D origins to overlay coordinates.
- **Studio:** UniversalAnimationStudio provides the editable program, inspector, diagnostics, play/pause/seek, preview modes and file/capture actions. Those actions are developer-controlled, not commands exposed to untrusted programs.
- **Verification:** CoreTests runs real numerical contracts without Godot. UniversalAnimationProbe executes the actual Godot renderer, captures intermediate images and verifies marker pixel placement and complex scene rebuilds. Test fixtures are ordinary public-language programs, not renderer-side topic dispatch.

## Design boundaries

Compilation, scalar expressions, simulation steps, geometry and rendering samples have explicit limits. The engine avoids native script execution and unrestricted asset access. This is bounded execution, not a claim of formally verified security or complete real-time guarantees. The current simulation kernel is not a rigid-body/contact physics engine. Current scene lifetimes are timeline-driven; arbitrary event-triggered scene-graph mutations are not implemented.

Existing animation code retains its existing API. The future lecture adapter should supply source, external clock and cue mappings only after the remaining engine requirements and integration tests have been completed. It must not introduce a dependency on a topic-specific fixture catalog.

See [README](README.md) for commands, examples and launch instructions, and [VERIFICATION](VERIFICATION.md) for evidence and outstanding requirements.
