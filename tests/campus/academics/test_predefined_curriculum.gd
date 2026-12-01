extends SceneTree
## All production course/week sources and deterministic main segments. This
## does not claim that a live model teaches well or a player understands them.
const Provider = preload("res://scripts/campus_course_provider.gd")
const Sources = preload("res://scripts/campus/academics/curriculum_sources.gd")
const Catalog = preload("res://scripts/campus/academics/curriculum_objective_catalog.gd")
const Concepts = preload("res://scripts/campus/academics/curriculum_concept_catalog.gd")
const Predefined = preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Validator = preload("res://scripts/campus/academics/curriculum_validator.gd")
const Profiles = preload("res://scripts/campus/academics/teaching_profiles.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr(message)

func run() -> void:
	var provider := Provider.new()
	var weeks := 0
	var concepts := 0
	var requirements := 0
	var stages := 0
	var first: Dictionary = {}
	var started := Time.get_ticks_usec()
	check(Concepts.catalog_errors().is_empty(), "The complete authored dependency graph is invalid: " + str(Concepts.catalog_errors()))
	graph_negative_cases()
	for course in provider.catalog():
		var code := str(course.id)
		var available: Array = provider.weeks(code, "lecture")
		check(available.size() == Catalog.WEEKS.get(code, []).size(), "Missing predefined weeks for " + code)
		for week in available:
			var number := int(week.week)
			var label := "%s:%d" % [code, number]
			var lesson: Dictionary = provider.lesson(code, number, "lecture", 420, 2, 147)
			check(lesson.get("course_id", "") == code and int(lesson.get("week", 0)) == number and lesson.get("kind", "") == "lecture", "Provider omitted permanent-curriculum identity: " + label)
			var source := Sources.build(lesson, {"course_id": code, "week": number, "kind": "lecture", "difficulty": 2})
			var immutable := JSON.stringify(source)
			var loaded := Predefined.from_source(source)
			check(loaded.get("ok", false), label + ": " + str(loaded.get("reason", "")))
			check(JSON.stringify(source) == immutable, "Loading mutated the permanent source: " + label)
			if not loaded.get("ok", false):
				continue
			weeks += 1
			requirements += source.facts.size()
			stages += loaded.stages.size()
			var catalog_rows: Array = Catalog.for_week(code, number)
			for index in catalog_rows.size():
				var objective: Dictionary = source.objectives[index]
				var authored: Array = objective.concept_requirements.filter(func(item): return item.kind == "concept")
				concepts += authored.size()
				check(authored.size() >= 2, "Dense paragraph was not decomposed: " + str(objective.id))
				check(objective.worked_examples.size() >= 1 and objective.misconceptions.size() >= 1, "Missing application or misconception: " + str(objective.id))
				check(not objective.source_references[0].is_empty(), "Original course reference missing: " + label)
				check(loaded.stages[index].title == catalog_rows[index][1], "Permanent main-segment order changed: " + label)
			for stage in loaded.stages:
				check(stage.get("predefined_curriculum", false) and stage.source_fingerprint == source.source_version, "Stage lost permanent-source identity: " + label)
				check(stage.required_fact_ids.size() == stage.concept_requirements.size(), "Concept requirements were lost in stage projection: " + label)
				check(stage.trusted_facts.all(func(item): return not item.get("completion_criteria", []).is_empty() and not item.get("source_references", []).is_empty()), "Delivery requirements lack completion or source evidence: " + label)
				check(stage.prerequisite_material.size() == stage.prerequisites.size(), "A required earlier concept has no explanation in planning context: " + label)
				check(stage.prerequisite_material.all(func(item): return item.id in stage.prerequisites and item.id not in stage.required_fact_ids and str(item.text).length() >= 30), "Prerequisite context contains an unrelated, duplicate or empty requirement: " + label)
			var canonical_recipe := JSON.stringify(Validator.local_recipe(source, 0), "", true)
			for teacher in Profiles.TEACHERS:
				# Teacher and assessment variation do not enter this curriculum API.
				var repeated := Validator.local_recipe(source, str(teacher).hash())
				check(JSON.stringify(repeated, "", true) == canonical_recipe, "Teacher seed changed permanent curriculum: " + label + "/" + str(teacher))
			check(not source.facts.any(func(item): return "click " in str(item.text).to_lower() or "open the drawer" in str(item.text).to_lower()), "Game interface instructions entered lecture: " + label)
			if code == "ELM253" and number == 1:
				first = source
				check(Sources.build(lesson, {"course_id": code, "week": number, "kind": "lecture", "difficulty": 0}).source_version == source.source_version, "Assessment difficulty metadata changed identical permanent teaching content")
				var basic: Dictionary = loaded.stages[0]
				for required_title in ["Charge", "Current and charge flow", "Ampere", "Voltage and energy", "Resistance", "Measurement and units", "Alternating current", "RMS meaning"]:
					check(basic.trusted_facts.any(func(item): return item.get("title", "") == required_title), "Missing first-principles ELM requirement: " + required_title)
				check(basic.required_fact_ids.size() >= 10, "ELM first segment can still receive one-paragraph credit")
				check(not source.facts.any(func(item): return "XL = 2" in item.text or "v = L di/dt" in item.text), "Future reactance detail leaked into equipment-fundamentals week")
	check(weeks == 50, "Not every available lecture week passed")
	check(concepts == 400, "Not every authored conceptual explanation was loaded")
	if not first.is_empty():
		negative_cases(first)
	var lab: Dictionary = provider.lesson("ETY155", 1, "lab", 420, 2, 147)
	var lab_source := Sources.build(lab, {"course_id": "ETY155", "week": 1, "kind": "lab"})
	check(not lab_source.get("predefined_curriculum", false), "Practical lab was replaced by lecture requirements")
	check(not Predefined.from_source(lab_source).get("ok", false), "Lecture loader accepted practical lab source")
	print("PREDEFINED_CURRICULUM_METRICS ", JSON.stringify({"weeks": weeks, "main_segments": stages, "concept_explanations": concepts, "requirements": requirements, "checks": checks, "caller_ms": float(Time.get_ticks_usec() - started) / 1000.0, "live_ai": false}))
	if failures.is_empty():
		print("PREDEFINED_CURRICULUM PASS")
		quit(0)
	else:
		print("PREDEFINED_CURRICULUM FAIL ", failures.size())
		quit(1)

func negative_cases(source: Dictionary) -> void:
	var broken := source.duplicate(true)
	broken.objectives[0].concept_requirements[0].text = "Voltage."
	check(not Predefined.from_source(broken).get("ok", false), "A superficial content fragment was accepted")
	broken = source.duplicate(true)
	broken.objectives[0].concept_requirements[0].requires = [broken.objectives[0].concept_requirements[1].id]
	check(not Predefined.from_source(broken).get("ok", false), "A forward conceptual prerequisite was accepted")
	broken = source.duplicate(true)
	broken.objectives[0].concept_requirements.append(broken.objectives[0].concept_requirements[0].duplicate(true))
	check(not Predefined.from_source(broken).get("ok", false), "A duplicate concept identity was accepted")
	broken = source.duplicate(true)
	broken.objectives[0].concept_requirements = []
	check(not Predefined.from_source(broken).get("ok", false), "An empty permanent segment was accepted")
	var recipe := Validator.local_recipe(source)
	recipe.segments[0].fact_ids.pop_back()
	check(not Validator.validate(JSON.stringify(recipe), source).get("ok", false), "A plan omitting part of a permanent segment was accepted")

func graph_negative_cases() -> void:
	var entries := {"FIRST:1:intro": {"concepts": [{"slug": "a", "requires": []}, {"slug": "b", "requires": ["a"]}], "prerequisite_concepts": []}, "SECOND:1:use": {"concepts": [{"slug": "c", "requires": []}], "prerequisite_concepts": ["objective:FIRST:1:intro:concept:b"]}}
	check(Concepts.validate_entries(entries).is_empty(), "A valid cross-course prerequisite could not be reached")
	var broken := entries.duplicate(true)
	broken["FIRST:1:intro"].concepts[0].requires = ["missing"]
	check(not Concepts.validate_entries(broken).is_empty(), "An unreachable prerequisite was accepted")
	broken = entries.duplicate(true)
	broken["FIRST:1:intro"].concepts[0].requires = ["b"]
	check(not Concepts.validate_entries(broken).is_empty(), "An internal concept cycle was accepted")
	broken = entries.duplicate(true)
	broken["FIRST:1:intro"].prerequisite_concepts = ["objective:SECOND:1:use:concept:c"]
	check(not Concepts.validate_entries(broken).is_empty(), "A cross-course prerequisite cycle was accepted")
	broken = {"FIRST:1:intro": {"concepts": [{"slug": "a", "requires": []}], "prerequisite_concepts": ["objective:FIRST:2:future:concept:b"]}, "FIRST:2:future": {"concepts": [{"slug": "b", "requires": []}], "prerequisite_concepts": []}}
	check(not Concepts.validate_entries(broken).is_empty(), "A later course week was treated as an established prerequisite")
