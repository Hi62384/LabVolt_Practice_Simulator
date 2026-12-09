extends Node3D

const Pending = preload("res://scripts/campus/academics/pending_assessment.gd")
const AssessmentPlan = preload("res://scripts/campus/academics/ai_assessment_plan.gd")
const Metadata = preload("res://scripts/campus/academics/record_metadata.gd")
const TeachingBoard = preload("res://scripts/campus/academics/teaching_board.gd")
const Practice = preload("res://scripts/campus/academics/open_lab/practice/practice_service.gd")
const LessonBoardState = preload("res://scripts/campus/academics/lesson_board_state.gd")
const LessonPlan = preload("res://scripts/campus/academics/class_lesson_plan.gd")
const SegmentPlan=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const LectureRuntime = preload("res://scripts/campus/academics/lecture_runtime.gd")
const Visuals = preload("res://scripts/campus/academics/classroom_visuals.gd")
const DebugLog=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const DebugInspector=preload("res://scripts/campus/academics/classroom_debug_inspector.gd")
const DebugProfiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
const UI = preload("res://scripts/ui/design_system/widgets.gd")
const Tokens = preload("res://scripts/ui/design_system/tokens.gd")
const ArrivalSeconds := 120.0
const LessonSeconds := 420.0
const AssignmentSeconds := 1800.0
const LectureAssignmentSeconds := 1200.0
## Classroom activities include host-measured physical lab rounds.
const CLASSROOM_EVENTS_ENABLED := true

var game: Node
var school: Node
var classes := {}
var public_classes := {}
## The scheduled-class roster uses the same student authority without adding a
## second room-started class or duplicating lecture/assessment coordination.
var formal_class: Dictionary={}
var formal_public: Dictionary={}
# The only host-authoritative occupancy ledger for room-started and formal
# lessons. NPC classmates never count toward human presence.
const UNATTENDED_TERMINATE_SECONDS:=120.0
var unattended: Dictionary={}
var signs := {}
var picker: Control
var overlay: CanvasLayer
var announcements: VBoxContainer
var cards := {}
var check_clock := 0.0
var publish_clock := 0.0
var received_at := 0
var sent_animation_revisions: Dictionary={}
var sent_presentation_revisions: Dictionary={}
var presentation_geometry_cache: Dictionary={}
var presentation_resync_at: Dictionary={}
var classroom_events: Node
var classroom_students: Node3D
var lesson_projector: Node3D
var projector_room: String=""
var debug_inspector: Window
var debug_button: Button
var performance_capture: Node
var debug_live_snapshot_us:=0
var debug_owns_controls:=false
var debug_previous_mouse_mode:=Input.MOUSE_MODE_VISIBLE
var debug_previous_player_enabled:=false
var lab_practice := preload("res://scripts/campus/academics/classroom_lab_practice.gd").new()

func build(owner: Node) -> void:
	game=owner
	school=game.school
	performance_capture=preload("res://scripts/campus/academics/classroom_performance_capture.gd").new()
	performance_capture.name="ClassroomPerformanceCapture"
	add_child(performance_capture);performance_capture.configure(game)
	# The inspector and frame monitor must remain live when the scene tree is
	# paused. This timer replaces the ordinary process-loop debug rebuild.
	var debug_timer:=Timer.new()
	debug_timer.name="ClassroomDiagnosticTimer"
	debug_timer.process_mode=Node.PROCESS_MODE_ALWAYS
	debug_timer.wait_time=1.0
	debug_timer.timeout.connect(_diagnostic_tick)
	add_child(debug_timer);debug_timer.start()
	classroom_students=preload("res://scripts/campus/academics/classroom_students.gd").new()
	add_child(classroom_students)
	classroom_students.configure(game)
	lab_practice.game=game
	overlay=CanvasLayer.new()
	overlay.layer=12
	add_child(overlay)
	announcements=VBoxContainer.new()
	announcements.mouse_filter=Control.MOUSE_FILTER_IGNORE
	overlay.add_child(announcements)
	debug_button=Button.new();debug_button.text="Classroom debug [F8]";overlay.add_child(debug_button)
	debug_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	debug_button.offset_left=-245;debug_button.offset_right=-24;debug_button.offset_top=78;debug_button.offset_bottom=112
	debug_button.hide();debug_button.pressed.connect(_toggle_debug)
	announcements.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	announcements.offset_left=22
	announcements.offset_right=294
	announcements.offset_top=80
	announcements.add_theme_constant_override("separation",8)
	for room in game.campus.registry.lecture_rooms() + ["ac_lab","dc_lab"]:_build_sign(room)
	game.session.leaving.connect(_session_leaving)
	game.session.restarted.connect(_reset)
	game.session.roster_changed.connect(_check_students)
	game.session.peer_departing.connect(_remember_classroom_departure)
	school.identity_registered.connect(_restore_classroom_peer)
	if CLASSROOM_EVENTS_ENABLED:
		classroom_events=preload("res://scripts/campus/academics/classroom_events/controller.gd").new()
		classroom_events.name="ClassroomEvents";add_child(classroom_events);classroom_events.configure(game);classroom_events.enabled=true

func interact(target: Node) -> bool:
	if not is_instance_valid(target) or target.get_meta("role","") not in ["lecture_desk","lecture_attendance"]:return false
	var room := str(target.get_meta("room",""))
	if target.get_meta("role")=="lecture_attendance":
		_send("sign",room,{})
	elif public_classes.has(room):
		var info: Dictionary=public_classes[room]
		game.ui.log_message("Class in %s · %s" % [info.number,str(info.phase).capitalize()])
	elif room in ["ac_lab","dc_lab"] and school.mode in ["Freeplay","Creative Freeplay","Open Lab"]:
		game.paper_ui.teacher()
	else:
		if is_instance_valid(picker):return true
		picker=preload("res://scripts/campus/ui/host_game_page.gd").new()
		picker.classroom=str(game.campus.registry.get_room(room).number)
		picker.class_requested=func(config: Dictionary):_send("start",room,config)
		if room in game.campus.registry.lecture_rooms():
			picker.practice_requested=func(config: Dictionary):_send("practice",room,config)
		overlay.add_child(picker)
		picker.build(game)
		picker.closed.connect(close_picker)
		game.release_mouse()
	return true

func open_lab_picker(room: String) -> void:
	if room not in ["ac_lab","dc_lab"] or is_instance_valid(picker):return
	if public_classes.has(room):
		game.ui.log_message("A class is already in progress in this laboratory.")
		return
	picker=preload("res://scripts/campus/ui/host_game_page.gd").new()
	picker.classroom=str(game.campus.registry.get_room(room).number)
	picker.required_kind="lab"
	picker.required_room=room
	picker.class_requested=func(config: Dictionary):_send("start",room,config)
	picker.practice_requested=func(config: Dictionary):_send("practice",room,config)
	overlay.add_child(picker)
	picker.build(game)
	picker.closed.connect(close_picker)
	game.release_mouse()

func close_picker() -> bool:
	if not is_instance_valid(picker):return false
	picker.hide()
	picker.queue_free()
	picker=null
	game.capture()
	return true

func _send(op: String,room: String,config: Dictionary) -> void:
	if multiplayer.is_server():_apply(multiplayer.get_unique_id(),op,room,config)
	else:command.rpc_id(1,op,room,config)

@rpc("any_peer","call_remote","reliable")
func command(op: String,room: String,config: Dictionary) -> void:
	if multiplayer.is_server():_apply(multiplayer.get_remote_sender_id(),op,room,config)

func _apply(peer: int,op: String,room: String,config: Dictionary) -> void:
	if room not in game.campus.registry.lecture_rooms() + ["ac_lab","dc_lab"] or not game.session.roster.has(peer) or var_to_bytes(config).size()>1024:return
	if op=="hand":
		_toggle_hand(peer,room,str(config.get("class_id","")))
		return
	var error := "Approach the desk in the lecture room."
	if _inside(peer,room) and signs.has(room) and _position(peer).distance_to(signs[room].desk)<=3.6:
		if op=="start":
			if peer!=1:error="Only the host can start a class."
			elif student_has_class(peer) or classes.values().any(func(activity):return activity.get("host",0)==peer):
				error="Finish your current class before starting another."
			elif not game.host_openai.ready_for_class():error=game.host_openai.class_connection_status()
			else:
				error=_start(room,config)
				if error.is_empty():
					classes[room]["ai_teaching"]=true
					classes[room].host=peer
		elif op=="practice":error=_issue_practice(peer,room,config)
		elif op=="sign":error=_sign(peer,room)
		else:return
	if peer==multiplayer.get_unique_id():action_result(op,error)
	else:action_result.rpc_id(peer,op,error)
	if error.is_empty():_publish()

@rpc("authority","call_remote","reliable")
func action_result(op: String,error: String) -> void:
	if op in ["start","practice"] and is_instance_valid(picker):
		if error.is_empty():close_picker()
		else:picker.classroom_error(error)
	elif not error.is_empty():game.ui.log_message(error)
	elif op=="sign":game.ui.log_message("Attendance signed. Be in the room when the assessment starts.")

func _issue_practice(peer: int,room: String,config: Dictionary) -> String:
	var lab := room in ["ac_lab","dc_lab"]
	if (not lab and room not in game.campus.registry.lecture_rooms()) or classes.has(room) or (school.formal_active() and school.activity.get("room",{}).get("id","")==room):
		return "Practice sheets are available from the class desk between classes."
	var course:=str(config.get("course_id",""))
	if course not in school.course_ids() or not config.get("week") is int or not config.get("difficulty") is int or str(school.identities.get(peer,"")).is_empty():
		return "Choose a course and week."
	if lab and Practice.course_for_room(room)!=course:return "Choose the course assigned to this lab."
	var seed_value: int=school.random.randi()
	var project:=Practice.issue_for_course(course,school.course_bridge,seed_value,config.week,config.difficulty) if lab else Practice.issue_for_lecture(course,config.week,config.difficulty,school.course_bridge,seed_value)
	if project.has("error"):return str(project.error)
	var id: int=school._give(peer,project,true,false)
	if id==0:return "Free a sheet slot before requesting another worksheet."
	if not school.papers[id].held:
		var layout: Dictionary=game.campus.registry.activity_room(course,"lab" if lab else "lecture",room)
		if not layout.get("desks",[]).is_empty():school.papers[id].position=layout.desks[0]
	school.broadcast()
	return ""

