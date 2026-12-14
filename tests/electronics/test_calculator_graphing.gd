extends SceneTree

const Calculator = preload("res://scripts/scientific_calculator.gd")
const Equipment = preload("res://scripts/campus/items/equipment_configuration.gd")
const Parser = preload("res://scripts/ui/paper_workspace/equations/parser.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(15).timeout.connect(func():quit(1))
	var options := Equipment.defaults(Equipment.CALCULATOR)
	options.hardware.equation = 1
	options.hardware.algebra = 1
	for index in Equipment.GRAPH_MASKS.size():
		options.hardware.graph = index
		var mask: int = Equipment.GRAPH_MASKS[index]
		var graph_cost := 0
		for mode in 3:
			if mask & (1 << mode):graph_cost += Equipment.GRAPH_PRICES[mode]
		assert(Equipment.quote(Equipment.CALCULATOR, 10, options).hardware_cost == 27 + graph_cost)

	options.hardware.graph = 7
	var calculator := _open(options)
	assert(calculator.graph_mode == -1)
	assert(calculator.normal_lcd.get_parent().custom_minimum_size.y == 144)
	assert(calculator.graph_button == null)
	calculator.press(Equipment.Keypad.GRAPH_MODE)
	assert(calculator.graph_mode == -1)
	_close_calculator(calculator)
	var graph_key: String = Equipment.Keypad.GRAPH_MODE
	assert(graph_key in Equipment.Keypad.available())
	assert(not Equipment.Keypad.unlocked(graph_key, {"graph":0}))
	assert(Equipment.Keypad.span(graph_key) == 2)
	var old_layout := options.duplicate(true)
	old_layout.keypad[2] = graph_key
	old_layout.keypad[3] = "9"
	assert(Equipment.quote(Equipment.CALCULATOR, 10, old_layout).is_empty())
	assert(not Equipment.quote(Equipment.CALCULATOR, 10, old_layout, true).is_empty())
	var widened := Equipment.Keypad.display_slots(old_layout.keypad, 7, true)
	assert(widened[3] == "9" and Equipment.Keypad.spans_fit(widened, 7))
	options.keypad[3] = graph_key
	assert(not Equipment.quote(Equipment.CALCULATOR, 10, options).is_empty())
	calculator = _open(options)
	assert(calculator.graph_button.get_parent().name == &"Keypad")
	assert(calculator.graph_button.get_meta("keypad_span") == 2)
	assert(not calculator.graph_button.get_parent().get_child(4).visible)
	calculator.graph_button.pressed.emit()
	assert(calculator.graph_mode == 1)
	calculator.graph_button.pressed.emit()
	assert(calculator.graph_mode == 2)
	calculator.graph_button.pressed.emit()
	assert(calculator.graph_mode == -1)
	_close_calculator(calculator)

	options.hardware.graph = 2
	calculator = _open(options)
	calculator.graph_button.pressed.emit()
	await process_frame
	await process_frame
	var workspace = calculator.graph_workspace
	assert(workspace.editors.size() == 1)
	assert(workspace.find_children("*", "Button", true, false).is_empty())
	assert(workspace.plot.size.y >= 104)
	assert(workspace.scroll.size.y >= 104)
	assert(workspace.controls_hint.tooltip_text.contains("Ctrl+Shift+Z"))
	assert(workspace.controls_hint.tooltip_text.contains("x-axis"))
	for key in ["a", "=", "2", "↓", "y", "=", "a", "x"]:
		calculator.press(key)
	workspace._refresh()
	assert(workspace.editors.size() == 2 and workspace.active.text == "y=ax")
	var graph = workspace.plot
	var region: Dictionary = graph.engine.GraphRegion(1, Vector2.ZERO, Vector2(2, 0))
	assert(absf(region.total - 4.0) < .001)

	var legacy: PackedVector3Array = graph.engine.Curve(Parser.new().parse("y=2x").tree, 0, "rad", 10)
	graph.engine.SampleGraph(Vector2(-10, 10), Vector2(-10, 10), 40)
	var projected: Array = graph.engine.ProjectGraph(Vector2.ZERO, 1.0, Basis.IDENTITY, Vector3.ZERO, 22.0)
	for i in legacy.size():
		assert(projected[1][i].is_equal_approx(Vector2(legacy[i].x, -legacy[i].y)))
	calculator.press("↓")
	assert(workspace.editors.size() == 3)
	calculator.press("↑")
	assert(workspace.editors.size() == 2)
	calculator.press("d/dx")
	assert(workspace.editors.size() == 3 and workspace.active.text == "y = 2")
	calculator.press("∫")
	assert(workspace.editors.size() == 4 and workspace.active.text == "y = 2x")
	calculator.press("RUN")
	assert(workspace.editors.size() == 5 and workspace.active.text == "y = 2x")
	_row(workspace, "y=x^2-1")
	calculator.press("Factor")
	assert(workspace.active.text.contains("(x - 1)"))
	_row(workspace, "y=x^2")
	graph._place_bound(graph._point(Vector3(-1, 0, 0)))
	graph._place_bound(graph._point(Vector3(1, 0, 0)))
	assert(absf(graph.region.total - 2.0 / 3) < .001)
	var label: String = graph._area_label(graph._number(graph.region.total), graph.region.points, false)
	var offset_line := label.get_slice("\n", 1)
	assert(offset_line.begins_with("Area + y("))
	assert(absf(float(offset_line.get_slice("≈", 1)) - 5.0 / 3.0) < .001)

	var hit: Dictionary = graph.engine.HitGraph(graph._point(Vector3.ZERO), 50.0)
	assert(hit.feature == "Local minimum" and absf(hit.point.y) < .001)
	graph.bounds.clear()
	_row(workspace, "b=y/2")
	_row(workspace, "y=b+x")
	region = graph.engine.GraphRegion(workspace.editors.size() - 1, Vector2.ZERO, Vector2(2, 0))
	assert(absf(region.total - 4.0) < .001)
	_row(workspace, "x^2 + y^2 = 4")
	graph._place_bound(graph._point(Vector3(-2, 0, 0)))
	graph._place_bound(graph._point(Vector3(2, 0, 0)))
	assert(graph.region.between_branches and absf(graph.region.total - 4.0 * PI) < .005)
	assert(is_equal_approx(float(workspace.bound_fields[0].text), -2.0))
	assert(is_equal_approx(float(workspace.bound_fields[1].text), 2.0))
	workspace.bound_fields[0].text = "-1/2"
	workspace.bound_fields[0].text_submitted.emit("-1/2")
	assert(absf(graph.bound_at(0) + .5) < .0001)
	assert(graph.region.between_branches and graph.region.total < 4.0 * PI)
	await process_frame
	graph.bounds.clear()
	for i in range(workspace.editors.size(), 20):
		_row(workspace, "y=1")
	calculator.press("↓")
	assert(workspace.editors.size() == 20)
	calculator.graph_button.pressed.emit()
	assert(calculator.graph_mode == 1 and workspace.editors.size() == 1)
	workspace.bound_fields[1].text = "π/2"
	workspace.bound_fields[1].text_submitted.emit("π/2")
	assert(is_inf(graph.bound_at(0)) and absf(graph.bound_at(1) - PI / 2) < .0001)
	_row(workspace, "r=2i")
	_row(workspace, "r=cos(θ)")
	assert(graph.engine.GraphOperation(1, "integrate").text.contains("sin"))
	region = graph.engine.GraphRegion(0, Vector2.ZERO, Vector2(PI, 0))
	assert(absf(region.total - TAU) < .001)
	calculator.graph_button.pressed.emit()
	assert(calculator.graph_mode == 2 and workspace.editors.size() == 1)
	assert(not workspace.bound_controls.visible)
	assert(workspace.controls_hint.tooltip_text.contains("Shift + right-drag to look around"))
	assert(workspace.controls_hint.tooltip_text.contains("Shift + left-drag to pan"))
	var drag := InputEventMouseMotion.new()
	drag.shift_pressed = true
	drag.relative = Vector2(12, 6)
	drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
	var initial_yaw: float = graph.yaw
	var initial_pitch: float = graph.pitch
	graph._gui_input(drag)
	assert(graph.yaw > initial_yaw and graph.pitch < initial_pitch)
	assert(graph.camera_target == Vector3.ZERO)
	var rotated := Vector2(graph.yaw, graph.pitch)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	graph._gui_input(drag)
	assert(Vector2(graph.yaw, graph.pitch).is_equal_approx(rotated))
	assert(graph.camera_target != Vector3.ZERO and graph.bounds.is_empty())
	_row(workspace, "a=x+y")
	_row(workspace, "z=a")
	region = graph.engine.GraphRegion(1, Vector2.ZERO, Vector2.ONE)
	assert(region.is_empty())
	graph._place_bound(graph.size * .5)
	assert(graph.bounds.is_empty())
	assert(graph.engine.GraphOperation(1, "integrate").has("text"))
	assert(not workspace.controls_hint.tooltip_text.contains("integral bounds"))
	calculator.graph_button.pressed.emit()
	assert(calculator.graph_mode == -1)
	_close_calculator(calculator)

	calculator = _open(options)
	for i in 2:calculator.graph_button.pressed.emit()
	workspace = calculator.graph_workspace
	assert(workspace.editors.size() == 2)
	assert(workspace.editors[0].text == "r=2i" and workspace.editors[1].text == "r=cos(θ)")
	_close_calculator(calculator)
	_test_implicit_curves()
	print("CALCULATOR_GRAPHING PASS")
	quit()

func _open(options: Dictionary) -> Control:
	var calculator := Calculator.new()
	calculator.graph_storage_key = "test-" + str(get_instance_id())
	calculator.equipment_options = options
	root.add_child(calculator)
	return calculator

func _row(workspace: Control, source: String) -> void:
	if not workspace.active.text.is_empty():
		workspace._add_row("").grab_focus()
	workspace.active.text = source
	workspace._changed()
	workspace._refresh()


func _close_calculator(calculator: Control) -> void:
	# Retain weak references only: the UI owns and explicitly disposes both engines.
	var math_ref: WeakRef=weakref(calculator.math_engine) if is_instance_valid(calculator.math_engine) else null
	var graph_ref: WeakRef=weakref(calculator.graph_workspace.plot.engine) if is_instance_valid(calculator.graph_workspace) and is_instance_valid(calculator.graph_workspace.plot.engine) else null
	calculator.free()
	assert(math_ref==null or math_ref.get_ref()==null,"Calculator native engine remained alive after disposal")
	assert(graph_ref==null or graph_ref.get_ref()==null,"Graph native engine remained alive after disposal")

func _test_implicit_curves() -> void:
	var engine := preload("res://scripts/campus/computers/CalculatorMath.cs").new()
	var parser := Parser.new()
	var trees := [parser.parse("x^2 + y^2 = 4").tree, parser.parse("x = 1").tree]
	assert(engine.SetGraphRows(trees, 0) == ["", ""])
	engine.SampleGraph(Vector2(-4, 4), Vector2(-4, 4), 40)
	var projection: Array = engine.ProjectGraph(Vector2.ZERO, 80., Basis.IDENTITY, Vector3.ZERO, 22.)
	assert(not projection[0].is_empty())
	for side in [-1, 1]:
		var hit: Dictionary = engine.HitGraph(Vector2(1.2, -1.6 * side) * 80, 60.)
		assert(hit.point.is_equal_approx(Vector3(1.2, 1.6 * side, 0)) or hit.point.distance_to(Vector3(1.2, 1.6 * side, 0)) < .004)
		assert(absf(hit.slope.x - (-.75 * side)) < .004)
		hit = engine.HitGraph(Vector2(.04, -2.0 * side) * 80, 60.)
		assert(hit.feature == ("Local minimum" if side < 0 else "Local maximum"))
		assert(hit.point.distance_to(Vector3(0, 2.0 * side, 0)) < .002)
		hit = engine.HitGraph(Vector2(1.03, -sqrt(3.0) * side) * 80, 60.)
		assert(hit.feature == "Intersection")
		assert(hit.point.distance_to(Vector3(1, sqrt(3.0) * side, 0)) < .002)

	var circle: Dictionary = engine.GraphRegion(0, Vector2(2, 0), Vector2(-2, 0))
	assert(circle.between_branches and absf(circle.total - 4.0 * PI) < .005)
	assert(circle.center.length() < .002)
	assert(circle.points.size() > 0 and circle.points.size() % 4 == 0)
	var middle: Dictionary = engine.GraphRegion(0, Vector2(-1, 0), Vector2(1, 0))
	assert(absf(middle.total - (2.0 * sqrt(3.0) + 4.0 * PI / 3.0)) < .005)
	for point: Vector3 in middle.points:
		assert(point.x >= -1.0 and point.x <= 1.0)
	var outside: Dictionary = engine.GraphRegion(0, Vector2(3, 0), Vector2(4, 0))
	assert(outside.total == 0.0 and outside.points.is_empty())
	engine.SampleGraph(Vector2(-2, 2), Vector2(-.75, .75), 40)
	circle = engine.GraphRegion(0, Vector2(-2, 0), Vector2(2, 0))
	assert(absf(circle.total - 4.0 * PI) < .005)

	var annulus := [parser.parse("(x^2+y^2-1)*(x^2+y^2-4)=0").tree]
	assert(engine.SetGraphRows(annulus, 0) == [""])
	engine.SampleGraph(Vector2(-4, 4), Vector2(-4, 4), 40)
	var ring: Dictionary = engine.GraphRegion(0, Vector2(-2, 0), Vector2(2, 0))
	assert(absf(ring.total - 3.0 * PI) < .005)
	for point: Vector3 in ring.points:
		if absf(point.x) < .5:
			assert(absf(point.y) > .8)

	var separated := [parser.parse("0 = (y^2 - 1)^2").tree]
	assert(engine.SetGraphRows(separated, 0) == [""])
	engine.SampleGraph(Vector2(-3, 5), Vector2(-2, 3), 40)
	engine.ProjectGraph(Vector2(17, 39), 80., Basis.IDENTITY, Vector3.ZERO, 22.)
	for side in [-1, 1]:
		var hit: Dictionary = engine.HitGraph(Vector2(177, 39 - side * 80), 60.)
		assert(hit.point.distance_to(Vector3(2, side, 0)) < .002)
	engine.Release()
