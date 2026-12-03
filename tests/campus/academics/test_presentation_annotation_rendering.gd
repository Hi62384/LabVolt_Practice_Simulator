extends SceneTree
## Actual faculty action compilation, physical glyph paths, mounted TeachingBoard
## and prepared renderer. Route timing is controlled; Main verifies real walking.
## Optional LABVOLT_ANNOTATION_RENDER_OUTPUT captures native seated/board images.
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
const Layout=preload("res://scripts/campus/academics/board_layout.gd")
const Commands=preload("res://scripts/campus/academics/board_commands.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Arm=preload("res://scripts/campus/facilities/arm_bend.gd")
const ROOM:="elm253_lecture"
class Classes extends Node:
	func _now() -> float:return Time.get_unix_time_from_system()
	func lecture_paused(_room: String) -> bool:return false
class School extends Node:
	var activity: Dictionary={}
class Game extends Node:
	var lecture_classes:=Classes.new()
	var school:=School.new()
	var session:={"online":false}
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var owned: Dictionary={}
	var board: Node3D
	var anchor: Node3D
	var region: Rect2
	var published: Array=[]
	var events: Array=[]
	var gestures: Array=[]
	var reject_route:=false
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _lecture_host_state(_room: String) -> Dictionary:return owned
	func _ai_activity(_room: String) -> Dictionary:return owned
	func _lecture_stroke_board(_room: String) -> Node:return board
	func _model_for_room(_room: String,_id: String) -> Node3D:return anchor
	func lesson_question_active(_room: String) -> bool:return false
	func _hand_hold_active(_room: String) -> bool:return false
	func _lecture_recording_pending(_room: String) -> bool:return false
	func _character_gesture(_room: String,_model: Node3D,_mood: String,_answer: bool,gesture: String="",point: Vector3=Vector3.INF) -> void:gestures.append({"gesture":gesture,"point":point})
	func _debug_event(_room: String,kind: String,data: Dictionary) -> void:events.append({"kind":kind,"data":data})
	func _publish_lecture_display(_room: String,state: Dictionary) -> void:
		var slide:=State.visible_slide(state,0)
		board.show_board_note(state.get("lecture_board_note",{}))
		board.show_presentation_slide(slide)
		published.append({"note":state.get("lecture_board_note",{}).duplicate(true),"slide":slide.duplicate(false)})
	func _write_lesson_note(_room: String,_id: String,key: String,state: Dictionary,segment: int,action: Dictionary,_formal: bool) -> Vector3:
		if reject_route:return Vector3.INF
		var command:=action.duplicate(false);command.board_region=region
		var note:=State.prepare_note(state.get("lecture_board_note",{}),key,segment,command,Time.get_unix_time_from_system())
		if note.is_empty():return Vector3.INF
		note.duration=.12;note.finish_at=Time.get_unix_time_from_system()+.12
		state.lecture_board_note=note
		_publish_lecture_display(ROOM,state)
		return board.initial_stroke_target(note)
var checks:=0
var failures: Array[String]=[]
var output:=""
var board: Node3D
var faculty: Faculty
var activity: Dictionary={}
var captures: Array=[]
var first_week_targets:=0
var teacher_regions: Dictionary={}
func _initialize() -> void:run.call_deferred()
func check(condition: bool,message: String) -> bool:
	checks+=1
	if not condition:failures.append(message);printerr(message)
	return condition
func box(parent: Node,point: Vector3,extent: Vector3,color: Color) -> void:
	var mesh:=MeshInstance3D.new();var shape:=BoxMesh.new();shape.size=extent;mesh.mesh=shape
	var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=.95
	mesh.material_override=material;mesh.position=point;parent.add_child(mesh)
func capture(label: String) -> void:
	if output.is_empty():return
	for index in 5:await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+"/"+label+"-seated.png")==OK,"Seated capture failed")
	check(board.viewport.get_texture().get_image().save_png(output+"/"+label+"-board.png")==OK,"Physical ink capture failed")
	captures.append({"name":label,"beat":activity.lecture_presentation_slide.beat_index,"text":activity.lecture_board_note.get("text",""),"handwritten_ids":State.visible_slide(activity,0).handwritten_ids,"visible_ink":board.board_objects.keys().filter(func(id):return board.board_objects[id].visible),"history_objects":activity.lecture_board_note.get("objects",[]).size()})