func _start(room: String,config: Dictionary) -> String:
	if classes.has(room):return "This lecture room already has a class."
	if school.formal_active() and school.activity.get("room",{}).get("id","")==room:return "This lecture room is in use."
	var course := str(config.get("course_id",""))
	var week := int(config.get("week",0))
	var level := int(config.get("difficulty",-1))
	var kind := "lab" if room in ["ac_lab","dc_lab"] else "lecture"
	var attendance: Variant=config.get("npc_student_count",-1)
	if not classroom_students.valid_attendance(attendance):return "Choose Automatic or zero to six NPC students."
	if course not in school.course_ids() or config.get("kind")!=kind or level not in range(5):return "Choose an appropriate course week and difficulty."
	if kind=="lab" and str(game.campus.registry.course_room(course,"lab").get("id",""))!=room:return "That course is not taught in this laboratory."
	var extra_id := str(config.get("gradebook_assessment_id",""))
	var extra := {}
	if not extra_id.is_empty():
		for option in school.official_extra_assessments(course):
			if option.id==extra_id and option.kind==kind:
				extra=option
				week=int(option.content_week)
				break
		if extra.is_empty():return "That assessment is unavailable."
	var weeks: Array=school.course_bridge.weeks(course,kind)
	if week<1 or week>weeks.size():return "That course week is unavailable."
	var room_info: Dictionary=game.campus.registry.activity_room(course,kind,room if kind=="lecture" else "")
	if room_info.is_empty():return "The selected room is unavailable."
	var lesson: Dictionary=school.course_bridge.generate(course,week,kind,level,school.random.randi())
	if lesson.is_empty() or lesson.has("error"):return "Could not prepare the class."
	if kind=="lab" and not lesson.get("practical",{}).is_empty():
		if lesson.practical.get("blocked",false):return str(lesson.practical.get("reason","Required practical equipment is unavailable."))
		var capability: Dictionary=school.equipment_adapter.call("supports",lesson)
		if not capability.get("ok",false):return str(capability.get("error","Practical grading is unavailable."))
	const Faculty=preload("res://scripts/campus/academics/faculty_roster.gd")
	var teacher:=str(config.get("teacher_override",""))
	if not teacher.is_empty() and not Faculty.has(teacher):return "Choose an existing teacher."
	if teacher.is_empty():
		teacher=game.faculty.current.get(room,"") if kind=="lab" else ""
		if course not in Faculty.entry(teacher).get("courses",[]):teacher=game.faculty.pick_lecture(course)
		if teacher.is_empty():return "No eligible teacher is available right now."
	var class_id:=Crypto.new().generate_random_bytes(16).hex_encode()
	const Dialogue=preload("res://scripts/campus/academics/teacher_dialogue.gd")
	var ordinary_lecture:=extra.is_empty() and preload("res://scripts/campus/academics/authored_assessment.gd").ordinary_lecture(lesson)
	var ordinary_lab:=extra.is_empty() and LessonPlan.ordinary_lab(lesson)
	var teaching:=LessonPlan.build(school.course_bridge.lesson_for_assignment(lesson,LessonSeconds),
		Dialogue.personalities().get(teacher,{}),class_id.hash(),ordinary_lecture or ordinary_lab)
	classes[room]={"id":class_id,"room":room_info,"course":course,"kind":kind,"teacher":teacher,"week":week,"difficulty":level,"extra":extra,"title":str(extra.get("title",lesson.get("title",course))),"phase":"arrival","deadline":_now()+ArrivalSeconds,"teaching":teaching,"students":{}}
	classes[room].npc_student_count=int(attendance)
	classes[room].ordinary_lecture=ordinary_lecture
	if ordinary_lecture:classes[room].assessment_reference=lesson
	classes[room].ordinary_lab=ordinary_lab
	classes[room].assessment_seconds=LectureAssignmentSeconds if ordinary_lecture else float(lesson.get("assessment_policy",{}).get("default_seconds",AssignmentSeconds))
	classes[room]._lecture_rng_seed=class_id.hash()
	if room=="ac_lab":
		classes[room].lab_practice={"plan":lesson.get("physical_ac_plan",{}),"leads":lesson.get("physical_wire_steps",[])}
	elif course=="ETY155":
		classes[room].lab_practice={"resistance":lesson.get("scenario",{}).get("nominal_resistance",1000.)}
	elif course=="DGS266" and kind=="lab":
		classes[room].lab_practice={"digital":lesson.get("lab_validation","")}
	var present: Array[Vector3]=[]
	for peer in game.session.roster:
		if _inside(int(peer),room):present.append(_position(int(peer)))
	classroom_students.start(classes[room],room_info,present,_now())
	if not classes[room].classmates.is_empty():classes[room].classmate_assessment=lesson
	return ""

func student_has_class(peer: int, except_room := "") -> bool:
	var identity:=str(school.identities.get(peer,""))
	if identity.is_empty():return false
	if school.formal_active() and school.class_students.has(identity):return true
	for room: String in classes:
		if room==except_room:continue
		var enrolled: Dictionary=classes[room].students.get(identity,{})
		if not enrolled.is_empty() and not enrolled.get("done",false):return true
	return false

func _sign(peer: int,room: String) -> String:
	var activity: Dictionary=classes.get(room,{})
	var phase := str(activity.get("phase",""))
	var coverage:=LessonPlan.coverage_driven(activity,activity.get("teaching",{}))
	if phase not in ["arrival","lesson"] or (phase=="lesson" and not coverage and _now()>=float(activity.deadline)):return "Attendance is closed."
	var identity := str(school.identities.get(peer,""))
	if identity.is_empty():return "Your student profile is still loading."
	if activity.students.has(identity):return "You already signed attendance."
	if student_has_class(peer,room):return "You are already attending another class."
	var assignment: Dictionary=school.course_bridge.generate(activity.course,activity.week,str(activity.get("kind","lecture")),activity.difficulty,school.random.randi())
	if assignment.is_empty() or assignment.has("error"):return "Could not prepare your assessment."
	if str(activity.get("kind","lecture"))=="lab" and not assignment.get("practical",{}).is_empty():
		if assignment.practical.get("blocked",false):return str(assignment.practical.get("reason","Required practical equipment is unavailable."))
		var capability: Dictionary=school.equipment_adapter.call("supports",assignment)
		if not capability.get("ok",false):return str(capability.get("error","Practical grading is unavailable."))
	var extra: Dictionary=activity.extra
	assignment.official_curriculum_id=str(extra.get("id","%s:%d" % [str(activity.get("kind","lecture")),int(activity.week)]))
	if not extra.is_empty():
		assignment.title=extra.title
		assignment.official_assessment_title=extra.title
	var bench := -1
	if activity.get("kind","")=="lab" and activity.course in ["ETY155","ELM253","DGS266"]:
		var count: int=game.session.labs.size() if activity.course=="ELM253" else game.dc_lab.benches.size()
		if count<1:return "No laboratory bench is available."
		var counts := []
		counts.resize(count)
		counts.fill(0)
		for participant in activity.students.values():
			var used := int(participant.get("bench",-1))
			if used>=0 and used<counts.size():counts[used]+=1
		bench=counts.find(counts.min())
		lab_practice.yield_bench(bench,"ac" if activity.course=="ELM253" else "dc")
	activity.students[identity]={"peer":peer,"project":assignment,"replay":school._is_replay(identity,assignment),"done":false,"paper":0,"failure":"","bench":bench}
	activity.erase("lecture_assessment_prepared")
	school.record_room_attendance(peer,activity.id,assignment,phase=="lesson")
	game.faculty.acknowledge_attendance(room,str(activity.teacher),peer)
	return ""

var simulation_pause_started:=-1.
func set_simulation_paused(value: bool) -> void:
	if not is_instance_valid(game) or not multiplayer.is_server():return
	var now:=_now()
	if value:
		if simulation_pause_started>=0.:return
		simulation_pause_started=now
	else:
		if simulation_pause_started<0.:return
		var elapsed:=maxf(0.,now-simulation_pause_started)
		for room in classes:
			var state: Dictionary=classes[room]
			LectureRuntime.shift_class_timers(state,elapsed,simulation_pause_started)
			Visuals.advance(state,now,true)
			if is_instance_valid(classroom_events):classroom_events.resume_room(str(room),str(state.id),elapsed)
		if not formal_class.is_empty():
			LectureRuntime.shift_class_timers(formal_class,elapsed,simulation_pause_started)
			var formal_room:=str(formal_class.get("room",{}).get("id",""))
			if is_instance_valid(classroom_events):classroom_events.resume_room(formal_room,str(formal_class.id),elapsed)
		for entry: Dictionary in unattended.values():
			if float(entry.get("absence_started",-1.))>=0.:entry.absence_started=float(entry.absence_started)+elapsed
		simulation_pause_started=-1.
	var wall:=Time.get_unix_time_from_system()
	for room in classes:
		LessonBoardState.set_pause(classes[room],"simulation",value,wall)
	if school.formal_active():
		LessonBoardState.set_pause(school.activity,"simulation",value,wall)
		if not value:Visuals.advance(school.activity,now,true,true)
	_publish()

func _now() -> float:return Time.get_ticks_msec()/1000.0

func _position(peer: int) -> Vector3:
	return game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)

func _inside(peer: int,room: String) -> bool:
	if not game.session.roster.has(peer):return false
	var point := _position(peer)
	return point.is_finite() and game.campus.registry.room_contains(room,point)

func lecture_paused(room: String) -> bool:
	return bool(unattended.get(room,{}).get("paused",false))

func human_present(room: String) -> bool:
	for peer in game.session.roster:
		if _inside(int(peer),room):return true
	return false

func update_unattended() -> void:
	if not multiplayer.is_server() or not is_instance_valid(game) or not is_instance_valid(school):return
	var now:=_now()
	var active: Dictionary={}
	for room in classes:
		var activity: Dictionary=classes[room]
		if activity.get("phase","")=="lesson" and (activity.get("kind","lecture")=="lecture" or activity.get("ordinary_lab",false)):active[room]={"id":str(activity.id),"formal":false,"activity":activity}
	if school.mode=="Class" and school.phase=="lesson" and (school.activity.get("kind","lecture")=="lecture" or school.activity.get("ordinary_lab",false)):
		var room:=str(school.activity.get("room",{}).get("id",""))
		if not room.is_empty() and not active.has(room):
			active[room]={"id":str(school.assessment_id),"formal":true,"activity":school.activity}
	for room in unattended.keys():
		if not active.has(room) or str(active[room].id)!=str(unattended[room].get("id","")):unattended.erase(room)
	for room in active.keys():
		var entry: Dictionary=active[room]
		if not unattended.has(room):unattended[room]={"id":entry.id,"paused":false,"absence_started":-1.}
		var status: Dictionary=unattended[room]
		if human_present(room):
			if bool(status.paused):
				var elapsed:=maxf(0.,now-float(status.absence_started))
				status.paused=false;status.absence_started=-1.
				unattended[room]=status
				_resume_unattended(room,entry,elapsed,now)
		elif not bool(status.paused):
			status.paused=true;status.absence_started=now
			_suspend_unattended(room,entry,now)
		elif now-float(status.absence_started)>=UNATTENDED_TERMINATE_SECONDS:
			_terminate_unattended(room,entry)
			unattended.erase(room)
			continue
		unattended[room]=status

func _suspend_unattended(room: String,entry: Dictionary,now: float) -> void:
	var activity: Dictionary=entry.activity
	activity.unattended_at=now
	activity._lecture_generation=int(activity.get("_lecture_generation",0))+1
	if not entry.formal:
		# Optional classroom events retain their state; they do not tick or
		# decide results while nobody is inside.
		Visuals.advance(activity,now,true)
	if is_instance_valid(game.faculty):game.faculty.suspend_unattended_lecture(room,str(entry.id))
	_publish()

func _resume_unattended(room: String,entry: Dictionary,elapsed: float,now: float) -> void:
	var activity: Dictionary=entry.activity
	var answer_until:=int(activity.get("lecture_answer_until",0))
	if answer_until>0:
		if answer_until>roundi(float(activity.get("unattended_at",now))*1000.):
			activity.lecture_answer_until=answer_until+roundi(elapsed*1000.)
		else:activity.erase("lecture_answer_until")
	activity.erase("unattended_at")
	if not entry.formal:
		if activity.has("voice_pause_remaining"):activity.deadline=now+float(activity.voice_pause_remaining)
		else:activity.deadline=float(activity.deadline)+elapsed
		for key in ["next_hand","social_next","last_social_at","player_greeting_next"]:
			if activity.has(key):activity[key]=float(activity[key])+elapsed
		activity.lesson_tick=now
		Visuals.advance(activity,now,true)
		for member in activity.get("classmates",{}).values():
			for key in ["next","arrival","gesture_until","next_social","last_action_at"]:
				if member.has(key) and (member[key] is int or member[key] is float):member[key]=float(member[key])+elapsed
	elif str(formal_class.get("id",""))==str(entry.id):
		for key in ["teaching_started_at","next_hand","social_next","last_social_at","player_greeting_next"]:
			if formal_class.has(key):formal_class[key]=float(formal_class[key])+elapsed
		for member in formal_class.get("classmates",{}).values():
			for key in ["next","arrival","gesture_until","next_social","last_action_at"]:
				if member.has(key) and (member[key] is int or member[key] is float):member[key]=float(member[key])+elapsed
	if is_instance_valid(classroom_events) and classroom_events.has_method("resume_room"):classroom_events.resume_room(room,str(entry.id),elapsed)
	if is_instance_valid(game.faculty):game.faculty.resume_unattended_lecture(room,str(entry.id),elapsed)
	_publish()

