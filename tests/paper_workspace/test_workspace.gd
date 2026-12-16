extends SceneTree
const Equations=preload("res://scripts/ui/paper_workspace/equations/test_equations.gd")
const Layout=preload("res://scripts/ui/paper_workspace/equations/layout.gd")
const Annotations=preload("res://scripts/paper_annotations.gd")
const Worksheet=preload("res://scripts/worksheet_page.gd")
const Ink=preload("res://scripts/paper_ink.gd")
const PaperViewport=preload("res://scripts/ui/paper_workspace/workspace/viewport.gd")
const Drawer=preload("res://scripts/ui/paper_workspace/calculator/drawer.gd")
const Calculator=preload("res://scripts/scientific_calculator.gd")
var failures: Array[String]=[]
func check(condition: bool,label: String) -> void:
	if not condition:failures.append(label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	failures.append_array(Equations.run())
	var font: Font=ThemeDB.fallback_font
	var source := "((a+b)/(c+d))^2"
	var plan: Dictionary=Layout.build(source,font,24)
	check(plan.ok and plan.source==source,"equation source is exact")
	check(Annotations.measure(source,24,font,true).is_equal_approx(plan.size),"selection hit bounds match typesetter")
	var invalid := "invalid syntax ) " + "xy".repeat(30)
	var fallback := Layout.build(invalid,font,24)
	check(not fallback.ok and fallback.commands[0].text==invalid,"invalid equation keeps readable source")
	check(not Annotations.equation_error("(((33)(66)/33+66)^2) + 3)").is_empty(),"malformed grouping reports error")
	var root := Control.new();root.size=Vector2(800,600);self.root.add_child(root)
	var explanation_sheet:=Worksheet.new()
	var explanation:=TextEdit.new()
	explanation_sheet.answer_controls["0"]=explanation
	explanation_sheet.sync_answers({"0":"First line\nSecond line"},{})
	check(explanation.text=="First line\nSecond line","multiline explanation receives remote answer")
	explanation_sheet.sync_answers({"0":"new value"},{"0":true})
	check(explanation.text=="First line\nSecond line","pending explanation is not overwritten")
	explanation.free()
	explanation_sheet.free()
	var annotation: Variant=Annotations.new();annotation.size=Vector2(780,1100);annotation.writable=true;root.add_child(annotation)
	annotation.text_defaults={"font":"Serif","font_size":31,"angle":0.2,"equation":true}
	annotation.set_tool("text")
	var saved: Dictionary={"id":"synthetic","kind":"equation","text":source,"position":Vector2(0.2,0.2),"angle":0.2,"font_size":31,"font":"Serif","color":"263743","baked":false}
	annotation.items=[saved.duplicate(true)];annotation.selection="synthetic"
	annotation.update_selected("text","x_1^2")
	check(annotation.items[0].text=="x_1^2" and annotation.items[0].kind=="equation","selected equation edit preserves mode")
	annotation.edit_inline(annotation.items[0])
	check(is_instance_valid(annotation.inline_editor) and is_equal_approx(annotation.inline_editor.rotation,.2),"equation source edits in the existing paper control")
	annotation.inline_editor.text="(a/b)^2"
	annotation.finish_inline_edit(false)
	check(annotation.items[0].text=="x_1^2","Escape cancels uncommitted equation")
	annotation.edit_inline(annotation.items[0])
	annotation.inline_editor.text="(a/b)^2"
	annotation.finish_inline_edit()
	check(annotation.items[0].text=="(a/b)^2" and annotation.selection=="synthetic","inline equation commits and stays selected")
	annotation.edit_inline(annotation.items[0])
	var equation: Variant = annotation.inline_editor
	equation.text = "x"
	equation.insert_text_at_caret("^2")
	_equation_key(equation, KEY_BACKSPACE)
	check(equation.text == "(x)^(□)", "Backspace clears the exponent before removing its slot")
	_equation_key(equation, KEY_BACKSPACE)
	check(equation.text == "x" and equation.caret_state().trail.is_empty(), "Backspace removes an empty exponent and keeps its base")
	_equation_key(equation, KEY_Z, true)
	check(equation.text == "(x)^(□)", "Undo restores the empty exponent")
	_equation_key(equation, KEY_Y, true)
	check(equation.text == "x", "Redo removes the exponent again")
	equation.text = "3"
	equation.insert_text_at_caret("/2")
	_equation_key(equation, KEY_BACKSPACE)
	_equation_key(equation, KEY_DELETE)
	check(equation.text == "3", "Delete removes an empty denominator and keeps the numerator")
	equation.text = "□"
	equation.insert_text_at_caret("√9")
	_equation_key(equation, KEY_BACKSPACE)
	_equation_key(equation, KEY_BACKSPACE)
	check(equation.text == "□" and equation.caret_state().trail.is_empty(), "Backspace removes an empty square root")
	equation.insert_text_at_caret("ⁿ√")
	equation.insert_text_at_caret("3")
	_equation_key(equation, KEY_RIGHT)
	equation.insert_text_at_caret("27")
	var indexed_root: String = equation.text
	equation.text = indexed_root
	var root_plan := Layout.build(indexed_root,font,24)
	check(indexed_root == "(27)ⁿ√(3)" and root_plan.ok, "Indexed root saves and reloads both the index and radicand")
	_equation_key(equation, KEY_LEFT)
	_equation_key(equation, KEY_UP)
	_equation_key(equation, KEY_END)
	_equation_key(equation, KEY_BACKSPACE)
	equation.insert_text_at_caret("4")
	check(equation.text == "(27)ⁿ√(4)", "Reopened root index can be edited")
	_equation_key(equation, KEY_BACKSPACE)
	_equation_key(equation, KEY_DELETE)
	check(equation.text == "27", "Delete removes an empty root index and keeps the radicand")
	equation.text = "(3/2)"
	check(_tall_delimiters(equation.plan) == 2, "Live parentheses span the fraction")
	check(_tall_delimiters(Layout.build(equation.text,font,24)) == 2, "Saved parentheses span the fraction")
	equation.text = "[3/2]"
	check(_tall_delimiters(equation.plan) == 2, "Live square brackets span the fraction")
	annotation.finish_inline_edit(false)
	var item: Dictionary=annotation.items[0]
	var extent := Annotations.measure(item.text,item.font_size,annotation._item_font(item),true)
	var bounds: Vector2=annotation._bounds(item,extent)
	var handle: Vector2=annotation._handles(bounds).rotate
	var pivot: Vector2=item.position*annotation.size+handle.rotated(item.angle)
	var press := InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	press.position=pivot
	annotation._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position=pivot+Vector2(65,15)
	annotation._gui_input(motion)
	check(not is_equal_approx(item.angle,.2) and pivot.is_equal_approx(item.position*annotation.size+handle.rotated(item.angle)),"rotation keeps the handle fixed")
	press.pressed=false
	annotation._gui_input(press)
	press.pressed=true
	var bottom: Vector2=annotation._handles(bounds).bottom
	press.position=item.position*annotation.size+bottom.rotated(item.angle)
	annotation._gui_input(press)
	motion.position=press.position+Vector2(0,90).rotated(item.angle)
	annotation._gui_input(motion)
	check(is_equal_approx(float(item.get("box_height",0.0)),bounds.y+90),"bottom handle resizes a rotated annotation vertically")
	press.pressed=false
	annotation._gui_input(press)
	annotation.update_selected("baked",true)
	check(annotation.items[0].baked and annotation.items[0].text=="(a/b)^2","bake preserves source")
	annotation.set_tool("answer");check(annotation.tool=="answer","tool deselection")
	var ink: Variant=Ink.new();ink.size=Vector2(780,1100);root.add_child(ink)
	check(not is_instance_valid(ink.rasterizer),"blank paper does not allocate a native stroke renderer")
	ink.pencil_hardness=0.25;ink.pencil_opacity=0.4;ink.pencil_width=6.0;ink.current=[Vector2(0.1,0.2),Vector2(0.3,0.4)];ink.finish()
	check(ink.strokes.size()==1 and is_equal_approx(float(ink.strokes[0].hardness),0.25) and is_equal_approx(float(ink.strokes[0].opacity),0.4),"ink stroke stores actual brush properties")
	ink.eraser_radius=20.0;ink.erase_at(Vector2(156,330));check(ink.strokes.size()==2,"eraser preserves both ends of a cut stroke")
	if ink.strokes.size()==2:
		check(ink.strokes.front().points.front()==Vector2(.1,.2) and ink.strokes.back().points.back()==Vector2(.3,.4),"erase preserves original endpoints")
	var samples := PackedVector2Array([Vector2(.2,.5),Vector2(.8,.5),Vector2(.2,.5)])
	var single := PackedVector2Array([Vector2(.2,.5),Vector2(.8,.5)])
	for hardness in [0.0,.25,.5,.75,1.0]:
		for width in [3.0,12.0,24.0,32.0]:
			var repeated_mask: Dictionary=ink.rasterize_stroke(samples,Vector2(780,1100),width,hardness)
			var single_mask: Dictionary=ink.rasterize_stroke(single,Vector2(780,1100),width,hardness)
			var ready: bool=is_instance_valid(ink.rasterizer) and is_instance_valid(repeated_mask.get("texture")) and is_instance_valid(single_mask.get("texture"))
			check(ready,"first rasterization initializes the native renderer and produces textures")
			if not ready:continue
			var painted: Image=repeated_mask.texture.get_image()
			var reference: Image=single_mask.texture.get_image()
			var readable := is_instance_valid(painted) and is_instance_valid(reference) and not painted.is_empty() and not reference.is_empty()
			check(readable,"stroke textures contain readable image data")
			if not readable:continue
			check(painted.get_data()==reference.get_data(),"retracing within one stroke leaves coverage unchanged")
			var center := painted.get_pixel(painted.get_width()/2,painted.get_height()/2)
			check(center.r==1.0 and center.g==1.0 and center.b==1.0 and center.a>.4,"mask preserves color and brush center")
	# Real pencil gesture: a curved preview becomes a two-point line as soon as
	# Shift is pressed, then returns to freehand from the constrained endpoint.
	ink.strokes.clear()
	var down := InputEventMouseButton.new()
	down.button_index=MOUSE_BUTTON_LEFT
	down.pressed=true
	down.position=ink.size*Vector2(.1,.1)
	ink._gui_input(down)
	var draw_motion := InputEventMouseMotion.new()
	draw_motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	draw_motion.position=ink.size*Vector2(.2,.4)
	ink._gui_input(draw_motion)
	draw_motion.position=ink.size*Vector2(.3,.2)
	ink._gui_input(draw_motion)
	check(ink.current.size()==3,"freehand retains corners")
	var shift := InputEventKey.new()
	shift.keycode=KEY_SHIFT;shift.pressed=true
	ink._input(shift)
	check(ink.current.size()==2,"Shift straightens a stroke without additional motion")
	draw_motion.shift_pressed=true
	draw_motion.position=ink.size*Vector2(.7,.7)
	ink._gui_input(draw_motion)
	check(ink.current.size()==2 and ink.current[0].is_equal_approx(Vector2(.1,.1)) and ink.current[1].is_equal_approx(Vector2(.7,.7)),"Shift preview tracks the original start and current pointer")
	# Rendering a live preview must retain its texture after _draw returns.
	ink.queue_redraw()
	await process_frame
	await process_frame
	check(ink._draw_textures.size()==1,"active preview owns its render texture")
	if not ink._draw_textures.is_empty():
		var preview_ref: WeakRef=weakref(ink._draw_textures.back())
		ink.masks.clear();ink.mask_bytes=0
		await process_frame
		check(is_instance_valid(preview_ref.get_ref()),"preview texture outlives draw callback and lookup cache")
		draw_motion.position=ink.size*Vector2(.8,.6)
		ink._gui_input(draw_motion)
		await process_frame
		await process_frame
		check(ink._draw_textures.size()==1 and is_instance_valid(ink._draw_textures.back()),"repeated preview replaces its resource without retaining old frames")
	draw_motion.shift_pressed=false
	draw_motion.position=ink.size*Vector2(.85,.5)
	ink._gui_input(draw_motion)
	check(ink.current.size()==3,"releasing Shift resumes freehand drawing")
	down.pressed=false
	down.position=ink.size*Vector2(.9,.55)
	ink._gui_input(down)
	check(ink.current.is_empty() and ink.strokes.size()==1 and ink.strokes[0].points.size()==4 and ink.strokes[0].points.back().is_equal_approx(Vector2(.9,.55)),"finished stroke preserves line and freehand tail")
	await process_frame
	await process_frame
	check(ink._draw_textures.size()==1,"committed stroke holds its texture")
	if not ink._draw_textures.is_empty():
		var completed_ref: WeakRef=weakref(ink._draw_textures[0])
		ink.masks.clear();ink.mask_bytes=0
		await process_frame
		check(is_instance_valid(completed_ref.get_ref()),"cache eviction cannot free a currently drawn stroke")
	# Shift held through release must persist exactly the two line endpoints.
	down.pressed=true;down.shift_pressed=true;down.position=ink.size*Vector2(.2,.3)
	ink._gui_input(down)
	draw_motion.shift_pressed=true;draw_motion.position=ink.size*Vector2(.5,.9)
	ink._gui_input(draw_motion)
	down.pressed=false;down.position=ink.size*Vector2(.6,.8)
	ink._gui_input(down)
	check(ink.strokes.back().points.size()==2 and ink.strokes.back().points.back().is_equal_approx(Vector2(.6,.8)),"straight stroke stores exact final endpoint")
	var wide_line := {"points":[Vector2(.1,.5),Vector2(.9,.5)],"color":"b94745","width":28.0}
	var fragments: Array=Ink.erase_area([wide_line],Vector2(.5,.75),Vector2(.015,.010),Vector2(.5,.25))
	check(fragments.size()==2,"fast eraser movement sweeps an uninterrupted gap")
	if fragments.size()==2:
		check(fragments[0].points[-1].x<.47 and fragments[1].points[0].x>.53,"eraser clips the edge of thick ink")
	var dense: Array=[]
	for row in 120:
		var y := .15 + row*.005
		dense.append({"points":[Vector2(.1,y),Vector2(.9,y)],"color":"263743","width":2.0})
	var dense_result: Array=Ink.erase_area(dense,Vector2(.5,.9),Vector2(.015,.01),Vector2(.5,.1))
	check(dense_result.size()==240,"eraser preserves more than one hundred fragments")
	var view := PaperViewport.new()
	root.add_child(view)
	view.size=Vector2(850,650)
	var page := Control.new()
	page.size=Vector2(780,1100)
	view.mount(page)
	for factor in [view.zoom,1.0,1.5,2.0]:
		view.restore(factor,(view.size-page.size*factor)*.5)
		var prior: Vector2=view.offset
		view.move_by(Vector2(30,-25))
		check(view.offset.x>prior.x and view.offset.y<prior.y,"paper pans both ways at %.2f zoom"%factor)
	view.restore(1.0,Vector2(1e6,-1e6))
	check(view.offset.x>view.size.x*.65 and view.offset.y<-page.size.y*.55,"viewport permits wide horizontal and vertical sweeps")
	check(view.offset.x<view.size.x and view.offset.y>-page.size.y,"paper retains a visible grab area")
	var drawer: Variant=Drawer.new();root.add_child(drawer);drawer.configure(Calculator.new());drawer.set_locked(true)
	var state: Dictionary=drawer.snapshot_state();drawer.set_locked(false);drawer.restore_state(state)
	check(drawer.locked and bool(drawer.snapshot_state().locked),"calculator pin state survives rebuild snapshot")
	var sheet := Worksheet.new()
	sheet.paper={"owner_name":"Student","lesson":true,"guide":true,"strokes":{},
		"project":{"title":"Guide","difficulty":0,"source":"Fixture","course_id":"ELM253",
			"guide_pages":[{"title":"Long lesson","text":"A long instruction with several words.\n".repeat(80)}]}}
	root.add_child(sheet)
	for i in 5:await process_frame
	check(sheet.size==Worksheet.PAPER_SIZE,"long lesson uses the standard paper size")
	var printed: MarginContainer=sheet.body.get_parent()
	check(printed.scale.y<1.0,"long legacy instructions fit within the fixed sheet")
	root.queue_free()
	print("PAPER_WORKSPACE_RESULT failures=%d"%failures.size())
	for failure in failures:push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _equation_key(equation: Control, key: Key, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	event.ctrl_pressed = ctrl
	equation._gui_input(event)

func _tall_delimiters(plan: Dictionary) -> int:
	var count := 0
	for command in plan.commands:
		if command.kind == "polyline" and command.points[-1].y - command.points[0].y >= plan.size.y - 3.0:
			count += 1
	return count
