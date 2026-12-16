extends SceneTree
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Evidence=preload("res://scripts/campus/academics/animation_world_evidence.gd")
const Diagnostics=preload("res://scripts/campus/academics/animation_world_diagnostics.gd")
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Storyboard=preload("res://scripts/campus/academics/animation_world_storyboard.gd")
var checks:=0
var failures: Array[String]=[]
class Fixture extends Node:
	var purposes: Array[String]=[]
	var prompts: Array[String]=[]
	var fail_primary:=false
	var targeted:=false
	var patched:=false
	var reviews:=0
	var particle_case:=false
	var annotation_case: String=""
	func ready_for_class() -> bool:return true
	func respond_lecture_content(prompt: String,_timeout: float,_output_limit: int,purpose: String,_guard: Callable) -> Dictionary:
		purposes.append(purpose);prompts.append(prompt)
		if fail_primary:return {"ok":false,"error":"Synthetic provider unavailable","retryable":false}
		if purpose=="teaching_content":
			if not annotation_case.is_empty():
				if prompt.begins_with("Repair only"):
					patched=true
					if annotation_case=="failed_repair":return {"ok":false,"error":"Synthetic annotation repair unavailable","retryable":false}
					return {"ok":true,"text":JSON.stringify({"semantic_patch":[{"section":"annotation","id":"beat1/annotation1","field":"quantity","value":null}]})}
				var name: String="coulomb" if annotation_case=="unit" else "undeclared_charge"
				return {"ok":true,"text":JSON.stringify({"title":"Electric charge unit","objects":[{"id":"sample","shape":"sphere","material":"copper"}],"beats":[{"say":"The coulomb is the unit used to measure electric charge.","focus":["sample"],"intent":"inspect","annotations":[{"target":"sample","text":"Electric charge","quantity":name,"unit":"C"}]}]})}
			if particle_case:
				if prompt.begins_with("Repair only"):
					patched=true
					return {"ok":true,"text":JSON.stringify({"semantic_patch":[{"section":"object","id":"mobile","field":"carrier","value":"electrons"}]})}
				return {"ok":true,"text":JSON.stringify({"title":"Mobile electrons","objects":[{"id":"wire","shape":"path","size":[5,.3],"points":[[-2.5,0],[2.5,0]]},{"id":"mobile","shape":"particles","route":"wire","carrier":"unsupported","motion":"flow","count":12}],"beats":[{"say":"Mobile electrons are represented moving along the conducting path.","focus":["wire","mobile"],"intent":"continuous"}]})}
			if targeted and prompt.begins_with("Repair only"):
				patched=true
				return {"ok":true,"text":JSON.stringify({"semantic_patch":[{"section":"object","id":"nucleus","field":"relative_size","value":.4}]})}
			return {"ok":true,"text":JSON.stringify({"title":"A centered nucleus","objects":[{"id":"atom","shape":"sphere","size":[4,4],"material":"glass"},{"id":"nucleus","shape":"sphere","inside":"atom","relative_size":.3,"material":"metal"}],"beats":[{"say":"The nucleus is centered within the simplified atom model.","focus":["nucleus"],"intent":"inspect"}]})}
		if purpose=="segment_review":
			reviews+=1
			if targeted and not patched:
				return {"ok":true,"text":JSON.stringify({"decisions":[{"id":"semantic_scene","valid":false,"reason":"The fixture requests a precise nucleus dimension change.","problem_type":"visual","findings":[{"code":"incorrect_geometry","reason":"The nucleus relative size should be .4 for this authored fixture.","object_id":"visual.o2_b1","semantic_field":{"section":"object","id":"nucleus","field":"relative_size"}}]}]})}
			if targeted and patched:
				return {"ok":true,"text":JSON.stringify({"decisions":[{"id":"semantic_scene","valid":true,"reason":"Authored protocol fixture acceptance after the specific repair.","checks":[{"relationship":"Centered nucleus fixture","objects":["visual.o2_b1"],"evidence":"The authored nucleus remains centered within the simplified atom model.","source":"source_spec"}]}]})}
			# Exercise independent rejection and diagnostic preview; never forge
			# approval for source-only synthetic visuals.
			return {"ok":true,"text":JSON.stringify({"decisions":[{"id":"semantic_scene","valid":false,"reason":"Fixture deliberately declines scientific approval.","problem_type":"visual"}]})}
		return {"ok":false,"error":"Unexpected provider purpose","retryable":false}
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)
func check_source_map_privacy() -> void:
	var built:=Semantic.compile({"title":"Named diagram objects","objects":[{"id":"identity","shape":"box"},{"id":"account","shape":"sphere","beside":"identity"}],"beats":[{"say":"The diagram contains a rectangle and a round object.","focus":["identity","account"],"intent":"comparison"}]})
	check(built.get("ok",false),"Names that coincide with protected field names are valid semantic labels")
	if not built.get("ok",false):return
	var expected: Array=built.receipt.object_source_map
	var evidence: Dictionary=Evidence.snapshot({"identities":{"private":"synthetic account record"},"api_key":"synthetic credential","semantic_compilation":built.receipt})
	check(not evidence.has("identities") and not evidence.has("api_key") and not evidence.semantic_compilation.has("identities"),"Private identity and credential fields remain protected")
	check(evidence.semantic_compilation.get("object_source_map",[])==expected,"Generation evidence preserves all compiler source-map names as values")
	var omissions: Array=[]
	var exported: Dictionary=Diagnostics.sanitize(evidence,omissions)
	check(exported.semantic_compilation.get("object_source_map",[])==expected,"Package sanitizer retains the exact renderer source map")
	var sensitive: Dictionary={"semantic_compilation":{"object_source_map":[{"semantic_name":"sk-proj-synthetic-test-credential","element_id":"visual","group":"o1","body":"o1_b1"}]}}
	var cleaned: Dictionary=Evidence.snapshot(sensitive)
	check(cleaned.semantic_compilation.object_source_map[0].semantic_name=="[redacted]","Credential-like strings remain redacted inside renderer source-map values")
	check(Diagnostics.sanitize(sensitive,[]).semantic_compilation.object_source_map[0].semantic_name=="[redacted]","Export independently redacts sensitive source-map strings")

