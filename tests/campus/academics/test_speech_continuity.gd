extends SceneTree
## Production synthesis scheduling, cue transport and spatial PCM playback with
## authored sine-tone audio. No live speech or voice-quality claim is made.
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Continuity=preload("res://scripts/campus/academics/speech_continuity.gd")
const Transfer=preload("res://scripts/campus/voice/speech_audio_transfer.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const PARTS:=["First the wheel turns.","Then its attached axle turns.","Both finish their turn together."]
const SECONDS:=1.2
class Provider extends Node:
	var requests: Array=[]
	func configured() -> bool:return true
	func speak(text: String,_draft: Dictionary,_voice: Variant,delivery: Dictionary) -> Dictionary:
		requests.append({"text":text,"delivery":delivery.duplicate()})
		await get_tree().process_frame
		var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000
		var data:=PackedByteArray();data.resize(38400)
		for index in 19200:data.encode_s16(index*2,roundi(sin(float(index)*TAU*220./16000.)*1200.))
		wav.data=data
		return {"ok":true,"stream":wav,"transcript_verified":true}
	func cancel_speech_request(_id: String) -> void:pass

var failures: Array[String]=[]
var checks:=0
var combined: AudioStreamWAV
var pieces: Dictionary={}
var lifecycle: Array=[]
var native_ids: Array=[]
var player: Node
var actor: Node3D

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)
func until(predicate: Callable,seconds:=6.) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.)
	while not predicate.call() and Time.get_ticks_msec()<deadline:await process_frame
	return bool(predicate.call())

