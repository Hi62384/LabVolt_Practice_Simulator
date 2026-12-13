extends SceneTree
## Scientific and cue checks for additional TEST-AUTHORED acceptance documents.
## Native raster/readability capture is a separate test; no live AI/audio claim.
const Fixtures = preload("res://tests/campus/academics/acceptance_electron_fixtures.gd")
const Slides = preload("res://scripts/campus/academics/educational_slide.gd")
const Visuals = preload("res://scripts/campus/academics/classroom_visuals.gd")
const Playback = preload("res://scripts/procedural_animation/playback.gd")
const Document = preload("res://scripts/procedural_animation/document.gd")
const Motion = preload("res://scripts/procedural_animation/motion_math.gd")
var failures: Array[String] = []
var checks := 0
var observations: Dictionary = {}

func _initialize() -> void:run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks+=1
	if not condition:failures.append(message);printerr(message)

func near(actual: float, expected: float, message: String, tolerance: float = .0001) -> void:
	check(is_finite(actual) and absf(actual-expected)<tolerance,message+": got "+str(actual)+", expected "+str(expected))

func _player(activity: Dictionary) -> RefCounted:
	return activity.presentation_playbacks.illustration

func _beat(activity: Dictionary, fixture: Dictionary, index: int) -> void:
	var player: RefCounted = _player(activity)
	player.seek(float(fixture.capture_times[index]))
	check(Visuals.apply_presentation_beat(activity,index,100.+float(fixture.capture_times[index])),str(fixture.name)+": actual narration cue "+str(index)+" executes")
	near(player.clock,float(fixture.capture_times[index]),"Cue applies at its authored clock")
	check(int(activity.lecture_presentation_slide.beat_index)==index,"Compiled visual beat identity follows narration cue")

func _origin(player: RefCounted, id: String) -> Vector2:
	return player.object_pose(player.objects[id]).transform.origin

func _electron_mean(player: RefCounted) -> Vector2:
	var sum := Vector2.ZERO
	for index in 6:sum+=_origin(player,"electron_"+str(index))
	return sum/6.

func _positions(player: RefCounted, id: String) -> Array:
	var result: Array = []
	for sample: Dictionary in player.particle_samples(player.objects[id]):result.append(sample.position)
	return result

func _same_positions(a: Array, b: Array, tolerance: float = .0001) -> bool:
	if a.size()!=b.size():return false
	for index in a.size():
		if (a[index] as Vector2).distance_to(b[index])>=tolerance:return false
	return true

func _snapshot_roundtrip(player: RefCounted, particle_id: String = "") -> void:
	var checkpoint: Dictionary = player.snapshot()
	var copy := Playback.new()
	check(copy.restore_checkpoint(JSON.parse_string(JSON.stringify(checkpoint))),"Serialized real engine checkpoint restores")
	near(copy.clock,player.clock,"Checkpoint preserves the animation clock")
	check(copy.measurements==player.measurements,"Checkpoint reconstructs identical measurements")
	if not particle_id.is_empty():check(copy.particle_samples(copy.objects[particle_id])==player.particle_samples(player.objects[particle_id]),"Checkpoint preserves each carrier generation and position")

