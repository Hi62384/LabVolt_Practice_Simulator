extends SceneTree
## Production question scheduler + real speech suspension; the fixture supplies
## a bounded walking/stroke receipt so timing faults are reproducible headlessly.
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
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
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var owned: Dictionary={}
	var surface:=Node3D.new()
	var events: Array=[]
	var blocked:=false
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _lecture_host_state(_room: String) -> Dictionary:return owned
	func _ai_activity(_room: String) -> Dictionary:return owned
	func _lecture_stroke_board(_room: String) -> Node:return surface
	func _question_visual_visible(_room: String,_state: Dictionary) -> bool:return true
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:pass
	func _debug_event(_room: String,kind: String,data: Dictionary) -> void:events.append({"kind":kind,"data":data.duplicate(true)})
	func _hand_hold_active(_room: String) -> bool:return false
	func _voice_recipients(_room: String) -> Array[int]:return []
	func _lecture_recording_pending(_room: String) -> bool:return false
	func _set_hand_hold(room: String,held: bool) -> void:speech_player.set_interruption_hold(room,held or owned.has("question_visual_transaction"))
	func resume_voice_channel(channel: String,_room: String) -> void:
		if not owned.has("question_visual_transaction"):speech_player.resume_suspended(channel)
	func _write_lesson_note(room: String,_id: String,key: String,state: Dictionary,segment: int,action: Dictionary,_formal: bool) -> Vector3:
		await get_tree().create_timer(.035).timeout
		if blocked or not _board_operation_owned(room,state,key,action):return Vector3.INF
		var note:=BoardState.prepare_note(state.get("lecture_board_note",{}),key,segment,action,Time.get_unix_time_from_system())
		if note.is_empty():return Vector3.INF
		# Controlled marker receipt, not a claim of native physical rendering.
		note.duration=.08;note.finish_at=Time.get_unix_time_from_system()+.08
		state.lecture_board_note=note
		return Vector3(0,1,0)
var game: Game
var faculty: Faculty
var speech: Node
var anchor: Node3D
var serial:=10
var checks:=0
func _initialize() -> void:call_deferred("run")
func run() -> void:
	game=Game.new();game.add_child(game.school);game.add_child(game.lecture_classes);root.add_child(game)
	faculty=Faculty.new();faculty.game=game;game.add_child(faculty)
	anchor=Node3D.new();root.add_child(anchor)
	speech=Speech.new();root.add_child(speech);speech.set_process(false);faculty.speech_player=speech
	if not clock_cases():return
	for shape in ["series","parallel"]:
		if not await drawing_case(shape):return
	if not await blocked_case():return
	if not await stale_case():return
	speech.clear_session();speech.queue_free();anchor.queue_free();faculty.surface.free();game.queue_free();await process_frame
	print("QUESTION_VISUAL_TRANSACTIONS PASS checks=",checks," provider=controlled route/stroke receipts, real speech scheduler")
	quit(0)
func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value
func fresh_state() -> Dictionary:
	serial+=10
	var state:={"id":"question-test-"+str(serial),"teacher":"mr_bro","phase":"lesson","_lecture_generation":1,"lecture_segment":0,"lecture_action_serial":7,"lecture_taught_facts":{"previous":true}}
	state.lecture_presentation_slide={"id":"prepared-"+str(serial),"automatic":true,"segment":0,"beat_index":2,"visible_ids":["wire","formula"],"highlight_ids":["formula.I"],"finish_at":Time.get_unix_time_from_system(),"duration":0.}
	state.lecture_board_note=BoardState.prepare_note({},"teacher-annotation",0,{"board_command":{"op":"draw","id":"prior","text":"I = V / R"}},Time.get_unix_time_from_system()-20.)
	faculty.owned=state;game.school.activity=state;faculty.events.clear();faculty.blocked=false
	var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000
	var pcm:=PackedByteArray();pcm.resize(320000);wav.data=pcm
	speech.accept(ROOM,"Teacher",serial,"The original explanation is still in progress.",2,anchor,wav)
	return state
