extends SceneTree
## Native, real Main scene and authored instructor rig. No OpenAI calls.
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
var game: Node
var room:="ety155_lecture"
var output:=""
var capture: Camera3D
var errors: Array[float]=[]

func _initialize() -> void:call_deferred("run")

func _save(name: String,board: Node) -> void:
	for index in 3:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(output+"/"+name+".png")==OK)
	assert(board.viewport.get_texture().get_image().save_png(output+"/"+name+"-surface.png")==OK)

func _sample(board: Node,model: Node3D,seconds: float) -> void:
	var until:=Time.get_ticks_msec()+int(seconds*1000.)
	while Time.get_ticks_msec()<until:
		await process_frame
		var marker:=model.find_child("ClassroomMarker",true,false) as MeshInstance3D
		if not is_instance_valid(marker) or not marker.visible or board.stroke_gesture().is_empty():continue
		var point: Vector3=board.stroke_target()
		var tip:=marker.to_global(Vector3(0,-(marker.mesh as BoxMesh).size.y*.5,0))
		errors.append(tip.distance_to(point))

func _action(activity: Dictionary,action: Dictionary,key: String) -> Vector3:
	game.faculty.ai_stage[room]=key
	return await game.faculty._write_lesson_note(room,str(activity.teacher),key,activity,0,action,false)

func run() -> void:
	create_timer(150.).timeout.connect(func():quit(1))
	output=OS.get_environment("LABVOLT_TEACHING_OUTPUT")
	if output.is_empty():output=ProjectSettings.globalize_path("user://teaching-render")
	assert(DirAccess.make_dir_recursive_absolute(output)==OK)
	DisplayServer.window_set_size(Vector2i(1440,900))
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for index in 4:await process_frame
	game.front.entered()
	game.session.roster[1]={"name":"Native verification"}
	if not game.school.identities.has(1):game.school._identify(1,game.school.local_identity)
	var classes: Node=game.lecture_classes
	classes.set_process(false);game.school.set_process(false)
	game.faculty.lecture_clock=-100000.
	game.campus.request_room(room)
	var center: Vector3=game.campus.registry.vector(game.campus.registry.get_room(room).center)
	game.player.global_position=center+Vector3(0,0,1)
	game.campus.set_viewer_position(game.player.global_position)
	for index in 3:await physics_frame
	assert(classes._start(room,{"kind":"lecture","course_id":"ETY155","week":3,"difficulty":0})=="")
	assert(classes._sign(1,room)=="")
	var activity: Dictionary=classes.classes[room]
	activity.phase="lesson";activity.deadline=classes._now()+1000.;activity.ai_waiting=true
	activity.lecture_segment=0;activity.lecture_completed_segment=0
	classes._publish();classes._update_views();game.faculty._sync_lectures()
	var board: Node3D=classes.signs[room].board
	var teacher: Node3D=game.faculty.lecture_models[room]
	assert(is_instance_valid(teacher) and board.active)
	capture=Camera3D.new();game.add_child(capture);capture.current=true
	capture.global_position=board.global_position+Vector3(0,-.55,6.1)
	capture.look_at(board.global_position+Vector3(0,-.55,0))
	var origin:=teacher.global_position
	var written:=await _action(activity,{"type":"write_board","fact":"Current is measured in amperes. Voltage is measured in volts."},"native-write")
	assert(written.is_finite(),"Instructor could not reach the first physical writing point")
	classes._update_views()
	game.faculty._character_gesture(room,teacher,"steady",false,"write_board",written)
	assert(teacher.global_position.distance_to(origin)>.2)
	await _sample(board,teacher,2.)
	await _save("01-writing",board)
	await _sample(board,teacher,maxf(.1,float(activity.lecture_board_note.finish_at)-Time.get_unix_time_from_system()))
	var first_id: String=activity.lecture_board_note.active_id
	var diagram:={"kind":"netlist","parts":[{"id":"V1","kind":"V","a":"p","b":"n","value":12.},{"id":"R1","kind":"R","a":"p","b":"n","value":1000.}]}
	var paths:=Primitives.diagram_paths(diagram)
	var drawn:=await _action(activity,{"type":"draw_board","fact":"A voltage source across a resistor.","trace":paths[0],"extra_traces":paths.slice(1)},"native-circuit")
	assert(drawn.is_finite(),"Instructor could not reach the circuit region")
	classes._update_views();game.faculty._character_gesture(room,teacher,"steady",false,"write_board",drawn)
	await _sample(board,teacher,2.)
	var now:=Time.get_unix_time_from_system()
	assert(State.set_pause(activity,"native-question",true,now))
	classes._publish();classes._update_views()
	var frozen:=board.stroke_target()
	await _save("02-drawing-paused",board)
	await create_timer(.6).timeout
	assert(board.stroke_target().is_equal_approx(frozen),"A question must freeze the partial physical drawing")
	assert(State.set_pause(activity,"native-question",false,Time.get_unix_time_from_system()))
	classes._publish();classes._update_views()
	game.faculty._character_gesture(room,teacher,"steady",false,"write_board",drawn)
	await _sample(board,teacher,maxf(.1,float(activity.lecture_board_note.finish_at)-Time.get_unix_time_from_system()))
	await _save("03-cumulative-board",board)
	var erased:=await _action(activity,{"type":"erase_board","object_ids":[first_id]},"native-selective-erase")
	assert(erased.is_finite())
	classes._update_views();game.faculty._character_gesture(room,teacher,"steady",false,"erase_board",erased)
	await _sample(board,teacher,.8)
	await _save("04-selective-erase",board)
	await create_timer(1.).timeout
	assert(State.settled_objects(activity.lecture_board_note).size()==1)
	activity.lecture_presentation_slide=State.slide_for({"title":"Circuit quantities","diagram":diagram},{"type":"static_slide","id":"native-slide","fact":"Current flows between connected nodes. The source provides voltage across the resistor. Read the matching node labels before calculating current.","slide_template":"diagram_explanation"})
	classes.signs[room].lesson_key="";classes._publish();classes._update_views()
	await _save("05-static-presentation",board)
	activity.erase("lecture_presentation_slide");classes.signs[room].lesson_key="";classes._publish();classes._update_views()
	errors.sort()
	var performance:=await _benchmark(board,teacher,activity)
	var result:={"scene":"Main.tscn","renderer":"OpenGL compatibility, software Mesa","provider":"none; deterministic local classroom actions","teacher":activity.teacher,"marker_samples":errors.size(),"marker_error_median_m":errors[errors.size()/2] if not errors.is_empty() else -1.,"marker_error_p95_m":errors[mini(errors.size()-1,floori(errors.size()*.95))] if not errors.is_empty() else -1.,"marker_error_max_m":errors.back() if not errors.is_empty() else -1.,"snapshot_bytes":var_to_bytes(activity.lecture_board_note).size(),"performance":performance}
	var file:=FileAccess.open(output+"/physical-teaching.json",FileAccess.WRITE);file.store_string(JSON.stringify(result,"  "));file.close()
	print("PHYSICAL_TEACHING_NATIVE ",JSON.stringify(result))
	assert(not errors.is_empty(),"No marker positions were sampled")
	game.queue_free();await process_frame
	print("PHYSICAL_TEACHING_RENDER PASS")
	quit(0)

