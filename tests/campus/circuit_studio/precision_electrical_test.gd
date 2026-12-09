extends SceneTree
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical_runtime.gd")
const Solver=preload("res://scripts/electronics_solver.gd")
var checks:=0
var failures: Array=[]
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures.append(label);push_error(label)
func near(actual: float,expected: float,tolerance: float,label: String) -> void:
	check(absf(actual-expected)<=tolerance,label+" (%.9f vs %.9f)"%[actual,expected])
func wire(a: Dictionary,pa: int,b: Dictionary,pb: int) -> Dictionary:
	return E.new_wire({"part":a.id,"pin":"p%d"%pa},{"part":b.id,"pin":"p%d"%pb})
func run() -> void:
	var all:=E.catalog()
	check(E.catalogue().size()==all.size(),"every authoritative catalogue entry is in 3D library")
	var terminal_contract:=true
	for id in all:
		var p:=E.make_part(str(id))
		if p.is_empty() or not E.part_error(p).is_empty() or E.terminals(p).size()!=all[id].pins.size():terminal_contract=false;break
	check(terminal_contract,"all catalogue models preserve canonical pins and parameters")
	var battery:=E.make_part("battery");var resistor:=E.make_part("r1000");var toggle:=E.make_part("toggle")
	var design: Dictionary={"parts":[battery,toggle,resistor],"wires":[wire(battery,0,toggle,0),wire(toggle,1,resistor,0),wire(resistor,1,battery,1)]}
	check(E.wire_error(design).is_empty(),"valid stable-terminal 3D circuit")
	var crossed:=design.duplicate(true)
	for w in crossed.wires:w.points=[[.01,.04,.02],[.02,.04,.01]]
	check(E.to_board(crossed).wires==E.to_board(design).wires,"routing bends and crossings do not create electrical junctions")
	var damaged:=design.duplicate(true);damaged.wires[0].a.pin="p999"
	check(not E.wire_error(damaged).is_empty(),"invalid terminal rejected")
	damaged=design.duplicate(true);damaged.wires[0].points=[[NAN,0,0]]
	check(not E.wire_error(damaged).is_empty(),"nonfinite wire rejected")
	damaged=design.duplicate(true);damaged.wires.append(damaged.wires[0].duplicate(true))
	check(not E.wire_error(damaged).is_empty(),"duplicate wire identity rejected")
	var baseline:=JSON.stringify(design)
	var runtime:=Runtime.new()
	check(runtime.configure(design),"configure actual circuit station")
	check(runtime.step(.001).ok,"open circuit solves")
	near(float(runtime.snapshot().measurements[resistor.id].current),0,1e-8,"open switch blocks resistor current")
	check(runtime.set_input(toggle.id,{"toggle":true}),"physical toggle controls existing device reducer")
	runtime.step(.001)
	var on: Dictionary=runtime.snapshot().measurements[resistor.id]
	near(float(on.current),5.0/1001.01,1e-8,"battery switch resistor current obeys MNA")
	near(float(on.power),pow(5.0/1001.01,2)*1000,1e-8,"power is simulated voltage times current")
	var direct:=Solver.new().solve([{"id":"v","kind":"V","a":"s","b":"g","value":5.0,"resistance":1.0},{"id":"sw","kind":"R","a":"s","b":"r","value":.01},{"id":"r","kind":"R","a":"r","b":"g","value":1000.0}],[],.001)
	near(float(on.current),float(direct.i.r),1e-10,"precision network matches existing direct circuit solver")
	check(JSON.stringify(design)==baseline,"simulation and physical inputs never mutate saved blueprint")
	var moved:=resistor.duplicate(true)
	moved.position=[.2,.3,.4];moved.rotation=[34,71,25];moved.dimensions=[.08,.024,.028]
	check(E.terminal_position(moved,"p0").distance_to(E.terminal_position(resistor,"p0"))>.1,"terminal positions follow arbitrary transformed geometry")
	check(moved.parameters==resistor.parameters,"resizing preserves electrical rating")
	var changed:=E.configure_property(resistor,"value",2200.0)
	if not changed.ok:
		print("CONFIGURATION ERROR ",changed," MODEL ",E.entry(resistor)," RESOLVE ",E.Values.resolve("r1000",E.catalog()))
		quit(1);return
	check(changed.ok and E.entry(changed.part).value==2200.0,"electrical rating edits use canonical value engine")
	var rechanged:=E.configure_property(changed.part,"value",331.0)
	check(rechanged.ok and E.entry(rechanged.part).value==331.0,"configured electrical variants remain editable")
	runtime.close()
	var r2:=E.make_part("r1000")
	var parallel: Dictionary={"parts":[battery,resistor,r2],"wires":[wire(battery,0,resistor,0),wire(battery,0,r2,0),wire(resistor,1,battery,1),wire(r2,1,battery,1)]}
	check(runtime.configure(parallel),"intentional terminal fanout forms a junction")
	runtime.step(.001)
	near(float(runtime.snapshot().measurements[resistor.id].current),5.0/1002.0,1e-9,"parallel load solved with source resistance")
	var cap:=E.make_part("c100.0")
	if cap.is_empty():cap=E.make_part("c100")
	check(not cap.is_empty(),"capacitor catalogue identity")
	var rc: Dictionary={"parts":[battery,resistor,cap],"wires":[wire(battery,0,resistor,0),wire(resistor,1,cap,0),wire(cap,1,battery,1)]}
	check(runtime.configure(rc),"configure capacitor transient")
	runtime.step(.1)
	near(float(runtime.snapshot().measurements[cap.id].voltage),5.0*(1-exp(-.1/(1001*.0001))),.007,"capacitor transient shares backward Euler solver")
	var led:=E.make_part("led")
	var led_circuit: Dictionary={"parts":[battery,resistor,led],"wires":[wire(battery,0,resistor,0),wire(resistor,1,led,0),wire(led,1,battery,1)]}
	check(runtime.configure(led_circuit),"configure LED circuit")
	runtime.step(.001)
	check(float(runtime.snapshot().measurements[led.id].brightness)>0,"LED brightness follows actual forward current")
	var custom: Dictionary={"ic:resistor":{"name":"Resistor package","revision":1,"pins":[{"name":"A","node":"a"},{"name":"B","node":"b"}],"parts":[{"id":"r","type":"r1000","a":"a","b":"b"}],"wires":[]}}
	check(E.definitions_error(custom).is_empty(),"existing custom IC schema remains authoritative")
	var ic:=E.make_part("ic:resistor",Vector3(0,.05,0),custom)
	var ic_circuit: Dictionary={"parts":[battery,ic],"definitions":E.capture_definitions("ic:resistor",custom),"wires":[wire(battery,0,ic,0),wire(ic,1,battery,1)]}
	check(runtime.configure(ic_circuit),"custom IC expands in same network")
	runtime.step(.001)
	near(float(runtime.snapshot().measurements[ic.id].current),5.0/1001,1e-9,"custom package input current measured through flattened terminals")
	custom["ic:resistor"].parts[0].type="r100"
	check(runtime.station.board.definitions["ic:resistor"].parts[0].type=="r1000","embedded circuit revision protected from library changes")
	var motor: Dictionary={"id":"part:"+"a".repeat(24),"type":"dc_motor","name":"Motor","material":"steel","position":[0,.1,0],"rotation":[0,0,0],"dimensions":[.1,.1,.1],"parameters":{"resistance":4.0}}
	var motor_circuit: Dictionary={"parts":[battery,motor],"wires":[wire(battery,0,motor,0),wire(motor,1,battery,1)]}
	check(runtime.configure(motor_circuit),"motor connected by actual electrical terminals")
	var stopped:=runtime.step(.001)
	near(float(stopped.signals[motor.id].current),1.0,1e-9,"motor stall current derives from winding plus source resistance")
	var turning:=runtime.step(.001,{motor.id:{"back_emf":2.0,"resistance":4.0}})
	near(float(turning.signals[motor.id].current),.6,1e-9,"motor speed feedback reduces current through back EMF")
	motor_circuit.wires=[wire(battery,0,motor,1),wire(motor,0,battery,1)]
	check(runtime.configure(motor_circuit),"reverse motor circuit")
	near(float(runtime.step(.001).signals[motor.id].current),-1,1e-9,"reversing wires reverses motor torque current")
	runtime.close()
	check(not runtime.step(.001).ok,"closed runtime cannot restart a CPU or simulation")
	if failures.is_empty():print("PRECISION_ELECTRICAL_PASS ",checks);quit(0)
	else:print("PRECISION_ELECTRICAL_FAIL ",failures);quit(1)
