extends SceneTree
## Host service fixtures with two human identities and one NPC, no AI/network.
const Service=preload("res://scripts/campus/academics/classroom_events/service.gd")
const Round=preload("res://scripts/campus/academics/classroom_events/practice_round.gd")
const Controller=preload("res://scripts/campus/academics/classroom_events/controller.gd")
class Session:
	var roster:={1:{},2:{},3:{}}
	var online:=false
	func peer_connected_now(_peer: int) -> bool:return false
class School:
	var identities:={1:"alice",2:"bob",3:"observer"}
	var random:=RandomNumberGenerator.new()
	var papers:={1:{"classroom_board":"room","position":Vector3.ZERO,"board_lines":[],"board_notes":[],"revision":0}}
	func _near(_peer: int,_point: Vector3) -> bool:return true
	func broadcast() -> void:pass
class Students:
	extends Node
	var results:=0
	func act(_room: String,_activity: Dictionary,_member: Dictionary,_action: String,_point: Vector3,_now: float) -> bool:return false
	func proficiency(_id: String,_course: String,_knowledge: Dictionary) -> float:return 1.
	func record_practice(_id: String,_course: String,_correct: bool,_week: int,_activity: Dictionary,_event: String,_kind: String) -> void:results+=1
	func record_quiz_rivals(_activity: Dictionary,_scores: Dictionary) -> void:pass
class Classes:
	var classes: Dictionary={}
	var classroom_students:=Students.new()
	var occupied:=true
	func human_present(_room: String) -> bool:return occupied
	func _inside(_peer: int,_room: String) -> bool:return true
	func _stage(_activity: Dictionary) -> Dictionary:return {"index":0,"count":2,"title":"Current and resistance"}
class Faculty:
	extends Node
	var questioning:=false
	func lesson_question_active(_room: String) -> bool:return questioning
class Game:
	extends Node
	var session:=Session.new()
	var school:=School.new()
	var lecture_classes:=Classes.new()
	var host_openai: Node
	var faculty: Node

