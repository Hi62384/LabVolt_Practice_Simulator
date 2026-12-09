extends RefCounted
## Pure compile-time orthographic fitting of the expanded native scene. Use
## the same transforms, pivots, channels and geometry envelope as playback.
## Formula motion is sampled, not a continuous collision proof.
const Spec=preload("res://scripts/procedural_animation/spatial_document.gd")
const Formula=preload("res://scripts/procedural_animation/formula.gd")

static func _box(points: Array) -> AABB:
	var box:=AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:box=box.expand(point)
	return box

static func _bounds(node: Dictionary,compiled: Dictionary) -> AABB:
	var points: Array=[]
	match str(node.type):
		"tube","particles":
			for point in compiled.paths[node.id]:points.append(Spec.v3(point))
			return _box(points).grow(float(node.get("radius",.12)))
		"lathe":
			for point in node.profile:
				var radius:=float(point[0]);var y:=float(point[1])
				points.append(Vector3(-radius,y,-radius));points.append(Vector3(radius,y,radius))
		"extrusion":
			for point in node.outline:
				points.append(Vector3(float(point[0]),float(point[1]),-.5));points.append(Vector3(float(point[0]),float(point[1]),.5))
		"mesh":
			for point in node.vertices:points.append(Spec.v3(point))
			for point in node.get("morph_vertices",[]):points.append(Spec.v3(point))
		"surface":
			var surface: Dictionary=node.surface
			var axes: Array=compiled.surfaces[node.id]
			var resolution: Array=surface.get("resolution",[16,16])
			for i in range(int(resolution[0])+1):
				for j in range(int(resolution[1])+1):
					var inputs: Array=[lerpf(float(surface.u[0]),float(surface.u[1]),float(i)/float(resolution[0])),lerpf(float(surface.v[0]),float(surface.v[1]),float(j)/float(resolution[1])),PI,TAU]
					points.append(Vector3(clampf(Formula.value(axes[0],inputs,0.),-100.,100.),clampf(Formula.value(axes[1],inputs,0.),-100.,100.),clampf(Formula.value(axes[2],inputs,0.),-100.,100.)))
		"vector":return AABB(Vector3(-.19,0.,-.19),Vector3(.38,1.,.38))
		"label":return AABB(Vector3(-.35,-.2,-.05),Vector3(.7,.4,.1))
		_:return AABB(Vector3.ONE*-.5,Vector3.ONE)
	return _box(points) if not points.is_empty() else AABB(Vector3.ONE*-.5,Vector3.ONE)

static func _vector(node: Dictionary,programs: Dictionary,keys: Array,base: Vector3,inputs: Array,time: float) -> Vector3:
	return Vector3(Spec.sample(node,programs,keys[0],inputs,time,base.x),Spec.sample(node,programs,keys[1],inputs,time,base.y),Spec.sample(node,programs,keys[2],inputs,time,base.z))

static func _pose(compiled: Dictionary,inputs: Array,time: float) -> Dictionary:
	var states: Dictionary={}
	for node: Dictionary in compiled.order:
		var programs: Dictionary=compiled.programs[node.id]
		var parent: Dictionary=states.get(node.get("parent",""),{"transform":Transform3D.IDENTITY,"alpha":1.,"visible":true})
		var position:=_vector(node,programs,["x","y","z"],Spec.v3(node.get("position",[0,0,0])),inputs,time).clamp(Vector3.ONE*-100.,Vector3.ONE*100.)
		if node.has("attach"):position+=Spec.v3(compiled.indexed[node.parent].sockets[node.attach])
		var rotation:=Basis.from_euler(_vector(node,programs,["rx","ry","rz"],Spec.v3(node.get("rotation",[0,0,0])),inputs,time)*PI/180.)
		var scale:=_vector(node,programs,["sx","sy","sz"],Spec.v3(node.get("scale",[1,1,1])),inputs,time)
		var zero: bool=node.type=="vector" and absf(scale.y)<.001
		if node.type=="vector" and scale.y<0.:
			scale.y=absf(scale.y);rotation=rotation*Basis(Quaternion(Vector3.RIGHT,PI))
		scale=scale.clamp(Vector3.ONE*.01,Vector3.ONE*100.)
		var transform: Transform3D=parent.transform*Transform3D(rotation*Basis.from_scale(scale),position)*Transform3D(Basis.IDENTITY,-Spec.v3(node.get("pivot",[0,0,0])))
		var alpha: float=float(parent.alpha)*clampf(Spec.sample(node,programs,"alpha",inputs,time,float(node.get("alpha",1.))),0.,1.)
		states[node.id]={"transform":transform,"alpha":alpha,"visible":bool(parent.visible) and alpha>.001 and not zero and time>=float(node.get("start",0.)) and time<float(node.get("end",INF))}
	return states

static func _matches(id: String,selected: Array,compiled: Dictionary) -> bool:
	while not id.is_empty():
		if id in selected:return true
		id=str(compiled.indexed[id].get("parent",""))
	return false

