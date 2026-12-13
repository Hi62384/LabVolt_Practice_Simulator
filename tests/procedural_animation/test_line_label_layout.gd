extends SceneTree
const Document=preload("res://scripts/procedural_animation/document.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const VisualLayout=preload("res://scripts/procedural_animation/visual_layout.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
var checks: int=0
var failures: Array[String]=[]
func _initialize() -> void:call_deferred("run")
func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);push_error(message)

static func fixture(kind: String="line") -> Dictionary:
	var shape: Dictionary={"id":"wire","type":"line","x":100.,"y":240.,"width":660.,"height":0.,"color":"46dfc1","stroke":5.}
	if kind=="path":shape={"id":"wire","type":"path","x":100.,"y":240.,"points":[[0.,0.],[660.,0.]],"color":"46dfc1","stroke":5.}
	return {"version":2,"title":"Wire and label placement","duration":4.,"objects":[shape,{"id":"caption","type":"text","text":"Current reading","x":340.,"y":250.,"font":26.,"color":"e2edf4"}]}

static func polarity_fixture(cross_glyph: bool=false) -> Dictionary:
	return {"version":2,"title":"Terminal ink and background padding","duration":4.,"objects":[
		{"id":"source","type":"component","symbol":"ac_source","x":480.,"y":300.,"origin":"center","rotation":90.,"width":120.,"height":60.,"polarity":0.,"color":"e2edf4"},
		{"id":"wire","type":"line","x":450. if cross_glyph else 480.,"y":224. if cross_glyph else 240.,"width":80.,"height":0.,"stroke":3.,"color":"46dfc1"}
	]}

func issues_at(scene: Dictionary,at: float=0.) -> Array:
	var player:=Playback.new()
	check(player.load_scene(scene),"Layout regression scene compiles")
	if player.scene.is_empty():return []
	player.seek(at)
	return VisualLayout.sample_issues(VisualLayout.sample(player,Transform2D.IDENTITY,Rect2(0.,76.,960.,427.)))

func obstructed(scene: Dictionary,at: float=0.) -> bool:
	return issues_at(scene,at).any(func(issue):return issue.code=="label_ink_obstruction")

