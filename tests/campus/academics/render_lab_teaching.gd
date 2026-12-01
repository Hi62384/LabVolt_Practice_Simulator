extends SceneTree
## Actual Main, lab collision geometry, mounted whiteboards and instructor rigs.
## Uses deterministic local teaching/visual actions; no live AI or timing injection.
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Layout=preload("res://scripts/campus/academics/classroom_layout.gd")
const Route=preload("res://scripts/campus/academics/classroom_teacher_route.gd")
var game: Node
var output:=""
var capture: Camera3D
var failures: Array[String]=[]
var checks:=0
var rooms: Array[Dictionary]=[]
var sampled_errors: Array[float]=[]
var sampled_ink_errors: Array[float]=[]
var route_walk_samples:=0
var route_motion_samples:=0
var route_collision_samples:=0
var route_failures: Array[Dictionary]=[]
var last_teacher_position:=Vector3.INF
var sample_rows: Array[Dictionary]=[]
var stroke_sample_counts: Dictionary={}

func _initialize() -> void:run.call_deferred()

func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:failures.append(message);printerr("LAB TEACHING NATIVE FAIL: "+message)
	return value

func _paper(room: String) -> Dictionary:
	for paper: Dictionary in game.school.papers.values():
		if paper.get("classroom_board","")==room:return paper
	return {}

func _mounted(room: String) -> bool:
	var paper:=_paper(room)
	if paper.is_empty():return false
	var visible: Dictionary=game.school_world.visuals.get(paper.id,{})
	var body: Node3D=visible.get("root")
	var mesh: MeshInstance3D=visible.get("mesh")
	var hit: CollisionShape3D=visible.get("hit")
	var board: Node3D=game.lecture_classes.signs.get(room,{}).get("board")
	return is_instance_valid(body) and is_instance_valid(mesh) and is_instance_valid(hit) and hit.shape!=null and not hit.disabled and is_instance_valid(board) and board.global_position.distance_to(paper.position)<.01 and board.global_basis.z.dot(paper.wall_normal)>.999

func _publish(room: String) -> void:
	game.lecture_classes.signs[room].lesson_key=""
	game.lecture_classes._publish();game.lecture_classes._update_views()
	game.school_world.refresh()

func _save(name: String,board: Node) -> void:
	for frame in 2:await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+"/"+name+".png")==OK,"Save native classroom capture "+name)
	check(board.viewport.get_texture().get_image().save_png(output+"/"+name+"-ink.png")==OK,"Save physical ink capture "+name)

func _sample(room: String,board: Node,teacher: Node3D) -> void:
	var moved:=last_teacher_position.is_finite() and teacher.global_position.distance_to(last_teacher_position)>.001
	last_teacher_position=teacher.global_position
	if moved and str(game.faculty.classroom_routes.get(room,{}).get("phase",""))=="out":
		route_motion_samples+=1
		if not _collisions(teacher.global_position).is_empty():route_collision_samples+=1
		var animation:=teacher.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if is_instance_valid(animation) and animation.current_animation.to_lower().ends_with("walk"):route_walk_samples+=1
	if board.stroke_gesture().is_empty() or board.stroke_lifted():return
	var marker:=teacher.find_child("ClassroomMarker",true,false) as MeshInstance3D
	if not is_instance_valid(marker) or not marker.visible or not marker.mesh is BoxMesh:return
	var tip:=marker.to_global(Vector3(0,-(marker.mesh as BoxMesh).size.y*.5,0))
	var point: Vector3=board.stroke_target()
	if not point.is_finite():return
	var error:=tip.distance_to(point)
	sampled_errors.append(error)
	var object_id:=str(board.document_note.get("active_id",""))
	stroke_sample_counts[object_id]=int(stroke_sample_counts.get(object_id,0))+1
	if is_instance_valid(board.document_target):
		var ink: Control=board.document_target
		var shown: PackedVector2Array=ink.partial_segment if not ink.partial_segment.is_empty() else ink.completed_segments
		if not shown.is_empty():
			var pixel: Vector2=ink.position+shown[-1]
			var visible_end: Vector3=board.to_global(board.physical_trace_local_position(pixel-State.TRACE_ORIGIN))
			sampled_ink_errors.append(tip.distance_to(visible_end))
	if sample_rows.size()<8 or sampled_errors.size()%15==0 or error>.06:
		sample_rows.append({"room":room,"error_m":error,"tip":tip,"ink_target":point,"teacher":teacher.global_position,"object":str(board.document_note.get("active_id",""))})

