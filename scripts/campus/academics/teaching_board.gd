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
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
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
var document_note: Dictionary={}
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
	margin.position=Vector2(42,28)
	margin.size=Vector2(W-84,H-56)
	projector_root.add_child(margin)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation",14)
	margin.add_child(column)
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
	var page:=stage.duplicate(true)
	page._event_content=true
	show_content(course,"lesson",heading,page,status)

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
	if changed and show_page:_layout_page()
	presentation_background.color=Color("112431") if dedicated_display else Color("f5f6f1")
	# The shared viewport must still update for ink when the page is hidden.
	if active and changed:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	elif not active:viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED

func _layout_page() -> void:
	var height:=float(H)
	if not dedicated_display:
		for item: Dictionary in document_note.get("objects",[]):
			var center: Vector2=item.get("position",Vector2.ZERO)
			var extent: Vector2=item.get("size",Vector2.ZERO)
			height=minf(height,center.y-extent.y*.5-16.)
	var factor:=clampf(height/float(H),.25,1.)
	projector_root.scale=Vector2.ONE*factor
	projector_root.position=Vector2(float(W)*(1.-factor)*.5,0.)

func _clear_projection() -> void:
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
	var next_signature:=JSON.stringify([key,note.get("finish_at",0.),note.get("paused_at",0.),note.get("duration",0.)])
	if next_signature==note_signature:return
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

func physical_trace_local_position(offset: Vector2) -> Vector3:
	var uv:=(TRACE_ORIGIN+offset)/Vector2(W,H)-Vector2(.5,.5)
	return Vector3(uv.x*writing_size.x,-uv.y*writing_size.y,0.)

static func trace_local_position(offset: Vector2) -> Vector3:
	var uv:=(TRACE_ORIGIN+offset)/Vector2(W,H)-Vector2(.5,.5)
	return Vector3(uv.x*BOARD_SIZE.x,-uv.y*BOARD_SIZE.y,0.)

func stroke_target() -> Vector3:
	if not active:return Vector3.INF
	if document_travel_point.is_finite():return to_global(physical_trace_local_position(document_travel_point-TRACE_ORIGIN)+Vector3(0,0,.035))
	if is_instance_valid(document_target):return to_global(physical_trace_local_position(document_target.marker_pixel()-TRACE_ORIGIN)+Vector3(0,0,.035 if document_target.pen_lifted else 0.))
	if equation_clip.visible:
		var edge:=equation_clip.position+Vector2(equation_clip.size.x,equation_clip.size.y*.5)*equation_clip.scale
		return to_global(physical_trace_local_position(edge-TRACE_ORIGIN))
	for index in range(extra_traces.size()-1,-1,-1):
		var line:=extra_lines[index]
		if line.get_point_count()>0:return to_global(physical_trace_local_position(line.get_point_position(line.get_point_count()-1)))
	if drawn_note.get_point_count()==0:return Vector3.INF
	return to_global(physical_trace_local_position(drawn_note.get_point_position(drawn_note.get_point_count()-1)))

func initial_stroke_target(note: Dictionary) -> Vector3:
	var id:=str(note.get("active_id",""))
	var erased:=bool(note.get("erasing",false)) or note.has("replaced_id")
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
		if not active or not is_instance_valid(document_target) or not is_instance_valid(note_tween) or not note_tween.is_running() or BoardState.remaining(document_note,Time.get_unix_time_from_system())<=0.:return ""
		return "erase_board" if note_erasing else "write_board"
	if not active or note_key.is_empty() or (trace_points.is_empty() and written_note.visible) or not is_instance_valid(note_tween) or not note_tween.is_running():return ""
	return "erase_board" if note_erasing else "write_board"

func stroke_lifted() -> bool:
	return document_travel_point.is_finite() or (is_instance_valid(document_target) and document_target.pen_lifted)

