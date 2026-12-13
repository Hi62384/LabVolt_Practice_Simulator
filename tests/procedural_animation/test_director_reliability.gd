extends SceneTree
const Director=preload("res://scripts/procedural_animation/visual_director.gd")
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
var failures: Array[String]=[]
var checks:=0
func _initialize() -> void:call_deferred("run")
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error(message)

func tracks_are_ordered(object: Dictionary) -> bool:
	for frames: Array in object.get("tracks",{}).values():
		var last:=-1.
		for frame in frames:
			if float(frame[0])<=last:return false
			last=float(frame[0])
	return true

func test_same_instant_operations() -> void:
	var object: Dictionary={"id":"item","type":"circle","alpha":0.}
	Director._set_channel(object,"alpha",4.,1.)
	Director._set_channel(object,"alpha",4.,0.)
	Director._set_channel(object,"alpha",4.,1.)
	Director._set_channel(object,"alpha",2.,0.)
	check(tracks_are_ordered(object),"Repeated same-time visibility and earlier holds are sorted")
	check(Director._channel_at(object,"alpha",3.9)==0.,"A later visibility change cannot flash before its boundary")
	check(Director._channel_at(object,"alpha",4.)==1.,"The last same-time operation owns the destination")
	var pose: Dictionary={"id":"pose","type":"circle","x":10.}
	Director._animate(pose,"x",0.,4.,110.)
	Director._animate(pose,"x",2.,3.,80.)
	check(is_equal_approx(Director._channel_at(pose,"x",2.),60.),"Inserted animation starts at actual interpolated pose, not a future endpoint")
	check(tracks_are_ordered(pose),"Overlapping authoring keeps canonical sorted numeric tracks")

func test_combined_measurement_actions() -> void:
	var source: Dictionary={"title":"Measured energy and charge","director":{"panels":[{"id":"circuit","tool":"series_circuit","options":{"voltage":3,"energy":3,"charge":1,"load":"resistor"}}]},"beats":[
		{"say":"The source and load form a complete circuit.","focus":["circuit"],"intent":"introduce"},
		{"say":"Energy transfers as charge flows, while the meter measures voltage.","focus":["circuit"],"intent":"process","actions":[{"op":"demonstrate_flow","target":"circuit"},{"op":"transfer_energy","target":"circuit"},{"op":"measure_between","target":"circuit"}]},
		{"say":"Exchange the probes to reverse the measured sign.","focus":["circuit"],"intent":"transform","actions":[{"op":"measure_between","target":"circuit"},{"op":"reverse_probes","target":"circuit"}]}
	]}
	var result:=Semantic.compile(source)
	check(result.get("ok",false),"Combined recorded voltage operations compile: "+str(result.get("error","")))
	if not result.get("ok",false):return
	var scene: Dictionary=result.slide.elements[0].scene
	for item: Dictionary in scene.objects:check(tracks_are_ordered(item),"Sorted animation on "+str(item.id))
	var player:=Player.new()
	check(player.load_scene(scene),"Combined action scene loads through production player")
	for at in [9.,2.,10.5,5.,10.5]:
		player.seek(float(at))
		check(player.numeric_errors.is_empty(),"Combined action seeking has no numeric errors")

func test_long_seek_tracks() -> void:
	var frames: Array=[]
	for i in 100:frames.append([float(i),float(i%7)*9.])
	var scene: Dictionary={"version":2,"title":"Long narration cue track","duration":100.,"objects":[{"id":"dot","type":"circle","x":40.,"y":160.,"radius":15.,"tracks":{"x":frames},"track_easing":{"x":"linear"}}]}
	var player:=Player.new();check(player.load_scene(scene),"Bounded extended numeric track is admitted")
	for time in [0.,.25,9.,53.5,98.75,99.,2.125,65.75]:
		player.seek(float(time))
		var low:=mini(int(time),98)
		var expected:=lerpf(float(frames[low][1]),float(frames[low+1][1]),float(time)-float(low))
		check(is_equal_approx(player.property(player.objects.dot,"x"),expected),"Binary track seeking matches interpolation at "+str(time))
	var excessive: Dictionary=scene.duplicate(true)
	for i in range(100,129):excessive.objects[0].tracks.x.append([float(i),0.])
	excessive.duration=130.
	check(not Document.compile(excessive).ok,"Numeric cue tracks remain bounded at128 keys")

