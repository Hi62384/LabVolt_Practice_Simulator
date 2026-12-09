extends SceneTree
## Replay immutable manual references through the real ZIP importer, compiler,
## narration-beat playback and optional native renderer. No provider requests.
## LABVOLT_REFERENCE_DIRECTORY may point at additional user-supplied ZIPs.
## Without it, the two checked-in manual reference packages are exercised.
const Diagnostics = preload("res://scripts/campus/academics/animation_world_diagnostics.gd")
const Document = preload("res://scripts/procedural_animation/document.gd")
const Construction = preload("res://scripts/procedural_animation/construction.gd")
const Player = preload("res://scripts/procedural_animation/playback.gd")
const Playback = preload("res://scripts/campus/academics/animation_world_playback.gd")
const Review = preload("res://scripts/campus/academics/rendered_presentation_review.gd")

var checks := 0
var failures: Array[String] = []
var results: Array = []
var scene_count := 0
var object_count := 0
var beat_count := 0
var provider_calls := 0
var output := ""

class ProviderSpy extends Node:
	var enabled := true
	var tts_enabled := true
	var calls := 0
	func respond_lecture_content(_a, _b, _c, _d, _e) -> Dictionary:
		calls += 1
		return {"ok": false, "error": "Reference replay must not contact a provider."}
	func request_speech(_a, _b, _c = {}) -> Dictionary:
		calls += 1
		return {"ok": false, "error": "Reference replay must remain silent."}

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func finite_tree(value: Variant) -> bool:
	if value is float:
		return is_finite(value)
	if value is Dictionary:
		for child in value.values():
			if not finite_tree(child): return false
	if value is Array:
		for child in value:
			if not finite_tree(child): return false
	return true

func sample_times(scene: Dictionary) -> Array:
	var duration := float(scene.duration)
	var times: Array = [0., duration * .125, duration * .25, duration * .5, duration * .75, duration * .875, duration]
	for at in scene.get("critical_times", []):
		if (at is int or at is float) and float(at) >= 0. and float(at) <= duration and not times.has(at):
			times.append(float(at))
	times.sort()
	return times

func inspect_scene(scene: Dictionary, label: String) -> void:
	scene_count += 1
	object_count += scene.get("objects", []).size()
	var original := JSON.stringify(scene)
	check(not scene.has("construction"), label + " is a canonical authored reference, not a generated recipe")
	var expanded := Construction.expand(scene)
	check(expanded.get("ok", false) and expanded.get("scene") == scene, label + " construction leaves all authored geometry, models and motion unchanged")
	var normalized := Document.normalize_authoring_scene(scene)
	check(normalized.get("ok", false), label + " normalizes: " + str(normalized.get("error", "")))
	if not normalized.get("ok", false): return
	check(JSON.stringify(scene) == original, label + " normalization leaves the source untouched")
	# Existing shared-graph normalization fills in derived cursor bindings.
	# Compare stable normalized documents without rewriting supplied sources.
	var second := Document.normalize_authoring_scene(normalized.scene)
	check(second.get("ok", false) and second.scene == normalized.scene, label + " canonical normalization is idempotent")
	check(normalized.get("construction_metrics", {}).is_empty() and normalized.get("construction_source_map", {}).is_empty(), label + " raw scenes have no fabricated construction receipts")
	var player := Player.new()
	var canonical := Player.new()
	check(player.load_scene(scene), label + " compiles in production playback")
	if player.scene.is_empty(): return
	check(canonical.load_scene(normalized.scene), label + " normalized source loads in the same production player")
	if canonical.scene.is_empty(): return
	check(player.compiled.get("construction_source_map", {}).is_empty(), label + " direct compilation also bypasses construction")
	for at in sample_times(scene):
		player.seek(float(at))
		canonical.seek(float(at))
		var sample := player.diagnostic_sample()
		check(finite_tree(sample) and sample.get("numeric_errors", []).is_empty() and player.camera_transform().is_finite(), label + " has finite transforms and shared model values at " + str(at))
		check(sample == canonical.diagnostic_sample() and player.camera_transform() == canonical.camera_transform(), label + " normalization preserves sampled appearance and model state at " + str(at))
	# Seeking backwards must reconstruct the same state without simulation drift.
	player.seek(float(scene.duration) * .37)
	var expected := player.diagnostic_sample()
	player.seek(float(scene.duration))
	player.seek(float(scene.duration) * .37)
	check(player.diagnostic_sample() == expected, label + " backwards seeking reproduces the same scene state")

func inspect_playback(package: Dictionary, label: String) -> void:
	var spy := ProviderSpy.new()
	root.add_child(spy)
	var playback := Playback.new()
	root.add_child(playback)
	playback.client = spy
	var started := playback.start_offline(package.items, package.timeline, .85)
	check(started, label + " starts actual imported slide playback")
	if started:
		playback.pause()
		var timeline: Array = playback.get("_timeline")
		check(not timeline.is_empty(), label + " has a narration and animation timeline")
		for entry: Dictionary in timeline:
			var at := float(entry.start) + float(entry.duration) * .5
			check(playback.seek(at), label + " seeks to narration part " + str(entry.part))
			var players: Dictionary = playback.activity.get("presentation_playbacks", {})
			check(not players.is_empty(), label + " retains the procedural assembly during narration")
			for player in players.values():
				var sample: Dictionary = player.diagnostic_sample()
				check(finite_tree(sample) and sample.get("numeric_errors", []).is_empty(), label + " beat playback preserves finite visible state")
	check(spy.calls == 0, label + " imports and replays without AI or TTS requests")
	provider_calls += spy.calls
	playback.stop()
	playback.queue_free()
	spy.queue_free()
	await process_frame

