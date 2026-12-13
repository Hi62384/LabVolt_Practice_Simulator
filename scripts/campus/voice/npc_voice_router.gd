extends Node
## Explicitly enabled proximity voice turns use the same authoritative character queue as text.
const Targeting=preload("res://scripts/campus/voice/conversation_targeting.gd")
const TeacherAI=preload("res://scripts/campus/academics/teacher_ai.gd")
const ActivityIcons=preload("res://scripts/campus/voice/npc_activity_icons.gd")
const MAX_AUDIO_BYTES:=960000
var segmenter=preload("res://scripts/campus/computers/TeacherVoiceActivity.cs").new()
var listener: Dictionary={}
var next_search:=0
var hint_until:=0
var last_warning:=""
var submitted: Dictionary={}
var latest_token:=""
const CHUNK_BYTES:=12000
var game: Node
var faculty: Node
var microphone: Node
var activity_icons: Node3D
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
const RELEASE_TAIL_MS:=240
const RELEASE_DRAIN_LIMIT_MS:=650
var release_at:=0
var armed_capture_epoch:=-1
var ptt_started_for_press:=false
var ptt_limit_reached:=false
var interrupt_key_held:=false
var hearing_label: Label3D
var hearing_anchor: WeakRef
var hearing_until:=0
var hearing_target: Dictionary={}
var hearing_manual:=false
var hearing_visible:=false
var hearing_visibility_at:=0
var diagnostic: Dictionary={"target":"","reason":"NPC recognition is disabled.","state":"off","last_error":"","segments":0}
var recent_stages: Array[Dictionary]=[]

func build(owner: Node, owner_faculty: Node) -> void:
 game=owner;faculty=owner_faculty
 activity_icons=ActivityIcons.new();activity_icons.name="NpcActivityIcons"
 add_child(activity_icons);activity_icons.build(game,faculty)
 microphone=preload("res://scripts/campus/voice/microphone_capture.gd").shared(self)
 segmenter.ConfigureNatural()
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
  if state.has("stamp") and not faculty.voice_context_stamp_current(int(peer),state.stamp,state.get("upload_started",false)):_cancel_host(int(peer),str(state.token),"The conversation ended because the classroom or player context changed.")

