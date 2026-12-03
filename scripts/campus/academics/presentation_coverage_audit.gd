extends RefCounted
## Curriculum coverage is evidence, not a guarantee of teaching quality.
## Enumerate the actual provider, then keep ungenerated, fixture, live-model,
## scientific and rendered-review evidence distinct. This performs no AI calls.
const Sources = preload("res://scripts/campus/academics/curriculum_sources.gd")
const Predefined = preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Catalog = preload("res://scripts/campus/academics/curriculum_objective_catalog.gd")
const AnimationDocument = preload("res://scripts/procedural_animation/document.gd")
const SCHEMA := "presentation-coverage.v1"

## Vocabulary describes required tools; subject_checks describe the separate
## scientific questions those tools cannot prove just by being available.
const RULES := [
	{"terms":["current", "charge flow", "ampere", "electron", "conductor"], "tools":["path_motion", "measurements"], "checks":["charge_units_and_crossings", "current_reference_direction"], "dynamic":true},
	{"terms":["circuit", "parallel", "series", "node", "branch", "voltmeter", "ammeter", "mixed network", "network sections"], "tools":["geometry", "labels"], "checks":["circuit_topology", "current_conservation", "voltage_reference"], "dynamic":false},
	{"terms":["transformer", "turns ratio", "mutual induct", "reflected load"], "tools":["geometry", "graphs", "parameter_animation"], "checks":["transformer_turns_and_voltage_ratio", "faraday_flux_derivative", "ideal_model_conditions"], "dynamic":true},
	{"terms":["magnetic", "flux", "induction", "motor", "rotor", "torque"], "tools":["geometry", "parameter_animation"], "checks":["field_direction", "energy_and_induction"], "dynamic":true},
	{"terms":["capacitor", "capacitance", "capacitive"], "tools":["graphs", "parameter_animation"], "checks":["capacitor_voltage_and_energy", "capacitor_units_and_phase"], "dynamic":true},
	{"terms":["inductor", "inductance", "inductive"], "tools":["graphs", "parameter_animation"], "checks":["inductor_current_and_energy", "inductor_units_and_phase"], "dynamic":true},
	{"terms":["alternating", "waveform", "sinusoid", "frequency", "period", "phase", "rms", "root mean square"], "tools":["graphs", "parameter_animation"], "checks":["waveform_values_and_axes", "period_phase_and_units", "rms_waveform_conditions"], "dynamic":true},
	{"terms":["phasor", "complex", "rectangular", "polar", "vector", "impedance"], "tools":["geometry", "equations"], "checks":["vector_components_and_quadrant", "complex_units"], "dynamic":false},
	{"terms":["trigon", "triangle", "unit circle", "sine", "cosine", "angle"], "tools":["geometry", "graphs", "equations"], "checks":["geometric_relationship", "angle_units_and_domain"], "dynamic":false},
	{"terms":["equation", "formula", "quadratic", "polynomial", "factor", "exponent", "logarithm", "fraction", "algebra", "binomial", "rearrang"], "tools":["equations", "geometry"], "checks":["equation_equivalence", "domain_and_units"], "dynamic":false},
	{"terms":["graph", "function", "slope", "intercept", "parabola"], "tools":["graphs", "equations"], "checks":["function_values_and_axes", "domain_and_units"], "dynamic":false},
	{"terms":["logic", "boolean", "binary", "gate", "flip-flop", "latch", "register", "counter", "digital", "clock edge"], "tools":["geometry", "parameter_animation", "labels"], "checks":["truth_table_and_state_transitions", "logic_voltage_assumptions"], "dynamic":true},
	{"terms":["statistics", "mean", "median", "quartile", "variance", "spread", "histogram", "probability", "sample space", "outcome", "conditional"], "tools":["geometry", "graphs", "equations"], "checks":["data_and_counts", "sample_population_or_outcome_assumptions"], "dynamic":false},
	{"terms":["measurement", "resolution", "accuracy", "tolerance", "significant", "prefix", "notation", "rounding"], "tools":["geometry", "labels", "equations"], "checks":["measurement_units_and_resolution"], "dynamic":false},
	{"terms":["voltage", "resistance", "resistor", "ohm", "divider", "kirchhoff", "thévenin", "load line", "superposition", "source deactivation", "source conversion", "linearity", "source contributions", "loop polarities", "loop consistency"], "tools":["geometry", "equations"], "checks":["electrical_relationships_and_conditions", "current_conservation", "voltage_reference"], "dynamic":false},
	{"terms":["power", "energy", "efficiency", "loss", "ratings", "synchronous", "slip", "mechanical cycle"], "tools":["geometry", "equations", "parameter_animation"], "checks":["energy_accounting", "units_and_model_conditions"], "dynamic":true},
	{"terms":["bridge", "switch", "switching", "dead time", "diode", "dc link"], "tools":["electrical_symbols", "graph", "parameter_animation"], "checks":["switching_states_and_conduction", "voltage_reference", "energy_accounting"], "dynamic":true},
	{"terms":["hexadecimal", "decimal", "bcd", "truth table", "de morgan", "karnaugh", "combinational", "decoder", "encoded", "active-low", "common-anode", "plc", "interlock", "stored state"], "tools":["digital_symbols", "tables", "parameter_animation"], "checks":["truth_table_and_state_transitions", "logic_voltage_assumptions"], "dynamic":true},
	{"terms":["matrix", "determinant", "cramer", "singular", "rank", "elimination"], "tools":["equation", "geometry"], "checks":["matrix_operations", "singular_conditions", "substitution_check"], "dynamic":false},
	{"terms":["equality", "reversible", "domain", "rational", "factoring", "completing", "discriminant", "algebraic", "identity", "identities", "moivre", "root", "rotation", "proportional", "scaling"], "tools":["equation", "geometry"], "checks":["equation_equivalence", "domain_and_units"], "dynamic":false},
	{"terms":["sinusoidal", "amplitude", "midline", "horizontal shift", "zero", "threshold", "decibel"], "tools":["graph", "equation"], "checks":["function_values_and_axes", "domain_and_units"], "dynamic":false},
	{"terms":["trial", "disjoint", "sequence", "exactly", "at least", "replacement"], "tools":["geometry", "tables", "equation"], "checks":["data_and_counts", "sample_population_or_outcome_assumptions"], "dynamic":false}
]

