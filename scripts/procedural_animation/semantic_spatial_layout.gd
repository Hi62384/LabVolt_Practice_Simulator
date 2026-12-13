extends RefCounted
## Pure compile-time orthographic fitting of the expanded native scene. Use
## the same transforms, pivots, channels and geometry envelope as playback.
## Formula motion is sampled, not a continuous collision proof.
const Spec=preload("res://scripts/procedural_animation/spatial_document.gd")
const Formula=preload("res://scripts/procedural_animation/formula.gd")
const CALLOUT_FONT:=27
const CALLOUT_PAD:=8.
const CALLOUT_INK:="dceef5"

## A single reserved annotation shelf is shared by the compiler, canvas
## and layout audit. Two lines are allowed, with no truncation or font shrink.
static func _callout_text(callout: Dictionary,player: RefCounted=null) -> String:
	var text: String=callout.text
	var unit: String=callout.get("unit","")
	if callout.has("quantity"):
		if player==null:return text+" · 000000 "+unit
		var slot: int=player.compiled.names.find(callout.quantity)
		var value: float=float(player.inputs[slot]) if slot>=0 and slot<player.inputs.size() else NAN
		text+=" · "+(player.formatted_value(value,2) if is_finite(value) else "—")
		if not unit.is_empty():text+=" "+unit
	elif not unit.is_empty() and unit not in text:text+=" ("+unit+")"
	return text

static func callout_band(callouts: Array,dims: Vector2,font: Font) -> float:
	if callouts.is_empty():return 0.
	var rows:=1
	for callout: Dictionary in callouts:
		if callout.has("quantity") or font.get_string_size(_callout_text(callout),HORIZONTAL_ALIGNMENT_LEFT,-1.,CALLOUT_FONT).x>dims.x-2.*CALLOUT_PAD:rows=2
	return ceilf(font.get_height(CALLOUT_FONT)*float(rows)+2.*CALLOUT_PAD)

static func _wrap_callout(text: String,width: float,font: Font) -> Array[String]:
	var lines: Array[String]=[]
	var remaining:=text.strip_edges()
	while not remaining.is_empty():
		if font.get_string_size(remaining,HORIZONTAL_ALIGNMENT_LEFT,-1.,CALLOUT_FONT).x<=width:
			lines.append(remaining);break
		var fit:=0;var split:=0
		for i in range(1,remaining.length()+1):
			if font.get_string_size(remaining.left(i),HORIZONTAL_ALIGNMENT_LEFT,-1.,CALLOUT_FONT).x>width:break
			fit=i
			if remaining[i-1]==" ":split=i
		if fit==0:return []
		var length:=split if split>0 else fit
		lines.append(remaining.left(length).strip_edges())
		remaining=remaining.substr(length).strip_edges()
	return lines

## Return actual local screen-space geometry. The renderer and audit use
## precisely the same text metrics, projection, cue timing and leader.
static func callout_layout(player: RefCounted,id: String,font: Font) -> Dictionary:
	var native: Dictionary=player.compiled.spatial_scenes.get(id,{})
	var callouts: Array=native.get("spec",{}).get("callouts",[])
	if callouts.is_empty():return {"entries":[],"issues":[]}
	var item: Dictionary=player.objects[id]
	var dims:=Vector2(player.property(item,"width"),player.property(item,"height"))
	var band:=callout_band(callouts,dims,font)
	var region:=Rect2(0.,dims.y-band,dims.x,band)
	var entries: Array=[];var issues: Array=[]
	for i in callouts.size():
		var callout: Dictionary=callouts[i]
		if player.clock<float(callout.start) or player.clock>=float(callout.end):continue
		var key:=id+"::native_callout::"+str(i)
		var text:=_callout_text(callout,player)
		var lines:=_wrap_callout(text,dims.x-2.*CALLOUT_PAD,font)
		var height:=font.get_height(CALLOUT_FONT)
		if lines.is_empty() or float(lines.size())*height+2.*CALLOUT_PAD>band+.1:
			issues.append({"id":key,"code":"native_callout_overflow","message":"Native callout does not fit at readable size; shorten the caption."});continue
		var anchor:=Vector2.INF
		if not str(callout.target).is_empty():
			var projection:=projected(player,id,{},true)
			var evidence:=focus_evidence(projection,callout.target)
			if evidence.status!="visible_bounds":
				issues.append({"id":key,"code":"native_callout_"+str(evidence.status),"message":"The named callout target is not fully visible."});continue
			var target:=target_bounds(projection,callout.target)
			if target.end.y>region.position.y+.5:
				issues.append({"id":key,"code":"native_callout_occlusion","message":"The named part extends into its reserved annotation shelf."});continue
			anchor=target.get_center()
		var text_rows: Array=[]
		var top:=region.position.y+(band-float(lines.size())*height)*.5
		var bounds:=Rect2()
		for j in lines.size():
			var width:=font.get_string_size(lines[j],HORIZONTAL_ALIGNMENT_LEFT,-1.,CALLOUT_FONT).x
			var rect:=Rect2((dims.x-width)*.5,top+float(j)*height,width,height)
			text_rows.append({"text":lines[j],"baseline":rect.position+Vector2(0.,font.get_ascent(CALLOUT_FONT)),"rect":rect})
			bounds=rect if j==0 else bounds.merge(rect)
		entries.append({"id":key,"target":callout.target,"text":text,"lines":text_rows,"rect":bounds,"shelf":region,"font":CALLOUT_FONT,"anchor":anchor})
	return {"entries":entries,"issues":issues}

