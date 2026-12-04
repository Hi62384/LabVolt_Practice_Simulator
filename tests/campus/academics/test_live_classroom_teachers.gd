extends SceneTree
## Check real faculty movement and local Piper playback in every lecture room.
const Route = preload("res://scripts/campus/academics/classroom_teacher_route.gd")
const LocalPiperProvider = preload("res://tests/campus/academics/local_piper_provider.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Profiles=preload("res://scripts/campus/academics/class_character_profile.gd")
const FullFixtures=preload("res://tests/campus/academics/full_dynamic_lecture_fixtures.gd")

# This separate content fixture serves source-specific plans only for the
# smoke test. The Piper provider remains speech-only and unverified for AI.
# Generation, structural validation, review admission and playback are real
# production paths; the supplied content and semantic judgments are test data.
class PreparedContentFixture extends Node:
	var items: Dictionary={}
	var source_version: String
	var segment_id: String
	var session_id: String
	func respond_lecture_content(prompt: String,_timeout: float,_tokens: int,purpose: String,guard: Callable) -> Dictionary:
		if not guard.is_valid() or not guard.call():return {"ok":false,"cancelled":true}
		var context: Variant=JSON.parse_string(prompt.substr(prompt.rfind("\n")+1))
		if purpose=="segment_review" and context is Array:
			var decisions: Array=[]
			for item: Dictionary in context:decisions.append({"id":item.id,"valid":true,"reason":"Explicit offline classroom playback fixture review."})
			return {"ok":true,"text":JSON.stringify({"decisions":decisions})}
		if purpose!="segment_plan" or not context is Dictionary or context.get("source_version","")!=source_version or context.get("segment_id","")!=segment_id or context.get("session",{}).get("session_id","")!=session_id:
			return {"ok":false,"error":"Unexpected classroom playback fixture request."}
		var entries: Array=[]
		for fact: Dictionary in context.get("requirements",[]):
			var item: Dictionary=items.get(str(fact.id),{})
			if item.is_empty() or item.method not in context.get("available_methods",[]):return {"ok":false,"error":"Missing supported source-specific fixture composition."}
			entries.append(item.duplicate(true))
		return {"ok":true,"text":JSON.stringify({"minisegments":entries})}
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

func _prepare_smoke_segment(game: Node,classes: Node,faculty: Node,room: String,activity: Dictionary) -> bool:
	if not faculty._curriculum_ready(room,activity,activity.teaching,false):
		push_error("Could not load the smoke fixture curriculum: "+str(activity.get("curriculum_error","")))
		return false
	var stage:=Plans.preparation_stage(activity.teaching,0)
	stage.has_board=true
	stage.participant_count=1
	var content:=PreparedContentFixture.new()
	content.source_version=str(stage.source_fingerprint)
	content.segment_id=str(stage.id)
	content.session_id=Plans.Generation.ensure_session(activity,str(activity.id)+":"+str(activity.get("_lecture_generation",0)),content.source_version)
	var teacher:=str(activity.teacher)
	# Use the existing explicitly authored full-class fixture document helpers
	# for the actual first segment's facts, not a fabricated generic slide.
	for fact: Dictionary in stage.trusted_facts:
		var item: Dictionary={"id":"smoke_"+str(content.items.size()),"method":"consult_notes" if teacher=="mr_bro" else "detailed_explanation","purpose":"Explain "+str(fact.title)+" from the selected course material.","concept_ids":[str(fact.id)],"depends_on":[],"narration":str(fact.text),"teacher_id":teacher}
		if fact.get("kind","")=="example" and teacher!="mr_bro":item.method="work_example"
		var legacy:=Slides.build(stage,item,Plans._diagram_for(fact))
		if not legacy.get("ok",false):
			push_error("Classroom smoke source document failed: "+str(legacy.get("errors",[])))
			content.free()
			return false
		item.slide=FullFixtures._fixture_spec(FullFixtures._direct_spec(legacy.get("source_spec",{})),fact)
		item.narration=FullFixtures._narration(item.slide)
		content.items[str(fact.id)]=item
	stage.generated_presentation=true
	stage.presentation_session_id=content.session_id
	root.add_child(content)
	var result:=await Plans.generate_fresh(content,stage,activity,Profiles.teacher(teacher),"steady",func():return is_same(classes.classes.get(room,{}),activity))
	content.queue_free()
	if not result.get("ok",false):
		push_error("Classroom smoke preparation failed: "+str(result.get("errors",result.get("error",""))))
		return false
	Plans.install(activity,stage,result.plan)
	if not result.plan.get("presentation_ready",false):
		push_error("Classroom smoke plan failed final presentation validation: "+str(result.plan.get("presentation_errors",[])))
		return false
	return true

func check_rooms(game: Node, classes: Node, faculty: Node) -> bool:
	game.session.roster[1]={"name":"Classroom playback fixture"}
	if not game.school.identities.has(1):game.school._identify(1,game.school.local_identity)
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
		var attendance: String=classes._sign(1,room)
		if not attendance.is_empty():
			push_error("Could not enroll classroom playback observer: "+attendance)
			return false
		classes._publish()
		faculty._sync_lectures()
		var teacher: Node3D = faculty.lecture_models.get(room)
		if not is_instance_valid(teacher) or not Route.clear_step(game,teacher.global_position,teacher.global_position):
			push_error("%s has no teacher on a clear classroom floor" % room)
			return false
		# Ordinary teachers spawn near the signup desk, often already outside
		# the slide. A correct director need not move an unobstructing teacher.
		# Exercise that no-op and a separate obstructed starting condition;
		# never accept audio alone or count the fixture placement as walking.
		var surface: Node3D=faculty._lecture_stroke_board(room) as Node3D
		if not is_instance_valid(surface):
			push_error(room+" has no teaching surface")
			return false
		var half_width: float=float(surface.writing_size.x)*.5
		var safe_x:=half_width+.18
		var original: Vector3=teacher.global_position
		var already_clear:=absf(surface.to_local(original).x)>=safe_x
		if already_clear:
			if not faculty._stand_beside_slide(room,str(activity.teacher),"smoke-already-clear") or faculty.classroom_routes.has(room):
				push_error(room+" tried to relocate a teacher already beside the slide")
				return false
		# Establish a collision-checked initial pose in front of the board,
		# before delivery starts. All later movement must come from the normal
		# Faculty route director and the actual Main-scene physics.
		var toward:=surface.global_basis.z.normalized()
		if toward.dot(center-surface.global_position)<0.:toward=-toward
		var start:=Vector3.INF
		for distance in [.95,1.25,1.65,2.1,2.5]:
			var candidate:=surface.global_position+toward*float(distance)
			candidate.y=original.y
			if game.campus.registry.room_contains(room,candidate) and absf(surface.to_local(candidate).x)<half_width-.4 and Route.clear_step(game,candidate,candidate):
				start=candidate
				break
		if not start.is_finite():
			push_error(room+" has no clear floor position in front of the teaching surface for the motion fixture")
			return false
		faculty.set_process(false)
		teacher.global_position=start
		if not await _prepare_smoke_segment(game,classes,faculty,room,activity):
			faculty.set_process(true)
			return false
		faculty.set_process(true)
		faculty._direct_lectures()
		var saw_playback := false
		var moved := false
		var cleared_slide := false
		var saw_slide_route := false
		var end := Time.get_ticks_msec()+14000
		while Time.get_ticks_msec() < end and not(saw_playback and moved and cleared_slide and saw_slide_route):
			await process_frame
			var current: Vector3 = teacher.global_position
			if not game.campus.registry.room_contains(room,current) or absf(current.y-start.y)>.02:
				push_error("%s teacher left the classroom floor" % room)
				return false
			moved = moved or current.distance_to(start)>.25
			cleared_slide=absf(surface.to_local(current).x)>=safe_x
			saw_slide_route=saw_slide_route or str(faculty.classroom_route_seen.get(room,"")).begins_with("lecture:slide-side:")
			var voice: Dictionary = faculty.speech_player.active.get(room,{})
			var player := voice.get("player") as AudioStreamPlayer3D
			if is_instance_valid(player) and player.stream is AudioStreamWAV and player.stream.data.size()>20000:
				saw_playback = saw_playback or player.get_parent()==teacher
		print("LIVE_CLASSROOM_ROUTE ",JSON.stringify({"room":room,"teacher":str(activity.teacher),"original_spawn":original,"original_already_clear":already_clear,"fixture_start":start,"finish":teacher.global_position,"moved":moved,"cleared_slide":cleared_slide,"slide_route":saw_slide_route,"audio":saw_playback}))
		if not saw_playback or not moved or not cleared_slide or not saw_slide_route:
			push_error("%s did not walk clear of the slide and play a real voice (motion %s, clearance %s, slide route %s, audio %s): %s" % [room,moved,cleared_slide,saw_slide_route,saw_playback,str(activity.get("ai_status",""))])
			return false
		classes.classes.erase(room)
		classes._publish()
		faculty._sync_lectures()
		if faculty.speech_player.active.has(room) or faculty.lecture_models.has(room):
			push_error("%s retained teacher or speech after class teardown" % room)
			return false
		print("LIVE_CLASSROOM_TEACHER ",room," PASS")
	return true
