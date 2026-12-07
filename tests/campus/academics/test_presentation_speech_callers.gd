extends SceneTree
## Production Faculty entry points, real local voice profile and Synth/player.
## The provider returns deterministic PCM; no installed voice or live API call.
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const LocalProfiles=preload("res://scripts/campus/academics/kokoro_voice_profiles.gd")
const ROOM:="elm253_lecture"

class Provider extends Node:
	var tts_model:=LocalProfiles.MODEL
	var calls: Array=[]
	func configured() -> bool:return true
	func speak(text: String,_draft: Dictionary,_voice: Variant,delivery: Dictionary) -> Dictionary:
		calls.append({"text":text,"lecture_parts":delivery.get("lecture_parts",false),"early_stream":delivery.get("early_stream",false),"parts":delivery.get("presentation_parts",[]).duplicate(),"priority":delivery.local_priority})
		await get_tree().process_frame
		var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=24000
		var pcm:=PackedByteArray();pcm.resize(4800);pcm.fill(16);wav.data=pcm
		return {"ok":true,"stream":wav}
	func cancel_speech_request(_id: String) -> void:pass

class Registry extends RefCounted:
	func locate(_point: Vector3) -> String:return ROOM
class Campus extends Node:
	var registry:=Registry.new()
class Preferences extends Node:
	var values:={"teacher_speech":true,"teacher_subtitles":true}
class Game extends Node3D:
	var player:=Node3D.new()
	var actor:=Node3D.new()
	var campus:=Campus.new()
	var client_preferences:=Preferences.new()
	var host_openai:=Provider.new()
	func _init() -> void:
		for node in [player,actor,campus,client_preferences,host_openai]:add_child(node)
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var owned: Dictionary={}
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _ai_activity(_room: String) -> Dictionary:return owned
	func _lecture_host_state(_room: String) -> Dictionary:return owned
	func _model_for_room(_room: String,_id: String) -> Node3D:return game.actor
	func _uses_class_voice() -> bool:return true
	func _speech_model() -> String:return LocalProfiles.MODEL
	func lesson_question_active(_room: String) -> bool:return true
	func _voice_recipients(_room: String) -> Array[int]:return []
	func _set_attention(_room: String,_id: String,_point: Vector3) -> void:pass
	func _character_gesture(key: String,_model: Node3D,_mood: String,_raised: bool,_gesture := "",_point := Vector3.INF) -> void:reaction_pose[key]={}
	func _lesson_caption_fallback(_room: String,_priority: int,_local_room: String) -> bool:return false
	func _character_audio_ready(_room: String,_serial: int) -> void:pass
	func _new_speech_route(_channel: String,_serial: int,_room: String,_actor: String,_peers: Array,_anchor: Node3D,_class_id: String="",_private_peer: int=0,_max_range: float=0.) -> Dictionary:return {"peers":[]}

var failures: Array[String]=[]
var checks:=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error(message)

