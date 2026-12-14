extends RefCounted
const RopeRoute=preload("res://scripts/campus/facilities/circuit_studio/precision_rope_route.gd")
const Electrical=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Rigid=preload("res://scripts/campus/facilities/circuit_studio/precision_rigid_body.gd")
const Strand=preload("res://scripts/campus/facilities/circuit_studio/precision_strand_solver.gd")
const CCD=preload("res://scripts/campus/facilities/circuit_studio/precision_spatial_ccd.gd")
## Bounded upright rigid assemblies in a planar workshop: gravity, floor
## contact, material friction, rolling traction, yaw and obstacle stops.
## A contact impulse exchanges momentum with the actual transmission inertia.
## Optional free-body 3D angular motion uses compound inertia and point impulses.
## The upright native kernel remains available. Construction transforms are immutable.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const Magnetics=preload("res://scripts/campus/facilities/circuit_studio/precision_magnetics.gd")
const Structure=preload("res://scripts/campus/facilities/circuit_studio/precision_structural.gd")
const Sweep=preload("res://scripts/campus/facilities/circuit_studio/precision_transform.gd")
const ROUND=["hinge","shaft","bearing","rotor","spur_gear","helical_gear","bevel_gear","face_gear","worm","worm_wheel","internal_gear","dc_motor","generator","coil","solenoid","magnet","magnetic_core","commutator"]
const CONTACT_EPS:=0.00002
# Suppress tiny settling impacts, not real material-dependent rebounds.
const REBOUND_THRESHOLD:=0.4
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
var _simple_bodies: Array=[]
var _complex_bodies: Array=[]
var _fast_kernel: RefCounted
var _spatial_component_count:=0
var _simple_awake:=true
var magnetics:=Magnetics.new()
var magnetic_loads: Dictionary={}
var magnetic_signals: Dictionary={}
var structure:=Structure.new()
var grab_loads: Dictionary={}
var contact_loads: Dictionary={}
var _linear_sources: Array=[]
var _previous_linear: Dictionary={}
var _previous_linear_poses: Dictionary={}
var _structural_edges: Array=[]
var flexible_links: Array=[]
var passive_guides: Array=[]
var guide_readings: Dictionary={}
var friction_readings: Dictionary={}

func _record_friction(id: String,surface: String,coefficient: float,normal: float,tangent: float,speed: float,dt: float,sliding: bool) -> void:
	var reading: Dictionary=friction_readings.get(id,{})
	friction_readings[id]={"friction_surface":surface,"friction_static":coefficient,"friction_kinetic":coefficient*.8,"friction_normal":float(reading.get("friction_normal",0.0))+normal/maxf(dt,1e-6),"friction_force":float(reading.get("friction_force",0.0))+tangent/maxf(dt,1e-6),"friction_speed":speed,"friction_state":"Sliding" if sliding else ("Sticking" if tangent>1e-9 else "Resting")}
var flexible_readings: Dictionary={}
var cable_links: Array=[]
var cable_readings: Dictionary={}
var cable_routes: Dictionary={}
var disabled_cables: Dictionary={}
var strands:=Strand.new()
var strand_links: Dictionary={}
var strand_enabled:=false
const MAX_FRAGMENTS:=64
const FRACTURE_ENERGY={"glass":30.0,"ceramic":60.0,"concrete":150.0,"acrylic":300.0}
var fracture_enabled:=false
var fracture_geometry: Dictionary={}
var fracture_roots: Dictionary={}
var fracture_depth: Dictionary={}
var fracture_pending: Dictionary={}
var fracture_serial:=0
var flexible_loads: Dictionary={}
var _topology_dirty:=false

func release_native() -> void:
	if is_instance_valid(_fast_kernel):_fast_kernel.call("Release")
	_fast_kernel=null

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and is_instance_valid(_fast_kernel):
		_fast_kernel.call("Release")
		_fast_kernel=null

func configure(design: Dictionary,runtime: RefCounted) -> void:
	release_native()
	blueprint=design
	mechanism=runtime
	magnetics.configure(design)
	magnetic_loads.clear();magnetic_signals.clear();grab_loads.clear();contact_loads.clear();friction_readings.clear()
	_linear_sources.clear();_previous_linear.clear();_previous_linear_poses.clear();_topology_dirty=false
	parts.clear();bodies.clear();body_for.clear();_previous_angles.clear();_owners.clear();_joint_sources.clear();_simple_bodies.clear();_complex_bodies.clear()
	_spatial_component_count=0
	_simple_awake=true
	var adjacent:={}
	for part in blueprint.parts:
		parts[part.id]=part;adjacent[part.id]=[]
		if part.type in ["rack","solenoid","magnetic_core"]+M.CYLINDERS:_linear_sources.append(part.id)
		if str(part.type) in M.ROTARY or str(part.type) in ["bearing","rack","commutator"]:_spatial_component_count+=1
	flexible_links.clear();flexible_readings.clear();passive_guides.clear();guide_readings.clear()
	strands.clear();strand_links.clear()
	strand_enabled=bool(design.get("simulation",{}).get("strand_physics",false))
	fracture_enabled=bool(design.get("simulation",{}).get("fracture_physics",false))
	fracture_geometry.clear();fracture_roots.clear();fracture_depth.clear();fracture_pending.clear();flexible_loads.clear();fracture_serial=0
	var wired:=Electrical.wired_ids(design) if fracture_enabled else {}
	var guides: Dictionary={}
	for joint in blueprint.get("joints",[]):
		if joint.kind=="rope_guide":
			if not guides.has(joint.a):guides[joint.a]=[]
			guides[joint.a].append(joint.b)
	for joint in blueprint.get("joints",[]):
		if joint.kind not in ["rope","spring","damper"]:continue
		var hook: Dictionary=parts[joint.a];var other: Dictionary=parts[joint.b]
		var guide_ids: Array=guides.get(joint.a,[]) if joint.kind=="rope" else []
		var route_guides: Array=[]
		for guide_id in guide_ids:route_guides.append(RopeRoute.guide(parts[guide_id]))
		var route:=RopeRoute.solve(P.center(hook),P.center(other),route_guides)
		var rest:=float(hook.parameters.link_length)
		var taut:=float(route.get("length",P.center(hook).distance_to(P.center(other))))
		# A zero-length request means fit the installed route. Positive values
		# are the authored inextensible length, even if the user has moved an
		# anchor after installation. Never silently stretch the saved rope.
		if rest<=0.0:rest=taut
		var link: Dictionary={"a":joint.a,"b":joint.b,"kind":joint.kind,"rest":rest,"stiffness":float(hook.parameters.spring),"damping":float(hook.parameters.damping),"limit":float(hook.parameters.max_force),"breaking":float(hook.parameters.get("break_force",250.0)),"guides":guide_ids,"active_guides":guide_ids.duplicate(),"signs":route.get("signs",[]),"broken":false}
		var strand_id: String="rope:"+str(joint.a)+":"+str(joint.b)
		if strand_enabled and joint.kind=="rope" and guide_ids.is_empty() and rest>.001:
			if strands.add(strand_id,[P.center(hook),P.center(other)],rest,.002,.018,float(link.stiffness),float(link.limit),float(link.breaking)):
				link.strand=strand_id;strand_links[strand_id]=link
		flexible_links.append(link)
	var edges: Array=blueprint.attachments.duplicate()
	for edge in M.physical_connections(blueprint.parts,blueprint.get("joints",[])):
		if edge.get("kind","") in ["shaft","bearing","fixed","rotor","hinge","slider","crank"]:edges.append(edge)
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
		var brittle:=false
		if fracture_enabled and not body.fixed and members.size()==1:
			var id: String=members[0]
			var candidate: Dictionary=parts[id]
			brittle=candidate.type=="structural_block" and FRACTURE_ENERGY.has(candidate.material) and not wired.has(id)
			if brittle:
				for joint in design.get("joints",[]):
					if joint.a==id or joint.b==id:brittle=false;break
			if brittle:fracture_roots[id]=id;fracture_depth[id]=0
		body.spatial=not body.fixed and (bool(blueprint.get("simulation",{}).get("spatial",false)) or brittle)
		if body.spatial:Rigid.configure(body,parts)
		_cache_spatial_dimensions(body)
		for id in members:body_for[id]=bodies.size()
		bodies.append(body)
	for id in parts:
		_owners[id]=mechanism.rotor_owner(id)
		if not str(_owners[id]).is_empty() and str(_owners[id]) not in _joint_sources:_joint_sources.append(str(_owners[id]))
	for guide in M.guide_links(blueprint.parts):
		var rail_body: int=body_for[guide.a]
		var moving_body: int=body_for[guide.b]
		if rail_body==moving_body or (bodies[rail_body].fixed and bodies[moving_body].fixed):continue
		guide.failed=false
		guide.reaction=Vector3.ZERO
		guide.moment=Vector3.ZERO
		guide.relative_basis=P.orientation(parts[guide.a]).inverse()*P.orientation(parts[guide.b])
		passive_guides.append(guide)
		for index in [rail_body,moving_body]:
			var body: Dictionary=bodies[index]
			if not body.fixed and not body.spatial:body.spatial=true;Rigid.configure(body,parts)
	var poses: Dictionary=mechanism.poses()
	_structural_edges=edges.duplicate(true)
	structure.configure(design,bodies,parts,edges)
	var config:=PackedFloat64Array()
	var state:=PackedFloat64Array()
	for body in bodies:
		var simple: bool=not structure.active_bodies.has(body_for[body.members[0]]) and body.members.all(func(id):return str(_owners[id]).is_empty() and parts[id].type not in ["rack","magnetic_core","solenoid","servo"]+M.CYLINDERS)
		simple=simple and not body.spatial
		body.simple=simple;body.sleeping=false
		if not simple:_complex_bodies.append(body);continue
		var bounds:=_bounds(body,poses)
		body.rest_bounds=bounds;body.bounds=bounds;body.kernel_index=_simple_bodies.size()
		var coefficient:=1.0
		var rebound:=1.0
		body.floor_members=[]
		for id in body.members:
			if parts[id].type=="physical_input":continue
			# Only members touching the lowest support determine rebound. A
			# decorative part or an added passive shaft above the feet cannot
			# change the effective material of the floor contact.
			var support:=support_point(parts[id],world_pose(id,poses[id]),Vector3.DOWN)
			if support.y<=bounds.position.y+CONTACT_EPS:
				body.floor_members.append(id)
				coefficient=minf(coefficient,friction(parts[id]))
				rebound=minf(rebound,Materials.restitution(str(parts[id].material)))
		body.friction=coefficient
		body.restitution=rebound if rebound<1.0 else 0.0
		body.yaw_drag=coefficient*float(body.mass)*Vector2(bounds.size.x,bounds.size.z).length()*0.25/float(body.yaw_inertia)
		_simple_bodies.append(body)
		var center:=bounds.get_center()
		config.append_array(PackedFloat64Array([1.0 if body.fixed else 0.0,coefficient,bounds.position.y,body.center.x,body.center.z,center.x,center.y,center.z,bounds.size.x*0.5,bounds.size.y*0.5,bounds.size.z*0.5,body.yaw_drag,body.restitution]))
		for _i in 15:state.append(0.0)
	if ClassDB.class_exists("CSharpScript") and not _simple_bodies.is_empty():
		var script: Variant=load("res://scripts/electronics/PrecisionEnvironmentKernel.cs")
		if script!=null and script.can_instantiate():
			_fast_kernel=script.new()
			_fast_kernel.call("Configure",config,state)

## Wire routing lengths and local terminals are compiled once. Inter-body
## cables are massless, tension-only elastic constraints; no segment contacts.
## Constants are an educational stranded-copper/insulation approximation.
func configure_cables(definitions: Dictionary) -> void:
	cable_links.clear();cable_readings.clear();cable_routes.clear();disabled_cables.clear()
	if not bool(blueprint.get("simulation",{}).get("physical_cables",false)) and not strand_enabled:return
	for wire in blueprint.get("wires",[]):
		var a: Dictionary=parts[wire.a.part];var b: Dictionary=parts[wire.b.part]
		var pa:=Electrical.terminal_position(a,str(wire.a.pin),definitions)
		var pb:=Electrical.terminal_position(b,str(wire.b.pin),definitions)
		if not pa.is_finite() or not pb.is_finite():continue
		var previous:=pa
		var length:=0.0
		for bend in wire.points:
			var point:=P.vector(bend)
			length+=previous.distance_to(point)
			previous=point
		length+=previous.distance_to(pb)
		var rest:=maxf(length,.001)*1.02
		var area:=PI*pow(maxf(.0001,float(wire.thickness))*.3,2)
		var cable: Dictionary={"id":wire.id,"a":a.id,"b":b.id,"local_a":P.pose(a).affine_inverse()*pa,"local_b":P.pose(b).affine_inverse()*pb,"rest":rest,"initial_a":pa,"initial_b":pb,"stiffness":2.0e9*area/rest,"breaking":maxf(.001,1.5e8*area),"broken":false}
		# Same-body endpoints on different rotors still need physical slack.
		var moving: bool=body_for[a.id]!=body_for[b.id] or str(_owners[a.id])!=str(_owners[b.id])
		if strand_enabled and moving:
			var seed: Array=[pa]
			for bend in wire.points:seed.append(P.vector(bend))
			seed.append(pb)
			var strand_id:=str(wire.id)
			if strands.add(strand_id,seed,rest,float(wire.thickness)*.5,area*8960.0,float(cable.stiffness),float(cable.breaking),float(cable.breaking)):
				cable.strand=strand_id;strand_links[strand_id]=cable
		cable_links.append(cable)

