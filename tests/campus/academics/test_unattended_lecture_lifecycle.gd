extends SceneTree
## Exercises real Main->RoomClasses->Faculty/SchoolSession lifecycle.
## Clock acceleration changes only the host occupancy ledger, not Godot time
## or official paper deadlines. No live provider or physical microphone.
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var game=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for i in 4:await process_frame
	game.front.entered()
	game.player.set_physics_process(false)
	game.host_openai.enabled=false
	game.client_preferences.values.teacher_speech=false
	var classes: Node=game.lecture_classes
	var school: Node=game.school
	var identity: String=school.local_identity
	assert(not identity.is_empty())
	school.identities[1]=identity
	game.session.roster[1]={"name":"Test student"}
	var room:="ety155_lecture"
	var desk: Vector3=classes.signs[room].desk
	game.player.global_position=desk
	var error: String=classes._start(room,{"kind":"lecture","course_id":"ETY155","week":1,"difficulty":0})
	assert(error.is_empty(),"The actual room-started class path must start: "+error)
	var activity: Dictionary=classes.classes[room]
	var class_id:=str(activity.id)
	activity.phase="lesson";activity.deadline=classes._now()+420.;activity.lesson_tick=classes._now()
	classes._publish()
	classes.update_unattended()
	assert(not classes.lecture_paused(room) and classes.human_present(room))
	var stamp: Dictionary=game.faculty.voice_context_stamp(1,room)
	assert(game.faculty.voice_context_stamp_current(1,stamp))
	var original_deadline:=float(activity.deadline)
	var answer_deadline:=Time.get_ticks_msec()+6500
	activity.lecture_answer_until=answer_deadline
	var original_archive: Dictionary=school.archive.duplicate(true)
	# Immediate no-attendee suspension freezes clock and classroom events.
	game.player.global_position=Vector3(9000,9000,9000)
	classes.update_unattended()
	assert(classes.lecture_paused(room) and not classes.human_present(room))
	var paused_stage: Dictionary=classes._stage(activity)
	classes._advance()
	assert(is_equal_approx(float(activity.deadline),original_deadline),"No unattended lesson advancement")
	assert(classes._stage(activity)==paused_stage,"Stage must stay frozen")
	# Reenter before the 120-second deadline, retaining the same class/marks.
	classes.unattended[room].absence_started=classes._now()-60.
	game.player.global_position=desk
	classes.update_unattended()
	assert(not classes.lecture_paused(room))
	assert(str(classes.classes[room].id)==class_id)
	assert(not game.faculty.voice_context_stamp_current(1,stamp),"A resumed lecture must never revive a pre-suspension turn")
	assert(game.faculty.voice_context_stamp_current(1,game.faculty.voice_context_stamp(1,room)))
	assert(absf(float(activity.deadline)-original_deadline-60.)<1.)
	assert(absf(float(activity.lecture_answer_until)-answer_deadline-60000.)<100.,"The room answer window must survive an absence")
	assert(school.archive==original_archive,"Suspending and resuming cannot change grades")
	# New consecutive absence starts its own clock; idle classes terminate.
	game.player.global_position=Vector3(9000,9000,9000)
	classes.update_unattended()
	classes.unattended[room].absence_started=classes._now()-121.
	classes.update_unattended()
	assert(not classes.classes.has(room) and not classes.unattended.has(room),"Empty lecture must be removed at 120 seconds")
	assert(school.archive==original_archive and classes._start(room,{"kind":"lecture","course_id":"ETY155","week":1,"difficulty":0})=="","Expired classroom must be reusable")
	classes.classes.erase(room)
	classes.unattended.erase(room)
	# The host's formal Course path has separate pending-gradebook semantics.
	var selected: Dictionary=school.start_activity({"mode":"Course","course_id":"ETY155","kind":"lecture","week":1,"difficulty":0,"lecture_room":room,"teaching_seconds":300.})
	assert(selected.get("ok",false),"Formal class must start through the real SchoolSession API: "+str(selected.get("error","")))
	assert(school.phase=="travel","Do not count travel/arrival as unattended teaching")
	classes.update_unattended()
	assert(not classes.unattended.has(room),"Travel period may not start absence timer")
	school.phase="lesson";school.remaining=school.teaching_seconds
	game.player.global_position=desk
	classes.update_unattended()
	assert(not classes.lecture_paused(room))
	var remaining:=float(school.remaining)
	var formal_answer_deadline:=Time.get_ticks_msec()+6500
	school.activity.lecture_answer_until=formal_answer_deadline
	game.player.global_position=Vector3(9000,9000,9000)
	classes.update_unattended()
	assert(classes.lecture_paused(room))
	classes.unattended[room].absence_started=classes._now()-40.
	game.player.global_position=desk
	classes.update_unattended()
	assert(not classes.lecture_paused(room) and school.phase=="lesson")
	assert(absf(float(school.remaining)-remaining)<1.,"Formal lecture must resume without advancing its academic timer")
	assert(absf(float(school.activity.lecture_answer_until)-formal_answer_deadline-40000.)<100.,"The formal answer window must survive an absence")
	school.activity.ai_teaching=true
	school.activity.lecture_curriculum="course"
	game.faculty.ai_busy[1]=room
	assert(not game.faculty.formal_lesson_ready(),"A student answer must pause formal teaching")
	assert(not school.activity.has("lecture_answer_until"),"An accepted answer must close the open response window")
	game.faculty.ai_busy.erase(1)
	game.player.global_position=Vector3(9000,9000,9000)
	classes.update_unattended()
	classes.unattended[room].absence_started=classes._now()-121.
	classes.update_unattended()
	assert(school.phase=="complete" and not classes.unattended.has(room),"Formal lecture expires and releases activity")
	for records in school.archive.values():
		if not records is Dictionary:continue
		for record in records.values():
			if record is Dictionary and record.get("assessment_id","")==school.assessment_id:
				assert(not record.get("pending_assessment_version",false),"No unresolved pending formal assessment")
				assert(float(record.get("score",0.))<=0.,"Unattended termination must never award passing grades")
	print("UNATTENDED_LECTURE_LIFECYCLE PASS (room/formal, frozen stages, resume, expiry, travel, grade integrity)")
	game.queue_free();await process_frame
	quit(0)
