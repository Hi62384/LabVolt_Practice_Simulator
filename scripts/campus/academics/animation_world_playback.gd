extends Node
## UI-only presentation of the production slide and verified speech pipeline.
## The audible PCM clock owns all motion; provider latency never advances it.
signal slide_changed(slide: Dictionary)
signal subtitle_changed(text: String)
signal status_changed(message: String)
signal state_changed(value: String)
signal finished
signal diagnostic(event: String,details: Dictionary)
signal timeline_changed(position: float,duration: float)

const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const SpeechPlayer=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const DebugLog=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const Models=preload("res://scripts/campus/ai/openai_models.gd")
const Mixer=preload("res://scripts/campus/voice/audio_voice_mixer.gd")
const LocalSpeech=preload("res://scripts/campus/academics/kokoro_speech_provider.gd")
const LocalProfiles=preload("res://scripts/campus/academics/kokoro_voice_profiles.gd")
const Storyboard=preload("res://scripts/campus/academics/animation_world_storyboard.gd")
const Narration=preload("res://scripts/campus/academics/animation_narration.gd")
const MAX_SEGMENTS:=64
const MAX_AUDIO_CACHE_BYTES:=64000000
const MAX_AUDIO_CACHE_PARTS:=128
const MAX_OUTCOMES:=256

var state:="idle"
var client: Node
var synth: Node
var audio: AudioStreamPlayer
var activity: Dictionary={}
var segment_index:=-1
var part_index:=-1
var speed:=.85
var delivery: Dictionary={}
var _local_provider: Node
var _room:="animation-world-"+Crypto.new().generate_random_bytes(8).hex_encode()
var _revision:=0
var _serial:=0
var _items: Array[Dictionary]=[]
var _parts: Array=[]
var _part_beats: Array=[]
var _part_pauses: Array=[]
var _ready_parts: Dictionary={}
var _utterances: Array[Dictionary]=[]
var _utterance_receipts: Dictionary={}
var _audio_stream_offset:=0.
var _active_utterance:=-1
var _last_audible_sample:=0.
var _subtitle_pages: Array[Dictionary]=[]
var _last_subtitle:=""
var subtitle_character_limit:=Narration.DEFAULT_SUBTITLE_CHARACTERS
var _audio_starts:=0
var _request_key:=""
var _mode:=""
var _caption_elapsed:=0.
var _caption_duration:=0.
var _inspection_remaining:=0.
var _audio_position:=0.
var _audio_duration:=0.
var _audio_total:=0.
var _caption_parts:=0
var _cache_hits:=0
var _started_ms:=0
var _stopped_ms:=0
var _paused_from:="preparing"
var _outcomes: Array[Dictionary]=[]
var _audio_cache: Dictionary={}
var _cache_order: Array[String]=[]
var _cache_bytes:=0
var _audio_finished_callback: Callable
var _pending_audio_finish: Dictionary={}
var _manifest: Array[Dictionary]=[]
var _timeline: Array[Dictionary]=[]
var _preparing_all:=false
var _preparation_queued:=false
var _prepared_bytes:=0
var _seek_generation:=0
var _reconstructing:=false
var _seek_offset:=0.
var _seek_paused:=false
var _voice_bus: StringName
var _pitch_effect: AudioEffectPitchShift
var _offline_replay := false
# Explicit imported voice playback cannot substitute captions for missing audio
# or estimate a transition from the length of a different spoken sentence.
var _strict_cue_audio := false
var _require_complete_audio := false
var _native_end_due_usec:=0
var _native_progress_usec:=0
var _native_position:=0.
var _displayed_seconds := 0.
var _caption_seen: Dictionary = {}
const MAX_TIMELINE_PARTS:=256
const MAX_PREPARED_BYTES:=96000000

func configure(service: Node) -> void:
	stop()
	client=service
	_ensure_nodes()
	_configure_provider()
	_set_state("idle")

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	_ensure_nodes()

func _ensure_nodes() -> void:
	if not is_instance_valid(audio):
		Mixer.ensure_buses()
		audio=AudioStreamPlayer.new()
		audio.name="AnimationWorldVoice"
		_voice_bus=StringName("AnimationWorldVoice_"+_room)
		AudioServer.add_bus()
		var bus_index:=AudioServer.bus_count-1
		AudioServer.set_bus_name(bus_index,_voice_bus)
		AudioServer.set_bus_send(bus_index,Mixer.NPC_BUS)
		_pitch_effect=AudioEffectPitchShift.new()
		AudioServer.add_bus_effect(bus_index,_pitch_effect)
		audio.bus=_voice_bus
		add_child(audio)
	if not is_instance_valid(synth):
		synth=Synth.new()
		synth.name="AnimationWorldSpeech"
		add_child(synth)
		synth.completed.connect(_speech_completed)
		synth.segment_completed.connect(_speech_part_completed)
		synth.chunk_outcome.connect(func(details: Dictionary):
			if state in ["preparing","playing","paused"]:_record("speech_chunk",details))

func _configure_provider() -> void:
	if LocalSpeech.selected():
		if not is_instance_valid(_local_provider):
			_local_provider=LocalSpeech.new()
			_local_provider.name="AnimationWorldLocalSpeech"
			add_child(_local_provider)
		_local_provider.configure_cloud_fallback(client,bool(LocalSpeech.preferences().paid_fallback))
		synth.configure_provider(_local_provider)
	else:
		synth.configure_provider(client)
		if is_instance_valid(_local_provider):
			_local_provider.queue_free()
			_local_provider=null

## A new submission invalidates the previous timeline even if generation fails.
## Ordinary Stop still retains a prepared animation for Replay.
func reset_for_generation() -> void:
	stop()
	_items.clear()
	_manifest.clear();_timeline.clear();_prepared_bytes=0;_preparation_queued=false
	_preparing_all=false;_seek_generation=0;_reconstructing=false;_seek_offset=0.;_seek_paused=false
	_outcomes.clear()
	_parts.clear();_part_beats.clear();_part_pauses.clear();_ready_parts.clear()
	_utterances.clear();_utterance_receipts.clear();_subtitle_pages.clear();_last_subtitle=""
	_audio_stream_offset=0.;_active_utterance=-1;_last_audible_sample=0.;_audio_starts=0
	activity.clear();delivery.clear()
	segment_index=-1;part_index=-1
	_audio_position=0.;_audio_duration=0.;_caption_elapsed=0.;_caption_duration=0.;_inspection_remaining=0.
	_audio_total=0.;_caption_parts=0;_cache_hits=0
	_offline_replay=false;_strict_cue_audio=false;_require_complete_audio=false;_displayed_seconds=0.;_caption_seen.clear()
	_started_ms=0;_stopped_ms=0;_paused_from="preparing"
	if is_instance_valid(synth):synth.reset_run_diagnostics()
	_set_state("idle")
	timeline_changed.emit(0.,0.)

