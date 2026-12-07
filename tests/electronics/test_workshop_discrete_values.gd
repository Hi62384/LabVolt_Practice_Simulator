extends SceneTree
const Values=preload("res://scripts/electronics/component_values/values.gd")
const Choices=preload("res://scripts/electronics/component_values/selectable_values.gd")
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Board=preload("res://scripts/breadboard_model.gd")
const Maker=preload("res://scripts/electronics/circuit_workspace/maker_canvas.gd")
const Bands=preload("res://scripts/electronics/component_shop_ui/resistor_bands.gd")
const Controls=preload("res://scripts/electronics/component_values/property_control.gd")
const Fixture=preload("res://tests/electronics/discrete_control_fixture.gd")

func _initialize() -> void:call_deferred("_run")

func _click(canvas: Control, hole: String) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT;event.pressed=true;event.position=canvas.at(hole)
	canvas._gui_input(event)

func _run() -> void:
	var catalog:=Catalog.all()
	var diode: Dictionary=catalog.diode
	var vf: Dictionary=Values.fields(diode).vf
	var choices:=Choices.choices(diode,"vf",vf,.65)
	assert(choices.has(.65) and choices.any(func(value):return absf(float(value)-.7)<1e-12) and float(choices.back())<=2.0)
	assert(float(Choices.choices(diode,"ron",Values.fields(diode).ron,2.0).front())>=.001)
	var box:=VBoxContainer.new();root.add_child(box)
	var updates: Array=[]
	var slider: HSlider=Controls.add(box,diode,"vf",vf,.65,func(value: float):updates.append(value))[0]
	assert(updates.is_empty())
	Fixture.choose(slider,.7);assert(absf(float(updates.back())-.7)<1e-12)
	Fixture.choose(slider,.65);assert(absf(float(updates.back())-.65)<1e-12)
	var release_updates: Array=[]
	var drag_slider: HSlider=Controls.add(box,diode,"vf",vf,.65,func(value: float):release_updates.append(value),true)[0]
	drag_slider.drag_started.emit()
	drag_slider.value+=1
	drag_slider.value+=1
	assert(release_updates.is_empty())
	drag_slider.drag_ended.emit(true)
	assert(release_updates.size()==1)
	var r: Dictionary=catalog["r1000_t5_w25"]
	var rc:=Choices.choices(r,"value",Values.fields(r).value,1000.0)
	for nominal in [100.0,101.0,110.0,999.0,1000.0,1100.0,1110.0,9990.0,1e6]:
		assert(rc.has(nominal))
		assert(not Bands.bands(nominal,.05).is_empty())
	assert(Bands.bands(1110.0,.05).size()==5)
	assert(Bands.bands(1100.0,.05).size()==4)
	for example in [[.05,"5%"],[.01,"1%"],[.005,"0.5%"],[.1,"10%"],[.2,"20%"]]:
		var formatted:=Choices.display("resistance_tolerance",float(example[0]),"")
		assert(formatted==example[1],"Incorrect tolerance: "+formatted)
	var one:=Values.configure("r1000_t5_w25",{"value":1100.0},catalog)
	var two:=Values.configure("r2200_t5_w25",{"value":"1.1 kΩ"},catalog)
	assert(one.ok and two.ok and one.id==two.id and Values.resolve(one.id,catalog).ok,str([one,two]))
	assert(str(one.entry.name).contains("±5%"))
	# Real placement gesture creates the three branches without using a
	# single hole twice. Solve that board, then reverse only the diode.
	var canvas:=Maker.new();root.add_child(canvas)
	canvas.board=Board.empty()
	canvas.inventory_catalog=catalog
	canvas.stock_limits={};canvas.unlimited=true
	await process_frame
	canvas.zoom=1.0;canvas.pan=Vector2.ZERO
	var source:=Values.configure("battery",{"value":6.0},catalog)
	assert(source.ok)
	canvas.inventory_catalog[source.id]=source.entry
	canvas.selected_type=source.id;_click(canvas,"A1");_click(canvas,"A3")
	canvas.selected_type="r1000";_click(canvas,"B1");_click(canvas,"B2")
	canvas.selected_type="diode";_click(canvas,"C2");_click(canvas,"C3")
	assert(canvas.board.parts.size()==3,"Editor failed to place all three components: "+str(canvas.board.parts))
	assert(Board.validate(canvas.board,{},true)=="")
	assert(Board.hole_counts(canvas.board).values().all(func(count):return count==1))
	var net:=Board.expand(canvas.board)
	var solver=load("res://scripts/electronics_solver.gd").new()
	var result: Dictionary=solver.solve(net.parts,net.wires)
	var id: String="board/"+str(canvas.board.parts[2].id)
	assert(result.ok and absf(float(result.i[id])-(6.0-.65)/1003.0)<1e-5,"Forward diode circuit: "+str(result))
	var part: Dictionary=canvas.board.parts[2]
	var a: String=part.a;part.a=part.b;part.b=a
	solver.reset();net=Board.expand(canvas.board);result=solver.solve(net.parts,net.wires)
	assert(result.ok and absf(float(result.i[id]))<1e-7,"Reverse diode circuit: "+str(result))
	canvas.queue_free();box.queue_free()
	await process_frame
	print("WORKSHOP_DISCRETE_VALUES PASS");quit()