func test_lines_and_paths() -> void:
	for kind in ["line","path"]:
		var scene: Dictionary=fixture(kind)
		check(obstructed(scene),"Visible "+kind+" through text is detected")
		scene.objects[0].bindings={"progress":"clampf(t/4,0,1)"}
		check(not obstructed(scene,0.) and not obstructed(scene,1.),"Unrevealed "+kind+" does not obstruct future labels")
		check(obstructed(scene,4.),"Revealed "+kind+" through the same text is detected")
	var empty: Dictionary=fixture("path")
	empty.objects[0].points=[[0.,0.],[0.,180.],[660.,180.],[660.,0.]]
	empty.objects[0].y=160.
	check(not obstructed(empty),"Label in empty route bounding-box area is unobstructed")
	var morph: Dictionary=fixture("path")
	morph.objects[0].points=[[0.,80.],[660.,80.]]
	morph.objects[0].tracks={"points":[[0.,[[0.,80.],[660.,80.]]],[4.,[[0.,0.],[660.,0.]]]]}
	check(not obstructed(morph,0.) and obstructed(morph,4.),"Morphing paths use current rendered geometry")
	var connected: Dictionary={"version":2,"title":"Connected wire label","duration":4.,"objects":[{"id":"a","type":"group","x":100.,"y":240.,"sockets":{"tip":[0.,0.]}},{"id":"b","type":"group","x":760.,"y":240.,"sockets":{"tip":[0.,0.]}},{"id":"wire","type":"path","stroke":5.,"connection":{"from":{"object":"a","socket":"tip"},"to":{"object":"b","socket":"tip"}}},{"id":"caption","type":"text","text":"Current reading","x":340.,"y":250.,"font":26.}]}
	check(obstructed(connected),"Dynamic terminal connection paths participate in label obstruction")
	var curved: Dictionary=fixture("path")
	curved.objects[0].erase("points")
	curved.objects[0].curve_mode="cubic";curved.objects[0].curve=[[0.,0.],[200.,0.],[460.,0.],[660.,0.]]
	check(obstructed(curved),"Canonical sampled Bezier curves participate in obstruction")
	var dense: Dictionary=fixture("path")
	dense.objects[0].points=[];dense.objects[0].stroke=.5;dense.objects[1].x=100.
	for index in 64:dense.objects[0].points.append([float(index),0.])
	check(obstructed(dense),"Dense paths cannot evade obstruction tolerance by splitting one visible stroke into tiny segments")
	var value: Dictionary=fixture()
	value.objects[1]={"id":"caption","type":"value","text":"Voltage sum","x":340.,"y":310.,"font":30.,"value":12.,"unit":"V"}
	value.objects[0].y=258.
	check(obstructed(value),"A wire through a value caption is detected independently of its number")
	var font: Font=ThemeDB.fallback_font
	var caption_bottom:=310.-30.-12.+font.get_descent(20)
	var number_top:=310.-font.get_ascent(30)
	value.objects[0].stroke=1.
	check(number_top-caption_bottom>1.,"Value fixture has a real visible gap wider than the wire")
	value.objects[0].y=(caption_bottom+number_top)*.5
	check(not obstructed(value),"Empty gap between value caption and number is not treated as ink")
	var partial: Dictionary=fixture()
	partial.objects[1].text="A long future description";partial.objects[1].progress=0.1
	partial.objects[0].x=500.;partial.objects[0].width=100.
	check(not obstructed(partial),"Unrevealed text suffix does not falsely obstruct a line")
	var repaired: Dictionary=VisualLayout.repair_labels(fixture())
	check(repaired.ok and not repaired.repairs.is_empty(),"Engine can repair the actual wire/text collision with one stable offset")
	if repaired.ok:
		check(not obstructed(repaired.scene),"Deterministic relocation removes the line obstruction")
		check(repaired.scene.objects[1].font==26.,"Repair preserves readable font size")
		check(repaired.scene.objects[0]==fixture().objects[0],"Repair does not alter electrical geometry")
	var negative: Dictionary=fixture();negative.objects[0].x=760.;negative.objects[0].width=-660.
	check(obstructed(negative),"Signed line endpoints keep the actual obstruction geometry")
	var rotated: Dictionary=fixture()
	rotated.objects=[{"id":"g","type":"group","x":100.,"y":150.,"rotation":25.,"scale":1.2},rotated.objects[0],rotated.objects[1]]
	rotated.objects[1].parent="g";rotated.objects[1].x=0.;rotated.objects[1].y=0.
	rotated.objects[2].parent="g";rotated.objects[2].x=200.;rotated.objects[2].y=10.
	check(obstructed(rotated),"Nested rotated/scaled line and text use their actual transforms")
	var clipped: Dictionary=fixture()
	clipped.objects=[{"id":"g","type":"group","clip":[0.,0.,160.,100.],"x":100.,"y":200.},clipped.objects[0],clipped.objects[1]]
	clipped.objects[1].parent="g";clipped.objects[1].x=0.;clipped.objects[1].y=40.
	check(not obstructed(clipped),"A path portion outside its parent clip does not obstruct text")
	for kind in ["line","path"]:
		var dashed: Dictionary=fixture(kind)
		dashed.objects[0].dash=true
		if kind=="line":dashed.objects[0].width=60.
		else:dashed.objects[0].points=[[0.,0.],[60.,0.]]
		dashed.objects[1].text="I";dashed.objects[1].font=18.;dashed.objects[1].x=116.
		check(not obstructed(dashed),"An actual "+kind+" dash gap does not count as visible stroke")
		dashed.objects[1].x=104.
		check(obstructed(dashed),"An actual "+kind+" dash crossing text is detected")
		if kind=="line":dashed.objects[0].width=24.
		else:dashed.objects[0].points=[[0.,0.],[24.,0.]]
		dashed.objects[1].x=116.
		check(obstructed(dashed),"Aligned short "+kind+" dash endpoints match native full-span rendering")

