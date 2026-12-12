extends SceneTree
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Director=preload("res://scripts/procedural_animation/visual_director.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const Repair=preload("res://scripts/procedural_animation/semantic_repair.gd")
var failures: Array[String]=[]
var checks:=0
var cases: Array=[]
func _initialize() -> void:call_deferred("run")
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error(message)

func fixture(name: String,panels: Array,beats: Array,model: Dictionary={}) -> Dictionary:
	return {"title":name,"director":{"panels":panels},"beats":beats,"model":model}

func admit(source: Dictionary) -> Dictionary:
	var original:=JSON.stringify(source)
	var started:=Time.get_ticks_msec()
	var built:=Semantic.compile(source)
	check(built.get("ok",false),source.title+": "+str(built.get("error","")))
	check(JSON.stringify(source)==original,"Provider document remains immutable")
	if not built.get("ok",false):return {}
	var scene: Dictionary=built.slide.elements[0].scene
	check(Document.compile(scene).get("ok",false),source.title+": production V2 admission")
	check(built.receipt.get("director_version",0)==1,"Actual production director compiler selected")
	check(built.receipt.get("director_tools",[]).size()==source.director.panels.size(),"All requested illustration panels expanded")
	check(built.receipt.layout_check.ok,source.title+": no sampled layout errors: "+JSON.stringify(built.receipt.layout_check.issues))
	print("DIRECTOR_BENCHMARK "+JSON.stringify({"title":source.title,"source_bytes":original.to_utf8_buffer().size(),"expanded_objects":scene.objects.size(),"elapsed_ms":Time.get_ticks_msec()-started,"quality":built.receipt.director_quality,"layout_ok":built.receipt.layout_check.ok}))
	cases.append({"title":source.title,"compiled":built})
	return built

func test_material() -> void:
	var source:=fixture("Conducting material",[
		{"id":"wire","tool":"material_section","options":{"material":"copper","carrier":"electron","lattice":true}},
		{"id":"atom","tool":"particle_structure","options":{"positive":3,"negative":3}}
	],[
		{"say":"This is the material from the outside.","focus":["wire"],"intent":"introduce"},
		{"say":"A cutaway reveals the internal arrangement of ions.","focus":["wire"],"intent":"process","actions":[{"op":"reveal_interior","target":"wire"}]},
		{"say":"A magnified schematic distinguishes positive and negative charges.","focus":["atom"],"intent":"comparison"},
		{"say":"Mobile electrons travel through the conducting material.","focus":["wire"],"intent":"continuous","actions":[{"op":"demonstrate_flow","target":"wire"}]}
	])
	var built:=admit(source)
	if built.is_empty():return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Material runtime loads")
	player.seek(.5)
	check(player.property(player.objects.d1_cover,"alpha")>.9,"Exterior initially covers interior")
	player.seek(4.5)
	check(player.property(player.objects.d1_cover,"width")<740. and player.property(player.objects.d1_cover,"width")>2.,"Cutaway moves a genuine section boundary during narration")
	player.seek(6.)
	check(player.property(player.objects.d1_cover,"alpha")<.1,"Cutaway reveals actual internals")
	player.seek(12.5);var first: Array=player.particle_samples(player.objects.d1_flow)
	player.seek(13.5)
	check(first!=player.particle_samples(player.objects.d1_flow),"Conductor particles actually move")
	check(built.receipt.director_quality.ok,"Cutaway and actual carrier motion satisfy local evidence")

func test_flow() -> void:
	var source:=fixture("Two measured rates",[
		{"id":"slow","tool":"flux_meter","options":{"packets_per_interval":1,"packet_weight":1,"interval":1,"unit":"C","label":"One coulomb per second"}},
		{"id":"fast","tool":"flux_meter","options":{"packets_per_interval":2,"packet_weight":1,"interval":1,"unit":"C","label":"Two coulombs per second"}}
	],[
		{"say":"Measure one coulomb passing the plane in one second.","focus":["slow"],"intent":"continuous"},
		{"say":"Now twice as much charge passes in the same interval.","focus":["fast"],"intent":"continuous"}
	])
	var built:=admit(source)
	if built.is_empty():return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Flux runtime loads")
	for at in [1.,5.,1.,5.]:
		player.seek(float(at))
		var prefix: String="d1" if at==1. else "d2"
		var expected: float=1. if at==1. else 2.
		check(absf(float(player.measurements.get(prefix+"_q",-1.))-expected)<.001,"Measured charge equals independently expected crossings at "+str(at))
		check(absf(float(player.measurements.get(prefix+"_avg",-1.))-expected)<.001,"Current is measured charge divided by elapsed time")
	check(built.receipt.director_quality.ok,"Real crossing results satisfy director evidence")

func test_circuit() -> void:
	var source:=fixture("Energy per charge and polarity",[
		{"id":"circuit","tool":"series_circuit","options":{"voltage":"v","energy":"energy","charge":"q","load":"resistor"}}
	],[
		{"say":"A closed circuit contains a source and a resistor.","focus":["circuit"],"intent":"introduce"},
		{"say":"Charge moves around the connected circuit.","focus":["circuit"],"intent":"process","actions":[{"op":"demonstrate_flow","target":"circuit"}]},
		{"say":"Three joules per coulomb corresponds to three volts.","focus":["circuit"],"intent":"comparison","actions":[{"op":"transfer_energy","target":"circuit"}]},
		{"say":"Measure the potential difference with connected probes.","focus":["circuit"],"intent":"inspect","actions":[{"op":"measure_between","target":"circuit"}]},
		{"say":"Swapping the two probes reverses the measured sign.","focus":["circuit"],"intent":"transform","actions":[{"op":"reverse_probes","target":"circuit"}]}
	],{"parameters":{"energy":[3,3,3],"q":[1,1,1]},"derived":{"v":{"expression":"energy/q","unit":"V"}}})
	var built:=admit(source)
	if built.is_empty():return
	var scene: Dictionary=built.slide.elements[0].scene
	check(scene.topology.closed and scene.topology.connections.size()==2,"Electrical network uses validated real terminal connections")
	var player:=Player.new();check(player.load_scene(scene),"Circuit runtime loads")
	player.seek(13.)
	check(absf(player.property(player.objects.d1_reading,"value")-3.)<.001,"Positive reading matches declared energy per charge: "+str(player.derived_values)+" / "+str(player.numeric_errors))
	player.seek(16.8)
	check(player.property(player.objects.d1_reading,"alpha")<.1,"Disconnected moving probes do not show a false voltage")
	check(player.property(player.objects.d1_forward_a,"x")<100.,"Probe tip actually withdraws from the terminal")
	player.seek(18.5)
	check(absf(player.property(player.objects.d1_reading,"value")+3.)<.001,"Reversing actual probes changes the sign: "+str(player.derived_values)+" / "+str(player.numeric_errors))
	check(float(player.object_pose(player.objects.d1_reverse).alpha)>.9 and float(player.object_pose(player.objects.d1_forward).alpha)<.1,"Probe geometry switches with measurement polarity")
	player.seek(13.)
	check(absf(player.property(player.objects.d1_reading,"value")-3.)<.001,"Probe switching is deterministic after seeking")
	var loop: Dictionary=player.path_geometry("d1_loop",false)
	check(loop.points.size()>=4 and bool(loop.closed),"Carrier route goes around the complete circuit")

func test_mechanisms() -> void:
	var source:=fixture("Transmitted rotation",[{"id":"drive","tool":"transmission","options":{"driver_radius":1,"driven_radius":2}}],[{"say":"The larger driven pulley rotates half as far as the input pulley.","focus":["drive"],"intent":"process","actions":[{"op":"operate","target":"drive","turns":1}]}])
	var built:=admit(source)
	if not built.is_empty():
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Transmission loads")
		for at in [.4,1.,2.,3.6]:
			player.seek(float(at))
			check(absf(player.property(player.objects.d1_driven,"rotation")*2.-player.property(player.objects.d1_driver,"rotation"))<.001,"No-slip ratio throughout rotation")
		check(built.receipt.director_quality.ok,"Actual mechanical motion satisfies quality evidence")
	source=fixture("Variable volume mechanism",[{"id":"ram","tool":"piston","options":{"fluid":"gas"}}],[{"say":"The moving rod and seal reduce the size of the chamber together.","focus":["ram"],"intent":"process","actions":[{"op":"operate","target":"ram","to":1}]},{"say":"Retracting the same piston increases chamber volume again.","focus":["ram"],"intent":"process","actions":[{"op":"operate","target":"ram","to":0}]}])
	built=admit(source)
	if not built.is_empty():
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Piston loads")
		player.seek(0.);var initial:=player.property(player.objects.d1_fluid,"width")
		player.seek(3.8)
		check(player.property(player.objects.d1_fluid,"width")<initial,"Chamber actually contracts with the rigid piston")
		player.seek(7.8)
		check(absf(player.property(player.objects.d1_fluid,"width")-initial)<.001,"Retraction restores chamber width")
		check(built.receipt.director_quality.ok,"Piston demonstrates real coordinated motion")

func test_comparison_and_structure() -> void:
	var source:=fixture("Compare two quantities",[{"id":"c","tool":"comparison","options":{"values":["a","b"],"labels":["First","Second"],"maximum":10,"unit":"L"}}],[{"say":"The second quantity grows relative to the first on the common scale.","focus":["c"],"intent":"process","actions":[{"op":"sweep","quantity":"b","to":8}]}],{"parameters":{"a":[4,4,4],"b":[2,2,8]}})
	var built:=admit(source)
	if not built.is_empty():
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Common-scale comparison loads")
		player.seek(3.8)
		check(absf(player.property(player.objects.d1_bar1,"width")/player.property(player.objects.d1_bar0,"width")-2.)<.001,"Common scale represents twice the actual quantity")
		check(absf(player.property(player.objects.d1_number1,"value")-8.)<.001,"Bar and readout share swept quantity")
	source=fixture("Fixed beam response",[{"id":"beam","tool":"cantilever","options":{"material":"metal","deflection_fraction":.06}}],[{"say":"As the tip load grows the fixed end remains stationary and the beam deforms.","focus":["beam"],"intent":"process","actions":[{"op":"operate","target":"beam","to":1}]},{"say":"As the load decreases the elastic beam returns to its original shape.","focus":["beam"],"intent":"process","actions":[{"op":"operate","target":"beam","to":0}]}])
	built=admit(source)
	if not built.is_empty():
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Cantilever loads")
		player.seek(3.8)
		var points: PackedVector2Array=player.path_geometry("d1_beam",false).points
		check(points[0].is_equal_approx(Vector2(170,158)),"Fixed end remains fixed")
		check(absf(points[-1].y-192.8)<.01 and absf(player.property(player.objects.d1_tip,"y")-148.8)<.01,"Beam end and load move together")
		player.seek(7.8)
		check(absf(player.path_geometry("d1_beam",false).points[-1].y-158.)<.01,"Beam returns to its original shape")
		check(built.receipt.director_quality.ok,"Actual deformation satisfies motion audit")



func test_ac_and_probe_motion() -> void:
	var source:=fixture("AC source and synchronized waveform",[{"id":"ac","tool":"ac_circuit","options":{"peak_voltage":12,"resistance":12,"period":8}}],[{"say":"The source drives alternating current around the closed resistive circuit.","focus":["ac"],"intent":"continuous"},{"say":"The current waveform changes in phase with the reversing source polarity.","focus":["ac"],"intent":"continuous","actions":[{"op":"show_waveform","target":"ac"}]},{"say":"The same electrons move back and forth rather than traveling continually around the loop.","focus":["ac"],"intent":"continuous"}])
	var built:=admit(source)
	if not built.is_empty():
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"AC shared circuit and waveform load")
		check(built.slide.elements[0].scene.topology.closed,"AC circuit has a real closed terminal topology")
		player.seek(.5)
		check(player.property(player.objects.d1_waveform,"alpha")<.1,"Waveform initially hidden")
		player.seek(5.)
		check(player.property(player.objects.d1_waveform,"alpha")>.9 and absf(player.property(player.objects.d1_circuit,"x"))<.01,"The entire circuit moves aside before the waveform appears")
		for at in [0.,2.,4.,6.,8.,10.,4.]:
			player.seek(float(at))
			var expected: float=cos(TAU*float(at)/8.)
			check(absf(player.property(player.objects.d1_source,"polarity")-expected)<.0001,"Source polarity follows voltage")
			check(absf(player.property(player.objects.d1_current,"value")-expected)<.0001,"Current follows independently calculated V/R")
			check(absf(player.property(player.objects.d1_voltage,"value")-12.*expected)<.0001,"Voltage readout follows the same phase")
			var cursor:=player.graph_cursor(player.objects.d1_graph)
			check(cursor.is_finite() and absf(cursor.x-fmod(float(at),8.))<.0001 and absf(cursor.y-expected)<.0001,"Graph cursor agrees with circuit phase and current")
		player.seek(0.)
		var initial: Vector2=player.particle_samples(player.objects.d1_electrons)[0].position
		player.seek(2.)
		var left: Vector2=player.particle_samples(player.objects.d1_electrons)[0].position
		player.seek(6.)
		var right: Vector2=player.particle_samples(player.objects.d1_electrons)[0].position
		player.seek(8.)
		check(left.x<initial.x and right.x>initial.x,"Electron drift reverses about the same equilibrium location")
		check(initial.distance_to(player.particle_samples(player.objects.d1_electrons)[0].position)<.001,"Same electron returns after a full cycle")
		check(built.receipt.director_quality.ok,"AC reference-class scene passes physical progression checks")
	var probe_source:=fixture("Exchange measurement probes",[{"id":"circuit","tool":"series_circuit","options":{"voltage":3}}],[{"say":"The connected probes first indicate the positive voltage.","focus":["circuit"],"intent":"inspect","actions":[{"op":"measure_between","target":"circuit"}]},{"say":"Withdraw the probes, exchange them and reconnect to reverse the measurement.","focus":["circuit"],"intent":"transform","actions":[{"op":"reverse_probes","target":"circuit"}]},{"say":"Now show the illustrative charge packets moving around the loop.","focus":["circuit"],"intent":"continuous","actions":[{"op":"demonstrate_flow","target":"circuit"}]}])
	built=admit(probe_source)
	if not built.is_empty():
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Probe exchange without unrelated particle motion loads")
		player.seek(4.9)
		check(player.property(player.objects.d1_flow,"alpha")<.1,"Charge flow remains hidden during independent probe-motion test")
		var points: PackedVector2Array=player.path_geometry("d1_forward_red",false).points
		var tip: Dictionary=player.objects.d1_forward_a
		check(points[0].distance_to(Vector2(player.property(tip,"x"),player.property(tip,"y")))<.01,"Moving lead remains attached to its moving probe tip")
		check(player.property(player.objects.d1_reading,"alpha")<.1,"Meter does not report a connected reading during exchange")
		player.seek(6.5)
		check(absf(player.property(player.objects.d1_reading,"value")+3.)<.001 and player.property(player.objects.d1_reading,"alpha")>.9,"Reading returns with reversed sign when probes reconnect")
		check(built.receipt.director_quality.ok and built.receipt.director_quality.beats[1].changing_objects>0,"Probe exchange is real motion even without visible charge particles")

