extends SceneTree
## Deterministic fixtures exercise the actual production renderer, not an AI
## quality claim. Authored fixtures are not used by the runtime generator.
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const Spatial=preload("res://scripts/procedural_animation/spatial_document.gd")
const ElectronFixtures=preload("res://tests/campus/academics/acceptance_electron_fixtures.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("run")

func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error(message)

func run() -> void:
	create_timer(180.).timeout.connect(func():quit(1))
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/visual_regression_cases.json"))
	if not parsed is Array:quit(1);return
	# Exercise the exact transformer acceptance document on the same native
	# production canvas. The separate numerical test verifies its current,
	# flux, turns ratio and power relationships.
	var transformer: Dictionary=ElectronFixtures.loaded_transformer()
	parsed.append({"id":"transformer_loaded_labels","scene":transformer.presentation.elements[0].scene,"quality":true,"checks":[],"capture_times":[0.,1.,2.]})
	var native:=DisplayServer.get_name()!="headless" and OS.get_environment("LABVOLT_CAPTURE_VISUALS")=="1"
	var destination:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(960,520)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var canvas:=Canvas.new()
	viewport.add_child(canvas);canvas.size=Vector2(960,520)
	var sheet:=Image.create_empty(1200,880,false,Image.FORMAT_RGB8)
	sheet.fill(Color("0b2030"))
	var count:=0
	for fixture: Dictionary in parsed:
		var spec: Dictionary=fixture.scene
		var player:=Player.new()
		var compiled:=Document.compile(spec)
		check(compiled.ok,fixture.id+": compile "+str(compiled.get("error","")))
		if not compiled.ok:continue
		if fixture.get("quality",false):
			var quality:=Document.quality_report(spec)
			check(quality.ok,fixture.id+": generated scene quality "+JSON.stringify(quality.issues))
		check(player.load_scene(spec),fixture.id+": load")
		player.playing=false
		for assertion: Dictionary in fixture.checks:
			verify(player,assertion,fixture.id)
		var before: Image
		var change:=0
		for sample in 3:
			player.seek(float(fixture.get("capture_times",[float(spec.duration)*.04,float(spec.duration)*.5,float(spec.duration)*.96])[sample]))
			check(canvas.show_checkpoint(fixture.id,player.snapshot()),fixture.id+": checkpoint "+str(sample))
			canvas.set_focus_ids([])
			if native:
				for i in 4:await process_frame
				await RenderingServer.frame_post_draw
				var frame:=viewport.get_texture().get_image()
				check(not frame.is_empty(),fixture.id+": rendered "+str(sample))
				if frame.is_empty():continue
				frame.convert(Image.FORMAT_RGB8)
				if before!=null:change+=pixel_changes(before,frame)
				before=frame
				if not destination.is_empty():
					check(frame.save_png(destination.path_join(fixture.id+"_"+str(sample)+".png"))==OK,fixture.id+": save "+str(sample))
				var small:=frame.duplicate()
				small.resize(400,216,Image.INTERPOLATE_LANCZOS)
				sheet.blit_rect(small,Rect2i(0,0,400,216),Vector2i(sample*400,(count%4)*220))
		if native:
			check(change>20,fixture.id+": actual visual motion in artwork ("+str(change)+")")
		# The exact same state must restore after a seek to a later sample.
		player.seek(float(spec.duration)*.25)
		var first:=player.snapshot()
		player.seek(float(spec.duration)*.8);player.seek(float(spec.duration)*.25)
		check(is_equal_approx(float(first.time),float(player.snapshot().time)),fixture.id+": reversible clock")
		count+=1
		if native and (count%4==0 or count==parsed.size()):
			var number:=ceili(float(count)/4.)
			if not destination.is_empty():sheet.save_png(destination.path_join("contact_"+str(number)+".png"))
			# Bounded contact-sheet payload in CI logs enables visual inspection
			# without another generation request or exposing private content.
			var encoded:=Marshalls.raw_to_base64(sheet.save_jpg_to_buffer(.55))
			for offset in range(0,encoded.length(),3000):
				print("VISUAL_CONTACT ",number," ",offset," ",encoded.substr(offset,3000))
			sheet.fill(Color("0b2030"))
	check(count==parsed.size(),"All fixture scenes rendered")
	viewport.queue_free()
	print("VISUAL_REGRESSION ","PASS" if failures.is_empty() else "FAIL"," fixtures=",count," checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)

func pixel_changes(a: Image,b: Image) -> int:
	var changed:=0
	for y in range(95,470,8):
		for x in range(15,945,8):
			var p:=a.get_pixel(x,y);var q:=b.get_pixel(x,y)
			if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>.20:changed+=1
	return changed

func verify(player: RefCounted,a: Dictionary,name: String) -> void:
	player.seek(float(a.get("t",0.)))
	var ok:=false
	match str(a.kind):
		"graph_value":
			var target:=Vector2(a.expected[0],a.expected[1])
			ok=(player.graph_cursor(player.objects[a.id]) as Vector2).is_equal_approx(target)
		"property":ok=is_equal_approx(float(player.property(player.objects[a.id],str(a.property))),float(a.expected))
		"sample":ok=is_equal_approx(float(player.sample(str(a.id),float(a.u))),float(a.expected))
		"same_pose":ok=player.object_pose(player.objects[a.a]).transform==player.object_pose(player.objects[a.b]).transform
		"same_pose_angle","different_pose_angle":
			var first: Transform2D=player.object_pose(player.objects[a.a]).transform
			var second: Transform2D=player.object_pose(player.objects[a.b]).transform
			ok=is_equal_approx(first.get_rotation(),second.get_rotation())
			if a.kind=="different_pose_angle":ok=not ok
		"anchor_offset":
			var p: Transform2D=player.object_pose(player.objects[a.a]).transform
			var q: Transform2D=player.object_pose(player.objects[a.b]).transform
			ok=(p.origin-q.origin).is_equal_approx(Vector2(a.offset[0],a.offset[1]))
		"near_outline":
			var point: Transform2D=player.object_pose(player.objects[a.a]).transform
			var pose: Transform2D=player.object_pose(player.objects[a.b]).transform
			var local:=pose.affine_inverse()*point.origin
			if player.compiled.paths.has(a.b):
				var points: PackedVector2Array=player.path_geometry(str(a.b)).points
				var distance:=INF
				for index in range(1,points.size()):
					distance=minf(distance,local.distance_to(Geometry2D.get_closest_point_to_segment(local,points[index-1],points[index])))
				ok=distance<2.
		"spatial_channel":
			var region: Dictionary=player.compiled.spatial_scenes.get(a.region,{})
			var node: Dictionary=region.get("indexed",{}).get(a.node,{})
			if not node.is_empty():
				ok=is_equal_approx(Spatial.sample(node,region.programs[node.id],str(a.channel),player.inputs,player.clock,0.),float(a.expected))
		"graph_property":
			var value: Vector2=player.graph_cursor(player.objects[a.graph])
			ok=is_equal_approx(value.y,float(player.property(player.objects[a.id],a.property)))
	check(ok,name+": "+JSON.stringify(a))
