extends Control
## A host-local workbench for the same authored presentations used in lessons.
## It never starts a class or changes the current course or its saved marks.
signal closed

const MenuTheme = preload("res://scripts/ui/design_system/theme.gd")
const T = preload("res://scripts/ui/design_system/tokens.gd")
const Widgets = preload("res://scripts/ui/design_system/widgets.gd")
const Settings = preload("res://scripts/campus/ui/openai_settings.gd")
const Generation = preload("res://scripts/campus/academics/animation_world_generation.gd")
const GenerationJob = preload("res://scripts/campus/academics/animation_world_generation_job.gd")
const Playback = preload("res://scripts/campus/academics/animation_world_playback.gd")
const Renderer = preload("res://scripts/campus/academics/educational_slide_renderer.gd")
const DebugLog = preload("res://scripts/campus/academics/classroom_debug_log.gd")
const LocalSpeech = preload("res://scripts/campus/academics/kokoro_speech_provider.gd")
const REPORT_FOLDER := "user://animation_world_debug"
const MAX_EVENTS := 240
const AC_EXAMPLE := "In AC, voltage can reverse polarity and current can reverse direction. On a graph of current against time, the positive and negative portions indicate opposite current directions. One instantaneous reading describes only that moment, not the whole cycle."

var game: Node
var client: Node
var playback: Node
var setup_page: VBoxContainer
var settings_host: VBoxContainer
var workspace: BoxContainer
var input_panel: PanelContainer
var input_field: TextEdit
var mode_choice: OptionButton
var mode_hint: Label
var character_count: Label
var speed: SpinBox
var submit_button: Button
var stop_button: Button
var pause_button: Button
var replay_button: Button
var seek_slider: HSlider
var beat_ticks: Control
var seek_label: Label
var navigation_buttons: Array[Button]=[]
var _scrubbing:=false
var setup_button: Button
var status_label: Label
var connection_label: Label
var tabs: TabContainer
var preview: Control
var renderer: Control
var empty_preview: Label
var subtitle: Label
var subtitle_scroll: ScrollContainer
var report_view: TextEdit
var report_notice: Label
var export_notice: Label
var _generation_serial := 0
var _report_serial := 0
var _generation_job: Node
var _generating := false
var _closing := false
var _built := false
var _started_ms := 0
var _run_input := ""
var _run_mode := "segment"
var _run_speed := .85
var _run_status := "idle"
var _result: Dictionary = {}
var _review_images: Array = []
var _progress_requests: Dictionary = {}
var _events: Array[Dictionary] = []
var _history: Array[Dictionary] = []
var _settings_snapshot: Dictionary = {}
var _example_buttons: Array[Button] = []
var _example_button: Button
var _example_job: Node
var _example_pending := false
var _example_serial := 0
var _last_example := ""
var preview_warning: Label
var progress_panel: MarginContainer
var progress_title: Label
var progress_elapsed: Label
var progress_body: RichTextLabel
var progress_spinner: ProgressBar
var _progress_timer: Timer
var _progress_narration := ""
var _progress_draft: Dictionary = {}
var _progress_history: Array[String] = []
var _progress_errors: Array[String] = []
var _progress_repairs: Array[String] = []
var _progress_started := 0
var _awaiting_first_voice := false

func build(owner: Node) -> void:
	if _built: return
	_built = true
	game = owner
	client = game.host_openai
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = MenuTheme.create()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color("0b1d29")
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 18)
	add_child(margin)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 10)
	margin.add_child(shell)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	shell.add_child(header)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(heading)
	_label(heading, "Animation World", 28)
	_label(heading, "DEBUG  /  Turn an explanation into a narrated animation", 13, T.ACCENT)
	setup_button = _button(header, "OpenAI Setup", "settings", show_setup)
	_button(header, "Back to Menu", "back", _close)
	connection_label = _label(shell, "", 13, T.MUTED)
	setup_page = VBoxContainer.new()
	setup_page.size_flags_vertical = SIZE_EXPAND_FILL
	shell.add_child(setup_page)
	_build_setup()
	workspace = BoxContainer.new()
	workspace.add_theme_constant_override("separation", 12)
	workspace.size_flags_vertical = SIZE_EXPAND_FILL
	shell.add_child(workspace)
	_build_input()
	_build_output()
	status_label = _label(shell, "Set up your connection, then enter Animation World.", 14, T.ACCENT)
	status_label.max_lines_visible = 3
	playback = Playback.new()
	playback.name = "AnimationWorldPlayback"
	add_child(playback)
	playback.configure(client)
	playback.slide_changed.connect(_show_slide)
	playback.subtitle_changed.connect(_set_subtitle)
	playback.status_changed.connect(_notice)
	playback.state_changed.connect(_playback_state_changed)
	playback.diagnostic.connect(_record_event)
	playback.timeline_changed.connect(_update_timeline)
	speed.value_changed.connect(func(value: float): playback.set_speed(value))
	playback.finished.connect(func(): _run_status = "completed_unvalidated" if _result.get("playable_preview", false) else "completed"; _refresh_controls())
	resized.connect(_reflow)
	workspace.hide()
	_reflow()
	_refresh_controls()

