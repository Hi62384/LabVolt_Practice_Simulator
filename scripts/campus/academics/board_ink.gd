extends Control
## Small bounded vector document renderer. Geometry is compiled once; animation
## changes only the visible path prefix. No network traffic is needed per frame.
const ExpressionView=preload("res://scripts/math_ui/expression_view.gd")
const Math=preload("res://scripts/mth147/math_core.gd")
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
const INK=Color("ffe1a8")
var object_id:=""
var paths: Array[PackedVector2Array]=[]
var distances: Array[float]=[]
var total_length:=0.
var segments: Array[Dictionary]=[]
var pen_lifted:=false
var reveal:=0.
var endpoint:=Vector2.ZERO
var completed_segments:=PackedVector2Array()
var partial_segment:=PackedVector2Array()
var equation_clip: Control
var equation: Control
var equation_size:=Vector2.ZERO

func configure(item: Dictionary) -> void:
	object_id=str(item.id)
	position=item.position
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	for path in item.get("paths",[]):
		if path is PackedVector2Array and path.size()>=2:paths.append(path)
	if item.get("kind","")=="equation" and _configure_equation(str(item.get("text",""))):return
	if paths.is_empty() and not str(item.get("text","")).is_empty():paths=Primitives.text_paths(str(item.text))
	var previous:=Vector2.INF
	for path in paths:
		if previous.is_finite() and previous.distance_to(path[0])>1.5:
			var gap:=previous.distance_to(path[0])
			var travel:=gap*(3. if gap>80. else 1.)
			segments.append({"a":previous,"b":path[0],"length":travel,"ink":false});total_length+=travel
		var length:=0.
		for index in range(1,path.size()):
			var distance:=path[index-1].distance_to(path[index])
			segments.append({"a":path[index-1],"b":path[index],"length":distance,"ink":true});length+=distance
		distances.append(length)
		total_length+=length
		previous=path[-1]

func _configure_equation(value: String) -> bool:
	var parts:=value.split("=")
	if parts.is_empty() or parts.size()>3:return false
	var terms: Array[Dictionary]=[]
	for part in parts:
		var parsed:=Math.parse(part.strip_edges())
		if not parsed.get("ok",false):return false
		terms.append(parsed.ast)
	equation_clip=Control.new()
	equation_clip.clip_contents=true
	equation_clip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(equation_clip)
	equation=ExpressionView.new()
	equation.ink=INK
	equation.background.bg_color=Color.TRANSPARENT
	equation_clip.add_child(equation)
	equation.set_expression(terms[0] if terms.size()==1 else {"op":"equation","args":terms},38)
	equation.reset_size()
	equation_size=equation.size
	var fit:=minf(1.,minf(660./maxf(1.,equation_size.x),150./maxf(1.,equation_size.y)))
	equation_clip.scale=Vector2.ONE*fit
	equation_clip.position=-equation_size*fit*.5
	return true

func set_reveal(value: float) -> void:
	value=clampf(value,0.,1.)
	if is_equal_approx(reveal,value) and (not completed_segments.is_empty() or is_instance_valid(equation)):return
	reveal=value
	pen_lifted=false
	if is_instance_valid(equation):
		equation_clip.size=Vector2(equation_size.x*value,equation_size.y)
		equation_clip.visible=value>0.
		endpoint=equation_clip.position+Vector2(equation_size.x*value,equation_size.y*.5)*equation_clip.scale
		return
	completed_segments.clear();partial_segment.clear()
	var remaining:=total_length*value
	endpoint=paths[0][0] if not paths.is_empty() else Vector2.ZERO
	for segment in segments:
		var distance:=float(segment.length)
		if remaining>=distance:
			if segment.ink:completed_segments.append(segment.a);completed_segments.append(segment.b)
			remaining-=distance;endpoint=segment.b
		else:
			endpoint=segment.a.lerp(segment.b,remaining/maxf(distance,.001))
			pen_lifted=not bool(segment.ink)
			if segment.ink:partial_segment=PackedVector2Array([segment.a,endpoint])
			queue_redraw();return
	queue_redraw()

func marker_pixel() -> Vector2:
	return position+endpoint

func _draw() -> void:
	if not completed_segments.is_empty():draw_multiline(completed_segments,INK,2.4,true)
	if partial_segment.size()==2:draw_line(partial_segment[0],partial_segment[1],INK,2.4,true)
