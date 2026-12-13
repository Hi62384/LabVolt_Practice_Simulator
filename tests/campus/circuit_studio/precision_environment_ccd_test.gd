extends SceneTree
## First-contact regressions for rotating mechanisms. A clear final pose does
## not permit the swept arm to pass through a floor or a thin workshop wall.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Contact=preload("res://scripts/campus/facilities/circuit_studio/precision_environment.gd")
var checks:=0
var errors: Array=[]

func _init() -> void:call_deferred("run")
func check(value: bool,label: String) -> void:
	checks+=1
	if not value:errors.append(label);push_error(label)

func fixture(floor_motion: bool,mirror: bool=false) -> Dictionary:
	var hinge:=M.component("hinge",Vector3(0,.08,0))
	if floor_motion:hinge.rotation=[90,0,0]
	var arm:=P.block("nylon",Vector3(-.06 if mirror else .06,.08,0),Vector3(.104,.01,.01))
	var design:=P.empty("Swept mechanism contact")
	design.parts=[hinge,arm];design.joints=[{"a":hinge.id,"b":arm.id,"kind":"rotor"}]
	return P.with_contacts(design)

func prepare(design: Dictionary,reference: bool) -> RefCounted:
	var runtime:=Runtime.new()
	var issue:=runtime.configure(design)
	check(issue.is_empty(),"CCD fixture configures: "+issue)
	if reference:runtime.mechanical._kernel=null;runtime.mechanical._kernel_ready=false
	return runtime

