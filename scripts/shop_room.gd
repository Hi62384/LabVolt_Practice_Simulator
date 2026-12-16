extends Node3D
const KIT_BUILDER_POSITION := Vector3(33,0,8.65)
const STORE_ROOM_ID := "campus_store"
const Signage = preload("res://scripts/campus/presentation/entrance_signage.gd")
const Plant = preload("res://scripts/campus/presentation/decor/potted_plant.gd")
const Furniture = preload("res://scripts/campus/dorms/customization/furniture_catalog.gd")
const FurnitureModels = preload("res://scripts/campus/dorms/world/shop_furniture_models.gd")
const FurniturePanel = preload("res://scripts/campus/dorms/customization/furniture_shop_panel.gd")
var game: Node
var active := false
var was_in_game := false
var return_transform := Transform3D.IDENTITY
var return_pitch := 0.0
var campus_mode := false
var campus_world: Node3D
var component_fitout: Node3D
var component_counters: Array[Node3D]=[]
var workshop: Node
var workshop_decor: Node3D
var furniture_counter: StaticBody3D
var furniture_panel: CanvasLayer

func build_campus(owner_game: Node, campus: Node3D) -> void:
	campus_mode=true
	campus_world=campus
	game=owner_game
	workshop_decor = preload("res://scripts/campus/presentation/decor/electronics_workshop.gd").new()
	add_child(workshop_decor)
	_build_workshop()
	campus_world.register_content("shop", self)
	_build_campus_store()

func _build_campus_store() -> void:
	var room: Dictionary = campus_world.registry.get_room(STORE_ROOM_ID)
	if room.is_empty():return
	var center: Vector3 = campus_world.registry.vector(room.center)
	var retail := preload("res://scripts/campus/presentation/decor/component_shop_fitout_candidate.gd").new()
	retail.name="CampusStore"
	retail.position=center-Vector3(26,0,5)
	campus_world.add_child(retail)
	var stations: Dictionary = retail.build(true,false)
	stations.shop.position=Vector3(21,0,10.24)
	stations.shop.rotation.y=PI
	component_counters.append(stations.shop)
	stations.trade.position=Vector3(31.75,0,9.48)
	for seat in retail.trade_seats:
		game._add_chair(seat.global_position,seat.global_rotation.y)
		var chair: CharacterBody3D=game.chairs.back()
		chair.fixed_seat=true
		chair.fixed_yaw=seat.global_rotation.y
		chair.set_physics_process(false)
		chair.reparent(seat)
		seat.collision_layer=0
		for mesh in chair.find_children("*","VisualInstance3D",true,false):mesh.hide()
	workshop_decor.stock_counter(stations.shop)
	var supplies := Node3D.new()
	supplies.position=Vector3(26,0,10.24)
	supplies.rotation.y=PI
	retail.add_child(supplies)
	_build_supply_counter(supplies,Vector3.ZERO)
	_build_study_display(retail)
	_build_furniture_counter(retail)
	_finish_campus_store(retail)
	campus_world.register_content(STORE_ROOM_ID,retail)

func _build_study_display(retail: Node3D) -> void:
	var shelf := Node3D.new()
	shelf.name="StudySuppliesDisplay"
	shelf.position=Vector3(33.9,0,-.42)
	retail.add_child(shelf)
	for x in [-1.25,1.25]:
		game._box(shelf,Vector3(x,.79,0),Vector3(.1,1.58,.45),Color("465f62"))
	for y in [.23,.69,1.16]:
		game._box(shelf,Vector3(0,y,0),Vector3(2.4,.07,.49),Color("ac8864"))
	for i in 7:
		game._box(shelf,Vector3(-.99+i*.30,.29,0),Vector3(.22,.055,.32),Color("f4e9d0" if i%2==0 else "527887"))
	for i in 5:
		game._box(shelf,Vector3(-.8+i*.41,.77,-.04),Vector3(.27,.08,.27),Color("849c72"))
		game._box(shelf,Vector3(-.8+i*.41,.82,.09),Vector3(.14,.024,.04),Color("cf8c77"))
	for i in 4:
		var x := -.81+i*.54
		game._box(shelf,Vector3(x,1.22,0),Vector3(.20,.045,.31),Color("233642"))
		game._box(shelf,Vector3(x,1.245,-.09),Vector3(.14,.008,.08),Color("8fb0a2"))
	var sign := Signage.mount(shelf,"NOTEBOOKS · PENCILS · CALCULATORS",Vector3(0,1.61,0),0,Vector2(2.48,.20),20)
	sign.pixel_size=.0032
	sign.outline_size=0

