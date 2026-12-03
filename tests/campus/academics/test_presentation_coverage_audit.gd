extends SceneTree
## Actual catalog inventory plus adversarial evidence-accounting fixtures.
## This intentionally does not call an AI or claim generated teaching quality.
const Audit = preload("res://scripts/campus/academics/presentation_coverage_audit.gd")
const Provider = preload("res://scripts/campus_course_provider.gd")
const Catalog = preload("res://scripts/campus/academics/curriculum_objective_catalog.gd")
const Document = preload("res://scripts/procedural_animation/document.gd")
var failures: Array[String] = []
var checks := 0

class ExtraCourseProvider extends RefCounted:
	var actual = Provider.new()
	func catalog() -> Array:return actual.catalog() + [{"id":"FUTURE101", "title":"Future content"}]
	func weeks(course: String, kind: String) -> Array:return [{"week":1, "title":"Unmapped concept"}] if course == "FUTURE101" else actual.weeks(course, kind)
	func lesson(course: String, week: int, kind: String, duration: int) -> Dictionary:return {"error":"No authoritative curriculum yet"} if course == "FUTURE101" else actual.lesson(course, week, kind, duration)

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:failures.append(message);printerr(message)

func _presentation(extra_geometry: bool = false) -> Dictionary:
	var objects: Array = [
		{"id":"wire", "type":"path", "points":[[120,240],[810,240]], "color":"82c8dc", "stroke":5},
		{"id":"moving", "type":"circle", "radius":12, "y":240, "color":"46dfc1", "fill":"46dfc1", "bindings":{"x":"120+80*t"}},
		{"id":"label", "type":"text", "text":"Follow the motion", "x":220, "y":145, "width":550, "font":32}
	]
	if extra_geometry:objects.append({"id":"comparison", "type":"graph", "x":100, "y":300, "width":700, "height":140, "function":"sin(u)", "x_min":0, "x_max":6.28, "y_min":-1, "y_max":1})
	return {"origin":"reference_fixture", "elements":[{"id":"view", "kind":"animation", "scene":{"version":1, "title":"Audit fixture, not live generation", "duration":8, "loop":false, "objects":objects}}], "beats":[{"id":"observe", "narration":"Watch the marker travel along this path.", "stage":0, "reveal_ids":["view"], "focus_ids":["view.moving"]}]}

func _session(id: String, requirement: Dictionary, presentation: Dictionary, evidence_kind: String = "fixture") -> Dictionary:
	return {"session_id":id, "course":requirement.course, "week":requirement.week, "teacher_id":"audit", "evidence_kind":evidence_kind, "minisegments":[{"concept_ids":[requirement.id], "presentation":presentation}]}