func _cable_inverse(id: String,point: Vector3,axis: Vector3,poses: Dictionary) -> float:
	var inverse:=Rigid.effective_mass(bodies[body_for[id]],point,axis)
	var owner:=str(mechanism.rotor_owner(id))
	if not owner.is_empty():
		var pivot:=world_pose(owner,poses[owner])
		var lever:=pivot.basis.y.dot((point-pivot.origin).cross(axis))
		inverse+=lever*lever*mechanism.inverse_inertia(owner)
	return inverse

func _apply_cables(poses: Dictionary,dt: float) -> void:
	cable_readings.clear()
	var touched: Dictionary={}
	for cable in cable_links:
		if cable.has("strand"):continue
		var id: String=cable.id
		var electrical_failed:=bool(disabled_cables.get(id,false))
		var was_broken:=bool(cable.broken)
		if body_for[cable.a]==body_for[cable.b]:continue
		var a:=world_pose(cable.a,poses[cable.a])*Vector3(cable.local_a)
		var b:=world_pose(cable.b,poses[cable.b])*Vector3(cable.local_b)
		var span:=b-a
		var length:=span.length()
		var extension:=maxf(0.0,length-float(cable.rest))
		var strain:=extension/float(cable.rest)
		var force:=0.0
		if not electrical_failed and not cable.broken and length>1e-8 and extension>0.0:
			var direction:=span/length
			var inverse:=_cable_inverse(cable.a,a,direction,poses)+_cable_inverse(cable.b,b,direction,poses)
			var k:=float(cable.stiffness)
			var damping:=2.0*sqrt(k/maxf(inverse,1e-9))*.35
			var rate:=(_link_velocity(cable.b,b,poses)-_link_velocity(cable.a,a,poses)).dot(direction)
			force=maxf(0.0,(k*extension+damping*rate)/(1.0+inverse*(dt*damping+dt*dt*k)))
			if strain>.12 or force>float(cable.breaking):
				cable.broken=true;force=0.0
			else:
				_apply_link_force(cable.a,a,direction*force,poses,dt,false)
				_apply_link_force(cable.b,b,-direction*force,poses,dt,false)
				touched[body_for[cable.a]]=true;touched[body_for[cable.b]]=true
		cable_readings[id]={"tension":force,"strain":strain,"length":length,"rest_length":cable.rest,"mechanically_broken":bool(cable.broken)}
		if cable.broken and not was_broken:
			warnings.append("Electrical cable pulled apart: "+id.right(4))
	# Upload each changed body once rather than once per connected cable.
	for index in touched:
		var body: Dictionary=bodies[index]
		if not body.fixed:_sync_simple_body(body)

## Cheap render-only slack arc; physical reaction comes from the constraint,
## not from visual mesh nodes. Preserve original bends until endpoints move.
func update_cable_routes(poses: Dictionary) -> void:
	cable_routes.clear()
	for cable in cable_links:
		if cable.has("strand"):
			var reading: Dictionary=strands.readings.get(cable.strand,{})
			if not reading.is_empty():
				var bends: Array=[]
				var route: Array=reading.points
				for i in range(1,route.size()-1):bends.append(P.encode(route[i]))
				cable_routes[cable.id]=bends
			continue
		if body_for[cable.a]==body_for[cable.b]:continue
		var a:=world_pose(cable.a,poses[cable.a])*Vector3(cable.local_a)
		var b:=world_pose(cable.b,poses[cable.b])*Vector3(cable.local_b)
		if a.distance_squared_to(cable.initial_a)+b.distance_squared_to(cable.initial_b)<1e-10:continue
		var length:=a.distance_to(b)
		var slack:=maxf(0.0,float(cable.rest)-length)
		var sag:=minf(length*.5,sqrt(slack*maxf(length,.001)*.5))
		var bends: Array=[]
		for index in range(1,6):
			var t:=float(index)/6.0
			var point:=a.lerp(b,t)+Vector3.DOWN*sag*sin(PI*t)
			point.y=maxf(floor_height,point.y)
			bends.append(P.encode(point))
		cable_routes[cable.id]=bends

func configure_environment(height: float,clearance: Callable=Callable()) -> void:
	var previous:=floor_height
	floor_height=height
	is_clear=clearance
	if is_equal_approx(previous,height):return
	_simple_awake=true
	for body in _complex_bodies:
		if body.get("spatial",false):body.sleeping=false;body.sleep_time=0.0
	if height<=previous:return
	# Changing the workshop floor is a geometry correction, not a physical
	# collision at the body's incoming speed. Project penetrating free
	# bodies onto the raised support without manufacturing a bounce.
	var poses: Dictionary=mechanism.poses()
	for body in bodies:
		if body.fixed:continue
		var bottom: float=_bounds(body,poses).position.y
		if bottom>=floor_height:continue
		body.offset.y+=floor_height-bottom
		body.velocity.y=maxf(0.0,float(body.velocity.y))
		_sync_simple_body(body)

func body_transform(body: Dictionary) -> Transform3D:
	var basis: Basis=body.rotation3d if body.get("spatial",false) else Basis(Vector3.UP,float(body.yaw))
	return Transform3D(basis,body.center+body.offset-basis*body.center)

func world_pose(id: String,local: Transform3D) -> Transform3D:
	return body_transform(bodies[body_for[id]])*structure.adjustments.get(id,Transform3D.IDENTITY)*local

func capture_before_advance() -> void:
	_previous_angles.clear()
	for id in _joint_sources:_previous_angles[id]=mechanism.angular_position(id)
	if not _linear_sources.is_empty():
		_previous_linear.clear()
		for id in _linear_sources:_previous_linear[id]=mechanism.linear_position(id)
		_previous_linear_poses=mechanism.poses()

static func friction(part: Dictionary) -> float:
	return preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd").friction(str(part.get("material","steel")))

static func support_point(part: Dictionary,pose: Transform3D,direction: Vector3) -> Vector3:
	var best:=Vector3.ZERO;var highest:=-INF
	for shape in P.collision_shapes(part,pose,true,false):
		var point:=P.shape_point(shape,direction)
		if point.dot(direction)>highest:best=point;highest=point.dot(direction)
	return best

static func shape_bounds(part: Dictionary,pose: Transform3D) -> AABB:
	return P.physical_bounds(part,pose)

func motion_piece(id: String) -> Dictionary:
	var part: Dictionary=structure.piece(parts[id])
	if part.type=="servo":
		part=part.duplicate(false)
		part.actuator_angle=mechanism.angular_position(id)-deg_to_rad(float(part.parameters.initial_angle))
	elif part.type=="solenoid" or part.type in M.CYLINDERS:
		part=part.duplicate(false)
		part.actuator_displacement=float(mechanism.states[id].displacement)
	return part

func _bounds(body: Dictionary,poses: Dictionary) -> AABB:
	if body.get("simple",false) and body.has("bounds"):return body.bounds
	var first:=true
	var result:=AABB()
	var transform:=body_transform(body)
	for id in body.members:
		var piece:=motion_piece(id)
		if piece.type=="physical_input" and body.members.size()>1:continue
		var box:=shape_bounds(piece,transform*structure.adjustments.get(id,Transform3D.IDENTITY)*poses[id])
		result=box if first else result.merge(box)
		first=false
	return result

func advance(delta: float) -> void:
	if not is_finite(delta) or delta<=0.0:return
	warnings.clear()
	var poses: Dictionary=mechanism.poses()
	# Passive and stationary scenes do not rebuild the complete pose map
	# four more times merely to run empty actuator-sweep passes.
	var angular_moved:=false
	for id in _joint_sources:
		if _previous_angles.has(id) and absf(mechanism.angular_position(id)-float(_previous_angles[id]))>1e-12:
			angular_moved=true;break
	if angular_moved:
		_stop_fixed_floor_penetration(poses)
		poses=mechanism.poses()
		if is_clear.is_valid():
			_stop_obstacle_joint_penetration(poses)
			poses=mechanism.poses()
		_stop_component_joint_penetration(poses)
		poses=mechanism.poses()
	var linear_moved:=false
	for id in _linear_sources:
		if _previous_linear.has(id) and absf(mechanism.linear_position(id)-float(_previous_linear[id]))>=1e-10:
			linear_moved=true;break
	if linear_moved:
		_stop_linear_penetration(poses)
		poses=mechanism.poses()
	var changed:=false
	var remaining:=minf(delta,0.1)
	while remaining>1e-9:
		var dt:=minf(remaining,MAX_CONTACT_STEP if flexible_links.is_empty() and passive_guides.is_empty() else 0.002)
		flexible_loads.clear()
		_apply_magnetic_forces(poses,dt)
		_apply_flexible_forces(poses,dt)
		_apply_passive_guides(poses,dt,true)
		if not cable_links.is_empty():_apply_cables(poses,dt)
		if not strand_links.is_empty():_apply_strands(poses,dt)
		if _topology_dirty:
			structure.rebuild(blueprint,bodies,parts,_structural_edges)
			_topology_dirty=false
		structure.advance(self,poses,dt)
		if structure.deferred_solids>0 and not "Structural detail queued to preserve simulation performance." in warnings:warnings.append("Structural detail queued to preserve simulation performance.")
		contact_loads.clear();friction_readings.clear()
		if not structure.records.is_empty():poses=mechanism.poses()
		var before_spatial:=_capture_spatial_sweep(poses,dt)
		var substep_changed:=_step_simple_bodies(dt)
		for body in _complex_bodies:
			var before: Vector3=body.offset
			var before_yaw:=float(body.yaw)
			var spatial:=bool(body.get("spatial",false))
			var previous_basis: Basis=body.get("rotation3d",Basis.IDENTITY)
			var before_bounds:=_bounds(body,poses) if is_clear.is_valid() else AABB()
			if spatial:_step_spatial_body(body,poses,dt)
			else:_step_body(body,poses,dt)
			var angle:=float(body.yaw)-before_yaw
			if spatial:
				var next_basis: Basis=body.rotation3d
				angle=previous_basis.get_rotation_quaternion().angle_to(next_basis.get_rotation_quaternion())
			if is_clear.is_valid():
				var next_bounds:=_bounds(body,poses)
				var swept:=_body_sweep_bounds(before_bounds,next_bounds,angle)
				if spatial:
					# Include the offset from the compound center in the arc bound.
					var pivot: Vector3=body.center+body.offset
					var radius:=maxf(before_bounds.get_center().distance_to(pivot)+before_bounds.size.length()*.5,next_bounds.get_center().distance_to(pivot)+next_bounds.size.length()*.5)
					var grow:=radius*(1.0-cos(minf(absf(angle),PI)*.5))
					swept=before_bounds.merge(next_bounds).grow(grow)
				if not bool(is_clear.call(swept)):
					body.offset=before;body.yaw=before_yaw;body.velocity=Vector3.ZERO;body.yaw_velocity=0.0
					if spatial:body.rotation3d=previous_basis;body.omega3d=Vector3.ZERO;body.sleeping=false
					if "An assembly has reached a workshop obstacle." not in warnings:warnings.append("An assembly has reached a workshop obstacle.")
			if not before.is_equal_approx(body.offset) or absf(angle)>1e-8:substep_changed=true
		if not before_spatial.is_empty() and _resolve_spatial_sweeps(before_spatial,poses,dt):substep_changed=true
		if substep_changed or not mechanism._followers.is_empty():
			if _resolve_body_contacts(poses,dt):substep_changed=true
		_apply_passive_guides(poses,dt,false)
		if not fracture_pending.is_empty():
			_apply_impact_fractures(poses)
			poses=mechanism.poses();substep_changed=true
		changed=changed or substep_changed
		remaining-=dt
	# A moving arm can carry a gear into or out of engagement even when its
	# parent body is fixed. Recompile after contacts using actual runtime poses.
	if _spatial_component_count>1 and ((changed and bodies.size()>1) or not mechanism._followers.is_empty()):
		var actual: Array=[]
		for source in blueprint.parts:
			# Only the pose is replaced; immutable geometry is shared here.
			var piece: Dictionary=source.duplicate()
			var pose:=world_pose(piece.id,poses[piece.id])
			piece.position=P.encode(pose.origin);piece.rotation=P.encode(pose.basis.get_euler()*180.0/PI)
			actual.append(piece)
		mechanism.update_spatial_parts(actual)

