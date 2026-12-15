extends SceneTree
## Exercises production Faculty routes, animation, board-pose synchronization,
## question controls and caption delivery with deterministic scene/provider inputs.
## No live AI response, actual remote transport or rendered visual-quality claim.
const Toon=preload("res://scripts/toon_character.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Storage=preload("res://scripts/procedural_animation/storage.gd")
const ROOMS:=["ac_lab","dc_lab"]

class Classes extends Node:
	var classes: Dictionary={}
	var signs: Dictionary={}
	var classroom_events: Node
	var clock:=100.
	var publishes:=0
	func _now() -> float:return clock
	func _stage(_activity: Dictionary) -> Dictionary:return {"index":2,"title":"Electrical quantities"}
	func lecture_paused(_room: String) -> bool:return false
	func _publish() -> void:publishes+=1

class School extends Node:
	var activity: Dictionary={}
	var presentation: Dictionary={"dynamic_curriculum":true,"stages":[{"title":"Electrical quantities"}]}
	var phase:="lesson"
	var local_identity := "lab_runtime_student"
	var identities: Dictionary={1:"lab_runtime_student",2:"lab_runtime_guest"}
	var broadcasts:=0
	func teaching_stage() -> Dictionary:return {"index":2,"title":"Electrical quantities"}
	func broadcast() -> void:broadcasts+=1

class Registry extends RefCounted:
	var room:="ac_lab"
	func locate(_point: Vector3) -> String:return room
	func room_contains(_room: String,point: Vector3) -> bool:return point.is_finite()

class Campus extends Node:
	var registry:=Registry.new()

class World extends Node3D:
	var teacher:=Node3D.new()
	var dc_instructor:=Node3D.new()
	var teaching_board: Node
	func _init() -> void:add_child(teacher);add_child(dc_instructor)

class Preferences extends Node:
	var values: Dictionary={"teacher_speech":false,"teacher_subtitles":true}

class Session extends Node:
	var roster: Dictionary={1:{"name":"Student"}}
	var poses: Dictionary={}

class Game extends Node3D:
	var lecture_classes:=Classes.new()
	var school:=School.new()
	var school_world:=World.new()
	var campus:=Campus.new()
	var client_preferences:=Preferences.new()
	var session:=Session.new()
	var player:=Node3D.new()
	var host_openai:=Node.new()
	func _init() -> void:
		for child in [lecture_classes,school,school_world,campus,client_preferences,session,player,host_openai]:add_child(child)

class BoardTarget extends Node3D:
	signal stroke_advanced
	var active:=true
	var tip:=Vector3(0.,1.5,.4)
	var gesture:=""
	func stroke_gesture() -> String:return gesture
	func stroke_target() -> Vector3:return tip

class Interaction extends "res://scripts/campus/academics/character_interaction.gd":
	var last_execution: Dictionary={}
	func prepare(_client: Node,_person: Dictionary,_identity: String,activity: Dictionary,_question: String,extra: Dictionary={}) -> Dictionary:
		return {"turn":{"interpretation":{"requested_action":""},"relationship":{},"decision":{},"emotions":{},"emotion":"steady","pose":""},
			"activity":activity,"context":{},"extra":extra,"event_id":"lab-controls-fixture"}
	func generate(_client: Node,prepared: Dictionary) -> Dictionary:
		last_execution=prepared.extra.get("executed_action",{}).duplicate(true)
		return {"plan":{},"silent":true,"line":"","source":"fixture","emotion":"steady"}
	func record(_result: Dictionary,_delivered:=true) -> bool:return true

class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var interrupted:=false
	var public_activity: Dictionary={}
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _ai_activity(room: String) -> Dictionary:
		if not public_activity.is_empty():return public_activity
		if game.lecture_classes.classes.has(room):return game.lecture_classes.classes[room]
		if str(game.school.activity.get("room",{}).get("id",""))!=room:return {}
		var result: Dictionary=game.school.activity.duplicate(true)
		result.phase=game.school.phase
		return result
	func _model_for_room(room: String,_id: String) -> Node3D:return _moving_teacher(room)
	func lesson_question_active(_room: String) -> bool:return interrupted
	func _record_step() -> void:pass
	func _voice_conversation_step() -> void:pass
	func _step_manual_reveal(_delta: float) -> void:pass
	func _sync_lab_teachers() -> void:pass
	func _step_lab_routes(_delta: float) -> void:pass
	func _sync_lectures() -> void:pass
	func _prune_class_calls() -> void:pass
	func _update_food_patrol(_delta: float) -> void:pass
	func _character_observations(_peer: int,_model: Node3D,_activity: Dictionary) -> Dictionary:return {"player_visible":false}
	func _ac_measurement_context(_peer: int,_activity: Dictionary) -> String:return ""
	func _attach_thinking(_extra: Dictionary,_target: Dictionary) -> void:pass
	func _enable_sentence_prefetch(_extra: Dictionary,_peer: int,_room: String) -> void:pass
	func _character_context_current(_epoch: int,_activity: Dictionary) -> bool:return true
	func _voice_context_valid(_peer: int,_context: Dictionary) -> bool:return true
	func _report_voice_stage(_peer: int,_context: Dictionary,_stage: String,_message: String="") -> void:pass
	func _mark_character_response_ready(_result: Dictionary,_timing: Dictionary) -> void:pass
	func _context_question_status(_peer: int,_room: String,_actor: String,_message: String,_context: Dictionary={},_dialogue:=false) -> void:pass
	func _set_attention(_room: String,_id: String,_point: Vector3) -> void:pass
	func _uses_class_voice() -> bool:return false

var checks:=0
var failures: Array[String]=[]
var game: Game
var faculty: Faculty
var speech: Node
var interaction: Interaction

func _initialize() -> void:run.call_deferred()

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);printerr("LAB TEACHING FAIL: "+message)

