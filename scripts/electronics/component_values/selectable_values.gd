extends RefCounted
## Player-facing choices are intentionally separate from the numeric parser and
## solver limits. Existing procedural IDs remain readable without quantization.
const Values = preload("res://scripts/electronics/component_values/values.gd")

static func specification(entry: Dictionary, key: String, original: Dictionary) -> Dictionary:
	var spec := original.duplicate()
	var kind := str(entry.get("kind",""))
	var model := str(entry.get("worker_model",""))
	var limits := {
		"vf":[0.0,5.0], "vz":[.1,200.0], "ron":[.001,1000.0],
		"resistance":[.001,1e6], "vth":[0.0,20.0], "pinch":[-20.0,-.01],
		"current":[.000001,100.0], "i2t":[.000001,10000.0],
		"pickup":[.000001,10.0], "release":[0.0,10.0], "delay":[0.0,60.0],
		"coil_inductance":[1e-9,100.0], "target":[0.0,60.0], "dropout":[0.0,20.0],
		"limit":[.000001,100.0], "iq":[0.0,1.0], "vmin":[0.0,60.0], "vmax":[.01,60.0],
		"driver":[.001,10000.0], "power_rating_w":[.25,100.0],
		"resistance_tolerance":[.01,.05], "capacity_ah":[.001,1000.0],
		"junction_voltage":[.01,2.0], "junction_resistance":[.001,1000.0],
		"forward_gain":[.01,.9999], "reverse_gain":[.001,.9999]
	}
	if kind=="R" and key=="value":limits[key]=[1.0,1e9]
	if kind in ["C","polar_cap"] and key=="value":limits[key]=[1e-12,10.0]
	if kind=="L" and key=="value":limits[key]=[1e-9,100.0]
	if kind=="V" and key=="value":limits[key]=[-30.0,30.0]
	if (kind=="D" or model=="diode") and key=="vf":
		limits[key]=[.05,1.2] if str(entry.get("name","")).to_lower().contains("schottky") else [.1,2.0]
	# Do not expand a selectable range to a corrupt legacy setting.
	if limits.has(key):
		spec.minimum=maxf(float(original.minimum),float(limits[key][0]))
		spec.maximum=minf(float(original.maximum),float(limits[key][1]))
	if key=="step" and kind in ["variable_resistor","variable_cap","variable_inductor"]:
		spec.minimum=maxf(float(spec.minimum),float({"variable_resistor":.001,"variable_cap":1e-12,"variable_inductor":1e-9}[kind]))
	if key=="resistance_tolerance":spec.label="Resistance tolerance"
	return spec

static func choices(entry: Dictionary, key: String, original: Dictionary, current: float) -> Array:
	var spec := specification(entry,key,original)
	var low := float(spec.minimum)
	var high := float(spec.maximum)
	var result: Array=[]
	var kind := str(entry.get("kind",""))
	if kind=="R" and key=="power_rating_w":
		result=preload("res://scripts/physical_resistors.gd").POWER_RATINGS.duplicate()
	elif kind=="R" and key=="resistance_tolerance":
		result=[.01,.05]
	elif key in ["steps","primary_turns","secondary_turns","brightness"]:
		for value in range(ceili(low),floori(high)+1):result.append(float(value))
	else:
		var positive_floor:=1e-6
		match str(spec.unit):
			"Ω":positive_floor=.001
			"F":positive_floor=1e-12
			"H":positive_floor=1e-9
			"V":positive_floor=.001
			"A","s","W","Ah":positive_floor=1e-6
		if key=="step":positive_floor=maxf(float(original.minimum),positive_floor)
		var smallest:=positive_floor if low<=0.0 and high>=0.0 else minf(absf(low),absf(high))
		var largest:=maxf(absf(low),absf(high))
		if largest>0.0 and smallest>0.0:
			var first:=floori(log(smallest)/log(10.0)+1e-9)
			var last:=floori(log(largest)/log(10.0)+1e-9)
			for decade in range(first,last+1):
				for digits in range(100,1000):
					# Decimal construction is stable across sliders, purchase and save IDs.
					var value:=("%de%d"%[digits,decade-2]).to_float()
					if value<smallest or value>largest:continue
					if value>=low and value<=high:result.append(value)
					if -value>=low and -value<=high:result.append(-value)
		if low<=0.0 and high>=0.0:result.append(0.0)
	# Keep model endpoints and exact legacy/default values available; opening an
	# editor is never itself a change. A legacy outlier is a single extra choice.
	for value in [low,high,current]:
		if is_finite(float(value)) and not result.has(float(value)):result.append(float(value))
	result.sort()
	return result

static func display(key: String, value: float, unit: String) -> String:
	if key=="resistance_tolerance":return Values.format_percentage(value)
	if value!=0.0 and absf(value)<1e-12:return str(value)+(" "+unit if not unit.is_empty() else "")
	if value==0.0 or absf(Values.round_slider_value(value)-value)<=absf(value)*1e-12:return Values.format_slider_value(value,unit)
	return Values.format_value(value,unit)

static func title(entry: Dictionary, fallback: String = "Component") -> String:
	var kind:=str(entry.get("kind",fallback))
	var named: Dictionary={"R":"Resistor","C":"Capacitor","polar_cap":"Polarized capacitor","L":"Inductor","pot":"Potentiometer","V":"Battery","portable_source":"Power source","variable_resistor":"Adjustable resistor","variable_cap":"Adjustable capacitor","variable_inductor":"Adjustable inductor","debug_source":"Voltage source","debug_meter":"Multimeter","wire":"Wire"}
	if named.has(kind):return str(named[kind])
	if kind=="bjt":return str(entry.get("polarity","NPN"))+" transistor"
	var name:=str(entry.get("name",fallback))
	return name.split(" · ")[0]
