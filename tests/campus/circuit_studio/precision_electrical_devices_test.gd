extends SceneTree
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical_runtime.gd")
const Art=preload("res://scripts/campus/facilities/circuit_studio/precision_component_art.gd")
const Board=preload("res://scripts/breadboard_model.gd")
const HostConfig=preload("res://scripts/firmware_backends/native_host_config.gd")
var checks:=0
var failures: Array=[]
func _initialize() -> void:call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures.append(label);push_error(label)
func wire(a: Dictionary,pa: int,b: Dictionary,pb: int) -> Dictionary:
	return E.new_wire({"part":a.id,"pin":"p%d"%pa},{"part":b.id,"pin":"p%d"%pb})
func endpoint(part: Dictionary,pin: int) -> Dictionary:return {"part":part.id,"pin":"p%d"%pin}
func run() -> void:
	var runtime:=Runtime.new()
	var battery:=E.make_part("battery");var load:=E.make_part("r1000")
	var diode:=E.make_part("diode")
	var circuit: Dictionary={"parts":[battery,load,diode],"wires":[wire(battery,0,load,0),wire(load,1,diode,1),wire(diode,0,battery,1)]}
	check(runtime.configure(circuit),"reverse diode circuit configures")
	runtime.step(.002)
	check(absf(float(runtime.snapshot().measurements[load.id].current))<1e-7,"reverse diode blocks current in 3D network")
	var pot:=E.make_part("pot10k")
	circuit={"parts":[battery,pot],"wires":[wire(battery,0,pot,0),wire(pot,2,battery,1)]}
	check(runtime.configure(circuit),"potentiometer network configures")
	check(runtime.set_input(pot.id,{"setting":.25}),"absolute physical knob setting accepted")
	runtime.step(.001)
	var knob: Dictionary=runtime.probe(endpoint(pot,1),endpoint(pot,2))
	check(knob.ok and absf(float(knob.voltage)-3.75)<.01,"potentiometer wiper is an electrical terminal")
	check(not runtime.set_input(pot.id,{"setting":NAN}),"nonfinite input is rejected")
	var gate:=E.make_part("hc08")
	circuit={"parts":[battery,gate,load],"wires":[wire(battery,0,gate,13),wire(battery,1,gate,6),wire(battery,0,gate,0),wire(battery,0,gate,1),wire(gate,2,load,0),wire(load,1,battery,1)]}
	check(runtime.configure(circuit),"logic IC network configures")
	runtime.step(.004)
	check(float(runtime.probe(endpoint(load,0),endpoint(load,1)).voltage)>4.5,"logic gate operates through actual terminal voltages")
	var source: Dictionary=Board.empty()
	source.parts=[{"id":"cpu","type":"lv_mcu","a":"A1","b":"F1","pins":["A1","F1","A2","F2","A3","F3"],"firmware":"mode D0 out\nwrite D0 1\nwait 20\nwrite D0 0\nhalt"}]
	var bp: Dictionary=Board.blueprint(source,"Precision control PCB")
	bp.package="PCB";bp.footprint={"width":8,"height":8,"color":"24775b"};bp.layout={"rows":30,"parts":source.parts.duplicate(true),"wires":[]}
	bp.pins=[{"name":"5V","node":"L1"},{"name":"GND","node":"R1"},{"name":"OUT","node":"L2"}]
	var definitions: Dictionary={"ic:precision_control":bp}
	check(E.definitions_error(definitions).is_empty(),"physical PCB uses existing layout and routing validators")
	var pcb:=E.make_part("ic:precision_control",Vector3(0,.05,0),definitions)
	circuit={"parts":[battery,pcb,load],"definitions":E.capture_definitions("ic:precision_control",definitions),"wires":[wire(battery,0,pcb,0),wire(battery,1,pcb,1),wire(pcb,2,load,0),wire(load,1,battery,1)]}
	check(runtime.configure(circuit),"custom PCB with embedded firmware configures")
	runtime.step(.005)
	check(float(runtime.probe(endpoint(load,0),endpoint(load,1)).voltage)>4,"custom PCB firmware drives real external output high")
	var private_state: Dictionary=runtime.snapshot()
	var published_state:=Runtime.public_snapshot(private_state)
	check(not published_state.measurements[pcb.id].children.cpu.device_state.has("variables") and private_state.measurements[pcb.id].children.cpu.device_state.has("variables"),"public custom PCB state removes private controller variables without mutating owner debugger")
	runtime.step(.03)
	check(absf(float(runtime.probe(endpoint(load,0),endpoint(load,1)).voltage))<.1,"custom PCB firmware wait then output low")
	var mcu:=E.make_part("lv_mcu")
	mcu.parameters.firmware="mode PWM out\npwm PWM 0.075\nwait 1000\ngoto 3"
	var servo: Dictionary={"id":"part:"+"b".repeat(24),"type":"servo","name":"Servo","material":"abs","position":[0,.1,0],"rotation":[0,0,0],"dimensions":[.1,.1,.1],"parameters":{"resistance":20.0,"voltage":5.0,"initial_angle":0.0,"speed":300.0}}
	circuit={"parts":[battery,mcu,servo],"wires":[wire(battery,0,mcu,0),wire(battery,1,mcu,1),wire(battery,0,servo,0),wire(battery,1,servo,1),wire(mcu,5,servo,2)]}
	check(runtime.configure(circuit),"servo and PWM controller configure")
	var servo_result:=runtime.step(.06)
	check(servo_result.ok and servo_result.signals[servo.id].get("signal_valid",false),"servo recognizes 50 Hz powered electrical pulses")
	check(absf(float(servo_result.signals[servo.id].get("target_angle",-100))-90)<1,"1.5 ms pulse commands ninety degrees")
	check(runtime.set_input(mcu.id,{"run":false}),"controller can be stopped interactively")
	servo_result=runtime.step(.08)
	check(not servo_result.signals[servo.id].get("signal_valid",true),"missing servo pulses time out instead of inventing a position")
	var injection:=Board.empty();injection.precision_network=true;injection.precision_components=[]
	check(not Board.validate(injection,{},true).is_empty(),"bench upload cannot bypass validation using precision adapter")
	var fixed:=E.make_part("passive_resistor_10e2")
	check(not fixed.is_empty() and E.configure_property(fixed,"value",2701.0).ok,"fixed catalogue passive can become supported configured rating")
	var speaker:=E.make_part("speaker")
	circuit={"parts":[battery,speaker],"wires":[wire(battery,0,speaker,0),wire(battery,1,speaker,1)]}
	check(runtime.configure(circuit),"physical speaker shares existing circuit audio source")
	runtime.step(.004)
	var audio: Dictionary=runtime.audio_snapshot()
	var voice:="board/"+str(speaker.id)
	check(audio.owners.get(voice,"")==speaker.id and float(audio.result.i.get(voice,0))>.1,"spatial audio voice uses real solved current and stable physical owner")
	check(audio.result.audio.get(voice,[]).size()>=4 and float(audio.result.audio[voice][-1][1])>1.0,"speaker waveform contains actual electrical voltage samples")
	check(audio.board.parts.size()==1 and audio.board.parts[0].size()==2 and audio.board.definitions.is_empty(),"audio publication excludes unrelated components, firmware and custom definitions")
	for id in ["r1000","c10.0","led","npn","hc08","battery","toggle","native_uno","io_servo","ssd1306","io_keypad","seven_segment"]:
		var p:=E.make_part(id);var art:=Art.create(p)
		root.add_child(art)
		await process_frame
		Art.update_state(art,{"brightness":.5,"device_state":{}},{"state":{"pressed":true}})
		check(art.get_child_count()>0 and art.has_signal("input_requested"),"renderable package and terminal art: "+id)
		art.free()
	runtime.close()
	await _custom_surface(battery)
	await _native(battery,load)
	if failures.is_empty():print("PRECISION_ELECTRICAL_DEVICES_PASS ",checks);quit(0)
	else:print("PRECISION_ELECTRICAL_DEVICES_FAIL ",failures);quit(1)