# Sever one bridge at a failed support. Both resulting assemblies retain
# their current position, linear/angular velocity and mechanical state.
# Only complex structural bodies use this path; the native simple-body
# batch keeps its original indices and storage.
## Cut the weakest of several independent support faces before severing
## the entire component. The next structural step rebuilds the load paths.
func fracture_support(record: Dictionary,poses: Dictionary) -> bool:
	if _topology_dirty or record.supports.size()<2:return false
	var best:=INF
	var support:=""
	var size: Vector3=record.size
	for i in record.supports.size():
		var face: Dictionary=record.support_faces[i]
		var axis:=int(face.face)/2
		var lo: Vector3=Vector3(face.low).max(-size*.5)
		var hi: Vector3=Vector3(face.high).min(size*.5)
		var area:=maxf(1e-10,maxf(0.0,hi[(axis+1)%3]-lo[(axis+1)%3])*maxf(0.0,hi[(axis+2)%3]-lo[(axis+2)%3]))
		if area<best:best=area;support=str(record.supports[i])
	if support.is_empty():return false
	if not mechanism.fracture_attachment(support,str(record.id),[],poses,[support]):return false
	_structural_edges=_structural_edges.filter(func(edge):return not ((edge.a==record.id and edge.b==support) or (edge.b==record.id and edge.a==support)))
	_topology_dirty=true
	warnings.append("One structural support failed; remaining supports redistribute the load.")
	return true

## Impact energy proxy for brittle fracture. A small, bounded fraction of
## collision energy can propagate a planar crack. No generated energy or
## arbitrary source-code/blueprint edits.
func _queue_impact_fracture(id: String,normal: Vector3,impulse: float,speed: float) -> void:
	if not fracture_enabled or not fracture_roots.has(id) or absf(speed)<1.0 or fracture_serial>=MAX_FRAGMENTS:return
	if int(fracture_depth.get(id,0))>=3:return
	var part: Dictionary=parts[id]
	var body: Dictionary=bodies[body_for[id]]
	if body.fixed or body.members.size()!=1 or not body.get("spatial",false):return
	var size:=P.dimensions(part)
	var axis:=0
	# Prefer the longest dimension that can be split without tiny debris.
	for i in [1,2]:
		if size[i]>size[axis]:axis=i
	if size[axis]<.008:return
	var area:=size[(axis+1)%3]*size[(axis+2)%3]
	var threshold:=area*float(FRACTURE_ENERGY.get(part.material,1000.0))
	var available:=.025*absf(impulse*speed)*.5
	if available<=threshold:return
	var old: Dictionary=fracture_pending.get(id,{})
	if old.is_empty() or available>float(old.energy):fracture_pending[id]={"axis":axis,"normal":normal,"energy":available,"cost":threshold}

func _apply_impact_fractures(poses: Dictionary) -> void:
	var pending:=fracture_pending.duplicate()
	fracture_pending.clear()
	var processed:=0
	for id in pending:
		if processed>=4 or fracture_serial>=MAX_FRAGMENTS:break
		var original_part: Dictionary=parts[id]
		var body: Dictionary=bodies[body_for[id]]
		if body.members.size()!=1 or body.fixed:continue
		var row: Dictionary=pending[id]
		var axis:=int(row.axis)
		var dimensions:=P.dimensions(original_part)
		var direction:=P.orientation(original_part)[axis]
		var offset:=direction*(dimensions[axis]*.25)
		dimensions[axis]*=.5
		var original:=body.duplicate(true)
		var transform:=body_transform(original)
		var root: String=fracture_roots[id]
		var depth:=int(fracture_depth[id])+1
		fracture_serial+=1
		var next_id: String="part:"+("fragment:"+root+":"+str(fracture_serial)).sha256_text().left(24)
		var first:=original_part.duplicate(true)
		var second:=original_part.duplicate(true)
		first.dimensions=P.encode(dimensions);second.dimensions=P.encode(dimensions)
		first.position=P.encode(P.center(original_part)-offset)
		second.position=P.encode(P.center(original_part)+offset)
		second.id=next_id
		first.name=str(original_part.name).left(65)+" fragment"
		second.name=first.name
		parts[id]=first;parts[next_id]=second
		mechanism.parts[id]=first.duplicate(true);mechanism.parts[next_id]=second.duplicate(true)
		mechanism._rest_poses[id]=P.pose(first);mechanism._rest_poses[next_id]=P.pose(second)
		poses[id]=P.pose(first);poses[next_id]=P.pose(second)
		_owners[next_id]=""
		_recenter_body(body,[id],original,transform)
		var fragment:=original.duplicate(true)
		fragment.fixed=false;fragment.simple=false
		_recenter_body(fragment,[next_id],original,transform)
		body_for[next_id]=bodies.size()
		bodies.append(fragment);_complex_bodies.append(fragment)
		# Split the available residual crack energy symmetrically. Linear
		# momentum and the pre-impact angular velocity are preserved.
		var separation:=transform.basis*direction
		var release_energy:=minf(maxf(0.0,float(row.energy)-float(row.cost))*.02,.125*float(original.mass))
		var speed:=sqrt(2.0*release_energy/maxf(.00001,float(original.mass)))
		body.velocity-=separation*speed;fragment.velocity+=separation*speed
		fracture_roots[next_id]=root;fracture_depth[id]=depth;fracture_depth[next_id]=depth
		fracture_geometry[id]=first.duplicate(true);fracture_geometry[next_id]=second.duplicate(true)
		warnings.append("Brittle material fractured into separate physical pieces.")
		processed+=1

func fracture_branch(record: Dictionary,members: Array,poses: Dictionary) -> bool:
	var index: int=body_for[record.id]
	var body: Dictionary=bodies[index]
	var detached: Array=members.filter(func(id):return id in body.members)
	var remaining: Array=body.members.filter(func(id):return id not in detached)
	if detached.is_empty() or remaining.is_empty() or body.get("simple",false):return false
	if not mechanism.fracture_attachment(str(record.parent),str(record.id),detached,poses,record.get("supports",[])):return false
	var support_ids: Array=record.get("supports",[record.parent])
	_structural_edges=_structural_edges.filter(func(edge):return not ((edge.a==record.id and edge.b in support_ids) or (edge.b==record.id and edge.a in support_ids)))
	_topology_dirty=true
	var original:=body.duplicate(true)
	var transform:=body_transform(original)
	_recenter_body(body,remaining,original,transform)
	var separated:=original.duplicate(true)
	separated.fixed=false;separated.simple=false;separated.sleeping=false
	if bool(blueprint.get("simulation",{}).get("spatial",false)) and not separated.get("spatial",false):
		separated.spatial=true;Rigid.configure(separated,parts)
	_recenter_body(separated,detached,original,transform)
	var next_index:=bodies.size()
	bodies.append(separated);_complex_bodies.append(separated)
	for id in detached:body_for[id]=next_index
	_owners.clear();_joint_sources.clear()
	for id in parts:
		_owners[id]=mechanism.rotor_owner(id)
		if not str(_owners[id]).is_empty() and str(_owners[id]) not in _joint_sources:_joint_sources.append(str(_owners[id]))
	if has_meta("swept_owner_members"):remove_meta("swept_owner_members")
	warnings.append("Structural attachment fractured: "+str(parts[record.id].name))
	return true

func _recenter_body(body: Dictionary,members: Array,original: Dictionary,transform: Transform3D) -> void:
	var total:=0.0
	var center:=Vector3.ZERO
	for id in members:
		var mass:=M.mass(parts[id]);total+=mass;center+=P.center(parts[id])*mass
	total=maxf(total,.00001);center/=total
	var inertia:=0.0
	for id in members:
		var size:=P.dimensions(parts[id])
		var delta:=P.center(parts[id])-center
		inertia+=M.mass(parts[id])*((size.x*size.x+size.z*size.z)/12.0+delta.x*delta.x+delta.z*delta.z)
	var moved_center:=transform*center
	var old_center: Vector3=original.center+original.offset
	body.members=members;body.mass=total;body.center=center
	_cache_spatial_dimensions(body)
	body.yaw_inertia=maxf(1e-10,inertia);body.offset=moved_center-center
	body.velocity=Vector3(original.velocity)+Rigid.angular(original).cross(moved_center-old_center)
	body.yaw=original.yaw;body.yaw_velocity=original.yaw_velocity
	if body.get("spatial",false):
		body.rotation3d=transform.basis;body.omega3d=Rigid.angular(original)
		Rigid.update_inertia(body,parts)
		body.sleeping=false;body.sleep_time=0.0

func _link_velocity(id: String,point: Vector3,poses: Dictionary) -> Vector3:
	var body: Dictionary=bodies[body_for[id]]
	var velocity:=Rigid.velocity_at(body,point)
	var owner:=str(mechanism.rotor_owner(id))
	if not owner.is_empty():
		var pivot:=world_pose(owner,poses[owner])
		velocity+=pivot.basis.y.cross(point-pivot.origin)*mechanism.angular_velocity(owner)
	return velocity

func _apply_link_force(id: String,point: Vector3,force: Vector3,poses: Dictionary,dt: float,sync_now: bool=true) -> void:
	if force.length_squared()<1e-20:return
	if not flexible_loads.has(id):flexible_loads[id]={"force":Vector3.ZERO,"torque":Vector3.ZERO}
	flexible_loads[id].force+=force
	flexible_loads[id].torque+=(point-world_pose(id,poses[id]).origin).cross(force)
	var body: Dictionary=bodies[body_for[id]]
	var owner:=str(mechanism.rotor_owner(id))
	if not owner.is_empty():
		var rotor:=world_pose(owner,poses[owner])
		mechanism.apply_impulse(owner,rotor.basis.y.dot((point-rotor.origin).cross(force))*dt)
	if body.fixed:return
	Rigid.impulse(body,point,force*dt)
	if sync_now:_sync_simple_body(body)

