extends RefCounted
## Bounded upright rigid assemblies in a planar workshop: gravity, floor
## contact, material friction, rolling traction, yaw and obstacle stops.
## A contact impulse exchanges momentum with the actual transmission inertia.
## Pitch/roll tumbling, deformable contacts and cable mechanics are outside this
## educational model. Construction transforms remain immutable.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const ROUND=["hinge","shaft","bearing","rotor","spur_gear","helical_gear","bevel_gear","worm","worm_wheel","internal_gear","dc_motor","generator","coil","solenoid","magnet","magnetic_core","commutator"]
const CONTACT_EPS:=0.00002
const MAX_CONTACT_STEP:=1.0/120.0
var blueprint: Dictionary={}
var mechanism: RefCounted
var bodies: Array=[]
var body_for: Dictionary={}
var parts: Dictionary={}
var floor_height:=0.0
var is_clear:=Callable()
var warnings: Array=[]
var _previous_angles: Dictionary={}
var _owners: Dictionary={}
var _joint_sources: Array=[]

func configure(design: Dictionary,runtime: RefCounted) -> void:
	blueprint=design
	mechanism=runtime
	parts.clear();bodies.clear();body_for.clear();_previous_angles.clear();_owners.clear();_joint_sources.clear()
	var adjacent:={}
	for part in blueprint.parts:parts[part.id]=part;adjacent[part.id]=[]
	var edges: Array=blueprint.attachments.duplicate()
	for edge in M.physical_connections(blueprint.parts,blueprint.get("joints",[])):
		if edge.get("kind","") in ["shaft","bearing","fixed","rotor","hinge","slider"]:edges.append(edge)
	for edge in edges:
		adjacent[edge.a].append(edge.b);adjacent[edge.b].append(edge.a)
	var visited:={}
	for part in blueprint.parts:
		if visited.has(part.id):continue
		var members: Array=[part.id]
		visited[part.id]=true
		var index:=0
		while index<members.size():
			for neighbor in adjacent[members[index]]:
				if not visited.has(neighbor):visited[neighbor]=true;members.append(neighbor)
			index+=1
		var mass:=0.0
		var center:=Vector3.ZERO
		for id in members:
			var component_mass:=M.mass(parts[id])
			mass+=component_mass
			center+=P.center(parts[id])*component_mass
		mass=maxf(mass,0.00001)
		center/=mass
		var yaw_inertia:=0.0
		for id in members:
			var piece: Dictionary=parts[id]
			var size:=P.dimensions(piece)
			var delta:=P.center(piece)-center
			yaw_inertia+=M.mass(piece)*((size.x*size.x+size.z*size.z)/12.0+delta.x*delta.x+delta.z*delta.z)
		var body:={"members":members,"offset":Vector3.ZERO,"velocity":Vector3.ZERO,"yaw":0.0,"yaw_velocity":0.0,"center":center,"mass":mass,"yaw_inertia":maxf(yaw_inertia,1e-10),"fixed":bodies.is_empty() and bool(blueprint.get("simulation",{}).get("fixed",true))}
		for id in members:body_for[id]=bodies.size()
		bodies.append(body)
	for id in parts:
		_owners[id]=mechanism.rotor_owner(id)
		if not str(_owners[id]).is_empty() and str(_owners[id]) not in _joint_sources:_joint_sources.append(str(_owners[id]))

func configure_environment(height: float,clearance: Callable=Callable()) -> void:
	floor_height=height
	is_clear=clearance

func body_transform(body: Dictionary) -> Transform3D:
	var basis:=Basis(Vector3.UP,float(body.yaw))
	return Transform3D(basis,body.center+body.offset-basis*body.center)

func world_pose(id: String,local: Transform3D) -> Transform3D:
	return body_transform(bodies[body_for[id]])*local

func capture_before_advance() -> void:
	_previous_angles.clear()
	for id in _joint_sources:_previous_angles[id]=mechanism.angular_position(id)

static func friction(part: Dictionary) -> float:
	# Deliberate educational dry-contact coefficients, not engineering ratings.
	match str(part.get("material","steel")):
		"rubber","silicone":return 0.85
		"softwood","hardwood","plywood","bamboo","cork":return 0.55
		"ptfe":return 0.08
		"glass","ceramic":return 0.25
		_:return 0.4

