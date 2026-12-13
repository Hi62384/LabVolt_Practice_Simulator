extends RefCounted
## Versioned, self-contained diagnostic evidence. Export owns an isolated
## production renderer; import recompiles declarative source and never trusts
## serialized approval, executable resources, or provider configuration.
const Slide = preload("res://scripts/campus/academics/educational_slide.gd")
const Review = preload("res://scripts/campus/academics/rendered_presentation_review.gd")
const DebugLog = preload("res://scripts/campus/academics/classroom_debug_log.gd")
const FORMAT := "labvolt.animation_debug"
const VERSION := 1
const MAX_SCENES := 16
const MAX_FILES := 1024
const MAX_ENTRY_BYTES := 16 * 1024 * 1024
const MAX_PACKAGE_BYTES := 128 * 1024 * 1024
const MAX_JSON_NODES := 250000
const MAX_FRAMES := 384
const MAX_SOURCE_BYTES := 1536000
static var _secrets := RegEx.create_from_string("(?i)(?:sk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{10,}|bearer\\s+[A-Za-z0-9_.-]{12,}|(?:api[_ -]?key|access[_ -]?token|password)[\"']?\\s*[:=]\\s*[\"']?[^\\s,}\"']+)")

## Unlike the compact report sanitizer, this preserves all bounded scene
## arrays and deeply nested geometry. Every omission is named in the manifest.
static func sanitize(value: Variant, omitted: Array, state: Dictionary = {}, path := "$", depth := 0) -> Variant:
	state.nodes = int(state.get("nodes", 0)) + 1
	if depth > 48 or int(state.nodes) > MAX_JSON_NODES:
		if omitted.size() < 128: omitted.append({"path": path, "reason": "diagnostic_structure_budget"})
		return null
	if value is Dictionary:
		var result: Dictionary = {}
		for key in value:
			var name := str(key)
			if DebugLog._secret_field(name) or name in ["session_state", "review_images"]:
				if omitted.size() < 128: omitted.append({"path": path + "." + name, "reason": "private_or_runtime_only"})
				continue
			result[_secrets.sub(name, "[redacted]", true)] = sanitize(value[key], omitted, state, path + "." + name, depth + 1)
		return result
	if value is Array or value is PackedStringArray or value is PackedVector2Array or value is PackedVector3Array:
		var result: Array = []
		for index in value.size():
			if int(state.nodes) > MAX_JSON_NODES:
				if omitted.size() < 128: omitted.append({"path": path, "reason": "diagnostic_array_budget", "remaining": value.size() - index})
				break
			result.append(sanitize(value[index], omitted, state, "%s[%d]" % [path, index], depth + 1))
		return result
	if value is Vector2 or value is Vector2i: return [value.x, value.y]
	if value is Vector3 or value is Vector3i: return [value.x, value.y, value.z]
	if value is Rect2: return {"position": [value.position.x, value.position.y], "size": [value.size.x, value.size.y]}
	if value is Color: return "#" + value.to_html()
	if value is String or value is StringName:
		var text := str(value)
		var clean := _secrets.sub(text, "[redacted]", true)
		if clean != text and omitted.size() < 128: omitted.append({"path": path, "reason": "credential_redacted"})
		return clean
	if value == null or value is bool or value is int: return value
	if value is float: return value if is_finite(value) else null
	if omitted.size() < 128: omitted.append({"path": path, "reason": "non_serializable_runtime_value"})
	return null

static func completion(result: Dictionary) -> Dictionary:
	var diagnostics: Dictionary = result.get("diagnostics", {})
	var coverage: Dictionary = diagnostics.get("coverage", {})
	var ledger: Array = diagnostics.get("scene_ledger", [])
	var items: Array = result.get("preview_items", []) if result.get("playable_preview", false) else result.get("minisegments", [])
	var available := int(coverage.get("available", items.size()))
	var planned := int(coverage.get("planned", ledger.size() if not ledger.is_empty() else available))
	var approved := int(coverage.get("approved", available if result.get("ok", false) else 0))
	if coverage.is_empty() and not ledger.is_empty():
		approved = 0
		for scene in ledger:
			if scene is Dictionary and scene.get("status") == "approved": approved += 1
	var status := "failed" if available == 0 else "incomplete" if available < planned else "approved" if result.get("ok", false) and approved == planned else "unvalidated"
	var headline := "Generation failed — no playable scenes"
	if status == "approved": headline = "Approved — %d of %d scenes validated" % [approved, planned]
	elif status == "incomplete": headline = "Incomplete — %d of %d scenes available" % [available, planned]
	elif status == "unvalidated": headline = "Unvalidated — %d of %d scenes approved" % [approved, planned]
	if result.get("imported_debug", false): headline = "Imported diagnostic — %d of %d scenes available; not approved" % [available, planned]
	elif status=="approved" and diagnostics.get("validation",{}).get("layers") is Dictionary:
		var layers: Dictionary=diagnostics.validation.layers
		if layers.get("rendered_visual",{}).get("status")!="passed":headline="Generation reviewed — rendered visual review unavailable"
		elif layers.get("narration_playback",{}).get("status")=="pending":headline="Scene checks passed — narration pending"
	return {"status": status, "text": headline, "planned": planned, "available": available, "approved": approved, "ledger": ledger, "coverage": coverage}

