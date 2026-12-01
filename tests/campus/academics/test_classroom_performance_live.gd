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
	await create_timer(3.0).timeout
	var id:=str(state.id)
	assert(perf.frames("active_lecture").size()>0,"Actual lecture did not collect active frame intervals.")
	assert(Log.sessions.has(id) and Log.sessions[id].active)
	var pending_before: int=int(state.get("lecture_action_serial",0))
	paused=true
	await create_timer(2.0,true).timeout
	assert(perf.frames("tree_paused").size()>0,"Paused game stopped the performance collector.")
	assert(int(state.get("lecture_action_serial",0))==pending_before,"Paused simulation incorrectly advanced the lesson.")
	assert(Log.sessions[id].snapshot.Overview.paused,"Paused game stopped diagnostic snapshots.")
	paused=false
	classes._capture_classroom_debug()
	var report: Dictionary=perf.snapshot(id)
	assert(report.comparison.has("no_active_lecture") and report.comparison.has("active_lecture") and report.comparison.has("tree_paused"))
	assert(report.subsystem_costs_by_mode.size()>0)
	print("CLASSROOM_PERFORMANCE_LIVE_DATA "+JSON.stringify(report.comparison))
	print("CLASSROOM_PERFORMANCE_LIVE_COSTS "+JSON.stringify(report.subsystem_costs_by_mode))
	game.queue_free();await process_frame
	print("CLASSROOM_PERFORMANCE_LIVE PASS (production Main/room lecture, headless timings; not a GPU or live-provider benchmark)")
	quit(0)
