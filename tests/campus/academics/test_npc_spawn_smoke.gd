extends SceneTree
## Exercise the real campus scene and its shared NPC dependency chain with no
## provider request, using saved identities from the existing deterministic fixture.
const Legacy = preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")
const Dossier = preload("res://scripts/campus/academics/character_dossier.gd")
const Profiles = preload("res://scripts/campus/academics/class_character_profile.gd")
const Face = preload("res://scripts/campus/academics/character_face.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("FAIL: " + message)

func physical_lab_board_ready(game: Node, room: String) -> bool:
	for paper: Dictionary in game.school.papers.values():
		if paper.get("classroom_board", "") != room:continue
		if not paper.has("wall_normal"):return false
		var visual: Dictionary = game.school_world.visuals.get(paper.id, {})
		var body: Node3D = visual.get("root")
		var mesh: MeshInstance3D = visual.get("mesh")
		var hit: CollisionShape3D = visual.get("hit")
		var ink: Node3D = game.lecture_classes.signs.get(room, {}).get("board")
		if not is_instance_valid(body) or not body.is_inside_tree():return false
		if not is_instance_valid(mesh) or not mesh.is_inside_tree():return false
		if not is_instance_valid(hit) or hit.shape == null or hit.disabled:return false
		if not is_instance_valid(ink) or not ink.is_inside_tree():return false
		return body.global_position.is_equal_approx(paper.position) and body.global_basis.z.dot(paper.wall_normal) > .999 and ink.global_position.distance_to(paper.position) < .01 and ink.global_basis.z.dot(paper.wall_normal) > .999
	return false

func verify_saved_lab_board_migration(game: Node) -> void:
	const Layout = preload("res://scripts/campus/academics/classroom_layout.gd")
	for room_id in ["ac_lab", "dc_lab"]:
		var matches: Array = game.school.papers.values().filter(func(paper):return paper.get("classroom_board", "") == room_id)
		check(matches.size() == 1, "one persistent board per lab before migration: " + room_id)
		if matches.size() != 1:continue
		var paper: Dictionary = matches[0]
		var original: Dictionary = paper.duplicate(true)
		var room: Dictionary = game.campus.registry.get_room(room_id)
		var canonical: Vector3 = Layout.whiteboard_position(room)
		# Simulate an existing saved board at the old, obstructed wall. No
		# frame is rendered with this fixture; restore its user ink afterward.
		paper.position = canonical + Vector3(0., 0., -3.)
		paper.wall_normal = -Layout.whiteboard_normal(room)
		paper.board_size = Vector2(5.4, 1.62)
		paper.board_lines = [[Vector2(.1, .2), Vector2(.4, .3)]]
		paper.board_notes = [{"id":"saved-equation", "text":"V = IR"}]
		paper.revision = 17
		var retained: Dictionary = paper.duplicate(true)
		check(game.school._ensure_classroom_whiteboards(), "saved lab board anchor migrates: " + room_id)
		check(paper.position == canonical and paper.wall_normal == Layout.whiteboard_normal(room), "saved lab board reaches the clear wall: " + room_id)
		check(paper.revision == 18 and game.school.papers.get(paper.id) == paper, "migration retains board identity and increments revision once: " + room_id)
		for field in retained:
			if field not in ["position", "wall_normal", "revision"]:
				check(paper.get(field) == retained[field], "migration preserves saved field " + str(field) + ": " + room_id)
		check(not game.school._ensure_classroom_whiteboards() and paper.revision == 18, "saved board migration is idempotent: " + room_id)
		paper.clear();paper.merge(original, true)

func run() -> void:
	create_timer(45.0).timeout.connect(func(): quit(1))
	# Verify the constraint projection compiles and retains its intended behavior.
	var seed: Dictionary = Profiles.teacher("chad")
	var dossier: Dictionary = Dossier.migrate(seed)
	seed.trait_constraints = {"arrogance": [0.8, 0.9], "focus": [0.4, 0.6]}
	dossier.traits.focus = 0.1
	dossier.traits.arrogance = 0.1
	var projected: Dictionary = Dossier.project(seed, dossier)
	check(is_equal_approx(float(projected.traits.arrogance), 0.9), "faculty trait constraints remain authoritative")
	check(is_equal_approx(float(projected.traits.focus), 0.4), "non-authored trait is clamped from saved dossier")
	check(is_equal_approx(float(dossier.traits.arrogance), 0.1), "projection does not mutate saved dossier")
	seed.trait_constraints = {"arrogance": [0.8, 1.0]}
	check(is_equal_approx(float(Dossier.project(seed,dossier).traits.arrogance),0.96), "valid authored arrogance survives projection")

	var packed: PackedScene = load("res://scenes/Main.tscn")
	if packed == null:
		check(false, "main scene loads")
		quit(1)
		return
	var game: Node = packed.instantiate()
	root.add_child(game)
	for index in 4: await process_frame
	if not is_instance_valid(game.get("faculty")) or not is_instance_valid(game.get("lecture_classes")):
		check(false, "faculty and classroom systems initialized")
		quit(1)
		return
	game.client_preferences.values.teacher_speech = false
	game.front.entered()
	game.player.set_physics_process(false)
	# The supply authority starts its quarter-second sync only after gameplay
	# entry. Wait for that real update and the physical view's following frame;
	# a paper dictionary alone does not prove that the board was mounted.
	var board_deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < board_deadline and not (physical_lab_board_ready(game, "ac_lab") and physical_lab_board_ready(game, "dc_lab")):
		await process_frame
	for lab_room in ["ac_lab", "dc_lab"]:
		check(physical_lab_board_ready(game, lab_room), "physical lab whiteboard mounts after gameplay entry: " + lab_room)
	verify_saved_lab_board_migration(game)
	var faculty: Node = game.faculty
	var classes: Node = game.lecture_classes
	var students: Node = classes.classroom_students
	check(is_instance_valid(faculty.lunch) and faculty.lunch.is_inside_tree(), "cafeteria NPC exists in freeplay")
	for room in ["ac_lab", "dc_lab"]:
		var teacher_root: Node3D = game.school_world.teacher if room == "ac_lab" else game.school_world.dc_instructor
		var instructor: Node3D = teacher_root.get_node_or_null("InstructorModel")
		check(is_instance_valid(instructor) and instructor.is_inside_tree(), "freeplay instructor exists: " + room)
		if not is_instance_valid(instructor):continue
		var id:=str(instructor.get_meta("faculty_id",""))
		var line:="Synthetic lab mouth regression."
		var wav:=AudioStreamWAV.new()
		wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=24000
		var samples:=PackedByteArray();samples.resize(48000)
		for sample in range(24000):samples.encode_s16(sample*2,int(sin(float(sample)*TAU*220./24000.)*9000.))
		wav.data=samples
		game.host_openai.enabled=false
		game.client_preferences.values.teacher_speech=true
		game.client_preferences.values.teacher_subtitles=true
		var speech: Node=faculty.speech_player
		speech.cache_stream(faculty.speech_cache_key(id,line),wav)
		faculty._show_reaction(room,id,line,instructor.global_position,1,1)
		var state: Dictionary=speech.active.get(room,{})
		check(not state.is_empty() and state.get("item",{}).get("anchor")==instructor,"Open lab speech uses the actual instructor model: "+room)
		var mouth: Node3D=state.get("mouth")
		check(is_instance_valid(mouth) and mouth.get_parent()==Face.head_for(instructor),"Open lab audio drives the visible instructor mouth: "+room)
		speech.cancel(room)
	game.client_preferences.values.teacher_speech=false

	Legacy.seed(students.population, 24)
	# A real lab start must select persisted students and render them in the scene.
	var room := "ac_lab"
	game.player.global_position = classes.signs[room].desk
	var result: String = classes._start(room, {"kind":"lab","course_id":"ELM253","week":1,"difficulty":1})
	check(result.is_empty(), "start actual lab class: " + result)
	if result.is_empty():
		var activity: Dictionary = classes.classes[room]
		var plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
		check(plan.coverage_driven(activity,activity.teaching), "real lab starts coverage-driven instruction")
		check(activity.teaching.get("curriculum_source",{}).get("kind","")=="lab","lab source is distinct from lecture")
		check(activity.teaching.get("curriculum_provenance","")=="trusted_local","real lab has validated fallback curriculum")
		check(physical_lab_board_ready(game, room), "lab retains its mounted physical teaching whiteboard")
		# Exercise the real host preparation and synchronized room stage, not
		# just the plan builder. No provider or grading operation is required.
		activity.phase="lesson"
		activity.ai_teaching=false
		activity.ai_waiting=false
		check(faculty._curriculum_ready(room,activity,activity.teaching,false),"offline lab preparation releases teaching curriculum")
		classes._publish()
		classes._update_views()
		check(not classes._stage(activity).is_empty() and classes.public_classes.get(room,{}).get("coverage_driven",false),"lab releases a coverage-driven teaching stage")
		check(classes.signs[room].board.active,"real lab teaching display activates")
		check(not activity.classmates.is_empty(), "class selected persisted NPCs")
		if not activity.classmates.is_empty():
			var member: Dictionary = activity.classmates.values()[0]
			member.arrival = classes._now() - 1.0
			member.arrived = true
			member.position = member.seat
			classes._publish()
			students.render(room, classes.public_classes, 0.2)
			var model: Node3D = students.models.get(str(activity.id) + ":" + str(member.profile.id))
			check(is_instance_valid(model) and model.is_inside_tree(), "class student has a physical scene model")
	game.queue_free()
	await process_frame
	print("NPC_SPAWN_SMOKE " + ("PASS" if failures.is_empty() else "FAIL"))
	quit(0 if failures.is_empty() else 1)