func _build_furniture_counter(retail: Node3D) -> void:
	var counter := Node3D.new()
	counter.name = "FurnitureShop"
	counter.position = Vector3(23.55, 0, 0.17)
	retail.add_child(counter)
	_shop_solid(Vector3(0, 0.46, 0), Vector3(2.85, 0.92, 0.86), Color("344e51"), counter)
	_shop_solid(Vector3(0, 0.96, 0), Vector3(3.0, 0.1, 0.97), Color("b68e67"), counter)
	Signage.mount(counter, "FURNITURE SHOP", Vector3(0, 2.32, -0.44), 0, Vector2(3.1, 0.45), 34)

	var x := -1.05
	for sku in Furniture.ITEMS:
		var display := FurnitureModels.build(sku)
		display.position = Vector3(x, 1.015, 0)
		display.scale = Vector3.ONE * 0.39
		display.rotation.y = -0.18
		counter.add_child(display)
		x += 0.7

	furniture_counter = StaticBody3D.new()
	furniture_counter.name = "FurnitureCounter"
	furniture_counter.position = Vector3(0, 1.1, 0.5)
	furniture_counter.collision_layer = 4
	furniture_counter.collision_mask = 0
	furniture_counter.set_meta("role", "shop_station")
	furniture_counter.set_meta("page", "furniture")
	furniture_counter.set_meta("label", "Shop dorm furniture")
	var hit := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.9, 1.3, 0.17)
	hit.shape = shape
	furniture_counter.add_child(hit)
	counter.add_child(furniture_counter)

func _finish_campus_store(retail: Node3D) -> void:
	for sign in [["ELECTRONICS STORE",21.0],["STUDY SUPPLIES",26.0],["PLAYER TRADING",31.75]]:
		Signage.mount(retail,str(sign[0]),Vector3(float(sign[1]),2.32,10.80),PI,Vector2(3.2,.45),34)
	for z in [-.86,10.86]:
		game._box(retail,Vector3(26,.55,z),Vector3(19.62,1.10,.036),Color("547489"))
		game._box(retail,Vector3(26,1.11,z),Vector3(19.62,.053,.06),Color("a58264"))
	for z in [1.68,4.94,8.20]:
		workshop_decor.build_storage_rack(retail,Vector3(35.47,0,z))
	for x in [20.3,26.8,30.05]:
		workshop_decor.build_storage_rack(retail,Vector3(x,0,-.46),0.0)
	for point in [Vector3(17.25,0,1.05),Vector3(17.5,0,9.45),Vector3(34.72,0,9.65)]:
		Plant.mount(retail,point)
	game._box(retail,Vector3(22.2,.006,5),Vector3(10.7,.012,2.25),Color("587384"))

func build(owner_game: Node) -> void:
	game=owner_game
	if not campus_mode:
		# Standalone main-menu shop retains its original bounds and entry API.
		_shop_solid(Vector3(26,-.12,3),Vector3(12,.2,10),Color("526b70"))
		_shop_solid(Vector3(26,4,3),Vector3(12,.2,10),Color("e0ddd1"))
		for x in [20.,32.]:_shop_solid(Vector3(x,2,3),Vector3(.2,4,10),Color("a8b8b4"))
		for z in [-2.,8.]:_shop_solid(Vector3(26,2,z),Vector3(12,4,.2),Color("9aadaa"))
	component_fitout=preload("res://scripts/campus/presentation/decor/component_shop_fitout_candidate.gd").new()
	add_child(component_fitout)
	var physical_stations: Dictionary=component_fitout.build(not campus_mode)
	var physical_ready: bool=component_fitout.activation_contract_valid(not campus_mode)
	if physical_ready: component_counters.append(physical_stations.shop)
	if physical_ready and not campus_mode:physical_stations.trade.position=Vector3(30,0,5)
	if not physical_ready:component_fitout.queue_free();component_fitout=null
	for row in [[Vector3(22,0,1),"Electronics Store","shop"],[Vector3(30,0,5),"PLAYER TRADING","trade"]]:
		if physical_ready or (campus_mode and row[2] == "trade"):continue
		var pos: Vector3=row[0]
		_shop_solid(pos+Vector3(0,.55,0),Vector3(2.4,1.1,.7),Color("244e59"))
		var body := StaticBody3D.new();body.collision_layer=4;body.collision_mask=0;body.position=pos+Vector3(0,1.35,0);add_child(body)
		var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size=Vector3(2.4,.5,.2);shape.shape=box;body.add_child(shape)
		body.set_meta("role","shop_station");body.set_meta("page",row[2]);body.set_meta("label",row[1])
		if row[2] == "shop": component_counters.append(body)
		game._box(body,Vector3.ZERO,Vector3(2.4,.5,.08),Color("152e37"))
	for x in ([] if campus_mode else [22.,30.]):
		var light := OmniLight3D.new();light.position=Vector3(x,3.45,3);light.light_energy=.45;light.omni_range=5;light.shadow_enabled=false;add_child(light)

