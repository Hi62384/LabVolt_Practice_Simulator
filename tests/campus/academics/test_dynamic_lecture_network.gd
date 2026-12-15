extends SceneTree
## Native Main scene + real ENet peers + local HTTP fixture. Every curriculum
## fact needs a completed production presentation; this test never sets coverage or
## finishes an event/assessment directly. Synthetic one-second audio verifies
## transport and playback lifecycle, not natural speech quality or live AI.
var ROOM:="ety155_lecture"
var course:="ETY155"
var selected_teacher:="mr_stone"
var week:=1
var representative:=false
var rendezvous_dir:=""
var observed_presentations: Dictionary={}
var network_port:=26370
var fixture_port:=28773
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Assessment=preload("res://scripts/campus/academics/authored_assessment.gd")
const Segments=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Progression=preload("res://scripts/campus/academics/course_progression_adapter.gd")
const SourceFixture=preload("res://tests/campus/academics/dynamic_lecture_fixtures.gd")
var source_subset:=""
var guest_audio_delay_ms:=0
var game: Node
var host:=false
var room_start:=false
var failure_injection:=false
var deadline:=0
var failed:=false
var class_id:=""
var state: Dictionary={}
var presentation: Dictionary={}
var teacher:=""
var peer:=0
var network_ready:=false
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
var interruption_facts: Dictionary={}
var interruption_serial:=0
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
var visual_questions:=false
var visual_guard: Dictionary={}
var visual_resumed: Dictionary={}

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2 or args[0] not in ["host","guest"] or args[1] not in ["formal","room"]:
		push_error("Use -- host|guest formal|room");quit(2);return
	host=args[0]=="host";room_start=args[1]=="room"
	failure_injection=OS.get_environment("LABVOLT_FIXTURE_FAILURE_RETRIES")=="1"
	visual_questions=OS.get_environment("LABVOLT_LECTURE_VISUAL_QUESTIONS")=="1"
	var requested_course:=OS.get_environment("LABVOLT_LECTURE_COURSE")
	if requested_course in ["ELM253","ETY155","MTH147","MTH255"]:course=requested_course
	ROOM="ety155_lecture" if course=="ETY155" else "elm253_lecture"
	if OS.get_environment("LABVOLT_LECTURE_WEEK").is_valid_int():week=OS.get_environment("LABVOLT_LECTURE_WEEK").to_int()
	representative=OS.get_environment("LABVOLT_LECTURE_REPRESENTATIVE")=="1"
	source_subset=OS.get_environment("LABVOLT_LECTURE_SOURCE_SUBSET")
	rendezvous_dir=OS.get_environment("LABVOLT_LECTURE_RENDEZVOUS")
	if not OS.get_environment("LABVOLT_LECTURE_TEACHER").is_empty():selected_teacher=OS.get_environment("LABVOLT_LECTURE_TEACHER")
	var configured_port:=OS.get_environment("LABVOLT_LECTURE_NETWORK_PORT")
	if configured_port.is_valid_int():network_port=clampi(configured_port.to_int(),1024,65535)
	configured_port=OS.get_environment("LABVOLT_LECTURE_FIXTURE_PORT")
	if configured_port.is_valid_int():fixture_port=clampi(configured_port.to_int(),1024,65535)
	capture_dir=OS.get_environment("LABVOLT_LECTURE_CAPTURE")
	if not capture_dir.is_empty():DirAccess.make_dir_recursive_absolute(capture_dir)
	started_ms=Time.get_ticks_msec()
	var configured_timeout:=OS.get_environment("LABVOLT_LECTURE_TIMEOUT_SECONDS")
	var parsed_timeout:=configured_timeout.to_float()
	var timeout_seconds:=clampi(ceili(parsed_timeout),120,7200) if configured_timeout.is_valid_float() and is_finite(parsed_timeout) else 1200
	deadline=started_ms+timeout_seconds*1000
	if not privacy_guard_cases():return
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for index in 4:await process_frame
	if not host and not install_guest_pcm_delay():return
	# Observe actual question ownership at request completion as well as each
	# frame. A very fast local fixture can finish between the main 100 ms polls.
	if host:
		game.host_openai.usage_changed.connect(capture_guest_question)
		process_frame.connect(capture_guest_question)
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
		if channel==ROOM:
			metrics.resumes+=1
			if host and not visual_guard.is_empty() and not state.has("question_visual_transaction"):
				var restored: Dictionary=state.get("lecture_presentation_slide",{})
				visual_resumed={"id":restored.get("id",""),"beat_index":restored.get("beat_index",-1),"visible_ids":restored.get("visible_ids",[]).duplicate(),"highlight_ids":restored.get("highlight_ids",[]).duplicate(),"annotation_preserved":state.get("lecture_board_note",{})==visual_guard.transaction.get("annotation",{}),"at_ms":Time.get_ticks_msec()})
	game.faculty.speech_player.utterance_lifecycle.connect(observe_speech_lifecycle)
	var desk: Vector3=game.lecture_classes.signs[ROOM].desk
	if host:
		if not configure_provider():fail("Could not configure the explicit local AI fixture");return
		preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd").seed(game.lecture_classes.classroom_students.population,24)
		if game.session.host_game("Dynamic Host",network_port)!=OK:fail("Could not start ENet host");return
		print("DYNAMIC_LECTURE_HOST_READY route=",args[1])
		if not await until(func():return game.school.identities.size()==2 and game.session.roster.size()==2,"two authenticated humans"):return
		network_ready=true
		enrolled_identities.assign(game.school.identities.values())
		peer=int(game.session.roster.keys().filter(func(id):return int(id)!=1)[0])
		move_to(desk)
		if not await until(func():return game.lecture_classes._inside(peer,ROOM),"guest reaches classroom"):return
		class_started_ms=Time.get_ticks_msec()
		if room_start:
			game.lecture_classes._send("start",ROOM,{"kind":"lecture","course_id":course,"week":week,"difficulty":0,"teacher_override":selected_teacher})
			if not game.lecture_classes.classes.has(ROOM):fail("Room desk did not start class");return
			state=game.lecture_classes.classes[ROOM];class_id=str(state.id);teacher=str(state.teacher)
			if not install_source_subset(state.teaching):return
			# A room may legitimately roll zero classmates. This scenario needs
			# their assessment path, using the production allocator's minimum.
			if state.get("classmates",{}).is_empty():
				var present: Array[Vector3]=[]
				for student in game.session.roster:present.append(game.lecture_classes._position(int(student)))
				game.lecture_classes.classroom_students.start(state,state.room,present,game.lecture_classes._now(),1)
				state.classmate_assessment=game.school.course_bridge.generate(course,week,"lecture",0,94178)
			if not check(not state.get("classmates",{}).is_empty(),"Production allocator could not provide a required test classmate"):return
			game.lecture_classes._send("sign",ROOM,{})
			if not await until(func():return state.students.size()==2,"both humans sign classroom attendance"):return
			# Only the arrival wait is skipped; teaching remains entirely driven by
			# the same narration/coverage/event controller used in ordinary play.
			state.deadline=game.lecture_classes._now()
		else:
			var started: Dictionary=game.school.start_activity({"mode":"Course","course_id":course,"kind":"lecture","week":week,"difficulty":0,"lecture_room":ROOM,"ai_teaching":true})
			if not started.get("ok",false):fail("Formal class could not start: "+str(started));return
			state=game.school.activity;class_id=str(game.school.assessment_id);teacher=str(state.teacher)
			if not install_source_subset(game.school.presentation):return
			move_to(desk)
			game.school.class_start.deadline_usec=Time.get_ticks_usec()
		state._lecture_rng_seed=94178
		state.erase("_lecture_rng_state")
		if not await until(func():return phase()=="lesson" and not classmates().is_empty(),"teaching starts with NPC classmates"):return
		metrics.class_preparation_seconds=float(Time.get_ticks_msec()-class_started_ms)/1000.
		if not await take_seat(desk):return
		if not await until(func():return state.get("lecture_curriculum","")=="predefined","permanent weekly curriculum"):return
		presentation=state.teaching if room_start else game.school.presentation
		metrics.curriculum_provenance=str(presentation.get("curriculum_provenance",""))
		if not check(int(state.get("lecture_metrics",{}).get("curriculum_requests",0))==0,"Permanent curriculum made a provider request"):return
		if not await until(func():return state.get("lecture_segment_plans",{}).has("0"),"first complete minisegment plan"):return
		var first_plan: Dictionary=state.lecture_segment_plans["0"]
		if not check(Segments.prepared_count(presentation,state)==presentation.stages.size(),"All curriculum segments must be prepared before class"):return
		for prepared_plan: Dictionary in state.lecture_segment_plans.values():
			for mini: Dictionary in prepared_plan.minisegments:
				if not mini.get("completion_requirements",[]).is_empty() and not check(mini.get("prepared_slide",{}).get("ok",false),"Instructional minisegment lacks a valid slide: "+str(mini.id)):return
		if not check(first_plan.origin=="ai" and first_plan.validation.semantic=="reviewed","Complete plan did not pass production structured/semantic validation: "+JSON.stringify({"origin":first_plan.get("origin",""),"validation":first_plan.get("validation",{}),"reason":first_plan.get("recovery_reason",""),"errors":first_plan.get("recovery_errors",[])}).left(6000)):return
		if not source_subset.is_empty():
			for plan: Dictionary in state.lecture_segment_plans.values():
				if not check(plan.origin=="ai" and plan.validation.get("presentation_mode","")=="fresh_ai_composition" and plan.get("session_id","")==state.get("presentation_session_id",""),"Prepared segment did not retain fresh session ownership and strict compilation"):return
			if failure_injection:
				if not check(metrics.get("preclass_failure_verified",false) and metrics.retry_count==1 and str(first_plan.minisegments[0].id).begins_with("p1_a1_"),"Explicit preparation retry lost retained work or silently used a fallback"):return
				metrics.curriculum_recovery_verified=true
		metrics.course=course
		metrics.week=week
		metrics.required_facts=presentation.curriculum_source.facts.size()
		metrics.segments=presentation.stages.size();metrics.teacher=teacher;metrics.class_id=class_id
		print("DYNAMIC_LECTURE_CURRICULUM ",JSON.stringify({"facts":metrics.required_facts,"segments":metrics.segments,"teacher":teacher}))
		if not await until(func():return interruption_requested,"guest typed question reaches host queue"):return
		if not await until(func():return not game.faculty.lesson_question_active(ROOM) and int(state.get("lecture_action_serial",0))>interruption_serial,"concurrent questions finish and teaching resumes"):return
		if not check(interruption_facts.keys().all(func(id):return state.get("lecture_taught_facts",{}).has(id)),"Interruption lost already delivered facts"):return
		interruption_verified=true;metrics.interruptions_verified=true
		print("DYNAMIC_LECTURE_INTERRUPTION_RESUMED")
		if visual_questions and not await exercise_visual_questions():return
		if representative:
			await finish_representative_host()
			return
		if not await until(func():return phase()=="assignment","all facts taught and usable assessment distributed"):return
		metrics.segment_plans=[]
		for completed_plan: Dictionary in state.get("lecture_segment_plans",{}).values():
			var summary:={"segment_id":completed_plan.segment_id,"origin":completed_plan.origin,"revision":completed_plan.revision,"validation":completed_plan.validation,"minisegments":[]}
			for mini: Dictionary in completed_plan.minisegments:
				var entry: Dictionary={}
				for field in ["id","method","purpose","concept_ids","depends_on","narration","delivered_dialogue","actual_method","status","fallback_reason"]:
					if mini.has(field):entry[field]=mini[field]
				summary.minisegments.append(entry)
			metrics.segment_plans.append(summary)
		var complete:=Plan.completed_presentation(presentation,state)
		if not check(complete.coverage_complete and complete.taught_fact_ids.size()==metrics.required_facts,"Assessment began before actual curriculum coverage"):return
		var timer:=remaining_assessment()
		if not check(absf(timer-1200.)<6.,"Assessment timer did not begin with twenty minutes after preparation"):return
		metrics.initial_assessment_seconds=timer
		if not await until(func():return not assessment_for(1).is_empty() and not assessment_for(peer).is_empty(),"both assessment papers exist"):return
		var paper:=assessment_for(1)
		if not verify_assessment_policy(paper,complete):return
		metrics.questions=paper.project.questions.size()
		if not await answer_and_submit(paper,true):return
		if not await until(func():return not assessment_for(1).get("mark",{}).is_empty() and not assessment_for(peer).get("mark",{}).is_empty(),"both early submissions graded"):return
		var host_score:=float(assessment_for(1).mark.score)
		var guest_score:=float(assessment_for(peer).mark.score)
		var expected_host:=fixture_score(paper.project,true)
		var expected_guest:=fixture_score(assessment_for(peer).project,false)
		if not check(absf(host_score-expected_host)<.0001 and absf(guest_score-expected_guest)<.0001,"Actual objective grading or fixed half-credit explanation fixture disagreed with expected scores"):return
		metrics.host_score=host_score;metrics.guest_score=guest_score
		metrics.expected_host_score=expected_host;metrics.expected_guest_score=expected_guest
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
		if not verify_delivery_receipts(presentations):return
		var executed: Dictionary=state.get("lecture_delivery_methods",{})
		if not check(executed.size()>=2,"Completed teaching did not vary across actual delivery methods"):return
		# Automatic slides are required for instructional delivery; supplemental
		# physical board interaction is covered by the dedicated physical tests.
		if not check(metrics.slide_samples>0 and float(delivery.get("slide_inspection_ms",0.))==0.,"Prepared direct presentations retained a fixed pre-slide inspection delay"):return
		metrics.presentation_methods={"selected_minisegment_types":metrics.action_types.size(),"delivered_minisegment_types":executed.size(),"physical_board":executed.has("write_board") or executed.has("draw_board") or executed.has("erase_board") or executed.has("work_example"),"static_slide":executed.has("static_slide"),"interactive_presentation":executed.has("interactive_presentation")}
		if not check(metrics.events.size()>0,"No class event was exercised"):return
		if not check(interruption_verified,"Interruption and resumption were not exercised"):return
		if failure_injection:
			# Full-source injection exercises the existing bounded catalogue-paper
			# recovery. Fresh-plan failure and explicit retry use the subset route.
			if not check(metrics.get("assessment_local_recovery_verified",false) and metrics.retry_count==0 and int(delivery.get("manual_preparation_retries",0))==0,"Bounded assessment recovery was bypassed or required an unplanned manual retry"):return
		metrics.elapsed_seconds=float(Time.get_ticks_msec()-started_ms)/1000.
		metrics.runtime=state.get("lecture_metrics",{}).duplicate(true)
		metrics.completed=true;metrics.phase=phase();metrics.waiting_for=""
		write_report()
		print("DYNAMIC_LECTURE_HOST PASS ",JSON.stringify(metrics))
		await create_timer(5.).timeout
	else:
		if game.session.join_game("127.0.0.1","Dynamic Guest",network_port)!=OK:fail("Could not join ENet host");return
		if not await until(func():
			move_to(desk)
			return game.session.roster.size()==2 and (game.lecture_classes.public_classes.has(ROOM) if room_start else game.school.phase in ["travel","lesson","assignment"])
		,"class announced to guest"):return
		network_ready=true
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
		if not await until(func():return FileAccess.file_exists(rendezvous_dir.path_join("source-bearing-interruption-ready")) if representative else int(current_stage().get("index",-1))>=1,"guest receives source-bearing teaching before interrupting"):return
		var target: Dictionary=game.faculty._ai_activity(ROOM)
		teacher=str(target.get("teacher",""))
		game.faculty._ask_question.rpc_id(1,ROOM,interruption_question(),teacher,class_id)
		print("DYNAMIC_LECTURE_GUEST_QUESTION_SENT teacher=",teacher," class=",class_id)
		interruption_requested=true
		if representative:
			await finish_representative_guest()
			return
		if not await until(func():return phase()=="assignment" and not assessment_for(game.multiplayer.get_unique_id()).is_empty(),"guest receives prepared assessment"):return
		var issued:=assessment_for(game.multiplayer.get_unique_id())
		metrics.initial_assessment_seconds=remaining_assessment()
		if not check(metrics.initial_assessment_seconds>1180. and metrics.initial_assessment_seconds<=1200.5,"Guest did not receive the host's new twenty-minute assessment timer"):return
		if not check(issued.project.questions.size()>=6 and forbidden(issued.project).is_empty(),"Guest assessment contains a private answer or rubric"):return
		if not await answer_and_submit(issued,false):return
		if not await until(func():return not assessment_for(game.multiplayer.get_unique_id()).get("mark",{}).is_empty(),"guest receives grading and feedback"):return
		var graded:=assessment_for(game.multiplayer.get_unique_id())
		if not check(not graded.mark.get("feedback",[]).is_empty() and forbidden(graded.project).is_empty(),"Grading omitted feedback or exposed the host answer key"):return
		if not check(absf(float(graded.mark.score)-fixture_score(graded.project,false))<.0001,"Guest's deliberately wrong objective answers did not receive the expected fixture grade"):return
		if not await until(func():return not game.lecture_classes.public_classes.has(ROOM) if room_start else game.school.phase=="complete","guest sees class completion"):return
		if visual_questions:
			var samples: Dictionary=metrics.get("question_visual_samples",{})
			if not check(int(samples.get("fixture_series",0))>0 and int(samples.get("fixture_parallel",0))>0 and int(samples.get("parallel_highlight",0))>0,"Guest did not observe both requested drawings and the follow-up highlight"):return
		metrics.score=graded.mark.score;metrics.elapsed_seconds=float(Time.get_ticks_msec()-started_ms)/1000.
		metrics.completed=true;metrics.phase=phase();metrics.waiting_for=""
		write_report();print("DYNAMIC_LECTURE_GUEST PASS ",JSON.stringify(metrics))
	await finish_shutdown()