func _build_setup() -> void:
	var intro := _label(setup_page, "Use your existing OpenAI connection and voice settings.", 18)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(setup_page, "Accept saves your selections and opens the workspace. If already configured, use Enter Animation World.", 14, T.MUTED)
	var panel := _panel(setup_page)
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	panel.add_child(scroll)
	settings_host = VBoxContainer.new()
	settings_host.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(settings_host)
	var settings := Settings.new()
	settings_host.add_child(settings)
	settings.build(game, _notice, show_workspace)
	var footer := HBoxContainer.new()
	setup_page.add_child(footer)
	_button(footer, "Enter Animation World", "play", show_workspace, true)

func _build_input() -> void:
	input_panel = _panel(workspace)
	input_panel.custom_minimum_size.x = 340
	var input_shell := VBoxContainer.new()
	input_shell.add_theme_constant_override("separation", 10)
	input_panel.add_child(input_shell)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	input_shell.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)
	_label(column, "What should it animate?", 20)
	mode_choice = OptionButton.new()
	mode_choice.name = "InputMode"
	mode_choice.add_item("Animate my exact narration")
	mode_choice.set_item_metadata(0, "segment")
	mode_choice.add_item("Explain and animate a topic")
	mode_choice.set_item_metadata(1, "topic")
	mode_choice.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_child(mode_choice)
	mode_hint = _label(column, "", 14, T.MUTED)
	mode_choice.item_selected.connect(func(_index: int): _update_mode())
	input_field = TextEdit.new()
	input_field.name = "AnimationInput"
	input_field.custom_minimum_size = Vector2(0, 220)
	input_field.size_flags_vertical = SIZE_EXPAND_FILL
	input_field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	input_field.add_theme_font_size_override("font_size", 16)
	column.add_child(input_field)
	input_field.text_changed.connect(_input_changed)
	character_count = _label(column, "0 / %d characters" % Generation.MAX_INPUT_CHARS, 12, T.MUTED)
	var examples := HFlowContainer.new()
	column.add_child(examples)
	_example_buttons.append(_button(examples, "AC example", "course", func():
		if _generating or _example_pending or _closing: return
		mode_choice.select(0); _update_mode(); input_field.text = AC_EXAMPLE; _input_changed()))
	_example_button = _button(examples, "Any-topic example", "play", _request_example)
	_example_button.name = "RandomAnimationExample"
	_example_buttons.append(_example_button)
	var voice_row := HBoxContainer.new()
	column.add_child(voice_row)
	var speed_label := _label(voice_row, "Voice speed", 14)
	speed_label.size_flags_horizontal = SIZE_EXPAND_FILL
	speed = SpinBox.new()
	speed.name = "VoiceSpeed"
	speed.min_value = .65
	speed.max_value = 1.2
	speed.step = .05
	speed.value = .85
	speed.suffix = "×"
	speed.custom_minimum_size.x = 100
	voice_row.add_child(speed)
	_label(column, "0.85× is a little slower. Speech and animation stay together.", 12, T.MUTED)
	var actions := HBoxContainer.new()
	# Keep the primary and cancellation controls reachable at every scroll position.
	input_shell.add_child(actions)
	submit_button = _button(actions, "Submit", "play", submit, true)
	submit_button.name = "SubmitAnimation"
	submit_button.size_flags_horizontal = SIZE_EXPAND_FILL
	stop_button = _button(actions, "Stop", "close", stop)
	stop_button.name = "StopAnimation"
	_update_mode()

