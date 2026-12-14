extends Control
## A host-local workbench for the same authored presentations used in lessons.
## It never starts a class or changes the current course or its saved marks.
signal closed

const MenuTheme = preload("res://scripts/ui/design_system/theme.gd")
const T = preload("res://scripts/ui/design_system/tokens.gd")
const Widgets = preload("res://scripts/ui/design_system/widgets.gd")
const Settings = preload("res://scripts/campus/ui/openai_settings.gd")
const Generation = preload("res://scripts/campus/academics/animation_world_generation.gd")
const AnimationLength = preload("res://scripts/campus/academics/animation_length_policy.gd")
const GenerationJob = preload("res://scripts/campus/academics/animation_world_generation_job.gd")
const Playback = preload("res://scripts/campus/academics/animation_world_playback.gd")
const Renderer = preload("res://scripts/campus/academics/educational_slide_renderer.gd")
const DebugLog = preload("res://scripts/campus/academics/classroom_debug_log.gd")
const LocalSpeech = preload("res://scripts/campus/academics/kokoro_speech_provider.gd")
const Diagnostics = preload("res://scripts/campus/academics/animation_world_diagnostics.gd")
const Journal = preload("res://scripts/campus/academics/animation_world_journal.gd")
const DebugJob = preload("res://scripts/campus/academics/animation_world_debug_job.gd")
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
var length_choice: OptionButton
var length_hint: Label
var character_count: Label
var speed: SpinBox
var submit_button: Button
var stop_button: Button
var pause_button: Button
var replay_button: Button
var imported_tts_button: Button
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
var _generation_session: RefCounted
var _debug_job: Node
var _exporting := false
var _last_package_path := ""
var _imported_package: Dictionary = {}
var scene_tree: Tree
var scene_detail: TextEdit
var scene_objects: OptionButton
var candidate_choice: OptionButton
var _candidate_records: Array = []
var _candidate_preview_id := ""
var retry_scene_button: Button
var cancel_export_button: Button
var export_progress: ProgressBar
var import_dialog: FileDialog
var subtitle_panel: PanelContainer
var enlarge_button: Button
var _stage_enlarged:=false
var _shell_header: HBoxContainer
var _shell_margin: MarginContainer
var _validation_dialog: AcceptDialog
var _validation_detail_text: TextEdit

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
	_shell_margin=margin
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 18)
	add_child(margin)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 10)
	margin.add_child(shell)
	var header := HBoxContainer.new()
	_shell_header=header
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
	_label(column, "Animation length", 14)
	length_choice = OptionButton.new()
	length_choice.name = "AnimationLength"
	length_choice.size_flags_horizontal = SIZE_EXPAND_FILL
	length_choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for value in AnimationLength.MODES:
		length_choice.add_item(str(AnimationLength.profile(value).label))
		length_choice.set_item_metadata(length_choice.item_count - 1, value)
	length_choice.select(AnimationLength.MODES.find(AnimationLength.normalize(client.animation_length_mode)))
	column.add_child(length_choice)
	length_choice.item_selected.connect(_length_changed)
	length_hint = _label(column, "", 12, T.MUTED)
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
	_button(examples, "Import Animation ZIP", "inventory", _show_import_dialog)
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
	animation.add_theme_constant_override("separation", 6)
	tabs.add_child(animation)
	preview_warning = _label(animation, "", 14, Color("ffc671"))
	preview_warning.name = "UnvalidatedPreviewWarning"
	preview_warning.max_lines_visible = 2
	preview_warning.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Wrapped, ellipsized labels can report a one-pixel minimum height in a VBox.
	# Reserve two real font lines so approval/failure status is visible in pixels.
	preview_warning.custom_minimum_size.y = ceilf(preview_warning.get_theme_font("font").get_height(14)) * 2. + 4.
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
	subtitle_panel = _panel(animation)
	subtitle_panel.name = "CompactNarrationPanel"
	subtitle_panel.custom_minimum_size.y = 66
	subtitle_panel.add_theme_stylebox_override("panel", T.surface(Color("102735"), Color("365465"), 12))
	subtitle_scroll = ScrollContainer.new()
	subtitle_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	subtitle_panel.add_child(subtitle_scroll)
	subtitle = _label(subtitle_scroll, "Narration appears here when playback starts.", 18)
	subtitle.name = "NarrationSubtitle"
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var timeline_row := HBoxContainer.new()
	animation.add_child(timeline_row)
	# Imported speech is a primary playback action, not an extra item in the
	# wrapping debug toolbar. Showing it after import must not add a toolbar
	# row or push the animation controls below the viewport.
	imported_tts_button = _button(timeline_row, "Generate TTS", "play", _generate_imported_tts)
	imported_tts_button.name = "GenerateImportedAnimationTTS"
	imported_tts_button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	imported_tts_button.hide()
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
	_button(controls, "Export Full Debug Package", "inventory", _export_full_pressed)
	enlarge_button=_button(controls,"Enlarge view","play",func():set_enlarged_view(not _stage_enlarged))
	enlarge_button.name="EnlargeAnimation"
	enlarge_button.tooltip_text="Give the animation the full workspace width. Press Escape to restore the editor."
	_button(controls,"Validation details","inventory",_show_validation_details)
	_validation_dialog=AcceptDialog.new()
	_validation_dialog.title="Animation validation and playback"
	_validation_dialog.dialog_autowrap=true
	add_child(_validation_dialog)
	_validation_detail_text=TextEdit.new()
	_validation_detail_text.editable=false
	_validation_detail_text.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	_validation_detail_text.custom_minimum_size=Vector2(0,320)
	_validation_detail_text.add_theme_font_size_override("font_size",16)
	_validation_dialog.add_child(_validation_detail_text)
	var report_page := VBoxContainer.new()
	report_page.name = "Debug report"
	report_page.add_theme_constant_override("separation", 8)
	tabs.add_child(report_page)
	report_notice = _label(report_page, "A snapshot of this run. Refresh to update it; selecting text will not reset the view.", 13, T.MUTED)
	var report_actions := HFlowContainer.new()
	report_page.add_child(report_actions)
	_button(report_actions, "Refresh", "refresh", refresh_report)
	_button(report_actions, "Copy Summary", "inventory", _copy_summary)
	_button(report_actions, "Copy Detailed Report", "inventory", _copy_report)
	_button(report_actions, "Export Full Debug Package", "inventory", _export_full_pressed)
	_button(report_actions, "Export JSON / TXT", "inventory", _export_pressed)
	_button(report_actions, "Open Export Folder", "inventory", _open_report_folder)
	_button(report_actions, "Recovery Folder", "inventory", _open_recovery_folder)
	_button(report_actions, "Recover Latest Draft", "inventory", _recover_latest_draft)
	_button(report_actions, "Import Debug Animation", "inventory", _show_import_dialog)
	_button(report_actions, "View Captured Frames", "inventory", _view_captured_frames)
	cancel_export_button = _button(report_actions, "Cancel Export", "close", _cancel_export)
	cancel_export_button.hide()
	export_progress = ProgressBar.new()
	export_progress.custom_minimum_size.y = 12
	export_progress.hide()
	report_page.add_child(export_progress)
	report_view = TextEdit.new()
	report_view.name = "DebugReportText"
	report_view.editable = false
	report_view.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	report_view.size_flags_vertical = SIZE_EXPAND_FILL
	report_view.add_theme_font_size_override("font_size", 13)
	report_view.add_theme_color_override("font_readonly_color", T.INK)
	report_page.add_child(report_view)
	export_notice = _label(report_page, "", 12, T.MUTED)
	tabs.tab_changed.connect(func(index: int):
		if index == 1: refresh_report()
		# TabContainer updates child visibility and layout separately from the
		# playback notifications. Reconcile controls after the tab is installed.
		_refresh_controls.call_deferred())
	_build_scene_overview()
	import_dialog = FileDialog.new()
	import_dialog.name = "ImportAnimationDebugPackage"
	import_dialog.title = "Import Debug Animation"
	import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	import_dialog.add_filter("*.zip", "Animation debug package")
	import_dialog.file_selected.connect(_import_debug_animation)
	add_child(import_dialog)

