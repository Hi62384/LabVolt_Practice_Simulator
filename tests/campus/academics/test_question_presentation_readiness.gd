extends SceneTree
## Real question generation/application and first-frame waiting control flow.
## The board receipt and provider are controlled fixtures; native draw receipt
## generation is verified separately by test_presentation_first_render.gd.
const Harness = preload("res://tests/campus/academics/test_question_visual_failures.gd")
const Fixtures = preload("res://tests/campus/academics/generated_presentation_fixtures.gd")
const Slide = preload("res://scripts/campus/academics/educational_slide.gd")
const Visuals = preload("res://scripts/campus/academics/classroom_visuals.gd")
const ROOM = "elm253_lecture"

class Front extends RefCounted:
	var in_game := true

class Registry extends Harness.Registry:
	func room_contains(_room: String, _point: Vector3) -> bool:return true

class Game extends Harness.Game:
	var front := Front.new()

class Board extends Node:
	var active := true
	var frame_ready := false
	var slide_state: Dictionary = {}
	func automatic_slide_ready(id: String) -> bool:return active and frame_ready and str(slide_state.get("id","")) == id

class Faculty extends Harness.Faculty:
	var board := Board.new()
	var lease := {"valid":true}
	var wait_timeout_ms := 2000
	var resumed := 0
	var queued_frames: Array = []
	func _ready() -> void:
		super._ready()
		add_child(board)
	func _lecture_stroke_board(_room: String) -> Node:return board
	func _character_context_current(_epoch: int, _activity: Dictionary) -> bool:return lease.valid
	func _set_hand_hold(_room: String, _held: bool) -> void:pass
	func _hand_hold_active(_room: String) -> bool:return false
	func resume_voice_channel(_channel: String, _room: String) -> void:resumed += 1
	func _publish_lecture_display(_room: String, state: Dictionary) -> void:
		var slide: Dictionary = state.get("lecture_presentation_slide",{})
		if str(board.slide_state.get("id","")) != str(slide.get("id","")):board.frame_ready = false
		board.slide_state = slide.duplicate(true)
	func _wait_question_presentation_ready(room: String, state: Dictionary, transaction: Dictionary, valid: Callable, _timeout_ms: int = 6000) -> String:
		# Accelerate only the deadline. All production ownership, readiness,
		# cancellation, failure, and restoration logic still executes unchanged.
		return await super._wait_question_presentation_ready(room,state,transaction,valid,wait_timeout_ms)
	func present_class_reaction(room: String, id: String, text: String, priority: int = 1, event_id: String = "", timing: Dictionary = {}, peer: int = 0, voice_context: Dictionary = {}) -> void:
		queued_frames.append(Engine.get_process_frames())
		super.present_class_reaction(room,id,text,priority,event_id,timing,peer,voice_context)

var checks := 0
var failures: Array[String] = []
var cases: Array = []

func _initialize() -> void:run.call_deferred()

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:failures.append(message);printerr("QUESTION READINESS FAILURE: " + message)

func setup() -> Dictionary:
	var game := Game.new()
	game.campus.registry = Registry.new()
	root.add_child(game)
	var faculty := Faculty.new()
	faculty.game = game
	game.add_child(faculty)
	var mind := Harness.Mind.new()
	var brain := Harness.Brain.new()
	brain.bind_mind(mind)
	var pipeline := Harness.Interaction.new()
	pipeline.bind(mind,brain)
	faculty.character_interaction = pipeline
	var state := {"id":"readiness-class","teacher":"mr_bro","room":{"id":ROOM},"phase":"lesson","kind":"lecture","course":"ELM253","lecture_segment":0,"_lecture_generation":1,"presentation_session_id":"readiness-session","teaching":{}}
	var fixture: Dictionary = Fixtures.algebra()
	var original := Slide.build(fixture.stage,fixture.item)
	original.id = "original-before-question";original.segment = 0
	check(original.get("ok",false) and Visuals.prepare_presentation(state,original,game.lecture_classes._now()),"The original presentation passes the production compiler.")
	state.presentation_playbacks.illustration.seek(1.25)
	state.lecture_board_note = {"id":"prior-annotation","objects":[],"duration":0.,"finish_at":game.lecture_classes._now()}
	faculty.owned = state
	game.lecture_classes.classes[ROOM] = state
	faculty._publish_lecture_display(ROOM,state)
	faculty.board.frame_ready = true
	var example: Dictionary = Fixtures.complex_plane().item
	game.host_openai.replies = [{"speech":example.narration,"action":{"op":"present","slide":example.slide}}]
	return {"game":game,"faculty":faculty,"state":state,"pipeline":pipeline,"original":Visuals.presentation_checkpoint(state),"narration":example.narration,"done":false}

