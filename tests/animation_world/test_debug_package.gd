extends SceneTree
## Production export/import, native images when available, no provider calls.
const Diagnostics = preload("res://scripts/campus/academics/animation_world_diagnostics.gd")
const Slide = preload("res://scripts/campus/academics/educational_slide.gd")
const Playback = preload("res://scripts/campus/academics/animation_world_playback.gd")
const Appearance = preload("res://tests/procedural_animation/test_rendering_diagnostics.gd")
const Review = preload("res://scripts/campus/academics/rendered_presentation_review.gd")
var checks := 0
var failures: Array[String] = []
var output := ""

class Spy extends Node:
	var enabled := true
	var tts_enabled := true
	var calls := 0
	func respond_lecture_content(_a, _b, _c, _d, _e) -> Dictionary:
		calls += 1
		return {"ok": false}

func _initialize() -> void: call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if not value: failures.append(message); push_error(message)

func sources() -> Array:
	var planar := Appearance.presentation()
	var hybrid := Appearance.presentation()
	hybrid.title = "Hybrid native replay"
	hybrid.elements[0].scene = {"version": 2, "title": "A rotating assembly and its graph", "duration": 4., "objects": [
		{"id": "point", "type": "circle", "x": 750., "y": 410., "radius": 12., "color": "46dfc1", "bindings": {"x": "700+30*t"}},
		{"id": "frequency", "type": "value", "x": 650., "y": 115., "width": 240., "value": .239, "precision": 3, "unit": "Hz"},
		{"id": "tire", "type": "circle", "x": 820., "y": 430., "radius": 35., "color": "82c8dc"},
		{"id": "wave", "type": "graph", "x": 620., "y": 190., "width": 310., "height": 170., "function": "sin(u+t)", "x_min": 0., "x_max": 6.28, "y_min": -1.5, "y_max": 1.5, "color": "46dfc1"},
		{"id": "motor", "type": "spatial", "x": 20., "y": 100., "width": 560., "height": 380., "spatial": {"camera": {"position": [6, 4, 8], "target": [0, 0, 0], "size": 6}, "nodes": [
			{"id": "housing", "type": "shell", "size": [3.6, 3, 3.6], "inner_radius": .42, "angle_span": 240., "color": "82c8dc"},
			{"id": "rotor", "type": "group", "bindings": {"ry": "60*t"}},
			{"id": "core", "parent": "rotor", "type": "cylinder", "size": [1.8, 3.1, 1.8], "color": "e2edf4"},
			{"id": "bar", "parent": "rotor", "type": "box", "size": [.14, 3., .14], "color": "ffc671", "repeat": {"count": 8, "axis": "y", "radius": 1.0}},
			{"id": "shaft", "parent": "rotor", "type": "cylinder", "size": [.4, 4.5, .4], "color": "b4adff"}
		]}}
	]}
	return [planar, hybrid]

func items_from_sources() -> Array:
	var items: Array = []
	var values := sources()
	for index in values.size():
		var document := Slide.compile(values[index], index)
		check(document.get("ok", false), "Diagnostic fixture compiles through production slide: " + str(document.get("errors", [])))
		if document.get("ok", false): items.append({"scene_id": "scene_%d" % (index + 1), "narration": document.narration, "slide_document": document})
	return items

func sample_player(player: Node) -> Dictionary:
	var results: Dictionary = {}
	for id in player.activity.get("presentation_playbacks", {}):
		var animation: RefCounted = player.activity.presentation_playbacks[id]
		results[id] = animation.diagnostic_sample()
	return Diagnostics.sanitize(results, [])

func equivalent(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int): return absf(float(a) - float(b)) <= maxf(.000001, absf(float(a)) * .000000001)
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return false
		for key in a:
			if not b.has(key) or not equivalent(a[key], b[key]): return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for index in a.size():
			if not equivalent(a[index], b[index]): return false
		return true
	return a == b

