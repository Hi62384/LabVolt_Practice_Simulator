extends Node3D
## Read-only, event-driven presentation of the host-released teaching stage.
## The caller owns room visibility, phase, authority and student assessment state.
const ExpressionView = preload("res://scripts/math_ui/expression_view.gd")
const Math = preload("res://scripts/mth147/math_core.gd")
const Graph = preload("res://scripts/math_ui/graph_canvas.gd")
const Diagram = preload("res://scripts/math_ui/diagram_view.gd")
const Table = preload("res://scripts/math_ui/table_editor.gd")
const Netlist = preload("res://scripts/campus/courses/course_diagram.gd")
const MotionCanvas=preload("res://scripts/procedural_animation/canvas.gd")
const BoardInk=preload("res://scripts/campus/academics/board_ink.gd")
const SlideRenderer=preload("res://scripts/campus/academics/educational_slide_renderer.gd")
var automatic_slide_view: Control
var automatic_render_generation:=0
var automatic_render_pending:=-1
var automatic_render_ready:=-1
var automatic_render_id:=""
var automatic_render_callback: Callable
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Eraser=preload("res://scripts/campus/academics/board_eraser.gd")
const Layout=preload("res://scripts/campus/academics/board_layout.gd")
const OccupiedBounds=preload("res://scripts/campus/computers/WhiteboardOccupiedBounds.cs")
const W := 1600
const H := 700
const BOARD_SIZE := Vector2(5.55,2.43)
const TRACE_ORIGIN := Vector2(800,565)
var viewport: SubViewport
var surface: MeshInstance3D
var writing_size:=BOARD_SIZE
var projector_viewport: SubViewport
var projector_surface: MeshInstance3D
# Compatibility names: presentation is a UI layer of the same ink viewport.
var projector_root: Control
var presentation_background: ColorRect
var projection_stage: Dictionary={}
var projection_context: Array=[]
var projection_kind:=""
var animation_active:=false
var focus_active:=false
var page_margin: MarginContainer
var measured_root: Control
var measured_source: Dictionary={}
var layout_diagnostic: Dictionary={}
var measured_generation:=0
var event_page:=0
var event_paused:=false
var event_page_deadline_ms:=0
var event_page_remaining_ms:=10000
var measured_subpage:=0
var measured_subpages:=1
var measured_visual_page:=false
var column: VBoxContainer
var signature := ""
var active := false
var event_mode := false
var dedicated_display := false
var animation_canvas: Control
var illustration: Control
var lesson_row: HBoxContainer
var lesson_words: VBoxContainer
var written_note: Label
var equation_clip: Control
var written_equation: Control
var drawn_note: Line2D
var trace_points:=PackedVector2Array()
var extra_traces: Array[PackedVector2Array]=[]
var extra_lines: Array[Line2D]=[]
var note_key := ""
var note_signature := ""
var note_erasing := false
var note_tween: Tween
var board_objects: Dictionary={}
var external_board_objects: Array[Dictionary]=[]
var external_board_signature: Array=[]
## Only boards with external ink or notes need a managed geometry cache.
var occupied_bounds: RefCounted
var document_note: Dictionary={}
var document_finished:=false
var document_target: Control
var document_travel_point:=Vector2.INF
var slide_key:=""
var slide_state: Dictionary={}
var slide_finish:=0.
var slide_paused:=-1.
var slide_duration:=0.
var slide_page:=-1
var slide_reveal_text: Label
var slide_math: Control
var slide_tween: Tween
var slide_generation:=0
var slide_nodes: Array[Node]=[]
signal diagram_action_requested(action: String, data: Dictionary)
signal stroke_advanced

func _ready() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(W,H)
	viewport.transparent_bg=true
	viewport.disable_3d=true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	# One physical surface and render target. A presentation is a temporary
	# page on that board, not an additional world-space screen.
	projector_viewport=viewport
	projector_root=Control.new()
	projector_root.name="WhiteboardPresentationLayer"
	projector_root.size=Vector2(W,H)
	projector_root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	projector_root.z_index=10
	viewport.add_child(projector_root)
	presentation_background=ColorRect.new()
	presentation_background.color=Color("f5f6f1")
	presentation_background.size=Vector2(W,H)
	presentation_background.mouse_filter=Control.MOUSE_FILTER_IGNORE
	projector_root.add_child(presentation_background)
	var margin := MarginContainer.new()
	page_margin=margin
	margin.position=Vector2(42,28)
	margin.size=Vector2(W-84,H-56)
	projector_root.add_child(margin)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation",14)
	margin.add_child(column)
	measured_root=Control.new()
	measured_root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	projector_root.add_child(measured_root)
	measured_root.hide()
	projector_root.clip_contents=true
	written_note=Label.new()
	written_note.position=Vector2(42,538)
	written_note.size=Vector2(W-84,150)
	written_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	written_note.add_theme_font_size_override("font_size",38)
	written_note.add_theme_color_override("font_color",Color("192b39"))
	viewport.add_child(written_note)
	equation_clip=Control.new()
	equation_clip.position=written_note.position
	equation_clip.clip_contents=true
	viewport.add_child(equation_clip)
	written_equation=ExpressionView.new()
	written_equation.ink=Color("192b39")
	written_equation.background.bg_color=Color.TRANSPARENT
	equation_clip.add_child(written_equation)
	drawn_note=Line2D.new()
	drawn_note.position=TRACE_ORIGIN
	drawn_note.width=5.
	drawn_note.default_color=Color("192b39")
	drawn_note.antialiased=true
	viewport.add_child(drawn_note)
	surface = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = writing_size
	surface.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = viewport.get_texture()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.material_override = material
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	projector_surface=surface
	projector_root.hide()
	visible=false

func set_room_active(value: bool) -> void:
	if active==value:return
	active = value
	visible = value
	if value:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	if not value:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_set_projector(false)
		projection_context.clear();projection_stage.clear();projection_kind="";animation_active=false;focus_active=false
		if is_instance_valid(automatic_slide_view):_clear_projection()
		signature = ""
		note_key=""
		note_signature=""
		_clear_slide_clock()
		if is_instance_valid(note_tween):note_tween.kill()
		written_note.text=""
		equation_clip.hide()
		drawn_note.clear_points()
		for line in extra_lines:line.clear_points()
		extra_traces.clear()
		trace_points.clear()
		for object in board_objects.values():object.queue_free()
		board_objects.clear();document_note.clear();document_target=null;document_travel_point=Vector2.INF
		if is_instance_valid(animation_canvas):animation_canvas.hide()

func show_public_content(content: Dictionary) -> void:
	# Adapter entry point for a classroom display such as M203. The caller must
	# supply only the host-released stage; student desktop/file state is excluded.
	dedicated_display=true
	var stage: Dictionary = content.get("stage",{}) if content.get("stage",{}) is Dictionary else {}
	show_content(str(content.get("course_id","")),str(content.get("phase","")),str(content.get("heading","")),stage,str(content.get("status","")))