func _terminate_unattended(room: String,entry: Dictionary) -> void:
	if is_instance_valid(game.faculty):game.faculty.terminate_unattended_lecture(room,str(entry.id))
	if is_instance_valid(classroom_events) and is_instance_valid(classroom_events.service):
		classroom_events.forget_room(room,str(entry.id),_now())
	if entry.formal:
		if school.has_method("end_unattended_lecture"):school.end_unattended_lecture(str(entry.id))
	else:
		var activity: Dictionary=classes.get(room,{})
		if str(activity.get("id",""))!=str(entry.id):return
		classes.erase(room)
		_publish()
	# Submitted work and official gradebook records are never directly
	# modified by the occupancy system.

## A transient peer ID must not own a student's continuing classroom enrollment.
## Save only the last host-accepted in-room position, never a client teleport.
func _remember_classroom_departure(peer: int,pose: Dictionary) -> void:
	if not multiplayer.is_server() or peer<=1:return
	var identity:=str(school.identities.get(peer,""))
	if identity.is_empty():return
	for room in classes:
		var activity: Dictionary=classes[room]
		if activity.get("phase","") not in ["arrival","lesson","assignment"]:continue
		var student: Dictionary=activity.students.get(identity,{})
		if student.is_empty() or student.get("done",false) or int(student.get("peer",0))!=peer:continue
		student.peer=0
		student.erase("reconnect_pose")
		var position: Variant=pose.get("position")
		if position is Vector3 and position.is_finite() and game.campus.registry.room_contains(room,position):
			student.reconnect_pose={"position":position,"yaw":float(pose.get("yaw",0.))}

## Restore the enrollment after the new transport has authenticated the same
## academic identity. The snapshot belongs to this particular live class and
## cannot be reused after restoration, graduation or a host/session reset.
func _restore_classroom_peer(peer: int,identity: String) -> void:
	if not multiplayer.is_server() or peer<=1 or not game.session.roster.has(peer) or str(school.identities.get(peer,""))!=identity:return
	var restored:=false
	for room in classes:
		var activity: Dictionary=classes[room]
		var phase:=str(activity.get("phase",""))
		if phase not in ["arrival","lesson","assignment"] or (phase=="assignment" and _now()>=float(activity.deadline)):continue
		var student: Dictionary=activity.students.get(identity,{})
		if student.is_empty() or student.get("done",false):continue
		var previous:=int(student.get("peer",0))
		# A roster/event callback may already have rebound this authenticated
		# peer. It must not consume or bypass the pending authoritative pose.
		# Never displace a different connected peer, or relocate twice.
		if previous>0 and game.session.roster.has(previous) and (previous!=peer or not student.has("reconnect_pose")):continue
		student.peer=peer
		var pose: Dictionary=student.get("reconnect_pose",{})
		student.erase("reconnect_pose")
		var position: Variant=pose.get("position")
		if position is Vector3 and position.is_finite() and game.campus.registry.room_contains(room,position) and is_instance_valid(game.campus_services):
			game.campus_services._relocate(peer,position,float(pose.get("yaw",0.)))
		restored=true
		if phase=="lesson":
			# Resume/shift the unattended clock before restoring event eligibility.
			update_unattended()
			if is_instance_valid(classroom_events):
				classroom_events.service.sync_roster(room,_now())
				classroom_events.service.publish(room,_now())
	if restored:
		_check_students()
		_publish()

func _check_students() -> void:
	if not multiplayer.is_server():return
	for room in classes:
		var activity: Dictionary=classes[room]
		if activity.phase!="assignment" or _now()>=float(activity.deadline):continue
		for identity in activity.students:
			var student: Dictionary=activity.students[identity]
			if student.done:continue
			var connected_peer: Variant=school.identities.find_key(identity)
			var peer := int(connected_peer) if connected_peer!=null else 0
			student.peer=peer
			if peer==1 and int(student.paper)>0 and not _inside(peer,room) and student.failure.is_empty():
				student.failure="Left the classroom before completing the assessment."
			if not student.failure.is_empty():
				_settle(activity,identity,false,student.failure)
				continue
			var paper: Dictionary=school.papers.get(student.paper,{})
			if peer>0 and not paper.is_empty() and paper.owner!=peer:
				paper.owner=peer
				# A held sheet was hidden on disconnect. Return the same sheet
				# to its desk without replacing answers or extending its timer.
				paper.held=false
				paper.stowed=false
				paper.revision+=1
				school.broadcast()
			elif int(student.paper)==0 and _inside(peer,room) and _now()>=float(student.get("retry_at",0.0)):
				if _issue_assessment(room,activity,student):school.broadcast()

func _diagnostic_tick() -> void:
	if not is_processing() or not is_instance_valid(game) or not multiplayer.is_server() or not game.front.in_game:return
	var started:=Time.get_ticks_usec()
	_capture_classroom_debug(false)
	record_classroom_cost("debug_capture",started)

func record_classroom_cost(label: String,started_us: int) -> void:
	if is_instance_valid(performance_capture):performance_capture.record_cost(label,started_us)

func _process(delta: float) -> void:
	if not is_instance_valid(game):return
	var process_started:=Time.get_ticks_usec()
	if multiplayer.is_server():update_unattended()
	if debug_open() and (not multiplayer.is_server() or not game.front.in_game or game.front.leaving_game):
		close_debug(game.front.in_game and not game.front.leaving_game)
	if is_instance_valid(debug_button):debug_button.visible=multiplayer.is_server() and game.front.in_game and not DebugLog.order.is_empty() and not debug_open()
	if multiplayer.is_server() and (not classes.is_empty() or not formal_class.is_empty() or school.formal_active() or not lab_practice.work.is_empty()):
		check_clock+=delta
		publish_clock+=delta
		if check_clock>=.2:
			var simulation_started:=Time.get_ticks_usec()
			_sync_formal_students(_now(),check_clock)
			if school.formal_active() and school.phase=="lesson" and (school.activity.has("visual_playback") or school.activity.has("presentation_playbacks")):
				var formal_room:=str(school.activity.get("room",{}).get("id",""))
				game.faculty.sync_presentation_speech(formal_room,school.activity)
				Visuals.advance(school.activity,_now(),lecture_paused(formal_room) or game.faculty.lesson_question_active(formal_room),true)
			for room in classes:
				if lecture_paused(room):continue
				classroom_students.step(classes[room],_now(),check_clock,room)
				_hand_turn(room,classes[room],_now())
				game.faculty.sync_presentation_speech(room,classes[room])
				Visuals.advance(classes[room],_now(),game.faculty.lesson_question_active(room))
			var ac: Dictionary=classes.get("ac_lab",{})
			var dc: Dictionary=classes.get("dc_lab",{})
			if lab_practice.work.get("domain","ac")=="ac":lab_practice.step(ac,_now())
			if lab_practice.work.get("domain","dc")=="dc":lab_practice.step(dc,_now())
			check_clock=0.0
			_check_students()
			_advance()
			record_classroom_cost("classroom_simulation",simulation_started)
		if publish_clock>=1.0:
			publish_clock=0.0
			var publish_started:=Time.get_ticks_usec()
			for activity in classes.values():
				if Visuals.uses_bench(activity):
					var reading:=lab_practice.live_readings(str(activity.id),Visuals.uses_scope_trace(activity)) if activity.phase=="lesson" else {}
					Visuals.update_bench(activity,reading)
			_publish()
			_publish_formal_students()
			if school.formal_active() and school.phase=="lesson" and (school.activity.has("visual_playback") or school.activity.has("presentation_playbacks")):school.broadcast()
			record_classroom_cost("classroom_publish",publish_started)
	if is_instance_valid(classroom_events):
		var events_started:=Time.get_ticks_usec()
		classroom_events.step(_now())
		record_classroom_cost("classroom_events",events_started)
	if game.front.in_game:
		var room: String=game.campus.registry.locate(game.player.global_position)
		var visible:=public_classes
		if str(formal_public.get("room",""))==room and not public_classes.has(room):
			visible=public_classes.duplicate()
			visible[room]=formal_public
		var render_started:=Time.get_ticks_usec()
		classroom_students.render(room,visible,delta)
		record_classroom_cost("student_render_and_pose",render_started)
	var views_started:=Time.get_ticks_usec()
	_update_views()
	record_classroom_cost("classroom_views",views_started)
	record_classroom_cost("room_classes_total",process_started)

func activity_for_room(room: String) -> Dictionary:
	if classes.has(room):return classes[room]
	return formal_class if str(formal_class.get("room",{}).get("id",""))==room else {}

func authoritative_activities() -> Array:
	var activities:=classes.values()
	if not formal_class.is_empty():activities.append(formal_class)
	return activities

func _sync_formal_students(now: float,delta: float) -> void:
	var source: Dictionary=school.activity
	var room: Dictionary=source.get("room",{})
	var room_id:=str(room.get("id",""))
	var classroom: bool=source.get("kind","")=="lecture" or (source.get("kind","")=="lab" and source.get("ordinary_lab",false))
	if not school.formal_active() or not classroom or room_id.is_empty():
		if not formal_class.is_empty():
			formal_class={}
			_publish_formal_students()
		return
	var id:=str(school.assessment_id)
	if str(formal_class.get("id",""))!=id:
		formal_class={"id":id,"room":room,"course":source.get("course_id",""),"kind":source.get("kind","lecture"),"teacher":source.get("teacher",""),"week":source.get("week",0),"difficulty":source.get("difficulty",0),"students":{},"phase":"arrival","deadline":now+120.,"ai_teaching":source.get("ai_teaching",false)}
		var players: Array[Vector3]=[]
		for peer in game.session.roster:
			if _inside(int(peer),room_id):players.append(_position(int(peer)))
		formal_class.npc_student_count=int(source.get("npc_student_count",-1))
		classroom_students.start(formal_class,room,players,now,1)
	var next_phase: String="arrival" if school.phase=="travel" else school.phase
	var previous_phase:=str(formal_class.get("phase",""))
	formal_class.phase=next_phase
	formal_class.teacher=source.get("teacher",formal_class.get("teacher",""))
	formal_class.ordinary_lecture=source.get("ordinary_lecture",true)
	formal_class.ordinary_lab=source.get("ordinary_lab",false)
	formal_class.deadline=now+maxf(0.,float(school.remaining))
	formal_class.teaching=school.presentation
	if source.has("lecture_curriculum"):formal_class.lecture_curriculum=source.lecture_curriculum
	else:formal_class.erase("lecture_curriculum")
	formal_class.lecture_segment=int(source.get("lecture_segment",0))
	formal_class.lecture_board_note=source.get("lecture_board_note",{})
	formal_class.lecture_focus_slide=source.get("lecture_focus_slide",{})
	formal_class.lecture_presentation_slide=source.get("lecture_presentation_slide",{})
	formal_class.lecture_taught_facts=source.get("lecture_taught_facts",{})
	formal_class._lecture_generation=int(source.get("_lecture_generation",0))
	formal_class.students={}
	for peer in school.identities:
		var token:=str(school.identities[peer])
		if school.class_students.has(token):formal_class.students[token]={"peer":int(peer),"done":bool(school.class_students[token].get("done",false))}
	if next_phase=="lesson" and previous_phase!="lesson":formal_class.teaching_started_at=now
	if next_phase=="assignment" and previous_phase!="assignment":
		formal_class.classmate_assessment=school.project.duplicate(true)
		classroom_students.begin_assessment(formal_class,now)
	if not lecture_paused(room_id):
		classroom_students.step(formal_class,now,delta,room_id)
		_hand_turn(room_id,formal_class,now)

