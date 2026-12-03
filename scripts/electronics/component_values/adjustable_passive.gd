extends RefCounted
# Store a normalized control setting using the existing board/IC/PCB schema.
# The purchased component ID stores the immutable range, step and initial value.
const Values = preload("res://scripts/electronics/component_values/values.gd")
const KINDS := ["variable_resistor","variable_cap","variable_inductor"]
static func supports(model: Dictionary) -> bool:
	return model.get("kind","") in KINDS

static func setting(model: Dictionary, actual: float) -> float:
	var low := float(model.minimum)
	var high := float(model.value)
	return clampf((actual-low)/(high-low),0.0,1.0) if high>low else 0.0

static func default_setting(model: Dictionary) -> float:
	return setting(model,float(model.initial)) if supports(model) else .5

static func value(model: Dictionary, state: Dictionary) -> float:
	var low := float(model.minimum)
	var high := float(model.value)
	if not state.has("setting"):return float(model.initial)
	var fraction := clampf(float(state.setting),0.0,1.0)
	if fraction<=0.0:return low
	if fraction>=1.0:return high
	return lerpf(low,high,fraction)

static func adjust(model: Dictionary, part: Dictionary, control: Dictionary, action: Dictionary) -> Dictionary:
	if not supports(model):return {"ok":false,"error":"Not an adjustable passive component"}
	var low := float(model.minimum)
	var high := float(model.value)
	var state := part.duplicate()
	state.merge(control,true)
	var actual := value(model,state)
	if action.has("passive_value"):
		var parsed := Values.parse(action.passive_value,str(model.unit))
		if not parsed.ok:return parsed
		actual=float(parsed.value)
		if actual<low or actual>high:return {"ok":false,"error":"Value outside purchased adjustment range"}
	else:
		actual=clampf(actual+float(model.step)*(-1.0 if action.get("reverse",false) else 1.0),low,high)
		# Avoid ending a step an ulp short of the configured endpoint.
		var tolerance := maxf(absf(high),absf(low))*2e-15
		if absf(actual-high)<=tolerance:actual=high
		elif absf(actual-low)<=tolerance:actual=low
	return {"ok":true,"setting":setting(model,actual)}

static func display(model: Dictionary, state: Dictionary) -> String:
	var actual := value(model,state)
	# Hide binary interpolation noise without changing the electrical value.
	if actual!=0.0:
		var precision := pow(10.0,floor(log(absf(actual))/log(10.0))-13.0)
		actual=snappedf(actual,precision)
	return Values.format_value(actual,str(model.unit))
