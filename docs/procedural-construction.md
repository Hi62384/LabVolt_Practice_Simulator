# Procedural construction for AI-authored animation

The animation author can now describe a new object as an inline recipe, repeated
parts, a shared model and a small list of actions. The engine expands that
specification into the same V2 scene used by the existing renderer, speech
playback, layout checks, export and replay. A new subject does not require an
existing asset with that subject's name.

The implementation lives in [construction.gd](../scripts/procedural_animation/construction.gd)
and [construction_geometry.gd](../scripts/procedural_animation/construction_geometry.gd).
The production [document compiler](../scripts/procedural_animation/document.gd)
invokes it before normal authoring normalization and semantic composition.
[OpenAI setup](openai-animation-setup.md) describes the actual application
connection and model controls.

## Division of work

| The author supplies | The engine performs |
| --- | --- |
| Defining parts, profiles and meaningful dimensions | Generates vertices, repeats detailed parts and applies style defaults |
| An inline recipe and a few instance arguments | Specializes each instance, assigns stable IDs and rewrites local references |
| Parent/attachment/socket relationships | Preserves the assembled coordinate frames during movement |
| A shared numeric law or supplied data | Evaluates related objects, plots and readouts from that model |
| Move, rotate, draw, reveal, spin or oscillate instructions | Generates ordinary keyframes or bindings and holds the ending pose |
| Subjects, annotations and teaching stages | Uses the existing composition engine to frame motion envelopes and stage focus |
| Narration beats and process intervals | Uses the existing audible playback clock and animation windows |

Factual knowledge remains explicit. An obscure real instrument needs a reliable
description of its parts and operation. A circuit needs its actual topology and
laws or a supplied simulation result. Custom paths, curves, polygons and spatial
lathe/extrusion/surface/mesh objects remain available when the generic profile
tools do not describe a shape. The engine does not claim that a name alone
specifies an unknown object or that a schematic gear profile solves engagement.

## One runtime and one validation path

```mermaid
flowchart TD
    A["OpenAI scene description"] --> B["Inline recipes and actions"]
    B --> C["Canonical V2 document"]
    D["Existing hand-authored scene"] --> C
    C --> E["Models, topology and geometry checks"]
    E --> F["Layout and teaching review"]
    F --> G["Production playback and rendering"]
    G --> H["Export and replay"]
```

Construction runs during authoring/compilation. It introduces no additional
interpreter in the per-frame playback path. Successful expansion removes the
`construction` field and leaves `objects`, models and the normal V2 fields.
Existing raw scenes take the unchanged canonical path. Completed scenes need no
recipe registry or network connection to render again.

`Document.normalize_authoring_scene(source)` and `Document.compile(source)`
return `construction_metrics` and `construction_source_map` outside the canonical
scene. The metrics measure actual UTF-8 source/expanded bytes, authored parts,
expanded objects, recipes and expanded actions. The map relates generated IDs
to their source recipe/repetition location. A second normalization of canonical
output returns no new construction receipt.

Animation World records these host-computed receipts on its actual composition
request before local normalization replaces the compact scene. Provider-authored
receipts are not treated as validation. Ordinary classroom slide builds can
also retain the receipt returned by their normalization. Existing debug exports
include the workbench request diagnostics and canonical replay document.

## Authoring format

A V2 scene may supply `construction` alongside ordinary scene fields. `objects`
is optional when all geometry comes from construction, or can contain additional
canonical objects. Recipe expansion and raw objects share the same ID namespace
and resource limits.

```text
construction:
  recipes: name -> {parameters, parts, optional actions}
  parts: [primitive, recipe instance, repeated assembly, ...]
  actions: [operation, ...]
  style: optional {color, fill, stroke, font}
```

The following complete example is also the
[HTTP generation fixture](../tests/animation_world/construction_fixture.json).
The fixture is deliberately authored test data; it is not evidence of what a
live model generates. One recipe describes a wheel; the engine generates its
12 repeated spoke assemblies and their motion.

