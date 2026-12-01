extends SceneTree
## Production context reduction and final HTTP-envelope construction. Transport
## is intercepted after serialization; no credentials, provider, or audio used.
const Context=preload("res://scripts/campus/ai/classroom_ai_context.gd")
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
class EnvelopeClient extends "res://scripts/campus/ai/host_openai_client.gd":
	var sent: Array[Dictionary]=[]
	func _call(_method: HTTPClient.Method,_path: String,payload: Dictionary,_needs_enabled: bool,_draft := {},_timeout := 180.0,_purpose := "") -> Dictionary:
		sent.append(payload.duplicate(true))
		return {"ok":true,"text":"{\"speech\":\"A current measures charge passing each second.\"}"}

func _initialize() -> void:run.call_deferred()

func run() -> void:
	create_timer(25.).timeout.connect(func():printerr("SEMANTIC_CONTEXT_BUDGET TIMEOUT");quit(1))
	var board: Dictionary={"id":"board-4","active_id":"current","erasing":false,"objects":[]}
	for i in 24:
		var points: Array=[]
		for n in 384:points.append([n,n*2.0])
		board.objects.append({"id":"current" if i==0 else "obj-"+str(i),"kind":"text","text":"I = Q/t" if i==0 else "Previous circuit note "+str(i),"label":"Charge passing each second","position":Vector2(i*30,300),"size":Vector2(120,60),"paths":[points],"fact_id":"current"})
	var context:={"character":{"id":"mr_bro","name":"Mr Bro","role":"teacher"},"authored_identity":{"personality":"Careless gym enthusiast; consult notes for technical detail.","speech_style":"Casual and brief."},"emotional_state":{"emotion":"tired"},"assessment_rules":"Do not disclose assessment answers.","official_communication":true,"teaching_step":{"title":"Electrical quantities","concept_requirements":[{"id":"current","explanation":"Current is charge passing a point each second.","formula":"I = Q/t","variables":{"I":"ampere (A)","Q":"coulomb (C)","t":"second (s)"}}],"board_note":board},"memories":[],"prior_turns":[{"student":"What is an ampere?","teacher":"One coulomb passing each second."},{"student":"Does charge disappear?","teacher":"Charge is conserved."}],"diagnostic_history":"private runtime trace"}
	for i in 90:context.memories.append({"description":"Retrieved memory "+str(i)+": "+"A past conversation. ".repeat(65)})
	var question:="Explain the last word: ampere."
	var reduced:=Context.budget("Teach accurately in character.",context,question)
	assert(reduced.ok and reduced.context_chars<=Client.MAX_CHARACTER_INPUT_CHARS)
	assert(reduced.before_chars>90000 and reduced.context_chars<reduced.before_chars/3)
	var parsed: Dictionary=JSON.parse_string(reduced.input)
	assert(parsed.player_dialogue==question)
	assert(parsed.context.character==context.character and parsed.context.authored_identity==context.authored_identity)
	assert(parsed.context.teaching_step.concept_requirements==context.teaching_step.concept_requirements)
	assert(parsed.context.assessment_rules==context.assessment_rules)
	assert(not "paths" in reduced.input and not "diagnostic_history" in reduced.input)
	assert(parsed.context.teaching_step.board_note.objects[0].state=="writing")
	assert(float(parsed.context.teaching_step.board_note.objects[0].position[0])==0. and float(parsed.context.teaching_step.board_note.objects[0].position[1])==300.)
	assert(context.teaching_step.board_note.objects[0].has("paths") and context.memories.size()==90,"Reduction must not mutate host geometry or persistent memories")
	for purpose in Context.PURPOSES:
		var built:=Context.build(purpose,context)
		assert(built.request_purpose==purpose and not "paths" in JSON.stringify(built))
		assert(built.has("teaching_step")== (purpose!="conversation"))
	var production:=context.duplicate(true)
	production.teaching_step.predefined_curriculum=true
	production.teaching_step.trusted_facts=production.teaching_step.concept_requirements.duplicate(true)
	production.teaching_step.presentation_slide={"pages":["Duplicate prose. ".repeat(5000)]}
	var projected:=Context.budget("Teach accurately.",production,question)
	assert(projected.ok and not "presentation_slide" in projected.input and not "trusted_facts" in projected.input)
	assert(projected.context.teaching_step.concept_requirements==context.teaching_step.concept_requirements)
	var client:=EnvelopeClient.new();root.add_child(client)
	var response: Dictionary=await client.respond_character("Teach accurately in character.",context,question)
	assert(response.ok and client.sent.size()==1)
	assert(response.request_chars==JSON.stringify(client.sent[0]).length())
	assert(response.request_chars<=Client.MAX_CHARACTER_REQUEST_CHARS)
	var outgoing: Dictionary=JSON.parse_string(client.sent[0].input[-1].content)
	assert(outgoing.player_dialogue==question and outgoing.context.teaching_step.concept_requirements==context.teaching_step.concept_requirements)
	var impossible:=context.duplicate(true)
	impossible.teaching_step.concept_requirements[0].explanation="Required fact. ".repeat(3000)
	var rejected: Dictionary=await client.respond_character("Teach accurately.",impossible,question)
	assert(not rejected.ok and client.sent.size()==1 and "Required" in rejected.error)
	var oversized_instruction: Dictionary=await client.respond_character("x".repeat(Client.MAX_CHARACTER_INSTRUCTION_CHARS+1),context,question)
	assert(not oversized_instruction.ok and client.sent.size()==1)
	# Escaping expands the wire body. Reducing optional retrieval must be based
	# on that final envelope, not just the decoded input strings.
	var escaped: Dictionary=await client.respond_character("\"".repeat(14000),context,question)
	assert(escaped.ok and client.sent.size()==2)
	assert(escaped.request_chars==JSON.stringify(client.sent[-1]).length() and escaped.request_chars<=Client.MAX_CHARACTER_REQUEST_CHARS)
	assert(escaped.context_chars<response.context_chars)
	var too_large: Dictionary=await client.respond_lecture_content("\"".repeat(22000),10.,7000,"segment_plan")
	assert(not too_large.ok and too_large.request_chars>24000 and client.sent.size()==2,"Structured planning also measures actual wire escaping before sending")
	print("SEMANTIC_CONTEXT_BUDGET_DATA "+JSON.stringify({"before_chars":reduced.before_chars,"after_chars":reduced.context_chars,"wire_chars":response.request_chars,"build_ms":reduced.build_ms,"removed_categories":reduced.reduced_fields,"source":"synthetic mature memory and 24-object board; not live provider usage"}))
	client.queue_free();await process_frame
	print("SEMANTIC_CONTEXT_BUDGET PASS")
	quit(0)
