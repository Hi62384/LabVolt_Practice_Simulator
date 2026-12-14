extends SceneTree
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Repair=preload("res://scripts/procedural_animation/semantic_repair.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Pacing=preload("res://scripts/procedural_animation/semantic_pacing.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
var checks:=0
var failures: Array[String]=[]
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func test_general_progression() -> void:
	var source: Dictionary={"title":"A moving mechanical block","visual_story":true,"director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"front","parts":[{"id":"block","shape":"box","size":[1,.6,.5],"offset":[0,0,0]},{"id":"guide","shape":"box","size":[3,.12,.4],"offset":[0,-.55,0]}]}}]},"beats":[{"say":"The block moves right along the fixed guide.","focus":["model/block"],"intent":"process","actions":[{"op":"move","target":"model/block","direction":"right","distance":.65,"cue":"moves right"}]},{"say":"The block grows vertically while keeping its position.","focus":["model/block"],"intent":"transform","actions":[{"op":"scale","target":"model/block","axis":"y","factor":1.2,"cue":"grows vertically"}]},{"say":"Finally the block moves left along the guide.","focus":["model/block"],"intent":"process","actions":[{"op":"move","target":"model/block","direction":"left","distance":.65,"cue":"moves left"}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Non-electrical visual story compiles: "+str(built.get("error","")))
	if built.get("ok",false):
		var audit: Dictionary=built.receipt.visual_progression
		check(audit.ok,"Actual independent physical transformations satisfy progression: "+JSON.stringify(audit.issues))
		check(audit.beats.any(func(row):return row.foreground_intervals>0 and row.changed_objects.size()>0),"The audit records physical changes, not only captions")
	var stalled: Dictionary={"title":"Static mechanism with moving tracers","visual_story":true,"director":{"panels":[{"id":"model","tool":"assembly","options":{"view":"front","parts":[{"id":"body","shape":"box","size":[1,1,1],"offset":[0,0,0]},{"id":"route","shape":"tube","radius":.04,"offset":[0,1,0],"path_spec":{"kind":"line","from":[-1,0,0],"to":[1,0,0]}}]}}]},"beats":[{"say":"Particles travel along the fixed route.","focus":["model/route"],"intent":"continuous","actions":[{"op":"flow","target":"model/route","rate":.4}]},{"say":"The body now bends and stretches as the mechanism changes.","focus":["model/body"],"intent":"inspect","actions":[{"op":"label","target":"model/body","text":"Bending"}]},{"say":"The body continues changing shape while the explanation develops.","focus":["model/body"],"intent":"inspect","actions":[{"op":"label","target":"model/body","text":"Another state"}]},{"say":"The two shapes now become a different connected physical arrangement.","focus":["model/body"],"intent":"result"}]}
	var weak:=Semantic.compile(stalled)
	check(weak.get("ok",false),"A weak visual story remains available as a safe preview: "+str(weak.get("error","")))
	if weak.get("ok",false):
		var audit: Dictionary=weak.receipt.visual_progression
		check(not audit.ok and audit.issues.any(func(issue):return issue.code=="undemonstrated_change" or issue.code=="stagnant_visual_story"),"Changing labels and constant particle flow do not satisfy new physical concepts")
		var scope:=Repair.scope(weak.semantic_source,weak.receipt,{})
		check(scope.any(func(row):return row.target.section=="beat" and row.target.field=="actions"),"Local failure grants exact authored beat repair before a paid review")

func run() -> void:
	test_general_progression()
	var source: Dictionary={"title":"Reading a Circuit Diagram","director":{"panels":[{"id":"circuit","tool":"series_circuit","options":{"label":"Source and resistor","load":"resistor","qualitative":true}}]},"beats":[{"actions":[{"op":"connect","target":"circuit"},{"op":"show","target":"circuit"}],"focus":["circuit"],"intent":"introduce","say":"Before we start connecting meters to our circuits, we need to understand how to read a circuit diagram. Look at this wire connecting the power source to a resistor."},{"actions":[{"op":"label","target":"circuit","text":"Ideal wire"}],"focus":["circuit"],"intent":"inspect","say":"We can bend the wire, make it longer on our drawing, or move the resistor to a different position, but electrically, nothing has changed in our ideal circuit."},{"actions":[{"op":"label","target":"circuit","text":"Same potential: one node"}],"focus":["circuit"],"intent":"name_parts","say":"All points connected directly together by ideal wires have the same electrical potential. We call this connected collection of points a node."},{"actions":[{"op":"label","target":"circuit","text":"Trace terminal connections"}],"focus":["circuit"],"intent":"result","say":"Instead of worrying about where components are drawn on the page, we should pay attention to which nodes their terminals connect to."}]}
	var exact: String=" ".join(source.beats.map(func(beat):return beat.say))
	var original:=JSON.stringify(source)
	var normalized:=Repair.normalize(source)
	check(JSON.stringify(source)==original,"Recorded source remains immutable")
	check(normalized.source.director.panels[0].options.diagram,"Explicit ideal drawing activates composable diagram")
	check(normalized.source.beats[1].actions.filter(func(a):return a.op in ["bend_wire","stretch_wire","move_load"]).size()==3,"All three narrated geometric changes become actual operations")
	var built:=Semantic.compile(source,exact)
	check(built.get("ok",false),"Recorded label-only animation compiles with actual physical operations: "+str(built.get("error","")))
	if built.get("ok",false):
		check(built.narration==exact,"Every original word is retained")
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Composed scene loads")
		var topology: Dictionary=player.scene.topology.duplicate(true)
		var wire: Dictionary=player.objects.d1_w1
		var load: Dictionary=player.objects.d1_load
		var cues: Array=built.receipt.pacing.aligned_action_cues
		for op in ["bend_wire","stretch_wire","move_load","trace_node","compare_nodes"]:
			check(cues.any(func(row):return row.operation==op),"Actual operation has a spoken alignment: "+op)
		var bends: Array=cues.filter(func(row):return row.operation=="bend_wire")
		var moves: Array=cues.filter(func(row):return row.operation=="move_load")
		if not bends.is_empty() and not moves.is_empty():
			player.seek(float(bends[0].compiled_index)*4.+.02)
			var before: float=player.path_geometry(wire.id,false).length
			player.seek(float(bends[0].compiled_index)*4.+3.6)
			check(float(player.path_geometry(wire.id,false).length)>before+20.,"Wire actually develops a detour during the bending phrase")
			player.seek(float(moves[0].compiled_index)*4.+.02)
			var position: Vector2=player.object_pose(load,false).transform.origin
			player.seek(float(moves[0].compiled_index)*4.+3.6)
			check(player.object_pose(load,false).transform.origin.distance_to(position)>20.,"Resistor is physically repositioned in the drawing")
		for at in range(0,int(player.scene.duration*2)):
			player.seek(float(at)*.5)
			for id in topology.connections:
				var item: Dictionary=player.objects[id]
				var points: PackedVector2Array=player.path_geometry(id,false).points
				var pose: Transform2D=player.object_pose(item,false).transform
				check((pose*points[0]).distance_to(player.socket_world(item.connection.from.object,item.connection.from.socket,false))<.01 and (pose*points[-1]).distance_to(player.socket_world(item.connection.to.object,item.connection.to.socket,false))<.01,"Every wire endpoint stays connected during motion")
			var loop: Dictionary=player.path_geometry("d1_loop",false)
			check(loop.closed and loop.points.size()>=4,"Carrier route remains a closed connected chain")
		check(player.scene.topology==topology,"Drawing edits never change circuit topology")
		check(built.receipt.layout_check.ok,"Diagram layout remains readable: "+JSON.stringify(built.receipt.layout_check.issues))
		check(built.receipt.director_quality.ok,"Diagram progression passes runtime audit: "+JSON.stringify(built.receipt.director_quality.issues))
	var bad:=source.duplicate(true)
	bad.beats[1].actions.append({"op":"label","target":"circuit","text":"Invalid","cue":"not present in narration"})
	check(not Semantic.compile(bad).get("ok",false),"Invalid literal cues are rejected instead of silently mistimed")
	check(Pacing.cue_span("Turn the wheel. Now turn the wheel again.","turn the wheel").is_empty(),"Ambiguous repeated cues require a unique phrase")
	print("VISUAL_STORY "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks)+" failures="+JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
