extends Node
## UI-only presentation of the production slide and verified speech pipeline.
## The audible PCM clock owns all motion; provider latency never advances it.
signal slide_changed(slide: Dictionary)
signal subtitle_changed(text: String)
signal status_changed(message: String)
signal state_changed(value: String)
signal finished
signal diagnostic(event: String,details: Dictionary)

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
		audio.bus=Mixer.NPC_BUS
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

func start(minisegments: Array,requested_speed: float=.85) -> bool:
	stop()
	_ensure_nodes()
	_items.clear()
	_outcomes.clear()
	_parts.clear();_part_beats.clear();_part_pauses.clear();_ready_parts.clear()
	activity.clear();delivery.clear()
	segment_index=-1;part_index=-1
	_audio_position=0.;_audio_duration=0.;_caption_elapsed=0.;_caption_duration=0.;_inspection_remaining=0.
	_audio_total=0.;_caption_parts=0;_cache_hits=0
	_started_ms=Time.get_ticks_msec();_stopped_ms=0
	if not is_instance_valid(client) or not is_finite(requested_speed) or requested_speed<.65 or requested_speed>1.25:
		return _fail("The speech service or speaking speed is unavailable.")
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
		if slide.beats.any(func(beat):return beat.has("animation_windows")):
			if not slide.elements.all(func(element):return element is Dictionary) or not Storyboard.window_errors(slide).is_empty():
				return _fail("The prepared storyboard contains an invalid animation timing window.")
		var options:=Runtime.presentation_speech_options(slide,narration)
		if options.is_empty():return _fail("The prepared narration does not match its animation cues.")
		_items.append({"slide_document":slide.duplicate(true),"narration":narration,"speech_options":options})
	speed=requested_speed
	_configure_provider()
	delivery=_voice_delivery()
	segment_index=-1
	_record("playback_started",{"segments":_items.size(),"speed":speed,"provider":delivery.get("provider","openai"),"model":delivery.get("model",""),"voice":delivery.get("voice","")})
	_set_state("preparing")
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
	result.speed=speed
	result.instructions="Read the supplied explanation exactly once, preserving all words, numbers, qualifiers and units. Use a clear, patient educational voice at approximately %.2f times ordinary speaking speed. %s Never add introductions, conclusions or spoken stage directions."%[speed,"Speak a little slower, with natural brief pauses between ideas." if speed<1. else "Use a natural, clearly articulated pace."]
	result.projection="normal"
	result.character_id="animation_world_narrator"
	result.lecture_parts=true
	return result

func _next_segment() -> void:
	if state not in ["preparing","playing"]:return
	if segment_index+1>=_items.size():
		_complete()
		return
	segment_index+=1
	_disconnect_audio_finished()
	audio.stop();audio.stream=null;audio.stream_paused=false
	_serial+=1
	part_index=0
	_ready_parts.clear()
	_mode="waiting"
	_audio_position=0.;_audio_duration=0.
	var item: Dictionary=_items[segment_index]
	var slide: Dictionary=item.slide_document.duplicate(true)
	# A fresh run may keep the source title/ID but contain different geometry.
	# Force the renderer to install exactly this compiled document on each run.
	slide.id=str(slide.get("id","animation"))+":preview:"+_room+":"+str(_revision)+":"+str(segment_index)
	slide.segment=segment_index
	slide.automatic=true
	slide.prepared_direct=true
	activity={"phase":"lesson"}
	if not Visuals.prepare_presentation(activity,slide,_now()):
		_fail("The prepared animation could not be loaded.")
		return
	# The UI previews prepared labels directly. A classroom's pending physical
	# writing reservation would otherwise hide them forever without an actor.
	for beat in slide.beats.size():activity.presentation_teacher_action_results[beat]={"mode":"ui_preview","physical_action":false}
	_parts=item.speech_options.presentation_parts.duplicate()
	_part_beats=slide.part_beats.duplicate()
	_part_pauses=item.speech_options.part_pause_ms.duplicate()
	_publish_slide()
	subtitle_changed.emit("")
	_set_state("preparing")
	status_changed.emit("Preparing voice for segment %d of %d…"%[segment_index+1,_items.size()])
	var speech_enabled: bool=delivery.get("provider","")=="kokoro" or (bool(client.get("tts_enabled")) and bool(client.get("enabled")))
	var all_cached: bool=speech_enabled
	for index in _parts.size():
		if not speech_enabled:
			_ready_parts[index]={"stream":null,"status":"speech_disabled","cached":false}
			continue
		var signature:=_part_signature(str(_parts[index]))
		var stream: AudioStreamWAV=_audio_cache.get(signature)
		if stream==null:all_cached=false
		else:
			_ready_parts[index]={"stream":stream,"status":"ok","cached":true}
			_cache_hits+=1
	_request_key=JSON.stringify([_room,_revision,_serial,_parts,delivery]).sha256_text()
	if not speech_enabled:
		_record("speech_unavailable",{"status":"speech_disabled","segment":segment_index})
	elif not all_cached:
		var options:=delivery.duplicate(true)
		options.presentation_parts=_parts.duplicate()
		var status: String=synth.request(_room,_serial,"animation_world_narrator",item.narration,_request_key,3,options)
		if status not in ["queued","duplicate"]:
			_record("speech_unavailable",{"status":status,"segment":segment_index})
			for index in _parts.size():
				if not _ready_parts.has(index):_ready_parts[index]={"stream":null,"status":status,"cached":false}
	else:_record("speech_replay_cached",{"segment":segment_index,"parts":_parts.size()})
	_try_play_part()

