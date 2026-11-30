extends SceneTree
## Production formal projection and avatar hand renderer; lightweight local
## roster/position fixtures, no Main, OpenAI or network. Event ENet tests cover
## the existing authority-only transport; this checks the ordinary formal view.
const Controller=preload("res://scripts/campus/academics/classroom_events/controller.gd")
const ROOM:="ety155_lecture"
class Session extends Node:
	var online:=false
	var roster:={1:{},2:{},3:{}}
class School extends Node:
	var identities:={1:"alice",2:"bob",3:"outsider"}
class Students extends Node3D:
	func snapshot(_activity: Dictionary,_now: float) -> Dictionary:return {}
class Registry extends RefCounted:
	var room:=ROOM
	func locate(_point: Vector3) -> String:return room
class Campus extends RefCounted:
	var registry:=Registry.new()
class Rooms extends "res://scripts/campus/academics/class_start/room_classes.gd":
	var absent: Array[int]=[]
	func _ready() -> void:set_process(false)
	func _inside(peer: int,_room: String) -> bool:return game.session.roster.has(peer) and peer not in absent
class Game extends Node:
	var session:=Session.new()
	var school:=School.new()
	var lecture_classes:=Rooms.new()
	var player:=Node3D.new()
	var campus:=Campus.new()
	var avatars:={}
var checks:=0

func _initialize() -> void:call_deferred("run")
func run() -> void:
	create_timer(15.).timeout.connect(func():push_error("LECTURE_HAND_PROJECTION timed out");quit(1))
	var game:=Game.new();root.add_child(game)
	for node: Node in [game.session,game.school,game.lecture_classes,game.player]:game.add_child(node)
	var rooms: Rooms=game.lecture_classes;rooms.game=game;rooms.school=game.school
	rooms.classroom_students=Students.new();rooms.add_child(rooms.classroom_students)
	var activity:={"id":"formal-hand-fixture","phase":"lesson","room":{"id":ROOM},"students":{"alice":{"peer":1},"bob":{"peer":2}},"hands":["bob"]}
	rooms.formal_class=activity
	rooms._publish_formal_students()
	if not check(rooms.formal_public.raised_peers==[2] and rooms.formal_public.signed,"Formal projection omitted the authorized raised hand"):return
	if not check(not rooms.formal_public.has("hands") and not rooms.formal_public.has("students"),"Formal gesture projection exposed identity-ledger fields"):return
	var avatar:=Node3D.new();game.add_child(avatar);game.avatars[2]=avatar
	var model:=Node3D.new();model.name="CharacterModel";avatar.add_child(model)
	var arm:=Node3D.new();arm.name="ArmR";model.add_child(arm)
	var controller:=Controller.new();game.add_child(controller);controller.set_process(false);controller.game=game;controller.enabled=true
	controller._process(1.)
	if not check(arm.rotation.z>1.,"Formal raised hand did not reach the avatar renderer"):return
	activity.hands=[];rooms._publish_formal_students();controller._process(1.)
	if not check(arm.rotation.is_equal_approx(Vector3.ZERO),"Lowered formal hand stayed raised"):return
	activity.hands=["bob","bob","outsider","missing"]
	if not check(rooms._raised_lecture_peers(activity,ROOM)==[2],"Unenrolled or duplicate hands entered the public projection"):return
	rooms.absent.append(2)
	if not check(rooms._raised_lecture_peers(activity,ROOM).is_empty(),"An absent student remained visibly raised"):return
	rooms.absent.clear();game.school.identities[2]="replacement"
	if not check(rooms._raised_lecture_peers(activity,ROOM).is_empty(),"A rebound peer inherited an earlier identity's raised hand"):return
	game.school.identities[2]="bob";activity.students.bob.done=true
	if not check(rooms._raised_lecture_peers(activity,ROOM).is_empty(),"An ended student's hand remained visible"):return
	activity.students.bob.done=false;activity.phase="assignment"
	if not check(rooms._raised_lecture_peers(activity,ROOM).is_empty(),"Lecture hand escaped into assessment"):return
	activity.phase="lesson";activity.hands=["bob"];rooms._publish_formal_students()
	game.campus.registry.room="elsewhere";controller._process(1.)
	if not check(arm.rotation.is_equal_approx(Vector3.ZERO),"Formal hand leaked into another room"):return
	game.campus.registry.room=ROOM;rooms.formal_public={}
	rooms.public_classes[ROOM]={"raised_peers":[2]};controller._process(1.)
	if not check(arm.rotation.z>1.,"Existing room-started hand rendering regressed"):return
	game.queue_free();await process_frame
	print("LECTURE_HAND_PROJECTION PASS checks=",checks);quit(0)

func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value
