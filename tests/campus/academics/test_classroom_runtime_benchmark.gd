extends SceneTree
## Controlled real-Main CPU/render benchmark, compatible with ffe4820 and the
## updated classroom. All external AI and hardware microphone access are off.
## The scene, NPC simulation, board compilation/rendering, captions, context
## retrieval, PCM processor, inspector and export use their production paths.
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const Board=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
const Legacy=preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")
const Capture=preload("res://scripts/campus/academics/classroom_performance_capture.gd")
const PCM=preload("res://scripts/campus/computers/MicrophoneCaptureProcessor.cs")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const ROOM:="elm253_lecture"
var game: Node
var classes: Node
var state: Dictionary={}
var report: Dictionary={"windows":[],"cleanup_cycles":[],"operations":[],"failures":[]}
var output:=""
var seconds:=6.0
var cycle_count:=8
var processor: RefCounted
var audio_frames:=PackedVector2Array()
var audio_due:=0.0
var caption_due:=0
var context_due:=0
var board_due:=0
var pulse:=0
var current_window:=""
var window_counts: Dictionary={}
var camera: Camera3D
var board_voltage:=false

func _initialize() -> void:run.call_deferred()

func _check(value: bool,message: String) -> bool:
	if not value:report.failures.append(message);printerr("CLASSROOM_RUNTIME_BENCHMARK FAIL "+message)
	return value

func _metrics() -> Dictionary:
	var result:={"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.,"physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.,"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),"orphan_nodes":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC)),"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),"render_objects":int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))}
	if RenderingServer.has_method("viewport_get_measured_render_time_cpu"):
		result.render_cpu_ms=RenderingServer.call("viewport_get_measured_render_time_cpu",root.get_viewport_rid())
		result.render_gpu_ms=RenderingServer.call("viewport_get_measured_render_time_gpu",root.get_viewport_rid())
	return result

func _duration(name: String,callback: Callable) -> void:
	var start:=Time.get_ticks_usec()
	callback.call()
	report.operations.append({"name":name,"window":current_window,"milliseconds":float(Time.get_ticks_usec()-start)/1000.})

func _publish() -> void:
	classes._publish();classes._update_views();game.school_world.refresh()

func _write(command: Dictionary) -> void:
	var note:=Board.prepare_note(state.get("lecture_board_note",{}),"benchmark-"+str(pulse),0,{"board_command":command},Time.get_unix_time_from_system())
	if note.is_empty():report.failures.append("Validated benchmark board command failed: "+str(command));return
	state.lecture_board_note=note
	_publish()
	window_counts.board_updates=int(window_counts.get("board_updates",0))+1

func _context_probe() -> void:
	var start:=Time.get_ticks_usec()
	var person:=Characters.teacher("mr_bro")
	var teaching:={"title":"Current and voltage","text":"Current is charge passing a point each second. Voltage is energy transferred per unit charge.","formulas":"I=Q/t; V=E/Q","board_note":state.get("lecture_board_note",{})}
	var context: Dictionary=game.faculty.character_interaction.context(person,"benchmark-student",state,"Why do we measure current in amperes?",{"teaching_step":teaching,"official_communication":true},"electronics")
	var chars:=JSON.stringify(context).length()
	var elapsed:=float(Time.get_ticks_usec()-start)/1000.
	Log.record(str(state.id),"character_ai_request",{"request_id":"synthetic-context-"+str(pulse),"segment":0,"purpose":"instructional_delivery","context":context,"response":{"ok":true,"text":"Synthetic benchmark response; no provider contacted."},"context_chars":chars,"duration_ms":elapsed})
	window_counts.context_requests=int(window_counts.get("context_requests",0))+1
	window_counts.context_max_chars=maxi(int(window_counts.get("context_max_chars",0)),chars)
	window_counts.context_cpu_ms=float(window_counts.get("context_cpu_ms",0.))+elapsed

