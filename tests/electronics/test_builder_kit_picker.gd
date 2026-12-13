extends SceneTree

const Catalog=preload("res://scripts/electronics_catalog.gd")
const Picker=preload("res://scripts/electronics/contextual_panels/component_picker.gd")

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var picker:=Picker.new()
	picker.persistent=true
	picker.physical_kit=true
	root.add_child(picker)
	await process_frame
	picker.configure({"inventory":{"r100":10,"r220":10,"led":10}},Catalog.all(),{"r100":2,"r220":1,"c1.0":1},false,true)
	var groups: Array=picker.rows.get_children().filter(func(node):return node is Button and node.get_meta("placement_group","")=="Resistors")
	assert(groups.size()==1,"Kit resistor ratings must be grouped")
	assert(not picker.rows.get_children().any(func(node):return node is Button and node.get_meta("placement_type","")=="led"),"Unpacked inventory must not appear")
	groups[0].pressed.emit()
	var parts: Array=picker.rows.get_children().filter(func(node):return node is Button and not str(node.get_meta("placement_type","")).is_empty())
	assert(parts.size()==2 and parts.all(func(node):return node.get_meta("placement_type","") in ["r100","r220"]))
	picker.configure({"inventory":{"r100":10}},Catalog.all(),{},false,true)
	picker.family="All";picker._refresh()
	assert(not picker.rows.get_children().any(func(node):return node is Button and node.get_meta("placement_type","")=="r100"),"An empty kit must not expose loose inventory")
	picker.queue_free();await process_frame
	print("BUILDER_KIT_PICKER PASS")
	quit()
