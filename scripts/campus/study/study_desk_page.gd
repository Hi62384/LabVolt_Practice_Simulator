extends Control
## A physical sheet in desk space, with the same normalized ink and annotation
## layers as the notebook reader. Render in canonical paper coordinates.
const Ink = preload("res://scripts/paper_ink.gd")
const Annotations = preload("res://scripts/paper_annotations.gd")
signal changed
const DIMENSIONS := Vector2(780,1100)
var ink: Control
var annotations: Control
var ruling := "lined"
var document_image: Texture2D
var document_text := ""

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=true
	size=DIMENSIONS
	ink=Ink.new()
	ink.background=false
	add_child(ink)
	ink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	annotations=Annotations.new()
	add_child(annotations)
	annotations.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ink.stroke_finished.connect(func(_stroke):changed.emit())
	ink.area_erased.connect(func(_point,_radius,_from):changed.emit())
	annotations.changed.connect(func(_item):changed.emit())
	annotations.removed.connect(func(_id):changed.emit())
	annotations.edit_requested.connect(func(item):annotations.edit_inline(item))
	annotations.erase_ink.connect(func(point,from):ink.erase_at(point,from))

func load_page(style: String, strokes: Array, notes: Array) -> void:
	ruling=style
	ink.strokes=strokes.duplicate(true)
	annotations.items=notes.duplicate(true)
	ink.queue_redraw()
	annotations.queue_redraw()
	queue_redraw()

func load_document(path: String) -> void:
	document_image=null
	document_text=""
	if path.ends_with(".png"):
		var image:=Image.load_from_file(path)
		if image!=null and not image.is_empty():document_image=ImageTexture.create_from_image(image)
	elif path.ends_with(".txt"):document_text=FileAccess.get_file_as_string(path)
	queue_redraw()

func set_tool(tool: String, color: Color, width: float) -> void:
	ink.editable=tool in ["pencil","eraser"]
	ink.mouse_filter=Control.MOUSE_FILTER_STOP if ink.editable else Control.MOUSE_FILTER_IGNORE
	ink.eraser=tool=="eraser"
	ink.pencil_color=color
	ink.pencil_width=width
	ink.eraser_radius=maxf(12,width*3)
	annotations.writable=tool in ["text","equation","eraser"]
	annotations.ink_color=color
	annotations.set_tool(tool)

func finish() -> void:
	ink.finish()
	annotations.finish_inline_edit()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,DIMENSIONS),Color("fcfaf2"))
	if document_image!=null:
		var fitted:=document_image.get_size()*minf(DIMENSIONS.x/document_image.get_width(),DIMENSIONS.y/document_image.get_height())
		draw_texture_rect(document_image,Rect2((DIMENSIONS-fitted)*.5,fitted),false)
		return
	if not document_text.is_empty():
		var font:=ThemeDB.fallback_font
		var y:=42.0
		for line in document_text.split("\n"):
			for segment in _wrap_line(line,90):
				if y>DIMENSIONS.y-24.0:break
				draw_string(font,Vector2(30,y),segment,HORIZONTAL_ALIGNMENT_LEFT,720,17,Color("222c33"))
				y+=23.0
		return
	var line := Color("ccd8e2")
	if ruling in ["lined","grid"]:
		for y in range(36,1100,32):draw_line(Vector2(0,y),Vector2(780,y),line,1.2)
	if ruling=="grid":
		for x in range(12,780,32):draw_line(Vector2(x,0),Vector2(x,1100),line,1.2)
	if ruling=="dotted":
		for y in range(36,1100,32):
			for x in range(12,780,32):draw_circle(Vector2(x,y),1.8,Color("a6b6c4"))
	if ruling=="lined":draw_line(Vector2(70,0),Vector2(70,1100),Color("dfb6b9"),1.6)

func _wrap_line(value: String,width: int) -> Array[String]:
	var out: Array[String]=[]
	if value.is_empty():return [""]
	for start in range(0,value.length(),width):out.append(value.substr(start,width))
	return out
