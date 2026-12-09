extends SceneTree
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const R=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Contact=preload("res://scripts/campus/facilities/circuit_studio/precision_environment.gd")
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
	var runtime:=R.new()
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
	runtime.close()
	if errors.is_empty():print("PRECISION_ENVIRONMENT_PASS ",checks)
	else:print("PRECISION_ENVIRONMENT_FAIL ",checks," ",errors)
	quit(0 if errors.is_empty() else 1)
