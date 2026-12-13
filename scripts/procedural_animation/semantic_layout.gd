extends RefCounted
## Host-owned presentation layout. No motion law, measured quantity, or
## physical relationship is modified by screen-space framing.
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const SpatialLayout=preload("res://scripts/procedural_animation/semantic_spatial_layout.gd")
const InkLayout=preload("res://scripts/procedural_animation/visual_layout.gd")
const MAX_SAMPLES:=193
const SOLIDS:=["rectangle","round_rect","ellipse","circle","polygon","component","spatial"]

static func _fail(message: String) -> Dictionary:
	return {"ok":false,"error":"layout: "+message}

static func _rect(rect: Rect2) -> Array:
	return [rect.position.x,rect.position.y,rect.size.x,rect.size.y]

static func _visible(player: RefCounted,item: Dictionary) -> bool:
	return player.visible_at_time(item) and float(player.object_pose(item).alpha)>=.15

static func _descendant(player: RefCounted,id: String,root: String) -> bool:
	var cursor:=id
	while not cursor.is_empty():
		if cursor==root:return true
		cursor=str(player.objects.get(cursor,{}).get("parent",""))
	return false

static func _world_bounds(player: RefCounted,item: Dictionary) -> Rect2:
	var transform: Transform2D=player.object_pose(item).transform
	return transform*(player.visual_bounds(item) as Rect2)

static func _times(player: RefCounted,beats: Array,beat_seconds: float) -> Array[float]:
	var values: Array[float]=[]
	for index in beats.size():
		var at:=float(index)*beat_seconds
		for i in 9:
			var stamp:=at+float(i)*beat_seconds/8.
			if i==8 and index<beats.size()-1:stamp-=.002
			if stamp not in values:values.append(stamp)
	for stamp in Document.layout_sample_times(player.scene):
		if float(stamp) not in values:values.append(float(stamp))
	values.sort()
	if values.size()>MAX_SAMPLES:
		var limited: Array[float]=[]
		for i in MAX_SAMPLES:limited.append(values[roundi(float(i)*float(values.size()-1)/float(MAX_SAMPLES-1))])
		return limited
	return values

## Refine intervals in which unrelated filled geometry may sweep across
## another object. This is bounded adaptive sampling, not a claim that an
## arbitrary formula is continuously collision-free.
static func _sample_rectangles(player: RefCounted,owners: Dictionary,at: float) -> Dictionary:
	player.seek(at)
	var result: Dictionary={}
	for shape: Dictionary in _ink(player,owners):result[shape.id]={"rect":shape.rect,"owner":shape.owner}
	return result

static func _sweep_risk(a: Dictionary,b: Dictionary,records: Dictionary) -> float:
	var moving: Array=[]
	for id in a:
		if not b.has(id):continue
		var first: Rect2=a[id].rect
		var last: Rect2=b[id].rect
		var travel:=maxf(first.position.distance_to(last.position),first.end.distance_to(last.end))
		if travel>maxf(2.,minf(first.size.x,first.size.y)*.15):moving.append({"id":id,"sweep":first.merge(last),"travel":travel})
	var score:=0.
	for motion: Dictionary in moving:
		var id: String=motion.id
		for other in a:
			if other==id or not b.has(other) or _related(a[id].owner,a[other].owner,records):continue
			var envelope: Rect2=(a[other].rect as Rect2).merge(b[other].rect)
			if (motion.sweep as Rect2).intersects(envelope):
				score=maxf(score,float(motion.travel)/maxf(2.,minf(envelope.size.x,envelope.size.y)))
	return score

