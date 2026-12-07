extends SceneTree
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const Composition=preload("res://scripts/procedural_animation/semantic_composition.gd")
const VisualLayout=preload("res://scripts/procedural_animation/visual_layout.gd")
const Graph=preload("res://scripts/procedural_animation/graph_geometry.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

static func mechanism_scene(radius: float=35.,rate: float=60.) -> Dictionary:
	return {"version":2,"title":"One process, two views","duration":8.,"objects":[
		{"id":"machine","type":"group"},
		{"id":"housing","type":"round_rect","parent":"machine","x":-20.,"y":-20.,"width":220.,"height":150.,"radius":16.,"color":"82c8dc","fill":"153d4c"},
		{"id":"wheel","type":"circle","parent":"machine","x":90.,"y":55.,"radius":radius,"color":"46dfc1","stroke":4.},
		{"id":"spoke","type":"line","parent":"machine","x":90.,"y":55.,"width":radius,"height":0.,"color":"46dfc1","stroke":5.,"bindings":{"rotation":str(rate)+"*t"}},
		{"id":"axle","type":"circle","parent":"machine","x":90.,"y":55.,"radius":5.,"color":"ffc671","fill":"ffc671"},
		{"id":"name","type":"text","text":"Rotating wheel","anchor":{"to":"wheel","side":"bottom","offset":[-80.,46.]},"font":24.,"color":"e2edf4"},
		{"id":"wave","type":"graph","x":0.,"y":0.,"width":240.,"height":203.,"x_min":0.,"x_max":4.,"y_min":-1.2,"y_max":1.2,"function":"sin(tau*u/4)","bindings":{"cursor":"fmod(t,4)"},"marker":{},"x_label":"Time (s)","y_label":"Output","color":"46dfc1","stroke":4.}
	],"composition":{"layout":"diagram_graph","subjects":["machine","wave"],"annotations":["name"],"stages":[{"at":0.,"focus":["wheel"],"show":["machine"]},{"at":2.,"focus":["wave"],"show":["wave"]},{"at":5.,"focus":["axle"],"view":"closeup","retire":["wave"]},{"at":7.,"focus":["machine"],"view":"overview"}]}}

func test_composition() -> void:
	var source:=mechanism_scene()
	var encoded:=JSON.stringify(source)
	var normalized:=Document.normalize_authoring_scene(source)
	check(normalized.ok,"Semantic layout normalizes: "+str(normalized.get("error","")))
	if not normalized.ok:return
	check(JSON.stringify(source)==encoded,"Composition does not mutate provider source")
	check(not normalized.scene.has("composition"),"Canonical scene contains no unresolved semantic instructions")
	var again:=Document.normalize_authoring_scene(normalized.scene)
	check(again.ok and JSON.stringify(again.scene)==JSON.stringify(normalized.scene),"Composition expansion is idempotent")
	check(normalized.repairs.any(func(repair):return repair.code=="semantic_subject_layout") and normalized.repairs.any(func(repair):return repair.code=="semantic_staging"),"Layout and staging corrections are logged")
	var player:=Player.new()
	check(player.load_scene(normalized.scene),"Expanded composition loads in production playback")
	if player.scene.is_empty():return
	check(player.objects.wave.height>=360. and Graph.plot_size(Vector2(player.objects.wave.width,player.objects.wave.height)).y>=240.,"Graph receives a complete readable plotting area")
	player.seek(0.)
	var opening_camera:=player.camera_transform()
	check(float(player.object_pose(player.objects.wave).alpha)==0.,"Later graph is hidden at the opening stage")
	check(float(player.object_pose(player.objects.name).alpha)>0.,"Relevant attached label is visible initially")
	var wheel_pose: Transform2D=player.object_pose(player.objects.wheel).transform
	check(wheel_pose.x.length()>1.2,"Small physical assembly is enlarged into available space")
	check(absf((opening_camera*wheel_pose.origin).x-480.)<10.,"A lone revealed subject is centered instead of reserving an empty graph panel")
	player.seek(2.5)
	check(float(player.object_pose(player.objects.wave).alpha)==1. and float(player.object_pose(player.objects.name).alpha)==0.,"Graph becomes dominant and obsolete annotation retires")
	check(is_equal_approx(player.property(player.objects.spoke,"rotation"),150.),"Presentation fade preserves physical simulation")
	player.seek(2.225)
	check(float(player.object_pose(player.objects.wave).alpha)==0.,"The next graph stays hidden while its camera frame is moving")
	player.seek(5.225)
	check(float(player.object_pose(player.objects.wave).alpha)==0.,"Graph axes retire completely before the feature closeup moves them offscreen")
	var transition_report:=VisualLayout.report(normalized.scene)
	check(transition_report.ok,"Critical transition midpoints preserve readable, unclipped labels: "+JSON.stringify(transition_report.issues))
	player.seek(5.5)
	check(player.camera_transform().x.length()>1.15,"Closeup measurably enlarges the selected part")
	var checkpoint:=player.snapshot()
	player.seek(7.5)
	check(player.camera_transform().is_equal_approx(opening_camera),"Return stage restores the original framed overview")
	check(player.restore_checkpoint(checkpoint) and player.camera_transform().x.length()>1.15,"Seeking and replay reconstruct the same camera composition")
	for radius in [22.,34.,47.]:
		for rate in [23.,71.,130.]:
			var varied:=Document.compile(mechanism_scene(float(radius),float(rate)))
			check(varied.ok,"Unseen geometry/rate variation compiles without topic-specific coordinates")
	var invalid:=source.duplicate(true);invalid.composition.stages[1].at=0.
	check(not Document.compile(invalid).ok,"Conflicting stage times are rejected")
	invalid=source.duplicate(true);invalid.composition.subjects=["machine","wheel"]
	check(not Document.compile(invalid).ok,"Nested physical parts cannot be independently reflowed away from their assembly")
	invalid=source.duplicate(true);invalid.composition.stages[2].focus=["machine","wave"]
	check(not Document.compile(invalid).ok,"An overview relabeled closeup without enlargement is rejected")
	invalid=source.duplicate(true);invalid.objects.append({"id":"external_camera","type":"camera","x":480.,"y":278.})
	check(not Document.compile(invalid).ok,"Conflicting authored camera and automatic directing are rejected")

func test_generated_graph_text() -> void:
	var scene: Dictionary={"version":2,"title":"Graph margins","duration":4.,"objects":[{"id":"graph","type":"graph","x":110.,"y":120.,"width":500.,"height":203.,"x_min":0.,"x_max":4.,"y_min":-1.,"y_max":1.,"function":"sin(tau*u/4)","x_label":"Time (s)","y_label":"Current (A)","legend":"Current","color":"46dfc1"}]}
	var report:=VisualLayout.report(scene)
	check(not report.ok and report.issues.any(func(issue):return issue.code=="graph_plot_size" and issue.actual.plot_pixels[1]<60.),"Reported AC 203px graph with 59px plot fails actual graph readability")
	scene.objects[0].height=350.
	var player:=Player.new();check(player.load_scene(scene),"Readable graph fixture compiles")
	var sample:=VisualLayout.sample(player,Transform2D.IDENTITY,Rect2(0.,76.,960.,427.))
	check(sample.labels.any(func(label):return label.kind=="x_tick") and sample.labels.any(func(label):return label.kind=="legend"),"Generated ticks, axis labels and legend are included in collision geometry")
	var tick: Dictionary=sample.labels.filter(func(label):return label.kind=="x_tick")[0]
	scene.objects.append({"id":"annotation","type":"text","text":"Collision","x":tick.rect.position.x,"y":tick.rect.position.y+20.,"font":24.})
	report=VisualLayout.report(scene)
	check(report.issues.any(func(issue):return issue.code=="label_overlap" and "::x_tick::" in str(issue.field)),"Authored label collision with generated graph ticks cannot pass")
	var tiny:=scene.duplicate(true);tiny.objects.pop_back()
	report=VisualLayout.report(tiny,Vector2(480.,214.))
	check(report.issues.any(func(issue):return issue.code=="rendered_text_size"),"Actual display downscaling is included in readability evidence")
	var progressive:=tiny.duplicate(true)
	progressive.objects[0].function="0";progressive.objects[0].bindings={"progress":"clampf(t/4,0,1)"}
	var location:=Graph.point(progressive.objects[0],Vector2(3.,0.))
	progressive.objects.append({"id":"early_note","type":"text","text":"Temporary note","x":location.x-30.,"y":location.y+6.,"font":24.})
	check(player.load_scene(progressive),"Progressive-ink layout fixture compiles")
	for at in [0.,1.]:
		player.seek(float(at));sample=VisualLayout.sample(player,Transform2D.IDENTITY,Rect2(0.,76.,960.,427.))
		check(not VisualLayout.sample_issues(sample).any(func(issue):return issue.code=="label_ink_obstruction"),"Unrevealed plotted ink cannot falsely obstruct earlier text at "+str(at))
	player.seek(4.);sample=VisualLayout.sample(player,Transform2D.IDENTITY,Rect2(0.,76.,960.,427.))
	check(VisualLayout.sample_issues(sample).any(func(issue):return issue.code=="label_ink_obstruction"),"The same collision is detected once the plotted curve is actually revealed")

func test_seeded_generalization() -> void:
	var random:=RandomNumberGenerator.new();random.seed=6202607
	var layouts: Array=["split","comparison","diagram_graph","graph_inset"]
	for index in 12:
		var radius:=random.randf_range(22.,47.)
		var rate:=random.randf_range(23.,137.)
		var physical_scale:=random.randf_range(.75,1.3)
		var period:=random.randf_range(2.4,6.2)
		var amplitude:=random.randf_range(.6,2.2)
		var scene:=mechanism_scene(radius,rate)
		scene.composition.layout=layouts[index%layouts.size()]
		scene.composition.ratio=random.randf_range(.34,.65)
		scene.objects[0].rotation=random.randf_range(-23.,23.)
		scene.objects[0].scale=physical_scale
		scene.objects[1].width=random.randf_range(210.,280.)
		scene.objects[1].height=random.randf_range(145.,190.)
		scene.simulation={"clock":"scene","period":period}
		scene.derived={"signal":{"expression":str(amplitude)+"*sin(tau*sim_t/"+str(period)+")","unit":"A"},"reach":{"expression":str(radius*physical_scale),"unit":"px"}}
		scene.objects[3].quantity={"name":"reach","channel":"vector_magnitude","scale":1.,"unit":"px","tolerance":.02}
		var graph: Dictionary=scene.objects[-1]
		graph.erase("function");graph.erase("bindings")
		graph.model={"quantity":"signal","argument":"sim_t"}
		graph.x_max=period;graph.y_min=-amplitude*1.2;graph.y_max=amplitude*1.2
		var player:=Player.new()
		check(player.load_scene(scene),"Seeded physical/composition variation compiles "+str(index))
		if player.scene.is_empty():continue
		var numeric:=Document.numerical_report(player.scene)
		check(numeric.get("ok",false),"Presentation groups preserve independently declared physical vector magnitude in seeded case "+str(index)+": "+JSON.stringify(numeric.get("issues",[])))
		check(is_equal_approx(player.property(player.objects.wave,"x_max"),period) and is_equal_approx(player.property(player.objects.wave,"y_min"),-amplitude*1.2),"Panel reflow preserves random authored graph domains "+str(index))
		for phase in [.25,.75]:
			var sample: Vector2=player.sample_point("wave",period*float(phase))
			var expected:=amplitude if phase<.5 else -amplitude
			check(absf(sample.y-expected)<.0001,"Rendered graph model retains independent positive/negative extrema after generic reflow "+str(index))
		player.seek(1.7)
		check(absf(player.property(player.objects.spoke,"rotation")-rate*1.7)<.0001,"Semantic focus does not alter the authored motion rate in seeded case "+str(index))

func test_label_placement() -> void:
	var source: Dictionary={"version":2,"title":"Moving annotations","duration":4.,"objects":[{"id":"body","type":"circle","x":470.,"y":270.,"radius":45.},{"id":"a","type":"text","text":"First label","x":100.,"y":180.,"font":26.},{"id":"b","type":"text","text":"Second label","x":100.,"font":26.,"tracks":{"y":[[0.,180.],[4.,190.]]},"easing":"linear"}]}
	var before:=Document.compile(source)
	check(before.ok,"Moving label fixture compiles")
	var repaired:=VisualLayout.repair_labels(source)
	check(repaired.ok and not repaired.repairs.is_empty(),"Offline placement resolves moving label overlap with one stable offset")
	if not repaired.ok:return
	var by_id: Dictionary={}
	for item: Dictionary in repaired.scene.objects:by_id[item.id]=item
	check(by_id.a.font==26. and by_id.b.font==26.,"Label placement never shrinks text")
	check(by_id.b.easing=="linear" and is_equal_approx(float(by_id.b.tracks.y[1][1])-float(by_id.b.tracks.y[0][1]),10.),"Moving label trajectory and easing are preserved")
	check(VisualLayout.report(repaired.scene).ok,"Corrected sampled layout passes readability and overlap checks")
	var twice:=VisualLayout.repair_labels(repaired.scene)
	check(twice.ok and twice.repairs.is_empty() and twice.scene==repaired.scene,"Stable label repair is idempotent")
	var turned: Dictionary={"version":2,"title":"Upright attachment","duration":4.,"objects":[{"id":"assembly","type":"group","x":450.,"y":260.,"bindings":{"rotation":"90*t"}},{"id":"bar","type":"rectangle","parent":"assembly","width":100.,"height":20.},{"id":"caption","type":"text","parent":"assembly","anchor":{"to":"bar","side":"right","offset":[20.,0.]},"label_orientation":"screen","font":24.,"text":"Moving joint"}]}
	var player:=Player.new();check(player.load_scene(turned),"Screen-space annotation compiles")
	for at in [0.,1.,2.,3.]:
		player.seek(float(at))
		check(absf((player.object_pose(player.objects.caption).transform as Transform2D).get_rotation())<.0001,"Attached label remains upright at rotating pose "+str(at))

func capture_native() -> void:
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1" or DisplayServer.get_name()=="headless":return
	var path:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if path.is_empty():return
	for dimensions in [Vector2i(960,520),Vector2i(1440,810)]:
		var viewport:=SubViewport.new();viewport.size=dimensions;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var canvas:=Canvas.new();canvas.size=Vector2(dimensions);canvas.show_progress=false;viewport.add_child(canvas)
		var player:=Player.new();check(player.load_scene(mechanism_scene()),"Native semantic fixture compiles")
		for at in [0.,2.5,5.5,7.5]:
			player.seek(float(at));player.playing=false
			canvas.show_checkpoint("semantic",player.snapshot())
			for tick in 3:await process_frame
			await RenderingServer.frame_post_draw
			var image:=viewport.get_texture().get_image()
			check(not image.is_empty(),"Production renderer supplies actual semantic stage pixels")
			if not image.is_empty():check(image.save_png(path.path_join("semantic_%dx%d_%.1f.png"%[dimensions.x,dimensions.y,float(at)]))==OK,"Native composition frame saved")
		viewport.queue_free();await process_frame

func run() -> void:
	create_timer(90.).timeout.connect(func():quit(1))
	test_composition()
	test_generated_graph_text()
	test_seeded_generalization()
	test_label_placement()
	await capture_native()
	print("SEMANTIC_COMPOSITION "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