func _build_output() -> void:
	var output := _panel(workspace)
	output.size_flags_horizontal = SIZE_EXPAND_FILL
	output.size_flags_vertical = SIZE_EXPAND_FILL
	tabs = TabContainer.new()
	tabs.size_flags_horizontal = SIZE_EXPAND_FILL
	tabs.size_flags_vertical = SIZE_EXPAND_FILL
	output.add_child(tabs)
	var animation := VBoxContainer.new()
	animation.name = "Animation"
	animation.add_theme_constant_override("separation", 10)
	tabs.add_child(animation)
	preview_warning = _label(animation, "", 14, Color("ffc671"))
	preview_warning.name = "UnvalidatedPreviewWarning"
	preview_warning.max_lines_visible = 2
	preview_warning.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	preview_warning.hide()
	preview = Control.new()
	preview.name = "AnimationPreview"
	preview.clip_contents = true
	preview.size_flags_vertical = SIZE_EXPAND_FILL
	preview.custom_minimum_size.y = 160
	animation.add_child(preview)
	renderer = Renderer.new()
	preview.add_child(renderer)
	renderer.hide()
	empty_preview = _label(preview, "Your animation will appear here.\n\nWrite a segment or describe any topic, then select Submit.", 18, T.MUTED)
	empty_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_preview.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty_preview.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_progress_panel()
	preview.resized.connect(_layout_preview)
	var subtitle_panel := _panel(animation)
	subtitle_panel.custom_minimum_size.y = 96
	subtitle_panel.add_theme_stylebox_override("panel", T.surface(Color("102735"), Color("365465"), 12))
	subtitle_scroll = ScrollContainer.new()
	subtitle_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	subtitle_panel.add_child(subtitle_scroll)
	subtitle = _label(subtitle_scroll, "Narration appears here when playback starts.", 16)
	subtitle.name = "NarrationSubtitle"
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var timeline_row := HBoxContainer.new()
	animation.add_child(timeline_row)
	seek_slider = HSlider.new()
	seek_slider.name = "AnimationTimeline"
	seek_slider.size_flags_horizontal = SIZE_EXPAND_FILL
	seek_slider.step = .01
	seek_slider.editable = false
	seek_slider.drag_started.connect(func(): _scrubbing = true)
	seek_slider.drag_ended.connect(func(changed: bool):
		_scrubbing = false
		if changed: playback.seek(seek_slider.value))
	seek_slider.value_changed.connect(func(value: float):
		if not _scrubbing and seek_slider.editable: playback.seek(value))
	timeline_row.add_child(seek_slider)
	beat_ticks=Control.new()
	beat_ticks.mouse_filter=Control.MOUSE_FILTER_IGNORE
	seek_slider.add_child(beat_ticks)
	beat_ticks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	beat_ticks.draw.connect(_draw_beat_ticks)
	seek_label = _label(timeline_row, "0:00 / 0:00", 13, T.MUTED)
	seek_label.size_flags_horizontal = SIZE_SHRINK_END
	seek_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var controls := HFlowContainer.new()
	animation.add_child(controls)
	pause_button = _button(controls, "Pause", "play", _toggle_pause)
	pause_button.name = "PauseAnimation"
	replay_button = _button(controls, "Replay", "refresh", replay)
	replay_button.name = "ReplayAnimation"
	navigation_buttons.append(_button(controls, "Prev beat", "play", func(): playback.skip_beat(-1)))
	var frame_back:=_button(controls, "−1f", "play", func(): playback.step_frame(-1))
	frame_back.tooltip_text="Previous frame (pause)"
	navigation_buttons.append(frame_back)
	navigation_buttons.append(_button(controls, "-5s", "play", func(): playback.skip_seconds(-5.)))
	navigation_buttons.append(_button(controls, "+5s", "play", func(): playback.skip_seconds(5.)))
	var frame_next:=_button(controls, "+1f", "play", func(): playback.step_frame(1))
	frame_next.tooltip_text="Next frame (pause)"
	navigation_buttons.append(frame_next)
	navigation_buttons.append(_button(controls, "Next beat", "play", func(): playback.skip_beat(1)))
	_button(controls, "Debug report", "inventory", func(): tabs.current_tab = 1)
	var report_page := VBoxContainer.new()
	report_page.name = "Debug report"
	report_page.add_theme_constant_override("separation", 8)
	tabs.add_child(report_page)
	report_notice = _label(report_page, "A snapshot of this run. Refresh to update it; selecting text will not reset the view.", 13, T.MUTED)
	var report_actions := HFlowContainer.new()
	report_page.add_child(report_actions)
	_button(report_actions, "Refresh", "refresh", refresh_report)
	_button(report_actions, "Copy report", "inventory", _copy_report)
	_button(report_actions, "Export report", "inventory", _export_pressed)
	_button(report_actions, "Open folder", "inventory", _open_report_folder)
	report_view = TextEdit.new()
	report_view.name = "DebugReportText"
	report_view.editable = false
	report_view.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	report_view.size_flags_vertical = SIZE_EXPAND_FILL
	report_view.add_theme_font_size_override("font_size", 13)
	report_page.add_child(report_view)
	export_notice = _label(report_page, "", 12, T.MUTED)
	tabs.tab_changed.connect(func(index: int):
		if index == 1: refresh_report())

func show_workspace() -> void:
	if not _built or _closing: return
	setup_page.hide()
	workspace.show()
	_refresh_controls()
	_reflow()
	_notice("Ready. Submit your narration or a topic to generate a fresh animation." if _connected() else "Connect and accept your OpenAI settings before submitting.")
	input_field.grab_focus.call_deferred()

func show_setup() -> void:
	if not _built or _closing: return
	if _example_pending: _cancel_example()
	if _generating or str(playback.state) in ["preparing", "playing", "paused"]: stop()
	workspace.hide()
	setup_page.show()
	# Reopen with the actual current configuration; preserve the input and report.
	for child in settings_host.get_children():
		settings_host.remove_child(child)
		child.queue_free()
	var settings := Settings.new()
	settings_host.add_child(settings)
	settings.build(game, _notice, show_workspace)
	_notice("Accept your settings to return to Animation World.")

func _connected() -> bool:
	return is_instance_valid(client) and client.host_allowed() and client.configured() and client.enabled

func _update_mode() -> void:
	var exact := mode_choice.selected == 0
	mode_hint.text = "Paste what the voice should say. The animation will explain your exact words." if exact else "Describe anything you want explained. It will write the narration and animate it."
	if is_instance_valid(input_field):
		input_field.placeholder_text = AC_EXAMPLE if exact else "For example: Explain how a seed becomes a sunflower, with roots growing and leaves opening toward the light."

func _input_changed() -> void:
	var length := input_field.text.length()
	character_count.text = "%d / %d characters" % [length, Generation.MAX_INPUT_CHARS]
	character_count.modulate = T.ERROR if length > Generation.MAX_INPUT_CHARS else Color.WHITE
	_refresh_controls()

