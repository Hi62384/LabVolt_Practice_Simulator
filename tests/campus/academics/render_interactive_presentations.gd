extends SceneTree
## Native rendering of production presentation/board code at seated distance.
## This fixture does not stand in for the separate full-Main gameplay run.
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
var output:=""
var board: Node3D
var activity: Dictionary={"phase":"lesson"}
var manifest: Array=[]
func _initialize() -> void:run.call_deferred()
func source_case(course: String,week: int,title: String) -> Dictionary:
	var source:=Sources.build(Provider.new().lesson(course,week,"lecture",420,2,147),{"course_id":course,"week":week,"kind":"lecture"})
	for fact: Dictionary in source.facts:
		if str(fact.get("title",""))!=title:continue
		return Slides.build({"index":0,"title":title,"trusted_facts":[fact]},{"concept_ids":[fact.id],"method":"explain","narration":fact.text})
	assert(false,"Native source fixture not found: "+course+" "+str(week)+" "+title)
	return {}
func box(parent: Node,position: Vector3,size: Vector3,color: Color) -> void:
	var mesh:=MeshInstance3D.new();var shape:=BoxMesh.new();shape.size=size;mesh.mesh=shape
	var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=.95
	mesh.material_override=material;mesh.position=position;parent.add_child(mesh)
func capture(name: String,slide: Dictionary,beat: int,at: float=0.) -> void:
	assert(slide.get("ok",false),str(slide.get("errors",[])))
	slide.id=name;slide.segment=0
	assert(Visuals.prepare_presentation(activity,slide,100.))
	for index in range(beat+1):assert(Visuals.apply_presentation_beat(activity,index,100.))
	for id: String in activity.get("presentation_playbacks",{}):
		Visuals.presentation_command(activity,id,{"op":"seek","value":at},100.)
		Visuals.presentation_command(activity,id,{"op":"pause"},100.)
	board.show_presentation_slide(State.visible_slide(activity,0))
	for index in 10:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(output+"/"+name+"-seated.png")==OK)
	assert(board.viewport.get_texture().get_image().save_png(output+"/"+name+"-board.png")==OK)
	manifest.append({"name":name,"title":slide.title,"beat":beat,"narration":slide.beats[beat].narration,"visible":activity.lecture_presentation_slide.visible_ids,"animation_time":at})
