extends SceneTree
const Plan = preload("res://scripts/campus/academics/ai_assessment_plan.gd")
const Provider = preload("res://scripts/campus/academics/course_bridge.gd")
const Authored = preload("res://scripts/campus/academics/authored_assessment.gd")
const Segments=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const FullFixtures=preload("res://tests/campus/academics/full_dynamic_lecture_fixtures.gd")
const Route=preload("res://scripts/campus/academics/classroom_teacher_route.gd")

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
	classes._publish()
	print("AI_ROOM_ASSESSMENT PASS")
	# The standalone HTTP fixture supplies assessment responses, not arbitrary
	# fresh lecture compositions. Keep automatic lecture producers stopped
	# while this test exercises event projection and the assessment boundary.
	for node: Node in [game.faculty,classes,game.school]:node.set_process(false)
	game.faculty._clear_speech()
	client.cancel_background_generation()

	var room_lecture:="ety155_lecture"
	game.player.global_position=classes.signs[room_lecture].desk
	classes._apply(1,"start",room_lecture,{"kind":"lecture","course_id":"ETY155","week":1,"difficulty":0})
	assert(classes.classes.has(room_lecture))
	var room_lesson: Dictionary=classes.classes[room_lecture]
	room_lesson.phase="lesson"
	room_lesson.deadline=classes._now()+classes.LessonSeconds
	assert(game.faculty._curriculum_ready(room_lecture,room_lesson,room_lesson.teaching,false),"Room curriculum failed: "+str(room_lesson.get("curriculum_error","")))
	assert(room_lesson.get("lecture_curriculum","")=="predefined")
	assert(room_lesson.teaching.get("curriculum_provenance","")=="predefined")
	assert(Segments.enabled(room_lesson.teaching.stages[0]))
	assert(classes._sign(1,room_lecture)=="")
	_prepare_room_event_fixture(room_lesson)
	verify_room_laps(game,room_lecture,room_lesson)
	verify_room_pitch(game,room_lecture,room_lesson)
	verify_room_prediction(game,room_lecture,room_lesson)
	verify_room_rapid_fire(game,room_lecture,room_lesson)
	verify_room_pop_quiz(game,room_lecture,room_lesson)
	verify_room_break(game,room_lecture,room_lesson)
	classes.classes.erase(room_lecture)
	classes._publish()
	game.faculty._clear_speech()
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
	assert(game.faculty._curriculum_ready(lecture_room,school.activity,school.presentation,true),"Formal curriculum failed: "+str(school.activity.get("curriculum_error","")))
	assert(school.activity.get("lecture_curriculum","")=="predefined")
	assert(school.presentation.get("curriculum_provenance","")=="predefined")
	assert(Segments.enabled(school.presentation.stages[0]))
	# Movement is a separate geometry/route check, not a reason to send
	# unsupported provider requests. Start in a collision-checked pose that
	# actually obstructs the slide and require the production director to
	# move clear. Full real speech/visual delivery is covered by native peers.
	var board: Node3D=game.faculty._lecture_stroke_board(lecture_room) as Node3D
	assert(is_instance_valid(board))
	var half_width: float=float(board.writing_size.x)*.5
	var center: Vector3=game.campus.registry.vector(game.campus.registry.get_room(lecture_room).center)
	var toward:=board.global_basis.z.normalized()
	if toward.dot(center-board.global_position)<0.:toward=-toward
	var origin:=Vector3.INF
	for distance in [.95,1.25,1.65,2.1,2.5]:
		var candidate:=board.global_position+toward*float(distance)
		candidate.y=lecturer.global_position.y
		if game.campus.registry.room_contains(lecture_room,candidate) and absf(board.to_local(candidate).x)<half_width-.4 and Route.clear_step(game,candidate,candidate):
			origin=candidate;break
	assert(origin.is_finite(),"Formal route fixture has no clear starting pose")
	lecturer.global_position=origin
	assert(game.faculty._stand_beside_slide(lecture_room,str(school.activity.teacher),"formal-assessment-route"),"Formal instructor could not plan a slide-side route")
	var reached:=false
	for frame in 900:
		await physics_frame
		game.faculty._step_classroom_routes(1./60.)
		assert(game.campus.registry.room_contains(lecture_room,lecturer.global_position) and absf(lecturer.global_position.y-origin.y)<.02)
		if lecturer.global_position.distance_to(origin)>.25 and absf(board.to_local(lecturer.global_position).x)>=half_width+.18:
			reached=true;break
	assert(reached,"Formal instructor did not walk clear of the slide")
	assert(str(game.faculty.classroom_route_seen.get(lecture_room,"")).begins_with("lecture:slide-side:"))
	print("AI_FORMAL_LECTURER_MOVEMENT PASS")
	var passed:=await exercise_formal_assessment(game,school,client,identity)
	var settled:=await drain_assessment_session(game,client)
	return passed and settled

