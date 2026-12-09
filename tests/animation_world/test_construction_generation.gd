extends SceneTree
## Complete production authoring path against an authored loopback provider.
## These tests establish integration, not live model judgment or voice quality.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Repair=preload("res://scripts/campus/academics/animation_world_repair.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Construction=preload("res://scripts/procedural_animation/construction.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func fixture_item(data: Dictionary) -> Dictionary:
	return {"method":"brief_explanation","purpose":"Observe connected custom geometry throughout its rotation.","concept_ids":["animation_world_text"],"slide":{"title":"A custom wheel","elements":[{"id":"motion","kind":"animation","stage":0,"scene":data.scene.duplicate(true)}],"beats":[{"id":"b1","narration":data.narration,"stage":0,"focus_ids":["motion.rotor"],"reveal_ids":["motion"]}]}}

func local_contract(data: Dictionary) -> void:
	var original: String=JSON.stringify(data)
	var item:=fixture_item(data)
	var receipts: Dictionary={}
	var normalized:=Slide.normalize_generated(item.slide,receipts)
	check(receipts.has("motion") and receipts.motion.metrics.expanded_objects>receipts.motion.metrics.authored_parts,"Slide normalization retains host-computed expansion evidence")
	check(not normalized.elements[0].scene.has("construction"),"Prepared slide contains only canonical geometry")
	check(normalized.beats[0].animation_commands[0].command.op=="play","Construction-generated motion automatically starts on its first spoken reveal")
	check(normalized.beats[0].focus_ids==["motion.rotor"],"Generated subobject references survive the complete slide normalizer")
	check(JSON.stringify(data)==original,"Compilation never mutates the authored fixture")
	var repaired:=fixture_item(data)
	var formatting_receipts: Dictionary={}
	var formatting:=Repair.local_formatting(repaired,formatting_receipts)
	check(not formatting.is_empty() and formatting_receipts.has("motion"),"The production local-normalization path retains construction receipts")
	check(Document.compile(repaired.slide.elements[0].scene).get("ok",false),"Expanded local formatting still requires a valid canonical scene")

	var invalid:=fixture_item(data)
	invalid.slide.elements[0].scene.construction.recipes.wheel.parts[0].type="unsupported_shape"
	var failed:=Document.compile(invalid.slide.elements[0].scene)
	check(not failed.get("ok",true) and "construction" in str(failed.get("error","")),"Unknown construction instructions fail with actionable source locations")
	var issues:=Repair.structured_issues([failed.get("error","")],invalid)
	check(issues.size()==1 and issues[0].code=="construction_authoring","Construction errors request a scoped authoring repair")
	var patch: Array=[{"op":"update_scene","element":"motion","id":"scene","set":{"construction":data.scene.construction.duplicate(true)}}]
	var scoped:=Repair.scope_patch(invalid,patch,issues)
	check(scoped.get("ok",false),"A targeted construction correction preserves narration and other scene fields: "+str(scoped.get("error","")))
	if scoped.get("ok",false):check(Document.compile(scoped.item.slide.elements[0].scene).get("ok",false),"Corrected custom recipe compiles normally")
	var removed: Dictionary=data.scene.construction.duplicate(true)
	removed.recipes.wheel.parts.pop_back()
	patch[0].set.construction=removed
	check(not Repair.scope_patch(invalid,patch,issues).get("ok",true),"Repair cannot delete a named part to hide an error")
	patch[0].set.construction=data.scene.construction.duplicate(true)
	patch[0].set.duration=12.
	check(not Repair.scope_patch(invalid,patch,issues).get("ok",true),"Construction-only repair cannot change unrelated timing")
	patch[0].set.erase("duration")
	check(not Repair.scope_patch(invalid,patch,[{"code":"label_layout","permitted_properties":["font"]}]).get("ok",true),"A label repair cannot rewrite custom geometry recipes")
	var malformed:=fixture_item(data)
	malformed.slide.elements[0].scene.construction="invalid container"
	var malformed_issues:=Repair.structured_issues(["construction must be an object"],malformed)
	check(Repair.scope_patch(malformed,patch,malformed_issues).get("ok",false),"Malformed construction containers can be corrected without script exceptions")

