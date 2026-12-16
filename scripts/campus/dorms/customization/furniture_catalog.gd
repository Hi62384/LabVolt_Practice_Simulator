extends RefCounted

const ITEMS := {
	"accent_rug": {
		"name": "Woven Accent Rug", "description": "A terracotta runner with a woven border.",
		"price": 18, "footprint": Vector2(1.0, 1.8), "height": 0.03,
	},
	"oak_end_table": {
		"name": "Oak End Table", "description": "An open-frame table with a lower shelf.",
		"price": 28, "footprint": Vector2(0.65, 0.55), "height": 0.56,
	},
	"reading_lamp": {
		"name": "Reading Floor Lamp", "description": "A floor lamp with a linen shade and brass stem.",
		"price": 34, "footprint": Vector2(0.46, 0.46), "height": 1.55,
	},
	"low_bookcase": {
		"name": "Low Bookcase", "description": "A walnut bookcase with two open shelves.",
		"price": 52, "footprint": Vector2(1.1, 0.4), "height": 0.88,
	},
}

static func valid_owned(value: Variant) -> bool:
	if not value is Array or value.size() > ITEMS.size():
		return false
	var seen := {}
	for sku in value:
		if not sku is String or not ITEMS.has(sku) or seen.has(sku):
			return false
		seen[sku] = true
	return true
