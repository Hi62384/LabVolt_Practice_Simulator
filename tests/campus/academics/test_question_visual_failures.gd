extends SceneTree
## Deterministic provider replies through real CharacterInteraction, Faculty and
## Visuals validation/application. Captured speech proves delivery decisions,
## not live AI quality, physical rendering, PCM playback or network transport.
const Mind = preload("res://scripts/campus/academics/character_mind.gd")
const Brain = preload("res://scripts/campus/academics/teacher_brain.gd")
const Profiles = preload("res://scripts/campus/academics/class_character_profile.gd")
const Visuals = preload("res://scripts/campus/academics/classroom_visuals.gd")
const Slide = preload("res://scripts/campus/academics/educational_slide.gd")
const Fixtures = preload("res://tests/campus/academics/generated_presentation_fixtures.gd")
const ROOM = "elm253_lecture"
const CLAIM = "The requested diagram is now visible on the board."

class Provider extends Node:
	var replies: Array = []
	var calls: Array = []
	func ready_for_class() -> bool:return true
	func respond_character(instructions: String, context: Dictionary, question: String, visual := false) -> Dictionary:
		calls.append({"visual":visual,"question":question,"instructions":instructions,"context":context.duplicate(true)})
		var next: Variant = replies[0] if replies.size() == 1 else replies.pop_front()
		if next is String:return {"ok":true,"text":next}
		var response: Dictionary = next.duplicate(true)
		response.interpretation = {"event":"help","tone":"neutral","severity":0.,"meaning":"Requests a visual explanation.","domain":"conversation","difficulty":0.,"assessment_request":"social","requested_action":"","memories":[]}
		response.delivery = {"knowledge_mode":str(context.get("knowledge_restrictions",{}).get("mode","personal_conversation"))}
		return {"ok":true,"text":JSON.stringify(response)}

class Interaction extends "res://scripts/campus/academics/character_interaction.gd":
	var records: Array = []
	var results: Array = []
	func generate(client: Node, prepared: Dictionary) -> Dictionary:
		var result: Dictionary = await super.generate(client, prepared)
		results.append(result)
		return result
	func record(result: Dictionary, delivered := true) -> bool:
		records.append({"line":str(result.get("line","")),"source":str(result.get("source","")),"delivered":delivered,"event_id":result.get("event_id","")})
		return super.record(result, delivered)

class Classes extends Node:
	var classes: Dictionary = {}
	var classroom_events: Node
	func _now() -> float:return Time.get_unix_time_from_system()
	func _stage(_activity: Dictionary) -> Dictionary:return {"index":0,"title":"A moving diagram"}
	func _publish() -> void:pass
	func lecture_paused(_room: String) -> bool:return false

class School extends Node:
	var phase := "lesson"
	var activity: Dictionary = {}
	var local_identity := "visual-failure-student"
	var identities: Dictionary = {1:"visual-failure-student"}
	var presentation: Dictionary = {}
	func teaching_stage() -> Dictionary:return {"index":0,"title":"A moving diagram"}

class Registry extends RefCounted:
	func locate(_point: Vector3) -> String:return ROOM

class Campus extends Node:
	var registry := Registry.new()

class Preferences extends Node:
	var values: Dictionary = {"teacher_speech":false,"teacher_subtitles":true}

class Game extends Node3D:
	var lecture_classes := Classes.new()
	var school := School.new()
	var host_openai := Provider.new()
	var campus := Campus.new()
	var client_preferences := Preferences.new()
	var player := Node3D.new()
	var actor := Node3D.new()
	func _init() -> void:
		for child in [lecture_classes,school,host_openai,campus,client_preferences,player,actor]:add_child(child)

class CapturedSpeech extends Node:
	var accepted: Array = []
	func configure(_speech: bool, _captions: bool) -> void:pass
	func stream_for(_key: String) -> AudioStreamWAV:return null
	func accept(channel: String, teacher: String, serial: int, text: String, priority: int, _anchor: Node3D, _stream: AudioStream = null, _pitch := 1., options: Dictionary = {}) -> bool:
		accepted.append({"channel":channel,"teacher":teacher,"serial":serial,"text":text,"priority":priority,"options":options.duplicate(true)})
		return true

