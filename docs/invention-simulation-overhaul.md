# Invention simulation overhaul

## Compatibility and operation

All existing inventions retain the original inexpensive ideal/planar solver unless the new physics settings are selected. In the Invention Maker, open the simulation environment settings and enable only the modes needed for the machine. Settings are stored with the blueprint. Physical failures are transient runtime state, not destructive edits to the saved construction.

| Mode | Model |
| --- | --- |
| Spatial rigid bodies | 3-D rotation, compound inertia, multi-point floor contact, bounded swept convex contacts. |
| Physical cables | Slack, tensile reaction and electrical failure. |
| Colliding ropes and cables | Discretized mass, tension, sag, bounded self/other/obstacle contact. Pulley-guided routes remain analytic. |
| Progressive material failure | Reversal-based fatigue, support failure, and bounded impact fragmentation of eligible isolated unwired brittle blocks. |
| Advanced fluid flow | Compressible gas and orifice-limited liquid flow. Open liquid outlet/collector parts emit and recover finite water or oil volume; spill volume is accounted for. The nozzle discharges along local +Y, and a collector receives fluid through its local +Y mouth. |
| Species thermochemistry | Fuel and oxygen consumption, carbon dioxide and water vapor production, temperature-dependent effective heat capacity and enthalpy transport. |
| Coupled magnetic fields | Iterated induced magnetization, reciprocal finite-area winding inductance stamped into the electrical circuit and geometry-motion EMF. |
| Compliant gear teeth | Unilateral backlash flanks, implicit material stiffness, estimated tooth bending stress, cumulative wear and stripping. The original ideal solver remains available; worm self-locking constraints remain ideal. |

## Work and storage budgets

- 1,024 construction components, 256 groups, 2,048 joints and 1,024 wires. A 1 MiB serialized design limit and 2 MiB transfer budget still apply; complex individual designs can encounter these limits earlier.
- Up to 384 non-native electrical primitives, subject to 384 matrix unknowns. Native firmware circuits retain the stricter 96-primitive budget.
- 384 strand nodes, at most 20 segments per strand, five constraint iterations, bounded obstacle and strand pair checks.
- 64 additional fracture pieces and three split generations.
- 256 free-liquid parcels; pending volume is retained when the parcel pool is full. Two instanced render batches instead of one node per parcel.
- Bounded magnetic candidate/pair counts and three material iterations. At most 512 compliant gear contacts, with 2,048 retained contact-history entries; overflow falls back to ideal meshes.
- Editor and host simulation work target approximately 5 and 6 ms respectively. Catch-up is bounded, idle bodies sleep, geometry and topology are cached, and broadphase filtering avoids unnecessary narrow-phase work. These budgets are soft: a single indivisible solver or collision batch can exceed them. Delayed simulation time and budget warnings are exposed rather than changing rendering cadence or allowing unbounded catch-up.

## Model boundaries

This is a realtime educational simulation, not an unrestricted finite-element, multiphase CFD, combustion-kinetics or Maxwell field package. Strand contact is discretized, not a guaranteed arbitrary-knot solver. Fracture eligibility and geometry are intentionally bounded; tooth stress uses a reduced beam model rather than independently meshing every tooth, and coil coupling uses a reduced finite-area approximation. The models conserve the represented inventories and use physical reaction forces within their supported domains. Hardware frame rates require interactive profiling on the target machine; headless benchmark timings are not game FPS.

## Verification

The circuit-invention verification workflow runs focused Godot fixtures and native Windows integration, renderer and startup checks. The expanded regression fixtures exercise compliant and ideal gears, rotational sweeps, failure and geometry replication, ropes, thermal/species and liquid-volume balance, magnetic reciprocity, electrical capacity, and 1,024-part simulation/replication. Run results, not this document, determine whether a checkpoint is ready to merge.