## Ink and projection have independent lifetimes. Ordinary teaching never
## puts course headers, source previews or preparation errors on the whiteboard.
func show_event_content(course: String,heading: String,stage: Dictionary,status: String) -> void:
	if not event_mode:
		event_mode=true
		projection_context.clear()
		_clear_projection()
	if not active:return
	var educational:=stage.duplicate()
	educational.erase("paused")
	var key:=JSON.stringify([heading,educational])
	var paused: bool=stage.get("paused",false)
	if key==signature:
		if paused!=event_paused:
			if paused and event_page_deadline_ms>0:event_page_remaining_ms=maxi(1,event_page_deadline_ms-Time.get_ticks_msec())
			event_paused=paused;event_page_deadline_ms=0
			_show_measured_event()
		return
	_clear_projection()
	signature=key
	projection_kind="event"
	measured_source={"title":heading,"text":str(stage.get("text","")),"diagram":stage.get("diagram",{})}
	event_page=0;event_paused=paused
	_show_measured_event()

func clear_event_content() -> void:
	if not event_mode:return
	event_mode=false
	projection_context.clear()
	_clear_projection()
	focus_active=false;animation_active=false
	_set_projector(false)

func show_content(course: String, phase: String, heading: String, stage: Dictionary, status: String) -> void:
	if not active:return
	if not stage.get("_event_content",false):
		show_board_note(stage.get("board_note",{}))
		if event_mode:return
	var context: Array=[course,phase,heading,int(stage.get("index",-1))]
	if context!=projection_context:
		projection_context=context
		projection_stage=stage.duplicate(true)
		animation_active=false
		_clear_projection()
	focus_active=dedicated_display or (phase=="lesson" and not str(stage.get("focus_slide","")).is_empty())
	if not event_mode:
		if not stage.get("presentation_slide",{}).is_empty():
			show_presentation_slide(stage.presentation_slide)
			return
		if not slide_key.is_empty():_clear_projection()
		if not focus_active:
			if not animation_active:_set_projector(false)
			return
	var key:=JSON.stringify([course,phase,heading,stage,status])
	if key==signature:return
	_clear_projection()
	signature=key
	if not dedicated_display:
		projection_kind="focus"
		measured_source={"title":str(stage.get("title",heading)),"text":str(stage.get("focus_slide",stage.get("text",""))),"diagram":stage.get("diagram",{})}
		_show_measured_event()
		return
	_label(_limited(course,36)+"  ·  "+_limited(heading,90),50 if event_mode else 52,column,Color("8dddeb"))
	if event_mode:_label(_limited(status,180),36,column,Color("b9cbd5"))
	if phase=="lesson":_lesson(stage)
	else:_label(_limited(str(stage.get("text","")),1200),33,column)
	projection_kind="event" if event_mode else "focus"
	_set_projector(true)
	projector_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _set_projector(value: bool) -> void:
	if not is_instance_valid(projector_root):return
	var show_page:=value and active
	var changed:=projector_root.visible!=show_page
	projector_root.visible=show_page
	if changed and not show_page:_invalidate_automatic_render()
	if changed and show_page and is_instance_valid(automatic_slide_view):automatic_slide_view.queue_redraw()
	if changed and show_page:_layout_page()
	presentation_background.color=Color("112431") if dedicated_display else Color.TRANSPARENT
	presentation_background.visible=dedicated_display
	# The shared viewport must still update for ink when the page is hidden.
	if active and changed:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	elif not active:viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED

func _layout_page() -> void:
	projector_root.scale=Vector2.ONE
	if projection_kind=="slide" and slide_state.get("automatic",false):
		projector_root.position=Vector2.ZERO;projector_root.size=Vector2(W,H)
		measured_root.position=Vector2.ZERO;measured_root.size=Vector2(W,H)
		layout_diagnostic={"region":Rect2(0,0,W,H),"automatic_slide":true,"reason":""}
		return
	if dedicated_display:
		projector_root.position=Vector2.ZERO;projector_root.size=Vector2(W,H)
		presentation_background.size=Vector2(W,H)
		return
	var occupied: Array=BoardState.settled_objects(document_note) if document_finished or BoardState.remaining(document_note,Time.get_unix_time_from_system())<=0. else document_note.get("objects",[]).duplicate()
	occupied.append_array(external_board_objects)
	# Old saved trace-only boards still reserve the exact visible ink bounds.
	if document_note.is_empty() and not trace_points.is_empty() and (drawn_note.get_point_count()>0 or extra_lines.any(func(line):return line.get_point_count()>0)):
		var paths: Array=[trace_points]
		paths.append_array(extra_traces)
		occupied.append({"id":"legacy","position":TRACE_ORIGIN,"paths":paths})
	var region:=Layout.largest_free(occupied,Vector2(360,170))
	layout_diagnostic={"region":region,"occupied_objects":occupied.size(),"scale":1.0,"reason":"" if region.has_area() else "No readable area remains; erase outdated notes before presenting more material."}
	if not region.has_area():projector_root.hide();return
	projector_root.position=region.position;projector_root.size=region.size
	presentation_background.position=Vector2.ZERO;presentation_background.size=region.size
	page_margin.position=Vector2(18,14);page_margin.size=region.size-Vector2(36,28)
	measured_root.size=region.size

## The teaching region follows the actual shoulder/tool reach and board mount.
## Horizontal walking is allowed; authored limb lengths are never stretched.
func reachable_ink_region(shoulder_world: Vector3,hand_reach: float) -> Rect2:
	if not shoulder_world.is_finite() or not is_finite(hand_reach) or hand_reach<=.34:return Rect2()
	var rise:=sqrt(maxf(0.,hand_reach*hand_reach-.34*.34))
	var upper:=to_local(shoulder_world+Vector3.UP*rise)
	var lower:=to_local(shoulder_world-Vector3.UP*rise)
	var top:=(.5-upper.y/writing_size.y)*H
	var bottom:=(.5-lower.y/writing_size.y)*H
	return Rect2(20,minf(top,bottom),1560,absf(bottom-top)).intersection(Layout.CANVAS)

func _clear_measured_nodes() -> void:
	for child in measured_root.get_children():
		measured_root.remove_child(child);child.queue_free()

