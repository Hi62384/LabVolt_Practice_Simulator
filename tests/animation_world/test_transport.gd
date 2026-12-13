extends SceneTree
## Real HTTP regression for the reported pre-composition transport failure.
## The explanations are authored fixtures, not live model output.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Diagnostics=preload("res://scripts/campus/academics/animation_world_diagnostics.gd")
const AC_TOPIC:="Explain how alternating current changes direction, showing electrons moving back and forth inside a wire, the changing polarity of the AC source, and a synchronized sine wave."
const OXBOW_TOPIC:="Explain how a river bend becomes an oxbow lake. Animate a top-down river as the outer banks erode, sand builds up on the inner banks, and a flood cuts through the narrowing neck. Narrate how sediment seals off the old bend."
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error(message)

func run() -> void:
	create_timer(100.).timeout.connect(func():push_error("Animation transport test timed out");quit(1))
	var endpoint: String="http://127.0.0.1:%s/v1"%OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")
	var client:=Client.new();root.add_child(client)
	check(client.set_local_test_endpoint(endpoint),"Loopback endpoint is accepted")
	check(client.set_session_key("sk-test-12345678901234567890"),"Fake key is accepted")
	check(client.configure("gpt-6.2-sol",64,"",true)==OK,"Use the exact reported text model setting")
	check((await client.verify_class_connection()).get("ok",false),"Ordinary streamed connection check still works")
	var guard: Callable=func():return true
	var capture:=Generation.RequestCapture.new();capture.client=client;client.add_child(capture)
	for topic in [AC_TOPIC,OXBOW_TOPIC]:
		# Exercise the unchanged legacy lecture route to reproduce the
		# original transport failure, then the actual Animation World path
		# against the same compact terminal response.
		var prompt: String="Return a bounded JSON explanation.\n"+JSON.stringify({"request":topic})
		var old: Dictionary=await client.respond_lecture_content(prompt,30.,4200,"teaching_content",guard)
		var old_timing: Dictionary=old.get("timing",{})
		check(not old.get("ok",false) and old.get("code","")=="response_size","Reproduce the reported failure over real fragmented SSE")
		check(int(old_timing.get("response_limit_bytes",0))==262144 and int(old_timing.get("response_bytes",0))>262144,"Legacy response reaches the original 256 KiB transport cap")
		var start_requests:=capture.requests.size()
		var explanation: Dictionary=await Generation._explanation(capture,topic,guard,"detailed")
		check(explanation.get("ok",false),"Actual topic explanation recovers using buffered transport: "+str(explanation.get("error","")))
		check(capture.requests.size()==start_requests+1,"Valid terminal answer needs one request, not a billed retry")
		var record: Dictionary=capture.requests.back()
		var timing: Dictionary=record.get("timing",{})
		check(timing.get("transport_mode","")=="buffered" and int(timing.get("response_limit_bytes",0))==1048576,"Animation-only request uses existing bounded structured transport")
		check(int(timing.get("response_bytes",-1))>0 and int(timing.get("response_bytes",0))<65536,"Same complete JSON fits comfortably inside the bounded body")
		check(int(timing.get("text_limit_chars",0))==16000 and int(timing.get("output_token_limit",0))==4200,"Original text and output-token budgets are preserved")
		var learning: Dictionary=explanation.get("learning_plan",{})
		check(learning.get("scenes",[]).size()==(3 if topic==AC_TOPIC else 4),"All planned scenes survive transport and decoding")
		check(learning.has("shared_model") and learning.has("requested_concepts"),"Shared model and requested objectives survive decoding")
		check(record.get("usage_source","")=="provider","Provider-reported usage is retained")
		print("ANIMATION_TRANSPORT_REPRO ",JSON.stringify({"topic":"AC" if topic==AC_TOPIC else "oxbow","legacy_received_bytes":old_timing.get("response_bytes",-1),"legacy_limit_bytes":old_timing.get("response_limit_bytes",-1),"buffered_bytes":timing.get("response_bytes",-1),"buffered_limit_bytes":timing.get("response_limit_bytes",-1),"scenes":learning.get("scenes",[]).size()}))
	# A real body limit remains mandatory; the retry changes the plan budget
	# rather than silently accepting partial text or retrying the same SSE.
	var recovered: Dictionary=await Generation.generate(client,"AW_COMPACT_RETRY","topic",guard)
	check(recovered.get("ok",false),"One bounded compact retry reaches actual composition and independent review: "+str(recovered.get("errors",[])))
	var recovered_requests: Array=recovered.get("diagnostics",{}).get("requests",[])
	check(recovered_requests.map(func(row):return row.purpose)==["teaching_content","teaching_content","segment_plan","segment_review"],"Compact recovery composes and reviews only after valid explanation")
	if recovered_requests.size()>=2:
		check(recovered_requests[0].get("code","")=="response_size" and int(recovered_requests[0].get("output_limit",0))==3200 and int(recovered_requests[1].get("output_limit",0))==2400,"Brief retry responds to size failure with a smaller bounded output")
		check(recovered_requests.all(func(row):return row.get("timing",{}).get("transport_mode","")=="buffered"),"Every document in the production animation pipeline uses buffered transport")
	var failed: Dictionary=await Generation.generate(client,"AW_OVERSIZED_DOCUMENT","topic",guard)
	var failure: Dictionary=failed.get("diagnostics",{})
	check(not failed.get("ok",true) and failure.get("failure_stage","")=="explanation" and failure.get("failure_code","")=="response_size","Persistent oversized buffered response fails closed at the explanation stage")
	check(failure.get("requests",[]).size()==2 and failure.get("coverage",{}).get("planned",-1)==0 and failure.get("scene_ledger",[]).is_empty(),"No unbounded retries, fabricated scene plan or partial playback")
	var summary:=Diagnostics.summary({"status":"failed","mode":"topic","input_text":"AW_OVERSIZED_DOCUMENT","generation":failed})
	check("Planned scenes: 0" in summary and "Failure stage: explanation (response_size)" in summary and "Not generated." in summary,"Failure summary reports the actual stage and does not invent narration")
	check("buffered" in summary and "1048576 bytes" in summary and "#2 teaching_content" in summary,"Copied summary includes transport size, mode and attempt details")
	var text_limited: Dictionary=await client.respond_animation_content("Return JSON.\n"+JSON.stringify({"request":"AW_OVERLONG_TEXT"}),30.,4200,"teaching_content",guard)
	check(not text_limited.get("ok",true) and text_limited.get("code","")=="response_text_size","Decoded response text is still independently bounded")
	# Check the review adapter as well as the ordinary text route. This
	# JPEG marker fixture checks wire routing, not rendered image quality.
	var review_frame_map: Dictionary={"frames":[{"frame":1,"beat":"b1","fraction":.5,"visible_objects":["motion.moving"]}]}
	var review_item: Dictionary={"id":"fixture_review","narration":"A visible marker moves.","slide":{"elements":[{"id":"motion","kind":"animation","scene":{"objects":[{"id":"moving","type":"circle"}]}}]}}
	var review_prompt: String="Review the supplied item.\n"+JSON.stringify(review_frame_map)+"\n"+JSON.stringify([review_item])
	var review: Dictionary=await capture.respond_lecture_frames(review_prompt,PackedByteArray([255,216,255,217]),30.,800,guard)
	check(review.get("ok",false) and review.get("timing",{}).get("transport_mode","")=="buffered","Rendered-review requests use the animation document route: "+str(review.get("error","")))
	check((await Generation.random_example(client,"",guard)).get("ok",false),"Random example still uses the same bounded document client")
	# Simulate the exact no-visible-output accounting in the latest live
	# capacitor report, without a paid API call or pretend science approval.
	check(client.configure("gpt-6-luna",64,"high",true)==OK,"Use the reported high-effort model configuration")
	var reasoning_progress: Array=[]
	var adjusted: Dictionary=await Generation.generate(client,"AW_REASONING_RECOVERY","topic",guard,func(_message,details):reasoning_progress.append(details),{"animation_length_mode":"standard"})
	var adjusted_requests: Array=adjusted.get("diagnostics",{}).get("requests",[])
	check(adjusted.get("ok",false),"Reasoning-only exhaustion recovers through supported effort changes: "+str(adjusted.get("errors",[])))
	check(adjusted_requests.map(func(row):return row.purpose)==["teaching_content","teaching_content","segment_plan","segment_plan","segment_review","segment_review"],"Recover explanation, composition and independent review without rebuilding accepted work")
	check(adjusted_requests.map(func(row):return row.get("requested_reasoning_effort",""))==["high","low","low","none","high","low"],"Composition retains its recovered effort; review starts independently")
	check(adjusted_requests.all(func(row):return row.get("reasoning_model","")=="gpt-6-luna"),"No model substitution on automatic recovery")
	if adjusted_requests.size()==6:
		check(adjusted_requests[0].get("usage",{}).get("reasoning",0)==4200 and adjusted_requests[2].get("usage",{}).get("reasoning",0)==10000,"Actual normalized provider accounting shows the entire explanation and scene budgets spent on reasoning")
		check(adjusted_requests[0].get("response_chars",-1)==0 and adjusted_requests[2].get("response_chars",-1)==0,"Failure is not attributed to malformed generated scene geometry")
		check(adjusted_requests[0].get("reasoning_recovery",{}).get("to","")=="low" and adjusted_requests[2].get("reasoning_recovery",{}).get("to","")=="none","Recovery settings recorded on failed paid requests")
	check(reasoning_progress.filter(func(event):return event.get("phase")=="reasoning_recovery").size()==3,"User progress reports actual reasoning adjustments")
	check(client.reasoning_effort=="high","Recovery never changes saved or current global reasoning settings")
	var plan_recovery: Dictionary=await Generation.generate(client,"AW_REASONING_PLAN_RECOVERY","topic",guard,Callable(),{"animation_length_mode":"standard"})
	var recovered_plan_requests: Array=plan_recovery.get("diagnostics",{}).get("requests",[])
	check(plan_recovery.get("ok",false) and recovered_plan_requests.map(func(row):return row.purpose)==["teaching_content","segment_plan","segment_plan","segment_review"],"A successful explanation is retained when scene composition exhausts high effort")
	check(recovered_plan_requests.map(func(row):return row.get("requested_reasoning_effort",""))==["high","high","low","high"],"New independent run starts with the configured effort")
	var exhausted: Dictionary=await Generation.generate(client,"AW_REASONING_PLAN_PERSISTENT","topic",guard,Callable(),{"animation_length_mode":"standard"})
	var exhausted_requests: Array=exhausted.get("diagnostics",{}).get("requests",[])
	check(not exhausted.get("ok",true) and exhausted_requests.map(func(row):return row.purpose)==["teaching_content","segment_plan","segment_plan"],"Persistent composition exhaustion stops rather than repeating the same reasoning budget")
	check(exhausted_requests.map(func(row):return row.get("requested_reasoning_effort",""))==["high","high","low"],"One bounded changed-effort retry, not three identical compositions")
	check(exhausted.get("diagnostics",{}).get("coverage",{}).get("available",-1)==0,"No fabricated playable scene when no JSON was returned")
	var explanation_exhausted: Dictionary=await Generation.generate(client,"AW_REASONING_EXPLANATION_PERSISTENT","topic",guard,Callable(),{"animation_length_mode":"standard"})
	check(not explanation_exhausted.get("ok",true) and explanation_exhausted.get("diagnostics",{}).get("requests",[]).size()==2,"Persistent explanation exhaustion cannot trigger another identical outer retry")
	check(explanation_exhausted.get("diagnostics",{}).get("failure_code","")=="animation_reasoning_exhausted","Exhaustion has its own terminal explanation failure code")
	var review_exhausted: Dictionary=await Generation.generate(client,"AW_REASONING_REVIEW_PERSISTENT","topic",guard,Callable(),{"animation_length_mode":"standard"})
	var review_requests: Array=review_exhausted.get("diagnostics",{}).get("requests",[])
	check(not review_exhausted.get("ok",true) and review_requests.map(func(row):return row.purpose)==["teaching_content","segment_plan","segment_review","segment_review"],"Exhausted independent reviewer does not trigger another composition or unlimited review")
	check(review_exhausted.get("diagnostics",{}).get("coverage",{}).get("approved",-1)==0 and review_exhausted.get("diagnostics",{}).get("coverage",{}).get("available",0)==1,"Retain renderable draft but never manufacture review approval")
	check(client.reasoning_effort=="high","All adaptive attempts leave configured effort unchanged")
	var reasoning_summary:=Diagnostics.summary({"status":"failed","mode":"topic","input_text":"AW_REASONING_PLAN_PERSISTENT","generation":exhausted})
	check("reasoning tokens: 10000 / 10000" in reasoning_summary and "high → low" in reasoning_summary and "bounded reasoning retries exhausted" in reasoning_summary,"Copied summary exposes actual reasoning cost and stopped recovery")
	check(Generation.RequestCapture._lower_reasoning({"mode":"standard","supported_efforts":["low","medium","high"]},"high")=="low" and Generation.RequestCapture._lower_reasoning({"mode":"standard","supported_efforts":["low","medium","high"]},"low").is_empty(),"Respect supported efforts without inventing a none setting")
	check(Generation.RequestCapture._lower_reasoning({"mode":"pro","supported_efforts":["low","high"]},"high").is_empty(),"Never silently switch Pro mode or its reasoning policy")
	check(not Client._is_buffered_document({"subsystem":"lectures","request_purpose":"teaching_content"}),"Ordinary classroom explanation transport remains unchanged")
	check(not Client._is_buffered_document({"subsystem":"lectures","request_purpose":"segment_render_review"}),"Ordinary classroom frame review transport remains unchanged")
	check(not Client._is_buffered_document({"subsystem":"npc_conversation","request_purpose":"character_turn"}),"NPC streaming policy remains unchanged")
	client.queue_free();await process_frame;await process_frame
	print("ANIMATION_WORLD_TRANSPORT ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
