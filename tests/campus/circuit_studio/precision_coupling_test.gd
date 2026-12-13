extends SceneTree
## End-to-end examples through the same electrical/mechanical clock used by the
## editor and fabricated world. No motor velocity or voltage is injected.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Examples=preload("res://scripts/campus/facilities/circuit_studio/precision_examples.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Assembly=preload("res://scripts/campus/facilities/circuit_studio/assembly_model.gd")
var checks:=0
var failures: Array=[]

func _init() -> void:call_deferred("run")
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error(message)
func find_part(design: Dictionary,type: String,catalog_id: String="") -> Dictionary:
	for part in design.parts:
		if part.type==type and (catalog_id.is_empty() or part.get("parameters",{}).get("catalog_id","")==catalog_id):return part
	return {}
func open_runtime(design: Dictionary,title: String) -> RefCounted:
	var runtime:=Runtime.new()
	var issue:=runtime.configure(design)
	check(issue.is_empty(),title+" configures: "+issue)
	if not issue.is_empty():runtime.close();return null
	return runtime
func advance(runtime: RefCounted,seconds: float) -> void:
	var remaining:=seconds
	while remaining>1e-9:
		var dt:=minf(.01,remaining)
		runtime.advance(dt)
		remaining-=dt
	check(runtime.error.is_empty(),"Coupled solver advances without errors: "+runtime.error)
func powered(design: Dictionary) -> Dictionary:
	var copy:=design.duplicate(true)
	var toggle:=find_part(copy,"electrical","toggle")
	if not toggle.is_empty():toggle.parameters.pressed=true
	return copy

func run() -> void:
	var started:=Time.get_ticks_msec()
	for item in Examples.entries():
		var design:=Examples.make(item.id)
		var issue:=P.validate(design)
		check(issue.is_empty(),"Example validates "+str(item.id)+": "+issue)
		issue=Assembly.structure_error("asm:example",{"asm:example":design},design.get("definitions",{}))
		check(issue.is_empty(),"Example can be fabricated "+str(item.id)+": "+issue)
		var json_copy: Variant=JSON.parse_string(JSON.stringify(design))
		check(json_copy is Dictionary and P.validate(json_copy).is_empty(),"Example JSON round trip "+str(item.id))
	_motor()
	_generator()
	_gears()
	_servo()
	_pcb()
	_solenoid()
	_custom_motor()
	_copies()
	await _native_clock()
	print("PRECISION_COUPLING_WALL_MS ",Time.get_ticks_msec()-started)
	if failures.is_empty():print("PRECISION_COUPLING_PASS ",checks);quit(0)
	else:print("PRECISION_COUPLING_FAIL ",checks," failures=",failures);quit(1)

func _motor() -> void:
	var design:=Examples.make("wired_motor")
	var unchanged:=JSON.stringify(design)
	var motor:=find_part(design,"dc_motor")
	var toggle:=find_part(design,"electrical","toggle")
	var runtime:=open_runtime(design,"Wired motor")
	if runtime==null:return
	advance(runtime,.02)
	var off: Dictionary=runtime.snapshot().measurements[motor.id]
	check(absf(float(off.current))<1e-5 and absf(float(off.omega))<.001,"Open physical switch leaves motor stopped")
	check(runtime.set_input(toggle.id,{"toggle":true}),"Closing actual switch is accepted")
	advance(runtime,.004)
	var starting: Dictionary=runtime.snapshot().measurements[motor.id]
	advance(runtime,.196)
	var running: Dictionary=runtime.snapshot().measurements[motor.id]
	check(float(running.omega)>20 and float(running.current)>0,"Solved winding current accelerates motor")
	check(float(running.emf)>0 and float(running.current)<float(starting.current)*.75,"Back EMF lowers current as motor speeds up")
	check(absf(float(running.emf)-float(running.omega)*float(motor.parameters.ke))<.02,"Mechanical speed returns reciprocal electrical EMF")
	var paused_time: float=runtime.time
	runtime.paused=true;runtime.advance(.04)
	check(runtime.time==paused_time,"Pause freezes shared electrical and mechanical time")
	runtime.paused=false
	check(runtime.set_input(toggle.id,{"toggle":true}),"Opening a running motor switch is accepted")
	advance(runtime,.04)
	var released: Dictionary=runtime.snapshot().measurements[motor.id]
	check(absf(float(released.current))<.001 and float(released.omega)<float(running.omega),"Open switch removes drive while rotor coasts under friction")
	check(JSON.stringify(design)==unchanged,"Live controls and poses never mutate saved blueprint")
	var detached: Dictionary=runtime.snapshot();detached.parts[0].position[0]=999.0
	check(float(runtime.snapshot().parts[0].position[0])!=999.0,"Published snapshots cannot mutate runtime state")
	runtime.reset()
	check(runtime.time==0.0 and absf(float(runtime.snapshot().measurements[motor.id].omega))<1e-8,"Reset restores initial mechanical and electrical state")
	runtime.close()
	check(not runtime.snapshot().ok,"Closed instance releases both simulation systems")
	var reverse:=powered(design)
	for wire in reverse.wires:
		for key in ["a","b"]:
			if wire[key].part==motor.id:wire[key].pin="p1" if wire[key].pin=="p0" else "p0"
	runtime=open_runtime(reverse,"Reversed wiring")
	if runtime!=null:
		advance(runtime,.20)
		var reading: Dictionary=runtime.snapshot().measurements[motor.id]
		check(float(reading.omega)<-20 and float(reading.current)<0,"Reversing wires reverses current and shaft rotation")
		runtime.close()
	var loaded:=powered(design)
	find_part(loaded,"dc_motor").parameters.load_torque=.015
	runtime=open_runtime(loaded,"Loaded motor")
	if runtime!=null:
		advance(runtime,.20)
		var reading: Dictionary=runtime.snapshot().measurements[motor.id]
		check(float(reading.omega)<float(running.omega)*.6 and float(reading.current)>float(running.current),"Real mechanical load lowers speed and raises electrical current")
		runtime.close()
	var stalled:=powered(design)
	find_part(stalled,"dc_motor").parameters.load_torque=1.0
	runtime=open_runtime(stalled,"Stalled motor")
	if runtime!=null:
		advance(runtime,.06)
		var reading: Dictionary=runtime.snapshot().measurements[motor.id]
		# Five-volt source has its catalogue one-ohm internal resistance,
		# alongside the four-ohm winding and physical switch contact.
		check(absf(float(reading.omega))<.001 and float(reading.current)>.9 and float(reading.current)<1.01,"Overload stalls rotor while retaining physically bounded winding current")
		runtime.close()