static func summary(report: Dictionary) -> String:
	var result: Dictionary = report.get("generation", {})
	var info := completion(result)
	var diagnostic: Dictionary = result.get("diagnostics", {})
	var lines: Array[String] = ["LABVOLT ANIMATION WORLD", str(info.text), "Title: " + str(result.get("title", diagnostic.get("title", "Animation"))), "Playback: " + str(report.get("status", "unknown")), "", "Request", str(report.get("input_text", "")), "", "Build: " + JSON.stringify(report.get("build", {})), "Settings: " + JSON.stringify(report.get("settings", {}))]
	if diagnostic.get("animation_length") is Dictionary:
		var length: Dictionary=diagnostic.animation_length
		lines.append("Animation length: %s | Narration: %d words%s"%[str(length.get("label",length.get("mode","unknown"))),int(diagnostic.get("narration_words",0))," | Exact submitted script preserved" if length.get("exact_script",false) else " | Approximate authoring target"])
	if diagnostic.has("scene_consolidation"):
		var consolidation: Dictionary=diagnostic.scene_consolidation
		lines.append("Scene planning: %d planned → %d composed%s"%[int(consolidation.get("planned",info.planned)),int(consolidation.get("composed",info.planned))," | "+str(consolidation.reason) if consolidation.has("reason") else " | All narration and required relationships preserved"])
	lines.append("Planned scenes: %d | Available: %d | Approved: %d | Rejected: %d | Unattempted: %d | Blocked: %d" % [info.planned, info.available, info.approved, int(info.coverage.get("rejected", 0)), int(info.coverage.get("unattempted", 0)), int(info.coverage.get("blocked", 0))])
	var requests: Array = diagnostic.get("requests", [])
	var known_cost := 0.
	var unpriced := 0
	var request_ms := 0
	for request in requests:
		if not request is Dictionary: continue
		var cost := float(request.get("cost_estimate_usd", -1.))
		if cost >= 0.: known_cost += cost
		else: unpriced += 1
		request_ms += int(request.get("elapsed_ms", 0))
	lines.append("Requests: %d | Provider time: %.1f s | Known estimated cost: $%.6f USD%s" % [requests.size(), float(request_ms) / 1000., known_cost, " (%d unpriced)" % unpriced if unpriced > 0 else ""])
	lines.append("Generation elapsed: " + str(diagnostic.get("elapsed_ms", result.get("elapsed_ms", "not recorded"))) + " ms")
	if diagnostic.get("semantic_compilation") is Dictionary:
		var semantic: Dictionary=diagnostic.semantic_compilation
		lines.append("Semantic compiler: version %s | %s source bytes → %s expanded bytes | %.2f ms local compile%s"%[str(semantic.get("compiler_version","?")),str(semantic.get("source_bytes","?")),str(semantic.get("expanded_bytes","?")),float(semantic.get("compile_ms",0.))," (cached)" if semantic.get("cache_hit",false) else ""])
		lines.append("Visual-ready time: "+str(diagnostic.get("visual_ready_ms","unavailable"))+" ms; independent review and speech readiness are separate.")
	if diagnostic.has("recovery_folder"):lines.append("Local recovery: "+str(diagnostic.recovery_folder))
	var validation: Dictionary=report.get("validation",diagnostic.get("validation",{}))
	if validation.get("layers") is Dictionary:
		lines.append("\nValidation layers")
		for key in validation.layers:
			var layer: Dictionary=validation.layers[key]
			lines.append(str(key).replace("_"," ")+": "+str(layer.get("status","unavailable")))
			if not str(layer.get("limitations","")).is_empty():lines.append("  "+str(layer.limitations))
	if diagnostic.has("failure_stage"):
		var code:=str(diagnostic.get("failure_code",""))
		lines.append("Failure stage: " + str(diagnostic.failure_stage) + " (" + ("unknown" if code.is_empty() else code) + ")")
	for attempt in diagnostic.get("explanation_attempts",[]):
		if not attempt is Dictionary:continue
		lines.append("Explanation validation #%s: %s %s — %s" % [str(attempt.get("attempt","?")),str(attempt.get("status","unknown")),str(attempt.get("code","")),str(attempt.get("error",""))])
	if diagnostic.has("explanation_plan_recovery"):lines.append("Storyboard recovery: retained exact narration; discarded invalid plan. " + str(diagnostic.explanation_plan_recovery))
	if diagnostic.has("storyboard_fallback"):lines.append("Storyboard fallback: " + str(diagnostic.storyboard_fallback))
	lines.append("\nRequest details")
	for request in requests:
		if not request is Dictionary:continue
		var timing: Dictionary=request.get("timing", {})
		var received:=int(timing.get("response_bytes",-1))
		var limit:=int(timing.get("response_limit_bytes",-1))
		var sizes: String="%s / %s bytes" % [str(received) if received>=0 else "unknown",str(limit) if limit>=0 else "unknown"]
		if timing.has("response_declared_bytes"):sizes+=" (declared %s bytes)" % str(timing.response_declared_bytes)
		lines.append("#%s %s — %s · %s · %s · text %s/%s chars · output budget %s tokens · %s ms" % [str(request.get("index","?")),str(request.get("purpose","unknown")),str(request.get("code","")) if not str(request.get("code","")).is_empty() else str(request.get("status","unknown")),str(timing.get("transport_mode","unknown transport")),sizes,str(timing.get("response_text_chars","unknown")),str(timing.get("text_limit_chars","unknown")),str(timing.get("output_token_limit",request.get("output_limit","unknown"))),str(request.get("elapsed_ms","unknown"))])
		if request.has("reasoning_model"):
			var requested:=str(request.get("requested_reasoning_effort",""))
			var observed:=str(request.get("observed_reasoning_effort",""))
			var usage: Dictionary=request.get("usage",{})
			lines.append("  Model: %s · reasoning: %s%s · reasoning tokens: %s / %s output tokens"%[str(request.reasoning_model),requested if not requested.is_empty() else "provider default",(" (observed "+observed+")") if not observed.is_empty() and observed!=requested else "",str(usage.get("reasoning","unknown")),str(usage.get("output","unknown"))])
		var recovery: Dictionary=request.get("reasoning_recovery",{})
		if not recovery.is_empty():
			if recovery.get("status")=="lower_effort_retry":lines.append("  Recovery: %s → %s reasoning effort."%[str(recovery.get("from","default")),str(recovery.get("to",""))])
			elif recovery.get("status")=="exhausted":lines.append("  Recovery: bounded reasoning retries exhausted.")
	lines.append("\nScenes")
	if info.ledger.is_empty() and info.planned==0:lines.append("No scenes were planned.")
	for scene in info.ledger:
		if not scene is Dictionary: continue
		lines.append("%s — %s: %s" % [str(scene.get("id", "scene")), str(scene.get("status", "unknown")), str(scene.get("goal", scene.get("objective", "")))])
		for error in scene.get("errors", []): lines.append("  " + str(error))
	for objective in info.coverage.get("missing_objectives", []): lines.append("Missing objective: " + str(objective))
	lines.append("\nErrors and review findings")
	for error in result.get("errors", []): lines.append(str(error))
	if result.get("errors", []).is_empty(): lines.append(str(result.get("error", "None recorded.")))
	lines.append("\nRepairs")
	var repairs: Array = diagnostic.get("repair_history", diagnostic.get("local_repairs", []))
	if repairs.is_empty(): lines.append("No repairs applied. See per-attempt validation for rejected repair attempts.")
	for repair in repairs:
		if repair is Dictionary:
			lines.append("%s · request %s · %s · %s" % [str(repair.get("scene_id", "scene")), str(repair.get("request_index", "local")), str(repair.get("kind", repair.get("stage", "repair"))), str(repair.get("summary", repair.get("reason", repair.get("description", repair.get("changes", "Exact operations are in generation/repair_history.json.")))))])
		else: lines.append(str(repair))
	var playback: Dictionary = report.get("playback", {})
	lines.append("\nSpeech: %d caption-only parts. Timing: %s." % [int(playback.get("caption_parts", 0)), str(playback.get("timing_source", "measured where prepared; otherwise representative"))])
	for outcome in playback.get("outcomes", []):
		if outcome is Dictionary and outcome.get("event") in ["caption_fallback", "speech_unavailable", "playback_failed"]: lines.append(JSON.stringify(outcome))
	var narration:=str(result.get("narration",diagnostic.get("narration","")))
	if narration.is_empty():
		narration="Not generated." if str(report.get("mode",diagnostic.get("mode","")))== "topic" else str(report.get("input_text",""))
	lines.append("\nFull narration\n" + narration)
	lines.append("\nDiagnostic replay is not classroom credit or independent scientific approval. Sampled motion measurements are evidence, not mathematical proof.")
	return "\n".join(lines)