static func _box(points: Array) -> AABB:
	var box:=AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:box=box.expand(point)
	return box

static func _bounds(node: Dictionary,compiled: Dictionary) -> AABB:
	var points: Array=[]
	match str(node.type):
		"tube","particles":
			for point in compiled.paths[node.id]:points.append(Spec.v3(point))
			for point in node.get("morph_path",[]):points.append(Spec.v3(point))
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
			if compiled.get("surface_morphs",{}).has(node.id):
				var morph: Dictionary=compiled.surface_morphs[node.id]
				var bounds:=AABB(morph.base[0],Vector3.ZERO)
				for point in morph.base:bounds=bounds.expand(point)
				for point in morph.target:bounds=bounds.expand(point)
				return bounds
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
	return Spec.world_states(compiled,inputs,time)

static func _matches(id: String,selected: Array,compiled: Dictionary) -> bool:
	while not id.is_empty():
		if id in selected:return true
		id=str(compiled.indexed[id].get("parent",""))
	return false

## A named primitive's transform group also contains mechanical children.
## A cover attached to a shaft must not be mistaken for the shaft itself.
## Reusable assets and explicit groups can contain several drawable leaves.
static func target_mesh(id: String,selected: Array,compiled: Dictionary) -> bool:
	for part in selected:
		if id==part:return true
		if not compiled.indexed.has(part) or compiled.indexed[part].type!="group":continue
		var cursor:=id
		while not cursor.is_empty() and compiled.indexed[cursor].get("parent","")!=part:
			cursor=str(compiled.indexed[cursor].get("parent",""))
		if cursor.is_empty():continue
		var direct_drawable: bool=compiled.order.any(func(node):return node.get("parent","")==part and node.type!="group")
		if not direct_drawable or compiled.indexed[cursor].type!="group":return true
	return false

