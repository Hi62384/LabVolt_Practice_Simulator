extends SceneTree
## Production Faculty generation and completion guards, with controlled provider
## responses and speech completion. No Main, live AI, audio or renderer claim.
const ROOM:="ety155_lecture"
const FACT:="Electric current is measured in amperes."
const TOPIC:="Electric current"

class Classes extends Node:
	var classes:={}
	var classroom_events: Node
	func lecture_paused(_room: String) -> bool:return false
class School extends Node:
	var activity:={}
	var phase:="freeplay"
class Service extends Node:
	var rooms:={}
class Events extends Node:
	var service:=Service.new()
class Client extends Node:
	var approve:=true
	var reviews:=0
	func respond_lecture_content(_prompt: String,_seconds: float,_tokens: int,_purpose: String,_guard: Callable) -> Dictionary:
		reviews+=1
		return {"ok":true,"text":JSON.stringify({"decisions":[{"index":0,"valid":approve,"reason":"Authored local review fixture."}]})}
class Game extends Node:
	var lecture_classes:=Classes.new()
	var school:=School.new()
	var host_openai:=Client.new()
class Player extends Node:
	var active:={}
	var presentations:={}
	var queued:={}
	var awaiting:={}
	var presented:=false
	func has_suspended(_room: String) -> bool:return false
	func cancellation_revision(_room: String) -> int:return 0
	func was_cancelled(_room: String,_serial: int) -> bool:return false
	func presentation_result(_room: String,_serial: int) -> Dictionary:return {"presented":presented,"caption":presented}
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var state:={}
	var response:={}
	var last_line:=""
	var generations:=0
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _ai_activity(_room: String) -> Dictionary:return state
	func lesson_question_active(_room: String) -> bool:return false
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:pass
	func _select_lecture_student(_room: String,_state: Dictionary) -> Dictionary:
		return {"identity":"alex","id":"alex","peer":2,"name":"Alex","npc":false}
	func generate_character_exchange(_person: Dictionary,_identity: String,_activity: Dictionary,_question: String,_extra_context: Dictionary={}) -> Dictionary:
		generations+=1
		return response.duplicate(true)
	func _finish_lesson_cue(room: String,_activity: Dictionary,owned: Dictionary,key: String,_board: Dictionary,_formal: bool,text: String,_point: Vector3) -> int:
		_release_lesson_wait(room,owned,key)
		last_line=text
		speech_player.presentations[room]={"serial":17}
		return 17
	func _prefetch_lesson_content(_room: String,_state: Dictionary,_board: Dictionary,_action: Dictionary,_teacher: String) -> void:pass

var checks:=0
var rows: Array=[]
var game: Game
var faculty: Faculty
var speech: Player

func _initialize() -> void:call_deferred("run")

func run() -> void:
	game=Game.new();game.add_child(game.lecture_classes);game.add_child(game.school);game.add_child(game.host_openai)
	var events:=Events.new();events.add_child(events.service);game.add_child(events);game.lecture_classes.classroom_events=events
	faculty=Faculty.new();game.add_child(faculty);faculty.game=game
	speech=Player.new();game.add_child(speech);faculty.speech_player=speech
	root.add_child(game)
	for route in ["room","formal"]:
		for kind in ["check","prediction","directed_question"]:
			for failure in ["offline","unavailable","silent","empty","review_rejected","valid"]:
				if not await exercise(route,kind,failure):return
	var report:={"passed":true,"checks":checks,"cases":rows.size(),"rows":rows,"scope":"Production Faculty generation and completion, controlled provider/review responses and speech completion; no Main, real provider, microphone, audio or renderer."}
	var output:=OS.get_environment("LABVOLT_QUESTION_FALLBACK_REPORT")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file==null:push_error("Cannot save question fallback evidence");quit(1);return
		file.store_string(JSON.stringify(report,"\t"));file.close()
	game.queue_free();await process_frame
	print("LECTURE_QUESTION_FALLBACK PASS "+JSON.stringify({"checks":checks,"cases":rows.size()}));quit(0)

