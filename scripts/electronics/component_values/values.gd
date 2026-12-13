extends RefCounted
## Pure purchase preparation. Authority, receipts, balances and persistence stay in ledger.
const PREFIX := "cv1:"
const MAX_STACK := 100000
const MAX_COST := 1000000000
const SCALE := {"":0,"k":3,"M":6,"m":-3,"u":-6,"µ":-6,"μ":-6,"n":-9,"p":-12}
# Bounds are representation/solver limits, not a preferred-value catalog.
const PARAMETERS := {
	"vf":["Forward voltage","V",0.0,1e9], "vz":["Reverse knee","V",1e-12,1e9],
	"ron":["On resistance","Ω",1e-12,1e12], "resistance":["Internal / coil resistance","Ω",1e-12,1e12],
	"vth":["Gate threshold","V",0.0,1e9], "pinch":["Pinch-off voltage","V",-1e9,-1e-12],
	"current":["Rated current","A",1e-12,1e9], "i2t":["Fuse energy integral","A²s",1e-12,1e12],
	"pickup":["Pickup current","A",1e-12,1e9], "release":["Release current","A",0.0,1e9],
	"delay":["Switching delay","s",0.0,1e9], "coil_inductance":["Coil inductance","H",1e-12,1e9],
	"target":["Regulated voltage","V",0.0,1e9], "dropout":["Dropout voltage","V",0.0,1e9],
	"limit":["Current limit","A",1e-12,1e9], "iq":["Quiescent current","A",0.0,1e9],
	"vmin":["Minimum supply","V",0.0,1e9], "vmax":["Maximum supply","V",1e-12,1e9],
	"driver":["Driver resistance","Ω",0.001,1e12],
	"power_rating_w":["Power rating","W",1e-12,100.0],
	"resistance_tolerance":["Resistance tolerance","",1e-12,0.2],
	"capacity_ah":["Battery capacity","Ah",.001,1000.0]
}

static func fail(message: String) -> Dictionary:
	return {"ok":false,"error":message}

static func _decimal(number: String, shift: int = 0) -> String:
	var lower := number.to_lower()
	var exponent := shift
	if "e" in lower:
		var pieces := lower.split("e")
		exponent += int(pieces[1]); lower = pieces[0]
	var negative := lower.begins_with("-")
	lower = lower.trim_prefix("-").trim_prefix("+")
	if "." in lower:
		exponent -= lower.length()-lower.find(".")-1
		lower = lower.replace(".","")
	while lower.begins_with("0") and lower.length()>1:lower=lower.substr(1)
	if lower=="0":return "0"
	while lower.ends_with("0"):
		lower=lower.left(-1);exponent+=1
	return ("-" if negative else "")+lower+("e"+str(exponent) if exponent!=0 else "")

static func _canonical(value: float) -> String:
	var exact := _decimal(JSON.stringify(value,"",true,true))
	if value==0.0:return "0"
	var pieces := exact.trim_prefix("-").split("e")
	var digits := pieces[0]
	var exponent := int(pieces[1]) if pieces.size()==2 else 0
	# Choose the shortest decimal that round-trips to this stored double. This
	# avoids exposing binary tails (e.g. 0.10000000000000001) in fields and IDs.
	for length in range(1,digits.length()+1):
		var head := int(digits.left(length))
		if length<digits.length() and int(digits.substr(length,1))>=5:head+=1
		var candidate := ("-" if value<0 else "")+str(head)+"e"+str(exponent+digits.length()-length)
		if candidate.to_float()==value:return _decimal(candidate)
	return exact

static func _plain(canonical: String, shift: int = 0) -> String:
	var pieces := _decimal(canonical,shift).split("e")
	var negative := pieces[0].begins_with("-")
	var digits := pieces[0].trim_prefix("-")
	var exponent := int(pieces[1]) if pieces.size()==2 else 0
	var point := digits.length()+exponent
	var result := ""
	if point<=0:result="0."+"0".repeat(-point)+digits
	elif point>=digits.length():result=digits+"0".repeat(point-digits.length())
	else:result=digits.left(point)+"."+digits.substr(point)
	return ("-" if negative else "")+result