func _workload(delta: float,teach: bool) -> void:
	# Synthetic audio exercises the same native resampler/VAD and boundary
	# conversion as capture. It does not open a microphone or submit recordings.
	audio_due+=delta
	var blocks:=mini(10,floori(audio_due/.02))
	if blocks>0:audio_due-=float(blocks)*.02
	for block in blocks:
		var parsed: Dictionary=processor.Process(audio_frames,16000.,1.,true)
		window_counts.pcm_blocks=int(window_counts.get("pcm_blocks",0))+1
		window_counts.pcm_bytes=int(window_counts.get("pcm_bytes",0))+parsed.get("pcm",PackedByteArray()).size()
	if not teach or state.is_empty() or paused:return
	var now:=Time.get_ticks_msec()
	if now>=caption_due:
		caption_due=now+1800;pulse+=1
		game.faculty._show_reaction(ROOM,"mr_bro","Current tells us how much charge passes a point each second. The unit is the ampere.",game.player.global_position,game.faculty._next_speech(ROOM),2,false,"steady",false,"point")
		window_counts.captions=int(window_counts.get("captions",0))+1
	if now>=context_due:
		context_due=now+2200;_context_probe()
	if now>=board_due and current_window not in ["instruction","animation","questions"]:
		board_due=now+2400
		var previous: Dictionary=state.get("lecture_board_note",{})
		previous.finish_at=Time.get_unix_time_from_system()-.1
		board_voltage=not board_voltage
		_write({"op":"replace","id":"quantity_0","text":"V = E/Q" if board_voltage else "I = Q/t","position":[200,140],"color":"#193f67","width":3.})

func _animation(active: bool) -> void:
	var command:={"op":"clear"}
	if active:
		command={"op":"create","scene":{"version":1,"title":"Controlled sine demonstration","duration":8.,"loop":true,"objects":[{"id":"wave","type":"graph","x":100.,"y":150.,"width":760.,"height":280.,"x_min":0.,"x_max":8.,"y_min":-1.2,"y_max":1.2,"function":"sin(tau*u/8)","x_label":"time (s)","y_label":"current (A)","bindings":{"progress":"fmod(t,8)/8"}},{"id":"carrier","type":"circle","x":150.,"y":460.,"radius":12.,"bindings":{"x":"150+600*fmod(t,8)/8"}}]}}
	_check(Visuals.apply(state,command,Time.get_unix_time_from_system()),"Controlled animation command")
	_publish()

func _measure(name: String,teach:=false,operation: Callable=Callable(),duration: float=-1.) -> void:
	current_window=name
	window_counts={}
	caption_due=0;context_due=0;board_due=0
	var frames: Array=[]
	var costs: Dictionary={}
	var before:=_metrics()
	var start:=Time.get_ticks_usec()
	var last:=start
	if operation.is_valid():_duration(name+"_entry",operation)
	var until:=start+int((seconds if duration<0. else duration)*1000000.)
	while Time.get_ticks_usec()<until:
		await process_frame
		var now:=Time.get_ticks_usec()
		var elapsed:=float(now-last)/1000.;last=now
		frames.append(elapsed)
		var metrics:=_metrics()
		for key in metrics:
			if not costs.has(key):costs[key]={"sum":0.,"max":0.,"min":INF}
			costs[key].sum+=float(metrics[key]);costs[key].max=maxf(costs[key].max,float(metrics[key]));costs[key].min=minf(costs[key].min,float(metrics[key]))
		_workload(elapsed/1000.,teach)
	var summary:=Capture.summarize(frames)
	for key in costs:costs[key].mean=costs[key].sum/maxi(1,frames.size());costs[key].erase("sum")
	var row:={"name":name,"frame_timing":summary,"engine_monitors":costs,"before":before,"after":_metrics(),"workload":window_counts.duplicate(),"raw_frame_ms":frames}
	if is_instance_valid(classes.performance_capture):row.subsystem_costs=classes.performance_capture.snapshot(str(state.get("id",""))).get("subsystem_costs_by_mode",{})
	report.windows.append(row)
	print("BENCH_WINDOW "+JSON.stringify({"name":name,"frames":frames.size(),"timing":summary,"objects":row.after.objects,"static_bytes":row.after.static_bytes,"workload":row.workload}))