func interruption_question() -> String:
	return "Can you explain how the displayed equation relates to its graph?" if course.begins_with("MTH") else "Can you explain why a voltmeter needs two connection points?"

func install_source_subset(target: Dictionary) -> bool:
	if source_subset.is_empty():return true
	if not check(source_subset==SourceFixture.NAME and course=="ELM253" and week==1 and representative,"Unsupported explicit source subset configuration"):return false
	if not check(not state.has("lecture_curriculum") and state.get("lecture_taught_facts",{}).is_empty() and state.get("lecture_segment_plans",{}).is_empty(),"Test source selection occurred after preparation or teaching had started"):return false
	var original: Dictionary=target.get("curriculum_source",{})
	if not check(original.get("facts",[]).size()>SourceFixture.IDS.size(),"Fixture did not start from the complete actual weekly source"):return false
	var selected:=SourceFixture.subset(original)
	var checked:=preload("res://scripts/campus/academics/predefined_curriculum.gd").from_source(selected)
	if not check(checked.get("ok",false),"Selected actual source did not pass production prerequisite validation: "+str(checked)):return false
	# This is the only controlled source replacement. Production preparation,
	# generation, delivery, receipts and class progression still own all state.
	target.curriculum_source=selected
	metrics.source_subset={"name":source_subset,"scope":SourceFixture.SCOPE,"full_source_facts":original.facts.size(),"selected_source_facts":selected.facts.size(),"selected_fact_ids":SourceFixture.IDS.duplicate(),"selected_segments":selected.objectives.map(func(objective):return str(objective.id))}
	return true