static func _stable_numeric(value: float) -> Dictionary:
	# Godot's decimal parser can round a double differently from its serializer.
	# Normalize through the same parser used to reload component IDs.
	var current:=value
	for index in 24:
		var canonical:=_canonical(current)
		var next:=canonical.to_float()
		if next==current:return {"value":current,"canonical":canonical}
		current=str(next).to_float() if index==11 else next
	return {"value":current,"canonical":_canonical(current)}

static func parse(raw: Variant, unit: String = "", min_magnitude: float = 1e-12) -> Dictionary:
	if raw is int or raw is float:
		var numeric := float(raw)
		if not is_finite(numeric):return fail("Value must be finite")
		if absf(numeric)>1e12 or (numeric!=0.0 and absf(numeric)<min_magnitude):return fail("Value is outside supported numeric bounds")
		var stable:=_stable_numeric(numeric)
		return {"ok":true,"value":stable.value,"canonical":stable.canonical}
	if not raw is String:return fail("Enter a number with an optional SI prefix")
	var input: String = raw.strip_edges()
	if input.is_empty() or input.length()>96:return fail("Value is empty or too long")
	var expression := RegEx.new()
	expression.compile("^([+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]{1,3})?)\\s*([kMmuµμnp]?)(.*)$")
	var found := expression.search(input)
	if found==null:return fail("Invalid number or scientific notation")
	var suffix := found.get_string(3).strip_edges()
	if not suffix.is_empty() and (unit.is_empty() or suffix!=unit):
		if not (unit=="Ω" and suffix in ["ohm","ohms","Ω"]):return fail("Expected unit "+unit)
	var canonical := _decimal(found.get_string(1),int(SCALE[found.get_string(2)]))
	var magnitude_parts := canonical.trim_prefix("-").split("e")
	if magnitude_parts[0]!="0":
		var magnitude := magnitude_parts[0].length()-1+(int(magnitude_parts[1]) if magnitude_parts.size()==2 else 0)
		if magnitude>12 or magnitude<floori(log(min_magnitude)/log(10.0)):return fail("Value is outside supported numeric bounds")
	var value := canonical.to_float()
	if not is_finite(value) or absf(value)>1e12 or (value==0.0 and canonical!="0") or (value!=0.0 and absf(value)<min_magnitude):return fail("Value is outside supported numeric bounds")
	# Canonicalize through the stored float once, so distinct spellings that round
	# to the same simulation number cannot generate different identities.
	var stable:=_stable_numeric(value)
	return {"ok":true,"value":stable.value,"canonical":stable.canonical}

static func format_value(value: float, unit: String = "") -> String:
	var result := parse(value,unit)
	if not result.ok:return ""
	var exponent := 0
	var prefix := ""
	if value!=0.0 and not unit.is_empty():
		for pair in [["M",6],["k",3],["",0],["m",-3],["µ",-6],["n",-9],["p",-12]]:
			if absf(value)>=pow(10.0,int(pair[1])):prefix=pair[0];exponent=int(pair[1]);break
	return _plain(str(result.canonical),-exponent)+(" "+prefix+unit if not unit.is_empty() else "")

# Godot's String.num can retain a decimal suffix even for a whole number.
# Display tolerance consistently in both the editor and configured part names.
static func format_percentage(fraction: float) -> String:
	var text:=String.num(fraction*100.0,12)
	if "." in text:
		text=text.rstrip("0").trim_suffix(".")
	return text+"%"

static func round_slider_value(value: float) -> float:
	if value==0.0 or not is_finite(value):return value
	var exponent:=floori(log(absf(value))/log(10.0))
	var scale:=pow(10.0,exponent-3)
	return snappedf(value,scale)

