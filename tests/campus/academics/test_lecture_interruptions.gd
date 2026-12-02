extends SceneTree
## Production faculty, speech suspension and coverage with controlled completion
## callbacks. The fixture probes each action independently; native full-class,
## board-animation and event tests supply the rendered/network evidence.
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const ROOM:="ety155_lecture"
const ACTIONS:=["explain","write_board","draw_board","erase_board","check","directed_question","work_example","static_slide"]

class Classes extends Node:
	var classroom_events: Node
	var classes:={}
class School extends Node:
	var phase:="freeplay"
	var activity:={}
class Game extends Node:
	var lecture_classes:=Classes.new()
	var school:=School.new()
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var owned: Dictionary={}
	var publishes:=0
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:publishes+=1
	func _ai_activity(_room: String) -> Dictionary:return owned

var game: Game
var faculty: Faculty
var speech: Node
var anchor: Node3D
var wav:=AudioStreamWAV.new()
var checks:=0
var matrix: Array=[]
var serial:=100

func _initialize() -> void:call_deferred("run")

func run() -> void:
	game=Game.new();game.add_child(game.lecture_classes);game.add_child(game.school)
	faculty=Faculty.new();game.add_child(faculty);faculty.game=game;root.add_child(game)
	anchor=Node3D.new();root.add_child(anchor)
	speech=Speech.new();root.add_child(speech);speech.set_process(false);faculty.speech_player=speech
	wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000
	var pcm:=PackedByteArray();pcm.resize(320000);wav.data=pcm
	for route in ["formal","room"]:
		for action in ACTIONS:
			if not exercise(route,action):return
	if not exercise_hand_hold():return
	if not await exercise_simulation_pause():return
	var report:={"passed":true,"checks":checks,"provider":"No provider; controlled speech completion and two question reservations","scope":"Production faculty/speech/coverage action fixtures; not native full-game or hardware audio","actions":matrix}
	var output:=OS.get_environment("LABVOLT_INTERRUPTION_REPORT")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if not check(file!=null,"Cannot write interruption evidence"):return
		file.store_string(JSON.stringify(report,"\t"));file.close()
	speech.clear_session();speech.queue_free();anchor.queue_free();game.queue_free();await process_frame
	print("LECTURE_INTERRUPTION_MATRIX PASS")
	print(JSON.stringify(report));quit(0)