func _build_scene_overview() -> void:
	var page := VBoxContainer.new()
	page.name = "Scenes and Objects"
	tabs.add_child(page)
	_label(page, "Scene status stays separate from playback. Select a scene to inspect its objects, review issues, or retry that scene.", 14, T.MUTED)
	scene_tree = Tree.new()
	scene_tree.name = "AnimationSceneOverview"
	scene_tree.columns = 3
	scene_tree.column_titles_visible = true
	scene_tree.set_column_title(0, "Scene")
	scene_tree.set_column_title(1, "Status")
	scene_tree.set_column_title(2, "Learning objective")
	scene_tree.set_column_expand_ratio(2, 3)
	scene_tree.hide_root = true
	scene_tree.custom_minimum_size.y = 88
	scene_tree.add_theme_font_size_override("font_size", 14)
	scene_tree.item_selected.connect(_inspect_scene)
	scene_tree.item_activated.connect(_seek_selected_scene)
	page.add_child(scene_tree)
	var actions := HFlowContainer.new()
	page.add_child(actions)
	_button(actions, "Go to scene", "play", _seek_selected_scene)
	retry_scene_button = _button(actions, "Retry selected scene", "refresh", _retry_selected_scene)
	_button(actions, "Compare candidates", "inventory", _compare_candidates)
	_button(actions, "Preview candidate", "play", _preview_candidate)
	_button(actions, "Return to animation", "back", func(): _candidate_preview_id = ""; _start_playback())
	for action: Button in actions.get_children():
		action.add_theme_font_size_override("font_size", 14)
		action.custom_minimum_size.y = 34
	candidate_choice = OptionButton.new()
	candidate_choice.name = "AnimationCandidateVersions"
	candidate_choice.add_theme_font_size_override("font_size", 14)
	candidate_choice.size_flags_horizontal = SIZE_EXPAND_FILL
	candidate_choice.add_item("Select Compare candidates to inspect recorded versions")
	page.add_child(candidate_choice)
	scene_objects = OptionButton.new()
	scene_objects.name = "AnimationObjectInspector"
	scene_objects.add_theme_font_size_override("font_size", 14)
	scene_objects.size_flags_horizontal = SIZE_EXPAND_FILL
	scene_objects.item_selected.connect(_inspect_object)
	page.add_child(scene_objects)
	scene_detail = TextEdit.new()
	scene_detail.name = "AnimationSceneDetails"
	scene_detail.editable = false
	scene_detail.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	scene_detail.size_flags_vertical = SIZE_EXPAND_FILL
	scene_detail.add_theme_font_size_override("font_size", 13)
	scene_detail.add_theme_color_override("font_readonly_color", T.INK)
	page.add_child(scene_detail)

func _refresh_scene_overview() -> void:
	if not is_instance_valid(scene_tree): return
	_candidate_records.clear()
	candidate_choice.clear()
	candidate_choice.add_item("Select Compare candidates to inspect recorded versions")
	var selected := str(scene_tree.get_selected().get_metadata(0).get("id", "")) if scene_tree.get_selected() != null else ""
	scene_tree.clear()
	var root_item := scene_tree.create_item()
	var info := Diagnostics.completion(_result)
	var ledger: Array = info.ledger.duplicate(true)
	if ledger.is_empty():
		var items := _selected_items()
		for index in items.size(): ledger.append({"id": str(items[index].get("scene_id", "scene_%d" % (index + 1))), "status": info.status, "goal": str(items[index].get("slide_document", {}).get("title", "Animation"))})
	var overall: Dictionary = _result.get("diagnostics", {}).get("overall_review", {})
	if not _result.get("ok", false) and info.planned > 0 and info.approved == info.planned and not overall.get("ok", false) and not _result.get("imported_debug", false):
		ledger.append({"id": "overall_review", "status": "awaiting_review", "goal": "Final review of coverage and continuity across all scenes", "errors": overall.get("errors", []), "review": overall})
	for row in ledger:
		if not row is Dictionary: continue
		var item := scene_tree.create_item(root_item)
		item.set_text(0, str(row.get("id", "scene")))
		item.set_text(1, str(row.get("status", "planned")).replace("_", " "))
		item.set_text(2, str(row.get("goal", row.get("objective", ""))))
		item.set_metadata(0, row)
		if str(row.get("id", "")) == selected: item.select(0)
	if scene_tree.get_selected() == null and root_item.get_first_child() != null: root_item.get_first_child().select(0)
	_inspect_scene()

