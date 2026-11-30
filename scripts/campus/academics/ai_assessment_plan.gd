extends RefCounted
## The model authors the focus and variation of a class assessment. The course
## provider compiles that plan into verified questions, instruments and keys.
const FOCUS := {
	"method":"Show the method you used and check your result against the data.",
	"evidence":"Use the given data and label the evidence that supports each result.",
	"comparison":"Compare your result with the given conditions and explain any differences in your working."
}
const KEPT_FIELDS := ["assessment_id","official_curriculum_id","official_assessment_title","assessment_policy","course_attempt","gradebook_assessment_id","gradebook_identity_version"]
const DcQuestions=preload("res://scripts/campus/courses/dc_assignments.gd")
const Authored=preload("res://scripts/campus/academics/authored_assessment.gd")

static func curriculum_evidence(presentation: Dictionary) -> Array[String]:
	var evidence: Array[String]=[]
	var sentences:=RegEx.create_from_string("[^.!?\\n]+(?:[.!?](?!\\s|$)[^.!?\\n]*)*[.!?]?")
	for stage: Dictionary in presentation.get("stages",[]):
		if stage.get("class_objective","")=="check" or stage.get("supplementary",false):continue
		var steps: Array=stage.get("steps",[])
		if steps.is_empty():steps=Array(str(stage.get("text",stage.get("caption",""))).split("\n",false))
		for step in steps:
			var line:=str(step.get("text","") if step is Dictionary else step).strip_edges()
			for found in sentences.search_all(line):
				var statement:=found.get_string().strip_edges()
				if statement.length()>=24 and statement.length()<=300 and statement not in evidence:evidence.append(statement)
				if evidence.size()>=32:return evidence
	return evidence

static func prompt(project: Dictionary, board: Dictionary, evidence: Array[String]=[], allow_ohms_law: bool=false, allow_dc_power: bool=false, allow_dc_energy: bool=false, diagram_targets: Array=[]) -> String:
	var context := {
		"course":project.get("course_id",""),"week":project.get("week",0),
		"format":project.get("kind",""),"difficulty":project.get("difficulty",0),
		"title":str(project.get("title","")).left(160),
		"lesson":str(board.get("title","")).left(120),
		"worked_material":str(board.get("text","")).left(600)
	}
	context.taught_statements=evidence
	context.ohms_law_application=allow_ohms_law
	context.dc_power_application=allow_dc_power
	context.dc_energy_application=allow_dc_energy
	context.diagram_targets=diagram_targets
	return """Prepare an assessment based on the supplied class. Select method, evidence, or comparison for the focus
and choose three distinct scenario integers from 1 through 4096 for the course engine's applied problems.
If there are enough taught statements, author three or four concept questions from different statements.
Choose a meaningful exact phrase of 2 to 64 characters that occurs once in each source statement; the game
can verify that the answer appears in the taught material. You may write a standalone question using "prompt" and
"standalone":true when the exact phrase directly and unambiguously answers that question. Otherwise the
game will replace that phrase with a blank in the source statement. Supply three distinct, credible,
definitively incorrect phrases that fit the question. Avoid synonyms, ambiguous statements, and questions
that only test spelling. Never include the answer phrase in the question itself.
For a blank testing a single standard term, you may instead use "format":"short_answer" and omit
distractors. Use this only when the wording makes the expected term unambiguous.
Also author two or three distinct concise explanation questions in "explanations" when the taught
material supports them, each
with "prompt" and "sources" containing one to three zero-based taught statement indices.
Where appropriate, ask students to connect related concepts or explain a practical scenario.
Each question must be fully answerable using its cited statements and must not require an
untaught calculation or outside information. These statements form the grading rubric.
Use zero-based source indices and reply with only JSON in this format:
{"focus":"method","scenarios":[37,526,1044],"concepts":[{"source":0,"prompt":"A specific question about the source?","standalone":true,"blank":"exact phrase","distractors":["a","b","c"]}],"explanations":[{"prompt":"Explain a relationship in the taught material.","sources":[0,1]}]}
Use an empty concepts list when no suitable fact is supplied. When ohms_law_application is true,
you may also include "calculation":{"volts":9,"ohms":2200,"find":"current"}. Choose a voltage from
1 to 24 V and a resistance from 100 to 100000 ohms, and choose current, voltage, or resistance as
the unknown. If dc_power_application is true, you may instead include
"calculation":{"type":"dc_power","volts":12,"milliamps":200} to ask for power in watts.
Choose 1 to 24 V and 10 to 2000 mA. If dc_energy_application is true, you may use type
"dc_energy" with the same inputs plus "seconds" from 10 to 600, and the game will ask for
energy in joules. Supply only inputs and the chosen unknown. If diagram_targets is nonempty,
you may include "diagram_target" with one listed resistor ID to ask students to read its voltage from the circuit.
Course context: %s""" % JSON.stringify(context)

