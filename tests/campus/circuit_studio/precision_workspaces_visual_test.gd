extends SceneTree
## Actual native-window input dispatch and rendered evidence for all workspaces.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Editor=preload("res://scripts/campus/facilities/circuit_studio/precision_editor.gd")
const ThemeFactory=preload("res://scripts/ui/design_system/theme.gd")
const Board=preload("res://scripts/breadboard_model.gd")
var failures: Array[String]=[]
var editor: Control

func _initialize() -> void:call_deferred("_run")

func check(value: bool,label: String) -> void:
	if not value:failures.append(label);printerr("FAIL: "+label)

func click(at: Vector2,down: bool,button: MouseButton=MOUSE_BUTTON_LEFT,double: bool=false) -> void:
	var event:=InputEventMouseButton.new();event.button_index=button;event.pressed=down;event.position=at;event.global_position=at;event.double_click=double;root.push_input(event,true)

func motion(at: Vector2,relative: Vector2) -> void:
	var event:=InputEventMouseMotion.new();event.position=at;event.global_position=at;event.relative=relative;event.button_mask=MOUSE_BUTTON_MASK_LEFT;root.push_input(event,true)

func press(button: Button) -> void:
	var at:=button.get_global_rect().get_center();click(at,true);click(at,false)

func action(parent: Node,title: String) -> Button:
	for node in parent.get_children():
		if node is Button and (node.text==title or str(node.name)=="Tool_"+title.to_lower()):return node
		var found:=action(node,title)
		if found!=null:return found
	return null

func capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var output:=OS.get_environment("LABVOLT_PRECISION_VISUAL_DIR")
	if output.is_empty():output=ProjectSettings.globalize_path("user://precision-visual")
	DirAccess.make_dir_recursive_absolute(output)
	var image:=root.get_texture().get_image()
	check(image!=null and not image.is_empty(),"rendered frame "+name)
	if image!=null:check(image.save_png(output.path_join(name+".png"))==OK,"saved frame "+name)

func mount(part: Dictionary,at: Vector2) -> Dictionary:
	part.position=[at.x,.02+float(part.dimensions[1])*.5,at.y];return part