func install_guest_pcm_delay() -> bool:
	guest_audio_delay_ms=clampi(OS.get_environment("LABVOLT_TEST_GUEST_AUDIO_DELAY_MS").to_int(),0,2000)
	if guest_audio_delay_ms==0:return true
	var original: Node=game.faculty.speech_player
	if not check(original.presentations.is_empty() and original.suspended.is_empty() and original.queued.is_empty(),"Test audio adapter must install before any speech is owned"):return false
	var delayed:=preload("res://tests/campus/academics/delayed_guest_speech_player.gd").new()
	delayed.delay_ms=guest_audio_delay_ms
	delayed.process_mode=original.process_mode
	# Transfer the actual Faculty callbacks instead of simulating their effects.
	for signal_name in ["playback_started","utterance_finished","utterance_lifecycle"]:
		for connection: Dictionary in original.get_signal_connection_list(signal_name):delayed.connect(signal_name,connection.callable,int(connection.flags))
	delayed.configure(bool(original.speech_enabled),bool(original.subtitles_enabled))
	game.faculty.remove_child(original);original.queue_free()
	delayed.name="TeacherSpeechPlayer";game.faculty.add_child(delayed)
	game.faculty.speech_player=delayed
	return true

func observe_speech_lifecycle(channel: String,serial: int,event: String,details: Dictionary) -> void:
	if channel!=ROOM or event not in ["part_audible","part_started","part_completed","speech_wait","paused","resumed"]:return
	var records: Array=metrics.get_or_add("speech_timeline",[])
	if records.size()>=240:return
	var sample: Dictionary=details.get("playback",game.faculty.speech_player.playback_state(channel,serial))
	records.append({"event":event,"serial":serial,"at_ms":Time.get_ticks_msec(),"part_index":int(details.get("index",sample.get("part_index",-1))),"mode":sample.get("mode",details.get("mode","")),"audible":sample.get("audible",false),"part_seconds":sample.get("part_seconds",0.),"clock_source":sample.get("clock_source","")})

# The animation canvas also hosts static declarative figures. Only actual motion
# (tracks or bindings) requires an advancing playback clock.
func scene_has_motion(element: Dictionary) -> bool:
	return element.get("scene",{}).get("objects",[]).any(func(object):return object.get("type","")=="particles" or object.has("follow") or not object.get("bindings",{}).is_empty() or not object.get("tracks",{}).is_empty())

func observe_presentation(slide: Dictionary) -> void:
	var id:=str(slide.get("id",""))
	if id.is_empty() or slide.get("hidden",false):return
	var sample: Dictionary=observed_presentations.get_or_add(id,{"title":slide.get("title",""),"beats":[],"animations":{},"graphical":false})
	if slide.get("audio_sync",{}).get("serial",0)>0:sample.speech_serial=int(slide.audio_sync.serial)
	if not host and slide.get("audio_sync",{}).get("serial",0)>0 and game.faculty.speech_player.playback_state(ROOM).get("mode","")=="waiting":
		metrics.local_audio_wait_visual_samples=int(metrics.get("local_audio_wait_visual_samples",0))+1
	var beat:=int(slide.get("beat_index",-1))
	if beat>=0 and beat not in sample.beats:
		sample.beats.append(beat)
		var events: Array=sample.get_or_add("beat_timeline",[])
		var local: Dictionary=game.faculty.speech_player.playback_state(ROOM,int(sample.get("speech_serial",0)))
		events.append({"beat":beat,"at_ms":Time.get_ticks_msec(),"local_audio":local.duplicate(true)})
	for element: Dictionary in slide.get("elements",[]):
		if str(element.id) not in slide.get("visible_ids",[]):continue
		if element.kind in ["diagram","animation"]:sample.graphical=true
		if element.kind=="diagram" and beat>0:capture("graphical_instruction")
		if element.kind=="animation":
			var animation: Dictionary=slide.get("animation_states",{}).get(str(element.id),{})
			var clock:=float(animation.get("time",0.))
			if clock>float(sample.animations.get(str(element.id),0.))+.01:
				# An old completed/paused cue may remain on the board while a
				# different utterance buffers. Its own serial owns this clock;
				# applying the new channel utterance's wait would reject the
				# old cue's exact final audible sample arriving between polls.
				var local: Dictionary=game.faculty.speech_player.playback_state(ROOM,int(sample.get("speech_serial",0)))
				if local.get("mode","")=="waiting" and not local.get("audible",false):
					var early: Array=metrics.get_or_add("scene_motion_while_local_audio_waiting",[])
					if early.size()<24:early.append({"presentation_id":id,"speech_serial":sample.get("speech_serial",0),"beat":beat,"scene_seconds":clock,"at_ms":Time.get_ticks_msec(),"local_playback":local.duplicate(true)})
			sample.animations[str(element.id)]=maxf(clock,float(sample.animations.get(str(element.id),0.)))
			if beat>0 and (not scene_has_motion(element) or clock>.2):capture("graphical_instruction")
	observe_completed_annotation(slide)

func observe_completed_annotation(slide: Dictionary) -> void:
	if DisplayServer.get_name()=="headless" or int(slide.get("beat_index",-1))<=0 or slide.get("handwritten_ids",[]).is_empty():return
	var board:=current_teaching_board()
	if not board.document_finished or str(board.slide_state.get("id",""))!=str(slide.id) or int(board.slide_state.get("active_stage",-1))!=int(slide.get("active_stage",0)):return
	var visible_owned: Array=[];var hidden_previous: Array=[]
	for item: Dictionary in board.document_note.get("objects",[]):
		if str(item.get("presentation_id",""))!=str(slide.id):continue
		var ink: Control=board.board_objects.get(str(item.get("id","")))
		if not is_instance_valid(ink):continue
		if ink.visible and is_equal_approx(float(ink.reveal),1.):visible_owned.append(str(item.id))
		if int(item.get("presentation_stage",0))!=int(slide.get("active_stage",0)) and not item.get("presentation_persistent",false):
			if not check(not ink.visible,"A completed prior worked stage is still visibly overprinted on the current stage"):return
			hidden_previous.append(str(item.id))
	if visible_owned.is_empty():return
	var entries: Array=metrics.get_or_add("completed_native_annotations",[])
	if entries.size()>=16 or entries.any(func(entry):return entry.presentation_id==str(slide.id) and int(entry.stage)==int(slide.get("active_stage",0))):return
	entries.append({"presentation_id":str(slide.id),"stage":int(slide.get("active_stage",0)),"beat_index":int(slide.beat_index),"handwritten_ids":slide.handwritten_ids.duplicate(),"visible_completed_objects":visible_owned,"hidden_previous_stage_objects":hidden_previous,"at_ms":Time.get_ticks_msec()})
	if entries.size()<=4:capture("worked_annotation_"+str(entries.size()))

func representative_completed_presentations() -> Array:
	var completed: Array=[]
	var plans: Dictionary=state.get("lecture_segment_plans",{})
	for key in plans:
		var plan: Dictionary=plans[key]
		for item: Dictionary in plan.get("minisegments",[]):
			if item.get("status","")!="completed" or item.get("completion_requirements",[]).is_empty():continue
			var slide: Dictionary=item.get("prepared_slide",{})
			if not slide.get("elements",[]).any(func(element):return element.kind in ["diagram","animation"]):continue
			var id:="%s:%d:%d:%s"%[class_id,int(key),int(plan.get("instance",0)),str(item.id)]
			var sample: Dictionary=observed_presentations.get(id,{})
			var beats: Array=slide.get("beats",[])
			if sample.is_empty() or not sample.graphical or sample.beats.size()<2 or not range(beats.size()).all(func(index):return index in sample.beats):continue
			var moving: Array=slide.elements.filter(func(element):return element.kind=="animation" and scene_has_motion(element))
			if moving.any(func(element):return float(sample.animations.get(str(element.id),0.))<=.2):continue
			completed.append({"id":item.id,"segment_index":int(key),"presentation_id":id,"title":slide.title,"source_fact_ids":item.completion_requirements,"observed_beats":sample.beats.duplicate(),"total_beats":beats.size(),"animation_seconds":sample.animations.duplicate(),"moving_scene_ids":moving.map(func(element):return str(element.id)),"completed_ms":item.completed_ms,"instructional_evidence":item.get("instructional_evidence",{})})
	return completed

