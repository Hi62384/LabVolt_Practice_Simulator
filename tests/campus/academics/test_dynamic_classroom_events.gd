extends SceneTree
## Host service fixtures with two human identities and one NPC, no AI/network.
const Service=preload("res://scripts/campus/academics/classroom_events/service.gd")
const Round=preload("res://scripts/campus/academics/classroom_events/practice_round.gd")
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
	var results:=0
	func proficiency(_id: String,_course: String,_knowledge: Dictionary) -> float:return 1.
	func record_practice(_id: String,_course: String,_correct: bool,_week: int,_activity: Dictionary,_event: String,_kind: String) -> void:results+=1
	func record_quiz_rivals(_activity: Dictionary,_scores: Dictionary) -> void:pass
class Classes:
	var classes: Dictionary={}
	var classroom_students:=Students.new()
	func _inside(_peer: int,_room: String) -> bool:return true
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
	var service:=Service.new();game.add_child(service);service.configure(game)
	var question:={"id":"event.q0","kind":"choice","prompt":"Which unit measures current?","options":["amperes","volts","ohms","watts"],"answer":0,"answer_type":"choice","unit":"","explanation":"Current is measured in amperes.","input":{"kind":"choice","options":[]},"source_ids":["f0"]}
	var activity:={"id":"dynamic-event-fixture","room":{"id":"room"},"phase":"lesson","kind":"lecture","teacher":"mr_bro","course":"ETY155","week":3,"difficulty":0,"deadline":1000.,"ai_teaching":true,"students":{"alice":{"peer":1,"done":false},"bob":{"peer":2,"done":false}},"classmates":{"npc":{"seated":true,"profile":{"id":"npc","name":"NPC Student","knowledge":{},"traits":{"energy":.5}}}},"lecture_segment":0,"lecture_taught_facts":{"f0":true},"teaching":{"dynamic_curriculum":true,"stages":[{"steps":["Ohm's law relates voltage, current, and resistance; current is measured in amperes."],"required_fact_ids":["f0"]}]},"private_event_bank":{"ready":true,"questions":[question]}}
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
	print("DYNAMIC_CLASSROOM_EVENTS LOCAL_FIXTURE PASS variants=%d peers=2 npc_results=%d"%[modes.size(),game.lecture_classes.classroom_students.results])
	game.queue_free();await process_frame;quit(0)