static func format_slider_value(value: float, unit: String = "") -> String:
	if value==0.0:return "0"+(" "+unit if not unit.is_empty() else "")
	var prefix:="";var factor:=1.0
	if not unit.is_empty():
		for pair in [["M",1e6],["k",1e3],["",1.0],["m",1e-3],["µ",1e-6],["n",1e-9],["p",1e-12]]:
			if absf(value)>=float(pair[1]):prefix=pair[0];factor=pair[1];break
	var scaled:=round_slider_value(value)/factor
	var digits:=clampi(3-floori(log(absf(scaled))/log(10.0)),0,12)
	return String.num(scaled,digits).trim_suffix(".")+(" "+prefix+unit if not unit.is_empty() else "")

static func fields(entry: Dictionary) -> Dictionary:
	if entry.get("fixed_catalog_variant",false):
		if entry.get("kind","") in ["C","polar_cap"] and entry.has("max_voltage"):
			var bounds: Array={"ceramic":[1e-12,1e-7],"film":[1e-9,1.0],"electrolytic":[1e-6,.1],"bipolar":[1e-6,.001],"supercap":[.1,10.0]}.get(str(entry.get("passive_family","")),[1e-12,10.0])
			return {"value":{"label":"Capacitance","unit":"F","minimum":minf(float(bounds[0]),float(entry.value)),"maximum":maxf(float(bounds[1]),float(entry.value)),"default":entry.value},"max_voltage":{"label":"Maximum voltage","unit":"V","minimum":1.0,"maximum":1000.0,"default":entry.max_voltage}}
		return {}
	var out := {}
	var kind := str(entry.get("kind",""))
	if kind in ["hd44780","ssd1306","ili9341","xpt2046","ws2812","pca9685"]:
		for item in [["vmin","Minimum supply voltage"],["vmax","Maximum supply voltage"]]:
			if entry.has(item[0]):out[item[0]]={"label":item[1],"unit":"V","minimum":.01,"maximum":30.0,"default":entry[item[0]]}
		return out
	if kind in ["quartz","oscillator"]:
		var clock_specs:={"vmin":["Minimum supply voltage","V",.01,30.0],"vmax":["Maximum supply voltage","V",.01,30.0],"frequency":["Frequency","Hz",1.0,1e8],"driver_resistance":["Output resistance","Ω",.001,1e6],"motional_resistance":["Motional resistance","Ω",.001,1e9],"motional_inductance":["Motional inductance","H",1e-9,100.0],"shunt_capacitance":["Shunt capacitance","F",1e-12,1.0]}
		for key in clock_specs:
			if entry.has(key):
				var spec: Array=clock_specs[key]
				out[key]={"label":spec[0],"unit":spec[1],"minimum":spec[2],"maximum":spec[3],"default":entry[key]}
		return out
	if kind in ["io_encoder","io_keypad","io_selector","io_joystick","io_motor","io_vibration","io_relay","io_rgb","io_bar","io_matrix","io_bridge","io_pixels","io_graphic","io_servo"]:
		var io_specs:={
			"contact_resistance":["Closed contact resistance","Ω",.001,1000.0],
			"led_resistance":["LED junction resistance","Ω",.001,1000.0],
			"driver_resistance":["Driver resistance","Ω",.001,1000.0],
			"vmin":["Minimum supply voltage","V",.01,30.0],
			"vmax":["Maximum supply voltage","V",.01,30.0],
			"channel_current":["Maximum current per color","A",.00001,1.0],
			"servo_speed":["Maximum rotation speed","",1.0,3600.0],
			"track_resistance":["Track resistance","Ω",1.0,1e8],
			"winding_resistance":["Winding resistance","Ω",.01,1e6],
			"motor_constant":["Motor constant","",.0001,1.0],
			"inertia":["Rotor inertia","",1e-10,.1],
			"friction":["Viscous friction","",1e-10,1.0],
			"coil_resistance":["Coil resistance","Ω",.01,1e6],
			"pickup_voltage":["Pickup voltage","V",.01,1000.0],
			"release_voltage":["Release voltage","V",.001,1000.0]}
		for key in io_specs:
			if not entry.has(key):continue
			var spec: Array=io_specs[key]
			out[key]={"label":spec[0],"unit":spec[1],"minimum":spec[2],"maximum":spec[3],"default":entry[key]}
		return out
	if kind=="photoresistor":
		out.light_resistance={"label":"Resistance in bright light","unit":"Ω","minimum":.001,"maximum":1e9,"default":entry.get("light_resistance",1000.0)}
		out.dark_resistance={"label":"Resistance in darkness","unit":"Ω","minimum":.001,"maximum":1e9,"default":entry.get("dark_resistance",1000000.0)}
		return out
	if kind in ["photodiode","solar_panel"]:
		out.value={"label":"Maximum photocurrent","unit":"A","minimum":1e-9,"maximum":10.0,"default":entry.value}
		return out
	if kind in ["speaker","buzzer"]:
		out.resistance={"label":"Electrical resistance","unit":"Ω","minimum":.01,"maximum":1e8,"default":entry.get("resistance",8.0 if kind=="speaker" else 1000.0)}
		return out
	if kind=="bjt":
		for item in [["junction_voltage","Junction voltage","V",.01,5.0],["forward_gain","Forward transport factor","",.01,.9999],["reverse_gain","Reverse transport factor","",.001,.9999],["junction_resistance","Junction resistance","Ω",.001,1000.0]]:
			out[item[0]]={"label":item[1],"unit":item[2],"minimum":item[3],"maximum":item[4],"default":entry[item[0]]}
		return out
	if kind=="opamp":
		for item in [["gain","Open-loop gain","",1.0,1e8],["output_resistance","Output resistance","Ω",.001,1e6],["input_resistance","Input resistance","Ω",1.0,1e12]]:
			out[item[0]]={"label":item[1],"unit":item[2],"minimum":item[3],"maximum":item[4],"default":entry[item[0]]}
		return out
	if kind in ["button","toggle"]:
		return {"value":{"label":"Closed resistance","unit":"Ω","minimum":.001,"maximum":1000.0,"default":entry.value}}
	if kind=="io_slider":
		return {"minimum":{"label":"Minimum resistance","unit":"Ω","minimum":0.0,"maximum":1e9,"default":entry.get("minimum",0.0)},"value":{"label":"Maximum resistance","unit":"Ω","minimum":0.01,"maximum":1e9,"default":entry.get("value",10000.0)},"steps":{"label":"Number of steps","unit":"","minimum":1.0,"maximum":100.0,"default":entry.get("steps",20)}}
	if kind=="LED" and entry.get("led_color_option",false):
		out.max_voltage={"label":"Maximum voltage","unit":"V","minimum":1.0,"maximum":100.0,"default":entry.get("max_voltage",5.0)}
		out.brightness={"label":"Maximum light output","unit":"lm","minimum":1.0,"maximum":10000.0,"default":entry.get("brightness",1.0)}
		out.rated_current={"label":"Current at full brightness","unit":"A","minimum":.0001,"maximum":100.0,"default":entry.get("rated_current",.02)}
		out.max_current={"label":"Maximum current","unit":"A","minimum":.0001,"maximum":100.0,"default":entry.get("max_current",.03)}
		out.power_rating_w={"label":"Maximum power","unit":"W","minimum":.001,"maximum":1000.0,"default":entry.get("power_rating_w",.054)}
	if kind in ["variable_resistor","variable_cap","variable_inductor"]:
		var ceiling: float={"variable_resistor":1e8,"variable_cap":10.0,"variable_inductor":100.0}[kind]
		var unit := str(entry.unit)
		for key in ["minimum","value","step","initial"]:
			out[key]={"label":{"minimum":"Minimum value","value":"Maximum value","step":"Adjustment step","initial":"Initial value"}[key],"unit":unit,"minimum":1e-30 if key=="step" else 0.0,"maximum":ceiling,"default":entry[key]}
		out.steps={"label":"Number of steps","unit":"","minimum":1.0,"maximum":100.0,"default":entry.get("steps",20)}
		if kind=="variable_cap":out.max_voltage={"label":"Maximum voltage","unit":"V","minimum":1.0,"maximum":1000.0,"default":entry.get("max_voltage",50.0)}
		return out
	if kind=="portable_source":
		if entry.get("source_mode","") in ["battery_adjustable","battery_generator_adjustable"]:
			out.minimum={"label":"Minimum voltage","unit":"V","minimum":0.0,"maximum":30.0,"default":entry.get("minimum",0.0)}
			out.value={"label":"Maximum voltage","unit":"V","minimum":0.0,"maximum":30.0,"default":entry.get("maximum",30.0)}
			out.steps={"label":"Number of steps","unit":"","minimum":1.0,"maximum":100.0,"default":entry.get("steps",60)}
			if entry.has("frequency"):out.frequency={"label":"Frequency","unit":"Hz","minimum":.1,"maximum":200.0,"default":entry.frequency}
			return out
		var source_label := "Peak voltage" if entry.has("frequency") else "DC voltage"
		out.value={"label":source_label,"unit":"V","minimum":0.0,"maximum":30.0,"default":entry.value}
		if entry.has("frequency"):
			out.frequency={"label":"Frequency","unit":"Hz","minimum":.1,"maximum":200.0,"default":entry.frequency}
	if kind=="signal_transformer":
		for key in ["primary_turns","secondary_turns"]:
			out[key]={"label":"Primary winding turns" if key=="primary_turns" else "Secondary winding turns","unit":"","minimum":1.0,"maximum":10000.0,"default":entry[key]}
	if kind in ["R","C","polar_cap","L","V","pot"]:
		var unit := str(entry.get("unit",""))
		var minimum := 0.001 if kind=="R" else (0.01 if kind=="pot" else 1e-12)
		if kind=="V":minimum=-1e9
		if kind=="pot":
			out.minimum={"label":"Minimum resistance","unit":unit,"minimum":0.0,"maximum":1e9,"default":entry.get("minimum",0.0)}
			out.steps={"label":"Number of steps","unit":"","minimum":1.0,"maximum":100.0,"default":entry.get("steps",20)}
		out.value={"label":"Maximum resistance" if kind=="pot" else "Battery voltage" if kind=="V" else "Nominal value","unit":unit,"minimum":minimum,"maximum":1e9,"default":entry.get("value",0.0)}
	for key in PARAMETERS:
		# Only parameters consumed by the existing worker/base model are editable.
		if not entry.has(key):continue
		if kind!="worker_model" and not (kind in ["logic","timer555","flip74","shift595","spi_display"] and key in ["vmin","vmax","driver"]) and not (kind in ["D","LED"] and key in ["vf","ron"]) and not (kind=="V" and key in ["resistance","capacity_ah"]) and not (kind=="R" and key in ["power_rating_w","resistance_tolerance"]):continue
		var spec: Array=PARAMETERS[key]
		out[key]={"label":spec[0],"unit":spec[1],"minimum":spec[2],"maximum":spec[3],"default":entry[key]}
	return out

