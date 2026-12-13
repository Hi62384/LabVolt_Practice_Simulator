extends SceneTree
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Values=preload("res://scripts/electronics/component_values/values.gd")
const Passive=preload("res://scripts/electronics/component_values/adjustable_passive.gd")
const Board=preload("res://scripts/breadboard_model.gd")
const Station=preload("res://scripts/dc_station.gd")
const Models=preload("res://scripts/device_models.gd")
const Solver=preload("res://scripts/electronics_solver.gd")
const Shop=preload("res://scripts/electronics/component_values/shop_services.gd")
const Custom=preload("res://scripts/custom_circuit.gd")
const Query=preload("res://scripts/electronics/inventory_value_search/query.gd")
const Persistent=preload("res://scripts/inventory_authority/component_persistence.gd")

func close(actual: float, expected: float, tolerance: float) -> bool:
	return absf(actual-expected)<=tolerance

func _initialize() -> void:
	var catalog := Catalog.all()
	for spec in [
		["variable_resistor","100 MΩ","3 MΩ","5 MΩ","15 MΩ",1e8,3e6,5e6,15e6],
		["variable_cap","10 F","300 mF","1 F","2400 µF",10.0,.3,1.0,.0024],
		["variable_inductor","100 H","3 H","5 H","10 mH",100.0,3.0,5.0,.01]
	]:
		var id: String=spec[0]
		var maximum: float=spec[5]
		var step_size: float=spec[6]
		var initial: float=spec[7]
		var requested: float=spec[8]
		var settings := {"minimum":0,"value":spec[1],"step":spec[2],"initial":spec[3]}
		var configured := Values.configure(id,settings,catalog)
		assert(configured.ok, str(configured))
		var model := Catalog.simulation_entry(configured.id)
		assert(model==configured.entry and Values.resolve(configured.id,catalog).ok)
		assert(Board.manual_input_type(configured.id)==id)
		assert(close(Passive.value(model,{}),initial,maximum*1e-14),"Initial value mismatch for "+id)
		var quote := Shop.quote(id,settings,2,catalog,{})
		assert(quote.ok and quote.id==configured.id and quote.total==2*model.price)
		var control := {}
		for index in 100:
			var result := Passive.adjust(model,{},control,{"reverse":false})
			assert(result.ok)
			control.setting=result.setting
		assert(Passive.value(model,control)==maximum,"Maximum mismatch for "+id)
		for index in 100:
			control.setting=Passive.adjust(model,{},control,{"reverse":true}).setting
		assert(Passive.value(model,control)==0.0)
		var next := Passive.adjust(model,{},control,{})
		assert(close(Passive.value(model,next),step_size,maximum*1e-14),"Step mismatch for "+id)
		assert(not Passive.adjust(model,{},control,{"passive_value":-1}).ok)
		assert(not Values.configure(id,{"minimum":0,"value":spec[1],"step":0,"initial":0},catalog).ok)
		assert(not Values.configure(id,{"minimum":spec[1],"value":0,"step":1,"initial":0},catalog).ok)
		var station := Station.new()
		var board := Board.empty()
		board.parts=[{"id":"p","type":configured.id,"a":"A1","b":"F1"}]
		assert(station.apply({"op":"board","design":board})=="")
		assert(station.apply({"op":"input","id":"p","passive_value":spec[4]})=="")
		var expanded := Board.expand(station.board)
		assert(close(float(expanded.parts[0].value),requested,maxf(1e-12,requested*1e-10)))
		var profile := {"inventory":{configured.id:2},"component_instances":{}}
		assert(Persistent.ensure_adjustable(profile,board))
		station.board=Persistent.materialize(profile,station.board)
		var old_instance: String=station.board.instance_ids.p
		assert(Persistent.retain(profile,station.board,{})=="")
		assert(Persistent.registry(profile.component_instances,profile.inventory))
		assert(Persistent.restore(station.board.component_runtime).is_empty())
		var relocated := board.duplicate(true)
		relocated.parts[0].id="relocated"
		relocated.instance_ids={"relocated":old_instance}
		var restored := Persistent.materialize(profile,relocated)
		assert(restored.instance_ids.relocated==old_instance)
		assert(close(float(Board.expand(restored).parts[0].value),requested,maxf(1e-12,requested*1e-10)))
		assert(not Persistent.valid({"board/bad":{"schema":1,"model":"adjustable_passive","setting":1.01}}))
		var bp := Board.blueprint(station.board,"Passive fixture")
		assert(bp.parts[0].type==configured.id and bp.parts[0].setting==station.board.controls["board/p"].setting)
		assert(station.apply({"op":"input","id":"p","passive_value":"NaN"})!="")
		assert(station.apply({"op":"input","id":"p","passive_value":0})=="")
		assert(Board.expand(station.board).parts[0].value==0.0)
		var solver := Solver.new()
		var parts: Array=[{"id":"v","kind":"V","a":"p","b":"n","value":5.0},{"id":"r","kind":"R","a":"p","b":"x","value":1000.0}]
		parts.append_array(Models.expand(model,"dut",["x","n"],{"setting":0.0}))
		var solved := solver.solve(parts,[],.00001)
		assert(solved.ok and is_finite(float(solved.i.dut)))
		if id=="variable_cap":assert(absf(float(solved.i.dut))<1e-9 and not solver.memory.has("dut"))
		else:assert(close(float(solved.i.dut),5.0/1000.001,1e-7))
		assert(solver.solve(parts,[],0.0,true).ok)
	# Real backward-Euler RC and RL response, using configurable definitions.
	for spec in [["variable_cap",.000001,5*(1-exp(-1))],["variable_inductor",1.0,.005*(1-exp(-1))]]:
		var conf := Values.configure(spec[0],{"minimum":0,"value":spec[1],"step":spec[1],"initial":spec[1]},catalog)
		assert(conf.ok)
		var parts: Array=[{"id":"v","kind":"V","a":"p","b":"n","value":5.0},{"id":"r","kind":"R","a":"p","b":"x","value":1000.0}]
		parts.append_array(Models.expand(conf.entry,"dut",["x","n"],{}))
		var solver := Solver.new()
		var solved := {}
		for index in 100:solved=solver.solve(parts,[],.00001)
		assert(solved.ok)
		if spec[0]=="variable_cap":assert(close(float(solved.drop.dut),spec[2],.02))
		else:assert(close(float(solved.i.dut),spec[2],.00002))
	# Round-trip an outer package with a separately adjusted nested leaf.
	var inner := Board.empty()
	inner.parts=[{"id":"knob","type":"variable_resistor","a":"A1","b":"F1"}]
	var definitions := {"ic:inner":Board.blueprint(inner,"Inner")}
	var outer := Board.empty()
	outer.definitions=definitions
	outer.parts=[{"id":"nested","type":"ic:inner","a":"A1","b":"F1","pins":["A1","F1","A2","F2"]}]
	outer.controls={"board/nested/knob":{"setting":.8}}
	var bp := Board.blueprint(outer,"Outer")
	assert(bp.passive_controls["nested/knob"]==.8)
	definitions["ic:outer"]=bp
	assert(Custom.validate("ic:outer",definitions)=="")
	var flattened := Custom.flatten("ic:outer",definitions,"test/",["one","two","three","four"])
	assert(close(float(flattened.parts[0].value),8000.0,1e-8))
	assert(close(float(Custom.flatten("ic:outer",definitions,"test/",["one","two","three","four"],{},{"__inputs":{"test/nested/knob":{"setting":.2}}}).parts[0].value),2000.0,1e-8))
	var malformed := definitions.duplicate(true)
	malformed["ic:outer"].passive_controls["nested/knob"]=NAN
	assert(Custom.validate("ic:outer",malformed)!="")
	# Numeric inventory search must see the new fixed variants and actual owned settings.
	var owned := {"inventory":{"passive_electrolytic_10e-3":1,"variable_resistor":1},"component_instances":{"unit":{"type":"variable_resistor","root":"board/unit","component_runtime":{"board/unit":{"schema":1,"model":"adjustable_passive","setting":.25}}}}}
	var search := Query.search_owned(owned,catalog,"C","10,000 µF")
	assert(search.error=="" and search.rows.size()==1 and close(float(search.rows[0].value),.01,1e-10))
	search=Query.search_owned(owned,catalog,"R","2.5 kΩ")
	assert(search.error=="" and search.rows[0].instance_id=="unit" and close(float(search.rows[0].value),2500,1e-8))
	_check_ac()
	_check_kit()
	_check_led()
	print("ADJUSTABLE_PASSIVES PASS")
	quit()

