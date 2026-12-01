extends SceneTree
## Real course fixtures through the production response decoder and, when a
## local fixture port is supplied, the complete HTTP/SSE request path.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Predefined=preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Segments=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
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
	var obsolete: Dictionary=await client.respond_lecture_content("A complete week curriculum must never be generated.",5.,1000,"curriculum")
	check(not obsolete.get("ok",false) and obsolete.get("error","")=="Unsupported lecture request purpose.","Obsolete whole-week curriculum generation remains callable")
	var plan_limit:=Client._text_response_limit({"subsystem":"lectures","request_purpose":"segment_plan"})
	var assessment_limit:=Client._text_response_limit({"subsystem":"lectures","request_purpose":"assessment"})
	check(Client._transport_response_limit("/responses",false,{"subsystem":"lectures","request_purpose":"segment_plan"})==1048576,"Segment envelope does not have a dedicated bounded budget")
	check(Client._transport_response_limit("/responses",false,{"subsystem":"lectures","request_purpose":"assessment"})==262144 and Client._transport_response_limit("/responses",false,{"request_purpose":"segment_plan"})==262144,"Unrelated requests acquired a larger transport budget")
	check(plan_limit==Segments.MAX_RESPONSE_CHARS and assessment_limit==32000,"Structured response bounds disagree with their validators")
	check(Client._text_response_limit({"request_purpose":"segment_plan"})==16000 and Client._text_response_limit({"subsystem":"lectures","request_purpose":"assessment_review"})==16000,"Ordinary requests or small review replies acquired a larger budget")
	var source:=Sources.build(Provider.new().lesson("ELM253",1,"lecture",420,2,147),{"course_id":"ELM253","week":1,"difficulty":2})
	var curriculum:=Predefined.from_source(source)
	check(curriculum.get("ok",false),"Permanent source fixture is invalid")
	var stage: Dictionary=curriculum.stages[0]
	var fallback:=Segments.fallback(stage,Characters.teacher("dr_volts"))
	check(fallback.get("ok",false),"Complete local segment fixture is invalid")
	var payload:={"version":Segments.VERSION,"segment_id":stage.id,"source_version":stage.source_fingerprint,"minisegments":fallback.plan.minisegments}
	# Legal whitespace exercises the decoder boundary without fabricating new
	# educational claims or pretending this is a measured live-model reply.
	var long_text:=JSON.stringify(payload,"        ")
	if long_text.length()<50000:long_text="{"+" ".repeat(50000-long_text.length())+long_text.substr(1)
	check(long_text.length()>48000 and long_text.length()<plan_limit,"Complete segment fixture did not exercise the former response boundary")
	check(Segments.validate(long_text,stage).get("ok",false),"Long fixture is not a valid complete minisegment plan")
	for path in ["/responses","/chat/completions"]:
		var decoded:=client._read_response(HTTPRequest.RESULT_SUCCESS,200,JSON.stringify(envelope(long_text,path)).to_utf8_buffer(),path,client.model,plan_limit)
		check(decoded.get("ok",false) and decoded.get("text","")==long_text,"Complete long structured response was truncated or rejected: "+path)
		check(not client._decode_body(path,envelope(long_text,path)).get("ok",false),"Ordinary dialogue unexpectedly exceeded its previous limit: "+path)
		var oversized:=JSON.stringify({"untrusted":"x".repeat(plan_limit)})
		var rejected:=client._decode_body(path,envelope(oversized,path),plan_limit)
		check(not rejected.get("ok",false) and not rejected.has("text"),"Oversized structured response was partially accepted: "+path)
		check(not client._decode_body(path,envelope("x".repeat(assessment_limit+1),path),assessment_limit).get("ok",false),"Assessment response exceeded its independent bound")
	var incomplete:=envelope(long_text);incomplete.status="incomplete";incomplete.incomplete_details={"reason":"max_output_tokens"}
	var partial:=client._decode_body("/responses",incomplete,plan_limit)
	check(not partial.get("ok",false) and not partial.has("text") and str(partial.get("partial_text","")).length()<=16000,"Incomplete content was accepted or diagnostic partials became unbounded")
	check(not client._read_response(HTTPRequest.RESULT_SUCCESS,200,"{broken".to_utf8_buffer(),"/responses",client.model,plan_limit).get("ok",false),"Malformed provider JSON passed the transport parser")
	var malformed:=client._decode_body("/responses",envelope("[]"),plan_limit)
	check(malformed.get("ok",false) and not Segments.validate(str(malformed.text),stage).get("ok",false),"Content validation stopped rejecting malformed authored JSON")
	var http_chars:=0
	if OS.has_environment("LABVOLT_OPENAI_FIXTURE_PORT"):
		var base:="http://127.0.0.1:"+OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")+"/v1"
		check(client.set_local_test_endpoint(base) and client.set_session_key("sk-test-12345678901234567890"),"Could not configure local HTTP fixture")
		check(client.configure("gpt-5.4-mini",384,"low",true)==OK,"Could not configure fixture model")
		var prepared:=Segments.prompt(stage,{},Characters.teacher("dr_volts"))
		check(prepared.get("ok",false),"Segment request fixture exceeded its context budget")
		var large_prompt: String=prepared.text.insert(prepared.text.rfind("\n{"),"\nHTTP_FIXTURE_LARGE_PLAN_WIRE")
		var result: Dictionary=await client.respond_lecture_content(large_prompt,10.,10000,"segment_plan",func():return true)
		http_chars=str(result.get("text","")).length()
		check(http_chars>48000 and int(result.get("timing",{}).get("response_bytes",0))>262144,"Large structured fixture did not exercise the old decoder and wire limits")
		check(result.get("ok",false) and Segments.validate(str(result.get("text","")),stage).get("ok",false),"Complete HTTP/SSE request rejected a valid segment plan: "+str(result.get("error","")))
	print("LECTURE_RESPONSE_LIMITS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," segment_plan_chars=",long_text.length()," http_segment_plan_chars=",http_chars," live_ai=false")
	client.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