static func inventory(provider: Object) -> Dictionary:
	var result := {"schema":SCHEMA, "scope":"all_provider_lecture_weeks", "courses":[], "weeks":[], "requirements":[], "errors":[], "totals":{"courses":0, "weeks":0, "segments":0, "requirements":0, "concepts":0}}
	if provider == null or not provider.has_method("catalog") or not provider.has_method("weeks") or not provider.has_method("lesson"):
		result.errors.append("A course provider with catalog, weeks and lesson methods is required.")
		return result
	var seen_courses := {}
	var seen_weeks := {}
	var seen_requirements := {}
	for entry in provider.call("catalog"):
		if not entry is Dictionary:
			result.errors.append("Malformed provider course entry.")
			continue
		var course := str(entry.get("id", entry.get("course_id", "")))
		if course.is_empty() or seen_courses.has(course):
			result.errors.append("Missing or duplicate provider course: " + course)
			continue
		seen_courses[course] = true
		var course_row := {"course":course, "title":str(entry.get("title", course)), "weeks":0, "segments":0, "requirements":0, "concepts":0}
		for week_entry in provider.call("weeks", course, "lecture"):
			if not week_entry is Dictionary or int(week_entry.get("week", 0)) < 1:
				result.errors.append("Malformed lecture week for " + course)
				continue
			var week := int(week_entry.week)
			var week_id := "%s:%d" % [course, week]
			if seen_weeks.has(week_id):
				result.errors.append("Duplicate provider lecture week: " + week_id)
				continue
			seen_weeks[week_id] = true
			var lesson: Variant = provider.call("lesson", course, week, "lecture", 420)
			var week_row := {"id":week_id, "course":course, "week":week, "title":str(week_entry.get("title", "")), "segments":[], "requirement_ids":[], "errors":[]}
			if not lesson is Dictionary or lesson.is_empty() or lesson.has("error"):
				week_row.errors.append("Provider lesson unavailable: " + str(lesson.get("error", "empty lesson") if lesson is Dictionary else "invalid lesson"))
			else:
				var source := Sources.build(lesson, {"course_id":course, "week":week, "kind":"lecture", "difficulty":2})
				week_row.source_version = str(source.get("source_version", ""))
				week_row.errors.append_array(Predefined.validate_source(source))
				if not source.get("predefined_curriculum", false):week_row.errors.append("This provider week has no predefined conceptual curriculum.")
				for objective in source.get("objectives", []):
					week_row.segments.append({"id":str(objective.get("id", "")), "title":str(objective.get("title", "")), "requirement_ids":objective.get("fact_ids", []).duplicate()})
				for fact in source.get("facts", []):
					var id := str(fact.get("id", ""))
					if id.is_empty() or seen_requirements.has(id):
						week_row.errors.append("Missing or duplicate curriculum requirement: " + id)
						continue
					seen_requirements[id] = true
					var needs := requirements_for(fact)
					var row := {"id":id, "course":course, "week":week, "segment_ids":fact.get("objective_ids", []).duplicate(), "title":str(fact.get("title", "")), "kind":str(fact.get("kind", "concept")), "required_capabilities":needs.tools, "subject_checks":needs.subject_checks, "dynamic_required":needs.dynamic_required, "capability_mapping":needs.mapping}
					result.requirements.append(row)
					week_row.requirement_ids.append(id)
					course_row.requirements += 1
					if row.kind == "concept":course_row.concepts += 1
			course_row.weeks += 1
			course_row.segments += week_row.segments.size()
			for issue in week_row.errors:result.errors.append(week_id + ": " + str(issue))
			result.weeks.append(week_row)
		# A catalog-only week is an inventory discrepancy, not silent coverage.
		for index in Catalog.WEEKS.get(course, []).size():
			if not seen_weeks.has("%s:%d" % [course, index + 1]):result.errors.append("Authored lecture week is absent from the provider: %s:%d" % [course, index + 1])
		result.courses.append(course_row)
		for key in ["weeks", "segments", "requirements", "concepts"]:result.totals[key] += course_row[key]
	for course in Catalog.WEEKS:
		if not seen_courses.has(course):result.errors.append("Authored curriculum course is absent from the provider: " + str(course))
	result.totals.courses = result.courses.size()
	result.ok = result.errors.is_empty()
	return result