func state_for(room: String,formal: bool) -> Dictionary:
	var state:={"id":"fixture-"+room,"room":{"id":room},"teacher":"mr_bro","kind":"lab","ordinary_lab":true}
	game.lecture_classes.classes.clear()
	game.school.activity={}
	if formal:game.school.activity=state
	else:
		state.phase="lesson"
		state.teaching=game.school.presentation.duplicate(true)
		game.lecture_classes.classes[room]=state
	game.campus.registry.room=room
	return state

func run() -> void:
	create_timer(45.).timeout.connect(func():printerr("LAB TEACHING TIMEOUT");quit(1))
	game=Game.new();root.add_child(game)
	game.player.position=Vector3(20.,0.,20.)
	faculty=Faculty.new();faculty.game=game;game.add_child(faculty)
	interaction=Interaction.new();faculty.character_interaction=interaction
	speech=Speech.new();game.add_child(speech);speech.set_process(false);faculty.speech_player=speech
	var camera:=Camera3D.new();game.add_child(camera);camera.position=Vector3(1.,1.6,3.);camera.make_current()
	for index in ROOMS.size():
		var room: String=ROOMS[index]
		var mount: Node3D=game.school_world.teacher if index==0 else game.school_world.dc_instructor
		var model:=Toon.build(Toon.preset(index));model.name="InstructorModel";model.set_meta("faculty_id","mr_bro")
		mount.add_child(model);model.position=Vector3(float(index)*4.,0.,0.)
		var board:=BoardTarget.new();game.add_child(board);game.lecture_classes.signs[room]={"board":board}
		board.tip=model.global_position+Vector3(.4,1.4,.4)
	verify_routes()
	verify_remote_strokes()
	await verify_formal_controls()
	await verify_caption_delivery()
	print("LAB_TEACHING_RUNTIME %s checks=%d failures=%d (production orchestration, controlled scene/provider inputs)"%["PASS" if failures.is_empty() else "FAIL",checks,failures.size()])
	game.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)

