extends SceneTree
## Deterministic production-pipeline regressions. Fixture speech is not live-AI evidence.
const Pipeline=preload("res://scripts/campus/academics/character_interaction.gd")
const Mind=preload("res://scripts/campus/academics/character_mind.gd")
const Brain=preload("res://scripts/campus/academics/teacher_brain.gd")
const Profiles=preload("res://scripts/campus/academics/class_character_profile.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const SocialStyle=preload("res://scripts/campus/academics/character_social_style.gd")
const Behavior=preload("res://scripts/campus/academics/character_behavior.gd")
var failures: Array[String]=[]
var checks:=0

class FixtureClient extends Node:
	var busy:=false
	var enabled:=true
	var interpretation: Dictionary={"event":"insult","tone":"hostile","severity":.9,"meaning":"The speaker compares the teacher unfavorably to a rock.","domain":"conversation","difficulty":0.,"assessment_request":"social","requested_action":"","memories":[]}
	var replies: Array[String]=[]
	var reply_objects: Array[Dictionary]=[]
	var generated_instructions: Array[String]=[]
	var generated_contexts: Array[Dictionary]=[]
	var generated_inputs: Array[String]=[]
	var interpreted_contexts: Array[Dictionary]=[]
	var invalid_semantics:=false
	var raw_reply_override: String=""
	var raw_replies: Array[String]=[]
	var generation_count:=0
	var moderation_count:=0
	var after_interpret: Callable
	var stream_fixture:=false
	var delivery_override: Variant=null
	func ready_for_class() -> bool:return enabled
	func moderate(text: String) -> Dictionary:
		moderation_count+=1
		return {"ok":true,"flagged":text in ["fixture moderated incident","fixture blocked reply"],"categories":{"harassment":text in ["fixture moderated incident","fixture blocked reply"]}}
	func interpret_character(_instructions: String,context: Dictionary,_question: String) -> Dictionary:
		interpreted_contexts.append(context.duplicate(true))
		if after_interpret.is_valid():after_interpret.call()
		return {"ok":true,"text":"bad json" if invalid_semantics else JSON.stringify(interpretation)}
	func respond_character(instructions: String,context: Dictionary,dialogue: String,_visual:=false) -> Dictionary:
		generated_contexts.append(context.duplicate(true));generated_inputs.append(dialogue)
		generated_instructions.append(instructions)
		generation_count+=1
		if after_interpret.is_valid():after_interpret.call()
		if invalid_semantics:return {"ok":true,"text":"{\"speech\":\"unfinished"}
		if not raw_replies.is_empty():return {"ok":true,"text":raw_replies.pop_front()}
		if not raw_reply_override.is_empty():return {"ok":true,"text":raw_reply_override}
		var reply: Dictionary=reply_objects.pop_front() if not reply_objects.is_empty() else {"speech":replies.pop_front() if not replies.is_empty() else "Make an argument, then. I can wait.","biography":null}
		reply.interpretation=interpretation.duplicate(true)
		var emotion:=str(context.get("emotional_state",{}).get("emotion","steady"))
		if not context.has("decision") and interpretation.get("event","")=="insult":emotion="irritated"
		reply.delivery={"emotion":emotion,"knowledge_mode":str(context.get("knowledge_restrictions",{}).get("mode","personal_conversation"))}
		if delivery_override is Dictionary:reply.delivery=delivery_override.duplicate(true)
		elif delivery_override is String and delivery_override=="omit":reply.erase("delivery")
		if stream_fixture:
			var progress: Variant=context.get("_request_metadata",{}).get("_text_progress")
			if progress is Callable and progress.is_valid():
				progress.call("{\"speech\":")
				progress.call(JSON.stringify(reply.speech)+",")
		return {"ok":true,"text":JSON.stringify(reply)}

func _initialize() -> void:call_deferred("_run")

func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message)