func _install_items(minisegments: Array,allow_compatibility: bool=true) -> bool:
	if minisegments.is_empty() or minisegments.size()>MAX_SEGMENTS:
		return _fail("There are no prepared animation segments to play.")
	for value in minisegments:
		if not value is Dictionary:return _fail("A prepared segment is malformed.")
		var slide: Variant=value.get("slide_document",value.get("prepared_slide",{}))
		var narration: Variant=value.get("narration")
		if not slide is Dictionary or not narration is String or narration.strip_edges().is_empty():
			return _fail("A prepared segment is missing its slide or narration.")
		if not slide.get("beats") is Array or slide.beats.is_empty() or not slide.get("elements") is Array or not slide.get("part_beats") is Array:
			return _fail("A prepared slide is missing its narration cues.")
		if not slide.beats.all(func(beat):return beat is Dictionary and beat.get("narration") is String):
			return _fail("A prepared narration cue is malformed.")
		if allow_compatibility and str(slide.get("origin",""))=="ai_session_presentation":
			slide=Storyboard.compatibility_windows(slide)
		if slide.beats.any(func(beat):return beat.has("animation_windows")):
			if not slide.elements.all(func(element):return element is Dictionary) or not Storyboard.window_errors(slide).is_empty():
				return _fail("The prepared storyboard contains an invalid animation timing window.")
		var options:=Runtime.presentation_speech_options(slide,narration)
		if options.is_empty():return _fail("The prepared narration does not match its animation cues.")
		var utterances:=Narration.plan(options.presentation_parts,options.part_pause_ms,narration,_strict_cue_audio)
		if utterances.is_empty():return _fail("The narration could not be divided into safe continuous utterances.")
		_items.append({"slide_document":slide.duplicate(true),"narration":narration,"speech_options":options,"speech_utterances":utterances,"scene_id":str(value.get("scene_id","scene_%d"%(_items.size()+1))),"source_index":int(value.get("source_index",_items.size())),"validation_status":str(value.get("validation_status",""))})
	var part_count:=0
	for item: Dictionary in _items:part_count+=item.speech_options.presentation_parts.size()
	if part_count>MAX_TIMELINE_PARTS:return _fail("The narration exceeds the bounded timeline size.")
	return true

func start(minisegments: Array,requested_speed: float=.85,require_cue_audio: bool=false,prefer_cue_audio: bool=false) -> bool:
	reset_for_generation()
	_strict_cue_audio=require_cue_audio or prefer_cue_audio
	_require_complete_audio=require_cue_audio
	_ensure_nodes()
	_started_ms=Time.get_ticks_msec()
	if not is_instance_valid(client) or not is_finite(requested_speed) or requested_speed<.65 or requested_speed>1.25:
		return _fail("The speech service or speaking speed is unavailable.")
	if not _install_items(minisegments,not require_cue_audio):return false
	set_speed(requested_speed)
	_configure_provider()
	delivery=_voice_delivery()
	segment_index=-1
	_record("playback_started",{"segments":_items.size(),"speed":speed,"provider":delivery.get("provider","openai"),"model":delivery.get("model",""),"voice":delivery.get("voice","")})
	_preparing_all=true
	_set_state("preparing")
	_next_segment()
	return state!="failed"

## Native diagnostic replay has no provider path, even with an enabled client.
## Audio is excluded from packages; measured original part durations drive the
## same caption, seek, beat and animation clocks without requesting new speech.
func start_offline(minisegments: Array,timing: Dictionary,requested_speed: float=.85) -> bool:
	reset_for_generation()
	_ensure_nodes()
	_started_ms=Time.get_ticks_msec()
	if not set_speed(requested_speed):return _fail("Invalid diagnostic playback speed.")
	if not _install_items(minisegments,false):return false
	_offline_replay=true
	delivery={"provider":"offline_diagnostic","model":"none","voice":"none","speed":1.0}
	var segments: Variant=timing.get("segments",[])
	if not segments is Array or segments.size()>MAX_SEGMENTS:return _fail("Invalid imported timing segments.")
	var total_duration:=0.
	for index in _items.size():
		var item: Dictionary=_items[index]
		var source_index:=int(item.get("source_index",index))
		var segment: Dictionary=segments[source_index] if source_index<segments.size() and segments[source_index] is Dictionary else {}
		var values: Variant=segment.get("part_durations",[])
		var parts: Array=item.speech_options.presentation_parts
		if not values is Array or (not values.is_empty() and values.size()!=parts.size()):return _fail("Imported timing does not match narration parts.")
		var durations: Array[float]=[]
		var receipts: Dictionary={}
		for part in parts.size():
			if not values.is_empty() and not (values[part] is int or values[part] is float):return _fail("Imported narration duration must be numeric.")
			var duration:=float(values[part]) if not values.is_empty() and (values[part] is int or values[part] is float) else _caption_length(str(parts[part]))
			if not is_finite(duration) or duration<.05 or duration>180.:return _fail("Imported narration duration is outside its safe range.")
			total_duration+=duration
			if total_duration>3600.:return _fail("Imported playback exceeds one hour.")
			durations.append(duration)
			receipts[part]={"stream":null,"status":"imported_without_audio","cached":true,"duration":duration}
		_manifest.append({"receipts":receipts,"durations":durations,"timing_source":str(segment.get("timing_source","representative_estimate"))})
	_build_timeline()
	segment_index=-1
	_set_state("preparing")
	_record("diagnostic_replay_started",{"segments":_items.size(),"provider_calls":0,"classroom_credit":false})
	_next_segment()
	return state!="failed"

func _voice_delivery() -> Dictionary:
	var result: Dictionary={}
	var model:=str(client.get("tts_model"))
	if is_instance_valid(_local_provider):
		model=str(_local_provider.fallback_model())
		if model.is_empty():result=LocalProfiles.resolve({"id":"animation_world_narrator","role":"teacher","name":"Animation World","style":"A clear, patient educational narrator."})
		else:_record("paid_cloud_fallback",{"model":model,"reason":"Configured local provider is unavailable; its saved paid fallback is enabled."})
	if result.is_empty():
		var voices:=Models.speech_voices(model)
		result={"ok":not voices.is_empty(),"provider":"openai","model":model,"voice":"alloy" if "alloy" in voices else str(voices[0]) if not voices.is_empty() else "alloy","voice_type":"preset"}
	result.speed=1.0
	result.instructions="Read the supplied explanation exactly once, preserving all words, numbers, qualifiers and units. Use a clear, patient educational voice at a natural ordinary speaking rate. Never add introductions, conclusions or spoken stage directions."
	result.projection="normal"
	result.character_id="animation_world_narrator"
	result.lecture_parts=true
	return result

