extends Node3D
## One shared microphone source routes opt-in proximity speech and private phone calls.
## PCM is relayed by the host, bounded and routed to nearby players only.
const SAMPLE_RATE:=16000
const PACKET_SECONDS:=0.02
const MAX_RANGE:=24.0
const Mixer=preload("res://scripts/campus/voice/audio_voice_mixer.gd")
var game: Node
var capture: AudioEffectCapture
var mic: AudioStreamPlayer
var microphone: Node
var packet_activity: Dictionary = {}
var voice_hangover_until := 0
var dropped_packets := 0
var stale_local_packets := 0
const MAX_LIVE_PACKET_AGE_MS:=200.0
var talking:=false
var last_packet:={}
var packet_budget:={}
const PACKET_RATE:=60.0
const PACKET_BURST:=12.0
var remotes:={}
var badge: Label
var mic_meter: TextureProgressBar
var mic_meter_level:=0.0
var refresh:=0.0
var call_players:={}
var call_last:={}
const MIC_ICON=preload("res://assets/campus/ui/microphone.svg")
var teacher_sound=preload("res://scripts/campus/voice/teacher_sound_activity.gd").new()
var teacher_sensitivity:={}
var sensitivity_refresh:=0.0

func build(owner_game: Node) -> void:
 game=owner_game
 microphone=preload("res://scripts/campus/voice/microphone_capture.gd").shared(self)
 microphone.configure(game.client_preferences.values if game.get("client_preferences")!=null else {})
 microphone.packet_ready.connect(_on_microphone_packet)
 var layer:=CanvasLayer.new();layer.layer=33;add_child(layer)
 var badge_row:=HBoxContainer.new();badge_row.position=Vector2(16,244);layer.add_child(badge_row)
 var meter:=TextureProgressBar.new();meter.texture_under=MIC_ICON;meter.texture_progress=MIC_ICON
 meter.tint_under=Color(.34,.42,.43);meter.tint_progress=Color.WHITE;meter.max_value=1.;meter.step=0.
 meter.fill_mode=TextureProgressBar.FILL_BOTTOM_TO_TOP;meter.mouse_filter=Control.MOUSE_FILTER_IGNORE
 mic_meter=meter;badge_row.add_child(meter)
 badge=Label.new();badge.text="MIC";badge.add_theme_font_size_override("font_size",16);badge.add_theme_color_override("font_color",Color("9cebd0"));badge.add_theme_color_override("font_outline_color",Color("102a33"));badge.add_theme_constant_override("outline_size",5);badge_row.hide();badge_row.add_child(badge)
 game.session.roster_changed.connect(_prune)
 game.session.leaving.connect(_stop)
 game.session.leaving.connect(_clear_call_players)
 if is_instance_valid(game.get("smartphones")):game.smartphones.comm.changed.connect(_sync_call_state)

func _process(delta: float) -> void:
 if not is_instance_valid(game) or not is_instance_valid(game.front):return
 var prefs: Dictionary=game.client_preferences.values if game.get("client_preferences")!=null else {}
 _sync_microphone(prefs,Input.is_physical_key_pressed(KEY_V))
 badge.get_parent().visible=talking
 _update_mic_meter(delta,prefs)
 _sync_call_state()
 if talking:
  sensitivity_refresh-=delta
  if sensitivity_refresh<=0.0:
   sensitivity_refresh=2.0
   var sensitivity: float=clampf(float(game.client_preferences.values.get("teacher_mic_sensitivity",1.0)),.5,2.0)
   if multiplayer.is_server():teacher_sensitivity[multiplayer.get_unique_id()]=sensitivity
   elif game.session.online:_set_teacher_sensitivity.rpc_id(1,sensitivity)
  pass
 refresh+=delta
 if refresh<.1:return
 refresh=0.0
 for peer in remotes.keys():
  _position_speaker(peer,remotes[peer].player)
 for peer in remotes.keys()+call_last.keys():
  var avatar: Node3D=game.avatars.get(peer)
  if not is_instance_valid(avatar):continue
  var icon: Sprite3D=avatar.get_node_or_null("VoiceIndicator")
  if icon==null:
   icon=Sprite3D.new();icon.name="VoiceIndicator";icon.texture=MIC_ICON;icon.pixel_size=.0035;icon.billboard=BaseMaterial3D.BILLBOARD_ENABLED;icon.position.y=2.30;avatar.add_child(icon)
  var proximity_last:=int(remotes.get(peer,{}).get("last",0))
  icon.visible=Time.get_ticks_msec()-maxi(proximity_last,int(call_last.get(peer,0)))<350

