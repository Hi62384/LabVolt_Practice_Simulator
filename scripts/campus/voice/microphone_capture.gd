extends Node
## The only device/buffer owner. Every consumer receives its own packet signal;
## closing a meter or releasing PTT cannot clear another consumer's recording.
signal packet_ready(pcm: PackedByteArray, activity: Dictionary)
signal speech_started(turn_id: int)
signal speech_segment(pcm: PackedByteArray, final: bool, turn_id: int, index: int)
signal state_changed
const RATE := 16000
const PACKET_BYTES := 640
# A bounded ring absorbs the measured ten-second frame stalls while the audio
# thread continues capture. It is never retained or transmitted without consent.
const CAPTURE_BUFFER_SECONDS:=16.0
const NORMAL_DRAIN_BLOCKS:=12
const CATCHUP_DRAIN_BLOCKS:=48
const NORMAL_DRAIN_BUDGET_US:=3500
const CATCHUP_DRAIN_BUDGET_US:=6000
const CATCHUP_THRESHOLD_SECONDS:=.08
const BUS := "SharedMicrophoneCapture"
const SINK := "MicrophoneMonitorSilent"
const Processor = preload("res://scripts/campus/computers/MicrophoneCaptureProcessor.cs")
const Activity = preload("res://scripts/campus/computers/TeacherVoiceActivity.cs")
var processor = Processor.new()
var activity = Activity.new()
var owns_shared_dsp:=false
var consumers: Dictionary = {}
var capture: AudioEffectCapture
var player: AudioStreamPlayer
var pending := PackedByteArray()
var preferences: Dictionary = {}
var diagnostic: Dictionary = {"active": false, "rms": 0.0, "speech": false, "noise_floor": 0.0, "frames_received": 0, "pcm_bytes": 0, "discarded_frames": 0, "stage": "off", "echo_cancellation": "unavailable", "reason": "Microphone is off."}
var device_refresh := 0.0
var last_device_list:=PackedStringArray()
var device_missing := false
var started_at := 0
var last_frame_at := 0
var owned_buses: Array[String] = []
var draining := false
var capture_epoch := 0
var was_paused := false
var next_start_at := 0
var capture_attempts := 0
const MAX_CAPTURE_ATTEMPTS := 3
const RESTART_DELAY_MS := 400
const NO_FRAMES_RESTART_MS := 2500

func _enter_tree() -> void:
 # Temporary capture fixtures preserve their helpers across tree removal.
 # The process-wide owner releases them on exit and can recreate on re-entry.
 if not is_instance_valid(processor):processor=Processor.new()
 if not is_instance_valid(activity):activity=Activity.new()
 owns_shared_dsp=name==&"MicrophoneCapture" and get_parent()==get_tree().root

func _ready() -> void:
 # The singleplayer pause menu still needs the local meter and AudioStreamPlayer.
 process_mode = Node.PROCESS_MODE_ALWAYS
 was_paused = get_tree().paused
 last_device_list=AudioServer.get_input_device_list()

func _has_meter_consumer() -> bool:
 for consumer in consumers:
  if str(consumer).begins_with("meter_"):return true
 return false

func _has_recording_consumer() -> bool:
 # A ready device is not consent to read, store or transmit a player's words.
 for consumer in consumers:
  if consumer in ["device_ready","settings_handoff"]:continue
  if get_tree().paused and not str(consumer).begins_with("meter_"):continue
  return true
 return false

func _pin_settings_handoff() -> void:
 # Only a settings test which actually received audio may hand a *working*
 # capture stream to gameplay. The idle lease is not an audio consumer.
 if not _has_meter_consumer() or consumers.has("settings_handoff"):return
 consumers["settings_handoff"]=true
 diagnostic.consumers=consumers.keys()

static func shared(owner: Node) -> Node:
 # The project autoload is inserted before Main enters the tree. Creating a
 # root child from Main._ready() is invalid during normal engine startup:
 # root is propagating readiness and rejects add_child. The old code returned
 # that detached node, so later settings could create a different working mic.
 var root := owner.get_tree().root
 var service := root.get_node_or_null("MicrophoneCapture")
 if service == null:
  # Custom SceneTree --script harnesses do not always load project autoloads.
  # They call this after root initialization, unlike the real game.
  service = load("res://scripts/campus/voice/microphone_capture.gd").new()
  service.name = "MicrophoneCapture"
  root.add_child(service)
  if not service.is_inside_tree():
   service.free()
   push_error("MicrophoneCapture autoload missing during startup; refusing detached capture service.")
   return null
 return service

