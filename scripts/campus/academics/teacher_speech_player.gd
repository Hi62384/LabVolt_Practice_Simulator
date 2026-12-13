extends Node
## Ordered utterance playback. Generation, hearing and lecture progress are separate.
signal utterance_started(channel: String, serial: int)
signal playback_started(room: String, serial: int, at_ms: int)
signal utterance_finished(channel: String, serial: int, delivered: bool)
signal channel_paused(channel: String)
signal channel_resumed(channel: String)
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const Face=preload("res://scripts/campus/academics/character_face.gd")
const Mixer=preload("res://scripts/campus/voice/audio_voice_mixer.gd")
const LiveBuffer=preload("res://scripts/campus/voice/realtime_speech_buffer.gd")
var live_buffers: Dictionary={}
var recent_streaming_diagnostics: Array[Dictionary]=[]
var recent_outcomes: Array[Dictionary]=[]
var recent_speech_gaps: Array[Dictionary]=[]
const MAX_GAP_RECORDS:=128
const MAX_LIVE_BUFFERS:=8
const MAX_QUEUED:=24
const MAX_TEXT:=Speech.MAX_TEXT
const MAX_SEGMENTS:=Speech.MAX_SEGMENTS
const MAX_CACHED:=32
const MAX_CACHE_BYTES:=64_000_000
const MAX_WAV_BYTES:=16_000_000
const Continuity=preload("res://scripts/campus/academics/speech_continuity.gd")
const MAX_UTTERANCE_SEGMENT_BYTES:=64_000_000
const WAIT_MS:=120000
const COMPLETION_DISPATCH_GRACE_MS:=750
const GAIN_META:="teacher_speech_gain"
var last_serial: Dictionary={}
var cancel_revisions: Dictionary={}
var cancelled_serials: Dictionary={}
var presentation_results: Dictionary={}
var active: Dictionary={}
var queued: Dictionary={}
var awaiting: Dictionary={}
var suspended: Dictionary={}
var interruption_holds: Dictionary={}
# Each entry belongs to a specific utterance, not a room-wide pause. A
# question can interrupt the utterance without blocking its answer.
var annotation_boundaries: Dictionary={}

func set_annotation_boundary(channel: String,serial: int,last_part: int,held: bool) -> void:
	if serial<=0:return
	var key:=channel+"|"+str(serial)
	if held:
		if not was_cancelled(channel,serial) and not presentation_results.has(key):annotation_boundaries[key]=last_part
		_limit_active_continuity(channel,serial)
	else:annotation_boundaries.erase(key)

func _annotation_blocked(channel: String,item: Dictionary) -> bool:
	var key:=channel+"|"+str(item.serial)
	return annotation_boundaries.has(key) and int(item.get("segment_index",0))>int(annotation_boundaries[key])

func _continuous_playback_source(channel: String,item: Dictionary) -> AudioStreamWAV:
	var stream: AudioStreamWAV=item.get("stream")
	var source:=Continuity.source(stream)
	if stream==null or not stream.has_meta(Continuity.META):return source
	var current:=int(item.get("segment_index",0))
	var last:=int(annotation_boundaries.get(channel+"|"+str(item.serial),MAX_SEGMENTS))
	var pauses: Array=item.options.get("part_pause_ms",[])
	for index in range(current,pauses.size()):
		if int(pauses[index])>0:last=mini(last,index);break
	var final: AudioStreamWAV=item.get("segments",{}).get(last,{}).get("stream")
	if last<current or final==null or Continuity.source(final)!=source:return source
	var frame_bytes:=4 if source.stereo else 2
	var end:=roundi((Continuity.offset(final)+final.get_length())*source.mix_rate)*frame_bytes
	if end<=0 or end>=source.data.size():return source
	# A declared inspection boundary also bounds the native stream. The audio
	# thread cannot speak through it while the game/render thread is stalled.
	var prefix:=source.duplicate() as AudioStreamWAV
	prefix.remove_meta(Continuity.META);prefix.remove_meta(Continuity.PARENT);prefix.remove_meta(Continuity.OFFSET)
	prefix.data=source.data.slice(0,end)
	return prefix

func _limit_active_continuity(channel: String,serial: int) -> void:
	var state: Dictionary=active.get(channel,{})
	if state.is_empty() or int(state.serial)!=serial or state.has("live_buffer"):return
	var player: AudioStreamPlayer3D=state.get("player")
	var limited:=_continuous_playback_source(channel,state.item)
	if not is_instance_valid(player) or limited==null or limited.get_length()>=player.stream.get_length():return
	var position:=player.get_playback_position()
	var was_paused:=player.stream_paused
	player.stream=limited
	if simulation_paused_at<0:
		player.play(minf(position,maxf(0.,limited.get_length()-.0001)))
		player.stream_paused=was_paused
signal utterance_lifecycle(channel: String,serial: int,stage: String,details: Dictionary)
var subtitles: Dictionary={}
var presentations: Dictionary={}
var cached: Dictionary={}
var cache_order: Array[String]=[]
var cache_bytes:=0
var subtitle_layer: CanvasLayer
var speech_enabled:=true
var subtitles_enabled:=true
var subtitle_layout_clock:=0.
var subtitle_winner:=""
var subtitle_tracks: Dictionary={}
var subtitle_challenger:=""
var subtitle_challenger_since:=0
var simulation_paused_at:=-1
var simulation_pause_elapsed:=0
var paused_completions: Dictionary={}
const SUBTITLE_MIN_DB:=-42.
const SUBTITLE_OFF_DB:=-46.
const SUBTITLE_SWITCH_DB:=3.
const SUBTITLE_ON_MS:=250
const SUBTITLE_OFF_MS:=500
const SUBTITLE_SWITCH_MS:=300

func configure(speech: bool,captions: bool) -> void:
	var disabling:=speech_enabled and not speech
	var enabling_captions:=not subtitles_enabled and captions
	speech_enabled=speech;subtitles_enabled=captions
	if disabling:
		for key in live_buffers.keys():
			var separator:=str(key).rfind("|")
			finish_live_pcm(str(key).substr(0,separator),int(str(key).substr(separator+1)),false)
		for channel in active.keys():
			if not active.has(channel):continue
			var item: Dictionary=active[channel].item
			if item.has("live_buffer"):
				cancel_utterance(channel,int(item.serial));continue
			item.resume_seconds=clampf(active[channel].player.get_playback_position()-Continuity.offset(item.get("stream")),0.,item.stream.get_length() if item.get("stream") is AudioStreamWAV else 0.)
			_stop(channel)
			if not bool(item.options.get("authoritative_audio",false)):item.stream=null
			item.expect_audio=false
			_start(channel,item)
		for channel in suspended:
			for snapshot in suspended[channel]:
				if not snapshot.active.is_empty():
					var paused_player: AudioStreamPlayer3D=snapshot.active.get("player")
					if is_instance_valid(paused_player):paused_player.stop();paused_player.queue_free()
					snapshot.active={}
					# A suspended native cursor addresses the shared utterance;
					# virtual and caption timelines address only the current cue.
					if not snapshot.presentation.is_empty():snapshot.playback_position=maxf(0.,float(snapshot.get("playback_position",0.))-Continuity.offset(snapshot.presentation.item.get("stream")))
				if not snapshot.presentation.is_empty():
					var item: Dictionary=snapshot.presentation.item
					if not bool(item.options.get("authoritative_audio",false)):item.stream=null
					else:snapshot.presentation.virtual_audio=item.stream!=null
					item.expect_audio=false
		for channel in awaiting.keys():
			var pending_items: Dictionary=awaiting[channel].items
			for serial in pending_items.keys():
				if not bool(pending_items[serial].options.get("authoritative_audio",false)):fail_stream(channel,int(serial),"disabled")
	if speech and not disabling:
		for channel in presentations.keys():
			var presentation: Dictionary=presentations[channel]
			var item: Dictionary=presentation.get("item",{})
			if bool(presentation.get("virtual_audio",false)) and not bool(item.get("options",{}).get("muted",false)):
				item.resume_seconds=maxf(0.,float(_playback_clock_ms()-int(presentation.started))*.001*float(item.pitch))
				_start(channel,item)
	if not captions:
		for channel in subtitles.keys():_clear_subtitle(channel)
		# An old caption-only turn cannot keep the speaker queue occupied after
		# the user hides captions. Mark it unpresented and let later enabled
		# audio run immediately instead of waiting out an invisible text timer.
		for channel in presentations.keys():
			var current: Dictionary=presentations[channel]
			if not active.has(channel) and not current.get("waiting",false) and not current.get("processing",false) and not current.get("virtual_audio",false):current.until=_playback_clock_ms()
		if simulation_paused_at<0:_process_playback(0.)
	elif enabling_captions:
		for channel in presentations.keys():_caption_current(channel)

# A scene pause is distinct from a question interruption: do not pop or
# cancel suspended dialogue, and keep provider results staged in place.
func _playback_clock_ms() -> int:
	return (simulation_paused_at if simulation_paused_at>=0 else Time.get_ticks_msec())-simulation_pause_elapsed

func set_simulation_paused(value: bool) -> void:
	if value:
		if simulation_paused_at>=0:return
		simulation_paused_at=Time.get_ticks_msec()
		for state: Dictionary in active.values():
			var player: AudioStreamPlayer3D=state.get("player")
			if is_instance_valid(player):
				state.simulation_was_paused=player.stream_paused
				if state.has("live_buffer"):player.stream_paused=true
				else:
					# Stop also cancels playback deferred to the next physics frame.
					var stream: AudioStreamWAV=state.item.get("stream")
					state.simulation_audible_position=clampf(maxf(float(state.get("last_audible_position",0.)),_mixed_audio_position(player)-Continuity.offset(stream)),0.,stream.get_length()) if stream!=null and state.get("playback_reported",false) else 0.
					state.simulation_position=player.get_playback_position()
					player.stop()
		return
	if simulation_paused_at<0:return
	var elapsed:=maxi(0,Time.get_ticks_msec()-simulation_paused_at)
	simulation_pause_elapsed+=elapsed
	simulation_paused_at=-1
	for state: Dictionary in active.values():
		var player: AudioStreamPlayer3D=state.get("player")
		if is_instance_valid(player):
			if state.has("simulation_position"):player.play(float(state.simulation_position))
			player.stream_paused=bool(state.get("simulation_was_paused",false))
		state.erase("simulation_position")
		state.erase("simulation_audible_position")
		state.erase("simulation_was_paused")
		if state.has("live_buffer"):
			var buffer: LiveBuffer=state.live_buffer
			if buffer.drained_at>=0:buffer.drained_at+=elapsed
			if buffer.rebuffer_started>=0:buffer.rebuffer_started+=elapsed
			if buffer.estimated_audible_at>=0 and not state.get("playback_reported",false):buffer.estimated_audible_at+=elapsed
	for channel in presentations.keys():
		if presentations.get(channel,{}).get("simulation_deferred_start",false):
			_start(str(channel),presentations[channel].item)
	var finished:=paused_completions.duplicate()
	paused_completions.clear()
	for channel in finished:
		_finished(str(channel),int(finished[channel].serial),bool(finished[channel].delivered))
	for channel in suspended.keys():
		if bool(suspended[channel].back().resume_requested):resume_suspended(str(channel),false)

