extends SceneTree
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical_runtime.gd")
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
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
## Test the new one-card-per-configurable-family contract independently of
## the presentation code. Keep the exhaustive canonical-ID/terminal check
## in run(): hidden rating variants must remain valid saved components.
func _check_construction_catalogue(all: Dictionary) -> void:
	var library:=E.catalogue()
	var by_id: Dictionary={}
	var families: Dictionary={}
	for row in library:
		var id:=str(row.id)
		check(all.has(id) and not by_id.has(id),"unique authoritative construction entry: "+id)
		if not all.has(id):continue
		by_id[id]=row
		check(row.entry==all[id],"construction card preserves model definition: "+id)
		var model: Dictionary=all[id]
		var family:=_rating_family(model)
		if not family.is_empty():
			check(not families.has(family),"only one construction card for "+family)
			families[family]=id
	for id in all:
		var family:=_rating_family(all[id])
		if family.is_empty():
			check(by_id.has(id),"distinct component remains available: "+str(id))
		else:
			check(families.has(family),"rating family remains available: "+family)
	var expected: Dictionary={
		"R":["value",1100.0],
		"L":["value",.0123],
		"C:ceramic":["value",1.23e-9],
		"C:film":["value",.000123],
		"C:electrolytic":["value",.000123],
		"C:bipolar":["value",.000123],
		"C:supercap":["value",.123],
		"LED":["color","led_blue"]
	}
	check(families.size()==expected.size(),"all eight configurable rating families remain distinct")
	for family in expected:
		if not families.has(family):continue
		var id:=str(families[family])
		var part:=E.make_part(id)
		var field: String=expected[family][0]
		var target: Variant=expected[family][1]
		check(E.property_schema(part).has(field),"representative exposes property: "+family)
		var configured:=E.configure_property(part,field,target)
		check(configured.get("ok",false),"representative supports rating changes: "+family+" "+str(configured.get("error","")))
		if not configured.get("ok",false):continue
		var changed: Dictionary=configured.part
		check(E.part_error(changed).is_empty() and E.terminals(changed)==E.terminals(part),"configured family retains stable terminal contract: "+family)
		var model:=E.entry(changed)
		if field=="color":
			check(model.get("color")==all[target].get("color"),"LED color selection updates the actual component")
		else:
			check(absf(float(model.value)-float(target))<=maxf(1e-15,absf(float(target))*1e-10),"configured value reaches the solver model: "+family)
			if family.begins_with("C:"):
				check(_rating_family(model)==family,"capacitor family and polarity preserved: "+family)
	# The representative is intentionally a physical resistor so tolerance and
	# power remain editable as well as the nominal resistance.
	if families.has("R"):
		var resistor:=E.make_part(str(families.R))
		var tolerance:=E.configure_property(resistor,"resistance_tolerance",.01)
		check(tolerance.get("ok",false),"resistor tolerance configurable")
		if tolerance.get("ok",false):
			var power:=E.configure_property(tolerance.part,"power_rating_w",.5)
			check(power.get("ok",false) and is_equal_approx(float(E.entry(power.get("part",resistor)).get("power_rating_w",0.0)),.5),"resistor power rating configurable")
	# Independent custom packages with the same kind/pins must never collapse.
	var custom: Dictionary={
		"ic:library_a":{"name":"Package A","revision":1,"pins":[{"name":"A","node":"a"},{"name":"B","node":"b"}],"parts":[{"id":"r","type":"r1000","a":"a","b":"b"}],"wires":[]},
		"ic:library_b":{"name":"Package B","revision":1,"pins":[{"name":"A","node":"a"},{"name":"B","node":"b"}],"parts":[{"id":"r","type":"r2200","a":"a","b":"b"}],"wires":[]}
	}
	var custom_cards: Array=E.catalogue(custom).filter(func(row):return str(row.id).begins_with("ic:"))
	check(custom_cards.size()==2 and custom_cards.any(func(row):return row.id=="ic:library_a") and custom_cards.any(func(row):return row.id=="ic:library_b"),"custom circuit identities are not deduplicated")

func _rating_family(model: Dictionary) -> String:
	var kind:=str(model.get("kind",""))
	if kind in ["R","L"]:return kind
	if model.get("led_color_option",false):return "LED"
	if kind in ["C","polar_cap"]:return "C:"+str(model.get("passive_family","film" if kind=="C" else "electrolytic"))
	return ""

