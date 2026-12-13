# Connect OpenAI to the animation engine

Animation World uses the existing host OpenAI connection to request compact
declarative scenes. The animation engine expands custom recipes, repeated parts,
procedural shapes and motion instructions locally, then applies the normal scene,
layout and educational validation. A custom object does not need a matching asset
in a predefined library.

The connection is implemented in
[`host_openai_client.gd`](../scripts/campus/ai/host_openai_client.gd). This is the
same connection used by the game's AI settings; there is no second animation API
key or separate backend to configure.

## Connect through the application

1. From the main menu, choose **Animation World (Debug)**. The workbench opens its
   setup page. To change an existing connection, use **OpenAI Setup** in the
   workbench header. **OpenAI Settings** is also available from the Singleplayer
   and Host Game setup screens.
2. Enter your key in **API key for this run**, then select **Connect API Key**.
   This reads the account's available model list. If the host was launched with
   `OPENAI_API_KEY` already set, the application can use that environment value.
3. Choose a **Text model** available to the account. For a first inexpensive
   animation trial, `gpt-6-luna` with **Thinking effort: Low** and **Reasoning mode:
   Standard** is supported. The engine preserves the selected model and effort;
   enabling construction does not silently select a larger model. Choose **Low**
   in the actual settings control, or use **Use with effort** in the model picker.
   Changing **Preview Thinking Effort** alone changes the comparison preview.
4. Set **Animation length per minisegment** to **Brief** for a focused first
   example. The workbench also has its own **Animation length** selector.
5. Optionally open **AI Test**, choose its **Text** tab, and select **Test
   Connection**. This sends a short real model request and checks the selected
   key/model/settings combination. **Send Prompt** lets you test your own short
   prompt. These are API calls; a successful model-list lookup alone does not
   establish generation quality.
6. Close **AI Test** and choose **Accept**. This saves the non-secret settings,
   enables the connection and returns to the workspace. If settings are already
   accepted, **Enter Animation World** opens the workspace directly.
7. Choose **Explain and animate a topic**, enter a topic or a description of a
   custom object, and select **Submit**. Use **Animate my exact narration** when
   the spoken wording must be preserved. The connection line shows the selected
   text model, reasoning setting and voice status.

The labels above come from the current
[`front_menu.gd`](../scripts/front_menu.gd),
[`openai_settings.gd`](../scripts/campus/ui/openai_settings.gd),
[`openai_test_panel.gd`](../scripts/campus/ui/openai_test_panel.gd) and
[`animation_world.gd`](../scripts/campus/ui/animation_world.gd) controls.

### Voice and image settings

Procedural asset creation uses the text model and the local renderer. An **Image
generation** model is not required to construct vector shapes or custom
assemblies. **Image analysis** can select the model used to review captured
frames; when no separate image model is selected, review uses the selected text
model if it supports images.

Spoken playback uses the existing voice settings. Configure a local voice engine
or enable **Cloud NPC speech** and select a compatible **Speech output model**.
Cloud speech is a separate API operation from scene generation. Local speech's
**Allow paid cloud speech after local engine failure** setting remains explicit.
See [Animation World](animation_world.md) for playback, import and diagnostics.

## Credential handling

The host can enter a session key in the application's masked field or provide
`OPENAI_API_KEY` in the environment before launching it. The key is sent to OpenAI
in the request authorization header. The game does not save it in
`user://host_openai.cfg`, include it in declarative animation documents, or send
it to guest players. Settings such as model, effort, enabled features and local
usage totals can be saved without the key.

**Remove connected API key** disconnects the current connection. A key supplied
through the host environment is controlled outside the game; the disconnect
operation suppresses that fallback for the current process. Restarting with the
same environment can make that key available again. A key typed into the UI
needs to be re-entered after the process exits.

## What the OpenAI request does

For the verified models in `Models.supports_document_json()`, Standard-mode
animation requests use `POST /v1/responses` with these settings:

```json
{
  "model": "gpt-6-luna",
  "input": "The bounded animation authoring or review request",
  "instructions": "Return one complete JSON object following the requested document format. Do not wrap it in Markdown.",
  "reasoning": { "effort": "low" },
  "text": { "format": { "type": "json_object" } },
  "store": false,
  "stream": false,
  "max_output_tokens": 1800
}
```

This is an illustrative wire envelope. Production prompts and output budgets
depend on the generation stage. Image review additionally supplies an image in
the Responses input. Animation stages have bounded per-request output budgets;
the general **Maximum output tokens** setting is not an unlimited scene budget.

