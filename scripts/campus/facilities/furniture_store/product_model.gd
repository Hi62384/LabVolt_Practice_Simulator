extends RefCounted
## Shared low-poly product meshes for showroom, product preview and dorms.
const Catalog = preload("res://scripts/campus/facilities/furniture_store/catalog.gd")
const Rules = preload("res://scripts/campus/dorms/customization/placement_rules.gd")
static var _materials := {}

static func _material(hex: String) -> StandardMaterial3D:
	if not _materials.has(hex):
		var material := StandardMaterial3D.new()
		material.albedo_color=Color(hex)
		material.roughness=.76
		_materials[hex]=material
	return _materials[hex]

static func _piece(parent: Node3D, mesh: PrimitiveMesh, p: Vector3, hex: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh=mesh
	part.position=p
	part.material_override=_material(hex)
	parent.add_child(part)
	return part

static func box(parent: Node3D,p: Vector3,s: Vector3,hex: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size=s
	return _piece(parent,mesh,p,hex)

static func _cylinder(parent: Node3D,p: Vector3,r: float,h: float,hex: String,top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius=r
	mesh.top_radius=r if top<0 else top
	mesh.height=h
	mesh.radial_segments=16
	return _piece(parent,mesh,p,hex)

static func _legs(parent: Node3D,w: float,d: float,h: float,hex: String) -> void:
	for x in [-w*.5,w*.5]:
		for z in [-d*.5,d*.5]:
			box(parent,Vector3(x,h*.5,z),Vector3(.065,h,.065),hex)

static func _cabinet(parent: Node3D,w: float,d: float,h: float,wood: String,accent: String,doors: int) -> void:
	_legs(parent,w-.15,d-.15,.12,wood)
	box(parent,Vector3(0,h*.5+.1,0),Vector3(w,h-.1,d-.06),wood)
	for i in doors:
		var x := -w*.5+(float(i)+.5)*w/doors
		box(parent,Vector3(x,h*.5+.1,d*.5-.012),Vector3(w/doors-.025,h-.17,.045),accent)
		box(parent,Vector3(x+w/doors*.30,h*.6,d*.5+.025),Vector3(.027,.12,.04),"a99269")
	box(parent,Vector3(0,h+.065,0),Vector3(w+.025,.055,d),wood)

static func make(sku: String, solid := false) -> Node3D:
	var root := Node3D.new()
	var row := Catalog.product(sku)
	if row.is_empty(): return root
	root.name=sku
	var wood: String=row.base
	var accent: String=row.accent
	var kind: String=row.kind
	var height := 1.0
	match kind:
		"bed":
			_legs(root,1.02,1.93,.23,wood)
			box(root,Vector3(0,.29,0),Vector3(1.17,.17,2.10),wood)
			box(root,Vector3(0,.48,0),Vector3(1.12,.22,2.02),"eee7db")
			box(root,Vector3(0,.63,.27),Vector3(1.13,.12,1.47),accent)
			box(root,Vector3(0,.70,-.72),Vector3(.83,.16,.40),"faf4e7")
			box(root,Vector3(0,.58,-1.01),Vector3(1.19,.90,.10),wood)
			height=.72
		"bedside":
			_cabinet(root,.51,.48,.58,wood,accent,1)
			height=.65
		"study_desk":
			_legs(root,2.04,.81,.72,accent)
			box(root,Vector3(0,.75,0),Vector3(2.31,.075,1.06),wood)
			box(root,Vector3(.77,.58,-.20),Vector3(.54,.26,.55),wood)
			box(root,Vector3(.77,.59,.09),Vector3(.52,.13,.045),accent)
			height=.79
		"study_chair":
			_legs(root,.42,.40,.44,wood)
			box(root,Vector3(0,.47,0),Vector3(.53,.12,.51),accent)
			for x in [-.21,.21]:
				box(root,Vector3(x,.70,-.22),Vector3(.045,.50,.045),wood)
			box(root,Vector3(0,.87,-.22),Vector3(.51,.29,.09),accent)
			height=.99
		"wardrobe":
			_cabinet(root,1.30,.95,2.04,wood,accent,2)
			height=2.13
		"storage_cabinet":
			_cabinet(root,.96,.54,.77,wood,accent,2)
			height=.86
		"bookcase":
			for x in [-.61,.61]:
				box(root,Vector3(x,.94,0),Vector3(.06,1.88,.43),wood)
			box(root,Vector3(0,.94,-.19),Vector3(1.19,1.87,.045),accent)
			for y in [.09,.52,.95,1.38,1.85]:
				box(root,Vector3(0,y,0),Vector3(1.24,.055,.43),wood)
			height=1.9
		"sofa":
			_legs(root,1.49,.67,.15,wood)
			box(root,Vector3(0,.28,0),Vector3(1.79,.27,.89),accent)
			for x in [-.39,.39]:
				box(root,Vector3(x,.47,.05),Vector3(.75,.17,.69),accent)
				box(root,Vector3(x,.74,-.32),Vector3(.75,.49,.20),accent)
			for x in [-.81,.81]:
				box(root,Vector3(x,.56,0),Vector3(.17,.52,.89),accent)
			height=.94
		"coffee_table":
			_legs(root,1.06,.45,.42,accent)
			box(root,Vector3(0,.44,0),Vector3(1.26,.065,.65),wood)
			height=.48
		"rug":
			box(root,Vector3(0,.016,0),Vector3(1.66,.025,2.06),wood)
			box(root,Vector3(0,.033,0),Vector3(1.48,.009,1.87),accent)
			box(root,Vector3(0,.041,0),Vector3(1.34,.008,1.71),wood)
			for z in [-.77,.77]:
				box(root,Vector3(0,.047,z),Vector3(1.30,.005,.035),accent)
		"plant":
			_cylinder(root,Vector3(0,.17,0),.15,.34,wood,.21)
			_cylinder(root,Vector3(0,.34,0),.18,.025,"554b37")
			for i in 7:
				var angle := float(i)*TAU/7.0
				var leaf := SphereMesh.new()
				leaf.radius=.12
				leaf.height=.42
				leaf.radial_segments=8
				leaf.rings=4
				var part := _piece(root,leaf,Vector3(cos(angle)*.10,.55+float(i%2)*.12,sin(angle)*.10),accent)
				part.rotation=Vector3(sin(angle)*.6,0,-cos(angle)*.6)
			height=.82
		"floor_lamp":
			_cylinder(root,Vector3(0,.035,0),.19,.07,wood)
			_cylinder(root,Vector3(0,.72,0),.028,1.4,wood)
			_cylinder(root,Vector3(0,1.48,0),.22,.31,accent,.15)
			height=1.64
		"armchair":
			_legs(root,.68,.67,.14,wood)
			box(root,Vector3(0,.30,.02),Vector3(.71,.33,.74),accent)
			box(root,Vector3(0,.72,-.31),Vector3(.70,.52,.21),accent)
			box(root,Vector3(0,.47,.07),Vector3(.61,.105,.65),accent)
			for x in [-.367,.367]:
				box(root,Vector3(x,.52,0),Vector3(.125,.49,.82),accent)
			height=.98
		"ottoman":
			_cylinder(root,Vector3(0,.065,0),.31,.13,wood)
			_cylinder(root,Vector3(0,.28,0),.35,.34,accent)
			_cylinder(root,Vector3(0,.463,0),.34,.035,accent,.31)
			height=.49
		"bench":
			_legs(root,1.16,.33,.39,wood)
			for z in [-.14,-.045,.05,.145]:
				box(root,Vector3(0,.43,z),Vector3(1.36,.08,.083),accent)
			box(root,Vector3(0,.255,0),Vector3(1.18,.056,.06),wood)
			height=.48
		"dresser":
			_legs(root,.64,.36,.10,wood)
			box(root,Vector3(0,.65,0),Vector3(.81,1.12,.46),wood)
			box(root,Vector3(0,1.23,0),Vector3(.84,.048,.53),wood)
			for index in 4:
				var y := .28 + float(index)*.25
				box(root,Vector3(0,y,.24),Vector3(.76,.23,.042),accent)
				box(root,Vector3(0,y+.028,.269),Vector3(.21,.026,.027),"bfa678")
			height=1.26
		"standing_mirror":
			box(root,Vector3(0,.033,0),Vector3(.6,.067,.39),wood)
			box(root,Vector3(0,.89,-.08),Vector3(.59,1.64,.068),wood)
			box(root,Vector3(0,.89,-.036),Vector3(.515,1.55,.019),accent)
			box(root,Vector3(-.16,1.19,-.023),Vector3(.035,.78,.006),"e3eff0").rotation.z=-.16
			height=1.71
		"arc_lamp":
			_cylinder(root,Vector3(-.23,.041,0),.22,.082,wood)
			_cylinder(root,Vector3(-.23,.73,0),.023,1.40,wood)
			box(root,Vector3(-.14,1.46,0),Vector3(.25,.045,.045),wood).rotation.z=.38
			box(root,Vector3(.05,1.53,0),Vector3(.25,.045,.045),wood)
			_cylinder(root,Vector3(.21,1.40,0),.175,.25,accent,.14)
			height=1.55
		"rolling_chair":
			_cylinder(root,Vector3(0,.24,0),.056,.39,wood)
			for leg in 5:
				var angle := float(leg)*TAU/5.0
				var axis := Vector3(sin(angle),0,cos(angle))
				box(root,axis*.156+Vector3.UP*.088,Vector3(.04,.044,.32),wood).rotation.y=angle
				_cylinder(root,axis*.31+Vector3.UP*.046,.039,.045,"303a3f")
			box(root,Vector3(0,.49,.02),Vector3(.53,.14,.53),accent)
			box(root,Vector3(0,.76,-.23),Vector3(.055,.38,.05),wood)
			box(root,Vector3(0,.84,-.23),Vector3(.49,.41,.13),accent)
			height=1.05
	if solid and kind not in Rules.NON_SOLID:
		var size: Vector2=Rules.FOOTPRINTS[kind]
		add_collision(root,Vector3(0,height*.5,0),Vector3(size.x,height,size.y))
	return root

static func add_collision(parent: Node3D,p: Vector3,s: Vector3,layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position=p
	body.collision_layer=layer
	body.collision_mask=0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size=s
	collision.shape=shape
	body.add_child(collision)
	parent.add_child(body)
	return body