func _refresh_controls() -> void:
	if not is_instance_valid(submit_button) or not is_instance_valid(playback): return
	var valid_input := not input_field.text.strip_edges().is_empty() and input_field.text.length() <= Generation.MAX_INPUT_CHARS
	var busy := _generating or _example_pending
	submit_button.disabled = busy or not _connected() or not valid_input
	submit_button.text = "Generating…" if _generating else "Submit"
	var state := str(playback.state)
	stop_button.disabled = not busy and state not in ["preparing", "playing", "paused"]
	pause_button.disabled = _generating or state not in ["playing", "paused"]
	pause_button.text = "Resume" if state == "paused" else "Pause"
	replay_button.disabled = busy or not _playable()
	mode_choice.disabled = busy
	input_field.editable = not busy
	for example: Button in _example_buttons: example.disabled = busy
	_example_button.disabled = busy or not _connected() or state in ["preparing", "playing", "paused"]
	_example_button.text = "Creating example…" if _example_pending else "Any-topic example"
	speed.editable = not busy
	seek_slider.editable = not busy and playback.timeline_duration() > 0. and state in ["playing", "paused", "completed", "canceled"]
	for button in navigation_buttons: button.disabled = not seek_slider.editable
	var voice_status := "Kokoro (local)" if LocalSpeech.selected() else str(client.tts_model) if client.tts_enabled else "Cloud speech disabled"
	connection_label.text = "OpenAI · %s   |   Text: %s   |   Voice: %s" % ["Connected" if _connected() else "Setup needed", str(client.model), voice_status]

func _request_example() -> void:
	if _generating or _example_pending or _closing or not _connected(): return
	if str(playback.state) in ["preparing", "playing", "paused"]: return
	_example_pending = true
	_example_serial += 1
	var serial := _example_serial
	_example_job = GenerationJob.new()
	client.add_child(_example_job)
	_example_job.completed.connect(_example_finished.bind(serial))
	_notice("Asking the selected AI model for a fresh animation topic…")
	_refresh_controls()
	_example_job.start(client, _last_example if not _last_example.is_empty() else input_field.text, "example", self)

func _example_finished(result: Dictionary, serial: int) -> void:
	if _closing or serial != _example_serial or not _example_pending: return
	_example_job = null
	_example_pending = false
	if result.get("ok", false):
		_last_example = str(result.example)
		mode_choice.select(1)
		_update_mode()
		input_field.text = _last_example
		_input_changed()
		_notice("New AI-generated example ready. Edit it or press Submit to animate it.")
	else:
		_notice(str(result.get("error", "Could not generate an example. Try again.")))
	_refresh_controls()

func _cancel_example() -> void:
	_example_serial += 1
	if is_instance_valid(_example_job): _example_job.cancel()
	_example_job = null
	_example_pending = false

func submit() -> void:
	if _generating or _example_pending or _closing: return
	var value := input_field.text.strip_edges()
	if value.is_empty(): _notice("Write an explanation or a topic first."); return
	if input_field.text.length() > Generation.MAX_INPUT_CHARS:
		_notice("Keep this test to %d characters or fewer. Your text has not been shortened." % Generation.MAX_INPUT_CHARS)
		return
	if not _connected(): _notice("Open OpenAI Setup, connect your key, and accept the settings first."); return
	if not _result.is_empty() or not _events.is_empty():
		_history.append(report_snapshot())
		if _history.size() > 3: _history.pop_front()
	_generation_serial += 1
	var serial := _generation_serial
	_report_serial = serial
	_scrubbing = false
	playback.reset_for_generation()
	_result = {}
	_review_images.clear()
	_progress_requests.clear()
	preview_warning.text = ""
	preview_warning.tooltip_text = ""
	preview_warning.hide()
	_events.clear()
	_started_ms = Time.get_ticks_msec()
	_run_input = value
	_run_mode = str(mode_choice.get_selected_metadata())
	_run_speed = float(speed.value)
	_run_status = "generating"
	_settings_snapshot = {"text_model": client.model, "reasoning_effort": client.reasoning_effort, "reasoning_mode": client.reasoning_mode, "tts_model": client.tts_model, "tts_enabled": client.tts_enabled, "voice_speed": _run_speed}
	_generating = true
	_awaiting_first_voice = false
	_begin_progress()
	_set_subtitle("Preparing a fresh animation. Follow its progress above.")
	tabs.current_tab = 0
	_record_event("submitted", {"mode": _run_mode, "input_characters": value.length(), "voice_speed": _run_speed})
	_notice("Generating your animation…")
	_refresh_controls()
	_generation_job = GenerationJob.new()
	client.add_child(_generation_job)
	_generation_job.progress.connect(_generation_progress.bind(serial))
	_generation_job.completed.connect(_generation_finished.bind(serial))
	_generation_job.start(client, value, _run_mode, self)

func _generation_progress(message: String, details: Dictionary, serial: int) -> void:
	if _closing or serial != _generation_serial: return
	_notice(message)
	_record_event("generation_progress", {"message": message, "details": details})
	_update_progress(message, details)