static func _refine_times(player: RefCounted,records: Dictionary,times: Array[float],beat_seconds: float) -> Dictionary:
	var owners:=_owner_map(records)
	var samples: Dictionary={}
	var queue: Array=[]
	for index in times.size():
		samples[times[index]]=_sample_rectangles(player,owners,times[index])
	for index in range(1,times.size()):
		var a:=times[index-1];var b:=times[index]
		# A compiler camera cut or visibility change is not a physical sweep.
		if b-a<.015 or floori(a/beat_seconds)!=floori(b/beat_seconds):continue
		var score:=_sweep_risk(samples[a],samples[b],records)
		if score>.12:queue.append({"a":a,"b":b,"score":score})
	var added:=0
	while not queue.is_empty() and times.size()<MAX_SAMPLES:
		queue.sort_custom(func(a,b):return float(a.score)>float(b.score))
		var interval: Dictionary=queue.pop_front()
		var a: float=interval.a;var b: float=interval.b
		if b-a<.015:continue
		var mid: float=(a+b)*.5
		if samples.has(mid):continue
		samples[mid]=_sample_rectangles(player,owners,mid)
		times.append(mid);added+=1
		for pair in [[a,mid],[mid,b]]:
			var score:=_sweep_risk(samples[pair[0]],samples[pair[1]],records)
			if score>.12 and float(pair[1])-float(pair[0])>=.015:queue.append({"a":pair[0],"b":pair[1],"score":score})
	times.sort()
	return {"times":times,"added":added,"unresolved_intervals":queue.size(),"sample_limit":MAX_SAMPLES}

static func _assign(object: Dictionary,channels: Dictionary,rows: Array,beat_seconds: float,smooth: Dictionary={}) -> void:
	# Keep physical transforms out of these tracks. A cut is preferable to
	# crossing labels or plots during an unsupported interpolated reflow.
	var tracks: Dictionary=object.get_or_add("tracks",{})
	for channel in channels:
		var values: Array=channels[channel]
		object[channel]=float(values[0])
		var keys: Array=[[0.,float(values[0])]]
		for i in range(1,values.size()):
			if is_equal_approx(float(values[i]),float(values[i-1])):continue
			var at:=float(rows[i].first)*beat_seconds
			keys.append([maxf(.00001,at-float(smooth.get(i,.001))),float(values[i-1])])
			keys.append([at,float(values[i])])
		if keys.size()>1:tracks[channel]=keys
	if tracks.is_empty():object.erase("tracks")

static func _sample_window(player: RefCounted,focus: Array,start: float,finish: float,times: Array) -> Dictionary:
	var bounds:=Rect2()
	var selected:=Rect2()
	var found:=false
	var focused:=false
	var visible_ids: Dictionary={}
	var active_graphs: Dictionary={}
	for at in times:
		if at<start-.00001 or at>finish+.00001:continue
		player.seek(float(at))
		for item: Dictionary in player.ordered:
			if item.type in ["camera","group","text","equation","value"] or not _visible(player,item):continue
			if item.type=="graph":active_graphs[item.id]=true;continue
			var box:=_world_bounds(player,item)
			if not box.position.is_finite() or not box.size.is_finite():return _fail("Visible geometry has nonfinite bounds.")
			if not box.has_area():box=box.grow(2.)
			bounds=box if not found else bounds.merge(box);found=true
			visible_ids[item.id]=true
			if focus.any(func(id):return _descendant(player,str(item.id),str(id))):
				selected=box if not focused else selected.merge(box);focused=true
	return {"ok":true,"bounds":bounds,"found":found,"selected":selected,"focused":focused,"visible":visible_ids.keys(),"graphs":active_graphs.keys()}

const ANNOTATION_ART_BOTTOM:=410.