func _next_segment() -> void:
	if state not in ["preparing","playing"]:return
	if segment_index+1>=_items.size():
		if _preparing_all:
			_preparing_all=false
			_build_timeline()
			segment_index=-1
			_next_segment()
		else:_complete()
		return
	segment_index+=1
	if not _preparing_all:
		if not _activate_segment(segment_index):return
		_try_play_part()
		return
	_disconnect_audio_finished()
	audio.stop();audio.stream=null;audio.stream_paused=false
	_serial+=1
	part_index=0
	_ready_parts.clear()
	_utterance_receipts.clear()
	_mode="waiting"
	_audio_position=0.;_audio_duration=0.
	var item: Dictionary=_items[segment_index]
	if segment_index==0 and not _load_slide(segment_index):return
	var slide: Dictionary=item.slide_document
	_parts=item.speech_options.presentation_parts.duplicate()
	_part_beats=slide.part_beats.duplicate()
	_part_pauses=item.speech_options.part_pause_ms.duplicate()
	_utterances.assign(item.speech_utterances)
	subtitle_changed.emit("")
	_set_state("preparing")
	status_changed.emit("Preparing voice for segment %d of %d…"%[segment_index+1,_items.size()])
	_request_segment_voice(item)

func _load_slide(index: int) -> bool:
	var slide: Dictionary=_items[index].slide_document.duplicate(true)
	# A fresh run may keep the source title/ID but contain different geometry.
	# Force the renderer to install exactly this compiled document on each run.
	slide.id=str(slide.get("id","animation"))+":preview:"+_room+":"+str(_revision)+":"+str(index)+":"+str(_seek_generation)
	slide.segment=index
	slide.automatic=true
	slide.prepared_direct=true
	activity={"phase":"lesson"}
	if not Visuals.prepare_presentation(activity,slide,_now()):
		return _fail("The prepared animation could not be loaded.")
	# The UI previews prepared labels directly. A classroom's pending physical
	# writing reservation would otherwise hide them forever without an actor.
	for beat in slide.beats.size():activity.presentation_teacher_action_results[beat]={"mode":"ui_preview","physical_action":false}
	_publish_slide()
	return true

func _activate_segment(index: int) -> bool:
	_disconnect_audio_finished()
	audio.stop();audio.stream=null;audio.stream_paused=false
	_serial+=1
	part_index=0
	_mode="waiting"
	_audio_position=0.;_audio_duration=0.;_caption_elapsed=0.;_caption_duration=0.;_inspection_remaining=0.
	var item: Dictionary=_items[index]
	_parts=item.speech_options.presentation_parts.duplicate()
	_part_beats=item.slide_document.part_beats.duplicate()
	_part_pauses=item.speech_options.part_pause_ms.duplicate()
	_utterances.assign(item.speech_utterances)
	_ready_parts=_manifest[index].receipts.duplicate()
	_audio_stream_offset=0.;_active_utterance=-1;_last_audible_sample=0.
	return _load_slide(index)

func _request_segment_voice(item: Dictionary) -> void:
	var speech_enabled: bool=delivery.get("provider","")=="kokoro" or (bool(client.get("tts_enabled")) and bool(client.get("enabled")))
	var all_cached: bool=speech_enabled
	for index in _utterances.size():
		if not speech_enabled:
			_accept_utterance(index,null,"speech_disabled")
			continue
		var signature:=_part_signature(str(_utterances[index].text))
		var stream: AudioStreamWAV=_audio_cache.get(signature)
		if stream==null:all_cached=false
		else:
			_accept_utterance(index,stream,"ok",true)
			_cache_hits+=1
	var utterance_texts: Array=_utterances.map(func(value):return value.text)
	_request_key=JSON.stringify([_room,_revision,_serial,utterance_texts,delivery]).sha256_text()
	if not speech_enabled:
		_record("speech_unavailable",{"status":"speech_disabled","segment":segment_index})
	elif not all_cached:
		var options:=delivery.duplicate(true)
		options.presentation_parts=utterance_texts
		# The workbench owns cue grouping; the synth must not merge it again.
		options.continuous_narration=false
		var status: String=synth.request(_room,_serial,"animation_world_narrator",item.narration,_request_key,3,options)
		if status not in ["queued","duplicate"]:
			_record("speech_unavailable",{"status":status,"segment":segment_index})
			for index in _utterances.size():
				if not _utterance_receipts.has(index):_accept_utterance(index,null,status)
	else:_record("speech_replay_cached",{"segment":segment_index,"utterances":_utterances.size(),"visual_cues":_parts.size()})
	_maybe_finish_preparation()

func _speech_part_completed(room: String,serial: int,key: String,stream: AudioStreamWAV,status: String,index: int,total: int,text: String) -> void:
	if not _current_request(room,serial,key):return
	if total!=_utterances.size() or index<0 or index>=_utterances.size() or text!=str(_utterances[index].text):
		_fail("The speech provider returned mismatched narration boundaries.")
		return
	_accept_utterance(index,stream,status)

func _speech_completed(room: String,serial: int,key: String,stream: AudioStreamWAV,status: String) -> void:
	if not _current_request(room,serial,key):return
	if _utterances.size()==1:
		_accept_utterance(0,stream,status)
	else:
		# The synth publishes each verified/failure receipt before completion.
		# A cancellation or malformed provider response must not leave a wait.
		for index in _utterances.size():
			if not _utterance_receipts.has(index):_accept_utterance(index,null,status)
		_maybe_finish_preparation()

func _current_request(room: String,serial: int,key: String) -> bool:
	return is_inside_tree() and room==_room and serial==_serial and key==_request_key and state in ["preparing","playing","paused"]

func _accept_utterance(index: int,stream: AudioStreamWAV,status: String,cached:=false) -> void:
	if _utterance_receipts.has(index) or index<0 or index>=_utterances.size():return
	if stream!=null and not SpeechPlayer.valid_stream(stream):stream=null;status="invalid_audio"
	if _strict_cue_audio and stream!=null and status!="ok":stream=null
	if stream==null and status in ["ok","segments_ok"]:status="missing_audio"
	if stream!=null and _prepared_bytes+stream.data.size()>MAX_PREPARED_BYTES:stream=null;status="prepared_audio_budget"
	if stream!=null:
		_prepared_bytes+=stream.data.size()
		if not cached:_cache_part(str(_utterances[index].text),stream)
	var cue_texts: Array=[]
	var fallback_duration:=0.
	for part in _utterances[index].parts:
		cue_texts.append(_parts[int(part)])
		fallback_duration+=_caption_length(str(_parts[int(part)]))
	var metadata: Dictionary=stream.get_meta("speech_alignment",{}) if stream!=null and stream.get_meta("speech_alignment",{}) is Dictionary else {}
	var alignment:=Narration.align(cue_texts,stream.get_length() if stream!=null else fallback_duration,metadata)
	if alignment.is_empty():_fail("The speech duration could not be aligned safely to the narration.");return
	if stream==null:
		alignment.alignment_source="caption_estimate"
		alignment.alignment_measured=false
		alignment.alignment_limitations="Audio is unavailable. Caption and visual timing are estimates."
	elif _strict_cue_audio:
		# One independently rendered PCM per cue: its endpoints are measured,
		# even when the provider cannot supply timestamps inside the sentence.
		alignment.alignment_source="independent_pcm_boundary"
		alignment.alignment_limitations=""
	var verification:="verified_by_provider" if stream!=null and bool(stream.get_meta("speech_transcript_verified",false)) else "unavailable"
	_utterance_receipts[index]={"text":_utterances[index].text,"parts":_utterances[index].parts.duplicate(),"status":status,"audio":stream!=null,"cached":cached,"duration":alignment.duration,"alignment_source":alignment.alignment_source,"alignment_measured":alignment.alignment_measured,"alignment_limitations":alignment.alignment_limitations,"transcript_verification":verification}
	for cue in _utterances[index].parts.size():
		var part:=int(_utterances[index].parts[cue])
		_ready_parts[part]={"stream":stream,"status":status,"cached":cached,"duration":alignment.durations[cue],"stream_offset":alignment.starts[cue],"utterance":index,"alignment_source":alignment.alignment_source,"transcript_verification":verification}
	_record("speech_utterance_ready",_utterance_receipts[index].merged({"segment":segment_index,"utterance":index}))
	if _strict_cue_audio:status_changed.emit("Preparing narration · %d/%d audio parts received"%[_utterance_receipts.size(),_utterances.size()])
	_maybe_finish_preparation()

