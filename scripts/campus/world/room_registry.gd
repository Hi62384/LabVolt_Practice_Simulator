extends RefCounted
## Single immutable source for signs, navigation, schedules and room slips.
const DATA_PATH := "res://assets/campus/world/room_registry.json"
var data: Dictionary
var rooms: Dictionary = {}

func _init() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	for room in data.rooms:
		rooms[str(room.id)] = room

static func vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))

func get_room(id: String) -> Dictionary:
	return rooms.get(id, {}).duplicate(true)

func course_room(course: String, kind: String) -> Dictionary:
	return get_room(str(data.course_rooms.get(course, {}).get(kind, "")))

func search(query: String) -> Array:
	var result: Array = []
	var key := query.strip_edges().to_lower()
	for room in rooms.values():
		if key.is_empty() or (str(room.number)+" "+str(room.title)+" "+str(room.kind)).to_lower().contains(key):
			result.append(room.duplicate(true))
	result.sort_custom(func(a: Dictionary,b: Dictionary): return str(a.number)<str(b.number))
	return result

func locate(point: Vector3) -> String:
	for room in rooms.values():
		var low := vector(room.bounds_min)
		var high := vector(room.bounds_max)
		if point.x>low.x and point.x<high.x and point.z>low.z and point.z<high.z and point.y>=low.y-.3 and point.y<high.y:
			return str(room.id)
	if in_plaza_circulation(point): return "hall_plaza"
	if point.z < -14.0: return "exterior"
	if point.z < -4.0: return "lobby"
	if point.z>=50.0 and point.z<=62.0 and point.x<13.0 and point.x>=10.0: return "stairs"
	return "hall_f1" if point.y>=4.5 else "hall_f0"

func anchor(id: String) -> Transform3D:
	if not rooms.has(id): return Transform3D.IDENTITY
	return Transform3D(Basis.IDENTITY,vector(rooms[id].anchor))

func room_slip(id: String) -> Dictionary:
	var room := get_room(id)
	if room.is_empty(): return {}
	var directions := "From the entrance follow the main corridor. "+("Use the north stairs or elevator to floor 2. " if int(room.floor)==1 else "Stay on floor 1. ")+"Follow signs for "+str(room.number)+"."
	if room.get("plaza", false): directions="On floor 1, turn east at the signed Campus Plaza passage between M102 and M104. Follow the plaza storefront signs to "+str(room.number)+"."
	return {"room_id":id,"room_number":room.number,"building":room.building,"floor":room.floor,"name":room.title,"directions":directions,"door":room.door.duplicate()}

## Walkable waypoint route, including real stair landings rather than straight-line through floors.
func route(from_id: String, to_id: String) -> PackedVector3Array:
	if not rooms.has(to_id): return PackedVector3Array()
	var goal: Dictionary=rooms[to_id]
	if _uses_plaza(from_id, to_id):
		var origin := vector(rooms[from_id].anchor) if rooms.has(from_id) else vector(data.entrance)
		if from_id=="hall_plaza": origin=Vector3(38,0,11.5)
		elif from_id=="hall_f1": origin=Vector3(14.5,5,49)
		elif from_id=="stairs": origin=Vector3(11.5,2.5,56)
		return _route_plaza(origin, from_id, to_id)
	var source: Dictionary=rooms.get(from_id,{"anchor":data.entrance,"approach":[13,0,-9],"floor":0})
	if from_id=="hall_f1": source={"anchor":[14.5,5,49],"approach":[14.5,5,49],"floor":1}
	var points := PackedVector3Array([vector(source.anchor),vector(source.approach)])
	if int(source.floor)!=int(goal.floor):
		var stair_points := [Vector3(11.5,0,49),Vector3(11.5,0,50),Vector3(11.5,5,62),Vector3(11.5,5,63),Vector3(14.5,5,64),Vector3(14.5,5,49)]
		if int(source.floor)==1: stair_points.reverse()
		for point in stair_points: points.append(point)
	points.append(Vector3(14.5,float(goal.floor)*5,float(goal.approach[2])))
	points.append(vector(goal.approach))
	points.append(vector(goal.door))
	points.append(vector(goal.anchor))
	return points

## Academic adapter derives every field from the same room record.
## The academic world owns actual desk/chair creation at these suggested slots.
func lecture_rooms() -> Array[String]:
	var result: Array[String]=[]
	for id in rooms:
		if rooms[id].kind=="lecture":result.append(id)
	result.sort_custom(func(a: String,b: String):return str(rooms[a].number)<str(rooms[b].number))
	return result

