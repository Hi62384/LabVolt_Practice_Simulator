extends SceneTree
const Plan = preload("res://scripts/campus/academics/ai_assessment_plan.gd")
const Provider = preload("res://scripts/campus/academics/course_bridge.gd")
const Authored = preload("res://scripts/campus/academics/authored_assessment.gd")

func _initialize() -> void:
	create_timer(120.0).timeout.connect(func():
		push_error("AI_ASSESSMENT_PLAN TIMEOUT")
		quit(1))
	call_deferred("run")

func run() -> void:
	var valid:=Plan.parse('{"focus":"evidence","scenarios":[37,526,1044]}')
	assert(valid.scenarios==[37,526,1044])
	for rejected in [
		'{"focus":"evidence","scenarios":[37,526,1044],"grade":100}',
		'{"focus":"wrong","scenarios":[37,526,1044]}',
		'{"focus":"method","scenarios":[37,37,1044]}',
		'{"focus":"method","scenarios":[37,526.5,1044]}',
		'{"focus":"method","scenarios":[37,0,1044]}',
		'{"focus":"method","scenarios":[37,526,4097]}'
	]:
		assert(Plan.parse(rejected).is_empty())
	valid.salt="host-private-test-salt"
	var bridge:=Provider.new()
	var ordinary_cases:=0
	var native_cases:=0
	for case in [["ETY155","lab"],["ELM253","lab"],["DGS266","lab"],["MTH147","lecture"],["MTH255","lecture"]]:
		for week in bridge.weeks(case[0],case[1]):
			var original: Dictionary=bridge.generate(case[0],int(week.week),case[1],0,954)
			assert(not original.is_empty() and not original.has("error"))
			var ordinary:=Authored.ordinary_lecture(original)
			original.assessment_id="stable-attempt"
			original.official_curriculum_id="lecture:%d"%int(week.week) if ordinary else "extra:verified"
			original.assessment_policy={"formula_allowed":false}
			var selection:=valid.duplicate(true)
			if ordinary:
				ordinary_cases+=1
				assert(Plan.compile(bridge,original,selection,"student-a").is_empty(),"An AI-enabled lecture accepted a seed-only test.")
				selection.source="trusted_offline"
			else:native_cases+=1
			var generated:=Plan.compile(bridge,original,selection,"student-a")
			assert(not generated.is_empty(),str(case)+" week "+str(week.week))
			assert(generated.course_id==original.course_id and generated.week==original.week and generated.assessment_id=="stable-attempt")
			assert(generated.official_curriculum_id==original.official_curriculum_id and not generated.assessment_policy.formula_allowed)
			if ordinary:assert(generated.assessment_source=="trusted_offline" and not generated.ai_authored_assessment and generated.assessment_policy.default_seconds==1200)
			else:assert(generated.assessment_policy==original.assessment_policy)
			assert(generated.get("practical",{}).get("type","")==original.get("practical",{}).get("type",""))
			assert(generated==Plan.compile(bridge,original,selection,"student-a"))
			assert(generated!=Plan.compile(bridge,original,selection,"student-b"))
			assert(not bridge.grade(generated,{}).has("error"))
			assert(not bridge.public_copy(generated).questions[0].has("answer"))
	assert(ordinary_cases>0 and native_cases>0,"Both ordinary lectures and native labs/exams must be exercised.")
	print("AI_ASSESSMENT_PLAN_CLASSIFICATION ordinary=",ordinary_cases," native=",native_cases)
	if OS.get_environment("LABVOLT_TEST_OPENAI")=="1":
		if not await room_assessment():quit(1);return
	print("AI_ASSESSMENT_PLAN PASS")
	quit()

