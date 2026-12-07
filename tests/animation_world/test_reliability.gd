extends SceneTree
## Deterministic provider simulation exercises scheduling and admission, while
## the fixture replays below retain the user's exact original provider output.
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Repair=preload("res://scripts/campus/academics/animation_world_repair.gd")
const Storyboard=preload("res://scripts/campus/academics/animation_world_storyboard.gd")
const Ledger=preload("res://scripts/campus/academics/animation_world_ledger.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const PresentationGeneration=preload("res://scripts/campus/academics/presentation_generation.gd")
var failures: Array[String]=[]
var checks:=0
var replay_results: Array=[]

class Provider extends Node:
	var first_valid:=false
	var reject_last:=false
	var dependent_last:=false
	var revise_first:=false
	var reject_overall:=false
	var calls: Array=[]
	var scene_calls: Dictionary={}
	const LINES:=["The first marker moves along a fixed track. Its distance from the starting point grows.","The second marker moves along another track. The track stays still while the marker changes position.","The last marker moves from left to right. A fixed line makes the movement easy to compare."]
	func respond_lecture_content(prompt: String,_timeout: float,_limit: int,purpose: String,_guard: Callable) -> Dictionary:
		var context: Variant=JSON.parse_string(prompt.substr(prompt.rfind("\n")+1))
		calls.append({"purpose":purpose,"context":context})
		if context is Array:
			var decisions: Array=[]
			for item in context:
				var valid:=not (reject_last and str(item.get("narration","")).begins_with("The last marker"))
				if reject_overall and str(item.id).begins_with("scene_"):valid=false
				var decision: Dictionary={"id":item.id,"valid":valid,"reason":"Controlled test review; not live factual verification."}
				if item.get("slide",{}).has("elements"):
					var required: Array=item.get("animation_world_story_context",{}).get("required_relationships",[])
					decision.checks=[]
					for relation in required if not required.is_empty() else ["Marker follows its fixed track"]:
						decision.checks.append({"relationship":relation,"objects":["motion.marker","motion.track"],"evidence":"The authored fixture keeps a circular marker on the fixed horizontal path and changes its path progress with scene time.","source":"source_spec"})
				if revise_first and str(item.get("narration","")).begins_with("The first marker"):
					decision.valid=false
					decision.reason="This generated description needs a clearer meaning."
					decision.corrected_narration="The bright marker moves along a fixed track. Its distance from the starting point grows."
				decisions.append(decision)
			return {"ok":true,"text":JSON.stringify({"decisions":decisions})}
		if context is Dictionary and context.has("requirements"):
			var narration:=str(context.animation_world_text)
			var index:=int(context.get("animation_world_story_context",{}).get("index",1))
			scene_calls[str(index)]=int(scene_calls.get(str(index),0))+1
			var item:=illustration(narration)
			if index==1 and not first_valid:item.slide.elements[0].scene.objects[0].type="unsupported"
			return {"ok":true,"text":JSON.stringify({"minisegments":[item]})}
		var scenes: Array=[]
		for index in 3:
			scenes.append({"narration":LINES[index],"goal":"Demonstrate marker "+str(index+1),"objectives":["movement "+str(index+1)],"required_relationships":["marker follows track"],"dependencies":["scene_1"] if dependent_last and index==2 else [],"intent":"process"})
		return {"ok":true,"text":JSON.stringify({"title":"Independent movements","narration":" ".join(LINES),"visual_complexity":"complex","learning_plan":{"learning_objective":"Compare independent movement","shared_visuals":"same scale and bright marker","scenes":scenes}})}
	func illustration(narration: String) -> Dictionary:
		var split:=narration.find(". ")
		var first:=narration.substr(0,split+1) if split>=0 else narration
		var second:=narration.substr(split+2) if split>=0 else ""
		var beats: Array=[{"id":"show","narration":first,"stage":0,"reveal_ids":["motion"],"focus_ids":["motion.marker"],"intent":"process"}]
		if not second.is_empty():beats.append({"id":"explain","narration":second,"stage":0,"reveal_ids":[],"focus_ids":["motion.track"],"intent":"process"})
		return {"method":"brief_explanation","purpose":"Explain movement against a fixed track.","concept_ids":["animation_world_text"],"slide":{"title":"Marker movement","elements":[{"id":"motion","kind":"animation","stage":0,"scene":{"version":2,"title":"A moving marker","duration":8.,"objects":[{"id":"track","type":"path","x":170.,"y":270.,"points":[[0.,0.],[550.,0.]],"color":"82c8dc","stroke":4.},{"id":"marker","type":"circle","radius":18.,"color":"46dfc1","fill":"46dfc1","follow":{"path":"track","progress":"t/8"}},{"id":"label","type":"text","text":"Position","x":170.,"y":220.,"width":200.,"font":24.,"color":"e2edf4"}]}}],"beats":beats}}

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func fixture(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/recorded_failures/"+name+".json"))

func reply(source: Dictionary,index: int,effective: bool=false) -> Dictionary:
	for request in source.requests:
		if int(request.index)!=index:continue
		var key: String=str(request.get("effective_response_text_ref" if effective else "response_text_ref",""))
		if not source.payloads.has(key):return {}
		var parsed: Variant=JSON.parse_string(source.payloads[key])
		return parsed if parsed is Dictionary else {}
	return {}

func replay_all_requests(source: Dictionary,name: String) -> void:
	var current: Dictionary={}
	var results: Array=[]
	for request: Dictionary in source.requests:
		var row: Dictionary={"request":request.id,"scene":request.get("scene_index",0),"purpose":request.purpose,"historical_elapsed_ms":request.get("elapsed_ms",0),"historical_cost_usd":request.get("cost_estimate_usd",0.),"provenance":"recorded provider response; no live AI"}
		var reference:=str(request.get("response_text_ref",""))
		if reference.is_empty() or str(source.payloads.get(reference,"")).is_empty():
			row.status="recorded_transport_failure_or_empty_response";results.append(row);continue
		var parsed: Variant=JSON.parse_string(source.payloads[reference])
		check(parsed is Dictionary,name+" request "+str(request.index)+": exact recorded JSON decodes")
		if not parsed is Dictionary:row.status="recorded_invalid_json";results.append(row);continue
		if request.purpose!="segment_plan":
			row.status="recorded_review" if request.purpose=="segment_review" else "recorded_planning"
			results.append(row);continue
		if parsed.has("minisegments") and parsed.minisegments is Array and parsed.minisegments.size()==1:current=parsed.minisegments[0].duplicate(true)
		elif parsed.has("animation_world_patch"):
			var historical_patch:=Repair.apply_patch(current,parsed.animation_world_patch)
			row.historical_patch_applied=not historical_patch.is_empty()
			if not historical_patch.is_empty():current=historical_patch
			# The old host retained effective JSON as a string. It is the
			# authoritative reconstruction even when nested summaries lost data.
		if request.has("effective_response_text_ref"):
			var effective: Variant=JSON.parse_string(source.payloads[request.effective_response_text_ref])
			if effective is Dictionary and effective.get("minisegments") is Array and effective.minisegments.size()==1:current=effective.minisegments[0].duplicate(true)
		if current.is_empty():row.status="recorded_unresolved_draft";results.append(row);continue
		var original:=JSON.stringify(current)
		var candidate:=current.duplicate(true)
		row.local_repairs=Repair.local_formatting(candidate)
		row.structural=[];row.remaining_quality=[]
		for element in candidate.get("slide",{}).get("elements",[]):
			if element.get("kind")!="animation":continue
			var checked:=Document.compile(element.scene)
			row.structural.append({"element":element.id,"ok":checked.get("ok",false),"errors":checked.get("errors",[checked.get("error","")]) if not checked.get("ok",false) else []})
			if checked.get("ok",false):
				var quality:=Document.quality_report(element.scene)
				row.remaining_quality.append({"element":element.id,"ok":quality.get("ok",false),"issues":quality.get("issues",[])})
		row.status="replayed_exact_candidate"
		row.educational_approval="not_established_by_recorded_compiler_replay"
		check(JSON.stringify(current)==original,name+" request "+str(request.index)+": replay never mutates recorded candidate")
		results.append(row)
	replay_results.append({"fixture":name,"request_count":source.requests.size(),"processed_count":results.size(),"attempts":results})
	check(results.size()==source.requests.size(),name+": every recorded request has an explicit replay outcome")

func run() -> void:
	create_timer(100.).timeout.connect(func():push_error("Reliability regression timed out");quit(1))
	var deep: Dictionary={"tracks":[[0.,0.],[8.,1.]],"points":Array(range(700)),"raw_response":"exact source ".repeat(8000)}
	for depth in 18:deep={"source":deep}
	var preserved: Variant=Generation.safe_diagnostics(deep)
	check(JSON.stringify(preserved)==JSON.stringify(deep),"Evidence preserves deep tracks, arrays over 512 and strings over 80000 characters exactly")
	var excessive: Dictionary={"value":1}
	for depth in 55:excessive={"source":excessive}
	var bounded: Dictionary=Generation.safe_diagnostics(excessive)
	check(not bounded.get("diagnostic_omissions",[]).is_empty(),"Evidence structure budget produces explicit omission metadata")
	var protected: Dictionary=Generation.safe_diagnostics({"response_text":'{"api_key":"fixture-private-credential","access_token":"fixture-access-token","password":"fixture-passphrase","useful":"keep this evidence"}'})
	check(not ["fixture-private-credential","fixture-access-token","fixture-passphrase"].any(func(secret):return secret in str(protected.response_text)) and "keep this evidence" in str(protected.response_text),"Raw JSON credential strings are redacted without losing unrelated evidence")
	for name in ["series_rlc","tennis_topspin","rolling_cycloid","induction_motor"]:
		var source:=fixture(name)
		replay_all_requests(source,name)
		check(source.provenance.kind=="actual_user_debug_report" and source.requests.size()>0,name+": retains actual provider provenance")
		for hash_id in source.payloads:
			check(str(source.payloads[hash_id]).sha256_text()==str(hash_id).trim_prefix("sha256:"),name+": payload hash matches exact retained content")
		var original:=reply(source,3)
		var item: Dictionary=original.minisegments[0].duplicate(true)
		var baseline:=JSON.stringify(original)
		var repairs:=Repair.local_formatting(item)
		for element in item.slide.elements:
			if element.get("kind")!="animation":continue
			var compiled:=Document.compile(element.scene)
			check(compiled.get("ok",false),name+": original initial scene compiles after bounded schema/format repair: "+str(compiled.get("errors",compiled.get("error",""))))
		check(JSON.stringify(original)==baseline,name+": original rejected provider draft stays immutable")
		if name=="rolling_cycloid":
			var tire: Array=item.slide.elements[0].scene.objects.filter(func(object):return object.id=="tire")
			check(tire.size()==1 and tire[0].has("outline_color") and tire[0].color==original.minisegments[0].slide.elements[0].scene.objects.filter(func(object):return object.id=="tire")[0].color,"Dark tire keeps original material and gains a readable outline")
			check(item.slide.elements[0].scene.objects.size()==original.minisegments[0].slide.elements[0].scene.objects.size(),"Local tire repair adds no unrelated arrows or labels")
			var issues:=Repair.structured_issues(["tire.color: Artwork needs readable ink on dark stage."],original.minisegments[0],"scene_1")
			var patch: Array=reply(source,4).animation_world_patch
			var scoped:=Repair.scope_patch(original.minisegments[0],patch,issues)
			check(not scoped.ok and scoped.code=="repair_scope","Historical cycloid color repair cannot add later-scene geometry")
			check(scoped.get("candidate",{})==Repair.apply_patch(original.minisegments[0],patch),"Rejected historical patch retains its exact attempted candidate for replay")
			check(JSON.stringify(original)==baseline,"Rejected historical repair is transactional")
		if name=="tennis_topspin":
			check(item.slide.beats[0].animation_windows.shot==[0.,0.] and item.slide.beats[0].intent=="introduce","Actual stationary tennis introduction becomes a local inspection hold")
		if name=="induction_motor":
			check(not repairs.is_empty(),"Historical motor curve aliases repaired locally")
			var issues:=Repair.structured_issues(["traceA.curve: spline requires curve points."],original.minisegments[0],"scene_1")
			check(not Repair.scope_patch(original.minisegments[0],reply(source,5).animation_world_patch,issues).ok,"Historical curve repair cannot add rotor-field geometry")
		if name=="series_rlc":
			var audit:=Storyboard.audit(Slide.normalize_generated(item.slide))
			check(not audit.errors.any(func(error):return "too much text at once" in str(error)),"Six short RLC labels do not fail a label-count quota")
			check(audit.findings.any(func(finding):return finding.code=="small_plot_area" and finding.severity=="warning"),"Actual RLC tiny plot is reported as layout evidence without changing scientific ranges")
	var six_labels: Dictionary={"version":2,"title":"Six component labels","duration":6.,"objects":[{"id":"body","type":"circle","x":480.,"y":260.,"radius":80.,"color":"82c8dc"}]}
	for i in 6:six_labels.objects.append({"id":"label"+str(i),"type":"text","text":["Source","R","L","C","Voltage","Current"][i],"x":80.+float(i%3)*300.,"y":130.+float(i/3)*280.,"font":24.,"width":150.,"color":"e2edf4"})
	check(Storyboard.audit({"elements":[{"id":"circuit","kind":"animation","scene":six_labels}],"beats":[]}).ok,"Font-aware readability accepts six well-separated necessary labels")
	var static_spec: Dictionary={"elements":[{"id":"subject","kind":"animation","scene":six_labels}],"beats":[{"id":"intro","narration":"These are the parts of the circuit.","stage":0,"reveal_ids":["subject"],"intent":"name_parts","animation_windows":{"subject":[0.,4.]}}]}
	check(Storyboard.audit(static_spec).ok,"Explicit stationary parts introduction is a legitimate demonstration")
	static_spec.beats[0].intent="process"
	check(not Storyboard.audit(static_spec).ok,"Required physical process still fails when nothing moves")
	# Use real font metrics to make a small overlap independent of platform.
	var spacing:=ThemeDB.fallback_font.get_height(25)-3.
	var label_scene: Dictionary={"version":2,"title":"Independent labels","duration":6.,"objects":[
		{"id":"shape","type":"circle","x":700.,"y":280.,"radius":40.,"color":"82c8dc"},
		{"id":"lower","type":"text","text":"Lower label","x":120.,"y":490.,"font":25.,"width":250.,"color":"e2edf4"},
		{"id":"upper","type":"text","text":"Upper label","x":120.,"y":490.-spacing,"font":25.,"width":250.,"color":"e2edf4"},
		{"id":"later","type":"text","text":"Later label","x":450.,"y":330.,"font":25.,"width":250.,"color":"e2edf4","start":3.},
		{"id":"earlier","type":"text","text":"Earlier label","x":450.,"y":330.,"font":25.,"width":250.,"color":"e2edf4","end":3.}
	]}
	check(not Document.quality_report(label_scene).ok,"Actual font metrics reproduce the reversed-order label overlap")
	var label_before:=label_scene.duplicate(true)
	var label_item: Dictionary={"slide":{"elements":[{"id":"demo","kind":"animation","scene":label_scene}]}}
	var label_repairs:=Repair.local_formatting(label_item)
	var label_after: Dictionary=label_item.slide.elements[0].scene
	check(not label_repairs.is_empty() and Document.quality_report(label_after).ok,"Small overlap is repaired in either vertical direction")
	check(label_after.objects[0]==label_before.objects[0],"Label repair preserves unrelated geometry")
	check(label_after.objects[1].y==label_before.objects[1].y and float(label_after.objects[2].y)<float(label_before.objects[2].y),"When moving down would clip the bottom edge, the upper label moves up instead")
	check(label_after.objects[3]==label_before.objects[3] and label_after.objects[4]==label_before.objects[4],"Labels used in disjoint time intervals keep their positions")
	check(absf(float(label_after.objects[1].y)-float(label_before.objects[1].y))+absf(float(label_after.objects[2].y)-float(label_before.objects[2].y))<=12.,"Minor overlap repair is bounded")
	check(Repair.local_formatting(label_item).is_empty(),"Repaired label layout is idempotent")
	var provider:=Provider.new();root.add_child(provider)
	var shared:=provider.illustration(Provider.LINES[0])
	var scoped_base:=shared.duplicate(true)
	scoped_base.slide.elements.append({"id":"meaning","kind":"equation","stage":0,"text":"distance = speed × time"})
	var stroke_base:=shared.duplicate(true)
	stroke_base.slide.elements[0].scene.objects[0].stroke="#ffc671"
	var stroke_error: String="p1_a3_m1: Presentation: Animation motion: Object track.stroke needs a finite numeric value; stroke is width, color is ink."
	var stroke_issues:=Repair.structured_issues([stroke_error],stroke_base,"scene_1")
	check(stroke_issues.size()==1 and stroke_issues[0].code=="numeric_property_type" and stroke_issues[0].property=="stroke" and stroke_issues[0].actual=={"stroke":"#ffc671"} and stroke_issues[0].permitted_properties==["stroke"],"Exact reported stroke error is not misclassified as color contrast")
	var stroke_fixed:=Repair.scope_patch(stroke_base,[{"op":"update_object","element":"motion","id":"track","set":{"stroke":4.}}],stroke_issues)
	check(stroke_fixed.get("ok",false) and stroke_fixed.get("changed_fields",[])==["motion.track.stroke"],"Correct numeric stroke patch passes the restrictive repair scope without mixed-type comparison failure")
	check(stroke_base.slide.elements[0].scene.objects[0].stroke=="#ffc671","Numeric patch preserves the exact rejected draft")
	# Mixed types are normal in a repair of malformed model data. Compare
	# nested JSON structurally and preserve the distinction between null,
	# missing, booleans, numeric values and strings.
	check(Repair._same_value({"nested":[{"stroke":4,"bindings":{"x":"t"}}]},{"nested":[{"bindings":{"x":"t"},"stroke":4.}]}),"Equal nested JSON tolerates key order and integer/float representation")
	check(not Repair._same_value({"nested":[{"stroke":"4"}]},{"nested":[{"stroke":4.}]}),"Nested numeric/string changes are detected safely")
	check(not Repair._same_value({"nested":[true]},{"nested":[1]}) and not Repair._same_value({"nested":[null]},{"nested":[[]]}),"Boolean and null remain distinct from numeric and container types")
	check(not Repair._same_value({"x":4.},{"x":4.0000000001}),"Scientific numeric changes are compared exactly, not approximately")
	check(not Repair._same_field({"stroke":null},{},"stroke") and Repair._same_field({},{},"stroke"),"Absent fields and explicit null are distinguished")
	check(Repair._different_fields({"a":"bad","b":{"x":[null]},"c":4},{"a":4.,"b":{"x":[3]},"c":4.})==["a","b"],"Metadata diff handles different types recursively")
	var bad_id_patch: Array=[{"op":"replace_object","element":"motion","id":"track","value":{"id":123,"type":"path"}}]
	check(Repair.apply_patch(stroke_base,bad_id_patch).is_empty(),"Malformed replacement ID fails safely before comparison")
	var bad_beat: Dictionary=stroke_base.slide.beats[0].duplicate(true);bad_beat.narration=123
	check(Repair.apply_patch(stroke_base,[{"op":"replace_beat","id":bad_beat.id,"value":bad_beat}]).is_empty(),"Non-string replacement narration fails safely")
	var wrong_scene_type:=stroke_base.duplicate(true)
	wrong_scene_type.slide.elements[0].scene.duration="8"
	check(not Repair.scope_candidate(stroke_base,wrong_scene_type,stroke_issues).get("ok",false),"Invalid unrelated scene scalar cannot crash the comparison or escape scope")
	var wrong_nested:=stroke_base.duplicate(true)
	wrong_nested.slide.elements[0].scene.objects[0].points=[[0.,0.],["not numeric",0.]]
	check(not Repair.scope_candidate(stroke_base,wrong_nested,stroke_issues).get("ok",false),"Invalid nested geometry is rejected safely without altering the draft")
	check(not Repair.scope_patch(stroke_base,[{"op":"update_object","element":"motion","id":"track","set":{"color":"ffc671"}}],stroke_issues).ok,"Color-only patch cannot pretend to resolve numeric stroke")
	check(not Repair.scope_patch(stroke_base,[{"op":"update_object","element":"motion","id":"track","set":{"stroke":"still not numeric"}}],stroke_issues).ok,"Changed but still invalid stroke cannot consume a successful repair receipt")
	check(not Repair.scope_patch(stroke_base,[{"op":"update_object","element":"motion","id":"track","set":{"stroke":4.,"x":200.}}],stroke_issues).ok,"Numeric repair cannot change unrelated wire geometry")
	var other_numeric:=Repair.structured_issues(["Presentation: Animation motion: Object track.x needs a finite numeric value; stroke is width, color is ink."],stroke_base,"scene_1")
	check(other_numeric.size()==1 and other_numeric[0].permitted_properties==["x"],"Explanatory stroke/color suffix does not hijack other numeric errors")
	# User's 2026-12-07 failed AC composition, original provider content
	# only. This tests structural recovery, not scientific approval.
	var recorded: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/ac_alias_recorded.json"))
	var ac_draft: Dictionary=recorded.minisegments[0].duplicate(true)
	var ac_before: Dictionary=ac_draft.duplicate(true)
	var ac_repairs:=Repair.local_formatting(ac_draft)
	check(ac_repairs.any(func(note):return "intrinsic_arrowhead" in note) and ac_repairs.any(func(note):return "cursor_formula_alias" in note),"Recorded AC authoring aliases repaired together before spending a retry")
	var ac_normalized:=Slide.normalize_generated(ac_draft.slide)
	ac_normalized.prepared_direct=true
	var ac_scene: Dictionary=ac_normalized.elements[0].scene
	var ac_compiled:=Document.compile(ac_scene)
	check(ac_compiled.get("ok",false),"Recorded AC scene compiles after lossless alias normalization: "+str(ac_compiled.get("error","")))
	var ac_objects: Dictionary={}
	for object in ac_scene.objects:ac_objects[object.id]=object
	check(ac_objects.conv_left.type=="arrow" and ac_objects.conv_left.width==-100 and ac_objects.conv_left.x==305 and not ac_objects.conv_left.has("arrowhead") and ac_objects.conv_right.type=="arrow" and ac_objects.conv_right.width==100,"Keep both signed arrows at their original positions, not a shifted path replacement")
	check(ac_objects.graph.get("bindings",{}).get("cursor")=="fmod(sim_t,1)" and not ac_objects.graph.has("cursor"),"Exact graph cursor formula retained instead of freezing at zero")
	check(ac_normalized.beats[4].focus_ids.has("ac.graph") and ac_normalized.beats[5].focus_ids.count("ac.graph")==1 and not JSON.stringify(ac_normalized.beats).contains("ac.graph.curve"),"Graph focus alias resolved and duplicate graph focus removed")
	var ac_presentation:=Slide.compile(ac_normalized,0)
	check(ac_presentation.get("ok",false),"Original complete AC presentation reaches structural admission: "+str(ac_presentation.get("errors",[])))
	check(ac_before==recorded.minisegments[0],"Original fixture stays immutable")
	check(ac_normalized.beats.map(func(beat):return beat.narration)==ac_before.slide.beats.map(func(beat):return beat.narration),"No narration rewritten during structural repair")
	var invalid_reference:=ac_normalized.duplicate(true)
	invalid_reference.beats[4].focus_ids=["ac.conv_left.curve"]
	check(Slide.normalize_generated(invalid_reference).beats[4].focus_ids==["ac.conv_left.curve"],"Do not map a nonexistent non-graph child")
	var ref_issues:=Repair.structured_issues(["p1_a3_m1: Presentation: Missing narration-referenced object: ac.graph.curve"],ac_before,"scene_1")
	check(ref_issues.size()==1 and ref_issues[0].code=="reference_invalid" and "update_beat" in ref_issues[0].permitted_operations,"Missing curve reference is not misclassified as curve geometry")
	var conflict_draft:=ac_before.duplicate(true)
	conflict_draft.slide.elements[0].scene.objects[20].bindings={"cursor":"sim_t","alpha":"1"}
	var cursor_issues:=Repair.structured_issues(["Presentation: Animation ac: Object graph.cursor needs a finite numeric value; stroke is width, color is ink."],conflict_draft,"scene_1")
	check(cursor_issues.size()==1 and cursor_issues[0].code=="cursor_binding","Conflicting cursor definitions have a motion-preserving repair scope")
	check(Repair.scope_patch(conflict_draft,[{"op":"update_object","element":"ac","id":"graph","set":{"bindings":{"cursor":"fmod(sim_t,1)","alpha":"1"}},"unset":["cursor"]}],cursor_issues).get("ok",false),"Correct conflicting cursor using a binding without changing other channels")
	check(not Repair.scope_patch(conflict_draft,[{"op":"update_object","element":"ac","id":"graph","set":{"cursor":0,"bindings":{"alpha":"1"}}}],cursor_issues).get("ok",false),"Do not accept a repair that freezes the intended moving cursor")
	check(not Repair.scope_patch(conflict_draft,[{"op":"update_object","element":"ac","id":"graph","set":{"bindings":{"cursor":"fmod(sim_t,1)","alpha":"0"}},"unset":["cursor"]}],cursor_issues).get("ok",false),"Cursor repair cannot change unrelated opacity")
	var conflict_model:=ac_before.duplicate(true)
	var conflict_scene: Dictionary=conflict_model.slide.elements[0].scene
	conflict_scene.title="Capacitor charging"
	conflict_scene.derived={"tau":{"expression":"1","unit":"s","meaning":"charging time constant"}}
	var model_issues:=Repair.structured_issues(["Presentation: Animation ac: Capacitor charging / derived.tau: Derived names must be unique and cannot shadow parameters or reserved names."],conflict_model,"scene_1")
	check(model_issues.size()==1 and model_issues[0].code=="model_name_conflict" and model_issues[0].object_id=="" and model_issues[0].property=="derived.tau","Reserved-name errors identify the scene model rather than an unrelated drawing")
	var rename_only: Array=[{"op":"update_scene","element":"ac","id":"scene","set":{"derived":{"rc_tau":{"expression":"1","unit":"s","meaning":"charging time constant"}}}}]
	check(not Repair.scope_patch(conflict_model,rename_only,model_issues).get("ok",false),"Incomplete rename with residual reserved-constant references cannot pass repair scope")
	var color_issues:=Repair.structured_issues(["marker.color needs readable ink."],scoped_base,"scene_1")
	var wrong_equation:=scoped_base.duplicate(true)
	wrong_equation.slide.elements[1].text="distance = speed / time"
	check(not Repair.scope_candidate(scoped_base,wrong_equation,color_issues).ok,"Narrow color repair cannot change unrelated scientific text elements")
	var wrong_metadata:=scoped_base.duplicate(true)
	wrong_metadata.slide.title="A different scientific subject"
	check(not Repair.scope_candidate(scoped_base,wrong_metadata,color_issues).ok,"Narrow property repair preserves slide metadata")
	var malformed_candidate:=shared.duplicate(true)
	malformed_candidate.slide.elements[0].scene.objects="invalid array"
	check(not Repair.scope_candidate(shared,malformed_candidate,[]).ok,"Malformed full replacement is safely rejected before diff traversal")
	var malformed_id:=shared.duplicate(true)
	malformed_id.slide.elements[0].scene.objects[0].id="[invalid regex("
	check(not Repair.structured_issues(["Invalid object identifier."],malformed_id).is_empty(),"Malformed generated IDs cannot break validation issue matching")
	check(Repair.structured_issues(["The voltage label has the wrong meaning."],shared,"scene_1","review")[0].code=="semantic_rejection","Wrong label meaning is a semantic correction, not a layout-only repair")
	shared.narration=Provider.LINES[0]
	var shared_scene: Dictionary=shared.slide.elements[0].scene
	shared_scene.derived={"elapsed":"sim_t","offset":{"expression":"200+20*elapsed"}}
	shared_scene.objects[1].erase("follow")
	shared_scene.objects[1].bindings={"x":"offset","y":"270"}
	var shared_document:=Slide.compile(Slide.normalize_generated(shared.slide),0)
	var shared_stage:=Generation.stage_for_text(Provider.LINES[0],"derived-regression")
	shared_stage.trusted_facts[0].animation_world_motion_required=true
	check(shared_document.get("ok",false),"Shared derived motion compiles as a complete presentation")
	var shared_quality:=PresentationGeneration.quality(shared_document,shared_stage,shared)
	check(shared_quality.ok and shared_quality.meaningful_commands>0,"Motion gate follows nested shared-model time dependencies used by geometry")
	shared_scene.parameters={"position":[0.,0.,5.]};shared_scene.derived={"offset":"200+20*position"}
	check(PresentationGeneration._scene_motion(shared_scene).parameters.has("position"),"Parameter-driven shared model is recognized through its derived quantity")
	shared_scene.objects[1].bindings={"x":"200","y":"270"};shared_scene.derived={"unused":"sim_t"}
	check(not PresentationGeneration._scene_motion(shared_scene).temporal,"Unused shared time calculation does not falsely establish visible motion")
	var partial: Dictionary=await Generation.generate(provider,"Show three independent movements and compare them.","topic",Callable(),Callable(),{"animation_length_mode":"detailed"})
	check(not partial.ok and partial.diagnostics.coverage.planned==3 and partial.diagnostics.coverage.approved==2 and partial.get("partial_preview",false),"Failure in first scene preserves and composes independent later scenes")
	check(partial.diagnostics.scene_ledger.size()==3 and partial.preview_items.map(func(item):return str(item.scene_id))==["scene_2","scene_3"],"Complete ledger and stable scene IDs preserve missing first-scene gap")
	check(provider.scene_calls.get("1",0)<=2,"Repeated identical invalid draft stops automatic repair early")
	var preserved_second:=JSON.stringify(partial.session_state.approved_items.scene_2.slide)
	var second_calls:=int(provider.scene_calls.get("2",0));var third_calls:=int(provider.scene_calls.get("3",0))
	provider.first_valid=true
	var retried: Dictionary=await Generation.retry_scene(provider,partial,"scene_1")
	check(retried.get("ok",false) and retried.run_id==partial.run_id,"Manual targeted retry recovers the same generation session")
	check(provider.scene_calls.get("2",0)==second_calls and provider.scene_calls.get("3",0)==third_calls and JSON.stringify(retried.session_state.approved_items.scene_2.slide)==preserved_second,"Targeted retry preserves approved scenes without regeneration")
	check(retried.diagnostics.coverage.fully_approved and retried.diagnostics.overall_review.ok,"Overall coverage review runs before approving assembled story")
	provider.queue_free();await process_frame
	var rejected_provider:=Provider.new();root.add_child(rejected_provider);rejected_provider.first_valid=true;rejected_provider.reject_last=true
	var rejected: Dictionary=await Generation.generate(rejected_provider,"Show three independent movements and compare them.","topic",Callable(),Callable(),{"animation_length_mode":"detailed"})
	check(not rejected.ok and rejected.diagnostics.completion_status=="unvalidated" and not rejected.partial_preview and rejected.preview_items.size()==3,"Complete unvalidated story differs from a partial story")
	check(rejected.preview_items.all(func(item):return item.preview_only and item.completion_requirements.is_empty()),"Unvalidated playback never awards classroom credit")
	rejected_provider.queue_free();await process_frame
	var overall_provider:=Provider.new();root.add_child(overall_provider);overall_provider.first_valid=true;overall_provider.reject_overall=true
	var overall_failed: Dictionary=await Generation.generate(overall_provider,"Show three independent movements and compare them.","topic",Callable(),Callable(),{"animation_length_mode":"detailed"})
	check(not overall_failed.ok and overall_failed.playable_preview and overall_failed.diagnostics.coverage.approved==3 and not overall_failed.diagnostics.overall_review.ok,"Final coverage rejection preserves individually approved scenes")
	var overall_calls:=overall_provider.scene_calls.duplicate(true)
	var requests_before: int=overall_failed.diagnostics.requests.size()
	overall_provider.reject_overall=false
	var overall_retried: Dictionary=await Generation.retry_scene(overall_provider,overall_failed,"overall_review")
	check(overall_retried.ok and overall_provider.scene_calls==overall_calls and overall_retried.diagnostics.requests.size()==requests_before+1,"Retrying only the final coverage review preserves all scene compositions")
	overall_provider.queue_free();await process_frame
	var blocked_provider:=Provider.new();root.add_child(blocked_provider);blocked_provider.dependent_last=true
	var blocked: Dictionary=await Generation.generate(blocked_provider,"Show dependent and independent movements.","topic",Callable(),Callable(),{"animation_length_mode":"detailed"})
	check(blocked.diagnostics.scene_ledger[2].status=="blocked_by_dependency" and not blocked_provider.scene_calls.has("3"),"Dependent scene cannot rely on a rejected prerequisite")
	blocked_provider.queue_free();await process_frame
	var revision_provider:=Provider.new();root.add_child(revision_provider);revision_provider.first_valid=true;revision_provider.revise_first=true
	var revised: Dictionary=await Generation.generate(revision_provider,"Show three independent movements and compare them.","topic",Callable(),Callable(),{"animation_length_mode":"detailed"})
	check(revised.get("ok",false) and revised.diagnostics.get("narration_revisions",[]).size()==1 and revised.minisegments[0].narration.begins_with("The bright marker"),"Meaningful topic narration correction rebuilds and revalidates the affected scene")
	if revised.get("ok",false):check(revised.minisegments[0].slide_document.narration==revised.minisegments[0].narration,"Revised narration and subtitle/speech source agree exactly")
	var exact: Dictionary=await Generation.generate(revision_provider,Provider.LINES[0],"segment")
	check(not exact.ok and exact.narration==Provider.LINES[0] and exact.diagnostics.get("narration_revisions",[]).is_empty(),"Exact-script mode never applies provider wording corrections")
	revision_provider.queue_free();await process_frame;await process_frame
	var output:=OS.get_environment("LABVOLT_ANIMATION_TEST_OUTPUT")
	var report_path: String="user://animation_world_recorded_replay.json" if output.is_empty() else output.path_join("recorded-replay.json")
	var file:=FileAccess.open(report_path,FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify({"evidence":"Exact recorded provider responses, deterministic compiler/repair replay. No new AI approval or latency claim.","results":replay_results},"\t"));file.close()
	print("ANIMATION_WORLD_RELIABILITY ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