func _input(event: InputEvent) -> void:
 if not event is InputEventKey or event.physical_keycode != KEY_V or event.echo:return
 if not is_instance_valid(game) or not is_instance_valid(microphone):return
 var assistant: Node=game.get("study_assistant")
 if not is_instance_valid(assistant) or not assistant.local_open():return
 _sync_microphone(game.client_preferences.values,event.pressed)

func _sync_microphone(prefs: Dictionary,study_held: bool) -> void:
 var on_call: bool=is_instance_valid(game.get("smartphones")) and game.smartphones.comm.local_call.get("state","")=="active"
 var focus:=get_viewport().gui_get_focus_owner()
 var mode:=str(prefs.get("microphone_mode","push_to_talk"))
 var study_open: bool=is_instance_valid(game.get("study_assistant")) and game.study_assistant.local_open()
 var permitted: bool=game.front.in_game and get_window().has_focus() and (game.player.enabled or on_call or study_open) and not game.player.chat_typing and not (focus is LineEdit or focus is TextEdit) and not game.front.screen.visible and (Input.mouse_mode==Input.MOUSE_MODE_CAPTURED or on_call or study_open)
 # Device lifetime is independent of the held key. Idle PCM is discarded;
 # only live recording/test consumers authorize packet delivery.
 var ready: bool=game.front.in_game and not bool(prefs.get("microphone_muted",false)) and mode!="muted"
 if ready!=microphone.consumers.has("device_ready"):
  if ready:microphone.configure(prefs)
  microphone.subscribe("device_ready",ready)
 if ready and microphone.consumers.has("settings_handoff"):
  # Claim the verified settings stream before releasing its transitional
  # lease. Never close/reopen the physical device between these two screens.
  microphone.subscribe("settings_handoff",false)
 var active: bool=permitted and not bool(prefs.get("microphone_muted",false)) and mode!="muted" and (study_held if study_open else (mode=="voice_activation" or (mode=="push_to_talk" and game.player.down("voice"))))
 var assistant: Node=game.get("study_assistant")
 var record_study: bool=study_open and active and assistant.can_record()
 var drained := false
 if is_instance_valid(assistant) and assistant.recording_held and not record_study:
  var released: bool=study_open and permitted and ready and not study_held
  if released:
   microphone.drain_pending()
   drained=true
  assistant.finish_recording(released)
 if record_study and not assistant.recording_held:
  assistant.begin_recording()
 if active!=talking:
  if not drained and talking and not active and permitted and mode=="push_to_talk" and not bool(prefs.get("microphone_muted",false)):
   if not microphone.consumers.has("npc_conversation"):microphone.drain_pending()
  talking=active
  if active:microphone.configure(prefs)
  microphone.subscribe("human_voice",active)
  if active and mode=="push_to_talk" and microphone.diagnostic.get("stage","") in ["failed","no_frames"]:microphone.retry_capture()
  capture=microphone.capture;mic=microphone.player

static func meter_fill(rms: float) -> float:
 # A 45 dB speech range keeps soft input visible without saturating normal speech.
 if not is_finite(rms) or rms<=0.:return 0.
 return clampf((linear_to_db(maxf(rms,.00001))+60.)/45.,0.,1.)

static func advance_meter(current: float,target: float,delta: float) -> float:
 # The attack is immediate; only the release is smoothed.
 return target if target>=current else move_toward(current,target,maxf(delta,0.)*6.)

static func live_packet_fresh(activity: Dictionary) -> bool:
 var age:=float(activity.get("packet_age_ms",0.))
 return is_finite(age) and age<=MAX_LIVE_PACKET_AGE_MS

func _update_mic_meter(delta: float,prefs: Dictionary) -> void:
 if not is_instance_valid(mic_meter) or not is_instance_valid(microphone):return
 var fresh: bool=talking and microphone.is_active() and microphone.has_recent_frames()
 var level:=meter_fill(microphone.live_meter_rms()) if fresh else 0.
 mic_meter_level=advance_meter(mic_meter_level,level,delta) if talking else 0.
 mic_meter.value=mic_meter_level
 if talking:
  badge.tooltip_text=str(microphone.diagnostic.get("reason",""))
  if microphone.is_starting() or (microphone.is_active() and int(microphone.diagnostic.get("first_frame_ms",-1))<0 and microphone.diagnostic.get("stage","")!="no_frames"):badge.text="MIC · CONNECTING"
  elif not microphone.is_active():
   var stage:=str(microphone.diagnostic.get("stage",""))
   badge.text="MIC · INPUT DISABLED" if not bool(ProjectSettings.get_setting("audio/driver/enable_input",false)) else "MIC · DEVICE MISSING" if microphone.device_missing else "MIC · RECONNECTING" if stage=="retrying" else "MIC · CAPTURE FAILED"
  elif microphone.diagnostic.get("stage","")=="no_frames":badge.text="MIC · NO INPUT FRAMES"
  elif not fresh or level<=0.:badge.text="MIC · SILENT INPUT"
  elif not bool(prefs.get("teacher_automatic_conversation",false)):badge.text="MIC · NPC OFF"
  else:badge.text="MIC"