static func requirements_for(fact: Dictionary) -> Dictionary:
	# Prefer the named concept. Searching whole explanatory paragraphs for
	# "mean", "current" or "period" would misclassify unrelated subjects.
	var body := (str(fact.get("title", "")) + " " + str(fact.get("topic", ""))).to_lower()
	if body.strip_edges().is_empty():body = str(fact.get("text", "")).to_lower()
	if str(fact.get("title", "")) in ["Worked application and interpretation", "Checking assumptions and common errors"]:body += " " + str(fact.get("text", "")).to_lower()
	var result := {"tools":["geometry", "labels", "narration_cues"], "subject_checks":[], "dynamic_required":false, "mapping":"requires_subject_review"}
	for rule in RULES:
		if not rule.terms.any(func(term):return _has_term(body, str(term))):continue
		_apply_requirement_rule(result, rule.tools, rule.checks, rule.dynamic)
	# Generic application headings can still have explicit structured evidence.
	# A populated source netlist establishes topology, never a solved circuit.
	var diagram: Variant = fact.get("resources", {}).get("diagram", {})
	if diagram is Dictionary and diagram.get("kind", "") == "netlist" and diagram.get("parts") is Array and not diagram.parts.is_empty():
		_apply_requirement_rule(result, ["electrical_symbols", "equation"], ["circuit_topology", "electrical_relationships_and_conditions", "voltage_reference", "load_and_source_conditions"], false)
	# Match uppercase mathematical operators between operands; English "and"
	# in prose must not turn an unrelated requirement into a digital circuit.
	var boolean_expression := RegEx.create_from_string("\\b(?:[A-Za-z][A-Za-z0-9_]*|[01])\\s+(?:AND|OR|XOR)\\s+(?:\\(|NOT\\b|[A-Za-z][A-Za-z0-9_]*|[01])")
	if boolean_expression.search(str(fact.get("text", ""))) != null:
		_apply_requirement_rule(result, ["digital_symbols", "tables", "parameter_animation"], ["truth_table_and_state_transitions", "logic_voltage_assumptions"], true)
	if fact.get("kind", "") == "formula" and "equation" not in result.tools:result.tools.append("equation")
	result.tools.sort()
	result.subject_checks.sort()
	return result

