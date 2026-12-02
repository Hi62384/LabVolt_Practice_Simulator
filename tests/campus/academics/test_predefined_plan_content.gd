extends SceneTree
## Cross-module content contract for every permanent segment and the two
## contrasting teacher profiles. Local plans are not live-provider evidence.
const Provider = preload("res://scripts/campus_course_provider.gd")
const Sources = preload("res://scripts/campus/academics/curriculum_sources.gd")
const Predefined = preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Segments = preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Characters = preload("res://scripts/campus/academics/class_character_profile.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
		printerr(message)

func run() -> void:
	var provider := Provider.new()
	var total := 0
	var slides_compiled := 0
	var prompt_max := 0
	var mini_min := 10000
	var mini_max := 0
	var start := Time.get_ticks_usec()
	for course in provider.catalog():
		var code := str(course.id)
		for week in provider.weeks(code, "lecture"):
			var number := int(week.week)
			var lesson: Dictionary = provider.lesson(code, number, "lecture", 420, 2, 147)
			var source := Sources.build(lesson, {"course_id": code, "week": number, "kind": "lecture"})
			var curriculum := Predefined.from_source(source)
			check(curriculum.get("ok", false), "Source failed: %s:%d" % [code, number])
			if not curriculum.get("ok", false):
				continue
			var state := {"lecture_taught_facts": {}}
			for stage in curriculum.stages:
				stage.has_board = true
				stage.participant_count = 3
				var methods: Dictionary = {}
				for teacher in ["mr_bro", "dr_volts"]:
					var character := Characters.teacher(teacher)
					var label := "%s:%d:%s/%s" % [code, number, str(stage.title), teacher]
					var prepared := Segments.prompt(stage, state, character)
					prompt_max = maxi(prompt_max, int(prepared.get("chars", 0)))
					check(prepared.get("ok", false), "Required context exceeded budget: " + label)
					var fallback := Segments.fallback(stage, character, state)
					check(fallback.get("ok", false), "Complete local fallback failed: " + label + ": " + JSON.stringify(fallback.get("errors", fallback.get("reason", fallback))))
					if not fallback.get("ok", false):
						continue
					total += 1
					var entries: Array = fallback.plan.minisegments
					# Exercise installed visual material across electrical and mathematics curricula,
					# separately from structural validation of all 378 plans.
					if number == 1 and code in ["ELM253", "ETY155", "MTH147"]:
						var slide_preview := {"lecture_segment": int(stage.get("index", 0)), "lecture_taught_facts": state.lecture_taught_facts.duplicate(true)}
						Segments.install(slide_preview, stage, fallback.plan)
						for entry: Dictionary in entries:
							if entry.get("completion_requirements", []).is_empty() and entry.get("method", "") not in ["independent_reading", "independent_example"]:continue
							var slide: Dictionary = entry.get("prepared_slide", {})
							check(slide.get("ok", false) and not slide.get("elements", []).is_empty(), "Prepared slide invalid: " + label + ":" + str(entry.id) + " " + str(slide.get("errors", [])))
							slides_compiled += 1
					mini_min = mini(mini_min, entries.size())
					mini_max = maxi(mini_max, entries.size())
					methods[teacher] = entries.map(func(item): return item.method)
					check(entries.size() >= stage.required_fact_ids.size(), "Fallback collapsed detailed requirements: " + label)
				if methods.size() == 2:
					check(methods.mr_bro != methods.dr_volts, "Teacher plans have identical methods: %s:%d:%s" % [code, number, str(stage.title)])
				for id in stage.required_fact_ids:
					state.lecture_taught_facts[id] = {"delivered": true}
	check(total == 378, "Not every segment/teacher fallback passed")
	check(slides_compiled > 0, "No representative slides were prepared")
	print("PREDEFINED_PLAN_CONTENT_METRICS ", JSON.stringify({"plans": total, "representative_slides": slides_compiled, "maximum_prompt_chars": prompt_max, "minisegment_range": [mini_min, mini_max], "caller_ms": float(Time.get_ticks_usec() - start) / 1000.0, "live_ai": false}))
	if failures.is_empty():
		print("PREDEFINED_PLAN_CONTENT PASS")
		quit(0)
	else:
		print("PREDEFINED_PLAN_CONTENT FAIL ", failures.size())
		quit(1)
