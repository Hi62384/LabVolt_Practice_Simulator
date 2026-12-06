extends SceneTree
## Tests exercise the real decoder and HTTP generation pipeline. All responses
## are controlled fixtures, not captured replies or live scientific approval.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Diagnostics=preload("res://scripts/campus/academics/animation_world_diagnostics.gd")
const FIRST: String="A small marker moves along a straight path."
const SECOND: String="Its position changes as time passes, and the line helps us compare two positions."
const SCRIPT: String=FIRST+" "+SECOND
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error(message)

func source() -> Dictionary:
	return {"title":"Moving markers","learning_plan":{"shared_visuals":"Fixed track","shared_model":{"assumptions":["Same coordinate system"]},"scenes":[
		{"id":"first","narration":FIRST,"goal":"Show movement","objectives":["Position"],"intent":"process"},
		{"id":"second","narration":SECOND,"goal":"Compare positions","dependencies":["first",1,"scene_1"],"intent":"comparison"}]}}

func run() -> void:
	create_timer(110.).timeout.connect(func():push_error("Planning test timed out");quit(1))
	var authored:=source()
	var untouched:=JSON.stringify(authored)
	var decoded:=Generation.decode_explanation(untouched)
	check(decoded.get("ok",false) and decoded.get("narration","")==SCRIPT,"Canonical single-source scene narration becomes the exact complete script")
	var plan: Dictionary=decoded.get("learning_plan",{})
	check(plan.get("scenes",[]).size()==2 and plan.scenes[1].dependencies==["scene_1"],"Explicit aliases, integer dependencies and canonical IDs resolve consistently")
	check(JSON.stringify(authored)==untouched,"No authored data mutated")
	var legacy:=source()
	legacy.narration=SCRIPT
	check(Generation.decode_explanation(JSON.stringify(legacy)).get("learning_plan",{}).get("scenes",[]).size()==2,"Valid old-format plans still work")
	legacy.learning_plan.scenes[0].narration=FIRST.replace("small","large")
	var mismatch:=Generation.decode_explanation(JSON.stringify(legacy))
	check(mismatch.get("ok",false) and mismatch.get("narration","")==SCRIPT and not mismatch.has("learning_plan"),"Legacy mismatch retains only complete locked narration")
	check(mismatch.get("plan_error",{}).get("code","")=="plan_narration_mismatch","Mismatch identifies the failing field, not a generic failure")
	check(Generation.decode_story_plan(JSON.stringify(legacy.learning_plan),SCRIPT).is_empty(),"Exact user narration cannot be rewritten by storyboard decoding")
	for dependency in [2,3,"scene_2","missing",-1,1.5,true]:
		var invalid:=source()
		invalid.learning_plan.scenes[1].dependencies=[dependency]
		var result:=Generation.decode_explanation(JSON.stringify(invalid))
		check(result.get("ok",false) and result.get("narration","")==SCRIPT and not result.has("learning_plan") and str(result.get("plan_error",{}).get("field","")).ends_with(".dependencies"),"Reject invalid dependency, retain independent narration: "+str(dependency))
	var invalid_metadata:=source()
	invalid_metadata.learning_plan.shared_visuals=["not","a","string"]
	var metadata_result:=Generation.decode_explanation(JSON.stringify(invalid_metadata))
	check(metadata_result.get("ok",false) and metadata_result.get("narration","")==SCRIPT and not metadata_result.has("learning_plan"),"Malformed shared metadata does not discard valid scene narration")
	var invalid_text:=source()
	invalid_text.learning_plan.scenes[0].narration=""
	check(not Generation.decode_explanation(JSON.stringify(invalid_text)).get("ok",false),"Missing spoken content cannot be salvaged or invented")
	check(not Generation.decode_explanation('{"title":"A","title":"B","narration":"A sufficiently long spoken script."}').get("ok",false),"Duplicate JSON keys remain invalid")
	var chunks:=Generation._script_chunks(SCRIPT)
	check(chunks.size()==2 and " ".join(chunks)==SCRIPT,"Host-owned indexed sentence chunks preserve all text")
	var indexed: Dictionary={"shared_visuals":"fixed track","scenes":[{"sentence_range":[1,1],"goal":"Show movement"},{"sentence_range":[2,2],"goal":"Compare positions","dependencies":[1]}]}
	var expanded:=Generation._indexed_story_plan(indexed,chunks)
	check(expanded.get("ok",false) and expanded.get("narration","")==SCRIPT,"Inclusive contiguous ranges expand to exact narration")
	for span in [[2,2],[1,2],[1,3],[0,1],[1,1.5]]:
		var broken: Dictionary=indexed.duplicate(true)
		broken.scenes[0].sentence_range=span
		check(not Generation._indexed_story_plan(broken,chunks).get("ok",false),"Invalid indexed range is rejected: "+str(span))
	var omitted: Dictionary=indexed.duplicate(true);omitted.scenes.pop_back()
	check(not Generation._indexed_story_plan(omitted,chunks).get("ok",false),"Omitting final sentence is rejected")
	var changed: Dictionary=indexed.duplicate(true);changed.scenes[0].narration=FIRST.replace("small","large")
	check(not Generation._indexed_story_plan(changed,chunks).get("ok",false),"Even a supplied indexed response cannot change spoken text")
	var client:=Client.new();root.add_child(client)
	check(client.set_local_test_endpoint("http://127.0.0.1:%s/v1"%OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")),"Real loopback HTTP fixture")
	check(client.set_session_key("sk-test-12345678901234567890"),"Fixture credentials")
	check(client.configure("gpt-6.2-sol",64,"",true)==OK,"Reported text model configuration")
	check((await client.verify_class_connection()).get("ok",false),"Connection verified")
	for request in ["AW_PLAN_CANONICAL","AW_PLAN_LEGACY_MISMATCH","AW_PLAN_BAD_DEPENDENCY","AW_PLAN_RETRY_RANGES"]:
		var result: Dictionary=await Generation.generate(client,request,"topic")
		var diagnostic: Dictionary=result.get("diagnostics",{})
		check(result.get("ok",false),"Complete generation succeeds after real HTTP planning: "+request+" "+str(result.get("errors",[])))
		check(result.get("narration","")==SCRIPT,"Exact script preserved through production composition/review: "+request)
		var count: int=3 if request=="AW_PLAN_CANONICAL" else 5 if request=="AW_PLAN_RETRY_RANGES" else 4
		check(diagnostic.get("requests",[]).size()==count,"Only bounded planning requests, no repeated narration generation: "+request)
		if request!="AW_PLAN_CANONICAL":
			check(diagnostic.get("learning_plan_recovery",{}).get("status","")=="replanned","Recovery is explicit: "+request)
			check(diagnostic.get("planning_history",[]).size()==count-2,"Planning outcomes retained separately from transport success")
		check(diagnostic.get("coverage",{}).get("fully_approved",false),"Composition and semantic gates remain required: "+request)
		var rows: Array=diagnostic.get("requests",[])
		var composition: Array=rows.filter(func(row):return row.get("purpose","")=="segment_plan")
		var reviews: Array=rows.filter(func(row):return row.get("purpose","")=="segment_review")
		check(not composition.is_empty() and str(composition[0].get("prompt","")).contains("This one planned scene is the complete animation.") and str(composition[0].get("prompt","")).contains("required_relationships"),"Single-scene composer receives the persisted storyboard and full-coverage policy")
		check(not reviews.is_empty() and str(reviews[0].get("prompt","")).contains("This single planned scene is the complete animation.") and not str(reviews[0].get("prompt","")).contains("not whether it alone covers the entire original request"),"A single-scene review cannot defer coverage to nonexistent later scenes")
	var failed: Dictionary=await Generation.generate(client,"AW_PLAN_PERSISTENT_INVALID","topic")
	var report: Dictionary=failed.get("diagnostics",{})
	check(not failed.get("ok",true) and failed.get("minisegments",[]).is_empty() and not failed.get("playable_preview",false),"Repeated invalid ranges never admit a scene")
	check(report.get("requests",[]).size()==3 and report.get("coverage",{}).get("planned",-1)==0 and report.get("narration","")==SCRIPT,"Failure remains bounded and retains the actual narration")
	check(report.get("failure_stage","")=="storyboard" and report.get("learning_plan_recovery",{}).get("status","")=="failed","Accurate storyboard failure classification")
	var summary:=Diagnostics.summary({"status":"failed","mode":"topic","input_text":"AW_PLAN_PERSISTENT_INVALID","generation":failed})
	check("Learning plan recovery: failed" in summary and "sentence_range" in summary and SCRIPT in summary,"Copied summary exposes exact planning rejection and retained script")
	client.queue_free();await process_frame;await process_frame
	print("ANIMATION_WORLD_PLANNING ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
