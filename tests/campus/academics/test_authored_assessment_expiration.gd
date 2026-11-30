extends SceneTree
## Production formal/room timer, authored compiler, marking, persistence and
## progression paths. Lightweight scene: clock, presence, completed teaching,
## semantic review and prose judgments are explicit local fixtures, not live AI.
const Authored=preload("res://scripts/campus/academics/authored_assessment.gd")
const Samples=preload("res://tests/campus/academics/test_authored_assessment.gd")
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Pending=preload("res://scripts/campus/academics/pending_assessment.gd")
const Progression=preload("res://scripts/campus/academics/course_progression_adapter.gd")
const A="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const B="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const ROOM="expiry_fixture"

class Session extends Node:
	var roster: Dictionary={1:{"name":"Partial student"},2:{"name":"Blank student"}}
	var poses: Dictionary={1:{"position":Vector3.ZERO},2:{"position":Vector3.ZERO}}
	var labs: Array=[]
	var online:=false

class UI extends Node:
	func log_message(_message: String) -> void:pass

class Sound extends Node:
	func play(_sound: String) -> void:pass

class Front extends RefCounted:
	var in_game:=false

class Mind extends RefCounted:
	func feel(_profile: Dictionary,_event: String,_intensity: float,_at: int) -> String:return "steady"

class Faculty extends Node:
	var character_mind:=Mind.new()
	var questions: Array=[]
	var ai_busy: Dictionary={}
	func pick_lecture(_course: String) -> String:return "mr_stone"
	func lecture_segment_idle(_room: String,_activity: Dictionary) -> bool:return true
	func present_assessment_intro(_room: String,_teacher: String,_course: String) -> void:pass

class DC extends Node:
	var carried_leads: Dictionary={}
	var lead_color:=-1
	func held_board(_peer: int) -> int:return -1

class Registry extends RefCounted:
	func activity_room(_course: String,_kind: String) -> Dictionary:
		return {"id":ROOM,"number":"T1","building":"Fixture","floor":0,"name":"Expiry classroom","teacher_position":Vector3.ZERO,"entrance":Vector3.ZERO,"desks":[Vector3(0,.895,1),Vector3(1,.895,1)]}
	func room_contains(_room: String,position: Vector3) -> bool:return position.length()<5.

class Grader extends Node:
	var busy:=false
	var available:=false
	var calls:=0
	var purposes: Array[String]=[]
	func ready_for_class() -> bool:return available
	func _connection_signature() -> String:return "expiration-local-grading-fixture"
	func respond_lecture_content(prompt: String,_timeout: float,_limit: int,purpose: String,guard: Callable) -> Dictionary:
		if guard.is_valid() and not guard.call():return {"ok":false,"cancelled":true}
		calls+=1;purposes.append(purpose)
		var marker:="Assessment data: "
		var payload: Dictionary=JSON.parse_string(prompt.substr(prompt.find(marker)+marker.length()))
		var items: Array=[]
		for item: Dictionary in payload.items:
			var criteria: Array=[]
			for index in item.rubric.size():criteria.append((1. if index==0 else .5) if not str(item.answer).strip_edges().is_empty() else 0.)
			items.append({"index":item.index,"criteria":criteria,"feedback":"Local fixture: one idea is complete and the other is partly demonstrated."})
		return {"ok":true,"text":JSON.stringify({"items":items})}

class School extends "res://scripts/school_session.gd":
	var now:=1000.
	var rewards: Array[String]=[]
	func _academic_now() -> float:return now
	func checkpoint() -> void:pass
	func _seated(_peer: int) -> bool:return true
	func _notice(_peer: int,_message: String) -> void:pass
	func _apply_reward(record: Dictionary) -> void:rewards.append(str(record.id))

class Students extends "res://scripts/campus/academics/classroom_students.gd":
	var outcomes:=0
	func proficiency(_id: String,_course: String,_base: float) -> float:return .6
	func record_practice(_id: String,_course: String,_correct: bool,_week:=0,_activity: Dictionary={},_event_id: String="",_kind: String="quiz",_safe_lab: bool=false) -> void:outcomes+=1

class Rooms extends "res://scripts/campus/academics/class_start/room_classes.gd":
	var now:=1000.
	func _now() -> float:return now
	func _inside(peer: int,_room: String) -> bool:return game.session.roster.has(peer)
	func _publish() -> void:pass

