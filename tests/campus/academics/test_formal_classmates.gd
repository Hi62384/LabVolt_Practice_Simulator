extends SceneTree
const Legacy=preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")
const ROOM:="ety155_lecture"

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var game: Node=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for i in 4:await process_frame
	game.front.entered()
	game.faculty.set_process(false);game.lecture_classes.set_process(false);game.school.set_process(false)
	var rooms: Node=game.lecture_classes
	var students: Node=rooms.classroom_students
	Legacy.seed(students.population,24)
	var desk: Vector3=rooms.signs[ROOM].desk
	game.player.global_position=desk
	game.session.poses[1]={"position":desk}
	var started: Dictionary=game.school.start_activity({"mode":"Course","course_id":"ETY155","kind":"lecture","week":1,"difficulty":0,"ai_teaching":true,"lecture_room":ROOM})
	assert(started.get("ok",false))
	game.player.global_position=desk
	game.session.poses[1]={"position":desk}
	var now: float=rooms._now()
	rooms._sync_formal_students(now,.2)
	var activity: Dictionary=rooms.formal_class
	assert(activity.get("id","")==game.school.assessment_id and activity.phase=="arrival")
	assert(not activity.classmates.is_empty())
	assert(rooms.activity_for_room(ROOM)==activity)
	var member: Dictionary=activity.classmates.values()[0]
	member.arrival=now-1.;member.arrived=true;member.seated=true;member.position=member.seat
	assert(not students.active_member(ROOM,str(activity.id),str(member.profile.id)).is_empty())
	assert(not students.seating._member(students.seating.chair_for(str(member.seat_id))).is_empty())
	game.school.phase="lesson"
	rooms._sync_formal_students(now+1.,.2)
	rooms._publish_formal_students()
	assert(rooms.formal_public.get("id","")==activity.id and not rooms.formal_public.classmates.is_empty())
	assert(not students.visible_member(ROOM,str(activity.id),str(member.profile.id)).is_empty())
	students.render(ROOM,{ROOM:rooms.formal_public},.1)
	assert(students.models.has(str(activity.id)+":"+str(member.profile.id)))
	game.school.phase="assignment"
	game.school.remaining=60.
	game.school.assessment_deadline=Time.get_unix_time_from_system()+60.
	rooms._sync_formal_students(now+2.,.2)
	assert(member.get("academic_due",0.)>now)
	for student in game.school.class_students.values():student.done=true
	game.school.advance(0.)
	assert(game.school.phase=="assignment" and game.school.remaining>0.)
	for classmate in activity.classmates.values():students._assessment_step(activity,classmate,now+120.)
	assert(students.assessment_finished(activity))
	game.school.advance(0.)
	assert(game.school.phase=="complete")
	rooms._sync_formal_students(now+3.,.2)
	students.seating._process(.2)
	assert(rooms.formal_class.is_empty())
	assert(game.chairs.all(func(chair):return str(chair.npc_class)!=str(activity.id)))
	game.queue_free()
	await process_frame
	print("FORMAL_CLASSMATES PASS")
	quit()