func run() -> void:
	var start:=Time.get_ticks_msec()
	for reference in [false,true]:
		for torque in [1.0,3.0,10.0]:
			var design:=fixture(true)
			var runtime:=prepare(design,reference)
			runtime.set_input(design.parts[0].id,{"torque":-torque})
			runtime.advance(.04)
			var state: Dictionary=runtime.snapshot()
			var reading: Dictionary=state.measurements[design.parts[0].id]
			var low:=Contact.support_point(state.parts[1],P.pose(state.parts[1]),Vector3.DOWN).y
			check(float(reading.angle)>-.76 and float(reading.angle)<-.74,"High-speed arm stops at FIRST floor contact, torque="+str(torque)+" reference="+str(reference))
			check(low>=-Contact.CONTACT_EPS*1.3 and absf(float(reading.omega))<1e-8,"Floor sweep prevents penetration and removes approaching angular momentum")
			if torque==1.0:
				var stopped_angle:=float(reading.angle)
				runtime.set_input(design.parts[0].id,{"torque":.1})
				runtime.advance(.01)
				reading=runtime.snapshot().measurements[design.parts[0].id]
				check(float(reading.angle)>stopped_angle+.001 and float(reading.omega)>0,"Reversing torque releases a floor contact")
			runtime.close()
		var mirrored:=fixture(true,true)
		var mirrored_runtime:=prepare(mirrored,reference)
		mirrored_runtime.set_input(mirrored.parts[0].id,{"torque":3.0})
		mirrored_runtime.advance(.04)
		var mirror_angle:=float(mirrored_runtime.snapshot().measurements[mirrored.parts[0].id].angle)
		check(mirror_angle>.74 and mirror_angle<.76,"Mirrored arm preserves floor sweep sign")
		mirrored_runtime.close()
		for torque in [.1,3.0]:
			var design:=fixture(false)
			var runtime:=prepare(design,reference)
			runtime.configure_environment(0.0,func(bounds: AABB):return bounds.end.z<.03)
			runtime.set_input(design.parts[0].id,{"torque":-torque})
			runtime.advance(.04)
			var bounds: AABB=runtime._environment._bounds(runtime._bodies[0],runtime.mechanical.poses())
			var reading: Dictionary=runtime.snapshot().measurements[design.parts[0].id]
			check(bounds.end.z<=.030002 and float(reading.angle)>-.3 and float(reading.angle)<0,"Fixed moving joint rolls back before a workshop obstacle, torque="+str(torque))
			check(absf(float(reading.omega))<1e-8,"Workshop contact stalls the actual joint, even while housing stays fixed")
			var stopped:=float(reading.angle)
			runtime.set_input(design.parts[0].id,{"torque":.1});runtime.advance(.01)
			reading=runtime.snapshot().measurements[design.parts[0].id]
			check(float(reading.angle)>stopped+.001 and float(reading.omega)>0,"Reversing torque releases a workshop wall contact")
			runtime.close()
		# A rotor and a fixed pole on one connected base are different moving
		# surfaces even though the body compiler groups them together.
		var assembly:=fixture(false)
		var hinge_id: String=assembly.parts[0].id
		var base:=P.block("steel",Vector3(0,.02,0),Vector3(.4,.04,.4))
		var pole:=P.block("softwood",Vector3(.06,.08,.05),Vector3(.01,.08,.01))
		assembly.parts.push_front(base);assembly.parts.append(pole)
		assembly=P.with_contacts(assembly)
		var internal_runtime:=prepare(assembly,reference)
		internal_runtime.set_input(hinge_id,{"torque":-3.0})
		internal_runtime.advance(.04)
		var stopped: Dictionary=internal_runtime.snapshot().measurements[hinge_id]
		check(float(stopped.angle)<0.0 and float(stopped.angle)>-1.5 and absf(float(stopped.omega))<1e-8,"Rotating arm stalls against a pole on its own base")
		internal_runtime.close()
		var design:=fixture(false)
		var runtime:=prepare(design,reference)
		var wall:=AABB(Vector3(-1,-1,.04),Vector3(2,2,.00005))
		runtime.configure_environment(0.0,func(bounds: AABB):return not bounds.intersects(wall))
		runtime.set_input(design.parts[0].id,{"torque":-3.0})
		runtime.advance(.04)
		var reading: Dictionary=runtime.snapshot().measurements[design.parts[0].id]
		check(absf(float(reading.angle))<1.0 and absf(float(reading.omega))<1e-8,"Conservative arc bounds catch a 50 micrometre wall even after many would-be revolutions")
		runtime.close()
		runtime=prepare(design,reference)
		runtime.set_input(design.parts[0].id,{"torque":3.0});runtime.advance(.04)
		reading=runtime.snapshot().measurements[design.parts[0].id]
		check(float(reading.omega)>100 and float(reading.angle)>TAU,"Clear rotational sweeps preserve real angular velocity and multiple revolutions")
		runtime.close()
	# Deterministically sweep a fast moving plunger across a thin obstacle.
	for reference in [false,true]:
		var slider_design:=P.empty("Solenoid travel obstruction")
		var actuator:=M.component("solenoid",Vector3(0,.1,0))
		var stop:=P.block("steel",Vector3(0,.1255,0),Vector3(.009,.001,.009))
		slider_design.parts=[actuator,stop];slider_design.simulation={"fixed":true,"gravity":0.0};slider_design=P.with_contacts(slider_design)
		var slider_runtime:=prepare(slider_design,reference)
		slider_runtime._environment.capture_before_advance()
		slider_runtime.mechanical._states[actuator.id].displacement=.012
		slider_runtime.mechanical._states[actuator.id].velocity=5.0
		slider_runtime._environment.advance(.008)
		var state: Dictionary=slider_runtime.snapshot()
		var extension:=float(state.measurements[actuator.id].displacement)
		check(extension>.0049 and extension<.0051,"Fast solenoid plunger stops at first thin obstacle: "+str(extension))
		check(absf(float(state.measurements[actuator.id].velocity))<1e-8,"Stalled actuator loses penetrating velocity")
		slider_runtime._last_snapshot.clear()
		slider_runtime._environment.capture_before_advance()
		slider_runtime.mechanical._states[actuator.id].displacement=0.0
		slider_runtime._environment.advance(.008)
		check(absf(slider_runtime.mechanical.linear_position(actuator.id))<1e-8,"Retraction releases a linear contact")
		slider_runtime.close()
	print("PRECISION_ENVIRONMENT_CCD_WALL_MS ",Time.get_ticks_msec()-start)
	if errors.is_empty():print("PRECISION_ENVIRONMENT_CCD_PASS ",checks)
	else:print("PRECISION_ENVIRONMENT_CCD_FAIL ",checks," ",errors)
	quit(0 if errors.is_empty() else 1)
