extends RefCounted
## Bounded lumped fluid network. Gas uses an ideal mixture and adiabatic
## chamber work; liquids use a finite bulk modulus. Internal transfers
## conserve modeled fluid inventory. Pumps are explicitly externally powered.
const CYLINDERS=["piston","hydraulic_cylinder","pneumatic_cylinder"]
const RESERVOIRS=["fluid_tank","fuel_tank","air_reservoir","liquid_collector"]
const OPEN_LIQUID_TYPES=["liquid_outlet","liquid_collector"]
const MAX_PENDING_LIQUID:=.000016
const TYPES=["fluid_turbine","fluid_tank","air_reservoir","fuel_tank","fluid_chamber","combustion_chamber","piston","hydraulic_cylinder","pneumatic_cylinder","fluid_pipe","fluid_hose","fluid_valve","fluid_pump","fluid_vent","fuel_injector","liquid_outlet","liquid_collector"]
const TIMING_JOINTS=["intake_cam","exhaust_cam","fuel_cam","spark"]
const CYCLE=TAU*2.0
const AMBIENT=101325.0
const R=8.314462618
const CV=20.8
const FUEL_MOLAR_MASS=.114
const FUEL_DENSITY=740.0
const HEAT_PER_MOLE=4600000.0
const OXYGEN_PER_FUEL=12.5
var nodes: Dictionary={}
var links: Array=[]
var readings: Dictionary={}
var cylinder_forces: Dictionary={}
var cylinder_stiffness: Dictionary={}
var turbine_torques: Dictionary={}
var timing: Array=[]
var advanced_flow:=false
var advanced_combustion:=false
var open_liquid_ids: Array=[]
var _reverse_links:=false

static func defaults(kind: String) -> Dictionary:
	var p: Dictionary={"radius":.025,"length":.06,"medium":0,"initial_pressure":AMBIENT,"initial_temperature":293.15,"conductance":.0000001,"fuel_fraction":0.0,"pressure_rating":10000000.0,"seal_leak":0.0,"heat_loss":.05,"seal_temperature":650.0}
	match kind:
		"fluid_turbine":p.merge({"radius":.025,"length":.04,"shaft_radius":.004,"shaft_length":.012,"efficiency":.75,"rated_rpm":1800.0,"friction":.00001,"damping":.00001,"load_torque":0.0,"inertia":0.0,"initial_angle":0.0},true)
		"fluid_tank":p.merge({"radius":.04,"length":.10,"medium":1},true)
		"air_reservoir":p.merge({"radius":.035,"length":.12,"initial_pressure":250000.0},true)
		"fuel_tank":p.merge({"radius":.035,"length":.08,"medium":3},true)
		"fluid_pipe","fluid_hose":p.merge({"radius":.006,"length":.06,"conductance":.00000005},true)
		"fluid_valve","fuel_injector":p.merge({"radius":.012,"length":.035,"opening":1.0},true)
		"fluid_pump":p.merge({"radius":.025,"length":.04,"opening":1.0,"pump_head":200000.0},true)
		"fluid_vent":p.merge({"radius":.008,"length":.025,"opening":1.0},true)
		"liquid_outlet":p.merge({"radius":.008,"length":.025,"opening":1.0,"medium":1},true)
		"liquid_collector":p.merge({"radius":.045,"length":.05,"medium":1,"initial_fill":0.0},true)
		"combustion_chamber":p.merge({"radius":.025,"length":.04},true)
	if kind in ["piston","combustion_chamber"]:p.seal_temperature=2800.0
	if kind in RESERVOIRS and not p.has("initial_fill"):p.initial_fill=1.0
	if kind=="fuel_injector":p.medium=3
	if kind in CYLINDERS:
		p.merge({"radius":.018,"length":.07,"stroke":.025,"mass":.1,"spring":40.0,"damping":8.0,"load_force":0.0},true)
		if kind=="hydraulic_cylinder":p.medium=2
	return p

static func parameter_error(kind: String,p: Dictionary) -> String:
	var medium:=int(p.medium)
	if kind in ["air_reservoir","combustion_chamber","pneumatic_cylinder","fluid_vent"] and medium!=0:return "This component requires gas (medium 0)"
	if kind in ["fuel_tank","fuel_injector"] and medium!=3:return "This component requires liquid fuel (medium 3)"
	if kind in OPEN_LIQUID_TYPES and medium not in [1,2]:return "Open liquid components require water or oil"
	if kind=="hydraulic_cylinder" and medium not in [1,2]:return "Hydraulic cylinders require water (1) or oil (2)"
	if kind in CYLINDERS and float(p.stroke)>float(p.length):return "Stroke must not exceed housing length"
	if medium!=0 and float(p.fuel_fraction)>0.0:return "Fuel-vapor fraction applies to gas only"
	return ""

