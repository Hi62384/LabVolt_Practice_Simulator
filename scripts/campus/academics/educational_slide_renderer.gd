extends Control
## Static drawing: no marker traversal, no page clocks, no per-frame layout.
var document: Dictionary={}
const INK:=Color("192b39")
const ACCENT:=Color("176678")

func configure(slide: Dictionary) -> void:
	document=slide
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(1600,700)
	queue_redraw()

func _draw() -> void:
	if document.is_empty():return
	draw_rect(Rect2(0,0,1600,700),Color("fafbf8"))
	_draw_text(document.get("heading",{}),ACCENT)
	draw_line(Vector2(42,136),Vector2(1558,136),ACCENT,3.,true)
	for element: Dictionary in document.get("elements",[]):
		var region: Rect2=element.rect
		if str(element.id)==str(document.get("highlight_id","")):
			draw_rect(region.grow(3.),Color("d6ece5"))
			draw_rect(region.grow(3.),ACCENT,false,4.)
		else:draw_rect(region,Color("e8f0ef"),false,2.)
		if element.kind=="diagram":
			for path: PackedVector2Array in element.get("paths",[]):
				if path.size()>1:draw_polyline(path,Color.from_string(str(element.get("color","#192b39")),INK),float(element.width),true)
		else:_draw_text(element,ACCENT if element.kind=="equation" else INK)

func _draw_text(element: Dictionary,color: Color) -> void:
	if element.is_empty():return
	var font: Font=ThemeDB.fallback_font
	var region: Rect2=element.rect
	var font_size:=int(element.font_size)
	var baseline:=region.position+Vector2(12.,10.+font.get_ascent(font_size))
	for line in str(element.text).split("\n",true):
		draw_string(font,baseline,line,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size,color)
		baseline.y+=float(element.line_height)
