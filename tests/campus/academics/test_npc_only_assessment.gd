extends SceneTree
## Production room readiness, authored generation/validation/compile, NPC due
## clock/marking and persistent learning. Presence, completed teaching and the
## author/review responses are fixtures; no Main, live provider or network.
const Authored=preload("res://scripts/campus/academics/authored_assessment.gd")
const Planner=preload("res://scripts/campus/academics/ai_assessment_plan.gd")
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Samples=preload("res://tests/campus/academics/test_authored_assessment.gd")
const Students=preload("res://scripts/campus/academics/classroom_students.gd")
const Population=preload("res://scripts/campus/academics/student_population.gd")
const Legacy=preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")
const OWNER="cccccccccccccccccccccccccccccccccccccccccccccccc"
const ROOM="npc_assessment_fixture"

class Session extends Node:
	var roster: Dictionary={1:{"name":"Unsigned observer"}}
	var poses: Dictionary={1:{"position":Vector3.ZERO}}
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
	func context(_profile: Dictionary,_at: int) -> Dictionary:return {}
class Faculty extends Node:
	var character_mind:=Mind.new()
	var brain=preload("res://scripts/campus/academics/teacher_brain.gd").new()
	var questions: Array=[]
	var ai_busy: Dictionary={}
	func lecture_segment_idle(_room: String,_state: Dictionary) -> bool:return true
	func present_assessment_intro(_room: String,_teacher: String,_course: String) -> void:pass
class DC extends Node:
	func held_board(_peer: int) -> int:return -1
class Registry extends RefCounted:
	func activity_room(_course: String,_kind: String) -> Dictionary:
		return {"id":ROOM,"number":"N1","building":"Fixture","floor":0,"name":"NPC classroom","teacher_position":Vector3.ZERO,"entrance":Vector3.ZERO,"desks":[Vector3(0,.895,1)]}
	func room_contains(_room: String,position: Vector3) -> bool:return position.length()<5.
class Author extends Node:
	signal released
	var busy:=false
	var available:=true
	var hold:=true
	var invalid:=true
	var calls: Array[String]=[]
	var drafted: Dictionary={}
	func ready_for_class() -> bool:return available
	func respond_lecture_content(prompt: String,_timeout: float,_limit: int,purpose: String,guard: Callable) -> Dictionary:
		calls.append(purpose)
		if hold:await released
		if guard.is_valid() and not guard.call():return {"ok":false,"cancelled":true}
		if purpose=="assessment":
			if invalid:return {"ok":true,"text":"{\"version\":2,\"questions\":[]}"}
			var marker:="Completed curriculum: "
			var ctx: Dictionary=JSON.parse_string(prompt.substr(prompt.find(marker)+marker.length()))
			var original: Array=[]
			for stage: Dictionary in Samples.sample_lesson().stages:original.append_array(stage.steps)
			drafted=Samples.sample_draft()
			for question: Dictionary in drafted.questions:
				question.sources=question.sources.map(func(index):return ctx.sources.map(func(item):return item.text).find(original[int(index)]))
			return {"ok":true,"text":JSON.stringify(drafted)}
		var decisions: Array=[]
		for index in drafted.questions.size():decisions.append({"index":index,"valid":true,"reason":"Explicit local semantic-review fixture."})
		return {"ok":true,"text":JSON.stringify({"decisions":decisions})}
class School extends "res://scripts/school_session.gd":
	var rewards:=0
	func checkpoint() -> void:pass
	func _notice(_peer: int,_message: String) -> void:pass
	func _apply_reward(_record: Dictionary) -> void:rewards+=1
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
	var host_openai:=Author.new()
	var kit_world: Node
	var electronics: Node
	var chairs: Array=[]

var checks:=0
var failures: Array[String]=[]
var game: Game
var students: Node
var result: Dictionary={}
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error("NPC_ONLY_ASSESSMENT: "+message)

func lesson() -> Dictionary:
	var teaching:=Samples.sample_lesson();teaching.dynamic_curriculum=true
	var facts: Array=[]
	for stage: Dictionary in teaching.stages:
		stage.required_fact_ids=[];stage.trusted_facts=[]
		for text: String in stage.steps:
			var fact:={"id":"npc-only:"+text.sha256_text().left(16),"text":text,"kind":"concept","objective_ids":stage.objective_ids.duplicate()}
			facts.append(fact);stage.trusted_facts.append(fact);stage.required_fact_ids.append(fact.id)
	teaching.curriculum_source={"source_version":"npc-only-fixture-v1","course":"MTH147","facts":facts}
	return teaching

