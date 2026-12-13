extends RefCounted
## Version 2 precision blueprint primitives. JSON arrays are used deliberately:
## profile persistence and host metadata use JSON, not engine object Variants.
## The legacy model remains a separate contract until each consumer is migrated.
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Deform=preload("res://scripts/campus/facilities/circuit_studio/precision_deformation.gd")
const Collision=preload("res://scripts/campus/facilities/circuit_studio/precision_collision_geometry.gd")
const Electrical=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Subparts=preload("res://scripts/campus/facilities/circuit_studio/precision_subparts.gd")
const VERSION:=2
const MAX_PARTS:=1024
const MAX_POSITION:=100.0
const MIN_DIMENSION:=0.0001
const MAX_DIMENSION:=20.0
const EPS:=0.0000003
const MAX_GROUPS:=256
const MAX_BLUEPRINT_BYTES:=1048576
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

static func part_error(part: Variant,definitions: Dictionary={}) -> String:
	if not part is Dictionary:return "Invalid component"
	if not valid_id(part.get("id")):return "Invalid precision component identity"
	for key in part:
		if key not in ["id","type","name","material","position","rotation","dimensions","parameters","submaterials"]:return "Unknown component field"
	if part.size()<7 or not part.get("type") is String:return "Invalid precision component"
	if not part.get("name") is String or part.name.strip_edges().is_empty() or part.name.length()>80:return "Invalid component name"
	if not part.get("material") is String or not Materials.DATA.has(part.material):return "Unknown structural material"
	if not valid_vector(part.get("position"),-MAX_POSITION,MAX_POSITION):return "Invalid position"
	if not valid_vector(part.get("rotation"),-360.0,360.0):return "Invalid rotation"
	if not valid_vector(part.get("dimensions"),MIN_DIMENSION,MAX_DIMENSION):return "Invalid dimensions"
	var bounds:=world_bounds(part)
	if bounds.position.y < -EPS:return "Component intersects the construction floor"
	var extent:=bounds.position.abs().max(bounds.end.abs())
	if maxf(extent.x,maxf(extent.y,extent.z))>MAX_POSITION:return "Component exceeds construction bounds"
	if part.type=="structural_block":
		if part.size()!=7:return "Structural blocks cannot contain functional parameters"
	elif part.type=="electrical":
		if part.has("submaterials"):return "Electrical catalogue parts use their authoritative definitions"
		return Electrical.part_error(part,definitions)
	else:
		return Mechanics.part_error(part)
	return ""

static func world_bounds(part: Dictionary) -> AABB:
	if part.has("deformation"):
		var result:=AABB();var first:=true
		for shape in collision_shapes(part,Transform3D.IDENTITY,false,false):
			var half: Vector3=shape.half
			var bounds:=Transform3D(shape.basis,shape.center)*AABB(-half,half*2.0)
			result=bounds if first else result.merge(bounds);first=false
		return result
	var nominal:=pose(part)*AABB(-dimensions(part)*.5,dimensions(part))
	if part.has("actuator_displacement"):return nominal.merge(physical_bounds(part,pose(part)))
	return nominal

static func support(basis: Basis,half: Vector3,normal: Vector3) -> float:
	return absf(basis.x.dot(normal))*half.x+absf(basis.y.dot(normal))*half.y+absf(basis.z.dot(normal))*half.z

## Separating axis test over all six face normals and nine edge cross products.
## -1: separated, 0: touching within tolerance, 1: positive-volume overlap.
static func tolerance(a: Dictionary,b: Dictionary) -> float:
	# Vector3 uses single precision in the standard engine build. Allow a
	# small scale-aware rounding margin without accepting grid-sized gaps.
	var magnitude:=center(a).abs().max(center(b).abs())
	return maxf(EPS,maxf(magnitude.x,maxf(magnitude.y,magnitude.z))*0.0000002)

## Shape descriptors are convex envelopes; split actuators into their
## casing and exposed shaft. Keep OBBs for rectangular and unknown packages.
static func collision_shapes(part: Dictionary,transform: Transform3D=Transform3D.IDENTITY,use_transform: bool=false,detailed: bool=true) -> Array:
	var t:=transform if use_transform else pose(part)
	var d:=dimensions(part)
	var p: Dictionary=part.get("parameters",{})
	var kind:=str(part.type)
	var result: Array=[]
	if part.has("deformation") and kind=="structural_block":
		if part.deformation.get("mode","")=="solid":
			var points:=Deform.solid_points(d,part.deformation)
			if not detailed:
				var low:=Vector3(INF,INF,INF);var high:=-low
				for point in points:low=low.min(point);high=high.max(point)
				result.append({"center":t*((low+high)*.5),"basis":t.basis,"half":(high-low)*.5,"round":false})
				return result
			for z in Deform.Solid.CELLS:
				for y in Deform.Solid.CELLS:
					for x in Deform.Solid.CELLS:
						var vertices: Array[Vector3]=[]
						for i in Deform.Solid.cell_indices(x,y,z):vertices.append(points[i])
						var hull:=Collision._hull(vertices)
						if hull.is_empty():continue
						hull.center=t*hull.center;hull.basis=t.basis
						result.append(hull)
			return result
		for section in Deform.sections(d,part.deformation):
			var segment: Transform3D=t*section.pose
			result.append({"center":segment.origin,"basis":segment.basis,"half":section.half,"round":false})
		return result
	if (detailed or kind=="solenoid" or kind in Mechanics.CYLINDERS) and Collision.has_detail(part):
		for local in Collision.local_shapes(part):
			var shape: Dictionary=local.duplicate(false)
			var offset:=Vector3.UP*float(part.get("actuator_displacement",0.0)) if local.get("motion","")=="slider" else Vector3.ZERO
			shape.center=t*(Vector3(local.center)+offset);shape.basis=t.basis*local.basis
			result.append(shape)
		if not result.is_empty():return result
	if kind in ["dc_motor","generator","servo","fluid_turbine"]:
		var length:=float(p.length)
		var shaft_length:=float(p.shaft_length)
		var radius:=float(p.radius)
		var casing_depth:=radius*.75 if kind=="servo" and not part.has("submaterials") else radius
		result.append({"center":t*Vector3(0,-shaft_length*.5,0),"basis":t.basis,"half":Vector3(radius,length*.5,casing_depth),"round":kind!="servo"})
		var shaft:=float(p.shaft_radius)
		result.append({"center":t*Vector3(0,length*.5,0),"basis":t.basis,"half":Vector3(shaft,shaft_length*.5,shaft),"round":true})
		if kind=="servo":
			var horn_basis:=t.basis*Basis(Vector3.UP,float(part.get("actuator_angle",0.0)))
			result.append({"center":t*Vector3(0,length*.5,0),"basis":horn_basis,"half":Vector3(radius*.9,shaft_length*.125,radius*.15),"round":false})
	else:
		var round_shape: bool=kind in Mechanics.ROTARY or kind in Mechanics.FLUID_TYPES or kind in ["bearing","solenoid","magnet","magnetic_core","commutator"]
		result.append({"center":t.origin,"basis":t.basis,"half":d*.5,"round":round_shape})
	return result

