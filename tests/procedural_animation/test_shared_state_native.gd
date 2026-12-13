extends SceneTree
## Production-rendered agreement. This fixture is never a runtime fallback.
## Pixel checks use independently calculated physical phases and coordinates.
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const Graph=preload("res://scripts/procedural_animation/graph_geometry.gd")
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:call_deferred("run")
func check(value: bool,label: String) -> void:
	checks+=1
	if not value:failures.append(label);push_error(label)

static func fixture() -> Dictionary:
	return {"version":2,"title":"One current: circuit and graph","duration":8.,"derived":{"current":{"expression":"sin(tau*sim_t/4)","unit":"A"},"polarity":{"expression":"signf(current)"}},"simulation":{"clock":"presentation","period":4.,"label":"Slowed illustrative AC cycle"},"objects":[
		{"id":"source","type":"component","symbol":"ac_source","x":140,"y":230,"width":120,"height":70,"rotation":90,"origin":"center","color":"e2edf4","bindings":{"polarity":"polarity"}},
		{"id":"resistor","type":"component","symbol":"resistor","x":410,"y":230,"width":120,"height":70,"rotation":90,"origin":"center","color":"e2edf4"},
		{"id":"upper","type":"path","stroke":4,"color":"82c8dc","connection":{"from":{"object":"source","socket":"terminal_a"},"to":{"object":"resistor","socket":"terminal_a"}}},
		{"id":"lower","type":"path","stroke":4,"color":"82c8dc","connection":{"from":{"object":"source","socket":"terminal_b"},"to":{"object":"resistor","socket":"terminal_b"}}},
		{"id":"current","type":"arrow","x":275,"y":170,"height":0,"stroke":7,"color":"46dfc1","bindings":{"width":"100*current"},"quantity":{"name":"current","channel":"vector_x","scale":100,"unit":"A"}},
		{"id":"current_label","type":"text","text":"current","x":225,"y":125,"font":26,"color":"46dfc1"},
		{"id":"source_label","type":"text","text":"AC source","x":75,"y":350,"font":26},
		{"id":"load_label","type":"text","text":"resistor","x":365,"y":350,"font":26},
		{"id":"reading","type":"value","x":230,"y":430,"font":34,"unit":"A","bindings":{"value":"current"},"quantity":{"name":"current","channel":"value","unit":"A"}},
		{"id":"graph","type":"graph","x":480,"y":100,"width":450,"height":380,"x_min":0,"x_max":4,"y_min":-1.2,"y_max":1.2,"x_label":"time (s)","y_label":"current (A)","color":"46dfc1","stroke":3,"model":{"quantity":"current","argument":"sim_t"},"marker":{"color":"ff8184","radius":7,"guide":true}}
	],"topology":{"closed":true,"components":["source","resistor"],"connections":["upper","lower"]}}

func count_color(image: Image,point: Vector2,radius: int,kind: String) -> int:
	var matches:=0
	for y in range(maxi(0,roundi(point.y)-radius),mini(image.get_height(),roundi(point.y)+radius+1)):
		for x in range(maxi(0,roundi(point.x)-radius),mini(image.get_width(),roundi(point.x)+radius+1)):
			var ink:=image.get_pixel(x,y)
			if kind=="marker" and ink.r>.8 and ink.g<.7 and ink.b<.7:matches+=1
			elif kind=="current" and ink.r<.4 and ink.g>.7 and ink.b>.55:matches+=1
			elif kind=="connection" and ink.r>.45 and ink.g>.65 and ink.b>.65:matches+=1
	return matches

func minus_bounds(image: Image,point: Vector2,radius: int) -> Rect2:
	var bounds:=Rect2();var found:=false
	for y in range(maxi(0,roundi(point.y)-radius),mini(image.get_height(),roundi(point.y)+radius+1)):
		for x in range(maxi(0,roundi(point.x)-radius),mini(image.get_width(),roundi(point.x)+radius+1)):
			var ink:=image.get_pixel(x,y)
			if ink.r>.4 and ink.r<.65 and ink.g>.65 and ink.b>.7:
				bounds=bounds.expand(Vector2(x,y)) if found else Rect2(Vector2(x,y),Vector2.ONE)
				found=true
	return bounds