func write_rendezvous(name: String) -> bool:
	if not check(not rendezvous_dir.is_empty(),"Representative runner omitted its test rendezvous directory"):return false
	var file:=FileAccess.open(rendezvous_dir.path_join(name),FileAccess.WRITE)
	if not check(file!=null,"Cannot write representative-run rendezvous"):return false
	file.store_string("ready\n");file.close();return true

func finish_representative_host() -> void:
	if not await until(func():
		var completed:=representative_completed_presentations()
		return state.get("lecture_taught_facts",{}).size()>= (6 if not source_subset.is_empty() else 3) and (completed.any(func(item):return int(item.segment_index)==1) if not source_subset.is_empty() else not completed.is_empty())
	,"completed source-bearing graphical instruction across the selected main segments"):return
	var delivery: Dictionary=state.get("lecture_metrics",{})
	if not check(metrics.slide_samples>0 and float(delivery.get("slide_inspection_ms",-1.))==0.,"Prepared direct slides requested a fixed inspection wait instead of only actual board readiness"):return
	if not check(metrics.speech_started>0 and metrics.speech_finished>0 and interruption_verified,"Representative verification lacked actual PCM completion and interruption/resumption"):return
	metrics.prepared_direct_fixed_inspection_ms=delivery.slide_inspection_ms
	metrics.actual_board_readiness_ms=delivery.get("slide_readiness_ms",0.)
	metrics.verification_scope="representative instruction and interruption; full assessment not exercised"
	metrics.completed=false;metrics.representative_pass=true
	metrics.fact_receipts=state.get("lecture_taught_facts",{}).size()
	metrics.completed_graphical_presentations=representative_completed_presentations()
	metrics.observed_presentations=observed_presentations.duplicate(true)
	metrics.elapsed_seconds=float(Time.get_ticks_msec()-started_ms)/1000.
	capture("representative")
	if not write_rendezvous("host-representative-ready"):return
	if not await until(func():return FileAccess.file_exists(rendezvous_dir.path_join("guest-representative-ready")),"guest confirms representative visual instruction"):return
	write_report();print("DYNAMIC_LECTURE_HOST PASS ",JSON.stringify(metrics))
	if not write_rendezvous("representative-finished"):return
	await create_timer(3.).timeout
	await finish_shutdown()

func finish_representative_guest() -> void:
	if not await until(func():return FileAccess.file_exists(rendezvous_dir.path_join("host-representative-ready")) and metrics.resumes>0 and observed_presentations.values().filter(func(sample):return sample.graphical and sample.beats.size()>=2 and (source_subset.is_empty() or game.faculty.speech_player.presentation_result(ROOM,int(sample.get("speech_serial",0))).get("audio",false))).size()>=(6 if not source_subset.is_empty() else 1),"replicated source-bearing graphical instruction, completed local PCM and question resumption"):return
	metrics.completed_local_presentations=observed_presentations.values().filter(func(sample):return sample.graphical and sample.beats.size()>=2 and game.faculty.speech_player.presentation_result(ROOM,int(sample.get("speech_serial",0))).get("audio",false)).map(func(sample):return {"title":sample.title,"serial":sample.speech_serial,"observed_beats":sample.beats.duplicate()})
	if failure_injection and not source_subset.is_empty() and not check(int(metrics.get("preclass_failure_samples",0))>0,"Guest never observed the explicit failed preclass preparation state"):return
	if guest_audio_delay_ms>0:
		var delayed: Node=game.faculty.speech_player
		if not check(delayed.released_clips>0 and not delayed.measured_delays_ms.is_empty() and delayed.measured_delays_ms.all(func(value):return int(value)>=guest_audio_delay_ms),"Controlled guest PCM delay was not actually applied"):return
		if not check(int(metrics.get("local_audio_wait_visual_samples",0))>0,"Delayed guest test never observed a published slide while local audio waited"):return
		if not check(metrics.get("scene_motion_while_local_audio_waiting",[]).is_empty(),"Actual guest board moved while delayed local PCM was still unavailable"):return
	metrics.verification_scope="representative instruction and interruption; full assessment not exercised"
	metrics.completed=false;metrics.representative_pass=true;metrics.course=course;metrics.week=week
	metrics.observed_presentations=observed_presentations.duplicate(true)
	metrics.elapsed_seconds=float(Time.get_ticks_msec()-started_ms)/1000.
	capture("representative")
	if not write_rendezvous("guest-representative-ready"):return
	if not await until(func():return FileAccess.file_exists(rendezvous_dir.path_join("representative-finished")),"host finishes representative verification"):return
	write_report();print("DYNAMIC_LECTURE_GUEST PASS ",JSON.stringify(metrics))
	await create_timer(.5).timeout
	await finish_shutdown()

func finish_shutdown() -> void:
	# The representative route deliberately ends in the middle of a live
	# lesson. Let the real session-leave callbacks cancel class-owned work,
	# then allow the outstanding async requests to unwind before freeing Main.
	# Never hide a Godot resource leak or replace a nonzero exit with PASS.
	var faculty: Node=game.faculty
	var client: Node=game.host_openai
	if process_frame.is_connected(capture_guest_question):process_frame.disconnect(capture_guest_question)
	for node: Node in [faculty,game.lecture_classes,game.school]:node.set_process(false)
	game.session.leave()
	game.front.in_game=false
	client.cancel_background_generation()
	var end:=Time.get_ticks_msec()+10000
	var settled:=false
	while Time.get_ticks_msec()<end:
		settled=faculty.character_jobs==0 and faculty.segment_plan_requests.is_empty() and client.active_requests.is_empty() and not client.busy and not client.background_busy and not client.speech_busy
		if settled:break
		await process_frame
	print("DYNAMIC_LECTURE_SHUTDOWN ",JSON.stringify({"role":"host" if host else "guest","settled":settled,"character_jobs":faculty.character_jobs,"plan_jobs":faculty.segment_plan_requests.size(),"provider_requests":client.active_requests.size(),"text_busy":client.busy,"speech_busy":client.speech_busy,"background_busy":client.background_busy}))
	if not settled:
		fail("Active classroom/provider work did not settle during session teardown")
		return
	# These are test observers of the former authoritative state, not game
	# ownership. Drop their references without mutating the old dictionaries.
	state={};presentation={};visual_guard={};visual_resumed={};interruption_facts={};previous_taught={}
	await process_frame
	await process_frame
	game.queue_free()
	for frame in 4:await process_frame
	game=null
	print("DYNAMIC_LECTURE_SHUTDOWN PASS")
	# Allow the nested run/representative/shutdown coroutine frames to return
	# before destroying the engine. A native crash still fails the runner.
	call_deferred("_quit_after_shutdown")

func _quit_after_shutdown() -> void:
	await process_frame
	quit(0)

func phase() -> String:
	if room_start:return str(game.lecture_classes.classes.get(ROOM,{}).get("phase","complete")) if host else str(game.lecture_classes.public_classes.get(ROOM,{}).get("phase","complete"))
	return str(game.school.phase)

func current_stage() -> Dictionary:
	if room_start:return game.lecture_classes._stage(state) if host and not state.is_empty() else game.lecture_classes.public_classes.get(ROOM,{}).get("stage",{})
	return game.school.teaching_stage()

func current_teaching_board() -> Node3D:
	# Formal and desk-started classes configure different real board nodes.
	# Reading an inactive room sign cannot establish formal presentation state.
	return game.lecture_classes.signs[ROOM].board if room_start else game.school_world.teaching_board

func verify_delivery_receipts(presentations: int) -> bool:
	# One visible independent-study presentation can deliver several facts.
	# Require a valid receipt for every source fact and successful presentation
	# evidence for every distinct delivery, rather than one audio cue per fact.
	var receipts: Dictionary=state.get("lecture_taught_facts",{})
	var deliveries: Dictionary={}
	for fact: Dictionary in presentation.curriculum_source.facts:
		var id:=str(fact.id)
		var receipt: Variant=receipts.get(id)
		if not check(receipt is Dictionary,"Required fact has no delivery receipt: "+id):return false
		var segment:=int(receipt.get("segment",-1))
		var serial:=int(receipt.get("serial",0))
		if not check(segment>=0 and segment<presentation.stages.size() and id in presentation.stages[segment].get("required_fact_ids",[]),"Fact receipt belongs to another segment: "+id):return false
		if not check(serial>0 and serial<=int(state.get("lecture_action_serial",0)),"Fact receipt has no completed delivery serial: "+id):return false
		if not check(receipt.get("delivery_mode","") in ["explained","read_aloud","independent_material"],"Fact receipt has no supported delivery mode: "+id):return false
		deliveries[serial]=true
	metrics.fact_receipts=receipts.size();metrics.fact_presentations=deliveries.size();metrics.successful_presentations=presentations
	return check(not deliveries.is_empty() and presentations>=deliveries.size(),"Fact delivery receipts lack successful presentation evidence")

func npc_activity() -> Dictionary:
	if room_start:return state
	var current: Dictionary=game.lecture_classes.formal_class
	if not current.is_empty() and str(current.get("id",""))==class_id:observed_npc_activity=current
	# Production retires the formal roster after completion. Keep the same live
	# dictionary reference so the test can verify the actual completed records.
	return observed_npc_activity
