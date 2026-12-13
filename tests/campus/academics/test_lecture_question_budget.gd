extends SceneTree
## Actual faculty admission/dispatch, router onset/delivery, speech suspension
## and completed-action reset. Replies and microphone PCM are local fixtures;
## this does not launch Main or claim hardware, network, or provider coverage.
const ROOM := "ety155_lecture"
const Speech = preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Runtime = preload("res://scripts/campus/academics/lecture_runtime.gd")
const TeacherAI = preload("res://scripts/campus/academics/teacher_ai.gd")

class Session extends Node:
	var roster := {1:{"name":"Host"},2:{"name":"Alice"},3:{"name":"Bob"},4:{"name":"Casey"}}
	var poses := {2:{"position":Vector3.ZERO},3:{"position":Vector3.ZERO},4:{"position":Vector3.ZERO}}
	var online := false
class School extends Node:
	var local_identity := "question-budget-host"
	var identities := {1:"host",2:"alice",3:"bob",4:"casey"}
	var activity: Dictionary = {}
	var presentation: Dictionary = {}
	var project := {"title":"Fixture lesson"}
	var assessment_id := "budget-class"
	var phase := "freeplay"
	var remaining := 1200.
	var teaching_seconds := 1200.
	func formal_active() -> bool: return phase == "lesson"
	func broadcast() -> void: pass
class Rooms extends Node:
	var classes: Dictionary = {}
	var public_classes: Dictionary = {}
	var formal_class: Dictionary = {}
	var classroom_events: Node
	var outside: Array[int] = []
	func _inside(peer: int,_room: String) -> bool: return peer not in outside
	func _now() -> float: return Time.get_unix_time_from_system()
	func lecture_paused(_room: String) -> bool: return false
	func _publish() -> void: pass
class AI extends Node:
	var busy := false
class Microphone extends Node:
	signal packet_ready(pcm: PackedByteArray,activity: Dictionary)
	var capture_epoch := 0
	func subscribe(_consumer: String,_enabled: bool) -> void: pass
class Game extends Node:
	var session := Session.new()
	var school := School.new()
	var lecture_classes := Rooms.new()
	var host_openai := AI.new()
	var player := Node3D.new()
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var replies: Array[Dictionary] = []
	var notices: Array[Dictionary] = []
	var legacy_activity: Dictionary = {}
	var anchor: Node3D
	func _ready() -> void: set_process(false); set_physics_process(false)
	func _sync_character_profile() -> bool: return true
	func _ai_activity(room: String) -> Dictionary:
		return legacy_activity if not legacy_activity.is_empty() else super._ai_activity(room)
	func _context_question_status(peer: int,room: String,_actor: String,message: String,_context: Dictionary = {},_dialogue: bool = false) -> void:
		notices.append({"peer":peer,"room":room,"message":message})
	func _answer_question(peer: int,room: String,_id: String,_class_id: String,_question: String,_pos: Vector3,context: Dictionary = {},timing: Dictionary = {}) -> void:
		replies.append({"peer":peer,"room":room,"owner":int(timing.owner),"epoch":character_epoch,"context":context.duplicate(true),"input":"typed"})
	func _transcribe_question(peer: int,room: String,_id: String,_class_id: String,_wav: PackedByteArray,_pos: Vector3,context: Dictionary = {},timing: Dictionary = {}) -> void:
		replies.append({"peer":peer,"room":room,"owner":int(timing.owner),"epoch":character_epoch,"context":context.duplicate(true),"input":"microphone"})
	func _voice_model(_target: Dictionary) -> Node3D: return anchor
	func voice_candidates(_peer: int) -> Array:
		var activity := _ai_activity(ROOM)
		return [{"id":str(activity.teacher),"room":ROOM,"class_id":str(activity.id),"student":""}]
	func voice_target_valid(peer: int,target: Dictionary) -> bool:
		return game.session.roster.has(peer) and game.lecture_classes._inside(peer,str(target.get("room",""))) and _matches_selected_target(_ai_activity(str(target.get("room",""))),str(target.get("id","")),str(target.get("class_id","")))
	func attend_voice_target(_peer: int,_target: Dictionary) -> void: pass
	func _manual_target_current(peer: int,room: String,class_id: String,_student: String,actor: String) -> bool:
		return game.lecture_classes._inside(peer,room) and _matches_selected_target(_ai_activity(room),actor,class_id)
	func _office_question_in_range(_peer: int,_room: String,_context: Dictionary = {}) -> bool: return true
