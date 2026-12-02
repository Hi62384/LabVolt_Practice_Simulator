extends RefCounted
## Furniture anchors derive from the single registry room, never duplicate room IDs.
const CLASSROOM_BOARD_SIZE:=Vector2(5.7,2.55)
# A shoulder-height teaching surface, rather than a high projector screen.
# The physical board and ink share this anchor; their proportions do not change.
const CLASSROOM_BOARD_HEIGHT:=1.82

static func whiteboard_position(room: Dictionary) -> Vector3:
	var center:=point(room.get("center",room.get("anchor",Vector3.ZERO)))
	var size:=point(room.get("size",[20.,4.,12.]))
	var normal:=whiteboard_normal(room)
	return center+Vector3(0,CLASSROOM_BOARD_HEIGHT,normal.z*(-size.z*.5+.30))

static func whiteboard_normal(room: Dictionary) -> Vector3:
	# AC racks occupy the low-Z wall; DC benches occupy the high-Z wall.
	# Mount each teaching surface at the opposite, accessible end of its lab.
	return Vector3.FORWARD if str(room.get("id",""))=="ac_lab" else Vector3.BACK
static func point(value: Variant) -> Vector3:
	if value is Vector3:return value
	if value is Array and value.size()>=3:return Vector3(float(value[0]),float(value[1]),float(value[2]))
	return Vector3.ZERO

static func desks(room: Dictionary) -> Array:
	var center := point(room.get("center",room.get("anchor",Vector3.ZERO)))
	var result: Array=[]
	for row in range(2):
		for column in range(4):result.append(center+Vector3(-3.6+2.4*column,.895,-1.0-2.5*row))
	return result

static func teacher(room: Dictionary) -> Vector3:
	return point(room.get("center",room.get("anchor",Vector3.ZERO)))+Vector3(0,0,3.5)

static func recycling(room: Dictionary) -> Vector3:
	var center := point(room.get("center", room.get("anchor", Vector3.ZERO)))
	var low := point(room.get("bounds_min", center - Vector3(10, 0, 6)))
	return Vector3(center.x + 6.8, center.y, low.z + .58)
