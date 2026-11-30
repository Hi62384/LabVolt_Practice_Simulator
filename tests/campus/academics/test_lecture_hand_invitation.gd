extends SceneTree
## Production ordinary-lecture hand queue for room and formal bindings. Presence,
## question activity and invitation playback are recorded local fixtures.
const ROOM="ety155_lecture"

class Session extends Node:
	var roster: Dictionary={1:{},2:{},3:{},4:{},5:{}}

class School extends Node:
	var identities: Dictionary={1:"alice",2:"bob",3:"casey",4:"outsider",5:""}

class Faculty extends Node:
	var active:=false
	var invitations: Array[Dictionary]=[]
	func lesson_question_active(_room: String) -> bool:return active
	func invite_question(room: String,teacher: String,peer: int,class_id: String) -> void:
		invitations.append({"room":room,"teacher":teacher,"peer":peer,"class_id":class_id})

class Service extends Node:
	var rooms: Dictionary={}

class Events extends Node:
	var service:=Service.new()

class Rooms extends "res://scripts/campus/academics/class_start/room_classes.gd":
	var absent: Array[int]=[]
	var publishes:=0
	var formal_publishes:=0
	func _inside(peer: int,_room: String) -> bool:return game.session.roster.has(peer) and peer not in absent
	func _publish() -> void:publishes+=1
	func _publish_formal_students() -> void:formal_publishes+=1

class Game extends Node:
	var session:=Session.new()
	var school:=School.new()
	var faculty:=Faculty.new()

var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:call_deferred("run")
func check(condition: bool,label: String) -> void:
	checks+=1
	if not condition:failures.append(label);push_error("LECTURE_HAND_INVITATION: "+label)

func run_case(formal: bool) -> void:
	var game:=Game.new();root.add_child(game)
	for node: Node in [game.session,game.school,game.faculty]:game.add_child(node)
	var rooms:=Rooms.new();game.add_child(rooms);rooms.set_process(false);rooms.game=game;rooms.school=game.school
	var events:=Events.new();game.add_child(events);events.add_child(events.service);rooms.classroom_events=events
	var id:="hand-formal" if formal else "hand-room"
	var activity:={"id":id,"room":{"id":ROOM},"teacher":"mr_stone","course":"ETY155","kind":"lecture","phase":"lesson","deadline":700.,"teaching_started_at":100.,"teaching":{"stages":[],"duration_seconds":600.},"students":{"alice":{"peer":1},"bob":{"peer":2},"casey":{"peer":3}}}
	if formal:rooms.formal_class=activity
	else:rooms.classes[ROOM]=activity
	check(is_same(rooms.activity_for_room(ROOM),activity),"The hand queue did not bind to the correct class activity.")
	rooms._toggle_hand(1,ROOM,"old-class")
	rooms._toggle_hand(4,ROOM,id);rooms._toggle_hand(5,ROOM,id)
	rooms.absent=[2];rooms._toggle_hand(2,ROOM,id);rooms.absent=[]
	check(activity.get("hands",[]).is_empty(),"A stale, unsigned, anonymous or absent hand entered the queue.")
	activity.phase="assignment";rooms._toggle_hand(1,ROOM,id);activity.phase="lesson"
	check(activity.get("hands",[]).is_empty(),"An assessment accepted a lecture hand request.")
	rooms._toggle_hand(1,ROOM,id)
	check(activity.hands==["alice"],"A signed present student could not raise a hand.")
	rooms._toggle_hand(1,ROOM,id)
	check(activity.hands.is_empty(),"Toggling a raised hand did not lower it.")
	rooms._toggle_hand(1,ROOM,id);rooms._toggle_hand(2,ROOM,id)
	rooms._hand_turn(ROOM,activity,100.)
	check(game.faculty.invitations.size()==1 and game.faculty.invitations[0]=={"room":ROOM,"teacher":"mr_stone","peer":1,"class_id":id},"Invitation lost the original student, teacher or class identity.")
	check(activity.hand_identity=="alice" and activity.hands==["bob"] and activity.next_hand==120.,"Inviting the first volunteer did not start the bounded next-hand delay.")
	rooms._toggle_hand(1,ROOM,id)
	check(activity.hands==["bob"],"An invited student immediately requeued the same hand.")
	rooms._hand_turn(ROOM,activity,119.999)
	check(game.faculty.invitations.size()==1,"The next invitation ignored its minimum interval.")
	# No answer or completion callback is supplied. The real queue advances at
	# its twenty-second invitation bound instead of waiting forever.
	rooms._hand_turn(ROOM,activity,120.)
	check(game.faculty.invitations.size()==2 and game.faculty.invitations[1].peer==2,"A nonresponding volunteer permanently blocked the next student.")
	rooms._toggle_hand(3,ROOM,id)
	game.faculty.active=true;rooms._hand_turn(ROOM,activity,140.)
	check(game.faculty.invitations.size()==2 and activity.hands==["casey"],"An active question did not hold the next volunteer.")
	game.faculty.active=false;rooms._hand_turn(ROOM,activity,141.)
	check(game.faculty.invitations.size()==3 and game.faculty.invitations[2].peer==3,"The next volunteer did not resume after the active question.")
	rooms._toggle_hand(1,ROOM,id)
	activity.npc_voice_question=true;rooms._hand_turn(ROOM,activity,161.)
	check(game.faculty.invitations.size()==3 and activity.hands==["alice"],"An active NPC question was interrupted by a hand invitation.")
	activity.npc_voice_question=false
	events.service.rooms[ROOM]={};rooms._hand_turn(ROOM,activity,162.)
	check(game.faculty.invitations.size()==3 and activity.hands==["alice"],"An active class event did not hold the lecture hand queue.")
	events.service.rooms.clear()
	rooms._hand_turn(ROOM,activity,163.)
	check(game.faculty.invitations.size()==4 and game.faculty.invitations[3].peer==1,"The held lecture volunteer did not resume after an event.")
	# Disconnect and a changed identity are checked again when consuming a hand,
	# not only when it was originally raised.
	activity.hands=["alice","bob","casey"];activity.next_hand=0.
	game.session.roster.erase(1);game.school.identities[2]="new-person"
	rooms._hand_turn(ROOM,activity,200.)
	check(game.faculty.invitations.size()==5 and game.faculty.invitations[4].peer==3 and activity.hands.is_empty(),"Departed or rebound identities were invited from stale queue entries.")
	check(rooms.publishes>0 and (rooms.formal_publishes>0 if formal else rooms.formal_publishes==0),"Hand state did not use the correct room/formal publication binding.")
	game.free()

func run() -> void:
	run_case(false);run_case(true)
	print("LECTURE_HAND_INVITATION ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," routes=2 live_ai=false actual_main=false invitation_callback_fixture=true")
	quit(0 if failures.is_empty() else 1)