static func support_point(part: Dictionary,pose: Transform3D,direction: Vector3) -> Vector3:
	var size:=P.dimensions(part)
	if str(part.type) in ROUND:
		var shaft:=pose.basis.y
		var radial:=direction-shaft*direction.dot(shaft)
		return pose.origin+shaft*signf(direction.dot(shaft))*size.y*0.5+(radial.normalized()*size.x*0.5 if radial.length_squared()>1e-12 else Vector3.ZERO)
	var result:=pose.origin
	for axis in 3:result+=pose.basis[axis]*signf(direction.dot(pose.basis[axis]))*size[axis]*0.5
	return result

static func shape_bounds(part: Dictionary,pose: Transform3D) -> AABB:
	var size:=P.dimensions(part)
	if str(part.type) not in ROUND:return pose*AABB(-size*0.5,size)
	var extent:=Vector3.ZERO
	for axis in 3:
		var cosine:=absf(pose.basis.y[axis])
		extent[axis]=size.x*0.5*sqrt(maxf(0.0,1.0-cosine*cosine))+size.y*0.5*cosine
	return AABB(pose.origin-extent,extent*2.0)

func _bounds(body: Dictionary,poses: Dictionary) -> AABB:
	var first:=true
	var result:=AABB()
	var transform:=body_transform(body)
	for id in body.members:
		var piece: Dictionary=parts[id]
		var box:=shape_bounds(piece,transform*poses[id])
		result=box if first else result.merge(box)
		first=false
	return result

func advance(delta: float) -> void:
	if not is_finite(delta) or delta<=0.0:return
	warnings.clear()
	var poses: Dictionary=mechanism.poses()
	_stop_fixed_floor_penetration(poses)
	poses=mechanism.poses()
	var changed:=false
	var remaining:=minf(delta,0.1)
	while remaining>1e-9:
		var dt:=minf(remaining,MAX_CONTACT_STEP)
		for body in bodies:
			var before: Vector3=body.offset
			var before_yaw:=float(body.yaw)
			_step_body(body,poses,dt)
			if is_clear.is_valid() and not bool(is_clear.call(_bounds(body,poses))):
				body.offset=before;body.yaw=before_yaw;body.velocity=Vector3.ZERO;body.yaw_velocity=0.0
				if "An assembly has reached a workshop obstacle." not in warnings:warnings.append("An assembly has reached a workshop obstacle.")
			if not before.is_equal_approx(body.offset) or not is_equal_approx(before_yaw,float(body.yaw)):changed=true
		_resolve_body_contacts(poses)
		remaining-=dt
	# A moving arm can carry a gear into or out of engagement even when its
	# parent body is fixed. Recompile after contacts using actual runtime poses.
	if (changed and bodies.size()>1) or not mechanism._followers.is_empty():
		var actual: Array=[]
		for source in blueprint.parts:
			var piece: Dictionary=source.duplicate(true)
			var pose:=world_pose(piece.id,poses[piece.id])
			piece.position=P.encode(pose.origin);piece.rotation=P.encode(pose.basis.get_euler()*180.0/PI)
			actual.append(piece)
		mechanism.update_spatial_parts(actual)

func _stop_fixed_floor_penetration(poses: Dictionary) -> void:
	var blocked:={}
	for id in parts:
		var body: Dictionary=bodies[body_for[id]]
		var owner:=str(_owners[id])
		if not body.fixed or owner.is_empty() or not _previous_angles.has(owner):continue
		# Round rotor supports do not change during rotation about their axis.
		if owner==id and str(parts[id].type) in ROUND:continue
		var low:=support_point(parts[id],world_pose(id,poses[id]),Vector3.DOWN).y
		if low>=floor_height-CONTACT_EPS:continue
		blocked[owner]=true
	for owner in blocked:
		var safe:=float(_previous_angles[owner])
		var hit: float=mechanism.angular_position(owner)
		# Find the last nonpenetrating pose, then impose a zero-speed contact.
		for _iteration in 12:
			var probe: float=(safe+hit)*0.5
			mechanism.stop_at_angle(owner,probe)
			var candidate: Dictionary=mechanism.poses()
			var clear:=true
			for id in parts:
				if str(_owners[id])!=owner:continue
				if support_point(parts[id],world_pose(id,candidate[id]),Vector3.DOWN).y<floor_height-CONTACT_EPS:clear=false;break
			if clear:safe=probe
			else:hit=probe
		mechanism.stop_at_angle(owner,safe)
		warnings.append("Mechanical contact with the floor: "+str(parts[owner].name))