func run() -> void:
	var reports: Array = []
	for fixture: Dictionary in Fixtures.all():
		var start_checks: int = checks
		var start_failures: int = failures.size()
		var immutable: String = JSON.stringify(fixture)
		var compiled: Dictionary = Slides.build(fixture.stage,fixture.item)
		check(compiled.get("ok",false),str(fixture.name)+": strict production compilation: "+str(compiled.get("errors",[]))+" "+str(compiled.get("educational_validation",{})))
		check(JSON.stringify(fixture)==immutable,"Production compiler does not mutate the fixture")
		check(not compiled.get("reference_fixture",false),"No production template fallback is involved")
		var scene: Dictionary = fixture.presentation.elements[0].scene
		var quality: Dictionary = Document.quality_report(scene)
		check(quality.ok,str(fixture.name)+": scene quality: "+str(quality.issues))
		if compiled.get("ok",false) and quality.ok:
			check(compiled.get("prepared_direct",false),"Prepared direct renderer remains selected")
			check(compiled.beats.size()==fixture.capture_times.size(),"One explicit capture clock exists for every narration cue")
			var activity: Dictionary = {"phase":"lesson"}
			check(Visuals.prepare_presentation(activity,compiled,100.),"Production presentation controller prepares the actual scene")
			match str(fixture.name):
				"electron_microscopic_drift":_microscopic(activity,fixture)
				"electron_external_path":_external(activity,fixture)
				"electron_ac_drift":_ac(activity,fixture)
				"transformer_loaded_process":_transformer(activity,fixture)
				_:check(false,"Unverified fixture was added")
		reports.append({"name":fixture.name,"acceptance_cases":fixture.acceptance_cases,"production_compile_ok":compiled.get("ok",false),"quality":quality,"checks":checks-start_checks,"failures":failures.slice(start_failures),"observations":observations.get(fixture.name,{}),"observables":fixture.observables,"concept_ids":fixture.item.concept_ids})
	var destination: String = OS.get_environment("LABVOLT_ACCEPTANCE_ELECTRON_REPORT")
	if not destination.is_empty():
		DirAccess.make_dir_recursive_absolute(destination.get_base_dir())
		var file := FileAccess.open(destination,FileAccess.WRITE)
		check(file!=null,"Numerical acceptance evidence report can be written")
		if file!=null:file.store_string(JSON.stringify({"scope":"Additional test-authored A/C/D/F compositions through production compiler, cue controller and playback; no live AI, actual audio or native raster claim","cases":reports,"checks":checks,"failures":failures},"\t"));file.close()
	print("ACCEPTANCE_ELECTRON_SEQUENCES ","PASS" if failures.is_empty() else "FAIL"," (",checks," checks, ",reports.size()," test-authored compositions)")
	quit(0 if failures.is_empty() else 1)

func _microscopic(activity: Dictionary, fixture: Dictionary) -> void:
	var player: RefCounted = _player(activity)
	_beat(activity,fixture,0)
	var ions: Array = []
	for index in 6:ions.append(_origin(player,"ion_"+str(index)))
	var initial_electron: Vector2 = _origin(player,"electron_0")
	near(_electron_mean(player).x,480.,"Paired thermal motion has zero initial mean displacement")
	near(_electron_mean(player).y,278.,"Paired thermal motion has zero initial transverse displacement")
	player.advance(1.)
	check(_origin(player,"electron_0").distance_to(initial_electron)>1.,"A mobile electron actually moves before a field is applied")
	near(_electron_mean(player).x,480.,"Thermal movement alone creates no directed ensemble displacement in this construction")
	near(player.property(player.objects.field,"alpha"),0.,"Electric-field arrow is initially hidden")
	_beat(activity,fixture,1)
	near(float(player.scene.parameters.bias[0]),2.,"Applied-voltage narration cue sets two volts")
	near(_electron_mean(player).x,480.,"Voltage change is continuous at the cue instant")
	check(player.property(player.objects.field,"width")<0. and player.property(player.objects.drift,"width")>0.,"Electron drift and electric field have opposite directions")
	player.advance(1.)
	near(_electron_mean(player).x,485.,"One second of bias produces the intended small directed drift")
	near(_electron_mean(player).y,278.,"Bias does not add unintended transverse drift")
	_beat(activity,fixture,2)
	near(_electron_mean(player).x,490.,"Directed drift persists while thermal motion continues")
	near(player.camera_transform().get_scale().x,1.2,"Microscopic camera is still enlarged at transition start")
	player.seek(5.)
	near(player.camera_transform().get_scale().x,1.1,"Camera zoom interpolates through a genuine intermediate pose")
	near(float(player.object_pose(player.objects.metal).alpha),.5,"Microscopic geometry fades through the zoom transition")
	near(float(player.object_pose(player.objects.macro_cell).alpha),.5,"Circuit geometry appears during the same zoom transition")
	_beat(activity,fixture,3)
	near(player.camera_transform().get_scale().x,1.,"Circuit camera reaches its final scale")
	near(float(player.object_pose(player.objects.metal).alpha),0.,"Old microscopic view is retired")
	near(float(player.object_pose(player.objects.macro_cell).alpha),1.,"Circuit source is fully revealed")
	var invariant: bool = true
	for at: float in [0.,1.,2.,3.,4.,5.,6.,7.]:
		player.seek(at)
		for index in 6:invariant=invariant and _origin(player,"ion_"+str(index)).is_equal_approx(ions[index])
	check(invariant,"Every positive-ion world position stays fixed throughout thermal/drift/zoom phases")
	player.seek(3.)
	var before: Vector2 = _origin(player,"electron_0")
	check(player.command({"op":"pause"}),"Microscopic playback pauses")
	player.advance(1.)
	check(_origin(player,"electron_0").is_equal_approx(before),"Paused thermal and drift positions stay fixed")
	_snapshot_roundtrip(player)
	observations[fixture.name]={"ion_count":6,"electron_count":6,"mean_x_before_bias":480,"mean_x_at_3s":485,"mean_x_at_4s":490,"camera_scales":[1.2,1.1,1.0],"thermal_model":"bounded deterministic opposite pairs, not a microscopic statistical simulation"}

