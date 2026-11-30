extends SceneTree

const ROOM:="ety155_lecture"
var game: Node
var deadline: int
var use_explanations:=false
var use_classmates:=false
var use_authored:=false

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var host:=args[0]=="host"
	var assessment_only: bool="assessment" in args
	var use_provider: bool="provider" in args
	var room_start: bool="room" in args
	use_explanations="explanations" in args
	use_classmates="classmates" in args
	use_authored="authored" in args
	game=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for i in 4:await process_frame
	game.front.entered()
	var school: Node=game.school
	var desk: Vector3=game.lecture_classes.signs[ROOM].desk
	deadline=Time.get_ticks_msec()+155000
	if host:
		if use_classmates:preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd").seed(game.lecture_classes.classroom_students.population,24)
		if use_provider and not configure_provider():
			fail("Local provider fixture configuration failed.")
			return
		if game.session.host_game("Host",26370)!=OK:
			fail("Host could not start.")
			return
		print("FORMAL_LECTURE_HOST_READY")
		if not await until(func():return school.identities.size()==2 and game.session.roster.size()==2,"client identity"):return
		var peer: int=game.session.roster.keys().filter(func(id):return id!=1)[0]
		if room_start:
			if not await run_room_host(peer,desk):return
			print("FORMAL_LECTURE_HOST PASS")
			await create_timer(3.).timeout
			game.session.leave()
			quit()
			return
		var started: Dictionary=school.start_activity({"mode":"Course","course_id":"ETY155","kind":"lecture","week":1,"difficulty":0,"lecture_room":ROOM,"ai_teaching":true})
		if not started.ok:
			fail(str(started.get("error","Formal class failed to start.")))
			return
		if not await until(func():return game.lecture_classes._inside(peer,ROOM),"client arrives"):return
		game.player.global_position=desk
		school.class_start.deadline_usec=Time.get_ticks_usec()
		if not await until(func():return school.phase=="lesson","host starts teaching"):return
		if assessment_only:print("FORMAL_LECTURE_ASSESSMENT_TEST_LESSON")
		if use_classmates and not await until(func():return not game.lecture_classes.formal_class.get("classmates",{}).is_empty(),"formal NPC roster created"):return
		if assessment_only:
			# Exercise the real assessment transition without waiting for narration in this focused run.
			if use_provider and not await until(func():return school.activity.get("lecture_curriculum","")=="generated","generated curriculum ready"):return
			print("FORMAL_LECTURE_ASSESSMENT_TEST_CURRICULUM")
			var final_segment: int=school.presentation.stages.size()-1
			school.activity.lecture_segment=final_segment
			school.activity.lecture_completed_segment=final_segment
		else:
			if not await until(func():return int(school.activity.get("lecture_segment",0))>=1,"host completes a teaching segment"):return
			print("FORMAL_LECTURE_FIRST_SEGMENT_COMPLETE")
		# The lecture is coverage-driven; its old estimated duration is not a deadline.
		deadline=Time.get_ticks_msec()+(90000 if assessment_only else 600000)
		if not await until(func():return school.phase=="assignment","curriculum completes"):return
		if assessment_only:print("FORMAL_LECTURE_ASSESSMENT_TEST_STARTED")
		if use_provider and (school.activity.get("lecture_curriculum","")!="generated" or school.project.get("assessment_focus","")!=preload("res://scripts/campus/academics/ai_assessment_plan.gd").FOCUS.evidence):
			fail("The class did not use the generated curriculum and assessment.")
			return
		if use_authored and (not school.project.get("ai_authored_assessment",false) or school.project.questions.size()<5):
			fail("The generated lecture assessment did not use the authored question set.")
			return
		if absf(float(school.remaining)-1200.)>5.:
			fail("Formal lecture assessment did not start with twenty minutes.")
			return
		if not await until(func():return not assessment_for(peer).is_empty(),"client paper issued"):return
		var paper:=assessment_for(peer)
		if not await until(func():return str(paper.answers.get("0",""))=="1","client answer recorded"):return
		if use_provider and not await verify_diagram_answer(paper):return
		if use_explanations:
			if not await verify_explanation_answer(paper):return
			if not await until(func():return not paper.mark.is_empty(),"written assessment graded"):return
			if not verify_explanation_mark(paper):return
		else:school._mark(paper,false)
		if paper.mark.is_empty():
			fail("Formal lecture assessment did not produce a grade.")
			return
		if use_classmates and not await until(func():return not game.lecture_classes.formal_class.get("classmates",{}).is_empty() and game.lecture_classes.classroom_students.assessment_finished(game.lecture_classes.formal_class),"formal NPC assessments submitted"):return
		print("FORMAL_LECTURE_HOST PASS")
		await create_timer(3.).timeout
	else:
		if game.session.join_game("127.0.0.1","Student",26370)!=OK:
			fail("Client could not join.")
			return
		if room_start:
			if not await run_room_client(desk):return
			print("FORMAL_LECTURE_CLIENT PASS")
			game.session.leave()
			quit()
			return
		if not await until(func():return school.phase=="travel","formal class announced"):return
		if not await until(func():
			game.player.global_position=desk
			game.session.send_pose({"position":desk})
			return school.phase=="assignment" if assessment_only else school.phase=="lesson" and not school.teaching_stage().is_empty()
		,"formal lecture stage received"):return
		if not assessment_only and not await until(func():return int(school.teaching_stage().get("index",-1))>=1,"formal lecture advances"):return
		if use_classmates:
			if not await until(func():return not game.lecture_classes.formal_public.get("classmates",[]).is_empty(),"formal NPC roster received"):return
			if assessment_only:print("FORMAL_LECTURE_ASSESSMENT_TEST_ROSTER")
			for member in game.lecture_classes.formal_public.classmates:
				if member.get("public_profile",{}).has("memories") or member.get("public_profile",{}).has("relationships"):
					fail("The NPC snapshot exposed private character data.")
					return
		deadline=Time.get_ticks_msec()+(90000 if assessment_only else 600000)
		if not await until(func():return school.phase=="assignment" and not assessment_for(game.multiplayer.get_unique_id()).is_empty(),"formal assessment delivered"):return
		if assessment_only:print("FORMAL_LECTURE_ASSESSMENT_TEST_RECEIVED")
		var issued:=assessment_for(game.multiplayer.get_unique_id())
		if issued.project.questions.is_empty() or issued.project.questions.any(func(question):return question.has("answer") or question.has("rubric")):
			fail("Client did not receive a usable assessment without its answer key.")
			return
		var chair_index:=nearest_available_chair(issued.position)
		if chair_index<0:
			fail("No classroom chair is available for the assessment.")
			return
		# Carry the issued paper to the seat. NPC classmates may occupy the
		# closest chairs, so the remaining seat can be outside desk reach.
		var peer:=game.multiplayer.get_unique_id()
		var held_id: int=school.held(peer)
		if assessment_only:print("FORMAL_LECTURE_PAPER_DEBUG issued=",issued.id," held=",issued.get("held",false)," other=",held_id," position=",issued.position)
		if held_id!=0 and held_id!=int(issued.id):
			school.request({"op":"stow","id":held_id})
			if not await until(func():return school.held(peer)==0,"previous document stowed"):return
			if assessment_only:print("FORMAL_LECTURE_PAPER_DEBUG stowed")
		if not issued.get("held",false):
			var pickup_deadline:=Time.get_ticks_msec()+12000
			while Time.get_ticks_msec()<pickup_deadline and not assessment_for(peer).get("held",false):
				game.player.global_position=issued.position-Vector3(0.,.85,0.)
				game.session.send_pose({"position":game.player.global_position})
				await create_timer(.4).timeout
				school.request({"op":"pickup","id":issued.id})
				await create_timer(.6).timeout
			if not assessment_for(peer).get("held",false):fail("Could not pick up the assessment");return
		if assessment_only:print("FORMAL_LECTURE_ASSESSMENT_TEST_PAPER_HELD")
		if not await claim_chair(chair_index):return
		if assessment_only:print("FORMAL_LECTURE_ASSESSMENT_TEST_SEATED")
		school.request({"op":"answer","id":issued.id,"key":"0","value":"1"})
		if use_provider and not submit_diagram_answer(issued):return
		if use_explanations and not submit_explanation(issued):return
		if not await until(func():return school.gradebook.values().any(func(record):return str(record.get("assessment_id",""))==school.assessment_id),"formal grade delivered"):return
		if use_explanations:
			if not await until(func():return not assessment_for(game.multiplayer.get_unique_id()).get("mark",{}).is_empty(),"graded sheet returned"):return
			if not verify_explanation_mark(assessment_for(game.multiplayer.get_unique_id())):return
		print("FORMAL_LECTURE_CLIENT PASS")
	game.session.leave()
	game.queue_free()
	await process_frame
	quit()