class Router extends "res://scripts/campus/voice/npc_voice_router.gd":
	var stages: Array[Dictionary] = []
	func _permitted() -> bool: return false
	func _submission_permitted() -> bool: return false
	func _ptt_pressed() -> bool: return false
	func _receive_stage(token: String,stage: String,message: String) -> void:
		stages.append({"token":token,"stage":stage,"message":message})
	func report_stage(peer: int,context: Dictionary,stage: String,message: String = "") -> void:
		stages.append({"peer":peer,"token":str(context.get("token","")),"stage":stage,"message":message})
		super.report_stage(peer,context,stage,message)

var game: Game
var faculty: Faculty
var speech: Node
var router: Router
var anchor: Node3D
var audio := AudioStreamWAV.new()
var wav := PackedByteArray()
var checks := 0
var failures: Array[String] = []
var serial := 100
var completed_replies := 0

func _initialize() -> void: call_deferred("run")
func check(condition: bool,label: String) -> void:
	checks += 1
	if not condition: failures.append(label); push_error("LECTURE_QUESTION_BUDGET: " + label)

func state_for(formal: bool = false) -> Dictionary:
	speech.clear_session(); faculty.questions.clear(); faculty.ai_busy.clear(); faculty.question_channels.clear(); faculty.question_owners.clear()
	faculty.replies.clear(); faculty.notices.clear(); faculty.legacy_activity.clear(); faculty.manual_conversations.clear(); faculty.manual_requests.clear()
	router.remote_turns.clear(); router.submitted.clear(); router.transfers.clear(); router.last_requests.clear(); router.accepted_tokens.clear(); router.stages.clear()
	game.lecture_classes.classes.clear(); game.lecture_classes.outside.clear(); game.school.activity.clear(); game.school.phase = "freeplay"
	var presentation := {"dynamic_curriculum":true,"stages":[{"title":"Ohm's law","steps":["V = IR"]}]}
	var state := {"id":"budget-class","phase":"lesson","kind":"lecture","ordinary_lecture":true,"teacher":"mr_stone","course_id":"ETY155","room":{"id":ROOM},"teaching":presentation,"lecture_segment":0,"lecture_action_serial":0,"lecture_metrics":{"delivered_actions":0},"lecture_taught_facts":{},"_lecture_generation":0}
	game.school.assessment_id = str(state.id); game.school.presentation = presentation
	if formal: game.school.activity = state; game.school.phase = "lesson"
	else: game.lecture_classes.classes[ROOM] = state
	return state

func target() -> Dictionary: return faculty.voice_candidates(2)[0]
func ask(peer: int,label: String = "A relevant question?") -> void:
	var current := target()
	faculty._queue_question(peer,ROOM,label,str(current.id),str(current.class_id))

func finish_reply() -> void:
	if faculty.replies.is_empty(): return
	var reply: Dictionary = faculty.replies.pop_front()
	check(faculty._release_question(int(reply.peer),int(reply.epoch),int(reply.owner)),"Accepted reply lost its original owner.")
	faculty.resume_voice_channel(str(reply.room),str(reply.room)); completed_replies += 1
	faculty._next_question()

func start_action(state: Dictionary) -> AudioStreamPlayer3D:
	serial += 10
	var action := {"type":"explain","executor":"explain","fact":"V = IR. With 12 V across 6 ohms, I is 2 A.","offset":0,"count":1,"curriculum_fact":true,"expected_fact_id":"ohm-fact","delivery_validated":true,"covered_fact_ids":["ohm-fact"]}
	state.lecture_delivery_pending = {"serial":serial,"segment":0,"key":"budget-action","cancel_revision":speech.cancellation_revision(ROOM),"line":action.fact,"action":action}
	check(speech.accept(ROOM,"Teacher",serial,str(action.fact),1,anchor,audio),"Initial teaching audio was not accepted.")
	return speech.active[ROOM].player

