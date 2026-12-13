extends SceneTree
## Production Faculty/Visuals/Speech integration with real native PCM playback.
## Delayed readiness, a missing middle part, interrupted playback and exact tails.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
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
	var anchor: Node3D
	var publications: Array=[]
	var events: Array=[]
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _lecture_host_state(_room: String) -> Dictionary:return owned
	func _ai_activity(_room: String) -> Dictionary:return owned
	func _publish_lecture_display(_room: String,state: Dictionary) -> void:publications.append(Visuals.presentation_state(state,false))
	func _debug_event(_room: String,kind: String,data: Dictionary) -> void:events.append({"kind":kind,"data":data.duplicate(true)})
	func _hand_hold_active(_room: String) -> bool:return false
	func _prefetch_lesson_content(_room: String,_state: Dictionary,_board: Dictionary,_action: Dictionary,_teacher: String) -> void:pass
	func _perform_presentation_teacher_action(_room: String,_state: Dictionary,_slide: Dictionary,_beat: Dictionary,_index: int) -> void:pass
	func _finish_lesson_cue(room: String,_activity: Dictionary,state: Dictionary,_key: String,_board: Dictionary,_formal: bool,text: String,_point: Vector3) -> int:
		var serial:=_next_speech(room)
		var options:=Runtime.presentation_speech_options(state.lecture_presentation_slide,text)
		options.expect_audio=true;options.character_id="mr_bro";options.conversation_id=state.id
		return serial if speech_player.accept(room,"Mr Bro",serial,text,2,anchor,null,1.,options) else 0

var game: Game
var faculty: Faculty
var speech: Node
var state: Dictionary={}
var failures: Array[String]=[]
var poll_clock:=0.
var events: Array=[]

func _initialize() -> void:run.call_deferred()
func check(ok: bool,message: String) -> void:
	if not ok:failures.append(message);push_error(message)
func _process(delta: float) -> bool:
	if not is_instance_valid(faculty) or state.is_empty():return false
	poll_clock+=delta
	if poll_clock>=.2:
		faculty.sync_presentation_speech(ROOM,state)
		Visuals.advance(state,game.lecture_classes._now(),speech.has_suspended(ROOM),true)
		poll_clock=0.
	return false

func wait_ms(duration: int) -> void:
	var deadline:=Time.get_ticks_msec()+duration
	while Time.get_ticks_msec()<deadline:await process_frame