func test_waves_and_oscillators() -> void:
	for mode in ["transverse","longitudinal"]:
		var source:=fixture("Traveling "+mode+" wave",[{"id":"medium","tool":"wave","options":{"mode":mode,"cycles_per_second":.5,"wavelength_fraction":1.}}],[{"say":"The medium oscillates locally as the wave phase travels through it.","focus":["medium"],"intent":"continuous"}])
		var built:=admit(source)
		if built.is_empty():continue
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Traveling wave loads")
		var bead: Dictionary=player.objects.d1_mass6
		player.seek(0.)
		var initial:=Vector2(player.property(bead,"x"),player.property(bead,"y"))
		player.seek(.5)
		var quarter:=Vector2(player.property(bead,"x"),player.property(bead,"y"))
		check(initial.distance_to(quarter)>5.,"Actual tracer moves within a quarter period")
		check(is_equal_approx(initial.x,quarter.x) if mode=="transverse" else is_equal_approx(initial.y,quarter.y),"Motion is along the correct axis")
		if mode=="transverse":
			var points: PackedVector2Array=player.path_geometry("d1_link6",false).points
			check(points[-1].distance_to(quarter)<.01,"Wave connector ends at actual moving particle")
		player.seek(2.)
		check(initial.distance_to(Vector2(player.property(bead,"x"),player.property(bead,"y")))<.001,"Same material particle returns after one period")
		player.seek(.5)
		check(quarter.distance_to(Vector2(player.property(bead,"x"),player.property(bead,"y")))<.001,"Wave is deterministic after seeking")
		check(built.receipt.director_quality.ok,"Traveling wave passes actual motion sampling")
	for mode in ["pendulum","spring_mass"]:
		var source:=fixture("Harmonic "+mode,[{"id":"system","tool":"oscillator","options":{"mode":mode,"cycles_per_second":.5}}],[{"say":"The moving component oscillates about equilibrium while its attachment stays connected.","focus":["system"],"intent":"continuous"}])
		var built:=admit(source)
		if built.is_empty():continue
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Harmonic mechanism loads")
		player.seek(0.)
		if mode=="pendulum":
			var initial: Vector2=player.object_pose(player.objects.d1_bob,false).transform.origin
			player.seek(.5)
			var quarter: Vector2=player.object_pose(player.objects.d1_bob,false).transform.origin
			check(initial.distance_to(quarter)>10.,"Pendulum bob actually swings")
			check(absf(quarter.distance_to(Vector2(420,95))-174.)<.001,"Pendulum retains rigid length")
			player.seek(2.)
			check(initial.distance_to(player.object_pose(player.objects.d1_bob,false).transform.origin)<.001,"Pendulum returns to initial position")
		else:
			var width:=player.property(player.objects.d1_coil,"width")
			player.seek(.5)
			var next:=player.property(player.objects.d1_coil,"width")
			check(absf(width-next)>20.,"Spring really changes length")
			check(absf(player.property(player.objects.d1_mass,"x")-147.-next)<.001,"Mass stays attached to spring end")
			player.seek(2.)
			check(absf(player.property(player.objects.d1_coil,"width")-width)<.001,"Spring returns to initial length")
		check(built.receipt.director_quality.ok,"Harmonic mechanism passes actual motion sampling")
	var bad:=fixture("Invalid wave",[{"id":"medium","tool":"wave","options":{"mode":"longitudinal","amplitude_fraction":.9}}],[{"say":"An impossible amplitude must not cause particles to pass through each other.","focus":["medium"],"intent":"continuous"}])
	check(not Semantic.compile(bad).get("ok",false),"Unsafe overlapping longitudinal amplitude is rejected")