func run() -> void:
	output=OS.get_environment("LABVOLT_PRESENTATION_RENDER_OUTPUT")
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
	await capture("current-flow",Slides.compile(Content.authored({"id":"current","title":"Current and charge flow","text":"Count charge per second."}),0),3,3.)
	await capture("voltage",Slides.compile(Content.authored({"id":"voltage","title":"Voltage and energy","text":"Energy transferred per coulomb between two points."}),0),3)
	await capture("sine-wave",Slides.compile(Content.authored({"id":"ac","title":"Alternating current","text":"Sinusoidal AC changes direction."}),0),1,2.)
	var phase:=Slides.compile({"title":"Phase comparison","elements":[{"id":"demo","kind":"animation","scene":Content.sine_scene("phase")},{"id":"meaning","kind":"text","text":"Green: reference wave\nAmber: quarter-cycle lead\nSame amplitude and period"}],"beats":[{"id":"compare","narration":"The amber wave is one quarter of a cycle ahead of the green reference wave.","focus_ids":["demo.wave","demo.second_wave"],"reveal_ids":["demo","meaning"]}]},0)
	await capture("phase-comparison",phase,0,7.5)
	await capture("rms-average",Slides.compile(Content.authored({"id":"rms","title":"RMS meaning","text":"Heating in both directions."}),0),1)
	await capture("rms-working",Slides.compile(Content.authored({"id":"rms","title":"RMS meaning","text":"Heating in both directions."}),0),4)
	await capture("rms-result",Slides.compile(Content.authored({"id":"rms","title":"RMS meaning","text":"Heating in both directions."}),0),5)
	await capture("parallel-circuit",Slides.compile(Content.authored({"id":"parallel","title":"Parallel endpoints","text":"Branches share both endpoints."}),0),3)
	var math_fact:={"id":"line","title":"Linear function","text":"A straight line follows y = mx + b. The slope m tells how much y changes for each step in x."}
	var math:=Slides.build({"index":0,"title":"Linear functions","trusted_facts":[math_fact]},{"concept_ids":["line"],"method":"explain","narration":math_fact.text})
	await capture("linear-function",math,math.beats.size()-1)
	for fixture in [["offset-wave","MTH147",9,"Applying graphing, critical points and zeros"],["generated-wave","MTH147",9,"Worked application and interpretation"],["constrained-quadratic","MTH255",4,"Applying engineering constraints and quadratic extrema"],["triangle-ratios","MTH147",8,"Applying triangle ratios, angles and quadrants"],["power-triangle","ELM253",7,"Power triangle"],["matrix-minors","MTH147",4,"Three-by-three determinant signs"],["triangle-opposite","MTH147",8,"Opposite labels"],["triangle-ssa","MTH147",8,"Ambiguous side-side-angle"],["complex-roots","MTH255",2,"Applying de moivre powers and all roots"],["complex-rotations","MTH255",2,"Repeated rotations"]]:
		var prepared:=source_case(str(fixture[1]),int(fixture[2]),str(fixture[3]))
		await capture(str(fixture[0]),prepared,prepared.beats.size()-1,4. if str(fixture[0])=="complex-rotations" else 0.)
	var deactivation:=source_case("ETY155",9,"Zero voltage source")
	await capture("source-deactivation",deactivation,deactivation.beats.size()-1)
	for fixture in [["rational-domain","MTH147",6,"Worked application and interpretation"],["quartic-substitution","MTH255",4,"Applying transformations and quadratic systems"],["algebra-area","MTH147",2,"Applying polynomial products and division"],["successive-rotations","MTH255",5,"Rotating twice"],["digital-latch","DGS266",7,"Level-sensitive latch"],["digital-edge-storage","DGS266",7,"Edge-triggered storage"]]:
		var prepared:=source_case(str(fixture[1]),int(fixture[2]),str(fixture[3]))
		await capture(str(fixture[0]),prepared,prepared.beats.size()-1,4.)
	var bridge:=source_case("ELM253",10,"Bridge states")
	await capture("bridge-positive",bridge,bridge.beats.size()-1,1.)
	await capture("bridge-negative",bridge,bridge.beats.size()-1,4.)
	# Recovery cases use the actual generated course provider sources, not invented
	# numerical values or a visually similar surrogate.
	for fixture in [["signed-current","ETY155",9,"Applying linearity and source contributions"],["scientific-notation","MTH147",1,"Applying decimal place value and scientific notation"],["generated-scientific","MTH147",1,"Worked application and interpretation"],["complex-conversion","MTH255",1,"Worked application and interpretation"]]:
		var prepared:=source_case(str(fixture[1]),int(fixture[2]),str(fixture[3]))
		await capture(str(fixture[0])+"-working",prepared,maxi(0,prepared.beats.size()-2))
		await capture(str(fixture[0])+"-closing",prepared,prepared.beats.size()-1)
	# Use a mounted-board shoulder/reach fixture for final standalone question ink.
	# Full classroom tests independently exercise the real moving teacher.
	board.show_presentation_slide({})
	var reachable: Rect2=board.reachable_ink_region(Vector3(0,1.6,.4),.57)
	for shape in ["series","parallel"]:
		var name:="requested-"+str(shape)
		var command:={"op":"draw","id":name,"lesson_diagram":shape}
		var note:=State.prepare_note({},name,0,{"board_command":command,"board_region":reachable,"prefer_large_semantic":true},Time.get_unix_time_from_system())
		assert(not note.is_empty(),"Requested drawing does not fit mounted reach")
		note.finish_at=Time.get_unix_time_from_system()-1.
		board.show_board_note(note)
		for index in 10:await process_frame
		await RenderingServer.frame_post_draw
		assert(board.document_finished,"Completed requested ink did not settle")
		assert(root.get_texture().get_image().save_png(output+"/"+name+"-seated.png")==OK)
		assert(board.viewport.get_texture().get_image().save_png(output+"/"+name+"-board.png")==OK)
		manifest.append({"name":name,"title":"Requested "+str(shape)+" drawing","scope":"mounted-board shoulder/reach fixture","ink_size":str(note.objects[0].size),"reachable":str(reachable)})
	var file:=FileAccess.open(output+"/render-manifest.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"scope":"Production physical board renderer in isolated native scene; software OpenGL; 6.5 m seated camera","cases":manifest},"\t"));file.close()
	print("INTERACTIVE_PRESENTATION_RENDER PASS")
	world.queue_free();await process_frame;quit(0)
