extends RefCounted
## One authoritative SKU catalog for the counter, dorm inventory and geometry.
const ROOM_ID := "furniture_store"
const COUNTER_POSITION := Vector3(92.6,0,5.7)
const MAX_OWNED := 64
const MAX_PER_SKU := 16
const MAX_ORDER := 10
const CATEGORIES := ["Bedroom","Study","Storage","Living","Decor","Lighting"]
const ITEMS := {
	"linen_bed":{"name":"Linen platform bed","category":"Bedroom","kind":"bed","price":155,"base":"b79c77","accent":"d3d0bd"},
	"midnight_bed":{"name":"Midnight bed","category":"Bedroom","kind":"bed","price":175,"base":"514942","accent":"647d9c"},
	"sage_bed":{"name":"Sage upholstered bed","category":"Bedroom","kind":"bed","price":195,"base":"957d60","accent":"8ba294"},
	"oak_nightstand":{"name":"Oak nightstand","category":"Bedroom","kind":"bedside","price":38,"base":"ba966c","accent":"e3d7c3"},
	"walnut_nightstand":{"name":"Walnut nightstand","category":"Bedroom","kind":"bedside","price":49,"base":"72513d","accent":"bd9b75"},
	"cloud_nightstand":{"name":"Cloud nightstand","category":"Bedroom","kind":"bedside","price":42,"base":"e4e2dc","accent":"8b9b9d"},
	"oak_desk":{"name":"Oak writing desk","category":"Study","kind":"study_desk","price":95,"base":"b49369","accent":"334a54"},
	"studio_desk":{"name":"Studio desk","category":"Study","kind":"study_desk","price":118,"base":"e1dfd6","accent":"748e91"},
	"walnut_desk":{"name":"Walnut executive desk","category":"Study","kind":"study_desk","price":135,"base":"77523c","accent":"ad8b58"},
	"sage_chair":{"name":"Sage study chair","category":"Study","kind":"study_chair","price":45,"base":"b49a76","accent":"829d8c"},
	"slate_chair":{"name":"Slate task chair","category":"Study","kind":"study_chair","price":60,"base":"414c54","accent":"667b8e"},
	"linen_chair":{"name":"Linen desk chair","category":"Study","kind":"study_chair","price":52,"base":"ae8e69","accent":"ddd2bc"},
	"oak_wardrobe":{"name":"Oak wardrobe","category":"Storage","kind":"wardrobe","price":165,"base":"b09371","accent":"d2ae7e"},
	"white_wardrobe":{"name":"White wardrobe","category":"Storage","kind":"wardrobe","price":155,"base":"e8e3d8","accent":"a8b0a9"},
	"walnut_wardrobe":{"name":"Walnut wardrobe","category":"Storage","kind":"wardrobe","price":185,"base":"72513d","accent":"b89463"},
	"oak_cabinet":{"name":"Oak sideboard","category":"Storage","kind":"storage_cabinet","price":78,"base":"b7956a","accent":"e2c597"},
	"slate_cabinet":{"name":"Slate cabinet","category":"Storage","kind":"storage_cabinet","price":88,"base":"455764","accent":"8a9da1"},
	"cream_cabinet":{"name":"Cream credenza","category":"Storage","kind":"storage_cabinet","price":85,"base":"e0d8c9","accent":"b49c7e"},
	"oak_bookcase":{"name":"Oak bookcase","category":"Storage","kind":"bookcase","price":92,"base":"b28f69","accent":"d4be95"},
	"walnut_bookcase":{"name":"Walnut bookcase","category":"Storage","kind":"bookcase","price":112,"base":"785944","accent":"d0a978"},
	"sage_bookcase":{"name":"Sage bookcase","category":"Storage","kind":"bookcase","price":98,"base":"789388","accent":"dbcdb0"},
	"linen_sofa":{"name":"Linen loveseat","category":"Living","kind":"sofa","price":210,"base":"ab987e","accent":"dfd1bc"},
	"forest_sofa":{"name":"Forest loveseat","category":"Living","kind":"sofa","price":225,"base":"765e46","accent":"577969"},
	"blue_sofa":{"name":"Harbor blue loveseat","category":"Living","kind":"sofa","price":230,"base":"4a4f55","accent":"647e97"},
	"oak_coffee":{"name":"Oak coffee table","category":"Living","kind":"coffee_table","price":65,"base":"b48d60","accent":"493d33"},
	"stone_coffee":{"name":"Stone coffee table","category":"Living","kind":"coffee_table","price":79,"base":"dad6ce","accent":"394d56"},
	"walnut_coffee":{"name":"Walnut coffee table","category":"Living","kind":"coffee_table","price":85,"base":"78543d","accent":"bfa77d"},
	"sand_rug":{"name":"Sand woven rug","category":"Decor","kind":"rug","price":32,"base":"d5c3a6","accent":"967b61"},
	"marine_rug":{"name":"Marine woven rug","category":"Decor","kind":"rug","price":38,"base":"527386","accent":"d2dedb"},
	"terracotta_rug":{"name":"Terracotta woven rug","category":"Decor","kind":"rug","price":36,"base":"b97559","accent":"e0c4a0"},
	"olive_plant":{"name":"Olive planter","category":"Decor","kind":"plant","price":24,"base":"b29b81","accent":"71866a"},
	"jade_plant":{"name":"Jade planter","category":"Decor","kind":"plant","price":26,"base":"d2d5c5","accent":"4c775e"},
	"fern_plant":{"name":"Fern planter","category":"Decor","kind":"plant","price":28,"base":"a97760","accent":"7ca16f"},
	"brass_lamp":{"name":"Brass floor lamp","category":"Lighting","kind":"floor_lamp","price":54,"base":"bb9b60","accent":"f2dec0"},
	"slate_lamp":{"name":"Slate floor lamp","category":"Lighting","kind":"floor_lamp","price":48,"base":"43505a","accent":"e1e2da"},
	"oak_lamp":{"name":"Oak floor lamp","category":"Lighting","kind":"floor_lamp","price":58,"base":"a88761","accent":"f0d7b2"},
	"clay_armchair":{"name":"Clay lounge chair","category":"Living","kind":"armchair","price":110,"base":"946f52","accent":"b9735f"},
	"moss_armchair":{"name":"Moss lounge chair","category":"Living","kind":"armchair","price":118,"base":"836b50","accent":"718b6c"},
	"oat_armchair":{"name":"Oat lounge chair","category":"Living","kind":"armchair","price":105,"base":"ad8c62","accent":"d9c3a4"},
	"brick_ottoman":{"name":"Brick round ottoman","category":"Living","kind":"ottoman","price":59,"base":"71604c","accent":"a96960"},
	"teal_ottoman":{"name":"Teal round ottoman","category":"Living","kind":"ottoman","price":62,"base":"4f5755","accent":"567c7c"},
	"boucle_ottoman":{"name":"Oat bouclé ottoman","category":"Living","kind":"ottoman","price":66,"base":"b2906e","accent":"e3d4bc"},
	"oak_bench":{"name":"Oak entry bench","category":"Living","kind":"bench","price":72,"base":"af865d","accent":"c6a480"},
	"black_bench":{"name":"Black entry bench","category":"Living","kind":"bench","price":75,"base":"3e4b4b","accent":"7f8a84"},
	"walnut_bench":{"name":"Walnut entry bench","category":"Living","kind":"bench","price":84,"base":"71513d","accent":"a17b58"},
	"birch_drawers":{"name":"Birch tall dresser","category":"Storage","kind":"dresser","price":104,"base":"ccae87","accent":"ebd8ae"},
	"moss_drawers":{"name":"Moss tall dresser","category":"Storage","kind":"dresser","price":114,"base":"5e7868","accent":"8b9d83"},
	"ash_drawers":{"name":"Charcoal tall dresser","category":"Storage","kind":"dresser","price":118,"base":"43494a","accent":"6c7777"},
	"brass_mirror":{"name":"Brass standing mirror","category":"Decor","kind":"standing_mirror","price":68,"base":"ad9257","accent":"b8ccce"},
	"wood_mirror":{"name":"Walnut standing mirror","category":"Decor","kind":"standing_mirror","price":74,"base":"70513e","accent":"b8c4c8"},
	"chalk_mirror":{"name":"Chalk standing mirror","category":"Decor","kind":"standing_mirror","price":66,"base":"e1d9c6","accent":"c2d1d3"},
	"copper_arc":{"name":"Copper arc lamp","category":"Lighting","kind":"arc_lamp","price":86,"base":"a47251","accent":"efceab"},
	"ink_arc":{"name":"Ink arc lamp","category":"Lighting","kind":"arc_lamp","price":82,"base":"425058","accent":"e3d6bc"},
	"brass_arc":{"name":"Brass arc lamp","category":"Lighting","kind":"arc_lamp","price":95,"base":"bba177","accent":"ebe0c7"},
	"cobalt_task_chair":{"name":"Cobalt rolling chair","category":"Study","kind":"rolling_chair","price":82,"base":"4a545a","accent":"648da6"},
	"rust_task_chair":{"name":"Rust rolling chair","category":"Study","kind":"rolling_chair","price":78,"base":"625752","accent":"b27865"},
	"pebble_task_chair":{"name":"Pebble rolling chair","category":"Study","kind":"rolling_chair","price":79,"base":"637270","accent":"bfc4b7"}
}

