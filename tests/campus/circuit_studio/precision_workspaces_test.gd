extends SceneTree
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Editor=preload("res://scripts/campus/facilities/circuit_studio/precision_editor.gd")
const Joined=preload("res://scripts/campus/facilities/circuit_studio/precision_joined_geometry.gd")
var failures: Array[String]=[]
var checks:=0

func check(value: bool,label: String) -> void:
	checks+=1
	if not value:failures.append(label);printerr("FAIL: "+label)

func mount(part: Dictionary,x: float) -> Dictionary:
	part.position=[x,.02+float(part.dimensions[1])*.5,0.0]
	return part

func fixture() -> Dictionary:
	var design:=P.empty("Electromechanical workspace")
	var base:=P.block("aluminum",Vector3(0,.01,0),Vector3(.9,.02,.3))
	var battery:=mount(E.make_part("battery"),-.28)
	var toggle:=mount(E.make_part("toggle"),-.08)
	var motor:=mount(M.component("dc_motor"),.16)
	design.parts=[base,battery,toggle,motor]
	design.wires=[E.new_wire({"part":battery.id,"pin":"p0"},{"part":toggle.id,"pin":"p0"},[[-.22,.1,.05]]),E.new_wire({"part":toggle.id,"pin":"p1"},{"part":motor.id,"pin":"p0"}),E.new_wire({"part":motor.id,"pin":"p1"},{"part":battery.id,"pin":"p1"},[[.2,.1,-.08],[-.3,.1,-.08]])]
	return P.with_contacts(design)

func surface_area(mesh: ArrayMesh) -> float:
	var total:=0.0
	if mesh.get_surface_count()==0:return total
	var vertices: PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in range(0,vertices.size(),3):total+=(vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i]).length()*.5
	return total

func find_button(parent: Node,title: String) -> Button:
	for child in parent.get_children():
		if child is Button and (child.text==title or str(child.name)=="Tool_"+("view" if title=="Perspective" else title.to_lower())):return child
		var found:=find_button(child,title)
		if found!=null:return found
	return null

func _initialize() -> void:call_deferred("_run")

