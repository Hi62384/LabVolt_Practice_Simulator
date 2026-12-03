extends SceneTree
## Real Main and production classroom processing. Headless frame intervals
## measure actual wall/CPU timing, not GPU or physical microphone quality.
## Explicit authored provider data enters the real fresh-generation pipeline.
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const Legacy=preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")
const Fixtures=preload("res://tests/campus/academics/dynamic_lecture_fixtures.gd")
const ROOM:="elm253_lecture"
var game: Node
var classes: Node

class Provider extends "res://scripts/campus/ai/host_openai_client.gd":
	var requests: Array[String]=[]
	func _ready() -> void:pass
	func ready_for_class() -> bool:return true
	func respond_lecture_content(prompt: String,_timeout: float=45.,_tokens: int=7000,purpose: String="segment_plan",_guard: Callable=Callable()) -> Dictionary:
		requests.append(purpose)
		await get_tree().process_frame
		var context: Variant=JSON.parse_string(prompt.substr(prompt.rfind("\n")+1))
		if purpose=="segment_review":
			var decisions: Array=[]
			for item: Dictionary in context:decisions.append({"id":item.id,"valid":true,"reason":"Explicit performance fixture review; not a live-model judgment."})
			return {"ok":true,"text":JSON.stringify({"decisions":decisions})}
		if purpose!="segment_plan":return {"ok":false,"error":"This fixture only supplies lecture presentations."}
		var authored: Dictionary=preload("res://tests/campus/academics/dynamic_lecture_fixtures.gd").items()
		var entries: Array=[]
		for fact: Dictionary in context.requirements:
			if not authored.has(str(fact.id)):return {"ok":false,"error":"No explicit presentation fixture for "+str(fact.id)}
			entries.append(authored[str(fact.id)].duplicate(true))
		return {"ok":true,"text":JSON.stringify({"version":1,"session_id":context.session.session_id,"segment_id":context.segment_id,"source_version":context.source_version,"minisegments":entries})}

func _initialize() -> void:run.call_deferred()