func _run() -> void:
	if DisplayServer.get_name()=="headless":printerr("Native rendering required");quit(1);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	var design:=P.empty("Wired motor and precision gearbox")
	var base:=P.block("aluminum",Vector3(0,.01,0),Vector3(.8,.02,.4))
	var battery:=mount(E.make_part("battery"),Vector2(-.28,.07))
	var toggle:=mount(E.make_part("toggle"),Vector2(-.09,.07))
	var motor:=mount(M.component("dc_motor"),Vector2(.1,.07))
	var drive:=mount(M.component("spur_gear"),Vector2(-.15,-.12))
	drive.parameters.teeth=12;drive=M.normalize(drive)
	drive.position[1]=.02+float(drive.dimensions[1])*.5
	var driven:=M.component("spur_gear");driven.parameters.teeth=24;driven=M.normalize(driven)
	driven=M.snap_to(driven,drive);driven.position[1]=drive.position[1]
	var hinge:=mount(M.component("hinge"),Vector2(.28,-.1))
	design.parts=[base,battery,toggle,motor,drive,driven,hinge]
	design.wires=[E.new_wire({"part":toggle.id,"pin":"p1"},{"part":motor.id,"pin":"p0"}),E.new_wire({"part":motor.id,"pin":"p1"},{"part":battery.id,"pin":"p1"},[[.2,.09,.16],[-.3,.09,.16]])]
	design=P.with_contacts(design)
	check(P.validate(design).is_empty(),"native fixture validates")
	editor=Editor.new();editor.theme=ThemeFactory.create();editor.blueprint=design;editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);root.add_child(editor)
	for i in 5:await process_frame
	var viewport_id: int=editor.view.viewport.get_instance_id()
	editor.view.fit_view()
	var at: Vector2=editor.view.get_global_rect().position+editor.view.camera.unproject_position(P.center(driven)+Vector3(0,float(driven.dimensions[1])*.5,0))
	click(at,true);click(at,false)
	await process_frame
	check(driven.id in editor.selection,"native pointer selects front exposed gear")
	await capture("electromechanical-build-1280")
	press(editor.workspace_buttons.wire)
	await process_frame
	var start: Vector2=editor.view.get_global_rect().position+editor.view.camera.unproject_position(E.terminal_position(battery,"p0"))
	var finish: Vector2=editor.view.get_global_rect().position+editor.view.camera.unproject_position(E.terminal_position(toggle,"p0"))
	click(start,true);click(start,false);click(finish,true);click(finish,false)
	await process_frame
	check(editor.blueprint.get("wires",[]).size()==3,"native terminal clicks create a real electrical cable")
	var original_bend_count:=0
	for wire in editor.blueprint.wires:original_bend_count+=wire.points.size()
	var midpoint:=E.terminal_position(battery,"p0").lerp(E.terminal_position(toggle,"p0"),.5)
	at=editor.view.get_global_rect().position+editor.view.camera.unproject_position(midpoint)
	click(at,true,MOUSE_BUTTON_LEFT,true);click(at,false)
	await process_frame
	var bend_count:=0
	var wire_index:=-1
	for i in editor.blueprint.wires.size():
		bend_count+=editor.blueprint.wires[i].points.size()
		if editor.blueprint.wires[i].id==editor.selected_wire:wire_index=i
	check(bend_count==original_bend_count+1,"native double click inserts cable route bend")
	if wire_index>=0 and not editor.blueprint.wires[wire_index].points.is_empty():
		var before: Dictionary=editor.blueprint.duplicate(true)
		var history_before: int=editor.undo.size()
		at=editor.view.get_global_rect().position+editor.view.camera.unproject_position(P.vector(before.wires[wire_index].points[0]))
		click(at,true)
		motion(at+Vector2(0,-14),Vector2(0,-14))
		motion(at+Vector2(0,-28),Vector2(0,-14))
		check(editor.blueprint==before and editor.undo.size()==history_before,"native bend drag preview leaves saved state and history untouched")
		click(at+Vector2(0,-28),false)
		await process_frame
		var after: Dictionary=editor.blueprint.duplicate(true)
		var expected:=before.duplicate(true)
		expected.wires[wire_index].points=after.wires[wire_index].points.duplicate(true)
		check(after!=before and after==expected,"native bend drag changes only the route, not terminals or other components")
		check(editor.undo.size()==history_before+1,"native multi-motion bend drag commits exactly one history entry")
		var undo_button:=action(editor.construction_bar,"Undo")
		var redo_button:=action(editor.construction_bar,"Redo")
		check(is_instance_valid(undo_button) and undo_button.is_visible_in_tree() and not undo_button.disabled,"native undo button is available in Wire")
		check(is_instance_valid(redo_button) and redo_button.is_visible_in_tree() and not redo_button.disabled,"native redo button is available in Wire")
		if is_instance_valid(undo_button) and is_instance_valid(redo_button):
			press(undo_button)
			await process_frame
			check(editor.blueprint==before and editor.undo.size()==history_before,"native undo restores whole bend drag transaction")
			press(redo_button)
			await process_frame
			check(editor.blueprint==after and editor.undo.size()==history_before+1,"native redo restores whole bend drag transaction")
			press(undo_button)
			await process_frame
			check(editor.blueprint==before,"native second undo restores original route again")
	else:check(false,"native inserted bend remains selected and available for dragging")
	await capture("electromechanical-wire-1280")
	for resolution in [Vector2i(1024,720),Vector2i(1600,900)]:
		root.size=resolution
		for i in 5:await process_frame
		check(editor.get_global_rect().end.x<=root.size.x+1,"editor fits native width "+str(resolution.x))
		check(editor.get_global_rect().end.y<=root.size.y+1,"editor fits native height "+str(resolution.y))
		await capture("electromechanical-wire-"+str(resolution.x))
	root.size=Vector2i(1280,800)
	for i in 3:await process_frame
	press(editor.workspace_buttons.simulate)
	await process_frame
	check(editor.workspace=="simulate","native workspace button enters simulation")
	at=editor.view.get_global_rect().position+editor.view.camera.unproject_position(P.center(toggle))
	click(at,true);click(at,false)
	press(action(editor.simulation_bar,"▶ Run"))
	for i in 30:await process_frame
	check(float(editor.last_snapshot.get("time",0))>0,"native run advances real clock")
	at=editor.view.get_global_rect().position+editor.view.camera.unproject_position(P.center(motor))
	click(at,true);click(at,false)
	await process_frame
	check(absf(float(editor.last_snapshot.get("measurements",{}).get(motor.id,{}).get("rpm",0)))>0,"native switch powers physical motor")
	press(action(editor.simulation_bar,"Ⅱ Pause"))
	var time: float=float(editor.simulation.snapshot().time)
	for i in 3:await process_frame
	check(is_equal_approx(time,float(editor.simulation.snapshot().time)),"native pause freezes state")
	var manual:=action(editor.inspector,"Hold ↷")
	check(manual!=null,"native selected motor exposes manual torque control")
	if manual!=null:
		at=manual.get_global_rect().get_center()
		click(at,true)
		check(is_equal_approx(float(editor.simulation.mechanical._manual_torque.get(motor.id,0)),.1),"native hold applies real manual torque")
		click(at,false)
		check(is_zero_approx(float(editor.simulation.mechanical._manual_torque.get(motor.id,1))),"native release removes manual torque")
	press(action(editor.simulation_bar,"◉ Probe"))
	for pin in ["p0","p1"]:
		at=editor.view.get_global_rect().position+editor.view.camera.unproject_position(E.terminal_position(battery,pin))
		click(at,true);click(at,false)
	await process_frame
	check(editor.probe_points.size()==2 and "V" in editor.probe_label.text,"native terminal probes show solved voltage difference")
	await capture("electromechanical-simulate-1280")
	press(action(editor.simulation_bar,"↺ Reset"))
	await process_frame
	check(is_zero_approx(float(editor.simulation.snapshot().time)),"native reset restores clock")
	press(editor.workspace_buttons.build)
	await process_frame
	check(editor.view.viewport.get_instance_id()==viewport_id,"native workspace transitions keep persistent render target")
	for example in ["gearbox","servo","custom_motor","rolling_vehicle"]:
		var example_design:=preload("res://scripts/campus/facilities/circuit_studio/precision_examples.gd").make(example)
		check(P.validate(example_design).is_empty(),"editable example "+example+" validates")
		editor._install_blueprint(example_design,true)
		editor.view.fit_view()
		for i in 3:await process_frame
		await capture("electromechanical-example-"+example)
		if example=="rolling_vehicle":await _rolling_vehicle(example_design)
	await _nested_inputs()
	if failures.is_empty():print("PRECISION_WORKSPACES_VISUAL PASS");quit(0)
	else:printerr("PRECISION_WORKSPACES_VISUAL FAIL ",failures);quit(1)