func write_untrusted_package(name: String, additions: Dictionary) -> String:
	var files := {"animation.json": '{"schema_version":1,"scenes":[]}', "timeline.json": "{}"}
	files.merge(additions, true)
	var entries: Array = []
	for path in files:
		var bytes: PackedByteArray = files[path] if files[path] is PackedByteArray else str(files[path]).to_utf8_buffer()
		entries.append({"path": path, "bytes": bytes.size(), "sha256": Diagnostics._digest(bytes)})
	files["manifest.json"] = JSON.stringify({"format": Diagnostics.FORMAT, "schema_version": 1, "files": entries})
	var destination := output.path_join("untrusted_" + name + ".zip")
	var writer := ZIPPacker.new()
	if writer.open(destination) != OK: return ""
	for path in files:
		var bytes: PackedByteArray = files[path] if files[path] is PackedByteArray else str(files[path]).to_utf8_buffer()
		writer.start_file(path); writer.write_file(bytes); writer.close_file()
	writer.close()
	return destination

func review_fixture() -> Dictionary:
	var image := Image.create(8, 8, false, Image.FORMAT_RGB8)
	image.fill(Color("46dfc1"))
	return {"request_index": 7, "samples": [{"scene_id": "scene_1", "presentation_seconds": .25, "scene_times": {"animation": .5}, "narration": "Original review evidence."}], "jpeg": image.save_jpg_to_buffer(.9)}