## Tension-only rope; bilateral spring and viscous damper. Implicit axial
## force limits prevent high-stiffness tiny-mass impulses from diverging.
func _apply_flexible_forces(poses: Dictionary,dt: float) -> void:
	flexible_readings.clear()
	for link in flexible_links:
		if link.has("strand"):continue
		if not body_for.has(link.a) or not body_for.has(link.b):continue
		var a:=world_pose(link.a,poses[link.a]).origin
		var b:=world_pose(link.b,poses[link.b]).origin
		var guides: Array=[]
		for id in link.guides:
			var transform:=world_pose(id,poses[id])
			var guide:=RopeRoute.guide(parts[id])
			guide.center=transform.origin;guide.axis=transform.basis.y
			guides.append(guide)
		if link.kind=="rope":guides=RopeRoute.contacts(a,b,guides,link.active_guides)
		var active: Array=guides.map(func(g):return g.id)
		var signs: Array=link.signs if active==link.active_guides else []
		var route:=RopeRoute.solve(a,b,guides,signs)
		if route.is_empty():
			guides.clear();active.clear();route=RopeRoute.solve(a,b,[])
		link.active_guides=active;link.signs=route.get("signs",[])
		var participants: Array=[link.a];participants.append_array(active);participants.append(link.b)
		var points: Array=[a]
		for g in guides:points.append(g.center)
		points.append(b)
		var length:=float(route.get("length",a.distance_to(b)))
		var force:=0.0
		var traction: Dictionary={}
		if not bool(link.broken):
			var directions: Array=route.forces
			var velocity:=0.0
			var body_directions: Dictionary={};var body_levers: Dictionary={};var rotor_levers: Dictionary={}
			for i in participants.size():
				var id: String=participants[i]
				var point: Vector3=points[i];var direction: Vector3=directions[i]
				velocity-=_link_velocity(id,point,poses).dot(direction)
				var index: int=body_for[id];var body: Dictionary=bodies[index]
				if not body.fixed:
					body_directions[index]=Vector3(body_directions.get(index,Vector3.ZERO))+direction
					body_levers[index]=Vector3(body_levers.get(index,Vector3.ZERO))+(point-(Vector3(body.center)+Vector3(body.offset))).cross(direction)
				var owner:=str(mechanism.rotor_owner(id))
				if not owner.is_empty():
					var rotor:=world_pose(owner,poses[owner])
					rotor_levers[owner]=float(rotor_levers.get(owner,0.0))+rotor.basis.y.dot((point-rotor.origin).cross(direction))
			var inverse_mass:=0.0
			for index in body_directions:
				var body: Dictionary=bodies[index]
				var lever: Vector3=body_levers[index]
				inverse_mass+=Vector3(body_directions[index]).length_squared()/float(body.mass)+lever.dot(Rigid.inverse_world(body)*lever)
			inverse_mass+=mechanism.joint_inverse_mass(rotor_levers)
			var extension:=length-float(link.rest)
			var stiffness:=0.0 if link.kind=="damper" else float(link.stiffness)
			var damping:=float(link.damping)
			force=(stiffness*extension+damping*velocity)/(1.0+inverse_mass*(dt*damping+dt*dt*stiffness))
			if link.kind=="rope":
				force=RopeRoute.tension(length,float(link.rest),velocity,inverse_mass,dt)
				if inverse_mass<=1e-12:force=maxf(0.0,extension*maxf(stiffness,100000.0))
			if absf(force)>float(link.breaking):link.broken=true;force=0.0
			else:
				if link.kind!="rope":force=clampf(force,-float(link.limit),float(link.limit))
				for i in participants.size():_apply_link_force(participants[i],points[i],Vector3(directions[i])*force,poses,dt)
				if link.kind=="rope" and force>1e-9 and not guides.is_empty():
					traction=_rope_traction(participants,points,guides,route,poses,force,float(link.breaking),dt)
		var key:=str(link.kind)+":"+str(link.a)+":"+str(link.b)
		for id in participants:
			var reading: Dictionary=flexible_readings.get(id,{"link_force":0.0,"link_length":length,"link_rest_length":float(link.rest),"link_states":{},"link_broken":false})
			reading.link_force+=absf(force)
			reading.link_broken=bool(reading.link_broken) or bool(link.broken)
			reading.link_states[key]={"broken":bool(link.broken),"rest":float(link.rest),"signs":link.signs,"active_guides":link.active_guides}
			if link.kind=="rope":
				reading.link_states[key].points=route.points.map(func(point):return P.encode(point))
				reading.link_states[key].floor=floor_height
				reading.link_states[key].guide_count=guides.size()
				var thickness:=.002
				for guide in guides:thickness=minf(thickness,float(guide.rope_radius))
				reading.link_states[key].rope_radius=thickness
				if traction.has(id):reading.merge(traction[id],true)
			flexible_readings[id]=reading

## Advance all physical strands together so different ropes/cables collide.
## Build collision envelopes once, then batch body reaction uploads.
func _apply_strands(poses: Dictionary,dt: float) -> void:
	var endpoints: Dictionary={}
	for id in strand_links:
		var link: Dictionary=strand_links[id]
		var pa:=world_pose(link.a,poses[link.a])
		var pb:=world_pose(link.b,poses[link.b])
		var a: Vector3=pa*Vector3(link.get("local_a",Vector3.ZERO))
		var b: Vector3=pb*Vector3(link.get("local_b",Vector3.ZERO))
		endpoints[id]={"a":a,"b":b,"body_a":body_for[link.a],"body_b":body_for[link.b],"disabled":bool(disabled_cables.get(id,false))}
	var obstacles: Array=[]
	for id in parts:
		if parts[id].type=="physical_input" or parts[id].type=="attachment_hook":continue
		var pose:=world_pose(id,poses[id])
		for shape in P.collision_shapes(motion_piece(id),pose,true,false):
			obstacles.append({"id":id,"body":body_for[id],"fixed":bool(bodies[body_for[id]].fixed),"shape":shape,"bounds":P.shape_aabb(shape)})
	obstacles.sort_custom(func(a,b):return a.bounds.position.x<b.bounds.position.x)
	strands.step(endpoints,obstacles,float(blueprint.get("simulation",{}).get("gravity",9.81)),floor_height,dt)
	var touched: Dictionary={}
	for id in strand_links:
		var link: Dictionary=strand_links[id]
		var reading: Dictionary=strands.readings.get(id,{})
		var was_broken:=bool(link.broken)
		if reading.get("broken",false):link.broken=true
		var force:=float(reading.get("force",0.0))
		var length:=float(reading.get("length",Vector3(endpoints[id].a).distance_to(endpoints[id].b)))
		if not link.broken and not reading.is_empty() and not endpoints[id].disabled:
			_apply_link_force(link.a,endpoints[id].a,reading.a_force,poses,dt,false)
			_apply_link_force(link.b,endpoints[id].b,reading.b_force,poses,dt,false)
			touched[body_for[link.a]]=true;touched[body_for[link.b]]=true
		if link.has("id"):
			cable_readings[link.id]={"tension":force,"length":length,"rest_length":link.rest,"strain":maxf(0.0,length/float(link.rest)-1.0),"mechanically_broken":bool(link.broken)}
			if link.broken and not was_broken:warnings.append("Electrical cable pulled apart: "+str(link.id).right(4))
		else:
			var route: Array=[]
			for point in reading.get("points",[]):route.append(P.encode(point))
			for part_id in [link.a,link.b]:
				var values: Dictionary=flexible_readings.get(part_id,{"link_force":0.0,"link_states":{},"link_broken":false})
				values.link_force+=force
				values.link_length=length;values.link_rest_length=link.rest
				values.link_broken=bool(values.link_broken) or bool(link.broken)
				values.link_states[id]={"broken":bool(link.broken),"rest":link.rest,"signs":[],"points":route}
				flexible_readings[part_id]=values
	for reaction in strands.reactions:
		_apply_link_force(reaction.id,reaction.point,Vector3(reaction.impulse)/dt,poses,dt,false)
		touched[body_for[reaction.id]]=true
	for index in touched:
		var body: Dictionary=bodies[index]
		if not body.fixed:_sync_simple_body(body)
	if strands.limited and not "Dense strands use bounded collision detail." in warnings:warnings.append("Dense strands use bounded collision detail.")

func _apply_magnetic_forces(poses: Dictionary,dt: float) -> void:
	if magnetics.sources.is_empty():return
	var actual: Dictionary={}
	for target in magnetics.targets:
		actual[target.id]=world_pose(target.id,poses[target.id])
	magnetic_loads=magnetics.forces(actual,magnetic_signals,body_for,_owners,dt)
	mechanism.external_emfs=magnetics.emfs.duplicate()
	mechanism.magnetic_mutuals=magnetics.mutuals.duplicate(true)
	if magnetics.budget_limited and not "Dense magnetic scene uses bounded far-field integration." in warnings:warnings.append("Dense magnetic scene uses bounded far-field integration.")
	var touched: Dictionary={}
	for id in magnetic_loads:
		var body_index: int=body_for[id]
		var body: Dictionary=bodies[body_index]
		var force: Vector3=magnetic_loads[id].force
		var torque: Vector3=magnetic_loads[id].torque
		var point: Vector3=actual[id].origin
		var owner:=str(_owners.get(id,""))
		if not owner.is_empty():
			var rotor: Transform3D=world_pose(owner,poses[owner])
			mechanism.apply_impulse(owner,rotor.basis.y.dot((point-rotor.origin).cross(force)+torque)*dt)
		if body.fixed:continue
		Rigid.impulse(body,point,force*dt)
		Rigid.angular_impulse(body,torque*dt)
		touched[body_index]=true
	for index in touched:
		var body: Dictionary=bodies[index]
		var velocity: Vector3=body.velocity
		body.velocity=velocity.limit_length(50.0)
		body.yaw_velocity=clampf(float(body.yaw_velocity),-40.0,40.0)
		_sync_simple_body(body)

func _record_simple_floor(body: Dictionary,before: Vector3,dt: float,gravity: float) -> void:
	if body.fixed or float(body.bounds.position.y)>floor_height+CONTACT_EPS:return
	var members: Array=body.get("floor_members",[])
	if members.is_empty():return
	var velocity: Vector3=body.velocity
	var normal:=float(body.mass)*maxf(0.0,velocity.y-before.y+gravity*dt)/members.size()
	var tangent:=float(body.mass)*Vector2(velocity.x-before.x,velocity.z-before.z).length()/members.size()
	var speed:=Vector2(velocity.x,velocity.z).length()
	for id in members:
		_record_friction(str(id),"Workshop floor",float(body.friction),normal,tangent,speed,dt,speed>.001)

func _step_simple_bodies(dt: float) -> bool:
	if _simple_bodies.is_empty():return false
	if not _simple_awake:
		var gravity:=float(blueprint.get("simulation",{}).get("gravity",9.81))
		for body in _simple_bodies:_record_simple_floor(body,body.velocity,dt,gravity)
		return false
	var gravity:=float(blueprint.get("simulation",{}).get("gravity",9.81))
	var output:=PackedFloat64Array()
	if _fast_kernel!=null:output=_fast_kernel.call("Advance",dt,gravity,floor_height)
	var changed:=false
	_simple_awake=false
	for index in _simple_bodies.size():
		var body: Dictionary=_simple_bodies[index]
		if body.sleeping and (body.fixed or absf(float(body.offset.y)+float(body.rest_bounds.position.y)-floor_height)<1e-7):
			_record_simple_floor(body,body.velocity,dt,gravity)
			continue
		var velocity_before: Vector3=body.velocity
		var before: Vector3=body.offset
		var yaw_before:=float(body.yaw)
		var before_bounds: AABB=body.bounds
		if _fast_kernel!=null:
			var offset:=index*15
			body.offset=Vector3(output[offset],output[offset+1],output[offset+2])
			body.velocity=Vector3(output[offset+3],output[offset+4],output[offset+5])
			body.yaw=output[offset+6];body.yaw_velocity=output[offset+7];body.sleeping=output[offset+8]>0.0
			body.bounds=AABB(Vector3(output[offset+9],output[offset+10],output[offset+11]),Vector3(output[offset+12],output[offset+13],output[offset+14]))
		else:_simple_reference_step(body,dt,gravity)
		_record_simple_floor(body,velocity_before,dt,gravity)
		if not body.sleeping:_simple_awake=true
		if is_clear.is_valid() and not bool(is_clear.call(_body_sweep_bounds(before_bounds,body.bounds,float(body.yaw)-yaw_before))):
			body.offset=before;body.yaw=yaw_before;body.velocity=Vector3.ZERO;body.yaw_velocity=0.0
			_sync_simple_body(body)
			if "An assembly has reached a workshop obstacle." not in warnings:warnings.append("An assembly has reached a workshop obstacle.")
		if not before.is_equal_approx(body.offset) or not is_equal_approx(yaw_before,float(body.yaw)):changed=true
	return changed

func _body_sweep_bounds(before: AABB,after: AABB,yaw_change: float) -> AABB:
	var bounds:=before.merge(after)
	# Translation is enclosed by the endpoint union. Yaw requires the arc
	# between endpoints as well, so a fast body cannot cross a thin obstacle
	# and appear clear on the far side within one contact substep.
	var radius:=maxf(before.size.length(),after.size.length())
	var bulge:=radius*(1.0-cos(minf(absf(yaw_change),TAU)*.5))
	var grow:=Vector3(bulge,0.0,bulge)
	return AABB(bounds.position-grow,bounds.size+grow*2.0)