class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var owned: Dictionary = {}
	var spoken: Array = []
	var statuses: Array = []
	var events: Array = []
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _ai_activity(_room: String) -> Dictionary:return owned
	func _model_for_room(_room: String, _id: String) -> Node3D:return game.actor
	func _character_observations(_peer: int, _model: Node3D, _activity: Dictionary) -> Dictionary:return {"player_visible":false}
	func _character_context_current(_epoch: int, _activity: Dictionary) -> bool:return true
	func _voice_context_valid(_peer: int, _context: Dictionary) -> bool:return true
	func _attach_thinking(_extra: Dictionary, _target: Dictionary) -> void:pass
	func _enable_sentence_prefetch(_extra: Dictionary, _peer: int, _room: String) -> void:pass
	func _mark_character_response_ready(_result: Dictionary, _timing: Dictionary) -> void:pass
	func _report_voice_stage(_peer: int, _context: Dictionary, stage: String, message: String = "") -> void:statuses.append({"stage":stage,"message":message})
	func _context_question_status(_peer: int, _room: String, _actor: String, message: String, _context: Dictionary = {}, dialogue := false) -> void:statuses.append({"message":message,"dialogue":dialogue})
	func _record_campus_conversation(_kind: String, _data: Dictionary) -> void:pass
	func _publish_attention(_room: String, _id: String, _point: Vector3) -> void:pass
	func _publish_lecture_display(_room: String, _state: Dictionary) -> void:pass
	func _debug_event(_room: String, kind: String, data: Dictionary) -> void:events.append({"kind":kind,"data":data.duplicate(true)})
	func _set_attention(_room: String, _id: String, _point: Vector3) -> void:pass
	func _uses_class_voice() -> bool:return false
	func _character_gesture(key: String, _model: Node3D, _mood: String, _raised: bool, _gesture := "", _point := Vector3.INF) -> void:reaction_pose[key] = {}
	func present_class_reaction(_room: String, _id: String, text: String, priority: int = 1, _event_id: String = "", _timing: Dictionary = {}, _peer: int = 0, _voice_context: Dictionary = {}) -> void:spoken.append({"text":text,"priority":priority})

var checks := 0
var failures: Array[String] = []
var observations: Array = []

func _initialize() -> void:run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:failures.append(message);printerr("QUESTION VISUAL FAILURE: " + message)

func make_pipeline() -> Interaction:
	var mind := Mind.new()
	var brain := Brain.new()
	brain.bind_mind(mind)
	var pipeline := Interaction.new()
	pipeline.bind(mind,brain)
	return pipeline

func generate_case(provider: Provider, replies: Array, identity: String) -> Dictionary:
	provider.replies = replies.duplicate(true)
	provider.calls.clear()
	var pipeline := make_pipeline()
	var prepared: Dictionary = await pipeline.prepare(provider, Profiles.teacher("mr_bro"), identity, {"phase":"lesson","course":"ELM253","title":"A moving diagram"}, "Show me a diagram of the example.", {"wants_visual":true})
	var result: Dictionary = await pipeline.generate(provider,prepared)
	observations.append({"case":identity,"provider_calls":provider.calls.size(),"source":result.get("source",""),"visual_status":result.get("visual_status",""),"visual_error":result.get("visual_error","")})
	return result