class RecordedProvider extends Node:
	var source: Dictionary={}
	var retry_reply: Dictionary={}
	var requests:=0
	var compositions:=0
	func ready_for_class() -> bool:return true
	func respond_lecture_content(prompt: String,_timeout: float,_output_limit: int,purpose: String,_guard: Callable) -> Dictionary:
		requests+=1
		if purpose=="segment_review":return {"ok":true,"text":JSON.stringify({"decisions":[{"id":"semantic_scene","valid":false,"reason":"Recorded playback is not independent scientific approval.","problem_type":"visual"}]})}
		compositions+=1
		if compositions==1:return {"ok":true,"text":JSON.stringify(source)}
		if compositions==2 and not retry_reply.is_empty():return {"ok":true,"text":JSON.stringify(retry_reply)}
		if prompt.begins_with("Repair only"):return {"ok":true,"text":JSON.stringify({"semantic_patch":[]})}
		return {"ok":false,"error":"Original recorded generation could not be repaired.","retryable":false}

func check_director_workbench(source: Dictionary) -> void:
	var provider:=RecordedProvider.new()
	provider.source=source
	root.add_child(provider)
	var script: String=" ".join(provider.source.beats.map(func(beat):return str(beat.say)))
	var result:=await Generation.generate(provider,script,"segment",func():return true,Callable(),{"semantic_authoring":true})
	var report: Dictionary=result.get("diagnostics",{})
	check(provider.compositions==1,"A valid director uses one primary composition request")
	check(provider.requests==2,str(source.title)+": one composition and one independent review: "+str(result.get("errors",[])))
	check(report.get("semantic_compilation",{}).get("director_version",0)==1,"Workbench invokes native visual director")
	check(result.get("playable_preview",false) and not result.get("partial_preview",true),"Complete rich scene plays: "+str(result.get("errors",[])))
	check(result.get("narration","")==script,"Exact workbench narration survives")
	check(not result.get("ok",false),"Recorded reviewer rejection is not approval")
	provider.queue_free()
	await process_frame

func test_director_workbench() -> void:
	await check_director_workbench({"title":"Conducting material cutaway","director":{"panels":[{"id":"wire","tool":"material_section","options":{"material":"copper","lattice":true}}]},"beats":[{"say":"First observe the outside of the copper conductor.","focus":["wire"],"intent":"introduce"},{"say":"A cutaway exposes the illustrative arrangement of positive ions.","focus":["wire"],"intent":"process","actions":[{"op":"reveal_interior","target":"wire"}]},{"say":"The mobile electrons move through that material.","focus":["wire"],"intent":"continuous","actions":[{"op":"demonstrate_flow","target":"wire"}]}]})
	await check_director_workbench({"title":"Resistive AC and synchronized current","director":{"panels":[{"id":"ac","tool":"ac_circuit","options":{"peak_voltage":12,"resistance":12,"period":8}}]},"beats":[{"say":"The source drives alternating current around the closed resistive circuit.","focus":["ac"],"intent":"continuous"},{"say":"The current waveform changes in phase with the reversing source polarity.","focus":["ac"],"intent":"continuous","actions":[{"op":"show_waveform","target":"ac"}]},{"say":"The same electrons move back and forth rather than traveling continually around the loop.","focus":["ac"],"intent":"continuous"}]})

