extends Node
## Explicitly enabled proximity voice turns use the same authoritative character queue as text.
const Targeting=preload("res://scripts/campus/voice/conversation_targeting.gd")
const TeacherAI=preload("res://scripts/campus/academics/teacher_ai.gd")
const MAX_AUDIO_BYTES:=5760000
const CHUNK_BYTES:=12000
var game: Node
var faculty: Node
var microphone: Node
var current: Dictionary={}
var turn: Dictionary={}
var local_token:=0
var remote_turns: Dictionary={}
var transfers: Dictionary={}
var last_requests: Dictionary={}
var accepted_tokens: Dictionary={}
var cooldown_until:=0
var refresh:=0.0
var capture_enabled:=false
var armed_capture_epoch:=-1
var interrupt_key_held:=false
var hearing_label: Label3D
var hearing_anchor: WeakRef
var hearing_until:=0
var hearing_target: Dictionary={}
var hearing_manual:=false
var hearing_visible:=false
var hearing_visibility_at:=0
var diagnostic: Dictionary={"target":"","reason":"NPC recognition is disabled.","state":"off","last_error":"","segments":0}

func build(owner: Node, owner_faculty: Node) -> void:
 game=owner;faculty=owner_faculty
 microphone=preload("res://scripts/campus/voice/microphone_capture.gd").shared(self)
 microphone.speech_started.connect(_speech_started)
 microphone.speech_segment.connect(_speech_segment)
 microphone.packet_ready.connect(_packet)
 game.session.leaving.connect(clear_session)

# Isolate only OS input sampling so a headless recorded-speech fixture can
# exercise the same permissions, targeting, capture and host submission.
func _input_window_focused() -> bool:return get_window().has_focus()
func _ptt_pressed() -> bool:return game.player.down("voice")

func _submission_permitted() -> bool:
 if not is_instance_valid(game) or get_tree().paused:return false
 var prefs: Dictionary=game.client_preferences.values
 if not prefs.get("teacher_automatic_conversation",false) or prefs.get("microphone_muted",false) or prefs.get("microphone_mode","push_to_talk")=="muted":return false
 if not game.front.in_game or game.front.screen.visible or not game.player.enabled or game.player.chat_typing or not _input_window_focused():return false
 var focus:=get_viewport().gui_get_focus_owner()
 if focus is LineEdit or focus is TextEdit:return false
 if is_instance_valid(game.get("smartphones")) and game.smartphones.comm.local_call.get("state","")=="active":return false
 return true

func _permitted() -> bool:
 if not _submission_permitted():return false
 var mode:=str(game.client_preferences.values.get("microphone_mode","push_to_talk"))
 return mode=="voice_activation" or (mode=="push_to_talk" and _ptt_pressed())

func invalidate_stale_contexts() -> void:
 if not multiplayer.is_server():return
 for peer in remote_turns.keys():
  var state: Dictionary=remote_turns[peer]
  if state.has("stamp") and not faculty.voice_context_stamp_current(int(peer),state.stamp):_cancel_host(int(peer),str(state.token),"The conversation ended because the classroom or player context changed.")

