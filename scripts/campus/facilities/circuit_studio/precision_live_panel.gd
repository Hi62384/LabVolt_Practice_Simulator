extends Window
## A view of the host's running invention. Clients send physical input requests;
## they never run a competing electrical or mechanical simulation here.
const Units=preload("res://scripts/campus/facilities/circuit_studio/precision_units.gd")
const View=preload("res://scripts/campus/facilities/circuit_studio/precision_viewport.gd")
const Inputs=preload("res://scripts/campus/facilities/circuit_studio/precision_input_controls.gd")
const ThemeFactory=preload("res://scripts/ui/design_system/theme.gd")
var game: Node
var key: String
var viewport: Control
var measurements: Label
var held: Dictionary={}
var clock:=0.0
var selected:=""
var closing:=false

func _world() -> Node:
	if not is_instance_valid(game) or game.is_queued_for_deletion():return null
	var world: Variant=game.get("invention_world")
	return world if is_instance_valid(world) and not world.is_queued_for_deletion() else null

func open_invention(owner_game: Node,invention_key: String) -> void:
	game=owner_game;key=invention_key
	var world:=_world()
	if world==null:queue_free();return
	var item: Dictionary=world.placed.get(key,{})
	if item.is_empty():queue_free();return
	title="Live invention";size=Vector2i(1000,680);min_size=Vector2i(760,500);theme=_compact_theme()
	close_requested.connect(_close)
	game.release_mouse()
	var panel:=PanelContainer.new();panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(panel)
	var column:=VBoxContainer.new();panel.add_child(column)
	var header:=HBoxContainer.new();column.add_child(header)
	var title_label:=Label.new();title_label.text=str(item.name);title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;header.add_child(title_label)
	var owns:=int(item.owner)==multiplayer.get_unique_id()
	if owns:
		var retrieve:=Button.new();retrieve.text="Retrieve";header.add_child(retrieve)
		retrieve.pressed.connect(func():
			_release()
			var current:=_world()
			if current!=null:current.retrieve_precision(key)
			_close())
	var close_button:=Button.new();close_button.text="Close";header.add_child(close_button);close_button.pressed.connect(_close)
	var split:=HSplitContainer.new();split.size_flags_vertical=Control.SIZE_EXPAND_FILL;column.add_child(split)
	viewport=View.new();viewport.blueprint=item.precision.duplicate(true);viewport.workspace="simulate";viewport.inspection_only=false;viewport.custom_minimum_size=Vector2(460,400);viewport.size_flags_horizontal=Control.SIZE_EXPAND_FILL;split.add_child(viewport)
	viewport.selection_changed.connect(func(ids):selected=str(ids[0]) if not ids.is_empty() else "")
	viewport.input_requested.connect(_submit)
	var scroll:=ScrollContainer.new();scroll.custom_minimum_size.x=260;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;split.add_child(scroll)
	var controls:=VBoxContainer.new();controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(controls)
	measurements=Label.new();measurements.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;controls.add_child(measurements)
	var label:=Label.new();label.text="Physical inputs" if owns else "The owner operates this invention.";controls.add_child(label)
	if owns:
		var inputs: Dictionary=item.get("precision_motion",{}).get("inputs",item.get("precision_inputs",{}))
		for id in inputs:
			var record: Dictionary=inputs[id]
			var heading:=Label.new();heading.text=str(record.get("name",id));heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;controls.add_child(heading)
			Inputs.build(controls,id,record.get("schema",record),record,_submit)
		for part in item.precision.parts:
			if part.type not in ["hinge","shaft","spur_gear","helical_gear","bevel_gear","face_gear","worm","worm_wheel","internal_gear","rotor","generator","coil","crankshaft","pulley","sprocket","fluid_turbine"]:continue
			var heading:=Label.new();heading.text=str(part.name);heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;controls.add_child(heading)
			Inputs.rotary(controls,part.id,_submit)
	popup_centered()
	_refresh()

func _submit(id: String,values: Dictionary) -> void:
	var world:=_world()
	if closing or world==null or not world.placed.has(key) or int(world.placed[key].owner)!=multiplayer.get_unique_id():return
	var command:=values.duplicate(true)
	if command.has("device_path"):
		if not command.device_path is String or command.device_path.is_empty():return
		id+="/"+str(command.device_path);command.erase("device_path")
	if id.length()>512:return
	# A physical gesture uses the current host revision. Surface acknowledgments
	# still serialize its local events, while lease refresh never replays an old
	# revision or collides with a different control on the same custom PCB.
	command.erase("revision")
	world.request_precision_input(key,id,command)
	var inputs: Dictionary=world.placed[key].get("precision_motion",{}).get("inputs",world.placed[key].get("precision_inputs",{}))
	var kind:=str(inputs.get(id,{}).get("kind",""))
	var token:=id+":"+(str(command.get("key","")) if kind=="io_keypad" else "")
	if command.get("op","")=="release":
		for previous in held.keys():
			if str(held[previous].id)==id:held.erase(previous)
	elif command.has("grab_target") or command.get("pressed",false)==true or (command.has("torque") and float(command.torque)!=0.0) or (kind=="io_joystick" and command.get("op","")=="move"):
		held[token]={"id":id,"values":command}
	else:held.erase(token)