static func parse(text: String) -> Dictionary:
	if text.length()>4096:return {}
	var raw: Variant=JSON.parse_string(text)
	if not raw is Dictionary or not raw.get("focus") is String or not FOCUS.has(raw.focus):
		return {}
	for field in raw:
		if field not in ["focus","scenarios","concepts","explanations","calculation","diagram_target"]:return {}
	var scenarios: Variant=raw.get("scenarios")
	if not scenarios is Array or scenarios.size()!=3:return {}
	var selected: Array[int]=[]
	for value in scenarios:
		if not (value is int or value is float) or not is_finite(float(value)) or float(value)!=floorf(float(value)) or value<1 or value>4096 or int(value) in selected:
			return {}
		selected.append(int(value))
	return {"focus":raw.focus,"scenarios":selected,"concepts":raw.get("concepts",[]),"explanations":raw.get("explanations",[]),"calculation":raw.get("calculation",{}),"diagram_target":raw.get("diagram_target","")}

static func compile_explanations(drafts: Variant,evidence: Array[String]) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if not drafts is Array:return result
	for draft in drafts:
		if result.size()>=3:break
		if not draft is Dictionary:continue
		var question: Variant=draft.get("prompt")
		var sources: Variant=draft.get("sources")
		if not question is String or question.length()<15 or question.length()>240 or question!=question.strip_edges() or "\n" in question or "\r" in question:continue
		if not sources is Array or sources.is_empty() or sources.size()>3:continue
		if result.any(func(existing: Dictionary):return str(existing.prompt).nocasecmp_to(question)==0):continue
		var rubric: Array[String]=[]
		for source in sources:
			if not (source is int or source is float) or not is_finite(float(source)) or float(source)!=floorf(float(source)) or int(source)<0 or int(source)>=evidence.size():break
			var statement:=evidence[int(source)]
			if statement in rubric:break
			rubric.append(statement)
		if rubric.size()!=sources.size():continue
		result.append({"prompt":question,"options":[],"answer_type":"explanation","rubric":rubric,"answer":"","unit":"","explanation":" ".join(rubric)})
	return result

static func diagram_questions(project: Dictionary,presentation: Dictionary) -> Dictionary:
	if project.get("kind","")!="lecture" or project.get("course_id","")!="ETY155":return {}
	var diagram: Dictionary=presentation.get("diagram",{})
	if not presentation.get("stages",[]).any(func(stage: Dictionary):return not stage.get("supplementary",false) and stage.get("diagram",{})==diagram):return {}
	var parts: Array=diagram.get("parts",[])
	if diagram.get("kind","")!="netlist" or parts.size()<2 or parts.size()>5:return {}
	for part in parts:
		if not part is Dictionary:return {}
	var labels: Array[String]=[]
	for part: Dictionary in parts:
		var id:=str(part.get("id",""))
		if id.is_empty() or id in labels:return {}
		labels.append(id)
	var sources:=parts.filter(func(part: Dictionary):return part.get("kind","")=="V")
	if sources.size()!=1:return {}
	var source: Dictionary=sources[0]
	var value: Variant=source.get("value")
	if not (value is int or value is float):return {}
	var volts:=absf(float(value))
	if not is_finite(volts) or volts<=0. or str(source.get("a","")).is_empty() or str(source.get("b","")).is_empty() or source.a==source.b:return {}
	var targets: Dictionary={}
	for part: Dictionary in parts:
		if part.get("kind","")!="R" or [part.get("a",""),part.get("b","")] not in [[source.a,source.b],[source.b,source.a]]:continue
		var label:=str(part.get("id",""))
		if label.is_empty() or targets.has(label):return {}
		var question:=DcQuestions.numeric("Use the circuit below. What is the magnitude of the voltage across %s?"%label,volts,"V",
			"Both terminals connect to the same two nodes as the ideal voltage source. Components connected across the same two nodes share the same voltage magnitude.")
		question.diagram=diagram.duplicate(true)
		targets[label]=question
	return targets

