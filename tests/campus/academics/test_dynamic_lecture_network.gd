extends SceneTree
## Native Main scene + real ENet peers + local HTTP fixture. Every curriculum
## fact must finish production narration; this test never sets coverage or
## finishes an event/assessment directly. Synthetic one-second audio verifies
## transport and playback lifecycle, not natural speech quality or live AI.
const ROOM:="ety155_lecture"
const PORT:=26370
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Progression=preload("res://scripts/campus/academics/course_progression_adapter.gd")
var game: Node
var host:=false
var room_start:=false
var deadline:=0
var failed:=false
var class_id:=""
var state: Dictionary={}
var presentation: Dictionary={}
var teacher:=""
var peer:=0
var started_ms:=0
var last_progress:=0
var action_serial:=-1
var metrics:={"live_ai":false,"synthetic_audio":true,"action_types":{},"events":{},"speech_started":0,"speech_finished":0,"speech_cancelled":0,"pauses":0,"resumes":0,"public_samples":0,"retry_count":0,"board_samples":0,"slide_samples":0}
var captured: Dictionary={}
var previous_taught: Dictionary={}
var attempted_ui: Dictionary={}
var retry_wait: Dictionary={}
var interruption_requested:=false
var interruption_verified:=false
var capture_dir:=""
var waiting_for:="initialization"
var class_started_ms:=0
var performance_sample_ms:=0
var fps_samples: Array[float]=[]
var snapshot_bytes: Array[int]=[]
var sent_bytes:=0
var received_bytes:=0
var enrolled_identities: Array[String]=[]
var observed_npc_activity: Dictionary={}

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2 or args[0] not in ["host","guest"] or args[1] not in ["formal","room"]:
		push_error("Use -- host|guest formal|room");quit(2);return
	host=args[0]=="host";room_start=args[1]=="room"
	capture_dir=OS.get_environment("LABVOLT_LECTURE_CAPTURE")
	if not capture_dir.is_empty():DirAccess.make_dir_recursive_absolute(capture_dir)
	started_ms=Time.get_ticks_msec()
	var configured_timeout:=OS.get_environment("LABVOLT_LECTURE_TIMEOUT_SECONDS")
	var parsed_timeout:=configured_timeout.to_float()
	var timeout_seconds:=clampi(ceili(parsed_timeout),120,7200) if configured_timeout.is_valid_float() and is_finite(parsed_timeout) else 1200
	deadline=started_ms+timeout_seconds*1000
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for index in 4:await process_frame
	game.front.entered()
	# Use the shipped Low graphics preset on software-rendered verification
	# machines. Gameplay, simulation clocks and classroom rules stay unchanged.
	if DisplayServer.get_name()!="headless":game.ui.graphics_controller.preset("Low")
	game.faculty.speech_player.utterance_started.connect(func(channel,_serial):
		if channel==ROOM:
			metrics.speech_started+=1
			if not metrics.has("first_audio_seconds"):metrics.first_audio_seconds=float(Time.get_ticks_msec()-class_started_ms)/1000.)
	game.faculty.speech_player.utterance_finished.connect(func(channel,serial,delivered):
		if channel==ROOM:
			if delivered:metrics.speech_finished+=1
			else:
				var result: Dictionary=game.faculty.speech_player.presentation_result(channel,serial)
				var kind:="caption_finished" if result.get("caption",false) else "virtual_audio_finished" if result.get("virtual_audio",false) else "unpresented_finished"
				metrics[kind]=int(metrics.get(kind,0))+1)
	game.faculty.speech_player.channel_paused.connect(func(channel):
		if channel==ROOM:metrics.pauses+=1)
	game.faculty.speech_player.channel_resumed.connect(func(channel):
		if channel==ROOM:metrics.resumes+=1)
	var desk: Vector3=game.lecture_classes.signs[ROOM].desk
	if host:
		if not configure_provider():fail("Could not configure the explicit local AI fixture");return
		preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd").seed(game.lecture_classes.classroom_students.population,24)
		if game.session.host_game("Dynamic Host",PORT)!=OK:fail("Could not start ENet host");return
		print("DYNAMIC_LECTURE_HOST_READY route=",args[1])
		if not await until(func():return game.school.identities.size()==2 and game.session.roster.size()==2,"two authenticated humans"):return
		enrolled_identities.assign(game.school.identities.values())
		peer=int(game.session.roster.keys().filter(func(id):return int(id)!=1)[0])
		move_to(desk)
		if not await until(func():return game.lecture_classes._inside(peer,ROOM),"guest reaches classroom"):return
		class_started_ms=Time.get_ticks_msec()
		if room_start:
			game.lecture_classes._send("start",ROOM,{"kind":"lecture","course_id":"ETY155","week":1,"difficulty":0,"teacher_override":"mr_stone"})
			if not game.lecture_classes.classes.has(ROOM):fail("Room desk did not start class");return
			state=game.lecture_classes.classes[ROOM];class_id=str(state.id);teacher=str(state.teacher)
			# A room may legitimately roll zero classmates. This scenario needs
			# their assessment path, using the production allocator's minimum.
			if state.get("classmates",{}).is_empty():
				var present: Array[Vector3]=[]
				for student in game.session.roster:present.append(game.lecture_classes._position(int(student)))
				game.lecture_classes.classroom_students.start(state,state.room,present,game.lecture_classes._now(),1)
				state.classmate_assessment=game.school.course_bridge.generate("ETY155",1,"lecture",0,94178)
			if not check(not state.get("classmates",{}).is_empty(),"Production allocator could not provide a required test classmate"):return
			game.lecture_classes._send("sign",ROOM,{})
			if not await until(func():return state.students.size()==2,"both humans sign classroom attendance"):return
			# Only the arrival wait is skipped; teaching remains entirely driven by
			# the same narration/coverage/event controller used in ordinary play.
			state.deadline=game.lecture_classes._now()
		else:
			var started: Dictionary=game.school.start_activity({"mode":"Course","course_id":"ETY155","kind":"lecture","week":1,"difficulty":0,"lecture_room":ROOM,"ai_teaching":true})
			if not started.get("ok",false):fail("Formal class could not start: "+str(started));return
			state=game.school.activity;class_id=str(game.school.assessment_id);teacher=str(state.teacher)
			move_to(desk)
			game.school.class_start.deadline_usec=Time.get_ticks_usec()
		state._lecture_rng_seed=94178
		state.erase("_lecture_rng_state")
		if not await until(func():return phase()=="lesson" and not classmates().is_empty(),"teaching starts with NPC classmates"):return
		metrics.class_preparation_seconds=float(Time.get_ticks_msec()-class_started_ms)/1000.
		if not await take_seat(desk):return
		if not await until(func():return state.get("lecture_curriculum","") in ["generated","validated_cache"],"validated generated curriculum"):return
		presentation=state.teaching if room_start else game.school.presentation
		if not check(presentation.get("curriculum_provenance","") in ["generated","validated_cache"],"Local fallback was reported as generated curriculum"):return
		metrics.required_facts=presentation.curriculum_source.facts.size()
		metrics.segments=presentation.stages.size();metrics.teacher=teacher;metrics.class_id=class_id
		print("DYNAMIC_LECTURE_CURRICULUM ",JSON.stringify({"facts":metrics.required_facts,"segments":metrics.segments,"teacher":teacher}))
		if not await until(func():return game.faculty.ai_busy.has(peer) or game.faculty.questions.any(func(item):return int(item.peer)==peer),"guest typed question reaches host queue"):return
		print("DYNAMIC_LECTURE_GUEST_QUESTION_ACCEPTED")
		var interruption_facts: Dictionary=state.get("lecture_taught_facts",{}).duplicate(true)
		var interruption_serial:=int(state.get("lecture_action_serial",0))
		game.faculty._question_request(1,ROOM,"Why must a voltage measurement compare two connection points?",teacher,class_id)
		print("DYNAMIC_LECTURE_HOST_QUESTION_SENT")
		interruption_requested=true
		if not await until(func():return not game.faculty.lesson_question_active(ROOM) and int(state.get("lecture_action_serial",0))>interruption_serial,"concurrent questions finish and teaching resumes"):return
		if not check(interruption_facts.keys().all(func(id):return state.get("lecture_taught_facts",{}).has(id)),"Interruption lost already delivered facts"):return
		interruption_verified=true;metrics.interruptions_verified=true
		print("DYNAMIC_LECTURE_INTERRUPTION_RESUMED")
		if not await until(func():return phase()=="assignment","all facts taught and usable assessment distributed"):return
		var complete:=Plan.completed_presentation(presentation,state)
		if not check(complete.coverage_complete and complete.taught_fact_ids.size()==metrics.required_facts,"Assessment began before actual curriculum coverage"):return
		var timer:=remaining_assessment()
		if not check(absf(timer-1200.)<6.,"Assessment timer did not begin with twenty minutes after preparation"):return
		metrics.initial_assessment_seconds=timer
		if not await until(func():return not assessment_for(1).is_empty() and not assessment_for(peer).is_empty(),"both assessment papers exist"):return
		var paper:=assessment_for(1)
		if not check(paper.project.get("ai_authored_assessment",false) and paper.project.questions.size()>=6,"Assessment fell back to course-engine questions"):return
		metrics.questions=paper.project.questions.size()
		if not await answer_and_submit(paper,true):return
		if not await until(func():return not assessment_for(1).get("mark",{}).is_empty() and not assessment_for(peer).get("mark",{}).is_empty(),"both early submissions graded"):return
		var host_score:=float(assessment_for(1).mark.score)
		var guest_score:=float(assessment_for(peer).mark.score)
		if not check(host_score>guest_score and host_score>=50.,"Valid host work and deliberately incorrect guest work were not distinguished"):return
		metrics.host_score=host_score;metrics.guest_score=guest_score
		if not check(metrics.early_submit_seconds>1000.,"Early submission waited for the full timer"):return
		if not await until(func():return game.lecture_classes.classroom_students.assessment_finished(npc_activity()),"NPC classmates submit their actual work"):return
		var npc_submissions:=0
		for member in classmates().values():
			if member.get("submitted",false):npc_submissions+=1
		metrics.npc_submissions=npc_submissions
		if not check(npc_submissions>0,"No NPC assessment submission was recorded"):return
		if not await until(func():return not game.lecture_classes.classes.has(ROOM) if room_start else game.school.phase=="complete","class reaches completion"):return
		if not verify_progression():return
		if not check(metrics.speech_started>0 and metrics.speech_finished>0,"No actual audio playback completed during the lecture"):return
		var delivery: Dictionary=state.get("lecture_metrics",{})
		var presentations:=int(delivery.get("audio_presentations",0))+int(delivery.get("caption_presentations",0))+int(delivery.get("virtual_audio_presentations",0))
		if not check(presentations>=int(metrics.required_facts),"Required facts lack successful presentation evidence"):return
		if not check(metrics.action_types.size()>=4,"Teaching did not vary across minisegment types"):return
		if not check(metrics.board_samples>0,"No physical board action was presented"):return
		if not check(metrics.slide_samples>0,"No static presentation reached the classroom"):return
		if not check(metrics.events.size()>0,"No class event was exercised"):return
		if not check(interruption_verified,"Interruption and resumption were not exercised"):return
		if OS.get_environment("LABVOLT_FIXTURE_FAILURE_RETRIES")=="1" and not check(metrics.retry_count>=2,"Configured curriculum/assessment failure recovery was not exercised"):return
		metrics.elapsed_seconds=float(Time.get_ticks_msec()-started_ms)/1000.
		metrics.runtime=state.get("lecture_metrics",{}).duplicate(true)
		write_report()
		print("DYNAMIC_LECTURE_HOST PASS ",JSON.stringify(metrics))
		await create_timer(5.).timeout
	else:
		if game.session.join_game("127.0.0.1","Dynamic Guest",PORT)!=OK:fail("Could not join ENet host");return
		if not await until(func():
			move_to(desk)
			return game.session.roster.size()==2 and (game.lecture_classes.public_classes.has(ROOM) if room_start else game.school.phase in ["travel","lesson","assignment"])
		,"class announced to guest"):return
		class_started_ms=Time.get_ticks_msec()
		if room_start:
			if not await until(func():
				move_to(desk);game.lecture_classes._send("sign",ROOM,{})
				return game.lecture_classes.public_classes.get(ROOM,{}).get("signed",false)
			,"guest signs classroom attendance"):return
			class_id=str(game.lecture_classes.public_classes[ROOM].id)
		else:class_id=str(game.school.assessment_id)
		if not await until(func():
			move_to(desk)
			return phase()=="lesson" and not current_stage().is_empty()
		,"guest receives active curriculum stage"):return
		if not await take_seat(desk):return
		# The replicated stage only advances after the host completed playback.
		# A transient local AudioStream dictionary is not a reliable rendezvous:
		# headless peers and muted peers still receive the same teaching state.
		if not await until(func():return int(current_stage().get("index",-1))>=1,"guest receives later teaching before interrupting"):return
		var target: Dictionary=game.faculty._ai_activity(ROOM)
		teacher=str(target.get("teacher",""))
		game.faculty._ask_question.rpc_id(1,ROOM,"Can you explain why a voltmeter needs two connection points?",teacher,class_id)
		print("DYNAMIC_LECTURE_GUEST_QUESTION_SENT teacher=",teacher," class=",class_id)
		interruption_requested=true
		if not await until(func():return phase()=="assignment" and not assessment_for(game.multiplayer.get_unique_id()).is_empty(),"guest receives prepared assessment"):return
		var issued:=assessment_for(game.multiplayer.get_unique_id())
		if not check(issued.project.questions.size()>=6 and forbidden(issued.project).is_empty(),"Guest assessment contains a private answer or rubric"):return
		if not await answer_and_submit(issued,false):return
		if not await until(func():return not assessment_for(game.multiplayer.get_unique_id()).get("mark",{}).is_empty(),"guest receives grading and feedback"):return
		var graded:=assessment_for(game.multiplayer.get_unique_id())
		if not check(not graded.mark.get("feedback",[]).is_empty() and forbidden(graded.project).is_empty(),"Grading omitted feedback or exposed the host answer key"):return
		if not await until(func():return not game.lecture_classes.public_classes.has(ROOM) if room_start else game.school.phase=="complete","guest sees class completion"):return
		metrics.score=graded.mark.score;metrics.elapsed_seconds=float(Time.get_ticks_msec()-started_ms)/1000.
		write_report();print("DYNAMIC_LECTURE_GUEST PASS ",JSON.stringify(metrics))
	game.session.leave();game.queue_free();await process_frame;quit(0)