## Compile-source-equivalent: retain authored beat semantics and replace each
## scene with the normalized scene actually installed in the production player.
static func scene_source(item: Dictionary) -> Dictionary:
	var document: Dictionary = item.get("slide_document", item.get("prepared_slide", {}))
	var source: Dictionary = document.get("source_spec", item.get("slide", {})).duplicate(true)
	if source.is_empty(): return {}
	source.prepared_direct = true
	for element in source.get("elements", []):
		if not element is Dictionary or element.get("kind") != "animation": continue
		for rendered in document.get("elements", []):
			if rendered is Dictionary and rendered.get("id") == element.get("id") and rendered.get("scene") is Dictionary:
				element.scene = rendered.scene.duplicate(true)
				break
	return source

static func _json_file(files: Dictionary, path: String, data: Variant) -> void:
	files[path] = JSON.stringify(data, "\t", true, true).to_utf8_buffer()

static func _digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()

## Large repeated provider strings and candidate dictionaries are stored once.
## References are stable content hashes, with a visible payload map in the ZIP.
static func _deduplicate(value: Variant, files: Dictionary, path := "$") -> Variant:
	if value is Dictionary:
		var output: Dictionary = {}
		for key in value:
			var child: Variant = value[key]
			var label := str(key)
			if (child is String and str(child).length() > 1200) or (child is Dictionary and label in ["draft", "rejected_draft", "candidate", "raw_response", "original_response"]):
				var bytes := (str(child) if child is String else JSON.stringify(child)).to_utf8_buffer()
				var file := "generation/payloads/" + _digest(bytes) + (".txt" if child is String else ".json")
				files[file] = bytes
				output[key] = {"payload_ref": file, "bytes": bytes.size(), "source_path": path + "." + label}
			else: output[key] = _deduplicate(child, files, path + "." + label)
		return output
	if value is Array:
		var output: Array = []
		for index in value.size(): output.append(_deduplicate(value[index], files, "%s[%d]" % [path, index]))
		return output
	return value

static func _guarded(guard: Callable) -> bool:
	return not guard.is_valid() or bool(guard.call())