func _process(delta: float) -> void:
 _step_hearing()
 if not is_instance_valid(microphone) or not is_instance_valid(game) or not is_instance_valid(faculty):return
 invalidate_stale_contexts()
 var capture_requested:=_permitted()
 if capture_requested!=capture_enabled:
  if capture_enabled and not capture_requested and _submission_permitted() and game.client_preferences.values.get("microphone_mode","")=="push_to_talk" and armed_capture_epoch==int(microphone.capture_epoch):microphone.finish_turn()
  capture_enabled=capture_requested
  armed_capture_epoch=-1
  if capture_enabled:microphone.configure(game.client_preferences.values)
  microphone.subscribe("npc_conversation",capture_enabled)
 if not turn.is_empty() and int(turn.get("capture_epoch",microphone.capture_epoch))!=int(microphone.capture_epoch):
  cancel_current()
  diagnostic.reason="The microphone device changed. Please repeat the question."
 if capture_enabled and not microphone.is_active():
  if not current.is_empty() or not turn.is_empty():cancel_current()
  armed_capture_epoch=-1
  diagnostic.state="microphone_starting" if microphone.is_starting() else "microphone_unavailable";diagnostic.reason=str(microphone.diagnostic.get("reason","Microphone capture stopped."))
  return
 # A PTT press may have preceded the OS opening its input stream. Arm the
 # explicit recording once per actual capture epoch, including a recovered device.
 if capture_enabled and armed_capture_epoch!=int(microphone.capture_epoch):
  armed_capture_epoch=int(microphone.capture_epoch)
  if turn.is_empty():
   if game.client_preferences.values.get("microphone_mode","")=="push_to_talk":microphone.begin_explicit_turn()
   else:microphone.reset_turn()
 var interrupt_pressed: bool=_ptt_pressed()
 if capture_requested and interrupt_pressed and not interrupt_key_held and turn.is_empty() and game.client_preferences.values.get("microphone_mode","")!="push_to_talk":
  # Speaker protection may already be ignoring an echo-triggered VAD turn.
  # An explicit key press starts a fresh local onset, so interruption can work
  # before the NPC finishes speaking and before a two-second silent gap.
  microphone.reset_turn()
 interrupt_key_held=interrupt_pressed
 refresh+=delta
 if refresh<.2:return
 refresh=0.0
 var now:=Time.get_ticks_msec()
 for key in transfers.keys():
  if now-int(transfers[key].started)>180000:
   var expired: Dictionary=transfers[key]
   if multiplayer.is_server():
    report_stage(int(key),{"token":str(expired.token)},"transcription_failed","The recording upload timed out before all microphone data arrived.")
    _cancel_host(int(key),str(expired.token))
   transfers.erase(key)
 if multiplayer.is_server():
  for peer in remote_turns.keys():
   var state: Dictionary=remote_turns[peer]
   var expired:=now-int(state.get("last_stage_ms",state.started))>(300000 if state.get("input_finished",false) else 185000)
   if expired:report_stage(int(peer),{"token":str(state.token)},"response_failed","This voice turn timed out without further progress. Please try again.")
   if expired or not game.session.roster.has(peer) or not faculty.voice_target_valid(peer,state.target):_cancel_host(int(peer),str(state.token),"The voice turn timed out." if expired else "The NPC is no longer within conversation range.")
  for peer in accepted_tokens.keys():
   if not game.session.roster.has(peer):accepted_tokens.erase(peer);continue
   var seen: Dictionary=accepted_tokens[peer]
   for token in seen.keys():
    if now-int(seen[token])>300000:seen.erase(token)
   if seen.is_empty():accepted_tokens.erase(peer)
 if not _permitted():
  # Releasing PTT ends the recorded turn but preserves the conversational target.
  var cancelled:=not _submission_permitted()
  if cancelled and (not current.is_empty() or not turn.is_empty()):cancel_current()
  return
 if not current.is_empty() and not faculty.voice_target_valid(multiplayer.get_unique_id(),current):cancel_current()
 if current.is_empty() and turn.is_empty():diagnostic.state="ready"

func _choose() -> Dictionary:
 var eye: Vector3=game.player.eyes.global_position
 var forward: Vector3=-game.player.eyes.global_basis.z
 var candidates: Array=faculty.voice_candidates(multiplayer.get_unique_id())
 var humans: Array=[]
 for peer in game.session.roster:
  if int(peer)==multiplayer.get_unique_id():continue
  var point: Vector3=game.session.poses.get(peer,{}).get("position",Vector3.INF)
  if point.is_finite():humans.append(point+Vector3.UP*1.5)
 return Targeting.select(candidates,eye,forward,str(current.get("id","")),humans)

func force_target(target: Dictionary) -> bool:
 if not game.client_preferences.values.get("teacher_automatic_conversation",false):return false
 if not faculty.voice_target_valid(multiplayer.get_unique_id(),target):return false
 if not current.is_empty() and str(current.get("id",""))!=str(target.get("id","")):cancel_current()
 current=target.duplicate();_show_target()
 return true