static func taught_ohms_law(project: Dictionary,presentation: Dictionary) -> bool:
	if project.get("kind","")!="lecture" or project.get("course_id","")!="ETY155":return false
	for stage: Dictionary in presentation.get("stages",[]):
		var formulas:=str(stage.get("formulas","")).replace(" ","").to_upper().split(";",false)
		if "V=IR" in formulas or "I=V/R" in formulas:return true
	return false

static func taught_dc_power(project: Dictionary,presentation: Dictionary) -> bool:
	if project.get("kind","")!="lecture" or project.get("course_id","")!="ETY155":return false
	return _taught_formula(presentation,"\\bP\\s*=\\s*(?:V\\s*[×·*]?\\s*I|I\\s*[×·*]?\\s*V)\\b")

static func _taught_formula(presentation: Dictionary,pattern: String) -> bool:
	var equation:=RegEx.create_from_string(pattern)
	for stage: Dictionary in presentation.get("stages",[]):
		if stage.get("supplementary",false):continue
		for field in ["formulas","text","worked"]:
			if equation.search(str(stage.get(field,"")))!=null:return true
	return false

static func compile_dc_power(draft: Dictionary,energy: bool=false) -> Dictionary:
	var volts: Variant=draft.get("volts")
	var milliamps: Variant=draft.get("milliamps")
	if not (volts is int or volts is float) or not (milliamps is int or milliamps is float):return {}
	if not is_finite(float(volts)) or not is_finite(float(milliamps)) or volts<1. or volts>24. or milliamps<10. or milliamps>2000.:return {}
	var displayed_volts:=String.num(float(volts),3)
	var displayed_milliamps:=String.num(float(milliamps),3)
	var watts:=displayed_volts.to_float()*displayed_milliamps.to_float()/1000.
	if energy:
		var seconds: Variant=draft.get("seconds")
		if not (seconds is int or seconds is float) or not is_finite(float(seconds)) or seconds<10. or seconds>600.:return {}
		var displayed_seconds:=String.num(float(seconds),3)
		return DcQuestions.numeric("A DC device draws %s mA at %s V for %s s. Calculate the energy it consumes in joules."%[displayed_milliamps,displayed_volts,displayed_seconds],
			watts*displayed_seconds.to_float(),"J","Convert milliamperes to amperes. Multiply voltage by current to find power, then multiply by the time in seconds.")
	return DcQuestions.numeric("A DC device draws %s mA at %s V. Calculate the power it consumes in watts."%[displayed_milliamps,displayed_volts],
		watts,"W","Convert milliamperes to amperes, then multiply the current by the voltage.")

static func compile_ohms_law(draft: Variant) -> Dictionary:
	if not draft is Dictionary:return {}
	var volts: Variant=draft.get("volts")
	var ohms: Variant=draft.get("ohms")
	if not (volts is int or volts is float) or not (ohms is int or ohms is float):return {}
	if not is_finite(float(volts)) or float(volts)<1. or float(volts)>24. or not is_finite(float(ohms)) or float(ohms)<100. or float(ohms)>100000.:return {}
	# Calculate from the exact values the question displays.
	var voltage_text:=String.num(float(volts),3)
	var resistance_text:=String.num(float(ohms),3)
	var current:=voltage_text.to_float()/resistance_text.to_float()
	var current_text:=String.num(current*1000.,6)
	var displayed_amperes:=current_text.to_float()/1000.
	match str(draft.get("find","current")):
		"voltage":
			return DcQuestions.numeric("A current of %s mA flows through a %s Ω resistor. Calculate the voltage across it."%[current_text,resistance_text],
				displayed_amperes*resistance_text.to_float(),"V","Convert milliamperes to amperes, then multiply by the resistance in ohms.")
		"resistance":
			return DcQuestions.numeric("A resistor carries %s mA when %s V is applied across it. Calculate its resistance."%[current_text,voltage_text],
				voltage_text.to_float()/displayed_amperes,"Ω","Convert milliamperes to amperes, then divide the voltage by the current.")
		"current":pass
		_:return {}
	return DcQuestions.numeric("An ideal DC source applies %s V across a %s Ω resistor. Calculate the current in amperes."%[voltage_text,resistance_text],
		current,"A","Apply Ohm’s law: divide the voltage in volts by the resistance in ohms.")

