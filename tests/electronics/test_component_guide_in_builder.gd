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
	assert(workspace.canvas.selected_type=="wire" and panels.picker.wire_color.visible)
	panels.picker.wire_color.color_changed.emit(Color("27a3ff"))
	assert(workspace.canvas.wire_color.is_equal_approx(Color("27a3ff")))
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