func test_background_order() -> void:
	var background: Dictionary=fixture()
	background.objects[1].label_background="0b2030";background.objects[1].label_padding=4.
	check(not obstructed(background),"Opaque foreground label masks the underlying wire")
	background.objects[0].layer=9.
	check(obstructed(background),"Wire drawn after the label still obstructs its opaque background")
	background.objects[0].erase("layer");background.objects[1].label_background="0b203080"
	check(obstructed(background),"Translucent label background does not falsely claim complete masking")
	background.objects[1].label_background="0b2030";background.objects[1].alpha=0.5
	check(obstructed(background),"Faded opaque label is no longer an opaque occluder")
	var grouped: Dictionary=fixture()
	grouped.objects=[{"id":"g","type":"group","layer":10.},grouped.objects[0],grouped.objects[1]]
	grouped.objects[1].parent="g";grouped.objects[2].label_background="0b2030"
	check(obstructed(grouped),"Inherited group layer determines actual foreground wire order")
	var value: Dictionary=fixture()
	value.objects[1]={"id":"caption","type":"value","text":"Voltage sum","x":340.,"y":310.,"font":30.,"value":12.,"unit":"V","label_background":"0b2030"}
	value.objects[0].y=258.
	check(not obstructed(value),"Actual opaque value-caption background masks an earlier wire")
	check(not obstructed(polarity_fixture()),"Wire in unused terminal font padding does not obstruct the actual polarity glyph")
	check(obstructed(polarity_fixture(true)),"Wire crossing actual terminal glyph ink still fails")

func count_green(image: Image,rect: Rect2i) -> int:
	var result: int=0
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var color: Color=image.get_pixel(x,y)
			if color.r<.5 and color.g>.7 and color.b>.55:result+=1
	return result

func capture_native() -> void:
	if DisplayServer.get_name()=="headless" or OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1":return
	var destination: String=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	var viewport:=SubViewport.new();viewport.size=Vector2i(960,520);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(viewport)
	var canvas:=Canvas.new();canvas.size=Vector2(960,520);canvas.show_progress=false;viewport.add_child(canvas)
	var base: Dictionary=fixture()
	var opaque: Dictionary=fixture();opaque.objects[1].label_background="0b2030"
	var above: Dictionary=opaque.duplicate(true);above.objects[0].layer=9.
	var results: Array=[]
	for entry in [{"name":"wire-crossing-label","scene":base,"visible":true},{"name":"opaque-foreground-label","scene":opaque,"visible":false},{"name":"wire-above-label","scene":above,"visible":true},{"name":"polarity-font-padding","scene":polarity_fixture(),"visible":false,"region":Rect2i(474,216,12,17)},{"name":"polarity-glyph-crossing","scene":polarity_fixture(true),"visible":true,"region":Rect2i(474,216,12,17)}]:
		var player:=Playback.new();check(player.load_scene(entry.scene),"Native occlusion fixture compiles");player.playing=false
		check(canvas.show_checkpoint(entry.name,player.snapshot()),"Native canvas accepts scene")
		for tick in 3:await process_frame
		await RenderingServer.frame_post_draw
		var image:=viewport.get_texture().get_image()
		check(not image.is_empty(),"Actual native label/line pixels captured")
		if image.is_empty():continue
		var green: int=count_green(image,entry.get("region",Rect2i(345,238,155,5)))
		check(green>20 if entry.visible else green==0,"Actual foreground/background raster order agrees with obstruction evidence")
		if not destination.is_empty():check(image.save_png(destination.path_join(entry.name+".png"))==OK,"Native overlap evidence saved")
		var obstruction:=obstructed(entry.scene)
		check(obstruction==entry.visible,"Sampled obstruction agrees with actual native wire pixels in the text region")
		results.append({"name":entry.name,"visible_wire_pixels":green,"obstruction":obstruction})
	if not destination.is_empty():
		var file:=FileAccess.open(destination.path_join("line-label-evidence.json"),FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify({"native":true,"cases":results},"\t"));file.close()
	viewport.queue_free();await process_frame

func run() -> void:
	create_timer(40.).timeout.connect(func():quit(1))
	test_lines_and_paths()
	test_background_order()
	await capture_native()
	print("LINE_LABEL_LAYOUT "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks)+" failures="+JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
