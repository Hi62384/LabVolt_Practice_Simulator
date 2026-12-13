extends SceneTree
## Deterministic scientific and temporal verification, not live generation/TTS.
const Fixtures = preload("res://tests/campus/academics/acceptance_measurement_fixtures.gd")
const Slides = preload("res://scripts/campus/academics/educational_slide.gd")
const Document = preload("res://scripts/procedural_animation/document.gd")
const GraphGeometry = preload("res://scripts/procedural_animation/graph_geometry.gd")
const Playback = preload("res://scripts/procedural_animation/playback.gd")
const Visuals = preload("res://scripts/campus/academics/classroom_visuals.gd")
var checks := 0
var failures: Array[String] = []
var cases: Array = []

func _initialize() -> void:run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:failures.append(description);printerr(description)

func near(actual: float, expected: float, description: String, tolerance: float = .00001) -> void:
	check(is_finite(actual) and absf(actual-expected) <= tolerance,description+": got "+str(actual)+", expected "+str(expected))

func run() -> void:
	for fixture: Dictionary in Fixtures.all():
		var before := JSON.stringify(fixture)
		var built := Slides.build(fixture.stage,fixture.item)
		check(built.get("ok",false),fixture.name+" strict production build: "+str(built.get("errors",[]))+" "+str(built.get("educational_validation",{})))
		check(JSON.stringify(fixture)==before,fixture.name+" compiler leaves fixture immutable")
		check(not built.get("reference_fixture",false),fixture.name+" never selects production fixture fallback")
		check(fixture.capture_times.size()==fixture.presentation.beats.size(),fixture.name+" every capture identifies an authored beat")
		var quality := Document.quality_report(fixture.presentation.elements[0].scene)
		check(quality.ok,fixture.name+" visual quality: "+str(quality.issues))
		if not built.get("ok",false) or not quality.ok:continue
		check(built.get("prepared_direct",false),fixture.name+" uses prepared geometry rather than handwriting")
		built.id=fixture.name;built.segment=0
		var activity: Dictionary={"phase":"lesson"}
		check(Visuals.prepare_presentation(activity,built,100),fixture.name+" enters actual presentation playback")
		if not activity.has("presentation_playbacks"):continue
		match fixture.name:
			"acceptance_density_current":probe_current(fixture,activity)
			"acceptance_phasor_sine":probe_phasor(fixture,activity)
			"acceptance_rms_heating":probe_rms(fixture,activity)
	var report := {"scope":"Test-authored B/E/G scientific sequences through strict production compilation and playback; no live AI, PCM, native render or whole-course claim","live_ai":false,"actual_audio":false,"checks":checks,"failures":failures,"cases":cases}
	var output := OS.get_environment("LABVOLT_ACCEPTANCE_MEASUREMENT_REPORT")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output.get_base_dir())
		var file := FileAccess.open(output,FileAccess.WRITE)
		if file==null:check(false,"Cannot write acceptance measurement evidence")
		else:file.store_string(JSON.stringify(report,"\t"));file.close()
	print("ACCEPTANCE_MEASUREMENT_SEQUENCES ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," cases=",cases.size())
	quit(0 if failures.is_empty() else 1)

func cue(fixture: Dictionary,activity: Dictionary,index: int) -> RefCounted:
	var at := float(fixture.capture_times[index])
	check(Visuals.presentation_command(activity,"illustration",{"op":"seek","value":at},100+at),fixture.name+" seek cue "+str(index))
	check(Visuals.apply_presentation_beat(activity,index,100+at),fixture.name+" apply cue "+str(index))
	return activity.presentation_playbacks.illustration

func state(player: RefCounted) -> Dictionary:
	var parameters: Dictionary={}
	for id: String in player.scene.get("parameters",{}):parameters[id]=player.live_parameters.get(id,player.scene.parameters[id][0])
	var result: Dictionary={"time":player.clock,"measurements":player.measurements.duplicate(true),"parameters":parameters,"visible":[]}
	for object: Dictionary in player.scene.objects:
		if player.visible_at_time(object):result.visible.append(object.id)
	return result

func probe_current(fixture: Dictionary,activity: Dictionary) -> void:
	var player := cue(fixture,activity,0)
	var samples: Array=[state(player)]
	var initial: Array=player.particle_samples(player.objects.sparse_parcels)
	player.seek(.75)
	check(initial==player.particle_samples(player.objects.sparse_parcels),"Current example remains stationary before measurement start")
	near(player.measurements.span_s,0,"Stopwatch starts at zero")
	near(player.measurements.low_n,0,"Low-density counter starts at zero")
	near(player.measurements.high_n,0,"High-density counter starts at zero")
	player=cue(fixture,activity,1)
	near(player.property(player.objects.sparse_parcels,"rate"),player.property(player.objects.dense_parcels,"rate"),"Different density does not change carrier speed")
	var low_start: Vector2=player.particle_samples(player.objects.sparse_parcels)[1].position
	var high_start: Vector2=player.particle_samples(player.objects.dense_parcels)[2].position
	player.seek(1.1)
	var low_delta: Vector2=player.particle_samples(player.objects.sparse_parcels)[1].position-low_start
	var high_delta: Vector2=player.particle_samples(player.objects.dense_parcels)[2].position-high_start
	near(low_delta.x,10.75,"Low-density packet moves at 107.5 pixels per second")
	near(high_delta.x,low_delta.x,"Denser stream corresponding packet moves equally far")
	check(fixture.capture_samples[0].time==1.25 and fixture.capture_samples[0].beat==1,"Native motion sample avoids whole-second particle-spacing alias")
	player.seek(1.25)
	var captured_low: Vector2=player.particle_samples(player.objects.sparse_parcels)[1].position-low_start
	var captured_high: Vector2=player.particle_samples(player.objects.dense_parcels)[2].position-high_start
	near(captured_low.x,26.875,"Capture frame visibly moves the sparse packet by one quarter second")
	near(captured_high.x,captured_low.x,"Capture frame visibly preserves equal carrier speed")
	var moving_sample:=state(player)
	moving_sample.equal_speed_displacements_px=[captured_low.x,captured_high.x]
	samples.append(moving_sample)
	player.seek(1.49999)
	near(player.measurements.high_n,0,"Counter does not increment before physical crossing")
	var before: Vector2=player.particle_samples(player.objects.dense_parcels)[3].position
	player.seek(1.50001)
	var after: Vector2=player.particle_samples(player.objects.dense_parcels)[3].position
	check(before.x<475 and after.x>475,"Counted carrier actually straddles the detector geometry")
	near(player.measurements.high_n,1,"Counter increments at the crossing")
	near(player.measurements.low_n,0,"Sparse source has not yet crossed its next packet")
	player=cue(fixture,activity,2)
	near(player.measurements.span_s,2,"Both sources share the same partial interval")
	near(player.measurements.low_n,2,"Two sparse packets cross by two seconds")
	near(player.measurements.high_n,4,"Four dense packets cross by two seconds")
	samples.append(state(player))
	player=cue(fixture,activity,3)
	for pair: Array in [["span_s",4],["low_n",4],["high_n",8],["low_q",2],["high_q",4],["low_i",.5],["high_i",1]]:
		near(float(player.measurements[pair[0]]),float(pair[1]),"Complete measured interval "+str(pair[0]))
	check(not player.visible_at_time(player.objects.sparse_substitution),"Substitution is withheld until after the measured result")
	var stopped_low: Array=player.particle_samples(player.objects.sparse_parcels)
	var stopped_high: Array=player.particle_samples(player.objects.dense_parcels)
	var saved: Dictionary=player.snapshot()
	samples.append(state(player))
	for index in range(4,fixture.capture_times.size()):
		player=cue(fixture,activity,index)
		check(stopped_low==player.particle_samples(player.objects.sparse_parcels) and stopped_high==player.particle_samples(player.objects.dense_parcels),"Stopped measurement preserves both visible populations at cue "+str(index))
		near(player.measurements.span_s,4,"Clock stays at measured four seconds during explanation")
		near(player.measurements.high_q,4,"Charge stays measured rather than invented during explanation")
		samples.append(state(player))
	check(player.visible_at_time(player.objects.sparse_substitution) and player.visible_at_time(player.objects.dense_substitution),"Both measured substitutions are finally visible")
	var restored:=Playback.new()
	check(restored.restore_checkpoint(saved),"Measured comparison checkpoint restores")
	restored.seek(8)
	near(restored.measurements.high_n,8,"Restoration does not recount stopped packets")
	check(stopped_high==restored.particle_samples(restored.objects.dense_parcels),"Restoration retains the stopped motion history")
	# Independent geometric oracle: count actual rendered carrier positions
	# crossing the same x coordinate, rather than duplicating engine formulas.
	var stepped:=Playback.new()
	check(stepped.load_scene(fixture.presentation.elements[0].scene),"Independent crossing oracle loads")
	stepped.seek(1);check(stepped.command({"op":"parameter","id":"carrier_rate","value":.25}),"Independent oracle starts both streams")
	var counts: Dictionary={"sparse_parcels":0,"dense_parcels":0}
	var previous: Dictionary={}
	for id: String in counts:previous[id]=stepped.particle_samples(stepped.objects[id])
	for frame in range(1,481):
		stepped.seek(1+float(frame)/120)
		for id: String in counts:
			var next: Array=stepped.particle_samples(stepped.objects[id])
			for index in next.size():
				if previous[id][index].generation==next[index].generation and previous[id][index].position.x<475 and next[index].position.x>=475:counts[id]+=1
			previous[id]=next
			var measurement := "low_n" if id=="sparse_parcels" else "high_n"
			near(float(stepped.measurements[measurement]),float(counts[id]),"120 Hz geometric event count agrees at frame "+str(frame)+" "+id)
	near(counts.sparse_parcels,4,"Independent geometry gives four low-density crossings")
	near(counts.dense_parcels,8,"Independent geometry gives eight high-density crossings")
	cases.append({"name":fixture.name,"acceptance_cases":fixture.acceptance_cases,"samples":samples,"geometric_oracle_crossings":counts,"sample_steps":480,"scope":fixture.scientific_scope})

func probe_phasor(fixture: Dictionary,activity: Dictionary) -> void:
	var player:=cue(fixture,activity,0)
	var samples: Array=[]
	for index in 65:
		var at:=float(index)/16
		player.seek(at)
		var expected:=2*sin(TAU*.25*at)
		near(player.measurements.instant_v,expected,"Phasor shared instantaneous voltage")
		near(player.property(player.objects.rotating_arm,"height"),-27*expected,"Vertical vector projection matches signed voltage")
		near(player.property(player.objects.height_arm,"height"),-27*expected,"Visible projection uses the same vertical scale")
		near(Vector2(player.property(player.objects.rotating_arm,"width"),player.property(player.objects.rotating_arm,"height")).length(),54,"Rotation preserves peak magnitude")
		var plot_t:=at-4*floorf(at/4)
		near(player.sample("projected_wave",plot_t),expected,"Sine plot and rotating vector agree")
		near(player.property(player.objects.curve_cursor,"y"),240-27*expected,"Trace endpoint equals the vector height")
		var real_plot := GraphGeometry.point(player.objects.projected_wave,Vector2(plot_t,expected))
		# Vector2 is float32 while expression scalars are float64; allow less
		# than one ten-thousandth of a logical pixel in renderer coordinates.
		near(player.property(player.objects.curve_cursor,"x"),real_plot.x,"Trace endpoint follows the renderer's inset time axis",.0001)
		near(player.property(player.objects.curve_cursor,"y"),real_plot.y,"Trace endpoint follows the renderer's inset voltage axis",.0001)
		near(player.property(player.objects.projected_wave,"progress"),clampf(at/4,0,1),"Trace reveals only elapsed first-cycle samples")
	for index in range(1,fixture.capture_times.size()):
		player=cue(fixture,activity,index)
		near(float(player.measurements.cycle_s)*float(player.scene.parameters.hertz[0]),1,"Frequency and period remain reciprocal after cue "+str(index))
		samples.append(state(player))
		if index==1:near(player.measurements.instant_v,2,"Positive quarter-cycle peak")
		if index==2:near(player.measurements.instant_v,0,"Half-cycle reverses polarity through zero")
		if index==3:near(player.measurements.instant_v,-2,"Negative quarter-cycle peak")
		if index==4:near(player.property(player.objects.rotating_arm,"width"),54,"Full cycle returns to the original vector")
		if index==5:
			near(player.measurements.instant_v,3,"Amplitude command raises actual peak")
			near(player.measurements.cycle_s,4,"Amplitude edit leaves the period unchanged")
		if index==6:
			near(player.measurements.cycle_s,2,"Frequency doubling halves period")
			player.seek(8.5);near(player.measurements.instant_v,3,"Faster wave reaches its next positive peak in half a second")
			player.seek(9.5);near(player.measurements.instant_v,-3,"Faster wave reverses to the negative peak")
	near(player.measurements.phase_deg,90,"Final phase command is one quarter-cycle")
	near(player.sample("projected_wave",0),3,"Shifted wave begins at its positive peak")
	near(player.sample("zero_phase_wave",0),0,"Reference waveform remains at zero starting phase")
	check(player.visible_at_time(player.objects.zero_phase_wave),"Phase reference is revealed at its explanatory cue")
	for at in [.13,.7,1.2]:near(player.sample("projected_wave",at),player.sample("zero_phase_wave",at+.5),"Positive phase is a time lead, not a frequency change")
	# Verify the plotting transform beyond only the two narrated frequencies.
	for frequency in [.125,.3,.5]:
		check(player.command({"op":"parameter","id":"hertz","value":frequency}),"Valid independent frequency accepted")
		player.seek(11.37)
		var cursor_time: float=(player.property(player.objects.curve_cursor,"x")-476)/406*float(player.measurements.cycle_s)
		near(player.sample("projected_wave",cursor_time),float(player.measurements.instant_v),"Moving point remains on waveform with dynamic period "+str(frequency))
		near(player.property(player.objects.projected_wave,"x_max"),1.0/frequency,"Graph axis rescales with period")
		var evaluated_graph: Dictionary=player.objects.projected_wave.duplicate(true)
		evaluated_graph.x_max=player.property(player.objects.projected_wave,"x_max")
		var actual_pixel := GraphGeometry.point(evaluated_graph,Vector2(cursor_time,float(player.measurements.instant_v)))
		near(actual_pixel.x,player.property(player.objects.curve_cursor,"x"),"Changed-frequency cursor remains on the renderer's actual x coordinate",.0001)
		near(actual_pixel.y,player.property(player.objects.curve_cursor,"y"),"Changed-frequency cursor remains on the renderer's actual y coordinate",.0001)
	cases.append({"name":fixture.name,"acceptance_cases":fixture.acceptance_cases,"samples":samples,"projection_grid_samples":65,"independent_frequencies_hz":[.125,.3,.5],"scope":fixture.scientific_scope})

func probe_rms(fixture: Dictionary,activity: Dictionary) -> void:
	var player:=cue(fixture,activity,0)
	var samples: Array=[state(player)]
	near(player.measurements.energy_j,0,"Resistor energy begins at zero")
	check(not player.visible_at_time(player.objects.take_root) and not player.visible_at_time(player.objects.equivalent_dc),"RMS answer and equivalent DC are not revealed initially")
	for at in [0.0,2.0,4.0]:
		player.seek(at)
		check(float(player.measurements.instant_a)==0.0,"Ideal current zero crossing displays exact zero at "+str(at))
		check(float(player.measurements.instant_w)==0.0,"Ideal zero current produces exactly zero heating power at "+str(at))
	player=cue(fixture,activity,1)
	near(player.measurements.instant_a,2,"Positive peak is two amperes")
	near(player.measurements.instant_w,40,"Positive peak heating obeys R i squared")
	var forward_width:=float(player.property(player.objects.signed_arrow,"width"))
	var positive_glow:=float(player.property(player.objects.heat_glow,"alpha"))
	samples.append(state(player))
	player=cue(fixture,activity,2)
	near(player.measurements.instant_a,-2,"Negative peak has equal opposite current")
	near(player.measurements.instant_w,40,"Negative peak generates equal positive heat")
	near(player.property(player.objects.signed_arrow,"width"),-forward_width,"Visible current arrow actually reverses")
	near(player.property(player.objects.heat_glow,"alpha"),positive_glow,"Equal opposite currents show equal heating intensity")
	samples.append(state(player))
	# Independent trapezoidal integration of the actual graph samples verifies
	# the analytic running integral, including non-quarter-cycle partial times.
	var quadrature: Array=[]
	for until in [.5,1.0,2.3,4.0]:
		var integral_i:=0.0
		var integral_i2:=0.0
		var integral_p:=0.0
		var steps:=2048
		var dt:=float(until)/steps
		for index in range(steps+1):
			var at:=index*dt
			var weight:=.5 if index==0 or index==steps else 1.0
			var amperes:=float(player.sample("signed_current",at))
			var watts:=float(player.sample("resistor_power",at))
			integral_i+=weight*amperes*dt
			integral_i2+=weight*amperes*amperes*dt
			integral_p+=weight*watts*dt
		player.seek(float(until))
		near(player.measurements.mean_a,integral_i/float(until),"Analytic signed mean matches independent graph quadrature",.00002)
		near(player.measurements.mean_a2,integral_i2/float(until),"Mean square matches independent graph quadrature",.00002)
		near(player.measurements.energy_j,integral_p,"Accumulated heat matches independent power-graph integral",.00005)
		near(integral_p,10*integral_i2,"Integrated electrical energy uses the same fixed resistor",.00001)
		quadrature.append({"until_s":until,"steps":steps,"integral_i_as":integral_i,"integral_i2_a2s":integral_i2,"energy_j":integral_p,"actual":player.measurements.duplicate(true)})
	player=cue(fixture,activity,3)
	for pair: Array in [["span_s",4],["mean_a",0],["mean_a2",2],["rms_a",sqrt(2.0)],["energy_j",80],["mean_w",20],["dc_w",20],["dc_j",80]]:
		near(float(player.measurements[pair[0]]),float(pair[1]),"Complete-cycle RMS result "+str(pair[0]))
	check(player.visible_at_time(player.objects.signed_mean_result) and not player.visible_at_time(player.objects.square_then_mean),"Signed mean and nonzero heat are explained before RMS arithmetic")
	samples.append(state(player))
	player=cue(fixture,activity,4)
	check(player.visible_at_time(player.objects.squared_current) and player.visible_at_time(player.objects.square_then_mean) and not player.visible_at_time(player.objects.take_root),"Square and mean appear before square root")
	for at in [0,.5,1,1.5,2,2.5,3,3.5,4]:
		near(player.sample("squared_current",float(at)),pow(player.sample("signed_current",float(at)),2),"Displayed squared waveform is the original waveform squared")
	samples.append(state(player))
	player=cue(fixture,activity,5)
	check(player.visible_at_time(player.objects.take_root) and not player.visible_at_time(player.objects.equivalent_dc),"Root stage precedes equivalent steady DC")
	check(float(player.measurements.rms_a)<2,"Sine RMS is below its peak")
	samples.append(state(player))
	player=cue(fixture,activity,6)
	check(player.visible_at_time(player.objects.ac_comparison) and player.visible_at_time(player.objects.equivalent_dc) and player.visible_at_time(player.objects.dc_power_line),"Final comparison reveals both AC and equivalent DC")
	near(player.sample("equivalent_dc",1),sqrt(2.0),"Steady DC line is the measured RMS current")
	near(player.sample("dc_power_line",3),20,"Steady DC power line is average AC power")
	check(absf(player.sample("resistor_power",1)-player.sample("dc_power_line",1))>10,"Equal heating does not falsely claim equal instantaneous powers")
	near(player.measurements.dc_j,player.measurements.energy_j,"Equivalent DC delivers the same full-interval energy")
	player.seek(8)
	near(player.measurements.energy_j,80,"Post-measurement explanation cannot extend the measured energy")
	samples.append(state(player))
	var saved: Dictionary=player.snapshot()
	var restored:=Playback.new()
	check(restored.restore_checkpoint(saved),"RMS checkpoint restores")
	near(restored.measurements.rms_a,sqrt(2.0),"RMS restoration keeps the full-cycle measured value")
	cases.append({"name":fixture.name,"acceptance_cases":fixture.acceptance_cases,"samples":samples,"independent_graph_quadrature":quadrature,"scope":fixture.scientific_scope})