func repair_item(construction: Variant) -> Dictionary:
	return {"method":"brief_explanation","slide":{"title":"A custom mechanism","elements":[{"id":"motion","kind":"animation","scene":{"version":2,"title":"Moving dot","duration":5.,"construction":construction}}],"beats":[{"id":"b1","narration":"Observe how the parts move together.","focus_ids":["motion"],"reveal_ids":["motion"]}]}}

func construction_issues(item: Dictionary,element_index: int=0) -> Array:
	var element: Dictionary=item.slide.elements[element_index]
	var failed: Dictionary=Construction.expand(element.scene)
	return Repair.structured_issues(["Animation "+str(element.id)+": "+str(failed.get("error",""))],item)

func repair_scope_contract() -> void:
	var source:=repair_item({"parts":[{"id":"dot","type":"circle","x":200.,"y":200.,"bindings":{"x":"200+20*sin(t)"},"typo":true}]})
	var snapshot: String=JSON.stringify(source)
	var issues:=construction_issues(source)
	check(issues.size()==1 and issues[0].authoring_field=="construction.parts[0].typo","The actual compiler authorizes only its diagnosed source leaf")
	var fixed: Dictionary=source.duplicate(true)
	fixed.slide.elements[0].scene.construction.parts[0].erase("typo")
	check(Repair.scope_candidate(source,fixed,issues).get("ok",false) and Document.compile(fixed.slide.elements[0].scene).get("ok",false),"Removing only an unknown field preserves valid motion and still passes the compiler")
	for change in [{"bindings":{"x":"200"}},{"tracks":{"y":[[0.,200.],[5.,240.]]}},{"anchor":{"to":"another"}},{"connection":{"from":{"object":"another","socket":"tip"},"to":{"object":"dot","socket":"tip"}}},{"quantity":"other_model"}]:
		var changed: Dictionary=fixed.duplicate(true)
		changed.slide.elements[0].scene.construction.parts[0].merge(change,true)
		check(not Repair.scope_candidate(source,changed,issues).get("ok",true),"An unrelated typo repair cannot change part meaning: "+str(change.keys()[0]))
	var changed: Dictionary=fixed.duplicate(true)
	changed.slide.elements[0].scene.derived={"motion_value":"0"}
	check(not Repair.scope_candidate(source,changed,issues).get("ok",true),"A construction repair cannot rewrite the runtime scientific model")
	var forged: Array=issues.duplicate(true)
	forged[0].authoring_field="construction"
	check(not Repair.scope_candidate(source,fixed,forged).get("ok",true),"A claimed broad repair scope is rechecked against the current host diagnosis")
	check(JSON.stringify(source)==snapshot,"Scope checks leave the exact rejected source unchanged")

	var recipe: Dictionary={"parts":[{"id":"dot","type":"circle","x":200.,"y":200.}],"actions":[{"op":"spin","target":"dot","rate":20.}],"typo":true}
	var recipe_source:=repair_item({"recipes":{"custom":recipe},"parts":[{"id":"a","use":"custom"}]})
	var recipe_issues:=construction_issues(recipe_source)
	check(recipe_issues.size()==1 and recipe_issues[0].authoring_field=="construction.recipes.custom.typo","Recipe grammar diagnostics identify the invalid field")
	var recipe_fixed: Dictionary=recipe_source.duplicate(true)
	recipe_fixed.slide.elements[0].scene.construction.recipes.custom.erase("typo")
	check(Repair.scope_candidate(recipe_source,recipe_fixed,recipe_issues).get("ok",false),"A targeted recipe typo correction preserves its nested action")
	changed=recipe_fixed.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.actions=[]
	check(not Repair.scope_candidate(recipe_source,changed,recipe_issues).get("ok",true),"A recipe repair cannot delete its requested action roster")
	changed=recipe_fixed.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.actions[0].rate=0.
	check(not Repair.scope_candidate(recipe_source,changed,recipe_issues).get("ok",true),"Keeping the action count cannot hide removal of its motion")

	var target_source: Dictionary=recipe_fixed.duplicate(true)
	target_source.slide.elements[0].scene.construction.recipes.custom.actions[0].target="missing"
	var target_issues:=construction_issues(target_source)
	check(target_issues.size()==1 and target_issues[0].authoring_field=="construction.recipes.custom.actions[0].target","Instance-qualified action errors map to the canonical recipe target")
	check(Repair.scope_candidate(target_source,recipe_fixed,target_issues).get("ok",false) and Document.compile(recipe_fixed.slide.elements[0].scene).get("ok",false),"A diagnosed invalid action target can be corrected without changing motion parameters")
	changed=recipe_fixed.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.actions[0].target="still_missing"
	check(Repair.scope_candidate(target_source,changed,target_issues).get("ok",false) and not Document.compile(changed.slide.elements[0].scene).get("ok",true),"Scope acceptance alone does not approve an invalid corrected target")
	target_source.slide.elements[0].scene.construction.recipes.custom.actions[0].erase("target")
	check(Repair.scope_candidate(target_source,recipe_fixed,construction_issues(target_source)).get("ok",false),"A missing required target leaf can be added under the diagnosed action")

	var formula_source: Dictionary=recipe_fixed.duplicate(true)
	formula_source.slide.elements[0].scene.construction.recipes.custom.parts[0].bindings={"x":"=unknown_name"}
	var formula_issues:=construction_issues(formula_source)
	check(formula_issues.size()==1 and formula_issues[0].authoring_field=="construction.recipes.custom.parts[0].bindings.x","A recipe expression diagnostic maps to its exact original binding")
	var formula_fixed: Dictionary=formula_source.duplicate(true)
	formula_fixed.slide.elements[0].scene.construction.recipes.custom.parts[0].bindings.x="200+20*sin(t)"
	var formula_scope:=Repair.scope_candidate(formula_source,formula_fixed,formula_issues)
	var formula_compile:=Document.compile(formula_fixed.slide.elements[0].scene)
	check(formula_scope.get("ok",false) and formula_compile.get("ok",false),"The specific invalid binding can be fixed while retaining the recipe's valid spin: "+str(formula_scope.get("error",""))+" "+str(formula_compile.get("error","")))

	var multiple: Dictionary=source.duplicate(true)
	var other: Dictionary=source.slide.elements[0].duplicate(true);other.id="other"
	multiple.slide.elements.append(other)
	var multiple_issues:=construction_issues(multiple)
	check(multiple_issues.size()==1 and multiple_issues[0].element_id=="motion","A named compiler error grants no scope to another invalid construction element")
	var wrapped_issues:=Repair.structured_issues(["scene_1: Presentation: Animation motion: "+Construction.expand(source.slide.elements[0].scene).error],multiple)
	check(wrapped_issues.size()==1 and wrapped_issues[0].get("element_id")=="motion" and wrapped_issues[0].get("authoring_field")=="construction.parts[0].typo","Presentation/minisegment error prefixes preserve the exact construction target")
	var multiple_fixed: Dictionary=multiple.duplicate(true)
	multiple_fixed.slide.elements[0].scene.construction.parts[0].erase("typo")
	multiple_fixed.slide.elements[1].scene.construction.parts[0].erase("typo")
	check(not Repair.scope_candidate(multiple,multiple_fixed,multiple_issues).get("ok",true),"Repair cannot change an unrelated element even if it has the same error")
	var ambiguous:=Repair.structured_issues([Construction.expand(source.slide.elements[0].scene).error],multiple)
	check(not ambiguous.any(func(issue):return issue.get("code")=="construction_authoring"),"A bare ambiguous error does not authorize all matching animation elements")

	var malformed_parts:=repair_item({"recipes":{"custom":{"parts":[{"id":"dot","type":"circle","bindings":{"x":"200+20*sin(t)"}},"bad part"]}},"parts":[{"id":"a","use":"custom"}]})
	var malformed_parts_issues:=construction_issues(malformed_parts)
	var repaired_parts: Dictionary=malformed_parts.duplicate(true)
	repaired_parts.slide.elements[0].scene.construction.recipes.custom.parts[1]={"id":"extra","type":"circle","x":300.}
	check(Repair.scope_candidate(malformed_parts,repaired_parts,malformed_parts_issues).get("ok",false),"A diagnosed malformed parts container can be corrected without discarding its valid sibling")
	changed=repaired_parts.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.parts[0].bindings.x="200"
	check(not Repair.scope_candidate(malformed_parts,changed,malformed_parts_issues).get("ok",true),"A container diagnosis cannot erase an unaffected sibling's valid physical binding")
	changed=repaired_parts.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.parts[0].parent="elsewhere"
	check(not Repair.scope_candidate(malformed_parts,changed,malformed_parts_issues).get("ok",true),"A container diagnosis cannot detach an unaffected part from its assembly")
	var invalid_parent:=repair_item({"parts":[{"id":"frame","type":"group","children":[{"id":"dot","type":"circle","parent":"outside"}]}]})
	var corrected_parent: Dictionary=invalid_parent.duplicate(true)
	corrected_parent.slide.elements[0].scene.construction.parts[0].children[0].parent="frame"
	check(Repair.scope_candidate(invalid_parent,corrected_parent,construction_issues(invalid_parent)).get("ok",false) and Document.compile(corrected_parent.slide.elements[0].scene).get("ok",false),"A specifically diagnosed parent can be corrected to keep its declared assembly intact")

	var malformed_actions: Dictionary=recipe_fixed.duplicate(true)
	malformed_actions.slide.elements[0].scene.construction.recipes.custom.actions.append("bad action")
	var malformed_actions_issues:=construction_issues(malformed_actions)
	var repaired_actions: Dictionary=malformed_actions.duplicate(true)
	repaired_actions.slide.elements[0].scene.construction.recipes.custom.actions[1]={"op":"reveal","target":"dot"}
	check(Repair.scope_candidate(malformed_actions,repaired_actions,malformed_actions_issues).get("ok",false) and Document.compile(repaired_actions.slide.elements[0].scene).get("ok",false),"A malformed action entry can be corrected while preserving the valid existing action")
	changed=repaired_actions.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.actions.remove_at(0)
	check(not Repair.scope_candidate(malformed_actions,changed,malformed_actions_issues).get("ok",true),"A malformed nested action container cannot justify deleting its valid action")

	for value in [null,true,42.,"bad construction",[]]:
		var malformed:=repair_item(value)
		var replacement:=repair_item({"parts":[{"id":"dot","type":"circle","x":200.,"y":200.}]})
		check(Repair.scope_candidate(malformed,replacement,construction_issues(malformed)).get("ok",false),"Malformed construction containers recover without Variant exceptions: "+str(typeof(value)))
	var wrong_type:=repair_item({"parts":[{"id":"dot","type":{"bad":"value"},"bindings":{"x":"200+20*sin(t)"}}]})
	var corrected_type: Dictionary=wrong_type.duplicate(true)
	corrected_type.slide.elements[0].scene.construction.parts[0].type="circle"
	check(Repair.scope_candidate(wrong_type,corrected_type,construction_issues(wrong_type)).get("ok",false) and Document.compile(corrected_type.slide.elements[0].scene).get("ok",false),"A dictionary-valued invalid type can become the diagnosed scalar without freezing valid motion")
	var wrong_children:=repair_item({"parts":[{"id":"group","type":"group","children":{"id":"dot","type":"circle"}}]})
	var corrected_children: Dictionary=wrong_children.duplicate(true)
	corrected_children.slide.elements[0].scene.construction.parts[0].children=[{"id":"dot","type":"circle"}]
	check(Repair.scope_candidate(wrong_children,corrected_children,construction_issues(wrong_children)).get("ok",false) and Document.compile(corrected_children.slide.elements[0].scene).get("ok",false),"A malformed children dictionary can become an array while keeping its named part")
	var ambiguous_key:=repair_item({"parts":[{"id":"dot","type":"circle","bindings":{"x":"200+20*sin(t)"},"bindings.x":"typo"}]})
	var ambiguous_fixed: Dictionary=ambiguous_key.duplicate(true)
	ambiguous_fixed.slide.elements[0].scene.construction.parts[0].erase("bindings.x")
	ambiguous_fixed.slide.elements[0].scene.construction.parts[0].bindings.x="200"
	check(not Repair.scope_candidate(ambiguous_key,ambiguous_fixed,construction_issues(ambiguous_key)).get("ok",true),"An ambiguous literal source key cannot authorize changes to a different nested field")

