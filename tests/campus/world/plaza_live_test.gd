extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = preload("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.school.start("Freeplay", 0)
	var campus: Node3D = game.campus
	var registry: RefCounted = campus.registry
	var plaza: Dictionary = registry.get_room("campus_plaza")
	var origin: Vector3 = registry.vector(plaza.anchor)
	campus.set_viewer_position(origin)
	for i in range(12):
		campus.streamer.advance(16000)
	for id in ["campus_store", "clothing_store"]:
		campus.room_roots[id].get_node("Door_" + id)._set_open(true)
	await create_timer(.8).timeout
	await physics_frame

	var physics := campus.get_world_3d().direct_space_state
	var direction_offset := Vector3.UP * .90
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.7
	capsule.radius = .27
	for id in ["campus_store", "clothing_store", "tim_hortons", "subway"]:
		var venue: Dictionary = registry.get_room(id)
		var door: Vector3 = registry.vector(venue.door)
		var approach: Vector3 = registry.vector(venue.approach)
		var inward := approach.direction_to(door)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(Basis.IDENTITY, door - inward * 1.25 + direction_offset)
		query.motion = inward * 2.5
		query.collision_mask = 1
		check(physics.intersect_shape(query).is_empty() and physics.cast_motion(query)[0] > .99,
			"the furnished plaza opens onto " + id)

	var retail := campus.get_node("CampusStore")
	var pages := {}
	for body in retail.find_children("*", "StaticBody3D", true, false):
		if body.get_meta("role", "") == "shop_station":
			pages[str(body.get_meta("page"))] = body
	for page in ["shop", "supplies", "trade"]:
		check(pages.has(page), "plaza has working store counter " + page)
		if pages.has(page):
			check(registry.locate(pages[page].global_position) == "campus_store", "counter is inside relocated Campus Store")
	check(game.shop_room.component_counters.size() == 1, "the electronics retailer has one campus location")
	if pages.has("shop"):
		check(game.shop_room.near_components_store(pages.shop.global_position), "purchase authority accepts the relocated Electronics Store")
		game.player.global_position = pages.shop.global_position
		check(game.shop_room.interact(pages.shop), "the relocated Electronics Store opens from its counter")
		game.electronics.close()
	if pages.has("furniture"):
		var furniture_point: Vector3 = pages.furniture.global_position - Vector3.UP
		game.player.global_position = furniture_point
		check(game.shop_room.near_furniture_counter(furniture_point), "purchase authority accepts the relocated Furniture Shop")
		check(game.shop_room.interact(pages.furniture), "the relocated Furniture Shop opens from its counter")
		game.shop_room.close_furniture_shop()
	var clothing: Node3D = game.campus_services.clothing_room
	var clothing_targets := 0
	for body in clothing.find_children("*", "StaticBody3D", true, false):
		if body.get_meta("role", "") == "clothing_shop":
			clothing_targets += 1
			check(registry.locate(body.global_position) == "clothing_store", "clothing display is inside its plaza shop")
	check(clothing_targets > 0, "Harbor Outfitters mounts its real displays")
	for id in ["tim_hortons", "subway"]:
		var facility: Node3D = game.campus_services.facilities.rooms[id]
		check(facility.stations.has(id + "/counter"), "plaza food court retains " + id + " counter")

	var store_center: Vector3 = registry.anchor("campus_store").origin
	var recovery = preload("res://scripts/campus/presentation/navigation_safety/safe_recovery.gd")
	check(recovery.is_known_walkable(store_center), "recovery can remember a grounded position in the annex")
	game.session.poses[1] = {"position": store_center}
	game.session.last_pose[1] = Time.get_ticks_msec() - 200
	game.session.accept_pose(1, {"position": store_center + Vector3.RIGHT * .5, "pose_epoch": game.session.pose_epochs.get(1, 0)})
	check(game.session.poses[1].position.x > store_center.x, "authoritative pose acceptance allows eastward movement in the annex")
	game.queue_free()
	await process_frame
	print("PLAZA_LIVE failures=", failures)
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	if ok: return
	failures += 1
	push_error(label)