func _selected_items() -> Array:
	return _result.get("preview_items", []) if _result.get("playable_preview", false) else _result.get("minisegments", [])

func _selected_scene_id() -> String:
	if not is_instance_valid(scene_tree) or scene_tree.get_selected() == null: return ""
	return str(scene_tree.get_selected().get_metadata(0).get("id", ""))

func _inspect_scene() -> void:
	if not is_instance_valid(scene_detail): return
	scene_objects.clear()
	var selected := scene_tree.get_selected()
	if selected == null:
		scene_detail.text = "No scenes have been generated or imported."
		retry_scene_button.disabled = true
		return
	var row: Dictionary = selected.get_metadata(0)
	scene_detail.text = JSON.stringify(DebugLog.safe(row), "\t")
	_refresh_retry_button()
	scene_objects.add_item("Inspect a rendered object…")
	scene_objects.set_item_metadata(0, {})
	var compilation: Variant=_result.get("diagnostics",{}).get("semantic_compilation",{})
	var source_map: Array=_inspector_source_map(compilation)
	var rendered: Array=[]
	var structural: Array=[]
	for item in _selected_items():
		if str(item.get("scene_id", "")) != str(row.get("id", "")): continue
		for element in item.get("slide_document", item.get("prepared_slide", {})).get("elements", []):
			if element.get("kind") != "animation": continue
			for object in element.get("scene", {}).get("objects", []):
				var names: Array=[]
				for entry: Dictionary in source_map:
					if entry.element_id==element.id and not entry.has("spatial_part") and (entry.body==object.id or entry.group==object.id) and entry.semantic_name not in names:names.append(entry.semantic_name)
				var definition: Dictionary={"element":element.id,"runtime_id":object.id,"semantic_names":names,"definition":object}
				if object.type in ["group","camera"]:structural.append(definition)
				else:rendered.append(definition)
				if object.type=="spatial" and object.get("spatial") is Dictionary:
					for node in object.spatial.get("nodes",[]):
						var part_names: Array=[]
						for entry: Dictionary in source_map:
							if entry.element_id!=element.id or entry.body!=object.id or not entry.has("spatial_part"):continue
							if entry.spatial_part==node.id or (node.type!="group" and node.get("parent","")==entry.spatial_part):
								if entry.semantic_name not in part_names:part_names.append(entry.semantic_name)
						var part: Dictionary={"element":element.id,"runtime_id":str(object.id)+"/"+str(node.id),"semantic_names":part_names,"definition":node,"spatial_region":object.id}
						if node.type=="group":structural.append(part)
						else:rendered.append(part)
	# Prefer drawable geometry; compiler groups/cameras remain available.
	# The labels refer to the source names rather than implementation IDs.
	for record in rendered+structural:
		var names: Array=record.semantic_names
		var label: String=" / ".join(names) if not names.is_empty() else str(record.element)+"."+str(record.runtime_id)
		scene_objects.add_item(label+" · "+str(record.definition.type))
		scene_objects.set_item_metadata(scene_objects.item_count - 1, record)

## The exported source map is diagnostic-only. Untrusted ZIP metadata may
## omit it or contain malformed rows. Only bounded names and renderer IDs
## are admitted here, and the inspector matches them to real scene objects.
static func _inspector_source_map(compilation: Variant) -> Array:
	if not compilation is Dictionary:return []
	var rows: Variant=compilation.get("object_source_map",[])
	if not rows is Array or rows.size()>256:return []
	var result: Array=[]
	for row in rows:
		if not row is Dictionary:continue
		var valid: bool=true
		for key in ["semantic_name","element_id","group","body"]:
			var value: Variant=row.get(key)
			var limit: int=80 if key in ["semantic_name","element_id"] else 24
			if not value is String or value.is_empty() or value.length()>limit:
				valid=false;break
		if not valid:continue
		if row.has("spatial_part") and (not row.spatial_part is String or row.spatial_part.is_empty() or row.spatial_part.length()>24):continue
		result.append(row)
	return result

func _refresh_retry_button() -> void:
	if not is_instance_valid(retry_scene_button): return
	var selected := scene_tree.get_selected()
	var row: Dictionary = selected.get_metadata(0) if selected != null else {}
	retry_scene_button.text = "Retry overall review" if row.get("id") == "overall_review" else "Retry selected scene"
	retry_scene_button.disabled = _generating or _example_pending or _generation_session == null or not _connected() or row.is_empty() or row.get("status") == "approved" or _result.get("imported_debug", false)

func _inspect_object(index: int) -> void:
	if index <= 0: _inspect_scene(); return
	var value: Dictionary = scene_objects.get_item_metadata(index)
	var omissions: Array=[]
	var details := "Object definition\n" + JSON.stringify(Diagnostics.sanitize(value,omissions),"\t")
	if not omissions.is_empty():details+="\n\nDiagnostic omissions\n"+JSON.stringify(omissions,"\t")
	if not _imported_package.is_empty(): details += "\n\nExported measurements\n" + JSON.stringify(_imported_package.get("visual_analysis", {}), "\t")
	scene_detail.text = details

func _seek_selected_scene() -> void:
	var id := _selected_scene_id()
	var items: Array = playback.diagnostic_items()
	for index in items.size():
		if str(items[index].get("scene_id", "")) != id: continue
		for entry in playback.diagnostic_timeline().get("parts", []):
			if int(entry.get("segment", -1)) == index:
				playback.pause()
				playback.seek(float(entry.start))
				tabs.current_tab = 0
				return
	_notice("This scene has no safe playable candidate. Its source and issues are available in the detailed report.")

