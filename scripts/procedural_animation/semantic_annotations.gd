extends RefCounted
## Semantic annotations contain either text and an optional unit caption, or
## an actual named numeric quantity. Unit aliases never create model values.
## Symbols preserve case and prefixes; no implicit conversion or guessed law.
const SYMBOLS:=["C","A","V","Ω","W","J","N","Pa","Hz","F","H","Wb","T","S","K","°C","°F","s","ms","min","h","m","cm","mm","km","kg","g","mg","mol","cd","rad","deg","°","L","mL","m/s","m/s²","m/s^2","m²","m^2","m³","m^3","kHz","MHz","GHz","mA","µA","uA","mV","kV","µC","uC","nC","pC","kΩ","MΩ","mF","µF","uF","nF","pF","mH","µH","uH","kW","kWh","%","rpm","dB","eV"]
const WORDS:={"coulomb":"C","coulombs":"C","ampere":"A","amperes":"A","amp":"A","amps":"A","volt":"V","volts":"V","ohm":"Ω","ohms":"Ω","watt":"W","watts":"W","joule":"J","joules":"J","newton":"N","newtons":"N","pascal":"Pa","pascals":"Pa","hertz":"Hz","farad":"F","farads":"F","henry":"H","henries":"H","weber":"Wb","webers":"Wb","tesla":"T","teslas":"T","siemens":"S","kelvin":"K","kelvins":"K","degree celsius":"°C","degrees celsius":"°C","degree fahrenheit":"°F","degrees fahrenheit":"°F","second":"s","seconds":"s","millisecond":"ms","milliseconds":"ms","minute":"min","minutes":"min","hour":"h","hours":"h","meter":"m","meters":"m","metre":"m","metres":"m","centimeter":"cm","centimeters":"cm","centimetre":"cm","centimetres":"cm","millimeter":"mm","millimeters":"mm","millimetre":"mm","millimetres":"mm","kilometer":"km","kilometers":"km","kilometre":"km","kilometres":"km","kilogram":"kg","kilograms":"kg","gram":"g","grams":"g","milligram":"mg","milligrams":"mg","mole":"mol","moles":"mol","candela":"cd","candelas":"cd","radian":"rad","radians":"rad","degree":"deg","degrees":"deg","liter":"L","liters":"L","litre":"L","litres":"L","milliliter":"mL","milliliters":"mL","millilitre":"mL","millilitres":"mL","meters per second":"m/s","metres per second":"m/s","percent":"%","percentage":"%","kilohertz":"kHz","megahertz":"MHz","gigahertz":"GHz","milliampere":"mA","milliamperes":"mA","microampere":"µA","microamperes":"µA","millivolt":"mV","millivolts":"mV","kilovolt":"kV","kilovolts":"kV","microcoulomb":"µC","microcoulombs":"µC","nanocoulomb":"nC","nanocoulombs":"nC","kilowatt":"kW","kilowatts":"kW","electronvolt":"eV","electronvolts":"eV"}

static func unit_symbol(value: Variant) -> String:
	if not value is String:return ""
	var clean:=str(value).strip_edges()
	if clean in SYMBOLS:
		return str({"uA":"µA","uC":"µC","uF":"µF","uH":"µH","m/s^2":"m/s²","m^2":"m²","m^3":"m³","°":"deg"}.get(clean,clean))
	return str(WORDS.get(clean.to_lower().replace("_"," "),""))

static func units_equal(first: String,second: String) -> bool:
	if first.strip_edges()==second.strip_edges():return true
	var symbol:=unit_symbol(first)
	return not symbol.is_empty() and symbol==unit_symbol(second)

static func declared(model: Variant,name: Variant) -> bool:
	if not model is Dictionary or not name is String:return false
	for section in ["parameters","derived"]:
		if model.get(section,{}) is Dictionary and model.get(section,{}).has(name):return true
	return false

static func model_unit(model: Variant,name: String) -> String:
	if not model is Dictionary or not model.get("derived",{}) is Dictionary:return ""
	var definition: Variant=model.get("derived",{}).get(name,{})
	return str(definition.unit) if definition is Dictionary and definition.get("unit") is String else ""

static func normalize(label: Dictionary,model: Variant,field: String,changes: Array) -> void:
	var before:=label.duplicate(true)
	for property in ["quantity","unit"]:
		if label.has(property) and (label[property]==null or (label[property] is String and str(label[property]).strip_edges().is_empty())):label.erase(property)
	if label.get("quantity") is String:
		var name: String=label.quantity
		var unit: Variant=label.get("unit","")
		if declared(model,name):
			var expected:=model_unit(model,name)
			if not expected.is_empty() and unit is String and (unit.is_empty() or units_equal(unit,expected)):label.unit=expected
		elif unit is String:
			var symbol:=unit_symbol(name)
			if (not symbol.is_empty() and (unit.is_empty() or units_equal(name,unit))) or (not unit.is_empty() and name.strip_edges()==unit.strip_edges()):
				label.erase("quantity")
				label.unit=unit if not unit.is_empty() else symbol
				changes.append({"field":field,"kind":"unit_only_annotation","before":before,"after":label.duplicate(true),"reason":"Retain the unit as descriptive text, not an invented numerical value."})
				return
	if JSON.stringify(before)!=JSON.stringify(label):
		changes.append({"field":field,"kind":"annotation_metadata_normalization","before":before,"after":label.duplicate(true)})

## Preflight before renderer bindings exist. Batch the exact failing fields.
static func preflight(beats: Array,model: Dictionary) -> Array:
	var issues: Array=[]
	for i in beats.size():
		var annotations: Array=beats[i].get("annotations",[])
		for j in mini(annotations.size(),3):
			var label: Variant=annotations[j]
			if not label is Dictionary:continue
			var field: String="beats[%d].annotations[%d]"%[i,j]
			var unit: Variant=label.get("unit","")
			if not unit is String or unit.length()>16 or "\n" in unit:
				issues.append({"code":"invalid_annotation_unit","field":field+".unit","message":"Unit must be a short display string (at most 16 characters)."})
				continue
			if not label.has("quantity"):continue
			var quantity: Variant=label.quantity
			if not quantity is String or quantity.is_empty():
				issues.append({"code":"invalid_annotation_quantity","field":field+".quantity","message":"Readout needs an exact declared model name, or omit quantity for a text caption."})
				continue
			if not declared(model,quantity):
				var symbol:=unit_symbol(quantity)
				if not symbol.is_empty() and not unit.is_empty() and not units_equal(quantity,unit):
					issues.append({"code":"annotation_unit_conflict","field":field+".unit","message":"Unit '"+str(unit)+"' conflicts with '"+str(quantity)+"'. Use the matching unit or omit it."})
				else:
					issues.append({"code":"undefined_annotation_quantity","field":field+".quantity","message":"Unknown readout quantity '"+str(quantity).left(80)+"'. Use an exact declared model parameter/derived name, or omit quantity and retain the text/unit. Do not invent a measurement."})
				continue
			var expected:=model_unit(model,quantity)
			if not expected.is_empty() and unit!=expected:
				issues.append({"code":"annotation_unit_conflict","field":field+".unit","message":"Readout unit must match declared model unit '"+expected.left(24)+"'; no implicit unit conversion."})
	return issues

static func unit_caption(label: Dictionary) -> String:
	if label.has("quantity"):return ""
	var unit: Variant=label.get("unit","")
	if not unit is String or unit.is_empty():return ""
	var caption:=str(label.get("text","")).strip_edges()
	if caption==unit or caption.ends_with("("+unit+")") or caption=="Unit: "+unit:return ""
	return "Unit: "+unit
