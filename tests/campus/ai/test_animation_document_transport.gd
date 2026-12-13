extends SceneTree
## Exercise the real host Responses API path with authored loopback data.
## This verifies serialization and failure isolation, not live model quality.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Models=preload("res://scripts/campus/ai/openai_models.gd")
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:run.call_deferred()

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func request(client: Node,case_name: String,purpose: String="segment_plan") -> Dictionary:
	return await client.respond_animation_content("HTTP_FIXTURE_ANIMATION:"+case_name,5.,1800,purpose,func():return true)

func run() -> void:
	create_timer(35.).timeout.connect(func():push_error("ANIMATION_DOCUMENT_TRANSPORT timeout");quit(1))
	var client:=Client.new();root.add_child(client)
	client._environment_key_disconnected=true
	var base:="http://127.0.0.1:"+OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")+"/v1"
	check(client.set_local_test_endpoint(base) and client.set_session_key("sk-test-12345678901234567890"),"Loopback provider configured")
	check(client.configure("gpt-6-luna",384,"low",true)==OK,"Weak model and low thinking preserved")
	for purpose: String in ["teaching_content","segment_plan","segment_review"]:
		var before: int=client.session_requests
		var result: Dictionary=await request(client,"document",purpose)
		check(result.get("ok",false),"All animation document stages use valid buffered JSON envelopes: "+purpose)
		if result.get("ok",false):
			var decoded: Variant=JSON.parse_string(result.text)
			check(decoded is Dictionary and decoded.get("parts",[])==["body","reed"],"Complete JSON survives transport unchanged: "+purpose)
		check(client.session_requests==before+1 and not result.get("schema_fallback",false),"One request per ordinary document: "+purpose)
		check(result.get("timing",{}).get("transport_mode","")=="buffered","No incomplete stream reaches the document compiler: "+purpose)
		check(result.get("measurement",{}).get("usage",{})=={"input":101,"output":37,"cached":64,"reasoning":8},"Exact provider usage retained: "+purpose)
	var frame:=Image.create(4,4,false,Image.FORMAT_RGB8);frame.fill(Color.WHITE)
	var before_frame: int=client.session_requests
	var rendered: Dictionary=await client.respond_animation_frames("HTTP_FIXTURE_ANIMATION:rendered",frame.save_jpg_to_buffer(),5.,1800,func():return true)
	check(rendered.get("ok",false) and client.session_requests==before_frame+1,"Rendered review keeps its image and receives one complete JSON response")
	check(rendered.get("timing",{}).get("transport_mode","")=="buffered","Rendered review uses the same buffered document transport")
	for choice: String in ["gpt-6.2-sol","gpt-6.2-astra"]:
		check(Models.supports_document_json(choice),"Document JSON capability is independent of the NPC schema rollout: "+choice)
		check(client.configure(choice,384,"low",true)==OK,"Keep the chosen model: "+choice)
		check((await request(client,"document")).get("ok",false),"Current chosen model uses the same JSON document contract: "+choice)
	client.configure("gpt-6-luna",384,"low",true)
	for case_name: String in ["refusal","incomplete","malformed","http_error","server_error"]:
		var before: int=client.session_requests
		var result: Dictionary=await request(client,case_name)
		check(not result.get("ok",true) and not result.has("text"),"Rejected output never becomes a playable document: "+case_name)
		check(client.session_requests==before+1 and not result.get("schema_fallback",false),"Rejected output does not trigger a format fallback: "+case_name)
		if case_name in ["refusal","incomplete","malformed"]:
			check(result.get("measurement",{}).get("usage",{}).get("output")==37,"Rejected completion preserves provider-reported cost: "+case_name)
		if case_name=="incomplete":check(result.get("code")=="output_token_limit" and result.get("partial_text","")=="{\"construction\":","Incomplete JSON is diagnostic only")
		if case_name=="malformed":check(result.get("code")=="response_shape","Malformed response shape fails explicitly without script errors")
		if case_name=="server_error":check(not result.get("retryable",true),"Uncertain POST failure cannot be automatically duplicated")
	var ordinary: Dictionary=await client._request_text("HTTP_FIXTURE_ANIMATION:ordinary",client.model,1800,"low",true)
	check(ordinary.get("ok",false),"Ordinary dialogue keeps streaming and is not forced into JSON mode")
	var before_fallback: int=client.session_requests
	var fallback: Dictionary=await request(client,"reject_format")
	check(fallback.get("ok",false) and fallback.get("schema_fallback",false) and client.session_requests==before_fallback+2,"Only a specific pre-generation format rejection permits one compatible retry")
	check(fallback.get("prior_attempts",0)==1 and fallback.get("prior_measurements",[]).size()==1,"Both compatibility attempts remain accounted")
	check((await request(client,"fallback_plain","teaching_content")).get("ok",false) and client.session_requests==before_fallback+3,"Later document stages remember format incompatibility")
	check(client.model=="gpt-6-luna" and client.reasoning_effort=="low","Failure recovery never changes the saved model or thinking effort")
	check(not Models.supports_document_json("fixture-future-model") and not Models.supports_document_json("ft:gpt-6-luna:local:custom:id"),"Unverified models do not acquire guessed output capabilities")
	# Shapes that previously caused iteration/type errors must fail closed. A
	# mixed final response must not keep its valid prefix and discard bad parts.
	for output: Variant in [null,17,{},[null],[{"type":"message","content":null}],[{"type":"message","content":[null]}],[{"type":"message","content":[{"type":"output_text","text":{}}]}]]:
		var decoded: Dictionary=client._decode_body("/responses",{"status":"completed","output":output})
		check(not decoded.get("ok",true) and decoded.get("code")=="response_shape","Invalid response shape is rejected: "+JSON.stringify(output))
	for reason: String in ["content_filter","tool_calls","function_call"]:
		var decoded: Dictionary=client._decode_body("/chat/completions",{"choices":[{"finish_reason":reason,"message":{"content":"partial document"}}]})
		check(not decoded.get("ok",true) and not decoded.has("text"),"Legacy transport cannot accept unfinished text: "+reason)
	var refused: Dictionary=client._decode_body("/chat/completions",{"choices":[{"finish_reason":"stop","message":{"content":"refusal explanation","refusal":"No."}}]})
	check(refused.get("code")=="response_refusal" and not refused.has("text"),"Legacy refusal cannot be interpreted as animation JSON")
	var mixed: Dictionary=client._decode_body("/responses",{"status":"completed","output":[{"type":"message","phase":"commentary","content":[{"type":"output_text","text":"Let me build this."}]},{"type":"message","phase":"final_answer","content":[{"type":"output_text","text":"{\"complete\":true}"}]}]})
	check(mixed.get("text")=="{\"complete\":true}" and mixed.get("discarded_commentary_count")==1,"Intermediate commentary never corrupts the final JSON document")
	check(not JSON.stringify(client.request_diagnostics()).contains("sk-test") and not FileAccess.get_file_as_string("user://host_openai.cfg").contains("sk-test"),"Keys remain absent from saved settings and request diagnostics")
	check(client.active_requests.is_empty() and not client.busy,"All success and failure paths release their request lane")
	print("ANIMATION_DOCUMENT_TRANSPORT ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," requests=",client.session_requests," live_ai=false")
	client.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