func drawing_case(shape: String) -> bool:
	var state:=fresh_state()
	var original_player: Node=speech.active[ROOM].player
	var original_note: Dictionary=state.lecture_board_note.duplicate(true)
	var original_slide: Dictionary=state.lecture_presentation_slide.duplicate(true)
	var requested:={"op":"draw","id":"asked-"+shape,"lesson_diagram":shape}
	if not check(faculty._queue_question_board(state,requested,0,"request-"+shape),"Valid requested circuit rejected"):return false
	var transaction: Dictionary=faculty._begin_question_visual(ROOM,state,"request-"+shape,0)
	if not check(speech.has_suspended(ROOM) and not speech.active.has(ROOM),"Visual acceptance did not pause original speech"):return false
	faculty._perform_question_board(ROOM,state)
	if not check(state.question_board_busy and not faculty.lecture_segment_idle(ROOM,state),"Requested route did not start while original speech was suspended"):return false
	await create_timer(.05).timeout
	if not check(transaction.phase=="drawing" and not speech.active.has(ROOM),"Original lecture resumed before drawing began"):return false
	faculty._sync_board_interruptions()
	if not check(not state.lecture_board_note.has("paused_at"),"Question paused its own requested stroke"):return false
	speech.accept(ROOM,"Teacher",serial+1,"Watch the two paths in this circuit.",3,anchor,speech.suspended[ROOM][0].active.item.stream)
	transaction.reply_serials.append(serial+1)
	await create_timer(.15).timeout
	if not check(transaction.phase=="inspecting" and state.has("question_visual_transaction"),"Drawing never reached inspection"):return false
	faculty._advance_question_visual(ROOM,state)
	if not check(speech.has_suspended(ROOM) and int(transaction.remaining_ms)==3000,"Inspection consumed time while the answer was playing"):return false
	speech._finished(ROOM,serial+1)
	if not check(not speech.active.has(ROOM) and speech.has_suspended(ROOM),"Answer completion resumed lecture before visual inspection"):return false
	# A follow-up extends the same response layer without replacing its checkpoint.
	if shape=="parallel":
		if not check(faculty._queue_question_board(state,{"op":"highlight","id":"asked-parallel","enabled":true},0,"follow-up"),"Immediate follow-up reference rejected"):return false
		var continued: Dictionary=faculty._begin_question_visual(ROOM,state,"follow-up",0)
		if not check(is_same(transaction,continued),"Follow-up lost the original presentation checkpoint"):return false
		faculty._perform_question_board(ROOM,state);await create_timer(.2).timeout
		if not check(transaction.phase=="inspecting","Follow-up edit did not complete"):return false
	if not check(state.lecture_action_serial==7 and state.lecture_taught_facts=={"previous":true},"Question changed curriculum completion"):return false
	for tick in range(1,7):
		transaction.sample_ms=Time.get_ticks_msec()-500
		faculty._advance_question_visual(ROOM,state)
		if tick<6 and not check(state.has("question_visual_transaction"),"Illustration was replaced before full inspection"):return false
	if not check(not state.has("question_visual_transaction") and speech.active.get(ROOM,{}).get("player")==original_player,"Original speech checkpoint was not resumed"):return false
	if not check(state.lecture_presentation_slide==original_slide and state.lecture_board_note==original_note,"Original slide, revealed elements, or teacher annotation changed"):return false
	if not check(state.lecture_question_visuals.size()==1 and state.lecture_question_visuals[0].completed and not state.lecture_question_visuals[0].note.objects.is_empty(),"Requested drawing was destroyed instead of retained independently"):return false
	var kinds: Array=[]
	for event in faculty.events:kinds.append(event.kind)
	if not check(kinds.find("question_visual_accepted")<kinds.find("question_visual_drawing_started") and kinds.find("question_visual_drawing_completed")<kinds.find("question_visual_resolved"),"Drawing lifecycle events are out of order"):return false
	speech.clear_session();return true
func blocked_case() -> bool:
	var state:=fresh_state();faculty.blocked=true
	faculty._queue_question_board(state,{"op":"draw","id":"blocked","lesson_diagram":"series"},0,"blocked-request")
	faculty._begin_question_visual(ROOM,state,"blocked-request",0)
	faculty._perform_question_board(ROOM,state);await create_timer(.07).timeout
	if not check(state.question_visual_transaction.phase=="failed" and state.question_board_queue.is_empty(),"Failed route kept retrying indefinitely"):return false
	faculty._advance_question_visual(ROOM,state)
	if not check(not state.has("question_visual_transaction") and speech.active.has(ROOM),"Failed route deadlocked suspended speech"):return false
	speech.clear_session();return true
func stale_case() -> bool:
	var state:=fresh_state()
	faculty._queue_question_board(state,{"op":"draw","id":"stale","lesson_diagram":"parallel"},0,"stale-request")
	faculty._begin_question_visual(ROOM,state,"stale-request",0)
	faculty._perform_question_board(ROOM,state)
	state._lecture_generation=2
	await create_timer(.06).timeout
	faculty._advance_question_visual(ROOM,state)
	if not check(not state.has("question_visual_transaction") and not state.get("question_board_busy",false) and not speech.active.has(ROOM) and not speech.has_suspended(ROOM),"Class change retained the old visual transaction or resumed stale speech"):return false
	speech.clear_session();return true
func clock_cases() -> bool:
	var tx:=Runtime.question_visual_transaction("c",2,3,"r",1000)
	if not check(Runtime.question_visual_current(tx,"c",2,3) and not Runtime.question_visual_current(tx,"c",3,3),"Visual transaction did not reject a stale generation"):return false
	if not check(Runtime.advance_question_visual(tx,1500,true,false,false)=="waiting" and tx.remaining_ms==3000,"Unstarted drawing consumed inspection"):return false
	tx.phase="inspecting"
	for flags in [[false,false],[true,true]]:
		Runtime.advance_question_visual(tx,int(tx.sample_ms)+500,flags[0],false,flags[1])
		if not check(tx.remaining_ms==3000,"Invisible or paused illustration consumed inspection time"):return false
	Runtime.advance_question_visual(tx,int(tx.sample_ms)+500,true,true,false)
	if not check(tx.remaining_ms==3000,"An answer in progress consumed inspection time"):return false
	var slow:=Runtime.question_visual_transaction("slow",1,0,"request",1000)
	slow.phase="inspecting"
	for i in range(1,4):
		var result:=Runtime.advance_question_visual(slow,1000+i*1600,true,false,false)
		if not check(result==("ready" if i==3 else "waiting") and int(slow.remaining_ms)==3000-i*1000,"Slow question inspection must complete with bounded credit"):return false
	var paused:=Runtime.question_visual_transaction("paused",1,0,"request",1000)
	paused.phase="inspecting"
	if not check(Runtime.advance_question_visual(paused,9000,true,false,true)=="waiting" and paused.remaining_ms==3000,"Paused question inspection consumed a slow frame"):return false
	if not check(Runtime.advance_question_visual(paused,11000,true,true,false)=="waiting" and paused.remaining_ms==3000,"A long reply consumed question inspection"):return false
	var options:=Runtime.presentation_speech_options({"presentation_version":2,"part_beats":[0,0,1],"beats":[{"inspection_ms":1800},{"inspection_ms":900}]},"First sentence. Same beat. Next beat.")
	return check(options.get("part_pause_ms",[])==[0,1800,0] and options.get("presentation_parts",[]).size()==3,"Speech processing pauses do not follow beat boundaries")