func test_generalization() -> void:
	var source:=fixture("A visitor and flower",[{"id":"garden","tool":"assembly","options":{"parts":[{"id":"flower","shape":"flower","size":[1.6,2.2,1.6],"material":"tissue"},{"id":"visitor","shape":"insect","size":[1.0,.7,1.0],"beside":"flower","side":"right","clearance":.2,"material":"metal"}],"view":"isometric"}}],[{"say":"The winged visitor moves its wings beside the flower.","focus":["garden/visitor"],"intent":"process","actions":[{"op":"flap","target":"garden/visitor","by":35}]}])
	var built:=admit(source)
	if not built.is_empty():
		check(built.receipt.director_quality.ok,"Generic assembly motion is measured through native joints")
		check(built.receipt.identities.has("garden/visitor.left_wing1"),"New subject exposes reusable joint identity")
		check(built.receipt.get("native_views",{}).has("garden"),"Native director fitted real mesh motion envelope")
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Fitted assembly loads")
		player.seek(2.)
		var fitting: Dictionary=Director.SpatialLayout.projected(player,"d1_native")
		var occupied:=Rect2()
		for node in fitting.get("nodes",{}).values():occupied=node.rect if not occupied.has_area() else occupied.merge(node.rect)
		check(occupied.size.y>=190. or occupied.size.x>=430.,"Expanded native assembly fills a meaningful portion of its view")
	var rejected:=fixture("Invalid tool",[{"id":"a","tool":"unknown","options":{}}],[{"say":"A fabricated tool must not be accepted.","focus":["a"],"intent":"inspect"}])
	check(not Semantic.compile(rejected).get("ok",false),"Unknown tools rejected")
	var still_source:=fixture("A falsely moving structure",[{"id":"atom","tool":"particle_structure","options":{}}],[{"say":"A stationary picture cannot demonstrate continuous movement.","focus":["atom"],"intent":"continuous"}])
	built=Semantic.compile(still_source)
	check(built.get("ok",false) and not built.receipt.director_quality.ok,"Static geometry is playable but cannot pass a motion claim")
	var legacy: Dictionary={"title":"Captured schema failure","objects":[{"id":"a","shape":"line","size":[2,.05]},{"id":"b","shape":"line","size":[2,.05]},{"id":"caption","shape":"sign","label":"Electric charge"}],"beats":[{"say":"The geometry and unit caption remain part of the source.","focus":["a","b","caption"],"intent":"inspect"}],"raw_scene":{}}
	var normalized:=Repair.normalize(legacy)
	check(not normalized.source.has("raw_scene") and normalized.source.objects[0].size[1]==.06 and normalized.source.objects[1].size[1]==.06,"All compatible dimensions and the empty raw scene repaired in one pass")
	check(normalized.source.objects[2].shape=="caption","A concept caption never becomes a bus sign")

