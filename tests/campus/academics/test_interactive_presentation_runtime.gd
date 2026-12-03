extends SceneTree
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Renderer=preload("res://scripts/campus/academics/educational_slide_renderer.gd")
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
var failures: Array[String]=[]
func check(value: bool,message: String) -> void:
	if not value:failures.append(message);printerr(message)
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var slide:=Slides.compile(Content.authored({"id":"ac","title":"Alternating current","text":"A sinusoid changes direction."}),0)
	check(slide.ok,"Real AC presentation failed to compile")
	if not slide.ok:quit(1);return
	slide.id="ac-presentation";slide.segment=0
	var writing:={"phase":"lesson"}
	check(Visuals.prepare_presentation(writing,slide,100.),"Annotation fixture did not prepare")
	check(Visuals.apply_presentation_beat(writing,0,100.),"Annotation fixture did not start")
	writing.presentation_annotation_busy=true
	Visuals.advance(writing,104.)
	check(is_zero_approx(writing.presentation_playbacks.demo.clock),"Prepared animation advanced while the teacher wrote its explanation")
	writing.erase("presentation_annotation_busy")
	Visuals.advance(writing,105.)
	check(is_equal_approx(writing.presentation_playbacks.demo.clock,1.),"Animation caught up through the physical annotation pause")
	var activity:={"phase":"lesson","lecture_board_note":{"id":"annotations","objects":[]}}
	check(Visuals.prepare_presentation(activity,slide,100.),"Presentation players were not prepared")
	check(Visuals.apply_presentation_beat(activity,0,100.),"First beat was not activated")
	Visuals.advance(activity,102.)
	var view:=Renderer.new();root.add_child(view)
	view.configure(State.visible_slide(activity,0))
	await process_frame
	check(view.animation_views.has("demo"),"Animation was not embedded beside static material")
	var canvas: Control=view.animation_views.get("demo")
	check(canvas!=null,"Embedded animation canvas missing")
	if canvas!=null:
		check(canvas._is_highlighted("vector") and canvas._is_highlighted("wave"),"A two-object narration beat highlights only its last object")
		var circle_region: Rect2=canvas._highlight_rect(canvas.player.objects.circle)
		check(circle_region.position==Vector2(-105,-105) and circle_region.size==Vector2(210,210),"Centered circle focus misses the circle's left/top edges")
		var wave: Dictionary=canvas.player.objects.wave
		var points: PackedVector2Array=canvas._graph_points(wave,0.,8.)
		check(points.size()>=97,"Sine curve is still a few straight segments")
		check(absf(points[24].y-1.)<.001 and absf(points[72].y+1.)<.001,"Rendered sine samples disagree with peak and trough")
		check(not canvas.show_progress,"Classroom animation shows a playback timer")
		var geometry=preload("res://scripts/procedural_animation/graph_geometry.gd")
		for at: float in [0.,2.,4.,6.,8.]:
			canvas.player.seek(at)
			var tip: Dictionary=canvas.player.objects.projection_point
			var marker: Dictionary=canvas.player.objects.wave_point
			var line: Dictionary=canvas.player.objects.projection_line
			var expected: Vector2=geometry.point(wave,Vector2(at,sin(TAU*at/8.)))
			var actual:=Vector2(canvas.player.property(marker,"x"),canvas.player.property(marker,"y"))
			check(actual.distance_to(expected)<.01,"Wave marker is not at the projected sine value")
			check(absf(canvas.player.property(tip,"y")-actual.y)<.01,"Vector and wave marker have different heights")
			check(absf(canvas.player.property(line,"x")+canvas.player.property(line,"width")-actual.x)<.01,"Projection line misses waveform")
		canvas.player.seek(2.)
		canvas.player.advance(.2)
		var earlier: float=canvas.player.clock
		var sample: Dictionary=State.visible_slide(activity,0).animation_states.demo
		sample.time=2.;sample.revision+=1;sample.highlight="circle"
		check(canvas.show_checkpoint(canvas.sync_key,sample) and is_equal_approx(canvas.player.clock,earlier),"A highlight checkpoint rewound the local animation")
		canvas._process(.016)
		check(canvas.player.clock>earlier,"Drift correction ran the animation backwards")
	check(Visuals.apply(activity,{"op":"pause"},102.),"Prepared animation could not be paused")
	Visuals.advance(activity,105.)
	check(is_equal_approx(activity.presentation_playbacks.demo.clock,2.),"Paused animation advanced")
	check(Visuals.apply(activity,{"op":"seek","value":6.},105.),"Prepared animation could not seek")
	check(Visuals.apply(activity,{"op":"speed","value":.5},105.),"Prepared animation speed could not change")
	view.configure(State.visible_slide(activity,0))
	check(is_same(canvas,view.animation_views.demo),"Playback controls rebuilt the embedded surface")
	check(is_equal_approx(canvas.player.clock,6.) and is_equal_approx(canvas.player.speed,.5),"Small control checkpoint was not applied by renderer")
	check(Visuals.presentation_command(activity,"demo",{"op":"highlight","id":"circle"},105.),"Interactive component highlight failed")
	view.configure(State.visible_slide(activity,0))
	check(canvas._is_highlighted("circle") and not canvas._is_highlighted("wave"),"Prepared focus overrode a direct interactive highlight")
	check(Visuals.apply(activity,{"op":"layout","value":"full"},105.),"Embedded demo could not expand")
	view.configure(State.visible_slide(activity,0))
	check(canvas.size==Slides.CONTENT.size,"Full-board expansion did not use content region")
	check(Visuals.apply(activity,{"op":"layout","value":"right"},105.),"Expanded demo could not restore layout")
	var checkpoint:=Visuals.presentation_checkpoint(activity)
	activity.question_visual_transaction={"phase":"drawing"}
	Visuals.advance(activity,120.,true)
	check(is_equal_approx(activity.presentation_playbacks.demo.clock,6.),"Question advanced original demonstration")
	activity.lecture_board_note={"id":"question-ink","objects":[]}
	check(not Visuals.restore_educational_slide(activity),"Question transaction was prematurely restored")
	activity.erase("question_visual_transaction")
	check(Visuals.restore_presentation_checkpoint(activity,checkpoint,120.),"Original presentation checkpoint could not restore")
	check(activity.lecture_board_note.id=="question-ink","Restoring prepared material erased independent requested ink")
	check(is_equal_approx(activity.presentation_playbacks.demo.clock,6.) and is_equal_approx(activity.presentation_playbacks.demo.speed,.5),"Interruption lost exact playback controls")
	Visuals.apply_presentation_beat(activity,4,120.)
	view.configure(State.visible_slide(activity,0))
	check(canvas.player.highlight.is_empty() and canvas.focus_ids.is_empty(),"A later text explanation retained an unrelated animation highlight")
	var flow:=Slides.compile(Content.authored({"id":"flow","title":"Current and charge flow","text":"Charge crosses a point each second."}),0)
	flow.id="flow-focus";flow.segment=0
	Visuals.prepare_presentation(activity,flow,150.)
	Visuals.apply_presentation_beat(activity,3,150.)
	view.configure(State.visible_slide(activity,0))
	var flow_canvas: Control=view.animation_views.demo
	var arrow_region: Rect2=flow_canvas._highlight_rect(flow_canvas.player.objects.electron_direction)
	check(arrow_region.position.x<=-170. and arrow_region.end.x>=0.,"Leftward arrow focus ignores its signed displacement")
	check(flow_canvas._is_highlighted("current_direction") and flow_canvas._is_highlighted("electron_direction"),"Opposite current directions are not highlighted together")
	var rms:=Slides.compile(Content.authored({"id":"rms","title":"RMS meaning","text":"Both current directions heat the same fixed resistor."}),0)
	rms.id="rms-presentation";rms.segment=0
	Visuals.prepare_presentation(activity,rms,200.)
	Visuals.apply_presentation_beat(activity,0,200.)
	view.configure(State.visible_slide(activity,0))
	check("root" not in view.document.visible_ids,"Worked answer leaked before explanation")
	Visuals.apply_presentation_beat(activity,4,200.)
	var host:=State.project_slide(State.visible_slide(activity,0),200.)
	# Actual Godot Variant wire representation, then guest clock projection.
	var guest:=State.receive_slide(bytes_to_var(var_to_bytes(host)),900.)
	var late:=Renderer.new();root.add_child(late);late.configure(guest)
	check("root" in late.document.visible_ids and "demo" not in late.document.visible_ids,"Late join lost the current worked-example stage")
	check(late.document.beat_index==4,"Late join restarted narration checkpoint")
	var surface:=Board.new();root.add_child(surface);surface.set_room_active(true)
	surface.show_presentation_slide(guest)
	var original: Control=surface.automatic_slide_view
	var started:=Time.get_ticks_usec()
	for i in 200:surface.show_presentation_slide(guest)
	var update_ms:=float(Time.get_ticks_usec()-started)/1000.
	check(is_same(original,surface.automatic_slide_view) and original.geometry_builds==1,"Unchanged checkpoint rebuilt complete slide")
	if DisplayServer.get_name()!="headless":
		check(not surface.automatic_slide_ready("rms-presentation"),"Configuring the physical board fabricated a rendered frame")
		await RenderingServer.frame_post_draw
		await process_frame
	else:
		check(surface.automatic_slide_readiness("rms-presentation").mode=="logical_headless" and not surface.automatic_slide_readiness("rms-presentation").rendered,"Headless readiness was not distinguished from a rendered frame")
	check(surface.automatic_slide_ready("rms-presentation"),"Physical board did not accept interactive presentation")
	view.queue_free();late.queue_free();surface.queue_free();await process_frame
	print("INTERACTIVE_PRESENTATION_RUNTIME_DATA "+JSON.stringify({"unchanged_board_updates":200,"update_ms":update_ms,"curve_samples":97}))
	print("INTERACTIVE_PRESENTATION_RUNTIME ","PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