func exercise(route: String,kind: String) -> bool:
	serial+=10
	var fact:="fact:"+route+":"+kind
	var action:={"type":kind,"executor":kind,"fact":"V = IR. I = 12 / 6 = 2 A.","offset":0,"count":1,"curriculum_fact":true,"expected_fact_id":fact,"delivery_validated":true,"covered_fact_ids":[fact]}
	var state:={"id":"interrupt-"+route+"-"+kind,"phase":"lesson","room":{"id":ROOM},"lecture_segment":1,"lecture_action_serial":4,"lecture_taught_facts":{"previous":{"segment":0,"serial":4}}}
	state.lecture_delivery_pending={"serial":serial,"segment":1,"key":kind,"cancel_revision":speech.cancellation_revision(ROOM),"line":action.fact,"action":action.duplicate(true)}
	var initial_note:=BoardState.prepare_note({},"retained",0,{"type":"write_board","fact":"V = IR"},Time.get_unix_time_from_system()-10.)
	var writing: Dictionary=action.duplicate(true)
	writing.type="erase_board" if kind=="erase_board" else "draw_board" if kind=="draw_board" else "write_board"
	if kind=="draw_board":writing.symbol="resistor"
	state.lecture_board_note=BoardState.prepare_note(initial_note,kind,1,writing,Time.get_unix_time_from_system())
	state.lecture_board_note.duration=20.;state.lecture_board_note.finish_at=Time.get_unix_time_from_system()+15.
	state.lecture_presentation_slide=BoardState.slide_for({"title":"Ohm's law"},{"type":"static_slide","fact":action.fact})
	state.lecture_presentation_slide.segment=1
	game.lecture_classes.classes.clear();game.school.activity={};game.school.phase="freeplay"
	if route=="formal":game.school.activity=state;game.school.phase="lesson"
	else:game.lecture_classes.classes[ROOM]=state
	faculty.owned=state
	var before_action: Dictionary=state.lecture_delivery_pending.duplicate(true)
	var before_objects: Array=state.lecture_board_note.objects.duplicate(true)
	var slide_id:=str(state.lecture_presentation_slide.id)
	var before_coverage: Dictionary=state.lecture_taught_facts.duplicate(true)
	paused=true
	var stayed_paused:=not faculty.lecture_segment_idle(ROOM,state)
	paused=false
	if not check(stayed_paused and state.lecture_delivery_pending==before_action and state.lecture_taught_facts==before_coverage,"Scene pause advanced delivery: "+kind):return false
	if not check(speech.accept(ROOM,"Teacher",serial,"First calculation step.",1,anchor,wav),"Initial speech rejected: "+kind):return false
	if not check(speech.accept(ROOM,"Teacher",serial+1,"The final step checks amperes.",1,anchor,wav),"Pending speech rejected: "+kind):return false
	var original: AudioStreamPlayer3D=speech.active[ROOM].player
	original.seek(1.25)
	if not check(not faculty.lecture_segment_idle(ROOM,state),"Active teaching advanced: "+kind):return false
	if not check(speech.pause_for_interruption(ROOM),"Speech did not suspend: "+kind):return false
	faculty.ai_busy[2]=ROOM;faculty.ai_busy[3]=ROOM
	faculty._sync_board_interruptions()
	if not check(state.lecture_board_note.has("paused_at"),"Board did not pause: "+kind):return false
	var frozen_remaining:=BoardState.remaining(state.lecture_board_note,Time.get_unix_time_from_system())
	if not check(is_equal_approx(BoardState.remaining(state.lecture_board_note,Time.get_unix_time_from_system()+60.),frozen_remaining),"Board consumed interruption time: "+kind):return false
	if not check(not faculty.lecture_segment_idle(ROOM,state) and state.lecture_delivery_pending==before_action and state.lecture_taught_facts==before_coverage,"Question skipped or replaced teaching: "+kind):return false
	if not check(state.lecture_segment==1 and state.lecture_action_serial==4 and state.lecture_board_note.objects==before_objects and str(state.lecture_presentation_slide.id)==slide_id,"Interruption lost action, board or presentation: "+kind):return false
	faculty.ai_busy.erase(2);faculty._sync_board_interruptions()
	if not check(not faculty.lecture_segment_idle(ROOM,state) and state.lecture_board_note.has("paused_at"),"First student's departure resumed over the second question: "+kind):return false
	if not check(speech.accept(ROOM,"Teacher",serial+2,"The unit is amperes.",3,anchor,wav),"Direct answer rejected: "+kind):return false
	if not check(not speech.resume_suspended(ROOM),"Pending direct answer lost priority: "+kind):return false
	faculty.ai_busy.erase(3)
	speech._finished(ROOM,serial+2);faculty._sync_board_interruptions()
	if not check(speech.active.has(ROOM) and speech.active[ROOM].player==original and int(speech.active[ROOM].serial)==serial,"Narration restarted or skipped the suspended clip: "+kind):return false
	if not check(speech.queued.get(ROOM,[]).size()==1 and not state.lecture_board_note.has("paused_at"),"Pending speech or stroke resumption was lost: "+kind):return false
	if not check(state.lecture_delivery_pending==before_action and state.lecture_taught_facts==before_coverage,"Resume granted coverage before presentation: "+kind):return false
	speech._finished(ROOM,serial)
	if not check(not faculty.lecture_segment_idle(ROOM,state),"First sentence skipped queued narration: "+kind):return false
	speech._finished(ROOM,serial+1)
	if not check(not faculty.lecture_segment_idle(ROOM,state),"Narration skipped unfinished visual work: "+kind):return false
	# Controlled clock completion is confined to this fixture. Native board tests
	# measure actual stroke motion and the full network driver never grants it.
	state.lecture_board_note.finish_at=Time.get_unix_time_from_system()-1.
	if state.lecture_presentation_slide.has("finish_at"):state.lecture_presentation_slide.finish_at=Time.get_unix_time_from_system()-1.
	faculty.lecture_segment_idle(ROOM,state)
	var educational:=kind not in ["erase_board","check","directed_question"]
	if not check(state.lecture_action_serial==5 and not state.has("lecture_delivery_pending"),"Resumed action did not finish exactly once: "+kind):return false
	if not check(state.lecture_taught_facts.has(fact)==educational and state.lecture_taught_facts.has("previous"),"Wrong coverage for resumed action: "+kind):return false
	if kind in ["check","directed_question"]:
		if not check(int(state.get("lecture_answer_until",0))>Time.get_ticks_msec() and state.has("lecture_check_prompt"),"Student question lost its bounded answer window: "+kind):return false
		state.lecture_answer_until=Time.get_ticks_msec()-1
	if not check(faculty.lecture_segment_idle(ROOM,state) and state.lecture_action_serial==5,"Second completion duplicated teaching: "+kind):return false
	var stages:=[{"required_fact_ids":["previous"]},{"required_fact_ids":[fact]},{"required_fact_ids":["next"]}]
	Plan.advance_coverage(state,{"dynamic_curriculum":true,"stages":stages})
	if not check(state.lecture_segment==(2 if educational else 1) and not state.lecture_taught_facts.has("next"),"Resumption skipped a required segment: "+kind):return false
	matrix.append({"route":route,"action":kind,"pending_speech_preserved":true,"two_question_hold":true,"board_and_slide_preserved":true,"completion_once":true,"required_fact_credited":educational,"next_fact_untaught":true})
	speech.clear_session();return true