func _speech_started(turn_id: int) -> void:
 if not _permitted() or faculty.recording or Time.get_ticks_msec()<cooldown_until:return
 if not turn.is_empty():return
 var prefs: Dictionary=game.client_preferences.values
 if prefs.get("microphone_mode","")=="voice_activation" and prefs.get("microphone_echo_mode","speaker_protection")=="speaker_protection" and faculty.any_voice_playing() and not _ptt_pressed():
  diagnostic.reason="Speaker protection: hold push-to-talk or use headphones to interrupt."
  return
 var selected:=_choose()
 if selected.is_empty():
  diagnostic.reason=Targeting.rejection_reason(faculty.voice_candidates(multiplayer.get_unique_id()),game.player.eyes.global_position,-game.player.eyes.global_basis.z,str(current.get("id","")))
  return
 if str(current.get("id",""))!=str(selected.id) and not current.is_empty():cancel_current(false)
 current=selected;local_token+=1
 var token:="%d:%d:%d"%[multiplayer.get_unique_id(),Time.get_ticks_msec(),local_token]
 turn={"id":turn_id,"token":token,"target":current.duplicate(),"audio":PackedByteArray(),"index":0,"started":Time.get_ticks_msec(),"speech_ms":0,"interrupted":false,"capture_epoch":microphone.capture_epoch}
 if multiplayer.is_server():
  if not _begin_host(multiplayer.get_unique_id(),token,current):
   turn.clear();diagnostic.state="ready";diagnostic.reason="The NPC could not accept this recording. Please try again.";return
 else:remote_turns[multiplayer.get_unique_id()]={"token":token,"target":current.duplicate(),"started":Time.get_ticks_msec(),"input_finished":false}
 diagnostic.state="listening";diagnostic.last_error="";diagnostic.recorded_bytes=0;diagnostic.reason=str(selected.get("reason",""));_show_target()
 show_hearing(current,"Listening…",180000)
 if not multiplayer.is_server() and game.session.online:_begin.rpc_id(1,token,current)

func _packet(_pcm: PackedByteArray, activity: Dictionary) -> void:
 if turn.is_empty() or not _permitted():return
 if activity.get("speech",false):turn.speech_ms=int(turn.speech_ms)+20
 if not turn.get("hearing",false) and usable_input(activity):
  turn.hearing=true
  show_hearing(current,"Hearing…",180000)
 if int(turn.speech_ms)>=400 and not turn.interrupted and game.client_preferences.values.get("npc_interruptions",true):
  turn.interrupted=true
  faculty.pause_voice_target(current)
  if multiplayer.is_server():_interrupt_host(multiplayer.get_unique_id(),str(turn.token))
  elif game.session.online:_interrupt.rpc_id(1,str(turn.token))

static func usable_input(activity: Dictionary) -> bool:
 # RMS plus peak rejects isolated clicks and mere PTT activation.
 return bool(activity.get("speech",false)) or (float(activity.get("rms",0.))>=.0015 and float(activity.get("peak",0.))>=.003)