func _capture_audio() -> void:
 # Capture is drained exclusively by MicrophoneCapture, including settings and NPC users.
 pass

func _on_microphone_packet(packet: PackedByteArray, activity: Dictionary) -> void:
 # Signals are delivered even to paused nodes; the local settings meter must
 # never send a microphone sample to proximity chat or classroom observers.
 if get_tree().paused or not is_instance_valid(game) or game.front.screen.visible:return
 packet_activity=activity
 if not talking:return
 if is_instance_valid(game.get("study_assistant")):game.study_assistant.accept_local_pcm(packet)
 if packet.size()!=int(SAMPLE_RATE*PACKET_SECONDS)*2:return
 var prefs: Dictionary=game.client_preferences.values if game.get("client_preferences")!=null else {}
 if bool(prefs.get("microphone_muted",false)):return
 # Do not replay seconds of old voice after a stalled frame. The NPC/STT
 # router and explicit recording subscribers still receive every PCM packet.
 if not live_packet_fresh(activity):stale_local_packets+=1;return
 if activity.get("speech",false):voice_hangover_until=Time.get_ticks_msec()+300
 if str(prefs.get("microphone_mode","push_to_talk"))=="voice_activation" and Time.get_ticks_msec()>voice_hangover_until:return
 var detect: bool=bool(prefs.get("teacher_mic_detection",true))
 var on_call: bool=is_instance_valid(game.get("smartphones")) and game.smartphones.comm.local_call.get("state","")=="active"
 # Private calls never route their microphone to NPC AI/hearing.
 if on_call:detect=false
 if not game.session.online:
  if detect and multiplayer.is_server():_observe_teacher_sound(multiplayer.get_unique_id(),packet)
  return
 if multiplayer.is_server():_relay(multiplayer.get_unique_id(),packet,detect)
 else:_submit.rpc_id(1,packet,detect)

@rpc("any_peer","call_remote","unreliable_ordered",9)
func _submit(packet: PackedByteArray,detect: bool=true) -> void:
 if multiplayer.is_server():_relay(multiplayer.get_remote_sender_id(),packet,detect)

func _relay(peer: int,packet: PackedByteArray,detect: bool=true) -> void:
 if not game.session.roster.has(peer) or packet.size()!=int(SAMPLE_RATE*PACKET_SECONDS)*2:return
 if not detect:teacher_sound.forget(peer)
 var now:=Time.get_ticks_msec()
 # Audio is produced in 20 ms blocks but arrives in render/network batches.
 # Rejecting every second packet within 10 ms discarded ordinary speech at
 # 30 FPS and after brief frame hitches. A token bucket bounds floods while
 # preserving legitimate batches without delaying or copying their audio.
 if not _packet_allowed(peer,now):dropped_packets+=1;return
 last_packet[peer]=now
 var source: Vector3=_position(peer)
 var private_call: bool=is_instance_valid(game.get("smartphones")) and game.smartphones.comm.calls.get(peer,{}).get("state","")=="active"
 if not source.is_finite():return
 if detect and not private_call:_observe_teacher_sound(peer,packet)
 for target in game.session.roster:
  if int(target)==peer:continue
  if is_instance_valid(game.get("smartphones")) and game.smartphones.comm.connected(peer,int(target)):
   if int(target)==multiplayer.get_unique_id():_play_call_packet(peer,packet)
   elif game.session.peer_connected_now(int(target)):_receive_call.rpc_id(int(target),peer,packet)
   continue
  if private_call:continue
  var destination: Vector3=_position(int(target))
  if not destination.is_finite() or source.distance_squared_to(destination)>MAX_RANGE*MAX_RANGE:continue
  if int(target)==multiplayer.get_unique_id():_play_packet(peer,packet)
  elif game.session.peer_connected_now(int(target)):_receive.rpc_id(int(target),peer,packet)