## Select one coherent native viewing direction based on the projected
## footprint and occlusion risk of named parts throughout the explanation.
## Explicit directions always win. The score is a composition heuristic.
static func _auto_direction(player: RefCounted,id: String,native: Dictionary,boxes: Dictionary,beats: Array,records: Dictionary,seconds: float) -> Vector3:
	var directions: Array[Vector3]=[Vector3(1.,.55,1.).normalized(),Vector3(-1.,.55,1.).normalized(),Vector3.BACK,Vector3.RIGHT,Vector3.LEFT,Vector3(0.,.94,.34).normalized()]
	var samples: Array=[]
	for index in beats.size():
		var focus: Array=[]
		for name in beats[index].get("focus",[]):
			var record: Dictionary=records.get(name,{})
			if record.get("body_id")==id and record.has("spatial_part"):focus.append(record.spatial_part)
		if focus.is_empty():continue
		for fraction in [.05,.5,.9]:
			var at: float=(float(index)+float(fraction))*seconds
			player.seek(at)
			samples.append({"focus":focus,"states":_pose(native,player.inputs,at)})
	if samples.is_empty():return directions[0]
	var best: Vector3=directions[0]
	var best_score:=-INF
	for direction in directions:
		var right:=Vector3.UP.cross(direction).normalized()
		var up:=direction.cross(right).normalized()
		var score:=0.
		for sample: Dictionary in samples:
			var projected: Array=[]
			for node: Dictionary in native.order:
				if not boxes.has(node.id) or not sample.states[node.id].visible:continue
				var transform: Transform3D=sample.states[node.id].transform
				if node.type not in ["particles","label"]:transform=transform*Transform3D(Basis.from_scale(Spec.v3(node.get("size",[1,1,1]))),Vector3.ZERO)
				var box: AABB=boxes[node.id]
				var rect:=Rect2()
				var lo:=INF;var hi:=-INF
				for k in 8:
					var point: Vector3=transform*box.get_endpoint(k)
					var pixel:=Vector2(right.dot(point),up.dot(point))
					rect=Rect2(pixel,Vector2.ZERO) if k==0 else rect.expand(pixel)
					lo=minf(lo,direction.dot(point));hi=maxf(hi,direction.dot(point))
				projected.append({"id":node.id,"rect":rect,"lo":lo,"hi":hi,"focus":target_mesh(node.id,sample.focus,native),"opaque":float(sample.states[node.id].alpha)>=.995 and node.get("material","solid") not in ["glass","water"] and not node.has("cut")})
			for subject: Dictionary in projected:
				if not subject.focus:continue
				var area: float=maxf(.00001,(subject.rect as Rect2).get_area())
				score+=log(1.+area)
				for other: Dictionary in projected:
					if other.focus or not other.opaque or float(other.lo)<=float(subject.hi):continue
					score-=4.*(subject.rect as Rect2).intersection(other.rect).get_area()/area
		if direction==directions[0]:score+=.015
		if score>best_score:best_score=score;best=direction
	return best