func _speech_segment(pcm: PackedByteArray, final: bool, turn_id: int, index: int) -> void:
 if turn.is_empty() or int(turn.id)!=turn_id:return
 if not _submission_permitted():cancel_current();return
 if index!=int(turn.index):_error("A microphone segment was lost. Please repeat your question.");cancel_current();return
 turn.index=index+1
 if turn.audio.size()+pcm.size()>MAX_AUDIO_BYTES:
  _error("That question exceeded three minutes. Please pause and ask it in parts.");cancel_current();return
 turn.audio.append_array(pcm);diagnostic.segments=index+1
 if not final:return
 var completed:=turn.duplicate(true);turn.clear()
 if completed.audio.size()<4800:
  _finish_without_submission(str(completed.token),"The recorded utterance was too short. Please try again.");return
 var signal_stats: Dictionary=microphone.processor.InspectPcm16(completed.audio)
 if not signal_stats.get("has_signal",false):
  _finish_without_submission(str(completed.token),"The recording contains no usable microphone signal. Check input level and hardware mute.");return
 if not faculty.voice_target_valid(multiplayer.get_unique_id(),completed.target):cancel_current();return
 var wav:=TeacherAI.wav_16k(completed.audio)
 diagnostic.state="transcribing";diagnostic.recorded_bytes=completed.audio.size();diagnostic.recording_completed_ms=Time.get_ticks_msec()
 diagnostic.capture_duration_ms=int(diagnostic.recording_completed_ms)-int(completed.started)
 diagnostic.pcm_duration_ms=float(completed.audio.size())/32.
 show_hearing(completed.target,"Transcribing…",30000)
 if multiplayer.is_server():_deliver(multiplayer.get_unique_id(),str(completed.token),wav)
 elif game.session.online:_send_recording(str(completed.token),wav)

func _finish_without_submission(token: String,reason: String) -> void:
 if multiplayer.is_server():_cancel_host(multiplayer.get_unique_id(),token)
 elif game.session.online:_cancel.rpc_id(1,token)
 remote_turns.erase(multiplayer.get_unique_id())
 if not current.is_empty():faculty.resume_voice_target(current)
 diagnostic.state="ready";diagnostic.reason=reason
 if not current.is_empty():show_hearing(current,"Speech not recognized: "+reason.left(120),5000)

func _send_recording(token: String,wav: PackedByteArray) -> void:
 _upload_begin.rpc_id(1,token,wav.size())
 for offset in range(0,wav.size(),CHUNK_BYTES):
  if not game.session.online or not _submission_permitted() or not is_current(multiplayer.get_unique_id(),token):
   cancel_current();return
  _upload_chunk.rpc_id(1,token,offset,wav.slice(offset,offset+CHUNK_BYTES))
  if offset%(CHUNK_BYTES*8)==0:await get_tree().process_frame
 mark_input_finished(multiplayer.get_unique_id(),token)
 diagnostic.upload_completed_ms=Time.get_ticks_msec()

func _show_target() -> void:
 diagnostic.target=str(current.get("name",""))
 faculty.voice_room=str(current.get("room",""));faculty.voice_student=str(current.get("student",""));faculty.voice_class=str(current.get("class_id",""))
 if is_instance_valid(faculty.voice_hint):faculty.voice_hint.text="Speaking with "+str(current.get("name",""));faculty.voice_hint.show()

func cancel_current(reset_segment: bool=true) -> void:
 if not hearing_manual:clear_hearing()
 var token:=str(remote_turns.get(multiplayer.get_unique_id(),{}).get("token",turn.get("token","")))
 if not current.is_empty():faculty.resume_voice_target(current)
 if multiplayer.is_server():_cancel_host(multiplayer.get_unique_id(),token)
 elif game.session.online:_cancel.rpc_id(1,token)
 turn.clear();current.clear();remote_turns.erase(multiplayer.get_unique_id())
 if reset_segment:microphone.reset_turn()
 faculty.voice_room="";faculty.voice_class="";faculty.voice_student=""
 if is_instance_valid(faculty.voice_hint):faculty.voice_hint.hide()
 diagnostic.state="ready";diagnostic.target=""

func is_current(peer: int,token: String) -> bool:
 var state: Dictionary=remote_turns.get(peer,{})
 return not state.is_empty() and str(state.token)==token and (not state.has("stamp") or faculty.voice_context_stamp_current(peer,state.stamp)) and faculty.voice_target_valid(peer,state.target)

@rpc("any_peer","call_remote","reliable",10)
func _begin(token: String,target: Dictionary) -> void:
 if multiplayer.is_server():_begin_host(multiplayer.get_remote_sender_id(),token,target)