func _start_class(sequence: int) -> bool:
	if not _check(classes._start(ROOM,{"kind":"lecture","course_id":"ELM253","week":1,"difficulty":0,"teacher_override":"mr_bro"}).is_empty(),"Actual classroom start"):return false
	state=classes.classes[ROOM]
	# Deterministic local identity and seating are benchmark inputs. The normal
	# class authority still creates the class, curriculum, enrollment and roster.
	var old_id:=str(state.id)
	for chair in game.chairs:
		if is_instance_valid(chair) and str(chair.npc_class)==old_id:chair.release_npc()
	state.id="runtime-benchmark-"+str(sequence)
	state._lecture_rng_seed=123456;state.classmates={}
	var people: Array[Vector3]=[game.player.global_position]
	classes.classroom_students.start(state,state.room,people,classes._now(),6)
	if not _check(classes._sign(1,ROOM).is_empty(),"Actual enrollment"):return false
	state.phase="lesson";state.deadline=classes._now()+10000.;state.ai_teaching=false;state.lecture_segment=0
	if not _check(game.faculty._curriculum_ready(ROOM,state,state.teaching,false),"Source curriculum releases the classroom"):return false
	state.ai_waiting=true
	for member: Dictionary in state.get("classmates",{}).values():
		member.arrival=classes._now()-1.;member.position=member.seat;member.seated=true;member.arrived=true;member.walking=false;member.action="listening";member.next=classes._now()+3.
	_publish();game.faculty._sync_lectures()
	for i in 8:
		pulse+=1
		var note: Dictionary=state.get("lecture_board_note",{})
		note.finish_at=Time.get_unix_time_from_system()-1.
		_write({"op":"draw","id":"quantity_"+str(i),"text":["I = Q/t","V = E/Q","R = V/I","P = V I","I: amperes","V: volts","R: ohms","P: watts"][i],"position":[200+(i%2)*800,140+floori(float(i)/2.)*140],"color":"#193f67","width":3.})
	state.lecture_board_note.finish_at=Time.get_unix_time_from_system()-1.
	board_voltage=false
	for i in 24:_context_probe()
	classes._capture_classroom_debug()
	return true

func _raw(enabled: bool) -> void:
	var inspector: Window=classes.debug_inspector
	if inspector.has_method("set_raw_json"):inspector.set_raw_json(enabled)
	else:inspector.raw_json=enabled;inspector.refresh()

func _export() -> void:
	for button in classes.debug_inspector.find_children("*","Button",true,false):
		if button.text=="Export JSON + report":button.pressed.emit();return
	report.failures.append("Export control not found")