func run() -> void:
	create_timer(12.).timeout.connect(func():push_error("PRESENTATION_SPEECH_CALLERS timeout");quit(1))
	var words:=["Charge moves through the declared path. Observe the count at one fixed marker.","Current compares charge with elapsed time. Use the same interval for a fair comparison."]
	var text:=" ".join(words)
	var scene:={"version":1,"title":"Question caller fixture","duration":2.,"objects":[{"id":"marker","type":"circle","x":120.,"y":220.,"radius":25.,"fill":"46dfc1","bindings":{"x":"120+80*t"}}]}
	var document:=Slide.compile({"title":"A supplementary explanation","layout":"auto","prepared_direct":true,"elements":[{"id":"demo","kind":"animation","scene":scene,"persistent":true}],"beats":[{"id":"observe","narration":words[0],"reveal_ids":["demo"],"focus_ids":["demo.marker"],"animation_commands":[{"target":"demo","command":{"op":"play"}}]},{"id":"compare","narration":words[1],"focus_ids":["demo.marker"],"inspection_ms":0}]},0)
	check(document.get("ok",false),"The caller fixture passes the real presentation compiler: "+str(document.get("errors",[])))
	if not document.get("ok",false):quit(1);return
	var game:=Game.new();root.add_child(game)
	var faculty:=Faculty.new();faculty.game=game;game.add_child(faculty)
	var speech:=Speech.new();game.add_child(speech);faculty.speech_player=speech
	var synth:=Synth.new();game.add_child(synth);faculty.speech_synth=synth;synth.configure_provider(game.host_openai)
	faculty.owned={"id":"supplement-caller","phase":"lesson","lecture_presentation_slide":document,"question_visual_transaction":{"mode":"presentation"}}
	var audible: Array=[]
	speech.utterance_lifecycle.connect(func(_channel,_serial,stage,details):
		if stage=="part_audible":audible.append({"index":details.index,"text":details.spoken_text}))
	synth.segment_completed.connect(func(channel,serial,_key,stream,status,index,total,part):check(status=="ok" and speech.deliver_segment(channel,serial,stream,index,total,part),"Each caller-requested part reaches its exact native playback slot."))
	faculty._show_reaction(ROOM,"mr_bro",text,Vector3.ZERO,1,3)
	var expected: Array=document.presentation_parts
	check(expected.size()==4,"Two narrated beats preserve four ordered visual sentence cues.")
	check(speech.has_pending(ROOM,1),"The production supplementary caller queues audio while the question hold is active.")
	if not speech.has_pending(ROOM,1):game.queue_free();quit(1);return
	check(speech.awaiting[ROOM].items[1].options.presentation_parts==expected,"_show_reaction gives the player the compiler's exact presentation partition.")
	check(synth.cloud_pending.size()==1 and synth.cloud_pending[0].parts==[text] and synth.cloud_pending[0].visual_parts==expected,"The actual Synth job groups exact narration while preserving the caller's separate visual cue contract.")
	check(synth.cloud_pending[0].delivery.lecture_parts and not synth.cloud_pending[0].delivery.early_stream,"Question-active priority3 narration still uses verified parts and cannot start unsegmented PCM.")
	check(faculty.speech_routes[ROOM+"|1"].audio_delivery.presentation_parts==expected,"The reliable guest payload retains the same supplementary parts.")
	var delivery: Dictionary=synth.cloud_pending[0].delivery
	var altered:=delivery.duplicate(true);altered.presentation_parts=[text]
	check(faculty._provider_speech_key("mr_bro",text,delivery)!=faculty._provider_speech_key("mr_bro",text,altered),"Different valid cue partitions cannot collide in the provider cache key.")
	while speech.has_utterance(ROOM,1):await process_frame
	check(game.host_openai.calls.map(func(call):return call.text)==[text],"The provider renders one natural utterance containing every caller-owned word in order.")
	check(game.host_openai.calls.all(func(call):return call.lecture_parts and not call.early_stream and call.parts==expected),"Every controlled provider invocation preserves the presentation contract.")
	check(audible.map(func(event):return event.index)==[0,1,2,3] and audible.map(func(event):return event.text)==expected,"Actual native PCM starts produce all four ordered audible cues.")
	check(speech.presentation_result(ROOM,1).audio and is_equal_approx(speech.presentation_result(ROOM,1).audio_playback_ms,100.),"The caller credits the exact 100 ms single-utterance PCM duration once across all four cues.")
	var output:=OS.get_environment("LABVOLT_PRESENTATION_CALLER_TRACE")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"scope":"Production Faculty caller and real Synth/player, deterministic PCM provider, no live service or physical speaker claim","provider_calls":game.host_openai.calls,"audible":audible,"result":speech.presentation_result(ROOM,1)},"\t"));file.close()
	speech.clear_session();synth.clear_session();game.queue_free();await process_frame
	print("PRESENTATION_SPEECH_CALLERS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," priority3 question hold, exact continuous provider input, visual cues, cache identity and native PCM")
	quit(0 if failures.is_empty() else 1)