func _show_document(note: Dictionary,remaining: float,paused: bool) -> void:
	document_note=note.duplicate(true)
	if projector_root.visible:_layout_page()
	written_note.text="";written_note.hide();equation_clip.hide();drawn_note.clear_points()
	for line in extra_lines:line.clear_points()
	var present:={}
	for item in note.get("objects",[]):
		if not item is Dictionary or present.size()>=BoardState.MAX_OBJECTS+1:continue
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
	var progress:=1.-remaining/maxf(float(note.get("duration",1.)),.01)
	_set_document_progress(progress)
	if remaining>0. and not paused:
		note_tween=create_tween()
		note_tween.tween_method(_tick_document,progress,1.,remaining)
		# Float/clock sampling may leave a tiny final prefix when the scheduler
		# finishes a few milliseconds before wall time. Always settle the action.
		note_tween.tween_callback(_set_document_progress.bind(1.))

func _tick_document(_simulation_progress: float) -> void:
	# A low frame rate may cap simulation delta; both peers still use the host's
	# projected wall clock so material does not finish before its ink is visible.
	var duration:=maxf(.01,float(document_note.get("duration",1.)))
	_set_document_progress(1.-BoardState.remaining(document_note,Time.get_unix_time_from_system())/duration)

func _set_document_progress(value: float) -> void:
	var duration:=maxf(.01,float(document_note.get("duration",1.)))
	var elapsed:=value*duration
	document_travel_point=Vector2.INF
	if not document_note.get("phases",[]).is_empty():
		_set_document_phases(elapsed)
		if active:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		stroke_advanced.emit()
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

func _set_document_phases(elapsed: float) -> void:
	var reveals:={}
	var active_id:=str(document_note.get("active_id",""))
	for id in board_objects:reveals[id]=0. if id==active_id else 1.
	var current: Dictionary={}
	var progress:=0.
	for phase: Dictionary in document_note.phases:
		current=phase
		var seconds:=maxf(.01,float(phase.seconds))
		progress=clampf(elapsed/seconds,0.,1.)
		if phase.kind=="write":reveals[str(phase.id)]=progress
		elif phase.kind=="erase":reveals[str(phase.id)]=1.-progress
		if elapsed<seconds:break
		elapsed-=seconds
	document_target=null
	for id in board_objects:board_objects[id].set_reveal(float(reveals[id]))
	if current.is_empty():return
	note_erasing=current.kind=="erase" or current.get("tool","")=="erase_board"
	if current.kind=="travel":
		var from: Control=board_objects.get(str(current.from))
		var to: Control=board_objects.get(str(current.to))
		if not is_instance_valid(from) or not is_instance_valid(to):return
		from.set_reveal(float(current.from_ratio));to.set_reveal(float(current.to_ratio))
		document_target=from
		document_travel_point=from.marker_pixel().lerp(to.marker_pixel(),progress)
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
		if not animation_active and not focus_active:_set_projector(false)
		return
	var key:=str(slide.get("id",""))
	if projection_kind!="slide" or slide_key!=key:
		_clear_projection()
		projection_kind="slide";animation_active=false
		_label(_limited(str(slide.get("title","Course material")),100),46,column,Color("8dddeb"))
	_set_projector(true)
	var finish:=float(slide.get("finish_at",0.))
	var paused:=float(slide.get("paused_at",-1.))
	var duration:=float(slide.get("duration",0.))
	slide_state=slide
	if not force and slide_key==key and slide_finish==finish and slide_paused==paused and slide_duration==duration:return
	slide_key=key;slide_finish=finish;slide_paused=paused;slide_duration=duration
	slide_generation+=1
	if is_instance_valid(slide_tween):slide_tween.kill()
	_static_slide(slide,BoardState.slide_progress(slide,Time.get_unix_time_from_system()))
	projector_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _static_slide(slide: Dictionary,progress: Dictionary) -> void:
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

func _tick_slide_reveal(_ratio: float) -> void:
	if not active or slide_state.is_empty():return
	var progress:=BoardState.slide_progress(slide_state,Time.get_unix_time_from_system())
	if int(progress.index)!=slide_page:
		show_presentation_slide(slide_state,true)
		return
	if is_instance_valid(slide_reveal_text):slide_reveal_text.visible_characters=ceili(float(slide_reveal_text.text.length())*float(progress.reveal))
	if is_instance_valid(slide_math):slide_math.visible=slide_page==slide_state.get("pages",[]).size()-1 and float(progress.reveal)>=1.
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
