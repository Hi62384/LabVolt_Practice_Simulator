extends RefCounted
## Playback and editable scene state. Consumers own the clock and authority.
const Document=preload("res://scripts/procedural_animation/document.gd")
const MotionMath=preload("res://scripts/procedural_animation/motion_math.gd")
const Formula=preload("res://scripts/procedural_animation/formula.gd")
var compiled: Dictionary={}
var scene: Dictionary={}
var objects: Dictionary={}
var ordered: Array=[]
var inputs: Array=[]
var revision:=0
# Changes to playback controls do not invalidate compiled drawing geometry.
var scene_revision:=0
# Only intentional discontinuities change this revision. Highlights and
# ordinary clock samples must never be interpreted as seeks by viewers.
var seek_revision:=0
var clock:=0.
## Neutral presentation/audio-timeline seconds, before playback-speed scaling.
## Scene t still controls authored reveals; sim_t may use this independent clock.
var presentation_clock:=0.
var simulation_time:=0.
var derived_values: Dictionary={}
var numeric_errors: Dictionary={}
var speed:=1.
var playing:=true
var highlight:=""
var history: Array[Dictionary]=[]
var live_parameters: Dictionary={}
var live_series: Dictionary={}
# Piecewise motion parameters preserve already observed events when a live
# parameter changes. This is bounded, serializable, and independent of FPS.
var motion_history: Dictionary={}
var measurements: Dictionary={}
var motion_revision:=0
var _morph_cache: Dictionary={}
var _morph_clock: float=NAN
var _trajectory_cache: Dictionary={}
var _connection_cache: Dictionary={}
var measurement_cache: Dictionary={}
const MAX_MOTION_SEGMENTS:=128

func load_scene(value: Variant) -> bool:
	var checked:=Document.compile(value)
	if not checked.ok:return false
	_install(checked)
	clock=0.
	playing=true
	speed=1.
	highlight=""
	history.clear()
	seek(0.)
	revision+=1
	scene_revision+=1
	seek_revision+=1
	return true

func _install(value: Dictionary) -> void:
	compiled=value
	_morph_cache.clear();_morph_clock=NAN
	_trajectory_cache.clear()
	_connection_cache.clear()
	scene=value.scene
	objects.clear()
	ordered=scene.objects.duplicate()
	for item in ordered:objects[item.id]=item
	if scene.version==2:
		var indices: Dictionary={}
		var layers: Dictionary={}
		for index in ordered.size():
			indices[ordered[index].id]=index
			layers[ordered[index].id]=draw_layer(ordered[index])
		ordered.sort_custom(func(a: Dictionary,b: Dictionary):
			var first:=float(layers[a.id])
			var second:=float(layers[b.id])
			return int(indices[a.id])<int(indices[b.id]) if first==second else first<second)
	else:
		ordered.sort_custom(func(a: Dictionary,b: Dictionary):
			var first:=int(a.get("layer",0))
			var second:=int(b.get("layer",0))
			return str(a.id)<str(b.id) if first==second else first<second)
	inputs=[0.,0.,PI,TAU,0.]
	for id in compiled.names.slice(Document.BASE_NAMES.size()):inputs.append(float(scene.get("parameters",{}).get(id,[0.])[0]))
	derived_values.clear()
	numeric_errors.clear()
	live_parameters.clear()
	live_series.clear()
	motion_history.clear()
	measurements.clear()
	_reset_motion()

## A V2 group places its whole assembly in a layer. Child layers are offsets,
## just like their transforms; otherwise an opaque cutaway can cover every
## particle in a foreground group. Compute this once when installing a scene.
## Keep the original absolute, ID-tiebroken ordering for saved V1 documents.
func draw_layer(item: Dictionary) -> float:
	if scene.get("version",1)!=2:return float(item.get("layer",0.))
	var result:=float(item.get("layer",8. if item.type in ["text","equation","value"] else 0.))
	var parent:=str(item.get("parent",""))
	while not parent.is_empty():
		var group: Dictionary=objects[parent]
		result+=float(group.get("layer",0.))
		parent=str(group.get("parent",""))
	return result

func set_live_series(values: Dictionary) -> void:
	var next: Dictionary={}
	for id in compiled.get("series",{}):
		var points: Variant=values.get(id)
		if not points is PackedVector2Array or points.size()<2 or points.size()>128:continue
		var last_x:=-INF
		var valid:=true
		for point: Vector2 in points:
			if not point.is_finite() or point.x<=last_x:
				valid=false
				break
			last_x=point.x
		if valid:next[id]=points
	live_series=next

func set_live_parameters(values: Dictionary,record_motion: bool=true) -> bool:
	var next: Dictionary={}
	var parameters: Dictionary=scene.get("parameters",{})
	for id in parameters:
		var bounds: Array=parameters[id]
		var value: Variant=values.get(id)
		if Document._number(value,float(bounds[1]),float(bounds[2])):next[id]=float(value)
	if next==live_parameters:return false
	for entries: Array in motion_history.values():
		if entries.size()>=MAX_MOTION_SEGMENTS and float(entries[-1].at)<clock:return false
	live_parameters=next
	_trajectory_cache.clear()
	_connection_cache.clear()
	for slot in range(Document.BASE_NAMES.size(),compiled.parameter_names.size()):
		var id: String=compiled.names[slot]
		inputs[slot]=float(next.get(id,parameters[id][0]))
	_refresh_derived()
	if record_motion:_capture_motion_changes()
	_refresh_measurements()
	return true

func advance(seconds: float) -> void:
	if not playing or scene.is_empty() or not is_finite(seconds) or seconds<0.:return
	var target:=clock+seconds*speed
	var duration:=float(scene.duration)
	var pause_at:=INF
	var pause_clock:=0.
	for cue in scene.get("cues",[]):
		if not cue.get("pause",false):continue
		var at:=float(cue.at)
		var occurrence:=at if at>clock else at+duration if scene.get("loop",false) else INF
		if occurrence<=target and occurrence<pause_at and _cue_should_pause(cue.id,at):
			pause_at=occurrence
			pause_clock=at
	if is_finite(pause_at) and target>=pause_at:
		seek(pause_clock,presentation_clock+pause_at-clock)
		playing=false
	else:
		if scene.get("loop",false) and target>duration:_reset_motion()
		seek(target,presentation_clock+seconds*speed)

func _cue_should_pause(id: String,at: float) -> bool:
	var condition: Expression=compiled.cue_conditions.get(id)
	if condition==null:return true
	var original_clock:=clock
	var original_presentation:=presentation_clock
	seek(at,original_presentation+at-original_clock)
	var pause:=absf(_numeric_value(condition,"cue."+id,0.))>0.
	seek(original_clock,original_presentation)
	return pause