func run() -> void:
	create_timer(45.).timeout.connect(func():printerr("CLASSROOM_PERFORMANCE_LIVE TIMEOUT");quit(1))
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for i in 4:await process_frame
	game.front.entered();game.player.set_physics_process(false)
	game.host_openai.enabled=false
	game.client_preferences.values.teacher_speech=false
	game.client_preferences.values.teacher_subtitles=true
	classes=game.lecture_classes
	game.session.roster[1]={"name":"Classroom performance fixture"}
	if not game.school.identities.has(1):game.school._identify(1,game.school.local_identity)
	Legacy.seed(classes.classroom_students.population,24)
	game.campus.request_room(ROOM)
	game.player.global_position=game.campus.registry.vector(game.campus.registry.get_room(ROOM).center)+Vector3(2,0,1)
	game.campus.set_viewer_position(game.player.global_position)
	await create_timer(2.0).timeout
	var perf: Node=classes.performance_capture
	assert(perf.frames("no_active_lecture").size()>0,"Real classroom baseline was not collected.")
	# Limit only setup to an explicit unchanged source subset. There is no
	# offline slide fallback, fabricated coverage or injected delivery action.
	classes.set_process(false);game.faculty.set_process(false)
	var error: String=classes._start(ROOM,{"kind":"lecture","course_id":"ELM253","week":1,"difficulty":0,"teacher_override":"mr_bro"})
	assert(error.is_empty(),error)
	assert(classes._sign(1,ROOM).is_empty())
	var state: Dictionary=classes.classes[ROOM]
	state.teaching.curriculum_source=Fixtures.subset(state.teaching.curriculum_source)
	state.ai_teaching=false;state.deadline=classes._now()+600.;state.lecture_segment=0
	assert(game.faculty._curriculum_ready(ROOM,state,state.teaching,false))
	classes._publish();classes._update_views();game.faculty._sync_lectures()
	var provider:=Provider.new();game.add_child(provider);game.host_openai=provider
	state.ai_teaching=true
	var preparation_deadline:=Time.get_ticks_msec()+10000
	while not game.faculty.prepare_lecture(ROOM,state,state.teaching,false) and Time.get_ticks_msec()<preparation_deadline:
		assert(not state.get("preparation_failed",false),str(state.get("presentation_generation",{})))
		await process_frame
	assert(state.get("lecture_preparation_ready",false),"Fresh fixture preparation did not finish.")
	assert("segment_plan" in provider.requests and "segment_review" in provider.requests)
	assert(state.get("lecture_taught_facts",{}).is_empty(),"Preparation granted teaching credit.")
	for plan: Dictionary in state.lecture_segment_plans.values():
		assert(plan.origin=="ai" and plan.validation.semantic=="reviewed" and plan.session_id==state.presentation_session_id)
	var narration_readiness: Dictionary={}
	game.faculty.speech_player.utterance_lifecycle.connect(func(channel,serial,event,_details):
		if channel!=ROOM or event!="accepted":return
		var displayed: Dictionary=state.get("lecture_presentation_slide",{})
		var board: Node=game.faculty._lecture_stroke_board(ROOM)
		narration_readiness[int(serial)]={"slide_id":displayed.get("id",""),"paused":paused,"board_ready":is_instance_valid(board) and board.automatic_slide_ready(str(displayed.get("id","")))})
	state.phase="lesson"
	classes._publish();classes._update_views()
	classes.set_process(true);game.faculty.set_process(true)
	# Wait for an actual slide to be published, without injecting coverage or
	# manipulating the lecture director. Pause its readiness gate immediately:
	# fresh slides intentionally have no mandatory pre-narration inspection.
	var slide_deadline:=Time.get_ticks_msec()+12000
	while state.get("lecture_slide_inspection",{}).is_empty() and Time.get_ticks_msec()<slide_deadline:
		await process_frame
	var inspection: Dictionary=state.get("lecture_slide_inspection",{})
	assert(not inspection.is_empty(),"Production lecture never began automatic slide inspection.")
	var slide: Dictionary=state.get("lecture_presentation_slide",{})
	assert(slide.get("automatic",false) and slide.get("id","")==inspection.get("slide_id",""),"Inspection is not tied to the published slide.")
	assert(slide.get("prepared_direct",false) and int(inspection.requested_ms)==0,"Fresh slides regained an artificial startup delay.")
	var id:=str(state.id)
	assert(state.get("lecture_delivery_pending",{}).is_empty() and state.has("lecture_slide_inspection"),"Instructional narration advanced before the inspection could be paused.")
	var remaining_before:=int(inspection.remaining_ms)
	var pending_before: int=int(state.get("lecture_action_serial",0))
	paused=true
	await create_timer(2.0,true).timeout
	assert(perf.frames("tree_paused").size()>0,"Paused game stopped the performance collector.")
	assert(int(state.get("lecture_action_serial",0))==pending_before,"Paused simulation incorrectly advanced the lesson.")
	assert(state.get("lecture_delivery_pending",{}).is_empty(),"Paused readiness gate started instructional narration.")
	assert(Log.sessions.has(id) and Log.sessions[id].active)
	assert(Log.sessions[id].snapshot.Overview.paused,"Paused game stopped diagnostic snapshots.")
	assert(int(state.get("lecture_slide_inspection",{}).get("remaining_ms",-1))==remaining_before,"Paused simulation consumed slide inspection time.")
	paused=false
	# The real renderer must consume this exact snapshot before narration is
	# allowed through, even though the authored startup delay is zero.
	var physical: Node=game.faculty._lecture_stroke_board(ROOM)
	var narration_deadline:=Time.get_ticks_msec()+10000
	while state.get("lecture_delivery_pending",{}).is_empty() and Time.get_ticks_msec()<narration_deadline:
		physical=game.faculty._lecture_stroke_board(ROOM)
		if not is_instance_valid(physical) or not physical.automatic_slide_ready(str(slide.id)):
			assert(state.get("lecture_delivery_pending",{}).is_empty(),"Instructional narration was queued before the board became visible.")
		await process_frame
	assert(is_instance_valid(physical) and physical.automatic_slide_ready(str(slide.id)),"Published slide did not reach the actual classroom board.")
	assert(not state.has("lecture_slide_inspection") and not state.get("lecture_delivery_pending",{}).is_empty(),"Ready slide did not begin narration after unpausing.")
	assert(state.lecture_delivery_pending.presentation_id==slide.id,"Narration resumed on a different slide.")
	var receipt: Dictionary=narration_readiness.get(int(state.lecture_delivery_pending.serial),{})
	assert(receipt.get("board_ready",false) and not receipt.get("paused",true) and receipt.get("slide_id","")==slide.id,"Actual narration acceptance preceded the matching board's readiness or occurred while paused.")
	assert(float(state.get("lecture_metrics",{}).get("slide_inspection_ms",-1.))==0.,"Direct rendering credited an invented inspection delay.")
	var capture_deadline:=Time.get_ticks_msec()+1500
	while perf.frames("active_lecture").is_empty() and Time.get_ticks_msec()<capture_deadline:await process_frame
	assert(perf.frames("active_lecture").size()>0,"Actual lecture did not collect active frame intervals.")
	classes._capture_classroom_debug()
	var report: Dictionary=perf.snapshot(id)
	assert(report.comparison.has("no_active_lecture") and report.comparison.has("active_lecture") and report.comparison.has("tree_paused"))
	assert(report.subsystem_costs_by_mode.size()>0)
	print("CLASSROOM_PERFORMANCE_LIVE_DATA "+JSON.stringify(report.comparison))
	print("CLASSROOM_PERFORMANCE_LIVE_COSTS "+JSON.stringify(report.subsystem_costs_by_mode))
	game.queue_free();await process_frame
	print("CLASSROOM_PERFORMANCE_LIVE PASS (production Main/room lecture, headless timings; not a GPU or live-provider benchmark)")
	quit(0)
