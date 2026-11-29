extends SceneTree

const School=preload("res://scripts/school_session.gd")
const RoomClasses=preload("res://scripts/campus/academics/class_start/room_classes.gd")
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Events=preload("res://scripts/campus/academics/classroom_events/controller.gd")
const EventService=preload("res://scripts/campus/academics/classroom_events/service.gd")
const ROOM="ety155_lecture"

class SessionFixture extends Node:
	var online:=true
	var roster: Dictionary={1:{}}
	var poses: Dictionary={}
	func peer_connected_now(peer: int) -> bool:return roster.has(peer)

class RegistryFixture extends RefCounted:
	func room_contains(room: String,point: Vector3) -> bool:return room==ROOM and point.distance_to(Vector3.ZERO)<2.

class StudentsFixture extends Node3D:
	func snapshot(_activity: Dictionary,_now: float) -> Dictionary:return {}

class FacultyFixture extends Node:
	var announcements:=0
	func present_class_intention(_room: String,_teacher: String,_line: String) -> void:
		announcements+=1

class GameFixture extends Node:
	var session:=SessionFixture.new()
	var player:=Node3D.new()
	var campus: Dictionary={"registry":RegistryFixture.new()}
	var school:=School.new()
	var classes:=RoomClasses.new()
	var lecture_classes: Node=classes
	var faculty:=FacultyFixture.new()
	func _ready() -> void:
		school.name="School"
		school.game=self
		classes.name="RoomClasses"
		classes.game=self
		classes.school=school
		classes.classroom_students=StudentsFixture.new()
		add_child(session)
		add_child(player)
		add_child(faculty)
		add_child(school)
		add_child(classes)
		classes.add_child(classes.classroom_students)
		school.set_process(false)
		classes.set_process(false)

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var host:=GameFixture.new()
	host.name="Host"
	var guest:=GameFixture.new()
	guest.name="Guest"
	root.add_child(host)
	root.add_child(guest)
	var server:=ENetMultiplayerPeer.new()
	var port:=51507
	if server.create_server(port,1)!=OK:
		fail("Host could not bind the test port.")
		return
	var client:=ENetMultiplayerPeer.new()
	if client.create_client("127.0.0.1",port)!=OK:
		fail("Client could not start.")
		return
	var host_api:=MultiplayerAPI.create_default_interface()
	var guest_api:=MultiplayerAPI.create_default_interface()
	set_multiplayer(host_api,host.get_path())
	set_multiplayer(guest_api,guest.get_path())
	host_api.multiplayer_peer=server
	guest_api.multiplayer_peer=client
	if not await until(func():return host_api.get_peers().size()==1):
		fail("Client did not connect.")
		return
	var peer:=int(host_api.get_peers()[0])
	host.session.roster[peer]={}
	host.session.poses[peer]={"position":Vector3.ZERO}
	host.school.identities[peer]="guest"
	var presentation:={"stages":[
		{"title":"Current","class_objective":"concept","text":"Charge flow","duration_seconds":30.},
		{"title":"Voltage","class_objective":"concept","text":"Potential difference","duration_seconds":30.}]}
	var activity:={"id":"room-class","course":"ETY155","course_id":"ETY155","kind":"lecture","title":"Circuit quantities",
		"phase":"lesson","week":1,"difficulty":0,"room":{"number":"M201","id":ROOM},"students":{"guest":{"peer":peer}},
		"teaching":presentation,"deadline":host.classes._now()+420.,"ai_teaching":true}
	host.classes.classes[ROOM]=activity
	host.classes._publish()
	if not await until(func():return guest.classes.public_classes.get(ROOM,{}).get("stage",{}).get("title","")=="Current"):
		fail("The room-started lesson did not release the initial stage.")
		return
	activity.lecture_completed_segment=0
	Plan.advance_coverage(activity,presentation)
	host.classes._publish()
	if not await until(func():return guest.classes.public_classes[ROOM].get("stage",{}).get("title","")=="Voltage"):
		fail("The next room-started stage did not reach the client.")
		return
	host.classes.classes.clear()
	host.classes._publish()
	host.school.mode="Class"
	host.school.phase="lesson"
	host.school.assessment_id="formal-class"
	host.school.presentation=presentation
	host.school.activity=activity.duplicate(true)
	host.school.activity.lecture_segment=0
	host.school.class_students={"guest":{"done":false}}
	host.school.broadcast()
	if not await until(func():return guest.school.teaching_stage().get("title","")=="Current"):
		fail("The formal lesson did not release the initial stage.")
		return
	if guest.school.presentation.stages.size()!=1:
		fail("The formal snapshot exposed future stages.")
		return
	Plan.advance_coverage(host.school.activity,presentation)
	host.school.broadcast()
	if not await until(func():return guest.school.teaching_stage().get("title","")=="Voltage"):
		fail("The next formal stage did not reach the client.")
		return
	if guest.school.class_progress_label()!="Lesson · Segment 2 / 2":
		fail("The client did not display the current segment.")
		return
	host.school.activity.assessment_status="Preparing the assessment…"
	host.school.broadcast()
	if not await until(func():return guest.school.class_progress_label()=="Preparing the assessment…"):
		fail("The client did not display assessment preparation.")
		return
	if not verify_break(host,activity):
		fail("Stanley’s break did not pause and resume the lecture exactly once.")
		return
	if "benchmark" in OS.get_cmdline_user_args():benchmark_formal_snapshots(host.school)
	print("LECTURE_STAGE_NETWORK PASS")
	quit()