func _initialize() -> void:call_deferred("run")
func run() -> void:
	create_timer(35.).timeout.connect(func():quit(1))
	var game:=Game.new();root.add_child(game)
	game.faculty=Faculty.new();game.add_child(game.faculty)
	game.add_child(game.lecture_classes.classroom_students)
	var service:=Service.new();game.add_child(service);service.configure(game)
	var question:={"id":"event.q0","kind":"choice","prompt":"Which unit measures current?","options":["amperes","volts","ohms","watts"],"answer":0,"answer_type":"choice","unit":"","explanation":"Current is measured in amperes.","input":{"kind":"choice","options":[]},"source_ids":["f0"]}
	var activity:={"id":"dynamic-event-fixture","room":{"id":"room"},"phase":"lesson","kind":"lecture","teacher":"mr_bro","course":"ETY155","week":3,"difficulty":0,"deadline":1000.,"ai_teaching":true,"students":{"alice":{"peer":1,"done":false},"bob":{"peer":2,"done":false}},"classmates":{"npc":{"seated":true,"profile":{"id":"npc","name":"NPC Student","knowledge":{},"traits":{"energy":.5}}}},"lecture_segment":0,"lecture_taught_facts":{"f0":true},"teaching":{"dynamic_curriculum":true,"stages":[{"steps":["Ohm's law is I = V / R; current is measured in amperes."],"required_fact_ids":["f0"]}]},"private_event_bank":{"ready":true,"questions":[question]}}
	game.lecture_classes.classes.room=activity
	var modes:=["practice","quiz","pop_quiz","rapid_fire","trivia","board","group","peer_tutoring","entrepreneur","memory","discussion","presentation","teacher","duel","race","demonstration","practical","prediction","mistake","mystery","pass"]
	for mode in modes:
		activity.private_event_used=[];activity.phase="lesson"
		assert(service.start("room",100.,[],mode),mode+" must have a usable executor")
		var state: Dictionary=service.rooms.room
		assert(state.event_kind==mode and state.round.participants.has("npc"))
		var view:=service.view(1,"room",101.)
		var observer:=service.view(3,"room",101.)
		assert(not observer.get("can_submit",true) and not Round.has_private_fields(observer),mode+" must not leak private keys")
		assert(service.perform(3,"room",activity.id,state.round.event_id,"submit","0",101.)=="denied")
		if mode=="pop_quiz":assert(state.series.target==1)
		if mode=="rapid_fire":assert(is_equal_approx(state.round.deadline-100.,15.) and state.series.target==3)
		if mode in ["peer_tutoring","entrepreneur"]:
			assert(service.perform(1,"room",activity.id,state.round.event_id,"submit","0",102.)=="explanation_required")
			assert(service.perform(2,"room",activity.id,state.round.event_id,"contribute","Check which quantity the question names.",102.)=="accepted")
			assert(service.perform(1,"room",activity.id,state.round.event_id,"explain","Match the named quantity to its unit.",103.)=="accepted")
		if mode=="memory":assert(view.get("preview",false) and not view.can_submit)
		if mode in ["quiz","pop_quiz","rapid_fire","trivia"]:
			service.tick(112.)
			assert(state.round.submissions.has("npc") and state.round.submissions.npc.correct)
		activity.phase="assignment";service.tick(113.)
		assert(service.rooms.is_empty() and service.lifecycle.reservations.is_empty())
		service.request_budget.clear()
	activity.phase="lesson";activity.lecture_taught_facts.clear();activity.private_event_used=[]
	assert(not service.start("room",200.,[],"quiz"),"Untaught questions cannot be used")
	assert(not service.start("room",200.,[],"demonstration"),"Untaught Ohm's law cannot be tested")
	assert(service.rooms.is_empty() and service.lifecycle.reservations.is_empty())
	# A teaching demonstration must survive through its actual result display;
	# creating a round alone is not evidence that it was presented successfully.
	activity.lecture_taught_facts.f0=true
	assert(service.start("room",215.,[],"demonstration",{},false,"",true))
	var demo: Dictionary=service.rooms.room
	var receipt: Dictionary=demo.delivery_receipt
	assert(not receipt.presented)
	service.tick(float(demo.round.deadline)+.01)
	assert(demo.round.closed and not receipt.presented)
	service.tick(float(demo.closed_at)+10.01)
	assert(receipt.resolved and receipt.presented and service.rooms.is_empty())
	assert(service.start("room",270.,[],"demonstration",{},false,"",true))
	receipt=service.rooms.room.delivery_receipt
	service.cancel_for_assessment("room",activity.id,271.)
	assert(receipt.resolved and not receipt.presented and service.rooms.is_empty())
	# Dynamic classes have no fixed lecture deadline. A stale display estimate
	# cannot cancel an event or deny an enrolled student's current answer.
	activity.lecture_taught_facts.f0=true;activity.deadline=0.
	var controller:=Controller.new();game.add_child(controller)
	controller.game=game;controller.service=service;controller.enabled=true
	assert(controller.request_demonstration(1,"room","mr_bro",200.))
	assert(controller.teaching_boundary("room",activity,201.) and service.rooms.has("room"))
	service.tick(207.)
	assert(service.rooms.has("room") and not service.rooms.room.round.closed)
	var round: RefCounted=service.rooms.room.round
	assert(service.perform(1,"room",activity.id,round.event_id,"submit",str(round.correct_option),208.)=="accepted")
	activity.phase="assignment";service.tick(209.);assert(service.rooms.is_empty())
	activity.phase="lesson";activity.private_event_used=[]
	controller.attempted.clear()
	controller.pending_board_challenges[activity.id]={"room":"room","teacher":"mr_bro","identity":"alice","peer":1,"until":250.}
	assert(controller.teaching_boundary("room",activity,210.))
	assert(service.rooms.room.round.mode=="board" and service.rooms.room.hands.selected=="alice","The requested student was lost during the board announcement")
	assert(service.can_mark_board(1,"room",211.) and not service.can_mark_board(2,"room",211.))
	assert(service.perform(1,"room",activity.id,service.rooms.room.round.event_id,"contribute","Current is measured in amperes.",211.)=="accepted")
	service.board_stroke(1,"room",212.);assert(service.rooms.room.board_strokes==1)
	var board_state: Dictionary=service.rooms.room
	var original_deadline: float=board_state.round.deadline
	var original_turn: float=board_state.called_until
	board_state.npc_answer_retry_at={"npc:0":214.}
	game.faculty.questioning=true;service.tick(212.5)
	assert(service.view(1,"room",220.).paused and not service.can_mark_board(1,"room",220.))
	assert(service.perform(1,"room",activity.id,board_state.round.event_id,"contribute","This must stay pending.",220.)=="paused")
	controller.resume_room("room",activity.id,10.)
	game.faculty.questioning=false;service.tick(232.5)
	assert(board_state.hands.selected=="alice" and board_state.round.deadline==original_deadline+20. and board_state.called_until==original_turn+20.)
	assert(board_state.npc_answer_retry_at["npc:0"]==234. and service.can_mark_board(1,"room",232.5))
	activity.phase="assignment";service.tick(233.);assert(service.rooms.is_empty())
	# Memory previews and scoring use the same paused timeline, including an
	# unattended period nested inside a question interruption.
	activity.phase="lesson";activity.private_event_used=[]
	assert(service.start("room",250.,[],"memory"))
	game.faculty.questioning=true;service.tick(252.)
	assert(service.view(1,"room",270.).preview_left==5.)
	controller.resume_room("room",activity.id,20.)
	assert(service.view(1,"room",322.).preview_left==5.)
	game.faculty.questioning=false;service.tick(332.)
	assert(service.rooms.room.round.preview_until==337. and service.rooms.room.round.started_at==337.)
	assert(service.view(1,"room",332.).preview_left==5. and service.view(1,"room",338.).can_submit)
	activity.phase="assignment";service.tick(339.);assert(service.rooms.is_empty())
	activity.phase="lesson";activity.private_event_used=[]
	assert(service.start("room",400.,[],"pop_quiz"))
	var quiz: RefCounted=service.rooms.room.round
	assert(service.perform(1,"room",activity.id,quiz.event_id,"submit",str(quiz.private_assignment.questions[0].answer),401.)=="accepted")
	game.faculty.questioning=true;service.tick(402.)
	game.faculty.questioning=false;service.tick(422.)
	assert(quiz.started_at==420. and quiz.submitted_at.alice==421. and quiz.deadline==455.)
	service.tick(455.);assert(service.view(1,"room",455.).personal_points==149)
	activity.phase="assignment";service.tick(456.);assert(service.rooms.is_empty())
	controller.attempted[activity.id]={"break_room":"room","break_until":480.}
	game.faculty.questioning=true
	assert(controller.teaching_break_remaining(activity.id,462.)==18.)
	controller.resume_room("room",activity.id,10.)
	game.faculty.questioning=false
	assert(controller.teaching_break_remaining(activity.id,482.)==18.)
	assert(not Controller.automatic_break_allowed({"lecture_metrics":{"delivered_actions":12,"delivered_instruction_words":649}},{}))
	assert(Controller.automatic_break_allowed({"lecture_metrics":{"delivered_actions":12,"delivered_instruction_words":650}},{}))
	assert(not Controller.automatic_break_allowed({"lecture_metrics":{"delivered_actions":50,"delivered_instruction_words":4000}},{"break":1}))
	# Repeated roster polls must not reactivate an unattended event, even
	# with a seated NPC. A returning identity resumes the correct phase.
	activity.phase="lesson";activity.private_event_used=[]
	assert(service.start("room",490.,[],"practice",{},true))
	var reconnect_state: Dictionary=service.rooms.room
	var reconnect_id: String=reconnect_state.round.event_id
	assert(service.lifecycle.states[reconnect_id].phase=="announcing")
	game.session.roster.erase(1);game.session.roster.erase(2)
	game.school.identities.erase(1);game.school.identities.erase(2)
	game.lecture_classes.occupied=false
	for poll in 3:
		service.sync_roster("room",491.+float(poll)*.1)
		assert(service.lifecycle.states[reconnect_id].phase=="interrupted" and reconnect_state.round.present.has("npc"))
	activity.classmates.npc.seated=false
	for poll in 3:
		service.sync_roster("room",491.5+float(poll)*.1)
		assert(service.lifecycle.states[reconnect_id].phase=="interrupted" and reconnect_state.round.present.is_empty())
	game.session.roster[4]={};game.school.identities[4]="alice"
	game.lecture_classes.occupied=true
	service.sync_roster("room",492.)
	assert(service.lifecycle.states[reconnect_id].phase=="announcing" and activity.students.alice.peer==4)
	assert(service.perform(1,"room",activity.id,reconnect_id,"hand",true,492.)=="denied")
	service.tick(493.1)
	assert(service.lifecycle.states[reconnect_id].phase=="active")
	game.session.roster.erase(4);game.school.identities.erase(4)
	game.lecture_classes.occupied=false
	for poll in 4:
		service.sync_roster("room",494.+float(poll)*.1)
		assert(service.lifecycle.states[reconnect_id].phase=="interrupted")
	game.session.roster[5]={};game.school.identities[5]="alice"
	game.lecture_classes.occupied=true
	service.sync_roster("room",495.)
	assert(service.lifecycle.states[reconnect_id].phase=="active" and activity.students.alice.peer==5)
	assert(service.perform(4,"room",activity.id,reconnect_id,"hand",true,495.)=="denied")
	assert(service.perform(5,"room",activity.id,reconnect_id,"hand",true,495.)=="accepted")
	activity.phase="assignment";service.tick(496.)
	assert(service.rooms.is_empty() and service.lifecycle.reservations.is_empty())
	game.session.roster={1:{},2:{},3:{}}
	game.school.identities={1:"alice",2:"bob",3:"observer"}
	activity.students.alice.peer=1;activity.students.bob.peer=2;activity.classmates.npc.seated=true
	# Legacy timed classes retain their deadline authority.
	activity.phase="lesson";activity.private_event_used=[];activity.deadline=1000.
	assert(service.start("room",500.,[],"board"))
	activity.teaching.dynamic_curriculum=false
	activity.ai_teaching=false
	activity.teaching.stages[0].erase("required_fact_ids")
	activity.deadline=499.
	assert(not service.call_disruptive_student(1,"room","mr_bro",501.) and not service.can_mark_board(1,"room",501.))
	service.tick(502.);assert(service.rooms.is_empty())
	var early:={"course":"ETY155","week":3,"kind":"lecture","lecture_segment":0,"lecture_taught_facts":{},"teaching":{"dynamic_curriculum":true,"stages":[{"steps":["Current is measured in amperes.","Ohm's law is I = V / R."],"required_fact_ids":["units","ohm"]}]}}
	assert(not Service.demonstration_supported(early,true),"A physical method borrowed a later untaught fact in its segment")
	early.lecture_taught_facts.units=true
	assert(Service.demonstration_supported(early,true))
	var gate:={"course":"ETY155","week":3,"kind":"lecture","lecture_segment":0,"lecture_taught_facts":{"f0":true},"teaching":{"dynamic_curriculum":true,"stages":[{"steps":["Resistance is measured in ohms."],"required_fact_ids":["f0"]}]}}
	assert(not Service.demonstration_supported(gate),"An ohms definition unlocked an untaught calculation")
	gate.teaching.stages[0].steps[0]="Ohm's law is V = I × R."
	assert(Service.demonstration_supported(gate))
	gate.week=4;assert(not Service.demonstration_supported(gate))
	gate.teaching.stages[0].steps[0]+=" Add series resistances to get the total."
	assert(Service.demonstration_supported(gate))
	gate.week=5;assert(not Service.demonstration_supported(gate))
	gate.teaching.stages[0].steps[0]+=" For parallel branches, add reciprocal resistances then invert."
	assert(Service.demonstration_supported(gate));gate.week=6;assert(Service.demonstration_supported(gate))
	gate.course="ELM253";gate.week=3
	gate.teaching.stages[0].steps[0]="Inductive reactance depends on frequency."
	assert(not Service.demonstration_supported(gate),"A reactance definition unlocked an untaught AC network")
	gate.teaching.stages[0].steps[0]+=" XL = 2πfL. Series impedance is Z = R + jX; I = V/Z."
	assert(Service.demonstration_supported(gate))
	gate.week=4;assert(not Service.demonstration_supported(gate))
	gate.teaching.stages[0].steps[0]+=" Parallel branch currents IR = V/R and IL = −jV/XL combine as a vector sum."
	assert(Service.demonstration_supported(gate))
	gate.week=5;assert(not Service.demonstration_supported(gate))
	gate.teaching.stages[0].steps[0]+=" Reduce parallel branches with complex admittance, then add series impedances."
	assert(Service.demonstration_supported(gate))
	gate.week=4
	gate.teaching.stages[0].steps[0]="Parallel branch currents IR = V/R and IL = −jV/XL combine as a vector sum."
	gate.teaching.curriculum_source={"version":preload("res://scripts/campus/academics/curriculum_sources.gd").VERSION,"course":"ELM253","week":4,"prerequisites":[]}
	assert(Service.demonstration_supported(gate),"Established prior-week reactance was incorrectly required as new lecture coverage")
	gate.week=3;gate.teaching.curriculum_source.week=3
	assert(not Service.demonstration_supported(gate),"A current-week prerequisite was treated as previously established")
	gate.teaching.erase("curriculum_source")
	for course in ["MTH147","MTH255"]:
		gate.course=course;gate.week=3;gate.teaching.stages[0].steps[0]="A linear function has a slope and an intercept."
		assert(not Service.demonstration_supported(gate),"Function vocabulary unlocked an untaught substitution")
		gate.teaching.stages[0].steps[0]+=" The relationship is y = m × x + b."
		assert(Service.demonstration_supported(gate))
	# Separate temporary crossings must not accumulate across successful laps.
	# The fixture starts at a checkpoint the actor genuinely reached; the next
	# route attempt is deliberately blocked, so its consecutive count is one.
	var laps:=preload("res://scripts/campus/academics/classroom_events/lap_round.gd").new()
	assert(laps.prepare_laps("lap-recovery",1000.,["npc"],Vector3.ZERO,Vector3(12.,0.,12.)))
	var lap_actor:={"profile":{"id":"npc","traits":{"energy":.75}},"position":laps.checkpoints[0],"walk":{"index":1,"path":[laps.checkpoints[0]]},"walking":true}
	var lap_activity:={"classmates":{"npc":lap_actor}}
	var lap_state:={"round":laps,"npc_lap_routes":{"npc":{"paths":{},"failures":2,"retry_at":0.,"moving":true}}}
	service._classmate_laps("room",lap_state,lap_activity,600.)
	assert(laps.checkpoints_passed.npc==1 and lap_state.npc_lap_routes.npc.failures==1 and not laps.declined.has("npc"),"Separate successful checkpoints retained old navigation failures")
	print("DYNAMIC_CLASSROOM_EVENTS LOCAL_FIXTURE PASS variants=%d peers=2 npc_results=%d interruption_timeline=verified selected_writer=verified"%[modes.size(),game.lecture_classes.classroom_students.results])
	game.queue_free();await process_frame;quit(0)