static func editable_fields(entry: Dictionary) -> Dictionary:
	if not entry.get("fixed_catalog_variant",false) or entry.get("kind","") in ["C","polar_cap"]:return fields(entry)
	var editable:=entry.duplicate(true)
	editable.fixed_catalog_variant=false
	return fields(editable)

static func _price(base: Dictionary, entry: Dictionary) -> int:
	# Retain the established physical-resistor price formula; all other model
	# parameter variants retain the host catalog's type/rarity price.
	if entry.get("physical_resistor",false):return 2+int(float(entry.power_rating_w)*2)+(1 if float(entry.resistance_tolerance)<0.02 else 0)
	if entry.get("kind","") in ["C","polar_cap","LED"] and entry.has("max_voltage"):
		return int(base.get("price",0))+ceili(maxf(0.0,float(entry.max_voltage)-1.0)/10.0)
	if entry.get("kind","") in ["pot","io_slider","variable_resistor","variable_cap","variable_inductor"]:
		return int(base.get("price",0))+ceili(float(entry.get("steps",20))/5.0)+(ceili(maxf(0.0,float(entry.get("max_voltage",1.0))-1.0)/10.0) if entry.kind=="variable_cap" else 0)
	if entry.get("kind","")=="portable_source" and entry.get("source_mode","") in ["battery_adjustable","battery_generator_adjustable"]:
		return int(base.get("price",0))+ceili(float(entry.get("steps",60))/5.0)
	return int(base.get("price",0))