func test_payload_and_metadata_limits() -> void:
	check(Diagnostics._same_numeric_array([0., 1., 1.], [0, 1, 1]) and not Diagnostics._same_numeric_array([0., 1.5], [0, 1]), "JSON numeric beat indices match compiled integers without accepting fractions")
	check(not Diagnostics._import_timing_error({"segments": [{"part_durations": [1.], "part_beats": [.5]}]}, [{"id": "scene_1"}]).is_empty(), "Fractional imported beat indices are rejected before conversion")
	var file := "generation/payloads/value.json"
	var text := "generation/payloads/text.txt"
	var files := {file: '{"curve_points":[[0,1],[2,3]],"note":{"payload_ref":"generation/payloads/text.txt"}}', text: "Original Ω text"}
	var resolved: Variant = Diagnostics.resolve_payloads([{"payload_ref": file}, {"payload_ref": file}], files)
	check(resolved is Array and resolved.size() == 2 and resolved[0] == resolved[1] and resolved[0].note == files[text], "Bounded repeated references preserve exact nested evidence and Unicode")
	var cycle := {file: JSON.stringify({"payload_ref": file})}
	var rejected: Variant = Diagnostics.resolve_payloads({"payload_ref": file}, cycle)
	check(rejected is Dictionary and rejected.get("code") == "payload_cycle", "Payload cycles fail explicitly")
	rejected = Diagnostics.resolve_payloads([{"safe": true}, {"payload_ref": file}], {})
	check(rejected is Dictionary and not rejected.get("ok", true) and not rejected.has("value"), "Missing payload rejects the whole expansion without a partial tree")
	rejected = Diagnostics.resolve_payloads({"payload_ref": text, "bytes": 1}, files)
	check(rejected.get("code") == "payload_size", "Payload references verify declared UTF-8 byte size")
	rejected = Diagnostics.resolve_payloads({"payload_ref": file}, {file: "{invalid"})
	check(rejected.get("code") == "payload_json", "Malformed referenced JSON is not converted to a silent null")
	var branching: Dictionary = {}
	for index in 22:
		var name := "generation/payloads/branch_%d.json" % index
		var next := {"payload_ref": "generation/payloads/branch_%d.json" % (index + 1)}
		branching[name] = JSON.stringify([next, next] if index < 21 else [1, 2])
	rejected = Diagnostics.resolve_payloads({"payload_ref": "generation/payloads/branch_0.json"}, branching)
	check(rejected.get("code") == "payload_node_limit", "Acyclic exponentially repeated references hit a global logical-node budget")
	var repeated_text: Array = []
	for index in 129: repeated_text.append({"payload_ref": text})
	rejected = Diagnostics.resolve_payloads(repeated_text, {text: "x".repeat(1024 * 1024)})
	check(rejected.get("code") == "payload_byte_limit", "Repeated text payloads consume the expanded-byte budget")
	var omissions: Array = []
	var sanitized: String = Diagnostics.sanitize('{"api_key":"fixture-private-credential","access_token":"fixture-token","password":"fixture-password"}', omissions)
	check(not sanitized.contains("fixture-") and not omissions.is_empty(), "JSON-quoted embedded credential fields are redacted and reported")
	var cases := {
		"analysis_container": {"visual_analysis.json": "[]"},
		"frames_container": {"visuals/frames.json": "{}"},
		"report_container": {"report.json": "null"},
		"frames_limit": {"visuals/frames.json": "[" + "{},".repeat(Diagnostics.MAX_FRAMES) + "{}]"},
		"metadata_nodes": {"visual_analysis.json": '{"samples":[' + "0,".repeat(Diagnostics.MAX_JSON_NODES) + "0]}"},
		"native_json_nodes": {"generation/unused.json": "[" + "0,".repeat(1000000) + "0]"},
		"nonfinite_json": {"timeline.json": '{"duration":1e309}'},
		"timeline_container": {"timeline.json": '{"segments":{}}'},
		"coverage_type": {"generation/diagnostics.json": '{"coverage":{"planned":[]}}'},
		"ledger_type": {"generation/diagnostics.json": '{"scene_ledger":[null]}'},
		"missing_diagnostic_payload": {"generation/diagnostics.json": JSON.stringify({"candidate_scenes": [{"payload_ref": file}]})},
		"cyclic_diagnostic_payload": {"generation/diagnostics.json": JSON.stringify({"payload_ref": file}), file: JSON.stringify({"payload_ref": file})}
	}
	# Each file alone is below 128 MiB after expansion. Their combined import
	# must still reject before creating privacy-filtered copies of either tree.
	var many_refs: Array = []
	for index in 65: many_refs.append({"payload_ref": text})
	cases["split_expansion_budget"] = {"report.json": JSON.stringify({"raw": many_refs}), "generation/diagnostics.json": JSON.stringify({"raw": many_refs}), text: "x".repeat(1024 * 1024)}
	var review := review_fixture()
	cases["missing_review_metadata"] = {"visuals/review_frames/review_001.jpg": review.jpeg}
	cases["missing_review_image"] = {"visuals/review_frames/review_001.json": '{"request_index":1,"samples":[]}'}
	cases["review_sample_type"] = {"visuals/review_frames/review_001.jpg": review.jpeg, "visuals/review_frames/review_001.json": '{"request_index":1,"samples":{}}'}
	cases["review_metadata_budget"] = {"visuals/review_frames/review_001.jpg": review.jpeg, "visuals/review_frames/review_001.json": '{"request_index":1,"samples":[' + "{},".repeat(Diagnostics.MAX_JSON_NODES) + "{}]}"}
	for name in cases:
		var package := Diagnostics.import_package(write_untrusted_package(name, cases[name]))
		check(not package.get("ok", true) and not str(package.get("error", "")).is_empty(), "Unsafe metadata is rejected before playback: " + name)

func image_difference(original_bytes: PackedByteArray, replayed_bytes: PackedByteArray) -> float:
	var original := Image.new()
	var replayed := Image.new()
	if original.load_jpg_from_buffer(original_bytes) != OK or replayed.load_jpg_from_buffer(replayed_bytes) != OK: return INF
	if original.get_size() != replayed.get_size(): return INF
	var total := 0.
	var channels := 0
	for y in range(0, original.get_height(), 5):
		for x in range(0, original.get_width(), 5):
			var delta := original.get_pixel(x, y) - replayed.get_pixel(x, y)
			total += absf(delta.r) + absf(delta.g) + absf(delta.b)
			channels += 3
	return total / maxf(1., channels)

