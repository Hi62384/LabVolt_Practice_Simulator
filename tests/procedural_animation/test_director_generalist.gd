extends SceneTree
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Spec=preload("res://scripts/procedural_animation/spatial_document.gd")
const Layout=preload("res://scripts/procedural_animation/semantic_spatial_layout.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
var checks:=0
var failures: Array[String]=[]
var captures: Array=[]
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func build(shape: String,beats: Array,material: String="wood") -> Dictionary:
	var source: Dictionary={"title":"Illustrative "+shape.replace("_"," "),"director":{"panels":[{"id":"model","tool":"assembly","options":{"parts":[{"id":"subject","shape":shape,"material":material}],"view":"auto"}}]},"beats":beats}
	var original:=JSON.stringify(source)
	var result:=Semantic.compile(source)
	check(result.get("ok",false),shape+" compiles from one named asset: "+str(result.get("error","")))
	check(JSON.stringify(source)==original,"Original "+shape+" plan remains immutable")
	if not result.get("ok",false):return {}
	check(result.receipt.layout_check.ok,shape+" sampled layout: "+JSON.stringify(result.receipt.layout_check.issues))
	var player:=Player.new()
	check(player.load_scene(result.slide.elements[0].scene),shape+" loads through canonical renderer")
	if not player.compiled.spatial_scenes.has("d1_native"):return {}
	captures.append({"name":shape,"built":result})
	return {"player":player,"built":result}

func test_asset(shape: String,part: String,minimum: int) -> void:
	var result:=build(shape,[{"say":"Observe the whole illustrated subject and its connected structure.","focus":["model/subject"],"intent":"introduce"},{"say":"Inspect the named "+part.replace("_"," ")+" within the same illustration.","focus":["model/subject."+part],"intent":"inspect"}])
	if result.is_empty():return
	var player: RefCounted=result.player
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	check(native.order.size()>=minimum and native.order.size()<=48,shape+" expands to bounded recognizable component geometry")
	var identity: Dictionary=result.built.receipt.identities.get("model/subject."+part,{})
	check(identity.has("spatial_part"),shape+" exposes actual named native mesh "+part)
	if not identity.has("spatial_part"):return
	player.seek(6.)
	var projected:=Layout.projected(player,"d1_native")
	var evidence:=Layout.focus_evidence(projected,identity.spatial_part)
	check(evidence.status=="visible_bounds",shape+" actual selected component is framed: "+str(evidence))
	var selected: Dictionary=native.indexed[identity.spatial_part]
	check(selected.has("focus_windows") and Spec.focus_intensity(selected,4.45)>.5 and Spec.focus_intensity(selected,6.)==0.,shape+" uses one bounded named-part emphasis rather than persistent blinking")
	var rows: Array=result.built.receipt.native_views.model
	check(rows.size()>=2 and float(rows[-1].size)<float(rows[0].size),shape+" has a context-aware inspection view")
	# Neither camera changes nor native highlight paint alters physical pose.
	player.seek(4.05)
	var physical:=Spec.world_states(native,player.inputs,player.clock)
	player.seek(4.65)
	check(physical==Spec.world_states(native,player.inputs,player.clock),"Presentation emphasis and camera do not manufacture physical motion")

func test_joint() -> void:
	var result:=build("lever",[{"say":"The rigid lever rocks about its stationary fulcrum.","focus":["model/subject.pivot"],"intent":"continuous","actions":[{"op":"oscillate","target":"model/subject.pivot","axis":"z","by":18,"cycles":2,"sustain":true}]},{"say":"The load and handle move together with the beam.","focus":["model/subject"],"intent":"continuous"},{"say":"The lever has returned to its initial resting position.","focus":["model/subject"],"intent":"result"}],"metal")
	if result.is_empty():return
	var player: RefCounted=result.player
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var ids: Dictionary=result.built.receipt.identities
	var pivot: String=ids["model/subject.pivot"].spatial_part
	var load_id: String=ids["model/subject.load"].spatial_part
	var fulcrum: String=ids["model/subject.fulcrum"].spatial_part
	player.seek(0.)
	var base: Dictionary=Spec.world_states(native,player.inputs,player.clock)
	var original: Transform3D=base[load_id].transform
	var initial_distance: float=original.origin.distance_to(base[pivot].transform.origin)
	var moved: Array=[]
	for at in [1.,2.,3.,4.5,5.5,6.5,7.5]:
		player.seek(float(at))
		var state:=Spec.world_states(native,player.inputs,player.clock)
		check(state[fulcrum].transform.is_equal_approx(base[fulcrum].transform),"Fulcrum stays fixed")
		check(absf(state[load_id].transform.origin.distance_to(state[pivot].transform.origin)-initial_distance)<.0001,"Rigid load remains attached during sustained motion")
		moved.append(state[load_id].transform.origin.distance_to(original.origin))
	check(float(moved.slice(0,3).max())>.04 and float(moved.slice(3).max())>.04,"Authored cycle continues into the second spoken cue")
	player.seek(9.)
	check(Spec.world_states(native,player.inputs,player.clock)[load_id].transform.is_equal_approx(original),"Mechanism returns to rest")
	player.seek(5.5);var earlier:=Spec.world_states(native,player.inputs,player.clock)
	player.seek(9.);player.seek(5.5)
	check(earlier==Spec.world_states(native,player.inputs,player.clock),"Cycle is deterministic on arbitrary seeks")
	check(result.built.receipt.director_quality.ok,"Sustained joint motion passes actual progression audit: "+JSON.stringify(result.built.receipt.director_quality.issues))

func test_door() -> void:
	var result:=build("hinged_door",[{"say":"The door opens around its fixed vertical hinge.","focus":["model/subject.hinge"],"intent":"process","actions":[{"op":"hinge","target":"model/subject.hinge","axis":"y","by":80}]},{"say":"The door closes around that same physical hinge.","focus":["model/subject.hinge"],"intent":"process","actions":[{"op":"hinge","target":"model/subject.hinge","axis":"y","by":-80}]}])
	if result.is_empty():return
	var player: RefCounted=result.player
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var ids: Dictionary=result.built.receipt.identities
	var hinge: String=ids["model/subject.hinge"].spatial_part
	var knob: String=ids["model/subject.knob"].spatial_part
	player.seek(0.);var start:=Spec.world_states(native,player.inputs,player.clock)
	player.seek(3.9);var opened:=Spec.world_states(native,player.inputs,player.clock)
	check(start[hinge].transform.origin.is_equal_approx(opened[hinge].transform.origin),"Door rotates about a stationary hinge")
	check(start[knob].transform.origin.distance_to(opened[knob].transform.origin)>.25,"Door handle moves with the real door")
	player.seek(7.9);var closed:=Spec.world_states(native,player.inputs,player.clock)
	check(start[knob].transform.origin.is_equal_approx(closed[knob].transform.origin),"Door restores its original attached pose")

func test_composed_attachment() -> void:
	var source: Dictionary={"title":"A marker carried by a moving hand","director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"auto","parts":[{"id":"marker","shape":"sphere","size":[.22,.22,.22],"attach":"person.right_hand","side":"below","material":"metal"},{"id":"person","shape":"human"}]}}]},"beats":[{"say":"The hand lifts the attached marker through the same motion.","focus":["model/person","model/marker"],"intent":"process","actions":[{"op":"rotate","target":"model/person.right_arm","axis":"z","by":65}]},{"say":"The arm returns while the marker remains attached.","focus":["model/person","model/marker"],"intent":"process","actions":[{"op":"rotate","target":"model/person.right_arm","axis":"z","by":-65}]}]}
	var original:=JSON.stringify(source)
	var result:=Semantic.compile(source)
	check(result.get("ok",false),"Forward reference attaches a new prop to an actual reusable hand: "+str(result.get("error","")))
	check(JSON.stringify(source)==original,"Attachment compilation preserves the author plan")
	if not result.get("ok",false):return
	var player:=Player.new()
	check(player.load_scene(result.slide.elements[0].scene),"Composed moving prop loads")
	if not player.compiled.spatial_scenes.has("d1_native"):return
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var ids: Dictionary=result.receipt.identities
	var hand: String=ids["model/person.right_hand"].spatial_part
	var marker: String=ids["model/marker"].spatial_part
	check(native.indexed[marker].parent==hand,"Prop uses real animated mesh parent, not a duplicated animation")
	player.seek(0.)
	var first:=Spec.world_states(native,player.inputs,player.clock)
	var relative: Transform3D=first[hand].transform.affine_inverse()*first[marker].transform
	player.seek(3.8)
	var moved:=Spec.world_states(native,player.inputs,player.clock)
	check(first[marker].transform.origin.distance_to(moved[marker].transform.origin)>.1,"Attached prop travels when hand moves")
	check((moved[hand].transform.affine_inverse()*moved[marker].transform).is_equal_approx(relative),"Hand and prop retain the exact relative pose")
	player.seek(7.9)
	check(Spec.world_states(native,player.inputs,player.clock)[marker].transform.is_equal_approx(first[marker].transform),"Reversed arm motion restores prop pose")
	check(result.receipt.layout_check.ok,"Composed attachment stays within readable native views")
	captures.append({"name":"composed_attachment","built":result})
	var broken: Dictionary=source.duplicate(true)
	broken.director.panels[0].options.parts[0].attach="person.nonexistent"
	var rejected:=Semantic.compile(broken)
	check(not rejected.get("ok",false),"Unknown joint cannot create an invented attachment")
	var scope:=preload("res://scripts/procedural_animation/semantic_repair.gd").compiler_scope(broken,str(rejected.get("field","")),str(rejected.get("error","")))
	check(scope.any(func(row):return row.target=={"section":"part","id":"model/marker","field":"attach"}),"Attachment failure scopes repair to its exact authored field")

func test_named_joint_contract() -> void:
	var spatial:=preload("res://scripts/procedural_animation/semantic_spatial.gd")
	var options: Dictionary={"view":"isometric","parts":[{"id":"door","shape":"hinged_door","size":[1.6,2.5,.42]},{"id":"indicator","shape":"sphere","size":[.12,.12,.12],"attach":"door.hinge","side":"center"}]}
	var made: Dictionary=spatial.compile(options,"model",[],4.)
	check(made.get("ok",false),"Explicit reusable dimensions equal the valid default; center joint attachment compiles: "+str(made.get("error","")))
	if made.get("ok",false):
		var anchor: String=made.aliases["model/door.hinge"]
		var child: String=made.aliases["model/indicator"]
		var node: Dictionary={}
		for entry: Dictionary in made.geometry.nodes:
			if entry.id==child:node=entry;break
		check(node.get("parent")==anchor and Vector3(float(node.position[0]),float(node.position[1]),float(node.position[2])).is_zero_approx(),"Named joint creates the actual parent frame at its center")
	var invalid: Dictionary=options.duplicate(true)
	invalid.parts[1].side="above"
	check(not spatial.compile(invalid,"model",[],4.).get("ok",false),"Offset attachment to a dimensionless joint is rejected rather than guessed")

func test_reciprocating_motion() -> void:
	var result:=build("bottle",[{"say":"The bottle slides back and forth along one straight axis.","focus":["model/subject"],"intent":"continuous","actions":[{"op":"reciprocate","target":"model/subject","axis":"x","distance":.5,"cycles":1}]},{"say":"The bottle ends at its initial position.","focus":["model/subject"],"intent":"result"}])
	if result.is_empty():return
	var player: RefCounted=result.player
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var id: String=result.built.receipt.identities["model/subject"].spatial_part
	player.seek(0.)
	var start: Transform3D=Spec.world_states(native,player.inputs,player.clock)[id].transform
	player.seek(.92)
	var right: Transform3D=Spec.world_states(native,player.inputs,player.clock)[id].transform
	player.seek(2.76)
	var left: Transform3D=Spec.world_states(native,player.inputs,player.clock)[id].transform
	check(is_equal_approx(right.origin.x-start.origin.x,.5) and is_equal_approx(left.origin.x-start.origin.x,-.5),"Reciprocating action moves both ways by the declared amplitude")
	player.seek(3.95)
	check(Spec.world_states(native,player.inputs,player.clock)[id].transform.is_equal_approx(start),"Reciprocation ends at rest without a jump")
	check(result.built.receipt.director_quality.ok,"Reciprocation is counted as real world movement")

func native_frames() -> void:
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1" or DisplayServer.get_name()=="headless":return
	var path:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if path.is_empty():return
	for case in captures:
		var built: Dictionary=case.built
		var player:=Player.new()
		if not player.load_scene(built.slide.elements[0].scene):continue
		var viewport:=SubViewport.new();viewport.size=Vector2i(960,520);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var canvas:=Canvas.new();canvas.size=Vector2(960,520);canvas.show_progress=false;viewport.add_child(canvas)
		for i in built.slide.beats.size():
			var window: Array=built.slide.beats[i].animation_windows.visual
			player.seek(lerpf(float(window[0]),float(window[1]),.5));player.playing=false
			canvas.show_checkpoint("generalist",player.snapshot())
			for frame in 3:await process_frame
			await RenderingServer.frame_post_draw
			var image:=viewport.get_texture().get_image()
			check(not image.is_empty(),"Native generalist frame exists")
			if not image.is_empty():check(image.save_png(path.path_join("generalist_%s_%02d.png"%[case.name,i+1]))==OK,"Native capture saved")
		viewport.queue_free();await process_frame


func test_composable_route() -> void:
	var source: Dictionary={"title":"A changing curved channel","director":{"panels":[{"id":"world","tool":"assembly","options":{"view":"top","parts":[{"id":"bed","shape":"group","offset":[0,0,0]},{"id":"channel","shape":"tube","material":"liquid","attach":"bed","offset":[0,0,0],"radius":.22,"flow_count":8,"path_spec":{"kind":"spline","points":[[-3,0,0],[-1,0,1.2],[1,0,-1.2],[3,0,0]],"segments":24},"morph_path_spec":{"kind":"spline","points":[[-3,0,0],[-1,0,2],[1,0,-2],[3,0,0]],"segments":24}}]}}]},"beats":[{"say":"Water travels along a curved channel.","focus":["world/channel"],"intent":"continuous","actions":[{"op":"flow","target":"world/channel","rate":.45}]},{"say":"The channel grows more curved while the water continues moving.","focus":["world/channel"],"intent":"transform","actions":[{"op":"deform","target":"world/channel","to":1}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Compact curved path and live tracers compile: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Morphing route loads")
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	check(native.paths.p2_mesh.size()==25 and native.paths.p2_flow==native.paths.p2_mesh,"Water tracers follow the actual channel geometry")
	player.seek(5.)
	var tube: Dictionary=native.indexed.p2_mesh
	var tracer: Dictionary=native.indexed.p2_flow
	var weight:=Spec.sample(tube,native.programs.p2_mesh,"deform",player.inputs,player.clock,0.)
	check(weight>0. and weight<1. and is_equal_approx(weight,Spec.sample(tracer,native.programs.p2_flow,"deform",player.inputs,player.clock,0.)),"Tube and particles share deformation during playback")
	var mesh: Mesh=preload("res://scripts/procedural_animation/spatial_geometry.gd").primitive(tube,native)
	check(mesh!=null and mesh.get_blend_shape_count()==1,"Native curved tube uses a real blend shape")
	check(built.receipt.director_quality.ok,"Changing route and moving tracers satisfy actual runtime motion audit")
	captures.append({"name":"composable_route","built":built})

func test_continuous_spin() -> void:
	var source: Dictionary={"title":"Joint hierarchy","director":{"panels":[{"id":"assembly","tool":"assembly","options":{"view":"isometric","parts":[{"id":"joint","shape":"group","offset":[0,0,0]},{"id":"wheel","shape":"torus","attach":"joint","offset":[0,0,0],"size":[2,.3,2]},{"id":"marker","shape":"box","attach":"wheel","offset":[.85,0,0],"size":[.15,.15,.15],"material":"copper"}]}}]},"beats":[{"say":"The marked wheel rotates around its center.","focus":["assembly/wheel"],"intent":"continuous","actions":[{"op":"spin","target":"assembly/wheel","axis":"y","rate":90}]},{"say":"The marker remains attached as the joint continues to turn.","focus":["assembly/wheel"],"intent":"continuous"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Continuous spin compiles: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Joint hierarchy loads")
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	player.seek(4.);var a: Vector3=Spec.world_states(native,player.inputs,player.clock).p3.transform.origin
	player.seek(5.);var b: Vector3=Spec.world_states(native,player.inputs,player.clock).p3.transform.origin
	check(a.distance_to(b)>.9 and is_equal_approx(a.length(),b.length()),"Sustained rotation preserves the attached marker radius across chunks")
	check(built.receipt.director_quality.ok,"Physical joint motion survives narration boundaries")
	captures.append({"name":"continuous_spin","built":built})

func test_camera_shot_and_graph() -> void:
	var source: Dictionary={"title":"Two views and related quantities","director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"isometric","parts":[{"id":"block","shape":"box","size":[2.,1.,.5]}]}},{"id":"plot","tool":"graph","options":{"traces":[{"quantity":"left_rate","label":"Left"},{"quantity":"right_rate","label":"Right"}],"argument":"parameter","range":[0,1],"x_label":"Progress","y_label":"Relative rate"}}]},"model":{"parameters":{"parameter":[0.,0.,1.]},"derived":{"left_rate":{"expression":"1-parameter","unit":"relative"},"right_rate":{"expression":"1+parameter","unit":"relative"}}},"beats":[{"say":"Inspect the block from its side.","focus":["model/block"],"intent":"inspect","shot":"side"},{"say":"The top view shows the same physical block.","focus":["model/block"],"intent":"inspect","shot":"top"},{"say":"Compare both model quantities on the same axes.","focus":["plot"],"intent":"comparison","actions":[{"op":"draw","target":"plot"}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Multiple camera shots and common graph compile: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Multiple views load")
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	player.seek(1.)
	var start: Dictionary=Spec.world_states(native,player.inputs,player.clock)
	var camera: Dictionary=native.spec.camera
	var x1:=Spec.sample(camera,native.camera_programs,"x",player.inputs,player.clock,float(camera.position[0]))
	player.seek(5.)
	var x2:=Spec.sample(camera,native.camera_programs,"x",player.inputs,player.clock,float(camera.position[0]))
	check(absf(x1-x2)>1.,"Shot changes native camera orientation")
	check(start==Spec.world_states(native,player.inputs,player.clock),"View changes do not change model geometry")
	var a: Dictionary=player.objects.d2_plot;var b: Dictionary=player.objects.d2_plot2
	check(a.y_min==b.y_min and a.y_max==b.y_max and a.legend!=b.legend,"Both traces share a single physical scale and distinct legends")
	check(absf(player.sample_point(a.id,.75).y-.25)<.001 and absf(player.sample_point(b.id,.75).y-1.75)<.001,"Graph values follow the declared mathematical model")
	captures.append({"name":"camera_and_graph","built":built})

func test_long_sustained_cadence() -> void:
	var beats: Array=[{"say":"The slider oscillates along its straight guide.","focus":["model/slider"],"intent":"continuous","actions":[{"op":"reciprocate","target":"model/slider","axis":"x","distance":.5,"cycles":2,"sustain":true}]}]
	for index in range(1,6):
		var beat: Dictionary={"say":"The slider continues its repeated motion.","focus":["model/slider"],"intent":"continuous"}
		if index==2:beat.actions=[{"op":"highlight","target":"model/slider"},{"op":"move","target":"model/marker","direction":"above","distance":.2}]
		beats.append(beat)
	beats.append({"say":"The slider now moves to its new position.","focus":["model/slider"],"intent":"process","actions":[{"op":"move","target":"model/slider","direction":"right","distance":1.}]})
	var source: Dictionary={"title":"Independent motions","director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"front","parts":[{"id":"slider","shape":"box","size":[1.,.4,.5],"material":"metal"},{"id":"marker","shape":"sphere","size":[.2,.2,.2],"offset":[0.,1.,0.]}]}}]},"beats":beats}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Long repeated motion with an independent action compiles: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Sustained scene loads through the native renderer")
	if not player.compiled.spatial_scenes.has("d1_native"):return
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var id: String=built.receipt.identities["model/slider"].spatial_part
	var marker: String=built.receipt.identities["model/marker"].spatial_part
	var node: Dictionary=native.indexed[id]
	check(node.has("track_repeats"),"Multi-cue oscillation stores a compact closed period")
	if not node.has("track_repeats"):return
	var window: Array=node.track_repeats.x[0]
	var period: float=float(window[1])-float(window[0])
	check(absf(period-1.9733333333)<.001 and is_equal_approx(float(window[2]),23.68),"Twelve cycles preserve their cadence across six cues")
	check(node.tracks.x.size()<12,"Long cycles do not exhaust the 24-key channel budget")
	for cycle in [0,3,6,11]:
		player.seek(float(cycle)*period+period*.25)
		var right: float=Spec.world_states(native,player.inputs,player.clock)[id].transform.origin.x
		player.seek(float(cycle)*period+period*.75)
		var left: float=Spec.world_states(native,player.inputs,player.clock)[id].transform.origin.x
		check(is_equal_approx(right,.5) and is_equal_approx(left,-.5),"Repeated motion keeps its amplitude and phase even after unrelated operations")
	player.seek(0.);var first: Dictionary=Spec.world_states(native,player.inputs,player.clock)
	player.seek(23.9);var rest: Dictionary=Spec.world_states(native,player.inputs,player.clock)
	check(is_equal_approx(rest[id].transform.origin.x,0.) and is_equal_approx(rest[marker].transform.origin.y-first[marker].transform.origin.y,.2),"Cycle rests and the independent physical action still executes")
	player.seek(27.9)
	check(is_equal_approx(Spec.world_states(native,player.inputs,player.clock)[id].transform.origin.x,1.),"A later explicit command begins at the exact rest pose")
	check(Spec.repeat_key_times(node,16.,20.).size()>=6,"Camera fitting receives extrema during later repeated periods")
	var invalid: Dictionary=node.duplicate(true)
	invalid.track_repeats.x[0][2]=23.1
	check(not Spec.channels(invalid,Spec.NODE_CHANNELS,PackedStringArray(),28.).get("ok",false),"Incomplete repeat periods cannot enter the native renderer")
	var quality: Array=built.receipt.director_quality.beats
	check(quality.size()==7 and quality.slice(0,6).all(func(row):return int(row.get("moving_intervals",0))>0),"Actual sampled motion is reported through the sustained narration")
	captures.append({"name":"long_sustained_cadence","built":built})

func test_native_route_follower() -> void:
	var source: Dictionary={"title":"Travel along a deforming route","director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"front","parts":[{"id":"route","shape":"tube","radius":.08,"path_spec":{"kind":"polyline","points":[[-2,0,0],[0,0,0],[2,0,0]]},"morph_path_spec":{"kind":"polyline","points":[[-2,0,0],[0,1,0],[2,0,0]]}},{"id":"vehicle","shape":"box","size":[.25,.25,.5],"material":"metal"},{"id":"cargo","shape":"sphere","attach":"vehicle","side":"above","size":[.15,.15,.15]}]}}]},"beats":[{"say":"The vehicle follows the declared route with its cargo.","focus":["model/vehicle","model/route"],"intent":"process","actions":[{"op":"follow","target":"model/vehicle","path":"model/route","to":.5,"orient":true}]},{"say":"The route changes shape while the same vehicle continues.","focus":["model/vehicle","model/route"],"intent":"process","actions":[{"op":"deform","target":"model/route","to":1},{"op":"follow","target":"model/vehicle","path":"model/route","to":1}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"A rigid object can travel along a shared deforming native route: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Route follower is admitted by the native document")
	if not player.compiled.spatial_scenes.has("d1_native"):return
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var vehicle: String=built.receipt.identities["model/vehicle"].spatial_part
	var cargo: String=built.receipt.identities["model/cargo"].spatial_part
	var route: String=native.indexed[vehicle].follow_path.id
	var source_nodes: Array=native.spec.nodes.filter(func(node):return node.id==route)
	check(source_nodes.size()==1 and source_nodes[0].has("path_spec") and source_nodes[0].has("morph_path_spec") and not source_nodes[0].has("path") and not source_nodes[0].has("morph_path"),"Canonical scene retains compact curve descriptors")
	if source_nodes.size()==1 and source_nodes[0].has("morph_path_spec"):
		check(native.paths[route]==Spec.procedural_path(source_nodes[0].path_spec) and native.indexed[route].morph_path==Spec.procedural_path(source_nodes[0].morph_path_spec),"Runtime geometry exactly expands both descriptors")
	check(native.follow_count==1 and native.order.find(native.indexed[route])<native.order.find(native.indexed[vehicle]),"Route dependencies are resolved before followers")
	var relative:=Transform3D.IDENTITY
	for at in [0.,1.4,3.9,5.2,7.95,1.4]:
		player.seek(float(at))
		var poses:=Spec.world_states(native,player.inputs,player.clock)
		var fraction:=Spec.sample(native.indexed[vehicle],native.programs[vehicle],"progress",player.inputs,player.clock,0.)
		var weight:=Spec.sample(native.indexed[route],native.programs[route],"deform",player.inputs,player.clock,0.)
		var points:=Spec.interpolate_path(native.paths[route],native.indexed[route].morph_path,weight)
		var expected: Vector3=poses[route].transform*Spec.path_point(Spec.path_metrics(points),fraction)
		check(poses[vehicle].transform.origin.distance_to(expected)<.0001,"Vehicle follows actual morphed geometry at arbitrary seek")
		var pose: Transform3D=poses[vehicle].transform
		var local: Transform3D=pose.affine_inverse()*poses[cargo].transform
		if at==0.:relative=local
		else:check(local.is_equal_approx(relative),"Rigid cargo stays attached while its parent follows the route")
	var invalid: Dictionary=source.duplicate(true)
	invalid.beats[0].actions[0].path="model/vehicle"
	check(not Semantic.compile(invalid).get("ok",false),"Invalid or self-referential route is not admitted")
	check(built.receipt.director_quality.ok,"Actual visible path motion passes the director audit")
	captures.append({"name":"native_route_follower","built":built})

func test_hidden_motion_not_credit() -> void:
	var source: Dictionary={"title":"Static visible geometry","director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"front","parts":[{"id":"subject","shape":"box","size":[2.,1.,1.]},{"id":"hidden","shape":"sphere","size":[.3,.3,.3],"bindings":{"alpha":"0","x":"sin(t)"}}]}}]},"beats":[{"say":"The visible object is claimed to be moving throughout this demonstration.","focus":["model/subject"],"intent":"continuous"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Hidden-motion diagnostic retains a structurally safe preview")
	if not built.get("ok",false):return
	var quality: Dictionary=built.receipt.director_quality
	check(not quality.ok and quality.issues.any(func(issue):return issue.code=="missing_physical_motion"),"Motion of invisible geometry cannot satisfy a physical-motion claim")
	check(quality.beats[0].changing_objects==0 and quality.beats[0].moving_intervals==0,"Static intervals report only visible physical changes")

func test_native_callouts() -> void:
	var source: Dictionary={"title":"A measured moving component","director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"front","parts":[{"id":"block","shape":"box","size":[1.,.6,.5],"material":"metal","offset":[0,0,0]}]}}]},"model":{"parameters":{"distance":[1,0,2]},"derived":{"travel":{"expression":"distance","unit":"m"}}},"beats":[{"say":"The block begins at its measured travel position.","focus":["model/block"],"intent":"inspect","annotations":[{"target":"model/block","text":"Travel","quantity":"travel","unit":"m"}]},{"say":"The same block moves while the travel measurement changes.","focus":["model/block"],"intent":"process","actions":[{"op":"move","target":"model/block","direction":"right","distance":.5},{"op":"sweep","quantity":"distance","to":2},{"op":"label","target":"model/block","text":"Moving block"}]},{"say":"The motion ends and the previous annotation disappears.","focus":["model/block"],"intent":"result"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Native authored callouts compile with their shared readout model: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Native callouts load through the ordinary scene document")
	if not player.compiled.spatial_scenes.has("d1_native"):return
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	check(native.spec.get("callouts",[]).size()==2 and built.receipt.lifecycle.get("native_callout_windows",[]).size()==2,"Only the two authored temporary captions are compiled")
	var font: Font=ThemeDB.fallback_font
	player.seek(1.)
	var first:=Layout.callout_layout(player,"d1_native",font)
	check(first.issues.is_empty() and first.entries.size()==1 and first.entries[0].text=="Travel · 1.00 m","The first caption displays the declared model quantity and unit")
	if first.entries.is_empty():return
	check((first.entries[0].shelf as Rect2).encloses(first.entries[0].rect),"Readable text fits its reserved shelf")
	player.seek(4.5)
	var second:=Layout.callout_layout(player,"d1_native",font)
	check(second.issues.is_empty() and second.entries.size()==1 and second.entries[0].text=="Moving block","The next cue replaces the first annotation")
	if second.entries.is_empty():return
	player.seek(7.6)
	var moved:=Layout.callout_layout(player,"d1_native",font)
	check(moved.issues.is_empty() and moved.entries.size()==1 and (moved.entries[0].anchor as Vector2).distance_to(second.entries[0].anchor)>5.,"The callout leader follows the actual moving geometry")
	var Ink=preload("res://scripts/procedural_animation/visual_layout.gd")
	var sample:=Ink.sample(player,Transform2D.IDENTITY,Rect2(0,76,960,427))
	check(sample.labels.any(func(row):return row.kind=="native_callout" and row.text=="Moving block"),"The renderer's exact annotation is included in layout evidence")
	check(Ink.sample_issues(sample,18.).is_empty(),"Native callout fits the actual artwork without overlapping text")
	player.seek(9.)
	check(Layout.callout_layout(player,"d1_native",font).entries.is_empty(),"Expired callouts are absent, including after arbitrary seeks")
	var invalid:=source.duplicate(true)
	invalid.beats[0].annotations[0].quantity="invented"
	check(not Semantic.compile(invalid).get("ok",false),"An undeclared native numerical readout is rejected")
	captures.append({"name":"native_callouts","built":built})

func test_switching_flow() -> void:
	var source: Dictionary={"title":"A branching transport route","director":{"panels":[{"id":"network","tool":"assembly","options":{"view":"top","parts":[{"id":"old","shape":"tube","radius":.12,"material":"liquid","offset":[0,0,0],"path_spec":{"kind":"polyline","points":[[-2,0,0],[0,0,1.5],[2,0,0]]}},{"id":"new","shape":"tube","radius":.12,"material":"liquid","offset":[0,0,0],"path_spec":{"kind":"line","from":[-2,0,0],"to":[2,0,0]}}]}}]},"beats":[{"say":"Particles initially travel along the longer curved route.","focus":["network/old"],"intent":"continuous","actions":[{"op":"flow","target":"network/old","rate":.4}]},{"say":"Flow switches to the short route while the old channel remains.","focus":["network/old","network/new"],"intent":"process","actions":[{"op":"stop_flow","target":"network/old","hide_tracers":true},{"op":"flow","target":"network/new","rate":.5}]},{"say":"Flow stops on the new route and particles remain visible.","focus":["network/new"],"intent":"result","actions":[{"op":"stop_flow","target":"network/new"}]},{"say":"Flow resumes along the same short channel.","focus":["network/new"],"intent":"continuous","actions":[{"op":"flow","target":"network/new","rate":.5}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Independent connected routes can start, stop and restart: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Flow-switch scene is admitted")
	if not player.compiled.spatial_scenes.has("d1_native"):return
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var old: Dictionary=native.indexed.p1_flow;var fresh: Dictionary=native.indexed.p2_flow
	check(native.indexed.has("p1_mesh") and native.indexed.has("p2_mesh"),"Changing flow preserves both actual channel meshes")
	player.seek(3.9)
	check(Spec.world_states(native,player.inputs,player.clock)[old.id].visible,"First branch is active")
	player.seek(5.)
	var state:=Spec.world_states(native,player.inputs,player.clock)
	check(not state[old.id].visible and state[fresh.id].visible and state.p1_mesh.visible,"Stopped tracer stream disappears without deleting the old physical channel")
	player.seek(8.1);var stopped:=Spec.sample(fresh,native.programs[fresh.id],"progress",player.inputs,player.clock,0.)
	player.seek(11.9)
	check(is_equal_approx(stopped,Spec.sample(fresh,native.programs[fresh.id],"progress",player.inputs,player.clock,0.)) and Spec.world_states(native,player.inputs,player.clock)[fresh.id].visible,"Stop holds its exact phase with stationary visible particles")
	player.seek(13.)
	check(Spec.sample(fresh,native.programs[fresh.id],"progress",player.inputs,player.clock,0.)>stopped,"Restart advances from the stopped phase")
	player.seek(9.)
	check(is_equal_approx(stopped,Spec.sample(fresh,native.programs[fresh.id],"progress",player.inputs,player.clock,0.)),"Stopped phase is deterministic on a backward seek")
	captures.append({"name":"switching_flow","built":built})

func test_parametric_surface_morph() -> void:
	var source: Dictionary={"title":"A changing curved surface","director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"isometric","parts":[{"id":"sheet","shape":"surface","size":[1,1,1],"material":"liquid","surface":{"x":"u","y":"0","z":"v","u":[-2,2],"v":[-1,1],"resolution":[12,8]},"morph_surface":{"x":"u","y":"0.3*sin(u*2)*cos(v*2)","z":"v"}}]}}]},"beats":[{"say":"The initially flat sheet bends into a curved surface.","focus":["model/sheet"],"intent":"transform","actions":[{"op":"deform","target":"model/sheet","to":1}]},{"say":"The sheet returns to the flat reference surface.","focus":["model/sheet"],"intent":"transform","actions":[{"op":"deform","target":"model/sheet","to":0}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Compact parametric deformation compiles: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Parametric deformation is admitted by canonical scene validation")
	if not player.compiled.spatial_scenes.has("d1_native"):return
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var node: Dictionary=native.indexed.p1_mesh
	var geometry: Dictionary=native.surface_morphs[node.id]
	check(geometry.base.size()==117 and geometry.target.size()==117 and geometry.faces.size()==192,"Both surfaces share a bounded fixed topology")
	var mesh: Mesh=preload("res://scripts/procedural_animation/spatial_geometry.gd").primitive(node,native)
	check(mesh!=null and mesh.get_blend_shape_count()==1,"Native surface geometry is a real blend-shape mesh")
	player.seek(2.)
	var middle:=Spec.sample(node,native.programs[node.id],"deform",player.inputs,player.clock,0.)
	check(middle>0. and middle<1.,"Surface deformation has actual intermediate geometry")
	player.seek(7.95)
	check(is_zero_approx(Spec.sample(node,native.programs[node.id],"deform",player.inputs,player.clock,0.)),"Reverse motion returns to its exact original shape")
	check(built.receipt.director_quality.ok,"Physical deformation passes visible motion audit")
	var invalid:=source.duplicate(true)
	invalid.director.panels[0].options.parts[0].morph_surface={"x":"0","y":"0","z":"0"}
	check(not Semantic.compile(invalid).get("ok",false),"Collapsing the shared surface grid is rejected")
	captures.append({"name":"parametric_surface_morph","built":built})

func test_stopping_rotation() -> void:
	var source: Dictionary={"title":"Stop and restart a rotating object","director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"top","parts":[{"id":"wheel","shape":"torus","size":[2,.5,2],"offset":[0,0,0]},{"id":"mark","shape":"box","size":[.2,.2,.2],"attach":"wheel","side":"center","offset":[.8,0,0],"color":"ffd285"}]}}]},"beats":[{"say":"The marked wheel rotates at a steady rate.","focus":["model/wheel"],"intent":"continuous","actions":[{"op":"spin","target":"model/wheel","rate":90}]},{"say":"The wheel stops and holds its current position.","focus":["model/wheel"],"intent":"result","actions":[{"op":"stop_spin","target":"model/wheel"}]},{"say":"Rotation restarts in the opposite direction.","focus":["model/wheel"],"intent":"continuous","actions":[{"op":"spin","target":"model/wheel","rate":-45}]},{"say":"The wheel stops again at its new angle.","focus":["model/wheel"],"intent":"result","actions":[{"op":"stop_spin","target":"model/wheel"}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"A marked wheel can stop, reverse and stop again: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Stop and reverse scene loads")
	if not player.compiled.spatial_scenes.has("d1_native"):return
	var native: Dictionary=player.compiled.spatial_scenes.d1_native
	var wheel: Dictionary=native.indexed.p1
	check(is_equal_approx(Spec.sample(wheel,native.programs.p1,"ry",[],5.,0.),360.) and is_equal_approx(Spec.sample(wheel,native.programs.p1,"ry",[],7.5,0.),360.),"First stop holds the exact terminal rotation")
	check(is_equal_approx(Spec.sample(wheel,native.programs.p1,"ry",[],13.,0.),180.),"Reverse spin continues from the held angle and stops without jumping")
	captures.append({"name":"stop_reverse_spin","built":built})

func test_repaired_subjects() -> void:
	var previous: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/recorded_director_failures_20261213.json"))
	var examples: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/repaired_generalist_examples_20261213.json"))
	check(examples is Array and examples.size()==3,"All three incomplete non-electrical provider plans have explicit corrected regression sources")
	if not examples is Array or not previous is Array:return
	for example: Dictionary in examples:
		var original: Dictionary={}
		for row: Dictionary in previous:
			if row.id==example.id:original=row.source;break
		check(not original.is_empty(),"A corrected example refers to an immutable recorded original")
		if original.is_empty():continue
		var script: String=" ".join(original.beats.map(func(beat):return beat.say))
		var built:=Semantic.compile(example.source,script)
		check(built.get("ok",false),"Corrected generalist source compiles: "+example.source.title+" / "+str(built.get("error","")))
		if not built.get("ok",false):continue
		check(built.narration==script,"Corrected source preserves every original word")
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Corrected source loads in the real renderer")
		check(built.receipt.layout_check.ok,"Corrected example layout: "+example.source.title+" / "+JSON.stringify(built.receipt.layout_check.issues))
		check(built.receipt.director_quality.ok,"Corrected example physical progression: "+example.source.title+" / "+JSON.stringify(built.receipt.director_quality.issues))
		captures.append({"name":"corrected_"+str(examples.find(example)+1),"built":built})
		print("CORRECTED_GENERALIST "+JSON.stringify({"title":example.source.title,"source_bytes":JSON.stringify(example.source).to_utf8_buffer().size(),"cues":built.slide.beats.size(),"quality":built.receipt.director_quality.ok,"layout":built.receipt.layout_check.ok,"compile_ms":built.receipt.compile_ms}))

func run() -> void:
	test_repaired_subjects()
	test_stopping_rotation()
	test_switching_flow()
	test_parametric_surface_morph()
	test_native_callouts()
	test_native_route_follower()
	test_hidden_motion_not_credit()
	test_long_sustained_cadence()
	test_camera_shot_and_graph()
	test_composable_route();test_continuous_spin()
	create_timer(120.).timeout.connect(func():quit(1))
	test_asset("cell","nucleus",10);test_asset("tree","trunk",10);test_asset("arch_bridge","arch",8)
	test_joint();test_door();test_composed_attachment();test_named_joint_contract();test_reciprocating_motion()
	await native_frames()
	print("DIRECTOR_GENERALIST "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks)+" failures="+JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