func _generation_finished(result: Dictionary, serial: int) -> void:
	if _closing or not is_inside_tree(): return
	if serial != _generation_serial:
		_retain_canceled_result(serial, result)
		return
	_generation_job = null
	_generating = false
	_review_images = result.get("review_images", [])
	result.erase("review_images")
	_result = result
	_record_event("generation_finished", {"ok": result.get("ok", false), "playable_preview": result.get("playable_preview", false), "elapsed_ms": Time.get_ticks_msec() - _started_ms, "error": result.get("error", "")})
	if not _playable():
		_run_status = "failed"
		_progress_errors.clear()
		for error in result.get("errors", []): _progress_errors.append(str(DebugLog.safe(error)))
		if _progress_errors.is_empty(): _progress_errors.append(str(DebugLog.safe(result.get("error", "Animation generation failed."))))
		_finish_progress("Animation needs another attempt")
		_set_subtitle("Generation failed. The reason is shown above; the Debug report has the full record.")
		_notice(_progress_errors[0])
		_refresh_controls()
		return
	if result.get("playable_preview", false):
		var warning := _preview_warning_content(result)
		preview_warning.text = warning.text
		preview_warning.tooltip_text = warning.reason
		preview_warning.show()
		_record_event("unvalidated_preview_selected", {"reason": warning.reason, "preview_only": true})
	_start_playback()

## Show the real rejection on the preview itself, not only on hover or in
## a separate tab. Keep the banner compact and the complete reasons available
## in the tooltip and unchanged debug report.
static func _preview_warning_content(result: Dictionary) -> Dictionary:
	var reasons: Array[String] = []
	var spaces := RegEx.create_from_string("\\s+")
	for error in result.get("errors", []):
		var reason := spaces.sub(str(DebugLog.safe(error)), " ", true).strip_edges()
		if not reason.is_empty() and reason not in reasons:
			reasons.append(reason)
	if reasons.is_empty():
		var fallback := spaces.sub(str(DebugLog.safe(result.get("error", ""))), " ", true).strip_edges()
		reasons.append(fallback if not fallback.is_empty() else "Validation did not finish.")
	var headline := reasons[0]
	if headline.length() > 150:
		headline = headline.left(147) + "…"
	var prefix := "Incomplete, unvalidated preview — " if result.get("partial_preview", false) else "Unvalidated preview — "
	return {"text": prefix + headline, "reason": "; ".join(reasons)}

func _playable() -> bool:
	return bool(_result.get("ok", false)) or (bool(_result.get("playable_preview", false)) and not _result.get("preview_items", []).is_empty())

func _retain_canceled_result(serial: int, result: Dictionary) -> void:
	# Cancellation revokes playback, not the evidence from the in-flight request.
	# A late response may update only its own current/history report, never a new run.
	var canceled := result.duplicate(true)
	canceled.erase("review_images")
	canceled.ok = false
	canceled.cancelled = true
	canceled.minisegments = []
	canceled.erase("preview_items")
	canceled.erase("playable_preview")
	if serial == _report_serial:
		_result = canceled
		_record_event("canceled_generation_finished", {"run_serial": serial, "diagnostics_retained": true})
		_refresh_controls()
		return
	for previous: Dictionary in _history:
		if int(previous.get("ui_run_serial", -1)) == serial:
			previous.generation = DebugLog.safe(canceled)
			return

func _start_playback() -> void:
	_run_speed = float(speed.value)
	_run_status = "preparing"
	_awaiting_first_voice = true
	_progress_started = Time.get_ticks_msec() if not progress_panel.visible else _progress_started
	empty_preview.hide()
	renderer.hide()
	progress_panel.show()
	progress_spinner.show()
	_progress_timer.start()
	_progress_errors.clear()
	if _result.get("playable_preview", false):
		for error in _result.get("errors", []): _progress_errors.append(str(error))
	_progress_narration = str(_result.get("narration", _progress_narration))
	_update_progress("Preparing narration audio", {"phase": "voice"})
	var items: Array = _result.get("preview_items", []) if _result.get("playable_preview", false) else _result.get("minisegments", [])
	if not playback.start(items, _run_speed):
		_run_status = "failed"
		_awaiting_first_voice = false
		_progress_errors.assign([status_label.text])
		_finish_progress("Playback could not start")
		_notice("The prepared animation could not start. See the debug report.")
	_refresh_controls()

func replay() -> void:
	if _generating or _example_pending or _closing or not _playable(): return
	_record_event("replay", {"speed": float(speed.value)})
	tabs.current_tab = 0
	playback.set_speed(float(speed.value))
	if not playback.replay_prepared(): _start_playback()

func stop() -> void:
	if _example_pending:
		_cancel_example()
		_notice("Example request stopped. Your input is unchanged.")
		_refresh_controls()
		return
	_generation_serial += 1
	if is_instance_valid(_generation_job): _generation_job.cancel()
	var was_generating := _generating
	var was_waiting := _awaiting_first_voice
	_generating = false
	if is_instance_valid(playback): playback.stop()
	_awaiting_first_voice = false
	_run_status = "canceled"
	_record_event("stopped", {"during_generation": was_generating})
	if was_generating or was_waiting:
		_finish_progress("Generation stopped" if was_generating else "Voice preparation stopped")
		_set_subtitle("Stopped. Edit the input or submit another test.")
	_notice("Stopped. Edit and submit again, or replay this prepared animation." if _playable() else "Stopped. Edit your text and submit another test.")
	_refresh_controls()