func native_frames() -> void:
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1" or DisplayServer.get_name()=="headless":return
	var path:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if path.is_empty():return
	for i in cases.size():
		var built: Dictionary=cases[i].compiled
		var player:=Player.new()
		if not player.load_scene(built.slide.elements[0].scene):continue
		var viewport:=SubViewport.new();viewport.size=Vector2i(960,520);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var canvas:=Canvas.new();canvas.size=Vector2(960,520);canvas.show_progress=false;viewport.add_child(canvas)
		for k in built.slide.beats.size():
			var window: Array=built.slide.beats[k].animation_windows.visual
			var first_pixels:=PackedByteArray()
			var changed_pixels:=false
			var sample_index:=0
			for fraction in [.15,.5,.85]:
				player.seek(lerpf(float(window[0]),float(window[1]),float(fraction)));player.playing=false
				canvas.show_checkpoint("visual_director",player.snapshot())
				for tick in 3:await process_frame
				await RenderingServer.frame_post_draw
				var image:=viewport.get_texture().get_image()
				check(not image.is_empty(),"Native director produces actual pixels")
				if not image.is_empty():
					var pixels:=image.get_data()
					if first_pixels.is_empty():first_pixels=pixels
					elif pixels!=first_pixels:changed_pixels=true
					var suffix: String="" if sample_index==1 else "_sample"+str(sample_index+1)
					check(image.save_png(path.path_join("director_%02d_beat_%02d%s.png"%[i+1,k+1,suffix]))==OK,"Director frame saved")
				sample_index+=1
			if built.slide.beats[k].intent in ["process","continuous","transform"]:check(changed_pixels,"Native process frames change across the narrated beat")
		viewport.queue_free();await process_frame

func run() -> void:
	create_timer(120.).timeout.connect(func():quit(1))
	test_material();test_flow();test_circuit();test_mechanisms();test_comparison_and_structure();test_waves_and_oscillators();test_ac_and_probe_motion();test_generalization()
	await native_frames()
	print("VISUAL_DIRECTOR "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