static func export_package(host: Node, report: Dictionary, items: Array, timeline: Dictionary, review_images: Array, folder: String, guard: Callable, progress: Callable = Callable()) -> Dictionary:
	if not is_instance_valid(host) or not host.is_inside_tree(): return {"ok": false, "error": "The animation window is closed."}
	var omissions: Array = []
	var clean_report: Dictionary = sanitize(report, omissions)
	var result: Dictionary = clean_report.get("generation", {})
	var info := completion(result)
	var files: Dictionary = {}
	var scenes: Array = []
	var final_items: Array = items.duplicate(true)
	if final_items.is_empty(): final_items = result.get("preview_items", []) if result.get("playable_preview", false) else result.get("minisegments", [])
	if final_items.size() > MAX_SCENES: return {"ok": false, "error": "The scene count exceeds the diagnostic package limit."}
	var sources_size := 0
	for index in final_items.size():
		var item: Dictionary = final_items[index]
		var source := scene_source(item)
		if source.is_empty(): return {"ok": false, "error": "A played scene has no reproducible source. Its original report was retained."}
		var source_omissions: Array = []
		var clean_source: Dictionary = sanitize(source, source_omissions, {}, "animation.scene_%d" % (index + 1))
		omissions.append_array(source_omissions)
		sources_size += JSON.stringify(clean_source).to_utf8_buffer().size()
		if sources_size > MAX_SOURCE_BYTES: return {"ok": false, "error": "Exact scene data exceeds the diagnostic source budget."}
		var scene_id := str(item.get("scene_id", item.get("id", "scene_%d" % (index + 1))))
		var status := str(item.get("validation_status", ""))
		if status.is_empty(): status = "approved" if info.status == "approved" else "unvalidated"
		for entry in info.ledger:
			if status != "diagnostic_only" and entry is Dictionary and str(entry.get("id", "")) == scene_id: status = str(entry.get("status", status)); break
		var rendered_document: Dictionary = item.get("slide_document", item.get("prepared_slide", {})).duplicate(false)
		rendered_document.erase("source_spec")
		rendered_document.erase("accepted")
		scenes.append({"id": scene_id, "index": index, "status": status, "source": clean_source, "narration": sanitize(item.get("narration", ""), omissions), "rendered_document": sanitize(rendered_document, omissions), "source_redacted": not source_omissions.is_empty()})
	var animation := {"schema_version": VERSION, "selected": "actual_playback" if not items.is_empty() else "selected_preview_candidate", "scenes": scenes, "approval_at_export": info.status, "classroom_credit": false}
	_json_file(files, "animation.json", animation)
	_json_file(files, "timeline.json", sanitize(timeline, omissions))
	files["summary.txt"] = summary(clean_report).to_utf8_buffer()
	var diagnostic: Dictionary = result.get("diagnostics", {})
	var compact_diagnostic: Dictionary = _deduplicate(diagnostic, files)
	_json_file(files, "generation/requests.json", compact_diagnostic.get("requests", []))
	if compact_diagnostic.has("semantic_source"):_json_file(files,"generation/semantic_source.json",compact_diagnostic.semantic_source)
	if compact_diagnostic.has("semantic_compilation"):_json_file(files,"generation/semantic_compilation.json",compact_diagnostic.semantic_compilation)
	_json_file(files, "generation/storyboard.json", {"scene_ledger": info.ledger, "coverage": info.coverage, "storyboard": compact_diagnostic.get("storyboard", {})})
	_json_file(files, "generation/validation.json", compact_diagnostic.get("validation_history", compact_diagnostic.get("audits", [])))
	_json_file(files, "generation/validation_layers.json", clean_report.get("validation",diagnostic.get("validation",{})))
	_json_file(files, "generation/numerical_evidence.json", diagnostic.get("storyboard_audits",[]).map(func(audit):return {"scene_id":audit.get("scene_id",""),"source_sha256":audit.get("source_sha256",""),"request_index":audit.get("request_index",0),"evidence":audit.get("numerical_evidence",{})}))
	_json_file(files, "generation/layout_and_choreography.json", diagnostic.get("storyboard_audits",[]).map(func(audit):return {"scene_id":audit.get("scene_id",""),"source_sha256":audit.get("source_sha256",""),"layout":audit.get("layout",{}),"progression":audit.get("progression",{})}))
	_json_file(files, "generation/repair_history.json", compact_diagnostic.get("repair_history", []))
	_json_file(files, "generation/candidate_scenes.json", compact_diagnostic.get("candidate_scenes", compact_diagnostic.get("candidate_drafts", [])))
	result.diagnostics = {"path": "generation/diagnostics.json"}
	_json_file(files, "generation/diagnostics.json", compact_diagnostic)
	# Exact played scenes are already in animation.json, once.
	result.erase("minisegments")
	result.erase("preview_items")
	clean_report.generation = result
	clean_report.events = _deduplicate(clean_report.get("events", []), files)
	_json_file(files, "report.json", clean_report)
	var frames: Array = []
	var analysis: Array = []
	var capture_status: Array = []
	var scene_start := 0.
	for index in scenes.size():
		if not _guarded(guard): return {"ok": false, "cancelled": true, "error": "Debug export canceled."}
		var scene: Dictionary = scenes[index]
		if progress.is_valid(): progress.call("Capturing scene %d of %d" % [index + 1, scenes.size()], float(index) / maxf(1., scenes.size()))
		var options := _capture_options(timeline, index, scene_start)
		var remaining_frames := MAX_FRAMES - frames.size()
		if remaining_frames <= 0:
			capture_status.append({"scene_id": scene.id, "status": "frame_budget_exhausted", "timing_source": options.timing_source})
			omissions.append({"scene_id": scene.id, "reason": "frame_budget_exhausted", "source_preserved": true})
			scene_start += float(options.get("scene_duration", 0.))
			continue
		# Reserve evidence for every remaining scene, even on sixteen-scene runs.
		options.max_frames = mini(48, maxi(1, floori(float(remaining_frames) / (scenes.size() - index))))
		options.include_frames = true
		options.frame_size = Vector2i(1600, 700)
		options.scene_id = scene.id
		options.document = Slide.compile(scene.source, index)
		var captured: Dictionary = await Review.capture(host, scene.source, guard, options)
		capture_status.append({"scene_id": scene.id, "status": captured.get("status", "unknown"), "timing_source": options.timing_source})
		for omitted in captured.get("omissions", []):
			omissions.append({"scene_id": scene.id, "reason": "visual_capture", "details": omitted})
		if not _guarded(guard): return {"ok": false, "cancelled": true, "error": "Debug export canceled."}
		for frame in captured.get("frames", []):
			if frames.size() >= MAX_FRAMES:
				omissions.append({"scene_id": scene.id, "reason": "frame_budget_exhausted", "source_preserved": true})
				break
			var bytes: PackedByteArray = frame.get("jpeg", PackedByteArray())
			if bytes.is_empty(): continue
			var path := "visuals/frames/scene_%02d_frame_%04d.jpg" % [index + 1, frames.size() + 1]
			files[path] = bytes
			var metadata: Dictionary = frame.get("metadata", frame).duplicate(false)
			metadata.erase("jpeg")
			metadata.file = path
			metadata.scene_id = scene.id
			metadata.validation_status = scene.status
			metadata.capture_source = "isolated_production_renderer"
			frames.append(sanitize(metadata, omissions))
		var sheets: Array = captured.get("contact_sheets", [])
		if sheets.is_empty() and captured.get("jpeg") is PackedByteArray: sheets.append({"jpeg": captured.jpeg})
		for sheet_index in sheets.size():
			var bytes: PackedByteArray = sheets[sheet_index].get("jpeg", PackedByteArray())
			if not bytes.is_empty(): files["visuals/contact_sheets/scene_%02d_sheet_%02d.jpg" % [index + 1, sheet_index + 1]] = bytes
		analysis.append({"scene_id": scene.id, "status": captured.get("status"), "motion": captured.get("motion_analysis", {}), "samples": captured.get("samples", []), "frame_selection": captured.get("frame_selection", {}), "timeline": captured.get("timeline", {})})
		var duration := float(options.get("scene_duration", 0.))
		if duration <= 0.: duration = float(captured.get("frame_selection", {}).get("neutral_duration", 0.))
		scene_start += duration
		await host.get_tree().process_frame
	for index in review_images.size():
		var evidence: Dictionary = review_images[index]
		var bytes: PackedByteArray = evidence.get("jpeg", PackedByteArray())
		if bytes.is_empty() or bytes.size() > 1048576:
			omissions.append({"path": "visuals/review_frames/review_%03d.jpg" % (index + 1), "reason": "review_image_unavailable" if bytes.is_empty() else "review_image_byte_budget", "bytes": bytes.size()})
			continue
		var path := "visuals/review_frames/review_%03d.jpg" % (index + 1)
		files[path] = bytes
		_json_file(files, path.trim_suffix(".jpg") + ".json", sanitize({"request_index": evidence.get("request_index", 0), "samples": evidence.get("samples", [])}, omissions))
	_json_file(files, "visuals/frames.json", frames)
	_json_file(files, "visual_analysis.json", {"sampling": "bounded event-aware production-renderer evidence; not a proof", "scenes": analysis, "capture_status": capture_status})
	files["preview/playback.html"] = viewer_html(frames, "../", "Captured production frames. This viewer displays recorded frames; import the ZIP in Animation World for native replay.").to_utf8_buffer()
	var manifest := {"format": FORMAT, "schema_version": VERSION, "created_at": Time.get_datetime_string_from_system(true), "build": clean_report.get("build", {}), "status": info.status, "scenes": scenes.size(), "frames": frames.size(), "captures": capture_status, "audio_included": false, "video": "not_encoded; chronological frames and native declarative replay included", "omissions": omissions, "files": []}
	for path in files:
		var bytes: PackedByteArray = files[path]
		manifest.files.append({"path": path, "bytes": bytes.size(), "sha256": _digest(bytes)})
	_json_file(files, "manifest.json", manifest)
	if progress.is_valid(): progress.call("Writing full debug package", .95)
	return await _write_package(host, files, folder, guard, manifest)

static func _capture_options(timeline: Dictionary, index: int, scene_start: float) -> Dictionary:
	var parts: Array = timeline.get("segments", [])
	if index < parts.size() and parts[index] is Dictionary:
		var part: Dictionary = parts[index]
		return {"beat_durations": part.get("beat_durations", []), "part_durations": part.get("part_durations", []), "part_beats": part.get("part_beats", []), "part_pauses_ms": part.get("part_pauses_ms", []), "timing_source": part.get("timing_source", "representative_estimate"), "presentation_start": scene_start, "playback_rate": timeline.get("playback_rate", 1.), "scene_duration": part.get("duration", 0.)}
	return {"beat_durations": [], "timing_source": "representative_estimate", "presentation_start": scene_start, "playback_rate": timeline.get("playback_rate", 1.), "scene_duration": 0.}