func _publish_formal_students() -> void:
	if not multiplayer.is_server():return
	var room:=str(formal_class.get("room",{}).get("id",""))
	var student_view: Array=[]
	var prepared:=false
	for peer in game.session.roster:
		if int(peer)!=multiplayer.get_unique_id() and (not game.session.online or not game.session.peer_connected_now(int(peer))):continue
		var view: Dictionary={}
		if not room.is_empty() and _inside(int(peer),room):
			var identity:=str(school.identities.get(peer,""))
			if not prepared:
				student_view=classroom_students.snapshot(formal_class,_now())
				prepared=true
			view={"room":room,"id":str(formal_class.id),"phase":str(formal_class.phase),"signed":formal_class.students.has(identity),"classmates":student_view}
			view.raised_peers=_raised_lecture_peers(formal_class,room)
		if int(peer)==multiplayer.get_unique_id():_receive_formal_students(view)
		elif game.session.online:_receive_formal_students.rpc_id(int(peer),view)

@rpc("authority","call_remote","reliable")
func _receive_formal_students(view: Dictionary) -> void:
	formal_public=view

func _raised_lecture_peers(activity: Dictionary,room: String) -> Array[int]:
	var raised: Array[int]=[]
	if activity.get("phase","")!="lesson":return raised
	for identity in activity.get("hands",[]):
		var student: Dictionary=activity.get("students",{}).get(identity,{})
		var peer:=int(student.get("peer",0))
		if peer>0 and peer not in raised and not student.get("done",false) and str(school.identities.get(peer,""))==str(identity) and _inside(peer,room):raised.append(peer)
	return raised

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not is_instance_valid(game):return
	if not game.front.in_game or Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED or event.physical_keycode!=game.player.keys.raise_hand:return
	var room: String=game.campus.registry.locate(game.player.global_position)
	var info: Dictionary=public_classes.get(room,{})
	if info.is_empty() and str(formal_public.get("room",""))==room:info=formal_public
	if info.get("phase")!="lesson" or not info.get("signed",false):return
	_send("hand",room,{"class_id":info.id})
	get_viewport().set_input_as_handled()

func _toggle_hand(peer: int,room: String,class_id: String) -> void:
	var activity:=activity_for_room(room)
	var identity:=str(school.identities.get(peer,""))
	if activity.get("phase")!="lesson" or activity.get("id")!=class_id or not _inside(peer,room) or not activity.students.has(identity):return
	var hands: Array=activity.get_or_add("hands",[])
	if identity in hands:hands.erase(identity)
	elif activity.get("hand_identity","")==identity:
		if game.faculty.has_method("cancel_hand_invitation"):game.faculty.cancel_hand_invitation(peer,room,class_id)
	elif hands.size()<24:hands.append(identity)
	_publish()
	if is_same(activity,formal_class):_publish_formal_students()

func _hand_turn(room: String,activity: Dictionary,now: float) -> void:
	if activity.phase!="lesson" or lecture_paused(room) or activity.get("npc_voice_question",false):return
	var hands: Array=activity.get("hands",[])
	if now<float(activity.get("next_hand",0.)):return
	if game.faculty.lesson_question_active(room) or classroom_events.service.rooms.has(room):return
	activity.erase("hand_identity")
	while not hands.is_empty():
		var identity: String=hands.pop_front()
		var peer:=int(activity.students.get(identity,{}).get("peer",0))
		if not _inside(peer,room) or str(school.identities.get(peer,""))!=identity:continue
		activity.hand_identity=identity
		activity.next_hand=now+20.
		game.faculty.invite_question(room,str(activity.teacher),peer,str(activity.id))
		return
	var elapsed:=now-float(activity.teaching_started_at) if activity.has("teaching_started_at") else lesson_duration(activity)-maxf(0.,float(activity.deadline)-now)
	if (activity.kind!="lecture" and not activity.get("ordinary_lab",false)) or elapsed<40.:return
	var stage:=_stage(activity)
	var topic:=str(stage.get("title",""))
	if topic.is_empty() or activity.get("npc_question_topic","")==topic:return
	for member in activity.get("classmates",{}).values():
		if not member.seated or member.action not in ["raising hand","asking for help"]:continue
		activity.npc_question_topic=topic
		activity.next_hand=now+45.
		var phase_id:=str(activity.id)
		var generation:=int(activity.get("_lecture_generation",0))
		activity.npc_voice_question=true
		var opening: Dictionary=await game.faculty.generate_character_exchange(member.profile,str(activity.teacher),activity,"",{
			"initiate":true,"defer_record":true,"teaching_step":stage,"intention":"You raised your hand during this released lesson. Ask the question you actually care about, consistent with your knowledge, motivation and speaking style. You may instead decide to stay quiet. Do not invent an earlier classroom event."})
		if str(activity_for_room(room).get("id",""))!=phase_id or activity_for_room(room).get("phase","")!="lesson" or lecture_paused(room) or opening.get("cancelled",false):
			activity.npc_voice_question=false
			return
		var question:=str(opening.get("line",""))
		if question.is_empty():
			activity.npc_voice_question=false
			return
		member.action="asking a question";member.line=question;member.next=_now()+8.
		game.faculty.character_interaction.record(opening,true)
		_publish()
		if game.faculty.has_method("pause_voice_target"):
			game.faculty.pause_voice_target({"id":str(activity.teacher),"room":room,"class_id":phase_id})
		if game.faculty.has_method("present_student_speech"):
			game.faculty.present_student_speech(room,phase_id,str(member.profile.id),question,str(member.get("mood","steady")),{},1)
		var answer: String=await game.faculty.classroom_character_exchange(activity,member,stage,question)
		while is_inside_tree() and str(activity_for_room(room).get("id",""))==phase_id and int(activity.get("_lecture_generation",0))==generation and activity_for_room(room).get("phase","")=="lesson" and not lecture_paused(room) and game.faculty.has_method("student_speech_pending") and game.faculty.student_speech_pending(str(member.profile.id)):
			await get_tree().create_timer(.1).timeout
		activity.npc_voice_question=false
		var current: bool=str(activity_for_room(room).get("id",""))==phase_id and int(activity.get("_lecture_generation",0))==generation and activity_for_room(room).get("phase","")=="lesson" and not lecture_paused(room)
		if current and not answer.is_empty():game.faculty.present_class_reaction(room,activity.teacher,answer,2)
		if game.faculty.has_method("resume_voice_channel"):game.faculty.resume_voice_channel(room,room)
		if not current or answer.is_empty():return
		break

func _advance() -> void:
	if simulation_pause_started>=0.:return
	var changed := false
	var assessment_intros: Array[String]=[]
	var now:=_now()
	for room in classes.keys():
		var activity: Dictionary=classes[room]
		if lecture_paused(room):continue
		var teaching: Dictionary=activity.get("teaching",{})
		var preparation_ready:=true
		if activity.phase=="arrival" and activity.get("kind","")=="lecture" and LessonPlan.coverage_driven(activity,teaching):
			preparation_ready=is_instance_valid(game.faculty) and game.faculty.prepare_lecture(room,activity,teaching,false)
			if teaching.get("curriculum_provenance","")=="predefined" and activity.has("assessment_reference"):
				var authored=preload("res://scripts/campus/academics/authored_assessment.gd")
				var candidate_state: Dictionary=activity.get_or_add("assessment_plan_state",{})
				var candidate: Dictionary=authored.prepare_candidate(game.host_openai,candidate_state,activity.assessment_reference,teaching,func():return is_same(classes.get(room,{}),activity) and activity.phase in ["arrival","lesson"])
				if candidate_state.get("failed",false):
					activity.preparation_failed=true;activity.ai_status=candidate_state.get("status","Assessment recovery failed.")
				elif preparation_ready and candidate.is_empty():activity.ai_status=str(candidate_state.get("status","Preparing assessment…"))
				elif preparation_ready and not activity.get("preparation_failed",false):activity.erase("ai_status")
				preparation_ready=preparation_ready and not candidate.is_empty()
		var coverage_lesson: bool=activity.phase=="lesson" and LessonPlan.coverage_driven(activity,teaching)
		if coverage_lesson:
			activity.deadline=now+lesson_duration(activity)
			if not activity.has("lecture_curriculum"):continue
			if now<float(activity.get("enrollment_retry_at",0.)):continue
			if not game.faculty.lecture_segment_idle(room,activity):continue
			var previous_segment:=int(activity.get("lecture_segment",0))
			if int(activity.get("lecture_completed_segment",-1))==previous_segment and is_instance_valid(classroom_events):
				if classroom_events.teaching_boundary(room,activity,now):continue
			if LessonPlan.advance_coverage(activity,teaching):
				if _begin_assignment(room,activity):
					changed=true
					assessment_intros.append(room)
			elif int(activity.get("lecture_segment",0))!=previous_segment:
				changed=true
			continue
		if activity.phase=="lesson":
			var previous:=float(activity.get("lesson_tick",now))
			var elapsed:=maxf(0.,now-previous)
			activity.lesson_tick=now
			var paused: bool=game.faculty.lesson_question_active(room) or bool(activity.get("npc_voice_question",false))
			if paused:
				if not activity.has("voice_pause_remaining"):
					activity.voice_pause_remaining=maxf(0.,float(activity.deadline)-previous)
				activity.deadline=now+float(activity.voice_pause_remaining)
				activity.lesson_pause=float(activity.get("lesson_pause",0.))+elapsed
				continue
			if activity.has("voice_pause_remaining"):
				activity.deadline=now+float(activity.voice_pause_remaining)
				activity.erase("voice_pause_remaining")
			# A final explanation queued or restored at the old deadline must
			# actually finish before the assessment transition clears narration.
			var speech: Node=game.faculty.get("speech_player") as Node
			if now>=float(activity.deadline) and is_instance_valid(speech) and (speech.presentations.has(room) or speech.queued.has(room) or speech.has_suspended(room)):
				continue
		if activity.phase=="assignment" and activity.students.values().all(func(student):return student.done) and (classroom_students.assessment_finished(activity) or now>=float(activity.deadline)) and not school.assessment_grading_pending(str(activity.id),activity.students.keys()):
			classes.erase(room)
			changed=true
			continue
		if _now()<float(activity.deadline):continue
		match activity.phase:
			"arrival":
				if not preparation_ready:continue
				activity.phase="lesson"
				activity.teaching_started_at=now
				activity.deadline=now+lesson_duration(activity)
				activity.lesson_tick=now
				activity.ai_waiting=activity.get("ai_teaching",false) and not activity.get("lecture_preparation_ready",false)
				changed=true
			"lesson":
				if _now()<float(activity.get("enrollment_retry_at",0.0)):continue
				if _begin_assignment(room,activity):
					changed=true
					assessment_intros.append(room)
			"assignment":
				for identity in activity.students:
					var student: Dictionary=activity.students[identity]
					if student.done:continue
					if int(student.paper)==0:_withdraw_unissued(activity,identity)
					else:_settle(activity,identity,true,str(student.failure))
	if changed:_publish()
	if is_instance_valid(classroom_events) and classroom_events.enabled and is_instance_valid(game.faculty):
		for room in assessment_intros:
			if classes.has(room):game.faculty.present_assessment_intro(room,str(classes[room].teacher),str(classes[room].course))