func _generator() -> void:
	var design:=Examples.make("wired_motor")
	var original:=find_part(design,"dc_motor")
	var generator:=M.component("generator",P.center(original),str(original.id))
	var load:=E.make_part("r1000",Vector3(-.1,.026,-.1))
	design.parts=[design.parts[0],generator,load]
	design.groups=[];design.joints=[]
	design.wires=[E.new_wire({"part":generator.id,"pin":"p0"},{"part":load.id,"pin":"p0"}),E.new_wire({"part":generator.id,"pin":"p1"},{"part":load.id,"pin":"p1"})]
	design=P.with_contacts(design)
	var runtime:=open_runtime(design,"Mechanically driven generator")
	if runtime==null:return
	check(runtime.set_input(generator.id,{"torque":.01}),"Physical external torque can drive generator shaft")
	advance(runtime,.1)
	var light: Dictionary=runtime.snapshot().measurements
	check(float(light[generator.id].emf)>.1 and float(light[generator.id].current)<0 and float(light[generator.id].power)<0 and float(light[load.id].power)>0,"Generator converts actual shaft motion into terminal voltage and delivered load power")
	var free_speed:=float(light[generator.id].omega)
	runtime.close()
	var configured:=E.configure_property(load,"value",4.0)
	check(configured.ok,"Generator electrical load uses canonical resistor ratings")
	design.parts[2]=configured.part
	runtime=open_runtime(design,"Electrically loaded generator")
	if runtime==null:return
	runtime.set_input(generator.id,{"torque":.01})
	advance(runtime,.1)
	var heavy: Dictionary=runtime.snapshot().measurements
	check(float(heavy[generator.id].omega)<free_speed*.95 and absf(float(heavy[generator.id].current))>absf(float(light[generator.id].current))*10,"Electrical loading creates reciprocal generator braking torque")
	runtime.close()

func _gears() -> void:
	for id in ["reduction","gearbox"]:
		var design:=powered(Examples.make(id))
		var motor:=find_part(design,"dc_motor")
		var gears: Array=design.parts.filter(func(p):return p.type=="spur_gear")
		var output: Dictionary=gears[-1]
		var runtime:=open_runtime(design,id)
		if runtime==null:continue
		advance(runtime,.20)
		var readings: Dictionary=runtime.snapshot().measurements
		var input_speed:=float(readings[motor.id].omega)
		var ratio:=-.5 if id=="reduction" else .25
		check(absf(input_speed)>.01 and absf(float(readings[output.id].omega)-input_speed*ratio)<.0001,"Powered "+id+" preserves tooth ratios and direction")
		check(absf(float(readings[output.id].available_torque))>absf(float(readings[motor.id].available_torque))*1.7,"Powered "+id+" increases available output torque")
		runtime.close()