func _measured_text(title: String,text: String,page_index: int=0,notation: Variant={},visual: Dictionary={}) -> Dictionary:
	_clear_measured_nodes()
	page_margin.hide();measured_root.show()
	_set_projector(true);_layout_page()
	var region: Rect2=layout_diagnostic.get("region",Rect2())
	if not region.has_area():return {}
	var font: Font=ThemeDB.fallback_font
	var body_size:=38
	var line_height:=ceilf(font.get_height(body_size))+4.
	var width:=region.size.x-36.
	var heading_lines:=Layout.text_pages(title,font,42,width,2)
	var heading_text:=heading_lines[0] if not heading_lines.is_empty() else ""
	if heading_lines.size()>1:
		# An unusually long title is still educational content. Keep it intact
		# in the paginated body instead of silently discarding heading pages.
		heading_text="Class notes"
		text=title+"\n\n"+text
	var heading:=_label(heading_text,42,measured_root)
	heading.position=Vector2(18,12);heading.size=Vector2(width,84)
	heading.autowrap_mode=TextServer.AUTOWRAP_OFF
	var heading_height:=ceilf(font.get_height(42))*float(maxi(1,heading.text.count("\n")+1))+12.
	var notation_height:=0.
	slide_math=null
	var expression: Variant=notation
	if notation is String:
		var parsed:=Math.parse(notation)
		expression=parsed.get("ast",{}) if parsed.get("ok",false) else {}
	if expression is Dictionary and not expression.is_empty():
		slide_math=ExpressionView.new();slide_math.ink=Color("192b39");slide_math.background.bg_color=Color.TRANSPARENT
		measured_root.add_child(slide_math);slide_math.set_expression(expression,32);slide_math.reset_size()
		var actual: Vector2=slide_math.size
		var fit:=minf(1.,minf(width/maxf(1.,actual.x),120./maxf(1.,actual.y)))
		slide_math.scale=Vector2.ONE*fit
		notation_height=actual.y*fit+12.
		slide_math.position=Vector2(18,region.size.y-36.-notation_height)
	var capacity:=floori((region.size.y-heading_height-64.-notation_height)/line_height)
	if capacity<1:
		layout_diagnostic.reason="Free region cannot fit a readable heading, content and equation."
		projector_root.hide();return {}
	var pages:=Layout.text_pages(text,font,body_size,width,capacity)
	if pages.is_empty():pages.append("")
	var visual_holder: Control
	if not visual.is_empty():
		visual_holder=VBoxContainer.new()
		measured_root.add_child(visual_holder)
		_visual(visual_holder,visual)
		visual_holder.reset_size()
		var visual_size: Vector2=visual_holder.get_combined_minimum_size().max(Vector2(700,430))
		var visual_area:=Vector2(width,region.size.y-heading_height-64.)
		var fit:=minf(1.,minf(visual_area.x/visual_size.x,visual_area.y/visual_size.y))
		visual_holder.size=visual_size;visual_holder.scale=Vector2.ONE*fit
		visual_holder.position=Vector2(18,18+heading_height)+(visual_area-visual_size*fit)*.5
		pages.append("")
		layout_diagnostic.diagram_scale=fit
	var selected:=clampi(page_index,0,pages.size()-1)
	if is_instance_valid(visual_holder):visual_holder.visible=selected==pages.size()-1
	if is_instance_valid(visual_holder) and is_instance_valid(slide_math):slide_math.visible=selected!=pages.size()-1
	var label:=_label(pages[selected],body_size,measured_root)
	label.autowrap_mode=TextServer.AUTOWRAP_OFF
	label.add_theme_constant_override("line_spacing",4)
	label.position=Vector2(18,18+heading_height)
	label.size=Vector2(width,float(capacity)*line_height)
	var footer:=_label("%d / %d"%[selected+1,pages.size()] if pages.size()>1 else "",22,measured_root)
	footer.position=Vector2(18,region.size.y-30.);footer.size=Vector2(width,28)
	layout_diagnostic.merge({"pages":pages.size(),"page":selected,"body_font_size":body_size,"line_capacity":capacity,"text_height":float(label.text.count("\n")+1)*line_height},true)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	return {"pages":pages,"label":label,"page":selected}

func _show_measured_event() -> void:
	if event_page_deadline_ms>0 and not event_paused:event_page_remaining_ms=maxi(1,event_page_deadline_ms-Time.get_ticks_msec())
	var result:=_measured_text(str(measured_source.get("title","")),str(measured_source.get("text","")),event_page,{},measured_source.get("diagram",{}))
	if result.is_empty():return
	measured_generation+=1
	var generation:=measured_generation
	if result.pages.size()>1 and not event_paused:
		event_page_deadline_ms=Time.get_ticks_msec()+event_page_remaining_ms
		get_tree().create_timer(float(event_page_remaining_ms)/1000.).timeout.connect(func():
			if active and measured_generation==generation and projection_kind in ["event","focus"]:
				event_page=(event_page+1)%result.pages.size()
				event_page_remaining_ms=10000;event_page_deadline_ms=0
				_show_measured_event())

func _clear_projection() -> void:
	automatic_slide_view=null
	projector_root.z_index=10
	measured_generation+=1
	event_paused=false;event_page_deadline_ms=0;event_page_remaining_ms=10000
	measured_source.clear()
	if is_instance_valid(measured_root):_clear_measured_nodes();measured_root.hide()
	if is_instance_valid(page_margin):page_margin.show()
	_clear_slide_clock()
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	slide_nodes.clear()
	animation_canvas=null;illustration=null;lesson_row=null;lesson_words=null
	projection_kind=""
	signature=""

func show_board_note(note: Dictionary) -> void:
	if not active:return
	var key:=str(note.get("id",""))
	var next_signature:=JSON.stringify([key,note.get("finish_at",0.),note.get("paused_at",0.),note.get("duration",0.),note.get("annotation_revision",0)])
	if next_signature==note_signature:
		# A completion checkpoint can arrive before this frame's tween tick.
		# Settle the physical prefix before narration advances to another stage.
		if note.get("object_version",0)==1 and not document_finished and BoardState.remaining(note,Time.get_unix_time_from_system())<=0.:
			_set_document_progress(1.)
		return
	note_signature=next_signature
	note_key=key
	note_erasing=bool(note.get("erasing",false))
	if is_instance_valid(note_tween):note_tween.kill()
	var paused:=note.has("paused_at")
	var remaining:=BoardState.remaining(note,Time.get_unix_time_from_system())
	if note.get("object_version",0)==1:
		_show_document(note,remaining,paused)
		return
	for object in board_objects.values():object.queue_free()
	board_objects.clear();document_note.clear();document_target=null;document_travel_point=Vector2.INF
	if key.is_empty():
		note_tween=create_tween()
		note_tween.tween_method(_set_note_ratio,written_note.visible_ratio,0.,.45)
		note_tween.tween_callback(func():written_note.text="")
		return
	written_note.text=str(note.get("text",""))
	_set_written_equation(written_note.text)
	trace_points=note.get("trace",PackedVector2Array())
	extra_traces.clear()
	for path in note.get("extra_traces",[]):
		if path is PackedVector2Array and path.size()>=2:extra_traces.append(path)
	while extra_lines.size()<extra_traces.size():
		var line:=drawn_note.duplicate() as Line2D
		line.clear_points()
		viewport.add_child(line)
		extra_lines.append(line)
	if note.get("erasing",false):
		var left:=remaining/maxf(float(note.duration),.01)
		_set_note_ratio(left)
		if remaining>0. and not paused:
			note_tween=create_tween()
			note_tween.tween_method(_set_note_ratio,left,0.,remaining)
		return
	if remaining<=0.:
		_set_note_ratio(1.)
		return
	_set_note_ratio(1.-remaining/float(note.duration))
	if paused:return
	note_tween=create_tween()
	note_tween.tween_method(_set_note_ratio,written_note.visible_ratio,1.,remaining)

static func trace_endpoint(points: PackedVector2Array,ratio: float) -> Vector2:
	if points.size()<2:return Vector2.ZERO
	var index:=clampf(ratio,0.,1.)*float(points.size()-1)
	var previous:=floori(index)
	return points[previous].lerp(points[mini(previous+1,points.size()-1)],index-previous)

## Compatible ink layer on the actual interactive classroom paper surface.
## Old saved boards retain their dimensions and normalized player strokes.
func mount_on_whiteboard(center: Vector3,normal: Vector3,size: Vector2) -> void:
	if not center.is_finite() or not normal.is_finite() or normal.length_squared()<.5 or size.x<=.15 or size.y<=.15:return
	var direction:=normal.normalized()
	var factor:=minf(1.,minf((size.x-.12)/BOARD_SIZE.x,(size.y-.12)/BOARD_SIZE.y))
	var fitted:=BOARD_SIZE*factor
	if writing_size!=fitted:
		writing_size=fitted
		if is_instance_valid(surface):
			(surface.mesh as QuadMesh).size=writing_size
	var placement:=Transform3D(Basis.looking_at(-direction,Vector3.UP),center+direction*.006)
	if global_transform!=placement:global_transform=placement

