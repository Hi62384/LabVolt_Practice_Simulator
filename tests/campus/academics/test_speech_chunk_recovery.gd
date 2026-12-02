extends SceneTree
## Production synthesis scheduler and playback, deterministic PCM/provider errors.
## Real provider voice quality is deliberately outside this regression's scope.
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Transcript=preload("res://scripts/campus/ai/speech_transcript.gd")

class Provider extends Node:
	var calls: Array[Dictionary]=[]
	var attempts: Dictionary={}
	var mode:="recover"
	var hold:=false
	func configured() -> bool:return true
	func cancel_speech_request(_id: String) -> void:pass
	func speak(text: String,_draft: Dictionary,voice: Variant,delivery: Dictionary) -> Dictionary:
		var index:=int(str(delivery.request_id).get_slice("-part-",1).get_slice("-",0))
		var attempt:=int(attempts.get(index,0))+1;attempts[index]=attempt
		calls.append({"index":index,"attempt":attempt,"voice":voice,"text":text,"request_id":delivery.request_id})
		await get_tree().create_timer(.01).timeout
		while hold:await get_tree().process_frame
		if index==1 and (mode=="exhaust" or (mode=="recover" and attempt==1)):
			return {"ok":false,"code":"speech_connection_timeout","error":"The voice connection timed out.","retryable":true,"retry_after_ms":0}
		if index==1 and mode=="mismatch" and attempt==1:
			return {"ok":false,"code":"speech_transcript_mismatch","error":"Numbers did not match.","retryable":false,"retry_after_ms":0}
		var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000
		var data:=PackedByteArray();data.resize(9600);data.fill(24);wav.data=data
		return {"ok":true,"stream":wav}

var provider: Provider
var synth: Node
var player: Node
var actor: Node3D
var chunks: Array[Dictionary]=[]
var completions: Array[Dictionary]=[]
var playback: Array[Dictionary]=[]
const LINES:="The wire carries charge. The current is -2 amps. The resistor warms up."

func _initialize() -> void:call_deferred("run")

