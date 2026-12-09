extends SceneTree
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Editor=preload("res://scripts/campus/facilities/circuit_studio/precision_editor.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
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
	var editor:=Editor.new()
	editor.blueprint=design
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(editor)
	for i in 3:await process_frame
	var entries:=E.catalogue()
	var resistors: Array=entries.filter(func(entry):return entry.get("entry",{}).get("kind")=="R")
	check(resistors.size()==1,"one configurable resistor construction entry")
	check(entries.filter(func(entry):return entry.get("entry",{}).get("led_color_option",false)).size()==1,"one configurable LED entry")
	if resistors.size()==1:
		var resistor:=E.make_part(str(resistors[0].id))
		var configured:=E.configure_property(resistor,"value",1100.0)
		check(configured.get("ok",false) and is_equal_approx(float(E.entry(configured.get("part",resistor)).value),1100.0),"deduplicated resistor uses real configurable catalogue ID")
	editor._choose_catalogue("material:steel")
	check(editor.placement_inspector and editor.view.material_id=="steel","material inspected before placement")
	editor._choose_catalogue("battery")
	editor._functional_change("value",8.0)
	check(is_equal_approx(float(E.entry(editor.view.prototype).value),8.0),"electrical prototype rating configured before placement")
	check(editor.active_buttons.keys().size()==5 and editor.active_buttons.has("scale"),"five construction tools; wire is separate")
	editor._tool("scale")
	check(editor.view.tool=="scale","scale mode is reachable")
	editor._tool("select")
	var viewport_id: int=editor.view.viewport.get_instance_id()
	var first_id: int=editor.view.nodes[base.id].get_instance_id()
	editor._selection([second.id])
	editor._numeric_text("dimensions",0,"")
	check(not editor.invalid_fields.is_empty(),"incomplete numeric input blocks save")
	editor._numeric_text("dimensions",0,"200")
	check(editor.invalid_fields.is_empty(),"returning to original value clears invalid input")
	editor._numeric_text("dimensions",0,"180")
	check(is_equal_approx(P.dimensions(editor.blueprint.parts[1]).x,.18),"live numeric inspector edit")
	editor._numeric_text("dimensions",1,"200")
	check(P.dimensions(editor.blueprint.parts[1]).y<.1001,"obstructed inspector resize stays at contact")
	check(absf(float(editor.numeric_fields["dimensions1"].control.text)-P.dimensions(editor.blueprint.parts[1]).y*1000.0)<.01,"numeric display matches applied geometry")
	check(editor.invalid_fields.is_empty(),"clamped geometry is not a stale invalid text field")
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
	editor._selection(["part:missing"])
	check(editor.selection.is_empty(),"stale or failed insertion IDs cannot enter inspector")
	# Exercise the production pointer handler, including a cancelled preview.
	# Actual rendered interaction has a separate native fixture.
	editor._selection([second.id])
	var v=editor.view
	v.set_selection([second.id])
	var handles: Array=v._scale_handles()
	check(handles.size()==6,"all six face handles available")
	for i in handles.size():
		for j in range(i+1,handles.size()):
			check(handles[i].at.distance_to(handles[j].at)>=16.0,"face handle separation")
	check(v._move_handles().size()==6,"three axis and three plane move controls")
	var before: Dictionary=editor.blueprint.duplicate(true)
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	press.position=handles[0].at
	v._gui_input(press)
	var motion:=InputEventMouseMotion.new()
	motion.position=press.position+Vector2(30,0)
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	v._gui_input(motion)
	var cancel:=InputEventMouseButton.new()
	cancel.button_index=MOUSE_BUTTON_RIGHT
	cancel.pressed=true
	cancel.position=motion.position
	v._gui_input(cancel)
	check(editor.blueprint==before and not v.dragging,"right click cancels preview without mutation")
	editor.queue_free()
	await process_frame
	if failures.is_empty():print("PRECISION_UI_SMOKE PASS ",checks);quit(0)
	else:printerr("PRECISION_UI_SMOKE FAIL ",failures.size(),"/",checks);quit(1)
