extends SceneTree
## Native rendering of real board geometry at seated viewing distances.
## Isolated scene: this does not simulate the complete classroom or teacher AI.
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
var output:=""
func _initialize() -> void:run.call_deferred()
func box(parent: Node,position: Vector3,size: Vector3,color: Color) -> MeshInstance3D:
	var mesh:=MeshInstance3D.new();var shape:=BoxMesh.new();shape.size=size;mesh.mesh=shape
	var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=.95
	mesh.material_override=material;mesh.position=position;parent.add_child(mesh);return mesh
func save(name: String,board: Node) -> void:
	for index in 8:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(output+"/"+name+".png")==OK)
	assert(board.viewport.get_texture().get_image().save_png(output+"/"+name+"-ink.png")==OK)
func run() -> void:
	output=OS.get_environment("LABVOLT_BOARD_RENDER_OUTPUT")
	assert(not output.is_empty() and DirAccess.make_dir_recursive_absolute(output)==OK)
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
	var board:=Board.new();world.add_child(board)
	board.mount_on_whiteboard(Vector3(0,2.18,.06),Vector3.BACK,Vector2(5.7,2.55));board.set_room_active(true)
	var note: Dictionary={}
	var examples: Array[String]=["Current is charge per second.","Voltage is energy per charge.","Resistance opposes current.","I = V/R"]
	for index in examples.size():
		note=State.prepare_note(note,"native_"+str(index),0,{"type":"write_board","board_text":examples[index],"objective_curriculum":true,"teacher_id":"mr_bro","board_region":Rect2(40,400,1520,270)},0.)
		assert(not note.is_empty())
	note.finish_at=0.
	board.show_board_note(note)
	board.show_event_content("ELM253","Predict the current",{"text":"A 12 V source supplies a 6 Ω resistor.\nWhat happens to the current if the resistance becomes 3 Ω?\nExplain your prediction before calculating."},"Choose in the classroom UI")
	var camera:=Camera3D.new();camera.fov=60.;world.add_child(camera);camera.current=true
	camera.position=Vector3(.7,1.35,6.5);camera.look_at(Vector3(0,2.05,0))
	await save("seated-seven-metres",board)
	camera.position=Vector3(-1.6,1.35,9.5);camera.look_at(Vector3(0,2.05,0))
	await save("seated-ten-metres",board)
	var report:={"scope":"Native isolated physical board renderer, seated eye height 1.35m; not Main or live AI","view_distances_m":[6.5,9.5],"objects":note.objects.size(),"layout":board.layout_diagnostic,"renderer":"OpenGL software"}
	var file:=FileAccess.open(output+"/board-native.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"\t"));file.close()
	print("BOARD_MEASURED_RENDER PASS ",JSON.stringify(report))
	world.queue_free();await process_frame;quit(0)