func _packet_allowed(peer: int,now: int) -> bool:
 var budget: Dictionary=packet_budget.get(peer,{"tokens":PACKET_BURST,"at":now}) if last_packet.has(peer) else {"tokens":PACKET_BURST,"at":now}
 budget.tokens=minf(PACKET_BURST,float(budget.tokens)+maxf(0.,float(now-int(budget.at)))*PACKET_RATE/1000.)
 budget.at=now;packet_budget[peer]=budget
 if float(budget.tokens)<1.:return false
 budget.tokens=float(budget.tokens)-1.
 return true

@rpc("authority","call_remote","unreliable_ordered",9)
func _receive(peer: int,packet: PackedByteArray) -> void:
 if multiplayer.get_remote_sender_id()!=1 or not game.session.roster.has(peer) or packet.size()!=int(SAMPLE_RATE*PACKET_SECONDS)*2:return
 _play_packet(peer,packet)

@rpc("authority","call_remote","unreliable_ordered",9)
func _receive_call(peer: int,packet: PackedByteArray) -> void:
 if multiplayer.get_remote_sender_id()!=1 or not game.session.roster.has(peer) or packet.size()!=int(SAMPLE_RATE*PACKET_SECONDS)*2:return
 if game.smartphones.comm.local_call.get("state","")!="active" or int(game.smartphones.comm.local_call.get("peer",0))!=peer:return
 _play_call_packet(peer,packet)

func _play_call_packet(peer: int,packet: PackedByteArray) -> void:
 call_last[peer]=Time.get_ticks_msec()
 if not call_players.has(peer):
  var stream:=AudioStreamGenerator.new();stream.mix_rate=SAMPLE_RATE;stream.buffer_length=.3
  var player:=AudioStreamPlayer.new();player.stream=stream;player.bus="PhoneCalls" if AudioServer.get_bus_index("PhoneCalls")>=0 else "Master";add_child(player);player.play();call_players[peer]=player
 var playback: AudioStreamGeneratorPlayback=call_players[peer].get_stream_playback()
 if playback==null:return
 var count:=int(packet.size()/2)
 if not playback.can_push_buffer(count):playback.clear_buffer()
 var frames:=PackedVector2Array();frames.resize(count)
 for i in count:
  var sample: float=float(packet.decode_s16(i*2))/32768.0;frames[i]=Vector2(sample,sample)
 playback.push_buffer(frames)

func _position(peer: int) -> Vector3:
 if peer==multiplayer.get_unique_id():return game.player.global_position
 return game.session.poses.get(peer,{}).get("position",Vector3.INF)

func _play_packet(peer: int,packet: PackedByteArray) -> void:
 if not remotes.has(peer):_create_remote(peer)
 var voice: Dictionary=remotes[peer];voice.last=Time.get_ticks_msec()
 var playback: AudioStreamGeneratorPlayback=voice.player.get_stream_playback()
 if playback==null:return
 var count:=int(packet.size()/2)
 if not playback.can_push_buffer(count):playback.clear_buffer()
 var frames:=PackedVector2Array();frames.resize(count)
 for i in count:
  var sample:=float(packet.decode_s16(i*2))/32768.0
  frames[i]=Vector2(sample,sample)
 playback.push_buffer(frames)

func _create_remote(peer: int) -> void:
 var stream:=AudioStreamGenerator.new();stream.mix_rate=SAMPLE_RATE;stream.buffer_length=.3
 var player:=AudioStreamPlayer3D.new()
 player.stream=stream
 player.bus="HumanVoice" if AudioServer.get_bus_index("HumanVoice")>=0 else "Master"
 player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
 player.volume_db=-63.0
 player.max_distance=MAX_RANGE
 add_child(player)
 _position_speaker(peer,player)
 player.play()
 remotes[peer]={"player":player,"last":0}

func _position_speaker(peer: int,speaker: AudioStreamPlayer3D) -> void:
 var point: Vector3=game.session.poses.get(peer,{}).get("position",Vector3.INF)
 if not point.is_finite():
  speaker.volume_db=-63.0
  return
 var pose: Dictionary=game.session.poses.get(peer,{})
 speaker.global_position=point+Vector3.UP*(1.16 if bool(pose.get("seated",false)) else 1.6)
 var camera:=get_viewport().get_camera_3d()
 var listener: Vector3=camera.global_position if is_instance_valid(camera) else game.player.global_position+Vector3.UP*1.5
 var distance:=speaker.global_position.distance_to(listener)
 var level:=minf(1.0,5.0/maxf(5.0,distance))*(1.0-smoothstep(MAX_RANGE*.7,MAX_RANGE,distance))
 speaker.volume_db=linear_to_db(maxf(.001,level))-3.0
 if is_instance_valid(camera):Mixer.update_occlusion(speaker,speaker,camera,speaker.volume_db)

