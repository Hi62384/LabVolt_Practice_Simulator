extends Control
## Reusable letterboxed drawing surface. May be mounted in a SubViewport.
const Document=preload("res://scripts/procedural_animation/document.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const ExpressionView=preload("res://scripts/math_ui/expression_view.gd")
const PresentationLayout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const GraphGeometry=preload("res://scripts/procedural_animation/graph_geometry.gd")
const SpatialView=preload("res://scripts/procedural_animation/spatial_view.gd")
const MotionMath=preload("res://scripts/procedural_animation/motion_math.gd")
const INK:=Color("e2edf4")
const ACCENT:=Color("46dfc1")
signal frame_changed
var player:=Playback.new()
@export var show_progress:=true
## Developer-only geometry overlay. Normal focus uses the artwork's ink.
@export var show_diagnostic_bounds:=false
var presentation_mode:=false:
	set(value):
		if presentation_mode==value:return
		presentation_mode=value
		if is_node_ready():_redraw_frame()
# Signed remaining phase error in animation seconds, consumed gradually.
var clock_error:=0.
var checkpoint_time:=NAN
var checkpoint_presentation_time:=NAN
var checkpoint_playing:=false
var plot_cache: Dictionary={}
var shade_cache: Dictionary={}
var notation_cache: Dictionary={}
var sync_key:=""
var checkpoint_revision:=-1
var font: Font
var data_status:=""
var stage_clip:=Control.new()
var artwork:=Node2D.new()
var object_transform:=Transform2D.IDENTITY
var focus_ids: Array[String]=[]
var graph_planes: Array=[]
var surface: Node2D
var clip_nodes: Dictionary={}
var shape_cache: Dictionary={}
var spatial_views: Dictionary={}

func set_focus_ids(values: Array) -> void:
	var next: Array[String]=[]
	for value in values:
		if value is String and player.objects.has(value) and value not in next:next.append(value)
	if next==focus_ids:return
	focus_ids=next
	_queue_frame()
	frame_changed.emit()

func _is_highlighted(id: String) -> bool:
	# A narration may point at a whole assembly (for example a group of
	# particles). Groups have no ink of their own, so focus reaches children.
	var current:=id
	while not current.is_empty():
		if current==player.highlight or current in focus_ids:return true
		current=str(player.objects.get(current,{}).get("parent",""))
	return false

func _highlight_rect(item: Dictionary) -> Rect2:
	# Draw in the object's local coordinates, before its animated transform.
	# Signed line displacements and centered circles cannot use the same box.
	var dims:=Vector2(player.property(item,"width"),player.property(item,"height"))
	match str(item.type):
		"line","arrow":return player.object_bounds(item).grow(8.)
		"circle":
			var radius:=clampf(player.property(item,"radius"),.5,500.)
			return Rect2(-Vector2.ONE*radius,Vector2.ONE*radius*2.)
		"ellipse":return Rect2(-dims*.5,dims)
		"path","polygon":
			var points: PackedVector2Array=player.morph_points(item.id,item.get("easing","smooth")) if player.compiled.morph_tracks.has(item.id) else PackedVector2Array()
			if points.is_empty():points=player.path_geometry(str(item.id)).points
			if points.is_empty():return Rect2(Vector2.ZERO,Vector2.ONE)
			var region:=Rect2(points[0],Vector2.ZERO)
			for point in points:region=region.expand(point)
			return region
		"value":
			var font_size:=clampi(roundi(player.property(item,"font")),18,90)
			var caption:=player.formatted_value(player.property(item,"value"),int(item.get("precision",2)))
			if not str(item.get("unit","")).is_empty():caption+=" "+str(item.unit)
			var number_width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x
			var label:=_caption(str(item.get("text","")))
			if label.is_empty():return Rect2(0.,-font.get_ascent(font_size),number_width,font.get_height(font_size)).grow(float(item.get("label_padding",0.)))
			var label_size:=maxi(18,roundi(font_size*.67))
			var label_width:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1.,label_size).x
			var top:=-float(font_size)-12.-font.get_ascent(label_size)
			return Rect2(0.,top,maxf(number_width,label_width),font.get_descent(font_size)-top).grow(float(item.get("label_padding",0.)))
		"text","equation":
			var font_size:=clampi(roundi(player.property(item,"font")),13,90)
			var width:=font.get_string_size(_caption(str(item.get("text",""))),HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x
			return Rect2(0.,-font.get_ascent(font_size),width,font.get_height(font_size)).grow(float(item.get("label_padding",0.)))
	return Rect2(Vector2.ZERO,dims.max(Vector2.ONE))

func _ready() -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	clip_contents=true
	font=ThemeDB.fallback_font
	stage_clip.mouse_filter=MOUSE_FILTER_IGNORE
	stage_clip.clip_contents=true
	add_child(stage_clip)
	stage_clip.add_child(artwork)
	artwork.draw.connect(_draw_artwork)
	resized.connect(_redraw_frame)

func show_checkpoint(key: String,state: Dictionary) -> bool:
	var had_cues: bool=not player.scene.get("cues",[]).is_empty()
	var changed_scene:=key!=sync_key
	var next_revision:=int(state.get("seek_revision",state.get("revision",0)))
	var next_time:=float(state.get("time",0.))
	var next_presentation_time:=float(state.get("presentation_clock",next_time))
	var next_playing:=bool(state.get("playing",false))
	if not is_finite(next_time) or not is_finite(next_presentation_time):return false
	var changed_clock:=changed_scene or next_revision!=checkpoint_revision or not is_equal_approx(next_time,checkpoint_time) or not is_equal_approx(next_presentation_time,checkpoint_presentation_time) or next_playing!=checkpoint_playing
	if changed_scene:
		if not player.restore_checkpoint(state):return false
		plot_cache.clear()
		shade_cache.clear()
		notation_cache.clear()
		shape_cache.clear()
		paint_tiles.clear()
		sync_key=key
		clock_error=0.
		_setup_clip_nodes()
		_setup_spatial_views()
	elif changed_clock:
		if next_revision!=checkpoint_revision or not next_playing or not checkpoint_playing:
			# Explicit seek/restart, or a pause/resume boundary.
			player.seek(next_time,next_presentation_time)
			clock_error=0.
		else:
			var error:=next_time-player.clock
			var duration:=float(player.scene.get("duration",0.))
			if player.scene.get("loop",false) and duration>0.:
				error=fposmod(error+duration*.5,duration)-duration*.5
			clock_error=error
			# A separate presentation clock can keep a continuous physical
			# process moving while authored scene time is held for narration.
			if player.scene.get("simulation",{}).get("clock","")=="presentation":player.seek(player.clock,next_presentation_time)
	checkpoint_revision=next_revision
	checkpoint_time=next_time
	checkpoint_presentation_time=next_presentation_time
	checkpoint_playing=next_playing
	var previous_speed:=player.speed
	player.playing=next_playing
	player.speed=clampf(float(state.get("speed",1.)),.25,4.)
	var focus:=str(state.get("highlight",""))
	var previous_focus:=player.highlight
	player.highlight=focus if player.objects.has(focus) else ""
	var parameters_changed:=player.set_live_parameters(state.get("live_parameters",{}))
	var previous_motion_revision: int=player.motion_revision
	if state.has("motion_history"):
		if not player.set_motion_history(state.motion_history):return false
	if parameters_changed:
		plot_cache.clear()
		shade_cache.clear()
	var previous_series: Dictionary=player.live_series
	player.set_live_series(state.get("live_series",{}))
	var status:=str(state.get("data_status",""))
	var has_cues: bool=not player.scene.get("cues",[]).is_empty()
	var frame_dirty:=changed_scene or changed_clock or previous_speed!=player.speed or previous_focus!=player.highlight or parameters_changed or previous_series!=player.live_series or previous_motion_revision!=player.motion_revision
	if changed_scene or status!=data_status or had_cues!=has_cues:
		data_status=status
		_redraw_frame()
		frame_dirty=true
	elif frame_dirty:_queue_frame()
	if frame_dirty:frame_changed.emit()
	return true

func _process(delta: float) -> void:
	if not is_visible_in_tree() or player.scene.is_empty() or not player.playing:return
	if delta<=0. or not is_finite(delta):return
	var previous_cue:=player.cue_label()
	var previous_clock:=player.clock
	var previous_simulation_time: float=player.simulation_time
	# Correct drift by at most 20% of the ordinary step. A late packet
	# cannot reverse the animation or repeatedly reset a loop.
	var correction:=clampf(clock_error,-delta*player.speed*.2,delta*player.speed*.2)
	clock_error-=correction
	player.advance(delta+correction/player.speed)
	if is_equal_approx(player.clock,previous_clock) and is_equal_approx(player.simulation_time,previous_simulation_time):return
	if not show_progress and not player.compiled.get("has_motion",true):return
	_queue_artwork()
	if show_progress or player.cue_label()!=previous_cue:queue_redraw()
	frame_changed.emit()

func _redraw_frame() -> void:
	if presentation_mode:
		var view:=PresentationLayout.FOCUSED_SOURCE
		var transform:=PresentationLayout.transform(Rect2(Vector2.ZERO,size),true)
		var zoom:=transform.get_scale().x
		stage_clip.position=(size-view.size*zoom)*.5
		stage_clip.size=view.size*zoom
		artwork.position=-view.position*zoom
		artwork.scale=Vector2.ONE*zoom
		_queue_frame()
		return
	var zoom:=minf(size.x/Document.SIZE.x,size.y/Document.SIZE.y)
	var offset:=(size-Document.SIZE*zoom)*.5
	var footer:=503. if data_status.is_empty() else 480.
	if not player.scene.get("cues",[]).is_empty():footer-=23.
	stage_clip.position=offset+Vector2(0.,76.)*zoom
	stage_clip.size=Vector2(Document.SIZE.x,footer-76.)*zoom
	artwork.position=Vector2(0.,-76.)*zoom
	artwork.scale=Vector2.ONE*zoom
	_queue_frame()

func _queue_frame() -> void:
	queue_redraw()
	_queue_artwork()

func _setup_spatial_views() -> void:
	for view: SubViewport in spatial_views.values():
		remove_child(view);view.queue_free()
	spatial_views.clear()
	for id in player.compiled.get("spatial_scenes",{}):
		var item: Dictionary=player.objects[id]
		var view:=SpatialView.new()
		add_child(view)
		view.configure(player.compiled.spatial_scenes[id],Vector2(player.property(item,"width"),player.property(item,"height")))
		spatial_views[id]=view

func _queue_artwork() -> void:
	_update_clip_nodes()
	for id in spatial_views:
		if player.visible_at_time(player.objects[id]):spatial_views[id].apply_state(player.inputs,player.clock)
	artwork.queue_redraw()
	for entry: Dictionary in clip_nodes.values():entry.canvas.queue_redraw()

func _draw() -> void:
	if player.scene.is_empty() or font==null:return
	if presentation_mode:
		draw_rect(Rect2(Vector2.ZERO,size),Color("0b2030"))
		draw_set_transform_matrix(PresentationLayout.transform(Rect2(Vector2.ZERO,size),true))
		for x in range(32,960,48):
			for y in range(100,490,48):draw_circle(Vector2(x,y),1.,Color("214354"))
		return
	var zoom:=minf(size.x/Document.SIZE.x,size.y/Document.SIZE.y)
	if zoom<=0.:return
	var offset:=(size-Document.SIZE*zoom)*.5
	var frame:=Transform2D(0.,Vector2.ONE*zoom,0.,offset)
	draw_set_transform_matrix(frame)
	draw_rect(Rect2(Vector2.ZERO,Document.SIZE),Color("0b2030"))
	draw_rect(Rect2(Vector2(1.,1.),Document.SIZE-Vector2(2.,2.)),Color("2d5969"),false,2.)
	draw_rect(Rect2(0,0,960,76),Color("103344"))
	draw_rect(Rect2(20,20,5,33),ACCENT)
	draw_string(font,Vector2(39,39),player.scene.title,HORIZONTAL_ALIGNMENT_LEFT,892.,32,INK)
	if not str(player.scene.get("subtitle","")).is_empty():
		draw_string(font,Vector2(40,63),player.scene.subtitle,HORIZONTAL_ALIGNMENT_LEFT,888.,19,Color("a8c7d7"))
	for x in range(32,960,48):
		for y in range(100,490,48):draw_circle(Vector2(x,y),1.,Color("214354"))
	if not data_status.is_empty():
		draw_rect(Rect2(17,480,926,24),Color("0b2030"))
		draw_string(font,Vector2(22,498),data_status,HORIZONTAL_ALIGNMENT_LEFT,916.,16,ACCENT)
	var cue_label:=player.cue_label()
	if not cue_label.is_empty():
		var y:=495. if data_status.is_empty() else 474.
		draw_string(font,Vector2(22.,y),cue_label,HORIZONTAL_ALIGNMENT_LEFT,916.,17,Color("ffc671"))
	if show_progress:
		var progress:=player.clock/float(player.scene.duration)
		draw_rect(Rect2(18,505,924,3),Color("254b5a"))
		draw_rect(Rect2(18,505,924*progress,3),ACCENT)
		for cue in player.scene.get("cues",[]):
			var marker_x:=18.+924.*float(cue.at)/float(player.scene.duration)
			draw_line(Vector2(marker_x,502.),Vector2(marker_x,512.),Color("ffc671"),2.,true)

func _draw_artwork() -> void:
	_draw_pass("",artwork)

func _draw_pass(clip_id: String,target: Node2D) -> void:
	if player.scene.is_empty() or font==null:return
	surface=target
	graph_planes.clear()
	var camera:=player.camera_transform()
	var local:=Transform2D.IDENTITY if clip_id.is_empty() else (clip_nodes[clip_id].transform as Transform2D).affine_inverse()
	for item in player.ordered:
		if item.type in ["group","camera"] or not player.visible_at_time(item) or _clip_owner(item)!=clip_id:continue
		var pose:=_pose(item)
		if float(pose.alpha)<=0.:continue
		object_transform=local*camera*pose.transform
		surface.draw_set_transform_matrix(object_transform)
		_draw_object(item,float(pose.alpha))

func _pose(item: Dictionary) -> Dictionary:
	return player.object_pose(item)

func _clip_owner(item: Dictionary) -> String:
	if item.has("route"):return _clip_owner(player.objects[item.route])
	var parent: String=item.get("parent","")
	while not parent.is_empty():
		var group: Dictionary=player.objects[parent]
		if group.has("clip"):return parent
		parent=str(group.get("parent",""))
	return ""

func _setup_clip_nodes() -> void:
	for entry: Dictionary in clip_nodes.values():
		if is_instance_valid(entry.clip):entry.clip.queue_free()
	clip_nodes.clear()
	for item: Dictionary in player.ordered:
		if item.type!="group" or not item.has("clip"):continue
		var mask:=Control.new()
		mask.mouse_filter=Control.MOUSE_FILTER_IGNORE
		mask.clip_contents=true
		var canvas:=Node2D.new()
		mask.add_child(canvas)
		var id:=str(item.id)
		canvas.draw.connect(func():_draw_pass(id,canvas))
		clip_nodes[id]={"clip":mask,"canvas":canvas,"transform":Transform2D.IDENTITY}
	for id in clip_nodes:
		var ancestor:=_clip_owner(player.objects[id])
		var parent: Node=artwork if ancestor.is_empty() else clip_nodes[ancestor].canvas
		parent.add_child(clip_nodes[id].clip)
	_update_clip_nodes()

func _update_clip_nodes() -> void:
	if player.scene.is_empty():return
	for id in clip_nodes:
		var item: Dictionary=player.objects[id]
		var rect: Array=item.clip
		var pose:=player.object_pose(item)
		clip_nodes[id].transform=player.camera_transform()*pose.transform*Transform2D(0.,Vector2(float(rect[0]),float(rect[1])))
	for id in clip_nodes:
		var item: Dictionary=player.objects[id]
		var rect: Array=item.clip
		var entry: Dictionary=clip_nodes[id]
		var transform: Transform2D=entry.transform
		var ancestor:=_clip_owner(item)
		if not ancestor.is_empty():transform=(clip_nodes[ancestor].transform as Transform2D).affine_inverse()*transform
		entry.clip.position=transform.origin
		entry.clip.rotation=transform.get_rotation()
		entry.clip.scale=transform.get_scale()
		entry.clip.size=Vector2(float(rect[2]),float(rect[3]))
		entry.clip.z_index=clampi(int(item.get("layer",0)),-32,32)
		entry.clip.visible=player.visible_at_time(item) and float(player.object_pose(item).alpha)>0.

var paint_tiles: Dictionary={}

func _paint_polygon(item: Dictionary,points: PackedVector2Array,fill: Color) -> void:
	if not item.has("paint"):
		surface.draw_colored_polygon(points,fill)
		return
	var paint: Dictionary=item.paint
	var tint:=Color(paint.color)
	tint.a*=fill.a
	var direction:=Vector2.from_angle(deg_to_rad(float(paint.get("angle",0.))))
	if paint.kind=="linear":
		var low:=INF;var high:=-INF
		for p in points:
			var d:=p.dot(direction)
			low=minf(low,d);high=maxf(high,d)
		var colors:=PackedColorArray()
		for p in points:colors.append(fill.lerp(tint,clampf((p.dot(direction)-low)/maxf(.001,high-low),0.,1.)))
		surface.draw_polygon(points,colors)
		return
	var base:=Color(item.fill)
	var accent:=Color(paint.color)
	var key:=str(paint.kind)+":"+base.to_html(false)+":"+accent.to_html(false)
	if not paint_tiles.has(key):
		# Static paint keys are bounded by the validated object limit.
		var image:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
		base.a=1.;accent.a=1.
		for y in 32:
			for x in 32:
				var marked:=false
				match str(paint.kind):
					"stripes":marked=y<9
					"dots":marked=Vector2(x-16,y-16).length_squared()<36.
					"weave":marked=(x%16<6 and (floori(float(y)/16.)+floori(float(x)/16.))%2==0) or (y%16<6 and (floori(float(y)/16.)+floori(float(x)/16.))%2==1)
				image.set_pixel(x,y,accent if marked else base)
		paint_tiles[key]=ImageTexture.create_from_image(image)
	var uv:=PackedVector2Array()
	var spacing:=float(paint.get("spacing",16.))
	for p in points:uv.append(Vector2(p.dot(direction),p.dot(direction.orthogonal()))/spacing)
	surface.texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
	surface.draw_polygon(points,PackedColorArray([Color(1.,1.,1.,fill.a)]),uv,paint_tiles[key])

func _draw_object(item: Dictionary,alpha: float) -> void:
	var pen:=Color(item.get("color","e2edf4"))
	var fill:=Color(item.get("fill","00000000"))
	pen.a*=alpha
	fill.a*=alpha
	var stroke:=clampf(player.property(item,"stroke"),.5,80. if player.scene.get("version",1)==2 else 20.)
	var dims:=Vector2(player.property(item,"width"),player.property(item,"height")).clamp(Vector2.ONE,Vector2(1920.,1040.))
	var radius:=clampf(player.property(item,"radius"),.5,500.)
	var progress:=clampf(player.property(item,"progress"),0.,1.)
	if item.type in ["path","polygon"] and player.compiled.paths.has(item.id):progress=player.path_reveal_progress(item)
	var outline_width:=float(item.get("outline_width",2. if item.type=="arrow" else 0.))
	var halo_color:=Color(str(item.get("outline_color","0b2030")))
	halo_color.a*=alpha
	if _is_highlighted(str(item.id)):
		if show_diagnostic_bounds:surface.draw_rect(_highlight_rect(item).grow(6.),Color("ffc67199"),false,3.)
		else:
			pen=pen.lightened(.22)
			fill=fill.lightened(.10)
	if outline_width>0. and halo_color.a>0.:_draw_outline(item,dims,radius,progress,halo_color,stroke+outline_width*2.)
	match str(item.type):
		"spatial":
			if spatial_views.has(item.id):surface.draw_texture_rect(spatial_views[item.id].get_texture(),Rect2(Vector2.ZERO,dims),false,Color(1.,1.,1.,alpha))
		"rectangle":
			var box:=Rect2(Vector2.ZERO,dims)
			if fill.a>0.:
				if item.has("paint"):_paint_polygon(item,PackedVector2Array([Vector2.ZERO,Vector2(dims.x,0.),dims,Vector2(0.,dims.y)]),fill)
				else:surface.draw_rect(Rect2(Vector2.ZERO,dims),fill)
			surface.draw_rect(box,pen,false,stroke)
		"round_rect":
			var corner:=minf(radius,minf(dims.x,dims.y)*.5)
			var points:=_rounded_outline(dims,corner)
			if fill.a>0.:_paint_polygon(item,points,fill)
			points.append(points[0])
			_trace(points,pen,stroke,progress,false)
		"circle","point":
			if item.type=="point":fill=pen
			if fill.a>0.:
				if item.has("paint"):
					var circle:=PackedVector2Array()
					for i in 48:circle.append(Vector2.from_angle(TAU*float(i)/48.)*radius)
					_paint_polygon(item,circle,fill)
				else:surface.draw_circle(Vector2.ZERO,radius,fill,true,-1.,true)
			surface.draw_arc(Vector2.ZERO,radius,0.,TAU*progress,48,pen,stroke,true)
		"arc":
			var from:=deg_to_rad(player.property(item,"angle_start"))
			var to:=deg_to_rad(player.property(item,"angle_end"))
			var end:=lerpf(from,to,progress)
			surface.draw_arc(Vector2.ZERO,radius,from,end,64,pen,stroke,true)
			if item.get("arrowhead",false) and progress>0.:
				var endpoint:=Vector2.from_angle(end)*radius
				var tangent:=Vector2.from_angle(end+signf(to-from)*PI*.5)
				_draw_head(endpoint-tangent*minf(radius*absf(end-from),maxf(8.,stroke*4.)),endpoint,pen,stroke,halo_color,outline_width)
		"ellipse":
			var outline:=PackedVector2Array()
			for i in 49:
				var angle:=TAU*float(i)/48.*progress
				outline.append(Vector2(cos(angle),sin(angle))*dims*.5)
			if fill.a>0. and progress>=1.:_paint_polygon(item,outline.slice(0,-1),fill)
			surface.draw_polyline(outline,pen,stroke,true)
		"line","arrow":
			var endpoint:=Vector2(player.property(item,"width"),player.property(item,"height"))
			_line(Vector2.ZERO,endpoint*progress,pen,stroke,item.get("dash",false),item.type=="arrow")
		"path","polygon":
			var points:=PackedVector2Array()
			var morphing: bool=player.compiled.morph_tracks.has(item.id)
			if morphing:points=player.morph_points(item.id,item.get("easing","smooth"))
			else:
				points=player.path_geometry(str(item.id)).points.duplicate()
				# The motion path closes polygons for sampling; the fill polygon
				# must contain only distinct vertices.
				if item.type=="polygon" and points.size()>1 and points[-1].is_equal_approx(points[0]):points.resize(points.size()-1)
			if item.type=="polygon":
				if fill.a>0. and (not morphing or not Geometry2D.triangulate_polygon(points).is_empty()):
					_paint_polygon(item,points,fill)
				if morphing:points=points.duplicate()
				points.append(points[0])
			_trace(points,pen,stroke,progress,item.get("dash",false))
			if item.get("arrowhead",false):
				var revealed:=traced_points(points,progress)
				if revealed.size()>1:_draw_head(revealed[-2],revealed[-1],pen,stroke,halo_color,outline_width)
		"text","equation":
			var ast: Dictionary=player.compiled.notation.get(item.id,{})
			var font_size:=clampi(roundi(player.property(item,"font")),13,90)
			if ast.is_empty():
				var label:=_caption(str(item.get("text","")))
				_draw_label(label.substr(0,ceili(label.length()*progress)),Vector2.ZERO,font_size,pen,item,alpha)
			else:_draw_notation(item.id,ast,font_size,dims.x,progress,pen)
		"graph":_graph(item,dims,pen,stroke,progress,alpha)
		"particles":
			for sample: Dictionary in player.particle_samples(item):
				if sample.visible:surface.draw_circle(sample.position,minf(20.,radius),pen,true,-1.,true)
		"value":
			var label:=str(item.get("text",""))
			var font_size:=clampi(roundi(player.property(item,"font")),18,90)
			if not label.is_empty():_draw_label(_caption(label),Vector2(0.,-font_size-12.),maxi(18,roundi(font_size*.67)),pen,item,alpha)
			var caption:=player.formatted_value(player.property(item,"value"),int(item.get("precision",2)))
			if not str(item.get("unit","")).is_empty():caption+=" "+str(item.unit)
			_draw_label(caption,Vector2.ZERO,font_size,pen,item,alpha)
		"grid":_draw_grid(item,dims,pen,stroke)
		"coil":_draw_coil(Vector2.ZERO,dims,clampi(roundi(player.property(item,"turns")),1,32),pen,stroke)
		"component":
			_draw_component(item,dims,pen,stroke,fill)
			if item.get("symbol","") in ["ac_source","battery"] and (item.has("polarity") or item.get("bindings",{}).has("polarity") or item.get("tracks",{}).has("polarity")):_draw_polarity(item,dims,alpha)
		"table":_draw_table(item,dims,pen,stroke)

## Text is laid out with actual font metrics. A narrow authored width must
## never clip a significant digit or unit; the validation bounds expose the
## complete readout so a crowded layout can be repaired explicitly.
func _draw_label(caption: String,baseline: Vector2,font_size: int,ink: Color,item: Dictionary,alpha: float) -> void:
	var padding:=float(item.get("label_padding",4.))
	if item.has("label_background"):
		var background:=Color(str(item.label_background));background.a*=alpha
		var measured:=Vector2(font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x,font.get_height(font_size))
		surface.draw_rect(Rect2(baseline-Vector2(0.,font.get_ascent(font_size)),measured).grow(padding),background)
	var outline_width:=int(item.get("outline_width",0))
	if outline_width>0:
		var outline:=Color(str(item.get("outline_color","0b2030")));outline.a*=alpha
		surface.draw_string_outline(font,baseline,caption,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size,outline_width,outline)
	surface.draw_string(font,baseline,caption,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size,ink)

func _draw_polarity(item: Dictionary,dims: Vector2,alpha: float) -> void:
	var polarity:=player.property(item,"polarity")
	var neutral:=absf(polarity)<.0001
	var left:="0" if neutral else "+" if polarity>0. else "−"
	var right:="0" if neutral else "−" if polarity>0. else "+"
	var style: Dictionary={"label_background":"0b2030","label_padding":3.,"outline_width":1.,"outline_color":"0b2030"}
	var positive:=Color("ff8184",alpha);var negative:=Color("82c8dc",alpha)
	# Terminals remain fixed while only the signs change. The signs are
	# outside the source circle and differ by shape as well as color.
	_draw_label(left,Vector2(-24.,dims.y*.5+8.),24,Color("e2edf4",alpha) if neutral else positive if polarity>0. else negative,style,alpha)
	_draw_label(right,Vector2(dims.x+8.,dims.y*.5+8.),24,Color("e2edf4",alpha) if neutral else negative if polarity>0. else positive,style,alpha)

func _draw_outline(item: Dictionary,dims: Vector2,radius: float,progress: float,ink: Color,width: float) -> void:
	match str(item.type):
		"rectangle":surface.draw_rect(Rect2(Vector2.ZERO,dims),ink,false,width)
		"round_rect":
			var points:=_rounded_outline(dims,minf(radius,minf(dims.x,dims.y)*.5));points.append(points[0]);_trace(points,ink,width,progress,false)
		"circle","point":surface.draw_arc(Vector2.ZERO,radius,0.,TAU*progress,48,ink,width,true)
		"arc":surface.draw_arc(Vector2.ZERO,radius,deg_to_rad(player.property(item,"angle_start")),deg_to_rad(lerpf(player.property(item,"angle_start"),player.property(item,"angle_end"),progress)),64,ink,width,true)
		"ellipse":
			var points:=PackedVector2Array()
			for i in 49:points.append(Vector2.from_angle(TAU*float(i)/48.*progress)*dims*.5)
			surface.draw_polyline(points,ink,width,true)
		"line","arrow":
			var endpoint:=Vector2(player.property(item,"width"),player.property(item,"height"))*progress
			if item.type=="arrow":
				# Draw the halo around the same arrow geometry. Recomputing a
				# wider arrow would alter its length-dependent quantitative shape.
				var geometry:=MotionMath.arrow_geometry(Vector2.ZERO,endpoint,player.property(item,"stroke"))
				if geometry.is_empty():return
				if not (geometry.base as Vector2).is_zero_approx():surface.draw_line(Vector2.ZERO,geometry.base,ink,float(geometry.stroke)+maxf(0.,width-player.property(item,"stroke")),true)
				var edge: PackedVector2Array=geometry.head.duplicate();edge.append(edge[0]);surface.draw_polyline(edge,ink,maxf(1.,width-player.property(item,"stroke")),true)
			else:_line(Vector2.ZERO,endpoint,ink,width,item.get("dash",false),false)
		"path","polygon":
			var points: PackedVector2Array=player.morph_points(item.id,item.get("easing","smooth")) if player.compiled.morph_tracks.has(item.id) else player.path_geometry(str(item.id)).points
			_trace(points,ink,width,progress,item.get("dash",false))

func _draw_head(from: Vector2,to: Vector2,ink: Color,width: float,outline: Color,outline_width: float) -> void:
	var geometry:=MotionMath.arrow_geometry(from,to,width)
	if geometry.is_empty():return
	if outline_width>0.:
		var edge: PackedVector2Array=geometry.head.duplicate();edge.append(edge[0]);surface.draw_polyline(edge,outline,outline_width*2.,true)
	surface.draw_colored_polygon(geometry.head,ink)

func _draw_notation(id: String,ast: Dictionary,font_size: int,width: float,progress: float,ink: Color) -> void:
	const LAYOUT_FONT:=30
	if not notation_cache.has(id):
		var layout:=ExpressionView.new()
		layout.set_expression(ast,LAYOUT_FONT)
		notation_cache[id]={"operations":layout.operations,"width":layout.custom_minimum_size.x-24.}
		layout.free()
	var entry: Dictionary=notation_cache[id]
	var ratio:=minf(float(font_size)/LAYOUT_FONT,width/maxf(1.,float(entry.width)))
	var anchor:=Vector2(12.,12.+LAYOUT_FONT)
	var operations: Array=entry.operations
	for i in ceili(float(operations.size())*progress):
		var operation: Array=operations[i]
		if operation[0]=="text":
			surface.draw_string(font,(operation[2]-anchor)*ratio,operation[1],HORIZONTAL_ALIGNMENT_LEFT,-1.,maxi(1,roundi(float(operation[3])*ratio)),ink)
		else:surface.draw_line((operation[1]-anchor)*ratio,(operation[2]-anchor)*ratio,ink,maxf(1.,ratio*1.5),true)

func _caption(text: String) -> String:
	for id in player.compiled.names:
		var slot: int=player.compiled.names.find(id)
		if text.contains("{"+id+"}"):text=text.replace("{"+id+"}",player.formatted_value(float(player.inputs[slot]),2))
	return text

func _line(from: Vector2,to: Vector2,ink: Color,width: float,dash: bool,arrow: bool) -> void:
	if from.is_equal_approx(to):return
	var shaft_end:=to
	var shaft_width:=width
	var geometry: Dictionary={}
	if arrow:
		geometry=MotionMath.arrow_geometry(from,to,width)
		if geometry.is_empty():return
		shaft_end=geometry.base
		shaft_width=geometry.stroke
	if not from.is_equal_approx(shaft_end):
		if dash:surface.draw_dashed_line(from,shaft_end,ink,shaft_width,12.)
		else:surface.draw_line(from,shaft_end,ink,shaft_width,true)
	if arrow:surface.draw_colored_polygon(geometry.head,ink)

static func _rounded_outline(dims: Vector2,radius: float) -> PackedVector2Array:
	var points:=PackedVector2Array()
	var centers: Array[Vector2]=[Vector2(dims.x-radius,radius),dims-Vector2.ONE*radius,Vector2(radius,dims.y-radius),Vector2.ONE*radius]
	for i in 4:
		for j in 9:
			var angle: float=(float(i)-1.+float(j)/8.)*PI*.5
			var point: Vector2=centers[i]+Vector2(cos(angle),sin(angle))*radius
			if points.is_empty() or not points[-1].is_equal_approx(point):points.append(point)
	if points.size()>1 and points[0].is_equal_approx(points[-1]):points.resize(points.size()-1)
	return points

## A single continuous polyline gives the GPU joined thick geometry instead
## of a series of independently capped segments that leave wedge-shaped gaps.
static func traced_points(points: PackedVector2Array,progress: float) -> PackedVector2Array:
	if points.size()<2 or progress<=0.:return PackedVector2Array()
	var total:=0.
	for i in range(1,points.size()):total+=points[i-1].distance_to(points[i])
	var remaining:=total*clampf(progress,0.,1.)
	var result:=PackedVector2Array([points[0]])
	for i in range(1,points.size()):
		if remaining<=0.:break
		var span:=points[i-1].distance_to(points[i])
		if span<=.00001:continue
		result.append(points[i-1].lerp(points[i],minf(1.,remaining/span)))
		remaining-=span
	return result

func _trace(points: PackedVector2Array,ink: Color,width: float,progress: float,dash: bool) -> void:
	var visible_points:=traced_points(points,progress)
	if visible_points.size()<2:return
	if dash:
		for i in range(1,visible_points.size()):_line(visible_points[i-1],visible_points[i],ink,width,true,false)
	else:surface.draw_polyline(visible_points,ink,width,true)

func _graph(item: Dictionary,dims: Vector2,pen: Color,stroke: float,progress: float,alpha: float) -> void:
	# Reserve real space for axes instead of painting tick values, axis labels
	# and the waveform onto the same bottom row.
	var inset:=GraphGeometry.inset(item.has("legend"))
	var plot_size:=GraphGeometry.plot_size(dims,item.has("legend"))
	if plot_size.x<GraphGeometry.MINIMUM_PLOT_SIZE.x or plot_size.y<GraphGeometry.MINIMUM_PLOT_SIZE.y:return
	surface.draw_set_transform_matrix(object_transform.translated_local(inset))
	_graph_body(item,plot_size,pen,stroke,progress,alpha)
	surface.draw_set_transform_matrix(object_transform)

func _graph_body(item: Dictionary,dims: Vector2,pen: Color,stroke: float,progress: float,alpha: float) -> void:
	var x0:=player.property(item,"x_min")
	var x1:=player.property(item,"x_max")
	var y0:=player.property(item,"y_min")
	var y1:=player.property(item,"y_max")
	if x1-x0<.0001 or y1-y0<.0001:return
	var bounds:=Rect2(x0,y0,x1-x0,y1-y0)
	bounds=GraphGeometry.effective_bounds(bounds,dims,bool(item.get("equal_axes",item.has("x_function"))))
	# Multiple traces on the exact same axes share one backing plane. A later
	# phase curve or midline must not paint an opaque rectangle over earlier ink.
	var plane: Array=[object_transform,bounds,dims]
	var first_plane:=plane not in graph_planes
	if first_plane:
		graph_planes.append(plane)
		if item.has("legend"):_draw_graph_legend(item,dims,bounds)
		surface.draw_rect(Rect2(Vector2.ZERO,dims),Color("102f40"))
		for i in range(1,8):
			var gx:=dims.x*i/8.
			surface.draw_line(Vector2(gx,0.),Vector2(gx,dims.y),Color("254c5b"))
		for j in range(1,5):
			var gy:=dims.y*j/5.
			surface.draw_line(Vector2(0.,gy),Vector2(dims.x,gy),Color("254c5b"))
	if item.has("shade"):
		_draw_shaded_graph(item,bounds,dims,Vector2(x0,lerpf(x0,x1,progress)),alpha)
	if first_plane:
		surface.draw_rect(Rect2(Vector2.ZERO,dims),Color("87a5b1"),false,1.)
		var axes:=Vector2(-bounds.position.x/bounds.size.x,bounds.end.y/bounds.size.y)*dims
		if bounds.position.y<0. and bounds.end.y>0.:surface.draw_line(Vector2(0.,axes.y),Vector2(dims.x,axes.y),Color("87a5b1"),2.,true)
		if bounds.position.x<0. and bounds.end.x>0.:surface.draw_line(Vector2(axes.x,0.),Vector2(axes.x,dims.y),Color("87a5b1"),2.,true)
	var points:=PackedVector2Array()
	if item.has("data_series"):
		points=player.live_series.get(item.data_series,PackedVector2Array())
		if points.is_empty():
			surface.draw_string(font,Vector2(12.,30.),"Waiting for live data",HORIZONTAL_ALIGNMENT_LEFT,dims.x-24.,20,INK)
	else:
		points=_graph_points(item,x0,x1)
	_draw_plot(points,bounds,dims,pen,stroke,progress,item.get("plot_style","line")=="scatter")
	if item.has("marker"):
		var data: Vector2=player.graph_cursor(item)
		if data.is_finite() and data.x>=bounds.position.x and data.x<=bounds.end.x and data.y>=bounds.position.y and data.y<=bounds.end.y:
			var pixel:=Vector2((data.x-bounds.position.x)/bounds.size.x,(bounds.end.y-data.y)/bounds.size.y)*dims
			var ink:=Color(item.marker.get("color","ffc671"));ink.a*=alpha
			if item.marker.get("guide",true):
				surface.draw_line(Vector2(pixel.x,0.),Vector2(pixel.x,dims.y),Color(ink,.36*ink.a),1.5,true)
				surface.draw_line(Vector2(0.,pixel.y),Vector2(pixel.x,pixel.y),Color(ink,.36*ink.a),1.5,true)
			surface.draw_circle(pixel,float(item.marker.get("radius",5.)),ink,true,-1.,true)
	if first_plane:_draw_graph_limits(item,bounds,dims)

func _draw_shaded_graph(item: Dictionary,bounds: Rect2,dims: Vector2,domain: Vector2,alpha: float) -> void:
	var shade: Dictionary=item.shade
	var start:=maxf(domain.x,float(shade.get("from",domain.x)))
	var finish:=minf(domain.y,float(shade.get("to",domain.y)))
	if finish-start<.0001:return
	var dynamic: bool=player.compiled.animated_shades.get(item.id,false)
	var key: Array=[player.revision,bounds,dims,start,finish,player.clock if dynamic else 0.,player.simulation_time if dynamic else 0.]
	var cached: Dictionary=shade_cache.get(item.id,{})
	if cached.get("key")!=key:
		cached=_shade_geometry(item.id,bounds,dims,start,finish)
		cached.key=key
		shade_cache[item.id]=cached
	var ink:=Color(shade.get("color","46dfc15c"))
	ink.a*=alpha
	if cached.mesh!=null:surface.draw_mesh(cached.mesh,null,Transform2D.IDENTITY,ink)
	if shade.has("between"):
		ink.a=.8*alpha
		_draw_plot(cached.boundary,bounds,dims,ink,2.,1.,false)

func _shade_geometry(id: String,bounds: Rect2,dims: Vector2,start: float,finish: float) -> Dictionary:
	var vertices:=PackedVector2Array()
	var boundary:=PackedVector2Array()
	var previous:=Vector3.INF
	var gain:=Vector2(dims.x/bounds.size.x,-dims.y/bounds.size.y)
	var origin:=Vector2(bounds.position.x,bounds.end.y)
	for i in 97:
		var x:=lerpf(start,finish,float(i)/96.)
		var point:=Vector3(x,player.sample(id,x),player.sample(id,x,"shade"))
		boundary.append(Vector2(x,point.z))
		if previous.is_finite() and point.is_finite():
			var a:=previous.y-previous.z
			var b:=point.y-point.z
			if a*b<0.:
				var crossing:=previous.lerp(point,a/(a-b))
				crossing.z=crossing.y
				_shade_strip(vertices,previous,crossing,origin,gain,dims.y)
				_shade_strip(vertices,crossing,point,origin,gain,dims.y)
			else:_shade_strip(vertices,previous,point,origin,gain,dims.y)
		previous=point
	var mesh: ArrayMesh
	if not vertices.is_empty():
		var arrays: Array=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return {"mesh":mesh,"boundary":boundary}

func _shade_strip(vertices: PackedVector2Array,a: Vector3,b: Vector3,origin: Vector2,gain: Vector2,plot_height: float) -> void:
	var top_left:=(Vector2(a.x,maxf(a.y,a.z))-origin)*gain
	var top_right:=(Vector2(b.x,maxf(b.y,b.z))-origin)*gain
	var bottom_left:=(Vector2(a.x,minf(a.y,a.z))-origin)*gain
	var bottom_right:=(Vector2(b.x,minf(b.y,b.z))-origin)*gain
	var polygon:=PackedVector2Array([top_left,top_right,bottom_right,bottom_left])
	if top_left.y<0. or top_right.y<0.:polygon=_clip_shading_edge(polygon,0.,true)
	if bottom_left.y>plot_height or bottom_right.y>plot_height:polygon=_clip_shading_edge(polygon,plot_height,false)
	for i in range(1,polygon.size()-1):
		if (polygon[i]-polygon[0]).cross(polygon[i+1]-polygon[0])<=0.:continue
		vertices.append(polygon[0])
		vertices.append(polygon[i])
		vertices.append(polygon[i+1])

func _clip_shading_edge(polygon: PackedVector2Array,edge: float,keep_below: bool) -> PackedVector2Array:
	var clipped:=PackedVector2Array()
	if polygon.is_empty():return clipped
	var previous:=polygon[-1]
	var previous_inside:=previous.y>=edge if keep_below else previous.y<=edge
	for point in polygon:
		var inside:=point.y>=edge if keep_below else point.y<=edge
		if inside!=previous_inside:clipped.append(Vector2(lerpf(previous.x,point.x,inverse_lerp(previous.y,point.y,edge)),edge))
		if inside:clipped.append(point)
		previous=point
		previous_inside=inside
	return clipped

func _graph_points(item: Dictionary,x0: float,x1: float) -> PackedVector2Array:
	var minimum:=player.property(item,"u_min") if item.has("x_function") else x0
	var maximum:=player.property(item,"u_max") if item.has("x_function") else x1
	var dynamic: bool=player.compiled.animated_plots.get(item.id,false)
	var key: Array=[player.revision,minimum,maximum,player.clock if dynamic else 0.,player.simulation_time if dynamic else 0.]
	var cached: Dictionary=plot_cache.get(item.id,{})
	if cached.get("key")==key:return cached.values
	var points:=PackedVector2Array()
	var fixed: Array=item.get("points",[])
	if not fixed.is_empty():
		for point in fixed:points.append(Vector2(point[0],point[1]))
	elif maximum>minimum:
		for i in 97:points.append(player.sample_point(item.id,lerpf(minimum,maximum,float(i)/96.)))
	plot_cache[item.id]={"key":key,"values":points}
	return points

func _draw_plot(points: PackedVector2Array,bounds: Rect2,dims: Vector2,pen: Color,stroke: float,progress: float,scatter: bool) -> void:
	var limit:=bounds.grow(.00001)
	var previous:=Vector2.INF
	var origin:=Vector2(bounds.position.x,bounds.end.y)
	var gain:=Vector2(dims.x/bounds.size.x,-dims.y/bounds.size.y)
	for i in mini(points.size(),ceili(progress*maxi(0,points.size()-1))+1):
		var point:=points[i]
		if not point.is_finite() or not limit.has_point(point):
			previous=Vector2.INF
			continue
		var pixel:=(point-origin)*gain
		if scatter:surface.draw_circle(pixel,maxf(2.5,stroke),pen,true,-1.,true)
		elif previous.is_finite():surface.draw_line(previous,pixel,pen,stroke,true)
		previous=pixel

func _draw_graph_legend(item: Dictionary,dims: Vector2,bounds: Rect2) -> void:
	var peers: Array=[]
	var own_pose: Dictionary=player.object_pose(item)
	for other: Dictionary in player.ordered:
		if other.type!="graph" or not other.has("legend") or not player.visible_at_time(other) or _clip_owner(other)!=_clip_owner(item):continue
		var pose: Dictionary=player.object_pose(other)
		if float(pose.alpha)<.01 or not (pose.transform as Transform2D).is_equal_approx(own_pose.transform):continue
		var size:=GraphGeometry.plot_size(Vector2(player.property(other,"width"),player.property(other,"height")),true)
		if not size.is_equal_approx(dims):continue
		var range_rect:=Rect2(player.property(other,"x_min"),player.property(other,"y_min"),player.property(other,"x_max")-player.property(other,"x_min"),player.property(other,"y_max")-player.property(other,"y_min"))
		if not GraphGeometry.effective_bounds(range_rect,dims,bool(other.get("equal_axes",other.has("x_function")))).is_equal_approx(bounds):continue
		peers.append(other)
	if peers.is_empty():return
	var slot:=dims.x/float(peers.size())
	for index in peers.size():
		var trace: Dictionary=peers[index]
		var x:=float(index)*slot
		var name:=str(trace.legend)
		var ink:=Color(trace.get("color","e2edf4"))
		var font_size:=22
		while font_size>18 and font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x>slot-30.:font_size-=1
		surface.draw_line(Vector2(x,-48.),Vector2(x+18.,-48.),ink,4.,true)
		surface.draw_string(font,Vector2(x+24.,-40.),name,HORIZONTAL_ALIGNMENT_LEFT,maxf(1.,slot-28.),font_size,INK)

func _draw_graph_limits(item: Dictionary,bounds: Rect2,dims: Vector2) -> void:
	var tick_width:=minf(100.,dims.x*.5)
	_draw_tick(_axis_number(bounds.position.x),Vector2(0,dims.y+30),tick_width,HORIZONTAL_ALIGNMENT_LEFT)
	_draw_tick(_axis_number(bounds.end.x),Vector2(dims.x-tick_width,dims.y+30),tick_width,HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_tick(_axis_number(bounds.end.y),Vector2(-72.,24.),62.,HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_tick(_axis_number(bounds.position.y),Vector2(-72.,dims.y),62.,HORIZONTAL_ALIGNMENT_RIGHT)
	if dims.x>=260.:
		var middle:=bounds.get_center().x
		_draw_tick(_axis_number(middle),Vector2(dims.x*.5-50.,dims.y+30),100.,HORIZONTAL_ALIGNMENT_CENTER)
	if dims.y>=160. and not (bounds.position.y<0. and bounds.end.y>0.):
		_draw_tick(_axis_number(bounds.get_center().y),Vector2(-72.,dims.y*.5+9.),62.,HORIZONTAL_ALIGNMENT_RIGHT)
	if bounds.position.y<0. and bounds.end.y>0.:
		var y:=bounds.end.y/bounds.size.y*dims.y
		if y>36. and y<dims.y-36.:surface.draw_string(font,Vector2(-44.,y+9.),"0",HORIZONTAL_ALIGNMENT_RIGHT,34.,27,INK)
	if item.has("x_label"):
		_draw_axis_label(str(item.x_label),Vector2(0.,dims.y+63.),dims.x,HORIZONTAL_ALIGNMENT_CENTER)
	if item.has("y_label"):
		_draw_axis_label(str(item.y_label),Vector2(0.,-15.),dims.x,HORIZONTAL_ALIGNMENT_LEFT)

func _draw_tick(value: String,position: Vector2,width: float,alignment: HorizontalAlignment) -> void:
	var size:=25
	while size>18 and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1.,size).x>width:size-=1
	surface.draw_string(font,position,value,alignment,width,size,INK)

func _draw_axis_label(value: String,position: Vector2,width: float,alignment: HorizontalAlignment) -> void:
	var size:=28
	while size>18 and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1.,size).x>width:size-=1
	surface.draw_string(font,position,value,alignment,width,size,INK)

func _axis_number(value: float) -> String:
	if value!=0. and (absf(value)<.01 or absf(value)>=100000.):
		var exponent:=floori(log(absf(value))/log(10.))
		return String.num(value/pow(10.,exponent),1)+"e"+str(exponent)
	return String.num(value,3)

func _draw_grid(item: Dictionary,dims: Vector2,ink: Color,stroke: float) -> void:
	var columns:=clampi(roundi(player.property(item,"columns")),1,24)
	var rows:=clampi(roundi(player.property(item,"rows")),1,16)
	for column in columns+1:
		var x:=dims.x*float(column)/columns
		surface.draw_line(Vector2(x,0.),Vector2(x,dims.y),ink,stroke,true)
	for row in rows+1:
		var y:=dims.y*float(row)/rows
		surface.draw_line(Vector2(0.,y),Vector2(dims.x,y),ink,stroke,true)

func _draw_coil(origin: Vector2,dims: Vector2,turns: int,ink: Color,stroke: float) -> void:
	var key: Array=["coil",origin,dims,turns]
	if not shape_cache.has(key):
		var points:=PackedVector2Array()
		var horizontal:=dims.x>dims.y*1.15
		var coil_size:=Vector2(dims.y,dims.x) if horizontal else dims
		for turn in turns:
			for step in 17:
				var angle:=TAU*float(step)/16.
				var point:=Vector2(coil_size.x*(.5+.5*cos(angle)),coil_size.y*(float(turn)+float(step)/16.)/turns+coil_size.y/float(turns)*.16*sin(angle))
				points.append(origin+(Vector2(point.y,point.x) if horizontal else point))
		if shape_cache.size()>=128:shape_cache.clear()
		shape_cache[key]=points
	surface.draw_polyline(shape_cache[key],ink,stroke,true)

func _draw_component(item: Dictionary,dims: Vector2,ink: Color,stroke: float,fill: Color) -> void:
	var symbol:=str(item.symbol)
	var center:=dims*.5
	var left:=Vector2(0.,center.y)
	var right:=Vector2(dims.x,center.y)
	var a:=Vector2(dims.x*.24,center.y)
	var b:=Vector2(dims.x*.76,center.y)
	if symbol=="transformer":
		var core:=Rect2(dims*Vector2(.28,.12),dims*Vector2(.44,.76))
		surface.draw_rect(core,Color("446477"),false,maxf(12.,dims.x*.055))
		surface.draw_rect(core,Color("b4c4d1"),false,2.)
		_draw_coil(Vector2(dims.x*.16,dims.y*.22),Vector2(dims.x*.24,dims.y*.56),clampi(roundi(player.property(item,"turns")),1,24),Color("ffc671"),stroke)
		_draw_coil(Vector2(dims.x*.60,dims.y*.22),Vector2(dims.x*.24,dims.y*.56),clampi(roundi(player.property(item,"secondary_turns")),1,24),Color("82c8dc"),stroke)
		var sign_value:=signf(player.property(item,"value"))
		if sign_value!=0.:
			var y:=core.position.y
			_line(Vector2(core.get_center().x-30.*sign_value,y),Vector2(core.get_center().x+30.*sign_value,y),ACCENT,stroke,false,true)
		return
	if symbol in ["and","or","not","xor","nand","nor"]:
		_draw_gate(symbol,dims,ink,stroke)
		return
	if symbol=="ground":
		_line(Vector2(center.x,0.),Vector2(center.x,dims.y*.45),ink,stroke,false,false)
		for i in 3:
			var half:=dims.x*(.4-.1*i)
			_line(Vector2(center.x-half,dims.y*(.45+.18*i)),Vector2(center.x+half,dims.y*(.45+.18*i)),ink,stroke,false,false)
		return
	# Circular symbols have a radius constrained by both dimensions. Connect
	# their leads to the actual circle instead of a fixed width fraction.
	if symbol in ["ac_source","motor","meter"]:
		var circle_radius:=minf(dims.x*.26,dims.y*.44)
		a=center-Vector2(circle_radius,0.)
		b=center+Vector2(circle_radius,0.)
	_line(left,a,ink,stroke,false,false)
	_line(b,right,ink,stroke,false,false)
	match symbol:
		"resistor":
			var points:=PackedVector2Array([a])
			for i in 9:points.append(Vector2(lerpf(a.x,b.x,(float(i)+.5)/9.),center.y+(-1. if i%2==0 else 1.)*dims.y*.25))
			points.append(b);surface.draw_polyline(points,ink,stroke,true)
		"capacitor","battery":
			var plate_a:=center.x-dims.x*.07
			var plate_b:=center.x+dims.x*.07
			_line(a,Vector2(plate_a,center.y),ink,stroke,false,false)
			_line(Vector2(plate_b,center.y),b,ink,stroke,false,false)
			_line(Vector2(plate_a,dims.y*.12),Vector2(plate_a,dims.y*.88),ink,stroke,false,false)
			_line(Vector2(plate_b,dims.y*(.12 if symbol=="capacitor" else .3)),Vector2(plate_b,dims.y*(.88 if symbol=="capacitor" else .7)),ink,stroke,false,false)
			if symbol=="battery":
				surface.draw_string(font,Vector2(plate_a-12.,-5.),"+",HORIZONTAL_ALIGNMENT_LEFT,24.,24,ink)
				surface.draw_string(font,Vector2(plate_b-8.,-5.),"−",HORIZONTAL_ALIGNMENT_LEFT,24.,24,ink)
		"inductor":
			var points:=PackedVector2Array([a])
			for i in 65:
				var p:=float(i)/64.
				points.append(Vector2(lerpf(a.x,b.x,p),center.y-absf(sin(p*PI*4.))*dims.y*.34))
			surface.draw_polyline(points,ink,stroke,true)
		"switch":
			surface.draw_circle(a,maxf(3.,stroke*1.4),ink)
			surface.draw_circle(b,maxf(3.,stroke*1.4),ink)
			_line(a,b+Vector2(0.,-dims.y*.4*(1.-clampf(player.property(item,"closed_state"),0.,1.))),ink,stroke,false,false)
		"diode","led":
			var tip:=Vector2(b.x,center.y)
			var triangle:=PackedVector2Array([Vector2(a.x,dims.y*.18),tip,Vector2(a.x,dims.y*.82),Vector2(a.x,dims.y*.18)])
			surface.draw_polyline(triangle,ink,stroke,true)
			_line(Vector2(b.x,dims.y*.18),Vector2(b.x,dims.y*.82),ink,stroke,false,false)
			if symbol=="led":
				_line(Vector2(center.x,-2.),Vector2(center.x+dims.x*.13,-dims.y*.25),ink,stroke*.8,false,true)
				_line(Vector2(center.x+dims.x*.14,2.),Vector2(center.x+dims.x*.27,-dims.y*.21),ink,stroke*.8,false,true)
		"transistor":
			var base_x:=dims.x*.43
			_line(a,Vector2(base_x,center.y),ink,stroke,false,false)
			_line(Vector2(base_x,dims.y*.16),Vector2(base_x,dims.y*.84),ink,stroke,false,false)
			_line(Vector2(base_x,dims.y*.35),Vector2(b.x,dims.y*.05),ink,stroke,false,false)
			_line(Vector2(base_x,dims.y*.65),Vector2(b.x,dims.y*.95),ink,stroke,false,true)
		"ac_source","motor","meter":
			var radius:=minf(dims.x*.26,dims.y*.44)
			surface.draw_arc(center,radius,0.,TAU,48,ink,stroke,true)
			if symbol=="ac_source":
				var points:=PackedVector2Array()
				for i in 33:
					var p:=float(i)/32.
					points.append(center+Vector2((p-.5)*radius*1.5,-sin(p*TAU)*radius*.45))
				surface.draw_polyline(points,ink,stroke,true)
			else:
				surface.draw_string(font,center+Vector2(-12.,10.),"M" if symbol=="motor" else str(item.get("unit","V")),HORIZONTAL_ALIGNMENT_LEFT,radius*1.8,30,ink)

func _draw_gate(symbol: String,dims: Vector2,ink: Color,stroke: float) -> void:
	var a:=dims.x*.20
	var b:=dims.x*.76
	var upper:=dims.y*.14
	var lower:=dims.y*.86
	if symbol=="not":
		var triangle:=PackedVector2Array([Vector2(a,upper),Vector2(b,dims.y*.5),Vector2(a,lower),Vector2(a,upper)])
		surface.draw_polyline(triangle,ink,stroke,true)
		_line(Vector2(0.,dims.y*.5),Vector2(a,dims.y*.5),ink,stroke,false,false)
	elif symbol in ["and","nand"]:
		var outline:=PackedVector2Array([Vector2(a,lower),Vector2(a,upper),Vector2((a+b)*.5,upper)])
		for i in 33:
			var angle:=-PI*.5+PI*float(i)/32.
			outline.append(Vector2((a+b)*.5+cos(angle)*(b-a)*.5,dims.y*.5+sin(angle)*(lower-upper)*.5))
		outline.append(Vector2(a,lower));surface.draw_polyline(outline,ink,stroke,true)
	else:
		var outline:=PackedVector2Array()
		for i in 25:
			var t:=float(i)/24.
			outline.append(Vector2(lerpf(a,b,t),lerpf(upper,dims.y*.5,t*t)))
		for i in 25:
			var t:=float(i)/24.
			outline.append(Vector2(lerpf(b,a,t),lerpf(dims.y*.5,lower,1.-(1.-t)*(1.-t))))
		for i in 25:
			var t:=float(i)/24.
			outline.append(Vector2(a+sin(t*PI)*dims.x*.12,lerpf(lower,upper,t)))
		surface.draw_polyline(outline,ink,stroke,true)
		if symbol=="xor":
			var extra:=PackedVector2Array()
			for i in 25:
				var t:=float(i)/24.
				extra.append(Vector2(a-dims.x*.07+sin(t*PI)*dims.x*.12,lerpf(lower,upper,t)))
			surface.draw_polyline(extra,ink,stroke,true)
	if symbol!="not":
		for row in [.32,.68]:_line(Vector2(0.,dims.y*float(row)),Vector2(a+dims.x*.08 if symbol in ["or","xor","nor"] else a,dims.y*float(row)),ink,stroke,false,false)
	var output:=b
	if symbol in ["not","nand","nor"]:
		var radius:=maxf(4.,dims.x*.035)
		surface.draw_arc(Vector2(b+radius,dims.y*.5),radius,0.,TAU,24,ink,stroke,true)
		output+=radius*2.
	_line(Vector2(output,dims.y*.5),Vector2(dims.x,dims.y*.5),ink,stroke,false,false)

func _draw_table(item: Dictionary,dims: Vector2,ink: Color,stroke: float) -> void:
	var rows: Array=item.get("cells",[])
	if rows.is_empty():return
	var columns:=0
	for row: Array in rows:columns=maxi(columns,row.size())
	var cell:=Vector2(dims.x/columns,dims.y/rows.size())
	var font_size:=clampi(roundi(player.property(item,"font")),18,48)
	for y in rows.size():
		for x in columns:
			var box:=Rect2(Vector2(x,y)*cell,cell)
			surface.draw_rect(box,ink,false,stroke)
			if x<rows[y].size():surface.draw_string(font,box.position+Vector2(8.,cell.y*.5+font_size*.35),_caption(str(rows[y][x])),HORIZONTAL_ALIGNMENT_LEFT,cell.x-16.,font_size,ink)
