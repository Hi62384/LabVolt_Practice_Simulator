extends RefCounted
## One clock for the existing circuit solver and the mechanical constraints.
## Construction data is immutable. Only committed electrical time can advance
## mechanics, including when the native firmware worker is asynchronous.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Mechanical=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Electrical=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const ContactEnvironment=preload("res://scripts/campus/facilities/circuit_studio/precision_environment.gd")
const Rigid=preload("res://scripts/campus/facilities/circuit_studio/precision_rigid_body.gd")
const Fluid=preload("res://scripts/campus/facilities/circuit_studio/precision_fluid.gd")
const OpenFluid=preload("res://scripts/campus/facilities/circuit_studio/precision_open_fluid.gd")
var open_fluid:=OpenFluid.new()
const Circuit=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical_runtime.gd")
const STEP:=0.0005
const MECHANICAL_STEP:=0.002
const MAX_STEPS:=80
const EDITOR_WORK_USEC:=5000
const WORLD_WORK_USEC:=6000
const BUDGET_CHUNK:=0.008
var blueprint: Dictionary={}
var library: Dictionary={}
var mechanical: RefCounted
var fluid: RefCounted
var electrical: RefCounted
var error:=""
var time:=0.0
var paused:=false
var _clock:=0.0
var _closed:=true
var _has_circuit:=false
var _bodies: Array=[]
var _body_for: Dictionary={}
var _last_snapshot: Dictionary={}
var _slow:=false
var last_work_usec:=0
var last_budget_usec:=0
var dropped_time:=0.0
var _disconnected: Array=[]
var _mechanical_clock:=0.0
var _payload_cache_generation:=-1
var _payload_cache: Dictionary={}
var _integrated_signals: Dictionary={}
var _latest_signals: Dictionary={}
var environment_floor:=0.0
var _environment_clear:=Callable()
var _environment: RefCounted

func configure_environment(floor_height: float=0.0,is_clear: Callable=Callable()) -> bool:
	if not is_finite(floor_height) or absf(floor_height)>1000.0:return false
	environment_floor=floor_height
	_environment_clear=is_clear
	if is_instance_valid(_environment):_environment.configure_environment(environment_floor,_environment_clear)
	_last_snapshot.clear()
	return true

func configure(design: Dictionary,custom_library: Dictionary={}) -> String:
	close()
	error=P.validate(design)
	if not error.is_empty():return error
	blueprint=design.duplicate(true)
	library=custom_library.duplicate(true)
	mechanical=Mechanical.new()
	error=mechanical.configure(blueprint)
	if not error.is_empty():
		close()
		return error
	_has_circuit=blueprint.parts.any(func(part):return Electrical.is_electrical(part)) or not blueprint.get("wires",[]).is_empty()
	if _has_circuit:
		electrical=Circuit.new()
		if not electrical.configure(blueprint,library):
			error=electrical.error
			close()
			return error
	fluid=Fluid.new();fluid.configure(blueprint,mechanical)
	_compile_bodies()
	_disconnected=P.unanchored(blueprint)
	time=0.0;_clock=0.0;_mechanical_clock=0.0;_integrated_signals.clear();_latest_signals.clear();_slow=false;paused=false;_closed=false
	last_work_usec=0;last_budget_usec=0;dropped_time=0.0
	_last_snapshot.clear()
	return ""

var _grabs: Dictionary={}
var _grab_force_limits: Dictionary={}

func close() -> void:
	_grabs.clear();_grab_force_limits.clear();open_fluid.clear();_payload_cache_generation=-1;_payload_cache.clear()
	if is_instance_valid(electrical):electrical.close()
	if is_instance_valid(_environment):_environment.release_native()
	if is_instance_valid(mechanical):mechanical.release_native()
	electrical=null;mechanical=null;_environment=null;fluid=null
	_bodies.clear();_body_for.clear();_last_snapshot.clear()
	_clock=0.0;_closed=true

func reset() -> void:
	var saved:=blueprint.duplicate(true)
	var definitions:=library.duplicate(true)
	configure(saved,definitions)

func _compile_bodies() -> void:
	_environment=ContactEnvironment.new()
	_environment.configure(blueprint,mechanical)
	var definitions:=library.duplicate(true)
	definitions.merge(blueprint.get("definitions",{}),true)
	_environment.configure_cables(definitions)
	_environment.configure_environment(environment_floor,_environment_clear)
	_bodies=_environment.bodies
	_body_for=_environment.body_for