func _retry_selected_scene() -> void:
	var id := _selected_scene_id()
	if id.is_empty() or _generating or _generation_session == null or not _connected() or _result.get("imported_debug", false): return
	playback.stop()
	_candidate_preview_id = ""
	_generation_serial += 1
	_report_serial = _generation_serial
	_generating = true
	_run_status = "retrying_scene"
	_begin_progress()
	_refresh_controls()
	var previous := _result.duplicate(true)
	previous.session_state = _generation_session
	_generation_job = GenerationJob.new()
	client.add_child(_generation_job)
	_generation_job.progress.connect(_generation_progress.bind(_generation_serial))
	_generation_job.completed.connect(_generation_finished.bind(_generation_serial))
	_generation_job.start_retry(client, previous, id, self)
	tabs.current_tab = 0

func _compare_candidates() -> void:
	var diagnostic: Dictionary = _result.get("diagnostics", {})
	var candidates: Variant = diagnostic.get("candidate_scenes", diagnostic.get("candidate_drafts", []))
	if _result.get("imported_debug", false): candidates = Diagnostics.resolve_payloads(_imported_package.get("candidate_scenes", []), _imported_package.get("files", {}))
	_candidate_records.clear()
	candidate_choice.clear()
	if candidates is Array:
		for candidate in candidates:
			if not candidate is Dictionary or str(candidate.get("scene_id", "")) != _selected_scene_id(): continue
			_candidate_records.append(candidate)
			candidate_choice.add_item(str(candidate.get("id", "candidate")) + " · " + str(candidate.get("kind", "recorded draft")))
	if _candidate_records.is_empty(): candidate_choice.add_item("No recorded draft for this scene")
	var data := {"scene": _selected_scene_id(), "candidates": candidates, "repairs": diagnostic.get("repair_history", []), "validation": diagnostic.get("validation_history", [])}
	var omissions: Array = []
	scene_detail.text = JSON.stringify(Diagnostics.sanitize(data, omissions), "\t")

func _preview_candidate() -> void:
	if _generating or _candidate_records.is_empty() or candidate_choice.selected < 0: return
	var candidate: Dictionary = _candidate_records[candidate_choice.selected]
	var source: Variant = candidate.get("source", {})
	if source is Dictionary and source.get("slide") is Dictionary: source = source.slide
	if not source is Dictionary:
		scene_detail.text = "This candidate has no safe declarative scene source."
		return
	var safe_omissions: Array = []
	var safe_source: Dictionary = Diagnostics.sanitize(source, safe_omissions)
	var document: Dictionary = preload("res://scripts/campus/academics/educational_slide.gd").compile(safe_source, 0)
	if not document.get("ok", false):
		scene_detail.text = "This candidate cannot be rendered safely.\n\n" + JSON.stringify(document.get("errors", []), "\t") + "\n\nOriginal source\n" + JSON.stringify(safe_source, "\t")
		return
	_candidate_preview_id = str(candidate.get("id", "candidate"))
	var item := {"scene_id": str(candidate.get("scene_id", "candidate")), "narration": str(document.get("narration", "")), "slide_document": document, "validation_status": "diagnostic_only"}
	if not playback.start_offline([item], {}, float(speed.value)):
		_candidate_preview_id = ""
		_notice("This candidate has invalid timing or narration cues.")
		return
	_awaiting_first_voice = false
	progress_panel.hide()
	empty_preview.hide()
	renderer.show()
	tabs.current_tab = 0
	_refresh_controls()

func show_workspace() -> void:
	if not _built or _closing: return
	length_choice.select(AnimationLength.MODES.find(AnimationLength.normalize(client.animation_length_mode)))
	setup_page.hide()
	# The workspace has no settings-owned provider work. Detach immediately,
	# not merely hide: catalog discovery has a deferred start and an in-flight
	# weak lifetime guard. A later Setup visit builds a fresh settings panel.
	_clear_setup_settings()
	workspace.show()
	_refresh_controls()
	_reflow()
	_notice("Ready. Submit your narration or a topic to generate a fresh animation." if _connected() else "Import an animation ZIP offline, or connect OpenAI before submitting a new generation.")
	input_field.grab_focus.call_deferred()

func show_setup() -> void:
	if not _built or _closing: return
	if _example_pending: _cancel_example()
	if _generating or str(playback.state) in ["preparing", "playing", "paused"]: stop()
	workspace.hide()
	setup_page.show()
	# Reopen with the actual current configuration; preserve the input and report.
	_clear_setup_settings()
	var settings := Settings.new()
	settings_host.add_child(settings)
	settings.build(game, _notice, show_workspace)
	_notice("Accept your settings to return to Animation World.")

func _clear_setup_settings() -> void:
	for child in settings_host.get_children():
		settings_host.remove_child(child)
		child.queue_free()

func _connected() -> bool:
	return is_instance_valid(client) and client.host_allowed() and client.configured() and client.enabled

func _update_mode() -> void:
	var exact := mode_choice.selected == 0
	mode_hint.text = "Paste what the voice should say. The animation will explain your exact words." if exact else "Describe anything you want explained. It will write the narration and animate it."
	if is_instance_valid(input_field):
		input_field.placeholder_text = AC_EXAMPLE if exact else "For example: Explain how a seed becomes a sunflower, with roots growing and leaves opening toward the light."
	if is_instance_valid(length_hint):
		length_hint.text = "Your exact narration determines the length. Switch to topic mode to request a shorter or more detailed explanation." if exact else "Approximate target, not a fixed duration. Also saves the default for lecture animations."
	if is_instance_valid(length_choice):length_choice.disabled = exact or _generating or _example_pending

