extends SceneTree
## Check real faculty movement and local Piper playback in every lecture room.
const Route = preload("res://scripts/campus/academics/classroom_teacher_route.gd")
const ROOM_COURSES := {
	"elm253_lecture":"ELM253", "ety155_lecture":"ETY155",
	"lecture_north_west":"MTH147", "lecture_north_east":"DGS266",
	"lecture_north_annex":"ELM253",
}

func _initialize() -> void:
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
		exercise = await check_rooms(game,classes,faculty)
	game.queue_free()
	await process_frame
	if exercise:
		print("LIVE_CLASSROOM_TEACHERS PASS")
	quit(0 if exercise else 1)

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
	activity.ai_teaching=true
	activity.lecture_segment=0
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
	faculty.set_process(true)
	var nearest:=INF
	var write_end: float=activity.lecture_board_note.finish_at
	while Time.get_unix_time_from_system()<write_end:
		await process_frame
		var marker:=arm.get_node_or_null("ClassroomMarker") as MeshInstance3D
		var target: Vector3=board.stroke_target()
		if marker!=null and marker.visible and target.is_finite():
			var tip:=marker.to_global(Vector3.DOWN*(marker.mesh as BoxMesh).size.y*.5)
			nearest=minf(nearest,tip.distance_to(target))
	var drawn: bool=board.equation_clip.visible if equation else board.drawn_note.get_point_count()>=2
	if nearest>=.045 or not drawn:
		push_error("The teacher's marker did not reach the visible stroke (gap %s, points %d)." % [nearest,board.drawn_note.get_point_count()])
		return false
	activity.lecture_completed_segment=0
	faculty.lecture_segment_idle(room,activity)
	if not activity.lecture_board_note.get("erasing",false):
		push_error("The teacher did not start erasing the completed drawing.")
		return false
	await create_timer(1.45).timeout
	if board.drawn_note.get_point_count()!=0 or board.equation_clip.visible:
		push_error("The drawn stroke remained on the board after erasing.")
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