func _simple_reference_step(body: Dictionary,dt: float,gravity: float) -> void:
	if body.fixed:body.sleeping=true;return
	var grounded:=absf(float(body.offset.y)+float(body.rest_bounds.position.y)-floor_height)<=1e-7
	body.velocity.y-=gravity*dt
	var supported: bool=grounded and float(body.velocity.y)<=0.0
	var prior: Vector3=body.velocity
	var prior_yaw:=float(body.yaw_velocity)
	body.offset.y+=float(body.velocity.y)*dt
	if float(body.offset.y)+float(body.rest_bounds.position.y)<=floor_height:
		body.offset.y=floor_height-float(body.rest_bounds.position.y)
		var incoming:=maxf(0.0,-float(body.velocity.y))
		var outgoing:=incoming*float(body.restitution) if incoming>REBOUND_THRESHOLD else 0.0
		# Coulomb friction uses the complete normal impulse M*(v_out-v_in),
		# including restitution, with a standing-weight minimum.
		var normal_speed:=maxf(gravity*dt,incoming+outgoing)
		body.velocity.y=outgoing
		var planar:=Vector2(body.velocity.x,body.velocity.z)
		var budget:=float(body.friction)*normal_speed
		var next:=planar.move_toward(Vector2.ZERO,budget*(.8 if planar.length()>budget else 1.0))
		body.velocity.x=next.x;body.velocity.z=next.y
		body.yaw_velocity=move_toward(float(body.yaw_velocity),0.0,float(body.yaw_drag)*normal_speed)
		body.sleeping=absf(body.velocity.x)+absf(body.velocity.y)+absf(body.velocity.z)+absf(float(body.yaw_velocity))<1e-9
	else:body.sleeping=false
	body.offset.x+=(float(body.velocity.x) if supported else prior.x)*dt
	body.offset.z+=(float(body.velocity.z) if supported else prior.z)*dt
	body.yaw+=(float(body.yaw_velocity) if supported else prior_yaw)*dt
	body.bounds=body_transform(body)*body.rest_bounds

func _sync_simple_body(body: Dictionary) -> void:
	if body.get("spatial",false):
		body.sleeping=false;body.sleep_time=0.0
		return
	if not body.get("simple",false):return
	_simple_awake=true
	body.sleeping=false
	body.bounds=body_transform(body)*body.rest_bounds
	if _fast_kernel!=null:_fast_kernel.call("SetState",int(body.kernel_index),body.offset,body.velocity,float(body.yaw),float(body.yaw_velocity))

## Sweep only moving linear geometry, not the stationary actuator housing.
func _stop_linear_penetration(poses: Dictionary) -> void:
	if _previous_linear.is_empty():return
	for id in _linear_sources:
		var start:=float(_previous_linear.get(id,mechanism.linear_position(id)))
		var finish:=float(mechanism.linear_position(id))
		var travel:=finish-start
		if absf(travel)<1e-10:continue
		var moving_ids: Dictionary={}
		var entries: Array=[]
		var source: Dictionary=parts[id]
		var source_pose:=world_pose(id,poses[id])
		if source.type=="solenoid" or source.type in M.CYLINDERS:
			var previous_part:=source.duplicate(false)
			previous_part.actuator_displacement=start
			var previous_pose:=world_pose(id,_previous_linear_poses[id])
			var delta:=source_pose.basis.y*travel
			for shape in P.collision_shapes(previous_part,previous_pose,true):
				if shape.get("motion","")=="slider":entries.append({"part":source,"shape":shape,"delta":delta})
		else:moving_ids[id]=true
		for joint in mechanism._followers:
			if joint.a==id and joint.kind=="slider":
				for member in mechanism._payload_members.get(joint.b,[joint.b]):moving_ids[member]=true
		for member in moving_ids:
			if parts[member].type=="physical_input":continue
			var before:=world_pose(member,_previous_linear_poses[member])
			var after:=world_pose(member,poses[member])
			var delta:=after.origin-before.origin
			if delta.length_squared()<1e-20:continue
			for shape in P.collision_shapes(motion_piece(member),before,true):
				entries.append({"part":parts[member],"shape":shape,"delta":delta})
		if entries.is_empty():continue
		var first:=1.0
		var warning:=""
		var fixed:=bool(bodies[body_for[id]].fixed)
		for entry in entries:
			var shape: Dictionary=entry.shape
			var delta: Vector3=entry.delta
			var bounds:=P.shape_aabb(shape)
			var bottom:=P.shape_interval(shape,Vector3.UP).x
			if fixed and delta.y<0.0 and bottom+delta.y<floor_height:
				var limit:=clampf((bottom-floor_height)/-delta.y,0.0,1.0)
				if limit<first:first=limit;warning="floor"
			if is_clear.is_valid() and bool(is_clear.call(bounds)):
				var swept:=bounds.merge(AABB(bounds.position+delta*first,bounds.size))
				if not bool(is_clear.call(swept)):
					var lo:=0.0;var hi:=first
					for step in 24:
						var middle: float=(lo+hi)*.5
						if bool(is_clear.call(bounds.merge(AABB(bounds.position+delta*middle,bounds.size)))):lo=middle
						else:hi=middle
					if lo<first:first=lo;warning="workshop obstacle"
			var broad:=bounds.merge(AABB(bounds.position+delta*first,bounds.size)).grow(CONTACT_EPS)
			for obstacle in parts:
				if obstacle==id or moving_ids.has(obstacle) or parts[obstacle].type=="physical_input":continue
				var target:=motion_piece(obstacle)
				var target_pose:=world_pose(obstacle,poses[obstacle])
				if not broad.intersects(shape_bounds(target,target_pose).grow(CONTACT_EPS)):continue
				if M.allowed_overlap(entry.part,target):continue
				for target_shape in P.collision_shapes(target,target_pose,true):
					if not broad.intersects(P.shape_aabb(target_shape).grow(CONTACT_EPS)):continue
					var hit:=Sweep._shape_entry(shape,target_shape,delta,CONTACT_EPS*.1)
					if not hit.is_empty() and float(hit.fraction)<first:
						first=float(hit.fraction);warning=str(target.name)
		if first>=1.0-1e-9:continue
		mechanism.stop_at_displacement(id,lerpf(start,finish,first))
		poses=mechanism.poses()
		warnings.append("Linear contact: "+str(source.name)+" stalled against "+warning)

func _record_contact(id: String,force: Vector3,point: Vector3,poses: Dictionary) -> void:
	if structure.records.is_empty() or not force.is_finite():return
	if not contact_loads.has(id):contact_loads[id]={"force":Vector3.ZERO,"torque":Vector3.ZERO}
	var origin:=world_pose(id,poses[id]).origin
	contact_loads[id].force+=force
	contact_loads[id].torque+=(point-origin).cross(force)

func _stop_fixed_floor_penetration(poses: Dictionary) -> void:
	for owner in _joint_sources:
		if not _previous_angles.has(owner) or not bodies[body_for[owner]].fixed:continue
		var sweep:=_swept_geometry(str(owner),poses)
		if sweep.is_empty():continue
		var progress:=_swept_first_hit(sweep,false)
		if progress<0.0:continue
		mechanism.stop_at_angle(str(owner),float(sweep.start)+float(sweep.direction)*progress)
		poses=mechanism.poses()
		warnings.append("Mechanical contact with the floor: "+str(parts[owner].name))

func _stop_obstacle_joint_penetration(poses: Dictionary) -> void:
	if not is_clear.is_valid():return
	for owner in _joint_sources:
		if not _previous_angles.has(owner):continue
		var sweep:=_swept_geometry(str(owner),poses,true)
		if sweep.is_empty():continue
		var progress:=_swept_first_hit(sweep,true)
		if progress<0.0:continue
		mechanism.stop_at_angle(str(owner),float(sweep.start)+float(sweep.direction)*progress)
		poses=mechanism.poses()
		if "A moving mechanism has reached a workshop obstacle." not in warnings:warnings.append("A moving mechanism has reached a workshop obstacle.")

## Rotor payloads can hit other components of the SAME assembled body.
## Test continuous angular motion rather than waiting for a final-frame overlap.
func _stop_component_joint_penetration(poses: Dictionary) -> void:
	for owner in _joint_sources:
		if not _previous_angles.has(owner):continue
		var sweep:=_swept_geometry(str(owner),poses)
		if sweep.is_empty():continue
		var radius:=float(sweep.radius)
		var pivot: Vector3=sweep.pivot
		var envelope:=AABB(pivot-Vector3.ONE*radius,Vector3.ONE*radius*2.0)
		var obstacles: Array=[]
		for id in parts:
			if id==owner or str(_owners.get(id,""))==str(owner):continue
			var piece: Dictionary=parts[id]
			var pose:=world_pose(id,poses[id])
			if not envelope.intersects(shape_bounds(piece,pose)):continue
			obstacles.append({"part":piece,"pose":pose})
		if obstacles.is_empty():continue
		var first:=float(sweep.distance)
		var collided:=false
		var obstacle_name: String=""
		for entry in sweep.moving:
			for obstacle in obstacles:
				if M.allowed_overlap(entry.part,obstacle.part):continue
				var hit:=_component_sweep_hit(sweep,entry,obstacle,first)
				if hit>=0.0:
					first=hit;collided=true;obstacle_name=str(obstacle.part.name)
		if not collided:continue
		mechanism.stop_at_angle(str(owner),float(sweep.start)+float(sweep.direction)*first)
		poses=mechanism.poses()
		warnings.append("Mechanical contact: "+str(parts[owner].name)+" stalled against "+obstacle_name)

func _component_interval_clear(sweep: Dictionary,entry: Dictionary,obstacle: Dictionary,left: float,right: float) -> bool:
	var axis: Vector3=sweep.axis
	var pivot: Vector3=sweep.pivot
	var rotation:=Basis(axis,fposmod(float(sweep.phase)+float(sweep.direction)*(left+right)*.5,TAU))
	var pose: Transform3D=entry.pose
	var a:=Transform3D(rotation*pose.basis,pivot+rotation*(pose.origin-pivot))
	var b: Transform3D=obstacle.pose
	var ah:=P.dimensions(entry.part)*.5
	# Maximum point motion away from the midpoint, projected onto each
	# separating axis. Along the rotation axis the margin is exactly zero.
	var motion:=2.0*(pose.origin.distance_to(pivot)+ah.length())*sin((right-left)*.25)
	var target_shapes:=P.collision_shapes(obstacle.part,b,true)
	for sa in P.collision_shapes(entry.part,a,true):
		var broad:=P.shape_aabb(sa).grow(motion+CONTACT_EPS)
		for sb in target_shapes:
			if not broad.intersects(P.shape_aabb(sb)):continue
			var separated:=false
			for n in P.shape_axes(sa,sb):
				var av:=P.shape_interval(sa,n)
				var bv:=P.shape_interval(sb,n)
				var separation:=maxf(bv.x-av.y,av.x-bv.y)
				var margin:=motion*sqrt(maxf(0.0,1.0-pow(axis.dot(n),2.0)))
				if separation>=margin-CONTACT_EPS*.1:separated=true;break
			if not separated:return false
	return true

func _component_sweep_hit(sweep: Dictionary,entry: Dictionary,obstacle: Dictionary,distance: float) -> float:
	var stack: Array=[Vector2(0.0,distance)]
	var visited:=0
	while not stack.is_empty():
		var span: Vector2=stack.pop_back()
		if _component_interval_clear(sweep,entry,obstacle,span.x,span.y):continue
		visited+=1
		if (span.y-span.x)*float(sweep.radius)<=CONTACT_EPS*.1 or visited>=2048:return span.x
		var midpoint: float=(span.x+span.y)*.5
		if midpoint<=span.x or midpoint>=span.y:return span.x
		stack.append(Vector2(midpoint,span.y));stack.append(Vector2(span.x,midpoint))
	return -1.0

func _swept_members(owner: String) -> Array:
	var cached: Dictionary=get_meta("swept_owner_members",{})
	if cached.is_empty() or not is_same(cached.design,blueprint):
		var lookup: Dictionary={}
		for id in _owners:
			var source:=str(_owners[id])
			if source.is_empty():continue
			if not lookup.has(source):lookup[source]=[]
			lookup[source].append(str(id))
		cached={"design":blueprint,"lookup":lookup};set_meta("swept_owner_members",cached)
	return cached.lookup.get(owner,[])

func _swept_geometry(owner: String,poses: Dictionary,include_stationary: bool=false) -> Dictionary:
	var start:=float(_previous_angles[owner])
	var finish:=float(mechanism.angular_position(owner))
	var travel:=finish-start
	if absf(travel)<1e-12:return {}
	var source:=world_pose(owner,poses[owner])
	var axis:=source.basis.y.normalized()
	var pivot:=source.origin
	var moving: Array=[]
	var stationary:=AABB()
	var has_stationary:=false
	var radius:=0.0
	var body: Dictionary=bodies[body_for[owner]]
	var moving_ids: Dictionary={}
	for id in _swept_members(owner):
		var piece: Dictionary=parts[id]
		if piece.type=="physical_input":continue
		var pose:=world_pose(id,poses[id])
		var changes:=true
		# A cylindrical rotor spinning on its own axis has an invariant support
		# envelope. Its ground traction is handled by the impulse solver.
		if changes and str(piece.type) in ROUND and absf(pose.basis.y.dot(axis))>1.0-1e-8 and (pose.origin-pivot).cross(axis).length_squared()<1e-14:changes=false
		if changes:
			moving.append({"part":piece,"pose":pose})
			moving_ids[id]=true
			radius=maxf(radius,pose.origin.distance_to(pivot)+P.dimensions(piece).length()*.5)
	if moving.is_empty():return {}
	if include_stationary:
		for id in body.members:
			if moving_ids.has(id) or parts[id].type=="physical_input":continue
			var bounds:=shape_bounds(parts[id],world_pose(id,poses[id]))
			stationary=stationary.merge(bounds) if has_stationary else bounds
			has_stationary=true
	return {"start":start,"finish":finish,"phase":-travel,"direction":signf(travel),"distance":minf(absf(travel),TAU),"pivot":pivot,"axis":axis,"radius":radius,"moving":moving,"stationary":stationary,"has_stationary":has_stationary}

