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
		check(scope.any(func(row):return row.target.section=="panel" and row.target.id=="model" and row.target.field=="options"),"Missing demonstration can repair the affected native geometry instead of only adding labels")

func test_stated_examples() -> void:
	var voltage: Dictionary={"title":"Voltage energy per charge","director":{"panels":[{"id":"circuit","tool":"series_circuit","options":{"voltage":3.,"qualitative":true,"load":"resistor","label":"Battery, wire, resistor"}}]},"beats":[{"say":"For example, if each coulomb gains three joules of energy, the voltage difference is three volts.","intent":"inspect","focus":["circuit"],"actions":[{"op":"transfer_energy","target":"circuit"}]}]}
	var normalized:=Repair.normalize(voltage)
	var opt: Dictionary=normalized.source.director.panels[0].options
	check(not opt.qualitative and opt.voltage==3. and opt.energy==3. and opt.charge==1.,"Recorded voltage example preserves 3 J / 1 C = 3 V without inventing resistance or current")
	var built:=Semantic.compile(voltage)
	check(built.get("ok",false),"Explicit numerical voltage example compiles: "+str(built.get("error","")))
	if built.get("ok",false):
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Numerical voltage scene loads")
		player.seek(2.)
		check(absf(player.property(player.objects.d1_energy_result,"value")-3.)<.001,"Rendered numerical example is 3 volts")
	var resistance: Dictionary={"title":"Replace a resistor","director":{"panels":[{"id":"circuit","tool":"series_circuit","options":{"qualitative":true,"load":"resistor"}}]},"beats":[{"say":"Let's look at what happens when we replace our resistor with one that has a higher resistance.","intent":"process","focus":["circuit"],"actions":[{"op":"connect","target":"circuit"}]},{"say":"With the same voltage supplied to the circuit, less current flows through the new resistor.","intent":"comparison","focus":["circuit"],"actions":[{"op":"increase_resistance","target":"circuit"}]}]}
	var swap:=Semantic.compile(resistance)
	check(swap.get("ok",false),"Replacement example compiles: "+str(swap.get("error","")))
	if swap.get("ok",false):
		var player:=Player.new()
		check(player.load_scene(swap.slide.elements[0].scene),"Replacement scene loads")
		var cues: Array=swap.receipt.pacing.aligned_action_cues.filter(func(row):return row.operation=="replace_load")
		check(cues.size()==1,"Actual replacement follows its spoken phrase")
		if cues.size()==1:
			var at:=float(cues[0].compiled_index)*4.
			player.seek(at+.05)
			check(float(player.object_pose(player.objects.d1_old_load).alpha)>.9,"Original resistor visible at swap start")
			player.seek(at+3.7)
			check(float(player.object_pose(player.objects.d1_old_load).alpha)<.01 and float(player.object_pose(player.objects.d1_new_load).alpha)>.9,"Original leaves and new resistor is installed")
		check(swap.receipt.layout_check.ok,"Swap stays clear of text: "+JSON.stringify(swap.receipt.layout_check.issues))
	var rms: Dictionary={"title":"RMS current","director":{"panels":[{"id":"circuit","tool":"ac_circuit","options":{"qualitative":true,"mode":"ac","period":4.}}]},"beats":[{"say":"For example, an AC current of two amps RMS produces the same average heating as a steady DC current of two amps through the same resistor.","intent":"inspect","focus":["circuit"],"actions":[{"op":"show_waveform","target":"circuit"}]}]}
	var explicit:=Repair.normalize(rms)
	check(explicit.source.director.panels[0].options.get("rms_current",0.)==2.,"Recorded RMS example retains two amps, not 0.71 relative current")
	var rms_scene:=Semantic.compile(rms)
	check(rms_scene.get("ok",false),"Current-only numerical RMS scene compiles: "+str(rms_scene.get("error","")))
	if rms_scene.get("ok",false):
		var player:=Player.new()
		check(player.load_scene(rms_scene.slide.elements[0].scene),"RMS scene loads")
		player.seek(0.)
		check(player.objects.d1_current.get("unit","")=="A" and absf(player.property(player.objects.d1_current,"value")-sqrt(8.))<.001,"Sinusoidal 2 A RMS uses correct peak and actual ampere readout")
		check(player.objects.d1_voltage.get("unit","")!="V","No unsupported voltage measurement is invented")

func test_policy_survives_recipe_lowering() -> void:
	var archived: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/recorded_director_failures_20261211.json"))
	if not archived is Array:
		check(false,"Archived original plans available");return
	var original: Dictionary={}
	for recording in archived:
		if "23-21-15" not in str(recording.get("id","")):continue
		original=recording.attempts[0].source.duplicate(true);break
	check(not original.is_empty(),"Original source requiring recipe lowering is present")
	if original.is_empty():return
	original.visual_story=true
	var normalized:=Repair.normalize(original)
	check(normalized.source.get("visual_story",false) and normalized.source.has("director"),"Visual-first policy survives lowering to an engine-owned recipe")
	var invalid:=original.duplicate(true);invalid.visual_story="yes"
	check(not Semantic.compile(invalid).get("ok",false),"Recipe lowering cannot erase a malformed quality-policy field")

func run() -> void:
	test_policy_survives_recipe_lowering()
	test_stated_examples()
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
