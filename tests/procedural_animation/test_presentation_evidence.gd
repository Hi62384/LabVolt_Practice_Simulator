extends SceneTree
const Evidence=preload("res://scripts/campus/academics/presentation_evidence.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Review=preload("res://scripts/campus/academics/rendered_presentation_review.gd")
const NativeFixture=preload("res://tests/procedural_animation/test_shared_state_native.gd")
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:call_deferred("run")
func check(value: bool,label: String) -> void:
	checks+=1
	if not value:failures.append(label);push_error(label)

func run() -> void:
	var spec:=NativeFixture.fixture()
	for item: Dictionary in spec.objects:
		if item.id=="graph":item.cursor_mode="normalized";item.bindings={"cursor":"fmod(sim_t,4)/4"}
	spec.objects.append({"id":"particles","type":"particles","points":[[0,0],[200,0]],"x":100,"y":450,"count":4,"motion":"flow","rate":.1,"carrier":"packet"})
	var player:=Player.new()
	check(player.load_scene(spec),"Shared-state evidence fixture compiles")
	player.playing=false
	player.seek(3.,3.)
	var marker:=Evidence.object_sample(player,player.objects.graph,Transform2D.IDENTITY)
	check(marker.cursor==.75 and marker.cursor_mode=="normalized" and marker.cursor_argument==3. and absf(float(marker.graph_value[1])+1.)<.0001,"Exported cursor evidence uses the actual normalized-domain conversion and shared graph model")
	check(marker.marker_pixels[0]>800. and marker.marker_pixels[1]>380.,"Exported negative-peak marker uses actual graph pixel coordinates")
	var doc: Dictionary={"elements":[{"id":"view","kind":"animation","scene":spec,"rect":Rect2(0,0,960,520)}],"beats":[]}
	for index in 3:doc.beats.append({"id":"beat_"+str(index),"narration":"Watch this cycle change direction.","animation_windows":{"view":[0.,4.]}})
	var plan:=Evidence.sample_plan(doc,{"beat_durations":[4.,4.,4.],"max_frames":8,"timing_source":"measured_fixture"})
	check(plan.frames.size()==8 and plan.uncovered_beats.is_empty(),"Eight-frame review keeps beginning/end and all three beats")
	check(plan.frames[0].neutral_seconds==0. and plan.frames[-1].neutral_seconds==12.,"Review retains true initial and final states")
	check("positive_extremum" in plan.selected_event_kinds and "negative_extremum" in plan.selected_event_kinds,"Diversity selection retains opposite signed extrema instead of repeated crossings")
	check(plan.frames.any(func(frame):return absf(fposmod(float(frame.neutral_seconds),4.)-1.)<.3),"Selected frame shows positive waveform peak")
	check(plan.frames.any(func(frame):return absf(fposmod(float(frame.neutral_seconds),4.)-3.)<.3),"Selected frame shows negative waveform peak")
	check(plan.frames.any(func(frame):return "zero_crossing" in frame.event_kinds or absf(fposmod(float(frame.neutral_seconds),2.))<.01),"Selected evidence also includes zero current")
	var long_doc: Dictionary=doc.duplicate(true)
	long_doc.beats=[]
	for index in 12:long_doc.beats.append({"id":"cycle_"+str(index),"narration":"Watch this cycle change direction.","animation_windows":{"view":[0.,4.]}})
	var long_plan:=Evidence.sample_plan(long_doc,{"max_frames":8})
	check(long_plan.frames.size()==8,"Long lesson does not require more paid review images")
	check(["positive_extremum","negative_extremum","zero_crossing"].all(func(kind):return kind in long_plan.selected_event_kinds),"Long cyclic lesson reserves positive, negative and zero states before midpoint fill")
	var keys: Dictionary={}
	for frame: Dictionary in plan.frames:
		var key:=str(frame.beat_index)+":"+str(roundi(float(frame.neutral_seconds)*1000.))
		check(not keys.has(key),"Coincident event sources do not consume duplicate review frames")
		keys[key]=true
	var samples: Array=[]
	var started:=Time.get_ticks_usec()
	for index in 17:
		var at:=float(index)*.25
		player.seek(at,at)
		samples.append(Evidence.sample({"view":player},doc,{"id":"continuous"},at,Vector2i(1600,700)))
	var metrics:=Evidence.summarize(samples)
	check(float(metrics.objects["view.current"].distance_pixels)>100. and float(metrics.objects["view.current"].origin_distance_pixels)<.001,"A changing current arrow has real measured ink motion despite a fixed origin")
	check("endpoint" in metrics.objects["view.current"].motion_channels,"Vector motion identifies the displayed endpoint channel")
	check(float(metrics.objects["view.graph"].distance_pixels)>200. and float(metrics.objects["view.graph"].origin_distance_pixels)<.001,"Graph marker travel is present in the moving-object summary")
	check("graph_marker" in metrics.objects["view.graph"].motion_channels,"Graph motion is attributed to the marker")
	check(float(metrics.objects["view.particles"].distance_pixels)>20. and float(metrics.objects["view.particles"].origin_distance_pixels)<.001,"Carrier motion is measured using particle positions, not container origin")
	var provider:=Review.provider_evidence({"motion_analysis":metrics})
	check(provider.motion.moving_objects.has("view.current") and provider.motion.moving_objects.has("view.graph") and provider.motion.moving_objects.has("view.particles"),"Provider review receives fixed-origin vector, marker and carrier motion")
	check(provider.motion.moving_objects["view.current"].origin_travel_px==0. and "endpoint" in provider.motion.moving_objects["view.current"].motion_channels,"Provider metadata distinguishes ink travel from object translation")
	check(provider.motion.moving_objects.has("view.reading") and provider.motion.moving_objects["view.reading"].value_changes>0,"A changing numerical readout remains reviewable even without geometric travel")
	check(samples[0].generated_annotations.view.size()>=7,"Generated graph ticks, units and terminal signs are included in frame evidence")
	check(samples[0].objects.keys().any(func(id):return "::x_label::" in str(id)),"Graph-axis text is individually inspectable with actual bounds and font size")
	var collision:=spec.duplicate(true)
	collision.objects.append({"id":"caption","type":"text","text":"obstruction","x":640,"y":475,"font":24})
	collision.objects.append({"id":"curve_caption","type":"text","text":"covering curve","x":600,"y":175,"font":24})
	check(player.load_scene(collision),"Deliberately colliding fixture remains structurally renderable")
	player.seek(1.)
	var overlap:=Evidence.sample({"view":player},doc,{"id":"overlap"},1.,Vector2i(1600,700))
	check(overlap.label_overlaps.any(func(pair):return "::x_label::" in str(pair.a)+str(pair.b)),"Authored labels colliding with renderer-generated axis labels are reported")
	check(not overlap.graph_label_overlaps.is_empty(),"Visible plot ink passing through an annotation is reported")
	check(overlap.layout_issues.any(func(issue):return issue.code=="label_overlap"),"Detailed frame metadata carries deterministic layout failures")
	var reset_samples: Array=[{"presentation_seconds":0.,"beat":"a","objects":{"p":{"visible":true,"position_pixels":[0,0],"rotation_degrees":0.,"type":"particles","particles":[{"index":0,"generation":0,"position_pixels":[190,0]}]}}},{"presentation_seconds":.1,"beat":"a","objects":{"p":{"visible":true,"position_pixels":[0,0],"rotation_degrees":0.,"type":"particles","particles":[{"index":0,"generation":1,"position_pixels":[5,0]}]}}}]
	check(Evidence.summarize(reset_samples).objects.p.distance_pixels==0.,"Particle replenishment is not mistaken for fast physical travel")
	var output:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if not output.is_empty():
		var file:=FileAccess.open(output.path_join("presentation_evidence.json"),FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify({"plan":plan,"motion":metrics,"overlap":overlap,"checks":checks,"failures":failures},"\t"));file.close()
	print("PRESENTATION_EVIDENCE ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," measured_us=",Time.get_ticks_usec()-started," failures=",JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