var formal_failures: Array[String]=[]

func formal_check(condition: bool,message: String) -> bool:
	if not condition:
		formal_failures.append(message)
		push_error("AI_FORMAL_ASSESSMENT: "+message)
	return condition

func exercise_formal_assessment(game: Node,school: Node,client: Node,identity: String) -> bool:
	# Explicit synthetic delivery on validated, fixture-reviewed plans.
	# Actual narration, visuals and ENet are tested by native lecture peers.
	if not await complete_assessment_fixture(school,client):return false
	school.remaining=0.0
	var old_project: Dictionary=school._individual_project(identity).duplicate(true)
	var retry_status:="Retrying class preparation…"
	var expected_pending:="Preparing and checking the assessment…"
	school.activity.ai_status=retry_status
	school.advance(0.0)
	formal_check(school.phase=="lesson","Pending authoring must not enter assignment")
	formal_check(not school._formal_paper_exists(identity) and school.assessment_deadline<=0.,"Pending authoring must not issue a paper or start the clock")
	formal_check(school.activity.get("assessment_status","")==expected_pending,"Assessment must own its pending status")
	game.school_world.refresh()
	formal_check(game.school_world.timer_label.text==expected_pending and school.class_progress_label()==expected_pending,"HUD must display the assessment status once, not append old teaching text: "+game.school_world.timer_label.text)
	formal_check(game.school_world.whiteboard.text.begins_with("CLASS • "+expected_pending+"\n"),"Legacy whiteboard and HUD must consume the same pending status")
	var pending_snapshot: Dictionary=school._public_state(2)
	formal_check(pending_snapshot.activity.get("assessment_status","")==expected_pending and float(pending_snapshot.deadline)<=0.,"Guest must receive the same pending status and no running clock")
	var timeout:=Time.get_ticks_msec()+25000
	var premature:=false
	while school.phase=="lesson" and Time.get_ticks_msec()<timeout:
		if school._formal_paper_exists(identity) or school.assessment_deadline>0.:premature=true
		school.advance(0.0)
		if school.phase=="assignment":break
		if school.formal_assessment_plan.get("failed",false):break
		await process_frame
	formal_check(not premature,"Paper or deadline appeared before distribution")
	if not formal_check(school.phase=="assignment","Authored assessment did not become ready: "+str(school.formal_assessment_plan.get("status",""))+" "+str(school.formal_assessment_plan.get("error",""))):return false
	var deadline: float=school.assessment_deadline
	formal_check(school._formal_paper_exists(identity) and deadline>0.,"Assignment must have an issued paper and a deadline")
	formal_check(is_equal_approx(school.remaining,1200.),"New assessment must start at 1,200 seconds")
	formal_check(str(school.activity.get("ai_status","")).is_empty() and str(school.activity.get("assessment_status","")).is_empty(),"Both preparation statuses must clear on issue")
	var guest: Dictionary=school._public_state(2)
	formal_check(str(guest.activity.get("ai_status","")).is_empty() and str(guest.activity.get("assessment_status","")).is_empty() and guest.deadline==deadline,"Guest projection must contain the ready state and original deadline")
	game.school_world.refresh()
	formal_check(game.school_world.timer_label.text=="Assignment · 20:00" and school.class_progress_label()==game.school_world.timer_label.text,"Ready HUD must show the full assessment clock without preparation text")
	formal_check(game.school_world.whiteboard.text.begins_with("CLASS • Assignment · 20:00\n"),"Legacy whiteboard must consume the same ready status")
	var assigned: Dictionary=school._individual_project(identity)
	formal_check(assigned.get("ai_authored_assessment",false) and assigned.get("engine","")==Authored.ENGINE and assigned.get("assessment_id","")==old_project.get("assessment_id",""),"Authored paper must retain the official attempt identity")
	formal_check(assigned.get("questions",[]).size()>=6 and assigned.get("questions",[])!=old_project.get("questions",[]),"Authored questions must replace the old seed-only paper")
	formal_check(assigned.get("assessment_policy",{}).get("default_seconds",0)==1200,"Assessment policy must remain twenty minutes")
	var measurements: Dictionary=school.formal_assessment_plan.get("metrics",{})
	formal_check(int(measurements.get("requests",0))>=2 and int(measurements.get("cache_hits",0))==0,"Fresh HTTP generation and independent review must actually run")
	if assigned.get("engine","")==Authored.ENGINE and not assigned.get("questions",[]).is_empty():
		var payload:=preload("res://scripts/campus/academics/pending_assessment.gd").explanation_payload(assigned.questions,{})
		var rubric:=preload("res://scripts/campus/academics/explanation_grading.gd")
		var blank:=rubric.combine(school._objective_grade(assigned,{}),payload,rubric.blank_answers(payload))
		formal_check(float(blank.get("score",-1.))==0.,"Blank authored work must grade zero")
		for question: Dictionary in school.course_bridge.public_copy(assigned).questions:
			formal_check(not question.has("answer") and not question.has("rubric") and not question.has("task"),"Public assessment must not expose answer keys or private tasks")
	var issued: Array=school.papers.values().filter(func(paper):return str(paper.get("identity",""))==identity and str(paper.get("assessment_id",""))==school.assessment_id and not paper.get("lesson",true))
	formal_check(issued.size()==1,"Exactly one assessment paper must exist for the host")
	school.advance(0.)
	formal_check(school.assessment_deadline==deadline and school._formal_paper_exists(identity),"Repeated progress ticks must not restart the timer or reissue the assessment")
	formal_check(school.papers.values().filter(func(paper):return str(paper.get("identity",""))==identity and str(paper.get("assessment_id",""))==school.assessment_id and not paper.get("lesson",true)).size()==1,"Repeated progress ticks must not duplicate papers")
	print("AI_FORMAL_ASSESSMENT_DIAGNOSTICS ",JSON.stringify({"failures":formal_failures,"phase":school.phase,"pending_status":expected_pending,"ready_label":game.school_world.timer_label.text,"requests":measurements.get("requests",0),"question_count":assigned.get("questions",[]).size(),"deadline_preserved":school.assessment_deadline==deadline}))
	var capture_dir:=OS.get_environment("LABVOLT_STARTUP_CAPTURE")
	if DisplayServer.get_name()!="headless" and not capture_dir.is_empty():
		game.capture()
		for frame in 2:await process_frame
		await RenderingServer.frame_post_draw
		formal_check(game.school_world.timer_label.is_visible_in_tree() and game.school_world.timer_label.text==school.class_progress_label(),"Rendered HUD must match the current progress text")
		var rendered:=root.get_texture().get_image()
		if formal_check(rendered!=null and not rendered.is_empty(),"Native framebuffer must be available"):
			formal_check(rendered.save_png(capture_dir.path_join("formal_assessment_ready.png"))==OK,"Native HUD capture must save")
	if formal_failures.is_empty():
		print("AI_FORMAL_STATUS_READY PASS")
		print("AI_FORMAL_ASSESSMENT PASS")
	return formal_failures.is_empty()