func activity_room(course_id: String, kind: String, lecture_room := "") -> Dictionary:
	if kind=="lecture" and not lecture_room.is_empty() and get_room(lecture_room).get("kind","")!="lecture":return {}
	var room := get_room(lecture_room) if kind=="lecture" and not lecture_room.is_empty() else course_room(course_id,kind)
	if room.is_empty(): return {}
	var center := vector(room.center)
	var desks: Array[Vector3]=[]
	var seats: Array[Vector3]=[]
	for z in [-2.0,2.0]:
		for x in [-6.0,-2.0,2.0,6.0]:
			desks.append(center+Vector3(x,.8,z))
			seats.append(center+Vector3(x,0,z+1))
	var benches: Array[Vector3]=[]
	if kind=="lab":
		desks.clear()
		seats.clear()
		if str(room.id)=="dc_lab":
			for values in data.composition.dc_bench_centers:
				var bench := vector(values)
				benches.append(bench)
				desks.append(bench+Vector3(1.65,.895,-.4))
		else:
			for x in [-6.,0.,6.]: benches.append(Vector3(x,0,-2.9))
			for z in [1.5,6.]:
				for x in [-6.5,6.5]: desks.append(Vector3(x,.895,z))
	var result := room_slip(str(room.id))
	result.merge({"id":room.id,"number":room.number,"name":room.title,"teacher_position":center+Vector3(0,0,-float(room.size[2])/2+2),"entrance":vector(data.entrance),"desks":desks,"seats":seats,"benches":benches})
	return result

func room_contains(id: String, point: Vector3) -> bool:
	return rooms.has(id) and locate(point)==id

func directory() -> Array:
	return search("")

func entrance() -> Vector3:
	return vector(data.entrance)

func route_from_position(point: Vector3, to_id: String) -> PackedVector3Array:
	# Hall/stair location IDs are valid sources, never room destinations.
	if not rooms.has(to_id): return PackedVector3Array()
	var current := locate(point)
	if _uses_plaza(current, to_id): return _route_plaza(point, current, to_id)
	var path := route(current,to_id)
	if current==to_id: return PackedVector3Array([point,vector(rooms[to_id].anchor)])
	if current=="stairs" and rooms.has(to_id):
		var target: Dictionary=rooms[to_id]
		var waypoints := PackedVector3Array([point])
		if int(target.floor)==1:
			waypoints.append(Vector3(11.5,5,62))
			waypoints.append(Vector3(11.5,5,63))
			waypoints.append(Vector3(14.5,5,64))
		else:
			waypoints.append(Vector3(11.5,0,50))
			waypoints.append(Vector3(11.5,0,49))
		waypoints.append(Vector3(14.5,float(target.floor)*5,float(target.approach[2])))
		waypoints.append(vector(target.approach))
		waypoints.append(vector(target.door))
		waypoints.append(vector(target.anchor))
		return waypoints
	if path.is_empty(): return path
	path[0]=point
	if not rooms.has(current):
		path[1]=Vector3(14.5,5.0 if point.y>=4.5 else 0.0,point.z)
		# Unknown hall locations still need the proper floor for the staircase route.
		var goal := get_room(to_id)
		if point.y>=4.5 and int(goal.floor)==1:
			return PackedVector3Array([point,path[1],Vector3(14.5,5.0,float(goal.approach[2])),vector(goal.approach),vector(goal.door),vector(goal.anchor)])
		if point.y>=4.5 and int(goal.floor)==0:
			return PackedVector3Array([point,path[1],Vector3(14.5,5,49),Vector3(14.5,5,64),Vector3(11.5,5,63),Vector3(11.5,5,62),Vector3(11.5,0,50),Vector3(11.5,0,49),Vector3(14.5,0,float(goal.approach[2])),vector(goal.approach),vector(goal.door),vector(goal.anchor)])
	return path

## The plaza is a ground-only union of the branch passage, concourse and rooms.
func _inside_plaza_rect(point: Vector3, low: Array, high: Array, padding := 0.0) -> bool:
	return point.y >= -.3 and point.y < 4.5 and point.x >= float(low[0])-padding and point.x <= float(high[0])+padding and point.z >= float(low[2])-padding and point.z <= float(high[2])+padding

