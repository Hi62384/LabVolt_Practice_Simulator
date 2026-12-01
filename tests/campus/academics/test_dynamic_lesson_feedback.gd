extends SceneTree
## Counted character-generation boundary; no network or live-provider claim.
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const ROOM:="ety155_lecture"
class Session extends Node:
	var roster: Dictionary={1:{},2:{},3:{}}
	var online:=false
class Classes extends Node:
	var classes: Dictionary={}
	var present: Dictionary={1:true,2:true,3:true}
	func _inside(peer: int,_room: String) -> bool:return present.get(peer,false)
	func _stage(activity: Dictionary) -> Dictionary:return Plan.current_stage(activity,activity.teaching)
class School extends Node:
	var phase: String="lesson"
	var identities: Dictionary={1:"host",2:"guest",3:"unenrolled"}
	var activity: Dictionary={}
	var class_students: Dictionary={"host":{},"guest":{}}
	var presentation: Dictionary={}
	var remaining:=172.5
	func teaching_stage() -> Dictionary:return Plan.current_stage(activity,presentation)
class Game extends Node:
	var session:=Session.new()
	var lecture_classes:=Classes.new()
	var school:=School.new()
	func _init() -> void:add_child(session);add_child(lecture_classes);add_child(school)
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var generated: Array[Dictionary]=[]
	var replies: Array[String]=[]
	var invalidate_reply:=false
	func _ready() -> void:set_process(false)
	func _ai_activity(room: String) -> Dictionary:return game.lecture_classes.classes.get(room,game.school.activity)
	func generate_character_exchange(_person: Dictionary,_identity: String,activity: Dictionary,_question: String,extra_context: Dictionary={}) -> Dictionary:
		generated.append(extra_context.duplicate(true))
		if invalidate_reply:activity.lecture_action_serial+=1
		return {"line":"Your feedback is recorded."}
	func _dialogue_reply(_room: String,_teacher: String,line: String) -> void:replies.append(line)
var failures: Array[String]=[]
var checks:=0
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message)
func run() -> void:
	var game:=Game.new();root.add_child(game)
	var faculty:=Faculty.new();faculty.game=game;game.add_child(faculty)
	var provider:=Provider.new()
	for formal in [false,true]:
		faculty.lesson_feedback.clear();faculty.generated.clear();faculty.replies.clear()
		var presentation:=Plan.build(provider.lesson("ETY155",1,"lecture",420,0,147),{},147,true)
		check(presentation.get("curriculum_provenance","")=="trusted_local","Feedback fixture has a validated released curriculum")
		var state:={"id":"feedback-"+str(formal),"room":{"id":ROOM},"teacher":"mr_bro","kind":"lecture","ordinary_lecture":true,"phase":"lesson","ai_teaching":true,"teaching":presentation,"students":{"host":{"peer":1},"guest":{"peer":2}},"deadline":0.,"lecture_segment":0,"lecture_action_serial":5,"lecture_covered_facts":0,"lecture_taught_facts":{"earlier-fact":{}},"lecture_answer_until":Time.get_ticks_msec()+60000,"lecture_check_prompt":{"segment":0,"line":"Why does a voltmeter need two connection points?"}}
		game.school.activity=state;game.school.presentation=presentation
		game.lecture_classes.classes.clear()
		if not formal:game.lecture_classes.classes[ROOM]=state
		var question_until: int=state.lecture_answer_until
		var id: String=state.id
		await faculty._lesson_feedback(1,ROOM,"ready","mr_bro",id)
		check(faculty.generated.size()==1 and faculty.lesson_feedback.get(id,{}).get("understanding",{}).get("host","")=="ready","Dynamic readiness reached the current prompt for "+str(formal))
		await faculty._lesson_feedback(1,ROOM,"ready","mr_bro",id)
		check(faculty.generated.size()==1,"Duplicate readiness caused another AI request")
		await faculty._lesson_feedback(2,ROOM,"clarify","mr_bro",id)
		var context: Dictionary=faculty._lecture_feedback_context(state,Plan.current_stage(state,presentation),id)
		check(context.get("understanding",{}).get("guest","")=="clarify" and context.get("prompt","")==state.lecture_check_prompt.line,"Clarification was not connected to its actual question")
		var events: Array=preload("res://scripts/campus/academics/classroom_debug_log.gd").sessions.get(id,{}).get("events",[])
		check(events.any(func(entry):return entry.type=="objective_feedback" and int(entry.data.get("segment",-1))==0 and int(entry.data.get("clarify",0))==1),"Objective feedback is captured against the real segment")
		check(state.deadline==0. and state.lecture_answer_until==question_until and game.school.remaining==172.5 and state.lecture_segment==0 and state.lecture_covered_facts==0 and state.lecture_taught_facts.keys()==["earlier-fact"] and not state.has("lecture_completed_segment"),"Dynamic feedback altered time or curriculum coverage")
		var requests:=faculty.generated.size()
		await faculty._lesson_feedback(3,ROOM,"clarify","mr_bro",id)
		await faculty._lesson_feedback(1,ROOM,"clarify","mr_stone",id)
		await faculty._lesson_feedback(1,ROOM,"clarify","mr_bro","stale-class")
		game.lecture_classes.present[2]=false
		await faculty._lesson_feedback(2,ROOM,"ready","mr_bro",id)
		game.lecture_classes.present[2]=true
		state.lecture_answer_until=0
		await faculty._lesson_feedback(1,ROOM,"clarify","mr_bro",id)
		state.lecture_answer_until=question_until;state.lecture_check_prompt.segment=1
		await faculty._lesson_feedback(1,ROOM,"clarify","mr_bro",id)
		check(faculty.generated.size()==requests,"Inactive, stale or unauthorized feedback reached generation")
		state.lecture_check_prompt.segment=0;state.lecture_action_serial=6
		check(faculty._lecture_feedback_context(state,Plan.current_stage(state,presentation),id).is_empty(),"An earlier question changed the next action's feedback context")
		await faculty._lesson_feedback(1,ROOM,"ready","mr_bro",id)
		var latest_feedback: Dictionary=faculty.lesson_feedback.get(id,{})
		check(latest_feedback.get("understanding",{}).size()==1 and not latest_feedback.get("revisit",true),"New prompt inherited an old clarification")
		var replies:=faculty.replies.size();state.lecture_action_serial=7;faculty.invalidate_reply=true
		await faculty._lesson_feedback(1,ROOM,"clarify","mr_bro",id)
		faculty.invalidate_reply=false
		check(faculty.replies.size()==replies,"A stale generated acknowledgement appeared after the action changed")
	game.queue_free();await process_frame
	for failure in failures:printerr("FAIL: "+failure)
	print("DYNAMIC_LESSON_FEEDBACK %s (%d checks; counted generation fixture)"%["PASS" if failures.is_empty() else "FAIL",checks]);quit(0 if failures.is_empty() else 1)
