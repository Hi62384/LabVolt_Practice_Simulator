extends SceneTree
## Real classroom scheduling and local relationship selection with a counted
## generation boundary. No network/provider/hardware claim is made here.
const Students=preload("res://scripts/campus/academics/classroom_students.gd")
const Profiles=preload("res://scripts/campus/academics/class_character_profile.gd")
const Memory=preload("res://scripts/campus/academics/character_memory.gd")
const SocialStyle=preload("res://scripts/campus/academics/character_social_style.gd")
const Social=preload("res://scripts/campus/academics/classmate_social.gd")
var checks:=0
var failures: Array[String]=[]

class Faculty extends Node:
	var ai_busy: Dictionary={}
	var questions: Array=[]
	var brain:=Memory.new()
	func student_speech_pending(_id: String) -> bool:return false
class Session extends Node:
	var roster: Dictionary={1:{}}
class School extends Node:
	var identities: Dictionary={1:"host-person",2:"guest-person"}
class Client extends Node:
	var busy:=false
class Classes extends Node:
	var classes: Dictionary={}
	var positions: Dictionary={1:Vector3(100.,0.,0.),2:Vector3.ZERO}
	var rooms: Dictionary={1:"hallway",2:"classroom"}
	func _inside(peer: int,room: String) -> bool:return rooms.get(peer,"")==room
	func _position(peer: int) -> Vector3:return positions.get(peer,Vector3.INF)
class Game extends Node:
	var faculty:=Faculty.new()
	var session:=Session.new()
	var school:=School.new()
	var host_openai:=Client.new()
	var lecture_classes:=Classes.new()
	func _init() -> void:
		add_child(faculty);add_child(session);add_child(school);add_child(host_openai);add_child(lecture_classes)
class CountedStudents extends Students:
	var generated:=0
	var greetings: Array[String]=[]
	func _start_player_greeting(activity: Dictionary,member: Dictionary,_peer: int,_identity: String,_point: Vector3,_room: String) -> void:
		greetings.append(str(member.profile.id));activity.social_pending=false
	func _start_social_exchange(activity: Dictionary,_speaker: Dictionary,_listener: Dictionary,_history: Dictionary,_reverse: Dictionary,_room: String) -> void:
		generated+=1
		activity.social_pending=false

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message)

func _initialize() -> void:_run.call_deferred()