func room_assessment() -> bool:
	var game=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for i in 4:await process_frame
	game.front.entered()
	game.school.start("Freeplay",0)
	var client: Node=game.host_openai
	assert(client.set_local_test_endpoint("http://127.0.0.1:28768/v1"))
	assert(client.set_session_key("sk-test-12345678901234567890"))
	assert(client.configure("gpt-5.4-mini",128,"",true)==OK)
	var verification: Dictionary=await client.verify_class_connection()
	assert(verification.ok)
	var classes: Node=game.lecture_classes
	var room:="dc_lab"
	game.player.global_position=classes.signs[room].desk
	classes._apply(1,"start",room,{"kind":"lab","course_id":"ETY155","week":1,"difficulty":0})
	assert(classes.classes.has(room))
	assert(classes._sign(1,room)=="")
	var activity: Dictionary=classes.classes[room]
	activity.phase="lesson"
	activity.deadline=classes._now()+classes.LessonSeconds
	var identity: String=game.school.identities[1]
	var original: Dictionary=activity.students[identity].project
	assert(not classes._begin_assignment(room,activity))
	assert(activity.phase=="lesson" and activity.students[identity].paper==0)
	var timeout:=Time.get_ticks_msec()+6000
	while activity.phase=="lesson" and Time.get_ticks_msec()<timeout:
		if classes._begin_assignment(room,activity):break
		await process_frame
	assert(activity.phase=="assignment")
	var paper: Dictionary=game.school.papers[activity.students[identity].paper]
	assert(paper.project.assessment_focus==Plan.FOCUS.evidence and paper.project.get("seed","")!=original.get("seed",""))
	assert(paper.project.practical.get("type","")==original.practical.get("type",""))
	var answers := {}
	for index in paper.project.questions.size():
		var question: Dictionary=paper.project.questions[index]
		answers[str(index)]=str(question.answer) if not question.options.is_empty() else "%s %s"%[question.answer,question.unit]
	assert(game.school.course_bridge.grade(paper.project,answers).score==100)
	classes.classes.erase(room)
	print("AI_ROOM_ASSESSMENT PASS")

	var room_lecture:="ety155_lecture"
	game.player.global_position=classes.signs[room_lecture].desk
	classes._apply(1,"start",room_lecture,{"kind":"lecture","course_id":"ETY155","week":1,"difficulty":0})
	assert(classes.classes.has(room_lecture))
	var room_lesson: Dictionary=classes.classes[room_lecture]
	room_lesson.phase="lesson"
	room_lesson.deadline=classes._now()+classes.LessonSeconds
	timeout=Time.get_ticks_msec()+12000
	while not room_lesson.has("lecture_curriculum") and Time.get_ticks_msec()<timeout:
		game.faculty._curriculum_ready(room_lecture,room_lesson,room_lesson.teaching,false)
		await process_frame
	assert(room_lesson.get("lecture_curriculum","")=="generated")
	assert(room_lesson.teaching.stages[0].has("segment_id"))
	assert(classes._sign(1,room_lecture)=="")
	_prepare_room_event_fixture(room_lesson)
	verify_room_laps(game,room_lecture,room_lesson)
	verify_room_pitch(game,room_lecture,room_lesson)
	verify_room_prediction(game,room_lecture,room_lesson)
	verify_room_rapid_fire(game,room_lecture,room_lesson)
	verify_room_pop_quiz(game,room_lecture,room_lesson)
	verify_room_break(game,room_lecture,room_lesson)
	classes.classes.erase(room_lecture)
	print("AI_ROOM_CURRICULUM PASS")

	var school: Node=game.school
	var started: Dictionary=school.request_activity({"mode":"Course","kind":"lecture","course_id":"MTH147","week":1,"difficulty":0})
	assert(started.ok,str(started))
	school.phase="lesson"
	var lecture_room: String=school.activity.room.id
	game.campus.request_room(lecture_room)
	game.player.global_position=game.campus.registry.vector(game.campus.registry.get_room(lecture_room).center)
	game.campus.set_viewer_position(game.player.global_position)
	await physics_frame
	await physics_frame
	game.faculty._sync_lectures()
	var lecturer: Node3D=game.faculty.lecture_models.get(lecture_room)
	assert(is_instance_valid(lecturer),"Course lecture has no instructor")
	var origin:=lecturer.global_position
	timeout=Time.get_ticks_msec()+8000
	while origin.distance_to(lecturer.global_position)<.25 and Time.get_ticks_msec()<timeout:
		game.faculty.formal_lesson_ready()
		await process_frame
	if origin.distance_to(lecturer.global_position)<.25:
		var route: Dictionary=game.faculty.classroom_routes.get(lecture_room,{})
		print("AI_FORMAL_MOVEMENT_DIAGNOSTIC ",JSON.stringify({"elapsed_ms":Time.get_ticks_msec()-(timeout-8000),"distance":origin.distance_to(lecturer.global_position),"curriculum":school.activity.get("lecture_curriculum",""),"preparation_failed":school.activity.get("preparation_failed",false),"ai_waiting":school.activity.get("ai_waiting",false),"status":school.activity.get("ai_status",""),"client_busy":client.busy,"active_requests":client.active_requests.size(),"has_route":not route.is_empty(),"route_phase":route.get("phase",""),"route_nodes":route.get("path",[]).size()}))
	assert(origin.distance_to(lecturer.global_position)>=.25,"Course instructor did not move during the AI lesson")
	assert(game.campus.registry.room_contains(lecture_room,lecturer.global_position))
	assert(school.activity.get("lecture_curriculum","")=="generated")
	assert(school.presentation.stages[0].has("segment_id"))
	print("AI_FORMAL_LECTURER_MOVEMENT PASS")
	school.remaining=0.0
	var final_segment: int=school.presentation.stages.size()-1
	school.activity.lecture_segment=final_segment
	school.activity.lecture_completed_segment=final_segment
	# A completed-evidence fixture isolates the HTTP assessment lifecycle;
	# actual delivery, interruptions and coverage are tested by native peers.
	school.activity.lecture_taught_facts={}
	for fact: Dictionary in school.presentation.curriculum_source.facts:school.activity.lecture_taught_facts[fact.id]=true
	var old_project: Dictionary=school._individual_project(identity)
	# Drive the real transition synchronously so stale narration callbacks do
	# not conceal the preparation-status assertion between transition and UI.
	school.set_process(false)
	var retry_status:="Retrying class preparation…"
	school.activity.ai_status=retry_status
	school.advance(0.0)
	assert(school.phase=="lesson")
	assert(school.activity.get("ai_status","")==retry_status)
	assert(not school._formal_paper_exists(identity) and school.assessment_deadline<=0.)
	game.school_world.refresh()
	assert(retry_status in game.school_world.timer_label.text)
	timeout=Time.get_ticks_msec()+6000
	while school.phase=="lesson" and Time.get_ticks_msec()<timeout:
		school.activity.ai_status=retry_status
		school.advance(0.0)
		if school.phase=="assignment":break
		await process_frame
	assert(school.phase=="assignment")
	assert(school._formal_paper_exists(identity) and school.assessment_deadline>0.)
	assert(is_equal_approx(school.remaining,1200.))
	assert(str(school.activity.get("ai_status","")).is_empty())
	game.school_world.refresh()
	assert(game.school_world.timer_label.text==school.class_progress_label())
	assert(retry_status not in game.school_world.timer_label.text)
	print("AI_FORMAL_STATUS_READY PASS")
	var assigned: Dictionary=school._individual_project(identity)
	assert(assigned.ai_authored_assessment and assigned.engine==Authored.ENGINE and assigned.assessment_id==old_project.assessment_id)
	assert(assigned.questions!=old_project.questions)
	assert(assigned.assessment_policy.default_seconds==1200)
	var payload:=preload("res://scripts/campus/academics/pending_assessment.gd").explanation_payload(assigned.questions,{})
	var rubric:=preload("res://scripts/campus/academics/explanation_grading.gd")
	assert(rubric.combine(school._objective_grade(assigned,{}),payload,rubric.blank_answers(payload)).score==0.)
	for question in school.course_bridge.public_copy(assigned).questions:
		assert(not question.has("answer") and not question.has("rubric") and not question.has("task"))
	print("AI_FORMAL_ASSESSMENT PASS")
	var capture_dir:=OS.get_environment("LABVOLT_STARTUP_CAPTURE")
	if DisplayServer.get_name()!="headless" and not capture_dir.is_empty():
		game.capture()
		for frame in 2:await process_frame
		await RenderingServer.frame_post_draw
		assert(game.school_world.timer_label.is_visible_in_tree())
		assert(game.school_world.timer_label.text==school.class_progress_label())
		var rendered:=root.get_texture().get_image()
		assert(rendered!=null and not rendered.is_empty())
		assert(rendered.save_png(capture_dir.path_join("formal_assessment_ready.png"))==OK)
		print("AI_FORMAL_STATUS_RENDERED PASS")
	# Distribution now announces the independent assessment through the normal
	# character path. Stop test producers, cancel stale speech and let active
	# local HTTP coroutines settle before destroying the actual Main scene.
	game.front.in_game=false
	for node: Node in [game.faculty,classes,school]:node.set_process(false)
	game.faculty._clear_speech()
	client.cancel_background_generation()
	var settle_by:=Time.get_ticks_msec()+10000
	while (game.faculty.character_jobs>0 or not client.active_requests.is_empty() or client.busy or client.background_busy or client.speech_busy) and Time.get_ticks_msec()<settle_by:
		await process_frame
	var settled: bool=game.faculty.character_jobs==0 and client.active_requests.is_empty() and not client.busy and not client.background_busy and not client.speech_busy
	if not settled:push_error("AI_ASSESSMENT_PLAN could not drain active character/HTTP work before teardown")
	else:print("AI_ASSESSMENT_PLAN_IDLE PASS")
	game.queue_free()
	await process_frame
	await process_frame
	return settled