```json
{
  "version": 2,
  "title": "Custom wheel construction",
  "duration": 8,
  "loop": false,
  "construction": {
    "recipes": {
      "wheel": {
        "parameters": {
          "radius": 116,
          "ink": "82c8dc"
        },
        "parts": [
          {
            "id": "rim",
            "type": "circle",
            "radius": "$radius",
            "stroke": 9,
            "color": "$ink"
          },
          {
            "id": "hub",
            "type": "circle",
            "radius": 17,
            "fill": "ffc671",
            "color": "ffc671"
          },
          {
            "id": "spokes",
            "repeat": {
              "kind": "radial",
              "count": 12,
              "radius": 17
            },
            "parts": [
              {
                "id": "rod",
                "type": "line",
                "width": "=radius-23",
                "height": 0,
                "stroke": 5,
                "color": "$ink"
              }
            ]
          },
          {
            "id": "mark",
            "type": "circle",
            "x": "=radius",
            "radius": 8,
            "fill": "ff8184",
            "color": "ff8184"
          }
        ]
      }
    },
    "parts": [
      {
        "id": "stand",
        "type": "path",
        "points": [
          [
            365,
            415
          ],
          [
            480,
            297
          ],
          [
            595,
            415
          ]
        ],
        "stroke": 10,
        "color": "557487"
      },
      {
        "id": "rotor",
        "use": "wheel",
        "x": 480,
        "y": 290
      },
      {
        "id": "axle",
        "type": "circle",
        "x": 480,
        "y": 290,
        "radius": 7,
        "fill": "0b2030",
        "color": "e2edf4"
      },
      {
        "id": "name",
        "type": "text",
        "text": "Twelve spokes · one assembly",
        "x": 240,
        "y": 145,
        "width": 550,
        "font": 28
      },
      {
        "id": "note",
        "type": "text",
        "text": "Fixed hub connections",
        "x": 325,
        "y": 465,
        "width": 400,
        "font": 24
      }
    ],
    "actions": [
      {
        "op": "spin",
        "target": "rotor",
        "rate": 45
      }
    ]
  }
}
```

### Parts, parameters and references

A normal part uses the existing object schema: `{id,type,...}`. A `group` can
contain `children`. A recipe instance uses `{id,use,args?,...group_fields}`;
`use` names a recipe in this scene. There are no implicit remote or global asset
lookups. A recipe can use another inline recipe when the dependency graph is
acyclic.

Recipe `parameters` are literal defaults. Numeric arguments remain numeric;
string and boolean arguments must match their default's type. Unknown arguments
fail instead of being silently ignored. Three substitutions serve different
purposes:

| Form | Meaning | Example |
| --- | --- | --- |
| `"$length"` | Copy the exact typed argument | A line's `width` |
| `"=length / 2"` | Evaluate bounded arithmetic once during construction | A profile radius or repeated offset |
| `"${rate} * sim_t"` | Insert an argument into a runtime formula string | A rotation binding |

Recipe numeric expressions can use `pi`, `tau` and the existing allowlisted
functions. Repeat bodies additionally receive `i`, `n`, `row` and `col`.
Construction parameters are fixed specializations; put runtime controls and
physical quantities in the scene's existing `parameters` and `derived` models.

A recipe instance `rotor` prefixes its child `hub` as `rotor_hub`. A repeat
`rotor_spokes` creates copy groups `rotor_spokes_0`, `rotor_spokes_1`, and so on;
a child `rod` becomes `rotor_spokes_0_rod`. IDs must remain at most 24 characters
after expansion. The engine rejects collisions rather than changing names that
narration or connections might reference.

Within a recipe/repeat scope, local `parent`, `anchor.to`, `follow.path`, particle
`route`, and connection endpoint references resolve to the corresponding local
instance. Use `"/external_id"` to explicitly reference a root/global object.
Ordinary nested groups retain the canonical child ID rules. Top-level
`composition`, `topology`, `relations` and narration focus references use expanded
IDs, such as `motion.rotor_hub` for a slide element named `motion`.

### Repetition and geometry tools

A repeat part uses `{id,repeat:{...},parts:[...],...group_fields}`. Its group
transforms apply to every copy. The engine adds copy groups and transforms;
the author writes the repeated shape only once.

| Pattern | Required data | Optional data |
| --- | --- | --- |
| `line` | `count`, `step:[dx,dy]` | None |
| `grid` | `count`, `columns`, `step:[dx,dy]` | None |
| `radial` | `count` | `radius`, `start_angle`, `angle_span`, `orient`, `include_end` |
| `path` | `count`, `points:[[x,y],...]` | `from`, `to` fractions, `orient` |