static func connection_error(a: Dictionary,b: Dictionary,kind: String) -> String:
	if a.type not in TYPES or b.type not in TYPES:return "Select two fluid components"
	var am:=int(a.parameters.medium);var bm:=int(b.parameters.medium)
	if a.type=="liquid_outlet" or b.type=="liquid_collector":return "Connect a collector OUT to a circuit IN, or a circuit OUT to a liquid outlet IN"
	if kind=="fuel_feed":
		if a.type!="fuel_injector" or am!=3 or bm!=0 or b.type not in ["combustion_chamber","piston"]:return "Connect a liquid-fuel injector first, then a gas combustion chamber or piston"
	elif am!=bm:return "Connected fluid components must use the same medium"
	elif kind=="turbine_out" and a.type!="fluid_turbine":return "Connect turbine outlet first, then its exhaust component"
	elif kind=="fluid" and a.type=="fluid_turbine":return "Use Turbine outlet for the downstream connection"
	return ""

## Game-scale four-stroke control, with the linked piston at minimum
## chamber volume at zero crank angle. Timing belongs to explicit joints.
static func timing_error(a: Dictionary,b: Dictionary,kind: String) -> String:
	if a.type!="crankshaft":return "Select a crankshaft as the timing source"
	if kind in ["intake_cam","exhaust_cam"] and (b.type!="fluid_valve" or int(b.parameters.medium)!=0):return "Intake and exhaust timing require a gas valve"
	if kind=="fuel_cam" and b.type!="fuel_injector":return "Fuel timing requires a fuel injector"
	if kind=="spark" and (b.type not in ["piston","combustion_chamber"] or int(b.parameters.medium)!=0):return "Ignition timing requires a gas piston or combustion chamber"
	return ""

static func cycle_stage(theta: float) -> String:
	var phase:=fposmod(theta,CYCLE)
	if phase<PI:return "Power"
	if phase<TAU:return "Exhaust"
	if phase<3.0*PI:return "Intake"
	return "Compression"

## Two visible port roles on opposite sides of a fluid component.
static func port_position(part: Dictionary,outlet: bool) -> Vector3:
	var p: Dictionary=part.parameters
	var raw: Array=part.rotation
	var basis:=Basis.from_euler(Vector3(float(raw[0]),float(raw[1]),float(raw[2]))*PI/180.0)
	var pos: Array=part.position
	var center:=Vector3(float(pos[0]),float(pos[1]),float(pos[2]))
	if part.type=="liquid_outlet":return center+basis.y*float(p.length)*.5*(1.0 if outlet else -1.0)
	return center+basis.x*float(p.radius)*(1.0 if outlet else -1.0)

static func area(p: Dictionary) -> float:
	return PI*pow(float(p.radius)*.70,2.0)

static func _volume(part: Dictionary,x: float=0.0) -> float:
	var p: Dictionary=part.parameters
	return maxf(1e-12,area(p)*(float(p.length)*(.18 if part.type in CYLINDERS else .86)+maxf(0.0,x)))

static func _bulk(medium: int) -> float:
	return 2.2e9 if medium==1 else 1.5e9 if medium==2 else 1.0e9

static func _density(medium: int) -> float:
	return 1000.0 if medium==1 else 860.0 if medium==2 else FUEL_DENSITY

