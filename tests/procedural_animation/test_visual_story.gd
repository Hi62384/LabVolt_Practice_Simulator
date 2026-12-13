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

func run() -> void:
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
			var before: PackedVector2Array=player.path_geometry(wire.id,false).points
			player.seek(float(bends[0].compiled_index)*4.+3.6)
			check(player.path_geometry(wire.id,false).points.size()>before.size(),"Wire actually develops a detour during the bending phrase")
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
