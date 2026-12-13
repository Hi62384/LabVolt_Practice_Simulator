extends SceneTree
## Native renderer smoke fixture. Run without --headless and with isolated user data.
## Saves actual rendered images; headless execution is explicitly rejected.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Editor=preload("res://scripts/campus/facilities/circuit_studio/precision_editor.gd")
const ThemeFactory=preload("res://scripts/ui/design_system/theme.gd")

func _initialize() -> void:call_deferred("_run")

func _click(at: Vector2,button: MouseButton,down: bool,shift:=false) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=button
	event.pressed=down
	event.position=at
	event.global_position=at
	event.shift_pressed=shift
	root.push_input(event,true)

func _motion(at: Vector2,relative: Vector2,mask: int) -> void:
	var event:=InputEventMouseMotion.new()
	event.position=at
	event.global_position=at
	event.relative=relative
	event.button_mask=mask
	root.push_input(event,true)

func _capture(name: String) -> bool:
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image==null or image.is_empty():return false
	var output:=OS.get_environment("LABVOLT_PRECISION_VISUAL_DIR")
	if output.is_empty():output=ProjectSettings.globalize_path("user://precision-visual")
	DirAccess.make_dir_recursive_absolute(output)
	var error:=image.save_png(output.path_join(name+".png"))
	if error!=OK:return false
	var first:=image.get_pixel(0,0)
	for y in range(0,image.get_height(),16):
		for x in range(0,image.get_width(),16):
			if not image.get_pixel(x,y).is_equal_approx(first):return true
	return false

func _find_leaf(item: TreeItem,id: String) -> TreeItem:
	if item==null:return null
	var metadata: Variant=item.get_metadata(0)
	if metadata is String and metadata==id:return item
	var child:=item.get_first_child()
	while child!=null:
		var found:=_find_leaf(child,id)
		if found!=null:return found
		child=child.get_next()
	return null