func seek(at: float,presentation_at: float=NAN) -> void:
	if scene.is_empty() or not is_finite(at):return
	var length:=float(scene.duration)
	clock=fposmod(at,length) if scene.get("loop",false) and at>length else clampf(at,0.,length)
	presentation_clock=maxf(0.,presentation_at) if is_finite(presentation_at) else clock
	simulation_time=clock
	if scene.has("simulation"):
		var timing: Dictionary=scene.simulation
		var origin:=presentation_clock if timing.get("clock","scene")=="presentation" else clock
		simulation_time=origin*float(timing.get("rate",1.))+float(timing.get("offset",0.))
		if float(timing.get("period",0.))>0.:simulation_time=fposmod(simulation_time,float(timing.period))
	_connection_cache.clear()
	inputs[0]=clock
	inputs[4]=simulation_time
	numeric_errors.clear()
	_refresh_measurements()

func command(action: Variant) -> bool:
	if not action is Dictionary or action.size()>5:return false
	var op: String=str(action.get("op",""))
	if op=="create":
		var checkpoint:=snapshot()
		var previous:=history.duplicate()
		if not load_scene(action.get("scene")):return false
		history.assign(previous)
		if not checkpoint.scene.is_empty():_remember(checkpoint)
		return true
	if op=="restore":
		if history.is_empty():return false
		if not restore_checkpoint(history.back()):return false
		history.pop_back()
		return true
	if scene.is_empty():return false
	match op:
		"play","pause","restart":
			playing=op!="pause"
			if op=="restart":
				_reset_motion()
				seek(0.)
				seek_revision+=1
		"seek","step","speed":
			var amount: Variant=action.get("value")
			if not Document._number(amount,-180.,180.):return false
			if op=="speed":speed=clampf(float(amount),.25,4.)
			else:
				seek(float(amount) if op=="seek" else clock+float(amount))
				seek_revision+=1
		"seek_cue":
			var id: Variant=action.get("id")
			var found:=false
			for cue in scene.get("cues",[]):
				if cue.id!=id:continue
				seek(float(cue.at))
				found=true
				break
			if not found:return false
			seek_revision+=1
		"highlight":
			if not action.get("id","") is String:return false
			var target: String=action.get("id","")
			if not target.is_empty() and not objects.has(target):return false
			highlight=target
		"parameter","add","remove","update","duplicate":
			return _edit(action,op)
		"layout":
			var value: Variant=action.get("value")
			if value not in Document.LAYOUTS:return false
			if value==scene.get("layout","right"):return true
			_remember(snapshot())
			scene=scene.duplicate(false)
			scene.layout=value
			compiled.scene=scene
			scene_revision+=1
		"clear":
			_remember(snapshot())
			playing=false
			scene={}
			compiled={}
			ordered.clear()
			objects.clear()
			live_parameters.clear()
			live_series.clear()
			motion_history.clear()
			measurements.clear()
			highlight=""
			scene_revision+=1
		_:
			return false
	revision+=1
	return true

func _edit(action: Dictionary,op: String) -> bool:
	if op=="parameter":return _parameter(action)
	var next:=scene.duplicate(true)
	var id:=str(action.get("id",""))
	if op=="add":
		next.objects.append(action.get("object"))
	else:
		var index: int=next.objects.find_custom(func(item):return item.id==id)
		if index<0:return false
		if op=="update" and clock>0. and scene.get("measurements",[]).any(func(measure):return measure.get("type")=="crossings" and measure.get("source")==id):
			var patch: Variant=action.get("set")
			if patch is Dictionary:
				for key in ["count","points","closed","carrier","motion","route"]:
					if patch.has(key) and patch[key]!=next.objects[index].get(key):return false
		if op=="update" and clock>0.:
			for measure in scene.get("measurements",[]):
				if measure.get("type")=="crossings" and objects[measure.source].get("route","")==id:
					var patch: Variant=action.get("set")
					if patch is Dictionary and ["type","points","curve","curve_mode","closed","tracks"].any(func(key):return patch.has(key)):return false
		match op:
			"remove":next.objects.remove_at(index)
			"duplicate":
				var copy: Dictionary=next.objects[index].duplicate(true)
				copy.id=action.get("new_id")
				next.objects.append(copy)
			"update":
				var patch: Variant=action.get("set")
				if not patch is Dictionary or patch.has("id"):return false
				next.objects[index].merge(patch,true)
	var compiled_next:=Document.compile(next)
	if not compiled_next.ok:return false
	_remember(snapshot())
	var at:=clock
	var presentation_at:=presentation_clock
	var previous_motion:=motion_history.duplicate(true)
	var previous_live:=live_parameters.duplicate()
	_install(compiled_next)
	clock=at
	inputs[0]=at
	if op!="parameter":set_live_parameters(previous_live,false)
	# Existing carriers retain their phase. A rate change starts one new
	# continuous segment; it does not rewrite charge that already passed.
	for source in previous_motion:
		if motion_history.has(source):motion_history[source]=previous_motion[source]
	_capture_motion_changes()
	seek(at,presentation_at)
	if not objects.has(highlight):highlight=""
	revision+=1
	scene_revision+=1
	return true

func _remember(checkpoint: Dictionary) -> void:
	if history.size()>=6:history.pop_front()
	history.append(checkpoint)

func snapshot(copy_scene: bool=true) -> Dictionary:
	return {"scene":scene.duplicate(true) if copy_scene else scene,"time":clock,"presentation_clock":presentation_clock,"simulation_time":simulation_time,"playing":playing,"speed":speed,"highlight":highlight,"revision":revision,"scene_revision":scene_revision,"seek_revision":seek_revision,"live_parameters":live_parameters.duplicate(),"live_series":live_series.duplicate(),"motion_history":motion_history.duplicate(true),"measurements":measurements.duplicate(),"derived_values":derived_values.duplicate(),"numeric_errors":numeric_errors.values().duplicate(true)}

func restore_checkpoint(value: Dictionary) -> bool:
	if not Document._number(value.get("time"),0.,180.) or not Document._number(value.get("speed"),.25,4.) or not value.get("playing") is bool:return false
	if not Document._number(value.get("presentation_clock",value.time),0.,86400.):return false
	var checked:=Document.compile(value.get("scene"))
	if not checked.ok:return false
	if value.has("motion_history") and not _valid_motion_history(value.motion_history,checked.scene):return false
	_install(checked)
	seek(float(value.time),float(value.get("presentation_clock",value.time)))
	playing=value.playing
	speed=float(value.speed)
	highlight=str(value.get("highlight",""))
	if not objects.has(highlight):highlight=""
	set_live_parameters(value.get("live_parameters",{}),false)
	if value.has("motion_history") and not set_motion_history(value.motion_history):return false
	seek(float(value.time),float(value.get("presentation_clock",value.time)))
	set_live_series(value.get("live_series",{}))
	revision+=1
	scene_revision+=1
	seek_revision=maxi(seek_revision,int(value.get("seek_revision",0)))+1
	return true