func state_for() -> Dictionary:
	var source: Dictionary=game.school.course_bridge.generate("MTH147",3,"lecture",2,1473)
	var profile: Dictionary=students.population.profile_for("campus_student_00")
	var member:={"profile":profile,"arrival":0.,"arrived":true,"seated":true,"walking":false,"position":Vector3.ZERO,"seat":Vector3.ZERO,"next":INF,"mood":"steady"}
	var state:={"id":"npc-only-class","title":str(source.title),"room":Registry.new().activity_room("MTH147","lecture"),"course":"MTH147","kind":"lecture","week":3,"difficulty":2,"teacher":"mr_stone","phase":"lesson","deadline":game.lecture_classes.now+420.,"ordinary_lecture":true,"ai_teaching":true,"teaching":lesson(),"students":{},"classmates":{profile.id:member},"classmate_assessment":source,"assessment_seconds":1200.,"extra":{}}
	game.lecture_classes.classes[ROOM]=state
	return state

func complete_teaching(state: Dictionary) -> void:
	for index in state.teaching.stages.size():
		var stage: Dictionary=state.teaching.stages[index];state.lecture_segment=index
		for offset in stage.steps.size():
			var action:={"type":"explain","offset":offset,"count":stage.steps.size(),"fact":stage.steps[offset],"expected_fact_id":stage.required_fact_ids[offset],"curriculum_fact":true}
			var verified:=Plan.grounded_delivery(stage,action,str(action.fact));action.delivery_validated=verified.validated;action.covered_fact_ids=verified.fact_ids
			state.lecture_delivery_pending={"serial":offset+1,"segment":index,"action":action}
			check(Plan.finish_delivery(state,offset+1,false),"Controlled completed teaching evidence was rejected.")
	check(Plan.completed_presentation(state.teaching,state).coverage_complete,"Required taught facts are missing.")

func authoring_and_progression() -> void:
	var rooms:=game.lecture_classes;var school:=game.school;var client:=game.host_openai
	var state:=state_for();var npc: Dictionary=state.classmates.values()[0]
	check(rooms.human_present(ROOM) and state.students.is_empty(),"Fixture observer accidentally enrolled or was absent.")
	check(not rooms._begin_assignment(ROOM,state) and state.phase=="lesson","NPC-only class bypassed required teaching or assessment readiness.")
	if state.phase!="lesson":return
	complete_teaching(state)
	check(not rooms._begin_assignment(ROOM,state) and state.phase=="lesson","Pending authored NPC assessment started its timer.")
	check(client.calls==["assessment"] and state.assessment_plan_state.get("pending",false),"NPC-only class did not request actual assessment authoring.")
	var now:=rooms.now;rooms.now+=37.;rooms._advance()
	check(state.phase=="lesson" and not npc.has("academic_due") and school.papers.is_empty(),"Waiting for authoring consumed NPC assessment time or issued an observer paper.")
	client.hold=false;client.released.emit();await process_frame
	for attempt in 2:
		state.assessment_plan_state.retry_at=0;rooms._begin_assignment(ROOM,state)
	check(state.assessment_plan_state.get("failed",false) and state.get("preparation_failed",false) and state.phase=="lesson","Invalid authoring did not stop after bounded retries.")
	check(state.classmate_assessment.get("engine","")!=Authored.ENGINE and not npc.has("academic_due"),"An invalid assessment was represented as authored or started the NPC clock.")
	Planner.retry(state.assessment_plan_state);client.invalid=false
	var ready:=rooms._begin_assignment(ROOM,state)
	if not ready:await process_frame;ready=rooms._begin_assignment(ROOM,state)
	check(ready and state.phase=="assignment" and state.classmate_assessment.get("engine","")==Authored.ENGINE,"Retry did not deliver the reviewed authored NPC assessment.")
	check(state.classmate_assessment.questions.size()==6 and state.classmate_assessment.ai_authored_assessment,"NPC received a seed-only or native fallback paper.")
	check(is_equal_approx(float(state.deadline)-rooms.now,1200.) and rooms.now>now,"The 20-minute clock did not start after usable NPC paper readiness.")
	check(school.archive.is_empty() and school.gradebook.is_empty() and school.papers.is_empty() and school.rewards==0,"The unsigned observer acquired official academic progress.")
	rooms._advance();check(rooms.classes.has(ROOM),"Class completed before the NPC submitted.")
	var id:=str(npc.profile.id);var before: float=students.population.learned(id,"MTH147",3)
	rooms.now=float(npc.academic_due)+.1;npc.next=INF
	students.step(state,rooms.now,.1)
	check(npc.get("submitted",false),"NPC due clock did not submit its authored paper.")
	var score:=float(students.records.get_value(id,"MTH147.last_score",-1.))
	check(score>=0. and score<=100. and students.population.learned(id,"MTH147",3)>before,"NPC mark or existing academic learning progression was not recorded.")
	var disk:=ConfigFile.new()
	check(disk.load(students.records_path)==OK and is_equal_approx(float(disk.get_value(id,"MTH147.last_score",-2.)),score),"NPC assessment result was not persisted.")
	var population:=Population.new();check(population.set_host_profile(OWNER)==OK,"Could not read isolated NPC persistence.");population.load_population()
	check(population.learned(id,"MTH147",3)>before,"NPC course learning did not survive population reload.")
	var saved:=JSON.stringify(students.population.people[id].get("learning_weeks",{}))
	students.step(state,rooms.now+1.,.1)
	check(JSON.stringify(students.population.people[id].get("learning_weeks",{}))==saved,"A repeated NPC clock tick duplicated course progress.")
	rooms._advance();check(not rooms.classes.has(ROOM),"NPC-only class failed to complete after grading.")
	check(school.archive.is_empty() and school.gradebook.is_empty() and school.rewards==0,"NPC completion awarded an observer's official mark.")
	result={"npc_score":score,"default_seconds":1200,"author_requests":client.calls.count("assessment"),"review_requests":client.calls.count("assessment_review"),"npc_learning_persisted":true,"observer_official_marks":0}