static func shape_support(shape: Dictionary,n: Vector3) -> float:
	var basis: Basis=shape.basis
	var h: Vector3=shape.half
	if shape.has("vertices"):
		var interval:=shape_interval(shape,n)
		var center_projection: float=Vector3(shape.center).dot(n)
		return maxf(absf(interval.x-center_projection),absf(interval.y-center_projection))
	if shape.get("sphere",false):return (basis.inverse()*n*h).length()
	if not shape.round:return support(basis,h,n)
	var axial:=clampf(absf(basis.y.dot(n)),0.0,1.0)
	return h.y*axial+h.x*sqrt(maxf(0.0,1.0-axial*axial))

static func shape_interval(shape: Dictionary,n: Vector3) -> Vector2:
	var origin: float=Vector3(shape.center).dot(n)
	if not shape.has("vertices"):
		var extent:=shape_support(shape,n)
		return Vector2(origin-extent,origin+extent)
	var basis: Basis=shape.basis
	var local:=basis.inverse()*n
	var low:=INF;var high:=-INF
	for vertex in shape.vertices:
		var projection: float=vertex.dot(local)
		low=minf(low,projection);high=maxf(high,projection)
	return Vector2(origin+low,origin+high)

static func shape_aabb(shape: Dictionary) -> AABB:
	var half: Vector3=shape.half
	return Transform3D(shape.basis,shape.center)*AABB(-half,half*2.0)

static func shape_point(shape: Dictionary,n: Vector3) -> Vector3:
	var basis: Basis=shape.basis
	var center_pos: Vector3=shape.center
	var half: Vector3=shape.half
	if shape.has("vertices"):
		var best:=Vector3.ZERO;var highest:=-INF
		for vertex in shape.vertices:
			var point: Vector3=basis*vertex
			var value:=point.dot(n)
			if value>highest:best=point;highest=value
		return center_pos+best
	if shape.get("sphere",false):
		var local:=basis.inverse()*n
		var scaled:=local*half
		return center_pos+basis*(scaled.normalized()*half) if scaled.length_squared()>1e-20 else center_pos
	if shape.round:
		var axis:=basis.y
		var radial:=n-axis*n.dot(axis)
		return center_pos+axis*signf(n.dot(axis))*half.y+(radial.normalized()*half.x if radial.length_squared()>1e-14 else Vector3.ZERO)
	for i in 3:center_pos+=basis[i]*signf(n.dot(basis[i]))*half[i]
	return center_pos

## Broad phase still uses the declared envelope, but physics support can
## use actual casing/shaft shapes instead of an imaginary full cylinder.
static func physical_bounds(part: Dictionary,transform: Transform3D) -> AABB:
	var shapes:=collision_shapes(part,transform,true,false)
	var low:=Vector3(INF,INF,INF);var high:=-low
	for shape in shapes:
		for axis in 3:
			var interval:=shape_interval(shape,AXES[axis])
			low[axis]=minf(low[axis],interval.x);high[axis]=maxf(high[axis],interval.y)
	return AABB(low,high-low)

static func _append_axis(result: Array[Vector3],direction: Vector3) -> void:
	if direction.length_squared()<1e-14:return
	var n:=direction.normalized()
	for existing in result:
		if absf(n.dot(existing))>1.0-1e-6:return
	result.append(n)

static func shape_axes(a: Dictionary,b: Dictionary) -> Array[Vector3]:
	var ar: Basis=a.basis
	var br: Basis=b.basis
	var result: Array[Vector3]=[]
	var ae: Array[Vector3]=[]
	var be: Array[Vector3]=[]
	for i in 3:
		_append_axis(result,ar[i]);_append_axis(result,br[i])
		ae.append(ar[i]);be.append(br[i])
	for n in a.get("normals",[]):_append_axis(result,ar*n)
	for n in b.get("normals",[]):_append_axis(result,br*n)
	for n in a.get("edges",[]):ae.append(ar*n)
	for n in b.get("edges",[]):be.append(br*n)
	for u in ae:
		for v in be:_append_axis(result,u.cross(v))
	var offset: Vector3=b.center-a.center
	# Analytic circular projections with extra vertex/edge tangent planes.
	for pair in [[a,b],[b,a]]:
		var cylinder: Dictionary=pair[0]
		var other: Dictionary=pair[1]
		if not cylinder.round:continue
		var axis: Vector3=cylinder.basis.y
		var radial: Vector3=other.center-cylinder.center
		radial-=axis*radial.dot(axis)
		_append_axis(result,radial)
		if not other.round:
			var vertices: PackedVector3Array=other.get("vertices",PackedVector3Array())
			if vertices.is_empty():
				var h: Vector3=other.half
				for corner in 8:vertices.append(Vector3(h.x if corner&1 else -h.x,h.y if corner&2 else -h.y,h.z if corner&4 else -h.z))
			for vertex in vertices:
				var point: Vector3=other.center+other.basis*vertex-cylinder.center
				point-=axis*point.dot(axis)
				_append_axis(result,point)
	for pair in [[a,b],[b,a]]:
		if not pair[0].get("sphere",false):continue
		var other: Dictionary=pair[1]
		if other.round or other.has("vertices"):continue
		var basis: Basis=other.basis
		var h: Vector3=other.half
		var local:=basis.inverse()*(Vector3(pair[0].center)-Vector3(other.center))
		_append_axis(result,basis*(local-local.clamp(-h,h)))
	_append_axis(result,offset)
	return result

## Minimum translation normal points from B towards A.
static func shape_contact(a: Dictionary,b: Dictionary,epsilon: float=EPS) -> Dictionary:
	var depth:=INF;var normal:=Vector3.ZERO
	for axis in shape_axes(a,b):
		var av:=shape_interval(a,axis);var bv:=shape_interval(b,axis)
		var negative:=av.y-bv.x;var positive:=bv.y-av.x
		var penetration:=minf(negative,positive)
		if penetration<=epsilon:return {}
		if penetration<depth:
			depth=penetration;normal=axis if positive<negative else -axis
	if not is_finite(depth) or normal.is_zero_approx():return {}
	return {"depth":depth,"normal":normal,"point":(shape_point(a,-normal)+shape_point(b,normal))*.5}

static func contact_info(a: Dictionary,b: Dictionary) -> Dictionary:
	var epsilon:=tolerance(a,b)
	if not world_bounds(a).grow(epsilon).intersects(world_bounds(b).grow(epsilon)):return {}
	if _fits_empty_bore(a,b) or _fits_empty_bore(b,a):return {}
	var result: Dictionary={}
	var targets:=collision_shapes(b)
	for sa in collision_shapes(a):
		var broad:=shape_aabb(sa).grow(epsilon)
		for sb in targets:
			if not broad.intersects(shape_aabb(sb).grow(epsilon)):continue
			var hit:=shape_contact(sa,sb,epsilon)
			if hit.is_empty():continue
			if result.is_empty() or float(hit.depth)>float(result.depth):result=hit
	return result