func run() -> void:
	_large_precision_network()
	var all:=E.catalog()
	_check_construction_catalogue(all)
	var adjustable:=E.make_part("battery_adjustable")
	var configured:=E.configure_property(adjustable,"value",12.0)
	check(configured.ok,"adjustable battery maximum can be edited")
	if configured.ok:
		check(is_equal_approx(float(E.entry(configured.part).maximum),12.0),"adjustable battery runtime maximum follows configured value")
		var steps:=E.configure_property(configured.part,"steps",24)
		check(steps.ok and is_equal_approx(float(E.entry(steps.part).maximum),12.0),"editing steps preserves voltage maximum")
	var custom_led:=E.make_part("led")
	var rated:=E.configure_property(custom_led,"max_current",.2)
	check(rated.ok and is_equal_approx(float(E.entry(rated.part).max_current),.2),"LED current rating is configurable")
	var bright:=E.configure_property(custom_led,"brightness",1000.0)
	check(bright.ok,"high-output LED setting can exceed 100 lm")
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
	if configured.ok:
		var supply: Dictionary=configured.part
		var load:=E.make_part("r1000")
		var controlled: Dictionary={"parts":[supply,load],"wires":[wire(supply,0,load,0),wire(load,1,supply,1)]}
		check(runtime.configure(controlled),"configure adjustable battery with load")
		check(runtime.set_input(supply.id,{"source_voltage":8.0}),"direct numeric voltage control is accepted")
		runtime.step(.001)
		var supply_state: Dictionary=runtime.snapshot().inputs[supply.id].state
		check(absf(float(supply_state.source_voltage)-8.0)<.2,"voltage setpoint survives the simulation step")
		check(float(runtime.snapshot().measurements[load.id].current)>.006,"adjusted battery supplies increased load current")
		check(runtime.set_input(supply.id,{"source_voltage":1000.0}),"out of range voltage clamps")
		check(float(runtime.input_states()[supply.id].state.source_voltage)<=12.0,"direct voltage respects configured upper limit")
	# Explicitly wired material faces use the same circuit solver as components.
	var bulk_battery:=E.make_part("battery")
	var bulk_load:=E.make_part("r1000")
	var copper:=P.block("copper",Vector3(0,.1,0),Vector3(.1,.1,.1))
	var wood:=P.block("softwood",Vector3(.1,.1,0),Vector3(.1,.1,.1))
	var bulk: Dictionary={"parts":[bulk_battery,bulk_load,copper,wood],"wires":[wire(bulk_battery,0,copper,0),wire(copper,1,bulk_load,0),wire(bulk_load,1,bulk_battery,1)],"attachments":[{"a":copper.id,"b":wood.id,"a_face":1,"b_face":0}]}
	check(runtime.configure(bulk),"wired structural copper configures")
	runtime.step(.001)
	var copper_current:=absf(float(runtime.snapshot().measurements[bulk_load.id].current))
	check(copper_current>.001,"copper conducts through its explicit bulk terminals")
	runtime.damage[copper.id].temperature=80.0
	runtime._advance_thermal(.1)
	check(float(runtime.damage[wood.id].temperature)>20.0 and float(runtime.damage[copper.id].temperature)<80.0,"heat transfers between touching materials")
	bulk.parts[2].material="softwood"
	check(runtime.configure(bulk),"wired structural wood configures")
	runtime.step(.001)
	check(absf(float(runtime.snapshot().measurements[bulk_load.id].current))<copper_current*.001,"dry wood bulk resistance strongly reduces current")
	# The universal surface hooks must feed the real shared circuit solver,
	# not just produce a resistor description in the construction editor.
	var M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
	var hook_board:=P.block("copper",Vector3(0,.2,0),Vector3(.16,.04,.08))
	var left_hook:=M.component("attachment_hook",Vector3(-.05,.227,0))
	var right_hook:=M.component("attachment_hook",Vector3(.05,.227,0))
	var hook_circuit: Dictionary={"parts":[bulk_battery,bulk_load,hook_board,left_hook,right_hook],"wires":[wire(bulk_battery,0,left_hook,0),wire(right_hook,0,bulk_load,0),wire(bulk_load,1,bulk_battery,1)],"joints":[{"a":hook_board.id,"b":left_hook.id,"kind":"fixed"},{"a":hook_board.id,"b":right_hook.id,"kind":"fixed"}],"attachments":[]}
	check(runtime.configure(hook_circuit),"Configure wired copper surface hooks in actual circuit solver")
	runtime.step(.001)
	var hook_current:=absf(float(runtime.snapshot().measurements[bulk_load.id].current))
	check(hook_current>.001,"Current crosses copper between arbitrary hooks")
	hook_circuit.parts[2].material="softwood"
	check(runtime.configure(hook_circuit),"Configure same surface hooks on insulating wood")
	runtime.step(.001)
	check(absf(float(runtime.snapshot().measurements[bulk_load.id].current))<hook_current*.001,"Hook circuit obeys parent material resistivity")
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
	check(float(runtime.snapshot().measurements[led.id].health)>.999,"rated LED remains healthy")
	var normal_led_current:=float(runtime.snapshot().measurements[led.id].current)
	var brighter:=E.configure_property(led,"brightness",100.0)
	check(brighter.get("ok",false),"LED supports configurable optical maximum")
	if brighter.get("ok",false):
		var bright_circuit:=led_circuit.duplicate(true)
		bright_circuit.parts[2]=brighter.part
		check(runtime.configure(bright_circuit),"configure high-brightness LED")
		runtime.step(.001)
		var bright_reading: Dictionary=runtime.snapshot().measurements[led.id]
		near(float(bright_reading.current),normal_led_current,1e-10,"maximum brightness does not alter electrical resistance")
		check(is_equal_approx(float(bright_reading.brightness_max),100.0) and float(bright_reading.brightness_output)>float(bright_reading.brightness),"LED optical output honors maximum 100")
	var overload: Dictionary={"parts":[battery,led],"wires":[wire(battery,0,led,0),wire(led,1,battery,1)]}
	check(runtime.configure(overload),"configure LED overcurrent regression")
	runtime.step(.1)
	runtime.step(.01)
	var burned: Dictionary=runtime.snapshot().measurements[led.id]
	check(burned.failed and float(burned.brightness)==0.0,"overdriven LED fails and goes dark")
	check(absf(float(burned.current))<.000001,"failed LED becomes electrically open")
	check(runtime.configure(led_circuit),"restart restores undamaged electrical parts")
	runtime.step(.001)
	check(float(runtime.snapshot().measurements[led.id].health)>.999,"damage is runtime only")
	var wire_overload: Dictionary={"parts":[battery,resistor],"wires":[wire(battery,0,resistor,0),wire(resistor,1,battery,1)]}
	wire_overload.wires[0].thickness=.0001
	# Use a 100 Ω load so the thin conductor, not the battery, is overstressed.
	var small_load:=E.make_part("r100")
	wire_overload.parts[1]=small_load
	wire_overload.wires[0].b.part=small_load.id;wire_overload.wires[1].a.part=small_load.id
	check(runtime.configure(wire_overload),"thin cable regression circuit")
	runtime.step(.001)
	var first_wire: Dictionary=runtime.snapshot().wire_measurements[wire_overload.wires[0].id]
	near(absf(float(first_wire.current)),5.0/101.0,1e-7,"wire current reconstructed from solved branches")
	check(first_wire.current_valid,"wire current conserves Kirchhoff balance")
	runtime.step(.2);runtime.step(.02)
	var open_wire: Dictionary=runtime.snapshot().wire_measurements[wire_overload.wires[0].id]
	check(open_wire.failed and absf(float(runtime.snapshot().measurements[small_load.id].current))<1e-7,"overheated wire opens the actual circuit")
	var thermal=preload("res://scripts/campus/facilities/circuit_studio/precision_damage.gd")
	var overloaded_led:=E.make_part("led")
	var led_limits: Dictionary=thermal.limits(overloaded_led,E.entry(overloaded_led))
	var extreme: Dictionary=thermal.advance(thermal.initial(),led_limits,524.0,1.0,.001)
	check(extreme.failed and extreme.health==0.0 and float(extreme.temperature)>20.0,"524 W exceeds normal LED ratings and causes immediate electrical failure")
	var cap_model:=E.make_part("passive_supercap_10e-1")
	var cap_limits: Dictionary=thermal.limits(cap_model,E.entry(cap_model))
	var cap_state: Dictionary=thermal.advance(thermal.initial(),cap_limits,5.0,0.0,.5)
	check(cap_state.health<1.0 and cap_state.warning=="Overvoltage","2.7 V supercapacitor degrades at 5 V")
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