func exercise_hand_hold() -> bool:
	serial+=10
	if not check(speech.accept(ROOM,"Teacher",serial,"Continue the original lesson.",1,anchor,wav),"Hand-hold narration rejected"):return false
	var original: AudioStreamPlayer3D=speech.active[ROOM].player
	speech.set_interruption_hold(ROOM,true)
	if not check(speech.has_suspended(ROOM) and not speech.active.has(ROOM),"Raised hand did not suspend narration"):return false
	if not check(speech.accept(ROOM,"Teacher",serial+1,"Yes, what is your question?",3,anchor,wav),"Acknowledgment rejected"):return false
	speech._finished(ROOM,serial+1)
	if not check(speech.has_suspended(ROOM) and not speech.active.has(ROOM),"Acknowledgment resumed narration before the question"):return false
	if not check(not speech.resume_suspended(ROOM),"Question hold was bypassed"):return false
	if not check(speech.accept(ROOM,"Teacher",serial+2,"Current is charge per second.",3,anchor,wav),"Answer rejected during the hold"):return false
	speech._finished(ROOM,serial+2)
	if not check(speech.has_suspended(ROOM) and not speech.active.has(ROOM),"Answer resumed narration before follow-up window"):return false
	speech.set_interruption_hold(ROOM,false)
	if not check(speech.active.has(ROOM) and speech.active[ROOM].player==original and int(speech.active[ROOM].serial)==serial,"Releasing the question hold did not resume the original narration"):return false
	speech.clear_session()
	return true

func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value

func exercise_simulation_pause() -> bool:
	var channel:="simulation-pause"
	serial+=10
	if not check(speech.accept(channel,"Teacher",serial,"This is the exact phrase to resume.",1,anchor,wav),"Simulation pause fixture rejected speech"):return false
	var original: AudioStreamPlayer3D=speech.active[channel].player
	speech.set_simulation_paused(true)
	var frozen: int=speech._playback_clock_ms()
	if not check(not original.playing and speech.active[channel].has("simulation_position"),"Pause did not stop pending/active audio and save its position"):return false
	if not check(speech.accept(channel,"Teacher",serial+1,"Do not play this while paused.",2,anchor,wav),"Paused incoming speech was lost"):return false
	await create_timer(.04).timeout
	if not check(speech._playback_clock_ms()==frozen and speech.active[channel].player==original,"Paused clock or utterance changed"):return false
	speech.set_simulation_paused(false)
	if not check(not speech.active[channel].has("simulation_position") and speech.active[channel].player==original and speech.queued[channel].size()==1,"Resume lost the original audio or queued result"):return false
	speech.cancel(channel)
	return true