func run() -> void:
	var spec:=fixture()
	check(Document.numerical_report(spec).ok,"Native fixture passes independent numerical relationships")
	var player:=Player.new()
	check(player.load_scene(spec),"Native shared-state scene loads")
	player.playing=false
	var native:=DisplayServer.get_name()!="headless" and OS.get_environment("LABVOLT_CAPTURE_VISUALS")=="1"
	var destination:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	var evidence: Array=[]
	var viewport:=SubViewport.new();viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var canvas:=Canvas.new();viewport.add_child(canvas)
	for dimensions in [Vector2i(960,520),Vector2i(1280,720),Vector2i(800,600)]:
		viewport.size=dimensions;canvas.size=Vector2(dimensions)
		for at in [1.,2.,3.,4.]:
			player.seek(at,at)
			var expected:=sin(TAU*float(at)/4.)
			check(canvas.show_checkpoint("shared-state",player.snapshot()),"Production checkpoint accepted")
			var cursor: Vector2=canvas.player.graph_cursor(canvas.player.objects.graph)
			check(absf(cursor.x-fposmod(float(at),4.))<.0001 and absf(cursor.y-expected)<.0001,"Actual graph cursor is at the independent current phase")
			if not native:continue
			for _frame in 3:await process_frame
			await RenderingServer.frame_post_draw
			var frame:=viewport.get_texture().get_image()
			check(not frame.is_empty(),"Native renderer produced shared-state frame")
			if frame.is_empty():continue
			var transform: Transform2D=canvas.artwork.get_global_transform()
			# Compute the expected graph pixel from the documented graph domain,
			# not from the marker's own cursor evaluator.
			var marker:=transform*Graph.point(canvas.player.objects.graph,Vector2(fposmod(float(at),4.),expected))
			var marker_pixels:=count_color(frame,marker,7,"marker")
			check(marker_pixels>=6,"Rendered marker sits on the independent positive/zero/negative phase")
			var tip:=transform*Vector2(275.+100.*expected,170.)
			var arrow_pixels:=count_color(frame,tip,5,"current")
			check(arrow_pixels>=3 if absf(expected)>.01 else arrow_pixels==0,"Rendered current arrow has correct signed endpoint and vanishes at zero")
			for x in [140.,410.]:
				for y in [170.,290.]:check(count_color(frame,transform*Vector2(x,y),4,"connection")>=3,"Rendered wire contacts rotated component terminal")
			if absf(expected)>.01:
				var minus_center:=transform*Vector2(140.,306. if expected>0. else 154.)
				var glyph:=minus_bounds(frame,minus_center,roundi(11.*transform.x.length()))
				check(glyph.size.x>glyph.size.y*2. and glyph.size.x>=6.,"Rotated source retains a horizontal readable minus sign")
			var filename:="current_%dx%d_t%d.png"%[dimensions.x,dimensions.y,int(at)]
			if not destination.is_empty():check(frame.save_png(destination.path_join(filename))==OK,"Native frame saved")
			evidence.append({"image":filename,"viewport":[dimensions.x,dimensions.y],"time":at,"expected_current":expected,"graph_cursor":[cursor.x,cursor.y],"marker_pixel":[marker.x,marker.y],"arrow_endpoint_pixel":[tip.x,tip.y],"marker_pixels":marker_pixels,"arrow_pixels":arrow_pixels,"state":canvas.player.diagnostic_sample()})
	if native and not destination.is_empty():
		var file:=FileAccess.open(destination.path_join("shared_state_evidence.json"),FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify({"native":true,"provider_calls":0,"frames":evidence,"relationships":Document.relationship_report(spec)},"\t"));file.close()
	viewport.queue_free()
	print("SHARED_STATE_NATIVE ","PASS" if failures.is_empty() else "FAIL"," native=",native," checks=",checks," failures=",JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