func _ready() -> void:
	Mixer.ensure_buses()
	subtitle_layer=CanvasLayer.new();subtitle_layer.layer=32;add_child(subtitle_layer)

func _exit_tree() -> void:clear_session()

func cache_stream(key: String,stream: AudioStreamWAV) -> bool:
	if key.is_empty() or key.length()>128 or not valid_stream(stream):return false
	if cached.has(key):
		cache_bytes-=cached[key].data.size();cache_order.erase(key)
	cached[key]=stream;cache_order.append(key);cache_bytes+=stream.data.size()
	while cached.size()>MAX_CACHED or cache_bytes>MAX_CACHE_BYTES:
		var oldest: String=cache_order.pop_front()
		cache_bytes-=cached[oldest].data.size();cached.erase(oldest)
	return cached.has(key)

static func valid_stream(stream: AudioStreamWAV) -> bool:
	if stream==null or stream.format!=AudioStreamWAV.FORMAT_16_BITS or stream.mix_rate<8000 or stream.mix_rate>48000:return false
	var frame_bytes:=4 if stream.stereo else 2
	return stream.data.size()>0 and stream.data.size()<=MAX_WAV_BYTES and stream.data.size()%frame_bytes==0 and stream.loop_mode==AudioStreamWAV.LOOP_DISABLED

static func stream_matches_parts(stream: AudioStreamWAV,parts: Array,text: String) -> bool:
	if not valid_stream(stream):return false
	if parts.is_empty():return true
	if not Speech.valid_presentation_parts(parts,text):return false
	if parts.size()==1:return true
	if not stream.has_meta("speech_parts"):return false
	var metadata: Variant=stream.get_meta("speech_parts")
	if not metadata is Dictionary or metadata.get("texts")!=parts or not metadata.get("byte_sizes") is Array:return false
	var sizes: Array=metadata.byte_sizes
	if sizes.size()!=parts.size():return false
	var total:=0
	var frame_bytes:=4 if stream.stereo else 2
	for bytes in sizes:
		if not bytes is int or bytes<=0 or bytes%frame_bytes!=0:return false
		total+=bytes
	if total!=stream.data.size():return false
	if metadata.has("continuous_groups") and _cached_segments(stream,text).is_empty():return false
	return true

func stream_for(key: String) -> AudioStreamWAV:
	if cached.has(key):cache_order.erase(key);cache_order.append(key)
	return cached.get(key)

func _note_outcome(channel: String,serial: int,stage: String,code: String="") -> void:
	recent_outcomes.append({"channel":channel,"serial":serial,"stage":stage,"code":code.left(160),"at_ms":Time.get_ticks_msec()})
	while recent_outcomes.size()>64:recent_outcomes.pop_front()

func accept(channel: String,teacher: String,serial: int,text: String,priority: int,anchor: Node3D,stream: AudioStream=null,pitch:=1.0,options: Dictionary={}) -> bool:
	if channel.is_empty() or channel.length()>160 or teacher.is_empty() or serial<=int(last_serial.get(channel,0)) or serial<1 or serial>2147483647:return false
	if was_cancelled(channel,serial):return false
	if text.is_empty() or text.length()>MAX_TEXT or priority<0 or priority>4 or not is_instance_valid(anchor):return false
	if not is_finite(pitch) or pitch<.5 or pitch>2.:return false
	if stream!=null and not stream is AudioStreamWAV:return false
	if stream is AudioStreamWAV and not valid_stream(stream):return false
	if queued.get(channel,[]).size()>=MAX_QUEUED:return false
	var presentation_parts: Variant=options.get("presentation_parts",[])
	if not presentation_parts is Array or (not presentation_parts.is_empty() and not _valid_presentation_parts(presentation_parts,text)):return false
	# A waveform must carry the exact cue contract, including the provenance of
	# estimated boundaries inside continuous speech. Unrelated cache splits fail.
	if stream!=null and not stream_matches_parts(stream as AudioStreamWAV,presentation_parts,text):stream=null
	var part_pauses: Variant=options.get("part_pause_ms",[])
	if not part_pauses is Array or part_pauses.size()>MAX_SEGMENTS:return false
	for pause_ms in part_pauses:
		if not (pause_ms is int or pause_ms is float) or not is_finite(float(pause_ms)) or float(pause_ms)<0. or float(pause_ms)>5000.:return false
	last_serial[channel]=serial
	_note_outcome(channel,serial,"accepted","audio_expected" if options.get("expect_audio",false) else "text_only")
	if not speech_enabled and not bool(options.get("authoritative_audio",false)):stream=null
	var item:={"teacher":teacher,"serial":serial,"text":text,"priority":priority,"anchor":anchor,"stream":stream,"pitch":pitch,
		"options":options.duplicate(true),"expect_audio":(speech_enabled or bool(options.get("authoritative_audio",false))) and bool(options.get("expect_audio",false)),"accepted":_playback_clock_ms()}
	var cached_parts:=_cached_segments(stream as AudioStreamWAV,text) if stream!=null and presentation_parts.size()!=1 else {}
	if not presentation_parts.is_empty():item.presentation_parts=presentation_parts.duplicate()
	if not cached_parts.is_empty():
		item.segments=cached_parts;item.segment_count=cached_parts.size();item.segment_index=0;item.full_text=text;item.segment_bytes=stream.data.size()
		item.text=cached_parts[0].text;item.stream=cached_parts[0].stream;item.expect_audio=false
	elif stream==null and presentation_parts.size()>1:
		item.segments={};item.segment_count=presentation_parts.size();item.segment_index=0;item.full_text=text;item.segment_bytes=0;item.presentation_parts=presentation_parts.duplicate()
		item.text=presentation_parts[0]
		if not item.expect_audio:
			for index in presentation_parts.size():item.segments[index]={"stream":null,"text":presentation_parts[index],"caption_only":true}
	if stream==null and (speech_enabled or bool(options.get("authoritative_audio",false))):
		if not awaiting.has(channel):awaiting[channel]={"items":{}}
		awaiting[channel].items[serial]=item
		awaiting[channel].item=item
		awaiting[channel].until=_playback_clock_ms()+WAIT_MS
	utterance_lifecycle.emit(channel,serial,"accepted",{"speaker":teacher,"priority":priority,"actor":str(options.get("character_id",teacher)),"dialogue":text,"conversation_id":str(options.get("conversation_id","")),"tracking_only":bool(options.get("muted",false)),"expects_audio":item.expect_audio})
	var current: Dictionary=presentations.get(channel,{})
	if not current.is_empty() and priority>int(current.get("priority",0)) and simulation_paused_at<0:
		pause_for_interruption(channel)
		if has_suspended(channel):suspended[channel].back().resume_requested=true
		_start(channel,item)
	elif active.has(channel) or presentations.has(channel):
		var pending: Array=queued.get(channel,[])
		pending.append(item);queued[channel]=pending
	else:_start(channel,item)
	return true

static func _valid_presentation_parts(parts: Array,text: String) -> bool:
	return Speech.valid_presentation_parts(parts,text)

static func _cached_segments(stream: AudioStreamWAV,text: String) -> Dictionary:
	if stream==null or not stream.has_meta("speech_parts"):return {}
	var metadata: Variant=stream.get_meta("speech_parts")
	if not metadata is Dictionary or not metadata.get("texts") is Array or not metadata.get("byte_sizes") is Array:return {}
	var parts: Array=metadata.texts
	var sizes: Array=metadata.byte_sizes
	if parts.size()<2 or not _valid_presentation_parts(parts,text) or sizes.size()!=parts.size():return {}
	var total:=0
	var frame_bytes:=4 if stream.stereo else 2
	for bytes in sizes:
		if not bytes is int or bytes<=0 or bytes%frame_bytes!=0:return {}
		total+=bytes
	if total!=stream.data.size():return {}
	var result: Dictionary={}
	var offset:=0
	for index in parts.size():
		var piece:=stream.duplicate() as AudioStreamWAV
		piece.remove_meta("speech_parts")
		piece.remove_meta(Continuity.META);piece.remove_meta(Continuity.PARENT);piece.remove_meta(Continuity.OFFSET)
		piece.data=stream.data.slice(offset,offset+int(sizes[index]));offset+=int(sizes[index])
		result[index]={"stream":piece,"text":parts[index]}
	if metadata.has("continuous_groups") and not Continuity.decorate_cached(result,metadata.continuous_groups,parts.size()):return {}
	return result

func has_pending(channel: String,serial: int) -> bool:
	return awaiting.get(channel,{}).get("items",{}).has(serial)

func has_utterance(channel: String,serial: int) -> bool:
	if int(presentations.get(channel,{}).get("serial",-1))==serial:return true
	if int(active.get(channel,{}).get("serial",-1))==serial:return true
	if has_pending(channel,serial):return true
	for item in queued.get(channel,[]):
		if int(item.serial)==serial:return true
	return _is_suspended(channel,serial)

func cancellation_revision(channel: String) -> int:return int(cancel_revisions.get(channel,0))

func was_cancelled(channel: String,serial: int) -> bool:return cancelled_serials.has(channel+"|"+str(serial))

## Audio completion and successful educational presentation are separate. A
## lecture can explicitly use a complete visible caption fallback; disappearing
## queues, unavailable audio and hidden captions prove neither kind of delivery.
func presentation_result(channel: String,serial: int) -> Dictionary:
	return presentation_results.get(channel+"|"+str(serial),{}).duplicate(true)

func _begin_wait(channel: String,item: Dictionary,reason: String) -> void:
	var prior: Dictionary=item.get("speech_wait",{})
	if prior.get("reason","")==reason:return
	_end_wait(channel,item)
	item.speech_wait={"reason":reason,"started":_playback_clock_ms(),"at_ms":Time.get_ticks_msec()}
	var sample:=playback_state(channel,int(item.serial))
	if reason=="audio_starvation" and sample.get("mode","")=="audio" and sample.get("audible",false):
		var tail:=sample.duplicate();tail.paused=false
		_report_part_progress(channel,item,"audio_starvation",tail)
	utterance_lifecycle.emit(channel,int(item.serial),"speech_wait_started",{"reason":reason,"index":int(item.get("segment_index",0)),"at_ms":Time.get_ticks_msec(),"playback":sample})

func _end_wait(channel: String,item: Dictionary) -> void:
	var waiting: Dictionary=item.get("speech_wait",{})
	if waiting.is_empty():return
	item.erase("speech_wait")
	var duration:=maxi(0,_playback_clock_ms()-int(waiting.started))
	if duration<20:return
	var event:={"channel":channel,"utterance_serial":int(item.serial),"part_index":int(item.get("segment_index",0)),"reason":str(waiting.reason),"duration_ms":duration,"started_at_ms":int(waiting.at_ms),"ended_at_ms":Time.get_ticks_msec(),"intentional":waiting.reason in ["intentional_observation","question_interruption"],"provider":str(item.options.get("delivery",{}).get("provider","unknown")),"ready_parts":item.get("segments",{}).size(),"total_parts":int(item.get("segment_count",1))}
	recent_speech_gaps.append(event)
	while recent_speech_gaps.size()>MAX_GAP_RECORDS:recent_speech_gaps.pop_front()
	utterance_lifecycle.emit(channel,int(item.serial),"speech_gap",event)

