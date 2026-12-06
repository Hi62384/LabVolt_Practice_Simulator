extends SceneTree

const GroundedPractice=preload("res://tests/campus/academics/grounded_practice_fixture.gd")
const Completed=preload("res://tests/campus/academics/completed_lecture_fixture.gd")
const ROOM := "ety155_lecture"
var game: Node
var deadline: int

func _initialize() -> void:
	create_timer(120.0).timeout.connect(func():
		push_error("PAPER REJOIN WATCHDOG TIMEOUT")
		quit(1))
	call_deferred("run")
func check(condition: bool,label: String) -> bool:
	if condition:return true
	push_error("PAPER REJOIN FAILED: "+label);quit(1)
	return false
func until(check: Callable,label: String) -> bool:
	while Time.get_ticks_msec()<deadline:
		if check.call():return true
		await create_timer(.05).timeout
	push_error("EVENT REJOIN TIMEOUT "+label);quit(1);return false

func run() -> void:
	var host: bool=OS.get_cmdline_user_args()[0]=="host"
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for i in 4:await process_frame
	game.front.entered()
	deadline=Time.get_ticks_msec()+110000
	var classes=game.lecture_classes
	var school=game.school
	var desk: Vector3=classes.signs[ROOM].desk
	# Use the director's event reservation, including unattended-clock recovery.
	var service: Node=classes.classroom_events.service
	if host:
		if game.session.host_game("Host",26310)!=OK:quit(1);return
		print("PAPER_REJOIN_HOST_READY")
		if not await until(func():return game.session.roster.size()==2 and school.identities.size()==2,"identity"):return
		var old_peer: int=game.session.roster.keys().filter(func(id):return id!=1)[0]
		var identity: String=str(school.identities[old_peer])
		if not await until(func():return classes._position(old_peer).distance_to(desk)<.6,"desk"):return
		game.faculty.lecture_clock=-100000.
		if not check(classes._start(ROOM,{"kind":"lecture","course_id":"ETY155","week":1,"difficulty":0,"npc_student_count":0})=="","Start ordinary lecture"):return
		var activity: Dictionary=classes.classes[ROOM]
		activity.phase="lesson";activity.deadline=classes._now()+180.0;classes._publish()
		if not await until(func():return activity.students.has(identity),"attendance"):return
		print("EVENT_REJOIN_HOST_ATTENDANCE")
		if not check(GroundedPractice.prepare(activity),"Prepare a validated question from completed teaching callbacks"):return
		if not check(service.start(ROOM,classes._now(),[],"practice"),"Start grounded practice"):return
		print("EVENT_REJOIN_HOST_STARTED")
		var id: String=service.rooms[ROOM].round.event_id
		if not await until(func():return not game.session.roster.has(old_peer),"disconnect"):return
		print("EVENT_REJOIN_HOST_DISCONNECTED")
		var saved_pose: Dictionary=activity.students[identity].get("reconnect_pose",{})
		print("Reconnect snapshot: ",saved_pose.get("position",Vector3.INF)," desk: ",desk)
		if not check(saved_pose.get("position") is Vector3,"Host captured the in-room pose before removing the old peer"):return
		for poll in 3:
			service.sync_roster(ROOM,classes._now())
			if not check(service.lifecycle.states[id].phase=="interrupted","Disconnect interrupts event on every roster check"):return
		if not check(service.perform(old_peer,ROOM,activity.id,id,"hand",true,classes._now())=="denied","Disconnected identity is denied"):return
		if not await until(func():return game.session.roster.size()==2,"reconnect"):return
		print("EVENT_REJOIN_HOST_RECONNECTED")
		var new_peer: int=game.session.roster.keys().filter(func(peer):return peer!=1)[0]
		if not await until(func():return str(school.identities.get(new_peer,""))==identity,"authenticated identity restored"):return
		print("After authentication: position=",classes._position(new_peer)," epoch=",game.session.pose_epochs.get(new_peer,0)," pending snapshot=",activity.students[identity].has("reconnect_pose"))
		if not await until(func():return classes._position(new_peer).distance_to(desk)<.6 and int(game.session.pose_epochs.get(new_peer,0))>0,"host-authoritative classroom pose restored"):return
		var restored_epoch: int=game.session.pose_epochs[new_peer]
		classes._restore_classroom_peer(new_peer,identity)
		if not check(game.session.pose_epochs[new_peer]==restored_epoch and not activity.students[identity].has("reconnect_pose"),"Repeated authentication notification cannot replay a consumed pose"):return
		print("EVENT_REJOIN_HOST_RESTORED")
		service.sync_roster(ROOM,classes._now())
		if not check(new_peer!=old_peer and activity.students[identity].peer==new_peer,"Reconnect retains identity with new peer"):return
		if not check(service.lifecycle.states[id].phase=="active","Reconnect resumes event: "+str(service.lifecycle.states[id])):return
		if not check(service.perform(old_peer,ROOM,activity.id,id,"hand",true,classes._now())=="denied","Stale peer remains denied"):return
		if not check(service.perform(new_peer,ROOM,activity.id,id,"hand",true,classes._now())=="accepted","Rebound peer can raise hand"):return
		service.publish(ROOM,classes._now())
		await create_timer(.5).timeout
		if not check(Completed.deliver(activity),"Assessment uses completed teaching callbacks"):return
		if not check(classes._begin_assignment(ROOM,activity),"Ready assessment starts after coverage"):return
		service.tick(classes._now())
		if not check(service.rooms.is_empty() and service.lifecycle.reservations.is_empty(),"Assessment releases event resources"):return
		var student: Dictionary=activity.students[identity]
		if not check(student.paper>0,"Assessment paper was issued"):return
		var paper_id: int=student.paper
		if not check(school.papers[paper_id].project.get("assessment_source","")=="trusted_offline","Explicit offline paper source"):return
		var assessment_deadline: float=activity.deadline
		if not check(absf(assessment_deadline-classes._now()-1200.)<1.,"Full timer begins after usable paper"):return
		school.papers[paper_id].answers["0"]="saved before reconnect"
		school.broadcast()
		classes._publish()
		# Exercise the other legal callback order on the second reconnect:
		# enrollment already rebound before the pose-restoration listener runs.
		school.identity_registered.disconnect(classes._restore_classroom_peer)
		school.identity_registered.connect(func(peer: int,token: String):
			if token==identity and peer!=new_peer:student.peer=peer)
		school.identity_registered.connect(classes._restore_classroom_peer)
		print("PAPER_ISSUED ",paper_id)
		if not await until(func():return not game.session.roster.has(new_peer),"second disconnect"):return
		var records: Array=school.archive[identity].values().filter(func(record):return record.get("assessment_id","")==activity.id)
		if not check(not student.done and records.size()==1 and not records[0].has("score"),"Disconnect preserves ungraded official enrollment"):return
		if not await until(func():
			var returning: Variant=school.identities.find_key(identity)
			return returning!=null and int(returning)!=new_peer and school.papers[paper_id].owner==returning
		,"paper owner rebind"):return
		var returning_peer: int=int(school.identities.find_key(identity))
		if not check(classes._position(returning_peer).distance_to(desk)<.6 and int(game.session.pose_epochs.get(returning_peer,0))>0,"Second reconnect restores the classroom pose even after enrollment rebind"):return
		if not check(school.papers[paper_id].answers["0"]=="saved before reconnect","Reconnect preserves saved answer"):return
		if not check(activity.deadline==assessment_deadline,"Reconnect does not restart timer"):return
		await create_timer(1).timeout
		print("PAPER_REJOIN_HOST PASS")
		await create_timer(2).timeout
	else:
		var current_event:=[{}]
		service.view_received.connect(func(_room: String,snapshot: Dictionary):
			current_event[0]=snapshot)
		if game.session.join_game("127.0.0.1","Student",26310)!=OK:quit(1);return
		if not await until(func():
			game.player.global_position=desk;game.session.send_pose({"position":desk})
			return classes.public_classes.get(ROOM,{}).get("phase","")=="lesson"
		,"lesson"):return
		classes._send("sign",ROOM,{})
		if not await until(func():return classes.public_classes.get(ROOM,{}).get("signed",false),"signed"):return
		if not await until(func():return not current_event[0].is_empty(),"event view"):return
		var event_id: String=current_event[0].event_id
		var old_peer: int=game.multiplayer.get_unique_id()
		game.session.leave()
		current_event[0]={}
		await create_timer(.8).timeout
		if game.session.join_game("127.0.0.1","Student",26310)!=OK:quit(1);return
		# The new peer must receive the host's saved pose; do not force the
		# player to the desk or bypass the movement limiter on reconnect.
		if not await until(func():
			return (game.session.roster.size()==2 and game.multiplayer.get_unique_id()!=old_peer
				and game.player.global_position.distance_to(desk)<.6
				and current_event[0].get("event_id","")==event_id)
		,"same event and host-restored pose on the new peer"):return
		var papers:=func()->Array:
			return school.papers.values().filter(func(p):return p.get("owner",0)==game.multiplayer.get_unique_id() and p.get("answers",{}).get("0","")=="saved before reconnect")
		if not await until(func():return not papers.call().is_empty(),"issued paper with answer"):return
		var paper_id: int=papers.call()[0].id
		var known_peer: int=game.multiplayer.get_unique_id()
		game.session.leave()
		await create_timer(.8).timeout
		if game.session.join_game("127.0.0.1","Student",26310)!=OK:quit(1);return
		if not await until(func():
			var paper: Dictionary=school.papers.get(paper_id,{})
			return game.multiplayer.get_unique_id()!=known_peer and game.player.global_position.distance_to(desk)<.6 and paper.get("owner",0)==game.multiplayer.get_unique_id() and paper.get("answers",{}).get("0","")=="saved before reconnect"
		,"same paper and answer after second reconnect"):return
		print("PAPER_REJOIN_CLIENT PASS")
		await create_timer(4).timeout
	game.session.leave();await create_timer(.2).timeout
	game.queue_free();await process_frame;quit(0)