func classmates() -> Dictionary:return npc_activity().get("classmates",{})
func remaining_assessment() -> float:
	if not room_start:return float(game.school.remaining)
	if host:return maxf(0.,float(state.get("deadline",0.))-game.lecture_classes._now())
	var public: Dictionary=game.lecture_classes.public_classes.get(ROOM,{})
	var elapsed:=float(Time.get_ticks_msec()-int(game.lecture_classes.received_at))/1000.
	return maxf(0.,float(public.get("seconds",0.))-(0. if public.get("unattended",false) else elapsed))

func assessment_for(owner: int) -> Dictionary:
	for paper: Dictionary in game.school.papers.values():
		if int(paper.get("owner",0))==owner and not paper.get("lesson",true) and str(paper.get("assessment_id",""))==class_id:return paper
	return {}

func configure_provider() -> bool:
	var client: Node=game.host_openai
	if not client.set_local_test_endpoint("http://127.0.0.1:"+str(fixture_port)+"/v1") or not client.set_session_key("sk-test-12345678901234567890"):return false
	client.tts_enabled=true;client.tts_model="gpt-4o-mini-tts"
	return client.configure("gpt-5.4-mini",1200,"",true)==OK

func move_to(point: Vector3) -> void:
	game.player.global_position=point
	game.session.send_pose({"position":point})

func capture_guest_question() -> void:
	if not host or failed or interruption_requested or peer<=0 or class_id.is_empty() or teacher.is_empty() or state.is_empty() or not is_instance_valid(game):return
	if phase()!="lesson" or state.get("lecture_taught_facts",{}).is_empty():return
	if not game.faculty.ai_busy.has(peer) and not game.faculty.questions.any(func(item):return int(item.peer)==peer and str(item.room)==ROOM):return
	interruption_facts=state.get("lecture_taught_facts",{}).duplicate(true)
	interruption_serial=int(state.get("lecture_action_serial",0))
	interruption_requested=true
	print("DYNAMIC_LECTURE_GUEST_QUESTION_ACCEPTED")
	# Queue the second human's question while the real guest request is owned or
	# queued by the faculty controller, preserving actual concurrent input.
	game.faculty._question_request(1,ROOM,"Why is it important to check the units or domain before using the displayed relationship?" if course.begins_with("MTH") else "Why must a voltage measurement compare two connection points?",teacher,class_id)
	var host_admitted: bool=game.faculty.ai_busy.get(1,"")==ROOM or game.faculty.questions.any(func(entry):return int(entry.peer)==1 and str(entry.room)==ROOM and not entry.has("student"))
	if not check(host_admitted,"Concurrent host question was not admitted to the actual teacher queue"):return
	metrics.concurrent_host_admitted=true
	print("DYNAMIC_LECTURE_HOST_QUESTION_SENT")

func take_seat(point: Vector3) -> bool:
	if game.player.seated!=null:return true
	var until_ms:=Time.get_ticks_msec()+15000
	var previous_selection:=-1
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
		if selected!=previous_selection:
			print("DYNAMIC_LECTURE_SEAT_REQUEST ",JSON.stringify({"role":"host" if host else "guest","chair":selected,"occupant":chair.occupant,"reserved_peer":chair.reserved_peer,"npc":chair.npc_occupant}))
			previous_selection=selected
		move_to(chair.global_position+Vector3(0.,.12,.45))
		await create_timer(.35).timeout
		game._request_chair(selected)
		await create_timer(.4).timeout
		if game.player.seated!=null:
			print("DYNAMIC_LECTURE_SEATED role=","host" if host else "guest"," chair=",game.chairs.find(game.player.seated))
			look_at_teaching_board()
			return true
	fail("Host did not confirm the requested seat");return false

func look_at_teaching_board() -> void:
	# Exercise ordinary seated head movement, retaining the assigned seat and
	# production FOV. Captures should show the board a player is looking at.
	var board:=current_teaching_board()
	var direction: Vector3=board.global_position-game.camera.global_position
	var desired_yaw:=atan2(-direction.x,-direction.z)
	var desired_pitch:=atan2(direction.y,Vector2(direction.x,direction.z).length())
	var yaw_delta:=wrapf(desired_yaw-game.player.rotation.y,-PI,PI)
	var horizontal:=yaw_delta/float(game.player.sensitivity)*(1. if game.player.invert_horizontal else -1.)
	var vertical:=(desired_pitch-float(game.player.pitch_target))/float(game.player.sensitivity)*(1. if game.player.invert_vertical else -1.)
	game.player.look(Vector2(horizontal,vertical))

func answer_and_submit(paper: Dictionary,correct: bool) -> bool:
	var owner:=game.multiplayer.get_unique_id()
	var held:=int(game.school.held(owner))
	if held!=0 and held!=int(paper.id):
		game.school.request({"op":"stow","id":held})
		if not await until(func():return int(game.school.held(owner))==0,"previous item stowed"):return false
	if not paper.get("held",false):
		# The production paper can be stowed or at the desk. Stand up before
		# approaching it, then carry it to an actually host-occupied chair.
		if game.player.seated!=null:
			game._stand_from_chair()
			if not check(game.player.seated==null,"The occupied chair had no clear exit for assessment pickup"):return false
			if not await until(func():return not game.standing_pending and not game.chairs.any(func(chair):return int(chair.occupant)==owner),"host confirms standing before paper pickup"):return false
		if not await pickup_assessment(owner):return false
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
	if not check(metrics.early_submit_seconds>1000.,"Early submission waited for the full assessment timer"):return false
	game.school.request({"op":"submit","id":paper.id})
	return true

func pickup_assessment(owner: int) -> bool:
	waiting_for="physical assessment pickup"
	var until_ms:=mini(deadline,Time.get_ticks_msec()+15000)
	var next_attempt:=0
	var attempts:=0
	var diagnostic: Dictionary={}
	var approach_logged:=false
	while Time.get_ticks_msec()<until_ms and not failed:
		observe()
		var paper:=assessment_for(owner)
		if paper.get("held",false):
			print("DYNAMIC_LECTURE_PICKUP_CONFIRMED ",JSON.stringify({"role":"host" if host else "guest","attempts":attempts}))
			return true
		if paper.is_empty():
			await create_timer(.1).timeout
			continue
		var point: Vector3=paper.position
		move_to(point-Vector3(0.,.85,0.))
		# Movement packets are speed-limited by the actual host. A single click
		# after a local teleport can precede that acknowledged arrival, so wait
		# for the normal proximity rule rather than bypassing host authority.
		var accepted: Vector3=game.player.global_position if host else game.session.poses.get(owner,{}).get("position",Vector3.INF)
		var held:=int(game.school.held(owner))
		diagnostic={"role":"host" if host else "guest","paper":paper.id,"held":held,"stowed":paper.get("stowed",false),"local_distance":game.player.global_position.distance_to(point),"acknowledged_distance":accepted.distance_to(point),"attempts":attempts}
		if not approach_logged:
			print("DYNAMIC_LECTURE_PICKUP_APPROACH ",JSON.stringify(diagnostic))
			approach_logged=true
		if Time.get_ticks_msec()>=next_attempt:
			next_attempt=Time.get_ticks_msec()+500
			if held!=0 and held!=int(paper.id):game.school.request({"op":"stow","id":held})
			elif bool(paper.get("stowed",false)) or accepted.distance_to(point)<3.2:
				attempts+=1
				print("DYNAMIC_LECTURE_PICKUP_REQUEST ",JSON.stringify(diagnostic))
				game.school.request({"op":"pickup","id":paper.id})
		await create_timer(.1).timeout
	print("DYNAMIC_LECTURE_PICKUP_BLOCKED ",JSON.stringify(diagnostic))
	fail("Physical assessment pickup did not succeed within 15 seconds of acknowledged movement")
	return false

func fixture_score(project: Dictionary,correct_objectives: bool) -> float:
	# The local HTTP reviewer deliberately gives every explanation criterion
	# half credit. All other keys use the game's real objective grading path.
	var earned:=0.0
	var questions: Array=project.get("questions",[])
	for question: Dictionary in questions:
		earned+=.5 if question.get("answer_type","")=="explanation" else 1.0 if correct_objectives else 0.0
	return 100.0*earned/maxi(1,questions.size())

