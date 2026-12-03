extends SceneTree
## Actual caption scheduler and faculty action ownership, with a controlled
## slow approach/stroke receipt. Native teacher reach is tested in Main.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const Board=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const ROOM:="elm253_lecture"
class Classes extends Node:
	var classes:={}
	var classroom_events: Node
	func _now() -> float:return Time.get_unix_time_from_system()
	func lecture_paused(_room: String) -> bool:return false
class School extends Node:
	var phase:="lesson"
	var activity:={}
class Game extends Node:
	var lecture_classes:=Classes.new()
	var school:=School.new()
	var session:={"online":false}
class Surface extends Node3D:
	func physical_trace_local_position(offset: Vector2) -> Vector3:return Vector3(offset.x*.001,1.-offset.y*.001,0.)
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var owned: Dictionary={}
	var surface: Node3D
	var anchor: Node3D
	var events: Array=[]
	var routes:=0
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _lecture_host_state(_room: String) -> Dictionary:return owned
	func _ai_activity(_room: String) -> Dictionary:return owned
	func _lecture_stroke_board(_room: String) -> Node:return surface
	func _model_for_room(_room: String,_id: String) -> Node3D:return anchor
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:pass
	func _debug_event(_room: String,kind: String,data: Dictionary) -> void:events.append({"kind":kind,"data":data.duplicate(true)})
	func _hand_hold_active(_room: String) -> bool:return false
	func _lecture_recording_pending(_room: String) -> bool:return false
	func _voice_recipients(_room: String) -> Array[int]:return []
	func _question_visual_visible(_room: String,_state: Dictionary) -> bool:return true
	func _prefetch_lesson_content(_room: String,_state: Dictionary,_board: Dictionary,_action: Dictionary,_teacher: String) -> void:pass
	func _character_gesture(_room: String,_model: Node3D,_mood: String,_answer: bool,_gesture: String="",_point: Vector3=Vector3.INF) -> void:pass
	func _write_lesson_note(room: String,_id: String,key: String,state: Dictionary,segment: int,action: Dictionary,_formal: bool) -> Vector3:
		routes+=1
		var approach_delay:=2.25 if action.has("presentation_id") and int(action.beat_index)==0 else .02
		if int(action.get("presentation_generation",0))==2:approach_delay=.35
		elif int(action.get("presentation_generation",0))==3:approach_delay=1.2
		await get_tree().create_timer(approach_delay,false).timeout
		if not _board_operation_owned(room,state,key,action):return Vector3.INF
		var note:=Board.prepare_note(state.get("lecture_board_note",{}),key,segment,action,Time.get_unix_time_from_system())
		if note.is_empty():return Vector3.INF
		note.duration=.14;note.finish_at=Time.get_unix_time_from_system()+.14;state.lecture_board_note=note
		return Vector3(0,1,0)
	func _finish_lesson_cue(room: String,_activity: Dictionary,state: Dictionary,_key: String,_board: Dictionary,_formal: bool,text: String,_point: Vector3) -> int:
		var serial:=_next_speech(room)
		var options:=Runtime.presentation_speech_options(state.lecture_presentation_slide,text)
		options.expect_audio=false;options.lecture_caption_fallback=true;options.character_id="mr_bro";options.conversation_id=state.id
		return serial if speech_player.accept(room,"Mr Bro",serial,text,2,anchor,null,1.,options) else 0
var game: Game
var faculty: Faculty
var speech: Node
var checks:=0
func _initialize() -> void:call_deferred("run")
func check(condition: bool,message: String) -> bool:
	checks+=1
	if not condition:push_error(message);quit(1)
	return condition
