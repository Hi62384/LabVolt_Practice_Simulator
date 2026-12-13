extends Node3D
const Roster=preload("res://scripts/campus/academics/faculty_roster.gd")
const Toon=preload("res://scripts/toon_character.gd")
const CharacterFace=preload("res://scripts/campus/academics/character_face.gd")
const Dialogue=preload("res://scripts/campus/academics/teacher_dialogue.gd")
const TeacherAI=preload("res://scripts/campus/academics/teacher_ai.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
const Classmates=preload("res://scripts/campus/academics/classroom_students.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const SpeechMath=preload("res://scripts/campus/academics/speech_math.gd")
const VoicePolicy=preload("res://scripts/campus/academics/teacher_voice_policy.gd")
const SpeechPlayer=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const VoiceMixer=preload("res://scripts/campus/voice/audio_voice_mixer.gd")
const SpeechSynth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const KokoroProvider=preload("res://scripts/campus/academics/kokoro_speech_provider.gd")
const KokoroProfiles=preload("res://scripts/campus/academics/kokoro_voice_profiles.gd")
var kokoro_provider: Node
const LECTURE_ROOMS := ["elm253_lecture","ety155_lecture","lecture_north_west","lecture_north_east","lecture_north_annex"]
const LectureDirector=preload("res://scripts/campus/academics/lecture_director.gd")
const ClassroomRoute=preload("res://scripts/campus/academics/classroom_teacher_route.gd")
const AdaptiveLesson=preload("res://scripts/campus/academics/adaptive_lesson.gd")
const ClassLessonPlan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const LessonBoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const LectureRuntime=preload("res://scripts/campus/academics/lecture_runtime.gd")
var segment_plan_requests: Dictionary={}
const SegmentPlan=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
var lecture_prefetches: Dictionary={}
const InventionRubric=preload("res://scripts/campus/academics/invention_rubric.gd")
const ROTATE_SECONDS:=1200.0
var game: Node
var current:={}
var remaining:={"ac_lab":0.0,"dc_lab":0.0}
var lecture_models:={}
var lab_routes:={}
var lab_entries:={}
var lab_handoffs:={}
var classroom_routes:={}
var lecture_cues := {}
var lecture_clock := 0.0
var conversation_scroll: ScrollContainer
var conversation_actions := {}
var classroom_homes:={}
var classroom_route_seen:={}
var classroom_group_visits:={}
var classroom_motion_seq:={}
var classroom_remote_seq:={}
var classroom_motion_clock:=0.0
var classroom_remote:={}
var classroom_last_positions:={}
var publish_time:=0.0
var lunch: Node3D
var lunch_time:=0.0
var lunch_patrol=preload("res://scripts/campus/academics/food_patrol.gd").new()
var lunch_remote:=Vector3(18.8,0,33.0)
var lunch_walking:=false
var lunch_publish:=0.0
var rng:=RandomNumberGenerator.new()
var conversation: PanelContainer
var conversation_text: Label
var conversation_name: Label
var conversation_input: LineEdit
var ask_button: Button
var record_button: Button
var record_player: AudioStreamPlayer
var record_samples:=PackedByteArray()
var recording:=false
var record_started:=0
var record_release_at:=0
var record_phase:=0.0
var conversation_room:=""
var conversation_student:=""
var conversation_class:=""
var manual_conversation_nonce:=""
var manual_turn_serial:=0
var manual_latest_request:=""
var manual_stream_sent: Dictionary={}
var manual_detached:=false
var manual_mic_signal:=false
var manual_conversations: Dictionary={}
var manual_retired_nonces: Dictionary={}
var manual_speech: Dictionary={}
var manual_requests: Dictionary={}
var sent_manual_turns: Dictionary={}
var natural_speech: Dictionary={}
# Correlate voice stages with the exact requested utterance, not nearby background speech.
var voice_reply_contexts: Dictionary={}
var local_voice_replies: Dictionary={}
var manual_voice_stage: Dictionary={}
var manual_local_speech: Dictionary={}
var voice_room:=""
var voice_class:=""
var voice_student:=""
var voice_until:=0
var voice_invited:=false
var voice_hint: Label
var voice_recognizer=preload("res://scripts/campus/computers/TeacherVoiceActivity.cs").new()
var last_dialogue:={}
var ai_busy:={}
var question_channels: Dictionary={}
var question_owners: Dictionary={}
var question_sequence:=0
var manual_record_epoch:=-1
var manual_reveal_request:=""
var manual_reveal_final:=false
var manual_reveal_budget:=0.0
var voice_invitations: Dictionary={}
var chat_targets: Dictionary={}
var diagnostic_utterances: Dictionary={}
var campus_timeline_id:=""
var voice_room_contexts: Dictionary={}
var voice_channel_rooms: Dictionary={}
var questions: Array[Dictionary]=[]
var ai_stage:={}
var lesson_feedback:={}
var brain=preload("res://scripts/campus/academics/teacher_brain.gd").new()
const CharacterMind=preload("res://scripts/campus/academics/character_mind.gd")
const CharacterBehavior=preload("res://scripts/campus/academics/character_behavior.gd")
const CharacterMotion=preload("res://scripts/campus/academics/character_motion.gd")
const CharacterAffect=preload("res://scripts/campus/academics/character_affect.gd")
var character_mind:=CharacterMind.new()
const CharacterInteraction=preload("res://scripts/campus/academics/character_interaction.gd")
const CharacterSpeech=preload("res://scripts/campus/academics/character_speech.gd")
const Discipline=preload("res://scripts/campus/academics/classroom_discipline.gd")
const DossierStore=preload("res://scripts/campus/academics/character_dossier_store.gd")
const DossierGeneration=preload("res://scripts/campus/academics/character_dossier_generation.gd")
const Personas=preload("res://scripts/campus/academics/character_personas.gd")
var character_interaction:=CharacterInteraction.new()
var character_generation:=DossierGeneration.new()
var character_generation_clock:=0.0
var character_epoch:=0
var character_jobs:=0
var discipline_records: Dictionary={}
var pending_discipline_warnings: Dictionary={}
var character_debug: Window
var character_debug_text: TextEdit
var appearance_catalog: Dictionary={}
var reaction_labels:={}
var reaction_until:={}
var speech_player: Node
var speech_synth: Node
var speech_serial:={}
var speech_turn_timings: Dictionary={}
var received_voice:={}
var voice_transfer=preload("res://scripts/campus/voice/speech_audio_transfer.gd").new()
var speech_routes: Dictionary={}
var natural_voice: Node
var shared_microphone: Node
var pending_voice:={}
var classmate_voice_serials:={}
var class_calls:={}
var classroom_phase:={}
var attention:={}
var reaction_pose:={}
var class_overlap:={}
var memory_clock:=0.0
var memory_error: Error=OK
var seat_watch: Dictionary={}
var verified_incidents: Array[Dictionary]=[]
var seat_watch_clock:=0.0
signal classroom_disruption(room: String,teacher: String)
func build(owner: Node) -> void:
 game=owner;rng.randomize()
 brain.bind_mind(character_mind)
 character_interaction.bind(character_mind,brain)
 character_generation.publication_guard=func(id: String):return id not in question_channels.values() and "classmate:"+id not in question_channels.values() and character_jobs==0
 var events: Node=game.lecture_classes.classroom_events
 if is_instance_valid(events):classroom_disruption.connect(events.on_teacher_disruption)
 if multiplayer.is_server():_sync_character_profile()
 _build_conversation_ui()
 speech_player=SpeechPlayer.new();speech_player.name="TeacherSpeechPlayer";add_child(speech_player)
 speech_player.process_mode=Node.PROCESS_MODE_ALWAYS
 speech_player.playback_started.connect(_character_audio_started)
 speech_player.utterance_finished.connect(_character_audio_finished)
 speech_player.utterance_lifecycle.connect(_record_speech_lifecycle)
 speech_synth=SpeechSynth.new();speech_synth.name="TeacherSpeechSynth";add_child(speech_synth)
 speech_synth.process_mode=Node.PROCESS_MODE_ALWAYS
 speech_synth.completed.connect(_speech_completed)
 speech_synth.pcm_ready.connect(_speech_pcm_ready)
 speech_synth.timing_ready.connect(_speech_timing_ready)
 speech_synth.segment_completed.connect(_speech_segment_completed)
 speech_synth.chunk_outcome.connect(_speech_chunk_outcome)
 if multiplayer.is_server() and KokoroProvider.selected():
  kokoro_provider=KokoroProvider.new()
  kokoro_provider.name="KokoroSpeechProvider"
  kokoro_provider.process_mode=Node.PROCESS_MODE_ALWAYS
  add_child(kokoro_provider)
  kokoro_provider.configure_cloud_fallback(game.host_openai,bool(KokoroProvider.preferences().paid_fallback))
  speech_synth.configure_provider(kokoro_provider)
 else:speech_synth.configure_provider(game.host_openai)
 if multiplayer.is_server():speech_synth.enable_persistent_cache()
 var paused_queue:=Timer.new()
 paused_queue.process_mode=Node.PROCESS_MODE_ALWAYS
 paused_queue.wait_time=.15
 paused_queue.timeout.connect(func():
  if get_tree().paused and multiplayer.is_server() and not questions.is_empty():_next_question())
 add_child(paused_queue)
 paused_queue.start()
 shared_microphone=preload("res://scripts/campus/voice/microphone_capture.gd").shared(self)
 shared_microphone.packet_ready.connect(_manual_capture_packet)
 tree_exiting.connect(_cancel_recording)
 natural_voice=preload("res://scripts/campus/voice/npc_voice_router.gd").new();natural_voice.name="NaturalVoice";add_child(natural_voice);natural_voice.build(game,self)
 lunch=_make_model("ms_lunch");lunch.name="MsLunch";add_child(lunch)
 lunch.position=lunch_patrol.position
 lunch.set_meta("faculty_id","ms_lunch")
 _tag_name(lunch,"Ms Lunch")
 # Ambient people use the same raycast interaction layer as teachers and
 # students, without pretending to belong to any classroom session.
 var ambient_target:=StaticBody3D.new()
 ambient_target.name="AmbientInteraction"
 ambient_target.collision_layer=4;ambient_target.collision_mask=0
 ambient_target.set_meta("role","ambient_npc")
 ambient_target.set_meta("actor_id","ms_lunch")
 ambient_target.set_meta("label","Ms Lunch")
 lunch.add_child(ambient_target)
 var ambient_hit:=CollisionShape3D.new()
 var ambient_shape:=CapsuleShape3D.new()
 ambient_shape.radius=.34;ambient_shape.height=1.7
 ambient_hit.shape=ambient_shape;ambient_hit.position.y=.85
 ambient_target.add_child(ambient_hit)
 if multiplayer.is_server():
  _rotate("ac_lab");_rotate("dc_lab")
 game.session.roster_changed.connect(_publish)
 game.session.roster_changed.connect(_prune_dialogue)
 game.session.chat_received.connect(_on_player_message)
 game.session.leaving.connect(_save_memory)
 game.session.leaving.connect(_clear_speech)
 game.session.restarted.connect(_clear_speech)
func _sync_character_profile() -> bool:
 if not multiplayer.is_server():return false
 var profile:=str(game.school.local_identity)
 if profile.is_empty():memory_error=ERR_INVALID_PARAMETER;return false
 if profile==brain.host_profile() and DossierStore.host_identity==profile:return true
 # Finish an already-perceived exchange in its original host namespace.
 if character_jobs>0 or not ai_busy.is_empty() or game.host_openai.busy:return false
 character_generation.cancel()
 var error: Error=brain.set_host_profile(profile)
 if error!=OK:
  memory_error=error
  return false
 character_epoch+=1
 character_interaction.clear_encounters()
 discipline_records.clear()
 pending_discipline_warnings.clear()
 character_interaction.diagnostics.clear()
 if not brain.load_memory():
  memory_error=ERR_FILE_CORRUPT
  push_warning("Character memory could not be loaded; the existing files are preserved for recovery.")
 else:memory_error=OK
 var dossier_error:=DossierStore.set_host_profile(profile)
 if dossier_error!=OK:push_warning("Character dossiers could not be loaded; existing data is preserved.")
 for teacher_id in Roster.all_people():
  var person:=Characters.teacher(str(teacher_id))
  # Only older save formats carried these authored anchors. A new host's first
  # conversation must not introduce legacy personal answers at the next load.
  var existing_history: bool=int(brain.loaded_memory_version)<8
  if existing_history:
   var prior: Dictionary=Personas.legacy_biography(str(teacher_id))
   var saved: Dictionary=brain.biographies.get_or_add(teacher_id,{})
   for topic in prior:
    if not saved.has(topic):saved[topic]=prior[topic];brain.memory_dirty=true
  if DossierStore.get_dossier(str(teacher_id)).get("generation",{}).get("status")!="complete":
   DossierStore.preserve_biography(str(teacher_id),brain.character_biography(person))
 if is_instance_valid(game.lecture_classes.classroom_students):game.lecture_classes.classroom_students.configure(game)
 character_generation.configure(game.host_openai,game.lecture_classes.classroom_students.population,brain)
 return true

## Host-only completion callbacks supply an already checked outcome. Never
## accept an answer, numeric mark, or a conversational claim through this path.
func record_human_academic_outcome(activity: Dictionary,identity: String,kind: String,correct: bool,event_id: String) -> bool:
 if not multiplayer.is_server() or not is_instance_valid(game):return false
 var profile:=str(game.school.local_identity)
 if profile.is_empty() or profile!=brain.host_profile():return false
 if identity.is_empty() or identity.begins_with("campus_student_") or event_id.is_empty():return false
 if str(activity.get("id","")).is_empty() or not activity.get("students",{}).has(identity):return false
 var teacher_id:=str(activity.get("teacher",""))
 if not Roster.has(teacher_id):return false
 var teacher:=Characters.teacher(teacher_id)
 var token:="human_activity:"+JSON.stringify([activity.id,event_id,identity,kind]).sha256_text()
 return brain.remember_activity(teacher,identity,kind,str(activity.get("course","")),correct,
  int(Time.get_unix_time_from_system()),token,int(activity.get("week",0)))

func _clear_speech() -> void:
 character_interaction.clear_encounters()
 character_generation.cancel()
 # Invalidate every in-flight lecture planner guard before cancelling playback.
 # A detached class must never retain a request or publish a late presentation.
 segment_plan_requests.clear()
 lecture_prefetches.clear()
 _cancel_recording()
 _stop_voice_conversation()
 manual_conversation_nonce="";manual_turn_serial=0;manual_latest_request="";manual_detached=false
 manual_stream_sent.clear()
 manual_conversations.clear();manual_requests.clear();sent_manual_turns.clear();manual_retired_nonces.clear();manual_speech.clear();manual_local_speech.clear();natural_speech.clear()
 voice_reply_contexts.clear();local_voice_replies.clear();manual_voice_stage.clear()
 chat_targets.clear()
 ai_stage.clear()
 character_epoch+=1
 _save_memory()
 discipline_records.clear()
 pending_discipline_warnings.clear()
 lesson_feedback.clear()
 for room in ["ac_lab","dc_lab"]:_hide_lab(room)
 lab_routes.clear();lab_entries.clear();lab_handoffs.clear()
 ai_busy.clear();question_channels.clear();question_owners.clear();voice_invitations.clear();voice_room_contexts.clear();voice_channel_rooms.clear();questions.clear();ai_stage.clear()
 if is_instance_valid(speech_player):speech_player.clear_session()
 diagnostic_utterances.clear()
 if not campus_timeline_id.is_empty():ClassDebugLog.finish_conversation_session(campus_timeline_id);campus_timeline_id=""
 if is_instance_valid(speech_synth):speech_synth.clear_session()
 speech_serial.clear()
 speech_turn_timings.clear()
 received_voice.clear()
 pending_voice.clear()
 speech_routes.clear()
 remote_presentation_receivers.clear()
 if is_instance_valid(natural_voice):natural_voice.clear_session()
 classmate_voice_serials.clear()
 class_calls.clear()
 classroom_phase.clear()
 for room in reaction_pose.keys():_clear_reaction_pose(str(room))
 class_overlap.clear()
 seat_watch.clear();seat_watch_clock=0.0
 verified_incidents.clear()
 classroom_routes.clear();classroom_route_seen.clear();classroom_group_visits.clear();classroom_remote.clear();classroom_motion_seq.clear();classroom_remote_seq.clear();classroom_last_positions.clear()
func _exit_tree() -> void:
 DossierStore.poll_save(true)
 ClassDebugLog.close_all()

func _notification(what: int) -> void:
 if what!=NOTIFICATION_PREDELETE:return
 if is_instance_valid(voice_recognizer):voice_recognizer.Release()
 voice_recognizer=null

func _save_memory() -> void:
 _persist_memory(false)
func _persist_memory(periodic: bool) -> void:
 if not multiplayer.is_server():return
 if brain.memory_blocked and not brain.memory_dirty:
  if brain.retry_memory_load():memory_error=OK
 var started:=Time.get_ticks_usec()
 var error: Error=brain.queue_memory_save() if periodic else brain.save_memory()
 _record_classroom_cost("faculty_relationship_save_dispatch" if periodic else "faculty_relationship_save_flush",started)
 started=Time.get_ticks_usec()
 if periodic:DossierStore.queue_save()
 else:
  DossierStore.poll_save(true)
  if DossierStore.dirty:DossierStore.save()
 _record_classroom_cost("faculty_dossier_save_dispatch" if periodic else "faculty_dossier_save_flush",started)
 if error!=memory_error:
  if error!=OK:push_warning("Teacher relationship save failed (%d); observations remain in memory for retry."%error)
  memory_error=error
func _pick(courses: Array,excluded: Array) -> String:
 var candidates:=Roster.eligible(courses,excluded)
 return "" if candidates.is_empty() else str(candidates[rng.randi_range(0,candidates.size()-1)])
func pick_lecture(course: String) -> String:
 var excluded: Array=current.values()
 for activity in game.lecture_classes.classes.values():
  var id:=str(activity.get("teacher",""))
  if not id.is_empty() and id not in excluded:excluded.append(id)
 return _pick([course],excluded)
func generate_teacher(course: String,style: String) -> Dictionary:
 if not multiplayer.is_server() or not _sync_character_profile():return {"ok":false,"error":"Only the active host can create an instructor."}
 if not game.host_openai.enabled or not game.host_openai.configured():return {"ok":false,"error":"Enable the host OpenAI connection first."}
 return character_generation.request_teacher(course,style)
func _rotate(room: String) -> void:
 var excluded: Array=current.values()
 for exchange in lab_handoffs.values():excluded.append(exchange.incoming)
 for activity in game.lecture_classes.classes.values():
  var id:=str(activity.get("teacher",""))
  if not id.is_empty() and id not in excluded:excluded.append(id)
 var id:=_pick(["ELM253"] if room=="ac_lab" else ["ETY155","DGS266"],excluded)
 if id.is_empty():return
 var visit:=_lab_visit(room)
 if visit.get("phase","")=="office_hours":
  if lesson_question_active(room):
   remaining[room]=10.
   return
  var outgoing: String=visit.teacher
  lab_handoffs[room]={"outgoing":outgoing,"incoming":id,"due":Time.get_ticks_msec()+4400,"started":Time.get_ticks_msec(),"waiting":true,"handoff":""}
  remaining[room]=ROTATE_SECONDS
  _begin_staff_handoff(room,lab_handoffs[room],visit.duplicate(true))
  return
 _switch_lab_instructor(room,id)

func _switch_lab_instructor(room: String,id: String) -> void:
 current[room]=id;remaining[room]=ROTATE_SECONDS
 _hide_lab(room)
 _publish()

func _finish_lab_handoffs(now: int) -> void:
 for room in lab_handoffs.keys():
  var exchange: Dictionary=lab_handoffs[room]
  var visit:=_lab_visit(room)
  var incoming: String=exchange.incoming
  if visit.get("teacher","")!=exchange.outgoing or _scheduled_teacher(incoming) or incoming in current.values():
   lab_handoffs.erase(room)
   remaining[room]=minf(float(remaining[room]),60.)
   continue
  if exchange.get("waiting",false) and now<int(exchange.get("started",now))+35000:continue
  if now<int(exchange.due) or lesson_question_active(room):continue
  lab_handoffs.erase(room)
  _switch_lab_instructor(room,incoming)
  _sync_lab_teachers()
  _answer_staff_handoff(room,exchange)

func _begin_staff_handoff(room: String,exchange: Dictionary,activity: Dictionary) -> void:
 var outgoing:=str(exchange.outgoing)
 var incoming:=str(exchange.incoming)
 var started:=int(exchange.started)
 var result:=await generate_character_exchange(Characters.teacher(outgoing),incoming,activity,"",{"initiate":true,"defer_record":true,"intention":"Your office-hours shift is ending. Address the incoming colleague and hand over in your own manner. Do not promise effort or warmth that is unlike you.","interlocutor":{"name":Roster.entry(incoming).name,"role":"teacher"},"_valid":func():return lab_handoffs.get(room,{}).get("incoming","")==incoming and int(lab_handoffs.get(room,{}).get("started",-1))==started})
 if not lab_handoffs.has(room) or lab_handoffs[room].get("incoming","")!=incoming or int(lab_handoffs[room].get("started",-1))!=started:return
 exchange.waiting=false
 if result.is_empty() or result.get("cancelled",false):return
 exchange.handoff=str(result.line)
 exchange.due=Time.get_ticks_msec()+clampi(str(result.line).length()*40,4400,12000)
 if not str(result.line).is_empty():_staff_line(room,outgoing,str(result.line))
 character_interaction.record(result,not str(result.line).is_empty())

func _answer_staff_handoff(room: String,exchange: Dictionary) -> void:
 var incoming:=str(exchange.incoming)
 var outgoing:=str(exchange.outgoing)
 var person:=Characters.teacher(incoming)
 var activity:=_lab_visit(room)
 # A timed-out or deliberately silent opening was never heard. The incoming
 # colleague can observe the shift change without remembering an invented quote.
 var opening:=str(exchange.get("handoff",""))
 var intention:="Your colleague handed over the office-hours shift. Reply as yourself; do not imply enthusiasm or unlimited help if it is unlike you."
 if opening.is_empty():intention="Your office-hours shift has started. Your colleague has said nothing to you. If you speak, initiate naturally in your own manner without inventing a prior exchange."
 var result:=await generate_character_exchange(person,outgoing,activity,opening,{"initiate":opening.is_empty(),"defer_record":true,"intention":intention,"observed_event":{"kind":"staff_shift_started","room":room},"interlocutor":{"name":Roster.entry(outgoing).name,"role":"teacher"}})
 if result.is_empty() or result.get("cancelled",false):return
 if str(result.line).is_empty():
  character_interaction.record(result,false)
  return
 _staff_line(room,incoming,str(result.line))
 character_interaction.record(result,true)
 # The outgoing colleague hears the actual reply to their handoff. No third
 # utterance is generated and no second copy of either speaker's event is made.
 await generate_character_exchange(Characters.teacher(outgoing),incoming,{},str(result.line),{"listen_only":true,"observed_event":{"kind":"staff_handoff_reply","room":room}})

func _staff_line(room: String,id: String,line: String) -> void:
 var point:=_teacher_position(room)
 var serial:=_next_speech(room)
 _show_reaction(room,id,line,point,serial,1)
 _broadcast_reaction(room,id,line,point,serial,1)
func _show_lab(room: String,id: String,animated: bool=false) -> void:
 if not Roster.has(id):return
 _clear_reaction_pose(room)
 if is_instance_valid(speech_player):speech_player.cancel(room)
 if is_instance_valid(speech_synth):speech_synth.cancel(room)
 var root: Node3D=game.school_world.teacher if room=="ac_lab" else game.school_world.dc_instructor
 var old: Node3D=root.get_node_or_null("InstructorModel")
 if is_instance_valid(old) and not old.is_queued_for_deletion() and str(old.get_meta("faculty_id",""))==id:
  old.visible=true
  return
 if old==null:
  for child in root.get_children():
   if child is Node3D and not child is CollisionObject3D:old=child;break
 if old!=null:root.remove_child(old);old.queue_free()
 for child in root.get_children():
  if child is CollisionObject3D:child.collision_layer=0
 var model:=_make_model(id);model.name="InstructorModel";model.set_meta("faculty_id",id);model.visible=true;model.rotation.y=PI if room=="ac_lab" else 0.0
 root.add_child(model);root.move_child(model,0)
 _tag_name(model,str(Roster.entry(id).name))
 var target:=StaticBody3D.new();target.name="ClassInstructorTarget";target.collision_layer=4;target.collision_mask=0
 target.set_meta("role","faculty_teacher");target.set_meta("room",room);target.set_meta("label",str(Roster.entry(id).name))
 var hit:=CollisionShape3D.new();var shape:=CapsuleShape3D.new();shape.radius=.28;shape.height=1.75;hit.shape=shape;hit.position.y=.9;target.add_child(hit);model.add_child(target)
 if animated:
  var definition: Dictionary=game.campus.registry.get_room(room)
  var center: Vector3=game.campus.registry.vector(definition.center)
  var door: Vector3=game.campus.registry.vector(definition.door)
  var inward: Vector3=(center-door).normalized()
  var entry: Vector3=door+inward*1.7
  var home:=Vector3(model.global_position.x,entry.y,model.global_position.z)
  var path:=ClassroomRoute.plan(game,room,entry,home,0.0)
  if not path.is_empty():
   lab_entries[room]=entry
   model.global_position=entry
   lab_routes[room]={"path":path,"departing":false,"index":0}
func _hide_lab(room: String) -> void:
 if room not in ["ac_lab","dc_lab"] or not is_instance_valid(game) or not is_instance_valid(game.school_world):return
 _clear_reaction_pose(room)
 if is_instance_valid(speech_player):speech_player.cancel(room)
 if is_instance_valid(speech_synth):speech_synth.cancel(room)
 var root: Node3D=game.school_world.teacher if room=="ac_lab" else game.school_world.dc_instructor
 if not is_instance_valid(root):return
 var current_model:=root.get_node_or_null("InstructorModel")
 if is_instance_valid(current_model):
  root.remove_child(current_model)
  current_model.queue_free()
 else:
  for child in root.get_children():
   if child is Node3D and not child is CollisionObject3D:child.visible=false
 for child in root.get_children():
  if child is CollisionObject3D:child.collision_layer=0
 if is_instance_valid(reaction_labels.get(room)):reaction_labels[room].queue_free()
 reaction_labels.erase(room);reaction_until.erase(room)
 lab_routes.erase(room);lab_entries.erase(room)
 classroom_routes.erase(room);classroom_route_seen.erase(room);classroom_homes.erase(room)
 classroom_remote.erase(room)
 classroom_last_positions.erase(room)
func _lab_activity(room: String) -> Dictionary:
 var activity: Dictionary=game.lecture_classes.classes.get(room,{}) if multiplayer.is_server() else game.lecture_classes.public_classes.get(room,{})
 return _formal_activity(room) if activity.is_empty() else activity

func _lab_visit(room: String) -> Dictionary:
 var activity:=_lab_activity(room)
 if not activity.is_empty() or not _freeplay_lab_available(room):return activity
 var id:=str(current.get(room,""))
 if not Roster.has(id) or _scheduled_teacher(id):return {}
 var course: String="ELM253" if room=="ac_lab" else "ETY155"
 if room=="dc_lab" and course not in Roster.entry(id).get("courses",[]):course="DGS266"
 return {"id":"office:%s:%s"%[room,id],"teacher":id,"phase":"office_hours","course":course,"ai_teaching":false}

func _scheduled_teacher(id: String) -> bool:
 var active: Dictionary=game.lecture_classes.classes if multiplayer.is_server() else game.lecture_classes.public_classes
 for scheduled in active.values():
  if scheduled.get("teacher","")==id:return true
 return false

func _formal_activity(room: String) -> Dictionary:
 var school: Node=game.school
 if not school.formal_active() or school.activity.get("room",{}).get("id","")!=room:return {}
 var course:=str(school.activity.get("course_id",""))
 var instructor:=str(school.activity.get("teacher",""))
 if not Roster.has(instructor):
  var eligible: Array=Roster.eligible([course])
  if eligible.is_empty():return {}
  instructor=str(eligible[0])
 var npc_question:=false
 if "formal_class" in game.lecture_classes:npc_question=bool(game.lecture_classes.formal_class.get("npc_voice_question",false))
 return {"id":school.assessment_id,"teacher":instructor,"phase":school.phase,"course":course,"ai_teaching":school.activity.get("ai_teaching",false),
  "week":school.activity.get("week",0),"title":school.project.get("title",course),"_lecture_generation":int(school.activity.get("_lecture_generation",0)),
  "deadline":game.lecture_classes._now()+maxf(0.,float(school.remaining)),"teaching_seconds":float(school.activity.get("teaching_seconds",school.teaching_seconds)),
  "npc_voice_question":npc_question,"preparation_failed":bool(school.activity.get("preparation_failed",false)),"kind":school.activity.get("kind","lecture")}
func _sync_lab_teachers() -> void:
 for room in ["ac_lab","dc_lab"]:
  var activity:=_lab_visit(room)
  _sync_voice_room_context(room,activity)
  var id:=str(activity.get("teacher",""))
  var root: Node3D=game.school_world.teacher if room=="ac_lab" else game.school_world.dc_instructor
  var model:=root.get_node_or_null("InstructorModel")
  if Roster.has(id):
   if not is_instance_valid(model) or model.is_queued_for_deletion() or str(model.get_meta("faculty_id",""))!=id or lab_routes.get(room,{}).get("departing",false):
    _hide_lab(room)
    _show_lab(room,id,bool(activity.get("ai_teaching",false)) or activity.get("phase","")=="office_hours")
  elif is_instance_valid(model) and not lab_routes.get(room,{}).get("departing",false):
   if not lab_entries.has(room):_hide_lab(room);continue
   var path:=ClassroomRoute.plan(game,room,model.global_position,lab_entries[room],0.0)
   if path.is_empty():_hide_lab(room);continue
   var target:=model.get_node_or_null("ClassInstructorTarget") as CollisionObject3D
   if is_instance_valid(target):target.collision_layer=0
   speech_player.cancel(room)
   speech_synth.cancel(room)
   lab_routes[room]={"path":path,"departing":true,"index":0}

func _step_lab_routes(delta: float) -> void:
 for room in lab_routes.keys():
  var root: Node3D=game.school_world.teacher if room=="ac_lab" else game.school_world.dc_instructor
  var model:=root.get_node_or_null("InstructorModel") as Node3D
  if not is_instance_valid(model):lab_routes.erase(room);continue
  var route: Dictionary=lab_routes[room]
  if not multiplayer.is_server() and not route.departing and classroom_remote.has(room):continue
  if int(route.index)>=route.path.size():
   if route.has("return_path"):
    if not route.has("pause_until"):route.pause_until=Time.get_ticks_msec()+2000
    if Time.get_ticks_msec()<int(route.pause_until):continue
    route.path=route.return_path
    route.erase("return_path")
    route.index=0
    continue
   if route.departing:_hide_lab(room)
   else:
    lab_routes.erase(room)
    preload("res://scripts/avatar_model.gd").animate(model,false)
   continue
  var target: Vector3=route.path[route.index]
  var offset:=target-model.global_position
  if offset.length()<.07:route.index+=1;continue
  var next:=model.global_position+offset.limit_length(delta*1.3)
  if not ClassroomRoute.clear_step(game,model.global_position,next):
   route["blocked"]=float(route.get("blocked",0.0))+delta
   if route.blocked>=4.0:
    if route.departing:_hide_lab(room)
    else:
     lab_routes.erase(room)
     preload("res://scripts/avatar_model.gd").animate(model,false)
   continue
  route.blocked=0.0
  model.global_position=next
  model.rotation.y=lerp_angle(model.rotation.y,atan2(offset.x,offset.z),clampf(delta*8.0,0.0,1.0))
  preload("res://scripts/avatar_model.gd").animate(model,true)
func _freeplay_lab_available(room: String) -> bool:
 return game.school.mode in ["Freeplay","Creative Freeplay","Open Lab"] and not game.school.formal_active() and _lab_activity(room).is_empty()
func _make_model(id: String) -> Node3D:
 var appearance:=Roster.config(id)
 var model:=Toon.build(appearance)
 var traits: Dictionary=Characters.teacher(id).traits
 model.set_meta("classroom_walk_speed",lerpf(.53,1.10,float(traits.energy)))
 model.set_meta("classroom_eye_contact",lerpf(2.2,8.,float(traits.confidence)))
 model.set_meta("character_outfit",_outfit_color(Color.html(str(appearance.top)))+" "+str(appearance.outfit))
 if id in ["bradley","mr_bro"]:
  var head:=model.find_child("Head",true,false) as Node3D
  if head:
   var shade:=Toon.material("18262b",.25)
   for side in [-1,1]:Toon.ellipsoid(head,Vector3(side*.087,.016,.214),Vector3(.065,.054,.008),shade,"SunglassLens")
 if id=="ms_lunch":
  for part in ["ArmL","ArmR"]:
   var arm:=model.find_child(part,true,false) as Node3D
   if arm:
    var sleeve:=arm.find_child("Sleeve",true,false) as MeshInstance3D
    if sleeve:sleeve.scale=Vector3(1.65,1.0,1.55)
 return model

func _tag_name(parent: Node3D,value: String) -> void:
 var label_height := 2.05
 var head := parent.find_child("Head",true,false) as Node3D
 if is_instance_valid(head):
  var top := -INF
  for part in head.find_children("*","MeshInstance3D",true,false):
   var mesh := part as MeshInstance3D
   var bounds: AABB = parent.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
   top = maxf(top, bounds.end.y)
  if is_finite(top): label_height = top + .15
 var label:=Label3D.new();label.name="FacultyName";label.text=value;label.position.y=label_height;label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.pixel_size=.003;label.font_size=36;label.outline_size=5;label.visibility_range_end=12;parent.add_child(label)
func _publish() -> void:
 if not multiplayer.is_server() or not game.session.online:return
 for peer in game.session.roster:
  if int(peer)!=multiplayer.get_unique_id() and game.session.peer_connected_now(int(peer)):receive.rpc_id(int(peer),current,Roster.GENERATED)
@rpc("authority","call_remote","reliable")
func receive(value: Dictionary,generated: Dictionary={}) -> void:
 for id in generated:
  if not Roster.has(str(id)):
   var data: Dictionary=generated[id]
   var courses: Array=data.get("courses",[])
   if not courses.is_empty():Roster.add_generated(str(id),{"name":data.get("name",""),"course":courses[0],"style":data.get("style",""),"appearance":data.get("appearance",{})})
 for room in ["ac_lab","dc_lab"]:
  var id:=str(value.get(room,""))
  if Roster.has(id):current[room]=id
 _sync_lab_teachers()
var simulation_paused_at_ms:=-1
var simulation_paused_total_ms:=0
func set_simulation_paused(value: bool) -> void:
 if is_instance_valid(speech_player):speech_player.set_simulation_paused(value)
 if value:
  if simulation_paused_at_ms<0:simulation_paused_at_ms=Time.get_ticks_msec()
  return
 if simulation_paused_at_ms<0:return
 var elapsed:=maxi(0,Time.get_ticks_msec()-simulation_paused_at_ms)
 simulation_paused_total_ms+=elapsed
 simulation_paused_at_ms=-1
 for collection: Dictionary in [classroom_routes,lab_routes,reaction_pose,attention]:
  for entry: Dictionary in collection.values():
   for field in ["until","group_hold_until","mood_until","started","motion_refresh_ms"]:
    if int(entry.get(field,0))>0:entry[field]=int(entry[field])+elapsed
 for key in reaction_until:reaction_until[key]=int(reaction_until[key])+elapsed

var conversation_prune_clock:=0.0

func _process(delta: float) -> void:
 if not is_instance_valid(game):return
 var process_started:=Time.get_ticks_usec()
 var phase_started:=process_started
 _record_step()
 _voice_conversation_step()
 _step_manual_reveal(delta)
 voice_transfer.prune()
 for token in pending_voice.keys():
  var waiting: Dictionary=pending_voice[token]
  if Time.get_ticks_msec()-int(waiting.get("at",0))>125000:
   var channel:=str(token).rsplit("|",true,1)[0]
   _voice_fallback(channel,int(waiting.serial))
 _record_classroom_cost("faculty_voice_and_transfer",phase_started)
 phase_started=Time.get_ticks_usec()
 _sync_lab_teachers()
 _step_lab_routes(delta)
 if multiplayer.is_server():
  conversation_prune_clock+=delta
  if conversation_prune_clock>=.15:
   conversation_prune_clock=0.
   _prune_conversation_contexts()
  _next_question()
  _advance_question_visuals()
  _sync_board_interruptions()
  character_generation_clock+=delta
  if character_generation_clock>=1.0:
   character_generation_clock=0.0
   if game.front.in_game and ai_busy.is_empty() and questions.is_empty() and character_jobs==0 and _sync_character_profile():
    var preferred:=_relevant_character_generation()
    var occupied_class:=false
    for room in game.lecture_classes.classes:
     if not game.lecture_classes.lecture_paused(room):occupied_class=true;break
    character_generation.tick(preferred,true,not preferred.is_empty() and occupied_class)
  if not lab_handoffs.is_empty():_finish_lab_handoffs(Time.get_ticks_msec())
  memory_clock+=delta
  if memory_clock>=10.0:memory_clock=0;_persist_memory(true)
  for room in ["ac_lab","dc_lab"]:
   if game.lecture_classes.classes.has(room) or (game.school.formal_active() and str(game.school.activity.get("room",{}).get("id",""))==room):continue
   remaining[room]=float(remaining[room])-delta
   if remaining[room]<=0:_rotate(room)
  publish_time+=delta
  if publish_time>=5.0:publish_time=0;_publish()
 _record_classroom_cost("faculty_host_housekeeping",phase_started)
 phase_started=Time.get_ticks_usec()
 _sync_lectures()
 lecture_clock += delta
 if multiplayer.is_server() and lecture_clock >= 0.5:
  lecture_clock = 0.0
  _direct_lectures()
 _record_classroom_cost("faculty_lecture_director",phase_started)
 phase_started=Time.get_ticks_usec()
 _step_classroom_routes(delta)
 _animate_lecture_movement()
 if multiplayer.is_server():
  seat_watch_clock+=delta
  if seat_watch_clock>=1.0:
   seat_watch_clock=0.0
   _observe_classroom_seats()
 _prune_class_calls()
 for room in reaction_until.keys():
  if Time.get_ticks_msec()>=int(reaction_until[room]):
   if is_instance_valid(reaction_labels.get(room)):reaction_labels[room].queue_free()
   reaction_labels.erase(room);reaction_until.erase(room)
 for room in attention.keys():
  var state: Dictionary=attention[room]
  var model: Variant=state.get("model")
  if not is_instance_valid(model):attention.erase(room);continue
  var target: float=float(state.get("target",0.0)) if Time.get_ticks_msec()<int(state.get("until",0)) else float(state.get("rest",0.0))
  model.rotation.y=lerp_angle(model.rotation.y,target,minf(1.0,delta*5.0))
  if Time.get_ticks_msec()>=int(state.get("until",0)) and absf(angle_difference(model.rotation.y,target))<.01:
   model.rotation.y=target;attention.erase(room)
 _record_classroom_cost("faculty_routes_and_seats",phase_started)
 phase_started=Time.get_ticks_usec()
 _sync_board_stroke_poses()
 for room in reaction_pose.keys():
  var pose: Dictionary=reaction_pose[room]
  var model: Node3D=pose.get("model") as Node3D
  if not is_instance_valid(model):reaction_pose.erase(room);continue
  var now:=Time.get_ticks_msec()
  var active:=now<int(pose.get("until",0))
  var person_id:=str(pose.get("person_id",model.get_meta("faculty_id","")))
  # Render-only context: do not hydrate/copy persistent character dossiers
  # or emotional histories on every animation frame. Decisions still use live state.
  var refresh_motion:=now>=int(pose.get("motion_refresh_ms",0))
  if refresh_motion:
   var profile:=Characters.teacher(person_id) if Roster.has(person_id) else Classmates.profile_for(person_id)
   pose.motion_profile={"traits":profile.get("traits",{}),"id":person_id} if not profile.is_empty() else {}
   pose.motion_refresh_ms=now+200
   if multiplayer.is_server() and not profile.is_empty():
    var state:=character_mind.context(profile,now)
    pose.mood=state.emotion;pose.affect=state.emotions
  var person: Dictionary=pose.get("motion_profile",{})
  var emotion:=str(pose.get("mood","steady"))
  var affect: Dictionary=pose.get("affect",{})
  if multiplayer.is_server() and not person.is_empty():
   pass
  elif not person.is_empty() and not affect.is_empty():
   CharacterAffect.recover(affect,person.traits,delta)
   emotion=CharacterAffect.dominant(affect,person.traits)
   pose.mood=emotion
  elif now>=int(pose.get("mood_until",0)):emotion="steady"
  var speaking: Dictionary=speech_player.presentations.get(room,{}) if is_instance_valid(speech_player) else {}
  if int(speaking.get("serial",-1))==int(pose.get("speech_serial",-2)) and now<int(speaking.get("until",0)):
   # Natural gesture bursts continue with this utterance instead of cutting
   # every long response off after one fixed three-second animation.
   var elapsed:=float(now-int(pose.get("started",now)))*.001
   active=active or fmod(elapsed,4.5)<1.3+float(person.get("traits",{}).get("expressiveness",.5))*1.4
  var gesture:=str(pose.get("gesture","")) if active else ""
  var point: Vector3=pose.get("point",Vector3.INF)
  var tracked_stroke:=false
  var tracked_board: Node
  if gesture in ["write_board","erase_board"] or room in LECTURE_ROOMS+["ac_lab","dc_lab"]:
   var board:=_lecture_stroke_board(room)
   if is_instance_valid(board):
    var synchronized_gesture: String=board.stroke_gesture()
    if not synchronized_gesture.is_empty():
     var tip: Vector3=board.stroke_target()
     if tip.is_finite():
      gesture=synchronized_gesture
      point=tip
      tracked_stroke=true
      tracked_board=board
      active=true
  if tracked_stroke:
   # Tween runs after base animations. Resolve the tool immediately after ink
   # advances, before Node3D transforms are submitted to the renderer.
   var apply_board_pose:=func():
    if not is_instance_valid(model) or not is_instance_valid(tracked_board) or not is_same(reaction_pose.get(room,{}),pose):return
    var rendered_tip: Vector3=tracked_board.stroke_target()
    if not rendered_tip.is_finite():return
    var writing_arm:=model.get_node_or_null("Body/ArmR") as Node3D
    if not is_instance_valid(writing_arm):return
    if multiplayer.is_server() and not game.lecture_classes.lecture_paused(room) and (not lesson_question_active(room) or _question_visual_drawing(room)):
     # Follow the reachable writing region using ordinary collision-checked
     # movement; the authored shoulder, hand and limb sizes are unchanged.
     var room_data: Dictionary=game.campus.registry.get_room(room)
     var center: Vector3=game.campus.registry.vector(room_data.get("center",Vector3.ZERO))
     var side:=1. if center.z>rendered_tip.z else -1.
     model.rotation.y=PI if side>0. else 0.
     var shoulder_offset:=writing_arm.global_position-model.global_position
     var reach:=float(model.get_meta("board_hand_reach",.48))+float(model.get_meta("board_tool_scale",1.))*(.04 if gesture=="erase_board" else .09)
     var rise:=rendered_tip.y-model.global_position.y-shoulder_offset.y
     var stand_off:=sqrt(maxf(.34*.34,reach*reach-rise*rise))
     var desired:=Vector3(rendered_tip.x-shoulder_offset.x,model.global_position.y,tracked_board.global_position.z+side*stand_off-shoulder_offset.z)
     var movement_delta:=clampf(float(Time.get_ticks_msec()-int(model.get_meta("board_pose_tick",now)))*.001,delta,.5)
     model.set_meta("board_pose_tick",Time.get_ticks_msec())
     var walking:=model.global_position.move_toward(desired,maxf(.8,float(model.get_meta("classroom_walk_speed",.8)))*movement_delta)
     if game.campus.registry.room_contains(room,walking) and ClassroomRoute.clear_step(game,model.global_position,walking):model.global_position=walking
    CharacterMotion.express(model,emotion,delta,gesture,float(now-int(pose.get("started",now)))*.001,rendered_tip,affect,person.get("traits",{}),Vector3.INF,true)
    var target:=writing_arm.get_parent_node_3d().to_local(rendered_tip)-writing_arm.position
    if target.is_zero_approx():return
    # The base animation resets this rotation every frame, so interpolating
    # from that rest pose never converges. The tracked tool follows the exact
    # bounded ink path, while ordinary expression retains its smoothing.
    writing_arm.quaternion=Quaternion(Vector3.DOWN,target.normalized())
    CharacterMotion._fit_board_tool_reach(writing_arm,target.length(),1.)
   var previous_hook: Callable=pose.get("board_pose_hook",Callable())
   var previous_surface: Node=pose.get("board_pose_surface")
   if is_instance_valid(previous_surface) and previous_hook.is_valid() and previous_surface.stroke_advanced.is_connected(previous_hook):previous_surface.stroke_advanced.disconnect(previous_hook)
   pose.board_pose_hook=apply_board_pose;pose.board_pose_surface=tracked_board
   tracked_board.stroke_advanced.connect(apply_board_pose,CONNECT_ONE_SHOT)
  else:CharacterMotion.express(model,emotion,delta,gesture,float(now-int(pose.get("started",now)))*.001,point,affect,person.get("traits",{}),Vector3.INF,false)
  # Gestures finish, but expression/posture continue reflecting actual mood.
  if not active and emotion=="steady" and Time.get_ticks_msec()>=int(pose.get("mood_until",0)):_clear_reaction_pose(room)
 _record_classroom_cost("faculty_expression_and_board_pose",phase_started)
 _update_food_patrol(delta)
 _record_classroom_cost("faculty_total",process_started)

func _record_classroom_cost(label: String,started_us: int) -> void:
 # Diagnostics must remain optional during isolated curriculum generation
 # and when the classroom authority is absent or has been detached.
 if not is_instance_valid(game):return
 var classes:=game.get("lecture_classes") as Node
 if is_instance_valid(classes) and classes.has_method("record_classroom_cost"):classes.record_classroom_cost(label,started_us)

func _sync_board_stroke_poses() -> void:
 # Board snapshots can arrive after the original spoken gesture, including
 # when a student enters a lab halfway through an existing stroke.
 for room in lecture_models.keys()+["ac_lab","dc_lab"]:
  if reaction_pose.has(room):continue
  var model:=_moving_teacher(room)
  if not is_instance_valid(model):continue
  var board:=_lecture_stroke_board(room)
  if is_instance_valid(board) and not board.stroke_gesture().is_empty():
   _character_gesture(room,model,"steady",false)

func _lecture_stroke_board(room: String) -> Node:
 if game.school.activity.get("room",{}).get("id","")==room and is_instance_valid(game.school_world) and is_instance_valid(game.school_world.teaching_board) and game.school_world.teaching_board.active:
  return game.school_world.teaching_board
 return game.lecture_classes.signs.get(room,{}).get("board")

func _relevant_character_generation() -> Array:
 var ids: Array=[]
 for peer in game.session.roster:
  for room in ["ac_lab","dc_lab"]+LECTURE_ROOMS:
   if not game.lecture_classes._inside(int(peer),room):continue
   var activity:=_ai_activity(room)
   var id:=str(activity.get("teacher",""))
   if not id.is_empty() and id not in ids:ids.append(id)
   for member in activity.get("classmates",{}).values():
    var student:=str(member.get("profile",{}).get("id",""))
    if not student.is_empty() and student not in ids:ids.append(student)
 return ids

func _update_food_patrol(delta: float) -> void:
 if multiplayer.is_server():
  var engaged:=false
  for peer in manual_conversations:
   var session: Dictionary=manual_conversations[peer]
   if str(session.get("actor",""))!="ms_lunch":continue
   var local_panel: bool=int(peer)==multiplayer.get_unique_id() and is_instance_valid(conversation) and conversation.visible and str(session.token)==manual_conversation_nonce
   if (local_panel or Time.get_ticks_msec()-int(session.get("last_activity_ms",0))<15000) and _ambient_target_current(int(peer),str(session.get("room",""))):
    engaged=true
    break
  if not engaged and is_instance_valid(natural_voice):
   for turn in natural_voice.remote_turns.values():
    if not bool(turn.get("input_finished",false)) and str(turn.get("target",{}).get("id",""))=="ms_lunch":engaged=true;break
  if not engaged and ai_busy.values().has("ambient"):engaged=true
  if not engaged:
   for route in speech_routes.values():
    if str(route.get("actor",""))=="ms_lunch":engaged=true;break
  if not engaged and is_instance_valid(speech_player) and (speech_player.active.has("npc:ms_lunch") or speech_player.presentations.has("npc:ms_lunch")):engaged=true
  var start: Vector3=lunch_patrol.position+Vector3.UP*.8
  var end: Vector3=start+Vector3(0,0,lunch_patrol.direction*.7)
  var query:=PhysicsRayQueryParameters3D.create(start,end,1)
  var blocked:=not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
  lunch_walking=false if engaged else lunch_patrol.advance(minf(delta,.1),blocked)
  lunch.position=lunch_patrol.position
  lunch_publish+=delta
  if game.session.online and lunch_publish>=.5:
   lunch_publish=0.0
   for peer in game.session.roster:
    if int(peer)!=multiplayer.get_unique_id() and game.session.peer_connected_now(int(peer)):
     _receive_patrol.rpc_id(int(peer),lunch.position,lunch_patrol.direction,lunch_walking)
 else:
  lunch.position=lunch.position.lerp(lunch_remote,minf(1.0,delta*5.0))
 if lunch_walking:
  var facing:=0.0 if lunch_patrol.direction>0 else PI
  lunch.rotation.y=lerp_angle(lunch.rotation.y,facing,minf(1.0,delta*5.0))
 preload("res://scripts/avatar_model.gd").animate(lunch,lunch_walking)

@rpc("authority","call_remote","unreliable_ordered")
func _receive_patrol(position: Vector3,direction: float,walking: bool) -> void:
 if not position.is_finite() or absf(position.x-18.8)>.1 or absf(position.y)>.1 or position.z<18.0 or position.z>48.0 or absf(direction)!=1.0:return
 lunch_remote=position;lunch_patrol.direction=direction;lunch_walking=walking
func _sync_voice_room_context(room: String,activity: Dictionary) -> void:
 var context:={"class_id":str(activity.get("id","")),"teacher":str(activity.get("teacher","")),"phase":str(activity.get("phase","")),"generation":int(activity.get("_lecture_generation",0))}
 var previous: Dictionary=voice_room_contexts.get(room,{})
 if previous==context:return
 if not previous.is_empty():_cancel_room_speech(room)
 voice_room_contexts[room]=context

func suspend_unattended_lecture(room: String,class_id: String) -> void:
 if not multiplayer.is_server() or not is_instance_valid(game):return
 var activity: Dictionary=_ai_activity(room)
 if str(activity.get("id",""))!=class_id:return
 var state: Dictionary=game.school.activity if game.school.mode=="Class" and game.school.phase=="lesson" and str(game.school.activity.get("room",{}).get("id",""))==room else activity
 if LessonBoardState.set_pause(state,"unattended",true,Time.get_unix_time_from_system()):_publish_lecture_display(room,state)
 if state.get("ai_waiting",false):
  var key:=str(state.get("ai_wait_key",""))
  _release_lesson_wait(room,state,key,true)
  ai_stage.erase(room)
 state.erase("lecture_canvas_reset_pending")
 state.erase("lecture_slide_inspection")
 _prune_conversation_contexts()
 questions=questions.filter(func(entry: Dictionary):return str(entry.get("room",""))!=room)
 if is_instance_valid(natural_voice):natural_voice.invalidate_stale_contexts()
 _cancel_room_speech(room)
 classroom_routes.erase(room);classroom_route_seen.erase(room);classroom_group_visits.erase(room);attention.erase(room)
 for peer in game.session.roster:
  if int(peer)!=multiplayer.get_unique_id() and game.session.peer_connected_now(int(peer)):_stop_unattended_audio.rpc_id(int(peer),room)

func resume_unattended_lecture(room: String,class_id: String,seconds: float) -> void:
 if not multiplayer.is_server() or str(_ai_activity(room).get("id",""))!=class_id:return
 var state: Dictionary=game.school.activity if game.school.mode=="Class" and game.school.phase=="lesson" and str(game.school.activity.get("room",{}).get("id",""))==room else game.lecture_classes.classes.get(room,{})
 if LessonBoardState.set_pause(state,"unattended",false,Time.get_unix_time_from_system()):_publish_lecture_display(room,state)
 var route: Dictionary=classroom_routes.get(room,{})
 for key in ["until","group_hold_until"]:
  if route.has(key):route[key]=int(route[key])+roundi(seconds*1000.)

func terminate_unattended_lecture(room: String,class_id: String) -> void:
 if not multiplayer.is_server():return
 for request_key in segment_plan_requests.keys():
  if str(request_key).begins_with(room+":"+class_id+":"):segment_plan_requests.erase(request_key)
 _cancel_room_speech(room)
 ai_stage.erase(room);lecture_cues.erase(room)
 classroom_routes.erase(room);classroom_group_visits.erase(room);classroom_route_seen.erase(room)
 class_overlap.erase(room);attention.erase(room)
 lesson_feedback.erase(class_id)
 for i in range(questions.size()-1,-1,-1):
  if str(questions[i].get("room",""))==room and str(questions[i].get("class",""))==class_id:questions.remove_at(i)
 for peer in manual_conversations.keys():
  var session: Dictionary=manual_conversations[peer]
  if str(session.get("room",""))==room and str(session.get("class_id",""))==class_id:_end_manual_session(int(peer),str(session.token))
 for peer in game.session.roster:
  if int(peer)!=multiplayer.get_unique_id() and game.session.peer_connected_now(int(peer)):_stop_unattended_audio.rpc_id(int(peer),room)

@rpc("authority","call_remote","reliable")
func _stop_unattended_audio(room: String) -> void:
 if room not in LECTURE_ROOMS+["ac_lab","dc_lab"]:return
 _cancel_room_speech(room)

func _cancel_room_speech(room: String) -> void:
 # Cancel the underlying provider work as well as local playback. Merely
 # hiding or stopping a label leaves cloud TTS billing and network traffic
 # running after the last student has left.
 var channels: Array[String]=[room]
 for channel in voice_channel_rooms:
  if str(voice_channel_rooms[channel])==room and channel not in channels:channels.append(str(channel))
 for token in speech_routes.keys():
  var route: Dictionary=speech_routes[token]
  if str(route.get("room",""))!=room:continue
  var channel:=str(token).get_slice("|",0)
  if channel not in channels:channels.append(channel)
  speech_routes.erase(token)
 for token in pending_voice.keys():
  if str(pending_voice[token].get("room",""))==room:pending_voice.erase(token)
 for channel in channels:
  if is_instance_valid(speech_synth):speech_synth.cancel(channel)
  if is_instance_valid(speech_player):speech_player.cancel(channel)
  for token in pending_voice.keys():
   if str(token).begins_with(channel+"|"):pending_voice.erase(token)
  for token in speech_routes.keys():
   if str(token).begins_with(channel+"|"):speech_routes.erase(token)
  _clear_reaction_pose(channel)

func _sync_lectures() -> void:
 var active: Dictionary=game.lecture_classes.public_classes
 var formal_room:=str(game.school.activity.get("room",{}).get("id",""))
 if formal_room in LECTURE_ROOMS and not active.has(formal_room):
  var formal:=_formal_activity(formal_room)
  if not formal.is_empty():
   active=active.duplicate()
   active[formal_room]=formal
 for room in lecture_models.keys():
  if not active.has(room) or str(active[room].get("teacher",""))!=str(lecture_models[room].get_meta("faculty_id","")):
   classroom_routes.erase(room);classroom_homes.erase(room);classroom_route_seen.erase(room);classroom_group_visits.erase(room);classroom_remote.erase(room);classroom_motion_seq.erase(room);classroom_remote_seq.erase(room);classroom_last_positions.erase(room)
   _clear_reaction_pose(room)
   if is_instance_valid(speech_player):speech_player.cancel(room)
   if is_instance_valid(speech_synth):speech_synth.cancel(room)
   lecture_models[room].queue_free();lecture_models.erase(room)
 for room in active:
  var live_context: Dictionary=_lab_visit(room) if room in ["ac_lab","dc_lab"] else game.lecture_classes.classes.get(room,active[room]) if multiplayer.is_server() else active[room]
  _sync_voice_room_context(room,live_context)
  var phase: String=str(live_context.get("phase",""))
  if str(classroom_phase.get(room,""))=="lesson" and phase!="lesson" and is_instance_valid(speech_player):speech_player.cancel(room)
  if str(classroom_phase.get(room,""))=="lesson" and phase!="lesson" and is_instance_valid(speech_synth):speech_synth.cancel(room)
  if str(classroom_phase.get(room,""))=="lesson" and phase!="lesson":_clear_reaction_pose(room)
  if phase!="lesson":class_overlap.erase(room)
  classroom_phase[room]=phase
  if room not in LECTURE_ROOMS or lecture_models.has(room):continue
  var id:=str(active[room].get("teacher",""))
  if not Roster.has(id):continue
  var model:=_make_model(id);model.name="LectureTeacher";model.set_meta("faculty_id",id)
  var info: Dictionary = game.campus.registry.get_room(room)
  var center: Vector3 = game.campus.registry.vector(info.center)
  var desk: Vector3 = game.lecture_classes.signs[room].desk
  var toward_center := signf(center.x-desk.x)
  var candidates := [desk + Vector3(toward_center*1.45,0,0), desk + Vector3(0,0,-1.05), desk + Vector3(-toward_center*1.45,0,0)]
  model.position = Vector3(candidates[0].x, center.y, candidates[0].z)
  for candidate in candidates:
   var at := Vector3(candidate.x, center.y, candidate.z)
   if game.campus.registry.room_contains(room, at) and ClassroomRoute.clear_step(game, at, at):
    model.position = at
    break
  _ground_standing_model(model)
  add_child(model);_tag_name(model,str(Roster.entry(id).name));lecture_models[room]=model
  classroom_homes[room]=model.global_position
  var target:=StaticBody3D.new();target.collision_layer=4;target.collision_mask=0;target.set_meta("role","faculty_teacher");target.set_meta("room",room);target.set_meta("label",str(Roster.entry(id).name));model.add_child(target)
  var hit:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=.3;capsule.height=1.7;hit.shape=capsule;hit.position.y=.85;target.add_child(hit)
 for room in classroom_phase.keys():
  if not active.has(room):
   _sync_voice_room_context(str(room),_lab_visit(str(room)) if room in ["ac_lab","dc_lab"] else {})
   _clear_reaction_pose(room);class_overlap.erase(room);classroom_phase.erase(room)

func _ground_standing_model(model: Node3D) -> void:
 var sole_y := INF
 for leg_name in ["LegL", "LegR"]:
  var leg := model.get_node_or_null(leg_name) as Node3D
  if leg == null: continue
  for part in leg.get_children():
   if part is MeshInstance3D and str(part.get_meta("toon_part", part.name)).begins_with("Sole"):
    var bounds: AABB = leg.transform * part.transform * part.get_aabb()
    sole_y = minf(sole_y, bounds.position.y)
 if not is_finite(sole_y): return
 for part in model.get_children():
  if part is Node3D: part.position.y -= sole_y

func _direct_lectures() -> void:
 var active_ids: Array[String]=[str(game.school.assessment_id)]
 for value in game.lecture_classes.classes.values():
  if not str(value.get("id","")).is_empty():active_ids.append(str(value.id))
 for key in lesson_feedback.keys():
  if key not in active_ids:lesson_feedback.erase(key)
 for room in lecture_cues.keys():
  if not game.lecture_classes.classes.has(room): lecture_cues.erase(room)
 for room in game.lecture_classes.classes:
  var activity: Dictionary = game.lecture_classes.classes[room]
  if game.lecture_classes.lecture_paused(room):continue
  var phase := str(activity.get("phase",""))
  var teacher := str(activity.get("teacher",""))
  if not Roster.has(teacher): continue
  var panel: Node = game.lecture_classes.classroom_events
  var current_event: Dictionary = panel.service.rooms.get(room,{}) if is_instance_valid(panel) and is_instance_valid(panel.service) else {}
  var now: float = game.lecture_classes._now()
  var cue: Dictionary
  if phase == "arrival":
   cue = {"key":"arrival", "text":""}
  elif phase == "lesson":
   if lesson_question_active(room):continue
   if ClassLessonPlan.coverage_driven(activity,activity.teaching) and current_event.is_empty():
    _maybe_ai_lesson(room)
    continue
   if activity.get("ai_teaching",false) and current_event.is_empty():
    _maybe_ai_lesson(room)
    var board: Dictionary=game.lecture_classes._stage(activity)
    var lesson_time: float=game.lecture_classes.lesson_duration(activity)-maxf(0.,float(activity.deadline)-now)
    if activity.get("ai_waiting",false) or lesson_time-float(board.get("start_seconds",0.))<9.:continue
   if not current_event.is_empty():
    if now >= float(current_event.get("open_at",0)): continue
    cue = {"key":"practice:"+str(current_event.round.event_id), "text":CharacterBehavior.classroom_line(Characters.teacher(teacher),"practice")}
   else:
    cue = _character_lecture_cue(activity,game.lecture_classes._stage(activity),now,teacher)
  if cue.is_empty(): continue
  var key := str(activity.id)+":"+str(cue.key)
  if lecture_cues.get(room,"") == key: continue
  var point := _teacher_position(room)
  if not point.is_finite(): continue
  lecture_cues[room] = key
  var teacher_profile:=Characters.teacher(teacher)
  var pose:=""
  var gesture_point:=Vector3.INF
  if phase=="arrival" and float(teacher_profile.traits.warmth)>.77 and float(teacher_profile.traits.energy)>.55:
   pose="wave"
  elif phase=="lesson" and cue.has("anchor") and float(teacher_profile.traits.demonstrations)>.87 and lecture_models.has(room):
   pose="point"
   gesture_point=game.lecture_classes.signs[room].board.global_position
  var intention:="You have entered the classroom. Greet the students as yourself and remind them to sign attendance for "+str(activity.course)+" and take a seat." if phase=="arrival" else "Address the next classroom objective as this person. Explain the supplied course point accurately or introduce the upcoming independent practice. Your interests, teaching motivation and mood determine the manner."
  var objective: Dictionary=game.lecture_classes._stage(activity) if phase=="lesson" else {"required_information":["Sign attendance for "+str(activity.course),"Take a seat"]}
  _announce_character(room,teacher,activity,"classroom:"+str(activity.get("course","")),intention,"",2,{"teaching_step":objective,"official_communication":true,"_presentation_pose":pose,"_presentation_point":gesture_point,"_valid":func():return str(lecture_cues.get(room,""))==key})
  if phase == "lesson" and cue.has("anchor") and lecture_models.has(room):
   var board: Node3D = game.lecture_classes.signs[room].board
   var goal := Vector3(board.global_position.x + float(cue.anchor), classroom_homes[room].y, board.global_position.z + 1.7)
   _request_classroom_route(room, teacher, "lecture:"+key, goal, 0.0, 0, Time.get_ticks_msec()+24000)

func _maybe_ai_lesson(room: String) -> void:
 if game.lecture_classes.lecture_paused(room):return
 var activity: Dictionary=game.lecture_classes.classes.get(room,{})
 if activity.get("phase","")!="lesson":return
 if not ClassLessonPlan.coverage_driven(activity,activity.get("teaching",{})) and not activity.get("ai_teaching",false):return
 if not _curriculum_ready(room,activity,activity.teaching,false):return
 if (activity.get("kind","")=="lecture" or ClassLessonPlan.coverage_driven(activity,activity.teaching)) and not activity.get("ai_waiting",false) and not lecture_segment_idle(room,activity):return
 var board: Dictionary=game.lecture_classes._stage(activity)
 _queue_ai_lesson(room,activity,activity,board,false)

func _character_lecture_cue(activity: Dictionary,board: Dictionary,now: float,id: String) -> Dictionary:
 var person:=Characters.teacher(id)
 var preferences: Dictionary=Dialogue.personalities().get(id,{}).duplicate()
 preferences.talkativeness=clampf(float(person.talk)*.65+float(person.traits.teaching_effort)*.35,0.,1.)
 var cue_activity:=activity.duplicate(true)
 if activity.has("teaching_seconds"):
  cue_activity.teaching={"duration_seconds":float(activity.teaching_seconds)}
 var cue:=LectureDirector.cue(cue_activity,board,now,preferences)
 if float(person.traits.teaching_effort)<.35:cue.erase("anchor")
 return cue

func lecture_segment_idle(room: String,state: Dictionary) -> bool:
 if simulation_paused_at_ms>=0 or (is_inside_tree() and get_tree().paused):return false
 if state.has("question_visual_transaction"):
  _advance_question_visual(room,state)
  if state.has("question_visual_transaction"):return false
 if lesson_question_active(room):
  if state.has("lecture_slide_inspection"):state.lecture_slide_inspection.sample_ms=Time.get_ticks_msec()
  LectureRuntime.processing(state,Time.get_ticks_msec(),true)
  var answering:=int(state.get("lecture_answer_until",0))>0
  state.erase("lecture_answer_until")
  if answering:_publish_lecture_display(room,state)
  return false
 if LectureRuntime.processing(state,Time.get_ticks_msec()):return false
 if state.get("ai_waiting",false) or state.get("npc_voice_question",false) or state.get("presentation_annotation_busy",false):return false
 if LessonBoardState.visual_pending(state,Time.get_unix_time_from_system()):return false
 if state.has("lecture_animation_pending"):
  var playback: RefCounted=state.get("visual_playback")
  if playback!=null and playback.playing and playback.clock<float(playback.scene.get("duration",0.))-.01:return false
  var receipt: Dictionary=state.get("lecture_delivery_pending",{})
  if not receipt.is_empty() and (playback==null or playback.clock<float(playback.scene.get("duration",0.))-.01):
   receipt.action.delivery_method="explain";receipt.action.delivery_fallback="animation_not_completed"
  _debug_event(room,"visual_animation_finished",{"position":playback.clock if playback!=null else 0.})
  state.erase("lecture_animation_pending")
  # Preserve the last scene for follow-up questions and parameter edits.
  if playback!=null:playback.playing=false
  _publish_lecture_display(room,state)
 var panel: Node=game.lecture_classes.classroom_events
 if is_instance_valid(panel) and is_instance_valid(panel.service) and panel.service.rooms.has(room):return false
 if is_instance_valid(speech_player) and (speech_player.active.has(room) or speech_player.presentations.has(room) or speech_player.queued.has(room) or speech_player.awaiting.has(room) or speech_player.has_suspended(room)):return false
 if state.get("question_board_busy",false):return false
 if not state.get("question_board_queue",[]).is_empty():
  _perform_question_board(room,state)
  return false
 if not state.get("lecture_presentation_slide",{}).get("automatic",false) and state.erase("lecture_presentation_slide"):_publish_lecture_display(room,state)
 var pending: Dictionary=state.get("lecture_delivery_pending",{})
 if not pending.is_empty():
  var serial:=int(pending.get("serial",0))
  var cancelled:=not is_instance_valid(speech_player) or serial<=0
  var delivery: Dictionary={}
  if not cancelled:
   cancelled=speech_player.was_cancelled(room,serial) or speech_player.cancellation_revision(room)!=int(pending.get("cancel_revision",0))
   if speech_player.has_method("presentation_result"):delivery=speech_player.presentation_result(room,serial)
  if int(pending.get("segment",-1))!=int(state.get("lecture_segment",0)):cancelled=true
  var visual_receipt: Dictionary=pending.get("visual_receipt",{})
  if not visual_receipt.is_empty() and not bool(visual_receipt.get("presented",false)):cancelled=true
  var unseen: bool=not delivery.get("presented",false)
  pending.action.audio_presented=bool(delivery.get("audio",false))
  pending.action.caption_presented=bool(delivery.get("caption",false))
  if pending.get("action",{}).get("visual_required",false) or pending.get("action",{}).get("visual_started",false):
   pending.action.visual_completed=bool(pending.action.get("visual_started",false)) and not pending.action.has("delivery_fallback")
  if int(pending.get("action",{}).get("presentation_version",1))>=2:
   var shown: Dictionary=state.get("lecture_presentation_slide",{})
   var expected: Array=shown.get("beats",[])
   var seen: Dictionary=state.get("presentation_beats_seen",{})
   var complete: bool=not expected.is_empty() and str(shown.get("id",""))==str(pending.get("presentation_id","")) and int(shown.get("beat_index",-1))==expected.size()-1
   for beat_index in expected.size():
    if not seen.has(beat_index):complete=false
   # The existing final processing interval is part of delivered teaching.
   # Keep its pending receipt until learners have had that inspection time;
   # a question pauses this same interval instead of crediting unseen work.
   if complete and not cancelled and not unseen and not pending.get("final_processing_started",false):
    pending.final_processing_started=true
    LectureRuntime.begin_processing(state,pending.action,Time.get_ticks_msec())
    if LectureRuntime.processing(state,Time.get_ticks_msec()):return false
   pending.action.presentation_complete=complete and not cancelled and not unseen
   pending.action.teacher_action_results=state.get("presentation_teacher_action_results",{}).duplicate(true)
   pending.action.visual_completed=bool(pending.action.visual_completed) and complete
   if not complete:_debug_event(room,"presentation_incomplete",{"presentation_id":pending.get("presentation_id",""),"seen_beats":seen.keys(),"expected_beats":expected.size(),"serial":serial})
  LectureRuntime.metric(state,"audio_playback_ms",float(delivery.get("audio_playback_ms",0)))
  LectureRuntime.metric(state,"caption_visible_ms",float(delivery.get("caption_visible_ms",0)))
  var visual_missing: bool=pending.get("action",{}).get("visual_required",false) and not pending.action.get("visual_completed",false)
  if visual_missing:cancelled=true
  if pending.get("action",{}).get("delivery_mode","")=="independent_material":
   pending.action.material_presented=not cancelled and not unseen and pending.get("material_started",false)
  if pending.get("action",{}).get("executor","")=="classroom_event":
   pending.action.activity_presented=bool(visual_receipt.get("presented",false))
   pending.action.practice_outcome={"attempts":visual_receipt.get("attempts",0),"correct":visual_receipt.get("correct",0),"declined":visual_receipt.get("declined",0)}
  var before_count: int=state.get("lecture_taught_facts",{}).size()
  var completed:=ClassLessonPlan.finish_delivery(state,serial,cancelled or unseen)
  var after_count: int=state.get("lecture_taught_facts",{}).size()
  if completed and after_count>before_count:
   var delivered_line:=str(pending.get("line",""))
   LectureRuntime.metric(state,"delivered_instruction_words",float(delivered_line.split(" ",false).size()))
  _debug_event(room,"speech_delivery_result",{"request_id":pending.get("key",""),"serial":serial,"completed":completed,"cancelled":cancelled,"unseen":unseen,"duration_ms":maxi(0,Time.get_ticks_msec()-int(pending.get("queued_at_ms",Time.get_ticks_msec()))),"coverage_before":before_count,"coverage_after":after_count,"delivery":delivery,"dialogue":pending.get("line",""),"action":pending.get("action",{})})
  if not completed:
   if (cancelled or unseen) and pending.get("action") is Dictionary:
    state.lecture_retry_action={"segment":int(pending.get("segment",-1)),"action":pending.action.duplicate(true)}
    state.lecture_retry_line=str(pending.action.get("planned_narration",pending.get("line",""))) if visual_missing else str(pending.get("line",""))
   if (unseen and not cancelled) or visual_missing:
    state.lecture_delivery_attempts=int(state.get("lecture_delivery_attempts",0))+1
    state.lecture_delivery_retry_at=Time.get_ticks_msec()+mini(6000,int(state.lecture_delivery_attempts)*1500)
    LectureRuntime.metric(state,"unseen_presentations")
    if int(state.lecture_delivery_attempts)>=3:
     state.lecture_delivery_failed=true;state.preparation_failed=true
     state.ai_status="The planned whiteboard action could not be completed. Retry preparation." if visual_missing else "The narration could not be presented. Enable lecture audio or subtitles, then retry preparation."
     var failed_plan: Dictionary=state.get("lecture_segment_plans",{}).get(str(pending.get("segment",-1)),{})
     var failed_cursor:=int(failed_plan.get("cursor",-1))
     if failed_cursor>=0 and failed_cursor<failed_plan.get("minisegments",[]).size():
      var failed_item: Dictionary=failed_plan.minisegments[failed_cursor]
      if failed_item.id==pending.get("action",{}).get("minisegment_id",""):
       failed_item.status="failed";failed_item.failure_reason="Required board action failed after three attempts." if visual_missing else "No observed narration presentation after three attempts."
     _publish_lecture_display(room,state)
   if str(ai_stage.get(room,""))==str(pending.get("key","")):ai_stage.erase(room)
   state.erase("lecture_check_prompt")
   return true
  for field in ["lecture_delivery_attempts","lecture_delivery_retry_at","lecture_retry_line"]:state.erase(field)
  LectureRuntime.metric(state,"audio_presentations" if delivery.get("audio",false) else "caption_presentations" if delivery.get("caption",false) else "virtual_audio_presentations")
  if str(pending.get("action",{}).get("executor",pending.get("action",{}).get("type",""))) in ["check","prediction","directed_question"]:
   state.lecture_answer_until=0
   state.lecture_check_prompt={"segment":int(pending.segment),"line":str(pending.get("line","")).left(480),"objective_ids":pending.action.get("objective_ids",[]),"objective_check":pending.action.get("objective_followup","")=="check" or pending.action.get("segment_plan",false),"segment_plan":pending.action.get("segment_plan",false),"concept_ids":pending.action.get("concept_ids",[]),"material":str(pending.action.get("fact","")).left(3000)}
  else:state.erase("lecture_check_prompt")
  state.erase("lecture_retry_action")
  LectureRuntime.delivered(state,Time.get_ticks_msec())
  if not pending.get("final_processing_started",false):LectureRuntime.begin_processing(state,pending.action,Time.get_ticks_msec())
  var selected: Dictionary=pending.get("action",{}).get("selected_student",{})
  if selected.get("npc",false):_answer_directed_lecture_question(room,state,selected,str(pending.get("line","")))
  _publish_lecture_display(room,state)
 if LectureRuntime.processing(state,Time.get_ticks_msec()):return false
 if state.has("lecture_answer_until"):
  var now:=Time.get_ticks_msec()
  if int(state.lecture_answer_until)==0:
   state.lecture_answer_until=now+8000
   _publish_lecture_display(room,state)
  if now<int(state.lecture_answer_until):return false
  state.erase("lecture_answer_until")
  _publish_lecture_display(room,state)
 return true

func _publish_lecture_display(room: String,state: Dictionary) -> void:
 if is_instance_valid(conversation) and conversation_room==room and conversation_actions.has("retry_preparation"):
  conversation_actions.retry_preparation.visible=multiplayer.is_server() and conversation_student.is_empty() and bool(state.get("preparation_failed",false))
 if is_same(state,game.school.activity):game.school.broadcast()
 elif is_same(state,game.lecture_classes.classes.get(room)):game.lecture_classes._publish()

func _lecture_host_state(room: String) -> Dictionary:
 var state: Dictionary=game.lecture_classes.classes.get(room,{})
 if state.is_empty() and game.school.phase in ["travel","lesson"] and str(game.school.activity.get("room",{}).get("id",""))==room:return game.school.activity
 return state

func _lecture_participants(room: String,state: Dictionary) -> Array[Dictionary]:
 var people: Array[Dictionary]=[]
 var seen: Dictionary={}
 var members: Dictionary=game.school.class_students if is_same(state,game.school.activity) else state.get("students",{})
 for peer in game.session.roster:
  var identity:=str(game.school.identities.get(peer,""))
  if identity.is_empty() or seen.has(identity) or not members.has(identity) or members[identity].get("done",false) or not game.lecture_classes._inside(int(peer),room):continue
  var entry: Variant=game.session.roster[peer]
  var display:=str(entry.get("name","Student") if entry is Dictionary else entry)
  people.append({"identity":identity,"id":identity,"peer":int(peer),"name":display,"npc":false})
  seen[identity]=true
 var classroom: Dictionary=game.lecture_classes.activity_for_room(room)
 for member: Dictionary in classroom.get("classmates",{}).values():
  if not member.get("seated",false) or member.get("removed_from_class",false) or member.get("leaving_class",false) or member.get("profile",{}).is_empty():continue
  var actor:=str(member.profile.get("id",""))
  if not actor.is_empty() and not seen.has(actor):
   people.append({"identity":actor,"id":actor,"name":str(member.profile.get("name",member.get("name","Student"))),"npc":true})
   seen[actor]=true
 return people

func _select_lecture_student(room: String,state: Dictionary) -> Dictionary:
 var people:=_lecture_participants(room,state)
 if people.is_empty():return {}
 var called: Array=state.get_or_add("lecture_called_students",[])
 var candidates:=people.filter(func(person):return str(person.id) not in called)
 if candidates.is_empty():
  called.clear();candidates=people
 var rng:=RandomNumberGenerator.new()
 if state.has("_lecture_student_rng"):rng.state=int(state._lecture_student_rng)
 elif state.has("_lecture_rng_seed"):rng.seed=int(state._lecture_rng_seed)^room.hash()
 else:rng.randomize()
 var classroom: Dictionary=game.lecture_classes.activity_for_room(room)
 var teacher:=Characters.teacher(str(state.get("teacher",classroom.get("teacher",""))))
 var weights: Array[float]=[]
 var total:=0.
 for person: Dictionary in candidates:
  var weight:=_lecture_student_weight(person,state,classroom,teacher,people.size())
  weights.append(weight);total+=weight
 var roll:=rng.randf()*total
 var selected: Dictionary=candidates.back()
 for index in candidates.size():
  roll-=weights[index]
  if roll<=0.:selected=candidates[index];break
 state._lecture_student_rng=rng.state
 called.append(str(selected.id))
 var history: Dictionary=state.get_or_add("_lecture_student_history",{})
 var turn:=int(state.get("_lecture_student_turn",0))+1
 var record: Dictionary=history.get_or_add(str(selected.id),{"calls":0,"last":0})
 record.calls=mini(100000,int(record.calls)+1);record.last=turn
 state._lecture_student_turn=turn
 while history.size()>128:history.erase(history.keys()[0])
 return selected

func _lecture_student_weight(person: Dictionary,state: Dictionary,classroom: Dictionary,teacher: Dictionary,present_count: int) -> float:
 # Local attention only: existing no-repeat rounds protect every participant's
 # opportunity, and neither personality nor these weights change marks/ability.
 var identity:=str(person.id)
 var traits: Dictionary=teacher.get("traits",{})
 var patience:=clampf(float(traits.get("patience",.5)),0.,1.)
 var strictness:=clampf(float(traits.get("strictness",teacher.get("strictness",.5))),0.,1.)
 var sociability:=clampf(float(traits.get("sociability",.5)),0.,1.)
 var effort:=clampf(float(traits.get("teaching_effort",.5)),0.,1.)
 var record: Dictionary=state.get("_lecture_student_history",{}).get(identity,{})
 var weight:=1.+(.5+strictness)/(1.+maxi(0,int(record.get("calls",0))))
 if int(record.get("last",0))>0:
  weight*=1.+.5*clampf(float(int(state.get("_lecture_student_turn",0))-int(record.last))/maxi(1,present_count),0.,1.)
 var class_id:=str(classroom.get("id",state.get("id","")))
 var feedback:=_lecture_feedback_context(state,{"index":int(state.get("lecture_segment",0))},class_id)
 var understanding: Dictionary=feedback.get("understanding",{})
 if understanding.has(identity):weight*=.75
 var volunteer: bool=identity in classroom.get("hands",[]) or str(classroom.get("hand_identity",""))==identity
 var needs_help:=str(understanding.get(identity,""))=="clarify"
 var course:=str(state.get("course_id",state.get("course",classroom.get("course",""))))
 var patterns: Dictionary=brain.academic_patterns(identity,str(teacher.get("id","")))
 needs_help=needs_help or str(patterns.get("courses",{}).get(course,{}).get("trend",""))=="struggling"
 if person.get("npc",false):
  for member: Dictionary in classroom.get("classmates",{}).values():
   if str(member.get("profile",{}).get("id",""))!=identity:continue
   volunteer=volunteer or member.get("action","") in ["raising hand","asking for help"]
   needs_help=needs_help or member.get("action","")=="asking for help"
   var students: Node=game.lecture_classes.classroom_students
   if is_instance_valid(students):
    needs_help=needs_help or students.proficiency(identity,course,float(member.profile.get("knowledge",.5)))<.45
   break
 if volunteer:weight*=1.5+1.5*patience+.75*sociability
 if needs_help:weight*=1.25+1.5*patience+.75*effort
 return clampf(weight,.25,12.)

func _answer_directed_lecture_question(room: String,state: Dictionary,selected: Dictionary,prompt: String) -> void:
 var classroom: Dictionary=game.lecture_classes.activity_for_room(room)
 var actor:=str(selected.get("id",""))
 var member: Dictionary=classroom.get("classmates",{}).get(actor,{})
 if member.is_empty():
  for candidate: Dictionary in classroom.get("classmates",{}).values():
   if str(candidate.get("profile",{}).get("id",""))==actor:member=candidate;break
 if member.is_empty() or not state.get("ai_teaching",false):return
 var generation:=int(state.get("_lecture_generation",0))
 var class_id:=str(classroom.get("id",""))
 var guard:=func():return is_same(_lecture_host_state(room),state) and _ai_activity(room).get("phase","")=="lesson" and str(game.lecture_classes.activity_for_room(room).get("id",""))==class_id and int(state.get("_lecture_generation",0))==generation and not game.lecture_classes.lecture_paused(room)
 state.npc_voice_question=true;classroom.npc_voice_question=true
 var board: Dictionary=game.school.teaching_stage() if is_same(state,game.school.activity) else game.lecture_classes._stage(state)
 var response: Dictionary=await generate_character_exchange(member.profile,str(classroom.get("teacher","")),_ai_activity(room),prompt,{
  "defer_record":true,"teaching_step":board,"intention":"The instructor has called on you by name. Give your own brief attempt at this classroom question, consistent with your knowledge and confidence. You may admit uncertainty. Do not claim a grade or invent earlier events.","_valid":guard})
 if bool(guard.call()) and not response.get("cancelled",false) and not str(response.get("line","")).is_empty():
  member.action="answering the teacher";member.line=str(response.line);member.next=game.lecture_classes._now()+8.
  if response.has("prepared"):character_interaction.record(response,true)
  present_student_speech(room,class_id,actor,str(response.line),str(member.get("mood","steady")),{},1)
  var started:=Time.get_ticks_msec()
  while bool(guard.call()) and student_speech_pending(actor) and Time.get_ticks_msec()-started<90000:
   await get_tree().create_timer(.1).timeout
  if bool(guard.call()):
   var feedback: Dictionary=await generate_character_exchange(Characters.teacher(str(classroom.teacher)),actor,_ai_activity(room),str(response.line),{
    "official_communication":true,"teaching_step":board,"intention":"Give concise, accurate feedback in your own actual temperament and teaching effort on this student's attempt at your question: "+prompt+". Correct errors using only the supplied material.","_valid":guard})
   if bool(guard.call()) and not feedback.get("cancelled",false) and not str(feedback.get("line","")).is_empty():present_class_reaction(room,str(classroom.teacher),str(feedback.line),2)
 state.npc_voice_question=false;classroom.npc_voice_question=false
 state.erase("lecture_answer_until")
 _publish_lecture_display(room,state)

func retry_lecture_preparation(room: String,expected_class: String) -> bool:
 if not multiplayer.is_server() or str(_ai_activity(room).get("id",""))!=expected_class:return false
 var state:=_lecture_host_state(room)
 if state.is_empty() or not state.get("preparation_failed",false):return false
 for request_key in segment_plan_requests.keys():
  if str(request_key).begins_with(room+":"+expected_class+":"):segment_plan_requests.erase(request_key)
 var planner=preload("res://scripts/campus/academics/ai_assessment_plan.gd")
 if is_same(state,game.school.activity):planner.retry(game.school.formal_assessment_plan)
 else:planner.retry(state.get("assessment_plan_state",{}))
 LectureRuntime.retry_distribution(state)
 state.ai_status="Retrying unfinished class material…"
 if _ai_activity(room).get("phase","") in ["arrival","travel"]:
  state.erase("lecture_preparation");state.erase("lecture_preparation_ready");state.erase("lecture_preparation_failures");state.erase("lecture_recovery_policy")
  state.erase("preparation_failed")
 for field in ["lecture_delivery_failed","lecture_delivery_attempts","lecture_delivery_retry_at"]:state.erase(field)
 LectureRuntime.metric(state,"manual_preparation_retries")
 _publish_lecture_display(room,state)
 return true

# Speculate on only one reviewed, straightforward explanation. The exact
# performance key and unchanged plan are required before its audio is used.
# Keep the voice and emotion; only adjust the delivery of course content.
func _educational_voice_delivery(delivery: Dictionary) -> void:
 delivery.projection="lecture"
 delivery.instructions=str(delivery.get("instructions",""))+" Teach at a clear, unhurried pace of approximately 120 words per minute. Pause naturally between ideas. Speak every word and mathematical quantity exactly; never invent, omit, or paraphrase the supplied narration."
 delivery.speed=minf(float(delivery.get("speed",1.0)),.88)

func _prefetch_prepared_speech(room: String,state: Dictionary,board: Dictionary,teacher: String) -> void:
 if not _uses_class_voice() or not is_instance_valid(speech_synth) or not is_instance_valid(speech_player) or lesson_question_active(room) or game.lecture_classes.lecture_paused(room):return
 var plan:=SegmentPlan.current(state,board)
 if plan.is_empty():return
 var index:=int(plan.cursor)+1
 var items: Array=plan.minisegments
 if index>=items.size():return
 var item: Dictionary=items[index]
 if item.get("prepared_slide",{}).get("ok",false):
  if str(item.get("executor","")) in ["classroom_event","physical_demo","procedural_animation","directed_question"]:return
 elif str(item.get("executor","")) not in ["explain","analogy","comparison","misconception","personal_story"] or not str(item.get("board_text","")).is_empty() or not str(item.get("diagram","")).is_empty() or item.has("visual_action"):return
 var line:=CharacterSpeech.complete(SpeechMath.display(str(item.narration)))
 if line.is_empty():return
 var speech_options:=LectureRuntime.presentation_speech_options(item.get("prepared_slide",{}),line)
 var parts: Array=speech_options.get("presentation_parts",CharacterSpeech.presentation_parts(line))
 if speech_options.get("continuous_narration",false):
  var utterances:=preload("res://scripts/campus/academics/animation_narration.gd").plan(parts,speech_options.part_pause_ms,line)
  parts=utterances.map(func(value):return value.text)
 if parts.is_empty():return
 var class_id:=str(_ai_activity(room).get("id",""))
 var instance:=int(plan.get("instance",0))
 var revision:=int(plan.get("revision",0))
 var segment:=int(board.get("index",0))
 var owner:="lecture:%s:%d:%d:%s"%[class_id,segment,instance,str(item.id)]
 var previous: Dictionary=state.get("lecture_audio_prefetch",{})
 if previous.get("owner","")==owner:return
 if not previous.is_empty():speech_synth.discard_prefetch(str(previous.get("owner","")))
 state.erase("lecture_audio_prefetch")
 var emotion:=character_mind.context(Characters.teacher(teacher),Time.get_ticks_msec())
 var delivery:=Characters.speech(Characters.teacher(teacher),_speech_model(),2,str(emotion.emotion),emotion.emotions)
 if not delivery.get("ok",false):return
 _educational_voice_delivery(delivery)
 delivery.merge(speech_options,true)
 var key:=_provider_speech_key(teacher,line,delivery)
 if SpeechPlayer.stream_matches_parts(speech_player.stream_for(key),speech_options.get("presentation_parts",[]),line):return
 var narration:=str(item.narration)
 var guard:=func():
  if not is_inside_tree() or not is_instance_valid(game) or not is_same(_lecture_host_state(room),state) or _ai_activity(room).get("id","")!=class_id or _ai_activity(room).get("phase","")!="lesson" or int(state.get("lecture_segment",0))!=segment or lesson_question_active(room) or game.lecture_classes.lecture_paused(room):return false
  var live:=SegmentPlan.current(state,board)
  var live_items: Array=live.get("minisegments",[])
  return int(live.get("instance",-1))==instance and int(live.get("revision",-1))==revision and int(live.get("cursor",-1)) in [index-1,index] and index<live_items.size() and str(live_items[index].get("narration",""))==narration
 state.lecture_audio_prefetch={"owner":owner,"key":key,"index":index,"instance":instance,"segment":segment}
 speech_synth.prefetch_sentence(owner,0,parts[0],delivery,guard)
 LectureRuntime.metric(state,"audio_prefetch_requests")

func _prefetch_lesson_content(room: String,state: Dictionary,board: Dictionary,_action: Dictionary,teacher: String) -> void:
 # Only the current session's prepared narration is eligible for speculation.
 # New lectures never read or write the old disk explanation cache.
 if SegmentPlan.enabled(board):_prefetch_prepared_speech(room,state,board,teacher)

func _sync_board_interruptions() -> void:
 for room in LECTURE_ROOMS+["ac_lab","dc_lab"]:
  var state: Dictionary=game.lecture_classes.classes.get(room,{})
  if state.is_empty() and game.school.phase=="lesson" and str(game.school.activity.get("room",{}).get("id",""))==room:
   state=game.school.activity
  if state.is_empty() or (not state.has("lecture_board_note") and not state.has("lecture_presentation_slide")):continue
  var question_active:=lesson_question_active(room) and not _question_visual_drawing(room)
  if question_active and state.has("lecture_slide_inspection"):state.lecture_slide_inspection.sample_ms=Time.get_ticks_msec()
  if LessonBoardState.set_pause(state,"question",question_active,Time.get_unix_time_from_system()):
   _debug_event(room,"board_interruption",{"paused":question_active,"remaining":LessonBoardState.remaining(state.get("lecture_board_note",{}),Time.get_unix_time_from_system())})
   _publish_lecture_display(room,state)

@rpc("authority","call_remote","reliable")
func _erase_board_pose(room: String,id: String,point: Vector3) -> void:
 var model:=_model_for_room(room,id)
 if not is_instance_valid(model):return
 _set_attention(room,id,point)
 _character_gesture(room,model,"steady",false,"erase_board",point)
 reaction_pose[room].until=Time.get_ticks_msec()+1250

func formal_lesson_ready() -> bool:
 var school: Node=game.school
 var state: Dictionary=school.activity
 if school.phase!="lesson":return true
 if not ClassLessonPlan.coverage_driven(state,school.presentation) and not state.get("ai_teaching",false):return true
 var room:=str(state.get("room",{}).get("id",""))
 if game.lecture_classes.lecture_paused(room):return false
 if not _curriculum_ready(room,state,school.presentation,true):return false
 var now:=Time.get_ticks_msec()
 var previous:=int(state.get("question_pause_sample",now))
 state.question_pause_sample=now
 if lesson_question_active(room):
  state.question_pause_ms=int(state.get("question_pause_ms",0))+clampi(now-previous,0,500)
  lecture_segment_idle(room,state)
  return false
 var activity:=_formal_activity(room)
 var board: Dictionary=school.teaching_stage()
 var panel: Node=game.lecture_classes.classroom_events
 if is_instance_valid(panel) and is_instance_valid(panel.service):panel.service.prefetch_content(school.classroom_event_activity(room),game.lecture_classes._now())
 if (state.get("kind","")!="lecture" and not ClassLessonPlan.coverage_driven(state,school.presentation)) or lecture_segment_idle(room,state) or state.get("ai_waiting",false):
  _queue_ai_lesson(room,activity,state,board,true)
 if ClassLessonPlan.coverage_driven(state,school.presentation):
  if not lecture_segment_idle(room,state):return false
  var events: Node=game.lecture_classes.classroom_events
  if is_instance_valid(events) and int(state.get("lecture_completed_segment",-1))==int(board.get("index",0)):
   var formal_event: Dictionary=school.classroom_event_activity(room)
   if not formal_event.is_empty():
    var now_in_class: float=game.lecture_classes._now()
    var holding: bool=events.teaching_boundary(room,formal_event,now_in_class)
    var on_break: bool=events.teaching_break_remaining(str(formal_event.id),now_in_class)>0.
    if on_break!=bool(state.get("lecture_break",false)):
     state.lecture_break=on_break
     school.broadcast()
    if holding:return false
  return true
 return not state.get("ai_waiting",false)

func _curriculum_ready(room: String,state: Dictionary,presentation: Dictionary,_formal: bool) -> bool:
 if not ClassLessonPlan.coverage_driven(state,presentation) or state.has("lecture_curriculum"):return true
 var source:=ClassLessonPlan.prepare_curriculum(presentation,state)
 var accepted:=ClassLessonPlan.apply_predefined_curriculum(presentation,state) if source.get("predefined_curriculum",false) else ClassLessonPlan.apply_local_curriculum(presentation)
 if not accepted:
  state.curriculum_error=str(presentation.get("curriculum_error","Invalid local course material"))
  state.ai_status="Course material needs correction: "+str(state.curriculum_error)
  state.preparation_failed=true
  return false
 state.lecture_curriculum=str(presentation.curriculum_provenance)
 state.erase("curriculum_error");state.erase("preparation_failed");state.erase("ai_status")
 state.ai_waiting=false
 _debug_event(room,"predefined_curriculum_loaded",{"source_version":source.get("source_version",""),"segment_count":presentation.stages.size(),"concept_count":source.get("facts",[]).size()})
 _publish_lecture_display(room,state)
 return true

## Called during the existing arrival countdown, not on first delivery.
## Keep at most two segment planners active per class. At the bounded deadline
## invalidate outstanding requests and expose explicit recovery, retaining validated material.
func prepare_lecture(room: String,state: Dictionary,presentation: Dictionary,formal: bool) -> bool:
 if not ClassLessonPlan.coverage_driven(state,presentation) or state.get("kind","")!="lecture":return true
 if not _curriculum_ready(room,state,presentation,formal):return false
 SegmentPlan.Generation.ensure_session(state,str(_ai_activity(room).get("id",""))+":"+str(state.get("_lecture_generation",0)),str(presentation.get("curriculum_source",{}).get("source_version","")))
 SegmentPlan.Generation.animation_length(state,game.host_openai.get("animation_length_mode") if is_instance_valid(game.host_openai) else "brief")
 if state.get("lecture_preparation_ready",false):return true
 if state.get("preparation_failed",false):return false
 var stages: Array=presentation.get("stages",[])
 if not stages.any(func(stage):return SegmentPlan.enabled(stage)):return true
 var now:=Time.get_ticks_msec()
 var progress: Dictionary=state.get_or_add("lecture_preparation",{"started_ms":now,"deadline_ms":now+clampi(stages.size()*60000,180000,600000),"total":stages.size(),"ready":0,"pending":0,"session_id":state.presentation_session_id})
 if now<int(progress.get("next_tick_ms",0)):return false
 progress.next_tick_ms=now+200
 var class_id:=str(_ai_activity(room).get("id",""))
 var prefix:=room+":"+class_id+":"
 var expired: bool=now>=int(progress.deadline_ms)
 if expired:
  for request_key in segment_plan_requests.keys():
   if str(request_key).begins_with(prefix):segment_plan_requests.erase(request_key)
 var ready:=SegmentPlan.prepared_count(presentation,state)
 progress.origins=SegmentPlan.prepared_origins(presentation,state)
 if ready==stages.size():
  state.lecture_preparation_ready=true
  progress.ready=ready;progress.pending=0;progress.finished_ms=now
  state.lecture_plan_status="ready"
  state.erase("ai_status");state.ai_waiting=false
  _debug_event(room,"lecture_preparation_complete",progress)
  _publish_lecture_display(room,state)
  return true
 if expired:
  # The class-wide deadline bounds paid generation, not delivery of trusted
  # material. Recover one unfinished segment per preparation tick, retaining
  # the exact session and all already prepared plans.
  progress.pending=0
  state.lecture_plan_status="source_recovery"
  state.ai_waiting=true
  state.ai_status="Finishing verified course material: %d / %d segments."%[ready,stages.size()]
  for index in stages.size():
   var board:=SegmentPlan.preparation_stage(presentation,index)
   if not SegmentPlan.enabled(board):continue
   board.generated_presentation=true;board.presentation_session_id=state.presentation_session_id
   board.animation_length_mode=SegmentPlan.Generation.animation_length(state)
   if SegmentPlan.prepared_for_session(SegmentPlan.current(state,board),board,str(board.source_fingerprint),str(board.presentation_session_id)):continue
   var planning:=SegmentPlan.preparation_context(presentation,index)
   planning.lecture_presentation_drafts=state.get_or_add("lecture_presentation_drafts",{})
   var person:=Characters.teacher(str(_ai_activity(room).get("teacher","")))
   var recovered:=SegmentPlan.recover_from_source(board,planning,person,"neutral",{"ok":false,"error":"Preclass generation time budget reached."},func():return is_same(_lecture_host_state(room),state))
   if recovered.get("ok",false):
    recovered.plan.prepared_before_class=true
    SegmentPlan.install(state,board,recovered.plan)
    if recovered.plan.get("presentation_ready",false):
     state.get_or_add("lecture_preparation_failures",{}).erase(str(index))
     _record_source_recovery(room,state,board,recovered.plan)
     progress.ready=SegmentPlan.prepared_count(presentation,state)
     _publish_lecture_display(room,state)
     return false
   progress.ready=ready
   state.preparation_failed=true;state.ai_waiting=false
   state.lecture_plan_status="source_recovery_failed"
   state.ai_status="The verified course reference could not be prepared. Open F8 for the exact problem."
   _debug_event(room,"lecture_preparation_failed",{"reason":"source_recovery","segment":index,"errors":recovered.get("errors",[]),"ready":ready,"total":stages.size(),"session_id":state.presentation_session_id})
   _publish_lecture_display(room,state)
   return false
  return false
 # Give the actual instructor and room geometry a chance to spawn before
 # deciding whether board methods are available.
 var teacher_model:=_moving_teacher(room)
 if not is_instance_valid(teacher_model) and now-int(progress.started_ms)<10000:return false
 var active: Array[int]=[]
 for request_key in segment_plan_requests:
  if str(request_key).begins_with(prefix):active.append(int(segment_plan_requests[request_key].get("segment",-1)))
 var failed: Dictionary=state.get_or_add("lecture_preparation_failures",{})
 # Independent preparation may continue past a rejected composition. All
 # lessons still have to be ready before the actual class begins.
 for index in SegmentPlan.preparation_candidates(presentation,state,active):
  if state.get("preparation_failed",false) or SegmentPlan.preparation_provider_blocked(failed):break
  var board:=SegmentPlan.preparation_stage(presentation,index)
  var display_available:=is_instance_valid(_lecture_stroke_board(room))
  board.has_board=display_available and is_instance_valid(teacher_model)
  var members: Dictionary=game.school.class_students if formal else state.get("students",{})
  var classroom: Dictionary=game.lecture_classes.activity_for_room(room)
  board.participant_count=maxi(1,members.size()+classroom.get("classmates",{}).size())
  board.course_id=str(state.get("course_id",state.get("course","")))
  board.difficulty=int(state.get("difficulty",0))
  var events: Node=game.lecture_classes.classroom_events
  board.classroom_events_available=is_instance_valid(events) and events.enabled
  board.physical_demo_available=is_instance_valid(events) and events.supported_minisegment_demo(game.school.classroom_event_activity(room) if formal else state,board)
  board.procedural_animation_available=bool(state.get("ai_teaching",false)) and display_available and is_instance_valid(game.host_openai) and game.host_openai.ready_for_class()
  # Two segments can prepare concurrently. Allocate a bounded share of
  # remaining time so one stubborn early segment cannot monopolize the
  # whole preparation deadline. Later segments still get real AI attempts.
  var remaining_ms: int=maxi(0,int(progress.deadline_ms)-now)
  var unfinished: int=maxi(1,stages.size()-ready)
  var share_ms: int=clampi(roundi(float(remaining_ms)*2./float(unfinished)),45000,180000)
  board.generation_deadline_ms=mini(int(progress.deadline_ms),now+share_ms)
  var preview:=SegmentPlan.preparation_context(presentation,index)
  _segment_plan_ready(room,state,board,formal,preview,true)
 progress.ready=SegmentPlan.prepared_count(presentation,state)
 progress.origins=SegmentPlan.prepared_origins(presentation,state)
 active.clear()
 for request_key in segment_plan_requests:
  if str(request_key).begins_with(prefix):active.append(int(segment_plan_requests[request_key].get("segment",-1)))
 progress.pending=active.size();progress.failed=failed.size()
 var blocked:=SegmentPlan.preparation_provider_blocked(failed)
 var exhausted:=active.is_empty() and not failed.is_empty() and SegmentPlan.preparation_candidates(presentation,state,active).is_empty()
 var status:=""
 if exhausted:
  state.preparation_failed=true;state.ai_waiting=false
  state.lecture_plan_status="presentation_repair_required"
  status="Preparation failed: %d/%d ready, %d failed. Open F8 to retry unfinished material or cancel."%[int(progress.ready),int(progress.total),failed.size()]
 elif blocked:
  state.lecture_plan_status="preparation_draining";state.ai_waiting=not active.is_empty()
  status="Provider unavailable: %d/%d ready; finishing %d active request(s)."%[int(progress.ready),int(progress.total),active.size()]
 else:
  state.lecture_plan_status="generating"
  status="Preparing lecture: %d / %d segments (%d in progress)"%[int(progress.ready),int(progress.total),active.size()]
  if not failed.is_empty():status+=" · %d need repair; preparing remaining segments"%failed.size()
  else:status+=" · fresh diagrams, narration and animation"
 if str(state.get("ai_status",""))!=status:
  state.ai_status=status
  _publish_lecture_display(room,state)
 return false

func _record_source_recovery(room: String,state: Dictionary,board: Dictionary,plan: Dictionary) -> void:
 var ids: Array=plan.get("validation",{}).get("source_recovered_ids",[])
 if ids.is_empty():return
 var summary: Dictionary=state.get_or_add("lecture_recovery_summary",{})
 summary[str(board.get("index",0))]={"recovered_ids":ids.duplicate(),"reason":plan.get("recovery_reason",""),"errors":plan.get("recovery_errors",[]),"reviewed_ai_ids":plan.get("validation",{}).get("reviewed_ai_ids",[])}
 LectureRuntime.metric(state,"source_recovered_facts",float(ids.size()))
 _debug_event(room,"segment_source_recovered",summary[str(board.get("index",0))].merged({"segment":int(board.get("index",0)),"session_id":board.get("presentation_session_id","")}))

func _segment_plan_ready(room: String,state: Dictionary,board: Dictionary,formal: bool,preview: Dictionary={},preclass: bool=false) -> bool:
 if not SegmentPlan.enabled(board):return true
 board.generated_presentation=true
 board.presentation_session_id=str(state.get("presentation_session_id",""))
 board.animation_length_mode=SegmentPlan.Generation.animation_length(state,game.host_openai.get("animation_length_mode") if is_instance_valid(game.host_openai) else "brief")
 var plan:=SegmentPlan.current(state,board)
 if not plan.is_empty():
  if SegmentPlan.prepared_for_session(plan,board,str(board.get("source_fingerprint","")),str(board.presentation_session_id)):return true
  # A source revision invalidates only this segment's stale preparation. Do
  # not spin forever on a cached plan that can never pass the current guard.
  state.lecture_segment_plans.erase(SegmentPlan.key(board))
  state.erase("lecture_retry_action");state.erase("lecture_retry_line")
  _debug_event(room,"stale_segment_plan_discarded",{"segment_id":plan.get("segment_id",""),"source_version":plan.get("source_version","")})
 var activity:=_ai_activity(room)
 var request_key:="%s:%s:%d"%[room,str(activity.get("id","")),int(board.get("index",0))]
 if segment_plan_requests.has(request_key):return false
 var person:=Characters.teacher(str(activity.get("teacher","")))
 var request:={"state":state,"segment":int(board.get("index",0)),"generation":int(state.get("_lecture_generation",0)),"started_ms":Time.get_ticks_msec(),"preclass":preclass,"preview":preview}
 segment_plan_requests[request_key]=request
 state.lecture_plan_status="generating"
 if not preclass:
  state.ai_status="Preparing the lesson for "+str(board.get("title","this segment"))+"…"
  _publish_lecture_display(room,state)
 _generate_segment_plan(room,state,board,person,formal,request_key,request)
 return false

func _generate_segment_plan(room: String,state: Dictionary,board: Dictionary,person: Dictionary,formal: bool,request_key: String,request: Dictionary) -> void:
 board=board.duplicate(true)
 var presentation: Dictionary=game.school.presentation if formal else state.get("teaching",{})
 var preclass: bool=request.get("preclass",false)
 var planning_state: Dictionary=request.preview if preclass else state
 planning_state.lecture_presentation_drafts=state.get_or_add("lecture_presentation_drafts",{})
 var guard:=func():return is_inside_tree() and is_instance_valid(game) and is_same(segment_plan_requests.get(request_key,{}),request) and is_same(_lecture_host_state(room),state) and (_ai_activity(room).get("phase","") in ["arrival","travel"] if preclass else (_ai_activity(room).get("phase","")=="lesson" and int(state.get("lecture_segment",0))==int(request.segment))) and int(state.get("_lecture_generation",0))==int(request.generation) and presentation.get("curriculum_source",{}).get("source_version","")==board.get("source_fingerprint","") and board.get("presentation_session_id","")==state.get("presentation_session_id","")
 var client: Node=game.host_openai
 var result: Dictionary={"ok":false,"error":"Classroom AI must be connected to prepare a fresh visual lecture.","errors":["No presentation provider is available."],"recovery":"connect_provider_and_retry"}
 var use_ai: bool=state.get("ai_teaching",false) and is_instance_valid(client) and client.ready_for_class() and client.has_method("respond_lecture_content")
 var mood:=str(character_mind.context(person,Time.get_ticks_msec()).get("emotion","neutral"))
 if use_ai:
  _debug_event(room,"segment_plan_request",{"segment":int(request.segment),"request_id":request_key,"session_id":board.presentation_session_id,"segment_id":board.get("id",""),"mode":"fresh_ai_composition"})
  result=await SegmentPlan.generate_resilient(client,board,planning_state,person,mood,guard,state.get_or_add("lecture_recovery_policy",{}))
 else:
  result=SegmentPlan.recover_from_source(board,planning_state,person,mood,result,guard)
 # Completed provider requests can incur usage even when a preparation
 # deadline cancels their owner. Retain their evidence in the original
 # session, without attaching it to a different class that has replaced it.
 if state.get("presentation_session_id","")==board.presentation_session_id:
  for record: Dictionary in result.get("generation_requests",[]):
   LectureRuntime.metric(state,"segment_plan_requests")
   state.get_or_add("presentation_generation",{}).get_or_add("requests",[]).append(record)
   if is_same(_lecture_host_state(room),state):_debug_event(room,"presentation_generation_request",record.merged({"segment":int(request.segment),"session_id":board.presentation_session_id}))
 if not guard.call():
  if is_same(segment_plan_requests.get(request_key,{}),request):segment_plan_requests.erase(request_key)
  return
 if result.get("ok",false):
  result.plan.generation_ms=Time.get_ticks_msec()-int(request.started_ms)
  result.plan.request_id=request_key
  result.plan.prepared_before_class=preclass
  SegmentPlan.install(state,board,result.plan)
  if not result.plan.get("presentation_ready",false):
   # The final compilation/admission boundary also gets deterministic
   # recovery. Preserve reviewed entries that recompile successfully.
   var install_failure: Dictionary={"ok":false,"error":"The generated presentation failed its final layout validation.","errors":result.plan.get("presentation_errors",[]),"reviewed_plan":result.plan}
   var replacement: Dictionary=SegmentPlan.recover_from_source(board,planning_state,person,mood,install_failure,guard)
   if replacement.get("ok",false):
    replacement.plan.generation_ms=Time.get_ticks_msec()-int(request.started_ms)
    replacement.plan.request_id=request_key
    replacement.plan.prepared_before_class=preclass
    SegmentPlan.install(state,board,replacement.plan)
    result=replacement
  if result.plan.get("presentation_ready",false):
   if not preclass:state.erase("ai_status");state.erase("preparation_failed")
   _record_source_recovery(room,state,board,result.plan)
   _debug_event(room,"segment_plan_ready",{"request_id":request_key,"session_id":board.presentation_session_id,"segment":int(request.segment),"prepared_before_class":preclass,"origin":result.plan.origin,"minisegment_count":result.plan.minisegments.size(),"generation_ms":result.plan.generation_ms,"validation":result.plan.validation})
  else:
   result={"ok":false,"error":"The generated presentation failed its final layout validation.","errors":result.plan.get("presentation_errors",[])}
 if not result.get("ok",false):
  var failure:={"segment":int(request.segment),"title":board.get("title",""),"errors":result.get("errors",[]),"recovery":result.get("recovery","retry_failed_portion"),"provider_unavailable":result.get("provider_unavailable",false)}
  state.get_or_add("presentation_generation",{}).failure=failure
  if preclass:
   # Keep this failure terminal for its segment until explicit retry.
   # Only a provider failure stops scheduling unrelated segments.
   state.get_or_add("lecture_preparation_failures",{})[str(request.segment)]=failure
   state.lecture_plan_status="preparation_draining" if SegmentPlan.preparation_provider_blocked(state.lecture_preparation_failures) else "generating"
  else:
   state.lecture_plan_status="presentation_repair_required"
   state.preparation_failed=true;state.ai_waiting=false
   state.ai_status=str(result.get("error","The visual lesson could not be prepared."))+" Open F8 to retry preparation."
  _debug_event(room,"segment_plan_failed",{"segment":int(request.segment),"request_id":request_key,"session_id":board.presentation_session_id,"errors":result.get("errors",[]),"recovery":result.get("recovery","retry_failed_portion"),"fallback_used":false})
 segment_plan_requests.erase(request_key)
 _publish_lecture_display(room,state)

const ClassDebugLog=preload("res://scripts/campus/academics/classroom_debug_log.gd")

func _debug_event(room: String,kind: String,data: Dictionary) -> void:
 # Delivery callbacks can finish while a classroom is being detached. The
 # optional diagnostic history must not require a vanished scene authority.
 if not is_inside_tree() or not is_instance_valid(game):return
 if not multiplayer.is_server():return
 var activity:=_ai_activity(room)
 if activity.get("phase","") not in ["lesson","assignment","arrival","travel"]:return
 var entry:=data.duplicate()
 var lesson:=_lecture_host_state(room)
 if not entry.has("segment"):entry.segment=int(lesson.get("lecture_segment",0))
 entry.minisegment=str(lesson.get("lecture_current_minisegment",""))
 entry.teacher=str(activity.get("teacher",""))
 entry.room=room
 ClassDebugLog.record(str(activity.get("id","")),kind,entry)

func _lecture_feedback_context(state: Dictionary,board: Dictionary,class_id: String) -> Dictionary:
 var feedback: Dictionary=lesson_feedback.get(class_id,{})
 if feedback.has("question_serial") and (int(feedback.question_serial)!=int(state.get("lecture_action_serial",0)) or int(feedback.get("segment",-1))!=int(board.get("index",0))):return {}
 return feedback

func _queue_ai_lesson(room: String,activity: Dictionary,state: Dictionary,board: Dictionary,formal: bool) -> void:
 if state.has("lecture_slide_inspection"):
  _advance_automatic_slide(room,activity,state,board,formal)
  return
 if get_tree().paused or game.lecture_classes.lecture_paused(room):return
 if state.get("lecture_delivery_failed",false) or Time.get_ticks_msec()<int(state.get("lecture_delivery_retry_at",0)):return
 if int(state.get("lecture_completed_segment",-1))==int(board.get("index",0)):return
 var step: Dictionary=board.get("teaching_step",{})
 if state.has("lecture_requested_clarification"):
  var inserted:=SegmentPlan.insert_clarification(state,board,state.lecture_requested_clarification,"Student requested clarification during the understanding check.")
  if not inserted:
   var existing_plan:=SegmentPlan.current(state,board)
   if not existing_plan.is_empty() and int(existing_plan.cursor)>=existing_plan.minisegments.size():
    existing_plan.completed=true;state.lecture_completed_segment=int(board.get("index",0))
  state.erase("lecture_requested_clarification")
 var feedback:=_lecture_feedback_context(state,board,str(activity.get("id","")))
 var signals: Array=feedback.get("understanding",{}).values()
 board["ready_students"]=signals.count("ready")
 board["clarification_requests"]=signals.count("clarify")
 board["clarification_prompt"]=str(feedback.get("prompt","")) if signals.has("clarify") else ""
 board["participant_count"]=_lecture_participants(room,state).size()
 var display_available:=is_instance_valid(_lecture_stroke_board(room))
 # Both classroom types have physical whiteboards; route validation still
 # decides whether a particular writing location is reachable.
 board["has_board"]=display_available and is_instance_valid(_moving_teacher(room))
 board["course_id"]=str(activity.get("course",state.get("course_id","")))
 board["difficulty"]=int(state.get("difficulty",0))
 var events: Node=game.lecture_classes.classroom_events
 board["classroom_events_available"]=is_instance_valid(events) and events.enabled
 board["physical_demo_available"]=is_instance_valid(events) and events.supported_minisegment_demo(game.school.classroom_event_activity(room) if formal else state,board)
 board["procedural_animation_available"]=bool(state.get("ai_teaching",false)) and display_available and is_instance_valid(game.host_openai) and game.host_openai.ready_for_class()
 if not _segment_plan_ready(room,state,board,formal):return
 if not _prepared_canvas_ready(room,state,board,activity,formal):return
 var key:=str(activity.get("id",""))+":"+str(step.get("index",board.get("index",0)))
 if board.has("required_fact_ids") and int(state.get("lecture_action_segment",-1))==int(board.get("index",0)):
  key+=":"+str(state.get("lecture_covered_facts",0))+":"+str(state.get("lecture_action_serial",0))
 if step.get("key","")=="check" and feedback.get("revisit",false):key+=":clarify"
 if str(ai_stage.get(room,""))==key:return
 state.ai_waiting=true
 state.ai_wait_key=key
 var client: Node=game.host_openai
 var waiting_since: int=state.get_or_add("ai_wait_started",Time.get_ticks_msec())
 # Offline and busy-provider recovery still pass through the same personality,
 # emotion and memory path. Wait briefly for an already-running host request.
 if lesson_question_active(room):return
 if not SegmentPlan.enabled(board) and is_instance_valid(client) and client.ready_for_class() and client.busy and Time.get_ticks_msec()-waiting_since<=1500:return
 ai_stage[room]=key
 state.ai_status="Waiting for the instructor…"
 _generate_ai_lesson(room,activity,state,key,board,formal)

# Prepared segments have independent board previews. Retire the old ink
# before executing commands addressed to the next segment's canvas.
func _prepared_canvas_ready(room: String,state: Dictionary,board: Dictionary,activity: Dictionary,formal: bool) -> bool:
 var plan:=SegmentPlan.current(state,board)
 var cursor:=int(plan.get("cursor",-1))
 var items: Array=plan.get("minisegments",[])
 if cursor>=0 and cursor<items.size() and items[cursor].get("prepared_slide",{}).get("ok",false):return true
 if not plan.get("prepared_before_class",false):return true
 var index:=int(board.get("index",0))
 if int(state.get("lecture_canvas_segment",-1))==index:return true
 if LessonBoardState.settled_objects(state.get("lecture_board_note",{})).is_empty():
  state.lecture_canvas_segment=index
  return true
 if state.get("lecture_canvas_reset_pending",false):return false
 state.lecture_canvas_reset_pending=true
 var key:="canvas:%s:%d"%[str(activity.get("id","")),index]
 ai_stage[room]=key;state.ai_wait_key=key;state.ai_waiting=true
 _reset_prepared_canvas(room,state,str(activity.get("teacher","")),key,index,formal)
 return false

func _reset_prepared_canvas(room: String,state: Dictionary,id: String,key: String,index: int,formal: bool) -> void:
 var point:=await _write_lesson_note(room,id,key,state,index,{"type":"erase_board","erase_all":true},formal)
 if not is_same(_lecture_host_state(room),state) or str(ai_stage.get(room,""))!=key:return
 state.erase("lecture_canvas_reset_pending")
 if not point.is_finite():
  # A blocked walking route must not poison every later board command.
  # Record the recovery explicitly instead of claiming a physical erasure.
  state.lecture_board_note={"id":key,"segment":index,"objects":[],"target_ids":[],"duration":0.,"finish_at":Time.get_unix_time_from_system()}
  _debug_event(room,"canvas_reset_recovery",{"segment":index,"reason":"erase_route_unavailable"})
  _publish_lecture_display(room,state)
 state.lecture_canvas_segment=index
 _release_lesson_wait(room,state,key,true)

func _release_lesson_wait(room: String,state: Dictionary,key: String,retry := false) -> void:
 # A stale callback may release its own wait, never a newer stage's request.
 if str(state.get("ai_wait_key",""))!=key:return
 state.erase("ai_wait_started");state.erase("ai_wait_key")
 state.ai_waiting=false;state.ai_status=""
 if retry and str(ai_stage.get(room,""))==key:ai_stage.erase(room)

func _generate_ai_lesson(room: String,activity: Dictionary,state: Dictionary,key: String,board: Dictionary,formal: bool) -> void:
 var id:=str(activity.get("teacher",""))
 var class_id:=str(activity.get("id",""))
 var person:=Characters.teacher(id)
 var step: Dictionary=board.get("teaching_step",{})
 var focus:=str(step.get("prompt","Explain the current board in one concrete example."))
 if int(board.get("clarification_requests",0))>0 and (step.get("key","")=="check" or not str(board.get("clarification_prompt","")).is_empty()):
  focus="Explain the same idea another way without introducing a new concept. Ask students to confirm when ready."
  if not str(board.get("clarification_prompt","")).is_empty():focus+=" Address the class's request to clarify your question: "+str(board.clarification_prompt)
 var plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
 var action: Dictionary={}
 var executor:=""
 var retry_line:=""
 if board.has("required_fact_ids"):
  var mood:=str(character_mind.context(person,Time.get_ticks_msec()).get("emotion","steady"))
  var retry: Dictionary=state.get("lecture_retry_action",{})
  if int(retry.get("segment",-1))==int(board.get("index",0)) and retry.get("action") is Dictionary:
   action=retry.action.duplicate(true)
   retry_line=str(state.get("lecture_retry_line",""))
  else:
   state.erase("lecture_retry_action")
   action=plan.next_action(board,state,person,mood)
  if action.is_empty():
   _release_lesson_wait(room,state,key,true)
   return
  executor=str(action.get("executor",action.get("type","")))
  _debug_event(room,"activity_selected",{"action":action,"selection":state.get("lecture_debug_selection",{})})
  board["current_action"]=action
  focus="Selected delivery action: "+plan.action_prompt(action)+" Required objective: "+str(board.get("learning_objective",board.get("title","")))+". Teaching effort %.2f, teaching competence %.2f, subject knowledge %.2f. Use those limitations; do not pretend to know a derivation or elaborate beyond the selected method. The verified course fact remains authoritative."%[float(action.get("teaching_effort",.5)),float(action.get("teaching_competence",.5)),float(action.get("subject_knowledge",.5))]
  if action.get("objective_followup","")=="review":focus+=" The student requested clarification of this already taught objective. Explain it in a different way, without advancing or repeating the full lecture."
  if int(action.get("fact_span",1))>1:focus+=" Deliver every selected fact in order as one connected explanation. Start with what it means, then explain how and why the related ideas fit together, using only the trusted course material. Do not stop after the first definition."
  if action.has("supporting_visual"):focus+=" A trusted source illustration will be drawn while you teach. Explain the concept naturally; do not claim a specific board feature that is not in the source."
  if executor=="directed_question":
   action.selected_student=_select_lecture_student(room,state)
   if not action.selected_student.is_empty():focus+=" Address "+str(action.selected_student.name)+" by name. Ask one relevant question, then listen; do not supply the answer yourself."
  if not str(action.get("teaching_lens","")).is_empty():
   focus+=" Illustrate the same fact using this teaching lens: %s. Use a hypothetical application when course material supplies no example."%str(action.teaching_lens)
 var intention:="Teach the current point in your own teaching style. Official content must come from the supplied board; do not invent measurements, grade changes, or a different curriculum. "+focus
 if board.get("objective_curriculum",false):
  intention+=" Keep continuity with the previous completed objectives and the existing board. Teach the selected instructional packet in full, connecting its explanation, definitions, and relationships; avoid repeating introductions or asking unrelated questions. A short casual explanation is fine, but do not omit the underlying idea. Reading or practice alone does not complete an objective."
 if float(person.traits.teaching_effort)<.3:intention+=" Speak briefly and casually, not like an enthusiastic tutor. Use as many short natural sentences as necessary for the selected packet, without omitting required material. Do not repeatedly disclaim expertise. If you actually do not know something, consult the course notes or admit uncertainty naturally."
 var generation:=int(activity.get("_lecture_generation",0))
 var content_started:=Time.get_ticks_msec()
 var result: Dictionary={}
 if not retry_line.is_empty():
  result={"line":retry_line,"source":"presentation_retry"}
 elif action.get("segment_plan",false):
  result={"line":str(action.get("planned_narration","")),"source":"validated_segment_plan","plan":{"action":action.get("visual_action",{})}}
 elif str(action.get("type","")) in ["read_notes","consult_notes","independent_reading","independent_example"]:
  result={"line":ClassLessonPlan.local_delivery(action),"source":"trusted_local_delivery"}
 elif not state.get("ai_teaching",false):
  result={"line":"","source":"technical_unavailable","silent":false}
 else:
  LectureRuntime.metric(state,"content_requests")
  var visual_method:=executor in ["procedural_animation","draw_board"]
  if executor=="procedural_animation":intention+=" Create a relevant, non-looping educational animation with a finite duration. Use action op=create with scene."
  elif executor=="draw_board":intention+=" If useful, propose one validated board drawing using action op=board. Use the actual course facts; keep existing ink visible."
  result=await generate_character_exchange(person,"classroom:"+str(activity.get("course","")),activity,"",{"initiate":true,"official_communication":true,"defer_record":true,"intention":intention,"teaching_step":board,"wants_visual":visual_method,"current_display":Visuals.description(state),"_valid":func():return str(ai_stage.get(room,""))==key and not game.lecture_classes.lecture_paused(room)})
 LectureRuntime.metric(state,"content_latency_ms",Time.get_ticks_msec()-content_started)
 while is_inside_tree() and get_tree().paused:await get_tree().create_timer(.05,false).timeout
 if not is_inside_tree():return
 var latest:=_ai_activity(room)
 # An older cancelled generation must not release a new wait for this step.
 if int(latest.get("_lecture_generation",0))!=generation:return
 if str(latest.get("id",""))!=class_id or latest.get("phase","")!="lesson" or str(ai_stage.get(room,""))!=key or game.lecture_classes.lecture_paused(room):
  _release_lesson_wait(room,state,key,true)
  return
 if result.is_empty() or result.get("cancelled",false):
  _release_lesson_wait(room,state,key,true)
  return
 var line:=str(result.get("line",""))
 var unavailable: bool=result.get("source","")=="technical_unavailable" or result.get("silent",false)
 var generated_visual_allowed:=false
 # A failed explanation can read its trusted fact. A question must instead
 # use the local question fallback; speaking that fact would reveal its answer.
 if not action.is_empty() and (unavailable or line.strip_edges().is_empty()):
  unavailable=true
  line=""
  if executor not in ["check","prediction","directed_question"]:
   var fact: Variant=action.get("fact","")
   line=ClassLessonPlan.local_delivery(action)
   if line.is_empty():line=str(fact.get("text","") if fact is Dictionary else fact).strip_edges()
   if line.is_empty():line=str(board.get("text",board.get("title",""))).strip_edges()
   if line.is_empty():
    _release_lesson_wait(room,state,key,true)
    return
 if unavailable and action.is_empty():
  _release_lesson_wait(room,state,key)
  if not result.get("silent",false):
   state.ai_status=str(result.get("technical_status","AI teaching is unavailable; the course material remains on the board."))
  character_interaction.record(result,false)
  return
 if not action.is_empty():
  if result.get("source","") not in ["ai","validated_cache","presentation_retry","trusted_local_delivery","validated_segment_plan"]:line=""
  var grounding_started:=Time.get_ticks_usec()
  var grounded:=ClassLessonPlan.grounded_delivery(board,action,line)
  _record_classroom_cost("lecture_response_grounding",grounding_started)
  if result.get("source","")=="ai" and not unavailable and not grounded.get("fallback",false) and executor!="erase_board":
   var review_started:=Time.get_ticks_msec()
   var review_guard:=func():return str(_ai_activity(room).get("id",""))==class_id and _ai_activity(room).get("phase","")=="lesson" and int(_ai_activity(room).get("_lecture_generation",0))==generation and str(ai_stage.get(room,""))==key and not game.lecture_classes.lecture_paused(room)
   LectureRuntime.metric(state,"narration_review_requests")
   var reviews:=await preload("res://scripts/campus/academics/lecture_narration_review.gd").review(game.host_openai,board,[{"type":action.type,"text":grounded.text,"fact":action.get("fact","")}],review_guard)
   LectureRuntime.metric(state,"narration_review_latency_ms",Time.get_ticks_msec()-review_started)
   while is_inside_tree() and get_tree().paused:await get_tree().create_timer(.05,false).timeout
   if not is_inside_tree():return
   if not bool(review_guard.call()):
    _release_lesson_wait(room,state,key,true)
    return
   if reviews.is_empty() or not reviews[0]:
    grounded=ClassLessonPlan.grounded_delivery(board,action,"")
    grounded.fallback=true
    LectureRuntime.metric(state,"narration_review_fallbacks")
  generated_visual_allowed=result.get("source","") in ["ai","validated_segment_plan"] and not unavailable and not grounded.get("fallback",false)
  line=str(grounded.text)
  if executor=="directed_question" and not action.get("selected_student",{}).is_empty():
   var selected_name:=str(action.selected_student.get("name",""))
   if not selected_name.is_empty() and selected_name not in line:line=selected_name+", "+line
  action.delivery_validated=bool(grounded.validated)
  action.covered_fact_ids=grounded.fact_ids
  if not action.delivery_validated:
   _release_lesson_wait(room,state,key,true)
   return
  if bool(grounded.get("fallback",false)):LectureRuntime.metric(state,"grounded_fallbacks")
 # A registered teaching style keeps its identity in history and caches, while
 # the shared presentation implementations receive their supported operation.
 action.teacher_id=id
 action.objective_title=str(board.get("objective_title",board.get("title","")))
 action.actual_narration=line
 var presentation_action:=LessonBoardState.presentation_action(action,bool(board.get("has_board",true)))
 var visual_executor:=str(presentation_action.get("type",executor))
 var automatic: bool=action.get("prepared_slide",{}).get("ok",false) and is_instance_valid(_lecture_stroke_board(room)) and executor not in ["classroom_event","physical_demo"]
 if automatic:
  presentation_action.type="static_slide";presentation_action.erase("delivery_fallback")
  visual_executor="static_slide"
 var visual_receipt: Dictionary={}
 var visual_fallback:=str(presentation_action.get("delivery_fallback",""))
 action.erase("delivery_fallback")
 var generated_visual: Variant=result.get("plan",{}).get("action")
 var additional_board_commands: Array=[]
 if visual_executor=="draw_board" and not presentation_action.has("board_command") and generated_visual_allowed and generated_visual is Dictionary and generated_visual.get("op","")=="board":
  var commands: Variant=generated_visual.get("commands",[generated_visual.get("command")])
  if commands is Array and LessonBoardState.validate_batch(state.get("lecture_board_note",{}),commands,int(board.get("index",0))):
   presentation_action.board_command=commands[0]
   additional_board_commands=commands.slice(1)
 if visual_executor=="draw_board" and not presentation_action.has("board_command") and presentation_action.get("trace",PackedVector2Array()).is_empty() and str(presentation_action.get("symbol","")).is_empty():
  visual_executor="explain";visual_fallback="drawing_generation_failed"
 var writing_point:=Vector3.INF
 if action.get("visual_required",false) and action.get("visual_started",false) and str(state.get("lecture_board_note",{}).get("id",""))==str(action.get("visual_note_id","")):
  writing_point=state.get("lecture_board_point",Vector3.INF)
 action.visual_started=false
 if visual_executor in ["write_board","draw_board","erase_board"] and not state.get("lecture_presentation_slide",{}).get("automatic",false) and state.erase("lecture_presentation_slide"):_publish_lecture_display(room,state)
 if not writing_point.is_finite() and not lesson_question_active(room) and visual_executor in ["write_board","draw_board","erase_board"]:
  writing_point=await _write_lesson_note(room,id,key,state,int(board.get("index",0)),presentation_action,formal)
 var board_attempts:=1
 while true:
  var current:=_ai_activity(room)
  if str(current.get("id",""))!=class_id or current.get("phase","")!="lesson" or int(current.get("_lecture_generation",0))!=generation or str(ai_stage.get(room,""))!=key or game.lecture_classes.lecture_paused(room):
   _release_lesson_wait(room,state,key,true)
   return
  if lesson_question_active(room):
   await get_tree().create_timer(.15,false).timeout
   continue
  if not writing_point.is_finite() and visual_executor in ["write_board","draw_board","erase_board"] and board_attempts<2:
   board_attempts+=1
   writing_point=await _write_lesson_note(room,id,key,state,int(board.get("index",0)),presentation_action,formal)
   continue
  break
 if writing_point.is_finite():
  action.visual_started=true
  action.visual_note_id=str(state.get("lecture_board_note",{}).get("id",""))
 if writing_point.is_finite() and not additional_board_commands.is_empty():
  if not _queue_question_board(state,additional_board_commands,int(board.get("index",0))):
   _debug_event(room,"board_batch_rejected",{"reason":"Board changed before remaining edits could be scheduled","key":key})
 # A failed physical approach must not masquerade as delivered board work.
 # Keep the selected method for the director's history, but present the whole
 # trusted fact through an explicit alternative and record that actual method.
 if visual_executor in ["write_board","draw_board","erase_board"] and not writing_point.is_finite():
  visual_fallback="board_unreachable"
  presentation_action.type="explain" if visual_executor=="erase_board" or action.has("supporting_visual") or action.get("objective_curriculum",false) else "static_slide"
  if executor=="work_example":presentation_action.slide_template="worked_example"
  elif executor=="draw_board" and not board.get("diagram",{}).is_empty():presentation_action.slide_template="diagram_explanation"
  else:presentation_action.slide_template="concept_intro"
  visual_executor=str(presentation_action.type)
  if str(classroom_routes.get(room,{}).get("key",""))=="board:"+key:_return_classroom_teacher(room)
 if executor=="classroom_event":
  var events: Node=game.lecture_classes.classroom_events
  var event_activity: Dictionary=game.school.classroom_event_activity(room) if formal else state
  var started: bool=is_instance_valid(events) and events.start_planned_minisegment(room,event_activity,board,action,game.lecture_classes._now())
  if started:
   visual_receipt=events.service.rooms.get(room,{}).get("delivery_receipt",{})
   if action.get("classroom_event_kind","")=="quiz":state.lecture_classroom_quizzes=int(state.get("lecture_classroom_quizzes",0))+1
  else:
   # Students may leave after validation. Preserve educational content, allow
   # nonparticipation, and record that the planned activity was not performed.
   presentation_action.type="explain";visual_executor="explain"
   visual_fallback="classroom_activity_unavailable"
 if executor=="physical_demo":
  var events: Node=game.lecture_classes.classroom_events
  var demo_activity: Dictionary=game.school.classroom_event_activity(room) if formal else state
  var started: bool=is_instance_valid(events) and events.start_minisegment_demo(room,demo_activity,board,presentation_action,game.lecture_classes._now())
  if started and is_instance_valid(events.service):visual_receipt=events.service.rooms.get(room,{}).get("delivery_receipt",{})
  if not started or visual_receipt.is_empty():
   presentation_action.type="explain" if action.get("objective_curriculum",false) else "static_slide";presentation_action.slide_template="practical_application"
   visual_executor=str(presentation_action.type);visual_fallback="demonstration_unavailable"
 if not visual_fallback.is_empty():
  # A provider's original narration may claim that the proposed operation
  # happened. Speak the verified facts instead of making that false claim.
  line="We can continue using the material already on the board." if executor=="erase_board" else str(ClassLessonPlan.grounded_delivery(board,action,"").text)
  action.delivery_fallback=visual_fallback
  LectureRuntime.metric(state,"visual_fallbacks")
 if not action.is_empty():action.delivery_method="interactive_presentation" if automatic and int(action.prepared_slide.get("presentation_version",1))>=2 else visual_executor
 if executor=="procedural_animation" and not automatic:
  if action.get("type","")=="procedural_animation":
   var animation_started:=false
   if generated_visual_allowed and generated_visual is Dictionary and generated_visual.get("op","")=="create" and generated_visual.get("scene") is Dictionary:
    var animation_action: Dictionary=generated_visual.duplicate(true)
    animation_action.scene.loop=false
    animation_started=Visuals.apply(state,animation_action,game.lecture_classes._now(),formal)
    _debug_event(room,"visual_animation_started",{"action":animation_action,"accepted":animation_started})
   if animation_started:
    state.lecture_animation_pending={"key":key,"segment":int(board.get("index",0))}
    _publish_lecture_display(room,state)
   else:
    visual_executor="explain";action.delivery_method="explain";action.delivery_fallback="animation_generation_failed"
    line=str(ClassLessonPlan.grounded_delivery(board,action,"").text)
  else:
   var animation_guard:=func():return str(_ai_activity(room).get("id",""))==class_id and _ai_activity(room).get("phase","")=="lesson" and int(_ai_activity(room).get("_lecture_generation",0))==generation and str(ai_stage.get(room,""))==key and not game.lecture_classes.lecture_paused(room)
   var presented:=await preload("res://scripts/campus/academics/teaching_actions.gd").play(action,{"room":room,"teacher":_model_for_room(room,id),"board":_lecture_stroke_board(room),"stage":board,"valid":animation_guard})
   if not bool(animation_guard.call()) or not presented:
    _release_lesson_wait(room,state,key,true)
    return
 if visual_executor=="static_slide":
  var slide: Dictionary=action.prepared_slide.duplicate(true) if automatic else LessonBoardState.slide_for(board,presentation_action)
  if automatic:
   slide.id="%s:%d:%d:%s"%[class_id,int(board.get("index",0)),int(action.get("plan_instance",0)),str(action.get("minisegment_id",""))]
   state.erase("visual_replaces_slide_id")
   slide.highlight_id=preload("res://scripts/campus/academics/educational_slide.gd").focus_for(slide,0)
   slide.erase("accepted")
   slide.duration=0.;slide.finish_at=Time.get_unix_time_from_system()
   var old: Dictionary=state.get("lecture_presentation_slide",{})
   if str(old.get("id",""))!=str(slide.id):
    var annotation_history: Dictionary=state.get_or_add("lecture_slide_annotations",{})
    if old.get("automatic",false):annotation_history[str(old.id)]=state.get("lecture_board_note",{}).duplicate(true)
    while annotation_history.size()>8:annotation_history.erase(annotation_history.keys()[0])
    state.lecture_board_note=annotation_history.get(str(slide.id),{"id":"annotations:"+str(slide.id),"segment":int(board.get("index",0)),"objects":[],"target_ids":[],"active_id":"","duration":0.,"finish_at":Time.get_unix_time_from_system(),"object_version":1}).duplicate(true)
  else:slide.id=key
  slide.segment=int(board.get("index",0))
  state.lecture_presentation_slide=slide
  if automatic:
   state.presentation_beats_seen={}
   state.presentation_teacher_action_results={}
   if not Visuals.prepare_presentation(state,slide,game.lecture_classes._now()):
    _release_lesson_wait(room,state,key,true)
    state.lecture_delivery_failed=true;state.preparation_failed=true
    state.ai_status="The interactive presentation could not be prepared. Retry preparation."
    return
  _publish_lecture_display(room,state)
  if automatic:
   # Store only plain host state. The director polls it; no suspended timer
   # survives a scene/class teardown, or consumes inspection time during Q&A.
   _stand_beside_slide(room,id,str(slide.id))
   var inspection_ms:=0 if slide.get("prepared_direct",false) else clampi(int(slide.get("inspection_ms",2500)),2500,6000)
   state.lecture_slide_inspection={"slide_id":str(slide.id),"class_id":class_id,"generation":generation,"segment":int(board.get("index",0)),"key":key,"sample_ms":Time.get_ticks_msec(),"started_ms":Time.get_ticks_msec(),"remaining_ms":inspection_ms,"requested_ms":inspection_ms,"unready_ms":0,"action":action,"line":line,"source":str(result.get("source","")),"unavailable":unavailable}
   return
 elif not state.get("lecture_presentation_slide",{}).get("automatic",false) and state.erase("lecture_presentation_slide"):
  _publish_lecture_display(room,state)
 _complete_lesson_presentation(room,activity,state,key,board,formal,line,writing_point,action,result,unavailable,visual_fallback,visual_executor,visual_receipt)

func _advance_automatic_slide(room: String,activity: Dictionary,state: Dictionary,board: Dictionary,formal: bool) -> void:
 var inspection: Dictionary=state.get("lecture_slide_inspection",{})
 if inspection.is_empty():return
 var key:=str(inspection.key)
 var slide: Dictionary=state.get("lecture_presentation_slide",{})
 if str(activity.get("id",""))!=str(inspection.class_id) or int(activity.get("_lecture_generation",0))!=int(inspection.generation) or activity.get("phase","")!="lesson" or int(board.get("index",0))!=int(inspection.segment) or str(state.get("ai_wait_key",""))!=key or str(ai_stage.get(room,""))!=key or str(slide.get("id",""))!=str(inspection.slide_id):
  state.erase("lecture_slide_inspection")
  _release_lesson_wait(room,state,key,true)
  return
 if not lesson_question_active(room) and Visuals.restore_educational_slide(state):_publish_lecture_display(room,state)
 var surface: Node=_lecture_stroke_board(room)
 # Match the room renderer's local-viewer predicate. An inactive board is
 # legitimate for a host outside the classroom, not for a seated local viewer.
 var local_viewer: bool=game.front.in_game and game.campus.registry.room_contains(room,game.player.global_position)
 var visible: bool=is_instance_valid(surface) and (not local_viewer or (bool(surface.get("active")) and surface.has_method("automatic_slide_ready") and bool(surface.automatic_slide_ready(str(slide.id)))))
 var now_ms:=Time.get_ticks_msec()
 var paused: bool=get_tree().paused or game.lecture_classes.lecture_paused(room) or lesson_question_active(room)
 # Credit inspection only after a readiness observation; the first render
 # may occur one frame after publishing the authoritative slide snapshot.
 if not visible or paused:inspection.erase("visible_observed")
 elif not inspection.get("visible_observed",false):
  inspection.visible_observed=true
  inspection.sample_ms=now_ms
  _debug_event(room,"slide_visible",{"slide_id":slide.id,"local_viewer":local_viewer,"elapsed_ms":now_ms-int(inspection.started_ms)})
 var status:=LectureRuntime.advance_slide_inspection(inspection,now_ms,visible,paused)
 if status=="waiting":return
 state.erase("lecture_slide_inspection")
 if status=="unavailable":
  _debug_event(room,"slide_readiness_failed",{"slide_id":slide.id,"reason":"The local board did not publish the requested slide."})
  _release_lesson_wait(room,state,key,true)
  state.lecture_delivery_failed=true;state.preparation_failed=true
  state.ai_status="The educational slide could not be shown. Retry preparation."
  _publish_lecture_display(room,state)
  return
 var action: Dictionary=inspection.action
 action.visual_required=true;action.visual_started=true;action.automatic_slide=true;action.visual_note_id=""
 LectureRuntime.metric(state,"slide_inspection_ms",float(inspection.get("requested_ms",2500)))
 LectureRuntime.metric(state,"slide_readiness_ms",float(Time.get_ticks_msec()-int(inspection.started_ms)))
 _debug_event(room,"slide_ready",{"slide_id":slide.id,"elapsed_ms":Time.get_ticks_msec()-int(inspection.started_ms),"layout":slide.layout,"origin":slide.origin,"elements":slide.elements,"title":slide.title,"repair_errors":slide.get("repair_errors",[]),"authored_errors":slide.get("authored_errors",[])})
 _complete_lesson_presentation(room,activity,state,key,board,formal,str(inspection.line),Vector3.INF,action,{"source":inspection.source,"line":inspection.line},bool(inspection.unavailable),"","static_slide",{})

func _complete_lesson_presentation(room: String,activity: Dictionary,state: Dictionary,key: String,board: Dictionary,formal: bool,line: String,writing_point: Vector3,action: Dictionary,result: Dictionary,unavailable: bool,visual_fallback: String,visual_executor: String,visual_receipt: Dictionary) -> void:
 var id:=str(activity.get("teacher",""))
 var class_id:=str(activity.get("id",""))
 action.actual_narration=line
 if action.get("automatic_slide",false):
  action.presentation_version=int(state.get("lecture_presentation_slide",{}).get("presentation_version",1))
 var serial:=_finish_lesson_cue(room,activity,state,key,board,formal,line,writing_point)
 _debug_event(room,"speech_queued",{"request_id":key,"serial":serial,"dialogue":line,"source":result.get("source",""),"action":action,"unavailable":unavailable,"visual_fallback":visual_fallback})
 if bool(ClassDebugLog.sessions.get(class_id,{}).get("detailed_recording",false)):
  _debug_event(room,"replay_teaching_response",{"request_id":key,"serial":serial,"source":result.get("source",""),"line":result.get("line",""),"structured_action":result.get("plan",{}).get("action"),"validated_dialogue":line,"selected_action":action})
 if not action.is_empty():
  if serial<=0:
   if str(ai_stage.get(room,""))==key:ai_stage.erase(room)
   return
  state.lecture_delivery_pending={"serial":serial,"segment":int(board.get("index",0)),"key":key,"queued_at_ms":Time.get_ticks_msec(),"action":action.duplicate(true),"line":line,"unavailable":unavailable,"material_started":visual_executor=="static_slide" and not state.get("lecture_presentation_slide",{}).is_empty(),"cancel_revision":speech_player.cancellation_revision(room),"presentation_id":state.get("lecture_presentation_slide",{}).get("id","")}
  # Keep the host-only receipt by reference: cancellation and the end of the
  # actual results display resolve it after this narration was queued.
  if not visual_receipt.is_empty():state.lecture_delivery_pending.visual_receipt=visual_receipt
  sync_presentation_speech(room,state)
 if result.has("prepared"):character_interaction.record(result,not unavailable)
 _prefetch_lesson_content(room,state,board,action,id)

## Validate each contextual edit atomically before reserving its response layer.
func _queue_question_board(state: Dictionary,command: Variant,segment: int,request_id: String="") -> bool:
 var queue: Array=state.get_or_add("question_board_queue",[])
 var commands: Array=command if command is Array else [command]
 if commands.is_empty() or queue.size()+commands.size()>4:return false
 var new_layer: bool=not request_id.is_empty() and not state.has("question_visual_transaction") and commands.all(func(item):return item is Dictionary and item.get("op","")=="draw")
 var note: Dictionary={} if new_layer else state.get("lecture_board_note",{}).duplicate(true)
 for entry: Dictionary in queue:
  note=LessonBoardState.prepare_note(note,"preview:"+str(entry.seq),segment,{"board_command":entry.command},0.)
  if note.is_empty():return false
 var serial:=int(state.get("question_board_serial",0))
 var validated: Array=[]
 for item in commands:
  if not item is Dictionary:return false
  serial+=1
  note=LessonBoardState.prepare_note(note,"preview:"+str(serial),segment,{"board_command":item},0.)
  if note.is_empty():return false
  validated.append({"seq":serial,"command":item.duplicate(true),"segment":segment,"request_id":request_id})
 state.question_board_serial=serial
 if new_layer:state.question_visual_new_layer=true
 queue.append_array(validated)
 return true

## The accepted visual response owns a separate interruption transaction. It is
## started by the question path, never queued behind the narration it suspended.
func _begin_question_visual(room: String,state: Dictionary,request_id: String,segment: int) -> Dictionary:
 var transaction: Dictionary=state.get("question_visual_transaction",{})
 if not transaction.is_empty():
  # A follow-up replaces its temporary explanation while preserving the
  # original lecture checkpoint. Do not leave an obsolete answer suspended
  # behind the newer answer, preventing restoration indefinitely.
  if is_instance_valid(speech_player):
   for serial in transaction.get("reply_serials",[]):
    speech_player.cancel_utterance(room,int(serial))
    if multiplayer.is_server():
     for peer in _voice_recipients(room):_voice_cancel.rpc_id(peer,room,int(serial))
  transaction.reply_serials=[];transaction.erase("speech_outcome")
  transaction.request_id=request_id;transaction.erase("route_key")
  transaction.phase="starting";transaction.remaining_ms=3000;transaction.sample_ms=Time.get_ticks_msec()
  return transaction
 var activity:=_ai_activity(room)
 var now:=Time.get_unix_time_from_system()
 # Pausing first flushes the exact already-heard audio cursor while the
 # original delivery still owns the presentation lifecycle callbacks.
 _set_hand_hold(room,true)
 LessonBoardState.set_pause(state,"question",true,now)
 transaction=LectureRuntime.question_visual_transaction(str(activity.get("id","")),int(activity.get("_lecture_generation",0)),segment,request_id,Time.get_ticks_msec())
 transaction.presentation=Visuals.presentation_checkpoint(state)
 transaction.annotation=state.get("lecture_board_note",{}).duplicate(true)
 transaction.pause_reasons=state.get("_board_pause_reasons",{}).duplicate()
 transaction.board_point=state.get("lecture_board_point",Vector3.INF)
 var previous: RefCounted=state.get("visual_playback")
 if previous!=null:previous.playing=false
 state.question_visual_transaction=transaction
 var slide: Dictionary=state.get("lecture_presentation_slide",{})
 if not slide.is_empty():slide.hidden=true
 # Work on a separate document, keeping the suspended original stroke exact.
 var temporary: Dictionary={} if state.get("question_visual_new_layer",false) else transaction.annotation.duplicate(true)
 state.erase("question_visual_new_layer")
 # The route can reach its hold before the awaited writer publishes ink.
 # Even an empty response layer must already belong to this segment.
 temporary.segment=segment
 temporary.erase("paused_at");temporary.duration=0.;temporary.finish_at=now
 temporary.active_id="";temporary.owner="question:"+request_id
 state.lecture_board_note=temporary
 state.erase("_board_pause_reasons")
 transaction.suspended_serials=[]
 if is_instance_valid(speech_player):
  for snapshot: Dictionary in speech_player.suspended.get(room,[]):
   var original:=int(snapshot.get("presentation",{}).get("serial",0))
   if original>0 and original not in transaction.suspended_serials:transaction.suspended_serials.append(original)
   for queued: Dictionary in snapshot.get("queued",[]):
    if int(queued.get("serial",0))>0 and int(queued.serial) not in transaction.suspended_serials:transaction.suspended_serials.append(int(queued.serial))
 _debug_event(room,"question_visual_accepted",{"request_id":request_id,"segment":segment,"presentation_id":slide.get("id",""),"checkpoint":transaction.presentation,"annotation_id":transaction.annotation.get("id","")})
 _publish_lecture_display(room,state)
 return transaction

func _question_visual_drawing(room: String,key: String="") -> bool:
 var transaction: Dictionary=_lecture_host_state(room).get("question_visual_transaction",{})
 if transaction.is_empty() or transaction.get("phase","") not in ["starting","approaching","drawing"]:return false
 return key.is_empty() or str(transaction.get("route_key",""))==key

func _board_operation_owned(room: String,state: Dictionary,key: String,action: Dictionary) -> bool:
 if action.has("question_request_id"):
  var transaction: Dictionary=state.get("question_visual_transaction",{})
  return not transaction.is_empty() and transaction.get("request_id","")==action.question_request_id and transaction.get("route_key","")==key and _question_visual_current(room,state,transaction)
 if action.has("presentation_id"):
  var slide: Dictionary=state.get("lecture_presentation_slide",{})
  if action.has("presentation_generation") and not _presentation_action_current(room,state,str(action.presentation_id),int(action.get("beat_index",-2)),int(action.presentation_generation)):return false
  return str(slide.get("id",""))==str(action.presentation_id) and int(slide.get("beat_index",-1))==int(action.get("beat_index",-2)) and not state.has("question_visual_transaction")
 return str(ai_stage.get(room,""))==key

func _question_visual_current(room: String,state: Dictionary,transaction: Dictionary) -> bool:
 var activity:=_ai_activity(room)
 return is_same(_lecture_host_state(room),state) and activity.get("phase","")=="lesson" and LectureRuntime.question_visual_current(transaction,str(activity.get("id","")),int(activity.get("_lecture_generation",0)),int(state.get("lecture_segment",transaction.get("segment",0))))

func _perform_question_board(room: String,state: Dictionary) -> void:
 if state.get("question_board_busy",false):return
 var queue: Array=state.get("question_board_queue",[])
 if queue.is_empty():return
 state.question_board_busy=true
 var transaction: Dictionary=state.get("question_visual_transaction",{})
 var owned:=not transaction.is_empty()
 # Follow-ups reuse the transaction to preserve the lecture checkpoint.
 # Freeze this request's ownership across both the approach and stroke waits.
 var request_id:=str(transaction.get("request_id",""))
 var current:=func():return is_same(state.get("question_visual_transaction",{}),transaction) and str(transaction.get("request_id",""))==request_id and _question_visual_current(room,state,transaction)
 var activity:=_ai_activity(room)
 var old_key:=str(ai_stage.get(room,""))
 var formal:=is_same(state,game.school.activity)
 while not queue.is_empty():
  if owned and not bool(current.call()):break
  var entry: Dictionary=queue.pop_front()
  if owned and str(entry.get("request_id",""))!=request_id:continue
  var key:=str(activity.get("id",""))+":question_board:"+str(entry.seq)
  if owned:
   transaction.phase="approaching";transaction.route_key=key
  else:ai_stage[room]=key
  var action:={"type":"draw_board","board_command":entry.command}
  if owned:
   action.question_request_id=transaction.request_id
   # Enlarge only a standalone fresh sketch. A multi-edit batch has
   # already been validated at its original packing scale.
   action.prefer_large_semantic=queue.is_empty() and LessonBoardState.settled_objects(state.get("lecture_board_note",{})).is_empty()
  _debug_event(room,"question_visual_drawing_requested" if owned else "board_edit_requested",{"request_id":transaction.get("request_id",""),"command":entry.command,"sequence":entry.seq})
  var point:=await _write_lesson_note(room,str(activity.get("teacher","")),key,state,int(entry.segment),action,formal)
  if not owned and str(ai_stage.get(room,""))==key:
   if old_key.is_empty():ai_stage.erase(room)
   else:ai_stage[room]=old_key
  if owned and not bool(current.call()):break
  if not point.is_finite():
   state.question_board_error="The teacher could not complete the requested board edit."
   if owned:
    transaction.phase="failed";transaction.error=state.question_board_error;transaction.started_ms=Time.get_ticks_msec()
    queue.clear()
   elif lesson_question_active(room) or game.lecture_classes.lecture_paused(room):queue.push_front(entry)
   _debug_event(room,"board_edit_failed",{"request_id":transaction.get("request_id",""),"command":entry.command,"sequence":entry.seq,"error":state.question_board_error})
   break
  state.erase("question_board_error")
  if owned:
   transaction.phase="drawing";transaction.started_ms=Time.get_ticks_msec()
   state.lecture_board_note.owner="question:"+str(transaction.request_id)
  _debug_event(room,"question_visual_drawing_started" if owned else "board_edit_started",{"request_id":transaction.get("request_id",""),"command":entry.command,"sequence":entry.seq,"note_id":state.get("lecture_board_note",{}).get("id","")})
  if not owned:break
  # Wait for the actual stroke document. Only simulation time counts; a
  # provider answer may play alongside this stroke, while teaching stays held.
  var elapsed_ms:=0
  var last_ms:=Time.get_ticks_msec()
  var deadline_ms:=clampi(ceili(float(state.lecture_board_note.get("duration",0.))*1000.)+12000,15000,120000)
  while bool(current.call()) and LessonBoardState.remaining(state.get("lecture_board_note",{}),Time.get_unix_time_from_system())>0.:
   await get_tree().create_timer(.05,false).timeout
   if not bool(current.call()):break
   var now_ms:=Time.get_ticks_msec()
   if not get_tree().paused:elapsed_ms+=clampi(now_ms-last_ms,0,1000)
   last_ms=now_ms
   if elapsed_ms>deadline_ms:
    transaction.phase="failed";transaction.error="The requested drawing did not finish."
    queue.clear();break
  if not bool(current.call()) or transaction.get("phase","")=="failed":break
  transaction.completed_ms=Time.get_ticks_msec()
  _debug_event(room,"question_visual_drawing_completed",{"request_id":transaction.request_id,"sequence":entry.seq,"note_id":state.get("lecture_board_note",{}).get("id","")})
 if owned:
  # A different transaction may already have its own writer. A reused one
  # still awaits this writer's lock, but must retain only its own queued edits.
  if not is_same(state.get("question_visual_transaction",{}),transaction):return
  if str(transaction.get("request_id",""))!=request_id:
   for index in range(queue.size()-1,-1,-1):
    if str(queue[index].get("request_id",""))==request_id:queue.remove_at(index)
 state.question_board_busy=false
 if owned and bool(current.call()):
  if transaction.get("phase","")!="failed":transaction.phase="inspecting"
  transaction.sample_ms=Time.get_ticks_msec();transaction.remaining_ms=3000
  _publish_lecture_display(room,state)

func _advance_question_visuals() -> void:
 for room in LECTURE_ROOMS+["ac_lab","dc_lab"]:
  var state:=_lecture_host_state(room)
  if state.has("question_visual_transaction"):_advance_question_visual(room,state)

func _advance_question_visual(room: String,state: Dictionary) -> void:
 var transaction: Dictionary=state.get("question_visual_transaction",{})
 if transaction.is_empty():return
 if not _question_visual_current(room,state,transaction):
  transaction.phase="cancelled";transaction.error="The class or presentation changed before this visual response finished."
  _finish_question_visual(room,state,transaction,false)
  return
 if state.get("question_board_busy",false):return
 if not state.get("question_board_queue",[]).is_empty():
  _perform_question_board(room,state)
  return
 # The question coroutine owns the bounded first-frame wait. No speech or
 # observation credit is available while the new presentation is preparing.
 if transaction.get("mode","")=="presentation" and transaction.get("phase","")=="preparing":return
 if transaction.get("mode","")=="presentation" and transaction.get("phase","")=="narrating":
  sync_presentation_speech(room,state)
  Visuals.advance(state,game.lecture_classes._now(),get_tree().paused or game.lecture_classes.lecture_paused(room),true)
  var replies: Array=transaction.get("reply_serials",[])
  if replies.is_empty():
   if Time.get_ticks_msec()-int(transaction.get("started_ms",Time.get_ticks_msec()))<10000:return
   transaction.phase="failed";transaction.error="The supplementary explanation did not start speech."
  elif is_instance_valid(speech_player) and speech_player.has_utterance(room,int(replies.back())):return
  else:
   var receipt: Dictionary=speech_player.presentation_result(room,int(replies.back())) if is_instance_valid(speech_player) else {}
   var shown: Dictionary=state.get("lecture_presentation_slide",{})
   var beats: Array=shown.get("beats",[])
   var seen: Dictionary=state.get("presentation_beats_seen",{})
   var complete: bool=receipt.get("presented",false) and transaction.get("speech_outcome","")!="cancelled" and not beats.is_empty() and int(shown.get("beat_index",-1))==beats.size()-1
   for beat_index in beats.size():
    if not seen.has(beat_index):complete=false
   transaction.phase="inspecting" if complete else "failed"
   transaction.completed_ms=Time.get_ticks_msec();transaction.sample_ms=Time.get_ticks_msec();transaction.remaining_ms=900
   if not complete:transaction.error="The supplementary explanation was interrupted before all of its narration and visual cues were delivered."
   _debug_event(room,"question_presentation_completed" if complete else "question_presentation_incomplete",{"request_id":transaction.request_id,"seen_beats":seen.keys(),"expected_beats":beats.size(),"receipt":receipt,"presentation":Visuals.presentation_checkpoint(state)})
 if transaction.get("phase","")=="demonstrating":
  var now_ms:=Time.get_ticks_msec()
  var elapsed:=clampi(now_ms-int(transaction.get("sample_ms",now_ms)),0,1000)
  transaction.sample_ms=now_ms
  if not get_tree().paused and not game.lecture_classes.lecture_paused(room):transaction.animation_remaining_ms=maxi(0,int(transaction.get("animation_remaining_ms",3000))-elapsed)
  if int(transaction.animation_remaining_ms)>0:return
  transaction.phase="inspecting";transaction.completed_ms=now_ms
  var playback: RefCounted=state.get("visual_playback")
  if playback!=null:playback.playing=false
  _debug_event(room,"question_visual_animation_completed",{"request_id":transaction.request_id,"checkpoint":playback.snapshot() if playback!=null else {}})
  _publish_lecture_display(room,state)
 var answering: bool=room in ai_busy.values() or questions.any(func(entry):return entry.get("room")==room and not entry.has("student")) or _lecture_recording_pending(room)
 if is_instance_valid(speech_player):
  for serial in transaction.get("reply_serials",[]):
   if speech_player.has_utterance(room,int(serial)):answering=true;break
 # Count the visual inspection and idle follow-up concurrently; actual
 # recording/typing still suspends inspection and restoration.
 var hand_held:=_hand_hold_active(room)
 if hand_held and _hand_hold_state(room,false):answering=true
 var visible:=_question_visual_visible(room,state)
 if not visible:transaction.erase("visible_observed")
 elif not transaction.get("visible_observed",false):
  transaction.visible_observed=true;transaction.sample_ms=Time.get_ticks_msec()
 var status:=LectureRuntime.advance_question_visual(transaction,Time.get_ticks_msec(),visible,answering,get_tree().paused or game.lecture_classes.lecture_paused(room))
 if status=="waiting" or (status=="ready" and hand_held):return
 if status=="unavailable":transaction.phase="failed";transaction.error="The requested illustration could not be observed on the teaching board."
 _finish_question_visual(room,state,transaction,true)

func _wait_question_presentation_ready(room: String,state: Dictionary,transaction: Dictionary,valid: Callable,timeout_ms: int=6000) -> String:
 var request_id:=str(transaction.get("request_id",""))
 var slide_id:=str(state.get("lecture_presentation_slide",{}).get("id",""))
 var started:=Time.get_ticks_msec()
 var deadline:=started+clampi(timeout_ms,0,6000)
 transaction.phase="preparing";transaction.first_draw_started_ms=started
 while true:
  # Nested questions reuse the transaction dictionary. Identity alone cannot
  # authorize an obsolete wait to restore over a replacement explanation.
  if not is_same(state.get("question_visual_transaction",{}),transaction) or str(transaction.get("request_id",""))!=request_id:return "cancelled"
  var current:=_question_visual_current(room,state,transaction)
  if not current or not valid.is_valid() or not bool(valid.call()):
   transaction.phase="cancelled";transaction.error="The question changed before its visual explanation was ready."
   _finish_question_visual(room,state,transaction,current)
   return "cancelled"
  if str(state.get("lecture_presentation_slide",{}).get("id",""))!=slide_id:
   transaction.phase="cancelled";transaction.error="The presentation changed before its first frame was ready."
   _finish_question_visual(room,state,transaction,false)
   return "cancelled"
  if _question_visual_visible(room,state):
   transaction.phase="narrating";transaction.started_ms=Time.get_ticks_msec();transaction.sample_ms=transaction.started_ms
   transaction.first_draw_ready_ms=transaction.started_ms
   _debug_event(room,"question_presentation_ready",{"request_id":request_id,"slide_id":slide_id,"wait_ms":transaction.started_ms-started})
   return "ready"
  if Time.get_ticks_msec()>=deadline:
   transaction.phase="failed";transaction.error="The supplementary visual did not become ready on the teaching board."
   _debug_event(room,"question_presentation_readiness_failed",{"request_id":request_id,"slide_id":slide_id,"wait_ms":Time.get_ticks_msec()-started})
   _finish_question_visual(room,state,transaction,true)
   return "unavailable"
  await get_tree().process_frame
 return "cancelled"

func _question_visual_visible(room: String,state: Dictionary) -> bool:
 var surface: Node=_lecture_stroke_board(room)
 if not is_instance_valid(surface):return false
 var local_viewer: bool=game.front.in_game and game.campus.registry.room_contains(room,game.player.global_position)
 if not local_viewer:return true
 if not bool(surface.get("active")):return false
 if state.get("question_visual_transaction",{}).get("mode","")=="presentation":return surface.has_method("automatic_slide_ready") and bool(surface.automatic_slide_ready(str(state.get("lecture_presentation_slide",{}).get("id",""))))
 if state.get("question_visual_transaction",{}).get("mode","")=="animation":return bool(surface.get("animation_active"))
 var shown: Dictionary=surface.get("document_note")
 return str(shown.get("id",""))==str(state.get("lecture_board_note",{}).get("id","")) and bool(surface.get("document_finished"))

func _finish_question_visual(room: String,state: Dictionary,transaction: Dictionary,restore: bool) -> void:
 if not is_same(state.get("question_visual_transaction",{}),transaction):return
 var final_note: Dictionary=state.get("lecture_board_note",{})
 var history: Array=state.get_or_add("lecture_question_visuals",[])
 var animation: RefCounted=state.get("visual_playback")
 history.append({"request_id":transaction.get("request_id",""),"segment":transaction.get("segment",-1),"note":final_note.duplicate(true),"presentation":Visuals.presentation_checkpoint(state) if transaction.get("mode","")=="presentation" else {},"animation":animation.snapshot() if animation!=null and not animation.scene.is_empty() else {},"completed":transaction.get("phase","") not in ["failed","cancelled"],"error":transaction.get("error",""),"completed_ms":transaction.get("completed_ms",0)})
 while history.size()>16:history.pop_front()
 _debug_event(room,"question_visual_resolved",{"request_id":transaction.get("request_id",""),"restored":restore,"inspection_ms":3000-int(transaction.get("remaining_ms",3000)),"error":transaction.get("error",""),"note":final_note})
 state.erase("question_visual_transaction")
 state.erase("question_board_busy");state.erase("question_board_queue")
 if restore:
  state.lecture_board_note=transaction.get("annotation",{}).duplicate(true)
  state.lecture_board_point=transaction.get("board_point",Vector3.INF)
  state._board_pause_reasons=transaction.get("pause_reasons",{}).duplicate()
  Visuals.restore_presentation_checkpoint(state,transaction.get("presentation",{}),game.lecture_classes._now())
  _publish_lecture_display(room,state)
 if not restore and is_instance_valid(speech_player):
  var cancelled: Array=transaction.get("suspended_serials",[]).duplicate()
  cancelled.append_array(transaction.get("reply_serials",[]))
  for serial in cancelled:
   speech_player.cancel_utterance(room,int(serial))
   if multiplayer.is_server():
    for peer in _voice_recipients(room):_voice_cancel.rpc_id(peer,room,int(serial))
 _set_hand_hold(room,_hand_hold_active(room))
 if restore:resume_voice_channel(room,room)

func _write_lesson_note(room: String,id: String,key: String,state: Dictionary,segment: int,action: Dictionary,formal: bool) -> Vector3:
 if (action.has("question_request_id") or action.has("presentation_id")) and not _board_operation_owned(room,state,key,action):return Vector3.INF
 var model: Node3D=_moving_teacher(room)
 var board: Node3D=game.school_world.teaching_board if formal and is_instance_valid(game.school_world) else game.lecture_classes.signs.get(room,{}).get("board")
 if not is_instance_valid(model) or not is_instance_valid(board):return Vector3.INF
 var prior: Dictionary=state.get("lecture_board_note",{})
 action=action.duplicate()
 if board.has_method("reserve_external_ink"):action.external_board_objects=board.external_board_objects
 var planned_arm:=model.get_node_or_null("Body/ArmR") as Node3D
 if is_instance_valid(planned_arm) and board.has_method("reachable_ink_region"):
  var planned_hand:=preload("res://scripts/campus/facilities/arm_bend.gd").hand_for(planned_arm)
  var planned_scale:=planned_arm.global_basis.y.length()
  var planned_reach: float=planned_scale*((absf(planned_hand.position.y) if is_instance_valid(planned_hand) else .48)+.09)
  action.board_region=board.reachable_ink_region(planned_arm.global_position,planned_reach)
 if str(prior.get("id",""))==key:return state.get("lecture_board_point",Vector3.INF)
 var board_started:=Time.get_ticks_usec()
 var candidate:=LessonBoardState.prepare_note(prior,key,segment,action,Time.get_unix_time_from_system())
 _record_classroom_cost("board_command_geometry",board_started)
 if candidate.is_empty():
  _debug_event(room,"board_layout_rejected",{"command":action.get("board_command",{}),"region":action.get("board_region",Rect2()),"occupied":LessonBoardState.settled_objects(prior).size(),"reason":"No valid, collision-free ink layout for this action."})
  return Vector3.INF
 if action.has("presentation_id"):candidate.owner="teacher:"+str(action.presentation_id)
 if candidate.get("metadata_only",false):
  state.lecture_board_note=candidate
  var focus: Vector3=board.to_global(board.physical_trace_local_position(LessonBoardState.focus_offset(candidate)))
  state.lecture_board_point=focus
  _debug_event(room,"board_metadata_edit",{"command":action,"note":candidate})
  _publish_lecture_display(room,state)
  return focus
 var point: Vector3=board.initial_stroke_target(candidate) if board.has_method("initial_stroke_target") else board.to_global(preload("res://scripts/campus/academics/teaching_board.gd").trace_local_position(LessonBoardState.focus_offset(candidate)))
 if not point.is_finite():return Vector3.INF
 var room_data: Dictionary=game.campus.registry.get_room(room)
 var center: Vector3=game.campus.registry.vector(room_data.get("center",Vector3.ZERO))
 var direction_to_room:=1. if center.z>point.z else -1.
 # Face the board with the writing shoulder centered on the drawing area.
 var writing_arm:=model.get_node_or_null("Body/ArmR") as Node3D
 var shoulder_offset:=model.to_local(writing_arm.global_position) if is_instance_valid(writing_arm) else Vector3(.255,1.24,0)
 shoulder_offset=Basis(Vector3.UP,PI if direction_to_room>0. else 0.)*shoulder_offset
 var hand:=preload("res://scripts/campus/facilities/arm_bend.gd").hand_for(writing_arm) if is_instance_valid(writing_arm) else null
 var tool_scale: float=writing_arm.global_basis.y.length() if is_instance_valid(writing_arm) else 1.
 var hand_reach: float=tool_scale*absf(hand.position.y) if is_instance_valid(hand) else .48
 var reach:=hand_reach+tool_scale*(.04 if candidate.get("erasing",false) or candidate.has("replaced_id") or candidate.get("initial_erasing",false) else .09)
 model.set_meta("board_hand_reach",hand_reach);model.set_meta("board_tool_scale",tool_scale)
 model.set_meta("board_pose_tick",Time.get_ticks_msec())
 var rise:=point.y-model.global_position.y-shoulder_offset.y
 var stand_off:=sqrt(maxf(.34*.34,reach*reach-rise*rise))
 var goal:=Vector3(point.x-shoulder_offset.x,model.global_position.y,point.z+direction_to_room*stand_off-shoulder_offset.z)
 if model.global_position.distance_to(goal)>.12:
  var deadline:=Time.get_ticks_msec()+30000
  var route_started:=Time.get_ticks_usec()
  var routed:=_request_classroom_route(room,id,"board:"+key,goal,0.,0,deadline+3500)
  _record_classroom_cost("board_approach_route",route_started)
  if not routed:
   _debug_event(room,"board_route_rejected",{"target":point,"standing_goal":goal,"shoulder":shoulder_offset,"hand_reach":reach})
   return Vector3.INF
  var planned: Dictionary=classroom_routes.get(room,{})
  var route_distance:=0.
  var previous_point:=model.global_position
  for waypoint: Vector3 in planned.get("path",[]):route_distance+=previous_point.distance_to(waypoint);previous_point=waypoint
  deadline=Time.get_ticks_msec()+clampi(ceili((route_distance/maxf(.1,float(model.get_meta("classroom_walk_speed",.8)))+3.)*1000.),4000,30000)
  planned.until=deadline+3500
  var hard_deadline:=Time.get_ticks_msec()+clampi(ceili((route_distance/maxf(.1,float(model.get_meta("classroom_walk_speed",.8)))+3.)*4000.),15000,90000)
  var progress_at:=Time.get_ticks_msec()
  var progress_position:=model.global_position
  var route_tick:=Time.get_ticks_msec()
  var route_pause_total:=simulation_paused_total_ms
  while is_instance_valid(model) and model.global_position.distance_to(goal)>.12:
   await get_tree().create_timer(.15,false).timeout
   var paused_elapsed:=simulation_paused_total_ms-route_pause_total
   if paused_elapsed>0:
    deadline+=paused_elapsed;hard_deadline+=paused_elapsed;progress_at+=paused_elapsed;route_tick+=paused_elapsed
    route_pause_total=simulation_paused_total_ms
   if not is_instance_valid(model) or not _board_operation_owned(room,state,key,action) or game.lecture_classes.lecture_paused(room) or str(classroom_routes.get(room,{}).get("key",""))!="board:"+key:return Vector3.INF
   var current_tick:=Time.get_ticks_msec()
   var elapsed:=maxi(0,current_tick-route_tick)
   route_tick=current_tick
   if lesson_question_active(room) and not _question_visual_drawing(room,key):
    # Keep the same approach and selected board operation while answering.
    # A question must not exhaust the route timeout or turn the resumed
    # operation into a duplicate request rejected by classroom_route_seen.
    deadline+=elapsed;hard_deadline+=elapsed;progress_at=current_tick
    planned.until=deadline+3500
    continue
   if model.global_position.distance_to(progress_position)>.015:progress_at=current_tick;progress_position=model.global_position
   if current_tick>=deadline:
    # Slow rendering can cap simulation delta. Permit continuing physical
    # progress, but keep real stalls and the total approach wait bounded.
    if current_tick-progress_at>2500 or current_tick>=hard_deadline:return Vector3.INF
    deadline=mini(hard_deadline,current_tick+2500)
    planned.until=deadline+3500
 if not is_instance_valid(model) or not _board_operation_owned(room,state,key,action):return Vector3.INF
 model.rotation.y=PI if direction_to_room>0. else 0.
 candidate.finish_at=Time.get_unix_time_from_system()+float(candidate.duration)
 state.erase("_board_pause_reasons")
 state.lecture_board_note=candidate
 _debug_event(room,"board_write_started",{"command":action,"note":candidate})
 state.lecture_board_point=point
 var route: Dictionary=classroom_routes.get(room,{})
 if str(route.get("key",""))=="board:"+key:
  # Arrival uses a small accepted tolerance. Finish that route immediately:
  # otherwise its tighter waypoint tolerance can pull the instructor back
  # toward the old starting point while the marker follows the first stroke.
  route.phase="hold";route.index=route.get("path",[]).size();route.until=0
 if formal:game.school.broadcast()
 else:game.lecture_classes._publish()
 return point

func _finish_lesson_cue(room: String,activity: Dictionary,state: Dictionary,key: String,board: Dictionary,formal: bool,text_value: String,writing_point: Vector3) -> int:
 var id:=str(activity.get("teacher",""))
 if text_value.is_empty():
  _release_lesson_wait(room,state,key)
  return 0
 _release_lesson_wait(room,state,key)
 var model: Node3D=_moving_teacher(room)
 if writing_point.is_finite() and is_instance_valid(model):
  var note: Dictionary=state.get("lecture_board_note",{})
  var gesture:="point" if note.get("metadata_only",false) else ("erase_board" if note.get("erasing",false) else "write_board")
  _character_gesture(room,model,"steady",false,gesture,writing_point)
  reaction_pose[room].requested_pose=gesture
  reaction_pose[room].point=writing_point
 var position:=_teacher_position(room)
 if not position.is_finite() or not is_instance_valid(speech_player):return 0
 var serial:=_next_speech(room)
 _show_reaction(room,id,text_value,position,serial,2)
 if not speech_player.has_utterance(room,serial):return 0
 _broadcast_reaction(room,id,text_value,position,serial,2)
 if not formal and activity.get("ai_teaching",false) and not ClassLessonPlan.coverage_driven(activity,activity.get("teaching",{})) and not state.get("visual_attempted",false) and int(board.get("index",0))>=1:
  var profile:=Characters.teacher(id)
  if float(profile.traits.demonstrations)>=.65 and float(profile.traits.teaching_effort)>=.45:
   if not game.host_openai.busy and questions.is_empty():
    state.visual_attempted=true
    _suggest_visual(room,str(activity.id),id,board)
 return serial

func _suggest_visual(room: String,class_id: String,id: String,board: Dictionary) -> void:
 if game.lecture_classes.lecture_paused(room):return
 var activity:=_ai_activity(room)
 if str(activity.get("id",""))!=class_id or activity.get("phase","")!="lesson":return
 var person:=Characters.teacher(id)
 var result:=await generate_character_exchange(person,"classroom:"+str(activity.get("course","")),activity,"",{"initiate":true,"intention":"Create a short illustration only if it clarifies the current board. Preserve the supplied educational facts.","teaching_step":board,"classroom":TeacherAI.context(activity,id,board),"current_display":Visuals.description(activity),"wants_visual":true,"defer_record":true,"_valid":func():return int(game.lecture_classes._stage(activity).get("index",-1))==int(board.get("index",-1))})
 if result.is_empty() or result.get("cancelled",false):return
 var plan: Dictionary=result.get("plan",{})
 var live: Dictionary=game.lecture_classes.classes.get(room,{})
 var applied: bool=not live.is_empty() and not live.has("visual_playback") and live.get("id","")==class_id and live.get("phase","")=="lesson" and plan.get("action")!=null and Visuals.apply(live,plan.action,game.lecture_classes._now())
 result.prepared.extra.executed_action={"action":"visual_plan","succeeded":applied}
 character_interaction.record(result,applied)
 if applied:
  game.lecture_classes._publish()
  present_class_reaction(room,id,str(result.line),2)

## Prefer standing beyond the slide's horizontal edge. Use normal walking
## routes; a blocked candidate must never teleport or claim movement.
func _stand_beside_slide(room: String,id: String,key: String) -> bool:
 var surface: Node3D=_lecture_stroke_board(room) as Node3D
 var model: Node3D=_moving_teacher(room)
 if room not in LECTURE_ROOMS or not is_instance_valid(surface) or not is_instance_valid(model):return false
 var half_width: float=float(surface.writing_size.x)*.5
 var local:=surface.to_local(model.global_position)
 if absf(local.x)>=half_width+.18:return true
 var current: Dictionary=classroom_routes.get(room,{})
 if str(current.get("key","")).begins_with("lecture:slide-side:") and current.get("phase","") in ["out","hold"]:return true
 var center: Vector3=game.campus.registry.vector(game.campus.registry.get_room(room).center)
 var right:=surface.global_basis.x.normalized()
 var toward:=surface.global_basis.z.normalized()
 if toward.dot(center-surface.global_position)<0.:toward=-toward
 var nearest:=1. if local.x>=0. else -1.
 for side in [nearest,-nearest]:
  var goal:=surface.global_position+right*float(side)*(half_width+.42)+toward*.95
  goal.y=model.global_position.y
  if not game.campus.registry.room_contains(room,goal):continue
  if _request_classroom_route(room,id,"lecture:slide-side:"+key,goal,0.):
   _debug_event(room,"slide_teacher_route",{"goal":goal,"slide_id":key,"accepted":true})
   return true
 _debug_event(room,"slide_teacher_route",{"slide_id":key,"accepted":false,"reason":"No collision-free standing position beside the slide."})
 return false

func _request_classroom_route(room: String,id: String,key: String,goal: Vector3,stand_off: float,peer: int=0,until: int=0) -> bool:
 if not multiplayer.is_server() or classroom_route_seen.get(room,"")==key:return false
 var lab_room:=room in ["ac_lab","dc_lab"]
 if room not in LECTURE_ROOMS and not (lab_room and key.begins_with("board:") and not lab_routes.has(room)):return false
 var activity:=_ai_activity(room)
 var model: Node3D=_moving_teacher(room)
 if not is_instance_valid(model) or activity.get("phase","")!="lesson" or str(activity.get("teacher",""))!=id or not goal.is_finite():return false
 var previous: Dictionary=classroom_routes.get(room,{})
 if lab_room and previous.is_empty():classroom_homes[room]=model.global_position
 if str(previous.get("key","")).begins_with("conversation:"):return false
 var floor_target:=Vector3(goal.x,model.global_position.y,goal.z)
 var path: Array[Vector3]=ClassroomRoute.plan(game,room,model.global_position,floor_target,stand_off)
 if path.is_empty() or (key.begins_with("conversation:") and path.back().distance_to(floor_target)>stand_off+.75):return false
 if key.begins_with("board:"):
  if not game.campus.registry.room_contains(room,floor_target) or not ClassroomRoute.clear_step(game,path.back(),floor_target):return false
  if path.back().distance_to(floor_target)>.001:path.append(floor_target)
 classroom_route_seen[room]=key
 classroom_routes[room]={"key":key,"class_id":str(activity.get("id","")),"teacher":id,"path":path,"index":0,"phase":"out","peer":peer,"until":until}
 return true

func _approach_in_lab(room: String,model: Node3D,goal: Vector3) -> bool:
 if room not in ["ac_lab","dc_lab"] or lab_routes.has(room) or classroom_routes.has(room) or not goal.is_finite() or not game.campus.registry.room_contains(room,goal):return false
 var home:=model.global_position
 var floor_target:=Vector3(goal.x,home.y,goal.z)
 var path:=ClassroomRoute.plan(game,room,home,floor_target,1.6)
 if path.is_empty() or path.back().distance_to(floor_target)>2.35:return false
 var return_path:=path.duplicate()
 return_path.reverse()
 return_path.append(home)
 lab_routes[room]={"path":path,"index":0,"departing":false,"return_path":return_path}
 return true

func _return_classroom_teacher(room: String) -> void:
 var model: Node3D=_moving_teacher(room)
 if not is_instance_valid(model) or not classroom_homes.has(room):classroom_routes.erase(room);return
 var path: Array[Vector3]=ClassroomRoute.plan(game,room,model.global_position,classroom_homes[room],0.0)
 if path.is_empty():classroom_routes.erase(room);return
 if ClassroomRoute.clear_step(game,path.back(),classroom_homes[room]):path.append(classroom_homes[room])
 classroom_routes[room]={"path":path,"index":0,"phase":"return","key":"","class_id":"","teacher":str(model.get_meta("faculty_id","")),"peer":0,"until":0}

func _next_classroom_group(room: String,activity: Dictionary,state: Dictionary,event_key: String) -> bool:
 var visit: Dictionary=classroom_group_visits.get(room,{})
 if str(visit.get("event",""))!=event_key:visit={"event":event_key,"visited":[]}
 var visited: Array=visit.visited
 var round: Variant=state.get("round")
 if round==null or not is_instance_valid(round):return false
 for team in state.shared.group_labels:
  if team in visited:continue
  visited.append(team);visit.visited=visited;classroom_group_visits[room]=visit
  for identity in round.present:
   if str(state.shared.groups.get(identity,""))!=str(team):continue
   var peer:=int(activity.get("students",{}).get(identity,{}).get("peer",0))
   var point: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
   if peer<=0 or not game.session.roster.has(peer) or not point.is_finite() or not game.lecture_classes._inside(peer,room):continue
   _request_classroom_route(room,str(activity.teacher),"event:"+event_key+":group:"+str(team),point,1.8,peer)
   if classroom_routes.has(room):return true
 classroom_route_seen[room]="event:"+event_key
 return false

func _step_classroom_routes(delta: float) -> void:
 if not multiplayer.is_server():
  for room in classroom_remote:
   var remote_model:=_moving_teacher(room)
   if is_instance_valid(remote_model) and not lab_routes.get(room,{}).get("departing",false):
    remote_model.global_position=remote_model.global_position.lerp(classroom_remote[room],minf(1.0,delta*8.0))
  return
 var events: Node=game.lecture_classes.classroom_events
 var events_enabled: bool=is_instance_valid(events) and events.enabled
 classroom_motion_clock+=delta
 if classroom_motion_clock>=.2:
  classroom_motion_clock=0.0
  for room in lecture_models.keys()+["ac_lab","dc_lab"]:
   var published:=_moving_teacher(room)
   if not is_instance_valid(published):continue
   classroom_motion_seq[room]=int(classroom_motion_seq.get(room,0))+1
   for recipient in game.session.roster:
    if int(recipient)!=multiplayer.get_unique_id() and game.session.peer_connected_now(int(recipient)):_classroom_teacher_motion.rpc_id(int(recipient),room,str(published.get_meta("faculty_id","")),published.global_position,published.rotation.y,int(classroom_motion_seq[room]))
 var route_rooms: Array=lecture_models.keys()
 for lab_room in ["ac_lab","dc_lab"]:
  if classroom_routes.has(lab_room) and not lab_routes.has(lab_room):route_rooms.append(lab_room)
 for room in route_rooms:
  var model: Node3D=_moving_teacher(room)
  if not is_instance_valid(model) or game.lecture_classes.lecture_paused(room):continue
  var activity:=_ai_activity(room)
  var state: Dictionary=events.service.rooms.get(room,{}) if events_enabled and is_instance_valid(events.service) else {}
  var round: Variant=state.get("round")
  var event_key: String=str(activity.get("id",""))+":"+str(round.event_id) if round!=null and is_instance_valid(round) and not round.closed else ""
  if classroom_group_visits.has(room) and str(classroom_group_visits[room].get("event",""))!=event_key:classroom_group_visits.erase(room)
  var route: Dictionary=classroom_routes.get(room,{})
  if str(route.get("key","")).begins_with("board:") and lesson_question_active(room) and not _question_visual_drawing(room,str(route.key).trim_prefix("board:")):continue
  var valid: bool=activity.get("phase","")=="lesson" and str(activity.get("teacher",""))==str(model.get_meta("faculty_id",""))
  if not route.is_empty() and str(route.get("phase",""))!="return":
   var peer:=int(route.get("peer",0))
   if not valid or str(route.get("class_id",""))!=str(activity.get("id","")) or (peer>0 and (not game.session.roster.has(peer) or not game.lecture_classes._inside(peer,room))) or (str(route.key).begins_with("event:") and (event_key.is_empty() or not str(route.key).begins_with("event:"+event_key))) or (int(route.get("until",0))>0 and Time.get_ticks_msec()>=int(route.until)):
    _return_classroom_teacher(room);route=classroom_routes.get(room,{})
  if route.is_empty() and valid and not event_key.is_empty() and not classroom_route_seen.get(room,"")=="event:"+event_key:
   var mode:=str(round.mode)
   if mode=="board" and game.lecture_classes.signs.has(room):
    var board: Node3D=game.lecture_classes.signs[room].board
    if is_instance_valid(board):_request_classroom_route(room,str(activity.teacher),"event:"+event_key,board.global_position,1.5)
   elif mode=="group":
    _next_classroom_group(room,activity,state,event_key)
  route=classroom_routes.get(room,{})
  if route.is_empty():continue
  if str(route.phase)=="hold":
   if str(route.key).begins_with("board:") and event_key.is_empty():
    var lecture_state: Dictionary=game.school.activity if str(game.school.assessment_id)==str(activity.get("id","")) else game.lecture_classes.classes.get(room,{})
    var note: Dictionary=lecture_state.get("lecture_board_note",{})
    if not note.is_empty() and int(note.get("segment",-1))==int(lecture_state.get("lecture_segment",0)):
     if note.has("paused_at") or Time.get_unix_time_from_system()<float(note.get("finish_at",0.)):continue
     # Stay near the explanation instead of walking back and forth after
     # every object. Face the class once the marker has finished moving.
     if not attention.has(room):
      var center: Vector3=game.campus.registry.vector(game.campus.registry.get_room(room).center)
      var facing:=center-model.global_position
      model.rotation.y=lerp_angle(model.rotation.y,atan2(facing.x,facing.z),minf(delta*4.,1.))
     continue
   if str(route.key).begins_with("lecture:") and not attention.has(room):
    var classroom_center: Vector3 = game.campus.registry.vector(game.campus.registry.get_room(room).center)
    var toward_students := classroom_center - model.global_position
    model.rotation.y = lerp_angle(model.rotation.y, atan2(toward_students.x,toward_students.z), minf(delta*4.0,1.0))
   if not event_key.is_empty() and str(route.key).begins_with("event:"+event_key) and str(route.key).contains(":group:"):
    if not route.has("group_hold_until"):
     route.group_hold_until=Time.get_ticks_msec()+4500;classroom_routes[room]=route
    if Time.get_ticks_msec()>=int(route.group_hold_until):
     if _next_classroom_group(room,activity,state,event_key):continue
     _return_classroom_teacher(room);continue
    else:continue
   if not event_key.is_empty() and str(route.key).begins_with("event:"+event_key):continue
   if str(route.key).begins_with("lecture:slide-side:") and _lecture_host_state(room).get("lecture_presentation_slide",{}).get("automatic",false):continue
   if int(route.get("until",0))>Time.get_ticks_msec():continue
   _return_classroom_teacher(room);route=classroom_routes.get(room,{})
   if route.is_empty():continue
  var path: Array[Vector3]=route.path
  var index:=int(route.index)
  if index>=path.size():
   if str(route.phase)=="return":classroom_routes.erase(room)
   else:route.phase="hold";classroom_routes[room]=route
   continue
  var target: Vector3=path[index]
  var offset:=target-model.global_position;offset.y=0
  if offset.length()<.08:route.index=index+1;classroom_routes[room]=route;continue
  var next:=model.global_position+offset.normalized()*minf(offset.length(),delta*float(model.get_meta("classroom_walk_speed",.8)))
  if not ClassroomRoute.clear_step(game,model.global_position,next):
   if str(route.phase)=="return":classroom_routes.erase(room)
   else:_return_classroom_teacher(room)
   continue
  model.global_position=next;model.rotation.y=lerp_angle(model.rotation.y,atan2(offset.x,offset.z),minf(delta*6.0,1.0))
  classroom_routes[room]=route

func _animate_lecture_movement() -> void:
 for room in lecture_models.keys()+["ac_lab","dc_lab"]:
  if room in ["ac_lab","dc_lab"]:
   # Entry/exit routes animate themselves. Board routes use this shared
   # motion pass on the host as well as on remote classroom snapshots.
   if multiplayer.is_server() and lab_routes.has(room):continue
   if not multiplayer.is_server() and (lab_routes.get(room,{}).get("departing",false) or not classroom_remote.has(room)):continue
  var model:=_moving_teacher(room)
  if not is_instance_valid(model):continue
  var previous: Vector3=classroom_last_positions.get(room,model.global_position)
  classroom_last_positions[room]=model.global_position
  # Expressions layer over locomotion later in _process. They must not keep
  # the approach's Walk animation running after the instructor stops.
  preload("res://scripts/avatar_model.gd").animate(model,previous.distance_squared_to(model.global_position)>.000009)

func _moving_teacher(room: String) -> Node3D:
 if room in ["ac_lab","dc_lab"]:
  var mount: Node3D=game.school_world.teacher if room=="ac_lab" else game.school_world.dc_instructor
  return mount.get_node_or_null("InstructorModel") as Node3D
 return lecture_models.get(room) as Node3D

@rpc("authority","call_remote","unreliable_ordered")
func _classroom_teacher_motion(room: String,id: String,position: Vector3,yaw: float,sequence: int) -> void:
 if multiplayer.get_remote_sender_id()!=1 or not position.is_finite() or not is_finite(yaw) or room not in LECTURE_ROOMS+["ac_lab","dc_lab"] or not game.campus.registry.room_contains(room,position):return
 var model:=_moving_teacher(room)
 if not is_instance_valid(model) or str(model.get_meta("faculty_id",""))!=id:return
 if sequence<=int(classroom_remote_seq.get(room,0)):return
 classroom_remote_seq[room]=sequence;classroom_remote[room]=position;model.rotation.y=yaw

func _clear_reaction_pose(room: String) -> void:
 if not reaction_pose.has(room):return
 var model: Node3D=reaction_pose[room].get("model") as Node3D
 if is_instance_valid(model):
  if model.has_meta("conversation_hand_until"):model.remove_meta("conversation_hand_until")
  CharacterMotion.express(model,"steady",1.)
 if room in LECTURE_ROOMS+["ac_lab","dc_lab"]:_debug_event(room,"gesture_reset",{"previous":reaction_pose[room].get("gesture",""),"reason":"pose_cleared"})
 reaction_pose.erase(room)

var character_inspection_exchange=preload("res://scripts/campus/ui/character_inspector_transport.gd").new()

func _build_conversation_ui() -> void:
 var layer:=CanvasLayer.new();layer.layer=31;add_child(layer)
 var wrapper:=Control.new()
 wrapper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 wrapper.mouse_filter=Control.MOUSE_FILTER_IGNORE
 layer.add_child(wrapper)
 var inspector=preload("res://scripts/campus/ui/character_inspector.gd").new()
 conversation=inspector
 wrapper.add_child(conversation)
 conversation.set_anchors_preset(Control.PRESET_CENTER)
 conversation.grow_vertical=Control.GROW_DIRECTION_BOTH
 conversation.grow_horizontal=Control.GROW_DIRECTION_BOTH
 var fit:=func():
  var viewport_size:=get_viewport().get_visible_rect().size
  var width:=minf(1100.,maxf(540.,viewport_size.x-36.))
  var height:=minf(850.,maxf(510.,viewport_size.y-36.))
  conversation.offset_left=-width*.5
  conversation.offset_right=width*.5
  conversation.offset_top=-height*.5
  conversation.offset_bottom=height*.5
 wrapper.resized.connect(fit)
 fit.call()
 inspector.configure(_character_inspection_snapshot)
 inspector.close_requested.connect(close_conversation)
 inspector.send_requested.connect(_submit_question)
 inspector.record_requested.connect(_toggle_recording)
 inspector.action_requested.connect(_conversation_choice)
 conversation_name=inspector.heading
 conversation_input=inspector.input
 conversation_text=inspector.dialogue
 conversation_scroll=inspector.conversation_scroll
 ask_button=inspector.send_button
 record_button=inspector.microphone_button
 conversation_actions=inspector.action_buttons
 voice_hint=Label.new()
 voice_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
 voice_hint.offset_top=-150.
 voice_hint.offset_bottom=-119.
 voice_hint.offset_left=-310.
 voice_hint.offset_right=310.
 voice_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
 voice_hint.add_theme_color_override("font_outline_color",Color("081a25"))
 voice_hint.add_theme_constant_override("outline_size",6)
 voice_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
 voice_hint.add_to_group("subtitle_obstacle")
 wrapper.add_child(voice_hint)
 voice_hint.hide()
func _unhandled_input(event: InputEvent) -> void:
 if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F8 and multiplayer.is_server():
  _toggle_character_debug();get_viewport().set_input_as_handled();return
 if not is_instance_valid(game) or not game.front.in_game or Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:return
 if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==game.player.keys.call_teacher):return
 var room:=str(game.campus.registry.locate(game.player.global_position))
 if room not in ["ac_lab","dc_lab"]:return
 get_viewport().set_input_as_handled()
 if _freeplay_lab_available(room):
  game.paper_ui.teacher()
  return
 game.ui.log_message("Speak to the instructor in person or raise your hand during a class activity.")
func _prune_dialogue() -> void:
 if not multiplayer.is_server():return
 character_interaction.prune_encounters(func(peer: int,stamp: Dictionary):return game.session.roster.has(peer) and voice_context_stamp_current(peer,stamp))
 for peer in manual_conversations.keys():
  if not game.session.roster.has(int(peer)):_end_manual_session(int(peer),str(manual_conversations[peer].token))
 for peer in manual_retired_nonces.keys():
  if not game.session.roster.has(int(peer)):manual_retired_nonces.erase(peer)
 for peer in last_dialogue.keys():
  if not game.session.roster.has(int(peer)):last_dialogue.erase(peer)
 for peer in classmate_voice_serials.keys():
  if not game.session.roster.has(int(peer)):classmate_voice_serials.erase(peer)
func open_conversation(room: String, student := "", class_id := "", ambient_actor := "") -> void:
 var ambient:=ambient_actor=="ms_lunch"
 var activity:=_ai_activity(room)
 var id: String="ms_lunch" if ambient else str(activity.get("teacher",""))
 var member: Dictionary=game.lecture_classes.classroom_students.visible_member(room,class_id,student) if not student.is_empty() else {}
 if ambient and not _ambient_target_current(multiplayer.get_unique_id(),room):return
 if (student.is_empty() and not Roster.has(id)) or (not student.is_empty() and member.is_empty()):return
 _cancel_recording()
 # Reopening the same hidden conversation must not invalidate its reply.
 var next_class:="" if ambient else class_id if not student.is_empty() else str(activity.get("id",""))
 var next_actor:=id if student.is_empty() else student
 if manual_detached and not manual_conversation_nonce.is_empty() and conversation_room==room and conversation_class==next_class and conversation_student==student and str(conversation.get_meta("selected_character_id",""))==next_actor and _selected_conversation_current(false):
  manual_detached=false
  _stop_voice_conversation()
  conversation.call("open_character");speech_player.subtitle_layer.show();game.release_mouse()
  return
 # Switching targets creates a new UI session and retires the old one.
 _close_manual_session()
 conversation_room=room
 conversation_student=student
 conversation_class="" if ambient else class_id if not student.is_empty() else str(activity.get("id",""))
 conversation.set_meta("selected_character_id",id if student.is_empty() else student)
 conversation.set_meta("inspection_nonce",Crypto.new().generate_random_bytes(12).hex_encode())
 conversation.set_meta("inspection_serial",0)
 conversation.set_meta("inspection_revision","")
 conversation.set_meta("inspection_snapshot",{})
 conversation.set_meta("inspection_sent",-10000)
 conversation.set_meta("inspection_received",0)
 conversation.set_meta("inspection_waiting",false)
 conversation_name.text=str(Roster.entry(id).name) if student.is_empty() else str(member.name)
 conversation_input.text=""
 record_button.visible=bool(game.host_openai.enabled) if multiplayer.is_server() else game.session.online
 conversation_actions.inspect_circuit.visible=student.is_empty() and room in ["ac_lab","dc_lab"]
 conversation_actions.evaluate_led.visible=student.is_empty() and room=="dc_lab"
 for intent in ["hand_phone","reclaim_phone"]:
  conversation_actions[intent].visible=student.is_empty() and room in ["ac_lab","dc_lab"]
 for intent in ["ready","clarify"]:
  conversation_actions[intent].visible=student.is_empty() and activity.get("ai_teaching",false) and activity.get("phase","")=="lesson"
 conversation_actions.retry_preparation.visible=multiplayer.is_server() and student.is_empty() and bool(activity.get("preparation_failed",false))
 conversation_text.text="Type a message or use the microphone to begin a conversation."
 _stop_voice_conversation()
 conversation.call("open_character");speech_player.subtitle_layer.show();game.release_mouse()
 _open_manual_session()
func close_conversation(_cancel_submitted: bool=false) -> bool:
 if not is_instance_valid(conversation) or not conversation.visible:
  if not voice_room.is_empty():_stop_voice_conversation();return true
  return false
 _cancel_recording()
 # Closing the inspector returns control to the player, not a cancellation
 # of a sent message. Goodbye ends only the interaction.
 if manual_latest_request.is_empty():
  _close_manual_session()
  conversation_room="";conversation_student="";conversation_class=""
 else:manual_detached=true
 conversation.hide();speech_player.subtitle_layer.show()
 if game.front.in_game:game.capture()
 return true
func interact(target: Node) -> bool:
 if not is_instance_valid(target):return false
 var role:=str(target.get_meta("role",""))
 if role=="ambient_npc":
  if str(target.get_meta("actor_id",""))!="ms_lunch" or not lunch.is_ancestor_of(target):return false
  var ambient_room:=str(game.campus.registry.locate(lunch.global_position))
  if not _ambient_target_current(multiplayer.get_unique_id(),ambient_room):return false
  open_conversation(ambient_room,"","","ms_lunch")
  _set_attention(ambient_room,"ms_lunch",game.player.global_position)
  return true
 if role not in ["faculty_teacher","classroom_student"]:return false
 var room:=str(target.get_meta("room",""))
 var student:=str(target.get_meta("student_id",""))
 var class_id:=str(target.get_meta("class_id",""))
 open_conversation(room,student,class_id)
 return true

func _character_inspection_snapshot() -> Dictionary:
 var reader=preload("res://scripts/campus/ui/character_inspector_snapshot.gd")
 if multiplayer.is_server():return reader.capture(self)
 if not is_instance_valid(conversation) or conversation_room.is_empty():return {}
 var now:=Time.get_ticks_msec()
 var elapsed:=now-int(conversation.get_meta("inspection_sent",-10000))
 if game.session.online and elapsed>=2000 and (not conversation.get_meta("inspection_waiting",false) or elapsed>=5000):
  var serial:=int(conversation.get_meta("inspection_serial",0))+1
  conversation.set_meta("inspection_serial",serial)
  conversation.set_meta("inspection_sent",now)
  conversation.set_meta("inspection_waiting",true)
  _request_character_inspection.rpc_id(1,conversation_room,conversation_student,conversation_class,str(conversation.get_meta("selected_character_id","")),str(conversation.get_meta("inspection_nonce","")),serial,str(conversation.get_meta("inspection_revision","")))
 var received:=int(conversation.get_meta("inspection_received",0))
 if received>0 and now-received<=8000:return conversation.get_meta("inspection_snapshot",{}).duplicate(true)
 return reader.capture(self)

@rpc("any_peer","call_remote","reliable")
func _request_character_inspection(room: String,student: String,class_id: String,selected: String,nonce: String,serial: int,known_revision: String) -> void:
 if not multiplayer.is_server() or not is_instance_valid(game):return
 if (room not in ["ac_lab","dc_lab"]+LECTURE_ROOMS and selected!="ms_lunch") or student.length()>64 or class_id.length()>160 or selected.length()>96 or known_revision.length()>64:return
 var peer:=multiplayer.get_remote_sender_id()
 if not character_inspection_exchange.allow_request(peer,Time.get_ticks_msec(),game.session.roster,serial,nonce):return
 var snapshot:=preload("res://scripts/campus/ui/character_inspector_snapshot.gd").for_peer(self,peer,room,student,class_id,selected)
 var packet:=preload("res://scripts/campus/ui/character_inspector_transport.gd").public_packet(snapshot,known_revision,nonce,serial)
 if game.session.online and game.session.peer_connected_now(peer):_receive_character_inspection.rpc_id(peer,packet)

@rpc("authority","call_remote","reliable")
func _receive_character_inspection(packet: Dictionary) -> void:
 if multiplayer.is_server() or multiplayer.get_remote_sender_id()!=1:return
 if not is_instance_valid(conversation) or not conversation.visible or conversation_room.is_empty():return
 var accepted:=preload("res://scripts/campus/ui/character_inspector_transport.gd").accept_packet(packet,str(conversation.get_meta("inspection_nonce","")),int(conversation.get_meta("inspection_serial",0)),str(conversation.get_meta("selected_character_id","")),conversation.get_meta("inspection_snapshot",{}),str(conversation.get_meta("inspection_revision","")))
 if accepted.is_empty():return
 conversation.set_meta("inspection_snapshot",accepted.snapshot)
 conversation.set_meta("inspection_revision",accepted.revision)
 conversation.set_meta("inspection_received",Time.get_ticks_msec())
 conversation.set_meta("inspection_waiting",false)
 conversation.call("apply_snapshot",accepted.snapshot)

func invite_question(room: String,id: String,peer: int,class_id: String) -> void:
 if not multiplayer.is_server() or not game.lecture_classes._inside(peer,room):return
 var activity:=_ai_activity(room)
 var identity:=str(game.school.identities.get(peer,""))
 if str(activity.get("id",""))!=class_id or str(activity.get("teacher",""))!=id or identity.is_empty():return
 var now:=Time.get_ticks_msec()
 var invitation:={"room":room,"class_id":class_id,"identity":identity,"until":now+90000,"hard_until":now+180000,"waiting":true,"phase":"acknowledging"}
 voice_invitations[peer]=invitation
 _set_hand_hold(room,true)
 _publish_attention(room,id,game.lecture_classes._position(peer))
 _debug_event(room,"hand_invitation_started",{"peer":peer,"class_id":class_id})
 var guard:=func():return is_same(voice_invitations.get(peer,{}),invitation) and int(invitation.until)>Time.get_ticks_msec() and str(_ai_activity(room).get("id",""))==class_id
 var fallback:="Yeah, what's up?" if id=="mr_bro" else "Go ahead. What's your question?"
 var serial: int=await _announce_character(room,id,activity,identity,"You have noticed this student raising their hand. Invite their question in your own manner.",fallback,3,{"official_communication":true,"_valid":guard})
 while guard.call() and invitation.phase=="acknowledging" and serial>0 and is_instance_valid(speech_player) and speech_player.has_utterance(room,serial):
  await get_tree().create_timer(.1).timeout
 if not guard.call() or invitation.phase!="acknowledging":return
 invitation.phase="waiting"
 invitation.until=Time.get_ticks_msec()+30000
 _debug_event(room,"hand_invitation_waiting",{"peer":peer,"class_id":class_id,"timeout_ms":30000})
 if peer==multiplayer.get_unique_id():_question_invited(room,class_id)
 elif game.session.online and game.session.peer_connected_now(peer):_question_invited.rpc_id(peer,room,class_id)

func _set_hand_hold(room: String,held: bool) -> void:
 # An expiring hand invitation cannot release a visual response still in flight.
 var state:=_lecture_host_state(room)
 held=held or state.has("question_visual_transaction") or (state.get("presentation_annotation_busy",false) and not state.get("presentation_annotation_concurrent",false)) or room in ai_busy.values() or _lecture_recording_pending(room) or questions.any(func(entry: Dictionary):return entry.get("room")==room and not entry.has("student"))
 if is_instance_valid(speech_player):speech_player.set_interruption_hold(room,held)
 if game.session.online and multiplayer.is_server():
  for peer in _voice_recipients(room):_voice_hand_hold.rpc_id(peer,room,held)

@rpc("authority","call_remote","reliable")
func _voice_hand_hold(room: String,held: bool) -> void:
 if is_instance_valid(speech_player):speech_player.set_interruption_hold(room,held)

@rpc("authority","call_remote","reliable")
func _question_invited(room: String,class_id: String) -> void:
 if str(_ai_activity(room).get("id",""))!=class_id:return
 if not multiplayer.is_server():voice_invitations[multiplayer.get_unique_id()]={"room":room,"class_id":class_id,"until":Time.get_ticks_msec()+30000}
 # Normal chat is also available during this invitation; do not force a modal.
 if not _start_voice_conversation(room,true) and is_instance_valid(voice_hint):
  voice_hint.text="Your turn: use the microphone or local chat. Press J to cancel.";voice_hint.show()

func _start_voice_conversation(room: String,invited: bool,student := "",class_id := "") -> bool:
 if not is_instance_valid(natural_voice) or recording or not game.client_preferences.values.teacher_automatic_conversation:return false
 for target in voice_candidates(multiplayer.get_unique_id()):
  if target.room==room and str(target.get("student",""))==student and (student.is_empty() or target.class_id==class_id):
   target.invited=invited
   voice_invited=invited
   return natural_voice.force_target(target)
 return false

func _stop_voice_conversation() -> void:
 if is_instance_valid(natural_voice):natural_voice.cancel_current()
 voice_room="";voice_class="";voice_student=""
 if is_instance_valid(voice_hint):voice_hint.hide()

func _voice_conversation_step() -> void:
 # A detached turn remains valid only while its original NPC/session exists.
 if manual_detached and not manual_conversation_nonce.is_empty():
  if not game.front.in_game or not _selected_conversation_current(false) or game.campus.registry.locate(game.player.global_position)!=conversation_room:
   _close_manual_session()
   conversation_room="";conversation_student="";conversation_class=""

func _consume_voice_capture() -> void:
 # Compatibility for test harnesses: only the shared service may consume the device.
 if is_instance_valid(shared_microphone):shared_microphone._process(0.0)

func _selected_conversation_current(require_visible: bool=true) -> bool:
 if conversation_room.is_empty() or not is_instance_valid(conversation) or (require_visible and not conversation.visible):return false
 var selected:=str(conversation.get_meta("selected_character_id",""))
 var activity:=_ai_activity(conversation_room)
 if selected!="ms_lunch" and game.lecture_classes.lecture_paused(conversation_room):return false
 if selected=="ms_lunch":return conversation_student.is_empty() and conversation_class.is_empty() and _ambient_target_current(multiplayer.get_unique_id(),conversation_room)
 if conversation_student.is_empty():return not selected.is_empty() and Roster.has(selected) and str(activity.get("teacher",""))==selected and str(activity.get("id",""))==conversation_class
 if selected!=conversation_student or str(activity.get("id",""))!=conversation_class:return false
 return not game.lecture_classes.classroom_students.visible_member(conversation_room,conversation_class,conversation_student).is_empty()

func _require_selected_conversation() -> bool:
 if _selected_conversation_current():return true
 _cancel_recording()
 _close_manual_session()
 if is_instance_valid(conversation):
  conversation.call("apply_snapshot",{})
  conversation_text.text="This character is no longer available here. Close the panel and select them again."
 return false

func _conversation_choice(intent: String) -> void:
 if conversation_room.is_empty():return
 if intent=="bye":close_conversation(true);return
 if not _require_selected_conversation():return
 if intent=="chat":conversation_input.grab_focus();return
 if intent=="retry_preparation":
  if retry_lecture_preparation(conversation_room,conversation_class):conversation_text.text="Class preparation is being retried."
  return
 var selected:=str(conversation.get_meta("selected_character_id",""))
 if intent in ["ready","clarify"]:
  if multiplayer.is_server():_lesson_feedback(multiplayer.get_unique_id(),conversation_room,intent,selected,conversation_class)
  elif game.session.online:_send_lesson_feedback.rpc_id(1,conversation_room,intent,selected,conversation_class)
  return
 if intent=="help":
  conversation_input.text="Can you help me with the current topic?"
  _submit_question()
  return
 var phone_id: String=game.smartphones.selected() if intent=="hand_phone" else ""
 if multiplayer.is_server():_dialogue_request(multiplayer.get_unique_id(),conversation_room,intent,phone_id,selected,conversation_class)
 elif game.session.online:_ask.rpc_id(1,conversation_room,intent,phone_id,selected,conversation_class)
@rpc("any_peer","call_remote","reliable")
func _send_lesson_feedback(room: String,signal_name: String,expected_teacher: String,expected_class: String) -> void:
 if multiplayer.is_server() and _valid_selected_target(expected_teacher,expected_class):_lesson_feedback(multiplayer.get_remote_sender_id(),room,signal_name,expected_teacher,expected_class)
func _lesson_feedback(peer: int,room: String,signal_name: String,expected_teacher: String="",expected_class: String="") -> void:
 if signal_name not in ["ready","clarify"] or not game.session.roster.has(peer):return
 var activity:=_ai_activity(room)
 if not _matches_selected_target(activity,expected_teacher,expected_class):return
 if activity.get("phase","")!="lesson" or not activity.get("ai_teaching",false) or not game.lecture_classes._inside(peer,room):return
 var school: Node=game.school
 var token:=str(school.identities.get(peer,""))
 var formal: bool=not game.lecture_classes.classes.has(room)
 var state: Dictionary=school.activity if formal else activity
 var students: Dictionary=school.class_students if formal else state.get("students",{})
 var present: Array[String]=[]
 for participant in game.session.roster:
  var identity:=str(school.identities.get(participant,""))
  if not identity.is_empty() and students.has(identity) and game.lecture_classes._inside(int(participant),room):present.append(identity)
 if token not in present:return
 var board: Dictionary=school.teaching_stage() if formal else game.lecture_classes._stage(state)
 var step: Dictionary=board.get("teaching_step",{})
 var class_id:=str(activity.get("id",""))
 var presentation: Dictionary=school.presentation if formal else state.get("teaching",{})
 var dynamic:=ClassLessonPlan.coverage_driven(state,presentation)
 var feedback: Dictionary={}
 if dynamic:
  var prompt: Dictionary=state.get("lecture_check_prompt",{})
  if not board.get("awaiting_answer",false) or int(state.get("lecture_answer_until",0))<=Time.get_ticks_msec() or int(prompt.get("segment",-1))!=int(board.get("index",0)) or str(prompt.get("line","")).is_empty():return
  feedback=lesson_feedback.get_or_add(class_id,{})
  var serial:=int(state.get("lecture_action_serial",0))
  if int(feedback.get("question_serial",-1))!=serial or int(feedback.get("segment",-1))!=int(board.get("index",0)):feedback.clear()
  var understanding: Dictionary=feedback.get_or_add("understanding",{})
  if understanding.get(token,"")==signal_name:return
  understanding[token]=signal_name
  feedback.question_serial=serial;feedback.segment=int(board.get("index",0));feedback.prompt=str(prompt.line)
  feedback.revisit=understanding.values().has("clarify")
  ClassLessonPlan.record_understanding(state,prompt,understanding.values())
  _debug_event(room,"objective_feedback",{"objective_ids":prompt.get("objective_ids",[]),"ready":understanding.values().count("ready"),"clarify":understanding.values().count("clarify")})
  board.clarification_prompt=prompt.line
 else:
  if step.get("key")!="check":return
  feedback=lesson_feedback.get_or_add(class_id,{})
  var duration: float=school.teaching_seconds if formal else game.lecture_classes.lesson_duration(state)
  var elapsed: float=duration-(float(school.remaining) if formal else maxf(0.0,float(state.deadline)-game.lecture_classes._now()))
  var advance_by:=AdaptiveLesson.pacing_signal(feedback,token,signal_name,elapsed,duration,present,step)
  if signal_name=="clarify":feedback.revisit=true
  if not state.get("ai_waiting",false) and advance_by>0.0:
   if formal:school.remaining-=advance_by
   else:state.deadline-=advance_by
 var response:="I'll try another explanation." if signal_name=="clarify" else "Readiness noted."
 var teacher:=str(activity.get("teacher",""))
 var question_serial:=int(state.get("lecture_action_serial",0))
 var valid:=func():return str(game.school.identities.get(peer,""))==token and _ai_activity(room).get("id","")==class_id and _ai_activity(room).get("teacher","")==teacher and _ai_activity(room).get("phase","")=="lesson" and (not dynamic or int(state.get("lecture_action_serial",0))==question_serial)
 var result:=await generate_character_exchange(Characters.teacher(teacher),token,activity,"I'm still confused by that step." if signal_name=="clarify" else "I'm ready for the next step.",{"teaching_step":board,"executed_action":{"action":"lesson_feedback","signal":signal_name,"received":true},"intention":"Acknowledge this verified feedback in your own voice. If clarification is requested, address the actual confusing idea with a concise different explanation or ask which part is unclear. Do not repeat the preceding narration or restart the lecture. The lesson progression remains host controlled.","_valid":valid})
 if result.is_empty() or result.get("cancelled",false) or not bool(valid.call()):return
 response=str(result.line)
 if peer==multiplayer.get_unique_id():_dialogue_reply(room,teacher,response)
 elif game.session.online and game.session.peer_connected_now(peer):_dialogue_reply.rpc_id(peer,room,teacher,response)
func _submit_question() -> void:
 var question:=conversation_input.text.strip_edges()
 if conversation_room.is_empty() or question.is_empty():return
 if not _require_selected_conversation():return
 conversation_input.clear()
 conversation_text.text="You: "+question+"\n\nWaiting for a reply…"
 conversation_scroll.set_deferred("scroll_vertical", 100000)
 _send_manual_question(question)
func _toggle_recording() -> void:
 if recording:
  if record_release_at==0:
   record_release_at=Time.get_ticks_msec()
   record_button.text="Finishing recording…"
  return
 if conversation_room.is_empty() or not is_instance_valid(shared_microphone):return
 if not _require_selected_conversation():return
 if game.client_preferences.values.get("microphone_muted",false) or game.client_preferences.values.get("microphone_mode","")=="muted":conversation_text.text="Unmute your microphone in Audio settings first.";return
 if is_instance_valid(game.get("smartphones")) and game.smartphones.comm.local_call.get("state","")=="active":conversation_text.text="End your private phone call before recording an NPC question.";return
 shared_microphone.configure(game.client_preferences.values)
 record_samples.clear();recording=true;record_release_at=0;record_started=Time.get_ticks_msec();manual_mic_signal=false;manual_record_epoch=-1
 shared_microphone.subscribe("manual_teacher_question",true)
 if shared_microphone.diagnostic.get("stage","") in ["failed","no_frames"]:shared_microphone.retry_capture()
 if not shared_microphone.is_active() and not shared_microphone.is_starting():
  var reason:=str(shared_microphone.diagnostic.get("reason","Microphone capture could not start."))
  _cancel_recording();conversation_text.text=reason;return
 record_button.text="Stop and send recording"
 conversation_text.text="Recording this question. Stopping sends it to the host's AI service."
 if is_instance_valid(natural_voice):natural_voice.show_listening(_manual_debug_target(),true)

func _manual_capture_packet(pcm: PackedByteArray,_activity: Dictionary) -> void:
 if not recording:return
 if get_tree().paused or game.front.screen.visible:_cancel_recording();return
 if game.client_preferences.values.get("microphone_muted",false):_cancel_recording();return
 if record_samples.size()+pcm.size()>5760000:_finish_recording.call_deferred();return
 if manual_record_epoch<0:manual_record_epoch=int(shared_microphone.capture_epoch)
 if manual_record_epoch!=int(shared_microphone.capture_epoch):
  _cancel_recording();conversation_text.text="The input device restarted. Record your question again.";return
 record_samples.append_array(pcm)
 if not manual_mic_signal and preload("res://scripts/campus/voice/npc_voice_router.gd").usable_input(_activity):
  manual_mic_signal=true
  if is_instance_valid(natural_voice):natural_voice.show_listening(_manual_debug_target(),true,true)

func _record_step() -> void:
 if recording and (not conversation.visible or get_tree().paused or game.front.screen.visible or game.client_preferences.values.get("microphone_muted",false) or game.client_preferences.values.get("microphone_mode","")=="muted"):_cancel_recording()
 if recording and (not is_instance_valid(shared_microphone) or (not shared_microphone.is_active() and not shared_microphone.is_starting())):
  var reason: String=str(shared_microphone.diagnostic.get("reason","Microphone capture stopped. Check the selected input device.")) if is_instance_valid(shared_microphone) else "Microphone capture is unavailable."
  _cancel_recording();conversation_text.text=reason
 if recording and is_instance_valid(game.get("smartphones")) and game.smartphones.comm.local_call.get("state","")=="active":
  _cancel_recording();conversation_text.text="NPC recording stopped for your private phone call."
 if recording and is_instance_valid(shared_microphone) and Time.get_ticks_msec()-record_started>2000 and int(shared_microphone.diagnostic.get("frames_received",0))==0:
  conversation_text.text=str(shared_microphone.diagnostic.get("reason","No microphone frames received. Check the selected device and microphone permission."))

 if recording and record_release_at>0 and Time.get_ticks_msec()-record_release_at>=240 and (Time.get_ticks_msec()-record_release_at>=650 or shared_microphone.queued_audio_seconds()<=.08):
  _finish_recording()

func _cancel_recording() -> void:
 if recording and is_instance_valid(natural_voice):natural_voice.clear_hearing()
 recording=false;record_release_at=0;record_samples.clear();manual_mic_signal=false
 if is_instance_valid(shared_microphone):shared_microphone.subscribe("manual_teacher_question",false)
 record_player=null
 if is_instance_valid(record_button):record_button.text="Mic"
func _finish_recording() -> void:
 if not recording:return
 shared_microphone.drain_pending()
 if not recording:return
 if manual_record_epoch>=0 and manual_record_epoch!=int(shared_microphone.capture_epoch):
  _cancel_recording();conversation_text.text="The input device restarted. Record your question again.";return
 var samples:=record_samples.duplicate()
 var capture_status: Dictionary=shared_microphone.diagnostic.duplicate()
 if is_instance_valid(natural_voice):
  natural_voice.diagnostic.capture_duration_ms=Time.get_ticks_msec()-record_started
  natural_voice.diagnostic.release_tail_ms=Time.get_ticks_msec()-record_release_at if record_release_at>0 else 0
  natural_voice.diagnostic.pcm_duration_ms=float(samples.size())/32.
 _cancel_recording()
 if not _require_selected_conversation():return
 if samples.size()<4800:
  conversation_text.text=str(capture_status.get("reason","Microphone capture did not receive audio.")) if int(capture_status.get("frames_received",0))==0 else "The recording was too short. Record at least a short sentence before sending."
  if is_instance_valid(natural_voice):natural_voice.show_hearing(_manual_debug_target(),"Speech not recognized: recording too short",5000,true)
  return
 var signal_stats: Dictionary=shared_microphone.processor.InspectPcm16(samples)
 if not signal_stats.get("has_signal",false):
  conversation_text.text="No usable microphone signal. Check input level and hardware mute."
  if is_instance_valid(natural_voice):natural_voice.show_hearing(_manual_debug_target(),"Speech not recognized: no usable signal",5000,true)
  return
 conversation_text.text="Listening to your question…"
 if is_instance_valid(natural_voice):natural_voice.show_hearing(_manual_debug_target(),"Transcribing…",30000,true)
 _send_voice_question(conversation_room,TeacherAI.wav_16k(samples),conversation_student,conversation_class,str(conversation.get_meta("selected_character_id","")))

func _send_voice_question(room: String,wav: PackedByteArray,student: String,class_id: String,expected_teacher: String="") -> void:
 if not manual_conversation_nonce.is_empty():
  var selected:=str(conversation.get_meta("selected_character_id",""))
  if room==conversation_room and student==conversation_student and class_id==conversation_class and (not student.is_empty() or expected_teacher==selected):_send_manual_question(wav)
  return
 if not student.is_empty():_send_classmate_question(room,class_id,student,wav)
 elif multiplayer.is_server():_speech_question_request(multiplayer.get_unique_id(),room,wav,expected_teacher,class_id)
 elif game.session.online and _valid_selected_target(expected_teacher,class_id):_ask_speech.rpc_id(1,room,wav,expected_teacher,class_id)

# A UI selection is a distinct conversation even when the same NPC is opened
# again. Reliable ordered RPCs carry one nonce and increasing turn IDs; a
# duplicate upload cannot enter the queue or bill transcription a second time.
func _open_manual_session() -> void:
 manual_conversation_nonce=Crypto.new().generate_random_bytes(16).hex_encode()
 manual_turn_serial=0;manual_latest_request="";manual_detached=false
 var actor:=str(conversation.get_meta("selected_character_id",""))
 if multiplayer.is_server():_begin_manual_session(multiplayer.get_unique_id(),conversation_room,conversation_class,conversation_student,actor,manual_conversation_nonce)
 elif game.session.online:_begin_manual_conversation.rpc_id(1,conversation_room,conversation_class,conversation_student,actor,manual_conversation_nonce)

func _close_manual_session() -> void:
 _reset_manual_reveal()
 var nonce:=manual_conversation_nonce
 manual_conversation_nonce="";manual_turn_serial=0;manual_latest_request="";manual_detached=false
 if nonce.is_empty():return
 if not is_instance_valid(game):return
 if multiplayer.is_server():_end_manual_session(multiplayer.get_unique_id(),nonce)
 elif game.session.online:_end_manual_conversation.rpc_id(1,nonce)

func _send_manual_question(content: Variant) -> void:
 if not _selected_conversation_current():
  conversation_text.text="This NPC is no longer available. Select them again.";return
 if manual_conversation_nonce.is_empty():_open_manual_session()
 _reset_manual_reveal()
 manual_turn_serial+=1
 manual_latest_request=manual_conversation_nonce+":"+str(manual_turn_serial)
 sent_manual_turns[manual_latest_request]=Time.get_ticks_msec()+300000
 while sent_manual_turns.size()>128:sent_manual_turns.erase(sent_manual_turns.keys()[0])
 if multiplayer.is_server():_submit_manual_request(multiplayer.get_unique_id(),manual_conversation_nonce,manual_turn_serial,manual_latest_request,content)
 elif game.session.online:_manual_question.rpc_id(1,manual_conversation_nonce,manual_turn_serial,manual_latest_request,content)

@rpc("any_peer","call_remote","reliable")
func _begin_manual_conversation(room: String,class_id: String,student: String,actor: String,nonce: String) -> void:
 if multiplayer.is_server():_begin_manual_session(multiplayer.get_remote_sender_id(),room,class_id,student,actor,nonce)

@rpc("any_peer","call_remote","reliable")
func _end_manual_conversation(nonce: String) -> void:
 if multiplayer.is_server():_end_manual_session(multiplayer.get_remote_sender_id(),nonce)

@rpc("any_peer","call_remote","reliable")
func _manual_question(nonce: String,turn: int,request_id: String,content: Variant) -> void:
 if multiplayer.is_server():_submit_manual_request(multiplayer.get_remote_sender_id(),nonce,turn,request_id,content)

func _submit_manual_request(peer: int,nonce: String,turn: int,request_id: String,content: Variant) -> void:
 var previous: Dictionary=manual_conversations.get(peer,{})
 # Reliable RPC duplicates must never overwrite the result of an accepted turn.
 if str(previous.get("token",""))==nonce and turn<=int(previous.get("last_turn",0)):return
 if _manual_question_request(peer,nonce,turn,request_id,content):return
 if peer==multiplayer.get_unique_id():_manual_request_rejected(nonce,request_id)
 elif game.session.online and game.session.peer_connected_now(peer):_manual_request_rejected.rpc_id(peer,nonce,request_id)

@rpc("authority","call_remote","reliable")
func _manual_request_rejected(nonce: String,request_id: String) -> void:
 if nonce!=manual_conversation_nonce or request_id!=manual_latest_request:return
 _close_manual_session()
 if is_instance_valid(conversation_text):conversation_text.text="The host could not accept this question. Send it again to start a fresh conversation."

func _ambient_target_current(peer: int,room: String,max_range: float=4.5) -> bool:
 if not is_instance_valid(game) or not is_instance_valid(lunch) or not lunch.visible:return false
 if not game.session.roster.has(peer) or str(game.school.identities.get(peer,"")).is_empty():return false
 var position: Vector3=game.lecture_classes._position(peer)
 if not position.is_finite() or game.campus.registry.locate(position)!=room or game.campus.registry.locate(lunch.global_position)!=room:return false
 return position.distance_to(lunch.global_position)<=max_range and _voice_visible(peer,lunch)

# Immutable host-side identity of a turn. A class ID alone is insufficient:
# an unattended lecture can resume with the same ID but a new generation.
func voice_context_stamp(peer: int,room: String,ambient: bool=false) -> Dictionary:
 var activity: Dictionary={} if ambient else _ai_activity(room)
 return {"epoch":character_epoch,"host":str(game.school.local_identity),"identity":str(game.school.identities.get(peer,"")),"room":room,"ambient":ambient,"class_id":str(activity.get("id","")),"phase":str(activity.get("phase","")),"generation":int(activity.get("_lecture_generation",0)),"teacher":str(activity.get("teacher",""))}

func voice_context_stamp_current(peer: int,stamp: Dictionary,submitted := false) -> bool:
 if stamp.is_empty() or not is_instance_valid(game) or not game.session.roster.has(peer):return false
 var room:=str(stamp.get("room",""))
 if stamp!=voice_context_stamp(peer,room,bool(stamp.get("ambient",false))) or str(stamp.get("identity","")).is_empty():return false
 if submitted:return not game.lecture_classes.lecture_paused(room)
 if stamp.get("ambient",false):
  var pos: Vector3=game.lecture_classes._position(peer)
  return pos.is_finite() and game.campus.registry.locate(pos)==room
 return not game.lecture_classes.lecture_paused(room) and game.lecture_classes._inside(peer,room)

func _manual_session_current(peer: int,session: Dictionary) -> bool:
 return not session.is_empty() and voice_context_stamp_current(peer,session.get("stamp",{})) and _manual_target_current(peer,session.room,session.class_id,session.student,session.actor)

func _retire_manual_session(peer: int,nonce: String) -> void:
 _end_manual_session(peer,nonce)
 if peer==multiplayer.get_unique_id():_manual_session_cancelled(nonce)
 elif game.session.online and game.session.peer_connected_now(peer):_manual_session_cancelled.rpc_id(peer,nonce)

@rpc("authority","call_remote","reliable")
func _manual_session_cancelled(nonce: String) -> void:
 if nonce!=manual_conversation_nonce:return
 _cancel_recording()
 _close_manual_session()
 if is_instance_valid(conversation_text):conversation_text.text="The conversation ended. Select the NPC again or send a new question if they are still available."

func _prune_conversation_contexts() -> void:
 character_interaction.prune_encounters(func(peer: int,stamp: Dictionary):return voice_context_stamp_current(peer,stamp))
 # Preserve direct spoken-reply ownership after local playback ends so a
 # delayed recipient cannot hear a former question after re-entering a room.
 for key in natural_speech.keys():
  var spoken: Dictionary=natural_speech[key]
  if not voice_context_stamp_current(int(spoken.peer),spoken.stamp,true):
   natural_speech.erase(key);speech_routes.erase(key);speech_turn_timings.erase(str(spoken.channel)+":"+str(spoken.serial))
   if is_instance_valid(speech_synth):speech_synth.cancel_utterance(str(spoken.channel),int(spoken.serial))
   _voice_cancel(str(spoken.channel),int(spoken.serial))
   for recipient in spoken.recipients:
    if game.session.online and game.session.peer_connected_now(int(recipient)):_voice_cancel.rpc_id(int(recipient),str(spoken.channel),int(spoken.serial))
  elif Time.get_ticks_msec()-int(spoken.created)>600000:natural_speech.erase(key)
 for request_id in manual_requests.keys():
  var request: Dictionary=manual_requests[request_id]
  if Time.get_ticks_msec()>=int(request.until) or not voice_context_stamp_current(int(request.peer),request.stamp,true):
   manual_requests.erase(request_id)
 for peer in manual_conversations.keys():
  var session: Dictionary=manual_conversations[peer]
  if not voice_context_stamp_current(int(peer),session.stamp,int(session.last_turn)>0):_retire_manual_session(int(peer),str(session.token))
 for peer in question_owners.keys():
  var entry: Dictionary=question_owners[peer]
  if not voice_context_stamp_current(int(peer),entry.stamp,true) or not _voice_context_valid(int(peer),entry.context):
   if _release_question(int(peer),int(entry.epoch),int(entry.owner)) and is_instance_valid(speech_player):resume_voice_channel(str(entry.channel),str(entry.room))
 # Permanently remove a queued turn even when another peer keeps its class
 # running and the original player returns before the provider becomes free.
 for index in range(questions.size()-1,-1,-1):
  var entry: Dictionary=questions[index]
  if not voice_context_stamp_current(int(entry.peer),entry.get("stamp",{}),true):questions.remove_at(index)


func _manual_target_current(peer: int,room: String,class_id: String,student: String,actor: String) -> bool:
 if actor=="ms_lunch":return student.is_empty() and class_id.is_empty() and _ambient_target_current(peer,room)
 if room not in ["ac_lab","dc_lab"]+LECTURE_ROOMS or not _valid_selected_target(actor,class_id):return false
 if not game.session.roster.has(peer) or str(game.school.identities.get(peer,"")).is_empty() or not game.lecture_classes._inside(peer,room):return false
 var activity:=_ai_activity(room)
 if str(activity.get("id",""))!=class_id or game.lecture_classes.lecture_paused(room):return false
 if not student.is_empty():
  return student==actor and not game.lecture_classes.classroom_students.nearby_member(peer,room,class_id,student,3.8).is_empty()
 return Roster.has(actor) and str(activity.get("teacher",""))==actor and (activity.get("phase","")!="office_hours" or _near_instructor(peer,room))

func _begin_manual_session(peer: int,room: String,class_id: String,student: String,actor: String,nonce: String) -> bool:
 if not multiplayer.is_server() or not is_instance_valid(game) or nonce.length()!=32 or not nonce.is_valid_hex_number(false):return false
 if not _manual_target_current(peer,room,class_id,student,actor):return false
 var identity:=str(game.school.identities.get(peer,""))
 var previous: Dictionary=manual_conversations.get(peer,{})
 if str(previous.get("token",""))==nonce:
  return _manual_session_current(peer,previous) and str(previous.get("identity",""))==identity and previous.room==room and previous.class_id==class_id and previous.student==student and previous.actor==actor
 if nonce in manual_retired_nonces.get(peer,[]):return false
 if not previous.is_empty():_end_manual_session(peer,str(previous.token))
 manual_conversations[peer]={"token":nonce,"identity":identity,"room":room,"class_id":class_id,"student":student,"actor":actor,"last_turn":0,"last_activity_ms":Time.get_ticks_msec(),"stamp":voice_context_stamp(peer,room,actor=="ms_lunch")}
 if actor=="ms_lunch":_publish_attention(room,actor,game.lecture_classes._position(peer))
 return true

func _manual_question_request(peer: int,nonce: String,turn: int,request_id: String,content: Variant) -> bool:
 if not multiplayer.is_server() or turn<1 or turn>1000000 or request_id!=nonce+":"+str(turn):return false
 var session: Dictionary=manual_conversations.get(peer,{})
 if session.is_empty() or str(session.token)!=nonce or turn<=int(session.last_turn):return false
 if content is String:
  if content.strip_edges().is_empty() or content.length()>8000:return false
 elif content is PackedByteArray:
  if content.size()<4844 or content.size()>5760044:return false
 else:return false
 if not _manual_session_current(peer,session):return false
 # Mark receipt before dispatch: even synchronous completion or a full queue
 # cannot permit replay of the same microphone request. A new UI turn can retry.
 session.last_turn=turn
 session.last_activity_ms=Time.get_ticks_msec()
 var context:={"mode":"manual","token":nonce,"request_id":request_id,"turn":turn,"identity":session.identity,"room":session.room,"class_id":session.class_id,"student":session.student,"actor":session.actor,"input_kind":"microphone" if content is PackedByteArray else "typed"}
 manual_requests[request_id]={"peer":peer,"stamp":session.stamp.duplicate(true),"context":context.duplicate(true),"until":Time.get_ticks_msec()+300000}
 while manual_requests.size()>128:manual_requests.erase(manual_requests.keys()[0])
 if not str(session.student).is_empty():_classmate_question(peer,session.room,session.class_id,session.student,content,context)
 elif str(session.actor)=="ms_lunch":_answer_ambient_turn(peer,{"id":"ms_lunch","name":"Ms Lunch","room":str(session.room),"class_id":"","student":""},content,context)
 else:_queue_question(peer,session.room,content,session.actor,session.class_id,context)
 return true

func _manual_context_current(peer: int,context: Dictionary) -> bool:
 var accepted: Dictionary=manual_requests.get(str(context.get("request_id","")),{})
 if accepted.is_empty() or accepted.peer!=peer or accepted.context!=context or Time.get_ticks_msec()>=int(accepted.until):return false
 return voice_context_stamp_current(peer,accepted.stamp,true) and is_instance_valid(_voice_model({"id":context.actor,"room":context.room,"class_id":context.class_id,"student":context.student}))

func _end_manual_session(peer: int,nonce: String) -> void:
 var session: Dictionary=manual_conversations.get(peer,{})
 if session.is_empty() or str(session.token)!=nonce:return
 manual_conversations.erase(peer)
 for key in manual_stream_sent.keys():
  if str(key).begins_with(nonce+":"):manual_stream_sent.erase(key)
 var retired: Array=manual_retired_nonces.get_or_add(peer,[])
 retired.append(nonce)
 while retired.size()>32:retired.pop_front()

func _track_manual_speech(peer: int,context: Dictionary,channel: String,serial: int,private_reply: bool=false) -> void:
 if not context.is_empty() and _voice_context_valid(peer,context) and (context.get("mode")!="manual" or context.get("input_kind","microphone")=="microphone"):
  var voice_key:=_voice_key(channel,serial)
  voice_reply_contexts[voice_key]={"peer":peer,"context":context.duplicate(true)}
  while voice_reply_contexts.size()>128:voice_reply_contexts.erase(voice_reply_contexts.keys()[0])
  var token:=str(context.get("token",""))
  var request_id:=str(context.get("request_id",""))
  var manual: bool=context.get("mode")=="manual"
  if not manual:
   var active: Dictionary=natural_voice._request(peer,token)
   var stamp: Dictionary=active.get("stamp",{})
   if not stamp.is_empty():
    var listeners: Array=([peer] if peer!=multiplayer.get_unique_id() else []) if private_reply else _voice_recipients(str(stamp.room))
    natural_speech[voice_key]={"peer":peer,"stamp":stamp.duplicate(true),"channel":channel,"serial":serial,"recipients":listeners,"created":Time.get_ticks_msec()}
    while natural_speech.size()>256:natural_speech.erase(natural_speech.keys()[0])
  if peer==multiplayer.get_unique_id():_bind_voice_reply(token,request_id,channel,serial,manual)
  elif game.session.online and game.session.peer_connected_now(peer):_bind_voice_reply.rpc_id(peer,token,request_id,channel,serial,manual)
 if context.get("mode")!="manual" or not _manual_context_current(peer,context):return
 var recipients: Array=([peer] if peer!=multiplayer.get_unique_id() else []) if private_reply else _voice_recipients(str(context.room))
 var key:=_voice_key(channel,serial)
 manual_speech[key]={"peer":peer,"token":context.token,"channel":channel,"serial":serial,"recipients":recipients}
 while manual_speech.size()>256:manual_speech.erase(manual_speech.keys()[0])
 if peer==multiplayer.get_unique_id():_manual_speech_started(str(context.token),int(context.turn),channel,serial)
 elif game.session.online and game.session.peer_connected_now(peer):_manual_speech_started.rpc_id(peer,str(context.token),int(context.turn),channel,serial)

@rpc("authority","call_remote","reliable")
func _manual_speech_started(nonce: String,turn: int,channel: String,serial: int) -> void:
 if int(sent_manual_turns.get(nonce+":"+str(turn),0))<=Time.get_ticks_msec():
  _voice_cancel(channel,serial);return
 manual_local_speech[_voice_key(channel,serial)]={"token":nonce,"channel":channel,"serial":serial}
 while manual_local_speech.size()>128:manual_local_speech.erase(manual_local_speech.keys()[0])

func _context_stream_status(peer: int,room: String,actor: String,spoken: String,context: Dictionary) -> void:
 if context.get("mode")!="manual" or spoken.is_empty() or not _manual_context_current(peer,context):return
 var key:=str(context.get("request_id",""))
 var previous: Dictionary=manual_stream_sent.get(key,{})
 var now:=Time.get_ticks_msec()
 if str(previous.get("text",""))==spoken:return
 # Coalesce subword bursts but do not manufacture typing delays.
 if now-int(previous.get("at",-10000))<40 and spoken.length()-str(previous.get("text","")).length()<20:return
 manual_stream_sent[key]={"text":spoken,"at":now}
 while manual_stream_sent.size()>128:manual_stream_sent.erase(manual_stream_sent.keys()[0])
 if peer==multiplayer.get_unique_id():_manual_dialogue_stream(room,actor,spoken,str(context.token),key)
 elif game.session.online and game.session.peer_connected_now(peer):_manual_dialogue_stream.rpc_id(peer,room,actor,spoken,str(context.token),key)

# Prefixes and the terminal reply share reliable ordering.
@rpc("authority","call_remote","reliable")
func _manual_dialogue_stream(room: String,actor: String,spoken: String,nonce: String,request_id: String) -> void:
 if nonce!=manual_conversation_nonce or request_id!=manual_latest_request or not _selected_conversation_current(false):return
 if conversation_room!=room or str(conversation.get_meta("selected_character_id",""))!=actor:return
 if spoken.is_empty():return
 _apply_manual_text(SpeechMath.display(spoken),request_id,false)
 if conversation.visible:conversation_scroll.set_deferred("scroll_vertical",100000)

func _reset_manual_reveal() -> void:
 manual_reveal_request="";manual_reveal_budget=0.;manual_reveal_final=false
 if is_instance_valid(conversation_text):conversation_text.visible_characters=-1

func _apply_manual_text(spoken: String,request_id: String,final: bool) -> void:
 var visible_count:=0
 if manual_reveal_request==request_id:
  var prior:=conversation_text.text.left(conversation_text.visible_characters if conversation_text.visible_characters>=0 else conversation_text.text.length())
  if spoken.begins_with(prior):visible_count=prior.length()
 else:manual_reveal_budget=0.
 manual_reveal_request=request_id;manual_reveal_final=final
 conversation_text.text=spoken
 if visible_count==0:
  var first_space:=spoken.find(" ")
  visible_count=first_space if first_space>=0 else spoken.length()
 conversation_text.visible_characters=-1 if visible_count>=spoken.length() else visible_count

func _step_manual_reveal(delta: float) -> void:
 if manual_reveal_request.is_empty():return
 if manual_reveal_request!=manual_latest_request or not is_instance_valid(conversation_text):_reset_manual_reveal();return
 if conversation_text.visible_characters<0:return
 var spoken:=conversation_text.text
 var remaining:=spoken.length()-conversation_text.visible_characters
 if remaining<=0:conversation_text.visible_characters=-1;return
 # Catch up quickly on large provider deltas; ordinary short chunks reveal
 # whole words without another API call or delaying audio synthesis.
 manual_reveal_budget+=delta*maxf(38.,float(remaining)*(14. if manual_reveal_final else 9.))
 var end:=mini(spoken.length(),conversation_text.visible_characters+int(manual_reveal_budget))
 if end<=conversation_text.visible_characters:return
 if end<spoken.length():
  end=spoken.rfind(" ",end)
  if end<=conversation_text.visible_characters:return
 manual_reveal_budget=maxf(0.,manual_reveal_budget-float(end-conversation_text.visible_characters))
 conversation_text.visible_characters=-1 if end>=spoken.length() else end
 if conversation.visible:conversation_scroll.set_deferred("scroll_vertical",100000)

func _context_question_status(peer: int,room: String,actor: String,message: String,context: Dictionary={},dialogue: bool=false) -> void:
 if context.get("mode")!="manual":_question_status(peer,room,actor,message);return
 if not _manual_context_current(peer,context):return
 if peer==multiplayer.get_unique_id():_manual_dialogue_reply(room,actor,message,str(context.token),str(context.request_id),dialogue)
 elif game.session.online and game.session.peer_connected_now(peer):_manual_dialogue_reply.rpc_id(peer,room,actor,message,str(context.token),str(context.request_id),dialogue)

@rpc("authority","call_remote","reliable")
func _manual_dialogue_reply(room: String,actor: String,message: String,nonce: String,request_id: String,dialogue: bool=false) -> void:
 if nonce!=manual_conversation_nonce or request_id!=manual_latest_request or not _selected_conversation_current(false):return
 if conversation_room!=room or str(conversation.get_meta("selected_character_id",""))!=actor:return
 if conversation_student.is_empty() and Roster.has(actor):conversation_name.text=str(Roster.entry(actor).name)
 if dialogue and not message.is_empty():_apply_manual_text(SpeechMath.display(message),request_id,true)
 else:_reset_manual_reveal();conversation_text.text=SpeechMath.display(message)
 if conversation.visible:conversation_scroll.set_deferred("scroll_vertical",0)

func _diagnostic_stt_model() -> String:
 if not is_instance_valid(game):return "unknown"
 var provider:=game.get("host_openai") as Node
 if not is_instance_valid(provider):return "unknown"
 var configured: Variant=provider.get("stt_model")
 return str(configured) if configured is String and not configured.is_empty() else "unknown"

func _transcribe_context(peer: int,wav: PackedByteArray,context: Dictionary,guard: Callable,room: String="",class_id: String="") -> Dictionary:
 if not guard.is_valid() or not bool(guard.call()):return {"ok":false,"cancelled":true}
 _report_voice_stage(peer,context,"recording_submitted")
 var client: Node=game.host_openai
 var metadata:={"_valid":guard,"subsystem":"npc_microphone"}
 if not room.is_empty() and not class_id.is_empty():
  var activity:=_ai_activity(room)
  if str(activity.get("id",""))==class_id and activity.get("phase","")=="lesson":
   var course:=str(activity.get("course",activity.get("course_id","")))
   var terms:=""
   if course in ["ETY155","ELM253","DGS266"]:terms="voltage, current, resistance, ohms, amperes, RMS, impedance, reactance, capacitance, inductance, conductance, siemens, phasor, multimeter, oscilloscope, series, parallel, node, hertz, coulomb, watt, peak, sinusoid"
   elif course.begins_with("MTH"):terms="equation, variable, coefficient, exponent, derivative, integral, logarithm, radians, sine, cosine, tangent, imaginary, determinant, polynomial, denominator"
   if not terms.is_empty():
    var lecture_state:=_lecture_host_state(room)
    var presentation: Dictionary=lecture_state.get("teaching",game.school.presentation)
    var stages: Array=presentation.get("stages",[])
    var current_index:=int(lecture_state.get("lecture_segment",0))
    metadata.transcription_keywords=Array(terms.split(", ",false))
    if current_index>=0 and current_index<stages.size():
     var current_stage: Dictionary=stages[current_index]
     terms+="; "+str(current_stage.get("title","")).left(100)
    var visible_slide: Dictionary=lecture_state.get("lecture_presentation_slide",{})
    if visible_slide.get("automatic",false):terms=str(visible_slide.get("title","")).left(100)+"; "+terms
    metadata.transcription_prompt="Classroom conversation in "+course+". Possible terminology, only if actually spoken: "+terms.left(350)+". Transcribe the spoken words verbatim; do not add terminology."
 if not context.is_empty():
  metadata.request_id="npc_stt:"+str(peer)+":"+str(context.get("request_id",context.get("token","")))
 if client.has_method("transcribe_wav_context"):return await client.transcribe_wav_context(wav,metadata)
 return await client.transcribe_wav(wav)

@rpc("any_peer","call_remote","reliable")
func _ask_speech(room: String,wav: PackedByteArray,expected_teacher: String,expected_class: String) -> void:
 if multiplayer.is_server() and _valid_selected_target(expected_teacher,expected_class):_speech_question_request(multiplayer.get_remote_sender_id(),room,wav,expected_teacher,expected_class)
func _ai_activity(room: String) -> Dictionary:
 if room in ["ac_lab","dc_lab"]:return _lab_visit(room)
 if room not in LECTURE_ROOMS:return {}
 var activities: Dictionary=game.lecture_classes.classes if multiplayer.is_server() else game.lecture_classes.public_classes
 return activities.get(room,_formal_activity(room))
func _speech_question_request(peer: int,room: String,wav: PackedByteArray,expected_teacher: String="",expected_class: String="") -> void:
 if wav.size()<4844 or wav.size()>5760044:return
 _queue_question(peer,room,wav,expected_teacher,expected_class)

func _transcribe_question(peer: int,room: String,id: String,class_id: String,wav: PackedByteArray,pos: Vector3,voice_context: Dictionary={},timing: Dictionary={}) -> void:
 var epoch:=character_epoch
 var owner:=int(timing.get("owner",0))
 timing=timing.duplicate(true)
 timing.transcription_started_ms=Time.get_ticks_msec()
 var guard:=func():return _question_owned(peer,epoch,owner) and str(_ai_activity(room).get("id",""))==class_id and str(_ai_activity(room).get("teacher",""))==id and _voice_context_valid(peer,voice_context)
 if peer==multiplayer.get_unique_id() and bool(guard.call()):ClassDebugLog.remember_local_audio(class_id,wav)
 var result: Dictionary=await _transcribe_context(peer,wav,voice_context,guard,room,class_id)
 timing.transcription_finished_ms=Time.get_ticks_msec()
 timing.transcription_ms=int(timing.transcription_finished_ms)-int(timing.transcription_started_ms)
 if not _question_owned(peer,epoch,owner) or str(_ai_activity(room).get("id",""))!=class_id or str(_ai_activity(room).get("teacher",""))!=id or not _voice_context_valid(peer,voice_context):
  if _release_question(peer,epoch,owner):resume_voice_channel(room,room)
  return
 var adapter_text:=str(result.get("text",""))
 _debug_event(room,"stt_transcription",{"local_speaker":peer==multiplayer.get_unique_id(),"model":_diagnostic_stt_model(),"audio_bytes":wav.size(),"pcm_samples":maxi(0,(wav.size()-44)>>1),"recorded_seconds":float(maxi(0,wav.size()-44))/32000.0,"latency_ms":timing.transcription_ms,"ok":bool(result.get("ok",false)),"raw_provider_text":str(result.get("raw_text","[not provided by adapter]")) if peer==multiplayer.get_unique_id() else "[remote player transcript omitted]","adapter_text":adapter_text if peer==multiplayer.get_unique_id() else "[remote player transcript omitted]","error":str(result.get("error","")).left(1000),"note":"HTTP transcription includes provider text before trimming; streaming may supply only final adapter text. No audio retained."})
 if not result.get("ok",false):
  var released:=_release_question(peer,epoch,owner)
  _report_voice_stage(peer,voice_context,"transcription_failed",str(result.get("error","Speech was not recognized.")))
  _context_question_status(peer,room,id,str(result.get("error","Speech was not recognized.")),voice_context)
  if released:resume_voice_channel(room,room)
  return
 var text:=str(result.get("text",""))
 _report_voice_stage(peer,voice_context,"transcription_received",text)
 # A recognized, explicitly addressed turn can be a legitimate short answer.
 # Target selection, not a blanket transcript keyword filter, gates API usage.
 await _answer_question(peer,room,id,class_id,text,pos,voice_context,timing)

@rpc("any_peer","call_remote","reliable")
func _ask_question(room: String,question: String,expected_teacher: String,expected_class: String) -> void:
 if multiplayer.is_server() and _valid_selected_target(expected_teacher,expected_class):_question_request(multiplayer.get_remote_sender_id(),room,question,expected_teacher,expected_class)

func _question_request(peer: int,room: String,question: String,expected_teacher: String="",expected_class: String="") -> void:
 if question.is_empty() or question.length()>8000:return
 _queue_question(peer,room,question,expected_teacher,expected_class)

static func _valid_selected_target(teacher: String,class_id: String) -> bool:
 return not teacher.is_empty() and teacher.length()<=64 and not class_id.is_empty() and class_id.length()<=160

static func _matches_selected_target(activity: Dictionary,teacher: String,class_id: String) -> bool:
 # Empty targets are reserved for trusted internal current-target calls. RPC
 # entry points require an explicit teacher and class before reaching here.
 if teacher.is_empty():return class_id.is_empty()
 return _valid_selected_target(teacher,class_id) and str(activity.get("teacher",""))==teacher and str(activity.get("id",""))==class_id

func _send_classmate_question(room: String,class_id: String,student: String,content: Variant) -> void:
 if multiplayer.is_server():_classmate_question(multiplayer.get_unique_id(),room,class_id,student,content)
 elif game.session.online:_ask_classmate.rpc_id(1,room,class_id,student,content)

@rpc("any_peer","call_remote","reliable")
func _ask_classmate(room: String,class_id: String,student: String,content: Variant) -> void:
 if multiplayer.is_server():_classmate_question(multiplayer.get_remote_sender_id(),room,class_id,student,content)

func _classmate_question(peer: int,room: String,class_id: String,student: String,content: Variant,voice_context: Dictionary={},text_chat_range: float=0.) -> void:
 var received_ms:=Time.get_ticks_msec()
 if content is String:
  if content.strip_edges().is_empty() or content.length()>8000:return
 elif content is PackedByteArray:
  if content.size()<4844 or content.size()>5760044:return
 else:return
 if not _voice_context_valid(peer,voice_context):return
 if game.lecture_classes.classroom_students.nearby_member(peer,room,class_id,student,maxf(7.0 if _natural_voice_context(voice_context) else 3.8,clampf(text_chat_range,0.,7.))).is_empty():return
 if questions.size()>=32 or questions.filter(func(entry):return entry.peer==peer).size()>=4:
  _report_voice_stage(peer,voice_context,"response_failed","The conversation queue is full.")
  _notify_classmate(peer,room,class_id,student,"The conversation queue is full.",false,"steady",false,"",{},"",{},voice_context)
  return
 questions.append({"peer":peer,"room":room,"class":class_id,"student":student,"content":content,"voice_context":voice_context,"stamp":voice_context_stamp(peer,room),"_timing":{"host_received_ms":received_ms,"input_kind":"microphone" if content is PackedByteArray else "typed"}})
 if game.host_openai.busy or not ai_busy.is_empty() or questions.size()>1:
  _notify_classmate(peer,room,class_id,student,"Message queued.",false,"steady",false,"",{},"",{},voice_context)
 _next_question()

func generate_character_exchange(person: Dictionary,identity: String,activity: Dictionary,question: String,extra_context: Dictionary={}) -> Dictionary:
 if not multiplayer.is_server() or person.is_empty() or identity.is_empty() or not _sync_character_profile():return {}
 character_jobs+=1
 var epoch:=character_epoch
 var extra:=extra_context.duplicate(true)
 # Match the host-authenticated speaker to its current connection and place.
 # NPC-only, public lecture and staff handoff exchanges keep their own scope.
 for peer in game.school.identities:
  if str(game.school.identities[peer])!=identity or not game.session.roster.has(int(peer)):continue
  var encounter_room:=str(_character_activity_target(person,activity).room)
  if encounter_room.is_empty():
   var point: Vector3=game.lecture_classes._position(int(peer))
   if point.is_finite():encounter_room=game.campus.registry.locate(point)
  if not encounter_room.is_empty():_attach_encounter(extra,int(peer),encounter_room,str(person.id)=="ms_lunch")
  break
 var captured_activity:=_character_activity_stamp(activity)
 var extra_guard: Variant=extra.get("_valid")
 extra._valid=func():return _character_context_current(epoch,captured_activity) and (not extra_guard is Callable or (extra_guard.is_valid() and bool(extra_guard.call())))
 _attach_thinking(extra,_character_activity_target(person,activity))
 var prepared:=await character_interaction.prepare(game.host_openai,person,identity,activity,question,extra)
 if extra.get("record_incoming",false) and not prepared.get("cancelled",false) and _character_context_current(epoch,prepared.activity):
  # The incoming words were actually heard. Persist that perception once;
  # complete this event only if its reply is later delivered.
  brain.remember_event(prepared.person,identity,prepared.turn,str(prepared.question),"",int(prepared.get("interaction_at",Time.get_unix_time_from_system())),str(prepared.event_id))
  prepared.extra.existing_event_id=prepared.event_id
 var result:=await character_interaction.generate(game.host_openai,prepared)
 var valid: bool=_character_context_current(epoch,prepared.activity) and not result.get("cancelled",false)
 if not extra.get("defer_record",false):character_interaction.record(result,valid)
 character_jobs=maxi(0,character_jobs-1)
 if not valid:
  result.line=""
  result.silent=true
  result.cancelled=true
 return result

func _character_activity_target(person: Dictionary,activity: Dictionary) -> Dictionary:
 var id:=str(person.get("id",""))
 var class_id:=str(activity.get("id",""))
 var place: Variant=activity.get("room","")
 var room:=str(place.get("id","")) if place is Dictionary else str(place)
 if room.is_empty() and Roster.has(id):
  for candidate in LECTURE_ROOMS+["ac_lab","dc_lab"]:
   var active:=_ai_activity(candidate)
   if not class_id.is_empty() and str(active.get("id",""))==class_id:
    room=candidate
    break
 return {"id":id,"room":room,"class_id":class_id,"student":"" if Roster.has(id) or id=="ms_lunch" else id}

func _attach_thinking(extra: Dictionary,target: Dictionary) -> void:
 if not is_instance_valid(natural_voice):return
 var icons: Node=natural_voice.activity_icons
 if is_instance_valid(icons):extra._begin_thinking=icons.begin.bind(target,"thinking",extra.get("_valid"))

func _attach_encounter(extra: Dictionary,peer: int,room: String,ambient: bool=false) -> void:
 extra._conversation_peer=peer
 extra._conversation_stamp=voice_context_stamp(peer,room,ambient)

func _character_activity_stamp(activity: Dictionary) -> Dictionary:
 return {"id":activity.get("id",""),"phase":activity.get("phase",""),"teacher":activity.get("teacher",""),"_lecture_generation":activity.get("_lecture_generation",0)}

func _character_context_current(epoch: int,activity: Dictionary) -> bool:
 if epoch!=character_epoch or str(game.school.local_identity)!=brain.host_profile():return false
 var class_id:=str(activity.get("id",""))
 if class_id.is_empty():return true
 for room in ["ac_lab","dc_lab"]+LECTURE_ROOMS:
  var current_activity:=_ai_activity(room)
  if str(current_activity.get("id",""))==class_id:
   return not game.lecture_classes.lecture_paused(room) and int(current_activity.get("_lecture_generation",0))==int(activity.get("_lecture_generation",0)) and current_activity.get("phase","")==activity.get("phase","") and str(current_activity.get("teacher",""))==str(activity.get("teacher",""))
 return false

func _announce_character(room: String,id: String,activity: Dictionary,identity: String,intention: String,fallback: String,priority: int=2,extensions: Dictionary={}) -> int:
 if game.lecture_classes.lecture_paused(room):return 0
 if not bool(extensions.get("official_communication",false)) and _voice_recipients(room).is_empty() and not game.lecture_classes._inside(multiplayer.get_unique_id(),room):return 0
 var extra:=extensions.duplicate(true)
 extra.initiate=true;extra.intention=intention;extra.defer_record=true
 var result:=await generate_character_exchange(Characters.teacher(id),identity,activity,"",extra)
 if result.is_empty() or result.get("cancelled",false):return 0
 var point:=_teacher_position(room)
 if not point.is_finite():
  character_interaction.record(result,false)
  return 0
 var pose:=str(extra.get("_presentation_pose",result.turn.get("pose","")))
 if pose.is_empty():pose=str(result.turn.get("pose",""))
 if pose in CharacterMotion.POSES and is_instance_valid(_model_for_room(room,id)):_character_gesture(room,_model_for_room(room,id),str(result.emotion),false,pose,extra.get("_presentation_point",Vector3.INF))
 var line:=str(result.get("line",""))
 if line.is_empty():
  character_interaction.record(result,bool(result.get("silent",false)))
  if fallback.is_empty():return 0
  line=fallback
 var serial:=_next_speech(room)
 _show_reaction(room,id,line,point,serial,priority,false,str(result.get("emotion","steady")))
 _broadcast_reaction(room,id,line,point,serial,priority)
 if not str(result.get("line","")).is_empty():character_interaction.record(result,true)
 return serial

func character_debug_snapshot() -> Dictionary:
 # No global conversation dump. This checks host authority at data access and
 # returns only the selected character's history with the local host player.
 return preload("res://scripts/campus/ui/character_inspector_snapshot.gd").capture(self)

func _toggle_character_debug() -> void:
 if not preload("res://scripts/campus/ui/character_inspector_snapshot.gd").can_inspect_private(self):return
 if not is_instance_valid(conversation) or not conversation.visible:return
 conversation.call("refresh")
 conversation.call("show_diagnostics")

func _character_observations(peer: int,model: Node3D,activity: Dictionary) -> Dictionary:
 var result:={"phase":str(activity.get("phase","")),"player_visible":false}
 var room: Variant=activity.get("room")
 if room is Dictionary:result.room=str(room.get("number","")).left(24)
 elif room is String:result.room=room.left(32)
 if not is_instance_valid(model) or not game.session.roster.has(peer):return result
 result.has_arms=model.has_node("Body/ArmR")
 result.character_outfit=str(model.get_meta("character_outfit",""))
 var point: Vector3=game.lecture_classes._position(peer)
 var origin:=model.global_position
 if not point.is_finite() or origin.distance_to(point)>=10.:return result
 var query:=PhysicsRayQueryParameters3D.create(origin+Vector3.UP*1.4,point+Vector3.UP*1.4,1)
 if is_instance_valid(game.player):query.exclude=[game.player.get_rid()]
 var blocked:=not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
 if brain.visibility(origin,model.global_basis.z,point,blocked)<=0.:return result
 result.player_visible=true
 var appearance: Dictionary=game.cosmetic_appearances.get(peer,{})
 if appearance.is_empty():return result
 if appearance_catalog.is_empty():
  var cosmetics=preload("res://scripts/avatar_cosmetics/core/coordinator.gd").new()
  if cosmetics.load_catalog():appearance_catalog=cosmetics.catalog
 var equipped: Dictionary=appearance.get("equipped",{})
 var outfit:=PackedStringArray()
 for slot in ["top_outer","top_inner","bottom","footwear","head","hair","eyewear","ears","neck","back"]:
  if slot=="top_inner" and equipped.has("top_outer"):continue
  var item: Dictionary=equipped.get(slot,{})
  var definition: Dictionary=appearance_catalog.get(item.get("id",""),{})
  var label:=str(definition.get("name",definition.get("label","")))
  if not label.is_empty():
   var color_value:=str(item.get("parameters",{}).get("primary_color",""))
   if Color.html_is_valid(color_value):label=_outfit_color(Color.html(color_value))+" "+label
   outfit.append(label)
 if outfit.is_empty():
  var legacy: Dictionary=appearance.get("legacy_character",{})
  for key in ["outfit","hair","glasses"]:
   if legacy.has(key) and str(legacy[key]) not in ["","None"]:outfit.append(str(legacy[key]))
 if not outfit.is_empty():result.player_outfit=outfit
 return result

func _outfit_color(color: Color) -> String:
 if color.v<.19:return "black"
 if color.s<.15:return "white" if color.v>.78 else "gray"
 var hue:=color.h*360.
 if hue<19. or hue>=345.:return "red"
 if hue<42.:return "brown" if color.v<.52 else "orange"
 if hue<66.:return "yellow"
 if hue<160.:return "green"
 if hue<205.:return "teal"
 if hue<260.:return "blue"
 return "purple" if hue<310. else "pink"

func _embodied_reply(_person: Dictionary,_question: String,_observations: Dictionary) -> String:
 # Visible facts go to character context; only the model supplies their wording.
 return ""

func _character_action(question: String) -> String:
 var request:=question.to_lower().strip_edges().rstrip("?!.,").trim_prefix("please ").trim_prefix("could you ").trim_prefix("can you ")
 if request.ends_with(" please"):request=request.trim_suffix(" please")
 if request in ["raise your hand","lift your hand"]:return "raise_hand"
 if request in ["come here","walk over here","come over here"]:return "approach"
 if request in ["point at the board","point to the board","show me the board"]:return "point"
 if request in ["walk to the board","go to the board"]:return "approach_board"
 if request in ["nod","nod your head"]:return "nod"
 if request in ["wave","wave at me","wave to me"]:return "wave"
 if request in ["sit down","take a seat"]:return "sit"
 if request in ["stand","stand up"]:return "stand"
 if request in ["jump","pick that up","pick up my equipment"]:return "unsupported"
 return ""

func _character_action_point(room: String,action: String,requester: Vector3) -> Vector3:
 if action not in ["point","approach_board"]:return requester
 var board: Node3D=game.lecture_classes.signs.get(room,{}).get("board") as Node3D
 return board.global_position if is_instance_valid(board) else Vector3.INF

func _character_action_reply(_action: String,_accepted: bool) -> String:
 # The executed-action record informs generated speech; gestures have no
 # deterministic spoken acknowledgement.
 return ""

func _character_action_status(action: String,accepted: bool) -> Dictionary:
 var walking:=action in ["approach","approach_board"]
 return {"action":action,"accepted":accepted,"pending":accepted and walking,"completed":accepted and not walking,"succeeded":accepted and not walking,
  "status":"started" if accepted and walking else ("completed" if accepted else "rejected")}

func answer_observed_lesson_question(_person: Dictionary,_stage: Dictionary,_question: String) -> String:
 # Compatibility seam: released curriculum is context, not offline persona speech.
 return ""

func classroom_character_exchange(activity: Dictionary,member: Dictionary,stage: Dictionary,question: String) -> String:
 var teacher:=Characters.teacher(str(activity.teacher))
 var student: Dictionary=member.profile
 var result:=await generate_character_exchange(teacher,student.id,activity,question,{"teaching_step":stage,"interlocutor":{"name":student.name,"role":"student"}})
 if result.is_empty() or result.get("cancelled",false):return ""
 var answer:=str(result.line)
 if not answer.is_empty():
  var relationship: Dictionary=brain.relationship_at(student.id,teacher.id,int(Time.get_unix_time_from_system()))
  var heard:=character_mind.observe(student,relationship,answer,Time.get_ticks_msec(),teacher.id,"chat",str(result.event_id)+":heard",{"phase":"lesson","meaning":"The instructor responded to this student's question."})
  brain.remember_event(student,teacher.id,heard,answer,"",int(Time.get_unix_time_from_system()),str(result.event_id)+":heard")
 return answer

func _answer_classmate(entry: Dictionary) -> void:
 var epoch:=character_epoch
 await _answer_classmate_inner(entry)
 if _release_question(int(entry.peer),epoch,int(entry.get("_timing",{}).get("owner",0))) and is_instance_valid(speech_player):resume_voice_channel("classmate:"+str(entry.get("student","")),str(entry.get("room","")))

func _answer_classmate_inner(entry: Dictionary) -> void:
 var peer: int=entry.peer
 var room: String=entry.room
 var class_id: String=entry.class
 var actor: String=entry.student
 var students: Node=game.lecture_classes.classroom_students
 var voice_context: Dictionary=entry.get("voice_context",{})
 var member: Dictionary=students.active_member(room,class_id,actor)
 if member.is_empty():return
 var identity:=str(game.school.identities.get(peer,""))
 if identity.is_empty():return
 var epoch:=character_epoch
 if not _voice_context_valid(peer,voice_context):return
 var client: Node=game.host_openai
 var timing: Dictionary=entry.get("_timing",{}).duplicate(true)
 var owner:=int(timing.get("owner",0))
 var question: String
 if entry.content is PackedByteArray:
  timing.transcription_started_ms=Time.get_ticks_msec()
  var guard:=func():return _question_owned(peer,epoch,owner) and str(game.school.identities.get(peer,""))==identity and _voice_context_valid(peer,voice_context) and not students.active_member(room,class_id,actor).is_empty()
  if peer==multiplayer.get_unique_id() and bool(guard.call()):ClassDebugLog.remember_local_audio(class_id,entry.content)
  var transcript: Dictionary=await _transcribe_context(peer,entry.content,voice_context,guard,room,class_id)
  timing.transcription_finished_ms=Time.get_ticks_msec()
  timing.transcription_ms=int(timing.transcription_finished_ms)-int(timing.transcription_started_ms)
  if not _question_owned(peer,epoch,owner) or not _voice_context_valid(peer,voice_context):return
  _debug_event(room,"stt_classmate_transcription",{"local_speaker":peer==multiplayer.get_unique_id(),"model":_diagnostic_stt_model(),"latency_ms":timing.transcription_ms,"ok":bool(transcript.get("ok",false)),"raw_provider_text":str(transcript.get("raw_text","[not provided by adapter]")) if peer==multiplayer.get_unique_id() else "[remote player transcript omitted]","adapter_text":str(transcript.get("text","")) if peer==multiplayer.get_unique_id() else "[remote player transcript omitted]","error":str(transcript.get("error","")).left(1000)})
  if not transcript.get("ok",false):
   _report_voice_stage(peer,voice_context,"transcription_failed",str(transcript.get("error","Speech was not recognized.")))
   _notify_classmate(peer,room,class_id,actor,str(transcript.get("error","Speech was not recognized.")),false,"steady",false,"",{},"",{},voice_context)
   return
  question=str(transcript.get("text","")).strip_edges()
  _report_voice_stage(peer,voice_context,"transcription_received",question)
 else:question=entry.content
 var activity: Dictionary=game.lecture_classes.activity_for_room(room)
 if activity.get("id","")!=class_id or question.is_empty() or str(game.school.identities.get(peer,""))!=identity or students.active_member(room,class_id,actor).is_empty():
  return
 var person: Dictionary=member.profile
 var model: Node3D=students.models.get(class_id+":"+actor) as Node3D
 var observations:=_character_observations(peer,model,activity)
 observations.character_posture="seated" if member.get("seated",false) else "standing"
 observations.current_activity=str(member.get("action","working"))
 var stage: Dictionary=game.lecture_classes._stage(activity) if activity.phase=="lesson" else {}
 var extra:={"observations":observations,"available_actions":CharacterInteraction.ACTIONS,"diagnostic_local":peer==multiplayer.get_unique_id()}
 _attach_encounter(extra,peer,room)
 extra._timing=timing
 if voice_context.get("mode")=="manual":extra._text_progress=func(spoken: String):_context_stream_status(peer,room,actor,spoken,voice_context)
 var captured_activity:=_character_activity_stamp(activity)
 extra._valid=func():return _question_owned(peer,epoch,owner) and _character_context_current(epoch,captured_activity) and str(game.school.identities.get(peer,""))==identity and not students.active_member(room,class_id,actor).is_empty() and _voice_context_valid(peer,voice_context)
 _attach_thinking(extra,{"id":actor,"room":room,"class_id":class_id,"student":actor})
 _enable_sentence_prefetch(extra,peer,room)
 _report_voice_stage(peer,voice_context,"response_generating")
 var prepared:=await character_interaction.prepare(client,person,identity,activity,question,extra)
 var still_present: bool=not prepared.get("cancelled",false) and bool(extra._valid.call())
 if not still_present:
  var cancelled:={"prepared":prepared,"turn":prepared.turn,"line":"","source":"cancelled","fallback_reason":"activity_changed","event_id":prepared.event_id}
  character_interaction.record(cancelled,false);return
 var action:=str(prepared.turn.interpretation.get("requested_action",""))
 if action.is_empty():action=_character_action(question)
 var raised:=false
 var willingness:=CharacterBehavior.action_willingness(person,action,prepared.turn.relationship,str(prepared.activity.get("phase","")),prepared.turn.decision,prepared.turn.get("emotions",{}))
 prepared.context.action_willingness=willingness
 var permitted: bool=(action.is_empty() or bool(willingness.accepted)) and not prepared.turn.get("closed",false) and not prepared.turn.get("quiet",false) and prepared.turn.get("strategy","") not in ["refuse","refuse_help","return_to_work","ignore","walk_away"]
 if permitted and not action.is_empty() and epoch==character_epoch and not students.active_member(room,class_id,actor).is_empty():
  var target:=_character_action_point(room,action,game.lecture_classes._position(peer))
  var accepted: bool=bool(observations.player_visible) and bool(observations.get("has_arms",false)) and (action!="point" or target.is_finite()) and students.act(room,activity,member,"approach" if action=="approach_board" else action,target,game.lecture_classes._now())
  raised=accepted and action=="raise_hand"
  prepared.context.executed_action=_character_action_status(action,accepted)
  prepared.extra.executed_action=prepared.context.executed_action
  if accepted:game.lecture_classes._publish()
 var result:=await character_interaction.generate(client,prepared)
 var valid: bool=not result.get("cancelled",false) and bool(extra._valid.call())
 if valid:_mark_character_response_ready(result,timing)
 character_interaction.record(result,valid)
 if peer==multiplayer.get_unique_id():
  var event:={"room":room,"speaker":actor,"question":question,"reply":str(result.get("line","")) if valid else "","source":result.get("source",""),"event_id":result.get("event_id",""),"valid":valid}
  _debug_event(room,"student_dialogue",event);_record_campus_conversation("student_dialogue",event)
 if not valid:return
 if result.silent:
  _report_voice_stage(peer,voice_context,"intentional_silence")
  member.action="returning to work";member.erase("look_at");member.next=maxf(float(member.next),game.lecture_classes._now()+3.)
  # Silence can still include an actual gesture. The host's action gate owns
  # whether it happens; a rejected proposal produces neither speech nor prose.
  # A member has one gesture slot, so dispatch only the first accepted action.
  for gesture in result.get("nonverbal",[]):
   if gesture in CharacterMotion.POSES and students.act(room,activity,member,str(gesture),Vector3.INF,game.lecture_classes._now()):break
  game.lecture_classes._publish()
  _notify_classmate(peer,room,class_id,actor,"",false,"steady",false,"",{},"",{},voice_context)
  return
 if result.source=="technical_unavailable":
  _report_voice_stage(peer,voice_context,"response_failed",str(result.get("technical_status","Character response unavailable.")))
  _notify_classmate(peer,room,class_id,actor,str(result.get("technical_status","Character response unavailable.")),false,"steady",false,"",{},"",{},voice_context)
  return
 if not bool(prepared.extra.get("executed_action",{}).get("accepted",false)):
  var pose:=str(result.turn.get("pose",""))
  if pose in CharacterMotion.POSES and students.act(room,activity,member,pose,Vector3.INF,game.lecture_classes._now()):game.lecture_classes._publish()
 _report_voice_stage(peer,voice_context,"response_generated")
 _notify_classmate(peer,room,class_id,actor,str(result.line),true,str(result.emotion),raised,str(result.turn.get("pose","")),result.turn.get("emotions",{}),str(result.event_id),timing,voice_context)

func _notify_classmate(peer: int,room: String,class_id: String,actor: String,line: String,speak: bool,mood := "steady",raised := false,gesture := "",affect: Dictionary={},event_id: String="",timing: Dictionary={},voice_context: Dictionary={}) -> void:
 if not _voice_context_valid(peer,voice_context):return
 if not speak and voice_context.get("mode")=="manual":_context_question_status(peer,room,actor,line,voice_context);return
 var local:=peer==multiplayer.get_unique_id()
 if not local and (not game.session.online or not game.session.peer_connected_now(peer)):return
 var channel:="classmate:"+actor
 var serial:=_next_speech(channel) if speak else 0
 if speak:
  _track_character_audio(channel,serial,event_id,timing)
  _track_manual_speech(peer,voice_context,channel,serial,true)
 var delivery:=Characters.speech(Classmates.profile_for(actor),_speech_model(),3,mood,affect) if speak and _uses_class_voice() else {}
 var provider:=bool(delivery.get("ok",false))
 if local:_classmate_reply(room,class_id,actor,line,speak,mood,raised,serial,provider,gesture,affect,false,voice_context)
 else:
  _classmate_reply.rpc_id(peer,room,class_id,actor,line,speak,mood,raised,serial,provider,gesture,affect,false,voice_context)
  if speak:_classmate_reply(room,class_id,actor,line,speak,mood,raised,serial,provider,gesture,affect,true)
 if provider:
  speech_routes[_voice_key(channel,serial)]=_new_speech_route(channel,serial,room,actor,[] if local else [peer],game.lecture_classes.classroom_students.models.get(class_id+":"+actor),class_id,peer,7.2 if _natural_voice_context(voice_context) else 4.2)
  if voice_context.get("mode")=="manual":speech_routes[_voice_key(channel,serial)].erase("voice_token")
  _request_classmate_audio(peer,serial,actor,CharacterSpeech.complete(SpeechMath.display(line)),delivery)

@rpc("authority","call_remote","reliable")
func _classmate_reply(room: String,class_id: String,actor: String,line: String,speak: bool,mood := "steady",raised := false,serial := 0,provider := false,gesture := "",affect: Dictionary={},tracking_only: bool=false,voice_context: Dictionary={}) -> void:
 var manual: bool=voice_context.get("mode")=="manual"
 var selected:=not manual or (str(voice_context.get("token",""))==manual_conversation_nonce and _selected_conversation_current(false))
 var students: Node=game.lecture_classes.classroom_students
 var model: Node3D=students.models.get(class_id+":"+actor)
 var profile:=Classmates.profile_for(actor)
 if not is_instance_valid(model) or profile.is_empty():return
 if selected and not tracking_only and (not manual or str(voice_context.get("request_id",""))==manual_latest_request) and (conversation.visible or (manual and manual_detached)) and conversation_room==room and conversation_class==class_id and conversation_student==actor:
  if manual and speak:_apply_manual_text(SpeechMath.display(line),str(voice_context.get("request_id","")),true)
  else:_reset_manual_reveal();conversation_text.text=SpeechMath.display(line)
  conversation_scroll.set_deferred("scroll_vertical",0)
 elif not tracking_only and voice_room==room and voice_class==class_id and voice_student==actor and not speak:
  if is_instance_valid(natural_voice):natural_voice._error(line)
 if not speak:return
 var channel:="classmate:"+actor
 voice_channel_rooms[channel]=room
 var text:=CharacterSpeech.complete(SpeechMath.display(line))
 speech_player.configure(bool(game.client_preferences.values.teacher_speech),bool(game.client_preferences.values.teacher_subtitles))
 if not speech_player.accept(channel,str(profile.name),serial,text,3,model,null,1.0,{"expect_audio":provider,"character_id":actor,"conversation_id":class_id,"authoritative_audio":multiplayer.is_server(),"muted":tracking_only,"show_subtitles":not tracking_only,"reply_caption_fallback":not tracking_only,"reply_caption_range":7.2}):return
 _character_gesture(channel,model,mood,raised,gesture)
 reaction_pose[channel].speech_serial=serial;reaction_pose[channel].erase("requested_pose")
 reaction_pose[channel].affect=affect;reaction_pose[channel].person_id=actor
 if provider:pending_voice[_voice_key(channel,serial)]={"serial":serial,"teacher":actor,"text":text,"priority":3,"at":Time.get_ticks_msec(),"room":room}
 if not tracking_only:students.focus_on_player(class_id,actor)

func _request_classmate_audio(_peer: int,serial: int,actor: String,text: String,delivery: Dictionary) -> void:
 var key:=_provider_speech_key(actor,text,delivery)
 _request_reaction_audio("classmate:"+actor,serial,actor,text,key,13,delivery)

func _lecture_question_state(room: String) -> Dictionary:
 var state:=_lecture_host_state(room)
 if state.is_empty() or _ai_activity(room).get("phase","")!="lesson":return {}
 var presentation: Dictionary=game.school.presentation if is_same(state,game.school.activity) else state.get("teaching",{})
 return state if ClassLessonPlan.coverage_driven(state,presentation) else {}

func lecture_voice_requires_host(target: Dictionary) -> bool:
 # Clients must wait for host admission before suspending a coverage-driven
 # lecture. Other conversations keep their immediate local microphone pause.
 if not str(target.get("student","")).is_empty() or not Roster.has(str(target.get("id",""))):return false
 var room:=str(target.get("room",""))
 if multiplayer.is_server():return not _lecture_question_state(room).is_empty()
 var activity:=_ai_activity(room)
 if activity.get("phase","")!="lesson":return false
 if activity.has("coverage_driven"):return bool(activity.coverage_driven)
 var formal: Dictionary=game.school.activity
 # The formal public presentation deliberately omits its private curriculum.
 # Its released-source marker also identifies explicit offline curricula.
 return formal.get("room",{}).get("id","")==room and ((formal.get("kind","")=="lecture" and formal.get("ordinary_lecture",true)) or formal.get("ordinary_lab",false)) and (formal.has("lecture_curriculum") or ClassLessonPlan.coverage_driven(formal,game.school.presentation))

# Non-consuming admission information for callers that need to choose a
# teaching window. A previous action's exhausted allowance is not current.
func lecture_question_capacity(peer: int,room: String) -> int:
 if not multiplayer.is_server() or not game.session.roster.has(peer):return 0
 var state:=_lecture_question_state(room)
 if state.is_empty():return 0
 var activity:=_ai_activity(room)
 var budget: Dictionary=state.get("_lecture_question_budget",{})
 var completed:=int(state.get("lecture_metrics",{}).get("delivered_actions",0))
 if budget.get("class_id","")!=activity.get("id","") or budget.get("teacher","")!=activity.get("teacher","") or int(budget.get("completed",-1))!=completed:return 2
 return _remaining_question_slots(budget,_lecture_question_identity(peer))

func _lecture_question_identity(peer: int) -> String:
 var identity:=str(game.school.identities.get(peer,""))
 return "peer:"+str(peer) if identity.is_empty() else identity

static func _remaining_question_slots(budget: Dictionary,identity: String) -> int:
 return maxi(0,mini(4-int(budget.get("total",0)),2-int(budget.get("students",{}).get(identity,0))))

func _lecture_question_admission(peer: int,room: String,context: Dictionary={},onset: bool=false) -> String:
 var state:=_lecture_question_state(room)
 if state.is_empty():return "unrestricted"
 var activity:=_ai_activity(room)
 var completed:=int(state.get("lecture_metrics",{}).get("delivered_actions",0))
 var budget: Dictionary=state.get("_lecture_question_budget",{})
 var same_class: bool=budget.get("class_id","")==activity.get("id","") and budget.get("teacher","")==activity.get("teacher","")
 # Retries, clock ticks, reconnects and an unattended generation change must
 # not reopen the allowance for an action that has not actually been taught.
 if not same_class or int(budget.get("completed",-1))!=completed:
  var recording: Dictionary={}
  # An onset between presentations may span a completed action. Reuse that
  # live turn's reservation, without retaining cancelled or finished turns.
  if same_class and is_instance_valid(natural_voice):
   for previous in budget.get("turns",{}):
    var turn: Dictionary=budget.turns[previous]
    if not turn.submitted and natural_voice.is_current(int(turn.get("peer",0)),str(turn.get("token",""))):recording[previous]=turn
  budget={"class_id":str(activity.get("id","")),"teacher":str(activity.get("teacher","")),"completed":completed,"total":0,"students":{},"turns":recording}
  state._lecture_question_budget=budget
 var identity:=_lecture_question_identity(peer)
 var manual: bool=context.get("mode")=="manual"
 var token:=str(context.get("request_id","") if manual else context.get("token",""))
 var key:="%d:%d:%s:%s"%[peer,int(activity.get("_lecture_generation",0)),"manual" if manual else "voice",token] if not token.is_empty() else ""
 if not key.is_empty() and budget.turns.has(key):
  var accepted: Dictionary=budget.turns[key]
  if onset:return "existing"
  if accepted.submitted:return "duplicate"
  accepted.submitted=true
  return "accepted"
 if _remaining_question_slots(budget,identity)<=0:return "deferred"
 budget.total=int(budget.total)+1
 budget.students[identity]=int(budget.students.get(identity,0))+1
 if not key.is_empty():budget.turns[key]={"submitted":not onset,"peer":peer,"token":token}
 return "accepted"

func _defer_lecture_question(peer: int,room: String,teacher: String,context: Dictionary) -> void:
 var message:="The teacher is finishing this teaching step. Please ask again when it finishes."
 _report_voice_stage(peer,context,"response_failed",message)
 _context_question_status(peer,room,teacher,message,context)
 _resume_unaccepted_lecture_question(peer,room,context)

func _resume_unaccepted_lecture_question(peer: int,room: String,context: Dictionary) -> void:
 if not _natural_voice_context(context):return
 var state:=_lecture_question_state(room)
 if state.is_empty():return
 var turns: Dictionary=state.get("_lecture_question_budget",{}).get("turns",{})
 for turn: Dictionary in turns.values():
  if int(turn.get("peer",0))==peer and str(turn.get("token",""))==str(context.get("token","")):turn.submitted=true
 # A rejected turn never owns the teacher. Preserve accepted questions, but
 # resume_voice_channel also preserves admitted recordings before queue entry.
 if room not in ai_busy.values() and not questions.any(func(entry: Dictionary):return entry.get("room")==room and not entry.has("student")):
  resume_voice_channel(room,room)

func _lecture_recording_pending(room: String) -> bool:
 if not multiplayer.is_server() or not is_instance_valid(natural_voice):return false
 var state:=_lecture_question_state(room)
 for turn: Dictionary in state.get("_lecture_question_budget",{}).get("turns",{}).values():
  if not turn.submitted and natural_voice.is_current(int(turn.get("peer",0)),str(turn.get("token",""))):return true
 return false

func _queue_question(peer: int,room: String,content: Variant,expected_teacher: String="",expected_class: String="",voice_context: Dictionary={}) -> void:
 var received_ms:=Time.get_ticks_msec()
 if not multiplayer.is_server() or not game.session.roster.has(peer):return
 if not _voice_context_valid(peer,voice_context):return
 var activity: Dictionary=_ai_activity(room)
 var teacher:=str(activity.get("teacher",""))
 if not Roster.has(teacher):return
 if not _matches_selected_target(activity,expected_teacher,expected_class):
  if Roster.has(expected_teacher):_context_question_status(peer,room,expected_teacher,"The selected character or class has changed. Please select them again.",voice_context)
  return
 if not game.lecture_classes._inside(peer,room):
  _context_question_status(peer,room,teacher,"Please stay in the classroom to ask a question.",voice_context)
  return
 if activity.get("phase","")=="office_hours" and not _office_question_in_range(peer,room,voice_context):
  _context_question_status(peer,room,teacher,"Move closer to the instructor and try again.",voice_context)
  return
 var count:=0
 for entry in questions:
  if int(entry.peer)==peer:count+=1
 if questions.size()>=32 or count>=4:
  _report_voice_stage(peer,voice_context,"response_failed","The question queue is full. Let the teacher answer a queued question first.")
  _context_question_status(peer,room,teacher,"The question queue is full. Let the teacher answer a queued question first.",voice_context)
  _resume_unaccepted_lecture_question(peer,room,voice_context)
  return
 var admission:=_lecture_question_admission(peer,room,voice_context)
 if admission=="deferred":
  _defer_lecture_question(peer,room,teacher,voice_context)
  return
 if admission=="duplicate":
  _context_question_status(peer,room,teacher,"This question has already been accepted.",voice_context)
  return
 var invitation: Dictionary=voice_invitations.get(peer,{})
 if invitation.get("room","")==room and invitation.get("class_id","")==activity.get("id",""):
  invitation.waiting=false;invitation.phase="answering";invitation.until=Time.get_ticks_msec()+120000
 questions.append({"peer":peer,"room":room,"teacher":teacher,"class":str(activity.get("id","")),"content":content,"voice_context":voice_context,"stamp":voice_context_stamp(peer,room),"_timing":{"host_received_ms":received_ms,"input_kind":"microphone" if content is PackedByteArray else "typed"}})
 if game.host_openai.busy or not ai_busy.is_empty() or questions.size()>1:
  _context_question_status(peer,room,teacher,"Question queued. Position %d."%questions.size(),voice_context)
 _next_question()

func _question_status(peer: int,room: String,teacher: String,message: String) -> void:
 if peer==multiplayer.get_unique_id():_dialogue_reply(room,teacher,message)
 elif game.session.online and game.session.peer_connected_now(peer):_dialogue_reply.rpc_id(peer,room,teacher,message)

func _next_question() -> void:
 if not _sync_character_profile():return
 if questions.is_empty() or ai_busy.size()>=3:return
 var selected:=-1
 for index in questions.size():
  var candidate: Dictionary=questions[index]
  var channel:="classmate:"+str(candidate.student) if candidate.has("student") else str(candidate.get("teacher",""))
  if not ai_busy.has(int(candidate.peer)) and channel not in question_channels.values():selected=index;break
 if selected<0:return
 var entry: Dictionary=questions.pop_at(selected)
 if not voice_context_stamp_current(int(entry.peer),entry.get("stamp",{}),true) or not _voice_context_valid(int(entry.peer),entry.get("voice_context",{})):return
 var timing: Dictionary=entry.get_or_add("_timing",{})
 timing.queue_started_ms=Time.get_ticks_msec()
 if timing.has("host_received_ms"):timing.queue_wait_ms=int(timing.queue_started_ms)-int(timing.host_received_ms)
 if entry.has("student"):
  var channel:="classmate:"+str(entry.student)
  timing.owner=_reserve_question(int(entry.peer),str(entry.room),channel,channel,entry.stamp,entry.get("voice_context",{}))
  _answer_classmate(entry);return
 var peer: int=entry.peer
 var room: String=entry.room
 var teacher: String=entry.teacher
 if not game.session.roster.has(peer):return
 var activity:=_ai_activity(room)
 if str(activity.get("id",""))!=entry.class or str(activity.get("teacher",""))!=teacher:
  _context_question_status(peer,room,teacher,"The conversation ended before the teacher could answer.",entry.get("voice_context",{}))
  return
 if activity.get("phase","")=="office_hours" and not _office_question_in_range(peer,room,entry.get("voice_context",{})):
  _context_question_status(peer,room,teacher,"Move closer to the instructor and try again.",entry.get("voice_context",{}))
  return
 var pos: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.ZERO)
 timing.owner=_reserve_question(peer,room,room,teacher,entry.stamp,entry.get("voice_context",{}))
 _context_question_status(peer,room,teacher,"The teacher is answering…",entry.get("voice_context",{}))
 if entry.content is PackedByteArray:_transcribe_question(peer,room,teacher,entry.class,entry.content,pos,entry.get("voice_context",{}),timing)
 else:_answer_question(peer,room,teacher,entry.class,entry.content,pos,entry.get("voice_context",{}),timing)

func cancel_hand_invitation(peer: int,room: String,class_id: String) -> void:
 var invitation: Dictionary=voice_invitations.get(peer,{})
 if invitation.get("room","")!=room or invitation.get("class_id","")!=class_id:return
 voice_invitations.erase(peer)
 _set_hand_hold(room,false)
 _debug_event(room,"hand_invitation_cancelled",{"peer":peer,"class_id":class_id})

func _hand_hold_active(room: String) -> bool:
 return _hand_hold_state(room,true)

func _hand_hold_state(room: String,include_idle_followup: bool) -> bool:
 if not multiplayer.is_server():return false
 var activity:=_ai_activity(room)
 var now:=Time.get_ticks_msec()
 for peer in voice_invitations.keys():
  var invitation: Dictionary=voice_invitations[peer]
  if invitation.get("room","")!=room or not invitation.has("phase"):continue
  var valid: bool=activity.get("phase","")=="lesson" and invitation.get("class_id","")==activity.get("id","") and invitation.get("identity","")==str(game.school.identities.get(peer,"")) and game.lecture_classes._inside(int(peer),room)
  if valid and invitation.phase=="answering":
   if ai_busy.has(peer) or questions.any(func(entry):return int(entry.peer)==int(peer)) or (is_instance_valid(speech_player) and (speech_player.active.has(room) or speech_player.presentations.has(room))):
    if now<int(invitation.until):return true
   else:
    invitation.phase="followup";invitation.waiting=true;invitation.until=now+LectureRuntime.HAND_FOLLOWUP_GRACE_MS
    invitation.hard_until=now+180000
    _debug_event(room,"hand_invitation_followup",{"peer":peer})
  var followup_input:=false
  if valid and invitation.phase in ["waiting","followup"]:
   var recording_now: bool=is_instance_valid(natural_voice) and natural_voice.addressed_speech_active(int(peer))
   var typing_now: bool=game.session.has_method("chat_typing_active") and game.session.chat_typing_active(int(peer))
   followup_input=recording_now or typing_now
   if invitation.phase=="followup":invitation.until=LectureRuntime.hand_followup_deadline(now,int(invitation.until),int(invitation.hard_until),recording_now or typing_now)
   elif recording_now or typing_now:invitation.until=mini(int(invitation.hard_until),maxi(int(invitation.until),now+8000))
  if not valid or now>=int(invitation.until):
   voice_invitations.erase(peer)
   _set_hand_hold(room,false)
   _debug_event(room,"hand_invitation_expired",{"peer":peer})
   continue
  if not include_idle_followup and invitation.phase=="followup" and not followup_input:continue
  return true
 return false

func lesson_question_active(room: String) -> bool:
 var state:=_lecture_host_state(room)
 if state.has("question_visual_transaction"):return true
 if bool(_ai_activity(room).get("npc_voice_question",false)):return true
 if _hand_hold_active(room):return true
 # A physical annotation holds narration at its current part, but must not
 # pause its own walking/stroke clock as though that hold were a question.
 if is_instance_valid(speech_player) and speech_player.has_suspended(room) and not state.get("presentation_annotation_busy",false):return true
 return room in ai_busy.values() or _lecture_recording_pending(room) or questions.any(func(entry: Dictionary):return entry.get("room")==room and not entry.has("student"))

func _reserve_question(peer: int,room: String,busy_channel: String,actor: String,stamp: Dictionary,context: Dictionary) -> int:
 question_sequence+=1
 ai_busy[peer]=busy_channel;question_channels[peer]=actor
 question_owners[peer]={"owner":question_sequence,"epoch":character_epoch,"stamp":stamp,"context":context,"room":room,"channel":busy_channel if busy_channel!="ambient" else actor}
 if busy_channel==room and _ai_activity(room).get("phase","")=="lesson":
  if is_instance_valid(speech_player):speech_player.pause_for_interruption(room)
  if game.session.online:
   for recipient in _voice_recipients(room):_voice_pause.rpc_id(recipient,room,true)
 return question_sequence

func _question_owned(peer: int,epoch: int,owner: int) -> bool:
 return epoch==character_epoch and int(question_owners.get(peer,{}).get("owner",0))==owner

func _release_question(peer: int,epoch: int,owner: int=0) -> bool:
 # Even within the same class/host epoch, a retired coroutine cannot release
 # a newer reservation for the same peer.
 if not _question_owned(peer,epoch,owner):return false
 ai_busy.erase(peer);question_channels.erase(peer);question_owners.erase(peer)
 return true

func _answer_question(peer: int,room: String,id: String,class_id: String,question: String,pos: Vector3,voice_context: Dictionary={},timing: Dictionary={}) -> void:
 var epoch:=character_epoch
 await _answer_question_inner(peer,room,id,class_id,question,pos,voice_context,timing)
 if _release_question(peer,epoch,int(timing.get("owner",0))) and is_instance_valid(speech_player):resume_voice_channel(room,room)

func _current_lecture_check(room: String,stage: Dictionary) -> String:
 var state: Dictionary=game.lecture_classes.classes.get(room,{})
 if state.is_empty() and game.school.activity.get("room",{}).get("id","")==room:state=game.school.activity
 var prompt: Dictionary=state.get("lecture_check_prompt",{})
 if stage.is_empty() or int(prompt.get("segment",-1))!=int(stage.get("index",0)):return ""
 return str(prompt.get("line",""))

func _answer_question_inner(peer: int,room: String,id: String,class_id: String,question: String,pos: Vector3,voice_context: Dictionary={},timing: Dictionary={}) -> void:
 var activity:=_ai_activity(room)
 if not multiplayer.is_server() or activity.get("id","")!=class_id or activity.get("teacher","")!=id:
  return
 var epoch:=character_epoch
 var identity:=str(game.school.identities.get(peer,""))
 if identity.is_empty():return
 var stage: Dictionary={}
 if activity.get("phase","")=="lesson":stage=game.lecture_classes._stage(activity) if activity.has("teaching") else game.school.teaching_stage()
 var person:=Characters.teacher(id)
 var model:=_model_for_room(room,id)
 var observations:=_character_observations(peer,model,activity)
 var lab_evidence:=_ac_measurement_context(peer,activity) if room=="ac_lab" else ""
 var lesson_state:=_lecture_host_state(room)
 var can_show: bool=not lesson_state.is_empty() and activity.get("phase","")=="lesson"
 var visual:=Visuals.description(lesson_state) if can_show else {}
 var wants_visual:=can_show and Visuals.requested(question,not visual.is_empty())
 var extra:={"observations":observations,"teaching_step":stage,"station_readings":lab_evidence,"current_display":visual,"wants_visual":wants_visual,"available_actions":CharacterInteraction.ACTIONS,"diagnostic_local":peer==multiplayer.get_unique_id()}
 _attach_encounter(extra,peer,room)
 var check_prompt:=_current_lecture_check(room,stage)
 if not check_prompt.is_empty():
  extra.intention="The following was your most recent classroom question. If the student is answering it, give direct feedback using the current teaching material. If they are asking something else, answer their actual question. Your previous prompt: "+check_prompt
 extra._timing=timing.duplicate(true)
 if voice_context.get("mode")=="manual":extra._text_progress=func(spoken: String):_context_stream_status(peer,room,id,spoken,voice_context)
 if can_show:
  extra.intention=str(extra.get("intention",""))+" Answer the actual question first. For another explanation, use a different concise analogy, example or diagram instead of repeating the lecture. Unrelated conversation and physical action requests are not curriculum clarification requests."
 var captured_activity:=_character_activity_stamp(activity)
 extra._valid=func():return _question_owned(peer,epoch,int(timing.get("owner",0))) and _character_context_current(epoch,captured_activity) and str(game.school.identities.get(peer,""))==identity and _voice_context_valid(peer,voice_context)
 _attach_thinking(extra,{"id":id,"room":room,"class_id":class_id})
 _enable_sentence_prefetch(extra,peer,room)
 var client: Node=game.host_openai
 _report_voice_stage(peer,voice_context,"response_generating")
 var prepared:=await character_interaction.prepare(client,person,identity,activity,question,extra)
 var current_class:=_ai_activity(room)
 var valid: bool=not prepared.get("cancelled",false) and bool(extra._valid.call())
 if not valid:
  var cancelled:={"prepared":prepared,"turn":prepared.turn,"line":"","source":"cancelled","fallback_reason":"activity_changed","event_id":prepared.event_id}
  character_interaction.record(cancelled,false);return
 var turn: Dictionary=prepared.turn
 var action:=str(turn.interpretation.get("requested_action",""))
 if action.is_empty():action=_character_action(question)
 if can_show and Visuals.presentation_request(question).get("op","") in ["move_aside","slide_visibility"]:action=""
 var willingness:=CharacterBehavior.action_willingness(person,action,turn.relationship,str(prepared.activity.get("phase","")),turn.decision,turn.get("emotions",{}))
 prepared.context.action_willingness=willingness
 var permitted: bool=(action.is_empty() or bool(willingness.accepted)) and not turn.get("closed",false) and not turn.get("quiet",false) and turn.get("strategy","") not in ["refuse","refuse_help","return_to_work","ignore","walk_away","dismiss"]
 if permitted and not action.is_empty():
  var target:=_character_action_point(room,action,pos)
  var accepted:=false
  if bool(observations.player_visible):
   if action in CharacterMotion.POSES and target.is_finite() and bool(observations.get("has_arms",false)):
    _clear_reaction_pose(room)
    reaction_pose[room]={"model":model,"until":Time.get_ticks_msec()+3200,"requested_pose":action,"point":target,"mood":turn.emotion}
    accepted=true
   elif action in ["approach","approach_board"]:
    accepted=_approach_in_lab(room,model,target) if room in ["ac_lab","dc_lab"] else _request_classroom_route(room,id,"conversation:"+str(Time.get_ticks_msec()),target,1.6,peer,Time.get_ticks_msec()+14000)
  prepared.context.executed_action=_character_action_status(action,accepted)
  prepared.context.executed_action.current_posture="standing"
  prepared.extra.executed_action=prepared.context.executed_action
  prepared.extra.wants_visual=false
 elif permitted and can_show:
  var presentation:=Visuals.presentation_request(question)
  var visual_file:=Visuals.file_request(question)
  var formal_lesson:=is_same(lesson_state,game.school.activity)
  var outcome:=""
  if presentation.get("op","")=="move_aside":
   var moved:=_stand_beside_slide(room,id,"question-"+str(Time.get_ticks_msec()))
   outcome="The instructor is moving to an unobstructed position beside the board." if moved else "No unobstructed standing route beside the board is available."
  elif not visual_file.is_empty():outcome=Visuals.use_local_file(lesson_state,visual_file,game.lecture_classes._now(),formal_lesson) if peer==multiplayer.get_unique_id() else "The session host manages saved animations."
  elif presentation.get("op","")=="pin_slide":outcome=Visuals.pin_slide(lesson_state,int(stage.get("index",-1)),game.lecture_classes._now(),formal_lesson) if peer==multiplayer.get_unique_id() else "The session host manages slide attachments."
  elif not presentation.is_empty() and Visuals.apply(lesson_state,presentation,game.lecture_classes._now(),formal_lesson):outcome=str(presentation.reply)
  if not outcome.is_empty():
   _publish_lecture_display(room,lesson_state)
   prepared.context.executed_action={"action":"presentation_control","result":outcome}
   prepared.extra.executed_action=prepared.context.executed_action
   prepared.extra.wants_visual=false
 var result:=await character_interaction.generate(client,prepared)
 current_class=_ai_activity(room)
 valid=not result.get("cancelled",false) and bool(extra._valid.call())
 if current_class.get("phase","")=="office_hours":valid=valid and _office_question_in_range(peer,room,voice_context)
 if not valid:character_interaction.record(result,false);return
 var plan: Dictionary=result.get("plan",{})
 var requested_visual_failed:=not str(result.get("visual_error","")).is_empty()
 if plan.get("action")!=null:
  var live: Dictionary=game.lecture_classes.classes.get(room,{})
  var applied:=false
  if permitted and can_show and plan.action is Dictionary and plan.action.get("op","")=="board":
   var request_id:=str(result.get("event_id","question:"+str(timing.get("owner",0))))
   applied=_queue_question_board(lesson_state,plan.action.get("commands",plan.action.get("command")),int(stage.get("index",0)),request_id)
   if applied:
    var transaction:=_begin_question_visual(room,lesson_state,request_id,int(stage.get("index",0)))
    _perform_question_board(room,lesson_state)
    # The answer accompanies a drawing that has actually begun. Starting it
    # here avoids the suspended-speech/readiness circular dependency.
    while bool(extra._valid.call()) and is_same(lesson_state.get("question_visual_transaction",{}),transaction) and transaction.get("phase","") in ["starting","approaching"]:
     await get_tree().create_timer(.05,false).timeout
    if not bool(extra._valid.call()):character_interaction.record(result,false);return
    applied=transaction.get("phase","")!="failed" and int(transaction.get("started_ms",0))>0
   requested_visual_failed=not applied
  elif permitted and can_show:
   var demonstration: Dictionary={}
   if plan.action is Dictionary and plan.action.get("op","") in ["create","present"]:
    demonstration=_begin_question_visual(room,lesson_state,str(result.get("event_id","visual:"+str(timing.get("owner",0)))),int(stage.get("index",0)))
   applied=Visuals.apply(lesson_state,plan.action,game.lecture_classes._now(),is_same(lesson_state,game.school.activity))
   if not demonstration.is_empty():
    demonstration.mode="presentation" if plan.action.get("op","")=="present" else "animation"
    demonstration.phase=("preparing" if demonstration.mode=="presentation" else "demonstrating") if applied else "failed"
    demonstration.started_ms=Time.get_ticks_msec();demonstration.sample_ms=Time.get_ticks_msec()
    demonstration.animation_remaining_ms=clampi(roundi(float(plan.action.get("scene",{}).get("duration",3.))*1000.),1000,15000)
    if not applied:demonstration.error="The requested animation was not valid."
   if applied:_publish_lecture_display(room,lesson_state)
   if not demonstration.is_empty() and demonstration.mode=="presentation":
    if applied:
     var readiness:=await _wait_question_presentation_ready(room,lesson_state,demonstration,extra._valid)
     if readiness=="cancelled":character_interaction.record(result,false);return
     applied=readiness=="ready"
     if not applied:result.visual_error=str(demonstration.get("error","The supplementary visual could not be displayed."))
    else:_finish_question_visual(room,lesson_state,demonstration,true)
  requested_visual_failed=not applied
  prepared.extra.executed_action={"action":"visual_plan","succeeded":applied}
  _debug_event(room,"visual_command",{"action":plan.action,"accepted":applied})
 if requested_visual_failed:
  CharacterInteraction.visual_failure(result,str(result.get("visual_error","The requested visual action could not be applied to the current board.")))
  _debug_event(room,"question_visual_failed",{"error":result.visual_error,"event_id":result.get("event_id","")})
 if current_class.has("visual_playback"):game.lecture_classes._publish()
 _mark_character_response_ready(result,timing)
 character_interaction.record(result,true)
 if not bool(prepared.extra.get("executed_action",{}).get("accepted",prepared.extra.get("executed_action",{}).get("succeeded",false))) and str(turn.get("pose","")) in CharacterMotion.POSES:
  _character_gesture(room,model,str(result.emotion),false,str(turn.pose))
 if result.silent:
  _report_voice_stage(peer,voice_context,"intentional_silence")
  if attention.has(room):attention[room].until=Time.get_ticks_msec()
  _context_question_status(peer,room,id,"",voice_context)
  return
 if result.source=="technical_unavailable":
  _report_voice_stage(peer,voice_context,"response_failed",str(result.get("technical_status","Character response unavailable.")))
  _context_question_status(peer,room,id,str(result.get("technical_status","Character response unavailable.")),voice_context)
  return
 var reply: String=str(result.line)
 _debug_event(room,"student_dialogue",{"question":question if peer==multiplayer.get_unique_id() else "[remote player transcript omitted]","reply":reply if peer==multiplayer.get_unique_id() else "[remote player reply omitted]","speaker":id,"local_speaker":peer==multiplayer.get_unique_id(),"source":result.get("source",""),"event_id":result.get("event_id","")})
 if peer==multiplayer.get_unique_id():_record_campus_conversation("student_dialogue",{"room":room,"speaker":id,"question":question,"reply":reply,"source":result.get("source",""),"event_id":result.get("event_id","")})
 # Ordinary conversation already answered the question. Only explicit
 # understanding-check feedback can request a structured curriculum review.
 _report_voice_stage(peer,voice_context,"response_generated")
 _context_question_status(peer,room,id,reply,voice_context,true)
 if not reply.is_empty():
  _publish_attention(room,id,pos)
  if current_class.get("phase","")=="lesson":
   present_class_reaction(room,id,reply,3,str(result.event_id),timing,peer,voice_context)
   var transaction: Dictionary=lesson_state.get("question_visual_transaction",{})
   if not transaction.is_empty():
    transaction.reply_serials.append(int(speech_serial.get(room,0)))
    sync_presentation_speech(room,lesson_state)
  else:
   var serial:=_next_speech(room)
   _track_character_audio(room,serial,str(result.event_id),timing)
   _track_manual_speech(peer,voice_context,room,serial)
   _show_reaction(room,id,reply,pos,serial,3,false,str(result.emotion))
   _broadcast_reaction(room,id,reply,pos,serial,3)
 if reaction_pose.has(room):reaction_pose[room].erase("requested_pose")

@rpc("any_peer","call_remote","reliable")
func _ask(room: String,intent: String,phone_id: String,expected_teacher: String,expected_class: String) -> void:
 if multiplayer.is_server() and _valid_selected_target(expected_teacher,expected_class):_dialogue_request(multiplayer.get_remote_sender_id(),room,intent,phone_id,expected_teacher,expected_class)
func _dialogue_request(peer: int,room: String,intent: String,phone_id: String="",expected_teacher: String="",expected_class: String="") -> void:
 if not game.session.roster.has(peer) or intent not in ["inspect_circuit","evaluate_led","hand_phone","reclaim_phone"]:return
 var activity:=_ai_activity(room)
 if not _matches_selected_target(activity,expected_teacher,expected_class):return
 var id:=str(activity.get("teacher",""))
 var point:=_teacher_position(room)
 var pos: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
 if not Roster.has(id) or not pos.is_finite() or not game.campus.registry.room_contains(room,pos):return
 if not (room=="ac_lab" and intent=="inspect_circuit") and (not point.is_finite() or pos.distance_to(point)>3.6):return
 var now:=Time.get_ticks_msec()
 if now-int(last_dialogue.get(peer,-1000))<350:return
 last_dialogue[peer]=now
 var reply: String
 if activity.get("phase","")=="assignment" and intent in ["inspect_circuit","evaluate_led"]:
  reply="Circuit checks and evaluation are your own work during this assessment."
 elif intent in ["hand_phone","reclaim_phone"]:
  reply=game.smartphones.teacher_handoff(peer,room,id,intent=="reclaim_phone",phone_id)
 elif room=="ac_lab" and intent=="inspect_circuit":
  reply=_ac_measurement_context(peer,activity)
  if reply.is_empty():reply="Come to your assigned or nearest available AC bench so I can inspect its instruments."
 else:
  reply=_inspect_student_circuit(peer,room,id,activity,intent=="evaluate_led")
 var identity:=str(game.school.identities.get(peer,""))
 if identity.is_empty():return
 var request:=str({"inspect_circuit":"Please inspect my circuit.","evaluate_led":"Please evaluate my LED circuit.","hand_phone":"Please hold my phone.","reclaim_phone":"May I have my phone back?"}.get(intent,""))
 var extra:={"executed_action":{"action":intent,"result":reply},"station_readings":reply,"intention":"Respond to the confirmed operation in your own voice. The exact instrument or custody result is displayed separately. Do not invent another action, measurement, grade, or safety guarantee.","_valid":func():return str(game.school.identities.get(peer,""))==identity and game.lecture_classes._inside(peer,room)}
 var result:=await generate_character_exchange(Characters.teacher(id),identity,activity,request,extra)
 if result.is_empty() or result.get("cancelled",false):return
 var commentary:=str(result.get("line",""))
 var display:="Result: "+reply+("\n\n"+commentary if not commentary.is_empty() and commentary!=reply else "")
 if peer==multiplayer.get_unique_id():_dialogue_reply(room,id,display)
 elif game.session.online and game.session.peer_connected_now(peer):_dialogue_reply.rpc_id(peer,room,id,display)
 if not commentary.is_empty():
  var serial:=_next_speech(room)
  _show_reaction(room,id,commentary,point,serial,2,false,str(result.emotion))
  _broadcast_reaction(room,id,commentary,point,serial,2)

func _ac_measurement_context(peer: int,activity: Dictionary) -> String:
 if not multiplayer.is_server() or not game.lecture_classes._inside(peer,"ac_lab"):return ""
 var position: Vector3=game.lecture_classes._position(peer)
 var identity:=str(game.school.identities.get(peer,""))
 var roster_entry: Dictionary=activity.get("students",{}).get(identity,{})
 var assigned:=int(roster_entry.get("bench",-1))
 var closest:=2.8
 var bench:=-1
 for index in game.session.labs.size():
  if assigned>=0 and index!=assigned:continue
  if assigned<0 and (activity.get("students",{}).values().any(func(member):return member.get("bench",-1)==index)
    or game.lecture_classes.lab_practice.work.get("bench",-1)==index):continue
  var point: Vector3=game.session.labs[index].positions.get("power",Vector3.INF)
  var distance:=position.distance_to(point)
  if distance<closest:closest=distance;bench=index
 if bench<0:return ""
 var lab: RefCounted=game.session.labs[bench]
 var text: String="Station %d · %d connected leads. "%[bench+1,lab.completed().size()]
 var fault: String=lab.readings.get("fault","")
 if not fault.is_empty():return text+"The simulator reports: "+fault.left(145)+". Verify wiring while power is off."
 if not lab.powered:return text+"Supply off. Check the connections and meter ranges before powering on."
 var volts: Array=lab.readings.get("voltmeters",[])
 var amps: Array=lab.readings.get("ammeters",[])
 return text+"Supply on at %.1f Hz. Highest voltmeter %.2f V RMS, highest ammeter %.4f A RMS. Zero can indicate an open path or unconnected meter."%[
  lab.frequency,float(volts.max()) if not volts.is_empty() else 0.,float(amps.max()) if not amps.is_empty() else 0.]

func _inspect_student_circuit(peer: int,room: String,teacher: String,activity: Dictionary,evaluate: bool=false) -> String:
 var office_hours: bool=activity.get("phase","")=="office_hours"
 var circuit_lesson: bool=activity.get("phase","")=="lesson" and activity.get("course","")=="ETY155"
 if not multiplayer.is_server() or room!="dc_lab" or not (office_hours or circuit_lesson) or str(activity.get("teacher",""))!=teacher:return "Circuit inspection is available during the DC circuit lesson or office hours."
 var events: Node=game.lecture_classes.classroom_events
 if not is_instance_valid(events) or not bool(events.enabled):return "Circuit inspection is unavailable right now."
 var identity:=str(game.school.identities.get(peer,""))
 if identity.is_empty() or not game.lecture_classes._inside(peer,room):return "Your student profile is unavailable."
 if not office_hours and int(activity.get("students",{}).get(identity,{}).get("peer",0))!=peer:return "Sign into this lesson before asking me to inspect your circuit."
 if not is_instance_valid(game.dc_lab):return "The DC benches are unavailable."
 var selected: Array=[]
 for index in mini(3,game.dc_lab.benches.size()):
  var station: RefCounted=game.dc_lab.benches[index]
  if int(station.board_owner)!=peer or station.board.is_empty():continue
  if game.campus.registry.locate(game.dc_lab.bench_position(index))!=room:continue
  selected.append(index)
 if selected.is_empty():return "Place your own board on a DC bench before asking me to inspect it."
 if selected.size()>1:return "You have boards at more than one DC bench. Leave one placed board to choose which circuit I should inspect."
 var bench:=int(selected[0])
 var board_station: RefCounted=game.dc_lab.benches[bench]
 if board_station.linked:return "Bench %d is linked to another bench. Separate the circuits before I inspect this board."%(bench+1)
 if board_station.board_held or board_station.board_stowed or not board_station.board_simulating():return "Place and connect your board at bench %d so the simulator can inspect its current circuit."%(bench+1)
 if board_station.solved_board_epoch!=board_station.board_epoch or board_station.solved_revision!=board_station.revision:return "Bench %d changed since the last solver step. Wait for the host simulation to update before I comment on this circuit."%(bench+1)
 var solved: Dictionary=board_station.result
 if solved.is_empty():return "The host has not produced a solver result for bench %d yet. Try again after the circuit updates."%(bench+1)
 if not bool(solved.get("ok",false)):return "Bench %d currently reports a solver fault. Switch off power and check the wiring before changing connections."%(bench+1)
 if evaluate:
  var result: Dictionary=InventionRubric.evaluate_led(board_station)
  return "LED objective · Bench %d: %s"%[bench+1,str(result.message)]
 return "The host solver has a result for your placed board at bench %d. That confirms only the current simulation state; explain the connections and compare an actual meter reading with your prediction."%(bench+1)
@rpc("authority","call_remote","reliable")
func _dialogue_reply(room: String,id: String,response: String) -> void:
 if not conversation.visible or conversation_room!=room or not conversation_student.is_empty() or not Roster.has(id):
  if voice_room==room and is_instance_valid(voice_hint):
   var lower:=response.to_lower()
   if ["unavailable","failed","error","not recognized","enable ","ended","limit","could not"].any(func(word):return word in lower):
    if is_instance_valid(natural_voice):natural_voice._error(response)
  return
 if str(conversation.get_meta("selected_character_id",""))!=id or not _selected_conversation_current():return
 conversation_name.text=str(Roster.entry(id).name)
 conversation_text.text=SpeechMath.display(response)
 conversation_scroll.set_deferred("scroll_vertical",0)

## A departure is considered only after this host has observed the student in
## an actual classroom chair. Lecture seating is free; no chair is assigned.
func _observe_classroom_seats() -> void:
 if not is_instance_valid(game) or not is_instance_valid(game.lecture_classes):return
 var classroom_events: Node=game.lecture_classes.classroom_events
 if not is_instance_valid(classroom_events) or not bool(classroom_events.enabled):
  seat_watch.clear();return
 var now:=Time.get_ticks_msec()/1000.0
 var active: Dictionary={}
 for room in LECTURE_ROOMS:
  var activity: Dictionary=game.lecture_classes.classes.get(room,{})
  if activity.get("phase","")!="lesson":continue
  var class_id:=str(activity.get("id",""))
  for identity in activity.get("students",{}):
   var peer:=int(activity.students[identity].get("peer",0))
   if not game.session.roster.has(peer) or not game.lecture_classes._inside(peer,room):continue
   var point: Vector3=game.lecture_classes._position(peer)
   if not point.is_finite():continue
   var key:=str(peer)
   active[key]=true
   var seated:=false
   var seat_point:=Vector3.ZERO
   for chair in game.chairs:
    if is_instance_valid(chair) and chair.occupant==peer and game.campus.registry.locate(chair.global_position)==room:
     seated=true;seat_point=chair.global_position;break
   var state: Dictionary=seat_watch.get(key,{})
   if str(state.get("class_id",""))!=class_id or str(state.get("identity",""))!=str(identity):state={"class_id":class_id,"identity":str(identity),"room":room,"saw_seat":false,"left_at":0.0,"seat_point":Vector3.ZERO,"next_notice":0.0}
   if seated:
    state.saw_seat=true;state.left_at=0.0;state.seat_point=seat_point
   elif state.saw_seat:
    if float(state.left_at)<=0.0:state.left_at=now
    var exempt:=false
    var events: Node=game.lecture_classes.classroom_events
    if is_instance_valid(events) and is_instance_valid(events.service):
     var event_state: Dictionary=events.service.rooms.get(room,{})
     var round: Variant=event_state.get("round")
     exempt=round!=null and is_instance_valid(round) and not round.closed and event_state.get("hands")!=null and str(event_state.hands.selected)==str(identity)
    if exempt:state.left_at=now
    elif now-float(state.left_at)>=8.0 and now>=float(state.next_notice) and point.distance_to(state.seat_point)>=2.0:
     state.next_notice=now+60.0
     report_event(peer,room,"seat_departure",point,.35)
   seat_watch[key]=state
 for key in seat_watch.keys():
  if not active.has(key):seat_watch.erase(key)

## Host observation used only to prioritize an optional classroom question.
## It never assigns a seat, starts discipline, or changes a grade.
func classroom_distracted(room: String,class_id: String,identity: String,now: float) -> bool:
 if not multiplayer.is_server() or not is_finite(now):return false
 var activity: Dictionary=game.lecture_classes.classes.get(room,{})
 if activity.get("phase","")!="lesson" or str(activity.get("id",""))!=class_id:return false
 var peer:=int(activity.get("students",{}).get(identity,{}).get("peer",0))
 if peer<=0 or not game.session.roster.has(peer) or not game.lecture_classes._inside(peer,room):return false
 var state: Dictionary=seat_watch.get(str(peer),{})
 if not bool(state.get("saw_seat",false)) or str(state.get("class_id",""))!=class_id or str(state.get("identity",""))!=identity or str(state.get("room",""))!=room:return false
 var left_at:=float(state.get("left_at",0.0))
 var point: Vector3=game.lecture_classes._position(peer)
 var seat_point: Vector3=state.get("seat_point",Vector3.ZERO)
 return left_at>0.0 and now-left_at>=5.0 and point.is_finite() and point.distance_to(seat_point)>=2.0

## Server-only entry point. Message context is used transiently and is not stored.
func report_equipment_fault(peer: int,station: int,action: Dictionary,before: Dictionary) -> void:
 if not multiplayer.is_server() or not game.session.roster.has(peer) or station<0 or station>=game.session.labs.size() or action.is_empty():return
 var lab: RefCounted=game.session.labs[station]
 var previous:=str(before.get("readings",{}).get("fault",""))
 var current:=str(lab.readings.get("fault",""))
 if current.is_empty() or current==previous:return
 var at: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
 if not at.is_finite() or game.campus.registry.locate(at)!="ac_lab":return
 verified_incidents.append({"peer":peer,"station":station,"kind":"equipment_fault","fault":current.left(120),"time":Time.get_ticks_msec()})
 if verified_incidents.size()>64:verified_incidents.pop_front()
 report_event(peer,"ac_lab","lab_hazard",at,1.0,{"verified_station":station,"verified_fault":current.left(120)})

func report_projectile_impact(id: int) -> void:
 if not multiplayer.is_server() or not is_instance_valid(game.classroom_projectiles):return
 var incident: Dictionary=game.classroom_projectiles.impacts.get(id,{})
 if incident.is_empty() or Time.get_ticks_msec()-int(incident.get("time",0))>1000:return
 report_event(int(incident.peer),str(incident.room),"thrown_object",incident.position,.8 if incident.kind=="property" else 1.0,{"impact_id":id,"impact_kind":str(incident.kind)})

func report_event(peer: int,room: String,kind: String,position: Vector3,severity: float,context: Dictionary={}) -> bool:
 if not multiplayer.is_server() or not game.session.roster.has(peer) or not position.is_finite() or not _sync_character_profile():return false
 if kind=="thrown_object":
  var impact_id:=int(context.get("impact_id",-1))
  var impact: Dictionary=game.classroom_projectiles.impacts.get(impact_id,{}) if is_instance_valid(game.classroom_projectiles) else {}
  if impact.is_empty() or int(impact.get("peer",0))!=peer or str(impact.get("room",""))!=room or impact.get("position",Vector3.INF)!=position or Time.get_ticks_msec()-int(impact.get("time",0))>1000:return false
  game.classroom_projectiles.impacts.erase(impact_id)
 if kind=="lab_hazard":
  var station:=int(context.get("verified_station",-1))
  var fault:=str(context.get("verified_fault",""))
  if station<0 or station>=game.session.labs.size() or fault.is_empty() or str(game.session.labs[station].readings.get("fault","")).left(120)!=fault:return false
  if verified_incidents.is_empty() or int(verified_incidents.back().get("peer",0))!=peer or int(verified_incidents.back().get("station",-1))!=station or str(verified_incidents.back().get("fault",""))!=fault or Time.get_ticks_msec()-int(verified_incidents.back().get("time",0))>1000:return false
  verified_incidents.pop_back()
 if kind not in ["lab_hazard","class_message","addressed_speech","voice_noise","ambient_speech","phone_use","seat_departure","thrown_object"] or room not in (["ac_lab","dc_lab"] + LECTURE_ROOMS):return false
 var activity:=_ai_activity(room)
 var identity:=str(game.school.identities.get(peer,""))
 if identity.is_empty():return false
 if kind in ["voice_noise","phone_use","seat_departure"]:
  var actual: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
  if not actual.is_finite() or actual.distance_to(position)>.5 or game.campus.registry.locate(actual)!=room:return false
  var classroom: Dictionary={}
  var events: Node=game.lecture_classes.classroom_events
  if is_instance_valid(events) and is_instance_valid(events.service):classroom=events.service.rooms.get(room,{})
  if kind=="voice_noise" and VoicePolicy.permitted(peer,identity,activity,classroom,Time.get_ticks_msec()/1000.0):return false
 if not brain.context_allows(kind,str(activity.get("phase","")),severity):return false
 var id:=str(activity.get("teacher",""))
 if not Roster.has(id):return false
 var origin:=_teacher_position(room)
 if not origin.is_finite():return false
 var distance:=origin.distance_to(position)
 if distance>=10.0:return false
 var query:=PhysicsRayQueryParameters3D.create(origin+Vector3.UP*1.4,position+Vector3.UP*1.4,1)
 if is_instance_valid(game.player):query.exclude=[game.player.get_rid()]
 var blocked:=not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
 var audible: float=brain.audibility(kind,distance,blocked)
 var noticed:=audible
 if kind in ["phone_use","seat_departure"]:
  var phone_model:=_model_for_room(room,id)
  noticed=brain.visibility(origin,phone_model.global_basis.z,position,blocked) if is_instance_valid(phone_model) else 0.0
 if kind=="lab_hazard":
  var model:=_model_for_room(room,id)
  if is_instance_valid(model):noticed=maxf(noticed,brain.visibility(origin,model.global_basis.z,position,blocked))
 if noticed<=0.0:return false
 var personality: Dictionary=Dialogue.personalities().get(id,{})
 var decision: Dictionary={}
 var person:=Characters.teacher(id)
 var event_id:="observed:%s:%s"%[character_interaction.session_id,str(Time.get_ticks_usec())]
 var record_key:=str(activity.get("id",room))+":"+identity
 var discipline:=Discipline.consider(person,{"verified":true,"perceived":true,"kind":kind,"phase":str(activity.get("phase","")),"event_id":event_id,"severity":severity,"mood":str(character_mind.context(person,Time.get_ticks_msec()).get("emotion","steady"))},discipline_records.get(record_key,{}),Time.get_ticks_msec())
 if discipline.is_empty():decision=brain.consider(id,identity,kind,clampf(severity,0.0,1.0),personality,Time.get_ticks_msec(),rng.randf(),noticed,false)
 if not discipline.is_empty():
  discipline_records[record_key]=discipline.record
  var decision_view:=discipline.duplicate(true)
  decision_view.erase("record")
  decision_view.event_id=event_id
  discipline_records[record_key].decision=decision_view
 if decision.is_empty() and discipline.is_empty():return false
 if decision.is_empty():decision={"intent":{"phone_use":"phone","voice_noise":"noise","seat_departure":"seat_departure","lab_hazard":"hazard","thrown_object":"throw"}.get(kind,"class_message"),"level":"firm" if discipline.get("interrupt",false) else "calm"}
 var consequence:=_apply_human_discipline(peer,room,activity,id,discipline) if not discipline.is_empty() else {"executed":false}
 if not discipline.is_empty():
  discipline_records[record_key].decision.execution=consequence
  Discipline.acknowledge(discipline_records[record_key],discipline,bool(consequence.get("executed",false)),Time.get_ticks_msec())
 var description:="The student was perceived %s in %s."%[kind.replace("_"," "),str(activity.get("phase","campus"))]
 var turn: Dictionary={}
 if str(context.get("message","")).is_empty():
  turn=character_mind.observe(person,brain.relationship(id,identity),description,Time.get_ticks_msec(),identity,"hazard" if kind=="lab_hazard" else ("chat" if discipline.get("action","") in ["ignore","look"] else "disruption"),event_id,{"phase":str(activity.get("phase","")),"meaning":description,"severity":0.0 if discipline.get("action","") in ["ignore","look"] else severity})
  brain.remember_event(person,identity,turn,description,"",int(Time.get_unix_time_from_system()),event_id,true)
 if discipline.get("action","") in ["ignore","look"]:
  if discipline.action=="look":_publish_attention(room,id,position)
  # Heard words still receive semantic interpretation and memory even when
  # the teacher chooses not to interrupt the room with a spoken response.
  if turn.is_empty():
   _respond_observed_event.call_deferred(peer,room,id,activity.duplicate(true),str(context.get("message","")),{"listen_only":true,"observed_event":{"kind":kind,"description":description},"discipline":{"action":discipline.action,"execution":consequence}},position,1)
  return false
 if kind=="addressed_speech":
  decision.intent=Dialogue.message_intent(str(context.get("message","")))
 elif kind=="class_message" and Dialogue.message_intent(str(context.get("message","")))=="rude":
  decision.intent="rude"
 var active_round: Dictionary={}
 var class_events: Node=game.lecture_classes.classroom_events
 if is_instance_valid(class_events) and is_instance_valid(class_events.service):active_round=class_events.service.rooms.get(room,{})
 var round: Variant=active_round.get("round")
 var response_context:={"course":str(activity.get("course","the lab")),"in_class":not activity.is_empty(),"phase":str(activity.get("phase","")),"level":str(decision.get("level","calm")),"message":str(context.get("message","")).left(240),"round_mode":str(round.mode) if round!=null and is_instance_valid(round) else ""}
 if kind=="thrown_object":response_context.impact_kind=str(context.get("impact_kind",""))
 if response_context.round_mode=="group" and is_instance_valid(class_events) and is_instance_valid(class_events.service):
  response_context.team_progress=class_events.service.view(peer,room,Time.get_ticks_msec()/1000.0).get("team_progress",{})
 if response_context.round_mode=="physical" and is_instance_valid(class_events) and is_instance_valid(class_events.service):
  var physical_view: Dictionary=class_events.service.view(peer,room,Time.get_ticks_msec()/1000.0)
  response_context.physical_state={"fault":bool(physical_view.get("equipment_fault",false)),"changed":bool(physical_view.get("measurement_changed",false))}
 if decision.intent=="demonstration_request" and is_instance_valid(class_events) and class_events.has_method("request_demonstration"):
  response_context.scheduled=bool(class_events.call("request_demonstration",peer,room,id,Time.get_ticks_msec()/1000.0))
 var text:="Power is off after a circuit fault. Check the connections before trying again." if kind=="lab_hazard" else ""
 if kind in ["class_message","voice_noise","phone_use"] and str(decision.get("level",""))=="firm" and activity.get("phase","")=="lesson" and is_instance_valid(class_events) and class_events.has_method("request_board_challenge"):
  class_events.call("request_board_challenge",peer,room,id,Time.get_ticks_msec()/1000.0)
 var priority:=4 if kind in ["lab_hazard","thrown_object"] else (3 if kind in ["class_message","voice_noise","phone_use"] else 1)
 if kind in ["class_message","voice_noise","phone_use"] and activity.get("phase","")=="lesson" and (discipline.is_empty() or discipline.get("interrupt",false)):classroom_disruption.emit(room,id)
 if kind=="lab_hazard":
  # Immediate host-verified laboratory intervention never waits for a provider.
  brain.complete_event(person,identity,event_id,text)
  var serial:=_next_speech(room)
  _show_reaction(room,id,text,position,serial,priority)
  _broadcast_reaction(room,id,text,position,serial,priority)
  return true
 var extra:={"initiate":str(context.get("message","")).is_empty(),"observed_event":{"kind":kind,"description":description},"discipline":{"action":discipline.get("action","remark"),"reason":discipline.get("reason",""),"execution":consequence},"intention":"React to the actual perceived behavior as yourself. Refer only to a consequence that was executed; a pending request is not a completed action."}
 extra.discipline_event_id=event_id
 if not turn.is_empty():extra.existing_turn=turn;extra.existing_event_id=event_id
 _respond_observed_event.call_deferred(peer,room,id,activity.duplicate(true),str(context.get("message","")),extra,position,priority)
 return true

func discipline_action_for(peer: int,room: String) -> Dictionary:
 var activity:=_ai_activity(room)
 var identity:=str(game.school.identities.get(peer,""))
 return discipline_records.get(str(activity.get("id",room))+":"+identity,{}).get("decision",{}).duplicate(true)

func complete_discipline_action(peer: int,room: String,action: String,executed: bool) -> void:
 if not multiplayer.is_server():return
 var activity:=_ai_activity(room)
 var identity:=str(game.school.identities.get(peer,""))
 var key:=str(activity.get("id",room))+":"+identity
 if not discipline_records.has(key):return
 var decision: Dictionary=discipline_records[key].get("decision",{})
 if decision.get("action","")!=action:return
 decision.execution={"action":action,"executed":executed,"pending":false}
 Discipline.acknowledge(discipline_records[key],decision,executed,Time.get_ticks_msec())

func _apply_human_discipline(peer: int,room: String,activity: Dictionary,id: String,decision: Dictionary) -> Dictionary:
 if decision.is_empty():return {"executed":false}
 var action:=str(decision.action)
 if action in ["ignore","look","remark","warning","stop_activity"]:
  if action!="ignore":_publish_attention(room,id,game.lecture_classes._position(peer))
  return {"executed":action in ["look","stop_activity"],"action":action}
 if action=="confiscate":
  # The phone service owns inventory custody and persistence; it consumes the
  # same validated decision after report_event returns.
  return {"executed":false,"pending":true,"action":action}
 var target:=Vector3.INF
 if action in ["move","remove"]:
  if action=="remove" and activity.get("phase","")=="assignment":return {"executed":false,"reason":"Assessment work must remain accessible."}
  target=_discipline_destination(peer,room,activity,action=="remove")
  if not target.is_finite():return {"executed":false,"reason":"No clear safe destination is available."}
 if action=="put_away":game.smartphones.classroom_open.erase(peer)
 if peer==multiplayer.get_unique_id():
  var executed:=_perform_discipline(room,str(activity.get("id","")),id,action,target)
  return {"executed":executed,"action":action}
 if game.session.online and game.session.peer_connected_now(peer):
  _discipline_instruction.rpc_id(peer,room,str(activity.get("id","")),id,action,target)
  return {"executed":false,"pending":true,"action":action}
 return {"executed":false,"action":action}

func _discipline_destination(peer: int,room: String,activity: Dictionary,remove: bool) -> Vector3:
 var candidates: Array[Vector3]=[]
 var origin: Vector3=game.lecture_classes._position(peer)
 if remove:
  var definition: Dictionary=game.campus.registry.get_room(room)
  var raw: Variant=definition.get("door")
  var anchor_raw: Variant=definition.get("anchor")
  if raw is Array and raw.size()==3 and anchor_raw is Array and anchor_raw.size()==3:
   var door:=Vector3(float(raw[0]),float(raw[1]),float(raw[2]))
   var anchor:=Vector3(float(anchor_raw[0]),float(anchor_raw[1]),float(anchor_raw[2]))
   var outward: Vector3=(door-anchor).normalized();outward.y=0.
   for distance in [1.,1.6,2.2,2.8]:candidates.append(door+outward*distance)
 else:
  for chair in game.chairs:
   if is_instance_valid(chair) and chair.occupant==0 and game.campus.registry.room_contains(room,chair.global_position) and chair.global_position.distance_to(origin)>2.:
    candidates.append(chair.global_position+chair.global_basis.z*.95)
 var shape:=CapsuleShape3D.new();shape.radius=.28;shape.height=1.7
 var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.collision_mask=3
 if peer==multiplayer.get_unique_id():query.exclude=[game.player.get_rid()]
 for candidate in candidates:
  if game.campus.registry.room_contains(room,candidate)==remove:continue
  var occupied:=false
  for other in game.session.roster:
   if int(other)==peer:continue
   var position: Vector3=game.lecture_classes._position(int(other))
   if position.is_finite() and position.distance_to(candidate)<.85:occupied=true;break
  if occupied:continue
  var ground:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(candidate+Vector3.UP*1.5,candidate-Vector3.UP*1.5,1))
  if ground.is_empty() or ground.normal.dot(Vector3.UP)<.7:continue
  var target: Vector3=ground.position+Vector3.UP*.04
  query.transform=Transform3D(Basis.IDENTITY,target+Vector3.UP*.85)
  if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():return target
 return Vector3.INF

@rpc("authority","call_remote","reliable")
func _discipline_instruction(room: String,class_id: String,id: String,action: String,target: Vector3) -> void:
 _perform_discipline(room,class_id,id,action,target)

func _perform_discipline(room: String,class_id: String,id: String,action: String,target: Vector3) -> bool:
 var activity: Dictionary=game.lecture_classes.classes.get(room,{}) if multiplayer.is_server() else game.lecture_classes.public_classes.get(room,{})
 if str(activity.get("id",""))!=class_id or str(activity.get("teacher",""))!=id:return false
 if action=="put_away":
  game.smartphones.show_put_away_warning(id)
  return true
 if action not in ["move","remove"] or not target.is_finite():return false
 if action=="remove" and activity.get("phase","")=="assignment":return false
 if action=="move" and not game.campus.registry.room_contains(room,target):return false
 if target.distance_to(game.player.global_position)>25.:return false
 if game.player.seated!=null:game._stand_from_chair()
 if game.player.seated!=null:return false
 game.player.global_position=target;game.player.velocity=Vector3.ZERO
 return true

func _respond_observed_event(peer: int,room: String,id: String,activity: Dictionary,question: String,extra: Dictionary,position: Vector3,priority: int) -> void:
 var identity:=str(game.school.identities.get(peer,""))
 var latest:=discipline_action_for(peer,room)
 if latest.get("event_id","")==extra.get("existing_event_id","") and extra.has("discipline"):
  extra.discipline.execution=latest.get("execution",extra.discipline.get("execution",{}))
 if extra.has("discipline"):extra.executed_action=extra.discipline.get("execution",{})
 var result:=await generate_character_exchange(Characters.teacher(id),identity,activity,question,extra)
 if result.is_empty() or result.get("cancelled",false) or str(result.get("line","")).is_empty():return
 var pose:=str(result.turn.get("pose",""))
 if pose in CharacterMotion.POSES:_character_gesture(room,_model_for_room(room,id),str(result.emotion),false,pose)
 var serial:=_next_speech(room)
 if extra.get("discipline",{}).get("action","")=="warning":
  var current:=_ai_activity(room)
  var event_id:=str(extra.get("discipline_event_id",""))
  var class_id:=str(activity.get("id",room))
  var record_key:=class_id+":"+identity
  var warning: Dictionary=discipline_records.get(record_key,{}).get("decision",{})
  if str(current.get("id",room))!=class_id or str(current.get("phase",""))!=str(activity.get("phase","")) or not game.lecture_classes._inside(peer,room) or warning.get("event_id","")!=event_id:return
  pending_discipline_warnings[_voice_key(room,serial)]={"peer":peer,"identity":identity,"class_id":class_id,"phase":str(activity.get("phase","")),"record_key":record_key,"decision":warning.duplicate(true)}
  while pending_discipline_warnings.size()>128:pending_discipline_warnings.erase(pending_discipline_warnings.keys()[0])
 _show_reaction(room,id,str(result.line),position,serial,priority,false,str(result.emotion))
 _broadcast_reaction(room,id,str(result.line),position,serial,priority)

func _teacher_position(room: String) -> Vector3:
 if room in ["ac_lab","dc_lab"]:
  var mount: Node3D=game.school_world.teacher if room=="ac_lab" else game.school_world.dc_instructor
  var model:=mount.get_node_or_null("InstructorModel") as Node3D
  return model.global_position if is_instance_valid(model) else mount.global_position
 if is_instance_valid(lecture_models.get(room)):return lecture_models[room].global_position
 if game.lecture_classes.signs.has(room):return game.lecture_classes.signs[room].desk
 return Vector3.INF

func _office_question_in_range(peer: int,room: String,context: Dictionary) -> bool:
 # Natural voice has already passed the canonical target/range guard; the
 # smaller inspector range must not silently reject an admitted spoken turn.
 return _natural_voice_context(context) or context.has("request_id") or _near_instructor(peer,room)

func _near_instructor(peer: int,room: String) -> bool:
 var position: Vector3=game.lecture_classes._position(peer)
 var instructor:=_teacher_position(room)
 return position.is_finite() and instructor.is_finite() and position.distance_to(instructor)<=4.5
func _on_player_message(peer: int,_sender: String,message: String) -> void:
 if not multiplayer.is_server():return
 var position: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
 if not position.is_finite():return
 var room: String=game.campus.registry.locate(position)
 var activity:=_ai_activity(room)
 var id:=str(activity.get("teacher",""))
 if not Roster.has(id):return
 var teacher_name:=str(Roster.entry(id).name).to_lower()
 var words:=message.to_lower()
 var addressed:=not teacher_name.is_empty() and words.contains(teacher_name)
 if activity.get("phase","")=="assignment":report_event(peer,room,"class_message",position,.45,{"message":message})
 elif addressed:
  if Dialogue.message_intent(message)=="rude":report_event(peer,room,"class_message",position,.7,{"message":message})
  else:report_event(peer,room,"addressed_speech",position,.6,{"message":message})
 elif activity.get("phase","")=="lesson":
  report_event(peer,room,"class_message",position,.25,{"message":message})
  _observe_class_overlap(peer,room,activity,position)
 else:report_event(peer,room,"ambient_speech",position,.25,{"message":message})

## Two distinct, signed students posting within a short window can draw one
## shared reminder. Chat content and individual blame are not retained here.
func _observe_class_overlap(peer: int,room: String,activity: Dictionary,point: Vector3) -> void:
 var events: Node=game.lecture_classes.classroom_events
 if not is_instance_valid(events) or not bool(events.enabled) or activity.get("phase","")!="lesson":return
 var identity:=str(game.school.identities.get(peer,""))
 if identity.is_empty() or int(activity.get("students",{}).get(identity,{}).get("peer",0))!=peer or not game.lecture_classes._inside(peer,room):return
 var teacher:=str(activity.get("teacher",""))
 var origin:=_teacher_position(room)
 if not Roster.has(teacher) or not origin.is_finite() or origin.distance_to(point)>7.0:return
 var now:=Time.get_ticks_msec()/1000.0
 var state: Dictionary=class_overlap.get(room,{})
 if str(state.get("class_id",""))!=str(activity.get("id","")):state={"class_id":str(activity.get("id","")),"first_peer":0,"first_at":0.0,"next_notice":0.0}
 if now<float(state.next_notice):class_overlap[room]=state;return
 if int(state.first_peer)>0 and int(state.first_peer)!=peer and game.session.roster.has(int(state.first_peer)) and game.lecture_classes._inside(int(state.first_peer),room) and now-float(state.first_at)<=2.0:
  state.first_peer=0;state.next_notice=now+30.0
  class_overlap[room]=state
  _announce_character(room,teacher,activity,"classroom:"+str(activity.get("course","")),"Two distinct students are speaking over each other during the lesson. Respond according to your tolerance, authority and current mood without inventing individual blame.","",2,{"observed_event":{"kind":"overlapping_speech","speakers":2}})
  return
 state.first_peer=peer;state.first_at=now;class_overlap[room]=state
func _model_for_room(room: String,id: String) -> Node3D:
 if id=="ms_lunch":return lunch if is_instance_valid(lunch) and game.campus.registry.locate(lunch.global_position)==room else null
 if room in ["ac_lab","dc_lab"]:
  var root: Node3D=game.school_world.teacher if room=="ac_lab" else game.school_world.dc_instructor
  var lab_model:=root.get_node_or_null("InstructorModel") as Node3D
  return lab_model if is_instance_valid(lab_model) and lab_model.get_meta("faculty_id","")==id else null
 var model: Node3D=lecture_models.get(room)
 if is_instance_valid(model) and model.get_meta("faculty_id","")==id:return model
 return null

func _set_attention(room: String,id: String,point: Vector3) -> void:
 var model:=_model_for_room(room,id)
 if not is_instance_valid(model) or not point.is_finite():return
 var local_point:=model.get_parent_node_3d().to_local(point)
 var direction:=local_point-model.position;direction.y=0.0
 if direction.length_squared()<.0001:return
 var previous: Dictionary=attention.get(room,{})
 var rest: float=float(previous.get("rest",model.rotation.y)) if previous.get("model")==model else model.rotation.y
 attention[room]={"model":model,"rest":rest,"target":atan2(direction.x,direction.z),
  "until":Time.get_ticks_msec()+roundi(float(model.get_meta("classroom_eye_contact",7.))*1000.)}

func _publish_attention(room: String,id: String,point: Vector3) -> void:
 _set_attention(room,id,point)
 if not game.session.online:return
 for peer in game.session.roster:
  if int(peer)==multiplayer.get_unique_id() or not game.session.peer_connected_now(int(peer)):continue
  var at: Vector3=game.session.poses.get(peer,{}).get("position",Vector3.INF)
  if at.is_finite() and game.campus.registry.locate(at)==room:_attention.rpc_id(int(peer),room,id,point)

func present_class_reaction(room: String,id: String,text: String,priority: int=1,event_id: String="",timing: Dictionary={},peer: int=0,voice_context: Dictionary={}) -> void:
 if not multiplayer.is_server() or text.is_empty() or text.length()>CharacterSpeech.MAX_TEXT or priority<1 or priority>3:return
 var activity: Dictionary=_ai_activity(room)
 if str(activity.get("teacher",""))!=id or activity.get("phase","")!="lesson":return
 var point:=_teacher_position(room)
 if not point.is_finite():return
 var speech_id:=_next_speech(room)
 _track_character_audio(room,speech_id,event_id,timing)
 _track_manual_speech(peer,voice_context,room,speech_id)
 _show_reaction(room,id,text,point,speech_id,priority)
 _broadcast_reaction(room,id,text,point,speech_id,priority)

func present_class_intention(room: String,id: String,intention: String,observed: Dictionary={},priority: int=1) -> void:
 if not multiplayer.is_server() or intention.is_empty() or not Roster.has(id):return
 var activity:=_ai_activity(room)
 if str(activity.get("teacher",""))!=id or activity.get("phase","")!="lesson":return
 _announce_character(room,id,activity,"classroom:"+str(activity.get("course","")),intention,"",priority,{"observed_event":observed,"official_communication":true})

func acknowledge_attendance(room: String,teacher: String,peer: int) -> void:
 if not multiplayer.is_server() or not Roster.has(teacher):return
 var activity:=_ai_activity(room)
 var identity:=str(game.school.identities.get(peer,""))
 if identity.is_empty() or str(activity.get("teacher",""))!=teacher:return
 _announce_character(room,teacher,activity,identity,"Acknowledge this student's verified arrival in your own manner. Your prior relationship matters; this does not change their official attendance record.",CharacterBehavior.classroom_line(Characters.teacher(teacher),"attendance"),1,{"_valid":func():return str(game.school.identities.get(peer,""))==identity and game.lecture_classes._inside(peer,room)})

func present_assessment_intro(room: String,id: String,course: String) -> void:
 if not multiplayer.is_server() or not Roster.has(id):return
 var activity:=_ai_activity(room)
 if activity.get("phase","")!="assignment" or str(activity.get("teacher",""))!=id or str(activity.get("course",""))!=course:return
 var point:=_teacher_position(room)
 if not point.is_finite():return
 _sync_voice_room_context(room,activity)
 _cancel_room_speech(room)
 _clear_reaction_pose(room)
 classroom_phase[room]="assignment"
 _announce_character(room,id,activity,"classroom:"+course,"The assessment has opened. Announce individual work and the classroom rules in your own voice. Never include questions, solutions, numerical hints, or private marks.","",2,{"official_communication":true,"administrative_rules":"Individual assessment; work independently. Clarification of administrative rules is allowed."})

func _next_speech(room: String) -> int:
 var serial:=int(speech_serial.get(room,0))+1
 speech_serial[room]=serial
 return serial

# Speech consumes the authoritative complete line. Speculative per-sentence
# requests can duplicate charges and introduce discontinuous delivery.
func _enable_sentence_prefetch(_extra: Dictionary,_peer: int,_room: String) -> void:
 pass

func _prefetch_character_sentence(event_id: String,index: int,text: String,prepared: Dictionary) -> void:
 if not _uses_class_voice() or not is_instance_valid(speech_synth):return
 var guard: Variant=prepared.get("extra",{}).get("_valid")
 if not guard is Callable or not guard.is_valid() or not bool(guard.call()):return
 var emotional: Dictionary=prepared.get("context",{}).get("emotional_state",{})
 var turn: Dictionary=prepared.get("turn",{})
 var mood:=str(turn.get("emotion",emotional.get("emotion","steady")))
 var affect: Dictionary=turn.get("emotions",emotional.get("emotions",{}))
 var delivery:=Characters.speech(prepared.person,_speech_model(),3,mood,affect)
 if delivery.get("ok",false):speech_synth.prefetch_sentence(event_id,index,text,delivery,guard)

func _mark_character_response_ready(result: Dictionary,timing: Dictionary) -> void:
 var prepared: Dictionary=result.get("prepared",{})
 if prepared.get("extra",{}).get("_timing") is Dictionary:
  prepared.extra._timing.host_text_ready_ms=Time.get_ticks_msec()
  var interpretation: Dictionary=result.get("turn",{}).get("interpretation",{})
  prepared.extra._timing.stream_safe=str(prepared.get("activity",{}).get("phase",""))!="assignment" and str(interpretation.get("question_kind","")) in ["casual","opinion","personal_experience","biography"] and str(interpretation.get("domain","")) not in ["math","electronics","physics","chemistry","engineering","technical","assessment","safety"] and str(interpretation.get("event","")) not in ["hazard","threat","help"] and not bool(prepared.extra.get("official_communication",false))
  timing.merge(prepared.extra._timing,true)

func _track_character_audio(room: String,serial: int,event_id: String,timing: Dictionary) -> void:
 if not multiplayer.is_server() or event_id.is_empty() or not timing.has("host_received_ms"):return
 var key:=room+":"+str(serial)
 if not speech_turn_timings.has(key) and speech_turn_timings.size()>=128:speech_turn_timings.erase(speech_turn_timings.keys()[0])
 speech_turn_timings[key]={"event_id":event_id,"host_received_ms":int(timing.host_received_ms),"stream_safe":bool(timing.get("stream_safe",false))}

@rpc("authority","call_remote","reliable")
func _bind_voice_reply(token: String,request_id: String,channel: String,serial: int,manual: bool) -> void:
 if manual:
  if token!=manual_conversation_nonce or request_id!=manual_latest_request or not _selected_conversation_current(false):return
 elif not is_instance_valid(natural_voice) or not natural_voice.is_current(multiplayer.get_unique_id(),token):return
 local_voice_replies[_voice_key(channel,serial)]={"token":token,"request_id":request_id,"manual":manual,"started":false}
 while local_voice_replies.size()>128:local_voice_replies.erase(local_voice_replies.keys()[0])

func _report_reply_stage(channel: String,serial: int,stage: String,message: String="") -> void:
 var tracked: Dictionary=voice_reply_contexts.get(_voice_key(channel,serial),{})
 if not tracked.is_empty():_report_voice_stage(int(tracked.peer),tracked.context,stage,message)

func _local_reply_stage(channel: String,serial: int,stage: String) -> void:
 var tracked: Dictionary=local_voice_replies.get(_voice_key(channel,serial),{})
 if tracked.is_empty():return
 if stage=="playback_started":tracked.started=true
 if tracked.manual:_manual_hearing_status(str(tracked.token),str(tracked.request_id),stage,"")
 elif is_instance_valid(natural_voice):natural_voice._receive_stage(str(tracked.token),stage,"")

var remote_presentation_receivers: Dictionary={}

func receive_presentation_audio_cue(room: String,class_id: String,slide: Dictionary) -> void:
 if multiplayer.is_server() or slide.is_empty():return
 var record: Dictionary=remote_presentation_receivers.get(room,{})
 if record.get("class_id","")!=class_id or record.is_empty():
  record={"class_id":class_id,"receiver":preload("res://scripts/campus/academics/presentation_audio_receiver.gd").new()}
  remote_presentation_receivers[room]=record
 record.receiver.offer(slide)
 while remote_presentation_receivers.size()>12:remote_presentation_receivers.erase(remote_presentation_receivers.keys()[0])

func remote_presentation_slide(room: String,class_id: String,slide: Dictionary) -> Dictionary:
 if multiplayer.is_server():return slide
 if slide.is_empty():
  remote_presentation_receivers.erase(room)
  return {}
 receive_presentation_audio_cue(room,class_id,slide)
 var sample: Dictionary=speech_player.playback_state(room) if is_instance_valid(speech_player) else {}
 return remote_presentation_receivers[room].receiver.project(sample)

func _record_speech_lifecycle(channel: String,serial: int,stage: String,details: Dictionary) -> void:
 if not is_instance_valid(game):return
 if not multiplayer.is_server():
  var record: Dictionary=remote_presentation_receivers.get(channel,{})
  if not record.is_empty():
   var sample: Dictionary=details.get("playback",speech_player.playback_state(channel,serial) if is_instance_valid(speech_player) else {}).duplicate(false)
   sample.serial=serial
   record.receiver.observe(sample,stage)
  return
 var key:=_voice_key(channel,serial)
 if stage=="accepted":
  if details.get("tracking_only",false):return
  var room:=str(voice_channel_rooms.get(channel,channel))
  if channel.begins_with("reaction:"):room=channel.trim_prefix("reaction:")
  if channel.begins_with("npc:"):
   var model:=_model_for_room(game.campus.registry.locate(game.player.global_position),str(details.get("actor","")))
   room=game.campus.registry.locate(model.global_position) if is_instance_valid(model) else game.campus.registry.locate(game.player.global_position)
  var activity:=_ai_activity(room)
  var class_id:=str(activity.get("id",""))
  var lesson:=_lecture_host_state(room)
  diagnostic_utterances[key]={"room":room,"class_id":class_id,"course":activity.get("course",""),"week":activity.get("week",0),"segment":int(lesson.get("lecture_segment",activity.get("lecture_segment",0))) if not class_id.is_empty() else -1,"priority":int(details.get("priority",0)),"minisegment":lesson.get("lecture_current_minisegment",""),"speaker":details.get("speaker",""),"actor":details.get("actor",""),"dialogue":details.get("dialogue",""),"conversation_id":details.get("conversation_id","")}
  while diagnostic_utterances.size()>512:diagnostic_utterances.erase(diagnostic_utterances.keys()[0])
 var item: Dictionary=diagnostic_utterances.get(key,{})
 if item.is_empty():return
 var event:=item.duplicate()
 event.merge(details,true);event.serial=serial;event.channel=channel;event.stage=stage
 var class_id:=str(item.class_id)
 if not class_id.is_empty():ClassDebugLog.record(class_id,"utterance_"+stage,event)
 if class_id.is_empty() or int(item.get("priority",0))!=2:_record_campus_conversation("utterance_"+stage,event)
 if stage=="resumed" and channel==str(item.room):
  var resumed_lesson:=_lecture_host_state(str(item.room))
  var resumed_delivery: Dictionary=resumed_lesson.get("lecture_delivery_pending",{})
  if int(resumed_delivery.get("serial",-1))==serial and resumed_delivery.get("action",{}).get("automatic_slide",false) and Visuals.restore_educational_slide(resumed_lesson):
   _publish_lecture_display(str(item.room),resumed_lesson)
   _debug_event(str(item.room),"slide_restored",{"serial":serial,"slide_id":resumed_lesson.get("lecture_presentation_slide",{}).get("id","")})
 if stage in ["part_audible","part_completed","part_progress","paused","speech_wait_started","completed","cancelled"] or (stage=="part_started" and details.get("mode","") in ["caption","virtual_audio"]):
  var lesson:=_lecture_host_state(str(item.room))
  var delivery: Dictionary=lesson.get("lecture_delivery_pending",{})
  var transaction: Dictionary=lesson.get("question_visual_transaction",{})
  var supplement: bool=transaction.get("mode","")=="presentation" and serial in transaction.get("reply_serials",[])
  if supplement or (transaction.is_empty() and int(delivery.get("serial",-1))==serial and delivery.get("action",{}).get("automatic_slide",false)):
   if stage in ["part_started","part_audible"]:_presentation_part_started(str(item.room),lesson,int(details.get("index",0)),serial)
   var sample: Dictionary={} if stage in ["completed","cancelled"] else details.get("playback",speech_player.playback_state(str(item.room),serial))
   Visuals.speech_clock(lesson,sample,game.lecture_classes._now())
   if stage in ["part_completed","part_progress"]:Visuals.advance(lesson,game.lecture_classes._now(),false,true)
   if stage in ["paused","speech_wait_started","completed","cancelled"]:lesson.presentation_audio_running=false
   if supplement and stage in ["completed","cancelled"]:transaction.speech_outcome=stage
   _publish_lecture_display(str(item.room),lesson)
 if stage in ["completed","cancelled"]:diagnostic_utterances.erase(key)

func sync_presentation_speech(room: String,state: Dictionary) -> void:
 if not is_instance_valid(speech_player):return
 var delivery: Dictionary=state.get("lecture_delivery_pending",{})
 var serial:=int(delivery.get("serial",0))
 var transaction: Dictionary=state.get("question_visual_transaction",{})
 if transaction.get("mode","")=="presentation":
  var replies: Array=transaction.get("reply_serials",[])
  if replies.is_empty():return
  serial=int(replies.back())
 elif not transaction.is_empty() or not delivery.get("action",{}).get("automatic_slide",false):return
 if serial<=0:return
 var sample: Dictionary=speech_player.playback_state(room,serial)
 if not sample.get("paused",false) and not sample.is_empty() and (sample.get("audible",false) or sample.get("mode","") in ["caption","virtual_audio"]):_presentation_part_started(room,state,int(sample.get("part_index",0)),serial)
 Visuals.speech_clock(state,sample,game.lecture_classes._now())

## A real audio/caption part starts one validated narration beat. Geometry and
## animation identities are stable, so this only publishes changed state.
func _presentation_part_started(room: String,state: Dictionary,part_index: int,serial: int=0) -> void:
 var slide: Dictionary=state.get("lecture_presentation_slide",{})
 if not slide.get("automatic",false) or (state.has("question_visual_transaction") and state.question_visual_transaction.get("mode","")!="presentation"):return
 if int(slide.get("presentation_version",1))<2:
  var focus:=preload("res://scripts/campus/academics/educational_slide.gd").focus_for(slide,part_index)
  if not focus.is_empty() and slide.get("highlight_id","")!=focus:
   slide.highlight_id=focus;_publish_lecture_display(room,state)
  return
 var mapping: Array=slide.get("part_beats",[])
 if part_index<0 or part_index>=mapping.size():
  _debug_event(room,"presentation_reference_failed",{"slide_id":slide.get("id",""),"serial":serial,"part":part_index,"reason":"No validated narration-to-beat mapping."})
  return
 var index:=int(mapping[part_index])
 var changed:=Visuals.apply_presentation_beat(state,index,game.lecture_classes._now())
 slide=state.lecture_presentation_slide
 var previous_sync: Dictionary=slide.get("audio_sync",{})
 var new_part: bool=serial>0 and (int(previous_sync.get("serial",0))!=serial or int(previous_sync.get("part_index",-1))!=part_index)
 if new_part:
  var origins: Dictionary=Visuals.presentation_audio_origins(state)
  var audible: Dictionary=speech_player.playback_state(room,serial) if is_instance_valid(speech_player) else {}
  slide.audio_sync={"serial":serial,"part_index":part_index,"part_duration_seconds":0. if audible.get("clock_source","")=="consumed_stream_frames" else float(audible.get("part_duration_seconds",0.)),"origins":origins,"anchor_seconds":0.,"revision":0}
 if not changed:
  if new_part:_publish_lecture_display(room,state)
  return
 state.get_or_add("presentation_beats_seen",{})[index]=true
 var beat: Dictionary=slide.beats[index]
 _debug_event(room,"presentation_beat_started",{"presentation_id":slide.id,"beat_id":beat.get("id",""),"beat_index":index,"serial":serial,"part":part_index,"focus_ids":beat.get("focus_ids",[]),"visible_ids":slide.get("visible_ids",[]),"animation_commands":beat.get("animation_commands",[]),"teacher_action":beat.get("teacher_action",{})})
 _publish_lecture_display(room,state)
 # Initial caption/audio acceptance is synchronous. Start physical action on
 # the next tick so the exact utterance part exists before suspending it.
 _perform_presentation_teacher_action.call_deferred(room,state,slide,beat,index)

func _presentation_action_current(room: String,state: Dictionary,slide_id: String,index: int,generation: int) -> bool:
 var slide: Dictionary=state.get("lecture_presentation_slide",{})
 return is_same(_lecture_host_state(room),state) and _ai_activity(room).get("phase","")=="lesson" and int(_ai_activity(room).get("_lecture_generation",0))==generation and str(slide.get("id",""))==slide_id and int(slide.get("beat_index",-1))==index

func _perform_presentation_teacher_action(room: String,state: Dictionary,slide: Dictionary,beat: Dictionary,index: int) -> void:
 var action: Dictionary=beat.get("teacher_action",{})
 if action.is_empty():return
 var generation:=int(_ai_activity(room).get("_lecture_generation",0))
 var slide_id:=str(slide.get("id",""))
 if not _presentation_action_current(room,state,slide_id,index,generation):return
 var reference:=LessonBoardState.presentation_reference(state.get("lecture_board_note",{}),slide,str(action.get("target","")),Time.get_unix_time_from_system(),state.get("presentation_playbacks",{}))
 if reference.has("fallback_reason"):_debug_event(room,"presentation_reference_fallback",{"presentation_id":slide_id,"beat_index":index,"target":action.get("target",""),"operation":action.get("op",""),"reason":reference.fallback_reason,"exact":false})
 var region: Variant=reference.get("rect")
 var surface: Node3D=_lecture_stroke_board(room)
 var teacher:=str(_ai_activity(room).get("teacher",""))
 var model:=_model_for_room(room,teacher)
 if not region is Rect2 or not is_instance_valid(surface) or not is_instance_valid(model):
  state.get_or_add("presentation_teacher_action_results",{})[index]={"op":action.op,"target":action.target,"succeeded":false,"reason":"The referenced teaching surface or instructor is unavailable."}
  _debug_event(room,"presentation_teacher_action",{"presentation_id":slide_id,"beat_index":index,"action":action,"succeeded":false,"reason":"The referenced teaching surface or instructor is unavailable."})
  _publish_lecture_display(room,state)
  return
 var point: Vector3=surface.to_global(surface.physical_trace_local_position(region.get_center()-LessonBoardState.TRACE_ORIGIN))
 if action.get("op","")=="point":
  _character_gesture(room,model,"steady",false,"point",point)
  return
 var key:="annotation:%s:%d"%[str(slide.id).sha256_text().left(12),index]
 var command: Dictionary={"op":"draw","id":key,"color":"#176678","width":3.,"group":"annotation:"+slide_id.sha256_text().left(12)}
 var targets: Array=[str(action.get("target",""))]
 if action.get("op","")=="connect":targets.append(str(action.get("to","")))
 var persistent:=true
 for target in targets:
  var element_id:=str(slide.get("references",{}).get(target,{}).get("element_id",""))
  if not slide.get("elements",[]).any(func(element):return str(element.id)==element_id and element.get("persistent",false)):persistent=false
 var write_action:={"type":"draw_board","presentation_id":slide_id,"presentation_stage":int(slide.get("active_stage",0)),"presentation_targets":targets,"presentation_persistent":persistent,"beat_index":index,"presentation_generation":generation}
 if action.get("op","")=="write":
  var text:=str(action.get("text",""))
  var implicit:=text.is_empty()
  for element: Dictionary in slide.get("elements",[]):
   if text.is_empty() and str(element.get("id",""))==str(reference.get("element_id","")):
    text=str(element.get("text",""))
    if implicit and str(action.target)==str(element.id):
     write_action.presentation_replaces=str(element.id)
     write_action.presentation_text_region=region
  if text.is_empty():
   state.get_or_add("presentation_teacher_action_results",{})[index]={"op":action.op,"target":action.target,"succeeded":false,"reason":"No writable text in target."}
   _publish_lecture_display(room,state)
   return
  command.text=text;command.position=[region.get_center().x,region.get_center().y]
 elif action.get("op","") in ["circle","underline"]:
  var box: Rect2=region.grow(8.).intersection(Rect2(20,20,1560,660))
  command.shape="ellipse" if action.op=="circle" else "line"
  command.rect=[box.position.x,box.position.y if action.op=="circle" else box.end.y-2.,box.end.x,box.end.y]
 elif action.get("op","")=="connect":
  var destination_reference:=LessonBoardState.presentation_reference(state.get("lecture_board_note",{}),slide,str(action.get("to","")),Time.get_unix_time_from_system(),state.get("presentation_playbacks",{}))
  if destination_reference.has("fallback_reason"):_debug_event(room,"presentation_reference_fallback",{"presentation_id":slide_id,"beat_index":index,"target":action.get("to",""),"operation":"connect","reason":destination_reference.fallback_reason,"exact":false})
  var destination: Variant=destination_reference.get("rect")
  if not destination is Rect2:return
  command.paths=[[[region.get_center().x,region.get_center().y],[destination.get_center().x,destination.get_center().y]]]
 elif action.get("op","")=="erase_annotation":
  var erased: Array=[]
  for item: Dictionary in LessonBoardState.settled_objects(state.get("lecture_board_note",{})):
   if LessonBoardState.annotation_visible(item,slide) and item.get("presentation_id","")==slide_id and str(action.get("target","")) in item.get("presentation_targets",[]):erased.append(str(item.id))
  if erased.is_empty():return
  command={};write_action.type="erase_board";write_action.object_ids=erased
 else:return
 if not command.is_empty():write_action.board_command=command
 var owner:={"presentation_id":slide_id,"beat_index":index,"generation":generation}
 var previous_owner: Dictionary=state.get("presentation_annotation_owner",{})
 if state.get("presentation_annotation_busy",false) and previous_owner==owner:return
 state.presentation_annotation_owner=owner
 state.presentation_annotation_busy=true
 var serial:=int(state.get("lecture_delivery_pending",{}).get("serial",0))
 var last_part: int=slide.get("part_beats",[]).rfind(index)
 var concurrent:=serial>0 and last_part>=0 and is_instance_valid(speech_player) and LectureRuntime.annotation_overlaps_speech(action)
 state.presentation_annotation_concurrent=concurrent
 if concurrent:_set_annotation_boundary(room,serial,last_part,true)
 else:_set_hand_hold(room,true)
 _debug_event(room,"presentation_annotation_begin",{"serial":serial,"beat_index":index,"concurrent_speech":concurrent,"last_part":last_part})
 var written:=Vector3.INF
 var completed:=false
 var attempt:=0
 var reason:="The instructor could not reach the annotation."
 while _presentation_action_current(room,state,slide_id,index,generation):
  if lesson_question_active(room) or game.lecture_classes.lecture_paused(room) or LessonBoardState.remaining(state.get("lecture_board_note",{}),Time.get_unix_time_from_system())>0.:
   await get_tree().create_timer(.05,false).timeout
   continue
  var route_key:=key+":route:"+str(attempt)
  written=await _write_lesson_note(room,teacher,route_key,state,int(slide.get("segment",0)),write_action,is_same(state,game.school.activity))
  if not written.is_finite():
   # A requested drawing can temporarily take the physical route. Continue
   # this same beat after its independent checkpoint has been restored.
   if state.has("question_visual_transaction") and attempt<4:attempt+=1;continue
   break
  var note: Dictionary=state.get("lecture_board_note",{})
  _character_gesture(room,model,"steady",false,"erase_board" if write_action.type=="erase_board" else "write_board",written)
  _publish_lecture_display(room,state)
  var remaining_ms:=clampi(ceili(float(note.get("duration",0.))*1000.)+12000,15000,120000)
  var sampled:=Time.get_ticks_msec()
  while _presentation_action_current(room,state,slide_id,index,generation):
   await get_tree().create_timer(.05,false).timeout
   var now:=Time.get_ticks_msec()
   var elapsed:=clampi(now-sampled,0,1000);sampled=now
   if lesson_question_active(room) or game.lecture_classes.lecture_paused(room) or get_tree().paused:continue
   if str(state.get("lecture_board_note",{}).get("id",""))!=route_key:reason="The annotation lost ownership of the physical board.";break
   if LessonBoardState.remaining(state.lecture_board_note,Time.get_unix_time_from_system())<=0.:completed=true;break
   remaining_ms-=elapsed
   if remaining_ms<=0:reason="The annotation did not finish.";break
  break
 var current:=_presentation_action_current(room,state,slide_id,index,generation)
 var owns_hold:=is_same(state.get("presentation_annotation_owner",{}),owner)
 if owns_hold:
  state.erase("presentation_annotation_busy")
  state.erase("presentation_annotation_concurrent")
  state.erase("presentation_annotation_owner")
 if current and owns_hold:state.get_or_add("presentation_teacher_action_results",{})[index]={"op":action.op,"target":action.target,"succeeded":completed,"reason":"" if completed else reason,"reference_exact":bool(reference.get("exact",true))}
 if current and owns_hold and not completed:
  var failed_note: Dictionary=state.get("lecture_board_note",{})
  for item: Dictionary in failed_note.get("objects",[]):
   if str(item.get("id",""))==key:
    item.presentation_failed=true
    failed_note.annotation_revision=int(failed_note.get("annotation_revision",0))+1
 if current and owns_hold:_publish_lecture_display(room,state)
 _debug_event(room,"presentation_teacher_action",{"presentation_id":slide_id,"beat_index":index,"action":action,"succeeded":completed,"reason":"" if completed else reason,"command":command,"serial":serial})
 if not current and serial>0 and is_instance_valid(speech_player):
  speech_player.cancel_utterance(room,serial)
  if multiplayer.is_server():
   for peer in _voice_recipients(room):_voice_cancel.rpc_id(peer,room,serial)
 if concurrent:_set_annotation_boundary(room,serial,last_part,false)
 if owns_hold:
  _set_hand_hold(room,_hand_hold_active(room))
  if current:resume_voice_channel(room,room)

func _set_annotation_boundary(room: String,serial: int,last_part: int,held: bool) -> void:
 if is_instance_valid(speech_player):speech_player.set_annotation_boundary(room,serial,last_part,held)
 if multiplayer.is_server() and game.session.online:
  for peer in _voice_recipients(room):_voice_annotation_boundary.rpc_id(peer,room,serial,last_part,held)

@rpc("authority","call_remote","reliable")
func _voice_annotation_boundary(room: String,serial: int,last_part: int,held: bool) -> void:
 if is_instance_valid(speech_player):speech_player.set_annotation_boundary(room,serial,last_part,held)

func _record_campus_conversation(kind: String,data: Dictionary) -> void:
 if not multiplayer.is_server():return
 if campus_timeline_id.is_empty():campus_timeline_id="campus_"+Crypto.new().generate_random_bytes(12).hex_encode()
 ClassDebugLog.conversation_session(campus_timeline_id)
 ClassDebugLog.record(campus_timeline_id,kind,data)

func _character_audio_finished(channel: String,serial: int,delivered: bool) -> void:
 var key:=_voice_key(channel,serial)
 if pending_discipline_warnings.has(key):
  var warning: Dictionary=pending_discipline_warnings[key]
  pending_discipline_warnings.erase(key)
  if multiplayer.is_server() and is_instance_valid(speech_player):
   var receipt: Dictionary=speech_player.presentation_result(channel,serial)
   var current:=_ai_activity(channel)
   var peer:=int(warning.peer)
   var record: Dictionary=discipline_records.get(str(warning.record_key),{})
   if receipt.get("presented",false) and not record.is_empty() and str(current.get("id",channel))==str(warning.class_id) and str(current.get("phase",""))==str(warning.phase) and str(game.school.identities.get(peer,""))==str(warning.identity) and game.lecture_classes._inside(peer,channel):
    Discipline.acknowledge(record,warning.decision,true,Time.get_ticks_msec())
    if record.get("decision",{}).get("event_id","")==warning.decision.get("event_id",""):record.decision.execution={"action":"warning","executed":true,"pending":false}
 var tracked: Dictionary=local_voice_replies.get(key,{})
 if delivered and tracked.get("started",false):_local_reply_stage(channel,serial,"playback_completed")
 if delivered and multiplayer.is_server():_report_reply_stage(channel,serial,"playback_completed")
 local_voice_replies.erase(key)
 voice_reply_contexts.erase(key)

func _character_audio_ready(room: String,serial: int) -> void:
 _record_speech_lifecycle(room,serial,"audio_ready",{})
 _report_reply_stage(room,serial,"tts_ready")
 _note_character_audio(room,serial,"audio_ready",Time.get_ticks_msec())

func _character_audio_started(room: String,serial: int,at_ms: int) -> void:
 if multiplayer.is_server():
  _record_speech_lifecycle(room,serial,"playback_started",{"at_ms":at_ms})
  var state:=_lecture_host_state(room)
  if not state.is_empty() and int(state.get("lecture_delivery_pending",{}).get("serial",0))==serial:LectureRuntime.speaking(state,at_ms)
 _local_reply_stage(room,serial,"playback_started")
 _note_character_audio(room,serial,"playback_started",at_ms)

func _note_character_audio(room: String,serial: int,phase: String,at_ms: int) -> void:
 if not multiplayer.is_server():return
 var timing: Dictionary=speech_turn_timings.get(room+":"+str(serial),{})
 if timing.is_empty() or at_ms<int(timing.host_received_ms):return
 character_interaction.note_audio_latency(str(timing.event_id),phase,float(at_ms-int(timing.host_received_ms)))

static func speech_cache_key(id: String,text: String) -> String:
 return id+":"+text.sha256_text()

func _provider_speech_key(id: String,text: String,delivery: Dictionary) -> String:
 # Runtime request IDs, retry counters and object references cannot enter a
 # reusable voice key. The approved identity and performance version must.
 delivery=preload("res://scripts/campus/academics/character_voice_delivery.gd").for_text(delivery,text)
 var stable:={"character_id":id,"text":text,"provider":delivery.get("provider","openai"),"model":delivery.get("model",game.host_openai.tts_model),
  "voice":delivery.get("voice",""),"voice_type":delivery.get("voice_type","preset"),"profile_version":delivery.get("profile_version",0),
  "delivery_key":delivery.get("delivery_key",""),"instructions":delivery.get("instructions",""),"speed":delivery.get("speed",1.),
  "projection":delivery.get("projection","normal"),"intensity":delivery.get("intensity",.5)}
 stable.local_voice=delivery.get("local_voice",{})
 if delivery.has("presentation_parts"):stable.presentation_parts=delivery.presentation_parts
 if delivery.get("continuous_narration",false):
  stable.continuous_narration=true
  stable.part_pause_ms=delivery.get("part_pause_ms",[])
 return id+":"+str(stable.provider)+":"+JSON.stringify(stable).sha256_text()

func _broadcast_reaction(room: String,id: String,text: String,point: Vector3,serial: int,priority: int) -> void:
 if not game.session.online:return
 var emotion_state:=character_mind.context(Characters.teacher(id),Time.get_ticks_msec())
 var mood:=str(emotion_state.emotion)
 # _show_reaction creates a route only after compatibility and queue checks.
 # Never promise remote audio when the host has already rejected the voice.
 var route: Dictionary=speech_routes.get(_voice_key(room,serial),{})
 var provider:=not route.is_empty() and _speech_route_current(room,serial,route)
 var audio_delivery: Dictionary=route.get("audio_delivery",{}).duplicate(false) if provider else {}
 if priority==2 or (priority==3 and _lecture_host_state(room).get("question_visual_transaction",{}).get("mode","")=="presentation"):audio_delivery.merge(LectureRuntime.presentation_speech_options(_lecture_host_state(room).get("lecture_presentation_slide",{}),CharacterSpeech.complete(SpeechMath.display(text))))
 var pose: Dictionary=reaction_pose.get(room,{})
 var gesture:=str(pose.get("gesture","")) if int(pose.get("speech_serial",-1))==serial else ""
 var gesture_point: Vector3=pose.get("point",Vector3.INF)
 for peer in _voice_recipients(room):
  _reaction.rpc_id(peer,room,id,text,point,serial,priority,provider,mood,false,gesture,gesture_point,emotion_state.emotions,audio_delivery)

func _voice_recipients(room: String) -> Array[int]:
 var recipients: Array[int]=[]
 if not multiplayer.is_server() or not game.session.online:return recipients
 for peer in game.session.roster:
  if int(peer)!=multiplayer.get_unique_id() and game.session.peer_connected_now(int(peer)) and game.lecture_classes._inside(int(peer),room):
   recipients.append(int(peer))
 return recipients

func _speech_model() -> String:
 if is_instance_valid(kokoro_provider):
  var fallback: String=kokoro_provider.fallback_model()
  return KokoroProfiles.MODEL if fallback.is_empty() else fallback
 return str(game.host_openai.tts_model)

func _uses_class_voice() -> bool:
 if is_instance_valid(kokoro_provider):return true
 return is_instance_valid(game.host_openai) and game.host_openai.tts_enabled and game.host_openai.enabled and game.host_openai.configured()

func present_class_call(room: String,id: String,peer: int) -> void:
 if not multiplayer.is_server() or not game.session.roster.has(peer):return
 var events: Node=game.lecture_classes.classroom_events
 if not is_instance_valid(events) or not events.enabled or not is_instance_valid(events.service):return
 var activity: Dictionary=events.service.activity_in_room(room)
 if activity.get("phase","")!="lesson" or str(activity.get("teacher",""))!=id:return
 var identity:=str(game.school.identities.get(peer,""))
 if identity.is_empty() or not activity.get("students",{}).has(identity) or int(activity.students[identity].get("peer",0))!=peer or bool(activity.students[identity].get("done",false)):return
 var state: Dictionary=events.service.rooms.get(room,{})
 if state.is_empty() or str(state.get("class_id",""))!=str(activity.get("id","")) or state.hands.selected!=identity or state.round.closed or not state.round.present.has(identity) or not game.lecture_classes._inside(peer,room):return
 var point: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
 if not point.is_finite() or game.campus.registry.locate(point)!=room:return
 var serial:=_next_speech(room)
 class_calls[room]={"class_id":str(activity.id),"event_id":str(state.round.event_id),"identity":identity,"serial":serial}
 _request_classroom_route(room,id,"event:"+str(activity.id)+":"+str(state.round.event_id)+":called:"+str(peer),point,1.8,peer)
 _publish_attention(room,id,point)
 var event_id:=str(state.round.event_id)
 var result:=await generate_character_exchange(Characters.teacher(id),identity,activity,"",{"initiate":true,"official_communication":true,"intention":"Call on the selected student to explain their reasoning. Use your own teaching manner and do not reveal the practice answer.","_valid":func():return class_calls.get(room,{}).get("event_id","")==event_id and str(state.hands.selected)==identity and not state.round.closed})
 if result.is_empty() or result.get("cancelled",false) or str(result.line).is_empty():return
 serial=_next_speech(room)
 class_calls[room].serial=serial
 _show_reaction(room,id,str(result.line),point,serial,2,false,str(result.emotion))
 _broadcast_reaction(room,id,str(result.line),point,serial,2)

func _prune_class_calls() -> void:
 if class_calls.is_empty() or not is_instance_valid(game):return
 var events: Node=game.lecture_classes.classroom_events
 for room in class_calls.keys():
  var call: Dictionary=class_calls[room]
  var activity: Dictionary=game.lecture_classes.classes.get(room,{})
  var state: Dictionary=events.service.rooms.get(room,{}) if is_instance_valid(events) and is_instance_valid(events.service) else {}
  if activity.get("phase","")=="lesson" and str(activity.get("id",""))==str(call.class_id) and not state.is_empty() and str(state.round.event_id)==str(call.event_id) and not state.round.closed and str(state.hands.selected)==str(call.identity):continue
  if is_instance_valid(speech_player) and int(speech_player.last_serial.get(room,0))==int(call.serial):
   speech_player.cancel(room)
   if is_instance_valid(speech_synth):speech_synth.cancel(room)
  class_calls.erase(room)

@rpc("authority","call_remote","reliable")
func _attention(room: String,id: String,point: Vector3) -> void:_set_attention(room,id,point)
@rpc("authority","call_remote","reliable")
func _reaction(room: String,id: String,text: String,point: Vector3,serial: int=0,priority: int=1,provider := false,mood := "steady",raised := false,gesture := "",gesture_point := Vector3.INF,affect: Dictionary={},audio_delivery: Dictionary={}) -> void:
 if serial>0 and is_instance_valid(speech_player) and serial<=int(speech_player.last_serial.get(room,0)):return
 if room in ["ac_lab","dc_lab"]:
  var activity:=_lab_visit(room)
  var visible_id:=str(activity.get("teacher",""))
  if visible_id!=id:return
 if room in LECTURE_ROOMS and not is_instance_valid(_model_for_room(room,id)):return
 _show_reaction(room,id,text,point,serial,priority,provider,mood,raised,gesture,gesture_point,affect,audio_delivery)

func _character_pitch(mood: String) -> float:
 return CharacterMotion.pitch(mood)

func _character_gesture(key: String,model: Node3D,mood: String,raised: bool,gesture := "",point := Vector3.INF) -> void:
 var previous: Dictionary=reaction_pose.get(key,{})
 # Switching gestures on the same actor must not force a rest pose in between.
 if previous.get("model")==model:
  if model.has_meta("conversation_hand_until"):model.remove_meta("conversation_hand_until")
  reaction_pose.erase(key)
 else:
  _clear_reaction_pose(key)
 var pose:=gesture if gesture in CharacterMotion.POSES else ("raise_hand" if raised else "")
 if key in LECTURE_ROOMS+["ac_lab","dc_lab"]:_debug_event(key,"gesture_transition",{"from":previous.get("gesture",""),"to":pose,"actor":str(model.get_meta("faculty_id",""))})
 reaction_pose[key]={"model":model,"until":Time.get_ticks_msec()+3200,"mood_until":Time.get_ticks_msec()+90000,"started":Time.get_ticks_msec(),"person_id":str(model.get_meta("faculty_id",key.trim_prefix("classmate:") if key.begins_with("classmate:") else "")),"mood":mood,"gesture":pose,"requested":raised,"requested_pose":gesture,"point":point}
 if key.begins_with("classmate:") and raised:model.set_meta("conversation_hand_until",reaction_pose[key].until)

func _show_reaction(room: String,id: String,text: String,point: Vector3,serial: int=0,priority: int=1,provider := false,mood := "steady",raised := false,gesture := "",gesture_point := Vector3.INF,affect: Dictionary={},audio_delivery: Dictionary={}) -> void:
 if not Roster.has(id):return
 text=CharacterSpeech.complete(SpeechMath.display(text))
 if text.is_empty():return
 # Anchor both the sound and facial animation to the actual instructor,
 # not the lab container (which may have a stale or different Head child).
 var root:=_model_for_room(room,id)
 if not is_instance_valid(root):return
 _set_attention(room,id,point)
 if multiplayer.is_server():
  var emotion_state:=character_mind.context(Characters.teacher(id),Time.get_ticks_msec())
  mood=emotion_state.emotion;affect=emotion_state.emotions
  var pending: Dictionary=reaction_pose.get(room,{})
  if pending.has("requested_pose"):
   gesture=str(pending.requested_pose)
   gesture_point=pending.get("point",Vector3.INF)
   pending.erase("requested_pose")
 if gesture=="point" and gesture_point.is_finite():_set_attention(room,id,gesture_point)
 if priority>=2 or mood!="steady":
  _character_gesture(room,_model_for_room(room,id),mood,raised,gesture,gesture_point)
  reaction_pose[room].affect=affect
  reaction_pose[room].speech_serial=serial
  reaction_pose[room].erase("requested_pose")
 if is_instance_valid(reaction_labels.get(room)):reaction_labels[room].queue_free()
 reaction_labels.erase(room);reaction_until.erase(room)
 if serial<=0:
  # Legacy text-only reactions use the same screen-space caption queue.
  if is_instance_valid(speech_player):
   var caption_channel:="reaction:"+room
   speech_player.accept(caption_channel,str(Roster.entry(id).name),_next_speech(caption_channel),text,priority,root,null,1.,{"expect_audio":false})
  return
 if serial>0 and is_instance_valid(speech_player):
  speech_player.configure(bool(game.client_preferences.values.teacher_speech),bool(game.client_preferences.values.teacher_subtitles))
  var local_room: String=game.campus.registry.locate(game.player.global_position)
  var use_openai: bool=multiplayer.is_server() and _uses_class_voice() and (local_room==room or not _voice_recipients(room).is_empty())
  var delivery:=Characters.speech(Characters.teacher(id),_speech_model(),priority,mood,affect) if use_openai else {}
  if use_openai and not bool(delivery.get("ok",false)):use_openai=false
  if priority==2 and _ai_activity(room).get("phase","")=="lesson" and bool(delivery.get("ok",false)):_educational_voice_delivery(delivery)
  if provider:delivery=audio_delivery.duplicate(true)
  var lecture_caption:=_lesson_caption_fallback(room,priority,local_room)
  var options:={"expect_audio":provider or use_openai,"authoritative_audio":multiplayer.is_server(),"character_id":id,"conversation_id":str(_ai_activity(room).get("id","")),"delivery":delivery,"lecture_caption_fallback":lecture_caption,"reply_caption_fallback":priority==3,"reply_caption_range":16.0}
  if priority==2 or (priority==3 and _lecture_host_state(room).get("question_visual_transaction",{}).get("mode","")=="presentation"):
   var slide: Dictionary=_lecture_host_state(room).get("lecture_presentation_slide",{})
   options.merge(LectureRuntime.presentation_speech_options(slide,text))
  if priority in [2,3]:
   # The reliable host payload owns guest beat boundaries. Guests intentionally
   # have no private question transaction, including for priority-3 supplements.
   for option in ["presentation_parts","part_pause_ms"]:
    if audio_delivery.has(option):options[option]=audio_delivery[option]
   if audio_delivery.has("continuous_narration"):
    if not audio_delivery.continuous_narration is bool:return
    options.continuous_narration=audio_delivery.continuous_narration
  for option in ["presentation_parts","part_pause_ms"]:
   if options.has(option):
    if not options[option] is Array:return
    delivery[option]=options[option].duplicate()
  if options.get("continuous_narration",false):delivery.continuous_narration=true
  if options.has("presentation_parts") and not CharacterSpeech.valid_presentation_parts(options.presentation_parts,text):return
  options.delivery=delivery
  var key:=_provider_speech_key(id,text,delivery) if use_openai else speech_cache_key(id,text)
  var stream: AudioStreamWAV=speech_player.stream_for(key) if use_openai or not provider else null
  if stream!=null and not SpeechPlayer.stream_matches_parts(stream,options.get("presentation_parts",[]),text):stream=null
  if stream!=null:_character_audio_ready(room,serial)
  if not speech_player.accept(room,str(Roster.entry(id).name),serial,text,priority,root,stream,1.0,options):return
  if provider:
   pending_voice[_voice_key(room,serial)]={"serial":serial,"teacher":id,"text":text,"priority":priority,"at":Time.get_ticks_msec(),"room":room}
   return
  if use_openai:
   speech_routes[_voice_key(room,serial)]=_new_speech_route(room,serial,room,id,_voice_recipients(room),_model_for_room(room,id),str(_ai_activity(room).get("id","")))
   speech_routes[_voice_key(room,serial)].audio_delivery={"projection":delivery.get("projection","normal"),"intensity":delivery.get("intensity",.5)}
   for option in ["presentation_parts","part_pause_ms"]:
    if options.has(option):speech_routes[_voice_key(room,serial)].audio_delivery[option]=options[option].duplicate()
   if options.get("continuous_narration",false):speech_routes[_voice_key(room,serial)].audio_delivery.continuous_narration=true
   _request_reaction_audio(room,serial,id,text,key,priority+(10 if local_room==room else 0),delivery)

func _lesson_caption_fallback(room: String,priority: int,local_room: String) -> bool:
 if priority!=2 or local_room!=room:return false
 var activity:=_ai_activity(room)
 if activity.get("phase","")!="lesson":return false
 if activity.get("kind","")=="lecture" or activity.get("coverage_driven",false):return true
 # Ordinary labs now use the same verified delivery receipts as lectures.
 # Their offline narration must remain visible when no audio is available.
 var state:=_lecture_host_state(room)
 var presentation: Dictionary=game.school.presentation if is_same(state,game.school.activity) else state.get("teaching",{})
 return ClassLessonPlan.coverage_driven(state,presentation)

static func _voice_key(channel: String,serial: int) -> String:
 return channel+"|"+str(serial)

func _request_reaction_audio(channel: String,serial: int,id: String,text: String,key: String,priority: int,delivery: Dictionary) -> void:
 var timing: Dictionary=speech_turn_timings.get(channel+":"+str(serial),{})
 var owner:=str(timing.get("event_id",""))
 if not bool(delivery.get("ok",false)):
  speech_synth.discard_prefetch(owner)
  _speech_completed(channel,serial,key,null,str(delivery.get("error","incompatible_voice")));return
 if delivery.has("presentation_parts") and not CharacterSpeech.valid_presentation_parts(delivery.presentation_parts,text):
  speech_synth.discard_prefetch(owner)
  _speech_completed(channel,serial,key,null,"invalid_presentation_parts");return
 var stream: AudioStreamWAV=speech_player.stream_for(key)
 if SpeechPlayer.stream_matches_parts(stream,delivery.get("presentation_parts",[]),text):
  speech_synth.discard_prefetch(owner)
  _speech_completed.call_deferred(channel,serial,key,stream,"ok");return
 delivery=delivery.duplicate(true)
 delivery.erase("segmented");delivery.erase("sentence_mode");delivery.erase("prefetch_turn")
 delivery.early_stream=bool(timing.get("stream_safe",false)) and RegEx.create_from_string("[0-9=+*/%]|\\b(?:volts?|amps?|ohms?|watts?|hazard|danger|emergency|exam|assessment)\\b").search(text.to_lower())==null
 if delivery.has("presentation_parts"):
  # A supplementary presentation owns the same exact cue contract as a
  # lecture, even while the question transaction deliberately holds it.
  delivery.lecture_parts=true
  delivery.early_stream=false
 if channel in LECTURE_ROOMS and not lesson_question_active(channel):
  if _ai_activity(channel).get("phase","")=="lesson":
   delivery.lecture_parts=true
   delivery.early_stream=false
  var lesson_state:=_lecture_host_state(channel)
  var speculative: Dictionary=lesson_state.get("lecture_audio_prefetch",{})
  var plan: Dictionary=lesson_state.get("lecture_segment_plans",{}).get(str(lesson_state.get("lecture_segment",0)),{})
  if speculative.get("key","")==key and int(speculative.get("instance",-1))==int(plan.get("instance",0)) and int(speculative.get("index",-1))==int(plan.get("cursor",0)):
   delivery.whole_prefetch=true
   delivery.prefetch_turn=str(speculative.owner)
   delivery.early_stream=false
   lesson_state.erase("lecture_audio_prefetch")
   LectureRuntime.metric(lesson_state,"audio_prefetch_claims")
 var route: Dictionary=speech_routes.get(_voice_key(channel,serial),{})
 if not route.is_empty():route.live_delivery={"projection":delivery.get("projection","normal"),"intensity":delivery.get("intensity",.5)}
 speech_synth.discard_prefetch(owner)
 var result: String=speech_synth.request(channel,serial,id,text,key,priority,delivery)
 if result in ["queued","duplicate"]:_report_reply_stage(channel,serial,"tts_generating")
 if result not in ["queued","duplicate","cached"]:
  speech_synth.discard_prefetch(owner)
  _speech_completed(channel,serial,key,null,result)

func _new_speech_route(channel: String,serial: int,room: String,actor: String,peers: Array,anchor: Node3D,class_id: String="",private_peer: int=0,max_range: float=0.) -> Dictionary:
 var route:={"peers":peers.duplicate(),"room":room,"actor":actor,"class_id":class_id,"phase":str(_ai_activity(room).get("phase","")) if not class_id.is_empty() else "","epoch":character_epoch,"generation":int(_ai_activity(room).get("_lecture_generation",0)) if not class_id.is_empty() else 0,"created":Time.get_ticks_msec(),
  "local_tracking":speech_player.has_utterance(channel,serial),"cancel_revision":speech_player.cancellation_revision(channel),"private_peer":private_peer,"max_range":max_range,"anchor":weakref(anchor) if is_instance_valid(anchor) else null}
 if private_peer>0 and is_instance_valid(natural_voice):
  var turn: Dictionary=natural_voice.remote_turns.get(private_peer,{})
  if str(turn.get("target",{}).get("student",""))==actor:route.voice_token=str(turn.get("token",""))
 return route

func _speech_route_current(channel: String,serial: int,route: Dictionary) -> bool:
 if route.is_empty() or int(route.get("epoch",-1))!=character_epoch or Time.get_ticks_msec()-int(route.get("last_progress",route.get("created",0)))>150000 or Time.get_ticks_msec()-int(route.get("created",0))>600000:return false
 var reference: WeakRef=route.get("anchor")
 var anchor: Node3D=reference.get_ref() if reference!=null else null
 if not is_instance_valid(anchor) or anchor.is_queued_for_deletion():return false
 var room:=str(route.get("room",""))
 var class_id:=str(route.get("class_id",""))
 if not class_id.is_empty():
  var activity:=_ai_activity(room)
  if str(activity.get("id",""))!=class_id or str(activity.get("phase",""))!=str(route.get("phase","")) or int(activity.get("_lecture_generation",0))!=int(route.get("generation",0)) or game.lecture_classes.lecture_paused(room):return false
 if int(route.get("cancel_revision",-1))!=speech_player.cancellation_revision(channel) or speech_player.was_cancelled(channel,serial):return false
 var private_peer:=int(route.get("private_peer",0))
 if private_peer>0:
  if not game.session.roster.has(private_peer):return false
  var token:=str(route.get("voice_token",""))
  if not token.is_empty() and (not is_instance_valid(natural_voice) or not natural_voice.is_current(private_peer,token)):return false
 return true

func _speech_route_recipient(peer: int,route: Dictionary) -> bool:
 if not game.session.online or not game.session.peer_connected_now(peer):return false
 var room:=str(route.get("room",""))
 if peer==int(route.get("private_peer",0)):return true
 if not room.is_empty() and not game.lecture_classes._inside(peer,room):return false
 var max_range:=float(route.get("max_range",0.))
 if max_range>0.:
  var reference: WeakRef=route.get("anchor")
  var anchor: Node3D=reference.get_ref() if reference!=null else null
  if not is_instance_valid(anchor) or game.lecture_classes._position(peer).distance_to(anchor.global_position)>max_range:return false
 return true

func _speech_pcm_ready(channel: String,serial: int,offset: int,pcm: PackedByteArray) -> void:
 var token:=_voice_key(channel,serial)
 var route: Dictionary=speech_routes.get(token,{})
 if not _speech_route_current(channel,serial,route):return
 if pcm.is_empty() or pcm.size()>12000 or pcm.size()%2!=0:return
 if offset==0:
  _character_audio_ready(channel,serial)
  route.live_peers=[];route.live_departed=[]
  for peer in route.get("peers",[]):
   if _speech_route_recipient(int(peer),route):route.live_peers.append(int(peer))
  route.live_local=speech_player.append_live_pcm(channel,serial,offset,pcm,route.get("live_delivery",{}))
 elif bool(route.get("live_local",false)):
  if not speech_player.append_live_pcm(channel,serial,offset,pcm,route.get("live_delivery",{})):
   speech_player.finish_live_pcm(channel,serial,false)
   route.live_local=false;route.live_local_failed=true
 for peer in route.get("live_peers",[]):
  if int(peer) in route.get("live_departed",[]):continue
  if _speech_route_recipient(int(peer),route):_voice_live_pcm.rpc_id(int(peer),channel,serial,offset,pcm,route.get("live_delivery",{}))
  else:
   route.live_departed.append(int(peer))
   if game.session.online and game.session.peer_connected_now(int(peer)):_voice_cancel.rpc_id(int(peer),channel,serial)

func _speech_timing_ready(channel: String,serial: int,offset: int,chars: int,total: int) -> void:
 var route: Dictionary=speech_routes.get(_voice_key(channel,serial),{})
 if not _speech_route_current(channel,serial,route):return
 if bool(route.get("live_local",false)):speech_player.add_live_checkpoint(channel,serial,offset,chars,total)
 for peer in route.get("live_peers",[]):
  if int(peer) not in route.get("live_departed",[]) and _speech_route_recipient(int(peer),route):_voice_live_checkpoint.rpc_id(int(peer),channel,serial,offset,chars,total)

@rpc("authority","call_remote","reliable")
func _voice_live_checkpoint(channel: String,serial: int,offset: int,chars: int,total: int) -> void:
 if pending_voice.has(_voice_key(channel,serial)):speech_player.add_live_checkpoint(channel,serial,offset,chars,total)

@rpc("authority","call_remote","reliable")
func _voice_live_pcm(channel: String,serial: int,offset: int,pcm: PackedByteArray,delivery: Dictionary) -> void:
 if not pending_voice.has(_voice_key(channel,serial)) or pcm.size()>12000:return
 speech_player.append_live_pcm(channel,serial,offset,pcm,delivery)

@rpc("authority","call_remote","reliable")
func _voice_live_end(channel: String,serial: int,success: bool,total_bytes: int=0) -> void:
 if not pending_voice.has(_voice_key(channel,serial)):return
 pending_voice.erase(_voice_key(channel,serial))
 if not speech_player.finish_live_pcm(channel,serial,success,total_bytes):
  speech_player.fail_stream(channel,serial,"Speech unavailable; written dialogue preserved.")

func _speech_completed(channel: String,serial: int,key: String,stream: AudioStreamWAV,status: String) -> void:
 if not is_instance_valid(speech_player):return
 var token:=_voice_key(channel,serial)
 var route: Dictionary=speech_routes.get(token,{})
 if route.is_empty():return
 pending_voice.erase(token)
 var recipients: Array=route.get("peers",[])
 if status=="cancelled" or not _speech_route_current(channel,serial,route):
  speech_routes.erase(token);speech_player.cancel_utterance(channel,serial)
  for peer in recipients:
   if game.session.online and game.session.peer_connected_now(int(peer)):_voice_cancel.rpc_id(int(peer),channel,serial)
  return
 if status in ["segments_ok","segments_partial"] and route.get("segmented",false):
  if status=="segments_partial":_report_reply_stage(channel,serial,"tts_partial",status)
  route.generation_complete=true
  if int(route.get("sending",0))==0:speech_routes.erase(token)
  return
 if status!="ok" or stream==null:
  _report_reply_stage(channel,serial,"tts_failed",status)
  if route.get("live_local",false):speech_player.finish_live_pcm(channel,serial,false)
  for peer in route.get("live_peers",[]):
   if _speech_route_recipient(int(peer),route):_voice_live_end.rpc_id(int(peer),channel,serial,false)
  if route.get("segmented",false) and int(route.get("sending",0))>0:
   route.final_failure=status;route.generation_complete=true
   speech_player.fail_stream(channel,serial,status)
   return
  speech_routes.erase(token);speech_player.fail_stream(channel,serial,status)
  for peer in recipients:
   if _speech_route_recipient(int(peer),route):_voice_fallback.rpc_id(int(peer),channel,serial)
  return
 if not speech_player.cache_stream(key,stream):
  _report_reply_stage(channel,serial,"tts_failed","Invalid audio stream")
  speech_routes.erase(token);speech_player.fail_stream(channel,serial,"invalid audio")
  for peer in recipients:
   if _speech_route_recipient(int(peer),route):_voice_fallback.rpc_id(int(peer),channel,serial)
  return
 if not route.get("segmented",false) and stream.has_meta("speech_parts"):
  var metadata: Variant=stream.get_meta("speech_parts")
  var texts: Array=metadata.get("texts",[]) if metadata is Dictionary else []
  var cached: Dictionary=SpeechPlayer._cached_segments(stream," ".join(texts))
  for index in cached:
   var part: Dictionary=cached[index]
   _speech_segment_completed(channel,serial,key,part.stream,"ok",int(index),cached.size(),str(part.text))
 if route.get("segmented",false):
  # Parts already reached their listeners. The assembled WAV is only cached;
  # replaying it here would repeat both audio and subtitles.
  route.generation_complete=true
  if int(route.get("sending",0))==0:speech_routes.erase(token)
  return
 if route.get("live_local",false):speech_player.finish_live_pcm(channel,serial,true,stream.data.size())
 elif not route.get("live_local_failed",false):
  _character_audio_ready(channel,serial)
  speech_player.deliver_stream(channel,serial,stream)
 var available: Array=[]
 for peer in recipients:
  if not _speech_route_recipient(int(peer),route):continue
  if int(peer) in route.get("live_peers",[]):_voice_live_end.rpc_id(int(peer),channel,serial,true,stream.data.size())
  else:available.append(int(peer))
 route.sending=available.size()
 if available.is_empty():speech_routes.erase(token);return
 for peer in available:_send_voice_clip_to(int(peer),channel,serial,stream,route)

func _speech_chunk_outcome(details: Dictionary) -> void:
 var channel:=str(details.get("channel",""))
 var route: Dictionary=speech_routes.get(_voice_key(channel,int(details.get("utterance_serial",0))),{})
 var room:=str(route.get("room",voice_channel_rooms.get(channel,channel)))
 _debug_event(room,"speech_chunk",details)

func _speech_segment_completed(channel: String,serial: int,key: String,stream: AudioStreamWAV,status: String,index: int,total: int,text: String) -> void:
 if not is_instance_valid(speech_player) or total<2 or total>SpeechPlayer.MAX_SEGMENTS or index<0 or index>=total:return
 var token:=_voice_key(channel,serial)
 var route: Dictionary=speech_routes.get(token,{})
 if route.is_empty():return
 if not _speech_route_current(channel,serial,route):
  _speech_completed(channel,serial,key,null,"cancelled");return
 var segments: Dictionary=route.get_or_add("segments",{})
 if segments.has(index):return
 route.segmented=true;route.last_progress=Time.get_ticks_msec();segments[index]=true
 if status!="ok" or not SpeechPlayer.valid_stream(stream):
  var reason: String=status if status!="ok" else "invalid audio"
  speech_player.fail_segment(channel,serial,index,total,text,reason)
  _report_reply_stage(channel,serial,"tts_partial",reason)
  for peer in route.get("peers",[]):
   if _speech_route_recipient(int(peer),route):_voice_segment_fallback.rpc_id(int(peer),channel,serial,index,total,text,reason)
  return
 _character_audio_ready(channel,serial)
 speech_player.deliver_segment(channel,serial,stream,index,total,text)
 var metadata:={"segment_index":index,"segment_total":total,"segment_text":text}
 for peer in route.get("peers",[]):
  if not _speech_route_recipient(int(peer),route):continue
  route.sending=int(route.get("sending",0))+1
  _send_voice_clip_to(int(peer),channel,serial,stream,route,metadata)

func _send_voice_clip(room: String,serial: int,stream: AudioStreamWAV) -> void:
 var route: Dictionary=speech_routes.get(_voice_key(room,serial),{})
 if route.is_empty() or not _speech_route_current(room,serial,route):return
 for peer in route.get("peers",[]):
  if _speech_route_recipient(int(peer),route):_send_voice_clip_to(int(peer),room,serial,stream,route)

func _send_voice_clip_to(peer: int,channel: String,serial: int,stream: AudioStreamWAV,route: Dictionary={},segment: Dictionary={}) -> void:
 if not SpeechPlayer.valid_stream(stream):
  if game.session.online and game.session.peer_connected_now(peer):_voice_fallback.rpc_id(peer,channel,serial)
  _voice_send_finished(channel,serial,route);return
 var epoch:=character_epoch
 var samples:=stream.data
 var metadata:={"sha256":preload("res://scripts/campus/voice/speech_audio_transfer.gd").digest(samples),"projection":str(stream.get_meta("voice_projection","normal")),"normalized":bool(stream.get_meta("voice_normalized",false))}
 metadata.merge(segment)
 if stream.has_meta("speech_continuity"):metadata.continuity=stream.get_meta("speech_continuity").duplicate(true)
 for offset in range(0,samples.size(),12000):
  if epoch!=character_epoch or not game.session.online or not game.session.peer_connected_now(peer):break
  if not route.is_empty() and (not _speech_route_current(channel,serial,route) or not _speech_route_recipient(peer,route)):
   _voice_cancel.rpc_id(peer,channel,serial);break
  _voice_chunk.rpc_id(peer,channel,serial,samples.size(),offset,stream.mix_rate,stream.stereo,samples.slice(offset,offset+12000),metadata)
  if offset%(12000*8)==0:await get_tree().process_frame
 _voice_send_finished(channel,serial,route)

func _voice_send_finished(channel: String,serial: int,route: Dictionary) -> void:
 if route.is_empty():return
 route.sending=maxi(0,int(route.get("sending",1))-1)
 if int(route.sending)==0 and (not route.get("segmented",false) or route.get("generation_complete",false)) and is_same(speech_routes.get(_voice_key(channel,serial),{}),route):
  if route.has("final_failure"):
   for peer in route.get("peers",[]):
    if _speech_route_recipient(int(peer),route):_voice_fallback.rpc_id(int(peer),channel,serial)
  speech_routes.erase(_voice_key(channel,serial))

@rpc("authority","call_remote","reliable")
func _voice_cancel(channel: String,serial: int) -> void:
 pending_voice.erase(_voice_key(channel,serial));voice_transfer.cancel(channel,serial)
 if is_instance_valid(speech_player):speech_player.cancel_utterance(channel,serial)

@rpc("authority","call_remote","reliable")
func _voice_fallback(channel: String,serial: int) -> void:
 pending_voice.erase(_voice_key(channel,serial));voice_transfer.cancel(channel,serial)
 if is_instance_valid(speech_player):speech_player.fail_stream(channel,serial,"Speech unavailable; dialogue preserved.")

@rpc("authority","call_remote","reliable")
func _voice_segment_fallback(channel: String,serial: int,index: int,total: int,text: String,reason: String) -> void:
 var token:=_voice_key(channel,serial)
 if not is_instance_valid(speech_player) or not pending_voice.has(token) or total<2 or total>SpeechPlayer.MAX_SEGMENTS or index<0 or index>=total:return
 var waiting: Dictionary=pending_voice[token]
 var parts: Dictionary=waiting.get_or_add("received_segments",{})
 if parts.has(index):return
 if not speech_player.fail_segment(channel,serial,index,total,text,reason):return
 parts[index]=true;waiting.at=Time.get_ticks_msec()
 if parts.size()==total:pending_voice.erase(token)

@rpc("authority","call_remote","reliable")
func _voice_chunk(channel: String,serial: int,total: int,offset: int,rate: int,stereo: bool,chunk: PackedByteArray,metadata: Dictionary={}) -> void:
 if not is_instance_valid(speech_player) or not speech_player.speech_enabled or not pending_voice.has(_voice_key(channel,serial)) or not speech_player.has_pending(channel,serial):return
 var received: Dictionary=voice_transfer.push(channel,serial,total,offset,rate,stereo,chunk,metadata)
 if not received.get("ok",false):
  if str(received.get("error","")) in ["digest mismatch","transfer capacity"]:_voice_fallback(channel,serial)
  return
 if received.get("complete",false):
  if int(received.get("segment_total",1))>1:
   var index:=int(received.segment_index)
   var total_parts:=int(received.segment_total)
   var waiting: Dictionary=pending_voice[_voice_key(channel,serial)]
   var parts: Dictionary=waiting.get_or_add("received_segments",{})
   if parts.has(index):return
   if not speech_player.deliver_segment(channel,serial,received.stream,index,total_parts,str(received.segment_text)):
    _voice_fallback(channel,serial);return
   parts[index]=true
   waiting.at=Time.get_ticks_msec()
   if parts.size()==total_parts:pending_voice.erase(_voice_key(channel,serial))
  else:
   pending_voice.erase(_voice_key(channel,serial))
   speech_player.deliver_stream(channel,serial,received.stream)

# Shared natural-voice entry points. The host revalidates identity, class and hearing.
func _manual_debug_target() -> Dictionary:
 return {"room":conversation_room,"class_id":conversation_class,"student":conversation_student,"id":str(conversation.get_meta("selected_character_id",""))}

func _report_voice_stage(peer: int,context: Dictionary,stage: String,message: String="") -> void:
 if context.get("mode")=="manual":
  if context.get("input_kind","microphone")!="microphone" or not _manual_context_current(peer,context):return
  if peer==multiplayer.get_unique_id():_manual_hearing_status(str(context.token),str(context.request_id),stage,message.left(500))
  elif game.session.online and game.session.peer_connected_now(peer):_manual_hearing_status.rpc_id(peer,str(context.token),str(context.request_id),stage,message.left(500))
  return
 if is_instance_valid(natural_voice):natural_voice.report_stage(peer,context,stage,message)

@rpc("authority","call_remote","reliable")
func _manual_hearing_status(nonce: String,request_id: String,stage: String,message: String) -> void:
 if nonce!=manual_conversation_nonce or request_id!=manual_latest_request or not _selected_conversation_current(false) or not is_instance_valid(natural_voice):return
 if manual_voice_stage.get("request_id","")!=request_id:manual_voice_stage={"request_id":request_id,"rank":0,"transcript":""}
 var rank: int=natural_voice.stage_rank(stage)
 if rank<=0 or rank<int(manual_voice_stage.rank):return
 manual_voice_stage.rank=rank
 if stage=="transcription_received":manual_voice_stage.transcript=message
 natural_voice.show_stage(_manual_debug_target(),stage,message,str(manual_voice_stage.transcript),true)

func _voice_context_valid(peer: int,context: Dictionary) -> bool:
 if context.get("mode")=="manual":return _manual_context_current(peer,context)
 return context.is_empty() or (is_instance_valid(natural_voice) and natural_voice.is_current(peer,str(context.get("token",""))))

static func _natural_voice_context(context: Dictionary) -> bool:
 return not context.is_empty() and context.get("mode")!="manual"

func _voice_model(target: Dictionary) -> Node3D:
 if not str(target.get("student","")).is_empty():return game.lecture_classes.classroom_students.models.get(str(target.get("class_id",""))+":"+str(target.student)) as Node3D
 if str(target.get("id",""))=="ms_lunch":return lunch
 return _model_for_room(str(target.get("room","")),str(target.get("id","")))

func _voice_visible(peer: int,model: Node3D) -> bool:
 if not is_instance_valid(model):return false
 var point: Vector3=game.lecture_classes._position(peer)
 if not point.is_finite():return false
 var excluded: Array[RID]=[]
 if is_instance_valid(game.player):excluded.append(game.player.get_rid())
 if model is CollisionObject3D:excluded.append(model.get_rid())
 for collider in model.find_children("*","CollisionObject3D",true,false):excluded.append(collider.get_rid())
 return not VoiceMixer.speech_obstructed(get_world_3d().direct_space_state,_voice_ear(peer),_voice_head(model),excluded)

func _voice_head(model: Node3D) -> Vector3:
 var head:=CharacterFace.head_for(model)
 return head.global_position if is_instance_valid(head) else model.global_position+Vector3.UP*1.4

func _voice_ear(peer: int) -> Vector3:
 if peer==multiplayer.get_unique_id() and is_instance_valid(game.player.eyes):return game.player.eyes.global_position
 var point: Vector3=game.lecture_classes._position(peer)
 var pose: Dictionary=game.session.poses.get(peer,{})
 return point+Vector3.UP*(1.16 if bool(pose.get("seated",false)) else 1.5)

func voice_candidates(peer: int) -> Array:
 var result: Array=[]
 if not game.session.roster.has(peer):return result
 var point: Vector3=game.lecture_classes._position(peer)
 if not point.is_finite():return result
 var room: String=game.campus.registry.locate(point)
 var activity:=_ai_activity(room)
 var teacher:=str(activity.get("teacher",""))
 var teacher_model:=_model_for_room(room,teacher) if Roster.has(teacher) else null
 if is_instance_valid(teacher_model):
  result.append({"id":teacher,"name":str(Roster.entry(teacher).name),"room":room,"class_id":str(activity.get("id","")),"student":"","classroom_teacher":activity.get("phase","")=="lesson","position":_voice_head(teacher_model),"visible":_voice_visible(peer,teacher_model),"invited":_voice_invitation_valid(peer,{"room":room,"class_id":str(activity.get("id",""))})})
 if is_instance_valid(lunch) and lunch.visible and game.campus.registry.locate(lunch.global_position)==room:
  result.append({"id":"ms_lunch","name":"Ms Lunch","room":room,"class_id":"","student":"","position":_voice_head(lunch),"visible":_voice_visible(peer,lunch)})
 var students: Node=game.lecture_classes.classroom_students
 var class_id:=str(activity.get("id",""))
 for key in students.models:
  var model: Node3D=students.models[key]
  if not is_instance_valid(model) or not model.visible or not str(key).begins_with(class_id+":") or class_id.is_empty():continue
  var actor:=str(key).trim_prefix(class_id+":")
  var person:=Classmates.profile_for(actor)
  if person.is_empty() or point.distance_to(model.global_position)>7.:continue
  result.append({"id":actor,"name":str(person.name),"room":room,"class_id":class_id,"student":actor,"position":_voice_head(model),"visible":_voice_visible(peer,model)})
 return result

func voice_target_valid(peer: int,target: Dictionary) -> bool:
 if not game.session.roster.has(peer) or target.is_empty():return false
 if is_instance_valid(game.get("smartphones")):
  var phone: Node=game.smartphones.comm
  if multiplayer.is_server() and phone.calls.get(peer,{}).get("state","")=="active":return false
 var point: Vector3=game.lecture_classes._position(peer)
 if not point.is_finite() or game.campus.registry.locate(point)!=str(target.get("room","")):return false
 for candidate in voice_candidates(peer):
  if candidate.id==str(target.get("id","")) and candidate.class_id==str(target.get("class_id","")) and str(candidate.get("student",""))==str(target.get("student","")) and candidate.get("visible",false):
   var range_limit:=16.0 if bool(target.get("invited",false)) and _voice_invitation_valid(peer,target) else 7.0
   return _voice_ear(peer).distance_to(candidate.position)<=range_limit
 return false

func _voice_invitation_valid(peer: int,target: Dictionary) -> bool:
 var invitation: Dictionary=voice_invitations.get(peer,{})
 if int(invitation.get("until",0))>Time.get_ticks_msec() and str(invitation.get("room",""))==str(target.get("room","")) and str(invitation.get("class_id",""))==str(target.get("class_id","")):return true
 var room:=str(target.get("room",""))
 var call: Dictionary=class_calls.get(room,{})
 return not call.is_empty() and str(call.get("identity",""))==str(game.school.identities.get(peer,"")) and str(call.get("class_id",""))==str(target.get("class_id",""))

func _voice_channel(target: Dictionary) -> String:
 if not str(target.get("student","")).is_empty():return "classmate:"+str(target.student)
 return "npc:"+str(target.get("id","")) if str(target.get("class_id","")).is_empty() else str(target.get("room",""))

func attend_voice_target(peer: int,target: Dictionary) -> void:
 var point: Vector3=game.lecture_classes._position(peer)
 if not str(target.get("student","")).is_empty():game.lecture_classes.classroom_students.focus_on_player(str(target.class_id),str(target.student))
 else:_publish_attention(str(target.get("room","")),str(target.id),point)

func pause_voice_target(target: Dictionary,peer: int=0,context: Dictionary={}) -> void:
 if multiplayer.is_server() and peer>0 and lecture_voice_requires_host(target):
  var room:=str(target.get("room",""))
  if not _voice_context_valid(peer,context) or not _matches_selected_target(_ai_activity(room),str(target.get("id","")),str(target.get("class_id",""))):return
  var admission:=_lecture_question_admission(peer,room,context,true)
  if admission in ["existing","duplicate"]:return
  if admission=="deferred":
   _defer_lecture_question(peer,room,str(target.get("id","")),context)
   return
 if is_instance_valid(speech_player):speech_player.pause_for_interruption(_voice_channel(target))
 if multiplayer.is_server() and game.session.online:
  for recipient in _voice_recipients(str(target.get("room",""))):_voice_pause.rpc_id(recipient,_voice_channel(target),true)

func resume_voice_target(target: Dictionary,peer: int=0,context: Dictionary={}) -> void:
 if peer>0 and lecture_voice_requires_host(target):
  if multiplayer.is_server():
   var room:=str(target.get("room",""))
   if _matches_selected_target(_ai_activity(room),str(target.get("id","")),str(target.get("class_id",""))):_resume_unaccepted_lecture_question(peer,room,context)
  return
 resume_voice_channel(_voice_channel(target),str(target.get("room","")))

func resume_voice_channel(channel: String,room: String) -> void:
 if channel==room:
  var state:=_lecture_host_state(room)
  if state.has("question_visual_transaction") or (state.get("presentation_annotation_busy",false) and not state.get("presentation_annotation_concurrent",false)) or _lecture_recording_pending(room) or _hand_hold_active(room) or room in ai_busy.values() or questions.any(func(entry: Dictionary):return entry.get("room")==room and not entry.has("student")):return
  _set_hand_hold(room,false)
 if is_instance_valid(speech_player):speech_player.resume_suspended(channel)
 if multiplayer.is_server() and game.session.online:
  for peer in _voice_recipients(room):_voice_pause.rpc_id(peer,channel,false)

@rpc("authority","call_remote","reliable")
func _voice_pause(channel: String,pause: bool) -> void:
 if not is_instance_valid(speech_player):return
 if pause:speech_player.pause_for_interruption(channel)
 else:speech_player.resume_suspended(channel)

func any_voice_playing() -> bool:
 return is_instance_valid(speech_player) and not speech_player.active.is_empty()

# Chat targets are selected from the same host-visible candidates as speech.
# Require explicit addressing, or a live invitation, so ordinary player chat
# never makes every nearby NPC generate a reply.
func accept_text_chat(peer: int,message: String) -> void:
 if not multiplayer.is_server() or not game.session.roster.has(peer):return
 var addressed:=message.begins_with("@")
 var colon:=message.find(":") if addressed else -1
 if addressed and colon<2:return
 var name:=message.substr(1,colon-1).strip_edges().to_lower() if addressed else ""
 var content:=message.substr(colon+1).strip_edges() if addressed else message.strip_edges()
 if content.is_empty():return
 var candidates: Array=[]
 for candidate: Dictionary in voice_candidates(peer):
  if voice_target_valid(peer,candidate):candidates.append(candidate)
 var humans: Array=[]
 var position: Vector3=game.lecture_classes._position(peer)
 for other in game.session.roster:
  if int(other)==peer:continue
  if addressed and name==str(game.session.roster[other].get("name","")).to_lower():return
  var point: Vector3=game.lecture_classes._position(int(other))
  if point.is_finite() and position.distance_to(point)<=20. and game.campus.registry.locate(position)==game.campus.registry.locate(point):humans.append(point+Vector3.UP*1.5)
 var matches: Array=[]
 if addressed:
  for target: Dictionary in candidates:
   if name==str(target.get("name","")).to_lower() or name==str(target.get("id","")).to_lower():matches.append(target)
 else:
  for target: Dictionary in candidates:
   if target.get("classroom_teacher",false) and target.get("invited",false) and voice_invitations.get(peer,{}).get("waiting",false):matches.append(target)
  if matches.is_empty() and humans.is_empty():
   var previous: Dictionary=chat_targets.get(peer,{})
   var current:=str(previous.get("actor","")) if int(previous.get("until",0))>Time.get_ticks_msec() else ""
   var yaw: float=float(game.session.poses.get(peer,{}).get("yaw",0.))
   var facing:=Vector3.FORWARD.rotated(Vector3.UP,yaw)
   if peer==multiplayer.get_unique_id() and is_instance_valid(game.player.eyes):facing=-game.player.eyes.global_basis.z
   var target:=preload("res://scripts/campus/voice/conversation_targeting.gd").select(candidates,_voice_ear(peer),facing,current,humans)
   if not target.is_empty():matches.append(target)
 if matches.size()!=1:return
 var target: Dictionary=matches[0]
 chat_targets[peer]={"actor":str(target.id),"until":Time.get_ticks_msec()+30000}
 attend_voice_target(peer,target)
 if not str(target.get("student","")).is_empty():_classmate_question(peer,str(target.room),str(target.class_id),str(target.student),content,{},7.)
 elif str(target.get("id",""))=="ms_lunch":_answer_ambient_turn(peer,target,content,{})
 else:_queue_question(peer,str(target.room),content,str(target.id),str(target.class_id))

func accept_voice_turn(peer: int,target: Dictionary,wav: PackedByteArray,context: Dictionary) -> void:
 if not multiplayer.is_server() or not _voice_context_valid(peer,context):return
 if not str(target.get("student","")).is_empty():_classmate_question(peer,str(target.room),str(target.class_id),str(target.student),wav,context)
 elif str(target.get("id",""))=="ms_lunch":_answer_ambient_voice(peer,target,wav,context)
 else:_queue_question(peer,str(target.room),wav,str(target.id),str(target.class_id),context)

func _answer_ambient_voice(peer: int,target: Dictionary,wav: PackedByteArray,context: Dictionary) -> void:
 _answer_ambient_turn(peer,target,wav,context)

func _answer_ambient_turn(peer: int,target: Dictionary,content: Variant,context: Dictionary) -> void:
 if not multiplayer.is_server() or not is_instance_valid(_voice_model(target)):return
 var epoch:=character_epoch
 var actor:=str(target.id)
 var deadline:=Time.get_ticks_msec()+120000
 while ai_busy.has(peer) or ai_busy.size()>=3 or actor in question_channels.values():
  if epoch!=character_epoch or not _voice_context_valid(peer,context):return
  if Time.get_ticks_msec()>deadline:
   _report_voice_stage(peer,context,"response_failed","The NPC conversation queue timed out.")
   _context_question_status(peer,str(target.room),actor,"The NPC conversation queue timed out. Please try again.",context)
   return
  await get_tree().create_timer(.05).timeout
 if epoch!=character_epoch or not _voice_context_valid(peer,context):return
 if not _sync_character_profile():
  _report_voice_stage(peer,context,"response_failed","The character memory profile is not ready. Please repeat the question.")
  _context_question_status(peer,str(target.room),actor,"The character memory profile is not ready. Please repeat the question.",context)
  return
 epoch=character_epoch
 if not _voice_context_valid(peer,context):return
 var owner:=_reserve_question(peer,str(target.room),"ambient",actor,voice_context_stamp(peer,str(target.room),true),context)
 var guard:=func():return _question_owned(peer,epoch,owner) and _voice_context_valid(peer,context) and is_instance_valid(_voice_model(target))
 var question: String=str(content) if content is String else ""
 if content is PackedByteArray:
  var transcript: Dictionary=await _transcribe_context(peer,content,context,guard)
  if not transcript.get("ok",false):
   if guard.call():
    _report_voice_stage(peer,context,"transcription_failed",str(transcript.get("error","Speech was not recognized.")))
    _context_question_status(peer,str(target.room),actor,str(transcript.get("error","Speech was not recognized.")),context)
   _release_question(peer,epoch,owner)
   return
  question=str(transcript.get("text","")).strip_edges()
  _report_voice_stage(peer,context,"transcription_received",question)
 if not guard.call() or question.is_empty():
  if guard.call():
   _report_voice_stage(peer,context,"transcription_failed","No speech was recognized.")
   _context_question_status(peer,str(target.room),actor,"No speech was recognized.",context)
  _release_question(peer,epoch,owner)
  return
 var person:=Characters.teacher(actor)
 var activity:={"id":"","phase":"freeplay","teacher":actor,"room":str(target.room)}
 var identity:=str(game.school.identities.get(peer,""))
 var extra:={"observations":_character_observations(peer,_voice_model(target),activity),"_valid":guard}
 if context.get("mode")=="manual":extra._text_progress=func(spoken: String):_context_stream_status(peer,str(target.room),actor,spoken,context)
 _publish_attention(str(target.room),actor,game.lecture_classes._position(peer))
 _report_voice_stage(peer,context,"response_generating")
 var response:=await generate_character_exchange(person,identity,activity,question,extra)
 var valid: bool=not response.is_empty() and not bool(response.get("cancelled",false)) and bool(guard.call())
 var released:=_release_question(peer,epoch,owner)
 if released and valid:
  if peer==multiplayer.get_unique_id():_record_campus_conversation("student_dialogue",{"room":target.room,"speaker":actor,"question":question,"reply":str(response.get("line","")),"source":response.get("source",""),"event_id":response.get("event_id","")})
  _report_voice_stage(peer,context,"intentional_silence" if response.get("silent",false) else ("response_failed" if response.get("source","")=="technical_unavailable" else "response_generated"),str(response.get("technical_status","")))
  var answer:=str(response.get("line","")) if response.get("source","")!="technical_unavailable" else str(response.get("technical_status","Character response unavailable."))
  _context_question_status(peer,str(target.room),actor,answer,context,response.get("source","")=="ai")
  if not bool(response.get("silent",false)) and response.get("source","")=="ai":
   _present_ambient_speech(target,answer,str(response.get("emotion","steady")),response.get("turn",{}).get("emotions",{}),peer,context)
 if released and context.get("mode")!="manual":resume_voice_target(target)

func invite_student_voice(peer: int,room: String,class_id: String,actor: String) -> void:
 if peer==multiplayer.get_unique_id():_student_voice_invitation(room,class_id,actor)
 elif game.session.online and game.session.peer_connected_now(peer):_student_voice_invitation.rpc_id(peer,room,class_id,actor)

@rpc("authority","call_remote","reliable")
func _student_voice_invitation(room: String,class_id: String,actor: String) -> void:
 _start_voice_conversation(room,true,actor,class_id)

func student_speech_pending(actor: String) -> bool:
 if not is_instance_valid(speech_player):return false
 var channel:="classmate:"+actor
 if speech_player.active.has(channel) or speech_player.presentations.has(channel) or speech_player.queued.has(channel) or speech_player.awaiting.has(channel) or speech_player.has_suspended(channel):return true
 for route in speech_routes.values():
  if str(route.get("actor",""))==actor:return true
 return false

func present_student_speech(room: String,class_id: String,actor: String,line: String,mood: String="steady",affect: Dictionary={},priority: int=0) -> void:
 if not multiplayer.is_server() or line.strip_edges().is_empty():return
 line=CharacterSpeech.complete(SpeechMath.display(line))
 var model: Node3D=game.lecture_classes.classroom_students.models.get(class_id+":"+actor)
 var person:=Classmates.profile_for(actor)
 if not is_instance_valid(model) or person.is_empty():return
 var channel:="classmate:"+actor
 var serial:=_next_speech(channel)
 var delivery:=Characters.speech(person,_speech_model(),priority,mood,affect)
 var activity:=_ai_activity(room)
 if priority==0 and activity.get("phase","") in ["lesson","assignment"]:delivery.projection="whisper"
 var radius:=5.0 if delivery.get("projection","")=="whisper" else 12.0
 var peers:=_near_voice_recipients(room,model.global_position,radius)
 var local_nearby: bool=game.player.global_position.distance_to(model.global_position)<=radius and game.campus.registry.locate(game.player.global_position)==room
 var local_audible: bool=local_nearby and bool(game.client_preferences.values.teacher_speech)
 if not local_nearby and peers.is_empty():return
 var provider:=_uses_class_voice() and bool(delivery.get("ok",false)) and (local_audible or not peers.is_empty())
 if local_nearby:_student_speech(room,class_id,actor,line,mood,affect,priority,serial,provider,delivery.get("projection","normal"))
 for peer in peers:_student_speech.rpc_id(peer,room,class_id,actor,line,mood,affect,priority,serial,provider,delivery.get("projection","normal"))
 if provider:
  speech_routes[_voice_key(channel,serial)]=_new_speech_route(channel,serial,room,actor,peers,model,class_id,0,5.0 if delivery.get("projection","")=="whisper" else 12.0)
  _request_reaction_audio(channel,serial,actor,line,_provider_speech_key(actor,line,delivery),priority,delivery)

@rpc("authority","call_remote","reliable")
func _student_speech(room: String,class_id: String,actor: String,line: String,mood: String,affect: Dictionary,priority: int,serial: int,provider: bool,projection: String="normal") -> void:
 var model: Node3D=game.lecture_classes.classroom_students.models.get(class_id+":"+actor)
 var person:=Classmates.profile_for(actor)
 if not is_instance_valid(model) or person.is_empty():return
 var channel:="classmate:"+actor
 voice_channel_rooms[channel]=room
 speech_player.configure(bool(game.client_preferences.values.teacher_speech),bool(game.client_preferences.values.teacher_subtitles))
 if not speech_player.accept(channel,str(person.name),serial,line,priority,model,null,1.0,{"expect_audio":provider,"authoritative_audio":multiplayer.is_server(),"character_id":actor,"conversation_id":class_id,"delivery":{"projection":projection}}):return
 if provider:pending_voice[_voice_key(channel,serial)]={"serial":serial,"teacher":actor,"text":line,"priority":priority,"at":Time.get_ticks_msec(),"room":room}
 _character_gesture(channel,model,mood,false)
 reaction_pose[channel].speech_serial=serial;reaction_pose[channel].affect=affect;reaction_pose[channel].person_id=actor

func _near_voice_recipients(room: String,position: Vector3,max_range: float) -> Array[int]:
 var recipients: Array[int]=[]
 for peer in _voice_recipients(room):
  var point: Vector3=game.lecture_classes._position(peer)
  if point.is_finite() and point.distance_to(position)<=max_range:recipients.append(peer)
 return recipients

func _present_ambient_speech(target: Dictionary,line: String,mood: String,affect: Dictionary,peer: int=0,context: Dictionary={}) -> void:
 line=CharacterSpeech.complete(SpeechMath.display(line))
 if line.is_empty():return
 if not is_instance_valid(_voice_model(target)):return
 var channel:=_voice_channel(target)
 var serial:=_next_speech(channel)
 var model:=_voice_model(target)
 if peer>0:_track_manual_speech(peer,context,channel,serial)
 var peers:=_near_voice_recipients(str(target.room),model.global_position,12.0)
 var local_nearby: bool=game.player.global_position.distance_to(model.global_position)<=12.0 and game.campus.registry.locate(game.player.global_position)==str(target.room)
 if peer==multiplayer.get_unique_id():local_nearby=true
 var local_audible: bool=local_nearby and bool(game.client_preferences.values.teacher_speech)
 if not local_nearby and peers.is_empty():return
 var delivery:=Characters.speech(Characters.teacher(str(target.id)),_speech_model(),3,mood,affect)
 var provider:=_uses_class_voice() and bool(delivery.get("ok",false)) and (local_audible or not peers.is_empty())
 if local_nearby:_ambient_speech(target,line,mood,affect,serial,provider)
 for recipient in peers:_ambient_speech.rpc_id(recipient,target,line,mood,affect,serial,provider)
 if provider:
  speech_routes[_voice_key(channel,serial)]=_new_speech_route(channel,serial,str(target.room),str(target.id),peers,model,str(target.get("class_id","")),0,12.0)
  _request_reaction_audio(channel,serial,str(target.id),line,_provider_speech_key(str(target.id),line,delivery),3,delivery)

@rpc("authority","call_remote","reliable")
func _ambient_speech(target: Dictionary,line: String,mood: String,affect: Dictionary,serial: int,provider: bool) -> void:
 var model:=_voice_model(target)
 if not is_instance_valid(model):return
 var channel:=_voice_channel(target)
 speech_player.configure(bool(game.client_preferences.values.teacher_speech),bool(game.client_preferences.values.teacher_subtitles))
 if not speech_player.accept(channel,str(target.get("name","")),serial,line,3,model,null,1.0,{"expect_audio":provider,"authoritative_audio":multiplayer.is_server(),"character_id":str(target.id),"reply_caption_fallback":true,"reply_caption_range":12.0}):return
 if provider:pending_voice[_voice_key(channel,serial)]={"serial":serial,"teacher":str(target.id),"text":line,"priority":3,"at":Time.get_ticks_msec(),"room":str(target.room)}
 _character_gesture(channel,model,mood,false)
 reaction_pose[channel].speech_serial=serial;reaction_pose[channel].affect=affect;reaction_pose[channel].person_id=str(target.id)

# Microphone turns use accept_voice_turn and the same character reasoning queue as typed text.
