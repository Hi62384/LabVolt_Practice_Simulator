extends Control

signal bounds_changed

const COLORS := [Color("72ebd4"), Color("ffce72"), Color("aaaaff"), Color("fa91ba"), Color("91cafe"), Color("bce589")]
const GRID := Color("284454")
const AXIS := Color("547482")
var engine: RefCounted
var owns_engine := false
var kind := 0
var selected := 0
var bounds: Array[Vector2] = []
var region: Dictionary = {}
var pan := Vector2.ZERO
var zoom := 1.0
var yaw := -.7
var pitch := .55
var camera_target := Vector3.ZERO
var camera_distance := 22.0
var hover := Vector3.INF
var hover_text := ""
var projected: Array = []
var plot_timer := Timer.new()
var cursor_overlay := Control.new()

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and owns_engine and is_instance_valid(engine):
		engine.Release()
		engine=null

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_clear_hover)
	cursor_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cursor_overlay)
	cursor_overlay.draw.connect(_draw_hover)
	plot_timer.one_shot = true
	plot_timer.wait_time = .06
	add_child(plot_timer)
	plot_timer.timeout.connect(replot)
	resized.connect(_view_changed)

func set_mode(mode: int) -> void:
	kind = mode
	bounds.clear()
	region.clear()
	pan = Vector2.ZERO
	zoom = 1.0
	yaw = -.7
	pitch = .55
	camera_target = Vector3.ZERO
	camera_distance = 22.0
	projected.clear()
	_clear_hover()
	tooltip_text = mouse_controls()

func mouse_controls() -> String:
	var inspect := "Hover a curve to inspect coordinates, slope, and nearby features."
	match kind:
		1: return "Shift + left-drag to pan. Scroll to zoom.\nLeft-click two angles to set integral bounds, or enter exact From and To values.\n" + inspect
		2: return "Shift + right-drag to look around. Shift + left-drag to pan.\nScroll to move forward or backward.\nHover a surface to inspect coordinates and slopes."
		_: return "Shift + left-drag to pan. Scroll to zoom.\nLeft-click two points on the x-axis to set integral bounds, or enter exact From and To values.\n" + inspect

func select_row(row: int) -> void:
	selected = row
	_update_region()

func replot() -> void:
	if engine == null or not is_visible_in_tree() or size.x < 1.0 or size.y < 1.0:
		return
	var span := size / (2.0 * _scale())
	var center := Vector2(-pan.x, pan.y) / _scale()
	var x_range := Vector2(center.x - span.x, center.x + span.x)
	var y_range := Vector2(center.y - span.y, center.y + span.y)
	if kind == 2:
		x_range = Vector2(-10, 10) + Vector2.ONE * snappedf(camera_target.x, 2)
		y_range = Vector2(-10, 10) + Vector2.ONE * snappedf(camera_target.y, 2)
	engine.SampleGraph(x_range, y_range, maxf(center.abs().length() + span.length() * 8, 10000.0))
	_reproject()
	_update_region()

func _view_changed() -> void:
	_clear_hover()
	_reproject()
	if is_visible_in_tree():
		plot_timer.start()

func _update_region() -> void:
	region = engine.GraphRegion(selected, bounds[0], bounds[1]) if bounds.size() == 2 and bounds[0].is_finite() and bounds[1].is_finite() else {}
	queue_redraw()

func _scale() -> float:
	return maxf(1, minf(size.x, size.y)) * .044 * zoom

func _camera_basis() -> Basis:
	var forward := Vector3(cos(pitch) * sin(yaw), cos(pitch) * cos(yaw), -sin(pitch))
	var right := Vector3(cos(yaw), -sin(yaw), 0)
	return Basis(right, right.cross(forward), -forward)

func _point(world: Vector3) -> Vector2:
	if not world.is_finite():
		return Vector2.INF
	if kind != 2:
		return size * .5 + pan + Vector2(world.x, -world.y) * _scale()
	var local := (world - camera_target) * _camera_basis()
	var depth := camera_distance - local.z
	if depth < .1:
		return Vector2.INF
	return size * .5 + Vector2(local.x, -local.y) * _scale() * 22.0 / depth

