# Animation length, clarity, and visible particles — verification

Verified on 2026-12-06 with Godot **4.5.1 Mono**, .NET **8**, isolated user
profiles, and Linux native OpenGL rendering through a dummy Xorg display.
The startup relay used the repository's actual Worker/DurableObject with
**Wrangler 4.50.0**. No real API credential, paid AI request, or paid TTS was used.

The particle correction was preserved in checkpoint
[`6a2d9cb9`](https://github.com/Hi62384/LabVolt_Practice_Simulator/commit/6a2d9cb9).
Its [GitHub verification run](https://github.com/Hi62384/LabVolt_Practice_Simulator/actions/runs/47712158022)
completed successfully. The results below also cover local verification of the
accompanying length, settings, lecture planning, and rendered-review changes.
Raw profiles, full reports, and bulk logs are not included here.

## Results

| Area | Verified result |
| --- | --- |
| Animation World transport | PASS, 38 checks in the final targeted rerun |
| Generation | PASS, 147 checks |
| Length policy and bounded generation work | PASS, 62 checks over actual loopback HTTP |
| Playback | PASS, 60 checks |
| Workbench UI | PASS, 117 headless checks and 127 native checks |
| Reliability and repair | PASS, 171 checks |
| Host settings/client | PASS: legacy default, persistence, invalid value rejection, setup rollback, and existing HTTP fixture checks |
| OpenAI settings/model picker | PASS after asset import, with no unexpected resource or script errors |
| Fresh lecture presentation generation | PASS, 178 checks in both headless and native runs |
| Segment planning, curriculum contract, semantic flexibility | All PASS; curriculum contract 54,711 checks and semantic flexibility 34 checks |
| Shared presentation regressions | All PASS: `test_educational_slide`, `test_generated_presentation_fixtures`, `test_interactive_presentation_quality`, `test_educational_digital_examples`, `test_acceptance_electron_sequences`, and `test_acceptance_measurement_sequences` |
| Native geometry and grouped particles | PASS, 3,059 checks |
| Recorded AC review and rendering diagnostics | PASS, 98 native checks using the final first-reference visibility guidance |
| Required menu startup | PASS: both Singleplayer and Host Game Play routes with the real local relay; no unexpected errors |

The original combined Animation World run was **not entirely green**: its
transport test still expected the older 4,200/3,200-token explanation limits.
The assertion now checks the Brief limits of 3,200/2,400, and the separate
`transport-length-final` run passed all 38 checks. Other suites in the combined
run passed. An earlier changed-narration review-cache assertion also failed;
the final fresh-presentation runs passed all 178 checks. Initial UI/model-picker
runs before asset import had missing icon resources; the clean reruns above
supersede those results.

The runners report the three exact errors for the repository's Windows-only
CEF extension separately on Linux. Final passing runs had no other unexpected
engine or script errors. After the final visibility-guidance change, length
checks passed again (62) and fresh lecture generation passed again (178).

## Measured generation request counts

`tests/animation_world/test_length.gd` compares diagnostic counts with the
fixture server's actual received HTTP requests. The provider responses and
review decisions are authored fixtures; these counts exclude speech synthesis.

| Fixture path | Actual generation requests | Outcome |
| --- | ---: | --- |
| Complete one-scene Brief, Standard, or Detailed topic | 3 each | Explanation, composition, independent review |
| Exact submitted narration | 2 | Composition and review; narration preserved even above the Brief target |
| Overlong explanation corrected once | 4 | Text repair occurs before geometry generation |
| Persistently overlong explanation | 2 | Stops without purchasing geometry |
| Invalid short plan or several short scenes consolidated | 3 each | Complete narration, objectives, relationships, and shared model retained |
| Consolidation would exceed required-metadata limits | 6 | Original two scenes retained and assembled coverage reviewed |
| Narration accuracy correction | 6 | One bounded text correction followed by fresh composition and review |
| Provider outage during narration correction | 4 | Stops; later scene remains explicitly unattempted |

These results establish bounded request behavior and preservation of required
content. They are **not a fresh live-model quality, dollar-cost, or latency
benchmark**. Actual model usage, retries, voice synthesis, and billing vary.

## Recorded AC rendering evidence

The missing particles were a draw-order defect: a foreground group had layer 4,
but its children defaulted to layer 0 and drew behind the opaque wire cutaway
at layer 2. The corrected group-layer behavior produced visible particles in
the actual native renderer. In the isolated before/after comparison, each of
the six circle centers went from **0 to 80 cyan pixels**. The checked-in native
regression requires visible cyan ink for every particle.

The sanitized `tests/animation_world/ac_review_recorded.json` fixture replays
three recorded scenes through the real renderer and review boundary. The final
run produced the following `recorded-ac-review-transport.json` measurements:

| Scene | Frames | Encoded prompt characters | JPEG bytes |
| --- | ---: | ---: | ---: |
| AC scene 1 | 8 | 14,419 | 250,496 |
| AC scene 2 | 8 | 15,091 | 256,386 |
| AC scene 3 | 8 | 17,812 | 195,829 |

All three prompts fit the 22,000-character encoded budget and all contact
sheets fit the 262,144-byte image limit. There were **zero text-only fallbacks**.
An in-process receiver verified actual image decoding and the frame map; it
did not make an AI call or provide a scientific approval.

The old source's fade timing is **not certified as corrected**. Its first scene
still refers to dots before its authored fade has made them clearly visible.
The renderer correction fixes occlusion; fresh authoring and review guidance
requires visibility at first reference. Replay evidence does not establish
that a future model will always follow that instruction or that every claim
and timing choice in the historical narration is correct.

## Reproduce

Run from the repository root after building with .NET 8 and completing the
Godot Mono asset import. Use fresh output directories and remove real API/voice
overrides from the test environment. `LABVOLT_TEST_GODOT` below is the matching
Mono executable; `LABVOLT_TEST_OUT` is a disposable output directory.

```sh
export DOTNET_ROOT=/path/to/dotnet
export PATH="$DOTNET_ROOT:$PATH"
LABVOLT_TEST_GODOT=/path/to/Godot_v4.5.1-stable_mono_linux.x86_64
LABVOLT_TEST_OUT="$(mktemp -d)"
unset OPENAI_API_KEY LABVOLT_TEST_OPENAI_TLS LABVOLT_SPEECH_PROVIDER

python3 tests/animation_world/run_tests.py \
  --godot "$LABVOLT_TEST_GODOT" --dotnet-root "$DOTNET_ROOT" \
  --output "$LABVOLT_TEST_OUT/animation-world"

python3 tests/animation_world/run_tests.py \
  --godot "$LABVOLT_TEST_GODOT" --dotnet-root "$DOTNET_ROOT" \
  --output "$LABVOLT_TEST_OUT/native-ui" --only ui --native --xorg-display 120

python3 tests/campus/academics/run_voice_pipeline_tests.py \
  --godot "$LABVOLT_TEST_GODOT" --logs "$LABVOLT_TEST_OUT/lectures" \
  --cases test_fresh_presentation_generation test_segment_minisegment_plan \
  test_curriculum_generation_contract test_generated_semantic_flexibility \
  test_educational_slide test_generated_presentation_fixtures \
  test_interactive_presentation_quality test_educational_digital_examples \
  test_acceptance_electron_sequences test_acceptance_measurement_sequences

python3 tests/procedural_animation/run_native_checks.py \
  --godot "$LABVOLT_TEST_GODOT" --dotnet-root "$DOTNET_ROOT" \
  --output "$LABVOLT_TEST_OUT/native-renderer" --display 121 \
  --cases test_geometry_v2 test_rendering_diagnostics

npm install --prefix "$LABVOLT_TEST_OUT/relay-tools" wrangler@4.50.0 --no-audit --no-fund
python3 tests/menu_startup/run_menu_routes.py \
  --godot "$LABVOLT_TEST_GODOT" --dotnet-root "$DOTNET_ROOT" \
  --wrangler "$LABVOLT_TEST_OUT/relay-tools/node_modules/wrangler/bin/wrangler.js" \
  --output "$LABVOLT_TEST_OUT/menu" --timeout 120
```

Choose unused display numbers. The native runners require a working display
or Xorg with the dummy-driver configuration at `/etc/X11/xorg.conf`; omit the
display-starting option when using an existing `DISPLAY`. The native review
runner writes the AC transport JSON and three contact sheets for inspection.

For the two focused settings checks, run
`tests/campus/ai/openai_fixture_server.py` in a separate terminal with
`LABVOLT_OPENAI_FIXTURE_PORT` set to an unused port. Run Godot headless with
`--script res://tests/campus/ai/test_host_openai_client.gd`, supplying that same
port, then run `test_openai_model_picker.gd`. Give each process fresh
`XDG_DATA_HOME`, `APPDATA`, and `LOCALAPPDATA` directories, and stop the local
fixture server afterwards. No live service is required.