func compare_imported_native_frames(package: Dictionary) -> void:
	if DisplayServer.get_name() == "headless": return
	var scene_start := 0.
	for index in package.animation.scenes.size():
		var scene: Dictionary = package.animation.scenes[index]
		var originals: Array = package.frames.filter(func(frame): return frame.scene_id == scene.id)
		var options := Diagnostics._capture_options(package.timeline, index, scene_start)
		options.merge({"max_frames": 48, "include_frames": true, "frame_size": Vector2i(1600, 700), "scene_id": scene.id, "validation_status": scene.status, "document": package.items[index].slide_document})
		var rebuilt: Dictionary = await Review.capture(root, scene.source, func(): return true, options)
		var frames: Array = rebuilt.get("frames", [])
		check(not originals.is_empty() and originals.size() == frames.size(), "Fresh ZIP import reproduces native frame selection for " + str(scene.id))
		if not originals.is_empty() and originals.size() == frames.size():
			for frame_index in [0, originals.size() - 1]:
				var bytes: PackedByteArray = package.images[originals[frame_index].file].bytes
				var difference := image_difference(bytes, frames[frame_index].jpeg)
				check(difference < .002, "Fresh ZIP replay preserves selected 2D/3D pixels, graph and camera for %s frame %d (mean RGB error %.8f)" % [scene.id, frame_index, difference])
				check(equivalent(originals[frame_index].scene_times, frames[frame_index].metadata.scene_times), "Fresh ZIP capture preserves selected scene clocks")
		scene_start += float(options.scene_duration)

func test_fresh_replay(path: String) -> void:
	var package := Diagnostics.import_package(path)
	check(package.get("ok", false), "Fresh game safely imports package: " + str(package.get("error", "")))
	if not package.get("ok", false): finish(); return
	var spy := Spy.new(); root.add_child(spy)
	var player := Playback.new(); root.add_child(player); player.client = spy
	check(player.start_offline(package.items, package.timeline, .85), "Fresh native replay starts with exported timing")
	player.pause()
	var expected: Variant = JSON.parse_string(str(package.files.get("generation/expected_samples.json", "[]")))
	# Expected samples are also kept in report data; injected tests do not need
	# a second custom manifest entry to validate the production export format.
	if not expected is Array or expected.is_empty(): expected = package.report.get("expected_samples", [])
	for row in expected:
		check(player.seek(float(row.at)), "Fresh replay seeks to exported position")
		check(equivalent(sample_player(player), row.sample), "Fresh replay matches positions, values and scene clocks within 1e-6 absolute/1e-9 relative tolerance at " + str(row.at))
	await compare_imported_native_frames(package)
	check(spy.calls == 0 and not player.audio.playing, "Fresh diagnostic replay has no AI/TTS calls or raw audio")
	player.queue_free(); spy.queue_free()
	await process_frame
	finish()