func phase() -> String:
	if room_start:return str(game.lecture_classes.classes.get(ROOM,{}).get("phase","complete")) if host else str(game.lecture_classes.public_classes.get(ROOM,{}).get("phase","complete"))
	return str(game.school.phase)

func current_stage() -> Dictionary:
	if room_start:return game.lecture_classes._stage(state) if host and not state.is_empty() else game.lecture_classes.public_classes.get(ROOM,{}).get("stage",{})
	return game.school.teaching_stage()

func npc_activity() -> Dictionary:
	if room_start:return state
	var current: Dictionary=game.lecture_classes.formal_class
	if not current.is_empty() and str(current.get("id",""))==class_id:observed_npc_activity=current
	# Production retires the formal roster after completion. Keep the same live
	# dictionary reference so the test can verify the actual completed records.
	return observed_npc_activity
func classmates() -> Dictionary:return npc_activity().get("classmates",{})
func remaining_assessment() -> float:return maxf(0.,float(state.get("deadline",0.))-game.lecture_classes._now()) if room_start else float(game.school.remaining)

func assessment_for(owner: int) -> Dictionary:
	for paper: Dictionary in game.school.papers.values():
		if int(paper.get("owner",0))==owner and not paper.get("lesson",true) and str(paper.get("assessment_id",""))==class_id:return paper
	return {}

