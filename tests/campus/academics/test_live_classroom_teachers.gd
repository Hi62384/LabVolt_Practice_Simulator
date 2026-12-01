extends SceneTree
## Check real faculty movement and local Piper playback in every lecture room.
const Route = preload("res://scripts/campus/academics/classroom_teacher_route.gd")
const LocalPiperProvider = preload("res://tests/campus/academics/local_piper_provider.gd")
const ROOM_COURSES := {
	"elm253_lecture":"ELM253", "ety155_lecture":"ETY155",
	"lecture_north_west":"MTH147", "lecture_north_east":"DGS266",
	"lecture_north_annex":"ELM253",
}

func _initialize() -> void:
	create_timer(120.0).timeout.connect(func():
		push_error("LIVE_CLASSROOM_TEACHERS TIMEOUT")
		quit(1))
	call_deferred("run")

func run() -> void:
	var game: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for frame in range(4):
		await process_frame
	game.front.entered()
	var classes: Node = game.lecture_classes
	var faculty: Node = game.faculty
	var exercise: bool
	var args:=OS.get_cmdline_user_args()
	if "board-contact" in args or "equation-contact" in args:
		exercise = await check_board_contact(game,classes,faculty,"equation-contact" in args)
	else:
		# This release test explicitly selects real bundled Piper. Gameplay's
		# normal OpenAI provider must never auto-enable a legacy fallback. Keep
		# Faculty's provider request, route guards and actual WAV player intact.
		var original_client: Node=game.host_openai
		var local_provider: Node=_provider_for_test()
		local_provider.tts_model=str(original_client.tts_model)
		game.add_child(local_provider)
		game.host_openai=local_provider
		faculty.speech_synth.configure_provider(local_provider)
		exercise = await check_rooms(game,classes,faculty)
		faculty.speech_synth.configure_provider(original_client)
		game.host_openai=original_client
		local_provider.shutdown()
		print("LIVE_CLASSROOM_PIPER_FIXTURE ",JSON.stringify(local_provider.request_diagnostics()))
		local_provider.queue_free()
	game.queue_free()
	await process_frame
	if exercise:
		print("LIVE_CLASSROOM_TEACHERS PASS")
	quit(0 if exercise else 1)

func _provider_for_test() -> Node:
	return LocalPiperProvider.new()

func check_board_contact(game: Node,classes: Node,faculty: Node,equation: bool) -> bool:
	var room:="ety155_lecture"
	game.campus.request_room(room)
	var center: Vector3=game.campus.registry.vector(game.campus.registry.get_room(room).center)
	game.player.global_position=center
	game.player.enabled=false
	game.campus.set_viewer_position(center)
	await physics_frame
	await physics_frame
	var failure: String=classes._start(room,{"kind":"lecture","course_id":"ETY155","week":1,"difficulty":0})
	if not failure.is_empty():
		push_error(failure)
		return false
	var activity: Dictionary=classes.classes[room]
	activity.phase="lesson"
	activity.deadline=classes._now()+classes.lesson_duration(activity)
	activity.ai_teaching=false
	activity.ai_waiting=true
	activity.lecture_segment=0
	classes.set_process(false);game.school.set_process(false)
	faculty.lecture_clock=-100000.
	game.session.roster[1]={"name":"Board contact fixture"}
	if not game.school.identities.has(1):game.school._identify(1,game.school.local_identity)
	assert(classes._sign(1,room)=="")
	# The fixture disables autonomous lesson clocks. Load the same validated
	# predefined curriculum that the production entry path would now load.
	if not faculty._curriculum_ready(room,activity,activity.teaching,false):
		push_error("The board-contact fixture could not load its curriculum.")
		return false
	classes._publish()
	faculty._sync_lectures()
	var teacher: Node3D=faculty.lecture_models.get(room)
	if not is_instance_valid(teacher):
		push_error("The classroom has no teacher.")
		return false
	var start:=teacher.global_position
	# Drive movement explicitly so unrelated narration cannot replace this cue.
	faculty.set_process(false)
	faculty.ai_stage[room]="test-board-contact"
	var path:=PackedVector2Array() if equation else PackedVector2Array([Vector2(-35.,0.),Vector2.ZERO,Vector2(35.,-20.)])
	var fact:={"text":"I = V / R^2"} if equation else {}
	var drive_route:=func():faculty._step_classroom_routes(.08)
	physics_frame.connect(drive_route)
	var point: Vector3=await faculty._write_lesson_note(room,activity.teacher,"test-board-contact",activity,0,{"fact":fact,"trace":path},false)
	physics_frame.disconnect(drive_route)
	if not point.is_finite() or start.distance_to(teacher.global_position)<.15:
		push_error("The teacher did not approach the board.")
		return false
	var board: Node3D=classes.signs[room].board
	var arm:=teacher.get_node_or_null("Body/ArmR") as Node3D
	if arm==null:
		push_error("The classroom teacher has no writing arm.")
		return false
	faculty._character_gesture(room,teacher,"steady",false,"write_board",point)
	classes._update_views()
	faculty.set_process(true)
	var gaps: Array[float]=[]
	var write_end: float=activity.lecture_board_note.finish_at
	while Time.get_unix_time_from_system()<write_end:
		await process_frame
		if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
		var marker:=arm.get_node_or_null("ClassroomMarker") as MeshInstance3D
		var target: Vector3=board.stroke_target()
		if marker!=null and marker.visible and target.is_finite():
			var tip:=marker.to_global(Vector3.DOWN*(marker.mesh as BoxMesh).size.y*.5)
			gaps.append(tip.distance_to(target))
	var object_id:=str(activity.lecture_board_note.active_id)
	var ink: Control=board.board_objects.get(object_id)
	var drawn: bool=is_instance_valid(ink) and ink.completed_segments.size()>=2 and (not equation or (not ink.paths.is_empty() and activity.lecture_board_note.objects[0].kind=="equation"))
	gaps.sort()
	print("BOARD_CONTACT_MEASUREMENT ",JSON.stringify({"equation":equation,"samples":gaps.size(),"p95_m":gaps[floori(gaps.size()*.95)] if not gaps.is_empty() else -1.,"maximum_m":gaps[-1] if not gaps.is_empty() else -1.,"drawn":drawn,"board_active":board.active,"note_id":board.note_key,"expected_note":activity.lecture_board_note.id,"stroke_gesture":board.stroke_gesture(),"object_ids":board.board_objects.keys()}))
	if gaps.is_empty() or gaps[floori(gaps.size()*.95)]>.06 or not drawn:
		push_error("The teacher's marker did not reach the visible board object within 6 cm.")
		return false
	# Cumulative notes stay visible until the instructor explicitly erases them.
	activity.lecture_completed_segment=0
	faculty.lecture_segment_idle(room,activity)
	if activity.lecture_board_note.get("erasing",false):
		push_error("The completed segment automatically erased a cumulative note.")
		return false
	faculty.ai_stage[room]="test-board-erase"
	var erase_point: Vector3=await faculty._write_lesson_note(room,activity.teacher,"test-board-erase",activity,0,{"type":"erase_board","object_ids":[object_id]},false)
	if not erase_point.is_finite():return false
	classes._update_views();faculty._character_gesture(room,teacher,"steady",false,"erase_board",erase_point)
	while Time.get_unix_time_from_system()<float(activity.lecture_board_note.finish_at):await process_frame
	for frame in 2:await process_frame
	if ink.reveal>.01:
		push_error("The selected object remained on the board after physical erasure: "+JSON.stringify({"reveal":ink.reveal,"note":activity.lecture_board_note,"display":board.document_note,"time":Time.get_unix_time_from_system(),"running":board.note_tween.is_running()}))
		return false
	var check:={"lecture_answer_until":0}
	if faculty.lecture_segment_idle(room,check) or int(check.lecture_answer_until)<=Time.get_ticks_msec():
		push_error("The lecture advanced before students could respond.")
		return false
	check.lecture_answer_until=Time.get_ticks_msec()-1
	if not faculty.lecture_segment_idle(room,check) or check.has("lecture_answer_until"):
		push_error("An unanswered lecture question blocked further teaching.")
		return false
	activity.lecture_check_prompt={"segment":0,"line":"What happens to the current?"}
	if faculty._current_lecture_check(room,{"index":0})!="What happens to the current?" or not faculty._current_lecture_check(room,{"index":1}).is_empty():
		push_error("The teacher's question context did not stay with its teaching segment.")
		return false
	print("CLASSROOM_EQUATION_CONTACT PASS" if equation else "CLASSROOM_BOARD_APPROACH PASS")
	return true