func _custom_surface(battery: Dictionary) -> void:
	var source: Dictionary=Board.empty()
	source.parts=[{"id":"lamp","type":"led","a":"A1","b":"A2"},{"id":"load","type":"r1000","a":"A2","b":"F1"},{"id":"switch","type":"toggle","a":"A1","b":"A3"},{"id":"sound","type":"speaker","a":"A1","b":"F1"}]
	var bp: Dictionary=Board.blueprint(source,"Visible custom board")
	bp.package="PCB";bp.footprint={"width":8,"height":8,"color":"24775b","thickness_mm":1.6};bp.layout={"rows":30,"parts":source.parts.duplicate(true),"wires":[]}
	bp.pins=[{"id":"supply","name":"V+","node":"L1","position":{"x":0,"y":0}},{"id":"return","name":"GND","node":"R1","position":{"x":7,"y":7}}]
	var definitions: Dictionary={"ic:surface_fixture":bp}
	check(E.definitions_error(definitions).is_empty(),"visible custom PCB and explicit pin geometry remain canonical")
	var pcb:=E.make_part("ic:surface_fixture",Vector3(0,.05,0),definitions)
	var terminals:=E.terminals(pcb,definitions)
	check(terminals[0].id=="p0" and terminals[0].position.x<0 and terminals[0].position.z<0 and terminals[1].position.x>0 and terminals[1].position.z>0,"custom physical pin grid controls precise 3D terminal locations")
	var circuit: Dictionary={"parts":[battery,pcb],"definitions":definitions,"wires":[wire(battery,0,pcb,0),wire(pcb,1,battery,1)]}
	var runtime:=Runtime.new()
	check(runtime.configure(circuit),"visible custom board configures")
	runtime.step(.002)
	check(runtime.set_input(pcb.id,{"device_path":"switch","toggle":true}),"direct nested PCB control resolves stable internal device identity")
	check(not runtime.set_input(pcb.id,{"device_path":"../unrelated","toggle":true}),"nested control routing rejects unknown external targets")
	var reading: Dictionary=runtime.snapshot().measurements[pcb.id]
	check(reading.children.lamp.brightness>0 and reading.children.switch.input_state.pressed,"nested LED and control public state follow real device model")
	var audio: Dictionary=runtime.audio_snapshot()
	check(audio.owners.get("board/"+str(pcb.id)+"/sound","")==pcb.id and audio.board.parts[0].id==str(pcb.id)+"/sound","nested audio retains circuit identity and outer spatial owner")
	var previous_sample: float=audio.result.audio["board/"+str(pcb.id)+"/sound"][-1][0]
	runtime.step(.002)
	audio=runtime.audio_snapshot()
	var new_samples: Array=audio.result.audio["board/"+str(pcb.id)+"/sound"].filter(func(sample):return float(sample[0])>previous_sample)
	check(new_samples.size()==4 and absf(float(new_samples[0][0])-previous_sample-.0005)<1e-8,"audio snapshots preserve every newly committed 2 kHz sample without draining other consumers")
	var art:=Art.create(pcb,definitions)
	root.add_child(art)
	await process_frame
	Art.update_state(art,reading)
	var lamp: Node3D;var button: Node3D
	for child in art.get_children():
		if child.get_meta("nested_id","")=="lamp":lamp=child
		if child.get_meta("nested_id","")=="switch":button=child
	check(is_instance_valid(lamp) and is_instance_valid(button) and lamp.get_node("Lamp").material_override.emission_enabled,"custom PCB displays actual nested component package geometry and live LED")
	var hit:=Art.hit_input(art,button.global_position+Vector3(0,.1,0),Vector3.DOWN)
	check(hit.get("device_path","")=="switch" and hit.get("kind","")=="toggle","pointer hit targets mounted physical PCB control")
	var transforms: Dictionary={}
	for child in art.get_children():
		if child.has_meta("nested_id"):transforms[child.get_meta("nested_id")]=child.transform
	art.free()
	var public_definition:=Art.public_definition(bp,definitions)
	check(not public_definition.has("parts") and not public_definition.has("wires") and not public_definition.has("layout") and public_definition.visual_parts.size()==source.parts.size() and not public_definition.pins[0].has("node"),"public PCB geometry contains visible transforms and pins without circuit topology")
	var public_defs: Dictionary={"ic:surface_fixture":JSON.parse_string(JSON.stringify(public_definition))}
	art=Art.create(pcb,public_defs)
	root.add_child(art)
	await process_frame
	Art.update_state(art,Runtime.public_snapshot({"reading":reading}).reading)
	var identical:=true
	for child in art.get_children():
		if child.has_meta("nested_id") and not child.transform.is_equal_approx(transforms.get(child.get_meta("nested_id"),Transform3D())):identical=false
	check(identical and E.terminals(pcb,public_defs)==E.terminals(pcb,definitions),"nonowner peers reconstruct identical mounted controls and external pin coordinates")
	art.free()
	var routed: Dictionary=preload("res://scripts/pcb_design/design.gd").migrate(bp)
	definitions["ic:surface_fixture"]=routed
	art=Art.create(pcb,definitions)
	check(art.get_children().any(func(child):return child.get_meta("pcb_outline",false)),"routed custom board reuses actual polygon substrate geometry")
	art.free();runtime.close()