func run() -> void:
	create_timer(25.).timeout.connect(func():printerr("QUESTION_VISUAL_FAILURES timeout");quit(1))
	var provider := Provider.new()
	root.add_child(provider)
	var bad := {"speech":CLAIM,"action":{"op":"present","slide":{}}}
	check(Visuals.decode(JSON.stringify(bad)).is_empty(),"The compatibility decoder rejects an invalid present slide.")
	var rejected: Dictionary = Visuals.decode_checked(JSON.stringify(bad))
	check(not rejected.get("ok",true) and not rejected.get("errors",[]).is_empty(),"The checked decoder exposes the actual present validation failure.")
	var invalid: Dictionary = await generate_case(provider,[bad],"malformed-present")
	check(not str(invalid.get("visual_error","")).is_empty(),"Malformed present must remain an explicit visual error after usable speech is parsed.")
	check(invalid.get("plan",{}).is_empty(),"Rejected visual data cannot be dispatched.")
	check(provider.calls.size() == 2,"A visual failure gets exactly one bounded repair, not a silent drop or unbounded retries.")
	check(provider.calls.all(func(call):return call.visual),"Both the original response and its repair retain the visual contract.")
	var missing: Dictionary = await generate_case(provider,[{"speech":CLAIM}],"missing-action")
	check(not str(missing.get("visual_error","")).is_empty() and provider.calls.size() == 2,"Missing visual action envelopes repair once and then report failure.")
	var truncated: Dictionary = await generate_case(provider,['{"speech":' + JSON.stringify(CLAIM) + ',"action":{"op":"present","slide":'],"truncated-visual")
	check(not str(truncated.get("visual_error","")).is_empty() and provider.calls.size() == 2,"A recoverable speech prefix cannot conceal a truncated visual envelope.")
	var dropped: Dictionary = await generate_case(provider,[bad,{"speech":"The requested explanation is complete.","action":null}],"repair-drops-visual")
	check(not str(dropped.get("visual_error","")).is_empty() and provider.calls.size() == 2,"Repair cannot relabel the rejected requested demonstration as an optional null action.")
	check(dropped.source == "visual_unavailable" and dropped.turn.details.get("speech","") == dropped.line,"An exhausted visual repair has a machine-readable source and truthful delivered dialogue details.")
	var optional: Dictionary = await generate_case(provider,[{"speech":"I can explain this briefly without a new diagram.","action":null}],"optional-null")
	check(optional.source == "ai" and str(optional.get("visual_error","")).is_empty() and provider.calls.size() == 1,"An explicit optional null action remains a valid one-call answer.")
	var example: Dictionary = Fixtures.algebra().item
	var valid := {"speech":example.narration,"action":{"op":"present","slide":example.slide}}
	check(not Visuals.decode(JSON.stringify(valid)).is_empty(),"The repair fixture passes the actual generated-slide decoder.")
	var repaired: Dictionary = await generate_case(provider,[bad,valid],"successful-repair")
	check(str(repaired.get("visual_error","")).is_empty() and repaired.get("plan",{}).get("action",{}).get("op","") == "present","One corrected response produces the validated presentation.")
	check(repaired.get("line","") == example.narration and provider.calls.size() == 2,"Repair commits its coordinated narration, never the rejected original speech.")
	var static_scene := {"version":1,"title":"Legacy text fixture","duration":3.,"objects":[{"id":"caption","type":"text","text":"This legacy caption has no coordinated demonstration.","x":100.,"y":210.,"width":760.,"font":28.,"color":"#e2edf4"}]}
	for legacy_scene in [static_scene,example.slide.elements[0].scene]:
		var legacy := {"speech":CLAIM,"action":{"op":"create","scene":legacy_scene}}
		var kind := "text" if legacy_scene == static_scene else "moving"
		check(not Visuals.decode(JSON.stringify(legacy)).is_empty(),"The " + kind + " create fixture is structurally valid for explicit legacy controls.")
		var blocked: Dictionary = Visuals.decode_checked(JSON.stringify(legacy))
		check(not blocked.get("ok",true) and not blocked.get("errors",[]).is_empty(),"A new " + kind + " question explanation cannot bypass the coordinated present contract through create.")
		var migrated: Dictionary = await generate_case(provider,[legacy,valid],"create-" + kind + "-repair")
		check(migrated.get("plan",{}).get("action",{}).get("op","") == "present" and migrated.line == example.narration and provider.calls.size() == 2,"A legacy " + kind + " proposal repairs once into a validated narration-linked presentation.")
	provider.queue_free()
	await faculty_failures()
	await guest_metadata()
	var output := OS.get_environment("LABVOLT_QUESTION_FAILURE_TRACE")
	if not output.is_empty():
		var file := FileAccess.open(output,FileAccess.WRITE)
		if file != null:file.store_string(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"evidence":"Controlled provider and real production decision paths; no live AI, audio timing, rendering or transport claim.","cases":observations},"\t"));file.close()
	print("QUESTION_VISUAL_FAILURES ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," malformed/repaired visuals, apply failure, delivered history and guest metadata")
	quit(0 if failures.is_empty() else 1)

func faculty_failures() -> void:
	for action in [{"op":"present","slide":{}},{"op":"update","id":"absent_object","set":{"x":330.}}]:
		var game := Game.new()
		root.add_child(game)
		var faculty := Faculty.new()
		faculty.game = game
		game.add_child(faculty)
		var pipeline := make_pipeline()
		faculty.character_interaction = pipeline
		var state := {"id":"failure-class","teacher":"mr_bro","room":{"id":ROOM},"phase":"lesson","kind":"lecture","course":"ELM253","lecture_segment":0,"_lecture_generation":1,"presentation_session_id":"failure-session","teaching":{}}
		var fixture: Dictionary = Fixtures.algebra()
		var original := Slide.build(fixture.stage,fixture.item)
		original.id = "retained-original";original.segment = 0
		check(original.get("ok",false) and Visuals.prepare_presentation(state,original,game.lecture_classes._now()),"The interrupted original is a valid production presentation.")
		var before: Dictionary = Visuals.presentation_checkpoint(state)
		faculty.owned = state
		game.lecture_classes.classes[ROOM] = state
		game.host_openai.replies = [{"speech":CLAIM,"action":action}]
		await faculty._answer_question_inner(1,ROOM,"mr_bro",state.id,"Show me the updated example.",Vector3.ZERO)
		var tag := str(action.op)
		check(not faculty.spoken.is_empty(),tag + ": the rejected visual produces an explicit spoken recovery, not a silent omission.")
		var said := str(faculty.spoken.back().text) if not faculty.spoken.is_empty() else ""
		check(not said.is_empty() and said != CLAIM and ("couldn" in said.to_lower() or "unavailable" in said.to_lower() or "try" in said.to_lower() or "failed" in said.to_lower()),tag + ": the student hears a clear failure rather than an unsupported success claim.")
		check(pipeline.records.size() == 1,tag + ": exactly one final delivery decision is recorded.")
		if not pipeline.records.is_empty():
			check(pipeline.records[0].line == said and pipeline.records[0].delivered,tag + ": history receives the actual substituted recovery before recording.")
		var recalled: Array = pipeline.brain.recall("mr_bro","visual-failure-student")
		check(not JSON.stringify(recalled).contains(CLAIM),tag + ": unspoken visual-success claims never enter durable conversation history.")
		var after: Dictionary = Visuals.presentation_checkpoint(state)
		check(before.slide == after.slide and before.animations == after.animations,tag + ": invalid proposals leave the original slide, measured state and animation positions intact.")
		check(not state.has("question_visual_transaction"),tag + ": a rejected proposal cannot strand the lecture in a visual transaction.")
		observations.append({"case":"faculty-"+tag,"provider_calls":game.host_openai.calls.size(),"spoken":faculty.spoken,"recorded":pipeline.records,"statuses":faculty.statuses})
		game.queue_free()
		await process_frame

func guest_metadata() -> void:
	var game := Game.new()
	root.add_child(game)
	game.school.phase = "freeplay"
	var faculty := Faculty.new()
	faculty.game = game
	game.add_child(faculty)
	faculty.owned = {"id":"guest-public-class","teacher":"mr_bro","phase":"lesson","kind":"lecture"}
	var capture := CapturedSpeech.new()
	game.add_child(capture)
	faculty.speech_player = capture
	check(faculty._lecture_host_state(ROOM).is_empty(),"Guest-shaped public classroom data has no private host transaction.")
	var text := "Look at the first state. This sentence belongs to the same beat. Now compare the second state."
	var metadata := {"presentation_parts":["Look at the first state. This sentence belongs to the same beat.","Now compare the second state."],"part_pause_ms":[1500,0]}
	for provider in [true,false]:
		faculty._show_reaction(ROOM,"mr_bro",text,Vector3.ZERO,11 if provider else 12,3,provider,"steady",false,"",Vector3.INF,{},metadata)
		check(capture.accepted.size() == (1 if provider else 2),"Priority-3 guest-shaped reaction reaches the speech queue.")
		if capture.accepted.is_empty():continue
		var options: Dictionary = capture.accepted.back().options
		check(options.get("presentation_parts",[]) == metadata.presentation_parts,"Supplemental beat grouping survives without host-private transaction state, provider=" + str(provider))
		check(options.get("part_pause_ms",[]) == metadata.part_pause_ms,"Supplemental inspection pauses survive without host-private transaction state, provider=" + str(provider))
	observations.append({"case":"guest-shaped-priority-three","accepted":capture.accepted})
	game.queue_free()
	await process_frame