func queue_and_resume(formal: bool) -> void:
	var state := state_for(formal)
	var original := start_action(state)
	var pending: Dictionary = state.lecture_delivery_pending.duplicate(true)
	ask(2); ask(3)
	check(faculty.replies.size() == 1 and faculty.questions.size() == 1,"Two simultaneous students did not receive one active and one waiting turn.")
	check(faculty.lesson_question_active(ROOM),"An accepted teacher question did not hold teaching.")
	speech.pause_for_interruption(ROOM)
	finish_reply(); ask(2,"First student's follow-up?"); ask(3,"Second student's follow-up?")
	check(int(state._lecture_question_budget.total) == 4,"Two students did not retain one follow-up each.")
	check(state._lecture_question_budget.students == {"alice":2,"bob":2},"The action allowance did not follow authentic student identities.")
	var accepted := faculty.questions.size() + faculty.replies.size()
	for index in 100:
		ask(2 + index % 3,"Repeated question %d?" % index)
		check(faculty.questions.size() + faculty.replies.size() == accepted,"A replenished queue admitted an unbounded interruption.")
		if index < 3:
			finish_reply(); accepted -= 1
	check(faculty.questions.is_empty() and faculty.ai_busy.is_empty() and faculty.question_owners.is_empty(),"The finite accepted queue did not drain.")
	check(not faculty.lesson_question_active(ROOM),"Denied replenishment kept teaching paused after accepted replies drained.")
	check(speech.active.has(ROOM) and speech.active[ROOM].player == original and not speech.has_suspended(ROOM),"The original teaching clip did not resume.")
	check(state.lecture_delivery_pending == pending and state.lecture_taught_facts.is_empty() and state.lecture_action_serial == 0,"Admission or rejected input skipped unfinished teaching.")
	check(faculty.notices.any(func(item): return "ask again when it finishes" in str(item.message)),"Deferred input did not explain when to ask again.")
	state._lecture_generation += 1; state.lecture_retry_action = {"segment":0}
	ask(2)
	check(faculty.questions.is_empty() and faculty.replies.is_empty(),"Retry/unattended generation change reopened an unfinished action's allowance.")
	speech._finished(ROOM,serial)
	check(faculty.lecture_segment_idle(ROOM,state),"Completed resumed presentation did not finish.")
	check(int(state.lecture_metrics.delivered_actions) == 1 and state.lecture_taught_facts.has("ohm-fact"),"Only actually completed teaching may renew the interruption allowance.")
	ask(2); ask(3)
	check(int(state._lecture_question_budget.total) == 2 and faculty.replies.size() == 1 and faculty.questions.size() == 1,"The next taught action did not restore both students' opportunities.")
	while not faculty.replies.is_empty(): finish_reply()
	check(not Runtime.public_activity(state).has("_lecture_question_budget"),"Private admission bookkeeping leaked into public activity.")

func begin_voice(peer: int,token: String) -> bool:
	router.last_requests[peer] = -1000
	return router._begin_host(peer,token,target())

