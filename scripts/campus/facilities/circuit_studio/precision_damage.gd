extends RefCounted
## Educational lumped thermal and overload model. Ratings are representative,
## not certified safe design values or a detailed combustion model.
const Subparts=preload("res://scripts/campus/facilities/circuit_studio/precision_subparts.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const HEAT_CAPACITY={"copper":385.0,"aluminum":900.0,"brass":380.0,"bronze":380.0,"iron":450.0,"steel":480.0,"nickel":440.0,"tin":230.0,"lead":130.0,"zinc":390.0,"titanium":520.0,"stainless_steel":500.0}
static func limits(part: Dictionary,model: Dictionary) -> Dictionary:
	var kind:=str(model.get("kind",""))
	var rating: Dictionary={}
	var size: Array=part.get("dimensions",[.02,.02,.02])
	var volume:=float(size[0])*float(size[1])*float(size[2])
	var capacity:=maxf(.005,volume*1.0e6)
	if part.get("type","")=="structural_block":
		var material:=str(part.material)
		var cp:=Materials.property_value(material,"Specific heat")
		if cp<=0.0:return {}
		var dimensions:=Vector3(float(size[0]),float(size[1]),float(size[2]))
		capacity=maxf(.00001,Materials.mass(material,dimensions)*cp)
		var area:=2.0*(dimensions.x*dimensions.y+dimensions.y*dimensions.z+dimensions.z*dimensions.x)
		rating={"thermal_capacity":capacity,"cooling_time":maxf(.01,capacity/maxf(.00001,10.0*area)),"seconds":3.0,"structural_thermal":true}
		var limit:=Materials.property_value(material,"Temperature limit")
		if limit>20.0:rating.max_temperature=limit
		return rating
	match kind:
		"LED":
			var nominal:=maxf(.0001,float(model.get("rated_current",.02)))
			rating={"current":float(model.get("max_current",nominal*1.5)),"reverse":maxf(.1,float(model.get("max_voltage",5.0))),"voltage":float(model.get("max_voltage",5.0)),"power":float(model.get("power_rating_w",maxf(.005,float(model.get("vf",1.8))*nominal*1.5))),"seconds":.25,"max_temperature":125.0,"thermal_capacity":maxf(.005,capacity*.1),"cooling_time":1.5}
		"D","diode","zener","tvs":rating={"current":float(model.get("max_current",.2)),"seconds":1.0,"max_temperature":150.0}
		"R","variable_resistor":rating={"power":float(model.get("power_rating_w",.25)),"seconds":2.0,"max_temperature":155.0}
		"C","polar_cap","variable_cap":
			var family:=str(model.get("passive_family",""))
			rating={"voltage":float(model.get("max_voltage",25.0 if kind=="polar_cap" else 50.0)),"reverse":.5 if kind=="polar_cap" else 1e12,"seconds":2.5,"polar":kind=="polar_cap","max_temperature":85.0 if family=="supercap" else 105.0 if kind=="polar_cap" else 125.0,"heat_resistance":float(model.get("esr",.08 if family=="supercap" else .02)),"dielectric_loss":.03}
		"V","portable_source":rating={"current":float(model.get("max_current",maxf(.5,float(model.get("capacity_ah",.3))*10.0))),"seconds":5.0,"max_temperature":70.0,"heat_resistance":float(model.get("resistance",1.0))}
		"dc_motor","generator","coil","solenoid","servo":
			var p: Dictionary=part.get("parameters",{})
			var resistance:=float(p.get("resistance",4.0))
			var material: String="copper"
			if Subparts.enabled(part):
				material=Subparts.material(part,"windings","copper")
				resistance=Subparts.resistance(part,resistance)
				var winding_mass:=0.0
				for spec in Subparts.specs(part):
					if spec.role=="windings":winding_mass+=Subparts.volume(spec)*float(Materials.info(material).get("density",8960.0))
				if winding_mass>0.0:capacity=maxf(.005,winding_mass*float(Materials.representative_properties(material).get("Specific heat",{}).get("value",HEAT_CAPACITY.get(material,385.0))))
			rating={"current":float(p.get("max_current",maxf(.5,float(p.get("voltage",5.0))/maxf(resistance,.001)*2.0))),"seconds":3.0,"max_temperature":130.0,"heat_resistance":resistance,"cooling_time":18.0}
		_:return {}
	if not rating.has("thermal_capacity"):rating.thermal_capacity=capacity
	if not rating.has("cooling_time"):rating.cooling_time=6.0
	return rating

static func wire_rating(diameter: float,length: float) -> Dictionary:
	# Assume copper conductor diameter is 60% of the displayed insulated OD.
	var area:=PI*pow(maxf(diameter,.0001)*.3,2.0)
	var span:=maxf(length,.001)
	var resistance:=1.724e-8*span/area
	return {"current":area*5.0e6,"seconds":.8,"max_temperature":105.0,"heat_resistance":resistance,"resistance":resistance,"thermal_capacity":maxf(.00001,8960.0*area*span*385.0),"cooling_time":clampf(diameter*4000.0,1.0,30.0)}

static func initial() -> Dictionary:
	return {"health":1.0,"temperature":20.0,"stress":0.0,"failed":false,"warning":""}

static func advance(previous: Dictionary,rating: Dictionary,voltage: float,current: float,dt: float) -> Dictionary:
	var state:=previous.duplicate()
	if rating.is_empty() or not is_finite(voltage) or not is_finite(current) or dt<=0.0:return state
	if state.get("failed",false):
		state.temperature=lerpf(float(state.temperature),20.0,1.0-exp(-dt/maxf(.01,float(rating.get("cooling_time",6.0)))))
		return state
	var stress:=0.0
	var reason:=""
	var checks: Dictionary={}
	if rating.has("current"):checks["Overcurrent"]=absf(current)/maxf(.000001,float(rating.current))
	if rating.has("power"):checks["Excess power"]=absf(voltage*current)/maxf(.000001,float(rating.power))
	if rating.has("voltage"):
		var applied:=maxf(voltage,0.0) if rating.get("polar",false) else absf(voltage)
		checks["Overvoltage"]=applied/maxf(.000001,float(rating.voltage))
	if rating.has("reverse"):checks["Reverse voltage"]=maxf(0.0,-voltage)/maxf(.000001,float(rating.reverse))
	var heat:=absf(voltage*current)
	if rating.has("heat_resistance"):heat=current*current*float(rating.heat_resistance)
	if rating.has("dielectric_loss"):heat+=float(rating.dielectric_loss)*pow(maxf(0.0,maxf(float(checks.get("Overvoltage",0.0)),float(checks.get("Reverse voltage",0.0)))-1.0),2.0)
	var cooling:=maxf(.01,float(rating.get("cooling_time",6.0)))
	var target:=20.0+minf(5000.0 if rating.get("structural_thermal",false) else 800.0,heat*cooling/maxf(.00001,float(rating.get("thermal_capacity",.1))))
	state.temperature=lerpf(float(state.temperature),target,1.0-exp(-dt/cooling))
	if not rating.get("structural_thermal",false) or rating.has("max_temperature"):
		checks["Overheating"]=maxf(0.0,float(state.temperature)-20.0)/maxf(1.0,float(rating.get("max_temperature",125.0))-20.0)
	for key in checks:
		if float(checks[key])>stress:stress=float(checks[key]);reason=str(key)
	stress=minf(stress,10000.0)
	state.stress=stress;state.warning=reason if stress>1.0 else ""
	state.erase("limit_detail")
	if stress>1.0:
		var readings: Dictionary={"Overcurrent":[absf(current),rating.get("current",0.0),"A"],"Excess power":[absf(voltage*current),rating.get("power",0.0),"W"],"Overvoltage":[absf(voltage),rating.get("voltage",0.0),"V"],"Reverse voltage":[maxf(0.0,-voltage),rating.get("reverse",0.0),"V"],"Overheating":[state.temperature,rating.get("max_temperature",125.0),"°C"]}
		if readings.has(reason):state.limit_detail={"actual":readings[reason][0],"limit":readings[reason][1],"unit":readings[reason][2]}
	if stress>1.0:
		var dose:=dt*pow(stress-1.0,2.0)/maxf(.001,float(rating.get("seconds",2.0)))
		state.health=maxf(0.0,float(state.health)-dose)
	if float(state.health)<=0.0:
		state.failed=true;state.warning="Failed open · "+reason
	return state

static func led_brightness(current: float,model: Dictionary,state: Dictionary={}) -> float:
	if state.get("failed",false):return 0.0
	return clampf(current/maxf(.0001,float(model.get("rated_current",.02))),0.0,1.0)*clampf(float(state.get("health",1.0)),0.0,1.0)