func configure(values: Dictionary) -> void:
 var previous_device := str(preferences.get("microphone_device",""))
 var previously_muted: bool=bool(preferences.get("microphone_muted",false)) or preferences.get("microphone_mode","push_to_talk")=="muted"
 preferences = values.duplicate()
 if bool(preferences.get("microphone_muted",false)) or str(preferences.get("microphone_mode","push_to_talk"))=="muted":
  # An explicit mute also revokes any pending settings-to-gameplay lease.
  consumers.erase("settings_handoff")
 var desired := str(preferences.get("microphone_device", "Default")).strip_edges()
 if desired.is_empty():desired = "Default"
 preferences.microphone_device = desired
 var muted: bool=bool(preferences.get("microphone_muted",false)) or preferences.get("microphone_mode","push_to_talk")=="muted"
 if previous_device!=desired or (previously_muted and not muted):
  capture_attempts=0;next_start_at=0
 # Default is the platform's alias, not necessarily an enumerated device name.
 device_missing = not _device_available(desired)
 if not device_missing and AudioServer.input_device != desired and (desired != "Default" or previous_device != desired):
  _stop_device(false)
  next_start_at=0
  AudioServer.input_device = desired
 _sync_device()

func _device_available(device: String) -> bool:
 return device == "Default" or device in AudioServer.get_input_device_list()

func subscribe(consumer: String, enabled: bool) -> void:
 if consumer.is_empty():return
 var was_empty:=consumers.is_empty()
 var was_recording:=_has_recording_consumer()
 if enabled: consumers[consumer] = true
 else: consumers.erase(consumer)
 # Discard idle samples at the authorization boundary. A second consumer
 # joining an active turn does not reset the existing recording.
 if was_recording!=_has_recording_consumer():
  if capture!=null:capture.clear_buffer()
  pending.clear();processor.Reset();activity.Reset()
  diagnostic.rms=0.;diagnostic.peak=0.;diagnostic.speech=false
 if enabled and was_empty:next_start_at=0;capture_attempts=0
 diagnostic.consumers = consumers.keys()
 _sync_device()

func is_active() -> bool:
 return is_instance_valid(player) and player.playing and not player.stream_paused

# Transport status alone is never evidence of real input. This state can
# be queried by gameplay and settings without creating a recording consumer.
func capture_state() -> String:
 if not bool(ProjectSettings.get_setting("audio/driver/enable_input",false)):return "disabled"
 if bool(preferences.get("microphone_muted",false)) or preferences.get("microphone_mode","push_to_talk")=="muted":return "muted"
 if device_missing:return "device_disconnected"
 if consumers.is_empty():return "off"
 if diagnostic.get("stage","")=="retrying":return "recovering"
 if diagnostic.get("stage","") in ["failed","no_frames"]:return "capture_failed"
 if not is_active():return "initializing"
 if not has_recent_frames():return "awaiting_frames"
 return "recording" if _has_recording_consumer() else "ready"

func has_recent_frames() -> bool:
 return is_active() and last_frame_at>0 and Time.get_ticks_msec()-last_frame_at<2000

# Read the audio thread's latest meter for the unmuted capture bus, not
# the oldest PCM waiting for VAD/recording. The downstream sink is muted,
# so this creates neither monitoring playback nor another recording path.
# A sine-equivalent RMS scale retains the settings meter's existing range.
func live_meter_rms() -> float:
 if not is_active() or not can_capture() or not _has_recording_consumer():return 0.
 var bus:=AudioServer.get_bus_index(BUS)
 if bus<0 or AudioServer.is_bus_mute(bus):return 0.
 var peak_db:=maxf(AudioServer.get_bus_peak_volume_left_db(bus,0),AudioServer.get_bus_peak_volume_right_db(bus,0))
 if not is_finite(peak_db) or peak_db<=-90.:return 0.
 return clampf(db_to_linear(peak_db)*.70710678,0.,1.)