static func shape_depth(a: Dictionary,b: Dictionary,positive_epsilon: float=-INF) -> float:
	var depth:=INF
	# Common separating planes can reject convex pairs before the costly
	# construction of all face and edge-cross axes.
	for basis in [a.basis,b.basis]:
		for i in 3:
			var av:=shape_interval(a,basis[i]);var bv:=shape_interval(b,basis[i])
			depth=minf(depth,minf(av.y-bv.x,bv.y-av.x))
			if depth<0.0 or depth<=positive_epsilon:return depth
	for axis in shape_axes(a,b):
		var av:=shape_interval(a,axis)
		var bv:=shape_interval(b,axis)
		depth=minf(depth,minf(av.y-bv.x,bv.y-av.x))
		if depth<0.0 or depth<=positive_epsilon:return depth
	return depth

static func _fits_empty_bore(ring: Dictionary,other: Dictionary) -> bool:
	var hole:=float(ring.get("parameters",{}).get("bore",0.0))
	if ring.type=="internal_gear":hole=Mechanics.pitch_radius(ring)-float(ring.parameters.module)
	if hole<=0.0:return false
	if ring.type in ["shaft","hinge","dc_motor","servo","generator","fluid_turbine"]:return false
	var axis:=orientation(ring).y
	for shape in collision_shapes(other,Transform3D.IDENTITY,false,false):
		var delta: Vector3=shape.center-center(ring)
		delta-=axis*delta.dot(axis)
		var radial:=0.0
		if shape.round and absf(Vector3(shape.basis.y).dot(axis))>.999999:
			radial=delta.length()+float(shape.half.x)
		else:
			var h: Vector3=shape.half
			for corner in 8:
				var point: Vector3=delta+shape.basis*Vector3(h.x if corner&1 else -h.x,h.y if corner&2 else -h.y,h.z if corner&4 else -h.z)
				point-=axis*point.dot(axis)
				radial=maxf(radial,point.length())
		if radial>=hole-EPS:return false
	return true

static func _shape_pair_depth(a: Dictionary,b: Dictionary,eps: float,any_overlap: bool,positive_only: bool=false) -> float:
	var depth:=-INF
	var detailed:=Collision.has_detail(a) or Collision.has_detail(b)
	if detailed:
		var envelope_overlap:=false
		for sa in collision_shapes(a,Transform3D.IDENTITY,false,false):
			for sb in collision_shapes(b,Transform3D.IDENTITY,false,false):
				var broad_depth:=shape_depth(sa,sb,eps if positive_only else -INF)
				if (broad_depth>eps if positive_only else broad_depth>=-eps):envelope_overlap=true;break
			if envelope_overlap:break
		if not envelope_overlap:return depth
	var as_shapes:=collision_shapes(a)
	var bs_shapes:=collision_shapes(b)
	var indexed: Array=[]
	for sb in bs_shapes:indexed.append({"shape":sb,"bounds":shape_aabb(sb).grow(eps)})
	# Sorted convex piece bounds keep a 256-tooth rack from becoming an
	# all-pairs tooth SAT operation when only a few teeth are nearby.
	indexed.sort_custom(func(x,y):return x.bounds.position.x<y.bounds.position.x)
	for sa in as_shapes:
		var bounds:=shape_aabb(sa).grow(eps)
		for item in indexed:
			if item.bounds.position.x>bounds.end.x:break
			if not bounds.intersects(item.bounds):continue
			depth=maxf(depth,shape_depth(sa,item.shape,eps if positive_only else -INF))
			if any_overlap and depth>eps:return depth
	return depth

static func relation(a: Dictionary,b: Dictionary) -> int:
	var eps:=tolerance(a,b)
	if not world_bounds(a).grow(eps).intersects(world_bounds(b).grow(eps)):return -1
	if _fits_empty_bore(a,b) or _fits_empty_bore(b,a):return -1
	var depth:=_shape_pair_depth(a,b,eps,true)
	return 1 if depth>eps else 0 if depth>=-eps else -1

## Positive-volume obstruction tests need not resolve exact touching faces.
static func intersects(a: Dictionary,b: Dictionary) -> bool:
	var eps:=tolerance(a,b)
	if not world_bounds(a).grow(eps).intersects(world_bounds(b).grow(eps)):return false
	if _fits_empty_bore(a,b) or _fits_empty_bore(b,a):return false
	return _shape_pair_depth(a,b,eps,true,true)>eps

static func overlap_depth(a: Dictionary,b: Dictionary) -> float:
	if _fits_empty_bore(a,b) or _fits_empty_bore(b,a):return 0.0
	var eps:=tolerance(a,b)
	var depth:=_shape_pair_depth(a,b,eps,false,true)
	return depth if depth>eps else 0.0

static func face_contact(a: Dictionary,b: Dictionary) -> Dictionary:
	# Find matching mounting planes before resolving detailed solid contact.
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
				var state:=relation(a,b)
				if state>0 or (state<0 and a.type!="electrical" and b.type!="electrical"):return {}
				var af:=2*i+(1 if offset.dot(ar[i])>0 else 0)
				var bf:=2*j+(1 if offset.dot(br[j])<0 else 0)
				if state<0 and not ((a.type=="electrical" and af==2) or (b.type=="electrical" and bf==2)):continue
				return {"a":a.id,"b":b.id,"a_face":af,"b_face":bf}
	return {}

static func contacts(parts: Array) -> Array:
	var result: Array=[]
	for pair in nearby_pairs(parts):
		var a: Dictionary=parts[pair[0]]
		var b: Dictionary=parts[pair[1]]
		if str(a.id)>str(b.id):
			var swap:=a;a=b;b=swap
		# A shaft inside a bore and meshing teeth are functional constraints,
		# never an implicit rigid bond across the rotating interfaces.
		if Mechanics.allowed_overlap(a,b):continue
		var edge:=face_contact(a,b)
		if not edge.is_empty():
			# Radial box faces of two gears are not physical bonded faces.
			# Mesh engagement and shaft support are tracked independently.
			if a.type in Mechanics.GEARS and b.type in Mechanics.GEARS and a.type!="rack" and b.type!="rack" and (int(edge.a_face) not in [2,3] or int(edge.b_face) not in [2,3]):continue
			result.append(edge)
	result.sort_custom(func(a,b):return (str(a.a)+str(a.b))<(str(b.a)+str(b.b)))
	return result