func exercise(route: String,kind: String,failure: String) -> bool:
	var key:=route+":"+kind+":"+failure
	var generated:="What do you predict about electric current if one condition changes, and why?" if kind=="prediction" else "How can we describe electric current in our own words?"
	var action:={"type":kind,"executor":kind,"fact":FACT,"offset":0,"count":1,"expected_fact_id":"current-unit","curriculum_fact":true}
	var state:={"id":key,"kind":"lecture","ordinary_lecture":true,"phase":"lesson","teacher":"mr_phillips","course":"ETY155","room":{"id":ROOM},"lecture_segment":0,"lecture_retry_action":{"segment":0,"action":action},"ai_wait_key":key,"ai_waiting":true,"ai_teaching":failure!="offline","lecture_taught_facts":{"earlier-fact":{"segment":-1}}}
	var before: Dictionary=state.lecture_taught_facts.duplicate(true)
	var stage:={"index":0,"title":TOPIC,"learning_objective":"Explain the current quantity and its unit.","steps":[FACT],"required_fact_ids":["current-unit"],"text":FACT,"has_board":false}
	faculty.state=state;faculty.ai_stage[ROOM]=key;faculty.last_line="";faculty.generations=0
	faculty.response={"line":generated,"source":"ai"}
	if failure=="unavailable":faculty.response={"line":"The provider is unavailable.","source":"technical_unavailable"}
	elif failure=="silent":faculty.response={"line":FACT,"source":"ai","silent":true}
	elif failure=="empty":faculty.response={"line":" \n ","source":"ai"}
	game.host_openai.approve=failure!="review_rejected";game.host_openai.reviews=0
	speech.presentations.clear();speech.presented=false
	game.lecture_classes.classes.clear();game.school.activity={};game.school.phase="freeplay"
	if route=="formal":game.school.activity=state;game.school.phase="lesson"
	else:game.lecture_classes.classes[ROOM]=state
	await faculty._generate_ai_lesson(ROOM,state,state,key,stage,route=="formal")
	if not check(state.has("lecture_delivery_pending"),key+": failed question was silently discarded"):return false
	var pending: Dictionary=state.lecture_delivery_pending
	if not check(pending.action.type==kind and pending.action.delivery_method==kind,key+": selected question identity changed"):return false
	if not check(faculty.last_line.ends_with("?") and TOPIC.to_lower() in faculty.last_line.to_lower(),key+": no relevant question was asked"):return false
	if not check(FACT not in faculty.last_line and "amperes" not in faculty.last_line.to_lower(),key+": fallback disclosed the trusted answer"):return false
	if not check(pending.action.delivery_validated and pending.action.covered_fact_ids.is_empty(),key+": a question received fact coverage"):return false
	if kind=="prediction" and not check("predict" in faculty.last_line.to_lower() and "change" in faculty.last_line.to_lower(),key+": fallback lost the prediction method"):return false
	if kind=="directed_question" and not check(faculty.last_line.begins_with("Alex, ") and pending.action.selected_student.id=="alex",key+": selected human was not addressed"):return false
	if failure=="valid" and not check(faculty.last_line==("Alex, " if kind=="directed_question" else "")+generated,key+": valid reviewed question was rewritten"):return false
	if not check(faculty.generations==(0 if failure=="offline" else 1) and game.host_openai.reviews==(1 if failure in ["valid","review_rejected"] else 0),key+": failure recovery made an extra generation/review call"):return false
	if not check(not faculty.lecture_segment_idle(ROOM,state) and not state.has("lecture_answer_until") and state.lecture_taught_facts==before,key+": response window or coverage began before question presentation"):return false
	speech.presentations.clear();speech.presented=true
	if not check(not faculty.lecture_segment_idle(ROOM,state),key+": completed question did not wait for an answer"):return false
	var remaining:=int(state.get("lecture_answer_until",0))-Time.get_ticks_msec()
	if not check(remaining>7800 and remaining<=8000 and state.lecture_check_prompt.line==faculty.last_line,key+": ordinary bounded answer window was not retained"):return false
	if not check(int(state.lecture_nonprogress_actions)==1 and int(state.lecture_covered_facts)==0 and state.lecture_taught_facts==before and not state.has("lecture_completed_segment"),key+": question advanced required knowledge"):return false
	state.lecture_answer_until=Time.get_ticks_msec()-1
	if not check(faculty.lecture_segment_idle(ROOM,state) and not state.has("lecture_answer_until"),key+": no response permanently blocked progression"):return false
	if not check(faculty.lecture_segment_idle(ROOM,state) and state.lecture_action_serial==1 and state.lecture_taught_facts==before,key+": repeated completion duplicated credit"):return false
	rows.append({"route":route,"method":kind,"response":failure,"question":faculty.last_line,"passed":true})
	return true

func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value
