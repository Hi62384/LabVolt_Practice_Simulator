extends SceneTree
## Integration regressions for AI lesson completion, lost guests and host-side movement.
const Computer = preload("res://scripts/campus/computers/computer_sessions.gd")
const Phone = preload("res://scripts/campus/phones/phone_network.gd")
const Elevator = preload("res://scripts/campus/elevator/elevator_service.gd")
const Geometry = preload("res://scripts/campus/elevator/elevator_geometry.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(Computer.bounded_request({"op":"save","text":"ok"}))
	assert(not Computer.bounded_request({"op":"save","text":"x".repeat(Computer.MAX_REQUEST_BYTES)}),"Oversized computer RPC accepted")
	assert(not Computer.bounded_request({"op":"restore","profile":"forged"}),"Client-owned identity accepted")
	assert(Phone.bounded_request("message","hello"))
	assert(not Phone.bounded_request("message","z".repeat(241)),"Oversized phone message accepted")
	var interior_button: Vector3=Geometry.control_position(0,0)
	assert(Elevator._inside(interior_button,0),"Elevator cabin control must be inside the cabin")

	var game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for frame in 4:
		await process_frame
	game.front.entered()
	var session=game.session
	session.roster[2]={"name":"Audit guest"}
	session.pose_epochs[2]=0
	var start_pose:=Vector3(13,0,-18)
	session.poses[2]={"position":start_pose}
	for i in 100:
		session.last_pose[2]=Time.get_ticks_msec()
		var current: Vector3=session.poses[2].position
		session.accept_pose(2,{"position":current+Vector3(.395,0,0),"pose_epoch":0})
	assert(session.poses[2].position.distance_to(start_pose)<1.0,"Movement rate limit grants free distance per packet")
	session.online=true
	session.poses[2].position=Vector3(23,0,30)
	session._travel(2,true)
	assert(not session.shop_returns.has(2),"Remote peer entered shop from arbitrary location")
	session.poses[2].position=start_pose
	session._travel(2,true)
	assert(session.shop_returns.has(2) and session.poses[2].position==Vector3(26,0,3),"Legitimate menu shop entry was rejected")
	session._travel(2,false)
	assert(not session.shop_returns.has(2),"Legitimate shop exit was rejected")
	session.online=false
	# Offline menu shop may be launched from any saved player position.
	session.poses[2].position=Vector3(23,0,30)
	session._travel(2,true)
	assert(session.shop_returns.has(2),"Offline menu shop refused an ordinary entry")
	session._travel(2,false)

	var school=game.school
	var token: String=Crypto.new().generate_random_bytes(24).hex_encode()
	school.mode="Class"
	school.phase="lesson"
	school.class_students[token]={"done":false,"replay":false}
	school.identities[2]=token
	school._fail_departing(token,2)
	assert(not school.archive.has(token) or school.archive[token].is_empty(),"Disconnected guest was assigned an official zero")
	# Use a real worksheet produced by the game; a partial synthetic
	# dictionary would crash the unrelated SchoolWorld render/grade pipeline.
	var project: Dictionary=school.course_bridge.generate("ETY155",1,"lecture",0,123)
	assert(not project.is_empty() and not project.has("error"))
	var paper_id: int=school._give(2,project,false,false)
	assert(paper_id>0)
	school.papers[paper_id].class_round=701
	school.papers[paper_id].answers["0"]="retained"
	school.papers[paper_id].held=true
	school.round_id=701
	school.phase="assignment"
	session.roster.erase(2)
	school.roster_changed()
	assert(school.papers[paper_id].owner==0 and bool(school.papers[paper_id].get("stowed",false)),"Disconnected held assessment was not preserved")
	session.roster[3]={"name":"Returning guest"}
	school._identify(3,token)
	assert(school.papers[paper_id].owner==3 and school.papers[paper_id].answers["0"]=="retained" and not school.papers[paper_id].get("stowed",false) and not school.papers[paper_id].held,"Reconnect lost answers or left the paper inaccessible")
	# Restore the fixture to Freeplay so the main game timer cannot grade a
	# synthetic active class during test teardown.
	school.class_students.clear()
	school.papers.clear()
	school.identities.erase(3)
	school.mode="Freeplay"
	school.phase="freeplay"

	# Only the host remains connected after the reconnect check. Explicitly
	# choose zero NPC classmates rather than relying on automatic attendance.
	session.roster.erase(3)
	session.poses.erase(3)
	var classes=game.lecture_classes
	const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
	var room: String="dc_lab"
	game.faculty.current[room]="mr_phillips"
	var desk: Vector3=classes.signs[room].desk
	game.player.global_position=desk
	var error: String=classes._start(room,{"kind":"lab","course_id":"ETY155","week":1,"difficulty":0,"npc_student_count":0})
	assert(error.is_empty(),error)
	var activity: Dictionary=classes.classes[room]
	assert(activity.students.is_empty() and activity.classmates.is_empty(),"Fixture must have zero enrolled learners")
	assert(classes.human_present(room),"The unsigned host observer must be in the room")
	assert(Plan.coverage_driven(activity,activity.teaching),"Ordinary lab must use the current coverage-driven lifecycle")
	# Let the real arrival transition establish its timers and waiting state.
	activity.ai_teaching=true
	activity.deadline=classes._now()-1.0
	classes._advance()
	assert(activity.phase=="lesson" and activity.ai_waiting,"AI lab did not enter lesson preparation")
	var archive_before: Dictionary=school.archive.duplicate(true)
	# With no human present, expiry may not advance or grade a lesson.
	activity.deadline=classes._now()-1.0
	var deadline: float=activity.deadline
	game.player.global_position=Vector3(9000,9000,9000)
	classes._process(.25)
	assert(classes.lecture_paused(room) and activity.phase=="lesson" and activity.deadline==deadline,"Unattended lab must freeze even after the old deadline")
	game.player.global_position=desk
	classes.update_unattended()
	assert(not classes.lecture_paused(room),"Returning observer must resume the same class")
	# Prepare the real trusted lab curriculum through the faculty's normal
	# readiness gate. No external model or wall-clock wait is needed.
	assert(game.faculty._curriculum_ready(room,activity,activity.teaching,false),"Trusted lab curriculum failed validation")
	assert(not activity.ai_waiting and activity.has("lecture_curriculum"))
	classes.classroom_events.enabled=false # Isolate the lesson/assessment lifecycle from optional events.
	activity.deadline=classes._now()-1.0
	classes._advance()
	assert(activity.phase=="lesson","An expired timer must not bypass undelivered course material")
	# Replay deterministic, grounded completion receipts at the same boundary
	# used by the faculty after narration. Verify each real segment advances;
	# never fake the final phase, skip coverage, or call _begin_assignment.
	var stages: Array=activity.teaching.stages
	assert(not stages.is_empty())
	var serial:=0
	for index in stages.size():
		assert(int(activity.get("lecture_segment",0))==index)
		var stage: Dictionary=stages[index]
		var steps: Array=stage.steps
		var ids: Array=stage.get("required_fact_ids",[])
		assert(not steps.is_empty() and steps.size()==ids.size(),"Invalid lab coverage source")
		for offset in steps.size():
			serial+=1
			var action: Dictionary={"type":"explain","offset":offset,"count":steps.size(),"fact":steps[offset],"expected_fact_id":str(ids[offset]),"curriculum_fact":true,"supplementary":stage.get("supplementary",false)}
			var receipt: Dictionary=Plan.grounded_delivery(stage,action,str(action.fact))
			assert(receipt.validated,"Trusted lab explanation failed grounding")
			action.delivery_validated=receipt.validated
			action.covered_fact_ids=receipt.fact_ids
			activity.lecture_delivery_pending={"serial":serial,"segment":index,"action":action}
			assert(Plan.finish_delivery(activity,serial,false),"Completed lab delivery was rejected")
		classes._advance()
		if index<stages.size()-1:
			assert(activity.phase=="lesson" and int(activity.lecture_segment)==index+1,"Completed lab segment did not advance")
	assert(Plan.completed_presentation(activity.teaching,activity).coverage_complete,"Lab coverage is incomplete")
	assert(activity.phase=="assignment","Completed AI lab with no learners remained stuck in lesson")
	assert(not activity.ai_waiting and not activity.has("assessment_plan_state"),"An empty enrollment must not wait for AI assessment authoring")
	assert(school.archive==archive_before and school.papers.is_empty(),"An unsigned observer must not receive an assessment or official mark")
	classes._advance()
	assert(not classes.classes.has(room),"An empty completed class did not release its room")
	print("AUDIT_CLASS_LIFECYCLE PASS")
	quit()