func _check_ac() -> void:
	# Series RC, RL and resonant RLC current amplitudes versus analytical reactance.
	var frequency := 50.0
	var omega := TAU*frequency
	var dt := .00005
	var inductance := .1
	var resonant_capacitance := 1.0/(omega*omega*inductance)
	for pair in [[.00001,0.0],[0.0,.2],[resonant_capacitance,inductance]]:
		var capacitance: float=pair[0]
		var coil: float=pair[1]
		var parts: Array=[{"id":"s","kind":"V","a":"p","b":"n","value":0.0,"resistance":0.0},{"id":"r","kind":"R","a":"p","b":"x","value":100.0}]
		var node := "x"
		if capacitance>0.0:
			parts.append({"id":"c","kind":"C","a":node,"b":"y" if coil>0 else "n","value":capacitance})
			node="y"
		if coil>0.0:parts.append({"id":"l","kind":"L","a":node,"b":"n","value":coil})
		var solver := Solver.new()
		var peak := 0.0
		for step in 1600:
			parts[0].value=5.0*sin(omega*dt*step)
			var result := solver.solve(parts,[],dt)
			assert(result.ok,str(result.get("error","")))
			if step>=1200:peak=maxf(peak,absf(float(result.i.r)))
		var reactance := omega*coil-(1.0/(omega*capacitance) if capacitance>0.0 else 0.0)
		var expected := 5.0/sqrt(10000.0+reactance*reactance)
		assert(absf(peak-expected)/expected<.035,"AC analytical current mismatch")

