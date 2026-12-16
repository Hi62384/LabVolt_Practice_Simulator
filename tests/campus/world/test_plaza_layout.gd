extends SceneTree
## Physical plaza regression: no fake scene geometry or position-only assertions.
const Registry = preload("res://scripts/campus/world/room_registry.gd")
const Recovery = preload("res://scripts/campus/presentation/navigation_safety/safe_recovery.gd")
const Session = preload("res://scripts/session.gd")
var failures: Array[String]=[]
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures.append(message)
		push_error("PLAZA: "+message)

func _sweep(space: PhysicsDirectSpaceState3D, start: Vector3, end: Vector3) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius=.27
	capsule.height=1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape=capsule
	query.collision_mask=1
	query.transform=Transform3D(Basis.IDENTITY,start+Vector3.UP*.9)
	query.motion=end-start
	return space.intersect_shape(query).is_empty() and space.cast_motion(query)[0]>.99

func _floor(space: PhysicsDirectSpaceState3D, point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(point+Vector3.UP*.5,point-Vector3.UP*.5,1)
	return not space.intersect_ray(query).is_empty()

func run() -> void:
	var registry := Registry.new()
	var plaza_rooms: Array[Dictionary]=[]
	for record in registry.rooms.values():
		if record.get("plaza",false):plaza_rooms.append(record)
	check(plaza_rooms.size()==9,"two relocated and seven new plaza storefronts")
	check(registry.get_room("campus_store").number=="P101" and registry.get_room("clothing_store").number=="P102","stable service identities at new storefront numbers")
	check(registry.locate(Vector3(26,5,47))=="project_room" and registry.locate(Vector3(2,5,49))=="club_room","previous upper shells preserved without duplicate stores")
	check(registry.locate(Vector3(75,0,9.5))=="hall_plaza","new annex is recognized circulation")
	check(Recovery.is_known_walkable(Vector3(85,0,9.5)) and Recovery.is_known_walkable(Vector3(98,0,9.5)),"annex participates in safe recovery")
	check(not registry.is_plaza_position(Vector3(98,5,9.5)),"annex remains ground only")
	var junction := registry.vector(registry.data.plaza.junction)
	var connector := Vector3(26,0,11.5)
	var entrance := Vector3(38,0,11.5)
	check(registry.locate(connector)=="hall_plaza" and registry.locate(entrance)=="hall_plaza","signed lateral corridor and atrium registered")
	check(registry.is_plaza_position(Vector3(75,0,20)) and not registry.is_plaza_position(Vector3(75,5,20)),"plaza only extends ground bounds")
	check(registry.locate(Vector3(80,0,40))=="hall_plaza","north gallery is recognized circulation")
	check(not registry.is_plaza_position(Vector3(100,0,42)),"no unrelated rectangle admitted into plaza")
	check(registry.route_from_position(Vector3(80,0,40),"furniture_store").has(Vector3(70,0,30.5)),"gallery navigation uses the connecting doorway")
	check(Recovery.is_known_walkable(connector) and Recovery.is_known_walkable(Vector3(76,0,2)),"plaza participates in safe movement recovery")
	check(not Recovery.is_known_walkable(Vector3(75,5,20)),"no nonexistent upper plaza recovery")
	for record in plaza_rooms:
		var id := str(record.id)
		var anchor := registry.vector(record.anchor)
		var door := registry.vector(record.door)
		var approach := registry.vector(record.approach)
		check(registry.locate(anchor)==id,"location "+id)
		check(registry.room_slip(id).directions.contains("Campus Plaza"),"directions "+id)
		var path := registry.route_from_position(registry.entrance(),id)
		check(path.has(junction) and path.has(entrance) and path.has(door) and path[-1]==anchor,"entrance route "+id)
		var reverse := registry.route_from_position(anchor,"printer_room")
		check(reverse.has(junction) and reverse.has(Vector3(11.5,5,62)),"return route through real stairs "+id)
		var upper := registry.route_from_position(Vector3(0,5,103),id)
		check(upper.has(Vector3(11.5,0,50)) and upper.has(junction),"upper route to ground plaza "+id)
		var local := registry.route_from_position(entrance,id)
		check(local.has(approach) and not local.has(junction),"local route stays in plaza "+id)
	var campus := preload("res://scenes/campus/Campus.tscn").instantiate()
	root.add_child(campus)
	await physics_frame
	await physics_frame
	check(campus.has_node("CampusPlaza"),"new architectural root exists in real campus")
	for record in plaza_rooms:
		var door: Node=campus.room_roots[record.id].get_node_or_null("Door_"+str(record.id))
		if is_instance_valid(door):door._set_open(true)
	await create_timer(.8).timeout
	await physics_frame
	var space: PhysicsDirectSpaceState3D=campus.get_world_3d().direct_space_state
	check(_sweep(space,junction,Vector3(63,0,11.5)),"unobstructed lateral connector and concourse spine")
	check(_sweep(space,Vector3(63,0,30.5),Vector3(70,0,30.5)),"clear doorway into the gallery")
	check(_sweep(space,Vector3(70,0,30.5),Vector3(70,0,41)) and _sweep(space,Vector3(70,0,41),Vector3(94,0,41)),"gallery spine stays clear")
	check(_floor(space,Vector3(92,0,41)),"gallery has a continuous physical floor")
	for x in [15.0,16.01,20.0,35.99,36.01,42.0,50.0,63.0]:
		check(_floor(space,Vector3(x,0,11.5)),"continuous floor x="+str(x))
	for record in plaza_rooms:
		var door := registry.vector(record.door)
		var approach := registry.vector(record.approach)
		var inward := (registry.vector(record.center)-door).normalized()
		if record.get("annex",false):
			var branch: Vector3=registry.vector(registry.data.plaza.annex_junction)
			check(_sweep(space,Vector3(branch.x,0,11.5),branch),"clear turn into furniture annex")
			check(_sweep(space,branch,approach),"unblocked furniture annex passage")
			for x in [66.01,72.0,82.0,86.0,87.9]:
				check(_floor(space,Vector3(x,0,branch.z)),"continuous furniture annex floor x="+str(x))
		else:
			check(_sweep(space,Vector3(approach.x,0,11.5),approach),"unblocked storefront aisle "+str(record.id))
		check(_sweep(space,approach,door+inward*1.25),"walkable storefront "+str(record.id))
		check(_floor(space,door+inward*.5),"store floor "+str(record.id))
	# Show actual host accept_pose behavior beyond the original x=35.6 limit.
	var session := Session.new()
	root.add_child(session)
	session.campus_enabled=true
	session.roster[1]={"name":"Plaza test"}
	session.poses[1]={"position":Vector3(35.3,0,11.5)}
	session.last_pose[1]=Time.get_ticks_msec()-500
	session.accept_pose(1,{"position":Vector3(36.8,0,11.5)})
	check(session.poses[1].position.is_equal_approx(Vector3(36.8,0,11.5)),"host admits legal eastward movement")
	session.poses[1]={"position":Vector3(87.5,0,9.5)}
	session.last_pose[1]=Time.get_ticks_msec()-500
	session.accept_pose(1,{"position":Vector3(88.6,0,9.5)})
	check(session.poses[1].position.is_equal_approx(Vector3(88.6,0,9.5)),"host admits furniture annex crossing")
	session.poses[1]={"position":Vector3(35.3,5,11.5)}
	session.last_pose[1]=Time.get_ticks_msec()-500
	session.accept_pose(1,{"position":Vector3(36.8,5,11.5)})
	check(session.poses[1].position.x<=35.61,"host keeps upper floor bounded")
	session.queue_free()
	campus.queue_free()
	await process_frame
	print("PLAZA_LAYOUT checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
