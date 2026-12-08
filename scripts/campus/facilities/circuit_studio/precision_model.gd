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
const EPS:=0.0000003
const MAX_GROUPS:=64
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
	return {"version":VERSION,"name":title,"parts":[block()],"attachments":[],"groups":[],"controls":{"A":"hold","B":"toggle"},"drive":{"A":"manual","B":"manual"}}

static func center(part: Dictionary) -> Vector3:
	return vector(part.position)

static func dimensions(part: Dictionary) -> Vector3:
	return vector(part.dimensions)

static func orientation(part: Dictionary) -> Basis:
	return Basis.from_euler(vector(part.rotation)*PI/180.0)

static func pose(part: Dictionary) -> Transform3D:
	return Transform3D(orientation(part),center(part))

static func valid_id(id: Variant,prefix: String="part:") -> bool:
	if not id is String or not id.begins_with(prefix) or id.length()!=prefix.length()+24:return false
	for c in id.substr(prefix.length()):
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
static func tolerance(a: Dictionary,b: Dictionary) -> float:
	# Vector3 uses single precision in the standard engine build. Allow a
	# small scale-aware rounding margin without accepting grid-sized gaps.
	var magnitude:=center(a).abs().max(center(b).abs())
	return maxf(EPS,maxf(magnitude.x,maxf(magnitude.y,magnitude.z))*0.0000002)

static func relation(a: Dictionary,b: Dictionary) -> int:
	var eps:=tolerance(a,b)
	var ab:=world_bounds(a).grow(eps)
	if not ab.intersects(world_bounds(b).grow(eps)):return -1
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
		if overlap < -eps:return -1
		if overlap<=eps:touching=true
	return 0 if touching else 1

## Face contacts must have positive area; an isolated edge or corner does not
## anchor two blocks. The two parallel outward faces are stored in local axes.
## Face numbers are 2*axis + (1 for positive, 0 for negative).
static func face_contact(a: Dictionary,b: Dictionary) -> Dictionary:
	if relation(a,b)!=0:return {}
	var eps:=tolerance(a,b)
	var ar:=orientation(a)
	var br:=orientation(b)
	var ah:=dimensions(a)*.5
	var bh:=dimensions(b)*.5
	var offset:=center(b)-center(a)
	for i in 3:
		for j in 3:
			if absf(ar[i].dot(br[j]))<1.0-1e-7:continue
			if absf(absf(offset.dot(ar[i]))-ah[i]-bh[j])>eps:continue
			var area:=true
			for k in 3:
				if k!=i and support(ar,ah,ar[k])+support(br,bh,ar[k])-absf(offset.dot(ar[k]))<=eps:area=false
				if k!=j and support(ar,ah,br[k])+support(br,bh,br[k])-absf(offset.dot(br[k]))<=eps:area=false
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

## JSON round trips numeric fields as floats. Require exact integer values
## rather than Variant type identity; never trust client-supplied face IDs.
static func valid_contacts(raw: Variant,expected: Array) -> bool:
	if not raw is Array or raw.size()!=expected.size():return false
	for i in expected.size():
		var edge: Variant=raw[i]
		var canonical: Dictionary=expected[i]
		if not edge is Dictionary or edge.size()!=4:return false
		for field in ["a","b"]:
			if not edge.get(field) is String or edge[field]!=canonical[field]:return false
		for field in ["a_face","b_face"]:
			var face: Variant=edge.get(field)
			if not (face is float or face is int) or not is_finite(float(face)) or float(face)!=float(canonical[field]):return false
	return true

static func with_contacts(design: Dictionary) -> Dictionary:
	var candidate:=design.duplicate(true)
	candidate.attachments=contacts(candidate.parts)
	return candidate

static func geometry_error(parts: Array,changed: Array=[]) -> String:
	if parts.size()>MAX_PARTS:return "Too many precision components"
	var ids: Dictionary={}
	for part in parts:
		var error:=part_error(part)
		if not error.is_empty():return error
		if ids.has(part.id):return "Duplicate stable component identity"
		ids[part.id]=true
	for i in parts.size():
		for j in range(i+1,parts.size()):
			if not changed.is_empty() and parts[i].id not in changed and parts[j].id not in changed:continue
			if relation(parts[i],parts[j])==1:return "Components intersect"
	return ""

static func validate(design: Variant) -> String:
	if not design is Dictionary or design.size() not in [6,7] or design.get("version")!=VERSION:return "Unsupported precision blueprint version"
	if not design.get("name") is String or design.name.strip_edges().is_empty() or design.name.length()>40:return "Invalid invention name"
	if not design.get("parts") is Array or design.parts.is_empty():return "Add at least one structural component"
	if design.get("controls")!={"A":"hold","B":"toggle"} or design.get("drive")!={"A":"manual","B":"manual"}:return "Precision structural blueprints cannot use legacy control channels"
	var error:=geometry_error(design.parts)
	if not error.is_empty():return error
	if not valid_contacts(design.get("attachments"),contacts(design.parts)):return "Invalid or stale structural attachments"
	if design.size()==7 and not design.has("groups"):return "Unknown blueprint field"
	return group_error(design)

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

