extends SceneTree
## Real loopback HTTP with test-authored narration, geometry and review decisions.
## This verifies bounded work and preservation, not live AI scientific quality.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Length=preload("res://scripts/campus/academics/animation_length_policy.gd")
const BRIEF:="The bright marker is a circle moving along the straight path. Its position tells us where it is relative to the starting point. As the marker moves right, its distance from that point increases."
const CORRECTED:="The bright marker is a circle. Its position changes along the straight path as time passes."
var failures: Array[String]=[]
var checks:=0
var fixture:=""
var previous_http_count:=0
var counts: Array=[]

func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func requests() -> Array:
	var http:=HTTPRequest.new();root.add_child(http);http.timeout=5.
	if http.request(fixture+"/fixture/requests",["Authorization: Bearer sk-test-12345678901234567890"])!=OK:
		check(false,"Fixture request log transport starts");http.queue_free();return []
	var response: Array=await http.request_completed
	http.queue_free()
	if response[1]!=200:check(false,"Fixture request log transport succeeds");return []
	return JSON.parse_string(response[3].get_string_from_utf8()).requests

func purposes(result: Dictionary) -> Array:
	return result.get("diagnostics",{}).get("requests",[]).map(func(row):return str(row.purpose))

func context(row: Dictionary) -> Variant:
	var prompt:=str(row.get("prompt",""))
	return JSON.parse_string(prompt.substr(prompt.rfind("\n")+1))

func run_case(client: Node,label: String,options: Dictionary={},mode: String="topic") -> Dictionary:
	var result:=await Generation.generate(client,label,mode,Callable(),Callable(),options)
	var current_count: int=(await requests()).size()
	var actual:=current_count-previous_http_count
	previous_http_count=current_count
	check(actual==purposes(result).size(),label+": diagnostics match actual HTTP request count")
	counts.append({"case":label if mode=="topic" else "exact_script","ok":result.get("ok",false),"http_requests":actual,"purposes":purposes(result),"evidence":"Authored fixture over real loopback HTTP; no live AI or price claim."})
	return result

func verify_consolidation() -> void:
	var scenes: Array=[]
	for index in 4:
		scenes.append({"narration":"Marker %d changes position along the marked path."%(index+1),"goal":"Observe marker "+str(index+1),"objectives":["objective_"+str(index+1)],"required_relationships":["relation_"+str(index+1)],"dependencies":["scene_"+str(index)] if index>0 else [],"intent":"process" if index==1 else "inspect"})
	var source:={"scenes":scenes,"shared_visuals":"A shared fixed path and scale.","shared_model":{"units":{"position":"px"},"assumptions":["Illustrative movement"]}}
	var before:=JSON.stringify(source)
	var paired:=Generation.fit_story_plan(source,2)
	check(paired.scenes.size()==2 and paired.original_scene_count==4,"Adjacent short scenes consolidate to the selected scene budget")
	check(paired.scenes[0].dependencies.is_empty() and paired.scenes[1].dependencies==["scene_1"],"Consolidation maps cross-group dependencies without self dependencies")
	check(paired.scenes[0].intent=="process","Consolidation retains required process motion from any constituent beat")
	check(paired.scenes[0].objectives+paired.scenes[1].objectives==["objective_1","objective_2","objective_3","objective_4"],"Consolidation keeps every objective in order")
	check(paired.scenes[0].required_relationships+paired.scenes[1].required_relationships==["relation_1","relation_2","relation_3","relation_4"],"Consolidation keeps every observable relationship")
	check(paired.shared_model==source.shared_model and paired.shared_visuals==source.shared_visuals,"Consolidation preserves the full shared model")
	check(" ".join(paired.scenes.map(func(scene):return str(scene.narration)))==" ".join(scenes.map(func(scene):return str(scene.narration))),"Consolidation preserves every spoken word")
	check(JSON.stringify(source)==before,"Consolidation never mutates the original plan")
	var merged:=Generation.fit_story_plan(source,1)
	check(merged.scenes.size()==1 and merged.scenes[0].dependencies.is_empty() and merged.scenes[0].source_scene_ids==["scene_1","scene_2","scene_3","scene_4"],"A one-scene plan retains source provenance without internal dependency blockers")