func configure_provider() -> bool:
	var client: Node=game.host_openai
	if not client.set_local_test_endpoint("http://127.0.0.1:28773/v1") or not client.set_session_key("sk-test-12345678901234567890"):return false
	client.tts_enabled=true;client.tts_model="gpt-4o-mini-tts"
	return client.configure("gpt-5.4-mini",1200,"",true)==OK

func move_to(point: Vector3) -> void:
	game.player.global_position=point
	game.session.send_pose({"position":point})

func take_seat(point: Vector3) -> bool:
	if game.player.seated!=null:return true
	var until_ms:=Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<until_ms and not failed:
		# Peers can initially choose the same nearest seat before its occupancy
		# reaches the guest. A rejected attempt must choose from the fresh state.
		var selected:=-1;var distance:=INF
		for index in game.chairs.size():
			var candidate: Node3D=game.chairs[index]
			if candidate.occupant!=0 or candidate.reserved_peer!=0 or not candidate.npc_occupant.is_empty() or not game.campus.registry.room_contains(ROOM,candidate.global_position):continue
			if point.distance_squared_to(candidate.global_position)<distance:selected=index;distance=point.distance_squared_to(candidate.global_position)
		if selected<0:
			await create_timer(.35).timeout
			continue
		var chair: Node3D=game.chairs[selected]
		move_to(chair.global_position+Vector3(0.,.12,.45))
		await create_timer(.35).timeout
		game._request_chair(selected)
		await create_timer(.4).timeout
		if game.player.seated!=null:return true
	fail("Host did not confirm the requested seat");return false