JSON mode applies to the explanation, scene/patch generation, semantic review and
rendered review document paths. It is separate from the narrower NPC dialogue
schema rollout. Unknown model capabilities, legacy routes and unsupported modes
keep their compatible prompt path. Ordinary dialogue is not forced into JSON
mode by this change.

OpenAI's [Structured Outputs guide](https://developers.openai.com/api/docs/guides/structured-outputs)
documents `text.format` for Responses and the explicit JSON instruction required
by JSON mode. JSON mode constrains syntax; it does **not** establish adherence to
the engine's grammar, accurate science, sensible geometry or visual quality.
Those checks remain in the local compiler and the existing review pipeline.
The evolving recipe, parameter and shared-model dictionaries therefore use JSON
mode with local validation, rather than claiming a restrictive static API schema
describes every possible custom asset.

The [Responses API reference](https://developers.openai.com/api/reference/resources/responses/methods/create)
documents the request fields. The
[reasoning guide](https://developers.openai.com/api/docs/guides/reasoning)
explains that `max_output_tokens` includes reasoning tokens as well as visible
output. Low reasoning can reduce work, but neither this setting nor the compiler
guarantees a fixed live latency or a particular model's factual accuracy.

### Complete documents and bounded recovery

Only a complete response reaches the document consumer. Provider refusals,
incomplete output and malformed response envelopes fail explicitly. Token-limited
partials remain diagnostics and are not admitted as a playable document.
Intermediate commentary is excluded when the provider returns a distinct final
answer, so commentary cannot corrupt otherwise valid JSON.

A specific pre-generation rejection of `text.format` permits one compatibility
retry without that format, and the client remembers the incompatibility for that
model during the process. Both attempts remain in request accounting. A refusal,
malformed completion or unrelated HTTP error does not trigger that format retry.
Generation has its own existing bounded repair/recovery policy; a repair must
still pass the scene and educational checks.

## Check the live result

A useful first prompt is an explicitly invented instrument whose parts are
described in the request:

> Explain an invented desk instrument with a wooden sound box, seven unequal
> metal tines held under a bridge, two rows of retaining pins, and a pick. Show a
> tine being plucked, then show its displacement beside a graph driven by the
> same illustrative vibration. Keep the box and bridge attached, and reveal only
> the labels needed for each step. Describe this as an invented instrument.

Inspect the animation at several times and after seeking or replaying. Check
that parts stay attached, repeated detail changes consistently, labels remain
readable and any graph agrees with the moving object. Try changing the number of
tines or the dimensions to check that the model can specify a new recipe rather
than depending on a named asset.

For an obscure real instrument, supply reliable facts about its defining parts
and operation. For a circuit, supply the actual topology and governing model or
data. The construction engine performs visual and motion work from that
description; it does not obtain unknown historical facts from a name or solve an
arbitrary circuit automatically.

Use **Validation details** to inspect admission results and **Export Full Debug
Package** to retain the actual prompt/reply, candidate history, scene and frame
evidence. Review provider-reported request usage and latency before treating a
particular model/settings combination as a speed or cost improvement. A rendered
preview is distinct from an explanation that has passed all educational checks.

## Reproduce the transport regression

Use the repository's pinned Godot 4.5.1 Mono runtime and .NET 8 setup:

```bash
python3 tests/campus/ai/run_character_http_tests.py \
  --only-animation \
  --godot /absolute/path/to/Godot_v4.5.1-stable_mono_linux.x86_64 \
  --output /absolute/path/to/animation-api-evidence
```

Set `DOTNET_ROOT` to the matching .NET installation when required by the local
runtime. The runner starts an isolated loopback provider, removes
`OPENAI_API_KEY` from the Godot child's environment and uses disposable user data.
It records request bodies without authorization headers.

`test_animation_document_transport.gd` checks actual HTTP serialization for the
three text document purposes and image-bearing review, preservation of the
selected model and Low effort, complete JSON delivery, refusal and incomplete
handling, malformed response shapes, compatibility retry accounting, ordinary
dialogue separation, and absence of keys from settings/diagnostics. Native
validation of this change passed **61 checks across 15 loopback HTTP requests**.
Existing host client, usage evaluation, text streaming, background request and
model catalog regressions also passed.

These provider replies and token counts are authored test fixtures. No live
OpenAI credential was available in the implementation environment, so this
result establishes protocol and integration behavior, not live model animation
quality, live token cost or internet generation latency. Use the application
steps above for that acceptance check with the intended account and model.
