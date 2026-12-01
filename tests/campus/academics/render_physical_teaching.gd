extends SceneTree
## Native, real Main scene and authored instructor rig. No OpenAI calls.
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
var game: Node
var room:="ety155_lecture"
var output:=""
var capture: Camera3D
var errors: Array[float]=[]
var erase_errors: Array[float]=[]
var measurements: Array[Dictionary]=[]
var contact_errors: Array[float]=[]
var lifted_errors: Array[float]=[]
var erase_contact_errors: Array[float]=[]
var erase_lifted_errors: Array[float]=[]
var ink_contact_errors: Array[float]=[]

func _initialize() -> void:call_deferred("run")

func _physical_board_ready() -> bool:
	for paper: Dictionary in game.school.papers.values():
		if paper.get("classroom_board","")!=room:continue
		var visual: Dictionary=game.school_world.visuals.get(paper.id,{})
		var body: Node3D=visual.get("root")
		var mesh: MeshInstance3D=visual.get("mesh")
		var hit: CollisionShape3D=visual.get("hit")
		return is_instance_valid(body) and body.is_inside_tree() and is_instance_valid(mesh) and mesh.is_inside_tree() and is_instance_valid(hit) and hit.shape!=null and not hit.disabled
	return false

func _save(name: String,board: Node) -> void:
	for index in 3:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(output+"/"+name+".png")==OK)
	assert(board.viewport.get_texture().get_image().save_png(output+"/"+name+"-surface.png")==OK)
	if name in ["01-writing","04-selective-erase"]:
		var original:=capture.global_transform
		var teacher: Node3D=game.faculty.lecture_models[room]
		var focal:=teacher.global_position+Vector3(0,1.25,-.25)
		capture.global_position=focal+Vector3(-1.2,.35,1.8);capture.look_at(focal)
		for frame in 3:await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(output+"/"+name+"-detail.png")==OK)
		capture.global_transform=original

func _sample(board: Node,model: Node3D,seconds: float) -> void:
	var until:=Time.get_ticks_msec()+int(seconds*1000.)
	while Time.get_ticks_msec()<until:
		await process_frame
		await RenderingServer.frame_post_draw
		var marker:=model.find_child("ClassroomEraser" if board.stroke_gesture()=="erase_board" else "ClassroomMarker",true,false) as MeshInstance3D
		if not is_instance_valid(marker) or not marker.visible or board.stroke_gesture().is_empty():continue
		var point: Vector3=board.stroke_target()
		var tip:=marker.to_global(Vector3(0,-(marker.mesh as BoxMesh).size.y*.5,0))
		var error:=tip.distance_to(point)
		var lifted: bool=board.stroke_lifted()
		if board.stroke_gesture()=="erase_board":
			erase_errors.append(error)
			if lifted:erase_lifted_errors.append(error)
			else:erase_contact_errors.append(error)
		else:
			errors.append(error)
			if lifted:lifted_errors.append(error)
			else:contact_errors.append(error)
			if not lifted and is_instance_valid(board.document_target):
				var ink: Control=board.document_target
				var shown: PackedVector2Array=ink.partial_segment if not ink.partial_segment.is_empty() else ink.completed_segments
				if not shown.is_empty():
					var pixel: Vector2=ink.position+shown[-1]
					var visible_end: Vector3=board.to_global(board.physical_trace_local_position(pixel-State.TRACE_ORIGIN))
					ink_contact_errors.append(tip.distance_to(visible_end))
		if measurements.size()<8 or errors.size()%25==0 or tip.distance_to(point)>.06:
			var arm:=marker.get_parent_node_3d()
			measurements.append({"gesture":board.stroke_gesture(),"lifted":lifted,"error":error,"point":point,"tip":tip,"teacher":model.global_position,"shoulder":arm.global_position,"reach":tip.distance_to(arm.global_position),"required":point.distance_to(arm.global_position),"delta":root.get_process_delta_time()})

func _action(activity: Dictionary,action: Dictionary,key: String) -> Vector3:
	game.faculty.ai_stage[room]=key
	return await game.faculty._write_lesson_note(room,str(activity.teacher),key,activity,0,action,false)