func retry_capture() -> void:
 # An explicit retry must never interrupt healthy capture or another consumer.
 if not can_capture() or has_recent_frames():return
 if is_active() and diagnostic.get("stage","")!="no_frames":return
 capture_attempts=0;next_start_at=0
 _stop_device(false)
 _sync_device()

func is_starting() -> bool:
 return not consumers.is_empty() and diagnostic.get("stage","") in ["starting","retrying"]

func can_capture() -> bool:
 return not consumers.is_empty() and not bool(preferences.get("microphone_muted",false)) and preferences.get("microphone_mode","push_to_talk")!="muted" and not device_missing and bool(ProjectSettings.get_setting("audio/driver/enable_input",false))

func _ensure_bus(name: String) -> int:
 var index := AudioServer.get_bus_index(name)
 if index < 0:
  AudioServer.add_bus()
  index = AudioServer.bus_count - 1
  AudioServer.set_bus_name(index,name)
  owned_buses.append(name)
 return index

func _sync_pause_boundary() -> void:
 var paused:=get_tree().paused
 if paused==was_paused:return
 was_paused=paused
 # Reset before any new consumer can arm a PTT turn on the resumed frame.
 activity.Reset()
 pending.clear()
 if capture!=null:capture.clear_buffer()

func _sync_device() -> void:
 if not is_inside_tree():return
 _sync_pause_boundary()
 var muted: bool = bool(preferences.get("microphone_muted",false)) or preferences.get("microphone_mode","push_to_talk") == "muted"
 var input_enabled: bool = bool(ProjectSettings.get_setting("audio/driver/enable_input",false))
 if consumers.is_empty() or muted or device_missing or not input_enabled:
  if is_active() or diagnostic.active:_stop_device(false)
  diagnostic.stage = "unavailable" if device_missing or not input_enabled else "off"
  diagnostic.reason = "Godot microphone input is disabled. Enable audio input and restart the game." if not input_enabled else ("Selected microphone is unavailable. Choose an available input device." if device_missing else ("Microphone is muted." if muted else "Microphone is off."))
  state_changed.emit()
  return
 if is_active(): return
 if capture_attempts>=MAX_CAPTURE_ATTEMPTS or Time.get_ticks_msec()<next_start_at:return
 capture_attempts+=1
 next_start_at=Time.get_ticks_msec()+RESTART_DELAY_MS*(1 << (capture_attempts-1))
 # Capture stays at unity gain and enabled. A separate downstream muted bus
 # prevents local monitoring without suppressing input before the capture effect.
 var sink := _ensure_bus(SINK)
 var bus := _ensure_bus(BUS)
 if sink > bus:
  AudioServer.move_bus(sink,bus)
  sink=AudioServer.get_bus_index(SINK);bus=AudioServer.get_bus_index(BUS)
 AudioServer.set_bus_send(sink,"Master")
 AudioServer.set_bus_mute(sink,true)
 AudioServer.set_bus_volume_db(bus,0.0)
 AudioServer.set_bus_mute(bus,false)
 AudioServer.set_bus_bypass_effects(bus,false)
 AudioServer.set_bus_send(bus,SINK)
 capture=null
 for index in AudioServer.get_bus_effect_count(bus):
  if AudioServer.get_bus_effect(bus,index) is AudioEffectCapture:
   capture=AudioServer.get_bus_effect(bus,index)
   AudioServer.set_bus_effect_enabled(bus,index,true)
   break
 if capture == null:
  capture=AudioEffectCapture.new();capture.buffer_length=CAPTURE_BUFFER_SECONDS
  AudioServer.add_bus_effect(bus,capture)
 capture.buffer_length=CAPTURE_BUFFER_SECONDS
 # AudioStreamMicrophone is a device-backed stream. Do not reuse its old
 # playback after the settings meter or the previous PTT press stopped it.
 if not is_instance_valid(player):
  player=AudioStreamPlayer.new();player.name="SharedInputDevice";player.process_mode=Node.PROCESS_MODE_ALWAYS;add_child(player)
 else:player.stop()
 player.stream=AudioStreamMicrophone.new()
 player.stream_paused=false
 player.bus=BUS;player.volume_db=0.0
 capture.clear_buffer();pending.clear();processor.Reset();activity.Reset();capture_epoch+=1
 started_at=Time.get_ticks_msec();last_frame_at=0
 diagnostic.merge({"frames_received":0,"pcm_bytes":0,"discarded_frames":0,"speech":false,"rms":0.0,"peak":0.0,"stage":"starting","reason":"Starting microphone capture…","input_device":AudioServer.input_device,"requested_input_device":str(preferences.get("microphone_device","Default")),"audio_driver":AudioServer.get_driver_name(),"capture_epoch":capture_epoch,"initialization_ms":0,"first_frame_ms":-1,"clipped_samples_total":0,"capture_processing_ms":0.0,"queued_input_frames":0},true)
 player.play()
 diagnostic.active=is_active()
 if not diagnostic.active:
  diagnostic.stage="retrying" if capture_attempts<MAX_CAPTURE_ATTEMPTS else "failed"
  diagnostic.reason="Opening the selected microphone again…" if capture_attempts<MAX_CAPTURE_ATTEMPTS else "The microphone stream could not start. Check the selected device and Windows microphone permissions."
 state_changed.emit()

