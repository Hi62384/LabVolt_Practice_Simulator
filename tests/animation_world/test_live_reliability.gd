extends SceneTree

const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Composition=preload("res://scripts/procedural_animation/semantic_composition.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Repair=preload("res://scripts/campus/academics/animation_world_repair.gd")
const Storyboard=preload("res://scripts/campus/academics/animation_world_storyboard.gd")
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Journal=preload("res://scripts/campus/academics/animation_world_journal.gd")
const NARRATION="The current changes as the frequency moves through resonance."
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func rlc() -> Dictionary:
	# Independent analytic oracle below: do not copy manually authored
	# graph points from the failed live RLC request.
	return {"version":2,"title":"Series RLC sweep","duration":8.,"loop":false,
		"derived":{"f":{"expression":"20+10*t","unit":"Hz"},"xl":{"expression":"tau*f*0.1","unit":"ohm"},"xc":{"expression":"1/(tau*f*0.0001)","unit":"ohm"},"z":{"expression":"sqrt(1600+pow(xl-xc,2))","unit":"ohm"},"current":{"expression":"10/z","unit":"A"},"vr":{"expression":"40*current","unit":"V"},"vl":{"expression":"xl*current","unit":"V"},"vc":{"expression":"xc*current","unit":"V"}},
		"objects":[
			{"id":"graph","type":"graph","x":460.,"y":130.,"width":460.,"height":310.,"x_min":20.,"x_max":100.,"x_label":"Frequency (Hz)","y_label":"Current (A)","color":"46dfc1","model":{"quantity":"current","argument":"f","auto_y":true}},
			{"id":"resistor_arrow","type":"arrow","x":180.,"y":270.,"height":0.,"color":"ffc671","quantity":{"name":"vr","channel":"vector_x","scale":10.,"unit":"V","drive":true}},
			{"id":"inductor_arrow","type":"arrow","x":180.,"y":270.,"width":0.,"color":"82c8dc","quantity":{"name":"vl","channel":"vector_y","scale":-10.,"unit":"V","drive":true}},
			{"id":"capacitor_arrow","type":"arrow","x":180.,"y":270.,"width":0.,"color":"46dfc1","quantity":{"name":"vc","channel":"vector_y","scale":10.,"unit":"V","drive":true}},
			{"id":"reading","type":"value","x":50.,"y":440.,"width":240.,"height":36.,"font":24.,"unit":"A","quantity":{"name":"current","channel":"value","unit":"A","drive":true}}]}

func expected_current(f: float) -> float:
	var difference:=TAU*f*.1-1./(TAU*f*.0001)
	return 10./sqrt(1600.+difference*difference)

func test_graph() -> void:
	var raw:=rlc()
	var snapshot:=raw.duplicate(true)
	var normalized:=Document.normalize_authoring_scene(raw)
	check(normalized.ok,"Named frequency graph and driven vectors normalize: "+str(normalized.get("error","")))
	check(raw==snapshot,"Authoring normalization never mutates the captured provider draft")
	if not normalized.ok:return
	var checked:=Document.compile(normalized.scene)
	check(checked.ok,"Canonical scene compiles: "+str(checked.get("error","")))
	if not checked.ok:return
	var twice:=Document.normalize_authoring_scene(normalized.scene)
	check(twice.ok and twice.scene==normalized.scene and twice.repairs.is_empty(),"Compile-time graph and quantity shortcuts are idempotent")
	var player:=Player.new()
	if not player.load_scene(normalized.scene):
		check(false,"Production playback loads the graph and vectors");return
	var resonance:=1./(TAU*sqrt(.1*.0001))
	for f: float in [20.,30.,resonance,80.,99.9]:
		player.seek((f-20.)/10.)
		var current:=expected_current(f)
		var graph: Dictionary=player.objects.graph
		var cursor:=player.graph_cursor(graph)
		check(absf(cursor.x-f)<.0001 and absf(cursor.y-current)<.00001,"Graph marker agrees with the independent current at "+str(f))
		check(absf(player.sample_point("graph",f).y-current)<.00001,"Plotted curve uses the same physical model at "+str(f))
		check(absf(player.sample_quantity({"object":"reading","channel":"value"})-current)<.00001,"Readout follows the model")
		check(absf(player.sample_quantity({"object":"resistor_arrow","channel":"vector_x"})-400.*current)<.001,"Resistor voltage follows current")
		check(absf(player.sample_quantity({"object":"inductor_arrow","channel":"vector_y"})+10.*TAU*f*.1*current)<.001,"Inductor voltage is proportional to inductive reactance")
		check(absf(player.sample_quantity({"object":"capacitor_arrow","channel":"vector_y"})-10.*current/(TAU*f*.0001))<.001,"Capacitor voltage is opposite to the inductor phasor")
		check(float(graph.y_min)<current and float(graph.y_max)>current,"Automatic display bounds include the physical value")
	check(absf(player.sample_point("graph",resonance).y-.25)<.00001,"Resonance peak is 0.25 A, not the nearly flat authored point series")
	var numerical:=Document.numerical_report(raw)
	check(numerical.ok,"Production numerical and relationship checks pass: "+JSON.stringify(numerical.get("issues",[])))
	var bad:=raw.duplicate(true)
	bad.derived.current.min=.249
	var invalid:=Document.numerical_report(bad)
	check(not invalid.ok and invalid.issues.any(func(issue):return issue.get("field")=="derived.current"),"Explicit wrong physical bounds remain a validation failure")
	bad=raw.duplicate(true);bad.objects[0].model.argument="undeclared"
	check(not Document.compile(bad).ok,"Unknown graph axis rejected")
	bad=raw.duplicate(true);bad.objects[0].y_max=.3
	check(not Document.compile(bad).ok,"Automatic and explicit display ranges cannot conflict")
	bad=raw.duplicate(true);bad.objects[1].bindings={"width":"100"}
	check(not Document.compile(bad).ok,"Independent bindings cannot override a driven quantity")
	bad=raw.duplicate(true);bad.objects[0].x_max=50.
	check(not Document.numerical_report(bad).ok,"A visible named-axis cursor cannot run outside the graph")
	var parameter:=raw.duplicate(true)
	parameter.derived.erase("f")
	parameter.parameters={"f":[50.,20.,100.]}
	check(player.load_scene(parameter),"Independent named parameters are also graph axes")
	if player.objects.has("graph") and player.scene.get("parameters",{}).has("f"):
		player.set_live_parameters({"f":30.},false);player.seek(2.)
		check(absf(player.graph_cursor(player.objects.graph).y-expected_current(30.))<.00001,"Parameter sweep updates marker and derived values")

func simple_scene() -> Dictionary:
	return {"version":2,"title":"Moving body","duration":4.,"objects":[{"id":"body","type":"circle","x":330.,"y":250.,"radius":30.,"color":"46dfc1","bindings":{"x":"330+30*t"}},{"id":"arrow","type":"arrow","x":180.,"y":330.,"width":120.,"height":0.,"color":"ffc671"},{"id":"label","type":"text","x":160.,"y":150.,"width":250.,"font":24.,"text":"Position","color":"e2edf4"}]}

func draft(scene: Dictionary) -> Dictionary:
	return {"method":"brief_explanation","purpose":"Explain the change of the displayed quantity.","concept_ids":["animation_world_text"],"slide":{"title":"Quantity","elements":[{"id":"motion","kind":"animation","stage":0,"scene":scene}],"beats":[{"id":"explain","narration":NARRATION,"stage":0,"reveal_ids":["motion"],"focus_ids":["motion"],"intent":"process"}]}}

func test_repair() -> void:
	var scene:=simple_scene()
	scene.composition={"layout":"single","subjects":["body"],"annotations":["body","arrow","label"],"essential_labels":["arrow","label"],"stages":[{"at":0.,"focus":["body"],"show":["body","arrow","label"]}]}
	var index: Dictionary={}
	for object in scene.objects:index[object.id]=object
	var descriptor: Dictionary=scene.composition.duplicate(true)
	var stages: Array=descriptor.stages.duplicate(true)
	var repairs:=Composition.normalize_annotation_roles(descriptor,index)
	check(repairs.size()==2 and descriptor.annotations==["label"] and descriptor.essential_labels==["label"] and descriptor.stages==stages,"All known geometric annotation aliases corrected locally; stages unchanged")
	var unknown: Dictionary=scene.composition.duplicate(true)
	unknown.annotations.append("unknown_part")
	Composition.normalize_annotation_roles(unknown,index)
	check("unknown_part" in unknown.annotations,"Unknown IDs remain visible to the validator")
	check(Document.compile(scene).ok,"Corrected annotation roles pass through production compilation")
	var item:=draft(simple_scene())
	item.slide.beats[0].reveal_ids=["motion.body","motion.arrow"]
	item.slide.beats[0].focus_ids=["motion.body"]
	var normalized:=Slide.normalize_generated(item.slide)
	check(normalized.beats[0].reveal_ids==["motion"],"Exact object-qualified reveal aliases collapse to one scene")
	item.slide.beats[0].reveal_ids=["motion.unknown"]
	check(Slide.normalize_generated(item.slide).beats[0].reveal_ids==["motion.unknown"],"An unknown reveal reference is not silently deleted")
	var bad:=draft(rlc())
	bad.slide.elements[0].scene.derived.current.min=.249
	var issues:=Repair.structured_issues(["motion.derived.current: Derived quantity falls outside its declared physical range."],bad,"scene_1")
	check(issues.size()==1 and issues[0].code=="declared_range","Range failures get exact model-field permissions")
	var correction:=bad.duplicate(true)
	correction.slide.elements[0].scene.derived.current.erase("min")
	check(Repair.scope_candidate(bad,correction,issues).ok,"Bounds-only repair is allowed without changing formulas")
	correction.slide.elements[0].scene.derived.current.expression="0.25"
	check(not Repair.scope_candidate(bad,correction,issues).ok,"Range correction cannot change the governing expression")
	correction=bad.duplicate(true)
	correction.slide.elements[0].scene.derived.current.erase("min")
	correction.slide.elements[0].scene.derived.z.max=1000.
	check(not Repair.scope_candidate(bad,correction,issues).ok,"Range correction cannot touch another derived quantity")
	# Reproduce the actual rejected combination: a moving marker on manually
	# authored point data. A repair may link this trace to existing physics,
	# but must not drop the marker or rewrite another physical object.
	var old_scene:=rlc()
	old_scene.objects[0].erase("model")
	old_scene.objects[0].y_min=0.;old_scene.objects[0].y_max=.3
	old_scene.objects[0].points=[[20.,.249],[50.,.25],[100.,.25]]
	old_scene.objects[0].marker={}
	old_scene.objects[0].bindings={"cursor":"f"}
	var failed_graph:=Document.compile(old_scene)
	check(not failed_graph.ok and failed_graph.get("issues",[]).any(func(issue):return issue.get("code")=="graph_cursor_marker"),"Invalid point/marker trace returns an exact object diagnostic")
	var old_graph_draft:=draft(old_scene)
	var graph_issues:=Repair.structured_issues(["Presentation: Animation motion: "+str(failed_graph.get("error",""))],old_graph_draft,"scene_1")
	check(graph_issues.size()==1 and graph_issues[0].get("code")=="graph_cursor_marker","Trace repair targets the reported graph")
	var graph_fix:=old_graph_draft.duplicate(true)
	graph_fix.slide.elements[0].scene.objects[0].erase("points")
	graph_fix.slide.elements[0].scene.objects[0].model={"quantity":"current","argument":"f"}
	check(Repair.scope_candidate(old_graph_draft,graph_fix,graph_issues).ok,"Graph can link to existing physical model while preserving cursor")
	var fixed_graph_scene: Dictionary=graph_fix.slide.elements[0].scene
	check(Document.numerical_report(fixed_graph_scene).ok,"Repaired marker agrees with shared model")
	graph_fix.slide.elements[0].scene.objects[1].quantity.scale=15.
	check(not Repair.scope_candidate(old_graph_draft,graph_fix,graph_issues).ok,"Graph repair cannot change unrelated vector quantity")
	var preview_scene:=simple_scene()
	preview_scene.composition={"layout":"not_a_layout","subjects":["body"]}
	var preview:=Storyboard.compile_draft(draft(preview_scene),Generation.stage_for_text(NARRATION,"layout-preview"))
	check(preview.get("preview_only",false) and not preview.get("preview_limitations",[]).is_empty() and preview.get("completion_requirements",[]).is_empty(),"Failed presentation wrapper retains a safe unapproved diagnostic preview")
	preview_scene.objects[0].bindings.x="unknown_physics"
	check(Storyboard.compile_draft(draft(preview_scene),Generation.stage_for_text(NARRATION,"unsafe-preview")).is_empty(),"Invalid underlying formulas do not qualify for a layout-only fallback")

func test_reasoning_and_journal() -> void:
	var profile: Dictionary={"mode":"standard","configured_effort":"","effective_effort":"medium","supported_efforts":["low","medium","high"]}
	check(Generation.RequestCapture.initial_effort(profile)=="low","Unconfigured generation starts at low reasoning")
	check(Generation.RequestCapture.initial_effort(profile,true)=="","Independent review keeps its own default")
	profile.configured_effort="high"
	check(Generation.RequestCapture.initial_effort(profile)=="","Explicit reasoning choice remains authoritative")
	profile.configured_effort="";profile.mode="pro"
	check(Generation.RequestCapture.initial_effort(profile)=="","Pro mode is not overridden")
	var journal:=Journal.new()
	journal.begin("0123456789abcdef0123456789abcdef",{"api_key":"private-fixture-token","purpose":"crash recovery"})
	check(journal.error.is_empty() and FileAccess.file_exists(journal.folder.path_join("0001.json")),"Run header is written before a request")
	if journal.folder.is_empty():return
	journal.append("request_started",{"index":1,"prompt":"test generation"})
	journal.append("request_finished",{"index":1,"response":"retained after interrupted UI"})
	var data:=FileAccess.get_file_as_string(journal.folder.path_join("0003.json"))
	check("retained after interrupted UI" in data and not FileAccess.file_exists(journal.folder.path_join("0003.json.part")),"Completed responses survive without manually exporting")
	check(not "private-fixture-token" in FileAccess.get_file_as_string(journal.folder.path_join("0001.json")),"Credentials never enter recovery files")

func test_recovered_semantic_candidate() -> void:
	var journal:=Journal.new()
	journal.begin("a".repeat(32),{"mode":"segment"})
	var compiled: Dictionary=load("res://scripts/procedural_animation/semantic_plan.gd").compile({"title":"Recovered moving marker","objects":[{"id":"mark","shape":"sphere","size":[1,1]}],"beats":[{"say":"The marker is visible in the local diagnostic preview.","focus":["mark"],"intent":"inspect"}]})
	check(compiled.ok,"Recovery fixture compiles into the native runtime")
	if not compiled.ok:return
	journal.append("semantic_compile",compiled)
	var recovered:=Journal.recover_latest()
	check(recovered.ok and recovered.item.preview_only and recovered.item.completion_requirements.is_empty(),"Recovery opens a safe candidate without granting approval")
	if recovered.ok:check(recovered.item.narration==compiled.narration,"Recovery preserves the complete spoken script")

func run() -> void:
	test_recovered_semantic_candidate()
	create_timer(120.).timeout.connect(func():push_error("Live reliability regression timed out");quit(1))
	test_graph()
	test_repair()
	test_reasoning_and_journal()
	print("LIVE RELIABILITY: ",checks," checks; ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
