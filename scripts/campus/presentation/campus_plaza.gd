extends RefCounted

const Signage = preload("res://scripts/campus/presentation/entrance_signage.gd")
const Fixtures = preload("res://scripts/campus/presentation/fixture_light.gd")
const Plant = preload("res://scripts/campus/presentation/decor/potted_plant.gd")

static func build(world: Node3D, root: Node3D, plaza: Dictionary) -> void:
	var low: Vector3 = world.registry.vector(plaza.bounds_min)
	var high: Vector3 = world.registry.vector(plaza.bounds_max)
	var center: Vector3 = world.registry.vector(plaza.center)
	var door: Vector3 = world.registry.vector(plaza.door)
	var size := high - low
	world.box(root, center - Vector3.UP * .12, Vector3(size.x, .24, size.z), "8d9a98")
	world.box(root, center + Vector3.UP * 4.15, Vector3(size.x, .20, size.z), "d5d9e2")
	for z in [low.z, high.z]:
		world.box(root, Vector3(center.x, 2.04, z), Vector3(size.x, 4.08, .16), "93a6a8")
	_close_side(world, root, plaza, low.x, low.z, high.z, [Vector2(door.z - plaza.door_width * .5, door.z + plaza.door_width * .5)])
	_close_side(world, root, plaza, high.x, low.z, high.z, [])

	# Cross the food court at its existing connector, then follow the central aisle.
	var main_sign := Signage.mount(root, "CAMPUS PLAZA", Vector3(15.82, 3.35, door.z), -PI / 2.0, Vector2(3.4, .48), 38)
	main_sign.pixel_size = .004
	var portal_sign := Signage.mount(root, "CAMPUS PLAZA", door + Vector3(-.14, 3.56, 0), -PI / 2.0, Vector2(2.75, .42), 34)
	portal_sign.pixel_size = .004
	var hall_sign := Signage.mount(root, "MAIN CAMPUS", door + Vector3(.14, 3.56, 0), PI / 2.0, Vector2(2.75, .42), 34)
	hall_sign.pixel_size = .004
	world.box(root, door + Vector3(0, 3.54, 0), Vector3(.16, 1.08, plaza.door_width), "314757")

	var fixtures := Node3D.new()
	fixtures.name = "PlazaLighting"
	root.add_child(fixtures)
	for z in range(int(low.z) + 2, int(high.z), 5):
		world.box(root, Vector3(center.x, 3.89, z), Vector3(7.8, .13, .16), "314757", false)
		world.box(root, Vector3(center.x, 3.8, z), Vector3(3.3, .04, .16), "fff0d6", false)
		Fixtures.down(fixtures, Vector3(center.x, 3.77, z), 1.08, 7.6)
	world.register_content(str(plaza.id), fixtures)
	for x in [center.x - 2.1, center.x + 2.1]:
		world.box(root, Vector3(x, .008, center.z), Vector3(.11, .016, size.z - .2), "e0cb9c", false)
	for z in [36.8, 54.8]:
		var x := high.x - 1.2
		world.box(root, Vector3(x, .26, z), Vector3(.55, .52, 2.3), "a47a51").hide()
		world.box(root, Vector3(x, .46, z), Vector3(.55, .12, 2.3), "a47a51", false)
		world.box(root, Vector3(x + .22, .74, z), Vector3(.12, .41, 2.3), "a47a51", false)
		for offset in [-.83, .83]:
			world.box(root, Vector3(x, .2, z + offset), Vector3(.49, .40, .12), "314757", false)
		Plant.mount(root, Vector3(x, 0, z + 1.55))

static func _close_side(world: Node3D, root: Node3D, plaza: Dictionary, x: float, start: float, end: float, openings: Array[Vector2]) -> void:
	for id in plaza.neighbors:
		var neighbor: Dictionary = world.registry.rooms.get(id, {})
		if neighbor.is_empty() or neighbor.get("district") != plaza.id: continue
		var low: Vector3 = world.registry.vector(neighbor.bounds_min)
		var high: Vector3 = world.registry.vector(neighbor.bounds_max)
		if is_equal_approx(low.x, x) or is_equal_approx(high.x, x):
			openings.append(Vector2(low.z, high.z))
	openings.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	for opening in openings:
		_wall_segment(world, root, x, start, opening.x)
		start = maxf(start, opening.y)
	_wall_segment(world, root, x, start, end)

static func _wall_segment(world: Node3D, root: Node3D, x: float, start: float, end: float) -> void:
	if end <= start: return
	world.box(root, Vector3(x, 2.04, (start + end) * .5), Vector3(.16, 4.08, end - start), "93a6a8")

static func sign_storefront(root: Node3D, room: Dictionary, door: Vector3, west: bool) -> void:
	var side := 1.0 if west else -1.0
	var center := door + Vector3(side * .14, 3.06, 0)
	var sign := Signage.mount(root, str(room.title).to_upper(), center, side * PI / 2.0, Vector2(4.2, .38), 39)
	sign.pixel_size = .005