func ask(context: Dictionary) -> void:
	await context.faculty._answer_question_inner(1,ROOM,"mr_bro",context.state.id,"Show me a new diagram for this example.",Vector3.ZERO)
	context.done = true

func wait_for(context: Dictionary, preparing: bool = false) -> bool:
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		if context.done:return not preparing
		if preparing and context.state.get("question_visual_transaction",{}).get("phase","") == "preparing":return true
		await process_frame
	return false

func restored(context: Dictionary) -> bool:
	var current := Visuals.presentation_checkpoint(context.state)
	var before: Dictionary = context.original.animations.duplicate(true)
	var after: Dictionary = current.animations.duplicate(true)
	# Restoring recompiles the retained document and deliberately invalidates
	# render/seek caches. Their revision counters are not educational state.
	for animations in [before,after]:
		for animation: Dictionary in animations.values():
			for revision in ["revision","scene_revision","seek_revision"]:animation.erase(revision)
	return current.slide == context.original.slide and before == after and context.state.get("lecture_board_note",{}).get("id","") == "prior-annotation"

func cleanup(context: Dictionary) -> void:
	context.game.queue_free()
	await process_frame

func run() -> void:
	create_timer(18.).timeout.connect(func():printerr("QUESTION_PRESENTATION_READINESS timeout");quit(1))
	var delayed := setup()
	ask(delayed)
	check(await wait_for(delayed,true),"The actual question handler publishes the valid supplement and enters preparing.")
	var transaction: Dictionary = delayed.state.get("question_visual_transaction",{})
	check(not transaction.is_empty() and not delayed.faculty._question_visual_visible(ROOM,delayed.state),"Matching slide identity is insufficient until the board issues its readiness receipt.")
	check(delayed.faculty.spoken.is_empty() and delayed.pipeline.records.is_empty(),"Neither supplemental speech nor delivered-history claims are queued before the first frame.")
	delayed.faculty._advance_question_visual(ROOM,delayed.state)
	check(transaction.get("phase","") == "preparing" and delayed.state.presentation_beats_seen.is_empty(),"A normal transaction poll cannot consume a preparing explanation or advance its visual beats.")
	var ready_frame := Engine.get_process_frames()
	delayed.faculty.board.frame_ready = true
	check(await wait_for(delayed),"The readiness receipt releases the actual answer coroutine.")
	check(delayed.faculty.spoken.size() == 1 and delayed.faculty.spoken[0].text == delayed.narration,"The validated coordinated narration starts only after readiness.")
	check(not delayed.faculty.queued_frames.is_empty() and delayed.faculty.queued_frames[0] <= ready_frame + 1,"There is no fixed observation delay after the first-frame receipt.")
	check(transaction.get("phase","") == "narrating" and transaction.has("first_draw_ready_ms"),"Ready status changes the transaction to narrating with an explicit timestamp.")
	cases.append({"name":"delayed-ready","spoken":delayed.faculty.spoken,"events":delayed.faculty.events})
	transaction.phase = "cancelled"
	delayed.faculty._finish_question_visual(ROOM,delayed.state,transaction,true)
	check(restored(delayed),"Cleaning up a verified supplement preserves the exact original checkpoint.")
	await cleanup(delayed)

	var cancelled := setup()
	ask(cancelled)
	check(await wait_for(cancelled,true),"Cancellation fixture reaches the real first-frame wait.")
	cancelled.faculty.lease.valid = false
	check(await wait_for(cancelled),"A lost question owner cancels the wait without waiting for its deadline.")
	check(cancelled.faculty.spoken.is_empty() and cancelled.pipeline.records.size() == 1 and not cancelled.pipeline.records[0].delivered,"Cancellation queues no supplemental speech or delivered-history claim.")
	check(not cancelled.state.has("question_visual_transaction") and restored(cancelled) and cancelled.faculty.resumed == 1,"Cancelling the current request restores the exact original once.")
	cases.append({"name":"cancelled-owner","events":cancelled.faculty.events,"records":cancelled.pipeline.records})
	await cleanup(cancelled)

	var unavailable := setup()
	unavailable.faculty.wait_timeout_ms = 35
	ask(unavailable)
	check(await wait_for(unavailable),"A board with no first-frame receipt reaches the bounded failure path.")
	check(unavailable.faculty.spoken.size() == 1 and unavailable.faculty.spoken[0].text != unavailable.narration and unavailable.pipeline.records[0].source == "visual_unavailable","A never-ready board delivers only the explicit failure response, never its unseen explanatory narration.")
	check(unavailable.pipeline.records[0].line == unavailable.faculty.spoken[0].text,"Readiness failure is substituted before durable history records delivery.")
	check(restored(unavailable) and not unavailable.state.has("question_visual_transaction") and unavailable.faculty.resumed == 1,"Readiness timeout restores the exact original lecture and releases its hold.")
	check(not unavailable.state.lecture_question_visuals.back().completed and not str(unavailable.state.lecture_question_visuals.back().error).is_empty(),"A timed-out explanation cannot receive a completed visual receipt.")
	cases.append({"name":"never-ready","events":unavailable.faculty.events,"spoken":unavailable.faculty.spoken,"records":unavailable.pipeline.records})
	await cleanup(unavailable)

	var replaced := setup()
	ask(replaced)
	check(await wait_for(replaced,true),"Replacement fixture reaches the real first-frame wait.")
	var replacement: Dictionary = replaced.state.question_visual_transaction
	replacement.request_id = "newer-question"
	replaced.state.lecture_presentation_slide.id = "question:newer-question"
	check(await wait_for(replaced),"An obsolete waiter notices transaction reuse by a newer question.")
	check(replaced.faculty.spoken.is_empty() and is_same(replaced.state.get("question_visual_transaction",{}),replacement) and replacement.request_id == "newer-question" and replaced.state.lecture_presentation_slide.id == "question:newer-question","A superseded waiter cannot speak, restore over or remove its replacement.")
	check(replaced.faculty.resumed == 0,"Obsolete completion cannot resume the original while its replacement owns the display.")
	cases.append({"name":"superseded-same-dictionary","events":replaced.faculty.events,"records":replaced.pipeline.records})
	replacement.phase = "cancelled"
	replaced.faculty._finish_question_visual(ROOM,replaced.state,replacement,true)
	await cleanup(replaced)
	var output := OS.get_environment("LABVOLT_QUESTION_READINESS_TRACE")
	if not output.is_empty():
		var file := FileAccess.open(output,FileAccess.WRITE)
		if file != null:file.store_string(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"source":"Actual question handler and readiness wait; controlled provider/board receipt with accelerated timeout; no native-render or speech-output claim.","cases":cases},"\t"));file.close()
	print("QUESTION_PRESENTATION_READINESS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," delayed first-frame receipt, cancellation, bounded failure and replacement ownership")
	quit(0 if failures.is_empty() else 1)
