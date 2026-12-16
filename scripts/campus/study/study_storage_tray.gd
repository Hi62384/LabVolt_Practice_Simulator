extends Node2D
## Overhead tray and stored objects, drawn in the same coordinates as the desk.
const COLUMNS := 10
const CELL := Vector2(104, 102)
const RIM := 19.0
const INSET := Vector2(30, 22)
const FACE := Color("899d91")

var items: Array[Dictionary] = []
var holding := ""
var drop_hover := false

func footprint() -> Rect2:
	var rows := maxi(1, ceili(float(items.size()) / COLUMNS))
	return Rect2(Vector2.ZERO, Vector2(COLUMNS * CELL.x, rows * CELL.y) + INSET * 2.0)

func item_at(point: Vector2) -> String:
	var local := to_local(point)
	for index in items.size():
		if _slot(index).grow(-4.0).has_point(local):
			return items[index].id
	return ""

func contains_point(point: Vector2) -> bool:
	return footprint().has_point(to_local(point))

func _slot(index: int) -> Rect2:
	@warning_ignore("integer_division")
	var row := index / COLUMNS
	return Rect2(INSET + Vector2(index % COLUMNS, row) * CELL, CELL)

func _surface(rect: Rect2, fill: Color, edge: Color, radius: int, border: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(border)
	style.set_corner_radius_all(radius)
	draw_style_box(style, rect)

func _draw() -> void:
	var body := footprint()
	var well := body.grow(-RIM)
	_surface(Rect2(body.position + Vector2(3, 10), body.size).grow(5), Color("080f1760"), Color.TRANSPARENT, 29, 0)
	_surface(Rect2(body.position + Vector2(0, 7), body.size), Color("4c5d58"), Color("43534f"), 25, 2)
	_surface(body, FACE.lightened(.18) if drop_hover else FACE, Color("526761"), 25, 2)
	_surface(body.grow(-4), Color.TRANSPARENT, Color("b6c3b1"), 21, 2)
	_surface(well, Color("354844"), Color("62756c"), 13, 2)
	_surface(Rect2(well.position + Vector2(4, 8), well.size - Vector2(8, 12)), Color("516962"), Color("465c55"), 9, 2)
	for index in items.size():
		var item := items[index]
		if item.id == holding:
			continue
		var slot := _slot(index)
		var texture: Texture2D = item.texture
		var natural := texture.get_size()
		var extent := natural * minf(74.0 / natural.x, 65.0 / natural.y)
		var icon := Rect2(slot.get_center() - extent * .5 - Vector2(0, 7), extent)
		draw_texture_rect(texture, Rect2(icon.position + Vector2(3, 4), extent), false, Color("0e201c74"))
		draw_texture_rect(texture, icon, false)
		var font := ThemeDB.fallback_font
		var caption := TextLine.new()
		caption.add_string(item.label, font, 13)
		caption.width = CELL.x - 10.0
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.draw(self.get_canvas_item(), slot.position + Vector2(5, 80), Color("e2e9dc"))
