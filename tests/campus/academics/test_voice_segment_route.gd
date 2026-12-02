extends SceneTree
## Production Faculty -> scheduler -> player and Faculty -> packet receiver.
## Synthetic audio only; the transport envelope is exercised without a provider.
const NetworkCase=preload("res://tests/campus/academics/test_speech_audio_network.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Transfer=preload("res://scripts/campus/voice/speech_audio_transfer.gd")
var segments: Array=[]

func _initialize() -> void:call_deferred("run")

func run() -> void:
	create_timer(15.).timeout.connect(func():push_error("segmented route timeout");quit(1))
	var game:=NetworkCase.Game.new();root.add_child(game)
	game.add_child(game.session);game.add_child(game.host_openai);game.add_child(game.lecture_classes);game.lecture_classes.add_child(game.lecture_classes.classroom_students)
	game.session.online=false;game.session.roster={1:{}}
	var faculty:=NetworkCase.ProbeFaculty.new();game.add_child(faculty);faculty.set_process(false);faculty.game=game;game.faculty=faculty
	faculty.conversation=PanelContainer.new();faculty.add_child(faculty.conversation);faculty.conversation.hide()
	faculty.voice_hint=Label.new();faculty.add_child(faculty.voice_hint)
	faculty.speech_player=Player.new();faculty.add_child(faculty.speech_player);faculty.speech_player.set_process(false)
	faculty.speech_synth=Synth.new();faculty.add_child(faculty.speech_synth);faculty.speech_synth.configure_provider(game.host_openai)
	faculty.speech_synth.completed.connect(faculty._speech_completed)
	faculty.speech_synth.segment_completed.connect(faculty._speech_segment_completed)
	faculty.speech_synth.segment_completed.connect(func(channel,serial,key,stream,status,index,total,text):segments.append({"stream":stream,"index":index,"text":text}))
	var actor:=Node3D.new();game.add_child(actor)
	game.lecture_classes.classroom_students.models[NetworkCase.CLASS_ID+":"+NetworkCase.ACTOR]=actor
	NetworkCase.StudentsScript.known_profiles[NetworkCase.ACTOR]=NetworkCase.People.legacy_student(14)
	var text:=("The current follows Ohm's law; use the same units throughout the calculation and explain the physical meaning. ".repeat(24)).strip_edges()
	faculty._notify_classmate(1,NetworkCase.ROOM,NetworkCase.CLASS_ID,NetworkCase.ACTOR,text,true)
	while faculty.speech_player.cached.is_empty():await process_frame
	var channel: String=NetworkCase.CHANNEL
	assert(game.host_openai.starts==2 and segments.size()==2,"Faculty automatically splits an oversized completed response into bounded renders.")
	assert(" ".join([segments[0].text,segments[1].text])==text,"No spoken content is discarded.")
	assert(faculty.speech_player.active.has(channel) and faculty.speech_routes.is_empty())
	assert(faculty.speech_player.active[channel].item.segment_index==0 and faculty.speech_player.active[channel].item.segments.size()==2)
	assert(faculty.speech_player.cached.values()[0].data.size()==segments[0].stream.data.size()+segments[1].stream.data.size())
	faculty.speech_player._finished(channel,1)
	assert(faculty.speech_player.active[channel].item.segment_index==1)
	faculty.speech_player._finished(channel,1)
	assert(not faculty.speech_player.has_utterance(channel,1),"The cached combined clip is not replayed after the parts.")

	# Reusing the completed waveform keeps the same per-part route. It must
	# not turn a cached multi-beat explanation into one unindexed audio block.
	var calls_before:=game.host_openai.starts
	faculty._notify_classmate(1,NetworkCase.ROOM,NetworkCase.CLASS_ID,NetworkCase.ACTOR,text,true)
	while not faculty.speech_routes.is_empty():await process_frame
	assert(game.host_openai.starts==calls_before and faculty.speech_player.active[channel].serial==2)
	assert(faculty.speech_player.active[channel].item.segment_count==2 and faculty.speech_player.active[channel].item.text==segments[0].text)
	faculty.speech_player._finished(channel,2)
	assert(faculty.speech_player.active[channel].item.segment_index==1 and faculty.speech_player.active[channel].item.text==segments[1].text)
	faculty.speech_player._finished(channel,2)

	# Reverse part completion order through the real Faculty receive method.
	var remote_channel:="received-parts"
	assert(faculty.speech_player.accept(remote_channel,"Teacher",1,text,2,actor,null,1.,{"expect_audio":true}))
	faculty.pending_voice[remote_channel+"|1"]={"at":Time.get_ticks_msec()}
	for index in [1,0]:
		var stream: AudioStreamWAV=segments[index].stream
		var metadata:={"segment_total":2,"segment_index":index,"segment_text":segments[index].text,"sha256":Transfer.digest(stream.data)}
		for offset in range(0,stream.data.size(),Transfer.CHUNK_BYTES):faculty._voice_chunk(remote_channel,1,stream.data.size(),offset,stream.mix_rate,stream.stereo,stream.data.slice(offset,offset+Transfer.CHUNK_BYTES),metadata)
		if index==1:assert(faculty.pending_voice.has(remote_channel+"|1") and not faculty.speech_player.active.has(remote_channel),"The second part cannot clear the pending first part or start out of order.")
	assert(not faculty.pending_voice.has(remote_channel+"|1") and faculty.speech_player.active[remote_channel].item.segment_index==0)
	faculty.speech_player._finished(remote_channel,1)
	assert(faculty.speech_player.active[remote_channel].item.segment_index==1)
	faculty._voice_cancel(remote_channel,1)
	assert(not faculty.speech_player.has_utterance(remote_channel,1) and faculty.voice_transfer.transfers.is_empty())
	# A failed middle chunk is an exact caption slot, not cancellation of
	# the whole network assembly. Exercise the actual Faculty receive RPCs.
	var partial_channel:="received-middle-failure"
	var phrases: Array[String]=["Charge passes this point.","The current is -2 A.","The resistor heats in either direction."]
	assert(faculty.speech_player.accept(partial_channel,"Teacher",1," ".join(phrases),2,actor,null,1.,{"expect_audio":true,"lecture_caption_fallback":true}))
	faculty.pending_voice[partial_channel+"|1"]={"at":Time.get_ticks_msec()}
	faculty._voice_segment_fallback(partial_channel,1,1,3,phrases[1],"speech_connection_timeout")
	assert(faculty.pending_voice.has(partial_channel+"|1") and not faculty.speech_player.active.has(partial_channel),"Middle fallback cannot erase pending prefix/suffix or begin out of order.")
	for index in [2,0]:
		var stream: AudioStreamWAV=segments[0].stream
		var metadata:={"segment_total":3,"segment_index":index,"segment_text":phrases[index],"sha256":Transfer.digest(stream.data)}
		for offset in range(0,stream.data.size(),Transfer.CHUNK_BYTES):faculty._voice_chunk(partial_channel,1,stream.data.size(),offset,stream.mix_rate,stream.stereo,stream.data.slice(offset,offset+Transfer.CHUNK_BYTES),metadata)
	assert(not faculty.pending_voice.has(partial_channel+"|1") and faculty.speech_player.active[partial_channel].item.segment_index==0)
	faculty.speech_player._finished(partial_channel,1)
	assert(not faculty.speech_player.active.has(partial_channel) and faculty.speech_player.subtitles[partial_channel].item.text==phrases[1])
	faculty.speech_player.presentations[partial_channel].caption_visible_ms=2000.
	faculty.speech_player.presentations[partial_channel].until=0
	faculty.speech_player._process(0.)
	assert(faculty.speech_player.active[partial_channel].item.segment_index==2 and faculty.speech_player.active[partial_channel].item.text==phrases[2],"Valid suffix audio survives an earlier transport failure.")
	faculty._voice_cancel(partial_channel,1)
	game.queue_free();await process_frame;await create_timer(.12).timeout
	print("VOICE_SEGMENT_ROUTE PASS (production faculty, cache without replay, out-of-order packets, cancellation)")
	quit()