Path repetition uses equal distances along the polyline, including unequal
segment lengths. Radial angles are degrees; a full ring normally excludes a
duplicate endpoint. `include_end:true` is useful for a finite arc.

The `shape` shorthand generates a canonical polygon or path:

| Profile | Defining fields |
| --- | --- |
| `regular_polygon` | `sides`, `radius`, optional `angle` |
| `star` | `points`, `radius`, `inner_radius`, optional `angle` |
| `gear` | `teeth`, `radius`, `depth`, optional `angle`; schematic teeth |
| `spiral` | `radius`, `inner_radius`, `turns`, `angle`, `samples` |
| `spring` | `length`, `amplitude`, `turns`, `samples`; schematic waveform |

Profiles cannot also supply competing points, curves or trajectories. Sampling
must resolve their winding; requesting a many-turn shape with too few samples
fails explicitly. Use canonical curves or custom geometry for a different
profile. These tools are subject-neutral and can describe markings, petals,
mechanical details, lattices, repeated nodes or any similar structure.

### Motion tools

Actions can appear at construction root or inside a recipe. Recipe actions use
its local IDs. `at` defaults to 0 and `duration` to the remaining scene duration.

| Operation | Fields | Compiled behavior |
| --- | --- | --- |
| `move` | `target`, `to:[x,y]`, optional `from`, `at`, `duration`, `easing` | Two position tracks |
| `rotate` | `target`, `to` degrees, optional `from`, timing/easing | Rotation track |
| `tween` | `target`, `property`, numeric `to`, optional `from`, timing/easing | One numeric track |
| `reveal` | `target`, timing/easing, optional `to` alpha | Opacity from 0 to 1 by default |
| `draw` | `target`, timing/easing, optional `to` progress | Progressive ink on drawable targets |
| `spin` | `target`, `rate` degrees/second, timing, optional `clock` | A bounded rotation expression |
| `oscillate` | `target`, `property`, `amplitude`, `period`, optional `phase`, timing, `clock` | A bounded oscillatory expression |

`easing` is `smooth` by default or `linear`. Sequential tracks on one channel
must share their easing and meet continuously. Overlaps, double ownership with
raw bindings/tracks, invalid channels and unknown operations fail. `draw`
rejects objects whose renderer does not use progressive ink; use `reveal` for
those objects.

`spin`/`oscillate` accept `clock:"t"` or `"sim_t"`. Oscillation uses the static
property as its center and `phase` in degrees: it holds that starting phase
before `at`, evolves over the specified duration, then holds its ending phase.
Actions that need more specific scientific relationships can use ordinary
bindings against one shared model. Changing a whole object's position is not a
substitute for keeping a real clamp fixed while a flexible part bends.

Construction time is authored scene/model time. It does not invent speech
word timestamps. Use existing beat `animation_windows`, `composition` stages
and the audible narration clock to coordinate a one-way process with speech.

## Bounds, repairs and compatibility

The existing V2 limits remain 32,000 UTF-8 bytes, 96 objects, four parent levels,
12 scene parameters, 32 derived quantities and the weighted rendering budget.
Construction also bounds recipes, repeated copies, actions, expressions and
profile samples. Both the input and expanded output must fit; composition
wrappers and repeated copy groups count toward the final object/hierarchy limits.

The compiler validates recipe dependencies with memoized traversal, so repeated
dependencies cannot cause exponential validation work. Expansion is atomic and
does not mutate the provider's original input. Unsupported or ambiguous
instructions produce source locations. Existing formula, model, topology,
readability, choreography and independent educational review remain active.

Layout checking now includes ordinary lines and paths, using their revealed,
transformed stroke segments instead of treating an entire route's bounding box
as occupied. This includes connected endpoints, morphs and dashed gaps. An
opaque foreground label background can mask an earlier stroke on the same
drawing surface. These are bounded validation samples; they do not prove every
continuous state or replace inspection of rendered frames.

A repair of an invalid construction uses the same retained candidate and bounded
`update_scene` operation. Named parts, unaffected motion, attachments, scientific
models and narration are protected. A valid compact plan is expanded before
later property/layout repairs, so those repairs continue to operate on normal
canonical objects. A malformed custom definition is never quietly replaced with
a missing-library placeholder or a static fallback.

## Verification and performance interpretation

### Native examples and measured work