## Sweep along X before the exact oriented-box check. This keeps sparse
## mechanisms and large catalogues from paying an all-pairs SAT cost per edit.
static func nearby_pairs(parts: Array,changed: Array=[]) -> Array:
	var bounds: Array=[]
	for i in parts.size():
		var box:=world_bounds(parts[i]).grow(maxf(EPS,MAX_POSITION*.0000002))
		bounds.append({"index":i,"box":box})
	var pairs: Array=[]
	# During single-part placement or dragging, do not enumerate unrelated
	# neighbouring pairs in a dense assembly. Keep the full sweep for saves
	# and large group changes where it is more efficient.
	if not changed.is_empty() and changed.size()*4<parts.size():
		var changed_indices: Dictionary={}
		for i in parts.size():
			if parts[i].id in changed:changed_indices[i]=true
		for i in changed_indices:
			for j in parts.size():
				if i==j or (changed_indices.has(j) and j<i):continue
				if bounds[i].box.intersects(bounds[j].box):pairs.append([i,j])
		return pairs
	var sweep_axis:=0
	if not bounds.is_empty():
		var envelope: AABB=bounds[0].box
		var combined:=Vector3.ZERO
		for row in bounds:
			var box: AABB=row.box
			envelope=envelope.merge(box);combined+=box.size
		var score:=envelope.size/combined.max(Vector3.ONE*.000001)
		sweep_axis=score.max_axis_index()
	bounds.sort_custom(func(a,b):return a.box.position[sweep_axis]<b.box.position[sweep_axis])
	for i in bounds.size():
		for j in range(i+1,bounds.size()):
			if bounds[j].box.position[sweep_axis]>bounds[i].box.end[sweep_axis]:break
			if bounds[i].box.intersects(bounds[j].box):pairs.append([bounds[i].index,bounds[j].index])
	return pairs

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

## Draft-only diagnostics. Use the same actual compatibility and SAT tests as
## strict geometry validation, so legal shaft/gear connections are not marked.
static func overlap_warnings(parts: Array) -> Dictionary:
	var warnings: Dictionary={}
	for pair in nearby_pairs(parts):
		var a: Dictionary=parts[int(pair[0])]
		var b: Dictionary=parts[int(pair[1])]
		if Mechanics.allowed_overlap(a,b) or not intersects(a,b):continue
		if not warnings.has(a.id):warnings[a.id]=[]
		if not warnings.has(b.id):warnings[b.id]=[]
		warnings[a.id].append(str(b.name))
		warnings[b.id].append(str(a.name))
	return warnings

static func geometry_error(parts: Array,changed: Array=[],definitions: Dictionary={},allow_overlap: bool=false) -> String:
	if parts.size()>MAX_PARTS:return "Too many precision components"
	var ids: Dictionary={}
	for part in parts:
		var error:=part_error(part,definitions)
		if not error.is_empty():return error
		if ids.has(part.id):return "Duplicate stable component identity"
		ids[part.id]=true
	if allow_overlap:return ""
	for pair in nearby_pairs(parts,changed):
		var i: int=pair[0]
		var j: int=pair[1]
		if not changed.is_empty() and parts[i].id not in changed and parts[j].id not in changed:continue
		if Mechanics.allowed_overlap(parts[i],parts[j]):continue
		if intersects(parts[i],parts[j]):return "Components intersect: "+str(parts[i].name)+" / "+str(parts[j].name)
	return ""

## Editor recovery permits unchanged or reduced pre-existing intersections.
## Persisted/fabricated/simulated blueprints still use strict validate().
static func transition_error(before: Array,after: Array,changed: Array=[],definitions: Dictionary={}) -> String:
	var hard_error:=geometry_error(after,changed,definitions,true)
	if not hard_error.is_empty():return hard_error
	var old: Dictionary={}
	for part in before:old[part.id]=part
	for pair in nearby_pairs(after,changed):
		var a: Dictionary=after[pair[0]]
		var b: Dictionary=after[pair[1]]
		if not changed.is_empty() and a.id not in changed and b.id not in changed:continue
		if Mechanics.allowed_overlap(a,b) or not intersects(a,b):continue
		if old.has(a.id) and old.has(b.id) and not Mechanics.allowed_overlap(old[a.id],old[b.id]):
			var previous:=overlap_depth(old[a.id],old[b.id])
			if previous>0.0 and overlap_depth(a,b)<=previous+tolerance(a,b):continue
		return "Components intersect: "+str(a.name)+" / "+str(b.name)
	return ""

static func validate(design: Variant,allow_overlap: bool=false) -> String:
	if not design is Dictionary or design.get("version")!=VERSION:return "Unsupported precision blueprint version"
	for key in design:
		if key not in ["version","name","parts","attachments","groups","controls","drive","wires","joints","definitions","simulation"]:return "Unknown blueprint field"
	if var_to_bytes(design).size()>MAX_BLUEPRINT_BYTES:return "Precision blueprint exceeds the storage budget"
	if not design.get("name") is String or design.name.strip_edges().is_empty() or design.name.length()>40:return "Invalid invention name"
	if not design.get("parts") is Array or design.parts.is_empty():return "Add at least one component"
	if design.get("controls")!={"A":"hold","B":"toggle"} or design.get("drive")!={"A":"manual","B":"manual"}:return "Precision blueprints use terminals instead of legacy control channels"
	if not design.get("definitions",{}) is Dictionary:return "Invalid custom component definitions"
	var error:=Electrical.definitions_error(design.get("definitions",{}))
	if not error.is_empty():return error
	error=geometry_error(design.parts,[],design.get("definitions",{}),allow_overlap)
	if not error.is_empty():return error
	if not valid_contacts(design.get("attachments"),contacts(design.parts)):return "Invalid or stale structural attachments"
	error=Mechanics.joint_error(design)
	if not error.is_empty():return error
	error=Electrical.wire_error(design)
	if not error.is_empty():return error
	var settings: Variant=design.get("simulation",{})
	if not settings is Dictionary or settings.size()>10:return "Invalid simulation environment"
	for key in settings:
		if key in ["fixed","spatial","physical_cables","advanced_flow","strand_physics","fracture_physics","advanced_combustion","advanced_magnetics","gear_physics"]:
			if not settings[key] is bool:return "Invalid simulation physics toggle"
		elif key=="gravity":
			if not (settings[key] is float or settings[key] is int) or not is_finite(float(settings[key])) or float(settings[key])<0 or float(settings[key])>30:return "Invalid gravity"
		else:return "Unknown simulation environment setting"
	return group_error(design)

## Connectivity is relative to the first structural component, not the floor.
## Disconnected drafts can be saved. Fabrication must reject them.
static func unanchored(design: Dictionary) -> Array:
	if design.parts.is_empty():return []
	var visited: Dictionary={design.parts[0].id:true}
	var adjacent: Dictionary={}
	var links: Array=design.attachments.duplicate()
	links.append_array(Mechanics.guide_links(design.parts))
	for edge in design.get("joints",[]):
		if edge.kind in ["shaft","fixed","rotor","hinge","belt","chain","rope","rope_guide","spring","damper","fluid","fuel_feed","turbine_out","slider","crank"]:links.append(edge)
	for edge in Mechanics.physical_connections(design.parts,design.get("joints",[])):
		if edge.get("kind","") in ["shaft","hinge","fixed","bearing","slider"]:links.append(edge)
	for edge in links:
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
	for part in design.parts:
		if part.type=="electrical":total+=Electrical.price(part,design.get("definitions",{}))
		else:total+=(Subparts.price(part) if Subparts.enabled(part) else Materials.price(part.material,dimensions(part)))+(0 if part.type=="structural_block" else int(Mechanics.CATALOG[part.type][3]))
	for wire in design.get("wires",[]):total+=1+int(wire.get("points",[]).size()/8)
	return total