func assessment_for(peer: int) -> Dictionary:
	for paper: Dictionary in game.school.papers.values():
		if int(paper.get("owner",0))==peer and not paper.get("lesson",true) and str(paper.get("assessment_id",""))==game.school.assessment_id:return paper
	return {}

func run_room_host(peer: int,desk: Vector3) -> bool:
	var classes: Node=game.lecture_classes
	var school: Node=game.school
	if not await until(func():return classes._inside(peer,ROOM) and classes._position(peer).distance_to(desk)<.7,"client arrives at the room sign-in desk"):return false
	game.player.global_position=desk
	classes._send("start",ROOM,{"kind":"lecture","course_id":"ETY155","week":1,"difficulty":0})
	if not classes.classes.has(ROOM):
		fail("Could not start the lecture from the classroom desk.")
		return false
	var activity: Dictionary=classes.classes[ROOM]
	var identity: String=school.identities[peer]
	if not await until(func():return activity.students.has(identity),"client signs room attendance"):return false
	print("ROOM_LECTURE_ATTENDANCE_ACCEPTED")
	activity.deadline=classes._now()
	if not await until(func():return int(activity.get("lecture_segment",0))>=1,"room lecture advances"):return false
	print("ROOM_LECTURE_FIRST_SEGMENT_COMPLETE")
	deadline=Time.get_ticks_msec()+600000
	if not await until(func():return activity.phase=="assignment","room assessment starts"):return false
	print("ROOM_LECTURE_ASSESSMENT_STARTED")
	var student: Dictionary=activity.students[identity]
	if activity.get("lecture_curriculum","")!="generated" or int(student.paper)<=0 or absf(float(activity.deadline)-classes._now()-1200.)>5.:
		fail("Room lecture did not use its generated curriculum and deliver a twenty-minute assessment.")
		return false
	var paper: Dictionary=school.papers[student.paper]
	if use_authored and (not paper.project.get("ai_authored_assessment",false) or paper.project.questions.size()<5):
		fail("The room lecture did not use the authored question set.")
		return false
	if not await until(func():return str(paper.answers.get("0",""))=="1","room client answer accepted"):return false
	if not await verify_diagram_answer(paper):return false
	if use_explanations:
		if not await verify_explanation_answer(paper):return false
		if not await until(func():return not paper.mark.is_empty(),"room written assessment graded"):return false
		if not verify_explanation_mark(paper):return false
	else:
		school._mark(paper,false)
		classes.paper_submitted(paper)
	if paper.mark.is_empty():
		fail("Room assessment did not produce a grade.")
		return false
	if use_classmates and not await until(func():return not activity.get("classmates",{}).is_empty() and classes.classroom_students.assessment_finished(activity),"room NPC assessments submitted"):return false
	return true