func _step_body(body: Dictionary,poses: Dictionary,dt: float) -> void:
	var gravity:=float(blueprint.get("simulation",{}).get("gravity",9.81))
	if not body.fixed:
		body.velocity.y-=gravity*dt
		body.offset+=body.velocity*dt
		body.yaw+=float(body.yaw_velocity)*dt
	var lowest:=INF
	var contacts: Array=[]
	for id in body.members:
		var pose:=world_pose(id,poses[id])
		var point:=support_point(parts[id],pose,Vector3.DOWN)
		if point.y<lowest:lowest=point.y
		contacts.append({"id":id,"point":point,"pose":pose})
	if lowest>floor_height+CONTACT_EPS:return
	if not body.fixed and lowest<floor_height:
		body.offset.y+=floor_height-lowest
		for contact in contacts:contact.point.y+=floor_height-lowest
		lowest=floor_height
	contacts=contacts.filter(func(c):return c.point.y<=floor_height+CONTACT_EPS)
	var supported_mass:=float(body.mass)/float(maxi(1,contacts.size()))
	for contact in contacts:
		var id:=str(contact.id)
		var point: Vector3=contact.point
		var center: Vector3=body.center+body.offset
		var radius:=point-center
		var owner:=str(_owners[id])
		var rotary_axis:=Vector3.ZERO
		var arm:=Vector3.ZERO
		var rotor_inverse:=0.0
		var omega:=0.0
		if not owner.is_empty():
			var rotary_pose:=world_pose(owner,poses[owner])
			rotary_axis=rotary_pose.basis.y
			arm=point-rotary_pose.origin
			rotor_inverse=mechanism.inverse_inertia(owner)
			omega=mechanism.angular_velocity(owner)
		var inverse_mass:=0.0 if body.fixed else 1.0/float(body.mass)
		var normal_lever:=rotary_axis.dot(arm.cross(Vector3.UP))
		var normal_speed:=float(body.velocity.y)+omega*normal_lever
		var denominator:=inverse_mass+normal_lever*normal_lever*rotor_inverse
		var normal_impulse:=0.0
		if denominator>1e-12 and normal_speed<0.0:
			normal_impulse=-normal_speed/denominator
			if not body.fixed:body.velocity.y+=normal_impulse*inverse_mass
			if not owner.is_empty():mechanism.apply_impulse(owner,normal_lever*normal_impulse)
		# Standing contact still supports weight when its velocity is zero.
		var friction_limit:=friction(parts[id])*maxf(normal_impulse,supported_mass*gravity*dt)
		if friction_limit<=0.0:continue
		var tangent:=rotary_axis.cross(Vector3.UP)
		if tangent.length_squared()<0.001:
			# A chassis foot or vertical shaft slides with ordinary dry friction.
			var planar: Vector3=body.velocity+Vector3.UP.cross(radius)*float(body.yaw_velocity)
			planar.y=0.0
			if planar.length_squared()>1e-12:tangent=-planar.normalized()
			else:continue
		else:tangent=tangent.normalized()
		var normal_side:=Vector3.UP.cross(tangent)
		var longitudinal:=_contact_impulse(body,owner,point,arm,rotary_axis,tangent,dt)
		var lateral:=_contact_impulse(body,"",point,Vector3.ZERO,Vector3.ZERO,normal_side,dt)
		var requested:=Vector2(longitudinal,lateral)
		if requested.length()>friction_limit:requested=requested.normalized()*friction_limit
		var impulse:=tangent*requested.x+normal_side*requested.y
		if not body.fixed:
			body.velocity+=impulse/float(body.mass)
			body.yaw_velocity+=radius.cross(impulse).y/float(body.yaw_inertia)
		if not owner.is_empty():mechanism.apply_impulse(owner,rotary_axis.dot(arm.cross(tangent))*requested.x)
	if not body.fixed:
		# Round-off cannot leave a resting body slowly sinking or gaining speed.
		if absf(float(body.velocity.y))<0.000001:body.velocity.y=0.0
		body.velocity=body.velocity.limit_length(50.0)
		body.yaw_velocity=clampf(float(body.yaw_velocity),-40.0,40.0)