func _begin_assignment(room: String, activity: Dictionary) -> bool:
	var learners: bool=not activity.students.is_empty() or activity.get("classmates",{}).values().any(func(member: Dictionary):return not member.get("removed_from_class",false))
	if (activity.get("ai_teaching",false) or (activity.get("kind","")=="lecture" and LessonPlan.coverage_driven(activity,activity.get("teaching",{})))) and learners and not _prepare_ai_assessments(room,activity):
		return false
	var records: Array[Dictionary]=[]
	for identity in activity.students:
		var student: Dictionary=activity.students[identity]
		var connected_peer: Variant=school.identities.find_key(identity)
		var peer := int(connected_peer) if connected_peer!=null else 0
		student.peer=peer
		if not student.get("replay",false):
			var record: Dictionary=school._enrollment_record(identity,activity.id,student.project,peer==1)
			record.room_class=true
			records.append(record)
	var enrollment_error: Error=Pending.enroll(school.archive,records,school._persist_archive) if not records.is_empty() else OK
	if enrollment_error!=OK:
		if not activity.has("enrollment_retry_at"):
			for student in activity.students.values():
				if int(student.peer)>0:school._notice(int(student.peer),"Assessment enrollment could not be saved (%s). Retrying without starting the assignment timer."%error_string(enrollment_error))
		activity.enrollment_retry_at=_now()+2.0
		return false
	# The paper receives a copy of its project when issued. Attach the persisted
	# enrollment identity first, including the retake attempt and official slot;
	# attaching it after distribution would leave already-issued papers stale.
	for identity in activity.students:
		var student: Dictionary=activity.students[identity]
		if not student.get("replay",false):
			var record: Dictionary=records.filter(func(candidate: Dictionary):return candidate.profile==identity)[0]
			student.project.merge(Metadata.from_project(record),true)
	if activity.get("kind","")=="lecture" and LessonPlan.coverage_driven(activity,activity.get("teaching",{})):
		var participants: Array=[]
		for identity in activity.students:
			var student: Dictionary=activity.students[identity]
			if not student.get("done",false) and _inside(int(student.peer),room):participants.append({"identity":identity,"peer":int(student.peer)})
		var issue:=func(_peer: int,identity: String) -> int:
			var student: Dictionary=activity.students[identity]
			if int(student.paper)<=0:_issue_assessment(room,activity,student)
			return int(student.paper)
		if not LectureRuntime.distribute(activity,participants,issue,func(id: int):return school.papers.has(id),_now()):
			activity.ai_status=activity.get("assessment_status","")
			_publish()
			return false
	if is_instance_valid(classroom_events) and classroom_events.enabled:classroom_events.begin_assessment(room,str(activity.id),_now())
	activity.ai_waiting=false
	activity.ai_status=""
	activity.phase="assignment"
	activity.deadline=_now()+float(activity.get("assessment_seconds",LectureAssignmentSeconds if activity.get("ordinary_lecture",false) else AssignmentSeconds))
	classroom_students.begin_assessment(activity,_now())
	for identity in activity.students:
		var student: Dictionary=activity.students[identity]
		if _inside(int(student.peer),room):_issue_assessment(room,activity,student)
	school.broadcast()
	return true

func _prepare_ai_assessments(room: String, activity: Dictionary) -> bool:
	if activity.get("lecture_assessment_prepared",false):return true
	var state: Dictionary=activity.get_or_add("assessment_plan_state",{})
	state.allow_offline=not bool(activity.get("ai_teaching",false))
	var npc_project: Dictionary=activity.get("classmate_assessment",{})
	var extra: Dictionary=activity.get("extra",{})
	if not npc_project.is_empty() and not extra.is_empty():
		# NPCs take the same selected official slot as signed students. The
		# underlying week's ordinary project must not reclassify an extra exam.
		npc_project=npc_project.duplicate(true)
		npc_project.official_curriculum_id=str(extra.id)
		npc_project.official_assessment_title=str(extra.title)
		npc_project.title=str(extra.title)
		activity.classmate_assessment=npc_project
	# An unsigned observer can keep a lecture attended. NPC classmates still
	# require the same completed-evidence authoring/readiness gate as humans.
	var reference: Dictionary=activity.students.values()[0].project if not activity.students.is_empty() else npc_project
	if reference.is_empty():
		activity.ai_status="The NPC assessment source is unavailable. The host can retry preparation."
		activity.preparation_failed=true
		return false
	var plan:=AssessmentPlan.plan(game.host_openai,state,reference,_stage(activity),
		func():return is_same(classes.get(room),activity) and activity.phase=="lesson",LessonPlan.completed_presentation(activity.teaching,activity) if LessonPlan.coverage_driven(activity,activity.teaching) else activity.teaching)
	activity.ai_status=state.get("status","")
	activity.preparation_failed=bool(state.get("failed",false))
	if plan.is_empty():return false
	var prepared := {}
	for identity in activity.students:
		if activity.students[identity].project.has("assessment_focus"):continue
		var generated: Dictionary=school.compile_ai_assessment(activity.students[identity].project,plan,identity)
		if generated.is_empty():
			activity.ai_status="The assessment did not pass validation. The host can retry preparation."
			activity.preparation_failed=true
			return false
		prepared[identity]=generated
	for identity in prepared:activity.students[identity].project=prepared[identity]
	if not npc_project.is_empty() and not npc_project.has("assessment_focus"):
		var generated: Dictionary=school.compile_ai_assessment(npc_project,plan,"classmates")
		if generated.is_empty():
			activity.ai_status="An NPC assessment did not pass validation. The host can retry preparation."
			activity.preparation_failed=true
			return false
		activity.classmate_assessment=generated
	activity.lecture_assessment_prepared=true
	activity.ai_status=""
	return true

func _issue_assessment(room: String,activity: Dictionary,student: Dictionary) -> bool:
	if int(student.paper)>0:return false
	var peer := int(student.peer)
	var id: int=school._give(peer,student.project,false,false,true)
	if id<=0:
		if not student.has("retry_at"):school._notice(peer,"Your assessment paper could not be created. Stay in the classroom while the host retries.")
		student.retry_at=_now()+2.0
		return false
	var paper: Dictionary=school.papers[id]
	paper.class_round=-1
	paper.assessment_id=activity.id
	paper.replay=bool(student.get("replay",false))
	paper.room_class=room
	paper.room_bench=int(student.get("bench",-1))
	var desk: int=activity.students.values().find(student)
	var desk_count: int=activity.room.desks.size()
	paper.position=activity.room.desks[desk%desk_count]+Vector3(.29*floori(float(desk)/desk_count),.045,0)
	paper.held=paper.held and game.dc_lab.held_board(peer)<0
	if str(paper.course_id).begins_with("MTH"):paper.math_policy=school.course_bridge.paper_policy(student.project,false)
	student.paper=id
	school._notice(peer,"Your assessment is ready in room "+str(activity.room.number)+".")
	return true

func _withdraw_unissued(activity: Dictionary,identity: String,notify := true) -> void:
	var student: Dictionary=activity.students[identity]
	var attempt_id := str(school._enrollment_record(identity,activity.id,student.project,false).id)
	if Pending.withdraw(school.archive,identity,attempt_id,school._persist_archive)!=OK:return
	student.done=true
	if notify and int(student.peer)>0:school._notice(int(student.peer),"The assessment ended before your paper was issued. No mark was recorded.")

func _settle(activity: Dictionary,identity: String,expired: bool,reason: String) -> void:
	var student: Dictionary=activity.students[identity]
	var paper: Dictionary=school.papers.get(student.paper,{})
	if paper.is_empty():
		paper={"identity":identity,"owner":student.peer,"project":student.project,"answers":{},"mark":{},"revision":0,"class_round":-1,"assessment_id":activity.id,"room_class":activity.room.id,"lesson":false,"replay":bool(student.get("replay",false))}
	school._mark(paper,expired,reason)
	if not paper.mark.is_empty() or paper.get("grading_pending",false):
		student.done=true
		if school.papers.has(student.paper):
			paper.held=false
			paper.stowed=true
		school.broadcast()

func assigned_lab(peer: int) -> Dictionary:
	for room in ["dc_lab","ac_lab"]:
		var activity: Dictionary=classes.get(room,{})
		if activity.get("phase","")!="assignment":continue
		var student: Dictionary=activity.get("students",{}).get(str(school.identities.get(peer,"")),{})
		if not student.is_empty() and not student.get("done",true) and int(student.get("bench",-1))>=0:
			return {"bench":int(student.bench),"course":str(activity.course),"paper":int(student.get("paper",0))}
	return {}

func has_active_lab_assessment(peer: int,bench: int) -> bool:
	var assignment := assigned_lab(peer)
	return assignment.get("course","")=="ETY155" and int(assignment.get("bench",-1))==bench

func paper_action_allowed(peer: int,paper: Dictionary,op: String) -> bool:
	if not paper.mark.is_empty():return true
	var room := str(paper.room_class)
	var activity: Dictionary=classes.get(room,{})
	if activity.get("id","")!=paper.assessment_id or activity.get("phase","")!="assignment":return false
	if not _inside(peer,room) or _now()>=float(activity.deadline):return false
	var student: Dictionary=activity.students.get(paper.identity,{})
	if student.get("done",true) or not student.get("failure","").is_empty():return false
	if op=="trash":
		school._notice(peer,"Submit the assessment or wait for it to be collected.")
		return false
	return true

func paper_submitted(paper: Dictionary) -> void:
	var activity: Dictionary=classes.get(paper.room_class,{})
	var student: Dictionary=activity.get("students",{}).get(paper.identity,{})
	if not student.is_empty() and activity.id==paper.assessment_id:student.done=true

func _session_leaving() -> void:
	close_debug(false)
	if not DebugLog.audio_session.is_empty():DebugLog.set_audio_capture(DebugLog.audio_session,false)
	if is_instance_valid(classroom_events):classroom_events.disable()
	if not multiplayer.is_server():return
	lab_practice.finish()
	for activity in classes.values():
		if activity.phase!="assignment":continue
		for identity in activity.students:
			var student: Dictionary=activity.students[identity]
			if student.done:continue
			if int(student.peer)==1 and int(student.paper)>0:_settle(activity,identity,false,"Session ended before the assessment was completed.")
			else:_withdraw_unissued(activity,identity,false)
	DebugLog.finish_all_sessions()

func _reset() -> void:
	DebugLog.finish_all_sessions()
	if multiplayer.is_server():lab_practice.finish()
	if is_instance_valid(classroom_events):
		classroom_events.disable()
		classroom_events.enabled=CLASSROOM_EVENTS_ENABLED
	classes.clear()
	formal_class.clear()
	formal_public.clear()
	unattended.clear()
	public_classes.clear()
	sent_animation_revisions.clear()
	sent_presentation_revisions.clear();presentation_geometry_cache.clear();presentation_resync_at.clear()
	if is_instance_valid(picker):
		picker.queue_free()
		picker=null

func debug_open() -> bool:
	return is_instance_valid(debug_inspector) and debug_inspector.visible

func close_debug(restore_controls:=true) -> bool:
	var opened:=debug_open()
	var owned:=debug_owns_controls
	if not opened and not owned:return false
	# Clear ownership before hiding: visibility_changed may fire synchronously.
	debug_owns_controls=false
	if opened:
		if is_instance_valid(debug_inspector.sample_player):debug_inspector.sample_player.stop()
		debug_inspector.hide()
	if owned and restore_controls and is_instance_valid(game) and game.front.in_game and not game.front.leaving_game:
		# Do not call capture(): it dismisses unrelated menus and unpauses sessions.
		Input.mouse_mode=debug_previous_mouse_mode
		game.player.enabled=debug_previous_player_enabled
	return true