func _begin_host(peer: int,token: String,target: Dictionary) -> bool:
 if not game.session.roster.has(peer) or token.is_empty() or token.length()>100 or target.size()>16:return false
 if not faculty.voice_target_valid(peer,target):_reject_begin(peer,token,"The NPC is no longer in conversation range.");return false
 var now:=Time.get_ticks_msec()
 var seen: Dictionary=accepted_tokens.get_or_add(peer,{})
 if seen.has(token):return false
 if now-int(last_requests.get(peer,-1000))<250:_reject_begin(peer,token,"Please wait briefly before beginning another recording.");return false
 var canonical: Dictionary={}
 for candidate in faculty.voice_candidates(peer):
  if str(candidate.get("id",""))==str(target.get("id","")) and str(candidate.get("class_id",""))==str(target.get("class_id","")) and str(candidate.get("student",""))==str(target.get("student","")):
   canonical=candidate.duplicate();break
 if canonical.is_empty():_reject_begin(peer,token,"That NPC conversation has ended.");return false
 if remote_turns.has(peer):_cancel_host(peer,str(remote_turns[peer].token))
 last_requests[peer]=now
 seen[token]=now
 while seen.size()>256:seen.erase(seen.keys()[0])
 remote_turns[peer]={"token":token,"target":canonical,"started":now,"last_stage_ms":now,"input_finished":false,"stamp":faculty.voice_context_stamp(peer,str(canonical.room),str(canonical.id)=="ms_lunch")}
 faculty.attend_voice_target(peer,canonical)
 return true

func _reject_begin(peer: int,token: String,message: String) -> void:
 if peer!=multiplayer.get_unique_id() and game.session.online and game.session.peer_connected_now(peer):_begin_rejected.rpc_id(peer,token,message)

@rpc("authority","call_remote","reliable",10)
func _begin_rejected(token: String,message: String) -> void:
 if str(remote_turns.get(multiplayer.get_unique_id(),{}).get("token",""))!=token:return
 cancel_current()
 _error(message.left(500))

@rpc("any_peer","call_remote","reliable",10)
func _interrupt(token: String) -> void:
 if multiplayer.is_server():_interrupt_host(multiplayer.get_remote_sender_id(),token)
func _interrupt_host(peer: int,token: String) -> void:
 if not is_current(peer,token):return
 faculty.pause_voice_target(remote_turns[peer].target)

@rpc("any_peer","call_remote","reliable",10)
func _upload_begin(token: String,total: int) -> void:
 var peer:=multiplayer.get_remote_sender_id()
 if not multiplayer.is_server() or not is_current(peer,token) or remote_turns[peer].get("input_finished",false) or total<4844 or total>MAX_AUDIO_BYTES+44:return
 transfers[peer]={"token":token,"total":total,"data":PackedByteArray(),"started":Time.get_ticks_msec()}
@rpc("any_peer","call_remote","reliable",10)
func _upload_chunk(token: String,offset: int,chunk: PackedByteArray) -> void:
 var peer:=multiplayer.get_remote_sender_id()
 if not multiplayer.is_server() or not is_current(peer,token) or not transfers.has(peer):return
 var upload: Dictionary=transfers[peer]
 if str(upload.token)!=token or chunk.is_empty() or chunk.size()>CHUNK_BYTES or offset!=upload.data.size() or offset+chunk.size()>int(upload.total):return
 upload.data.append_array(chunk)
 if upload.data.size()==int(upload.total):
  transfers.erase(peer)
  _deliver(peer,token,upload.data)

func _deliver(peer: int,token: String,wav: PackedByteArray) -> void:
 if not multiplayer.is_server() or not is_current(peer,token) or remote_turns[peer].get("input_finished",false):return
 mark_input_finished(peer,token)
 report_stage(peer,{"token":token},"recording_submitted")
 var state: Dictionary=remote_turns[peer]
 faculty.accept_voice_turn(peer,state.target,wav,{"token":token})

func mark_input_finished(peer: int,token: String) -> void:
 if remote_turns.has(peer) and str(remote_turns[peer].token)==token:
  remote_turns[peer].input_finished=true
  remote_turns[peer].last_stage_ms=Time.get_ticks_msec()