func run() -> void:
	create_timer(300.,true).timeout.connect(func():printerr("CLASSROOM_RUNTIME_BENCHMARK TIMEOUT");quit(1))
	output=OS.get_environment("LABVOLT_RUNTIME_BENCHMARK_OUTPUT")
	if output.is_empty():output=ProjectSettings.globalize_path("user://runtime-benchmark.json")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seconds="):seconds=clampf(float(arg.trim_prefix("seconds=")),1.,30.)
		if arg.begins_with("cycles="):cycle_count=clampi(int(arg.trim_prefix("cycles=")),1,12)
	seed(123456)
	if DisplayServer.get_name()!="headless":DisplayServer.window_set_size(Vector2i(960,540));DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	processor=PCM.new()
	var pcm:=PackedByteArray();pcm.resize(640)
	for i in 320:pcm.encode_s16(i*2,roundi(sin(float(i)*TAU*220./16000.)*1200.))
	audio_frames=processor.ToFrames(pcm)
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for i in 4:await process_frame
	game.front.entered();game.player.set_physics_process(false)
	game.host_openai.enabled=false;game.host_openai.tts_enabled=false;game.host_openai.stt_enabled=false
	game.client_preferences.values.teacher_speech=false;game.client_preferences.values.teacher_subtitles=true
	game.ui.graphics_controller.preset("Low")
	Engine.max_fps=0
	classes=game.lecture_classes
	game.faculty.lecture_clock=-100000.
	game.session.roster[1]={"name":"Synthetic benchmark student"}
	if not game.school.identities.has(1):game.school._identify(1,game.school.local_identity)
	Legacy.seed(classes.classroom_students.population,24)
	game.campus.request_room(ROOM)
	var center: Vector3=game.campus.registry.vector(game.campus.registry.get_room(ROOM).center)
	game.player.global_position=center+Vector3(0,0,2)
	game.campus.set_viewer_position(game.player.global_position)
	for i in 4:await physics_frame
	var board: Node3D=classes.signs[ROOM].board
	camera=Camera3D.new();game.add_child(camera);camera.current=true;camera.far=20.
	camera.global_position=board.global_position+Vector3(0,-.55,8.5);camera.look_at(board.global_position+Vector3(0,-.55,0))
	if RenderingServer.has_method("viewport_set_measure_render_time"):RenderingServer.call("viewport_set_measure_render_time",root.get_viewport_rid(),true)
	await create_timer(3.,true).timeout
	report.context={"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"processor":OS.get_processor_name(),"window":[root.size.x,root.size.y],"max_fps":Engine.max_fps,"fixture_seed":123456,"course":"ELM253","week":1,"teacher":"mr_bro","seconds_per_window":seconds,"cleanup_cycles":cycle_count,"source_revision":OS.get_environment("LABVOLT_RUNTIME_BENCHMARK_REVISION"),"limitations":"Controlled real Main with synthetic local captions, board commands, context requests and PCM processing. Automatic lecture progression held for equivalent actions. No live provider, TTS, microphone hardware or target-PC GPU claim. Render GPU monitors may be zero under software rendering."}
	await _measure("no_lecture")
	if not _start_class(0):quit(1);return
	report.context.npc_count=state.classmates.size()
	# Separate these workloads so extra drawing or a paused question does not
	# disappear inside a single 'active lecture' average. Both revisions run
	# the same existing procedural scene and real classroom caller paths.
	await _measure("idle_classroom")
	await _measure("instruction",true)
	await _measure("animation",true,func():_animation(true))
	_animation(false)
	await _measure("drawing",true)
	state.lecture_board_note.finish_at=Time.get_unix_time_from_system()-1.
	game.faculty.ai_busy[-101]=ROOM
	await _measure("questions",true)
	game.faculty.ai_busy.erase(-101)
	await _measure("active_closed",true)
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.get_base_dir()+"/classroom.png")
	await _measure("paused_closed",false,func():paused=true)
	await _measure("active_summary",true,func():paused=false;classes._toggle_debug();classes.debug_inspector.tab_view.current_tab=1)
	await _measure("active_summary_steady",true)
	await _measure("paused_summary",false,func():paused=true)
	await _measure("active_raw",true,func():paused=false;classes.debug_inspector.tab_view.current_tab=3;_raw(true))
	await _measure("active_raw_steady",true)
	await _measure("paused_raw",false,func():paused=true)
	paused=false
	await _measure("export",true,_export)
	_check(classes.debug_inspector.status_label.text.begins_with("Saved to "),"Export completes and reports its saved path")
	await _measure("closed_after_export",true,func():classes.close_debug())
	for cycle in cycle_count:
		classes.close_debug();classes._reset();state={};_publish()
		for i in 3:await process_frame
		var start:=Time.get_ticks_usec()
		if not _start_class(cycle+1):break
		classes._toggle_debug();_raw(cycle%2==0);classes.close_debug()
		classes._reset();state={};_publish()
		await create_timer(.5,true).timeout
		var row:=_metrics();row.cycle=cycle+1;row.milliseconds=float(Time.get_ticks_usec()-start)/1000.;row.retained_sessions=Log.order.size()
		report.cleanup_cycles.append(row)
		print("BENCH_CLEANUP "+JSON.stringify(row))
	await _measure("after_class_cleanup",false,Callable(),3.)
	game.queue_free();await process_frame;await process_frame
	report.after_main_free=_metrics()
	report.total_context_probes=0
	for row in report.windows:report.total_context_probes+=int(row.workload.get("context_requests",0))
	var file:=FileAccess.open(output,FileAccess.WRITE)
	if file==null:printerr("Cannot save benchmark");quit(1);return
	file.store_string(JSON.stringify(report,"\t"));file.close()
	print("CLASSROOM_RUNTIME_BENCHMARK "+("PASS" if report.failures.is_empty() else "FAIL")+" "+output)
	quit(0 if report.failures.is_empty() else 1)
