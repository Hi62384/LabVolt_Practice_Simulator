extends SceneTree
const Repair=preload("res://scripts/procedural_animation/semantic_repair.gd")
const Contract=preload("res://scripts/procedural_animation/semantic_authoring_contract.gd")
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Recovery=preload("res://scripts/procedural_animation/semantic_recovery.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
var checks:=0
var failures: Array[String]=[]
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func test_literal_dimensions() -> void:
	for row in [["3 V","voltage",3.],["one coulomb","charge",1.],["3 joules","energy",3.],["12 ohms","resistance",12.],["1 A","current",1.],["2 seconds","time",2.],["0.5Hz","frequency",.5],["3e-2 C","charge",.03]]:
		check(Repair.quantity_literal(row[0],row[1])==row[2],"Complete literal keeps its value and dimension: "+str(row))
	for row in [["3 A","voltage"],["3 V plus 2","voltage"],["illustrative 1 V","voltage"],["one","charge"],["3 + 2 J","energy"],["3 m","resistance"],["1e999 V","voltage"]]:
		check(Repair.quantity_literal(row[0],row[1])==row[0],"Ambiguous or wrong-dimension value is not reinterpreted: "+str(row))
	check(Repair.quantity_literal("one","charge",{"parameters":{"one":[4,1,5]}})=="one","Declared quantity identity stays a name")
	var source: Dictionary={"title":"Literal units","director":{"panels":[{"id":"circuit","tool":"Series-Circuit","options":{"voltage":"3 V","energy":"3 joules","charge":"one coulomb","current":"1 A"}}]},"beats":[{"say":"Three joules per coulomb corresponds to three volts.","focus":["circuit"],"intent":"comparison","actions":[{"op":"Transfer Energy","target":"circuit"}]}]}
	var original:=JSON.stringify(source)
	var normalized:=Repair.normalize(source)
	check(JSON.stringify(source)==original,"Normalization leaves provider source intact")
	check(normalized.source.director.panels[0].tool=="series_circuit" and normalized.source.beats[0].actions[0].op=="transfer_energy","Exact known vocabulary is canonicalized")
	check(normalized.source.director.panels[0].options=={"voltage":3.,"energy":3.,"charge":1.,"current":1.},"Quantity literals retain all four authored physical values")
	check(normalized.changes.size()==6,"Every deterministic normalization is recorded")
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Dimension-normalized primary plan compiles: "+str(built.get("error","")))
	var ratio:=source.duplicate(true);ratio.director.panels[0].options.energy="3 joules per coulomb";ratio.director.panels[0].options.charge="2 C"
	normalized=Repair.normalize(ratio)
	check(normalized.source.director.panels[0].options.energy==6.,"Energy-per-charge is multiplied by explicit charge, not misread as joules")
	ratio.director.panels[0].options.voltage="4 V"
	check(Repair.normalize(ratio).source.director.panels[0].options.energy=="3 joules per coulomb","Contradictory energy-per-charge and voltage cannot be silently repaired")

func test_focus_dependencies() -> void:
	var plan: Dictionary={"title":"Visible operation","director":{"panels":[{"id":"wire","tool":"material_section","options":{"material":"copper"}},{"id":"atom","tool":"particle_structure","options":{"positive":2,"negative":2}}]},"beats":[{"say":"A cutaway exposes the inside of this conducting wire.","focus":["wire","atom"],"intent":"inspect","actions":[{"op":"reveal_interior","target":"wire"}]}]}
	var scope:=Repair.compiler_scope(plan,"beats[0].focus","Detailed panels must be sequenced.")
	check(scope.size()==2 and scope.any(func(row):return row.target.field=="actions"),"A visibility correction includes its dependent operation field")
	var unsafe:=Repair.apply(plan,scope,{"semantic_patch":[{"section":"beat","id":"beat1","field":"focus","value":["atom"]}]})
	check(not unsafe.ok,"Focus-only patch cannot hide the cutaway operation's target")
	var safe:=Repair.apply(plan,scope,{"semantic_patch":[{"section":"beat","id":"beat1","field":"focus","value":["wire"]}]})
	check(safe.ok and safe.source.beats[0].actions==plan.beats[0].actions,"A dependency-preserving focus repair keeps the mechanism")
	var panel_scope:=Repair.compiler_scope(plan,"director.panels[0].tool","Unknown tool spelling.")
	check(panel_scope.size()==1 and panel_scope[0].target.id=="wire" and panel_scope[0].target.field=="tool","Tool error identifies one repairable exact panel field")
	var native: Dictionary={"director":{"panels":[{"id":"device","tool":"assembly","options":{"parts":[{"id":"arm","shape":"box","size":[1,2,1]}]}}]}}
	check(Repair._find(native,"part","device/arm").get("shape")=="box","Scoped native-part repair resolves a director assembly")

func test_engine_lowering() -> void:
	var fixtures: Array=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/recorded_director_failures_20261211.json"))
	for fixture in fixtures:
		if not ("23-21-15" in fixture.id or "23-22-54" in fixture.id):continue
		var source: Dictionary=fixture.attempts[0].source
		var normalized:=Repair.normalize(source)
		check(normalized.source.has("director") and not normalized.source.has("objects"),"Recorded disconnected circuit is built from declared source/load types: "+str(fixture.id))
		check(normalized.source.beats.map(func(beat):return beat.say)==source.beats.map(func(beat):return beat.say),"Circuit blueprint preserves every original narrated beat")
		check(normalized.source.director.panels[0].options.qualitative,"Unmeasured replacement remains qualitative")
		check(normalized.changes.any(func(change):return change.get("kind")=="connected_series_blueprint"),"Circuit reconstruction has explicit normalization provenance")
		var built:=Semantic.compile(source)
		check(built.get("ok",false),"Recorded circuit blueprint compiles: "+str(built.get("error","")))
		if built.get("ok",false):
			var scene: Dictionary=built.slide.elements[0].scene
			check(scene.topology.closed and scene.topology.connections.size()==2,"Recovery keeps both conducting paths and real component terminals")
			check(built.slide.beats.size()>source.beats.size(),"Long narration receives multiple engine teaching intervals")
	var custom: Dictionary={"title":"Two series loads","circuit":true,"objects":[{"id":"source","shape":"component","symbol":"battery"},{"id":"first","shape":"component","symbol":"resistor"},{"id":"second","shape":"component","symbol":"resistor"}],"links":[{"from":"source","to":"first"},{"from":"first","to":"second"}],"beats":[{"say":"The two loads belong to the same series circuit.","focus":["first","second"],"intent":"inspect"}]}
	check(not Repair.normalize(custom).source.has("director"),"A real multiple-load circuit is never collapsed to one resistor")
	for fixture in fixtures:
		if not "23-21-52" in fixture.id:continue
		var original: Dictionary=fixture.attempts[0].source
		var normalized:=Repair.normalize(original)
		var source: Dictionary=normalized.source
		check(source.director.panels.size()==1,"Duplicate waveform view shares the original circuit rather than creating another disconnected example")
		var options: Dictionary=source.director.panels[0].options
		check(options.qualitative and not options.has("peak_voltage") and not options.has("resistance"),"Arbitrary explicitly illustrative values are not displayed as measured volts or ohms")
		check(options.mode=="dc" and source.beats[1].actions.any(func(action):return action.get("op")=="set_mode" and action.get("mode")=="ac"),"Declared DC opening transitions the actual source to AC")
		check(source.beats.all(func(beat):return not beat.get("actions",[]).any(func(action):return action.get("op")=="reverse_probes")),"Source-polarity explanation never manufactures a probe exchange")
		check(source.beats.map(func(beat):return beat.say)==original.beats.map(func(beat):return beat.say),"AC correction keeps the exact original narration")
		check(Repair.normalize(source).source==source,"Shared circuit normalization is idempotent")
		var built:=Semantic.compile(original)
		check(built.get("ok",false),"Recorded source-mode plan compiles: "+str(built.get("error","")))
		var probe_lesson:=original.duplicate(true)
		probe_lesson.beats[1].say="The meter probes exchange places to change the measured sign."
		var probe_source: Dictionary=Repair.normalize(probe_lesson).source
		check(probe_source.beats[1].actions.any(func(action):return action.get("op")=="reverse_probes"),"A real probe lesson is never rewritten into a source-mode change")

func test_schema() -> void:
	var schema: Dictionary=Contract.response_format().schema
	check(schema.properties.director.properties.panels.items.properties.tool.enum==Contract.DIRECTOR_TOOLS,"Provider sees exact bounded director tool vocabulary")
	check("set_mode" in schema.properties.beats.items.properties.actions.items.properties.op.enum,"Provider sees the real source-mode operation")

func test_recovery_invariants() -> void:
	var broken: Dictionary={"title":"Unsupported physical operation","objects":[{"id":"block","shape":"box"}],"beats":[{"say":"The block bends through the requested physical operation.","focus":["block"],"intent":"process","actions":[{"op":"unsupported_physical_operation","target":"block"}]}]}
	var recovered:=Recovery.recover(broken)
	check(recovered.get("available",0)==0 and not recovered.get("complete",false),"Failed physical motion is not replaced by a static approved-looking block")
	var circuit: Dictionary={"title":"Invalid multiple-load circuit","circuit":true,"objects":[{"id":"source","shape":"component","symbol":"battery"},{"id":"first","shape":"component","symbol":"resistor"},{"id":"second","shape":"component","symbol":"resistor"}],"links":[{"from":"source","to":"first"},{"from":"first","to":"second"}],"beats":[{"say":"Current travels through both loads and returns to the source.","focus":["first"],"intent":"continuous"}]}
	recovered=Recovery.recover(circuit)
	check(recovered.get("available",0)==0,"Recovery cannot drop closed-circuit validation to admit disconnected components")
	var mechanism: Dictionary={"title":"Stateful diagnostic recovery","director":{"panels":[{"id":"mechanism","tool":"assembly","options":{"parts":[{"id":"wheel","shape":"box","size":[2,1,.5]}]}}]},"beats":[{"say":"First the wheel turns through a quarter turn.","focus":["mechanism/wheel"],"intent":"process","actions":[{"op":"rotate","target":"mechanism/wheel","axis":"z","by":90}]},{"say":"The wheel continues through another quarter turn.","focus":["mechanism/wheel"],"intent":"process","actions":[{"op":"rotate","target":"mechanism/wheel","axis":"z","by":90}]},{"say":"An unsupported operation cannot be safely reconstructed.","focus":["mechanism/wheel"],"intent":"process","actions":[{"op":"unsupported_physical_operation","target":"mechanism/wheel"}]}]}
	recovered=Recovery.recover(mechanism)
	check(recovered.get("kind")=="state_preserving_prefix_preview" and recovered.get("available",0)==2 and not recovered.complete,"Director recovery retains the two valid stateful steps and marks the invalid step unavailable")
	if recovered.get("available",0)==2:
		var second: Dictionary=recovered.scenes[1].result.compiled
		check(second.slide.beats[0].animation_windows.visual[0]>=4.,"Recovered second step starts in the original prefix timeline")
		check(second.receipt.recovery.retained_prefix_beats==2,"Prefix receipt explicitly records retained action history")
		check(second.narration==mechanism.beats[1].say,"Prefix playback does not repeat earlier narration")

func test_measured_recipe_states() -> void:
	var fixtures: Array=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/recorded_director_failures_20261211.json"))
	var source: Dictionary={}
	for fixture in fixtures:
		if "23-15-52" in fixture.id:source=fixture.attempts[0].source;break
	check(not source.is_empty(),"Original measured-current provider plan is available")
	if source.is_empty():return
	var before:=JSON.stringify(source)
	var normalized:=Repair.normalize(source)
	var plan: Dictionary=normalized.source
	check(JSON.stringify(source)==before,"State expansion never mutates the recorded provider response")
	check(plan.model.derived.has("average_current") and not plan.model.derived.has("average current"),"Spaced shared quantity names become valid identifiers")
	check(plan.director.panels[2].options.result=="average_current","Ratio readout references the same renamed quantity")
	check(plan.director.panels.size()==4,"Wire, two exact fixed-rate measurements and ratio stay within four panels")
	var experiments: Array=plan.director.panels.filter(func(panel):return panel.tool=="flux_meter")
	check(experiments.size()==2 and experiments[0].options.packets_per_interval==1 and experiments[1].options.packets_per_interval==2,"Authored packet rates become two explicit fixed experiments")
	check(plan.beats[1].focus.any(func(id):return str(id).begins_with(experiments[1].id)) and plan.beats[2].focus.any(func(id):return str(id).begins_with(experiments[0].id)) and plan.beats[3].focus.any(func(id):return str(id).begins_with(experiments[1].id)),"Repeated one/two-packet views reuse their original experiment identities")
	check(plan.beats[3].actions.any(func(action):return action.get("op")=="sweep" and action.get("quantity")=="charge" and action.get("to")==2.),"The final declared ratio follows the last explicit two-coulomb example")
	check(plan.beats.map(func(beat):return beat.say)==source.beats.map(func(beat):return beat.say),"Measurement-state lowering preserves every narration word")
	check(Repair.normalize(plan).source==plan,"Measured experiment expansion is idempotent")
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Original recorded current plan compiles locally: "+str(built.get("error","")))
	if built.get("ok",false):
		var scene: Dictionary=built.slide.elements[0].scene
		var player:=Player.new()
		check(player.load_scene(scene),"Fixed experiments load through production playback")
		for experiment in experiments:
			var group: String=built.receipt.identities[experiment.id].group
			var measurement: Array=scene.measurements.filter(func(row):return row.id==group+"_q")
			check(measurement.size()==1,"Each fixed experiment owns one uninterrupted crossing measurement")
			if measurement.size()!=1:continue
			var at: float=float(measurement[0].start)+2.
			player.seek(at)
			var expected: float=2.*float(experiment.options.packets_per_interval)
			check(absf(float(player.measurements[group+"_q"])-expected)<.001,"Crossings match the actual stated packet count over two seconds")
			player.seek(float(scene.duration)-.01);player.seek(at)
			check(absf(float(player.measurements[group+"_q"])-expected)<.001,"Seeking and revisiting never reset an experiment's counter")
		player.seek(float(scene.duration)-.01)
		check(absf(float(player.derived_values.get("average_current",-1.))-2.)<.001,"Final ratio is the same two coulombs divided by one second")
	var collision:=source.duplicate(true)
	collision.model.parameters.average_current=[3,3,3]
	check(Repair.normalize(collision).source.model.derived.has("average current"),"Canonical-name collisions are rejected without overwriting another quantity")
	var references:=source.duplicate(true)
	references.model.derived["Twice Average Current"]={"expression":"average current * 2","unit":"A"}
	references.objects=[{"id":"average current","shape":"sphere","label":"average current","bindings":{"x":"average current + 1"},"quantity":{"name":"average current"}}]
	var canonical: Dictionary=Repair.normalize(references).source
	check(canonical.model.derived.twice_average_current.expression=="average_current * 2","Dependent formulas are remapped by whole quantity identifiers")
	check(canonical.objects[0].bindings.x=="average_current + 1" and canonical.objects[0].quantity.name=="average_current","Bound geometry and numeric quantity records use the same canonical name")
	check(canonical.objects[0].id=="average current" and canonical.objects[0].label=="average current","Object identities and human labels are not renamed with quantities")
	var unsupported:=source.duplicate(true)
	unsupported.beats[1].actions[0].to=2.5
	check(not Repair.normalize(unsupported).source.beats[1].actions.any(func(action):return action.get("op")=="demonstrate_flow"),"Fractional packet count is not rounded into a different experiment")


func test_independent_recovery() -> void:
	var recovery: Script=load("res://scripts/procedural_animation/semantic_recovery.gd")
	var source: Dictionary={"title":"Independent visual recovery","director":{"panels":[{"id":"bad","tool":"unknown","options":{}},{"id":"ram","tool":"piston","options":{"fluid":"gas"}}]},"beats":[{"say":"The unavailable unrelated illustration cannot be drawn safely.","focus":["bad"],"intent":"inspect"},{"say":"The piston compresses the chamber while keeping its rod connected.","focus":["ram"],"intent":"process","actions":[{"op":"operate","target":"ram","to":1}]},{"say":"The same piston returns to its initial chamber volume.","focus":["ram"],"intent":"process","actions":[{"op":"operate","target":"ram","to":0}]}]}
	var exact: String=" ".join(source.beats.map(func(beat):return str(beat.say)))
	var recovered: Dictionary=recovery.recover(source,exact)
	check(recovered.get("available",0)==2 and not recovered.get("complete",true),"Independent later mechanisms survive a broken unrelated panel without pretending the missing beat is available")
	if recovered.get("available",0)!=2:return
	var section: Dictionary=recovered.scenes[2].result.compiled
	check(section.receipt.recovery.kind=="dependency_closed_independent_prefix" and section.receipt.recovery.retained_source_beats==[2,3],"Recovery retains the full selected mechanism history")
	var player: RefCounted=load("res://scripts/procedural_animation/playback.gd").new()
	check(player.load_scene(section.slide.elements[0].scene),"Recovered physical mechanism loads")
	player.seek(4.)
	var compressed: float=player.property(player.objects.d1_fluid,"width")
	player.seek(7.9)
	check(player.property(player.objects.d1_fluid,"width")>compressed,"Independent recovery retains the prior compression before retraction")
	var shared: Dictionary=source.duplicate(true);shared.model={"parameters":{"q":[1,0,2]}}
	check(recovery.recover(shared,exact).get("available",0)==0,"Recovery does not rebase an unrelated shared-model timeline")

func test_latest_source_reports() -> void:
	var fixtures: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/recorded_director_failures_20261213.json"))
	check(fixtures is Array and fixtures.size()==7,"All seven latest first-response plans are retained exactly as authored")
	if not fixtures is Array:return
	var compiled:=0
	for i in fixtures.size():
		var source: Dictionary=fixtures[i].source
		var exact: String=" ".join(source.beats.map(func(beat):return str(beat.say)))
		var original:=JSON.stringify(source)
		var built:=Semantic.compile(source,exact)
		check(JSON.stringify(source)==original,"Original recorded input remains immutable")
		if built.get("ok",false):
			compiled+=1
			check(built.narration==exact,"All original narration survives compilation: "+str(source.title))
			var player:=Player.new()
			check(player.load_scene(built.slide.elements[0].scene),"Latest source loads: "+str(source.title))
		else:
			var normalized:=Repair.normalize(source)
			var issues:=Contract.preflight(normalized.source)
			check(i>=4 and not issues.is_empty(),"Original well-specified electrical plan must compile; malformed native input needs actionable repair: "+str(source.title)+" "+str(built.get("error","")))
			if i==5:
				check(issues.filter(func(issue):return issue.code=="missing_native_path").size()==4,"All four missing river paths are identified together")
				check(issues.any(func(issue):return issue.code=="missing_native_morph"),"River deformation requires an explicit matching destination")
				var scope:=Repair.compiler_scope(normalized.source,"director.river.parts[0].path_spec","missing native path",issues)
				check(scope.filter(func(row):return row.target.field=="path_spec").size()==4,"One bounded repair covers every missing native path")
		print("LATEST_RECORDED_DIRECTOR "+JSON.stringify({"title":source.title,"compiled":built.get("ok",false),"error":built.get("error",""),"local_quality":built.get("receipt",{}).get("director_quality",{}).get("ok",false)}))
	print("LATEST_RECORDED_COMPILATION "+str(compiled)+"/"+str(fixtures.size())+" (unrepaired incomplete geometry is not approval)")

func test_joint_graph_comparison() -> void:
	var source: Dictionary={"title":"Two related rates","director":{"panels":[{"id":"left_plot","tool":"graph","options":{"quantity":"left_rate","argument":"turn","range":[0,1],"x_label":"Turn","y_label":"Relative rate"}},{"id":"right_plot","tool":"graph","options":{"quantity":"right_rate","argument":"turn","range":[0,1],"x_label":"Turn","y_label":"Relative rate"}}]},"model":{"parameters":{"turn":[0,0,1]},"derived":{"left_rate":{"expression":"1-turn","unit":"relative"},"right_rate":{"expression":"1+turn","unit":"relative"}}},"beats":[{"say":"The two relative rates change in opposite directions on the same axes.","focus":["left_plot","right_plot"],"intent":"comparison","actions":[{"op":"draw","target":"left_plot"},{"op":"draw","target":"right_plot"}]}]}
	var original:=JSON.stringify(source)
	var normalized:=Repair.normalize(source)
	check(JSON.stringify(source)==original,"Joint plot normalization does not mutate the original source")
	check(normalized.source.director.panels.size()==1 and normalized.source.director.panels[0].options.get("traces",[]).size()==2,"A joint comparison uses one common graph with two named traces")
	check(normalized.source.beats[0].actions.map(func(action):return action.target)==["left_plot/left_rate","left_plot/right_rate"],"Both original draw operations retain distinct trace targets")
	check(normalized.changes.any(func(change):return change.kind=="joint_graph_comparison") and Repair.normalize(normalized.source).source==normalized.source,"Graph coalescing records its provenance and is idempotent")
	var built:=Semantic.compile(source,source.beats[0].say)
	check(built.get("ok",false),"Joint graph compiles without provider repair: "+str(built.get("error","")))
	if built.get("ok",false):
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Combined graph loads in the actual renderer")
		if player.objects.has("d1_plot") and player.objects.has("d1_plot2"):
			var a: Dictionary=player.objects.d1_plot
			var b: Dictionary=player.objects.d1_plot2
			check(a.y_min==b.y_min and a.y_max==b.y_max and a.legend!=b.legend,"Both curves keep the exact common scale and distinct labels")
			check(absf(player.sample_point(a.id,.75).y-.25)<.001 and absf(player.sample_point(b.id,.75).y-1.75)<.001,"Shared-axis comparison retains both original model values")
	var separate:=source.duplicate(true)
	separate.director.panels[1].options.y_label="Different scale"
	check(Repair.normalize(separate).source.director.panels.size()==2,"Different axes are never merged")
	separate=source.duplicate(true)
	separate.beats.insert(0,{"say":"First inspect the left quantity alone.","focus":["left_plot"],"intent":"inspect"})
	check(Repair.normalize(separate).source.director.panels.size()==2,"An explicitly separate inspection is not collapsed")
	separate=source.duplicate(true)
	separate.model.derived.right_rate.unit="V"
	check(Repair.normalize(separate).source.director.panels.size()==2,"Different declared units are never put on one axis")

func test_explicit_native_path_alias() -> void:
	var source: Dictionary={"title":"A declared native curve","director":{"panels":[{"id":"model","tool":"assembly","options":{"parts":[{"id":"route","shape":"path","path_spec":{"kind":"arc","radius":1.,"axis":"y","angle":180.,"segments":16}}]}}]},"beats":[{"say":"Inspect this declared curved route from above.","focus":["model/route"],"intent":"inspect"}]}
	var normalized:=Repair.normalize(source)
	check(normalized.source.director.panels[0].options.parts[0].shape=="tube","Explicit native curve alias preserves authored path geometry")
	check(normalized.source.director.panels[0].options.parts[0].path_spec==source.director.panels[0].options.parts[0].path_spec,"A curve alias never invents its points")
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"An explicit curve alias compiles: "+str(built.get("error","")))
	var missing:=source.duplicate(true)
	missing.director.panels[0].options.parts[0].erase("path_spec")
	check(not Semantic.compile(missing).get("ok",false),"An unspecified curve cannot be fabricated to satisfy a missing-geometry diagnostic")

func run() -> void:
	test_joint_graph_comparison()
	test_explicit_native_path_alias()
	test_latest_source_reports()
	test_independent_recovery()
	test_literal_dimensions();test_focus_dependencies();test_engine_lowering();test_schema();test_recovery_invariants();test_measured_recipe_states()
	print("AUTHORING_RELIABILITY "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