func _length_changed(index: int) -> void:
	if _generating or _example_pending or _closing: return
	var value := str(length_choice.get_item_metadata(index))
	if client.set_animation_length_mode(value) != OK:
		length_choice.select(AnimationLength.MODES.find(AnimationLength.normalize(client.animation_length_mode)))
		_notice("Could not save the animation length setting.")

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
	replay_button.disabled = busy or not _playable() or (_result.get("imported_debug", false) and playback.speech_preparation_pending())
	replay_button.text = "Replay captions" if _result.get("imported_debug", false) and playback.requires_cue_audio() and state=="failed" else "Replay"
	_refresh_imported_tts()
	mode_choice.disabled = busy
	length_choice.disabled = busy or mode_choice.selected == 0
	input_field.editable = not busy
	for example: Button in _example_buttons: example.disabled = busy
	_example_button.disabled = busy or not _connected() or state in ["preparing", "playing", "paused"]
	_example_button.text = "Creating example…" if _example_pending else "Any-topic example"
	speed.editable = not busy
	seek_slider.editable = not busy and playback.timeline_duration() > 0. and state in ["playing", "paused", "completed", "canceled"]
	for button in navigation_buttons: button.disabled = not seek_slider.editable
	var voice_status := "Kokoro (local)" if LocalSpeech.selected() else str(client.tts_model) if client.tts_enabled else "Cloud speech disabled"
	var profile: Dictionary=client.animation_reasoning_profile() if client.has_method("animation_reasoning_profile") else {}
	var selected_effort:=str(profile.get("configured_effort",client.reasoning_effort))
	var effort_label:=selected_effort.capitalize()+" (explicit)" if not selected_effort.is_empty() else "Provider default"+(" ("+str(profile.effective_effort).capitalize()+")" if not str(profile.get("effective_effort","")).is_empty() else "")
	connection_label.text = "OpenAI · %s   |   Text: %s   |   Reasoning: %s   |   Voice: %s" % ["Connected" if _connected() else "Setup needed", str(client.model), effort_label, voice_status]
	_refresh_completion_banner()
	_refresh_retry_button()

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
	_candidate_preview_id = ""
	_generation_session = null
	_imported_package.clear()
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
	var generation_options: Dictionary = {"animation_length_mode":length_choice.get_selected_metadata(), "voice_speed":_run_speed, "semantic_authoring":true,"visual_first":true}
	_run_status = "generating"
	_settings_snapshot = {"text_model": client.model, "reasoning_effort": client.reasoning_effort, "reasoning_mode": client.reasoning_mode, "tts_model": client.tts_model, "tts_enabled": client.tts_enabled, "voice_speed": _run_speed}
	if client.has_method("animation_reasoning_profile"):
		_settings_snapshot.requested_composition=client.animation_reasoning_profile()
		_settings_snapshot.requested_review=client.animation_reasoning_profile(true)
	_settings_snapshot.animation_length_mode = generation_options.animation_length_mode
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
	_generation_job.start(client, value, _run_mode, self, generation_options)

func _generation_progress(message: String, details: Dictionary, serial: int) -> void:
	if _closing or serial != _generation_serial: return
	_notice(message)
	_record_event("generation_progress", {"message": message, "details": details})
	_update_progress(message, details)
	var ledger: Variant = details.get("scene_ledger", details.get("ledger"))
	if ledger is Array:
		if not _result.get("diagnostics") is Dictionary: _result.diagnostics = {}
		_result.diagnostics.scene_ledger = ledger.duplicate(true)
		if details.get("coverage") is Dictionary: _result.diagnostics.coverage = details.coverage.duplicate(true)
		_refresh_scene_overview()

func _generation_finished(result: Dictionary, serial: int) -> void:
	if _closing or not is_inside_tree(): return
	if serial != _generation_serial:
		_retain_canceled_result(serial, result)
		return
	_generation_job = null
	_generating = false
	_review_images = result.get("review_images", [])
	result.erase("review_images")
	_generation_session = result.get("session_state")
	result.erase("session_state")
	_result = result
	_refresh_scene_overview()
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

func _refresh_completion_banner() -> void:
	if not is_instance_valid(preview_warning): return
	if not _candidate_preview_id.is_empty():
		preview_warning.text = "Candidate preview — not approved · " + _candidate_preview_id + " · representative caption timing"
		preview_warning.tooltip_text = "This recorded draft passed structural safety checks only. Return to animation to restore the selected result."
		preview_warning.show()
		return
	if _result.is_empty() or (_generating and not _result.has("ok")):
		preview_warning.hide()
		return
	var info := Diagnostics.completion(_result)
	var reason: String = _preview_warning_content(_result).reason if info.status != "approved" else "Scene checks passed. Narration, rendered evidence and semantic review retain their own validation status."
	preview_warning.text = "Scenes ready — %d of %d scene checks passed"%[info.approved,info.planned] if info.status=="approved" else str(info.text)
	if info.status != "approved" and not reason.is_empty(): preview_warning.text += " · " + str(reason).left(150)
	if info.status=="approved" and is_instance_valid(playback):
		var speech: Dictionary=playback.validation_snapshot()
		var audio_status:=str(speech.evidence.audio_status)
		preview_warning.text+=" · "+("Narration ready; cue timing estimated" if audio_status in ["prepared_measured_pcm","completed_measured_pcm"] and speech.evidence.cue_alignment!="provider_character_timestamps" else "Narration ready" if speech.status=="passed" else "Caption playback; audio unavailable" if audio_status in ["caption_only","mixed_audio_caption"] else "Preparing narration" if speech.status=="pending" else "Audio validation unavailable")
		reason+="\n"+"\n".join(speech.limitations)
	preview_warning.tooltip_text = reason
	preview_warning.add_theme_color_override("font_color", Color("79dfb6") if info.status == "approved" else Color("ffc671"))
	preview_warning.show()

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

func _imported_voice_available() -> bool:
	return is_instance_valid(client) and (LocalSpeech.selected() or (_connected() and bool(client.tts_enabled)))

## Availability depends on the imported source and actual speech work, not a
## transient visual seek state or an earlier run's progress panel. The button
## and direct action use exactly the same policy.
func _imported_tts_block_reason() -> String:
	if _closing or _generating or _example_pending:
		return "Stop the current operation before generating imported speech."
	if not bool(_result.get("imported_debug", false)) or not _playable() or not _candidate_preview_id.is_empty():
		return "Import a playable animation and return to its main preview."
	if not is_instance_valid(playback):
		return "Playback is unavailable."
	if playback.speech_preparation_pending():
		return "Narration is already being prepared. Use Stop to cancel."
	if not _imported_voice_available():
		return "Enable a local speech provider, or connect OpenAI and enable speech in Setup."
	return ""