func _build_supply_counter(retail: Node3D, point: Vector3) -> void:
	_shop_solid(point+Vector3(0,.47,0),Vector3(2.45,.94,.84),Color("35495b"),retail)
	_shop_solid(point+Vector3(0,.97,0),Vector3(2.60,.09,1.02),Color("b68e67"),retail)
	game._box(retail,point+Vector3(-.57,1.045,.07),Vector3(.48,.05,.35),Color("527887"))
	game._box(retail,point+Vector3(0,1.05,.10),Vector3(.26,.064,.43),Color("222b3a"))
	game._box(retail,point+Vector3(.53,1.07,.06),Vector3(.46,.09,.19),Color("9a5348"))
	var target := StaticBody3D.new()
	target.position=point+Vector3(0,1.05,.47)
	target.collision_layer=4
	target.collision_mask=0
	target.set_meta("role","shop_station")
	target.set_meta("page","supplies")
	target.set_meta("label","Shop study supplies")
	var hit := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size=Vector3(2.45,1.25,.15)
	hit.shape=shape
	target.add_child(hit)
	retail.add_child(target)

func _build_workshop() -> void:
	workshop = preload("res://scripts/campus/facilities/circuit_studio/interaction_adapter.gd").new()
	add_child(workshop)
	workshop.configure(game, "shop")
	var signage = preload("res://scripts/campus/presentation/entrance_signage.gd")
	signage.mount(self, "INVENTION WORKSHOP", Vector3(26, 2.72, 9.78), PI, Vector2(5.2, .72), 54)
	var diffuser := StandardMaterial3D.new()
	diffuser.albedo_color = Color("fff6e6")
	diffuser.emission_enabled = true
	diffuser.emission = Color("fff1d9")
	diffuser.emission_energy_multiplier = 1.14
	for x in [21.0, 26.0, 31.0]:
		for z in [0.0, 6.0]:
			var fixture := Node3D.new()
			fixture.position=Vector3(x,3.93,z)
			add_child(fixture)
			game._box(fixture, Vector3.ZERO, Vector3(2.2,.09,.66), Color("415469"))
			var panel: MeshInstance3D = game._box(fixture, Vector3(0,-.057,0), Vector3(2.06,.033,.53), Color.WHITE)
			panel.material_override = diffuser
			var lights = preload("res://scripts/campus/presentation/fixture_light.gd")
			var downlight: SpotLight3D=lights.ceiling_omni(fixture,panel.position,1.55,6.5,x!=26.0 and z==6.0)
			downlight.set_meta("ultra_shadow_fixture", x==26.0 and z==0.0)
			downlight.basis=Basis.looking_at(Vector3(0,-1,signf(z-3.0)*.30),Vector3.BACK)
			lights.ceiling_spill(fixture,panel.position-Vector3.UP*.12)
	for z in [-3.755, 9.87]:
		game._box(self, Vector3(26,.58,z), Vector3(19.70,1.15,.034), Color("55728a"))
		game._box(self, Vector3(26,.085,z), Vector3(19.70,.15,.062), Color("344c62"))
	game._box(self, Vector3(35.87,.58,3), Vector3(.034,1.15,13.72), Color("55728a"))
	workshop_decor.build_room()
	var contacts: Array[Transform3D]=[]
	for x in [22.2,25.8,29.4,33.0]:
		contacts.append(Transform3D(Basis.from_scale(Vector3(2.95,1,1.4)),Vector3(x,.022,8.65)))
	contacts.append(Transform3D(Basis.from_scale(Vector3(6.1,1,1.5)),Vector3(30.1,.022,-3.19)))
	for x in [21.2,24.5]:
		contacts.append(Transform3D(Basis.from_scale(Vector3(2.95,1,1.4)),Vector3(x,.022,-2.55)))
	preload("res://scripts/campus/presentation/lighting/interior_shadows.gd").add_contacts(self,contacts)
	for station in [
		[Vector3(22.2, 0, 8.65), "prototype_bench", "CUSTOM CIRCUIT MAKER"],
		[Vector3(25.8, 0, 8.65), "ic_builder", "IC BUILDER"],
		[Vector3(29.4, 0, 8.65), "pcb_builder", "PCB BUILDER"],
		[KIT_BUILDER_POSITION, "components_counter", "COMPONENTS COUNTER"],
	]:
		var position: Vector3 = station[0]
		workshop_decor.build_station(position, station[1], station[2])
		var target := StaticBody3D.new()
		target.position = position + Vector3(0, 1.15, 0)
		target.collision_layer = 4
		target.collision_mask = 0
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.6, .28, 1.03)
		collision.shape = shape
		target.add_child(collision)
		add_child(target)
		if station[1]=="components_counter":
			target.set_meta("role","shop_station")
			target.set_meta("page","counter")
			target.set_meta("label","Components Counter")
		else:workshop.register_station(target, station[1])
	workshop_decor.batch_static_props()