func _prepare_room_event_fixture(lesson: Dictionary) -> void:
	# This block tests event projection after delivery. It is an explicit local
	# fixture; generation/review is covered by the separate event-bank test.
	lesson.lecture_taught_facts={}
	var facts: Array=lesson.teaching.get("curriculum_source",{}).get("facts",[])
	assert(not facts.is_empty())
	for fact in facts:lesson.lecture_taught_facts[str(fact.id)]=true
	var fact: Dictionary=facts[0]
	var phrase:=str(fact.text).split(" ",false)[0]
	for word in str(fact.text).split(" ",false):
		if str(word).length()>3 and str(fact.text).count(str(word))==1:phrase=str(word);break
	var q:={"id":"event.fixture","kind":"choice","prompt":"Complete the taught statement: "+str(fact.text).replace(phrase,"____"),"options":[phrase,"none of these concepts","an unrelated unit","an unrelated device"],"answer":0,"answer_type":"choice","unit":"","explanation":str(fact.text),"input":{"kind":"choice","options":[]},"source_ids":[str(fact.id)]}
	lesson.private_event_bank={"ready":true,"questions":[q]};lesson.private_event_used=[]

func verify_room_break(game: Node,room: String,lesson: Dictionary) -> void:
	var classes: Node=game.lecture_classes
	var events: Node=classes.classroom_events
	var original_id: String=lesson.id
	var original_teacher: String=lesson.teacher
	lesson.teacher="stanley"
	lesson.lecture_segment=0
	var profiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
	var registry=preload("res://scripts/campus/academics/classroom_events/event_registry.gd")
	var saved: Dictionary=profiles.for_character({"id":"stanley"})
	var only_break:=saved.duplicate(true)
	for event in registry.ids():only_break.events[event]=0.
	only_break.events["break"]=1.
	profiles.derived_profiles.stanley=only_break
	var selection:=RandomNumberGenerator.new()
	for suffix in 100:
		lesson.id="break-display-%d"%suffix
		selection.seed=hash([lesson.id,0,lesson.teacher])
		if selection.randf()<float(only_break.event_chance[0]):break
	var now: float=classes._now()
	assert(events.teaching_boundary(room,lesson,now))
	classes._publish()
	assert(classes.public_classes[room].ai_status=="Short lecture break")
	assert(events.teaching_boundary(room,lesson,now+19.9))
	assert(not events.teaching_boundary(room,lesson,now+20.))
	events.attempted.erase(lesson.id)
	profiles.derived_profiles.stanley=saved
	lesson.id=original_id
	lesson.teacher=original_teacher
	classes._publish()
	assert(classes.public_classes[room].ai_status!="Short lecture break")
	print("LECTURE_BREAK_DISPLAY PASS")