func _release_occupied_bounds() -> void:
	if is_instance_valid(occupied_bounds):occupied_bounds.Release()
	occupied_bounds=null

func _exit_tree() -> void:
	# Dispose before Mono shutdown even if a script still retains this board.
	# The next reservation after re-entry must rebuild the revision cache.
	_release_occupied_bounds()
	external_board_signature.clear()
	external_board_objects.clear()

func _notification(what: int) -> void:
	# Also cover an allocated board freed while detached from the scene tree.
	if what==NOTIFICATION_PREDELETE and is_instance_valid(occupied_bounds):
		occupied_bounds.Release()
		occupied_bounds=null

## Student marks and activity notes stay on their authoritative paper. Their
## actual physical bounds participate in the same layout without duplicating
## geometry into the teaching document or exposing it to the AI.
func reserve_external_ink(paper: Dictionary) -> void:
	var physical_size: Vector2=paper.get("board_size",Vector2(5.4,1.62))
	var stamp: Array=[paper.get("id",0),paper.get("revision",0),physical_size,writing_size]
	if stamp==external_board_signature:return
	var paths: Array=paper.get("board_lines",[])
	var notes: Array=paper.get("board_notes",[])
	var has_notes: bool=not notes.is_empty()
	if (not external_board_signature.is_empty() and stamp[0]!=external_board_signature[0]) or (paths.is_empty() and not has_notes):
		_release_occupied_bounds()
	external_board_signature=stamp
	var rects: Array=[]
	if not paths.is_empty() or has_notes:
		if not is_instance_valid(occupied_bounds):occupied_bounds=OccupiedBounds.new()
		rects=occupied_bounds.Reservations(paths,int(paper.get("revision",0)),physical_size,writing_size,has_notes)
	external_board_objects.clear()
	for rect: Rect2 in rects:
		external_board_objects.append({"id":"external:"+str(external_board_objects.size()),"kind":"external_ink","position":rect.get_center(),"size":rect.size})
	if is_instance_valid(projector_root) and projector_root.visible:
		_layout_page()
		if projection_kind in ["event","focus"] and not measured_source.is_empty():_show_measured_event()
		elif projection_kind=="slide" and not slide_state.is_empty() and not slide_state.get("automatic",false):show_presentation_slide(slide_state,true)

func physical_trace_local_position(offset: Vector2) -> Vector3:
	var uv:=(TRACE_ORIGIN+offset)/Vector2(W,H)-Vector2(.5,.5)
	return Vector3(uv.x*writing_size.x,-uv.y*writing_size.y,0.)

static func trace_local_position(offset: Vector2) -> Vector3:
	var uv:=(TRACE_ORIGIN+offset)/Vector2(W,H)-Vector2(.5,.5)
	return Vector3(uv.x*BOARD_SIZE.x,-uv.y*BOARD_SIZE.y,0.)

func stroke_target() -> Vector3:
	if not active:return Vector3.INF
	if document_travel_point.is_finite():return to_global(physical_trace_local_position(document_travel_point-TRACE_ORIGIN)+Vector3(0,0,.035))
	if is_instance_valid(document_target) and document_target.visible:return to_global(physical_trace_local_position(document_target.marker_pixel()-TRACE_ORIGIN)+Vector3(0,0,.035 if document_target.pen_lifted else 0.))
	if equation_clip.visible:
		var edge:=equation_clip.position+Vector2(equation_clip.size.x,equation_clip.size.y*.5)*equation_clip.scale
		return to_global(physical_trace_local_position(edge-TRACE_ORIGIN))
	for index in range(extra_traces.size()-1,-1,-1):
		var line:=extra_lines[index]
		if line.get_point_count()>0:return to_global(physical_trace_local_position(line.get_point_position(line.get_point_count()-1)))
	if drawn_note.get_point_count()==0:return Vector3.INF
	return to_global(physical_trace_local_position(drawn_note.get_point_position(drawn_note.get_point_count()-1)))

func initial_stroke_target(note: Dictionary) -> Vector3:
	var phases: Array=note.get("phases",[])
	if not phases.is_empty() and phases[0].kind=="erase" and phases[0].has("rect"):
		var first: Vector2=Eraser.sample(phases[0].rect,0.).point
		return to_global(physical_trace_local_position(first-TRACE_ORIGIN))
	var id:=str(note.get("initial_target_id",note.get("active_id","")))
	var erased:=bool(note.get("erasing",false)) or note.has("replaced_id") or bool(note.get("initial_erasing",false))
	if note.has("replaced_id"):id=str(note.replaced_id)
	elif erased and not note.get("target_ids",[]).is_empty():id=str(note.target_ids[0])
	for item in note.get("objects",[]):
		if str(item.get("id",""))!=id:continue
		var ink:=BoardInk.new();ink.configure(item);ink.set_reveal(1. if erased else 0.)
		var pixel:=ink.marker_pixel();ink.free()
		return to_global(physical_trace_local_position(pixel-TRACE_ORIGIN))
	return Vector3.INF

func stroke_gesture() -> String:
	if not document_note.is_empty():
		if not active or not is_instance_valid(document_target) or not document_target.visible or not is_instance_valid(note_tween) or not note_tween.is_running() or BoardState.remaining(document_note,Time.get_unix_time_from_system())<=0.:return ""
		return "erase_board" if note_erasing else "write_board"
	if not active or note_key.is_empty() or (trace_points.is_empty() and written_note.visible) or not is_instance_valid(note_tween) or not note_tween.is_running():return ""
	return "erase_board" if note_erasing else "write_board"

func stroke_lifted() -> bool:
	return document_travel_point.is_finite() or (is_instance_valid(document_target) and document_target.pen_lifted)

func _show_document(note: Dictionary,remaining: float,paused: bool) -> void:
	document_note=note.duplicate(true)
	document_finished=false
	if projector_root.visible and not slide_state.get("automatic",false):
		_layout_page()
		if projection_kind in ["event","focus"] and not measured_source.is_empty():_show_measured_event()
		elif projection_kind=="slide" and not slide_state.is_empty():_static_slide(slide_state,BoardState.slide_progress(slide_state,Time.get_unix_time_from_system()))
	written_note.text="";written_note.hide();equation_clip.hide();drawn_note.clear_points()
	for line in extra_lines:line.clear_points()
	var present:={}
	for item in note.get("objects",[]):
		if not item is Dictionary or present.size()>=BoardState.MAX_OBJECTS*2:continue
		var id:=str(item.get("id",""))
		if id.is_empty():continue
		present[id]=true
		if board_objects.has(id) and int(board_objects[id].get_meta("content_hash",0))!=hash(item):
			board_objects[id].hide();board_objects[id].queue_free();board_objects.erase(id)
		if not board_objects.has(id):
			var ink:=BoardInk.new()
			ink.set_meta("content_hash",hash(item))
			viewport.add_child(ink)
			ink.configure(item)
			board_objects[id]=ink
	for id in board_objects.keys():
		if not present.has(id):board_objects[id].queue_free();board_objects.erase(id)
	_sync_annotation_visibility()
	var progress:=1.-remaining/maxf(float(note.get("duration",1.)),.01)
	_set_document_progress(progress)
	if remaining>0. and not paused:
		note_tween=create_tween()
		note_tween.tween_method(_tick_document,progress,1.,remaining)
		# Float/clock sampling may leave a tiny final prefix when the scheduler
		# finishes a few milliseconds before wall time. Always settle the action.
		note_tween.tween_callback(_set_document_progress.bind(1.))