func parameter_and_style_scope_contract() -> void:
	var parameters: Dictionary={"amplitude":20.}
	for index in 12:parameters["p"+str(index)]=1.
	var source:=repair_item({"recipes":{"custom":{"parameters":parameters,"parts":[{"id":"dot","type":"circle","x":200.,"y":200.,"bindings":{"x":"200+${amplitude}*sin(t)"}}]}},"parts":[{"id":"a","use":"custom"}]})
	var issues:=construction_issues(source)
	check(issues.size()==1 and issues[0].authoring_field=="construction.recipes.custom.parameters","The parameter-count error identifies its declarations container")
	var fixed: Dictionary=source.duplicate(true)
	fixed.slide.elements[0].scene.construction.recipes.custom.parameters.erase("p11")
	check(Repair.scope_candidate(source,fixed,issues).get("ok",false) and Document.compile(fixed.slide.elements[0].scene).get("ok",false),"An unused excess parameter can be removed while retaining all valid remaining defaults")
	var changed: Dictionary=fixed.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.parameters.amplitude=0.
	check(Document.compile(changed.slide.elements[0].scene).get("ok",false) and not Repair.scope_candidate(source,changed,issues).get("ok",true),"A parameter-count repair cannot freeze motion by changing a valid amplitude default")
	changed=source.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.parameters.erase("amplitude")
	check(not Repair.scope_candidate(source,changed,issues).get("ok",true),"A used parameter cannot be deleted to satisfy the parameter budget")
	changed=fixed.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.parameters.erase("p10")
	changed.slide.elements[0].scene.construction.recipes.custom.parameters["replacement"]=1.
	check(not Repair.scope_candidate(source,changed,issues).get("ok",true),"A count repair cannot rename remaining valid parameter declarations")
	changed=fixed.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.parameters.erase("p10")
	check(not Repair.scope_candidate(source,changed,issues).get("ok",true),"Only the necessary excess parameter removal is allowed")
	var invalid_literal: Dictionary=fixed.duplicate(true)
	invalid_literal.slide.elements[0].scene.construction.recipes.custom.parameters.amplitude={"invalid":"literal"}
	var literal_issues:=construction_issues(invalid_literal)
	check(literal_issues.size()==1 and literal_issues[0].authoring_field=="construction.recipes.custom.parameters.amplitude" and Repair.scope_candidate(invalid_literal,fixed,literal_issues).get("ok",false),"A specifically diagnosed malformed default can still be corrected to a valid literal")
	var inherited: Dictionary=source.duplicate(true)
	inherited.slide.elements[0].scene.construction.recipes.custom.parts=[{"id":"nested","use":"leaf"}]
	inherited.slide.elements[0].scene.construction.recipes["leaf"]={"parts":[{"id":"dot","type":"circle","bindings":{"x":"200+${amplitude}*sin(t)"}}]}
	changed=inherited.duplicate(true)
	changed.slide.elements[0].scene.construction.recipes.custom.parameters.erase("amplitude")
	check(not Repair.scope_candidate(inherited,changed,construction_issues(inherited)).get("ok",true),"A parameter used indirectly by an inherited nested recipe is not considered unused")
	var style_source:=repair_item({"parts":[{"id":"dot","type":"circle","x":200.,"y":200.}],"style":{"color":"invalid","stroke":3.,"font":24.}})
	var style_issues:=construction_issues(style_source)
	check(style_issues.size()==1 and style_issues[0].authoring_field=="construction.style.color","An invalid style value has a precise field diagnostic")
	var style_fixed: Dictionary=style_source.duplicate(true)
	style_fixed.slide.elements[0].scene.construction.style.color="82c8dc"
	check(Repair.scope_candidate(style_source,style_fixed,style_issues).get("ok",false) and Document.compile(style_fixed.slide.elements[0].scene).get("ok",false),"A targeted style-color correction retains the other valid style values")
	changed=style_fixed.duplicate(true)
	changed.slide.elements[0].scene.construction.style.stroke=9.
	check(not Repair.scope_candidate(style_source,changed,style_issues).get("ok",true),"Fixing one style value cannot change an unrelated valid style scalar")
	for field in ["font","stroke","typo"]:
		var invalid_style: Dictionary=style_fixed.duplicate(true)
		invalid_style.slide.elements[0].scene.construction.style[field]=-1.
		var field_issues:=construction_issues(invalid_style)
		check(field_issues.size()==1 and field_issues[0].authoring_field=="construction.style."+field,"Style limits and unknown fields retain exact source scope: "+field)