static func _write_package(host: Node, files: Dictionary, folder: String, guard: Callable, manifest: Dictionary) -> Dictionary:
	if files.size() > MAX_FILES: return {"ok": false, "error": "Diagnostic ZIP has too many files; no incomplete package was published."}
	var total := 0
	for bytes: PackedByteArray in files.values():
		if bytes.size() > MAX_ENTRY_BYTES: return {"ok": false, "error": "A diagnostic file exceeds 16 MiB; no evidence was silently truncated."}
		total += bytes.size()
	if total > MAX_PACKAGE_BYTES: return {"ok": false, "error": "Diagnostic data exceeds 128 MiB. Exact evidence is still available in the current session."}
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error != OK: return {"ok": false, "error": error_string(error)}
	var name := "Animation_World_Debug_%s_%d.zip" % [Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_"), Time.get_ticks_usec()]
	var path := folder.path_join(name)
	var temporary := path + ".partial"
	var packer := ZIPPacker.new()
	error = packer.open(temporary)
	if error != OK: return {"ok": false, "error": error_string(error)}
	for file_path in files:
		if not _guarded(guard): error = ERR_SKIP; break
		error = packer.start_file(file_path)
		if error != OK: break
		await host.get_tree().process_frame
		if not _guarded(guard):
			packer.close_file()
			error = ERR_SKIP
			break
		error = packer.write_file(files[file_path])
		var closed := packer.close_file()
		if error == OK: error = closed
		if error != OK: break
	var closed := packer.close()
	if error == OK: error = closed
	if error == OK and not _guarded(guard): error = ERR_SKIP
	if error == OK: error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return {"ok": false, "cancelled": error == ERR_SKIP, "error": "Debug export canceled." if error == ERR_SKIP else error_string(error)}
	return {"ok": true, "path": path, "folder": folder, "manifest": manifest, "frames": manifest.frames, "bytes_before_compression": total}

static func import_package(path: String) -> Dictionary:
	if not ClassDB.class_exists("CSharpScript"): return {"ok": false, "error": "Safe ZIP import requires the bundled Godot .NET runtime."}
	var archive_script: Script = load("res://scripts/campus/academics/AnimationDebugArchive.cs")
	if archive_script == null or not archive_script.can_instantiate(): return {"ok": false, "error": "The safe diagnostic ZIP reader is unavailable. Rebuild the .NET project."}
	var reader: RefCounted = archive_script.new()
	var archive: Dictionary = reader.call("ReadPackage", path)
	if not archive.get("ok", false): return archive
	var files: Dictionary = archive.files
	var manifest: Variant = JSON.parse_string(str(files.get("manifest.json", "")))
	if not manifest is Dictionary or manifest.get("format") != FORMAT or not _supported_version(manifest.get("schema_version")):
		return {"ok": false, "error": "Unsupported animation debug package format or version."}
	var entries: Variant = manifest.get("files")
	if not entries is Array or entries.size() > MAX_FILES: return {"ok": false, "error": "Invalid package manifest file list."}
	var listed: Dictionary = {}
	for entry in entries:
		if not entry is Dictionary or not entry.get("path") is String or not _bounded_number(entry.get("bytes"), 0., MAX_ENTRY_BYTES, true) or not entry.get("sha256") is String:
			return {"ok": false, "error": "Invalid package manifest entry."}
		var name: String = entry.path
		var actual: Dictionary = archive.inventory.get(name, {})
		if listed.has(name) or actual.is_empty() or int(actual.get("bytes", -1)) != int(entry.bytes) or str(actual.get("sha256", "")) != entry.sha256:
			return {"ok": false, "error": "Package file failed its size/hash check: " + name}
		listed[name] = true
	for name in archive.inventory:
		if name != "manifest.json" and not listed.has(name): return {"ok": false, "error": "The ZIP contains an unlisted file."}
	# Never run the lossy export sanitizer before admission. Validate the full
	# logical tree, including referenced payload expansion, before retaining it.
	var metadata: Dictionary = {}
	var omissions: Array = []
	var metadata_nodes := 0
	var metadata_bytes := 0
	var containers := {"manifest.json": {}, "animation.json": {}, "timeline.json": {}, "report.json": {}, "generation/diagnostics.json": {}, "generation/candidate_scenes.json": [], "visual_analysis.json": {}, "visuals/frames.json": []}
	var review_paths: Array[String] = []
	for name: String in archive.images:
		if not name.begins_with("visuals/review_frames/") or not name.ends_with(".jpg"): continue
		var companion := name.trim_suffix(".jpg") + ".json"
		if not files.has(companion): return {"ok": false, "error": "Review image is missing its metadata: " + name}
		if (archive.images[name].bytes as PackedByteArray).size() > 1048576: return {"ok": false, "error": "Review image exceeds the re-exportable 1 MiB evidence limit."}
		review_paths.append(name)
		containers[companion] = {}
	for name: String in files:
		if name.begins_with("visuals/review_frames/") and name.ends_with(".json") and not archive.images.has(name.trim_suffix(".json") + ".jpg"):
			return {"ok": false, "error": "Review metadata is missing its image: " + name}
	review_paths.sort()
	for name in containers:
		var checked := _import_metadata(files, name, containers[name], {"node_limit": mini(MAX_JSON_NODES, MAX_JSON_NODES * 4 - metadata_nodes), "byte_limit": MAX_PACKAGE_BYTES - metadata_bytes})
		if not checked.get("ok", false): return checked
		metadata_nodes += int(checked.get("nodes", 0))
		metadata_bytes += int(checked.get("expanded_bytes", 0))
		metadata[name] = checked.value
	# Admit every metadata tree before producing privacy-filtered copies.
	# Splitting repeated references across files must not multiply the budget.
	for name in metadata: metadata[name] = sanitize(metadata[name], omissions, {}, name)
	var review_images: Array = []
	for name in review_paths:
		var record: Dictionary = metadata[name.trim_suffix(".jpg") + ".json"]
		if not _bounded_number(record.get("request_index"), 0., 1000000., true) or not record.get("samples") is Array or not record.samples.all(func(sample): return sample is Dictionary):
			return {"ok": false, "error": "Invalid review-image request or sample metadata: " + name}
		review_images.append({"request_index": int(record.request_index), "samples": record.samples, "jpeg": archive.images[name].bytes})
	var animation: Dictionary = metadata["animation.json"]
	var timeline: Dictionary = metadata["timeline.json"]
	if not _supported_version(animation.get("schema_version")) or not animation.get("scenes") is Array or animation.scenes.size() > MAX_SCENES:
		return {"ok": false, "error": "Malformed or excessive diagnostic animation data."}
	var scene_ids: Dictionary = {}
	for row in animation.scenes:
		if not row is Dictionary or not row.get("source") is Dictionary or not row.get("id") is String or row.id.is_empty() or row.id.length() > 160 or scene_ids.has(row.id):
			return {"ok": false, "error": "Invalid or duplicate imported scene."}
		scene_ids[row.id] = true
	var timing_error := _import_timing_error(timeline, animation.scenes)
	if not timing_error.is_empty(): return {"ok": false, "code": "invalid_timeline", "error": timing_error}
	var frames: Array = metadata["visuals/frames.json"]
	var frame_error := _import_frames_error(frames, archive.images, scene_ids)
	if not frame_error.is_empty(): return {"ok": false, "code": "invalid_frame_metadata", "error": frame_error}
	var visual_analysis: Dictionary = metadata["visual_analysis.json"]
	if visual_analysis.has("scenes"):
		if not visual_analysis.scenes is Array or visual_analysis.scenes.size() > MAX_SCENES: return {"ok": false, "error": "Invalid visual analysis scene list."}
		for row in visual_analysis.scenes:
			if not row is Dictionary or not row.get("scene_id") is String or not scene_ids.has(row.scene_id): return {"ok": false, "error": "Visual analysis references an unknown scene."}
	var diagnostic: Dictionary = metadata["generation/diagnostics.json"]
	if diagnostic.has("scene_ledger") and (not diagnostic.scene_ledger is Array or diagnostic.scene_ledger.size() > MAX_SCENES): return {"ok": false, "error": "Invalid imported scene ledger."}
	var ledger_ids: Dictionary = {}
	for row in diagnostic.get("scene_ledger", []):
		if not row is Dictionary or not row.get("id") is String or row.id.is_empty() or ledger_ids.has(row.id): return {"ok": false, "error": "Invalid or duplicate imported ledger scene."}
		ledger_ids[row.id] = true
	if diagnostic.has("coverage") and not diagnostic.coverage is Dictionary: return {"ok": false, "error": "Invalid imported coverage metadata."}
	var coverage: Dictionary = diagnostic.get("coverage", {})
	for field in ["planned", "available", "approved"]:
		if coverage.has(field) and not _bounded_number(coverage[field], 0., MAX_SCENES, true): return {"ok": false, "error": "Invalid imported coverage count: " + field}
	if coverage.has("missing_objectives") and (not coverage.missing_objectives is Array or not coverage.missing_objectives.all(func(value): return value is String)): return {"ok": false, "error": "Invalid imported missing-objective list."}
	for field in ["requests", "validation_history", "repair_history", "candidate_scenes", "candidate_drafts"]:
		if diagnostic.has(field) and not diagnostic[field] is Array: return {"ok": false, "error": "Invalid imported diagnostic array: " + field}
	var items: Array = []
	var errors: Array = []
	var total_source := 0
	for index in animation.scenes.size():
		var row: Dictionary = animation.scenes[index]
		total_source += JSON.stringify(row.source).to_utf8_buffer().size()
		if total_source > MAX_SOURCE_BYTES: return {"ok": false, "error": "Imported scenes exceed their total complexity budget."}
		var document := Slide.compile(row.source, index)
		if not document.get("ok", false):
			errors.append({"scene_id": row.id, "errors": document.get("errors", ["Scene cannot compile safely."])})
			continue
		var narration := str(row.get("narration", ""))
		if narration != str(document.get("narration", "")) or narration.is_empty(): return {"ok": false, "error": "Imported narration does not match the compiled scene."}
		var segment: Dictionary = timeline.get("segments", [])[index] if index < timeline.get("segments", []).size() else {}
		if not segment.get("part_durations", []).is_empty() and segment.part_durations.size() != document.presentation_parts.size():
			return {"ok": false, "error": "Imported timing does not match the compiled narration parts."}
		if segment.has("part_beats") and not _same_numeric_array(segment.part_beats, document.part_beats):
			return {"ok": false, "error": "Imported timing disagrees with the compiled narration beat mapping."}
		document.imported_debug = true
		document.educational_validation = {"ok": false, "kind": "untrusted_diagnostic_import", "classroom_credit": false}
		items.append({"scene_id": row.id, "source_index": index, "narration": narration, "slide_document": document, "imported_debug": true})
	return {"ok": true, "imported_debug": true, "classroom_credit": false, "manifest": metadata["manifest.json"], "animation": animation, "timeline": timeline, "items": items, "errors": errors,
		"report": metadata["report.json"], "diagnostics": diagnostic, "candidate_scenes": metadata["generation/candidate_scenes.json"], "files": files, "images": archive.images,
		"visual_analysis": visual_analysis, "frames": frames, "review_images": review_images, "import_omissions": omissions, "path": path}

static func _supported_version(value: Variant) -> bool:
	return (value is int or value is float) and float(value) == float(VERSION)

static func _bounded_number(value: Variant, minimum: float, maximum: float, integer := false) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= minimum and float(value) <= maximum and (not integer or float(value) == floorf(float(value)))

static func _same_numeric_array(first: Array, second: Array) -> bool:
	# Godot's JSON parser returns float values, whereas compiled beat indices
	# are integers. Container equality would reject an exact valid round-trip.
	if first.size() != second.size(): return false
	for index in first.size():
		if not (first[index] is float or first[index] is int) or not (second[index] is float or second[index] is int) or float(first[index]) != float(second[index]): return false
	return true

static func _import_metadata(files: Dictionary, name: String, empty: Variant, limits: Dictionary = {}) -> Dictionary:
	if not files.has(name): return {"ok": true, "value": empty}
	var parsed := JSON.new()
	if not files[name] is String or parsed.parse(files[name]) != OK: return {"ok": false, "error": "Invalid diagnostic JSON: " + name}
	var checked := _resolve_payloads_checked(parsed.data, files, {}, 0, limits)
	if not checked.get("ok", false):
		checked.error = name + ": " + str(checked.error)
		return checked
	if typeof(checked.value) != typeof(empty): return {"ok": false, "error": "Wrong diagnostic metadata container: " + name}
	return checked

static func _import_timing_error(timeline: Dictionary, scenes: Array) -> String:
	if timeline.has("schema_version") and not _supported_version(timeline.schema_version): return "Unsupported timeline version."
	if timeline.has("playback_rate") and not _bounded_number(timeline.playback_rate, .65, 1.25): return "Timeline playback rate is outside the supported replay range."
	var segments: Variant = timeline.get("segments", [])
	if not segments is Array or segments.size() > MAX_SCENES or (not segments.is_empty() and segments.size() != scenes.size()): return "Timeline segments do not match the scene list."
	var total_parts := 0
	var total_duration := 0.
	for index in segments.size():
		var segment: Variant = segments[index]
		if not segment is Dictionary: return "A timeline segment is not an object."
		if segment.has("scene_id") and segment.scene_id != scenes[index].id: return "Timeline scene order does not match the animation."
		var durations: Variant = segment.get("part_durations", [])
		if not durations is Array or durations.size() > 256: return "Invalid narration duration array."
		total_parts += durations.size()
		if total_parts > 256: return "Imported timing exceeds 256 narration parts."
		for duration in durations:
			if not _bounded_number(duration, .05, 180.): return "A narration duration is outside the safe range."
			total_duration += float(duration)
		for field in ["part_beats", "part_pauses_ms", "beat_durations"]:
			if not segment.has(field): continue
			var values: Variant = segment[field]
			if not values is Array or (field == "beat_durations" and values.size() > 12) or (field != "beat_durations" and values.size() != durations.size()): return "Timeline arrays have inconsistent lengths."
			for value in values:
				if not _bounded_number(value, 0., 11. if field == "part_beats" else 3500. if field == "part_pauses_ms" else 3600., field == "part_beats"): return "Invalid timeline value in " + field + "."
		if segment.has("duration") and not _bounded_number(segment.duration, 0., 4500.): return "Invalid scene duration."
	if total_duration > 3600.: return "Imported playback exceeds one hour of narration."
	var parts: Variant = timeline.get("parts", [])
	if not parts is Array or parts.size() > 256: return "Invalid chronological timeline parts."
	for part in parts:
		if not part is Dictionary or not _bounded_number(part.get("segment"), 0., maxi(0, scenes.size() - 1), true) or not _bounded_number(part.get("part"), 0., 255., true): return "Invalid chronological timeline index."
		for field in ["start", "duration", "hold"]:
			if not _bounded_number(part.get(field), .05 if field == "duration" else 0., 180. if field == "duration" else 3.5 if field == "hold" else 4500.): return "Invalid chronological timeline duration."
	return ""

static func _import_frames_error(frames: Array, images: Dictionary, scene_ids: Dictionary) -> String:
	if frames.size() > MAX_FRAMES: return "Frame metadata exceeds the 384-frame limit."
	var used: Dictionary = {}
	for frame in frames:
		if not frame is Dictionary or not frame.get("file") is String or not images.has(frame.file) or used.has(frame.file): return "A frame references a missing or duplicate captured image."
		used[frame.file] = true
		if not frame.get("scene_id") is String or not scene_ids.has(frame.scene_id): return "A frame references an unknown scene."
		if not _bounded_number(frame.get("presentation_seconds"), 0., 86400.): return "Invalid captured-frame timestamp."
		var size: Variant = frame.get("capture_resolution")
		if not size is Array or size.size() != 2 or not _bounded_number(size[0], 1., 4096., true) or not _bounded_number(size[1], 1., 8192., true): return "Invalid captured-frame resolution."
		if int(size[0]) != int(images[frame.file].width) or int(size[1]) != int(images[frame.file].height): return "Captured-frame metadata disagrees with the image dimensions."
		for field in ["scene_times", "simulation_times", "parameters", "derived_values", "spatial", "camera_bounds"]:
			if frame.has(field) and not frame[field] is Dictionary: return "Invalid captured-frame data: " + field
	return ""

## Success preserves the original value API. Failure is atomic: callers never
## receive a partly expanded tree that could be mistaken for complete evidence.
static func resolve_payloads(value: Variant, files: Dictionary, seen: Dictionary = {}, depth := 0) -> Variant:
	var checked := _resolve_payloads_checked(value, files, seen, depth)
	return checked.value if checked.get("ok", false) else checked

static func _resolve_payloads_checked(value: Variant, files: Dictionary, seen: Dictionary = {}, depth := 0, limits: Dictionary = {}) -> Dictionary:
	var state := {"nodes": 0, "bytes": 0, "decoded": {}, "file_bytes": {}, "error": {}, "node_limit": mini(MAX_JSON_NODES, int(limits.get("node_limit", MAX_JSON_NODES))), "byte_limit": mini(MAX_PACKAGE_BYTES, int(limits.get("byte_limit", MAX_PACKAGE_BYTES)))}
	var resolved: Variant = _resolve_payload_node(value, files, seen.duplicate(), depth, state, "$")
	if not state.error.is_empty(): return state.error
	return {"ok": true, "value": resolved, "nodes": state.nodes, "expanded_bytes": state.bytes}

static func _payload_error(state: Dictionary, code: String, message: String, path: String) -> void:
	if state.error.is_empty(): state.error = {"ok": false, "code": code, "error": message, "path": path}

static func _payload_bytes(state: Dictionary, text: String, path: String) -> bool:
	# Check the lower bound before allocating a UTF-8 buffer. Repeated large
	# strings consume the logical expansion budget even when Godot shares them.
	if int(state.bytes) + text.length() > int(state.byte_limit):
		_payload_error(state, "payload_byte_limit", "Expanded diagnostic payload exceeds its remaining byte budget (%d bytes)." % int(state.byte_limit), path)
		return false
	state.bytes = int(state.bytes) + text.to_utf8_buffer().size()
	if int(state.bytes) > int(state.byte_limit):
		_payload_error(state, "payload_byte_limit", "Expanded diagnostic payload exceeds its remaining byte budget (%d bytes)." % int(state.byte_limit), path)
		return false
	return true

static func _resolve_payload_node(value: Variant, files: Dictionary, active: Dictionary, depth: int, state: Dictionary, path: String) -> Variant:
	state.nodes = int(state.nodes) + 1
	if depth > 48:
		_payload_error(state, "payload_depth_limit", "Diagnostic payload exceeds 48 nested levels.", path)
		return null
	if int(state.nodes) > int(state.node_limit):
		_payload_error(state, "payload_node_limit", "Expanded diagnostic payload exceeds its remaining value count (%d)." % int(state.node_limit), path)
		return null
	if value is Dictionary:
		if value.has("payload_ref"):
			var reference: Variant = value.payload_ref
			if not reference is String or not reference.begins_with("generation/payloads/") or not (reference.ends_with(".json") or reference.ends_with(".txt")) or not files.get(reference) is String:
				_payload_error(state, "payload_reference", "Invalid or missing diagnostic payload reference.", path)
				return null
			if active.has(reference):
				_payload_error(state, "payload_cycle", "Cyclic diagnostic payload reference.", path)
				return null
			var content: String = files[reference]
			if not state.file_bytes.has(reference): state.file_bytes[reference] = content.to_utf8_buffer().size()
			if int(state.file_bytes[reference]) > MAX_ENTRY_BYTES or (value.has("bytes") and (not _bounded_number(value.bytes, 0., MAX_ENTRY_BYTES, true) or int(value.bytes) != int(state.file_bytes[reference]))):
				_payload_error(state, "payload_size", "Diagnostic payload size is invalid or disagrees with its reference.", path)
				return null
			if reference.ends_with(".txt"):
				return content if _payload_bytes(state, content, path) else null
			if not state.decoded.has(reference):
				var parsed := JSON.new()
				if parsed.parse(content) != OK:
					_payload_error(state, "payload_json", "Invalid referenced diagnostic JSON.", path)
					return null
				state.decoded[reference] = parsed.data
			active[reference] = true
			var result: Variant = _resolve_payload_node(state.decoded[reference], files, active, depth + 1, state, reference)
			active.erase(reference)
			return result
		if value.size() + int(state.nodes) > int(state.node_limit):
			_payload_error(state, "payload_node_limit", "Expanded diagnostic payload exceeds its remaining value count (%d)." % int(state.node_limit), path)
			return null
		var output: Dictionary = {}
		for key in value:
			if not key is String or not _payload_bytes(state, key, path):
				if state.error.is_empty(): _payload_error(state, "payload_type", "Diagnostic object keys must be strings.", path)
				return null
			var child: Variant = _resolve_payload_node(value[key], files, active, depth + 1, state, path + "." + key)
			if not state.error.is_empty(): return null
			output[key] = child
		return output
	if value is Array:
		if value.size() + int(state.nodes) > int(state.node_limit):
			_payload_error(state, "payload_node_limit", "Expanded diagnostic payload exceeds its remaining value count (%d)." % int(state.node_limit), path)
			return null
		var output: Array = []
		for index in value.size():
			var child: Variant = _resolve_payload_node(value[index], files, active, depth + 1, state, "%s[%d]" % [path, index])
			if not state.error.is_empty(): return null
			output.append(child)
		return output
	if value is String: return value if _payload_bytes(state, value, path) else null
	if value == null or value is bool or value is int: return value
	if value is float and is_finite(value): return value
	_payload_error(state, "payload_type", "Diagnostic payload contains an unsupported or non-finite value.", path)
	return null

static func write_frame_viewer(package: Dictionary, folder: String) -> Dictionary:
	var rows: Variant = package.get("frames", [])
	var images: Dictionary = package.get("images", {})
	if not rows is Array or rows.size() > MAX_FRAMES: return {"ok": false, "error": "Invalid frame metadata."}
	var frames: Array = []
	for row in rows:
		if row is Dictionary and row.get("file") is String and images.has(row.file): frames.append(row)
	if frames.is_empty(): return {"ok": false, "error": "This package has no rendered frames; its capture status is recorded in the manifest."}
	var output := folder.path_join("frames_" + str(Time.get_ticks_usec()))
	var error := DirAccess.make_dir_recursive_absolute(output)
	if error != OK: return {"ok": false, "error": error_string(error)}
	# Do not open HTML from an imported ZIP. Build a fresh inert image viewer,
	# copying only reader-validated images to generated file names.
	for index in frames.size():
		var row: Dictionary = frames[index].duplicate(true)
		var source: Dictionary = images[row.file]
		var bytes: PackedByteArray = source.get("bytes", PackedByteArray())
		var extension := ".png" if str(row.file).ends_with(".png") else ".jpg"
		var name := "frame_%04d" % index + extension
		var file := FileAccess.open(output.path_join(name), FileAccess.WRITE)
		if file == null: return {"ok": false, "error": "Could not write a captured frame."}
		file.store_buffer(bytes)
		file.close()
		row.file = name
		frames[index] = row
	var path := output.path_join("playback.html")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return {"ok": false, "error": "Could not write the captured-frame viewer."}
	file.store_string(viewer_html(frames, "", "Recorded frames with exported timing. Native scene replay is available through Import Debug Animation."))
	file.close()
	return {"ok": true, "path": path, "frames": frames.size()}

static func viewer_html(frames: Array, prefix: String, notice: String) -> String:
	# JSON is embedded as data with '<' escaped; all labels use textContent.
	var data := JSON.stringify(frames).replace("<", "\\u003c").replace("&", "\\u0026")
	var safe_notice := notice.xml_escape()
	return """<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>LabVolt animation evidence</title><style>body{margin:0;background:#0b2030;color:#e2edf4;font:16px system-ui}main{max-width:1280px;margin:auto;padding:24px}img{width:100%%;background:#142c3b;border:1px solid #416678}button,select{font:inherit;padding:9px;margin:5px;background:#193c50;color:inherit;border:1px solid #82c8dc;border-radius:6px}input{width:100%%}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#142c3b;padding:14px}.note{color:#ffc671}#caption{min-height:3em}</style></head><body><main><h1>Animation diagnostic frames</h1><p class="note">%s</p><img id="frame" alt="Captured production animation"><p id="caption"></p><button id="play">Play</button><button id="back">Previous frame</button><button id="next">Next frame</button><select id="scene"></select><input id="seek" type="range" min="0" value="0"><p id="time"></p><pre id="details"></pre></main><script type="application/json" id="data">%s</script><script>'use strict';const frames=JSON.parse(document.getElementById('data').textContent);const el=id=>document.getElementById(id);let index=0,timer=null;const sceneIds=[...new Set(frames.map(f=>f.scene_id))];for(const id of sceneIds){const opt=document.createElement('option');opt.value=id;opt.textContent=id;el('scene').append(opt)}el('seek').max=Math.max(0,frames.length-1);function show(i){index=Math.max(0,Math.min(frames.length-1,i));const f=frames[index];if(!f){el('caption').textContent='No safe rendered frames were available. See manifest.json and original failure evidence.';return}el('frame').src='%s'+f.file;el('caption').textContent=f.narration||f.subtitle||f.metadata?.narration||'';el('time').textContent='Frame '+(index+1)+' / '+frames.length+' • '+f.scene_id+' • '+(f.presentation_seconds??f.metadata?.presentation_seconds??'?')+' s • '+f.validation_status;el('details').textContent=JSON.stringify(f,null,2);el('seek').value=index;el('scene').value=f.scene_id}function stop(){clearTimeout(timer);timer=null;el('play').textContent='Play'}function step(){if(index>=frames.length-1){stop();return}const a=frames[index],b=frames[index+1];const delta=Number(b.presentation_seconds??b.metadata?.presentation_seconds)-Number(a.presentation_seconds??a.metadata?.presentation_seconds);timer=setTimeout(()=>{show(index+1);step()},Math.max(80,Math.min(5000,Number.isFinite(delta)&&delta>0?delta*1000:500)))}el('play').onclick=()=>{if(timer){stop();return}if(index>=frames.length-1)show(0);el('play').textContent='Pause';step()};el('next').onclick=()=>{stop();show(index+1)};el('back').onclick=()=>{stop();show(index-1)};el('seek').oninput=()=>{stop();show(Number(el('seek').value))};el('scene').onchange=()=>{stop();show(frames.findIndex(f=>f.scene_id===el('scene').value))};show(0);</script></body></html>""" % [safe_notice, data, prefix]