func camera_transform() -> Transform2D:
	var id: String=compiled.get("camera_id","")
	if id.is_empty():return Transform2D.IDENTITY
	var camera: Dictionary=objects[id]
	var center:=Vector2(Document.SIZE.x*.5,278.)
	var target: Vector2=object_pose(camera).transform.origin if camera.has("follow") or camera.has("anchor") else Vector2(property(camera,"x",center.x),property(camera,"y",center.y))
	var zoom:=clampf(property(camera,"scale",1.),.25,4.)
	return Transform2D(Vector2(zoom,0.),Vector2(0.,zoom),center-target*zoom)

func visible_at_time(item: Dictionary) -> bool:
	return clock>=float(item.get("start",0.)) and (not item.has("end") or clock<float(item.end))

func cue_label() -> String:
	var result:=""
	for cue in scene.get("cues",[]):
		var elapsed:=clock-float(cue.at)
		if elapsed<0.:break
		if elapsed<=3.:result=cue.label
	return result

func property(item: Dictionary,key: String,default_value := NAN) -> float:
	var start:=float(item.get(key,Document.PROPERTIES[key] if is_nan(default_value) else default_value))
	var program: Expression=compiled.programs.get(item.id+":"+key)
	if program!=null:
		var result:=Formula.value(program,inputs,NAN)
		return result if is_finite(result) else _numeric_value(program,str(item.id)+"."+key,start)
	var frames: Array=item.get("tracks",{}).get(key,[])
	if frames.is_empty():return start
	if clock<=float(frames[0][0]):return float(frames[0][1])
	if clock>=float(frames[-1][0]):return float(frames[-1][1])
	# Narration-owned cues can create more keys than a hand-authored scene.
	# Binary search keeps seeking and ordinary playback logarithmic in track
	# length and gives identical results for forward and backward scrubbing.
	var low:=1;var high:=frames.size()-1
	while low<high:
		var middle: int=(low+high)/2
		if float(frames[middle][0])<clock:low=middle+1
		else:high=middle
	var before: Array=frames[low-1]
	var after: Array=frames[low]
	var weight:=(clock-float(before[0]))/(float(after[0])-float(before[0]))
	if item.get("track_easing",{}).get(key,item.get("easing","smooth"))=="smooth":weight=smoothstep(0.,1.,weight)
	return lerpf(float(before[1]),float(after[1]),weight)

func morph_points(id: String,easing: String) -> PackedVector2Array:
	var track: Dictionary=compiled.morph_tracks[id]
	var frames: Array=track.frames
	if clock<=float(frames[0][0]):return frames[0][1]
	for i in range(1,frames.size()):
		if clock>float(frames[i][0]):continue
		var a: Array=frames[i-1]
		var b: Array=frames[i]
		if clock==float(b[0]):return b[1]
		var weight:=inverse_lerp(float(a[0]),float(b[0]),clock)
		if easing=="smooth":weight=smoothstep(0.,1.,weight)
		var pair: Array=track.segments[i-1]
		var start: PackedVector2Array=pair[0]
		var finish: PackedVector2Array=pair[1]
		var points:=PackedVector2Array()
		points.resize(start.size())
		for vertex in points.size():
			points[vertex]=start[vertex].lerp(finish[vertex],weight)
		return points
	return frames.back()[1]

func sample(id: String,axis_value: float,channel := "plot") -> float:
	var program: Expression=compiled.programs.get(id+":"+channel)
	if program==null:return NAN
	var item: Dictionary=objects[id]
	if item.has("model"):
		var result:=Document.ModelSampling.evaluate(program,inputs,compiled.names,compiled.derived_order,compiled.derived_programs,str(item.model.get("argument","sim_t")),axis_value)
		if not is_finite(result):numeric_errors[id+".model"]={"code":"non_finite_graph_model","field":id+".model","severity":"error","message":"Shared model cannot be evaluated at this graph-domain coordinate.","argument":axis_value,"scene_time":clock,"presentation_time":presentation_clock,"simulation_time":simulation_time}
		return result
	inputs[1]=axis_value
	var result:=Formula.value(program,inputs,NAN)
	if not is_finite(result):result=_numeric_value(program,id+"."+channel,NAN)
	inputs[1]=0.
	return result

func graph_cursor(item: Dictionary) -> Vector2:
	if not item.has("marker"):return Vector2(NAN,NAN)
	var lo:=property(item,"u_min") if item.has("x_function") else property(item,"x_min")
	var hi:=property(item,"u_max") if item.has("x_function") else property(item,"x_max")
	var cursor:=graph_cursor_argument(item)
	if cursor<lo or cursor>lerpf(lo,hi,clampf(property(item,"progress"),0.,1.))+0.00001:return Vector2(NAN,NAN)
	return sample_point(str(item.id),cursor)

## Raw progress and mathematical domain coordinates are separate concepts.
## Omitted cursor_mode keeps the historical domain-coordinate behavior.
func graph_cursor_argument(item: Dictionary) -> float:
	var cursor:=property(item,"cursor")
	if item.get("cursor_mode","domain")=="normalized":
		var lo:=property(item,"u_min") if item.has("x_function") else property(item,"x_min")
		var hi:=property(item,"u_max") if item.has("x_function") else property(item,"x_max")
		return lerpf(lo,hi,cursor)
	return cursor

func sample_point(id: String,argument: float) -> Vector2:
	var y:=sample(id,argument)
	if not compiled.programs.has(id+":plot_x"):return Vector2(argument,y)
	return Vector2(sample(id,argument,"plot_x"),y)

func path_reveal_progress(item: Dictionary) -> float:
	return MotionMath.distance_progress(path_geometry(str(item.id)),property(item,"progress"),str(item.get("progress_mode","distance")))

func is_reset_instant(at: float,radius: float=.002) -> bool:
	for transition: Dictionary in scene.get("transitions",[]):
		if transition.kind in ["reset_replay","return"] and absf(at-float(transition.at))<=radius:return true
	return false