func _maybe_finish_preparation() -> void:
	if not _preparing_all or _preparation_queued or state=="paused" or _ready_parts.size()!=_parts.size():return
	_preparation_queued=true
	_finish_preparation.call_deferred(_revision,_serial)

func _finish_preparation(revision: int,serial: int) -> void:
	if revision!=_revision or serial!=_serial:return
	_preparation_queued=false
	if not _preparing_all or state!="preparing" or _ready_parts.size()!=_parts.size():return
	var durations: Array[float]=[]
	for index in _parts.size():
		var receipt: Dictionary=_ready_parts[index]
		durations.append(float(receipt.duration))
	var missing: Array=[]
	if _strict_cue_audio:
		for index in _parts.size():
			if _ready_parts[index].stream==null:
				missing.append({"part":index,"beat":_part_beats[index],"status":_ready_parts[index].status})
		if missing.is_empty():_join_cue_audio()
	_manifest.append({"receipts":_ready_parts.duplicate(true),"durations":durations,"utterances":_utterance_receipts.values().duplicate(true)})
	_request_key=""
	if not missing.is_empty() and not _require_complete_audio:
		_record("speech_cue_fallback",{"segment":segment_index,"failures":missing,"mode":"mixed_audio_caption"})
	if not missing.is_empty() and _require_complete_audio:
		_record("speech_preparation_blocked",{"segment":segment_index,"failures":missing})
		_fail("Narration is incomplete (%d missing audio parts). No narrated playback started. Generate TTS to retry, or Replay captions for a silent preview."%missing.size())
		return
	_next_segment()

## Independently measured cues do not have to sound like separate videos.
## Join compatible PCM clips without an inserted gap. Preserve each measured
## byte boundary and never join across an intentional inspection hold or an
## incompatible mixer format/gain. The manifest owns the joined waveforms.
func _join_cue_audio() -> void:
	var first_index:=0
	while first_index<_parts.size():
		var first: AudioStreamWAV=_ready_parts[first_index].stream
		var end_index:=first_index+1
		var bytes:=first.data.size()
		while end_index<_parts.size():
			if float(_part_pauses[end_index-1])>0.:break
			var candidate: AudioStreamWAV=_ready_parts[end_index].stream
			if candidate.mix_rate!=first.mix_rate or candidate.stereo!=first.stereo or candidate.format!=first.format or candidate.get_meta("teacher_speech_gain",1.)!=first.get_meta("teacher_speech_gain",1.) or bytes+candidate.data.size()>SpeechPlayer.MAX_WAV_BYTES:break
			bytes+=candidate.data.size()
			end_index+=1
		if end_index>first_index+1:
			var merged:=first.duplicate() as AudioStreamWAV
			var pcm:=PackedByteArray()
			var bytes_per_second:=float(first.mix_rate*(4 if first.stereo else 2))
			for index in range(first_index,end_index):
				var receipt: Dictionary=_ready_parts[index]
				var chunk: AudioStreamWAV=receipt.stream
				receipt.stream_offset=float(pcm.size())/bytes_per_second
				receipt.utterance=first_index
				receipt.stream=merged
				pcm.append_array(chunk.data)
			merged.data=pcm
			# Per-cue evidence remains in the utterance receipts, not on a
			# combined stream carrying the first cue's unrelated metadata.
			for field in ["speech_alignment","speech_transcript_verified","speech_parts"]:
				if merged.has_meta(field):merged.remove_meta(field)
		first_index=end_index

func _caption_length(value: String) -> float:return maxf(2.,float(value.length())*.065)

func _build_timeline() -> void:
	_timeline.clear()
	var cursor:=0.
	for index in _manifest.size():
		var pauses: Array=_items[index].speech_options.part_pause_ms
		var durations: Array=_manifest[index].durations
		for part in durations.size():
			var duration:=float(durations[part])
			var hold:=float(pauses[part])*.001 if part<pauses.size() else 0.
			_timeline.append({"segment":index,"part":part,"start":cursor,"duration":duration,"hold":hold})
			cursor+=duration+hold
	timeline_changed.emit(0.,cursor)

## Unlike the transient "preparing" state during an offline seek, this
## remains true throughout asynchronous voice preparation, even while paused.
func speech_preparation_pending() -> bool:
	return _preparing_all

func requires_cue_audio() -> bool:
	return _strict_cue_audio

func timeline_duration() -> float:
	if _timeline.is_empty():return 0.
	var last: Dictionary=_timeline.back()
	return float(last.start)+float(last.duration)+float(last.hold)

func timeline_position() -> float:
	if _timeline.is_empty():return 0.
	if state=="completed":return timeline_duration()
	for entry: Dictionary in _timeline:
		if entry.segment!=segment_index or entry.part!=part_index:continue
		var offset:=_audio_position if _mode=="audio" else _caption_elapsed if _mode=="caption" else float(entry.duration)+float(entry.hold)-_inspection_remaining if _mode=="inspection" else 0.
		return clampf(float(entry.start)+offset,0.,timeline_duration())
	return 0.

func set_speed(value: float) -> bool:
	if not is_finite(value) or value<.65 or value>1.25:return false
	speed=value
	if is_instance_valid(audio):audio.pitch_scale=speed
	if _pitch_effect!=null:_pitch_effect.pitch_scale=1./speed
	timeline_changed.emit(timeline_position(),timeline_duration())
	return true

