extends SceneTree
## Real question transaction, generated-slide validation and native PCM clocks.
## No remote provider, microphone, physical teacher movement or live-AI claim.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const Board=preload("res://scripts/campus/academics/lesson_board_state.gd")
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
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var owned: Dictionary={}
	var anchor: Node3D
	var events: Array=[]
	var publications: Array=[]
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _lecture_host_state(_room: String) -> Dictionary:return owned
	func _ai_activity(_room: String) -> Dictionary:return owned
	func _publish_lecture_display(_room: String,state: Dictionary) -> void:publications.append({"id":state.get("lecture_presentation_slide",{}).get("id",""),"animations":Visuals.presentation_state(state,false)})
	func _debug_event(_room: String,kind: String,data: Dictionary) -> void:events.append({"kind":kind,"data":data.duplicate(true)})
	func _hand_hold_active(_room: String) -> bool:return false
	func _question_visual_visible(_room: String,_state: Dictionary) -> bool:return true
	func _lecture_recording_pending(_room: String) -> bool:return false
	func _voice_recipients(_room: String) -> Array[int]:return []
	func _set_hand_hold(room: String,held: bool) -> void:speech_player.set_interruption_hold(room,held or owned.has("question_visual_transaction"))
	func resume_voice_channel(channel: String,_room: String) -> void:
		if not owned.has("question_visual_transaction"):speech_player.resume_suspended(channel)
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
var events: Array=[]
var poll_clock:=0.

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
func clip(duration: float) -> AudioStreamWAV:
	var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=24000
	var pcm:=PackedByteArray();pcm.resize(roundi(duration*48000.));pcm.fill(16);wav.data=pcm
	return wav
func spec(title: String,words: Array,gain: float) -> Dictionary:
	var scene:={"version":1,"title":title,"duration":4.,"parameters":{"gain":[gain,.5,6.]},"objects":[{"id":"dot","type":"circle","x":120.,"y":240.,"radius":32.,"fill":"46dfc1","bindings":{"x":"120+40*t*gain"}},{"id":"clock","type":"value","x":660.,"y":240.,"unit":"s","bindings":{"value":"elapsed"}}],"measurements":[{"id":"elapsed","type":"elapsed","start":0.,"end":4.,"unit":"s"}]}
	return {"title":title,"layout":"auto","elements":[{"id":"demo","kind":"animation","scene":scene,"persistent":true}],"beats":[{"id":"observe","narration":words[0],"stage":0,"reveal_ids":["demo"],"focus_ids":["demo.dot"],"animation_commands":[{"target":"demo","command":{"op":"play"}}]},{"id":"compare","narration":words[1],"stage":0,"focus_ids":["demo.clock"],"animation_commands":[{"target":"demo","command":{"op":"parameter","id":"gain","value":gain+1.}}]}]}
func start_answer(transaction: Dictionary,words: Array,gain: float) -> int:
	var accepted:=Visuals.apply(state,{"op":"present","slide":spec("An additional explanation",words,gain),"narration":" ".join(words)},game.lecture_classes._now(),true)
	check(accepted,"A new supplementary composition must pass the production presentation validator.")
	if not accepted:return 0
	transaction.mode="presentation";transaction.phase="narrating";transaction.started_ms=Time.get_ticks_msec();transaction.sample_ms=Time.get_ticks_msec()
	var serial:=faculty._next_speech(ROOM)
	var options:=Runtime.presentation_speech_options(state.lecture_presentation_slide," ".join(words))
	options.expect_audio=true;options.character_id="mr_bro";options.conversation_id=state.id
	check(speech.accept(ROOM,"Mr Bro",serial," ".join(words),3,faculty.anchor,null,1.,options),"The answer takes its own speech slot while the original remains suspended.")
	transaction.reply_serials.append(serial)
	faculty.sync_presentation_speech(ROOM,state)
	check(state.presentation_beats_seen.is_empty() and state.lecture_presentation_slide.beat_index==-1,"The fresh answer inherits no delivered beats from the original presentation.")
	return serial
