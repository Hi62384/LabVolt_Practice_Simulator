extends SceneTree
## Real compiler/playback checks for unfamiliar declarative assets, not a
## separate implementation of the geometry or timing algorithms.
const Construction=preload("res://scripts/procedural_animation/construction.gd")
const Geometry=preload("res://scripts/procedural_animation/construction_geometry.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
var checks: int=0
var failures: Array[String]=[]

func _initialize() -> void:call_deferred("run")
func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);push_error(message)

static func instrument() -> Dictionary:
	# An explicitly authored hypothetical instrument. This demonstrates unseen
	# construction, without asserting a historical object or acoustic simulation.
	return {"version":2,"title":"Constructing a new instrument","duration":8.,"derived":{"vibration":{"expression":"6*sin(tau*sim_t/2)","unit":"px"}},"construction":{"recipes":{"reedbox":{"parameters":{"count":7,"span":196.,"ink":"ffc671"},"parts":[
		{"id":"body","type":"round_rect","x":-130.,"y":-90.,"width":"=span+64","height":180.,"radius":24.,"fill":"173b4c"},
		{"id":"hole","type":"ellipse","x":35.,"y":25.,"width":74.,"height":96.,"fill":"071a28"},
		{"id":"bridge","type":"round_rect","x":-100.,"y":-50.,"width":"$span","height":18.,"fill":"765d46","radius":5.},
		{"id":"tines","repeat":{"kind":"line","count":"$count","step":["=span/(count-1)",0]},"x":-100.,"y":-40.,"parts":[{"id":"tine","type":"line","width":0.,"height":"=110-7*i","stroke":5.,"color":"$ink","bindings":{"x":"vibration"}}]},
		{"id":"pins","repeat":{"kind":"line","count":"$count","step":["=span/(count-1)",0]},"x":-100.,"y":-42.,"parts":[{"id":"pin","type":"circle","radius":4.,"fill":"$ink","color":"$ink"}]},
		{"id":"arm","type":"group","x":-60.,"y":-120.,"children":[{"id":"pick","type":"polygon","points":[[-8.,-20.],[9.,-20.],[0.,13.]],"fill":"46dfc1"}]}
	],"actions":[{"op":"rotate","target":"pick","at":1.,"duration":1.,"to":35.}]}},"parts":[{"id":"new","use":"reedbox","x":270.,"y":270.},{"id":"plot","type":"graph","x":530.,"y":140.,"width":380.,"height":300.,"x_min":0.,"x_max":8.,"y_min":-8.,"y_max":8.,"model":{"quantity":"vibration","argument":"sim_t"},"x_label":"Time (s)","y_label":"Displacement (px)","color":"46dfc1"}],"actions":[{"op":"draw","target":"plot","at":0.,"duration":2.}]}}

func test_novel_asset() -> void:
	var source: Dictionary=instrument()
	var before: String=JSON.stringify(source)
	var built: Dictionary=Construction.expand(source)
	check(built.ok,"Inline unfamiliar assembly expands: "+str(built.get("error","")))
	if not built.ok:return
	print("CONSTRUCTION_METRICS "+JSON.stringify(built.metrics))
	check(JSON.stringify(source)==before,"Expansion does not mutate source recipes, repeated parts, arguments or actions")
	check(not built.scene.has("construction") and built.metrics.expanded_objects>built.metrics.authored_parts*2,"Small description expands to a detailed canonical assembly")
	check(built.metrics.source_bytes==before.to_utf8_buffer().size() and built.metrics.expanded_bytes==JSON.stringify(built.scene).to_utf8_buffer().size(),"Compression receipt measures actual UTF-8 input/output")
	check(built.source_map.has("new_tines_6_tine") and "parts@new_tines_6" in str(built.source_map.new_tines_6_tine),"Every generated detail traces to its repeated source")
	var checked: Dictionary=Document.compile(JSON.parse_string(before))
	check(checked.ok,"Actual JSON provider numbers compile through production Document: "+str(checked.get("error","")))
	if not checked.ok:return
	# Godot's parsed JSON numbers are floats; a re-serialized dictionary can
	# therefore have different byte spelling from directly authored integers.
	var direct: Dictionary=Document.compile(source)
	check(direct.ok and direct.construction_metrics==built.metrics and checked.construction_metrics.expanded_objects==built.metrics.expanded_objects,"Document preserves construction metrics outside canonical scene")
	var again: Dictionary=Construction.expand(built.scene)
	check(again.ok and again.scene==built.scene and again.metrics.is_empty() and again.source_map.is_empty(),"Expanded scenes are idempotent and do not manufacture another receipt")
	var player:=Playback.new()
	check(player.load_scene(source),"Production playback accepts declarative construction")
	if player.scene.is_empty():return
	check(player.objects.new_body.width==260. and player.objects.new_tines_6_tine.height==68.,"Fixed dimensions and repeat-index arithmetic generate geometry")
	check(player.objects.new_pick.parent=="new_arm" and player.objects.new_pick.tracks.rotation.size()==3,"Recipe actions resolve IDs nested inside ordinary groups")
	player.seek(.5)
	check(is_equal_approx(player.property(player.objects.new_tines_3_tine,"x"),6.),"Repeated mechanical depiction reads the same shared model as the graph")
	check(absf(player.sample_point("plot",.5).y-6.)<.00001,"Graph and novel assembly share exact displayed state")
	player.seek(2.5)
	check(is_equal_approx(player.property(player.objects.new_pick,"rotation"),35.),"Compiled local action holds its final pose")
	var snapshot: Dictionary=player.snapshot()
	player.seek(7.)
	check(player.restore_checkpoint(snapshot) and is_equal_approx(player.property(player.objects.new_tines_3_tine,"x"),6.),"Expanded assets remain seekable and checkpoint deterministic")
	var varied: Dictionary=source.duplicate(true)
	varied.construction.parts[0].args={"count":5,"span":168.,"ink":"ff8184"}
	var rebuilt: Dictionary=Document.compile(varied)
	check(rebuilt.ok,"Same unseen recipe specializes to new dimensions/count/color without authored coordinates")
	if rebuilt.ok:check(rebuilt.scene.objects.filter(func(item):return item.id.begins_with("new_tines_") and item.type=="line").size()==5,"Recipe argument changes exact repetition count")