func run() -> void:
	create_timer(35.).timeout.connect(func():push_error("Speech continuity timed out");quit(1))
	actor=Node3D.new();root.add_child(actor)
	var camera:=Camera3D.new();actor.add_child(camera);camera.current=true
	player=Player.new();root.add_child(player)
	player.utterance_lifecycle.connect(func(channel,serial,event,details):
		lifecycle.append({"channel":channel,"serial":serial,"event":event,"details":details.duplicate(true)})
		if event=="part_started" and player.active.has(channel):native_ids.append(player.active[channel].player.get_instance_id()))
	var provider:=Provider.new();root.add_child(provider)
	var synth:=Synth.new();root.add_child(synth);synth.configure_provider(provider)
	synth.segment_completed.connect(func(channel,serial,_key,stream,status,index,total,text):
		check(status=="ok" and stream!=null,"Every visual cue receives valid PCM from the continuous utterance")
		if stream==null:return
		pieces[index]={"stream":stream,"text":text}
		check(player.deliver_segment(channel,serial,stream,index,total,text),"Existing cue receiver accepts continuous-group evidence"))
	synth.completed.connect(func(_room,_serial,_key,stream,status):
		check(status=="ok" and stream!=null,"Continuous synthesis retains a replayable assembled waveform")
		combined=stream)
	var narration:=" ".join(PARTS)
	var options:={"presentation_parts":PARTS.duplicate(),"part_pause_ms":[0,0,0],"continuous_narration":true,"expect_audio":true}
	check(player.accept("continuous","Teacher",1,narration,2,actor,null,1.,options),"Prepared classroom narration starts awaiting audio")
	check(synth.request("continuous",1,"teacher",narration,"continuous-test",2,options)=="queued","Production scheduler accepts separate visual and utterance contracts")
	check(await until(func():return player.active.has("continuous")),"Complete grouped PCM starts actual native spatial playback")
	check(provider.requests.size()==1 and provider.requests[0].text==narration,"Three classroom visual cues require one provider utterance containing exact text")
	check(player.active.continuous.player.stream.get_length()==SECONDS,"Native audio source is the entire continuous utterance")
	check(await until(func():return float(player.playback_state("continuous",1).get("part_seconds",0.))>.08),"Classroom cues sample the actual mixed audio clock")
	check(player.pause_for_interruption("continuous"),"Question interruption pauses a continuous utterance")
	var frozen: Dictionary=player.playback_state("continuous",1)
	await create_timer(.12).timeout
	check(player.playback_state("continuous",1).get("paused",false) and is_equal_approx(float(player.playback_state("continuous",1).part_seconds),float(frozen.part_seconds)),"Interrupted cue and audio position remain fixed")
	check(player.resume_suspended("continuous"),"Continuous narration resumes after the question")
	check(await until(func():return not player.has_utterance("continuous",1)),"Every cue completes through the native player")
	var result: Dictionary=player.presentation_result("continuous",1)
	check(result.get("presented",false) and result.get("audio",false) and absf(float(result.get("audio_playback_ms",0.))-1200.)<.1,"Classroom credits exactly the source PCM duration once")
	var starts:=lifecycle.filter(func(row):return row.serial==1 and row.event=="part_started")
	check(starts.map(func(row):return int(row.details.index))==[0,1,2],"Existing classroom beat events preserve every visual cue in order")
	check(native_ids.size()==3 and native_ids.all(func(id):return id==native_ids[0]),"Interior classroom cue transitions reuse one native audio player")
	check(Player.stream_matches_parts(combined,PARTS,narration),"Cached continuous waveform preserves the exact visual cue contract")
	var cached:=Player._cached_segments(combined,narration)
	check(cached.size()==3 and Continuity.source(cached[0].stream)==Continuity.source(cached[2].stream),"Replay reconstructs a shared source instead of three independent clips")

	# Simulate reliable transport in a different arrival order, with all private
	# resource references removed. Guests reassemble only a complete valid group.
	var receiver:=Transfer.new()
	var received: Dictionary={}
	for index in [2,0,1]:
		var piece: AudioStreamWAV=pieces[index].stream
		var metadata:={"sha256":Transfer.digest(piece.data),"segment_index":index,"segment_total":3,"segment_text":PARTS[index],"continuity":piece.get_meta(Continuity.META)}
		var response: Dictionary={}
		for offset in range(0,piece.data.size(),Transfer.CHUNK_BYTES):response=receiver.push("guest",1,piece.data.size(),offset,piece.mix_rate,piece.stereo,piece.data.slice(offset,offset+Transfer.CHUNK_BYTES),metadata)
		check(response.get("complete",false),"Bounded existing transport preserves continuous audio metadata")
		if response.get("complete",false):received[index]={"stream":response.stream,"text":PARTS[index]}
		if index!=1:check(not Continuity.prepare_group(received,index,3),"An incomplete group cannot start and underrun midway")
	check(Continuity.prepare_group(received,0,3) and Continuity.source(received[0].stream).data==combined.data,"Guest reconstructed PCM is byte-identical to the actual provider utterance")
	var bad: Dictionary=pieces[0].stream.get_meta(Continuity.META).duplicate(true)
	bad.byte_sizes[0]+=2
	check(not Continuity.group_valid(bad,0,3,pieces[0].stream.data.size(),2),"Changed cue boundaries cannot bypass audio envelope validation")

	# A render/game-thread stall must consume all skipped cue events without
	# replaying speech, over-crediting wall time or leaving the final cue stuck.
	lifecycle.clear();native_ids.clear()
	check(player.accept("stalled-continuous","Teacher",1,narration,2,actor,combined,1.,options),"Continuous cache supports fresh-instance style playback")
	await create_timer(.06).timeout
	OS.delay_msec(1500)
	for frame in 5:await process_frame
	var stalled: Dictionary=player.presentation_result("stalled-continuous",1)
	check(stalled.get("presented",false) and absf(float(stalled.get("audio_playback_ms",0.))-1200.)<.1,"A stalled frame cannot lose cues or inflate continuous audio duration")
	var ended:=lifecycle.filter(func(row):return row.channel=="stalled-continuous" and row.event=="part_completed")
	check(ended.map(func(row):return int(row.details.index))==[0,1,2],"Native completion reconstructs every skipped visual endpoint")
	var options_from_runtime:=Runtime.presentation_speech_options({"presentation_version":2,"presentation_parts":PARTS,"part_beats":[0,1,2],"beats":[{"inspection_ms":0},{"inspection_ms":0},{"inspection_ms":0}],"elements":[{"kind":"animation"}]},narration)
	check(options_from_runtime.get("continuous_narration",false),"Real classroom runtime requests continuous speech for procedural presentations")
	player.clear_session();player.queue_free();synth.queue_free();provider.queue_free();actor.queue_free()
	await process_frame;await process_frame
	print("SPEECH_CONTINUITY ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