func _check_kit() -> void:
	var profile := {"inventory":{"variable_resistor":2},"component_instances":{}}
	var before := Board.empty()
	var first := Board.empty()
	first.parts=[{"id":"a","type":"variable_resistor","a":"A1","b":"F1"},{"id":"b","type":"variable_resistor","a":"A2","b":"F2"}]
	first.controls={"board/a":{"setting":.2},"board/b":{"setting":.8}}
	var saved := Persistent.sync_kit_adjustables(profile,before,first)
	assert(saved.ok,str(saved))
	var removed := Persistent.sync_kit_adjustables(profile,saved.board,before)
	assert(removed.ok)
	var restore := Board.empty()
	restore.parts=[{"id":"c","type":"variable_resistor","a":"A3","b":"F3"}]
	restore.instance_ids={"c":saved.board.instance_ids.a}
	var placed := Persistent.sync_kit_adjustables(profile,before,restore)
	assert(placed.ok and close(float(Board.expand(placed.board).parts[0].value),2000,1e-8))
	assert(Board.used_catalog(first).size()==1 and Board.used_catalog(first).has("variable_resistor"))

func _check_led() -> void:
	var solver := Solver.new()
	var model := Catalog.simulation_entry("variable_resistor")
	var led := Catalog.simulation_entry("led")
	var parts: Array=[{"id":"s","kind":"V","a":"p","b":"n","value":5.0,"resistance":0.0}]
	parts.append_array(Models.expand(led,"led",["x","n"],{}))
	for resistance in [100.0,330.0,1000.0,5000.0]:
		var circuit := parts.duplicate(true)
		circuit.append_array(Models.expand(model,"knob",["p","x"],{"setting":Passive.setting(model,resistance)}))
		var solved := solver.solve(circuit,[],.0001)
		assert(solved.ok,str(solved))
		assert(close(absf(float(solved.i.knob)),3.2/(resistance+10.0),.00001))
