extends SceneTree
## Full Main scene, offline authority, production class preparation and delivery.
## The loopback HTTP fixture returns source-specific authored compositions and
## synthetic speech. No ENet/relay, live AI, or manually granted fact coverage.
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Lesson=preload("res://scripts/campus/academics/class_lesson_plan.gd")
var game: Node
var state: Dictionary={}
var room: String
var deadline: int
var speech_finished:=0
var observed_slides:=0
var attempted_events: Dictionary={}
var last_status: String=""
var failure: String=""
var course: String
var week: int
var teacher: String

func _initialize() -> void:call_deferred("run")
func check(condition: bool,message: String) -> bool:
	if condition:return true
	failure=message
	push_error("SINGLEPLAYER_LECTURE FAIL: "+message+" "+JSON.stringify({"phase":state.get("phase",""),"status":state.get("ai_status",""),"generation_status":state.get("lecture_plan_status",""),"preparation":state.get("lecture_preparation",{}),"generation_failures":state.get("lecture_preparation_failures",{}),"assessment_status":state.get("assessment_status",""),"metrics":state.get("lecture_metrics",{})}))
	quit(1)
	return false

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not check(args.size()==4,"Use -- COURSE WEEK TEACHER FIXTURE_PORT"):return
	course=args[0];week=args[1].to_int();teacher=args[2]
	room="elm253_lecture" if course=="ELM253" else ("ety155_lecture" if course=="ETY155" else "lecture_north_west")
	deadline=Time.get_ticks_msec()+1500000
	create_timer(1510.).timeout.connect(func():check(false,"Lecture watchdog expired"))
	game=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for frame in 4:await process_frame
	game.front.entered()
	game.school.start("Freeplay",0)
	var provider: Node=game.host_openai
	if not check(provider.set_local_test_endpoint("http://127.0.0.1:"+args[3]+"/v1") and provider.set_session_key("sk-test-12345678901234567890"),"Could not configure isolated HTTP fixture"):return
	provider.tts_enabled=true;provider.tts_model="gpt-4o-mini-tts"
	if not check(provider.configure("gpt-5.4-mini",1200,"",true)==OK,"Fixture model could not be configured"):return
	if not check(not game.session.online and game.session.roster.size()==1 and game.school.identities.has(1),"Singleplayer identity was not initialized"):return
	var classes: Node=game.lecture_classes
	game.campus.request_room(room)
	var desk: Vector3=classes.signs[room].desk
	game.player.global_position=desk
	game.player.enabled=false
	game.campus.set_viewer_position(desk)
	await physics_frame
	await physics_frame
	game.player.global_position=desk
	game.session.send_pose({"position":desk})
	classes._send("start",room,{"kind":"lecture","course_id":course,"week":week,"difficulty":0,"teacher_override":teacher,"npc_student_count":0})
	if not check(classes.classes.has(room),"Ordinary room start rejected"):return
	state=classes.classes[room]
	if not check(state.get("teacher","")==teacher and state.get("course","")==course and int(state.get("week",0))==week,"Runtime class does not match the requested teacher/course/week"):return
	classes._send("sign",room,{})
	if not check(state.students.size()==1,"Singleplayer attendance was rejected"):return
	var instructor: Node=game.faculty
	instructor.speech_player.utterance_finished.connect(func(channel,_serial,delivered):
		if channel==room and delivered:speech_finished+=1)
	# Only remove the arrival wait, never the real generation/delivery gate.
	state.deadline=classes._now()
	if not await until(func():return state.phase=="lesson","all fresh segments ready before teaching"):return
	var presentation: Dictionary=state.teaching
	if not check(state.get("lecture_curriculum","")=="predefined" and Plans.prepared_count(presentation,state)==presentation.stages.size(),"Lesson began before every predefined segment was prepared"):return
	var session: String=state.get("presentation_session_id","")
	if not check(not session.is_empty() and state.get("lecture_preparation_ready",false),"Missing validated preparation session"):return
	var recovered_ids: Array=[]
	for index in presentation.stages.size():
		var plan: Dictionary=state.lecture_segment_plans.get(str(index),{})
		var stage:=Plans.preparation_stage(presentation,index)
		if not check(Plans.prepared_for_session(plan,stage,str(stage.source_fingerprint),session),"Unreviewed or stale plan at segment "+str(index)):return
		recovered_ids.append_array(plan.get("validation",{}).get("source_recovered_ids",[]))
		for item: Dictionary in plan.get("minisegments",[]):
			if not item.get("completion_requirements",[]).is_empty() and not check(item.get("prepared_slide",{}).get("ok",false),"Missing compiled instructional presentation: "+str(item.id)):return
	print("SINGLEPLAYER_LECTURE_GENERATION_READY ",JSON.stringify({"course":course,"week":week,"teacher":teacher,"segments":presentation.stages.size(),"facts":presentation.curriculum_source.facts.size(),"preparation":state.lecture_preparation,"source_recovered_ids":recovered_ids}))
	# Use the production chair interaction so the teacher sees a seated learner.
	var selected:=-1
	var nearest:=INF
	for index in game.chairs.size():
		var chair: Node3D=game.chairs[index]
		if chair.occupant!=0 or chair.reserved_peer!=0 or not chair.npc_occupant.is_empty() or not game.campus.registry.room_contains(room,chair.global_position):continue
		if desk.distance_squared_to(chair.global_position)<nearest:
			nearest=desk.distance_squared_to(chair.global_position);selected=index
	if not check(selected>=0,"No classroom seat available"):return
	game.player.global_position=game.chairs[selected].global_position+Vector3(0.,.12,.45)
	game.session.send_pose({"position":game.player.global_position})
	game._request_chair(selected)
	if not await until(func():return is_instance_valid(game.player.seated),"ordinary chair interaction"):return
	if not await until(func():return state.phase=="assignment","all required facts delivered and lecture completes"):return
	var complete:=Lesson.completed_presentation(presentation,state)
	var receipts: Dictionary=state.get("lecture_taught_facts",{})
	if not check(complete.get("coverage_complete",false) and complete.get("taught_fact_ids",[]).size()==presentation.curriculum_source.facts.size(),"Lecture ended without complete source coverage"):return
	for fact: Dictionary in presentation.curriculum_source.facts:
		var receipt: Variant=receipts.get(str(fact.id))
		if not check(receipt is Dictionary,"Missing delivery receipt for "+str(fact.id)):return
		if not check(int(receipt.get("serial",0))>0 and int(receipt.get("segment",-1))>=0,"Invalid delivery receipt for "+str(fact.id)):return
	if not check(speech_finished>0 and observed_slides>0,"No actual presentation and speech playback observed"):return
	if not check(not game.session.online and game.session.roster.size()==1,"Fixture unexpectedly entered multiplayer"):return
	print("SINGLEPLAYER_LECTURE_COMPLETE ",JSON.stringify({"course":course,"week":week,"teacher":teacher,"facts_delivered":complete.taught_fact_ids.size(),"segments":presentation.stages.size(),"speech_finished":speech_finished,"slide_samples":observed_slides,"source_recovered_ids":recovered_ids,"metrics":state.get("lecture_metrics",{})}))
	# Stop new work and drain canceled async requests before destroying Main.
	for node: Node in [instructor,classes,game.school]:node.set_process(false)
	game.session.leave()
	game.front.in_game=false
	provider.cancel_background_generation()
	var end:=Time.get_ticks_msec()+10000
	while Time.get_ticks_msec()<end and (instructor.character_jobs>0 or not instructor.segment_plan_requests.is_empty() or not provider.active_requests.is_empty() or provider.busy or provider.speech_busy or provider.background_busy):
		await process_frame
	if not check(instructor.character_jobs==0 and instructor.segment_plan_requests.is_empty() and provider.active_requests.is_empty() and not provider.busy and not provider.speech_busy and not provider.background_busy,"Outstanding lecture work did not settle"):return
	state={}
	await process_frame
	game.queue_free()
	for frame in 4:await process_frame
	print("SINGLEPLAYER_LECTURE PASS")
	quit(0)

