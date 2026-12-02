extends Control
## Small bounded vector document renderer. Geometry is compiled once; animation
## changes only the visible path prefix. No network traffic is needed per frame.
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
const INK=Color("192b39")
const Eraser=preload("res://scripts/campus/academics/board_eraser.gd")
const WIPE_SHADER=preload("res://scripts/campus/academics/board_wipe.gdshader")
var wipe_material: ShaderMaterial
var wipe_point:=Vector2.INF
var object_id:=""
var ink_color:=INK
var ink_width:=2.4
var highlighted:=false
var paths: Array[PackedVector2Array]=[]
var distances: Array[float]=[]
var total_length:=0.
var segments: Array[Dictionary]=[]
var pen_lifted:=false
var reveal:=0.
var endpoint:=Vector2.ZERO
var completed_segments:=PackedVector2Array()
var partial_segment:=PackedVector2Array()
var cumulative_lengths: Array[float]=[]
var cumulative_times: Array[float]=[]
var total_seconds:=0.
var ink_prefix_counts: Array[int]=[0]
var all_ink_points:=PackedVector2Array()
var has_reveal:=false

func configure(item: Dictionary) -> void:
	object_id=str(item.id)
	ink_color=Color.from_string(str(item.get("color","#192b39")),INK)
	ink_width=clampf(float(item.get("width",2.4)),1.,10.)
	highlighted=bool(item.get("highlighted",false)) or bool(item.get("selected",false))
	position=item.position
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	for path in item.get("paths",[]):
		if path is PackedVector2Array and path.size()>=2:paths.append(path)
	if paths.is_empty() and not str(item.get("text","")).is_empty():
		var content:=Primitives.for_action({"fact":str(item.text)})
		for path in content.paths:paths.append(path)
	var previous:=Vector2.INF
	for path in paths:
		if previous.is_finite() and previous.distance_to(path[0])>1.5:
			var gap:=previous.distance_to(path[0])
			var travel:=gap*(3. if gap>80. else .55)
			segments.append({"a":previous,"b":path[0],"length":travel,"seconds":Primitives.stroke_travel_seconds(previous,path[0],false),"ink":false});total_length+=travel
		var length:=0.
		for index in range(1,path.size()):
			var distance:=path[index-1].distance_to(path[index])
			segments.append({"a":path[index-1],"b":path[index],"length":distance,"seconds":Primitives.stroke_travel_seconds(path[index-1],path[index],true),"ink":true});length+=distance
		distances.append(length)
		total_length+=length
		previous=path[-1]
	# Cache cumulative distance and the already compiled ink path. Revealing
	# or erasing now locates the current stroke by binary search; no per-frame
	# traversal of hundreds of already-completed glyph segments.
	var accumulated:=0.0
	for segment in segments:
		accumulated+=float(segment.length)
		cumulative_lengths.append(accumulated)
		total_seconds+=float(segment.seconds)
		cumulative_times.append(total_seconds)
		if segment.ink:all_ink_points.append(segment.a);all_ink_points.append(segment.b)
		ink_prefix_counts.append(all_ink_points.size())

func set_reveal(value: float) -> void:
	if wipe_point.is_finite():
		wipe_point=Vector2.INF
		material=null
	value=clampf(value,0.,1.)
	# Approximate interior updates may be redundant, but exact endpoints must
	# finish the last glyph (or remove all ink), even after a near-end frame.
	if has_reveal and (reveal==value or (value>0. and value<1. and reveal>0. and reveal<1. and is_equal_approx(reveal,value))):return
	has_reveal=true
	reveal=value
	pen_lifted=false
	completed_segments=PackedVector2Array();partial_segment=PackedVector2Array()
	endpoint=paths[0][0] if not paths.is_empty() else Vector2.ZERO
	if value==0. or paths.is_empty():queue_redraw();return
	if value==1.:
		completed_segments=all_ink_points
		endpoint=paths[-1][-1]
		queue_redraw();return
	var target:=total_seconds*value
	var index:=cumulative_times.bsearch(target,false)
	completed_segments=all_ink_points.slice(0,ink_prefix_counts[index])
	if index>=segments.size():
		endpoint=paths[-1][-1]
		queue_redraw();return
	var segment: Dictionary=segments[index]
	var prior:=cumulative_times[index-1] if index>0 else 0.0
	var ratio:=clampf((target-prior)/maxf(float(segment.seconds),.000001),0.,1.)
	endpoint=segment.a.lerp(segment.b,ratio)
	pen_lifted=not bool(segment.ink)
	if segment.ink:partial_segment=PackedVector2Array([segment.a,endpoint])
	queue_redraw()

func set_area_wipe(rect: Rect2,progress: float) -> void:
	if reveal!=1. or not has_reveal:set_reveal(1.)
	if wipe_material==null:
		wipe_material=ShaderMaterial.new()
		wipe_material.shader=WIPE_SHADER
	if material!=wipe_material:material=wipe_material
	var sweep:=Eraser.sample(rect,progress)
	wipe_material.set_shader_parameter("object_origin",position)
	wipe_material.set_shader_parameter("wipe_bounds",Vector4(rect.position.x,rect.position.y,rect.end.x,rect.end.y))
	wipe_material.set_shader_parameter("wipe_edge",Vector3(sweep.top,sweep.bottom,sweep.cut))
	wipe_material.set_shader_parameter("reverse_wipe",sweep.reverse)
	wipe_point=sweep.point;pen_lifted=false

func marker_pixel() -> Vector2:
	return wipe_point if wipe_point.is_finite() else position+endpoint

func _draw() -> void:
	if not completed_segments.is_empty():
		if highlighted:draw_multiline(completed_segments,Color(1.,.75,.15,.6),ink_width+7.,true)
		draw_multiline(completed_segments,ink_color,ink_width,true)
	if partial_segment.size()==2:draw_line(partial_segment[0],partial_segment[1],ink_color,ink_width,true)