func _swept_bounds(sweep: Dictionary,progress: float) -> AABB:
	var rotation:=Basis(sweep.axis,fposmod(float(sweep.phase)+float(sweep.direction)*progress,TAU))
	var bounds:=AABB()
	var first:=true
	for entry in sweep.moving:
		var pose: Transform3D=entry.pose
		var moved:=Transform3D(rotation*pose.basis,sweep.pivot+rotation*(pose.origin-sweep.pivot))
		var shape:=shape_bounds(entry.part,moved)
		bounds=shape if first else bounds.merge(shape)
		first=false
	return bounds

func _swept_clear(sweep: Dictionary,bounds: AABB,obstacle: bool) -> bool:
	if not obstacle:return bounds.position.y>=floor_height-CONTACT_EPS
	return bool(is_clear.call(bounds.merge(sweep.stationary) if sweep.has_stationary else bounds))

func _swept_first_hit(sweep: Dictionary,obstacle: bool) -> float:
	var distance:=float(sweep.distance)
	var first:=_swept_bounds(sweep,0.0)
	if not _swept_clear(sweep,first,obstacle):return 0.0
	var last:=_swept_bounds(sweep,distance)
	var stack: Array=[{"a":0.0,"b":distance,"left":first,"right":last,"depth":0}]
	var precision:=CONTACT_EPS*.25
	var visited:=0
	while not stack.is_empty():
		var interval: Dictionary=stack.pop_back()
		var width:=float(interval.b)-float(interval.a)
		var envelope: AABB=interval.left.merge(interval.right)
		# For an arc of at most pi radians, every point stays within
		# R*(1-cos(angle/2)) of its endpoint chord. The endpoint AABBs plus
		# this analytic bound therefore enclose the ENTIRE intervening sweep.
		# This catches narrow crossings even when both endpoints are clear.
		if width<=PI:
			var bulge:=float(sweep.radius)*(1.0-cos(width*.5))
			var axis: Vector3=sweep.axis
			var grow:=Vector3(sqrt(maxf(0,1-axis.x*axis.x)),sqrt(maxf(0,1-axis.y*axis.y)),sqrt(maxf(0,1-axis.z*axis.z)))*bulge
			envelope=AABB(envelope.position-grow,envelope.size+grow*2.0)
			if _swept_clear(sweep,envelope,obstacle):continue
		visited+=1
		if width*float(sweep.radius)<=precision or int(interval.depth)>=28 or visited>=4096:
			# The left edge is the last certified clear pose. A bounded contact
			# skin stops at most a few micrometres early, never after a crossing.
			return float(interval.a)
		var middle: float=(float(interval.a)+float(interval.b))*.5
		var center:=_swept_bounds(sweep,middle)
		# Push the later interval first so the stack always finds FIRST contact,
		# not a later clear island after one or several complete revolutions.
		stack.append({"a":middle,"b":interval.b,"left":center,"right":interval.right,"depth":int(interval.depth)+1})
		stack.append({"a":interval.a,"b":middle,"left":interval.left,"right":center,"depth":int(interval.depth)+1})
	return -1.0

## Narrow phase uses the existing physical component shapes; floor impulses
## include both compound angular inertia and any mounted rotor inertia.
func _cache_spatial_dimensions(body: Dictionary) -> void:
	var minimum:=INF
	var radius:=0.0
	for id in body.members:
		if parts[id].type=="physical_input":continue
		var size:=P.dimensions(parts[id])
		minimum=minf(minimum,minf(size.x,minf(size.y,size.z)))
		radius=maxf(radius,P.center(parts[id]).distance_to(body.center)+size.length()*.5)
	body.ccd_min=maxf(.0001,minimum if is_finite(minimum) else .01)
	body.ccd_radius=radius

func _center_frame(body: Dictionary) -> Transform3D:
	var basis: Basis=body.rotation3d if body.get("spatial",false) else Basis(Vector3.UP,float(body.yaw))
	return Transform3D(basis,Vector3(body.center)+Vector3(body.offset))

func _capture_spatial_sweep(poses: Dictionary,dt: float) -> Array:
	if (not bool(blueprint.get("simulation",{}).get("spatial",false)) and fracture_roots.is_empty()) or bodies.size()<2:return []
	var fast: Dictionary={}
	var gravity:=float(blueprint.get("simulation",{}).get("gravity",9.81))
	for index in bodies.size():
		var body: Dictionary=bodies[index]
		if not body.get("spatial",false) or body.fixed or body.sleeping:continue
		var speed:=Vector3(body.velocity).length()+Rigid.angular(body).length()*float(body.ccd_radius)+gravity*dt
		if speed*dt>float(body.ccd_min)*.35:fast[index]=true
	if fast.is_empty():return []
	var result: Array=[]
	for index in bodies.size():
		var body: Dictionary=bodies[index]
		result.append({"index":index,"body":body,"start":_center_frame(body),"bounds":_bounds(body,poses),"fast":fast.has(index)})
	return result

func _ccd_shapes(row: Dictionary,poses: Dictionary) -> Array:
	if row.has("shapes"):return row.shapes
	var result: Array=[]
	var body: Dictionary=row.body
	var origin:=Transform3D(Basis.IDENTITY,-Vector3(body.center))
	for id in body.members:
		if parts[id].type=="physical_input":continue
		var part:=motion_piece(id)
		var local: Transform3D=origin*structure.adjustments.get(id,Transform3D.IDENTITY)*poses[id]
		for shape in P.collision_shapes(part,local,true,false):
			result.append({"id":id,"part":part,"shape":shape,"bounds":CCD.sweep_bounds(shape,row.start,row.finish)})
	row.shapes=result
	return result

func _rewind_spatial(row: Dictionary,t: float) -> void:
	var body: Dictionary=row.body
	if body.fixed:return
	var pose:=CCD.pose_at(row.start,row.finish,t)
	body.offset=pose.origin-Vector3(body.center)
	if body.get("spatial",false):body.rotation3d=pose.basis
	else:body.yaw=pose.basis.get_euler().y
	_sync_simple_body(body)

func _resolve_spatial_sweeps(rows: Array,poses: Dictionary,dt: float) -> bool:
	for row in rows:
		var body: Dictionary=row.body
		row.finish=_center_frame(body)
		var angular:=CCD.angle(row.start,row.finish)
		var bulge:=float(body.ccd_radius)*(1.0-cos(minf(PI,angular)*.5))
		var prior: AABB=row.bounds
		row.bounds=prior.merge(_bounds(body,poses)).grow(bulge+CCD.SKIN)
	rows.sort_custom(func(a,b):return a.bounds.position.x<b.bounds.position.x)
	var hits: Array=[]
	var work:=0
	var limited:=false
	for i in rows.size():
		var a: Dictionary=rows[i]
		for j in range(i+1,rows.size()):
			var b: Dictionary=rows[j]
			if b.bounds.position.x>a.bounds.end.x:break
			if not (a.fast or b.fast) or (a.body.fixed and b.body.fixed) or not a.bounds.intersects(b.bounds):continue
			var best: Dictionary={}
			for sa in _ccd_shapes(a,poses):
				for sb in _ccd_shapes(b,poses):
					if not sa.bounds.intersects(sb.bounds):continue
					# Intentional mechanical engagement retains its existing
					# geometry-specific collision rules.
					if M.allowed_overlap(sa.part,sb.part):continue
					work+=1
					if work>CCD.MAX_PAIRS:
						limited=true;break
					var hit:=CCD.sweep(sa.shape,sb.shape,a.start,a.finish,b.start,b.finish)
					if not hit.is_empty() and (best.is_empty() or float(hit.fraction)<float(best.fraction)):
						best=hit;best.a_id=sa.id;best.b_id=sb.id
				if limited:break
			if not best.is_empty():best.a=a;best.b=b;hits.append(best)
			if limited:break
		if limited:break
	if limited:
		# Do not silently let a fast untested body tunnel after the work cap.
		for row in rows:
			if not row.fast:continue
			_rewind_spatial(row,0.0)
			row.body.velocity=Vector3.ZERO;row.body.omega3d=Vector3.ZERO
		warnings.append("Dense fast-body contacts reached the continuous collision budget.")
		return true
	hits.sort_custom(func(a,b):return float(a.fraction)<float(b.fraction))
	var stopped: Dictionary={}
	for hit in hits:
		var a: Dictionary=hit.a;var b: Dictionary=hit.b
		var first: Dictionary=a.body;var second: Dictionary=b.body
		if stopped.has(a.index) or stopped.has(b.index):continue
		var t:=maxf(0.0,float(hit.fraction)-.00001)
		_rewind_spatial(a,t);_rewind_spatial(b,t)
		var point: Vector3=hit.point
		var normal: Vector3=hit.normal
		var relative:=Rigid.velocity_at(first,point)-Rigid.velocity_at(second,point)
		var speed:=relative.dot(normal)
		var inverse:=Rigid.effective_mass(first,point,normal)+Rigid.effective_mass(second,point,normal)
		if speed<0.0 and inverse>1e-12:
			var restitution:=minf(Materials.restitution(str(parts[hit.a_id].material)),Materials.restitution(str(parts[hit.b_id].material))) if speed<-REBOUND_THRESHOLD else 0.0
			var impulse:=normal*(-(1.0+restitution)*speed/inverse)
			_queue_impact_fracture(hit.a_id,normal,impulse.length(),speed)
			_queue_impact_fracture(hit.b_id,-normal,impulse.length(),speed)
			Rigid.impulse(first,point,impulse);Rigid.impulse(second,point,-impulse)
			_record_contact(hit.a_id,impulse/dt,point,poses);_record_contact(hit.b_id,-impulse/dt,point,poses)
		if not first.fixed:stopped[a.index]=true;_sync_simple_body(first)
		if not second.fixed:stopped[b.index]=true;_sync_simple_body(second)
		if "Continuous spatial contact prevented a crossing." not in warnings:warnings.append("Continuous spatial contact prevented a crossing.")
	return not stopped.is_empty()