func run() -> void:
	create_timer(20.).timeout.connect(func():push_error("CHUNK_RECOVERY timeout");quit(1))
	provider=Provider.new();root.add_child(provider)
	synth=Synth.new();root.add_child(synth);synth.configure_provider(provider)
	player=Player.new();root.add_child(player);player.set_process(false)
	actor=Node3D.new();root.add_child(actor)
	synth.segment_completed.connect(func(channel,serial,_key,stream,status,index,total,text):
		chunks.append({"index":index,"status":status,"text":text})
		if status=="ok":assert(player.deliver_segment(channel,serial,stream,index,total,text))
		else:assert(player.fail_segment(channel,serial,index,total,text,status)))
	synth.completed.connect(func(channel,_serial,_key,stream,status):completions.append({"channel":channel,"status":status,"stream":stream}))
	player.utterance_lifecycle.connect(func(_channel,_serial,stage,details):
		if stage=="part_started":playback.append(details))
	await exercise("recovered","recover")
	assert(completions.back().status=="ok" and chunks.size()==3)
	assert(provider.attempts=={0:1,1:2,2:1},"Only the failed middle sentence is regenerated.")
	assert(provider.calls.all(func(call):return call.voice=="ash"),"Retries preserve permanent voice identity.")
	for index in 3:
		assert(player.active.recovered.item.segment_index==index)
		player._finished("recovered",1)
	assert(playback.map(func(part):return part.index)==[0,1,2],"Verified prefix and suffix each play once in their original order.")
	assert(synth.diagnostics().recent_chunks.any(func(event):return event.stage=="retry_scheduled" and event.index==1 and event.code=="speech_connection_timeout"))

	# The aggregate cache keeps real chunk byte boundaries and emits the same
	# part events, with no new provider request and no combined-clip replay.
	playback.clear()
	assert(player.accept("cached","Teacher",1,LINES,2,actor,completions.back().stream))
	for index in 3:
		assert(player.active.cached.item.segment_index==index)
		player._finished("cached",1)
	assert(playback.map(func(part):return part.index)==[0,1,2])
	assert(provider.calls.size()==4)

	await exercise("partial","exhaust")
	assert(completions.back().status=="segments_partial" and provider.attempts=={0:1,1:Synth.MAX_ATTEMPTS,2:1})
	assert(chunks.size()==3 and chunks[0].status=="ok" and chunks[1].status=="speech_connection_timeout" and chunks[2].status=="ok","A terminal middle failure cannot poison the valid suffix.")
	assert(player.active.partial.item.segment_index==0)
	player._finished("partial",1)
	assert(not player.active.has("partial") and player.subtitles.partial.item.text=="The current is -2 amps.","Only the failed sentence appears in the fallback caption.")
	assert("audio unavailable" in player.subtitles.partial.label.text)
	assert(playback.back().index==1 and playback.back().mode=="caption","Caption fallback drives the same beat index as speech.")
	assert(player.pause_for_interruption("partial"))
	assert(player.resume_suspended("partial"),"An interruption preserves the exact failed-caption checkpoint and later audio.")
	player.presentations.partial.caption_visible_ms=2000.;player.presentations.partial.until=0;player._process(0.)
	assert(player.active.partial.item.segment_index==2 and player.active.partial.item.text=="The resistor warms up.")
	assert("audio unavailable" not in player.subtitles.partial.label.text)
	player._finished("partial",1)
	assert(playback.map(func(part):return part.index)==[0,1,2],"No original or failed sentence is duplicated after resume.")

	await exercise("repaired","mismatch")
	assert(completions.back().status=="ok" and provider.attempts[1]==2)
	var renders: Array=provider.calls.filter(func(call):return call.index==1)
	assert(Transcript.matches("The current is -2 amps.",str(renders.back().text)))
	assert(not Transcript.matches("The current is -2 amps.","The current is 2 A."),"Retry must never disable signed-number verification.")
	player.cancel("repaired")

	# A listener joining an in-flight rendering after a failed chunk must
	# receive its failure receipt too, instead of waiting forever for that gap.
	provider.mode="exhaust";provider.attempts.clear();provider.calls.clear();chunks.clear()
	synth.part_cache.clear();synth.part_cache_order.clear();synth.part_cache_bytes=0
	assert(player.accept("late","Teacher",1,LINES,2,actor,null,1.,{"expect_audio":true}))
	assert(synth.request("late",1,"teacher",LINES,"late-shared",2,{"voice":"ash","lecture_parts":true})=="queued")
	while not chunks.any(func(chunk):return chunk.index==1 and chunk.status!="ok"):await process_frame
	assert(player.accept("late","Teacher",2,LINES,2,actor,null,1.,{"expect_audio":true}))
	assert(synth.request("late",2,"teacher",LINES,"late-shared",2,{"voice":"ash","lecture_parts":true})=="duplicate")
	while synth.cloud_keys.has("late-shared"):await process_frame
	var joined: Dictionary=player.queued.late[0]
	assert(joined.serial==2 and joined.segments.size()==3 and joined.segments[1].failure=="speech_connection_timeout","Dedupe must replay both verified chunks and exact failed-chunk receipts to later listeners.")
	assert(provider.attempts=={0:1,1:Synth.MAX_ATTEMPTS,2:1})
	player.cancel("late")

	# Offline presentation uses the very same explicit speech-part mapping.
	player.configure(false,true);playback.clear()
	var caption_parts:=Synth.Speech.sentence_parts(LINES,true)
	assert(player.accept("offline","Teacher",1,LINES,2,actor,null,1.,{"presentation_parts":caption_parts,"part_pause_ms":[250,0,0],"lecture_caption_fallback":true}))
	assert(playback.back().mode=="caption" and playback.back().index==0)
	player.presentations.offline.caption_visible_ms=2000.;player.presentations.offline.until=0;player._process(0.)
	assert(player.presentations.offline.get("processing",false) and playback.size()==1,"Processing intervals hold the completed visual before the next caption beat.")
	assert(player.pause_for_interruption("offline"))
	await create_timer(.01).timeout
	assert(player.resume_suspended("offline") and player.presentations.offline.get("processing",false))
	player.presentations.offline.until=0;player._process(0.)
	for index in [1,2]:
		assert(playback.back().index==index and player.subtitles.offline.item.text==caption_parts[index])
		player.presentations.offline.caption_visible_ms=2000.;player.presentations.offline.until=0;player._process(0.)
	assert(playback.map(func(part):return part.index)==[0,1,2])
	player.configure(true,true)

	synth.part_cache.clear();synth.part_cache_order.clear();synth.part_cache_bytes=0
	provider.mode="recover";provider.attempts.clear();provider.calls.clear();provider.hold=true
	assert(player.accept("stale","Teacher",1,LINES,2,actor,null,1.,{"expect_audio":true}))
	assert(synth.request("stale",1,"teacher",LINES,"stale",2,{"voice":"ash","lecture_parts":true})=="queued")
	while provider.calls.is_empty():await process_frame
	var before:=chunks.size();synth.cancel("stale");player.cancel("stale");provider.hold=false
	await create_timer(.05).timeout
	assert(chunks.size()==before and not player.has_utterance("stale",1),"Canceled synthesis cannot resurrect playback after the class changes.")

	player.clear_session();synth.clear_session();player.queue_free();synth.queue_free();provider.queue_free();actor.queue_free()
	await process_frame;await create_timer(.12).timeout
	print("SPEECH_CHUNK_RECOVERY PASS (middle retry, exact caption fallback, suffix audio, interruption, math, stale completion)")
	quit(0)

func exercise(channel: String,mode: String) -> void:
	provider.mode=mode;provider.attempts.clear();provider.calls.clear();chunks.clear();playback.clear()
	synth.part_cache.clear();synth.part_cache_order.clear();synth.part_cache_bytes=0
	assert(player.accept(channel,"Teacher",1,LINES,2,actor,null,1.,{"expect_audio":true,"lecture_caption_fallback":true}))
	assert(synth.request(channel,1,"teacher",LINES,channel,2,{"voice":"ash","lecture_parts":true})=="queued")
	while synth.cloud_keys.has(channel):await process_frame