func run() -> void:
	create_timer(300.).timeout.connect(func():quit(1))
	output=OS.get_environment("LABVOLT_TEACHING_OUTPUT")
	if output.is_empty():output=ProjectSettings.globalize_path("user://teaching-render")
	assert(DirAccess.make_dir_recursive_absolute(output)==OK)
	DisplayServer.window_set_size(Vector2i(1440,900))
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for index in 4:await process_frame
	game.front.entered()
	# The world authority creates classroom paper and colliders on its normal
	# supply tick after gameplay entry; wait before freezing the school clock.
	var board_deadline:=Time.get_ticks_msec()+5000
	while not _physical_board_ready() and Time.get_ticks_msec()<board_deadline:await process_frame
	assert(_physical_board_ready(),"The physical classroom whiteboard did not mount")
	game.ui.graphics_controller.preset("Low")
	game.session.roster[1]={"name":"Native verification"}
	if not game.school.identities.has(1):game.school._identify(1,game.school.local_identity)
	var classes: Node=game.lecture_classes
	classes.set_process(false);game.school.set_process(false)
	game.faculty.lecture_clock=-100000.
	game.campus.request_room(room)
	var center: Vector3=game.campus.registry.vector(game.campus.registry.get_room(room).center)
	game.player.global_position=center+Vector3(0,0,1)
	game.campus.set_viewer_position(game.player.global_position)
	for index in 3:await physics_frame
	assert(classes._start(room,{"kind":"lecture","course_id":"ETY155","week":3,"difficulty":0})=="")
	assert(classes._sign(1,room)=="")
	var activity: Dictionary=classes.classes[room]
	activity.teacher="mr_phillips"
	activity.phase="lesson";activity.deadline=classes._now()+1000.;activity.ai_teaching=false
	activity.lecture_segment=0
	# Release the validated source curriculum through the real host boundary.
	# Disabling the automatic director keeps these physical actions controlled;
	# it must not fabricate completed instruction to make the display visible.
	assert(game.faculty._curriculum_ready(room,activity,activity.teaching,false))
	assert(activity.has("lecture_curriculum") and not classes._stage(activity).is_empty())
	activity.ai_waiting=true
	classes._publish();classes._update_views();game.faculty._sync_lectures()
	var board: Node3D=classes.signs[room].board
	var teacher: Node3D=game.faculty.lecture_models[room]
	assert(is_instance_valid(teacher) and board.active)
	capture=Camera3D.new();game.add_child(capture);capture.current=true
	capture.far=18.
	capture.global_position=board.global_position+Vector3(0,-.55,6.1)
	capture.look_at(board.global_position+Vector3(0,-.55,0))
	if "notation-only" in OS.get_cmdline_user_args():
		if not await _verify_equations(activity,board,teacher):quit(1);return
		game.queue_free();await process_frame
		print("EQUATION_TEACHING_NATIVE PASS")
		quit(0)
		return
	if "presentation-only" in OS.get_cmdline_user_args():
		if not await _verify_progressive_examples(activity,board,teacher):quit(1);return
		if not await _verify_erase_modes(activity,board,teacher):quit(1);return
		game.queue_free();await process_frame
		print("PROGRESSIVE_PRESENTATIONS_NATIVE PASS")
		quit(0)
		return
	var origin:=teacher.global_position
	await _save("00-classroom",board)
	print("NATIVE_START ",JSON.stringify({"fps":Engine.get_frames_per_second(),"delta":root.get_process_delta_time(),"window":DisplayServer.window_get_size(),"viewport":root.size}))
	var written:=await _action(activity,{"type":"write_board","fact":"Current is measured in amperes. Voltage is measured in volts."},"native-write")
	if not written.is_finite():print("BOARD_ROUTE_FAILURE ",JSON.stringify({"origin":origin,"current":teacher.global_position,"route":game.faculty.classroom_routes.get(room,{}),"paused":classes.lecture_paused(room),"question":game.faculty.lesson_question_active(room),"key":game.faculty.ai_stage.get(room,"")}))
	assert(written.is_finite(),"Instructor could not reach the first physical writing point")
	classes._update_views()
	game.faculty._character_gesture(room,teacher,"steady",false,"write_board",written)
	assert(teacher.global_position.distance_to(origin)>.2)
	await _sample(board,teacher,2.)
	await _save("01-writing",board)
	await _sample(board,teacher,maxf(.1,float(activity.lecture_board_note.finish_at)-Time.get_unix_time_from_system()))
	var first_id: String=activity.lecture_board_note.active_id
	var diagram:={"kind":"netlist","parts":[{"id":"V1","kind":"V","a":"p","b":"n","value":12.},{"id":"R1","kind":"R","a":"p","b":"n","value":1000.}]}
	var paths:=Primitives.diagram_paths(diagram)
	var drawn:=await _action(activity,{"type":"draw_board","fact":"A voltage source across a resistor.","trace":paths[0],"extra_traces":paths.slice(1)},"native-circuit")
	assert(drawn.is_finite(),"Instructor could not reach the circuit region")
	classes._update_views();game.faculty._character_gesture(room,teacher,"steady",false,"write_board",drawn)
	await _sample(board,teacher,2.)
	var now:=Time.get_unix_time_from_system()
	assert(State.set_pause(activity,"native-question",true,now))
	classes._publish();classes._update_views()
	var frozen: Vector3=board.stroke_target()
	await _save("02-drawing-paused",board)
	await create_timer(.6).timeout
	assert(board.stroke_target().is_equal_approx(frozen),"A question must freeze the partial physical drawing")
	assert(State.set_pause(activity,"native-question",false,Time.get_unix_time_from_system()))
	classes._publish();classes._update_views()
	game.faculty._character_gesture(room,teacher,"steady",false,"write_board",drawn)
	await _sample(board,teacher,maxf(.1,float(activity.lecture_board_note.finish_at)-Time.get_unix_time_from_system()))
	await _save("03-cumulative-board",board)
	var erased:=await _action(activity,{"type":"erase_board","object_ids":[first_id]},"native-selective-erase")
	assert(erased.is_finite())
	classes._update_views();game.faculty._character_gesture(room,teacher,"steady",false,"erase_board",erased)
	await _sample(board,teacher,.8)
	await _save("04-selective-erase",board)
	await _sample(board,teacher,maxf(.1,float(activity.lecture_board_note.finish_at)-Time.get_unix_time_from_system()))
	assert(State.settled_objects(activity.lecture_board_note).size()==1)
	activity.lecture_presentation_slide=State.slide_for({"title":"Circuit quantities","diagram":diagram},{"type":"static_slide","id":"native-slide","fact":"Current flows between connected nodes. The source provides voltage across the resistor. Read the matching node labels before calculating current.","slide_template":"diagram_explanation"})
	activity.lecture_presentation_slide.segment=0
	classes.signs[room].lesson_key="";classes._publish();classes._update_views()
	await _save("05-static-presentation",board)
	activity.erase("lecture_presentation_slide");classes.signs[room].lesson_key="";classes._publish();classes._update_views()
	errors.sort()
	erase_errors.sort()
	var performance:=await _benchmark(board,teacher,activity)
	var result:={"scene":"Main.tscn","renderer":"OpenGL compatibility, software Mesa","provider":"none; deterministic local classroom actions","teacher":activity.teacher,"marker_samples":errors.size(),"marker_error_median_m":errors[errors.size()/2] if not errors.is_empty() else -1.,"marker_error_p95_m":errors[mini(errors.size()-1,floori(errors.size()*.95))] if not errors.is_empty() else -1.,"marker_error_max_m":errors.back() if not errors.is_empty() else -1.,"snapshot_bytes":var_to_bytes(activity.lecture_board_note).size(),"performance":performance}
	result.performance_scope="caller_and_render includes board clipping, deferred stroke pose, faculty processing and the whole native frame; caller_cpu measures synchronous dispatch only"
	result.eraser_samples=erase_errors.size();result.eraser_error_p95_m=erase_errors[floori(erase_errors.size()*.95)] if not erase_errors.is_empty() else -1.
	var file:=FileAccess.open(output+"/physical-teaching.json",FileAccess.WRITE);file.store_string(JSON.stringify(result,"  "));file.close()
	file=FileAccess.open(output+"/marker-samples.json",FileAccess.WRITE);file.store_string(JSON.stringify(measurements,"  "));file.close()
	print("PHYSICAL_TEACHING_NATIVE ",JSON.stringify(result))
	assert(not errors.is_empty(),"No marker positions were sampled")
	if result.marker_error_median_m>.025 or result.marker_error_p95_m>.06 or result.marker_error_max_m>.18 or erase_errors.is_empty() or result.eraser_error_p95_m>.08:
		push_error("Physical board tracking exceeded its measured visual tolerance.");quit(1);return
	assert(result.marker_error_median_m<=.025 and result.marker_error_p95_m<=.06 and result.marker_error_max_m<=.18,"Physical marker does not follow the displayed ink within visual tolerance")
	assert(not erase_errors.is_empty() and result.eraser_error_p95_m<=.08,"Physical eraser does not follow the disappearing ink within visual tolerance")
	game.queue_free();await process_frame
	print("PHYSICAL_TEACHING_RENDER PASS")
	quit(0)

