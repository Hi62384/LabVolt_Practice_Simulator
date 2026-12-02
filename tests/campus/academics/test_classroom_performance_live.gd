extends SceneTree
## Real Main and production classroom processing. Headless frame intervals
## measure actual wall/CPU timing, not GPU or physical microphone quality.
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const Legacy=preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")
const ROOM:="elm253_lecture"
var game: Node
var classes: Node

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
	var error: String=classes._start(ROOM,{"kind":"lecture","course_id":"ELM253","week":1,"difficulty":0,"teacher_override":"mr_bro"})
	assert(error.is_empty(),error)
	assert(classes._sign(1,ROOM).is_empty())
	var state: Dictionary=classes.classes[ROOM]
	state.phase="lesson";state.ai_teaching=false;state.deadline=classes._now()+600.;state.lecture_segment=0
	assert(game.faculty._curriculum_ready(ROOM,state,state.teaching,false))
	classes._publish();classes._update_views();game.faculty._sync_lectures()
	# Wait for an actual slide to be published, without injecting coverage or
	# manipulating the lecture director. Pause during inspection, not after it.
	var slide_deadline:=Time.get_ticks_msec()+12000
	while state.get("lecture_slide_inspection",{}).is_empty() and Time.get_ticks_msec()<slide_deadline:
		await process_frame
	var inspection: Dictionary=state.get("lecture_slide_inspection",{})
	assert(not inspection.is_empty(),"Production lecture never began automatic slide inspection.")
	var slide: Dictionary=state.get("lecture_presentation_slide",{})
	assert(slide.get("automatic",false) and slide.get("id","")==inspection.get("slide_id",""),"Inspection is not tied to the published slide.")
	# The host publishes synchronously, but the real room renderer consumes
	# the snapshot on its next process frame. Require that exact slide within
	# a bounded interval and reject any early narration throughout the wait.
	var physical: Node=game.faculty._lecture_stroke_board(ROOM)
	var render_deadline:=Time.get_ticks_msec()+3000
	while Time.get_ticks_msec()<render_deadline and (not is_instance_valid(physical) or not physical.automatic_slide_ready(str(slide.id))):
		assert(state.get("lecture_delivery_pending",{}).is_empty(),"Instructional narration was queued before the board became visible.")
		await process_frame
		physical=game.faculty._lecture_stroke_board(ROOM)
	assert(is_instance_valid(physical) and physical.automatic_slide_ready(str(slide.id)),"Published slide did not reach the actual classroom board.")
	var id:=str(state.id)
	var capture_deadline:=Time.get_ticks_msec()+1500
	while Time.get_ticks_msec()<capture_deadline and (perf.frames("active_lecture").is_empty() or not Log.sessions.has(id) or not Log.sessions[id].active):
		await process_frame
	assert(perf.frames("active_lecture").size()>0,"Actual lecture did not collect active frame intervals.")
	assert(Log.sessions.has(id) and Log.sessions[id].active)
	assert(state.get("lecture_delivery_pending",{}).is_empty() and state.has("lecture_slide_inspection"),"Instructional narration advanced before the inspection could be paused.")
	var remaining_before:=int(inspection.remaining_ms)
	assert(remaining_before>0,"Inspection interval was already exhausted.")
	var pending_before: int=int(state.get("lecture_action_serial",0))
	paused=true
	await create_timer(2.0,true).timeout
	assert(perf.frames("tree_paused").size()>0,"Paused game stopped the performance collector.")
	assert(int(state.get("lecture_action_serial",0))==pending_before,"Paused simulation incorrectly advanced the lesson.")
	assert(Log.sessions[id].snapshot.Overview.paused,"Paused game stopped diagnostic snapshots.")
	assert(int(state.get("lecture_slide_inspection",{}).get("remaining_ms",-1))==remaining_before,"Paused simulation consumed slide inspection time.")
	paused=false
	var narration_deadline:=Time.get_ticks_msec()+10000
	while float(state.get("lecture_metrics",{}).get("slide_inspection_ms",0.))<2500. and Time.get_ticks_msec()<narration_deadline:
		await process_frame
	assert(float(state.get("lecture_metrics",{}).get("slide_inspection_ms",0.))>=2500.,"Inspection failed to resume and finish after unpausing.")
	classes._capture_classroom_debug()
	var report: Dictionary=perf.snapshot(id)
	assert(report.comparison.has("no_active_lecture") and report.comparison.has("active_lecture") and report.comparison.has("tree_paused"))
	assert(report.subsystem_costs_by_mode.size()>0)
	print("CLASSROOM_PERFORMANCE_LIVE_DATA "+JSON.stringify(report.comparison))
	print("CLASSROOM_PERFORMANCE_LIVE_COSTS "+JSON.stringify(report.subsystem_costs_by_mode))
	game.queue_free();await process_frame
	print("CLASSROOM_PERFORMANCE_LIVE PASS (production Main/room lecture, headless timings; not a GPU or live-provider benchmark)")
	quit(0)