static func frame(scene: Dictionary,art: Dictionary,graph_ids: Array,beats: Array,records: Dictionary,has_annotations: bool,beat_seconds: float,spatial_ids: Array=[],automatic_native_views: Array=[],graph_planes: Dictionary={}) -> Dictionary:
	var player:=Player.new()
	if not player.load_scene(scene):
		var invalid:=Document.compile(scene)
		# Preserve structured validation evidence instead of misreporting
		# invalid input as a geometry/layout problem.
		return {"ok":false,"error":str(invalid.get("error","Cannot evaluate the scene.")),"phase":"structure","issues":invalid.get("issues",[])}
	var times:=_times(player,beats,beat_seconds)
	var by_id: Dictionary={}
	for item: Dictionary in scene.objects:by_id[item.id]=item
	var spatial_views: Dictionary={}
	for id in spatial_ids:
		var fitted:=SpatialLayout.fit(player,str(id),beats,records,beat_seconds,times,id in automatic_native_views)
		if not fitted.ok:return _fail(str(fitted.error))
		by_id[id].spatial.camera=fitted.camera
		spatial_views[id]=fitted.views
	if not spatial_views.is_empty() and not player.load_scene(scene):return _fail("Fitted spatial scene failed canonical validation.")
	var rows: Array=[]
	var bottom:=ANNOTATION_ART_BOTTOM if has_annotations else 480.
	var mask_needed:=false
	var auto_crops: Array=[]
	var connected: bool=scene.objects.any(func(item):return item.has("connection") or item.has("route") or item.has("follow"))
	for i in beats.size():
		var focus: Array=[]
		for name in beats[i].get("focus",[]):
			if records.has(name) and records[name].raw.shape!="graph":focus.append(records[name].id)
		var at:=float(i)*beat_seconds
		var finish:=float(i+1)*beat_seconds-(.002 if i<beats.size()-1 else 0.)
		var sample:=_sample_window(player,focus,at,finish,times)
		if not sample.ok:return sample
		var graph_list: Array=[]
		for graph_id in sample.graphs:
			var plane: String=graph_planes.get(graph_id,graph_id)
			if plane not in graph_list:graph_list.append(plane)
		graph_list.sort()
		var close: bool=beats[i].get("view","auto")=="closeup" and sample.focused and graph_list.is_empty()
		var used: Rect2=sample.selected if close else sample.bounds
		# Local successive views: only isolate a complete independent assembly
		# in a named inspection beat. Never crop a connected demonstration,
		# graph relationship, comparison, or an explicitly requested overview.
		if not close and not connected and graph_list.is_empty() and beats[i].get("view","auto")=="auto" and beats[i].get("intent") in ["name_parts","inspect"]:
			var roots: Array=[]
			for name in beats[i].get("focus",[]):
				var record: Dictionary=records.get(name,{})
				var root: String=str(record.get("root",""))
				if not root.is_empty() and root not in roots:roots.append(root)
			if roots.size()==1 and records.has(roots[0]):
				var root_id: String=records[roots[0]].id
				var selected:=_sample_window(player,[root_id],at,finish,times)
				if selected.ok and selected.focused and selected.selected.has_area() and sample.bounds.has_area():
					var a: Rect2=sample.bounds
					var b: Rect2=selected.selected
					var full_scale:=minf(900./maxf(1.,a.size.x),325./maxf(1.,a.size.y))
					var local_scale:=minf(900./maxf(1.,b.size.x),325./maxf(1.,b.size.y))
					if local_scale>full_scale*1.65 and b.get_area()<a.get_area()*.48:
						focus=[root_id];close=true;used=b
						auto_crops.append({"beat":i+1,"assembly":roots[0],"reason":"Independent inspection enlarged without breaking physical relationships."})
		var region:=Rect2(30.,98.,438. if not graph_list.is_empty() else 900.,bottom-98.)
		var ids: Array=sample.visible.duplicate();ids.sort()
		var focus_key: Array=focus.duplicate() if close else [];focus_key.sort()
		var key: Array=[ids,graph_list,close,focus_key]
		if not rows.is_empty() and rows[-1].key==key:
			if sample.found:rows[-1].bounds=(rows[-1].bounds as Rect2).merge(used)
			rows[-1].last=i
		else:rows.append({"key":key,"first":i,"last":i,"bounds":used,"region":region,"found":sample.found,"graphs":graph_list,"closeup":close})
		mask_needed=mask_needed or close
	if rows.all(func(row):return row.graphs.is_empty() and not row.found):return _fail("No visible teaching subject.")
	var art_channels: Dictionary={"x":[],"y":[],"scale":[]}
	var graph_channels: Dictionary={}
	for id in graph_ids:graph_channels[id]={"x":[],"y":[],"width":[],"height":[]}
	var receipts: Array=[]
	var prior: Array=[0.,0.,1.]
	for row: Dictionary in rows:
		var region: Rect2=row.region
		var bounds: Rect2=row.bounds
		if row.found and bounds.has_area():
			bounds=bounds.grow(18.)
			var gain:=minf(4.,minf(region.size.x/bounds.size.x,region.size.y/bounds.size.y))
			if gain<.12:return _fail("Assembly is too dense for a readable frame; split distinct subjects into sequential views.")
			var position:=region.get_center()-bounds.get_center()*gain
			prior=[position.x,position.y,gain]
		for i in 3:art_channels[["x","y","scale"][i]].append(prior[i])
		for id in graph_ids:
			var graph_region:=Rect2(30.,98.,900.,bottom-98.)
			var index: int=row.graphs.find(graph_planes.get(id,id))
			if row.found:graph_region=Rect2(490.,98.,440.,bottom-98.)
			elif row.graphs.size()>1:graph_region=Rect2(30.+float(maxi(0,index))*460.,98.,440.,bottom-98.)
			for pair in [["x",graph_region.position.x],["y",graph_region.position.y],["width",graph_region.size.x],["height",graph_region.size.y]]:graph_channels[id][pair[0]].append(pair[1])
		receipts.append({"beats":[int(row.first)+1,int(row.last)+1],"region":_rect(region),"world_bounds":_rect(bounds),"scale":prior[2],"graphs":row.graphs,"closeup":row.closeup,"focus_ids":row.key[3],"cut":receipts.size()>0})
	if by_id.has("art"):
		var smooth: Dictionary={}
		# Both endpoints must contain the complete combined geometry envelope
		# within the same allocation. Interpolating uniform scale and translation
		# then preserves that rectangular containment for the whole transition.
		for i in range(1,rows.size()):
			var previous: Dictionary=rows[i-1]
			var current: Dictionary=rows[i]
			if previous.closeup or current.closeup or previous.region!=current.region or previous.graphs!=current.graphs or not previous.found or not current.found:continue
			var united: Rect2=(previous.bounds as Rect2).merge(current.bounds)
			var allowed: Rect2=current.region
			var a:=Transform2D(0.,Vector2.ONE*float(art_channels.scale[i-1]),0.,Vector2(art_channels.x[i-1],art_channels.y[i-1]))
			var b:=Transform2D(0.,Vector2.ONE*float(art_channels.scale[i]),0.,Vector2(art_channels.x[i],art_channels.y[i]))
			if allowed.encloses(a*united) and allowed.encloses(b*united):
				smooth[i]=.22;receipts[i].cut=false;receipts[i].transition_seconds=.22
		_assign(art,art_channels,rows,beat_seconds,smooth)
		if mask_needed:
			# An explicit closeup may crop context, but cannot cover the
			# annotation rail. The screen mask is independent of physical scale.
			var mask: Dictionary={"id":"art_mask","type":"group","clip":[30.,98.,900.,bottom-98.],"presentation_group":true}
			art.parent="art_mask";scene.objects.append(mask)
	for id in graph_ids:_assign(by_id[id],graph_channels[id],rows,beat_seconds)
	return {"ok":true,"samples":times.size(),"views":receipts,"coverage":"Beat boundaries, interior samples and renderer critical times; continuous formula extrema are not proven.","closeup_mask":mask_needed,"spatial_views":spatial_views,"automatic_successive_views":auto_crops}