func _sync_annotation_visibility() -> void:
	var changed:=false
	for item: Dictionary in document_note.get("objects",[]):
		var ink: Control=board_objects.get(str(item.get("id","")))
		if not is_instance_valid(ink):continue
		var shown:=BoardState.annotation_visible(item,slide_state)
		if ink.visible!=shown:ink.visible=shown;changed=true
	if changed and active:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _tick_document(_simulation_progress: float) -> void:
	# A low frame rate may cap simulation delta; both peers still use the host's
	# projected wall clock so material does not finish before its ink is visible.
	var duration:=maxf(.01,float(document_note.get("duration",1.)))
	_set_document_progress(1.-BoardState.remaining(document_note,Time.get_unix_time_from_system())/duration)

func _set_document_progress(value: float) -> void:
	var newly_finished:=value>=1. and not document_finished
	document_finished=value>=1.
	var duration:=maxf(.01,float(document_note.get("duration",1.)))
	var elapsed:=value*duration
	document_travel_point=Vector2.INF
	if not document_note.get("phases",[]).is_empty():
		_set_document_phases(elapsed)
		if active:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		stroke_advanced.emit()
		if newly_finished:_refresh_finished_layout()
		return
	var active_id:=str(document_note.get("active_id",""))
	var targets: Array=document_note.get("target_ids",[])
	var erase_seconds:=float(document_note.get("erase_seconds",0.))
	var replaced:=str(document_note.get("replaced_id",""))
	document_target=null
	for id in board_objects:
		var ink: Control=board_objects[id]
		var ratio:=1.
		if bool(document_note.get("erasing",false)) and id in targets:
			var index:=targets.find(id)
			var local_progress:=clampf(value*targets.size()-index,0.,1.)
			ratio=1.-local_progress
			if local_progress>0. and (local_progress<1. or value>=1.):document_target=ink
		elif id==replaced:
			ratio=1.-clampf(elapsed/maxf(erase_seconds,.01),0.,1.)
			if elapsed<erase_seconds:document_target=ink
		elif id==active_id:
			ratio=clampf((elapsed-erase_seconds)/maxf(duration-erase_seconds,.01),0.,1.)
			if elapsed>=erase_seconds:document_target=ink
		ink.set_reveal(ratio)
	note_erasing=bool(document_note.get("erasing",false)) or elapsed<erase_seconds
	if active:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	stroke_advanced.emit()
	if newly_finished:_refresh_finished_layout()

func _refresh_finished_layout() -> void:
	# Erased/retired animation objects are no longer occupied ink. Refresh even
	# a page hidden for lack of space, so a completed erasure releases it.
	if not active:return
	if projection_kind in ["event","focus"] and not measured_source.is_empty():_show_measured_event()
	elif projection_kind=="slide" and not slide_state.is_empty() and not slide_state.get("automatic",false):show_presentation_slide(slide_state,true)
	elif projector_root.visible:_layout_page()

func _set_document_phases(elapsed: float) -> void:
	# Summing/subtracting phase durations can leave the final stroke a few
	# float ulps short. The authoritative end boundary must settle exactly.
	if elapsed+.00001>=float(document_note.get("duration",0.)):elapsed+=.001
	var reveals:={}
	var wipes: Dictionary={}
	var active_id:=str(document_note.get("active_id",""))
	for id in board_objects:reveals[id]=0. if id==active_id else 1.
	for phase: Dictionary in document_note.phases:
		if phase.kind=="write":reveals[str(phase.id)]=0.
	var current: Dictionary={}
	var progress:=0.
	for phase: Dictionary in document_note.phases:
		current=phase
		var seconds:=maxf(.01,float(phase.seconds))
		progress=clampf(elapsed/seconds,0.,1.)
		if phase.kind=="write":reveals[str(phase.id)]=progress
		elif phase.kind=="erase":
			if phase.has("rect"):
				for target in phase.get("ids",[phase.id]):
					var id:=str(target)
					if progress<1. or id in phase.get("partial_ids",[]):
						reveals[id]=1.;wipes[id]={"rect":phase.rect,"progress":progress}
					else:reveals[id]=0.;wipes.erase(id)
			else:reveals[str(phase.id)]=1.-progress
		if elapsed<seconds:break
		elapsed-=seconds
	document_target=null
	for id in board_objects:
		if wipes.has(id):board_objects[id].set_area_wipe(wipes[id].rect,float(wipes[id].progress))
		else:board_objects[id].set_reveal(float(reveals[id]))
	if current.is_empty():return
	note_erasing=current.kind=="erase" or current.get("tool","")=="erase_board"
	if current.kind=="travel":
		var from: Control=board_objects.get(str(current.from))
		var to: Control=board_objects.get(str(current.to))
		if not is_instance_valid(from) or not is_instance_valid(to):return
		from.set_reveal(float(current.from_ratio));to.set_reveal(float(current.to_ratio))
		document_target=from
		var from_pixel: Vector2=current.get("from_pixel",from.marker_pixel())
		var to_pixel: Vector2=current.get("to_pixel",to.marker_pixel())
		document_travel_point=from_pixel.lerp(to_pixel,progress)
	else:document_target=board_objects.get(str(current.get("id","")))

func _set_note_ratio(ratio: float) -> void:
	written_note.visible_ratio=ratio
	if not written_note.visible:
		equation_clip.size=Vector2(written_equation.size.x*ratio,written_equation.size.y)
		equation_clip.visible=ratio>0.
	var progress:=ratio*float(extra_traces.size()+1)
	_reveal_path(drawn_note,trace_points,minf(progress,1.))
	for index in extra_lines.size():
		if index>=extra_traces.size():extra_lines[index].clear_points()
		else:_reveal_path(extra_lines[index],extra_traces[index],clampf(progress-float(index+1),0.,1.))
	if active:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	stroke_advanced.emit()

func _set_written_equation(value: String) -> void:
	equation_clip.hide()
	written_note.show()
	if "=" not in value and "^" not in value and "/" not in value:return
	var parts:=value.split("=")
	if parts.size()>3:return
	var terms: Array[Dictionary]=[]
	for part in parts:
		var parsed:=Math.parse(part.strip_edges())
		if not parsed.get("ok",false):return
		terms.append(parsed.ast)
	var expression:=terms[0] if terms.size()==1 else {"op":"equation","args":terms}
	written_equation.set_expression(expression,33)
	written_equation.reset_size()
	var extent:=written_equation.size
	if extent.x>W-84 or extent.y>(H-TRACE_ORIGIN.y)*2.:return
	var fit:=minf(1.,260./maxf(1.,extent.x))
	equation_clip.scale=Vector2.ONE*fit
	equation_clip.position=TRACE_ORIGIN-extent*fit*.5
	written_note.hide()

func _reveal_path(line: Line2D,points: PackedVector2Array,ratio: float) -> void:
	if points.size()>=2 and ratio>0.:
		var position_on_trace:=ratio*float(points.size()-1)
		var completed:=floori(position_on_trace)
		line.points=points.slice(0,completed+1)
		if completed<points.size()-1:
			line.add_point(trace_endpoint(points,ratio))
	else:line.clear_points()