func diagnostics() -> Dictionary:
	var states: Dictionary={}
	for channel in presentations:states[channel]=playback_state(str(channel),int(presentations[channel].serial))
	return {"active":active.keys(),"queued":queued.keys(),"suspended":suspended.keys(),"states":states,"recent_streams":recent_streaming_diagnostics.duplicate(true),"recent_gaps":recent_speech_gaps.duplicate(true),"recent_outcomes":recent_outcomes.duplicate(true),"speech_enabled":speech_enabled,"subtitles_enabled":subtitles_enabled}

func playback_state(channel: String,serial: int=0) -> Dictionary:
	var presentation: Dictionary=presentations.get(channel,{})
	var state: Dictionary=active.get(channel,{})
	var paused:=simulation_paused_at>=0
	var frozen_seconds:=-1.
	if serial>0 and int(presentation.get("serial",-1))!=serial:
		presentation={};state={}
		for snapshot in suspended.get(channel,[]):
			if int(snapshot.presentation.get("serial",-1))==serial:
				presentation=snapshot.presentation;state=snapshot.active;paused=true
				frozen_seconds=float(snapshot.get("audible_position",snapshot.get("playback_position",0.)));break
	if presentation.is_empty():return {}
	var item: Dictionary=presentation.item
	var reason:=str(item.get("speech_wait",{}).get("reason",""))
	var mode:="waiting" if bool(presentation.get("waiting",false)) or bool(presentation.get("processing",false)) else "virtual_audio" if presentation.get("virtual_audio",false) else "caption"
	var seconds:=0.
	var duration:=0.
	var audible:=false
	var clock_source:="none"
	if not state.is_empty():
		mode="audio";audible=bool(state.get("playback_reported",false))
		var audio: AudioStreamPlayer3D=state.get("player")
		if state.has("live_buffer"):
			clock_source="consumed_stream_frames"
			var buffer: LiveBuffer=state.live_buffer
			seconds=maxf(0.,float(buffer.played_frames)/buffer.RATE-AudioServer.get_output_latency()) if audible else 0.
			duration=float(buffer.pcm.size())/(buffer.RATE*2)
			if buffer.rebuffering or state.has("live_recovery_frames"):reason="audio_starvation";paused=true
		elif is_instance_valid(audio):
			clock_source="mixer_position"
			duration=item.stream.get_length() if item.get("stream") is AudioStreamWAV else audio.stream.get_length()
			if frozen_seconds>=0.:seconds=frozen_seconds
			elif state.has("simulation_audible_position"):seconds=float(state.simulation_audible_position)
			elif audible:
				# A newly scheduled/resumed player can report zero until its next
				# physics/audio mix. Never turn the mixer timer into unheard speech
				# or let that temporary reset rewind a previously audible cursor.
				seconds=clampf(maxf(float(state.get("last_audible_position",0.)),_mixed_audio_position(audio)-Continuity.offset(item.get("stream"))),0.,duration)
				state.last_audible_position=seconds
			paused=paused or audio.stream_paused
	elif mode=="virtual_audio":
		clock_source="authoritative_muted_audio"
		duration=item.stream.get_length() if item.get("stream") is AudioStreamWAV else 0.
		seconds=clampf(frozen_seconds if frozen_seconds>=0. else float(_playback_clock_ms()-int(presentation.started))*.001*float(item.pitch),0.,duration)
	elif mode=="caption":
		clock_source="caption_display"
		seconds=maxf(0.,float(presentation.get("caption_visible_ms",0.))*.001)*float(item.pitch)
		duration=maxf(0.,float(presentation.get("until",0)-presentation.get("started",0))*.001)*float(item.pitch)
	var buffered:=maxf(0.,duration-seconds)
	for index in item.get("segments",{}):
		var next: Dictionary=item.segments[index]
		if int(index)>int(item.get("segment_index",0)) and next.get("stream") is AudioStreamWAV:buffered+=next.stream.get_length()
	var continuity: Dictionary=item.stream.get_meta(Continuity.META,{}) if item.get("stream") is AudioStreamWAV else {}
	return {"serial":int(item.serial),"part_index":int(item.get("segment_index",0)),"mode":mode,"clock_source":clock_source,"paused":paused,"audible":audible,"part_seconds":seconds/maxf(.1,float(item.pitch)),"part_duration_seconds":duration/maxf(.1,float(item.pitch)),"buffered_seconds":buffered/maxf(.1,float(item.pitch)),"audible_seconds":float(item.get("audio_playback_ms",0.))*.001+(seconds/maxf(.1,float(item.pitch)) if mode=="audio" else 0.),"cue_alignment":continuity.get("alignment_source","individual_audio_clip"),"transcript_verification":continuity.get("transcript_verification","unavailable"),"wait_reason":reason,"wait_ms":maxi(0,_playback_clock_ms()-int(item.get("speech_wait",{}).get("started",_playback_clock_ms()))) if not reason.is_empty() else 0}

static func _mixed_audio_position(player: AudioStreamPlayer3D) -> float:
	var raw:=player.get_playback_position()
	if raw<=0.:return 0.
	return clampf(raw+(maxf(0.,AudioServer.get_time_since_last_mix())-maxf(0.,AudioServer.get_output_latency()))*player.pitch_scale,0.,player.stream.get_length())

func _report_audible(channel: String,state: Dictionary,source: String="mixer_position") -> void:
	if state.get("playback_reported",false):return
	state.playback_reported=true
	var item: Dictionary=state.item
	_note_outcome(channel,int(item.serial),"playback_started",source)
	_end_wait(channel,item)
	var now:=Time.get_ticks_msec()
	if not bool(item.get("audible_started",false)):
		item.audible_started=true
		playback_started.emit(channel,int(item.serial),now)
	utterance_lifecycle.emit(channel,int(item.serial),"part_audible",{"index":int(item.get("segment_index",0)),"spoken_text":str(item.text),"mode":"audio","audible":true,"at_ms":now,"clock_source":source,"playback":playback_state(channel,int(item.serial))})

func _report_part_progress(channel: String,item: Dictionary,reason: String,sample: Dictionary) -> void:
	utterance_lifecycle.emit(channel,int(item.serial),"part_progress",{"index":int(item.get("segment_index",0)),"mode":sample.get("mode","waiting"),"playback":sample,"reason":reason,"at_ms":Time.get_ticks_msec()})

func _report_part_completed(channel: String,item: Dictionary,mode: String,delivered: bool) -> void:
	var sample:=playback_state(channel,int(item.serial))
	if mode=="audio" and delivered:
		# Native finished resets the player cursor to zero. Retain the exact
		# verified clip endpoint before moving to another part or removing it.
		sample.part_seconds=float(sample.get("part_duration_seconds",0.))
		sample.audible_seconds=float(item.get("audio_playback_ms",0.))*.001+float(sample.part_seconds)
		sample.audible=true
		if item.has("live_buffer"):sample.part_seconds=float(item.live_buffer.pcm.size())/(item.live_buffer.RATE*2)
	elif mode=="virtual_audio":sample.part_seconds=float(sample.get("part_duration_seconds",0.))
	sample.final=true
	utterance_lifecycle.emit(channel,int(item.serial),"part_completed",{"index":int(item.get("segment_index",0)),"mode":mode,"delivered":delivered,"playback":sample,"at_ms":Time.get_ticks_msec()})

func _presentation_part(item: Dictionary,mode: String,delivered: bool,elapsed_ms: float=0.) -> void:
	if delivered and mode in ["audio","caption"]:
		var field: String="audio_playback_ms" if mode=="audio" else "caption_visible_ms"
		item[field]=float(item.get(field,0.))+maxf(0.,elapsed_ms)
	if not delivered:item.presentation_failed=true
	var modes: Array=item.get_or_add("presentation_modes",[])
	if delivered and mode not in modes:modes.append(mode)

func _remember_presentation(channel: String,item: Dictionary,cancelled: bool=false) -> void:
	_end_wait(channel,item)
	annotation_boundaries.erase(channel+"|"+str(item.serial))
	var modes: Array=item.get("presentation_modes",[])
	presentation_results[channel+"|"+str(item.serial)]={"presented":not cancelled and not item.get("presentation_failed",false) and not modes.is_empty(),"audio":modes==["audio"] and not item.get("presentation_failed",false),"caption":"caption" in modes,"virtual_audio":"virtual_audio" in modes,"cancelled":cancelled,"modes":modes.duplicate(),"audio_failed":bool(item.get("audio_failed",false)),"audio_playback_ms":float(item.get("audio_playback_ms",0.)),"caption_visible_ms":float(item.get("caption_visible_ms",0.))}
	while presentation_results.size()>512:presentation_results.erase(presentation_results.keys()[0])
	utterance_lifecycle.emit(channel,int(item.serial),"cancelled" if cancelled else "completed",presentation_results[channel+"|"+str(item.serial)])

func cancel_utterance(channel: String,serial: int) -> void:
	_note_outcome(channel,serial,"cancelled")
	_remember_presentation(channel,{"serial":serial},true)
	live_buffers.erase(channel+"|"+str(serial))
	cancelled_serials[channel+"|"+str(serial)]=true
	while cancelled_serials.size()>512:cancelled_serials.erase(cancelled_serials.keys()[0])
	_erase_pending(channel,serial)
	var current:=int(presentations.get(channel,{}).get("serial",-1))==serial
	if int(active.get(channel,{}).get("serial",-1))==serial:_stop(channel);current=true
	if current:presentations.erase(channel);_clear_subtitle(channel)
	if queued.has(channel):
		queued[channel]=queued[channel].filter(func(item):return int(item.serial)!=serial)
		if queued[channel].is_empty():queued.erase(channel)
	for snapshot in suspended.get(channel,[]):
		if int(snapshot.presentation.get("serial",-1))==serial:
			_discard_snapshot(snapshot)
			snapshot.active={};snapshot.presentation={};snapshot.subtitle={}
		snapshot.queued=snapshot.queued.filter(func(item):return int(item.serial)!=serial)
	if current:_advance_queue(channel)

func cancel(channel: String) -> void:
	paused_completions.erase(channel)
	interruption_holds.erase(channel)
	for key in annotation_boundaries.keys():
		if str(key).begins_with(channel+"|"):annotation_boundaries.erase(key)
	var serials: Dictionary={}
	if presentations.has(channel):serials[int(presentations[channel].serial)]=true
	for item in queued.get(channel,[]):serials[int(item.serial)]=true
	for snapshot in suspended.get(channel,[]):
		if not snapshot.presentation.is_empty():serials[int(snapshot.presentation.serial)]=true
		for item in snapshot.queued:serials[int(item.serial)]=true
	for serial in serials:_remember_presentation(channel,{"serial":serial},true)
	for key in live_buffers.keys():
		if str(key).begins_with(channel+"|"):live_buffers.erase(key)
	cancel_revisions[channel]=cancellation_revision(channel)+1
	_stop(channel)
	queued.erase(channel);awaiting.erase(channel);presentations.erase(channel)
	_clear_subtitle(channel)
	for snapshot in suspended.get(channel,[]):_discard_snapshot(snapshot)
	suspended.erase(channel)

func clear_session() -> void:
	var channels: Dictionary={}
	for source in [active,queued,awaiting,suspended,subtitles,presentations]:
		for channel in source.keys():channels[channel]=true
	for channel in channels:cancel(channel)
	last_serial.clear();cancel_revisions.clear();cancelled_serials.clear();annotation_boundaries.clear();presentation_results.clear();cached.clear();cache_order.clear();cache_bytes=0;subtitle_winner=""
	recent_speech_gaps.clear();recent_streaming_diagnostics.clear();recent_outcomes.clear()