static func _apply_requirement_rule(result: Dictionary, tools: Array, checks: Array, dynamic: bool) -> void:
	result.mapping = "inferred_tool_requirements_not_scientific_validation"
	for tool in tools:
		var capability: String = str({"graphs":"graph", "equations":"equation", "measurements":"measurement"}.get(tool, tool))
		if capability not in result.tools:result.tools.append(capability)
	for check_name in checks:
		if check_name not in result.subject_checks:result.subject_checks.append(check_name)
	result.dynamic_required = result.dynamic_required or dynamic

static func _has_term(body: String, term: String) -> bool:
	var suffix := "" if term in ["trigon", "rearrang", "mutual induct"] else "(?:s|es)?\\b"
	return RegEx.create_from_string("\\b" + term + suffix).search(body) != null

## Session contract: course, week, session_id, evidence_kind (fixture/live_ai/
## session_recovery), minisegments [{concept_ids, presentation, validation?}],
## generation? (latency_ms/input_tokens/output_tokens/cost_usd/cost_kind).
## Omitted evidence stays untested. A validator's reported pass is recorded as
## reported evidence; it does not become an independent scientific review.
static func audit_sessions(catalog: Dictionary, sessions: Array, supported_capabilities: Array = [], review_evidence: Dictionary = {}) -> Dictionary:
	var result := {"schema":SCHEMA, "inventory_totals":catalog.get("totals", {}), "inventory_errors":catalog.get("errors", []).duplicate(), "requirements":[], "sessions":[], "diversity":[], "cross_curriculum_reuse":[], "errors":[], "costs":{"input_tokens":0, "output_tokens":0, "measured_usd":0.0, "estimated_usd":0.0, "unreported_sessions":0}, "summary":{"untested":0, "fixture_only":0, "live_ai_observed":0, "failed":0, "unsupported":0, "capability_mapping_review_pending":0, "scientific_review_pending":0, "render_review_pending":0}}
	var observations := {}
	var known_requirements := {}
	for requirement in catalog.get("requirements", []):known_requirements[str(requirement.id)] = requirement
	var unique_sessions := {}
	var groups := {}
	var reused := {}
	for raw_session in sessions:
		if not raw_session is Dictionary:
			result.errors.append("Malformed session evidence.")
			continue
		var id := str(raw_session.get("session_id", ""))
		var evidence := str(raw_session.get("evidence_kind", "unspecified"))
		var course := str(raw_session.get("course", ""))
		var week := int(raw_session.get("week", 0))
		var session_errors: Array = []
		if id.is_empty() or unique_sessions.has(id):
			result.errors.append("Missing or duplicate independent session ID: " + id)
			continue
		unique_sessions[id] = true
		if evidence not in ["fixture", "live_ai", "session_recovery"]:session_errors.append("Session evidence kind is unspecified or unsupported.")
		var unit_signatures: Array = []
		var units: Variant = raw_session.get("minisegments", [])
		if not units is Array:units = [];session_errors.append("Session minisegments must be an array.")
		if units.is_empty():session_errors.append("No generated minisegments supplied.")
		for unit in units:
			if not unit is Dictionary:session_errors.append("Malformed minisegment.");continue
			var document: Variant = unit.get("presentation", {})
			var inspected := inspect_presentation(document)
			if evidence == "live_ai" and document is Dictionary and (document.get("reviewed_template", false) or str(document.get("origin", "")) in ["reviewed_concept_presentation", "trusted_material", "reference_fixture"]):inspected.errors.append("reference_fixture_claimed_as_live_generation")
			unit_signatures.append(inspected.semantic_fingerprint)
			var ids: Variant = unit.get("concept_ids", [])
			if not ids is Array:ids = [];session_errors.append("Minisegment concept_ids must be an array.")
			if ids.is_empty():session_errors.append("Generated minisegment covers no declared curriculum requirements.")
			for concept_id in ids:
				var key := str(concept_id)
				if not known_requirements.has(key):session_errors.append("Generated presentation claims an unknown curriculum requirement: " + key);continue
				var requirement: Dictionary = known_requirements[key]
				if requirement.course != course or int(requirement.week) != week:session_errors.append("Presentation claims a requirement from a different course/week: " + key);continue
				if not observations.has(key):observations[key] = []
				observations[key].append({"session_id":id, "evidence_kind":evidence, "inspection":inspected, "reported_validation":_validation_summary(unit.get("validation", {})), "generation_failed":bool(unit.get("generation_failed", false)), "generation_error":str(unit.get("generation_error", ""))})
				var fingerprint := str(inspected.semantic_fingerprint)
				if not fingerprint.is_empty():
					if not reused.has(fingerprint):reused[fingerprint] = {"semantic_fingerprint":fingerprint, "week_ids":[], "requirement_ids":[], "session_ids":[], "evidence_kinds":[], "status":"repeated_structure_requires_subject_review"}
					var usage: Dictionary = reused[fingerprint]
					for pair in [["week_ids", "%s:%d" % [course, week]], ["requirement_ids", key], ["session_ids", id], ["evidence_kinds", evidence]]:
						if pair[1] not in usage[pair[0]]:usage[pair[0]].append(pair[1])
		for issue in session_errors:result.errors.append(id + ": " + str(issue))
		var signature := JSON.stringify(unit_signatures).sha256_text()
		result.sessions.append({"session_id":id, "course":course, "week":week, "evidence_kind":evidence, "minisegments":units.size(), "semantic_fingerprint":signature, "errors":session_errors, "generation":_generation_summary(raw_session.get("generation", {}))})
		if evidence != "session_recovery":
			var group := "%s:%d:%s" % [course, week, str(raw_session.get("teacher_id", "unspecified"))]
			if not groups.has(group):groups[group] = []
			groups[group].append({"session_id":id, "evidence_kind":evidence, "signature":signature, "units":unit_signatures})
		_accumulate_costs(result.costs, raw_session.get("generation", {}))
	for requirement in catalog.get("requirements", []):
		var row: Dictionary = requirement.duplicate(true)
		row.missing_capabilities = []
		for capability in row.required_capabilities:
			if not supported_capabilities.is_empty() and capability not in supported_capabilities:row.missing_capabilities.append(capability)
		row.capability_check = "not_supplied" if supported_capabilities.is_empty() else "supported_tools_only" if row.missing_capabilities.is_empty() else "unsupported"
		row.observations = observations.get(str(row.id), [])
		row.failures = []
		row.scientific_validation = "not_run"
		row.rendered_review = "not_run"
		var live := false
		var fixture := false
		for observed in row.observations:
			live = live or observed.evidence_kind == "live_ai"
			fixture = fixture or observed.evidence_kind == "fixture"
			if observed.generation_failed:row.failures.append("generation_failed: " + observed.generation_error)
			for issue in observed.inspection.errors:row.failures.append(str(issue))
			if observed.inspection.text_only:row.failures.append("text_only_presentation")
			if row.dynamic_required and not observed.inspection.meaningful_motion:row.failures.append("dynamic_concept_has_no_demonstrated_motion")
			if observed.reported_validation.get("ok") == false:row.failures.append("generation_validator_reported_failure")
			if not observed.reported_validation.is_empty():row.scientific_validation = "validator_evidence_reported_requires_subject_review"
		row.status = "failed" if not row.failures.is_empty() else "live_ai_observed" if live else "fixture_only" if fixture else "untested"
		var reviews: Dictionary = _review_summary(row, review_evidence.get(str(row.id), {}))
		row.external_review = reviews
		if reviews.scientific_recorded:row.scientific_validation = "external_scientific_review_recorded"
		if reviews.visual_recorded:row.rendered_review = "external_render_review_recorded"
		if not row.missing_capabilities.is_empty():result.summary.unsupported += 1
		if row.get("capability_mapping", "") == "requires_subject_review":result.summary.capability_mapping_review_pending += 1
		result.summary[row.status] += 1
		if not reviews.scientific_recorded:result.summary.scientific_review_pending += 1
		if not reviews.visual_recorded:result.summary.render_review_pending += 1
		result.requirements.append(row)
	for group in groups:result.diversity.append(_diversity(str(group), groups[group]))
	for usage in reused.values():
		if usage.week_ids.size() > 1:result.cross_curriculum_reuse.append(usage)
	result.generation_coverage_complete = not result.requirements.is_empty() and result.inventory_errors.is_empty() and result.errors.is_empty() and result.summary.untested == 0 and result.summary.fixture_only == 0 and result.summary.failed == 0 and result.summary.unsupported == 0
	result.complete = result.generation_coverage_complete and result.summary.scientific_review_pending == 0 and result.summary.render_review_pending == 0 and result.summary.capability_mapping_review_pending == 0 and not result.diversity.is_empty() and result.diversity.all(func(item):return item.status == "distinct_structures_observed_requires_teaching_review")
	return result