func _benchmark(board: Node,teacher: Node3D,activity: Dictionary) -> Dictionary:
	game.faculty.set_process(false)
	var result: Dictionary={}
	var source: Dictionary=activity.lecture_board_note.duplicate(true)
	var trace:=Primitives.symbol("resistor")[0]
	for mode in ["legacy_single_note","structured_two_object_document"]:
		var note: Dictionary
		if mode=="legacy_single_note":note={"id":"bench-legacy","text":"R = V / I","trace":trace,"extra_traces":[],"duration":100.,"finish_at":Time.get_unix_time_from_system()+100.}
		else:note=State.prepare_note(source,"bench-document",0,{"type":"write_board","fact":"Check the current and resistance before applying Ohm's law."},Time.get_unix_time_from_system())
		board.show_board_note(note)
		if is_instance_valid(board.note_tween):board.note_tween.kill()
		var cpu: Array[float]=[];var frame: Array[float]=[]
		for index in 90:
			await process_frame
			var start:=Time.get_ticks_usec()
			if mode=="legacy_single_note":board._set_note_ratio(float(index)/89.)
			else:board._set_document_progress(float(index)/89.)
			game.faculty._process(1./60.)
			cpu.append(float(Time.get_ticks_usec()-start)/1000.)
			await RenderingServer.frame_post_draw
			frame.append(float(Time.get_ticks_usec()-start)/1000.)
		cpu.sort();frame.sort()
		result[mode]={"samples":cpu.size(),"caller_cpu_median_ms":cpu[cpu.size()/2],"caller_cpu_p95_ms":cpu[floori(cpu.size()*.95)],"caller_and_render_median_ms":frame[frame.size()/2],"caller_and_render_p95_ms":frame[floori(frame.size()*.95)]}
	game.faculty.set_process(true)
	return result