func verify_assessment_policy(paper: Dictionary,completed: Dictionary) -> bool:
	var project: Dictionary=paper.get("project",{})
	if not check(project.get("engine","")==Assessment.ENGINE and project.get("questions",[]).size()>=6,"A complete validated lecture-engine assessment was not distributed"):return false
	var assessment: Dictionary=state.get("assessment_plan_state",{}) if room_start else game.school.formal_assessment_plan
	var approved: Dictionary=assessment.get("approved",{})
	var delivered:=Assessment.context(project,completed)
	if not check(not delivered.has("error") and assessment.get("reconciled_candidate",false) and not approved.is_empty() and approved.get("fingerprint","")==delivered.get("fingerprint","") and project.get("assessment_fingerprint","")==delivered.get("fingerprint","") and assessment.get("context",{}).get("fingerprint","")==delivered.get("fingerprint",""),"Assessment candidate did not reconcile with the actual delivered curriculum"):return false
	metrics.assessment_source=project.get("assessment_source","")
	metrics.assessment_reconciled_candidate=true
	if not failure_injection:
		return check(project.get("ai_authored_assessment",false) and project.get("assessment_source","")=="ai_generated" and not assessment.get("metrics",{}).get("local_recovery",false),"Ordinary successful provider run did not issue its AI-authored assessment")
	if not check(source_subset.is_empty(),"Full assessment recovery must not replace the source-subset preparation-retry scenario"):return false
	var usage: Dictionary=assessment.get("metrics",{})
	if not check(not project.get("ai_authored_assessment",true) and project.get("assessment_source","")=="validated_local" and approved.get("source","")=="validated_local" and approved.get("reviewed",false) and approved.get("review_method","")=="deterministic_catalogue","Injected failures did not produce the explicitly identified deterministic catalogue paper"):return false
	if not check(assessment.get("local_recovery_attempted",false) and usage.get("local_recovery",false) and not assessment.get("failed",false) and not assessment.get("pending",false) and int(assessment.get("attempts",0))==Assessment.MAX_ATTEMPTS and int(usage.get("requests",0))==Assessment.MAX_ATTEMPTS and int(usage.get("validation_failures",0))==Assessment.MAX_ATTEMPTS,"Assessment recovery did not follow exactly the bounded rejected provider attempts"):return false
	var validated:=Assessment.validate(approved.get("draft",{}),delivered,false)
	if not check(not validated.has("error") and validated.get("questions",[]).size()==project.questions.size(),"Recovered paper failed independent source and answer validation: "+str(validated.get("error",""))):return false
	var covered: Dictionary={}
	for question: Dictionary in validated.questions:
		for index in question.source_indices:
			for objective in delivered.sources[int(index)].objectives:covered[str(objective)]=true
	if not check(delivered.objectives.all(func(objective):return covered.has(str(objective))),"Recovered paper omitted a completed curriculum objective"):return false
	metrics.assessment_failed_attempts=int(assessment.attempts)
	metrics.assessment_validation_failures=int(usage.validation_failures)
	metrics.assessment_local_recovery_verified=true
	metrics.assessment_recovery_review_method=approved.review_method
	return true

func exercise_visual_questions() -> bool:
	# Use real classroom requests, HTTP-authored actions, walking, marker contact,
	# board playback and inspection. No board clock or delivery receipt is set here.
	metrics.visual_questions=[]
	# The parallel request and its immediate follow-up require two admissions.
	# Wait for a genuinely completed lecture action between drawing scenarios,
	# rather than spending all of one action's finite question allowance.
	var previous_delivery:=-1
	for shape in ["series","parallel"]:
		var required_slots:=2 if shape=="parallel" else 1
		if not await until(func():
			var active: Dictionary=game.faculty.speech_player.active.get(ROOM,{})
			var slide: Dictionary=state.get("lecture_presentation_slide",{})
			var completed:=int(state.get("lecture_metrics",{}).get("delivered_actions",0))
			var activity: Dictionary=game.faculty._ai_activity(ROOM)
			return phase()=="lesson" and activity.get("id","")==class_id and activity.get("teacher","")==teacher and completed>maxi(0,previous_delivery) and not slide.is_empty() and not slide.get("hidden",false) and int(active.get("item",{}).get("priority",0))==2 and not game.faculty.lesson_question_active(ROOM) and not game.lecture_classes.lecture_paused(ROOM) and game.lecture_classes._inside(1,ROOM) and game.faculty.lecture_question_capacity(1,ROOM)>=required_slots
		,"active narration and actual available question slots before requested "+shape+" drawing"):return false
		previous_delivery=int(state.get("lecture_metrics",{}).get("delivered_actions",0))
		var history_before: int=state.get("lecture_question_visuals",[]).size()
		var question:="Please draw a series circuit on the board and explain the single current path." if shape=="series" else "Please draw a parallel circuit on the board and explain its separate branches."
		var slots_before: int=game.faculty.lecture_question_capacity(1,ROOM)
		game.faculty._question_request(1,ROOM,question,teacher,class_id)
		var admitted: bool=game.faculty.ai_busy.get(1,"")==ROOM or game.faculty.questions.any(func(entry):return int(entry.peer)==1 and str(entry.room)==ROOM and not entry.has("student")) or state.has("question_visual_transaction")
		var admission_evidence: Dictionary={"shape":shape,"slots_before":slots_before,"slots_after":game.faculty.lecture_question_capacity(1,ROOM),"inside":game.lecture_classes._inside(1,ROOM),"paused":game.lecture_classes.lecture_paused(ROOM),"phase":phase(),"class_matches":game.faculty._ai_activity(ROOM).get("id","")==class_id,"teacher_matches":game.faculty._ai_activity(ROOM).get("teacher","")==teacher}
		if not check(admitted and int(admission_evidence.slots_after)==slots_before-1,"Visual request must consume exactly one real admission: "+JSON.stringify(admission_evidence)):return false
		if not await visual_until(func():return state.has("question_visual_transaction"),"accepted "+shape+" drawing"):return false
		var transaction: Dictionary=state.question_visual_transaction
		var checkpoint: Dictionary=transaction.presentation.duplicate(true)
		visual_resumed.clear()
		visual_guard={"transaction":transaction,"serial":int(state.get("lecture_action_serial",0)),"facts":state.get("lecture_taught_facts",{}).keys(),"presentation_id":str(checkpoint.get("slide",{}).get("id",""))}
		if not check(not visual_guard.presentation_id.is_empty() and game.faculty.speech_player.has_suspended(ROOM),"Drawing request did not preserve and suspend the active presentation"):return false
		if not await visual_until(func():return transaction.get("phase","") in ["inspecting","failed"],"completed "+shape+" marker drawing"):return false
		if not check(transaction.get("phase","")=="inspecting" and int(transaction.get("started_ms",0))>0 and int(transaction.get("completed_ms",0))>=int(transaction.started_ms),"Requested drawing never completed its actual stroke"):return false
		var note: Dictionary=state.get("lecture_board_note",{})
		if not check(note.get("objects",[]).any(func(item):return str(item.get("id",""))=="fixture_"+shape),"Requested circuit was not in the displayed drawing document"):return false
		capture("question_"+shape)
		# Use the authoritative completion timestamp, not the test polling time.
		var drawn_at:=int(transaction.completed_ms)
		if shape=="parallel":
			# Follow-ups retire the previous answer and replace its serial list
			# while preserving this transaction's original lecture checkpoint.
			var replies_before: Array=transaction.get("reply_serials",[]).duplicate()
			var request_before:=str(transaction.get("request_id",""))
			game.faculty._question_request(1,ROOM,"Please highlight that parallel circuit and explain why both branches share the same voltage.",teacher,class_id)
			if not await visual_until(func():
				return state.get("lecture_board_note",{}).get("objects",[]).any(func(item):return str(item.get("id",""))=="fixture_parallel" and item.get("highlighted",false)) and str(transaction.get("request_id",""))!=request_before and transaction.get("reply_serials",[]).any(func(serial):return int(serial)>0 and serial not in replies_before)
			,"parallel drawing follow-up highlight and answer"):return false
			if not check(is_same(state.get("question_visual_transaction",{}),transaction) and transaction.presentation==checkpoint,"Follow-up replaced the suspended presentation checkpoint"):return false
			metrics.visual_followup_verified=true
			capture("question_parallel_followup")
		if not await visual_until(func():return not state.has("question_visual_transaction"),"visible "+shape+" inspection and restoration"):return false
		visual_guard.clear()
		var history: Array=state.get("lecture_question_visuals",[])
		if not check(history.size()==history_before+1 and history.back().get("completed",false) and str(history.back().get("error","")).is_empty(),"Requested drawing was not retained as a completed visual response"):return false
		if not check(str(visual_resumed.get("id",""))==str(checkpoint.slide.id) and int(visual_resumed.get("beat_index",-1))==int(checkpoint.slide.get("beat_index",-1)) and visual_resumed.get("visible_ids",[])==checkpoint.slide.get("visible_ids",[]) and visual_resumed.get("highlight_ids",[])==checkpoint.slide.get("highlight_ids",[]) and visual_resumed.get("annotation_preserved",false),"Original presentation did not resume at its exact beat, reveal, highlight and annotation checkpoint"):return false
		var final_completed_at:=maxi(drawn_at,int(transaction.get("completed_ms",0)))
		var inspection_wall_ms:=int(visual_resumed.get("at_ms",0))-final_completed_at
		var inspection_credit_ms:=3000-int(transaction.get("remaining_ms",3000))
		if not check(inspection_wall_ms>=3000 and inspection_credit_ms==3000,"Completed drawing was replaced before meaningful inspection: wall=%d credit=%d"%[inspection_wall_ms,inspection_credit_ms]):return false
		metrics.visual_questions.append({"shape":shape,"started_ms":transaction.started_ms,"completed_ms":transaction.completed_ms,"restored_ms":int(visual_resumed.at_ms),"inspection_wall_ms":inspection_wall_ms,"inspection_credit_ms":inspection_credit_ms,"presentation_id":checkpoint.slide.id,"beat_index":checkpoint.slide.get("beat_index",-1),"reply_serials":transaction.get("reply_serials",[]).duplicate(),"completed":true})
		print("DYNAMIC_LECTURE_VISUAL_RESTORED shape=",shape)
	return true

