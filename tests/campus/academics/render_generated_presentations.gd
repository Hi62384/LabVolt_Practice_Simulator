extends SceneTree
## Native production board rendering of independently authored test documents.
## We explicitly drive test cue/time inputs: this is not audible-speech evidence.
const Fixtures = preload("res://tests/campus/academics/generated_presentation_fixtures.gd")
const Board = preload("res://scripts/campus/academics/teaching_board.gd")
const Slides = preload("res://scripts/campus/academics/educational_slide.gd")
const Visuals = preload("res://scripts/campus/academics/classroom_visuals.gd")
const State = preload("res://scripts/campus/academics/lesson_board_state.gd")
var board: Node3D
var output := ""
var manifest: Array = []
var errors: Array[String] = []

func _initialize() -> void:run.call_deferred()

func box(parent: Node, position: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new();shape.size=size;mesh.mesh=shape
	var material := StandardMaterial3D.new();material.albedo_color=color;material.roughness=.95
	mesh.material_override=material;mesh.position=position;parent.add_child(mesh)

func run() -> void:
	output=OS.get_environment("LABVOLT_GENERATED_PRESENTATION_RENDER_OUTPUT")
	assert(not output.is_empty() and DirAccess.make_dir_recursive_absolute(output)==OK)
	root.size=Vector2i(1280,720)
	var world:=Node3D.new();root.add_child(world)
	var environment:=WorldEnvironment.new();var settings:=Environment.new()
	settings.background_mode=Environment.BG_COLOR;settings.background_color=Color("c5d2dc")
	settings.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;settings.ambient_light_color=Color.WHITE;settings.ambient_light_energy=.8
	environment.environment=settings;world.add_child(environment)
	var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-35,-30,0);light.light_energy=.7;world.add_child(light)
	box(world,Vector3(0,1.9,-.14),Vector3(12,4,.16),Color("d8e0e4"))
	box(world,Vector3(0,0,3),Vector3(12,.06,10),Color("76818c"))
	box(world,Vector3(0,2.18,-.025),Vector3(5.83,2.68,.10),Color("243b4b"))
	box(world,Vector3(0,2.18,.035),Vector3(5.7,2.55,.04),Color("f5f6f1"))
	board=Board.new();world.add_child(board)
	board.mount_on_whiteboard(Vector3(0,2.18,.06),Vector3.BACK,Vector2(5.7,2.55));board.set_room_active(true)
	var camera:=Camera3D.new();camera.fov=60.;world.add_child(camera);camera.current=true
	camera.position=Vector3(.7,1.35,6.5);camera.look_at(Vector3(0,2.05,0))
	for fixture in Fixtures.all():await capture_fixture(fixture)
	var file:=FileAccess.open(output+"/render-manifest.json",FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify({"scope":"Native production board and 6.5 m seated camera; deterministic test cue clock and mathematical probes, no live AI or audible speech","live_ai":false,"actual_audio":false,"cases":manifest,"errors":errors},"\t"));file.close()
	print("GENERATED_PRESENTATION_RENDER ","PASS" if errors.is_empty() else "FAIL"," (",manifest.size()," compositions)")
	world.queue_free();await process_frame;quit(0 if errors.is_empty() else 1)

func capture_fixture(fixture: Dictionary) -> void:
	var compiled:=Slides.build(fixture.stage,fixture.item)
	if not compiled.get("ok",false):errors.append(str(fixture.name)+": "+str(compiled.get("errors",[])));return
	compiled.id=fixture.name;compiled.segment=0
	var activity: Dictionary={"phase":"lesson"}
	if not Visuals.prepare_presentation(activity,compiled,100):errors.append("Cannot prepare "+str(fixture.name));return
	var samples: Array=[]
	var hashes: Array=[]
	for index in fixture.capture_times.size():
		var at:=float(fixture.capture_times[index])
		for id: String in activity.presentation_playbacks:
			Visuals.presentation_command(activity,id,{"op":"seek","value":at},100+at)
		if not Visuals.apply_presentation_beat(activity,index,100+at):errors.append("Cannot apply fixture beat "+str(fixture.name)+":"+str(index));return
		for id: String in activity.presentation_playbacks:Visuals.presentation_command(activity,id,{"op":"pause"},100+at)
		board.show_presentation_slide(State.visible_slide(activity,0))
		for frame in 8:await process_frame
		await RenderingServer.frame_post_draw
		var image: Image=board.viewport.get_texture().get_image()
		var filename:=str(fixture.name)+"-beat-"+str(index)+"-board.png"
		assert(image.save_png(output+"/"+filename)==OK)
		hashes.append(hash(image.get_data()))
		if index==fixture.capture_times.size()-1:assert(root.get_texture().get_image().save_png(output+"/"+str(fixture.name)+"-seated.png")==OK)
		var players: Dictionary={}
		for id: String in activity.presentation_playbacks:
			var player: RefCounted=activity.presentation_playbacks[id]
			var poses: Dictionary={}
			for object: Dictionary in player.scene.objects:
				var pose: Dictionary={"visible":player.visible_at_time(object),"x":player.property(object,"x"),"y":player.property(object,"y"),"width":player.property(object,"width"),"height":player.property(object,"height"),"alpha":player.property(object,"alpha"),"value":player.property(object,"value")}
				if object.type=="particles":
					pose.particles=[]
					for sample: Dictionary in player.particle_samples(object):pose.particles.append({"x":sample.position.x,"y":sample.position.y,"visible":sample.visible})
				poses[object.id]=pose
			players[id]={"time":player.clock,"measurements":player.measurements.duplicate(true),"objects":poses}
		samples.append({"beat":index,"narration":compiled.beats[index].narration,"time":at,"png":filename,"players":players,"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.0})
	if hashes.size()>1 and hashes.all(func(value):return value==hashes[0]):errors.append("No visible change across fixture frames: "+str(fixture.name))
	manifest.append({"name":fixture.name,"course":fixture.course,"week":fixture.week,"concept_ids":fixture.item.concept_ids,"evidence_kind":"fixture","presentation":fixture.presentation,"samples":samples,"rendered_frames_change":not hashes.all(func(value):return value==hashes[0])})
