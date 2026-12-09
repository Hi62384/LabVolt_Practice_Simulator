extends SceneTree
## Exhaustive production routing and request-budget evidence. No model output,
## semantic review, teaching quality, audio, or generated visual is fabricated.
const Provider = preload("res://scripts/campus_course_provider.gd")
const Sources = preload("res://scripts/campus/academics/curriculum_sources.gd")
const Predefined = preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Plans = preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Generation = preload("res://scripts/campus/academics/presentation_generation.gd")
const Audit = preload("res://scripts/campus/academics/presentation_coverage_audit.gd")
const Characters = preload("res://scripts/campus/academics/class_character_profile.gd")
const Roster = preload("res://scripts/campus/academics/faculty_roster.gd")
const Models = preload("res://scripts/campus/ai/openai_models.gd")
const INSTRUCTIONAL_METHODS := ["explain","brief_explanation","detailed_explanation","analogy","comparison","work_example","derive_formula","misconception","consult_notes","read_notes","custom"]
const OPTIONAL_METHODS := ["check","prediction","directed_question","independent_reading","independent_example","individual_practice","group_practice","discussion","classroom_quiz"]
const CONSTRUCTION_GRAMMAR_MARKERS := ["construction:{recipes:", "repeat {id,repeat:", "id_0_localid", "Actions:{op,target"]
var failures: Array[String] = []
var checks := 0

class WireProbe extends "res://scripts/campus/ai/host_openai_client.gd":
	var captures: Array = []
	var last_payload: Dictionary = {}
	func _call(_method: HTTPClient.Method, path: String, payload: Dictionary, _needs_enabled: bool, draft := {}, timeout := 180.0, _purpose := "") -> Dictionary:
		last_payload = payload.duplicate(true)
		captures.append({"path":path, "purpose":draft.get("request_purpose", ""), "wire_chars":JSON.stringify(payload).length(), "wire_bytes":JSON.stringify(payload).to_utf8_buffer().size(), "output_limit":payload.get("max_output_tokens", payload.get("max_completion_tokens", 0)), "stream":payload.get("stream", true), "timeout_seconds":timeout})
		return {"ok":false, "code":"controlled_contract_probe", "error":"Intentional offline boundary: request construction captured; no AI content generated."}

func _initialize() -> void:run.call_deferred()

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:failures.append(message);printerr(message)

func _context(prepared: Dictionary) -> Dictionary:
	var text := str(prepared.get("text", ""))
	var parsed: Variant = JSON.parse_string(text.substr(text.rfind("\n") + 1))
	return parsed if parsed is Dictionary else {}

func _same_ids(left: Array, right: Array) -> bool:
	var a := left.duplicate();var b := right.duplicate()
	a.sort();b.sort()
	return a == b

func _required_content(requirements: Array) -> Array:
	return requirements.map(func(fact):return {"id":fact.get("id", ""),"text":fact.get("text", ""),"kind":fact.get("kind", ""),"requires":fact.get("requires", []),"resources":fact.get("resources", {}),"variables_and_units":fact.get("variables_and_units", "")})

