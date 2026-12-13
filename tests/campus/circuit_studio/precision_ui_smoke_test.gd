extends SceneTree
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Editor=preload("res://scripts/campus/facilities/circuit_studio/precision_editor.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const F=preload("res://scripts/campus/facilities/circuit_studio/precision_fluid.gd")
var failures: Array[String]=[]
var checks:=0

func check(condition: bool,label: String) -> void:
	checks+=1
	if not condition:failures.append(label);printerr("FAIL: "+label)

func _initialize() -> void:call_deferred("_run")

func _find_item(item: TreeItem,id: String) -> TreeItem:
	if item==null:return null
	var metadata: Variant=item.get_metadata(0)
	if metadata is String and metadata==id:return item
	var child:=item.get_first_child()
	while child!=null:
		var found:=_find_item(child,id)
		if found!=null:return found
		child=child.get_next()
	return null

func _find_button(parent: Node,title: String) -> Button:
	for child in parent.get_children():
		if child is Button and child.text==title:return child
		var found:=_find_button(child,title)
		if found!=null:return found
	return null

func _pointer_click(view: Control,at: Vector2) -> void:
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT;press.pressed=true;press.position=at
	view._gui_input(press)
	var release:=InputEventMouseButton.new()
	release.button_index=MOUSE_BUTTON_LEFT;release.pressed=false;release.position=at
	view._gui_input(release)

func _fluid_and_interaction(editor: Control) -> void:
	var v=editor.view
	var design:=P.empty("Fluid port interaction fixture")
	var air:=M.component("air_reservoir",Vector3(-.22,.13,0))
	var turbine:=M.component("fluid_turbine",Vector3(0,.13,0))
	var exhaust:=M.component("fluid_vent",Vector3(.22,.13,0))
	var water:=M.component("fluid_tank",Vector3(.0,.13,.2))
	design.parts=[air,turbine,exhaust,water];design.joints=[]
	editor._install_blueprint(P.with_contacts(design),true)
	editor._workspace("fluid")
	v.focus=Vector3(0,.13,.08);v.distance=.85;v.pitch=.85;v.yaw=0.0;v._camera_update()
	await process_frame
	_pointer_click(v,v.camera.unproject_position(F.port_position(air,true)))
	check(v.fluid_start.get("id","")==air.id,"Actual fluid OUT pointer starts a directed route")
	_pointer_click(v,v.camera.unproject_position(F.port_position(turbine,false)))
	check(editor.blueprint.joints.any(func(j):return j.a==air.id and j.b==turbine.id and j.kind=="fluid"),"Fluid IN click commits gas line")
	_pointer_click(v,v.camera.unproject_position(F.port_position(turbine,true)))
	_pointer_click(v,v.camera.unproject_position(F.port_position(exhaust,false)))
	check(editor.blueprint.joints.any(func(j):return j.a==turbine.id and j.b==exhaust.id and j.kind=="turbine_out"),"Turbine port creates outlet-specific joint")
	var previous_count: int=editor.blueprint.joints.size()
	_pointer_click(v,v.camera.unproject_position(F.port_position(water,true)))
	_pointer_click(v,v.camera.unproject_position(F.port_position(turbine,false)))
	check(editor.blueprint.joints.size()==previous_count,"Fluid workspace rejects incompatible media")
	var cancel:=InputEventMouseButton.new()
	cancel.button_index=MOUSE_BUTTON_RIGHT;cancel.pressed=true
	v._gui_input(cancel)
	check(v.fluid_start.is_empty(),"Right click cancels unfinished fluid route")
	editor._workspace("build")
	var dense:=P.empty("Gear placement performance fixture")
	dense.parts=[P.block("softwood",Vector3(0,.01,0),Vector3(1.0,.02,.8))]
	for row in 4:
		for column in 4:
			var kind: String=["spur_gear","helical_gear","bevel_gear"][(row+column)%3]
			var gear:=M.component(kind,Vector3(-.18+.12*column,.026,-.18+.12*row))
			dense.parts.append(gear)
	editor._install_blueprint(P.with_contacts(dense),true)
	v.focus=Vector3(0,.045,0);v.distance=.95;v.pitch=.85;v.yaw=.3;v._camera_update()
	await process_frame
	var timings: Array[float]=[]
	var usable:=0
	var ghost_materials_ok:=true
	for kind in ["helical_gear","bevel_gear"]:
		v.prototype=M.component(kind)
		v.set_tool("place")
		# Warm up mesh generation, then measure distinct pointer positions.
		v._placement_preview(v.camera.unproject_position(Vector3(.34,.02,.32)))
		if not is_instance_valid(v.ghost_art):ghost_materials_ok=false
		else:
			for instance in v.ghost_art.find_children("*","MeshInstance3D",true,false):
				var mesh_node:=instance as MeshInstance3D
				for surface in mesh_node.mesh.get_surface_count():
					var material:=mesh_node.get_active_material(surface)
					if not material is BaseMaterial3D or material.transparency!=BaseMaterial3D.TRANSPARENCY_ALPHA:ghost_materials_ok=false
		for i in 10:
			var at: Vector2=v.camera.unproject_position(Vector3(.34-.013*i,.02,.32))
			var start:=Time.get_ticks_usec()
			v._placement_preview(at)
			timings.append((Time.get_ticks_usec()-start)/1000.0)
			if not v.ghost.is_empty() and v.proposal_error.is_empty():usable+=1
		v.cancel_action()
	timings.sort()
	var total:=0.0
	for ms in timings:total+=ms
	print("PRECISION_INTERACTION_CPU placement mean ms=",total/timings.size()," p95 ms=",timings[18]," valid previews=",usable)
	check(usable>=16,"Dense helical and bevel placement retains usable previews")
	check(ghost_materials_ok,"Gear placement ghosts retain valid transparent materials")
	check(total/timings.size()<250.0 and timings[18]<750.0,"Reject severe construction-pointer CPU slowdown")
	v.set_tool("select")

## Reproduce the reported detach/reconnect and mouse-driven pendulum,
## using the actual construction transaction and simulation input handlers.
func _hinge_interaction(editor: Control) -> void:
	var v=editor.view
	editor._workspace("build")
	var hinge:=M.component("hinge",Vector3(0,.3,0))
	hinge.rotation=[0,0,-90]
	var board:=P.block("softwood",Vector3(.05,.3,.08),Vector3(.02,.02,.2))
	var marker:=M.component("physical_input",Vector3(.05,.33,.15))
	var design:=P.empty("Reattach and grab hinge")
	design.parts=[hinge,board,marker]
	design.joints=[{"a":board.id,"b":marker.id,"kind":"fixed"}]
	design.simulation={"fixed":true,"gravity":0.0}
	design=P.with_contacts(design)
	editor._install_blueprint(design,true)
	check(M.inferred_attachments(editor.blueprint).any(func(j):return j.a==hinge.id and j.b==board.id and j.kind=="hinge"),"Spindle end contact infers a moving hinge attachment")
	editor._selection([board.id])
	var detached: Dictionary=editor.blueprint.duplicate(true)
	detached.parts[1].position=[.25,.3,.08]
	editor._commit(P.with_contacts(detached))
	check(board.id in P.unanchored(editor.blueprint),"Moving the board away removes its anchoring")
	var reattached: Dictionary=editor.blueprint.duplicate(true)
	reattached.parts[1].position=board.position.duplicate()
	editor._commit(P.with_contacts(reattached))
	check(P.unanchored(editor.blueprint).is_empty(),"Returning to the exposed spindle restores anchoring")
	check(M.inferred_attachments(editor.blueprint).any(func(j):return j.a==hinge.id and j.b==board.id and j.kind=="hinge"),"Reattached board recovers a moving hinge, not a stationary bond")
	editor._workspace("simulate")
	check(editor.simulation!=null,"Reattached hinge starts the actual simulation")
	if editor.simulation==null:return
	var runtime: RefCounted=editor.simulation
	check(runtime.mechanical.rotor_owner(marker.id)==hinge.id,"Physical Input Box resolves its attached hinge through the board")
	v.focus=Vector3(.05,.3,.08);v.distance=.55;v.pitch=.6;v.yaw=0.0
	await process_frame
	v._camera_update()
	var at: Vector2=v.camera.unproject_position(P.center(marker))
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT;press.pressed=true;press.position=at
	v._gui_input(press)
	check(v.physical_grab.get("id","")==marker.id and runtime._grabs.has(marker.id),"Visible grab marker accepts a real viewport mouse press")
	var motion:=InputEventMouseMotion.new()
	motion.position=at+Vector2(0,-45)
	motion.relative=Vector2(0,-45);motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	v._gui_input(motion)
	for i in 10:runtime.advance(.004)
	check(absf(runtime.mechanical.angular_position(hinge.id))>.0001,"Dragging the marker applies real angular motion to the hinge")
	check(P.center(runtime.snapshot().parts[1]).distance_to(P.center(board))>.00001,"Mouse-driven hinge carries the reattached board")
	var release:=InputEventMouseButton.new()
	release.button_index=MOUSE_BUTTON_LEFT;release.pressed=false;release.position=motion.position
	v._gui_input(release)
	check(v.physical_grab.is_empty() and not runtime._grabs.has(marker.id),"Mouse release clears the physical grab")
	editor._workspace("build")

func _run() -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	var design:=P.empty("Precision fixture")
	var base: Dictionary=design.parts[0]
	var second:=P.block("aluminum",Vector3(0,.35,0),Vector3(.2,.1,.2))
	design.parts.append(second)
	design=P.with_contacts(design)
	var editor:=Editor.new()
	editor.blueprint=design
	editor.assembly_library={"old_saved":P.demonstration()}
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(editor)
	for i in 3:await process_frame
	# Canonical sorted transform IDs must not reorder a directed connection.
	editor._selection([second.id])
	var sorted_ids: Array=[base.id,second.id];sorted_ids.sort()
	editor._selection(sorted_ids)
	check(editor._ordered_joint_selection()==[second.id,base.id],"Directed connection retains the first click")
	editor._selection([])
	var entries:=E.catalogue()
	var resistors: Array=entries.filter(func(entry):return entry.get("entry",{}).get("kind")=="R")
	check(resistors.size()==1,"one configurable resistor construction entry")
	check(entries.filter(func(entry):return entry.get("entry",{}).get("led_color_option",false)).size()==1,"one configurable LED entry")
	if resistors.size()==1:
		var resistor:=E.make_part(str(resistors[0].id))
		var configured:=E.configure_property(resistor,"value",1100.0)
		check(configured.get("ok",false) and is_equal_approx(float(E.entry(configured.get("part",resistor)).value),1100.0),"deduplicated resistor uses real configurable catalogue ID")
	check(editor.library is Tree and editor.library.get_root()!=null,"component library is a compact hierarchical tree")
	check(not editor.catalogue.has("old_saved") and _find_item(editor.library.get_root(),"old_saved")==null,"Saved assembly insertion is not exposed in construction catalogue")
	var library_item:=_find_item(editor.library.get_root(),"material:steel")
	check(library_item!=null and library_item.get_icon(0).get_width()<=26,"material row uses a compact icon, not a full-size texture")
	var persistent_viewport:=editor.view.viewport.get_instance_id()
	if library_item!=null:
		library_item.select(0)
		# Headless fixture drives the actual connected selection signal.
		editor.library.item_selected.emit()
	check(editor.placement_inspector and editor.view.material_id=="steel" and editor.library_selected=="material:steel","library selection signal enters placement and updates inspector")
	check(editor.library.allow_reselect,"same material can be selected again")
	for value in [0.0,0.0000003,0.000000000001,0.031234567]:
		var formatted: String=editor._rounded(value)
		check(formatted.is_valid_float() and (value==0.0 or float(formatted)>0.0),"small physical value remains numeric and nonzero: "+formatted)
	check(absf(float(editor._rounded(0.0000003))-0.0000003)<1e-12,"decimal display preserves miniature component volume")
	check(editor._quantity(.0004193,"A")=="419.3 µA","tiny currents use SI microamperes")
	check(editor._quantity(1e-9,"m³")=="1 mm³","volume uses cubed SI prefix")
	check(editor._quantity(.000001,"m²")=="1 mm²","surface uses squared SI prefix")
	check(editor._quantity(.00042,"kg")=="420 mg","small masses use SI milligrams")
	check(editor._quantity(-.0000000001776,"A")=="-177.6 pA","negative small readings preserve sign and resolution")
	for i in 3:await process_frame
	check(editor.placement_bar.size.y<64.0 and editor.view.size.y>=120.0 and editor.view.viewport.get_instance_id()==persistent_viewport,"placement scale remains a compact row without consuming the viewport")
	# Placement material details used to pin the inspector at its minimum.
	# Check actual sizes, not only scrollbar flags, before the native suite.
	for index in [0,2]:
		var divider: SplitContainer=editor.layout_splits[index]
		var left: Control=divider.get_child(0)
		var right: Control=divider.get_child(1)
		var original_offset:=divider.split_offset
		var original_left:=left.size.x
		var original_right:=right.size.x
		divider.split_offset=original_offset-40
		for frame in 3:await process_frame
		check(left.size.x<original_left-2.0,"split %d left side can shrink (%s -> %s, min %s)"%[index,original_left,left.size.x,left.get_combined_minimum_size().x])
		divider.split_offset=original_offset+40
		for frame in 3:await process_frame
		check(right.size.x<original_right-2.0,"split %d right side can shrink (%s -> %s, min %s)"%[index,original_right,right.size.x,right.get_combined_minimum_size().x])
		var scroll:=editor.find_child("InspectorScroll",true,false) as ScrollContainer
		check(editor.inspector.get_rect().end.x<=scroll.size.x+1.0,"inspector reflows rather than overflowing after splitter movement")
		divider.split_offset=original_offset
		for frame in 3:await process_frame
	root.size=Vector2i(960,600)
	for frame in 5:await process_frame
	var compact_scroll:=editor.find_child("InspectorScroll",true,false) as ScrollContainer
	check(editor.view.size.x>=150.0 and editor.view.size.y>=120.0,"compact layout preserves construction viewport")
	check(editor.inspector.get_rect().end.x<=compact_scroll.size.x+1.0,"compact inspector remains within vertical scroll area")
	root.size=Vector2i(1280,800)
	for frame in 4:await process_frame
	editor._choose_catalogue("battery")
	var prototype_before: Dictionary=editor.view.prototype.duplicate(true)
	editor._functional_change("value",8.0)
	check(editor.view.prototype==prototype_before and editor.numeric_fields.is_empty(),"library prototype ratings are read-only before placement")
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
	var dimension_field: LineEdit=editor.numeric_fields["dimensions0"].control
	dimension_field.text="19"
	dimension_field.text_changed.emit("19")
	check(is_equal_approx(P.dimensions(editor.blueprint.parts[1]).x,.18),"typing intermediate digits does not resize")
	dimension_field.text="180"
	dimension_field.text_changed.emit("180")
	dimension_field.text_submitted.emit("180")
	check(is_equal_approx(P.dimensions(editor.blueprint.parts[1]).x,.18),"Enter commits final numeric text")
	var initial_value:=P.dimensions(editor.blueprint.parts[1]).x
	var history_size:=editor.undo.size()
	var scrub_press:=InputEventMouseButton.new()
	scrub_press.button_index=MOUSE_BUTTON_LEFT;scrub_press.pressed=true;scrub_press.position=Vector2(5,5)
	editor._numeric_input(dimension_field,"dimensions0",1.0,.1,20000.0,scrub_press)
	var scrub_motion:=InputEventMouseMotion.new()
	scrub_motion.position=Vector2(25,5);scrub_motion.relative=Vector2(20,0);scrub_motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	editor._numeric_input(dimension_field,"dimensions0",1.0,.1,20000.0,scrub_motion)
	check(P.dimensions(editor.blueprint.parts[1]).x>initial_value+.01,"numeric scrub changes geometry live")
	var scrub_cancel:=InputEventMouseButton.new()
	scrub_cancel.button_index=MOUSE_BUTTON_RIGHT;scrub_cancel.pressed=true
	editor._numeric_input(dimension_field,"dimensions0",1.0,.1,20000.0,scrub_cancel)
	check(is_equal_approx(P.dimensions(editor.blueprint.parts[1]).x,initial_value) and editor.undo.size()==history_size,"right-click restores numeric value and undo history")
	check(editor.placement_bar.get_parent()==editor.palette_panel,"placement scale controls live in component library")
	var inspector_scroll:=editor.find_child("InspectorScroll",true,false) as ScrollContainer
	check(inspector_scroll!=null and inspector_scroll.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,"inspector never requires horizontal scrolling")
	editor._numeric_text("dimensions",1,"200")
	check(absf(P.dimensions(editor.blueprint.parts[1]).y-.2)<.0001,"height edit grows away from supporting surface")
	check(absf(float(editor.numeric_fields["dimensions1"].control.text)-P.dimensions(editor.blueprint.parts[1]).y*1000.0)<.01,"numeric display matches applied geometry")
	check(editor.invalid_fields.is_empty(),"clamped geometry is not a stale invalid text field")
	check(editor.view.nodes[base.id].get_instance_id()==first_id,"unaffected render node persists")
	var tabs:=editor.inspector.find_child("ComponentInspectorTabs",true,false) as TabContainer
	check(tabs!=null,"Selected component inspector uses separate tabs")
	if tabs!=null:tabs.current_tab=1;await process_frame
	var picker_button:=_find_button(editor.inspector,"Change material…")
	check(is_instance_valid(picker_button),"material picker is visible in actual inspector")
	if is_instance_valid(picker_button):
		picker_button.button_pressed=true
		await process_frame
		var picker:=editor.inspector.find_child("MaterialPickerTree",true,false) as Tree
		check(is_instance_valid(picker),"categorized material picker")
		if is_instance_valid(picker):
			var steel:=_find_item(picker.get_root(),"steel")
			check(steel!=null,"steel entry in material picker")
			if steel!=null:
				steel.select(0)
				picker.item_selected.emit()
				await process_frame
	check(editor.blueprint.parts[1].material=="steel","single selection applies material without a hidden Apply button")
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
	check(v._move_handles().size()==3 and v._extra_scale_handles().is_empty(),"Select exposes only single-axis handles")
	editor.active_buttons.move.pressed.emit()
	check(v.tool=="move" and v.hovered_handle.is_empty(),"toolbar updates tool and hover state without viewport input")
	var move_handles: Array=v._move_handles()
	check(move_handles.filter(func(item):return item.kind=="axis_move").size()==3,"three single-axis arrows in Move")
	for item in move_handles:
		if item.kind=="axis_move":
			var probe: Vector2=item.origin.lerp(item.at,.64)
			check(v._handle_at(probe).get("kind")=="axis_move","visible arrow shaft has priority over planar hitbox")
		else:check(item.has("polygon") and item.polygon.size()==4,"plane handle projects its actual quadrilateral")
	editor.active_buttons.scale.pressed.emit()
	check(v._extra_scale_handles().all(func(item):return item.kind=="plane_scale"),"Scale has no center handle")
	editor.active_buttons.rotate.pressed.emit()
	check(v.tool=="rotate" and v._extra_scale_handles().is_empty(),"Rotate exposes only its rings")
	editor.active_buttons.select.pressed.emit()
	handles=v._scale_handles()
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
	# Exercise modifier release at the exact same pointer. The last valid
	# surface-snapped pose is deliberately separated from the original pose.
	v.start=editor.blueprint.duplicate(true)
	v.move_reference=v.start.duplicate(true)
	v.move_mode=1
	v.move_pointer=Vector2(100,100)
	v.drag_camera_basis=v.camera.global_basis
	v.handle={}
	v.proposed=v._moved(Vector3(0,.05,0),v.start)
	var held_center:=P.center(v._part(second.id,v.proposed))
	v._drag_proposal(Vector2(100,100),false,false)
	check(P.center(v._part(second.id,v.proposed)).distance_to(held_center)<.000001,"Releasing Shift preserves the last surface-snapped pose")
	v.cancel_action()
	await _fluid_and_interaction(editor)
	await _hinge_interaction(editor)
	editor.queue_free()
	await process_frame
	if failures.is_empty():print("PRECISION_UI_SMOKE PASS ",checks);quit(0)
	else:printerr("PRECISION_UI_SMOKE FAIL ",failures.size(),"/",checks);quit(1)