func test_patterns_and_profiles() -> void:
	var grid: Dictionary=Geometry.pattern({"kind":"grid","count":7,"columns":3,"step":[25.,40.]})
	check(grid.ok and grid.poses[6].x==0. and grid.poses[6].y==80. and grid.poses[6].row==2,"Grid placement derives row and column")
	var ring: Dictionary=Geometry.pattern({"kind":"radial","count":4,"radius":20.})
	check(ring.ok and absf(ring.poses[1].x)<.0001 and is_equal_approx(ring.poses[1].y,20.) and ring.poses[3].rotation==270.,"Ring copies have distinct equal-angle locations and matching orientation")
	var along: Dictionary=Geometry.pattern({"kind":"path","count":4,"points":[[0.,0.],[10.,0.],[10.,50.]]})
	check(along.ok and is_equal_approx(along.poses[1].x,10.) and is_equal_approx(along.poses[1].y,10.) and is_equal_approx(along.poses[1].rotation,90.),"Copies follow equal distances on unequal-length path segments")
	for shape in [{"kind":"regular_polygon","sides":7,"radius":40.},{"kind":"star","points":8,"radius":40.,"inner_radius":20.},{"kind":"gear","teeth":16,"radius":50.,"depth":8.},{"kind":"spiral","radius":70.,"inner_radius":5.,"turns":4.},{"kind":"spring","length":170.,"amplitude":20.,"turns":8,"samples":49}]:
		var scene: Dictionary={"version":2,"title":"Generated profile","duration":3.,"construction":{"parts":[{"id":"shape","shape":shape,"x":400.,"y":270.}]}}
		var built: Dictionary=Document.compile(scene)
		check(built.ok,"Procedural "+str(shape.kind)+" compiles as ordinary geometry: "+str(built.get("error","")))
		if built.ok:check(built.scene.objects[0].points.size()<=64,"Generated profile respects the canonical vertex cap")
	check(not Geometry.profile({"kind":"spiral","turns":8.,"samples":8}).ok,"Undersampled winding cannot silently depict a different spiral")
	check(not Geometry.profile({"kind":"spring","turns":8,"samples":8}).ok,"Undersampled spring cannot silently lose turns")
	check(not Geometry.pattern({"kind":"path","count":2,"points":[[0.,0.],[0.,0.]]}).ok,"Degenerate path rejects before production path sampling")
	check(not Geometry.pattern({"kind":"grid","count":3,"columns":0,"step":[20.,20.]}).ok,"Zero columns rejects before division")