func _draw_beat_ticks() -> void:
	if not is_instance_valid(beat_ticks) or not is_instance_valid(playback):return
	var duration: float=playback.timeline_duration()
	if duration<=0.:return
	for marker in playback.timeline_markers():
		if marker<=0. or marker>=duration:continue
		var x:=lerpf(8.,beat_ticks.size.x-8.,float(marker)/duration)
		beat_ticks.draw_line(Vector2(x,2.),Vector2(x,7.),Color("ffc671"),2.)

func _update_timeline(position: float,duration: float) -> void:
	if not is_instance_valid(seek_slider): return
	if not _scrubbing:
		seek_slider.set_block_signals(true)
		seek_slider.max_value = maxf(.01,duration)
		seek_slider.set_value_no_signal(position)
		seek_slider.set_block_signals(false)
	if is_instance_valid(beat_ticks):beat_ticks.queue_redraw()
	var rate:=maxf(.01,float(playback.speed))
	seek_label.text = "%s / %s" % [_time_label(seek_slider.value/rate),_time_label(duration/rate)]

func _time_label(seconds: float) -> String:
	var whole:=maxi(0,floori(seconds))
	return "%d:%02d" % [floori(whole/60.),whole%60]

func _toggle_pause() -> void:
	playback.set_paused(str(playback.state) != "paused")

func _playback_state_changed(value: String) -> void:
	if not _generating: _run_status = ("completed_unvalidated" if value == "completed" and _result.get("playable_preview", false) else value)
	if value == "playing" and _awaiting_first_voice:
		_awaiting_first_voice = false
		_finish_progress("Unvalidated draft ready" if _result.get("playable_preview", false) else "Animation ready")
		progress_panel.hide()
		renderer.show()
	_refresh_controls()

func _show_slide(slide: Dictionary) -> void:
	if _closing: return
	renderer.configure(slide)
	if not _awaiting_first_voice:
		progress_panel.hide()
		renderer.show()
	empty_preview.hide()
	_layout_preview()

## The preview is an event-driven view of actual completed work, not a
## fabricated progress percentage or hidden model reasoning.
func _build_progress_panel() -> void:
	progress_panel = MarginContainer.new()
	progress_panel.name = "ReadableGenerationProgress"
	preview.add_child(progress_panel)
	progress_panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		progress_panel.add_theme_constant_override("margin_" + side, 16)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	progress_panel.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	progress_title = _label(top, "Preparing animation", 19, T.ACCENT)
	progress_title.max_lines_visible = 2
	progress_title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	progress_elapsed = _label(top, "0.0 s", 14, T.MUTED)
	# Do not let the expanding title steal the timer's single-line width.
	progress_elapsed.autowrap_mode = TextServer.AUTOWRAP_OFF
	progress_elapsed.custom_minimum_size.x = 86.
	progress_elapsed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	progress_elapsed.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	progress_elapsed.size_flags_horizontal = SIZE_SHRINK_END
	progress_spinner = ProgressBar.new()
	progress_spinner.indeterminate = true
	progress_spinner.show_percentage = false
	progress_spinner.custom_minimum_size.y = 8
	column.add_child(progress_spinner)
	progress_body = RichTextLabel.new()
	progress_body.name = "GenerationSummary"
	progress_body.bbcode_enabled = false
	progress_body.selection_enabled = true
	progress_body.scroll_active = true
	progress_body.fit_content = false
	progress_body.size_flags_vertical = SIZE_EXPAND_FILL
	progress_body.add_theme_font_size_override("normal_font_size", 15)
	column.add_child(progress_body)
	_progress_timer = Timer.new()
	_progress_timer.wait_time = .2
	_progress_timer.timeout.connect(_refresh_progress_time)
	add_child(_progress_timer)
	progress_panel.hide()

func _refresh_progress_time() -> void:
	progress_elapsed.text = "%.1f s" % (float(maxi(0, Time.get_ticks_msec() - _progress_started)) / 1000.)

func _begin_progress() -> void:
	renderer.hide()
	empty_preview.hide()
	_progress_narration = _run_input if _run_mode == "segment" else ""
	_progress_draft.clear()
	_progress_history.clear()
	_progress_errors.clear()
	_progress_repairs.clear()
	_progress_started = Time.get_ticks_msec()
	progress_panel.show()
	progress_spinner.show()
	_progress_timer.start()
	_update_progress("Preparing your request", {"phase": "submitted"})