func pause_for_interruption(channel: String) -> bool:
	if not active.has(channel) and not presentations.has(channel):return false
	if suspended.get(channel,[]).size()>=4:return false
	var current: Dictionary=presentations.get(channel,{})
	var sample: Dictionary={}
	if not current.is_empty():
		sample=playback_state(channel,int(current.serial))
		_report_part_progress(channel,current.item,"interruption",sample)
	var snapshot:={"active":active.get(channel,{}),"presentation":presentations.get(channel,{}),"queued":queued.get(channel,[]),
		"subtitle":subtitles.get(channel,{}),"paused_at":_playback_clock_ms(),"resume_requested":false}
	if bool(snapshot.presentation.get("virtual_audio",false)):
		snapshot.playback_position=maxf(0.,float(_playback_clock_ms()-int(snapshot.presentation.started))*.001*float(snapshot.presentation.item.pitch))
	if not snapshot.active.is_empty():
		snapshot.audible_position=float(sample.get("part_seconds",0.))*float(snapshot.active.item.pitch)
		var player: AudioStreamPlayer3D=snapshot.active.get("player")
		if is_instance_valid(player):
			snapshot.playback_position=player.get_playback_position()
			# stop() also cancels a play scheduled for the next physics frame.
			# stream_paused alone cannot pause that not-yet-started playback.
			if snapshot.active.has("live_buffer"):player.stream_paused=true
			else:player.stop()
		_rest_mouth(snapshot.active)
	if not snapshot.subtitle.is_empty() and is_instance_valid(snapshot.subtitle.get("label")):snapshot.subtitle.label.hide()
	var stack: Array=suspended.get(channel,[]);stack.append(snapshot);suspended[channel]=stack
	active.erase(channel);presentations.erase(channel);queued.erase(channel);subtitles.erase(channel)
	_layout_subtitles();channel_paused.emit(channel)
	if not snapshot.presentation.is_empty():utterance_lifecycle.emit(channel,int(snapshot.presentation.serial),"paused",{"playback_seconds":snapshot.get("playback_position",0.),"playback":playback_state(channel,int(snapshot.presentation.serial))})
	return true

func pause_channel(channel: String) -> bool:return pause_for_interruption(channel)
func resume_channel(channel: String) -> bool:return resume_suspended(channel)
func has_suspended(channel: String) -> bool:return not suspended.get(channel,[]).is_empty()

func set_interruption_hold(channel: String,held: bool) -> void:
	if held:
		if interruption_holds.has(channel):return
		interruption_holds[channel]=true
		pause_for_interruption(channel)
	else:
		interruption_holds.erase(channel)
		resume_suspended(channel)

func resume_suspended(channel: String,release_stack: bool=true) -> bool:
	if not has_suspended(channel):return false
	if interruption_holds.has(channel):return false
	# The final question owner releases the channel while a later answer may
	# still be playing. Carry that release through every older interrupted item
	# so draining two concurrent answers eventually restores the original lesson.
	# An automatic priority pop must retain any independent outer manual pause.
	if release_stack:
		for waiting: Dictionary in suspended[channel]:waiting.resume_requested=true
	if simulation_paused_at>=0:return false
	var snapshot: Dictionary=suspended[channel].back()
	snapshot.resume_requested=true
	if active.has(channel) or presentations.has(channel) or not queued.get(channel,[]).is_empty():return false
	suspended[channel].pop_back()
	if suspended[channel].is_empty():suspended.erase(channel)
	var elapsed:=_playback_clock_ms()-int(snapshot.paused_at)
	queued[channel]=snapshot.queued
	for item in snapshot.queued:item.accepted=int(item.accepted)+elapsed
	if not snapshot.presentation.is_empty():
		presentations[channel]=snapshot.presentation
		presentations[channel].item.accepted=int(presentations[channel].item.accepted)+elapsed
		presentations[channel].until=int(presentations[channel].until)+elapsed
		presentations[channel].started=int(presentations[channel].get("started",_playback_clock_ms()))+elapsed
		if presentations[channel].item.has("processing_until"):presentations[channel].item.processing_until=int(presentations[channel].item.processing_until)+elapsed
		if presentations[channel].item.has("speech_wait"):presentations[channel].item.speech_wait.started=int(presentations[channel].item.speech_wait.started)+elapsed
	if not snapshot.active.is_empty():
		var player: AudioStreamPlayer3D=snapshot.active.get("player")
		if is_instance_valid(player):
			active[channel]=snapshot.active;player.stream_paused=false
			if active[channel].has("completion_deadline_observed_ms"):active[channel].completion_deadline_observed_ms=int(active[channel].completion_deadline_observed_ms)+elapsed
			if not active[channel].has("live_buffer"):player.play(float(snapshot.get("playback_position",0.)))
			active[channel].mouth=_mouth(active[channel].item.anchor)
		else:presentations.erase(channel)
	if not snapshot.subtitle.is_empty() and is_instance_valid(snapshot.subtitle.get("label")):
		if subtitles_enabled:
			subtitles[channel]=snapshot.subtitle
			subtitles[channel].until=int(subtitles[channel].until)+elapsed
			subtitles[channel].started=int(subtitles[channel].started)+elapsed
			subtitles[channel].label.show()
		else:snapshot.subtitle.label.queue_free()
	if not active.has(channel) and presentations.has(channel):
		var item: Dictionary=presentations[channel].item
		if item.stream!=null:
			item.resume_seconds=float(snapshot.get("playback_position",0.))
			if not bool(presentations[channel].get("virtual_audio",false)) or (speech_enabled and not bool(item.options.get("muted",false))):_start(channel,item)
		elif not item.expect_audio and not subtitles.has(channel):_start(channel,item)
	if subtitles_enabled and not subtitles.has(channel):_caption_current(channel)
	_layout_subtitles();channel_resumed.emit(channel)
	if not snapshot.presentation.is_empty():utterance_lifecycle.emit(channel,int(snapshot.presentation.serial),"resumed",{"playback_seconds":snapshot.get("playback_position",0.)})
	if not active.has(channel) and not presentations.has(channel):_advance_queue(channel)
	return true

func _discard_snapshot(snapshot: Dictionary) -> void:
	var state: Dictionary=snapshot.get("active",{})
	var player: AudioStreamPlayer3D=state.get("player")
	if is_instance_valid(player):player.stop();player.queue_free()
	_rest_mouth(state)
	var label: Label=snapshot.get("subtitle",{}).get("label")
	if is_instance_valid(label):label.queue_free()

func _start(channel: String,item: Dictionary) -> void:
	var anchor: Node3D=item.anchor
	if not is_instance_valid(anchor):
		_erase_pending(channel,int(item.serial));_advance_queue.call_deferred(channel);return
	if simulation_paused_at>=0:
		presentations[channel]={"serial":item.serial,"priority":item.priority,"item":item,"simulation_deferred_start":true,"waiting":true,"until":_playback_clock_ms()+WAIT_MS,"started":_playback_clock_ms()}
		return
	_clear_subtitle(channel)
	var now:=_playback_clock_ms()
	if _annotation_blocked(channel,item):
		presentations[channel]={"serial":item.serial,"priority":item.priority,"item":item,"annotation_wait":true,"processing":true,"waiting":false,"until":now,"started":now}
		_begin_wait(channel,item,"annotation_wait")
		return
	if int(item.get("processing_until",0))>now:
		presentations[channel]={"serial":item.serial,"priority":item.priority,"item":item,"processing":true,"waiting":false,"until":item.processing_until,"started":now}
		_begin_wait(channel,item,"intentional_observation")
		return
	item.erase("processing_until")
	var duration:=maxi(2000,str(item.text).length()*65)
	var can_play: bool=speech_enabled and not bool(item.options.get("muted",false))
	var stream: AudioStreamWAV=item.stream if can_play else null
	var virtual_audio: bool=item.stream!=null and not can_play and bool(item.options.get("authoritative_audio",false))
	var waiting: bool=item.stream==null and bool(item.expect_audio) and (can_play or bool(item.options.get("authoritative_audio",false)))
	var caption: bool=subtitles_enabled and bool(item.options.get("show_subtitles",true))
	presentations[channel]={"serial":item.serial,"priority":item.priority,"until":now+(WAIT_MS if waiting else duration),"started":now,"item":item,"waiting":waiting,"virtual_audio":virtual_audio,"caption_visible_ms":0.,"caption_interrupted":false}
	if virtual_audio:
		_end_wait(channel,item)
		var offset_ms:=int(float(item.get("resume_seconds",0.))*1000./float(item.pitch))
		duration=maxi(1,int(ceil(item.stream.get_length()*1000./float(item.pitch))))
		presentations[channel].started=now-offset_ms;presentations[channel].until=now+maxi(1,duration-offset_ms)
		if caption:
			_show_subtitle(channel,item,now-offset_ms,duration)
			if subtitles.has(channel):subtitles[channel].until=presentations[channel].until
		_erase_completed_pending(channel,item)
		if int(item.get("segment_count",0))>1:utterance_lifecycle.emit(channel,int(item.serial),"part_started",{"index":int(item.get("segment_index",0)),"spoken_text":str(item.text),"mode":"virtual_audio","duration_ms":duration})
		return
	if stream==null:
		if can_play and item.has("live_buffer") and item.live_buffer.ready():
			_start_live(channel,item);return
		if waiting:
			_begin_wait(channel,item,"audio_starvation" if bool(item.get("segment_started",false)) else "initial_audio_wait")
			return
		_end_wait(channel,item)
		if caption:
			_show_subtitle(channel,item,now,duration)
			if bool(item.options.get("reply_caption_fallback",false)) and not bool(item.options.get("muted",false)):_note_outcome(channel,int(item.serial),"caption_fallback_started","audio_unavailable" if item.get("audio_failed",false) else "text_only")
		else:presentations[channel].until=now
		if int(item.get("segment_count",0))>1:utterance_lifecycle.emit(channel,int(item.serial),"part_started",{"index":int(item.get("segment_index",0)),"spoken_text":str(item.text),"mode":"caption","duration_ms":duration,"failure":str(item.get("segments",{}).get(int(item.get("segment_index",0)),{}).get("failure",""))})
		return
	var identity:=str(item.options.get("character_id",item.teacher))
	for other in active:
		if other==channel:continue
		var other_item: Dictionary=active[other].item
		if str(other_item.options.get("character_id",other_item.teacher))!=identity:continue
		presentations[channel].blocked_speaker=true
		presentations[channel].until=now+WAIT_MS
		_begin_wait(channel,item,"speaker_queue")
		return
	var player:=AudioStreamPlayer3D.new();player.name="NpcSpeech"
	player.stream=_continuous_playback_source(channel,item);player.pitch_scale=item.pitch;player.bus=Mixer.NPC_BUS
	var delivery: Dictionary=item.options.get("delivery",{})
	Mixer.configure_spatial(player,delivery)
	var gain:=float(stream.get_meta(GAIN_META,1.))
	if not is_finite(gain):gain=1.
	player.volume_db=linear_to_db(clampf(gain,.0001,2.))
	player.process_mode=Node.PROCESS_MODE_ALWAYS
	anchor.add_child(player)
	var head:=anchor.find_child("Head",true,false) as Node3D
	if is_instance_valid(head):player.global_position=head.global_position
	Mixer.update_occlusion(player,anchor,get_viewport().get_camera_3d(),player.volume_db)
	var mouth:=_mouth(anchor)
	active[channel]={"serial":item.serial,"priority":item.priority,"teacher":item.teacher,"player":player,"mouth":mouth,"item":item,"base_db":linear_to_db(clampf(gain,.0001,2.)),"occlusion_clock":0.0,"playback_reported":false}
	duration=int(ceil(stream.get_length()*1000./float(item.pitch)))
	var offset_seconds:=clampf(float(item.get("resume_seconds",0.)),0.,maxf(0.,stream.get_length()-.001))
	presentations[channel].until=now+int(ceil((player.stream.get_length()-Continuity.offset(stream))*1000./float(item.pitch)))-int(offset_seconds*1000./float(item.pitch))+750
	presentations[channel].started=now-int(offset_seconds*1000./float(item.pitch))
	presentations[channel].waiting=false
	if caption:
		_show_subtitle(channel,item,int(presentations[channel].started),maxi(1,duration))
		subtitles[channel].until=presentations[channel].until
	_erase_completed_pending(channel,item)
	player.finished.connect(func():
		if active.get(channel,{}).get("player")==player:_finished(channel,int(item.serial)))
	player.play(Continuity.offset(stream)+offset_seconds)
	_begin_wait(channel,item,"playback_buffering")
	if int(item.get("segment_count",0))>1:
		utterance_lifecycle.emit(channel,int(item.serial),"part_started",{"index":int(item.get("segment_index",0)),"spoken_text":str(item.text),"mode":"audio","duration_ms":duration,"audible":false})
	if int(item.get("segment_count",0))==0 or not bool(item.get("segment_started",false)):
		item.segment_started=true
		utterance_started.emit(channel,int(item.serial))