## Hit exact oriented boxes in local coordinates, not their broad-phase AABBs.
## Return the visible face normal and component identity. Ignore moved parts.
static func _ray_cylinder(origin: Vector3,direction: Vector3,half: Vector3) -> Dictionary:
	var best:=INF
	var normal:=Vector3.ZERO
	var aa:=direction.x*direction.x+direction.z*direction.z
	if aa>1e-18:
		var bb:=2.0*(origin.x*direction.x+origin.z*direction.z)
		var cc:=origin.x*origin.x+origin.z*origin.z-half.x*half.x
		var discriminant:=bb*bb-4.0*aa*cc
		if discriminant>=0.0:
			for t in [(-bb-sqrt(discriminant))/(2.0*aa),(-bb+sqrt(discriminant))/(2.0*aa)]:
				var point:=origin+direction*float(t)
				if t>=0.0 and t<best and absf(point.y)<=half.y+EPS:
					best=t;normal=Vector3(point.x,0,point.z).normalized()
	if absf(direction.y)>1e-12:
		for sign_y in [-1.0,1.0]:
			var t: float=(half.y*float(sign_y)-origin.y)/direction.y
			var point:=origin+direction*t
			if t>=0.0 and t<best and point.x*point.x+point.z*point.z<=half.x*half.x+EPS*EPS:
				best=t;normal=Vector3.UP*float(sign_y)
	return {} if not is_finite(best) else {"point":origin+direction*best,"normal":normal}

static func _ray_ellipsoid(origin: Vector3,direction: Vector3,half: Vector3) -> Dictionary:
	var a:=origin/half
	var d:=direction/half
	var aa:=d.length_squared()
	if aa<1e-18:return {}
	var bb:=a.dot(d)
	var discriminant:=bb*bb-aa*(a.length_squared()-1.0)
	if discriminant<0.0:return {}
	var t:=(-bb-sqrt(discriminant))/aa
	if t<0.0:t=(-bb+sqrt(discriminant))/aa
	if t<0.0:return {}
	var point:=origin+direction*t
	return {"point":point,"normal":(point/(half*half)).normalized()}

static func _ray_convex(origin: Vector3,direction: Vector3,shape: Dictionary) -> Dictionary:
	var enter:=0.0;var leave:=INF
	var entering:=Vector3.ZERO;var leaving:=Vector3.ZERO
	for axis in shape.normals:
		var low:=INF;var high:=-INF
		for vertex in shape.vertices:
			var value: float=vertex.dot(axis)
			low=minf(low,value);high=maxf(high,value)
		var projection: float=origin.dot(axis)
		var speed: float=direction.dot(axis)
		if absf(speed)<1e-12:
			if projection<low-EPS or projection>high+EPS:return {}
			continue
		var a: float=(low-projection)/speed
		var b: float=(high-projection)/speed
		var start:=minf(a,b);var end:=maxf(a,b)
		if start>enter:enter=start;entering=-axis if speed>0.0 else axis
		if end<leave:leave=end;leaving=axis if speed>0.0 else -axis
		if enter>leave or leave<0.0:return {}
	if entering.is_zero_approx():
		if not is_finite(leave):return {}
		return {"point":origin+direction*leave,"normal":leaving}
	return {"point":origin+direction*enter,"normal":entering}

static func ray_hit(origin: Vector3,direction: Vector3,parts: Array,excluded: Array=[]) -> Dictionary:
	if not origin.is_finite() or not direction.is_finite() or direction.length_squared()<1e-16:return {}
	var nearest:=INF
	var result: Dictionary={}
	for part in parts:
		if part.id in excluded or world_bounds(part).grow(EPS).intersects_ray(origin,direction)==null:continue
		for shape in collision_shapes(part):
			if shape_aabb(shape).grow(EPS).intersects_ray(origin,direction)==null:continue
			var t:=Transform3D(shape.basis,shape.center)
			var inv:=t.affine_inverse()
			var local_origin:=inv*origin
			var local_direction:=inv.basis*direction
			var half: Vector3=shape.half
			var hit: Variant
			var local_normal:=Vector3.ZERO
			var face:=0
			if shape.has("vertices"):
				var convex:=_ray_convex(local_origin,local_direction,shape)
				if convex.is_empty():continue
				hit=convex.point;local_normal=convex.normal
				for i in 3:
					if absf(local_normal[i])>absf(local_normal[face]):face=i
			elif shape.get("sphere",false):
				var sphere:=_ray_ellipsoid(local_origin,local_direction,half)
				if sphere.is_empty():continue
				hit=sphere.point;local_normal=sphere.normal
				for i in 3:
					if absf(local_normal[i])>absf(local_normal[face]):face=i
			elif shape.round:
				var cylinder:=_ray_cylinder(local_origin,local_direction,half)
				if cylinder.is_empty():continue
				hit=cylinder.point
				local_normal=cylinder.normal
				face=1 if absf(local_normal.y)>.5 else 0
			else:
				hit=AABB(-half,half*2.0).intersects_ray(local_origin,local_direction)
				if hit==null:continue
				var gap:=INF
				for i in 3:
					var candidate:=absf(absf(hit[i])-half[i])
					if candidate<gap:face=i;gap=candidate
				local_normal[face]=1.0 if hit[face]>=0.0 else -1.0
			var world: Vector3=t*hit
			var distance:=origin.distance_squared_to(world)
			if distance>=nearest:continue
			var normal:=t.basis*local_normal
			var surface_basis:=t.basis
			if absf(normal.dot(surface_basis[face]))<.999999:
				var tangent: Vector3=t.basis[(face+1)%3]
				tangent=(tangent-normal*tangent.dot(normal)).normalized()
				if tangent.is_zero_approx():tangent=normal.cross(Vector3.UP if absf(normal.y)<.9 else Vector3.RIGHT).normalized()
				surface_basis=Basis(normal,tangent,normal.cross(tangent)).orthonormalized();face=0
			nearest=distance
			result={"id":part.id,"point":world,"normal":normal,"basis":surface_basis,"axis":face}
	return result

static func snap_point(point: Vector3,increment: float) -> Vector3:
	if not is_finite(increment) or increment<=0.0:return point
	return point.snapped(Vector3.ONE*increment)

## Quantize the tangent coordinates in the supporting face's local frame,
## retaining exact signed distance to the plane.
static func snap_on_surface(point: Vector3,basis: Basis,face_axis: int,origin: Vector3,increment: float) -> Vector3:
	if increment<=0.0:return point
	var local:=basis.inverse()*(point-origin)
	for i in 3:
		if i!=face_axis:local[i]=snappedf(local[i],increment)
	return origin+basis*local

