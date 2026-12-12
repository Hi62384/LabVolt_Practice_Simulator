extends SceneTree
## The provider names one mechanism and one law. The production director
## must keep their state, hierarchy, framing and readable plot together.
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Spatial=preload("res://scripts/procedural_animation/spatial_document.gd")
const SpatialAuthoring=preload("res://scripts/procedural_animation/semantic_spatial.gd")
const SpatialLayout=preload("res://scripts/procedural_animation/semantic_spatial_layout.gd")
const InkLayout=preload("res://scripts/procedural_animation/visual_layout.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func fixture() -> Dictionary:
	return {"title":"Rotating arm and signed marker height","director":{"panels":[
		{"id":"rig","tool":"assembly","options":{"view":"front","parts":[
			{"id":"arm","shape":"box","size":[3.,.16,.32],"material":"metal","bindings":{"rz":"angle"}},
			{"id":"tip","shape":"sphere","size":[.2,.2,.2],"attach":"arm","side":"right","material":"copper"}]}},
		{"id":"plot","tool":"graph","options":{"quantity":"tip_height","argument":"angle","range":[-30.,30.],"x_label":"Angle (degrees)","y_label":"Marker height (rel.)"}}]},
		"model":{"parameters":{"angle":[-30.,-30.,30.]},"derived":{"tip_height":{"expression":"1.6*sin(angle*pi/180)","unit":"rel."}}},
		"beats":[
			{"say":"The attached marker rises as the arm rotates.","focus":["rig/arm","plot"],"intent":"process","actions":[{"op":"sweep","quantity":"angle","to":30.}]},
			{"say":"The same marker returns along the same relationship.","focus":["rig/arm","plot"],"intent":"process","actions":[{"op":"sweep","quantity":"angle","to":-30.}]},
			{"say":"The marker remains attached to the arm.","focus":["rig/arm"],"intent":"inspect"}]}

func expected_angle(at: float) -> float:
	if at<4.:return -30.+60.*clampf(at/3.68,0.,1.)
	return 30.-60.*clampf((at-4.)/3.68,0.,1.)

func test_local_model_composition() -> void:
	var source:=fixture()
	source.title="Composed local part motion"
	source.director.panels.resize(1);source.model.erase("derived")
	var parts: Array=source.director.panels[0].options.parts
	parts[0].rotation=[10.,15.,20.]
	parts[0].bindings={"x":"0.25*sin(angle*pi/180)","y":"0.1","ry":"angle*0.5","rz":"angle","sx":"1.1"}
	parts[1].bindings={"y":"0.15*cos(angle*pi/180)","rz":"-angle*0.25"}
	parts.append({"id":"cap","shape":"box","size":[.08,.08,.08],"attach":"tip","side":"above","material":"ceramic"})
	for beat in source.beats:beat.focus=["rig/arm"]
	source.beats[0].actions.append({"op":"move","target":"rig/arm","direction":"above","distance":.4})
	source.beats[1].actions.append({"op":"rotate","target":"rig/arm","axis":"z","by":15.})
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Static placement, formula motion, and authored actions compose: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Composed local transforms load")
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var base_position:=Spatial.v3(native.indexed.p1.position)
	for at in [.35,2.7,4.8,7.9]:
		player.seek(float(at));var angle:=expected_angle(float(at))
		var y:=.4*smoothstep(0.,1.,clampf(float(at)/3.68,0.,1.))
		var z_rotation:=20.+15.*smoothstep(0.,1.,clampf((float(at)-4.)/3.68,0.,1.))
		var placed:=Transform3D(Basis.from_euler(Vector3(10.,15.,z_rotation)*PI/180.),base_position+Vector3(0.,y,0.))
		var local_arm:=Transform3D(Basis.from_euler(Vector3(0.,angle*.5,angle)*PI/180.)*Basis.from_scale(Vector3(1.1,1.,1.)),Vector3(.25*sin(deg_to_rad(angle)),.1,0.))
		var local_tip:=Transform3D(Basis.from_euler(Vector3(0.,0.,-angle*.25)*PI/180.),Vector3(0.,.15*cos(deg_to_rad(angle)),0.))
		var expected_arm:=placed*local_arm
		var expected_tip:=expected_arm*Transform3D(Basis.IDENTITY,Vector3(1.6,0.,0.))*local_tip
		var expected_cap:=expected_tip*Transform3D(Basis.IDENTITY,Vector3(0.,.14,0.))
		var states:=Spatial.world_states(native,player.inputs,player.clock)
		check((states.p1_mesh.transform as Transform3D).is_equal_approx(expected_arm),"Original primitive pose keeps static rotation, offset and action composition at "+str(at))
		check((states.p2_mesh.transform as Transform3D).is_equal_approx(expected_tip),"Translated and rotated attached child keeps both local transforms at "+str(at))
		check((states.p3_mesh.transform as Transform3D).is_equal_approx(expected_cap),"Nested attachment inherits every physical model frame at "+str(at))
	var group_source:=fixture();group_source.title="Formula-driven physical group"
	group_source.director.panels.resize(1);group_source.model.erase("derived")
	group_source.director.panels[0].options.parts=[{"id":"assembly","shape":"group","size":[3.,1.,1.],"bindings":{"rz":"angle"}},{"id":"arm","shape":"box","size":[3.,.16,.32],"inside":"assembly","material":"metal"}]
	for beat in group_source.beats:beat.focus=["rig/assembly"]
	var group_built:=Semantic.compile(group_source)
	check(group_built.get("ok",false),"Physical groups accept shared-model transforms instead of ignoring them")
	if group_built.get("ok",false):
		check(player.load_scene(group_built.slide.elements[0].scene),"Formula-driven group loads")
		player.seek(2.7)
		var states:=Spatial.world_states(player.compiled.spatial_scenes.d1_native,player.inputs,player.clock)
		var arm: Transform3D=states.p2_mesh.transform
		check(absf(rad_to_deg(atan2(arm.basis.x.y,arm.basis.x.x))-expected_angle(2.7))<.0001,"Group formula rotates its actual child geometry")

func test_formula_grip_guards() -> void:
	var parts: Array=[{"id":"carrier","shape":"box","size":[1.3,1.2,1.]},{"id":"cargo","shape":"sphere","size":[.5,.5,.5],"beside":"carrier","side":"right","clearance":0.}]
	var beats: Array=[{"say":"Hold the object at contact.","focus":["rig/carrier","rig/cargo"],"intent":"inspect","actions":[{"op":"grab","target":"rig/cargo","carrier":"rig/carrier"}]},
		{"say":"Move the carrier with its object.","focus":["rig/carrier","rig/cargo"],"intent":"process","actions":[{"op":"move","target":"rig/carrier","direction":"above","distance":1.}]}]
	check(SpatialAuthoring.compile({"parts":parts,"view":"front"},"rig",beats,4.).ok,"Track-driven rigid contact remains supported")
	for name in ["carrier","cargo"]:
		var modified:=parts.duplicate(true)
		modified[0 if name=="carrier" else 1].bindings={"rz":"angle"}
		var rejected:=SpatialAuthoring.compile({"parts":modified,"view":"front"},"rig",beats,4.)
		check(not rejected.ok and "formula" in str(rejected.get("error","")),"Formula-driven "+str(name)+" cannot bypass historical rigid-grip guards")
	var ancestor:=parts.duplicate(true)
	ancestor.insert(0,{"id":"body","shape":"group","size":[2.,2.,2.],"bindings":{"rz":"angle"}})
	ancestor[1].inside="body"
	check(not SpatialAuthoring.compile({"parts":ancestor,"view":"front"},"rig",beats,4.).ok,"A formula-driven ancestor cannot bypass the carrier history guard")

func test_model_driven_surface_contact() -> void:
	var source:=fixture();source.title="Sliding on a moving support"
	source.director.panels.resize(1);source.model.erase("derived")
	source.director.panels[0].options.parts=[{"id":"support","shape":"box","size":[4.,.4,2.],"bindings":{"rz":"angle"},"material":"metal"},{"id":"slider","shape":"box","size":[.5,.2,.5],"attach":"support","side":"above","material":"copper"}]
	for beat in source.beats:beat.focus=["rig/slider"]
	source.beats[0].actions.append({"op":"surface_slide","target":"rig/slider","surface":"rig/support","direction":"right","distance":1.})
	source.beats[1].actions.append({"op":"surface_slide","target":"rig/slider","surface":"rig/support","direction":"left","distance":1.})
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"A model-driven support can retain an authored contact-constrained slide")
	if not built.get("ok",false):return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Moving planar contact loads")
	for at in [.35,2.7,4.8,7.9]:
		player.seek(float(at))
		var states:=Spatial.world_states(player.compiled.spatial_scenes.d1_native,player.inputs,player.clock)
		var relative: Transform3D=(states.p1_mesh.transform as Transform3D).affine_inverse()*states.p2_mesh.transform
		var x:=smoothstep(0.,1.,clampf(float(at)/3.68,0.,1.))-smoothstep(0.,1.,clampf((float(at)-4.)/3.68,0.,1.))
		check(relative.origin.is_equal_approx(Vector3(x,.3,0.)),"Slider stays on the moving physical face throughout both actions at "+str(at))
	var invalid:=source.duplicate(true)
	invalid.director.panels[0].options.parts[1].bindings={"y":"0.1*sin(angle*pi/180)"}
	var rejected:=Semantic.compile(invalid)
	check(not rejected.ok and "contact-constrained" in str(rejected.get("error","")),"Independent slider formulas cannot silently break a promised contact constraint")