static func _review_summary(requirement: Dictionary, raw: Variant) -> Dictionary:
	var result := {"scientific_recorded":false, "visual_recorded":false, "scope":"external_receipts_not_reexecuted_by_audit"}
	if not raw is Dictionary:return result
	var checks: Variant = raw.get("subject_checks", [])
	var science_ref := str(raw.get("scientific_evidence", ""))
	if raw.get("scientific_status", "") == "passed" and checks is Array and not science_ref.is_empty() and not requirement.subject_checks.is_empty() and requirement.subject_checks.all(func(name):return name in checks):
		result.scientific_recorded = true
		result.scientific_evidence = science_ref
		result.subject_checks = checks.duplicate()
	var visual_refs: Variant = raw.get("visual_evidence", [])
	if raw.get("visual_status", "") == "passed" and raw.get("review_kind", "") in ["human_render_review", "assistant_render_review"] and visual_refs is Array and not visual_refs.is_empty() and visual_refs.all(func(value):return value is String and not value.is_empty()):
		result.visual_recorded = true
		result.visual_evidence = visual_refs.duplicate()
		result.review_kind = raw.review_kind
	return result

static func inspect_presentation(raw: Variant) -> Dictionary:
	var result := {"errors":[], "text_only":true, "meaningful_motion":false, "scene_count":0, "beat_count":0, "semantic_fingerprint":"", "quality_scope":"structural_and_temporal_evidence_requires_render_and_subject_review"}
	if not raw is Dictionary or raw.is_empty():
		result.errors.append("missing_presentation_document")
		return result
	var elements: Variant = raw.get("elements", [])
	if not elements is Array:result.errors.append("invalid_presentation_elements");elements = []
	var element_ids := {}
	var aliases := {}
	var semantic_elements: Array = []
	for element in elements:
		if not element is Dictionary:result.errors.append("invalid_presentation_element");continue
		var id := str(element.get("id", ""))
		aliases[id] = "element_" + str(element_ids.size())
		element_ids[id] = true
		if element.get("kind", "") == "animation":
			result.scene_count += 1
			var scene: Variant = element.get("scene", {})
			var checked := AnimationDocument.compile(scene)
			if not checked.get("ok", false):
				result.errors.append("invalid_animation: " + str(checked.get("error", checked.get("reason", "rejected document"))))
				semantic_elements.append({"invalid_scene":true})
				continue
			else:
				var quality: Dictionary = AnimationDocument.quality_report(scene)
				for issue in quality.get("issues", []):result.errors.append("%s:%s: %s" % [str(issue.get("category", "quality")), str(issue.get("field", "scene")), str(issue.get("message", ""))])
			if scene is Dictionary:
				var objects: Variant = scene.get("objects", [])
				if objects is Array:
					for object in objects:
						if not object is Dictionary:continue
						aliases[str(object.get("id", ""))] = str(aliases[id]) + "_object_" + str(objects.find(object))
						aliases[id + "." + str(object.get("id", ""))] = aliases[str(object.get("id", ""))]
						if object.get("type", "") not in ["text", "equation", "value", "group", "camera"] and float(object.get("alpha", 1.0)) > 0.0:result.text_only = false
						if _meaningful_motion(object):result.meaningful_motion = true
						if object.get("type", "") in ["line", "path", "arrow", "component"] and object.get("bindings", {}) is Dictionary:
							var visibility := str(object.get("bindings", {}).get("alpha", ""))
							for measurement in scene.get("measurements", []):
								if measurement is Dictionary and _has_term(visibility, str(measurement.get("id", ""))):result.meaningful_motion = true
				semantic_elements.append(_scene_semantics(scene))
		elif element.get("kind", "") == "diagram" and element.get("command", {}) is Dictionary and not element.get("command", {}).is_empty():
			result.text_only = false
			semantic_elements.append({"diagram":_semantic_value(element.command, {})})
	var beats: Variant = raw.get("beats", [])
	if not beats is Array:beats = [];result.errors.append("invalid_narration_beats")
	result.beat_count = beats.size()
	if beats.is_empty():result.errors.append("missing_synchronization_cues")
	var semantic_beats: Array = []
	for beat in beats:
		if not beat is Dictionary:result.errors.append("invalid_narration_beat");continue
		if str(beat.get("narration", "")).strip_edges().is_empty():result.errors.append("empty_narration_beat")
		var focus: Variant = beat.get("focus_ids", [])
		if not focus is Array or focus.is_empty():result.errors.append("narration_without_visual_reference")
		else:
			for reference in focus:
				if not element_ids.has(str(reference).get_slice(".", 0)):result.errors.append("unknown_narration_visual_reference: " + str(reference))
		var commands: Variant = beat.get("animation_commands", [])
		if commands is Array:
			for command in commands:
				if command is Dictionary and command.get("command", {}) is Dictionary and command.get("command", {}).get("op", "") == "parameter":result.meaningful_motion = true
		semantic_beats.append({"stage":beat.get("stage", 0), "reveals":_semantic_value(beat.get("reveal_ids", []), aliases), "commands":_semantic_value(commands, aliases)})
	result.semantic_fingerprint = JSON.stringify({"elements":semantic_elements, "beats":semantic_beats}, "", true).sha256_text()
	return result