func answer_and_submit(paper: Dictionary,correct: bool) -> bool:
	var owner:=game.multiplayer.get_unique_id()
	var held:=int(game.school.held(owner))
	if held!=0 and held!=int(paper.id):
		game.school.request({"op":"stow","id":held})
		if not await until(func():return int(game.school.held(owner))==0,"previous item stowed"):return false
	if not paper.get("held",false):
		# The production paper can be stowed or at the desk. Stand up before
		# approaching it, then carry it to an actually host-occupied chair.
		if game.player.seated!=null:game._request_chair(game.chairs.find(game.player.seated))
		await create_timer(.4).timeout
		move_to(paper.position-Vector3(0.,.85,0.))
		await create_timer(.5).timeout
		game.school.request({"op":"pickup","id":paper.id})
		if not await until(func():return assessment_for(owner).get("held",false),"physical assessment pickup"):return false
	if not await take_seat(paper.position):return false
	for index in paper.project.questions.size():
		var question: Dictionary=paper.project.questions[index]
		var value:="an intentionally incorrect fixture response"
		if correct:
			value=" ".join(question.get("rubric",[])) if question.get("answer_type","")=="explanation" else str(question.get("answer",""))
			if question.get("answer_type","")!="explanation" and question.get("options",[]).is_empty() and not str(question.get("unit","")).is_empty():value+=" "+str(question.unit)
		elif not question.get("options",[]).is_empty():value="-1"
		game.school.request({"op":"answer","id":paper.id,"key":str(index),"value":value})
	if not await until(func():return assessment_for(owner).get("answers",{}).size()==paper.project.questions.size(),"all worksheet answers acknowledged"):return false
	capture("assessment")
	metrics.early_submit_seconds=remaining_assessment()
	game.school.request({"op":"submit","id":paper.id})
	return true