func _process(delta: float) -> void:
 _step_hearing()
 if hint_until>0 and Time.get_ticks_msec()>=hint_until:
  hint_until=0
  _hint("")
 if not is_instance_valid(microphone) or not is_instance_valid(game) or not is_instance_valid(faculty):return
 var capture_requested:=_permitted()
 var now_ms:=Time.get_ticks_msec()
 var authorized:=_submission_permitted()
 var ptt_mode: bool=authorized and game.client_preferences.values.get("microphone_mode","")=="push_to_talk"
 if not authorized or not ptt_mode:
  if release_at>0:
   release_at=0
   if not authorized:cancel_current()
 elif capture_enabled and not capture_requested and armed_capture_epoch==int(microphone.capture_epoch):
  if release_at==0:release_at=now_ms
  # Let the OS deliver the last consonants while the original turn is authorized.
  if now_ms-release_at<RELEASE_TAIL_MS or (now_ms-release_at<RELEASE_DRAIN_LIMIT_MS and microphone.queued_audio_seconds()>.08):
   capture_requested=true
  else:
   diagnostic.release_tail_ms=now_ms-release_at
   _flush_input()
   release_at=0
 elif capture_requested and release_at>0:
  # Rapid re-press finalizes the old turn before a new one can start.
  diagnostic.release_tail_ms=now_ms-release_at
  _flush_input()
  release_at=0
  ptt_started_for_press=false;ptt_limit_reached=false
 if capture_requested!=capture_enabled:
  capture_enabled=capture_requested
  armed_capture_epoch=-1
  ptt_started_for_press=false;ptt_limit_reached=false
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
 # independent segmenter once per actual capture epoch, including recovery.
 if capture_enabled and armed_capture_epoch!=int(microphone.capture_epoch):
  armed_capture_epoch=int(microphone.capture_epoch)
  if turn.is_empty():
   segmenter.Reset()
   if ptt_mode:_arm_explicit_turn()
 var interrupt_pressed: bool=_ptt_pressed()
 if capture_requested and interrupt_pressed and not interrupt_key_held and turn.is_empty() and game.client_preferences.values.get("microphone_mode","")!="push_to_talk":
  # Speaker protection may already be ignoring an echo-triggered VAD turn.
  # An explicit key press starts a fresh local onset, so interruption can work
  # before the NPC finishes speaking and before a two-second silent gap.
  segmenter.Reset()
 interrupt_key_held=interrupt_pressed
 refresh+=delta
 if refresh<.2:return
 refresh=0.0
 invalidate_stale_contexts()
 var now:=Time.get_ticks_msec()
 for key in submitted.keys():
  var request: Dictionary=submitted[key]
  if now>=int(request.get("retire_at",int(request.last_stage_ms)+300000)) or not is_current(int(request.peer),str(request.token)):
   submitted.erase(key)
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
   if expired or not is_current(int(peer),str(state.token)):_cancel_host(int(peer),str(state.token),"The voice turn timed out." if expired else "")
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
 if (not _permitted() and not (release_at>0 and capture_enabled and _submission_permitted())) or faculty.recording or Time.get_ticks_msec()<cooldown_until:return
 if not turn.is_empty():return
 var prefs: Dictionary=game.client_preferences.values
 if prefs.get("microphone_mode","")=="voice_activation" and prefs.get("microphone_echo_mode","speaker_protection")=="speaker_protection" and faculty.any_voice_playing() and not _ptt_pressed():
  diagnostic.reason="Speaker protection: hold push-to-talk or use headphones to interrupt."
  return
 var selected:=listener if not listener.is_empty() else _choose()
 if selected.is_empty():
  diagnostic.reason=Targeting.rejection_reason(faculty.voice_candidates(multiplayer.get_unique_id()),game.player.eyes.global_position,-game.player.eyes.global_basis.z,str(current.get("id","")))
  return

 current=selected.duplicate();local_token+=1
 latest_token="%d:%d:%d"%[multiplayer.get_unique_id(),Time.get_ticks_msec(),local_token]
 var token:=latest_token
 turn={"id":turn_id,"token":token,"target":current.duplicate(),"started":Time.get_ticks_msec(),"speech_ms":0,"interrupted":false,"capture_epoch":microphone.capture_epoch,"first_input_frames":int(microphone.diagnostic.get("frames_received",0)),"first_discarded_frames":int(microphone.diagnostic.get("discarded_frames",0))}
 if multiplayer.is_server():
  if not _begin_host(multiplayer.get_unique_id(),token,current):
   turn.clear();diagnostic.state="ready";diagnostic.reason="The NPC could not accept this recording. Please try again.";return
 else:remote_turns[multiplayer.get_unique_id()]={"token":token,"target":current.duplicate(),"started":Time.get_ticks_msec(),"input_finished":false}
 diagnostic.state="listening";diagnostic.last_error="";diagnostic.recorded_bytes=0;diagnostic.reason=str(selected.get("reason",""));_show_target()
 show_listening(current)
 if not multiplayer.is_server() and game.session.online:_begin.rpc_id(1,token,current)

func _arm_explicit_turn() -> void:
 if ptt_started_for_press or ptt_limit_reached or not turn.is_empty() or not _submission_permitted():return
 var selected:=listener if not listener.is_empty() else _choose()
 if selected.is_empty():return
 listener=selected.duplicate()
 ptt_started_for_press=true
 # Deliberate PTT starts before VAD classification, preserving quiet first
 # words and pauses. The existing release-tail boundary still finishes it.
 _segment_result(segmenter.BeginExplicitTurn())
 if turn.is_empty():segmenter.Reset()

func _flush_input() -> void:
 microphone.drain_pending()
 _segment_result(segmenter.FlushAuthorized())
 segmenter.Reset()
 listener.clear()
 next_search=0

func _segment_result(result: Dictionary) -> void:
 if result.get("onset",false):_speech_started(int(result.turn_id))
 if result.has("audio"):
  if result.get("limit_reached",false):ptt_limit_reached=true
  for key in ["captured_samples","submitted_samples","trimmed_samples","vad_silence_samples","explicit_turn","release_flush","limit_reached"]:
   if result.has(key):diagnostic[key]=result[key]
  _speech_segment(result.audio,not result.continued,int(result.turn_id),int(result.segment))