func _lesson(stage: Dictionary,animation_requested: bool=false) -> void:
	var showing_slide: bool=not str(stage.get("focus_slide","")).is_empty() or not stage.get("presentation_slide",{}).is_empty()
	_label("%d / %d  ·  %s"%[int(stage.get("index",0))+1,maxi(1,int(stage.get("count",1))),_limited(str(stage.get("title","Lesson")),100)],36 if showing_slide else (46 if event_mode else 54),column,Color("ffd198"))
	if not showing_slide:_clear_slide_clock()
	if stage.get("presentation_slide") is Dictionary and not stage.presentation_slide.is_empty() and not event_mode:
		show_presentation_slide(stage.presentation_slide,true)
		return
	# Physical writing owns the board region below the header. Static slides are
	# optional displays; keeping old dense stage paragraphs here would overlap ink.
	if (not document_note.is_empty() or not stage.get("required_fact_ids",[]).is_empty()) and not showing_slide and not event_mode and not animation_requested and not dedicated_display:return
	var history: Variant=stage.get("board_history",[])
	if event_mode and history is Array and not history.is_empty():
		var trail:=VBoxContainer.new();trail.add_theme_constant_override("separation",4);column.add_child(trail)
		for entry in history.slice(maxi(0,history.size()-2),history.size()):
			if not entry is Dictionary:continue
			var note:=str(entry.get("title",""))
			if not str(entry.get("formula","")).is_empty():note+=" · "+str(entry.formula)
			_label(_limited(note,62),40,trail,Color("b6d5dd"))
	var row := HBoxContainer.new()
	lesson_row=row
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",28)
	column.add_child(row)
	var words := VBoxContainer.new()
	lesson_words=words
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_stretch_ratio = 1.1
	words.add_theme_constant_override("separation",15)
	row.add_child(words)
	var summary := str(stage.get("text",stage.get("caption",""))).strip_edges()
	var focus:=str(stage.get("focus_slide","")).strip_edges()
	if not focus.is_empty() and not event_mode:
		_label(_limited(focus,230),48,words)
		var formula:=str(stage.get("formulas","")).strip_edges()
		if not formula.is_empty():_label(_limited(formula,140),43,words,Color("ffd198"))
	elif event_mode:
		_label(_limited(summary,1300),50,words)
		for field in ["formulas","worked"]:
			if not str(stage.get(field,"")).is_empty(): _label(_limited(str(stage[field]),430),29,words,Color("e9d49e"))
	else:
		var worked := str(stage.get("worked","")).strip_edges()
		var source := worked if not worked.is_empty() else summary
		var sentences := source.split(". ",false)
		var lines := mini(2, sentences.size())
		for index in lines:
			var line := str(sentences[index]).strip_edges()
			if index < sentences.size() - 1 and not line.ends_with("."): line += "."
			_label(_limited(line,125),48,words,Color("e9d49e") if not worked.is_empty() else Color("e7f2fa"))
		var formula := str(stage.get("formulas","")).strip_edges()
		if worked.is_empty() and not formula.is_empty() and not formula.begins_with(str(sentences[0]) if not sentences.is_empty() else summary):
			_label(_limited(formula.get_slice(". ",0),100),43,words,Color("e9d49e"))
	var problem: Dictionary = stage.get("problem",{}) if stage.get("problem",{}) is Dictionary else {}
	var notation: Variant = stage.get("math",problem.get("ast",{}))
	if notation is Dictionary and not notation.is_empty():
		var expression := ExpressionView.new()
		words.add_child(expression)
		if not dedicated_display:expression.ink=Color("192b39");expression.background.bg_color=Color.TRANSPARENT
		expression.set_expression(notation)
	elif notation is String and not notation.is_empty():
		var parsed: Dictionary = preload("res://scripts/mth147/math_core.gd").parse(notation)
		if parsed.get("ok",false):
			var expression := ExpressionView.new()
			words.add_child(expression)
			if not dedicated_display:expression.ink=Color("192b39");expression.background.bg_color=Color.TRANSPARENT
			expression.set_expression(parsed.ast)
		else:_label(_limited(notation,180 if not event_mode else 240),48 if not event_mode else 29,words)
	var visual: Variant = stage.get("diagram",problem.get("diagram",{}))
	if visual is Dictionary and not visual.is_empty():
		illustration=VBoxContainer.new()
		row.add_child(illustration)
		_visual(illustration,visual)
	if not event_mode:
		animation_canvas=MotionCanvas.new()
		animation_canvas.show_progress=false
		animation_canvas.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		animation_canvas.size_flags_stretch_ratio=1.6
		animation_canvas.custom_minimum_size=Vector2(720,1)
		animation_canvas.hide()
		row.add_child(animation_canvas)
		animation_canvas.frame_changed.connect(func():
			if active and projector_root.visible and is_instance_valid(animation_canvas):projector_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE)
	var steps: Variant = stage.get("steps",[])
	if steps is Array:
		for item in steps.slice(0,2 if not event_mode else 4):
			if item is Dictionary:_label("• "+_limited(str(item.get("text","")),85 if not event_mode else 260),40 if not event_mode else 25,words)
			elif item is String:_label("• "+_limited(item,85 if not event_mode else 260),40 if not event_mode else 25,words)

func _clear_slide_clock() -> void:
	_invalidate_automatic_render()
	if not slide_key.is_empty():slide_generation+=1
	slide_key="";slide_state={};slide_page=-1
	if is_instance_valid(slide_tween):slide_tween.kill()

## The room adapter calls this on refresh even when the selected action id is
## unchanged. Ordinary refreshes only compare scalar clock fields; page widgets
## are rebuilt at page boundaries or when an authoritative pause changes.
func show_presentation_slide(slide: Dictionary,force: bool=false) -> void:
	if not active or event_mode:return
	if slide.is_empty():
		if not slide_key.is_empty():_clear_projection()
		_sync_annotation_visibility()
		if not animation_active and not focus_active:_set_projector(false)
		return
	var key:=str(slide.get("id",""))
	if slide.get("automatic",false):
		# Note transport already contains bounded physical reference geometry;
		# reconstruct local focus without mutating the cached prepared document.
		var rendered:=slide.duplicate(false)
		rendered.handwritten_reference_rects=BoardState.handwritten_reference_rects(document_note,slide,Time.get_unix_time_from_system())
		if projection_kind!="slide" or slide_key!=key or not is_instance_valid(automatic_slide_view):
			_clear_projection()
			projection_kind="slide";animation_active=false
			slide_state=slide;slide_key=key
			projector_root.z_index=-1
			page_margin.hide();measured_root.show()
			automatic_slide_view=SlideRenderer.new()
			measured_root.add_child(automatic_slide_view)
			automatic_slide_view.frame_changed.connect(_presentation_frame_changed)
			automatic_slide_view.draw.connect(_automatic_slide_drawn)
			automatic_slide_view.configure(rendered)
			_set_projector(true);_layout_page()
			viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		else:
			var previous_geometry: String=automatic_slide_view.geometry_key
			automatic_slide_view.configure(rendered)
			if previous_geometry!=automatic_slide_view.geometry_key:_invalidate_automatic_render()
		slide_state=slide
		_sync_annotation_visibility()
		_set_projector(not bool(slide.get("hidden",false)))
		return
	if projection_kind!="slide" or slide_key!=key:
		_clear_projection()
		projection_kind="slide";animation_active=false
		_label(_limited(str(slide.get("title","Course material")),100),46,column,Color("8dddeb"))
	_set_projector(true)
	var finish:=float(slide.get("finish_at",0.))
	var paused:=float(slide.get("paused_at",-1.))
	var duration:=float(slide.get("duration",0.))
	slide_state=slide
	_sync_annotation_visibility()
	if not force and slide_key==key and slide_finish==finish and slide_paused==paused and slide_duration==duration:return
	slide_key=key;slide_finish=finish;slide_paused=paused;slide_duration=duration
	slide_generation+=1
	if is_instance_valid(slide_tween):slide_tween.kill()
	_static_slide(slide,BoardState.slide_progress(slide,Time.get_unix_time_from_system()))
	projector_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func automatic_slide_ready(id: String) -> bool:
	if not active or not projector_root.visible or projection_kind!="slide" or slide_key!=id or not is_instance_valid(automatic_slide_view):return false
	# A dedicated headless authority has no display frame to acknowledge. Keep
	# that server path explicit and distinguish it from native visual evidence.
	return DisplayServer.get_name()=="headless" or (automatic_render_ready==automatic_render_generation and automatic_render_id==id)