func until(predicate: Callable,label: String) -> bool:
	var local_end:=mini(deadline,Time.get_ticks_msec()+15000) if label=="ordinary chair interaction" else deadline
	while Time.get_ticks_msec()<local_end and failure.is_empty():
		if not check(not state.get("preparation_failed",false) and not state.get("lecture_delivery_failed",false),"Generation or delivery failed during "+label):return false
		var status:=str(state.get("phase",""))+" "+str(state.get("lecture_segment",0))+" "+str(state.get("ai_status",""))
		if status!=last_status:
			last_status=status;print("SINGLEPLAYER_LECTURE_PROGRESS ",status)
		if not state.get("lecture_presentation_slide",{}).is_empty():observed_slides+=1
		if predicate.call():return true
		participate()
		await create_timer(.1).timeout
	return check(false,"Timed out: "+label)

func participate() -> void:
	var view: Control=game.lecture_classes.classroom_events.presentation
	if not is_instance_valid(view):return
	if not view.lap_decline_target.is_empty():view.decline_laps();return
	if not is_instance_valid(view.panel):return
	var panel: Control=view.panel
	var key:=str(view.active_id)+":"+str(panel.displayed_step)
	if Time.get_ticks_msec()-int(attempted_events.get(key,0))<2000:return
	attempted_events[key]=Time.get_ticks_msec()
	if is_instance_valid(panel.options):panel.options.select(0)
	if is_instance_valid(panel.entry):panel.entry.text="Check the stated relationship and its units."
	if is_instance_valid(panel.hand_button) and not panel.hand_button.disabled:panel.hand_changed.emit(true)
	if is_instance_valid(panel.contribution_entry):panel.contribution_entry.text="Check units and connections.";panel.contributed.emit(panel.contribution_entry.text)
	if is_instance_valid(panel.explanation_entry):panel.explanation_entry.text="Use the stated relationship.";panel.explained.emit(panel.explanation_entry.text)
	if is_instance_valid(panel.agree_button) and not panel.agree_button.disabled:panel.vote_requested.emit(true)
	if is_instance_valid(panel.submit_button) and not panel.submit_button.disabled:panel._submit()