func _speech_part_completed(room: String,serial: int,key: String,stream: AudioStreamWAV,status: String,index: int,total: int,text: String) -> void:
	if not _current_request(room,serial,key):return
	if total!=_parts.size() or index<0 or index>=_parts.size() or text!=str(_parts[index]):
		_fail("The speech provider returned mismatched narration boundaries.")
		return
	_accept_part(index,stream,status)

func _speech_completed(room: String,serial: int,key: String,stream: AudioStreamWAV,status: String) -> void:
	if not _current_request(room,serial,key):return
	if _parts.size()==1:
		_accept_part(0,stream,status)
	else:
		# The synth publishes each verified/failure receipt before completion.
		# A cancellation or malformed provider response must not leave a wait.
		for index in _parts.size():
			if not _ready_parts.has(index):_ready_parts[index]={"stream":null,"status":status,"cached":false}
		_try_play_part()

func _current_request(room: String,serial: int,key: String) -> bool:
	return is_inside_tree() and room==_room and serial==_serial and key==_request_key and state in ["preparing","playing","paused"]

func _accept_part(index: int,stream: AudioStreamWAV,status: String) -> void:
	if _ready_parts.has(index):return
	if stream!=null and not SpeechPlayer.valid_stream(stream):stream=null;status="invalid_audio"
	_ready_parts[index]={"stream":stream,"status":status,"cached":false}
	if stream!=null:_cache_part(str(_parts[index]),stream)
	_record("speech_part_ready",{"segment":segment_index,"part":index,"status":status,"audio":stream!=null,"duration_seconds":stream.get_length() if stream!=null else 0.})
	_try_play_part()

func _try_play_part() -> void:
	if state not in ["preparing","playing"] or _mode!="waiting" or not _ready_parts.has(part_index):return
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	var beat:=int(_part_beats[part_index])
	if int(slide.get("beat_index",-1))!=beat and not Visuals.apply_presentation_beat(activity,beat,_now()):
		_fail("The narration's animation cue could not be applied.")
		return
	var teacher_action: Dictionary=slide.beats[beat].get("teacher_action",{})
	if not teacher_action.is_empty():_record("teacher_action_preview",{"segment":segment_index,"beat":beat,"action":teacher_action,"physical_action":false})
	var receipt: Dictionary=_ready_parts[part_index]
	var stream: AudioStreamWAV=receipt.stream
	_audio_position=0.
	_audio_duration=stream.get_length() if stream!=null else 0.
	subtitle_changed.emit(str(_parts[part_index]))
	_set_state("playing")
	if stream!=null:
		_mode="audio"
		audio.stream=stream
		audio.pitch_scale=1.0
		var gain:=float(stream.get_meta("teacher_speech_gain",1.))
		audio.volume_db=linear_to_db(clampf(gain,.0001,2.)) if is_finite(gain) else 0.
		_disconnect_audio_finished()
		_audio_finished_callback=_audio_finished.bind(_revision,_serial,part_index)
		audio.finished.connect(_audio_finished_callback,CONNECT_ONE_SHOT)
		audio.play()
		status_changed.emit("Playing segment %d of %d · narration %d of %d"%[segment_index+1,_items.size(),part_index+1,_parts.size()])
	else:
		_mode="caption"
		_caption_parts+=1
		_caption_elapsed=0.
		_caption_duration=maxf(2.,float(str(_parts[part_index]).length())*.065/speed)
		status_changed.emit("Voice unavailable (%s). Showing this part with captions; details are in the debug report."%str(receipt.status))
		_record("caption_fallback",{"segment":segment_index,"part":part_index,"status":receipt.status,"text":_parts[part_index]})
	_sample(0.,_audio_duration if stream!=null else _caption_duration,stream!=null)
	_record("part_started",{"segment":segment_index,"part":part_index,"beat":beat,"mode":_mode,"text":_parts[part_index],"cached":receipt.cached})