static func _family(a: Dictionary, b: Dictionary) -> bool:
	if a.get("kind","")!=b.get("kind","") or a.get("fixed_catalog_variant",false)!=b.get("fixed_catalog_variant",false):return false
	if a.get("fixed_catalog_variant",false) and a.get("value")!=b.get("value"):return false
	var a_fields := fields(a)
	if a_fields.keys()!=fields(b).keys():return false
	var keys := a.keys()
	for key in b:
		if not key in keys:keys.append(key)
	for key in keys:
		if key in ["name","rating","price"] or a_fields.has(key):continue
		if key=="value" and a.get("kind","") in ["D","LED"]:continue
		if a.get(key)!=b.get(key):return false
	return true

static func configure(base_id: String, settings: Variant, catalog: Dictionary) -> Dictionary:
	if not catalog.has(base_id) or base_id.begins_with(PREFIX):return fail("Unknown base component")
	if not settings is Dictionary or settings.size()>24:return fail("Invalid component settings")
	var base: Dictionary=catalog[base_id]
	# Preserve historical voltage-only variants while giving each new
	# capacitance within a material family one deterministic base identity.
	if base.get("fixed_catalog_variant",false) and base.get("kind","") in ["C","polar_cap"] and settings.has("value"):
		var requested:=parse(settings["value"],"F")
		var nominal: Dictionary=fields(base).get("value",{})
		if not requested.ok:return requested
		if float(requested.value)<float(nominal.minimum) or float(requested.value)>float(nominal.maximum):return fail("Capacitance is outside the selected family range")
		if float(requested.value)!=float(base.value):
			settings=settings.duplicate()
			if not settings.has("max_voltage"):settings["max_voltage"]=base.max_voltage
			var ids:=catalog.keys();ids.sort()
			var anchor:=""
			for candidate in ids:
				var other: Dictionary=catalog[candidate]
				if str(candidate).begins_with(PREFIX) or not other.get("fixed_catalog_variant",false) or other.get("kind","")!=base.kind or other.get("passive_family","")!=base.get("passive_family",""):continue
				if anchor.is_empty():anchor=str(candidate)
				if float(other.value)==float(requested.value):
					anchor=str(candidate);break
			if not anchor.is_empty():base_id=anchor;base=catalog[base_id]
	var specs := fields(base)
	var entry := base.duplicate(true)
	if entry.get("kind","") in ["speaker","buzzer"] and not entry.has("resistance"):entry.resistance=8.0 if entry.kind=="speaker" else 1000.0
	if entry.get("kind","")=="pot" and not entry.has("minimum"):entry.minimum=0.0
	if entry.get("kind","") in ["pot","variable_resistor","variable_cap","variable_inductor"] and not entry.has("steps"):entry.steps=20.0
	if entry.get("kind","")=="portable_source" and entry.get("source_mode","") in ["battery_adjustable","battery_generator_adjustable"]:
		entry.minimum=entry.get("minimum",0.0);entry.steps=entry.get("steps",60);entry.value=entry.get("maximum",30.0)
	var normalized := {}
	for key in settings:
		if not key is String or not specs.has(key):return fail("Unsupported component field: "+str(key))
		var spec: Dictionary=specs[key]
		var parsed := parse(settings[key],str(spec.unit),1e-30 if key=="step" else 1e-12)
		if not parsed.ok:return fail(str(spec.label)+": "+str(parsed.error))
		if parsed.value<float(spec.minimum) or parsed.value>float(spec.maximum):return fail(str(spec.label)+" is outside supported model bounds")
		if key in ["primary_turns","secondary_turns","steps"] and float(parsed.value)!=floorf(float(parsed.value)):return fail(str(spec.label)+" must be a whole number")
		entry[key]=parsed.value
		if float(parsed.value)!=float(spec.default):normalized[key]=parsed.canonical
	if settings.has("steps") and not settings.has("step") and entry.get("kind","") in ["variable_resistor","variable_cap","variable_inductor"]:
		entry.step=maxf(1e-30,(float(entry.value)-float(entry.minimum))/float(entry.steps))
		var step_value:=parse(entry.step,str(entry.unit),1e-30)
		if not step_value.ok:return step_value
		if float(entry.step)!=float(specs.step.default):normalized.step=step_value.canonical
		else:normalized.erase("step")
	if entry.get("kind","") in ["variable_resistor","variable_cap","variable_inductor"]:
		if float(entry.minimum)>float(entry.value):return fail("Minimum exceeds maximum")
		if float(entry.initial)<float(entry.minimum) or float(entry.initial)>float(entry.value):return fail("Initial value must lie within the range")
		if float(entry.step)<=0.0 or (float(entry.value)>float(entry.minimum) and float(entry.step)<float(entry.value)*1e-14):return fail("Step is too small for reliable adjustment over this range")
	if entry.get("kind","")=="pot" and float(entry.minimum)>float(entry.value):return fail("Minimum exceeds maximum")
	if entry.get("kind","")=="io_slider" and float(entry.minimum)>float(entry.value):return fail("Minimum exceeds maximum")
	if entry.get("kind","")=="photoresistor" and float(entry.light_resistance)>float(entry.dark_resistance):return fail("Bright-light resistance must not exceed dark resistance")
	if entry.get("kind","")=="io_relay" and float(entry.release_voltage)>float(entry.pickup_voltage):return fail("Relay release voltage must not exceed pickup voltage")
	if entry.get("kind","")=="portable_source" and entry.get("source_mode","") in ["battery_adjustable","battery_generator_adjustable"]:
		if float(entry.minimum)>float(entry.value):return fail("Minimum exceeds maximum")
		entry.maximum=entry.value
	if entry.get("kind","") in ["D","LED"]:entry.value=entry.get("vf",entry.get("value",0.0))
	if entry.has("vmin") and entry.has("vmax") and float(entry.vmin)>float(entry.vmax):return fail("Minimum supply exceeds maximum supply")
	if entry.has("release") and entry.has("pickup") and float(entry.release)>float(entry.pickup):return fail("Relay release exceeds pickup current")
	var id := base_id
	if not normalized.is_empty():
		var keys := normalized.keys();keys.sort()
		var tokens: PackedStringArray=[]
		for key in keys:tokens.append(str(key)+"="+str(normalized[key]))
		id=PREFIX+base_id+":"+";".join(tokens)
		# Reuse existing inventory identity for an exact supported catalog match.
		var candidates := catalog.keys();candidates.sort()
		for candidate in candidates:
			if str(candidate).begins_with(PREFIX):continue
			var other: Dictionary=catalog[candidate]
			if not _family(base,other):continue
			var comparable := base.duplicate(true)
			for key in specs:comparable[key]=entry[key]
			var same := true
			# Preserve model/firmware/pin distinctions: only presentation and supported
			# numeric fields may differ when reusing a legacy ID.
			for key in comparable:
				if key in ["name","rating","price"]:continue
				if comparable[key]!=other.get(key):same=false;break
			if same:id=str(candidate);entry=other.duplicate(true);break
		if id.begins_with(PREFIX):
			# Every variant in a structural model family uses one deterministic base.
			# Thus 333 Ω requested from r100 or r220 has one identity.
			for candidate in candidates:
				if str(candidate).begins_with(PREFIX) or not _family(base,catalog[candidate]):continue
				base_id=str(candidate);base=catalog[candidate];break
			specs=fields(base);normalized={};tokens=[]
			keys=specs.keys();keys.sort()
			for key in keys:
				if float(entry[key])==float(specs[key].default):continue
				var parsed := parse(entry[key],str(specs[key].unit),1e-30 if key=="step" else 1e-12)
				normalized[key]=parsed.canonical
				tokens.append(str(key)+"="+str(parsed.canonical))
			id=PREFIX+base_id+":"+";".join(tokens)
	entry.price=_price(base,entry)
	if id.begins_with(PREFIX):
		var descriptions: PackedStringArray=[]
		for key in normalized:descriptions.append(str(specs[key].label)+" "+format_value(float(entry[key]),str(specs[key].unit)))
		var kind:=str(entry.get("kind",""))
		if kind=="R":
			entry.name=format_value(float(entry.value),"Ω")+" resistor"
			if entry.get("physical_resistor",false):entry.name+=" · ±"+format_percentage(float(entry.resistance_tolerance))+" · "+format_value(float(entry.power_rating_w),"W")
		elif kind in ["C","polar_cap","L"]:
			entry.name=format_value(float(entry.value),str(entry.unit))+" "+str({"C":"capacitor","polar_cap":"polarized capacitor","L":"inductor"}[kind])
		else:entry.name=str(base.get("name",base_id)).split(" · ")[0]+" · "+", ".join(descriptions)
	return {"ok":true,"id":id,"base_id":base_id,"settings":normalized,"entry":entry}

