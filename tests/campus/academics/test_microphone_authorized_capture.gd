extends SceneTree
## Real capture processor, segmenter and router; device PCM/targets are fixtures.
## This verifies sample fidelity and routing, not physical mic/model accuracy.
const Router=preload("res://scripts/campus/voice/npc_voice_router.gd")
const Processor=preload("res://scripts/campus/computers/MicrophoneCaptureProcessor.cs")
const Capture=preload("res://scripts/campus/voice/microphone_capture.gd")
class Preferences extends RefCounted:
	var values:={"microphone_mode":"push_to_talk","npc_interruptions":false,"microphone_echo_mode":"headphones"}
class Session extends RefCounted:
	var roster:={1:{}}
	var online:=false
class Game extends Node:
	var client_preferences:=Preferences.new()
	var session:=Session.new()
class Mic extends Node:
	signal packet_ready(pcm: PackedByteArray,activity: Dictionary)
	var processor=Processor.new()
	var capture_epoch:=1
	var diagnostic:={"frames_received":0,"discarded_frames":0}
	func drain_pending() -> void:pass
	func subscribe(_consumer: String,_enabled: bool) -> void:pass
class Faculty extends Node:
	var recording:=false
	var voice_room:=""
	var voice_student:=""
	var voice_class:=""
	var voice_hint:=Label.new()
	var target:={"id":"mr_bro","name":"Mr Bro","room":"fixture","class_id":"class","student":""}
	var accepted: Array=[]
	func voice_target_valid(_peer: int,value: Dictionary) -> bool:return value.get("id","")==target.id
	func voice_candidates(_peer: int) -> Array:return [target]
	func voice_context_stamp(_peer: int,_room: String,_ambient: bool) -> Dictionary:return {}
	func voice_context_stamp_current(_peer: int,_stamp: Dictionary,_submitted:=false) -> bool:return true
	func attend_voice_target(_peer: int,_target: Dictionary) -> void:pass
	func resume_voice_target(_target: Dictionary,_peer: int=0,_context: Dictionary={}) -> void:pass
	func any_voice_playing() -> bool:return false
	func accept_voice_turn(_peer: int,target_value: Dictionary,wav: PackedByteArray,_context: Dictionary) -> void:accepted.append({"target":target_value,"pcm":wav.slice(44)})
class TestRouter extends Router:
	var authorized:=true
	var pressed:=true
	var in_range:=true
	func _submission_permitted() -> bool:return authorized
	func _permitted() -> bool:return authorized and (pressed or game.client_preferences.values.microphone_mode=="voice_activation")
	func _ptt_pressed() -> bool:return pressed
	func _choose() -> Dictionary:return faculty.target if in_range else {}
	func _show_target() -> void:pass
	func show_listening(_target: Dictionary,_manual:=false,_detected:=false) -> void:pass
	func show_hearing(_target: Dictionary,_message: String,_duration_ms: int=5000,_manual: bool=false,_listening:=false) -> void:pass
	func show_stage(_target: Dictionary,_stage: String,_message: String="",_transcript: String="",_manual: bool=false) -> void:pass
	func clear_hearing() -> void:pass
var checks:=0
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value
func packet(amplitude: float=.0005) -> PackedByteArray:
	var pcm:=PackedByteArray();pcm.resize(640)
	for index in 320:pcm.encode_s16(index*2,roundi(sin(index*TAU*220./16000.)*amplitude*32767.))
	return pcm
func _repeat_pcm(pcm: PackedByteArray,count: int) -> PackedByteArray:
	var result:=PackedByteArray()
	for index in count:result.append_array(pcm)
	return result
func reset_press(router: TestRouter) -> void:
	router.cancel_current();router.ptt_started_for_press=false;router.ptt_limit_reached=false
	router.last_requests[1]=-1000;router.next_search=0;router.submitted.clear()