func _stop_device(flush: bool) -> void:
 if flush and is_active():finish_turn()
 if is_instance_valid(player):player.stop()
 if capture != null:capture.clear_buffer()
 pending.clear()
 if is_instance_valid(processor):processor.Reset()
 if is_instance_valid(activity):activity.Reset()
 diagnostic.active=false;diagnostic.rms=0.0;diagnostic.peak=0.0;diagnostic.speech=false;diagnostic.last_frame_ms=-1
 state_changed.emit()

func queued_audio_seconds() -> float:
 return float(capture.get_frames_available())/maxf(1.,AudioServer.get_mix_rate()) if capture!=null and is_active() else 0.

func drain_pending() -> void:
 # Used before a manual stop/PTT release: consume the final queued device frames
 # and partial PCM packet while the recording consumer is still subscribed.
 _drain_capture(true)
 if not is_active() or not can_capture() or not _has_recording_consumer():return
 var endpoint: PackedByteArray=processor.FlushPcm()
 pending.append_array(endpoint)
 diagnostic.pcm_bytes=int(diagnostic.get("pcm_bytes",0))+endpoint.size()
 if not pending.is_empty():
  var tail:=pending;pending=PackedByteArray()
  packet_ready.emit(tail,diagnostic.duplicate())
  if not get_tree().paused:_emit_activity(activity.PushPcm(tail,bool(diagnostic.get("speech",false))))

func finish_turn() -> void:
 drain_pending()
 _emit_activity(activity.Flush())

func reset_turn() -> void:
 # Reset segmentation only; packet recording and other subscribers continue.
 activity.Reset()

func begin_explicit_turn() -> void:
 # A deliberate PTT press defines an utterance, even when quiet speech does
 # not cross the automatic VAD threshold. Release ends it, not a quiet pause.
 _emit_activity(activity.BeginExplicitTurn())
 _drain_capture()