func append_live_pcm(channel: String,serial: int,offset: int,pcm: PackedByteArray,delivery: Dictionary={}) -> bool:
	if not speech_enabled or not has_pending(channel,serial) or was_cancelled(channel,serial):return false
	var item: Dictionary=awaiting[channel].items[serial]
	if bool(item.options.get("muted",false)) or item.stream!=null:return false
	if item.options.get("presentation_parts",[]).size()>1:return false
	var key:=channel+"|"+str(serial)
	if not item.has("live_buffer"):
		if offset!=0 or live_buffers.size()>=MAX_LIVE_BUFFERS:return false
		item.live_buffer=LiveBuffer.new()
		live_buffers[key]=item.live_buffer
		item.options.delivery=delivery.duplicate(true)
	if not item.live_buffer.append(offset,pcm):return false
	if int(presentations.get(channel,{}).get("serial",-1))==serial and not active.has(channel) and item.live_buffer.ready():_start(channel,item)
	return true

func finish_live_pcm(channel: String,serial: int,success: bool,total_bytes: int=0) -> bool:
	if not has_pending(channel,serial):return false
	var item: Dictionary=awaiting[channel].items[serial]
	if not item.has("live_buffer"):return false
	if not success or total_bytes<=0 or item.live_buffer.pcm.size()!=total_bytes:
		_note_outcome(channel,serial,"audio_failed","live_pcm_incomplete")
		# An unavailable rendition is not cancellation of the character's words.
		# Retain the validated text, stop partial audio and never restart it.
		item.audio_failed=true
		item.erase("live_buffer");item.expect_audio=false;item.stream=null
		live_buffers.erase(channel+"|"+str(serial))
		_erase_pending(channel,serial)
		if int(active.get(channel,{}).get("serial",-1))==serial:_stop(channel)
		for snapshot in suspended.get(channel,[]):
			if int(snapshot.presentation.get("serial",-1))==serial:
				_discard_snapshot(snapshot)
				snapshot.active={};snapshot.subtitle={}
				snapshot.presentation.waiting=false
				snapshot.presentation.until=int(snapshot.presentation.started)+maxi(2000,str(item.text).length()*65)
		if int(presentations.get(channel,{}).get("serial",-1))==serial:_start(channel,item)
		return true
	item.live_buffer.finished=true
	if int(presentations.get(channel,{}).get("serial",-1))==serial and not active.has(channel):_start(channel,item)
	return true

func add_live_checkpoint(channel: String,serial: int,offset: int,chars: int,total: int) -> void:
	var buffer: LiveBuffer=live_buffers.get(channel+"|"+str(serial))
	if buffer!=null:buffer.add_checkpoint(offset,chars,total)

func _start_live(channel: String,item: Dictionary) -> void:
	var identity:=str(item.options.get("character_id",item.teacher))
	for other in active:
		if other!=channel and str(active[other].item.options.get("character_id",active[other].item.teacher))==identity:
			presentations[channel].blocked_speaker=true
			return
	var anchor: Node3D=item.anchor
	var buffer: LiveBuffer=item.live_buffer
	var player:=AudioStreamPlayer3D.new()
	player.name="NpcStreamingSpeech";player.stream=buffer.create_stream();player.bus=Mixer.NPC_BUS
	Mixer.configure_spatial(player,item.options.get("delivery",{}))
	player.process_mode=Node.PROCESS_MODE_ALWAYS
	anchor.add_child(player)
	var head:=anchor.find_child("Head",true,false) as Node3D
	if is_instance_valid(head):player.global_position=head.global_position
	Mixer.update_occlusion(player,anchor,get_viewport().get_camera_3d(),0.)
	var now:=_playback_clock_ms()
	active[channel]={"serial":item.serial,"priority":item.priority,"teacher":item.teacher,"player":player,"mouth":_mouth(anchor),"item":item,"base_db":0.,"occlusion_clock":0.,"live_buffer":buffer,"playback_reported":false}
	presentations[channel].until=now+WAIT_MS+750
	presentations[channel].started=now;presentations[channel].waiting=false
	if subtitles_enabled and bool(item.options.get("show_subtitles",true)):
		_show_subtitle(channel,item,now,maxi(2000,str(item.text).length()*65))
		subtitles[channel].until=presentations[channel].until
	player.play()
	_begin_wait(channel,item,"playback_buffering")
	utterance_started.emit(channel,int(item.serial))

func deliver_segment(channel: String,serial: int,stream: AudioStreamWAV,index: int,total: int,text: String) -> bool:
	if not valid_stream(stream) or not has_pending(channel,serial) or total<2 or total>MAX_SEGMENTS or index<0 or index>=total or text.is_empty() or text.length()>Speech.MAX_PART_TEXT:return false
	var item: Dictionary=awaiting[channel].items[serial]
	if not is_instance_valid(item.anchor) or bool(item.get("segments_closed",false)):return false
	if not speech_enabled and not bool(item.options.get("authoritative_audio",false)):return false
	if not item.has("segments"):
		item.segments={};item.segment_count=total;item.segment_index=0;item.full_text=str(item.text).strip_edges();item.segment_bytes=0
	if int(item.segment_count)!=total:return false
	if item.has("presentation_parts") and str(item.presentation_parts[index])!=text:return false
	if stream.has_meta(Continuity.META) and not Continuity.group_valid(stream.get_meta(Continuity.META),index,total,stream.data.size(),4 if stream.stereo else 2):return false
	if item.segments.has(index):
		var prior: Dictionary=item.segments[index]
		return prior.get("stream") is AudioStreamWAV and prior.text==text and prior.stream.data==stream.data and prior.stream.mix_rate==stream.mix_rate and prior.stream.stereo==stream.stereo
	if int(item.segment_bytes)+stream.data.size()>MAX_UTTERANCE_SEGMENT_BYTES:return false
	item.accepted=_playback_clock_ms()
	item.segments[index]={"stream":stream,"text":text};item.segment_bytes=int(item.segment_bytes)+stream.data.size()
	if stream.has_meta(Continuity.META):
		var group: Dictionary=stream.get_meta(Continuity.META)
		if not _discard_failed_continuity(channel,item,group):
			var members_ready:=true
			for member in range(int(group.first),int(group.first)+int(group.count)):
				if not item.segments.has(member):members_ready=false;break
			if members_ready and not Continuity.prepare_group(item.segments,index,total):
				# A rejected final member must not poison the assembly or consume
				# the pending slot; a valid retransmission can still complete it.
				item.segments.erase(index);item.segment_bytes=int(item.segment_bytes)-stream.data.size()
				return false
	_activate_received_current(channel,item)
	_erase_completed_pending(channel,item)
	return true

func _activate_received_current(channel: String,item: Dictionary) -> void:
	var index:=int(item.segment_index)
	var current: Dictionary=item.segments.get(index,{})
	if current.is_empty():return
	if current.get("stream")!=null and not Continuity.prepare_group(item.segments,index,int(item.segment_count)):return
	if current.get("stream")==null and not current.has("failure") and not current.get("caption_only",false):return
	item.stream=current.get("stream");item.text=current.text;item.expect_audio=false
	if int(presentations.get(channel,{}).get("serial",-1))==int(item.serial) and not active.has(channel):_start(channel,item)

func _discard_failed_continuity(channel: String,item: Dictionary,group: Dictionary) -> bool:
	var first:=int(group.first)
	var end:=first+int(group.count)
	var failed:=false
	for index in range(first,end):
		if item.segments.get(index,{}).has("failure"):failed=true;break
	if not failed:return false
	# An incomplete utterance cannot safely reconstruct its source audio. Keep
	# every original cue as an explicit caption fallback, then permit the next
	# independent utterance to play. Never wait forever for an acknowledged loss.
	item.audio_failed=true;item.segment_failure=true
	for index in range(first,end):
		var part: Dictionary=item.segments.get(index,{})
		if part.get("stream")==null:continue
		item.segment_bytes=maxi(0,int(item.segment_bytes)-part.stream.data.size())
		part.stream=null;part.failure="incomplete_continuous_audio"
		utterance_lifecycle.emit(channel,int(item.serial),"part_audio_failed",{"index":index,"total":int(item.segment_count),"code":"incomplete_continuous_audio","spoken_text":str(part.text),"fallback":"caption"})
	return true

## Close only this failed sentence. Its exact text occupies the same ordered
## slot as audio, so later successful chunks remain playable without replay.
func fail_segment(channel: String,serial: int,index: int,total: int,text: String,reason: String="speech_provider_error") -> bool:
	if not has_pending(channel,serial) or total<2 or total>MAX_SEGMENTS or index<0 or index>=total or text.is_empty() or text.length()>Speech.MAX_PART_TEXT:return false
	var item: Dictionary=awaiting[channel].items[serial]
	if not is_instance_valid(item.anchor) or bool(item.get("segments_closed",false)):return false
	if not item.has("segments"):
		item.segments={};item.segment_count=total;item.segment_index=0;item.full_text=str(item.text).strip_edges();item.segment_bytes=0
	if int(item.segment_count)!=total:return false
	if item.has("presentation_parts") and str(item.presentation_parts[index])!=text:return false
	if item.segments.has(index):return item.segments[index].get("failure","")==reason and item.segments[index].text==text
	item.segments[index]={"stream":null,"text":text,"failure":reason}
	item.audio_failed=true;item.segment_failure=true
	_note_outcome(channel,serial,"part_audio_failed",reason)
	item.accepted=_playback_clock_ms()
	utterance_lifecycle.emit(channel,serial,"part_audio_failed",{"index":index,"total":total,"code":reason,"spoken_text":text,"fallback":"caption"})
	for part in item.segments.values():
		if part.get("stream") is AudioStreamWAV and part.stream.has_meta(Continuity.META):_discard_failed_continuity(channel,item,part.stream.get_meta(Continuity.META))
	_activate_received_current(channel,item)
	_erase_completed_pending(channel,item)
	return true