static func fit(player: RefCounted,id: String,beats: Array,records: Dictionary,beat_seconds: float,times: Array,auto_view: bool=false,guided: bool=false) -> Dictionary:
	var compiled: Dictionary=player.compiled.spatial_scenes[id]
	var original: Dictionary=compiled.spec.camera
	var direction: Vector3=(Spec.v3(original.position)-Spec.v3(original.target)).normalized()
	var dims:=Vector2(player.property(player.objects[id],"width"),player.property(player.objects[id],"height"))
	var aspect:=maxf(.15,dims.x/maxf(1.,dims.y))
	var band:=callout_band(compiled.spec.get("callouts",[]),dims,ThemeDB.fallback_font)
	var content_fraction:=maxf(.3,1.-band/maxf(1.,dims.y))
	var boxes: Dictionary={}
	for node: Dictionary in compiled.order:
		if node.type!="group":boxes[node.id]=_bounds(node,compiled)
	if auto_view:direction=_auto_direction(player,id,compiled,boxes,beats,records,beat_seconds)
	var up:=Vector3.UP if absf(direction.y)<.999 else Vector3.FORWARD
	var right:=up.cross(direction).normalized()
	up=direction.cross(right).normalized()
	var initial_direction:=direction;var initial_right:=right;var initial_up:=up
	var rows: Array=[]
	var global_low:=Vector3(INF,INF,INF);var global_high:=-global_low
	var global_ids: Dictionary={}
	for index in beats.size():
		var selected: Array=[]
		var beat: Dictionary=beats[index]
		var shot: String=str(beat.get("shot",""))
		if not shot.is_empty() and beat.get("focus",[]).any(func(name):return records.get(name,{}).get("body_id")==id):
			direction={"front":Vector3.BACK,"side":Vector3.RIGHT,"top":Vector3(0.,1.,.001).normalized(),"isometric":Vector3(1.,.72,1.).normalized()}.get(shot,direction)
			up=Vector3.UP if absf(direction.y)<.999 else Vector3.FORWARD
			right=up.cross(direction).normalized();up=direction.cross(right).normalized()
		var automatic: bool=guided and index>0 and beat.get("view","auto")=="auto" and beat.get("intent") in ["inspect","name_parts"] and beat.get("actions",[]).is_empty() and beat.get("focus",[]).size()==1
		if beat.get("view","overview")=="closeup" or automatic:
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
			for at in Spec.repeat_key_times(node,start,finish):
				if at not in candidates:candidates.append(at)
		var low:=Vector3(INF,INF,INF)
		var high:=-low
		var found:=false
		var ids: Dictionary={}
		for at in candidates:
			player.seek(float(at))
			var states:=_pose(compiled,player.inputs,float(at))
			for node: Dictionary in compiled.order:
				if not boxes.has(node.id) or not states[node.id].visible:continue
				var is_selected: bool=selected.is_empty() or target_mesh(node.id,selected,compiled)
				var transform: Transform3D=states[node.id].transform
				if node.type not in ["particles","label"]:transform=transform*Transform3D(Basis.from_scale(Spec.v3(node.get("size",[1,1,1]))),Vector3.ZERO)
				var box: AABB=boxes[node.id]
				for k in 8:
					var p: Vector3=transform*box.get_endpoint(k)
					var projected:=Vector3(right.dot(p),up.dot(p),direction.dot(p))
					var base_projection:=Vector3(initial_right.dot(p),initial_up.dot(p),initial_direction.dot(p))
					global_low=global_low.min(base_projection);global_high=global_high.max(base_projection)
					if is_selected:low=low.min(projected);high=high.max(projected);found=true
				global_ids[node.id]=true
				if is_selected:ids[node.id]=true
		if not found:
			if not rows.is_empty():rows[-1].last=index
			continue
		var key: Array=[selected,ids.keys(),direction]
		if not rows.is_empty() and rows[-1].key[0]==selected and (rows[-1].direction as Vector3).is_equal_approx(direction):
			# Visibility changes alone do not require a cut or invalidate
			# the motion envelope of a fixed view.
			for node_id in ids:
				if node_id not in rows[-1].key[1]:rows[-1].key[1].append(node_id)
			rows[-1].low=(rows[-1].low as Vector3).min(low);rows[-1].high=(rows[-1].high as Vector3).max(high);rows[-1].last=index
		else:rows.append({"first":index if not rows.is_empty() else 0,"last":index,"key":key,"low":low,"high":high,"direction":direction,"right":right,"up":up})
	if rows.is_empty():return {"ok":false,"error":"No visible native geometry to frame."}
	# At most 24 native camera keys are admitted. Long paced lessons use a
	# stable full-envelope view rather than generating an invalid 40-cut track.
	var overview_fallback: bool=rows.size()>12
	if overview_fallback:rows=[{"first":0,"last":beats.size()-1,"key":[[],global_ids.keys(),initial_direction],"low":global_low,"high":global_high,"direction":initial_direction,"right":initial_right,"up":initial_up}]
	var values: Array=[]
	var receipts: Array=[]
	for row: Dictionary in rows:
		var lo: Vector3=row.low
		var hi: Vector3=row.high
		var middle: Vector3=(lo+hi)*.5
		var span: Vector3=hi-lo
		var target: Vector3=row.right*middle.x+row.up*middle.y+row.direction*middle.z
		var height:=maxf(.1,maxf(span.y/content_fraction,span.x/aspect)*(1.55 if guided and not row.key[0].is_empty() else 1.14))
		if guided and not row.key[0].is_empty() and not values.is_empty():
			# Avoid jumping into a tiny detail at extreme magnification.
			height=maxf(height,float(values[-1][6])*.42)
		# Move the center down in world-space to place the geometry above
		# the fixed screen-space caption band, retaining its real scale.
		target-=row.up*height*(1.-content_fraction)*.5
		var eye: Vector3=target+row.direction*maxf(3.,span.z*.5+2.)
		if not eye.is_finite() or not target.is_finite() or maxf(absf(eye.x),maxf(absf(eye.y),absf(eye.z)))>99. or height>200.:return {"ok":false,"error":"Native motion exceeds camera bounds."}
		values.append([eye.x,eye.y,eye.z,target.x,target.y,target.z,height])
		receipts.append({"beats":[row.first+1,row.last+1],"size":height,"selected":row.key[0],"visible_nodes":row.key[1],"direction":[row.direction.x,row.direction.y,row.direction.z]})
	var initial: Array=values[0]
	var camera: Dictionary={"position":initial.slice(0,3),"target":initial.slice(3,6),"projection":"orthographic","size":initial[6]}
	var tracks: Dictionary={}
	var smooth_entries: Dictionary={}
	for i in range(1,values.size()):
		if not guided or not (rows[i].direction as Vector3).is_equal_approx(rows[i-1].direction):
			receipts[i].transition="viewpoint_cut"
			continue
		var old_target:=Vector3(values[i-1][3],values[i-1][4],values[i-1][5])
		var old_center:=Vector2((rows[i].right as Vector3).dot(old_target),(rows[i].up as Vector3).dot(old_target))
		var old_half:=Vector2(float(values[i-1][6])*aspect,float(values[i-1][6]))*.5
		var incoming_low: Vector3=rows[i].low;var incoming_high: Vector3=rows[i].high
		var incoming:=Rect2(Vector2(incoming_low.x,incoming_low.y),Vector2(incoming_high.x-incoming_low.x,incoming_high.y-incoming_low.y))
		var contains: bool=Rect2(old_center-old_half,old_half*2.).grow(-.0001).encloses(incoming)
		if contains:
			smooth_entries[i]=true
			receipts[i].transition="safe_context_ease"
		else:receipts[i].transition="cut_preserve_focus"
	for axis in 7:
		var frames: Array=[[0.,initial[axis]]]
		for i in range(1,values.size()):
			if is_equal_approx(float(values[i][axis]),float(values[i-1][axis])):continue
			var at:=float(rows[i].first)*beat_seconds
			if smooth_entries.has(i):
				frames.append([at,values[i-1][axis]]);frames.append([at+minf(.70,beat_seconds*.18),values[i][axis]])
			else:
				frames.append([at-.001,values[i-1][axis]]);frames.append([at,values[i][axis]])
		if frames.size()>1:tracks[["x","y","z","tx","ty","tz","size"][axis]]=frames
	if not tracks.is_empty():camera.tracks=tracks
	return {"ok":true,"camera":camera,"views":receipts,"auto_view":auto_view,"guided":guided,"overview_fallback":overview_fallback,"direction":[direction.x,direction.y,direction.z]}


