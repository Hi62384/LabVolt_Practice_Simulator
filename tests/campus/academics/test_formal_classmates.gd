extends SceneTree
const Legacy=preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")
const ROOM:="ety155_lecture"

class SilentFaculty extends Node3D:
	var questions:=0
	func lesson_question_active(_room: String) -> bool:return false
	func generate_character_exchange(_person: Dictionary,_identity: String,_activity: Dictionary,_question: String,_extra: Dictionary) -> Dictionary:
		questions+=1
		return {"line":""}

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
	_test_formal_lab(game,"ELM253","ac_lab")
	_test_formal_lab(game,"ETY155","dc_lab")
	game.queue_free()
	await process_frame
	print("FORMAL_CLASSMATES PASS")
	quit()

func _test_formal_lab(game: Node,course: String,room: String) -> void:
	var school: Node=game.school
	var rooms: Node=game.lecture_classes
	var students: Node=rooms.classroom_students
	var started: Dictionary=school.start_activity({"mode":"Course","course_id":course,"kind":"lab","week":1,"difficulty":0,"ai_teaching":false})
	assert(started.get("ok",false),"Formal lab could not start: "+str(started))
	assert(school.activity.get("ordinary_lab",false) and not school.activity.get("ordinary_lecture",true))
	var practical: Dictionary=school.project.get("practical",{}).duplicate(true)
	var center: Vector3=game.campus.registry.vector(school.activity.room.center)
	game.player.global_position=center
	game.session.poses[1]={"position":center}
	var now: float=rooms._now()
	rooms._sync_formal_students(now,.2)
	var activity: Dictionary=rooms.formal_class
	assert(activity.get("id","")==school.assessment_id and activity.get("kind","")=="lab")
	assert(activity.get("ordinary_lab",false) and not activity.get("ordinary_lecture",true))
	assert(not activity.get("classmates",{}).is_empty(),"Formal lab omitted persisted NPC students")
	assert(activity.classmates.values().all(func(member):return member.get("standing",false)),"Lab students lost practical-room placement")
	var member: Dictionary=activity.classmates.values()[0]
	member.arrival=now-1.;member.arrived=true;member.seated=true;member.position=member.seat
	school.phase="lesson"
	rooms._sync_formal_students(now+1.,.2)
	rooms._publish_formal_students()
	assert(rooms.activity_for_room(room)==activity and rooms.formal_public.get("room","")==room)
	assert(not students.visible_member(room,str(activity.id),str(member.profile.id)).is_empty())
	students.render(room,{room:rooms.formal_public},.1)
	assert(students.models.has(str(activity.id)+":"+str(member.profile.id)),"Formal lab NPC has no model")
	var participants: Array=game.faculty._lecture_participants(room,school.activity)
	assert(participants.any(func(person):return person.get("npc",false) and person.id==member.profile.id),"Formal lab NPC cannot participate in teaching")
	var event_activity: Dictionary=school.classroom_event_activity(room)
	assert(event_activity.get("kind","")=="lab" and event_activity.get("classmates",{}).has(member.profile.id),"Lab event context lost classroom students")
	assert(rooms._stage(event_activity).is_empty(),"Formal events bypassed the curriculum release gate")
	assert(game.faculty._curriculum_ready(room,school.activity,school.presentation,true))
	event_activity=school.classroom_event_activity(room)
	var event_stage: Dictionary=rooms._stage(event_activity)
	var lesson_stage: Dictionary=school.teaching_stage()
	assert(not event_stage.is_empty() and int(event_stage.get("count",0))>1,"Formal event director lost the accepted curriculum and suppressed every boundary event")
	assert(event_stage.get("required_fact_ids",[])==lesson_stage.get("required_fact_ids",[]) and event_stage.get("count",0)==lesson_stage.get("count",0),"Formal event director and teacher disagree on the current curriculum")
	school.activity.lecture_segment=1
	assert(int(rooms._stage(school.classroom_event_activity(room)).get("index",-1))==1,"Formal event context kept a stale segment")
	school.activity.lecture_segment=0
	var accepted_curriculum: Variant=school.activity.lecture_curriculum
	school.activity.erase("lecture_curriculum")
	assert(rooms._stage(school.classroom_event_activity(room)).is_empty(),"Formal event context retained a withdrawn curriculum")
	school.activity.lecture_curriculum=accepted_curriculum
	school.classroom_event_activity(room)
	rooms._sync_formal_students(now+2.,.2)
	var actual_faculty: Node=game.faculty
	var silent:=SilentFaculty.new()
	member.action="raising hand"
	game.faculty=silent
	rooms._hand_turn(room,activity,now+45.)
	game.faculty=actual_faculty
	assert(silent.questions==1 and not activity.get("npc_voice_question",false),"Lab hand raise never reached the character question path or failed to release silence")
	silent.free()
	school.advance(0.)
	assert(school.phase=="lesson","Uncovered lab instruction advanced to assessment")
	assert(school.project.get("practical",{})==practical,"NPC participation changed the practical grading contract")
	# Exams and extra practical slots do not opt into ordinary lab teaching.
	# The same authoritative policy flag must remove the instructional roster.
	school.activity.ordinary_lab=false
	rooms._sync_formal_students(now+2.,.2)
	students.seating._process(.2)
	assert(rooms.formal_class.is_empty(),"Non-instructional lab acquired an ordinary classroom roster")
	assert(game.chairs.all(func(chair):return str(chair.npc_class)!=str(activity.id)))
	school.phase="complete"
