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

static func prompt(project: Dictionary, board: Dictionary, evidence: Array[String]=[], allow_ohms_law: bool=false) -> String:
	var context := {
		"course":project.get("course_id",""),"week":project.get("week",0),
		"format":project.get("kind",""),"difficulty":project.get("difficulty",0),
		"title":str(project.get("title","")).left(160),
		"lesson":str(board.get("title","")).left(120),
		"worked_material":str(board.get("text","")).left(600)
	}
	context.taught_statements=evidence
	context.ohms_law_application=allow_ohms_law
	return """Prepare an assessment based on the supplied class. Select method, evidence, or comparison for the focus
and choose three distinct scenario integers from 1 through 4096 for the course engine's applied problems.
If there are taught statements, author up to two concept questions from different statements.
Choose a meaningful exact phrase of 2 to 64 characters that occurs once in each source statement; the game
will replace it with a blank. Supply three distinct, credible, definitively incorrect phrases that fit the
grammar of the blank. Avoid synonyms, ambiguous statements, and questions that only test spelling.
For a blank testing a single standard term, you may instead use "format":"short_answer" and omit
distractors. Use this only when the wording makes the expected term unambiguous.
Use zero-based source indices and reply with only JSON in this format:
{"focus":"method","scenarios":[37,526,1044],"concepts":[{"source":0,"blank":"exact phrase","distractors":["a","b","c"]}]}
Use an empty concepts list when no suitable fact is supplied. When ohms_law_application is true,
you may also include "calculation":{"volts":9,"ohms":2200,"find":"current"}. Choose a voltage from
1 to 24 V and a resistance from 100 to 100000 ohms, and choose current, voltage, or resistance as
the unknown. Supply only the inputs and the chosen unknown.
Course context: %s""" % JSON.stringify(context)

static func parse(text: String) -> Dictionary:
	if text.length()>4096:return {}
	var raw: Variant=JSON.parse_string(text)
	if not raw is Dictionary or not raw.get("focus") is String or not FOCUS.has(raw.focus):
		return {}
	for field in raw:
		if field not in ["focus","scenarios","concepts","calculation"]:return {}
	var scenarios: Variant=raw.get("scenarios")
	if not scenarios is Array or scenarios.size()!=3:return {}
	var selected: Array[int]=[]
	for value in scenarios:
		if not (value is int or value is float) or not is_finite(float(value)) or float(value)!=floorf(float(value)) or value<1 or value>4096 or int(value) in selected:
			return {}
		selected.append(int(value))
	return {"focus":raw.focus,"scenarios":selected,"concepts":raw.get("concepts",[]),"calculation":raw.get("calculation",{})}

static func taught_ohms_law(project: Dictionary,presentation: Dictionary) -> bool:
	if project.get("kind","")!="lecture" or project.get("course_id","")!="ETY155":return false
	for stage: Dictionary in presentation.get("stages",[]):
		var formulas:=str(stage.get("formulas","")).replace(" ","").to_upper().split(";",false)
		if "V=IR" in formulas or "I=V/R" in formulas:return true
	return false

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

static func compile_concepts(drafts: Variant, evidence: Array[String]) -> Array[Dictionary]:
	var questions: Array[Dictionary]=[]
	if not drafts is Array:return questions
	var used: Array[int]=[]
	for draft in drafts.slice(0,2):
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
		if draft.get("format","")=="short_answer":
			if blank.contains(" ") or not blank.is_valid_identifier() or blank.is_valid_int():continue
			used.append(int(source))
			questions.append({"prompt":"Fill in the missing course term. "+statement.replace(blank,"______"),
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
		questions.append({"prompt":"Complete the statement. "+statement.replace(blank,"______"),"options":options,
			"answer":0,"unit":"","explanation":statement})
	return questions

static func _word_character(value: String) -> bool:
	return not value.is_empty() and (value.to_lower()!=value.to_upper() or value.is_valid_int() or value=="_")

static func plan(client: Node, state: Dictionary, project: Dictionary, board: Dictionary, current: Callable, presentation: Dictionary={}) -> Dictionary:
	var accepted: Dictionary=state.get("approved",{})
	if not accepted.is_empty():return accepted
	var now:=Time.get_ticks_msec()
	var started: int=state.get_or_add("started_at",now)
	if not is_instance_valid(client) or not client.ready_for_class() or now-started>=22000:
		return _approve(state,_standard_plan(project))
	if state.get("pending",false):return {}
	state.status="Preparing the assessment…"
	if not client.busy:
		state.pending=true
		var evidence: Array[String]=[]
		if project.get("kind","")=="lecture" and not str(project.get("course_id","")).begins_with("MTH"):
			evidence=curriculum_evidence(presentation)
		_request(client,state,project,board,current,evidence,taught_ohms_law(project,presentation))
	return {}

static func _request(client: Node, state: Dictionary, project: Dictionary, board: Dictionary, current: Callable,evidence: Array[String],allow_ohms_law: bool) -> void:
	var request_text:=prompt(project,board,evidence,allow_ohms_law)
	var result: Dictionary
	if client.has_method("respond_class_plan"):result=await client.respond_class_plan(request_text,18.0)
	else:result=await client.respond(request_text,18.0)
	if not current.is_valid() or not current.call() or not state.get("pending",false):return
	var accepted:=parse(str(result.get("text",""))) if result.get("ok",false) else {}
	if not accepted.is_empty():
		accepted.concepts=compile_concepts(accepted.concepts,evidence)
		var calculation:=compile_ohms_law(accepted.calculation) if allow_ohms_law else {}
		if not calculation.is_empty():accepted.concepts.append(calculation)
		accepted.erase("calculation")
	_approve(state,_standard_plan(project) if accepted.is_empty() else accepted)

static func _standard_plan(project: Dictionary) -> Dictionary:
	return {"focus":"evidence" if project.get("kind","")=="lab" else "method","scenarios":[37,526,1044]}

static func _approve(state: Dictionary,accepted: Dictionary) -> Dictionary:
	accepted.salt=Crypto.new().generate_random_bytes(16).hex_encode()
	state.approved=accepted
	state.pending=false
	state.status=""
	return accepted

static func compile(provider: Object, original: Dictionary, plan: Dictionary, salt: String) -> Dictionary:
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