func automatic_slide_readiness(id: String) -> Dictionary:
	var ready:=automatic_slide_ready(id)
	var backend:=DisplayServer.get_name()
	var rendered: bool=ready and backend!="headless" and automatic_render_ready==automatic_render_generation and automatic_render_id==id
	return {"ready":ready,"rendered":rendered,"mode":"rendered_frame" if rendered else "logical_headless" if ready and backend=="headless" else "waiting","backend":backend,"generation":automatic_render_generation,"id":id}

func _invalidate_automatic_render() -> void:
	if automatic_render_callback.is_valid() and RenderingServer.frame_post_draw.is_connected(automatic_render_callback):
		RenderingServer.frame_post_draw.disconnect(automatic_render_callback)
	automatic_render_callback=Callable()
	automatic_render_generation+=1
	automatic_render_pending=-1
	automatic_render_ready=-1
	automatic_render_id=""

func _automatic_slide_drawn() -> void:
	# configure()/queue_redraw() only schedule a frame. The CanvasItem draw
	# signal confirms this renderer submitted its commands; frame_post_draw
	# then confirms those commands reached the viewport render target.
	# Headless still emits CanvasItem draw signals, but has no post-draw frame
	# to release a pending connection. Its readiness is explicitly logical.
	if DisplayServer.get_name()=="headless":return
	if not active or not projector_root.visible or projection_kind!="slide" or not is_instance_valid(automatic_slide_view):return
	if not is_instance_valid(viewport) or viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED:return
	if automatic_render_ready==automatic_render_generation or automatic_render_pending==automatic_render_generation:return
	automatic_render_pending=automatic_render_generation
	automatic_render_callback=_automatic_slide_presented.bind(automatic_render_generation,slide_key)
	RenderingServer.frame_post_draw.connect(automatic_render_callback,CONNECT_ONE_SHOT)

func _automatic_slide_presented(generation: int,id: String) -> void:
	# A hidden, replaced or cleared presentation cannot inherit an old frame's
	# receipt, including replacement while the renderer is finishing its draw.
	if generation!=automatic_render_generation or id!=slide_key:return
	if not active or not projector_root.visible or projection_kind!="slide" or not is_instance_valid(automatic_slide_view):return
	automatic_render_callback=Callable()
	automatic_render_ready=generation
	automatic_render_id=id
	automatic_render_pending=-1

func _presentation_frame_changed() -> void:
	if active and is_instance_valid(viewport) and projector_root.visible:
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _static_slide(slide: Dictionary,progress: Dictionary) -> void:
	if not dedicated_display:
		_measured_slide(slide,progress)
		return
	for node in slide_nodes:
		if is_instance_valid(node) and node.get_parent()==column:column.remove_child(node);node.queue_free()
	slide_nodes.clear()
	slide_reveal_text=null;slide_math=null
	var key:=slide_key
	var generation:=slide_generation
	var pages: Array=slide.get("pages",[str(slide.get("text",""))])
	if pages.is_empty():return
	var page_index:=clampi(int(progress.index),0,pages.size()-1)
	slide_page=page_index
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",34);row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(row)
	slide_nodes.append(row)
	var text:=VBoxContainer.new();text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	text.size_flags_stretch_ratio=1.;text.add_theme_constant_override("separation",16);row.add_child(text)
	var template:=str(slide.get("template","concept_intro"))
	var headings:={"concept_intro":"Key idea","diagram_explanation":"Read the diagram","comparison":"Compare the conditions","formula_definitions":"Formula and quantities","worked_example":"Worked example","graph_interpretation":"Read the axes and trend","practical_application":"Apply the method","misconception":"Check the assumption"}
	_label(str(headings.get(template,"Key idea")),28,text,Color("ffc69d") if template=="misconception" else Color("8dddeb"))
	var page:=str(pages[page_index])
	if template=="comparison" and " while " in page:
		var columns:=HBoxContainer.new();columns.add_theme_constant_override("separation",24);text.add_child(columns)
		for part in [page.get_slice(" while ",0),page.substr(page.find(" while ")+7)]:
			var side:=VBoxContainer.new();side.size_flags_horizontal=Control.SIZE_EXPAND_FILL;columns.add_child(side);_label(part,38,side)
	elif template=="worked_example":
		slide_reveal_text=_label(page,42 if slide.get("layout","")=="text" else 38,text,Color("ffe1a8"))
		slide_reveal_text.visible_characters=ceili(float(page.length())*float(progress.reveal))
	else:_label(page,38 if slide.get("layout","")=="split" else 44,text)
	var notation: Variant=slide.get("math",{})
	if notation is String:
		var parsed:=Math.parse(notation)
		notation=parsed.get("ast",{}) if parsed.get("ok",false) else {}
	if notation is Dictionary and not notation.is_empty():
		var expression:=ExpressionView.new();text.add_child(expression)
		if not dedicated_display:expression.ink=Color("192b39");expression.background.bg_color=Color.TRANSPARENT
		expression.set_expression(notation,40)
		if slide.get("progressive",false):
			slide_math=expression
			slide_math.visible=page_index==pages.size()-1 and float(progress.reveal)>=1.
	var visual: Variant=slide.get("diagram",{})
	if visual is Dictionary and not visual.is_empty():
		var drawing:=VBoxContainer.new();drawing.size_flags_horizontal=Control.SIZE_EXPAND_FILL;drawing.size_flags_stretch_ratio=1.
		row.add_child(drawing);_visual(drawing,visual)
	if pages.size()>1:
		slide_nodes.append(_label("%d / %d"%[page_index+1,pages.size()],25,column,Color("b9cbd5")))
	if slide.has("paused_at") or progress.complete:return
	if is_instance_valid(slide_reveal_text) and float(progress.reveal)<1.:
		slide_tween=create_tween()
		slide_tween.tween_method(_tick_slide_reveal,0.,1.,maxf(.01,float(progress.delay)-1.8))
		slide_tween.tween_callback(func():_tick_slide_reveal(1.))
	if page_index<pages.size()-1:
		get_tree().create_timer(maxf(.01,float(progress.delay))).timeout.connect(func():
			if active and slide_generation==generation and slide_key==key:show_presentation_slide(slide_state,true))