func configure(design: Dictionary,mechanical: RefCounted=null) -> void:
	nodes.clear();links.clear();readings.clear();cylinder_forces.clear();cylinder_stiffness.clear();timing.clear();turbine_torques.clear()
	advanced_flow=bool(design.get("simulation",{}).get("advanced_flow",false))
	advanced_combustion=bool(design.get("simulation",{}).get("advanced_combustion",false))
	open_liquid_ids.clear()
	_reverse_links=false
	var sources: Dictionary={}
	for part in design.get("parts",[]):
		if part.type=="crankshaft":sources[part.id]={"offset":deg_to_rad(float(part.parameters.initial_angle)),"phase":deg_to_rad(float(part.parameters.get("crank_phase",0.0)))}
	for part in design.get("parts",[]):
		if part.type not in TYPES:continue
		var p: Dictionary=part.parameters
		var v:=_volume(part,float(mechanical.linear_position(part.id)) if mechanical!=null and part.type in CYLINDERS else 0.0)
		var medium:=int(p.medium)
		var t:=float(p.initial_temperature)
		var quantity:=float(p.initial_pressure)*v/(R*t)*float(p.get("initial_fill",1.0)) if medium==0 else v*maxf(0.0,1.0+(float(p.initial_pressure)-AMBIENT)/_bulk(medium))*float(p.get("initial_fill",1.0))
		if part.type=="liquid_outlet":quantity=0.0
		if part.type in OPEN_LIQUID_TYPES:open_liquid_ids.append(part.id)
		var fuel:=quantity*float(p.fuel_fraction) if medium==0 else 0.0
		nodes[part.id]={"part":part.duplicate(true),"medium":medium,"volume":v,"quantity":quantity,"energy":quantity*CV*t if medium==0 else 0.0,"temperature":t,"fuel":fuel,"oxygen":.21*maxf(0.0,quantity-fuel) if medium==0 else 0.0,"opening":float(p.get("opening",1.0)),"effective_opening":float(p.get("opening",1.0)),"burn_time":0.0,"burned_fuel":0.0,"flow":0.0,"pump_power":0.0,"initial_quantity":quantity,"seal_health":1.0,"leaked_mass":0.0,"turbine_power":0.0,"turbine_pressure_drop":0.0}
		var node: Dictionary=nodes[part.id]
		node.co2=0.0;node.steam=0.0;node.jet_speed=0.0
		if advanced_combustion and medium==0:node.energy=_gas_energy(node,t)
	for joint in design.get("joints",[]):
		if joint.kind in ["fluid","fuel_feed","turbine_out"] and nodes.has(joint.a) and nodes.has(joint.b):links.append(joint.duplicate())
		elif joint.kind in TIMING_JOINTS and sources.has(joint.a) and nodes.has(joint.b):
			var source: Dictionary=sources[joint.a]
			timing.append({"source":joint.a,"target":joint.b,"kind":joint.kind,"offset":float(source.offset)-float(source.phase),"last":float(source.phase)})
			var n: Dictionary=nodes[joint.b]
			n.timed=joint.kind;n.cycle_stage=cycle_stage(float(source.phase));n.cycle_angle=rad_to_deg(float(source.phase));n.ignitions=0
			if joint.kind!="spark":n.effective_opening=0.0
	_refresh()

# Reduced-order species thermochemistry: molar heat capacity increases
# with temperature. Track conserved species and energy, not a prescribed
# explosion force or an externally assigned engine torque.
static func _capacity_coefficients(n: Dictionary) -> Vector2:
	var fuel:=float(n.fuel);var oxygen:=float(n.oxygen)
	var co2:=float(n.get("co2",0.0));var steam:=float(n.get("steam",0.0))
	var inert:=maxf(0.0,float(n.quantity)-fuel-oxygen-co2-steam)
	return Vector2(20.8*inert+21.0*oxygen+95.0*fuel+28.0*co2+25.0*steam,.001*inert+.0015*oxygen+.02*fuel+.006*co2+.004*steam)

static func _gas_energy(n: Dictionary,t: float) -> float:
	var coefficients:=_capacity_coefficients(n)
	return coefficients.x*t+.5*coefficients.y*t*t

static func _gas_mass(n: Dictionary) -> float:
	var fuel:=float(n.fuel);var oxygen:=float(n.oxygen)
	var co2:=float(n.get("co2",0.0));var steam:=float(n.get("steam",0.0))
	return fuel*FUEL_MOLAR_MASS+oxygen*.032+co2*.044+steam*.018+maxf(0.0,float(n.quantity)-fuel-oxygen-co2-steam)*.028

func _molar_cv(n: Dictionary) -> float:
	if not advanced_combustion:return CV
	var coefficients:=_capacity_coefficients(n)
	return maxf(10.0,(coefficients.x+coefficients.y*_temperature(n))/maxf(1e-20,float(n.quantity)))

func _pressure(n: Dictionary) -> float:
	if n.medium==0:return maxf(0.0,float(n.quantity)*R*_temperature(n)/float(n.volume)) if advanced_combustion else maxf(0.0,float(n.energy)*R/(CV*float(n.volume)))
	if n.part.type=="liquid_outlet":return AMBIENT
	if n.part.type=="liquid_collector":return AMBIENT+_density(int(n.medium))*9.81*float(n.part.parameters.length)*clampf(float(n.quantity)/float(n.volume),0.0,1.0)
	var fill:=float(n.quantity)/float(n.volume)
	if n.part.type in RESERVOIRS and fill<1.0:
		# Partly filled reservoirs have a free liquid surface.
		return AMBIENT+maxf(0.0,float(n.part.parameters.initial_pressure)-AMBIENT)*maxf(0.0,fill)
	return maxf(0.0,AMBIENT+_bulk(int(n.medium))*(fill-1.0))

