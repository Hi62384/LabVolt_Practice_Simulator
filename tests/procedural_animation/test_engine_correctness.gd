extends SceneTree
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Motion=preload("res://scripts/procedural_animation/motion_math.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("run")
func check(value: bool,label: String) -> void:
	checks+=1
	if not value:failures.append(label);push_error(label)

func base(objects: Array) -> Dictionary:
	return {"version":2,"title":"Reusable engine correctness","duration":12.,"objects":objects}

func shared_wave() -> Dictionary:
	return {"version":2,"title":"One shared quantity","duration":12.,"parameters":{"amp":[2.,.5,4.],"frequency":[.25,.25,2.],"phase":[0.,-.5,.5]},"derived":{"angular":{"expression":"tau*frequency","unit":"rad/s"},"signal":{"expression":"amp*sin(angular*sim_t+phase)","unit":"A"}},"simulation":{"clock":"presentation","rate":1.,"period":0.},"objects":[{"id":"arrow","type":"arrow","x":250,"y":180,"height":0,"bindings":{"width":"50*signal"},"quantity":{"name":"signal","channel":"vector_x","scale":50,"unit":"A"}},{"id":"readout","type":"value","x":400,"y":160,"bindings":{"value":"signal"},"unit":"A","quantity":{"name":"signal","channel":"value","unit":"A"}},{"id":"plot","type":"graph","x":80,"y":230,"width":800,"height":260,"x_min":0,"x_max":4,"y_min":-4,"y_max":4,"x_label":"time (s)","y_label":"Current (A)","model":{"quantity":"signal","argument":"sim_t"},"bindings":{"cursor":"fmod(sim_t,1/frequency)"}}]}

func run() -> void:
	var nested:=base([{"id":"assembly","type":"group","x":200,"y":200,"rotation":90,"scale":2,"children":[{"id":"arm","type":"group","x":10,"y":0,"children":[{"id":"tip","type":"circle","x":"20px","y":"0","radius":"5px","tracks":{"x":{"values":[[0,20],[4,60]],"easing":"linear"},"y":{"values":[[0,0],[4,40]],"easing":"smooth"}}}]}]}])
	var normal:=Document.normalize_authoring_scene(nested)
	check(normal.ok and normal.scene.objects.size()==3,"Nested mechanical geometry expands without deleting parts")
	check(normal.scene.objects[2].parent=="arm" and normal.scene.objects[1].parent=="assembly","Nested local transforms retain their original parents")
	check(nested.objects[0].has("children") and Document.normalize_authoring_scene(normal.scene).repairs.is_empty(),"Normalization is immutable and idempotent")
	var player:=Player.new()
	check(player.load_scene(nested),"Nested assemblies compile after lossless normalization")
	player.seek(1.)
	check(absf(player.property(player.objects.tip,"x")-30.)<.0001 and absf(player.property(player.objects.tip,"y")-6.25)<.0001,"Per-channel linear and smooth easing remain different")
	var tip: Vector2=player.object_pose(player.objects.tip).transform.origin
	check(tip.distance_to(Vector2(187.5,280.))<.001,"Flattened nested geometry keeps exact transformed coordinates")
	var measured:=base([{"id":"physical","type":"group","x":200,"y":200,"rotation":30,"scale":2.},{"id":"a","type":"circle","parent":"physical","radius":8.},{"id":"b","type":"circle","parent":"physical","x":100.,"radius":8.},{"id":"anchored","type":"circle","radius":5.,"anchor":{"to":"b","side":"center"}},{"id":"trail","type":"path","parent":"physical","points":[[0,0],[100,0]]},{"id":"follower","type":"circle","radius":5.,"follow":{"path":"trail","progress":".5"}},{"id":"readout","type":"value","x":400,"y":400,"bindings":{"value":"gap"}}])
	measured.measurements=[{"id":"gap","type":"distance","source":"a","target":"b"},{"id":"heading","type":"angle","source":"a","target":"b"},{"id":"attached_gap","type":"distance","source":"a","target":"anchored"},{"id":"half_gap","type":"distance","source":"a","target":"follower"}]
	check(player.load_scene(measured),"Physical measurements compile with nested scale, rotation, attachments and a follower")
	check(absf(player.measurements.gap-200.)<.001 and absf(player.measurements.heading-30.)<.001 and absf(player.measurements.attached_gap-200.)<.001 and absf(player.measurements.half_gap-100.)<.001,"Independent model measurements include real physical scale and rotation")
	var composed:=measured.duplicate(true)
	composed.composition={"layout":"single","subjects":["physical"]}
	check(player.load_scene(composed),"Semantic fitting retains a measurement-driven readout")
	if player.objects.has("a"):
		check(not is_equal_approx(player.presentation_scale(player.objects.a),1.),"Measurement regression exercises a nontrivial presentation gain")
		check(absf(player.measurements.gap-200.)<.001 and absf(player.measurements.heading-30.)<.001 and absf(player.measurements.attached_gap-200.)<.001 and absf(player.measurements.half_gap-100.)<.001 and absf(player.property(player.objects.readout,"value")-200.)<.001,"Presentation fitting cannot change physical distance, direction, attachment, follower or readout values")
		check(absf((player.object_pose(player.objects.a).transform.origin as Vector2).distance_to(player.object_pose(player.objects.b).transform.origin)-200.*player.presentation_scale(player.objects.a))<.001,"Rendered geometry still receives its complete presentation scale")
	var hidden_measurement:=measured.duplicate(true)
	hidden_measurement.objects[0].start=2.
	check(player.load_scene(hidden_measurement),"A physical assembly may begin after its measurement timeline")
	player.seek(1.)
	check(absf(player.measurements.gap-200.)<.001 and absf(player.measurements.heading-30.)<.001 and absf(player.measurements.attached_gap-200.)<.001 and absf(player.measurements.half_gap-100.)<.001,"Hiding a physical parent preserves its model position, rotation and scale in measurements")
	var conflict:=nested.duplicate(true)
	conflict.objects[0].children[0].parent="other"
	check(not Document.compile(conflict).ok,"Conflicting nested parent is rejected rather than silently reassigned")
	conflict=nested.duplicate(true);conflict.objects[0].children[0].children[0].tracks.x.easing="unsupported"
	check(not Document.compile(conflict).ok,"Unsupported wrapped easing is not discarded")
	conflict=nested.duplicate(true);conflict.objects[0].children[0].children[0].id="arm"
	check(not Document.compile(conflict).ok,"Duplicate IDs in expanded assemblies are rejected")
	var graph_alias:=base([{"id":"plot","type":"graph","x":100,"y":100,"width":"700px","height":"360px","graph":{"function":"sin(u)","x_min":0,"x_max":4,"y_min":-1,"y_max":1,"x_label":"x","y_label":"y","legend":["curve"],"cursor":"t"}}])
	var graph_normal:=Document.normalize_authoring_scene(graph_alias)
	check(graph_normal.ok and graph_normal.scene.objects[0].legend=="curve" and graph_normal.scene.objects[0].bindings.cursor=="t" and graph_normal.scene.objects[0].has("marker"),"Nested graph, single legend and cursor shorthand preserve their values")
	check(Document.compile(graph_alias).ok,"Canonicalized graph compiles locally without a paid repair")
	graph_alias.objects[0].function="cos(u)"
	check(not Document.compile(graph_alias).ok,"Conflicting nested and direct graph functions are rejected")
	var fixture: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/recorded_failures/2026_12_06/ac_current.json"))
	var response: Dictionary=JSON.parse_string(fixture.responses[0].response_text)
	var original: Dictionary=response.minisegments[0].slide.elements[0].scene
	check(Document.compile(original).ok,"Exact recorded AC provider document normalizes its one-entry legend")
	check(player.load_scene(original),"Exact original AC geometry loads unchanged for numerical reproduction")
	player.seek(3.,3.)
	var wrong: Vector2=player.graph_cursor(player.objects.graph)
	check(wrong.x==.75 and wrong.y>.9 and absf(player.sample_quantity({"object":"current_arrow","channel":"vector_x"})+100.)<.001,"Reproduced original graph at positive 0.924 while current is negative 100")
	var recorded_report:=Document.numerical_report(original)
	check(not recorded_report.ok and recorded_report.issues.any(func(issue):return issue.get("code")=="synchronization_mismatch"),"Missing authored relations cannot hide the exact AC synchronization failure")
	check(recorded_report.relationships.relations.any(func(rule):return rule.origin=="identical_legacy_formula" and not rule.passed and rule.maximum_residual>1.),"Numerical export contains actual graph/current disagreement evidence")
	var corrected:=original.duplicate(true)
	for item: Dictionary in corrected.objects:
		if item.id=="graph":item.bindings.cursor="fmod(sim_t,4)"
	check(Document.relationship_report(corrected).ok,"Correct domain cursor restores the independent physical/graph relation")
	for item: Dictionary in corrected.objects:
		if item.id=="graph":item.bindings.cursor="fmod(sim_t,4)/4";item.cursor_mode="normalized"
	check(Document.relationship_report(corrected).ok,"Explicit normalized mode converts progress into domain coordinates")
	check(player.load_scene(corrected),"Explicit cursor representation loads")
	for at in [0.,.5,1.,2.,3.,3.999,4.,5.,7.,8.,11.]:
		player.seek(minf(float(at),6.),float(at))
		var marker:=player.graph_cursor(player.objects.graph)
		if not player.visible_at_time(player.objects.graph):continue
		var expected:=sin(TAU*fposmod(float(at),4.)/4.)
		check(absf(marker.y-expected)<.0001,"Correct peaks/zero crossings/repeated cycles at "+str(at))
	var shared:=shared_wave()
	check(Document.numerical_report(shared).ok,"Shared graph model and independent displayed quantity encodings agree")
	var implicit_normalized:=shared.duplicate(true)
	implicit_normalized.objects[2].cursor_mode="normalized";implicit_normalized.objects[2].bindings={"x_min":"-amp","x_max":"2*amp"}
	check(player.load_scene(implicit_normalized),"Shared graph can supply a normalized cursor for an explicit bound domain")
	player.set_live_parameters({"amp":3.});player.seek(1.,1.)
	check(absf(player.property(player.objects.plot,"cursor")-4./9.)<.000001 and absf(player.graph_cursor(player.objects.plot).x-1.)<.000001 and absf(player.graph_cursor(player.objects.plot).y-3.)<.000001,"Implicit normalized cursor retains the live model time under a parameter-dependent domain")
	implicit_normalized.objects[2].tracks={"x_max":[[0,6],[12,8]]};implicit_normalized.objects[2].bindings.erase("x_max")
	check(not Document.compile(implicit_normalized).ok,"A keyframed domain requires explicit normalized cursor coordinates instead of silently reinterpreting time")
	var colliding_rule:=shared.duplicate(true)
	colliding_rule.relations=[{"id":"quantity_arrow","target":{"object":"readout","channel":"value"},"expected":"signal"}]
	var rule_report:=Document.relationship_report(colliding_rule)
	check(rule_report.ok and rule_report.relations.size()==4,"An authored rule cannot overwrite a mandatory shared-quantity relationship by matching its old generated ID")
	check(player.load_scene(shared),"Shared graph without copied physical formula loads")
	check(not player.compiled.animated_plots.plot,"Shared model time plots cache their fixed geometry instead of rebuilding every frame")
	for amplitude in [.5,1.75,4.]:
		for frequency in [.25,.5,1.,2.]:
			player.set_live_parameters({"amp":amplitude,"frequency":frequency,"phase":.37})
			for fraction in [0.,.125,.25,.5,.75,.999,1.,1.25,2.75]:
				var at:=float(fraction)/float(frequency)
				player.seek(1.,at)
				var expected:=float(amplitude)*sin(TAU*float(frequency)*at+.37)
				check(absf(player.graph_cursor(player.objects.plot).y-expected)<.0001,"Shared plot samples correct independent amplitude/frequency/phase")
				check(absf(player.sample_quantity({"object":"arrow","channel":"vector_x"})-expected*50.)<.001,"Actual transformed arrow agrees with independently calculated model")
	var snapshot:=player.snapshot()
	var restored:=Player.new()
	check(restored.restore_checkpoint(snapshot) and restored.graph_cursor(restored.objects.plot).is_equal_approx(player.graph_cursor(player.objects.plot)),"Seek/replay checkpoint preserves graph and physics clocks")
	player.playing=false
	var paused:=player.graph_cursor(player.objects.plot)
	player.advance(.5)
	check(player.graph_cursor(player.objects.plot).is_equal_approx(paused),"Paused playback freezes both graph and physical state")
	player.playing=true;player.speed=2.;player.advance(.25)
	check(absf(player.presentation_clock-float(snapshot.presentation_clock)-.5)<.0001,"Playback speed changes the shared clock exactly once")
	var broken:=shared.duplicate(true);broken.objects[0].rotation=180.
	check(not Document.numerical_report(broken).ok,"Actual rotated vector catches a physical-direction error despite identical binding text")
	broken=shared.duplicate(true);broken.objects[0].progress=.5
	check(not Document.numerical_report(broken).ok,"Partial displayed vector length is not mistaken for the full mathematical magnitude")
	broken=shared.duplicate(true);broken.objects[2].bindings.cursor="fmod(sim_t,1/frequency)/4"
	check(not Document.numerical_report(broken).ok,"A wrong domain cursor fails even with a shared graph model")
	broken=shared.duplicate(true);broken.objects[0].quantity.unit="V"
	check(not Document.compile(broken).ok,"Conflicting declared units cannot pass structural validation")
	var circuit:=base([{"id":"assembly","type":"group","x":100,"y":100,"bindings":{"rotation":"10*t"}},{"id":"source","type":"component","symbol":"ac_source","parent":"assembly","x":100,"y":100,"width":80,"height":40,"rotation":90,"origin":"center"},{"id":"load","type":"component","symbol":"resistor","parent":"assembly","x":400,"y":100,"width":80,"height":40,"rotation":90,"origin":"center","bindings":{"width":"80+2*t"}},{"id":"upper","type":"path","parent":"assembly","connection":{"from":{"object":"source","socket":"terminal_a"},"to":{"object":"load","socket":"terminal_a"},"route":"horizontal_first"}},{"id":"lower","type":"path","parent":"assembly","connection":{"from":{"object":"source","socket":"terminal_b"},"to":{"object":"load","socket":"terminal_b"},"route":"vertical_first"}},{"id":"label","type":"text","text":"load","font":24,"anchor":{"to":"load","socket":"terminal_b","offset":[15,15],"rotate":true},"label_orientation":"screen"}])
	circuit.topology={"closed":true,"components":["source","load"],"connections":["upper","lower"]}
	var compiled:=Document.compile(circuit)
	check(compiled.ok,"Connected circuit compiles from transformed terminal references: "+str(compiled.get("error","")))
	var moved_terminal:=circuit.duplicate(true);moved_terminal.objects[1].sockets={"terminal_a":[20,20]}
	check(not Document.compile(moved_terminal).ok,"A custom socket cannot move a built-in electrical terminal away from actual rendered leads")
	moved_terminal.objects[1].sockets.terminal_a=[0,20]
	check(Document.compile(moved_terminal).ok,"A legacy explicit socket matching the real terminal remains compatible")
	check(player.load_scene(circuit),"Connected electrical/mechanical assembly loads")
	for at in [0.,.5,2.,5.,11.9]:
		player.seek(at)
		for path_id in ["upper","lower"]:
			var path: Dictionary=player.objects[path_id]
			var geometry: Dictionary=player.path_geometry(path_id)
			var transform: Transform2D=player.object_pose(path).transform
			var start: Vector2=transform*geometry.points[0]
			var end: Vector2=transform*geometry.points[-1]
			check(start.distance_to(player.socket_world(path.connection.from.object,path.connection.from.socket))<.001 and end.distance_to(player.socket_world(path.connection.to.object,path.connection.to.socket))<.001,"Wire endpoints remain on animated/rotated terminals")
		check(absf(rad_to_deg((player.object_pose(player.objects.label).transform as Transform2D).get_rotation()))<.001,"Attached annotation remains upright while its assembly rotates")
	var open:=circuit.duplicate(true);open.topology.connections=["upper"]
	check(not Document.compile(open).ok,"A circuit declared closed rejects an unconnected return path")
	var bypass:=circuit.duplicate(true)
	bypass.objects.append({"id":"bypass","type":"path","connection":{"from":{"object":"load","socket":"terminal_a"},"to":{"object":"load","socket":"terminal_b"}}})
	bypass.topology.connections.append("bypass")
	check(not Document.compile(bypass).ok,"Accidental ideal-wire bypass of a load is rejected")
	var cycle:=circuit.duplicate(true);cycle.objects[1].anchor={"to":"upper","side":"center"}
	check(not Document.compile(cycle).ok,"Socket/connection/anchor dependency cycle is rejected")
	for vector in [Vector2.ZERO,Vector2(100,0),Vector2(-100,0),Vector2(0,-80),Vector2(-40,80)]:
		var arrow:=Motion.arrow_geometry(Vector2.ZERO,vector,5.)
		if vector==Vector2.ZERO:check(arrow.is_empty(),"Zero vector leaves no arrowhead")
		else:check((arrow.head[0] as Vector2).distance_to(vector)<.001,"Signed/diagonal arrowhead is exactly at its endpoint")
	print("ENGINE_CORRECTNESS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," failures=",JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
