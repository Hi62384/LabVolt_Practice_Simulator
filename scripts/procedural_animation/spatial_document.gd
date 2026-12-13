extends RefCounted
## Strict, bounded spatial scene contract. Nothing here evaluates model code.
const Formula=preload("res://scripts/procedural_animation/formula.gd")
const TYPES:=["group","box","sphere","cylinder","cone","torus","shell","tube","lathe","extrusion","mesh","surface","particles","vector","label"]
const NODE_FIELDS:=["id","type","parent","position","rotation","scale","size","pivot","sockets","attach","color","material","alpha","start","end","tracks","bindings","easing","track_easing","track_repeats","path","path_spec","radius","profile","outline","taper","vertices","triangles","surface","count","progress","text","cut","cut_offset","morph_vertices","morph_path","morph_path_spec","morph_surface","deform","focus_windows","inner_radius","angle_start","angle_span","segments","caps","repeat","grips","follow_path"]
const NODE_CHANNELS:=["x","y","z","rx","ry","rz","sx","sy","sz","alpha","progress","cut_offset","deform"]
const CAMERA_CHANNELS:=["x","y","z","tx","ty","tz","size","fov"]

static func number(value: Variant,low: float,high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=low and float(value)<=high

static func vector(value: Variant,n: int,low: float=-100.,high: float=100.) -> bool:
	return value is Array and value.size()==n and value.all(func(v):return number(v,low,high))

static func v3(value: Array) -> Vector3:
	return Vector3(float(value[0]),float(value[1]),float(value[2]))

static func v2(value: Array) -> Vector2:
	return Vector2(float(value[0]),float(value[1]))

static func identity(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.length()<=24 and value.is_valid_identifier()

static func known(value: Dictionary,fields: Array) -> bool:
	return value.keys().all(func(field):return field in fields)

static func color_valid(value: Variant) -> bool:
	return value is String and value.length() in [6,7,8,9] and Color.html_is_valid(value)

static func failure(message: String) -> Dictionary:
	return {"ok":false,"error":message}

static func channels(raw: Dictionary,allowed: Array,names: PackedStringArray,duration: float) -> Dictionary:
	var bindings: Variant=raw.get("bindings",{})
	var tracks: Variant=raw.get("tracks",{})
	if not bindings is Dictionary or not tracks is Dictionary or bindings.size()+tracks.size()>12:return failure("Invalid 3D animation channels.")
	if raw.get("easing","smooth") not in ["linear","smooth"]:return failure("Invalid easing.")
	var easing: Variant=raw.get("track_easing",{})
	if not easing is Dictionary or easing.keys().any(func(key):return not tracks.has(key) or easing[key] not in ["linear","smooth"]):return failure("Invalid per-channel spatial easing.")
	var programs: Dictionary={}
	for key in bindings:
		if key not in allowed or tracks.has(key):return failure("Unknown or duplicate 3D animation channel: "+str(key))
		var program:=Formula.compile(bindings[key],names)
		if program==null:return failure("Invalid 3D numeric expression: "+str(key))
		programs[key]=program
	for key in tracks:
		var frames: Variant=tracks[key]
		if key not in allowed or not frames is Array or frames.is_empty() or frames.size()>24:return failure("Invalid 3D keyframes.")
		var last:=-1.
		for frame in frames:
			if not frame is Array or frame.size()!=2 or not number(frame[0],0.,duration) or not number(frame[1],-10000.,10000.) or float(frame[0])<=last:return failure("Invalid or unordered 3D keyframes.")
			last=float(frame[0])
	var repeat_error:=_track_repeat_error(raw,tracks,duration)
	if not repeat_error.is_empty():return failure(repeat_error)
	return {"ok":true,"programs":programs,"motion":not tracks.is_empty() or not programs.is_empty()}

## A repeat window [start,template_end,end] reuses one closed keyframe
## period. No extrapolation, accumulated simulation state or duplicated
## frames. The terminal rest key makes later ordinary tracks unambiguous.
static func _track_repeat_error(raw: Dictionary,tracks: Dictionary,duration: float) -> String:
	var repeats: Variant=raw.get("track_repeats",{})
	if not repeats is Dictionary or repeats.size()>6:return "Invalid native track repeats."
	for channel in repeats:
		var windows: Variant=repeats[channel]
		if channel not in ["x","y","z","rx","ry","rz"] or not tracks.has(channel) or not windows is Array or windows.is_empty() or windows.size()>4:return "Repeat windows require an animated spatial transform channel."
		var frames: Array=tracks[channel]
		var previous_end:=-1.
		for window in windows:
			if not vector(window,3,0.,duration):return "Invalid native repeat window."
			var begin: float=window[0]
			var template_end: float=window[1]
			var end: float=window[2]
			var period:=template_end-begin
			if begin<previous_end or period<.05 or end<=template_end:return "Overlapping or nonpositive native repeat period."
			var count: float=(end-begin)/period
			if count<2.-.0001 or count>160.+.0001 or absf(count-roundf(count))>.0001:return "Repeat duration must contain 2–160 complete periods."
			var start_index:=-1
			var template_index:=-1
			var end_index:=-1
			for i in frames.size():
				var stamp: float=frames[i][0]
				if is_equal_approx(stamp,begin):start_index=i
				if is_equal_approx(stamp,template_end):template_index=i
				if is_equal_approx(stamp,end):end_index=i
			if start_index<0 or template_index<=start_index+1 or end_index!=template_index+1:return "A repeat needs a complete template followed by exactly one terminal key."
			if not is_equal_approx(float(frames[start_index][1]),float(frames[template_index][1])) or not is_equal_approx(float(frames[start_index][1]),float(frames[end_index][1])):return "Repeated native motion must return to its initial pose."
			previous_end=end
	return ""

## Frame the physical extrema of every repeated period, not just the first
## template. Only enumerate periods intersecting the requested visual cue.
static func repeat_key_times(node: Dictionary,start: float,finish: float) -> Array:
	var times: Array=[]
	for channel in node.get("track_repeats",{}):
		for window in node.track_repeats[channel]:
			var begin: float=window[0]
			var template_end: float=window[1]
			var end: float=window[2]
			if end<start or begin>finish:continue
			var period:=template_end-begin
			var first:=maxi(0,floori((start-begin)/period))
			var last:=mini(roundi((end-begin)/period)-1,floori((finish-begin)/period))
			for cycle in range(first,last+1):
				for key in node.tracks[channel]:
					var stamp: float=key[0]
					if stamp<begin or stamp>template_end:continue
					var at:=stamp+float(cycle)*period
					if at>=start and at<=finish and at not in times:times.append(at)
	return times

static func path_valid(raw: Variant,maximum_points: int=64) -> bool:
	if not raw is Array or raw.size()<2 or raw.size()>maximum_points:return false
	for i in raw.size():
		if not vector(raw[i],3):return false
		if i>0 and v3(raw[i]).distance_squared_to(v3(raw[i-1]))<.000001:return false
	return true

## A compact helix also represents a circular arc or ring when height is
## zero. Positive/negative turns select winding direction about local +Y.
## Sample density and triangle charges remain bounded; no code is executed.
static func procedural_path(raw: Variant) -> Array:
	if raw is Dictionary and raw.get("kind") in ["line","arc","spline","polyline"]:
		return _constructed_path(raw)
	if not raw is Dictionary or not known(raw,["kind","radius","height","turns","start_angle","segments"]) or raw.get("kind")!="helix":return []
	if not number(raw.get("radius"),.05,25.) or not number(raw.get("height",0.),-50.,50.) or not number(raw.get("turns"),-16.,16.) or not number(raw.get("start_angle",0.),-360.,360.):return []
	var turns:=float(raw.turns)
	if absf(turns)<.125:return []
	var minimum:=maxi(8,ceili(absf(turns)*8.))
	var segments: Variant=raw.get("segments",maxi(8,ceili(absf(turns)*12.)))
	if not number(segments,float(minimum),192.) or float(segments)!=float(int(segments)):return []
	var points: Array=[]
	var radius:=float(raw.radius)
	var height:=float(raw.get("height",0.))
	var start:=deg_to_rad(float(raw.get("start_angle",0.)))
	for index in range(int(segments)+1):
		var fraction:=float(index)/float(segments)
		var angle:=start+TAU*turns*fraction
		points.append([radius*cos(angle),height*(fraction-.5),radius*sin(angle)])
	return points if path_valid(points,193) else []

## Reusable curves for mechanisms, trajectories, terrain, anatomy and
## mathematics. All samples are bounded and remain in a common local frame.
static func _constructed_path(raw: Dictionary) -> Array:
	var kind: String=raw.kind
	if kind=="line":
		if not known(raw,["kind","from","to"]) or not vector(raw.get("from"),3) or not vector(raw.get("to"),3):return []
		var line: Array=[raw.from,raw.to]
		return line if path_valid(line) else []
	if kind=="arc":
		if not known(raw,["kind","center","radius","radius_b","axis","start_angle","angle","segments"]) or not vector(raw.get("center",[0,0,0]),3) or not number(raw.get("radius"),.03,25.) or not number(raw.get("radius_b",raw.get("radius")), .03,25.) or raw.get("axis","y") not in ["x","y","z"] or not number(raw.get("start_angle",0.),-360.,360.) or not number(raw.get("angle",360.),-360.,360.) or absf(float(raw.get("angle",360.)))<1.:return []
		var count: Variant=raw.get("segments",32)
		if not number(count,4.,63.) or float(count)!=float(int(count)):return []
		var center:=v3(raw.get("center",[0,0,0]))
		var axis: String=raw.get("axis","y")
		var a: Vector3=Vector3.UP if axis=="x" else Vector3.RIGHT
		var b: Vector3=Vector3.UP if axis=="z" else Vector3.BACK
		var points: Array=[]
		for i in range(int(count)+1):
			var angle:=deg_to_rad(float(raw.get("start_angle",0.))+float(raw.get("angle",360.))*float(i)/float(count))
			var point:=center+a*cos(angle)*float(raw.radius)+b*sin(angle)*float(raw.get("radius_b",raw.radius))
			points.append([point.x,point.y,point.z])
		return points if path_valid(points) else []
	if not known(raw,["kind","points","closed","segments"]) or not path_valid(raw.get("points"),16) or not raw.get("closed",false) is bool:return []
	var knots: Array=raw.points.duplicate(true)
	var closed: bool=raw.get("closed",false)
	if closed and knots.size()<3:return []
	if closed and v3(knots[0]).is_equal_approx(v3(knots[-1])):knots.pop_back()
	if closed and knots.size()<3:return []
	if kind=="polyline":
		if closed:knots.append(knots[0])
		return knots if path_valid(knots) else []
	var segments: Variant=raw.get("segments",40)
	if not number(segments,4.,63.) or float(segments)!=float(int(segments)):return []
	var spans:=knots.size() if closed else knots.size()-1
	var result: Array=[]
	for i in range(int(segments)+1):
		var u:=float(i)*float(spans)/float(segments)
		var j:=mini(floori(u),spans-1)
		var w:=u-float(j)
		var a:=v3(knots[posmod(j-1,knots.size()) if closed else maxi(0,j-1)])
		var b:=v3(knots[j])
		var c:=v3(knots[(j+1)%knots.size()])
		var d:=v3(knots[(j+2)%knots.size() if closed else mini(knots.size()-1,j+2)])
		var point:=.5*((2.*b)+(-a+c)*w+(2.*a-5.*b+4.*c-d)*w*w+(-a+3.*b-3.*c+d)*w*w*w)
		result.append([point.x,point.y,point.z])
	return result if path_valid(result) else []

static func interpolate_path(base: Array,target: Array,weight: float) -> Array:
	var result: Array=[]
	for i in base.size():
		var point:=v3(base[i]).lerp(v3(target[i]),clampf(weight,0.,1.))
		result.append([point.x,point.y,point.z])
	return result

## Expand a compact radial array once, before resource accounting and normal
## validation. Runtime updates still use the ordinary bounded native nodes.
## Templates cannot create recursive arrays, scripts, or unbounded geometry.
static func expand_repeats(raw: Dictionary) -> Dictionary:
	var nodes: Array=[]
	var provenance: Dictionary={}
	for value in raw.get("nodes",[]):
		if not value is Dictionary:return failure("Every spatial node must be an object.")
		var node: Dictionary=value
		if not node.has("repeat"):
			nodes.append(node.duplicate(true));continue
		var repeat: Variant=node.repeat
		var label:=str(node.get("id","?"))
		if not repeat is Dictionary or not known(repeat,["count","axis","radius","start_angle","angle_span","orient"]):return failure("Spatial node "+label+".repeat requires count, axis, radius and optional angular settings.")
		if node.get("type")=="group" or not identity(node.get("id")) or label.length()>21:return failure("Spatial repeat "+label+" must be a leaf node with an ID of at most 21 characters.")
		if not number(repeat.get("count"),2.,24.) or float(repeat.count)!=float(int(repeat.count)) or repeat.get("axis","y") not in ["x","y","z"] or not number(repeat.get("radius",0.),0.,50.) or not number(repeat.get("start_angle",0.),-3600.,3600.) or not number(repeat.get("angle_span",360.),1.,360.) or not repeat.get("orient",true) is bool:return failure("Spatial repeat "+label+" exceeds its count, radius or angle limits.")
		if not vector(node.get("position",[0,0,0]),3) or not vector(node.get("rotation",[0,0,0]),3,-3600.,3600.):return failure("Spatial repeat "+label+" needs valid position/rotation.")
		var axis:=str(repeat.get("axis","y"))
		var axis_index:=0 if axis=="x" else 1 if axis=="y" else 2
		var direction:=Vector3.RIGHT if axis=="x" else Vector3.UP if axis=="y" else Vector3.BACK
		var radial:=Vector3.UP if axis=="x" else Vector3.RIGHT
		for index in int(repeat.count):
			if nodes.size()>=48:return failure("Spatial repeat "+label+" exceeds the 48-node expanded budget.")
			var instance:=node.duplicate(true);instance.erase("repeat")
			instance.id=label if index==0 else label+"_"+str(index+1)
			var angle:=float(repeat.get("start_angle",0.))+float(repeat.get("angle_span",360.))*float(index)/float(repeat.count)
			var position:=v3(node.get("position",[0,0,0]))+radial.rotated(direction,deg_to_rad(angle))*float(repeat.get("radius",0.))
			instance.position=[position.x,position.y,position.z]
			var rotation: Array=node.get("rotation",[0,0,0]).duplicate()
			if repeat.get("orient",true):rotation[axis_index]=float(rotation[axis_index])+angle
			instance.rotation=rotation
			nodes.append(instance)
			provenance[instance.id]={"template":label,"index":index,"angle_degrees":angle}
	var normalized:=raw.duplicate(true);normalized.nodes=nodes
	return {"ok":true,"spec":normalized,"instances":provenance}

## Shared arc-length sampler used by native particles and rigid route
## followers. Coordinates remain local to the actual rendered tube.
static func path_metrics(raw: Array) -> Dictionary:
	var points:=PackedVector3Array()
	var distances:=PackedFloat32Array([0.])
	for point in raw:
		points.append(v3(point))
		if points.size()>1:distances.append(distances[-1]+points[-2].distance_to(points[-1]))
	return {"points":points,"distances":distances,"length":distances[-1]}

static func path_segment(metrics: Dictionary,fraction: float) -> int:
	var at:=clampf(fraction,0.,1.)*float(metrics.length)
	var distances: PackedFloat32Array=metrics.distances
	for i in range(1,distances.size()):
		if at<=distances[i]:return i
	return distances.size()-1

static func path_point(metrics: Dictionary,fraction: float) -> Vector3:
	var segment:=path_segment(metrics,fraction)
	var at:=clampf(fraction,0.,1.)*float(metrics.length)
	var distances: PackedFloat32Array=metrics.distances
	var points: PackedVector3Array=metrics.points
	var length:=float(distances[segment])-float(distances[segment-1])
	return points[segment-1].lerp(points[segment],clampf((at-float(distances[segment-1]))/length,0.,1.) if length>.000001 else 0.)

static func _follow_error(node: Dictionary) -> String:
	var relation: Variant=node.follow_path
	if node.type!="group" or node.has("parent") or node.has("attach") or node.has("grips") or v3(node.get("pivot",[0,0,0])).length_squared()>.000001:return "Route followers require an independent transform group without a shifted pivot or grip."
	if not relation is Dictionary or not known(relation,["id","orient"]) or not identity(relation.get("id")) or relation.id==node.id or not relation.get("orient",false) is bool:return "Invalid native follow_path relation."
	for key in ["x","y","z"]:
		if node.get("tracks",{}).has(key) or node.get("bindings",{}).has(key):return "Route followers cannot also have independent translation channels."
	if not number(node.get("progress",0.),0.,1.):return "Route follower progress must be in 0..1."
	for key in node.get("tracks",{}).get("progress",[]):
		if not number(key[1],0.,1.):return "Route follower progress keys must be in 0..1."
	return ""

## The route can itself translate, rotate or deform. Its local metric is
## shared with tracers; a follower keeps its authored rotation/scale unless
## orient requests local +Z along the increasing path tangent.
static func follow_transform(node: Dictionary,compiled: Dictionary,inputs: Array,time: float,route_pose: Transform3D,base_basis: Basis) -> Transform3D:
	var route: Dictionary=compiled.indexed[node.follow_path.id]
	var raw: Array=compiled.get("paths",{}).get(route.id,route.get("path",[]))
	if raw.is_empty():raw=procedural_path(route.get("path_spec",{}))
	var metrics: Dictionary=compiled.get("path_metrics",{}).get(route.id,{})
	if route.has("morph_path") or route.has("morph_path_spec"):
		var destination: Array=route.get("morph_path",[])
		if destination.is_empty():destination=procedural_path(route.get("morph_path_spec",{}))
		var weight:=clampf(sample(route,compiled.programs[route.id],"deform",inputs,time,float(route.get("deform",0.))),0.,1.)
		metrics=path_metrics(interpolate_path(raw,destination,weight))
	elif metrics.is_empty():metrics=path_metrics(raw)
	var fraction:=clampf(sample(node,compiled.programs[node.id],"progress",inputs,time,float(node.get("progress",0.))),0.,1.)
	var size:=v3(route.get("size",[1,1,1]))
	var point:=route_pose*(path_point(metrics,fraction)*size)
	if node.follow_path.get("orient",false):
		var segment:=path_segment(metrics,fraction)
		var points: PackedVector3Array=metrics.points
		var tangent:=route_pose.basis*((points[segment]-points[segment-1])*size)
		if tangent.length_squared()>.000001:
			tangent=tangent.normalized()
			base_basis=Basis.looking_at(tangent,Vector3.UP if absf(tangent.y)<.999 else Vector3.FORWARD,true)*base_basis
	return Transform3D(base_basis,point)

## The destination uses the base surface's exact parameter grid. The
## compiled lattice has fixed topology and is shared by framing and meshes.
static func surface_grid(spec: Dictionary,axes: Array) -> PackedVector3Array:
	var resolution: Array=spec.get("resolution",[16,16])
	var nu:=int(resolution[0]);var nv:=int(resolution[1])
	var grid:=PackedVector3Array()
	for i in range(nu+1):
		for j in range(nv+1):
			var inputs: Array=[lerpf(float(spec.u[0]),float(spec.u[1]),float(i)/nu),lerpf(float(spec.v[0]),float(spec.v[1]),float(j)/nv),PI,TAU]
			var point:=Vector3(Formula.value(axes[0],inputs,NAN),Formula.value(axes[1],inputs,NAN),Formula.value(axes[2],inputs,NAN))
			if not point.is_finite() or maxf(absf(point.x),maxf(absf(point.y),absf(point.z)))>100.:return PackedVector3Array()
			grid.append(point)
	return grid

static func surface_faces(resolution: Array) -> Array:
	var faces: Array=[]
	var nv:=int(resolution[1])
	for i in int(resolution[0]):
		for j in nv:
			var k:=i*(nv+1)+j
			faces.append([k,k+nv+1,k+nv+2])
			faces.append([k,k+nv+2,k+1])
	return faces

static func _surface_morph_grid(spec: Dictionary,axes: Array,destination: Variant) -> Dictionary:
	if not destination is Dictionary or destination.size()!=3 or not known(destination,["x","y","z"]):return failure("A surface morph needs destination x/y/z expressions on its existing parameter grid.")
	var target_axes: Array[Expression]=[]
	for axis in ["x","y","z"]:
		var program:=Formula.compile(destination.get(axis),PackedStringArray(["u","v","pi","tau"]))
		if program==null:return failure("Invalid destination surface expression.")
		target_axes.append(program)
	var first:=surface_grid(spec,axes)
	var last:=surface_grid(spec,target_axes)
	if first.is_empty() or last.size()!=first.size():return failure("Surface morph coordinates must be finite and bounded.")
	var faces:=surface_faces(spec.get("resolution",[16,16]))
	for face in faces:
		for weight in [0.,.25,.5,.75,1.]:
			var a:=first[face[0]].lerp(last[face[0]],weight)
			var b:=first[face[1]].lerp(last[face[1]],weight)
			var c:=first[face[2]].lerp(last[face[2]],weight)
			if (b-a).cross(c-a).length_squared()<.00000001:return failure("A surface morph collapses a sampled triangle; keep a nondegenerate common grid.")
	return {"ok":true,"base":first,"target":last,"faces":faces}

static func compile(raw: Variant,names: PackedStringArray,duration: float) -> Dictionary:
	if not raw is Dictionary or not known(raw,["nodes","camera","background","callouts"]):return failure("Invalid spatial region fields.")
	if not color_valid(raw.get("background","0b2030")):return failure("Invalid spatial background.")
	var nodes: Variant=raw.get("nodes")
	if not nodes is Array or nodes.is_empty() or nodes.size()>48:return failure("Spatial region requires 1–48 nodes.")
	var expanded:=expand_repeats(raw)
	if not expanded.ok:return expanded
	raw=expanded.spec
	nodes=raw.nodes
	var camera: Variant=raw.get("camera")
	if not nodes is Array or nodes.is_empty() or nodes.size()>48:return failure("Spatial region requires 1–48 nodes.")
	if not camera is Dictionary or not known(camera,["position","target","projection","size","fov","tracks","bindings","easing","track_easing","frame_ids","frame_padding"]):return failure("Spatial region requires a camera.")
	if camera.has("frame_ids"):
		if not camera.frame_ids is Array or camera.frame_ids.is_empty() or camera.frame_ids.size()>48 or not camera.frame_ids.all(func(id):return identity(id)) or not number(camera.get("frame_padding",1.2),1.,3.):return failure("Camera frame_ids requires 1–48 node IDs and frame_padding 1..3.")
		if camera.get("projection","orthographic")!="orthographic":return failure("Camera frame_ids currently requires orthographic projection.")
		for key in ["tx","ty","tz","size"]:
			if camera.get("bindings",{}) is Dictionary and camera.get("bindings",{}).has(key) or camera.get("tracks",{}) is Dictionary and camera.get("tracks",{}).has(key):return failure("Camera frame_ids conflicts with animated target/size; author the camera explicitly for moving shots.")
	if not vector(camera.get("position",[6,4,8]),3) or not vector(camera.get("target",[0,0,0]),3):return failure("Invalid camera coordinates.")
	if v3(camera.get("position",[6,4,8])).distance_squared_to(v3(camera.get("target",[0,0,0])))<.0001:return failure("Camera and target coincide.")
	if camera.get("projection","orthographic") not in ["orthographic","perspective"] or not number(camera.get("size",8),.1,200.) or not number(camera.get("fov",50),10.,120.):return failure("Invalid camera projection.")
	var camera_channels:=channels(camera,CAMERA_CHANNELS,names,duration)
	if not camera_channels.ok:return camera_channels
	var indexed: Dictionary={}
	# Preserve the compact source document; expand morph destinations only in runtime nodes.
	var runtime_nodes: Array=[]
	var programs: Dictionary={}
	var surfaces: Dictionary={}
	var surface_morphs: Dictionary={}
	var paths: Dictionary={}
	var triangles:=0
	var motion: bool=camera_channels.motion
	for node in nodes:
		if not node is Dictionary or not known(node,NODE_FIELDS):return failure("Unknown spatial node fields.")
		if not identity(node.get("id")) or indexed.has(node.id) or node.get("type") not in TYPES:return failure("Invalid spatial node type or ID.")
		var runtime_node: Dictionary=node
		if not vector(node.get("position",[0,0,0]),3) or not vector(node.get("pivot",[0,0,0]),3) or not vector(node.get("rotation",[0,0,0]),3,-3600.,3600.) or not vector(node.get("scale",[1,1,1]),3,.01,100.) or not vector(node.get("size",[1,1,1]),3,.01,100.):return failure("Invalid spatial transform.")
		if not color_valid(node.get("color","82c8dc")):return failure("Spatial node "+str(node.id)+".color needs RGB/RGBA hex, optionally prefixed with #.")
		if node.get("material","solid") not in ["solid","glass","emissive","metal","water","tissue","sediment"]:return failure("Spatial node "+str(node.id)+".material is unsupported.")
		if not number(node.get("alpha",1),0.,1.):return failure("Spatial node "+str(node.id)+".alpha must be between 0 and 1.")
		if node.has("focus_windows"):
			if node.type in ["group","label"] or not node.focus_windows is Array or node.focus_windows.size()>40:return failure("Invalid native presentation focus windows.")
			var prior_end: float=-1.
			for window in node.focus_windows:
				if not window is Array or window.size()!=2 or not number(window[0],0.,duration) or not number(window[1],float(window[0]),duration) or float(window[1])<=float(window[0]) or float(window[0])<prior_end:return failure("Invalid or overlapping native focus window.")
				prior_end=float(window[1])
		if not number(node.get("start",0),0.,duration) or not number(node.get("end",duration),float(node.get("start",0)),duration):return failure("Invalid spatial visibility interval.")
		if node.has("parent") and not identity(node.parent):return failure("Invalid spatial parent.")
		if node.has("attach") and (not node.has("parent") or not identity(node.attach)):return failure("Invalid spatial attachment.")
		if node.has("sockets"):
			if not node.sockets is Dictionary or node.sockets.size()>12:return failure("Invalid spatial sockets.")
			for socket in node.sockets:
				if not identity(socket) or not vector(node.sockets[socket],3):return failure("Invalid spatial socket.")
		if node.has("cut") and (node.type in ["group","label","particles"] or not vector(node.cut,4) or v3(node.cut).length_squared()<.0001):return failure("Invalid spatial clipping plane.")
		if node.has("cut_offset") and (not node.has("cut") or not number(node.cut_offset,-100.,100.)):return failure("Invalid clipping offset.")
		if not number(node.get("progress",0),-10000.,10000.):return failure("Invalid particle progress.")
		if node.has("path_spec") and (node.type not in ["tube","particles"] or node.has("path")):return failure("Spatial node "+str(node.id)+": choose either path or path_spec on a tube or particles.")
		for field in ["inner_radius","angle_start","angle_span","segments","caps"]:
			if node.has(field) and node.type!="shell":return failure("Spatial node "+str(node.id)+"."+field+" is only supported on shell geometry.")
		if node.has("taper") and (node.type!="extrusion" or not number(node.taper,.2,1.)):return failure("Extrusion taper must be in .2..1.")
		if node.has("morph_vertices") and node.type!="mesh":return failure("Only custom meshes support vertex morphs.")
		if (node.has("morph_path") or node.has("morph_path_spec")) and node.type not in ["tube","particles"]:return failure("Path morph requires a tube or particles.")
		if node.has("morph_path") and node.has("morph_path_spec"):return failure("Choose either morph_path or morph_path_spec.")
		if node.has("morph_surface") and node.type!="surface":return failure("Parametric morph requires a surface.")
		if not number(node.get("deform",0.),0.,1.):return failure("Invalid deformation weight.")
		var checked:=channels(node,NODE_CHANNELS,names,duration)
		if not checked.ok:return checked
		if node.has("follow_path"):
			var error:=_follow_error(node)
			if not error.is_empty():return failure("Spatial node "+str(node.id)+": "+error)
		if node.has("grips"):
			var error:=grip_error(node,duration)
			if not error.is_empty():return failure("Spatial node "+str(node.id)+": "+error)
		motion=motion or checked.motion or node.has("start") or node.has("end") or node.has("grips")
		programs[node.id]=checked.programs
		match str(node.type):
			"group":pass
			"box":triangles+=12
			# Match conservative triangle bounds to the fixed tessellation in spatial_geometry.gd.
			# A lathed arrow is far cheaper than a sphere. Do not charge every primitive
			# for sphere tessellation; the actual 12k rendering budget is unchanged.
			"sphere":triangles+=672
			"cylinder","cone","vector":triangles+=192
			"torus":triangles+=576
			"shell":
				if not number(node.get("inner_radius",.4),0.,.49) or not number(node.get("angle_start",0.),-3600.,3600.) or not number(node.get("angle_span",360.),1.,360.) or not number(node.get("segments",32),8.,96.) or float(node.get("segments",32))!=float(int(node.get("segments",32))) or not node.get("caps",true) is bool:return failure("Spatial shell "+str(node.id)+" needs inner_radius 0..0.49, angle_span 1..360, segments 8..96 and boolean caps.")
				triangles+=8*int(node.get("segments",32))+4
			"label":
				if not node.get("text") is String or node.text.is_empty() or node.text.length()>64:return failure("Invalid depth-aware label.")
			"tube","particles":
				var path: Variant=procedural_path(node.path_spec) if node.has("path_spec") else node.get("path")
				if not path_valid(path,193 if node.has("path_spec") else 64) or not number(node.get("radius",.12),.005,25.):return failure("Invalid path/path_spec or tube radius on "+str(node.id)+".")
				if node.has("morph_path") or node.has("morph_path_spec"):
					var target: Variant=procedural_path(node.morph_path_spec) if node.has("morph_path_spec") else node.morph_path
					if not path_valid(target,64) or target.size()!=path.size() or path.size()>64:return failure("Path morph needs equal sampled point counts (2–64).")
					for weight in [.25,.5,.75]:
						if not path_valid(interpolate_path(path,target,weight)):return failure("Path morph collapses a route segment.")
					if node.has("morph_path_spec"):
						runtime_node=node.duplicate(true)
						runtime_node.erase("morph_path_spec")
						runtime_node.morph_path=target
				paths[node.id]=path
				if node.type=="particles":
					if not number(node.get("count",16),1.,48.) or int(node.get("count",16))!=float(node.get("count",16)):return failure("Invalid 3D particle count.")
					triangles+=int(node.get("count",16))*128
				else:triangles+=32*path.size()
			"lathe":
				var profile: Variant=node.get("profile")
				if not profile is Array or profile.size()<2 or profile.size()>32:return failure("Invalid lathe profile.")
				var nonzero:=false
				for i in profile.size():
					if not vector(profile[i],2) or float(profile[i][0])<0. or (i>0 and v2(profile[i]).distance_squared_to(v2(profile[i-1]))<.000001):return failure("Invalid lathe profile point.")
					nonzero=nonzero or float(profile[i][0])>.0001
				if not nonzero:return failure("Lathe needs a nonzero radius.")
				triangles+=64*profile.size()
			"extrusion":
				var outline: Variant=node.get("outline")
				if not outline is Array or outline.size()<3 or outline.size()>48 or not outline.all(func(point):return vector(point,2)):return failure("Invalid extrusion outline.")
				var polygon:=PackedVector2Array()
				for point in outline:polygon.append(v2(point))
				if Geometry2D.triangulate_polygon(polygon).is_empty():return failure("Extrusion needs a valid outline.")
				triangles+=4*outline.size()
			"mesh":
				var vertices: Variant=node.get("vertices")
				var faces: Variant=node.get("triangles")
				if not vertices is Array or vertices.size()<3 or vertices.size()>256 or not vertices.all(func(point):return vector(point,3)):return failure("Invalid mesh vertices.")
				if not faces is Array or faces.is_empty() or faces.size()>512:return failure("Invalid mesh triangle count.")
				var target: Variant=node.get("morph_vertices",[])
				if node.has("morph_vertices") and (not target is Array or target.size()!=vertices.size() or not target.all(func(point):return vector(point,3))):return failure("Mesh morph must match vertex topology.")
				for face in faces:
					if not vector(face,3,0.,float(vertices.size()-1)) or not face.all(func(i):return float(i)==float(int(i))):return failure("Invalid mesh indices.")
					var a:=v3(vertices[int(face[0])]);var b:=v3(vertices[int(face[1])]);var c:=v3(vertices[int(face[2])])
					if (b-a).cross(c-a).length_squared()<.00000001:return failure("Degenerate mesh triangle.")
					if not target.is_empty():
						for weight in [.25,.5,.75,1.]:
							var aa:=a.lerp(v3(target[int(face[0])]),weight);var bb:=b.lerp(v3(target[int(face[1])]),weight);var cc:=c.lerp(v3(target[int(face[2])]),weight)
							if (bb-aa).cross(cc-aa).length_squared()<.00000001:return failure("Mesh morph collapses a triangle.")
				triangles+=faces.size()
			"surface":
				var spec: Variant=node.get("surface")
				if not spec is Dictionary or not known(spec,["x","y","z","u","v","resolution"]) or not vector(spec.get("u"),2) or not vector(spec.get("v"),2) or float(spec.u[0])>=float(spec.u[1]) or float(spec.v[0])>=float(spec.v[1]):return failure("Invalid parametric domain.")
				var resolution: Variant=spec.get("resolution",[16,16])
				if not vector(resolution,2,2.,32.) or not resolution.all(func(i):return float(i)==float(int(i))):return failure("Invalid surface resolution.")
				var axes: Array[Expression]=[]
				for axis in ["x","y","z"]:
					var expression:=Formula.compile(spec.get(axis),PackedStringArray(["u","v","pi","tau"]))
					if expression==null:return failure("Invalid parametric surface expression.")
					axes.append(expression)
				surfaces[node.id]=axes
				if node.has("morph_surface"):
					var morph:=_surface_morph_grid(spec,axes,node.morph_surface)
					if not morph.ok:return morph
					surface_morphs[node.id]=morph
				triangles+=2*int(resolution[0])*int(resolution[1])
		if triangles>12000:return failure("Spatial triangle budget exceeded at "+str(node.id)+": "+str(triangles)+"/12000 estimated triangles. Simplify repeated geometry or reduce particle counts.")
		indexed[node.id]=runtime_node
		runtime_nodes.append(runtime_node)
	for id in camera.get("frame_ids",[]):
		if not indexed.has(id):return failure("Camera frame_ids contains unknown node: "+str(id))
	var callouts: Variant=raw.get("callouts",[])
	if not callouts is Array or callouts.size()>120:return failure("Native callouts need at most 120 ordered cue windows.")
	var previous_callout_end:=-1.
	for callout in callouts:
		if not callout is Dictionary or not known(callout,["target","text","quantity","unit","start","end"]) or not callout.get("target") is String or (not callout.target.is_empty() and not indexed.has(callout.target)) or not callout.get("text") is String or callout.text.strip_edges().is_empty() or callout.text.length()>64 or "\n" in callout.text or "\r" in callout.text:return failure("Native callout needs short text and an existing part or empty panel target.")
		if not number(callout.get("start"),0.,duration) or not number(callout.get("end"),0.,duration) or float(callout.end)<=float(callout.start) or float(callout.start)<previous_callout_end-.000001:return failure("Native callout windows must be nonoverlapping and within the scene.")
		if not callout.get("unit","") is String or str(callout.get("unit","")).length()>16 or "\n" in str(callout.get("unit","")):return failure("Native callout unit must be a short string.")
		if callout.has("quantity") and (not callout.quantity is String or not names.has(callout.quantity)):return failure("Native callout requires an exact declared model quantity.")
		previous_callout_end=float(callout.end)
	if not callouts.is_empty() and (camera.get("projection","orthographic")!="orthographic" or camera.has("frame_ids")):return failure("Native callout framing requires an explicit orthographic camera.")
	var arranged:=order_nodes(runtime_nodes,indexed)
	if not arranged.ok:return arranged
	var compiled: Dictionary={"ok":true,"spec":raw,"order":arranged.order,"indexed":indexed,"programs":programs,"camera_programs":camera_channels.programs,"surfaces":surfaces,"surface_morphs":surface_morphs,"paths":paths,"triangles":triangles,"motion":motion,"repeat_instances":expanded.instances}
	var metrics: Dictionary={}
	for id in paths:metrics[id]=path_metrics(paths[id])
	compiled.path_metrics=metrics
	compiled.follow_count=nodes.filter(func(node):return node.has("follow_path")).size()
	var grip_validation:=validate_grips(compiled,names.size())
	if not grip_validation.ok:return grip_validation
	compiled.grip_count=grip_validation.count
	return compiled

## Union of static parent and potential timed-carrier dependencies. A
## dependency cycle at any point is rejected before a runtime node exists.
static func order_nodes(nodes: Array,indexed: Dictionary) -> Dictionary:
	var ordered: Array=[]
	var depths: Dictionary={}
	while ordered.size()<nodes.size():
		var before:=ordered.size()
		for node in nodes:
			if depths.has(node.id):continue
			var parent: String=node.get("parent","")
			if not parent.is_empty() and not depths.has(parent):continue
			if node.get("grips",[]).any(func(grip):return not depths.has(grip.carrier)):continue
			if node.has("follow_path"):
				var route: String=node.follow_path.id
				if not indexed.has(route) or indexed[route].type!="tube":return failure("A native follower must reference an existing tube route.")
				if not depths.has(route):continue
			if node.has("attach") and not indexed[parent].get("sockets",{}).has(node.attach):return failure("Unknown spatial socket.")
			var depth:=0 if parent.is_empty() else int(depths[parent])+1
			if depth>6:return failure("Spatial hierarchy is too deep.")
			depths[node.id]=depth
			ordered.append(node)
		if before==ordered.size():return failure("Unknown or cyclic spatial parent/carrier/path.")
	return {"ok":true,"order":ordered}

static func grip_error(node: Dictionary,duration: float) -> String:
	var windows: Variant=node.grips
	if node.type!="group" or node.has("parent") or node.has("attach") or v3(node.get("pivot",[0,0,0])).length_squared()>.000001 or not windows is Array or windows.is_empty() or windows.size()>4:return "Timed grips need an independent transform group, with 1–4 windows and no shifted pivot."
	for channel in ["x","y","z","rx","ry","rz","sx","sy","sz"]:
		if node.get("tracks",{}).has(channel) or node.get("bindings",{}).has(channel):return "A gripped object cannot also have independent transform tracks."
	var last:=-1.
	for grip in windows:
		if not grip is Dictionary or not known(grip,["start","end","carrier","offset","rotation","release_position","release_rotation"]) or not identity(grip.get("carrier")) or grip.carrier==node.id:return "Invalid timed rigid-grip fields."
		if not number(grip.get("start"),0.,duration) or not number(grip.get("end"),float(grip.start)+.00001,duration) or float(grip.start)<last:return "Grip windows must be increasing and nonoverlapping."
		if not vector(grip.get("offset"),3) or not vector(grip.get("release_position"),3) or not vector(grip.get("rotation"),3,-3600.,3600.) or not vector(grip.get("release_rotation"),3,-3600.,3600.):return "Grip transforms must be finite bounded coordinates and rotations."
		last=float(grip.end)
	return ""

static func grip_at(node: Dictionary,time: float) -> Dictionary:
	var selected: Dictionary={}
	for window: Dictionary in node.get("grips",[]):
		if time<float(window.start):break
		selected=window
	return selected

static func active_grip_transform(grip: Dictionary,carrier: Transform3D,scale: Vector3) -> Transform3D:
	# Rigid coupling: carrier orientation and position determine the grasp,
	# but scaling a hand/handle never stretches the held object's dimensions.
	var orientation:=carrier.basis.orthonormalized()
	var relative:=Basis.from_euler(v3(grip.rotation)*PI/180.)
	return Transform3D(orientation*relative*Basis.from_scale(scale),carrier.origin+orientation*v3(grip.offset))

static func grip_transform(grip: Dictionary,carrier: Transform3D,scale: Vector3,time: float) -> Transform3D:
	if time<float(grip.end):return active_grip_transform(grip,carrier,scale)
	return Transform3D(Basis.from_euler(v3(grip.release_rotation)*PI/180.)*Basis.from_scale(scale),v3(grip.release_position))

static func _vector(node: Dictionary,programs: Dictionary,keys: Array,base: Vector3,inputs: Array,time: float) -> Vector3:
	return Vector3(sample(node,programs,keys[0],inputs,time,base.x),sample(node,programs,keys[1],inputs,time,base.y),sample(node,programs,keys[2],inputs,time,base.z))

## Pure deterministic transforms, also used by the layout director. Normal
## native rendering stays on its efficient Node3D transform path; the same
## exact grip kernel is used by both paths, with no frame-step integration.
static func world_states(compiled: Dictionary,inputs: Array,time: float) -> Dictionary:
	var states: Dictionary={}
	for node: Dictionary in compiled.order:
		var programs: Dictionary=compiled.programs[node.id]
		var parent: Dictionary=states.get(node.get("parent",""),{"transform":Transform3D.IDENTITY,"alpha":1.,"visible":true})
		var position:=_vector(node,programs,["x","y","z"],v3(node.get("position",[0,0,0])),inputs,time).clamp(Vector3.ONE*-100.,Vector3.ONE*100.)
		if node.has("attach"):position+=v3(compiled.indexed[node.parent].sockets[node.attach])
		var rotation:=Basis.from_euler(_vector(node,programs,["rx","ry","rz"],v3(node.get("rotation",[0,0,0])),inputs,time)*PI/180.)
		var scale:=_vector(node,programs,["sx","sy","sz"],v3(node.get("scale",[1,1,1])),inputs,time)
		var zero: bool=node.type=="vector" and absf(scale.y)<.001
		if node.type=="vector" and scale.y<0.:
			scale.y=absf(scale.y);rotation=rotation*Basis(Quaternion(Vector3.RIGHT,PI))
		var original_y:=scale.y
		scale=scale.clamp(Vector3.ONE*.01,Vector3.ONE*100.)
		if node.type=="vector" and not zero:scale.y=clampf(original_y,.001,100.)
		var transform: Transform3D=parent.transform*Transform3D(rotation*Basis.from_scale(scale),position)*Transform3D(Basis.IDENTITY,-v3(node.get("pivot",[0,0,0])))
		if node.has("follow_path"):
			transform=follow_transform(node,compiled,inputs,time,states[node.follow_path.id].transform,transform.basis)
		if node.has("grips"):
			var grip:=grip_at(node,time)
			if not grip.is_empty():transform=grip_transform(grip,states[grip.carrier].transform,scale,time)
		var alpha: float=float(parent.alpha)*clampf(sample(node,programs,"alpha",inputs,time,float(node.get("alpha",1.))),0.,1.)
		states[node.id]={"transform":transform,"alpha":alpha,"visible":bool(parent.visible) and alpha>.001 and not zero and time>=float(node.get("start",0.)) and time<float(node.get("end",INF))}
	return states

static func _same_pose(a: Transform3D,b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin)<.002 and a.basis.x.distance_to(b.basis.x)<.002 and a.basis.y.distance_to(b.basis.y)<.002 and a.basis.z.distance_to(b.basis.z)<.002

## Ensure the serialized release transform is not a forged discontinuity.
## Historical carrier transforms are track-only: no time-dependent external
## parameter or formula can invalidate the saved deterministic endpoint.
static func validate_grips(compiled: Dictionary,input_count: int) -> Dictionary:
	var count:=0
	var inputs: Array=[]
	inputs.resize(input_count);inputs.fill(0.)
	for node: Dictionary in compiled.order:
		if not node.has("grips"):continue
		var scale:=v3(node.get("scale",[1,1,1]))
		var previous:=Transform3D(Basis.from_euler(v3(node.get("rotation",[0,0,0]))*PI/180.)*Basis.from_scale(scale),v3(node.get("position",[0,0,0])))
		for grip: Dictionary in node.grips:
			var id: String=grip.carrier
			while not id.is_empty():
				if not compiled.indexed.has(id):return failure("Unknown grip carrier.")
				var ancestor: Dictionary=compiled.indexed[id]
				if ancestor.has("grips") or ancestor.has("follow_path") or ["x","y","z","rx","ry","rz","sx","sy","sz"].any(func(channel):return ancestor.get("bindings",{}).has(channel)):return failure("Grip carriers need a deterministic track-driven hierarchy without nested timed grips.")
				id=str(ancestor.get("parent",""))
			var start_states:=world_states(compiled,inputs,float(grip.start))
			var starting: Transform3D=active_grip_transform(grip,start_states[grip.carrier].transform,scale)
			if not _same_pose(previous,starting):return failure("Rigid grip would jump at its starting event.")
			var end_states:=world_states(compiled,inputs,float(grip.end))
			var end_pose:=active_grip_transform(grip,end_states[grip.carrier].transform,scale)
			var release:=grip_transform(grip,end_states[grip.carrier].transform,scale,float(grip.end))
			if not _same_pose(end_pose,release):return failure("Rigid grip release pose does not match its carrier endpoint.")
			previous=release;count+=1
			if count>12:return failure("Spatial timed grip budget exceeded.")
	return {"ok":true,"count":count}

## Presentation-only highlight intensity. Not used by world_states or
## physical motion signatures. One smooth pulse for each new named part.
static func focus_intensity(node: Dictionary,time: float) -> float:
	for window in node.get("focus_windows",[]):
		if time>=float(window[0]) and time<float(window[1]):
			var phase: float=inverse_lerp(float(window[0]),float(window[1]),time)
			return sin(PI*phase)
	return 0.

static func sample(raw: Dictionary,programs: Dictionary,key: String,inputs: Array,time: float,base: float) -> float:
	if programs.has(key):return Formula.value(programs[key],inputs,base)
	var frames: Array=raw.get("tracks",{}).get(key,[])
	if frames.is_empty():return base
	for window in raw.get("track_repeats",{}).get(key,[]):
		var begin: float=window[0]
		if time>=begin and time<float(window[2]):
			time=begin+fposmod(time-begin,float(window[1])-begin)
			break
	if time<=float(frames[0][0]):return float(frames[0][1])
	for i in range(1,frames.size()):
		if time>float(frames[i][0]):continue
		var amount:=inverse_lerp(float(frames[i-1][0]),float(frames[i][0]),time)
		if raw.get("track_easing",{}).get(key,raw.get("easing","smooth"))=="smooth":amount=smoothstep(0.,1.,amount)
		return lerpf(float(frames[i-1][1]),float(frames[i][1]),amount)
	return float(frames[-1][1])

## Sample only validated animated channels and effective visibility; both the
## storyboard audit and the renderer evaluate these same bounded expressions.
static func state_signature(compiled: Dictionary,inputs: Array,time: float) -> Array:
	var result: Array=[]
	var visibility: Dictionary={}
	var grip_states: Dictionary=world_states(compiled,inputs,time) if int(compiled.get("grip_count",0))>0 or int(compiled.get("follow_count",0))>0 else {}
	for node: Dictionary in compiled.order:
		var parent:=str(node.get("parent",""))
		var programs: Dictionary=compiled.programs[node.id]
		var visible: bool=visibility.get(parent,true) and time>=float(node.get("start",0.)) and time<float(node.get("end",INF)) and sample(node,programs,"alpha",inputs,time,float(node.get("alpha",1.)))>.001
		if node.type=="vector" and absf(sample(node,programs,"sy",inputs,time,float(node.get("scale",[1,1,1])[1])))<.001:visible=false
		visibility[node.id]=visible
		result.append([node.id,visible])
		if not visible:continue
		if node.has("follow_path") and grip_states.has(node.id):
			var pose: Transform3D=grip_states[node.id].transform
			for axis in 3:result.append([node.id,"follow_"+str(axis),pose.origin[axis]])
		if node.has("grips") and grip_states.has(node.id):
			var pose: Transform3D=grip_states[node.id].transform
			result.append([node.id,"grip_x",pose.origin.x])
			result.append([node.id,"grip_y",pose.origin.y])
			result.append([node.id,"grip_z",pose.origin.z])
			for axis in 3:
				for component in 3:result.append([node.id,"grip_basis_%d_%d"%[axis,component],pose.basis[axis][component]])
		for key in NODE_CHANNELS:
			if not programs.has(key) and not node.get("tracks",{}).has(key):continue
			result.append([node.id,key,sample(node,programs,key,inputs,time,0.)])
	var camera: Dictionary=compiled.spec.camera
	for key in CAMERA_CHANNELS:
		if compiled.camera_programs.has(key) or camera.get("tracks",{}).has(key):
			result.append(["camera",key,sample(camera,compiled.camera_programs,key,inputs,time,0.)])
	return result