static func compile_concepts(drafts: Variant, evidence: Array[String], max_questions: int=2, allow_standalone: bool=false) -> Array[Dictionary]:
	var questions: Array[Dictionary]=[]
	if not drafts is Array:return questions
	var used: Array[int]=[]
	for draft in drafts.slice(0,clampi(max_questions,0,8)):
		if not draft is Dictionary:continue
		var source: Variant=draft.get("source",-1)
		if not (source is int or source is float) or not is_finite(float(source)) or source!=floorf(float(source)) or source<0 or source>=evidence.size() or int(source) in used:continue
		var statement:=evidence[int(source)]
		var blank: Variant=draft.get("blank","")
		if not blank is String or blank.length()<2 or blank.length()>64 or blank!=blank.strip_edges() or statement.count(blank)!=1:continue
		var start:=statement.find(blank)
		var before:=statement.substr(start-1,1) if start>0 else ""
		var after:=statement.substr(start+blank.length(),1)
		if _word_character(before) or _word_character(after):continue
		var lead:="Complete the statement."
		var standalone: bool=draft.get("standalone",false)==true
		if standalone and not allow_standalone:continue
		if standalone and not draft.has("prompt"):continue
		if draft.has("prompt"):
			var authored: Variant=draft.prompt
			if not authored is String or authored.length()<12 or authored.length()>180 or authored!=authored.strip_edges() or not authored.ends_with("?") or "\n" in authored or "\r" in authored:continue
			if blank.to_lower() in authored.to_lower() or not _question_matches_statement(authored,statement):continue
			lead=authored
		if draft.get("format","")=="short_answer":
			if blank.contains(" ") or not blank.is_valid_identifier() or blank.is_valid_int():continue
			used.append(int(source))
			questions.append({"prompt":lead if standalone else lead+" "+statement.replace(blank,"______"),
				"options":[],"answer":blank,"unit":"","explanation":statement,"answer_type":"course_term"})
			continue
		var distractors: Variant=draft.get("distractors",[])
		if not distractors is Array or distractors.size()!=3:continue
		var options: Array[String]=[blank]
		var normalized: Array[String]=[blank.to_lower()]
		for option in distractors:
			if not option is String or option.length()<2 or option.length()>64 or option!=option.strip_edges() or "\n" in option or "\r" in option:break
			if option.to_lower() in normalized or option.to_lower() in statement.to_lower():break
			options.append(option)
			normalized.append(option.to_lower())
		if options.size()!=4:continue
		used.append(int(source))
		questions.append({"prompt":lead if standalone else lead+" "+statement.replace(blank,"______"),"options":options,
			"answer":0,"unit":"","explanation":statement})
	return questions

static func _question_matches_statement(question: String,statement: String) -> bool:
	var word:=RegEx.create_from_string("[A-Za-z]{5,}")
	var stop:={"which":true,"what":true,"where":true,"would":true,"could":true,"should":true,"their":true,"these":true,"those":true,"about":true,"using":true,"statement":true,"following":true}
	var source:=statement.to_lower()
	for match in word.search_all(question.to_lower()):
		var token:=match.get_string()
		if not stop.has(token) and token in source:return true
	return false

static func _word_character(value: String) -> bool:
	return not value.is_empty() and (value.to_lower()!=value.to_upper() or value.is_valid_int() or value=="_")