func _reproject() -> void:
	if engine != null:
		projected = engine.ProjectGraph(size * .5 + pan, _scale(), _camera_basis(), camera_target, camera_distance)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
			if kind == 2:
				camera_distance = clampf(camera_distance / factor, 2.0, 100.0)
			else:
				var anchor: Vector2 = event.position - size * .5
				var previous := zoom
				zoom = clampf(zoom * factor, .05, 200.0)
				pan = anchor + (pan - anchor) * zoom / previous
			_view_changed()
			accept_event()
		elif kind != 2 and event.button_index == MOUSE_BUTTON_LEFT and not event.shift_pressed:
			_place_bound(event.position)
			accept_event()
	elif event is InputEventMouseMotion:
		if kind == 2 and event.shift_pressed and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw += event.relative.x * .01
			pitch = clampf(pitch - event.relative.y * .01, -1.5, 1.5)
			_view_changed()
			accept_event()
		elif event.shift_pressed and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if kind == 2:
				var camera := _camera_basis()
				camera_target += (-camera.x * event.relative.x + camera.y * event.relative.y) * camera_distance / (22.0 * _scale())
			else:
				pan += event.relative
			_view_changed()
			accept_event()
		else:
			_inspect(event.position)

func _place_bound(position: Vector2) -> void:
	if kind == 2:
		return
	var world := (position - size * .5 - pan) / _scale()
	var bound := Vector2(world.x, 0)
	if kind == 0 and absf(world.y) * _scale() > 9:
		return
	if kind == 1:
		bound.x = fposmod(atan2(-world.y, world.x), TAU)
	for index in 2:
		if not is_finite(bound_at(index)):
			set_bound(index, bound.x)
			return
	bounds.clear()
	set_bound(0, bound.x)

func bound_at(index: int) -> float:
	return bounds[index].x if index < bounds.size() else INF

func set_bound(index: int, value: float) -> void:
	while bounds.size() <= index:
		bounds.append(Vector2.INF)
	bounds[index] = Vector2(value, 0) if is_finite(value) else Vector2.INF
	_update_region()
	bounds_changed.emit()

func _clear_hover() -> void:
	hover = Vector3.INF
	cursor_overlay.queue_redraw()

func _inspect(mouse: Vector2) -> void:
	_clear_hover()
	# The C# sampler and hit tester use the same screen projection as the renderer.
	var hit: Dictionary = engine.HitGraph(mouse, minf(size.x, size.y) * .5)
	if hit.is_empty():
		return
	hover = hit.point
	var slope: Vector3 = hit.slope
	var values := "x %s   y %s" % [_number(hover.x), _number(hover.y)]
	if kind == 2:
		hover_text = values + "   z %s\n∂z/∂x %s   ∂z/∂y %s" % [_number(hover.z), _number(slope.x), _number(slope.y)]
	elif kind == 1:
		var complex_point := Vector2(hover.x, hover.y)
		hover_text = "θ %s rad   |r| %s   arg %s rad\n" % [_number(hover.z), _number(complex_point.length()), _number(complex_point.angle())] + values + "   slope " + _number(slope.x)
	else:
		hover_text = values + "   slope " + _number(slope.x)
	if not str(hit.feature).is_empty():
		hover_text += "\n" + str(hit.feature)

func _number(value: float) -> String:
	return str(snappedf(value, .0001)) if is_finite(value) else "undefined"

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0b2334"))
	_draw_grid()
	_draw_region()
	for row in projected.size():
		var color: Color = COLORS[row % COLORS.size()]
		var line := PackedVector2Array()
		for point in projected[row]:
			if not point.is_finite() or (not line.is_empty() and point.distance_to(line[-1]) > minf(size.x, size.y) * .5):
				if line.size() > 1:draw_polyline(line, color, 2.0 if row == selected else 1.2, true)
				line.clear()
			if point.is_finite():line.append(point)
		if line.size() > 1:draw_polyline(line, color, 2.0 if row == selected else 1.2, true)

func _draw_hover() -> void:
	if hover.is_finite():
		var marker := _point(hover)
		cursor_overlay.draw_circle(marker, 4, Color.WHITE)
		_note(marker + Vector2(8, -26), hover_text, cursor_overlay)

