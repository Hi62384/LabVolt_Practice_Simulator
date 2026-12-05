# Universal animation — development checkpoint 1

This is an independent engine under `scripts/universal_animation`. It does not replace the existing classroom renderer, presentation planner, curriculum, narration, or networking code.

## Design
- A bounded textual language expands local constructors and repetitions into closed, schema-checked commands. The registry is the source of object/property definitions and machine-readable documentation.
- A pure .NET numeric interpreter compiles allowlisted expressions into an AST. No engine object, reflection, resource loader or script evaluator is reachable. The compiler isolates malformed lines, reports source locations, resolves reference types, and topologically orders numeric bindings.
- The runtime reconstructs values directly from absolute time, tracks and bindings. This makes reverse seeks deterministic. Failed numeric bindings are explicitly marked invalid, not replaced with invented scientific values. A renderer must hide invalid dependent objects and report diagnostics.
- 2D hierarchy matrices, shared plot transforms and path-length sampling are numerical kernels in C#, consistent with AGENTS.md. The upcoming independent Godot renderer will use the same transforms for curves and markers, explicit ordering, and a genuine 3D viewport.
- Existing animation code retains its existing API. Its deterministic paths and graph mapping informed the implementation but there is no dependency on its lecture-sized document or quality gate.

## Status
Checkpoint 1 implements the parser, command registry, scalar math, bounded compile-time constructors/repetition, typed 2D and 3D object records, numeric bindings, keyframes, lifetime, hierarchy, graph mapping, and path sampling. Object kinds in the registry are runtime data contracts; graphical support is not claimed until the renderer is implemented and tested.

This is not the full requested engine. It has no integrated visual studio yet. Arbitrary mesh operations, structured notation, physics/fields, multi-camera composition, procedural materials, articulated constraints, automated layout, dynamic event scheduling and comprehensive demonstrations require further implementation. No native tests have been executed at this checkpoint.