func run() -> void:
	var started := Time.get_ticks_usec()
	var provider := Provider.new()
	var inventory := Audit.inventory(provider)
	check(inventory.get("ok", false), "Actual provider inventory failed: " + str(inventory.errors))
	check(inventory.courses.size() == provider.catalog().size(), "Audit omitted an implemented provider course")
	var expected_weeks := 0
	for course in provider.catalog():
		expected_weeks += provider.weeks(str(course.id), "lecture").size()
		var row: Array = inventory.courses.filter(func(item):return item.course == course.id)
		check(row.size() == 1 and row[0].weeks == Catalog.WEEKS.get(str(course.id), []).size(), "Audit missed actual lecture weeks for " + str(course.id))
	check(inventory.weeks.size() == expected_weeks, "Audit uses a fixed week allowlist")
	var seen := {}
	var concepts := 0
	var requirement: Dictionary = {}
	for row in inventory.requirements:
		check(not seen.has(row.id), "Duplicate inventory requirement: " + str(row.id))
		seen[row.id] = true
		check(not row.required_capabilities.is_empty(), "Requirement omitted visualization tools")
		if row.kind == "concept":concepts += 1
		if row.title == "Current and charge flow" and row.course == "ELM253" and int(row.week) == 1:requirement = row
	check(inventory.totals.requirements == seen.size() and inventory.totals.concepts == concepts, "Reported inventory totals differ from detailed rows")
	check(not requirement.is_empty() and requirement.dynamic_required, "Current-flow requirement lost its dynamic visualization need")
	check(not Audit.inventory(ExtraCourseProvider.new()).errors.is_empty(), "An unsupported future provider course disappeared instead of failing the audit")
	var switching := Audit.requirements_for({"title":"Converting DC to AC by switching", "text":"A bridge applies opposite DC polarities for equal times.", "kind":"example"})
	check(switching.dynamic_required and "electrical_symbols" in switching.tools and "switching_states_and_conduction" in switching.subject_checks, "Switching applications lost their physical state requirements")
	var loop := Audit.requirements_for({"title":"Loop consistency", "text":"Keep one signed polarity convention.", "kind":"concept"})
	check("voltage_reference" in loop.subject_checks and "equation" in loop.tools, "Source loop polarity lacks a mathematical and physical reference check")
	var topology := Audit.requirements_for({"title":"Identifying mixed network sections", "text":"Preserve both external terminals.", "kind":"concept"})
	check("circuit_topology" in topology.subject_checks, "Mixed networks lost their connectivity check")
	var explicit_netlist := {"title":"Worked application and interpretation", "text":"Use the supplied terminal values.", "kind":"example", "resources":{"diagram":{"kind":"netlist", "parts":[{"kind":"R", "a":"p", "b":"g", "value":1000}]}}}
	check("electrical_symbols" in Audit.requirements_for(explicit_netlist).tools, "An explicit application netlist was ignored")
	explicit_netlist.resources.diagram.parts = []
	check(Audit.requirements_for(explicit_netlist).mapping == "requires_subject_review", "An empty diagram was treated as meaningful circuit evidence")
	var boolean := Audit.requirements_for({"title":"Worked application and interpretation", "text":"A AND (B OR NOT B) simplifies to A.", "kind":"example"})
	check("digital_symbols" in boolean.tools and boolean.dynamic_required, "Explicit Boolean operators were not recognized")
	check(Audit.requirements_for({"title":"Unmapped subject", "text":"Discuss apples and oranges.", "kind":"concept"}).mapping == "requires_subject_review", "English conjunctions silently count as Boolean evidence")
	var capabilities: Array = Document.supported_capabilities() + ["narration_cues"]
	var no_evidence := Audit.audit_sessions(inventory, [], capabilities)
	check(no_evidence.summary.untested == inventory.totals.requirements and no_evidence.summary.live_ai_observed == 0, "Catalog discovery was mistaken for actual generated coverage")
	check(not no_evidence.complete, "An ungenerated curriculum was reported complete")
	var minimal := {"totals":{"requirements":1}, "requirements":[requirement], "errors":[]}
	var first := _presentation()
	var inspection := Audit.inspect_presentation(first)
	check(inspection.errors.is_empty() and not inspection.text_only and inspection.meaningful_motion, "Valid structural fixture was rejected: " + str(inspection.errors))
	var fixture := Audit.audit_sessions(minimal, [_session("a", requirement, first)], capabilities)
	check(fixture.summary.fixture_only == 1 and fixture.summary.live_ai_observed == 0, "Fixture evidence was promoted to live model evidence")
	check(fixture.summary.scientific_review_pending == 1 and fixture.summary.render_review_pending == 1, "Structural validation was promoted to scientific/rendered review")
	check(not fixture.complete and fixture.costs.unreported_sessions == 1, "Fixture or unreported API costs were represented as full acceptance")
	var fake_live := Audit.audit_sessions(minimal, [_session("false_live", requirement, first, "live_ai")], capabilities)
	check(fake_live.summary.failed == 1, "A reviewed reference fixture was accepted as live generation")
	var paint := first.duplicate(true)
	paint.elements[0].scene.objects[1].color = "ffc671"
	paint.elements[0].scene.objects[1].bindings.x = "240+40*t"
	paint.elements[0].scene.objects[2].text = "A differently worded label"
	check(Audit.inspect_presentation(paint).semantic_fingerprint == inspection.semantic_fingerprint, "Recoloring, wording or numeric substitutions counted as structural diversity")
	var renamed := first.duplicate(true)
	renamed.elements[0].id = "renamed_view"
	renamed.elements[0].scene.objects[1].id = "renamed_marker"
	renamed.beats[0].reveal_ids = ["renamed_view"]
	renamed.beats[0].focus_ids = ["renamed_view.renamed_marker"]
	check(Audit.inspect_presentation(renamed).semantic_fingerprint == inspection.semantic_fingerprint, "Renaming opaque IDs counted as new teaching composition")
	var diversity := Audit.audit_sessions(minimal, [_session("a", requirement, first), _session("b", requirement, paint), _session("restore", requirement, first, "session_recovery")], capabilities)
	check(diversity.diversity[0].independent_sessions == 2 and diversity.diversity[0].status == "repeated_presentation", "Exact-session restoration or cosmetic changes satisfied independence/diversity")
	var changed := _presentation(true)
	check(Audit.inspect_presentation(changed).semantic_fingerprint != inspection.semantic_fingerprint, "A new comparison graph was lost in semantic normalization")
	var distinct := Audit.audit_sessions(minimal, [_session("a", requirement, first), _session("c", requirement, changed)], capabilities)
	check(distinct.diversity[0].status == "fixture_only", "Different fixtures were claimed as independent live generation diversity")
	var next_week := requirement.duplicate(true)
	next_week.week = int(requirement.week) + 1
	next_week.id = str(requirement.id) + "_new_week_fixture"
	var two_weeks := {"requirements":[requirement, next_week],"errors":[]}
	var reused := Audit.audit_sessions(two_weeks,[_session("week_one",requirement,first),_session("week_two",next_week,paint)],capabilities)
	check(reused.cross_curriculum_reuse.size() == 1 and reused.cross_curriculum_reuse[0].week_ids.size() == 2,"The same composition reused across different weeks escaped the audit")
	var text_only := {"elements":[{"id":"words", "kind":"text", "text":"Current means charge per second."}], "beats":[{"narration":"Current means charge per second.", "focus_ids":["words"]}]}
	check(Audit.inspect_presentation(text_only).text_only, "A text-only presentation escaped detection")
	check(Audit.audit_sessions(minimal, [_session("words", requirement, text_only)], capabilities).summary.failed == 1, "Text-only dynamic teaching passed coverage")
	var static_scene := first.duplicate(true)
	static_scene.elements[0].scene.objects[1].erase("bindings")
	check(Audit.audit_sessions(minimal, [_session("static", requirement, static_scene)], capabilities).summary.failed == 1, "A static current-flow scene passed dynamic coverage")
	var no_cues := first.duplicate(true)
	no_cues.beats = []
	check("missing_synchronization_cues" in Audit.inspect_presentation(no_cues).errors, "Missing narration synchronization was ignored")
	var wrong_reference := first.duplicate(true)
	wrong_reference.beats[0].focus_ids = ["missing.object"]
	check(not Audit.inspect_presentation(wrong_reference).errors.is_empty(), "A nonexistent visual reference passed the audit")
	var wrong_week := _session("wrong_week", requirement, first)
	wrong_week.week = int(requirement.week) + 1
	var rejected := Audit.audit_sessions(minimal, [wrong_week], capabilities)
	check(not rejected.errors.is_empty() and rejected.summary.untested == 1, "A presentation was credited to an unrelated week's concept")
	var failed_generation := _session("generation_failure", requirement, {})
	failed_generation.minisegments[0].generation_failed = true
	failed_generation.minisegments[0].generation_error = "Provider unavailable"
	check(Audit.audit_sessions(minimal, [failed_generation], capabilities).summary.failed == 1, "Failed generation silently became successful coverage")
	check(Audit.audit_sessions(minimal, [], ["geometry"]).summary.unsupported == 1, "Missing engine tools were hidden by a generic capability claim")
	var metered := _session("metered_fixture", requirement, first)
	metered.generation = {"input_tokens":100, "output_tokens":50, "latency_ms":250, "cost_usd":0.001, "cost_kind":"estimated", "api_key":"must_not_export"}
	var costs := Audit.audit_sessions(minimal, [metered], capabilities)
	check(costs.costs.input_tokens == 100 and costs.costs.output_tokens == 50 and is_equal_approx(costs.costs.estimated_usd, 0.001) and is_zero_approx(costs.costs.measured_usd), "Token/cost accounting mixed estimates with measured charges")
	check(not JSON.stringify(costs).contains("must_not_export"), "Unrelated credential-like fields entered diagnostic evidence")
	var unsupported := {"elements":[{"id":"bad", "kind":"animation", "scene":{"version":1,"title":"bad","duration":1,"objects":"malformed"}}],"beats":[]}
	check(not Audit.inspect_presentation(unsupported).errors.is_empty(), "Malformed scene crashed or passed audit")
	var metrics := {"checks":checks, "inventory":inventory.totals, "audit_status":no_evidence.summary, "elapsed_ms":float(Time.get_ticks_usec() - started) / 1000.0, "live_ai":false, "evidence":"catalog_inventory_and_adversarial_fixtures", "generation_cost":"not_measured_no_live_generation"}
	var output := OS.get_environment("LABVOLT_PRESENTATION_AUDIT_OUTPUT")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output.get_base_dir())
		var file := FileAccess.open(output, FileAccess.WRITE)
		check(file != null, "Could not write requested coverage audit evidence")
		metrics.checks = checks
		if file != null:file.store_string(JSON.stringify({"metrics":metrics, "inventory":inventory, "coverage":no_evidence}, "\t"));file.close()
	print("PRESENTATION_COVERAGE_AUDIT_METRICS ", JSON.stringify(metrics))
	print("PRESENTATION_COVERAGE_AUDIT ", "PASS" if failures.is_empty() else "FAIL", " (", checks, " checks)")
	quit(0 if failures.is_empty() else 1)