static func can_upgrade_legacy(design: Dictionary) -> bool:
	if design.get("version",1)!=1 or design.get("parts",[]).is_empty():return false
	for part in design.parts:
		if not part is Dictionary or part.get("type") not in ["wood_frame","aluminum_frame","plastic_shell"]:return false
	return true

static func from_legacy(design: Dictionary) -> Dictionary:
	if not can_upgrade_legacy(design):return {}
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


## Stable nested hierarchy. Groups never replace leaf identities or world poses.
## An organization group is a selection convenience; a rigid group is moved
## atomically and is required to remain internally face-connected.
static func group_map(design: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for group in design.get("groups",[]):result[group.id]=group
	return result

static func parents(design: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for group in design.get("groups",[]):
		for id in group.members:result[id]=group.id
	return result

static func leaves(design: Dictionary,ids: Array) -> Array:
	var map:=group_map(design)
	var result: Array=[]
	var visited: Dictionary={}
	var queue:=ids.duplicate()
	while not queue.is_empty():
		var id: String=str(queue.pop_back())
		if visited.has(id):continue
		visited[id]=true
		if map.has(id):queue.append_array(map[id].members)
		else:result.append(id)
	result.sort()
	return result

static func expand_rigid(design: Dictionary,ids: Array) -> Array:
	var map:=group_map(design)
	var owner:=parents(design)
	var expanded:=leaves(design,ids)
	var current:=expanded.duplicate()
	for id in current:
		var parent_id: String=str(owner.get(id,""))
		var highest:=""
		var seen: Dictionary={}
		while not parent_id.is_empty() and not seen.has(parent_id) and map.has(parent_id):
			seen[parent_id]=true
			if map[parent_id].kind=="rigid":highest=parent_id
			parent_id=str(owner.get(parent_id,""))
		if not highest.is_empty():
			for member in leaves(design,[highest]):
				if member not in expanded:expanded.append(member)
	expanded.sort()
	return expanded

static func connected_subset(design: Dictionary,ids: Array) -> bool:
	if ids.is_empty():return false
	var visited: Dictionary={ids[0]:true}
	var queue: Array=[ids[0]]
	while not queue.is_empty():
		var id: String=str(queue.pop_back())
		for edge in design.attachments:
			var neighbor: String=str(edge.b) if edge.a==id else str(edge.a) if edge.b==id else ""
			if not neighbor.is_empty() and neighbor in ids and not visited.has(neighbor):
				visited[neighbor]=true
				queue.append(neighbor)
	return visited.size()==ids.size()

static func group_error(design: Dictionary) -> String:
	var groups: Variant=design.get("groups",[])
	if not groups is Array or groups.size()>MAX_GROUPS:return "Invalid assembly hierarchy"
	var known: Dictionary={}
	for part in design.parts:known[part.id]=true
	for group in groups:
		if not group is Dictionary or group.size()!=4 or not valid_id(group.get("id"),"group:"):return "Invalid assembly identity"
		if known.has(group.id):return "Duplicate assembly identity"
		if not group.get("name") is String or group.name.strip_edges().is_empty() or group.name.length()>80:return "Invalid assembly name"
		if group.get("kind") not in ["rigid","organization"] or not group.get("members") is Array or group.members.is_empty() or group.members.size()>MAX_PARTS+MAX_GROUPS:return "Invalid assembly members"
		known[group.id]=true
	var owner: Dictionary={}
	for group in groups:
		for member in group.members:
			if not member is String or not known.has(member) or owner.has(member) or member==group.id:return "Invalid or multiply parented assembly member"
			owner[member]=group.id
	for group in groups:
		var visited: Dictionary={group.id:true}
		var id: String=str(owner.get(group.id,""))
		while not id.is_empty():
			if visited.has(id):return "Cyclic assembly hierarchy"
			visited[id]=true
			id=str(owner.get(id,""))
	for group in groups:
		if group.kind=="rigid":
			var member_ids:=leaves(design,group.members)
			if member_ids.size()<2 or not connected_subset(design,member_ids):return "A rigid join must remain physically connected"
	return ""

static func _new_group_id() -> String:
	return "group:"+Crypto.new().generate_random_bytes(12).hex_encode()

static func _prune_groups(design: Dictionary) -> void:
	# Dissolve broken joins rather than changing the member transforms or
	# silently leaving a disconnected group marked rigid.
	if not design.has("groups"):design.groups=[]
	var changed:=true
	while changed:
		changed=false
		var known: Dictionary={}
		for part in design.parts:known[part.id]=true
		for group in design.groups:known[group.id]=true
		for group in design.groups:
			group.members=group.members.filter(func(id):return known.has(id))
		for group in design.groups.duplicate():
			var dissolve: bool=group.members.is_empty()
			if group.kind=="rigid" and not dissolve:
				var ids:=leaves(design,group.members)
				dissolve=ids.size()<2 or not connected_subset(design,ids)
			if not dissolve:continue
			for parent in design.groups:
				if group.id in parent.members:
					var at: int=parent.members.find(group.id)
					parent.members.remove_at(at)
					for member in group.members:
						parent.members.insert(at,member)
						at+=1
			design.groups.erase(group)
			changed=true

static func grouped(design: Dictionary,ids: Array,kind: String,name: String) -> Dictionary:
	if kind not in ["rigid","organization"] or name.strip_edges().is_empty():return {}
	var chosen:=expand_rigid(design,ids)
	if chosen.size()<2 or (kind=="rigid" and not connected_subset(design,chosen)):return {}
	var result:=design.duplicate(true)
	if not result.has("groups"):result.groups=[]
	var map:=group_map(result)
	var owner:=parents(result)
	var roots: Array=[]
	for leaf in chosen:
		var outer: String=leaf
		var parent: String=str(owner.get(leaf,""))
		while not parent.is_empty():
			var members:=leaves(result,[parent])
			if not members.all(func(id):return id in chosen):break
			outer=parent
			parent=str(owner.get(parent,""))
		if outer not in roots:roots.append(outer)
	# Already exactly one existing group: no redundant wrapper.
	if roots.size()<2:return {}
	for root in roots:
		var previous: String=str(owner.get(root,""))
		if not previous.is_empty():map[previous].members.erase(root)
	result.groups.append({"id":_new_group_id(),"name":name,"kind":kind,"members":roots})
	_prune_groups(result)
	return result if group_error(result).is_empty() else {}

static func separated(design: Dictionary,ids: Array) -> Dictionary:
	var result:=design.duplicate(true)
	if not result.has("groups"):return result
	for id in ids:
		var map:=group_map(result)
		var owner:=parents(result)
		var parent: String=str(owner.get(id,""))
		if map.has(id):
			var group: Dictionary=map[id]
			if not parent.is_empty():
				var members: Array=map[parent].members
				var at:=members.find(id)
				members.remove_at(at)
				for member in group.members:
					members.insert(at,member)
					at+=1
			result.groups.erase(group)
		elif not parent.is_empty():map[parent].members.erase(id)
	_prune_groups(result)
	return result

static func remove_parts(design: Dictionary,ids: Array) -> Dictionary:
	var result:=design.duplicate(true)
	result.parts=result.parts.filter(func(part):return part.id not in ids)
	result=with_contacts(result)
	_prune_groups(result)
	return result

## Copy a frozen snapshot, remapping every component and group identity.
## Internal attachment edges are regenerated from the new geometry.
static func copied(design: Dictionary,ids: Array,offset: Vector3) -> Dictionary:
	var chosen:=leaves(design,ids)
	var result: Dictionary={"parts":[],"groups":[]}
	var remap: Dictionary={}
	for part in design.parts:
		if part.id not in chosen:continue
		var copy: Dictionary=part.duplicate(true)
		copy.id=new_id()
		remap[part.id]=copy.id
		copy.position=encode(center(part)+offset)
		result.parts.append(copy)
	for group in design.get("groups",[]):
		if leaves(design,[group.id]).all(func(id):return id in chosen):
			remap[group.id]=_new_group_id()
	for group in design.get("groups",[]):
		if not remap.has(group.id):continue
		var copy: Dictionary=group.duplicate(true)
		copy.id=remap[group.id]
		copy.members=copy.members.map(func(id):return remap[id])
		result.groups.append(copy)
	return result

## Opens a structural example as a draft; no inventory or saved state changes.
static func demonstration() -> Dictionary:
	var design:=empty("Precision construction demo")
	var base:=block("aluminum",Vector3(0,.005,0),Vector3(.24,.01,.18))
	base.name="10 mm base plate"
	var left:=block("steel",Vector3(-.08,.045,0),Vector3(.025,.07,.04))
	left.name="Upright A"
	var right:=block("steel",Vector3(.08,.045,0),Vector3(.025,.07,.04))
	right.name="Upright B"
	var cap:=block("brass",Vector3(0,.0825,0),Vector3(.20,.005,.05))
	cap.name="5 mm crosspiece"
	var pad:=block("copper",Vector3(0,.086,0),Vector3(.012,.002,.012))
	pad.rotation=[0,35,0]
	pad.name="Rotated copper pad"
	var detail:=block("rubber",Vector3(0,.0885,0),Vector3(.003,.003,.003))
	detail.rotation=[0,35,0]
	detail.name="3 mm detail"
	design.parts=[base,left,right,cap,pad,detail]
	design=with_contacts(design)
	var joined:=grouped(design,[base.id,left.id,right.id,cap.id],"rigid","Fixture frame")
	return design if joined.is_empty() else joined
