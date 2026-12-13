extends Control
## One prepared composition with independent animation children. Highlighting
## updates only the narration checkpoint; it never recompiles static paths.
const PresentationLayout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const MotionCanvas=preload("res://scripts/procedural_animation/canvas.gd")
const INK:=Color("192b39")
const ACCENT:=Color("176678")
const CONTENT:=Rect2(42,145,1516,520)
signal frame_changed
var document: Dictionary={}
var animation_views: Dictionary={}
var geometry_key:=""
var display_signature: Array=[]
var geometry_builds:=0
var checkpoint_updates:=0

func configure(slide: Dictionary) -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(1600,700)
	var key:=str(slide.get("_geometry_key",""))+":"+str(slide.get("id",slide.get("title","")))+":"+str(slide.get("document_revision",1))
	var changed:=key!=geometry_key
	if changed:
		for view: Control in animation_views.values():
			remove_child(view);view.queue_free()
		animation_views.clear()
		geometry_key=key
		geometry_builds+=1
	document=slide
	var next: Array=[key,slide.get("presentation_revision",0),slide.get("beat_index",-1),slide.get("active_stage",0),slide.get("highlight_id",""),slide.get("highlight_ids",[]),slide.get("visible_ids",slide.get("initial_visible_ids",[])),slide.get("handwritten_ids",[]),slide.get("handwritten_reference_rects",{}),slide.get("expanded_animation","")]
	if changed or next!=display_signature:
		display_signature=next.duplicate(true)
		queue_redraw()
		frame_changed.emit()
	_sync_animations()
	checkpoint_updates+=1

func _shown(element: Dictionary) -> bool:
	var expanded:=str(document.get("expanded_animation",""))
	if not expanded.is_empty():return str(element.id)==expanded
	if document.has("visible_ids"):return str(element.id) in document.visible_ids
	if document.has("initial_visible_ids"):return str(element.id) in document.initial_visible_ids
	return true

func _text_shown(element: Dictionary) -> bool:
	# The target remains visible and referenceable while its glyphs are
	# physically written. Focus geometry is still drawn around that target.
	return _shown(element) and str(element.get("id","")) not in document.get("handwritten_ids",[])

func _sync_animations() -> void:
	var states: Dictionary=document.get("animation_states",{})
	for element: Dictionary in document.get("elements",[]):
		if element.get("kind","")!="animation":continue
		var id:=str(element.id)
		var view: Control=animation_views.get(id)
		if not is_instance_valid(view):
			view=MotionCanvas.new()
			view.show_progress=false
			view.name="Demonstration_"+id.validate_node_name()
			add_child(view)
			view.frame_changed.connect(func():frame_changed.emit())
			animation_views[id]=view
		var region: Rect2=CONTENT if str(document.get("expanded_animation",""))==id else element.rect
		view.presentation_mode=bool(element.get("presentation_mode",false))
		view.position=region.position
		view.size=region.size
		view.visible=_shown(element)
		var state: Dictionary=states.get(id,{"scene":element.get("scene",{}),"time":0.,"playing":false,"speed":1.,"highlight":"","revision":0,"scene_revision":0})
		var revision:=str(state.get("scene_revision",state.get("revision",0)))
		view.show_checkpoint(geometry_key+":"+id+":"+revision,state)
		var focus: Array=[]
		for reference_id in document.get("highlight_ids",[]):
			var reference: Dictionary=document.get("references",{}).get(reference_id,{})
			if reference.get("element_id","")==id and reference.has("object_id"):focus.append(str(reference.object_id))
		# A direct interactive highlight may replace the prepared beat's focus.
		# Otherwise retain every referenced component in the current beat.
		view.set_focus_ids(focus if str(state.get("highlight","")) in focus else [])

func _draw() -> void:
	if document.is_empty():return
	var focused: bool=document.get("elements",[]).any(func(element):return element.get("kind","")=="animation" and element.get("presentation_mode",false) and _shown(element))
	var single_focus: bool=focused and document.get("elements",[]).size()==1
	if focused:
		draw_rect(Rect2(0,0,1600,700),Color("0b2030"))
		_draw_text(document.get("heading",{}),Color("e2edf4"))
		var subtitle:=""
		for element: Dictionary in document.get("elements",[]):
			if not element.get("presentation_mode",false) or not _shown(element):continue
			var scene: Dictionary=document.get("animation_states",{}).get(element.id,{}).get("scene",element.get("scene",{}))
			subtitle=str(scene.get("subtitle",""));break
		if single_focus and not subtitle.is_empty():draw_string(ThemeDB.fallback_font,Vector2(36.,88.),subtitle,HORIZONTAL_ALIGNMENT_LEFT,1528.,20,Color("a8c7d7"))
		var divider_y:=98. if single_focus else 136.
		draw_line(Vector2(24,divider_y),Vector2(1576,divider_y),Color("2d5969"),2.,true)
	else:
		draw_rect(Rect2(0,0,1600,700),Color("fafbf8"))
		_draw_text(document.get("heading",{}),ACCENT)
		draw_line(Vector2(42,136),Vector2(1558,136),Color("a9c9c8"),2.,true)
	var references: Dictionary=document.get("references",{})
	var focus: Array=document.get("highlight_ids",[]).duplicate()
	if focus.is_empty() and not str(document.get("highlight_id","")).is_empty():focus.append(str(document.highlight_id))
	for id: String in focus:
		var reference: Dictionary=references.get(id,{})
		var owner:=str(reference.get("element_id",id))
		for element: Dictionary in document.get("elements",[]):
			if str(element.id)!=owner or not _shown(element) or element.kind=="animation":continue
			var physical: Dictionary=document.get("handwritten_reference_rects",{})
			var region: Rect2=physical.get(id,physical.get(owner,reference.get("rect",element.rect)))
			draw_rect(region.grow(5.),Color("1d4050") if focused else Color("e0f0df"))
			draw_line(region.position+Vector2(0.,region.size.y+5.),region.end+Vector2(0.,5.),ACCENT,3.,true)
	for element: Dictionary in document.get("elements",[]):
		if not _shown(element):continue
		if element.kind=="diagram":
			for path: PackedVector2Array in element.get("paths",[]):
				if path.size()>1:
					var ink:=Color.from_string(str(element.get("color","#192b39")),INK)
					if focused and ink.get_luminance()<.25:ink=Color("a8dce4")
					draw_polyline(path,ink,float(element.width),true)
		elif element.kind!="animation" and _text_shown(element):_draw_text(element,(Color("82c8dc") if element.kind=="equation" else Color("e2edf4")) if focused else (ACCENT if element.kind=="equation" else INK))

func _draw_text(element: Dictionary,color: Color) -> void:
	if element.is_empty():return
	var font: Font=ThemeDB.fallback_font
	var region: Rect2=element.rect
	if element.has("math_operations"):
		for operation: Array in element.math_operations:
			if operation[0]=="text":draw_string(font,region.position+operation[2],str(operation[1]),HORIZONTAL_ALIGNMENT_LEFT,-1.,int(operation[3]),color)
			else:draw_line(region.position+operation[1],region.position+operation[2],color,2.5,true)
		return
	var font_size:=int(element.font_size)
	var baseline:=region.position+Vector2(12.,10.+font.get_ascent(font_size))
	for line in str(element.text).split("\n",true):
		draw_string(font,baseline,line,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size,color)
		baseline.y+=float(element.line_height)