static func product(sku: String) -> Dictionary:
	return ITEMS.get(sku,{}).duplicate(true)

static func browse(category: String = "", query: String = "") -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var needle := query.strip_edges().to_lower()
	for sku in ITEMS:
		var row := product(sku)
		if not category.is_empty() and row.category != category: continue
		if not needle.is_empty() and not (str(row.name)+" "+str(row.category)+" "+str(row.kind).replace("_"," ")).to_lower().contains(needle): continue
		row.sku = sku
		rows.append(row)
	return rows

static func total(owned: Dictionary) -> int:
	var count := 0
	for amount in owned.values(): count += int(amount)
	return count

static func valid_owned(owned: Variant) -> bool:
	if not owned is Dictionary or owned.size() > ITEMS.size(): return false
	var count := 0
	for sku in owned:
		if not sku is String or not ITEMS.has(sku): return false
		var amount: Variant = owned[sku]
		if not (amount is int or amount is float) or not is_finite(float(amount)) or float(amount) != floor(float(amount)) or amount < 1 or amount > MAX_PER_SKU: return false
		count += int(amount)
	return count <= MAX_OWNED

static func instance_id(sku: String, ordinal: int) -> String:
	return "furn:%s:%d" % [sku,ordinal]

static func instance_product(id: String) -> Dictionary:
	var pieces := id.split(":")
	if pieces.size()!=3 or pieces[0]!="furn" or not ITEMS.has(pieces[1]) or not pieces[2].is_valid_int(): return {}
	var ordinal := int(pieces[2])
	if ordinal<1 or ordinal>MAX_PER_SKU or pieces[2]!=str(ordinal): return {}
	var row := product(pieces[1])
	row.sku=pieces[1]
	row.ordinal=ordinal
	return row

static func owned_kind(dorm: Dictionary, id: String) -> String:
	var row := instance_product(id)
	if row.is_empty() or int(dorm.get("furnishings",{}).get(row.sku,0)) < int(row.ordinal): return ""
	return str(row.kind)

static func options(dorm: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var owned: Dictionary = dorm.get("furnishings",{})
	for sku in ITEMS:
		var row := product(sku)
		for ordinal in range(1,int(owned.get(sku,0))+1):
			result.append({"id":instance_id(sku,ordinal),"kind":row.kind,"name":"%s · %d" % [row.name,ordinal]})
	return result

static func near_counter(point: Vector3) -> bool:
	return absf(point.y-COUNTER_POSITION.y)<1.7 and Vector2(point.x-COUNTER_POSITION.x,point.z-COUNTER_POSITION.z).length()<=4.0