The [three authored examples](../tests/procedural_animation/construction_examples.gd)
exercise different kinds of construction: a hypothetical plucked-tine instrument,
a matrix transformation with an independently checked unit-cell area, and a
series RLC circuit with shared current/voltage equations. The circuit uses a
50 Hz model displayed at 200 times slower than physical time. The instrument is
explicitly fictional and its motion is exaggerated for inspection.

![Native captures of the constructed instrument, mathematical transformation and circuit](verification/procedural-construction/construction-overview.png)

The native harness passed 338 checks and captured 24 frames at 960 × 520 and
1280 × 720. It checks anchors and free-tip movement, vector/area relationships,
circuit connections and Kirchhoff's voltage relation, shared graph markers,
sampled layout, and selected rendered pixels. These are authored verification
fixtures, not built-in subject templates or live-model output.

| Example | Compact UTF-8 bytes | Expanded UTF-8 bytes | Expanded objects | Payload reduction | Compact compile, fresh process | Canonical compile, fresh process |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Hypothetical instrument | 3,297 | 9,465 | 68 | 65.2% | 63.5 ms | 5.6 ms |
| Matrix transformation | 2,937 | 7,332 | 45 | 59.9% | 52.1 ms | 5.8 ms |
| Series RLC circuit | 4,344 | 7,601 | 37 | 42.8% | 49.9 ms | 4.9 ms |

The timings are medians of three fresh-process samples of the full
`Document.compile` call, excluding startup and JSON/file parsing. Seven warm
samples per representation gave compact medians of 48.0, 45.3 and 33.4 ms;
canonical medians were 8.5, 5.6 and 5.4 ms. Compact compilation includes expansion
and automatic composition; the canonical comparison already contains positioned,
expanded geometry. That extra local compilation performs work otherwise written
into the model's output. It adds no new recipe interpreter to playback.

All 15 supplied reference packages were also read through the production
importer: 20 scenes, 1,447 objects and 140 narration beats passed the compatibility
checks. An additional native run captured 64 frames across eight reference
scenes. Original reference packages are not copied into this change. See the
[verification summary](verification/procedural-construction/summary.json) for
aggregate results, runtimes, resolved regressions and remaining validation limits.

### Regression suites

- [Construction compiler/playback suite](../tests/procedural_animation/test_construction.gd)
  exercises unseen inline assets, parameter variation, reference isolation,
  repeated geometry, actions, circuit topology and adversarial bounds.
- [Generation integration suite](../tests/animation_world/test_construction_generation.gd)
  uses the actual OpenAI client against authored loopback HTTP responses,
  including independent review, provenance and scoped repairs.
- [Reference package suite](../tests/procedural_animation/test_reference_packages.gd)
  uses the production importer/player. By default it runs the two checked-in
  references; `LABVOLT_REFERENCE_DIRECTORY` can point to additional ZIPs.
- [Native rendering suite](../tests/procedural_animation/test_procedural_authoring_rendering.gd)
  captures new constructed subjects with the production renderer and measures
  the full compiler path against equivalent expanded scenes.
- [Line and path label regression](../tests/procedural_animation/test_line_label_layout.gd)
  exercises real ink intersections, reveal state, clipping, transformed paths,
  dashed gaps and foreground label backgrounds.

With Godot 4.5.1 Mono and .NET 8 installed and the project imported/built:

```sh
"$GODOT" --headless --path . --script res://tests/procedural_animation/test_construction.gd
python3 tests/animation_world/run_tests.py --godot "$GODOT" --only construction_generation --output /tmp/construction-generation
python3 tests/campus/ai/run_character_http_tests.py --godot "$GODOT" --only-animation --output /tmp/construction-http
python3 tests/procedural_animation/run_native_checks.py --godot "$GODOT" --output /tmp/construction-native --cases test_procedural_authoring_rendering
```

The native command requires an existing display or the runner's `--display`
option on a configured Linux software display. Use an isolated profile, and set
`DOTNET_ROOT`/`PATH` when the SDK is installed outside the standard locations.

Reduced serialized scene bytes and fewer manually authored parts demonstrate
less output work for these examples. They are not measurements of live model
latency, token cost, first-attempt success rate, factual accuracy or GPU frame
rate. A live acceptance run needs the user's configured API account and actual
model responses. The renderer can still represent substantially more subjects
than the small test corpus; quality on an arbitrary new subject remains a result
to inspect, rather than an unconditional guarantee.