func _external(activity: Dictionary, fixture: Dictionary) -> void:
	var player: RefCounted = _player(activity)
	_beat(activity,fixture,0)
	var geometry: Dictionary = player.compiled.paths.electrons
	check(geometry.points[0].is_equal_approx(Vector2(540,385)) and geometry.points[-1].is_equal_approx(Vector2(420,385)),"Electron path starts at battery negative terminal and ends at positive terminal")
	check(not geometry.closed,"No hidden closing edge carries electrons through the source interior")
	var excluded_source: bool = true
	var visits_resistor: bool = false
	for index in 501:
		var point: Vector2 = Motion.path_sample(geometry,float(index)/500.).position
		if point.x>420.001 and point.x<539.999 and point.y>355. and point.y<415.:excluded_source=false
		if point.x>430. and point.x<510. and point.y>164. and point.y<186.:visits_resistor=true
	check(excluded_source,"No sampled part of the external path crosses the source/electrolyte interior")
	check(visits_resistor,"The complete particle route includes the actual resistor zigzag")
	near(player.property(player.objects.conventional,"alpha"),0.,"Conventional-current arrow is absent before its own explanation")
	var previous: Array = player.particle_samples(player.objects.electrons)
	var all_visible: bool = true
	var continuous: bool = true
	var proper_exchange: bool = true
	var exchange_count: int = 0
	var in_load: bool = false
	var step_distance: float = float(geometry.length)*.125/60.
	for frame in range(1,481):
		player.seek(float(frame)/60.)
		var current: Array = player.particle_samples(player.objects.electrons)
		all_visible=all_visible and current.size()==12
		for index in current.size():
			var point: Vector2 = current[index].position
			all_visible=all_visible and bool(current[index].visible)
			if point.x>=390. and point.x<=550. and point.y>=164. and point.y<=186.:in_load=true
			if int(current[index].generation)==int(previous[index].generation):
				continuous=continuous and point.distance_to(previous[index].position)<=step_distance+.001
			else:
				exchange_count+=1
				proper_exchange=proper_exchange and int(current[index].generation)==int(previous[index].generation)+1 and (previous[index].position as Vector2).distance_to(geometry.points[-1])<=step_distance+.001 and point.distance_to(geometry.points[0])<=step_distance+.001
		previous=current
	check(all_visible,"All twelve external carrier slots stay present on every one of 480 sampled frames")
	check(in_load,"Displayed carriers actually traverse the resistor rather than vanish at it")
	check(continuous,"A carrier generation moves continuously by path arclength through bends and components")
	check(proper_exchange and exchange_count==12,"Generation changes occur only at the two terminal exchanges, once per displayed slot per path transit")
	_beat(activity,fixture,1)
	near(player.property(player.objects.conventional,"alpha"),0.,"Second narration cue still withholds conventional current")
	_beat(activity,fixture,2)
	near(player.property(player.objects.conventional,"alpha"),1.,"Conventional current appears exactly at its designated narration cue")
	check(player.property(player.objects.conventional,"width")>0. and player.property(player.objects.electron_arrow,"width")<0.,"Opposite top-wire arrows match the authored source polarity")
	player.seek(8.)
	var before: Array = player.particle_samples(player.objects.electrons)
	_beat(activity,fixture,3)
	check(player.particle_samples(player.objects.electrons)==before,"Opening switch does not jump or delete any displayed charge")
	near(player.property(player.objects.switch,"closed_state"),0.,"The conducting switch blade is visibly opened")
	near(player.property(player.objects.electron_arrow,"width"),0.,"Electron drift arrow reaches zero when the switch opens")
	near(player.property(player.objects.conventional,"width"),0.,"Conventional current arrow also reaches zero after opening")
	check(not player.visible_at_time(player.objects.closed_note) and player.visible_at_time(player.objects.open_note),"Shared caption boundary shows exactly the open-switch explanation")
	var no_charge_in_gap: bool = true
	for sample: Dictionary in before:
		var point: Vector2 = sample.position
		if absf(point.y-385.)<.001 and point.x>248.8 and point.x<311.2:no_charge_in_gap=false
	check(no_charge_in_gap,"The opened contact gap has no misleading suspended electron marker")
	player.advance(1.5)
	check(player.particle_samples(player.objects.electrons)==before,"Switch opening freezes existing carriers while the lesson clock continues")
	check(player.motion_history.electrons.size()==2,"Stop is recorded as one bounded rate segment preserving prior motion")
	_snapshot_roundtrip(player,"electrons")
	observations[fixture.name]={"carrier_slots":12,"sampled_frames":480,"terminal_exchanges":exchange_count,"source_interior_samples":501,"conventional_current_reveal_seconds":4,"switch_stop_seconds":8,"path_length_pixels":geometry.length,"motion_segments":player.motion_history.electrons.size()}