func natural_onsets() -> void:
	var state := state_for()
	var original := start_action(state)
	check(begin_voice(2,"voice-a"),"First current voice turn was rejected before admission.")
	router._interrupt_host(2,"voice-a")
	check(int(state._lecture_question_budget.total) == 1 and speech.has_suspended(ROOM),"Natural onset did not reserve one interruption before pausing.")
	for repeat in 12: router._interrupt_host(2,"voice-a")
	check(int(state._lecture_question_budget.total) == 1 and speech.suspended[ROOM].size() == 1,"Repeated onset spent or paused the same voice turn twice.")
	router._deliver(2,"voice-a",wav)
	check(int(state._lecture_question_budget.total) == 1 and faculty.replies.size() == 1 and faculty.replies[0].input == "microphone","Voice onset and delivered recording were double charged or misrouted.")
	finish_reply()
	check(speech.active[ROOM].player == original,"Natural reply completion restarted the original narration.")
	check(begin_voice(2,"voice-b"),"A voice follow-up was rejected.")
	router._interrupt_host(2,"voice-b"); router._cancel_host(2,"voice-b")
	check(int(state._lecture_question_budget.total) == 2 and not speech.has_suspended(ROOM),"Cancelled onset did not consume its bounded opportunity and resume.")
	check(begin_voice(2,"voice-c"),"The existing recorder start policy unexpectedly changed.")
	router._interrupt_host(2,"voice-c"); router._deliver(2,"voice-c",wav)
	check(not speech.has_suspended(ROOM) and faculty.replies.is_empty() and faculty.questions.is_empty() and faculty.ai_busy.is_empty(),"A deferred voice turn left a suspension or question owner.")
	check(router.stages.any(func(item): return item.stage == "response_failed" and item.token == "voice-c" and "ask again" in item.message),"Natural voice deferral did not use the existing terminal status.")
	for token in ["other-a","other-b"]:
		check(begin_voice(3,token),"One student's allowance prevented another from speaking.")
		router._interrupt_host(3,token); router._cancel_host(3,token)
	check(int(state._lecture_question_budget.total) == 4,"Cancelled/onset-only turns bypassed the total action limit.")
	check(begin_voice(4,"total-limit"),"A third participant could not begin a valid recording.")
	router._interrupt_host(4,"total-limit")
	check(not speech.has_suspended(ROOM) and faculty.ai_busy.is_empty(),"The total admission limit allowed another onset to pause narration.")
	var old_target := target()
	state.id = "replacement-class"
	faculty._queue_question(2,ROOM,"Stale typed request",str(old_target.id),str(old_target.class_id))
	router._interrupt_host(4,"total-limit")
	check(faculty.replies.is_empty() and not speech.has_suspended(ROOM) and int(state._lecture_question_budget.total) == 4,"Stale class requests mutated or paused the replacement class.")
	ask(2)
	check(int(state._lecture_question_budget.total) == 1 and faculty.replies.size() == 1,"A new class retained the former class's exhausted allowance.")
	finish_reply()
	state = state_for()
	# Audio can finish just before the host processes its delivery receipt.
	# An admitted onset in that gap owns the lesson even without a clip to
	# suspend; neither recording nor answering may credit the pending action.
	start_action(state); speech._finished(ROOM,serial)
	var pending: Dictionary = state.lecture_delivery_pending.duplicate(true)
	check(begin_voice(2,"between-presentations"),"A voice turn between presentations was rejected.")
	router._interrupt_host(2,"between-presentations")
	check(int(state._lecture_question_budget.total) == 1 and not speech.has_suspended(ROOM),"An onset without active speech created a suspension.")
	check(not faculty.lecture_segment_idle(ROOM,state) and state.lecture_delivery_pending == pending and int(state.lecture_metrics.delivered_actions) == 0 and state.lecture_taught_facts.is_empty(),"An admitted recording released or credited the exact pending delivery receipt.")
	router._deliver(2,"between-presentations",wav)
	check(int(state._lecture_question_budget.total) == 1 and faculty.replies.size() == 1,"Submitting one admitted recording spent another interruption opportunity.")
	check(not faculty.lecture_segment_idle(ROOM,state) and state.lecture_delivery_pending == pending and int(state.lecture_metrics.delivered_actions) == 0 and state.lecture_taught_facts.is_empty(),"Answering the admitted recording released or credited its pending teaching receipt.")
	finish_reply()
	check(faculty.lecture_segment_idle(ROOM,state) and int(state.lecture_metrics.delivered_actions) == 1 and state.lecture_taught_facts.has("ohm-fact") and not state.has("lecture_delivery_pending"),"Releasing the accepted reply did not complete exactly the already-presented action.")
	check(faculty.lecture_segment_idle(ROOM,state) and int(state.lecture_metrics.delivered_actions) == 1,"A repeated idle check credited the same completed action again.")

func admission_accounting_idempotency() -> void:
	# Exercise only the admission accounting boundary, independently of the
	# scheduler's recording/reply hold above. This production metric entry
	# point models a changed authoritative completion count; it does not claim
	# that the scheduler may deliver teaching over an admitted recording.
	var state := state_for()
	check(begin_voice(2,"accounting-boundary"),"A recording for the admission accounting boundary was rejected.")
	router._interrupt_host(2,"accounting-boundary")
	check(int(state._lecture_question_budget.total) == 1,"The accounting fixture did not reserve exactly one onset.")
	Runtime.delivered(state,Time.get_ticks_msec())
	router._deliver(2,"accounting-boundary",wav)
	check(int(state._lecture_question_budget.completed) == 1 and int(state._lecture_question_budget.total) == 0 and faculty.replies.size() == 1,"One recording was charged again across the completed-action accounting boundary.")
	check(faculty._lecture_question_admission(2,ROOM,{"token":"accounting-boundary"}) == "duplicate" and int(state._lecture_question_budget.total) == 0 and faculty.replies.size() == 1,"Repeated submission reopened a carried recording's admission charge.")
	finish_reply()

func manual_session(peer: int,nonce: String) -> void:
	var current := target()
	faculty.manual_conversations[peer] = {"token":nonce,"identity":str(game.school.identities[peer]),"room":ROOM,"class_id":str(current.class_id),"student":"","actor":str(current.id),"last_turn":0,"last_activity_ms":Time.get_ticks_msec(),"stamp":faculty.voice_context_stamp(peer,ROOM)}