func _update_progress(message: String, details: Dictionary) -> void:
	var phase := str(details.get("phase", ""))
	var request: Variant = details.get("request")
	if request is Dictionary and request.get("status","running") != "running":
		_progress_requests[int(request.get("index",0))] = {"usage":request.get("usage",{}),"cost_estimate_usd":request.get("cost_estimate_usd",-1.)}
	var readable := message
	if phase == "narration_ready":
		_progress_narration = str(details.get("narration", ""))
		readable = "Narration ready — planning the visuals"
	elif phase == "draft":
		readable = "Applying targeted corrections" if details.get("targeted_patch", false) else "Visual draft ready — checking geometry and cues"
	elif phase == "structure_validation" or phase == "review_validation":
		if not details.get("ok", false):
			_progress_errors.clear()
			for error in details.get("errors", []): _progress_errors.append(str(error))
			readable = "Geometry or timing needs correction" if phase == "structure_validation" else "Accuracy review found a problem — repairing"
		elif phase == "review_validation":
			_progress_errors.clear()
			readable = "Accuracy review passed"
		else:
			readable = "Structure passed — checking accuracy"
	elif phase == "local_repair":
		for repair in details.get("repairs", []):
			_progress_repairs.append(str(repair))
		while _progress_repairs.size() > 12: _progress_repairs.pop_front()
	elif phase == "storyboard_audit":
		readable = "Checking readability and visual progression"
	elif phase == "preview_ready":
		readable = "Keeping the best available draft"
	elif phase == "compile":
		readable = "Building the validated animation"
	elif phase == "voice":
		readable = "Preparing the first spoken narration"
	if details.get("draft") is Dictionary and not details.draft.is_empty():
		_progress_draft = details.draft.duplicate(true)
	if details.has("ok") and not details.get("ok", false) and not str(details.get("error", "")).is_empty():
		_progress_errors.assign([str(details.error)])
	progress_title.text = str(DebugLog.safe(readable)).left(180)
	var line := "%s · %s" % [progress_elapsed.text, progress_title.text]
	if _progress_history.is_empty() or _progress_history.back() != line:
		_progress_history.append(line)
		while _progress_history.size() > 10: _progress_history.pop_front()
	_render_progress()
	_refresh_progress_time()

func _render_progress() -> void:
	var sections: Array[String] = []
	if not _progress_errors.is_empty(): sections.append("What needs fixing\n• " + "\n• ".join(_progress_errors))
	if not _progress_narration.is_empty(): sections.append("Narration\n" + _progress_narration)
	else: sections.append("Request\n" + _run_input)
	if not _progress_draft.is_empty():
		var visuals: Array = _progress_draft.get("visuals", [])
		var beats: Array = _progress_draft.get("beats", [])
		var plan := "Planned visuals · " + str(_progress_draft.get("title", "Animation"))
		if not visuals.is_empty(): plan += "\n• " + "\n• ".join(visuals)
		if not beats.is_empty(): plan += "\n" + str(beats.size()) + " synchronized narration cues"
		sections.append(plan)
	if not _progress_repairs.is_empty(): sections.append("Local formatting repairs\n• " + "\n• ".join(_progress_repairs))
	if not _progress_requests.is_empty():
		var known := 0.
		var unpriced := 0
		for receipt: Dictionary in _progress_requests.values():
			var estimate := float(receipt.get("cost_estimate_usd",-1.))
			if estimate>=0.:known+=estimate
			else:unpriced+=1
		sections.append("Generation requests completed: %d\nKnown estimated cost: $%.6f USD%s" % [_progress_requests.size(),known," (%d unpriced requests)"%unpriced if unpriced>0 else ""])
	if not _progress_history.is_empty(): sections.append("Progress so far\n" + "\n".join(_progress_history))
	var scroll := progress_body.get_v_scroll_bar()
	var previous := scroll.value
	progress_body.text = str(DebugLog.safe("\n\n".join(sections)))
	scroll.set_deferred("value", previous)

func _finish_progress(message: String) -> void:
	_progress_timer.stop()
	_refresh_progress_time()
	progress_spinner.hide()
	progress_title.text = message
	_render_progress()
	# Failures are at the beginning of the text, not the end of the log.
	if not _progress_errors.is_empty(): progress_body.get_v_scroll_bar().set_deferred("value", 0.)

func _set_subtitle(value: String) -> void:
	subtitle.text = ("Unvalidated draft. Preparing its first spoken part…" if _result.get("playable_preview", false) else "The animation is validated. Preparing its first spoken part…") if value.is_empty() and _awaiting_first_voice else value
	subtitle_scroll.scroll_vertical = 0

func _layout_preview() -> void:
	if not is_instance_valid(renderer): return
	var ratio := maxf(.01, minf(preview.size.x / 1600., preview.size.y / 700.))
	renderer.scale = Vector2.ONE * ratio
	renderer.position = (preview.size - Vector2(1600, 700) * ratio) * .5

func _reflow() -> void:
	if not is_instance_valid(workspace): return
	workspace.vertical = size.x < 900
	input_panel.custom_minimum_size.x = 0 if workspace.vertical else 340
	input_panel.custom_minimum_size.y = 210 if workspace.vertical else 0
	input_panel.size_flags_vertical = SIZE_FILL if workspace.vertical else SIZE_EXPAND_FILL
	input_field.custom_minimum_size.y = 90 if workspace.vertical else 220
	_layout_preview()

func _record_event(event: String, details: Dictionary = {}) -> void:
	_events.append({"elapsed_ms": maxi(0, Time.get_ticks_msec() - _started_ms) if _started_ms > 0 else 0, "event": event, "details": DebugLog.safe(details)})
	if _events.size() > MAX_EVENTS: _events.pop_front()

func _notice(value: String) -> void:
	if not is_instance_valid(status_label): return
	var safe := str(DebugLog.safe(value))
	status_label.text = safe if safe.length() <= 360 else safe.left(320) + "… See Debug report for the full details."