func _toggle_debug() -> void:
	if close_debug():return
	if not multiplayer.is_server() or DebugLog.order.is_empty() or not game.front.in_game or game.front.leaving_game:return
	if not is_instance_valid(debug_inspector):
		debug_inspector=DebugInspector.new()
		debug_inspector.hide()
		add_child(debug_inspector);debug_inspector.build()
		debug_inspector.capture_requested.connect(func():_capture_classroom_debug())
		debug_inspector.recovery_requested.connect(_recover_debug_class)
		debug_inspector.section_requested.connect(func():debug_live_snapshot_us=0;_capture_classroom_debug(false))
		# Native X, in-window Close, Escape/F8, and any external hide all
		# converge on the same idempotent input restoration.
		debug_inspector.visibility_changed.connect(func():
			if not debug_inspector.visible:close_debug())
	debug_previous_mouse_mode=Input.mouse_mode
	debug_previous_player_enabled=game.player.enabled
	debug_owns_controls=true
	game.release_mouse()
	# Capture on demand so a closed inspector never needs to rebuild the full report each second.
	_capture_classroom_debug()
	var local_room: String=game.campus.registry.locate(game.player.global_position)
	debug_inspector.selected_id=DebugLog.preferred_session(local_room)
	debug_inspector.rendered_signature=""
	debug_inspector.refresh()
	debug_inspector.popup_centered_clamped(Vector2i(1100,740),.90)

## The host may explicitly retry or cancel an unstarted room class from
## diagnostics. A selected archived session can never control another class.
func _recover_debug_class(id: String,action: String) -> void:
	if not multiplayer.is_server() or not is_instance_valid(debug_inspector):return
	var room: String=str(DebugLog.sessions.get(id,{}).get("snapshot",{}).get("Overview",{}).get("room",""))
	var state: Dictionary=game.faculty._lecture_host_state(room)
	if state.is_empty() or str(game.faculty._ai_activity(room).get("id",""))!=id:
		debug_inspector.status_label.text="This class is no longer active.";return
	if action=="retry":
		if not game.faculty.retry_lecture_preparation(room,id):
			debug_inspector.status_label.text="Preparation is not in a retryable state.";return
		debug_inspector.status_label.text="Retrying only unfinished material."
	elif action=="cancel":
		# The room-started arrival phase has no issued assessment or grade.
		# Formal scheduled classes retain their existing school exit controls.
		if not classes.has(room) or state.get("phase","")!="arrival":
			debug_inspector.status_label.text="Only an unstarted room class can be cancelled here.";return
		DebugLog.record(id,"preparation_cancelled",{"reason":"host_cancelled"})
		_terminate_unattended(room,{"id":id,"formal":false,"activity":state})
		unattended.erase(room)
		debug_inspector.status_label.text="Class cancelled. No assessment was started."
	_capture_classroom_debug()

func _capture_classroom_debug(full:=true) -> void:
	if not multiplayer.is_server() or not is_instance_valid(game.faculty):return
	var active: Array[String]=[]
	var refresh_selected: bool=full or (debug_open() and Time.get_ticks_usec()>=debug_live_snapshot_us)
	if refresh_selected:debug_live_snapshot_us=Time.get_ticks_usec()+3000000
	for room in classes:
		var state: Dictionary=classes[room]
		_capture_debug_session(str(state.id),str(room),state,state.get("teaching",{}),str(state.phase),state.get("classmates",{}),state.get("students",{}),full,refresh_selected)
		active.append(str(state.id))
	if school.formal_active() and not str(school.assessment_id).is_empty():
		var room_id:=str(school.activity.get("room",{}).get("id",""))
		_capture_debug_session(str(school.assessment_id),room_id,school.activity,school.presentation,str(school.phase),formal_class.get("classmates",{}),school.class_students,full,refresh_selected)
		active.append(str(school.assessment_id))
	DebugLog.finish_absent(active)
	if is_instance_valid(performance_capture):performance_capture.set_sessions(active)
	if refresh_selected and is_instance_valid(debug_inspector) and debug_inspector.visible:
		# Include frame history after updating the live session classification.
		var selected_id: String=debug_inspector.selected_id
		if DebugLog.sessions.has(selected_id) and DebugLog.sessions[selected_id].active and is_instance_valid(performance_capture):
			if str(DebugInspector.TABS[debug_inspector.tab_view.current_tab])=="Performance":
				DebugLog.snapshot(selected_id,{"Overview":DebugLog.sessions[selected_id].snapshot.get("Overview",{}),"Performance":performance_capture.snapshot(selected_id)})
		debug_inspector.refresh(full)
		var selected: Dictionary=DebugLog.sessions.get(debug_inspector.selected_id,{})
		var room:=str(selected.get("snapshot",{}).get("Overview",{}).get("room",""))
		var board: Node=game.faculty._lecture_stroke_board(room) if selected.get("active",false) else null
		debug_inspector.board_preview.texture=board.viewport.get_texture() if is_instance_valid(board) and board.active else null

func _assessment_debug_metadata(project: Dictionary) -> Dictionary:
	var metadata:={}
	for field in ["id","course","course_id","week","kind","difficulty","title","status","duration_seconds"]:
		if project.has(field):metadata[field]=project[field]
	metadata.question_count=project.get("questions",[]).size() if project.get("questions",[]) is Array else 0
	return metadata

func _capture_debug_session(id: String,room: String,state: Dictionary,presentation: Dictionary,phase: String,classmates: Dictionary,students: Dictionary,full:=true,refresh_selected:=true) -> void:
	if id.is_empty():return
	var faculty: Node=game.faculty
	var teacher:=str(state.get("teacher",""))
	var segment:=int(state.get("lecture_segment",0))
	var stages: Array=presentation.get("stages",[])
	var stage: Dictionary=stages[clampi(segment,0,stages.size()-1)] if not stages.is_empty() else {}
	var taught: Dictionary=state.get("lecture_taught_facts",{})
	var source: Dictionary=presentation.get("curriculum_source",{})
	var uncovered: Array=[]
	for fact: Dictionary in source.get("facts",[]):
		if not taught.has(fact.id):uncovered.append(fact.id)
	var note: Dictionary=state.get("lecture_board_note",{})
	var pending: Dictionary=state.get("lecture_delivery_pending",{})
	var session:=DebugLog.ensure(id)
	var overview:={"course":state.get("course",state.get("course_id","")),"week":state.get("week",0),"room":room,"teacher":teacher,"phase":phase,"elapsed_seconds":Time.get_unix_time_from_system()-float(session.started_at),"segment":segment,"objective":stage.get("learning_objective",stage.get("title","")),"selected_activity":pending.get("action",{}).get("type",""),"coverage":{"delivered":taught.size(),"required":source.get("facts",[]).size()},"paused":lecture_paused(room) or faculty.lesson_question_active(room) or get_tree().paused,"generation_status":state.get("ai_status",""),"curriculum_provenance":presentation.get("curriculum_provenance","not generated"),"board_revision":note.get("id",""),"preparation_failed":state.get("preparation_failed",false)}
	overview.merge(DebugLog.build_info(),true)
	overview.session_id=id
	overview.player_count=game.session.roster.size()
	overview.npc_student_count=classmates.size()
	overview.pause_reason="unattended" if lecture_paused(room) else ("question" if faculty.lesson_question_active(room) else ("tree_paused" if get_tree().paused else "none"))
	overview.preparation=state.get("lecture_preparation",{})
	overview.preparation_failures=state.get("lecture_preparation_failures",{})
	overview.can_cancel_preparation=classes.has(room) and phase=="arrival"
	overview.processing=state.has("lecture_processing_until") or state.has("lecture_processing_remaining_ms")
	overview.activity_mode="question" if overview.pause_reason=="question" else "paused" if overview.paused else "erasing" if LessonBoardState.remaining(note,Time.get_unix_time_from_system())>0. and note.get("erasing",false) else "drawing" if LessonBoardState.remaining(note,Time.get_unix_time_from_system())>0. else "slide_inspection" if state.has("lecture_slide_inspection") else "reflection" if overview.processing else "instruction"
	var previous: Dictionary=session.snapshot.get("Overview",{})
	# Keep transition history and live progress even with the inspector closed.
	# Full reports are taken on lifecycle changes, explicit capture, or for the selected open session.
	var changed: bool=previous.is_empty() or previous.get("phase")!=phase or previous.get("segment")!=segment or previous.get("curriculum_provenance")!=overview.curriculum_provenance
	if bool(session.get("detailed_recording",false)):
		DebugLog.record(id,"diagnostic_sample",{"overview":overview,"cost_ms":performance_capture.latest_costs if is_instance_valid(performance_capture) else {}})
	if not full and not changed and (not refresh_selected or not debug_open() or debug_inspector.selected_id!=id):
		DebugLog.snapshot_overview(id,overview)
		return
	var visible_section: String=DebugInspector.TABS[debug_inspector.tab_view.current_tab] if debug_open() and debug_inspector.selected_id==id else ""
	var wanted:=func(section: String):return full or section==visible_section or (changed and section in ["Curriculum","Segments","Validation"])
	var sections: Dictionary={"Overview":overview}
	var semantic=preload("res://scripts/campus/ai/classroom_ai_context.gd")
	if wanted.call("Curriculum"):
		sections.Curriculum={"source":source,"recipe":presentation.get("curriculum_recipe",{}),"stages":stages,"provenance":presentation.get("curriculum_provenance",""),"taught_facts":taught,"uncovered":uncovered,"objective_progress":LessonPlan.objective_progress(presentation,state)}
	if wanted.call("Segments"):
		sections.Segments={"current":stage,"planned":stages,"pending_delivery":semantic.semantic(pending),"selection":state.get("lecture_debug_selection",{}),"retry":semantic.semantic(state.get("lecture_retry_action",{})),"segment_plans":state.get("lecture_segment_plans",state.get("segment_plans",{})),"current_minisegment":state.get("lecture_current_minisegment",{}),"concept_delivery":state.get("lecture_concept_progress",state.get("concept_progress",{})),"generation_status":state.get("lecture_plan_status",""),"note":"Planned content and actual completed delivery are tracked separately. Expanding a plan shows its instructions and completion evidence."}
	if wanted.call("Students"):
		var participants: Array=[]
		for student: Dictionary in students.values():participants.append({"peer":student.get("peer",0),"done":student.get("done",false),"signed":student.get("signed",true)})
		sections.Students={"classmates":classmates,"players":participants}
	if wanted.call("Teacher"):
		var person: Dictionary=preload("res://scripts/campus/academics/class_character_profile.gd").teacher(teacher) if not teacher.is_empty() else {}
		var teacher_summary: Dictionary={}
		for field in ["id","name","personality","traits","teaching_style","knowledge_domains"]:
			if person.has(field):teacher_summary[field]=person[field]
		sections.Teacher={"character":teacher_summary,"profile":DebugProfiles.for_character(person) if not person.is_empty() else {},"route":faculty.classroom_routes.get(room,{}),"gesture":{"active":faculty.reaction_pose.has(room),"requested":faculty.reaction_pose.get(room,{}).get("gesture",""),"mood":faculty.reaction_pose.get(room,{}).get("mood",""),"until_ms":faculty.reaction_pose.get(room,{}).get("until",0)}}
		if not person.is_empty():sections.Teacher.mind=faculty.character_mind.context(person,Time.get_ticks_msec())
	if wanted.call("Whiteboard"):
		var include_geometry: bool=full or (debug_open() and debug_inspector.raw_json)
		sections.Whiteboard={"note":note if include_geometry else semantic.board(note),"settled_objects":LessonBoardState.settled_objects(note) if include_geometry else semantic.board(note).get("objects",[]),"seconds_remaining":LessonBoardState.remaining(note,Time.get_unix_time_from_system()),"queued_commands":state.get("question_board_queue",[]) if include_geometry else semantic.semantic(state.get("question_board_queue",[])),"last_error":state.get("question_board_error","")}
		var current_slide: Dictionary=state.get("lecture_presentation_slide",{})
		sections.Whiteboard.slide=current_slide if include_geometry else semantic.semantic(current_slide)
		sections.Whiteboard.slide_annotations=state.get("lecture_slide_annotations",{}) if include_geometry else semantic.semantic(state.get("lecture_slide_annotations",{}))
		sections.Whiteboard.slide_inspection=semantic.semantic(state.get("lecture_slide_inspection",{}))
	if wanted.call("Animation"):
		sections.Animation={"description":Visuals.description(state)}
		sections.Animation.session_id=state.get("presentation_session_id","")
		sections.Animation.speech_clock=state.get("presentation_audio_sample",{})
		sections.Animation.validation=state.get("lecture_presentation_slide",{}).get("generation_validation",{})
		if full:sections.Animation.presentation=Visuals.presentation_checkpoint(state)
		if full or (debug_open() and debug_inspector.raw_json):sections.Animation.checkpoint=Visuals.view(state,false,true) if state.has("visual_playback") else {}
	if wanted.call("AI"):
		sections.AI={"metrics":state.get("lecture_metrics",{}),"model":game.host_openai.model,"status":state.get("ai_status","")}
		sections.AI.presentation_generation=state.get("presentation_generation",{})
		if game.host_openai.has_method("request_diagnostics"):sections.AI.requests=game.host_openai.request_diagnostics()
	if wanted.call("Validation"):
		sections.Validation={"source_errors":source.get("errors",[]),"curriculum_error":state.get("curriculum_error",presentation.get("curriculum_error","")),"preparation_failed":state.get("preparation_failed",false),"uncovered":uncovered,"plan_validation":state.get("lecture_segment_plans",{}).get(str(segment),{}).get("validation",{})}
	if wanted.call("Runtime"):
		var runtime: Dictionary={}
		for key in state:
			if key in ["lecture_curriculum","lecture_board_note","lecture_segment_plans","segment_plans"]:continue
			if str(key).begins_with("lecture_") or str(key).begins_with("question_board_") or key in ["phase","deadline","ai_waiting","ai_status","curriculum_error","preparation_failed","assessment_plan_state","_board_pause_reasons","_lecture_generation","_lecture_rng_seed","_lecture_rng_state"]:
				runtime[key]=state[key] if full else semantic.semantic(state[key])
		var preferences: Dictionary=game.client_preferences.values
		var config: Dictionary={}
		for name in ["teacher_speech","teacher_subtitles","teacher_mic_sensitivity","microphone_mode","microphone_noise_gate","microphone_muted"]:
			if preferences.has(name):config[name]=preferences[name]
		runtime.local_configuration=config
		sections.Runtime=runtime
	if wanted.call("Assessment"):
		var assessments: Array=[]
		for student: Dictionary in students.values():
			var project: Dictionary=student.get("project",{})
			if not project.is_empty():assessments.append({"peer":student.get("peer",0),"project":_assessment_debug_metadata(project)})
		sections.Assessment={"plan_state":game.school.formal_assessment_plan if is_same(state,game.school.activity) else state.get("assessment_plan_state",{}),"required_objectives":source.get("objectives",[]),"covered_facts":taught,"uncovered_facts":uncovered,"classmate_project":_assessment_debug_metadata(state.get("classmate_assessment",{})),"player_assessments":assessments}
	if wanted.call("Performance"):sections.Performance=performance_capture.snapshot(id) if is_instance_valid(performance_capture) else {}
	if wanted.call("Microphone / STT"):
		var microphone:=get_tree().root.get_node_or_null("MicrophoneCapture")
		sections["Microphone / STT"]={"local_capture":microphone.diagnostic if is_instance_valid(microphone) else {"active":false},"local_input_device":AudioServer.input_device,"input_mix_rate_hz":AudioServer.get_mix_rate(),"output_pcm":"16 kHz signed PCM16 mono","recognition_model":game.host_openai.stt_model,"local_voice_router":faculty.natural_voice.diagnostic if is_instance_valid(faculty.natural_voice) else {},"scope":"Host-local microphone and NPC router; no raw audio exported."}
	if wanted.call("Audio"):
		sections.Audio={"tts_model":game.host_openai.tts_model,"synthesis":faculty.speech_synth.diagnostics() if is_instance_valid(faculty.speech_synth) else {},"playback":faculty.speech_player.diagnostics() if is_instance_valid(faculty.speech_player) else {},"pending_network":faculty.pending_voice.size()}
	DebugLog.snapshot(id,sections,true)

