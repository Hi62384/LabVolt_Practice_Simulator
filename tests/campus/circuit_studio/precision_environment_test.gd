extends SceneTree
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const R=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Contact=preload("res://scripts/campus/facilities/circuit_studio/precision_environment.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
var checks:=0
var errors: Array=[]

func check(value: bool,label: String) -> void:
	checks+=1
	if not value:errors.append(label);push_error(label)

static func vehicle() -> Dictionary:
	var design:=P.empty("Wired rolling chassis")
	design.parts=[P.block("abs",Vector3(0,.08,0),Vector3(.12,.02,.12))]
	design.parts[0].name="Connected chassis"
	design.wires=[];design.joints=[];design.simulation={"fixed":false,"gravity":9.81}
	var motor:=M.component("dc_motor",Vector3(0,.054,-.035))
	motor.parameters.radius=.016;motor=M.normalize(motor);motor.rotation=[0,0,-90]
	var drive_shaft:=M.component("shaft",Vector3(.06,.054,-.035))
	drive_shaft.parameters.radius=.004;drive_shaft.parameters.length=.06;drive_shaft=M.normalize(drive_shaft);drive_shaft.rotation=[0,0,-90]
	var drive_wheel:=M.component("rotor",Vector3(.08,.054,-.035))
	drive_wheel.parameters.radius=.054;drive_wheel=M.normalize(drive_wheel);drive_wheel.rotation=[0,0,-90];drive_wheel.material="rubber";drive_wheel.name="Driven rubber rotor"
	var bearing:=M.component("bearing",Vector3(-.04,.054,.035));bearing.rotation=[0,0,-90]
	var idle_shaft:=M.component("shaft",Vector3(-.065,.054,.035))
	idle_shaft.parameters.radius=.004;idle_shaft.parameters.length=.05;idle_shaft=M.normalize(idle_shaft);idle_shaft.rotation=[0,0,-90]
	var idle_wheel:=M.component("rotor",Vector3(-.08,.054,.035))
	idle_wheel.parameters.radius=.054;idle_wheel=M.normalize(idle_wheel);idle_wheel.rotation=[0,0,-90];idle_wheel.material="rubber";idle_wheel.name="Passive rubber rotor"
	var battery:=E.make_part("battery",Vector3(0,.1125,.03))
	var control:=E.make_part("toggle",Vector3(0,.10,-.035))
	design.parts.append_array([motor,drive_shaft,drive_wheel,bearing,idle_shaft,idle_wheel,battery,control])
	for connection in [[battery,0,control,0],[control,1,motor,0],[motor,1,battery,1]]:
		design.wires.append(E.new_wire({"part":connection[0].id,"pin":"p"+str(connection[1])},{"part":connection[2].id,"pin":"p"+str(connection[3])},[[0,.15,0]],"49cdb8",.001))
	return P.with_contacts(design)

func _init() -> void:call_deferred("run")

func run() -> void:
	_spatial_body_fixture()
	_spatial_ccd_fixture()
	_impact_fracture_fixture()
	_cable_fixture()
	_grabbed_cantilever_fixture()
	_static_grip_fixture()
	var runtime:=R.new()
	var pendulum:=P.empty("Gravity hinge regression")
	var gravity_hinge:=M.component("hinge",Vector3(0,.3,0));gravity_hinge.rotation=[0,0,-90]
	var gravity_arm:=P.block("softwood",Vector3(.05,.3,.08),Vector3(.02,.02,.2))
	pendulum.parts=[gravity_hinge,gravity_arm];pendulum.joints=[{"a":gravity_hinge.id,"b":gravity_arm.id,"kind":"hinge"}]
	pendulum.simulation={"fixed":true,"gravity":9.81};pendulum=P.with_contacts(pendulum)
	var pendulum_error:=runtime.configure(pendulum)
	check(pendulum_error.is_empty(),"Configure horizontal pendulum: "+pendulum_error)
	if pendulum_error.is_empty():
		for i in 10:runtime.advance(.01)
		check(P.center(runtime.snapshot().parts[1]).y<P.center(gravity_arm).y-.0001,"Off-centre hinge payload swings down under gravity")
		runtime.close()
	pendulum.simulation.gravity=0.0
	var zero_gravity_error:=runtime.configure(pendulum)
	check(zero_gravity_error.is_empty(),"Configure same pendulum with gravity disabled: "+zero_gravity_error)
	if zero_gravity_error.is_empty():
		for i in 10:runtime.advance(.01)
		check(absf(runtime.mechanical.angular_velocity(gravity_hinge.id))<.000001,"Zero gravity leaves unpowered hinge stationary")
		runtime.close()
	var manual:=P.empty("Manual force")
	var block:=P.block("softwood",Vector3(0,.1,0),Vector3(.1,.1,.1))
	var input:=M.component("physical_input",Vector3(0,.17,0))
	manual.parts=[block,input];manual.joints=[{"a":block.id,"b":input.id,"kind":"fixed"}];manual.simulation={"fixed":false,"gravity":0.0};manual=P.with_contacts(manual)
	var manual_error:=runtime.configure(manual)
	check(manual_error.is_empty(),"Configure invisible physical input: "+manual_error)
	if manual_error.is_empty():
		check(not runtime.set_input(input.id,{"grab_target":[NAN,0,0]}),"Reject nonfinite grab target")
		check(runtime.set_input(input.id,{"grab_target":[.2,.17,0.0]}),"Accept a bounded manual grab")
		for step in 25:runtime.advance(.01)
		check(P.center(runtime.snapshot().parts[0]).x>.005,"Grab applies force to attached free body")
		check(runtime.set_input(input.id,{"grab_release":true}),"Release physical grab")
	# Actual external forces, not just the magnetism label.
	var magnetic_fixture:=P.empty("Bulk magnet attraction")
	var permanent:=P.block("permanent_magnet",Vector3(0,.2,0),Vector3(.02,.02,.02))
	var attracted:=P.block("iron",Vector3(0,.25,0),Vector3(.02,.02,.02))
	magnetic_fixture.parts=[permanent,attracted];magnetic_fixture.simulation={"fixed":true,"gravity":0.0};magnetic_fixture=P.with_contacts(magnetic_fixture)
	check(runtime.configure(magnetic_fixture).is_empty(),"Configure general magnetic material fixture")
	runtime.advance(.008)
	check(float(runtime._bodies[1].velocity.y)<0.0 and float(runtime.snapshot().measurements[attracted.id].magnetic_force)>0.0,"Permanent magnet attracts iron through the body solver")
	magnetic_fixture.parts[1].material="hardwood"
	check(runtime.configure(magnetic_fixture).is_empty(),"Replace magnetic material with wood")
	runtime.advance(.008)
	check(runtime._bodies[1].velocity==Vector3.ZERO,"Nonmagnetic wood is not pulled by a permanent magnet")
	magnetic_fixture.parts[1].material="permanent_magnet"
	check(runtime.configure(magnetic_fixture).is_empty(),"Configure two aligned permanent magnets")
	runtime.advance(.008)
	check(float(runtime._bodies[1].velocity.y)<0.0,"Opposite facing poles attract")
	magnetic_fixture.parts[1].rotation=[180,0,0]
	check(runtime.configure(magnetic_fixture).is_empty(),"Reverse one permanent magnet")
	runtime.advance(.008)
	check(float(runtime._bodies[1].velocity.y)>0.0,"Like facing poles repel")
	magnetic_fixture.parts[1].rotation=[0,0,0]
	magnetic_fixture.simulation.fixed=false
	check(runtime.configure(magnetic_fixture).is_empty(),"Both magnets free")
	runtime.advance(.008)
	var total_velocity: Vector3=runtime._bodies[0].velocity+runtime._bodies[1].velocity
	check(total_velocity.length()<.000001,"Magnetic pair conserves linear momentum")
	# A true loaded cantilever: the mounted beam bends and its attached
	# payload follows the deformed end. Strength changes actual outcomes.
	var bend_fixture:=P.empty("Cantilever material comparison")
	var anchor:=P.block("steel",Vector3(0,.1,0),Vector3(.1,.2,.2))
	var beam:=P.block("nylon",Vector3(.15,.1,0),Vector3(.2,.01,.02))
	var payload:=P.block("steel",Vector3(.26,.1,0),Vector3(.02,.05,.05))
	bend_fixture.parts=[anchor,beam,payload];bend_fixture.simulation={"fixed":true,"gravity":9.81};bend_fixture=P.with_contacts(bend_fixture)
	check(runtime.configure(bend_fixture).is_empty(),"Configure loaded cantilever")
	runtime.advance(.008)
	var bent:=runtime.snapshot()
	check(float(bent.measurements.get(beam.id,{}).get("stress_pa",0.0))>100000.0,"Real payload weight produces bending stress")
	check(float(bent.measurements.get(beam.id,{}).get("deflection",0.0))>.0001 and bent.parts[1].has("deformation"),"Nylon beam has actual deformed geometry")
	check(P.center(bent.parts[2]).y<P.center(payload).y-.0001,"Connected payload moves with the beam tip")
	var nylon_deflection:=float(bent.measurements[beam.id].deflection)
	bend_fixture.parts[1].material="steel"
	check(runtime.configure(bend_fixture).is_empty(),"Configure the same steel beam")
	runtime.advance(.008)
	check(float(runtime.snapshot().measurements[beam.id].deflection)<nylon_deflection*.1,"Stiff steel deflects less than nylon")
	bend_fixture.parts[1].material="foam"
	check(runtime.configure(bend_fixture).is_empty(),"Configure weak foam beam under same load")
	runtime.advance(.008)
	check(bool(runtime.snapshot().measurements[beam.id].get("structural_failed",false)) and runtime._bodies.size()==2,"Exceeding material strength physically separates the unsupported branch")
	for step in 10:runtime.advance(.01)
	check(P.center(runtime.snapshot().parts[2]).y<P.center(payload).y-.005,"Broken beam and payload fall as a separate body")
	check(not bend_fixture.parts[1].has("deformation"),"Material simulation never mutates the saved design")
	runtime.reset()
	check(runtime._bodies.size()==1,"Reset restores the fractured attachment")
	var pinion:=M.component("spur_gear",Vector3(0,.2,0));pinion.parameters.teeth=12;pinion=M.normalize(pinion)
	var gear:=M.component("spur_gear",Vector3(.036,.2,0))
	var draft:=P.empty("Loose gear")
	draft.parts=[pinion,gear];draft=P.with_contacts(draft)
	check(runtime.configure(draft).is_empty(),"A disconnected draft can enter simulation")
	runtime.set_input(pinion.id,{"torque":.001})
	for i in 30:runtime.advance(.01)
	var snapshot:=runtime.snapshot()
	check(M.engagement(snapshot.parts[0],snapshot.parts[1]).is_empty(),"Falling gear really leaves the original engagement geometry")
	check(absf(float(snapshot.measurements[gear.id].omega)+.5*float(snapshot.measurements[pinion.id].omega))>1.0,"Disconnected gear no longer receives drive torque")
	check(float(snapshot.measurements[gear.id].omega)<0.0,"Disengagement preserves the free gear's angular momentum")
	check(absf(float(snapshot.parts[1].position[1])-.006)<.0001,"Loose gear rests on its actual cylindrical floor support")
	check(draft.parts[1].position==gear.position,"Falling never mutates saved construction positions")
	var core:=M.component("magnetic_core",Vector3(0,.235,0))
	var winding:=M.component("coil",Vector3(0,.2,0))
	var magnetic:=P.empty("Guided core")
	magnetic.parts=[winding,core];magnetic.joints=[{"a":winding.id,"b":core.id,"kind":"magnetic"}];magnetic=P.with_contacts(magnetic)
	check(P.validate(magnetic).is_empty() and P.unanchored(magnetic).is_empty(),"Explicit magnetic core guide is a physical attachment")
	check(runtime.configure(magnetic).is_empty() and runtime._bodies.size()==1,"Guided magnetic core shares its winding's gravity body")
	var rolling:=vehicle()
	var validation:=P.validate(rolling)
	check(validation.is_empty(),"Wired rolling chassis validates: "+validation)
	check(P.unanchored(rolling).is_empty(),"Chassis, motor, shafts, bearings, wheels and electrical supply form one connected assembly")
	if not validation.is_empty():quit(1);return
	check(runtime.configure(rolling).is_empty(),"Configure an actual wired free-moving vehicle")
	check(runtime._bodies.size()==1 and not runtime._bodies[0].fixed,"Free movement is one connected body, not loose component animation")
	var switch_id:=str(rolling.parts[8].id)
	var motor_id:=str(rolling.parts[1].id)
	check(runtime.set_input(switch_id,{"toggle":true}),"Close physical motor supply switch")
	for i in 100:runtime.advance(.01)
	snapshot=runtime.snapshot()
	var chassis_pose:=P.center(snapshot.parts[0])
	var displacement:=chassis_pose-P.center(rolling.parts[0])
	print("ROLLING_RESULT displacement=",displacement," velocity=",runtime._bodies[0].velocity," rpm=",snapshot.measurements[motor_id].rpm)
	check(Vector2(displacement.x,displacement.z).length()>.003,"Electrical motor torque and ground friction translate the connected chassis")
	check(runtime._bodies[0].velocity.length()>.005,"Vehicle carries actual inertial body velocity")
	check(float(snapshot.measurements[motor_id].current)>0.0,"Vehicle is powered by measured circuit current")
	check(absf(P.center(snapshot.parts[3]).distance_to(chassis_pose)-P.center(rolling.parts[3]).distance_to(P.center(rolling.parts[0])))<.0001,"Wheel and chassis retain their physical mounting distance")
	var wire: Dictionary=rolling.wires[0]
	var body_pose: Transform3D=runtime._environment.body_transform(runtime._bodies[0])
	check(P.vector(snapshot.wire_points[wire.id][0]).distance_to(body_pose*P.vector(wire.points[0]))<.000001,"Internal cable bend points follow whole-body translation and yaw")
	check(rolling.wires[0].points==[[0,.15,0]],"Simulation cable routes leave saved wiring unchanged")
	var initial:=rolling.duplicate(true)
	runtime.reset()
	check(runtime.snapshot().parts[0].position==initial.parts[0].position and runtime._bodies[0].velocity==Vector3.ZERO,"Reset restores body position, velocity and wiring")
	var reversed:=rolling.duplicate(true)
	for connection in reversed.wires:
		for end in ["a","b"]:
			if connection[end].part==motor_id:connection[end].pin="p1" if connection[end].pin=="p0" else "p0"
	check(runtime.configure(reversed).is_empty(),"Reversing the actual motor wire endpoints remains valid")
	runtime.set_input(switch_id,{"toggle":true})
	for i in 60:runtime.advance(.01)
	var reverse_snapshot: Dictionary=runtime.snapshot()
	var reversed_motion:=P.center(reverse_snapshot.parts[0])-P.center(rolling.parts[0])
	check(reversed_motion.dot(displacement)<-.00001,"Reversing supply polarity reverses connected vehicle motion")
	check(float(reverse_snapshot.measurements[motor_id].omega)<0.0,"Reversed vehicle motion follows the solver's actual shaft velocity")
	var anchored:=rolling.duplicate(true);anchored.simulation.fixed=true
	runtime.configure(anchored);runtime.set_input(switch_id,{"toggle":true})
	for i in 30:runtime.advance(.01)
	check(runtime.snapshot().parts[0].position==anchored.parts[0].position,"World-fixed chassis remains mounted under motor torque")
	var blocked:=rolling.duplicate(true)
	runtime.configure(blocked)
	var bound: AABB=runtime._environment._bounds(runtime._bodies[0],runtime.mechanical.poses())
	var start_center:=bound.get_center()
	runtime.configure_environment(0.0,func(candidate: AABB):return Vector2(candidate.get_center().x-start_center.x,candidate.get_center().z-start_center.z).length()<.008)
	runtime.set_input(switch_id,{"toggle":true})
	for i in 100:runtime.advance(.01)
	check(Vector2(runtime._bodies[0].offset.x,runtime._bodies[0].offset.z).length()<.02,"Campus obstacle callback prevents the body from passing through a wall")
	check(runtime._bodies[0].velocity.length()<.1,"Obstacle contact removes penetrating body momentum")
	var hinge:=M.component("hinge",Vector3(0,.08,0));hinge.rotation=[90,0,0]
	var arm:=P.block("nylon",Vector3(.06,.08,0),Vector3(.104,.01,.01))
	var mechanism:=P.empty("Floor stop")
	mechanism.parts=[hinge,arm];mechanism.joints=[{"a":hinge.id,"b":arm.id,"kind":"rotor"}];mechanism=P.with_contacts(mechanism)
	check(runtime.configure(mechanism).is_empty(),"Configure a floor-contact hinge fixture")
	runtime.configure_environment(0.0)
	runtime.set_input(hinge.id,{"torque":-.1})
	for i in 30:runtime.advance(.01)
	snapshot=runtime.snapshot()
	check(Contact.support_point(snapshot.parts[1],P.pose(snapshot.parts[1]),Vector3.DOWN).y>=-Contact.CONTACT_EPS*1.2,"A fixed arm cannot rotate through the floor")
	check(absf(float(snapshot.measurements[hinge.id].omega))<.00001,"Floor contact stalls its entire rotational transmission")
	check(not snapshot.warnings.is_empty(),"Mechanical floor contact is reported")
	var falling:=P.empty("Raised floor")
	falling.parts=[P.block("softwood",Vector3(0,.3,0),Vector3(.1,.1,.1))];falling.simulation={"fixed":false};falling=P.with_contacts(falling)
	runtime.configure(falling);runtime.configure_environment(.1)
	for i in 50:runtime.advance(.01)
	check(absf(float(runtime.snapshot().parts[0].position[1])-.15)<.0001,"Deployed simulation honors the actual workshop floor height")
	check(not runtime.configure_environment(NAN),"Reject nonfinite environment floor")
	# Merely adding a passive shaft selects the articulated contact path; it
	# must not multiply the friction force by the number/order of support feet.
	for with_shaft in [false,true]:
		for reversed_order in [false,true]:
			var feet:=P.empty("Two-foot friction budget")
			feet.parts=[P.block("ptfe",Vector3(0,.055,0),Vector3(.2,.01,.05)),P.block("ptfe",Vector3(-.075,.025,0),Vector3(.05,.05,.05)),P.block("ptfe",Vector3(.075,.025,0),Vector3(.05,.05,.05))]
			if with_shaft:feet.parts.append(M.component("shaft",Vector3(0,.11,0)))
			if reversed_order:feet.parts.reverse()
			feet.simulation={"fixed":false,"gravity":9.81};feet=P.with_contacts(feet)
			# Restore the test floor before compiling each independent fixture.
			# The previous fixture deliberately raised its floor.
			runtime.configure_environment(0.0)
			check(runtime.configure(feet).is_empty() and runtime._bodies.size()==1,"Connected two-foot fixture validates with shaft="+str(with_shaft)+" reversed="+str(reversed_order))
			runtime._bodies[0].velocity=Vector3(1,0,0)
			runtime._environment._sync_simple_body(runtime._bodies[0])
			runtime.advance(.008)
			var actual_deceleration:=1.0-float(runtime._bodies[0].velocity.x)
			check(absf(actual_deceleration-.08*.8*9.81*.008)<.000002,"Total dry friction is mu*M*g, independent of contact order and passive shaft: "+str(actual_deceleration))
			runtime._bodies[0].velocity=Vector3(1,-1,0)
			runtime._environment._sync_simple_body(runtime._bodies[0])
			runtime.advance(.008)
			var impact_deceleration:=1.0-float(runtime._bodies[0].velocity.x)
			var incoming:=1.0+9.81*.008
			var restitution:=Materials.restitution("ptfe")
			var expected_rebound:=incoming*restitution
			var expected_friction:=.08*.8*(incoming+expected_rebound)
			check(absf(impact_deceleration-expected_friction)<.000002,"Impact friction includes the complete normal impulse, with or without a passive shaft: "+str(impact_deceleration))
			check(absf(float(runtime._bodies[0].velocity.y)-expected_rebound)<.000002,"Foot material sets rebound independently of contact order and passive shafts")
			# Floor reconfiguration is not an impact, even at a speed that
			# would otherwise cause restitution.
			runtime._bodies[0].velocity=Vector3(0,-1,0)
			runtime._environment._sync_simple_body(runtime._bodies[0])
			runtime.configure_environment(.02)
			check(absf(runtime._environment._bounds(runtime._bodies[0],runtime.mechanical.poses()).position.y-.02)<.000001 and absf(float(runtime._bodies[0].velocity.y))<.000001,"Raised floor projects rigid/articulated bodies without an artificial bounce")
			runtime.advance(.008)
			check(absf(float(runtime._bodies[0].velocity.y))<.000001,"Corrected floor support remains stable on the next physics step")
	runtime.close()
	if errors.is_empty():print("PRECISION_ENVIRONMENT_PASS ",checks)
	else:print("PRECISION_ENVIRONMENT_FAIL ",checks," ",errors)
	quit(0 if errors.is_empty() else 1)

func _spatial_body_fixture() -> void:
	var runtime:=R.new()
	var part:=P.block("steel",Vector3(0,.5,0),Vector3(.08,.16,.12))
	var design:=P.empty("Spatial inertia")
	design.parts=[part]
	design.simulation={"fixed":false,"gravity":0.0,"spatial":true}
	design=P.with_contacts(design)
	check(runtime.configure(design).is_empty(),"Spatial setting and free body configure")
	if runtime._bodies.is_empty():return
	var body: Dictionary=runtime._bodies[0]
	check(body.get("spatial",false) and not body.simple,"Spatial bodies do not enter the upright kernel")
	var rigid=preload("res://scripts/campus/facilities/circuit_studio/precision_rigid_body.gd")
	var mass: float=body.mass
	var point:=P.center(part)+Vector3(0,.06,0)
	rigid.impulse(body,point,Vector3(0,0,mass*.1))
	check(absf(Vector3(body.omega3d).x)>.01,"Off-center impulse induces pitch about X")
	check(absf(Vector3(body.velocity).z-.1)<1e-6,"Impulse preserves linear momentum")
	for i in 30:runtime.advance(.01)
	var pose: Transform3D=runtime._environment.body_transform(body)
	check(absf(pose.basis.y.z)>.01,"Body actually rotates outside the yaw plane")
	check(absf(pose.basis.determinant()-1.0)<1e-5,"Rotation stays orthonormal")
	check(design.parts[0].rotation==part.rotation,"Spatial simulation leaves blueprint immutable")
	runtime.reset()
	check(Vector3(runtime._bodies[0].omega3d).is_zero_approx(),"Reset restores spatial angular velocity")
	runtime.close()
	design.simulation.gravity=9.81
	design.parts[0].rotation=[22,0,16]
	check(runtime.configure(design).is_empty(),"Tilted spatial body configures for floor collision")
	if runtime._bodies.is_empty():return
	for i in 150:runtime.advance(.01)
	var state: Dictionary=runtime.snapshot()
	check(state.ok and Contact.support_point(state.parts[0],P.pose(state.parts[0]),Vector3.DOWN).y>=-Contact.CONTACT_EPS*2.0,"Spatial floor contact remains above support")
	check(Vector3(runtime._bodies[0].omega3d).is_finite(),"Spatial angular state remains finite")
	runtime.close()

func _cable_fixture() -> void:
	var runtime:=R.new()
	var source:=E.make_part("battery",Vector3(0,.4,0))
	var load:=E.make_part("r1000",Vector3(.25,.4,0))
	var design:=P.empty("Physical cable")
	design.parts=[source,load]
	var wire:=E.new_wire({"part":source.id,"pin":"p0"},{"part":load.id,"pin":"p0"},[],"49cdb8",.001)
	design.wires=[wire]
	design.simulation={"fixed":true,"gravity":0.0,"physical_cables":true}
	design=P.with_contacts(design)
	var issue:=runtime.configure(design)
	check(issue.is_empty(),"Physical cable configures: "+issue)
	if not issue.is_empty():return
	runtime.advance(.008)
	check(float(runtime.snapshot().wire_measurements[wire.id].tension)==0.0,"Cable slack does not push endpoints")
	var body: Dictionary=runtime._bodies[runtime._body_for[load.id]]
	body.offset.x+=.015
	runtime._environment._sync_simple_body(body)
	runtime.advance(.008)
	check(float(runtime.snapshot().wire_measurements[wire.id].tension)>0.0 or body.velocity.x<0.0,"Stretched cable applies a restoring pull")
	body.offset.x+=.5
	runtime._environment._sync_simple_body(body)
	runtime.advance(.008)
	runtime.advance(.008)
	check(bool(runtime.snapshot().wire_measurements[wire.id].failed),"Overstretched cable becomes an electrical open circuit")
	runtime.reset()
	check(not bool(runtime.snapshot().wire_measurements[wire.id].failed),"Reset restores an intact cable")
	runtime.close()

func _spatial_ccd_fixture() -> void:
	var runtime:=R.new()
	var wall:=P.block("steel",Vector3(0,.5,0),Vector3(.006,.4,.4))
	var projectile:=P.block("steel",Vector3(-.12,.5,0),Vector3.ONE*.02)
	var design:=P.empty("Spatial thin wall")
	design.parts=[wall,projectile];design.simulation={"fixed":true,"gravity":0.0,"spatial":true}
	design=P.with_contacts(design)
	var issue:=runtime.configure(design)
	check(issue.is_empty(),"Configure fast spatial projectile: "+issue)
	if issue.is_empty():
		runtime._bodies[1].velocity=Vector3(30,0,0)
		runtime.advance(.008)
		check(P.center(runtime.snapshot().parts[1]).x<-.012,"Continuous spatial contact catches a thin component between endpoints")
		check(float(runtime._bodies[1].velocity.x)<=.0001,"Continuous impact applies actual opposing momentum")
		runtime.close()
	var C=preload("res://scripts/campus/facilities/circuit_studio/precision_spatial_ccd.gd")
	var bar: Dictionary={"center":Vector3.ZERO,"basis":Basis.IDENTITY,"half":Vector3(.1,.005,.005),"round":false}
	var obstruction: Dictionary={"center":Vector3.ZERO,"basis":Basis.IDENTITY,"half":Vector3.ONE*.012,"round":false}
	var aa:=Transform3D(Basis.IDENTITY,Vector3.ZERO)
	var ab:=Transform3D(Basis(Vector3.UP,PI*.5),Vector3.ZERO)
	var bb:=Transform3D(Basis.IDENTITY,Vector3(.06,0,-.06))
	var hit:=C.sweep(bar,obstruction,aa,ab,bb,bb)
	check(not hit.is_empty() and float(hit.fraction)>0.0 and float(hit.fraction)<1.0,"Rotating bar catches intermediate obstacle despite clear endpoints")
	var floor_shape: Dictionary={"center":Vector3(0,.1,0),"basis":Basis.IDENTITY,"half":Vector3(.1,.1,.1),"round":false}
	var manifold=preload("res://scripts/campus/facilities/circuit_studio/precision_rigid_body.gd").floor_points(floor_shape)
	check(manifold.size()==4,"Flat spatial support uses all four face corners")

func _impact_fracture_fixture() -> void:
	var runtime:=R.new()
	var glass:=P.block("glass",Vector3(0,.2,0),Vector3.ONE*.04)
	var design:=P.empty("Brittle impact")
	design.parts=[glass];design.simulation={"fixed":false,"gravity":0.0,"fracture_physics":true}
	design=P.with_contacts(design)
	var issue:=runtime.configure(design)
	check(issue.is_empty(),"Brittle fracture fixture configures: "+issue)
	if not issue.is_empty():return
	var mass: float=runtime._bodies[0].mass
	runtime._bodies[0].velocity=Vector3(0,-30,0)
	runtime.advance(.008)
	var snapshot:=runtime.snapshot()
	check(snapshot.parts.size()==2 and runtime._bodies.size()==2,"Brittle impact creates two independently simulated fragments")
	if runtime._bodies.size()==2:
		check(absf(float(runtime._bodies[0].mass)+float(runtime._bodies[1].mass)-mass)<1e-6,"Fracture conserves material mass")
		check(snapshot.fracture_geometry.size()==2,"Both fragment geometries are published")
	check(design.parts.size()==1 and design.parts[0].dimensions==glass.dimensions,"Fracture never mutates saved construction")
	runtime.reset()
	check(runtime.snapshot().parts.size()==1 and runtime.snapshot().fracture_geometry.is_empty(),"Reset restores intact material")
	runtime.close()

func _grabbed_cantilever_fixture() -> void:
	var runtime:=R.new()
	var base:=P.block("softwood",Vector3(0,.025,0),Vector3(.15,.05,.15))
	var beam:=P.block("softwood",Vector3(0,.15,0),Vector3(.02,.2,.002))
	var marker:=M.component("physical_input",Vector3(0,.27,0))
	var fixture:=P.empty("One newton mounted cantilever")
	fixture.parts=[base,beam,marker]
	fixture.joints=[{"a":beam.id,"b":marker.id,"kind":"fixed"}]
	fixture.simulation={"fixed":true,"gravity":0.0}
	fixture=P.with_contacts(fixture)
	var issue:=runtime.configure(fixture)
	check(issue.is_empty(),"Mounted wood cantilever with physical input configures: "+issue)
	if not issue.is_empty():
		runtime.close();return
	check(runtime.set_input(marker.id,{"max_force":1.0}),"One-newton input limit is accepted")
	check(runtime.set_input(marker.id,{"grab_target":[0,.27,.08]}),"Grab the tip transversely")
	for step in 20:runtime.advance(.008)
	var loaded:=runtime.snapshot()
	var reading: Dictionary=loaded.measurements.get(beam.id,{})
	check(runtime._bodies.size()==1 and not bool(reading.get("structural_failed",false)),"Subcritical pull must not tear the beam from its support")
	check(float(reading.get("deflection",0.0))>.0001 and float(reading.get("stress_pa",0.0))>0.0,"Small transverse grab produces physical bending")
	check(P.center(loaded.parts[0]).is_equal_approx(P.center(base)),"Fixed base remains stationary")
	check(absf(float(loaded.measurements.get(marker.id,{}).get("applied_force",0.0)))<=1.00001,"Actual grab respects the force limit")
	check(runtime.set_input(marker.id,{"grab_release":true}),"Release loaded beam")
	for step in 10:runtime.advance(.008)
	check(float(runtime.snapshot().measurements.get(beam.id,{}).get("deflection",1.0))<.00001,"Elastic wood returns after release")
	runtime.close()

func _static_grip_fixture() -> void:
	# Equal geometries with the same applied force relative to weight.
	# A force of 0.3 Mg must move PTFE but must not move rubber.
	var travelled: Dictionary={}
	var rotations: Dictionary={}
	for material in ["rubber","ptfe"]:
		var runtime:=R.new()
		var block:=P.block(material,Vector3(0,.05,0),Vector3(.1,.1,.1))
		var marker:=M.component("physical_input",Vector3(0,.12,0))
		var design:=P.empty("Static grip "+material)
		design.parts=[block,marker]
		design.joints=[{"a":block.id,"b":marker.id,"kind":"fixed"}]
		design.simulation={"fixed":false,"gravity":9.81}
		design=P.with_contacts(design)
		var issue:=runtime.configure(design)
		check(issue.is_empty(),"Configure manual friction fixture: "+issue)
		if not issue.is_empty():runtime.close();return
		var body: Dictionary=runtime._bodies[0]
		var limit:=.3*float(body.mass)*9.81
		check(runtime.set_input(marker.id,{"max_force":limit}),"Set the same force/weight ratio for "+material)
		check(runtime.set_input(marker.id,{"grab_target":[1,.12,0]}),"Apply horizontal physical input")
		for step in 50:runtime.advance(.01)
		var state:=runtime.snapshot()
		travelled[material]=absf(float(state.parts[0].position[0]))
		var reading: Dictionary=state.measurements.get(block.id,{})
		check(float(reading.get("friction_normal",0.0))>0.0,"Ground reaction remains measurable for "+material)
		check(float(reading.get("friction_static",0.0))>0.0,"Material-specific coefficient is visible")
		if material=="rubber":
			check(travelled[material]<.00005,"Static rubber grip prevents subcritical creep")
			check(float(reading.get("friction_force",0.0))>0.0,"Static contact reports resisting force")
		check(runtime.set_input(marker.id,{"grab_release":true}),"Release grip fixture")
		runtime.reset()
		body=runtime._bodies[0]
		body.yaw_velocity=5.0
		runtime._environment._sync_simple_body(body)
		for step in 5:runtime.advance(.01)
		rotations[material]=absf(float(body.yaw_velocity))
		runtime.close()
	check(float(travelled.get("ptfe",0.0))>.02,"Low friction material moves under the same normalized force")
	check(float(rotations.get("rubber",10.0))<float(rotations.get("ptfe",0.0))*.25,"Rubber resists spinning substantially more than PTFE")