func check_rooms(game: Node, classes: Node, faculty: Node) -> bool:
	for room in ROOM_COURSES:
		game.campus.request_room(room)
		var center: Vector3 = game.campus.registry.vector(game.campus.registry.get_room(room).center)
		game.player.global_position = center
		game.player.enabled = false
		game.campus.set_viewer_position(center)
		await physics_frame
		await physics_frame
		var failure: String = classes._start(room,{"kind":"lecture","course_id":ROOM_COURSES[room],"week":1,"difficulty":0})
		if not failure.is_empty():
			push_error("%s failed to start: %s" % [room,failure])
			return false
		var activity: Dictionary = classes.classes[room]
		activity.phase = "lesson"
		activity.deadline = classes._now() + classes.LessonSeconds
		classes._publish()
		faculty._sync_lectures()
		var teacher: Node3D = faculty.lecture_models.get(room)
		if not is_instance_valid(teacher) or not Route.clear_step(game,teacher.global_position,teacher.global_position):
			push_error("%s has no teacher on a clear classroom floor" % room)
			return false
		var start: Vector3 = teacher.global_position
		faculty._direct_lectures()
		var saw_playback := false
		var moved := false
		var end := Time.get_ticks_msec()+14000
		while Time.get_ticks_msec() < end and not(saw_playback and moved):
			await process_frame
			var current: Vector3 = teacher.global_position
			if not game.campus.registry.room_contains(room,current) or absf(current.y-start.y)>.02:
				push_error("%s teacher left the classroom floor" % room)
				return false
			moved = moved or current.distance_to(start)>.25
			var voice: Dictionary = faculty.speech_player.active.get(room,{})
			var player := voice.get("player") as AudioStreamPlayer3D
			if is_instance_valid(player) and player.stream is AudioStreamWAV and player.stream.data.size()>20000:
				saw_playback = player.get_parent()==teacher
		if not saw_playback or not moved:
			push_error("%s did not move and play a real voice (motion %s, audio %s)" % [room,moved,saw_playback])
			return false
		classes.classes.erase(room)
		classes._publish()
		faculty._sync_lectures()
		if faculty.speech_player.active.has(room) or faculty.lecture_models.has(room):
			push_error("%s retained teacher or speech after class teardown" % room)
			return false
		print("LIVE_CLASSROOM_TEACHER ",room," PASS")
	return true