func _rolling_vehicle(design: Dictionary) -> void:
	press(editor.workspace_buttons.simulate)
	for i in 3:await process_frame
	check(editor.simulation!=null,"rolling chassis opens coupled simulation")
	if editor.simulation==null:return
	for part in design.parts:
		if part.get("parameters",{}).get("catalog_id","")=="toggle":editor._simulation_input(part.id,{"toggle":true})
	press(action(editor.simulation_bar,"▶ Run"))
	for i in 45:await process_frame
	press(action(editor.simulation_bar,"Ⅱ Pause"))
	for i in 3:await process_frame
	var live: Dictionary=editor.simulation.snapshot()
	var original:=P.center(design.parts[0])
	var moved:=P.center(live.parts[0])
	check(Vector2(moved.x-original.x,moved.z-original.z).length()>.0001,"rendered rolling chassis translates through actual ground traction")
	check(live.get("wire_points",{}).get(design.wires[0].id,[])!=design.wires[0].points,"rolling chassis transforms its cable route with the body")
	check(editor.view._wire_route(design.wires[0])[1].is_equal_approx(P.vector(live.wire_points[design.wires[0].id][0])) and editor.blueprint==design,"rendered cable bend follows live body and preserves blueprint")
	editor.view.fit_view()
	await capture("electromechanical-rolling-vehicle-running")
	press(editor.workspace_buttons.build)
	for i in 2:await process_frame