func verify_progression() -> bool:
	if not check(enrolled_identities.size()==2,"Both enrolled identities were not retained for progression verification"):return false
	for identity: String in enrolled_identities:
		var records: Dictionary=game.school.archive.get(identity,{})
		var summary:=Progression.summary(records,identity,"ETY155",game.school.course_bridge)
		if not check(summary.current_attempt.get("completed_slots",{}).has("lecture:1"),"Official course slot was not recorded for a human participant"):return false
	var persisted: Variant=JSON.parse_string(FileAccess.get_file_as_string("user://teacher_records.json"))
	if not check(persisted is Dictionary and not persisted.is_empty(),"Official results were not persisted"):return false
	metrics.official_progression=true;metrics.persisted=true
	return true

func observe() -> void:
	if failed or not is_instance_valid(game):return
	var board:=current_stage()
	if not host:
		var snapshot: Dictionary=game.lecture_classes.public_classes if room_start else {"activity":game.school.activity,"roster":game.lecture_classes.formal_public}
		var leaked:=forbidden(snapshot)
		if not leaked.is_empty():fail("Guest snapshot exposed private host field "+leaked);return
		for paper: Dictionary in game.school.papers.values():
			if not paper.get("lesson",true) and str(paper.get("assessment_id",""))==class_id and not forbidden(paper.get("project",{})).is_empty():fail("Guest paper exposed private host data");return
		metrics.public_samples+=1
	elif not state.is_empty():
		var taught: Dictionary=state.get("lecture_taught_facts",{})
		if not previous_taught.keys().all(func(id):return taught.has(id)):fail("Completed fact coverage decreased during gameplay");return
		previous_taught=taught.duplicate(true)
		if not taught.is_empty() and not metrics.has("first_taught_fact_seconds"):metrics.first_taught_fact_seconds=float(Time.get_ticks_msec()-class_started_ms)/1000.
		var serial:=int(state.get("lecture_action_serial",0))
		if serial!=action_serial and serial>0:
			action_serial=serial
			var action:=str(state.get("lecture_previous_action",""))
			metrics.action_types[action]=int(metrics.action_types.get(action,0))+1
		if state.get("preparation_failed",false):
			if not check(phase()=="lesson" and assessment_for(1).is_empty(),"Preparation failure started or distributed an assessment"):return
			if not room_start and not check(float(game.school.assessment_deadline)==0.,"Assessment clock ran before a usable paper was ready"):return
			if retry_wait.is_empty():retry_wait={"until":Time.get_ticks_msec()+600,"facts":taught.size()}
			elif Time.get_ticks_msec()>=int(retry_wait.until):
				if not check(taught.size()==int(retry_wait.facts),"Preparation failure changed lecture coverage"):return
				if not check(game.faculty.retry_lecture_preparation(ROOM,class_id),"Real preparation retry action failed"):return
				metrics.retry_count+=1;retry_wait.clear()
		var events: Node=game.lecture_classes.classroom_events
		var schedule: Dictionary=events.attempted.get(class_id,{})
		for mode in schedule.get("event_counts",{}):metrics.events[mode]=schedule.event_counts[mode]
	if not board.get("board_note",{}).is_empty():
		metrics.board_samples+=1;capture("board")
	if not board.get("presentation_slide",{}).is_empty():
		metrics.slide_samples+=1;capture("slide")
	participate_in_event()
	sample_performance()
	if Time.get_ticks_msec()-last_progress>10000:
		last_progress=Time.get_ticks_msec()
		var active_event: Dictionary=game.lecture_classes.classroom_events.service.rooms.get(ROOM,{}) if host else {}
		var event_mode:=str(active_event.round.mode) if not active_event.is_empty() else ""
		metrics.waiting_for=waiting_for;metrics.current_event=event_mode;metrics.phase=phase()
		write_report()
		print("DYNAMIC_LECTURE_PROGRESS ",JSON.stringify({"role":"host" if host else "guest","wait":waiting_for,"event":event_mode,"peers":game.session.roster.size(),"identities":game.school.identities.size(),"phase":phase(),"segment":board.get("index",-1),"facts":previous_taught.size(),"actions":action_serial,"speech_started":metrics.speech_started,"speech_finished":metrics.speech_finished,"status":state.get("assessment_status",state.get("ai_status","")) if host else ""}))