func _packet(pcm: PackedByteArray, activity: Dictionary) -> void:
 if not _permitted() and not (capture_enabled and _submission_permitted()):return
 var voiced:=usable_input(activity)
 var manual: bool=game.client_preferences.values.get("microphone_mode","")=="push_to_talk"
 if manual:
  if ptt_limit_reached:return
  if not ptt_started_for_press:_arm_explicit_turn()
 if segmenter.WaitingForSilence():
  segmenter.PushPcm(pcm,voiced)
  return
 var now:=Time.get_ticks_msec()
 if now>=next_search:
  next_search=now+150
  if not listener.is_empty() and not faculty.voice_target_valid(multiplayer.get_unique_id(),listener):
   cancel_current()
  if listener.is_empty():listener=_choose()
 if listener.is_empty():
  segmenter.Reset()
  return
 if manual and not ptt_started_for_press:return
 _segment_result(segmenter.PushPcm(pcm,voiced))
 if turn.is_empty():return
 if activity.get("speech",false):turn.speech_ms=int(turn.speech_ms)+20
 if not turn.get("hearing",false) and usable_input(activity):
  turn.hearing=true
  show_listening(current,false,true)
 if int(turn.speech_ms)>=400 and not turn.interrupted and game.client_preferences.values.get("npc_interruptions",true):
  turn.interrupted=true
  if multiplayer.is_server():_interrupt_host(multiplayer.get_unique_id(),str(turn.token))
  elif game.session.online:
   if not faculty.has_method("lecture_voice_requires_host") or not faculty.lecture_voice_requires_host(current):faculty.pause_voice_target(current)
   _interrupt.rpc_id(1,str(turn.token))

static func usable_input(activity: Dictionary) -> bool:
 # RMS plus peak rejects isolated clicks and mere PTT activation.
 return bool(activity.get("speech",false)) or (float(activity.get("rms",0.))>=.0015 and float(activity.get("peak",0.))>=.003)

func _speech_segment(pcm: PackedByteArray, final: bool, turn_id: int, index: int) -> void:
 if turn.is_empty() or int(turn.id)!=turn_id:return
 if not _submission_permitted():cancel_current();return
 if not final or index!=0 or pcm.size()>MAX_AUDIO_BYTES:
  cancel_current()
  _error("Invalid microphone segment. Please repeat your question.")
  return
 diagnostic.segments=1
 var completed:=turn
 turn={}
 if pcm.size()<4800:
  _finish_without_submission(str(completed.token),"The recorded utterance was too short. Please try again.");return
 var signal_stats: Dictionary=microphone.processor.InspectPcm16(pcm)
 if not signal_stats.get("has_signal",false):
  _finish_without_submission(str(completed.token),"The recording contains no usable microphone signal. Check input level and hardware mute.");return
 if not faculty.voice_target_valid(multiplayer.get_unique_id(),completed.target):cancel_current();return
 var wav:=TeacherAI.wav_16k(pcm)
 diagnostic.state="transcribing";diagnostic.recorded_bytes=pcm.size();diagnostic.recording_completed_ms=Time.get_ticks_msec()
 diagnostic.capture_duration_ms=int(diagnostic.recording_completed_ms)-int(completed.started)
 diagnostic.pcm_duration_ms=float(pcm.size())/32.
 diagnostic.request_token=str(completed.token)
 diagnostic.target_id=str(completed.target.get("id",""))
 diagnostic.target_kind="classmate" if not str(completed.target.get("student","")).is_empty() else "teacher"
 diagnostic.signal=signal_stats
 diagnostic.discarded_during_turn=maxi(0,int(microphone.diagnostic.get("discarded_frames",0))-int(completed.get("first_discarded_frames",0)))
 diagnostic.capture_epoch=completed.get("capture_epoch",-1)
 diagnostic.pcm_noise_gate_applied=false
 show_hearing(completed.target,"Transcribing…",30000)
 if multiplayer.is_server():_deliver(multiplayer.get_unique_id(),str(completed.token),wav)
 elif game.session.online:_send_recording(str(completed.token),wav)

func _finish_without_submission(token: String,reason: String) -> void:
 if multiplayer.is_server():_cancel_host(multiplayer.get_unique_id(),token)
 elif game.session.online:_cancel.rpc_id(1,token)
 remote_turns.erase(multiplayer.get_unique_id())
 if not multiplayer.is_server() and not current.is_empty():faculty.resume_voice_target(current,multiplayer.get_unique_id(),{"token":token})
 diagnostic.state="ready";diagnostic.reason=reason
 if not current.is_empty():show_hearing(current,"Speech not recognized: "+reason.left(120),5000)