func _refresh_imported_tts() -> void:
	if not is_instance_valid(imported_tts_button): return
	imported_tts_button.visible = bool(_result.get("imported_debug", false)) and _playable() and _candidate_preview_id.is_empty()
	var reason := _imported_tts_block_reason()
	imported_tts_button.disabled = not reason.is_empty()
	imported_tts_button.tooltip_text = reason if not reason.is_empty() else "Prepare all imported speech cues before playback. Cloud speech may incur charges for each cue. No text generation or visual review is requested."

## Imported files cannot select a provider, authorize a request, or grant
## classroom approval. Only this explicit local user action enables speech.
## The compiled imported scene and exact narration go straight to the existing
## speech-only playback pipeline; generation/review are never invoked.
func _generate_imported_tts() -> void:
	var reason := _imported_tts_block_reason()
	if not reason.is_empty():
		_notice(reason)
		return
	_settings_snapshot.imported_speech_requested = true
	_settings_snapshot.speech_timing = "independent_pcm_cues"
	_settings_snapshot.tts_enabled = bool(client.tts_enabled)
	_settings_snapshot.tts_model = str(client.tts_model)
	_settings_snapshot.voice_speed = float(speed.value)
	_record_event("imported_tts_requested", {"source": "explicit_user_action", "visual_generation": false})
	tabs.current_tab = 0
	_start_playback(true)

func _start_playback(with_imported_voice: bool = false) -> void:
	_candidate_preview_id = ""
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
	var offline: bool = bool(_result.get("imported_debug", false)) and not with_imported_voice
	_update_progress("Loading imported animation" if offline else "Preparing narration audio", {"phase": "offline_import" if offline else "voice"})
	var items: Array = _result.get("preview_items", []) if _result.get("playable_preview", false) else _result.get("minisegments", [])
	var semantic_cues: bool=_result.get("diagnostics",{}).get("pipeline")=="semantic_animation_v1"
	var started: bool = playback.start_offline(items, _imported_package.get("timeline", {}), _run_speed) if offline else playback.start(items, _run_speed, with_imported_voice, semantic_cues)
	if not started:
		_run_status = "failed"
		_awaiting_first_voice = false
		_progress_errors.assign([status_label.text])
		_finish_progress("Playback could not start")
		_notice("The prepared animation could not start. See the debug report.")
	_refresh_controls()

func replay() -> void:
	if _generating or _example_pending or _closing or not _playable(): return
	if _result.get("imported_debug", false) and playback.speech_preparation_pending(): return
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
	elif value == "failed" and _awaiting_first_voice:
		_awaiting_first_voice = false
		_finish_progress("Playback could not start")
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
	subtitle.text = ("Unvalidated draft. Preparing narration…" if _result.get("playable_preview", false) else "Scene checks passed. Preparing narration…") if value.is_empty() and _awaiting_first_voice else value
	subtitle_scroll.scroll_vertical = 0
	# Bounded active caption pages are normally two or three lines. The scroll
	# remains available for unusually long unbroken terms without truncating text.
	var font: Font=subtitle.get_theme_font("font")
	var available:=maxf(180.,subtitle_scroll.size.x-8.)
	var measured:=font.get_multiline_string_size(subtitle.text,HORIZONTAL_ALIGNMENT_LEFT,available,18)
	subtitle_panel.custom_minimum_size.y=clampf(measured.y+20.,52.,82.)

func _layout_preview() -> void:
	if not is_instance_valid(renderer): return
	var ratio := maxf(.01, minf(preview.size.x / 1600., preview.size.y / 700.))
	renderer.scale = Vector2.ONE * ratio
	renderer.position = (preview.size - Vector2(1600, 700) * ratio) * .5
	if is_instance_valid(playback):playback.subtitle_character_limit=clampi(int((preview.size.x-48.)/9.)*3,80,180)

func _reflow() -> void:
	if not is_instance_valid(workspace): return
	workspace.vertical = size.x < 900 and not _stage_enlarged
	input_panel.visible=not _stage_enlarged
	input_panel.custom_minimum_size.x = 0 if workspace.vertical else 340
	input_panel.custom_minimum_size.y = 210 if workspace.vertical else 0
	input_panel.size_flags_vertical = SIZE_FILL if workspace.vertical else SIZE_EXPAND_FILL
	input_field.custom_minimum_size.y = 90 if workspace.vertical else 220
	_layout_preview()

func set_enlarged_view(value: bool) -> void:
	_stage_enlarged=value
	if is_instance_valid(_shell_header):_shell_header.visible=not value
	if is_instance_valid(connection_label):connection_label.visible=not value
	if is_instance_valid(enlarge_button):enlarge_button.text="Restore editor" if value else "Enlarge view"
	if is_instance_valid(_shell_margin):
		for edge in ["left","right","top","bottom"]:_shell_margin.add_theme_constant_override("margin_"+edge,8 if value else 18)
	_reflow()

func _unhandled_key_input(event: InputEvent) -> void:
	if _stage_enlarged and event.is_action_pressed("ui_cancel"):
		set_enlarged_view(false)
		get_viewport().set_input_as_handled()

func _show_validation_details() -> void:
	var lines: Array[String]=[]
	var summary:=Diagnostics.completion(_result)
	lines.append(str(summary.get("text","No animation has been generated.")))
	for value in _result.get("errors",[]):lines.append(str(DebugLog.safe(value)))
	var layers: Variant=_current_validation().get("layers",{})
	if not layers.is_empty():lines.append("Validation layers\n"+JSON.stringify(DebugLog.safe(layers),"\t"))
	if is_instance_valid(playback) and not playback.diagnostic_items().is_empty():
		lines.append("Speech and visual timing\n"+JSON.stringify(playback.diagnostic_timeline().segments.map(func(value):return {"scene":value.scene_id,"audio_timing":value.timing_source,"cue_alignment":value.get("cue_alignment_source","unavailable"),"transcript_verification":value.get("transcript_verification","unavailable")}),"\t"))
	_validation_detail_text.text="\n\n".join(lines)
	_validation_dialog.popup_centered(Vector2i(mini(850,int(size.x)-60),mini(600,int(size.y)-60)))

func _current_validation() -> Dictionary:
	var validation: Dictionary=_result.get("diagnostics",{}).get("validation",_result.get("validation",{})).duplicate(true)
	var layers: Dictionary=validation.get("layers",{}).duplicate(true)
	if is_instance_valid(playback) and not _result.is_empty():layers.narration_playback=playback.validation_snapshot()
	validation.layers=layers
	return validation