func participate_in_event() -> void:
	var owner: Node=game.lecture_classes.classroom_events
	if not is_instance_valid(owner) or not is_instance_valid(owner.presentation):return
	var view: Control=owner.presentation
	if not view.lap_decline_target.is_empty():view.decline_laps();return
	if not is_instance_valid(view.panel):return
	var panel: Control=view.panel
	var key:=str(view.active_id)+":"+str(panel.displayed_step)
	if Time.get_ticks_msec()-int(attempted_ui.get(key,0))<2000:return
	attempted_ui[key]=Time.get_ticks_msec()
	capture("event")
	if is_instance_valid(panel.options):panel.options.select(0)
	if is_instance_valid(panel.entry):panel.entry.text="I would check the stated relationship and its units."
	if is_instance_valid(panel.hand_button) and not panel.hand_button.disabled:panel.hand_changed.emit(true)
	if is_instance_valid(panel.contribution_entry):panel.contribution_entry.text="Check units and the two connection points.";panel.contributed.emit(panel.contribution_entry.text)
	if is_instance_valid(panel.explanation_entry):panel.explanation_entry.text="The result follows the stated voltage and current relationship.";panel.explained.emit(panel.explanation_entry.text)
	if is_instance_valid(panel.agree_button) and not panel.agree_button.disabled:panel.vote_requested.emit(true)
	if is_instance_valid(panel.submit_button) and not panel.submit_button.disabled:panel._submit()