func _send_recording(token: String,wav: PackedByteArray) -> void:
 mark_input_finished(multiplayer.get_unique_id(),token)
 _upload_begin.rpc_id(1,token,wav.size())
 for offset in range(0,wav.size(),CHUNK_BYTES):
  if not game.session.online or not is_current(multiplayer.get_unique_id(),token):return
  _upload_chunk.rpc_id(1,token,offset,wav.slice(offset,offset+CHUNK_BYTES))
  if offset%(CHUNK_BYTES*8)==0:await get_tree().process_frame
 diagnostic.upload_completed_ms=Time.get_ticks_msec()

func _show_target() -> void:
 diagnostic.target=str(current.get("name",""))
 faculty.voice_room=str(current.get("room",""));faculty.voice_student=str(current.get("student",""));faculty.voice_class=str(current.get("class_id",""))
 last_warning="";hint_until=0
 _hint("Speaking with "+str(current.get("name","")))

func cancel_current(reset_segment: bool=true) -> void:
 release_at=0
 if not hearing_manual:clear_hearing()
 var peer:=multiplayer.get_unique_id()
 var state: Dictionary=remote_turns.get(peer,{})
 if not state.is_empty() and not state.get("input_finished",false):
  if not multiplayer.is_server() and not current.is_empty():faculty.resume_voice_target(current,peer,{"token":str(state.token)})
  if multiplayer.is_server():_cancel_host(peer,str(state.token))
  elif game.session.online:_cancel.rpc_id(1,str(state.token))
  remote_turns.erase(peer)
 turn.clear();current.clear();listener={}
 if reset_segment and is_instance_valid(segmenter):segmenter.Reset()
 faculty.voice_room="";faculty.voice_class="";faculty.voice_student=""
 _hint("")
 diagnostic.state="ready";diagnostic.target=""

func _submitted_key(peer: int,token: String) -> String:return "%d|%s"%[peer,token]

func _request(peer: int,token: String) -> Dictionary:
 var recording: Dictionary=remote_turns.get(peer,{})
 return recording if recording.get("token","")==token else submitted.get(_submitted_key(peer,token),{})

func is_current(peer: int,token: String) -> bool:
 var state:=_request(peer,token)
 if state.is_empty():return false
 if state.get("input_finished",false) or state.get("upload_started",false):
  if state.get("stamp",{}).is_empty():return game.session.roster.has(peer)
  if not faculty.voice_context_stamp_current(peer,state.stamp,true):return false
  var model: Node3D=faculty._voice_model(state.target)
  var original: WeakRef=state.get("actor")
  return is_instance_valid(model) and (original==null or original.get_ref()==model)
 return (not state.has("stamp") or faculty.voice_context_stamp_current(peer,state.stamp)) and faculty.voice_target_valid(peer,state.target)

@rpc("any_peer","call_remote","reliable",10)
func _begin(token: String,target: Dictionary) -> void:
 if multiplayer.is_server():_begin_host(multiplayer.get_remote_sender_id(),token,target)
func _begin_host(peer: int,token: String,target: Dictionary) -> bool:
 var owned:=submitted.values().filter(func(item):return item.peer==peer)
 if owned.size()>=16 or owned.filter(func(item):return stage_rank(str(item.get("stage","")))<4).size()>=4:
  _reject_begin(peer,token,"Too many NPC replies are pending.")
  return false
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
 if transfers.has(peer):_reject_begin(peer,token,"The previous recording is still being sent.");return false
 if remote_turns.has(peer):_cancel_host(peer,str(remote_turns[peer].token))
 last_requests[peer]=now
 seen[token]=now
 while seen.size()>256:seen.erase(seen.keys()[0])
 remote_turns[peer]={"token":token,"target":canonical,"started":now,"last_stage_ms":now,"input_finished":false,"stamp":faculty.voice_context_stamp(peer,str(canonical.room),str(canonical.id)=="ms_lunch")}
 if faculty.has_method("_voice_model"):
  var model: Node3D=faculty._voice_model(canonical)
  if is_instance_valid(model):remote_turns[peer].actor=weakref(model)
 if is_instance_valid(activity_icons):remote_turns[peer].stop_listening=activity_icons.begin(canonical,ActivityIcons.LISTENING)
 faculty.attend_voice_target(peer,canonical)
 return true