static func plan(client: Node, state: Dictionary, project: Dictionary, board: Dictionary, current: Callable, presentation: Dictionary={}) -> Dictionary:
	if Authored.ordinary_lecture(project):return Authored.plan(client,state,project,presentation,current)
	var accepted: Dictionary=state.get("approved",{})
	if not accepted.is_empty():return accepted
	var now:=Time.get_ticks_msec()
	if not is_instance_valid(client) or not client.ready_for_class():
		return _approve(state,_standard_plan(project))
	if state.get("pending",false):
		if now-int(state.get("started_at",now))>=40000:return _approve(state,_standard_plan(project))
		return {}
	state.status="Preparing the assessment…"
	if not client.busy:
		state.pending=true
		state.started_at=now
		var evidence: Array[String]=[]
		if project.get("kind","")=="lecture" and not str(project.get("course_id","")).begins_with("MTH"):
			evidence=curriculum_evidence(presentation)
		var allow_power:=taught_dc_power(project,presentation)
		var allow_energy:=allow_power and _taught_formula(presentation,"(?i)\\b(?:energy|e)\\s*=\\s*p\\s*[×·*]?\\s*t\\b")
		_request(client,state,project,board,current,evidence,taught_ohms_law(project,presentation),allow_power,allow_energy,diagram_questions(project,presentation))
	return {}

static func _request(client: Node, state: Dictionary, project: Dictionary, board: Dictionary, current: Callable,evidence: Array[String],allow_ohms_law: bool,allow_dc_power: bool,allow_dc_energy: bool,diagrams: Dictionary) -> void:
	var request_text:=prompt(project,board,evidence,allow_ohms_law,allow_dc_power,allow_dc_energy,diagrams.keys())
	var result: Dictionary
	if client.has_method("respond_class_plan"):result=await client.respond_class_plan(request_text,18.0)
	else:result=await client.respond(request_text,18.0)
	if not current.is_valid() or not current.call() or not state.get("pending",false):return
	var accepted:=parse(str(result.get("text",""))) if result.get("ok",false) else {}
	if not accepted.is_empty():
		var drafts: Variant=accepted.concepts
		if drafts is Array and drafts.any(func(draft):return draft is Dictionary and draft.get("standalone",false)==true):
			drafts=await _verify_standalone(client,drafts,evidence)
			if not current.is_valid() or not current.call() or not state.get("pending",false):return
		accepted.concepts=compile_concepts(drafts,evidence,4,true)
		accepted.concepts.append_array(compile_explanations(accepted.explanations,evidence))
		accepted.erase("explanations")
		var draft: Variant=accepted.calculation
		var calculation: Dictionary={}
		if draft is Dictionary:
			match draft.get("type","ohms_law"):
				"ohms_law":
					if allow_ohms_law:calculation=compile_ohms_law(draft)
				"dc_power":
					if allow_dc_power:calculation=compile_dc_power(draft)
				"dc_energy":
					if allow_dc_energy:calculation=compile_dc_power(draft,true)
		if not calculation.is_empty():accepted.concepts.append(calculation)
		var target: Variant=accepted.diagram_target
		if target is String and diagrams.has(target):accepted.concepts.append(diagrams[target])
		accepted.erase("diagram_target")
		accepted.erase("calculation")
	_approve(state,_standard_plan(project) if accepted.is_empty() else accepted)

# A quoted answer alone does not establish that it answers an authored question.
# Ask a separate review against the trusted statement, and discard standalone
# questions when the review is unavailable, malformed or identifies ambiguity.
static func _verify_standalone(client: Node,drafts: Array,evidence: Array[String]) -> Array:
	var candidates: Array=[]
	var retained: Array=[]
	for draft in drafts.slice(0,4):
		if not draft is Dictionary:continue
		if draft.get("standalone",false)!=true:
			retained.append({"_review_index":-1,"draft":draft})
			continue
		var compiled:=compile_concepts([draft],evidence,1,true)
		if compiled.is_empty():continue
		var source:=int(draft.get("source",-1))
		candidates.append({"index":candidates.size(),"statement":evidence[source],"question":draft.prompt,"answer":draft.blank,"distractors":draft.get("distractors",[])})
		retained.append({"_review_index":candidates.size()-1,"draft":draft})
	if candidates.is_empty():return retained.map(func(item: Dictionary):return item.draft)
	var review_prompt:="Review each question strictly against its supplied taught statement. Mark valid only if the question is unambiguous, the quoted answer is directly supported and answers it, and every distractor is definitely incorrect. Do not use outside assumptions. Return only JSON: {\"decisions\":[{\"index\":0,\"valid\":true}]}. Review every index. Items: "+JSON.stringify(candidates)
	var review: Dictionary
	if client.has_method("respond_class_plan"):review=await client.respond_class_plan(review_prompt,18.0)
	else:review=await client.respond(review_prompt,18.0)
	var parsed: Variant=JSON.parse_string(str(review.get("text",""))) if review.get("ok",false) else null
	var decisions: Dictionary={}
	if parsed is Dictionary and parsed.get("decisions") is Array and parsed.decisions.size()==candidates.size():
		for decision in parsed.decisions:
			if not decision is Dictionary or not (decision.get("index") is int or decision.get("index") is float) or not is_finite(float(decision.index)) or float(decision.index)!=floorf(float(decision.index)) or not decision.get("valid") is bool or decision.index<0 or decision.index>=candidates.size() or decisions.has(int(decision.index)):
				decisions.clear()
				break
			decisions[int(decision.index)]=decision.valid
	var result: Array=[]
	for item in retained:
		if item._review_index<0 or decisions.get(item._review_index,false):result.append(item.draft)
	return result

