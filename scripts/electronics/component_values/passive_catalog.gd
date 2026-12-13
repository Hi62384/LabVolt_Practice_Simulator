extends RefCounted
## Fixed educational variants: deterministic IDs independent of presentation.
## Legacy IDs and their configuration families are intentionally untouched.
const E12 := [10,12,15,18,22,27,33,39,47,56,68,82]
const Values = preload("res://scripts/electronics/component_values/values.gd")
static var _entries: Dictionary = {}

static func entries() -> Dictionary:
	if _entries.is_empty():
		_series("resistor","R","Ω","Resistor",1.0,1e8,-1,7)
		_series("ceramic","C","F","Ceramic capacitor",1e-12,1e-7,-13,-8)
		_series("film","C","F","Film capacitor",1e-9,1.0,-10,-1)
		_series("electrolytic","polar_cap","F","Electrolytic capacitor",1e-6,.1,-7,-2)
		_series("bipolar","C","F","Non-polar electrolytic capacitor",1e-6,.001,-7,-4)
		_series("supercap","polar_cap","F","Supercapacitor",.1,10.0,-2,0)
		_series("rf_inductor","L","H","RF inductor",1e-9,1e-5,-10,-6)
		_series("choke","L","H","Inductor / choke",1e-5,100.0,-6,1)
	return _entries.duplicate(true)

static func _series(family: String, kind: String, unit: String, label: String, minimum: float, maximum: float, first_exponent: int, last_exponent: int) -> void:
	for exponent in range(first_exponent,last_exponent+1):
		for digits in E12:
			var encoded := "%de%d" % [digits,exponent]
			var value := encoded.to_float()
			if value<minimum or value>maximum:continue
			var id := "passive_"+family+"_"+encoded
			var rating := ""
			var price := 3
			var space := 1
			var pins := ["1","2"]
			match family:
				"resistor":
					rating="0.25 W nominal · ideal resistance; no thermal failure"
					price=1
				"ceramic":
					rating="50 V nominal · ideal non-polar capacitance"
					price=2
				"film":
					rating="63 V nominal · ideal non-polar capacitance"
					price=3
				"electrolytic":
					rating=("%s V nominal · polarized; reverse leakage model" % ("6.3" if value>=.022 else "16" if value>=.0047 else "25"))
					price=5 if value>=.0047 else 3
					space=2
				"bipolar":
					rating="25 V nominal · non-polar ideal capacitance"
					price=4
					space=2
				"supercap":
					rating="2.7 V nominal per cell · polarized; ideal storage with reverse leakage (ESR and aging not modeled)"
					price=8 if value<1.0 else 15
					space=3
				"rf_inductor":
					rating="Small-signal RF winding · ideal inductance; parasitics and saturation not modeled"
					price=3
				"choke":
					rating="Small-signal educational choke · ideal inductance; winding loss and saturation not modeled"
					price=5 if value>=1.0 else 3
					space=3 if value>=1.0 else 2
			if kind=="polar_cap":pins=["+","−"]
			_entries[id]={"name":Values.format_value(value,unit)+" "+label,"category":"Basic","kind":kind,"unit":unit,"value":value,"rating":rating,"price":price,"space":space,"rarity":"Common","pins":pins,"passive_family":family,"fixed_catalog_variant":true}
			if kind in ["C","polar_cap"]:
				_entries[id].max_voltage={"ceramic":50.0,"film":63.0,"electrolytic":6.3 if value>=.022 else 16.0 if value>=.0047 else 25.0,"bipolar":25.0,"supercap":2.7}.get(family,25.0)
