extends SceneTree
## Measure the same outer slide cells the learner sees. Source-sized text
## and an unscaled graph do not establish readability of a prepared slide.
const Story=preload("res://scripts/campus/academics/animation_world_storyboard.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Renderer=preload("res://scripts/campus/academics/educational_slide_renderer.gd")
const Layout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const Visual=preload("res://scripts/procedural_animation/visual_layout.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

static func flow_plot() -> Dictionary:
	return {"title":"Current can reverse direction","layout":"comparison","elements":[
		{"id":"flow","kind":"flow","stage":0,"flow":{"axis":"horizontal","motion":"oscillate","carrier":"packet","count":6,"rate":.15,"caption":"Illustrative direction of current"}},
		{"id":"wave","kind":"plot","stage":0,"plot":{"function":"sin(u)","x_range":[0.,6.28],"y_range":[-1.2,1.2],"x_label":"Time (s)","y_label":"Current (A)","trace_seconds":4.}}
	],"beats":[{"id":"b0","narration":"Current can reverse direction.","stage":0,"focus_ids":["flow.packets"],"reveal_ids":["flow","wave"]},{"id":"b1","narration":"A graph can show current at every instant.","stage":0,"focus_ids":["wave.curve"]}]}

static func label_scene(font: float=24.) -> Dictionary:
	return {"version":2,"title":"A readable label","duration":4.,"objects":[{"id":"caption","type":"text","x":100.,"y":240.,"font":font,"text":"A measured observation"}]}

static func inset_scene(width: float=200.) -> Dictionary:
	return {"version":2,"title":"Assembly with reference inset","duration":4.,"objects":[
		{"id":"body","type":"circle","x":300.,"y":280.,"radius":90.,"fill":"153d4c","color":"46dfc1","stroke":5.},
		{"id":"caption","type":"text","x":210.,"y":420.,"font":30.,"text":"Main assembly"},
		{"id":"graph","type":"graph","x":600.,"y":160.,"width":width,"height":180.,"x_min":0.,"x_max":2.,"y_min":-1.,"y_max":1.,"function":"sin(pi*u)","color":"46dfc1"}
	]}

static func one_scene(scene: Dictionary,focus: String="body") -> Dictionary:
	return {"title":"A focused explanation","elements":[{"id":"motion","kind":"animation","scene":scene}],"beats":[{"id":"view","stage":0,"narration":"Inspect the highlighted relationship.","focus_ids":["motion."+focus],"reveal_ids":["motion"]}]}

func test_actual_cells() -> void:
	var source:=label_scene()
	check(Visual.report(source).ok,"A 24px authored label is readable in its standalone source")
	var spec: Dictionary={"title":"Four allocated panels","layout":"grid","elements":[],"beats":[{"id":"view","stage":0,"narration":"Compare the panels.","focus_ids":["p0.caption"],"reveal_ids":["p0","p1","p2","p3"]}]}
	for index in 4:spec.elements.append({"id":"p"+str(index),"kind":"animation","scene":source.duplicate(true)})
	var report:=Story.presentation_layout_report(spec)
	check(not report.ok and report.issues.any(func(issue):return issue.code=="rendered_text_size" and float(issue.actual.font_pixels)<14.),"Actual four-panel fit catches source labels becoming smaller than 14px")
	check(report.samples[0].cells.size()==4 and report.samples[0].cells[0].rect_pixels[3]==246.,"Evidence reports the production compiler's actual 246px panel height")
	var hidden: Dictionary={"title":"Only the active view","elements":[{"id":"good","kind":"animation","scene":label_scene(30.)},{"id":"hidden","kind":"animation","scene":label_scene(16.)}],"beats":[{"id":"one","stage":0,"narration":"One view is visible.","focus_ids":["good.caption"],"reveal_ids":["good"]}]}
	report=Story.presentation_layout_report(hidden)
	check(report.ok and report.samples.all(func(sample):return sample.cells.size()==1 and sample.cells[0].element=="good"),"Unused hidden elements do not create false rendered-text failures")
	hidden.beats.append({"id":"two","stage":0,"narration":"Now reveal the second view.","focus_ids":["hidden.caption"],"reveal_ids":["hidden"]})
	report=Story.presentation_layout_report(hidden)
	check(not report.ok and report.issues.any(func(issue):return issue.code=="rendered_text_size" and issue.beat_id=="two"),"A later reveal is measured in the beat where it is actually visible")
	var recorded: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/recorded_failures/2026_12_06/relativity.json"))
	var retained: Dictionary=recorded.candidates[-1].source.slide
	var original:=JSON.stringify(retained)
	report=Story.presentation_layout_report(retained)
	check(not report.ok and report.issues.any(func(issue):return issue.code=="rendered_text_size"),"Retained relativity failure is caught after the outer fit, without editing historical evidence")
	check(JSON.stringify(retained)==original,"Presentation measurement never mutates retained provider source")
	var no_beats:=one_scene(label_scene(),"caption")
	no_beats.beats=[]
	no_beats.elements[0].scene.objects.append({"id":"overlap","type":"text","x":100.,"y":240.,"font":24.,"text":"Conflicting label"})
	var audit:=Story.audit(no_beats)
	check(not audit.ok and audit.samples.size()==1 and not audit.samples[0].sampled_label_overlaps.is_empty(),"Source regression diagnostics remain active when no storyboard beats exist")
	no_beats.elements[0].scene=inset_scene();audit=Story.audit(no_beats)
	check(not audit.ok and audit.findings.any(func(issue):return issue.code=="graph_plot_size" and issue.severity=="error"),"A severely undersized legacy plot cannot evade admission when outer beat evidence is unavailable")

func test_graph_roles_and_viewports() -> void:
	var spec:=one_scene(inset_scene())
	var report:=Story.presentation_layout_report(spec)
	check(report.ok and report.issues.any(func(issue):return issue.code=="supporting_graph_inset" and issue.severity=="warning"),"Readable secondary 143x92px inset is reported without banning useful references")
	spec.beats[0].focus_ids=["motion.graph"]
	report=Story.presentation_layout_report(spec)
	check(not report.ok and report.issues.any(func(issue):return issue.code=="graph_plot_size" and issue.severity=="error"),"The same small plot cannot serve as the primary explanatory graph")
	spec=one_scene(inset_scene(180.))
	report=Story.presentation_layout_report(spec)
	check(not report.ok and report.issues.any(func(issue):return issue.code=="graph_plot_size"),"An unreadably narrow graph cannot escape the gate by being called an inset")
	spec=flow_plot()
	var encoded:=JSON.stringify(spec)
	for dimensions in [Vector2(1600.,700.),Vector2(1280.,560.)]:
		report=Story.presentation_layout_report(spec,{"display_size":dimensions})
		check(report.ok,"Generic flow plus plot stays readable at actual board size "+str(dimensions)+": "+JSON.stringify(report.issues))
		check(report.samples.all(func(sample):return sample.cells.all(func(cell):return cell.minimum_font_pixels==null or float(cell.minimum_font_pixels)>=17.9)),"All generated ticks and labels meet the physical pixel floor at "+str(dimensions))
	report=Story.presentation_layout_report(spec,{"display_size":Vector2(800.,350.)})
	check(not report.ok and report.issues.any(func(issue):return issue.code=="rendered_text_size"),"A thumbnail-sized stage correctly requests enlargement instead of claiming readability")
	var normalized:=Slide.normalize_generated(spec)
	var plot: Dictionary=normalized.elements[1].scene.objects[0]
	check(plot.x_min==0. and plot.x_max==6.28 and plot.y_min==-1.2 and plot.y_max==1.2 and plot.function=="sin(u)","Plot typography reflow preserves the supplied numerical domain and function")
	check(JSON.stringify(spec)==encoded,"Reusable shorthand expansion preserves the original authored document")

func bright_bounds(image: Image,region: Rect2) -> Rect2i:
	var clipped:=Rect2i(region.grow(1.)).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	var first:=Vector2i(-1,-1);var last:=Vector2i.ZERO
	for y in range(clipped.position.y,clipped.end.y):
		for x in range(clipped.position.x,clipped.end.x):
			var ink:=image.get_pixel(x,y)
			if ink.r<.6 or ink.g<.65 or ink.b<.7:continue
			if first.x<0:first=Vector2i(x,y);last=first
			else:first=first.min(Vector2i(x,y));last=last.max(Vector2i(x,y))
	return Rect2i() if first.x<0 else Rect2i(first,last-first+Vector2i.ONE)

func capture_native() -> void:
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1" or DisplayServer.get_name()=="headless":return
	var path:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if path.is_empty():return
	var normalized:=Slide.normalize_generated(flow_plot());normalized.prepared_direct=true
	var document:=Slide.compile(normalized,0)
	check(document.ok,"Native outer-layout fixture compiles through the production slide compiler")
	if not document.ok:return
	var evidence: Array=[]
	for dimensions in [Vector2i(1280,560),Vector2i(1600,700)]:
		var current:=Slide.apply_beat(document,1);current.animation_states={}
		for element: Dictionary in current.elements:
			var player:=Player.new();player.load_scene(element.scene);player.seek(4.);player.playing=false
			current.animation_states[element.id]=player.snapshot()
		var viewport:=SubViewport.new();viewport.size=dimensions;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(viewport)
		var renderer:=Renderer.new();renderer.scale=Vector2.ONE*float(dimensions.x)/1600.;viewport.add_child(renderer);renderer.configure(current)
		for tick in 3:await process_frame
		await RenderingServer.frame_post_draw
		var frame:=viewport.get_texture().get_image()
		check(not frame.is_empty(),"Production outer renderer supplies pixels at "+str(dimensions))
		if not frame.is_empty():
			var element: Dictionary=current.elements.filter(func(item):return item.id=="wave")[0]
			var outer:=Transform2D(0.,renderer.scale,0.,Vector2.ZERO)
			var measured:=Visual.sample(renderer.animation_views.wave.player,outer*Layout.transform(element.rect,true),outer*element.rect)
			var tick: Dictionary=measured.labels.filter(func(label):return label.kind=="x_tick")[0]
			var pixels:=bright_bounds(frame,tick.rect)
			check(pixels.size.y>=12 and pixels.size.x>=6,"Generated tick glyph is visibly rendered at a legible size, not just nominal font metadata")
			var filename:="outer_flow_plot_%dx%d.png"%[dimensions.x,dimensions.y]
			check(frame.save_png(path.path_join(filename))==OK,"Native outer-layout frame saved")
			evidence.append({"image":filename,"viewport":[dimensions.x,dimensions.y],"tick_font_pixels":tick.font_pixels,"tick_ink_bounds":[pixels.position.x,pixels.position.y,pixels.size.x,pixels.size.y]})
		viewport.queue_free();await process_frame
	var file:=FileAccess.open(path.path_join("outer_layout_evidence.json"),FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify({"native":true,"provider_calls":0,"frames":evidence},"\t"));file.close()

func run() -> void:
	create_timer(90.).timeout.connect(func():quit(1))
	test_actual_cells()
	test_graph_roles_and_viewports()
	await capture_native()
	print("PRESENTATION_LAYOUT "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