func _process(delta: float) -> void:
	if state!="playing":return
	if _mode=="audio":
		var position:=clampf(audio.get_playback_position()+maxf(0.,AudioServer.get_time_since_last_mix())-maxf(0.,AudioServer.get_output_latency()),0.,_audio_duration)
		_audio_position=maxf(_audio_position,position)
		_sample(_audio_position,_audio_duration,true)
	elif _mode=="caption":
		_caption_elapsed=minf(_caption_duration,_caption_elapsed+maxf(0.,delta))
		_sample(_caption_elapsed,_caption_duration,false)
		if _caption_elapsed>=_caption_duration:_finish_part()
	elif _mode=="inspection":
		_inspection_remaining=maxf(0.,_inspection_remaining-maxf(0.,delta))
		if _inspection_remaining<=0.:_advance_part()

func _sample(seconds: float,duration: float,audible: bool) -> void:
	var sample:={"serial":_serial,"part_index":part_index,"mode":"audio" if audible else "caption","clock_source":"audio_mixer" if audible else "caption_visible_time","part_seconds":seconds,"part_duration_seconds":duration,"audible":audible,"paused":false}
	Visuals.speech_clock(activity,sample,_now())
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	var beat: Dictionary=slide.beats[int(_part_beats[part_index])]
	var windows: Dictionary=beat.get("animation_windows",{})
	var players: Dictionary=activity.get("presentation_playbacks",{})
	var fraction:=Storyboard.part_fraction(_parts,_part_beats,part_index,seconds/maxf(duration,.001)) if not windows.is_empty() else 0.
	# A timed scene follows the measured narration fraction. The ordinary
	# clock still drives scenes without windows (including cyclic demos).
	for id in windows:
		if not players.has(id):continue
		var player: RefCounted=players[id]
		player.playing=false
		var range_value: Array=windows[id]
		player.seek(lerpf(float(range_value[0]),float(range_value[1]),fraction))
	Visuals.advance(activity,_now(),false,true)
	_publish_slide()

func _audio_finished(revision: int,serial: int,index: int) -> void:
	if revision!=_revision or serial!=_serial or index!=part_index or state!="playing" or _mode!="audio":return
	_audio_position=_audio_duration
	_sample(_audio_duration,_audio_duration,true)
	_audio_total+=_audio_duration
	_finish_part()

func _finish_part() -> void:
	_record("part_finished",{"segment":segment_index,"part":part_index,"mode":_mode,"audio_seconds":_audio_duration if _mode=="audio" else 0.})
	_disconnect_audio_finished()
	audio.stop()
	activity.presentation_audio_running=false
	_publish_slide()
	_inspection_remaining=float(_part_pauses[part_index])*.001 if part_index<_part_pauses.size() else 0.
	if _inspection_remaining>0.:
		_mode="inspection"
		status_changed.emit("Inspecting the animation before the next explanation…")
	else:_advance_part()

func _advance_part() -> void:
	part_index+=1
	if part_index>=_parts.size():
		_next_segment()
		return
	_mode="waiting"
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
		audio.stream_paused=false
		_set_state(_paused_from)
		status_changed.emit("Resumed" if state=="playing" else "Waiting for narration…")
		_record("resumed",{"segment":segment_index,"part":part_index})
		_try_play_part()

func pause() -> void:set_paused(true)
func resume() -> void:set_paused(false)

func stop() -> void:
	_revision+=1
	_request_key=""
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
	finished.emit()

func _fail(message: String) -> bool:
	stop()
	_stopped_ms=Time.get_ticks_msec()
	_set_state("failed")
	status_changed.emit(message)
	_record("playback_failed",{"error":message})
	return false

func _publish_slide() -> void:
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
	var instruction_speed: bool=Models.verified_family(str(delivery.get("model",""))) in Models.LIVE+Models.REALTIME+["gpt-audio-1.5"]
	return DebugLog.safe({"state":state,"segment_index":segment_index,"segments":_items.size(),"part_index":part_index,"parts":_parts.size(),"mode":_mode,
		"speed":speed,"provider":delivery.get("provider",""),"model":delivery.get("model",""),"voice":delivery.get("voice",""),
		"speed_control":"spoken performance instruction" if instruction_speed else "synthesis speed parameter","playback_pitch":1.,
		"audio_seconds":_audio_position,"audio_duration_seconds":_audio_duration,"completed_audio_seconds":_audio_total,"caption_parts":_caption_parts,
		"elapsed_ms":maxi(0,(_stopped_ms if _stopped_ms>0 else Time.get_ticks_msec())-_started_ms) if _started_ms>0 else 0,
		"cache_hits":_cache_hits,"cached_parts":_audio_cache.size(),"cache_bytes":_cache_bytes,"outcomes":_outcomes,
		"speech":synth.diagnostics() if is_instance_valid(synth) else {}})

func _now() -> float:return float(Time.get_ticks_msec())*.001

func _exit_tree() -> void:
	stop()
	_audio_cache.clear();_cache_order.clear();_cache_bytes=0