func drain_assessment_session(game: Node,client: Node) -> bool:
	# Invalidate the real session and its request guards even when an earlier
	# assertion failed. Let requests unwind before destroying their owner.
	for node: Node in [game.faculty,game.lecture_classes,game.school]:node.set_process(false)
	game.front.in_game=false
	game.session.leave()
	client.cancel_background_generation()
	var settle_by:=Time.get_ticks_msec()+10000
	var settled:=false
	while Time.get_ticks_msec()<settle_by:
		settled=game.faculty.character_jobs==0 and game.faculty.segment_plan_requests.is_empty() and client.active_requests.is_empty() and not client.busy and not client.background_busy and not client.speech_busy
		if settled:break
		await process_frame
	if not settled:push_error("AI_ASSESSMENT_PLAN could not drain active character/HTTP work before teardown")
	else:print("AI_ASSESSMENT_PLAN_IDLE PASS")
	await process_frame
	await process_frame
	game.queue_free()
	for frame in 4:await process_frame
	return settled

func complete_assessment_fixture(school: Node,client: Node) -> bool:
	var state: Dictionary=school.activity
	var presentation: Dictionary=school.presentation
	var teacher:=str(state.teacher)
	var source_version:=str(presentation.curriculum_source.source_version)
	var session:=Segments.Generation.ensure_session(state,str(school.assessment_id)+":assessment-fixture",source_version)
	var exported:=FullFixtures.build(str(state.course_id),int(state.week),teacher)
	if not exported.errors.is_empty() or str(exported.source_version)!=source_version:
		push_error("Formal assessment fixture source validation failed: "+str(exported.errors))
		return false
	for index in presentation.stages.size():
		var stage:=Segments.preparation_stage(presentation,index)
		if not Segments.enabled(stage):continue
		stage.generated_presentation=true;stage.presentation_session_id=session
		stage.has_board=true;stage.participant_count=1;stage.classroom_events_available=false
		var items: Array=[]
		for fact: Dictionary in stage.trusted_facts:
			var original: Dictionary=exported.items.get(str(fact.id),{})
			if original.is_empty():
				push_error("Assessment fixture missing requirement "+str(fact.id))
				return false
			items.append(original.duplicate(true))
		var validated:=Segments.validate(JSON.stringify({"version":Segments.VERSION,"segment_id":stage.id,"session_id":session,"source_version":source_version,"minisegments":items}),stage,state,Segments.MAX_ASSEMBLED_CHARS,true)
		if not validated.get("ok",false):
			push_error("Formal assessment fixture plan failed: "+str(validated.get("errors",[])))
			return false
		var guard:=func():return school.phase=="lesson" and is_same(school.activity,state)
		var reviewed:=await Segments.review(client,stage,validated.plan,guard)
		if not reviewed.get("ok",false):
			push_error("Formal assessment fixture review failed: "+str(reviewed.get("errors",reviewed.get("error",""))))
			return false
		var plan: Dictionary=reviewed.plan
		plan.teacher={"id":teacher}
		plan.origin="ai"
		Segments.install(state,stage,plan)
		if not plan.get("presentation_ready",false):
			push_error("Formal assessment fixture presentation failed: "+str(plan.get("presentation_errors",[])))
			return false
		state.lecture_segment=index
		# A plan that has not finished cannot issue an assessment even if
		# someone supplies a completion flag. Check this real gate first.
		if index==presentation.stages.size()-1:
			state.lecture_completed_segment=index
			school.advance(0.)
			assert(school.phase=="lesson" and not state.has("lecture_completed_segment"))
		for item: Dictionary in plan.minisegments:
			var action: Dictionary={"plan_instance":plan.instance,"source_version":plan.source_version,"minisegment_id":item.id,"covered_fact_ids":item.completion_requirements,"delivery_validated":true,"presentation_version":2,"presentation_complete":true,"actual_narration":item.narration,"delivery_mode":"explained","caption_presented":true,"visual_completed":true}
			if not Segments.finish(state,index,action,true):
				push_error("Formal assessment fixture could not record completion for "+str(item.id))
				return false
		assert(plan.completed and int(plan.cursor)==plan.minisegments.size())
	assert(state.lecture_taught_facts.size()==presentation.curriculum_source.facts.size())
	print("AI_FORMAL_COMPLETED_EVIDENCE_FIXTURE PASS (synthetic delivery, real validated plan/cursor contract)")
	return true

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
	var now: float=classes._now()
	# The new fixed-segment curriculum owns its pacing. The legacy random
	# boundary scheduler may not add an unplanned break to such a lecture.
	lesson.lecture_segment=0
	assert(classes._stage(lesson).get("predefined_curriculum",false))
	assert(not events.teaching_boundary(room,lesson,now))
	assert(events.teaching_break_remaining(str(lesson.id),now)==0.)
	# Exercise the existing active-break UI and expiry with a clearly scoped
	# legacy break fixture, without re-enabling random break scheduling.
	var schedule: Dictionary=events.attempted.get_or_add(str(lesson.id),{})
	schedule.break_until=now+20.
	schedule.break_room=room
	classes._publish()
	assert(classes.public_classes[room].ai_status=="Short lecture break")
	assert(events.teaching_boundary(room,lesson,now+19.9))
	assert(not events.teaching_boundary(room,lesson,now+20.))
	events.attempted.erase(str(lesson.id))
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