func wants_capture(name: String) -> bool:
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS") != "1" or DisplayServer.get_name() == "headless" or output.is_empty(): return false
	var selected := OS.get_environment("LABVOLT_REFERENCE_CAPTURE")
	if selected.is_empty(): selected = "manual_ac,retractable,pop_up,bee_pollination,saying_hello,phase_phasors"
	for prefix in selected.to_lower().split(",", false):
		if name.to_lower().contains(prefix.strip_edges()): return true
	return false

func capture_reference(source: Dictionary, document: Dictionary, name: String, index: int) -> int:
	var scene_id := name.get_basename().sha256_text().substr(0, 12) + "_" + str(index + 1)
	var options := {"document": document, "include_frames": true, "max_frames": 8, "frame_size": Vector2i(1600, 700), "scene_id": scene_id, "validation_status": "manual_reference_not_semantically_reapproved", "timing_source": "representative_estimate", "playback_rate": .85}
	var captured := await Review.capture(root, source, func(): return true, options)
	check(captured.get("status") == "captured", name + " scene " + str(index + 1) + " captures through the production renderer: " + str(captured.get("status")))
	if captured.get("status") != "captured": return 0
	var folder := output.path_join(scene_id)
	DirAccess.make_dir_recursive_absolute(folder)
	for sheet: Dictionary in captured.get("contact_sheets", []):
		var file := FileAccess.open(folder.path_join(sheet.name), FileAccess.WRITE)
		if file != null: file.store_buffer(sheet.jpeg)
	for frame: Dictionary in captured.get("frames", []):
		var file := FileAccess.open(folder.path_join(frame.name), FileAccess.WRITE)
		if file != null: file.store_buffer(frame.jpeg)
	var file := FileAccess.open(folder.path_join("source-and-frames.json"), FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify({"package": name, "source_index": index, "source_unchanged": true, "samples": captured.get("samples", []), "timing": "estimated without audio", "semantic_approval": false}, "  "))
	return captured.get("frames", []).size()

func run() -> void:
	create_timer(300.).timeout.connect(func(): push_error("REFERENCE_PACKAGES timeout"); quit(1))
	output = OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if not output.is_empty(): DirAccess.make_dir_recursive_absolute(output)
	var directory := OS.get_environment("LABVOLT_REFERENCE_DIRECTORY")
	if directory.is_empty(): directory = ProjectSettings.globalize_path("res://tests/animation_world/fixtures")
	var names := DirAccess.get_files_at(directory)
	names.sort()
	var packages := 0
	for name in names:
		if not name.to_lower().ends_with(".zip"): continue
		packages += 1
		var before_failures := failures.size()
		var package := Diagnostics.import_package(directory.path_join(name))
		check(package.get("ok", false), name + " passes the production ZIP/hash importer: " + str(package.get("error", "")))
		if not package.get("ok", false):
			results.append({"package": name, "passed": false, "error": package.get("error", "")})
			continue
		check(package.get("errors", []).is_empty() and package.items.size() == package.animation.scenes.size(), name + " imports every authored scene: " + str(package.get("errors", [])))
		check(not package.classroom_credit, name + " remains an unapproved reference rather than fabricated educational validation")
		var frames := 0
		for index in package.animation.scenes.size():
			var row: Dictionary = package.animation.scenes[index]
			var source: Dictionary = row.source
			beat_count += source.get("beats", []).size()
			for element: Dictionary in source.get("elements", []):
				if element.get("kind") == "animation": inspect_scene(element.scene, name + "/" + str(row.id))
			if wants_capture(name) and index < package.items.size(): frames += await capture_reference(source, package.items[index].slide_document, name, index)
		if not package.items.is_empty(): await inspect_playback(package, name)
		var result := {"package": name, "scenes": package.animation.scenes.size(), "native_frames": frames, "passed": failures.size() == before_failures}
		results.append(result)
		print("REFERENCE_PACKAGE ", JSON.stringify(result))
	check(packages > 0, "At least one reference ZIP was discovered")
	var report := {"packages": packages, "scenes": scene_count, "objects": object_count, "narration_beats": beat_count, "checks": checks, "failures": failures, "provider_calls": provider_calls, "native": DisplayServer.get_name() != "headless", "semantic_approval": false, "references": results}
	if not output.is_empty():
		var file := FileAccess.open(output.path_join("reference-package-results.json"), FileAccess.WRITE)
		if file != null: file.store_string(JSON.stringify(report, "  "))
	print("REFERENCE_PACKAGES ", "PASS" if failures.is_empty() else "FAIL", " packages=", packages, " scenes=", scene_count, " objects=", object_count, " checks=", checks, " failures=", failures)
	quit(0 if failures.is_empty() else 1)