func _ac(activity: Dictionary, fixture: Dictionary) -> void:
	var player: RefCounted = _player(activity)
	_beat(activity,fixture,0)
	var initial: Array = _positions(player,"ac_electrons")
	var bounded: bool = true
	var max_offset: float = 0.
	for frame in 241:
		player.seek(float(frame)/60.)
		var segment: Dictionary = player.motion_history.ac_electrons[0]
		var offset: float = Motion.coordinate(segment,player.clock,"oscillate")-.05
		max_offset=maxf(max_offset,absf(offset))
		for sample: Dictionary in player.particle_samples(player.objects.ac_electrons):
			bounded=bounded and bool(sample.visible) and int(sample.generation)==0
	check(bounded,"AC carriers remain on the open external conductor without wrapping or source exchange")
	near(max_offset,.045,"Drift displacement stays within its stated local amplitude")
	check(_same_positions(initial,_positions(player,"ac_electrons")),"Every carrier returns to its own initial position after a full cycle")
	for index in range(1,5):
		_beat(activity,fixture,index)
		var voltage: float = float(player.measurements.ac_voltage)
		near(voltage,12.*cos(TAU*float(index)/4.),"Source polarity follows the same phase as resistive current")
		near(player.property(player.objects.ac_current_arrow,"width"),-player.property(player.objects.ac_drift_arrow,"width"),"Current and electron-drift arrows stay opposite at every cue")
		near(player.sample("displacement_wave",TAU*float(index)/4.),sin(TAU*float(index)/4.),"Waveform matches actual normalized displacement")
		if index%2==1:
			near(player.property(player.objects.ac_drift_arrow,"width"),0.,"Drift velocity is zero at displacement extrema")
		else:
			check(signf(player.property(player.objects.ac_drift_arrow,"width"))==(-1. if index==4 else 1.),"Electron drift velocity reverses each half-cycle")
	near(float(player.measurements.ac_net),0.,"Opposite crossing directions cancel over the full AC cycle")
	near(float(player.measurements.ac_total),2.,"A real detector still records the forward and backward crossing events")
	player.seek(3.25);var at_325: Array = _positions(player,"ac_electrons")
	player.seek(.75);player.seek(3.25)
	check(_same_positions(at_325,_positions(player,"ac_electrons")),"Seeking AC backwards and forwards preserves deterministic positions")
	_snapshot_roundtrip(player,"ac_electrons")
	observations[fixture.name]={"period_seconds":4,"carrier_count":10,"phase_samples":241,"max_normalized_displacement":max_offset,"net_crossings_per_cycle":0,"total_crossings_per_cycle":2,"carrier_generation_changes":0}