func run() -> void:
	var started := Time.get_ticks_usec()
	var provider := Provider.new()
	var inventory := Audit.inventory(provider)
	check(inventory.get("ok", false), "Actual inventory is invalid: " + str(inventory.get("errors", [])))
	var probe := WireProbe.new()
	var transport_result:=probe._decode_body("/responses",{"status":"completed","output":[{"type":"message","phase":"commentary","content":[{"type":"output_text","text":"I will prepare the lesson."}]},{"type":"message","phase":"final_answer","content":[{"type":"output_text","text":"{\"minisegments\":[]}"}]}]},64000)
	check(transport_result.get("ok",false) and transport_result.get("text","")=="{\"minisegments\":[]}" and transport_result.get("discarded_commentary_count",0)==1,"Intermediate commentary corrupted the final JSON document")
	var legacy_result:=probe._decode_body("/responses",{"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":"{\"minisegments\":[]}"}]}]},64000)
	check(legacy_result.get("ok",false) and legacy_result.get("text","")==transport_result.get("text",""),"Unphased legacy model response no longer decodes")
	var commentary_only:=probe._decode_body("/responses",{"status":"completed","output":[{"type":"message","phase":"commentary","content":[{"type":"output_text","text":"Preparing."}]}]},64000)
	check(not commentary_only.get("ok",false),"Commentary alone was treated as a final answer")
	var refused:=probe._decode_body("/responses",{"status":"completed","output":[{"type":"message","phase":"final_answer","content":[{"type":"refusal","refusal":"fixture"}]}]},64000)
	check(refused.get("code","")=="response_refusal","Refused final answer was not handled explicitly")
	var model_limits := Models.metadata(probe.model, "text")
	check(int(model_limits.get("context", 0)) > 0 and int(model_limits.get("output", 0)) >= 10000, "The shipped generation model has no sufficient documented local budget")
	var report := {"scope":"all_production_curriculum_generation_contracts", "live_ai":false, "generated_visuals":false, "actual_audio":false, "network_requests":0, "token_evidence":"Conservative UTF-8 wire-byte count plus 1,024 envelope tokens and reserved output; not tokenization or measured usage.", "model":probe.model, "inventory":inventory.totals.duplicate(), "weeks":[], "stages":[], "unresolved_capability_contexts":[], "totals":{"weeks":0,"stages":0,"requirements":0,"portions":0,"teacher_prompt_variants":0,"generation_entry_probes":0}, "maxima":{"facts_per_stage":0,"portions_per_stage":0,"prompt_chars":0,"encoded_chars":0,"wire_chars":0,"input_token_upper_bound":0,"output_tokens":0}, "errors":[]}
	var routed := {}
	var sessions := {}
	report.source_payload = {"requirements_with_resources":0,"requirements_with_netlists":0,"requirements_with_variables_and_units":0}
	report.totals.transition_compactions = 0
	report.method_policy = {"instructional":INSTRUCTIONAL_METHODS,"optional":OPTIONAL_METHODS,"scope":"Inventory and prompt eligibility only; optional activity execution and absence of teaching credit are verified separately by test_fresh_presentation_activities.","forbidden":"No physical-writing, physical-demo, erasure, static-slide or template fallback method is accepted."}
	for course_info in provider.catalog():
		var course := str(course_info.id)
		var teachers: Array = []
		for teacher_id in Roster.eligible([course]):teachers.append(Characters.teacher(str(teacher_id)))
		check(not teachers.is_empty(), course + " has no actual eligible teaching profile")
		if teachers.is_empty():continue
		for week_info in provider.weeks(course, "lecture"):
			var week := int(week_info.week)
			var week_key := "%s:%d" % [course, week]
			var lesson: Dictionary = provider.lesson(course, week, "lecture", 420)
			var original := JSON.stringify(lesson)
			var source := Sources.build(lesson, {"course_id":course,"week":week,"kind":"lecture","difficulty":2})
			var fixed := Predefined.from_source(source)
			check(fixed.get("ok", false), week_key + " cannot reach permanent production stages: " + str(fixed.get("errors", [])))
			if not fixed.get("ok", false):continue
			var presentation := lesson.duplicate(true)
			presentation.curriculum_source = source
			presentation.stages = fixed.stages
			var session_state := {}
			var second_state := {}
			var session := Generation.ensure_session(session_state, week_key, str(source.source_version))
			var independent := Generation.ensure_session(second_state, week_key, str(source.source_version))
			check(session.length() == 32 and independent.length() == 32 and session != independent and not sessions.has(session), week_key + " reused an independent lecture session identity")
			check(Generation.ensure_session(session_state, week_key, str(source.source_version)) == session, week_key + " changed identity during exact-session recovery")
			sessions[session] = true
			var week_ids: Array = []
			for fact in source.facts:
				if Audit.requirements_for(fact).mapping == "requires_subject_review":report.unresolved_capability_contexts.append({"course":course,"week":week,"id":fact.id,"title":fact.get("title", ""),"topic":fact.get("topic", ""),"text":fact.text,"resources":fact.get("resources", {})})
				if not fact.get("resources", {}).is_empty():report.source_payload.requirements_with_resources += 1
				if fact.get("resources", {}).get("diagram", {}).get("kind", "") == "netlist":report.source_payload.requirements_with_netlists += 1
				if not str(fact.get("variables_and_units", "")).is_empty():report.source_payload.requirements_with_variables_and_units += 1
			for index in presentation.stages.size():
				var stage := Plans.preparation_stage(presentation, index)
				stage.generated_presentation = true
				stage.presentation_session_id = session
				# Match a real occupied classroom, where optional activity
				# executors also consume space in the generation prompt.
				stage.has_board = true
				stage.participant_count = 8
				stage.classroom_events_available = true
				stage.procedural_animation_available = true
				var state := Plans.preparation_context(presentation, index)
				state.presentation_session_id = session
				var identity := str(stage.id)
				var facts: Array = stage.get("trusted_facts", [])
				var required_ids: Array = stage.get("required_fact_ids", [])
				check(Plans.enabled(stage) and not facts.is_empty(), identity + " is not an enabled production segment")
				check(_same_ids(facts.map(func(fact):return str(fact.id)), required_ids), identity + " lost facts between source and stage")
				var total := ceili(float(facts.size()) / Plans.PART_FACTS)
				check(facts.size() <= Plans.MAX_PARTS * Plans.PART_FACTS and total <= Plans.MAX_PARTS, identity + " exceeds the real fresh-generation portion limit")
				report.maxima.facts_per_stage = maxi(report.maxima.facts_per_stage, facts.size())
				report.maxima.portions_per_stage = maxi(report.maxima.portions_per_stage, total)
				var methods := Plans.available_methods(stage)
				check(not methods.is_empty(), identity + " has no allowed instructional method")
				check(methods.any(func(method):return method in INSTRUCTIONAL_METHODS), identity + " offers only optional activities without a teaching route")
				for method in methods:
					check(method in INSTRUCTIONAL_METHODS or method in OPTIONAL_METHODS, identity + " permits an unsupported, physical-writing or static-fallback method: " + str(method))
					if method in ["check","prediction","directed_question"]:
						check(int(stage.get("participant_count",1))>0, identity + " schedules a question without participants: " + str(method))
					if method in ["individual_practice","group_practice","discussion","classroom_quiz"]:
						var minimum := 2 if method in ["group_practice","classroom_quiz"] else 1
						check(stage.get("classroom_events_available",false) and int(stage.get("participant_count",0))>=minimum, identity + " bypasses the classroom activity availability gate: " + str(method))
						if method=="classroom_quiz":check(stage.get("planning_allow_quiz",true), identity + " permits a quiz outside its eligible segment")
				var before_calls := probe.captures.size()
				var stopped := await Plans.generate_fresh(probe, stage, state.duplicate(true), teachers[0], "neutral", func():return true)
				check(probe.captures.size() == before_calls + 1 and not stopped.get("ok", false) and stopped.get("recovery", "") == "retry_failed_portion", identity + " did not reach exactly one real request boundary or used fallback: " + str(stopped.get("error", "")))
				if probe.captures.size() > before_calls:
					var entry_capture: Dictionary = probe.captures.back()
					check(entry_capture.purpose == "segment_plan" and int(entry_capture.output_limit) == 10000 and not entry_capture.stream, identity + " changed the bounded complete-document generation contract")
					report.totals.generation_entry_probes += 1
				var stage_row := {"id":identity,"title":stage.get("title", ""),"course":course,"week":week,"index":index,"source_version":source.source_version,"requirement_ids":required_ids.duplicate(),"methods":methods,"teachers":teachers.map(func(person):return person.id),"portions":[],"fresh_session_isolated":session != independent}
				stage_row.instructional_methods=methods.filter(func(method):return method in INSTRUCTIONAL_METHODS)
				stage_row.optional_methods=methods.filter(func(method):return method in OPTIONAL_METHODS)
				var simulated := state.duplicate(true)
				for portion_index in total:
					var portion := Plans.generation_portion(stage, portion_index)
					var earlier_facts: Array = facts.slice(0, portion_index * Plans.PART_FACTS)
					for earlier: Dictionary in earlier_facts:
						check(portion.prerequisite_material.any(func(material):return material.get("id", "") == earlier.id and material.get("text", "") == earlier.text), identity + " lost earlier portion source material needed by independent semantic review")
					# Production retains up to 220 characters from an actual prior
					# narration, including JSON escaping. A short placeholder missed
					# the ELM253 final-portion request-budget regression.
					var transition := "The source says, \"Keep each given value and unit together before choosing the next step.\" ".repeat(4).right(220) if portion_index > 0 else ""
					var part := {"index":portion_index + 1,"count":total,"namespace":"p%d_a1_" % (portion_index + 1),"retained_ids":[],"previous_narration_end":transition}
					var original_part := JSON.stringify(part)
					var portion_row := {"index":portion_index + 1,"requirement_ids":portion.required_fact_ids.duplicate(),"earlier_portion_material_ids":earlier_facts.map(func(fact):return str(fact.id)),"teacher_prompts":[]}
					for person in teachers:
						var prompt := Plans.prompt(portion, simulated, person, "neutral", {}, part)
						var label := identity + "/" + str(portion_index + 1) + "/" + str(person.id)
						check(JSON.stringify(part) == original_part, label + " prompt compaction mutated its caller's portion state")
						check(prompt.ok and prompt.chars <= Plans.MAX_PROMPT_CHARS and prompt.encoded_chars <= Plans.MAX_PROMPT_ENCODED_CHARS, label + " exceeds the prompt budget (plain %d, escaped %d): " % [prompt.chars,prompt.encoded_chars] + str(prompt.get("error", "")))
						report.maxima.prompt_chars = maxi(report.maxima.prompt_chars, int(prompt.chars))
						report.maxima.encoded_chars = maxi(report.maxima.encoded_chars, int(prompt.encoded_chars))
						var context := _context(prompt)
						check(not context.is_empty() and context.get("segment_id", "") == identity and context.get("source_version", "") == source.source_version, label + " lost immutable source ownership")
						if context.is_empty():continue
						if "optional_transition_hints" in prompt.removed_categories:
							report.totals.transition_compactions += 1
							check(not context.has("upcoming_segments") and not context.plan_part.has("previous_narration_end"), label + " did not remove only its optional transition hints")
						check(context.get("session", {}).get("session_id", "") == session and context.session.get("fresh_composition", false) and not context.session.get("reuse_completed_presentation", true), label + " lacks strict fresh-session instructions")
						check(_same_ids(context.requirements.map(func(fact):return str(fact.id)), portion.required_fact_ids), label + " omitted or duplicated a routed requirement")
						for fact_index in portion.trusted_facts.size():
							var fact: Dictionary = portion.trusted_facts[fact_index]
							var sent: Dictionary = context.requirements[fact_index]
							check(str(sent.id) == str(fact.id) and sent.text == fact.text and sent.kind == fact.kind and sent.requires == fact.get("requires", []), label + " truncated or changed required facts, formulas, examples or prerequisites")
							check(sent.get("resources", {}) == fact.get("resources", {}), label + " omitted or changed required netlists, diagrams or other source resources")
							check(sent.get("variables_and_units", "") == fact.get("variables_and_units", ""), label + " omitted or changed source variables and units")
						check(_same_ids(context.established_concept_ids, simulated.lecture_taught_facts.keys()), label + " lost preceding portion/segment coverage context")
						for earlier: Dictionary in earlier_facts:
							check(context.prerequisite_material.any(func(material):return material.get("id", "") == earlier.id and material.get("text", "") == earlier.text), label + " omitted earlier source text from the actual prompt")
						check(context.available_methods == methods and context.teacher.id == person.id, label + " lost teacher identity or changed allowed executors")
						check(str(prompt.text).contains("Do NOT ask the teacher to trace or copy") and str(prompt.text).contains("not select a finished template"), label + " lacks direct-prepared presentation instructions")
						# Exercise worst-case live repair feedback as well as pristine
						# requests. Retained metadata must not evict the source.
						var repair_part: Dictionary=part.duplicate(true)
						repair_part.retained_ids=["p1_a1_m1","p1_a2_m2","p1_a2_m3"]
						var feedback: Dictionary={"errors":["Animation flow: "+("Invalid object reference; missing geometry. ".repeat(80)),"Incorrect diagram: "+("Check circuit connections. ".repeat(70)), "Missing meaningful delivery: "+str(portion.required_fact_ids)]}
						var repair:=Plans.prompt(portion,simulated,person,"steady",feedback,repair_part)
						var repair_context:=_context(repair)
						check(repair.ok and _required_content(repair_context.get("requirements",[]))==_required_content(context.requirements) and repair_context.get("prerequisite_material",[])==context.prerequisite_material,label+" repair exceeds budget or loses required facts: "+str(repair.get("error","")))
						check(CONSTRUCTION_GRAMMAR_MARKERS.all(func(marker):return str(prompt.text).contains(marker) and str(repair.text).contains(marker)), label + " normal or repair prompt lost inline recipe, repeat or action grammar under budget compaction")
						var second_portion := portion.duplicate(true)
						second_portion.presentation_session_id = independent
						var second_prompt := Plans.prompt(second_portion, simulated, person, "neutral", {}, part)
						var second_context := _context(second_prompt)
						check(second_prompt.ok, label + " exceeds the prompt budget in a second independent session")
						report.maxima.prompt_chars = maxi(report.maxima.prompt_chars, int(second_prompt.chars))
						report.maxima.encoded_chars = maxi(report.maxima.encoded_chars, int(second_prompt.encoded_chars))
						check(second_context.get("session", {}).get("session_id", "") != session and _required_content(second_context.get("requirements", [])) == _required_content(context.requirements), label + " conflates fresh composition with changed curriculum")
						before_calls = probe.captures.size()
						var wire := await probe.respond_lecture_content(prompt.text, 90.0, 10000, "segment_plan", func():return true)
						if Models.supports_dialogue_schema(probe.model):check(probe.last_payload.get("text",{}).get("format",{}).get("type","")=="json_object",label+" lacks API-enforced lecture JSON mode")
						check(probe.captures.size() == before_calls + 1 and wire.get("code", "") == "controlled_contract_probe", label + " failed the actual HostOpenAIClient wire-envelope gate: " + str(wire.get("error", "")))
						if probe.captures.size() == before_calls:continue
						var captured: Dictionary = probe.captures.back()
						var upper_bound := int(captured.wire_bytes) + 1024
						check(captured.wire_chars <= int(wire.get("request_budget_chars", 0)) and int(captured.output_limit) == 10000 and upper_bound + int(captured.output_limit) <= int(model_limits.context), label + " exceeds serialized context or conservative model-token headroom")
						portion_row.teacher_prompts.append({"teacher":person.id,"prompt_chars":prompt.chars,"encoded_chars":prompt.encoded_chars,"wire_chars":captured.wire_chars,"input_token_upper_bound":upper_bound,"reserved_output_tokens":captured.output_limit,"removed_optional_categories":prompt.removed_categories,"prompt_sha256":str(prompt.text).sha256_text()})
						for pair in [["prompt_chars",prompt.chars],["encoded_chars",prompt.encoded_chars],["wire_chars",captured.wire_chars],["input_token_upper_bound",upper_bound],["output_tokens",captured.output_limit]]:report.maxima[pair[0]] = maxi(int(report.maxima[pair[0]]), int(pair[1]))
						report.totals.teacher_prompt_variants += 1
					for fact in portion.trusted_facts:
						check(not routed.has(str(fact.id)), identity + " routes the same requirement twice")
						routed[str(fact.id)] = identity
						week_ids.append(str(fact.id))
						simulated.lecture_taught_facts[str(fact.id)] = true
					stage_row.portions.append(portion_row)
					report.totals.portions += 1
				check(_same_ids(stage_row.portions.reduce(func(ids, row):return ids + row.requirement_ids, []), required_ids), identity + " partitioning lost a requirement")
				report.stages.append(stage_row)
				report.totals.stages += 1
			check(_same_ids(week_ids, source.facts.map(func(fact):return str(fact.id))), week_key + " generation routing does not cover the actual authoritative source")
			check(JSON.stringify(lesson) == original, week_key + " contract preparation mutated provider material")
			report.weeks.append({"id":week_key,"requirements":week_ids.size(),"stages":presentation.stages.size(),"source_version":source.source_version,"independent_session_ids_differ":session != independent})
			report.totals.weeks += 1
	check(_same_ids(routed.keys(), inventory.requirements.map(func(row):return str(row.id))), "Generation contract omitted one or more dynamically inventoried requirements")
	# Force the optional history/transition boundary even if the compact
	# production instructions make ordinary portions fit without pruning.
	var stress_stage: Dictionary={"id":"budget-stress","title":"Budget stress","source_fingerprint":"source","presentation_session_id":"session","generated_presentation":true,"predefined_curriculum":true,"required_fact_ids":["fact"],"trusted_facts":[{"id":"fact","title":"Position","kind":"concept","text":"Position describes location."}],"upcoming_segments":[{"title":"Optional future topic".repeat(1500)}]}
	var stress:=Plans.prompt(stress_stage,{},Characters.teacher("mr_bro"),"steady",{},{"previous_narration_end":"Optional transition".repeat(1500)})
	check(stress.ok and "optional_transition_hints" in stress.removed_categories and _context(stress).get("requirements",[]).size()==1,"Oversized optional transition hints blocked required material.")
	check(report.totals.stages == inventory.totals.segments and report.totals.weeks == inventory.totals.weeks, "Contract stage/week totals diverged from actual curriculum inventory")
	report.totals.requirements = routed.size()
	report.elapsed_ms = float(Time.get_ticks_usec() - started) / 1000.0
	var output := OS.get_environment("LABVOLT_CURRICULUM_CONTRACT_REPORT")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output.get_base_dir())
		var file := FileAccess.open(output, FileAccess.WRITE)
		check(file != null, "Could not save exhaustive curriculum contract evidence")
		report.checks = checks;report.errors = failures.duplicate();report.ok = failures.is_empty()
		if file != null:file.store_string(JSON.stringify(report, "\t"));file.close()
	probe.free()
	print("CURRICULUM_GENERATION_CONTRACT_METRICS ", JSON.stringify({"totals":report.totals,"maxima":report.maxima,"unresolved_mapping":report.unresolved_capability_contexts.size(),"elapsed_ms":report.elapsed_ms,"live_ai":false}))
	print("CURRICULUM_GENERATION_CONTRACT ", "PASS" if failures.is_empty() else "FAIL", " (", checks, " checks)")
	quit(0 if failures.is_empty() else 1)