func complete_answer(transaction: Dictionary,serial: int,words: Array) -> void:
	var wav:=clip(.2)
	check(speech.deliver_segment(ROOM,serial,wav,0,2,words[0]) and speech.deliver_segment(ROOM,serial,wav,1,2,words[1]),"Both answer clips are delivered to their original sentence slots.")
	while speech.has_utterance(ROOM,serial):await process_frame
	faculty._advance_question_visual(ROOM,state)
	check(transaction.phase=="inspecting" and state.presentation_beats_seen.size()==2,"The supplement completes only after both actual audio-bound visual beats.")
	check(absf(state.presentation_playbacks.demo.clock-.4)<.000001,"The supplementary simulation advances by its exact two clip durations.")
	transaction.sample_ms=Time.get_ticks_msec()-1000
	faculty._advance_question_visual(ROOM,state)
	check(not state.has("question_visual_transaction"),"Completed visible answer inspection restores the original presentation.")

func run() -> void:
	create_timer(15.).timeout.connect(func():push_error("QUESTION_PRESENTATION_AUDIO_CLOCK timeout");quit(1))
	var original_words:=["Follow the original current through this wire.","Now compare the current with its measured time."]
	var original:=Slide.build({"generated_presentation":true,"presentation_session_id":"question-clock-session","trusted_facts":[]},{"slide":spec("The original current",original_words,1.),"narration":" ".join(original_words),"concept_ids":[]})
	check(original.get("ok",false),"The original fixture must pass the production generated-slide compiler: "+str(original.get("errors",[])))
	if not original.get("ok",false):quit(1);return
	original.id="original-lecture";original.segment=0
	game=Game.new();game.add_child(game.school);game.add_child(game.lecture_classes);root.add_child(game)
	faculty=Faculty.new();faculty.game=game;game.add_child(faculty)
	var actor:=Node3D.new();root.add_child(actor);faculty.anchor=actor
	speech=Speech.new();root.add_child(speech);faculty.speech_player=speech
	speech.utterance_lifecycle.connect(faculty._record_speech_lifecycle)
	speech.utterance_lifecycle.connect(func(_channel,serial,stage,details):events.append({"serial":serial,"stage":stage,"details":details.duplicate(true)}))
	state={"id":"question-clock-class","teacher":"mr_bro","phase":"lesson","course":"ELM253","_lecture_generation":1,"lecture_segment":0,"lecture_action_serial":7,"lecture_taught_facts":{"retained":true}}
	state.lecture_board_note=Board.prepare_note({},"existing-annotation",0,{"board_command":{"op":"draw","id":"prior","text":"I = V / R"}},game.lecture_classes._now()-20.)
	var annotation: Dictionary=state.lecture_board_note.duplicate(true)
	faculty.owned=state;game.school.activity=state
	check(Visuals.prepare_presentation(state,original,game.lecture_classes._now()),"The original embedded simulation initializes.")
	var action:={"type":"explain","automatic_slide":true,"visual_required":true,"visual_started":true,"curriculum_fact":true,"expected_fact_id":"current","delivery_validated":true,"covered_fact_ids":["current"]}
	faculty._complete_lesson_presentation(ROOM,state,state,"question-clock",{"index":0},true,original.narration,Vector3.INF,action,{"source":"fixture"},false,"","static_slide",{})
	var original_serial:=int(state.lecture_delivery_pending.serial)
	check(speech.deliver_segment(ROOM,original_serial,clip(.8),0,2,original_words[0]),"The first original clip starts.")
	while not state.presentation_beats_seen.has(0):await process_frame
	await wait_ms(65)
	var original_player: Node=speech.active[ROOM].player
	var transaction: Dictionary=faculty._begin_question_visual(ROOM,state,"complete-question",0)
	var frozen: float=speech.playback_state(ROOM,original_serial).part_seconds
	check(speech.has_suspended(ROOM) and not speech.active.has(ROOM),"Production question acceptance suspends the original mid-sentence.")
	check(absf(float(transaction.presentation.animations.demo.time)-frozen)<.000001,"The question checkpoint includes every audible sample since the previous presentation poll.")
	var saved: Dictionary=transaction.presentation.duplicate(true)
	var words:=["Let us use a different moving object to explain the current.","Its own measured time makes the comparison clear."]
	var serial:=start_answer(transaction,words,3.)
	if serial==0:quit(1);return
	await wait_ms(80)
	check(is_equal_approx(speech.playback_state(ROOM,original_serial).part_seconds,frozen) and state.presentation_beats_seen.is_empty(),"Generating the answer moves neither the original nor the fresh unanswered scene.")
	await complete_answer(transaction,serial,words)
	check(state.lecture_presentation_slide.id=="original-lecture" and speech.active.get(ROOM,{}).get("player")==original_player,"The exact original slide and audio player resume after the first supplement.")
	check(absf(state.presentation_playbacks.demo.clock-frozen)<.000001 and state.presentation_beats_seen==saved.presentation_beats_seen and state.presentation_playbacks.demo.scene.parameters==saved.animations.demo.scene.parameters,"Restoration preserves the original clock, parameters and delivered-beat set.")
	await wait_ms(65)
	var nested: Dictionary=faculty._begin_question_visual(ROOM,state,"obsolete-answer",0)
	var nested_saved: Dictionary=nested.presentation.duplicate(true)
	var obsolete_words:=["This explanation will be replaced by the follow-up.","Its unused second sentence must never play."]
	var obsolete:=start_answer(nested,obsolete_words,2.)
	if obsolete==0:quit(1);return
	speech.deliver_segment(ROOM,obsolete,clip(.4),0,2,obsolete_words[0])
	while not state.presentation_beats_seen.has(0):await process_frame
	await wait_ms(45)
	var replacement: Dictionary=faculty._begin_question_visual(ROOM,state,"replacement-answer",0)
	check(is_same(replacement,nested) and replacement.presentation==nested_saved,"A nested follow-up retains the original lecture checkpoint, not the temporary answer.")
	check(replacement.request_id=="replacement-answer" and speech.was_cancelled(ROOM,obsolete) and not speech.has_utterance(ROOM,obsolete),"The new request owns the transaction and cancels its obsolete answer.")
	check(speech.suspended.get(ROOM,[]).size()==1,"Obsolete answers cannot accumulate above the original suspended lecture.")
	check(not speech.deliver_segment(ROOM,obsolete,clip(.2),1,2,obsolete_words[1]),"Late audio from the superseded answer cannot resurrect it.")
	var replacement_words:=["Instead compare a faster moving charge in the same wire.","The new clock makes this alternate explanation explicit."]
	var replacement_serial:=start_answer(replacement,replacement_words,4.)
	if replacement_serial==0:quit(1);return
	await complete_answer(replacement,replacement_serial,replacement_words)
	check(state.lecture_presentation_slide.id=="original-lecture" and absf(state.presentation_playbacks.demo.clock-float(nested_saved.animations.demo.time))<.000001,"The nested follow-up also restores the exact original mid-beat clock.")
	check(state.lecture_board_note.id==annotation.id and state.lecture_board_note.objects==annotation.objects,"Independent teacher annotations survive both supplementary presentations.")
	check(state.lecture_action_serial==7 and state.lecture_taught_facts=={"retained":true},"Answers never mark the interrupted original curriculum fact as taught.")
	check(state.lecture_question_visuals.size()==2 and state.lecture_question_visuals.all(func(entry):return entry.completed),"Only the two complete supplementary explanations earn completed presentation records.")
	speech.deliver_segment(ROOM,original_serial,clip(.2),1,2,original_words[1])
	while speech.has_utterance(ROOM,original_serial):await process_frame
	check(absf(state.presentation_playbacks.demo.clock-1.)<.000001 and state.presentation_beats_seen.size()==2,"After both questions, the original still finishes at exactly its own one-second audio duration.")
	var report:={"passed":failures.is_empty(),"source":"real Faculty question transactions, validated generated-scene schema and native PCM; no live AI provider","original_audio_seconds":1.,"original_animation_seconds":state.presentation_playbacks.demo.clock,"events":events,"question_events":faculty.events,"publications":faculty.publications}
	var output:=OS.get_environment("LABVOLT_QUESTION_AUDIO_TRACE")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	speech.clear_session();speech.queue_free();actor.queue_free();game.queue_free();state={}
	await process_frame;await create_timer(.12).timeout
	print("QUESTION_PRESENTATION_AUDIO_CLOCK ","PASS" if failures.is_empty() else "FAIL"," original=1.0s animation=",report.original_animation_seconds," real PCM, two supplements, nested cancellation and exact restore")
	quit(0 if failures.is_empty() else 1)