func addressed_speech_active(peer: int) -> bool:
 var state: Dictionary=remote_turns.get(peer,{})
 return not state.is_empty() and not state.get("input_finished",false) and Time.get_ticks_msec()-int(state.started)<=180000 and is_current(peer,str(state.token))

@rpc("any_peer","call_remote","reliable",10)
func _cancel(token: String) -> void:
 if multiplayer.is_server():_cancel_host(multiplayer.get_remote_sender_id(),token)
func _cancel_host(peer: int,token: String,reason: String="") -> void:
 if not remote_turns.has(peer) or (not token.is_empty() and remote_turns[peer].token!=token):return
 var state: Dictionary=remote_turns[peer]
 faculty.resume_voice_target(state.target)
 if not reason.is_empty():
  if peer==multiplayer.get_unique_id():_context_cancelled(str(state.token),reason)
  elif game.session.online and game.session.peer_connected_now(peer):_context_cancelled.rpc_id(peer,str(state.token),reason)
 remote_turns.erase(peer);transfers.erase(peer)

@rpc("authority","call_remote","reliable",10)
func _context_cancelled(token: String,reason: String) -> void:
 # Cancellation no longer passes is_current; only the exact token may clear
 # the local capture and UI. Do not send another cancellation to the host.
 if str(remote_turns.get(multiplayer.get_unique_id(),{}).get("token",""))!=token:return
 turn.clear();current.clear();remote_turns.erase(multiplayer.get_unique_id())
 if is_instance_valid(microphone):microphone.reset_turn()
 if not hearing_manual:clear_hearing()
 faculty.voice_room="";faculty.voice_class="";faculty.voice_student=""
 diagnostic.state="cancelled";diagnostic.target="";diagnostic.reason=reason
 _error(reason)

func report_stage(peer: int,context: Dictionary,stage: String,message: String="") -> void:
 if not multiplayer.is_server():return
 var token:=str(context.get("token",""))
 if token.is_empty() or not is_current(peer,token):return
 remote_turns[peer].last_stage_ms=Time.get_ticks_msec()
 remote_turns[peer].stage=stage
 if peer==multiplayer.get_unique_id():_receive_stage(token,stage,message)
 elif game.session.online and game.session.peer_connected_now(peer):_receive_stage.rpc_id(peer,token,stage,message.left(500))

@rpc("authority","call_remote","reliable",10)
func _receive_stage(token: String,stage: String,message: String) -> void:
 if not is_current(multiplayer.get_unique_id(),token):return
 var rank:=stage_rank(stage)
 var state: Dictionary=remote_turns.get(multiplayer.get_unique_id(),{})
 if rank<=0 or rank<int(state.get("local_stage_rank",0)):return
 state.local_stage_rank=rank
 state.last_stage_ms=Time.get_ticks_msec();state.stage=stage
 if stage=="transcription_received":state.transcript=message
 diagnostic.state=stage;diagnostic.last_stage_ms=Time.get_ticks_msec()
 show_stage(current,stage,message,str(state.get("transcript","")))
 if stage in ["transcription_failed","response_failed","tts_failed"] and not message.is_empty():_error(message.left(500))

static func stage_rank(stage: String) -> int:
 return int({"recording_submitted":1,"transcription_received":2,"response_generating":3,"response_generated":4,"tts_generating":5,"tts_ready":6,"playback_started":7,"playback_completed":8,"intentional_silence":8,"transcription_failed":8,"response_failed":8,"tts_failed":8}.get(stage,0))

static func stage_message(stage: String,message: String="",transcript: String="") -> String:
 var label: String=str({"recording_submitted":"Transcribing…","transcription_received":"Heard: "+message.left(420),"response_generating":"Generating response…","response_generated":"Response received","tts_generating":"Preparing voice…","tts_ready":"Voice ready","playback_started":"Speaking…","playback_completed":"Finished speaking","intentional_silence":"Chose not to respond","transcription_failed":"Speech not recognized","response_failed":"Response unavailable","tts_failed":"Voice unavailable"}.get(stage,""))
 if stage in ["transcription_failed","response_failed","tts_failed"] and not message.is_empty():label+=": "+message.left(140)
 if stage not in ["recording_submitted","transcription_received","transcription_failed"] and not transcript.is_empty():label+="\nHeard: "+transcript.left(200)
 return label

