extends RefCounted
## Parametric mechanisms and a compiled, one-degree-of-freedom transmission graph.
## SI units throughout. Gear teeth use an educational involute approximation;
## ideal constraints, lumped inertia, viscous/Coulomb friction and copper losses
## are simulated. Optional bounded compliant contacts model tooth loading and wear;
## individual tooth geometry is still an educational approximation.
const RopeRoute=preload("res://scripts/campus/facilities/circuit_studio/precision_rope_route.gd")
const TransmissionReport=preload("res://scripts/campus/facilities/circuit_studio/precision_transmission_report.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const Subparts=preload("res://scripts/campus/facilities/circuit_studio/precision_subparts.gd")
const MU0:=1.2566370614359173e-6
const MAX_PARTS:=1024
const MAX_JOINTS:=2048
const MAX_STEP:=1.0/240.0
const MAX_COMPLIANT_MESHES:=512
const MAX_MESH_HISTORY:=2048
const COMPLIANT_MESH_KINDS=["gear","internal","bevel","face","rack"]
const ROTARY=["fluid_turbine","crankshaft","hinge","shaft","rotor","spur_gear","helical_gear","bevel_gear","face_gear","worm","worm_wheel","internal_gear","dc_motor","servo","generator","coil","pulley","sprocket"]
const WHEELS=["pulley","sprocket"]
const GEARS=["spur_gear","helical_gear","bevel_gear","face_gear","worm","worm_wheel","internal_gear","rack"]
const DRIVE_TYPES=["dc_motor","servo","generator","coil","solenoid"]
const Fluid=preload("res://scripts/campus/facilities/circuit_studio/precision_fluid.gd")
const FLUID_TYPES=Fluid.TYPES
const CYLINDERS=Fluid.CYLINDERS
const CATALOG={
	"fluid_turbine":["Pressure-driven turbine","Mechanical","Fluid & Gas",24],
	"crankshaft":["Crank disk / crankshaft","Mechanical","Engine mechanisms",16],
	"fluid_tank":["Liquid reservoir","Mechanical","Fluid & Gas",12],
	"air_reservoir":["Compressed gas reservoir","Mechanical","Fluid & Gas",14],
	"fuel_tank":["Fuel tank","Mechanical","Fluid & Gas",14],
	"fluid_chamber":["Pressure chamber","Mechanical","Fluid & Gas",12],
	"combustion_chamber":["Combustion chamber","Mechanical","Fluid & Gas",20],
	"piston":["Single-acting piston","Mechanical","Fluid & Gas",16],
	"hydraulic_cylinder":["Hydraulic cylinder","Mechanical","Fluid & Gas",20],
	"pneumatic_cylinder":["Pneumatic cylinder","Mechanical","Fluid & Gas",18],
	"fluid_pipe":["Fluid pipe","Mechanical","Fluid & Gas",4],
	"fluid_hose":["Fluid hose","Mechanical","Fluid & Gas",4],
	"fluid_valve":["Flow control valve","Mechanical","Fluid & Gas",8],
	"fluid_pump":["Externally powered pump","Mechanical","Fluid & Gas",18],
	"fluid_vent":["Atmospheric intake / exhaust","Mechanical","Fluid & Gas",5],
	"liquid_outlet":["Open liquid nozzle","Mechanical","Fluid & Gas",8],
	"liquid_collector":["Open liquid collector","Mechanical","Fluid & Gas",10],
	"fuel_injector":["Fuel injector","Mechanical","Fluid & Gas",12],
	"physical_input":["Physical input box","Mechanical","Manual controls",1],
	"attachment_hook":["Universal attachment hook","Mechanical","Flexible drives",3],
	"pulley":["Grooved pulley","Mechanical","Flexible drives",10],
	"sprocket":["Chain sprocket","Mechanical","Flexible drives",12],
	"hinge":["Rotating hinge","Mechanical","Hinges & shafts",10],
	"shaft":["Drive shaft","Mechanical","Hinges & shafts",8],
	"bearing":["Shaft bearing","Mechanical","Hinges & shafts",12],
	"linear_rail":["Linear guide rod","Mechanical","Linear guides",10],
	"linear_carriage":["Sliding carriage","Mechanical","Linear guides",12],
	"rotor":["Rotor disc","Mechanical","Hinges & shafts",10],
	"spur_gear":["Spur gear","Mechanical","Gears",14],
	"helical_gear":["Helical gear","Mechanical","Gears",18],
	"bevel_gear":["Bevel gear","Mechanical","Gears",20],
	"face_gear":["Face gear","Mechanical","Gears",20],
	"worm":["Worm screw","Mechanical","Gears",18],
	"worm_wheel":["Worm wheel","Mechanical","Gears",22],
	"internal_gear":["Internal ring gear","Mechanical","Gears",25],
	"rack":["Linear gear rack","Mechanical","Gears",16],
	"dc_motor":["DC motor","Electrical","Actuators",24],
	"servo":["PWM servo","Electrical","Actuators",32],
	"generator":["DC generator","Electrical","Electromagnetic components",28],
	"coil":["Rotor winding / electromagnet","Electrical","Electromagnetic components",14],
	"solenoid":["Linear solenoid","Electrical","Electromagnetic components",18],
	"magnet":["Permanent magnet","Electrical","Electromagnetic components",9],
	"magnetic_core":["Magnetic core","Electrical","Electromagnetic components",8],
	"commutator":["Split-ring commutator","Electrical","Electromagnetic components",12],
	"contact":["Cam-operated contact","Electrical","Switches & inputs",6],
}

static func catalogue() -> Array:
	var out: Array=[]
	for key in CATALOG:
		var row: Array=CATALOG[key]
		out.append({"id":key,"name":row[0],"category":row[1],"subcategory":row[2],"price":row[3]})
	return out

static func defaults(kind: String) -> Dictionary:
	if kind in FLUID_TYPES:return Fluid.defaults(kind)
	var p: Dictionary={"friction":0.00001,"damping":0.00001,"inertia":0.0,"load_torque":0.0,"initial_angle":0.0}
	match kind:
		"physical_input":p={"width":0.04,"height":0.04,"depth":0.04,"max_force":10.0,"grab_stiffness":150.0,"grab_damping":5.0,"allow_x":true,"allow_y":true,"allow_z":true}
		"attachment_hook":p={"radius":.007,"length":.014,"bore":.004,"link_length":0.0,"spring":250.0,"damping":2.0,"max_force":150.0,"break_force":250.0}
		"crankshaft":p.merge({"radius":.02,"length":.018,"bore":.004,"crank_throw":.009,"rod_length":.05,"crank_phase":0.0},true)
		"pulley":p.merge({"radius":.035,"length":.014,"bore":.006,"efficiency":.95,"drive_force_limit":500.0,"slip_damping":30.0,"rope_friction":0.3},true)
		"sprocket":p.merge({"radius":.035,"length":.014,"bore":.006,"teeth":20,"efficiency":.97,"drive_force_limit":500.0},true)
		"hinge":p.merge({"length":0.08,"radius":0.008,"bore":0.0,"limited":false,"min_angle":-180.0,"max_angle":180.0},true)
		"shaft":p.merge({"length":0.1,"radius":0.005,"bore":0.0},true)
		"bearing":p={"length":0.02,"radius":0.016,"bore":0.006,"friction":0.00001,"damping":0.00002}
		"linear_rail":p={"length":0.25,"radius":0.005}
		"linear_carriage":p={"length":0.035,"radius":0.014,"bore":0.0052,"guide_friction":0.1,"guide_damping":0.08,"guide_load":500.0}
		"rotor":p.merge({"length":0.012,"radius":0.04,"bore":0.006},true)
		"spur_gear","helical_gear","bevel_gear","face_gear","worm_wheel","internal_gear":
			p.merge({"teeth":24,"module":0.002,"face_width":0.012,"bore":0.006,"pressure_angle":20.0,"efficiency":0.97},true)
			if kind=="helical_gear":p.merge({"helix_angle":20.0,"handedness":1},true)
			if kind=="bevel_gear":p.merge({"cone_angle":45.0},true)
			if kind=="worm_wheel":p.merge({"teeth":40,"handedness":1},true)
		"worm":p.merge({"starts":2,"module":0.002,"pitch_diameter":0.02,"length":0.04,"bore":0.006,"handedness":1,"efficiency":0.65,"backdrivable":false},true)
		"rack":p={"teeth":24,"module":0.002,"face_width":0.012,"height":0.008,"pressure_angle":20.0,"efficiency":0.97,"friction":0.0,"damping":0.05,"mass":0.1,"load_force":0.0,"travel":0.12}
		"dc_motor","generator":p.merge({"length":0.06,"radius":0.02,"shaft_radius":0.004,"shaft_length":0.02,"resistance":4.0,"inductance":0.001,"kt":0.02,"ke":0.02,"inertia":0.00002,"max_current":20.0},true)
		"servo":p.merge({"length":0.04,"radius":0.015,"shaft_radius":0.003,"shaft_length":0.012,"resistance":20.0,"voltage":5.0,"stall_torque":0.5,"speed":300.0,"min_angle":0.0,"max_angle":180.0,"initial_angle":90.0,"inertia":0.00002,"gain":3.0},true)
		"coil":p.merge({"length":0.025,"radius":0.015,"bore":0.006,"turns":200,"resistance":10.0,"inductance":0.02,"area":0.0001,"gap":0.005,"permeability":500.0,"saturation":1.5,"pole_pairs":1,"max_current":20.0},true)
		"solenoid":p={"length":0.04,"radius":0.012,"turns":200,"resistance":10.0,"inductance":0.02,"area":0.0001,"gap":0.005,"permeability":500.0,"saturation":1.5,"stroke":0.012,"mass":0.02,"spring":40.0,"damping":0.5,"load_force":0.0,"max_current":20.0}
		"magnet":p={"length":0.025,"radius":0.012,"field_tesla":0.3,"range":0.08,"pole_pairs":1}
		"magnetic_core":p={"length":0.04,"radius":0.004,"permeability":500.0,"saturation":1.5,"stroke":0.02,"mass":0.02,"spring":40.0,"damping":0.5,"load_force":0.0}
		"commutator":p={"length":0.015,"radius":0.012,"bore":0.006,"resistance":0.02,"off_resistance":1e12,"segments":2,"duty":0.95,"phase":0.0}
		"contact":p={"length":0.012,"radius":0.008,"resistance":0.02,"off_resistance":1e12,"contact_angle":90.0,"duty":0.5,"phase":0.0}
		_:return {}
	return p

static func _v(value: Variant) -> Vector3:
	if value is Vector3:return value
	if value is Array and value.size()==3:return Vector3(float(value[0]),float(value[1]),float(value[2]))
	return Vector3.ZERO

static func _enc(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

static func orientation(part: Dictionary) -> Basis:
	return Basis.from_euler(_v(part.get("rotation",[0,0,0]))*PI/180.0)

static func axis(part: Dictionary) -> Vector3:
	return orientation(part).y

static func component(kind: String,at: Vector3=Vector3(0,0.15,0),id: String="") -> Dictionary:
	if not CATALOG.has(kind):return {}
	var material:="copper" if kind=="coil" else "permanent_magnet" if kind=="magnet" else "ferrite" if kind=="magnetic_core" else "steel"
	return normalize({"id":"part:"+Crypto.new().generate_random_bytes(12).hex_encode() if id.is_empty() else id,"type":kind,"name":CATALOG[kind][0],"material":material,"position":_enc(at),"rotation":[0.0,0.0,0.0],"dimensions":[0.1,0.1,0.1],"parameters":defaults(kind)})

static func make_part(kind: String) -> Dictionary:
	return component(kind)

static func normalize(part: Dictionary) -> Dictionary:
	var result:=part.duplicate(true)
	var kind:=str(result.get("type",""))
	if not CATALOG.has(kind):return result
	var p:=defaults(kind)
	var supplied: Variant=result.get("parameters",{})
	if supplied is Dictionary:p.merge(supplied,true)
	if p.has("kt") and p.has("ke"):p.ke=p.kt
	result.parameters=p
	result.dimensions=_enc(derived_dimensions(kind,p))
	return result

static func pitch_radius(part: Dictionary) -> float:
	var p: Dictionary=part.get("parameters",{})
	if part.get("type")=="worm":return float(p.get("pitch_diameter",0.02))*0.5
	return float(p.get("module",0.002))*float(p.get("teeth",24))*0.5

static func derived_dimensions(kind: String,p: Dictionary) -> Vector3:
	if kind=="physical_input":return Vector3(float(p.width),float(p.height),float(p.depth))
	if kind=="rack":return Vector3(float(p.teeth)*PI*float(p.module),float(p.height)+2.0*float(p.module),float(p.face_width))
	if kind=="face_gear":return Vector3(float(p.module)*(float(p.teeth)+2.0),float(p.face_width)+2.0*float(p.module),float(p.module)*(float(p.teeth)+2.0))
	if kind in GEARS and kind!="worm":
		var diameter:=float(p.module)*(float(p.teeth)+(5.0 if kind=="internal_gear" else 2.0))
		return Vector3(diameter,float(p.face_width),diameter)
	if kind=="worm":return Vector3(float(p.pitch_diameter)+2.0*float(p.module),float(p.length),float(p.pitch_diameter)+2.0*float(p.module))
	return Vector3(2.0*float(p.get("radius",0.01)),float(p.get("length",0.03))+float(p.get("shaft_length",0.0)),2.0*float(p.get("radius",0.01)))

## A face resize changes the independent geometric parameters, never electrical
## ratings. Gear diameter changes module; tooth count remains an explicit choice.
static func resized(part: Dictionary,new_dimensions: Vector3) -> Dictionary:
	var result:=normalize(part)
	var p: Dictionary=result.parameters
	var kind:=str(result.type)
	if kind=="physical_input":
		p.width=new_dimensions.x;p.height=new_dimensions.y;p.depth=new_dimensions.z
		return normalize(result)
	var old:=_v(part.dimensions)
	var changed_x:=absf(new_dimensions.x-old.x)>absf(new_dimensions.z-old.z)
	var diameter:=new_dimensions.x if changed_x else new_dimensions.z
	# Preserve a valid bore and motor shaft when reducing the body diameter.
	var bore:=float(p.get("bore",0.0))
	if kind in GEARS and kind not in ["rack","worm"]:
		var count:=float(p.teeth)
		diameter=maxf(diameter,bore*2.0002*(count+(5.0 if kind=="internal_gear" else 2.0))/maxf(count-2.5,1.0))
	elif kind=="worm":diameter=maxf(diameter,bore*2.0002)
	elif kind!="rack":diameter=maxf(diameter,2.0002*maxf(bore,float(p.get("shaft_radius",0.0))))
	if kind=="rack":
		p.module=new_dimensions.x/(float(p.teeth)*PI)
		p.face_width=new_dimensions.z
		p.height=maxf(0.0001,new_dimensions.y-2.0*float(p.module))
	elif kind in GEARS:
		if kind=="worm":
			p.pitch_diameter=maxf(0.0001,diameter-2.0*float(p.module))
			p.length=new_dimensions.y
		else:
			p.module=diameter/(float(p.teeth)+(5.0 if kind=="internal_gear" else 2.0))
			p.face_width=maxf(.0001,new_dimensions.y-2.0*float(p.module)) if kind=="face_gear" else new_dimensions.y
	else:
		p.radius=diameter*0.5
		p.length=maxf(0.0001,new_dimensions.y-float(p.get("shaft_length",0.0)))
	return normalize(result)

## Uniform construction scale changes length-valued geometry, not electrical
## ratings, configured inertia, tooth counts or transmission constants.
static func scaled(part: Dictionary,factor: float) -> Dictionary:
	var result:=normalize(part)
	for key in ["width","depth","module","face_width","bore","radius","length","height","pitch_diameter","shaft_radius","shaft_length","travel","stroke","gap","link_length","crank_throw","rod_length"]:
		if result.parameters.has(key):result.parameters[key]=float(result.parameters[key])*factor
	return normalize(result)

static func _number_schema(key: String,label: String,minimum: float,maximum: float,step: float,unit: String="",integer: bool=false) -> Dictionary:
	return {"key":key,"label":label,"type":"int" if integer else "float","min":minimum,"max":maximum,"step":step,"unit":unit}

static func schema(part: Dictionary) -> Array:
	var p:=defaults(str(part.get("type","")))
	var out: Array=[]
	var definitions:={
		"crank_phase":["Cylinder phase (four-stroke cycle)",0.0,720.0,1.0,"°"],
		"seal_temperature":["Seal temperature rating",100.0,10000.0,10.0,"K"],
		"crank_throw":["Crank throw (half stroke)",.0001,1.0,.001,"m"],
		"rod_length":["Connecting rod length",.0002,5.0,.001,"m"],
		"pressure_rating":["Seal pressure rating",101325.0,10000000.0,1000.0,"Pa"],
		"seal_leak":["Seal leakage",0.0,.001,1e-9,"m³/s/kPa"],
		"heat_loss":["Thermal relaxation",0.0,100.0,.01,"s⁻¹"],
		"initial_fill":["Initial reservoir fill",0.0,1.0,.01,""],
		"rated_rpm":["Turbine rated speed",1.0,60000.0,10.0,"RPM"],
		"medium":["Medium (0 gas / 1 water / 2 oil / 3 fuel)",0,3,1,"",true],
		"initial_pressure":["Initial absolute pressure",0.0,10000000.0,1000.0,"Pa"],
		"initial_temperature":["Initial temperature",150.0,1000.0,1.0,"K"],
		"conductance":["Flow conductance",1e-12,.001,1e-9,"m³/s/kPa"],
		"fuel_fraction":["Initial fuel vapor mole fraction",0.0,.1,.001,""],
		"opening":["Initial valve / pump opening",0.0,1.0,.01,""],
		"pump_head":["Pump pressure head",0.0,10000000.0,1000.0,"Pa"],
		"drive_force_limit":["Belt traction / chain tensile limit",.01,100000.0,.1,"N"],
		"slip_damping":["Sliding belt traction coefficient",.01,10000.0,.1,"N·s/m"],
		"rope_friction":["Rope groove friction",0.0,2.0,.01,""],
		"break_force":["Flexible link breaking force",.01,100000.0,.1,"N"],
		"guide_friction":["Sliding friction",0.0,10000.0,.01,"N"],
		"guide_damping":["Sliding damping",0.0,10000.0,.01,"N·s/m"],
		"guide_load":["Guide load rating",.01,100000.0,.1,"N"],
		"link_length":["Link rest length (0 = initial distance)",0.0,20.0,.001,"m"],
		"width":["Width",0.0001,10.0,0.001,"m"],"depth":["Depth",0.0001,10.0,0.001,"m"],
		"max_force":["Maximum grab force",0.01,10000.0,0.1,"N"],"grab_stiffness":["Grab stiffness",0.1,100000.0,1.0,"N/m"],"grab_damping":["Grab damping",0.0,10000.0,0.1,"N·s/m"],
		"teeth":["Teeth",3,256,1,"",true],"module":["Tooth spacing (module)",0.00005,0.05,0.0001,"m"],
		"face_width":["Face width",0.0001,2.0,0.001,"m"],"bore":["Bore radius",0.0,2.0,0.001,"m"],
		"radius":["Radius",0.0001,2.0,0.001,"m"],"length":["Length",0.0001,10.0,0.001,"m"],
		"height":["Rack backing height",0.0001,2.0,0.001,"m"],"travel":["Rack half travel",0.001,10.0,0.001,"m"],
		"pitch_diameter":["Worm pitch diameter",0.001,2.0,0.001,"m"],"pressure_angle":["Pressure angle",14.0,30.0,0.5,"°"],
		"helix_angle":["Helix angle",5.0,45.0,1.0,"°"],"handedness":["Hand (+1 right / −1 left)",-1,1,2,"",true],
		"cone_angle":["Pitch cone angle",10.0,80.0,1.0,"°"],"starts":["Worm starts",1,8,1,"",true],
		"efficiency":["Mesh efficiency",0.1,1.0,0.01,""],"friction":["Coulomb friction",0.0,100.0,0.00001,"N·m"],
		"damping":["Viscous damping",0.0,1000.0,0.00001,""],"inertia":["Inertia (0 = material)",0.0,1000.0,0.00001,"kg·m²"],
		"load_torque":["Resisting load",0.0,1000.0,0.01,"N·m"],"load_force":["Resisting load",0.0,10000.0,0.1,"N"],
		"initial_angle":["Initial angle",-360.0,360.0,1.0,"°"],"min_angle":["Minimum angle",-360.0,360.0,1.0,"°"],"max_angle":["Maximum angle",-360.0,360.0,1.0,"°"],
		"shaft_radius":["Shaft radius",0.0001,1.0,0.001,"m"],"shaft_length":["Shaft length",0.0001,2.0,0.001,"m"],
		"resistance":["Winding / contact resistance",0.0001,1e8,0.1,"Ω"],"off_resistance":["Open resistance",1e6,1e15,1e6,"Ω"],
		"inductance":["Winding inductance",0.000001,100.0,0.001,"H"],"kt":["Motor constant Kt = Ke",0.000001,10.0,0.001,"N·m/A"],"ke":["Back EMF constant",0.000001,10.0,0.001,"V·s/rad"],
		"max_current":["Current model limit",0.001,1000.0,0.1,"A"],"voltage":["Nominal supply",0.1,100.0,0.1,"V"],"stall_torque":["Servo stall torque",0.001,1000.0,0.01,"N·m"],
		"speed":["Servo maximum speed",1.0,3600.0,1.0,"°/s"],"gain":["Servo position gain",0.01,100.0,0.1,"s⁻¹"],
		"turns":["Coil turns",1,100000,1,"",true],"area":["Coil effective area",1e-8,1.0,0.00001,"m²"],"gap":["Magnetic air gap",0.0001,1.0,0.0001,"m"],
		"permeability":["Core relative permeability",1.0,10000.0,10.0,""],"saturation":["Core saturation",0.01,3.0,0.01,"T"],"pole_pairs":["Pole pairs",1,16,1,"",true],
		"stroke":["Solenoid stroke",0.0001,1.0,0.001,"m"],"mass":["Moving mass",0.00001,1000.0,0.01,"kg"],"spring":["Return spring",0.0,1e6,1.0,"N/m"],
		"field_tesla":["Nominal gap field",0.001,2.0,0.01,"T"],"range":["Supported field range",0.001,2.0,0.001,"m"],
		"segments":["Commutator segments",2,32,2,"",true],"duty":["Contact duty",0.01,1.0,0.01,""],"phase":["Contact phase",-360.0,360.0,1.0,"°"],"contact_angle":["Cam closing angle",-360.0,360.0,1.0,"°"],
	}
	for key in p:
		if key=="ke":continue
		if p[key] is bool:
			out.append({"key":key,"label":("Allow "+key.right(1).to_upper()+" movement") if key.begins_with("allow_") else ("Allow back drive" if key=="backdrivable" else "Limit rotation"),"type":"bool"})
		elif definitions.has(key):
			var row: Array=definitions[key]
			if key=="mass" and part.get("type")=="solenoid" and Subparts.enabled(part):
				out.append(_number_schema(key,"Moving mass override (0 = material)",0.0,row[2],row[3],row[4]))
			else:
				var field:=_number_schema(key,row[0],row[1],row[2],row[3],row[4],row.size()>5 and row[5])
				field.default=p[key];out.append(field)
	return out

static func property_schema(kind: String) -> Array:
	return schema({"type":kind})

static func part_error(part: Dictionary) -> String:
	var kind:=str(part.get("type",""))
	if not CATALOG.has(kind):return "Unknown mechanical component"
	if not part.get("parameters") is Dictionary:return "Missing functional parameters"
	var expected:=defaults(kind)
	var p: Dictionary=part.parameters
	# Newly introduced ratings have defaults for existing saved components.
	var optional: Array=["pressure_rating","seal_leak","heat_loss","initial_fill","crank_phase","seal_temperature","break_force","drive_force_limit","slip_damping","rope_friction"]
	for key in expected:
		if not p.has(key) and key not in optional:return "Unknown or missing functional parameter"
	for key in p:
		if not expected.has(key):return "Unknown functional parameter"
	if p.has("ke") and (not (p.ke is float or p.ke is int) or not is_finite(float(p.ke)) or not is_equal_approx(float(p.ke),float(p.get("kt",0.0)))):return "Motor SI torque and back EMF constants must match"
	for field in schema(part):
		var value: Variant=p.get(field.key,expected.get(field.key))
		if field.type=="bool":
			if not value is bool:return "Invalid "+str(field.label)
		else:
			if not (value is int or value is float) or not is_finite(float(value)) or float(value)<float(field.min) or float(value)>float(field.max):return "Invalid "+str(field.label)
			if field.type=="int" and float(value)!=floor(float(value)):return "Expected an integer "+str(field.label)
	if p.has("handedness") and int(p.handedness) not in [-1,1]:return "Choose left (−1) or right (+1) handed teeth"
	if p.has("segments") and int(p.segments)%2!=0:return "A commutator needs an even segment count"
	if p.has("min_angle") and float(p.min_angle)>=float(p.max_angle):return "Rotation limits must have positive range"
	if p.has("min_angle") and (kind=="servo" or p.get("limited",false)) and (float(p.initial_angle)<float(p.min_angle) or float(p.initial_angle)>float(p.max_angle)):return "Initial angle is outside rotation limits"
	var dim:=derived_dimensions(kind,p)
	if not dim.is_finite() or minf(dim.x,minf(dim.y,dim.z))<0.0001 or maxf(dim.x,maxf(dim.y,dim.z))>20.0:return "Mechanical dimensions are outside construction limits"
	if _v(part.get("dimensions",[])).distance_to(dim)>maxf(0.0000001,dim.length()*0.000001):return "Dimensions do not match functional parameters"
	var outer:=minf(dim.x,dim.z)*0.5
	if kind in GEARS and kind not in ["rack","worm"]:outer=pitch_radius(part)-1.25*float(p.module)
	if p.has("bore") and float(p.bore)>=outer:return "Bore must fit inside the component root diameter"
	if p.has("shaft_radius") and float(p.shaft_radius)>=float(p.radius):return "Output shaft must fit inside its housing"
	if kind=="crankshaft" and (float(p.crank_throw)>float(p.radius)*.75 or float(p.crank_throw)<float(p.bore)*1.2 or float(p.rod_length)<=float(p.crank_throw)*1.1):return "Crank throw must clear its bore and fit the disk; connecting rod must exceed the throw"
	if kind in FLUID_TYPES:
		var fluid_error:=Fluid.parameter_error(kind,p)
		if not fluid_error.is_empty():return fluid_error
	if kind=="bevel_gear" and float(p.face_width)>pitch_radius(part)/sin(deg_to_rad(float(p.cone_angle)))*0.45:return "Bevel face width exceeds its pitch cone"
	return Subparts.error(part)

static func _width(part: Dictionary) -> float:
	return _v(part.dimensions).y

static func _module_match(a: Dictionary,b: Dictionary) -> bool:
	var ap: Dictionary=a.parameters
	var bp: Dictionary=b.parameters
	return is_equal_approx(float(ap.get("module",0.0)),float(bp.get("module",0.0))) and absf(float(ap.get("pressure_angle",20.0))-float(bp.get("pressure_angle",20.0)))<0.01

static func _edge(a: Dictionary,b: Dictionary,kind: String,ratio: float,efficiency: float=1.0) -> Dictionary:
	return {"a":str(a.id),"b":str(b.id),"kind":kind,"ratio":ratio,"efficiency":efficiency}

## ratio is velocity(b)/velocity(a), signed in each part's local axis.
## A rack's velocity is m/s, so its edge ratio has metres/radian units.
static func engagement(a: Dictionary,b: Dictionary) -> Dictionary:
	var ak:=str(a.get("type",""))
	var bk:=str(b.get("type",""))
	if ak not in GEARS or bk not in GEARS or not _module_match(a,b):return {}
	var ap: Dictionary=a.parameters
	var bp: Dictionary=b.parameters
	var aa:=axis(a)
	var ba:=axis(b)
	var offset:=_v(b.position)-_v(a.position)
	var axial:=offset.dot(aa)
	var radial:=(offset-aa*axial).length()
	var tolerance:=maxf(0.00002,float(ap.module)*0.15)
	var alignment:=aa.dot(ba)
	var direction:=1.0 if alignment>=0.0 else -1.0
	var efficiency:=minf(float(ap.get("efficiency",0.97)),float(bp.get("efficiency",0.97)))
	if ak=="face_gear" or bk=="face_gear":
		if ak=="spur_gear" and bk=="face_gear":
			var reversed:=engagement(b,a)
			return {} if reversed.is_empty() else _edge(a,b,"face",1.0/float(reversed.ratio),efficiency)
		if ak!="face_gear" or bk!="spur_gear" or absf(alignment)>.005:return {}
		var radial_axis: Vector3=offset-aa*axial
		if radial_axis.length()<1e-9:return {}
		radial_axis=radial_axis.normalized()
		if absf(radial_axis.dot(ba))<.999:return {}
		if absf(radial-pitch_radius(a))>tolerance:return {}
		if absf(axial-float(ap.face_width)*.5-pitch_radius(b))>tolerance:return {}
		return _edge(a,b,"face",signf(radial_axis.dot(ba))*float(ap.teeth)/float(bp.teeth),efficiency)
	if ak=="rack":
		if bk=="rack":return {}
		var inverted:=engagement(b,a)
		if not inverted.is_empty():return _edge(a,b,"rack",1.0/float(inverted.ratio),efficiency)
		return {}
	if bk=="rack":
		if ak not in ["spur_gear","helical_gear"]:return {}
		var rb:=orientation(b)
		# Rack tooth face is local +Y, pinion axis local Z of the rack.
		if absf(aa.dot(rb.z))<0.999:return {}
		var local:=rb.inverse()*(-offset)
		var rack_pitch_y:=float(bp.height)*0.5
		if absf(local.y-(rack_pitch_y+pitch_radius(a)))>tolerance:return {}
		if absf(local.z)>0.5*(_width(a)+float(bp.face_width))-tolerance:return {}
		if absf(local.x)>_v(b.dimensions).x*0.5-float(bp.module):return {}
		return _edge(a,b,"rack",-signf(aa.dot(rb.z))*pitch_radius(a),efficiency)
	if ak=="worm_wheel" and bk=="worm":
		var inverse:=engagement(b,a)
		if inverse.is_empty():return {}
		var swapped:=_edge(a,b,"worm",1.0/float(inverse.ratio),efficiency)
		swapped.worm=b.id
		swapped.backdrivable=bp.backdrivable
		return swapped
	if ak=="worm" and bk=="worm_wheel":
		if absf(alignment)>0.01 or int(ap.handedness)!=int(bp.handedness):return {}
		var normal:=aa.cross(ba).normalized()
		var center_distance:=absf(offset.dot(normal))
		if absf(center_distance-pitch_radius(a)-pitch_radius(b))>tolerance:return {}
		if absf(offset.dot(aa))>_width(a)*0.5-tolerance or absf(offset.dot(ba))>_width(b)*0.5+tolerance:return {}
		var result:=_edge(a,b,"worm",-signf(offset.dot(normal))*float(ap.handedness)*float(ap.starts)/float(bp.teeth),efficiency)
		result.worm=a.id
		result.backdrivable=ap.backdrivable
		return result
	if ak=="bevel_gear" and bk=="bevel_gear":
		# Pitch cones meet at a shared apex; the sum of cone angles equals
		# the angle between the two outward shaft axes.
		var angle:=acos(clampf(alignment,-1.0,1.0))
		if absf(angle-deg_to_rad(float(ap.cone_angle)+float(bp.cone_angle)))>deg_to_rad(0.5):return {}
		var apex_a:=_v(a.position)+aa*pitch_radius(a)/tan(deg_to_rad(float(ap.cone_angle)))
		var apex_b:=_v(b.position)+ba*pitch_radius(b)/tan(deg_to_rad(float(bp.cone_angle)))
		if apex_a.distance_to(apex_b)>tolerance:return {}
		if absf(pitch_radius(a)/sin(deg_to_rad(float(ap.cone_angle)))-pitch_radius(b)/sin(deg_to_rad(float(bp.cone_angle))))>tolerance:return {}
		return _edge(a,b,"bevel",-float(ap.teeth)/float(bp.teeth),efficiency)
	if ak in ["bevel_gear","worm","worm_wheel"] or bk in ["bevel_gear","worm","worm_wheel"]:return {}
	if absf(alignment)<0.999 or absf(axial)>=0.5*(_width(a)+_width(b))-tolerance:return {}
	if ak=="internal_gear" and bk=="internal_gear":return {}
	if ak=="helical_gear" or bk=="helical_gear":
		if ak!="helical_gear" or bk!="helical_gear":return {}
		if absf(float(ap.helix_angle)-float(bp.helix_angle))>0.01 or int(ap.handedness)!=-int(bp.handedness)*int(direction):return {}
	var internal:=ak=="internal_gear" or bk=="internal_gear"
	var distance:=absf(pitch_radius(a)-pitch_radius(b)) if internal else pitch_radius(a)+pitch_radius(b)
	if internal:
		var ring: Dictionary=a if ak=="internal_gear" else b
		var pinion: Dictionary=b if ak=="internal_gear" else a
		if int(ring.parameters.teeth)-int(pinion.parameters.teeth)<6:return {}
	if absf(radial-distance)>tolerance:return {}
	return _edge(a,b,"internal" if internal else "gear",direction*(1.0 if internal else -1.0)*float(ap.teeth)/float(bp.teeth),efficiency)

static func _shaft_radius(part: Dictionary) -> float:
	var p: Dictionary=part.get("parameters",{})
	return float(p.get("shaft_radius",p.get("radius",0.0)))

static func _shaft_interval(part: Dictionary) -> Vector2:
	var p: Dictionary=part.parameters
	var half:=_width(part)*0.5
	if str(part.type) in ["dc_motor","servo","generator","fluid_turbine"]:return Vector2(half-float(p.shaft_length),half)
	return Vector2(-half,half)

## Face-bonded coaxial discs form one rotor, unlike meshing teeth.
static func coaxial_connection(a: Dictionary,b: Dictionary) -> Dictionary:
	var discs:=["rotor","pulley","sprocket","crankshaft","spur_gear","helical_gear","bevel_gear","face_gear","worm_wheel","internal_gear"]
	if a.get("type","") not in discs or b.get("type","") not in discs:return {}
	var aa:=axis(a)
	var alignment:=aa.dot(axis(b))
	if absf(alignment)<0.999999:return {}
	var offset:=_v(b.position)-_v(a.position)
	var axial:=offset.dot(aa)
	var tolerance:=maxf(0.000002,minf(float(a.parameters.get("module",.001)),float(b.parameters.get("module",.001)))*.01)
	if (offset-aa*axial).length()>tolerance or absf(absf(axial)-(_width(a)+_width(b))*.5)>tolerance:return {}
	var inner: float=0.0
	var outer: float=INF
	for part in [a,b]:
		var radius:=float(part.dimensions[0])*.5
		var hole:=float(part.parameters.get("bore",0.0))
		if part.type=="internal_gear":hole=pitch_radius(part)+1.25*float(part.parameters.module)
		elif part.type in GEARS:radius=pitch_radius(part)-1.25*float(part.parameters.module)
		inner=maxf(inner,hole);outer=minf(outer,radius)
	if outer-inner<=tolerance:return {}
	return _edge(a,b,"shaft",1.0 if alignment>=0.0 else -1.0)

static func shaft_connection(a: Dictionary,b: Dictionary) -> Dictionary:
	var ak:=str(a.get("type",""))
	var bk:=str(b.get("type",""))
	if ak not in ["shaft","hinge","dc_motor","servo","generator","fluid_turbine"]:
		if bk not in ["shaft","hinge","dc_motor","servo","generator","fluid_turbine"]:return coaxial_connection(a,b)
		var reverse:=shaft_connection(b,a)
		return {} if reverse.is_empty() else _edge(a,b,str(reverse.kind),float(reverse.ratio),float(reverse.efficiency))
	if bk not in ROTARY and bk not in ["bearing","commutator"]:return {}
	var aa:=axis(a)
	var alignment:=aa.dot(axis(b))
	var offset:=_v(b.position)-_v(a.position)
	var axial:=offset.dot(aa)
	if absf(alignment)<0.999:return {}
	var radial_error:=(offset-aa*axial).length()
	var shaft_radius:=_shaft_radius(a)
	var receiving_bore:=bk not in ["shaft","hinge","dc_motor","servo","generator","fluid_turbine"]
	# Allow assembly-scale alignment error, bounded by actual bore clearance.
	# For two solid shafts retain the original strict coaxial tolerance.
	var bore:=float(b.parameters.get("bore",0.0))
	var allowance:=clampf(shaft_radius*0.01,0.00001,0.0001)
	var radial_limit:=minf(maxf(0.00005,shaft_radius*0.1),maxf(0.0,bore-shaft_radius)+allowance) if receiving_bore else 0.00005
	if radial_error>radial_limit:return {}
	var ai:=_shaft_interval(a)
	var bi:=_shaft_interval(b) if bk in ["shaft","hinge","dc_motor","servo","generator","fluid_turbine"] else Vector2(-_width(b)*0.5,_width(b)*0.5)
	if alignment<0.0:bi=Vector2(-bi.y,-bi.x)
	bi+=Vector2.ONE*axial
	if ai.y<bi.x-0.00005 or bi.y<ai.x-0.00005:return {}
	# Bore permission is confined to the output shaft, never the motor housing.
	if ak in ["dc_motor","servo","generator","fluid_turbine"] and bi.x<ai.x-0.00005:return {}
	if bk in ["dc_motor","servo","generator","fluid_turbine"]:
		if alignment>=0.0 and ai.x<bi.x-0.00005:return {}
		if alignment<0.0 and ai.y>bi.y+0.00005:return {}
	if receiving_bore:
		if bore<=0.0 or shaft_radius+radial_error>bore+allowance:return {}
	return _edge(a,b,"bearing" if bk=="bearing" else "shaft",1.0 if alignment>=0.0 else -1.0)

static func allowed_overlap(a: Dictionary,b: Dictionary) -> bool:
	if (a.type=="linear_rail" and b.type=="linear_carriage") or (a.type=="linear_carriage" and b.type=="linear_rail"):
		return not guide_pair(a if a.type=="linear_rail" else b,b if b.type=="linear_carriage" else a).is_empty()
	if a.type in ["physical_input","attachment_hook"] or b.type in ["physical_input","attachment_hook"]:return true
	if not engagement(a,b).is_empty():return true
	if not shaft_connection(a,b).is_empty():return true
	# Coils may surround a core, but may not swallow an arbitrary component.
	var coil: Dictionary=a if a.get("type")=="coil" else b
	var core: Dictionary=b if coil==a else a
	if coil.get("type")=="coil" and core.get("type")=="magnetic_core":
		var delta:=_v(core.position)-_v(coil.position)
		return absf(axis(coil).dot(axis(core)))>0.999 and (delta-axis(coil)*delta.dot(axis(coil))).length()+float(core.parameters.radius)<=float(coil.parameters.bore) and absf(delta.dot(axis(coil)))<(_width(core)+_width(coil))*0.5
	return false

## Place a bore over the actual output interval, not the motor centre.
## Preserve the nearest permissible axial position and keep it out of the housing.
static func _snap_bore(part: Dictionary,target: Dictionary) -> Dictionary:
	if str(target.type) not in ["shaft","hinge","dc_motor","servo","generator","fluid_turbine"]:return {}
	if str(part.type) not in ROTARY and str(part.type) not in ["bearing","commutator"]:return {}
	if str(part.type) in ["shaft","hinge","dc_motor","servo","generator","fluid_turbine"]:return {}
	var shaft_radius:=_shaft_radius(target)
	if shaft_radius>float(part.parameters.get("bore",0.0)):return {}
	var result:=part.duplicate(true)
	var interval:=_shaft_interval(target)
	var half:=_width(part)*0.5
	var insertion:=minf(half,minf(shaft_radius,interval.y-interval.x)*0.5)
	var lower:=interval.x-half+insertion
	if str(target.type) in ["dc_motor","servo","generator","fluid_turbine"]:lower=interval.x+half
	var upper:=interval.y+half-insertion
	if lower>upper:return {}
	var axis_vector:=axis(target)
	var axial:=clampf((_v(part.position)-_v(target.position)).dot(axis_vector),lower,upper)
	result.position=_enc(_v(target.position)+axis_vector*axial)
	result.rotation=target.rotation.duplicate()
	return result if not shaft_connection(target,result).is_empty() else {}

## Match only tooth-system parameters; tooth count and electrical ratings
## are independent. This is an explicit editing operation, not auto-resizing
## a part while it passes near another gear.
static func resize_gear_preserve_module(part: Dictionary,diameter: float) -> Dictionary:
	if part.type not in GEARS or part.type in ["worm","rack"] or not is_finite(diameter) or diameter<=0.0:return {}
	var result:=part.duplicate(true)
	result.parameters.teeth=clampi(roundi(diameter/float(result.parameters.module)),3,256)
	result=normalize(result)
	return result if part_error(result).is_empty() else {}

static func fit_bore_to_shaft(part: Dictionary,target: Dictionary) -> Dictionary:
	if not part.get("parameters",{}).has("bore") or target.get("type","") not in ["shaft","hinge","dc_motor","servo","generator","fluid_turbine"]:return {}
	var next:=part.duplicate(true)
	next.parameters.bore=_shaft_radius(target)
	next=normalize(next)
	if not part_error(next).is_empty():return {}
	return _snap_bore(next,target)

static func match_gear(part: Dictionary,target: Dictionary) -> Dictionary:
	if part.type not in GEARS or target.type not in GEARS:return {}
	if not part.parameters.has("module") or not target.parameters.has("module"):return {}
	var next:=part.duplicate(true)
	next.parameters.module=target.parameters.module
	if next.parameters.has("pressure_angle") and target.parameters.has("pressure_angle"):
		next.parameters.pressure_angle=target.parameters.pressure_angle
	if part.type=="helical_gear" and target.type=="helical_gear":
		next.parameters.helix_angle=target.parameters.helix_angle
		next.parameters.handedness=-int(target.parameters.handedness)
	if part.type in ["worm","worm_wheel"] and target.type in ["worm","worm_wheel"]:
		next.parameters.handedness=target.parameters.handedness
	next=normalize(next)
	return next if part_error(next).is_empty() else {}

static func snap_to(part: Dictionary,target: Dictionary) -> Dictionary:
	var result:=part.duplicate(true)
	if not result.has("parameters") or not target.has("parameters"):return result
	var kind:=str(result.type)
	var target_kind:=str(target.type)
	if kind=="linear_carriage" and target_kind=="linear_rail":
		if float(result.parameters.bore)<float(target.parameters.radius) or _width(result)>_width(target):return result
		var reach:=(_width(target)-_width(result))*.5
		var axial:=(_v(part.position)-_v(target.position)).dot(axis(target))
		result.position=_enc(_v(target.position)+axis(target)*clampf(axial,-reach,reach))
		result.rotation=target.rotation.duplicate()
		return result
	var bore_snap:=_snap_bore(part,target)
	if not bore_snap.is_empty():return bore_snap
	if kind in ["shaft","hinge"] and target.parameters.has("bore") and target_kind not in ["shaft","hinge"]:
		var shaft_radius:=_shaft_radius(part)
		if shaft_radius>float(target.parameters.bore):return result
		result.rotation=target.rotation.duplicate()
		var axial:=(_v(part.position)-_v(target.position)).dot(axis(target))
		var reach:=(_width(part)+_width(target))*0.5-minf(_width(part),_width(target))*0.1
		result.position=_enc(_v(target.position)+axis(target)*clampf(axial,-reach,reach))
		return result
	if kind=="spur_gear" and target_kind=="face_gear":
		var n:=axis(target)
		var radial:=_v(part.position)-_v(target.position)
		radial-=n*radial.dot(n)
		if radial.length_squared()<1e-10:return result
		radial=radial.normalized()
		var basis:=Basis(n,radial,n.cross(radial)).orthonormalized()
		result.rotation=_enc(basis.get_euler()*180.0/PI)
		result.position=_enc(_v(target.position)+radial*pitch_radius(target)+n*(float(target.parameters.face_width)*.5+pitch_radius(part)))
		return result
	if kind=="face_gear" and target_kind=="spur_gear":
		var radial:=axis(target)
		var n:=axis(part)-radial*axis(part).dot(radial)
		if n.length_squared()<1e-10:n=orientation(target).x
		n=n.normalized()
		if (_v(target.position)-_v(part.position)).dot(radial)<0.0:radial=-radial
		var basis:=Basis(radial,n,radial.cross(n)).orthonormalized()
		result.rotation=_enc(basis.get_euler()*180.0/PI)
		result.position=_enc(_v(target.position)-radial*pitch_radius(part)-n*(float(part.parameters.face_width)*.5+pitch_radius(target)))
		return result
	if kind in ["spur_gear","helical_gear","internal_gear"] and target_kind in ["spur_gear","helical_gear","internal_gear"]:
		if absf(axis(part).dot(axis(target)))<.98:return result
		result.rotation=target.rotation.duplicate()
		var distance:=absf(pitch_radius(result)-pitch_radius(target)) if "internal_gear" in [kind,target_kind] else pitch_radius(result)+pitch_radius(target)
		var direction:=_v(result.position)-_v(target.position)
		direction-=axis(target)*direction.dot(axis(target))
		if direction.length()<0.00001:return result
		direction=direction.normalized()
		var axial:=(_v(part.position)-_v(target.position)).dot(axis(target))
		var reach:=(_width(part)+_width(target))*0.5-minf(_width(part),_width(target))*0.25
		if absf(axial)>reach+maxf(float(result.parameters.module)*3.0,_width(result)):return part.duplicate(true)
		result.position=_enc(_v(target.position)+direction*distance)
		if kind=="spur_gear" and target_kind=="spur_gear":
			# Involute teeth are centered at integer tooth phases. Rotate the
			# follower by less than half a tooth so a tooth faces a gap.
			var target_local:=orientation(target).inverse()*direction
			var own_local:=orientation(result).inverse()*(-direction)
			var target_phase:=fposmod(atan2(target_local.z,target_local.x)*float(target.parameters.teeth)/TAU,1.0)
			var own_phase:=fposmod(atan2(own_local.z,own_local.x)*float(result.parameters.teeth)/TAU,1.0)
			var turn:=wrapf(0.5-target_phase-own_phase,-0.5,0.5)*TAU/float(result.parameters.teeth)
			result.rotation=_enc((orientation(result)*Basis(Vector3.UP,turn)).get_euler()*180.0/PI)
		if kind=="helical_gear" and target_kind=="helical_gear":result.parameters.handedness=-int(target.parameters.handedness)
	elif kind=="bevel_gear" and target_kind=="bevel_gear":
		var target_cone:=deg_to_rad(float(target.parameters.cone_angle))
		var ratio:=pitch_radius(result)*sin(target_cone)/pitch_radius(target)
		if ratio>=1.0:return result
		var cone:=asin(ratio)
		result.parameters.cone_angle=rad_to_deg(cone)
		var radial:=_v(part.position)-_v(target.position)
		radial-=axis(target)*radial.dot(axis(target))
		if radial.length_squared()<1e-10:radial=orientation(target).x
		radial=radial.normalized()
		var direction:=axis(target)*cos(target_cone+cone)+radial*sin(target_cone+cone)
		var tangent:=axis(target).cross(radial).normalized()
		var basis:=Basis(tangent,direction,tangent.cross(direction)).orthonormalized()
		result.rotation=_enc(basis.get_euler()*180.0/PI)
		var apex:=_v(target.position)+axis(target)*pitch_radius(target)/tan(target_cone)
		result.position=_enc(apex-direction*pitch_radius(result)/tan(cone))
	elif (kind=="worm" and target_kind=="worm_wheel") or (kind=="worm_wheel" and target_kind=="worm"):
		var direction:=orientation(target).x
		var basis:=Basis(orientation(target).z,direction,orientation(target).z.cross(direction)).orthonormalized()
		result.rotation=_enc(basis.get_euler()*180.0/PI)
		result.parameters.handedness=target.parameters.handedness
		var normal:=axis(target).cross(direction).normalized()
		result.position=_enc(_v(target.position)+normal*(pitch_radius(result)+pitch_radius(target)))
	elif kind=="spur_gear" and target_kind=="rack":
		var basis:=Basis(orientation(target).x,orientation(target).z,-orientation(target).y)
		result.rotation=_enc(basis.get_euler()*180.0/PI)
		result.position=_enc(_v(target.position)+orientation(target).y*(float(target.parameters.height)*0.5+pitch_radius(result)))
	elif kind=="rack" and target_kind=="spur_gear":
		var basis:=Basis(orientation(target).x,-orientation(target).z,orientation(target).y)
		result.rotation=_enc(basis.get_euler()*180.0/PI)
		result.position=_enc(_v(target.position)-basis.y*(float(result.parameters.height)*0.5+pitch_radius(target)))
	elif kind in ["shaft","hinge"] and (target_kind in ROTARY or target_kind in ["bearing","commutator"]):
		result.rotation=target.rotation.duplicate()
		result.position=target.position.duplicate()
	return result

static func _touching(a: Dictionary,b: Dictionary) -> bool:
	var ac:=_v(a.position)
	var bc:=_v(b.position)
	var ah:=_v(a.dimensions)*0.5
	var bh:=_v(b.dimensions)*0.5
	var ar:=orientation(a)
	var br:=orientation(b)
	var axes: Array[Vector3]=[ar.x,ar.y,ar.z,br.x,br.y,br.z]
	for i in 3:
		for j in 3:
			var cross:=ar[i].cross(br[j])
			if cross.length_squared()>0.000001:axes.append(cross.normalized())
	for n in axes:
		var extent:=absf(n.dot(ar.x))*ah.x+absf(n.dot(ar.y))*ah.y+absf(n.dot(ar.z))*ah.z+absf(n.dot(br.x))*bh.x+absf(n.dot(br.y))*bh.y+absf(n.dot(br.z))*bh.z
		if absf((bc-ac).dot(n))>extent+0.00005:return false
	return true

static func joint_error(design: Dictionary) -> String:
	var joints: Variant=design.get("joints",[])
	if not joints is Array or joints.size()>MAX_JOINTS:return "Too many or invalid mechanical joints"
	var parts:={}
	for part in design.get("parts",[]):parts[str(part.get("id",""))]=part
	var used:={}
	var follower_parent:={}
	var hook_mounts: Dictionary={}
	var flexible_pairs: Dictionary={}
	var crank_owners: Dictionary={}
	var timing_targets: Dictionary={}
	var guides: Dictionary={};var rope_ends: Dictionary={}
	for joint in joints:
		if not joint is Dictionary or joint.size()!=3 or not joint.get("a") is String or not joint.get("b") is String or not joint.get("kind") is String:return "Invalid mechanical joint"
		if joint.a==joint.b or not parts.has(joint.a) or not parts.has(joint.b):return "Mechanical joint has a missing component"
		var a: Dictionary=parts[joint.a]
		var b: Dictionary=parts[joint.b]
		var signature:=str(joint.kind)+":"+str(joint.a)+":"+str(joint.b)
		if used.has(signature):return "Duplicate mechanical joint"
		used[signature]=true
		if b.type=="attachment_hook" and joint.kind in ["fixed","rotor","hinge","slider"]:
			if a.type=="attachment_hook" or hook_mounts.has(b.id):return "A hook needs a single physical mounting component"
			hook_mounts[b.id]=a.id
		match str(joint.kind):
			"rope_guide":
				if a.type!="attachment_hook" or b.type!="pulley":return "Select rope origin hook first, then a grooved pulley"
				if not guides.has(a.id):guides[a.id]=[]
				guides[a.id].append(b.id)
				if guides[a.id].size()>RopeRoute.MAX_GUIDES:return "A rope supports up to six guides"
			"intake_cam","exhaust_cam","fuel_cam","spark":
				var timing_error:=Fluid.timing_error(a,b,str(joint.kind))
				if not timing_error.is_empty():return timing_error
				if timing_targets.has(b.id):return "Each timed device has exactly one crank timing source"
				timing_targets[b.id]=true
			"crank":
				var issue:=crank_error(a,b)
				if not issue.is_empty():return issue
				if crank_owners.has(b.id) or crank_owners.has(a.id):return "Each piston and crank disk must have a single connecting rod"
				crank_owners[b.id]=a.id;crank_owners[a.id]=b.id
			"fluid","fuel_feed","turbine_out":
				var fluid_error:=Fluid.connection_error(a,b,str(joint.kind))
				if not fluid_error.is_empty():return fluid_error
				if joint.kind=="fluid" and used.has("fluid:"+str(joint.b)+":"+str(joint.a)):return "Duplicate fluid connection"
			"slider":
				if a.type not in CYLINDERS+["solenoid"] or not _touching(a,b):return "Select a linear actuator and its touching moving payload"
				if follower_parent.has(joint.b):return "A moving component cannot have two parents"
				follower_parent[joint.b]=joint.a
			"rope","spring","damper":
				if a.type!="attachment_hook" or b.type!="attachment_hook":return "Select two universal attachment hooks"
				if _v(a.position).distance_to(_v(b.position))<.0001:return "Flexible endpoints must be separated"
				var pair: String=str(a.id)+"|"+str(b.id) if str(a.id)<str(b.id) else str(b.id)+"|"+str(a.id)
				if flexible_pairs.has(pair):return "These endpoints already have a flexible link"
				flexible_pairs[pair]=true
				if joint.kind=="rope":
					if not rope_ends.has(a.id):rope_ends[a.id]=[]
					rope_ends[a.id].append(b.id)
			"belt","chain":
				if flexible_drive(a,b,str(joint.kind)).is_empty():return "Use matching parallel, coplanar, separated pulleys or compatible sprockets"
				var reverse:=str(joint.kind)+":"+str(joint.b)+":"+str(joint.a)
				if used.has(reverse):return "Duplicate flexible drive"
			"shaft":
				if shaft_connection(a,b).is_empty():return "Shaft joint needs aligned, touching shafts and compatible bores"
			"fixed":
				if not _touching(a,b):return "A fixed attachment must physically touch"
			"rotor","hinge":
				if str(a.type) not in ROTARY or not _touching(a,b):return "Attach the moving component to a touching rotor or hinge"
				if follower_parent.has(joint.b):return "A moving component cannot have two rotor parents"
				follower_parent[joint.b]=joint.a
			"magnetic":
				if str(a.type)!="coil" or str(b.type) not in ["magnet","magnetic_core"]:return "Magnetic coupling connects a winding to a permanent magnet or guided core"
				if str(b.type)=="magnet":
					if _v(a.position).distance_to(_v(b.position))>float(b.parameters.range):return "Winding is outside the supported magnetic gap"
				else:
					var offset:=_v(b.position)-_v(a.position)
					if absf(axis(a).dot(axis(b)))<0.999 or (offset-axis(a)*offset.dot(axis(a))).length()>0.00005 or float(b.parameters.radius)>float(a.parameters.bore):return "A guided magnetic core must fit the winding bore and axis"
					if absf(offset.dot(axis(a)))>(_width(a)+_width(b))*0.5+float(b.parameters.stroke):return "Magnetic core is beyond its supported linear guide"
			"commutator":
				if str(a.type) not in ROTARY or str(b.type) not in ["commutator","contact"] or _v(a.position).distance_to(_v(b.position))>maxf(0.1,_v(a.dimensions).length()):return "Contact cam must be mounted beside its rotor"
			_:return "Unknown mechanical joint kind"
	for source in guides:
		if rope_ends.get(source,[]).size()!=1:return "A guided rope origin needs exactly one outgoing rope"
		var route_guides: Array=[]
		for guide_id in guides[source]:route_guides.append(RopeRoute.guide(parts[guide_id]))
		if RopeRoute.solve(_v(parts[source].position),_v(parts[rope_ends[source][0]].position),route_guides).is_empty():return "Rope guide route needs separated pulleys with compatible groove tangents"
	for id in follower_parent:
		var seen:={id:true}
		var cursor: String=follower_parent[id]
		while follower_parent.has(cursor):
			if seen.has(cursor):return "Rotating assembly joints form a cycle"
			seen[cursor]=true
			cursor=follower_parent[cursor]
	for joint in joints:
		if joint.kind in ["rope","spring","damper"] and (not hook_mounts.has(joint.a) or not hook_mounts.has(joint.b)):return "Mount both hooks to components before linking them"
	return ""

## Ideal no-slip open belt / roller-chain transmission.
## Ideal slider crank: the piston extends toward the crank, with a
## constant-length connecting rod and a defined outer dead centre.
static func align_crank(crank: Dictionary,cylinder: Dictionary) -> Dictionary:
	if crank.type!="crankshaft" or cylinder.type not in CYLINDERS:return {}
	var result:=cylinder.duplicate(true)
	var basis:=orientation(crank)
	var p: Dictionary=crank.parameters
	var direction:=basis.x
	var y: Vector3=-direction
	var x: Vector3=basis.y
	var z:=x.cross(y).normalized()
	var rotation:=Basis(x,y,z).orthonormalized()
	var plane:=_v(crank.position)+basis.y*float(p.length)*.35
	var cap:=plane+direction*(float(p.rod_length)+float(p.crank_throw))
	result.position=_enc(cap-y*float(cylinder.parameters.length)*.5)
	result.rotation=_enc(rotation.get_euler()*180.0/PI)
	return result

static func crank_error(a: Dictionary,b: Dictionary) -> String:
	if a.type!="crankshaft" or b.type not in CYLINDERS:return "Connect crankshaft first, then a pressure piston"
	if float(b.parameters.stroke)+1e-8<2.0*float(a.parameters.crank_throw):return "Piston stroke must accommodate twice the crank throw"
	var aligned:=align_crank(a,b)
	if _v(aligned.position).distance_to(_v(b.position))>.00005 or axis(aligned).dot(axis(b))<.99999:return "Align piston to the crank rod plane and outer dead centre"
	return ""

## Return extension and dx/dtheta. Virtual work reflects pressure force
## into crank torque; the rigid rod length is enforced at every step.
static func crank_kinematics(theta: float,throw_radius: float,rod: float) -> Vector2:
	var sine:=sin(theta);var cosine:=cos(theta)
	var root:=sqrt(maxf(1e-16,rod*rod-throw_radius*throw_radius*sine*sine))
	return Vector2(rod+throw_radius-throw_radius*cosine-root,throw_radius*sine+throw_radius*throw_radius*sine*cosine/root)

static func flexible_drive(a: Dictionary,b: Dictionary,kind: String) -> Dictionary:
	var expected: String="pulley" if kind=="belt" else "sprocket"
	if a.type!=expected or b.type!=expected:return {}
	var aa:=axis(a);var bb:=axis(b)
	var offset:=_v(b.position)-_v(a.position)
	if absf(aa.dot(bb))<.999 or absf(offset.dot(aa))>minf(_width(a),_width(b))*.2:return {}
	var ra:=float(a.parameters.radius);var rb:=float(b.parameters.radius)
	if (offset-aa*offset.dot(aa)).length()<=ra+rb:return {}
	var ratio:=ra/rb
	if kind=="chain":
		var ta:=int(a.parameters.teeth);var tb:=int(b.parameters.teeth)
		var pitch_a:=2.0*ra*sin(PI/ta);var pitch_b:=2.0*rb*sin(PI/tb)
		if absf(pitch_a-pitch_b)>maxf(pitch_a,pitch_b)*.005:return {}
		ratio=float(ta)/float(tb)
	return _edge(a,b,kind,ratio*signf(aa.dot(bb)),minf(float(a.parameters.efficiency),float(b.parameters.efficiency)))

static func connections(parts: Array,joints: Array=[]) -> Dictionary:
	var edges: Array=[]
	var diagnostics: Array=[]
	var by_id:={}
	for part in parts:by_id[str(part.id)]=part
	var spatial: Array=[]
	for part in parts:
		if str(part.get("type","")) not in ROTARY and str(part.get("type","")) not in ["bearing","rack","commutator"]:continue
		var size:=_v(part.dimensions)
		var bounds: AABB=Transform3D(orientation(part),_v(part.position))*AABB(-size*0.5,size)
		spatial.append({"part":part,"bounds":bounds.grow(0.0005)})
	var sweep_axis:=0
	if not spatial.is_empty():
		var envelope: AABB=spatial[0].bounds
		var combined:=Vector3.ZERO
		for row in spatial:
			var bounds: AABB=row.bounds
			envelope=envelope.merge(bounds);combined+=bounds.size
		sweep_axis=(envelope.size/combined.max(Vector3.ONE*.000001)).max_axis_index()
	spatial.sort_custom(func(a,b):return a.bounds.position[sweep_axis]<b.bounds.position[sweep_axis])
	for i in spatial.size():
		for j in range(i+1,spatial.size()):
			if spatial[j].bounds.position[sweep_axis]>spatial[i].bounds.end[sweep_axis]:break
			if not spatial[i].bounds.intersects(spatial[j].bounds):continue
			var a: Dictionary=spatial[i].part
			var b: Dictionary=spatial[j].part
			# Keep graph edge identities stable as rotating AABBs change order.
			if str(a.id)>str(b.id):
				var swap:=a;a=b;b=swap
			var edge:=engagement(a,b)
			if edge.is_empty():edge=shaft_connection(a,b)
			if not edge.is_empty():edges.append(edge)
			elif str(a.get("type","")) in GEARS and str(b.get("type","")) in GEARS and _touching(a,b):
				var cause: String="Tooth spacing or pressure angle differs" if not _module_match(a,b) else "Incompatible axes, centre distance or gear type"
				diagnostics.append(cause+": "+str(a.name)+" / "+str(b.name))
	for joint in joints:
		if not by_id.has(joint.get("a")) or not by_id.has(joint.get("b")):continue
		var a: Dictionary=by_id[joint.a]
		var b: Dictionary=by_id[joint.b]
		if str(joint.get("kind")) in ["belt","chain"]:
			var flexible:=flexible_drive(a,b,str(joint.kind))
			if not flexible.is_empty():edges.append(flexible)
		if str(joint.get("kind"))=="shaft":
			var edge:=shaft_connection(a,b)
			if not edge.is_empty() and not edges.any(func(e):return (e.a==edge.a and e.b==edge.b) or (e.a==edge.b and e.b==edge.a)):edges.append(edge)
	return {"edges":edges,"diagnostics":diagnostics}

## Contacts are serialized in the existing blueprint with the local face IDs.
## Interpret the exposed shaft/rod contact separately from casing contact.
## No new save format, IDs, or client-only attachment state are required.
static func _cap_intersects(source: Dictionary,payload: Dictionary,radius: float) -> bool:
	var cap:=_v(source.position)+axis(source)*_width(source)*0.5
	var local:=orientation(payload).inverse()*(cap-_v(payload.position))
	var half:=_v(payload.dimensions)*0.5
	var closest:=Vector3(clampf(local.x,-half.x,half.x),clampf(local.y,-half.y,half.y),clampf(local.z,-half.z,half.z))
	return local.distance_to(closest)<=radius+0.00001

## A hook or grab volume belongs to the actual surface it touches:
## stationary motor/hinge housing is not the same thing as its moving output.
static func marker_mount_kind(parent: Dictionary,contact: Vector3) -> String:
	var kind:=str(parent.type)
	var local:=orientation(parent).inverse()*(contact-_v(parent.position))
	var radial:=Vector2(local.x,local.z).length()
	if kind in ["dc_motor","generator","servo","fluid_turbine"]:
		var p: Dictionary=parent.parameters
		var housing_end: float=(float(p.length)-float(p.shaft_length))*.5
		return "rotor" if local.y>housing_end+.000001 and radial<=float(p.shaft_radius)*1.1 else "fixed"
	if kind=="hinge":
		var p: Dictionary=parent.parameters
		if absf(local.y)<=float(p.length)*.23+.00001:return "hinge"
		if local.y>float(p.length)*.38 and radial<=float(p.radius)*.57:return "hinge"
		return "fixed"
	if kind in CYLINDERS+["solenoid"]:
		var p: Dictionary=parent.parameters
		return "slider" if local.y>float(p.length)*.20+.000001 and radial<=float(p.radius)*.36 else "fixed"
	if kind in ROTARY and kind not in ["bearing"]:return "rotor"
	return "fixed"

static func _moving_contact(source: Dictionary,payload: Dictionary,face: int) -> String:
	var kind:=str(source.type)
	# Bore engagement is already a transmission edge. Do not double-drive it.
	if allowed_overlap(source,payload):return ""
	# An offset gear is not a shaft-mounted follower. Coaxial gears are
	# already handled by transmission edges, never implicit rigid payloads.
	if str(payload.type) in GEARS and kind in GEARS:
		# Coaxial pairs are solved in the transmission graph. Offset face
		# bonds are rigid payloads, not free independently rotating gears.
		if face==3 and payload.type!="rack" and kind!="rack" and _cap_intersects(source,payload,_v(source.dimensions).x*.5):return "rotor"
		return ""
	if kind in ["dc_motor","generator","servo","fluid_turbine"] and face==3 and _cap_intersects(source,payload,_shaft_radius(source)):return "rotor"
	if (kind=="solenoid" or kind in CYLINDERS) and face==3 and _cap_intersects(source,payload,float(source.parameters.radius)*0.35):return "slider"
	# Positive spindle end rotates, while the negative mounting end and collars stay fixed.
	if kind=="hinge" and face==3 and _cap_intersects(source,payload,float(source.parameters.radius)*.55):return "hinge"
	if kind=="hinge" and face not in [2,3]:
		var local:=orientation(source).inverse()*(_v(payload.position)-_v(source.position))
		var half:=_v(payload.dimensions)*0.5
		var basis:=orientation(source).inverse()*orientation(payload)
		var span:=absf(basis.x.y)*half.x+absf(basis.y.y)*half.y+absf(basis.z.y)*half.z
		if absf(local.y)+span<=_width(source)*0.23+0.00005:return "hinge"
	# An exposed upper disc face can carry a rigid payload, while its lower
	# mounting face remains available for a stationary support.
	if kind in ["shaft","rotor","pulley","sprocket","crankshaft","spur_gear","helical_gear","bevel_gear","face_gear","worm_wheel","internal_gear"] and face==3 and str(payload.type) not in ["bearing","hinge","dc_motor","servo","generator","coil"]:
		var radius:=_v(source.dimensions).x*0.5
		if _cap_intersects(source,payload,radius):return "rotor"
	return ""

static func inferred_attachments(design: Dictionary) -> Array:
	var result: Array=[]
	var by_id: Dictionary={}
	for part in design.get("parts",[]):by_id[part.id]=part
	var explicit: Array=design.get("joints",[])
	for edge in design.get("attachments",[]):
		if not edge.has("a_face") or not edge.has("b_face") or not by_id.has(edge.a) or not by_id.has(edge.b):continue
		if explicit.any(func(j):return j.kind in ["rotor","hinge","shaft","slider"] and ((j.a==edge.a and j.b==edge.b) or (j.b==edge.a and j.a==edge.b))):continue
		var a: Dictionary=by_id[edge.a]
		var b: Dictionary=by_id[edge.b]
		var ab:=_moving_contact(a,b,int(edge.a_face))
		var ba:=_moving_contact(b,a,int(edge.b_face))
		if not ab.is_empty() and ba.is_empty():result.append({"a":a.id,"b":b.id,"kind":ab})
		elif not ba.is_empty() and ab.is_empty():result.append({"a":b.id,"b":a.id,"kind":ba})
	return result

static func physical_connections(parts: Array,joints: Array=[]) -> Array:
	var result: Array=connections(parts,joints).edges
	var kinds:={}
	for part in parts:kinds[part.id]=part.type
	for joint in joints:
		if joint.get("kind") not in ["magnetic","belt","chain","rope","rope_guide","spring","damper","fluid","fuel_feed","turbine_out"]+Fluid.TIMING_JOINTS:result.append(joint.duplicate(true))
		elif joint.kind=="magnetic" and kinds.get(joint.b,"")=="magnetic_core":result.append({"a":joint.a,"b":joint.b,"kind":"slider"})
	return result

static func mass(part: Dictionary) -> float:
	if part.type=="physical_input":return 0.000001
	if Subparts.enabled(part):return Subparts.mass(part)
	var p: Dictionary=part.get("parameters",{})
	if p.has("mass"):return float(p.mass)
	var density:=float(Materials.info(str(part.get("material","steel"))).get("density",7850.0))
	var dim:=_v(part.dimensions)
	if str(part.type)=="structural_block":return density*dim.x*dim.y*dim.z
	var radius:=minf(dim.x,dim.z)*0.5
	var bore:=float(p.get("bore",0.0))
	if str(part.type)=="internal_gear":bore=maxf(0.0,pitch_radius(part)-float(p.module)*1.25)
	return maxf(0.00001,density*PI*(radius*radius-bore*bore)*dim.y)

static func inertia(part: Dictionary) -> float:
	var p: Dictionary=part.get("parameters",{})
	if float(p.get("inertia",0.0))>0.0:return float(p.inertia)
	if Subparts.enabled(part):return Subparts.inertia(part)
	var radius:=minf(_v(part.dimensions).x,_v(part.dimensions).z)*0.5
	return maxf(1e-10,mass(part)*radius*radius*0.5)

var blueprint: Dictionary={}
var parts: Dictionary={}
var _states: Dictionary={}
var states: Dictionary:
	get:
		_sync_fast_states()
		return _states
var groups: Array=[]
var edges: Array=[]
var diagnostics: Array=[]
var time:=0.0
var paused:=false
var _kernel: RefCounted
var _magnetic: Dictionary={}
var _cams: Dictionary={}
var _core_drivers: Dictionary={}
var _followers: Array=[]
var _payload_members: Dictionary={}
var _locked_rotors: Dictionary={}
var _last_signals: Dictionary={}
var _manual_torque: Dictionary={}
var external_torques: Dictionary={}
var fluid_forces: Dictionary={}
var fluid_drive_torques: Dictionary={}
var _flex_links: Dictionary={}
var _flex_torques: Dictionary={}
var _flex_clock:=0.0
var _gear_links: Dictionary={}
var _gear_torques: Dictionary={}
var _gear_physics:=false
var _gear_limited:=false
var _spatial_signature: Dictionary={}
var spatial_rebuilds:=0
var _cranks: Dictionary={}
var _crank_torques: Dictionary={}
var fluid_stiffness: Dictionary={}
var external_emfs: Dictionary={}
var magnetic_mutuals: Dictionary={}
var payload_generation:=0
var _fast_ids: Array=[]
var _fast_input:=PackedFloat64Array()
var _auxiliary_ids: Array=[]
var _kernel_ready:=false
var _fast_indices: Dictionary={}
var _fast_output:=PackedFloat64Array()
var _state_dirty:=false
var _reference_angles: Dictionary={}
var _member_group: Dictionary={}
var _rest_poses: Dictionary={}
var _moving_pose_ids: Array=[]
var _observed_ids: Array=[]

# Only used when disposing or replacing the simulation, not for changing
# the backend in the middle of an integration step.
func release_native() -> void:
	if is_instance_valid(_kernel):_kernel.call("Release")
	_kernel=null
	_kernel_ready=false

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and is_instance_valid(_kernel):
		_kernel.call("Release")
		_kernel=null

func configure(design: Dictionary) -> String:
	release_native()
	blueprint=design.duplicate(true)
	parts.clear();_states.clear();groups.clear();edges.clear();diagnostics.clear();_magnetic.clear();_cams.clear();_core_drivers.clear();_followers.clear();_payload_members.clear();_locked_rotors.clear();_last_signals.clear();_manual_torque.clear();external_torques.clear();external_emfs.clear();magnetic_mutuals.clear();fluid_forces.clear();fluid_drive_torques.clear();fluid_stiffness.clear();_cranks.clear();_crank_torques.clear();_flex_links.clear();_flex_torques.clear();_flex_clock=0.0
	_gear_links.clear();_gear_torques.clear();_gear_limited=false
	_gear_physics=bool(design.get("simulation",{}).get("gear_physics",false))
	_spatial_signature.clear();spatial_rebuilds=0
	time=0.0
	paused=false
	_kernel_ready=false
	_reference_angles.clear();_member_group.clear()
	_rest_poses.clear();_moving_pose_ids.clear();_observed_ids.clear()
	_fast_ids.clear();_auxiliary_ids.clear();_fast_indices.clear();_fast_output.clear();_state_dirty=false
	if design.get("parts",[]).size()>MAX_PARTS:return "Mechanical component limit exceeded"
	var error:=joint_error(design)
	if not error.is_empty():return error
	for part in design.get("parts",[]):
		parts[str(part.id)]=part.duplicate(true)
		_rest_poses[str(part.id)]=Transform3D(orientation(part),_v(part.position))
		if str(part.type) in GEARS or str(part.type) in ["shaft","rotor","coil","pulley","sprocket","crankshaft","magnetic_core"]:_moving_pose_ids.append(str(part.id))
		if CATALOG.has(str(part.type)):_observed_ids.append(str(part.id))
		if CATALOG.has(str(part.type)):
			error=part_error(part)
			if not error.is_empty():return error
		var p: Dictionary=part.get("parameters",{})
		_reference_angles[str(part.id)]=deg_to_rad(float(p.get("initial_angle",0.0)))
		_states[str(part.id)]={"angle":deg_to_rad(float(p.get("initial_angle",0.0))),"omega":0.0,"rpm":0.0,"torque":0.0,"load":0.0,"displacement":0.0,"velocity":0.0,"force":0.0,"emf":0.0,"current":0.0,"power":0.0,"locked":false,"ratio":1.0,"field_tesla":0.0}
		if str(part.type) in ["coil","solenoid","magnetic_core"]+CYLINDERS:_auxiliary_ids.append(str(part.id))
	var compiled:=connections(design.parts,design.get("joints",[]))
	edges=compiled.edges
	diagnostics=compiled.diagnostics
	for edge in edges:
		if edge.kind not in ["belt","chain"]:continue
		var a: Dictionary=parts[edge.a];var b: Dictionary=parts[edge.b]
		var ra:=float(a.parameters.radius)*(.84 if edge.kind=="belt" else 1.0)
		var rb:=ra/absf(float(edge.ratio))
		var limit:=minf(float(a.parameters.get("drive_force_limit",500.0)),float(b.parameters.get("drive_force_limit",500.0)))
		var damping:=minf(float(a.parameters.get("slip_damping",30.0)),float(b.parameters.get("slip_damping",30.0)))
		_flex_links[_flex_key(edge)]={"edge":edge.duplicate(true),"a":edge.a,"b":edge.b,"kind":edge.kind,"ra":ra,"rb":rb,"sign":signf(float(edge.ratio)),"limit":limit,"damping":damping,"status":"engaged","available":true,"tension":0.0,"slip":0.0,"loss":0.0,"settled":0.0}
	for joint in design.get("joints",[]):
		if joint.kind=="crank":_cranks[joint.b]=joint.a
		match str(joint.kind):
			"magnetic":
				if parts[joint.b].type=="magnetic_core":
					if not _core_drivers.has(joint.b):_core_drivers[joint.b]=[]
					_core_drivers[joint.b].append(joint.a)
				else:
					if not _magnetic.has(joint.a):_magnetic[joint.a]=[]
					_magnetic[joint.a].append(joint.b)
			"commutator":_cams[joint.b]=joint.a
			"rotor","hinge","slider":_followers.append(joint.duplicate(true))
	_followers.append_array(inferred_attachments(design))
	_compile_payloads()
	edges=_sync_gear_contacts(edges)
	_append_payload_transmissions(edges)
	_compile_groups()
	if ClassDB.class_exists("CSharpScript"):
		var script: Variant=load("res://scripts/electronics/PrecisionMechanicalKernel.cs")
		if script!=null and script.can_instantiate():_kernel=script.new()
	if _kernel!=null and _kernel.has_method("Configure"):_configure_kernel()
	for id in _cranks:_step_fluid_cylinder(id,0.0)
	return ""

func _configure_kernel() -> void:
	_fast_ids.clear();_fast_indices.clear();_fast_output.clear();_state_dirty=false
	var group_data:=PackedFloat64Array()
	var members:=PackedFloat64Array()
	var worm_data:=PackedInt32Array()
	var indices:={}
	for group_index in groups.size():
		var group: Dictionary=groups[group_index]
		group_data.append_array(PackedFloat64Array([group.inertia,group.damping,group.friction,1.0 if group.locked else 0.0]))
		for id in group.ids:
			indices[id]=_fast_ids.size()
			_fast_indices[id]=_fast_ids.size()
			_fast_ids.append(id)
			var part: Dictionary=parts[id]
			var p: Dictionary=part.parameters
			var kind:=str(part.type)
			var code:=1 if kind in ["dc_motor","generator"] else 2 if kind=="coil" else 3 if kind=="servo" else 0
			var minimum:=-INF
			var maximum:=INF
			if kind=="servo" or (kind=="hinge" and p.limited):minimum=deg_to_rad(float(p.min_angle));maximum=deg_to_rad(float(p.max_angle))
			elif kind=="rack":minimum=-float(p.travel);maximum=float(p.travel)
			members.append_array(PackedFloat64Array([group_index,group.ratios[id],group.efficiencies[id],code,float(_reference_angles.get(id,0.0)),float(p.get("load_force",0.0) if kind=="rack" else p.get("load_torque",0.0)),float(p.get("max_current",1000.0)),float(p.get("kt",0.0)),float(p.get("ke",0.0)),float(p.get("voltage",5.0)),float(p.get("stall_torque",0.0)),deg_to_rad(float(p.get("speed",1.0))),float(p.get("gain",1.0)),minimum,maximum,1.0 if kind=="rack" else 0.0,0.0]))
	for group_index in groups.size():
		var group: Dictionary=groups[group_index]
		for worm_id in group.worms:
			var drivers: Array=[]
			for id in group.ids:
				if _same_shaft(id,worm_id):drivers.append(int(indices[id]))
			worm_data.append(group_index);worm_data.append(drivers.size())
			for index in drivers:worm_data.append(index)
	_fast_input.resize(_fast_ids.size()*5)
	_kernel.call("Configure",group_data,members,worm_data)
	_kernel_ready=true
	var coordinates:=PackedFloat64Array()
	for group in groups:coordinates.append(float(group.position));coordinates.append(float(group.omega))
	_fast_output=_kernel.call("SetCoordinates",coordinates)
	_state_dirty=true

func _step_fast(dt: float,signals: Dictionary) -> void:
	for i in _fast_ids.size():
		var id: String=_fast_ids[i]
		var electrical: Dictionary=signals.get(id,{})
		var offset:=i*5
		_fast_input[offset]=float(electrical.get("current",0.0))
		_fast_input[offset+1]=float(electrical.get("voltage",0.0))
		_fast_input[offset+2]=deg_to_rad(float(electrical.target_angle)) if electrical.has("target_angle") and electrical.get("signal_valid",true) else NAN
		_fast_input[offset+3]=(float(_manual_torque.get(id,0.0))+float(external_torques.get(id,0.0))+float(_crank_torques.get(id,0.0))+float(fluid_drive_torques.get(id,0.0))+float(_flex_torques.get(id,0.0))+float(_gear_torques.get(id,0.0)))
		_fast_input[offset+4]=_magnetic_constant(id) if _magnetic.has(id) else 0.0
	_fast_output=_kernel.call("Advance",_fast_input,dt)
	_state_dirty=true
	for id in _auxiliary_ids:
		if parts[id].type=="solenoid":_step_solenoid(id,dt,signals.get(id,{}))
		elif parts[id].type in CYLINDERS:_step_fluid_cylinder(id,dt)
		elif parts[id].type=="coil":
			var index: int=_fast_indices.get(id,-1)
			if index>=0:_states[id].emf=_magnetic_constant(id)*_fast_output[index*12+1]
	for id in _core_drivers:_step_core(id,dt,signals)

func _sync_fast_states() -> void:
	if not _state_dirty or _fast_output.is_empty():return
	_state_dirty=false
	var output:=_fast_output
	for i in _fast_ids.size():
		var state: Dictionary=_states[_fast_ids[i]]
		var offset:=i*12
		state.angle=output[offset];state.omega=output[offset+1];state.rpm=output[offset+2]
		state.torque=output[offset+3];state.load=output[offset+4];state.current=output[offset+5];state.power=output[offset+6]
		state.available_torque=output[offset+7];state.locked=output[offset+8]>0.0
		state.displacement=output[offset+9];state.velocity=output[offset+10]
		if parts[_fast_ids[i]].type!="coil":state.emf=output[offset+11]
		if parts[_fast_ids[i]].type=="rack":state.force=output[offset+7]

func _current_angle(id: String) -> float:
	if _state_dirty and _fast_indices.has(id):return _fast_output[int(_fast_indices[id])*12]
	return float(_states.get(id,{}).get("angle",0.0))

func _compile_payloads() -> void:
	payload_generation+=1
	var adjacency:={}
	for id in parts:adjacency[id]=[]
	var rigid_edges: Array=blueprint.get("attachments",[]).duplicate(true)
	for joint in blueprint.get("joints",[]):
		if joint.kind=="fixed":rigid_edges.append(joint)
	for edge in rigid_edges:
		if not parts.has(edge.get("a")) or not parts.has(edge.get("b")):continue
		# The user deliberately replaces this contact with a rotating joint.
		if edge.get("kind","")!="fixed" and _followers.any(func(joint):return (joint.a==edge.a and joint.b==edge.b) or (joint.a==edge.b and joint.b==edge.a)):continue
		adjacency[edge.a].append(edge.b);adjacency[edge.b].append(edge.a)
	var owner:={}
	for joint in _followers:
		var members: Array=[joint.b]
		var visited:={joint.b:true}
		var cursor:=0
		while cursor<members.size():
			var id: String=members[cursor];cursor+=1
			for other in adjacency[id]:
				if other==joint.a:
					_locked_rotors[joint.a]=true
					continue
				if not visited.has(other):visited[other]=true;members.append(other)
		for id in members:
			if owner.has(id) and owner[id]!=joint.a:
				_locked_rotors[joint.a]=true
				_locked_rotors[owner[id]]=true
			owner[id]=joint.a
		_payload_members[joint.b]=members
	for id in _locked_rotors:diagnostics.append("Locked moving attachment: "+str(parts[id].name)+" is rigidly bridged by its payload")
	# A gear resting against the bearing housing is not a rotating mount.
	# Require a real shaft/bore path from the gear to the bearing inner ring.
	var mounts: Dictionary={}
	for edge in edges:
		if edge.kind not in ["shaft","bearing"]:continue
		if not mounts.has(edge.a):mounts[edge.a]=[]
		if not mounts.has(edge.b):mounts[edge.b]=[]
		mounts[edge.a].append(edge.b);mounts[edge.b].append(edge.a)
	for edge in blueprint.get("attachments",[]):
		if not parts.has(edge.a) or not parts.has(edge.b):continue
		var a: Dictionary=parts[edge.a]
		var b: Dictionary=parts[edge.b]
		if a.type=="bearing" and b.type in GEARS:
			var swap:=a;a=b;b=swap
		if a.type not in GEARS or a.type=="rack" or b.type!="bearing":continue
		var pending: Array=[a.id]
		var checked: Dictionary={a.id:true}
		var cursor:=0
		while cursor<pending.size():
			var current: String=pending[cursor];cursor+=1
			for neighbor in mounts.get(current,[]):
				if checked.has(neighbor):continue
				checked[neighbor]=true;pending.append(neighbor)
		if checked.has(b.id):continue
		_locked_rotors[a.id]=true
		diagnostics.append("Invalid bearing mount: center "+str(a.name)+" on a compatible shaft through the bearing.")

## A face-bonded, parallel-axis rotary payload has its own transmission
## output, not merely an animated mesh. Preserve this edge when spatial
## gear engagements are rebuilt as its centre orbits the parent.
func _append_payload_transmissions(graph: Array) -> void:
	for joint in _followers:
		if joint.kind=="slider" or not parts.has(joint.a) or not parts.has(joint.b):continue
		var parent: Dictionary=parts[joint.a]
		var child: Dictionary=parts[joint.b]
		if parent.type not in ROTARY or child.type not in ["shaft","rotor","pulley","sprocket","crankshaft","spur_gear","helical_gear","bevel_gear","face_gear","worm","worm_wheel","internal_gear","coil"]:continue
		var alignment:=axis(parent).dot(axis(child))
		if absf(alignment)<.99999:continue
		if graph.any(func(e):return e.kind=="shaft" and ((e.a==joint.a and e.b==joint.b) or (e.a==joint.b and e.b==joint.a))):continue
		graph.append(_edge(parent,child,"rigid_rotor",signf(alignment)))

func _payload_inertia(rotor_id: String) -> float:
	var total:=0.0
	var rotor: Dictionary=parts[rotor_id]
	for joint in _followers:
		if joint.a!=rotor_id or joint.kind=="slider":continue
		for id in _payload_members.get(joint.b,[joint.b]):
			var body: Dictionary=parts[id]
			var size:=_v(body.dimensions)
			var m:=mass(body)
			var n:=orientation(body).inverse()*axis(rotor)
			var about_center:=m*((size.y*size.y+size.z*size.z)*n.x*n.x+(size.x*size.x+size.z*size.z)*n.y*n.y+(size.x*size.x+size.y*size.y)*n.z*n.z)/12.0
			var offset:=_v(body.position)-_v(rotor.position)
			var radial:=offset-axis(rotor)*offset.dot(axis(rotor))
			# The linked gear already contributes its central inertia in the
			# graph. Its additional orbital inertia still belongs to the parent.
			if id==joint.b and edges.any(func(e):return e.kind in ["rigid_rotor","shaft"] and ((e.a==rotor_id and e.b==id) or (e.b==rotor_id and e.a==id))):about_center=0.0
			total+=about_center+m*radial.length_squared()
	return total

func _compile_groups() -> void:
	_member_group.clear()
	var adjacent:={}
	for id in parts:
		if str(parts[id].type) in ROTARY or str(parts[id].type)=="rack":adjacent[id]=[]
	for edge in edges:
		if edge.kind=="bearing":continue
		if not adjacent.has(edge.a) or not adjacent.has(edge.b):continue
		adjacent[edge.a].append({"id":edge.b,"ratio":float(edge.ratio),"efficiency":float(edge.efficiency)})
		adjacent[edge.b].append({"id":edge.a,"ratio":1.0/float(edge.ratio),"efficiency":float(edge.efficiency)})
	var visited:={}
	# Anchor single-drive losses to the power-producing shaft, not a
	# randomly assigned component UUID. A motor driving a reduction should
	# deliver the same torque irrespective of creation order.
	var priority:=func(id):
		var kind:=str(parts[id].type)
		if kind in ["dc_motor","servo","coil","crankshaft","fluid_turbine"]:return 0
		if kind=="generator":return 1
		return 2
	var ordered:=adjacent.keys()
	ordered.sort_custom(func(a,b):
		var pa: int=priority.call(a);var pb: int=priority.call(b)
		return pa<pb if pa!=pb else str(a)<str(b))
	for start_id in ordered:
		if visited.has(start_id):continue
		var ratios:={start_id:1.0}
		var efficiencies:={start_id:1.0}
		var parents: Dictionary={}
		var queue: Array=[start_id]
		var locked:=false
		var cursor:=0
		while cursor<queue.size():
			var id: String=queue[cursor]
			cursor+=1
			visited[id]=true
			for neighbor in adjacent[id]:
				var ratio:=float(ratios[id])*float(neighbor.ratio)
				if not is_finite(ratio) or absf(ratio)>1e9 or absf(ratio)<1e-9:
					locked=true
					continue
				if ratios.has(neighbor.id):
					if absf(float(ratios[neighbor.id])-ratio)>maxf(1.0,absf(ratio))*0.00001:locked=true
				else:
					ratios[neighbor.id]=ratio
					efficiencies[neighbor.id]=float(efficiencies[id])*float(neighbor.efficiency)
					parents[neighbor.id]=id
					queue.append(neighbor.id)
		var total_inertia:=0.0
		var damping:=0.0
		var friction:=0.0
		var worms: Array=[]
		var member_inertia: Dictionary={};var member_damping: Dictionary={};var member_friction: Dictionary={}
		for id in ratios:
			_member_group[id]=groups.size()
			var part: Dictionary=parts[id]
			var p: Dictionary=part.parameters
			var ratio:=float(ratios[id])
			var rotational_inertia:=mass(part) if str(part.type)=="rack" else inertia(part)+_payload_inertia(id)
			# Average reflected reciprocating mass in the ideal crank model.
			for cylinder in _cranks:
				if _cranks[cylinder]==id:rotational_inertia+=.5*_cylinder_mass(cylinder)*pow(float(p.crank_throw),2.0)
			member_inertia[id]=rotational_inertia;member_damping[id]=float(p.get("damping",0.0));member_friction[id]=float(p.get("friction",0.0))
			total_inertia+=rotational_inertia*ratio*ratio
			damping+=float(member_damping[id])*ratio*ratio
			friction+=float(member_friction[id])*absf(ratio)
			_states[id].ratio=ratio
			if _locked_rotors.has(id):locked=true
			_states[id].locked=locked
			if str(part.type)=="worm" and not bool(p.backdrivable):worms.append(id)
		# Bearing friction acts on the supported shaft, never as a fixed joint.
		for edge in edges:
			if edge.kind=="bearing":
				var rotating: String=edge.a if ratios.has(edge.a) else edge.b
				var bearing: String=edge.b if rotating==edge.a else edge.a
				if ratios.has(rotating) and parts.has(bearing):
					var p: Dictionary=parts[bearing].parameters
					member_friction[rotating]+=float(p.get("friction",0.0));member_damping[rotating]+=float(p.get("damping",0.0))
					friction+=float(p.get("friction",0.0))*absf(float(ratios[rotating]))
					damping+=float(p.get("damping",0.0))*pow(float(ratios[rotating]),2.0)
		if locked:diagnostics.append("Locked gear loop: incompatible rotation constraints")
		var servos: Array=queue.filter(func(id):return parts[id].type=="servo")
		groups.append({"ids":queue,"ratios":ratios,"efficiencies":efficiencies,"parents":parents,"member_inertia":member_inertia,"member_damping":member_damping,"member_friction":member_friction,"inertia":maxf(total_inertia,1e-10),"damping":damping,"friction":friction,"omega":0.0,"position":0.0,"locked":locked,"worms":worms,"servos":servos})

func reset() -> void:
	configure(blueprint)

func _magnetic_constant(id: String) -> float:
	if not _magnetic.has(id):return 0.0
	var part: Dictionary=parts[id]
	var p: Dictionary=part.parameters
	var angle:=_current_angle(id)
	var field:=0.0
	for magnet_id in _magnetic[id]:
		var magnet: Dictionary=parts[magnet_id]
		var distance:=_v(part.position).distance_to(_v(magnet.position))
		var extent:=float(magnet.parameters.range)
		var phase:=atan2(orientation(magnet).x.dot(orientation(part).z),orientation(magnet).x.dot(orientation(part).x))
		var attenuation:=clampf(1.0-distance/extent,0.0,1.0)
		field+=float(magnet.parameters.field_tesla)*attenuation*sin(float(p.pole_pairs)*angle+phase)
	_states[id].field_tesla=field
	return float(p.turns)*float(p.area)*field

func _torque(id: String,electrical: Dictionary,servo_stability: float=1.0) -> float:
	var part: Dictionary=parts[id]
	var p: Dictionary=part.parameters
	var state: Dictionary=_states[id]
	var current:=clampf(float(electrical.get("current",0.0)),-float(p.get("max_current",1000.0)),float(p.get("max_current",1000.0)))
	if not is_finite(current):current=0.0
	state.current=current
	state.power=float(electrical.get("voltage",0.0))*current
	match str(part.type):
		"dc_motor","generator":return float(p.kt)*current
		"coil":return _magnetic_constant(id)*current
		"servo":
			var voltage:=float(electrical.get("voltage",0.0))
			if voltage<float(p.voltage)*0.55 or not electrical.get("signal_valid",electrical.has("target_angle")):return 0.0
			var target:=deg_to_rad(clampf(float(electrical.get("target_angle",p.initial_angle)),float(p.min_angle),float(p.max_angle)))
			var speed_limit:=deg_to_rad(float(p.speed))
			var desired:=clampf((target-float(state.angle))*float(p.gain),-speed_limit,speed_limit)
			var limit:=float(p.stall_torque)*clampf(voltage/float(p.voltage),0.0,1.25)
			return clampf((desired-float(state.omega))*limit/maxf(speed_limit,0.001)/servo_stability,-limit,limit)
	return 0.0

static func integrate_scalar(position: float,velocity: float,inertial: float,damping: float,force: float,friction: float,dt: float) -> Vector2:
	# Implicit viscous damping; dry friction cannot reverse a resting shaft.
	var drag:=minf(absf(force+inertial*velocity/dt),friction)*signf(force+inertial*velocity/dt)
	var next:=(inertial*velocity+dt*(force-drag))/(inertial+dt*damping)
	next=clampf(next,-100000.0,100000.0)
	return Vector2(position+dt*next,next)

func step(delta: float,electrical_by_id: Dictionary={}) -> Dictionary:
	if paused or not is_finite(delta) or delta<=0.0:return snapshot()
	_last_signals=electrical_by_id.duplicate(true)
	# Caller normally runs at 0.5 ms; cap catch-up to protect realtime input.
	advance(delta,electrical_by_id)
	return snapshot()

func advance(delta: float,electrical_by_id: Dictionary={}) -> void:
	if paused or not is_finite(delta) or delta<=0.0:return
	var remaining:=minf(delta,0.1)
	while remaining>1e-10:
		var dt:=minf(remaining,MAX_STEP)
		_prepare_flexible_drives(dt)
		_prepare_gear_contacts(dt)
		_step_once(dt,electrical_by_id)
		_update_flexible_drives(dt)
		time+=dt
		remaining-=dt

static func _flex_key(edge: Dictionary) -> String:
	return str(edge.kind)+":"+str(edge.a)+":"+str(edge.b)

## A slipping belt is no longer an ideal angular constraint. Its bounded
## tangential traction works against relative rim velocity, so it transfers
## torque while dissipating, rather than creating, mechanical energy.
## Contact coordinates are linear tangential displacement even for racks.
## The implicit one-dimensional spring acts only beyond either backlash flank.
## The ideal shaft and worm constraints remain in the native group solver.
func _gear_position(id: String) -> float:
	return linear_position(id) if parts[id].type=="rack" else angular_position(id)

func _gear_speed(id: String) -> float:
	if parts[id].type!="rack":return angular_velocity(id)
	if _state_dirty and _fast_indices.has(id):return _fast_output[int(_fast_indices[id])*12+10]
	return float(_states[id].velocity)

func _sync_gear_contacts(graph: Array) -> Array:
	if not _gear_physics:return graph
	var previously_active: Dictionary={}
	for key in _gear_links:
		if _gear_links[key].available:previously_active[key]=true
		_gear_links[key].available=false
	_gear_limited=false
	var ideal: Array=[]
	var active:=0
	for edge in graph:
		if edge.kind not in COMPLIANT_MESH_KINDS:
			ideal.append(edge);continue
		var key:=_flex_key(edge)
		if active>=MAX_COMPLIANT_MESHES or (not _gear_links.has(key) and _gear_links.size()>=MAX_MESH_HISTORY):
			# Keep the lightweight ideal constraint for overflow rather than
			# allocating an unbounded number of simulated contacts.
			_gear_limited=true
			if not _gear_links.has(key) or not _gear_links[key].broken:ideal.append(edge)
			continue
		active+=1
		if not _gear_links.has(key):
			var a: Dictionary=parts[edge.a];var b: Dictionary=parts[edge.b]
			var jb:=1.0 if b.type=="rack" else pitch_radius(b)
			var ja: float=-jb*float(edge.ratio)
			var module_size:=minf(float(a.parameters.module),float(b.parameters.module))
			var width:=minf(float(a.parameters.face_width),float(b.parameters.face_width))
			var teeth:=minf(float(a.parameters.teeth),float(b.parameters.teeth))
			var area:=maxf(1e-12,module_size*width*clampf(.484-2.87/maxf(6.0,teeth),.08,.45))
			var modulus:=minf(Materials.property_value(str(a.material),"Stiffness",1e9),Materials.property_value(str(b.material),"Stiffness",1e9))
			var strength:=minf(Materials.property_value(str(a.material),"Tensile strength",2e7),Materials.property_value(str(b.material),"Tensile strength",2e7))
			_gear_links[key]={"edge":edge.duplicate(true),"a":edge.a,"b":edge.b,"ja":ja,"jb":jb,"area":area,"strength":maxf(1e3,strength),"stiffness":clampf(modulus*width*.08,1.0,1e10),"gap":module_size*.035,"wear":0.0,"broken":false,"force":0.0,"stress":0.0,"deflection":0.0,"loss":0.0,"available":false,"status":"backlash"}
		var link: Dictionary=_gear_links[key]
		if not previously_active.has(key):
			link.rest=float(link.ja)*_gear_position(str(link.a))+float(link.jb)*_gear_position(str(link.b))
		link.available=true
		link.edge=edge.duplicate(true)
	return ideal

static func compliant_contact_force(displacement: float,speed: float,gap: float,stiffness: float,damping: float,inv_mass: float,dt: float) -> float:
	var predicted:=displacement+speed*dt
	if absf(predicted)<=gap:return 0.0
	var flank:=signf(predicted)
	var deflection:=predicted-flank*gap
	var force:=-(stiffness*deflection+damping*speed)/(1.0+inv_mass*(dt*damping+dt*dt*stiffness))
	# A tooth flank cannot pull its mating tooth back across the gap.
	return -flank*maxf(0.0,-flank*force)

func _prepare_gear_contacts(dt: float) -> void:
	if _gear_links.is_empty():return
	_gear_torques.clear()
	for link in _gear_links.values():
		link.force=0.0;link.stress=0.0;link.loss=0.0;link.deflection=0.0
		if link.broken:
			link.status="stripped";continue
		if not link.available:
			link.status="detached";continue
		var a: String=link.a;var b: String=link.b
		var ja:=float(link.ja);var jb:=float(link.jb)
		var va:=_gear_speed(a);var vb:=_gear_speed(b)
		var speed:=ja*va+jb*vb
		var displacement:=ja*_gear_position(a)+jb*_gear_position(b)-float(link.rest)
		var inverse:=ja*ja*inverse_inertia(a)+jb*jb*inverse_inertia(b)
		if _member_group.has(a) and _member_group.get(a)==_member_group.get(b):
			var group: Dictionary=groups[_member_group[a]]
			var jacobian:=ja*float(group.ratios[a])+jb*float(group.ratios[b])
			inverse=0.0 if group.locked else jacobian*jacobian/float(group.inertia)
		var stiffness:=float(link.stiffness)*maxf(.15,1.0-float(link.wear)*.8)
		var gap:=float(link.gap)*(1.0+float(link.wear)*3.0)
		var damping:=1.3*sqrt(stiffness/maxf(1e-9,inverse))
		var force:=compliant_contact_force(displacement,speed,gap,stiffness,damping,inverse,dt)
		var stress:=absf(force)/float(link.area)
		var strength:=float(link.strength)*maxf(.15,1.0-float(link.wear)*.65)
		link.stress=stress;link.deflection=maxf(0.0,absf(displacement)-gap)
		var cycles: float=dt*maxf(absf(va*ja),absf(vb*jb))/maxf(1e-6,float(link.gap)*PI/0.035)
		link.wear=minf(1.0,float(link.wear)+cycles*pow(clampf(stress/strength,0.0,1.0),3.0)/200000.0)
		if stress>strength or float(link.wear)>=1.0:
			link.broken=true;link.wear=1.0;link.status="stripped";continue
		link.force=absf(force)
		link.status="loaded" if absf(force)>1e-9 else "backlash"
		link.loss=minf(damping*speed*speed,absf(force*speed)) if absf(force)>1e-9 else 0.0
		_gear_torques[a]=float(_gear_torques.get(a,0.0))+ja*force
		_gear_torques[b]=float(_gear_torques.get(b,0.0))+jb*force

func _prepare_flexible_drives(dt: float) -> void:
	if _flex_links.is_empty():return
	_flex_torques.clear()
	for link in _flex_links.values():
		if link.status!="slipping" or not link.available:continue
		var a: String=link.a;var b: String=link.b
		var ra:=float(link.ra);var rb:=float(link.rb);var direction:=float(link.sign)
		var slip:=angular_velocity(a)*ra-angular_velocity(b)*rb*direction
		var compliance:=ra*ra*inverse_inertia(a)+rb*rb*inverse_inertia(b)
		var damping:=float(link.damping)
		var force:=clampf(slip*damping/(1.0+dt*damping*compliance),-float(link.limit),float(link.limit))
		link.tension=absf(force);link.slip=slip;link.loss=maxf(0.0,force*slip)
		_flex_torques[a]=float(_flex_torques.get(a,0.0))-force*ra
		_flex_torques[b]=float(_flex_torques.get(b,0.0))+force*rb*direction

func _update_flexible_drives(dt: float) -> void:
	if _flex_links.is_empty():return
	_flex_clock+=dt
	if _flex_clock<.01:return
	var elapsed:=_flex_clock;_flex_clock=0.0
	_sync_fast_states()
	var report:=TransmissionReport.observe(groups,_states,parts)
	var changed:=false
	for key in _flex_links:
		var link: Dictionary=_flex_links[key]
		if not link.available or link.status=="broken":continue
		if link.status=="engaged":
			var a: Dictionary=report.get(link.a,{})
			var b: Dictionary=report.get(link.b,{})
			var tension:=0.0
			if a.get("mesh_parent","")==link.b:tension=float(a.transmitted_torque)/float(link.ra)
			elif b.get("mesh_parent","")==link.a:tension=float(b.transmitted_torque)/float(link.rb)
			link.tension=tension;link.slip=0.0;link.loss=0.0
			if tension>float(link.limit):
				link.status="slipping" if link.kind=="belt" else "broken"
				link.settled=0.0;changed=true
		elif link.status=="slipping":
			if absf(float(link.slip))<.0002 and float(link.tension)<float(link.limit)*.45:
				link.settled+=elapsed
				if float(link.settled)>.15:link.status="engaged";link.settled=0.0;changed=true
			else:link.settled=0.0
	if changed:
		var rates:=_capture_transmission_rates()
		edges=edges.filter(func(edge):return edge.kind not in ["belt","chain"])
		for link in _flex_links.values():
			if link.status=="engaged" and link.available:edges.append(link.edge.duplicate(true))
		_rebuild_transmission_groups(rates)

func _step_once(dt: float,signals: Dictionary) -> void:
	_prepare_cranks()
	if _kernel_ready and _kernel!=null:
		_step_fast(dt,signals)
		return
	# Consume any initialized kernel output before the reference path writes
	# state, so switching the numerical backend cannot later restore stale data.
	_sync_fast_states()
	var forces:=PackedFloat64Array()
	var integration:=PackedFloat64Array()
	for group in groups:
		var torque:=0.0
		var load:=0.0
		var input_by_id:={}
		var servo_damping:=0.0
		for servo_id in group.servos:
			var p: Dictionary=parts[servo_id].parameters
			var electrical: Dictionary=signals.get(servo_id,{})
			var voltage:=float(electrical.get("voltage",0.0))
			if voltage<float(p.voltage)*0.55 or not electrical.get("signal_valid",electrical.has("target_angle")):continue
			var limit:=float(p.stall_torque)*clampf(voltage/float(p.voltage),0.0,1.25)
			servo_damping+=limit/maxf(deg_to_rad(float(p.speed)),0.001)*pow(float(group.ratios[servo_id]),2.0)*float(group.efficiencies[servo_id])
		var servo_stability:=1.0+dt*servo_damping/float(group.inertia)
		for id in group.ids:
			var p: Dictionary=parts[id].parameters
			var ratio:=float(group.ratios[id])
			var applied:=_torque(id,signals.get(id,{}),servo_stability)+(float(_manual_torque.get(id,0.0))+float(external_torques.get(id,0.0))+float(_crank_torques.get(id,0.0))+float(fluid_drive_torques.get(id,0.0))+float(_flex_torques.get(id,0.0))+float(_gear_torques.get(id,0.0)))
			input_by_id[id]=applied
			# Each mesh path dissipates power. Ratios preserve kinematic motion;
			# efficiency reduces delivered drive and increases reflected load.
			var efficiency:=maxf(0.01,float(group.efficiencies[id]))
			torque+=applied*ratio*efficiency
			var resistance:=float(p.get("load_force",0.0) if parts[id].type=="rack" else p.get("load_torque",0.0))
			load+=resistance*absf(ratio)/efficiency
			_states[id].torque=applied
			_states[id].load=resistance
		var locked:=bool(group.locked)
		for worm_id in group.worms:
			# A self-locking worm may be driven on its worm-connected shaft.
			# Wheel-side drive alone cannot back-drive that worm.
			var worm_side_drive:=0.0
			for id in group.ids:
				if _same_shaft(id,worm_id):worm_side_drive+=absf(float(input_by_id[id]))
			if worm_side_drive<1e-10 and absf(torque)>1e-10:locked=true
		group.runtime_locked=locked
		if locked:torque=0.0
		integration.append_array(PackedFloat64Array([float(group.position),0.0 if locked else float(group.omega),float(group.inertia),float(group.damping),torque,float(group.friction)+load]))
		forces.append(torque)
	var result:=PackedFloat64Array()
	if _kernel!=null:
		result=_kernel.call("Integrate",integration,dt)
	else:
		for i in groups.size():
			var o:=i*6
			var next:=integrate_scalar(integration[o],integration[o+1],integration[o+2],integration[o+3],integration[o+4],integration[o+5],dt)
			result.append(next.x);result.append(next.y)
	for i in groups.size():
		var group: Dictionary=groups[i]
		var next_position:=float(result[i*2])
		var next_velocity:=float(result[i*2+1])
		var limited:=bool(group.get("runtime_locked",group.locked))
		for id in group.ids:
			var p: Dictionary=parts[id].parameters
			var ratio:=float(group.ratios[id])
			var kind:=str(parts[id].type)
			var initial:=float(_reference_angles.get(id,0.0))
			var value:=initial+ratio*next_position
			var min_limit:=-INF
			var max_limit:=INF
			if kind=="servo" or (kind=="hinge" and bool(p.limited)):
				min_limit=deg_to_rad(float(p.min_angle));max_limit=deg_to_rad(float(p.max_angle))
			elif kind=="rack":min_limit=-float(p.travel);max_limit=float(p.travel)
			if value<min_limit or value>max_limit:
				next_position=(clampf(value,min_limit,max_limit)-initial)/ratio
				next_velocity=0.0
				limited=true
		group.position=next_position
		group.omega=next_velocity
		for id in group.ids:
			var state: Dictionary=_states[id]
			var p: Dictionary=parts[id].parameters
			var ratio:=float(group.ratios[id])
			state.locked=limited
			if parts[id].type=="rack":
				state.displacement=float(_reference_angles.get(id,0.0))+ratio*next_position
				state.velocity=ratio*next_velocity
				state.force=forces[i]/ratio if absf(ratio)>1e-12 else 0.0
			else:
				state.angle=float(_reference_angles.get(id,0.0))+ratio*next_position
				state.omega=ratio*next_velocity
				state.rpm=state.omega*60.0/TAU
			state.available_torque=forces[i]*float(group.efficiencies[id])/ratio if absf(ratio)>1e-12 else 0.0
	for id in parts:
		var part: Dictionary=parts[id]
		if part.type=="solenoid":_step_solenoid(id,dt,signals.get(id,{}))
		elif part.type in CYLINDERS:_step_fluid_cylinder(id,dt)
		if part.type in ["dc_motor","generator"]:_states[id].emf=float(part.parameters.ke)*float(_states[id].omega)
		elif part.type=="coil":_states[id].emf=_magnetic_constant(id)*float(_states[id].omega)
	for id in _core_drivers:_step_core(id,dt,signals)

func _same_shaft(a: String,b: String) -> bool:
	if a==b:return true
	var queue: Array=[a]
	var visited:={a:true}
	var cursor:=0
	while cursor<queue.size():
		var id: String=queue[cursor];cursor+=1
		for edge in edges:
			if edge.kind not in ["shaft","rigid_rotor"]:continue
			var next:=str(edge.b) if edge.a==id else str(edge.a) if edge.b==id else ""
			if next==b:return true
			if not next.is_empty() and not visited.has(next):visited[next]=true;queue.append(next)
	return false

func _cylinder_mass(id: String) -> float:
	var result:=float(parts[id].parameters.mass)
	for joint in _followers:
		if joint.kind=="slider" and joint.a==id:
			for payload in _payload_members.get(joint.b,[joint.b]):result+=mass(parts[payload])
	return result

func _crank_coordinates(id: String) -> Vector2:
	var crank: String=_cranks[id]
	var p: Dictionary=parts[crank].parameters
	return crank_kinematics(angular_position(crank)-deg_to_rad(float(p.initial_angle))+deg_to_rad(float(p.get("crank_phase",0.0))),float(p.crank_throw),float(p.rod_length))

func _prepare_cranks() -> void:
	_crank_torques.clear()
	for id in _cranks:
		var crank: String=_cranks[id]
		var coordinates:=_crank_coordinates(id)
		var p: Dictionary=parts[id].parameters
		var v:=coordinates.y*angular_velocity(crank)
		var force:=float(fluid_forces.get(id,0.0))-float(p.spring)*coordinates.x-float(p.damping)*v-float(p.load_force)*signf(v)
		_crank_torques[crank]=float(_crank_torques.get(crank,0.0))+force*coordinates.y

func _step_fluid_cylinder(id: String,dt: float) -> void:
	if _cranks.has(id):
		var coordinates:=_crank_coordinates(id)
		var crank: String=_cranks[id]
		_states[id].displacement=coordinates.x
		_states[id].velocity=coordinates.y*angular_velocity(crank)
		_states[id].force=float(fluid_forces.get(id,0.0))
		return
	var part: Dictionary=parts[id]
	var p: Dictionary=part.parameters
	var state: Dictionary=_states[id]
	var force:=float(fluid_forces.get(id,0.0))
	var moving_mass:=float(p.mass)
	for joint in _followers:
		if joint.kind=="slider" and joint.a==id:
			for payload in _payload_members.get(joint.b,[joint.b]):moving_mass+=mass(parts[payload])
	var displacement:=float(state.displacement)
	var net:=force-float(p.spring)*displacement-float(p.load_force)
	var damping:=float(p.damping)+dt*(float(p.spring)+float(fluid_stiffness.get(id,0.0)))
	var next:=integrate_scalar(displacement,float(state.velocity),moving_mass,damping,net,0.0,dt)
	state.locked=_locked_rotors.has(id)
	state.displacement=0.0 if state.locked else clampf(next.x,0.0,float(p.stroke))
	state.velocity=next.y if not state.locked and next.x>0.0 and next.x<float(p.stroke) else 0.0
	state.force=force

func _step_solenoid(id: String,dt: float,electrical: Dictionary) -> void:
	var part: Dictionary=parts[id]
	var p: Dictionary=part.parameters
	var state: Dictionary=_states[id]
	var current:=clampf(float(electrical.get("current",0.0)),-float(p.max_current),float(p.max_current))
	if not is_finite(current):current=0.0
	# Air-gap reluctance plus finite core permeability, with saturation bound.
	var gap:=maxf(0.0001,float(p.gap)+float(p.stroke)-float(state.displacement))
	var effective_gap:=gap+float(p.length)/float(p.permeability)
	var field:=clampf(MU0*float(p.turns)*current/effective_gap,-float(p.saturation),float(p.saturation))
	var force:=field*field*float(p.area)/(2.0*MU0)
	var net:=force-float(p.spring)*float(state.displacement)-float(p.load_force)
	var moving_mass:=Subparts.mass(part,"slider") if Subparts.enabled(part) and float(p.mass)<=0.0 else float(p.mass)
	for joint in _followers:
		if joint.kind=="slider" and joint.a==id:
			for payload in _payload_members.get(joint.b,[joint.b]):moving_mass+=mass(parts[payload])
	var next:=integrate_scalar(float(state.displacement),float(state.velocity),moving_mass,float(p.damping),net,0.0,dt)
	state.locked=_locked_rotors.has(id)
	state.displacement=0.0 if state.locked else clampf(next.x,0.0,float(p.stroke))
	state.velocity=next.y if not state.locked and next.x>0.0 and next.x<float(p.stroke) else 0.0
	state.force=force
	state.field_tesla=field
	state.current=current
	state.power=float(electrical.get("voltage",0.0))*current
	# dλ/dx·v is the reciprocal motional EMF of the lumped air-gap model.
	state.emf=MU0*pow(float(p.turns),2.0)*float(p.area)*current/pow(effective_gap,2.0)*float(state.velocity)

func electrical_feedback() -> Dictionary:
	var result:={}
	for id in parts:
		var part: Dictionary=parts[id]
		if str(part.type) not in DRIVE_TYPES and str(part.type) not in ["contact","commutator"]:continue
		var p: Dictionary=part.parameters
		var emf:=float(_states[id].emf)
		var torque:=float(_states[id].torque)
		if _state_dirty and _fast_indices.has(id):
			var offset:=int(_fast_indices[id])*12
			if str(part.type)!="coil":emf=_fast_output[offset+11]
			torque=_fast_output[offset+3]
		if part.type=="coil":emf+=float(external_emfs.get(id,0.0))
		var info:={"back_emf":emf,"resistance":Subparts.resistance(part,float(p.get("resistance",10.0))),"inductance":float(p.get("inductance",0.0)),"closed":true,"polarity":1}
		if str(part.type)=="servo":
			# Servo supply accounts for effort; position control is bounded above.
			var effort:=absf(torque)/maxf(0.001,float(p.stall_torque))
			info.resistance=Subparts.resistance(part,float(p.resistance))/(1.0+4.0*effort)
		elif str(part.type) in ["contact","commutator"]:
			var angle:=_current_angle(str(_cams.get(id,"")))+deg_to_rad(float(p.phase))
			if str(part.type)=="contact":angle-=deg_to_rad(float(p.contact_angle))
			var phase:=fposmod(angle/TAU*(float(p.get("segments",2))/2.0),1.0)
			info.polarity=1 if phase<0.5 else -1
			var local:=fposmod(phase*2.0,1.0)
			info.closed=_cams.has(id) and local>(1.0-float(p.duty))*0.5 and local<1.0-(1.0-float(p.duty))*0.5
			if str(part.type)=="contact":info.closed=_cams.has(id) and phase<float(p.duty)
		if part.type=="coil" and magnetic_mutuals.has(id):info.mutuals=magnetic_mutuals[id]
		result[id]=info
	return result

func snapshot() -> Dictionary:
	_sync_fast_states()
	var observations:={}
	for id in _observed_ids:observations[id]=_states[id].duplicate(true)
	var transmission:=TransmissionReport.observe(groups,_states,parts)
	for id in transmission:
		if observations.has(id):observations[id].merge(transmission[id],true)
	for key in _flex_links:
		var link: Dictionary=_flex_links[key]
		for id in [link.a,link.b]:
			if not observations.has(id):continue
			var reading: Dictionary=observations[id]
			if not reading.has("drive_states"):reading.drive_states={}
			reading.drive_states[key]={"status":link.status,"broken":link.status=="broken" or not link.available,"force":float(link.tension),"limit":float(link.limit),"slip_speed":float(link.slip),"loss_power":float(link.loss)}
			reading.flex_drive_status=str(link.status) if link.available else "detached"
			reading.flex_drive_force=float(link.tension);reading.flex_drive_limit=float(link.limit);reading.slip_speed=float(link.slip);reading.slip_loss_power=float(link.loss)
	var reported_edges:=edges.duplicate(true)
	var reported_diagnostics:=diagnostics.duplicate()
	if _gear_limited:reported_diagnostics.append("Compliant gear contact budget reached; additional meshes use ideal transmission")
	for key in _gear_links:
		var link: Dictionary=_gear_links[key]
		if link.available and not link.broken:reported_edges.append(link.edge.duplicate(true))
		for id in [link.a,link.b]:
			if not observations.has(id):continue
			var reading: Dictionary=observations[id]
			if not reading.has("gear_states"):reading.gear_states={}
			reading.gear_states[key]={"status":str(link.status),"force":float(link.force),"stress":float(link.stress),"deflection":float(link.deflection),"wear":float(link.wear),"loss":float(link.loss)}
			reading.tooth_force=float(reading.get("tooth_force",0.0))+float(link.force)
			reading.tooth_stress=maxf(float(reading.get("tooth_stress",0.0)),float(link.stress))
			reading.tooth_deflection=maxf(float(reading.get("tooth_deflection",0.0)),float(link.deflection))
			reading.tooth_wear=maxf(float(reading.get("tooth_wear",0.0)),float(link.wear))
			reading.gear_status="stripped" if link.broken or reading.get("gear_status","")=="stripped" else str(link.status)
			reading.gear_contact_effort=float(_gear_torques.get(id,0.0))
			reading.gear_contact_power=float(_gear_torques.get(id,0.0))*_gear_speed(str(id))
			reading.gear_loss_power=float(reading.get("gear_loss_power",0.0))+float(link.loss)*.5
	return {"parts":observations,"diagnostics":reported_diagnostics,"time":time,"paused":paused,"connections":reported_edges,"followers":_followers.duplicate(true)}

## World transforms for moving payloads, without changing saved construction data.
func poses() -> Dictionary:
	_sync_fast_states()
	var result:=_rest_poses.duplicate()
	for id in _moving_pose_ids:
		var part: Dictionary=parts[id]
		var basis: Basis=_rest_poses[id].basis
		var position: Vector3=_rest_poses[id].origin
		if part.type=="rack":position+=basis.x*float(_states[id].displacement)
		elif part.type=="magnetic_core" and _core_drivers.has(id):
			var coil: Dictionary=parts[_core_drivers[id][0]]
			var direction:=axis(coil)*signf((position-_v(coil.position)).dot(axis(coil)))
			position-=direction*float(_states[id].displacement)
		elif str(part.type) in GEARS or part.type in ["shaft","rotor","coil","pulley","sprocket","crankshaft"]:basis=basis*Basis(Vector3.UP,float(_states[id].angle)-deg_to_rad(float(part.parameters.get("initial_angle",0.0))))
		result[id]=Transform3D(basis,position)
	var remaining:=_followers.duplicate()
	var done:={}
	for _pass in _followers.size()+1:
		var progressed:=false
		for joint in remaining.duplicate():
			if remaining.any(func(other):return joint.a in _payload_members.get(other.b,[other.b]) and not done.has(other.b)):continue
			var source: Dictionary=parts[joint.a]
			var original: Transform3D=_rest_poses[joint.a]
			var turn:=float(_states[joint.a].angle)-deg_to_rad(float(source.parameters.get("initial_angle",0.0)))
			var moved: Transform3D=result[joint.a]
			if joint.kind=="slider":
				moved.origin+=moved.basis.y*float(_states[joint.a].displacement)
			elif str(source.type) not in GEARS and source.type not in ["shaft","rotor","coil","pulley","sprocket","crankshaft"]:moved=moved*Transform3D(Basis(Vector3.UP,turn),Vector3.ZERO)
			var delta:=moved*original.affine_inverse()
			for member in _payload_members.get(joint.b,[joint.b]):
				# Direct rotor payload follows the parent's pose, not a second spin.
				result[member]=delta*(_rest_poses[member] if member==joint.b and str(parts[member].type) in ROTARY else result[member])
			done[joint.b]=true
			remaining.erase(joint)
			progressed=true
		if not progressed:break
	return result

func apply_input(id: String,values: Dictionary) -> bool:
	if not parts.has(id) or str(parts[id].type) not in ROTARY:return false
	if values.size()!=1 or not values.has("torque") or not (values.torque is int or values.torque is float):return false
	var torque:=float(values.torque)
	if not is_finite(torque) or absf(torque)>10.0:return false
	_manual_torque[id]=torque
	return true

func posed_parts() -> Array:
	var transforms:=poses()
	var result: Array=[]
	for source in blueprint.get("parts",[]):
		var part: Dictionary=source.duplicate(true)
		var transform: Transform3D=transforms[part.id]
		part.position=_enc(transform.origin)
		part.rotation=_enc(transform.basis.get_euler()*180.0/PI)
		result.append(part)
	return result

func rotor_owner(id: String) -> String:
	for joint in _followers:
		if joint.kind!="slider" and id in _payload_members.get(joint.b,[joint.b]):return str(joint.a)
	if parts.has(id) and str(parts[id].type) in ["shaft","rotor","pulley","sprocket","crankshaft","spur_gear","helical_gear","bevel_gear","face_gear","worm","worm_wheel","internal_gear","coil"]:return id
	return ""

func angular_velocity(id: String) -> float:
	if _state_dirty and _fast_indices.has(id):return _fast_output[int(_fast_indices[id])*12+1]
	return float(_states.get(id,{}).get("omega",0.0))

func angular_position(id: String) -> float:
	return _current_angle(id)

func inverse_inertia(id: String) -> float:
	if not _member_group.has(id):return 0.0
	var group: Dictionary=groups[_member_group[id]]
	if group.locked:return 0.0
	# A self-locking worm accepts resisting load while its worm shaft is
	# powered; a stationary wheel cannot back-drive it from ground contact.
	for worm_id in group.worms:
		var active:=false
		for member in group.ids:
			if not _same_shaft(member,worm_id):continue
			var torque:=float(_states[member].torque)
			if _state_dirty and _fast_indices.has(member):torque=_fast_output[int(_fast_indices[member])*12+3]
			if absf(torque)>1e-10:active=true;break
		if not active and not _same_shaft(id,worm_id):return 0.0
	return pow(float(group.ratios[id]),2.0)/float(group.inertia)

## Levers on several members of one transmission act on the same
## generalized coordinate, not independent inertias.
func joint_inverse_mass(levers: Dictionary) -> float:
	var combined: Dictionary={}
	for id in levers:
		if inverse_inertia(str(id))<=0.0:continue
		var index: int=_member_group[id]
		var group: Dictionary=groups[index]
		combined[index]=float(combined.get(index,0.0))+float(levers[id])*float(group.ratios[id])
	var result:=0.0
	for index in combined:result+=pow(float(combined[index]),2.0)/float(groups[index].inertia)
	return result

func apply_impulse(id: String,impulse: float) -> void:
	if not is_finite(impulse) or absf(impulse)>1e6 or inverse_inertia(id)<=0.0:return
	if _kernel_ready and _kernel!=null:
		_fast_output=_kernel.call("ApplyImpulse",int(_fast_indices[id]),impulse)
		_state_dirty=true
	else:
		var group: Dictionary=groups[_member_group[id]]
		group.omega+=float(group.ratios[id])*impulse/float(group.inertia)
		_restore_group_states(group)

func linear_position(id: String) -> float:
	if _state_dirty and _fast_indices.has(id) and parts[id].type=="rack":return _fast_output[int(_fast_indices[id])*12+9]
	return float(_states.get(id,{}).get("displacement",0.0))

func stop_at_displacement(id: String,value: float) -> void:
	if not is_finite(value) or not parts.has(id):return
	if parts[id].type=="rack":
		stop_at_angle(id,value)
	elif parts[id].type in ["solenoid","magnetic_core"]+CYLINDERS:
		if _cranks.has(id):
			var crank: String=_cranks[id]
			var p: Dictionary=parts[crank].parameters
			var phase_offset:=deg_to_rad(float(p.get("crank_phase",0.0)))
			var theta:=angular_position(crank)-deg_to_rad(float(p.initial_angle))+phase_offset
			var phase:=fposmod(theta,TAU)
			var lo:=0.0;var hi:=PI
			for iteration in 32:
				var middle: float=(lo+hi)*.5
				if crank_kinematics(middle,float(p.crank_throw),float(p.rod_length)).x<value:lo=middle
				else:hi=middle
			var target:=lo if phase<=PI else TAU-lo
			stop_at_angle(crank,theta-phase+target+deg_to_rad(float(p.initial_angle))-phase_offset)
		var state: Dictionary=_states[id]
		state.displacement=clampf(value,0.0,float(parts[id].parameters.stroke))
		state.velocity=0.0;state.locked=true
		if parts[id].type=="solenoid":state.emf=0.0

func stop_at_angle(id: String,angle: float) -> void:
	if not is_finite(angle) or not _member_group.has(id):return
	if _kernel_ready and _kernel!=null:
		_fast_output=_kernel.call("StopAtAngle",int(_fast_indices[id]),angle)
		_state_dirty=true
	else:
		var group: Dictionary=groups[_member_group[id]]
		group.position=(angle-float(_reference_angles[id]))/float(group.ratios[id])
		group.omega=0.0
		_restore_group_states(group)
		for member in group.ids:_states[member].locked=true

func _restore_group_states(group: Dictionary) -> void:
	for id in group.ids:
		var state: Dictionary=_states[id]
		var ratio:=float(group.ratios[id])
		if parts[id].type=="rack":
			state.displacement=float(_reference_angles[id])+ratio*float(group.position)
			state.velocity=ratio*float(group.omega)
		else:
			state.angle=float(_reference_angles[id])+ratio*float(group.position)
			state.omega=ratio*float(group.omega)
			state.rpm=float(state.omega)*60.0/TAU
			if parts[id].type in ["dc_motor","generator"]:state.emf=float(parts[id].parameters.ke)*float(state.omega)
			elif parts[id].type=="coil":state.emf=_magnetic_constant(id)*float(state.omega)

## Recompile only when actual runtime placement changes the constraint graph.
## A separated gear retains its angular momentum; new meshing constraints use
## the inertia-weighted velocity compatible with the new ratios (inelastic
## engagement), never a reset-to-zero or a free energy increase.
## Remove the failed support from the runtime topology. Preserve phase and
## angular momentum when recompiling payload inertia and transmission groups.
func fracture_attachment(a: String,b: String,detached: Array,posed: Dictionary,supports: Array=[]) -> bool:
	var previous_owners: Dictionary={}
	for id in detached:previous_owners[id]=rotor_owner(id)
	# A branch that itself contains an external rotor's moving mechanism
	# requires a more general multibody constraint rebase. Do not silently
	# detach a mechanism with an inconsistent local frame.
	for id in detached:
		var owner:=str(previous_owners[id])
		if not owner.is_empty() and owner not in detached and parts[id].type not in ["structural_block","physical_input","electrical"]:return false
	_sync_fast_states()
	var rates:=_capture_transmission_rates()
	var mounting:=supports if not supports.is_empty() else [a]
	var cut:=func(edge):return (edge.a in mounting and edge.b==b) or (edge.a==b and edge.b in mounting)
	_spatial_signature.clear()
	blueprint.attachments=blueprint.attachments.filter(func(edge):return not cut.call(edge))
	blueprint.joints=blueprint.get("joints",[]).filter(func(edge):return not cut.call(edge))
	for id in detached:
		var owner:=str(previous_owners[id])
		if not owner.is_empty() and owner not in detached:_rest_poses[id]=posed[id]
	_followers.clear();_payload_members.clear();_locked_rotors.clear()
	for joint in blueprint.joints:
		if joint.kind in ["rotor","hinge"]:_followers.append(joint.duplicate(true))
	_followers.append_array(inferred_attachments(blueprint))
	edges=edges.filter(func(edge):return edge.kind!="rigid_rotor" and not cut.call(edge))
	_compile_payloads()
	_append_payload_transmissions(edges)
	_rebuild_transmission_groups(rates)
	return true

func _capture_transmission_rates() -> Dictionary:
	var rates: Dictionary={}
	for id in _member_group:
		_reference_angles[id]=float(_states[id].displacement) if parts[id].type=="rack" else float(_states[id].angle)
		rates[id]=float(_states[id].velocity) if parts[id].type=="rack" else float(_states[id].omega)
	return rates

func _rebuild_transmission_groups(rates: Dictionary) -> void:
	groups.clear()
	_compile_groups()
	for group in groups:
		var momentum:=0.0
		for id in group.ids:
			var part: Dictionary=parts[id]
			var component_inertia:=float(group.member_inertia[id])
			momentum+=component_inertia*float(group.ratios[id])*float(rates.get(id,0.0))
		group.omega=0.0 if group.locked else momentum/float(group.inertia)
		_restore_group_states(group)
	if _kernel_ready and _kernel!=null:_configure_kernel()

## Mechanical engagement depends on shaft axes and centers, not the
## visual angular phase of circular teeth. Keep the previous comparison
## baseline until motion exceeds the sub-micron tolerance. A rack needs
## its complete frame, so turning it about its own axis is not ignored.
func _spatial_changed(posed: Array) -> bool:
	var next: Dictionary={}
	var changed:=false
	for part in posed:
		var kind:=str(part.get("type",""))
		if kind not in ROTARY and kind not in ["bearing","rack","commutator"]:continue
		var basis:=orientation(part)
		var signature: Array=[_v(part.position),basis.y,basis.x if kind=="rack" else Vector3.ZERO,kind,hash(part.parameters),hash(part.dimensions)]
		var previous: Array=_spatial_signature.get(str(part.id),[])
		if previous.is_empty() or Vector3(previous[0]).distance_squared_to(signature[0])>1e-14 or Vector3(previous[1]).distance_squared_to(signature[1])>1e-12 or Vector3(previous[2]).distance_squared_to(signature[2])>1e-12 or previous.slice(3)!=signature.slice(3):changed=true
		next[str(part.id)]=signature
	if next.size()!=_spatial_signature.size():changed=true
	if changed:_spatial_signature=next
	return changed

func update_spatial_parts(posed: Array) -> bool:
	if not _spatial_changed(posed):return false
	spatial_rebuilds+=1
	var next:=connections(posed,blueprint.get("joints",[]))
	if not _flex_links.is_empty():
		for link in _flex_links.values():link.available=false
		for edge in next.edges:
			var key:=_flex_key(edge)
			if _flex_links.has(key):
				var link: Dictionary=_flex_links[key]
				link.available=true;link.edge=edge.duplicate(true)
		next.edges=next.edges.filter(func(edge):return not _flex_links.has(_flex_key(edge)) or _flex_links[_flex_key(edge)].status=="engaged")
	next.edges=_sync_gear_contacts(next.edges)
	_append_payload_transmissions(next.edges)
	var same: bool=next.edges.size()==edges.size()
	if same:
		for edge in next.edges:
			if not edges.any(func(old):return old.a==edge.a and old.b==edge.b and old.kind==edge.kind and is_equal_approx(float(old.ratio),float(edge.ratio))):same=false;break
	if same:return false
	_sync_fast_states()
	var rates:=_capture_transmission_rates()
	edges=next.edges
	diagnostics=next.diagnostics
	_rebuild_transmission_groups(rates)
	return true

func _step_core(id: String,dt: float,signals: Dictionary) -> void:
	var core: Dictionary=parts[id]
	var p: Dictionary=core.parameters
	var state: Dictionary=_states[id]
	var force:=0.0
	var strongest_field:=0.0
	var feedback: Dictionary={}
	for winding_id in _core_drivers[id]:
		var winding: Dictionary=parts[winding_id]
		var winding_params: Dictionary=winding.parameters
		var current:=clampf(float(signals.get(winding_id,{}).get("current",0.0)),-float(winding_params.max_current),float(winding_params.max_current))
		if not is_finite(current):current=0.0
		var separation:=absf((_v(core.position)-_v(winding.position)).dot(axis(winding)))-(_width(core)+_width(winding))*0.5
		var gap:=maxf(float(winding_params.gap),separation+float(p.stroke)-float(state.displacement))+float(p.length)/float(p.permeability)
		var area:=minf(float(winding_params.area),PI*float(p.radius)*float(p.radius))
		var field:=clampf(MU0*float(winding_params.turns)*current/gap,-float(p.saturation),float(p.saturation))
		force+=field*field*area/(2.0*MU0)
		strongest_field=maxf(strongest_field,absf(field))
		feedback[winding_id]=MU0*pow(float(winding_params.turns),2.0)*area*current/(gap*gap)
	var net:=force-float(p.spring)*float(state.displacement)-float(p.load_force)
	var next:=integrate_scalar(float(state.displacement),float(state.velocity),float(p.mass),float(p.damping),net,0.0,dt)
	state.displacement=clampf(next.x,0.0,float(p.stroke))
	state.velocity=next.y if next.x>0.0 and next.x<float(p.stroke) else 0.0
	state.force=force
	state.field_tesla=strongest_field
	for winding_id in feedback:_states[winding_id].emf+=float(feedback[winding_id])*float(state.velocity)

## A carriage fits a compatible coaxial rail but never forms a rigid bond.
static func guide_pair(rail: Dictionary,carriage: Dictionary) -> Dictionary:
	if rail.type!="linear_rail" or carriage.type!="linear_carriage":return {}
	if float(carriage.parameters.bore)+.000001<float(rail.parameters.radius):return {}
	var reach:=(_width(rail)-_width(carriage))*.5
	if reach<0.0:return {}
	var direction:=axis(rail)
	var delta:=_v(carriage.position)-_v(rail.position)
	var axial:=delta.dot(direction)
	if absf(direction.dot(axis(carriage)))<.999 or absf(axial)>reach+.0001:return {}
	if (delta-direction*axial).length()>maxf(.00005,float(carriage.parameters.bore)-float(rail.parameters.radius)):return {}
	return {"a":rail.id,"b":carriage.id,"kind":"linear_guide","reach":reach}

static func guide_links(design_parts: Array) -> Array:
	var rails:=design_parts.filter(func(p):return p.type=="linear_rail")
	var carriages:=design_parts.filter(func(p):return p.type=="linear_carriage")
	var out: Array=[]
	for carriage in carriages:
		var chosen: Dictionary={}
		for rail in rails:
			var fit:=guide_pair(rail,carriage)
			if not fit.is_empty():chosen=fit;break
		if not chosen.is_empty():out.append(chosen)
	return out