func _draw_grid() -> void:
	var center := size * .5 + pan
	if kind == 2:
		for i in range(-5, 6):
			var n := i * 2.0
			_line(Vector3(-10, n, 0), Vector3(10, n, 0), AXIS if i == 0 else GRID)
			_line(Vector3(n, -10, 0), Vector3(n, 10, 0), AXIS if i == 0 else GRID)
		_line(Vector3.ZERO, Vector3(0, 0, 10), AXIS)
		for axis in [Vector3(10, 0, 0), Vector3(0, 10, 0), Vector3(0, 0, 10)]:
			var tip := _point(axis)
			if tip.is_finite():draw_string(ThemeDB.fallback_font, tip, ["x", "y", "z"][axis.max_axis_index()])
		return
	var unit := pow(10, floorf(log(42.0 / _scale()) / log(10.0)))
	var spacing := unit * _scale()
	if spacing < 16.0:
		spacing *= 5.0
		unit *= 5.0
	if kind == 1:
		var reach := (size + center.abs()).length()
		var first := maxf(1.0, floorf(center.distance_to(center.clamp(Vector2.ZERO, size)) / spacing))
		for ring in range(int(first), mini(int(reach / spacing) + 1, int(first) + 100)):
			draw_arc(center, ring * spacing, 0, TAU, 96, GRID, 1, true)
		for index in 12:
			var angle := TAU * index / 12.0
			draw_line(center, center + Vector2.from_angle(-angle) * reach, AXIS if index % 3 == 0 else GRID)
	else:
		for x in range(int(fposmod(center.x, spacing)), int(size.x), maxi(1, int(spacing))):
			draw_line(Vector2(x, 0), Vector2(x, size.y), GRID)
		for y in range(int(fposmod(center.y, spacing)), int(size.y), maxi(1, int(spacing))):
			draw_line(Vector2(0, y), Vector2(size.x, y), GRID)
		draw_line(Vector2(center.x, 0), Vector2(center.x, size.y), AXIS)
		draw_line(Vector2(0, center.y), Vector2(size.x, center.y), AXIS)

func _draw_region() -> void:
	for bound in bounds:
		if not bound.is_finite():continue
		if kind == 1:
			var ray := Vector2.from_angle(bound.x) * (size.length() + pan.length()) / _scale()
			_line(Vector3.ZERO, Vector3(ray.x, ray.y, 0), Color.WHITE)
		else:
			var marker := _point(Vector3(bound.x, bound.y, 0))
			if marker.is_finite():draw_circle(marker, 4, Color.WHITE)
	if region.is_empty():
		return
	var points: PackedVector3Array = region.points
	var shade: Color = Color(COLORS[selected % COLORS.size()], .25)
	var between_branches: bool = region.get("between_branches", false)
	if between_branches:
		_draw_branch_area(points, shade)
	else:
		_draw_area(points, shade)
	var mid := (bounds[0] + bounds[1]) * .5
	var center := Vector3(mid.x, mid.y, 0)
	if between_branches:
		center = region.center
	elif not points.is_empty():
		var point := points[points.size() / 2]
		if point.is_finite():
			center = Vector3(point.x if kind == 0 else point.x * .5, point.y * .5, 0)
	var total := _number(region.total)
	var label := _area_label(total, points, between_branches)
	var position := _point(center)
	if position.is_finite():_note(position, label, self)

func _area_label(total: String, points: PackedVector3Array, between_branches: bool) -> String:
	if not is_finite(region.total):
		return "Integral undefined"
	var label := "Area ≈ %s" % total
	if kind == 0 and not between_branches and not points.is_empty() and points[0].is_finite():
		label += "\nArea + y(%s) ≈ %s" % [_number(points[0].x), _number(region.total + points[0].y)]
	return label

func _draw_branch_area(points: PackedVector3Array, shade: Color) -> void:
	if points.is_empty():
		return
	var vertices := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(0, points.size(), 4):
		for j in 4:
			vertices.append(_point(points[i + j]))
		indices.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	colors.fill(shade)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, vertices, colors)

func _draw_area(points: PackedVector3Array, shade: Color) -> void:
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		if not a.is_finite() or not b.is_finite():continue
		var base_a := Vector3(a.x, 0, 0)
		var base_b := Vector3(b.x, 0, 0)
		if kind == 1:
			base_a = Vector3.ZERO
			base_b = Vector3.ZERO
		_triangle(a, base_a, b, shade)
		if kind != 1:_triangle(base_a, base_b, b, shade)

func _line(a: Vector3, b: Vector3, color: Color) -> void:
	var first := _point(a)
	var second := _point(b)
	if first.is_finite() and second.is_finite():draw_line(first, second, color, 1.0, true)

func _triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var first := _point(a)
	var second := _point(b)
	var third := _point(c)
	if first.is_finite() and second.is_finite() and third.is_finite() and absf((second - first).cross(third - first)) > .01:
		draw_colored_polygon(PackedVector2Array([first, second, third]), color)

func _note(at: Vector2, message: String, canvas: Control) -> void:
	var font := ThemeDB.fallback_font
	var lines := message.split("\n")
	var width := 0.0
	for line in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
	var box := Vector2(width + 10, lines.size() * 15 + 6)
	at = at.clamp(Vector2.ZERO, (size - box).max(Vector2.ZERO))
	canvas.draw_rect(Rect2(at, box), Color("102c3e"))
	for i in lines.size():
		canvas.draw_string(font, at + Vector2(5, 13 + i * 15), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
