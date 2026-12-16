extends Node3D
## Furnished showroom inside the registered campus shell; no duplicate walls or doors.
const Model = preload("res://scripts/campus/facilities/furniture_store/product_model.gd")
const Fixtures = preload("res://scripts/campus/presentation/fixture_light.gd")
const Catalog = preload("res://scripts/campus/facilities/furniture_store/catalog.gd")
var counter: StaticBody3D
var displays := 0
var built := false

func build() -> void:
	if built: return
	built = true
	# Alternating oak floor strips, painted walls and display bays.
	for i in 20:
		Model.box(self,Vector3(-9.5+float(i),.012,0),Vector3(.985,.024,11.84),["c5ae8b","cfb997","bfa480"][i%3])
	for side in [-1,1]:
		Model.box(self,Vector3(0,1.55,float(side)*5.87),Vector3(19.65,3.1,.065),"e7e0d2")
		Model.box(self,Vector3(0,.075,float(side)*5.81),Vector3(19.65,.15,.09),"856c53")
		for x in [-8.5,-3.5,0.0,4.0,8.7]:
			Model.box(self,Vector3(x,1.52,float(side)*5.80),Vector3(.15,3.04,.10),"b09776")
	# Physical signage stays attached to the wall, never billboards.
	_sign("HARBOR HOME  /  CHECKOUT",Vector3(-5.7,2.47,-5.76),0.0,42)
	_sign("BEDROOM",Vector3(-1.55,2.47,-5.76),0.0,36)
	_sign("STORAGE",Vector3(3.0,2.47,-5.76),0.0,36)
	_sign("LIGHTING & DECOR",Vector3(7.2,2.47,-5.76),0.0,32)
	_sign("STUDY COLLECTION",Vector3(-5.0,2.47,5.76),PI,36)
	_sign("LIVING COLLECTION",Vector3(3.0,2.47,5.76),PI,36)
	# Open circulation spine from the P109 doorway; no props in the approach.
	_show("linen_bed",Vector3(-1.75,0,-3.7))
	_show("oak_nightstand",Vector3(-.65,0,-4.45))
	_show("oak_wardrobe",Vector3(1.15,0,-4.85))
	_show("walnut_bookcase",Vector3(3.0,0,-4.85))
	_show("cream_cabinet",Vector3(4.85,0,-4.65))
	_show("olive_plant",Vector3(6.2,0,-4.55))
	_show("brass_lamp",Vector3(7.5,0,-4.5))
	_show("slate_lamp",Vector3(8.7,0,-4.5))
	_show("oak_desk",Vector3(-6.25,0,4.2),PI)
	_show("sage_chair",Vector3(-6.25,0,3.0),PI)
	_show("studio_desk",Vector3(-2.85,0,4.2),PI)
	_show("slate_chair",Vector3(-2.85,0,3.0),PI)
	_show("sand_rug",Vector3(1.1,0,3.55))
	_show("linen_sofa",Vector3(1.1,0,4.6),PI)
	_show("oak_coffee",Vector3(1.1,0,2.95),PI)
	_show("marine_rug",Vector3(5.4,0,3.55))
	_show("forest_sofa",Vector3(5.4,0,4.6),PI)
	_show("stone_coffee",Vector3(5.4,0,2.95),PI)
	_show("jade_plant",Vector3(7.15,0,4.5))
	_show("oak_lamp",Vector3(8.2,0,4.5))
	_show("clay_armchair",Vector3(7.65,0,1.9),-.2)
	_show("boucle_ottoman",Vector3(6.9,0,1.55))
	_show("brass_mirror",Vector3(8.7,0,-2.8),-.25)
	_show("birch_drawers",Vector3(4.85,0,-3.55))
	_show("cobalt_task_chair",Vector3(-3.7,0,3.15),PI)
	_show("oak_bench",Vector3(0.0,0,-3.65))
	_show("copper_arc",Vector3(7.9,0,3.45),PI)
	# Cashier station with a single interactable, collidable counter.
	var p := Vector3(-5.4,0,-3.8)
	Model.box(self,p+Vector3(0,.52,0),Vector3(2.65,1.04,.94),"6d7f73")
	for i in 12:
		Model.box(self,p+Vector3(-1.22+float(i)*.22,.54,.477),Vector3(.13,.91,.035),"829489")
	Model.box(self,p+Vector3(0,1.075,0),Vector3(2.84,.09,1.09),"d9c3a2")
	Model.box(self,p+Vector3(.76,1.14,-.12),Vector3(.38,.05,.27),"343b3b")
	Model.box(self,p+Vector3(.76,1.31,-.12),Vector3(.42,.28,.075),"303a39")
	Model.box(self,p+Vector3(.76,1.31,-.075),Vector3(.36,.22,.012),"a9cab7")
	Model.box(self,p+Vector3(-.87,1.14,.08),Vector3(.36,.045,.23),"e9e1d2")
	counter=Model.add_collision(self,p+Vector3(0,.56,0),Vector3(2.84,1.12,1.09),5)
	counter.name="FurnitureCounter"
	counter.set_meta("role","furniture_shop")
	counter.set_meta("label","Browse furniture")
	# Wall samples and framed artwork.
	for i in 3:
		var x := 6.6+float(i)*.75
		Model.box(self,Vector3(x,1.55,-5.76),Vector3(.59,.78,.065),"a58a65")
		Model.box(self,Vector3(x,1.55,-5.71),Vector3(.49,.68,.025),["7b9482","c7ae8d","9bada8"][i])
	for x in [-7.5,-2.5,2.5,7.5]:
		for z in [-3.4,3.4]:
			Model.box(self,Vector3(x,3.72,z),Vector3(1.9,.09,.29),"715b45")
			Model.box(self,Vector3(x,3.665,z),Vector3(1.68,.022,.22),"fff0cf")
			var light := Fixtures.ceiling_omni(self,Vector3(x,3.60,z),.75,5.4)
			light.light_color = Color("ffedcc")

func _show(sku: String, at: Vector3, angle := 0.0) -> void:
	var product := Model.make(sku,true)
	product.position=at+Vector3(0,.027,0)
	product.rotation.y=angle
	add_child(product)
	displays+=1

func _sign(title: String, at: Vector3, angle: float, font: int) -> void:
	var label := Label3D.new()
	label.text=title
	label.font_size=font
	label.pixel_size=.006
	label.outline_size=0
	label.modulate=Color("40584e")
	label.position=at
	label.rotation.y=angle
	label.double_sided=false
	add_child(label)