func _process(delta: float) -> void:
 var paused:=get_tree().paused
 if paused!=was_paused:_sync_device()
 # Hardware recovery and idle-frame disposal continue even when the game is
 # paused. The consumer gate below allows the explicit settings meter but
 # discards every other paused stream without packet delivery.
 device_refresh += delta
 if device_refresh >= 1.0:
  device_refresh=0.0
  var devices:=AudioServer.get_input_device_list()
  var changed:=devices!=last_device_list
  last_device_list=devices
  var desired:=str(preferences.get("microphone_device","Default"))
  var missing:=not _device_available(desired)
  if missing!=device_missing or (changed and not has_recent_frames()):
   device_missing=missing
   if not missing:
    capture_attempts=0;next_start_at=0
    if is_active() and not has_recent_frames():_stop_device(false)
    if desired!="Default" and AudioServer.input_device!=desired:AudioServer.input_device=desired
   _sync_device()
  elif not consumers.is_empty() and not is_active():_sync_device()
 if not is_active() or capture == null:
  if can_capture() and Time.get_ticks_msec()>=next_start_at:_sync_device()
  return
 _drain_capture()
 var now:=Time.get_ticks_msec()
 diagnostic.input_device=AudioServer.input_device
 if now-maxi(started_at,last_frame_at)>2000:
  diagnostic.stage="no_frames"
  diagnostic.reason="The microphone stream started but no audio frames arrived. Check Windows microphone permission, input device, and the Mono game build."
  # A device can report playing while failing to deliver its first frame.
  # Recover the settings-to-gameplay handoff without losing working captures.
  if now-maxi(started_at,last_frame_at)>=NO_FRAMES_RESTART_MS and capture_attempts<MAX_CAPTURE_ATTEMPTS:
   _stop_device(false);diagnostic.stage="retrying";diagnostic.reason="Reopening microphone: no input frames received."
   next_start_at=now+RESTART_DELAY_MS*(1 << maxi(0,capture_attempts-1))
 elif _has_recording_consumer() and diagnostic.get("frames_received",0)>0 and diagnostic.get("peak",0.0)<.00001:
  diagnostic.reason="Audio frames are arriving, but the input is silent. Check the microphone's hardware mute and input level."

static func capture_chunk_size(available: int,rate: float,flush_partial: bool=false) -> int:
 var block:=maxi(1,roundi(rate*.02))
 if available>=block:return block
 return maxi(0,available) if flush_partial else 0

func _drain_capture(flush_partial:=false) -> void:
 if draining or not is_active() or capture == null:return
 if not _has_recording_consumer():
  # Keep the OS stream warm for instant push-to-talk without retaining idle
  # conversations. Observe only whether device frames actually arrive.
  var available:=capture.get_frames_available()
  if available>0:
   capture.clear_buffer()
   last_frame_at=Time.get_ticks_msec()
   capture_attempts=0
   if int(diagnostic.get("first_frame_ms",-1))<0:
    diagnostic.first_frame_ms=last_frame_at
    diagnostic.initialization_ms=last_frame_at-started_at
   diagnostic.frames_received=int(diagnostic.get("frames_received",0))+available
   diagnostic.last_frame_ms=last_frame_at
   diagnostic.stage="ready"
   diagnostic.reason="Microphone frames received. Awaiting an authorized recording."
  return
 draining=true
 var started_us:=Time.get_ticks_usec()
 var rate:=AudioServer.get_mix_rate()
 # Leave incomplete input blocks in the capture ring until they reach 20 ms.
 # Previously a high-FPS render could classify several short chunks but give
 # the complete PCM packet only the last chunk's VAD decision. Flush the
 # final partial block explicitly before stopping a manual/PTT recording.
 var available:=capture.get_frames_available()
 diagnostic.capture_input_rate=rate
 diagnostic.output_rate=RATE
 diagnostic.capture_buffer_seconds=CAPTURE_BUFFER_SECONDS
 diagnostic.peak_queued_input_frames=maxi(int(diagnostic.get("peak_queued_input_frames",0)),available)
 diagnostic.capture_backlog_seconds=float(available)/maxf(1.,rate)
 diagnostic.sensitivity=float(preferences.get("teacher_mic_sensitivity",1.0))
 diagnostic.sensitivity_changes_vad_threshold=true
 diagnostic.noise_gate_enabled=bool(preferences.get("microphone_noise_gate",true))
 diagnostic.discarded_frames=capture.get_discarded_frames()
 # When gameplay hitches, drain faster without discarding recorded speech.
 # The budget still bounds work per ordinary frame; explicit stop flushes.
 var catching_up:=float(available)/maxf(1.,rate)>CATCHUP_THRESHOLD_SECONDS
 var max_blocks:=CATCHUP_DRAIN_BLOCKS if catching_up else NORMAL_DRAIN_BLOCKS
 var budget_us:=CATCHUP_DRAIN_BUDGET_US if catching_up else NORMAL_DRAIN_BUDGET_US
 var blocks:=0
 while available>0:
  if not flush_partial and (blocks>=max_blocks or (blocks>0 and Time.get_ticks_usec()-started_us>budget_us)):break
  blocks+=1
  var count:=capture_chunk_size(available,rate,flush_partial)
  if count<=0:break
  var frames:=capture.get_buffer(count)
  if frames.is_empty():break
  # Estimated age of the newest sample in this block. Real-time voice
  # transport can reject stale speech; full recording consumers keep it.
  diagnostic.packet_age_ms=maxf(0.,float(available-frames.size())*1000./maxf(1.,rate))+float(Time.get_ticks_usec()-started_us)/1000.
  last_frame_at=Time.get_ticks_msec()
  capture_attempts=0
  if int(diagnostic.get("first_frame_ms",-1))<0:
   diagnostic.first_frame_ms=last_frame_at
   diagnostic.initialization_ms=last_frame_at-started_at
  diagnostic.frames_received=int(diagnostic.frames_received)+frames.size()
  diagnostic.last_frame_ms=last_frame_at
  _pin_settings_handoff()
  var processed: Dictionary=processor.Process(frames,rate,float(preferences.get("teacher_mic_sensitivity",1.0)),bool(preferences.get("microphone_noise_gate",true)))
  if processed.has("pcm"):
   diagnostic.merge(processed,true);diagnostic.erase("pcm")
   diagnostic.clipped_samples_total=int(diagnostic.get("clipped_samples_total",0))+int(processed.get("clipped_samples",0))
   diagnostic.stage="speech_detected" if processed.get("speech",false) else "frames_received"
   diagnostic.reason="Speech detected locally." if processed.get("speech",false) else "Receiving microphone audio locally."
   diagnostic.pcm_bytes=int(diagnostic.pcm_bytes)+processed.pcm.size()
   pending.append_array(processed.pcm)
   while pending.size()>=PACKET_BYTES:
    var pcm:=pending.slice(0,PACKET_BYTES);pending=pending.slice(PACKET_BYTES)
    packet_ready.emit(pcm,diagnostic.duplicate())
    if not get_tree().paused:_emit_activity(activity.PushPcm(pcm,bool(processed.speech)))
  # Signals may close a consumer or stop the last active device.
  if not is_active():break
  available-=count
 diagnostic.queued_input_frames=capture.get_frames_available() if is_active() and capture!=null else 0
 diagnostic.remaining_capture_backlog_seconds=float(diagnostic.queued_input_frames)/maxf(1.,rate)
 diagnostic.capture_processing_us=Time.get_ticks_usec()
 diagnostic.capture_processing_ms=float(int(diagnostic.capture_processing_us)-started_us)/1000.
 diagnostic.max_capture_processing_ms=maxf(float(diagnostic.get("max_capture_processing_ms",0.)),float(diagnostic.capture_processing_ms))
 diagnostic.drain_budget_reached=int(diagnostic.queued_input_frames)>=roundi(rate*.02)
 draining=false