func run() -> void:
	create_timer(15.).timeout.connect(func():push_error("PREPARED_PRESENTATION_AUDIO_CLOCK timeout");quit(1))
	var scene:={"version":1,"title":"Follow the measured time","duration":4.,"parameters":{"gain":[1.,.5,2.]},"objects":[{"id":"ball","type":"circle","x":120.,"y":240.,"radius":32.,"fill":"46dfc1","bindings":{"x":"120+50*t*gain"}},{"id":"clock","type":"value","x":660.,"y":240.,"unit":"s","bindings":{"value":"elapsed"}}],"measurements":[{"id":"elapsed","type":"elapsed","start":0.,"end":4.,"unit":"s"}]}
	var words:=["Watch the charge move while I explain.","Now compare the faster charge movement.","The same clock measures both examples."]
	var beats: Array=[]
	for index in words.size():beats.append({"id":"step%d"%index,"narration":words[index],"stage":0,"focus_ids":["demo.ball","demo.clock"],"reveal_ids":["demo"],"animation_commands":[{"target":"demo","command":{"op":"play"}}]})
	var slide:=Slide.compile({"title":"A measured demonstration","layout":"auto","elements":[{"id":"demo","kind":"animation","scene":scene,"persistent":true}],"beats":beats},0)
	check(slide.get("ok",false),"The integration fixture must use the real validated declarative scene and beat compiler: "+str(slide.get("errors",[])))
	if not slide.get("ok",false):quit(1);return
	slide.id="audible-clock";slide.segment=0;slide.prepared_direct=true
	game=Game.new();game.add_child(game.school);game.add_child(game.lecture_classes);root.add_child(game)
	faculty=Faculty.new();faculty.game=game;game.add_child(faculty)
	var actor:=Node3D.new();root.add_child(actor);faculty.anchor=actor
	speech=Player.new();root.add_child(speech);faculty.speech_player=speech
	speech.utterance_lifecycle.connect(faculty._record_speech_lifecycle)
	speech.utterance_lifecycle.connect(func(_channel,_serial,stage,details):events.append({"stage":stage,"details":details.duplicate(true)}))
	state={"id":"prepared-audio-clock","teacher":"mr_bro","phase":"lesson","course":"ELM253","lecture_segment":0,"presentation_beats_seen":{}}
	faculty.owned=state;game.school.activity=state
	check(Visuals.prepare_presentation(state,slide,game.lecture_classes._now()),"The production presentation players must initialize.")
	var action:={"type":"explain","automatic_slide":true,"visual_required":true,"visual_started":true,"curriculum_fact":true,"expected_fact_id":"clock","delivery_validated":true,"covered_fact_ids":["clock"]}
	faculty._complete_lesson_presentation(ROOM,state,state,"audio-clock",{"index":0},true,slide.narration,Vector3.INF,action,{"source":"fixture"},false,"","static_slide",{})
	var serial:=int(state.lecture_delivery_pending.serial)
	await wait_ms(230)
	check(state.presentation_beats_seen.is_empty() and is_zero_approx(state.presentation_playbacks.demo.clock),"A queued TTS request cannot start a visual cue or its simulation.")
	var clip:=AudioStreamWAV.new();clip.format=AudioStreamWAV.FORMAT_16_BITS;clip.mix_rate=24000
	var pcm:=PackedByteArray();pcm.resize(12000);pcm.fill(16);clip.data=pcm
	check(speech.deliver_segment(ROOM,serial,clip,0,3,words[0]),"A verified native clip is accepted.")
	check(state.presentation_beats_seen.is_empty(),"Scheduling a clip still cannot fire its cue before actual playback.")
	check(is_zero_approx(speech.playback_state(ROOM,serial).part_seconds),"The global mixer timer cannot move a newly scheduled clip before its first mixed sample.")
	while not state.presentation_beats_seen.has(0):await process_frame
	await wait_ms(55)
	check(speech.pause_for_interruption(ROOM),"The middle of the sentence can be interrupted.")
	var frozen: float=state.presentation_playbacks.demo.clock
	var heard: float=speech.playback_state(ROOM,serial).part_seconds
	check(absf(frozen-heard)<.025,"The pause event captures already audible samples between polling ticks.")
	await wait_ms(250)
	check(is_equal_approx(state.presentation_playbacks.demo.clock,frozen),"Question time cannot advance the original demonstration.")
	check(not Visuals.presentation_state(state,false).demo.playing,"A paused authoritative checkpoint freezes client extrapolation.")
	check(speech.resume_suspended(ROOM),"The exact original audio part resumes.")
	while speech.playback_state(ROOM,serial).get("part_index",-1)!=1:await process_frame
	check(absf(state.presentation_playbacks.demo.clock-.25)<.000001,"Native completion must preserve the final fraction of the first audio part.")
	check(not Visuals.presentation_state(state,false).demo.playing,"The missing next clip freezes client extrapolation immediately at the part boundary.")
	await wait_ms(210)
	check(absf(state.presentation_playbacks.demo.clock-.25)<.000001 and not state.presentation_beats_seen.has(1),"A TTS starvation interval neither moves the simulation nor reveals the next beat.")
	speech.deliver_segment(ROOM,serial,clip,1,3,words[1]);speech.deliver_segment(ROOM,serial,clip,2,3,words[2])
	while speech.has_utterance(ROOM,serial):await process_frame
	check(state.presentation_beats_seen.size()==3,"All three audio-bound beats must run exactly once.")
	check(absf(state.presentation_playbacks.demo.clock-.75)<.000001,"Simulation time equals the three actual clip durations, including every final sample.")
	check(absf(float(state.presentation_playbacks.demo.measurements.elapsed)-.75)<.000001,"The displayed stopwatch uses that same measured animation state.")
	check(not Visuals.presentation_state(state,false).demo.playing,"A completed narration no longer extrapolates on multiplayer clients.")
	var report:={"passed":failures.is_empty(),"source":"actual Godot PCM and Faculty/Visuals lifecycle with deterministic scene, no live AI/TTS","audio_seconds":.75,"animation_seconds":state.presentation_playbacks.demo.clock,"events":events,"publications":faculty.publications}
	var output:=OS.get_environment("LABVOLT_PRESENTATION_AUDIO_TRACE")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	speech.clear_session();speech.queue_free();actor.queue_free();game.queue_free();state={}
	await process_frame;await create_timer(.12).timeout
	print("PREPARED_PRESENTATION_AUDIO_CLOCK ","PASS" if failures.is_empty() else "FAIL"," audio=0.75s animation=",report.animation_seconds," actual native playback, starvation, interruption and final boundaries")
	quit(0 if failures.is_empty() else 1)