func test_independent_part_budget() -> void:
	var parts: Array=[]
	for i in 18:parts.append({"id":"part"+str(i),"shape":"box","size":[.5,.3,.3],"bindings":{"rz":"angle"}})
	var made:=SpatialAuthoring.compile({"parts":parts,"view":"front"},"rig",[{"say":"Independent components keep their own rotation.","focus":["rig/part0"],"intent":"continuous"}],4.)
	check(made.ok,"Maximum declared independent primitive count remains supported")
	if not made.ok:return
	check(made.geometry.nodes.size()==36,"Standalone bound leaves do not consume extra hierarchy nodes")
	var native:=Spatial.compile(made.geometry,PackedStringArray(["t","u","pi","tau","sim_t","angle"]),4.)
	check(native.ok,"Eighteen independent formula-driven parts stay inside the 48-node runtime budget")
	if not native.ok:return
	var states:=Spatial.world_states(native,[0.,0.,PI,TAU,0.,25.],0.)
	for id in ["p1_mesh","p18_mesh"]:
		var pose: Transform3D=states[id].transform
		check(absf(rad_to_deg(atan2(pose.basis.x.y,pose.basis.x.x))-25.)<.0001,"Independent leaf formulas keep their original transform behavior")

func capture_native(player: RefCounted) -> void:
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1" or DisplayServer.get_name()=="headless":return
	var output:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if output.is_empty():return
	var viewport:=SubViewport.new();viewport.size=Vector2i(960,520);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var canvas:=Canvas.new();canvas.size=Vector2(960,520);canvas.show_progress=false;viewport.add_child(canvas)
	var prior:=PackedByteArray();var count:=0
	for at in [.35,2.7,5.8]:
		count+=1;player.seek(float(at));player.playing=false
		check(canvas.show_checkpoint("director_shared_view",player.snapshot()),"Shared view builds a native mechanism and plot")
		for tick in 3:await process_frame
		await RenderingServer.frame_post_draw
		var frame:=viewport.get_texture().get_image()
		check(not frame.is_empty(),"Shared view contains rendered pixels")
		if frame.is_empty():continue
		var pixels:=frame.get_data()
		if not prior.is_empty():check(prior!=pixels,"Shared mechanism and graph change during the narrated operation")
		prior=pixels
		check(frame.save_png(output.path_join("director_shared_view_%02d.png"%count))==OK,"Shared-view evidence frame is saved")
	viewport.queue_free();await process_frame