func _reject_begin(peer: int,token: String,message: String) -> void:
 if peer!=multiplayer.get_unique_id() and game.session.online and game.session.peer_connected_now(peer):_begin_rejected.rpc_id(peer,token,message)

@rpc("authority","call_remote","reliable",10)
func _begin_rejected(token: String,message: String) -> void:
 var peer:=multiplayer.get_unique_id()
 if _request(peer,token).is_empty():return
 if str(remote_turns.get(peer,{}).get("token",""))==token:cancel_current()
 submitted.erase(_submitted_key(peer,token))
 if token==latest_token:_error(message.left(500))

@rpc("any_peer","call_remote","reliable",10)
func _interrupt(token: String) -> void:
 if multiplayer.is_server():_interrupt_host(multiplayer.get_remote_sender_id(),token)
func _interrupt_host(peer: int,token: String) -> void:
 if remote_turns.get(peer,{}).get("token","")!=token or not is_current(peer,token):return
 faculty.pause_voice_target(remote_turns[peer].target,peer,{"token":token})

@rpc("any_peer","call_remote","reliable",10)
func _upload_begin(token: String,total: int) -> void:
 var peer:=multiplayer.get_remote_sender_id()
 if not multiplayer.is_server() or transfers.has(peer) or remote_turns.get(peer,{}).get("token","")!=token or not is_current(peer,token) or total<4844 or total>MAX_AUDIO_BYTES+44:return
 transfers[peer]={"token":token,"total":total,"data":PackedByteArray(),"started":Time.get_ticks_msec()}
 remote_turns[peer].upload_started=true
 _finish_listening(remote_turns[peer])
@rpc("any_peer","call_remote","reliable",10)
func _upload_chunk(token: String,offset: int,chunk: PackedByteArray) -> void:
 var peer:=multiplayer.get_remote_sender_id()
 if not multiplayer.is_server() or not is_current(peer,token) or not transfers.has(peer):return
 var upload: Dictionary=transfers[peer]
 if str(upload.token)!=token or chunk.is_empty() or chunk.size()>CHUNK_BYTES or offset!=upload.data.size() or offset+chunk.size()>int(upload.total):return
 upload.data.append_array(chunk)
 if upload.data.size()==int(upload.total):
  transfers.erase(peer)
  if not _valid_upload(upload.data):
   _cancel_host(peer,token,"Invalid microphone recording.")
   return
  _deliver(peer,token,upload.data)

static func _valid_upload(wav: PackedByteArray) -> bool:
 var samples:=wav.size()-44
 return samples>=4800 and samples<=MAX_AUDIO_BYTES and samples%2==0 and wav.slice(0,4).get_string_from_ascii()=="RIFF" and wav.slice(8,16).get_string_from_ascii()=="WAVEfmt " and wav.decode_u16(20)==1 and wav.decode_u16(22)==1 and wav.decode_u32(24)==16000 and wav.decode_u16(34)==16 and wav.slice(36,40).get_string_from_ascii()=="data" and wav.decode_u32(40)==samples

func _deliver(peer: int,token: String,wav: PackedByteArray) -> void:
 if not multiplayer.is_server() or remote_turns.get(peer,{}).get("token","")!=token or not is_current(peer,token):return
 var state: Dictionary=remote_turns[peer]
 mark_input_finished(peer,token)
 report_stage(peer,{"token":token},"recording_submitted")
 faculty.accept_voice_turn(peer,state.target,wav,{"token":token})

func mark_input_finished(peer: int,token: String) -> void:
 var state: Dictionary=remote_turns.get(peer,{})
 if state.get("token","")!=token:return
 _finish_listening(state)
 state.input_finished=true
 state.last_stage_ms=Time.get_ticks_msec()
 state.peer=peer
 # Older fixtures use prebuilt recording records without a host stamp.
 submitted[_submitted_key(peer,token)]=state
 remote_turns.erase(peer)

func _finish_listening(state: Dictionary) -> void:
 var stop: Variant=state.get("stop_listening")
 if stop is Callable and stop.is_valid():stop.call()
 state.erase("stop_listening")

