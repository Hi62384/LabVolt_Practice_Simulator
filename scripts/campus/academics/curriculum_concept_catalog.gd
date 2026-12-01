extends RefCounted
## Authored concept requirements, not inferred topic names or sentence fragments.
## The asset is an immutable curriculum; callers receive a detached copy.
const PATH := "res://assets/campus/curricula/lecture_requirements.json"
static var _segments: Dictionary = {}
static var _applications: Dictionary = {}
static var _errors: Array[String] = []
static var _loaded := false
static var _math_references: Array = []

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary or int(parsed.get("schema_version", -1)) != 1:
		_errors.append("The permanent concept catalog is missing or has an unsupported schema.")
		return
	if not parsed.get("segments") is Dictionary or not parsed.get("application_prerequisites") is Dictionary:
		_errors.append("The permanent concept catalog must contain segments and application prerequisites.")
		return
	_segments = parsed.segments
	_applications = parsed.application_prerequisites
	_errors = validate_entries(_segments)
	for key in _applications:
		if not _applications[key] is Array or _applications[key].is_empty():
			_errors.append("A worked application lacks explicit prerequisites: " + str(key))
			continue
		for id in _applications[key]:
			if prerequisite_reference(str(id)).is_empty():
				_errors.append("A worked application refers to an unknown concept: " + str(id))

static func for_segment(course: String, week: int, slug: String) -> Dictionary:
	_load()
	var entry: Variant = _segments.get("%s:%d:%s" % [course, week, slug], {})
	return entry.duplicate(true) if entry is Dictionary else {}

static func application_prerequisites(course: String, week: int) -> Array:
	_load()
	var value: Variant = _applications.get("%s:%d" % [course, week], [])
	return value.duplicate() if value is Array else []

static func catalog_errors() -> Array[String]:
	_load()
	return _errors.duplicate()

static func validate_entries(entries: Dictionary) -> Array[String]:
	# Validate the entire course graph, including references across weeks or
	# courses. Per-source ordering alone cannot catch a cross-week cycle.
	var errors: Array[String] = []
	var graph: Dictionary = {}
	for key in entries:
		var segment: Variant = entries[key]
		var parts := str(key).split(":")
		if parts.size() != 3 or not parts[1].is_valid_int() or not segment is Dictionary or not segment.get("concepts") is Array:
			errors.append("A concept-catalog segment has an invalid identity or concepts: " + str(key))
			continue
		var external: Variant = segment.get("prerequisite_concepts", [])
		if not external is Array:
			errors.append("Segment prerequisites must be an array: " + str(key))
			continue
		for concept in segment.concepts:
			if not concept is Dictionary or not concept.get("slug") is String or str(concept.slug).is_empty() or not concept.get("requires") is Array:
				errors.append("A catalog concept lacks an identity or explicit prerequisites: " + str(key))
				continue
			var id := "objective:" + str(key) + ":concept:" + str(concept.slug)
			if graph.has(id):
				errors.append("Duplicate catalog concept: " + id)
				continue
			var dependencies: Array = external.duplicate()
			for required in concept.requires:
				dependencies.append("objective:" + str(key) + ":concept:" + str(required))
			graph[id] = dependencies
	for id in graph:
		var parts := str(id).split(":")
		for dependency in graph[id]:
			var required := str(dependency)
			if not graph.has(required):
				errors.append("A concept prerequisite cannot be reached: %s -> %s" % [id, required])
				continue
			var target := required.split(":")
			if parts[1] == target[1] and int(target[2]) > int(parts[2]):
				errors.append("A concept depends on a later course week: %s -> %s" % [id, required])
	if not errors.is_empty():
		return errors
	var remaining := graph.duplicate(true)
	while not remaining.is_empty():
		var ready: Array = []
		for id in remaining:
			if remaining[id].all(func(dependency): return not remaining.has(str(dependency))):
				ready.append(id)
		if ready.is_empty():
			errors.append("The concept prerequisite graph contains a cycle: " + ", ".join(remaining.keys()))
			break
		for id in ready:
			remaining.erase(id)
	return errors

static func source_reference(course: String, week: int, supplied: Dictionary) -> Dictionary:
	if not supplied.is_empty():
		return supplied.duplicate(true)
	if course != "MTH255":
		return {}
	# The mathematics provider omitted original references from its presentation.
	# Use only the documented names and week mapping, never private Library IDs.
	if _math_references.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/mth255/source_coverage.json"))
		if parsed is Dictionary:
			_math_references = parsed.get("references", [])
	var names: Array[String] = []
	for reference in _math_references:
		if week in reference.get("week_mapping", []):
			names.append(str(reference.get("name", "")))
	return {"document": "; ".join(names), "unit": int((week + 1) / 2), "basis": "Repository source_coverage.json week mapping; independently authored teaching requirements.", "curriculum": "res://assets/mth255/curriculum.json"}

static func prerequisite_reference(id: String) -> Dictionary:
	var parts := id.split(":")
	if parts.size() != 6 or parts[0] != "objective" or parts[4] != "concept" or not parts[2].is_valid_int():
		return {}
	var segment := for_segment(parts[1], int(parts[2]), parts[3])
	for concept in segment.get("concepts", []):
		if concept.get("slug", "") == parts[5]:
			return {"id": id, "title": concept.title, "text": concept.text, "kind": "concept", "status": "prerequisite_reference_not_student_mastery", "source_references": [{"document": PATH, "segment": "%s:%s:%s" % [parts[1], parts[2], parts[3]]}]}
	return {}
