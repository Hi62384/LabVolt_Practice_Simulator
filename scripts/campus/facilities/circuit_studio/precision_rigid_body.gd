extends RefCounted
## Free-body angular momentum and point impulse response. The existing
## upright native kernel remains the fast path for older blueprints.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")

static func inertia(members: Array,parts: Dictionary,center: Vector3) -> Basis:
	var tensor:=Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)
	for id in members:
		var part: Dictionary=parts[id]
		var mass:=M.mass(part)
		var size:=P.dimensions(part)
		var r:=P.center(part)-center
		var diag:=Vector3(size.y*size.y+size.z*size.z,size.x*size.x+size.z*size.z,size.x*size.x+size.y*size.y)*(mass/12.0)
		# Circular rotors use their cylindrical inertia instead of a box.
		if part.type in M.ROTARY or part.type in M.FLUID_TYPES or part.type in ["bearing","magnet","magnetic_core","commutator"]:
			var rx:=size.x*.5;var rz:=size.z*.5
			diag=Vector3(mass*(3.0*rz*rz+size.y*size.y)/12.0,mass*(rx*rx+rz*rz)*.25,mass*(3.0*rx*rx+size.y*size.y)/12.0)
		var basis:=P.orientation(part)
		var local:=basis*Basis(Vector3(diag.x,0,0),Vector3(0,diag.y,0),Vector3(0,0,diag.z))*basis.transposed()
		for i in 3:
			var col:=Vector3.ZERO
			col[i]=r.length_squared()
			tensor[i]=tensor[i]+local[i]+(col-r*r[i])*mass
	# Normalize before inversion: small legitimate precision parts have
	# determinants below the engine's absolute epsilon in SI units.
	for i in 3:
		var col: Vector3=tensor[i]
		col[i]+=1e-10
		tensor[i]=col
	return tensor

static func inverse_tensor(tensor: Basis) -> Basis:
	var scale:=maxf(tensor.x.length(),maxf(tensor.y.length(),tensor.z.length()))
	scale=maxf(scale,1e-10)
	var normalized:=Basis(tensor.x/scale,tensor.y/scale,tensor.z/scale)
	var inv:=normalized.inverse()
	return Basis(inv.x/scale,inv.y/scale,inv.z/scale)

static func configure(body: Dictionary,parts: Dictionary) -> void:
	body.rotation3d=Basis.IDENTITY
	body.omega3d=Vector3.ZERO
	body.sleep_time=0.0
	update_inertia(body,parts)

static func update_inertia(body: Dictionary,parts: Dictionary) -> void:
	body.inertia3d=inertia(body.members,parts,body.center)
	body.inverse3d=inverse_tensor(body.inertia3d)

static func angular(body: Dictionary) -> Vector3:
	return body.omega3d if body.get("spatial",false) else Vector3.UP*float(body.yaw_velocity)

static func inverse_world(body: Dictionary) -> Basis:
	if body.fixed:return Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)
	if not body.get("spatial",false):return Basis(Vector3.ZERO,Vector3.UP/float(body.yaw_inertia),Vector3.ZERO)
	var orientation: Basis=body.rotation3d
	var inverse_local: Basis=body.inverse3d
	return orientation*inverse_local*orientation.transposed()

static func velocity_at(body: Dictionary,point: Vector3) -> Vector3:
	return Vector3(body.velocity)+angular(body).cross(point-(Vector3(body.center)+Vector3(body.offset)))

static func effective_mass(body: Dictionary,point: Vector3,direction: Vector3) -> float:
	if body.fixed:return 0.0
	var arm: Vector3=(point-(Vector3(body.center)+Vector3(body.offset))).cross(direction)
	return 1.0/float(body.mass)+arm.dot(inverse_world(body)*arm)

static func angular_impulse(body: Dictionary,impulse: Vector3) -> void:
	if body.fixed:return
	if body.get("spatial",false):
		body.omega3d=(Vector3(body.omega3d)+inverse_world(body)*impulse).limit_length(40.0)
		if impulse.length_squared()>1e-20:body.sleeping=false;body.sleep_time=0.0
	else:body.yaw_velocity=clampf(float(body.yaw_velocity)+impulse.y/float(body.yaw_inertia),-40.0,40.0)

static func impulse(body: Dictionary,point: Vector3,value: Vector3) -> void:
	if body.fixed:return
	body.velocity=(Vector3(body.velocity)+value/float(body.mass)).limit_length(50.0)
	angular_impulse(body,(point-(Vector3(body.center)+Vector3(body.offset))).cross(value))

static func integrate(body: Dictionary,gravity: float,dt: float) -> void:
	if body.fixed:return
	body.velocity.y-=gravity*dt
	body.offset+=Vector3(body.velocity)*dt
	var omega: Vector3=body.omega3d
	var speed:=omega.length()
	if speed<1e-9:return
	var orientation: Basis=body.rotation3d
	# Preserve angular momentum as the principal axes rotate.
	var inertia_local: Basis=body.inertia3d
	var momentum: Vector3=orientation*inertia_local*orientation.transposed()*omega
	body.rotation3d=(Basis(omega/speed,speed*dt)*orientation).orthonormalized()
	body.omega3d=(inverse_world(body)*momentum).limit_length(40.0)

## A face/edge contact manifold gives spatial boxes stable resting support
## and preserves the actual torque when a tilted corner strikes first.
static func floor_points(shape: Dictionary,tolerance: float=.00002) -> Array[Vector3]:
	var best:=P.shape_point(shape,Vector3.DOWN)
	var points: Array[Vector3]=[]
	var basis: Basis=shape.basis
	var center: Vector3=shape.center
	var h: Vector3=shape.half
	if shape.get("sphere",false):return [best]
	if shape.get("round",false):
		var axial:=absf(basis.y.y)
		if axial>1.0-1e-6:
			var cap:=center+basis.y*(-signf(basis.y.y)*h.y)
			for direction in [basis.x,-basis.x,basis.z,-basis.z]:
				points.append(cap+Vector3(direction)*h.x)
		elif axial<1e-6:
			points.append(best+basis.y*h.y);points.append(best-basis.y*h.y)
		else:points.append(best)
		return points
	if shape.has("vertices"):
		for vertex in shape.vertices:
			var point: Vector3=center+basis*vertex
			if point.y<=best.y+tolerance:points.append(point)
	else:
		for bit in 8:
			var local:=Vector3(h.x if bit&1 else -h.x,h.y if bit&2 else -h.y,h.z if bit&4 else -h.z)
			var point:=center+basis*local
			if point.y<=best.y+tolerance:points.append(point)
	if points.is_empty():points.append(best)
	return points