func run() -> void:
	create_timer(90.).timeout.connect(func():push_error("ANIMATION_WORLD_CONSTRUCTION_GENERATION timeout");quit(1))
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/construction_fixture.json"))
	local_contract(data)
	repair_scope_contract()
	parameter_and_style_scope_contract()
	var client:=Client.new();root.add_child(client)
	client._environment_key_disconnected=true
	check(client.set_local_test_endpoint("http://127.0.0.1:"+OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")+"/v1"),"Isolated provider endpoint configured")
	check(client.set_session_key("sk-test-12345678901234567890") and client.configure("gpt-6-luna",64,"low",true)==OK,"Weak model configuration uses the production client")
	check((await client.verify_class_connection()).get("ok",false),"Provider handshake succeeds")
	var progress: Array=[]
	var result: Dictionary=await Generation.generate(client,data.narration,"segment",Callable(),func(message,details):progress.append({"message":message,"details":details}))
	check(result.get("ok",false),"Compact recipe passes production generation, compilation, choreography and independent review: "+str(result.get("errors",[])))
	if result.get("ok",false):
		check(result.narration==data.narration,"The supplied narration is preserved exactly")
		var requests: Array=result.diagnostics.requests
		check(requests.map(func(row):return row.purpose)==["segment_plan","segment_review"],"Ordinary compact generation needs one composition and one review, with no repair calls")
		check("construction" in requests[0].prompt and "repeat" in requests[0].prompt and "recipes" in requests[0].prompt,"The actual OpenAI request advertises the compact construction grammar")
		check(requests[0].prompt.length()<=Plans.MAX_PROMPT_CHARS and JSON.stringify(requests[0].prompt).length()<=Plans.MAX_PROMPT_ENCODED_CHARS,"Full generation prompt stays within the real transport budget")
		var receipt: Dictionary=requests[0].get("construction",{}).get("motion",{})
		check(not receipt.is_empty(),"Request diagnostics retain host-computed construction metrics and provenance")
		if not receipt.is_empty():
			check(receipt.metrics.expanded_objects>=30 and receipt.metrics.actions==1,"The engine generates detailed repeated geometry and motion from the compact recipe")
			check(receipt.metrics.expanded_bytes>receipt.metrics.source_bytes and receipt.source_map.has("rotor_spokes_11_rod"),"Size savings and generated-object provenance are measurable")
			print("CONSTRUCTION_GENERATION_METRICS ",JSON.stringify(receipt.metrics)," prompt_chars=",requests[0].prompt.length())
		var scene: Dictionary=result.minisegments[0].slide_document.source_spec.elements[0].scene
		check(not scene.has("construction"),"Approved/replayable source is canonical and independent of the recipe compiler")
		var player:=Player.new()
		check(player.load_scene(scene),"The production player loads the generated document")
		if not player.scene.is_empty():
			player.seek(2.)
			check(is_equal_approx(player.property(player.objects.rotor,"rotation"),90.),"A short spin action drives the actual assembled rotation")
			var hub: Vector2=player.object_pose(player.objects.rotor_hub).transform.origin
			var spoke: Vector2=player.object_pose(player.objects.rotor_spokes_0_rod).transform.origin
			check(is_equal_approx(hub.distance_to(spoke),17.),"Repeated spokes remain physically attached after transforms")
		check(result.diagnostics.validation.layers.rendered_visual.status=="unavailable","Headless scripted review does not claim actual visual inspection")
		check(not JSON.stringify(result.diagnostics).contains("sk-test"),"No credential is retained in construction diagnostics")
	client.queue_free();await process_frame
	print("ANIMATION_WORLD_CONSTRUCTION_GENERATION ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," live_ai=false")
	quit(0 if failures.is_empty() else 1)