func run_room_client(desk: Vector3) -> bool:
	var classes: Node=game.lecture_classes
	var school: Node=game.school
	if not await until(func():
		game.player.global_position=desk
		game.session.send_pose({"position":desk})
		return classes.public_classes.get(ROOM,{}).get("phase","")=="arrival"
	,"room class announced"):return false
	var sign_deadline:=Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<sign_deadline and not classes.public_classes.get(ROOM,{}).get("signed",false):
		game.player.global_position=desk
		game.session.send_pose({"position":desk})
		await create_timer(.4).timeout
		classes._send("sign",ROOM,{})
		await create_timer(.6).timeout
	if not classes.public_classes.get(ROOM,{}).get("signed",false):
		fail("Host did not confirm room attendance.")
		return false
	if not await until(func():return int(classes.public_classes.get(ROOM,{}).get("stage",{}).get("index",-1))>=1,"client receives room lecture segment"):return false
	deadline=Time.get_ticks_msec()+600000
	var class_id: String=classes.public_classes[ROOM].id
	var peer: int=game.multiplayer.get_unique_id()
	if not await until(func():return not find_room_paper(peer,class_id).is_empty(),"client receives room assessment"):return false
	var paper:=find_room_paper(peer,class_id)
	if paper.project.questions.is_empty() or paper.project.questions.any(func(question):return question.has("answer") or question.has("rubric")):
		fail("Room assessment exposes answers or has no questions.")
		return false
	game.player.global_position=paper.position-Vector3(0.,.85,0.)
	game.session.send_pose({"position":game.player.global_position})
	await create_timer(.4).timeout
	school.request({"op":"answer","id":paper.id,"key":"0","value":"1"})
	if not submit_diagram_answer(paper):return false
	if use_explanations and not submit_explanation(paper):return false
	if not await until(func():return school.gradebook.values().any(func(record):return str(record.get("assessment_id",""))==class_id),"client receives room grade"):return false
	if use_explanations:
		if not await until(func():return not find_room_paper(peer,class_id).get("mark",{}).is_empty(),"room graded sheet returned"):return false
		if not verify_explanation_mark(find_room_paper(peer,class_id)):return false
	return true

func diagram_index(paper: Dictionary) -> int:
	return paper.project.questions.find_custom(func(question: Dictionary):return question.get("diagram",{}).get("kind","")=="netlist")

func submit_diagram_answer(paper: Dictionary) -> bool:
	var index:=diagram_index(paper)
	if index<0 or paper.project.questions[index].has("answer"):
		fail("The guest did not get a circuit diagram question with a private answer key.")
		return false
	game.school.request({"op":"answer","id":paper.id,"key":str(index),"value":"12 V"})
	return true