func verify_routes() -> void:
	for room: String in ROOMS:
		var state:=state_for(room,true)
		var model:=faculty._moving_teacher(room)
		var animation:=model.get_node("AnimationPlayer") as AnimationPlayer
		faculty.classroom_routes.clear();faculty.classroom_last_positions.clear()
		faculty._animate_lecture_movement()
		check(animation.current_animation=="Idle",room+": a stationary host instructor has the idle animation")
		var path: Array[Vector3]=[model.global_position+Vector3(1.,0.,0.)]
		faculty.classroom_routes[room]={"key":"board:fixture","class_id":state.id,"teacher":"mr_bro","path":path,"index":0,"phase":"out","peer":0,"until":Time.get_ticks_msec()+20000}
		var before:=model.global_position
		faculty._step_classroom_routes(.1);faculty._animate_lecture_movement()
		check(model.global_position.distance_to(before)>.01 and animation.current_animation=="Walk",room+": collision-checked host board travel plays the walk animation")
		faculty.interrupted=true
		var paused:=model.global_position
		faculty._step_classroom_routes(1.);faculty._animate_lecture_movement()
		check(model.global_position.is_equal_approx(paused) and animation.current_animation=="Idle",room+": a question pauses board travel at its exact position")
		check(faculty.classroom_routes.get(room,{}).get("key","")=="board:fixture",room+": interruption retains the owned route")
		faculty.interrupted=false
		faculty._step_classroom_routes(.1);faculty._animate_lecture_movement()
		check(model.global_position.distance_to(paused)>.01 and animation.current_animation=="Walk",room+": the same route resumes with walking after the question")
		faculty.classroom_routes.clear()
		faculty.lab_routes[room]={"departing":false}
		faculty._animate_lecture_movement()
		check(animation.current_animation=="Walk",room+": ordinary lab travel retains its own animation controller")
		faculty.lab_routes.clear()

func verify_remote_strokes() -> void:
	game.school.activity={}
	var peer:=ENetMultiplayerPeer.new()
	check(peer.create_client("127.0.0.1",45994)==OK,"The remote-role fixture initializes")
	root.multiplayer.multiplayer_peer=peer
	check(not faculty.multiplayer.is_server(),"Stroke rehydration runs as a client without host route state")
	for room: String in ROOMS:
		var board: BoardTarget=game.lecture_classes.signs[room].board
		var model:=faculty._moving_teacher(room)
		var arm:=model.get_node("Body/ArmR") as Node3D
		board.gesture="write_board"
		faculty.reaction_pose.clear()
		faculty._sync_board_stroke_poses()
		check(faculty.reaction_pose.has(room),room+": joining mid-stroke recreates the lab instructor pose")
		if not faculty.reaction_pose.has(room):continue
		faculty.reaction_pose[room].until=Time.get_ticks_msec()-1
		faculty.reaction_pose[room].started=Time.get_ticks_msec()-8000
		faculty._process(.016)
		check(not board.stroke_advanced.get_connections().is_empty(),room+": ink continues driving the hand after the short reaction gesture expires")
		board.tip=arm.global_position+Vector3(.25,.12,.35)
		board.stroke_advanced.emit()
		var aim: Vector3=(arm.get_parent_node_3d().to_local(board.tip)-arm.position).normalized()
		check((arm.quaternion*Vector3.DOWN).dot(aim)>.999,room+": the real writing arm follows the newly advanced ink target")
		board.gesture="erase_board";faculty._process(.016)
		check(not board.stroke_advanced.get_connections().is_empty(),room+": synchronized erasing also continues after pose expiry")
		board.stroke_advanced.emit();board.gesture=""
		faculty._process(.016)
		check(board.stroke_advanced.get_connections().is_empty(),room+": a completed stroke stops binding the arm to ink updates")
		faculty.reaction_pose.clear()
	faculty.public_activity={"phase":"lesson","coverage_driven":true}
	check(faculty._lesson_caption_fallback("ac_lab",2,"ac_lab"),"A minimal public coverage-driven lab snapshot enables its local instructional caption")
	check(not faculty._lesson_caption_fallback("ac_lab",3,"ac_lab") and not faculty._lesson_caption_fallback("ac_lab",2,"dc_lab"),"Remote snapshot fallback stays restricted to local instructional delivery")
	faculty.public_activity={}
	peer.close();root.multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()