func _nested_inputs() -> void:
	var source:=Board.empty()
	source.parts=[{"id":"lamp","type":"led","a":"A1","b":"A2"},{"id":"load","type":"r1000","a":"A2","b":"F1"},{"id":"switch","type":"toggle","a":"A1","b":"A3"},{"id":"push","type":"button","a":"A1","b":"A4"},{"id":"keypad","type":"io_keypad","a":"A6","b":"F6","pins":["A6","F6","A7","F7","A8","F8","A9"]}]
	var bp:=Board.blueprint(source,"Mounted live controls")
	bp.package="PCB";bp.footprint={"width":20,"height":16,"color":"24775b","thickness_mm":1.6};bp.layout={"rows":30,"parts":source.parts.duplicate(true),"wires":[]}
	bp.width_intervals=19;bp.length_positions=16;bp.orientation_turns=0
	bp.surface_layout={"lamp":{"x":2,"y":2,"turns":0},"load":{"x":5,"y":2,"turns":0},"switch":{"x":2,"y":6,"turns":0},"push":{"x":5,"y":6,"turns":0},"keypad":{"x":11,"y":2,"turns":0}}
	bp.pins=[{"id":"supply","name":"V+","node":"L1","position":{"x":0,"y":0}},{"id":"return","name":"GND","node":"R1","position":{"x":19,"y":15}}]
	var design:=P.empty("Live custom PCB controls")
	design.definitions={"ic:native_surface_fixture":bp}
	var pcb:=mount(E.make_part("ic:native_surface_fixture",Vector3.ZERO,design.definitions),Vector2(.035,0))
	var battery:=mount(E.make_part("battery"),Vector2(-.07,0))
	design.parts=[P.block("aluminum",Vector3(0,.01,0),Vector3(.24,.02,.16)),battery,pcb]
	design.wires=[E.new_wire({"part":battery.id,"pin":"p0"},{"part":pcb.id,"pin":"p0"}),E.new_wire({"part":pcb.id,"pin":"p1"},{"part":battery.id,"pin":"p1"})]
	design=P.with_contacts(design)
	var error:=P.validate(design)
	check(error.is_empty(),"mounted PCB fixture validates: "+error)
	if not error.is_empty():return
	editor._install_blueprint(design,true)
	editor.view.pitch=1.1;editor.view.yaw=.2;editor.view.fit_view()
	press(editor.workspace_buttons.simulate)
	for i in 3:await process_frame
	check(editor.workspace=="simulate","mounted PCB opens in simulation")
	if editor.simulation==null:return
	var mounted: Dictionary={}
	for child in editor.view.nodes[pcb.id].get_children():
		if child.has_meta("nested_id"):mounted[child.get_meta("nested_id")]=child
	check(mounted.has("switch") and mounted.has("push") and mounted.has("keypad"),"actual PCB surface exposes nested physical controls")
	if not mounted.has("keypad"):return
	var at: Vector2=editor.view.get_global_rect().position+editor.view.camera.unproject_position(mounted.switch.global_position)
	click(at,true);click(at,false)
	check(editor.simulation.snapshot().inputs.get(pcb.id+"/switch",{}).get("state",{}).get("pressed",false),"native click reaches nested PCB toggle")
	at=editor.view.get_global_rect().position+editor.view.camera.unproject_position(mounted.push.global_position)
	click(at,true)
	check(editor.simulation.snapshot().inputs.get(pcb.id+"/push",{}).get("state",{}).get("pressed",false),"native hold reaches nested PCB pushbutton")
	click(at,false)
	check(not editor.simulation.snapshot().inputs.get(pcb.id+"/push",{}).get("state",{}).get("pressed",true),"native release preserves nested pushbutton identity")
	var surface: Node3D=mounted.keypad.get_node("LiveSurface")
	at=editor.view.get_global_rect().position+editor.view.camera.unproject_position(surface.global_position)
	click(at,true)
	for i in 4:await process_frame
	check(int(editor.simulation.snapshot().inputs.get(pcb.id+"/keypad",{}).get("state",{}).get("keys",0))!=0,"native ray maps nested keypad surface to real key")
	click(at,false)
	for i in 4:await process_frame
	check(int(editor.simulation.snapshot().inputs.get(pcb.id+"/keypad",{}).get("state",{}).get("keys",0))==0,"nested keypad release survives surface acknowledgement")
	press(action(editor.simulation_bar,"▶ Run"))
	for i in 6:await process_frame
	press(action(editor.simulation_bar,"Ⅱ Pause"))
	check(mounted.lamp.get_node("Lamp").material_override.emission_enabled,"mounted LED uses actual internal solved current")
	await capture("electromechanical-custom-pcb-inputs")
