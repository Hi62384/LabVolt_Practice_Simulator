extends SceneTree
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Model=preload("res://scripts/campus/facilities/circuit_studio/assembly_model.gd")
const Editor=preload("res://scripts/campus/facilities/circuit_studio/precision_editor.gd")
const World=preload("res://scripts/campus/facilities/circuit_studio/invention_world.gd")
var failures: Array[String]=[]
var checks:=0

func check(condition: bool,label: String) -> void:
	checks+=1
	if not condition:failures.append(label);printerr("FAIL: "+label)

func _initialize() -> void:call_deferred("_run")

func _run() -> void:
	var design:=P.empty("Precision fixture")
	var base: Dictionary=design.parts[0]
	var second:=P.block("aluminum",Vector3(0,.35,0),Vector3(.2,.1,.2))
	design.parts.append(second)
	design=P.with_contacts(design)
	var library: Dictionary={"inv:precision":design}
	check(Model.validate("inv:precision",library,{})=="","shared authoritative validation")
	check(Model.structure_error("inv:precision",library,{})=="","connected precision fabrication")
	check(Model.price("inv:precision",library,{})==P.price(design),"trusted material cost")
	check(Model.flattened("inv:precision",library,{})==design.parts,"world flatten retains transforms")
	var world:=World.new()
	var bounds:=world._bounds(design.parts)
	check(bounds.size.is_equal_approx(Vector3(.3,.4,.3)),"world bounds match precision geometry")
	world.free()
	var disconnected:=design.duplicate(true)
	disconnected.parts[1].position=[0.0,.5,0.0]
	disconnected=P.with_contacts(disconnected)
	check(Model.validate("inv:precision",{"inv:precision":disconnected},{})=="","incomplete draft allowed")
	check(Model.structure_error("inv:precision",{"inv:precision":disconnected},{})!="","host rejects incomplete fabrication")
	var editor:=Editor.new()
	editor.blueprint=design
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(editor)
	for i in 3:await process_frame
	var viewport_id: int=editor.view.viewport.get_instance_id()
	var first_id: int=editor.view.nodes[base.id].get_instance_id()
	editor._selection([second.id])
	editor._number("dimensions",0,180.0)
	check(is_equal_approx(P.dimensions(editor.blueprint.parts[1]).x,.18),"live numeric inspector edit")
	check(editor.view.nodes[base.id].get_instance_id()==first_id,"unaffected render node persists")
	editor._change_property("material","steel")
	check(editor.blueprint.parts[1].material=="steel","material replacement")
	editor._history(false)
	check(editor.blueprint.parts[1].material=="aluminum","undo material replacement")
	editor._history(true)
	check(editor.blueprint.parts[1].material=="steel","redo material replacement")
	editor._selection([base.id,second.id])
	editor._group("rigid")
	check(editor.blueprint.groups.size()==1,"join selected attached blocks")
	editor._selection([second.id])
	check(editor.selection.size()==2,"joined component selected as one")
	editor._separate()
	check(editor.blueprint.groups.is_empty(),"separate constituent preserves hierarchy validity")
	check(editor.view.viewport.get_instance_id()==viewport_id,"same persistent viewport across all edits")
	check(P.validate(editor.blueprint)=="","editor output validates for persistence")
	editor.queue_free()
	await process_frame
	if failures.is_empty():print("PRECISION_EDITOR PASS ",checks);quit(0)
	else:printerr("PRECISION_EDITOR FAIL ",failures.size(),"/",checks);quit(1)