static func fit(player: RefCounted,id: String,beats: Array,records: Dictionary,beat_seconds: float,times: Array) -> Dictionary:
	var compiled: Dictionary=player.compiled.spatial_scenes[id]
	var original: Dictionary=compiled.spec.camera
	var direction: Vector3=(Spec.v3(original.position)-Spec.v3(original.target)).normalized()
	var up:=Vector3.UP if absf(direction.y)<.999 else Vector3.FORWARD
	var right:=up.cross(direction).normalized()
	up=direction.cross(right).normalized()
	var aspect:=maxf(.15,player.property(player.objects[id],"width")/maxf(1.,player.property(player.objects[id],"height")))
	var boxes: Dictionary={}
	for node: Dictionary in compiled.order:
		if node.type!="group":boxes[node.id]=_bounds(node,compiled)
	var rows: Array=[]
	for index in beats.size():
		var selected: Array=[]
		if beats[index].get("view","overview")=="closeup":
			for name in beats[index].get("focus",[]):
				var record: Dictionary=records.get(name,{})
				if record.get("body_id")==id and record.has("spatial_part"):selected.append(record.spatial_part)
		selected.sort()
		var start:=float(index)*beat_seconds
		var finish:=float(index+1)*beat_seconds-(.002 if index<beats.size()-1 else 0.)
		var candidates: Array=times.filter(func(at):return float(at)>=start and float(at)<=finish)
		for node: Dictionary in compiled.order:
			for channel in node.get("tracks",{}):
				for key in node.tracks[channel]:
					var at:=float(key[0])
					if at>=start and at<=finish and at not in candidates:candidates.append(at)
		var low:=Vector3(INF,INF,INF)
		var high:=-low
		var found:=false
		var ids: Dictionary={}
		for at in candidates:
			player.seek(float(at))
			var states:=_pose(compiled,player.inputs,float(at))
			for node: Dictionary in compiled.order:
				if not boxes.has(node.id) or not states[node.id].visible:continue
				if not selected.is_empty() and not _matches(node.id,selected,compiled):continue
				var transform: Transform3D=states[node.id].transform
				if node.type not in ["particles","label"]:transform=transform*Transform3D(Basis.from_scale(Spec.v3(node.get("size",[1,1,1]))),Vector3.ZERO)
				var box: AABB=boxes[node.id]
				for k in 8:
					var p: Vector3=transform*box.get_endpoint(k)
					var projected:=Vector3(right.dot(p),up.dot(p),direction.dot(p))
					low=low.min(projected);high=high.max(projected);found=true
				ids[node.id]=true
		if not found:
			if not rows.is_empty():rows[-1].last=index
			continue
		var key: Array=[selected,ids.keys()]
		if not rows.is_empty() and rows[-1].key==key:
			rows[-1].low=(rows[-1].low as Vector3).min(low);rows[-1].high=(rows[-1].high as Vector3).max(high);rows[-1].last=index
		else:rows.append({"first":index if not rows.is_empty() else 0,"last":index,"key":key,"low":low,"high":high})
	if rows.is_empty():return {"ok":false,"error":"No visible native geometry to frame."}
	var values: Array=[]
	var receipts: Array=[]
	for row: Dictionary in rows:
		var lo: Vector3=row.low
		var hi: Vector3=row.high
		var middle: Vector3=(lo+hi)*.5
		var span: Vector3=hi-lo
		var target:=right*middle.x+up*middle.y+direction*middle.z
		var eye:=target+direction*maxf(3.,span.z*.5+2.)
		var height:=maxf(.1,maxf(span.y,span.x/aspect)*1.14)
		if not eye.is_finite() or not target.is_finite() or maxf(absf(eye.x),maxf(absf(eye.y),absf(eye.z)))>99. or height>200.:return {"ok":false,"error":"Native motion exceeds camera bounds."}
		values.append([eye.x,eye.y,eye.z,target.x,target.y,target.z,height])
		receipts.append({"beats":[row.first+1,row.last+1],"size":height,"selected":row.key[0],"visible_nodes":row.key[1]})
	var initial: Array=values[0]
	var camera: Dictionary={"position":initial.slice(0,3),"target":initial.slice(3,6),"projection":"orthographic","size":initial[6]}
	var tracks: Dictionary={}
	for axis in 7:
		var frames: Array=[[0.,initial[axis]]]
		for i in range(1,values.size()):
			if is_equal_approx(float(values[i][axis]),float(values[i-1][axis])):continue
			var at:=float(rows[i].first)*beat_seconds
			frames.append([at-.001,values[i-1][axis]]);frames.append([at,values[i][axis]])
		if frames.size()>1:tracks[["x","y","z","tx","ty","tz","size"][axis]]=frames
	if not tracks.is_empty():camera.tracks=tracks
	return {"ok":true,"camera":camera,"views":receipts}