func _step_spatial_body(body: Dictionary,poses: Dictionary,dt: float) -> void:
	if body.sleeping and Vector3(body.velocity).is_zero_approx() and Vector3(body.omega3d).is_zero_approx():return
	var previous_sleep:=float(body.sleep_time)
	var gravity:=float(blueprint.get("simulation",{}).get("gravity",9.81))
	Rigid.integrate(body,gravity,dt)
	var lowest:=INF
	var contacts: Array=[]
	for id in body.members:
		if parts[id].type=="physical_input":continue
		for shape in P.collision_shapes(motion_piece(id),world_pose(id,poses[id]),true,false):
			for point in Rigid.floor_points(shape,CONTACT_EPS):
				lowest=minf(lowest,point.y)
				contacts.append({"id":id,"point":point})
	if lowest>floor_height+CONTACT_EPS:
		body.sleep_time=0.0
		return
	var correction:=maxf(0.0,floor_height-lowest)
	body.offset.y+=correction
	var supports: Array=[]
	# Prefer support extrema instead of allowing hundreds of redundant face
	# points to multiply solver work on a large resting compound.
	var grounded: Array=contacts.filter(func(row):return float(row.point.y)<=lowest+CONTACT_EPS)
	if grounded.size()>12:
		var selected: Array=[]
		var used: Dictionary={}
		for direction in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK,Vector3(1,0,1),Vector3(-1,0,1),Vector3(1,0,-1),Vector3(-1,0,-1)]:
			var best:=-INF;var index:=-1
			for i in grounded.size():
				var value:=Vector3(grounded[i].point).dot(direction)
				if value>best:best=value;index=i
			if index>=0 and not used.has(index):selected.append(grounded[index]);used[index]=true
		grounded=selected
	for row in grounded:
		var point: Vector3=row.point+Vector3.UP*correction
		if point.y>floor_height+CONTACT_EPS:continue
		var owner:=str(_owners[row.id])
		var axis:=Vector3.ZERO
		var arm:=Vector3.ZERO
		if not owner.is_empty():
			var rotor:=world_pose(owner,poses[owner])
			axis=rotor.basis.y
			arm=point-rotor.origin
		supports.append({"id":row.id,"point":point,"owner":owner,"axis":axis,"arm":arm,"normal":0.0})
	# Bound contact iterations while keeping the normal and friction impulse
	# coupled. Resting faces use their center; tilted shapes use actual support.
	for iteration in 3:
		for row in supports:
			var point: Vector3=row.point
			var owner: String=row.owner
			var axis: Vector3=row.axis
			var arm: Vector3=row.arm
			var rotor_inverse: float=0.0 if owner.is_empty() else mechanism.inverse_inertia(owner)
			var lever:=axis.dot(arm.cross(Vector3.UP))
			var omega: float=0.0 if owner.is_empty() else mechanism.angular_velocity(owner)
			var speed:=Rigid.velocity_at(body,point).y+omega*lever
			var denom:=Rigid.effective_mass(body,point,Vector3.UP)+lever*lever*rotor_inverse
			if speed>=0.0 or denom<=1e-12:continue
			var rebound:=Materials.restitution(str(parts[row.id].material)) if iteration==0 and speed<-REBOUND_THRESHOLD and owner.is_empty() else 0.0
			var value:=-(1.0+rebound)*speed/denom
			_queue_impact_fracture(row.id,Vector3.UP,value,speed)
			Rigid.impulse(body,point,Vector3.UP*value)
			if not owner.is_empty():mechanism.apply_impulse(owner,lever*value)
			row.normal+=value
	for row in supports:
		var point: Vector3=row.point
		var owner: String=row.owner
		var axis: Vector3=row.axis
		var arm: Vector3=row.arm
		var slip:=Rigid.velocity_at(body,point)
		if not owner.is_empty():slip+=axis.cross(arm)*mechanism.angular_velocity(owner)
		slip.y=0.0
		var normal_impulse:=float(row.normal)
		var value:=Vector3.UP*normal_impulse
		if slip.length_squared()>1e-14:
			var direction: Vector3=-slip.normalized()
			var lever:=axis.dot(arm.cross(direction))
			var rotor_inverse: float=0.0 if owner.is_empty() else mechanism.inverse_inertia(owner)
			var denom:=Rigid.effective_mass(body,point,direction)+lever*lever*rotor_inverse
			if denom>1e-12:
				var requested:=slip.length()/denom
				var limit:=friction(parts[row.id])*normal_impulse
				var amount:=minf(requested,limit*(.8 if requested>limit else 1.0))
				var tangent:=direction*amount
				Rigid.impulse(body,point,tangent)
				if not owner.is_empty():mechanism.apply_impulse(owner,lever*amount)
				value+=tangent
		_record_friction(row.id,"Workshop floor",friction(parts[row.id]),normal_impulse,Vector2(value.x,value.z).length(),slip.length(),dt,slip.length()>.001)
		_record_contact(row.id,value/maxf(dt,1e-6),point,poses)
	# Sleep only unarticulated, non-deforming bodies. Contact or external
	# torque wakes them; no idle per-member narrow phase.
	var quiet:=Vector3(body.velocity).length_squared()<1e-6 and Vector3(body.omega3d).length_squared()<1e-4
	if quiet and body.members.all(func(id):return str(_owners[id]).is_empty()) and not structure.active_bodies.has(body_for[body.members[0]]):
		body.sleep_time=previous_sleep+dt
		if float(body.sleep_time)>.25:body.sleeping=true;body.velocity=Vector3.ZERO;body.omega3d=Vector3.ZERO
	else:body.sleep_time=0.0

func _step_body(body: Dictionary,poses: Dictionary,dt: float) -> void:
	var gravity:=float(blueprint.get("simulation",{}).get("gravity",9.81))
	if not body.fixed:
		body.velocity.y-=gravity*dt
		body.offset+=body.velocity*dt
		body.yaw+=float(body.yaw_velocity)*dt
	var lowest:=INF
	var contacts: Array=[]
	for id in body.members:
		if parts[id].type=="physical_input":continue
		var pose:=world_pose(id,poses[id])
		var point:=support_point(motion_piece(id),pose,Vector3.DOWN)
		if point.y<lowest:lowest=point.y
		contacts.append({"id":id,"point":point,"pose":pose})
	if lowest>floor_height+CONTACT_EPS:return
	if not body.fixed and lowest<floor_height:
		body.offset.y+=floor_height-lowest
		for contact in contacts:contact.point.y+=floor_height-lowest
		lowest=floor_height
	contacts=contacts.filter(func(c):return c.point.y<=floor_height+CONTACT_EPS)
	# Choose one effective coefficient for the entire supporting footprint
	# before solving impulses. Rebound must not depend on which foot happens
	# to be visited first. Articulated rotary supports retain their existing
	# inelastic normal constraint (no extra bounce injected into a wheel).
	var rebound:=1.0
	for contact in contacts:
		var support_id:=str(contact.id)
		if not str(_owners[support_id]).is_empty():
			rebound=0.0
			break
		rebound=minf(rebound,Materials.restitution(str(parts[support_id].material)))
	if rebound==1.0:rebound=0.0
	var normal_budget:=0.0
	for contact in contacts:
		var id:=str(contact.id)
		var point: Vector3=contact.point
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
			var effective_rebound:=rebound if normal_speed<-REBOUND_THRESHOLD and not body.fixed and owner.is_empty() else 0.0
			normal_impulse=-(1.0+effective_rebound)*normal_speed/denominator
			if not body.fixed:body.velocity.y+=normal_impulse*inverse_mass
			if not owner.is_empty():mechanism.apply_impulse(owner,normal_lever*normal_impulse)
		normal_budget+=normal_impulse
		contact.owner=owner;contact.rotary_axis=rotary_axis;contact.arm=arm
	# The first normal solve may support the whole body. Share its aggregate
	# reaction across the support contacts instead of counting that full weight
	# and then adding standing weight again at every subsequent foot. Impact
	# and rotor-induced reactions remain in the budget when they exceed weight.
	var normal_share:=maxf(normal_budget,float(body.mass)*gravity*dt)/float(maxi(1,contacts.size()))
	for contact in contacts:
		var id:=str(contact.id)
		var point: Vector3=contact.point
		var radius: Vector3=point-(body.center+body.offset)
		var owner:=str(contact.owner)
		var rotary_axis: Vector3=contact.rotary_axis
		var arm: Vector3=contact.arm
		# Record actual support reaction, not a fictional reaction on an
		# already world-fixed body. Structural analysis uses the last step.
		if not body.fixed:_record_contact(id,Vector3.UP*(normal_share/dt),point,poses)
		var friction_limit:=friction(parts[id])*normal_share
		if friction_limit<=0.0:
			if not body.fixed:_record_friction(id,"Workshop floor",friction(parts[id]),normal_share,0.0,Vector2(body.velocity.x,body.velocity.z).length(),dt,false)
			continue
		var tangent:=rotary_axis.cross(Vector3.UP)
		if tangent.length_squared()<0.001:
			# A chassis foot or vertical shaft slides with ordinary dry friction.
			var planar: Vector3=body.velocity+Vector3.UP.cross(radius)*float(body.yaw_velocity)
			planar.y=0.0
			if planar.length_squared()>1e-12:tangent=-planar.normalized()
			else:
				if not body.fixed:_record_friction(id,"Workshop floor",friction(parts[id]),normal_share,0.0,0.0,dt,false)
				continue
		else:tangent=tangent.normalized()
		var normal_side:=Vector3.UP.cross(tangent)
		var longitudinal:=_contact_impulse(body,owner,point,arm,rotary_axis,tangent,dt)
		var lateral:=_contact_impulse(body,"",point,Vector3.ZERO,Vector3.ZERO,normal_side,dt)
		var requested:=Vector2(longitudinal,lateral)
		var sliding:=requested.length()>friction_limit
		if sliding:requested=requested.normalized()*friction_limit*.8
		_record_friction(id,"Workshop floor",friction(parts[id]),normal_share,requested.length(),Vector2(body.velocity.x,body.velocity.z).length(),dt,sliding)
		var impulse:=tangent*requested.x+normal_side*requested.y
		_record_contact(id,impulse/dt,point,poses)
		if not body.fixed:
			body.velocity+=impulse/float(body.mass)
			body.yaw_velocity+=radius.cross(impulse).y/float(body.yaw_inertia)
		if not owner.is_empty():mechanism.apply_impulse(owner,rotary_axis.dot(arm.cross(tangent))*requested.x)
	if not body.fixed:
		# Contact footprint resists twisting even when its center has zero slip.
		for contact in contacts:
			if not str(contact.owner).is_empty():continue
			var extent:=P.dimensions(parts[contact.id])
			var radius:=Vector2(extent.x,extent.z).length()*.25
			var resistance:=friction(parts[contact.id])*normal_share*radius
			body.yaw_velocity=move_toward(float(body.yaw_velocity),0.0,resistance/maxf(float(body.yaw_inertia),1e-12))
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

func _contact_pairs(poses: Dictionary) -> Array:
	var pairs: Array=[]
	if _fast_kernel!=null and _simple_bodies.size()==bodies.size():
		var native_pairs: PackedInt32Array=_fast_kernel.call("ContactPairs")
		for i in range(0,native_pairs.size(),2):pairs.append([bodies[native_pairs[i]],bodies[native_pairs[i+1]]])
		return pairs
	var spatial: Array=[]
	for body in bodies:spatial.append({"body":body,"bounds":_bounds(body,poses)})
	spatial.sort_custom(func(a,b):return a.bounds.position.x<b.bounds.position.x)
	for i in spatial.size():
		for j in range(i+1,spatial.size()):
			if spatial[j].bounds.position.x>=spatial[i].bounds.end.x:break
			if spatial[i].body.fixed and spatial[j].body.fixed:continue
			if spatial[i].bounds.intersects(spatial[j].bounds):pairs.append([spatial[i].body,spatial[j].body])
	return pairs

func _resolve_body_contacts(poses: Dictionary,dt: float=MAX_CONTACT_STEP) -> bool:
	var changed:=false
	for pair in _contact_pairs(poses):
		var a: Dictionary=pair[0];var b: Dictionary=pair[1]
		var contact: Dictionary={}
		var hit_a: Dictionary={};var hit_b: Dictionary={}
		# Construct each target pose just once per body pair. A conservative
		# part AABB rejects most compound-member combinations before SAT.
		var targets: Array=[]
		for bid in b.members:
			if parts[bid].type=="physical_input":continue
			var bp: Dictionary=motion_piece(bid).duplicate(false)
			var bt:=world_pose(bid,poses[bid]);bp.position=P.encode(bt.origin);bp.rotation=P.encode(bt.basis.get_euler()*180.0/PI)
			targets.append({"part":bp,"bounds":P.physical_bounds(bp,bt).grow(CONTACT_EPS)})
		for aid in a.members:
			if parts[aid].type=="physical_input":continue
			var ap: Dictionary=motion_piece(aid).duplicate(false)
			var at:=world_pose(aid,poses[aid]);ap.position=P.encode(at.origin);ap.rotation=P.encode(at.basis.get_euler()*180.0/PI)
			var bounds:=P.physical_bounds(ap,at).grow(CONTACT_EPS)
			for target in targets:
				if not bounds.intersects(target.bounds):continue
				var bp: Dictionary=target.part
				if M.allowed_overlap(ap,bp):continue
				var info:=P.contact_info(ap,bp)
				if info.is_empty():continue
				if contact.is_empty() or float(info.depth)>float(contact.depth):contact=info;hit_a=ap;hit_b=bp
		if contact.is_empty():continue
		var normal: Vector3=contact.normal
		var point: Vector3=contact.point
		var inv_a:=0.0 if a.fixed else 1.0/float(a.mass)
		var inv_b:=0.0 if b.fixed else 1.0/float(b.mass)
		if inv_a+inv_b<=1e-18:continue
		var correction:=normal*(float(contact.depth)+CONTACT_EPS)/(inv_a+inv_b)
		if not a.fixed:a.offset+=correction*inv_a
		if not b.fixed:b.offset-=correction*inv_b
		var spatial:=bool(a.get("spatial",false)) or bool(b.get("spatial",false))
		var relative_velocity:=Rigid.velocity_at(a,point)-Rigid.velocity_at(b,point)
		var relative:=relative_velocity.dot(normal)
		if relative<0.0:
			var restitution:=minf(Materials.restitution(str(hit_a.material)),Materials.restitution(str(hit_b.material))) if relative<-REBOUND_THRESHOLD else 0.0
			var denominator:=Rigid.effective_mass(a,point,normal)+Rigid.effective_mass(b,point,normal)
			var impulse:=-(1.0+restitution)*relative/maxf(denominator,1e-12)
			var applied:=normal*impulse
			if spatial:
				_queue_impact_fracture(hit_a.id,normal,impulse,relative)
				_queue_impact_fracture(hit_b.id,-normal,impulse,relative)
			Rigid.impulse(a,point,applied);Rigid.impulse(b,point,-applied)
			var slip:=Rigid.velocity_at(a,point)-Rigid.velocity_at(b,point)
			slip-=normal*slip.dot(normal)
			var coefficient:=sqrt(maxf(0.0,friction(hit_a)*friction(hit_b)))
			var amount:=0.0
			var sliding:=false
			if slip.length_squared()>1e-14:
				var tangent: Vector3=-slip.normalized()
				var friction_mass:=Rigid.effective_mass(a,point,tangent)+Rigid.effective_mass(b,point,tangent)
				var requested:=slip.length()/maxf(friction_mass,1e-12)
				sliding=requested>coefficient*impulse
				amount=minf(requested,coefficient*impulse*(.8 if sliding else 1.0))
				var friction_impulse:=tangent*amount
				Rigid.impulse(a,point,friction_impulse);Rigid.impulse(b,point,-friction_impulse)
				applied+=friction_impulse
			_record_friction(hit_a.id,str(hit_b.material),coefficient,impulse,amount,slip.length(),dt,sliding)
			_record_friction(hit_b.id,str(hit_a.material),coefficient,impulse,amount,slip.length(),dt,sliding)
			_record_contact(hit_a.id,applied/maxf(dt,1e-6),point,poses)
			_record_contact(hit_b.id,-applied/maxf(dt,1e-6),point,poses)
		_sync_simple_body(a);_sync_simple_body(b)
		changed=true
		if "Loose assemblies have made physical contact." not in warnings:warnings.append("Loose assemblies have made physical contact.")
	return changed

