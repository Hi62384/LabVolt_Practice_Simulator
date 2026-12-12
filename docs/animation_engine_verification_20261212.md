# Animator engine overhaul — verification record

Development branch: `dev/animator-engine-reliability-20261212`, based on merge
`3cee0514a9e8b9f0429fde5f25aaa09f98ea7c68`.

The engine owns narration pacing, visual construction, attention cues, connected
mechanisms, measurements and state transitions. The provider supplies compact
semantic plans rather than drawing coordinates and individual animation frames.

## First checkpoint

Implemented bounded narration clauses, matching speech capacity without adding
TTS requests, conservative source normalization and mechanism lowering, connected
recovery, sorted same-time tracks, integrated variable-speed circuit flow, shared
DC/AC state, reusable richer illustrations, and narration-linked visual cues.

Targeted checks already pass for narration preservation and pacing, continuous
TTS batching, original semantic-plan regressions, authoring reliability, source
and quantity contracts, sorted tracks and deterministic seeking. Godot 4.5.1
Mono builds successfully. Full recorded-source replay, native-frame comparison,
workbench integration, and startup routes are still being completed.

The ten recorded source inputs are retained as regression fixtures. Replay is
offline: it is evidence about compiler behavior on actual previous provider
outputs, not a fresh-model latency/cost measurement or an independent semantic
approval. The original provider source is never rewritten in place. All local
normalization and semantic lowering is recorded in the compilation receipt.

## Boundaries that remain enforced

- Exact narration remains intact, with no silent text truncation.
- More visual clauses retain continuous speech batching.
- Incorrect unit dimensions and contradictory quantities are rejected.
- Illustrative relative mechanisms never invent measured amperes or ohms.
- A generic cumulative path-progress animation cannot serve as a measured
  particle-crossing source. Measured flux uses the existing crossing detector.
- Highlighting, camera movement and presentation reveals do not count as
  physical mechanism motion.
- A recovery cannot claim approval or silently remove required actions or a
  declared closed circuit.
- Renderer byte, object, expression and complexity budgets remain bounded.

This checkpoint is development progress; visual and integration verification
results will be added after the full acceptance run.