func _validation_status() -> String:
	if _result.get("playable_preview",false) or not _candidate_preview_id.is_empty():return "unvalidated_preview"
	if not _result.get("ok",false):return "not_approved"
	var layers: Dictionary=_current_validation().get("layers",{})
	if layers.is_empty():return "generation_accepted"
	for layer: Dictionary in layers.values():
		if layer.get("status","")!="passed" or not layer.get("limitations",[]).is_empty():return "playable_with_limitations"
	return "validated"

func _record_event(event: String, details: Dictionary = {}) -> void:
	_events.append({"elapsed_ms": maxi(0, Time.get_ticks_msec() - _started_ms) if _started_ms > 0 else 0, "event": event, "details": DebugLog.safe(details)})
	if _events.size() > MAX_EVENTS: _events.pop_front()

func _notice(value: String) -> void:
	if not is_instance_valid(status_label): return
	var safe := str(DebugLog.safe(value))
	status_label.text = safe if safe.length() <= 360 else safe.left(320) + "… See Debug report for the full details."

func _raw_report_snapshot() -> Dictionary:
	var snapshot: Dictionary = {
		"report": "LabVolt Animation World", "version": 1,
		"captured_at": Time.get_datetime_string_from_system(true), "build": DebugLog.build_info(),
		"status": _run_status, "mode": _run_mode, "input_text": _run_input, "ui_run_serial": _report_serial,
		"settings": _settings_snapshot, "generation": _result,
		"validation_status": _validation_status(), "validation": _current_validation(),
		"playback": playback.report_snapshot() if is_instance_valid(playback) else {},
		"renderer": {"geometry_builds": renderer.geometry_builds, "checkpoint_updates": renderer.checkpoint_updates,"stage_pixels":preview.size,"authored_pixels":[1600,700],"display_scale":renderer.scale.x,"enlarged_view":_stage_enlarged,"subtitle_pixels":subtitle_panel.size,"caption_font_pixels":subtitle.get_theme_font_size("font_size")} if is_instance_valid(renderer) else {},
		"events": _events.duplicate(true),
		"scope": "This standalone run uses the production presentation pipeline. Reports omit credentials, callbacks, and raw audio."
	}
	if not _candidate_preview_id.is_empty():
		snapshot.selected_candidate_id = _candidate_preview_id
		snapshot.original_completion = Diagnostics.completion(_result)
		snapshot.generation = _result.duplicate(true)
		snapshot.generation.ok = false
		snapshot.generation.playable_preview = true
		snapshot.generation.preview_items = playback.diagnostic_items()
		snapshot.generation.diagnostics = _result.get("diagnostics", {}).duplicate(true)
		snapshot.generation.diagnostics.coverage = {"planned": 1, "available": 1, "approved": 0}
		snapshot.generation.errors = ["Selected recorded candidate is diagnostic only and has not been approved."]
	if not _imported_package.is_empty():
		var original: Dictionary = _imported_package.get("report", {})
		snapshot.original_report = original.get("original_report", original)
		snapshot.import_omissions = _imported_package.get("import_omissions", [])
	return snapshot

func report_snapshot() -> Dictionary:
	return DebugLog.safe(_raw_report_snapshot())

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

func _copy_summary() -> void:
	DisplayServer.clipboard_set(Diagnostics.summary(report_snapshot()))
	export_notice.text = "Summary copied."

func _export_full_pressed() -> void:
	if _exporting or _closing: return
	_exporting = true
	cancel_export_button.show()
	export_progress.value = 0
	export_progress.show()
	export_notice.text = "Preparing the exact animation and diagnostic evidence…"
	_debug_job = DebugJob.new()
	client.add_child(_debug_job)
	_debug_job.progress.connect(func(message: String, fraction: float):
		if _closing: return
		export_notice.text = message
		export_progress.value = clampf(fraction, 0., 1.) * 100.)
	_debug_job.completed.connect(_full_export_finished)
	_debug_job.start(self, _raw_report_snapshot(), playback.diagnostic_items(), playback.diagnostic_timeline(), _review_images, ProjectSettings.globalize_path(REPORT_FOLDER))

func _full_export_finished(result: Dictionary) -> void:
	_debug_job = null
	_exporting = false
	if _closing: return
	cancel_export_button.hide()
	export_progress.hide()
	if result.get("ok", false):
		_last_package_path = str(result.path)
		export_notice.text = "Saved %s · %d captured frames. Upload this single ZIP for investigation." % [_last_package_path.get_file(), int(result.get("frames", 0))]
		_record_event("full_debug_export", {"source_run_serial": result.get("source_run_serial", -1), "frames": result.get("frames", 0), "captures": result.get("manifest", {}).get("captures", []), "audio_included": false})
	else: export_notice.text = str(result.get("error", "Full debug export failed."))

func _cancel_export() -> void:
	if is_instance_valid(_debug_job): _debug_job.cancel()
	export_notice.text = "Canceling debug export…"

func _open_recovery_folder() -> void:
	var path:=ProjectSettings.globalize_path(Journal.ROOT)
	var created:=DirAccess.make_dir_recursive_absolute(path)
	if created!=OK:
		export_notice.text="Could not create recovery folder: "+error_string(created);return
	var opened:=OS.shell_open(path)
	if opened!=OK:export_notice.text="Could not open recovery folder: "+error_string(opened)