func run() -> void:
	create_timer(90.).timeout.connect(func():quit(1))
	var source:=fixture();var original:=JSON.stringify(source)
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Production shared view compiles: "+str(built.get("error","")))
	check(JSON.stringify(source)==original,"Shared-view source remains immutable")
	if not built.get("ok",false):
		print("DIRECTOR_SHARED_VIEW FAIL checks="+str(checks));quit(1);return
	check(built.slide.beats.size()==3,"Mechanism and graph stay in their authored three narration windows")
	for beat in built.slide.beats.slice(0,2):
		check(beat.focus_ids.has("visual.d1_native") and beat.focus_ids.has("visual.d2_plot"),"Paired focus retains the mechanism and its graph in one beat")
	check(built.receipt.layout_check.ok,"Shared-view sampled layout passes: "+JSON.stringify(built.receipt.layout_check.issues))
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Shared view loads in production playback")
	var native: Dictionary=player.objects.d1_native
	var plot: Dictionary=player.objects.d2_plot
	check(player.property(native,"width")>=390. and player.property(plot,"width")*player.property(plot,"scale")>=420.,"Mechanism and graph receive real side-by-side viewports")
	for at in [.35,1.4,2.7,3.9,4.8,5.8,7.9]:
		player.seek(float(at))
		var angle:=expected_angle(float(at));var expected_height:=1.6*sin(deg_to_rad(angle))
		var states:=Spatial.world_states(player.compiled.spatial_scenes.d1_native,player.inputs,player.clock)
		var arm: Transform3D=states.p1_mesh.transform
		var marker: Transform3D=states.p2_mesh.transform
		check(absf(rad_to_deg(atan2(arm.basis.x.y,arm.basis.x.x))-angle)<.0001,"Native rotation uses the shared angle at "+str(at))
		check(marker.origin.is_equal_approx(arm*Vector3(1.6,0.,0.)),"Attached marker inherits its model-driven parent at "+str(at))
		check(absf(marker.origin.y-expected_height)<.0001,"Actual marker height matches independent trigonometry at "+str(at))
		check(player.graph_cursor(plot).is_equal_approx(Vector2(angle,expected_height)),"Graph cursor and native marker use the same model at "+str(at))
		var native_pose: Transform2D=player.object_pose(native).transform
		var graph_pose: Transform2D=player.object_pose(plot).transform
		check(is_equal_approx(native_pose.x.length(),1.) and graph_pose.x.length()>=1.5,"Paired view preserves geometry and readable graph typography")
		var native_rect:=native_pose*Rect2(0.,0.,player.property(native,"width"),player.property(native,"height"))
		var plot_rect:=graph_pose*Rect2(0.,0.,player.property(plot,"width"),player.property(plot,"height"))
		check(not native_rect.intersects(plot_rect),"Mechanism viewport and graph do not overlap")
		var layout:=InkLayout.sample(player,Transform2D.IDENTITY,Rect2(0.,76.,960.,427.))
		var graph_labels: Array=layout.labels.filter(func(item):return item.owner=="d2_plot")
		check(not graph_labels.is_empty() and graph_labels.all(func(item):return float(item.font_pixels)>=27.),"Graph axes retain enough pixels for the actual scaled production view")
		var projected:=SpatialLayout.projected(player,"d1_native")
		var bounds:=Rect2()
		for region in projected.get("nodes",{}).values():
			var region_rect: Rect2=region.rect
			bounds=region_rect if bounds.size==Vector2.ZERO else bounds.merge(region_rect)
		check(bounds.size.x>=230. and native_rect.grow(2.).encloses(bounds),"Native fitting makes the mechanism readable inside its viewport")
	player.seek(10.)
	check(float(player.object_pose(native).alpha)>.99 and float(player.object_pose(plot).alpha)<.01,"Single-mechanism beat hides the graph without splitting earlier focus")
	check(is_equal_approx((player.object_pose(native).transform as Transform2D).x.length(),1.),"Single-mechanism inspection retains full object scale")
	player.seek(2.7);var expected_state:=Spatial.world_states(player.compiled.spatial_scenes.d1_native,player.inputs,player.clock)
	player.seek(7.7);player.seek(.2);player.seek(2.7)
	check(Spatial.world_states(player.compiled.spatial_scenes.d1_native,player.inputs,player.clock)==expected_state,"Shared native model is deterministic after arbitrary seeks")
	test_local_model_composition();test_formula_grip_guards();test_model_driven_surface_contact();test_independent_part_budget()
	await capture_native(player)
	print("DIRECTOR_SHARED_VIEW "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks)+" failures="+JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