func _contact_impulse(body: Dictionary,owner: String,point: Vector3,arm: Vector3,rotary_axis: Vector3,direction: Vector3,_dt: float) -> float:
	var lever: Vector3=point-(body.center+body.offset)
	var yaw_arm:=lever.cross(direction).y
	var inverse_mass:=0.0 if body.fixed else 1.0/float(body.mass)
	var inverse_yaw:=0.0 if body.fixed else 1.0/float(body.yaw_inertia)
	var inverse_rotor: float=0.0 if owner.is_empty() else mechanism.inverse_inertia(owner)
	var rotor_lever:=rotary_axis.dot(arm.cross(direction))
	var velocity: Vector3=body.velocity+Vector3.UP.cross(lever)*float(body.yaw_velocity)
	var slip: float=velocity.dot(direction)+(0.0 if owner.is_empty() else mechanism.angular_velocity(owner)*rotor_lever)
	var denominator:=inverse_mass+yaw_arm*yaw_arm*inverse_yaw+rotor_lever*rotor_lever*inverse_rotor
	return -slip/denominator if denominator>1e-12 else 0.0

func _resolve_body_contacts(poses: Dictionary) -> void:
	# Broad phase on connected assemblies, then exact oriented boxes on their
	# constituents. Valid shaft/bore and gear-tooth engagements remain allowed.
	var spatial: Array=[]
	for body in bodies:spatial.append({"body":body,"bounds":_bounds(body,poses)})
	spatial.sort_custom(func(a,b):return a.bounds.position.x<b.bounds.position.x)
	for i in spatial.size():
		for j in range(i+1,spatial.size()):
			if spatial[j].bounds.position.x>=spatial[i].bounds.end.x:break
			var a: Dictionary=spatial[i].body
			var b: Dictionary=spatial[j].body
			if a.fixed and b.fixed:continue
			var ab: AABB=spatial[i].bounds
			var bb: AABB=spatial[j].bounds
			if not ab.intersects(bb):continue
			var overlap:=AABB()
			var found:=false
			for aid in a.members:
				var ap: Dictionary=parts[aid].duplicate(true)
				var at:=world_pose(aid,poses[aid]);ap.position=P.encode(at.origin);ap.rotation=P.encode(at.basis.get_euler()*180.0/PI)
				for bid in b.members:
					var bp: Dictionary=parts[bid].duplicate(true)
					var bt:=world_pose(bid,poses[bid]);bp.position=P.encode(bt.origin);bp.rotation=P.encode(bt.basis.get_euler()*180.0/PI)
					if M.allowed_overlap(ap,bp) or P.relation(ap,bp)!=1:continue
					overlap=P.world_bounds(ap).intersection(P.world_bounds(bp));found=true;break
				if found:break
			if not found:continue
			var axis:=0
			if overlap.size.y<overlap.size.x:axis=1
			if overlap.size.z<overlap.size[axis]:axis=2
			var normal:=Vector3.ZERO
			normal[axis]=1.0 if ab.get_center()[axis]>=bb.get_center()[axis] else -1.0
			var inv_a:=0.0 if a.fixed else 1.0/float(a.mass)
			var inv_b:=0.0 if b.fixed else 1.0/float(b.mass)
			var correction:=normal*(overlap.size[axis]+CONTACT_EPS)/(inv_a+inv_b)
			if not a.fixed:a.offset+=correction*inv_a
			if not b.fixed:b.offset-=correction*inv_b
			var relative: float=(a.velocity-b.velocity).dot(normal)
			if relative<0.0:
				var impulse:=-relative/(inv_a+inv_b)
				if not a.fixed:a.velocity+=normal*impulse*inv_a
				if not b.fixed:b.velocity-=normal*impulse*inv_b
			if "Loose assemblies have made physical contact." not in warnings:warnings.append("Loose assemblies have made physical contact.")
