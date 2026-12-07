# Animation World: semantic engine implementation and verification

## Scope and evidence boundary

This work adds a deterministic semantic composition layer, shared model relationships, transformed attachment geometry, display-aware layout checks, bounded repair, evidence-grounded approval, and continuous narration to the existing Animation World and lecture pipeline. These are reusable engine capabilities. Production generation does not load the finished test lessons or choose a hardcoded scene for a topic.

The implementation is verified by numerical regressions, actual production-renderer captures, local HTTP provider fixtures, historical provider-response replay, local recorded speech, and lecture/startup integration. **It does not establish that arbitrary newly generated lessons are recognizable, scientifically complete, or pedagogically good.** No new paid or live AI/TTS requests were made. Actual GPT-6 Luna Low quality, live service latency/cost, real-provider prosody, and physical-speaker listening remain unverified.

The seven supplied exports were investigated and preserved as regression inputs. Fresh replay of their **11 actually selected scenes produced 99 native frames; every replay remains explicitly unvalidated**. Rendering an old lesson without crashing does not approve its explanation. The three images in this report are controlled engine fixtures, not automatically regenerated replacements for those historical lessons.

The durable [verification summary](animation-semantic-engine/verification-summary.json) records individual completed runs, counts, provenance paths, image hashes, and limitations. It does not combine overlapping assertion counts into a misleading total. Tests were added and strengthened during the work; an earlier passing run is identified as a snapshot, not represented as a rerun of every subsequent edit.

### Development checkpoints