func simultaneous_recording() -> void:
	for expiry in [false,true]:
		var state := state_for()
		var original := start_action(state)
		for peer in [2,2,3]: ask(peer); finish_reply()
		check(begin_voice(4,"accepted-recording"),"Could not start the final admitted recording.")
		router._interrupt_host(4,"accepted-recording")
		check(int(state._lecture_question_budget.total) == 4 and speech.has_suspended(ROOM),"The final accepted onset did not hold the original action.")
		check(begin_voice(2,"rejected-recording"),"Could not start the deferred microphone fixture.")
		router._interrupt_host(2,"rejected-recording")
		check(speech.has_suspended(ROOM) and not speech.active.has(ROOM),"A rejected onset resumed another accepted student's active recording.")
		if expiry:
			router.remote_turns[4].last_stage_ms = Time.get_ticks_msec() - 185001
			router._process(.21)
		else: router._cancel_host(4,"accepted-recording")
		check(not router.remote_turns.has(4) and not speech.has_suspended(ROOM) and speech.active[ROOM].player == original,"The accepted recording's cancellation/production expiry did not release the original action.")
		check(not faculty.lesson_question_active(ROOM) and faculty.ai_busy.is_empty(),"A stale onset reservation kept the lesson paused.")
	for expiry in [false,true]:
		var state := state_for()
		var original := start_action(state)
		check(begin_voice(2,"accepted-a") and begin_voice(3,"accepted-b"),"Two current students could not start simultaneous recordings.")
		router._interrupt_host(2,"accepted-a"); router._interrupt_host(3,"accepted-b")
		check(int(state._lecture_question_budget.total) == 2 and speech.has_suspended(ROOM),"Simultaneous accepted recordings lost their shared suspension.")
		if expiry:
			router.remote_turns[2].last_stage_ms = Time.get_ticks_msec() - 185001
			router._process(.21)
		else: router._cancel_host(2,"accepted-a")
		check(not router.remote_turns.has(2) and router.remote_turns.has(3) and speech.has_suspended(ROOM) and not speech.active.has(ROOM),"One accepted recording's cancellation/expiry resumed over the other accepted recording.")
		router._cancel_host(3,"accepted-b")
		check(not speech.has_suspended(ROOM) and speech.active[ROOM].player == original and not faculty.lesson_question_active(ROOM),"The final accepted recording did not release the shared suspension.")
	var state := state_for()
	var original := start_action(state)
	ask(2)
	check(begin_voice(3,"recording-during-reply"),"A second student's recording could not start during an accepted reply.")
	router._interrupt_host(3,"recording-during-reply"); finish_reply()
	check(speech.has_suspended(ROOM) and not speech.active.has(ROOM),"Finishing an accepted reply resumed over another admitted recording.")
	router._cancel_host(3,"recording-during-reply")
	check(not speech.has_suspended(ROOM) and speech.active[ROOM].player == original,"The last recording did not resume after the other reply had finished.")

func manual_and_exclusions() -> void:
	var state := state_for()
	manual_session(2,"shared-conversation")
	check(faculty._manual_question_request(2,"shared-conversation",1,"shared-conversation:1","Typed first turn?"),"A valid manual typed turn was rejected.")
	check(faculty._manual_question_request(2,"shared-conversation",2,"shared-conversation:2",wav),"A valid manual recorded follow-up was rejected.")
	check(int(state._lecture_question_budget.total) == 2 and state._lecture_question_budget.turns.size() == 2,"Manual conversation token reuse bypassed unique request admission.")
	check(not faculty._manual_question_request(2,"shared-conversation",2,"shared-conversation:2",wav),"Replayed manual turn entered the queue again.")
	check(faculty.replies[0].context.request_id == "shared-conversation:1" and faculty.replies[0].input == "typed","Manual typed request identity changed.")
	finish_reply()
	check(faculty.replies[0].context.request_id == "shared-conversation:2" and faculty.replies[0].input == "microphone","Manual microphone request identity or routing changed.")
	finish_reply()
	faculty._manual_question_request(2,"shared-conversation",3,"shared-conversation:3","Third turn?")
	check(faculty.replies.is_empty() and faculty.questions.is_empty() and int(state._lecture_question_budget.total) == 2,"A new manual request bypassed per-student admission.")
	for mode in ["office_hours","assessment","lab","native_lecture"]:
		state = state_for()
		if mode in ["office_hours","assessment"]: state.phase = mode
		elif mode == "lab": state.kind = "lab"
		else: state.ordinary_lecture = false
		manual_session(2,"legacy-" + mode)
		var before := completed_replies
		for turn in range(1,7):
			var nonce: String = "legacy-" + str(mode)
			check(faculty._manual_question_request(2,nonce,turn,nonce + ":" + str(turn),"Existing conversation turn?"),"Existing nonlecture manual input was rejected: " + mode)
			finish_reply()
		check(completed_replies - before == 6 and not state.has("_lecture_question_budget"),"Ordinary-lecture budget changed " + mode + " conversations.")
		check(not faculty.lecture_voice_requires_host(target()),"Nonlecture natural onset lost its existing local-pause policy: " + mode)
	state_for()
	var classmate := target(); classmate.student = "npc-fixture"
	check(not faculty.lecture_voice_requires_host(classmate),"General classmate conversation entered the teacher admission policy.")
	check(speech.accept("classmate:npc-fixture","Student",serial+1,"Hello.",1,anchor,audio),"Classmate speech fixture failed.")
	faculty.pause_voice_target(classmate,2,{})
	check(speech.has_suspended("classmate:npc-fixture"),"Classmate natural pause behavior changed.")

