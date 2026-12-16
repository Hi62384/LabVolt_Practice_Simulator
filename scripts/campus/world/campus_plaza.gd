extends RefCounted
## Ground-level retail wing. Coordinates come from room_registry.json.
## Structural collision is permanent; shop decor is registered with room streaming.
const Signage = preload("res://scripts/campus/presentation/entrance_signage.gd")
const Fixtures = preload("res://scripts/campus/presentation/fixture_light.gd")
const Tiles = preload("res://scripts/campus/performance/lit_tile_batches.gd")
const Plants = preload("res://scripts/campus/presentation/decor/potted_plant.gd")
const FRAME := "29414c"
const STONE := "ddd8ca"
const WOOD := "a68059"
const BRASS := "b9a272"
const GLASS := "80aab0"
const CEILING := "e5e5dc"
const FLOOR := "c0bcb1"

static func build(world: Node3D) -> void:
	var root := Node3D.new()
	root.name="CampusPlaza"
	world.add_child(root)
	var data: Dictionary=world.registry.data.plaza
	var low: Vector3=world.registry.vector(data.concourse_min)
	var high: Vector3=world.registry.vector(data.concourse_max)
	var connector_low: Vector3=world.registry.vector(data.connector_min)
	var connector_high: Vector3=world.registry.vector(data.connector_max)
	var center := (low+high)*.5
	var span := high-low
	var passage := (connector_low+connector_high)*.5
	var passage_size := connector_high-connector_low
	# Workshop and cafeteria walls already enclose the sides of this passage.
	# The floor and ceiling butt up to their slabs without coplanar overlays.
	world.box(root,Vector3(passage.x,-.12,passage.z),Vector3(passage_size.x,.24,passage_size.z),FLOOR)
	world.box(root,Vector3(passage.x,4.15,passage.z),Vector3(passage_size.x,.2,passage_size.z),CEILING)
	world.box(root,Vector3(center.x,-.12,center.z),Vector3(span.x,.24,span.z),FLOOR)
	world.box(root,Vector3(center.x,6.25,center.z),Vector3(span.x,.2,span.z),CEILING)
	# Join the existing exterior walls without covering the passage.
	for limits in [[low.z,connector_low.z],[connector_high.z,high.z]]:
		world._room_wall(root,Vector3(low.x+.1,3.08,(limits[0]+limits[1])*.5),Vector3(.18,6.16,limits[1]-limits[0]),STONE)
	world._room_wall(root,Vector3(low.x+.1,5.12,passage.z),Vector3(.18,2.08,passage_size.z),STONE)
	# Continuous clerestory above the shops, with structural end closures.
	for z in [low.z,high.z]:
		world._room_wall(root,Vector3(center.x,5.12,z),Vector3(span.x,2.08,.18),FRAME)
	world._room_wall(root,Vector3(high.x,5.12,center.z),Vector3(.18,2.08,span.z),FRAME)
	world._room_wall(root,Vector3(high.x,2.04,(low.z-4.0)*.5),Vector3(.18,4.08,-4.0-low.z),STONE)
	_tile_floor(world,root,low,high,connector_low,connector_high)
	_build_furniture_annex(world,root,data)
	_build_gallery(world,root,data)
	# A readable portal on both sides; no floor-standing sign in the travel lane.
	for x in [16.15,35.75]:
		world.box(root,Vector3(x,3.55,passage.z),Vector3(.36,.54,2.96),FRAME,false)
		var label := Signage.mount(root,"CAMPUS PLAZA" if x<20 else "MAIN CAMPUS",Vector3(x+(-.21 if x<20 else .21),3.55,passage.z),-PI/2 if x<20 else PI/2,Vector2(2.75,.38),38)
		label.pixel_size=.005
	for x in [19.0,24.0,29.0,34.0]:
		_fixture(world,root,Vector3(x,3.88,passage.z),2.1,5.5)
		for z in [10.11,12.89]:
			world.box(root,Vector3(x,1.1,z),Vector3(3.7,1.8,.025),"6b8288",false)
			world.box(root,Vector3(x,.10,z),Vector3(3.7,.16,.045),FRAME,false)
	# Atrium ceiling coffers and illuminated skylight-style panels.
	for x in [41.0,51.0,61.0]:
		world.box(root,Vector3(x,5.97,center.z),Vector3(.22,.31,span.z),WOOD,false)
		for z in [-3.0,5.0,13.0,21.0,29.0]:
			_fixture(world,root,Vector3(x,5.91,z),3.4,8.0)
	for z in [low.z+.35,high.z-.35]:
		world.box(root,Vector3(center.x,4.3,z),Vector3(span.x,.14,.45),BRASS,false)
	# Distinct storefront signs use the real registered room numbers and names.
	for room in world.registry.rooms.values():
		if not room.get("plaza",false) or room.get("annex",false): continue
		var door: Vector3=world.registry.vector(room.door)
		var room_center: Vector3=world.registry.vector(room.center)
		var front := (door-room_center).normalized()
		var sign := Signage.mount(root,str(room.title).to_upper(),door+front*.16+Vector3.UP*4.72,atan2(front.x,front.z),Vector2(6.4,.60),44)
		sign.pixel_size=.005
		sign.outline_size=0
	# Four landscaped seating islands between the shop-centre access lanes.
	# All door approaches, the 11.5m spine and the east aisle remain clear.
	for x in [46.0,56.0]:
		for z in [-1.0,24.0]:
			_island(world,root,Vector3(x,0,z))
	# Architectural columns at the west corners, plus wall-mounted directories.
	for z in [-6.8,30.8]:
		world.box(root,Vector3(37.1,3.0,z),Vector3(.55,6,.55),FRAME)
		world.box(root,Vector3(37.1,.34,z),Vector3(.7,.68,.7),STONE)
		var board := Signage.mount(root,"CAMPUS PLAZA  •  P101–P109\nSHOPS & STUDENT SERVICES",Vector3(36.23,2.2,z+(-2 if z>0 else 2)),PI/2,Vector2(3.6,1.2),35)
		board.pixel_size=.005
	# Batch static primitives by physical shop/atrium parent, leaving signs
	# and interaction bodies intact.
	preload("res://scripts/campus/performance/static_panel_batch.gd").new().apply(root,[],true)

