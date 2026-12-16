extends VBoxContainer

const Editor = preload("res://scripts/ui/paper_workspace/equations/editor.gd")
const Parser = preload("res://scripts/ui/paper_workspace/equations/parser.gd")
const View = preload("res://scripts/campus/items/calculator_graph_view.gd")
const MathEngine = preload("res://scripts/campus/computers/CalculatorMath.cs")
const SAVE_PATH := "user://calculator_graphs.cfg"
const MAX_ROWS := 20

const EDITOR_CONTROLS := "Click an equation to select it, then type or use the keypad.\n← / → Move the caret. ↑ / ↓ Move within an equation or between rows.\nHome / End Jump to either end. Backspace / Delete Erase.\nEnter Run. Ctrl+Z Undo. Ctrl+Y or Ctrl+Shift+Z Redo."

var storage_key := "calculator"
var mode := -1
var editors: Array[Control] = []
var entries: VBoxContainer
var scroll: ScrollContainer
var plot: Control
var feedback: Label
var controls_hint: Label
var bound_controls: HBoxContainer
var bound_fields: Array[LineEdit] = []
var active: Control
var ink := Color.WHITE
var save_pending := false
var refresh_timer: Timer
var save_timer: Timer

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	var split := HBoxContainer.new()
	split.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(split)

	scroll = ScrollContainer.new()
	scroll.custom_minimum_size.x = 135
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = .75
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	split.add_child(scroll)
	entries = VBoxContainer.new()
	entries.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(entries)

	plot = View.new()
	plot.custom_minimum_size = Vector2(190, 104)
	plot.size_flags_horizontal = SIZE_EXPAND_FILL
	plot.engine = MathEngine.new()
	plot.owns_engine = true
	split.add_child(plot)

	controls_hint = Label.new()
	controls_hint.text = "Keyboard & mouse controls"
	controls_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	controls_hint.mouse_default_cursor_shape = Control.CURSOR_HELP
	controls_hint.add_theme_font_size_override("font_size", 11)
	controls_hint.add_theme_color_override("font_color", ink)
	add_child(controls_hint)

	feedback = Label.new()
	feedback.clip_text = true
	feedback.add_theme_color_override("font_color", ink)
	feedback.add_theme_font_size_override("font_size", 11)
	add_child(feedback)
	feedback.hide()

	refresh_timer = Timer.new()
	refresh_timer.one_shot = true
	refresh_timer.wait_time = .045
	refresh_timer.timeout.connect(_refresh)
	add_child(refresh_timer)
	save_timer = Timer.new()
	save_timer.one_shot = true
	save_timer.wait_time = .2
	save_timer.timeout.connect(_save)
	add_child(save_timer)

func _exit_tree() -> void:
	_save()

func show_mode(next: int) -> void:
	_save()
	refresh_timer.stop()
	mode = next
	active = null
	for editor in editors:
		var row := editor.get_parent()
		entries.remove_child(row)
		row.queue_free()
	editors.clear()
	feedback.hide()
	visible = mode >= 0
	bound_controls.visible = mode in [0, 1]
	if mode < 0:
		return
	plot.engine.SetGraphRows([], mode)
	plot.set_mode(mode)
	_sync_bound_fields()
	controls_hint.tooltip_text = plot.mouse_controls() + "\n\n" + EDITOR_CONTROLS
	var save := ConfigFile.new()
	save.load(SAVE_PATH)
	var saved: Variant = save.get_value(storage_key, str(mode), [])
	if saved is Array:
		for source in saved.slice(0, MAX_ROWS):
			if source is String and not source.strip_edges().is_empty():
				_add_row(source.left(512))
	if editors.is_empty():
		_add_row("")
	_select(editors[0])
	editors[0].grab_focus()
	_refresh.call_deferred()

func build_bound_controls() -> HBoxContainer:
	bound_controls = HBoxContainer.new()
	bound_controls.hide()
	var label := Label.new()
	label.name = "BoundsLabel"
	label.add_theme_font_size_override("font_size", 12)
	bound_controls.add_child(label)
	for index in 2:
		var field := LineEdit.new()
		field.size_flags_horizontal = SIZE_EXPAND_FILL
		field.add_theme_font_size_override("font_size", 13)
		field.max_length = 40
		field.placeholder_text = "From" if index == 0 else "To"
		field.accessibility_name = "Integral start" if index == 0 else "Integral end"
		field.text_submitted.connect(func(_value: String):_commit_bound(index))
		field.focus_exited.connect(_commit_bound.bind(index))
		bound_controls.add_child(field)
		bound_fields.append(field)
	plot.bounds_changed.connect(_sync_bound_fields)
	return bound_controls

func _bound_text(index: int) -> String:
	var value: float = plot.bound_at(index)
	return String.num(value, 7) if is_finite(value) else ""

func _sync_bound_fields() -> void:
	bound_controls.get_node("BoundsLabel").text = "θ bounds (rad)" if mode == 1 else "x bounds"
	for index in bound_fields.size():
		var field := bound_fields[index]
		field.text = _bound_text(index)
		field.theme_type_variation = &"LineEdit"
		field.tooltip_text = "Enter a number or expression, then press Enter."