func _measured_slide(slide: Dictionary,progress: Dictionary) -> void:
	var pages: Array=slide.get("pages",[str(slide.get("text",""))])
	if pages.is_empty():return
	slide_page=clampi(int(progress.index),0,pages.size()-1)
	var page_text:=str(pages[slide_page])
	var result:=_measured_text(str(slide.get("title","Course material")),page_text,0,slide.get("math",{}),slide.get("diagram",{}))
	if result.is_empty():return
	var elapsed:=float(progress.get("elapsed",0.))
	var seconds:=elapsed+float(progress.get("delay",0.))
	var subpages: Array=result.pages
	var fraction:=float(progress.reveal) if slide.get("progressive",false) else elapsed/maxf(.01,seconds)
	var subpage:=clampi(floori(fraction*subpages.size()),0,subpages.size()-1)
	measured_subpage=subpage;measured_subpages=subpages.size()
	measured_visual_page=slide.has("diagram") and subpage==subpages.size()-1
	if subpage>0:result=_measured_text(str(slide.get("title","Course material")),page_text,subpage,slide.get("math",{}),slide.get("diagram",{}))
	slide_reveal_text=result.label
	slide_nodes=[slide_reveal_text]
	if slide.get("progressive",false):
		slide_reveal_text.visible_characters=ceili(slide_reveal_text.text.length()*clampf(float(progress.reveal)*subpages.size()-subpage,0.,1.))
	if is_instance_valid(slide_math):slide_math.visible=(not slide.has("diagram") or subpage<subpages.size()-1) and (not slide.get("progressive",false) or (slide_page==pages.size()-1 and float(progress.reveal)>=1.))
	if slide.has("paused_at") or progress.complete:return
	var generation:=slide_generation
	var key:=slide_key
	if slide.get("progressive",false) and float(progress.reveal)<1.:
		slide_tween=create_tween()
		slide_tween.tween_method(_tick_slide_reveal,0.,1.,maxf(.01,float(progress.delay)-1.8))
		slide_tween.tween_callback(func():_tick_slide_reveal(1.))
	var reveal_seconds:=maxf(.1,seconds-1.8) if slide.get("progressive",false) else seconds
	var next_subpage:=reveal_seconds*float(subpage+1)/subpages.size()-elapsed
	var delay:=minf(float(progress.delay),next_subpage)
	if subpage<subpages.size()-1 or slide_page<pages.size()-1:
		get_tree().create_timer(maxf(.01,delay)).timeout.connect(func():
			if active and generation==slide_generation and slide_key==key:show_presentation_slide(slide_state,true))

func _tick_slide_reveal(_ratio: float) -> void:
	if not active or slide_state.is_empty():return
	var progress:=BoardState.slide_progress(slide_state,Time.get_unix_time_from_system())
	if int(progress.index)!=slide_page:
		show_presentation_slide(slide_state,true)
		return
	var reveal:=float(progress.reveal)
	if not dedicated_display:
		var subpage:=clampi(floori(reveal*measured_subpages),0,measured_subpages-1)
		if subpage!=measured_subpage:
			show_presentation_slide(slide_state,true)
			return
		reveal=clampf(reveal*measured_subpages-measured_subpage,0.,1.)
	if is_instance_valid(slide_reveal_text):slide_reveal_text.visible_characters=ceili(float(slide_reveal_text.text.length())*reveal)
	if is_instance_valid(slide_math):slide_math.visible=(dedicated_display or not measured_visual_page) and slide_page==slide_state.get("pages",[]).size()-1 and float(progress.reveal)>=1.
	projector_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func show_animation(key: String,state: Dictionary) -> void:
	if not active or event_mode:return
	if not slide_key.is_empty():return
	if state.is_empty():
		animation_active=false
		if is_instance_valid(animation_canvas):animation_canvas.hide()
		if slide_key.is_empty() and not focus_active:_set_projector(false)
		return
	if projection_kind!="animation" or not is_instance_valid(animation_canvas):
		_clear_projection()
		projection_kind="animation"
		_lesson(projection_stage,true)
	if not is_instance_valid(animation_canvas):return
	var show_canvas: bool=animation_canvas.show_checkpoint(key,state)
	animation_active=show_canvas
	animation_canvas.visible=show_canvas
	if not show_canvas:
		if slide_key.is_empty() and not focus_active:_set_projector(false)
		return
	if is_instance_valid(illustration):illustration.visible=false
	var layout: String=animation_canvas.player.scene.get("layout","right")
	lesson_words.visible=layout!="full"
	for item in column.get_children():
		if item!=lesson_row:item.visible=layout!="full"
	lesson_row.move_child(animation_canvas,0 if layout=="left" else lesson_row.get_child_count()-1)
	_set_projector(true)
	projector_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _visual(parent: Node, data: Dictionary) -> void:
	data = _bounded_diagram(data)
	var kind := str(data.get("kind",data.get("type","")))
	if kind in ["graph","complex_plane","unit_circle"]:
		var graph := Graph.new()
		graph.custom_minimum_size = Vector2(700,430)
		parent.add_child(graph)
		graph.configure(data,false)
	elif kind in ["triangle","probability","circuit"]:
		var diagram := Diagram.new()
		diagram.custom_minimum_size = Vector2(700,430)
		parent.add_child(diagram)
		diagram.configure(data,false)
	elif kind == "netlist":
		var circuit := Netlist.new()
		parent.add_child(circuit)
		circuit.configure(data)
	elif kind in ["statistics","table"]:
		var table := Table.new()
		table.custom_minimum_size = Vector2(700,430)
		parent.add_child(table)
		table.configure(data,false)
	elif kind == "image":
		var path := str(data.get("path",data.get("asset","")))
		# Only project resources may be displayed; no arbitrary local or remote URLs.
		if path.begins_with("res://assets/") and ResourceLoader.exists(path):
			var resource := load(path)
			if resource is Texture2D:
				var picture := TextureRect.new()
				picture.texture = resource
				picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				picture.custom_minimum_size = Vector2(700,430)
				parent.add_child(picture)
	else:
		_label(_limited(str(data.get("caption",data.get("label",""))),160),24,parent)

func _bounded_diagram(source: Dictionary) -> Dictionary:
	var data := source.duplicate(true)
	for key in ["parts","components","rows","outcomes","vertices"]:
		if data.get(key) is Array:data[key]=data[key].slice(0,24)
	if data.get("curves") is Array:
		data.curves=data.curves.slice(0,8)
		for i in data.curves.size():
			if data.curves[i] is Dictionary and data.curves[i].get("points") is Array:
				data.curves[i].points=data.curves[i].points.slice(0,256)
	if data.get("points") is Array:data.points=data.points.slice(0,256)
	return data

func request_diagram_action(action: String, data: Dictionary) -> void:
	# Forward only explicit supported interaction requests to an authority adapter.
	if active and action in ["point","highlight","reset"]:diagram_action_requested.emit(action,data.duplicate(true))

func _label(value: String, size: int, parent: Node, color: Color=Color("e7f2fa")) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color if dedicated_display else Color("192b39"))
	parent.add_child(label)
	return label

func _limited(value: String, length: int) -> String:
	return value.substr(0,length)+( "…" if value.length()>length else "")