## Quantity sampling uses final transformed geometry, not a second copy of the
## author's formula. Derivatives are finite differences per scene second and
## are deliberately undefined across an explicit reset/replay transition.
func sample_quantity(endpoint: Dictionary) -> float:
	var item: Dictionary=objects[endpoint.object]
	var channel:=str(endpoint.channel)
	if endpoint.has("node"):
		var spatial: Dictionary=compiled.spatial_scenes[item.id]
		var node: Dictionary=spatial.indexed[endpoint.node]
		var base:=float(node.get(channel,0.))
		if channel in ["x","y","z"]:base=float(node.get("position",[0.,0.,0.])[["x","y","z"].find(channel)])
		elif channel in ["rx","ry","rz"]:base=float(node.get("rotation",[0.,0.,0.])[["rx","ry","rz"].find(channel)])
		elif channel in ["sx","sy","sz"]:base=float(node.get("scale",[1.,1.,1.])[["sx","sy","sz"].find(channel)])
		elif channel in ["alpha","progress"]:base=float(node.get(channel,1.))
		return _numeric_value(spatial.programs[node.id][channel],str(item.id)+"."+str(node.id)+"."+channel,base) if spatial.programs[node.id].has(channel) else Document.Spatial.sample(node,spatial.programs[node.id],channel,inputs,clock,base)
	if channel=="cursor_argument":return graph_cursor_argument(item)
	if channel in ["cursor_x","cursor_y"]:
		var cursor:=graph_cursor(item)
		return cursor.x if channel=="cursor_x" else cursor.y
	if channel in ["world_x","world_y","world_rotation"]:
		var transform: Transform2D=object_pose(item).transform
		if channel=="world_rotation":return rad_to_deg(transform.get_rotation())
		var point:=transform.origin
		if endpoint.has("socket"):
			point=transform*socket_local(item,str(endpoint.socket))
		return point.x if channel=="world_x" else point.y
	if channel in ["path_x","path_y","path_progress"]:
		var progress:=path_reveal_progress(item)
		if channel=="path_progress":return progress
		var point: Vector2=object_pose(item).transform*MotionMath.path_sample(path_geometry(str(item.id)),progress).position
		return point.x if channel=="path_x" else point.y
	if channel in ["vector_x","vector_y","vector_magnitude"]:
		var vector: Vector2=(object_pose(item).transform as Transform2D).basis_xform(Vector2(property(item,"width"),property(item,"height"))*clampf(property(item,"progress"),0.,1.))
		return vector.x if channel=="vector_x" else vector.y if channel=="vector_y" else vector.length()
	if channel in ["velocity_x","velocity_y","acceleration_x","acceleration_y"]:
		var step:=.001
		if is_reset_instant(clock,step*2.) or clock<step or clock>float(scene.duration)-step:return NAN
		var original:=clock
		var presentation:=presentation_clock
		var center: Vector2=object_pose(item).transform.origin
		seek(original-step,presentation-step)
		var before: Vector2=object_pose(item).transform.origin
		seek(original+step,presentation+step)
		var after: Vector2=object_pose(item).transform.origin
		seek(original,presentation)
		var derivative: Vector2=(after-before)/(2.*step) if channel.begins_with("velocity") else (after-2.*center+before)/(step*step)
		return derivative.x if channel.ends_with("x") else derivative.y
	return property(item,channel)

## Declarative export evidence; never exposes runtime objects or expressions.
func diagnostic_sample() -> Dictionary:
	var records: Array=[]
	for item: Dictionary in ordered:
		var pose:=object_pose(item)
		var transform: Transform2D=pose.transform
		var bounds: Rect2=transform*visual_bounds(item)
		var record: Dictionary={"id":item.id,"type":item.type,"position":[transform.origin.x,transform.origin.y],"rotation_degrees":rad_to_deg(transform.get_rotation()),"alpha":pose.alpha,"visible":visible_at_time(item) and float(pose.alpha)>.001,"bounds":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y],"parent":item.get("parent",""),"draw_layer":draw_layer(item),"anchor":item.get("anchor",{}),"scale":property(item,"scale"),"progress":property(item,"progress")}
		if item.type=="value":record.value=property(item,"value");record.unit=item.get("unit","")
		if item.type in ["line","arrow"]:
			record.vector=[sample_quantity({"object":item.id,"channel":"vector_x"}),sample_quantity({"object":item.id,"channel":"vector_y"})]
		if item.type=="graph" and item.has("marker"):
			var cursor:=graph_cursor(item)
			record.graph_cursor=[cursor.x,cursor.y] if cursor.is_finite() else []
			record.graph_cursor_input=property(item,"cursor")
			record.graph_cursor_mode=item.get("cursor_mode","domain")
			record.graph_cursor_argument=graph_cursor_argument(item)
			if item.has("model"):record.graph_model=item.model
		if item.type=="path":record.path_endpoint=[sample_quantity({"object":item.id,"channel":"path_x"}),sample_quantity({"object":item.id,"channel":"path_y"})]
		if item.has("quantity"):record.quantity=item.quantity
		if item.has("connection"):
			record.connection=item.connection
			record.world_endpoints=[]
			for point in [path_geometry(item.id).points[0],path_geometry(item.id).points[-1]]:
				var world: Vector2=transform*point
				record.world_endpoints.append([world.x,world.y])
		if item.type=="component" and Document.has_socket(item,"terminal_a"):
			record.terminals={}
			for socket in ["terminal_a","terminal_b"]:
				var terminal:=socket_world(item.id,socket)
				record.terminals[socket]=[terminal.x,terminal.y]
		if item.type=="component" and item.get("symbol","") in ["ac_source","battery"]:record.polarity=property(item,"polarity")
		if item.type=="spatial":
			record.nodes=[]
			for node: Dictionary in compiled.spatial_scenes[item.id].order:
				var state: Dictionary={"id":node.id,"parent":node.get("parent","")}
				for channel in ["x","y","z","rx","ry","rz","alpha","progress"]:state[channel]=sample_quantity({"object":item.id,"node":node.id,"channel":channel})
				record.nodes.append(state)
		records.append(record)
	return {"scene_time":clock,"presentation_time":presentation_clock,"simulation_time":simulation_time,"time_basis":"neutral presentation timeline; displayed seconds = neutral seconds / playback speed","parameters":live_parameters.duplicate(),"derived":derived_values.duplicate(),"measurements":measurements.duplicate(),"objects":records,"numeric_errors":numeric_errors.values().duplicate(true),"transitions":scene.get("transitions",[])}

func _reset_motion() -> void:
	motion_history.clear()
	motion_revision+=1
	measurement_cache.clear()
	for item: Dictionary in ordered:
		if item.type!="particles" or item.get("motion","") not in ["flow","oscillate"]:continue
		var state:=_motion_parameters(item)
		state.at=0.
		state.cycles=-float(item.get("start",0.))*float(state.rate)
		motion_history[item.id]=[state]

func _motion_parameters(item: Dictionary) -> Dictionary:
	return {"rate":clampf(property(item,"rate"),-20.,20.),"phase":clampf(property(item,"phase"),-10000.,10000.),"amplitude":clampf(property(item,"amplitude"),0.,4.)}