func run() -> void:
	output=OS.get_environment("LABVOLT_ANNOTATION_RENDER_OUTPUT")
	if not output.is_empty():
		if not check(DisplayServer.get_name()!="headless","Capture mode requires native rendering"):quit(1);return
		DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(1280,720)
	var world:=Node3D.new();root.add_child(world)
	var environment:=WorldEnvironment.new();var settings:=Environment.new()
	settings.background_mode=Environment.BG_COLOR;settings.background_color=Color("c5d2dc")
	settings.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;settings.ambient_light_color=Color.WHITE;settings.ambient_light_energy=.8
	environment.environment=settings;world.add_child(environment)
	var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-35,-30,0);light.light_energy=.7;world.add_child(light)
	box(world,Vector3(0,1.9,-.14),Vector3(12,4,.16),Color("d8e0e4"))
	box(world,Vector3(0,0,3),Vector3(12,.06,10),Color("76818c"))
	box(world,Vector3(0,2.18,-.025),Vector3(5.83,2.68,.10),Color("243b4b"))
	box(world,Vector3(0,2.18,.035),Vector3(5.7,2.55,.04),Color("f5f6f1"))
	board=Board.new();world.add_child(board)
	board.mount_on_whiteboard(Vector3(0,2.18,.06),Vector3.BACK,Vector2(5.7,2.55));board.set_room_active(true)
	var camera:=Camera3D.new();camera.fov=60.;world.add_child(camera);camera.current=true
	camera.position=Vector3(.7,1.35,6.5);camera.look_at(Vector3(0,2.05,0))
	var game:=Game.new();root.add_child(game);game.add_child(game.school);game.add_child(game.lecture_classes)
	faculty=Faculty.new();faculty.game=game;world.add_child(faculty);faculty.board=board
	faculty.anchor=faculty._make_model("dr_volts");world.add_child(faculty.anchor);faculty.anchor.hide()
	var arm: Node3D=faculty.anchor.get_node("Body/ArmR")
	var hand:=Arm.hand_for(arm)
	var reach: float=arm.global_basis.y.length()*((absf(hand.position.y) if is_instance_valid(hand) else .48)+.09)
	faculty.region=board.reachable_ink_region(arm.global_position,reach)
	teacher_regions.dr_volts=faculty.region
	var bro:=faculty._make_model("mr_bro");world.add_child(bro);bro.hide()
	var bro_arm: Node3D=bro.get_node("Body/ArmR");var bro_hand:=Arm.hand_for(bro_arm)
	var bro_reach: float=bro_arm.global_basis.y.length()*((absf(bro_hand.position.y) if is_instance_valid(bro_hand) else .48)+.09)
	teacher_regions.mr_bro=board.reachable_ink_region(bro_arm.global_position,bro_reach)
	var requirements: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/campus/curricula/lecture_requirements.json"))
	var source:=str(requirements.segments["ELM253:1:predict"].application)
	var fact:={"id":"application","kind":"example","title":"Applying electrical prediction","text":source}
	var slide:=Slides.build({"index":0,"title":fact.title,"trusted_facts":[fact]},{"concept_ids":[fact.id],"method":"work_example","narration":source,"teacher_id":"dr_volts"})
	if not check(slide.get("ok",false),"Actual worked fallback rejected source: "+str(slide.get("errors",[]))):quit(1);return
	slide.id="actual-worked-annotations";slide.segment=0
	activity={"id":"annotation-class","teacher":"dr_volts","phase":"lesson","_lecture_generation":1,"lecture_segment":0}
	faculty.owned=activity;game.school.activity=activity
	Visuals.prepare_presentation(activity,slide,Time.get_unix_time_from_system())
	var previous_ids: Array=[]
	for index in slide.beats.size():
		Visuals.apply_presentation_beat(activity,index,Time.get_unix_time_from_system())
		faculty._publish_lecture_display(ROOM,activity)
		for id in previous_ids:check(not board.board_objects.has(id),"Stage-only checkpoint retained earlier ink: "+str(id))
		var current: Dictionary=activity.lecture_presentation_slide
		var beat: Dictionary=current.beats[index]
		var action: Dictionary=beat.get("teacher_action",{})
		if action.get("op","")!="write":
			check(State.visible_slide(activity,0).handwritten_ids.is_empty(),"A spoken-only beat reserved a handwriting region")
			await faculty._perform_presentation_teacher_action(ROOM,activity,current,beat,index)
			continue
		check(str(action.target) in State.visible_slide(activity,0).handwritten_ids,"Printed target leaked before the teacher began writing")
		var first_publication:=faculty.published.size()
		await faculty._perform_presentation_teacher_action(ROOM,activity,current,beat,index)
		if not check(activity.get("presentation_teacher_action_results",{}).get(index,{}).get("succeeded",false),"Actual mounted-board write failed at stage "+str(index)+" region="+str(faculty.region)+" target="+str(current.references[beat.teacher_action.target].rect)):
			continue
		var note: Dictionary=activity.lecture_board_note
		var id:=str(note.active_id)
		var item: Dictionary=note.objects.back()
		check(item.get("presentation_stage",-1)==index and item.get("presentation_targets",[])==[beat.teacher_action.target],"Stage/target ownership missing from actual glyph object")
		check(note.objects.size()==1,"Retired stage ink still occupies the live document")
		check(board.board_objects[id].visible and board.board_objects[id].reveal==1.,"Current physical glyph paths are absent or unfinished")
		var target: Dictionary={}
		for element: Dictionary in current.elements:
			if element.id==beat.teacher_action.target:target=element;break
		check(not board.automatic_slide_view._text_shown(target),"Prepared glyphs remained under the actual handwriting")
		check(target.rect.grow(3.).encloses(Layout.ink_bounds(item.paths,item.position,0.)),"Handwriting escaped its owned reference region")
		check(faculty.region.encloses(Layout.ink_bounds(item.paths,item.position,0.)),"Actual Dr Volts shoulder cannot reach the written geometry")
		var first: Dictionary=faculty.published[first_publication]
		check(first.slide.handwritten_ids==[str(target.id)] and first.note.objects.back().get("presentation_replaces","")==str(target.id),"First stroke publication exposed duplicate prepared text or unowned ink")
		previous_ids.append(id)
		if index<2:await capture("worked-stage-"+str(index))
	# Check every default first-week write from the four actual course sources
	# against each authored teacher's reach. No instruction is replaced with a
	# permissive short surrogate, and the complete text must produce glyphs.
	for course in ["ELM253","ETY155","MTH147","DGS266"]:
		var lesson:=Sources.build({"title":course,"kind":"lecture"},{"course_id":course,"week":1,"kind":"lecture"})
		for source_fact: Dictionary in lesson.facts:
			var method:="work_example" if source_fact.get("kind","")=="example" else "derive_formula" if source_fact.get("kind","")=="formula" else "explain"
			var prepared:=Slides.build({"index":0,"title":source_fact.title,"trusted_facts":[source_fact]},{"concept_ids":[source_fact.id],"method":method,"narration":source_fact.text})
			if not check(prepared.get("ok",false),"Actual first-week source did not prepare: "+str(source_fact.id)+" "+str(prepared.get("errors",[]))):continue
			for beat: Dictionary in prepared.beats:
				var action: Dictionary=beat.get("teacher_action",{})
				if action.get("op","")!="write" or not str(action.get("text","")).is_empty():continue
				var target: Dictionary={}
				for element: Dictionary in prepared.elements:
					if str(element.id)==str(action.target):target=element;break
				if target.is_empty():continue
				first_week_targets+=1
				for teacher: String in teacher_regions:
					var command:={"op":"draw","id":"reach-check","text":target.text,"position":[target.rect.get_center().x,target.rect.get_center().y]}
					var written:=Commands.compile([],command,0,teacher_regions[teacher],[],target.rect)
					check(written.has("item") and not written.item.paths.is_empty() and written.item.text==target.text,"Default source handwriting failed: "+teacher+" "+str(source_fact.id)+" "+str(action.target)+" text="+str(target.text))
	check(first_week_targets>0,"First-week physical geometry sweep did not cover actual worked targets")
	if not activity.get("lecture_board_note",{}).get("objects",[]).is_empty():
		var note: Dictionary=activity.lecture_board_note
		var target_id:=str(note.objects.back().presentation_replaces)
		var active_object: Dictionary=note.objects.back()
		active_object.presentation_failed=true;note.annotation_revision=int(note.get("annotation_revision",0))+1
		faculty._publish_lecture_display(ROOM,activity)
		check(not board.board_objects[str(note.active_id)].visible and target_id not in board.automatic_slide_view.document.handwritten_ids and note.objects.size()==1,"Failed stroke did not restore prepared text while retaining current-stage ink")
		active_object.erase("presentation_failed");note.annotation_revision+=1
		faculty._publish_lecture_display(ROOM,activity)
		var erase:=State.prepare_note(note,"render-erase",0,{"type":"erase_board","object_ids":[str(note.active_id)]},Time.get_unix_time_from_system())
		erase.finish_at=Time.get_unix_time_from_system()-1.;activity.lecture_board_note=erase
		faculty._publish_lecture_display(ROOM,activity)
		check(target_id not in board.automatic_slide_view.document.handwritten_ids and board.board_objects[str(note.active_id)].reveal==0.,"Completed owned erasure left prepared text hidden or old physical glyphs visible")
	# An unsuccessful route preserves the printed target, while historical ink
	# remains available but hidden under the new presentation identity.
	var failed:=Slides.compile({"title":"Route failure preserves source","elements":[{"id":"given","kind":"equation","text":"I = 2 A"}],"beats":[{"id":"write","narration":"Retain the current result.","focus_ids":["given"],"reveal_ids":["given"],"teacher_action":{"op":"write","target":"given"}}]},0)
	failed.id="unreachable-route";failed.segment=0
	Visuals.prepare_presentation(activity,failed,Time.get_unix_time_from_system());Visuals.apply_presentation_beat(activity,0,Time.get_unix_time_from_system())
	faculty.reject_route=true;faculty._publish_lecture_display(ROOM,activity)
	check(State.visible_slide(activity,0).handwritten_ids==["given"],"The pending write appeared as completed printed text")
	await faculty._perform_presentation_teacher_action(ROOM,activity,activity.lecture_presentation_slide,failed.beats[0],0)
	check(State.visible_slide(activity,0).handwritten_ids.is_empty() and board.automatic_slide_view._text_shown(failed.elements[0]),"Failed route hid source text")
	for id in previous_ids:check(not board.board_objects.has(id) or not board.board_objects[id].visible,"A different slide retained old presentation ink")
	var fraction:=Slides.compile({"title":"Refer to the written fraction","elements":[{"id":"ratio","kind":"equation","text":"I = V / R","persistent":true}],"beats":[
		{"id":"write","narration":"Write current as voltage divided by resistance.","focus_ids":["ratio"],"reveal_ids":["ratio"],"teacher_action":{"op":"write","target":"ratio"}},
		{"id":"point","narration":"Point to voltage in the numerator.","focus_ids":["ratio.V"],"teacher_action":{"op":"point","target":"ratio.V"}},
		{"id":"circle","narration":"Circle resistance in the denominator.","focus_ids":["ratio.R"],"teacher_action":{"op":"circle","target":"ratio.R"}}]},0)
	check(fraction.get("ok",false),"Written fraction reference fixture did not compile")
	fraction.id="written-fraction";fraction.segment=0
	activity.lecture_board_note={};activity.presentation_teacher_action_results={};faculty.reject_route=false
	Visuals.prepare_presentation(activity,fraction,Time.get_unix_time_from_system())
	for index in fraction.beats.size():
		Visuals.apply_presentation_beat(activity,index,Time.get_unix_time_from_system());faculty._publish_lecture_display(ROOM,activity)
		await faculty._perform_presentation_teacher_action(ROOM,activity,activity.lecture_presentation_slide,fraction.beats[index],index)
		if index==1:
			var numerator:=State.presentation_reference(activity.lecture_board_note,activity.lecture_presentation_slide,"ratio.V",Time.get_unix_time_from_system())
			var expected: Vector3=board.to_global(board.physical_trace_local_position(numerator.rect.get_center()-State.TRACE_ORIGIN))
			check(numerator.get("exact",false) and faculty.gestures.back().gesture=="point" and faculty.gestures.back().point.is_equal_approx(expected),"Point gesture missed the actual written numerator glyph")
			check(numerator.rect.get_center().distance_to(fraction.references["ratio.V"].rect.get_center())>30.,"Fraction fixture did not distinguish handwritten and prepared token positions")
	var denominator:=State.presentation_reference(activity.lecture_board_note,activity.lecture_presentation_slide,"ratio.R",Time.get_unix_time_from_system())
	var ring: Dictionary=activity.lecture_board_note.objects.back()
	check(activity.presentation_teacher_action_results.get(2,{}).get("succeeded",false) and activity.presentation_teacher_action_results[2].get("reference_exact",false),"Circle action did not complete with an exact written reference")
	check(Layout.ink_bounds(ring.paths,ring.position,0.).is_equal_approx(denominator.rect.grow(8.)),"Physical circle surrounds the prepared font position instead of the written denominator")
	check(board.automatic_slide_view.document.handwritten_reference_rects["ratio.R"]==denominator.rect,"Prepared renderer highlight did not reconstruct physical denominator bounds")
	var mapped: Dictionary=activity.lecture_board_note.objects[0].presentation_reference_rects
	var numerator_bounds: Rect2=mapped["ratio.V"]
	mapped.erase("ratio.V")
	Visuals.apply_presentation_beat(activity,1,Time.get_unix_time_from_system())
	await faculty._perform_presentation_teacher_action(ROOM,activity,activity.lecture_presentation_slide,fraction.beats[1],1)
	check(faculty.events.any(func(event):return event.kind=="presentation_reference_fallback" and event.data.target=="ratio.V" and not event.data.exact),"A missing written token silently claimed precise targeting")
	mapped["ratio.V"]=numerator_bounds;activity.lecture_board_note.annotation_revision=int(activity.lecture_board_note.get("annotation_revision",0))+1
	Visuals.apply_presentation_beat(activity,2,Time.get_unix_time_from_system());faculty._publish_lecture_display(ROOM,activity)
	await capture("written-fraction-denominator")
	if not output.is_empty():
		var file:=FileAccess.open(output+"/annotation-render.json",FileAccess.WRITE)
		file.store_string(JSON.stringify({"scope":"Production faculty action compiler, physical board glyphs and prepared renderer; controlled route/stroke timing; actual Dr Volts and Mr Bro model reach","source":source,"complete_narration":slide.narration,"reachable_regions":teacher_regions,"first_week_targets":first_week_targets,"checks":checks,"failures":failures,"captures":captures},"\t"));file.close()
	print("PRESENTATION_ANNOTATION_RENDERING "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks)+" stages="+str(slide.beats.size())+" first_week_targets="+str(first_week_targets))
	world.queue_free();game.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
