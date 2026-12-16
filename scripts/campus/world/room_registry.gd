extends RefCounted
## Single immutable source for signs, navigation, schedules and room slips.
const DATA_PATH := "res://assets/campus/world/room_registry.json"
const PLAZA_ID := "campus_plaza"
const PLAZA_PASSAGE := "plaza_passage"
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
	if _in_plaza_passage(point): return PLAZA_PASSAGE
	if point.z < -14.0: return "exterior"
	if point.z < -4.0: return "lobby"
	if point.z>=50.0 and point.z<=62.0 and point.x<13.0 and point.x>=10.0: return "stairs"
	return "hall_f1" if point.y>=4.5 else "hall_f0"

func _in_plaza_passage(point: Vector3) -> bool:
	var plaza: Dictionary = rooms[PLAZA_ID]
	var entrance := vector(plaza.door)
	return point.x > 16.0 and point.x <= entrance.x and absf(point.z - entrance.z) < float(plaza.door_width) * .5 and point.y >= -.3 and point.y < 4.0

func plaza_east_edge(z: float) -> float:
	var plaza: Dictionary = rooms[PLAZA_ID]
	var edge := float(plaza.bounds_min[0])
	if z < float(plaza.bounds_min[2]) or z > float(plaza.bounds_max[2]):
		return edge
	edge = float(plaza.bounds_max[0])
	for id in plaza.neighbors:
		var room: Dictionary = rooms.get(id, {})
		if not room.is_empty() and z >= float(room.bounds_min[2]) and z <= float(room.bounds_max[2]):
			edge = maxf(edge, float(room.bounds_max[0]))
	return edge

func _is_plaza_room(room: Dictionary) -> bool:
	return room.get("id", "") == PLAZA_ID or room.get("district", "") == PLAZA_ID

func anchor(id: String) -> Transform3D:
	if not rooms.has(id): return Transform3D.IDENTITY
	return Transform3D(Basis.IDENTITY,vector(rooms[id].anchor))

func room_slip(id: String) -> Dictionary:
	var room := get_room(id)
	if room.is_empty(): return {}
	var directions := "From the entrance follow the main corridor. " + ("Use the north stairs or elevator to floor 2. " if int(room.floor) == 1 else "Stay on floor 1. ") + "Follow signs for " + str(room.number) + "."
	if _is_plaza_room(room):
		directions = "On floor 1, follow the main corridor to the passage between Tim Hortons and Subway."
		if id != PLAZA_ID:
			directions += " Follow the plaza signs for " + str(room.title) + "."
	return {"room_id":id,"room_number":room.number,"building":room.building,"floor":room.floor,"name":room.title,"directions":directions,"door":room.door.duplicate()}

## Walkable waypoint route, including real stair landings rather than straight-line through floors.
func route(from_id: String, to_id: String) -> PackedVector3Array:
	if not rooms.has(to_id): return PackedVector3Array()
	var source: Dictionary = rooms.get(from_id, {"anchor":data.entrance,"approach":data.lobby,"floor":0})
	if from_id == "hall_f1": source = {"anchor":[14.5,5,49],"approach":[14.5,5,49],"floor":1}
	return _route(source, rooms[to_id], vector(source.anchor))

func _route(source: Dictionary, goal: Dictionary, start: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array([start])
	var plaza: Dictionary = rooms[PLAZA_ID]
	var plaza_anchor := vector(plaza.anchor)
	var source_in_plaza := _is_plaza_room(source)
	var goal_in_plaza := _is_plaza_room(goal)
	if source_in_plaza:
		if source.id != PLAZA_ID:
			points.append(vector(source.door))
			points.append(vector(source.approach))
		elif start.x >= float(plaza.door[0]):
			points.append(Vector3(plaza_anchor.x, 0, start.z))
		elif goal_in_plaza:
			points.append(Vector3(start.x, 0, plaza_anchor.z))
			points.append(plaza_anchor)
		if not goal_in_plaza:
			if start.x >= float(plaza.door[0]) or source.id != PLAZA_ID:
				points.append(plaza_anchor)
				points.append(vector(plaza.door))
			else:
				points.append(Vector3(start.x, 0, plaza_anchor.z))
			points.append(vector(plaza.approach))
	else:
		points.append(vector(source.approach))
	if int(source.floor) != int(goal.floor):
		var stair_points := [Vector3(11.5,0,49),Vector3(11.5,0,50),Vector3(11.5,5,62),Vector3(11.5,5,63),Vector3(14.5,5,64),Vector3(14.5,5,49)]
		if int(source.floor) == 1: stair_points.reverse()
		points.append_array(PackedVector3Array(stair_points))
	return _append_room_entrance(points, goal, source_in_plaza)

func _append_room_entrance(points: PackedVector3Array, goal: Dictionary, from_plaza: bool) -> PackedVector3Array:
	if _is_plaza_room(goal):
		var plaza: Dictionary = rooms[PLAZA_ID]
		if not from_plaza:
			points.append(vector(plaza.approach))
			points.append(vector(plaza.door))
			points.append(vector(plaza.anchor))
		if goal.id == PLAZA_ID:
			if from_plaza: points.append(vector(plaza.anchor))
			return points
	else:
		points.append(Vector3(14.5, float(goal.floor) * 5, float(goal.approach[2])))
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
	if not rooms.has(to_id): return PackedVector3Array()
	var current := locate(point)
	var goal: Dictionary = rooms[to_id]
	if current == to_id: return PackedVector3Array([point, vector(goal.anchor)])
	if current == "stairs":
		var waypoints := PackedVector3Array([point])
		if int(goal.floor) == 1:
			waypoints.append_array(PackedVector3Array([Vector3(11.5,5,62), Vector3(11.5,5,63), Vector3(14.5,5,64)]))
		else:
			waypoints.append_array(PackedVector3Array([Vector3(11.5,0,50), Vector3(11.5,0,49), Vector3(14.5,0,49)]))
		return _append_room_entrance(waypoints, goal, false)
	if current == PLAZA_PASSAGE:
		return _route(rooms[PLAZA_ID], goal, point)
	var from_room: Dictionary = rooms.get(current, {})
	if from_room.is_empty():
		var floor_index := 1 if point.y >= 4.5 else 0
		from_room = {"approach": [14.5, floor_index * 5.0, point.z], "floor": floor_index}
	return _route(from_room, goal, point)