func _stage(activity: Dictionary) -> Dictionary:
	if LessonPlan.coverage_driven(activity,activity.teaching):
		if not activity.has("lecture_curriculum"):return {}
		return LessonPlan.current_stage(activity,activity.teaching)
	var duration:=lesson_duration(activity)
	var effective_now:=float(activity.get("unattended_at",simulation_pause_started if simulation_pause_started>=0. else _now()))
	var elapsed := maxf(0.,duration-maxf(0.0,float(activity.deadline)-effective_now))
	var board := LessonBoardState.at(activity.teaching,str(activity.title),elapsed,duration)
	if activity.get("ai_teaching",false):
		board["teaching_step"]=LessonPlan.step(board,elapsed,duration)
	return board

static func lesson_duration(activity: Dictionary) -> float:
	return float(activity.get("teaching",{}).get("duration_seconds",LessonSeconds))

func _publish() -> void:
	var next_sent: Dictionary={}
	var next_presentations: Dictionary={}
	var stages: Dictionary={}
	var projected_stages: Dictionary={}
	var classmate_views: Dictionary={}
	var host_now:=Time.get_unix_time_from_system()
	for room in classes:
		var activity: Dictionary=classes[room]
		if activity.phase!="lesson" or not activity.has("visual_slides"):continue
		var stage:=_stage(activity)
		stages[room]=stage
		if not lecture_paused(room):Visuals.select_slide(activity,int(stage.get("index",0)),_now())
	for peer in game.session.roster:
		if int(peer)!=multiplayer.get_unique_id() and (not game.session.online or not game.session.peer_connected_now(int(peer))):continue
		var public := {}
		var identity := str(school.identities.get(peer,""))
		for room in classes:
			var activity: Dictionary=classes[room]
			var student: Dictionary=activity.students.get(identity,{})
			var in_room:=_inside(int(peer),room)
			var stage: Dictionary={}
			if in_room and activity.phase=="lesson":
				if not stages.has(room):stages[room]=_stage(activity)
				if not projected_stages.has(room):
					var shared: Dictionary=stages[room].duplicate(false)
					if shared.has("board_note"):shared.board_note=LessonBoardState.project_note(shared.board_note,host_now)
					if shared.get("presentation_slide",{}).get("automatic",false):
						var context:="%s:%d:%d"%[activity.id,int(activity.get("_lecture_generation",0)),int(shared.get("index",0))]
						presentation_geometry_cache[room]=LessonBoardState.prepare_slide_transport(shared.presentation_slide,context,presentation_geometry_cache.get(room,{}))
					projected_stages[room]=shared
				stage=projected_stages[room].duplicate(false)
				if stage.has("presentation_slide"):
					var geometry: Dictionary=presentation_geometry_cache.get(room,{}) if stage.presentation_slide.get("automatic",false) else {}
					var known: Dictionary=sent_presentation_revisions.get(peer,{}).get(room,{})
					var full: bool=geometry.is_empty() or known.get("geometry_key","")!=geometry.get("key","")
					stage.presentation_slide=LessonBoardState.project_slide(stage.presentation_slide,host_now,full,known.get("scenes",{}),geometry.get("geometry",{}))
					if stage.presentation_slide.get("automatic",false):next_presentations.get_or_add(peer,{})[room]=LessonBoardState.slide_transport_receipt(stage.presentation_slide)
			public[room]={"id":activity.id,"number":activity.room.number,"course":activity.course,"teacher":activity.get("teacher",""),"week":activity.week,"title":activity.title,"phase":activity.phase,"seconds":maxf(0.0,float(activity.deadline)-float(activity.get("unattended_at",simulation_pause_started if simulation_pause_started>=0. else _now()))),"signed":not student.is_empty(),"done":student.get("done",false),"stage":stage,"ai_status":activity.get("ai_status",""),"ai_teaching":activity.get("ai_teaching",false),"unattended":lecture_paused(room),"preparation_failed":bool(activity.get("preparation_failed",false))}
			public[room].coverage_driven=LessonPlan.coverage_driven(activity,activity.get("teaching",{}))
			if activity.phase=="lesson" and is_instance_valid(classroom_events) and classroom_events.teaching_break_remaining(str(activity.id),_now())>0.:
				public[room].ai_status="Short lecture break"
			if in_room:
				# Shared public student projection is identical for every viewer
				# in this room; do not recompute it once per connected peer.
				if not classmate_views.has(room):classmate_views[room]=classroom_students.snapshot(activity,_now())
				public[room].classmates=classmate_views[room]
			if in_room and activity.phase=="lesson":
				if activity.has("visual_playback"):
					var revision: int=activity.visual_playback.revision
					var visual_key: String="%s:%d"%[activity.id,revision]
					var show_full: bool=sent_animation_revisions.get(peer,{}).get(room,"")!=visual_key
					var animation:=Visuals.view(activity,game.faculty.lesson_question_active(room),show_full)
					if not animation.is_empty():
						public[room].animation=animation
						next_sent.get_or_add(peer,{})[room]=visual_key
				public[room].raised_peers=_raised_lecture_peers(activity,room)
		if int(peer)==multiplayer.get_unique_id():receive(public)
		elif game.session.online and game.session.peer_connected_now(int(peer)):receive.rpc_id(int(peer),public)
	sent_animation_revisions=next_sent
	sent_presentation_revisions=next_presentations
	for room in presentation_geometry_cache.keys():
		if not classes.has(room) or classes[room].get("phase","")!="lesson":presentation_geometry_cache.erase(room)
	for key in presentation_resync_at.keys():
		if host_now*1000.-float(presentation_resync_at[key])>30000.:presentation_resync_at.erase(key)

@rpc("authority","call_remote","reliable")
func receive(public: Dictionary) -> void:
	var missing: Array=[]
	for room in public:
		var previous: Dictionary=public_classes.get(room,{})
		var same_class: bool=previous.get("id","")==public[room].get("id","")
		var stage: Dictionary=public[room].get("stage",{})
		if stage.has("board_note"):stage.board_note=LessonBoardState.receive_note(stage.board_note,Time.get_unix_time_from_system())
		if stage.has("presentation_slide"):
			var packet: Dictionary=stage.presentation_slide
			stage.presentation_slide=LessonBoardState.receive_slide(packet,Time.get_unix_time_from_system(),previous.get("stage",{}).get("presentation_slide",{}) if same_class else {})
			var faculty: Node=game.get("faculty")
			if not multiplayer.is_server() and is_instance_valid(faculty) and faculty.has_method("receive_presentation_audio_cue"):faculty.receive_presentation_audio_cue(str(room),str(public[room].get("id","")),stage.presentation_slide)
			if stage.presentation_slide.is_empty() and not packet.is_empty():missing.append({"room":room,"id":public[room].get("id",""),"geometry":packet.get("_geometry_key","")})
		var next: Dictionary=public[room].get("animation",{})
		if next.is_empty() or next.has("scene"):continue
		var animation: Dictionary=previous.get("animation",{})
		if same_class and animation.get("revision",-1)==next.revision and animation.has("scene"):
			next.scene=animation.scene
		else:public[room].erase("animation")
	public_classes=public
	received_at=Time.get_ticks_msec()
	for item: Dictionary in missing:_request_presentation_snapshot(str(item.room),str(item.id),str(item.geometry))