func _temperature(n: Dictionary) -> float:
	if n.medium!=0 or float(n.quantity)<=1e-15:return float(n.temperature)
	if not advanced_combustion:return float(n.energy)/(CV*float(n.quantity))
	var coefficients:=_capacity_coefficients(n)
	var energy:=maxf(0.0,float(n.energy))
	return 2.0*energy/maxf(1e-30,coefficients.x+sqrt(coefficients.x*coefficients.x+2.0*coefficients.y*energy))

func _slope(n: Dictionary) -> float:
	if n.part.type in ["fluid_vent","liquid_outlet"]:return 0.0
	if n.part.type=="liquid_collector":return _density(int(n.medium))*9.81*float(n.part.parameters.length)/float(n.volume)
	if n.medium==0:return R*maxf(1.0,_temperature(n))/float(n.volume)
	if n.part.type in RESERVOIRS and float(n.quantity)<float(n.volume):return maxf(1.0,float(n.part.parameters.initial_pressure)-AMBIENT)/float(n.volume)
	return _bulk(int(n.medium))/float(n.volume)

func _update_volume(n: Dictionary,x: float) -> void:
	var v:=_volume(n.part,x)
	if v==float(n.volume):return
	if n.medium==0:
		if advanced_combustion:n.energy=_gas_energy(n,_temperature(n)*pow(float(n.volume)/v,R/_molar_cv(n)))
		else:n.energy*=pow(float(n.volume)/v,R/CV)
	n.volume=v

func _reset_vent(n: Dictionary) -> void:
	if n.part.type!="fluid_vent":return
	n.quantity=AMBIENT*float(n.volume)/(R*float(n.temperature))
	n.fuel=0.0;n.oxygen=.21*float(n.quantity);n.co2=0.0;n.steam=0.0
	n.energy=_gas_energy(n,float(n.temperature)) if advanced_combustion else float(n.quantity)*CV*float(n.temperature)

func _transfer(a: Dictionary,b: Dictionary,quantity: float) -> void:
	if quantity<=0.0:return
	if a.medium==0:
		var fraction:=quantity/maxf(float(a.quantity),1e-30)
		var temperature:=_temperature(a)
		for key in ["fuel","oxygen","co2","steam","energy"]:
			var delta:=float(a[key])*fraction
			# Flow work crosses a gas control-volume boundary as enthalpy.
			if (advanced_flow or advanced_combustion) and key=="energy":delta=minf(float(a.energy),delta+quantity*R*temperature)
			a[key]-=delta;b[key]+=delta
	a.quantity-=quantity;b.quantity+=quantity
	_reset_vent(a);_reset_vent(b)

## Passage geometry affects the configured nominal conductance. The
## bounded radius-to-the-fourth / length scaling is a lumped laminar-flow
## approximation, not a computational fluid dynamics model.
static func passage_conductance(part: Dictionary) -> float:
	var p: Dictionary=part.parameters
	var value:=float(p.conductance)
	if part.type in ["fluid_pipe","fluid_hose"]:
		value*=clampf(pow(float(p.radius)/.006,4.0)*.06/float(p.length),1e-6,1e4)
	return minf(value,.001)

func _conductance(a: Dictionary,b: Dictionary) -> float:
	return minf(passage_conductance(a.part),passage_conductance(b.part))*minf(float(a.effective_opening),float(b.effective_opening))

## Ideal-gas isentropic nozzle flow, with a sonic throat limit.
## In advanced mode conductance is the effective orifice area in m².
static func gas_moles_per_second(upstream: float,downstream: float,temperature: float,area: float,molar_mass: float=.029) -> float:
	if upstream<=downstream or upstream<=0.0 or area<=0.0:return 0.0
	var gamma:=1.0+R/CV
	var critical:=pow(2.0/(gamma+1.0),gamma/(gamma-1.0))
	var ratio:=clampf(downstream/upstream,critical,1.0)
	var term:=maxf(0.0,pow(ratio,2.0/gamma)-pow(ratio,(gamma+1.0)/gamma))
	return area*upstream*sqrt(2.0*gamma*molar_mass*term/(R*maxf(80.0,temperature)*(gamma-1.0)))/molar_mass

static func liquid_volume_per_second(pressure_drop: float,area: float,density: float) -> float:
	if pressure_drop<=0.0 or area<=0.0:return 0.0
	# A laminar resistance at small pressure differences with an inertial
	# orifice limit at large pressure differences; no full CFD mesh.
	return minf(pressure_drop*.001*area,area*sqrt(2.0*pressure_drop/maxf(1.0,density)))