func benchmark_formal_snapshots(school: Node) -> void:
	var assignment: Dictionary=school.course_bridge.generate("ETY155",1,"lecture",2,1214)
	school.project=assignment
	school.presentation=Plan.build(school.course_bridge.lesson_for_assignment(assignment,420.),{},1214)
	school.activity.erase("assessment_status")
	for coverage_driven in [false,true]:
		school.activity.ai_teaching=coverage_driven
		var samples: Array[int]=[]
		var total_bytes:=0
		for sample in 21:
			var start:=Time.get_ticks_usec()
			var bytes:=0
			for repeat in 32:
				for recipient in [2,3,4,5]:
					bytes+=var_to_bytes(school._public_state(recipient)).size()
			if sample>0:
				samples.append(Time.get_ticks_usec()-start)
				total_bytes+=bytes
		samples.sort()
		print("LECTURE_SNAPSHOT_BENCHMARK coverage=%s median_us=%.2f bytes_per_peer=%.1f"%[
			str(coverage_driven),float(samples[10])/128.,float(total_bytes)/(128.*samples.size())])

func verify_break(host: GameFixture, prior_activity: Dictionary) -> bool:
	var events:=Events.new()
	var service:=EventService.new()
	events.game=host
	events.service=service
	events.enabled=true
	events.add_child(service)
	host.add_child(events)
	events.set_process(false)
	var activity:=prior_activity.duplicate(true)
	activity.teacher="stanley"
	activity.lecture_segment=0
	var rng:=RandomNumberGenerator.new()
	for candidate in 100:
		activity.id="break-%d"%candidate
		rng.seed=hash([activity.id,0,activity.teacher])
		if rng.randf()<.26:break
	var started:=events.teaching_boundary(ROOM,activity,100.)
	var holding:=events.teaching_boundary(ROOM,activity,119.9)
	var resumed:=not events.teaching_boundary(ROOM,activity,120.)
	return started and holding and resumed and host.faculty.announcements==1 and events.teaching_break_remaining(str(activity.id),120.)==0.

func until(check: Callable) -> bool:
	var deadline:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<deadline:
		if check.call():return true
		await create_timer(.03).timeout
	return false

func fail(message: String) -> void:
	push_error(message)
	quit(1)