func seek(seconds: float) -> bool:
	if not is_finite(seconds) or _preparing_all or _timeline.is_empty() or state not in ["playing","paused","completed","canceled"]:return false
	var target:=clampf(seconds,0.,timeline_duration())
	var entry: Dictionary=_timeline.back()
	for candidate: Dictionary in _timeline:
		if target<float(candidate.start)+float(candidate.duration)+float(candidate.hold):entry=candidate;break
	var paused:=state!="playing"
	_seek_generation+=1
	_reconstructing=true
	segment_index=int(entry.segment)
	if not _activate_segment(segment_index):_reconstructing=false;return false
	for index in int(entry.part):
		part_index=index
		var prior: Dictionary=_ready_parts[index]
		if not _apply_current_beat():_reconstructing=false;return false
		var length:=float(_manifest[segment_index].durations[index])
		_sample(length,length,prior.stream!=null)
	part_index=int(entry.part)
	_reconstructing=false
	_seek_offset=clampf(target-float(entry.start),0.,float(entry.duration))
	_seek_paused=paused
	_set_state("preparing")
	_try_play_part()
	if state=="failed":return false
	if target>=float(entry.start)+float(entry.duration):
		_disconnect_audio_finished();audio.stop()
		_mode="inspection"
		_inspection_remaining=maxf(0.,float(entry.start)+float(entry.duration)+float(entry.hold)-target)
		activity.presentation_audio_running=false
	if paused:_set_state("paused");_paused_from="playing"
	_publish_slide()
	timeline_changed.emit(timeline_position(),timeline_duration())
	_record("seek",{"position":target,"segment":segment_index,"part":part_index})
	return true

func replay_prepared() -> bool:
	if _timeline.is_empty() or _preparing_all or (not _offline_replay and not is_instance_valid(client)):return false
	# Do not revive audible speech after disabling speech in the UI.
	if not _offline_replay and delivery.get("provider","")!="kokoro" and (not bool(client.get("tts_enabled")) or not bool(client.get("enabled"))):
		for segment in _manifest:
			if segment.receipts.values().any(func(receipt):return receipt.stream!=null):return false
	_audio_total=0.;_caption_parts=0;_caption_seen.clear()
	_started_ms=Time.get_ticks_msec();_stopped_ms=0
	if not seek(0.):return false
	if state=="paused":resume()
	return true

func skip_seconds(seconds: float) -> bool:
	return seek(timeline_position()+seconds*speed)

## Step one displayed 60 Hz frame without voice, leaving the source clock
## and subtitle at the reconstructed location. No provider request.
func step_frame(direction: int) -> bool:
	if direction not in [-1,1] or _timeline.is_empty() or _preparing_all or state not in ["playing","paused","completed","canceled"]:return false
	var at:=timeline_position()
	if state=="playing":pause()
	return seek(at+float(direction)*speed/60.)

func timeline_markers() -> Array[float]:
	var starts: Array[float]=[]
	var previous:=""
	for entry: Dictionary in _timeline:
		var item: Dictionary=_items[int(entry.segment)]
		var beat:=int(item.slide_document.part_beats[int(entry.part)])
		var key:=str(entry.segment)+":"+str(beat)
		if key!=previous:starts.append(float(entry.start));previous=key
	return starts

func skip_beat(direction: int) -> bool:
	if _timeline.is_empty() or direction==0:return false
	var starts:=timeline_markers()
	var at:=timeline_position()
	if direction>0:
		for start in starts:
			if start>at+.01:return seek(start)
		return seek(timeline_duration())
	for i in range(starts.size()-1,-1,-1):
		if starts[i]<at-.15:return seek(starts[i])
	return seek(0.)

func _apply_current_beat() -> bool:
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	var beat:=int(_part_beats[part_index])
	if int(slide.get("beat_index",-1))!=beat and not Visuals.apply_presentation_beat(activity,beat,_now()):return _fail("The narration’s animation cue could not be applied.")
	return true

func _try_play_part() -> void:
	if _preparing_all or state not in ["preparing","playing"] or _mode!="waiting" or not _ready_parts.has(part_index):return
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	var beat:=int(_part_beats[part_index])
	if not _apply_current_beat():return
	var teacher_action: Dictionary=slide.beats[beat].get("teacher_action",{})
	if not teacher_action.is_empty():_record("teacher_action_preview",{"segment":segment_index,"beat":beat,"action":teacher_action,"physical_action":false})
	var receipt: Dictionary=_ready_parts[part_index]
	var stream: AudioStreamWAV=receipt.stream
	var offset:=_seek_offset
	var pause_after:=_seek_paused
	_seek_offset=0.;_seek_paused=false
	_audio_position=offset
	_audio_duration=float(receipt.get("duration",stream.get_length() if stream!=null else 0.))
	_audio_stream_offset=float(receipt.get("stream_offset",0.))
	_last_audible_sample=offset
	_subtitle_pages=Narration.subtitle_pages(str(_parts[part_index]),subtitle_character_limit)
	_set_state("playing")
	if stream!=null:
		_mode="audio"
		var utterance:=int(receipt.get("utterance",part_index))
		var continuing:=audio.stream==stream and (audio.playing or (_strict_cue_audio and _native_end_due_usec>0)) and _active_utterance==utterance
		_active_utterance=utterance
		audio.pitch_scale=speed
		var gain:=float(stream.get_meta("teacher_speech_gain",1.))
		audio.volume_db=linear_to_db(clampf(gain,.0001,2.)) if is_finite(gain) else 0.
		if not continuing:
			audio.stream=stream
			_disconnect_audio_finished()
			_audio_finished_callback=_audio_finished.bind(_revision,_serial,utterance)
			audio.finished.connect(_audio_finished_callback,CONNECT_ONE_SHOT)
			_native_position=_audio_stream_offset+offset
			_native_progress_usec=Time.get_ticks_usec()
			if _audio_stream_offset+offset<stream.get_length():
				audio.play(_audio_stream_offset+offset)
				_audio_starts+=1
		audio.stream_paused=pause_after
		status_changed.emit("Playing scene %d of %d · visual cue %d of %d"%[segment_index+1,_items.size(),part_index+1,_parts.size()])
	else:
		_mode="caption"
		_caption_elapsed=offset
		_caption_duration=float(receipt.get("duration",_caption_length(str(_parts[part_index]))))
		var part_key:=str(segment_index)+":"+str(part_index)
		if not _caption_seen.has(part_key):
			_caption_seen[part_key]=true
			_caption_parts+=1
			_record("diagnostic_caption" if _offline_replay else "caption_fallback",{"segment":segment_index,"part":part_index,"status":receipt.status,"text":_parts[part_index]})
		status_changed.emit("Offline diagnostic replay · captions follow the exported timing." if _offline_replay else "Voice unavailable (%s). Showing this part with captions; details are in the debug report."%str(receipt.status))
	_sample(offset,_audio_duration if stream!=null else _caption_duration,stream!=null)
	if pause_after:_paused_from="playing";_set_state("paused")
	timeline_changed.emit(timeline_position(),timeline_duration())
	_record("part_started",{"segment":segment_index,"part":part_index,"beat":beat,"mode":_mode,"text":_parts[part_index],"cached":receipt.cached})