func _capture_motion_changes() -> void:
	for id in motion_history:
		var history_for_source: Array=motion_history[id]
		var current: Dictionary=_motion_segment(id,clock)
		var next:=_motion_parameters(objects[id])
		if is_equal_approx(float(current.rate),float(next.rate)) and is_equal_approx(float(current.phase),float(next.phase)) and is_equal_approx(float(current.amplitude),float(next.amplitude)):continue
		next.at=clock
		next.cycles=MotionMath.cycles(current,clock)
		while not history_for_source.is_empty() and float(history_for_source[-1].at)>=clock:history_for_source.pop_back()
		# A full history stays unchanged: commands reject new parameter edits
		# before this bound, rather than silently discarding recoverable time.
		if history_for_source.size()<MAX_MOTION_SEGMENTS:
			history_for_source.append(next)
			motion_revision+=1

func _motion_segment(id: String,at: float) -> Dictionary:
	var segments: Array=motion_history.get(id,[])
	if segments.is_empty():return {"at":0.,"cycles":0.,"rate":.2,"phase":0.,"amplitude":.15}
	for i in range(segments.size()-1,-1,-1):
		if float(segments[i].at)<=at:return segments[i]
	return segments[0]

static func _valid_motion_history(value: Variant,document: Dictionary) -> bool:
	if not value is Dictionary or value.size()>(Document.OBJECTS_V2 if document.get("version",1)==2 else Document.OBJECTS):return false
	var allowed: Dictionary={}
	for item: Dictionary in document.objects:
		if item.type=="particles" and item.get("motion","") in ["flow","oscillate"]:allowed[item.id]=true
	if value.size()!=allowed.size():return false
	for id in value:
		if not allowed.has(id):return false
		var segments: Variant=value[id]
		if not segments is Array or segments.is_empty() or segments.size()>MAX_MOTION_SEGMENTS:return false
		var previous:=-1.
		for segment in segments:
			if not segment is Dictionary or not Document._known(segment,["at","cycles","rate","phase","amplitude"]):return false
			if not Document._number(segment.get("at"),0.,float(document.duration)) or float(segment.at)<=previous:return false
			if not Document._number(segment.get("cycles"),-100000.,100000.) or not Document._number(segment.get("rate"),-20.,20.) or not Document._number(segment.get("phase"),-10000.,10000.) or not Document._number(segment.get("amplitude"),0.,4.):return false
			previous=float(segment.at)
		if float(segments[0].at)!=0.:return false
	return true

func set_motion_history(value: Variant) -> bool:
	if not _valid_motion_history(value,scene):return false
	if motion_history==value:return true
	motion_history=value.duplicate(true)
	motion_revision+=1
	# An authoritative replacement can revise earlier segments even when its
	# size and final edit time match. Prefix reuse is only safe for local edits.
	measurement_cache.clear()
	_refresh_measurements()
	return true

func path_geometry(id: String,include_presentation: bool=true) -> Dictionary:
	var item: Dictionary=objects[id]
	var source: String=item.get("route",id)
	if objects[source].has("connection_chain"):
		var cache_key:=source if include_presentation else source+":model"
		if _connection_cache.has(cache_key):return _connection_cache[cache_key]
		var chain: Dictionary=objects[source]
		var inverse: Transform2D=(object_pose(chain,include_presentation).transform as Transform2D).affine_inverse()
		var points:=PackedVector2Array()
		for entry in chain.connection_chain:
			var wire: Dictionary=objects[entry.id]
			var transform: Transform2D=inverse*(object_pose(wire,include_presentation).transform as Transform2D)
			var route_points: PackedVector2Array=path_geometry(entry.id,include_presentation).points.duplicate()
			if entry.get("reverse",false):route_points.reverse()
			for point in route_points:
				var local_point: Vector2=transform*point
				if points.is_empty() or points[-1].distance_squared_to(local_point)>.000001:points.append(local_point)
		_connection_cache[cache_key]=MotionMath.compile_points(points,true)
		return _connection_cache[cache_key]
	if objects[source].has("connection"):
		var cache_key:=source if include_presentation else source+":model"
		if _connection_cache.has(cache_key):return _connection_cache[cache_key]
		var target: Dictionary=objects[source]
		var connection: Dictionary=target.connection
		var own: Transform2D=object_pose(target,include_presentation).transform
		var first:=socket_world(str(connection.from.object),str(connection.from.socket),include_presentation)
		var last:=socket_world(str(connection.to.object),str(connection.to.socket),include_presentation)
		if connection.get("route","straight")=="offset":
			var inverse:=own.affine_inverse()
			var a: Vector2=inverse*first
			var b: Vector2=inverse*last
			var normal: Vector2=(b-a).normalized().orthogonal()*clampf(property(target,"height",0.),-180.,180.)
			var points:=PackedVector2Array()
			for point: Vector2 in [a,a.lerp(b,.27),a.lerp(b,.27)+normal,a.lerp(b,.73)+normal,a.lerp(b,.73),b]:
				if points.is_empty() or points[-1].distance_squared_to(point)>.000001:points.append(point)
			_connection_cache[cache_key]=MotionMath.compile_points(points,false)
			return _connection_cache[cache_key]
		var world:=PackedVector2Array([first])
		var bend:=Vector2(last.x,first.y) if connection.get("route","straight")=="horizontal_first" else Vector2(first.x,last.y)
		if connection.get("route","straight")!="straight" and bend.distance_squared_to(first)>.000001 and bend.distance_squared_to(last)>.000001:world.append(bend)
		world.append(last)
		var local:=PackedVector2Array()
		for point in world:local.append(own.affine_inverse()*point)
		_connection_cache[cache_key]=MotionMath.compile_points(local,false)
		return _connection_cache[cache_key]
	if compiled.get("trajectory_programs",{}).has(source):
		if not _trajectory_cache.has(source):
			var generated:=Document.sample_trajectory(objects[source].trajectory,compiled.trajectory_programs[source],inputs)
			if not generated.ok:
				numeric_errors[source+".trajectory"]={"code":generated.code,"field":source+".trajectory","message":generated.message,"severity":"error","scene_time":clock,"presentation_time":presentation_clock}
				return compiled.paths[id]
			_trajectory_cache[source]=MotionMath.compile_path(generated.points,bool(compiled.paths[source].closed))
		return _trajectory_cache[source]
	if not compiled.morph_tracks.has(source):return compiled.paths[id]
	if _morph_clock!=clock:
		_morph_clock=clock
		_morph_cache.clear()
	if not _morph_cache.has(source):
		var target: Dictionary=objects[source]
		_morph_cache[source]=MotionMath.compile_points(morph_points(source,str(target.get("track_easing",{}).get("points",target.get("easing","smooth")))),bool(compiled.paths[source].closed))
	return _morph_cache[source]

