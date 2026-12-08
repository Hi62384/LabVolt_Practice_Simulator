extends RefCounted
## Version 2 structural blueprint primitives. JSON arrays are used deliberately:
## profile persistence and host metadata use JSON, not engine object Variants.
## The legacy model remains a separate contract until each consumer is migrated.
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const VERSION:=2
const MAX_PARTS:=128
const MAX_POSITION:=100.0
const MIN_DIMENSION:=0.0001
const MAX_DIMENSION:=20.0
const EPS:=0.0000001
const AXES: Array[Vector3]=[Vector3.RIGHT,Vector3.UP,Vector3.BACK]

static func encode(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

static func vector(v: Array) -> Vector3:
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

static func valid_vector(value: Variant,minimum: float,maximum: float) -> bool:
	if not value is Array or value.size()!=3:return false
	for item in value:
		if not (item is int or item is float) or not is_finite(float(item)) or float(item)<minimum or float(item)>maximum:return false
	return true

static func new_id() -> String:
	return "part:"+Crypto.new().generate_random_bytes(12).hex_encode()

static func block(material: String="softwood",at: Vector3=Vector3(0,.15,0),size: Vector3=Vector3(.3,.3,.3),id: String="") -> Dictionary:
	return {"id":new_id() if id.is_empty() else id,"type":"structural_block","name":str(Materials.info(material).get("name","Block")),"material":material,"position":encode(at),"rotation":[0.0,0.0,0.0],"dimensions":encode(size)}

static func empty(title: String="New precision invention") -> Dictionary:
	return {"version":VERSION,"name":title,"parts":[block()],"attachments":[],"controls":{"A":"hold","B":"toggle"},"drive":{"A":"manual","B":"manual"}}

static func center(part: Dictionary) -> Vector3:
	return vector(part.position)

static func dimensions(part: Dictionary) -> Vector3:
	return vector(part.dimensions)

static func orientation(part: Dictionary) -> Basis:
	return Basis.from_euler(vector(part.rotation)*PI/180.0)

static func pose(part: Dictionary) -> Transform3D:
	return Transform3D(orientation(part),center(part))

static func valid_id(id: Variant) -> bool:
	if not id is String or not id.begins_with("part:") or id.length()!=29:return false
	for c in id.substr(5):
		if not c in "0123456789abcdef":return false
	return true

static func part_error(part: Variant) -> String:
	if not part is Dictionary:return "Invalid component"
	if part.size()!=7 or part.get("type")!="structural_block" or not valid_id(part.get("id")):return "Invalid precision structural component"
	if not part.get("name") is String or part.name.strip_edges().is_empty() or part.name.length()>80:return "Invalid component name"
	if not part.get("material") is String or not Materials.DATA.has(part.material):return "Unknown structural material"
	if not valid_vector(part.get("position"),-MAX_POSITION,MAX_POSITION):return "Invalid position"
	if not valid_vector(part.get("rotation"),-360.0,360.0):return "Invalid rotation"
	if not valid_vector(part.get("dimensions"),MIN_DIMENSION,MAX_DIMENSION):return "Invalid dimensions"
	var bounds:=world_bounds(part)
	if bounds.position.y < -EPS:return "Component intersects the construction floor"
	var extent:=bounds.position.abs().max(bounds.end.abs())
	if maxf(extent.x,maxf(extent.y,extent.z))>MAX_POSITION:return "Component exceeds construction bounds"
	return ""

static func world_bounds(part: Dictionary) -> AABB:
	return pose(part)*AABB(-dimensions(part)*.5,dimensions(part))

static func support(basis: Basis,half: Vector3,normal: Vector3) -> float:
	return absf(basis.x.dot(normal))*half.x+absf(basis.y.dot(normal))*half.y+absf(basis.z.dot(normal))*half.z

## Separating axis test over all six face normals and nine edge cross products.
## -1: separated, 0: touching within tolerance, 1: positive-volume overlap.
static func relation(a: Dictionary,b: Dictionary) -> int:
	var ab:=world_bounds(a).grow(EPS)
	if not ab.intersects(world_bounds(b).grow(EPS)):return -1
	var ar:=orientation(a)
	var br:=orientation(b)
	var ah:=dimensions(a)*.5
	var bh:=dimensions(b)*.5
	var offset:=center(b)-center(a)
	var axes: Array[Vector3]=[ar.x,ar.y,ar.z,br.x,br.y,br.z]
	for i in 3:
		for j in 3:
			var cross:=ar[i].cross(br[j])
			if cross.length_squared()>1e-12:axes.append(cross.normalized())
	var touching:=false
	for n in axes:
		var overlap:=support(ar,ah,n)+support(br,bh,n)-absf(offset.dot(n))
		if overlap < -EPS:return -1
		if overlap<=EPS:touching=true
	return 0 if touching else 1

## Face contacts must have positive area; an isolated edge or corner does not
## anchor two blocks. The two parallel outward faces are stored in local axes.
## Face numbers are 2*axis + (1 for positive, 0 for negative).
static func face_contact(a: Dictionary,b: Dictionary) -> Dictionary:
	if relation(a,b)!=0:return {}
	var ar:=orientation(a)
	var br:=orientation(b)
	var ah:=dimensions(a)*.5
	var bh:=dimensions(b)*.5
	var offset:=center(b)-center(a)
	for i in 3:
		for j in 3:
			if absf(ar[i].dot(br[j]))<1.0-1e-7:continue
			if absf(absf(offset.dot(ar[i]))-ah[i]-bh[j])>EPS:continue
			var area:=true
			for k in 3:
				if k!=i and support(ar,ah,ar[k])+support(br,bh,ar[k])-absf(offset.dot(ar[k]))<=EPS:area=false
				if k!=j and support(ar,ah,br[k])+support(br,bh,br[k])-absf(offset.dot(br[k]))<=EPS:area=false
			if area:
				return {"a":a.id,"b":b.id,"a_face":2*i+(1 if offset.dot(ar[i])>0 else 0),"b_face":2*j+(1 if offset.dot(br[j])<0 else 0)}
	return {}

static func contacts(parts: Array) -> Array:
	var ordered:=parts.duplicate()
	ordered.sort_custom(func(a,b):return str(a.id)<str(b.id))
	var result: Array=[]
	for i in ordered.size():
		for j in range(i+1,ordered.size()):
			var edge:=face_contact(ordered[i],ordered[j])
			if not edge.is_empty():result.append(edge)
	return result

static func with_contacts(design: Dictionary) -> Dictionary:
	var candidate:=design.duplicate(true)
	candidate.attachments=contacts(candidate.parts)
	return candidate

static func geometry_error(parts: Array) -> String:
	if parts.size()>MAX_PARTS:return "Too many precision components"
	var ids: Dictionary={}
	for part in parts:
		var error:=part_error(part)
		if not error.is_empty():return error
		if ids.has(part.id):return "Duplicate stable component identity"
		ids[part.id]=true
	for i in parts.size():
		for j in range(i+1,parts.size()):
			if relation(parts[i],parts[j])==1:return "Components intersect"
	return ""

static func validate(design: Variant) -> String:
	if not design is Dictionary or design.size()!=6 or design.get("version")!=VERSION:return "Unsupported precision blueprint version"
	if not design.get("name") is String or design.name.strip_edges().is_empty() or design.name.length()>40:return "Invalid invention name"
	if not design.get("parts") is Array or design.parts.is_empty():return "Add at least one structural component"
	if design.get("controls")!={"A":"hold","B":"toggle"} or design.get("drive")!={"A":"manual","B":"manual"}:return "Precision structural blueprints cannot use legacy control channels"
	var error:=geometry_error(design.parts)
	if not error.is_empty():return error
	if not design.get("attachments") is Array or design.attachments!=contacts(design.parts):return "Invalid or stale structural attachments"
	return ""

## Connectivity is relative to the first structural component, not the floor.
## Disconnected drafts can be saved. Fabrication must reject them.
static func unanchored(design: Dictionary) -> Array:
	if design.parts.is_empty():return []
	var visited: Dictionary={design.parts[0].id:true}
	var adjacent: Dictionary={}
	for edge in design.attachments:
		if not adjacent.has(edge.a):adjacent[edge.a]=[]
		if not adjacent.has(edge.b):adjacent[edge.b]=[]
		adjacent[edge.a].append(edge.b)
		adjacent[edge.b].append(edge.a)
	var queue: Array=[design.parts[0].id]
	while not queue.is_empty():
		var id: String=queue.pop_back()
		for neighbor in adjacent.get(id,[]):
			if not visited.has(neighbor):
				visited[neighbor]=true
				queue.append(neighbor)
	var result: Array=[]
	for part in design.parts:
		if not visited.has(part.id):result.append(part.id)
	return result

static func price(design: Dictionary) -> int:
	var total:=0
	for part in design.parts:total+=Materials.price(part.material,dimensions(part))
	return total

## Hit exact oriented boxes in local coordinates, not their broad-phase AABBs.
## Return the visible face normal and component identity. Ignore moved parts.
static func ray_hit(origin: Vector3,direction: Vector3,parts: Array,excluded: Array=[]) -> Dictionary:
	if not origin.is_finite() or not direction.is_finite() or direction.length_squared()<1e-16:return {}
	var nearest:=INF
	var result: Dictionary={}
	for part in parts:
		if part.id in excluded:continue
		var t:=pose(part)
		var inv:=t.affine_inverse()
		var local_origin:=inv*origin
		var local_direction:=inv.basis*direction
		var half:=dimensions(part)*.5
		var hit: Variant=AABB(-half,half*2.0).intersects_ray(local_origin,local_direction)
		if hit==null:continue
		var world: Vector3=t*hit
		var distance:=origin.distance_squared_to(world)
		if distance>=nearest:continue
		var face:=0
		var gap:=INF
		for i in 3:
			var candidate:=absf(absf(hit[i])-half[i])
			if candidate<gap:face=i;gap=candidate
		var normal:=t.basis[face]*(1.0 if hit[face]>=0.0 else -1.0)
		nearest=distance
		result={"id":part.id,"point":world,"normal":normal,"basis":t.basis,"axis":face}
	return result

static func snap_point(point: Vector3,increment: float) -> Vector3:
	if not is_finite(increment) or increment<=0.0:return point
	return point.snapped(Vector3.ONE*increment)

## Surface placement has precedence over grid snapping. New blocks can align
## their local Y to the exposed face; moving blocks preserve their orientation.
static func placement(origin: Vector3,direction: Vector3,prototype: Dictionary,parts: Array,increment: float,excluded: Array=[],align_surface: bool=true) -> Dictionary:
	var candidate:=prototype.duplicate(true)
	var hit:=ray_hit(origin,direction,parts,excluded)
	var n:=Vector3.UP
	var point:=Vector3.ZERO
	var basis:=orientation(candidate)
	if hit.is_empty():
		var floor_hit: Variant=Plane(Vector3.UP,0.0).intersects_ray(origin,direction)
		if floor_hit==null:return {}
		point=snap_point(floor_hit,increment)
		point.y=0.0
	else:
		n=hit.normal
		point=hit.point
		if align_surface:
			var target_basis: Basis=hit.basis
			var tangent: Vector3=target_basis[(int(hit.axis)+1)%3]
			basis=Basis(tangent,n,tangent.cross(n)).orthonormalized()
			candidate.rotation=encode(basis.get_euler()*180.0/PI)
	# Never snap the resulting normal coordinate, even at coarse increments.
	candidate.position=encode(point+n*support(basis,dimensions(candidate)*.5,n))
	return candidate

## Single-face resizing preserves the opposite face in world space. Shift
## resizing preserves the center and doubles the requested outward movement.
static func face_resize(part: Dictionary,axis: int,positive: bool,travel: float,symmetric: bool=false) -> Dictionary:
	if axis<0 or axis>2 or not is_finite(travel):return {}
	var candidate:=part.duplicate(true)
	var size:=dimensions(part)
	var old:=size[axis]
	size[axis]=clampf(old+travel*(2.0 if symmetric else 1.0),MIN_DIMENSION,MAX_DIMENSION)
	if not symmetric:
		var shift:=orientation(part)[axis]*(size[axis]-old)*.5*(1.0 if positive else -1.0)
		candidate.position=encode(center(part)+shift)
	candidate.dimensions=encode(size)
	return candidate

static func from_legacy(design: Dictionary) -> Dictionary:
	# An explicit, lossless geometry conversion for structural-only legacy
	# drafts. Functional legacy blueprints keep their original runtime.
	var result:=empty(str(design.get("name","Precision copy")))
	result.parts=[]
	var mapping: Dictionary={"wood_frame":"softwood","aluminum_frame":"aluminum","plastic_shell":"abs"}
	for part in design.get("parts",[]):
		if not mapping.has(part.get("type","")):return {}
		var converted:=block(mapping[part.type],Vector3(part.x,part.y,part.z)*.3+Vector3.UP*.14,Vector3(.28,.2,.28))
		converted.rotation=[0.0,float(part.get("turns",0))*90.0,0.0]
		result.parts.append(converted)
	return with_contacts(result)