func _process(delta: float) -> void:
	if state!="playing":return
	if _mode in ["audio","caption","inspection"]:_displayed_seconds+=maxf(0.,delta)
	if _mode=="audio":
		_advance_audible_cues()
	elif _mode=="caption":
		_caption_elapsed=minf(_caption_duration,_caption_elapsed+maxf(0.,delta)*speed)
		_sample(_caption_elapsed,_caption_duration,false)
		if _caption_elapsed>=_caption_duration:_finish_part()
	elif _mode=="inspection":
		_inspection_remaining=maxf(0.,_inspection_remaining-maxf(0.,delta)*speed)
		if _inspection_remaining<=0.:_advance_part()
	timeline_changed.emit(timeline_position(),timeline_duration())

func _advance_audible_cues() -> void:
	# One native audio stream crosses multiple visual cues without being stopped
	# or requeued. A slow frame may cross several cues; apply all of them in order.
	# A new utterance or an inspection pause has its own native clock.
	var utterance:=_active_utterance
	var serial:=_serial
	var absolute:=maxf(0.,audio.get_playback_position()+speed*(maxf(0.,AudioServer.get_time_since_last_mix())-maxf(0.,AudioServer.get_output_latency())))
	if _strict_cue_audio:
		var now:=Time.get_ticks_usec()
		if _native_end_due_usec>0:
			# Native completion precedes the output-device tail on some drivers.
			# Drain that tail before allowing the next stream/scene to start.
			if now>=_native_end_due_usec:
				_finish_native_audio(serial,utterance)
				return
			absolute=maxf(0.,audio.stream.get_length()-float(_native_end_due_usec-now)*.000001*speed)
		else:
			if not audio.playing:
				if now-_native_progress_usec>2000000:_fail("Narration stopped before its audio endpoint. Generate TTS to retry; playback did not skip the missing part.")
				return
			var raw:=audio.get_playback_position()
			if raw>_native_position+.00001:
				_native_position=raw;_native_progress_usec=now
			elif now-_native_progress_usec>8000000:
				_fail("Narration audio stopped advancing. Generate TTS to retry.");return
			# Do not extrapolate from wall time when the mixer is stalled.
			absolute=maxf(0.,raw-speed*maxf(0.,AudioServer.get_output_latency()))
	for _crossing in MAX_TIMELINE_PARTS:
		if state!="playing" or _mode!="audio" or _active_utterance!=utterance or _serial!=serial:return
		_audio_position=maxf(_audio_position,clampf(absolute-_audio_stream_offset,0.,_audio_duration))
		_sample(_audio_position,_audio_duration,true)
		if absolute+0.00001<_audio_stream_offset+_audio_duration:return
		if _strict_cue_audio and not _continues_current_audio():return # native endpoint owns the last cue
		_finish_part()

func _sample(seconds: float,duration: float,audible: bool) -> void:
	if audible and not _reconstructing:
		_audio_total+=maxf(0.,seconds-_last_audible_sample)
		_last_audible_sample=maxf(_last_audible_sample,seconds)
	if not _reconstructing:
		var caption:=Narration.subtitle_at(_subtitle_pages,seconds,duration)
		if caption!=_last_subtitle:
			_last_subtitle=caption
			subtitle_changed.emit(caption)
	var sample:={"serial":_serial,"part_index":part_index,"mode":"audio" if audible else "caption","clock_source":"audio_mixer" if audible else "caption_visible_time","part_seconds":seconds,"part_duration_seconds":duration,"audible":audible,"paused":false}
	Visuals.speech_clock(activity,sample,_now())
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	var beat: Dictionary=slide.beats[int(_part_beats[part_index])]
	var windows: Dictionary=beat.get("animation_windows",{})
	var players: Dictionary=activity.get("presentation_playbacks",{})
	var fraction:=Storyboard.part_fraction(_parts,_part_beats,part_index,seconds/maxf(duration,.001),_manifest[segment_index].durations if segment_index<_manifest.size() else []) if not windows.is_empty() else 0.
	# A timed scene follows the measured narration fraction. The ordinary
	# clock still drives scenes without windows (including cyclic demos).
	for id in windows:
		if not players.has(id):continue
		var player: RefCounted=players[id]
		player.playing=false
		var range_value: Array=windows[id]
		player.seek(lerpf(float(range_value[0]),float(range_value[1]),fraction),_scene_presentation_seconds(seconds))
	Visuals.advance(activity,_now(),false,true)
	for id in players:
		if windows.has(id):continue
		var player: RefCounted=players[id]
		player.seek(float(player.clock),_scene_presentation_seconds(seconds))
	_publish_slide()

func _scene_presentation_seconds(part_seconds: float) -> float:
	# Active neutral presentation time: an explicit inspection hold freezes
	# the demonstration and must not produce a simulation jump afterwards.
	var value:=part_seconds
	if segment_index<0 or segment_index>=_manifest.size():return value
	var durations: Array=_manifest[segment_index].durations
	for index in mini(part_index,durations.size()):
		value+=float(durations[index])
	return value

func _audio_finished(revision: int,serial: int,utterance: int) -> void:
	if revision!=_revision or serial!=_serial or utterance!=_active_utterance or _mode!="audio":return
	# The audio thread can finish immediately before a user pauses the main
	# thread. Retain that endpoint instead of losing it or replaying the tail.
	if state=="paused" and _paused_from=="playing":
		_pending_audio_finish={"revision":revision,"serial":serial,"utterance":utterance}
		return
	if state!="playing":return
	if _strict_cue_audio:
		if _native_end_due_usec==0:_native_end_due_usec=Time.get_ticks_usec()+int(clampf(AudioServer.get_output_latency(),0.,1.)*1000000.)
		return
	_finish_native_audio(serial,utterance)

func _finish_native_audio(serial: int,utterance: int) -> void:
	# Native finish may arrive after a stalled frame, before every interior cue
	# was sampled. Complete those visual cues without replaying the finished PCM.
	for _crossing in MAX_TIMELINE_PARTS:
		if state!="playing" or _mode!="audio" or _active_utterance!=utterance or _serial!=serial:return
		_audio_position=_audio_duration
		_sample(_audio_duration,_audio_duration,true)
		_finish_part(true)

func _continues_current_audio() -> bool:
	var next: Dictionary=_ready_parts.get(part_index+1,{})
	var current: Dictionary=_ready_parts.get(part_index,{})
	return _mode=="audio" and not next.is_empty() and next.get("stream")!=null and next.get("stream")==current.get("stream") and int(next.get("utterance",-1))==_active_utterance and (part_index>=_part_pauses.size() or float(_part_pauses[part_index])==0.)