func verify_room_laps(game: Node,room: String,lesson: Dictionary) -> void:
	var classes: Node=game.lecture_classes
	var service: Node=classes.classroom_events.service
	var now: float=classes._now()
	assert(service.start(room,now,[],"laps"))
	var lap_round: RefCounted=service.rooms[room].round
	for npc in lesson.get("classmates",{}):
		if lap_round.present.has(npc):lap_round.decline(true,npc,lap_round.event_id,now)
	var view: Dictionary=service.view(1,room,now)
	assert(view.mode=="laps" and view.next_checkpoint=="northwest")
	var target: Vector3=view.checkpoint_point
	var previous: Vector3=game.player.global_position
	game.player.global_position=Vector3(target.x,previous.y,target.z)
	service.tick(now+.1)
	view=service.view(1,room,now+.1)
	assert(view.next_checkpoint=="northeast" and view.laps==0)
	assert(service.perform(1,room,lesson.id,view.event_id,"decline",null,now+.2)=="accepted")
	service.tick(now+.3)
	view=service.view(1,room,now+.3)
	assert(view.closed and not view.has("checkpoint_point"))
	service.tick(now+11.)
	assert(not service.rooms.has(room))
	game.player.global_position=previous
	print("LECTURE_LAP_ROOM PASS")