## New blocks can align their local Y to the exposed face; the surface's
## normal coordinate is never quantized.
static func placement(origin: Vector3,direction: Vector3,prototype: Dictionary,parts: Array,increment: float,excluded: Array=[],align_surface: bool=true,obstruct: bool=false,center_surface: bool=false) -> Dictionary:
	var candidate:=prototype.duplicate(true)
	var hit:=ray_hit(origin,direction,parts,excluded)
	var floor_hit: Variant=Plane(Vector3.UP,0.0).intersects_ray(origin,direction)
	if not hit.is_empty() and floor_hit!=null and origin.distance_squared_to(floor_hit)<origin.distance_squared_to(hit.point):hit={}
	var n:=Vector3.UP
	var point:=Vector3.ZERO
	var basis:=orientation(candidate)
	if hit.is_empty():
		if floor_hit==null:return {}
		point=snap_point(floor_hit,increment)
		point.y=0.0
	else:
		n=hit.normal
		point=hit.point
		var surface_origin:=Vector3.ZERO
		for part in parts:
			if part.id==hit.id:surface_origin=center(part);break
		var surface_basis: Basis=hit.basis
		# Keep world X/Z (or the other world tangents) on axis-aligned
		# surfaces; rotated surfaces use a stable local grid.
		if center_surface:
			point=surface_origin+n*(point-surface_origin).dot(n)
		else:
			if surface_basis.is_equal_approx(Basis.IDENTITY):surface_origin=Vector3.ZERO
			point=snap_on_surface(point,surface_basis,int(hit.axis),surface_origin,increment)
		if align_surface:
			var target_basis: Basis=hit.basis
			var tangent: Vector3=target_basis[(int(hit.axis)+1)%3]
			basis=Basis(tangent,n,tangent.cross(n)).orthonormalized()
			candidate.rotation=encode(basis.get_euler()*180.0/PI)
	# Never snap the resulting normal coordinate, even at coarse increments.
	candidate.position=encode(point+n*support(basis,dimensions(candidate)*.5,n))
	if obstruct:return constrained_placement(candidate,parts,n,excluded)
	return candidate

## Resolve floor penetration along the surface tangent first. Search nearby
## tangent positions, never silently switch to another supporting face.
static func constrained_placement(part: Dictionary,parts: Array,normal: Vector3,excluded: Array=[]) -> Dictionary:
	var candidate:=part.duplicate(true)
	var n:=normal.normalized()
	var tangent_up:=Vector3.UP-n*n.y
	var deficit:=maxf(0.0,-world_bounds(candidate).position.y)
	if deficit>EPS:
		if tangent_up.y>1e-7:
			candidate.position=encode(center(candidate)+tangent_up*deficit/tangent_up.y)
		elif n.y>0.0:
			candidate.position=encode(center(candidate)+n*deficit/n.y)
		else:return candidate
	var obstacles: Array=parts.filter(func(other):return other.id not in excluded and other.id!=candidate.id)
	if _placement_clear(candidate,obstacles):return candidate
	var best: Dictionary={}
	var best_distance:=INF
	var u:=tangent_up.normalized()
	if u.is_zero_approx():u=Vector3.RIGHT-n*n.x
	u=u.normalized()
	var v:=n.cross(u).normalized()
	var span:=maxf(.001,dimensions(candidate).length()*.5)
	# Candidate displacements are based on actual obstacle extents, not grid
	# steps. A short bounded search covers the adjacent face edges.
	var offsets: Array=[Vector3.ZERO]
	for obstacle in obstacles:
		if not intersects(candidate,obstacle) or Mechanics.allowed_overlap(candidate,obstacle):continue
		for direction in [u,-u,v,-v]:
			var extent:=support(orientation(candidate),dimensions(candidate)*.5,direction)+support(orientation(obstacle),dimensions(obstacle)*.5,direction)
			var shift:=extent-(center(candidate)-center(obstacle)).dot(direction)
			if shift>=0.0 and shift<=span*2.0:offsets.append(direction*(shift+EPS))
	for i in 8:
		var angle:=TAU*float(i)/8.0
		for factor in [.25,.5,1.0]:
			offsets.append((u*cos(angle)+v*sin(angle))*span*factor)
	for offset in offsets:
		var trial:=candidate.duplicate(true)
		trial.position=encode(center(candidate)+offset)
		if offset.length_squared()>=best_distance or not _placement_clear(trial,obstacles):continue
		best=trial;best_distance=offset.length_squared()
	return best if not best.is_empty() else candidate

## Translate a copied assembly as one body. Never solve members separately:
## doing so changes rigid offsets and invalidates wires or mechanical mounts.
## Search only a bounded set of tangent offsets and keep the nearest clear one.
static func constrained_group_offset(members: Array,obstacles: Array,normal: Vector3) -> Vector3:
	if members.is_empty() or normal.length_squared()<1e-12:return Vector3.ZERO
	var n:=normal.normalized()
	var u:=Vector3.UP-n*n.y
	if u.length_squared()<1e-10:u=Vector3.RIGHT-n*n.x
	u=u.normalized()
	var v:=n.cross(u).normalized()
	var bounds:=world_bounds(members[0])
	var offsets: Array[Vector3]=[Vector3.ZERO]
	for part in members:bounds=bounds.merge(world_bounds(part))
	var floor_offset:=Vector3.ZERO
	if bounds.position.y<-EPS:
		var upward:=Vector3.UP-n*n.y
		if upward.y>1e-7:floor_offset=upward*(-bounds.position.y)/upward.y
		elif n.y>0.0:floor_offset=n*(-bounds.position.y)/n.y
		else:return Vector3.ZERO
	var span:=maxf(.001,bounds.size.length()*.5)
	# Resolve obstructing faces with candidate tangent translations. Limit
	# both the neighbourhood and the number of probes for very large models.
	for part in members:
		if offsets.size()>=65:break
		var candidate: Dictionary=part.duplicate(false)
		candidate.position=encode(center(part)+floor_offset)
		for obstacle in obstacles:
			if offsets.size()>=65:break
			if not world_bounds(candidate).intersects(world_bounds(obstacle)) or Mechanics.allowed_overlap(candidate,obstacle) or not intersects(candidate,obstacle):continue
			for direction in [u,-u,v,-v]:
				var extent:=support(orientation(candidate),dimensions(candidate)*.5,direction)+support(orientation(obstacle),dimensions(obstacle)*.5,direction)
				var shift:=extent-(center(candidate)-center(obstacle)).dot(direction)
				if shift>=0.0 and shift<=span*2.0:offsets.append(direction*(shift+EPS))
	for i in 8:
		var angle:=TAU*float(i)/8.0
		for factor in [.25,.5,1.0,2.0]:offsets.append((u*cos(angle)+v*sin(angle))*span*factor)
	offsets.sort_custom(func(a,b):return a.length_squared()<b.length_squared())
	for offset in offsets:
		var clear:=true
		var shift:=floor_offset+offset
		for part in members:
			var trial: Dictionary=part.duplicate(false)
			trial.position=encode(center(part)+shift)
			if not _placement_clear(trial,obstacles):clear=false;break
		if clear:return shift
	return floor_offset

