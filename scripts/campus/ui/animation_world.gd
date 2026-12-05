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
var _events: Array[Dictionary] = []
var _history: Array[Dictionary] = []
var _settings_snapshot: Dictionary = {}
var _example_buttons: Array[Button] = []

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
	playback.finished.connect(func(): _run_status = "completed"; _refresh_controls())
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
		if _generating or _closing: return
		mode_choice.select(0); _update_mode(); input_field.text = AC_EXAMPLE; _input_changed()))
	_example_buttons.append(_button(examples, "Any-topic example", "play", func():
		if _generating or _closing: return
		mode_choice.select(1); _update_mode()
		input_field.text = "Explain how the Moon's gravity causes ocean tides. Animate the Earth, Moon, and changing water levels with clear labels."
		_input_changed()))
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
	var controls := HFlowContainer.new()
	animation.add_child(controls)
	pause_button = _button(controls, "Pause", "play", _toggle_pause)
	pause_button.name = "PauseAnimation"
	replay_button = _button(controls, "Replay", "refresh", replay)
	replay_button.name = "ReplayAnimation"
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
	submit_button.disabled = _generating or not _connected() or not valid_input
	submit_button.text = "Generating…" if _generating else "Submit"
	var state := str(playback.state)
	stop_button.disabled = not _generating and state not in ["preparing", "playing", "paused"]
	pause_button.disabled = _generating or state not in ["playing", "paused"]
	pause_button.text = "Resume" if state == "paused" else "Pause"
	replay_button.disabled = _generating or not _result.get("ok", false)
	mode_choice.disabled = _generating
	input_field.editable = not _generating
	for example: Button in _example_buttons: example.disabled = _generating
	speed.editable = not _generating and state not in ["preparing", "playing", "paused"]
	var voice_status := "Kokoro (local)" if LocalSpeech.selected() else str(client.tts_model) if client.tts_enabled else "Cloud speech disabled"
	connection_label.text = "OpenAI · %s   |   Text: %s   |   Voice: %s" % ["Connected" if _connected() else "Setup needed", str(client.model), voice_status]

func submit() -> void:
	if _generating or _closing: return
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
	playback.stop()
	_result = {}
	_events.clear()
	_started_ms = Time.get_ticks_msec()
	_run_input = value
	_run_mode = str(mode_choice.get_selected_metadata())
	_run_speed = float(speed.value)
	_run_status = "generating"
	_settings_snapshot = {"text_model": client.model, "reasoning_effort": client.reasoning_effort, "reasoning_mode": client.reasoning_mode, "tts_model": client.tts_model, "tts_enabled": client.tts_enabled, "voice_speed": _run_speed}
	_generating = true
	renderer.hide()
	empty_preview.text = "Composing a fresh animation…\nProgress and any errors appear below."
	empty_preview.show()
	subtitle.text = "Waiting for the animation and narration."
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

func _generation_finished(result: Dictionary, serial: int) -> void:
	if _closing or not is_inside_tree(): return
	if serial != _generation_serial:
		_retain_canceled_result(serial, result)
		return
	_generation_job = null
	_generating = false
	_result = result
	_record_event("generation_finished", {"ok": result.get("ok", false), "elapsed_ms": Time.get_ticks_msec() - _started_ms, "error": result.get("error", "")})
	if not result.get("ok", false):
		_run_status = "failed"
		empty_preview.text = "Animation could not be prepared.\nOpen Debug report for the recorded cause, then try again."
		_notice(str(result.get("error", "Animation generation failed. Open the debug report for details.")))
		_refresh_controls()
		return
	_start_playback()

func _retain_canceled_result(serial: int, result: Dictionary) -> void:
	# Cancellation revokes playback, not the evidence from the in-flight request.
	# A late response may update only its own current/history report, never a new run.
	var canceled := result.duplicate(true)
	canceled.ok = false
	canceled.cancelled = true
	canceled.minisegments = []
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
	if not playback.start(_result.get("minisegments", []), _run_speed):
		_run_status = "failed"
		_notice("The prepared animation could not start. See the debug report.")
	_refresh_controls()

func replay() -> void:
	if _generating or _closing or not _result.get("ok", false): return
	_record_event("replay", {"speed": float(speed.value)})
	tabs.current_tab = 0
	_start_playback()

func stop() -> void:
	_generation_serial += 1
	if is_instance_valid(_generation_job): _generation_job.cancel()
	var was_generating := _generating
	_generating = false
	if is_instance_valid(playback): playback.stop()
	_run_status = "canceled"
	_record_event("stopped", {"during_generation": was_generating})
	if was_generating:
		empty_preview.text = "Generation stopped.\nEdit your text and submit another test."
		subtitle.text = "Generation canceled."
	_notice("Stopped. Edit and submit again, or replay this prepared animation." if _result.get("ok", false) else "Stopped. Edit your text and submit another test.")
	_refresh_controls()

func _toggle_pause() -> void:
	playback.set_paused(str(playback.state) != "paused")

func _playback_state_changed(value: String) -> void:
	if not _generating: _run_status = value
	_refresh_controls()

func _show_slide(slide: Dictionary) -> void:
	if _closing: return
	renderer.configure(slide)
	renderer.show()
	empty_preview.hide()
	_layout_preview()

func _set_subtitle(value: String) -> void:
	subtitle.text = value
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
	return {"ok": true, "paths": paths, "folder": folder}

func _export_pressed() -> void:
	var result := export_report()
	export_notice.text = "Saved JSON + TXT to " + str(result.folder) if result.ok else "Export failed: " + str(result.error)

func _open_report_folder() -> void:
	var folder := ProjectSettings.globalize_path(REPORT_FOLDER)
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error == OK: error = OS.shell_open(folder)
	if error != OK: export_notice.text = "Could not open the folder: " + error_string(error)

func _close() -> void:
	if _closing: return
	_closing = true
	_generation_serial += 1
	if is_instance_valid(_generation_job): _generation_job.cancel()
	if is_instance_valid(playback): playback.stop()
	closed.emit()

func _exit_tree() -> void:
	_closing = true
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