class Game extends Node:
	var session:=Session.new()
	var player:=Node3D.new()
	var ui:=UI.new()
	var sfx:=Sound.new()
	var front:=Front.new()
	var faculty:=Faculty.new()
	var dc_lab:=DC.new()
	var school:=School.new()
	var lecture_classes:=Rooms.new()
	var host_openai:=Grader.new()
	var kit_world: Node
	var electronics: Node
	var chairs: Array=[]

var checks:=0
var failures: Array[String]=[]
var results: Array[Dictionary]=[]

func _initialize() -> void:call_deferred("run")

func check(condition: bool,label: String) -> void:
	checks+=1
	if not condition:failures.append(label);push_error("AUTHORED_EXPIRATION: "+label)

func make_fixture() -> Game:
	var game:=Game.new();root.add_child(game)
	for node: Node in [game.session,game.player,game.ui,game.sfx,game.faculty,game.dc_lab,game.school,game.lecture_classes,game.host_openai]:game.add_child(node);node.set_process(false)
	game.school.game=game;game.school.local_identity=A;game.school.identities={1:A,2:B}
	game.school.configure_campus(Registry.new())
	game.lecture_classes.game=game;game.lecture_classes.school=game.school
	var students:=Students.new();game.lecture_classes.add_child(students);students.game=game;students.set_process(false)
	students.social_next_global=INF
	game.lecture_classes.classroom_students=students
	return game

func teaching_fixture() -> Dictionary:
	var teaching:=Samples.sample_lesson()
	teaching.dynamic_curriculum=true
	var facts: Array=[]
	for stage: Dictionary in teaching.stages:
		stage.required_fact_ids=[];stage.trusted_facts=[]
		for text: String in stage.steps:
			var fact:={"id":"expiry:"+text.sha256_text().left(16),"text":text,"kind":"concept","objective_ids":stage.objective_ids.duplicate()}
			facts.append(fact);stage.trusted_facts.append(fact);stage.required_fact_ids.append(fact.id)
	teaching.curriculum_source={"source_version":"expiration-delivery-fixture-v1","course":"MTH147","facts":facts}
	return teaching

func complete_teaching(teaching: Dictionary,state: Dictionary) -> void:
	for segment in teaching.stages.size():
		state.lecture_segment=segment
		var stage: Dictionary=teaching.stages[segment]
		for offset in stage.required_fact_ids.size():
			var action:={"type":"explain","offset":offset,"count":stage.required_fact_ids.size(),"fact":stage.steps[offset],"expected_fact_id":stage.required_fact_ids[offset],"curriculum_fact":true}
			var verified:=Plan.grounded_delivery(stage,action,str(action.fact))
			action.delivery_validated=verified.validated;action.covered_fact_ids=verified.fact_ids
			state.lecture_delivery_pending={"serial":offset+1,"segment":segment,"action":action}
			check(Plan.finish_delivery(state,offset+1,false),"Completed teaching callback was rejected.")
	check(Plan.completed_presentation(teaching,state).coverage_complete,"Teaching fixture lacks completed trusted facts.")

func approved(project: Dictionary) -> Dictionary:
	# Sample draft indices refer to sample_lesson order, independent of the
	# delivery catalogue's canonical ordering. Both contain the same six facts.
	var ctx:=Authored.context(project,Samples.sample_lesson())
	var plan:=Authored.validate(Samples.sample_draft(),ctx)
	check(not plan.has("error"),"Validated authored fixture failed: "+str(plan.get("error","")))
	plan.reviewed=true;plan.salt="expiration-semantic-review-fixture"
	return plan

func paper_for(school: School,identity: String,id: String) -> Dictionary:
	for paper: Dictionary in school.papers.values():
		if paper.get("identity","")==identity and paper.get("assessment_id","")==id and not paper.get("lesson",true):return paper
	return {}

func private_papers(snapshot: Dictionary) -> void:
	for paper: Dictionary in snapshot.papers.values():
		for question: Dictionary in paper.project.get("questions",[]):
			for key in ["answer","rubric","task","source_ids","source_indices","explanation","solution"]:check(not question.has(key),"A client question exposed "+key)

func advance(game: Game,room: bool) -> void:
	if room:game.lecture_classes._advance()
	else:game.school.advance(0.)

func active(game: Game,room: bool) -> bool:
	return game.lecture_classes.classes.has(ROOM) if room else game.school.phase=="assignment"

func answer_action(paper: Dictionary,index: int,answer: String) -> Dictionary:
	var state:={"version":1,"question_id":str(paper.project.questions[index].id),"answer":answer}
	return {"op":"answer","id":paper.id,"key":str(index),"value":JSON.stringify(state)}