func _verify_progressive_examples(activity: Dictionary,board: Node3D,teacher: Node3D) -> bool:
	var classes: Node=game.lecture_classes
	var selected:={"type":"work_example","executor":"work_example","fact":"I = 12 / 6 = 2 A."}
	var physical:=State.presentation_action(selected,true)
	assert(physical.type=="write_board")
	var point:=await _action(activity,physical,"native-worked-calculation")
	if not point.is_finite():
		print("NATIVE_WORKED_ROUTE_FAILURE ",JSON.stringify({"teacher":teacher.global_position,"route":game.faculty.classroom_routes.get(room,{}),"paused":classes.lecture_paused(room),"question":game.faculty.lesson_question_active(room)}))
		push_error("A short worked example could not reach the physical board")
		return false
	assert(game.faculty.classroom_routes.get(room,{}).get("phase","")=="hold","Accepted writing approach is still competing with stroke motion")
	classes._update_views();game.faculty._character_gesture(room,teacher,"steady",false,"write_board",point)
	await _sample(board,teacher,1.25)
	await _save("06-worked-calculation-writing",board)
	await _sample(board,teacher,maxf(.1,float(activity.lecture_board_note.finish_at)-Time.get_unix_time_from_system()))
	assert(activity.lecture_board_note.text==selected.fact,"The physical calculation was truncated")
	var text:="First identify the potential difference of 12 volts. The resistor has a resistance of 6 ohms. Divide voltage by resistance to obtain current in amperes. Final calculation: I = 12 / 6 = 2 A."
	selected.fact=text
	var display:=State.presentation_action(selected,true)
	assert(display.type=="static_slide")
	var slide:=State.slide_for({"title":"Calculate current","math":"12/6"},display)
	slide.id="native-progressive-worked";slide.segment=0
	activity.lecture_presentation_slide=slide
	classes._publish();classes._update_views()
	var seen: Dictionary={int(board.slide_page):true}
	await create_timer(.75).timeout
	game.faculty.ai_busy[1]=room;game.faculty._sync_board_interruptions();classes._update_views()
	assert(slide.has("paused_at"),"The actual faculty question guard failed to pause the slide")
	var frozen_page: int=board.slide_page
	var frozen_characters: int=board.slide_reveal_text.visible_characters
	await _save("07-worked-calculation-paused",board)
	await create_timer(1.2).timeout
	classes._update_views()
	assert(board.slide_page==frozen_page and board.slide_reveal_text.visible_characters==frozen_characters,"A native question exposed unfinished calculations")
	game.faculty.ai_busy.erase(1);game.faculty._sync_board_interruptions();classes._update_views()
	assert(not slide.has("paused_at") and board.slide_page==frozen_page)
	while Time.get_unix_time_from_system()<float(slide.finish_at):
		await process_frame
		classes._update_views()
		var page: int=board.slide_page
		if not seen.has(page):
			seen[page]=true
			await _save("08-worked-calculation-page-"+str(page+1),board)
	for frame in 3:await process_frame
	classes._update_views()
	await _save("09-worked-calculation-complete",board)
	errors.sort()
	var result:={"scene":"Main.tscn","renderer":"OpenGL compatibility, software Mesa","provider":"none; controlled trusted calculation and faculty question reservation","teacher":activity.teacher,"pages":slide.pages.size(),"observed_pages":seen.keys(),"native_question_pause":true,"final_calculation":board.slide_reveal_text.text,"marker_samples":errors.size(),"marker_error_median_m":errors[errors.size()/2] if not errors.is_empty() else -1.,"marker_error_p95_m":errors[floori(errors.size()*.95)] if not errors.is_empty() else -1.,"marker_error_max_m":errors.back() if not errors.is_empty() else -1.}
	result.pause_page=frozen_page;result.pause_visible_characters=frozen_characters
	result.complete_final_page=board.slide_page==slide.pages.size()-1 and board.slide_reveal_text.visible_characters==board.slide_reveal_text.text.length()
	result.passed=seen.size()==slide.pages.size() and result.complete_final_page and result.final_calculation=="Final calculation: I = 12 / 6 = 2 A." and not errors.is_empty() and result.marker_error_median_m<=.025 and result.marker_error_p95_m<=.06 and result.marker_error_max_m<=.18
	var file:=FileAccess.open(output+"/progressive-presentations-native.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"\t"));file.close()
	file=FileAccess.open(output+"/marker-samples.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(measurements,"\t"));file.close()
	print("PROGRESSIVE_PRESENTATIONS_NATIVE ",JSON.stringify(result))
	if not result.passed:push_error("Native worked-example page delivery or marker alignment failed; detailed metrics and captures were preserved")
	return bool(result.passed)

func _physical_cycle(activity: Dictionary,board: Node3D,teacher: Node3D,action: Dictionary,key: String,capture_name: String="") -> bool:
	var point:=await _action(activity,action,key)
	if not point.is_finite():push_error("Native physical route failed: "+key);return false
	if game.faculty.classroom_routes.get(room,{}).get("key","")=="board:"+key:
		assert(game.faculty.classroom_routes[room].phase=="hold","Accepted physical approach retained moving waypoints")
	game.lecture_classes._update_views()
	game.faculty._character_gesture(room,teacher,"steady",false,"erase_board" if action.type=="erase_board" else "write_board",point)
	if not capture_name.is_empty():
		var until_capture:=.7
		if action.get("erase_all",false):until_capture=float(activity.lecture_board_note.phases[0].seconds)+float(activity.lecture_board_note.phases[1].seconds)*.5
		await _sample(board,teacher,until_capture)
		await _save(capture_name,board)
	await _sample(board,teacher,maxf(.1,float(activity.lecture_board_note.finish_at)-Time.get_unix_time_from_system()))
	return true

func _error_summary(values: Array[float]) -> Dictionary:
	var sorted:=values.duplicate();sorted.sort()
	return {"samples":sorted.size(),"median_m":sorted[sorted.size()/2] if not sorted.is_empty() else -1.,"p95_m":sorted[floori(sorted.size()*.95)] if not sorted.is_empty() else -1.,"max_m":sorted.back() if not sorted.is_empty() else -1.}

func _verify_erase_modes(activity: Dictionary,board: Node3D,teacher: Node3D) -> bool:
	errors.clear();erase_errors.clear();contact_errors.clear();lifted_errors.clear();erase_contact_errors.clear();erase_lifted_errors.clear();measurements.clear()
	activity.erase("lecture_presentation_slide")
	game.lecture_classes.signs[room].lesson_key="";game.lecture_classes._update_views()
	if not await _physical_cycle(activity,board,teacher,{"type":"write_board","fact":"V = 12"},"native-region-second"):return false
	var objects:=State.settled_objects(activity.lecture_board_note)
	var first: Dictionary=objects[0];var retained: Dictionary=objects[1]
	var region:=Rect2(first.position-first.size*.5+Vector2.ONE,first.size-Vector2(2,2))
	if not await _physical_cycle(activity,board,teacher,{"type":"erase_board","region":region},"native-region-erase","10-region-erasing"):return false
	var remaining:=State.settled_objects(activity.lecture_board_note)
	var region_passed: bool=remaining.size()==1 and remaining[0].id==retained.id and board.board_objects[retained.id].reveal==1.
	await _save("11-region-retained-equation",board)
	if not await _physical_cycle(activity,board,teacher,{"type":"write_board","fact":"R = 6"},"native-region-refill"):return false
	if not await _physical_cycle(activity,board,teacher,{"type":"write_board","fact":"P = 24","preserve_object_ids":[retained.id]},"native-replacement"):return false
	var replacement_passed: bool=activity.lecture_board_note.phases.size()==3 and State.settled_objects(activity.lecture_board_note).size()==2 and board.board_objects[retained.id].reveal==1.
	await _save("12-replaced-note-retained-equation",board)
	if not await _physical_cycle(activity,board,teacher,{"type":"erase_board","erase_all":true},"native-whole-erase","13-whole-board-transfer"):return false
	var all_passed: bool=State.settled_objects(activity.lecture_board_note).is_empty() and activity.lecture_board_note.target_ids.size()==2
	for ink in board.board_objects.values():all_passed=all_passed and is_zero_approx(float(ink.reveal))
	await _save("14-whole-board-cleared",board)
	var result:={"scene":"Main.tscn","renderer":"OpenGL compatibility, software Mesa","provider":"none; controlled classroom board commands","region_retained_other_equation":region_passed,"automatic_replacement_retained_protected_equation":replacement_passed,"whole_board_empty":all_passed,"writing_contact":_error_summary(contact_errors),"writing_travel":_error_summary(lifted_errors),"eraser_contact":_error_summary(erase_contact_errors),"eraser_travel":_error_summary(erase_lifted_errors)}
	result.passed=region_passed and replacement_passed and all_passed
	for category in ["writing_contact","writing_travel","eraser_contact","eraser_travel"]:
		var measured: Dictionary=result[category]
		result.passed=result.passed and measured.samples>0 and measured.median_m<=.025 and measured.p95_m<=.06 and measured.max_m<=.18
	result.performance=await _benchmark(board,teacher,activity,activity.lecture_board_note.duplicate(true))
	result.performance_scope="Full caller and native render frame for legacy single-note and structured erasure phases; synchronous dispatch is reported separately. Software Mesa, no GPU performance claim."
	var file:=FileAccess.open(output+"/physical-erasure-native.json",FileAccess.WRITE);file.store_string(JSON.stringify(result,"\t"));file.close()
	file=FileAccess.open(output+"/erasure-marker-samples.json",FileAccess.WRITE);file.store_string(JSON.stringify(measurements,"\t"));file.close()
	print("PHYSICAL_ERASURE_NATIVE ",JSON.stringify(result))
	if not result.passed:push_error("Native region/all erasure, replacement or physical alignment failed; detailed metrics were preserved")
	return bool(result.passed)

func _benchmark(board: Node,teacher: Node3D,activity: Dictionary,document_override: Dictionary={}) -> Dictionary:
	game.faculty.set_process(false)
	var result: Dictionary={}
	var source: Dictionary=activity.lecture_board_note.duplicate(true)
	var trace:=Primitives.symbol("resistor")[0]
	for mode in ["legacy_single_note","structured_two_object_document" if document_override.is_empty() else "structured_phased_erasure"]:
		var note: Dictionary
		if mode=="legacy_single_note":note={"id":"bench-legacy","segment":0,"text":"R = V / I","trace":trace,"extra_traces":[],"duration":100.,"finish_at":Time.get_unix_time_from_system()+100.}
		elif document_override.is_empty():note=State.prepare_note(source,"bench-document",0,{"type":"write_board","fact":"Check the current and resistance before applying Ohm's law."},Time.get_unix_time_from_system())
		else:
			note=document_override.duplicate(true);note.id="bench-phases"
			var scale_time:=100./float(note.duration)
			for phase in note.phases:phase.seconds=float(phase.seconds)*scale_time
			note.duration=100.;note.finish_at=Time.get_unix_time_from_system()+100.
		activity.lecture_board_note=note
		game.faculty.classroom_routes[room]={"key":"board:benchmark","class_id":activity.id,"teacher":activity.teacher,"phase":"hold","until":0,"peer":0,"path":[],"index":0}
		game.faculty._character_gesture(room,teacher,"steady",false,"write_board",board.global_position)
		board.show_board_note(note)
		var cpu: Array[float]=[];var frame: Array[float]=[]
		for index in 90:
			await process_frame
			var start:=Time.get_ticks_usec()
			if mode=="legacy_single_note":board._set_note_ratio(float(index)/89.)
			else:board._set_document_progress(float(index)/89.)
			game.faculty._process(1./60.)
			cpu.append(float(Time.get_ticks_usec()-start)/1000.)
			await RenderingServer.frame_post_draw
			frame.append(float(Time.get_ticks_usec()-start)/1000.)
		cpu.sort();frame.sort()
		result[mode]={"samples":cpu.size(),"caller_cpu_median_ms":cpu[cpu.size()/2],"caller_cpu_p95_ms":cpu[floori(cpu.size()*.95)],"caller_and_render_median_ms":frame[frame.size()/2],"caller_and_render_p95_ms":frame[floori(frame.size()*.95)]}
	game.faculty.set_process(true)
	return result

func _verify_equations(activity: Dictionary,board: Node3D,teacher: Node3D) -> bool:
	var formulas: Array=[]
	for value in ["P = V^2 / R","ω = 2*pi*f"]:
		var first:=formulas.is_empty()
		var key:="native-equation-"+str(formulas.size())
		var point:=await _action(activity,{"type":"write_board","fact":value},key)
		if not point.is_finite():push_error("Instructor could not reach the mathematical writing region");return false
		game.lecture_classes._update_views();game.faculty._character_gesture(room,teacher,"steady",false,"write_board",point)
		var note: Dictionary=activity.lecture_board_note
		var object: Dictionary=note.objects[-1]
		var ink: Control=board.board_objects[str(note.active_id)]
		if object.kind!="equation" or object.paths.is_empty() or ink.get_child_count()!=0:push_error("Native equation still uses a clip widget instead of vector strokes");return false
		var previous_samples:=errors.size()
		await _sample(board,teacher,float(note.duration)*.4)
		if first:
			game.faculty.ai_busy[2]=room;game.faculty._sync_board_interruptions()
			game.lecture_classes._publish();game.lecture_classes._update_views()
			var frozen: PackedVector2Array=ink.completed_segments.duplicate()
			var frozen_partial: PackedVector2Array=ink.partial_segment.duplicate()
			await _save("01-notation-paused",board)
			await create_timer(.5).timeout
			if ink.completed_segments!=frozen or ink.partial_segment!=frozen_partial:push_error("Question revealed unfinished numerator/denominator strokes");return false
			game.faculty.ai_busy.erase(2);game.faculty._sync_board_interruptions()
			game.lecture_classes._publish();game.lecture_classes._update_views()
		await _sample(board,teacher,maxf(.1,float(note.finish_at)-Time.get_unix_time_from_system()))
		var at_deadline:=_notation_end_state(board,ink,note)
		# The final post-draw sample may cross the wall deadline after that
		# frame's Tween update. Give the normal renderer its next frame; never
		# set a reveal value or shorten the host's physical writing duration.
		await process_frame
		await RenderingServer.frame_post_draw
		var completed:=_notation_end_state(board,ink,note)
		if not completed.complete:
			var failure:={"text":value,"at_deadline":at_deadline,"next_rendered_frame":completed}
			var diagnostic:=FileAccess.open(output+"/notation-end-failure.json",FileAccess.WRITE);diagnostic.store_string(JSON.stringify(failure,"\t"));diagnostic.close()
			print("NOTATION_END_FAILURE ",JSON.stringify(failure))
			await _save("notation-incomplete",board)
			push_error("Real-time mathematical writing omitted its final stroke");return false
		formulas.append({"text":value,"duration_seconds":note.duration,"paths":ink.paths.size(),"marker_samples":errors.size()-previous_samples,"at_deadline":at_deadline,"next_rendered_frame":completed})
		await _save("02-fraction-power-complete" if first else "03-greek-frequency-complete",board)
	var result:={"scene":"Main.tscn","renderer":"OpenGL compatibility, software Mesa","provider":"none; controlled correct mathematical relations","formulas":formulas,"native_question_pause":true,"contact":_error_summary(contact_errors),"lifted_travel":_error_summary(lifted_errors),"tip_to_visible_stroke":_error_summary(ink_contact_errors),"snapshot_bytes":var_to_bytes(activity.lecture_board_note).size()}
	result.passed=contact_errors.size()>=10 and ink_contact_errors.size()>=10 and float(result.contact.max_m)<.02 and float(result.tip_to_visible_stroke.max_m)<.02 and formulas.all(func(item):return int(item.marker_samples)>=10)
	result.performance=await _notation_benchmark(board,teacher,activity)
	result.performance_scope="Same P = V^2 / R expression through previous legacy equation clipping and shared vector strokes; full faculty/board/native render caller and synchronous CPU dispatch measured separately. Software Mesa, no hardware-GPU claim."
	var file:=FileAccess.open(output+"/equation-teaching-native.json",FileAccess.WRITE);file.store_string(JSON.stringify(result,"\t"));file.close()
	file=FileAccess.open(output+"/notation-marker-samples.json",FileAccess.WRITE);file.store_string(JSON.stringify(measurements,"\t"));file.close()
	print("EQUATION_TEACHING_NATIVE_RESULT ",JSON.stringify(result))
	if not result.passed:push_error("Native notation failed physical stroke alignment; diagnostics preserved")
	return result.passed

func _notation_end_state(board: Node3D,ink: Control,note: Dictionary) -> Dictionary:
	var expected_points: int=ink.segments.filter(func(segment):return segment.ink).size()*2
	return {"reveal":ink.reveal,"completed_points":ink.completed_segments.size(),"expected_points":expected_points,"partial_points":ink.partial_segment.size(),"endpoint_error_pixels":ink.endpoint.distance_to(ink.paths[-1][-1]),"remaining_seconds":State.remaining(note,Time.get_unix_time_from_system()),"tween_running":is_instance_valid(board.note_tween) and board.note_tween.is_running(),"complete":ink.reveal==1. and ink.partial_segment.is_empty() and ink.completed_segments.size()==expected_points and ink.endpoint==ink.paths[-1][-1]}

func _notation_benchmark(board: Node3D,teacher: Node3D,activity: Dictionary) -> Dictionary:
	game.faculty.set_process(false)
	var result:={}
	var formula:="P = V^2 / R"
	for mode in ["previous_equation_clip","shared_equation_strokes"]:
		var now:=Time.get_unix_time_from_system()
		var note: Dictionary={"id":"notation-benchmark-clip","segment":0,"text":formula,"trace":PackedVector2Array(),"extra_traces":[],"duration":100.,"finish_at":now+100.}
		if mode=="shared_equation_strokes":note=State.prepare_note({},"notation-benchmark-strokes",0,{"type":"write_board","fact":formula},now);note.duration=100.;note.finish_at=now+100.
		activity.lecture_board_note=note
		game.faculty.classroom_routes[room]={"key":"board:notation-benchmark","class_id":activity.id,"teacher":activity.teacher,"phase":"hold","until":0,"peer":0,"path":[],"index":0}
		game.faculty._character_gesture(room,teacher,"steady",false,"write_board",board.global_position)
		board.show_board_note(note)
		var cpu: Array[float]=[];var frame: Array[float]=[]
		for index in 90:
			await process_frame
			var started:=Time.get_ticks_usec()
			if mode=="previous_equation_clip":board._set_note_ratio(float(index)/89.)
			else:board._set_document_progress(float(index)/89.)
			game.faculty._process(1./60.)
			cpu.append(float(Time.get_ticks_usec()-started)/1000.)
			await RenderingServer.frame_post_draw
			frame.append(float(Time.get_ticks_usec()-started)/1000.)
		cpu.sort();frame.sort()
		result[mode]={"samples":90,"caller_cpu_median_ms":cpu[cpu.size()/2],"caller_cpu_p95_ms":cpu[floori(cpu.size()*.95)],"caller_and_render_median_ms":frame[frame.size()/2],"caller_and_render_p95_ms":frame[floori(frame.size()*.95)]}
	game.faculty.set_process(true)
	return result