func _move(link: Dictionary,dt: float,mechanical: RefCounted) -> void:
	var a: Dictionary=nodes[link.a];var b: Dictionary=nodes[link.b]
	var conductance:=_conductance(a,b)
	if conductance<=0.0:return
	if link.kind=="fuel_feed":
		# Ideal metering injector: finite liquid inventory becomes fuel vapor.
		var injected:=minf(float(a.quantity)*.1,conductance*dt)
		var moles:=injected*FUEL_DENSITY/FUEL_MOLAR_MASS
		if moles<=0.0:return
		# Do not overfill the chamber with vapor when the ignition is off.
		moles=minf(moles,maxf(0.0,.10*float(b.quantity)-float(b.fuel)))
		injected=moles*FUEL_MOLAR_MASS/FUEL_DENSITY
		a.quantity-=injected;b.quantity+=moles;b.fuel+=moles
		b.energy+=moles*(95.0*float(a.temperature)+.01*pow(float(a.temperature),2.0)) if advanced_combustion else moles*CV*float(a.temperature)
		a.flow-=injected/dt;b.flow+=injected/dt
		return
	var head:=float(a.part.parameters.get("pump_head",0.0))*float(a.effective_opening) if a.part.type=="fluid_pump" else 0.0
	var dp:=_pressure(a)-_pressure(b)+head
	if absf(dp)<.01:return
	if (a.part.type in ["fluid_pump","liquid_collector"] or b.part.type=="liquid_outlet" or link.kind=="turbine_out") and dp<0.0:return
	var source: Dictionary=a if dp>0.0 else b
	var target: Dictionary=b if dp>0.0 else a
	var q_per_volume:=float(source.quantity)/float(source.volume) if source.medium==0 else 1.0
	var amount:=absf(dp)*.001*conductance*dt*q_per_volume
	if advanced_flow or (advanced_combustion and source.medium==0) or target.part.type=="liquid_outlet":
		if source.medium==0:
			var molar_mass:=_gas_mass(source)/maxf(1e-30,float(source.quantity)) if advanced_combustion else lerpf(.029,FUEL_MOLAR_MASS,clampf(float(source.fuel)/maxf(float(source.quantity),1e-30),0.0,1.0))
			amount=gas_moles_per_second(_pressure(target)+absf(dp),_pressure(target),_temperature(source),conductance,molar_mass)*dt
		else:amount=liquid_volume_per_second(absf(dp),conductance,_density(int(source.medium)))*dt
	amount=minf(amount,float(source.quantity)*.20)
	# Bound a step by the pressure equalization amount. Avoid sign-flipping
	# flow and extreme explicit liquid-compressibility oscillation.
	var slope:=_slope(source)+_slope(target)
	if (advanced_flow or advanced_combustion) and source.medium==0:
		# Both volumes see the source enthalpy rather than their local temperature.
		var source_temperature:=maxf(80.0,_temperature(source))
		var enthalpy_slope:=R*(1.0+R/_molar_cv(source))*source_temperature
		slope=enthalpy_slope/float(source.volume)+(0.0 if target.part.type=="fluid_vent" else enthalpy_slope/float(target.volume))
	amount=minf(amount,absf(dp)*.45/maxf(1e-12,slope))
	if target.part.type=="liquid_outlet":
		amount=minf(amount,maxf(0.0,MAX_PENDING_LIQUID-float(target.quantity)))
		if amount>0.0:
			var speed:=minf(12.0,sqrt(2.0*absf(dp)/_density(int(source.medium))))
			target.jet_speed=(float(target.jet_speed)*float(target.quantity)+speed*amount)/maxf(1e-20,float(target.quantity)+amount)
	if amount<=0.0:return
	_transfer(source,target,amount)
	var q:=amount/maxf(q_per_volume,1e-30)/dt
	source.flow-=q;target.flow+=q
	if head>0.0:a.pump_power+=head*q
	if link.kind=="turbine_out" and dp>0.0:
		# A bounded torque-speed characteristic, driven only by modeled
		# through-flow and positive pressure drop. No flow means no drive.
		var p: Dictionary=a.part.parameters
		var omega: float=mechanical.angular_velocity(link.a)
		var rated:=maxf(.01,float(p.rated_rpm)*TAU/60.0)
		var available:=dp*q*float(p.efficiency)
		var torque:=available/maxf(rated,absf(omega))*clampf(1.0-absf(omega)/(rated*2.0),0.0,1.0)
		if a.medium==0:
			var work:=maxf(0.0,torque*omega)*dt
			var reserve:=maxf(0.0,float(b.energy)-float(b.quantity)*CV*80.0)
			if work>reserve and work>0.0:torque*=reserve/work
			b.energy=maxf(0.0,float(b.energy)-maxf(0.0,torque*omega)*dt)
			_reset_vent(b)
		turbine_torques[link.a]=float(turbine_torques.get(link.a,0.0))+torque
		a.turbine_power+=maxf(0.0,torque*omega)
		a.turbine_pressure_drop=maxf(float(a.turbine_pressure_drop),dp)

