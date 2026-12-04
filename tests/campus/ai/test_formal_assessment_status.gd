extends SceneTree
## Actual Main, HTTP authoring/review and rendered HUD. Trusted local curriculum
## plus completed-delivery callbacks isolate the assessment transition; this is
## not another full teaching, movement, live OpenAI or multiplayer test.
const LessonPlan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Completed=preload("res://tests/campus/academics/completed_lecture_fixture.gd")
const Authored=preload("res://scripts/campus/academics/authored_assessment.gd")
const RETRY_STATUS="Retrying class preparation…"

var checks:=0
var failures: Array[String]=[]
var metrics: Dictionary={"scope":"Actual Main/local HTTP/completed-teaching fixture", "live_openai":false}

func _initialize() -> void:
	create_timer(90.).timeout.connect(func():
		push_error("FORMAL_ASSESSMENT_STATUS TIMEOUT")
		quit(1))
	call_deferred("run")

func check(condition: bool,label: String) -> bool:
	checks+=1
	if not condition:
		failures.append(label)
		push_error("FORMAL_ASSESSMENT_STATUS: "+label)
	return condition

func run() -> void:
	if not check(OS.get_environment("LABVOLT_TEST_OPENAI")=="1","The explicit local HTTP fixture must be enabled."):
		quit(1)
		return
	var game: Node=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for frame in 4:await process_frame
	var passed:=await exercise(game)
	var drained:=await teardown(game)
	metrics.checks=checks
	metrics.failures=failures
	metrics.passed=passed and drained and failures.is_empty()
	var output:=OS.get_environment("LABVOLT_STARTUP_CAPTURE")
	if not output.is_empty():
		var file:=FileAccess.open(output.path_join("formal_status_metrics.json"),FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(metrics,"  ")+"\n")
	print("FORMAL_ASSESSMENT_STATUS_RESULT ",JSON.stringify(metrics))
	if metrics.passed:print("FORMAL_ASSESSMENT_STATUS PASS")
	quit(0 if metrics.passed else 1)