func _recover_latest_draft() -> void:
	if _generating or _example_pending or _exporting or _closing:
		_notice("Stop the active operation before recovering a local draft.");return
	var recovered:=Journal.recover_latest()
	if not recovered.ok:
		export_notice.text=str(recovered.error);return
	var item: Dictionary=recovered.item
	playback.reset_for_generation()
	_generation_serial+=1;_report_serial=_generation_serial
	_generation_session=null;_candidate_preview_id="";_last_package_path=""
	_run_input=str(item.narration);_run_mode="segment";_run_status="imported_diagnostic"
	_started_ms=Time.get_ticks_msec();_events.clear();_review_images.clear()
	_settings_snapshot={"provider":"offline","recovered_journal":true,"imported_speech_requested":false}
	_imported_package={"timeline":{},"candidate_scenes":[{"id":"recovered","scene_id":"scene_1","kind":"journal_candidate","source":{"slide":item.slide,"narration":item.narration}}],"files":{}}
	var reason: String="Recovered local candidate — not independently approved. Source: "+str(recovered.folder.get_file())+"/"+str(recovered.event)
	_result={"ok":false,"imported_debug":true,"playable_preview":true,"preview_items":[item],"narration":item.narration,"errors":[reason],"diagnostics":{"pipeline":"local_journal_recovery","recovery_folder":recovered.folder,"recovery_event":recovered.event,"coverage":{"planned":1,"available":1,"approved":0},"scene_ledger":[{"id":"scene_1","goal":"Recovered diagnostic","status":"diagnostic_only","available":true,"errors":[reason]}]}}
	input_field.text=_run_input
	_refresh_scene_overview()
	export_notice.text="Recovered a structurally safe local draft. No provider request was made."
	tabs.current_tab=0
	_start_playback()

func _show_import_dialog() -> void:
	if _generating or _example_pending or _closing:
		_notice("Stop the current generation before importing a diagnostic animation.")
		return
	import_dialog.popup_centered_ratio(.8)

func _import_debug_animation(path: String) -> void:
	if _generating or _example_pending or _closing: return
	var import_serial := _generation_serial
	export_notice.text = "Checking the diagnostic package and its scene data…"
	await get_tree().process_frame
	if _closing or not is_inside_tree() or _generating or _example_pending or import_serial != _generation_serial: return
	var imported := Diagnostics.import_package(path)
	if not imported.get("ok", false):
		export_notice.text = "Import failed: " + str(imported.get("error", "Invalid debug package."))
		return
	_awaiting_first_voice = false
	playback.reset_for_generation()
	_candidate_preview_id = ""
	_imported_package = imported
	_generation_session = null
	_generation_serial += 1
	_report_serial = _generation_serial
	_last_package_path = path
	var original: Dictionary = imported.get("report", {})
	_run_input = str(original.get("input_text", "Imported diagnostic animation"))
	_run_mode = str(original.get("mode", "segment"))
	_run_status = "imported_diagnostic"
	_started_ms = Time.get_ticks_msec()
	_settings_snapshot = {"provider": "offline", "audio_included": false, "imported_speech_requested": false}
	var recorded_rate := float(imported.timeline.get("playback_rate", .85))
	# The saved rate is part of the viewing timeline; retain it on initial import.
	# Later user changes still use the normal supported playback-speed bounds.
	speed.max_value = 1.25
	speed.value = clampf(recorded_rate, .65, 1.25)
	_events.clear()
	_review_images = imported.get("review_images", []).duplicate(true)
	var diagnostic: Dictionary = imported.get("diagnostics", {}).duplicate(true)
	var original_coverage: Dictionary = diagnostic.get("coverage", {}).duplicate(true)
	var ledger: Array = diagnostic.get("scene_ledger", []).duplicate(true)
	if ledger.is_empty():
		for row in imported.animation.get("scenes", []):
			ledger.append({"id": row.id, "status": row.get("status", "unknown"), "goal": row.get("source", {}).get("title", "Imported scene"), "errors": imported.errors})
	for row in ledger:
		var available: bool = imported.items.any(func(item): return item.get("scene_id") == row.get("id"))
		row.reported_status = row.get("status", "unknown")
		row.status = "diagnostic_only" if available else row.get("status", "unavailable")
		row.available = available
		row.imported_debug = true
	diagnostic.scene_ledger = ledger
	diagnostic.coverage = {"planned": maxi(ledger.size(), int(original_coverage.get("planned", 0))), "available": imported.items.size(), "approved": 0, "missing_objectives": original_coverage.get("missing_objectives", [])}
	diagnostic.imported_manifest = imported.manifest
	diagnostic.original_coverage = original_coverage
	_result = {"ok": false, "imported_debug": true, "playable_preview": not imported.items.is_empty(), "partial_preview": imported.items.size() < ledger.size(), "preview_items": imported.items,
		"narration": " ".join(imported.items.map(func(item): return str(item.narration))), "errors": ["Imported diagnostic data has not been independently approved; no classroom credit is awarded."],
		"diagnostics": diagnostic}
	input_field.text = _run_input
	_refresh_scene_overview()
	_refresh_controls()
	export_notice.text = "Animation ZIP loaded. Replay is silent by default. Generate TTS on the Animation tab to speak the exact imported narration."
	if _playable():
		tabs.current_tab = 0
		_start_playback()
	else:
		renderer.hide()
		progress_panel.hide()
		empty_preview.text = "This diagnostic package contains no safely playable scenes. Inspect the retained sources and validation issues in Scenes and Objects."
		empty_preview.show()
		_set_subtitle("No safe animation is available in this diagnostic package.")
		tabs.current_tab = 2
		scene_detail.text = "No safe playable scenes in this package.\n\n" + JSON.stringify(imported.get("report", {}), "\t")

func _view_captured_frames() -> void:
	if _last_package_path.is_empty():
		export_notice.text = "Export or import a full debug package first."
		return
	var package := Diagnostics.import_package(_last_package_path)
	if not package.get("ok", false):
		export_notice.text = "Could not read captured frames: " + str(package.get("error", "Invalid package."))
		return
	var result := Diagnostics.write_frame_viewer(package, ProjectSettings.globalize_path(REPORT_FOLDER))
	if result.get("ok", false):
		var error := OS.shell_open(result.path)
		if error != OK: export_notice.text = "Viewer saved, but could not open it: " + error_string(error)
	else: export_notice.text = str(result.get("error", "Could not create the frame viewer."))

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
	if is_instance_valid(_debug_job): _debug_job.cancel()
	_cancel_example()
	_generation_serial += 1
	if is_instance_valid(_generation_job): _generation_job.cancel()
	if is_instance_valid(playback): playback.stop()
	closed.emit()

func _exit_tree() -> void:
	_closing = true
	if is_instance_valid(_debug_job): _debug_job.cancel()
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