func _erase_completed_pending(channel: String,item: Dictionary) -> void:
	if int(item.get("segment_count",0))>0 and not bool(item.get("segments_closed",false)) and item.get("segments",{}).size()<int(item.segment_count):return
	_erase_pending(channel,int(item.serial))

func _advance_segment(channel: String,item: Dictionary) -> bool:
	var next:=int(item.get("segment_index",0))+1
	if int(item.get("segment_count",0))<=next:return false
	var pauses: Array=item.options.get("part_pause_ms",[])
	var pause_ms:=int(pauses[next-1]) if next-1<pauses.size() else 0
	if pause_ms>0:
		item.processing_until=_playback_clock_ms()+pause_ms
		utterance_lifecycle.emit(channel,int(item.serial),"processing_interval",{"after_index":next-1,"duration_ms":pause_ms})
	item.segment_index=next
	item.erase("resume_seconds")
	var segment: Dictionary=item.segments.get(next,{})
	item.stream=segment.get("stream")
	item.expect_audio=segment.is_empty() and not bool(item.get("segments_closed",false))
	if item.stream!=null and not Continuity.prepare_group(item.segments,next,int(item.segment_count)):
		item.stream=null;item.expect_audio=not bool(item.get("segments_closed",false))
	# Known failed chunks have their own exact text. Whole-request cancellation
	# retains the unread tail only when no further independent chunks can arrive.
	item.text=str(segment.get("text",_remaining_text(item,next)))
	if segment.is_empty() and bool(item.get("segments_closed",false)):item.segment_count=next+1
	_start(channel,item)
	return true

static func _remaining_text(item: Dictionary,index: int) -> String:
	var full:=str(item.get("full_text",item.get("text","")))
	var cursor:=0
	for part in index:
		var words:=str(item.get("segments",{}).get(part,{}).get("text",""))
		if words.is_empty():break
		var found:=full.find(words,cursor)
		if found<0:break
		cursor=found+words.length()
	return full.substr(cursor).strip_edges()

func deliver_stream(channel: String,serial: int,stream: AudioStreamWAV) -> bool:
	if not valid_stream(stream) or not has_pending(channel,serial):
		_note_outcome(channel,serial,"audio_rejected","invalid_stream" if not valid_stream(stream) else "no_pending_utterance")
		return false
	var item: Dictionary=awaiting[channel].items[serial]
	if item.has("live_buffer"):_note_outcome(channel,serial,"audio_rejected","live_buffer_exists");return false
	if not speech_enabled and not bool(item.options.get("authoritative_audio",false)):_note_outcome(channel,serial,"audio_rejected","speech_disabled");return false
	if not is_instance_valid(item.anchor):_note_outcome(channel,serial,"audio_rejected","anchor_missing");_erase_pending(channel,serial);return false
	var full_text:=str(item.get("full_text",item.text))
	var expected: Array=item.options.get("presentation_parts",[])
	if not stream_matches_parts(stream,expected,full_text):_note_outcome(channel,serial,"audio_rejected","part_mismatch");return false
	_note_outcome(channel,serial,"audio_received")
	var parts:=_cached_segments(stream,full_text) if expected.size()!=1 else {}
	if not parts.is_empty():
		var index:=int(item.get("segment_index",0))
		item.segments=parts;item.segment_count=parts.size();item.segment_index=index;item.full_text=full_text;item.segment_bytes=stream.data.size()
		item.stream=parts[index].stream;item.text=parts[index].text
	else:item.stream=stream
	item.expect_audio=false
	_erase_pending(channel,serial)
	if int(presentations.get(channel,{}).get("serial",-1))==serial and not active.has(channel):_start(channel,item)
	return true

func fail_stream(channel: String,serial: int,_reason: String="unavailable") -> bool:
	if has_pending(channel,serial):utterance_lifecycle.emit(channel,serial,"audio_failed",{"code":_reason})
	if not has_pending(channel,serial):return false
	_note_outcome(channel,serial,"audio_failed",_reason)
	var item: Dictionary=awaiting[channel].items[serial]
	if item.has("live_buffer"):return finish_live_pcm(channel,serial,false)
	item.audio_failed=true
	item.expect_audio=false
	if int(item.get("segment_count",0))>0:
		item.segments_closed=true;item.segment_failure=true
		if item.has("presentation_parts"):
			for index in int(item.segment_count):
				if not item.segments.has(index):item.segments[index]={"stream":null,"text":item.presentation_parts[index],"failure":_reason}
			for part in item.segments.values():
				if part.get("stream") is AudioStreamWAV and part.stream.has_meta(Continuity.META):_discard_failed_continuity(channel,item,part.stream.get_meta(Continuity.META))
			if not active.has(channel):item.stream=item.segments.get(int(item.segment_index),{}).get("stream")
			item.text=str(item.presentation_parts[int(item.segment_index)])
		elif item.stream==null:
			item.text=_remaining_text(item,int(item.segment_index))
			# This caption includes every remaining word; don't show it twice.
			item.segment_count=int(item.segment_index)+1
	_erase_pending(channel,serial)
	if int(presentations.get(channel,{}).get("serial",-1))==serial and not active.has(channel):_start(channel,item)
	return true

func _erase_pending(channel: String,serial: int) -> void:
	live_buffers.erase(channel+"|"+str(serial))
	if not awaiting.has(channel):return
	awaiting[channel].items.erase(serial)
	if awaiting[channel].items.is_empty():awaiting.erase(channel)

func _mouth(anchor: Node3D) -> MeshInstance3D:
	return Face.begin_speech(Face.head_for(anchor))

var diagnostic_processing_ms:=0.0
var diagnostic_processing_us:=0

func _process(delta: float) -> void:
	set_simulation_paused(get_tree().paused)
	if simulation_paused_at>=0:return
	var started:=Time.get_ticks_usec()
	_process_playback(delta)
	diagnostic_processing_us=Time.get_ticks_usec()
	diagnostic_processing_ms=float(diagnostic_processing_us-started)/1000.0

func _process_playback(delta: float) -> void:
	var now:=_playback_clock_ms()
	for channel in presentations:
		var presentation: Dictionary=presentations[channel]
		if active.has(channel) or presentation.get("waiting",false) or presentation.get("processing",false) or presentation.get("virtual_audio",false):continue
		var caption: Label=subtitles.get(channel,{}).get("label")
		if is_instance_valid(caption) and caption.is_visible_in_tree():presentation.caption_visible_ms=float(presentation.get("caption_visible_ms",0.))+delta*1000.
		else:presentation.caption_interrupted=true
	subtitle_layout_clock+=delta
	if not subtitles.is_empty() and subtitle_layout_clock>=.1:
		subtitle_layout_clock=0.;_layout_subtitles()
	for channel in active.keys():
		if not active.has(channel):continue
		var state: Dictionary=active[channel]
		var player: AudioStreamPlayer3D=state.get("player")
		if not is_instance_valid(player):_finished(channel,int(state.serial),false);continue
		if presentations.has(channel) and now>=int(presentations[channel].until):
			# A blocked game/render frame can resume after the nominal WAV end
			# before Godot dispatches AudioStreamPlayer.finished. Give that native
			# signal a bounded opportunity to run; elapsed time never earns credit.
			if not state.has("completion_deadline_observed_ms"):
				state.completion_deadline_observed_ms=now
			elif now-int(state.completion_deadline_observed_ms)>=COMPLETION_DISPATCH_GRACE_MS:
				_finished(channel,int(state.serial),false);continue
		var mouth=state.get("mouth")
		if state.has("live_buffer"):
			var buffer: LiveBuffer=state.live_buffer
			var was_rebuffering:=buffer.rebuffering
			if buffer.pump(player):_finished(channel,int(state.serial));continue
			if was_rebuffering and not buffer.rebuffering:state.live_recovery_frames=buffer.played_frames
			if state.has("live_recovery_frames") and buffer.played_frames>int(state.live_recovery_frames)+int(AudioServer.get_output_latency()*buffer.RATE):state.erase("live_recovery_frames")
			if buffer.estimated_audible_at>=0 and Time.get_ticks_msec()>=buffer.estimated_audible_at and not state.playback_reported:
				_report_audible(channel,state,"consumed_stream_frames")
			if buffer.rebuffering or state.has("live_recovery_frames"):_begin_wait(channel,state.item,"audio_starvation")
			elif state.item.get("speech_wait",{}).get("reason","")=="audio_starvation":
				_end_wait(channel,state.item)
				_report_part_progress(channel,state.item,"audio_recovered",playback_state(channel,int(state.serial)))
			if is_instance_valid(mouth):Face.speech_level(mouth,buffer.level(),delta)
		else:
			var cursor:=_mixed_audio_position(player)
			var source_offset:=Continuity.offset(state.item.get("stream"))
			if player.playing and not player.stream_paused and player.get_playback_position()>source_offset+float(state.item.get("resume_seconds",0.))+.0001 and cursor>source_offset+float(state.item.get("resume_seconds",0.))+.0001:_report_audible(channel,state)
			if state.item.get("stream") is AudioStreamWAV and state.item.stream.has_meta(Continuity.META) and not player.stream_paused:
				if not _advance_continuous_cues(channel,state,cursor):continue
				if cursor>=Continuity.offset(state.item.stream)+state.item.stream.get_length():
					_finished(channel,int(state.serial));continue
			if is_instance_valid(mouth):
				var level:=_pcm_level(player.stream,player.get_playback_position())
				Face.speech_level(mouth,level,delta)
		state.occlusion_clock=float(state.occlusion_clock)+delta
		if state.occlusion_clock>=.2:
			state.occlusion_clock=0.
			Mixer.update_occlusion(player,state.item.anchor,get_viewport().get_camera_3d(),float(state.base_db))
	for channel in subtitles.keys():
		var subtitle: Dictionary=subtitles[channel]
		var pages: Array=subtitle.get("pages",[])
		var has_audio: bool=active.has(channel) and int(active[channel].serial)==int(subtitle.item.serial)
		var progress:=clampf(float(now-int(subtitle.started))/maxf(1.,float(subtitle.duration)),0.,.9999)
		if has_audio:
			var player: AudioStreamPlayer3D=active[channel].player
			if subtitle.item.get("stream") is AudioStreamWAV and subtitle.item.stream.has_meta(Continuity.META):
				var sample:=playback_state(str(channel),int(subtitle.item.serial))
				progress=clampf(float(sample.get("part_seconds",0.))/maxf(.001,float(sample.get("part_duration_seconds",0.))),0.,.9999)
			else:progress=active[channel].live_buffer.progress(maxf(2.,str(subtitle.item.text).length()*.065)) if active[channel].has("live_buffer") else buffered_progress(player.get_playback_position(),player.stream.get_length(),AudioServer.get_time_since_last_mix(),AudioServer.get_output_latency(),player.pitch_scale)
			subtitle.audio_progress=maxf(float(subtitle.get("audio_progress",0.)),progress)
			progress=subtitle.audio_progress
		if pages.size()>1:
			var page_index:=maxi(int(subtitle.get("page",0)),_page_at(pages,progress))
			if page_index!=int(subtitle.get("page",0)):
				subtitle.page=page_index;subtitle.label.text=_caption_text(subtitle.item,str(pages[page_index]))
		if not has_audio and now>=int(subtitle.until):_clear_subtitle(channel)
	for channel in presentations.keys():
		if not presentations.has(channel):continue
		if bool(presentations[channel].get("annotation_wait",false)):
			var item: Dictionary=presentations[channel].item
			if not _annotation_blocked(channel,item):_start(channel,item)
			continue
		if bool(presentations[channel].get("blocked_speaker",false)):
			var item: Dictionary=presentations[channel].item
			var identity:=str(item.options.get("character_id",item.teacher))
			var blocked:=false
			for state in active.values():
				if str(state.item.options.get("character_id",state.item.teacher))==identity:blocked=true;break
			if not blocked:_start(channel,item)
		if active.has(channel) or now<int(presentations[channel].until):continue
		var presentation: Dictionary=presentations[channel]
		if bool(presentation.get("processing",false)):
			presentation.item.erase("processing_until");_start(channel,presentation.item);continue
		if bool(presentation.get("waiting",false)):
			fail_stream(channel,int(presentation.serial),"timeout")
		else:
			var virtual: bool=presentation.get("virtual_audio",false)
			var caption_complete: bool=not presentation.get("caption_interrupted",false) and float(presentation.get("caption_visible_ms",0.))>0.
			_report_part_completed(channel,presentation.item,"virtual_audio" if virtual else "caption",virtual or caption_complete)
			_presentation_part(presentation.item,"virtual_audio" if virtual else "caption",virtual or caption_complete,float(presentation.get("caption_visible_ms",0.)))
			if _advance_segment(channel,presentation.item):continue
			_erase_pending(channel,int(presentation.serial))
			_remember_presentation(channel,presentation.item)
			utterance_finished.emit(channel,int(presentation.serial),false)
			_advance_queue(channel)
	for channel in awaiting.keys():
		var pending_items: Dictionary=awaiting[channel].items
		for serial in pending_items.keys():
			var item: Dictionary=pending_items[serial]
			if now-int(item.accepted)>=WAIT_MS and not _is_suspended(channel,int(serial)) and not (item.has("live_buffer") and item.live_buffer.finished):fail_stream(channel,int(serial),"timeout")