static func _meaningful_motion(object: Dictionary) -> bool:
	if object.get("type", "") in ["text", "equation", "value", "camera", "group"]:return false
	if object.get("type", "") == "particles":return float(object.get("rate", 1.0)) != 0.0
	for fields in [object.get("bindings", {}), object.get("tracks", {})]:
		if not fields is Dictionary:continue
		for key in fields:
			if key in ["x", "y", "rotation", "points", "scale", "width", "height", "radius"]:return true
	if object.get("type", "") == "graph":
		return RegEx.create_from_string("\\bt\\b").search(str(object.get("function", ""))) != null or (object.get("bindings", {}) is Dictionary and object.get("bindings", {}).has("progress")) or (object.get("tracks", {}) is Dictionary and object.get("tracks", {}).has("progress"))
	return false

## Excludes paint, coordinates, narration wording and numeric substitutions.
## Retains object kinds, relationships, expression structure and reveal/action
## order, so recoloring a reviewed scene cannot establish semantic diversity.
static func _scene_semantics(scene: Dictionary) -> Dictionary:
	var aliases := {}
	var index := 0
	var objects: Array = scene.get("objects", []) if scene.get("objects", []) is Array else []
	var measurements: Array = scene.get("measurements", []) if scene.get("measurements", []) is Array else []
	var parameters: Dictionary = scene.get("parameters", {}) if scene.get("parameters", {}) is Dictionary else {}
	for object in objects:
		if object is Dictionary:aliases[str(object.get("id", ""))] = "object_" + str(index);index += 1
	index = 0
	for key in parameters:aliases[str(key)] = "parameter_" + str(index);index += 1
	index = 0
	for measurement in measurements:
		if measurement is Dictionary:aliases[str(measurement.get("id", ""))] = "measurement_" + str(index);index += 1
	return {"objects":_semantic_value(objects, aliases), "measurements":_semantic_value(measurements, aliases)}

