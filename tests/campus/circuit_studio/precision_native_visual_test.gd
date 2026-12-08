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

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		printerr("Native visual fixture cannot run headless");quit(1);return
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
	print("PRECISION_NATIVE_VISUAL PASS")
	quit(0)