static func _placement_clear(part: Dictionary,obstacles: Array) -> bool:
	if world_bounds(part).position.y < -EPS:return false
	for obstacle in obstacles:
		if Mechanics.allowed_overlap(part,obstacle):continue
		if intersects(part,obstacle):return false
	return true

## Keep the snapped tangent coordinates, moving only along the hit surface
## normal until every intersecting oriented box has been cleared.
static func clear_placement(part: Dictionary,parts: Array,normal: Vector3,excluded: Array=[]) -> Dictionary:
	var candidate:=part.duplicate(true)
	var direction:=normal.normalized()
	if direction.is_zero_approx():return candidate
	for _iteration in range(mini(parts.size()+1,64)):
		var distance:=0.0
		for obstacle in parts:
			if obstacle.id in excluded or Mechanics.allowed_overlap(candidate,obstacle) or not intersects(candidate,obstacle):continue
			var ar:=orientation(candidate)
			var br:=orientation(obstacle)
			var ah:=dimensions(candidate)*.5
			var bh:=dimensions(obstacle)*.5
			var offset:=center(candidate)-center(obstacle)
			var axes: Array[Vector3]=[ar.x,ar.y,ar.z,br.x,br.y,br.z]
			for i in 3:
				for j in 3:
					var cross:=ar[i].cross(br[j])
					if cross.length_squared()>1e-12:axes.append(cross.normalized())
			var exit_distance:=INF
			for axis in axes:
				var speed:=direction.dot(axis)
				if absf(speed)<1e-9:continue
				var extent:=support(ar,ah,axis)+support(br,bh,axis)
				var separation:=offset.dot(axis)
				exit_distance=minf(exit_distance,(extent-separation*signf(speed))/absf(speed))
			if is_finite(exit_distance):distance=maxf(distance,exit_distance)
		if distance<=EPS:return candidate
		candidate.position=encode(center(candidate)+direction*distance)
		if world_bounds(candidate).position.y < -EPS:return part
	return candidate

## Single-face resizing preserves the opposite face in world space. Shift
## resizing preserves the center and doubles the requested outward movement.
static func face_resize(part: Dictionary,axis: int,positive: bool,travel: float,symmetric: bool=false) -> Dictionary:
	if axis<0 or axis>2 or not is_finite(travel):return {}
	var candidate:=part.duplicate(true)
	var size:=dimensions(part)
	var old:=size[axis]
	size[axis]=clampf(old+travel*(2.0 if symmetric else 1.0),MIN_DIMENSION,MAX_DIMENSION)
	if part.type not in ["structural_block","electrical"]:
		candidate=Mechanics.resized(part,size)
		if candidate.is_empty():return part.duplicate(true)
		size=dimensions(candidate)
	if not symmetric:
		var shift:=orientation(part)[axis]*(size[axis]-old)*.5*(1.0 if positive else -1.0)
		candidate.position=encode(center(part)+shift)
	candidate.dimensions=encode(size)
	return candidate

static func normalize_dimensions(part: Dictionary,size: Vector3) -> Dictionary:
	if part.type not in ["structural_block","electrical"]:return Mechanics.resized(part,size)
	var result:=part.duplicate(true)
	result.dimensions=encode(size)
	return result

static func scaled_part(part: Dictionary,factor: float) -> Dictionary:
	if not is_finite(factor) or factor<=0.0:return part.duplicate(true)
	if part.type not in ["structural_block","electrical"]:return Mechanics.scaled(part,factor)
	return normalize_dimensions(part,dimensions(part)*factor)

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

static func assembly_root(design: Dictionary,id: String) -> String:
	var owner:=parents(design)
	var groups:=group_map(design)
	var result:=id
	var visited: Dictionary={}
	while owner.has(id) and not visited.has(id):
		visited[id]=true
		id=str(owner[id])
		if groups.has(id) and groups[id].kind in ["assembly","rigid"]:result=id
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
		if group.get("kind") not in ["rigid","organization","assembly"] or not group.get("members") is Array or group.members.is_empty() or group.members.size()>MAX_PARTS+MAX_GROUPS:return "Invalid assembly members"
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
			for part in design.parts:
				if part.id in member_ids and part.type!="structural_block":return "Join structural blocks; use an assembly for moving components"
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
	if kind not in ["rigid","organization","assembly"] or name.strip_edges().is_empty():return {}
	var chosen:=expand_rigid(design,ids)
	if chosen.size()<2 or (kind=="rigid" and not connected_subset(design,chosen)):return {}
	if kind=="rigid":
		for part in design.parts:
			if part.id in chosen and part.type!="structural_block":return {}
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

## Surface-mounted markers are part of the object they belong to. Copy
## and delete them with that object, so dangling rope or wire links cannot
## make ordinary editing operations invalid.
static func _include_surface_markers(design: Dictionary,ids: Array) -> Array:
	var result:=ids.duplicate()
	var types: Dictionary={}
	for part in design.get("parts",[]):types[part.id]=part.type
	for joint in design.get("joints",[]):
		if joint.kind in ["fixed","rotor","hinge","slider"] and joint.a in result and types.get(joint.b) in ["attachment_hook","physical_input"] and joint.b not in result:result.append(joint.b)
	return result

static func prune_rope_guides(design: Dictionary) -> void:
	var ropes: Dictionary={}
	for joint in design.get("joints",[]):
		if joint.kind=="rope":ropes[joint.a]=true
	if design.has("joints"):design.joints=design.joints.filter(func(joint):return joint.kind!="rope_guide" or ropes.has(joint.a))

static func remove_parts(design: Dictionary,ids: Array) -> Dictionary:
	ids=_include_surface_markers(design,ids)
	var result:=design.duplicate(true)
	result.parts=result.parts.filter(func(part):return part.id not in ids)
	if result.has("wires"):result.wires=result.wires.filter(func(wire):return wire.a.part not in ids and wire.b.part not in ids)
	if result.has("joints"):result.joints=result.joints.filter(func(joint):return joint.a not in ids and joint.b not in ids)
	prune_rope_guides(result)
	result=with_contacts(result)
	_prune_groups(result)
	return result

## Copy a frozen snapshot, remapping every component and group identity.
## Internal attachment edges are regenerated from the new geometry.
static func copied(design: Dictionary,ids: Array,offset: Vector3) -> Dictionary:
	var chosen:=_include_surface_markers(design,leaves(design,ids))
	var result: Dictionary={"parts":[],"groups":[],"wires":[],"joints":[],"definitions":design.get("definitions",{}).duplicate(true)}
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
	for wire in design.get("wires",[]):
		if not remap.has(wire.a.part) or not remap.has(wire.b.part):continue
		var copy: Dictionary=wire.duplicate(true)
		copy.id="wire:"+Crypto.new().generate_random_bytes(12).hex_encode()
		copy.a.part=remap[wire.a.part]
		copy.b.part=remap[wire.b.part]
		copy.points=copy.get("points",[]).map(func(point):return encode(vector(point)+offset))
		result.wires.append(copy)
	for joint in design.get("joints",[]):
		if not remap.has(joint.a) or not remap.has(joint.b):continue
		var copy: Dictionary=joint.duplicate(true)
		copy.a=remap[joint.a]
		copy.b=remap[joint.b]
		if copy.has("id"):copy.id="joint:"+Crypto.new().generate_random_bytes(12).hex_encode()
		result.joints.append(copy)
	prune_rope_guides(result)
	return result