func _servo() -> void:
	var design:=Examples.make("servo")
	var servo:=find_part(design,"servo")
	var arm: Dictionary={}
	for part in design.parts:
		if part.name=="Rotating servo arm":arm=part
	var runtime:=open_runtime(design,"PWM servo arm")
	if runtime==null:return
	advance(runtime,.20)
	var state: Dictionary=runtime.snapshot()
	var reading: Dictionary=state.measurements[servo.id]
	check(float(reading.angle_degrees)>10 and float(reading.angle_degrees)<90,"Real PWM pulses move servo toward commanded angle at bounded speed")
	check(runtime.electrical.signals[servo.id].get("signal_valid",false) and absf(float(runtime.electrical.signals[servo.id].get("target_angle",0))-90)<1.0,"Coupled clock decodes 1.5 ms electrical pulse")
	var posed: Dictionary=find_part({"parts":state.parts},"servo")
	var arm_pose: Dictionary={}
	for part in state.parts:
		if part.id==arm.id:arm_pose=part
	check(not arm_pose.is_empty() and P.center(arm_pose).distance_to(P.center(arm))>.01,"Attached structural servo arm follows physical rotor")
	check(P.center(posed).distance_to(P.center(servo))<.001,"Mounted servo housing remains anchored")
	runtime.close()

func _pcb() -> void:
	var design:=Examples.make("pcb")
	# The example's visible one-second timing is shortened only in this isolated
	# fixture; the same saved custom package and firmware path are exercised.
	var definition: Dictionary=design.definitions["ic:precision_demo_controller"]
	definition.parts[0].firmware=str(definition.parts[0].firmware).replace("wait 1000","wait 40")
	definition.layout.parts[0].firmware=str(definition.layout.parts[0].firmware).replace("wait 1000","wait 40")
	var motor:=find_part(design,"dc_motor")
	var runtime:=open_runtime(design,"Custom PCB-controlled motor")
	if runtime==null:return
	advance(runtime,.02)
	var high: Dictionary=runtime.snapshot().measurements[motor.id]
	check(float(high.current)>.02 and float(high.omega)>0,"PCB firmware energizes actual motor terminals")
	advance(runtime,.04)
	var low: Dictionary=runtime.snapshot().measurements[motor.id]
	check(float(low.voltage)<float(high.voltage)*.5 and float(low.current)<float(high.current),"PCB firmware timing changes actual motor voltage and torque")
	var immutable:=str(runtime.blueprint.definitions["ic:precision_demo_controller"].parts[0].firmware)
	definition.parts[0].firmware="halt"
	check(str(runtime.blueprint.definitions["ic:precision_demo_controller"].parts[0].firmware)==immutable,"Running custom PCB owns its frozen definition snapshot")
	runtime.close()

func _solenoid() -> void:
	var design:=Examples.make("solenoid")
	var solenoid:=find_part(design,"solenoid")
	var button:=find_part(design,"electrical","button")
	var runtime:=open_runtime(design,"Solenoid return spring")
	if runtime==null:return
	check(runtime.set_input(button.id,{"pressed":true}),"Holding physical pushbutton energizes solenoid")
	advance(runtime,.05)
	var energized: Dictionary=runtime.snapshot().measurements[solenoid.id]
	check(float(energized.current)>0 and float(energized.force)>0 and float(energized.displacement)>0,"Solved current produces magnetic force and plunger displacement")
	check(runtime.set_input(button.id,{"pressed":false}),"Releasing pushbutton is accepted")
	advance(runtime,.20)
	var released: Dictionary=runtime.snapshot().measurements[solenoid.id]
	check(absf(float(released.current))<.001 and float(released.displacement)<float(energized.displacement),"Electrical release lets return spring retract plunger")
	runtime.close()

func _custom_motor() -> void:
	var design:=powered(Examples.make("custom_motor"))
	var coil:=find_part(design,"coil")
	var cam:=find_part(design,"commutator")
	var runtime:=open_runtime(design,"Player-assembled winding motor")
	if runtime==null:return
	var polarities: Dictionary={}
	var currents: Dictionary={}
	var moved:=false
	for _i in 50:
		runtime.advance(.01)
		var feedback: Dictionary=runtime.mechanical.electrical_feedback()[cam.id]
		if feedback.closed:polarities[int(feedback.polarity)]=true
		var current:=float(runtime.electrical.signals[coil.id].current)
		if absf(current)>.01:currents[1 if current>0 else -1]=true
		if absf(float(runtime.mechanical.states[coil.id].omega))>.01:moved=true
	check(runtime.error.is_empty(),"Commutated winding circuit remains solvable: "+runtime.error)
	check(moved and absf(float(runtime.mechanical.states[coil.id].emf))>0,"Player winding and magnet generate motion and reciprocal EMF")
	check(polarities.has(1) and polarities.has(-1) and currents.has(1) and currents.has(-1),"Rotating split ring reverses actual winding connections and current")
	runtime.close()

