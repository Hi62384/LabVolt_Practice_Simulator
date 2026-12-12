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

func run() -> void:
	create_timer(120.).timeout.connect(func():quit(1))
	test_asset("cell","nucleus",10);test_asset("tree","trunk",10);test_asset("arch_bridge","arch",8)
	test_joint();test_door()
	await native_frames()
	print("DIRECTOR_GENERALIST "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks)+" failures="+JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