## Project the actual native primitive's conservative local bounds through
## exactly the camera and parent/pivot transforms used for playback. An
## opaque, uncut box has an exact convex projected silhouette; other mesh
## hulls are bounds evidence only, never proof of visible surface coverage.
static func projected(player: RefCounted,id: String,boxes: Dictionary={},local_space: bool=false) -> Dictionary:
	if not player.compiled.spatial_scenes.has(id) or not player.objects.has(id):return {}
	var native: Dictionary=player.compiled.spatial_scenes[id]
	var camera: Dictionary=native.spec.camera
	if camera.get("projection","orthographic")!="orthographic" or camera.has("frame_ids"):return {}
	var item: Dictionary=player.objects[id]
	var pose: Dictionary=player.object_pose(item)
	if not player.visible_at_time(item) or float(pose.alpha)<.15:return {}
	var at: float=player.clock
	var inputs: Array=player.inputs
	var programs: Dictionary=native.camera_programs
	var eye:=_vector(camera,programs,["x","y","z"],Spec.v3(camera.get("position",[6,4,8])),inputs,at)
	var target:=_vector(camera,programs,["tx","ty","tz"],Spec.v3(camera.get("target",[0,0,0])),inputs,at)
	var direction: Vector3=(eye-target).normalized()
	if direction.length_squared()<.001:return {}
	var up:=Vector3.UP if absf(direction.y)<.999 else Vector3.FORWARD
	var right:=up.cross(direction).normalized()
	up=direction.cross(right).normalized()
	var height:=clampf(Spec.sample(camera,programs,"size",inputs,at,float(camera.get("size",8.))),.1,200.)
	var dims:=Vector2(player.property(item,"width"),player.property(item,"height"))
	var mapping: Transform2D=Transform2D.IDENTITY if local_space else pose.transform
	var viewport: Rect2=mapping*Rect2(Vector2.ZERO,dims)
	var states:=_pose(native,inputs,at)
	var rows: Dictionary={}
	for node: Dictionary in native.order:
		if node.type=="group" or not states[node.id].visible:continue
		if not boxes.has(node.id):boxes[node.id]=_bounds(node,native)
		var bounds: AABB=boxes[node.id]
		var transform: Transform3D=states[node.id].transform
		if node.type not in ["particles","label"]:transform=transform*Transform3D(Basis.from_scale(Spec.v3(node.get("size",[1,1,1]))),Vector3.ZERO)
		var points:=PackedVector2Array()
		var low:=INF
		var high:=-INF
		var front:=false
		for k in 8:
			var world: Vector3=transform*bounds.get_endpoint(k)
			var relative:=world-target
			var depth:=direction.dot(relative)
			front=front or direction.dot(world-eye)<-.03
			low=minf(low,depth);high=maxf(high,depth)
			points.append(mapping*(dims*.5+Vector2(right.dot(relative),-up.dot(relative))*dims.y/height))
		if not front:continue
		var rect:=Rect2(points[0],Vector2.ZERO)
		for point in points:rect=rect.expand(point)
		if not rect.position.is_finite() or not rect.size.is_finite():continue
		var hull:=Geometry2D.convex_hull(points)
		if hull.size()>1 and hull[0].is_equal_approx(hull[-1]):hull.resize(hull.size()-1)
		var opaque: bool=float(states[node.id].alpha)*Color(str(node.get("color","82c8dc"))).a>=.995 and node.get("material","solid") not in ["glass","water"] and not node.has("cut")
		rows[node.id]={"rect":rect,"depth_min":low,"depth_max":high,"polygon":hull,"opaque":opaque,"exact_box":node.type=="box" and opaque,"node":node}
	return {"viewport":viewport,"nodes":rows,"native":native}