func _release() -> void:
	var releasing:=held.values().duplicate(true)
	held.clear()
	var world:=_world()
	if world==null or not world.placed.has(key):return
	var inputs: Dictionary=world.placed[key].get("precision_motion",{}).get("inputs",{})
	for hold in releasing:
		var release: Dictionary=hold["values"].duplicate(true)
		if release.has("grab_target"):release={"grab_release":true}
		elif release.has("torque"):release.torque=0.0
		elif release.get("op","") in ["touch","press"] or str(inputs.get(hold.id,{}).get("kind",""))=="io_joystick":release={"op":"release"}
		else:release.pressed=false
		release.erase("revision")
		world.request_precision_input(key,hold.id,release)

func _process(delta: float) -> void:
	if closing:return
	var world:=_world()
	if world==null:_close();return
	clock+=delta
	if clock>=.2:
		clock=0.0
		for hold in held.values():world.request_precision_input(key,hold.id,hold["values"])
	_refresh()

func _refresh() -> void:
	if closing:return
	var world:=_world()
	if world==null or not world.placed.has(key):_close();return
	var item: Dictionary=world.placed[key]
	var state: Dictionary=item.get("precision_motion",{})
	var visible: Array=item.precision.parts.duplicate(true)
	var geometry: Dictionary=state.get("fracture_geometry",{})
	var present: Dictionary={}
	for index in visible.size():
		var id: String=visible[index].id
		present[id]=true
		if geometry.has(id):visible[index]=geometry[id].duplicate(true)
	for id in geometry:
		if not present.has(id):visible.append(geometry[id].duplicate(true))
	for part in visible:
		var pose: Array=state.get("poses",{}).get(part.id,[])
		if pose.size()==2:part.position=pose[0];part.rotation=pose[1]
		var reading: Dictionary=state.get("measurements",{}).get(part.id,{})
		if part.type=="servo":part.actuator_angle=float(reading.get("angle",0.0))-deg_to_rad(float(part.parameters.initial_angle))
		elif part.type in ["solenoid","piston","hydraulic_cylinder","pneumatic_cylinder"]:part.actuator_displacement=float(reading.get("displacement",0.0))
		var deformation: Dictionary=state.get("measurements",{}).get(part.id,{}).get("deformation",{})
		if not deformation.is_empty():part.deformation=deformation
	viewport.set_simulation({"parts":visible,"measurements":state.get("measurements",{}),"inputs":state.get("inputs",{}),"wire_points":state.get("wire_points",{}),"wire_measurements":state.get("wire_measurements",{}),"liquid_particles":state.get("liquid_particles",{})})
	var text:="Host simulation · %.3f s\n"%float(state.get("time",0.0))
	var reading: Dictionary=state.get("measurements",{}).get(selected,{})
	if reading.is_empty():text+="Select a component to inspect its measurements."
	else:
		for field in ["voltage","current","power","rpm","torque","available_torque","transmitted_torque","mechanical_input_power","mechanical_output_power","mesh_loss_power","friction_loss_power","train_loss_power","angle_degrees","displacement","force","magnetic_force","external_field","stress_pa","strain","deflection","fluid_pressure","fluid_temperature","fluid_flow","fuel_mass","fluid_force","link_force"]:
			if reading.has(field):text+="%s: %s\n"%[field.capitalize(),Units.quantity(float(reading[field]),{"voltage":"V","current":"A","power":"W","rpm":"rpm","torque":"N·m","available_torque":"N·m","transmitted_torque":"N·m","mechanical_input_power":"W","mechanical_output_power":"W","mesh_loss_power":"W","friction_loss_power":"W","train_loss_power":"W","fluid_pressure":"Pa","fluid_temperature":"K","fluid_flow":"m³/s","fuel_mass":"kg","fluid_force":"N","link_force":"N","angle_degrees":"°","displacement":"m","force":"N","magnetic_force":"N","external_field":"T","stress_pa":"Pa","strain":"","deflection":"m"}[field])]
		if reading.get("stalled",false):text+="Drive stalled\n"
		if reading.has("flex_drive_status"):text+="Flexible drive: "+str(reading.flex_drive_status)+"\n"
		if reading.get("link_broken",false):text+="Flexible link failed\n"
		if reading.has("path_efficiency"):text+="Path efficiency: %.1f%%\n"%(float(reading.path_efficiency)*100.0)
	for warning in state.get("warnings",[]):text+="\n"+str(warning)
	measurements.text=text

func _close() -> void:
	if closing:return
	closing=true
	_release()
	set_process(false)
	hide()
	if is_instance_valid(game) and not game.is_queued_for_deletion() and game.front.in_game:game.capture()
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:_close()

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE:_release()

func _compact_theme() -> Theme:
	var result:=ThemeFactory.create()
	result.default_font_size=13
	for type in ["Label","Button","CheckButton","CheckBox","OptionButton","SpinBox","LineEdit"]:result.set_font_size("font_size",type,13)
	for type in ["HBoxContainer","VBoxContainer"]:result.set_constant("separation",type,6)
	for type in ["Button","OptionButton","CheckButton"]:
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var box: StyleBox=result.get_stylebox(state,type).duplicate()
			box.content_margin_left=8;box.content_margin_right=8;box.content_margin_top=5;box.content_margin_bottom=5
			result.set_stylebox(state,type,box)
	return result