func _burn(n: Dictionary,dt: float) -> void:
	if float(n.burn_time)<=0.0:return
	n.burn_time=maxf(0.0,float(n.burn_time)-dt)
	var available:=minf(float(n.fuel),float(n.oxygen)/OXYGEN_PER_FUEL)
	var amount:=minf(available,available*(1.0-exp(-90.0*dt)))
	if amount<=0.0:return
	n.fuel-=amount;n.oxygen-=amount*OXYGEN_PER_FUEL
	# Generic vapor oxidation: products remain in the gas until exhausted.
	n.quantity+=3.5*amount
	if advanced_combustion:
		n.co2+=8.0*amount;n.steam+=9.0*amount
	n.energy+=amount*HEAT_PER_MOLE
	n.burned_fuel+=amount*FUEL_MOLAR_MASS

## Integral of the open portion of a repeating 720-degree cam window.
## Using interval overlap avoids skipping a valve window at high speed.
static func _window_integral(theta: float,begin: float,end: float) -> float:
	var cycles:=floorf(theta/CYCLE)
	var phase:=theta-cycles*CYCLE
	return cycles*(end-begin)+clampf(phase-begin,0.0,end-begin)

func _update_timing(mechanical: RefCounted) -> void:
	for record in timing:
		var theta: float=mechanical.angular_position(record.source)-float(record.offset)
		var last:=float(record.last)
		if not is_finite(theta):continue
		var n: Dictionary=nodes[record.target]
		var stage:=cycle_stage(theta)
		n.cycle_stage=stage
		n.cycle_angle=rad_to_deg(fposmod(theta,CYCLE))
		record.last=theta
		# Reverse rotation does not fire the forward-cycle ignition.
		var forward:=theta>=last-1e-9
		if record.kind=="spark":
			if forward and floor(theta/CYCLE)>floor(last/CYCLE):
				n.burn_time=.12;n.ignitions=int(n.ignitions)+1
			elif stage!="Power":n.burn_time=0.0
			continue
		var begin: float=PI if record.kind=="exhaust_cam" else TAU
		var end: float=begin+PI
		var fraction:=0.0
		if forward:
			if theta-last>1e-8:fraction=clampf((_window_integral(theta,begin,end)-_window_integral(last,begin,end))/(theta-last),0.0,1.0)
			else:fraction=1.0 if fposmod(theta,CYCLE)>=begin and fposmod(theta,CYCLE)<end else 0.0
		n.effective_opening=float(n.opening)*fraction

## A rated seal can leak by configuration or lose integrity under
## overload. Gas leakage transports its mixture and internal energy;
## pressure-driven liquid loss removes the actual fluid inventory.
func _thermal_and_leak(n: Dictionary,dt: float) -> void:
	if n.part.type in ["fluid_vent","liquid_outlet"]:return
	var p: Dictionary=n.part.parameters
	if n.medium==0:
		var target:=_gas_energy(n,293.15) if advanced_combustion else float(n.quantity)*CV*293.15
		n.energy=lerpf(float(n.energy),target,1.0-exp(-float(p.get("heat_loss",.05))*dt))
	var pressure:=_pressure(n)
	var rating:=float(p.get("pressure_rating",10000000.0))
	var thermal_ratio:=_temperature(n)/float(p.get("seal_temperature",2800.0 if n.part.type in ["piston","combustion_chamber"] else 650.0))
	var overload:=maxf(0.0,pressure/rating-1.0)+maxf(0.0,thermal_ratio-1.0)
	if overload>0.0:n.seal_health=maxf(0.0,float(n.seal_health)-overload*dt)
	var leak:=float(p.get("seal_leak",0.0))+(1.0-float(n.seal_health))*1e-8
	if leak<=0.0 or pressure<=AMBIENT or float(n.quantity)<=0.0:return
	var density_factor:=float(n.quantity)/float(n.volume) if n.medium==0 else 1.0
	var amount:=minf((pressure-AMBIENT)*.001*leak*dt*density_factor,float(n.quantity)*.2)
	amount=minf(amount,(pressure-AMBIENT)*.45/maxf(1e-12,_slope(n)))
	if amount<=0.0:return
	if n.medium==0:
		var fraction:=amount/maxf(float(n.quantity),1e-30)
		n.leaked_mass+=_gas_mass(n)*fraction if advanced_combustion else float(n.fuel)*fraction*FUEL_MOLAR_MASS+(amount-float(n.fuel)*fraction)*.029
		for field in ["fuel","oxygen","co2","steam","energy"]:n[field]*=1.0-fraction
	else:n.leaked_mass+=amount*_density(int(n.medium))
	n.quantity-=amount