func _request_presentation_snapshot(room: String,class_id: String,geometry_key: String) -> void:
	var now:=Time.get_unix_time_from_system()*1000.
	var key:="receive:"+room
	if now-float(presentation_resync_at.get(key,0.))<1000.:return
	presentation_resync_at[key]=now
	if multiplayer.is_server():
		_resend_presentation_to.call_deferred(multiplayer.get_unique_id(),room)
	elif game.session.online:_presentation_resync.rpc_id(1,room,class_id,geometry_key)

func _resend_presentation_to(peer: int,room: String) -> void:
	sent_presentation_revisions.get(peer,{}).erase(room)
	_publish()

@rpc("any_peer","call_remote","reliable")
func _presentation_resync(room: String,class_id: String,geometry_key: String) -> void:
	if not multiplayer.is_server():return
	var peer:=multiplayer.get_remote_sender_id()
	if not game.session.roster.has(peer) or not classes.has(room) or str(classes[room].get("id",""))!=class_id or classes[room].get("phase","")!="lesson" or not _inside(peer,room):return
	if geometry_key.length()>512:return
	var key:="send:%d:%s"%[peer,room]
	var now:=Time.get_unix_time_from_system()*1000.
	if now-float(presentation_resync_at.get(key,0.))<500.:return
	presentation_resync_at[key]=now
	sent_presentation_revisions.get(peer,{}).erase(room)
	_publish.call_deferred()

func _build_sign(room: String) -> void:
	var info: Dictionary=game.campus.registry.get_room(room)
	if info.is_empty():return
	var center: Vector3=game.campus.registry.vector(info.center)
	var floor_y: float=game.campus.registry.vector(info.get("bounds_min",[center.x,0.0,center.z])).y
	var room_size: Vector3 = game.campus.registry.vector(info.size)
	var desk := Vector3(center.x+(-4.45 if float(info.door[0])>center.x else 4.45),floor_y,center.z - room_size.z * .5 + 2.15)
	# Lab class tables sit near the entry aisle so they are visible and reachable
	# without colliding with the instructor, lab benches, or equipment.
	if room in ["ac_lab", "dc_lab"]:
		# M101 racks line the south wall. M103 benches occupy the north end.
		var wall_side := 1.0 if room == "ac_lab" else -1.0
		# Keep the signup table beside the physical teaching surface. M101's
		# right-hand cabinet also needs clearance behind the table.
		var side_offset := 3.8 if room == "ac_lab" else -4.45
		var wall_inset := 1.7 if room == "ac_lab" else .64
		desk = Vector3(center.x + side_offset, floor_y, center.z + wall_side * (room_size.z * .5 - wall_inset))
	if room in ["ac_lab", "dc_lab"]:
		var class_table:=StaticBody3D.new()
		class_table.position=desk
		class_table.collision_layer=5;class_table.collision_mask=0
		class_table.set_meta("role","lecture_desk");class_table.set_meta("room",room)
		class_table.set_meta("label","Lab Guide")
		add_child(class_table)
		var table_hit:=CollisionShape3D.new();var table_shape:=BoxShape3D.new();table_shape.size=Vector3(1.5,.12,.85);table_hit.shape=table_shape;table_hit.position.y=.78;class_table.add_child(table_hit)
		game._box(class_table,Vector3(0,.78,0),Vector3(1.5,.12,.85),Color("a98265"))
		for x in [-.65,.65]:
			for z in [-.32,.32]:
				var leg_position := Vector3(x,.38,z)
				var leg_size := Vector3(.07,.76,.07)
				game._box(class_table,leg_position,leg_size,Color("53666e"))
				var leg := CollisionShape3D.new()
				var shape := BoxShape3D.new()
				shape.size = leg_size
				leg.shape = shape
				leg.position = leg_position
				class_table.add_child(leg)
		for x in [-.61,.61]:game._box(class_table,Vector3(x,.70,0),Vector3(.055,.08,.60),Color("53666e"))
	var body := StaticBody3D.new()
	body.position=desk+Vector3(.48,.87,.05)
	body.collision_layer=4
	body.collision_mask=0
	body.set_meta("role","lecture_attendance")
	body.set_meta("room",room)
	body.set_meta("label","Sign attendance")
	add_child(body)
	game._box(body,Vector3.ZERO,Vector3(.30,.055,.22),Color("e5d9b6"))
	var hit := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size=Vector3(.45,.20,.35)
	hit.shape=shape
	body.add_child(hit)
	var marker := Label3D.new()
	marker.position.y=.12
	marker.text="!"
	marker.font_size=42
	marker.pixel_size=.0025
	marker.modulate=Color("ffdb6e")
	marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	body.add_child(marker)
	var board := TeachingBoard.new()
	add_child(board)
	const Layout=preload("res://scripts/campus/academics/classroom_layout.gd")
	board.mount_on_whiteboard(Layout.whiteboard_position(info),Layout.whiteboard_normal(info),Layout.CLASSROOM_BOARD_SIZE)
	board.set_room_active(false)
	signs[room]={"body":body,"marker":marker,"board":board,"desk":desk,"lesson_key":""}

func _update_views() -> void:
	var elapsed := (Time.get_ticks_msec()-received_at)/1000.0
	var visible_cards := []
	var local_room: String = game.campus.registry.locate(game.player.global_position)
	var show_local_only := public_classes.has(local_room)
	var showing_projector:=false
	for room in signs:
		var info: Dictionary=public_classes.get(room,{})
		var sign: Dictionary=signs[room]
		var phase := str(info.get("phase",""))
		var remaining := float(info.get("seconds",0))-(0.0 if info.get("unattended",false) else elapsed)
		var signing := phase=="arrival" or (phase=="lesson" and (bool(info.get("coverage_driven",false)) or remaining>0))
		sign.body.visible=signing
		sign.body.collision_layer=4 if signing else 0
		sign.marker.text="✓" if info.get("signed",false) else "!"
		var physical_board_event: bool=is_instance_valid(classroom_events) and classroom_events.enabled and is_instance_valid(classroom_events.service) and classroom_events.service.rooms.has(room) and classroom_events.service.rooms[room].round.mode=="board"
		var projected_event: bool=is_instance_valid(classroom_events) and is_instance_valid(classroom_events.projector) and classroom_events.projector.active_room==room and is_instance_valid(classroom_events.projector.board) and classroom_events.projector.board.visible
		var event_board_active: bool=physical_board_event or projected_event
		var in_room: bool=game.front.in_game and game.campus.registry.room_contains(room,game.player.global_position)
		var stage_ready: bool=not info.get("stage",{}).is_empty()
		var teaching: bool=info.get("phase","")=="lesson" and not event_board_active and stage_ready and in_room
		var animation: Dictionary=info.get("animation",{})
		var board: Node3D=sign.board
		var display_stage: Dictionary=info.get("stage",{}).duplicate(false)
		if display_stage.has("presentation_slide") and is_instance_valid(game.faculty):display_stage.presentation_slide=game.faculty.remote_presentation_slide(str(room),str(info.get("id","")),display_stage.presentation_slide)
		# A temporary presentation never owns the synchronized physical ink.
		var use_board: bool=info.get("phase","")=="lesson" and in_room and stage_ready
		if board.active!=use_board:board.set_room_active(use_board)
		var lesson_key := "%s:%d:%s:%s:%s" % [info.id,int(display_stage.get("index",0)),str(display_stage.get("presentation_slide",{}).get("id","")),str(display_stage.get("focus_slide","")),str(projected_event)] if use_board else ""
		if sign.lesson_key!=lesson_key:
			sign.lesson_key=lesson_key
			if use_board:board.show_content(info.course,"lesson",info.title,display_stage,"Room "+str(info.number))
			sign.erase("visual_received")
		if use_board:
			board.show_board_note(info.stage.get("board_note",{}))
			board.show_presentation_slide(display_stage.get("presentation_slide",{}) if teaching else {})
			var key:="%s:%d:%s"%[info.id,int(animation.get("revision",0)),str(animation.get("playing",false))]
			var visual_stamp:=[received_at,key,teaching]
			if sign.get("visual_received",[])!=visual_stamp:
				sign.visual_received=visual_stamp
				board.show_animation(key,animation if teaching else {})
		if not game.front.in_game or info.is_empty() or (phase!="arrival" and not teaching and (not info.signed or info.done)):continue
		if show_local_only and room != local_room: continue
		visible_cards.append(room)
		if not cards.has(room):
			var panel := PanelContainer.new()
			panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
			panel.add_theme_stylebox_override("panel",Tokens.surface(Tokens.SURFACE,Tokens.BORDER,8))
			var label := UI.text("")
			label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.custom_minimum_size.x=250.
			panel.add_child(label)
			announcements.add_child(panel)
			cards[room]=panel
		var seconds := maxi(0,ceili(remaining))
		var title := "Class starting" if info.phase=="arrival" else "Assessment" if info.phase=="assignment" else "Lesson"
		if info.phase=="lesson":title="Preparing lecture" if not stage_ready else ("Lesson paused" if info.get("unattended",false) else str(info.get("stage",{}).get("teaching_step",{}).get("title",title)))
		var text := "%s · %s\n%s · Week %d   %d:%02d" % [title,info.number,info.course,info.week,seconds/60,seconds%60]
		var stage: Dictionary=info.get("stage",{})
		if info.phase=="arrival" and info.get("preparation_failed",false):
			text="Preparation failed · %s\n%s · Week %d"%[info.number,info.course,info.week]
		elif info.phase=="arrival" and seconds==0 and info.get("ai_teaching",false):
			text="Preparing lecture · %s\n%s · Week %d"%[info.number,info.course,info.week]
		elif info.phase=="lesson" and not stage_ready:
			text="%s · %s\n%s · Week %d"%[title,info.number,info.course,info.week]
		elif info.phase=="lesson" and (info.get("ai_teaching",false) or info.get("coverage_driven",false)) and str(stage.get("class_objective",""))!="":
			text="%s · %s\n%s · Week %d   Segment %d / %d" %[title,info.number,info.course,info.week,int(stage.get("index",0))+1,int(stage.get("count",1))]
		if not str(stage.get("activity_label","")).is_empty():text+="\nActivity: "+str(stage.activity_label)
		if not str(info.get("ai_status","")).is_empty():text+="\n"+str(info.ai_status)
		if info.get("preparation_failed",false) and multiplayer.is_server():text+="\n[F8] Retry preparation or cancel"
		if teaching and not info.get("unattended",false) and stage.get("awaiting_answer",false):text+="\nTeacher is waiting for an answer"
		if teaching and info.signed:text+="\n[%s] %s"%[OS.get_keycode_string(game.player.keys.raise_hand),"Lower hand" if multiplayer.get_unique_id() in info.get("raised_peers",[]) else "Raise hand"]
		var label: Label=cards[room].get_child(0)
		if label.text!=text:label.text=text
	if not showing_projector and is_instance_valid(lesson_projector) and lesson_projector.active:
		lesson_projector.set_room_active(false)
		projector_room=""
	for room in cards.keys():
		if room not in visible_cards:
			cards[room].queue_free()
			cards.erase(room)

func _lesson_projection(room: String,board: Node3D) -> Node3D:
	if not is_instance_valid(lesson_projector):
		lesson_projector=TeachingBoard.new()
		add_child(lesson_projector)
		game._box(lesson_projector,Vector3(0,1.27,0),Vector3(5.7,.11,.13),Color("455462"))
		game._box(lesson_projector,Vector3(0,-1.24,0),Vector3(5.6,.05,.07),Color("394855"))
	if projector_room!=room:
		projector_room=room
		lesson_projector.global_transform=board.global_transform
		lesson_projector.position.z+=.1
		lesson_projector.position.y+=.06
	return lesson_projector