# Validate the native click against the actual visible Tree hit-test before
# dispatching it. This distinguishes an offscreen/incorrect test coordinate
# from a production selection signal failure.
func _click_leaf(tree: Tree,item: TreeItem) -> bool:
	var parent:=item.get_parent()
	while parent!=null:
		parent.collapsed=false
		parent=parent.get_parent()
	tree.scroll_to_item(item)
	for i in 3:await process_frame
	var rect:=tree.get_item_area_rect(item,0)
	var visible:=Rect2(Vector2.ZERO,tree.size)
	var point:=rect.intersection(visible).get_center()
	if not visible.has_point(point) or tree.get_item_at_position(point)!=item:
		# Godot's item-area rectangle and the hit test can differ by the
		# Tree's scrolling/indentation. Resolve the real clickable row.
		var found:=false
		for y in range(4,int(tree.size.y)-3,3):
			var probe:=Vector2(tree.size.x*.65,float(y))
			if tree.get_item_at_position(probe)==item:
				point=probe;found=true;break
		if not found:
			printerr("Tree leaf not reachable: ",item.get_text(0)," rect=",rect," tree=",tree.size," scroll=",tree.get_scroll())
			return false
	var at:=tree.get_global_transform_with_canvas()*point
	_motion(at,Vector2.ZERO,0)
	_click(at,MOUSE_BUTTON_LEFT,true);_click(at,MOUSE_BUTTON_LEFT,false)
	await process_frame
	if tree.get_selected()!=item:
		printerr("Native click did not select expected row: ",item.get_text(0)," local=",point," global=",at)
		return false
	return true

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		printerr("Native visual fixture cannot run headless");quit(1);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	var editor:=Editor.new()
	editor.theme=ThemeFactory.create()
	editor.blueprint=P.demonstration()
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(editor)
	for i in 5:await process_frame
	editor.view.fit_view()
	var first: Dictionary=editor.blueprint.parts[0]
	var initial_id:=editor.view.viewport.get_instance_id()
	# Native window input dispatch, not direct invocation of editor methods.
	var origin: Vector2=editor.view.get_global_rect().position
	var at: Vector2=origin+editor.view.camera.unproject_position(P.center(first)+Vector3(-.10,.006,.06))
	_click(at,MOUSE_BUTTON_LEFT,true)
	_click(at,MOUSE_BUTTON_LEFT,false)
	await process_frame
	if first.id not in editor.selection:
		printerr("Rendered viewport pointer did not select the plate");quit(1);return
	if not await _capture("precision-selected"):
		printerr("Native rendered screenshot was blank or could not be saved");quit(1);return
	var before: Dictionary=editor.blueprint.duplicate(true)
	_click(at,MOUSE_BUTTON_LEFT,true)
	_motion(at+Vector2(50,15),Vector2(50,15),MOUSE_BUTTON_MASK_LEFT)
	_click(at+Vector2(50,15),MOUSE_BUTTON_RIGHT,true)
	_click(at+Vector2(50,15),MOUSE_BUTTON_LEFT,false)
	_click(at+Vector2(50,15),MOUSE_BUTTON_RIGHT,false)
	await process_frame
	if before!=editor.blueprint or editor.view.viewport.get_instance_id()!=initial_id:
		printerr("Cancelled drag mutated the blueprint or replaced the render target");quit(1);return
	editor._selection([editor.blueprint.parts[-1].id])
	await process_frame
	if not await _capture("precision-handles"):
		printerr("Native handle screenshot failed");quit(1);return
	# The actual component library and scale row must leave the viewport
	# functional, including at a smaller screen size.
	var library_item:=_find_leaf(editor.library.get_root(),"material:softwood")
	if library_item==null:printerr("Missing material tree entry");quit(1);return
	if not await _click_leaf(editor.library,library_item):quit(1);return
	for i in 4:await process_frame
	if editor.view.tool!="place" or editor.view.material_id!="softwood" or not editor.placement_bar.is_visible_in_tree() or editor.view.size.y<120 or editor.placement_bar.size.y>64.0:
		printerr("Library click did not preserve the viewport and compact scale row: tool=",editor.view.tool," selected=",editor.library_selected," material=",editor.view.material_id," viewport=",editor.view.size," row=",editor.placement_bar.size," visible=",editor.placement_bar.is_visible_in_tree())
		await _capture("precision-placement-failure")
		quit(1);return
	if not await _capture("precision-placement-1280"):printerr("Placement screenshot failed");quit(1);return
	var click_at: Vector2=editor.active_buttons.select.get_global_rect().get_center()
	_click(click_at,MOUSE_BUTTON_LEFT,true);_click(click_at,MOUSE_BUTTON_LEFT,false)
	await process_frame
	if editor.view.tool!="select":printerr("Could not leave Place through visible toolbar");quit(1);return
	if not await _click_leaf(editor.library,library_item):quit(1);return
	if editor.view.tool!="place":
		printerr("Re-clicking the selected library material did not restart Place");quit(1);return
	# Verify every split has actual room to shrink. Exercise the same offset
	# setter used by the native splitter rather than altering child minimums.
	for index in [0,2]:
		var divider: SplitContainer=editor.layout_splits[index]
		var left: Control=divider.get_child(0)
		var right: Control=divider.get_child(1)
		var original_offset:=divider.split_offset
		var original_left:=left.size.x
		var original_right:=right.size.x
		divider.split_offset=original_offset-40
		for i in 3:await process_frame
		if left.size.x>=original_left-2.0:
			printerr("Left panel still cannot shrink: ",index," original=",original_left," actual=",left.size.x," minimum=",left.get_combined_minimum_size().x," split=",divider.size.x)
			await _capture("precision-split-left-failure")
			quit(1);return
		divider.split_offset=original_offset+40
		for i in 3:await process_frame
		if right.size.x>=original_right-2.0:
			printerr("Right panel still cannot shrink: ",index," original=",original_right," actual=",right.size.x," minimum=",right.get_combined_minimum_size().x," split=",divider.size.x)
			await _capture("precision-split-right-failure")
			quit(1);return
		var inspector_scroll:=editor.find_child("InspectorScroll",true,false) as ScrollContainer
		if inspector_scroll.horizontal_scroll_mode!=ScrollContainer.SCROLL_MODE_DISABLED or editor.inspector.get_rect().end.x>inspector_scroll.size.x+1.0:
			printerr("Inspector overflow after resizing: panel=",inspector_scroll.size," content=",editor.inspector.get_rect())
			await _capture("precision-inspector-overflow")
			quit(1);return
		divider.split_offset=original_offset
		for i in 3:await process_frame
	if editor.view.viewport.get_instance_id()!=initial_id:
		printerr("Panel resizing replaced the viewport");quit(1);return
	root.size=Vector2i(960,600)
	for i in 6:await process_frame
	if editor.view.size.y<120 or editor.placement_bar.size.y>64.0 or editor.view.viewport.get_instance_id()!=initial_id:
		printerr("Small window lost its construction viewport: root=",root.size," viewport=",editor.view.size," row=",editor.placement_bar.size)
		await _capture("precision-compact-failure")
		quit(1);return
	var compact_scroll:=editor.find_child("InspectorScroll",true,false) as ScrollContainer
	if editor.inspector.get_rect().end.x>compact_scroll.size.x+1.0:
		printerr("Compact inspector overflow: panel=",compact_scroll.size," content=",editor.inspector.get_rect())
		await _capture("precision-compact-overflow")
		quit(1);return
	if not await _capture("precision-placement-960"):printerr("Compact placement screenshot failed");quit(1);return
	root.size=Vector2i(1280,800)
	for i in 4:await process_frame
	# Real toolbar click with pointer remaining outside the viewport.
	for mode in ["move","scale","rotate","select"]:
		var control: Button=editor.active_buttons[mode]
		click_at=control.get_global_rect().get_center()
		_click(click_at,MOUSE_BUTTON_LEFT,true);_click(click_at,MOUSE_BUTTON_LEFT,false)
		await process_frame
		if editor.view.tool!=mode or not editor.view.hovered_handle.is_empty():
			printerr("Tool change did not refresh immediately: "+mode);quit(1);return
		if not await _capture("precision-tool-"+mode):printerr("Tool screenshot failed: "+mode);quit(1);return
	print("PRECISION_NATIVE_VISUAL PASS")
	quit(0)