func advance(dt: float,mechanical: RefCounted) -> void:
	if nodes.is_empty() or not is_finite(dt) or dt<=0.0:return
	_update_timing(mechanical)
	turbine_torques.clear()
	for id in nodes:
		var n: Dictionary=nodes[id]
		n.flow=0.0;n.pump_power=0.0;n.turbine_power=0.0;n.turbine_pressure_drop=0.0
		if n.part.type in CYLINDERS:_update_volume(n,float(mechanical.linear_position(id)))
		_reset_vent(n)
		_burn(n,dt)
		_thermal_and_leak(n,dt)
	if advanced_flow and _reverse_links:
		for index in range(links.size()-1,-1,-1):_move(links[index],dt,mechanical)
	else:
		for link in links:_move(link,dt,mechanical)
	_reverse_links=not _reverse_links
	_refresh()

func _refresh() -> void:
	readings.clear();cylinder_forces.clear();cylinder_stiffness.clear()
	for id in nodes:
		var n: Dictionary=nodes[id]
		var pressure:=_pressure(n)
		var t:=_temperature(n)
		var reading: Dictionary={"fluid_pressure":pressure,"fluid_temperature":t,"fluid_volume":float(n.volume),"fluid_flow":float(n.flow),"pump_power":float(n.pump_power)}
		if n.has("timed"):
			reading.cycle_stage=str(n.cycle_stage);reading.cycle_angle=float(n.get("cycle_angle",0.0));reading.ignitions=int(n.ignitions)
		if n.part.parameters.has("opening"):reading.effective_opening=float(n.effective_opening)
		if n.medium==0:
			reading.fluid_moles=float(n.quantity)
			reading.fuel_mass=float(n.fuel)*FUEL_MOLAR_MASS
			reading.oxygen_fraction=float(n.oxygen)/maxf(float(n.quantity),1e-30)
			reading.fuel_burned=float(n.burned_fuel)
			if advanced_combustion:
				reading.co2_fraction=float(n.co2)/maxf(1e-30,float(n.quantity))
				reading.steam_fraction=float(n.steam)/maxf(1e-30,float(n.quantity))
				reading.gas_mass=_gas_mass(n)
		else:
			reading.fluid_mass=float(n.quantity)*_density(int(n.medium))
			if n.medium==3:reading.fuel_mass=reading.fluid_mass
		reading.seal_health=float(n.seal_health);reading.leaked_mass=float(n.leaked_mass)
		if n.part.type in RESERVOIRS:reading.fill_fraction=clampf(float(n.quantity)/maxf(1e-20,float(n.volume) if n.part.type=="liquid_collector" else float(n.initial_quantity)),0.0,1.0)
		if n.part.type=="fluid_turbine":
			reading.turbine_torque=float(turbine_torques.get(id,0.0));reading.turbine_power=float(n.turbine_power);reading.turbine_pressure_drop=float(n.turbine_pressure_drop)
		if pressure>float(n.part.parameters.get("pressure_rating",10000000.0)):reading.warning="Pressure exceeds seal rating; seal integrity is falling."
		elif float(n.seal_health)<.99:reading.warning="Damaged seal is leaking fluid."
		if n.part.type in CYLINDERS:
			var piston_area:=area(n.part.parameters)
			cylinder_forces[id]=clampf(pressure-AMBIENT,-AMBIENT,10000000.0)*piston_area
			cylinder_stiffness[id]=piston_area*piston_area*(pressure*(1.0+R/_molar_cv(n)) if n.medium==0 else _bulk(int(n.medium)))/float(n.volume)
			reading.fluid_force=cylinder_forces[id]
		readings[id]=reading

func set_input(id: String,values: Dictionary) -> bool:
	if not nodes.has(id) or values.size()!=1:return false
	var n: Dictionary=nodes[id]
	if values.get("refill",false)==true and n.part.type in RESERVOIRS:
		var p: Dictionary=n.part.parameters
		n.quantity=float(n.initial_quantity)
		n.temperature=float(p.initial_temperature)
		if n.medium==0:
			n.fuel=float(n.quantity)*float(p.fuel_fraction)
			n.oxygen=.21*(float(n.quantity)-float(n.fuel))
			n.co2=0.0;n.steam=0.0
			n.energy=_gas_energy(n,float(n.temperature)) if advanced_combustion else float(n.quantity)*CV*float(n.temperature)
		_refresh();return true
	if values.has("fluid_opening") and n.part.parameters.has("opening"):
		var value: Variant=values.fluid_opening
		if not (value is int or value is float) or not is_finite(float(value)) or float(value)<0.0 or float(value)>1.0:return false
		n.opening=float(value)
		if not n.has("timed"):n.effective_opening=float(value)
		return true
	if values.get("ignite",false)==true and n.medium==0 and n.part.type in ["piston","combustion_chamber"]:
		n.burn_time=.12;return true
	return false