func particle_samples(item: Dictionary) -> Array[Dictionary]:
	var samples: Array[Dictionary]=[]
	var count:=int(item.get("count",12))
	var motion:=str(item.get("motion","legacy"))
	var width:=maxf(1.,property(item,"width"))
	var height:=maxf(1.,property(item,"height"))
	var has_path: bool=compiled.paths.has(item.id)
	var geometry: Dictionary=path_geometry(str(item.id)) if has_path else {}
	var state: Dictionary=_motion_segment(item.id,clock)
	var phase:=MotionMath.coordinate(state,clock,motion)
	if motion=="flow" and (item.get("bindings",{}).has("progress") or item.get("tracks",{}).has("progress")):
		# Explicit cumulative path distance is used for variable-speed,
		# unmeasured mechanisms. It remains deterministic under arbitrary seek.
		phase=property(item,"phase")+property(item,"progress")
	for i in count:
		var point:=Vector2.ZERO
		var visible:=true
		var generation:=0
		if has_path:
			var at:=float(i)/float(count)+phase
			var wrapped:=motion=="flow" or bool(geometry.closed)
			visible=wrapped or (at>=0. and at<=1.)
			generation=floori(at) if motion=="flow" else 0
			point=MotionMath.path_sample(geometry,at,wrapped).position
			if item.has("route"):
				var route_progress:=clampf(property(objects[item.route],"progress"),0.,1.)
				visible=visible and (fposmod(at,1.) if wrapped else at)<=route_progress
		elif motion=="thermal":
			# Fixed, bounded phases create deterministic random-looking motion;
			# ions can remain stationary separate circle/grid objects.
			var speed_factor:=maxf(.01,absf(property(item,"rate")))
			point=Vector2(.5+.47*sin(float(i)*2.399963+clock*speed_factor*(2.+float(i%5)*.17)),.5+.47*cos(float(i)*3.883222+clock*speed_factor*(2.3+float(i%7)*.13)))*Vector2(width,height)
		else:point=Vector2(fposmod(float(i)/count+clock*.4,1.)*width,fposmod(i*.618,1.)*height)
		samples.append({"position":point,"visible":visible,"generation":generation,"index":i})
	return samples

func _refresh_measurements() -> void:
	measurements.clear()
	if compiled.is_empty():return
	_refresh_derived()
	for measure: Dictionary in scene.get("measurements",[]):
		var from:=float(measure.get("start",0.))
		var to:=minf(clock,float(measure.get("end",scene.duration)))
		var result:=0.
		match str(measure.type):
			"elapsed":
				for window in measure.get("windows",[[from,float(measure.get("end",scene.duration))]]):
					result+=maxf(0.,minf(to,float(window[1]))-maxf(from,float(window[0])))
			"crossings":
				var source: Dictionary=objects[measure.source]
				from=maxf(from,float(source.get("start",0.)))
				to=minf(to,float(source.get("end",scene.duration)))
				var counts:=Vector2i.ZERO
				if measure.has("windows"):
					# Separate fixed windows preserve exact crossing boundaries under
					# arbitrary seek and live-rate changes. Never count offscreen time.
					for window in measure.windows:
						var begin:=maxf(from,float(window[0]))
						var finish:=minf(to,float(window[1]))
						if finish>begin:counts+=MotionMath.count_crossings(motion_history.get(source.id,[]),begin,finish,int(source.get("count",12)),float(measure.at),str(source.motion),bool(compiled.paths[source.id].closed))
				else:counts=_measured_crossings(measure,source,from,to)
				match str(measure.get("direction","net")):
					"net":result=float(counts.x-counts.y)
					"forward":result=float(counts.x)
					"backward":result=float(counts.y)
					"total":result=float(counts.x+counts.y)
				result*=float(measure.get("weight",1.))
			"derived":result=_numeric_value(compiled.measure_programs[measure.id],"measurements."+str(measure.id),NAN)
			"distance","angle":
				var a:=object_pose(objects[measure.source],false).transform.origin as Vector2
				var b:=object_pose(objects[measure.target],false).transform.origin as Vector2
				result=a.distance_to(b) if measure.type=="distance" else rad_to_deg((b-a).angle())
		measurements[measure.id]=result
		var slot: int=compiled.names.find(measure.id)
		if slot>=0:inputs[slot]=result

func _numeric_value(program: Expression,field: String,fallback: float) -> float:
	# Every animated property passes here. Keep successful evaluation free of
	# temporary dictionaries; build structured diagnostics only on failure.
	var output: Variant=program.execute(inputs,null,false,true)
	if not program.has_execute_failed():
		if output is bool:return 1. if output else 0.
		if (output is int or output is float) and is_finite(float(output)) and absf(float(output))<=Formula.LIMIT:return float(output)
	var evaluated:=Formula.evaluate(program,inputs)
	numeric_errors[field]={"code":evaluated.code,"field":field,"severity":"error","message":evaluated.message,"scene_time":clock,"presentation_time":presentation_clock,"simulation_time":simulation_time,"fallback_used":is_finite(fallback)}
	return fallback

func _refresh_derived() -> void:
	if compiled.derived_order.is_empty():return
	derived_values.clear()
	for id in compiled.derived_order:
		var definition: Dictionary=scene.derived[id]
		var value:=_numeric_value(compiled.derived_programs[id],"derived."+str(id),NAN)
		if is_finite(value) and (value<float(definition.get("min",-Formula.LIMIT)) or value>float(definition.get("max",Formula.LIMIT))):
			numeric_errors["derived."+str(id)]={"code":"physical_range","field":"derived."+str(id),"severity":"error","message":"Derived quantity falls outside its declared physical range.","actual":value,"minimum":definition.get("min",-Formula.LIMIT),"maximum":definition.get("max",Formula.LIMIT),"scene_time":clock,"presentation_time":presentation_clock,"simulation_time":simulation_time}
			value=NAN
		derived_values[id]=value
		inputs[compiled.names.find(id)]=value

