extends SceneTree
## The guide must be accessible in the actual Circuit Maker selection inspector,
## not only from the separate component shop.
const Board=preload("res://scripts/breadboard_model.gd")
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Workspace=preload("res://scripts/electronics/circuit_workspace/workspace.gd")
const Panels=preload("res://scripts/electronics/contextual_panels/panel_host.gd")
const Guide=preload("res://scripts/electronics/component_shop_ui/guide_content.gd")
const Adapter=preload("res://scripts/electronics/circuit_workspace/host_adapter.gd")

class BuilderHost extends Node:
	var designing:=true
	var canvas: Control

func _initialize() -> void:call_deferred("_run")

func click_board(canvas: Control, point: Vector2) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT;event.position=point;event.pressed=true
	canvas._gui_input(event)
	event.pressed=false;canvas._gui_input(event)

func _run() -> void:
	var catalogue: Dictionary=Catalog.all()
	var led: Dictionary=catalogue.get("led",{})
	assert(not led.is_empty() and not Guide.lesson(led).is_empty(),
		"The advertised LED must provide meaningful component instructions")
	var board: Dictionary=Board.empty()
	board.parts=[{"id":"test_led","type":"led","a":"A1","b":"F1"}]
	assert(Board.validate(board,{},true)=="")
	var workspace:=Workspace.new()
	root.add_child(workspace)
	workspace.configure_maker(board,{},catalogue,{},true)
	var panels:=Panels.new()
	workspace.sidebar.add_child(panels)
	panels.configure(workspace,{"catalog":catalogue,"profile":{},"creative":true,"limits":{}},{})
	await process_frame
	assert(workspace.mode_buttons.size()==2 and workspace.mode_buttons.has("select") and workspace.mode_buttons.has("interact"))
	panels.picker._choose_or_configure("r1000_t5_w25","")
	var nominal:=panels.picker.find_child("Property_value",true,false) as LineEdit
	assert(nominal!=null)
	nominal.text="331 Ω"
	var choose:=panels.picker.find_child("ConfirmComponentProperties",true,false) as Button
	assert(choose!=null)
	choose.pressed.emit()
	assert(workspace.canvas.inventory_catalog.has(workspace.canvas.selected_type))
	assert(is_equal_approx(float(workspace.canvas.inventory_catalog[workspace.canvas.selected_type].value),331.0))
	var host:=BuilderHost.new();root.add_child(host);host.canvas=workspace.canvas
	var adapter:=Adapter.new();adapter.host=host
	assert(adapter.validate_property({"type":"r1000"},"value","470 Ω").ok)
	assert(adapter.validate_property({"type":"passive_resistor_10e2"},"value","331 Ω").ok)
	var changed_color: Dictionary=adapter.validate_property({"type":"led"},"color","led_blue")
	assert(changed_color.ok and changed_color.value=="led_blue")
	assert(not adapter.validate_property({"type":"led"},"color","not_a_color").ok)
	var edits: Array=[]
	panels.inspector.action_requested.connect(func(operation: String,payload: Dictionary):edits.append({"op":operation,"payload":payload}))
	panels.inspector.bind_selection({"id":"test_led","type":"led"},led,adapter.validate_property,false,true)
	var inspector_colors:=panels.inspector.find_child("LEDColor",true,false) as OptionButton
	assert(inspector_colors!=null)
	for i in inspector_colors.item_count:
		if inspector_colors.get_item_text(i)=="Blue":inspector_colors.select(i);inspector_colors.item_selected.emit(i);break
	assert(edits.size()==1 and edits[0].payload.value=="led_blue")
	panels.inspector.bind_selection({})
	panels.picker._choose_or_configure("signal_transformer","")
	var primary:=panels.picker.find_child("Property_primary_turns",true,false) as LineEdit
	var secondary:=panels.picker.find_child("Property_secondary_turns",true,false) as LineEdit
	assert(primary!=null and secondary!=null)
	primary.text="200";secondary.text="300"
	(panels.picker.find_child("ConfirmComponentProperties",true,false) as Button).pressed.emit()
	assert(workspace.canvas.inventory_catalog[workspace.canvas.selected_type].secondary_turns==300.0)
	panels.picker._choose_or_configure("led","")
	var colors:=panels.picker.find_child("LEDColor",true,false) as OptionButton
	assert(colors!=null and colors.item_count>=10)
	var cyan:=-1
	for i in colors.item_count:
		if colors.get_item_text(i)=="Cyan":cyan=i
	assert(cyan>=0)
	colors.select(cyan);colors.item_selected.emit(cyan)
	(panels.picker.find_child("ConfirmComponentProperties",true,false) as Button).pressed.emit()
	assert(workspace.canvas.inventory_catalog[workspace.canvas.selected_type].color=="4fe2e2")
	var wire_buttons: Array=panels.picker.rows.get_children().filter(func(node):return node is Button and node.get_meta("placement_type","")=="wire")
	assert(wire_buttons.size()==1)
	wire_buttons[0].pressed.emit()
	assert(panels.picker.configuring_type=="wire" and is_instance_valid(panels.picker.wire_color))
	panels.picker.wire_color.color=Color("27a3ff")
	(panels.picker.find_child("ConfirmComponentProperties",true,false) as Button).pressed.emit()
	assert(workspace.canvas.selected_type=="wire" and workspace.canvas.wire_color.is_equal_approx(Color("27a3ff")))
	var canvas: Control=workspace.canvas
	canvas.zoom=1.0;canvas.pan=Vector2.ZERO
	click_board(canvas,canvas.at("A4"))
	click_board(canvas,canvas.at("A9"))
	var key:=Board.wire_key(["A4","A9"])
	assert(canvas.board.wire_colors[key]=="27a3ff")
	workspace._choose_mode("select")
	click_board(canvas,(canvas.at("A4")+canvas.at("A9"))*.5)
	assert(panels.inspector.visible and not panels.picker.visible and panels.inspector.selected.key==key)
	var tint:=panels.inspector.find_child("SelectedWireColor",true,false) as ColorPickerButton
	assert(tint!=null and tint.color.to_html(false)=="27a3ff")
	var before: Dictionary=canvas.board.duplicate(true)
	var edits_before: int=canvas.history.size()
	tint.color=Color("34b86a");tint.popup_closed.emit()
	assert(canvas.board.wire_colors[key]=="34b86a" and canvas.board.wires==before.wires and canvas.board.parts==before.parts)
	assert(canvas.history.size()==edits_before+1 and canvas.wire_color.to_html(false)=="27a3ff")
	assert(panels.inspector.visible and panels.inspector.selected.key==key)
	assert(not canvas.change_selected_wire_color("A1|F1","ee0000"),"Stale wire identity must not edit another connection")
	canvas.read_only=true
	assert(not canvas.change_selected_wire_color(key,"ee0000"),"Read-only boards must not be editable")
	canvas.read_only=false
	# Repeated confirmation of the same color must not consume another Undo.
	var unchanged_history: int=canvas.history.size()
	assert(canvas.change_selected_wire_color(key,"34b86a") and canvas.history.size()==unchanged_history)
	canvas.undo()
	assert(canvas.board==before and not panels.inspector.visible)
	canvas.redo()
	assert(canvas.board.wire_colors[key]=="34b86a")
	click_board(canvas,(canvas.at("A4")+canvas.at("A9"))*.5)
	assert(panels.inspector.visible)
	canvas.delete_selected()
	assert(not canvas.board.wire_colors.has(key) and not panels.inspector.visible)
	canvas.undo()
	assert(canvas.board.wire_colors[key]=="34b86a")
	# A second wire must still use the placement default, not the edited color.
	workspace.choose_component("wire")
	click_board(canvas,canvas.at("F4"));click_board(canvas,canvas.at("F9"))
	var second_key:=Board.wire_key(["F4","F9"])
	assert(canvas.board.wire_colors[second_key]=="27a3ff")
	workspace._choose_mode("select")
	click_board(canvas,(canvas.at("A4")+canvas.at("A9"))*.5)
	canvas.copy_selected()
	assert(canvas.paste_selected())
	var copied: Dictionary=canvas.wire_selection()
	assert(not copied.is_empty() and copied.key!=key and copied.color=="34b86a")
	assert(canvas.board.wire_colors[key]=="34b86a" and canvas.board.wire_colors[second_key]=="27a3ff")
	canvas.undo()
	# Reposition a wire endpoint without losing its stored color.
	click_board(canvas,canvas.at("A9"))
	assert(canvas.hidden_wire_index>=0)
	click_board(canvas,canvas.at("A10"))
	var moved_key:=Board.wire_key(["A4","A10"])
	assert(canvas.board.wire_colors[moved_key]=="34b86a" and not canvas.board.wire_colors.has(key))
	canvas.undo()
	# A legacy board without explicit wire color opens with its real gold tint.
	canvas.board.wire_colors.erase(second_key)
	click_board(canvas,(canvas.at("F4")+canvas.at("F9"))*.5)
	var legacy:=panels.inspector.find_child("SelectedWireColor",true,false) as ColorPickerButton
	assert(legacy!=null and legacy.color.to_html(false)=="e3ab5c")
	# A stale popup must not recolor a different wire if the array is replaced.
	canvas.board.wires.reverse()
	assert(not canvas.change_selected_wire_color(second_key,"ee0000"))
	canvas.board.wires.reverse()
	workspace._choose_mode("select")
	workspace.canvas.selected=["test_led"]
	workspace.canvas.refresh_selection()
	await process_frame
	assert(panels.inspector.visible and not panels.picker.visible,
		"Selecting a component body must show the inspector instead of the parts picker")
	var guide_buttons: Array=panels.inspector.find_children("*","Button",true,false).filter(
		func(button):return button.text=="Guide")
	assert(guide_buttons.size()==1,
		"Selected component must expose a Guide action inside Circuit Maker")
	var hidden_sections: Array=panels.inspector.content.get_children().filter(
		func(node):return node is VBoxContainer and not node.visible and node.get_child_count()>0)
	assert(not hidden_sections.is_empty(),"Component guide instructions must be mounted in the inspector")
	guide_buttons[0].pressed.emit()
	assert(hidden_sections[0].visible,
		"Guide button did not reveal the in-editor component instructions")
	assert(hidden_sections[0].get_child_count()>=Guide.lesson(led).size(),
		"Guide content is truncated or missing")
	workspace.queue_free()
	host.queue_free()
	await process_frame
	print("COMPONENT_GUIDE_IN_BUILDER PASS")
	quit()