func run_case(room: bool) -> void:
	var route:="room" if room else "formal"
	var game:=make_fixture();var school:=game.school;var rooms:=game.lecture_classes
	var teaching:=teaching_fixture();var state: Dictionary
	if room:
		var project:=school.course_bridge.generate("MTH147",3,"lecture",2,1473)
		project.official_curriculum_id="lecture:3"
		state={"id":"authored-expiration-room","room":Registry.new().activity_room("MTH147","lecture"),"course":"MTH147","kind":"lecture","week":3,"difficulty":2,"teacher":"mr_stone","phase":"lesson","deadline":rooms.now+420.,"ordinary_lecture":true,"ai_teaching":true,"teaching":teaching,"students":{}}
		for peer in school.identities:state.students[school.identities[peer]]={"peer":peer,"project":project.duplicate(true),"paper":0,"done":false,"failure":"","replay":false}
		rooms.classes[ROOM]=state
	else:
		check(school.start_activity({"mode":"Course","course_id":"MTH147","kind":"lecture","week":3,"difficulty":2,"ai_teaching":true}).get("ok",false),"Formal enrollment failed.")
		school.phase="lesson";school.remaining=0.;school.presentation=teaching;state=school.activity
	advance(game,room)
	check(state.phase=="lesson" if room else school.phase=="lesson",route+": untaught material entered assessment.")
	check(school.assessment_deadline==0. and school.papers.values().all(func(paper):return paper.lesson),route+": clock/papers started before teaching.")
	complete_teaching(teaching,state)
	advance(game,room)
	rooms.now+=31.;school.now+=31.;advance(game,room)
	check(state.phase=="lesson" if room else school.phase=="lesson",route+": unavailable authoring connection consumed test time.")
	check(school.assessment_deadline==0. and school.papers.values().all(func(paper):return paper.lesson),route+": unavailable assessment was distributed.")
	var reference: Dictionary=state.students[A].project if room else school.project
	var plan:=approved(reference)
	if room:state.assessment_plan_state={"approved":plan}
	else:school.formal_assessment_plan={"id":school.assessment_id,"approved":plan}
	advance(game,room)
	check(active(game,room),route+": usable paper was not distributed.")
	var id: String=state.id if room else school.assessment_id
	var deadline: float=state.deadline if room else school.assessment_deadline
	check(is_equal_approx(deadline-school.now,1200.),route+": default timer did not start at distribution.")
	var partial:=paper_for(school,A,id);var blank:=paper_for(school,B,id)
	check(not partial.is_empty() and not blank.is_empty(),route+": a human did not receive a paper.")
	if partial.is_empty() or blank.is_empty():game.free();return
	check(partial.project.engine==Authored.ENGINE and blank.project.engine==Authored.ENGINE,route+": a human received native fallback questions.")
	for entry in [["0",str(partial.project.questions[0].answer)],["2","One relevant idea, with incomplete supporting reasoning."],["3",str(partial.project.questions[3].answer)]]:
		school.apply(1,answer_action(partial,int(entry[0]),str(entry[1])))
	check(partial.answers.size()==3 and blank.answers.is_empty(),route+": partial/blank work was not recorded before expiry.")
	var saved_answers: Dictionary=partial.answers.duplicate(true)
	private_papers(school._public_state(2))
	# Exercise the existing NPC academic_due clock and real authored marking;
	# population allocation/memory are covered by separate actual-Main tests.
	var npc:={"profile":{"id":"expiration-npc-"+route,"knowledge":.6},"arrival":0.,"arrived":true,"seated":true,"position":Vector3.ZERO,"seat":Vector3.ZERO}
	var npc_activity: Dictionary=state if room else {"id":id,"course":"MTH147","week":3,"phase":"assignment"}
	npc_activity.classmates={npc.profile.id:npc};npc_activity.classmate_assessment=partial.project.duplicate(true)
	if not room:rooms.formal_class=npc_activity
	rooms.classroom_students.begin_assessment(npc_activity,school.now);npc.next=INF
	school.now=deadline-.001;rooms.now=school.now
	rooms.classroom_students.step(npc_activity,school.now,.1)
	advance(game,room)
	check(active(game,room) and partial.mark.is_empty() and blank.mark.is_empty() and Pending.submitted(school.archive).is_empty(),route+": assessment expired before its deadline.")
	check(npc.get("submitted",false) and rooms.classroom_students.assessment_finished(npc_activity),route+": NPC did not submit through its academic clock.")
	var npc_score: float=rooms.classroom_students.records.get_value(str(npc.profile.id),"MTH147.last_score",-1.)
	check(npc_score>=0. and npc_score<=100.,route+": NPC authored mark is invalid.")
	# No _mark call: production deadline advancement submits each paper.
	school.now=deadline;rooms.now=deadline
	school.apply(1,answer_action(partial,1,str(partial.project.questions[1].answer)))
	advance(game,room)
	check(partial.answers==saved_answers and blank.answers.is_empty(),route+": an answer submitted at the deadline was accepted.")
	var submissions:=Pending.submitted(school.archive)
	check(submissions.size()==2 and submissions.all(func(entry):return entry.work.expired),route+": expiry did not durably submit both papers.")
	check(active(game,room) and partial.get("grading_pending",false) and blank.get("grading_pending",false),route+": class closed before expiry grades were available.")
	var disk: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("user://teacher_records.json"))
	check(Pending.submitted(disk).size()==2,route+": expired work was not saved on disk.")
	school.explanation_retry_at=0;school._retry_explanation_grading()
	check(blank.mark.get("score",-1)==0. and game.host_openai.calls==0,route+": blank work required AI or received credit.")
	check(partial.get("grading_pending",false) and active(game,room),route+": partial work was lost while AI was unavailable.")
	var interim: Dictionary=school._public_state(2).papers[blank.id].mark
	check(interim.get("feedback",[]).all(func(row):return not row.has("expected") and not row.has("explanation")),route+": early expired feedback disclosed private solutions.")
	game.host_openai.available=true;school.explanation_retry_at=0;school._retry_explanation_grading()
	await process_frame
	var expected:=100.*2.75/6.
	check(is_equal_approx(float(partial.mark.get("score",-1)),expected),route+": expired partial work lost proportional credit.")
	check(partial.mark.get("feedback",[]).size()==6 and partial.mark.feedback[2].fraction==.75 and partial.mark.feedback[4].fraction==0.,route+": rubric/blank feedback was not returned.")
	check("Deadline reached" in str(partial.mark.get("reason","")) and "Deadline reached" in str(blank.mark.get("reason","")),route+": expiration reason was lost.")
	check(game.host_openai.calls==1 and game.host_openai.purposes==["assessment_grade"],route+": grading issued redundant or misclassified AI requests.")
	advance(game,room)
	check(not active(game,room),route+": class did not complete after all returned marks.")
	var public_state:=school._public_state(2)
	private_papers(public_state)
	check(public_state.papers[partial.id].answers.is_empty() and public_state.papers[partial.id].mark.is_empty(),route+": guest saw another student's private work/grade.")
	check(public_state.papers[blank.id].mark.feedback.any(func(row):return row.has("expected")),route+": completed-class feedback did not explain mistakes.")
	for identity in [A,B]:
		var records: Dictionary=school.archive.get(identity,{})
		check(records.size()==1 and records.values()[0].get("gradebook_assessment_id","")=="lecture:3" and records.values()[0].get("course_attempt",0)==1,route+": expiry lost official attempt identity.")
		var summary:=Progression.summary(records,identity,"MTH147",school.course_bridge)
		check(summary.current_attempt.get("completed_slots",{}).has("lecture:3"),route+": expired mark did not reach official course progression.")
		var returned:=school._public_grade_record(records.values()[0])
		check(not returned.has("submitted_work") and returned.written_result.feedback.size()==6,route+": returned grade record lost feedback or exposed saved work.")
	check(Pending.submitted(school.archive).is_empty() and school.gradebook.size()==1,route+": settled submissions or the host gradebook remained incomplete.")
	var before: String=JSON.stringify(school.archive)
	advance(game,room);school.explanation_retry_at=0;school._retry_explanation_grading();rooms.classroom_students.step(npc_activity,deadline+1.,.1)
	check(JSON.stringify(school.archive)==before and school.rewards.size()==1 and rooms.classroom_students.outcomes==1,route+": repeat expiry duplicated a grade, reward or NPC outcome.")
	results.append({"route":route,"default_seconds":1200,"partial_score":partial.mark.score,"blank_score":blank.mark.score,"npc_score":npc_score,"grading_calls":game.host_openai.calls,"expired_submissions":submissions.size()})
	game.free()

func run() -> void:
	create_timer(45.).timeout.connect(func():push_error("AUTHORED_EXPIRATION timeout");quit(2))
	await run_case(false)
	await run_case(true)
	print("AUTHORED_ASSESSMENT_EXPIRATION ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," live_ai=false actual_main=false clock_fixture=true ",JSON.stringify(results))
	quit(0 if failures.is_empty() else 1)