func in_plaza_circulation(point: Vector3, padding := 0.0) -> bool:
	var plaza: Dictionary = data.plaza
	return _inside_plaza_rect(point, plaza.connector_min, plaza.connector_max, padding) or _inside_plaza_rect(point, plaza.concourse_min, plaza.concourse_max, padding) or _inside_plaza_rect(point, plaza.annex_min, plaza.annex_max, padding) or _inside_plaza_rect(point, plaza.gallery_min, plaza.gallery_max, padding)

func is_plaza_position(point: Vector3, padding := 0.0) -> bool:
	if in_plaza_circulation(point, padding): return true
	for room in rooms.values():
		if room.get("plaza", false) and _inside_plaza_rect(point, room.bounds_min, room.bounds_max, padding): return true
	return false

func _uses_plaza(from_id: String, to_id: String) -> bool:
	return from_id=="hall_plaza" or rooms.get(from_id, {}).get("plaza", false) or rooms[to_id].get("plaza", false)

func _route_plaza(origin: Vector3, from_id: String, to_id: String) -> PackedVector3Array:
	var target: Dictionary = rooms[to_id]
	if from_id == to_id: return PackedVector3Array([origin, vector(target.anchor)])
	var source: Dictionary = rooms.get(from_id, {})
	var source_in_plaza: bool = from_id=="hall_plaza" or source.get("plaza", false)
	var target_in_plaza: bool = target.get("plaza", false)
	var junction := vector(data.plaza.junction)
	var spine_z := float(data.plaza.spine_z)
	var entrance := Vector3(38,0,spine_z)
	var points := PackedVector3Array([origin])
	var annex_junction := vector(data.plaza.annex_junction)
	if from_id=="hall_plaza" and target.get("annex",false) and _inside_plaza_rect(origin,data.plaza.annex_min,data.plaza.annex_max):
		return PackedVector3Array([origin,Vector3(origin.x,0,annex_junction.z),vector(target.approach),vector(target.door),vector(target.anchor)])
	if not source.is_empty():
		points.append(vector(source.door))
		points.append(vector(source.approach))
	if source_in_plaza:
		var last: Vector3 = points[points.size()-1]
		if from_id=="hall_plaza" and _inside_plaza_rect(last,data.plaza.gallery_min,data.plaza.gallery_max):
			var exit := vector(data.plaza.gallery_exit)
			points.append(Vector3(exit.x,0,last.z))
			points.append(exit)
			points.append(Vector3(63,0,exit.z))
			points.append(Vector3(63,0,spine_z))
		elif source.get("annex",false) or (from_id=="hall_plaza" and _inside_plaza_rect(last,data.plaza.annex_min,data.plaza.annex_max)):
			points.append(Vector3(last.x,0,annex_junction.z))
			points.append(annex_junction)
			points.append(Vector3(annex_junction.x,0,spine_z))
		elif last.x < 36:
			points.append(Vector3(last.x,0,spine_z))
			points.append(entrance)
		else:
			# The shop centre-lines and east aisle are kept free of decor.
			var aisle := 38.0
			for candidate in [41.0,51.0,61.0,63.0]:
				if absf(last.x-candidate)<absf(last.x-aisle): aisle=candidate
			points.append(Vector3(aisle,0,last.z))
			points.append(Vector3(aisle,0,spine_z))
	else:
		if from_id=="stairs":
			points.append(Vector3(11.5,0,50))
			points.append(Vector3(11.5,0,49))
		elif origin.y>=4.5:
			points.append(Vector3(14.5,5,49))
			points.append(Vector3(14.5,5,64))
			points.append(Vector3(11.5,5,63))
			points.append(Vector3(11.5,5,62))
			points.append(Vector3(11.5,0,50))
			points.append(Vector3(11.5,0,49))
		# Align with the existing corridor before taking the ninety-degree turn.
		# In particular, a courtyard origin may be far to either side.
		var last: Vector3=points[points.size()-1]
		points.append(Vector3(junction.x,0,last.z))
		points.append(junction)
		points.append(entrance)
	if target_in_plaza:
		var approach := vector(target.approach)
		if target.get("annex",false):
			points.append(Vector3(annex_junction.x,0,spine_z))
			points.append(annex_junction)
		else:
			points.append(Vector3(approach.x,0,spine_z))
		points.append(approach)
		points.append(vector(target.door))
		points.append(vector(target.anchor))
	else:
		points.append(entrance)
		points.append(junction)
		# Continue with the existing main-corridor and stair routing after
		# replacing its default entrance origin with the plaza junction.
		var remaining := route("hall_f0", to_id)
		for i in range(2, remaining.size()): points.append(remaining[i])
	return points