func _finish_part(stream_finished:=false) -> void:
	_record("part_finished",{"segment":segment_index,"part":part_index,"mode":_mode,"audio_seconds":_audio_duration if _mode=="audio" else 0.})
	var next: Dictionary=_ready_parts.get(part_index+1,{})
	if _continues_current_audio():
		if stream_finished:
			# Keep the ended stream assigned, but do not start it again while
			# reconstructing unobserved interior cues at the native endpoint.
			part_index+=1
			if not _apply_current_beat():return
			_audio_stream_offset=float(next.stream_offset)
			_audio_duration=float(next.duration)
			_audio_position=0.;_last_audible_sample=0.
			_subtitle_pages=Narration.subtitle_pages(str(_parts[part_index]),subtitle_character_limit)
		else:_advance_part(true)
		return
	_disconnect_audio_finished()
	audio.stop()
	activity.presentation_audio_running=false
	_publish_slide()
	_inspection_remaining=float(_part_pauses[part_index])*.001 if part_index<_part_pauses.size() else 0.
	if _inspection_remaining>0.:
		_mode="inspection"
		status_changed.emit("Inspecting the animation before the next explanation…")
	else:_advance_part()

func _advance_part(continuous:=false) -> void:
	part_index+=1
	if part_index>=_parts.size():
		_next_segment()
		return
	_mode="waiting"
	if not continuous:
		_set_state("preparing")
		status_changed.emit("Preparing narration %d of %d…"%[part_index+1,_parts.size()])
	_try_play_part()

func set_paused(value: bool) -> void:
	if value:
		if state not in ["preparing","playing"]:return
		_paused_from=state
		audio.stream_paused=true
		activity.presentation_audio_running=false
		_set_state("paused")
		_publish_slide()
		status_changed.emit("Paused")
		_record("paused",{"segment":segment_index,"part":part_index})
	elif state=="paused":
		_native_progress_usec=Time.get_ticks_usec()
		audio.stream_paused=false
		_set_state(_paused_from)
		status_changed.emit("Resumed" if state=="playing" else "Waiting for narration…")
		_record("resumed",{"segment":segment_index,"part":part_index})
		if not _pending_audio_finish.is_empty():
			var endpoint:=_pending_audio_finish.duplicate()
			_pending_audio_finish.clear()
			_audio_finished(int(endpoint.revision),int(endpoint.serial),int(endpoint.utterance))
			return
		if _preparing_all:_maybe_finish_preparation()
		else:_try_play_part()

func pause() -> void:set_paused(true)
func resume() -> void:set_paused(false)

func stop() -> void:
	_revision+=1
	_request_key=""
	_preparing_all=false;_preparation_queued=false
	_disconnect_audio_finished()
	if is_instance_valid(audio):audio.stop();audio.stream_paused=false;audio.stream=null
	if is_instance_valid(synth):synth.cancel(_room)
	activity.presentation_audio_running=false
	_mode=""
	if state in ["preparing","playing","paused"]:
		_stopped_ms=Time.get_ticks_msec()
		_set_state("canceled")
		status_changed.emit("Playback stopped")
		_record("playback_stopped",{"segment":segment_index,"part":part_index})
		_publish_slide()
	subtitle_changed.emit("")

func _complete() -> void:
	_mode=""
	activity.presentation_audio_running=false
	_stopped_ms=Time.get_ticks_msec()
	_set_state("completed")
	_publish_slide()
	status_changed.emit("Finished · %d part(s) used captions because speech was unavailable. See the debug report."%_caption_parts if _caption_parts>0 else "Finished · Replay reuses the prepared animation and voice.")
	_record("playback_completed",{"audio_seconds":_audio_total,"caption_parts":_caption_parts,"cache_hits":_cache_hits})
	timeline_changed.emit(timeline_duration(),timeline_duration())
	finished.emit()

func _fail(message: String) -> bool:
	stop()
	_stopped_ms=Time.get_ticks_msec()
	_set_state("failed")
	status_changed.emit(message)
	_record("playback_failed",{"error":message})
	return false

func _publish_slide() -> void:
	if _reconstructing:return
	var index:=mini(segment_index,_items.size()-1)
	var slide:=BoardState.visible_slide(activity,index)
	if slide.is_empty():return
	# This local UI receives every actual audio sample, so its canvases must not
	# extrapolate on a second independent frame clock between these snapshots.
	for checkpoint: Dictionary in slide.get("animation_states",{}).values():checkpoint.playing=false
	slide_changed.emit(slide)

func _set_state(value: String) -> void:
	if state==value:return
	state=value
	state_changed.emit(state)

func _disconnect_audio_finished() -> void:
	_pending_audio_finish.clear()
	_native_end_due_usec=0
	if is_instance_valid(audio) and _audio_finished_callback.is_valid() and audio.finished.is_connected(_audio_finished_callback):audio.finished.disconnect(_audio_finished_callback)
	_audio_finished_callback=Callable()

func _part_signature(text: String) -> String:
	return Synth.part_signature(text,delivery)

func _cache_part(text: String,stream: AudioStreamWAV) -> void:
	var key:=_part_signature(text)
	if stream.data.size()>MAX_AUDIO_CACHE_BYTES:return
	if _audio_cache.has(key):
		_cache_bytes-=_audio_cache[key].data.size()
		_cache_order.erase(key)
	_audio_cache[key]=stream
	_cache_order.append(key)
	_cache_bytes+=stream.data.size()
	while _cache_order.size()>MAX_AUDIO_CACHE_PARTS or _cache_bytes>MAX_AUDIO_CACHE_BYTES:
		var oldest: String=_cache_order.pop_front()
		_cache_bytes-=_audio_cache[oldest].data.size()
		_audio_cache.erase(oldest)

func _record(event: String,details: Dictionary) -> void:
	var safe: Dictionary=DebugLog.safe(details)
	_outcomes.append({"event":event,"elapsed_ms":maxi(0,Time.get_ticks_msec()-_started_ms),"details":safe})
	while _outcomes.size()>MAX_OUTCOMES:_outcomes.pop_front()
	diagnostic.emit(event,safe)

func report_snapshot() -> Dictionary:
	return DebugLog.safe({"state":state,"segment_index":segment_index,"segments":_items.size(),"part_index":part_index,"parts":_parts.size(),"mode":_mode,
		"validation":validation_snapshot(),
		"speed":speed,"provider":delivery.get("provider",""),"model":delivery.get("model",""),"voice":delivery.get("voice",""),
		"speed_control":"neutral synthesis + local playback rate + isolated pitch compensation","playback_pitch":speed,"timeline_position":timeline_position(),"timeline_duration":timeline_duration(),"timeline":_timeline,"effective_playback_rate":speed,"prepared_audio_bytes":_prepared_bytes,
		"speech_chunking":"independently rendered cues joined by measured PCM boundaries" if _strict_cue_audio else "continuous utterances independent of visual cues","audio_stream_starts":_audio_starts,"cue_alignment":"independent PCM cue boundaries" if _strict_cue_audio else "provider timestamps when supplied; otherwise estimates within measured utterance duration","subtitle_alignment":"estimated within each visual cue; no precise word timestamps claimed","utterances":_manifest.map(func(value):return value.get("utterances",[])),
		"audio_seconds":_audio_position,"audio_duration_seconds":_audio_duration,"completed_audio_seconds":_audio_total,"caption_parts":_caption_parts,"actual_displayed_seconds":_displayed_seconds,"offline_diagnostic":_offline_replay,"timing_source":"exported_timeline_without_audio" if _offline_replay else "measured_prepared_audio_and_caption_estimates",
		"elapsed_ms":maxi(0,(_stopped_ms if _stopped_ms>0 else Time.get_ticks_msec())-_started_ms) if _started_ms>0 else 0,
		"cache_hits":_cache_hits,"cached_parts":_audio_cache.size(),"cache_bytes":_cache_bytes,"outcomes":_outcomes,
		"speech":synth.diagnostics() if is_instance_valid(synth) and not _items.is_empty() else {}})