func _transformer(activity: Dictionary, fixture: Dictionary) -> void:
	var player: RefCounted = _player(activity)
	_beat(activity,fixture,0)
	near(player.property(player.objects.transformer,"turns"),12.,"Primary winding has twelve visible turns")
	near(player.property(player.objects.transformer,"secondary_turns"),6.,"Initial secondary winding has six turns")
	near(float(player.measurements.vs_rms),6.,"Step-down secondary RMS voltage is six volts")
	near(float(player.measurements.p_avg),3.,"Step-down ideal input and load average powers are three watts")
	check(player.property(player.objects.primary_current,"height")>0. and player.property(player.objects.secondary_current,"height")>0.,"At positive voltage primary arrow enters its dot and delivered secondary current leaves its dot")
	var balanced: bool = true
	var derivatives: bool = true
	for frame in 81:
		var at: float = float(frame)/20.
		player.seek(at)
		var state: Dictionary = player.measurements
		balanced=balanced and absf(float(state.vs)-.5*float(state.vp))<.00001 and absf(float(state.ip)-.5*float(state.isec))<.00001 and absf(float(state.vp)*float(state.ip)-float(state.vs)*float(state.isec))<.00001
		var delta: float = .0001
		var derivative: float = (sin(TAU*(at+delta)/4.)-sin(TAU*(at-delta)/4.))/(2.*delta)
		derivatives=derivatives and absf(float(state.vp)/(12.*sqrt(2.))-derivative/(TAU/4.))<.000001
	check(balanced,"Terminal voltage ratio, load-current ratio and instantaneous delivered power balance hold across 81 phases")
	check(derivatives,"Declared terminal voltage is proportional to the changing core flux, with the stated reference sign")
	_beat(activity,fixture,1)
	near(player.property(player.objects.core_flux,"width"),60.,"Core flux is maximal at quarter cycle")
	near(float(player.measurements.vp),0.,"Zero flux derivative gives zero primary terminal voltage at its extreme")
	near(float(player.measurements.isec),0.,"Resistive load current is zero at the same phase")
	_beat(activity,fixture,2)
	check(player.property(player.objects.primary_current,"height")<0. and player.property(player.objects.secondary_current,"height")<0.,"Both current arrows visibly reverse in the negative half-cycle")
	check(float(player.measurements.vp)<0. and float(player.measurements.vs)<0. and float(player.measurements.ip)<0. and float(player.measurements.isec)<0.,"Dot-referenced terminal and load-current values reverse consistently")
	_beat(activity,fixture,3)
	near(player.property(player.objects.transformer,"secondary_turns"),24.,"Step-up comparison visibly changes the secondary winding count")
	near(float(player.measurements.vs_rms),24.,"Step-up secondary RMS voltage follows the turns ratio")
	near(float(player.measurements.p_avg),48.,"Step-up ideal input/load average power is forty-eight watts")
	near(float(player.measurements.isec)/sqrt(2.),2.,"At positive crest the secondary current implies two amperes RMS")
	near(float(player.measurements.ip)/sqrt(2.),4.,"At positive crest the primary current implies four amperes RMS")
	near(float(player.measurements.vp)*float(player.measurements.ip),float(player.measurements.vs)*float(player.measurements.isec),"Step-up instantaneous input and load powers are equal")
	near(12.*float(player.measurements.ip)-float(player.measurements.ns)*float(player.measurements.isec),0.,"Primary-entering and secondary-leaving currents create opposing balanced load ampere-turns")
	_beat(activity,fixture,4)
	near(float(player.measurements.p_avg),48.,"Negative half-cycle preserves positive average delivered power")
	check(float(player.measurements.vp)*float(player.measurements.ip)>0.,"The negative voltage/current half-cycle still delivers positive instantaneous resistive power")
	var primary_points: Array = player.objects.primary_top.points+player.objects.primary_bottom.points
	var secondary_points: Array = player.objects.secondary_top.points+player.objects.secondary_bottom.points
	var separate: bool = true
	for a: Array in primary_points:
		for b: Array in secondary_points:separate=separate and Vector2(a[0],a[1]).distance_to(Vector2(b[0],b[1]))>1.
	check(separate,"Primary and secondary external terminal paths have no shared electrical node")
	_snapshot_roundtrip(player)
	observations[fixture.name]={"primary_turns":12,"secondary_turns_before_after":[6,24],"secondary_rms_voltage_before_after":[6,24],"load_ohms":12,"secondary_rms_current_before_after":[.5,2],"primary_rms_current_before_after":[.25,4],"average_power_before_after_watts":[3,48],"phase_samples":81,"references":"Terminal voltages dot-to-undotted; primary current into dot and delivered secondary current out of dot","assumptions":"Ideal lossless coupling, no magnetizing current, steady resistive load"}