func addressed_speech_active(peer: int) -> bool:
 var state: Dictionary=remote_turns.get(peer,{})
 return not state.is_empty() and not state.get("input_finished",false) and Time.get_ticks_msec()-int(state.started)<=180000 and is_current(peer,str(state.token))

@rpc("any_peer","call_remote","reliable",10)
func _cancel(token: String) -> void:
 if multiplayer.is_server():_cancel_host(multiplayer.get_remote_sender_id(),token)
func _cancel_host(peer: int,token: String,reason: String="") -> void:
 if not remote_turns.has(peer) or (not token.is_empty() and remote_turns[peer].token!=token):return
 var state: Dictionary=remote_turns[peer]
 _finish_listening(state)
 faculty.resume_voice_target(state.target,peer,{"token":str(state.token)})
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
 if is_instance_valid(segmenter):segmenter.Reset()
 if not hearing_manual:clear_hearing()
 faculty.voice_room="";faculty.voice_class="";faculty.voice_student=""
 diagnostic.state="cancelled";diagnostic.target="";diagnostic.reason=reason
 _error(reason)

func report_stage(peer: int,context: Dictionary,stage: String,message: String="") -> void:
 if not multiplayer.is_server():return
 var token:=str(context.get("token",""))
 if token.is_empty() or not is_current(peer,token):return
 var state:=_request(peer,token)
 state.last_stage_ms=Time.get_ticks_msec()
 state.stage=stage
 if stage_rank(stage)>=8:state.retire_at=Time.get_ticks_msec()+1500
 if peer==multiplayer.get_unique_id():_receive_stage(token,stage,message)
 elif game.session.online and game.session.peer_connected_now(peer):_receive_stage.rpc_id(peer,token,stage,message.left(500))

@rpc("authority","call_remote","reliable",10)
func _receive_stage(token: String,stage: String,message: String) -> void:
 if not is_current(multiplayer.get_unique_id(),token):return
 var rank:=stage_rank(stage)
 var state:=_request(multiplayer.get_unique_id(),token)
 if rank<=0 or rank<int(state.get("local_stage_rank",0)):return
 state.local_stage_rank=rank
 state.last_stage_ms=Time.get_ticks_msec();state.stage=stage
 if rank>=8:state.retire_at=Time.get_ticks_msec()+1500
 if stage=="transcription_received":state.transcript=message
 if token!=latest_token:return
 diagnostic.state=stage;diagnostic.last_stage_ms=Time.get_ticks_msec()
 show_stage(state.target,stage,message,str(state.get("transcript","")))
 if rank>=8:_hint("")
 if stage in ["transcription_failed","response_failed","tts_failed"] and not message.is_empty():_error(message.left(500))

static func stage_rank(stage: String) -> int:
 return int({"recording_submitted":1,"transcription_received":2,"response_generating":3,"response_generated":4,"tts_generating":5,"tts_ready":6,"playback_started":7,"playback_completed":8,"intentional_silence":8,"transcription_failed":8,"response_failed":8,"tts_failed":8}.get(stage,0))

static func stage_message(stage: String,_message: String="",_transcript: String="") -> String:
 var label: String=str({"recording_submitted":"Transcribing…","transcription_received":"Heard you","response_generating":"Generating response…","response_generated":"Response received","tts_generating":"Preparing voice…","tts_ready":"Voice ready","playback_started":"Speaking…","playback_completed":"Finished speaking","intentional_silence":"Chose not to respond","transcription_failed":"Speech not recognized","response_failed":"Response unavailable","tts_failed":"Voice unavailable"}.get(stage,""))
 return label

func show_stage(target: Dictionary,stage: String,message: String="",transcript: String="",manual: bool=false) -> void:
 var label:=stage_message(stage,message,transcript)
 if label.is_empty():return
 recent_stages.append({"at_ms":Time.get_ticks_msec(),"stage":stage,"target":str(target.get("id","")),"manual":manual,"detail":message.left(240) if stage in ["transcription_failed","response_failed","tts_failed"] else ""})
 while recent_stages.size()>64:recent_stages.pop_front()
 var duration:=120000 if stage in ["response_generating","tts_generating","playback_started"] else 30000 if stage=="recording_submitted" else 6000
 show_hearing(target,label,duration,manual)

