extends RefCounted
## Permanent course/week main segments. Teacher profiles and seeds have no
## input to this API. AI authors the plan *inside* a segment after this loads.
const Validator = preload("res://scripts/campus/academics/curriculum_validator.gd")

static func from_source(source: Dictionary) -> Dictionary:
	if source.get("kind", "") != "lecture" or not source.get("predefined_curriculum", false):
		return {"ok": false, "reason": "This source has no predefined lecture curriculum."}
	var errors := validate_source(source)
	if not errors.is_empty():
		return {"ok": false, "reason": " ".join(errors), "errors": errors}
	var recipe: Dictionary = Validator.local_recipe(source)
	var result: Dictionary = Validator.validate(JSON.stringify(recipe), source)
	if result.get("ok", false):
		result.provenance = "predefined"
		result.curriculum_id = "%s:lecture:%d" % [str(source.course), int(source.week)]
	return result

static func validate_source(source: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if not source.get("objectives") is Array or not source.get("facts") is Array:
		errors.append("Predefined objectives and requirements must be arrays.")
		return errors
	for error in source.get("errors", []):
		errors.append(str(error))
	var known: Dictionary = {}
	for item in source.get("prerequisites", []):
		known[str(item.get("id", ""))] = true
	var owners: Dictionary = {}
	for objective in source.get("objectives", []):
		if not objective is Dictionary:
			errors.append("A predefined segment is not an object.")
			continue
		var id := str(objective.get("id", ""))
		if id.is_empty() or owners.has(id):
			errors.append("A predefined segment has a missing or duplicate identity: " + id)
		for prerequisite in objective.get("prerequisite_objective_ids", []):
			if not owners.has(str(prerequisite)):
				errors.append("A main segment has an unknown or forward prerequisite: %s -> %s" % [id, str(prerequisite)])
		owners[id] = true
		var requirements: Variant = objective.get("concept_requirements", [])
		if not requirements is Array:
			errors.append("Segment requirements must be an array: " + id)
			continue
		if requirements.is_empty():
			errors.append("Segment lacks individual educational requirements: " + id)
		if objective.get("source_references", []).is_empty():
			errors.append("Segment lacks source references: " + id)
		for requirement in requirements:
			if not requirement is Dictionary:
				errors.append("A segment requirement is not an object: " + id)
				continue
			var requirement_id := str(requirement.get("id", ""))
			if requirement_id.is_empty() or known.has(requirement_id):
				errors.append("Requirement identity is missing or duplicated: " + requirement_id)
			if str(requirement.get("text", "")).strip_edges().length() < 30:
				errors.append("Requirement has insufficient educational content: " + requirement_id)
			var dependencies: Variant = requirement.get("requires", [])
			if not dependencies is Array:
				errors.append("Requirement prerequisites must be an array: " + requirement_id)
				continue
			for dependency in dependencies:
				if not known.has(str(dependency)):
					errors.append("Requirement has an unknown or forward prerequisite: %s -> %s" % [requirement_id, str(dependency)])
			if requirement.get("completion_criteria", []).is_empty():
				errors.append("Requirement lacks a completion criterion: " + requirement_id)
			known[requirement_id] = true
	if owners.is_empty():
		errors.append("The predefined curriculum has no main segments.")
	return errors