## Work budgets are soft deadlines: finish the currently committed solver
## interval and its contact response, never drop an electrical barrier or
## secretly enlarge physical dt. Headless callers can request exact stepping.
func advance(delta: float,work_budget_usec: int=0) -> void:
	if _closed or paused or not is_finite(delta) or delta<=0.0:return
	var started:=Time.get_ticks_usec()
	last_budget_usec=maxi(0,work_budget_usec)
	_environment.capture_before_advance()
	_clock+=minf(delta,0.25)
	dropped_time+=maxf(0.0,delta-.25)+maxf(0.0,_clock-.25)
	_clock=minf(.25,_clock)
	_slow=false
	var contact_elapsed:=0.0
	var coupled: bool=not _grabs.is_empty() or not _environment.flexible_links.is_empty() or not _environment.passive_guides.is_empty()
	var submitted_steps:=0
	for _iteration in MAX_STEPS:
		if work_budget_usec>0 and _iteration>0 and Time.get_ticks_usec()-started>=work_budget_usec:
			_slow=true
			break
		var pending: bool=_has_circuit and electrical.has_pending_step()
		if not pending and (_clock<STEP-1e-10 or submitted_steps>=MAX_STEPS):break
		var submitted:=0.0 if pending else STEP
		if not _has_circuit:
			# No electrical solver or native CPU barrier exists. Coalesce empty
			# 0.5ms samples up to the next exact mechanical boundary.
			var available:=mini(floori((_clock+1e-10)/STEP),MAX_STEPS-submitted_steps)
			var to_boundary:=maxi(1,roundi((MECHANICAL_STEP-_mechanical_clock)/STEP))
			submitted=float(mini(available,to_boundary))*STEP
		if submitted>0.0:
			_clock=maxf(0.0,_clock-submitted)
			submitted_steps+=roundi(submitted/STEP)
		var elapsed:=submitted
		var signals: Dictionary={}
		if _has_circuit:
			var result: Dictionary=electrical.step(submitted,mechanical.electrical_feedback())
			if not bool(result.get("ok",false)):
				error=str(result.get("error","Electrical simulation could not advance"))
				break
			elapsed=float(result.get("elapsed",0.0))
			signals=result.get("signals",{})
			if elapsed<=0.0:break
		# Electrical companion models run at 2 kHz. Integrating their actual
		# current over four samples gives a 500 Hz mechanical update without
		# turning PWM into a decorative on/off motor rule.
		_mechanical_clock+=elapsed
		_latest_signals=signals
		for id in signals:
			if not _integrated_signals.has(id):_integrated_signals[id]={"current":0.0,"voltage":0.0}
			for field in ["current","voltage"]:_integrated_signals[id][field]+=float(signals[id].get(field,0.0))*elapsed
		if _mechanical_clock>=MECHANICAL_STEP-1e-10:
			var average: Dictionary=_latest_signals.duplicate(true)
			for id in _integrated_signals:
				if not average.has(id):average[id]={}
				for field in ["current","voltage"]:average[id][field]=_integrated_signals[id][field]/_mechanical_clock
			_apply_payload_gravity()
			_apply_grabs(_mechanical_clock)
			fluid.advance(_mechanical_clock,mechanical)
			mechanical.fluid_forces=fluid.cylinder_forces
			mechanical.fluid_drive_torques=fluid.turbine_torques
			mechanical.fluid_stiffness=fluid.cylinder_stiffness
			mechanical.advance(_mechanical_clock,average)
			_mechanical_clock=0.0;_integrated_signals.clear()
		time+=elapsed
		contact_elapsed+=elapsed
		if (coupled and _mechanical_clock==0.0) or (work_budget_usec>0 and contact_elapsed>=BUDGET_CHUNK-1e-10):
			_gravity(contact_elapsed)
			contact_elapsed=0.0
			_environment.capture_before_advance()
	if contact_elapsed>0.0:_gravity(contact_elapsed)
	last_work_usec=Time.get_ticks_usec()-started
	if _clock>=maxf(delta,MECHANICAL_STEP) or (work_budget_usec>0 and last_work_usec>work_budget_usec):_slow=true
	_last_snapshot.clear()

func _gravity(delta: float) -> void:
	_environment.magnetic_signals=_latest_signals
	if _has_circuit and not _environment.cable_links.is_empty():
		for id in electrical.wire_damage:
			if bool(electrical.wire_damage[id].failed):_environment.disabled_cables[id]=true
	_environment.advance(delta)
	if not fluid.open_liquid_ids.is_empty():open_fluid.advance(fluid,_environment,mechanical.poses(),delta)
	if _has_circuit:
		for id in _environment.cable_readings:
			if bool(_environment.cable_readings[id].mechanically_broken):electrical.break_wire(id)