func _frame(room: String,board: Node,teacher: Node3D) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	_sample(room,board,teacher)

func _write_task(room: String,activity: Dictionary,command: Dictionary,key: String,result: Dictionary) -> void:
	game.faculty.ai_stage[room]=key
	activity.ai_wait_key=key;activity.ai_waiting=true
	result.point=await game.faculty._write_lesson_note(room,str(activity.teacher),key,activity,0,{"type":"draw_board","board_command":command},false)
	result.done=true

func _collisions(at: Vector3) -> Array:
	var shape:=CapsuleShape3D.new();shape.radius=Route.RADIUS;shape.height=Route.HEIGHT
	var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.collision_mask=3
	query.transform=Transform3D(Basis(),at+Vector3.UP*(Route.HEIGHT*.5+.035))
	var hits: Array=[]
	for hit: Dictionary in game.get_world_3d().direct_space_state.intersect_shape(query,16):
		var collider: Node3D=hit.collider
		hits.append({"path":str(collider.get_path()),"position":collider.global_position})
	return hits

func _route_diagnostic(room: String,activity: Dictionary,board: Node3D,teacher: Node3D,command: Dictionary) -> Dictionary:
	var candidate:=State.prepare_note(activity.get("lecture_board_note",{}),"route-diagnostic",0,{"board_command":command},Time.get_unix_time_from_system())
	var data:={"room":room,"position":teacher.global_position,"route":game.faculty.classroom_routes.get(room,{}),"lab_route":game.faculty.lab_routes.get(room,{}),"paused":game.lecture_classes.lecture_paused(room),"board":board.global_transform,"paper":_paper(room),"candidate_valid":not candidate.is_empty(),"start_collisions":_collisions(teacher.global_position),"activity":game.faculty._ai_activity(room).get("teacher",""),"requested_teacher":activity.get("teacher","")}
	if candidate.is_empty():return data
	var point: Vector3=board.initial_stroke_target(candidate)
	data.point=point
	if not point.is_finite():return data
	var center: Vector3=game.campus.registry.vector(game.campus.registry.get_room(room).center)
	var direction:=1. if center.z>point.z else -1.
	var arm:=teacher.get_node_or_null("Body/ArmR") as Node3D
	var shoulder:=teacher.to_local(arm.global_position)
	shoulder=Basis(Vector3.UP,PI if direction>0. else 0.)*shoulder
	var hand: Node3D=preload("res://scripts/campus/facilities/arm_bend.gd").hand_for(arm)
	var reach:=arm.global_basis.y.length()*(absf(hand.position.y)+.09)
	var rise:=point.y-teacher.global_position.y-shoulder.y
	var stand_off:=sqrt(maxf(.34*.34,reach*reach-rise*rise))
	var goal:=Vector3(point.x-shoulder.x,teacher.global_position.y,point.z+direction*stand_off-shoulder.z)
	var path: Array[Vector3]=Route.plan(game,room,teacher.global_position,goal,0.)
	data.goal=goal;data.goal_collisions=_collisions(goal);data.path=path;data.goal_inside=game.campus.registry.room_contains(room,goal)
	data.final_segment_clear=not path.is_empty() and Route.clear_step(game,path.back(),goal)
	return data