## Measurements use the original model coordinates. Semantic layout wrappers
## only change presentation, while ordinary physical transforms still apply.
func object_pose(item: Dictionary,include_presentation: bool=true) -> Dictionary:
	if item.has("route"):
		var target: Dictionary=objects[item.route]
		var pose:=object_pose(target,include_presentation)
		return {"transform":pose.transform,"alpha":float(pose.alpha)*clampf(property(item,"alpha"),0.,1.) if visible_at_time(target) else 0.}
	var position:=Vector2(property(item,"x"),property(item,"y"))
	var rotation:=deg_to_rad(property(item,"rotation"))
	var inherit_rotation:=false
	if item.has("follow"):
		var follow: Dictionary=item.follow
		var path_object: Dictionary=objects[follow.path]
		var at:=_numeric_value(compiled.followers[item.id],str(item.id)+".follow.progress",0.)
		var point:=MotionMath.path_sample(path_geometry(str(follow.path),include_presentation),at,bool(path_object.get("closed",false)),str(follow.get("mode","distance")))
		var path_pose:=object_pose(path_object,include_presentation)
		position+=path_pose.transform*point.position
		if follow.get("rotate",false):
			rotation+=float(point.angle)+path_pose.transform.get_rotation()
			inherit_rotation=true
	elif item.has("anchor"):
		var anchor: Dictionary=item.anchor
		var target: Dictionary=objects[anchor.to]
		var target_pose:=object_pose(target,include_presentation)
		var bounds:=object_bounds(target,include_presentation)
		var location:=bounds.get_center()
		match str(anchor.get("side","center")):
			"top":location.y=bounds.position.y
			"bottom":location.y=bounds.end.y
			"left":location.x=bounds.position.x
			"right":location.x=bounds.end.x
		var offset: Array=anchor.get("offset",[0.,0.])
		if anchor.has("socket"):
			location=socket_local(target,str(anchor.socket))+Vector2(offset[0],offset[1])
			position+=target_pose.transform*location
		else:position+=target_pose.transform*location+Vector2(offset[0],offset[1])
		if anchor.get("rotate",false):
			rotation+=target_pose.transform.get_rotation()
			inherit_rotation=true
	var scale_value:=clampf(property(item,"scale"),.02,8.)
	var alpha:=clampf(property(item,"alpha"),0.,1.)
	var transform:=Transform2D(rotation,Vector2.ONE*scale_value,0.,position)
	var omit_layout: bool=not include_presentation and item.get("presentation_group",false)
	if omit_layout:transform=Transform2D.IDENTITY
	var parent: String=item.get("parent","")
	if not parent.is_empty():
		var group: Dictionary=objects[parent]
		var pose:=object_pose(group,include_presentation)
		if not visible_at_time(group):
			if include_presentation:return {"transform":transform,"alpha":0.}
			alpha=0.
		# Relative references use world coordinates. Convert to parent local
		# coordinates first so a shared ancestor isn't applied twice.
		if item.has("anchor") or item.has("follow"):
			transform.origin=pose.transform.affine_inverse()*transform.origin
			if inherit_rotation:
				transform=Transform2D(rotation-pose.transform.get_rotation(),Vector2.ONE*scale_value,0.,transform.origin)
		transform=pose.transform*transform
		alpha*=float(pose.alpha)
	if item.get("label_orientation","inherited")=="screen":transform=Transform2D(0.,transform.get_scale(),0.,transform.origin)
	# x,y identify the pivot position. Adjust the final basis so children and
	# named points see the same geometry-space transform as the renderer.
	var pivot:=Vector2.ZERO
	if not omit_layout and item.has("pivot"):pivot=Vector2(item.pivot[0],item.pivot[1])
	elif not omit_layout and item.get("origin","legacy")=="center":
		# Keep the authored midpoint independent of arrowhead width and reveal progress.
		pivot=Vector2(property(item,"width"),property(item,"height"))*.5 if item.type in ["line","arrow"] else object_bounds(item,include_presentation).get_center()
	transform.origin-=transform.basis_xform(pivot)
	return {"transform":transform,"alpha":alpha}

## Built-in electrical sockets follow the renderer's local terminal positions,
## including animated dimensions. Applying the world transform once handles
## orientation, center pivots and complete assembly transforms.
func presentation_scale(item: Dictionary) -> float:
	var scale:=1.
	var parent:=str(item.get("parent",""))
	while not parent.is_empty():
		var group: Dictionary=objects[parent]
		if group.get("presentation_group",false):scale*=clampf(property(group,"scale"),.02,8.)
		parent=str(group.get("parent",""))
	return scale

func socket_local(item: Dictionary,socket: String) -> Vector2:
	if socket in ["terminal_a","terminal_b"] and item.type=="component" and item.get("symbol") in Document.TERMINAL_COMPONENTS:
		return Vector2(0. if socket=="terminal_a" else property(item,"width"),property(item,"height")*.5)
	var point: Array=item.get("sockets",{}).get(socket,[0.,0.])
	return Vector2(point[0],point[1])

func socket_world(id: String,socket: String,include_presentation: bool=true) -> Vector2:
	var item: Dictionary=objects[id]
	return object_pose(item,include_presentation).transform*socket_local(item,socket)

func object_bounds(item: Dictionary,include_presentation: bool=true) -> Rect2:
	var dims:=Vector2(property(item,"width"),property(item,"height"))
	match str(item.type):
		"circle","point","arc":
			var radius:=maxf(.5,property(item,"radius"))
			return Rect2(-Vector2.ONE*radius,Vector2.ONE*radius*2.)
		"ellipse":return Rect2(-dims*.5,dims)
		"text","equation","value":
			var font: Font=ThemeDB.fallback_font
			var font_size:=clampi(roundi(property(item,"font")),13,90)
			var caption:=str(item.get("text",""))
			for id in compiled.names:
				caption=caption.replace("{"+id+"}",formatted_value(float(inputs[compiled.names.find(id)]),2))
			if item.type=="value":
				var number:=formatted_value(property(item,"value"),int(item.get("precision",2)),float(item.get("zero_tolerance",0.)))
				if not str(item.get("unit","")).is_empty():number+=" "+str(item.unit)
				var value_width:=font.get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x
				if caption.is_empty():return Rect2(0.,-font.get_ascent(font_size),value_width,font.get_height(font_size)).grow(float(item.get("label_padding",0.)))
				var label_size:=maxi(18,roundi(font_size*.67))
				var label_width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1.,label_size).x
				var top:=-float(font_size)-12.-font.get_ascent(label_size)
				return Rect2(0.,top,maxf(label_width,value_width),font.get_descent(font_size)-top).grow(float(item.get("label_padding",0.)))
			var width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x
			return Rect2(0.,-font.get_ascent(font_size),width,font.get_height(font_size)).grow(float(item.get("label_padding",0.)))
		"arrow":
			var stroke:=clampf(property(item,"stroke"),.5,80. if scene.get("version",1)==2 else 20.)
			var geometry:=MotionMath.arrow_geometry(Vector2.ZERO,dims*clampf(property(item,"progress"),0.,1.),stroke)
			return geometry.get("bounds",Rect2())
		"line":
			var stroke:=clampf(property(item,"stroke"),.5,80. if scene.get("version",1)==2 else 20.)
			return Rect2(Vector2.ZERO,Vector2.ZERO).expand(dims*clampf(property(item,"progress"),0.,1.)).grow(stroke*.5)
		"path","polygon","particles":
			if compiled.paths.has(item.id):
				var points: PackedVector2Array=path_geometry(str(item.id),include_presentation).points
				var box:=Rect2(points[0],Vector2.ZERO)
				for point in points:box=box.expand(point)
				return box
	return Rect2(Vector2.ZERO,dims)