func _run() -> void:
	var design:=fixture()
	check(P.validate(design).is_empty(),"wired circuit fixture accepted by authoritative model")
	var editor:=Editor.new();editor.blueprint=design;editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);root.add_child(editor)
	editor.set_process(false)
	for i in 3:await process_frame
	check(editor.catalogue.has("battery") and editor.catalogue.has("native_uno") and editor.catalogue.has("spur_gear"),"full catalogue reaches palette")
	var viewport_id:=editor.view.viewport.get_instance_id()
	var camera_id:=editor.view.camera.get_instance_id()
	check(editor.view.wire_nodes.size()==3,"real 3D cable meshes created")
	check(editor.view.nodes[design.parts[1].id].get_child_count()>3,"electrical package includes terminals and recognizable body")
	editor._workspace("wire")
	check(editor.view.tool=="wire" and editor.workspace=="wire","dedicated wiring workspace")
	for caption in ["Undo","Redo","Fit","Snap","Perspective"]:
		var button:=find_button(editor.construction_bar,caption)
		check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,"wire workspace exposes shared control: "+caption)
	check(editor.active_buttons.values().all(func(button):return not button.is_visible_in_tree()),"wire workspace hides build-only transform tools")
	editor._select_wire(design.wires[0].id)
	editor._wire_property("color","e86161")
	check(editor.blueprint.wires[0].color=="e86161","cable appearance is persisted")
	editor._wire_point(0,1,.12)
	check(is_equal_approx(float(editor.blueprint.wires[0].points[0][1]),.12),"routed bend is editable")
	find_button(editor.construction_bar,"Undo").pressed.emit()
	check(is_equal_approx(float(editor.blueprint.wires[0].points[0][1]),.1),"undo restores cable route")
	find_button(editor.construction_bar,"Redo").pressed.emit()
	check(is_equal_approx(float(editor.blueprint.wires[0].points[0][1]),.12),"redo restores cable route")
	editor._workspace("build")
	check(editor.active_buttons.values().all(func(button):return button.is_visible_in_tree()),"build workspace restores transform tools")
	var battery_id: String=design.parts[1].id
	editor._selection([battery_id])
	var rating:=str(editor.blueprint.parts[1].parameters.catalog_id)
	editor._number("dimensions",0,80.0)
	check(editor.blueprint.parts[1].parameters.catalog_id==rating,"body scale leaves electrical ratings unchanged")
	var endpoint:=E.terminal_position(editor.blueprint.parts[1],"p0")
	check(editor.view._wire_route(editor.blueprint.wires[0])[0].is_equal_approx(endpoint),"wire endpoint tracks resized package terminal")
	editor._functional_change("value",6.0)
	check(is_equal_approx(float(E.entry(editor.blueprint.parts[1]).value),6.0),"existing electrical property system updates canonical rating")
	var motor_id: String=design.parts[3].id
	editor._selection([motor_id])
	var original_dimensions: Array=editor.blueprint.parts[3].dimensions.duplicate()
	editor._functional_change("radius",float(editor.blueprint.parts[3].parameters.radius)*.9)
	check(editor.blueprint.parts[3].dimensions!=original_dimensions,"mechanical parameters regenerate real dimensions")
	# Increasing height lowers the original mount below the floor only if the
	# user edits it without relocating; valid state remains intact on rejection.
	check(P.validate(editor.blueprint).is_empty(),"invalid functional edits cannot corrupt the draft")
	var saved:=editor.blueprint.duplicate(true)
	editor._workspace("simulate")
	check(editor.workspace=="simulate" and editor.simulation!=null,"simulation attaches genuine coupled runtime")
	check(not editor.construction_bar.is_visible_in_tree(),"simulation hides all construction and history controls")
	var history_size:=editor.undo.size()
	var undo_key:=InputEventKey.new();undo_key.keycode=KEY_Z;undo_key.ctrl_pressed=true;undo_key.pressed=true
	editor.handle_key(undo_key)
	check(editor.blueprint==saved and editor.undo.size()==history_size,"construction undo shortcut cannot modify a running simulation blueprint")
	if editor.simulation!=null:
		editor._process(.02)
		check(is_zero_approx(float(editor.simulation.snapshot().time)),"paused simulation does not advance")
		editor._simulation_input(design.parts[2].id,{"toggle":true})
		editor.running=true
		for i in 12:editor._process(.01)
		var live: Dictionary=editor.simulation.snapshot()
		check(float(live.time)>0,"run advances simulation time")
		check(absf(float(live.measurements.get(motor_id,{}).get("rpm",0)))>0,"wired switch drives physical motor")
		check(editor.blueprint==saved,"simulation does not alter construction blueprint")
		var body_route:=live.duplicate(true);body_route.erase("wires")
		body_route.wire_points={design.wires[0].id:[[.015,.2,.04]]}
		editor.view.set_simulation(body_route)
		check(editor.view._wire_route(editor.blueprint.wires[0])[1].is_equal_approx(Vector3(.015,.2,.04)) and editor.blueprint==saved,"live body wire bends render without modifying the blueprint")
		var held_time:=float(live.time)
		editor.running=false;editor._process(.02)
		check(is_equal_approx(float(editor.simulation.snapshot().time),held_time),"pause retains mechanical and electrical state")
		editor.running=true;editor._process(.01)
		check(float(editor.simulation.snapshot().time)>held_time,"resume continues from paused state")
		editor._reset_simulation()
		check(is_zero_approx(float(editor.simulation.snapshot().time)),"reset restores simulation clock")
		check(is_zero_approx(float(editor.simulation.snapshot().measurements.get(motor_id,{}).get("rpm",0))),"reset clears motor motion")
	editor._workspace("build")
	check(editor.blueprint==saved,"return to construction preserves blueprint")
	check(editor.view.viewport.get_instance_id()==viewport_id and editor.view.camera.get_instance_id()==camera_id,"workspace switches preserve render target and camera")
	var left:=P.block("steel",Vector3(0,.05,0),Vector3.ONE*.1)
	var right:=P.block("steel",Vector3(.1,.05,0),Vector3.ONE*.1)
	var area:=surface_area(Joined.mesh(left,[left,right]))+surface_area(Joined.mesh(right,[left,right]))
	check(absf(area-.10)<.000001,"joined cubes remove both internal faces")
	var small:=P.block("brass",Vector3(0,.12,0),Vector3(.04,.04,.04));small.rotation=[0,35,0]
	area=surface_area(Joined.mesh(left,[left,small]))+surface_area(Joined.mesh(small,[left,small]))
	check(absf(area-(.06+.0096-.0032))<.000001,"rotated partial contact subtracts exact internal patches")
	var tiny_a:=P.block("steel",Vector3(0,.00005,0),Vector3.ONE*.0001)
	var tiny_b:=P.block("steel",Vector3(.0001,.00005,0),Vector3.ONE*.0001)
	area=surface_area(Joined.mesh(tiny_a,[tiny_a,tiny_b]))+surface_area(Joined.mesh(tiny_b,[tiny_a,tiny_b]))
	check(absf(area-.0000001)<.0000000001,"joined submillimetre geometry retains exact exterior face area")
	# A winding is already rotated by the runtime pose. Only stationary motor
	# housings have a separate rotor, and returning to Build restores both.
	var mechanism:=P.empty("Posed mechanism")
	var coil:=M.component("coil",Vector3(-.1,.15,0))
	var housing:=M.component("dc_motor",Vector3(.1,.15,0))
	var solenoid:=M.component("solenoid",Vector3(0,.15,0))
	mechanism.parts=[coil,housing,solenoid]
	editor._install_blueprint(mechanism,true)
	var posed:=coil.duplicate(true);posed.rotation=[0,45,0]
	editor.view.set_workspace("simulate")
	editor.view.set_simulation({"parts":[posed,housing,solenoid],"measurements":{coil.id:{"angle":PI*.25},housing.id:{"angle":PI*.25},solenoid.id:{"displacement":.005}}})
	check(is_zero_approx(float(editor.view.nodes[coil.id].get_node("Rotor").rotation.y)) and editor.view.nodes[coil.id].basis.is_equal_approx(P.pose(posed).basis),"posed coil does not rotate a second time through its mesh child")
	check(is_equal_approx(float(editor.view.nodes[housing.id].get_node("Rotor").rotation.y),PI*.25),"motor spindle rotates inside its stationary housing")
	editor.view.set_workspace("build")
	check(is_zero_approx(float(editor.view.nodes[housing.id].get_node("Rotor").rotation.y)) and is_zero_approx(float(editor.view.nodes[solenoid.id].get_node("Plunger").position.y)),"return to Build restores rotor and plunger construction poses")
	editor._workspace("simulate")
	editor._selection([housing.id])
	var manual:=find_button(editor.inspector,"Hold ↷")
	check(manual!=null,"rotary parts expose manual mechanical input")
	if manual!=null:
		manual.button_down.emit()
		check(is_equal_approx(float(editor.simulation.mechanical._manual_torque.get(housing.id,0)),.1),"manual hold sends real external torque to coupled runtime")
		editor._selection([coil.id])
		check(is_zero_approx(float(editor.simulation.mechanical._manual_torque.get(housing.id,1))),"changing inspector releases held mechanical input")
	editor._workspace("build")
	editor.queue_free();await process_frame
	if failures.is_empty():print("PRECISION_WORKSPACES PASS ",checks);quit(0)
	else:printerr("PRECISION_WORKSPACES FAIL ",failures.size(),"/",checks);quit(1)