func verify_room_pitch(game: Node,room: String,lesson: Dictionary) -> void:
	var classes: Node=game.lecture_classes
	var service: Node=classes.classroom_events.service
	var original_teacher: String=lesson.teacher
	var original_course: String=lesson.course
	var now: float=classes._now()
	if classes.classroom_events._present_count(room,lesson)<2:
		print("LECTURE_TEACHER_GROUP_ACTIVITIES SKIP: this projection fixture has fewer than two present students")
		return
	for example in [["chad","Product pitch","entrepreneur"],["ms_bird_heart","Peer tutoring","peer_tutoring"]]:
		lesson.teacher=example[0];lesson.private_event_used=[]
		assert(service.start(room,now,[],example[2]))
		var view: Dictionary=service.view(1,room,now)
		assert(view.question.prompt.begins_with(example[1]))
		assert(view.question.prompt.contains("\n\n") and not view.question.has("answer"))
		if example[0]=="ms_bird_heart":
			var shared: RefCounted=service.rooms[room].shared
			assert(shared.add_member("test-teammate"))
			assert(shared.contribute("test-teammate","I am checking the units.")=="accepted")
			assert(service.perform(1,room,lesson.id,view.event_id,"explain","Write the quantity in its base units first.",now+.1)=="accepted")
		service._cancel_room(room,service.rooms[room],now)
	lesson.teacher=original_teacher
	lesson.course=original_course
	print("LECTURE_TEACHER_GROUP_ACTIVITIES PASS")

func verify_room_prediction(game: Node,room: String,lesson: Dictionary) -> void:
	var classes: Node=game.lecture_classes
	var service: Node=classes.classroom_events.service
	var original_teacher: String=lesson.teacher
	lesson.teacher="dr_volts"
	if not service.demonstration_supported(lesson):
		lesson.teacher=original_teacher
		print("LECTURE_PREDICTION SKIP: the week-one curriculum does not establish a supported numerical demonstration")
		return
	var now: float=classes._now()
	assert(service.start(room,now,[],"demonstration"))
	var view: Dictionary=service.view(1,room,now)
	assert(view.prediction_challenge and not view.has("reveal") and not view.has("race"))
	var event: Dictionary=service.rooms[room]
	assert(service.perform(1,room,lesson.id,view.event_id,"submit",str(event.round.correct_option),now+.1)=="accepted")
	service.tick(float(event.round.deadline))
	view=service.view(1,room,float(event.round.deadline))
	assert(view.race.won and view.has("reveal"))
	service._cancel_room(room,event,now)
	lesson.teacher=original_teacher
	print("LECTURE_PREDICTION PASS")

func verify_room_rapid_fire(game: Node,room: String,lesson: Dictionary) -> void:
	var classes: Node=game.lecture_classes
	var service: Node=classes.classroom_events.service
	var original_teacher: String=lesson.teacher
	var original_course: String=lesson.course
	lesson.teacher="brian";lesson.private_event_used=[]
	var now: float=classes._now()
	assert(service.start(room,now,[],"rapid_fire"))
	var view: Dictionary=service.view(1,room,now)
	assert(view.rapid_fire and is_equal_approx(float(view.seconds_left),15.))
	var event: Dictionary=service.rooms[room]
	assert(is_equal_approx(float(event.round.deadline)-float(event.round.started_at),15.))
	service._cancel_room(room,event,now)
	lesson.teacher=original_teacher
	lesson.course=original_course
	print("LECTURE_RAPID_FIRE PASS")

func verify_room_pop_quiz(game: Node,room: String,lesson: Dictionary) -> void:
	var classes: Node=game.lecture_classes
	var service: Node=classes.classroom_events.service
	var original_teacher: String=lesson.teacher
	lesson.teacher="mr_stone";lesson.private_event_used=[]
	var now: float=classes._now()
	assert(service.start(room,now,[],"pop_quiz",{},true))
	var view: Dictionary=service.view(1,room,now)
	assert(view.pop_quiz and view.stage=="active")
	assert(view.can_submit and is_equal_approx(float(view.seconds_left),35.))
	assert(not view.has("reveal") and not view.question.has("answer"))
	service._cancel_room(room,service.rooms[room],now)
	lesson.teacher=original_teacher
	print("LECTURE_POP_QUIZ PASS")
	await process_frame