func _run() -> void:
	var game:=Game.new();root.add_child(game)
	var students:=CountedStudents.new();game.add_child(students);students.game=game
	var actors: Dictionary={}
	for index in 2:
		var person:=Profiles.legacy_student(index);person.traits.initiative=1.
		actors[person.id]={"profile":person,"position":Vector3(float(index),0.,0.),"arrival":0.,"arrived":true,"seated":true,"action":"listening"}
	var activity:={"id":"budget-class","phase":"arrival","deadline":INF,"classmates":actors}
	game.lecture_classes.classes.classroom=activity
	for tick in 1200:students._before_class(activity,float(tick),"classroom")
	check(students.generated==0 and students.background_turns.is_empty(),"Unobserved classroom makes zero requests across 1,200 scheduler ticks")
	game.lecture_classes.positions[1]=Vector3.ZERO;game.lecture_classes.rooms[1]="classroom"
	students._before_class(activity,1500.,"classroom")
	check(students.generated==1,"Nearby human still permits natural social initiation")
	activity.social_pairs={};activity.social_next=0.;students.social_next_global=0.
	game.lecture_classes.positions[1]=Vector3(50.,0.,0.)
	students._before_class(activity,1600.,"classroom")
	check(students.generated==1,"A distant player does not authorize inaudible optional speech")
	game.session.roster[2]={}
	students._before_class(activity,1700.,"classroom")
	check(students.generated==2,"Remote player's nearby position enables host-authoritative optional speech")
	game.faculty.questions=[{"peer":2,"content":"A direct question"}]
	activity.social_pairs={};activity.social_next=0.;students.social_next_global=0.
	students._before_class(activity,1800.,"classroom")
	check(students.generated==2,"Queued player conversation has priority over optional NPC social work")
	game.faculty.questions.clear()
	var now:=Time.get_ticks_msec()
	check(students._reserve_background_turn("classroom",activity,now),"Third optional turn fits shared budget")
	check(students._reserve_background_turn("classroom",activity,now),"Fourth optional turn fits shared budget")
	check(not students._reserve_background_turn("classroom",activity,now),"Fifth optional turn is deferred without making an API request")
	check(students._reserve_background_turn("classroom",activity,now+Students.BACKGROUND_WINDOW_MS),"Budget becomes available after the rolling window")
	for member in actors.values():member.removed_from_class=true
	check(not students._has_player_audience("classroom",activity),"Removed actors cannot keep an invisible background conversation active")
	for member in actors.values():member.removed_from_class=false
	activity.classmate_reply={"phase":"arrival","room":"classroom","line":"Late optional reply"}
	game.session.roster.erase(2)
	students._show_preclass_reply(activity,2000.)
	check(not activity.has("classmate_reply"),"Leaving the room discards queued optional reply before TTS")
	check(not students._background_current("classroom",activity,"arrival"),"In-flight generation guard invalidates when audience leaves")
	game.lecture_classes.classes.clear()
	check(not students._activity_current(activity,"arrival"),"Ended class cannot retain a valid background callback")
	# Same classroom and same audience: different personality signatures
	# change who opens the conversation and whether they reconnect later.
	var profiles: Dictionary={}
	for index in range(150):
		var id:="campus_student_"+str(index).pad_zeros(32)
		var mode:=SocialStyle.mode_for_id(id)
		if profiles.has(mode):continue
		var profile:=Profiles.legacy_student(0)
		profile.id=id
		profile.traits=SocialStyle.effective_traits(id,profile.traits)
		profiles[mode]=profile
	if profiles.has("reticent") and profiles.has("gregarious"):
		var quiet:={"profile":profiles.reticent,"position":Vector3.ZERO,"arrival":0.,"arrived":true,"seated":true,"action":"listening"}
		var chatty:={"profile":profiles.gregarious,"position":Vector3(1.,0.,0.),"arrival":0.,"arrived":true,"seated":true,"action":"listening"}
		var pair:=Social.pair_key(quiet.profile.id,chatty.profile.id)+":arrival"
		var pair_actors: Array=[quiet,chatty]
		var chosen:=Social.choose(pair_actors,game.faculty.brain,{},"arrival",4000.)
		check(not chosen.is_empty() and chosen[0].profile.id==chatty.profile.id,"Shy student does not initiate; talkative student does")
		check(Social.choose(pair_actors,game.faculty.brain,{pair:4060.},"arrival",4050.).is_empty(),"Repeated pair conversation observes cooldown")
		check(not Social.choose(pair_actors,game.faculty.brain,{pair:4060.},"arrival",4070.).is_empty(),"Talkative student can reconnect after cooldown")
		var room_activity:={"id":"personality-greetings","phase":"arrival","deadline":INF,"classmates":{quiet.profile.id:quiet,chatty.profile.id:chatty}}
		game.session.roster[2]={}
		game.lecture_classes.classes.classroom=room_activity
		students.background_turns.clear();students.social_next_global=0.
		students._greet_nearby_player(room_activity,"classroom",4100.)
		check(students.greetings==[chatty.profile.id],"Talkative student initiates with player, not shy student")
		students._greet_nearby_player(room_activity,"classroom",4121.)
		check(students.greetings.size()==1,"Player greeting cooldown prevents spam")
		students._greet_nearby_player(room_activity,"classroom",4400.)
		check(students.greetings.size()==2,"Talkative student can approach same player again after cooldown")
	else:check(false,"Both social extremes available")
	# Dynamic lectures deliberately have no deadline; optional social behavior
	# must still pass exactly the existing audience, priority and budget gates.
	students.background_turns.clear();students.social_next_global=0.
	game.session.roster[2]={}
	for member in actors.values():member.action="whispering"
	var dynamic:={"id":"dynamic-budget","phase":"lesson","kind":"lecture","ordinary_lecture":true,"deadline":0.,"classmates":actors,"teaching":{"dynamic_curriculum":true,"stages":[{"text":"Voltage compares two connection points."}]}}
	game.lecture_classes.classes.classroom=dynamic
	students._before_class(dynamic,3000.,"classroom")
	check(students.generated==3 and students.background_turns.size()==1 and dynamic.deadline==0.,"A coverage-driven lesson permits a budgeted social exchange without inventing a deadline")
	dynamic.social_pairs={};dynamic.social_next=0.;students.social_next_global=0.
	game.faculty.questions=[{"peer":2,"content":"An active student question"}]
	students._before_class(dynamic,3100.,"classroom")
	check(students.generated==3,"Player conversation still takes priority during a coverage-driven lesson")
	game.faculty.questions.clear();dynamic.phase="assignment";dynamic.deadline=3205.
	students._before_class(dynamic,3200.,"classroom")
	check(students.generated==3,"A nearly expired assessment retains its social-work deadline guard")
	dynamic.phase="lesson";dynamic.deadline=0.;dynamic.ordinary_lecture=false
	students._before_class(dynamic,3300.,"classroom")
	check(students.generated==3,"A timed official session retains its deadline guard")
	dynamic.ordinary_lecture=true;game.session.roster.erase(2)
	students._before_class(dynamic,3400.,"classroom")
	check(students.generated==3,"A zero-deadline lecture without listeners still makes no optional request")
	game.queue_free();await process_frame
	for failure in failures:printerr("FAIL: "+failure)
	print("STUDENT_BACKGROUND_BUDGET %s (%d checks; scheduler/request-boundary fixture)"%["PASS" if failures.is_empty() else "FAIL",checks])
	quit(0 if failures.is_empty() else 1)