## Visible ink extents are separate from physical geometry. Adding an outline
## or terminal glyph must not move a mechanical pivot or a socket attachment.
func visual_bounds(item: Dictionary) -> Rect2:
	var bounds:=object_bounds(item)
	var kind:=str(item.type)
	var outline:=float(item.get("outline_width",2. if kind=="arrow" else 0.))
	if kind in ["text","equation","value"]:return bounds.grow(outline)
	if kind not in ["group","camera","spatial","graph","table"]:
		var stroke:=clampf(property(item,"stroke"),.5,80. if scene.get("version",1)==2 else 20.)
		bounds=bounds.grow(outline+(0. if kind in ["line","arrow"] else stroke*.5))
		if item.get("arrowhead",false) and kind=="path":
			var point:=MotionMath.path_sample(path_geometry(str(item.id)),path_reveal_progress(item))
			var endpoint: Vector2=point.position
			var head:=MotionMath.arrow_geometry(endpoint-Vector2.from_angle(float(point.angle))*maxf(8.,stroke*4.),endpoint,stroke)
			bounds=bounds.merge((head.get("bounds",Rect2()) as Rect2).grow(outline))
	if kind=="component" and item.get("symbol","") in ["ac_source","battery"] and (item.has("polarity") or item.get("bindings",{}).has("polarity") or item.get("tracks",{}).has("polarity")):
		var font: Font=ThemeDB.fallback_font
		var glyph_size:=clampi(roundi(property(item,"font",24.)),18,48)
		var glyph_width:=maxf(font.get_string_size("+",HORIZONTAL_ALIGNMENT_LEFT,-1.,glyph_size).x,font.get_string_size("−",HORIZONTAL_ALIGNMENT_LEFT,-1.,glyph_size).x)
		# Polarity glyphs remain upright while terminals rotate. A local square
		# enclosing their circumcircle conservatively covers every world angle.
		var side:=Vector2(glyph_width,font.get_height(glyph_size)).length()+6.
		for x in [-16.,property(item,"width")+16.]:bounds=bounds.merge(Rect2(Vector2(x,property(item,"height")*.5)-Vector2.ONE*side*.5,Vector2.ONE*side))
	return bounds

func formatted_value(value: float,precision: int=2,zero_tolerance: float=0.) -> String:
	# This changes only the printed digits; model, markers and measurements
	# retain the original value. No global cutoff erases microscopic units.
	if is_finite(value) and absf(value)<=zero_tolerance:value=0.
	var digits:=clampi(precision,0,6)
	if not is_finite(value):return "—"
	# GDScript formatting supports fixed-point %f, but not printf's %e.
	# Compose the exponent explicitly and normalize rounding carry (9.999→10).
	if value!=0. and (absf(value)<pow(10.,-digits) or absf(value)>=1e6):
		var exponent:=floori(log(absf(value))/log(10.))
		# Scale subnormal inputs in two steps so the divisor cannot underflow.
		var significand:=value*1e300/pow(10.,exponent+300) if exponent < -300 else value/pow(10.,exponent)
		var number:="%.*f"%[digits,significand]
		if absf(float(number))>=10.:
			exponent+=1
			number="%.*f"%[digits,significand/10.]
		return number+"e"+("%s%02d"%["+" if exponent>=0 else "-",absi(exponent)])
	return "%.*f"%[digits,0. if value==0. else value]

func _parameter(action: Dictionary) -> bool:
	var id:=str(action.get("id",""))
	var parameters: Dictionary=scene.get("parameters",{})
	if not parameters.has(id):return false
	var bounds: Array=parameters[id]
	var value: Variant=action.get("value")
	if not Document._number(value,float(bounds[1]),float(bounds[2])):return false
	if float(value)==float(bounds[0]) and not live_parameters.has(id):return true
	for entries: Array in motion_history.values():
		if entries.size()>=MAX_MOTION_SEGMENTS and float(entries[-1].at)<clock:return false
	_remember(snapshot())
	# Expressions and geometry do not depend on an initial parameter value.
	# Keep them compiled and replace only this small immutable parameter map.
	scene=scene.duplicate(false)
	scene.parameters=parameters.duplicate(true)
	scene.parameters[id][0]=float(value)
	_trajectory_cache.clear()
	_connection_cache.clear()
	compiled.scene=scene
	live_parameters.erase(id)
	inputs[compiled.names.find(id)]=float(value)
	_capture_motion_changes()
	_refresh_measurements()
	revision+=1
	scene_revision+=1
	return true

func _measured_crossings(measure: Dictionary,source: Dictionary,from: float,to: float) -> Vector2i:
	if to<=from:return Vector2i.ZERO
	var segments: Array=motion_history.get(source.id,[])
	if segments.is_empty():return Vector2i.ZERO
	var cached: Dictionary=measurement_cache.get(measure.id,{})
	var count:=int(source.get("count",12))
	var at:=float(measure.at)
	var motion:=str(source.motion)
	var closed:=bool(compiled.paths[source.id].closed)
	if int(cached.get("revision",-1))!=motion_revision:
		var prefixes: Array[Vector2i]=[Vector2i.ZERO]
		var previous_size:=int(cached.get("size",0))
		if previous_size==segments.size() and float(cached.get("last",{}).get("at",-1.))==float(segments[-1].at):
			# Replacing the active rate at the same instant keeps all completed
			# segments, and therefore their measured prefix, unchanged.
			prefixes.assign(cached.prefixes)
		elif previous_size>0 and previous_size+1==segments.size() and cached.get("last",{})==segments[-2]:
			prefixes.assign(cached.prefixes)
		for index in range(prefixes.size()-1,segments.size()-1):
			var start:=maxf(from,float(segments[index].at))
			var finish:=minf(float(measure.get("end",scene.duration)),minf(float(source.get("end",scene.duration)),float(segments[index+1].at)))
			prefixes.append(prefixes[-1]+MotionMath.count_crossings([segments[index]],start,finish,count,at,motion,closed))
		cached={"revision":motion_revision,"prefixes":prefixes,"size":segments.size(),"last":segments[-1].duplicate()}
		measurement_cache[measure.id]=cached
	var active:=segments.size()-1
	while active>0 and float(segments[active].at)>=to:active-=1
	var beginning:=maxf(from,float(segments[active].at))
	return cached.prefixes[active]+MotionMath.count_crossings([segments[active]],beginning,to,count,at,motion,closed)