func _copies() -> void:
	var design:=Examples.make("wired_motor")
	var original:=find_part(design,"dc_motor")
	var control:=find_part(design,"electrical","toggle")
	var copied:=P.copied(design,design.parts.map(func(p):return p.id),Vector3(1,0,0))
	var second:=find_part(copied,"dc_motor")
	for field in ["parts","groups","wires","joints"]:design[field].append_array(copied[field])
	design=P.with_contacts(design)
	check(P.validate(design).is_empty() and original.id!=second.id,"Copy remaps complete mechanical and electrical assembly identities")
	var runtime:=open_runtime(design,"Two independent copied motors")
	if runtime==null:return
	check(runtime.set_input(control.id,{"toggle":true}),"Original copied-circuit control remains addressable")
	advance(runtime,.05)
	var state: Dictionary=runtime.snapshot()
	check(float(state.measurements[original.id].omega)>1 and absf(float(state.measurements[second.id].omega))<.001,"Copied circuit keeps independent switch state and electrical nets")
	runtime.close()

func _native_clock() -> void:
	var node:=OS.get_environment("LABVOLT_TEST_NODE")
	check(FileAccess.file_exists(node),"trusted Node host available for coupled native firmware")
	if not FileAccess.file_exists(node):return
	preload("res://scripts/firmware_backends/native_host_config.gd").cached_node=node
	var design:=Examples.make("wired_motor")
	var battery:=find_part(design,"electrical","battery")
	var motor:=find_part(design,"dc_motor")
	var uno:=E.make_part("native_uno",Vector3(-.2,.0325,-.1))
	uno.parameters.native_firmware={"schema":1,"board":"uno","format":"intel_hex","image":FileAccess.get_file_as_string("res://tests/campus/circuit_studio/precision_native_blink.hex")}
	design.parts.append(uno)
	design.wires=[]
	for connection in [[battery,0,uno,4],[battery,1,uno,5],[uno,27,motor,0],[motor,1,battery,1]]:
		design.wires.append(E.new_wire({"part":connection[0].id,"pin":"p%d"%connection[1]},{"part":connection[2].id,"pin":"p%d"%connection[3]}))
	design=P.with_contacts(design)
	var runtime:=open_runtime(design,"Native firmware and coupled mechanical clock")
	if runtime==null:return
	var start:=Time.get_ticks_msec()
	var powered:=false
	var pending:=false
	var partial_signal:=false
	var submitted:=0.0
	while Time.get_ticks_msec()-start<10000 and runtime.time<.012:
		runtime.advance(.001);submitted+=.001
		pending=pending or runtime.electrical.backlog>0.0
		powered=powered or float(runtime.electrical.signals.get(motor.id,{}).get("current",0.0))>.001
		partial_signal=partial_signal or (runtime.time>0.0 and runtime.time<Runtime.STEP and runtime.electrical.has_pending_step() and runtime.electrical.signals.has(motor.id))
		if not runtime.error.is_empty():break
		await create_timer(.001).timeout
	if runtime.time<.012 or not powered:print("NATIVE_COUPLING_DIAGNOSTIC time=",runtime.time," mechanical=",runtime.mechanical.time," submitted=",submitted," clock=",runtime._clock," backlog=",runtime.electrical.backlog," error=",runtime.error," native=",runtime.electrical.station.public_device_states()," signal=",runtime.electrical.signals)
	check(runtime.error.is_empty() and powered and runtime.time>=.012,"Native AVR GPIO drives a real motor through coupled simulation")
	check(partial_signal and float(runtime.mechanical.states[motor.id].omega)>0.001,"Partial native GPIO commits publish actual actuator signals and accumulated torque")
	check(pending and absf(runtime.time-float(runtime.electrical.station.solver.time))<1e-8 and absf(runtime.time-float(runtime.mechanical.time))<Runtime.MECHANICAL_STEP+1e-8,"Asynchronous firmware advances mechanics only after committed electrical time")
	check(absf(submitted-runtime.time-runtime._clock-runtime.electrical.backlog)<1e-8,"Pending native steps conserve submitted time without duplication or loss")
	var previous: float=runtime.time
	runtime.paused=true;runtime.advance(.02)
	check(runtime.time==previous,"Pause also freezes pending native circuit commits")
	runtime.reset()
	check(runtime.time==0.0 and runtime.electrical.backlog==0.0,"Reset drops pending native steps and restarts the shared clock")
	runtime.close()