func test_staging_keeps_physical_content_visible() -> void:
	var cutaway: Dictionary={"title":"Flow inside an open wire","director":{"panels":[{"id":"wire","tool":"material_section","options":{"material":"copper","lattice":true}}]},"beats":[
		{"say":"This copper wire contains a fixed lattice.","focus":["wire"],"intent":"introduce"},
		{"say":"Mobile electrons move among the positive ions.","focus":["wire"],"intent":"introduce"},
		{"say":"Follow the mobile charge flowing inside the wire.","focus":["wire"],"intent":"continuous","actions":[{"op":"demonstrate_flow","target":"wire"}]}]}
	var built:=Semantic.compile(cutaway)
	check(built.get("ok",false),"A flow-only cutaway compiles without an explicit interior reveal")
	if built.get("ok",false):
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Flow-only cutaway loads")
		player.seek(9.)
		var flow: Dictionary=player.objects.d1_flow
		check(float(player.object_pose(flow).alpha)>.99,"Intro staging cannot leave the demonstrated carriers hidden")
		check(player.property(player.objects.d1_cover,"alpha")==0.,"A flow-only explanation retains the open cutaway")
	var resistance: Dictionary={"title":"Relative resistance change","director":{"panels":[{"id":"circuit","tool":"series_circuit","options":{"qualitative":true}}]},"beats":[
		{"say":"The source connects to a closed circuit.","focus":["circuit"],"intent":"introduce"},
		{"say":"Resistance measured in ohms increases in this resistor.","focus":["circuit/units"],"intent":"transform","actions":[{"op":"increase_resistance","target":"circuit"}]}]}
	built=Semantic.compile(resistance)
	check(built.get("ok",false),"Physical resistance change takes priority over a competing unit cue")
	if built.get("ok",false):
		var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Relative resistance staging loads")
		player.seek(4.25)
		check(player.property(player.objects.d1_state,"alpha")==0.,"State card waits for the circuit to make room")
		player.seek(4.75)
		check(player.property(player.objects.d1_state,"alpha")==1.,"State card appears after reframing")
		check(player.property(player.objects.d1_units,"alpha")==0.,"Physical state and unit cards never occupy the same slot together")