| Item | Reference |
| --- | --- |
| Starting revision | `464c3c1e222088c4192a70ebbf885b0e242d1cd2` |
| Development branch | `dev/animation-semantic-engine-20261207` |
| Core engine checkpoint, pushed and verified | `994d614a82f7eed5de6c1230e516f51d18460c69` |
| Continuous narration checkpoint, pushed and verified | `4890629e7aea802c426e713a3780cc5e5ba463fe` |
| Evidence and validation checkpoint, pushed and verified | `b2062ab581ae7d6e5f4321913c00625c271cb0b1` |
| Final implementation correction, pushed and verified | `166568edd12c3ddba8921f3db9c4f0d3246da419` |
| GitHub verification | [Animation World run 55](https://github.com/Hi62384/LabVolt_Practice_Simulator/actions/runs/47780174671) — **passed** on `166568edd12c3ddba8921f3db9c4f0d3246da419`; all 12 build/test gates succeeded. |
| Primary branch | No merge performed. |

### CI integration corrections

The first complete cloud run passed the targeted engine, shared lecture and gameplay startup gates, but caught two integration failures. The transport fixture lacked the frame map required by the strengthened image-review contract. The generation repair case exposed both an overly protected invalid object type and an accidental review target selected from the ordinary word “path.” The unsupported type had no valid physical interpretation, but its correction was blocked before the later semantic review could run.

The follow-up preserves every existing geometry guard. Only an explicitly rejected unsupported type may change to a supported type; identities, descendants, physical channels and unrelated fields remain protected. Semantic review targets now require a literal qualified ID or a uniquely quoted/backticked ID. Natural-language nouns do not silently become exact targets. The transport fixture now supplies the required frame map while remaining explicitly a transport-only JPEG-marker test.

Focused reruns pass: transport 61, generation 157, semantic validation 85 and reliability 204. The 85 semantic checks retain all original 63 and add 22 focused positive/negative cases. The [first CI run](https://github.com/Hi62384/LabVolt_Practice_Simulator/actions/runs/47777007076) is retained as failed evidence; skipped native stages are not represented as having passed that run. The complete follow-up CI passed on the exact final implementation commit. All 23 job steps succeeded, including native geometry/spatial/hybrid rendering, original failure replay and frame evidence, ZIP safety and fresh 2D/3D replay, native workbench layout, the shared lecture suite, and both Singleplayer and Host Game startup with the actual local relay. No gates were skipped. The verification summary retains the run/job identities, step conclusions and timestamps. This report publication changes documentation only.

## What failed in the seven supplied exports

The [sanitized fixtures](../tests/animation_world/recorded_failures/2026_12_06) retain the original responses, candidate/repair history, selected playback source, timeline, and relevant settings. They exclude credentials and unrelated metadata. Selection is taken from the export's actual playback state, rather than assuming that the last candidate was the displayed one. All seven came from the starting revision above. Only the derailleur and linocut exports explicitly recorded `reasoning_effort: "low"`; an empty setting in the other five is evidence of provider-default selection, not proof of Low.

| Export | Observed failure and cause | Regression or engine response | Remaining semantic status |
| --- | --- | --- | --- |
| AC current | Originally marked approved despite a graph cursor using a normalized fraction as a domain coordinate; the arrow and graph could disagree in sign. A 203-unit graph with legend left only 59 units for plotting. Polarity signs and terminal placement were also problematic. | Independent phase/geometry checks reject the original cursor. Explicit cursor modes, shared graph models, transformed component sockets, upright polarity, and actual plot/font bounds address the underlying defects. | Original is unvalidated; the corrected controlled fixture passes numerical and pixel checks. |
| Bicycle derailleur | Nested mechanical objects and a nested graph were rejected or lost; follow-up references could name missing wheels. Native views showed disconnected geometry, clipping, and an unconvincing mechanism. | Nested assemblies flatten without losing local transforms; socket connections preserve endpoints; dependency failures are explicit; real closeups and assembly-wide layout are available. | No claim that an arbitrary generated bicycle, chain engagement, or shifting mechanism is now correct. |
| Derivative | Formula strings appeared in numeric readout fields; moving point/rise/run/readout labels overlapped. The opening frame exposed most of the construction at once. | Safe formula-field normalization, shared quantities, attachment-aware label repair, staged reveal, graph furniture checks, and motion evidence cover these failure classes. | Replay is unvalidated; no new independent proof of the full requested secant-to-tangent construction. |
| Fourier approximation | Invalid parameters and repeated repair preceded an unreadable composition: small vectors inside a large circle, clipped annotations, title/axis interference, and insufficient meaningful motion evidence. | Model validation, signed vectors, grouped transforms, readable graph allocation, staged focus, and stricter motion review apply generally. | Existing harmonic-value fixtures do not prove a generated head-to-tail rotating-vector construction. |
| Linocut printing | An unsupported component symbol, moving paper-label clipping, and overlapping print/cross-section labels triggered repairs; a legitimate label-track correction was rejected as unrelated. The gouge and carving action were visually weak. | Repair scope now follows the actual label and relevant position tracks/bindings. Assemblies, attachments, staged retirement, and camera focus reduce structural/layout failure. | Tool recognizability, raised-versus-cut ink behavior, paper contact, and print reversal require lesson-specific review. |
| Venus flytrap | Originally marked approved after malformed containers, repeated clipping/overlap repairs, and incomplete review decisions. The silhouette was recognizable in inspected frames, but labels and biological causal sequencing were unreliable. | Safe containers, stable attached labels, source-bound review receipts, and visibility-aware evidence reject unsupported approval. | No proof that arbitrary contact, signal propagation, lobe mechanics, and biological timing are scientifically correct. |
| General relativity | Cross-stage references, annotation-only motion, and invalid repairs blocked a dependent scene. Multiple outer slide cells shrank nominally adequate source fonts to unreadable final pixels. | Layout auditing now applies the actual slide cell and viewport transform, visible beat/window state, and motion channels; dependency blocking retains a reviewable partial result. | No new verified spacetime/geodesic construction or automatic 3D-occlusion guarantee. |

The regression test [test_latest_recorded_rendering.gd](../tests/procedural_animation/test_latest_recorded_rendering.gd) replays the recorded selected scenes, timeline and voice-speed setting. Its 374 checks and 99 frames prove bounded replay and evidence production. The semantic approval field is deliberately false.

### The exact AC cursor counterexample

For the recorded four-second cycle, the intended signal is `sin(tau * sim_t / 4)`. At `sim_t = 3`, the actual current is `-1`, and the recorded arrow represents `-100` drawing units. The old cursor `fmod(sim_t, 4) / 4` evaluates to `0.75`. Under the legacy **domain-coordinate** cursor contract, the graph therefore samples `sin(tau * 0.75 / 4) ≈ +0.92388`, rather than the negative peak. The graph and current disagree in sign.

The regression verifies both legitimate corrections: a domain cursor `fmod(sim_t, 4)`, or the original fraction with an explicit `cursor_mode: "normalized"`. A shared `model` declaration removes the need to duplicate that mapping. Tests include positive/negative peaks, zeros, repeated cycles, different rates and amplitudes, and deliberately wrong cursor, rotated-arrow, and partial-vector variants. See [test_engine_correctness.gd](../tests/procedural_animation/test_engine_correctness.gd) and [model_relationships.gd](../scripts/procedural_animation/model_relationships.gd).

![Controlled native circuit and graph at the negative peak](animation-semantic-engine/shared-current-negative.png)

*Controlled engine fixture, 1280×720, presentation time 3 s. Independent pixel checks locate the graph marker at the negative peak, the leftward current arrow, connected rotated component terminals, and a horizontal minus glyph. The readout is −1.00 A. Source: [test_shared_state_native.gd](../tests/procedural_animation/test_shared_state_native.gd); exact source path and SHA-256 are in the verification summary.*

## Architecture and contracts

Generation supplies model/assembly intent and bounded presentation instructions. Normalization produces the same canonical document consumed by production playback, rendering, diagnostics, and replay. The layout engine does not substitute an unrelated physical model to make a frame fit.

```mermaid
flowchart TD
    A["Model, assemblies, and stages"] --> B["Canonical document compiler"]
    B --> C["Production playback and geometry"]
    C --> D["Canvas and spatial renderer"]
    C --> E["Numerical and layout evidence"]
    D --> F["Native frame evidence"]
    E --> G["Layered validation and review"]
    F --> G
    G --> H["Approved result or unvalidated preview"]
```

| Responsibility | Implementation |
| --- | --- |
| Safe schema, normalization, dependencies, numerical reports | [document.gd](../scripts/procedural_animation/document.gd), [formula.gd](../scripts/procedural_animation/formula.gd), [model_relationships.gd](../scripts/procedural_animation/model_relationships.gd) |
| Model clocks, poses, sockets, measurements, graph cursors | [playback.gd](../scripts/procedural_animation/playback.gd), [motion_math.gd](../scripts/procedural_animation/motion_math.gd), [graph_geometry.gd](../scripts/procedural_animation/graph_geometry.gd) |
| Semantic stage compiler and bounded placement | [semantic_composition.gd](../scripts/procedural_animation/semantic_composition.gd), [visual_layout.gd](../scripts/procedural_animation/visual_layout.gd) |
| Renderer-consistent annotations and final slide fitting | [annotation_geometry.gd](../scripts/procedural_animation/annotation_geometry.gd), [canvas.gd](../scripts/procedural_animation/canvas.gd), [presentation_layout.gd](../scripts/procedural_animation/presentation_layout.gd), [animation_world_storyboard.gd](../scripts/campus/academics/animation_world_storyboard.gd) |
| General shorthand, generation, scoped repair | [semantic_visual_authoring.gd](../scripts/campus/academics/semantic_visual_authoring.gd), [animation_world_generation.gd](../scripts/campus/academics/animation_world_generation.gd), [animation_world_repair.gd](../scripts/campus/academics/animation_world_repair.gd) |
| Motion, actual captures, approval evidence | [animation_choreography.gd](../scripts/campus/academics/animation_choreography.gd), [presentation_evidence.gd](../scripts/campus/academics/presentation_evidence.gd), [rendered_presentation_review.gd](../scripts/campus/academics/rendered_presentation_review.gd), [animation_validation.gd](../scripts/campus/academics/animation_validation.gd) |
| Continuous speech, workbench and classroom playback | [animation_narration.gd](../scripts/campus/academics/animation_narration.gd), [speech_continuity.gd](../scripts/campus/academics/speech_continuity.gd), [animation_world_playback.gd](../scripts/campus/academics/animation_world_playback.gd) |

### A single quantity drives multiple views

The following is a compact **contract fragment**. A complete scene also supplies its duration, geometry and layout. `derived` defines the quantity once; the arrow, readout and graph declare how they display it.

```json
{
  "version": 2,
  "simulation": {
    "clock": "presentation",
    "period": 4,
    "label": "Slowed illustrative cycle"
  },
  "derived": {
    "signal": {"expression": "sin(tau * sim_t / 4)", "unit": "A"}
  },
  "objects": [
    {
      "id": "direction", "type": "arrow", "height": 0,
      "bindings": {"width": "100 * signal"},
      "quantity": {"name": "signal", "channel": "vector_x", "scale": 100, "unit": "A"}
    },
    {
      "id": "reading", "type": "value", "unit": "A",
      "bindings": {"value": "signal"},
      "quantity": {"name": "signal", "channel": "value", "unit": "A"}
    },
    {
      "id": "plot", "type": "graph",
      "x_min": 0, "x_max": 4, "y_min": -1.2, "y_max": 1.2,
      "model": {"quantity": "signal", "argument": "sim_t"},
      "marker": {"guide": true}
    }
  ]
}
```

Mandatory relationships compare **actual displayed geometry/readouts** against the declared encoding. Authored relation IDs cannot overwrite these checks. Graph sampling evaluates the same derived dependency closure at its independent argument; live marker evaluation uses the live model clock. Explicit domain/normalized cursor modes remain available for manually authored graphs.

Compatibility inference is deliberately narrow: it recognizes a graph and an unrotated, axis-aligned arrow or readout only when token-identical formulas match after one-clock substitution and a constant multiplier. It does not infer arbitrary physics from similar-looking curves. Units are checked where declared, but this is not a general dimensional-analysis system or a circuit solver.

Physical measurements use model poses that omit only `presentation_group` transforms. Ordinary authored parent rotation/scale, attachments and followers remain meaningful; rendering still uses presentation placement. This prevents a layout change from changing a measured model distance or angle. Tests cover these distinctions in [test_engine_correctness.gd](../tests/procedural_animation/test_engine_correctness.gd).

### Assembly and connection intent

Nested `children`/`objects` assemblies normalize to stable IDs and parent-local transforms. Duplicate identities, cycles, contradictory parents and limit violations fail explicitly. Formula dependencies are checked before evaluation. Safe alias/field normalization is idempotent; ambiguous changes fail rather than freezing an expression into a constant.

An ordinary path can attach to real transformed sockets:

```json
{
  "id": "link", "type": "path",
  "connection": {
    "from": {"object": "source", "socket": "terminal_a"},
    "to": {"object": "load", "socket": "terminal_a"},
    "route": "horizontal_first"
  }
}
```

The built-in two-terminal component sockets agree with the rendered leads, including center origins, rotations and parent transforms. Explicit `topology: {"closed": true, "components": [...], "connections": [...]}` enables structural checks for disconnected terminals, disconnected networks and ideal-wire bypasses. Arbitrary legacy lines without connection metadata do not acquire a proved circuit topology.

Signed arrows use the real vector direction, including diagonal and negative values; a zero vector does not retain a misleading arrowhead. Dynamic polarity uses terminal positions with upright glyphs, so rotating a source 90° does not turn a minus sign into a vertical bar. Attached labels can request `label_orientation: "screen"` without abandoning their anchor. Wrapped per-channel keyframes preserve easing rather than silently inheriting an unrelated channel's interpolation.

### Semantic composition and progressive focus

The optional `composition` contract is compiled once into ordinary V2 groups, visibility tracks and camera tracks. For example, with the referenced IDs already present:

```json
{
  "composition": {
    "layout": "diagram_graph",
    "subjects": ["assembly", "plot"],
    "annotations": ["part_label", "reading"],
    "essential_labels": ["reading"],
    "stages": [
      {"at": 0, "focus": ["assembly"], "show": ["part_label"], "retire": ["plot"]},
      {"at": 2, "focus": ["assembly", "plot"], "show": ["plot"]},
      {"at": 5, "focus": ["moving_part"], "retire": ["plot", "part_label"], "view": "closeup"},
      {"at": 7, "focus": ["assembly", "plot"], "show": ["plot"], "view": "overview"}
    ]
  }
}
```

Supported arrangements are `single`, `split`, `comparison`, `diagram_graph`, `graph_inset` and `stacked`. There are at most two semantic subjects and ten stages. An assembly containing many necessary parts counts as a subject; the compiler does not treat every spoke, wire or joint as an unrelated teaching idea. Supporting annotations and essential labels have separate budgets, with at most six independent visible labels per stage. Document object limits remain in force.

Whole sampled motion envelopes are uniformly fitted, preserving component proportions. Graphs receive dedicated panels with room for axes and legends. An otherwise empty half-panel is not reserved when one subject is visible. Supporting labels retire or reveal with focus; nonfocused physical context is dimmed rather than deleting model parts. Focus does not fabricate physical movement: the author must still define the mechanism's bindings, paths or state changes.

Closeups change a real camera transform, with bounded zoom and an overview return. The transition orders retirement, camera movement and reveal so an outgoing graph is not dragged across the enlarged mechanism. Critical transition samples are included in layout checks. The fixture below verifies the camera effect and retained physical context; it is not evidence that the generic wheel/housing is a recognizable bicycle.

![Controlled semantic closeup of a rotating assembly](animation-semantic-engine/semantic-closeup.png)

*Controlled composition fixture, 1440×810, scene time 5.5 s. The part is enlarged by the compiled camera; the graph and supporting text are retired. Source: [test_semantic_composition.gd](../tests/procedural_animation/test_semantic_composition.gd).*

### Final pixels, graph furniture and stable labels

Layout evidence uses the production pose graph, actual font metrics, full parent/anchor/follower transforms, camera transform, final slide element cell and final viewport scale. It includes renderer-generated axis labels, ticks, legends and polarity annotations. An authored `font: 26` is not accepted as readable merely because it was large before the outer presentation shrank it.

The default readable text threshold is **18 effective pixels**. A primary graph needs at least **180×100 pixels of actual plotting area after furniture**. A supporting, nonfocused inset can remain at **120×70 pixels**, with a warning; it does not receive a font-size exemption. These checks apply at the evaluated display size, not every possible window size. Generic flow/plot shorthand was adjusted to provide adequate graph typography through the real slide fitter, without inventing a physical relationship between independent elements.

Collision checks cover transformed label polygons, clipping, label/arrow intersections and visible graph ink. Revealed plot ink uses the same point sampling and progress behavior as the renderer, avoiding collisions with curves that have not appeared. `repair_labels` searches a bounded set of offsets across the trajectory and chooses one stable placement; it does not chase the object with a new correction every frame. It can update the relevant position track or binding, while preserving font, anchor, easing and model identity. If bounded placement cannot satisfy the constraints, the scene remains rejected or reviewable as unvalidated; shrinking the text below the floor is not a repair.

![Flow and readable plot through the actual slide element fitter](animation-semantic-engine/outer-readable-plot.png)

*Controlled generic flow/plot fixture, actual 1280×560 presentation viewport. The native test checks glyph pixels after the outer slide transform, as well as the graph's plot rectangle. This figure establishes readable rendering of these elements, not scientific agreement between the independent flow and plot. Source: [test_presentation_layout.gd](../tests/procedural_animation/test_presentation_layout.gd).*

The solver is offline and bounded: at most 65 layout samples; label repair considers at most 16 labels, 25 times and 32 candidate offsets. Finite samples cannot prove absence of every transient collision. Some body/clip checks use conservative bounds; arbitrary shape occlusion, exact glyph-by-glyph mathematical typesetting collisions, and 3D visibility behind surfaces are not exhaustively solved.

## Motion, repair, review and generation

### Meaningful motion and useful duration

[Choreography validation](../scripts/campus/academics/animation_choreography.gd) observes production geometry, model state, graph cursors, paths and spatial channels. Physical movement is measured after removing camera motion. Label changes, reveal/retire changes, polarity/state changes and physical displacement are classified separately. Repeated visibility cycles no longer pass as an endless sequence of new teaching events. Static tails and crowded unchanged context are sampled; an intentional static explanation remains a legitimate intent.

The Brief/Standard/Detailed duration contracts remain 15–30, 30–50 and 50–90 seconds, with voice-speed-aware planning and exact narration preservation. The tests verify scheduling and bounded recovery under local fixtures. They do not prove that every generated causal process will remain educationally useful for its entire narration. See [test_choreography.gd](../tests/animation_world/test_choreography.gd), [test_length.gd](../tests/animation_world/test_length.gd) and the narration tests.

### Repairs preserve the rejected candidate's meaning

Deterministic normalization and label placement run before another model request. Model repair operates on the exact rejected candidate with bounded operations, object IDs, fields and dependency scope; every accepted candidate is fully recompiled and revalidated. A targeted label repair may change its position binding or track. It must not silently replace the lesson, remove scientific objects, rewrite narration or erase topology to obtain a clean screenshot.

Reserved-name repair is token-aware and atomic. The recorded RC scene's time-constant `tau` is renamed consistently where needed while retaining the mathematical constant in unambiguous uses. Mixed ambiguous intent fails explicitly. Independent RC checks evaluate `V = 12(1 − exp(−t))`, `I = 0.012 exp(−t)` and both graph cursors at 0, 0.25, 1, 2 and 4.9 s; RLC current is compared with an independently calculated result at five frequencies. See [test_models.gd](../tests/procedural_animation/test_models.gd).

The final preservation regression reproduces and blocks seven valid-document bypasses: moving a measured physical object, detaching its physical parent, deleting a whole protected element, applying one object's scientific repair exemption to an unrelated object, extending an exemption across elements, changing measured centered-label bounds through font size, and changing particle detector integration through lifetime. Negative measured-label track changes are also covered. Positive cases retain safe presentation-wrapper reflow, model-space distance invariance, exact numeric-type corrections, targeted scientific fixes and unrelated decorative removal. The final semantic suite passes 85 checks and the subsequent reliability run passes 204. The mechanism still depends on declared semantics and evidence: it is not a theorem prover for all educational content.

### Seven validation layers and grounded approval

[animation_validation.gd](../scripts/campus/academics/animation_validation.gd) keeps document/safety, mathematical/physical, layout/readability, choreography, rendered visual, narration/playback and semantic review evidence distinct. “JSON accepted,” “playback ready,” “preview available” and “educationally approved” are different states. Unavailable rendering or narration evidence remains unavailable or pending; it does not become a pass.

Review receipts bind to the selected candidate/source hash and host-observed request. A reviewer must identify relationships, object IDs and evidence from source, sampled state or an actually supplied rendered frame. Stale approvals, transport completion alone, ungrounded object references, or a frame index that was never supplied cannot approve a replacement scene. Required relationships must be covered. When native frames are supplied, at least one check must use them.

Visible-object evidence requires intersection with the actual artwork stage and ancestor masks. For spatial content, a projected internal node is not automatically accepted as a visibly checked surface. This is **framing evidence, not a general occlusion proof**. A grounded reviewer can still make an educational or scientific mistake; deterministic model checks and explicit unvalidated status remain necessary. See [test_semantic_validation.gd](../tests/animation_world/test_semantic_validation.gd), [test_rendering_diagnostics.gd](../tests/procedural_animation/test_rendering_diagnostics.gd) and [test_presentation_evidence.gd](../tests/procedural_animation/test_presentation_evidence.gd).

### Request cost, Low selection and failure recovery

The settings UI now offers an explicit **Use with Low** action where supported; previewing a model comparison does not itself change the configured effort. Generation records configured/requested/expected/observed reasoning information, including unavailable observations. Historical empty settings are not relabeled Low. The setting and fresh-client propagation are tested in [test_openai_model_picker.gd](../tests/campus/ai/test_openai_model_picker.gd).

Generation is bounded by input/output sizes, scene count, request ceilings and deadlines: up to 18 session requests, with 240-second ordinary and 420-second complex-generation budgets. Scene quotas reserve room for later independent scenes. A logical request can have one transient retry and one supported lower-effort retry when the response explicitly reports reasoning consuming the output budget; the run-wide transient budget is two. There is no automatic upgrade to a larger model or change to the saved model setting.

Exact-script mode skips unnecessary explanation generation. Local fixture tests exercise the simple explanation/composition/review path, candidate fingerprint rejection, scoped retries, cancellation, partial success, retained renderable previews, dependencies and assembled coverage review. These establish bounded behavior, not a measured reduction in live provider cost. A dependency must refer to prior verified output; sharing a color is not enough to invent a dependency. Relevant code and tests are [animation_world_generation.gd](../scripts/campus/academics/animation_world_generation.gd), [test_generation.gd](../tests/animation_world/test_generation.gd) and [test_reliability.gd](../tests/animation_world/test_reliability.gd).

## Continuous narration and shared lecture playback

The detailed [continuous narration report](continuous-animation-narration.md) describes the production protocol and test evidence. Adjacent visual cues are grouped into bounded continuous utterances of at most 1,600 characters, retaining exact normalized text order. Visual beats no longer force a separate TTS request for each short fragment. Explicit inspection boundaries remain meaningful.

Playback uses actual decoded PCM duration and source/mixer progress, including local speed and output latency, to drive visual and caption progress. Exact provider character-offset alignment is accepted only when it is complete, finite, monotonic and agrees with the exact text. Otherwise internal cue/page timing is explicitly estimated within the measured whole utterance. Estimated boundaries are not advertised as word timestamps or verified spoken transcription.

The existing reliable classroom transport carries bounded utterance-group metadata with hashes, counts and byte limits. A receiver reconstructs the complete source before playback; duplicate/out-of-order data, missing groups, a retryable corrupt final member, stale sessions and interruptions have regression coverage. Pause/question/resume, seek/replay, local mute, speed, late join and inspection windows retain their existing lifecycle. Native audio boundaries bound inspection playback even during a game-thread stall.

The workbench has compact captions, an enlarged stage option with controls retained, actual display-size reporting, and a full validation details dialog. The shared production player/receiver is exercised, rather than maintaining an isolated demo-only narration system. A reproducible 9.41-second local Flite speech fixture tests real decoded continuous speech; it does not measure a live provider's voice quality, pronunciation, exact spoken transcript or physical-speaker output.

## Verification ledger and reproduction

The [machine-readable summary](animation-semantic-engine/verification-summary.json) is the authoritative compact ledger for the completed snapshots below. Absolute source paths are provenance from this workspace; they are not repository links expected to survive checkout. The committed tests and sanitized fixtures are the reproducible inputs. No desktop screenshots, credentials, user profiles or raw runtime dumps are included with this report.

| Verification family | Confirmed completed evidence | What it establishes |
| --- | --- | --- |
| Numerical and model contracts | Engine correctness 293, models 126, measured motion 72, real two-peer measurement transport 22 | Shared quantities, exact AC regression, RC/RLC independent values, attachments, nested transforms, invalid model cases and presentation/model separation, including hidden physical parents |
| Native shared state | 128 checks; 12 frames at 960×520, 1280×720 and 800×600 | Actual signed arrows, cursor marker, terminal contact and upright minus glyph pixels |
| Native composition/layout | 142 composition and 26 outer-layout checks | Eight staged frames at two sizes; two actual outer-layout captures; 12 seeded geometric/model variants and negative readability cases |
| Native broad rendering | Geometry 3,077; spatial 57; 26 visual fixtures/426 checks; older recorded rendering 31 | Production rendering and prior regressions at the tested snapshot |
| Latest seven exports | 374 checks; 11 selected scenes; 99 native frames | Faithful bounded replay/evidence; explicitly no semantic approval |
| Review/evidence | Presentation evidence 32; final native rendered diagnostics 114; semantic validation/preservation 85 | Supplied-frame identity, source binding, sampled state, visible-stage/mask checks, bounded capture selection and negative review/repair cases |
| Generation/recovery | Local HTTP transport 61, generation 157, length 62; final reliability 204 after preservation guards | Actual HTTP payload/response behavior, exact historical replay, retries, budgets, dependency and repair preservation behavior |
| Workbench playback/UI | Playback 68; final native UI 135 after framing/model-pose guards | Continuous player integration, controls, stage mode, captions and validation UI |
| Shared speech/lecture components | 17/17 component cases; continuity 33, controls 31, recorded speech 21, caller integration 16 | Whole-utterance transport/playback, interruptions, stale data, recovery, local PCM and actual receiver/Canvas state |
| Lecture generation | Fresh generation 178, semantic flexibility 34, presentation fixtures 137, interactive quality 445, curriculum contract 55,022 | Shared lecture callers and bounded test-authored curriculum contracts; no live-generation claim |
| Debug ZIPs | Final native export 83; fresh-process replay 19 after framing/model-pose guards | Safe bounded packages, clock/geometry restoration and fresh native replay |
| Build/startup | .NET build; SDK-configured import; isolated headless and native Singleplayer/Host startup | Compiling and entering both required routes with the local relay worker |

The broad native and generation runs predate some later guard additions; targeted final reruns are listed separately in the summary. Two early workbench cases failed to compile during development, and one curriculum fixture run failed; the passing playback/UI and curriculum runs above are explicit later reruns. The mixed earlier summary files are not described as all-pass suites.

Native runs used Godot 4.5.1 Mono, .NET 8 and OpenGL compatibility through an isolated dummy Xorg display with software rendering. The harness excludes only the known unavailable Linux CEF-extension messages; unexpected script/rendering errors fail. No AI calls, microphone capture or real speaker output are enabled by the native capture harness. One shared caller test reports an ObjectDB-at-exit warning, recorded in the evidence summary.

From a checkout with the SDK and test display dependencies available, the central native suites can be reproduced with:

```sh
python3 tests/procedural_animation/run_native_checks.py \
  --godot "$LABVOLT_GODOT" \
  --dotnet-root "$LABVOLT_DOTNET_ROOT" \
  --output "$LABVOLT_TEST_OUTPUT" \
  --display 94 \
  --cases test_shared_state_native test_semantic_composition \
    test_presentation_layout test_rendering_diagnostics \
    test_presentation_evidence test_latest_recorded_rendering \
  --timeout 180
```

Use an available isolated display number. With an existing `DISPLAY`, omit `--display`. [run_native_checks.py](../tests/procedural_animation/run_native_checks.py) sets capture flags, isolated profiles, software rendering and the dummy audio driver; it writes per-case logs/images plus `results.json`. Startup instructions are in [tests/menu_startup/HANDOFF.md](../tests/menu_startup/HANDOFF.md). The repository [Animation World workflow](../.github/workflows/animation-world-repair.yml) contains the automated suite entry points; its execution status and exact implementation commit are recorded above.

### Generalization and performance limits

The composition suite includes 12 seeded variations of geometry proportions, parent rotation/scale, rates, periods, amplitudes, panel ratios and layout arrangements. It checks independent graph extrema and unchanged mathematical parameters after reflow. Historical topic fixtures and existing lecture fixtures provide wider regression coverage. These are useful tests of reusable contracts, not a statistical study of unseen natural-language topics.

Layout solving, label candidate search, frame selection and reviews are bounded offline work. The runtime renderer consumes compiled tracks rather than running an unbounded layout search every frame. Existing expression/resource/network/package limits remain in force. Recorded timings demonstrate that the selected fixtures complete within their harness budgets; they are not a broad before/after performance benchmark across GPUs, large scenes, classroom networks or Windows hardware. The implementation therefore makes no universal speed or memory reduction claim.

## Coverage of all 53 brief sections

**Verified** below means that the stated implementation has concrete tests at the bounded scope described here. **Partial** means useful engine coverage exists but the brief's full qualitative or universal outcome is not established. **Live-unverified** means the production path exists but no live provider experiment was performed. This matrix is not a statement that all final acceptance criteria have been completed.

### Sections 1–18: architecture, composition and physical state

| Brief § | Coverage | Delivered capability and remaining boundary |
| --- | --- | --- |
| 1 | Verified | Dedicated branch and four published verified implementation checkpoints; build and both startup routes tested. CI status is recorded above. No merge performed. |
| 2 | Partial | Substantial shared engine implementation and negative regressions; arbitrary educational quality is not guaranteed. |
| 3 | Live-unverified | Explicit supported Low setting, compact shared contracts and bounded recovery; live Luna Low quality/cost not measured. |
| 4 | Verified | All seven exports investigated and sanitized; actual selected sources replayed into 99 frames. Old approval is not inherited. |
| 5 | Verified within contract | Semantic subjects, assemblies, quantities, connections, graph models and stages compile to canonical engine data. |
| 6 | Partial | Large subject fitting, graph panels, progressive annotations and outer-layout checks; unrestricted composition/art quality still needs review. |
| 7 | Verified within contract | Semantic subject/stage/label budgets distinguish an assembly's necessary parts from independent annotations. |
| 8 | Verified within contract | Focus dims context, manages annotations, changes staging and supports a real camera; does not invent physics. |
| 9 | Verified at tested sizes | Enlarged UI stage and actual final-pixel checks; arbitrary smaller screens still require size-specific validation. |
| 10 | Partial | Deterministic motion-envelope layout and bounded stable placement; no globally optimal general-purpose packing proof. |
| 11 | Partial | Text, generated graph furniture, arrow/curve ink and clipping evidence; exhaustive shape intersections and 3D occlusion remain open. |
| 12 | Verified within bounds | One stable label offset across sampled motion; scoped position-track/binding repair preserves anchors and model semantics. |
| 13 | Verified within contract | Nested transforms, sockets, followers, local coordinates, upright labels, easing and physical/presentation separation. |
| 14 | Partial | Correct transformed component terminals and polarity; explicit topology checks. Arbitrary schematic correctness is not inferred from legacy drawing lines. |
| 15 | Verified within contract | Signed/diagonal/zero vectors, correct tips and progress-sensitive relationship checks; selected negative native cases included. |
| 16 | Verified within contract | Shared derived state, clocks, units metadata, graph models and mandatory actual-geometry relationships; no universal physics solver. |
| 17 | Verified | Exact historical `/4` domain bug reproduced; both domain and explicit normalized repairs independently checked. |
| 18 | Verified at tested sizes | Readable actual plot rectangles, ticks/axes/legends, curve-progress evidence and shared-state cursors; inset limits remain distinct. |

### Sections 19–35: motion, narration, normalization and repair

| Brief § | Coverage | Delivered capability and remaining boundary |
| --- | --- | --- |
| 19 | Partial | Shared curves, vectors, tangent/harmonic regression fixtures and value checks; no new independent full secant-limit or Fourier-construction proof. |
| 20 | Partial | Physical motion, camera, labels, states and staging classified separately; general causal/pedagogical usefulness still requires review. |
| 21 | Partial | Static-tail sampling, duration policy and continuous audio clocks; cannot prove all generated actions remain meaningful for the whole narration. |
| 22 | Verified within bounds | Cyclic visibility and camera movement no longer substitute for physical activity; valid static intent remains supported. |
| 23 | Verified within contract | Real measured closeups, ordered transition/reveal and overview return; inspect the target's actual geometry. |
| 24 | Partial | Existing 2D/spatial/hybrid paths retained and native-tested; automatic best representation and general depth/occlusion correctness are not proved. |
| 25 | Partial | Cleaner background, clearer arrows/polarity/typography and controlled staging; arbitrary recognizable tools, anatomy and artistic style remain unverified. |
| 26 | Verified for transport/text | Exact script/order preserved, plain explanation generation and bounded planning; no live prose-quality assessment. |
| 27 | Verified locally | Continuous utterance grouping and real decoded recorded PCM; live TTS prosody/provider behavior unverified. |
| 28 | Partial | Exact text continuity; optional complete provider alignment; otherwise timing explicitly estimated, not verified spoken-word transcription. |
| 29 | Verified within tested paths | Source/mixer clock, pause/seek/replay/rate, native inspection bounds and shared receiver lifecycle. Hardware latency is not acoustically measured. |
| 30 | Verified under fixtures | Brief/Standard/Detailed timing contracts, voice-speed-aware budgets and exact-text preservation. |
| 31 | Verified within aliases | Bounded deterministic/idempotent normalization rejects ambiguous semantics; does not silently truncate scientific content. |
| 32 | Verified within limits | Nested assemblies flatten with stable identity and correct parent-local transforms; invalid cycles/conflicts fail. |
| 33 | Verified | Atomic token-aware reserved-name repair and RC regression; ambiguous angular/time-constant intent fails. |
| 34 | Verified within scope | Exact-candidate field/ID/dependency repair, deterministic fixes first, bounded retries and full revalidation. |
| 35 | Partial | Preservation checks and negative repairs protect declared model/narration/topology; undeclared scientific intent still needs grounded review. |

### Sections 36–53: approval, reliability, generalization and acceptance

| Brief § | Coverage | Delivered capability and remaining boundary |
| --- | --- | --- |
| 36 | Verified architecture | Seven evidence layers distinguish pass/fail/pending/unavailable; imported or playable previews do not imply educational approval. |
| 37 | Partial | Source-bound receipts, required relationship/object/frame evidence and visible-stage checks; reviewers remain fallible. |
| 38 | Verified within budgets | Event/transition/state-aware bounded frame evidence and native captures; finite sampling can miss unsampled events. |
| 39 | Verified within tests | Approval bound to the selected source and evidence; stale, malformed, transport-only and unsupported approvals rejected. |
| 40 | Verified under fixtures | Bounded scene planning, prior-verified dependencies, preserved independent successes and final assembled coverage review. |
| 41 | Verified settings path | Explicit Low application and configured/requested/observed reporting; no assertion about a provider's hidden reasoning behavior. |
| 42 | Partial | Request/deadline/output budgets, exact-script shortcut and deterministic repair; live cost/speed improvement not measured. |
| 43 | Verified under fixtures | Cancellation, timeout, bounded transient/reasoning recovery, repeat-candidate rejection and useful partial previews. |
| 44 | Partial | AC and RC have independent numerical coverage; other named subjects have historical, visual or general engine regressions of differing depth. No claim that all eleven requested lessons are corrected/approved. |
| 45 | Partial | Generic contracts, seeded geometric/model variants and cross-topic fixtures; no live unseen-topic generation study. |
| 46 | Verified bounded export/replay | Sanitized source/history/timeline/evidence, safe package checks and fresh-process native replay; no approval laundering on import. |
| 47 | Verified at tested viewport | Compact captions, enlarged stage, complete validation details and explicit stage/evidence status; native UI regression included. |
| 48 | Verified under integration fixtures | Shared production lecture callers, receiver, continuity, interruption/recovery, late data and curriculum contracts exercised. |
| 49 | Partial | Bounded expressions, documents, placement, captures, requests and audio/package transport; no broad production performance or adversarial security proof. |
| 50 | Partial | Historical replay, unit/numerical/native/audio/generalization/integration phases executed; live-provider phase deliberately unexecuted. |
| 51 | Verified process | Core engine, speech and final validation changes preserved in four coherent verified checkpoints; CI status is recorded above. |
| 52 | Partial | Concrete engine acceptance subsets have tests; universal recognition, scientific completeness, natural live speech and live Luna Low reliability are not established. |
| 53 | Verified reporting / acceptance partial | This report, complete brief matrix, durable evidence summary and recoverable checkpoints distinguish confirmed results from remaining work. |

## Acceptance that still needs evidence

The most valuable next checks are new, independently reviewed generations using the actual configured Luna Low service; real-provider continuous narration with available transcript/alignment evidence; and subject-specific demonstrations whose scientific construction is checked independently. The bicycle, linocut, Fourier, derivative, flytrap and relativity historical lessons remain useful rejection/regression cases until corrected candidates pass those checks. Lunar-eclipse, tennis-topspin and pH-indicator coverage must likewise be judged by its actual test depth, not inferred from the existence of generic primitives.

No finite sample suite proves every-frame collision freedom, arbitrary 3D visibility, globally optimal layout, recognizability, or educational completeness. The engine now has stronger ways to represent intent, preserve mathematical relationships, expose evidence and reject unsupported approval. Final lesson acceptance still requires the model, narration and rendered result to agree at the level of the specific explanation.