func _commit_bound(index: int) -> void:
	if mode not in [0, 1]:
		return
	var field := bound_fields[index]
	var source := field.text.strip_edges()
	if source == _bound_text(index):
		return
	if source.is_empty():
		plot.set_bound(index, INF)
		return
	var parsed := Parser.new().parse(source)
	var outcome: Dictionary = plot.engine.Calculate(parsed.tree, "evaluate", false, "rad") if parsed.ok else {}
	var value := float(outcome.get("real", NAN))
	if not is_finite(value) or (mode == 1 and (value < 0 or value > TAU + 0.000001)):
		field.theme_type_variation = &"ErrorLineEdit"
		field.tooltip_text = "Enter a finite angle from 0 to 2π radians." if mode == 1 else "Enter a finite x-coordinate."
		return
	plot.set_bound(index, minf(value, TAU) if mode == 1 else value)

func _add_row(source: String) -> Control:
	var row := PanelContainer.new()
	entries.add_child(row)
	var editor := Editor.new()
	editor.ink = ink
	editor.caret_ink = ink
	editor.font_size = 16
	editor.follow_caret = true
	editor.empty_source = ""
	editor.highlight_empty_caret = false
	editor.clip_contents = true
	editor.accessibility_name = "Graph equation"
	editor.custom_minimum_size.y = 24
	editor.text = source
	row.add_child(editor)
	editors.append(editor)
	editor.focus_entered.connect(_select.bind(editor))
	editor.vertical_edge.connect(_navigate.bind(editor))
	editor.finish_requested.connect(func(run: bool):
		if run:press("RUN"))
	editor.text_changed.connect(_changed)
	return editor

func _select(editor: Control) -> void:
	if editor == active or not editors.has(editor):
		return
	var previous := active
	active = editor
	if is_instance_valid(previous) and previous.text.strip_edges().is_empty():
		editors.erase(previous)
		var row := previous.get_parent()
		entries.remove_child(row)
		row.queue_free()
	for i in editors.size():
		var background := StyleBoxFlat.new()
		background.bg_color = Color(ink, .10 if editors[i] == active else .045)
		background.border_color = View.COLORS[i % View.COLORS.size()]
		background.border_width_left = 3
		background.content_margin_left = 7
		background.content_margin_right = 3
		editors[i].get_parent().add_theme_stylebox_override("panel", background)
	plot.select_row(editors.find(active))
	if is_instance_valid(previous) and previous.is_queued_for_deletion():
		_refresh()
	else:
		refresh_timer.start()

func _navigate(direction: int, editor: Control) -> void:
	var position := editors.find(editor)
	if position < 0:
		return
	var next := position + direction
	if next == editors.size() and editors.size() < MAX_ROWS and not editor.text.strip_edges().is_empty():
		_add_row("")
	if next in range(editors.size()):
		editors[next].grab_focus()

func _changed() -> void:
	save_pending = true
	save_timer.start()
	refresh_timer.start()

func _save() -> void:
	if not save_pending or mode < 0:
		return
	var save := ConfigFile.new()
	save.load(SAVE_PATH)
	var sources: Array[String] = []
	for editor in editors:
		if not editor.text.strip_edges().is_empty():
			sources.append(editor.text.left(512))
	save.set_value(storage_key, str(mode), sources)
	if save.save(SAVE_PATH) == OK:
		save_pending = false

func _refresh() -> void:
	if mode < 0:
		return
	var trees := []
	var parse_errors: Array[String] = []
	for editor in editors:
		var source: String = editor.text
		var balance := source.count("(") - source.count(")")
		var parsed := Parser.new().parse(source + ")".repeat(clampi(balance, 0, 24)))
		trees.append(parsed.tree if parsed.ok and not "□" in source else {})
		parse_errors.append(parsed.error if not parsed.ok and not source.strip_edges().is_empty() else "")
	var errors: Array = plot.engine.SetGraphRows(trees, mode)
	var index := editors.find(active)
	plot.selected = index
	plot.replot()
	var message: String = parse_errors[index] if not parse_errors[index].is_empty() else errors[index]
	feedback.text = message
	feedback.tooltip_text = message
	feedback.visible = not message.is_empty()

func press(key: String) -> void:
	if not is_instance_valid(active):
		return
	active.grab_focus()
	match key:
		"↑", "↓": active.move_vertical(-1 if key == "↑" else 1)
		"←", "→": active.move_horizontal(-1 if key == "←" else 1)
		"AC":
			active.text = ""
			_changed()
		"DEL": active.delete_at_caret(true, true)
		"RUN", "∫", "d/dx", "Factor": _append_operation(key)
		"Equality": active.insert_text_at_caret("=")
		"sin", "cos", "tan", "asin", "acos", "atan", "ln", "log": active.insert_text_at_caret(key + "(")
		"x²":
			active.insert_text_at_caret("^2")
			active.move_horizontal(1)
		"xʸ": active.insert_text_at_caret("^")
		"1/x", "⁻¹", "±":
			active.text = ("-(" if key == "±" else "1/(") + active.text + ")"
			_changed()
		_:
			var value: String = {"×":"*", "÷":"/", "−":"-", "%":"/100"}.get(key, key)
			if value.length() == 1 or key in ["%", "ⁿ√"]:
				active.insert_text_at_caret(value)

func _append_operation(key: String) -> void:
	_refresh()
	if editors.size() >= MAX_ROWS:
		feedback.text = "Equation limit reached (20)."
	else:
		var operation: String = {"RUN":"auto", "∫":"integrate", "d/dx":"differentiate", "Factor":"factor"}[key]
		var result: Dictionary = plot.engine.GraphOperation(editors.find(active), operation)
		if result.has("text"):
			_add_row(result.text).grab_focus()
			_changed()
			_refresh()
			return
		feedback.text = result.error
	feedback.tooltip_text = feedback.text
	feedback.show()