func forbidden(value: Variant,path: String="") -> String:
	if value is Array:
		for index in value.size():
			var found:=forbidden(value[index],path+"["+str(index)+"]")
			if not found.is_empty():return found
	elif value is Dictionary:
		for key in value:
			if str(key) in ["answer","answer_key","correct_answer","correct_index","rubric","solution","solutions","task","private_event_bank","private_classroom_quiz","private_classroom_quizzes","curriculum_source","curriculum_recipe","_trusted_presentation","source_indices","source_ids","reference_result","memories","relationships"]:return path+"."+str(key)
			var found:=forbidden(value[key],path+"."+str(key))
			if not found.is_empty():return found
	return ""

func capture(label: String) -> void:
	if capture_dir.is_empty() or captured.has(label) or DisplayServer.get_name()=="headless":return
	captured[label]=true
	_capture_frame.call_deferred(label)

func _capture_frame(label: String) -> void:
	await RenderingServer.frame_post_draw
	if not is_instance_valid(game):return
	var picture:=root.get_texture().get_image()
	if picture!=null and not picture.is_empty():picture.save_png(capture_dir.path_join(("host" if host else "guest")+"_"+("room" if room_start else "formal")+"_"+label+".png"))

func write_report() -> void:
	if capture_dir.is_empty():return
	metrics.wire_bytes={"sent":sent_bytes,"received":received_bytes,"scope":"Complete ENet peer process, including avatar and classroom traffic"}
	if not fps_samples.is_empty():
		var ordered:=fps_samples.duplicate();ordered.sort()
		metrics.frames_per_second={"minimum":ordered[0],"median":ordered[ordered.size()/2],"samples":ordered.size(),"scope":"One-second FPS samples while teaching or assessing; full native scene"}
	if not snapshot_bytes.is_empty():
		var ordered:=snapshot_bytes.duplicate();ordered.sort()
		metrics.public_snapshot_bytes={"maximum":ordered.back(),"median":ordered[ordered.size()/2],"samples":ordered.size(),"scope":"Serialized current classroom projection"}
	if host and is_instance_valid(game) and is_instance_valid(game.host_openai):
		var diagnostics: Dictionary=game.host_openai.request_diagnostics()
		metrics.ai_usage={"session_requests":diagnostics.get("session_requests",0),"session_usage":diagnostics.get("session_usage",{}),"recent_subsystem_counts":diagnostics.get("recent_subsystem_counts",{}),"accounting":"Synthetic fixture tokens and local estimates; not real OpenAI usage or cost"}
		metrics.runtime=state.get("lecture_metrics",{}).duplicate(true)
	var file:=FileAccess.open(capture_dir.path_join(("host" if host else "guest")+"_"+("room" if room_start else "formal")+"_metrics.json"),FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(metrics,"\t"))

func sample_performance() -> void:
	if Time.get_ticks_msec()-performance_sample_ms<1000:return
	performance_sample_ms=Time.get_ticks_msec()
	if phase() in ["lesson","assignment"] and fps_samples.size()<2048:fps_samples.append(Engine.get_frames_per_second())
	var transport: MultiplayerPeer=game.multiplayer.multiplayer_peer
	if transport is ENetMultiplayerPeer and transport.host!=null:
		sent_bytes+=int(transport.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA))
		received_bytes+=int(transport.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA))
	if phase() in ["lesson","assignment"] and snapshot_bytes.size()<2048:
		var public: Dictionary=game.lecture_classes.public_classes if room_start else game.school._public_state(peer) if host else {"activity":game.school.activity,"presentation":game.school.presentation}
		snapshot_bytes.append(var_to_bytes(public).size())

func until(predicate: Callable,label: String) -> bool:
	waiting_for=label
	while Time.get_ticks_msec()<deadline and not failed:
		observe()
		if failed:return false
		if predicate.call():return true
		await create_timer(.1).timeout
	fail("Timed out: "+label);return false

func check(condition: bool,message: String) -> bool:
	if not condition:fail(message)
	return condition

func fail(message: String) -> void:
	if failed:return
	failed=true;metrics.failure=message;metrics.elapsed_seconds=float(Time.get_ticks_msec()-started_ms)/1000.
	write_report()
	push_error("DYNAMIC_LECTURE_NETWORK: "+message)
	print("DYNAMIC_LECTURE_FAILURE ",JSON.stringify(metrics))
	quit(1)
