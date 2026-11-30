extends SceneTree
## Real course fixtures through the production response decoder and, when a
## local fixture port is supplied, the complete HTTP/SSE request path.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:run.call_deferred()
func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);push_error(message)

func envelope(text: String,path: String="/responses") -> Dictionary:
	if path=="/chat/completions":return {"choices":[{"finish_reason":"stop","message":{"content":text}}]}
	return {"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":text}]}]}

func run() -> void:
	create_timer(30.).timeout.connect(func():push_error("Lecture response test timed out");quit(1))
	var client:=Client.new();root.add_child(client)
	var curriculum_limit:=Client._text_response_limit({"subsystem":"lectures","request_purpose":"curriculum"})
	var assessment_limit:=Client._text_response_limit({"subsystem":"lectures","request_purpose":"assessment"})
	check(curriculum_limit==Validator.MAX_RESPONSE_BYTES and assessment_limit==32000,"Structured response bounds disagree with their validators")
	check(Client._text_response_limit({"request_purpose":"curriculum"})==16000 and Client._text_response_limit({"subsystem":"lectures","request_purpose":"assessment_review"})==16000,"Ordinary requests or small review replies acquired a larger budget")
	var source:=Sources.build(Provider.new().lesson("ELM253",3,"lecture",420,2,147),{"course_id":"ELM253","week":3,"difficulty":2})
	var recipe:=Validator.local_recipe(source,17)
	# JSON whitespace is legal and preserves every exact source identity; use
	# realistic expanded formatting to exercise a complete response above16k.
	var long_text:=JSON.stringify(recipe,"  ")
	check(long_text.length()>16000 and long_text.length()<curriculum_limit,"Long trusted curriculum fixture no longer exercises the former boundary")
	check(Validator.validate(long_text,source).get("ok",false),"Long fixture is not a valid complete curriculum")
	for path in ["/responses","/chat/completions"]:
		var decoded:=client._read_response(HTTPRequest.RESULT_SUCCESS,200,JSON.stringify(envelope(long_text,path)).to_utf8_buffer(),path,client.model,curriculum_limit)
		check(decoded.get("ok",false) and decoded.get("text","")==long_text,"Complete long structured response was truncated or rejected: "+path)
		check(not client._decode_body(path,envelope(long_text,path)).get("ok",false),"Ordinary dialogue unexpectedly exceeded its previous limit: "+path)
		var oversized:=JSON.stringify({"untrusted":"x".repeat(curriculum_limit)})
		var rejected:=client._decode_body(path,envelope(oversized,path),curriculum_limit)
		check(not rejected.get("ok",false) and not rejected.has("text"),"Oversized structured response was partially accepted: "+path)
		check(not client._decode_body(path,envelope("x".repeat(assessment_limit+1),path),assessment_limit).get("ok",false),"Assessment response exceeded its independent bound")
	var incomplete:=envelope(long_text);incomplete.status="incomplete";incomplete.incomplete_details={"reason":"max_output_tokens"}
	var partial:=client._decode_body("/responses",incomplete,curriculum_limit)
	check(not partial.get("ok",false) and not partial.has("text") and str(partial.get("partial_text","")).length()<=16000,"Incomplete content was accepted or diagnostic partials became unbounded")
	check(not client._read_response(HTTPRequest.RESULT_SUCCESS,200,"{broken".to_utf8_buffer(),"/responses",client.model,curriculum_limit).get("ok",false),"Malformed provider JSON passed the transport parser")
	var malformed:=client._decode_body("/responses",envelope("[]"),curriculum_limit)
	check(malformed.get("ok",false) and not Validator.validate(str(malformed.text),source).get("ok",false),"Content validation stopped rejecting malformed authored JSON")
	var http_chars:=0
	if OS.has_environment("LABVOLT_OPENAI_FIXTURE_PORT"):
		var base:="http://127.0.0.1:"+OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")+"/v1"
		check(client.set_local_test_endpoint(base) and client.set_session_key("sk-test-12345678901234567890"),"Could not configure local HTTP fixture")
		check(client.configure("gpt-5.4-mini",384,"low",true)==OK,"Could not configure fixture model")
		var prompt:=Validator.prompt(source,{})
		var result: Dictionary=await client.respond_lecture_content(prompt,10.,7500,"curriculum",func():return true)
		http_chars=str(result.get("text","")).length()
		check(result.get("ok",false) and http_chars>16000 and Validator.validate(str(result.get("text","")),source).get("ok",false),"Complete HTTP/SSE lecture request rejected a valid long curriculum: "+str(result.get("error","")))
		var ordinary: Dictionary=await client._request_text(prompt,client.model,7500,"low",true,{},10.)
		check(not ordinary.get("ok",false) and not ordinary.has("text"),"Same long HTTP reply bypassed ordinary dialogue's limit")
	print("LECTURE_RESPONSE_LIMITS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," curriculum_chars=",long_text.length()," http_curriculum_chars=",http_chars," live_ai=false")
	client.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