func native_and_offline_policies() -> void:
	game.host_openai.available=false
	var state:=state_for();state.ai_teaching=false;complete_teaching(state)
	check(game.lecture_classes._begin_assignment(ROOM,state),"Explicit offline NPC lecture could not prepare its trusted paper.")
	check(state.classmate_assessment.get("assessment_source","")=="trusted_offline" and not state.classmate_assessment.get("ai_authored_assessment",false),"Offline NPC policy fabricated AI-generated status.")
	check(is_equal_approx(float(state.deadline)-game.lecture_classes.now,1200.),"Offline ordinary lecture lost its configured timer.")
	state=state_for();state.ordinary_lecture=false;state.assessment_seconds=1800.;state.extra={"id":"midterm","title":"Official Midterm"}
	check(game.lecture_classes._begin_assignment(ROOM,state),"A selected native extra assessment could not prepare its NPC paper.")
	check(state.classmate_assessment.get("engine","")!=Authored.ENGINE and state.classmate_assessment.get("official_curriculum_id","")=="midterm","NPC extra assessment was classified as an ordinary authored lecture.")
	check(state.classmate_assessment.get("official_assessment_title","")=="Official Midterm" and is_equal_approx(float(state.deadline)-game.lecture_classes.now,1800.),"Native official slot/title/timer changed.")

func run() -> void:
	Authored._cache.clear();Authored._cache_loaded=true
	game=Game.new();root.add_child(game)
	for node: Node in [game.session,game.player,game.ui,game.sfx,game.faculty,game.dc_lab,game.school,game.lecture_classes,game.host_openai]:game.add_child(node);node.set_process(false)
	game.school.game=game;game.school.local_identity=OWNER;game.school.identities={1:OWNER};game.school.configure_campus(Registry.new())
	game.lecture_classes.game=game;game.lecture_classes.school=game.school
	students=Students.new();game.lecture_classes.add_child(students);students.game=game;students.set_process(false);students.social_next_global=INF;game.lecture_classes.classroom_students=students
	check(game.faculty.brain.set_host_profile(OWNER)==OK and students.population.set_host_profile(OWNER)==OK,"Could not bind the isolated NPC learning namespace.")
	students.host_profile=OWNER;students.records_path="user://npc_only_learning.cfg";Legacy.seed(students.population,1)
	await authoring_and_progression()
	if failures.is_empty():native_and_offline_policies()
	result.merge({"passed":failures.is_empty(),"checks":checks,"actual_main":false,"live_ai":false,"scope":"Production room readiness/authoring/compiler and NPC due-clock grading, learning and persistence; local provider/semantic-review, completed-teaching and historical population fixtures. No human enrollment or official mark."})
	var output:=OS.get_environment("LABVOLT_NPC_ONLY_REPORT")
	if not output.is_empty():var file:=FileAccess.open(output,FileAccess.WRITE);file.store_string(JSON.stringify(result,"  ")+"\n");file.close()
	game.queue_free();await process_frame
	print("NPC_ONLY_ASSESSMENT %s (%d checks)"%["PASS" if failures.is_empty() else "FAIL",checks]);print(JSON.stringify(result));quit(0 if failures.is_empty() else 1)