func run() -> void:
	create_timer(180.).timeout.connect(func(): push_error("Diagnostic package test timed out"); quit(1))
	output = OS.get_environment("LABVOLT_DEBUG_PACKAGE_OUTPUT")
	if output.is_empty(): output = ProjectSettings.globalize_path("user://debug_package_test")
	DirAccess.make_dir_recursive_absolute(output)
	var existing := OS.get_environment("LABVOLT_DEBUG_REPLAY_PACKAGE")
	if not existing.is_empty(): await test_fresh_replay(existing); return
	test_payload_and_metadata_limits()
	var items := items_from_sources()
	if items.size() != 2: finish(); return
	var spy := Spy.new(); root.add_child(spy)
	var player := Playback.new(); root.add_child(player); player.client = spy
	check(player.start_offline(items, {}, .85), "Offline timeline starts without a configured provider")
	player.pause()
	var timeline := player.diagnostic_timeline()
	var expected: Array = []
	for at in [.5, 2.5, float(timeline.duration) * .7]:
		check(player.seek(at), "Original fixture can seek for a reproducibility sample")
		expected.append({"at": at, "sample": sample_player(player)})
	check(player.seek(2.5), "Original playback returns to a selected paused frame")
	var before := {"state": player.state, "position": player.timeline_position(), "sample": sample_player(player)}
	var result := {"ok": true, "narration": " ".join(items.map(func(item): return str(item.narration))), "minisegments": items,
		"diagnostics": {"requests": [{"index": 1, "prompt": "A fixture prompt. ".repeat(100), "raw_response": "A fixture response. ".repeat(100), "elapsed_ms": 12, "cost_estimate_usd": 0.}],
		"candidate_scenes": [{"id": "bad_original", "scene_id": "scene_1", "source": {"narration": "Original rejected words.", "slide": {"title": "Original rejected draft", "elements": [{"id": "bad", "kind": "animation", "scene": {"curve_points": [1, 2]}}], "beats": []}}}],
		"scene_ledger": [{"id": "scene_1", "status": "approved", "goal": "Inspect appearance"}, {"id": "scene_2", "status": "approved", "goal": "Inspect hybrid replay"}], "coverage": {"planned": 2, "available": 2, "approved": 2},
		"repair_history": [{"id": "local_1", "changes": ["Add tire outline"]}], "validation_history": [{"candidate": "bad_original", "errors": ["Original curve field error"]}]}}
	var report := {"status": "paused", "input_text": "Synthetic native diagnostic fixture", "generation": result, "playback": player.report_snapshot(), "expected_samples": expected, "api_key": "sk-diagnostic-secret-12345678901234567890", "events": [{"echo": "Bearer diagnostic-credential-12345678901234567890"}]}
	var original_review := review_fixture()
	var package := await Diagnostics.export_package(root, report, player.diagnostic_items(), timeline, [original_review], output, func(): return true)
	check(package.get("ok", false), "Full diagnostic package exports: " + str(package.get("error", "")))
	check(player.state == before.state and is_equal_approx(player.timeline_position(), before.position) and JSON.stringify(sample_player(player)) == JSON.stringify(before.sample), "Export preserves selected scene, pause state, clocks and geometry")
	if not package.get("ok", false): player.queue_free(); spy.queue_free(); finish(); return
	var receipt := FileAccess.open(output.path_join("package_path.txt"), FileAccess.WRITE); receipt.store_string(package.path); receipt.close()
	var imported := Diagnostics.import_package(package.path)
	check(imported.get("ok", false), "Bounded ZIP reader and production compiler accept exported package: " + str(imported.get("error", "")))
	if imported.get("ok", false):
		check(imported.items.size() == 2 and imported.imported_debug and not imported.classroom_credit, "Imported exact scenes never inherit teaching approval")
		check(imported.review_images.size() == 1 and imported.review_images[0].jpeg == original_review.jpeg and equivalent(imported.review_images[0].samples, original_review.samples) and imported.review_images[0].request_index == original_review.request_index, "Import preserves original review JPEG bytes and request/sample provenance")
		check(imported.files.has("generation/candidate_scenes.json") and imported.files.has("generation/repair_history.json"), "Original rejected source and repair evidence included")
		check(imported.diagnostics.requests[0].prompt == result.diagnostics.requests[0].prompt and imported.diagnostics.repair_history == result.diagnostics.repair_history, "Import restores bounded full request/repair metadata from its referenced file")
		check("curve_points" in JSON.stringify(Diagnostics.resolve_payloads(imported.candidate_scenes, imported.files)), "Rejected original representation survives diagnostic export unchanged")
		check(not JSON.stringify(imported.files).contains("diagnostic-secret-") and not JSON.stringify(imported.files).contains("diagnostic-credential-"), "Credential fields and embedded tokens are redacted")
		check(imported.manifest.omissions.size() >= 2, "Privacy omissions are explicitly reported")
		check(equivalent(Diagnostics.scene_source(imported.items[0]), Diagnostics.scene_source(items[0])), "Recompiled source equals played normalized source across JSON numeric types")
		var debug_file := FileAccess.open(output.path_join("source-comparison.json"), FileAccess.WRITE)
		debug_file.store_string(JSON.stringify({"original": Diagnostics.scene_source(items[0]), "replayed": Diagnostics.scene_source(imported.items[0])}, "\t")); debug_file.close()
		if DisplayServer.get_name() != "headless":
			check(imported.frames.size() > 12 and imported.images.size() > imported.frames.size(), "Both planar and native hybrid scenes have chronological individual frames and contact sheets")
			check(imported.frames.all(func(frame): return frame.capture_source == "isolated_production_renderer" and int(frame.capture_resolution[0]) == 1600 and int(frame.capture_resolution[1]) == 700 and int(imported.images[frame.file].width) == 1600 and int(imported.images[frame.file].height) == 700), "Every frame declares its actual production capture and matches decoded full resolution")
			check(imported.visual_analysis.scenes.size() == 2, "Motion evidence covers both scenes")
			var viewer := Diagnostics.write_frame_viewer(imported, output)
			check(viewer.get("ok", false) and FileAccess.file_exists(viewer.get("path", "")), "Local frame viewer is rebuilt from safe images, never imported HTML")
		else:
			check(imported.frames.is_empty() and imported.manifest.captures.all(func(capture): return capture.status == "renderer_unavailable"), "Headless export explicitly discloses unavailable images")
		var replay := Playback.new(); root.add_child(replay); replay.client = spy
		check(replay.start_offline(imported.items, imported.timeline, .85), "Imported native replay uses saved part durations")
		replay.pause()
		for row in expected:
			check(replay.seek(float(row.at)), "Replay seeks with exported timing")
			check(equivalent(sample_player(replay), row.sample), "Replayed transforms, values and clocks match original within numerical tolerance")
			if JSON.stringify(sample_player(replay)) != JSON.stringify(row.sample):
				var sample_file := FileAccess.open(output.path_join("sample-comparison.json"), FileAccess.WRITE)
				sample_file.store_string(JSON.stringify({"at": row.at, "original": row.sample, "replayed": sample_player(replay)}, "\t")); sample_file.close()
		check(replay.step_frame(1) and replay.state == "paused", "Imported frame stepping stays paused")
		check(replay.skip_beat(1), "Imported beat navigation works")
		check(replay.replay_prepared(), "Imported replay needs no provider or new generation")
		replay.pause()
		check(spy.calls == 0 and not replay.audio.playing, "All diagnostic playback controls are offline")
		replay.queue_free()
	var failed_report := {"status": "failed", "input_text": "Failed source", "generation": {"ok": false, "errors": ["Curve field invalid"], "diagnostics": result.diagnostics}}
	var failed := await Diagnostics.export_package(root, failed_report, [], {}, [], output, func(): return true)
	check(failed.get("ok", false), "A structural generation failure still exports original evidence")
	if failed.get("ok", false):
		var failed_import := Diagnostics.import_package(failed.path)
		check(failed_import.get("ok", false) and failed_import.items.is_empty() and not failed_import.candidate_scenes.is_empty(), "Failed package is inspectable without unsafe scene rendering")
	var partial_diagnostic: Dictionary = result.diagnostics.duplicate(true)
	partial_diagnostic.scene_ledger.append({"id": "scene_3", "status": "structurally_invalid", "goal": "Explain the missing conclusion", "errors": ["Original invalid formula"]})
	partial_diagnostic.coverage = {"planned": 3, "available": 1, "approved": 1, "missing_objectives": ["Explain the missing conclusion"]}
	var partial_result := {"ok": false, "playable_preview": true, "preview_items": [items[0]], "diagnostics": partial_diagnostic, "errors": ["Original invalid formula"]}
	var partial_package := await Diagnostics.export_package(root, {"status": "incomplete", "generation": partial_result}, [items[0]], {}, [], output, func(): return true)
	check(partial_package.get("ok", false), "A partial failure exports its selected playable source")
	if partial_package.get("ok", false):
		var partial_import := Diagnostics.import_package(partial_package.path)
		check(partial_import.get("ok", false) and partial_import.items.size() == 1 and partial_import.diagnostics.scene_ledger.size() == 3 and partial_import.diagnostics.coverage.missing_objectives == partial_diagnostic.coverage.missing_objectives, "Partial import preserves every planned scene and missing objective")
		check(partial_import.report.generation.errors == partial_result.errors and partial_import.diagnostics.validation_history == partial_diagnostic.validation_history, "Partial import preserves original validation and failure evidence")
	var semantic_diagnostic: Dictionary = result.diagnostics.duplicate(true)
	semantic_diagnostic.coverage = {"planned": 2, "available": 2, "approved": 0}
	for row in semantic_diagnostic.scene_ledger: row.status = "awaiting_review"
	var semantic_result := {"ok": false, "playable_preview": true, "preview_items": items, "diagnostics": semantic_diagnostic, "errors": ["Physical relation remains unverified"]}
	var semantic_package := await Diagnostics.export_package(root, {"status": "unvalidated", "generation": semantic_result}, items, timeline, imported.get("review_images", []), output, func(): return true)
	check(semantic_package.get("ok", false), "A complete semantically rejected preview exports diagnostic evidence")
	if semantic_package.get("ok", false):
		var semantic_import := Diagnostics.import_package(semantic_package.path)
		check(semantic_import.get("ok", false) and semantic_import.items.size() == 2 and semantic_import.manifest.status == "unvalidated" and not semantic_import.classroom_credit and semantic_import.report.generation.errors == semantic_result.errors, "Semantic rejection survives native-import metadata without becoming approval")
		check(semantic_import.get("ok", false) and semantic_import.review_images.size() == 1 and semantic_import.review_images[0].jpeg == original_review.jpeg and equivalent(semantic_import.review_images[0].samples, original_review.samples) and semantic_import.review_images[0].request_index == original_review.request_index, "Import and re-export preserve original review evidence byte-for-byte")
	var canceled := await Diagnostics.export_package(root, report, items, timeline, [], output, func(): return false)
	check(not canceled.get("ok", true) and canceled.get("cancelled", false), "Export cancellation cannot publish a partial package")
	var before_cancel := DirAccess.get_files_at(output)
	var cancel_at_frame := {"active": true}
	process_frame.connect(func(): cancel_at_frame.active = false, CONNECT_ONE_SHOT)
	var late_cancel := await Diagnostics._write_package(root, {"last.txt": "The final archive entry".to_utf8_buffer()}, output, func(): return cancel_at_frame.active, {"frames": 0})
	check(late_cancel.get("cancelled", false) and DirAccess.get_files_at(output) == before_cancel, "Canceling during the final archive yield removes the partial ZIP and never publishes it")
	var malicious_folder := OS.get_environment("LABVOLT_DEBUG_MALFORMED")
	if not malicious_folder.is_empty():
		for file in DirAccess.get_files_at(malicious_folder):
			var rejected := Diagnostics.import_package(malicious_folder.path_join(file))
			check(not rejected.get("ok", true), "Malformed ZIP rejected: " + file)
	var partial := Diagnostics.completion({"ok": false, "playable_preview": true, "preview_items": [items[0]], "diagnostics": {"coverage": {"planned": 3, "available": 1, "approved": 1}}})
	var unvalidated := Diagnostics.completion({"ok": false, "playable_preview": true, "preview_items": items, "diagnostics": {"coverage": {"planned": 2, "available": 2, "approved": 1}}})
	check(partial.status == "incomplete" and unvalidated.status == "unvalidated", "Complete-unvalidated and incomplete status remain distinct")
	player.queue_free(); spy.queue_free()
	await process_frame
	finish()

func finish() -> void:
	print("ANIMATION_DEBUG_PACKAGE ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks, " native=", DisplayServer.get_name() != "headless", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