func test_timing_and_references() -> void:
	var source: Dictionary={"version":2,"title":"Ordered actions","duration":8.,"objects":[{"id":"dot","type":"circle","x":10.,"y":200.}],"construction":{"parts":[],"actions":[{"op":"move","target":"dot","at":4.,"duration":2.,"to":[210.,240.],"easing":"linear"},{"op":"move","target":"dot","at":1.,"duration":2.,"to":[110.,220.],"easing":"linear"}]}}
	var player:=Playback.new()
	check(player.load_scene(source),"Unsorted declarative actions schedule deterministically by time")
	if not player.scene.is_empty():
		for expected in [[0.,10.],[2.,60.],[3.5,110.],[5.,160.],[7.,210.]]:
			player.seek(expected[0]);check(is_equal_approx(player.property(player.objects.dot,"x"),expected[1]),"Move interpolates/holds exact expected x at "+str(expected[0]))
	source={"version":2,"title":"Local attachment","duration":5.,"construction":{"recipes":{"pair":{"parameters":{"speed":90.},"parts":[{"id":"body","type":"group","sockets":{"tip":[60.,0.]},"bindings":{"rotation":"${speed}*t"},"children":[{"id":"arm","type":"line","width":60.,"height":0.}]},{"id":"cap","type":"circle","radius":4.,"anchor":{"to":"body","socket":"tip"},"fill":"ffc671"}],"actions":[]}},"parts":[{"id":"a","use":"pair","x":250.,"y":240.},{"id":"b","use":"pair","x":600.,"y":240.,"args":{"speed":-45.}}],"actions":[]}}
	check(player.load_scene(source),"Multiple recipe instances namespace references independently")
	if not player.scene.is_empty():
		check(player.objects.a_cap.anchor.to=="a_body" and player.objects.b_cap.anchor.to=="b_body","Local socket references never attach to another instance")
		player.seek(1.)
		var tip: Vector2=player.object_pose(player.objects.a_cap).transform.origin
		check(tip.distance_to(Vector2(250.,300.))<.001,"Attached geometry follows the actual rotated socket")
		check(is_equal_approx(player.property(player.objects.b_body,"rotation"),-45.),"Numeric arguments interpolate into validated runtime formulas")
	var flat: Dictionary=source.duplicate(true)
	flat.construction.recipes.pair.parts[0].erase("children")
	flat.construction.recipes.pair.parts.append({"id":"arm","type":"line","width":60.,"height":0.,"parent":"body"})
	check(player.load_scene(flat) and player.objects.a_arm.parent=="a_body","Flat recipe parts can use local parent references instead of nested children")
	var oscillation: Dictionary={"version":2,"title":"Phase and holds","duration":8.,"construction":{"parts":[{"id":"ball","type":"circle","x":200.,"y":200.}],"actions":[{"op":"oscillate","target":"ball","property":"x","amplitude":10.,"period":4.,"phase":90.,"at":2.,"duration":2.}]}}
	check(player.load_scene(oscillation),"Phase-offset oscillation compiles")
	if not player.scene.is_empty():
		for expected in [[0.,210.],[2.,210.],[3.,200.],[4.,190.],[7.,190.]]:
			player.seek(expected[0]);check(absf(player.property(player.objects.ball,"x")-expected[1])<.00001,"Oscillation holds start/end phase at "+str(expected[0]))

func test_circuit() -> void:
	var source: Dictionary={"version":2,"title":"Generated closed circuit","duration":4.,"construction":{"recipes":{"loop":{"parameters":{"span":220.},"parts":[{"id":"s","type":"component","symbol":"battery","width":90.,"height":40.,"polarity":1.},{"id":"r","type":"component","symbol":"resistor","x":"$span","width":100.,"height":40.},{"id":"top","type":"path","connection":{"from":{"object":"s","socket":"terminal_b"},"to":{"object":"r","socket":"terminal_a"},"route":"straight"}},{"id":"back","type":"path","connection":{"from":{"object":"r","socket":"terminal_b"},"to":{"object":"s","socket":"terminal_a"},"route":"horizontal_first"}}]}},"parts":[{"id":"c","use":"loop","x":200.,"y":260.}]},"topology":{"closed":true,"components":["c_s","c_r"],"connections":["c_top","c_back"]}}
	var result: Dictionary=Document.compile(source)
	check(result.ok,"Unknown circuit assembly expands without losing terminal topology: "+str(result.get("error","")))
	if result.ok:
		var wire: Dictionary=result.scene.objects.filter(func(item):return item.id=="c_top")[0]
		check(wire.connection.from.object=="c_s" and wire.connection.to.object=="c_r","Both wire endpoints resolve in the same recipe instance")
	var broken: Dictionary=source.duplicate(true);broken.construction.recipes.loop.parts[2].connection.to.socket="missing"
	check(not Document.compile(broken).ok,"Expanded assets still pass actual socket validation")