func _is_suspended(channel: String,serial: int) -> bool:
	for snapshot in suspended.get(channel,[]):
		if int(snapshot.presentation.get("serial",-1))==serial:return true
		for item in snapshot.queued:
			if int(item.serial)==serial:return true
	return false

## Godot reports the last mixed position; the audible cursor also includes
## time since mixing and the output device's latency. Only actual playback
## advances this clock, never a speech generation timer.
static func buffered_progress(playhead: float,length: float,since_mix: float,output_latency: float,pitch: float=1.) -> float:
	return clampf((playhead+(maxf(0.,since_mix)-maxf(0.,output_latency))*pitch)/maxf(.1,length),0.,.9999)

static func _page_at(pages: Array,progress: float) -> int:
	var total:=0
	for page in pages:total+=str(page).length()
	var before:=0
	for index in pages.size():
		before+=str(pages[index]).length()
		if progress*total<float(before):return index
	return maxi(0,pages.size()-1)

static func _pcm_level(stream: AudioStreamWAV,seconds: float) -> float:
	if stream==null or stream.format!=AudioStreamWAV.FORMAT_16_BITS:return 0.
	var data: PackedByteArray=stream.data
	var channels:=2 if stream.stereo else 1
	var index:=int(maxf(0.,seconds)*stream.mix_rate)*channels*2
	if index<0 or index+1>=data.size():return 0.
	var peak:=0.
	var stride:=maxi(1,int(stream.mix_rate*.02/64.))
	for sample in 64:
		var at:=index+sample*stride*channels*2
		if at+1>=data.size():break
		peak=maxf(peak,absf(float(data.decode_s16(at))/32768.))
	return peak

## Advance visual cues using one source PCM cursor. Existing lifecycle events
## still drive whiteboard actions, marks, captions and interruption ownership.
## A held annotation boundary deliberately ends this native play and resumes
## from the next cue's exact source offset once the teacher is ready.
func _advance_continuous_cues(channel: String,state: Dictionary,absolute: float) -> bool:
	var item: Dictionary=state.item
	var player: AudioStreamPlayer3D=state.player
	for _crossing in MAX_SEGMENTS:
		if not active.has(channel) or active[channel].get("player")!=player:return false
		var stream: AudioStreamWAV=item.get("stream")
		if stream==null or not stream.has_meta(Continuity.META) or absolute+0.00001<Continuity.offset(stream)+stream.get_length():return true
		var next:=int(item.get("segment_index",0))+1
		var next_part: Dictionary=item.get("segments",{}).get(next,{})
		var next_stream: AudioStreamWAV=next_part.get("stream")
		var pauses: Array=item.options.get("part_pause_ms",[])
		var held: bool=next-1<pauses.size() and int(pauses[next-1])>0
		var future:=item.duplicate();future.segment_index=next
		if next_stream==null or Continuity.source(next_stream)!=Continuity.source(stream) or Continuity.offset(next_stream)>=player.stream.get_length()-.00001 or held or _annotation_blocked(channel,future):return true
		_report_part_completed(channel,item,"audio",true)
		_presentation_part(item,"audio",true,stream.get_length()*1000./float(item.pitch))
		if not active.has(channel) or active[channel].get("player")!=player:return false
		item.segment_index=next;item.stream=next_stream;item.text=next_part.text;item.expect_audio=false
		item.erase("resume_seconds")
		state.playback_reported=false;state.last_audible_position=0.
		var now:=_playback_clock_ms()
		var duration:=maxi(1,int(ceil(next_stream.get_length()*1000./float(item.pitch))))
		var elapsed:=int(maxf(0.,absolute-Continuity.offset(next_stream))*1000./float(item.pitch))
		presentations[channel].started=now-elapsed
		_clear_subtitle(channel)
		if subtitles_enabled and bool(item.options.get("show_subtitles",true)):
			_show_subtitle(channel,item,now-elapsed,duration)
			if subtitles.has(channel):subtitles[channel].until=presentations[channel].until
		utterance_lifecycle.emit(channel,int(item.serial),"part_started",{"index":next,"spoken_text":str(item.text),"mode":"audio","duration_ms":duration,"audible":true,"continuous":true,"cue_alignment":next_stream.get_meta(Continuity.META).alignment_source})
		if not active.has(channel) or active[channel].get("player")!=player:return false
		_report_audible(channel,state)
	return true

func _finished(channel: String,serial: int,delivered: bool=true) -> void:
	if not active.has(channel) or int(active[channel].serial)!=serial:return
	if simulation_paused_at>=0:
		paused_completions[channel]={"serial":serial,"delivered":delivered}
		return
	if delivered:
		var state: Dictionary=active[channel]
		var current_stream: AudioStreamWAV=state.item.get("stream")
		if current_stream!=null and current_stream.has_meta(Continuity.META):
			# A real native endpoint can overtake the game thread. Reconstruct
			# every interior cue, then credit only the final remaining cue below.
			var at: float=state.player.stream.get_length() if not state.player.playing else _mixed_audio_position(state.player)
			if not _advance_continuous_cues(channel,state,at):return
	var item: Dictionary=active[channel].item
	if delivered and not bool(active[channel].get("playback_reported",false)):_report_audible(channel,active[channel],"native_completion")
	if item.has("live_buffer"):
		var measurement: Dictionary=item.live_buffer.diagnostics()
		measurement.merge({"channel":channel,"serial":serial,"delivered":delivered})
		recent_streaming_diagnostics.append(measurement)
		while recent_streaming_diagnostics.size()>32:recent_streaming_diagnostics.pop_front()
	live_buffers.erase(channel+"|"+str(serial))
	# Successful native completion certifies the complete PCM clip. Callback
	# scheduling can be shorter or longer than its sample duration, especially
	# for short chunks; neither effect should accumulate into the heard clock.
	var playback_ms:=0.
	if delivered:
		if item.has("live_buffer"):playback_ms=float(item.live_buffer.pcm.size())*1000./(item.live_buffer.RATE*2*float(item.pitch))
		elif item.get("stream") is AudioStreamWAV:playback_ms=item.stream.get_length()*1000./float(item.pitch)
	_report_part_completed(channel,item,"audio",delivered)
	_stop(channel);_clear_subtitle(channel)
	_note_outcome(channel,serial,"playback_completed" if delivered else "playback_failed")
	if not delivered:item.segment_failure=true
	_presentation_part(item,"audio",delivered,playback_ms)
	# Preserve an explicitly addressed reply as text, without crediting failed audio.
	if not delivered and bool(item.options.get("reply_caption_fallback",false)) and bool(item.options.get("show_subtitles",true)) and not bool(item.options.get("muted",false)) and subtitles_enabled:
		item.audio_failed=true;item.stream=null;item.expect_audio=false
		item.erase("live_buffer");item.erase("resume_seconds")
		_erase_completed_pending(channel,item)
		_start(channel,item)
		return
	if _advance_segment(channel,item):return
	_erase_pending(channel,serial)
	_remember_presentation(channel,item)
	utterance_finished.emit(channel,serial,delivered and not bool(item.get("segment_failure",false)))
	_advance_queue(channel)

func _advance_queue(channel: String) -> void:
	presentations.erase(channel)
	_clear_subtitle(channel)
	var pending: Array=queued.get(channel,[])
	while not pending.is_empty():
		var next: Dictionary=pending.pop_front();queued[channel]=pending
		if not is_instance_valid(next.anchor):_erase_pending(channel,int(next.serial));continue
		_start(channel,next)
		if presentations.has(channel):break
	if pending.is_empty():queued.erase(channel)
	if not active.has(channel) and not presentations.has(channel) and has_suspended(channel) and bool(suspended[channel].back().resume_requested):resume_suspended(channel,false)

func _rest_mouth(state: Dictionary) -> void:
	var mouth=state.get("mouth")
	if is_instance_valid(mouth):Face.end_speech(mouth)

func _stop(channel: String) -> void:
	if not active.has(channel):return
	var state: Dictionary=active[channel]
	var player: AudioStreamPlayer3D=state.get("player")
	if is_instance_valid(player):player.stop();player.queue_free()
	_rest_mouth(state);active.erase(channel)

static func _caption_text(item: Dictionary,page: String) -> String:
	var fallback: bool=item.get("audio_failed",false) and item.get("stream")==null and not item.has("live_buffer")
	return str(item.teacher)+(" [audio unavailable - text only]: " if fallback else ": ")+page

