extends SceneTree
## Actual faculty selector with local roster/memory/proficiency fixtures. No Main
## scene, provider, dialogue generation or rendering is used by this test.
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
const Faculty=preload("res://scripts/campus/academics/faculty.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const ROOM="selection_fixture"

class Session extends Node:
	var roster: Dictionary={1:{"name":"Volunteer"},2:{"name":"Quiet student"},3:{"name":"Third student"}}

class School extends Node:
	var activity: Dictionary={}
	var class_students: Dictionary={}
	var identities: Dictionary={1:"alice",2:"bob",3:"casey"}
	var archive: Dictionary={}
	func broadcast() -> void:pass

class Memory extends RefCounted:
	var observed: Dictionary={}
	var reads:=0
	func academic_patterns(identity: String,teacher: String="") -> Dictionary:
		reads+=1
		return {"courses":observed.get(teacher+":"+identity,{})}

class Students extends Node3D:
	var reads:=0
	func proficiency(_identity: String,_course: String,base: float) -> float:
		reads+=1;return base

class Rooms extends Node:
	var classroom: Dictionary={}
	var classes: Dictionary={}
	var outside: Array[int]=[]
	var classroom_students:=Students.new()
	var classroom_events: Node
	func _inside(peer: int,_room: String) -> bool:return peer not in outside
	func activity_for_room(_room: String) -> Dictionary:return classroom
	func _publish() -> void:pass

class AI extends Node:
	var calls:=0
	func ready_for_class() -> bool:calls+=1;return true
	func respond_class_plan(_prompt: String,_timeout: float=30.) -> Dictionary:calls+=1;return {}

class Game extends Node:
	var session:=Session.new()
	var school:=School.new()
	var lecture_classes:=Rooms.new()
	var host_openai:=AI.new()

var checks:=0
var failures: Array[String]=[]
var game: Game
var faculty: Faculty
var memory:=Memory.new()
var statistics: Dictionary={}

func _initialize() -> void:call_deferred("run")
func check(condition: bool,label: String) -> void:
	checks+=1
	if not condition:failures.append(label);push_error("LECTURE_STUDENT_SELECTION: "+label)

func state_for(teacher: String="mr_stone",formal: bool=false) -> Dictionary:
	var state:={"id":"selection-class","kind":"lecture","course":"ETY155","teacher":teacher,"students":{"alice":{"done":false},"bob":{"done":false},"casey":{"done":false}},"lecture_segment":0,"lecture_action_serial":7,"_lecture_rng_seed":12345}
	game.lecture_classes.classroom={"id":"selection-class","course":"ETY155","teacher":teacher,"hands":[],"classmates":{"npc":{"profile":{"id":"npc","name":"NPC student","knowledge":.8},"seated":true,"action":"listening"}}}
	if formal:
		game.school.activity=state;game.school.class_students=state.students
	else:
		game.school.activity={};game.lecture_classes.classes={ROOM:state}
	return state

func sample(state: Dictionary,count: int=1024) -> Dictionary:
	var result:={"alice":0,"bob":0,"casey":0,"npc":0}
	var history: Dictionary=state.get("_lecture_student_history",{}).duplicate(true)
	var turn:=int(state.get("_lecture_student_turn",0))
	for seed_value in count:
		state.lecture_called_students=[];state.erase("_lecture_student_rng")
		state._lecture_rng_seed=seed_value*7919+31
		state._lecture_student_history=history.duplicate(true);state._lecture_student_turn=turn
		var person:=faculty._select_lecture_student(ROOM,state)
		check(result.has(person.get("id","")),"Weighted selection returned an ineligible identity.")
		if result.has(person.get("id","")):result[person.id]+=1
	return result

func eligibility() -> void:
	for formal in [false,true]:
		var state:=state_for("mr_stone",formal)
		state.students.casey.done=true
		game.lecture_classes.outside=[2]
		game.session.roster[4]={"name":"Unenrolled"};game.school.identities[4]="outsider"
		game.session.roster[5]={"name":"Anonymous"};game.school.identities[5]=""
		game.session.roster[6]={"name":"Duplicate connection"};game.school.identities[6]="alice"
		var classmates: Dictionary=game.lecture_classes.classroom.classmates
		for id in ["removed","leaving","standing"]:classmates[id]={"profile":{"id":id,"knowledge":.5},"seated":id!="standing"}
		classmates.removed.removed_from_class=true;classmates.leaving.leaving_class=true
		var people:=faculty._lecture_participants(ROOM,state)
		check(people.size()==2 and people.map(func(person):return person.id)==["alice","npc"],"Eligibility included an absent/done/removed/duplicate student.")
		check(people[0].identity=="alice" and people[0].peer==1 and people[0].name=="Volunteer" and not people[0].npc,"Human identity or original peer changed.")
		check(people[1].identity=="npc" and people[1].npc,"NPC identity changed.")
		game.lecture_classes.outside=[]
		for peer in [4,5,6]:game.session.roster.erase(peer);game.school.identities.erase(peer)
	var state:=state_for()
	state.students.clear();game.lecture_classes.classroom.classmates.clear()
	check(faculty._select_lecture_student(ROOM,state).is_empty(),"An empty classroom selected somebody.")

func weighted_cases() -> void:
	var state:=state_for()
	statistics.neutral=sample(state)
	check(statistics.neutral.values().all(func(value):return int(value)>180),"Positive baseline selection excluded a neutral participant.")
	state=state_for();game.lecture_classes.classroom.hands=["alice"]
	statistics.volunteer=sample(state)
	check(statistics.volunteer.alice>2*statistics.volunteer.bob,"Raised hands did not materially increase selection weight.")
	state=state_for();game.lecture_classes.classroom.hand_identity="alice"
	var invited:=faculty._lecture_student_weight(faculty._lecture_participants(ROOM,state)[0],state,game.lecture_classes.classroom,Characters.teacher("mr_stone"),4)
	game.lecture_classes.classroom.erase("hand_identity")
	var ordinary:=faculty._lecture_student_weight(faculty._lecture_participants(ROOM,state)[0],state,game.lecture_classes.classroom,Characters.teacher("mr_stone"),4)
	check(invited>ordinary,"An acknowledged volunteer lost raised-hand priority.")
	state=state_for();state._lecture_student_history={"alice":{"calls":12,"last":12}};state._lecture_student_turn=12
	statistics.participation=sample(state)
	check(statistics.participation.bob>1.4*statistics.participation.alice,"Recent/frequent participation did not favor quieter students.")
	state=state_for("ms_bird_heart")
	faculty.lesson_feedback={"selection-class":{"question_serial":7,"segment":0,"understanding":{"alice":"clarify"}}}
	statistics.patient_clarify=sample(state)
	state=state_for("brian")
	statistics.impatient_clarify=sample(state)
	check(statistics.patient_clarify.alice>statistics.patient_clarify.bob*1.5,"Current clarification feedback did not support a struggling student.")
	check(statistics.patient_clarify.alice>statistics.impatient_clarify.alice+55,"Existing teacher personalities did not affect selection weights.")
	state=state_for("ms_bird_heart")
	var person: Dictionary=faculty._lecture_participants(ROOM,state)[0]
	var teacher:=Characters.teacher("ms_bird_heart")
	var current:=faculty._lecture_student_weight(person,state,game.lecture_classes.classroom,teacher,4)
	faculty.lesson_feedback["selection-class"].question_serial=6
	var stale:=faculty._lecture_student_weight(person,state,game.lecture_classes.classroom,teacher,4)
	check(current>stale,"Stale question feedback was treated as a current clarification.")
	faculty.lesson_feedback.clear()
	memory.observed={"mr_stone:alice":{"ETY155":{"trend":"struggling"}}}
	state=state_for();statistics.observed_difficulty=sample(state)
	check(statistics.observed_difficulty.alice>statistics.observed_difficulty.bob*1.5,"Verified course difficulty was ignored.")
	memory.observed={"mr_stone:alice":{"MTH147":{"trend":"struggling"}}}
	state=state_for();person=faculty._lecture_participants(ROOM,state)[0]
	var unrelated:=faculty._lecture_student_weight(person,state,game.lecture_classes.classroom,Characters.teacher("mr_stone"),4)
	memory.observed.clear()
	check(is_equal_approx(unrelated,faculty._lecture_student_weight(person,state,game.lecture_classes.classroom,Characters.teacher("mr_stone"),4)),"An unrelated course difficulty biased this class.")
	state=state_for();game.lecture_classes.classroom.classmates.npc.profile.knowledge=.2
	statistics.npc_needs_help=sample(state)
	check(statistics.npc_needs_help.npc>statistics.npc_needs_help.bob*1.5,"Existing NPC proficiency did not affect selection.")
	game.lecture_classes.classroom.classmates.npc.profile.knowledge=.8
	game.lecture_classes.classroom.classmates.npc.action="raising hand"
	var npc: Dictionary=faculty._lecture_participants(ROOM,state).back()
	var volunteered:=faculty._lecture_student_weight(npc,state,game.lecture_classes.classroom,Characters.teacher("mr_stone"),4)
	game.lecture_classes.classroom.classmates.npc.action="listening"
	check(volunteered>faculty._lecture_student_weight(npc,state,game.lecture_classes.classroom,Characters.teacher("mr_stone"),4),"An NPC volunteer did not receive raised-hand weight.")

func fairness_and_boundaries() -> void:
	for formal in [false,true]:
		var state:=state_for("ms_bird_heart",formal)
		game.lecture_classes.classroom.hands=["alice"]
		game.lecture_classes.classroom.classmates.npc.profile.knowledge=.1
		var before: String=JSON.stringify(game.lecture_classes.classroom.classmates)
		for cycle in 3:
			var called: Array=[]
			for turn in 4:
				var selected:=faculty._select_lecture_student(ROOM,state)
				check(str(selected.id) not in called,"Weighting repeated a student before everybody had an opportunity.")
				called.append(str(selected.id))
				check(not selected.has("weight") and not selected.has("needs_help") and not selected.has("academic_patterns"),"Private selection evidence escaped into the selected identity payload.")
			check(called.size()==4,"A weighted cycle omitted an eligible participant.")
		check(JSON.stringify(game.lecture_classes.classroom.classmates)==before and game.school.archive.is_empty(),"Selection changed NPC ability or official academic state.")
		var public:=Runtime.public_activity(state)
		check(not public.has("_lecture_student_history") and not public.has("_lecture_student_turn"),"Selection history escaped through public activity state.")
		# The existing no-response wait remains bounded by eight seconds.
		state.lecture_answer_until=0
		check(not faculty.lecture_segment_idle(ROOM,state),"A directed question did not wait for a response.")
		check(int(state.lecture_answer_until)<=Time.get_ticks_msec()+8000,"No-response wait was extended beyond its bound.")
		state.lecture_answer_until=Time.get_ticks_msec()-1
		check(faculty.lecture_segment_idle(ROOM,state) and not state.has("lecture_answer_until"),"No response permanently blocked lecture progress.")
	var first:=state_for();first._lecture_rng_seed=123
	var one:=faculty._select_lecture_student(ROOM,first)
	var second:=state_for();second._lecture_rng_seed=123
	var two:=faculty._select_lecture_student(ROOM,second)
	check(one==two,"Identical host seed/context did not reproduce selection.")
	check(game.host_openai.calls==0 and faculty.questions.is_empty() and faculty.ai_busy.is_empty(),"Local selection requested AI or queued dialogue.")
	check(game.lecture_classes.classroom_students.reads>0 and memory.reads>0,"Selection bypassed existing local knowledge/observation services.")

func run() -> void:
	game=Game.new();root.add_child(game)
	for node: Node in [game.session,game.school,game.lecture_classes,game.host_openai]:game.add_child(node)
	game.lecture_classes.add_child(game.lecture_classes.classroom_students)
	faculty=Faculty.new();game.add_child(faculty);faculty.set_process(false);faculty.game=game;faculty.brain=memory
	eligibility();weighted_cases();fairness_and_boundaries()
	print("LECTURE_STUDENT_SELECTION ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," draws=7168 live_ai=false actual_main=false ",JSON.stringify(statistics))
	game.free();quit(0 if failures.is_empty() else 1)