func _start_stroke(room: String,activity: Dictionary,board: Node,teacher: Node3D) -> bool:
	var result:={"done":false,"point":Vector3.INF}
	var command:={"op":"draw","id":"native_loop","paths":[[[690,550],[750,550],[750,580],[690,580],[690,550]]],"label":"Circuit loop","color":"#193f67","width":4.}
	_write_task.call_deferred(room,activity,command,"native-"+room,result)
	var deadline:=Time.get_ticks_msec()+100000
	while not result.done and Time.get_ticks_msec()<deadline:await _frame(room,board,teacher)
	if not check(result.done and result.point.is_finite(),room+": instructor reaches the real physical board through the lab collision layout"):
		var diagnostic:=_route_diagnostic(room,activity,board,teacher,command)
		route_failures.append(diagnostic)
		print("LAB_NATIVE_ROUTE_FAILURE ",JSON.stringify(diagnostic))
		return false
	_publish(room)
	game.faculty._finish_lesson_cue(room,activity,activity,"native-"+room,game.lecture_classes._stage(activity),false,"Trace the connected loop.",result.point)
	return true

func _verify_room(room: String,course: String) -> bool:
	var failures_before:=failures.size()
	var classes: Node=game.lecture_classes
	classes._reset()
	game.campus.request_room(room)
	var definition: Dictionary=game.campus.registry.get_room(room)
	var center: Vector3=game.campus.registry.vector(definition.center)
	game.player.global_position=center+Vector3(3.,0.,1.)
	game.campus.set_viewer_position(game.player.global_position)
	for frame in 3:await physics_frame
	var start_error: String=classes._start(room,{"kind":"lab","course_id":course,"week":1,"difficulty":0})
	if not check(start_error.is_empty(),room+": actual lab class starts: "+start_error):return false
	var sign_error: String=classes._sign(1,room)
	if not check(sign_error.is_empty(),room+": actual attendance path succeeds: "+sign_error):return false
	var activity: Dictionary=classes.classes[room]
	# Select the lesson phase after real class/attendance setup; autonomous
	# curriculum advancement is held so this fixture owns its explicit actions.
	activity.phase="lesson";activity.ai_teaching=false;activity.ai_waiting=false
	activity.deadline=classes._now()+600.;activity.lecture_segment=0
	if not check(game.faculty._curriculum_ready(room,activity,activity.teaching,false),room+": validated offline curriculum releases the teaching stage"):return false
	activity.ai_waiting=true
	_publish(room);game.faculty._sync_lab_teachers()
	var board: Node3D=classes.signs[room].board
	var teacher: Node3D=game.faculty._moving_teacher(room)
	if not check(_mounted(room) and board.active and is_instance_valid(teacher),room+": physical board and actual instructor are mounted and active"):return false
	if room=="ac_lab":check(not game.school_world.whiteboard.visible and not game.school_world.whiteboard_panel.visible,"AC teaching suppresses both overlapping legacy freeplay displays")
	var normal:=Layout.whiteboard_normal(definition)
	check(board.global_basis.z.dot(normal)>.999,room+": ink faces the authored room interior")
	var entry_deadline:=Time.get_ticks_msec()+20000
	while game.faculty.lab_routes.has(room) and Time.get_ticks_msec()<entry_deadline:await process_frame
	if not check(not game.faculty.lab_routes.has(room),room+": instructor finishes normal entry before board work"):return false
	sampled_errors.clear();sampled_ink_errors.clear();sample_rows.clear();stroke_sample_counts.clear();route_motion_samples=0;route_walk_samples=0;route_collision_samples=0
	last_teacher_position=teacher.global_position
	var origin:=teacher.global_position
	capture.global_position=board.global_position+normal*4.7+Vector3(0,-.45,0)
	capture.look_at(board.global_position+Vector3(0,-.4,0))
	await _save(room+"-00-mounted",board)
	if not await _start_stroke(room,activity,board,teacher):return false
	check(route_motion_samples>0 and route_walk_samples>0 and teacher.global_position.distance_to(origin)>.2,room+": physical approach visibly walks from the instructor's normal location")
	check(route_collision_samples==0,room+": every sampled walking position clears the actual room collision bodies")
	var until:=Time.get_ticks_msec()+650
	while Time.get_ticks_msec()<until:await _frame(room,board,teacher)
	var ink: Control=board.board_objects.get("native_loop")
	if not check(is_instance_valid(ink) and ink.reveal>0. and ink.reveal<1.,room+": the real board progressively reveals unfinished ink"):return false
	game.faculty.ai_busy[1]=room;game.faculty._sync_board_interruptions();_publish(room)
	var frozen_reveal: float=board.board_objects.native_loop.reveal
	var frozen_tip: Vector3=board.stroke_target()
	var frozen_teacher:=teacher.global_position
	var remaining: float=State.remaining(activity.lecture_board_note,Time.get_unix_time_from_system())
	var frozen_id:=str(activity.lecture_board_note.id)
	var pause_ok:=check(activity.lecture_board_note.has("paused_at"),room+": the actual question guard pauses active drawing")
	var edits: Array=[{"op":"highlight","id":"native_loop","enabled":true},{"op":"draw","id":"native_connection","shape":"arrow","rect":[760,565,850,565],"color":"#193f67","width":4.,"label":"Connection"}]
	check(game.faculty._queue_question_board(activity,edits,0),room+": contextual edits to the existing loop enter the production question queue")
	game.faculty.lecture_segment_idle(room,activity)
	await _save(room+"-01-question-paused",board)
	await create_timer(.65).timeout
	_publish(room)
	var frozen_ok:=check(is_equal_approx(board.board_objects.native_loop.reveal,frozen_reveal) and board.stroke_target().is_equal_approx(frozen_tip) and is_equal_approx(State.remaining(activity.lecture_board_note,Time.get_unix_time_from_system()),remaining),room+": the question preserves exact ink position and remaining work")
	var paused_animation:=teacher.get_node("AnimationPlayer") as AnimationPlayer
	var stationary_ok:=check(teacher.global_position.distance_to(frozen_teacher)<.005 and paused_animation.current_animation.to_lower().ends_with("idle"),room+": stationary instructor settles to Idle during the question pause")
	check(activity.get("question_board_queue",[]).size()==2 and not board.board_objects.has("native_connection"),room+": queued clarification does not overwrite the interrupted stroke")
	var resume_at:=Time.get_unix_time_from_system()
	game.faculty.ai_busy.erase(1);game.faculty._sync_board_interruptions();_publish(room)
	var elapsed:=Time.get_unix_time_from_system()-resume_at
	var resumed_reveal: float=board.board_objects.native_loop.reveal
	var resumed_remaining:=State.remaining(activity.lecture_board_note,Time.get_unix_time_from_system())
	var continuity:={"frozen_reveal":frozen_reveal,"resumed_reveal":resumed_reveal,"paused_remaining":remaining,"resumed_remaining":resumed_remaining,"resume_call_seconds":elapsed}
	# The clock is genuinely running again. Allow only the measured call time
	# (plus 20 ms for the two clock reads), while retaining the original action.
	var resume_ok:=check(not activity.lecture_board_note.has("paused_at") and str(activity.lecture_board_note.id)==frozen_id and resumed_reveal>=frozen_reveal-.00001 and resumed_reveal<=frozen_reveal+(elapsed+.02)/float(activity.lecture_board_note.duration) and resumed_remaining<=remaining+.02 and resumed_remaining>=remaining-elapsed-.02,room+": original stroke resumes continuously: "+JSON.stringify(continuity))
	var finish_deadline:=Time.get_ticks_msec()+20000
	var host_finished_at:=0
	var reveal_when_host_finished:=0.
	while Time.get_ticks_msec()<finish_deadline:
		var host_finished:=not State.visual_pending(activity,Time.get_unix_time_from_system())
		if host_finished and host_finished_at==0:
			host_finished_at=Time.get_ticks_msec();reveal_when_host_finished=board.board_objects.native_loop.reveal
		if host_finished and is_equal_approx(board.board_objects.native_loop.reveal,1.):break
		await _frame(room,board,teacher)
	if not check(not State.visual_pending(activity,Time.get_unix_time_from_system()),room+": resumed stroke reaches completion naturally"):return false
	check(is_equal_approx(board.board_objects.native_loop.reveal,1.),room+": the complete original loop remains visible")
	var render_completion:={"reveal_when_host_clock_finished":reveal_when_host_finished,"final_render_wait_ms":Time.get_ticks_msec()-host_finished_at if host_finished_at>0 else -1}
	await _save(room+"-02-resumed-complete",board)
	var queue_deadline:=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<queue_deadline:
		var idle: bool=game.faculty.lecture_segment_idle(room,activity)
		classes._update_views()
		await _frame(room,board,teacher)
		if idle and activity.get("question_board_queue",[]).is_empty() and not activity.get("question_board_busy",false) and not State.visual_pending(activity,Time.get_unix_time_from_system()) and board.board_objects.values().all(func(item):return item.visible and is_equal_approx(item.reveal,1.)):break
	var objects:=State.settled_objects(activity.get("lecture_board_note",{}))
	var queue_ok:=check(activity.get("question_board_queue",[]).is_empty() and not activity.get("question_board_busy",false) and not activity.has("question_board_error"),room+": queued contextual board work finishes without error")
	var object_ok:=check(objects.size()==2 and objects.any(func(item):return item.id=="native_loop" and item.get("highlighted",false)) and objects.any(func(item):return item.id=="native_connection"),room+": clarification highlights the stable original ID and adds its connection")
	var canvas_ok:=check(board.board_objects.size()==2 and board.board_objects.values().all(func(item):return item.visible and is_equal_approx(item.reveal,1.)),room+": both completed objects persist on the physical canvas")
	check(route_collision_samples==0,room+": contextual edit approach also clears actual room collision bodies")
	await _save(room+"-03-contextual-edit",board)
	if room=="ac_lab" and queue_ok and object_ok and canvas_ok:
		classes._capture_classroom_debug();classes._toggle_debug()
		var inspector: Window=classes.debug_inspector
		if check(is_instance_valid(inspector) and inspector.visible,"Actual host debug inspector opens on the completed lab state"):
			inspector.tab_view.current_tab=6
			classes._capture_classroom_debug()
			for frame in 2:await process_frame
			await RenderingServer.frame_post_draw
			check(inspector.get_texture().get_image().save_png(output+"/ac_lab-04-host-inspector.png")==OK,"Save actual native host whiteboard inspector")
			classes._toggle_debug()
	var marker:=_error_summary(sampled_errors)
	var ink_summary:=_error_summary(sampled_ink_errors)
	check(marker.samples>=5 and marker.median_m<=.025 and marker.p95_m<=.06 and marker.max_m<=.18,room+": physical marker follows the board target within measured tolerance")
	check(ink_summary.samples>=5 and ink_summary.p95_m<=.06 and ink_summary.max_m<=.18,room+": marker stays near the actual last rendered ink point")
	check(int(stroke_sample_counts.get("native_loop",0))>=3 and int(stroke_sample_counts.get("native_connection",0))>=3,room+": marker tracking is observed on both the original stroke and later contextual drawing")
	var result:={"room":room,"passed":failures.size()==failures_before,"course":course,"teacher":activity.teacher,"board_normal":normal,"walk_samples":route_walk_samples,"moving_route_samples":route_motion_samples,"collision_samples":route_collision_samples,"marker":marker,"rendered_ink":ink_summary,"stroke_samples":stroke_sample_counts.duplicate(),"persistent_objects":objects.size(),"question_pause_resume":pause_ok and frozen_ok and resume_ok and stationary_ok,"resume_continuity":continuity,"render_completion":render_completion,"queued_contextual_edit":queue_ok and object_ok and canvas_ok,"samples":sample_rows.duplicate(true)}
	rooms.append(result)
	print("LAB_NATIVE_ROOM ",JSON.stringify(result))
	_save_report()
	return failures.size()==failures_before