static func target_rows(projection: Dictionary,part: String) -> Array:
	var rows: Array=[]
	if projection.is_empty():return rows
	for id in projection.nodes:
		if target_mesh(str(id),[part],projection.native):rows.append(projection.nodes[id])
	return rows

static func target_bounds(projection: Dictionary,part: String) -> Rect2:
	var rect:=Rect2()
	var found:=false
	for row in target_rows(projection,part):
		rect=row.rect if not found else rect.merge(row.rect)
		found=true
	return rect

static func _covered(target: Dictionary,blocker: Dictionary) -> bool:
	# A foreground box can touch the foremost subject plane while
	# still completely covering it; require actual foreground thickness.
	if not blocker.exact_box or float(blocker.depth_min)+.00001<float(target.depth_max) or float(blocker.depth_max)<=float(target.depth_max)+.00001:return false
	var bounds: Rect2=target.rect
	if not (blocker.rect as Rect2).encloses(bounds):return false
	var polygon: PackedVector2Array=blocker.polygon
	if polygon.size()<3:return false
	for point in [bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)]:
		if not Geometry2D.is_point_in_polygon(point,polygon):return false
	return true

## A fully covered focus bounding rectangle, with every corner inside the
## exact nearer box silhouette and disjoint depth intervals, is a proven
## obstruction for this sample. Other overlap is explicitly reported as
## uncertain rather than equated to surface occlusion.
static func focus_evidence(projection: Dictionary,part: String) -> Dictionary:
	if projection.is_empty():return {"status":"unavailable"}
	var targets:=target_rows(projection,part)
	if targets.is_empty():return {"status":"hidden"}
	var outside:=true
	var clipped:=false
	var all_blocked:=true
	var blockers: Array=[]
	var possible: Array=[]
	var viewport: Rect2=projection.viewport
	for target: Dictionary in targets:
		if not viewport.intersects(target.rect):continue
		outside=false
		if not viewport.grow(2.).encloses(target.rect):clipped=true
		var blocked:=false
		for id in projection.nodes:
			if target_mesh(str(id),[part],projection.native):continue
			var candidate: Dictionary=projection.nodes[id]
			if not candidate.opaque or float(candidate.depth_max)<=float(target.depth_min) or not (candidate.rect as Rect2).intersects(target.rect):continue
			if _covered(target,candidate):
				blocked=true
				if id not in blockers:blockers.append(id)
			elif (candidate.rect as Rect2).encloses(target.rect) and id not in possible:possible.append(id)
		all_blocked=all_blocked and blocked
	if outside:return {"status":"outside"}
	return {"status":"occluded" if all_blocked else "clipped" if clipped else "visible_bounds","blockers":blockers,"possible_occluders":possible}