func _stop() -> void:
 talking=false
 mic_meter_level=0.
 if is_instance_valid(mic_meter):mic_meter.value=0.
 sensitivity_refresh=0.0
 var peer:=multiplayer.multiplayer_peer
 if peer!=null and peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and multiplayer.is_server():
  teacher_sound.forget(multiplayer.get_unique_id())
 if is_instance_valid(microphone):
  microphone.subscribe("human_voice",false)
  microphone.subscribe("device_ready",false)
  microphone.subscribe("settings_handoff",false)
 if is_instance_valid(badge):badge.get_parent().hide()
func _clear_call_players() -> void:
 for player in call_players.values():
  if is_instance_valid(player):player.queue_free()
 call_players.clear()
 call_last.clear()
 teacher_sound.state.clear()
 teacher_sensitivity.clear()
 packet_budget.clear();last_packet.clear()
 _refresh_call_indicators()
func _sync_call_state() -> void:
 if not is_instance_valid(game) or not is_instance_valid(game.get("smartphones")):return
 var call: Dictionary=game.smartphones.comm.local_call
 var active_peer:=int(call.get("peer",0)) if call.get("state","")=="active" else 0
 for peer in call_players.keys():
  if int(peer)!=active_peer:
   if is_instance_valid(call_players[peer]):call_players[peer].stop();call_players[peer].queue_free()
   call_players.erase(peer)
   call_last.erase(peer)
 _refresh_call_indicators()
func _refresh_call_indicators() -> void:
 if not is_instance_valid(game):return
 for peer in game.avatars.keys():
  var avatar: Node3D=game.avatars.get(peer)
  if not is_instance_valid(avatar):continue
  var icon: Sprite3D=avatar.get_node_or_null("VoiceIndicator")
  if icon!=null:icon.visible=Time.get_ticks_msec()-maxi(int(remotes.get(peer,{}).get("last",0)),int(call_last.get(peer,0)))<350
func _prune() -> void:
 for peer in teacher_sound.state.keys():
  if not game.session.roster.has(peer):teacher_sound.forget(peer)
 for peer in last_packet.keys():
  if not game.session.roster.has(peer):last_packet.erase(peer);packet_budget.erase(peer)
 for peer in teacher_sensitivity.keys():
  if not game.session.roster.has(peer):teacher_sensitivity.erase(peer)
 for peer in call_players.keys():
  if not game.session.roster.has(peer):call_players[peer].queue_free();call_players.erase(peer);call_last.erase(peer)
 for peer in remotes.keys():
  if not game.session.roster.has(peer):
   var data: Dictionary=remotes[peer]
   if is_instance_valid(data.player):data.player.queue_free()
   remotes.erase(peer)
   last_packet.erase(peer)

func _observe_teacher_sound(peer: int,packet: PackedByteArray) -> void:
 # Recognition handles the meaning of an addressed question. Loudness alone
 # must not also punish an ordinary academic turn as unrelated classroom noise.
 if is_instance_valid(game.get("faculty")):
  var natural: Variant=game.faculty.get("natural_voice")
  if is_instance_valid(natural) and natural.has_method("addressed_speech_active") and natural.addressed_speech_active(peer):
   teacher_sound.forget(peer)
   return
 if peer!=multiplayer.get_unique_id():
  var last_poses: Variant=game.session.get("last_pose")
  if last_poses is Dictionary and (not last_poses.has(peer) or int(last_poses[peer])<=0 or Time.get_ticks_msec()-int(last_poses[peer])>3000):
   teacher_sound.forget(peer)
   return
 var strength: float=teacher_sound.observe(peer,packet,Time.get_ticks_msec(),float(teacher_sensitivity.get(peer,1.0)))
 if strength<=0.0 or not is_instance_valid(game.get("faculty")):return
 var point:=_position(peer)
 if not point.is_finite():return
 var room: String=game.campus.registry.locate(point)
 game.faculty.report_event(peer,room,"voice_noise",point,strength)

@rpc("any_peer","call_remote","reliable")
func _set_teacher_sensitivity(value: float) -> void:
 var peer:=multiplayer.get_remote_sender_id()
 if not multiplayer.is_server() or not game.session.roster.has(peer) or not is_finite(value):return
 teacher_sensitivity[peer]=clampf(value,.5,2.0)
func _exit_tree() -> void:
 _stop()
 if is_instance_valid(microphone) and microphone.packet_ready.is_connected(_on_microphone_packet):microphone.packet_ready.disconnect(_on_microphone_packet)