func visual_until(predicate: Callable,label: String) -> bool:
	waiting_for=label
	var until_ms:=mini(deadline,Time.get_ticks_msec()+120000)
	while Time.get_ticks_msec()<until_ms and not failed:
		observe()
		if failed:return false
		if predicate.call():return true
		await create_timer(.05).timeout
	fail("Timed out: "+label)
	return false

func verify_progression() -> bool:
	if not check(enrolled_identities.size()==2,"Both enrolled identities were not retained for progression verification"):return false
	for identity: String in enrolled_identities:
		var records: Dictionary=game.school.archive.get(identity,{})
		var summary:=Progression.summary(records,identity,course,game.school.course_bridge)
		if not check(summary.current_attempt.get("completed_slots",{}).has("lecture:"+str(week)),"Official course slot was not recorded for a human participant"):return false
	var persisted: Variant=JSON.parse_string(FileAccess.get_file_as_string("user://teacher_records.json"))
	if not check(persisted is Dictionary and not persisted.is_empty(),"Official results were not persisted"):return false
	metrics.official_progression=true;metrics.persisted=true
	return true

func observe() -> void:
	if failed or not is_instance_valid(game):return
	if host and not visual_guard.is_empty() and state.has("question_visual_transaction"):
		if not check(is_same(state.question_visual_transaction,visual_guard.transaction) and int(state.get("lecture_action_serial",0))==visual_guard.serial and state.get("lecture_taught_facts",{}).keys()==visual_guard.facts,"Teaching advanced or changed ownership during a requested illustration"):return
		if not check(str(state.get("lecture_presentation_slide",{}).get("id",""))==visual_guard.presentation_id and state.get("lecture_presentation_slide",{}).get("hidden",false),"Prepared slide replaced the requested drawing before inspection finished"):return
	if network_ready and phase()!="complete" and game.session.roster.size()!=2:
		fail("A multiplayer peer disconnected before class completion");return
	var board:=current_stage()
	if not host:
		var snapshot: Dictionary=game.lecture_classes.public_classes if room_start else {"activity":game.school.activity,"roster":game.lecture_classes.formal_public}
		var public_state: Dictionary=game.lecture_classes.public_classes.get(ROOM,{}) if room_start else game.school.activity
		if public_state.get("preparation_failed",false) and phase() in ["arrival","travel"]:metrics.preclass_failure_samples=int(metrics.get("preclass_failure_samples",0))+1
		var leaked:=forbidden(snapshot)
		if not leaked.is_empty():fail("Guest snapshot exposed private host field "+leaked);return
		for paper: Dictionary in game.school.papers.values():
			if not paper.get("lesson",true) and str(paper.get("assessment_id",""))==class_id and not forbidden(paper.get("project",{})).is_empty():fail("Guest paper exposed private host data");return
		metrics.public_samples+=1
	elif not state.is_empty():
		var taught: Dictionary=state.get("lecture_taught_facts",{})
		if not state.has("lecture_curriculum"):
			if not check(taught.is_empty() and assessment_for(1).is_empty(),"Coverage or assessment advanced before a validated curriculum was accepted"):return
		if not previous_taught.keys().all(func(id):return taught.has(id)):fail("Completed fact coverage decreased during gameplay");return
		previous_taught=taught.duplicate(true)
		var voice: Dictionary=game.faculty.speech_player.playback_state(ROOM)
		var source_speaking: bool=voice.get("audible",false) and not voice.get("paused",false) and float(voice.get("part_seconds",0.))>.15
		if representative and taught.size()>=3 and (source_subset.is_empty() or source_speaking) and not metrics.get("source_bearing_interruption_ready",false):
			if not write_rendezvous("source-bearing-interruption-ready"):return
			metrics.source_bearing_interruption_ready=true
			metrics.interruption_ready_audio=voice.duplicate(true)
		if not taught.is_empty() and not metrics.has("first_taught_fact_seconds"):metrics.first_taught_fact_seconds=float(Time.get_ticks_msec()-class_started_ms)/1000.
		var serial:=int(state.get("lecture_action_serial",0))
		if serial!=action_serial and serial>0:
			action_serial=serial
			var action:=str(state.get("lecture_previous_action",""))
			metrics.action_types[action]=int(metrics.action_types.get(action,0))+1
		if state.get("preparation_failed",false):
			if not source_subset.is_empty():
				if phase() not in ["arrival","travel"]:
					fail("Prepared instruction failed after preparation: "+str(state.get("ai_status","")));return
				if not observe_preclass_failure(taught):return
			else:
				var assessment: Dictionary=state.get("assessment_plan_state",{}) if room_start else game.school.formal_assessment_plan
				fail("Full class preparation failed without usable validated recovery: "+JSON.stringify({"phase":phase(),"status":state.get("ai_status",""),"segments":state.get("lecture_preparation_failures",{}),"assessment_status":assessment.get("status",""),"assessment_error":assessment.get("error","")}));return
		var events: Node=game.lecture_classes.classroom_events
		var schedule: Dictionary=events.attempted.get(class_id,{})
		for mode in schedule.get("event_counts",{}):metrics.events[mode]=schedule.event_counts[mode]
	if not board.get("board_note",{}).is_empty():
		metrics.board_samples+=1;capture("board")
		if visual_questions:
			var samples: Dictionary=metrics.get_or_add("question_visual_samples",{})
			for object: Dictionary in board.board_note.get("objects",[]):
				var object_id:=str(object.get("id",""))
				if object_id in ["fixture_series","fixture_parallel"]:samples[object_id]=int(samples.get(object_id,0))+1
				if object_id=="fixture_parallel" and object.get("highlighted",false):samples.parallel_highlight=int(samples.get("parallel_highlight",0))+1
	if not board.get("presentation_slide",{}).is_empty():
		metrics.slide_samples+=1;capture("slide")
		# Observe the actual configured board view. A received host snapshot can
		# be ahead of a guest's local PCM and is not proof of a visible cue.
		var surface:=current_teaching_board()
		if is_instance_valid(surface) and not surface.slide_state.is_empty():
			observe_presentation(surface.slide_state)
			metrics.observed_view_source="actual "+("room" if room_start else "formal")+" TeachingBoard slide_state"
			# Headless state verifies local configuration and audible-clock
			# synchronization; only native captures provide rendered pixels.
			metrics.observed_view_mode="logical_headless" if DisplayServer.get_name()=="headless" else "configured_native_board"
	participate_in_event()
	sample_performance()
	if Time.get_ticks_msec()-last_progress>10000:
		last_progress=Time.get_ticks_msec()
		var active_event: Dictionary=game.lecture_classes.classroom_events.service.rooms.get(ROOM,{}) if host else {}
		var event_mode:=str(active_event.round.mode) if not active_event.is_empty() else ""
		metrics.waiting_for=waiting_for;metrics.current_event=event_mode;metrics.phase=phase()
		write_report()
		print("DYNAMIC_LECTURE_PROGRESS ",JSON.stringify({"role":"host" if host else "guest","wait":waiting_for,"event":event_mode,"peers":game.session.roster.size(),"identities":game.school.identities.size(),"phase":phase(),"segment":board.get("index",-1),"facts":previous_taught.size(),"actions":action_serial,"speech_started":metrics.speech_started,"speech_finished":metrics.speech_finished,"status":state.get("assessment_status",state.get("ai_status","")) if host else "","pending":metrics.get("pending",{})}))

func observe_preclass_failure(taught: Dictionary) -> bool:
	if not check(failure_injection,"Unexpected fresh preparation failure: "+str(state.get("lecture_plan_status",""))+" "+str(state.get("ai_status",""))):return false
	if not check(taught.is_empty() and assessment_for(1).is_empty() and state.get("lecture_delivery_pending",{}).is_empty() and not state.get("lecture_preparation_ready",false),"Failed fresh preparation started teaching, coverage, or assessment"):return false
	if not check(int(state.get("lecture_preparation",{}).get("pending",-1))==0 and not state.get("lecture_preparation_failures",{}).is_empty(),"Failed preparation left phantom active requests or lost its per-segment failure report"):return false
	var retained: Array=[]
	for draft: Dictionary in state.get("lecture_presentation_drafts",{}).values():
		for portion: Dictionary in draft.get("portions",{}).values():retained.append_array(portion.get("retained",[]))
	if not check(retained.size()==1 and retained[0].concept_ids==[SourceFixture.IDS[0]],"Failed portion did not retain exactly its valid first composition"):return false
	if retry_wait.is_empty():
		retry_wait={"until":Time.get_ticks_msec()+600,"facts":0,"session_id":state.get("presentation_session_id",""),"retained_ids":retained.map(func(item):return str(item.id))}
		metrics.preclass_failure={"phase":phase(),"at_ms":Time.get_ticks_msec(),"retained_ids":retry_wait.retained_ids.duplicate(),"session_id":retry_wait.session_id,"coverage":0,"prepared_other_segments":state.get("lecture_segment_plans",{}).keys(),"status":state.get("lecture_plan_status","")}
	elif Time.get_ticks_msec()>=int(retry_wait.until):
		if not check(state.get("presentation_session_id","")==retry_wait.session_id,"Preparation failure replaced the active session before explicit retry"):return false
		if not check(game.faculty.retry_lecture_preparation(ROOM,class_id),"Real explicit fresh preparation retry was rejected"):return false
		metrics.preclass_failure_verified=true;metrics.retry_count+=1;retry_wait.clear()
		print("DYNAMIC_LECTURE_PRECLASS_RETRY_REQUESTED")
	return true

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
		# This map is keyed by visible object IDs (for example an equation named
		# 'answer'), not by private assessment field names. Only the exact public
		# renderer reference structure permits arbitrary keys; inspect every value.
		var reference_ids: bool=path.ends_with(".presentation_slide.references") and valid_visual_references(value)
		for key in value:
			if not reference_ids and str(key) in ["answer","answer_key","correct_answer","correct_index","rubric","solution","solutions","task","private_event_bank","private_classroom_quiz","private_classroom_quizzes","curriculum_source","curriculum_recipe","_trusted_presentation","source_indices","source_ids","reference_result","memories","relationships"]:return path+"."+str(key)
			var found:=forbidden(value[key],path+"."+str(key))
			if not found.is_empty():return found
	return ""