func test_recorded_workbench() -> void:
	var cases: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/recorded_live_semantic_plans.json"))
	check(cases is Array and cases.size()==8,"Recorded workbench fixture set")
	if not cases is Array:return
	for fixture: Dictionary in cases:
		var provider:=RecordedProvider.new()
		provider.source=fixture.plan
		provider.retry_reply=fixture.get("retry_reply",{})
		root.add_child(provider)
		var script: String=" ".join(fixture.plan.beats.map(func(beat):return str(beat.say)))
		var mode: String=fixture.mode
		var result:=await Generation.generate(provider,str(fixture.get("request",script)),mode,func():return true,Callable(),{"semantic_authoring":true,"animation_length_mode":fixture.get("length_mode","standard"),"voice_speed":fixture.get("voice_speed",.85)})
		check(result.get("playable_preview",false),fixture.plan.title+": actual workbench has a playable recovery")
		check(not result.get("ok",false) and result.get("diagnostics",{}).get("coverage",{}).get("approved",0)==0,"Offline replay cannot award independent scientific approval")
		var allowed_scripts: Array=[Generation.normalized_narration(script)]
		if fixture.get("retry_reply",{}).get("beats") is Array and mode=="topic":allowed_scripts.append(Generation.normalized_narration(" ".join(fixture.retry_reply.beats.map(func(beat):return str(beat.say)))))
		check(result.get("narration","") in allowed_scripts,fixture.plan.title+": workbench preserves one complete provider script")
		var previews: Array=result.get("preview_items",[])
		check(not result.get("partial_preview",true) and Generation.normalized_narration(" ".join(previews.map(func(item):return str(item.narration))))==str(result.get("narration","")),fixture.plan.title+": all original narration plays with artwork")
		check(provider.requests<=5,"Recorded recovery stays within provider request ceiling")
		print("RECORDED_WORKBENCH "+JSON.stringify({"title":fixture.plan.title,"available":previews.size(),"complete":not result.get("partial_preview",true),"requests":provider.requests,"elapsed_ms":result.get("diagnostics",{}).get("elapsed_ms",0)}))
		provider.queue_free()
		await process_frame

func test_visual_first_workbench_motion() -> void:
	for prefix in ["","AW_REVIEW_REJECT. "]:
		var script: String=prefix+"A small marker moves along a straight path. Its position changes as time passes, and the line helps us compare two positions."
		var sentences: Array=["A small marker moves along a straight path.","Its position changes as time passes, and the line helps us compare two positions."]
		if not prefix.is_empty():sentences.push_front(prefix.strip_edges())
		var source: Dictionary={"title":"Motion observation","visual_story":true,"objects":[{"id":"track","shape":"path","size":[6,.3],"points":[[-3,0],[3,0]],"material":"schematic"},{"id":"marker","shape":"sphere","size":[.4,.4],"material":"abstract"}],"beats":[]}
		for i in sentences.size():source.beats.append({"say":sentences[i],"focus":["track","marker"],"intent":"process","actions":[{"op":"follow","target":"marker","path":"track","to":float(i+1)/float(sentences.size())}]})
		var built:=Semantic.compile(source,script)
		check(built.get("ok",false),"Actual visual-first HTTP fixture compiles: "+str(built.get("error","")))
		if not built.get("ok",false):continue
		var audit:=Storyboard.audit(built.slide)
		check(audit.ok and built.receipt.visual_progression.ok and built.receipt.layout_check.ok,"Actual workbench motion passes the production pre-review gate: "+JSON.stringify(audit.errors)+" / "+JSON.stringify(built.receipt.visual_progression.issues))