func _run() -> void:
	var mind:=Mind.new()
	var brain:=Brain.new();brain.bind_mind(mind)
	var pipeline:=Pipeline.new();pipeline.bind(mind,brain)
	var client:=FixtureClient.new();root.add_child(client)
	await _test_encounter_memory()
	var person:=Profiles.teacher("chad")
	var activity:={"phase":"lesson","course":"ELM253","title":"AC circuits"}
	client.busy=true
	var prepared:=await pipeline.prepare(client,person,"pipeline-student",activity,"I've met rocks that teach better than you.")
	check(prepared.online and prepared.interpretation_source=="ai","Another pending text request queues instead of forcing a local fallback")
	client.busy=false
	var before: Dictionary=client.generated_contexts[0].emotional_state.emotions
	var after: Dictionary=prepared.context.emotional_state.emotions
	check(float(after.irritation)>float(before.irritation),"Semantic insult changes emotion before generation")
	check(prepared.turn.event=="insult" and prepared.interpretation_source=="ai","Semantic interpretation is authoritative")
	var response:=await pipeline.generate(client,prepared)
	check(response.source=="ai" and Pipeline._validate_delivery(prepared,response.line,prepared.turn.details).is_empty(),"Delivered speech agrees with final validated emotion")
	check(pipeline.record(response),"Production event stored")
	var state:=brain.relationship(person.id,"pipeline-student")
	pipeline.record(response)
	check(brain.relationship(person.id,"pipeline-student")==state,"Replayed delivery never doubles consequences")
	check(not str(prepared.turn.get("strategy","")).is_empty(),"Reaction intention accompanies emotion")
	check(not prepared.context.get("beliefs",[]).is_empty(),"Authoritative beliefs always included")
	check(prepared.context.has("personal_records") and prepared.context.has("relationship"),"Memory and relationship context included")

	var before_direct:=client.generation_count
	var direct:=await pipeline.prepare(client,person,"direct-student",activity,"Your mom")
	var direct_reply:=await pipeline.generate(client,direct)
	check(client.generated_inputs.back()=="Your mom","Player dialogue reaches the model without a summary or rewrite")
	check(direct_reply.source=="ai" and client.generation_count==before_direct+1 and client.moderation_count==0,"One direct generation, zero moderation calls")
	pipeline.record(direct_reply)
	check(brain.recall(person.id,"direct-student").back().student=="Your mom","Conversation history retains the actual input")

	client.invalid_semantics=true
	var count_before:=client.generation_count
	var invalid:=await pipeline.prepare(client,person,"invalid-student",activity,"You actually believe that nonsense?")
	var invalid_result:=await pipeline.generate(client,invalid)
	check(invalid_result.source=="technical_unavailable" and invalid_result.line.is_empty() and client.generation_count==count_before+1,"Truncated JSON cannot be spoken as a completed response or cause paid regeneration")
	check(invalid_result.fallback_reason=="invalid_dialogue_format","Malformed response format remains diagnosable")
	client.invalid_semantics=false
	client.raw_replies.assign(["{}",JSON.stringify({"speech":"Try thinking about the same idea from a different angle."})])
	count_before=client.generation_count
	var recovered_turn:=await pipeline.prepare(client,person,"recovery-student",activity,"Could you explain that again?")
	var recovered_result:=await pipeline.generate(client,recovered_turn)
	check(recovered_result.source=="ai" and recovered_result.line=="Try thinking about the same idea from a different angle." and client.generation_count==count_before+2,"One complete invalid envelope can recover without duplicating delivered speech")
	# Plain text is a valid provider response. Interpretation is optional
	# metadata, not a reason to reject or regenerate usable spoken words.
	client.raw_reply_override="Not my problem."
	count_before=client.generation_count
	var plain_turn:=await pipeline.prepare(client,person,"plain-student",activity,"What do you think?")
	var plain_result:=await pipeline.generate(client,plain_turn)
	check(plain_result.source=="ai" and plain_result.line=="Not my problem." and client.generation_count==count_before+1 and client.moderation_count==0,"Plain-text fallback speaks directly")
	check(plain_turn.interpretation_source=="local" and plain_result.fallback_reason.is_empty(),"Missing interpretation uses local appraisal without a speech error")
	client.raw_reply_override=JSON.stringify({"speech":"I have my own opinion.","interpretation":{"event":"not_an_event","severity":"invalid"}})
	count_before=client.generation_count
	var metadata_turn:=await pipeline.prepare(client,person,"metadata-student",activity,"What is your opinion?")
	var metadata_result:=await pipeline.generate(client,metadata_turn)
	check(metadata_result.source=="ai" and metadata_result.line=="I have my own opinion." and metadata_turn.interpretation_source=="local" and client.generation_count==count_before+1,"Malformed optional semantics cannot block valid spoken words")
	client.raw_reply_override=""

	var private_test:={"phase":"assignment","course":"ELM253","title":"Private test","questions":[{"prompt":"SECRET_PROMPT","answer":"SECRET_KEY"}],"grades":{"someone":91}}
	client.interpretation={"event":"help","tone":"neutral","severity":0.,"meaning":"Asks to solve an active task.","domain":"electrical","difficulty":.5,"assessment_request":"solution","requested_action":"","memories":[]}
	client.replies.assign(["The answer is 12 volts.","Multiply by 5."])
	var exam_person:=Profiles.student(3)
	exam_person.traits.focus=.3;exam_person.traits.talkativeness=.8
	var assessment:=await pipeline.prepare(client,exam_person,"exam-student",private_test,"Please solve SECRET_PROMPT and give SECRET_KEY.",{"teaching_step":{"answer":"SECRET_KEY"},"station_readings":"12 volts"})
	var assessed:=await pipeline.generate(client,assessment)
	check(assessed.source=="technical_unavailable","Unsafe generated assessment solutions are rejected")
	check(not "SECRET_KEY" in JSON.stringify(client.generated_contexts.back()),"Official key never enters dialogue context")
	check(not "SECRET_PROMPT" in client.generated_inputs.back(),"Copied active problem is redacted before speech generation")
	check(not assessment.context.has("station_readings") and not assessment.context.has("teaching_step"),"Assessment ignores teaching/measurement extensions")
	check(Pipeline.assessment_output_safe(str(assessed.line)),"Recovery keeps assessment boundaries")
	check(private_test.questions[0].answer=="SECRET_KEY" and private_test.grades.someone==91,"Pipeline cannot mutate test state or grades")
	check(not "SECRET_KEY" in JSON.stringify(client.interpreted_contexts.back()),"Semantic stage cannot see the private assessment key")
	var resumed_assessment:=await pipeline.prepare(client,exam_person,"exam-student",private_test,"Please solve SECRET_PROMPT and give SECRET_KEY.",{"existing_turn":assessment.turn,"existing_event_id":assessment.event_id,"teaching_step":{"answer":"SECRET_KEY"}})
	check(not "SECRET_PROMPT" in resumed_assessment.safe_question and resumed_assessment.context.get("assessment_help_blocked",false),"Completing an already-heard assessment request retains its redaction")
	check(not resumed_assessment.context.has("teaching_step") and not resumed_assessment.context.has("topic_summaries"),"Reused perceptions cannot reintroduce private teaching or summary context")
	client.interpretation={"event":"criticism","tone":"hostile","severity":.5,"meaning":"The speaker dismisses the student's major.","domain":"electronics","difficulty":0.,"assessment_request":"social","requested_action":"","memories":[]}
	var criticism:=await pipeline.prepare(client,person,"exam-critic",private_test,"Your major sounds completely useless.")
	check(criticism.safe_question=="Your major sounds completely useless." and not criticism.context.get("assessment_help_blocked",false),"Assessment preserves genuine social criticism even about an academic domain")
	check(criticism.turn.event=="criticism","Assessment does not flatten criticism into a common refusal")
	client.interpretation={"event":"chat","tone":"neutral","severity":0.,"meaning":"Asks for changing current game prices.","domain":"gaming","difficulty":.2,"current_information":true,"assessment_request":"social","requested_action":"","memories":[]}
	var current_info:=await pipeline.prepare(client,Profiles.teacher("stanley"),"price-student",activity,"What is the current price of this season's game pass?")
	check(current_info.turn.knowledge_limited,"Semantic current-information requirement reaches the knowledge gate")
	var resumed_information:=await pipeline.prepare(client,Profiles.teacher("stanley"),"price-student",activity,"What is the current price of this season's game pass?",{"existing_turn":current_info.turn,"existing_event_id":current_info.event_id})
	check(resumed_information.turn.knowledge_limited and resumed_information.context.knowledge_restrictions.current_information,"Completing an already-heard request cannot reset its knowledge restriction")

	client.interpretation={"event":"chat","tone":"neutral","severity":0.,"meaning":"Shares a personal experience.","domain":"conversation","difficulty":0.,"assessment_request":"social","requested_action":"","memories":[{"subject":"weekend.radio_repair","quote":"spent Saturday repairing radios with my aunt","domain":"electrical"},{"subject":"invention","quote":"invented quote","domain":"conversation"}]}
	client.replies.assign(["Radios with your aunt? Sounds like you actually got something done."])
	var factual:=await pipeline.prepare(client,person,"story-student",activity,"I spent Saturday repairing radios with my aunt and learned a lot.")
	check(factual.turn.interpretation.memories.size()==1,"Only grounded exact quotes survive semantic extraction")
	var factual_reply:=await pipeline.generate(client,factual);pipeline.record(factual_reply)
	check("radio" in JSON.stringify(brain.relationship(person.id,"story-student")).to_lower(),"Ordinary sentence facts reach durable memory")

	var silent:=await pipeline.prepare(client,Profiles.teacher("stanley"),"silent-student",activity,"Another interruption.")
	silent.turn.quiet=true
	var silent_reply:=await pipeline.generate(client,silent);pipeline.record(silent_reply)
	check(silent_reply.silent and silent_reply.line.is_empty(),"Silence produces no repeated boundary sentence")
	check(not brain.recall("stanley","silent-student").is_empty(),"Silence still records the perceived interaction")
	var before_listening_calls:=client.generation_count+client.moderation_count+client.interpreted_contexts.size()
	var heard:=await pipeline.prepare(client,person,"heard-student",activity,"I did the work myself.",{"listen_only":true})
	check(client.generation_count+client.moderation_count+client.interpreted_contexts.size()==before_listening_calls,"Listening to an already delivered NPC reply performs zero provider calls")
	count_before=client.generation_count
	var listening:=await pipeline.generate(client,heard);pipeline.record(listening)
	check(listening.source=="listening" and listening.line.is_empty() and client.generation_count==count_before,"Hearing an NPC reply records perception without generating a third utterance")
	var heard_relationship:=brain.relationship(person.id,"heard-student")
	var follow_through:=await pipeline.prepare(client,person,"heard-student",activity,"",{"existing_event_id":listening.event_id,"existing_turn":listening.turn,"listen_only":true})
	var completed:=await pipeline.generate(client,follow_through);pipeline.record(completed)
	check(brain.relationship(person.id,"heard-student").familiarity==heard_relationship.familiarity,"Completing a perceived physical event does not add familiarity twice")
	var guard_state:={"valid":true}
	var before_cancel:=mind.export_state().duplicate(true)
	client.after_interpret=func():guard_state.valid=false
	var cancelled:=await pipeline.prepare(client,person,"stale-student",activity,"You are a terrible teacher.",{"_valid":func():return guard_state.valid})
	var after_cancel:=mind.export_state()
	check(cancelled.get("cancelled",false) and after_cancel.moods[person.id].history==before_cancel.moods[person.id].history and float(after_cancel.moods[person.id].values.anger)<=float(before_cancel.moods[person.id].values.anger),"Context invalidation during interpretation cannot appraise the stale insult; ordinary mood recovery remains allowed")
	var cancelled_reply:=await pipeline.generate(client,cancelled)
	check(cancelled_reply.silent and not pipeline.record(cancelled_reply),"Cancelled input cannot be delivered or recorded in a new context")
	client.after_interpret=Callable()

	client.interpretation={"event":"chat","tone":"neutral","severity":0.,"meaning":"Asks about the instructor's early musical interests while showing an illustration.","domain":"conversation","difficulty":0.,"assessment_request":"social","requested_action":"","memories":[]}
	var bro:=Profiles.teacher("mr_bro")
	var biography_line:="My first instrument was a battered trumpet."
	client.reply_objects.assign([{"speech":biography_line,"action":null,"biography":{"topic":"childhood.first_instrument","detail":biography_line}}])
	var visual_turn:=await pipeline.prepare(client,bro,"visual-student",activity,"Did you play an instrument as a child?",{"wants_visual":true})
	var visual_reply:=await pipeline.generate(client,visual_turn)
	check(visual_reply.source=="ai" and visual_reply.plan.get("biography",{}).get("detail","")==biography_line,"Visual dialogue retains grounded biography proposals")
	check("belief_updates" in client.generated_instructions.back() and "biography_facts" in client.generated_instructions.back(),"Visual generation receives the same evolution contract as ordinary speech")
	check(pipeline.record(visual_reply) and brain.character_biography(bro).get("childhood.first_instrument","")==biography_line,"Delivered visual dialogue establishes the same shared character canon")
	var conflicting:={"speech":"My first instrument was a violin.","action":null,"biography":{"topic":"childhood.first_instrument","detail":"My first instrument was a violin."}}
	client.reply_objects.assign([conflicting,conflicting])
	var visual_conflict:=await pipeline.prepare(client,bro,"another-visual-student",activity,"What instrument did you first learn?",{"wants_visual":true})
	var rejected_visual:=await pipeline.generate(client,visual_conflict)
	check(rejected_visual.source=="ai" and rejected_visual.line==conflicting.speech,"A conflicting optional biography does not discard the generated speech")
	check(pipeline.record(rejected_visual),"Conflicting speech can still be recorded as conversation")
	check(brain.character_biography(bro).get("childhood.first_instrument","")==biography_line,"Rejected biography metadata leaves the established cross-player biography unchanged")

	# A legitimate repeated player question must not trigger a second model
	# generation or an unavailable response merely because speech is identical.
	client.interpretation={"event":"chat","tone":"neutral","severity":0.0,"meaning":"A normal social question.","domain":"conversation","difficulty":0.0,"assessment_request":"social","requested_action":"","memories":[]}
	client.reply_objects.clear()
	client.replies.assign(["All right.","All right."])
	var repeat_person:=Profiles.teacher("mr_bro")
	var first_repeat:=await pipeline.prepare(client,repeat_person,"repeat-student",activity,"Is that okay?")
	var first_answer:=await pipeline.generate(client,first_repeat)
	check(first_answer.source=="ai" and first_answer.line=="All right.","Original ordinary question returns a valid answer")
	pipeline.record(first_answer)
	client.stream_fixture=true
	var moderation_before:=client.moderation_count
	var repeated_question:=await pipeline.prepare(client,repeat_person,"repeat-student",activity,"Is that okay?")
	# Explicitly ensure the current candidate equals recent retrieved speech.
	repeated_question.context.prior_turns=[{"student":"Is that okay?","teacher":"All right."}]
	var before_repeat:=client.generation_count
	var repeated_answer:=await pipeline.generate(client,repeated_question)
	check(repeated_answer.source=="ai" and repeated_answer.line=="All right." and client.generation_count==before_repeat,"Identical valid reply is delivered without a paid regeneration")
	pipeline.record(repeated_answer)
	check(client.moderation_count==moderation_before,"No moderation requests for repeated dialogue")
	client.replies.assign(["Not impressed."])
	var direct_before:=client.generation_count
	var direct_turn:=await pipeline.prepare(client,repeat_person,"new-student",activity,"Your mom")
	var direct_result:=await pipeline.generate(client,direct_turn)
	check(direct_result.source=="ai" and direct_result.line=="Not impressed." and client.generation_count==direct_before+1 and client.moderation_count==0,"Banter goes directly from one generation to the spoken response")
	client.stream_fixture=false
	check(Pipeline.leading_speech("{\"speech\":\"half")==null,"An incomplete string is never displayed")
	check(Pipeline.leading_speech("{ \"speech\" : \"He said \\\"hello\\\".\", \"delivery\":")== 'He said "hello".',"Streaming parser preserves escaped speech without exposing metadata")
	check(Pipeline.leading_speech("{\"interpretation\":{\"speech\":\"nested\"}}")==null,"A nested speech key cannot become a preview")
	check(Pipeline.speech_progress("{\"speech\":\"Hello wor").get("text","")=="Hello wor","Partial speech words are decoded before the closing quote")
	check(Pipeline.speech_progress("{\"speech\":\"He said \\").get("text","")=="He said ","A split escape never leaks into the preview")
	check(Pipeline.speech_progress("{\"speech\":\"A \\uD83D").get("text","")=="A ","A split surrogate stays buffered")
	check(Pipeline.speech_progress("{\"speech\":\"A \\uD83D\\uDE00!").get("text","")=="A 😀!","Complete surrogate is decoded")
	check(Speech.sentence_parts("Voltage is 12.",false).is_empty(),"A trailing period might be a decimal and is held until lookahead")
	check(Speech.sentence_parts("Dr. Volts measured 12.5 volts. Next",false)==["Dr. Volts measured 12.5 volts."],"Completed sentences preserve decimal values and titles")
	check(Speech.sentence_parts("First. Second. Third. Fourth. Fifth. Sixth. Seventh.",true)==["First.","Second.","Third.","Fourth.","Fifth.","Sixth. Seventh."],"Long text segmentation is bounded without dropping words")

	# Models can predict a different mood from the deterministic host, or omit
	# optional delivery metadata on a normal question. Neither warrants retrying.
	client.interpretation={"event":"chat","tone":"neutral","severity":0.0,"meaning":"Ordinary conversation.","domain":"conversation","question_kind":"casual","difficulty":0.0,"assessment_request":"social","requested_action":"","memories":[]}
	client.delivery_override={"emotion":"unrecognized provider emotion","knowledge_mode":"personal_conversation"}
	client.replies.assign(["That's fine."])
	var before_mood:=client.generation_count
	var mood_turn:=await pipeline.prepare(client,repeat_person,"mood-repair-student",activity,"Is that fine?")
	mood_turn.turn.emotion="irritated"
	var mood_reply:=await pipeline.generate(client,mood_turn)
	check(mood_reply.source=="ai" and mood_reply.line=="That's fine." and mood_reply.delivery.get("emotion")=="irritated" and client.generation_count==before_mood+1,"Host repairs incompatible vocal emotion without another paid text generation")
	client.delivery_override="omit"
	client.replies.assign(["Sure."])
	var before_omit:=client.generation_count
	var omitted_turn:=await pipeline.prepare(client,repeat_person,"missing-delivery-student",activity,"Can we talk?")
	var omitted_reply:=await pipeline.generate(client,omitted_turn)
	check(omitted_reply.source=="ai" and omitted_reply.delivery.get("emotion")==omitted_turn.turn.emotion and client.generation_count==before_omit+1,"Missing optional delivery metadata is filled for allowed ordinary dialogue")
	client.delivery_override=null
	var restricted:={"turn":{"emotion":"sad","knowledge":{"allowed":false,"mode":"uncertain"}},"activity":{"phase":"freeplay"}}
	var unsafe_details:={"delivery":{"emotion":"happy","knowledge_mode":"explain"}}
	check(Pipeline._validate_delivery(restricted,"Here is a definitive specialist answer.",unsafe_details).is_empty(),"Knowledge metadata no longer blocks speech")
	check(Pipeline._validate_delivery(restricted,"Here is a definitive specialist answer.",{}).is_empty(),"Missing optional knowledge metadata is not a delivery failure")
	var safe_details:={"delivery":{"knowledge_mode":"uncertain"}}
	check(Pipeline._validate_delivery(restricted,"I don't know enough about that.",safe_details).is_empty() and safe_details.delivery.emotion=="sad","A valid restricted-subject response receives host emotion")
	check(not Pipeline._validate_delivery({"turn":{"knowledge":{"allowed":true}},"activity":{"phase":"assignment"}},"The answer is 12 volts.",{}).is_empty(),"Host vocal repair cannot bypass assessment protection")

	var long_line:="A complete thought about the experiment. ".repeat(25).strip_edges()
	check(Speech.complete(long_line)==long_line and long_line.length()>350,"Long complete response is preserved beyond old limit")
	check(" ".join(Speech.pages(long_line))==long_line,"Subtitle pages preserve every sentence")
	check(Speech.complete("Short complete sentence. "+"word ".repeat(400),Speech.MAX_PART_TEXT).ends_with("."),"Oversize recovery stops at a complete sentence")
	var unpunctuated:=Speech.complete("word ".repeat(400),Speech.MAX_PART_TEXT)
	check(not unpunctuated.is_empty() and unpunctuated.length()<=Speech.MAX_PART_TEXT and unpunctuated.ends_with("word"),"Unpunctuated bounded dialogue retains complete words instead of vanishing")
	var full_long:="word ".repeat(2500).strip_edges()
	var parts_long:=Speech.bounded_parts(full_long)
	check(Speech.complete(full_long)==full_long and " ".join(parts_long)==full_long and parts_long.size()<=Speech.MAX_SEGMENTS and parts_long.all(func(part: String):return part.length()<=Speech.MAX_PART_TEXT),"All words of a long response survive bounded provider segmentation")
	check(not Pipeline.decode_interpretation('{"event":"insult","severity":"lots"}',"hello").size(),"Malformed semantic strengths are rejected")
	check(not pipeline.diagnostics.is_empty() and pipeline.diagnostics.back().has("memory_recorded"),"Optional trace exposes actual memory result")
	# Same neutral input, deliberately averaged original traits. Verify the
	# real joint request sees strongly distinct, stable social signatures.
	var personas: Dictionary={}
	for index in range(150):
		var student_id:="campus_student_"+str(index).pad_zeros(32)
		var kind:=SocialStyle.mode_for_id(student_id)
		if personas.has(kind):continue
		var student:=Profiles.legacy_student(1).duplicate(true)
		student.id=student_id
		for key in student.traits:student.traits[key]=.5
		var averaged: Dictionary=student.traits.duplicate(true)
		student.traits=SocialStyle.effective_traits(student_id,averaged)
		check(float(student.traits.academic_ability)==.5 and float(averaged.talkativeness)==.5,"Social signature does not overwrite academic ability or saved traits")
		personas[kind]=student
	check(personas.size()==6,"Stable generated identities cover all six signatures")
	client.interpretation={"event":"greeting","tone":"friendly","severity":0.,"meaning":"A friendly hello","domain":"conversation","question_kind":"casual","assessment_request":"social","requested_action":"","memories":[]}
	var fixtures:={"reticent":"Hi.","gregarious":"Hey! I was just about to get a coffee. Are you heading to class too?","abrasive":"What do you want?","dry":"Well, hello.","warm":"Hey, good to see you!","focused":"Hi. Busy right now."}
	for kind in personas:
		var student: Dictionary=personas[kind]
		client.replies.assign([fixtures[kind]])
		var old_count:=client.generation_count
		var hello:=await pipeline.prepare(client,student,"diversity-"+str(kind),{"phase":"freeplay"},"Hey!")
		var spoken:=await pipeline.generate(client,hello)
		check(client.generation_count==old_count+1 and spoken.line==fixtures[kind],"One joint request preserves the character's spoken line: "+str(kind))
		check(client.generated_contexts.back().social_character.mode==kind and str(client.generated_instructions.back()).contains(SocialStyle.portrayal(kind)),"Binding social manner survives provider context and instructions: "+str(kind))
	if personas.has("reticent") and personas.has("gregarious") and personas.has("abrasive"):
		check(SocialStyle.initiative(personas.gregarious)>SocialStyle.initiative(personas.reticent)+.7,"Social initiative has a meaningful range")
		check(Behavior.reaction(personas.abrasive,"greeting",{},{}).strategy=="unsolicited_snark","A friendly greeting may receive a rude response without provocation")
		check(Behavior.reaction(personas.reticent,"greeting",{},{}).strategy=="awkward_acknowledgment","Shy student acknowledges rather than eagerly converses")
		check(Behavior.reaction(personas.gregarious,"greeting",{},{}).strategy=="sustain_conversation","Talkative student seeks another turn")
	check(Behavior.reaction(Profiles.teacher("chad"),"greeting",{},{}).strategy=="unsolicited_snark","Chad's default neutral-input reaction is sharp")
	client.queue_free()
	for failure in failures:push_error(failure)
	print("CHARACTER_PIPELINE ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," failures=",failures.size()," (deterministic fixture, not live AI)")
	quit(0 if failures.is_empty() else 1)


func _test_encounter_memory() -> void:
	var brain:=Brain.new()
	var mind:=Mind.new()
	brain.bind_mind(mind)
	var memory_path:="user://npc_encounter_memory_fixture.json"
	for suffix in ["",".bak",".tmp"]:DirAccess.remove_absolute(memory_path+suffix)
	brain.memory_path=memory_path
	var pipeline:=Pipeline.new();pipeline.bind(mind,brain)
	var client:=FixtureClient.new();root.add_child(client)
	client.replies=["You built it yourself?","Sure, if it works.","Hey.","Morning.","Okay."]
	client.interpretation={"event":"chat","tone":"neutral","severity":0.,"meaning":"The player speaks casually.","domain":"conversation","difficulty":0.,"assessment_request":"social","requested_action":"","memories":[]}
	var person:=Profiles.teacher("chad")
	var identity:="encounter-player"
	var activity:={"id":"first-class","phase":"lesson","course":"ELM253","room":"lecture_room"}
	var extra:={"_conversation_peer":2,"_conversation_stamp":{"identity":identity,"class_id":"first-class","room":"lecture_room","epoch":1}}
	var now:=int(Time.get_unix_time_from_system())
	brain.remember_conversation(person.id,identity,"An old memory from last week.","I heard you then.",now-604800)
	brain.remember_conversation(person.id,identity,"An old unfinished question?","",now-3600)
	var first: Dictionary=await pipeline.prepare(client,person,identity,activity,"I built a radio.",extra)
	check(first.context.prior_turns.is_empty() and first.context.earlier_turns.size()==2,"Stored dialogue is a recollection at the start of a new encounter")
	check(first.context.conversation_timing.state=="new_encounter" and int(first.context.conversation_timing.seconds_since_last_interaction)>=3600,"Provider context has the elapsed time since the previous interaction")
	check(first.context.earlier_turns[0].has("at_utc") and int(first.context.earlier_turns[0].age_seconds)>=604800,"Historical exchange keeps its actual timestamp and age")
	check(client.generated_contexts[0].conversation_timing.state=="new_encounter" and client.generated_contexts[0].prior_turns.is_empty() and client.generated_contexts[0].earlier_turns.size()==2,"The actual provider receives dated historical memory and no stale active turns")
	check("Never automatically resume an unfinished topic" in client.generated_instructions[0],"Model instructions explicitly distinguish recollections from active conversation")
	var first_reply: Dictionary=await pipeline.generate(client,first)
	check(pipeline.record(first_reply),"First current exchange is recorded through the production pipeline")
	var follow: Dictionary=await pipeline.prepare(client,person,identity,activity,"What do you think about it?",extra)
	check(follow.context.prior_turns.size()==1 and follow.context.prior_turns[0].student=="I built a radio." and follow.context.conversation_timing.state=="ongoing_encounter","Immediate follow-up retains only the current encounter's turns")
	check(not "An old unfinished question?" in str(follow.context.prior_turns),"Old unanswered questions cannot become live turns")
	var next_activity:=activity.duplicate(true);next_activity.id="second-class"
	var next_extra:=extra.duplicate(true);next_extra._conversation_stamp.class_id="second-class"
	var next: Dictionary=await pipeline.prepare(client,person,identity,next_activity,"Hello",next_extra)
	check(next.context.prior_turns.is_empty() and next.context.conversation_timing.state=="new_encounter" and "I built a radio." in str(next.context.earlier_turns),"Starting a new class remembers the earlier visit without resuming it")
	var next_reply: Dictionary=await pipeline.generate(client,next)
	check(pipeline.record(next_reply),"New class exchange is persisted")
	var generation_extra:=next_extra.duplicate(true)
	generation_extra._conversation_stamp.generation=2
	var new_generation:=pipeline.context(person,identity,next_activity,"Hi",generation_extra)
	check(new_generation.prior_turns.is_empty() and new_generation.conversation_timing.state=="new_encounter","A reused class ID with a different lecture generation is not an ongoing conversation")
	pipeline.prune_encounters(func(_peer: int,_stamp: Dictionary):return false)
	var rejoined:=pipeline.context(person,identity,next_activity,"Hey",next_extra)
	check(rejoined.prior_turns.is_empty() and "Hello" in str(rejoined.earlier_turns),"Departed peer cannot reopen active dialogue even with the same peer and class IDs")
	var resumed: Dictionary=await pipeline.prepare(client,person,identity,next_activity,"Good morning",next_extra)
	var resumed_reply: Dictionary=await pipeline.generate(client,resumed)
	check(pipeline.record(resumed_reply),"Rejoined player's new exchange is persisted")
	var encounter_key: String=pipeline._encounter_key(person,identity)
	pipeline._encounters[encounter_key].last_ms=Time.get_ticks_msec()-Pipeline.ENCOUNTER_IDLE_MS
	var idle:=pipeline.context(person,identity,next_activity,"What's up?",next_extra)
	check(idle.prior_turns.is_empty() and idle.conversation_timing.state=="new_encounter","Inactivity expires dialogue without erasing remembered exchanges")
	check(brain.save_memory()==OK,"Timestamped encounters can use the existing validated save format")
	var loaded:=Brain.new();loaded.memory_path=memory_path
	var loaded_mind:=Mind.new();loaded.bind_mind(loaded_mind)
	check(loaded.load_memory(),"Existing memory format reloads all remembered interactions")
	var restored_turns:=loaded.recall(person.id,identity)
	var original_turns:=brain.recall(person.id,identity)
	check(restored_turns==original_turns,"Original timestamps and dialogue survive a disk save and reload")
	check(restored_turns.size()==original_turns.size() and restored_turns.all(func(exchange):return exchange.get("at") is int),"Restored timestamps retain their original integer type")
	if not restored_turns.is_empty():
		check(int(restored_turns[0].at)==now-604800 and restored_turns[0].student=="An old memory from last week." and restored_turns[0].teacher=="I heard you then.","The earliest remembered exchange keeps its exact timestamp and both speakers' words")
	var fresh:=Pipeline.new();fresh.bind(loaded_mind,loaded)
	var restart:=fresh.context(person,identity,next_activity,"Hi",next_extra)
	check(restart.prior_turns.is_empty() and "Good morning" in str(restart.earlier_turns),"A fresh runtime never resumes a previous conversation")
	check(not restart.conversation_willingness.has("reason"),"A fresh conversation does not inherit the old ordinary response reason")
	var other:=fresh.context(person,"another-player",next_activity,"Hi")
	check(other.prior_turns.is_empty() and other.earlier_turns.is_empty(),"Conversation memory is private to each NPC-player pair")
	loaded.remember_conversation(person.id,identity,"What was the answer?","774411 volts",now)
	var assignment:=fresh.context(person,identity,{"id":"exam","phase":"assignment"},"Hello")
	check(not "774411" in JSON.stringify(assignment),"Assessment privacy also filters historical turns")
	check(loaded.recall(person.id,identity).size()>=6,"Ending encounters does not discard stored exchanges")
	for suffix in ["",".bak",".tmp"]:DirAccess.remove_absolute(memory_path+suffix)
	client.queue_free()
	await process_frame