func set_input(id: String,values: Dictionary) -> bool:
	if _closed or values.size()>8 or var_to_bytes(values).size()>2048:return false
	if mechanical.parts.has(id) and mechanical.parts[id].type=="physical_input":
		if values.size()==1 and values.has("max_force"):
			var value: Variant=values.max_force
			if not (value is int or value is float) or not is_finite(float(value)) or float(value)<.01 or float(value)>10000.0:return false
			_grab_force_limits[id]=float(value);_last_snapshot.clear();return true
		if values.size()==1 and values.get("grab_release",false)==true:
			_grabs.erase(id);return true
		if values.size()!=1 or not P.valid_vector(values.get("grab_target"),-P.MAX_POSITION,P.MAX_POSITION):return false
		if not _body_for.has(id) or _bodies[_body_for[id]].members.size()<2:return false
		_grabs[id]=P.vector(values.grab_target)
		return true
	var accepted: bool=fluid.set_input(id,values)
	if not accepted and _has_circuit:accepted=electrical.set_input(id,values)
	if not accepted and mechanical.has_method("apply_input"):accepted=mechanical.apply_input(id,values)
	if accepted:_last_snapshot.clear()
	return accepted

## Gravity acts on the actual moving payload of each rotary joint. Reflect
## its torque through the same native/reference solver as all other loads.
func _apply_payload_gravity() -> void:
	mechanical.external_torques.clear()
	var gravity:=float(blueprint.get("simulation",{}).get("gravity",9.81))
	if gravity<=0.0 or mechanical._followers.is_empty():return
	var poses: Dictionary=mechanical.poses()
	# Load-path membership is topology, not a per-timestep calculation.
	if _payload_cache_generation!=int(mechanical.payload_generation):
		_payload_cache_generation=int(mechanical.payload_generation)
		_payload_cache.clear()
		var adjacency: Dictionary={}
		for joint in mechanical._followers:
			if joint.kind=="slider":continue
			if not adjacency.has(joint.a):adjacency[joint.a]=[]
			adjacency[joint.a].append_array(mechanical._payload_members.get(joint.b,[joint.b]))
		for owner in adjacency:
			var members: Dictionary={}
			var queue: Array=adjacency[owner].duplicate()
			var cursor:=0
			while cursor<queue.size():
				var id: String=queue[cursor];cursor+=1
				if members.has(id) or id==owner:continue
				members[id]=true
				if adjacency.has(id):queue.append_array(adjacency[id])
			_payload_cache[owner]=members.keys()
	for owner in _payload_cache:
		if not poses.has(owner):continue
		var members: Array=_payload_cache[owner]
		var pivot: Transform3D=_environment.world_pose(owner,poses[owner])
		var direction:=pivot.basis.y.normalized()
		if absf(direction.y)>.999999:continue
		var torque:=0.0
		for id in members:
			if id==owner or not poses.has(id) or mechanical.parts[id].type=="physical_input":continue
			var payload: Transform3D=_environment.world_pose(id,poses[id])
			var weight:=Vector3.DOWN*(gravity*Mechanical.mass(mechanical.parts[id]))
			torque+=direction.dot((payload.origin-pivot.origin).cross(weight))
		if is_finite(torque):mechanical.external_torques[owner]=torque

# A spring-damper applies bounded forces, never overwrites a physical pose.
func _apply_grabs(dt: float) -> void:
	_environment.grab_loads.clear()
	if _grabs.is_empty():return
	var poses: Dictionary=mechanical.poses()
	for id in _grabs:
		if not _body_for.has(id) or not poses.has(id):continue
		var body: Dictionary=_bodies[_body_for[id]]
		var part: Dictionary=mechanical.parts[id]
		# A handle is an interaction marker, not a projectile.
		if part.type=="physical_input" and body.members.size()<=1:continue
		var params: Dictionary=part.parameters
		var pose: Transform3D=_environment.world_pose(id,poses[id])
		var application: Vector3=pose.origin-pose.basis.y*P.dimensions(part).y*.5 if part.type=="physical_input" else pose.origin
		var velocity:=Rigid.velocity_at(body,application)
		var owner: String=mechanical.rotor_owner(id)
		var pivot:=Vector3.ZERO
		var axis:=Vector3.ZERO
		if not owner.is_empty():
			var rotor: Transform3D=_environment.world_pose(owner,poses[owner])
			pivot=rotor.origin;axis=rotor.basis.y
			velocity+=axis.cross(application-pivot)*mechanical.angular_velocity(owner)
		var target: Vector3=_grabs[id]
		var force:=pose.basis.inverse()*((target-pose.origin)*float(params.grab_stiffness)-velocity*float(params.grab_damping))
		if not params.allow_x:force.x=0.0
		if not params.allow_y:force.y=0.0
		if not params.allow_z:force.z=0.0
		force=(pose.basis*force).limit_length(float(_grab_force_limits.get(id,params.max_force)))
		_environment.grab_loads[id]={"force":force,"torque":(application-pose.origin).cross(force)}
		if not owner.is_empty():mechanical.apply_impulse(owner,axis.dot((application-pivot).cross(force))*dt)
		if not body.fixed:
			Rigid.impulse(body,application,force*dt)
			_environment._sync_simple_body(body)