static func _standard_plan(project: Dictionary) -> Dictionary:
	return {"focus":"evidence" if project.get("kind","")=="lab" else "method","scenarios":[37,526,1044]}

static func _approve(state: Dictionary,accepted: Dictionary) -> Dictionary:
	accepted.salt=Crypto.new().generate_random_bytes(16).hex_encode()
	state.approved=accepted
	state.pending=false
	state.status=""
	return accepted

static func compile(provider: Object, original: Dictionary, plan: Dictionary, salt: String) -> Dictionary:
	if plan.get("engine","")==Authored.ENGINE:return Authored.compile(original,plan,salt)
	# An incomplete or legacy AI plan cannot quietly turn an ordinary lecture
	# into a differently scoped seeded course test. Offline mode is explicit.
	if Authored.ordinary_lecture(original) and plan.get("source","")!="trusted_offline":return {}
	for scenario in plan.scenarios:
		var seed_value := ("%s:%s:%d"%[plan.salt,salt,scenario]).sha256_text().left(7).hex_to_int()
		var generated: Dictionary=provider.generate(str(original.course_id),int(original.week),str(original.kind),int(original.get("difficulty",0)),seed_value)
		if generated.is_empty() or generated.has("error") or generated.get("questions",[]).is_empty() or generated.get("practical",{}).get("blocked",false):
			continue
		# A lab's assessed evidence type and an official course's progression never
		# depend on model output.
		var original_practical: Dictionary=original.get("practical",{})
		var practical: Dictionary=generated.get("practical",{})
		if original_practical.is_empty()!=practical.is_empty() or original_practical.get("type","")!=practical.get("type",""):
			continue
		for field in KEPT_FIELDS:
			if original.has(field):generated[field]=original[field]
		if original.has("official_assessment_title"):generated.title=original.official_assessment_title
		generated.assessment_focus=FOCUS[plan.focus]
		if plan.get("source","")=="trusted_offline":
			generated.assessment_source="trusted_offline"
			generated.ai_authored_assessment=false
			if Authored.ordinary_lecture(original):
				generated.assessment_policy=original.get("assessment_policy",{}).duplicate(true)
				generated.assessment_policy.default_seconds=1200
		# When the model has provided enough validated material for a
		# complete lecture paper, use that paper rather than adding it to an
		# unrelated seeded question set. Other course activities retain their
		# existing course-engine assessment and progression rules.
		if original.get("kind","")=="lecture" and plan.get("concepts",[]).size()>=5:
			generated.questions=[]
			generated.ai_authored_assessment=true
		for concept: Dictionary in plan.get("concepts",[]):
			var question:=concept.duplicate(true)
			if not question.options.is_empty():
				var correct: String=question.options[0]
				var rotation:=posmod(seed_value+generated.questions.size(),question.options.size())
				for i in rotation:question.options.push_back(question.options.pop_front())
				question.answer=question.options.find(correct)
			generated.questions.append(question)
		return generated
	return {}

static func retry(state: Dictionary) -> void:
	Authored.retry(state)