func ask(room: String,state: Dictionary,question: String,student:=1) -> void:
	await faculty._answer_question_inner(student,room,"mr_bro",str(state.id),question,Vector3.ZERO)

func verify_formal_controls() -> void:
	var scene:={"version":1,"title":"Current and resistance","duration":10.,"objects":[
		{"type":"rectangle","id":"load","x":300.,"y":200.,"width":140.,"height":80.},
		{"type":"line","id":"wire","x":100.,"y":240.,"width":200.,"height":0.},
		{"type":"text","id":"label","x":280.,"y":330.,"width":300.,"text":"Resistor","font":24.}]}
	for room: String in ROOMS:
		var state:=state_for(room,true)
		check(not state.has("phase"),room+": formal fixture keeps phase in school state, as production does")
		check(Visuals.apply(state,{"op":"create","scene":scene},100.,true),room+": the formal lesson has a real procedural animation")
		check(Visuals.apply(state,{"op":"seek","value":2.5},100.,true) and Visuals.apply(state,{"op":"pause"},100.,true),room+": animation is paused at a meaningful position")
		var playback: RefCounted=state.visual_playback
		var broadcasts:=game.school.broadcasts
		await ask(room,state,"Put the animation on the projector.")
		check(state.get("visual_surface","")=="projector" and game.school.broadcasts>broadcasts,room+": contextual local control mutates and broadcasts the formal lesson")
		check(not playback.playing and is_equal_approx(playback.clock,2.5),room+": display control preserves the paused animation position")
		await ask(room,state,"Pin the animation to this slide.")
		check(state.get("visual_slides",{}).has(2),room+": pinning uses the current formal lesson slide")
		var filename:="lab_"+room+"_"+str(Time.get_ticks_msec())
		await ask(room,state,"Save animation as "+filename)
		check(FileAccess.file_exists(Storage.ROOT+filename+".json"),room+": host saves the formal animation in user data")
		await ask(room,state,"Put the animation on the left.")
		check(playback.scene.get("layout","")=="left",room+": layout controls reach the actual formal playback")
		await ask(room,state,"Load animation "+filename)
		var restored: RefCounted=state.visual_playback
		check(restored!=playback and not restored.playing and is_equal_approx(restored.clock,2.5),room+": loading restores the paused formal playback checkpoint")
		var before: RefCounted=state.visual_playback
		await ask(room,state,"Load animation "+filename,2)
		check(state.visual_playback==before and str(interaction.last_execution.get("result","")).contains("host manages"),room+": a guest cannot load a host-local animation file")
		DirAccess.remove_absolute(Storage.ROOT+filename+".json")
		check(game.lecture_classes.classes.is_empty() and not state.has("phase"),room+": formal controls never create a detached room activity or alter its phase contract")

func verify_caption_delivery() -> void:
	for room: String in ROOMS:
		for formal in [false,true]:
			state_for(room,formal)
			speech.clear_session();speech.set_process(true)
			faculty._show_reaction(room,"mr_bro","Current is charge flow.",Vector3.INF,1,2)
			var caption: Label=speech.subtitles.get(room,{}).get("label")
			var route:="formal" if formal else "room"
			check(is_instance_valid(caption) and caption.is_visible_in_tree(),room+" "+route+": offline instructional narration has a visible caption")
			var deadline:=Time.get_ticks_msec()+5000
			while speech.presentation_result(room,1).is_empty() and Time.get_ticks_msec()<deadline:await process_frame
			var receipt: Dictionary=speech.presentation_result(room,1)
			check(receipt.get("presented",false) and receipt.get("caption",false) and not receipt.get("audio",false),room+" "+route+": completed visible fallback produces an honest caption delivery receipt")
			speech.set_process(false)