func _show_subtitle(channel: String,item: Dictionary,started: int,duration: int) -> void:
	if not is_instance_valid(subtitle_layer):return
	_clear_subtitle(channel)
	var pages:=Speech.pages(str(item.text),150)
	var label:=Label.new();label.text=_caption_text(item,str(pages[0] if not pages.is_empty() else item.text))
	label.add_theme_color_override("font_color",Color("f3faf5"))
	label.add_theme_color_override("font_shadow_color",Color("071923"))
	label.add_theme_constant_override("shadow_outline_size",4)
	label.add_theme_font_size_override("font_size",17)
	label.add_theme_constant_override("line_spacing",4)
	var background:=StyleBoxFlat.new()
	background.bg_color=Color(.025,.05,.065,.88)
	background.set_corner_radius_all(8)
	background.content_margin_left=18.;background.content_margin_right=18.
	background.content_margin_top=7.;background.content_margin_bottom=7.
	label.add_theme_stylebox_override("normal",background)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	subtitle_layer.add_child(label)
	subtitles[channel]={"label":label,"item":item,"pages":pages,"page":0,"started":started,"duration":duration,"until":started+duration}
	_layout_subtitles()

func _caption_current(channel: String) -> void:
	var presentation: Dictionary=presentations.get(channel,{})
	if presentation.is_empty() or bool(presentation.get("waiting",false)) or bool(presentation.get("processing",false)) or bool(presentation.get("blocked_speaker",false)):return
	var item: Dictionary=presentation.item
	if not bool(item.options.get("show_subtitles",true)):return
	var duration:=maxi(1,int(presentation.until)-int(presentation.started))
	if item.stream!=null:duration=maxi(1,int(ceil(item.stream.get_length()*1000./float(item.pitch))))
	_show_subtitle(channel,item,int(presentation.started),duration)
	if not subtitles.has(channel):return
	subtitles[channel].until=presentation.until
	var progress:=clampf(float(_playback_clock_ms()-int(presentation.started))/duration,0.,.9999)
	if active.has(channel):
		var player: AudioStreamPlayer3D=active[channel].player
		if item.get("stream") is AudioStreamWAV and item.stream.has_meta(Continuity.META):
			var sample:=playback_state(channel,int(item.serial))
			progress=clampf(float(sample.get("part_seconds",0.))/maxf(.001,float(sample.get("part_duration_seconds",0.))),0.,.9999)
		else:progress=active[channel].live_buffer.progress(maxf(2.,str(item.text).length()*.065)) if active[channel].has("live_buffer") else buffered_progress(player.get_playback_position(),player.stream.get_length(),AudioServer.get_time_since_last_mix(),AudioServer.get_output_latency(),player.pitch_scale)
	var page:=_page_at(subtitles[channel].pages,progress)
	subtitles[channel].page=page
	subtitles[channel].label.text=_caption_text(item,str(subtitles[channel].pages[page]))

func _layout_subtitles() -> void:
	if not is_inside_tree():return
	var viewport:=get_viewport().get_visible_rect().size
	var width:=minf(720.,maxf(160.,viewport.x-40.))
	var left:=(viewport.x-width)*.5
	var regions: Array[Vector2]=[Vector2(maxf(16.,viewport.y*.59),viewport.y-24.)]
	# Measure live HUD rectangles in viewport coordinates, including CanvasLayer
	# transforms and user scale. No assumptions about hotbar height or position.
	for value in get_tree().get_nodes_in_group("subtitle_obstacle"):
		var control:=value as Control
		if control==null or not control.is_visible_in_tree():continue
		if control is Label and control.text.is_empty():continue
		var rect: Rect2=control.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,control.size)
		if rect.end.x<=left or rect.position.x>=left+width:continue
		var clear: Array[Vector2]=[]
		for region: Vector2 in regions:
			var top:=maxf(region.x,rect.position.y-12.)
			var bottom:=minf(region.y,rect.end.y+12.)
			if top>=bottom:clear.append(region);continue
			if top>region.x:clear.append(Vector2(region.x,top))
			if bottom<region.y:clear.append(Vector2(bottom,region.y))
		regions=clear
	var camera:=get_viewport().get_camera_3d()
	var scores: Dictionary={}
	if is_instance_valid(camera):
		for channel in subtitles:
			if active.has(channel):scores[channel]=_subtitle_score(channel,camera)
	var chosen:=_stable_subtitle(scores,_playback_clock_ms())
	# Audible speech wins. Only authored lecture narration or explicitly addressed
	# nearby replies may display a text fallback; tracking-only replies remain private.
	if chosen.is_empty() and is_instance_valid(camera):
		var highest_priority:=-1
		for channel in subtitles:
			var item: Dictionary=subtitles[channel].item
			var presentation: Dictionary=presentations.get(channel,{})
			if active.has(channel) or not _text_fallback_visible(item,presentation,camera):continue
			if int(item.priority)>highest_priority:chosen=str(channel);highest_priority=int(item.priority)
	var suppressed:=false
	for value in get_tree().get_nodes_in_group("world_subtitles_suppressed"):
		if value is Control and value.is_visible_in_tree():
			suppressed=true
			break
	var shown:=""
	if not suppressed and not chosen.is_empty() and subtitles.has(chosen):
		var label: Label=subtitles[chosen].label
		label.set_anchors_preset(Control.PRESET_TOP_LEFT)
		label.size=Vector2(width,0.)
		var height:=maxf(52.,label.get_minimum_size().y)
		label.size.y=height
		# Prefer the lowest unobstructed region and never overlap controls.
		for slot in range(regions.size()-1,-1,-1):
			var region: Vector2=regions[slot]
			if region.y-region.x<height:continue
			label.position=Vector2(left,region.y-height)
			shown=chosen
			break
	# A redundant hide/show every 100 ms made captions flash even when the
	# loudest speaker had not changed. Only commit actual visibility changes.
	for channel in subtitles:
		var label: Label=subtitles[channel].label
		var visible: bool=str(channel)==shown
		if label.visible!=visible:label.visible=visible

static func _text_fallback_visible(item: Dictionary,presentation: Dictionary,camera: Camera3D) -> bool:
	if presentation.is_empty() or presentation.get("waiting",false) or presentation.get("processing",false) or presentation.get("virtual_audio",false):return false
	var options: Dictionary=item.get("options",{})
	if not bool(options.get("show_subtitles",true)) or bool(options.get("muted",false)):return false
	var lecture:=bool(options.get("lecture_caption_fallback",false))
	var reply:=bool(options.get("reply_caption_fallback",false))
	if not lecture and not reply:return false
	var anchor: Node3D=item.get("anchor")
	if not is_instance_valid(camera) or not is_instance_valid(anchor) or not anchor.is_visible_in_tree():return false
	var radius:=36. if lecture else clampf(float(options.get("reply_caption_range",7.2)),0.,16.)
	return camera.global_position.distance_squared_to(anchor.global_position)<=radius*radius

func _stable_subtitle(scores: Dictionary,now: int) -> String:
	# Missing/muted/stopped/occluded-out-of-range audio is a hard cutoff.
	# A *finite* but quiet sample receives a 500 ms release window.
	for channel in subtitle_tracks.keys():
		if not scores.has(channel) or not is_finite(float(scores[channel])):
			subtitle_tracks.erase(channel)
	for channel in scores:
		var level:=float(scores[channel])
		if not is_finite(level):continue
		var track: Dictionary=subtitle_tracks.get(channel,{"on":-1,"off":-1})
		if level>=SUBTITLE_MIN_DB:
			if int(track.on)<0:track.on=now
			track.off=-1
		elif level<SUBTITLE_OFF_DB:
			track.on=-1
			if int(track.off)<0:track.off=now
		else:
			track.on=-1
			track.off=-1
		subtitle_tracks[channel]=track
	if not subtitle_winner.is_empty():
		if not scores.has(subtitle_winner) or not subtitle_tracks.has(subtitle_winner):
			subtitle_winner=""
		else:
			var current: Dictionary=subtitle_tracks[subtitle_winner]
			if int(current.off)>=0 and now-int(current.off)>=SUBTITLE_OFF_MS:subtitle_winner=""
	if subtitle_winner.is_empty():
		var best:=SUBTITLE_MIN_DB
		for channel in scores:
			var score:=float(scores[channel])
			var track: Dictionary=subtitle_tracks.get(channel,{})
			if is_finite(score) and score>=best and int(track.get("on",-1))>=0 and now-int(track.on)>=SUBTITLE_ON_MS:
				best=score;subtitle_winner=str(channel)
		subtitle_challenger="";subtitle_challenger_since=0
		return subtitle_winner
	var challenger:=""
	var best_level:=float(scores.get(subtitle_winner,-INF))+SUBTITLE_SWITCH_DB
	for channel in scores:
		if channel==subtitle_winner:continue
		var score:=float(scores[channel])
		var track: Dictionary=subtitle_tracks.get(channel,{})
		if is_finite(score) and score>=SUBTITLE_MIN_DB and score>best_level and int(track.get("on",-1))>=0 and now-int(track.on)>=SUBTITLE_ON_MS:
			challenger=str(channel);best_level=score
	if challenger.is_empty():
		subtitle_challenger="";subtitle_challenger_since=0
	elif challenger!=subtitle_challenger:
		subtitle_challenger=challenger;subtitle_challenger_since=now
	elif now-subtitle_challenger_since>=SUBTITLE_SWITCH_MS:
		subtitle_winner=challenger;subtitle_challenger="";subtitle_challenger_since=0
	return subtitle_winner

# A louder challenger needs a modest advantage to avoid flicker; an
# inaudible incumbent is never retained. Selection never alters page clocks.
static func choose_subtitle(scores: Dictionary,previous: String) -> String:
	var winner:=""
	var best: float=SUBTITLE_MIN_DB
	for channel in scores:
		var score:=float(scores[channel])
		if is_finite(score) and score>=best:
			winner=str(channel);best=score
	var old:=float(scores.get(previous,-INF))
	if not winner.is_empty() and not previous.is_empty() and is_finite(old) and old>=SUBTITLE_MIN_DB and best-old<SUBTITLE_SWITCH_DB:return previous
	return winner

func _subtitle_score(channel: String,camera: Camera3D) -> float:
	var subtitle: Dictionary=subtitles[channel]
	var item: Dictionary=subtitle.item
	var anchor: Node3D=item.anchor
	if not is_instance_valid(anchor) or not anchor.is_visible_in_tree():return -INF
	if active.has(channel) and int(active[channel].serial)==int(item.serial):
		var state: Dictionary=active[channel]
		var player: AudioStreamPlayer3D=state.player
		if not is_instance_valid(player) or not player.playing or player.stream_paused:return -INF
		# Track the actual waveform, with a short release through natural gaps.
		var peak: float=state.live_buffer.level() if state.has("live_buffer") else _pcm_level(player.stream,player.get_playback_position())
		# Rolling 100 ms loudness with a slower release through gaps between
		# syllables; thresholds and speaker switching use the smoothed signal.
		var previous:=float(state.get("caption_envelope",0.))
		var envelope:=lerpf(previous,peak,.58 if peak>previous else .22)
		state.caption_envelope=envelope
		# Use the exact attenuation already applied to playback. Its bounded
		# 200 ms acoustic refresh avoids a second raycast for every subtitle.
		return Mixer.perceived_db(player,camera,envelope)
	# World captions represent sound the listener can actually hear. Keep
	# written replies in the interaction UI, never as a floating text fallback.
	return -INF

func _clear_subtitle(channel: String) -> void:
	if not subtitles.has(channel):return
	var label: Label=subtitles[channel].label
	if is_instance_valid(label):label.hide();label.queue_free()
	subtitles.erase(channel)
	subtitle_tracks.erase(channel)
	if subtitle_winner==channel:subtitle_winner=""
	if subtitle_challenger==channel:subtitle_challenger="";subtitle_challenger_since=0
	_layout_subtitles()