static func _build_gallery(world: Node3D,plaza: Node3D,data: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "NorthGallery"
	plaza.add_child(root)
	var low: Vector3 = world.registry.vector(data.gallery_min)
	var high: Vector3 = world.registry.vector(data.gallery_max)
	var center := (low+high)*.5
	var span := high-low
	world.box(root,Vector3(center.x,-.12,center.z),Vector3(span.x,.24,span.z),FLOOR)
	world.box(root,Vector3(center.x,5.7,center.z),Vector3(span.x,.2,span.z),CEILING)
	# P102 and P105 already form the lower parts of two joining walls.
	world._room_wall(root,Vector3(90,2.8,low.z),Vector3(16,5.6,.18),STONE)
	world._room_wall(root,Vector3(74,4.8,low.z),Vector3(16,1.6,.18),FRAME)
	world._room_wall(root,Vector3(low.x,2.8,47.5),Vector3(.18,5.6,11),STONE)
	world._room_wall(root,Vector3(low.x,4.8,37),Vector3(.18,1.6,10),FRAME)
	world._room_wall(root,Vector3(center.x,2.8,high.z),Vector3(span.x,5.6,.18),STONE)
	world._room_wall(root,Vector3(high.x,2.8,center.z),Vector3(.18,5.6,span.z),STONE)
	var stone := []
	var aisle := []
	for x in range(int(low.x),int(high.x)):
		for z in range(int(low.z),int(high.z)):
			var bucket: Array = aisle if x in range(68,72) or z in range(39,43) else stone
			bucket.append(Vector3(x+.5,.012,z+.5))
	Tiles.build(root,stone,Vector3(.98,.008,.98),world.material("d9ceb9"),8.0)
	Tiles.build(root,aisle,Vector3(.98,.008,.98),world.material("9babaa"),8.0)
	for x in [70.0,78.0,86.0,94.0]:
		world.box(root,Vector3(x,5.43,center.z),Vector3(.22,.32,span.z-.24),WOOD,false)
		for z in [32.5,40.5,48.5]:
			_fixture(world,root,Vector3(x,5.37,z),3.0,8.6)
	for at in [Vector3(78,0,36),Vector3(87,0,36),Vector3(78,0,46),Vector3(87,0,46)]:
		_island(world,root,at)
	# Recessed blank bays reserve a regular storefront rhythm for later rooms.
	for x in [71.0,79.0,87.0,95.0]:
		_gallery_bay(world,root,Vector3(x,0,high.z-.145),PI)
	for z in [33.0,41.0,49.0]:
		_gallery_bay(world,root,Vector3(high.x-.145,0,z),-PI/2)
	var sign := Signage.mount(root,"NORTH GALLERY",Vector3(65.79,3.38,30.5),-PI/2,Vector2(2.65,.47),38)
	sign.pixel_size=.004

static func _gallery_bay(world: Node3D,parent: Node3D,at: Vector3,yaw: float) -> void:
	var bay := Node3D.new()
	parent.add_child(bay)
	bay.position = at
	bay.rotation.y = yaw
	world.box(bay,Vector3(0,1.55,0),Vector3(5.4,3.1,.09),"aab4ae",false)
	for x in [-2.73,2.73]:
		world.box(bay,Vector3(x,1.6,.06),Vector3(.13,3.2,.15),FRAME,false)
	for i in range(-6,7):
		world.box(bay,Vector3(float(i)*.36,1.28,.063),Vector3(.075,2.15,.11),"a78765",false)
	world.box(bay,Vector3(0,3.08,.07),Vector3(5.59,.23,.2),FRAME,false)

static func _build_furniture_annex(world: Node3D, root: Node3D, data: Dictionary) -> void:
	# Existing P101 and P102 exterior walls bound most of this passage.
	# Add only the missing end sections, not duplicate coplanar partitions.
	var low: Vector3=world.registry.vector(data.annex_min)
	var high: Vector3=world.registry.vector(data.annex_max)
	var center := (low+high)*.5
	var length := high.x-low.x
	var width := high.z-low.z
	world.box(root,Vector3(center.x,-.12,center.z),Vector3(length,.24,width),FLOOR)
	world.box(root,Vector3(center.x,4.15,center.z),Vector3(length,.2,width),CEILING)
	world._room_wall(root,Vector3((86.0+high.x)*.5,2.04,low.z),Vector3(high.x-86.0,4.08,.16),STONE)
	world._room_wall(root,Vector3((82.0+high.x)*.5,2.04,high.z),Vector3(high.x-82.0,4.08,.16),STONE)
	var tiles: Array=[]
	for x in range(int(low.x),int(high.x)):
		for z in range(int(low.z),int(high.z)):
			tiles.append(Vector3(x+.5,.012,z+.5))
	Tiles.build(root,tiles,Vector3(.98,.008,.98),world.material("91a5a8"),8.0)
	for x in [68.0,73.0,78.0,83.0,86.5]:
		_fixture(world,root,Vector3(x,3.88,center.z),1.8,5.0)
	var portal := Signage.mount(root,"P109  •  FURNITURE SHOP",Vector3(low.x-.16,4.72,center.z),-PI/2,Vector2(2.8,.55),40)
	portal.pixel_size=.004
	portal.outline_size=0
	for x in [73.0,81.0]:
		var guide := Signage.mount(root,"FURNITURE  →",Vector3(x,2.66,low.z+.12),0,Vector2(2.0,.35),32)
		guide.pixel_size=.004

static func _tile_floor(world: Node3D, root: Node3D, low: Vector3, high: Vector3, a: Vector3, b: Vector3) -> void:
	var colors := [[],[],[]]
	for x in range(int(low.x),int(high.x)):
		for z in range(int(low.z),int(high.z)):
			var index := 2 if absf(z+.5-11.5)<2.0 else (1 if (x+z*3)%9==0 else 0)
			colors[index].append(Vector3(x+.5,.012,z+.5))
	for x in range(int(a.x),int(b.x)):
		for z in range(int(a.z),int(b.z)):
			colors[2].append(Vector3(x+.5,.012,z+.5))
	for i in range(colors.size()):
		Tiles.build(root,colors[i],Vector3(.98,.008,.98),world.material(["d3cfc4","bdb9ad","91a5a8"][i]),8.0)

static func _fixture(world: Node3D, root: Node3D, at: Vector3, width: float, reach: float) -> void:
	world.box(root,at,Vector3(width,.12,.86),FRAME,false)
	var light_panel: MeshInstance3D=world.box(root,at-Vector3.UP*.072,Vector3(width-.14,.035,.73),"fff5dd",false)
	var lens: StandardMaterial3D=world.material("fff5dd")
	lens.emission_enabled=true
	lens.emission=Color("fff0d4")
	lens.emission_energy_multiplier=1.25
	light_panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := Fixtures.ceiling_omni(root,at-Vector3.UP*.14,1.35,reach)
	light.distance_fade_enabled=true
	light.distance_fade_begin=28.0
	light.distance_fade_length=10.0

static func _island(world: Node3D, root: Node3D, at: Vector3) -> void:
	var island := Node3D.new()
	island.position=at
	root.add_child(island)
	world.box(island,Vector3(0,.25,0),Vector3(2.8,.5,2.6),STONE)
	world.box(island,Vector3(0,.48,0),Vector3(2.72,.07,2.52),WOOD,false)
	world.box(island,Vector3(0,.62,0),Vector3(1.38,.36,2.0),FRAME)
	world.box(island,Vector3(0,.805,0),Vector3(1.24,.02,1.86),"655442",false)
	# Timber bench slats run beside the planter; plants have no hidden
	# obstacles outside the raised bed.
	for side in [-1.0,1.0]:
		for z in [-.84,-.42,0.0,.42,.84]:
			world.box(island,Vector3(side*1.05,.555,z),Vector3(.58,.075,.39),WOOD,false)
		for z in [-.65,0.0,.65]:
			Plants.mount(island,Vector3(side*.34,.81,z))

static func build_shop(world: Node3D, root: Node3D, room: Dictionary) -> void:
	var interior := Node3D.new()
	interior.name="Storefront"
	var center: Vector3=world.registry.vector(room.center)
	var front: Vector3 = (world.registry.vector(room.door)-center).normalized()
	interior.position=center
	interior.rotation.y=atan2(front.x,front.z)
	root.add_child(interior)
	var size: Vector3=world.registry.vector(room.size)
	var half_width := size.x*.5
	var half_depth := size.z*.5
	var opening := float(room.door_width)
	var accent := str(room.accent)
	world.box(interior,Vector3(0,-.12,0),Vector3(size.x,.24,size.z),FLOOR)
	world._room_wall(interior,Vector3(0,4.15,0),Vector3(size.x,.2,size.z),CEILING)
	world._room_wall(interior,Vector3(0,2.04,-half_depth),Vector3(size.x,4.08,.16),STONE)
	for side in [-1.0,1.0]:
		# Each shared partition belongs to the room on its west side.
		# Do not build coincident wall faces and duplicate colliders.
		var neighbor_x: float=center.x+side*half_width*front.z
		if neighbor_x==36.0 or neighbor_x==66.0 or side*front.z>0:
			world._room_wall(interior,Vector3(side*half_width,2.04,0),Vector3(.16,4.08,size.z),STONE)
		# Shopfront display windows with solid low plinths, real glass
		# collision, slim frames and a permanently open central doorway.
		var width := half_width-opening*.5
		var x: float = side*(opening*.5+width*.5)
		world._room_wall(interior,Vector3(x,.45,half_depth),Vector3(width,.9,.16),accent)
		world._room_wall(interior,Vector3(x,3.54,half_depth),Vector3(width,1.08,.16),FRAME)
		var pane: MeshInstance3D=world.box(interior,Vector3(x,1.98,half_depth),Vector3(width-.12,2.14,.045),GLASS,true)
		var glass := StandardMaterial3D.new()
		glass.albedo_color=Color(.65,.82,.85,.19)
		glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.roughness=.18
		pane.material_override=glass
		pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for edge in [-1.0,1.0]:
			world.box(interior,Vector3(x+edge*(width*.5-.035),1.98,half_depth),Vector3(.07,2.16,.15),FRAME,false)
	world._room_wall(interior,Vector3(0,3.54,half_depth),Vector3(opening,1.08,.16),FRAME)
	for sign_side in [-1.0,1.0]:
		var number := Signage.mount(interior,str(room.number),Vector3(0,3.54,half_depth+sign_side*.14),0.0 if sign_side>0 else PI,Vector2(1.3,.35),36)
		number.pixel_size=.005
	# Functional-looking retail fixtures; generic new shops are physical
	# display spaces, not fabricated purchasing or economy endpoints.
	var decor := Node3D.new()
	decor.name="RetailDisplays"
	interior.add_child(decor)
	# All coordinates are room-local; the central aisle and entry stay free.
	for x in [-3.6,3.6]:
		_shelf(world,decor,Vector3(x,0,-2.4),str(room.shop_style),accent)
		_shelf(world,decor,Vector3(x,0,1.0),str(room.shop_style),accent)
	world.box(decor,Vector3(0,.55,-3.65),Vector3(3.0,1.1,.85),accent)
	world.box(decor,Vector3(0,1.13,-3.65),Vector3(3.15,.10,1.02),WOOD,false)
	world.box(decor,Vector3(.9,1.31,-3.65),Vector3(.47,.30,.15),FRAME,false)
	world.box(decor,Vector3(.9,1.31,-3.56),Vector3(.39,.22,.024),"89a6a6",false)
	for x in [-3.5,3.5]:
		world.box(decor,Vector3(x,.32,3.35),Vector3(1.3,.64,.85),WOOD)
		_stock(world,decor,Vector3(x,.68,3.35),str(room.shop_style),accent,0)
	var back_sign := Signage.mount(decor,str(room.title).to_upper(),Vector3(0,2.65,-4.85),0,Vector2(5.0,.52),40)
	back_sign.pixel_size=.0045
	for x in [-2.7,2.7]:
		_fixture(world,decor,Vector3(x,3.82,0),1.6,5.2)
	world.register_content(str(room.id),decor)

static func _shelf(world: Node3D, parent: Node3D, at: Vector3, style: String, accent: String) -> void:
	var shelf := Node3D.new()
	shelf.position=at
	parent.add_child(shelf)
	# One collision hull, separate real shelves and open product bays.
	var body := StaticBody3D.new()
	body.collision_layer=1
	body.collision_mask=0
	body.position.y=.97
	var hit := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size=Vector3(1.32,1.94,.8)
	hit.shape=shape
	body.add_child(hit)
	shelf.add_child(body)
	world.solid_count+=1
	world.box(shelf,Vector3(0,.97,-.37),Vector3(1.32,1.94,.06),accent,false)
	for x in [-.63,.63]:
		world.box(shelf,Vector3(x,.97,0),Vector3(.06,1.94,.8),accent,false)
	for y in [.23,.75,1.27,1.90]:
		world.box(shelf,Vector3(0,y,0),Vector3(1.26,.07,.8),WOOD,false)
	for row in range(3):
		for col in range(3):
			_stock(world,shelf,Vector3(-.40+.4*col,.265+.52*row,.02),style,accent,row*3+col)

static func _stock(world: Node3D, parent: Node3D, at: Vector3, style: String, accent: String, index: int) -> void:
	var color: String=[accent,"c2a575","6b8795","a66e63","829c79"][index%5]
	match style:
		"books","stationery":
			for i in range(3):
				world.box(parent,at+Vector3((i-1)*.09,.14,0),Vector3(.076,.28-(i%2)*.035,.20),color if i!=1 else "e5d6be",false)
		"market":
			var bottle := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius=.066
			mesh.bottom_radius=.072
			mesh.height=.23
			mesh.radial_segments=10
			bottle.mesh=mesh
			bottle.position=at+Vector3(0,.115,0)
			bottle.material_override=world.material(color)
			parent.add_child(bottle)
			world.box(parent,at+Vector3(0,.25,0),Vector3(.07,.04,.07),FRAME,false)
		"sports":
			var ball := MeshInstance3D.new()
			var mesh := SphereMesh.new()
			mesh.radius=.11
			mesh.height=.22
			mesh.radial_segments=10
			mesh.rings=5
			ball.mesh=mesh
			ball.position=at+Vector3(0,.11,0)
			ball.material_override=world.material(color)
			parent.add_child(ball)
		_:
			world.box(parent,at+Vector3(0,.115,0),Vector3(.26,.23,.23),color,false)
			world.box(parent,at+Vector3(0,.125,.119),Vector3(.15,.10,.009),STONE,false)