func near_kit_builder(point: Vector3) -> bool:
	return campus_mode and point.distance_to(KIT_BUILDER_POSITION)<3.2 and campus_world.registry.room_contains("shop",point)

func near_component_counter(point: Vector3) -> bool:
	return near_kit_builder(point)

func near_furniture_counter(point: Vector3) -> bool:
	if not is_instance_valid(furniture_counter) or not campus_world.registry.room_contains(STORE_ROOM_ID, point):
		return false
	var local := furniture_counter.to_local(point)
	var nearest := Vector3(clampf(local.x, -1.45, 1.45), 0, 0)
	return local.distance_to(nearest) < 3.2

func close_furniture_shop() -> bool:
	return is_instance_valid(furniture_panel) and furniture_panel.close()

func near_components_store(point: Vector3) -> bool:
	for counter in component_counters:
		if not is_instance_valid(counter):continue
		var local := counter.to_local(point)
		var nearest := Vector3(clampf(local.x,-1.49,1.49),clampf(local.y,0.0,1.05),clampf(local.z,-.45,.45))
		if local.distance_to(nearest)<3.2:return true
	return false
func enter() -> void:
	if active:return
	# Match the host's online proximity policy before changing any local
	# gameplay state. Otherwise a denied teleport leaves the client desynced.
	if game.session.online and game.session.campus_enabled and game.player.global_position.distance_to(Vector3(13,0,-18))>8.0:
		game.ui.log_message("Visit the campus entrance before opening the menu shop in multiplayer.")
		return
	if not game.hotbar.stow():return
	if game.player.inspecting:game.end_inspection()
	game._stand_from_chair()
	was_in_game=game.front.in_game;return_transform=game.player.global_transform;return_pitch=game.player.pitch_target
	game.session.shop_travel(true)
	active=true;game.player.position=Vector3(26,0,3);game.player.velocity=Vector3.ZERO;game.player.yaw_target=0;game.player.rotation.y=0;game.player.pitch_target=0;game.capture()
func leave() -> void:
	if not active:
		if campus_mode:
			game.player.position=Vector3(14.5,0,3)
			game.player.velocity=Vector3.ZERO
			game.capture()
		return
	game.session.shop_travel(false);active=false;game.player.global_transform=return_transform;game.player.yaw_target=return_transform.basis.get_euler().y;game.player.pitch_target=return_pitch;game.player.velocity=Vector3.ZERO
	if was_in_game:game.capture()
	else:game.front.in_game=false;game.release_mouse();game.front.home()
func interact(target: Node) -> bool:
	if is_instance_valid(workshop) and workshop.interact(target):return true
	if not is_instance_valid(target) or target.get_meta("role","")!="shop_station":return false
	var page := str(target.get_meta("page"))
	if page == "furniture" and target == furniture_counter:
		if not near_furniture_counter(game.player.global_position):
			return false
		if not is_instance_valid(furniture_panel):
			furniture_panel = FurniturePanel.new()
			add_child(furniture_panel)
			furniture_panel.configure(game)
		furniture_panel.open()
		return true
	if page not in ["shop","trade","supplies","counter"]:return false
	if page=="counter":
		var index: int=game.dc_lab.held_board()
		if index>=0 and game.dc_lab.states[index].get("board",{}).get("authority_kit_id","existing_kit")=="":
			game.dc_lab.request(index,{"op":"counter_return"})
			return true
	game.electronics.open(page)
	return true

func _shop_solid(pos: Vector3, size: Vector3, color: Color, parent: Node3D = null) -> void:
	if parent == null:parent=self
	game._box(parent,pos,size,color)
	var body := StaticBody3D.new()
	body.position=pos
	body.collision_layer=1
	body.collision_mask=0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size=size
	collision.shape=shape
	body.add_child(collision)
	parent.add_child(body)