## Project carriage assemblies onto their guide axis, preserving relative
## orientation and clamping their centre inside the rod's available stroke.
## Rope material transport through the i-th groove. The two span length
## gradients are averaged, so one constraint transfers tension rather than
## accelerating the entire rope. The angular Jacobian includes the pulley
## surface speed. Impulses are equal/opposite and bounded by the capstan law.
func _rope_traction(ids: Array,points: Array,guides: Array,route: Dictionary,poses: Dictionary,tension_n: float,breaking: float,dt: float) -> Dictionary:
	var result: Dictionary={}
	var segments: Array=route.get("segments",[])
	var wraps: Array=route.get("wraps",[])
	if segments.size()!=ids.size()-1 or wraps.size()!=guides.size():return result
	for i in guides.size():
		var g: Dictionary=guides[i]
		var k:=i+1
		var guide_id: String=ids[k]
		var axis:=Vector3(g.axis).normalized()
		var radius:=float(g.radius)
		var spin:=signf(axis.dot((Vector3(segments[i].to)-Vector3(g.center)).cross(Vector3(segments[i].direction))))
		var angular_j: Vector3=-axis*spin*radius
		var gradients: Array[Vector3]=[]
		var body_j: Dictionary={};var body_l: Dictionary={};var rotor_j: Dictionary={}
		var speed:=0.0
		for j in ids.size():
			var gradient:=Vector3.ZERO
			if j==0:gradient=Vector3(segments[0].direction)*.5
			elif j==ids.size()-1:gradient=Vector3(segments[-1].direction)*.5
			elif j==k:gradient=-(Vector3(segments[j-1].direction)+Vector3(segments[j].direction))*.5
			elif j<k:gradient=(Vector3(segments[j].direction)-Vector3(segments[j-1].direction))*.5
			else:gradient=(Vector3(segments[j-1].direction)-Vector3(segments[j].direction))*.5
			gradients.append(gradient)
			var id: String=ids[j]
			var point: Vector3=points[j]
			var index: int=body_for[id]
			var body: Dictionary=bodies[index]
			var direct:=angular_j if j==k else Vector3.ZERO
			speed+=_link_velocity(id,point,poses).dot(gradient)+Rigid.angular(body).dot(direct)
			if not body.fixed:
				body_j[index]=Vector3(body_j.get(index,Vector3.ZERO))+gradient
				body_l[index]=Vector3(body_l.get(index,Vector3.ZERO))+(point-Vector3(body.center)-Vector3(body.offset)).cross(gradient)+direct
			var owner:=str(mechanism.rotor_owner(id))
			if not owner.is_empty():
				var rotor:=world_pose(owner,poses[owner])
				var lever:=rotor.basis.y.dot((point-rotor.origin).cross(gradient)+direct)
				rotor_j[owner]=float(rotor_j.get(owner,0.0))+lever
				speed+=mechanism.angular_velocity(owner)*rotor.basis.y.dot(direct)
		var inverse: float=mechanism.joint_inverse_mass(rotor_j)
		for index in body_j:
			var body: Dictionary=bodies[index]
			var lever: Vector3=body_l[index]
			inverse+=Vector3(body_j[index]).length_squared()/float(body.mass)+lever.dot(Rigid.inverse_world(body)*lever)
		var coefficient:=float(parts[guide_id].parameters.get("rope_friction",.3))
		var cap:=minf(RopeRoute.traction_limit(tension_n,coefficient,float(wraps[i])),2.0*maxf(0.0,breaking-tension_n))
		var impulse:=clampf(-speed/inverse,-cap*dt,cap*dt) if inverse>1e-12 else 0.0
		for j in ids.size():_apply_link_force(ids[j],points[j],gradients[j]*(impulse/dt),poses,dt)
		var pulley_body: Dictionary=bodies[body_for[guide_id]]
		if not pulley_body.fixed:
			Rigid.angular_impulse(pulley_body,angular_j*impulse)
			_sync_simple_body(pulley_body)
		var pulley_owner:=str(mechanism.rotor_owner(guide_id))
		if not pulley_owner.is_empty():
			var pulley_pose:=world_pose(pulley_owner,poses[pulley_owner])
			mechanism.apply_impulse(pulley_owner,pulley_pose.basis.y.dot(angular_j)*impulse)
		var difference:=absf(impulse)/dt
		result[guide_id]={"rope_slip_speed":absf(speed+inverse*impulse),"rope_traction_force":difference,"rope_torque":difference*radius,"rope_friction_loss":maxf(0.0,-impulse*speed-.5*inverse*impulse*impulse)/dt,"rope_tension_low":maxf(0.0,tension_n-difference*.5),"rope_tension_high":tension_n+difference*.5}
	return result

## A prismatic joint must react on BOTH connected assemblies. The rail is
## not an infinite-mass target unless the construction actually anchors it.
## Solve transverse motion, rotation, end stops and axial friction with
## point/angular impulses. Record overload before releasing the constraint.
func _apply_passive_guides(poses: Dictionary,dt: float,apply_friction: bool) -> void:
	guide_readings.clear()
	for link in passive_guides:
		if not body_for.has(link.a) or not body_for.has(link.b):continue
		var rail: Dictionary=bodies[body_for[link.a]]
		var carriage: Dictionary=bodies[body_for[link.b]]
		if rail==carriage:continue
		var p: Dictionary=parts[link.b].parameters
		if apply_friction:link.reaction=Vector3.ZERO;link.moment=Vector3.ZERO
		var rail_pose:=world_pose(link.a,poses[link.a])
		var carriage_pose:=world_pose(link.b,poses[link.b])
		var direction:=rail_pose.basis.y.normalized()
		var delta:=carriage_pose.origin-rail_pose.origin
		var reach:=float(link.reach)
		var raw_travel:=delta.dot(direction)
		var travel:=raw_travel
		if absf(raw_travel)>=reach:link.detached=true
		var target:=rail_pose.origin+direction*travel
		var error:=carriage_pose.origin-target
		var rating:=float(p.guide_load)
		if not bool(link.failed) and not bool(link.get("detached",false)):
			var axes: Array[Vector3]=[rail_pose.basis.x.normalized(),rail_pose.basis.z.normalized()]
			for axis in axes:
				var relative: Vector3=Rigid.velocity_at(carriage,carriage_pose.origin)-Rigid.velocity_at(rail,target)
				var inverse:=Rigid.effective_mass(rail,target,axis)+Rigid.effective_mass(carriage,carriage_pose.origin,axis)
				if inverse>1e-12:
					var bias:=clampf(error.dot(axis)*.22/dt,-1.0,1.0)
					var impulse:=axis*(-(relative.dot(axis)+bias)/inverse)
					Rigid.impulse(carriage,carriage_pose.origin,impulse)
					Rigid.impulse(rail,target,-impulse)
					link.reaction+=impulse
			var axial_speed: float=(Rigid.velocity_at(carriage,carriage_pose.origin)-Rigid.velocity_at(rail,target)).dot(direction)
			var axial_inverse:=Rigid.effective_mass(rail,target,direction)+Rigid.effective_mass(carriage,carriage_pose.origin,direction)
			if axial_inverse>1e-12:
				var axial_impulse:=0.0
				if apply_friction:
					var drag:=float(p.guide_friction)+absf(axial_speed)*float(p.guide_damping)
					axial_impulse=clampf(-axial_speed/axial_inverse,-drag*dt,drag*dt)
				Rigid.impulse(carriage,carriage_pose.origin,direction*axial_impulse)
				Rigid.impulse(rail,target,-direction*axial_impulse)
				link.reaction+=direction*axial_impulse
			var desired_basis: Basis=rail_pose.basis*link.relative_basis
			var q: Quaternion=(desired_basis.get_rotation_quaternion()*carriage_pose.basis.get_rotation_quaternion().inverse()).normalized()
			if q.w<0.0:q=-q
			var angular_error:=q.get_axis()*q.get_angle() if absf(q.w)<.9999999 else Vector3.ZERO
			var rail_tensor:=Rigid.inverse_world(rail)
			var carriage_tensor:=Rigid.inverse_world(carriage)
			for axis in [rail_pose.basis.x.normalized(),direction,rail_pose.basis.z.normalized()]:
				var inverse:=Vector3(axis).dot(rail_tensor*Vector3(axis)+carriage_tensor*Vector3(axis))
				if inverse<=1e-12:continue
				var relative:=Rigid.angular(carriage)-Rigid.angular(rail)
				var correction:=clampf(angular_error.dot(axis)*.22/dt,-4.0,4.0)
				var angular_impulse: Vector3=Vector3(axis)*(correction-relative.dot(axis))/inverse
				Rigid.angular_impulse(carriage,angular_impulse)
				Rigid.angular_impulse(rail,-angular_impulse)
				link.moment+=angular_impulse
			var load: float=Vector3(link.reaction).length()/dt+Vector3(link.moment).length()/(dt*maxf(.001,float(p.length)*.5))
			if load>rating:
				link.failed=true
				if not "Sliding guide exceeded its load rating." in warnings:warnings.append("Sliding guide exceeded its load rating.")
			elif not apply_friction:
				# Remove residual positional error without changing velocities
				# or teleporting the free rail's entire mass.
				var inv_rail:=0.0 if rail.fixed else 1.0/float(rail.mass)
				var inv_carriage:=0.0 if carriage.fixed else 1.0/float(carriage.mass)
				var total:=inv_rail+inv_carriage
				if total>0.0:
					if not rail.fixed:rail.offset+=error*(inv_rail/total)
					if not carriage.fixed:carriage.offset-=error*(inv_carriage/total)
			for body in [rail,carriage]:
				if not body.fixed:_sync_simple_body(body)
		var reading: Dictionary={"guide_status":"Overloaded / released" if bool(link.failed) else ("Detached" if bool(link.get("detached",false)) else "Engaged"),"guide_failed":bool(link.failed),"guide_position":travel,"guide_travel":reach*2.0,"guide_force":Vector3(link.reaction).length()/dt,"guide_moment":Vector3(link.moment).length()/dt,"guide_rating":rating,"guide_speed":(Rigid.velocity_at(carriage,carriage_pose.origin)-Rigid.velocity_at(rail,target)).dot(direction)}
		guide_readings[link.b]=reading
		if not guide_readings.has(link.a):guide_readings[link.a]=reading.duplicate()
		else:
			guide_readings[link.a].guide_force+=reading.guide_force
			guide_readings[link.a].guide_moment+=reading.guide_moment
			guide_readings[link.a].guide_failed=bool(guide_readings[link.a].guide_failed) or bool(reading.guide_failed)
