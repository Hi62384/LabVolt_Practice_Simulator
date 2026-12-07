extends SceneTree
const Document=preload("res://scripts/procedural_animation/document.gd")
const Formula=preload("res://scripts/procedural_animation/formula.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Motion=preload("res://scripts/procedural_animation/motion_math.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("run")
func check(value: bool,label: String) -> void:
	checks+=1
	if not value:failures.append(label);push_error(label)

func recorded(name: String,request: int=3) -> Dictionary:
	var fixture: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/recorded_failures/"+name+".json"))
	for item: Dictionary in fixture.requests:
		if int(item.index)==request:
			var response: Dictionary=JSON.parse_string(fixture.payloads[item.response_text_ref])
			return response.minisegments[0].slide.elements[0].scene
	return {}

func run() -> void:
	var names:=PackedStringArray(["t","u","pi","tau","sim_t"])
	check(Formula.diagnose("atan2(sin(t),cos(t))",names).ok,"Allowlisted nested functions compile")
	for item in [{"expression":"unknown+1","code":"unknown_variable"},{"expression":"load(1)","code":"unsupported_function"},{"expression":"t.foo","code":"invalid_syntax"},{"expression":"sin(t","code":"invalid_syntax"}]:
		check(Formula.diagnose(item.expression,names).get("code")==item.code,"Precise formula diagnosis: "+item.code)
	check(Formula.diagnose("1+".repeat(160)+"1",names).get("code")=="expression_complexity","Large flat expression bounded by token budget")
	check(Formula.diagnose("(".repeat(20)+"1"+")".repeat(20),names).get("code")=="expression_complexity","Deep expression bounded")
	check(not Formula.evaluate(Formula.compile("1/0",names),[0.,0.,PI,TAU,0.]).ok,"Division by zero cannot become verified zero")
	check(Formula.evaluate(Formula.compile("1.0/(t-2)",names),[2.,0.,PI,TAU,2.]).get("code")=="division_by_zero","Floating zero denominator distinguished from other nonfinite results")
	check(Formula.evaluate(Formula.compile("sqrt(-1)",names),[0.,0.,PI,TAU,0.]).get("code")=="non_finite_result","Domain failure distinguished from zero division")
	check(Formula.evaluate(Formula.compile("1000001",names),[0.,0.,PI,TAU,0.]).get("code")=="out_of_range","Overflow beyond supported physical magnitude is explicit")
	for example: Dictionary in Document.curve_examples():
		var scene: Dictionary={"version":2,"title":"Advertised curve example","duration":4,"objects":[example]}
		var compiled:=Document.compile(scene)
		check(compiled.ok,"Advertised "+str(example.id)+" compiles: "+str(compiled.get("error","")))
		if compiled.ok:
			check((compiled.paths[example.id].points[0] as Vector2).is_equal_approx(Vector2.ZERO),"Curve begins at advertised start")
			var last: Array=example.get("curve",example.get("points",[]))[-1]
			check((compiled.paths[example.id].points[-1] as Vector2).is_equal_approx(Vector2(last[0],last[1])),"Curve reaches advertised end")
	var alias: Dictionary={"version":2,"title":"Alias","duration":4,"objects":[{"id":"p","type":"path","curve_mode":"spline","points":[[0,0],[40,50],[80,0]]}]}
	var normalized:=Document.normalize_authoring_scene(alias)
	check(normalized.ok and normalized.repairs.size()==1 and normalized.scene.objects[0].has("curve"),"Spline points normalize deterministically")
	check(alias.objects[0].has("points"),"Normalization retains original rejected evidence unchanged")
	alias.objects[0].curve=[[0,0],[20,0],[50,0]]
	var conflict:=Document.compile(alias)
	check(not conflict.ok and conflict.issues[0].code=="conflicting_geometry" and conflict.issues[0].object_id=="p","Conflicting curve representations identify object and field")
	var model: Dictionary={"version":2,"title":"Shared RLC model","duration":4,"parameters":{"f":[1.,.25,4.],"r":[2.,1.,4.],"l":[1.,.1,2.],"c":[.25,.05,1.],"voltage":[10.,1.,20.]},"derived":{"current":{"expression":"voltage/z","unit":"A","min":0.},"z":{"expression":"sqrt(r*r+pow(xl-xc,2))","unit":"ohm","min":0.},"xc":{"expression":"1/(omega*c)","unit":"ohm"},"xl":{"expression":"omega*l","unit":"ohm"},"omega":{"expression":"tau*f","unit":"rad/s"}},"objects":[{"id":"reading","type":"value","x":300,"y":200,"width":250,"unit":"A","bindings":{"value":"current"}},{"id":"direction","type":"arrow","x":100,"y":300,"height":0,"bindings":{"width":"current*20"}}]}
	var compiled:=Document.compile(model)
	check(compiled.ok,"Derived calculations sort dependencies regardless of authored order")
	var player:=Player.new()
	check(player.load_scene(model),"Shared physical model loads")
	for frequency in [.25,.5,1.,2.,4.]:
		player.set_live_parameters({"f":frequency})
		var omega:=TAU*float(frequency)
		var expected:=10./sqrt(4.+pow(omega-4./omega,2))
		check(is_equal_approx(player.property(player.objects.reading,"value"),expected),"Independent RLC magnitude matches at f="+str(frequency))
	check(Document.numerical_report(model).ok,"Derived model passes parameter extremes")
	var broken:=model.duplicate(true)
	broken.derived.omega.expression="current"
	check(Document.compile(broken).get("issues",[{}])[0].get("code")=="circular_reference","Indirect shared model cycle rejected")
	broken=model.duplicate(true);broken.derived.omega.expression="missing_frequency"
	check(Document.compile(broken).get("issues",[{}])[0].get("code")=="unknown_variable","Undefined model dependency identified")
	broken=model.duplicate(true);broken.derived.omega.expression="1/(t-2)"
	var numeric:=Document.numerical_report(broken)
	check(not numeric.ok and not numeric.issues.is_empty(),"Numerical singularity is rejected before educational approval")
	broken=model.duplicate(true);broken.derived.current.max=.01
	check(not Document.numerical_report(broken).ok,"Declared physical range enforced without clamping")
	# Reproduce both live RC schema failures and verify the actual numerical
	# result, not simply successful compilation after a rename.
	var rc: Dictionary={"version":2,"title":"RC charging","duration":5.,"parameters":{"supply":[12,12,12],"resistance":[1000,1000,1000],"capacitance":[.001,.001,.001]},"derived":{"tau":{"expression":"resistance*capacitance","unit":"s","meaning":"charging time constant"},"v_cap":{"expression":"supply*(1-exp(-sim_t/tau))"},"i_charge":{"expression":"supply/resistance*exp(-sim_t/tau)"}},"objects":[{"id":"voltage_graph","type":"graph","x":20,"y":90,"width":440,"height":360,"function":"supply*(1-exp(-u/tau))","x_min":0,"x_max":5,"y_min":0,"y_max":12,"x_label":"time (s)","y_label":"Voltage (V)","bindings":{"cursor":"sim_t"}},{"id":"current_graph","type":"graph","x":500,"y":90,"width":440,"height":360,"function":"supply/resistance*exp(-u/tau)","x_min":0,"x_max":5,"y_min":0,"y_max":.012,"x_label":"time (s)","y_label":"Current (A)","cursor":"sim_t"}]}
	var rc_normal:=Document.normalize_authoring_scene(rc)
	check(rc_normal.ok and rc_normal.scene.derived.has("model_tau") and not rc_normal.scene.derived.has("tau"),"Seconds-valued reserved name is normalized atomically")
	check(rc_normal.repairs.size()==4 and Document.normalize_authoring_scene(rc_normal.scene).repairs.is_empty(),"Two missing markers, cursor alias and model alias are repaired together and idempotently")
	check(Document.model_symbol_references(rc_normal.scene,"tau").is_empty() and rc_normal.scene.objects[0].bindings.cursor=="sim_t" and rc_normal.scene.objects[1].bindings.cursor=="sim_t","No stale built-in constant references or frozen cursor")
	check(rc.derived.has("tau") and not rc.objects[0].has("marker"),"Recorded source is not mutated")
	var rc_loaded:=player.load_scene(rc)
	check(rc_loaded,"Repaired original RC formulas load in actual player")
	if rc_loaded:
		for at in [0.,.25,1.,2.,4.9]:
			player.seek(at,at)
			var voltage:=12.*(1.-exp(-float(at)))
			var current:=.012*exp(-float(at))
			check(is_equal_approx(player.derived_values.v_cap,voltage) and is_equal_approx(player.derived_values.i_charge,current),"Independent RC solution at "+str(at))
			check(player.graph_cursor(player.objects.voltage_graph).is_equal_approx(Vector2(at,voltage)) and player.graph_cursor(player.objects.current_graph).is_equal_approx(Vector2(at,current)),"Both graph cursors match circuit model at "+str(at))
	var ambiguous:=rc.duplicate(true)
	ambiguous.derived.angle={"expression":"tau*sim_t"}
	check(not Document.compile(ambiguous).get("ok",false),"Mixed angular/time-constant usage cannot be silently guessed")
	var malformed_unit:=rc.duplicate(true)
	malformed_unit.derived.tau.unit=5
	check(not Document.compile(malformed_unit).get("ok",false),"Malformed model units are rejected without incompatible Variant comparisons")
	var nonconflict:=rc.duplicate(true)
	nonconflict.derived.erase("tau")
	nonconflict.derived.erase("v_cap");nonconflict.derived.erase("i_charge")
	nonconflict.objects[0].function="sin(tau*u)"
	nonconflict.objects[1].function="sin(tau*u)"
	check(Document.normalize_authoring_scene(nonconflict).scene.objects[0].function=="sin(tau*u)","Legitimate built-in tau is preserved")
	var occupied_name:=rc.duplicate(true)
	occupied_name.derived.model_tau={"expression":"2"}
	check(Document.normalize_authoring_scene(occupied_name).scene.derived.has("model_tau_1"),"Existing name does not get overwritten")
	var clocks: Dictionary={"version":2,"title":"Independent continuous motion","duration":4,"simulation":{"clock":"presentation","rate":2.,"period":4.},"objects":[{"id":"rotor","type":"circle","x":300,"y":200,"bindings":{"rotation":"90*sim_t"}},{"id":"reveal","type":"line","x":100,"y":300,"bindings":{"width":"t*10"}}]}
	check(player.load_scene(clocks),"Presentation-clock model loads")
	player.seek(1.,5.25)
	check(is_equal_approx(player.property(player.objects.rotor,"rotation"),225.) and is_equal_approx(player.property(player.objects.reveal,"width"),10.),"Simulation runs while authored reveal time holds")
	var snapshot:=player.snapshot()
	var restored:=Player.new()
	check(restored.restore_checkpoint(snapshot) and restored.presentation_clock==5.25 and restored.simulation_time==2.5,"Snapshot restores all clocks exactly")
	check(player.command({"op":"update","id":"rotor","set":{"color":"ff8184"}}) and player.presentation_clock==5.25 and player.simulation_time==2.5,"Appearance edit preserves independent presentation time")
	clocks.cues=[{"id":"inspect","at":2.,"label":"Inspect","pause":true}]
	check(player.load_scene(clocks),"Independent clock with inspection cue loads")
	player.seek(1.,5.25);player.advance(2.)
	check(player.clock==2. and player.presentation_clock==6.25 and not player.playing,"Inspection cue advances neutral clock only to the actual stop")
	var path:=Motion.compile_path([[0,0],[10,0],[100,0]],false)
	check((Motion.path_sample(path,.5,false,"parameter").position as Vector2).is_equal_approx(Vector2(10,0)),"Parameter progress visits middle vertex")
	check((Motion.path_sample(path,.5,false,"distance").position as Vector2).is_equal_approx(Vector2(50,0)),"Distance progress travels half the length")
	check(is_equal_approx(Motion.distance_progress(path,.5,"parameter"),.1),"Trace conversion and follower use same geometry")
	var trajectory: Dictionary={"version":2,"title":"One shared rolling trajectory","duration":4,"parameters":{"radius":[40.,20.,60.]},"objects":[{"id":"trail","type":"path","x":120,"y":400,"trajectory":{"x":"radius*(u-sin(u))","y":"-radius*(1-cos(u))","from":0.,"to":TAU,"samples":96},"progress_mode":"parameter","bindings":{"progress":"t/4"}},{"id":"dot","type":"circle","radius":5,"follow":{"path":"trail","progress":"t/4","mode":"parameter"}}],"relations":[{"id":"shared_x","target":{"object":"dot","channel":"world_x"},"source":{"object":"trail","channel":"path_x"}},{"id":"shared_y","target":{"object":"dot","channel":"world_y"},"source":{"object":"trail","channel":"path_y"}}]}
	check(player.load_scene(trajectory),"Shared parameterized trajectory compiles")
	for index in 41:
		player.seek(float(index)/10.)
		var dot:=Vector2(player.sample_quantity({"object":"dot","channel":"world_x"}),player.sample_quantity({"object":"dot","channel":"world_y"}))
		var end:=Vector2(player.sample_quantity({"object":"trail","channel":"path_x"}),player.sample_quantity({"object":"trail","channel":"path_y"}))
		check(dot.distance_to(end)<.001,"Trajectory marker stays attached to the rendered trail")
	check(Document.quality_report(trajectory).ok,"Independent displayed trajectory consistency passes review")
	player.set_live_parameters({"radius":60.});player.seek(4.)
	check(absf(player.sample_quantity({"object":"trail","channel":"path_x"})-(120.+60.*TAU))<.001,"Parameter change updates shared geometry and follower together")
	trajectory.transitions=[{"at":2.,"kind":"reset_replay","label":"Replay"}]
	check(player.load_scene(trajectory),"Explicit reset metadata loads")
	player.seek(2.)
	check(is_nan(player.sample_quantity({"object":"dot","channel":"velocity_x"})),"Replay transition excluded from physical velocity evidence")
	var surface: Dictionary={"version":2,"title":"Invalid numerical surface","duration":2,"objects":[{"id":"surface","type":"spatial","x":100,"y":100,"width":600,"height":350,"spatial":{"camera":{"position":[3,3,3],"target":[0,0,0]},"nodes":[{"id":"sheet","type":"surface","surface":{"x":"u","y":"1/(u-v)","z":"v","u":[-1,1],"v":[-1,1],"resolution":[4,4]}}]}}]}
	check(Document.compile(surface).ok and not Document.numerical_report(surface).ok,"Numerical mesh singularity is not approved as flattened zero geometry")
	var derivative: Dictionary={"version":2,"title":"Independent velocity evidence","duration":2,"objects":[{"id":"marker","type":"circle","y":250,"bindings":{"x":"200+40*t"}},{"id":"speed","type":"value","x":400,"y":300,"value":40,"unit":"px/s"}],"relations":[{"id":"motion_speed","target":{"object":"speed","channel":"value"},"source":{"object":"marker","channel":"velocity_x"},"tolerance":.1}]}
	check(Document.quality_report(derivative).ok,"Velocity evidence handles undefined edge derivatives and compares interior movement")
	var polarity: Dictionary={"version":2,"title":"Readable terminals","duration":2,"objects":[{"id":"ac","type":"component","symbol":"ac_source","x":100,"y":200,"width":80,"height":60,"polarity":1}]}
	check(player.load_scene(polarity),"Polarity primitive loads")
	check(player.visual_bounds(player.objects.ac).position.x<0. and player.visual_bounds(player.objects.ac).end.x>80. and player.object_bounds(player.objects.ac).position.x==0.,"Polarity ink bounds expand without changing physical attachment bounds")
	for name in ["series_rlc","tennis_topspin","rolling_cycloid","induction_motor"]:
		var original:=recorded(name)
		var result:=Document.compile(original)
		check(result.ok,"Original recorded initial scene compiles: "+name+" "+str(result.get("error","")))
		if name=="induction_motor" and result.ok:check(result.normalization_repairs.size()==3,"Original motor spline field repairs are exactly three local renames")
	var original_bounce:=recorded("tennis_topspin",11)
	check(Document.compile(original_bounce).ok,"Recorded bounce long expressions and quadratic aliases compile without extra parent geometry")
	var cycloid:=recorded("rolling_cycloid")
	check(player.load_scene(cycloid),"Recorded cycloid loads unchanged")
	var maximum_error:=0.
	for index in 193:
		var at:=24.*float(index)/192.
		player.seek(at)
		var arch:=mini(3,floori(at/8.)+1)
		var dot: Vector2=player.object_pose(player.objects.dot).transform.origin
		var end:=Vector2(player.sample_quantity({"object":"arch"+str(arch),"channel":"path_x"}),player.sample_quantity({"object":"arch"+str(arch),"channel":"path_y"}))
		maximum_error=maxf(maximum_error,dot.distance_to(end))
	check(maximum_error<.6,"Recorded cycloid analytic arc-length progress agrees with sampled trail within 0.6 pixels")
	var tennis:=recorded("tennis_topspin",6)
	check(player.load_scene(tennis),"Recorded tennis trajectory loads")
	var mismatch:=0.
	for index in 65:
		player.seek(4.+4.*float(index)/64.)
		var ball: Vector2=player.object_pose(player.objects.ball).transform.origin
		var trace:=Vector2(player.sample_quantity({"object":"blue_path","channel":"path_x"}),player.sample_quantity({"object":"blue_path","channel":"path_y"}))
		mismatch=maxf(mismatch,ball.distance_to(trace))
	check(mismatch>1.,"Recorded tennis independent distance-progress trail disagreement is detected, not assumed correct")
	print("RECORDED_TRAJECTORY_EVIDENCE cycloid_max_px=",maximum_error," tennis_max_px=",mismatch)
	print("MODEL_COMPILER ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