func _large_precision_network() -> void:
	var direct:=Solver.new()
	var parts: Array=[{"id":"s","kind":"V","a":"p","b":"n","value":5.0,"resistance":1.0}]
	for i in 120:parts.append({"id":"load"+str(i),"kind":"R","a":"p","b":"n","value":1200.0})
	check(not direct.solve(parts,[],.0005).ok,"Lab solver retains existing 96-primitive budget")
	direct.primitive_limit=192;direct.reuse_exact_dc=true
	var result:=direct.solve(parts,[],.0005)
	check(result.ok,"Precision solver accepts 121 actual devices")
	if result.ok:
		near(float(result.i.load0),5.0/1320.0,1e-9,"Larger parallel load uses actual source resistance")
		var next:=direct.solve(parts,[],.0005)
		check(next.ok and is_equal_approx(float(next.time),.001),"Unchanged DC circuit advances actual committed time")
		parts[0].value=10.0
		next=direct.solve(parts,[],.0005)
		check(next.ok,"Changed source invalidates exact solution")
		if next.ok:near(float(next.i.load0),10.0/1320.0,1e-9,"Cache does not return stale current")
	direct.release_native()
	var runtime:=Runtime.new()
	var battery:=E.make_part("battery")
	var design: Dictionary={"parts":[battery],"wires":[]}
	for i in 120:
		var load:=E.make_part("r1000")
		design.parts.append(load)
		design.wires.append(wire(battery,0,load,0))
		design.wires.append(wire(load,1,battery,1))
	check(runtime.configure(design),"Actual precision station accepts more than 96 expanded primitives")
	if runtime.station!=null:
		var solved:=runtime.step(.001)
		check(solved.ok,"Large precision station executes the real circuit solver")
	runtime.close()