func run() -> void:
	test_visual_first_workbench_motion()
	check_source_map_privacy()
	create_timer(120.).timeout.connect(func():quit(1))
	var fixture:=Fixture.new();root.add_child(fixture)
	var prompt:=Generation.semantic_prompt("Explain an atom.","topic","brief",.9)
	check(prompt.length()<6500,"Compact semantic authoring prompt: "+str(prompt.length()))
	check(prompt.begins_with(Generation.SemanticContract.SEMANTIC_PLAN_PREFIX),"Authoring uses the structured transport contract marker")
	check("visual_story:true" in prompt and "unique exact words from say" in prompt and "repeated carrier loops do not count" in prompt and "annotations:{target,text,quantity?,unit?}" in prompt,"Compact prompt retains visual-first, cue alignment, anti-stagnation and annotation rules")
	var novel_prompt:=Generation.semantic_prompt("Explain how a moving biological structure changes shape.","topic","standard",.9)
	check("oscillate(axis,by,cycles:1..4,sustain:true)" in novel_prompt and "reciprocate(axis,distance,cycles,sustain:true)" in novel_prompt and "morph_path_spec" in novel_prompt,"General-purpose motion and deformation are discoverable without subject-specific keywords")
	var guard:=func():return true
	var result:=await Generation.generate(fixture,"Explain an atom.","topic",guard,Callable(),{"semantic_authoring":true})
	check(fixture.purposes.count("teaching_content")==1,"Single primary semantic provider request")
	check(not result.get("ok",false),"Independent rejection cannot be converted into approval")
	check(result.get("diagnostics",{}).get("pipeline")=="semantic_animation_v1","Production path records semantic pipeline identity")
	check(result.get("diagnostics",{}).has("semantic_compilation"),"Production diagnostics contain actual compiler receipt")
	var source_map: Array=result.get("diagnostics",{}).get("semantic_compilation",{}).get("object_source_map",[])
	check(source_map.any(func(row):return row.semantic_name=="nucleus" and row.body=="o2_b1"),"Actual rejected production candidate retains its named drawable mapping")
	check(fixture.purposes.count("segment_review")==1,"Exactly one independent review for the compiled draft")
	check(result.get("playable_preview",false),"A safe rejected draft is retained for preview")
	fixture.purposes.clear();fixture.targeted=true;fixture.reviews=0
	result=await Generation.generate(fixture,"Explain an atom.","topic",guard,Callable(),{"semantic_authoring":true})
	check(fixture.patched and fixture.reviews==2 and fixture.purposes.size()==4,"Concrete semantic correction uses one patch and fresh review, never a full replacement")
	check(result.get("ok",false),"Fresh independent fixture approval admits the corrected semantic source")
	source_map=result.get("diagnostics",{}).get("semantic_compilation",{}).get("object_source_map",[])
	check(source_map.any(func(row):return row.semantic_name=="nucleus" and row.body=="o2_b1"),"Approved corrected candidate retains its named drawable mapping")
	fixture.purposes.clear();fixture.targeted=false;fixture.patched=false;fixture.particle_case=true
	result=await Generation.generate(fixture,"Mobile electrons are represented moving along the conducting path.","segment",guard,Callable(),{"semantic_authoring":true})
	check(fixture.patched and fixture.purposes.count("teaching_content")==2 and fixture.purposes.count("segment_review")==1,"An unsupported carrier receives exactly one scoped compile repair and independent review")
	var attempts: Array=result.get("diagnostics",{}).get("semantic_compile_attempts",[])
	check(attempts.size()==2 and attempts[0].get("field")=="objects[1].carrier" and attempts[1].get("ok",false),"Repair diagnostics retain exact bad field and successful recompilation")
	check(result.get("playable_preview",false),"Repaired carrier remains playable even if independent review rejects approval")
	check(result.get("diagnostics",{}).get("semantic_source",{}).get("objects",[{},{}])[1].get("carrier")=="electron","Scoped repair canonicalizes the replacement alias")
	fixture.particle_case=false
	for mode in ["unit","scoped","failed_repair"]:
		fixture.purposes.clear();fixture.patched=false;fixture.annotation_case=mode
		var narration: String="The coulomb is the unit used to measure electric charge."
		result=await Generation.generate(fixture,narration,"segment",guard,Callable(),{"semantic_authoring":true})
		check(result.get("playable_preview",false) and not result.get("ok",false),"Unit annotation case retains an unapproved preview: "+mode+" / "+str(result.get("errors",[])))
		var diagnostics: Dictionary=result.get("diagnostics",{})
		check(result.get("narration","")==narration,"Unit annotation repair preserves exact script: "+mode)
		var validation_evidence:=JSON.stringify({"requests":fixture.purposes,"validation":diagnostics.get("validation_history",[]),"errors":result.get("errors",[])})
		if mode=="unit":
			check(fixture.purposes==["teaching_content","segment_review"] and diagnostics.get("semantic_compile_attempts",[]).size()==1,"Unit vocabulary repair costs no extra composition request: "+validation_evidence)
		elif mode=="scoped":
			check(fixture.patched and fixture.purposes==["teaching_content","teaching_content","segment_review"],"Exact annotation repair is independently reviewed: "+validation_evidence)
		else:
			check(fixture.patched and fixture.purposes==["teaching_content","teaching_content"] and diagnostics.get("semantic_preview_fallback",{}).get("compiled",false),"Failed readout repair gets local preview without another request or approval")
			check(diagnostics.get("coverage",{}).get("approved",0)==0,"Fallback cannot grant teaching credit")
	fixture.purposes.clear();fixture.annotation_case="";fixture.fail_primary=true
	result=await Generation.generate(fixture,"Explain an atom.","topic",guard,Callable(),{"semantic_authoring":true})
	check(not result.get("ok",false) and fixture.purposes.size()==1,"Provider unavailability is bounded without purchasing a legacy composition")
	fixture.queue_free()
	await test_director_workbench()
	await test_recorded_workbench()
	print("SEMANTIC_GENERATION "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