func test_narrated_lifecycle() -> void:
	var source: Dictionary={"title":"Copper then charge","director":{"panels":[{"id":"wire","tool":"material_section","options":{"material":"copper","lattice":true}}]},"beats":[
		{"say":"First look at this copper wire from the outside.","focus":["wire"],"intent":"introduce","actions":[{"op":"demonstrate_flow","target":"wire"}]},
		{"say":"Now reveal the interior lattice and fixed ions.","focus":["wire"],"intent":"transform","actions":[{"op":"reveal_interior","target":"wire"}]},
		{"say":"Mobile electrons move through the metal.","focus":["wire"],"intent":"continuous","actions":[{"op":"demonstrate_flow","target":"wire"}]},
		{"say":"The copper wire remains a conductor.","focus":["wire"],"intent":"inspect"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Recorded premature flow compiles")
	if not built.get("ok",false):return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Lifecycle scene loads")
	player.seek(2.)
	check(float(player.object_pose(player.objects.d1_flow).alpha)<.01,"No carriers before actual cutaway")
	player.seek(6.5)
	check(float(player.object_pose(player.objects.d1_cover).alpha)<.01,"Cutaway opens before the electron cue")
	check(float(player.object_pose(player.objects.d1_flow).alpha)<.01,"Opening the lattice does not prematurely introduce carriers")
	player.seek(10.)
	check(float(player.object_pose(player.objects.d1_flow).alpha)>.9,"Carriers appear at the narrated electron cue")
	check(float(player.object_pose(player.objects.d1_mobile).alpha)>.9,"Spoken electron label appears")
	player.seek(14.)
	check(float(player.object_pose(player.objects.d1_mobile).alpha)<.01,"Irrelevant electron label fades away")
	check(float(player.object_pose(player.objects.d1_flow).alpha)>.9,"Label retirement never stops physical motion")

func test_rms_progression() -> void:
	var source: Dictionary={"title":"RMS heating","director":{"panels":[{"id":"circuit","tool":"ac_circuit","options":{"peak_voltage":12,"resistance":3,"period":4}}]},"beats":[
		{"say":"AC current flows in both directions. Watch conventional current.","focus":["circuit"],"intent":"continuous","actions":[{"op":"demonstrate_flow","target":"circuit"},{"op":"show_waveform","target":"circuit"}]},
		{"say":"The resistor heats regardless of polarity.","focus":["circuit/load"],"intent":"process","actions":[{"op":"transfer_energy","target":"circuit"}]},
		{"say":"For RMS we square the current.","focus":["circuit"],"intent":"inspect"},
		{"say":"Calculate their average over a complete cycle.","focus":["circuit"],"intent":"inspect"},
		{"say":"Then take the square root.","focus":["circuit"],"intent":"result"},
		{"say":"Compare AC with equivalent steady DC for the same average heating.","focus":["circuit"],"intent":"comparison","actions":[{"op":"set_mode","target":"circuit","mode":"ac"},{"op":"set_mode","target":"circuit","mode":"dc"}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"RMS choreography compiles: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"RMS runtime loads")
	player.seek(.2)
	check(float(player.object_pose(player.objects.d1_direction_label).alpha)<.1,"Late conventional-current caption does not appear in the opening words")
	player.seek(3.)
	check(float(player.object_pose(player.objects.d1_direction_label).alpha)>.9,"Conventional-current caption fades in at its spoken phrase")
	player.seek(10.)
	check(float(player.object_pose(player.objects.d1_sq_plot).alpha)>.9,"Squaring introduces a real squared-current graph")
	check(float(player.object_pose(player.objects.d1_graph).alpha)<.1,"Only the relevant graph remains visible")
	check(float(player.object_pose(player.objects.d1_direction_label).alpha)<.01,"Direction caption retires")
	check(float(player.object_pose(player.objects.d1_note).alpha)<.01,"Redundant boilerplate is suppressed")
	player.seek(14.)
	check(float(player.object_pose(player.objects.d1_m_eq).alpha)>.9,"Mean calculation is a distinct stage")
	player.seek(18.)
	check(float(player.object_pose(player.objects.d1_r_answer).alpha)>.9,"Square root is a distinct stage")
	player.seek(23.5)
	check(absf(player.property(player.objects.d1_current,"value")-4./sqrt(2.))<.001,"Equivalent DC uses RMS, not peak current")
	check(float(player.object_pose(player.objects.d1_e_fill0).alpha)>.9,"Heating comparison has its own visible evidence")

func test_symbolic_probes() -> void:
	var source: Dictionary={"title":"Voltage reference","director":{"panels":[{"id":"circuit","tool":"series_circuit","options":{"qualitative":true}}]},"beats":[{"say":"A voltmeter connects between two terminals.","focus":["circuit"],"intent":"inspect","actions":[{"op":"measure_between","target":"circuit"}]},{"say":"Exchange the probes and the measured sign reverses.","focus":["circuit"],"intent":"transform","actions":[{"op":"reverse_probes","target":"circuit"}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Qualitative probe reversal compiles: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var scene: Dictionary=built.slide.elements[0].scene
	check(not scene.objects.any(func(item):return item.type=="value"),"Symbolic voltage does not invent any measured value")
	var player:=Player.new();check(player.load_scene(scene),"Symbolic probe scene loads")
	player.seek(2.)
	check(float(player.object_pose(player.objects.d1_sign_pos).alpha)>.99,"First reference is positive")
	player.seek(4.8)
	check(float(player.object_pose(player.objects.d1_reading).alpha)<.01,"Disconnected probes suppress the reading")
	player.seek(7.)
	check(float(player.object_pose(player.objects.d1_sign_neg).alpha)>.99 and float(player.object_pose(player.objects.d1_sign_pos).alpha)<.01,"Reversed probes display negative reference sign")
	check(built.receipt.director_quality.ok,"Actual probe movement passes motion audit")

func test_visible_measurement_windows() -> void:
	var source: Dictionary={"title":"Return to a measured flow","director":{"panels":[{"id":"first","tool":"flux_meter","options":{"packets_per_interval":1,"packet_weight":1,"interval":1,"unit":"C","continuous":true}},{"id":"second","tool":"flux_meter","options":{"packets_per_interval":2,"packet_weight":1,"interval":1,"unit":"C","continuous":true}}]},"beats":[{"say":"Count the charge that crosses this plane.","focus":["first"],"intent":"continuous","actions":[{"op":"demonstrate_flow","target":"first"}]},{"say":"Compare a faster flow in a separate experiment.","focus":["second"],"intent":"continuous","actions":[{"op":"demonstrate_flow","target":"second"}]},{"say":"Return to the original experiment and calculate average current.","focus":["first"],"intent":"result"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Interrupted visible experiments compile: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var scene: Dictionary=built.slide.elements[0].scene
	var player:=Player.new()
	check(player.load_scene(scene),"Visible experiment clocks load")
	player.seek(4.);var before: float=player.measurements.d1_q
	player.seek(7.)
	check(is_equal_approx(float(player.measurements.d1_q),before) and is_equal_approx(float(player.measurements.d1_time),4.),"Hidden experiment does not accumulate charge or elapsed time")
	player.seek(10.)
	check(is_equal_approx(float(player.measurements.d1_q),6.) and is_equal_approx(float(player.measurements.d1_time),6.),"Returned experiment resumes the actual crossing and elapsed clocks")
	player.seek(7.)
	check(is_equal_approx(float(player.measurements.d1_q),before),"Window counts survive backwards seeking")
	player.seek(.2)
	check(float(player.object_pose(player.objects.d1_avg_value).alpha)<.01,"Rate result waits for the measured charge and elapsed-time reveal")
	player.seek(3.)
	check(float(player.object_pose(player.objects.d1_avg_value).alpha)>.99,"Calculated rate becomes visible after its two inputs")
	var invalid: Dictionary=scene.duplicate(true)
	invalid.measurements[0].windows=[[0.,5.],[4.,7.]]
	check(not Document.compile(invalid).ok,"Overlapping detector windows are rejected")

func run() -> void:
	test_visible_measurement_windows()
	test_symbolic_probes()
	test_narrated_lifecycle()
	test_rms_progression()
	test_same_instant_operations()
	test_combined_measurement_actions()
	test_long_seek_tracks()
	test_staging_keeps_physical_content_visible()
	print("DIRECTOR_RELIABILITY "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