func valid_visual_references(value: Dictionary) -> bool:
	for id in value:
		var reference: Variant=value[id]
		if not id is String or not reference is Dictionary or reference.size()<3 or reference.size()>4:return false
		if reference.keys().any(func(key):return key not in ["element_id","rect","kind","object_id"]):return false
		if not reference.get("element_id") is String or not reference.get("kind") is String or not reference.get("rect") is Rect2:return false
		if str(reference.element_id).is_empty() or str(reference.kind).is_empty() or not reference.rect.position.is_finite() or not reference.rect.size.is_finite():return false
		if reference.has("object_id") and (not reference.object_id is String or str(reference.object_id).is_empty()):return false
	return true

func privacy_guard_cases() -> bool:
	var reference:={"element_id":"answer","rect":Rect2(10,20,120,60),"kind":"equation"}
	if not check(forbidden({"stage":{"presentation_slide":{"references":{"answer":reference}}}}).is_empty(),"Valid visible reference ID was confused with a private assessment answer"):return false
	for private_field in ["answer","answer_key","rubric","solution"]:
		var malicious:=reference.duplicate();malicious[private_field]="private assessment value"
		if not check(not forbidden({"stage":{"presentation_slide":{"references":{"answer":malicious}}}}).is_empty(),"Private field escaped through an invalid renderer reference"):return false
		if not check(not forbidden({"project":{private_field:"private assessment value"}}).is_empty(),"Assessment privacy guard did not reject an actual private field"):return false
	return true

func capture(label: String) -> void:
	if capture_dir.is_empty() or captured.has(label) or DisplayServer.get_name()=="headless":return
	captured[label]=true
	_capture_frame.call_deferred(label)

func _capture_frame(label: String) -> void:
	await RenderingServer.frame_post_draw
	if not is_instance_valid(game):return
	var prefix:=("host" if host else "guest")+"_"+("room" if room_start else "formal")+"_"+label
	var picture:=root.get_texture().get_image()
	if picture!=null and not picture.is_empty():picture.save_png(capture_dir.path_join(prefix+".png"))
	var board:=current_teaching_board()
	if is_instance_valid(board) and is_instance_valid(board.viewport):
		var board_picture: Image=board.viewport.get_texture().get_image()
		if board_picture!=null and not board_picture.is_empty():board_picture.save_png(capture_dir.path_join(prefix+"_board_texture.png"))
	var stage:=current_stage()
	var slide: Dictionary=stage.get("presentation_slide",{})
	var file:=FileAccess.open(capture_dir.path_join(prefix+"_capture.json"),FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify({"source":"actual Main render targets; board_texture is the same board surface texture, not an independent fixture render","label":label,"at_ms":Time.get_ticks_msec(),"chair":game.chairs.find(game.player.seated),"camera_fov":game.camera.fov,"camera_position":str(game.camera.global_position),"camera_rotation":str(game.camera.global_rotation),"board_position":str(board.global_position),"board_distance_m":game.camera.global_position.distance_to(board.global_position),"presentation_id":slide.get("id",""),"title":slide.get("title",""),"beat_index":slide.get("beat_index",-1),"active_stage":slide.get("active_stage",0),"visible_ids":slide.get("visible_ids",[]),"highlight_ids":slide.get("highlight_ids",[]),"handwritten_ids":slide.get("handwritten_ids",[]),"board_note_id":stage.get("board_note",{}).get("id","")},"\t"))

func write_report() -> void:
	if capture_dir.is_empty():return
	metrics.rendering_backend=DisplayServer.get_name()
	if is_instance_valid(game) and is_instance_valid(game.faculty) and is_instance_valid(game.faculty.speech_player):metrics.speech_diagnostics=game.faculty.speech_player.diagnostics()
	if not host and guest_audio_delay_ms>0 and is_instance_valid(game.faculty.speech_player):
		var delayed: Node=game.faculty.speech_player
		metrics.controlled_guest_pcm_delay={"requested_ms":guest_audio_delay_ms,"delayed_clips":delayed.delayed_clips,"released_clips":delayed.released_clips,"actual_delays_ms":delayed.measured_delays_ms.duplicate()}
	if representative:metrics.observed_presentations=observed_presentations.duplicate(true)
	metrics.wire_bytes={"sent":sent_bytes,"received":received_bytes,"scope":"Complete ENet peer process, including avatar and classroom traffic"}
	if not fps_samples.is_empty():
		var ordered:=fps_samples.duplicate();ordered.sort()
		metrics.frames_per_second={"minimum":ordered[0],"median":ordered[ordered.size()/2],"samples":ordered.size(),"scope":"One-second FPS samples while teaching or assessing; full Main scene with "+("headless renderer" if DisplayServer.get_name()=="headless" else "native rendering")}
	if not snapshot_bytes.is_empty():
		var ordered:=snapshot_bytes.duplicate();ordered.sort()
		metrics.public_snapshot_bytes={"maximum":ordered.back(),"median":ordered[ordered.size()/2],"samples":ordered.size(),"scope":"Serialized current classroom projection"}
	if host and is_instance_valid(game) and is_instance_valid(game.host_openai):
		var diagnostics: Dictionary=game.host_openai.request_diagnostics()
		metrics.ai_usage={"session_requests":diagnostics.get("session_requests",0),"session_usage":diagnostics.get("session_usage",{}),"recent_subsystem_counts":diagnostics.get("recent_subsystem_counts",{}),"accounting":"Synthetic fixture tokens and local estimates; not real OpenAI usage or cost"}
		metrics.runtime=state.get("lecture_metrics",{}).duplicate(true)
		metrics.delivery_methods=state.get("lecture_delivery_methods",{}).duplicate(true)
		metrics.last_delivery=state.get("lecture_last_delivery",{}).duplicate(true)
		var assessment_state: Dictionary=state.get("assessment_plan_state",{}) if room_start else game.school.formal_assessment_plan
		metrics.assessment_preparation=assessment_state.get("metrics",{}).duplicate(true)
		metrics.pending=pending_diagnostics()
	var file:=FileAccess.open(capture_dir.path_join(("host" if host else "guest")+"_"+("room" if room_start else "formal")+"_metrics.json"),FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(metrics,"\t"))

func pending_diagnostics() -> Dictionary:
	# Test-only state/clock evidence. Never log generated prose, source facts,
	# student identities, questions, answers, rubrics or provider credentials.
	var faculty: Node=game.faculty
	var speech: Node=faculty.speech_player
	var pending: Dictionary=state.get("lecture_delivery_pending",{})
	var voice: Dictionary=speech.presentations.get(ROOM,{})
	var note: Dictionary=state.get("lecture_board_note",{})
	var route: Dictionary=faculty.classroom_routes.get(ROOM,{})
	var now:=Time.get_ticks_msec()
	return {"ai_waiting":bool(state.get("ai_waiting",false)),"ai_status":str(state.get("ai_status","")),"assessment_status":str(state.get("assessment_status","")),
		"wait_age_ms":maxi(0,now-int(state.get("ai_wait_started",now))),"generation":int(state.get("_lecture_generation",0)),"provider_busy":bool(game.host_openai.busy),"provider_requests":game.host_openai.active_requests.size(),
		"delivery":{"serial":int(pending.get("serial",0)),"action":str(pending.get("action",{}).get("type","")),"segment":int(pending.get("segment",-1))},
		"speech":{"active":speech.active.has(ROOM),"presenting":speech.presentations.has(ROOM),"serial":int(voice.get("serial",0)),"remaining_ms":maxi(0,int(voice.get("until",0))-now),"queued":speech.queued.get(ROOM,[]).size(),"awaiting":speech.awaiting.get(ROOM,{}).get("items",{}).size(),"suspended":speech.suspended.get(ROOM,[]).size()},
		"board":{"segment":int(note.get("segment",-1)),"remaining_seconds":maxf(0.,float(note.get("finish_at",0.))-Time.get_unix_time_from_system()),"paused":note.has("paused_at"),"pause_reasons":state.get("_board_pause_reasons",{}).keys()},
		"route":{"kind":str(route.get("key","")).split(":")[0],"phase":str(route.get("phase","")),"index":int(route.get("index",0)),"remaining_points":maxi(0,route.get("path",[]).size()-int(route.get("index",0)))},
		"questions":{"room_owned":ROOM in faculty.ai_busy.values(),"owners":faculty.question_owners.size(),"queued":faculty.questions.size(),"npc":bool(state.get("npc_voice_question",false)),"formal_npc":bool(game.lecture_classes.formal_class.get("npc_voice_question",false))}}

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