## A route belongs to a moved assembly only when BOTH endpoints experience
## the same rigid transform. Moving one endpoint leaves user bend points put.
## Re-seat a marker on a parent's actual geometry. Prefer the closest box
## face in parent coordinates, then use a true solid ray (including bores
## and moving surfaces). This allows moving a hook across different faces.
static func reseat_marker(parent: Dictionary,marker: Dictionary) -> Dictionary:
	var t:=pose(parent)
	var h:=dimensions(parent)*.5
	var marker_basis:=orientation(marker)
	var contact:=center(marker)-marker_basis.y*dimensions(marker).y*.5
	var local:=t.affine_inverse()*contact
	var hint:=t.basis.inverse()*marker_basis.y
	var face:=0;var best:=-INF
	for i in 3:
		var score:=absf(local[i])-h[i]+absf(hint[i])*1e-7
		if score>best:best=score;face=i
	var side:=signf(local[face])
	if side==0.0:side=1.0 if hint[face]>=0.0 else -1.0
	var normal: Vector3=t.basis[face]*side
	var q:=local.clamp(-h,h);q[face]=h[face]*side
	var reach:=maxf(dimensions(parent).length(),.0001)*2.0
	var hit:=ray_hit(t*q+normal*reach,-normal,[parent])
	if hit.is_empty():
		var radial: Vector3=(contact-center(parent)).normalized()
		if radial.is_zero_approx():radial=normal
		hit=ray_hit(center(parent)+radial*reach,-radial,[parent])
	if hit.is_empty():return {}
	var n: Vector3=hit.normal
	var tangent:=marker_basis.x-n*marker_basis.x.dot(n)
	if tangent.length_squared()<1e-10:tangent=n.cross(Vector3.FORWARD if absf(n.z)<.9 else Vector3.RIGHT)
	tangent=tangent.normalized()
	var basis:=Basis(tangent,n,tangent.cross(n)).orthonormalized()
	var result:=marker.duplicate(true)
	result.position=encode(Vector3(hit.point)+n*dimensions(marker).y*.5)
	result.rotation=encode(basis.get_euler()*180.0/PI)
	return result

static func move_routes(before: Dictionary,after: Dictionary) -> Dictionary:
	var result:=after.duplicate(true)
	var previous: Dictionary={}
	var current: Dictionary={}
	for part in before.parts:previous[part.id]=part
	for part in after.parts:current[part.id]=part
	# Keep attached markers on a moved or resized mounting surface. An
	# independent marker drag is projected onto that same solid instead
	# of severing its mount or dropping a cable behind.
	for joint in result.get("joints",[]):
		if joint.kind not in ["fixed","rotor","hinge","slider"] or not previous.has(joint.a) or not previous.has(joint.b) or not current.has(joint.a) or not current.has(joint.b):continue
		var old_marker: Dictionary=previous[joint.b];var new_marker: Dictionary=current[joint.b]
		if old_marker.type not in ["attachment_hook","physical_input"]:continue
		var old_parent: Dictionary=previous[joint.a];var new_parent: Dictionary=current[joint.a]
		var moved: bool=old_marker.position!=new_marker.position or old_marker.rotation!=new_marker.rotation or old_marker.dimensions!=new_marker.dimensions
		var parent_changed: bool=old_parent.position!=new_parent.position or old_parent.rotation!=new_parent.rotation or old_parent.dimensions!=new_parent.dimensions
		if not moved and not parent_changed:continue
		var updated:=new_marker.duplicate(true)
		if parent_changed and old_marker.position==new_marker.position and old_marker.rotation==new_marker.rotation:
			var old_pose:=pose(old_parent);var new_pose:=pose(new_parent)
			var contact:=center(old_marker)-orientation(old_marker).y*dimensions(old_marker).y*.5
			var anchor: Vector3=old_pose.affine_inverse()*contact
			anchor*=dimensions(new_parent)/dimensions(old_parent)
			var basis: Basis=new_pose.basis*old_pose.basis.inverse()*orientation(old_marker)
			updated.position=encode(new_pose*anchor+basis.y*dimensions(new_marker).y*.5)
			updated.rotation=encode(basis.get_euler()*180.0/PI)
		var seated:=reseat_marker(new_parent,updated)
		if not seated.is_empty():updated=seated
		var contact_point:=center(updated)-orientation(updated).y*dimensions(updated).y*.5
		joint.kind=Mechanics.marker_mount_kind(new_parent,contact_point)
		for i in result.parts.size():
			if result.parts[i].id==joint.b:result.parts[i]=updated;break
		current[joint.b]=updated
	for wire in result.get("wires",[]):
		var a: String=wire.a.part
		var b: String=wire.b.part
		if not previous.has(a) or not previous.has(b) or not current.has(a) or not current.has(b):continue
		var size_a:=dimensions(current[a])/dimensions(previous[a])
		var size_b:=dimensions(current[b])/dimensions(previous[b])
		var new_a:=pose(current[a]);new_a.basis=new_a.basis*Basis.from_scale(size_a)
		var new_b:=pose(current[b]);new_b.basis=new_b.basis*Basis.from_scale(size_b)
		var delta_a:=new_a*pose(previous[a]).affine_inverse()
		var delta_b:=new_b*pose(previous[b]).affine_inverse()
		if delta_a.is_equal_approx(Transform3D.IDENTITY) or not delta_a.is_equal_approx(delta_b):continue
		wire.points=wire.get("points",[]).map(func(point):return encode(delta_a*vector(point)))
	return result

## Frozen custom snapshots are merged only when their identities still refer
## to the same revision. Never silently replace a fabricated dependency.
static func insert_snapshot(design: Dictionary,source: Dictionary,offset: Vector3) -> Dictionary:
	var result:=design.duplicate(true)
	var ids: Array=source.parts.map(func(part):return part.id)
	var copied_parts:=copied(source,ids,offset)
	var definitions: Dictionary=result.get("definitions",{}).duplicate(true)
	for id in copied_parts.definitions:
		if definitions.has(id) and definitions[id]!=copied_parts.definitions[id]:return {}
		definitions[id]=copied_parts.definitions[id]
	result.definitions=definitions
	result.parts.append_array(copied_parts.parts)
	for key in ["groups","wires","joints"]:
		if not result.has(key):result[key]=[]
		result[key].append_array(copied_parts[key])
	result=with_contacts(result)
	return result if validate(result).is_empty() else {}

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