## Compact, per-copy consumable state; never mutate the construction
## blueprint. Amounts are moles for gas, uncompressed m³ for liquid.
## Retain the inventory and condition, not transient piston poses.
func inventory_state() -> Dictionary:
	var saved: Dictionary={}
	for id in nodes:
		var n: Dictionary=nodes[id]
		if n.part.type=="fluid_vent":continue
		var p: Dictionary=n.part.parameters
		var quantity:=float(n.quantity)
		var temperature:=maxf(1.0,_temperature(n))
		var initial_fuel:=float(n.initial_quantity)*float(p.fuel_fraction) if n.medium==0 else 0.0
		var initial_oxygen:=.21*(float(n.initial_quantity)-initial_fuel) if n.medium==0 else 0.0
		if absf(quantity-float(n.initial_quantity))<=maxf(1e-16,absf(float(n.initial_quantity))*1e-8) and absf(float(n.fuel)-initial_fuel)<1e-12 and absf(float(n.oxygen)-initial_oxygen)<1e-12 and absf(temperature-float(p.initial_temperature))<.01 and float(n.seal_health)>.999999 and float(n.burned_fuel)<1e-12 and float(n.leaked_mass)<1e-12:continue
		saved[id]=[quantity,temperature,float(n.fuel),float(n.oxygen),float(n.seal_health),float(n.burned_fuel),float(n.leaked_mass)]
		if advanced_combustion:saved[id].append_array([float(n.co2),float(n.steam)])
	return {"fluid_v":1,"nodes":saved}

static func valid_inventory(design: Dictionary,record: Variant) -> bool:
	if not record is Dictionary or record.size()!=2 or record.get("fluid_v")!=1 or not record.get("nodes") is Dictionary:return false
	var stored: Dictionary=record.nodes
	if stored.size()>1024:return false
	var allowed: Dictionary={}
	for part in design.get("parts",[]):
		if part.type in TYPES and part.type!="fluid_vent":allowed[part.id]=int(part.parameters.medium)
	for id in stored:
		if not id is String or not allowed.has(id):return false
		var row: Variant=stored[id]
		if not row is Array or row.size() not in [7,9]:return false
		if row.size()==9 and not bool(design.get("simulation",{}).get("advanced_combustion",false)):return false
		for value in row:
			if not (value is float or value is int) or not is_finite(float(value)) or float(value)<0.0:return false
		if float(row[0])>1e9 or float(row[1])<1.0 or float(row[1])>1e7 or float(row[4])>1.0 or float(row[5])>1e9 or float(row[6])>1e9:return false
		if allowed[id]==0:
			if float(row[2])+float(row[3])+(float(row[7])+float(row[8]) if row.size()==9 else 0.0)>float(row[0])+1e-12:return false
		elif float(row[2])!=0.0 or float(row[3])!=0.0 or (row.size()==9 and (float(row[7])!=0.0 or float(row[8])!=0.0)):return false
	return true

func restore_inventory(design: Dictionary,record: Variant) -> bool:
	if not valid_inventory(design,record):return false
	for id in record.nodes:
		if not nodes.has(id):return false
		var n: Dictionary=nodes[id];var row: Array=record.nodes[id]
		n.quantity=float(row[0]);n.temperature=float(row[1]);n.fuel=float(row[2]);n.oxygen=float(row[3])
		n.co2=float(row[7]) if row.size()==9 else 0.0;n.steam=float(row[8]) if row.size()==9 else 0.0
		n.energy=(_gas_energy(n,float(n.temperature)) if advanced_combustion else float(n.quantity)*CV*float(n.temperature)) if n.medium==0 else 0.0
		n.seal_health=float(row[4]);n.burned_fuel=float(row[5]);n.leaked_mass=float(row[6])
	_refresh()
	return true

func input_records() -> Dictionary:
	var result: Dictionary={}
	for id in nodes:
		var n: Dictionary=nodes[id]
		var opening: bool=n.part.parameters.has("opening")
		var ignition: bool=n.medium==0 and n.part.type in ["piston","combustion_chamber"]
		if opening or ignition or n.part.type in RESERVOIRS:result[id]={"kind":"fluid","schema":{"kind":"fluid","opening":opening,"ignition":ignition,"refill":n.part.type in RESERVOIRS,"timed":str(n.get("timed",""))},"state":{"fluid_opening":float(n.opening)},"name":str(n.part.name)}
	return result