func snapshot() -> Dictionary:
	if _closed:return {"parts":[],"measurements":{},"inputs":{},"warnings":[error] if not error.is_empty() else [],"time":time,"ok":false}
	if not _last_snapshot.is_empty():return _last_snapshot.duplicate(true)
	var electrical_state: Dictionary=electrical.snapshot() if _has_circuit else {"measurements":{},"inputs":{},"pending":false}
	var mechanical_state: Dictionary=mechanical.snapshot()
	var measurements: Dictionary=electrical_state.get("measurements",{}).duplicate(true)
	var poses: Dictionary=mechanical.poses()
	var visible: Array=[]
	var originals: Array=blueprint.parts
	if not _environment.fracture_geometry.is_empty():
		originals=blueprint.parts.duplicate()
		var original_ids: Dictionary={}
		for part in originals:original_ids[part.id]=true
		for id in _environment.fracture_geometry:
			if not original_ids.has(id):originals.append(_environment.fracture_geometry[id])
	for original in originals:
		# The final public snapshot is deeply copied once. Static geometry
		# need not be deeply copied per constituent before that copy.
		var part: Dictionary=_environment.parts.get(original.id,original).duplicate(false)
		var transform: Transform3D=_environment.world_pose(part.id,poses[part.id])
		var body: Dictionary=_bodies[_body_for[part.id]]
		part.position=P.encode(transform.origin)
		part.rotation=P.encode(transform.basis.get_euler()*180.0/PI)
		if _environment.structure.deformations.has(part.id):part.deformation=_environment.structure.deformations[part.id].duplicate(true)
		if part.type=="servo":part.actuator_angle=mechanical.angular_position(part.id)-deg_to_rad(float(part.parameters.initial_angle))
		elif part.type=="solenoid" or part.type in Mechanical.CYLINDERS:part.actuator_displacement=float(mechanical.states[part.id].displacement)
		visible.append(part)
		if _environment.fracture_geometry.has(part.id):
			if not measurements.has(part.id):measurements[part.id]={}
			measurements[part.id].merge({"structural_failed":true,"fragment_of":_environment.fracture_roots[part.id],"mass":Mechanical.mass(part)},true)
		if Mechanical.CATALOG.has(part.type):
			if not measurements.has(part.id):measurements[part.id]={}
			var reading: Dictionary=mechanical_state.parts[part.id].duplicate(true)
			# Electrical current and supply power are measured at the actual
			# terminals. Retain them when adding mechanical observations.
			for key in ["current","power"]:reading.erase(key)
			measurements[part.id].merge(reading,true)
			measurements[part.id].angle_degrees=rad_to_deg(float(reading.get("angle",0.0)))
			measurements[part.id].mass=Mechanical.mass(part)
			if part.type=="physical_input":
				measurements[part.id].max_force=float(_grab_force_limits.get(part.id,part.parameters.max_force))
				var applied: Vector3=_environment.grab_loads.get(part.id,{}).get("force",Vector3.ZERO)
				measurements[part.id].force=applied.length()
				measurements[part.id].applied_force=applied.length()
	for id in fluid.readings:
		if not measurements.has(id):measurements[id]={}
		measurements[id].merge(fluid.readings[id],true)
	for id in _environment.flexible_readings:
		if not measurements.has(id):measurements[id]={}
		measurements[id].merge(_environment.flexible_readings[id],true)
	var applied_by_body: Dictionary={}
	for source in [_environment.grab_loads,_environment.flexible_loads,_environment.magnetic_loads]:
		for member in source:
			if not _body_for.has(member):continue
			var index: int=_body_for[member]
			var force: Vector3=source[member].get("force",Vector3.ZERO)
			applied_by_body[index]=Vector3(applied_by_body.get(index,Vector3.ZERO))+force
	for id in _environment.friction_readings:
		if not measurements.has(id):measurements[id]={}
		measurements[id].merge(_environment.friction_readings[id],true)
		measurements[id].applied_force=Vector3(applied_by_body.get(_body_for.get(id,-1),Vector3.ZERO)).length()
	for id in _environment.guide_readings:
		if not measurements.has(id):measurements[id]={}
		measurements[id].merge(_environment.guide_readings[id],true)
	for id in _environment.structure.readings:
		if not measurements.has(id):measurements[id]={}
		var previous_warning:=str(measurements[id].get("warning",""))
		measurements[id].merge(_environment.structure.readings[id],true)
		if not previous_warning.is_empty() and not str(_environment.structure.readings[id].get("warning","")).is_empty():measurements[id].warning=previous_warning+" · "+str(_environment.structure.readings[id].warning)
	for id in _environment.magnetics.readings:
		if not measurements.has(id):measurements[id]={}
		measurements[id].merge(_environment.magnetics.readings[id],true)
	_environment.update_cable_routes(poses)
	for id in _environment.cable_readings:
		if electrical_state.get("wire_measurements",{}).has(id):electrical_state.wire_measurements[id].merge(_environment.cable_readings[id],true)
	var wire_points: Dictionary={}
	var wires: Array=blueprint.get("wires",[]).duplicate(true)
	for wire in wires:
		if _body_for.get(wire.a.part,-1)==_body_for.get(wire.b.part,-2):
			var transform: Transform3D=_environment.body_transform(_bodies[_body_for[wire.a.part]])
			wire.points=wire.points.map(func(point):return P.encode(transform*P.vector(point)))
		if _environment.cable_routes.has(wire.id):wire.points=_environment.cable_routes[wire.id].duplicate(true)
		wire_points[wire.id]=wire.points.duplicate(true)
	var warnings: Array=mechanical_state.diagnostics.duplicate()
	warnings.append_array(_environment.warnings)
	if open_fluid.limited:warnings.append("Open liquid particle budget reached; outlet backpressure preserves remaining inventory.")
	for id in electrical_state.get("wire_measurements",{}):
		var reading: Dictionary=electrical_state.wire_measurements[id]
		if not str(reading.get("warning","")).is_empty():warnings.append("Cable "+str(id).right(4)+" · "+str(reading.warning))
	for id in measurements:
		var reading: Dictionary=measurements[id]
		if not str(reading.get("warning","")).is_empty():warnings.append("Component "+str(id).right(4)+" · "+str(reading.warning))
	if not error.is_empty():warnings.append(error)
	if _slow:warnings.append("Simulation workload limited · %.1f ms CPU · %.1f ms queued. Physical timestep unchanged."%[float(last_work_usec)/1000.0,_clock*1000.0])
	if not _disconnected.is_empty():warnings.append("%d loose components are free to fall onto the floor."%_disconnected.size())
	var inputs: Dictionary=electrical_state.get("inputs",{}).duplicate(true)
	inputs.merge(fluid.input_records(),true)
	_last_snapshot={"parts":visible,"wires":wires,"wire_points":wire_points,"wire_measurements":electrical_state.get("wire_measurements",{}),"measurements":measurements,"inputs":inputs,"audio":electrical_state.get("audio",{}),"warnings":warnings,"time":time,"pending":bool(electrical_state.get("pending",false)),"ok":error.is_empty(),"connections":mechanical_state.connections,"fracture_geometry":_environment.fracture_geometry.duplicate(true),"liquid_particles":open_fluid.snapshot(),"performance":{"work_usec":last_work_usec,"budget_usec":last_budget_usec,"queued_seconds":_clock,"dropped_seconds":dropped_time,"limited":_slow}}
	return _last_snapshot.duplicate(true)

func fluid_inventory() -> Dictionary:
	return fluid.inventory_state() if not _closed and is_instance_valid(fluid) else {}

func restore_fluid_inventory(record: Variant) -> bool:
	if _closed or not is_instance_valid(fluid):return false
	if not fluid.restore_inventory(blueprint,record):return false
	_last_snapshot.clear()
	return true

func probe(a: Dictionary,b: Dictionary) -> Dictionary:
	return electrical.probe(a,b) if _has_circuit and not _closed else {"ok":false,"error":"This invention has no electrical circuit"}