func run() -> void:
	create_timer(110.).timeout.connect(func():push_error("Animation length test timed out");quit(1))
	verify_consolidation()
	fixture="http://127.0.0.1:%s/v1"%OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")
	var client:=Client.new();root.add_child(client)
	check(client.set_local_test_endpoint(fixture),"Length fixture uses isolated HTTP endpoint")
	check(client.set_session_key("sk-test-12345678901234567890"),"Length fixture uses fake credential")
	check(client.configure("gpt-5.4-mini",64,"low",true)==OK,"Fixture text configuration accepted")
	check((await client.verify_class_connection()).get("ok",false),"Actual HTTP connection verified")
	previous_http_count=(await requests()).size()
	var brief:=await run_case(client,"AW_LENGTH_BRIEF Explain the moving marker.")
	check(brief.get("ok",false),"Default brief animation succeeds: "+str(brief.get("error","")))
	check(purposes(brief)==["teaching_content","segment_plan","segment_review"],"Default brief uses exactly explanation, composition and independent review")
	check(brief.get("minisegments",[]).size()==1 and brief.diagnostics.animation_length.mode=="brief","Brief is the default and composes one scene")
	check(brief.get("narration","")==BRIEF and Length.accepts_narration(str(brief.get("narration","")),"brief"),"Brief narration is complete and within its authoring target")
	if brief.get("ok",false):
		var authored: Dictionary=context(brief.diagnostics.requests[1])
		var reviewed: Array=context(brief.diagnostics.requests[2])
		check(authored.animation_world_story_context.shared_model==brief.session_state.storyboard.shared_model,"Single scene composition retains the shared scientific model")
		check(reviewed[0].animation_world_story_context.count==1 and reviewed[0].narration_word_budget==75,"Single scene review receives whole-request scope and word budget")
	for selected_mode in ["standard","detailed"]:
		var result:=await run_case(client,"AW_LENGTH_"+str(selected_mode).to_upper()+" Explain the moving marker.",{"animation_length_mode":selected_mode})
		check(result.get("ok",false) and Length.accepts_narration(str(result.get("narration","")),selected_mode),selected_mode+": narration obeys selected budget")
		check(purposes(result)==["teaching_content","segment_plan","segment_review"],selected_mode+": a complete one-scene plan does not buy an unnecessary storyboard")
		if result.get("ok",false):
			var explanation: Dictionary=context(result.diagnostics.requests[0])
			var composition: Dictionary=context(result.diagnostics.requests[1])
			check(explanation.animation_length.mode==selected_mode and explanation.animation_length.max_words==Length.profile(selected_mode).max_words and composition.animation_length_mode==selected_mode,selected_mode+": target reaches explanation and geometry authoring")
	var repaired:=await run_case(client,"AW_LENGTH_OVERLONG_ONCE Explain the moving marker.")
	check(repaired.get("ok",false) and repaired.get("narration","")==BRIEF,"Overlong generated narration receives a complete concise rewrite")
	check(purposes(repaired)==["teaching_content","teaching_content","segment_plan","segment_review"],"Length repair occurs before any geometry request")
	check(repaired.diagnostics.explanation_attempts[0].code=="explanation_length","Length repair records the actual rejected constraint")
	var persistent:=await run_case(client,"AW_LENGTH_OVERLONG_ALWAYS Explain the moving marker.")
	check(not persistent.get("ok",false) and persistent.get("minisegments",[]).is_empty() and purposes(persistent)==["teaching_content","teaching_content"],"Persistently overlong explanation stops after two text requests and buys no geometry")
	var bad_plan:=await run_case(client,"AW_LENGTH_BAD_PLAN Explain the moving marker.")
	check(bad_plan.get("ok",false) and bad_plan.get("narration","")==BRIEF,"Brief invalid coordinated plan retains all valid narration")
	check(purposes(bad_plan)==["teaching_content","segment_plan","segment_review"] and bad_plan.diagnostics.generation_strategy=="bounded_single_scene_recovery","Brief recovery uses one composition without a second storyboard request")
	var multi:=await run_case(client,"AW_LENGTH_MULTI Explain the moving markers.")
	check(multi.get("ok",false) and multi.diagnostics.scene_count==1 and purposes(multi).size()==3,"Several short planned scenes consolidate into one reviewed composition")
	if multi.get("ok",false):
		var scene: Dictionary=multi.session_state.scenes[0]
		check(scene.objectives.size()==3 and scene.required_relationships.size()==3 and scene.dependencies.is_empty(),"Actual consolidated request retains all objectives, relationships and resolved dependencies")
		check(multi.session_state.storyboard.shared_model.units.position=="px","Actual consolidated generation retains shared quantities and units")
	var metadata:=await run_case(client,"AW_LENGTH_METADATA Explain the moving markers.")
	check(metadata.get("ok",false),"Oversized merged metadata falls back to usable original scenes: "+str(metadata.get("error","")))
	check(metadata.diagnostics.get("scene_consolidation",{}).get("status","")=="kept_original_plan" and metadata.diagnostics.scene_count==2,"Required metadata is retained rather than forcing a prompt-budget failure")
	check(purposes(metadata)==["teaching_content","segment_plan","segment_review","segment_plan","segment_review","segment_review"],"Metadata fallback composes each original scene once and reviews complete coverage")
	for marker in ["AW_LENGTH_REPAIR","AW_LENGTH_LARGE_CORRECTION"]:
		var revised:=await run_case(client,marker+" Explain the moving marker.")
		check(revised.get("ok",false) and revised.get("narration","")==CORRECTED,marker+": targeted text correction receives fresh composition and review")
		check(purposes(revised)==["teaching_content","segment_plan","segment_review","teaching_content","segment_plan","segment_review"],marker+": no futile geometry-patch loop")
		if revised.get("ok",false):
			var text_request: Dictionary=context(revised.diagnostics.requests[3])
			var fresh_request: Dictionary=context(revised.diagnostics.requests[4])
			check(text_request.animation_world_narration_repair and text_request.max_words==75 and not fresh_request.has("rejected_draft"),marker+": bounded text repair cannot reuse the obsolete geometry draft")
			check(revised.diagnostics.narration_revisions.size()==1 and not revised.diagnostics.requests.any(func(row):return row.get("targeted_patch",false)),marker+": report records the text revision, not a visual patch")
	var exact:="The marker moves "+"along the visible path ".repeat(18).strip_edges()+". Its position changes over time."
	check(Length.word_count(exact)>75 and exact.length()<650,"Exact-script fixture exceeds Brief without requiring a storyboard")
	var untouched:=await run_case(client,exact,{"animation_length_mode":"brief"},"segment")
	check(untouched.get("ok",false) and untouched.get("narration","")==exact and purposes(untouched)==["segment_plan","segment_review"],"Exact user narration is preserved even above the generated length target")
	check(untouched.diagnostics.animation_length.exact_script,"Diagnostics distinguish exact-script duration from generated length targeting")
	# Run this last: the real client receives an explicit provider rejection.
	var outage:=await run_case(client,"AW_LENGTH_REPAIR_OUTAGE Explain the moving markers.",{"animation_length_mode":"standard"})
	check(not outage.get("ok",false) and purposes(outage)==["teaching_content","segment_plan","segment_review","teaching_content"],"Text-repair provider outage stops later paid scene requests")
	check(outage.diagnostics.scene_count==2 and outage.diagnostics.scene_ledger[1].status=="unattempted","A later scene is explicitly unattempted after text-repair outage")
	var output:=OS.get_environment("LABVOLT_ANIMATION_TEST_OUTPUT")
	if not output.is_empty():
		var file:=FileAccess.open(output.path_join("length_requests.json"),FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify({"evidence":"Authored fixture, real HTTP, no live AI or price claim.","cases":counts},"  "));file.close()
	client.queue_free();await process_frame;await process_frame
	print("ANIMATION_LENGTH_REQUEST_COUNTS ",JSON.stringify(counts))
	print("ANIMATION_WORLD_LENGTH ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