func _emit_activity(result: Dictionary) -> void:
 if get_tree().paused:return
 if result.get("onset",false):speech_started.emit(int(result.turn_id))
 if result.has("audio"):
  speech_segment.emit(result.audio,not bool(result.get("continued",false)),int(result.turn_id),int(result.get("segment",0)))

func _exit_tree() -> void:
 _stop_device(false)
 for bus in [BUS,SINK]:
  if bus not in owned_buses:continue
  var index:=AudioServer.get_bus_index(bus)
  if index>0:AudioServer.remove_bus(index)
 owned_buses.clear()
 # Dispose the process-wide native services while the autoload is exiting
 # the tree, before late PREDELETE/Mono shutdown and after Main has exited.
 if owns_shared_dsp:
  preload("res://scripts/campus/voice/audio_voice_mixer.gd").release_processor()
  _release_native_helpers()
  owns_shared_dsp=false

func _release_native_helpers() -> void:
 if is_instance_valid(player):player.stop()
 if capture!=null:capture.clear_buffer()
 pending.clear()
 if is_instance_valid(processor):processor.Release()
 if is_instance_valid(activity):activity.Release()
 processor=null;activity=null

func _notification(what: int) -> void:
 if what!=NOTIFICATION_PREDELETE:return
 # A detached temporary fixture still owns its native helpers. Cleanup is
 # idempotent when the autoload has already released them in _exit_tree.
 _release_native_helpers()
