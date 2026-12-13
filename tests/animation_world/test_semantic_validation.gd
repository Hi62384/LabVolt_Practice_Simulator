extends SceneTree
## Exact historical failures plus negative admission tests. No provider calls.
const Repair=preload("res://scripts/campus/academics/animation_world_repair.gd")
const Validation=preload("res://scripts/campus/academics/animation_validation.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Storyboard=preload("res://scripts/campus/academics/animation_world_storyboard.gd")
const Generation=preload("res://scripts/campus/academics/presentation_generation.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
var failures: Array[String]=[]
var checks:=0
var results: Array=[]
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)
func fixture(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/recorded_failures/2026_12_06/"+name+".json"))
func run() -> void:
	create_timer(120.).timeout.connect(func():push_error("Semantic regression timed out");quit(1))
	for name in ["ac_current","derailleur","derivative","fourier","linocut","flytrap","relativity"]:
		var source:=fixture(name)
		check(not source.get("candidates",[]).is_empty(),name+": exact recorded candidates retained")
		var original:=JSON.stringify(source)
		var outcome: Array=[]
		var candidate: Dictionary=source.candidates[-1].source.duplicate(true)
		var repairs:=Repair.local_formatting(candidate)
		for element: Dictionary in candidate.get("slide",{}).get("elements",[]):
			if element.get("kind")!="animation":continue
			var compiled:=Document.compile(element.scene)
			outcome.append({"element":element.id,"compiled":compiled.ok,"error":compiled.get("error","")})
		check(JSON.stringify(source)==original,name+": local normalization never alters historical source")
		results.append({"fixture":name,"outcomes":outcome,"repairs":repairs,"provenance":"exact recorded response; replay does not establish semantic approval"})
	var lino:=fixture("linocut")
	var recorded_repair: Dictionary=lino.repairs[-1]
	var candidates: Array=lino.candidates.filter(func(candidate):return candidate.id==recorded_repair.base_candidate_id)
	check(candidates.size()==1,"Exact rejected linocut base is recoverable")
	if candidates.size()==1:
		var base: Dictionary=candidates[0].source
		var issues:=Repair.structured_issues(["a.paper_label: Moving label clips outside the readable artwork at 0.000s."],base,"scene_2")
		var repaired:=Repair.scope_patch(base,recorded_repair.operations,issues)
		check(repaired.get("ok",false),"Exact linocut positional-keyframe repair is permitted: "+str(repaired.get("error","")))
		if repaired.get("ok",false):
			check(repaired.changed_fields==["a.paper_label.tracks"],"Historical correction changes only the rejected label trajectory")
	var ac:=fixture("ac_current")
	var ac_item: Dictionary=ac.candidates[-1].source.duplicate(true)
	Repair.local_formatting(ac_item)
	var numeric:=Document.numerical_report(ac_item.slide.elements[0].scene)
	check(not numeric.ok and numeric.issues.any(func(issue):return issue.get("code")=="synchronization_mismatch"),"Exact historically approved AC artifact now fails deterministic displayed-state comparison")
	var admission:=Storyboard.audit(ac_item.slide)
	check(not admission.ok and admission.get("numerical_evidence",{}).size()==1,"Actual generation admission includes the scientific mismatch")
	var base: Dictionary={"slide":{"title":"Measured current","elements":[{"id":"a","kind":"animation","scene":{"version":2,"title":"Measured current","duration":4.,"objects":[{"id":"label","type":"text","text":"Current","x":120.,"y":110.,"font":24.,"tracks":{"y":[[0.,110.],[4.,180.]],"alpha":[[0.,1.],[4.,1.]]}},{"id":"arrow","type":"arrow","x":400.,"y":250.,"bindings":{"width":"100*sin(tau*t/4)"}}]}}],"beats":[{"id":"b1","narration":"The current arrow follows a changing quantity.","stage":0,"reveal_ids":["a"],"focus_ids":["a.arrow"],"intent":"process","animation_windows":{"a":[0.,4.]}}]}}
	check(Slide.generated_input_error(base.slide).is_empty() and Document.compile(base.slide.elements[0].scene).ok,"Preservation tests start from a valid complete scene")
	var issues:=Repair.structured_issues(["a.label: Moving label clips outside the readable artwork."],base)
	var changed:=base.duplicate(true);changed.slide.elements[0].scene.objects[0].tracks.alpha[1][1]=0.
	check(not Repair.scope_candidate(base,changed,issues).ok,"A positional label repair cannot hide the label to remove a collision")
	changed=base.duplicate(true);changed.slide.elements[0].scene.objects[1].bindings.width="100"
	check(not Repair.scope_candidate(base,changed,issues).ok,"A label repair cannot freeze unrelated physical quantities")
	var nested:=base.duplicate(true)
	nested.slide.elements[0].scene.objects.append({"id":"assembly","type":"group","children":[{"id":"gear","type":"circle","radius":25.}]})
	changed=nested.duplicate(true);changed.slide.elements[0].scene.objects[-1]={"id":"assembly","type":"line","width":60.}
	var assembly_decision:=Repair.scope_candidate(nested,changed,[{"code":"structural_error"}])
	check(not assembly_decision.ok and "assembly part" in str(assembly_decision.get("error","")),"A malformed nested mechanism cannot be made valid by discarding its parts")
	var measured:=base.duplicate(true)
	measured.slide.elements[0].scene.measurements=[{"id":"separation","type":"distance","source":"label","target":"arrow","unit":"px"}]
	changed=measured.duplicate(true);changed.slide.elements[0].scene.objects[0].x=140.
	var measured_decision:=Repair.scope_candidate(measured,changed,issues)
	check(not measured_decision.ok and "physical reference" in str(measured_decision.get("error","")),"Cosmetic positional changes cannot silently change a measured quantity")
	measured.slide.elements[0].scene.objects[0].erase("tracks")
	measured.slide.elements[0].scene.objects[0].x=-4.
	Repair.local_formatting(measured)
	check(float(measured.slide.elements[0].scene.objects[0].x)==-4.,"Both local label placers preserve measured endpoints even when the label clips")
	var modeled:=base.duplicate(true)
	modeled.slide.elements[0].scene.derived={"current":{"expression":"sin(t)","unit":"A"}}
	modeled.slide.elements[0].scene.objects[1].bindings.width="100*current"
	changed=modeled.duplicate(true);changed.slide.elements[0].scene.objects[1].bindings.width="0"
	var physical_decision:=Repair.scope_candidate(modeled,changed,[{"code":"visual_progression"}])
	check(not physical_decision.ok and "physical animation channels" in str(physical_decision.get("error","")),"Progression repair cannot freeze a displayed encoding while retaining its model dictionary")
	_preservation_regressions(base,modeled)
	_review_target_regressions(base)
	check(Generation.motion_required({"animation_world_intent":"result","animation_world_motion_required":true}),"A provider intent label cannot remove the user's explicit motion requirement")
	var candidate: Dictionary={"slide":base.slide,"animation_world_story_context":{"required_relationships":["Current reverses direction"]}}
	var decision: Dictionary={"valid":true,"reason":"Looks good"}
	check(not Validation.review_evidence_error(decision,candidate,false).is_empty(),"Generic review approval is rejected")
	decision.checks=[{"relationship":"Current reverses direction","objects":["a.arrow"],"evidence":"The signed arrow width follows a sine function and changes sign halfway through its period.","source":"source_spec"}]
	check(Validation.review_evidence_error(decision,candidate,false).is_empty(),"Concrete source review records its actual evidence scope")
	decision.checks[0].objects=["a.missing"]
	check(not Validation.review_evidence_error(decision,candidate,false).is_empty(),"A review cannot cite nonexistent geometry")
	decision.checks[0].objects=["a.arrow"];decision.checks[0].source="rendered_frame";decision.checks[0].frame_index=1
	check(not Validation.review_evidence_error(decision,candidate,false,[]).is_empty(),"A text-only reviewer cannot claim to have seen rendered pixels")
	check(Validation.review_evidence_error(decision,candidate,true,[{"frame":1,"capture_source":"isolated_production_renderer","visible_objects":["a.arrow"]},{"frame":2,"capture_source":"isolated_production_renderer","visible_objects":["a.label"]}]).is_empty(),"Actual supplied frame numbers are accepted")
	var frames: Array=[{"frame":1,"capture_source":"isolated_production_renderer","visible_objects":["a.arrow"]},{"frame":2,"capture_source":"isolated_production_renderer","visible_objects":["a.label"]}]
	decision.checks[0].frame_index=2
	check(not Validation.review_evidence_error(decision,candidate,true,frames).is_empty(),"A rendered review cannot cite an arrow hidden in the cited frame")
	decision.checks[0].frame_index=1;decision.checks[0].source="source_spec"
	check(not Validation.review_evidence_error(decision,candidate,true,frames).is_empty(),"Supplying pixels does not convert a source-only decision into rendered approval")
	decision.checks[0].source="rendered_frame"
	var receipt:=Validation.review_receipt(decision,candidate,true,frames)
	receipt.scene_id="scene_1"
	check(receipt.valid and receipt.rendered_review and receipt.referenced_frames.size()==1,"Host receipt retains the exact visible-frame evidence")
	var report: Dictionary={"coverage":{"planned":1,"approved":1,"fully_approved":true},"review_receipts":[receipt]}
	var reviewed_layers:=Validation.generation_layers(report,[{"scene_id":"scene_1","slide":base.slide}])
	check(reviewed_layers.rendered_visual.status=="passed" and reviewed_layers.semantic_review.status=="passed","Matching selected-source receipt admits the reviewed layers")
	var edited: Dictionary=base.slide.duplicate(true);edited.title="Different selected source"
	reviewed_layers=Validation.generation_layers(report,[{"scene_id":"scene_1","slide":edited}])
	check(reviewed_layers.rendered_visual.status=="unavailable" and reviewed_layers.semantic_review.status=="unavailable","A previous candidate approval cannot validate a changed selected document")
	report.review_receipts=[];report.requests=[{"status":"completed","review_input":"rendered_frames","frame_count":2}]
	reviewed_layers=Validation.generation_layers(report,[{"scene_id":"scene_1","slide":base.slide}])
	check(reviewed_layers.rendered_visual.status=="unavailable" and reviewed_layers.semantic_review.status=="unavailable","Successful review transport cannot substitute for an accepted source-bound decision")
	decision.checks[0].relationship="Some motion"
	check(not Validation.review_evidence_error(decision,candidate,true,[{"frame":1,"capture_source":"isolated_production_renderer","visible_objects":["a.arrow"]},{"frame":2,"capture_source":"isolated_production_renderer","visible_objects":["a.label"]}]).is_empty(),"Every declared required relationship needs an explicit check")
	var layers:=Validation.generation_layers({"coverage":{"planned":1,"approved":1,"fully_approved":true}},[{"scene_id":"scene_1","slide":base.slide}])
	check(layers.document.status=="passed" and layers.rendered_visual.status=="unavailable" and layers.narration_playback.status=="pending","Renderable, unavailable rendered review and unprepared speech remain distinct")
	check(layers.mathematical_physical.status=="unavailable" and layers.layout_readability.status=="unavailable","Missing scientific and layout evidence never becomes a passing layer")
	var output:=OS.get_environment("LABVOLT_SEMANTIC_OUTPUT")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		var file:=FileAccess.open(output.path_join("recorded_semantic_replay.json"),FileAccess.WRITE)
		if file:file.store_string(JSON.stringify({"checks":checks,"failures":failures,"replays":results},"\t"))
	print("ANIMATION_SEMANTIC_VALIDATION ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)

func _preservation_regressions(base: Dictionary,modeled: Dictionary) -> void:
	var progression: Array=[{"code":"visual_progression","element_id":"a"}]
	var changed:=modeled.duplicate(true)
	changed.slide.elements[0].scene.objects.pop_back()
	changed.slide.beats[0].focus_ids=["a.label"]
	check(Slide.generated_input_error(changed.slide).is_empty() and Document.compile(changed.slide.elements[0].scene).ok,"Deletion counterexample remains a complete renderable document")
	check(not Repair.scope_candidate(modeled,changed,progression).ok,"Progression cannot delete a bound physical arrow simply because it omitted an optional quantity declaration")
	var measured:=base.duplicate(true)
	measured.slide.elements[0].scene.objects[0].erase("tracks")
	measured.slide.elements[0].scene.objects[1].erase("bindings")
	measured.slide.elements[0].scene.objects[1].width=100.
	measured.slide.elements[0].scene.objects[1].height=0.
	measured.slide.elements[0].scene.measurements=[{"id":"separation","type":"distance","source":"label","target":"arrow","unit":"px"}]
	changed=measured.duplicate(true);changed.slide.elements[0].scene.objects[1].x=520.
	var original_player:=Playback.new();var changed_player:=Playback.new()
	check(original_player.load_scene(measured.slide.elements[0].scene) and changed_player.load_scene(changed.slide.elements[0].scene),"Static-measurement counterexample uses two valid evaluator scenes")
	check(not is_equal_approx(float(original_player.measurements.separation),float(changed_player.measurements.separation)),"The layout counterexample actually changes an independently evaluated physical distance")
	check(not Repair.scope_candidate(measured,changed,progression).ok,"A layout/progression repair cannot alter a non-label measured endpoint")
	changed=measured.duplicate(true);changed.slide.elements[0].scene.objects[0].tracks={"x":[[0.,120.],[4.,240.]]}
	check(not Repair.scope_candidate(measured,changed,progression).ok,"A measured annotation cannot escape preservation through a positional animation channel")
	var centered:=measured.duplicate(true);centered.slide.elements[0].scene.objects[0].origin="center"
	changed=centered.duplicate(true);changed.slide.elements[0].scene.objects[0].font=48.
	check(original_player.load_scene(centered.slide.elements[0].scene) and changed_player.load_scene(changed.slide.elements[0].scene) and not is_equal_approx(float(original_player.measurements.separation),float(changed_player.measurements.separation)),"A valid measured center pivot changes when referenced text bounds change")
	check(not Repair.scope_candidate(centered,changed,progression).ok,"Formatting must preserve the bounds of a label used as a physical reference")
	var crossing:=base.duplicate(true)
	crossing.slide.elements[0].scene.objects[1]={"id":"arrow","type":"particles","x":400.,"y":250.,"points":[[0.,0.],[200.,0.]],"count":4,"rate":.5,"motion":"flow"}
	crossing.slide.elements[0].scene.measurements=[{"id":"packets","type":"crossings","source":"arrow","at":.5,"direction":"net"}]
	changed=crossing.duplicate(true);changed.slide.elements[0].scene.objects[1].end=2.
	check(original_player.load_scene(crossing.slide.elements[0].scene) and changed_player.load_scene(changed.slide.elements[0].scene),"Crossing-window counterexample retains two valid evaluator scenes")
	original_player.seek(4.);changed_player.seek(4.)
	check(not is_equal_approx(float(original_player.measurements.packets),float(changed_player.measurements.packets)),"Changing a measured source lifetime actually changes the detector count")
	check(not Repair.scope_candidate(crossing,changed,progression).ok,"Staging cannot silently change the integration interval of a measured source")
	var framed:=measured.duplicate(true)
	framed.slide.elements[0].scene.objects.append({"id":"framing","type":"group","presentation_group":true,"x":20.,"y":20.,"scale":.8,"tracks":{"x":[[0.,20.],[4.,25.]]}})
	for object: Dictionary in framed.slide.elements[0].scene.objects:
		if object.id!="framing":object.parent="framing"
	changed=framed.duplicate(true);changed.slide.elements[0].scene.objects[-1].scale=1.1;changed.slide.elements[0].scene.objects[-1].tracks.x=[[0.,40.],[4.,50.]]
	check(Repair.scope_candidate(framed,changed,progression).ok,"Presentation-only wrapper scale and translation remain available for region reflow")
	check(original_player.load_scene(framed.slide.elements[0].scene) and changed_player.load_scene(changed.slide.elements[0].scene) and is_equal_approx(float(original_player.measurements.separation),float(changed_player.measurements.separation)),"Permitted wrapper reflow preserves evaluated model-space distance")
	var invalid_scalar:=modeled.duplicate(true);invalid_scalar.slide.elements[0].scene.objects[1].x="400"
	changed=invalid_scalar.duplicate(true);changed.slide.elements[0].scene.objects[1].x=400.
	var numeric_issue: Array=[{"code":"numeric_property_type","element_id":"a","object_id":"arrow","property":"x","permitted_properties":["x"]}]
	check(Repair.scope_candidate(invalid_scalar,changed,numeric_issue).ok,"The named invalid numeric scalar can still be corrected on an otherwise physical object")
	var attached:=measured.duplicate(true)
	attached.slide.elements[0].scene.objects.append({"id":"assembly","type":"group","x":80.,"y":0.})
	attached.slide.elements[0].scene.objects[1].parent="assembly"
	changed=attached.duplicate(true);changed.slide.elements[0].scene.objects[1].erase("parent")
	check(Document.compile(attached.slide.elements[0].scene).ok and Document.compile(changed.slide.elements[0].scene).ok,"Detachment counterexample retains valid object references")
	check(not Repair.scope_candidate(attached,changed,progression).ok,"Progression cannot detach measured geometry while retaining its IDs")
	var two_elements:=modeled.duplicate(true)
	var other: Dictionary=modeled.slide.elements[0].duplicate(true);other.id="b"
	two_elements.slide.elements.append(other)
	changed=two_elements.duplicate(true);changed.slide.elements.remove_at(0);changed.slide.beats[0].focus_ids=["b.arrow"];changed.slide.beats[0].reveal_ids=["b"];changed.slide.beats[0].animation_windows={"b":[0.,4.]}
	check(Slide.generated_input_error(changed.slide).is_empty() and Document.compile(changed.slide.elements[0].scene).ok,"Whole-element deletion also remains structurally renderable")
	check(not Repair.scope_candidate(two_elements,changed,progression).ok,"Removing an entire animation element cannot bypass physical-object preservation")
	# One legitimate scientific correction must not grant permission to freeze
	# unrelated physics in another element, or another object in the same scene.
	var scoped:=modeled.duplicate(true)
	var secondary: Dictionary=modeled.slide.elements[0].scene.objects[1].duplicate(true)
	secondary.id="secondary";secondary.x=600.;secondary.height=0.;secondary.bindings.width="50*current"
	secondary.quantity={"name":"current","channel":"vector_x","scale":100.,"unit":"A"}
	scoped.slide.elements[0].scene.objects.append(secondary)
	var correction: Array=[{"code":"graph_synchronization","element_id":"a","object_id":"secondary","permitted_properties":["bindings"]},{"code":"visual_progression","element_id":"a"}]
	changed=scoped.duplicate(true);changed.slide.elements[0].scene.objects[2].bindings.width="100*current"
	check(Repair.scope_candidate(scoped,changed,correction).ok,"A targeted scientific correction remains available alongside staging work")
	changed.slide.elements[0].scene.objects[1].bindings.width="0"
	check(not Repair.scope_candidate(scoped,changed,correction).ok,"A scientific issue cannot exempt unrelated objects from physical channel preservation")
	var scene_scoped:=two_elements.duplicate(true)
	scene_scoped.slide.elements[1].scene.objects.append(secondary)
	var other_correction: Array=[{"code":"graph_synchronization","element_id":"b","object_id":"secondary","permitted_properties":["bindings"]},{"code":"visual_progression","element_id":"a"}]
	changed=scene_scoped.duplicate(true);changed.slide.elements[1].scene.objects[2].bindings.width="100*current";changed.slide.elements[0].scene.objects[1].bindings.width="0"
	check(not Repair.scope_candidate(scene_scoped,changed,other_correction).ok,"A scientific issue in one element cannot authorize unrelated mathematics in another")
	var decorative:=modeled.duplicate(true)
	decorative.slide.elements[0].scene.objects.append({"id":"decoration","type":"circle","x":800.,"y":400.,"radius":5.})
	changed=decorative.duplicate(true);changed.slide.elements[0].scene.objects.pop_back()
	check(Repair.scope_candidate(decorative,changed,progression).ok,"Staging can still remove an independent unmodeled decorative object")

func _review_target_regressions(base: Dictionary) -> void:
	var source:=base.duplicate(true)
	source.slide.title="Correct a marker direction"
	source.slide.elements[0].scene={"version":2,"title":"Two independent motions","duration":4.,"parameters":{"pace":[.25,0.,1.]},"objects":[
		{"id":"path","type":"path","x":120.,"y":250.,"points":[[0.,0.],[600.,0.]],"stroke":4.},
		{"id":"moving","type":"circle","radius":18.,"follow":{"path":"path","progress":"t*pace"}},
		{"id":"other","type":"arrow","x":400.,"y":400.,"bindings":{"width":"60+20*sin(t)"}},
		{"id":"label","type":"text","text":"Marker direction","x":120.,"y":180.,"width":250.,"font":24.}]}
	source.slide.beats[0].narration="The marker moves along a path while the other arrow keeps changing."
	source.slide.beats[0].focus_ids=["a.moving"]
	var corrected:=source.duplicate(true);corrected.slide.elements[0].scene.objects[1].follow.progress="1-t*pace"
	check(Slide.generated_input_error(source.slide).is_empty() and Slide.generated_input_error(corrected.slide).is_empty() and Document.compile(source.slide.elements[0].scene).ok and Document.compile(corrected.slide.elements[0].scene).ok,"Review-routing regression retains complete valid original and corrected scenes")
	var player:=Playback.new();var reverse_player:=Playback.new()
	player.load_scene(source.slide.elements[0].scene);reverse_player.load_scene(corrected.slide.elements[0].scene)
	var start: float=player.object_pose(player.objects.moving).transform.origin.x
	var reverse_start: float=reverse_player.object_pose(reverse_player.objects.moving).transform.origin.x
	player.seek(4.);reverse_player.seek(4.)
	check(player.object_pose(player.objects.moving).transform.origin.x>start and reverse_player.object_pose(reverse_player.objects.moving).transform.origin.x<reverse_start,"The proposed follow correction actually reverses evaluated physical direction")
	var reason:="Marker moves in the wrong direction; reverse its path."
	var issues:=Repair.structured_issues([reason],source,"scene_1","review")
	check(issues.size()==1 and issues[0].code=="semantic_rejection" and str(issues[0].get("object_id","")).is_empty(),"Ordinary review nouns do not accidentally target a same-named object")
	check(Repair.scope_candidate(source,corrected,issues).ok,"Natural-language direction feedback permits correction of the follower rather than only the named path noun")
	for quoted in ["`moving`","\"moving\"","'moving'"]:
		issues=Repair.structured_issues([quoted+" moves in the wrong direction; reverse its path."],source,"scene_1","review")
		check(issues.size()==1 and issues[0].get("element_id")=="a" and issues[0].get("object_id")=="moving","A unique explicitly quoted review ID targets only its object: "+quoted)
		check(Repair.scope_candidate(source,corrected,issues).ok,"An explicitly identified object can receive its scientific direction correction: "+quoted)
	issues=Repair.structured_issues(["a.moving moves in the wrong direction; reverse its path."],source,"scene_1","review")
	check(issues.size()==1 and issues[0].get("element_id")=="a" and issues[0].get("object_id")=="moving","A qualified review ID does not additionally target an incidental path noun")
	var unrelated:=corrected.duplicate(true);unrelated.slide.elements[0].scene.objects[2].bindings.width="60"
	check(not Repair.scope_candidate(source,unrelated,issues).ok,"Explicitly targeted review feedback still cannot freeze another object's physical channel")
	var multiple:=source.duplicate(true);var second: Dictionary=source.slide.elements[0].duplicate(true);second.id="b";multiple.slide.elements.append(second)
	issues=Repair.structured_issues(["a.moving moves in the wrong direction; reverse its path."],multiple,"scene_1","review")
	corrected=multiple.duplicate(true);corrected.slide.elements[0].scene.objects[1].follow.progress="1-t*pace"
	check(issues.size()==1 and issues[0].get("element_id")=="a" and Repair.scope_candidate(multiple,corrected,issues).ok,"A qualified review ID remains unambiguous when another element reuses the object name")
	corrected.slide.elements[1].scene.objects[1].follow.progress="0"
	check(not Repair.scope_candidate(multiple,corrected,issues).ok,"Explicit review targeting cannot exempt a same-named object in another element")
	issues=Repair.structured_issues(["`moving` moves in the wrong direction; reverse its path."],multiple,"scene_1","review")
	check(issues.size()==1 and str(issues[0].get("object_id","")).is_empty(),"An ambiguous quoted ID does not invent a specific object target")
	issues=Repair.structured_issues(["extraa.moving and a.moving_extra describe the wrong direction along the path."],source,"scene_1","review")
	check(issues.size()==1 and str(issues[0].get("object_id","")).is_empty(),"Qualified review IDs require exact token boundaries")
	issues=Repair.structured_issues(["path: curve points are invalid."],source,"scene_1")
	check(issues.size()==1 and issues[0].code=="curve_representation" and issues[0].get("object_id")=="path","Structural compiler issue matching retains its existing object parsing")
	var invalid_type:=source.duplicate(true);invalid_type.slide.elements[0].scene.objects[0].type="invalid"
	var compiler_error:=Document.compile(invalid_type.slide.elements[0].scene)
	issues=Repair.structured_issues([compiler_error.error],invalid_type,"scene_1")
	check(not compiler_error.ok and issues.size()==1 and issues[0].get("object_id")=="path" and Repair.scope_candidate(invalid_type,source,issues).ok,"A reported unsupported type can be corrected while preserving its referenced geometry")
	corrected=source.duplicate(true);corrected.slide.elements[0].scene.objects[0].points=[[0.,0.],[500.,0.]]
	check(not Repair.scope_candidate(invalid_type,corrected,issues).ok,"An invalid-type correction cannot also change the referenced path geometry")
	corrected=source.duplicate(true);corrected.slide.elements[0].scene.objects[1].follow.progress="0"
	check(not Repair.scope_candidate(invalid_type,corrected,issues).ok,"An invalid-type correction cannot freeze an unrelated follower")
	corrected=source.duplicate(true);corrected.slide.elements[0].scene.objects[0].type="line"
	check(not Repair.scope_candidate(source,corrected,issues).ok,"A stale unsupported-type issue cannot authorize replacing an already valid physical kind")
	check(not Repair.scope_candidate(invalid_type,source,[{"code":"visual_progression","element_id":"a"}]).ok,"The unsupported-type exemption requires its exact structural issue")