static func resolve(id: String, catalog: Dictionary) -> Dictionary:
	if not id.begins_with(PREFIX):return configure(id,{},catalog)
	if id.length()>2048:return fail("Component identity too long")
	var split := id.substr(PREFIX.length()).split(":")
	if split.size()!=2:return fail("Invalid component identity")
	var settings := {}
	for token in split[1].split(";"):
		var pair := token.split("=")
		if pair.size()!=2 or settings.has(pair[0]):return fail("Invalid component identity settings")
		settings[pair[0]]=pair[1]
	var result := configure(split[0],settings,catalog)
	if result.ok and result.id!=id:return fail("Noncanonical component identity")
	return result

static func augment(catalog: Dictionary, ids: Array) -> Dictionary:
	var result := catalog.duplicate(true)
	for id in ids:
		if not id is String or not id.begins_with(PREFIX):continue
		var resolved := resolve(id,catalog)
		if resolved.ok:result[id]=resolved.entry
	return result

static func quantity(raw: Variant) -> Dictionary:
	if raw is String:
		if raw.is_empty() or raw.length()>6:return fail("Quantity must be a positive integer through 100000")
		for character in raw:
			if character<"0" or character>"9":return fail("Quantity must contain only digits")
		raw=raw.to_int()
	if not (raw is int or raw is float) or not is_finite(float(raw)) or float(raw)<1 or float(raw)>MAX_STACK or float(raw)!=floor(float(raw)):return fail("Quantity must be a positive integer through 100000")
	return {"ok":true,"quantity":int(raw)}

