# Animation World live-generation reliability

Development regression based on the failed December 9 RLC sweep: 129.6 seconds, five provider requests, no approved scene. One composition request exhausted 10,000 reasoning tokens without producing scene content. The reply also contained a nearly flat hand-entered graph, inaccurate derived bounds, object IDs misclassified as annotation labels, and object-qualified reveal references in the slide beat list.

## Compiler-owned calculations

Use a V2 graph with `model: {quantity: "current", argument: "f", auto_y: true}` and finite increasing `x_min` / `x_max`. The named axis may be a declared derived quantity or parameter. At compile time the engine samples the shared model and supplies display-only y bounds; omit explicit y bounds when requesting this shortcut. At playback the curve and cursor evaluate the same formulas and the live named axis. Samples are bounded evidence, not an analytic guarantee over all parameter combinations.

A quantity declaration with `drive: true` builds the corresponding scalar or axis-aligned vector binding from its declared model, scale and offset. Supported drive channels: value, polarity, vector_x and vector_y. Do not provide a competing binding or track for that channel. The compiled result still passes ordinary geometry and scientific relationship validation. The author supplies real physical laws, units, reference direction, and circuit connections. Omit estimated physical min/max rather than claiming an incorrect invariant. Explicit physical constraints remain enforced and are never silently clamped or removed.

## Local correction and previews

Known geometric IDs accidentally listed as annotations are removed from that list without changing the geometry, physical model or explicit choreography. Exact known object-qualified reveal aliases resolve to the containing visual; unknown IDs and unsafe hide operations are not guessed. Incorrect numerical bounds receive narrowly scoped repair permissions. A failed composition wrapper may produce a safe, explicitly unapproved preview when the underlying geometry compiles; it never earns teaching credit. Independent semantic review is retained.

## Recovery files

Each run writes sanitized, bounded JSON events to `user://animation_world_debug/recovery` before provider requests and after responses, validation, repair and compilation events. This does not require Export Full Debug Package or a functioning workbench. On Windows, the project's usual user-data folder is `%APPDATA%\Godot\app_userdata\LabVolt Cooperative Lab\animation_world_debug\recovery`. Each completed event is flushed and renamed separately. A partial file may remain after interruption; earlier completed numbered JSON files remain available. The report records the recovery folder and any write error. The journal retains up to twelve run folders (24 MiB and 256 events per run), does not upload data, and is distinct from a full ZIP export.

## Verification

The dedicated `tests/animation_world/test_live_reliability.gd` uses independent RLC calculations, parameter and derived-axis graphs, quantity encodings, malformed inputs, repair permissions, preview provenance, reasoning defaults and recovery-file checks. Run via the Animation World CI workflow or headless Godot Mono 4.5.1. Live provider latency/cost and actual generated visuals must still be measured; this is not a claim of universal successful generation.