func test_rejections() -> void:
	var base: Dictionary={"version":2,"title":"Rejected intent","duration":5.,"construction":{"parts":[{"id":"dot","type":"circle","x":100.,"y":200.}],"actions":[]}}
	var cases: Array=[]
	var changed: Dictionary=base.duplicate(true);changed.construction.mystery=true;cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts[0].depth=4;cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts[0]={"id":"r","use":"missing"};cases.append(changed)
	changed=base.duplicate(true);changed.construction.recipes={"a":{"parts":[{"id":"r","use":"b"}]},"b":{"parts":[{"id":"r","use":"a"}]}};cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts.append(changed.construction.parts[0].duplicate(true));cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts=[{"id":"r","repeat":{"count":48,"step":[1.,0.]},"parts":[{"id":"dot","type":"circle"}]}];cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts[0].x="=1/0";cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts[0].x="=load(1)";cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts[0].x="$missing";cases.append(changed)
	changed=base.duplicate(true);changed.construction.actions=[{"op":"teleport","target":"dot"}];cases.append(changed)
	changed=base.duplicate(true);changed.construction.actions=[{"op":"spin","target":"missing","rate":45.}];cases.append(changed)
	changed=base.duplicate(true);changed.construction.actions=[{"op":"spin","target":"dot","rate":45.,"unexpected":true}];cases.append(changed)
	changed=base.duplicate(true);changed.construction.actions=[{"op":"rotate","target":"dot","to":20.,"duration":3.},{"op":"rotate","target":"dot","to":40.,"at":2.,"duration":2.}];cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts[0].bindings={"rotation":"t"};changed.construction.actions=[{"op":"spin","target":"dot","rate":45.}];cases.append(changed)
	changed=base.duplicate(true);changed.construction.actions=[{"op":"move","target":"dot","to":[100.,200.],"duration":0.}];cases.append(changed)
	changed=base.duplicate(true);changed.construction.actions=[{"op":"spin","target":"dot","rate":45.,"clock":"u"}];cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts[0].type="group";changed.construction.actions=[{"op":"draw","target":"dot"}];cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts[0].shape={"kind":"gear"};cases.append(changed)
	changed=base.duplicate(true);changed.construction.parts[0]={"id":"way_too_long_instance_id","repeat":{"count":2,"step":[1.,0.]},"parts":[{"id":"long","type":"circle"}]};cases.append(changed)
	for index in cases.size():
		var encoded: String=JSON.stringify(cases[index])
		var rejected: Dictionary=Construction.expand(cases[index])
		check(not rejected.ok and "construction" in str(rejected.get("error","")),"Invalid construction rejects with actionable error "+str(index))
		check(JSON.stringify(cases[index])==encoded,"Failed expansion is atomic "+str(index))
	var invalid_ref: Dictionary=base.duplicate(true);invalid_ref.construction.parts[0].anchor={"to":"missing"}
	check(not Document.compile(invalid_ref).ok,"Final compiler rejects unresolved references")
	var self_ref: Dictionary=base.duplicate(true);self_ref.construction.parts[0].anchor={"to":"dot"}
	check(not Document.compile(self_ref).ok,"Final compiler rejects self-referential construction")
	# Dense repeated dependency DAG previously made a naive cycle detector
	# enumerate exponentially many paths, even when recipes were unused.
	var dag: Dictionary={}
	for index in 16:
		var children: Array=[]
		for copy in 16:children.append({"id":"p"+str(copy),"use":"r"+str(index+1)} if index<15 else {"id":"p"+str(copy),"type":"circle"})
		dag["r"+str(index)]={"parts":children}
	changed=base.duplicate(true);changed.construction.recipes=dag
	var started: int=Time.get_ticks_msec()
	var result: Dictionary=Construction.expand(changed)
	check(result.ok and Time.get_ticks_msec()-started<2000,"Dense acyclic recipe graph validates with memoized bounded work")
	changed.construction.parts=[{"id":"deep","use":"r0"}]
	started=Time.get_ticks_msec();result=Construction.expand(changed)
	check(not result.ok and Time.get_ticks_msec()-started<2000,"Huge expansion stops at depth/object limits before allocating unbounded output")

func run() -> void:
	create_timer(45.).timeout.connect(func():quit(1))
	test_novel_asset()
	test_patterns_and_profiles()
	test_timing_and_references()
	test_circuit()
	test_rejections()
	print("CONSTRUCTION PASS checks="+str(checks) if failures.is_empty() else "CONSTRUCTION FAIL checks="+str(checks)+" failures="+str(failures.size()))
	quit(0 if failures.is_empty() else 1)
