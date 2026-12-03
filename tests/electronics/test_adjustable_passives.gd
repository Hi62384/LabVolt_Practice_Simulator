extends SceneTree
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Values=preload("res://scripts/electronics/component_values/values.gd")
const Passive=preload("res://scripts/electronics/component_values/adjustable_passive.gd")
const Board=preload("res://scripts/breadboard_model.gd")
const Station=preload("res://scripts/dc_station.gd")
const Models=preload("res://scripts/device_models.gd")
const Solver=preload("res://scripts/electronics_solver.gd")
const Shop=preload("res://scripts/electronics/component_values/shop_services.gd")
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
		var settings := {"minimum":0,"value":spec[1],"step":spec[2],"initial":spec[3]}
		var configured := Values.configure(id,settings,catalog)
		assert(configured.ok, str(configured))
		var model := Catalog.simulation_entry(configured.id)
		assert(model==configured.entry and Values.resolve(configured.id,catalog).ok)
		assert(Board.manual_input_type(configured.id)==id)
		assert(close(Passive.value(model,{}),float(spec[6]),float(spec[4])*1e-14))
		var quote := Shop.quote(id,settings,2,catalog,{})
		assert(quote.ok and quote.id==configured.id and quote.total==2*model.price)
		var control := {}
		for index in 100:
			var result := Passive.adjust(model,{},control,{"reverse":false})
			assert(result.ok)
			control.setting=result.setting
		assert(Passive.value(model,control)==float(spec[4]))
		for index in 100:
			control.setting=Passive.adjust(model,{},control,{"reverse":true}).setting
		assert(Passive.value(model,control)==0.0)
		var next := Passive.adjust(model,{},control,{})
		assert(close(Passive.value(model,next),float(spec[5]),float(spec[4])*1e-14))
		assert(not Passive.adjust(model,{},control,{"passive_value":-1}).ok)
		assert(not Values.configure(id,{"minimum":0,"value":spec[1],"step":0,"initial":0},catalog).ok)
		assert(not Values.configure(id,{"minimum":spec[1],"value":0,"step":1,"initial":0},catalog).ok)
		var station := Station.new()
		var board := Board.empty()
		board.parts=[{"id":"p","type":configured.id,"a":"A1","b":"F1"}]
		assert(station.apply({"op":"board","design":board})=="")
		assert(station.apply({"op":"input","id":"p","passive_value":spec[7]})=="")
		var expanded := Board.expand(station.board)
		assert(close(float(expanded.parts[0].value),float(spec[8]),maxf(1e-12,float(spec[8])*1e-10)))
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
		assert(close(float(Board.expand(restored).parts[0].value),float(spec[8]),maxf(1e-12,float(spec[8])*1e-10)))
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
	print("ADJUSTABLE_PASSIVES PASS")
	quit()
