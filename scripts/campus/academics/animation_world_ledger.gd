extends RefCounted
## Host-owned coverage accounting. Playback ending never changes admission.
const STATUSES := ["planned", "composing", "structurally_invalid", "repairing", "structurally_valid", "awaiting_review", "semantically_rejected", "approved", "unattempted", "blocked_by_dependency", "canceled", "timed_out"]
const INTENTS := ["introduce", "name_parts", "static_relationship", "process", "comparison", "inspect", "continuous", "transform", "result"]
const STATIC_INTENTS := ["introduce", "name_parts", "static_relationship", "inspect", "result"]

static func create(scenes: Array) -> Array:
	var ledger: Array = []
	for index in scenes.size():
		var scene: Dictionary = scenes[index]
		ledger.append({"id": "scene_" + str(index + 1), "index": index + 1,
			"goal": str(scene.get("goal", "Explain the requested idea.")), "narration": str(scene.get("narration", "")),
			"required_relationships": scene.get("required_relationships", []).duplicate(true),
			"objectives": scene.get("objectives", [str(scene.get("goal", "Requested explanation"))]).duplicate(true),
			"dependencies": scene.get("dependencies", []).duplicate(true), "essential": bool(scene.get("essential", true)),
			"intent": intent(scene), "status": "planned", "available": false, "errors": [], "history": [], "attempts": 0})
	return ledger

static func intent(scene: Dictionary) -> String:
	var explicit := str(scene.get("intent", ""))
	if explicit in INTENTS: return explicit
	# Legacy scenes did not specify intent. An inspection/parts introduction
	# may be still even when it names a moving mechanism. Explicit process
	# wording takes precedence; this fallback is not a semantic-review claim.
	var goal := str(scene.get("goal", "")).to_lower()
	if RegEx.create_from_string("\\b(?:inspect|freeze|instant|name the|identify the|introduce the parts|label the parts)\\b").search(goal) != null: return "inspect"
	var text := goal + " " + str(scene.get("narration", "")).to_lower()
	if RegEx.create_from_string("\\b(?:roll(?:s|ing)?|spin(?:s|ning)?|rotat(?:e|es|ing|ion)|flow(?:s|ing)?|mov(?:e|es|ing)|bounce(?:s|ing)?|revers(?:e|es|ing|al)|oscillat(?:e|es|ing|ion)|charg(?:e|es|ing)|discharg(?:e|es|ing)|accelerat(?:e|es|ing|ion)|dip(?:s|ping)?|trace(?:s|ing)?|transform(?:s|ing|ation)?)\\b").search(text) != null: return "process"
	return "static_relationship"

static func update(entry: Dictionary, status: String, errors: Array = []) -> void:
	if status not in STATUSES: return
	if entry.get("status") != status:
		entry.get_or_add("history", []).append({"status": status, "at_ms": Time.get_ticks_msec()})
	entry.status = status
	entry.errors = errors.duplicate(true)

static func blocked(entry: Dictionary, ledger: Array) -> Array:
	var missing: Array = []
	for id in entry.get("dependencies", []):
		if not ledger.any(func(other): return other.get("id") == id and other.get("status") == "approved"): missing.append(id)
	return missing

static func coverage(ledger: Array) -> Dictionary:
	var result := {"planned": ledger.size(), "available": 0, "approved": 0, "rejected": 0, "unattempted": 0, "blocked": 0, "missing_objectives": [], "complete": false, "fully_approved": false}
	var essential_complete := true
	for entry: Dictionary in ledger:
		if entry.get("available", false): result.available += 1
		var status := str(entry.get("status", "unattempted"))
		if status == "approved": result.approved += 1
		if status in ["structurally_invalid", "semantically_rejected"]: result.rejected += 1
		if status in ["planned", "unattempted", "canceled", "timed_out"] and int(entry.get("attempts", 0)) == 0: result.unattempted += 1
		if status == "blocked_by_dependency": result.blocked += 1
		if entry.get("essential", true) and status != "approved":
			essential_complete = false
			for objective in entry.get("objectives", [entry.get("goal", "")]):
				if objective not in result.missing_objectives: result.missing_objectives.append(objective)
	result.complete = result.available == result.planned and result.planned > 0
	result.fully_approved = essential_complete and result.approved == result.planned and result.planned > 0
	result.status = "approved" if result.fully_approved else "failed" if result.available == 0 else "incomplete" if not result.complete else "unvalidated"
	return result