## This layer certifies the evidence that exists. Measured PCM length cannot
## certify intelligibility, an exact transcript, or precise internal word times.
func validation_snapshot() -> Dictionary:
	var expected:=0
	var cues:=0
	for item in _items:
		expected+=item.speech_utterances.size()
		cues+=item.speech_options.presentation_parts.size()
	var utterances: Array=[]
	for item in _manifest:utterances.append_array(item.get("utterances",[]))
	var measured:=0
	var aligned:=0
	var verified:=0
	var failures: Array=[]
	for item: Dictionary in utterances:
		if item.get("audio",false):measured+=1
		else:failures.append({"status":item.get("status","audio_unavailable"),"parts":item.get("parts",[])})
		if item.get("alignment_measured",false):aligned+=1
		if item.get("transcript_verification","")=="verified_by_provider":verified+=1
	var status:="pending"
	var audio_status:="preparing" if not _items.is_empty() else "not_started"
	if _offline_replay:status="unavailable";audio_status="offline_without_audio"
	elif state=="failed":status="failed";audio_status="failed"
	elif expected>0 and utterances.size()==expected:
		if measured==expected:status="passed";audio_status="completed_measured_pcm" if state=="completed" else "prepared_measured_pcm"
		else:status="unavailable" if failures.all(func(value):return value.status=="speech_disabled") else "failed";audio_status="mixed_audio_caption" if measured>0 else "caption_only"
	var test_endpoint: Variant=client.get("_test_base") if is_instance_valid(client) else null
	var provenance:="local_http_fixture" if test_endpoint is String and not test_endpoint.is_empty() and delivery.get("provider","")!="kokoro" else "provider_response" if measured>0 else "no_audio"
	var limitations: Array[String]=[]
	if measured>aligned and not _strict_cue_audio:limitations.append("Internal visual-cue boundaries are estimated within the measured utterance duration; precise spoken-word timestamps are unavailable.")
	if _strict_cue_audio:limitations.append("Visual cue endpoints use individual PCM lengths; precise timing of words within a cue remains unavailable.")
	if verified<expected:limitations.append("The produced audio transcript has not been independently verified; preserving the requested input does not prove that the provider spoke every word.")
	limitations.append("Subtitle pages use estimated timing within their current cue.")
	if provenance=="local_http_fixture":limitations.append("Deterministic local HTTP audio fixtures verify scheduling and clocks, not real provider speech quality.")
	if _offline_replay:limitations.append("This diagnostic replay contains no audio and cannot verify a new speech delivery.")
	return {"status":status,"evidence":{"audio_status":audio_status,"utterances_expected":expected,"utterances_prepared":utterances.size(),"measured_pcm_utterances":measured,"visual_cues":cues,"input_contract":"exact narration words in original order, whitespace normalized","cue_alignment":"independent_pcm_boundaries" if _strict_cue_audio and expected>0 and measured==expected else "provider_character_timestamps" if expected>0 and aligned==expected else "estimated_within_measured_utterance" if measured>0 else "caption_estimate","transcript_verification":"verified_by_provider" if expected>0 and verified==expected else "unavailable","subtitle_alignment":"estimated_within_current_cue","audio_provenance":provenance,"native_audio_starts":_audio_starts,"playback_completed":state=="completed","offline_diagnostic":_offline_replay,"failures":failures},"limitations":limitations}

func diagnostic_items() -> Array:
	return _items.duplicate(true)

func diagnostic_timeline() -> Dictionary:
	var segments: Array=[]
	for index in _items.size():
		var item: Dictionary=_items[index]
		var part_values: Array=[]
		var beat_values: Array=[]
		beat_values.resize(item.slide_document.beats.size());beat_values.fill(0.)
		var audio_parts:=0
		var duration:=0.
		for part in item.speech_options.presentation_parts.size():
			var value:=_caption_length(str(item.speech_options.presentation_parts[part]))
			if index<_manifest.size() and part<_manifest[index].durations.size():
				value=float(_manifest[index].durations[part])
				if _manifest[index].receipts.get(part,{}).get("stream")!=null:audio_parts+=1
			part_values.append(value)
			var hold:=float(item.speech_options.part_pause_ms[part])*.001
			duration+=value+hold
			beat_values[int(item.slide_document.part_beats[part])]+=value+hold
		var timing_source:="measured_prepared_audio" if audio_parts==part_values.size() else "mixed_audio_caption" if audio_parts>0 else "representative_estimate"
		if _offline_replay and index<_manifest.size():timing_source=str(_manifest[index].get("timing_source",timing_source))
		var utterances: Array=_manifest[index].get("utterances",[]) if index<_manifest.size() else []
		segments.append({"scene_id":item.get("scene_id","scene_%d"%(index+1)),"part_durations":part_values,"part_beats":item.slide_document.part_beats.duplicate(),"part_pauses_ms":item.speech_options.part_pause_ms.duplicate(),"beat_durations":beat_values,"duration":duration,"timing_source":timing_source,"utterances":utterances.duplicate(true),"cue_alignment_source":"independent_pcm_boundaries" if _strict_cue_audio and audio_parts==part_values.size() else "provider_character_timestamps" if not utterances.is_empty() and utterances.all(func(value):return value.get("alignment_measured",false)) else "estimated_within_measured_utterance" if audio_parts>0 else "caption_estimate","transcript_verification":"verified_by_provider" if not utterances.is_empty() and utterances.all(func(value):return value.get("transcript_verification","")=="verified_by_provider") else "unavailable"})
	return {"schema_version":1,"clock":"neutral_audio_timeline_seconds","simulation_clock":"active_neutral_narration_seconds_excluding_inspection_holds","playback_rate":speed,"segments":segments,"parts":_timeline.duplicate(true),"duration":timeline_duration(),"position_at_export":timeline_position(),"state_at_export":state,"actual_displayed_seconds":_displayed_seconds,"audio_included":false}

func _now() -> float:return float(Time.get_ticks_msec())*.001

func _exit_tree() -> void:
	stop()
	_audio_cache.clear();_cache_order.clear();_cache_bytes=0
	_manifest.clear();_timeline.clear()
	var index:=AudioServer.get_bus_index(_voice_bus)
	if index>0:AudioServer.remove_bus(index)
