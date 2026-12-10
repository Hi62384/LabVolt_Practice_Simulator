extends RefCounted
## Educational overload model. All damage is transient runtime state, not
## a manufacturer thermal simulation or a change to a saved blueprint.
static func limits(part: Dictionary,model: Dictionary) -> Dictionary:
	var kind:=str(model.get("kind",""))
	match kind:
		"LED":return {"current":maxf(.0001,float(model.get("rated_current",.02)))*1.5,"reverse":maxf(.1,float(model.get("max_voltage",5.0))),"power":maxf(.005,float(model.get("vf",1.8))*.03),"seconds":.25}
		"D","diode","zener","tvs":return {"current":float(model.get("max_current",.2)),"seconds":1.0}
		"R","variable_resistor":return {"power":float(model.get("power_rating_w",.25)),"seconds":2.0}
		"C","polar_cap","variable_cap":return {"voltage":float(model.get("max_voltage",25.0 if kind=="polar_cap" else 50.0)),"reverse":.5 if kind=="polar_cap" else 1e12,"seconds":2.5,"polar":kind=="polar_cap"}
		"V","portable_source":return {"current":float(model.get("max_current",maxf(.5,float(model.get("capacity_ah",.3))*3.0))),"seconds":5.0}
		"dc_motor","generator","coil","solenoid","servo":
			var p: Dictionary=part.get("parameters",{})
			return {"current":float(p.get("max_current",maxf(.5,float(p.get("voltage",5.0))/maxf(float(p.get("resistance",4.0)),.001)*2.0))),"seconds":3.0}
		_:return {}

static func initial() -> Dictionary:
	return {"health":1.0,"temperature":20.0,"stress":0.0,"failed":false,"warning":""}

static func advance(previous: Dictionary,rating: Dictionary,voltage: float,current: float,dt: float) -> Dictionary:
	var state:=previous.duplicate()
	if state.get("failed",false) or rating.is_empty() or not is_finite(voltage) or not is_finite(current) or dt<=0.0:return state
	var stress:=0.0
	var reason:=""
	var checks: Dictionary={}
	if rating.has("current"):checks["Overcurrent"]=absf(current)/maxf(.000001,float(rating.current))
	if rating.has("power"):checks["Excess power"]=absf(voltage*current)/maxf(.000001,float(rating.power))
	if rating.has("voltage"):
		var applied:=maxf(voltage,0.0) if rating.get("polar",false) else absf(voltage)
		checks["Overvoltage"]=applied/maxf(.000001,float(rating.voltage))
	if rating.has("reverse"):checks["Reverse voltage"]=maxf(0.0,-voltage)/maxf(.000001,float(rating.reverse))
	for key in checks:
		if float(checks[key])>stress:stress=float(checks[key]);reason=str(key)
	stress=minf(stress,10000.0)
	# Estimated lumped temperature: stored capacitor energy is not heat;
	# voltage stress stands in for leakage-related degradation.
	var target:=20.0+minf(500.0,45.0*stress*stress)
	state.temperature=lerpf(float(state.temperature),target,1.0-exp(-dt/2.0))
	state.stress=stress
	state.warning=reason if stress>1.0 else ""
	if stress>1.0:
		var dose:=dt*pow(stress-1.0,2.0)/maxf(.001,float(rating.get("seconds",2.0)))
		state.health=maxf(0.0,float(state.health)-dose)
	if float(state.health)<=0.0:
		state.failed=true
		state.warning="Failed open · "+reason
	return state

static func led_brightness(current: float,model: Dictionary,state: Dictionary={}) -> float:
	if state.get("failed",false):return 0.0
	return clampf(current/maxf(.0001,float(model.get("rated_current",.02))),0.0,1.0)*clampf(float(state.get("health",1.0)),0.0,1.0)