func show_stage(target: Dictionary,stage: String,message: String="",transcript: String="",manual: bool=false) -> void:
 var label:=stage_message(stage,message,transcript)
 if label.is_empty():return
 var duration:=120000 if stage in ["response_generating","tts_generating","playback_started"] else 30000 if stage=="recording_submitted" else 6000
 show_hearing(target,label,duration,manual)

# Local-only debug overlay: never broadcast another player's transcript.
func show_hearing(target: Dictionary,message: String,duration_ms: int=5000,manual: bool=false) -> void:
 if target.is_empty() or not is_instance_valid(faculty):return
 var anchor: Node3D=faculty._voice_model(target)
 if not is_instance_valid(anchor):return
 if not is_instance_valid(hearing_label):
  hearing_label=Label3D.new();hearing_label.name="LocalHearingDebug"
  hearing_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
  hearing_label.font_size=36;hearing_label.outline_size=10;hearing_label.pixel_size=.004
  hearing_label.no_depth_test=true
  hearing_label.modulate=Color("b5f0d7");hearing_label.outline_modulate=Color("10222b")
  hearing_label.width=550;hearing_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
  faculty.add_child(hearing_label)
 hearing_anchor=weakref(anchor)
 hearing_target=target.duplicate();hearing_manual=manual;hearing_visibility_at=0
 hearing_until=Time.get_ticks_msec()+clampi(duration_ms,1000,180000)
 hearing_label.text=message.left(500)
 _step_hearing()

func _step_hearing() -> void:
 if not is_instance_valid(hearing_label):return
 var anchor: Node3D=hearing_anchor.get_ref() as Node3D if hearing_anchor!=null else null
 var now:=Time.get_ticks_msec()
 if not is_instance_valid(anchor) or not is_instance_valid(game) or not game.front.in_game or now>=hearing_until or faculty._voice_model(hearing_target)!=anchor:
  clear_hearing();return
 hearing_label.global_position=faculty._voice_head(anchor)+Vector3.UP*.55
 if now>=hearing_visibility_at:
  hearing_visibility_at=now+200
  hearing_visible=faculty._voice_visible(multiplayer.get_unique_id(),anchor)
 hearing_label.visible=hearing_visible and anchor.is_visible_in_tree() and game.player.global_position.distance_to(anchor.global_position)<18.

func clear_hearing() -> void:
 if is_instance_valid(hearing_label):hearing_label.hide()
 hearing_anchor=null;hearing_until=0;hearing_target.clear();hearing_manual=false;hearing_visible=false;hearing_visibility_at=0

func _error(message: String) -> void:
 diagnostic.last_error=message
 if is_instance_valid(faculty.voice_hint):faculty.voice_hint.text=message;faculty.voice_hint.show()

func clear_session() -> void:
 clear_hearing()
 turn.clear();current.clear();remote_turns.clear();transfers.clear();last_requests.clear();accepted_tokens.clear()
 if is_instance_valid(microphone):
  microphone.subscribe("npc_conversation",false)
  microphone.reset_turn()
 capture_enabled=false;interrupt_key_held=false;armed_capture_epoch=-1

func _exit_tree() -> void:
 clear_session()
 if is_instance_valid(hearing_label):hearing_label.queue_free()
 if is_instance_valid(microphone):
  if microphone.speech_started.is_connected(_speech_started):microphone.speech_started.disconnect(_speech_started)
  if microphone.speech_segment.is_connected(_speech_segment):microphone.speech_segment.disconnect(_speech_segment)
  if microphone.packet_ready.is_connected(_packet):microphone.packet_ready.disconnect(_packet)