func run() -> void:
	var spec:={"title":"Build the calculation","layout":"stacked","elements":[{"id":"given","kind":"equation","text":"V = 12 V","persistent":true},{"id":"answer","kind":"equation","text":"I = 2 A","persistent":true}],"beats":[
		{"id":"write","narration":"Write the supply voltage.","focus_ids":["given"],"reveal_ids":["given","answer"],"teacher_action":{"op":"write","target":"given"}},
		{"id":"underline","narration":"Underline the known voltage.","focus_ids":["given"],"teacher_action":{"op":"underline","target":"given"}},
		{"id":"circle","narration":"Circle the current result.","focus_ids":["answer.I"],"teacher_action":{"op":"circle","target":"answer.I"}},
		{"id":"connect","narration":"Connect the two quantities.","focus_ids":["given","answer"],"teacher_action":{"op":"connect","target":"given","to":"answer"}},
		{"id":"erase","narration":"Clear the voltage annotations.","focus_ids":["given"],"teacher_action":{"op":"erase_annotation","target":"given"}}]}
	var slide:=Slide.compile(spec,0);slide.id="physical-actions";slide.segment=0
	if not check(slide.get("ok",false),"Physical action fixture was rejected: "+str(slide.get("errors",[]))):return
	game=Game.new();game.add_child(game.school);game.add_child(game.lecture_classes);root.add_child(game)
	faculty=Faculty.new();faculty.game=game;game.add_child(faculty)
	var world:=Node3D.new();root.add_child(world)
	var camera:=Camera3D.new();world.add_child(camera);camera.current=true
	var anchor:=Node3D.new();world.add_child(anchor);anchor.position=Vector3(0,0,-2);faculty.anchor=anchor
	var surface:=Surface.new();world.add_child(surface);faculty.surface=surface
	speech=Speech.new();world.add_child(speech);speech.configure(false,true);faculty.speech_player=speech
	speech.utterance_lifecycle.connect(faculty._record_speech_lifecycle)
	var state:={"id":"physical-action-class","teacher":"mr_bro","phase":"lesson","_lecture_generation":1,"lecture_segment":0,"presentation_beats_seen":{}}
	faculty.owned=state;game.school.activity=state
	if not check(Visuals.prepare_presentation(state,slide,Time.get_unix_time_from_system()),"Physical action slide did not prepare"):return
	var selected:={"type":"work_example","executor":"work_example","automatic_slide":true,"visual_required":true,"visual_started":true,"delivery_validated":true}
	faculty._complete_lesson_presentation(ROOM,state,state,"test-cue",{"index":0},true,slide.narration,Vector3.INF,selected,{"source":"fixture"},false,"","static_slide",{})
	var serial:=int(state.lecture_delivery_pending.serial)
	await create_timer(.1).timeout
	if not check(state.get("presentation_annotation_busy",false) and speech.has_suspended(ROOM),"Slow physical action did not hold its actual narration part"):return
	if not check(not faculty.lesson_question_active(ROOM),"Physical hold incorrectly paused its own board operation"):return
	await create_timer(2.05).timeout
	if not check(state.lecture_presentation_slide.beat_index==0 and speech.has_suspended(ROOM),"Speech advanced beyond a physical action before the teacher arrived"):return
	# A requested drawing can take the board route; the interrupted teacher
	# annotation remains on the original slide's independent checkpoint.
	faculty.ai_busy[2]=ROOM
	if not check(faculty._queue_question_board(state,{"op":"draw","id":"requested-series","lesson_diagram":"series"},0,"student-request"),"Question drawing failed validation"):return
	var transaction: Dictionary=faculty._begin_question_visual(ROOM,state,"student-request",0)
	faculty._perform_question_board(ROOM,state)
	await create_timer(.35).timeout
	if not check(transaction.phase=="inspecting" and state.presentation_annotation_busy and speech.has_suspended(ROOM),"Question did not interrupt physical action without resuming narration"):return
	faculty.ai_busy.clear()
	for tick in 7:
		transaction.sample_ms=Time.get_ticks_msec()-500;faculty._advance_question_visual(ROOM,state)
		if not state.has("question_visual_transaction"):break
	if not check(not state.has("question_visual_transaction") and state.get("presentation_annotation_busy",false) and speech.has_suspended(ROOM),"Question completion released the still-pending physical action"):return
	var deadline:=Time.get_ticks_msec()+26000
	while Time.get_ticks_msec()<deadline and speech.presentation_result(ROOM,serial).is_empty():
		faculty._sync_board_interruptions()
		await create_timer(.03).timeout
	var receipt: Dictionary=speech.presentation_result(ROOM,serial)
	if not check(receipt.get("presented",false) and receipt.get("caption",false),"Physical action gating prevented eventual complete narration"):return
	var results: Dictionary=state.get("presentation_teacher_action_results",{})
	if not check(results.size()==5 and results.values().all(func(result):return result.succeeded),"A planned physical write/underline/circle/connect/erase action was silently skipped: "+str(results)):return
	if not check(not state.get("presentation_annotation_busy",false) and not speech.has_suspended(ROOM),"Physical action left narration permanently held"):return
	var objects:=Board.settled_objects(state.lecture_board_note)
	if not check(objects.size()==1 and objects[0].get("presentation_targets",[])==["answer.I"],"Targeted erasure removed unrelated annotation ink"):return
	if not check(state.lecture_question_visuals.size()==1 and state.lecture_question_visuals[0].completed,"Question drawing history was overwritten by resumed teacher ink"):return
	# A replacement can deliberately reuse a presentation id and beat index.
	# The retiring route must neither write into nor release the new owner.
	var replacement:=Slide.compile({"title":"Replacement calculation","layout":"stacked","elements":[spec.elements[0]],"beats":[{"id":"write","narration":"Write the supply voltage.","focus_ids":["given"],"reveal_ids":["given"],"teacher_action":{"op":"write","target":"given"}}]},0)
	replacement.id="reused-presentation";replacement.segment=0
	state._lecture_generation=2;state.presentation_beats_seen={};state.presentation_teacher_action_results={}
	Visuals.prepare_presentation(state,replacement,Time.get_unix_time_from_system())
	faculty._complete_lesson_presentation(ROOM,state,state,"retired-cue",{"index":0},true,replacement.narration,Vector3.INF,selected,{"source":"fixture"},false,"","static_slide",{})
	var retired_serial:=int(state.lecture_delivery_pending.serial)
	await create_timer(.1).timeout
	if not check(state.get("presentation_annotation_busy",false),"Retiring physical route did not acquire its hold"):return
	state._lecture_generation=3;state.presentation_beats_seen={};state.presentation_teacher_action_results={}
	Visuals.prepare_presentation(state,replacement.duplicate(true),Time.get_unix_time_from_system())
	faculty._complete_lesson_presentation(ROOM,state,state,"replacement-cue",{"index":0},true,replacement.narration,Vector3.INF,selected,{"source":"fixture"},false,"","static_slide",{})
	var replacement_serial:=int(state.lecture_delivery_pending.serial)
	await create_timer(.5).timeout
	if not check(speech.was_cancelled(ROOM,retired_serial) and state.get("presentation_annotation_busy",false) and state.get("presentation_annotation_owner",{}).get("generation",0)==3,"Retired route released the replacement's physical action hold"):return
	if not check(state.presentation_teacher_action_results.is_empty() and speech.presentation_result(ROOM,replacement_serial).is_empty(),"Retired physical route credited the replacement presentation"):return
	deadline=Time.get_ticks_msec()+8000
	while Time.get_ticks_msec()<deadline and speech.presentation_result(ROOM,replacement_serial).is_empty():await create_timer(.03).timeout
	if not check(speech.presentation_result(ROOM,replacement_serial).get("presented",false) and state.presentation_teacher_action_results.get(0,{}).get("succeeded",false) and not state.get("presentation_annotation_busy",false),"Replacement presentation did not finish its own physical action"):return
	print("PRESENTATION_PHYSICAL_ACTIONS PASS checks=",checks," actual captions; controlled slow physical route/stroke; question interrupt and five action types")
	speech.clear_session();world.queue_free();game.queue_free();await process_frame;quit(0)