func _error_summary(values: Array[float]) -> Dictionary:
	var sorted:=values.duplicate();sorted.sort()
	return {"samples":sorted.size(),"median_m":sorted[sorted.size()/2] if not sorted.is_empty() else -1.,"p95_m":sorted[floori(sorted.size()*.95)] if not sorted.is_empty() else -1.,"max_m":sorted.back() if not sorted.is_empty() else -1.}

func _save_report() -> void:
	var report:={"passed":failures.is_empty() and rooms.size()==2,"checks":checks,"failures":failures,"route_diagnostics":route_failures,"rooms":rooms,"scene":"Main.tscn","renderer":"Native OpenGL compatibility","scope":"Actual lab startup, mounted board and collisions, instructor walking, progressive marker/ink alignment, question pause/resume and contextual queue execution.","limitations":["Deterministic local drawing commands; no live AI response quality measured.","Singleplayer scene; multiplayer transport is tested separately.","No performance optimization or benchmark performed."]}
	var file:=FileAccess.open(output+"/lab-teaching-native.json",FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(report,"  "));file.close()

func run() -> void:
	create_timer(290.).timeout.connect(func():check(false,"Native lab verification timed out");_save_report();quit(1))
	output=OS.get_environment("LABVOLT_TEACHING_OUTPUT")
	if output.is_empty():output=ProjectSettings.globalize_path("user://lab-teaching-native")
	if not check(DirAccess.make_dir_recursive_absolute(output)==OK,"Writable native evidence destination"):quit(1);return
	DisplayServer.window_set_size(Vector2i(1440,900))
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for frame in 4:await process_frame
	game.front.entered();game.player.set_physics_process(false)
	game.ui.graphics_controller.preset("Low")
	game.host_openai.enabled=false
	game.client_preferences.values.teacher_speech=false;game.client_preferences.values.teacher_subtitles=true
	game.session.roster[1]={"name":"Native lab verification"}
	if not game.school.identities.has(1):game.school._identify(1,game.school.local_identity)
	var mount_deadline:=Time.get_ticks_msec()+10000
	while Time.get_ticks_msec()<mount_deadline and not (_mounted("ac_lab") and _mounted("dc_lab")):await process_frame
	if not check(_mounted("ac_lab") and _mounted("dc_lab"),"Both physical lab boards mount through normal post-entry synchronization"):_save_report();quit(1);return
	game.school_world.refresh()
	check(game.school_world.whiteboard.visible and game.school_world.whiteboard_panel.visible,"Legacy freeplay displays remain visible before teaching")
	game.lecture_classes.set_process(false);game.school.set_process(false)
	game.faculty.lecture_clock=-100000.
	capture=Camera3D.new();game.add_child(capture);capture.current=true;capture.far=24.
	var dc_ok:=await _verify_room("dc_lab","ETY155")
	var ac_ok:=await _verify_room("ac_lab","ELM253")
	var ok:=ac_ok and dc_ok
	game.lecture_classes._reset();game.lecture_classes._update_views();game.school_world.refresh()
	check(game.school_world.whiteboard.visible and game.school_world.whiteboard_panel.visible,"Legacy freeplay displays return after the room class ends")
	_save_report()
	game.queue_free();await process_frame
	if ok and failures.is_empty():print("LAB_TEACHING_NATIVE PASS")
	quit(0 if ok and failures.is_empty() else 1)