func run() -> void:
	var game:=Game.new();root.add_child(game)
	var faculty:=Faculty.new();game.add_child(faculty);faculty.add_child(faculty.voice_hint)
	var mic:=Mic.new();game.add_child(mic)
	var router:=TestRouter.new();game.add_child(router);router.set_process(false)
	router.game=game;router.faculty=faculty;router.microphone=mic;router.segmenter.ConfigureNatural()
	var quiet:=packet()
	var low:={"speech":false,"rms":.0003,"peak":.0005}
	for index in 40:router._packet(quiet,low)
	if not check(not router.turn.is_empty(),"Production PTT must start quiet speech without crossing VAD"):return
	# Silent pause and weak final phonemes belong to this same explicit turn.
	var silence:=PackedByteArray();silence.resize(640)
	for index in 100:router._packet(silence,{"speech":false,"rms":0.,"peak":0.})
	for index in 40:router._packet(quiet,low)
	if not check(faculty.accepted.is_empty(),"Holding PTT must not split an utterance at a natural pause"):return
	router._flush_input()
	if not check(faculty.accepted.size()==1 and faculty.accepted[0].pcm.size()==180*640,"PTT release must submit one complete original utterance"):return
	if not check(faculty.accepted[0].pcm.slice(140*640)==_repeat_pcm(quiet,40),"Quiet ending was altered or clipped"):return
	if not check(router.diagnostic.target_kind=="teacher" and router.diagnostic.trimmed_samples==0,"Teacher capture diagnostic missing sample accounting"):return
	reset_press(router)
	faculty.target={"id":"student_1","name":"Student","room":"fixture","class_id":"class","student":"student_1"}
	for index in 20:router._packet(quiet,low)
	router._flush_input()
	if not check(faculty.accepted.size()==2 and router.diagnostic.target_kind=="classmate","Classmate capture must use identical explicit signal handling"):return
	reset_press(router)
	for index in 20:router._packet(quiet,low)
	router.authorized=false;router.cancel_current();router._flush_input()
	if not check(faculty.accepted.size()==2,"Canceled or muted recordings must not be submitted"):return
	router.authorized=true;reset_press(router)
	for index in 20:router._packet(quiet,low)
	faculty.target.id="different_target";router._flush_input()
	if not check(faculty.accepted.size()==2,"Changed targets must not receive the old recording"):return
	reset_press(router)
	for index in 1600:router._packet(quiet,low)
	if not check(faculty.accepted.size()==3 and faculty.accepted[-1].pcm.size()==960000 and router.ptt_limit_reached,"PTT duration must be capped to one thirty-second request"):return
	for index in 150:router._packet(silence,{"speech":false})
	for index in 100:router._packet(quiet,low)
	if not check(faculty.accepted.size()==3,"A held key cannot start another request after the thirty-second cap"):return
	reset_press(router)
	game.client_preferences.values.microphone_mode="voice_activation";router.pressed=false
	# The authorized pre-roll includes quiet onset before strong VAD frames.
	for index in 8:router._packet(quiet,low)
	var loud:=packet(.05)
	for index in 20:router._packet(loud,{"speech":true,"rms":.04,"peak":.05})
	for index in 40:router._packet(quiet,low)
	for index in 35:router._packet(silence,{"speech":false})
	if not check(faculty.accepted.size()==4,"Natural capture should end once after existing silence window"):return
	var natural: PackedByteArray=faculty.accepted[-1].pcm
	if not check(natural.slice(0,8*640)==_repeat_pcm(quiet,8) and natural.slice(28*640,68*640)==_repeat_pcm(quiet,40),"Natural pre-roll or long quiet ending was erased"):return
	if not check(Capture.CAPTURE_BUFFER_SECONDS>10.52 and Capture.CAPTURE_BUFFER_SECONDS<31.,"Capture ring must absorb reported stalls while remaining bounded"):return
	var raw:=mic.processor.Process(mic.processor.ToFrames(quiet),16000.,1.,true)
	if not check(raw.pcm==quiet and not raw.pcm_noise_gate_applied,"Noise gate must never alter transcribed PCM"):return
	game.queue_free();await process_frame
	print("MICROPHONE_AUTHORIZED_CAPTURE PASS checks=",checks," quiet_ptt=true complete_natural_tail=true cap=30 teacher_and_classmate=true fixture_pcm_only=true")
	quit(0)