static func intent(base_id: String, settings: Variant, amount: Variant, catalog: Dictionary, owned: int = 0, free_space: int = -1) -> Dictionary:
	var q := quantity(amount)
	if not q.ok:return q
	var configured := configure(base_id,settings,catalog)
	if not configured.ok:return configured
	if owned<0 or owned>MAX_STACK or q.quantity>MAX_STACK-owned:return fail("Purchase exceeds inventory stack limit")
	var price: Variant=configured.entry.get("price",-1)
	var space: Variant=configured.entry.get("space",-1)
	if not (price is int or price is float) or not is_finite(float(price)) or price<0 or price>MAX_COST or float(price)!=floor(float(price)):return fail("Invalid authoritative price")
	if not (space is int or space is float) or not is_finite(float(space)) or space<0 or space>MAX_STACK or float(space)!=floor(float(space)):return fail("Invalid authoritative space")
	if price>0 and q.quantity>MAX_COST/int(price):return fail("Purchase exceeds transaction cost limit")
	var used := int(space)*int(q.quantity)
	if free_space < -1 or (free_space>=0 and used>free_space):return fail("Purchase exceeds available capacity")
	configured.quantity=q.quantity;configured.unit_price=int(price)
	configured.total_price=int(price)*int(q.quantity);configured.space_required=used
	return configured
