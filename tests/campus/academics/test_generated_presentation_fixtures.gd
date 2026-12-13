extends SceneTree
## Production compilation and mathematical probes for test-authored scenes.
## These fixtures verify the toolchain; they are not live AI generation tests.
const Fixtures = preload("res://tests/campus/academics/generated_presentation_fixtures.gd")
const Slides = preload("res://scripts/campus/academics/educational_slide.gd")
const Playback = preload("res://scripts/procedural_animation/playback.gd")
const Document = preload("res://scripts/procedural_animation/document.gd")
const Audit = preload("res://scripts/campus/academics/presentation_coverage_audit.gd")
const Provider = preload("res://scripts/campus_course_provider.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:failures.append(message);printerr(message)

func near(actual: float, expected: float, message: String) -> void:
	check(is_finite(actual) and absf(actual-expected) < 0.00001, message + ": got " + str(actual) + ", expected " + str(expected))

func run() -> void:
	var reports: Array = []
	var session_evidence: Array = []
	for fixture in Fixtures.all():
		var immutable := JSON.stringify(fixture)
		var compiled := Slides.build(fixture.stage, fixture.item)
		check(compiled.get("ok", false), str(fixture.name) + " actual presentation pipeline failed: " + str(compiled.get("errors", [])) + " " + str(compiled.get("educational_validation", {})))
		check(JSON.stringify(fixture) == immutable, str(fixture.name) + " compilation mutated its source fixture")
		check(not compiled.get("reference_fixture", false), "Production pipeline silently returned a legacy fixture fallback")
		if compiled.get("ok", false):
			check(compiled.get("prepared_direct", false), "Prepared fixture lost direct-rendering mode")
			check(compiled.beats.size() == fixture.presentation.beats.size(), "Compilation dropped planned narration cues")
			check(compiled.beats.all(func(beat):return beat.get("teacher_action", {}).get("op", "") != "write"), "A prepared scene was converted to handwriting")
		var scene: Dictionary = fixture.presentation.elements[0].scene
		var quality := Document.quality_report(scene)
		check(quality.ok, str(fixture.name) + " scene quality failed: " + str(quality.issues))
		var player := Playback.new()
		if not player.load_scene(scene):check(false,"Fixture scene failed engine compilation: " + fixture.name);continue
		probe(fixture.name,player)
		var frames: Array = []
		for at in fixture.capture_times:
			player.seek(float(at))
			frames.append({"time":at,"measurements":player.measurements.duplicate(true)})
		reports.append({"name":fixture.name,"course":fixture.course,"week":fixture.week,"concept_ids":fixture.item.concept_ids,"evidence_kind":"fixture","production_compile_ok":compiled.get("ok",false),"quality":quality,"samples":frames})
		session_evidence.append({"session_id":"fixture_"+str(fixture.name),"course":fixture.course,"week":fixture.week,"evidence_kind":"fixture","minisegments":[{"concept_ids":fixture.item.concept_ids,"presentation":fixture.presentation,"validation":compiled.get("educational_validation",{})}]})
	var coverage := Audit.audit_sessions(Audit.inventory(Provider.new()),session_evidence,Document.supported_capabilities()+["narration_cues"])
	check(coverage.summary.failed == 0 and coverage.summary.fixture_only == 9,"Representative fixture coverage accounting is wrong: "+str(coverage.summary))
	var output := OS.get_environment("LABVOLT_GENERATED_FIXTURE_REPORT")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output.get_base_dir())
		var file := FileAccess.open(output,FileAccess.WRITE)
		if file == null:check(false,"Cannot write fixture verification report")
		else:file.store_string(JSON.stringify({"scope":"Test-authored scenes through production compiler and numerical probes; not live AI/audio evidence","cases":reports,"coverage":coverage,"checks":checks,"failures":failures},"\t"));file.close()
	print("GENERATED_PRESENTATION_FIXTURES ","PASS" if failures.is_empty() else "FAIL"," (",checks," checks, ",reports.size()," test-authored compositions)")
	quit(0 if failures.is_empty() else 1)