static func _polygon(player: RefCounted,item: Dictionary) -> PackedVector2Array:
	var bounds: Rect2=player.object_bounds(item)
	var points:=PackedVector2Array()
	if item.type in ["ellipse","circle"]:
		for i in 24:points.append(bounds.get_center()+Vector2.from_angle(TAU*float(i)/24.)*bounds.size*.5)
	elif item.type=="polygon" and player.compiled.paths.has(item.id):
		points=player.path_geometry(str(item.id)).points
	else:points=PackedVector2Array([bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)])
	return (player.object_pose(item).transform as Transform2D)*points

static func _bounds(points: PackedVector2Array) -> Rect2:
	if points.is_empty():return Rect2()
	var box:=Rect2(points[0],Vector2.ZERO)
	for point in points:box=box.expand(point)
	return box

static func _area(points: PackedVector2Array) -> float:
	var result:=0.
	for i in points.size():result+=points[i].cross(points[(i+1)%points.size()])
	return absf(result)*.5

static func _owner_map(records: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for key in records:
		if records[key].has("spatial_part"):continue
		result[records[key].id]=key
	return result

static func _owner(item: Dictionary,player: RefCounted,owners: Dictionary) -> String:
	var id:=str(item.id)
	while not id.is_empty():
		if owners.has(id):return str(owners[id])
		id=str(player.objects.get(id,{}).get("parent",""))
	return ""

static func _related(first: String,second: String,records: Dictionary) -> bool:
	if first==second:return true
	if second in records[first].raw.get("overlap",[]) or first in records[second].raw.get("overlap",[]):return true
	for pair in [[first,second],[second,first]]:
		var cursor: String=pair[0]
		while records.has(cursor) and records[cursor].get("relation","") in ["inside","around","attach"]:
			cursor=str(records[cursor].get("target",""))
			if cursor==pair[1]:return true
	return false

static func _ink(player: RefCounted,owners: Dictionary) -> Array:
	var shapes: Array=[]
	for item: Dictionary in player.ordered:
		if item.type not in SOLIDS or not _visible(player,item):continue
		var owner:=_owner(item,player,owners)
		if owner.is_empty():continue
		var polygon:=_polygon(player,item)
		var rect:=_bounds(polygon)
		if polygon.size()>=3 and rect.has_area():shapes.append({"id":item.id,"owner":owner,"polygon":polygon,"rect":rect})
	return shapes

## A real silhouette intersection check, not a generic bounding-box overlap.
## Physical ancestor containment and explicitly declared contact are allowed.
## Unknown continuous formula paths remain bounded sampled evidence.
static func verify(scene: Dictionary,records: Dictionary,beats: Array,beat_seconds: float,framing: Dictionary) -> Dictionary:
	var player:=Player.new()
	if not player.load_scene(scene):return {"ok":false,"issues":[{"code":"layout_unavailable","message":"The canonical scene could not be sampled."}],"sample_count":0}
	var owners:=_owner_map(records)
	var refined:=_refine_times(player,records,_times(player,beats,beat_seconds),beat_seconds)
	var times: Array=refined.times
	var issues: Array=[]
	var uncertain: Array=[]
	var seen: Dictionary={}
	var native_boxes: Dictionary={}
	var fallback:=Rect2(30.,98.,900.,382.)
	for at in times:
		player.seek(at)
		var shapes:=_ink(player,owners)
		var beat_index:=mini(beats.size()-1,floori(float(at)/beat_seconds))
		var view: Dictionary={}
		for candidate: Dictionary in framing.get("views",[]):
			if beat_index+1>=int(candidate.beats[0]) and beat_index+1<=int(candidate.beats[1]):
				view=candidate;break
		var region: Array=view.get("region",[])
		var allowed:=fallback
		if region.size()==4:allowed=Rect2(float(region[0]),float(region[1]),float(region[2]),float(region[3]))
		allowed=allowed.grow(4.)
		var closeup: bool=view.get("closeup",false)
		var focus: Array=beats[beat_index].get("focus",[])
		var required_roots: Array=view.get("focus_ids",[])
		if closeup:shapes=shapes.filter(func(shape):return allowed.intersects(shape.rect))
		# Every visible rendered primitive, including paths, arrows and
		# particles, is checked against the allocated region. Only unrelated
		# context in an explicit closeup is permitted to leave that region.
		for object: Dictionary in player.ordered:
			if object.type in ["camera","group","text","equation","value","graph"] or not _visible(player,object):continue
			var owner:=_owner(object,player,owners)
			if owner.is_empty():continue
			if closeup and not required_roots.any(func(id):return _descendant(player,str(object.id),str(id))):continue
			var bounds:=_world_bounds(player,object)
			if allowed.encloses(bounds):continue
			var key: String="clip:"+str(object.id)
			if not seen.has(key) and issues.size()<40:
				seen[key]=true;issues.append({"code":"geometry_clipping","field":owner,"time":at,"message":"Visible semantic geometry leaves its allocated artwork region: "+owner})
		# Check the focus inside the *native* projection, not merely the 2D
		# viewport rectangle. Exact nearer opaque box silhouettes are
		# distinguishable from uncertain projected bounds of curved meshes.
		var projections: Dictionary={}
		for name in focus:
			var record: Dictionary=records.get(name,{})
			if not record.has("spatial_part"):continue
			var panel: String=record.body_id
			if not projections.has(panel):projections[panel]=SpatialLayout.projected(player,panel,native_boxes.get_or_add(panel,{}))
			var evidence:=SpatialLayout.focus_evidence(projections[panel],record.spatial_part)
			var status: String=evidence.status
			var key: String="native:"+str(name)+":"+status
			if status in ["hidden","outside","occluded","clipped"] and not seen.has(key) and issues.size()<40:
				seen[key]=true;issues.append({"code":"native_focus_"+status,"field":name,"time":at,"evidence":evidence,"message":"Native focused part "+str(name)+" is "+status+" in its sampled teaching view."})
			elif not evidence.get("possible_occluders",[]).is_empty() and uncertain.size()<24 and not seen.has("possible:"+str(name)):
				seen["possible:"+str(name)]=true;uncertain.append({"field":name,"time":at,"evidence":evidence,"limitation":"Projected mesh bounds suggest possible obstruction; actual surface visibility needs rendered inspection."})
		shapes.sort_custom(func(a,b):return (a.rect as Rect2).position.x<(b.rect as Rect2).position.x)
		for i in shapes.size():
			var a: Dictionary=shapes[i]
			for j in range(i+1,shapes.size()):
				var b: Dictionary=shapes[j]
				if float(b.rect.position.x)>=float(a.rect.end.x):break
				if _related(a.owner,b.owner,records) or not (a.rect as Rect2).intersects(b.rect):continue
				var overlap:=0.
				for polygon in Geometry2D.intersect_polygons(a.polygon,b.polygon):overlap+=_area(polygon)
				var tolerance:=maxf(6.,minf(_area(a.polygon),_area(b.polygon))*.015)
				if overlap<=tolerance:continue
				var pair: Array=[a.owner,b.owner];pair.sort()
				var key: String="overlap:"+str(pair)
				if seen.has(key) or issues.size()>=40:continue
				seen[key]=true;issues.append({"code":"unintended_overlap","field":pair,"time":at,"overlap_pixels":overlap,"message":"Unrelated visible solid silhouettes overlap: "+str(pair)+". Declare intentional contact only if it is actually required."})
	if int(refined.unresolved_intervals)>0:
		issues.append({"code":"swept_coverage_limit","field":"motion","message":"Potential swept intersections exceeded the bounded adaptive sampling budget; simplify or split simultaneous motion.","unresolved_intervals":refined.unresolved_intervals})
	return {"ok":issues.is_empty(),"issues":issues,"sample_count":times.size(),"adaptive_samples":refined.added,"unresolved_intervals":refined.unresolved_intervals,"native_uncertain_occlusions":uncertain,"coverage":"Silhouette intersections at bounded keyframe, event, simulation phase and adaptive swept-risk samples. Native focus uses sampled projected bounds and exact fully covering opaque-box silhouettes; arbitrary mesh occlusion and continuous collision freedom are not proven."}

## Route a thin leader into the reserved annotation strip. Try target faces
## and straight/orthogonal routes against visible unrelated silhouettes.
## Keep the label if no unobstructed route is available; its target remains
## explicitly recorded and focused by the teaching beat.
static func route_callouts(scene: Dictionary,annotations: Array,records: Dictionary) -> Dictionary:
	if annotations.is_empty():return {"routed":0,"unrouted":[]}
	var player:=Player.new()
	if not player.load_scene(scene):return {"routed":0,"unrouted":annotations.map(func(a):return a.target)}
	var owners:=_owner_map(records)
	var rails: Array=[]
	var rail: Dictionary={"id":"ann_rail0","type":"group","sockets":{}}
	rails.append(rail)
	var result: Dictionary={"routed":0,"unrouted":[]}
	var additions: Array=[]
	var native_boxes: Dictionary={}
	var previous_routes: Array=[]
	for annotation: Dictionary in annotations:
		var target: Dictionary=records.get(annotation.target,{})
		var id: String=str(target.get("id",""))
		var is_native: bool=target.has("spatial_part")
		var is_route: bool=player.objects.has(id) and player.objects[id].type=="path" and player.objects[id].has("connection")
		if not is_native and not player.objects.has(id):
			result.unrouted.append(annotation.target);continue
		# A radial or row repetition's group origin is not the actual glyph.
		# Give the first visible leaf its own named attachment sockets.
		if not is_native and (target.get("offsets",[]).size()>1 or target.get("offsets",[]).any(func(offset):return offset is Vector2 and offset.length_squared()>.0001)) and player.objects.has(target.body_id):
			var leaf: Dictionary=player.objects[target.body_id]
			var bounds: Rect2=player.object_bounds(leaf)
			var sockets: Dictionary={}
			for side in ["bottom","left","right","top"]:
				var p:=_face(bounds,side);sockets[side]=[p.x,p.y]
			leaf.sockets=sockets
			for raw: Dictionary in scene.objects:
				if raw.id==leaf.id:raw.sockets=sockets.duplicate(true);break
			id=leaf.id
		if not is_native and not is_route and not player.objects[id].get("sockets",{}).has("bottom"):
			result.unrouted.append(annotation.target);continue
		var samples: Array=[]
		var blocked_native:=false
		for fraction in [0.,.25,.5,.75,1.]:
			player.seek(lerpf(float(annotation.start),float(annotation.end),float(fraction)))
			var obstacles: Array=[]
			for shape: Dictionary in _ink(player,owners):
				if is_native and shape.id==target.body_id:continue
				if not _related(str(annotation.target),str(shape.owner),records):obstacles.append(shape.rect)
			var points: Dictionary={}
			if is_native:
				var panel: String=target.body_id
				var projection:=SpatialLayout.projected(player,panel,native_boxes.get_or_add(panel,{}))
				var bounds:=SpatialLayout.target_bounds(projection,target.spatial_part)
				if not bounds.has_area():
					blocked_native=true;break
				for side in ["bottom","left","right","top"]:points[side]=_face(bounds,side)
				for part in projection.nodes:
					if SpatialLayout.target_mesh(str(part),[target.spatial_part],projection.native):continue
					var other: Dictionary=projection.nodes[part]
					if other.opaque:obstacles.append((other.rect as Rect2).intersection(projection.viewport))
			elif is_route:
				var route: Dictionary=player.objects[id]
				var pose: Dictionary=player.object_pose(route)
				if not player.visible_at_time(route) or float(pose.alpha)<.15:blocked_native=true;break
				var path_geometry: Dictionary=player.path_geometry(id)
				var points_on_route: PackedVector2Array=path_geometry.points
				if points_on_route.size()<2:blocked_native=true;break
				var middle: Dictionary=preload("res://scripts/procedural_animation/motion_math.gd").path_sample(path_geometry,.5)
				for side in ["bottom","left","right","top"]:points[side]=(pose.transform as Transform2D)*middle.position
			else:
				var leaf: Dictionary=player.objects[id]
				var pose: Dictionary=player.object_pose(leaf)
				if not player.visible_at_time(leaf) or float(pose.alpha)<.15:
					blocked_native=true;break
				for side in ["bottom","left","right","top"]:points[side]=player.socket_world(id,side)
			# Reuse the actual stroke geometry, including wires and arrowheads,
			# rather than treating their entire bounding box as occupied ink.
			var ink:=InkLayout.sample(player,Transform2D.IDENTITY,Rect2(0.,76.,960.,427.))
			var strokes: Array=[]
			for shape: Dictionary in ink.shapes:
				if shape.kind not in ["stroke","arrow","graph_curve"]:continue
				if shape.id==id or (not is_native and _descendant(player,str(shape.id),id)):continue
				strokes.append(shape)
			for prior: Dictionary in previous_routes:
				if is_equal_approx(float(prior.start),float(annotation.start)):
					for segment in prior.paths[samples.size()]:strokes.append(segment)
			samples.append({"points":points,"obstacles":obstacles,"strokes":strokes})
		if blocked_native:
			result.unrouted.append(annotation.target);continue
		var best: Dictionary={}
		var best_cost:=INF
		var end: Vector2=annotation.endpoint
		for side in ["bottom","left","right","top"]:
			for route in ["straight","vertical_first","horizontal_first"]:
				var cost:=0.
				var clear:=true
				for sample: Dictionary in samples:
					var start: Vector2=sample.points[side]
					var bend:=Vector2(start.x,end.y) if route=="vertical_first" else Vector2(end.x,start.y)
					var path: Array=[start,end] if route=="straight" else [start,bend,end]
					for i in range(1,path.size()):
						var a: Vector2=path[i-1];var b: Vector2=path[i]
						if not Rect2(3.,79.,954.,421.).has_point(a) or not Rect2(3.,79.,954.,421.).has_point(b):clear=false;break
						cost+=a.distance_to(b)
						for stroke: Dictionary in sample.strokes:
							var segment_bounds:=Rect2(a,Vector2.ZERO).expand(b).grow(2.)
							if not segment_bounds.intersects(stroke.rect):continue
							var polygon: PackedVector2Array=stroke.polygon
							if polygon.size()<3:continue
							if Geometry2D.is_point_in_polygon(a,polygon) or Geometry2D.is_point_in_polygon(b,polygon):
								clear=false;break
							for k in polygon.size():
								if Geometry2D.segment_intersects_segment(a,b,polygon[k],polygon[(k+1)%polygon.size()])!=null:
									clear=false;break
							if not clear:break
						if not clear:break
						for obstacle: Rect2 in sample.obstacles:
							var box:=obstacle.grow(4.)
							if box.has_point(a) or box.has_point(b):clear=false;break
							var corners: Array=[box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]
							for j in 4:
								if Geometry2D.segment_intersects_segment(a,b,corners[j],corners[(j+1)%4])!=null:clear=false;break
							if not clear:break
						if not clear:break
					if not clear:break
				if clear and cost<best_cost:best={"side":side,"route":route};best_cost=cost
		if best.is_empty() or scene.objects.size()+additions.size()+rails.size()+2>Document.OBJECTS_V2:
			result.unrouted.append(annotation.target);continue
		var paths: Array=[]
		var frames: Array=[]
		for index in samples.size():
			var start: Vector2=samples[index].points[best.side]
			var bend:=Vector2(start.x,end.y) if best.route=="vertical_first" else Vector2(end.x,start.y)
			var path: Array=[start,end] if best.route=="straight" else [start,bend,end]
			var segments: Array=[]
			for k in range(1,path.size()):
				var a: Vector2=path[k-1];var b: Vector2=path[k]
				var normal: Vector2=(b-a).normalized().orthogonal()*2.
				segments.append({"rect":Rect2(a,Vector2.ZERO).expand(b).grow(2.),"polygon":PackedVector2Array([a+normal,b+normal,b-normal,a-normal])})
			paths.append(segments)
			var points: Array=path.map(func(p):return [p.x,p.y])
			frames.append([lerpf(float(annotation.start),float(annotation.end),float(index)/float(samples.size()-1)),points])
		var leader: Dictionary={"id":"leader"+str(additions.size()),"type":"path","stroke":1.5,"color":annotation.color,"layer":26,"start":annotation.start,"end":annotation.end}
		if is_native or is_route:
			# Fixed screen-space label with a sampled native part projection or live route midpoint.
			# Morphing this short path is independent of physical motion.
			leader.points=frames[0][1];leader.tracks={"points":frames};leader.easing="linear"
			if is_native:result.native_routed=int(result.get("native_routed",0))+1
			else:result.route_routed=int(result.get("route_routed",0))+1
		else:
			var slot: String="s"+str(roundi(end.x))
			if not rail.sockets.has(slot) and rail.sockets.size()>=12:
				rail={"id":"ann_rail"+str(rails.size()),"type":"group","sockets":{}}
				rails.append(rail)
			rail.sockets[slot]=[end.x,end.y]
			leader.connection={"from":{"object":id,"socket":best.side},"to":{"object":rail.id,"socket":slot},"route":best.route}
		additions.append(leader)
		previous_routes.append({"start":annotation.start,"paths":paths})
		result.routed+=1
	if not additions.is_empty():
		for root in rails:
			if not root.sockets.is_empty():scene.objects.append(root)
		scene.objects.append_array(additions)
	return result


static func _face(rect: Rect2,side: String) -> Vector2:
	var p:=rect.get_center()
	match side:
		"bottom":p.y=rect.end.y
		"top":p.y=rect.position.y
		"left":p.x=rect.position.x
		"right":p.x=rect.end.x
	return p