func exercise(game: Node) -> bool:
	game.front.entered()
	game.school.start("Freeplay",0)
	# Entering from the real menu restores saved process states. Freeze these
	# fixture producers only after that handoff, then drive SchoolSession's real
	# transition explicitly so pending and ready states are both observable.
	for node: Node in [game.faculty,game.lecture_classes,game.school]:node.set_process(false)
	if not check(not game.school.is_processing(),"The transition fixture clock must be frozen after the menu handoff."):return false
	var client: Node=game.host_openai
	if not check(client.set_local_test_endpoint("http://127.0.0.1:28768/v1"),"The local fixture endpoint must be accepted."):return false
	if not check(client.set_session_key("sk-test-12345678901234567890"),"The fixture session key must be accepted."):return false
	if not check(client.configure("gpt-5.4-mini",128,"",true)==OK,"The fixture model must configure."):return false
	var connection: Dictionary=await client.verify_class_connection()
	if not check(connection.get("ok",false),"The production HTTP connection check must succeed."):return false
	var school: Node=game.school
	var started: Dictionary=school.request_activity({"mode":"Course","kind":"lecture","course_id":"MTH147","week":1,"difficulty":0})
	if not check(started.get("ok",false),"The actual formal math class must start."):return false
	var identity:=str(school.identities[1])
	var room:=str(school.activity.room.id)
	game.campus.request_room(room)
	game.player.global_position=game.campus.registry.vector(game.campus.registry.get_room(room).center)
	game.campus.set_viewer_position(game.player.global_position)
	LessonPlan.prepare_curriculum(school.presentation,school.activity)
	if not check(LessonPlan.apply_local_curriculum(school.presentation,417),"The trusted curriculum fixture must validate."):return false
	school.activity.lecture_curriculum=str(school.presentation.curriculum_provenance)
	school.activity.teaching=school.presentation
	if not check(Completed.deliver(school.activity),"Every required fact must have a validated completed-delivery callback."):return false
	school.activity.erase("teaching")
	school.phase="lesson"
	school.remaining=0.
	if not check(school.activity.get("ai_teaching",false),"Assessment generation must remain AI-enabled."):return false
	metrics.taught_facts=school.activity.lecture_taught_facts.size()
	var preparation_started:=Time.get_ticks_msec()
	school.activity.ai_status=RETRY_STATUS
	school.advance(0.)
	if not check(school.phase=="lesson" and not school._formal_paper_exists(identity),"Pending generation must not distribute a paper or enter assessment."):return false
	if not check(school.assessment_deadline<=0.,"The assessment clock must not start before a usable paper exists."):return false
	if not check(school.activity.get("ai_status","")==RETRY_STATUS,"Preparation status must be retained while the assessment is pending."):return false
	game.school_world.refresh()
	var pending_status:=str(school.activity.get("assessment_status",""))
	if not check(pending_status=="Preparing and checking the assessment…" and game.school_world.timer_label.text==pending_status and school.class_progress_label()==pending_status,"The real pending HUD must show the current assessment message exactly once."):return false
	var guest_pending: Dictionary=school._public_state(2)
	if not check(guest_pending.activity.get("assessment_status","")==pending_status and float(guest_pending.deadline)<=0.,"Guest snapshot must show the same pending status and no assessment deadline."):return false
	metrics.pending_label=game.school_world.timer_label.text
	metrics.pending_without_paper_or_deadline=true
	var deadline:=Time.get_ticks_msec()+25000
	while school.phase=="lesson" and Time.get_ticks_msec()<deadline:
		school.advance(0.)
		if school.phase=="assignment":break
		await process_frame
	metrics.preparation_ms=Time.get_ticks_msec()-preparation_started
	metrics.request_metrics=school.formal_assessment_plan.get("metrics",{}).duplicate(true)
	metrics.preparation_pending=school.formal_assessment_plan.get("pending",false)
	metrics.preparation_failed=school.formal_assessment_plan.get("failed",false)
	if not check(school.phase=="assignment", "A validated HTTP-authored assessment must become available within 25 seconds."):return false
	if not check(school._formal_paper_exists(identity) and school.assessment_deadline>0.,"The timer must start only after paper distribution."):return false
	if not check(is_equal_approx(school.remaining,1200.),"The newly distributed ordinary assessment must begin at 1,200 seconds."):return false
	if not check(str(school.activity.get("ai_status","")).is_empty(),"The successful distribution must clear obsolete AI preparation status."):return false
	var guest_ready: Dictionary=school._public_state(2)
	if not check(str(guest_ready.activity.get("ai_status","")).is_empty() and str(guest_ready.activity.get("assessment_status","")).is_empty() and guest_ready.deadline==school.assessment_deadline,"The normal guest snapshot must clear both obsolete statuses and retain the deadline."):return false
	var project: Dictionary=school._individual_project(identity)
	if not check(project.get("engine","")==Authored.ENGINE and project.get("ai_authored_assessment",false),"The paper must contain actual authored questions."):return false
	if not check(int(metrics.request_metrics.get("requests",0))>=2 and int(metrics.request_metrics.get("cache_hits",0))==0,"Fresh HTTP authoring and review must both execute."):return false
	for question: Dictionary in school.course_bridge.public_copy(project).questions:
		if not check(not question.has("answer") and not question.has("rubric") and not question.has("task"),"The public paper must not expose host keys, rubrics or numerical tasks."):return false
	game.school_world.refresh()
	if not check(game.school_world.timer_label.text==school.class_progress_label() and RETRY_STATUS not in game.school_world.timer_label.text,"The ready HUD label must show current assessment progress without stale retry status."):return false
	metrics.ready_label=game.school_world.timer_label.text
	metrics.initial_seconds=school.remaining
	metrics.question_count=project.questions.size()
	print("FORMAL_ASSESSMENT_STATUS_READY PASS")
	if DisplayServer.get_name()!="headless":
		var output:=OS.get_environment("LABVOLT_STARTUP_CAPTURE")
		if not check(not output.is_empty(),"The native check must have an isolated capture directory."):return false
		game.capture()
		for frame in 2:await process_frame
		await RenderingServer.frame_post_draw
		metrics.rendered_state={"label":game.school_world.timer_label.text,"expected":school.class_progress_label(),"label_visible":game.school_world.timer_label.is_visible_in_tree(),"player_enabled":game.player.enabled,"mode":school.mode,"school_processing":school.is_processing(),"remaining":school.remaining}
		print("FORMAL_ASSESSMENT_RENDERED_STATE ",JSON.stringify(metrics.rendered_state))
		var rendered:=root.get_texture().get_image()
		if not check(rendered!=null and not rendered.is_empty(),"The actual game framebuffer must be available."):return false
		if not check(rendered.save_png(output.path_join("formal_assessment_ready.png"))==OK,"The native status capture must save successfully."):return false
		metrics.native_capture=true
		if not check(metrics.rendered_state.label_visible,"The actual assessment label must remain visible in the rendered frame."):return false
		if not check(metrics.rendered_state.label==metrics.rendered_state.expected,"The rendered label must match current assessment progress."):return false
		if not check(not metrics.rendered_state.school_processing,"The fixture clock must remain frozen during capture."):return false
		print("FORMAL_ASSESSMENT_STATUS_RENDERED PASS")
	return true

func teardown(game: Node) -> bool:
	var client: Node=game.host_openai
	game.front.in_game=false
	for node: Node in [game.faculty,game.lecture_classes,game.school]:node.set_process(false)
	game.session.leave()
	client.cancel_background_generation()
	var deadline:=Time.get_ticks_msec()+10000
	while (game.faculty.character_jobs>0 or not client.active_requests.is_empty() or client.busy or client.background_busy or client.speech_busy) and Time.get_ticks_msec()<deadline:
		await process_frame
	var drained: bool=game.faculty.character_jobs==0 and client.active_requests.is_empty() and not client.busy and not client.background_busy and not client.speech_busy
	check(drained,"All active character/HTTP work must drain before Main teardown.")
	await process_frame
	await process_frame
	game.queue_free()
	for frame in 4:await process_frame
	return drained