func probe(name: String, player: RefCounted) -> void:
	match name:
		"current_measurement":
			player.seek(0);near(float(player.measurements.charge_delta),0,"Current counter starts empty")
			player.seek(4);near(float(player.measurements.charge_delta),4,"Actual crossings give four coulombs")
			near(float(player.measurements.elapsed_delta),4,"Stopwatch measured interval")
			near(float(player.measurements.current_delta),1,"Current comes from counted charge/time")
			var checkpoint: Dictionary=player.snapshot()
			var restored:=Playback.new();check(restored.restore_checkpoint(checkpoint),"Counter snapshot restores")
			near(float(restored.measurements.charge_delta),4,"Snapshot does not recount crossings")
			var stepped:=Playback.new();check(stepped.load_scene(player.scene),"Load frame-rate comparison")
			for index in 240:stepped.advance(1.0/60.0)
			near(float(stepped.measurements.charge_delta),4,"Crossing count is frame-rate independent")
			player.seek(5);near(float(player.measurements.charge_delta),4,"Stopped measurement excludes later packets")
		"transformer_ratio":
			near(player.sample("voltage_secondary",PI/2),0.5,"Step-down voltage/turn ratio")
			player.seek(1);near(player.property(player.objects.flux_heading,"width"),0,"Flux crosses zero at induced-voltage peak")
			check(player.command({"op":"parameter","id":"turn_ratio","value":2}),"Step-up parameter accepted")
			near(player.sample("voltage_secondary",PI/2),2,"Step-up voltage/turn ratio")
			near(player.property(player.objects.coupler_amber,"secondary_turns"),12,"Visible winding count follows turns ratio")
			near(player.property(player.objects.output_voltage,"value"),24,"Displayed secondary RMS follows ideal ratio")
		"capacitor_charging":
			player.seek(1)
			near(float(player.measurements.voltage_c),5*(1-exp(-1)),"Capacitor measured state uses RC equation")
			near(player.sample("charging_curve",1),float(player.measurements.voltage_c),"Capacitor graph agrees with displayed state")
			near(player.property(player.objects.current_meter,"value"),5*exp(-1),"Charging current in mA follows the same RC state")
		"inductor_current":
			player.seek(1)
			near(float(player.measurements.current_l),0.5*(1-exp(-1)),"Inductor current follows RL equation")
			near(player.sample("rising_current",1),float(player.measurements.current_l),"Inductor graph and displayed current agree")
			near(player.property(player.objects.voltage_number,"value"),5*exp(-1),"Inductor voltage obeys V-Ldi/dt relationship")
		"balanced_three_phase":
			for index in 25:
				var phase:=TAU*index/24.0
				near(player.sample("phase_trace_0",phase)+player.sample("phase_trace_1",phase)+player.sample("phase_trace_2",phase),0,"Balanced instantaneous sum")
		"dc_branch_conservation":
			near(player.property(player.objects.branch_upper_current,"value"),12.0/6.0,"Upper branch obeys Ohm's law")
			near(player.property(player.objects.branch_lower_current,"value"),12.0/12.0,"Lower branch obeys Ohm's law")
			near(player.property(player.objects.branch_upper_current,"value")+player.property(player.objects.branch_lower_current,"value"),3,"Branch current sum conserves charge")
			player.seek(2)
			check(player.command({"op":"parameter","id":"closed","value":0}),"Open switch parameter accepted")
			near(player.property(player.objects.branch_upper_current,"value"),0,"Open switch stops upper branch")
			near(player.property(player.objects.branch_lower_current,"value"),0,"Open switch stops lower branch")
			var before: Array=player.particle_samples(player.objects.upper_carriers)
			player.seek(3)
			var after: Array=player.particle_samples(player.objects.upper_carriers)
			check(before==after,"Opening switch leaves charge in place instead of removing it")
		"math147_equation_balance":
			near(float(player.objects.unknown_one.width)+float(player.objects.unknown_two.width)+float(player.objects.left_three.width),float(player.objects.eight_units.width)+float(player.objects.right_three.width),"Bar lengths show equality before subtraction")
			near(float(player.objects.unknown_one.width)+float(player.objects.unknown_two.width),float(player.objects.eight_units.width),"Subtracting the same three units preserves equal lengths")
			player.seek(4.1);check(player.visible_at_time(player.objects.step_three) and not player.visible_at_time(player.objects.step_one),"Equation steps replace old working")
		"math255_complex_rotation":
			player.seek(0)
			near(player.property(player.objects.complex_vector,"width"),99,"Initial real component")
			near(player.property(player.objects.complex_vector,"height"),-132,"Initial imaginary component uses upward positive")
			player.seek(4.5)
			near(player.property(player.objects.complex_vector,"width"),-132,"Multiplication by j rotates real component")
			near(player.property(player.objects.complex_vector,"height"),-99,"Multiplication by j rotates imaginary component")
			near(Vector2(player.property(player.objects.complex_vector,"width"),player.property(player.objects.complex_vector,"height")).length(),165,"Complex rotation preserves magnitude")
		"digital_and_truth_table":
			var combinations: Array=[[0,0,0],[0,1,0],[1,0,0],[1,1,1]]
			for index in 4:
				player.seek(index+0.25)
				for column in 3:
					var key:=str(["logic_a","logic_b","logic_q"][column])
					near(float(player.measurements[key]),float(combinations[index][column]),"Digital model, output and truth table agree")