func verify_diagram_answer(paper: Dictionary) -> bool:
	var index:=diagram_index(paper)
	if index<0:
		fail("The provider did not add the selected circuit question.")
		return false
	if not await until(func():return str(paper.answers.get(str(index),""))=="12 V","circuit answer accepted"):return false
	var result: Dictionary=game.school._objective_grade(paper.project,paper.answers) if use_explanations else game.school.course_bridge.grade(paper.project,paper.answers)
	if not result.get("feedback",[])[index].get("correct",false):
		fail("The host did not mark the verified circuit voltage as correct.")
		return false
	return true

func explanation_index(paper: Dictionary) -> int:
	return paper.project.questions.find_custom(func(question: Dictionary):return question.get("answer_type","")=="explanation")

func submit_explanation(paper: Dictionary) -> bool:
	var index:=explanation_index(paper)
	if index<0 or paper.project.questions[index].has("rubric"):
		fail("The guest did not receive an explanation question with a private rubric.")
		return false
	game.school.request({"op":"answer","id":paper.id,"key":str(index),"value":"A fixture explanation."})
	game.school.request({"op":"submit","id":paper.id})
	return true

func verify_explanation_answer(paper: Dictionary) -> bool:
	var index:=explanation_index(paper)
	if index<0:
		fail("The provider did not create an explanation question.")
		return false
	return await until(func():return str(paper.answers.get(str(index),""))=="A fixture explanation.","written explanation accepted")

func verify_explanation_mark(paper: Dictionary) -> bool:
	var index:=explanation_index(paper)
	var feedback: Array=paper.get("mark",{}).get("feedback",[])
	if index<0 or index>=feedback.size() or not is_equal_approx(float(feedback[index].get("fraction",-1.)),.5):
		fail("The returned written-answer feedback did not contain the fixture's partial credit.")
		return false
	return true

func find_room_paper(peer: int,class_id: String) -> Dictionary:
	for paper: Dictionary in game.school.papers.values():
		if int(paper.get("owner",0))==peer and paper.get("room_class","")==ROOM and str(paper.get("assessment_id",""))==class_id:return paper
	return {}

func configure_provider() -> bool:
	var client: Node=game.host_openai
	if not client.set_local_test_endpoint("http://127.0.0.1:28773/v1"):return false
	if not client.set_session_key("sk-test-12345678901234567890"):return false
	client.tts_enabled=false
	return client.configure("gpt-5.4-mini",800,"",true)==OK

func nearest_available_chair(point: Vector3) -> int:
	var best_distance:=INF
	var index:=-1
	for i in game.chairs.size():
		var chair: Node3D=game.chairs[i]
		if chair.occupant!=0 or chair.reserved_peer!=0 or not chair.npc_occupant.is_empty():continue
		if not game.campus.registry.room_contains(ROOM,chair.global_position):continue
		var distance:=point.distance_squared_to(chair.global_position)
		if distance<best_distance:
			best_distance=distance
			index=i
	return index

func claim_chair(index: int) -> bool:
	var seating_deadline:=Time.get_ticks_msec()+12000
	var chair: Node3D=game.chairs[index]
	while Time.get_ticks_msec()<seating_deadline:
		game.player.global_position=chair.global_position+Vector3(0.,.12,.45)
		game.session.send_pose({"position":game.player.global_position})
		await create_timer(.4).timeout
		game._request_chair(index)
		await create_timer(.6).timeout
		if game.player.seated==chair:return true
	fail("Host did not confirm seating at classroom chair %d (occupant %d)."%[index,int(chair.occupant)])
	return false

func until(check: Callable,label: String) -> bool:
	while Time.get_ticks_msec()<deadline:
		if check.call():return true
		await create_timer(.1).timeout
	fail(label)
	return false

func fail(label: String) -> void:
	var school: Node=game.school
	if "room" in OS.get_cmdline_user_args():
		var room: Dictionary=game.lecture_classes.public_classes.get(ROOM,{})
		var room_stage: Dictionary=room.get("stage",{})
		push_error("ROOM_LECTURE_NETWORK: %s (phase %s, segment %d/%d, status %s)"%[
			label,str(room.get("phase","not started")),int(room_stage.get("index",-1))+1,int(room_stage.get("count",0)),str(room.get("ai_status",""))])
		quit(1)
		return
	var stage: Dictionary=school.teaching_stage()
	push_error("FORMAL_LECTURE_NETWORK: %s (phase %s, segment %d/%d, status %s)"%[
		label,school.phase,int(stage.get("index",-1))+1,int(stage.get("count",0)),
		str(school.activity.get("assessment_status",school.activity.get("ai_status","")))])
	quit(1)