static func _semantic_value(value: Variant, aliases: Dictionary, parent_key: String = "") -> Variant:
	if value is Dictionary:
		var normalized := {}
		for key in value:
			if key in ["title", "subtitle", "text", "color", "fill", "font", "stroke", "alpha", "layer", "x", "y", "width", "height", "radius", "rotation", "scale", "duration", "start", "end", "at", "inspection_ms", "label", "unit", "value"] and parent_key not in ["bindings", "tracks"]:continue
			normalized[str(key)] = _semantic_value(value[key], aliases, str(key))
		return normalized
	if value is Array:
		if parent_key == "points":return {"vertices":value.size()}
		var normalized: Array = []
		for item in value:normalized.append(_semantic_value(item, aliases, parent_key))
		return normalized
	if value is String:
		var normalized := _identifiers(str(value), aliases)
		if parent_key in ["function", "x_function", "expression", "bindings"] or parent_key in AnimationDocument.PROPERTIES:
			normalized = RegEx.create_from_string("(?<![a-z_])[0-9]+(?:\\.[0-9]+)?(?:[eE][+-]?[0-9]+)?").sub(normalized, "#", true)
		return normalized
	if value is int or value is float:return "#"
	return value

static func _identifiers(value: String, aliases: Dictionary) -> String:
	if aliases.has(value):return str(aliases[value])
	var result := ""
	var cursor := 0
	for token in RegEx.create_from_string("[A-Za-z_][A-Za-z0-9_]*").search_all(value):
		result += value.substr(cursor, token.get_start() - cursor) + str(aliases.get(token.get_string(), token.get_string()))
		cursor = token.get_end()
	return result + value.substr(cursor)

