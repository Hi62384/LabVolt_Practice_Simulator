extends SceneTree
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Repair=preload("res://scripts/procedural_animation/semantic_repair.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Pacing=preload("res://scripts/procedural_animation/semantic_pacing.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
var captures: Array=[]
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
	# First visibility alone must not validate a narrated deformation.
	var static_source:=source.duplicate(true)
	static_source.beats=[{"say":"The block stretches vertically while keeping its position.","focus":["model/block"],"intent":"inspect","actions":[{"op":"label","target":"model/block","text":"Stretching"}]}]
	var still:=Semantic.compile(static_source)
	check(still.get("ok",false),"A static illustration remains playable for diagnosis: "+str(still.get("error","")))
	if still.get("ok",false):
		check(still.receipt.visual_progression.issues.any(func(issue):return issue.code=="undemonstrated_change"),"Newly visible static geometry does not satisfy a spoken stretching claim")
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
	for value in [1,[],{},null]:
		invalid.visual_story=value
		check(not Semantic.compile(invalid).get("ok",false),"Malformed visual-first flag is rejected safely: "+str(value))

func test_repeated_rotation() -> void:
	var source: Dictionary={"title":"Recurring motion without new concepts","visual_story":true,"director":{"panels":[{"id":"mechanism","tool":"assembly","options":{"view":"front","parts":[{"id":"wheel","shape":"box","size":[1.5,.6,.5],"offset":[0,0,0]},{"id":"mark","shape":"sphere","size":[.2,.2,.2],"attach":"wheel","side":"center","offset":[.65,0,0]}]}}]},"beats":[]}
	for i in 8:
		var beat: Dictionary={"say":"Watch the same rotating part while the explanation continues.","focus":["mechanism/wheel"],"intent":"continuous"}
		if i==0:beat.actions=[{"op":"spin","target":"mechanism/wheel","axis":"z","rate":137.,"sustain":true}]
		else:beat.actions=[{"op":"label","target":"mechanism/wheel","text":"Stage "+str(i+1)}]
		source.beats.append(beat)
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Recurring rotation remains a playable diagnostic scene: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var audit: Dictionary=built.receipt.visual_progression
	check(audit.beats.any(func(row):return row.foreground_intervals>0),"Real ongoing rotation is measured")
	check(not audit.ok and audit.issues.any(func(issue):return issue.code=="stagnant_visual_story"),"Different sampled phases of the same rotating object do not count as new explanatory developments")

func test_signed_graph_story() -> void:
	var source: Dictionary={"title":"Signed alternating current","visual_story":true,"director":{"panels":[{"id":"circuit","tool":"ac_circuit","options":{"peak_voltage":12.,"resistance":3.,"period":4.}}]},"beats":[{"say":"The positive part of the graph shows one direction.","focus":["circuit"],"intent":"inspect","actions":[{"op":"show_waveform","target":"circuit"}]},{"say":"The negative part shows current in the opposite direction.","focus":["circuit"],"intent":"inspect"},{"say":"Every point gives the current at that particular moment.","focus":["circuit"],"intent":"inspect"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Signed graph story compiles: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Signed graph story loads the actual renderer")
	if not player.objects.has("d1_sign_positive") or not player.objects.has("d1_sign_negative"):
		check(false,"Both signed current traces were generated");return
	var positive: Dictionary=player.objects.d1_sign_positive
	var negative: Dictionary=player.objects.d1_sign_negative
	var original: Dictionary=player.objects.d1_graph
	check(positive.y_min==negative.y_min and positive.y_max==negative.y_max and positive.y_min==original.y_min and positive.y_max==original.y_max,"Signed current contributions and the full trace use the same scale")
	player.seek(3.8)
	check(float(player.object_pose(positive).alpha)>.9 and float(player.object_pose(negative).alpha)<.1,"Only the positive contribution is introduced on its spoken cue")
	player.seek(7.8)
	check(float(player.object_pose(positive).alpha)>.9 and float(player.object_pose(negative).alpha)>.9,"The negative contribution joins the positive on the same axes")
	for phase in [0.,.5,1.,1.5,2.,2.5,3.,3.5,4.]:
		var a: float=player.sample(positive.id,phase)
		var b: float=player.sample(negative.id,phase)
		var total: float=player.sample(original.id,phase)
		check(a>=-.0001 and b<=.0001 and absf(a+b-total)<.0001,"Signed areas derive from, and sum to, the actual current waveform")
	player.seek(11.8)
	check(float(player.object_pose(positive).alpha)<.1 and float(player.object_pose(negative).alpha)<.1 and float(player.object_pose(original).alpha)>.9,"Point-reading cue restores the uncluttered synchronized waveform")

func test_multi_cue_repair_scope() -> void:
	var source: Dictionary={"title":"A mechanical progression","visual_story":true,"director":{"panels":[{"id":"model","tool":"assembly","options":{"parts":[{"id":"part","shape":"box","size":[1,1,1]}]}}]},"beats":[]}
	var issues: Array=[]
	for i in 4:
		source.beats.append({"say":"The physical object changes its arrangement.","focus":["model/part"],"intent":"transform"})
		issues.append({"source_index":i,"code":"stagnant_visual_story","message":"The visual story is static."})
	var scope:=Repair.scope(source,{"visual_progression":{"issues":issues}},{})
	for i in 4:
		var id: String="beat"+str(i+1)
		check(scope.any(func(row):return row.target=={"section":"beat","id":id,"field":"actions"}) and scope.any(func(row):return row.target=={"section":"beat","id":id,"field":"focus"}),"Every diagnosed beat receives its coupled repair fields before optional geometry changes")
	check(not Repair.prompt(source,scope,"The physical object changes its arrangement.").is_empty(),"Multi-cue repair stays within the bounded prompt")

func replay_live_exports() -> void:
	var recordings: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/recorded_visual_story_20261213.json"))
	check(recordings is Array and recordings.size()==6,"Six actual first-response exports retained without provider metadata")
	if not recordings is Array:return
	for recording: Dictionary in recordings:
		var source: Dictionary=recording.source.duplicate(true)
		var exact: String=" ".join(source.beats.map(func(beat):return beat.say))
		var original:=JSON.stringify(source)
		var built:=Semantic.compile(source,exact)
		check(JSON.stringify(source)==original,"Actual provider plan remains unchanged: "+recording.id)
		check(built.get("ok",false),"Actual first response compiles: "+recording.id+" / "+str(built.get("error","")))
		if not built.get("ok",false):continue
		check(built.narration==exact,"Actual export keeps every spoken word")
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Actual export loads in renderer")
		for beat in built.slide.beats:
			var window: Array=beat.animation_windows.visual
			player.seek(lerpf(float(window[0]),float(window[1]),.5))
			check(player.numeric_errors.is_empty(),"Actual export's sampled visual state is finite")
		var opt: Dictionary=built.semantic_source.director.panels[0].options
		match recording.id:
			"voltage":
				check(opt.get("voltage")==3. and opt.get("energy")==3. and opt.get("charge")==1. and not opt.get("qualitative",true),"Actual recorded energy/charge example has physical units")
				check(built.receipt.pacing.aligned_action_cues.any(func(row):return row.operation=="reverse_probes" and "reverse which point" in row.cue.to_lower()),"Actual probe reversal aligns with the literal spoken reference change")
			"resistance":
				check(opt.get("replacement",false) and player.objects.has("d1_new_load"),"Actual recorded resistor replacement produces a second physical resistor")
			"rms":
				check(opt.get("rms_current",0.)==2. and player.objects.d1_current.unit=="A","Actual recorded RMS example uses stated amperes")
			"diagram_failed","diagram_retry":
				check(opt.get("diagram",false),"Both recorded circuit diagram attempts use the composable connected geometry")
				var cues: Array=built.receipt.pacing.aligned_action_cues
				check(["bend_wire","stretch_wire","move_load","trace_node","compare_nodes"].all(func(op):return cues.any(func(row):return row.operation==op)),"Both recorded attempts contain all five narrated demonstrations")
		# Do not grant approval to the original provider output merely because
		# it compiles. Record the actual stricter local quality findings.
		var strict:=source.duplicate(true);strict.visual_story=true
		var assessed:=Semantic.compile(strict,exact)
		check(assessed.get("ok",false),"Visual-first replay compiles the same actual source: "+str(assessed.get("error","")))
		if assessed.get("ok",false):
			check(assessed.receipt.has("visual_progression"),"Strict visual progression cannot be skipped")
			var progression: Dictionary=assessed.receipt.visual_progression
			check(progression.ok,"Recorded strict story has no stagnant or unrealized physical claims: "+recording.id+" / "+JSON.stringify(progression.issues))
			check(assessed.receipt.director_quality.ok,"Recorded strict story satisfies director motion audit: "+recording.id+" / "+JSON.stringify(assessed.receipt.director_quality.issues))
			check(assessed.receipt.layout_check.ok,"Recorded strict story has readable layout: "+recording.id+" / "+JSON.stringify(assessed.receipt.layout_check.issues))
			if recording.id in ["diagram_failed","diagram_retry"]:
				var aligned: Array=assessed.receipt.pacing.aligned_action_cues
				var connects: Array=aligned.filter(func(row):return row.operation=="connect")
				var bends: Array=aligned.filter(func(row):return row.operation=="bend_wire")
				check(connects.size()==1 and bends.size()==1 and int(connects[0].compiled_index)<int(bends[0].compiled_index),"Recorded circuit connects before its spoken bend: "+recording.id)
				if not bends.is_empty():
					var drawing:=Player.new()
					if drawing.load_scene(assessed.slide.elements[0].scene):
						var bend_window: Array=assessed.slide.beats[int(bends[0].compiled_index)].animation_windows.visual
						drawing.seek(lerpf(float(bend_window[0]),float(bend_window[1]),.005))
						var start_length: float=drawing.path_geometry("d1_w1",false).length
						check(drawing.property(drawing.objects.d1_w1,"progress")>.9,"Wire is already drawn when bending begins: "+recording.id)
						drawing.seek(lerpf(float(bend_window[0]),float(bend_window[1]),.995))
						check(drawing.path_geometry("d1_w1",false).length>start_length+20.,"Recorded wire visibly changes length during the bend: "+recording.id)
					else:check(false,"Recorded drawing loads: "+recording.id)
			if recording.id=="voltage":
				check(assessed.slide.elements[0].scene.objects.any(func(item):return item.id=="d1_tile_j2"),"Stated three-joule example creates three actual energy tiles")
			if recording.id in ["ac","rms"]:
				check(assessed.slide.elements[0].scene.objects.any(func(item):return item.id=="d1_sign_positive") and assessed.slide.elements[0].scene.objects.any(func(item):return item.id=="d1_sign_negative"),"Recorded signed-current explanation has distinct model-backed areas")
			if recording.id=="rms":
				check(assessed.slide.elements[0].scene.objects.any(func(item):return item.id=="d1_r_area"),"RMS derivation contains a geometric square-root demonstration")
				check(assessed.slide.elements[0].scene.objects.any(func(item):return item.id=="d1_sign_mean"),"RMS signed average has its own shared-model trace")
			var framing: Dictionary=assessed.receipt.get("visual_story_framing",{})
			if framing.get("applied",false):
				var framed_player:=Player.new()
				check(framed_player.load_scene(assessed.slide.elements[0].scene),"Adaptive framing survives canonical document validation")
				for view in framing.views:
					check(framed_player.objects[view.root].presentation_group and float(view.scale)>=1.,"Adaptive framing changes only presentation transforms")
			print("LIVE_VISUAL_STORY "+JSON.stringify({"id":recording.id,"cues":assessed.slide.beats.size(),"compile_ms":assessed.receipt.compile_ms,"layout_ok":assessed.receipt.layout_check.ok,"director_ok":assessed.receipt.director_quality.ok,"director_issues":assessed.receipt.director_quality.get("issues",[]),"layout_issues":assessed.receipt.layout_check.get("issues",[]),"progression_ok":progression.ok,"framing":framing.get("applied",false),"issues":progression.issues,"max_stagnant_seconds":progression.max_stagnant_seconds}))
			captures.append({"id":recording.id,"built":assessed})

func capture_live_frames() -> void:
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
			player.seek(lerpf(float(window[0]),float(window[1]),.85));player.playing=false
			canvas.show_checkpoint("visual_story",player.snapshot())
			for frame in 3:await process_frame
			await RenderingServer.frame_post_draw
			var image:=viewport.get_texture().get_image()
			check(not image.is_empty(),"Actual source replay produces a native rendered frame")
			if not image.is_empty():check(image.save_png(path.path_join("visual_story_%s_%02d.png"%[case.id,i+1]))==OK,"Native frame is saved")
		viewport.queue_free();await process_frame

func test_complementary_repair() -> void:
	var source: Dictionary={"title":"A mechanical comparison","visual_story":true,"director":{"panels":[{"id":"original","tool":"assembly","options":{"view":"front","parts":[{"id":"base","shape":"box","size":[1,1,1],"offset":[0,0,0]}]}}]},"beats":[{"say":"Here is the initial physical object.","focus":["original/base"],"intent":"introduce"},{"say":"Now observe a different object expanding beside its fixed reference.","focus":["original/base"],"intent":"transform"}]}
	var receipt: Dictionary={"visual_progression":{"issues":[{"source_index":1,"code":"undemonstrated_change","message":"The described expansion is not depicted."}]}}
	var scope:=Repair.scope(source,receipt,{})
	check(scope.any(func(row):return row.target=={"section":"director","id":"story","field":"append_panel"}),"A weak single-view plan can request one complementary physical demonstration")
	var panel: Dictionary={"id":"detail","tool":"assembly","options":{"view":"front","parts":[{"id":"body","shape":"box","size":[1,1,1],"offset":[-.8,0,0]},{"id":"reference","shape":"box","size":[1,1,1],"offset":[.9,0,0]}]}}
	var patch: Dictionary={"semantic_patch":[{"section":"director","id":"story","field":"append_panel","value":panel},{"section":"beat","id":"beat2","field":"focus","value":["detail/body","detail/reference"]},{"section":"beat","id":"beat2","field":"actions","value":[{"op":"scale","target":"detail/body","axis":"y","factor":1.6,"cue":"expanding"}]}]}
	var fixed:=Repair.apply(source,scope,patch)
	check(fixed.ok,"Local scoped repair appends a genuinely different visual: "+str(fixed.get("error","")))
	if fixed.ok:
		check(fixed.source.director.panels.size()==2 and fixed.source.director.panels[0]==source.director.panels[0] and source.director.panels.size()==1,"Existing illustration remains identical and source is immutable")
		var exact: String=" ".join(source.beats.map(func(beat):return beat.say))
		var built:=Semantic.compile(fixed.source,exact)
		check(built.get("ok",false),"Complementary panel and its actual expansion compile: "+str(built.get("error","")))
		if built.get("ok",false):
			check(built.receipt.visual_progression.ok,"The different physical view satisfies actual sampled progression: "+JSON.stringify(built.receipt.visual_progression.issues))
	var duplicate:=patch.duplicate(true);duplicate.semantic_patch[0].value.id="original"
	check(not Repair.apply(source,scope,duplicate).ok,"Cannot overwrite the old illustration through append repair")
	check(not Repair.apply(source,scope,{"semantic_patch":[patch.semantic_patch[0]]}).ok,"Unused extra panels are rejected before compilation")
	var unrelated:=patch.duplicate(true);unrelated.semantic_patch[1].id="beat1"
	check(not Repair.apply(source,scope,unrelated).ok,"Cannot modify narration stages outside the diagnosed scope")
	var full:=source.duplicate(true)
	for i in 3:
		var extra: Dictionary=source.director.panels[0].duplicate(true);extra.id="extra"+str(i);full.director.panels.append(extra)
	check(not Repair.scope(full,receipt,{}).any(func(row):return row.target.section=="director"),"The four-panel resource bound remains enforced")

func run() -> void:
	test_signed_graph_story()
	test_multi_cue_repair_scope()
	test_complementary_repair()
	test_repeated_rotation()
	replay_live_exports()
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
	await capture_live_frames()
	print("VISUAL_STORY "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks)+" failures="+JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