func guest_projection_policy() -> void:
	# A disconnected ENet client supplies the real guest role. No server, Main,
	# transport exchange or hardware audio is used by these projection checks.
	var state := state_for(true)
	state.lecture_curriculum = "trusted_local"; state.ai_teaching = false
	game.school.presentation = {"current_only":true,"stages":[{"title":"Current public step"}]}
	var current := target()
	start_action(state); speech.pause_for_interruption(ROOM)
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_client("127.0.0.1",65534) == OK,"Could not create the guest role fixture.")
	get_multiplayer().multiplayer_peer = peer
	check(not faculty.multiplayer.is_server(),"Guest policy was accidentally tested as the host.")
	check(faculty.lecture_voice_requires_host(current),"An offline formal guest could optimistically pause before host admission.")
	faculty.resume_voice_target(current,2,{"token":"local-cancel"})
	check(speech.has_suspended(ROOM),"Guest cancellation resumed the shared lecture before host authorization.")
	state.ordinary_lecture = false
	check(not faculty.lecture_voice_requires_host(current),"The guest rule included native formal exams.")
	faculty.resume_voice_target(current,2,{"token":"local-cancel"})
	check(not speech.has_suspended(ROOM),"Nonlecture guest cancellation lost immediate local resume.")
	game.school.phase = "freeplay"
	game.lecture_classes.public_classes[ROOM] = {"id":"budget-class","teacher":"mr_stone","phase":"lesson","coverage_driven":true}
	check(faculty.lecture_voice_requires_host(current),"Room guests did not use the existing coverage-driven projection.")
	game.lecture_classes.public_classes[ROOM].coverage_driven = false
	check(not faculty.lecture_voice_requires_host(current),"Noncoverage room conversations lost immediate guest pause.")
	peer.close(); get_multiplayer().multiplayer_peer = OfflineMultiplayerPeer.new(); game.lecture_classes.public_classes.clear()

func run() -> void:
	game = Game.new()
	for node in [game.session,game.school,game.lecture_classes,game.host_openai,game.player]: game.add_child(node)
	faculty = Faculty.new(); faculty.game = game; game.add_child(faculty); root.add_child(game)
	anchor = Node3D.new(); root.add_child(anchor); faculty.anchor = anchor
	speech = Speech.new(); root.add_child(speech); speech.set_process(false); faculty.speech_player = speech
	router = Router.new(); root.add_child(router); router.set_process(false); router.game = game; router.faculty = faculty; faculty.natural_voice = router
	var microphone := Microphone.new(); game.add_child(microphone); router.microphone = microphone
	audio.format = AudioStreamWAV.FORMAT_16_BITS; audio.mix_rate = 16000
	var pcm := PackedByteArray(); pcm.resize(320000); audio.data = pcm; wav = TeacherAI.wav_16k(pcm.slice(0,6400))
	queue_and_resume(false); queue_and_resume(true); natural_onsets(); admission_accounting_idempotency(); simultaneous_recording(); manual_and_exclusions(); guest_projection_policy()
	# Reproduce the native PREDELETE / tree-exit ordering with a live microphone.
	router.segmenter.Release(); router.segmenter=null
	router.clear_session(); router.clear_session()
	speech.clear_session(); router.queue_free(); speech.queue_free(); anchor.queue_free(); game.queue_free(); await process_frame
	print("LECTURE_QUESTION_BUDGET %s (%d checks; formal/room, two identities, onset/delivery, manual routing, finite drain and exact action resumption)" % ["PASS" if failures.is_empty() else "FAIL",checks])
	quit(0 if failures.is_empty() else 1)