static func _diversity(group: String, entries: Array) -> Dictionary:
	var signatures := {}
	var live := 0
	var repeats: Array = []
	for entry in entries:
		if entry.evidence_kind == "live_ai":live += 1
		if signatures.has(entry.signature):repeats.append([signatures[entry.signature], entry.session_id])
		else:signatures[entry.signature] = entry.session_id
	return {"group":group, "independent_sessions":entries.size(), "live_ai_sessions":live, "unique_semantic_presentations":signatures.size(), "repeated_pairs":repeats, "status":"insufficient_sessions" if entries.size() < 2 else "repeated_presentation" if not repeats.is_empty() else "fixture_only" if live < 2 else "distinct_structures_observed_requires_teaching_review"}

static func _validation_summary(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.is_empty():return {}
	return {"ok":raw.get("ok"), "errors":raw.get("errors", []).duplicate() if raw.get("errors", []) is Array else [], "issues":raw.get("issues", []).duplicate(true) if raw.get("issues", []) is Array else []}

static func _generation_summary(raw: Variant) -> Dictionary:
	var result := {}
	if not raw is Dictionary:return result
	for key in ["latency_ms", "input_tokens", "output_tokens", "cost_usd", "attempts"]:
		if (raw.get(key) is int or raw.get(key) is float) and is_finite(float(raw[key])) and float(raw[key]) >= 0.0:result[key] = raw[key]
	if raw.get("cost_kind", "") in ["measured", "estimated"]:result.cost_kind = raw.cost_kind
	return result

static func _accumulate_costs(total: Dictionary, raw: Variant) -> void:
	var generation := _generation_summary(raw)
	if not generation.has("input_tokens") or not generation.has("output_tokens") or not generation.has("cost_usd") or not generation.has("cost_kind"):total.unreported_sessions += 1
	for key in ["input_tokens", "output_tokens"]:total[key] += int(generation.get(key, 0))
	if generation.has("cost_usd") and generation.get("cost_kind", "") in ["measured", "estimated"]:total[str(generation.cost_kind) + "_usd"] += float(generation.cost_usd)