func report_snapshot() -> Dictionary:
	var snapshot: Dictionary = {
		"report": "LabVolt Animation World", "version": 1,
		"captured_at": Time.get_datetime_string_from_system(true), "build": DebugLog.build_info(),
		"status": _run_status, "mode": _run_mode, "input_text": _run_input, "ui_run_serial": _report_serial,
		"settings": _settings_snapshot, "generation": _result,
		"validation_status": "unvalidated_preview" if _result.get("playable_preview", false) else "approved" if _result.get("ok", false) else "not_approved",
		"playback": playback.report_snapshot() if is_instance_valid(playback) else {},
		"renderer": {"geometry_builds": renderer.geometry_builds, "checkpoint_updates": renderer.checkpoint_updates} if is_instance_valid(renderer) else {},
		"events": _events.duplicate(true),
		"scope": "This standalone run uses the production presentation pipeline. Reports omit credentials, callbacks, and raw audio."
	}
	return DebugLog.safe(snapshot)

func report_text() -> String:
	return JSON.stringify(report_snapshot(), "\t")

func refresh_report() -> void:
	if not is_instance_valid(report_view): return
	# No timer rewrites this field. A user may select or scroll for as long as needed.
	report_view.text = report_text()
	report_notice.text = "Snapshot at %s · %s. Refresh to update; Copy report copies this snapshot." % [Time.get_time_string_from_system(), _run_status]

func _copy_report() -> void:
	if report_view.text.is_empty(): refresh_report()
	DisplayServer.clipboard_set(report_view.get_selected_text() if report_view.has_selection() else report_view.text)
	export_notice.text = "Selection copied." if report_view.has_selection() else "Report copied."

func export_report() -> Dictionary:
	var folder := ProjectSettings.globalize_path(REPORT_FOLDER)
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error != OK: return {"ok": false, "error": error_string(error)}
	var filename := "animation_world_%s_%d" % [Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_"), Time.get_ticks_usec()]
	var report := report_snapshot()
	var image_paths: Array[String] = []
	var frame_files: Array = []
	for index in _review_images.size():
		var capture: Dictionary = _review_images[index]
		var jpeg: PackedByteArray = capture.get("jpeg",PackedByteArray())
		if jpeg.size()<4 or jpeg.size()>262144 or jpeg[0]!=255 or jpeg[1]!=216:continue
		var image_name := filename + "_review_%d.jpg" % (index+1)
		var image_path := folder.path_join(image_name)
		var image_file := FileAccess.open(image_path,FileAccess.WRITE)
		if image_file==null:return {"ok":false,"error":error_string(FileAccess.get_open_error()),"image_paths":image_paths}
		image_file.store_buffer(jpeg)
		image_file.flush()
		error=image_file.get_error()
		image_file.close()
		if error!=OK:return {"ok":false,"error":error_string(error),"image_paths":image_paths}
		image_paths.append(image_path)
		frame_files.append({"file":image_name,"request_index":capture.request_index,"samples":capture.samples,"bytes":jpeg.size()})
	report.rendered_frame_files=frame_files
	if not _history.is_empty(): report.previous_runs = DebugLog.safe(_history)
	var json_text := JSON.stringify(report, "\t")
	var text_report := "LABVOLT ANIMATION WORLD DEBUG REPORT\n\nStatus: %s\nMode: %s\n\nSubmitted text:\n%s\n\nDiagnostic data:\n%s\n" % [str(report.status), str(report.mode), str(report.input_text), json_text]
	var paths: Array[String] = []
	for extension in ["json", "txt"]:
		var path := folder.path_join(filename + "." + extension)
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null: return {"ok": false, "error": error_string(FileAccess.get_open_error()), "paths": paths}
		file.store_string(json_text if extension == "json" else text_report)
		file.flush()
		error = file.get_error()
		file.close()
		if error != OK: return {"ok": false, "error": error_string(error), "paths": paths}
		paths.append(path)
	return {"ok": true, "paths": paths, "image_paths":image_paths, "folder": folder}

func _export_pressed() -> void:
	var result := export_report()
	export_notice.text = "Saved JSON + TXT + %d review images to %s" % [result.image_paths.size(),str(result.folder)] if result.ok else "Export failed: " + str(result.error)

func _open_report_folder() -> void:
	var folder := ProjectSettings.globalize_path(REPORT_FOLDER)
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error == OK: error = OS.shell_open(folder)
	if error != OK: export_notice.text = "Could not open the folder: " + error_string(error)

func _close() -> void:
	if _closing: return
	_closing = true
	_cancel_example()
	_generation_serial += 1
	if is_instance_valid(_generation_job): _generation_job.cancel()
	if is_instance_valid(playback): playback.stop()
	closed.emit()

func _exit_tree() -> void:
	_closing = true
	_cancel_example()
	_generation_serial += 1
	if is_instance_valid(_generation_job): _generation_job.cancel()
	if is_instance_valid(playback): playback.stop()

func _panel(parent: Node) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", T.surface(Color("142c3b"), Color("365568"), 12))
	parent.add_child(panel)
	return panel

func _label(parent: Node, value: String, font_size := 16, color: Color = T.INK) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(parent: Node, value: String, icon: String, callback: Callable, primary := false) -> Button:
	var control := Widgets.action(value, icon, callback, primary)
	control.custom_minimum_size.y = 38
	parent.add_child(control)
	return control