func _native(battery: Dictionary,load: Dictionary) -> void:
	var node:=OS.get_environment("LABVOLT_TEST_NODE")
	check(FileAccess.file_exists(node),"trusted absolute Node executable available")
	if not FileAccess.file_exists(node):return
	HostConfig.cached_node=node
	var uno:=E.make_part("native_uno")
	uno.parameters.native_firmware={"schema":1,"board":"uno","format":"intel_hex","image":FileAccess.get_file_as_string("res://assets/workers/firmware/uno-toggle.hex")}
	var circuit: Dictionary={"parts":[battery,uno,load],"wires":[wire(battery,0,uno,4),wire(battery,1,uno,5),wire(uno,27,load,0),wire(load,1,battery,1)]}
	var runtime:=Runtime.new()
	check(runtime.configure(circuit),"native firmware device uses direct 3D terminals")
	if not runtime.error.is_empty():print(runtime.error);return
	var high:=false;var low_after_high:=false;var start:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-start<25000:
		var result:=runtime.step(0.0 if runtime.has_pending_step() else Runtime.STEP)
		if not result.ok:check(false,"native runtime: "+str(result.error));break
		var state: Dictionary=runtime.station.firmware_states.get("board/"+str(uno.id),{})
		var probe:=runtime.probe(endpoint(load,0),endpoint(load,1))
		if state.get("powered",false) and state.get("outputs",{}).has("D13") and probe.get("ok",false):
			if int(state.outputs.D13)==1 and float(probe.voltage)>2.5:high=true
			if high and int(state.outputs.D13)==0 and absf(float(probe.voltage))<.5:low_after_high=true;break
		await create_timer(.005).timeout
	check(high and low_after_high,"compiled AVR toggles physically wired output high then low")
	check(runtime.set_input(uno.id,{"native_control":{"run":false}}),"native debugger shares existing validated host controls")
	check(not runtime.set_input(uno.id,{"native_control":{"node_path":"untrusted"}}),"native runtime rejects executable capability input")
	var owner: Dictionary=runtime.snapshot()
	owner.measurements[uno.id].native_state.memory={"secret":42}
	var published:=Runtime.public_snapshot(owner)
	check(not published.measurements[uno.id].native_state.has("registers") and not published.measurements[uno.id].native_state.has("memory") and not published.measurements[uno.id].device_state.has("registers") and owner.measurements[uno.id].native_state.has("registers"),"nonowner native snapshot excludes CPU registers and memory while owner keeps debugger")
	check(published.measurements[uno.id].device_state.outputs==owner.measurements[uno.id].device_state.outputs and published.measurements[uno.id].device_state.status==owner.measurements[uno.id].device_state.status,"public native state preserves physical GPIO outputs and visible status")
	runtime.close()
	check(not runtime.native_host.active and runtime.native_host.scheduler.bridge.process.is_empty(),"closing invention stops native process")
	print("Precision native elapsed ms: ",Time.get_ticks_msec()-start)