# Local-only debug overlay: never broadcast another player's transcript.
func show_listening(target: Dictionary,manual := false,detected := false) -> void:
 show_hearing(target,"Hearing…" if detected else "Listening…",180000,manual,true)

func show_hearing(target: Dictionary,message: String,duration_ms: int=5000,manual: bool=false,listening := false) -> void:
 if is_instance_valid(activity_icons):activity_icons.listen_local(target if listening else {})
 if target.is_empty() or not is_instance_valid(faculty):return
 var anchor: Node3D=faculty._voice_model(target)
 if not is_instance_valid(anchor):return
 if not is_instance_valid(hearing_label):
  hearing_label=Label3D.new();hearing_label.name="LocalHearingDebug"
  hearing_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
  hearing_label.font_size=24;hearing_label.outline_size=4;hearing_label.pixel_size=.002
  hearing_label.no_depth_test=false
  hearing_label.modulate=Color("b5f0d7");hearing_label.outline_modulate=Color("10222b")
  hearing_label.width=250;hearing_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
  faculty.add_child(hearing_label)
 hearing_anchor=weakref(anchor)
 hearing_target=target.duplicate();hearing_manual=manual;hearing_visibility_at=0
 hearing_until=Time.get_ticks_msec()+clampi(duration_ms,1000,180000)
 hearing_label.text=message.left(60)
 _step_hearing()

func _step_hearing() -> void:
 if not is_instance_valid(hearing_label):return
 var anchor: Node3D=hearing_anchor.get_ref() as Node3D if hearing_anchor!=null else null
 var now:=Time.get_ticks_msec()
 if not is_instance_valid(anchor) or not is_instance_valid(game) or not game.front.in_game or now>=hearing_until or faculty._voice_model(hearing_target)!=anchor:
  clear_hearing();return
 var point: Vector3=faculty._voice_head(anchor)+Vector3.UP*.55
 var badge: Sprite3D=activity_icons.badges.get(anchor) if is_instance_valid(activity_icons) else null
 if is_instance_valid(badge) and game.client_preferences.values.get("npc_activity_icons",true):point.y=maxf(point.y,badge.global_position.y+.30)
 hearing_label.global_position=point
 if now>=hearing_visibility_at:
  hearing_visibility_at=now+200
  hearing_visible=faculty._voice_visible(multiplayer.get_unique_id(),anchor)
 hearing_label.visible=hearing_visible and anchor.is_visible_in_tree() and game.player.global_position.distance_to(anchor.global_position)<18.

func clear_hearing() -> void:
 if is_instance_valid(hearing_label):hearing_label.hide()
 if is_instance_valid(activity_icons):activity_icons.listen_local({})
 hearing_anchor=null;hearing_until=0;hearing_target.clear();hearing_manual=false;hearing_visible=false;hearing_visibility_at=0

func _hint(message: String) -> void:
 if not is_instance_valid(faculty):return
 var label:=faculty.get("voice_hint") as Label
 if not is_instance_valid(label):return
 label.text=message
 label.visible=not message.is_empty()

func _error(message: String) -> void:
 diagnostic.last_error=message
 if message==last_warning:return
 last_warning=message
 hint_until=Time.get_ticks_msec()+3000
 _hint(message)

func clear_session() -> void:
 clear_hearing()
 _hint("");hint_until=0;last_warning="";listener={};latest_token="";submitted.clear()
 turn.clear();current.clear();remote_turns.clear();transfers.clear();last_requests.clear();accepted_tokens.clear()
 if is_instance_valid(microphone):
  microphone.subscribe("npc_conversation",false)
 # PREDELETE can release the native segmenter before _exit_tree. Reset
 # independently of microphone ownership, and permit repeated teardown.
 if is_instance_valid(segmenter):segmenter.Reset()
 capture_enabled=false;interrupt_key_held=false;armed_capture_epoch=-1;release_at=0

func _notification(what: int) -> void:
 if what!=NOTIFICATION_PREDELETE:return
 if is_instance_valid(segmenter):segmenter.Release()
 segmenter=null

func _exit_tree() -> void:
 clear_session()
 if is_instance_valid(hearing_label):hearing_label.queue_free()
 if is_instance_valid(microphone) and microphone.packet_ready.is_connected(_packet):microphone.packet_ready.disconnect(_packet)
