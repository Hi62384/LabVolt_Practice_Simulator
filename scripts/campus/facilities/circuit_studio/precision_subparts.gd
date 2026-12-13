extends RefCounted
## Stable local subpart roles. Geometry is derived from the same functional
## dimensions used by the mechanics solver. Materials are the only overrides
## persisted here; old blueprints without a submaterials map retain their
## previous lumped model. Internal shapes are educational simplified sections,
## not a finite-element model or a complete motor manufacturing specification.
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const KINDS=["dc_motor","generator","servo","coil","solenoid","bearing","hinge","commutator","contact"]
const CONDUCTIVITY={"copper":5.8e7,"aluminum":3.5e7,"brass":1.6e7,"bronze":7e6,"iron":1e7,"steel":6e6,"stainless_steel":1.4e6,"nickel":1.4e7,"zinc":1.7e7,"tin":9e6,"titanium":2.4e6,"lead":4.6e6}

static func supported(part: Dictionary) -> bool:
	return part.get("type","") in KINDS

static func enabled(part: Dictionary) -> bool:
	return supported(part) and part.has("submaterials")

static func _ring(out: Array,role: String,default: String,r: float,bore: float,length: float,y: float,motion: String="fixed") -> void:
	if length<=0.0 or r<=bore:return
	out.append({"role":role,"default":default,"shape":"ring","radius":r,"bore":bore,"length":length,"position":Vector3(0,y,0),"motion":motion})

static func _box(out: Array,role: String,default: String,size: Vector3,position: Vector3,motion: String="fixed") -> void:
	out.append({"role":role,"default":default,"shape":"box","size":size,"position":position,"motion":motion})

static func specs(part: Dictionary) -> Array:
	if not supported(part):return []
	var p: Dictionary=part.parameters
	var r:=float(p.radius)
	var l:=float(p.length)
	var body:=str(part.material)
	var out: Array=[]
	match str(part.type):
		"dc_motor","generator","servo":
			var s:=float(p.shaft_radius)
			var ext:=float(p.shaft_length)
			var gap:=r-s
			var c:=-ext*.5
			var shell_inner:=s+gap*.86
			var core:=s+gap*.32
			var winding:=s+gap*.60
			var magnet_inner:=s+gap*.68
			var bearing_outer:=s+gap*.18
			if part.type=="servo":
				var wall:=minf(gap*.14,l*.07)
				_box(out,"casing",body,Vector3(2*r,wall,2*r),Vector3(0,c-l*.5+wall*.5,0))
				_box(out,"casing",body,Vector3(2*r,wall,2*r),Vector3(0,c+l*.5-wall*.5,0))
				for side in [-1.0,1.0]:
					_box(out,"casing",body,Vector3(wall,maxf(.000001,l-2*wall),2*r),Vector3(side*(r-wall*.5),c,0))
					_box(out,"casing",body,Vector3(2*(r-wall),maxf(.000001,l-2*wall),wall),Vector3(0,c,side*(r-wall*.5)))
			else:
				_ring(out,"casing",body,r,shell_inner,l*.86,c)
				for side in [-1.0,1.0]:
					_ring(out,"casing",body,r,bearing_outer,l*.07,c+side*l*.465)
			for side in [-1.0,1.0]:
				_ring(out,"bearings","steel",bearing_outer,s,l*.07,c+side*l*.465)
			_ring(out,"shaft","steel",s,0.0,l+ext,c+ext*.5,"rotor")
			_ring(out,"rotor_core","iron",core,s,l*.64,c,"rotor")
			_ring(out,"windings","copper",winding,core,l*.64,c,"rotor")
			_ring(out,"magnets","permanent_magnet",shell_inner,magnet_inner,l*.64,c)
			var commutator:=s+gap*.16
			_ring(out,"commutator","copper",commutator,s,l*.09,c-l*.39,"rotor")
			for side in [-1.0,1.0]:
				_box(out,"brushes","carbon_fiber",Vector3(gap*.12,l*.09,gap*.13),Vector3(side*(commutator+gap*.06),c-l*.39,0))
			# Asymmetric shaft key stays inside the declared outer radius.
			_box(out,"shaft","steel",Vector3(s*.6,ext*.5,s*.28),Vector3(s*.72,l*.5,0),"rotor")
			if part.type=="servo":
				_box(out,"horn","nylon",Vector3(r*1.8,ext*.25,r*.3),Vector3(0,l*.5,0),"rotor")
		"coil","solenoid":
			var bore:=float(p.get("bore",r*.4))
			var former:=lerpf(bore,r,.64)
			var length:=l*(.70 if part.type=="solenoid" else 1.0)
			var c:=-l*.15 if part.type=="solenoid" else 0.0
			var motion:="rotor" if part.type=="coil" else "fixed"
			_ring(out,"former","nylon",former,bore,length,c,motion)
			for i in 12:
				_ring(out,"windings","copper",r,former,length*.072,c+(float(i)/11.0-.5)*length*.90,motion)
			if part.type=="solenoid":_ring(out,"plunger","steel",r*.35,0.0,l*.9,l*.05,"slider")
		"bearing":
			var bore:=float(p.bore)
			var middle:=lerpf(bore,r,.35)
			var outer_inner:=lerpf(bore,r,.75)
			_ring(out,"outer_race",body,r,outer_inner,l,0)
			_ring(out,"inner_race","steel",middle,bore,l,0,"rotor")
			# The intermediate annulus is the lumped rolling-element cage.
			_ring(out,"cage","brass",outer_inner,middle,l*.65,0)
		"hinge":
			var s:=r*.55
			for side in [-1.0,1.0]:_ring(out,"mounts",body,r,s,l*.25,side*l*.375)
			_ring(out,"spindle","steel",s,0,l,0,"rotor")
			_ring(out,"moving_sleeve",body,r,s,l*.46,0,"rotor")
		"commutator":
			_ring(out,"segments","copper",r,float(p.bore),l,0,"rotor")
		"contact":
			_box(out,"housing",body,Vector3(r*2,l*.4,r),Vector3(0,-l*.3,0))
			_box(out,"contact_leaf","copper",Vector3(r*1.8,l*.1,r*.5),Vector3(0,l*.2,0))
	return out

static func roles(part: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for spec in specs(part):
		var role: String=spec.role
		if not result.has(role):result[role]={"default":spec.default,"volume":0.0,"motion":spec.motion,"shapes":0}
		result[role].volume+=volume(spec)
		result[role].shapes+=1
	return result

static func volume(spec: Dictionary) -> float:
	if spec.shape=="box":
		var d: Vector3=spec.size
		return d.x*d.y*d.z
	return PI*(pow(float(spec.radius),2)-pow(float(spec.bore),2))*float(spec.length)

static func material(part: Dictionary,role: String,default: String) -> String:
	return str(part.get("submaterials",{}).get(role,default))

static func allowed(role: String,id: String) -> bool:
	if not Materials.DATA.has(id):return false
	if role in ["windings","segments","commutator","contact_leaf"]:return CONDUCTIVITY.has(id)
	if role=="magnets":return id in ["permanent_magnet","ferrite"]
	return true

static func error(part: Dictionary) -> String:
	if not part.has("submaterials"):return ""
	if not supported(part) or not part.submaterials is Dictionary:return "Invalid component subparts"
	var known:=roles(part)
	for role in part.submaterials:
		if not (role is String or role is StringName) or not known.has(str(role)):return "Unknown physical subpart"
		if not part.submaterials[role] is String or not allowed(role,str(part.submaterials[role])):return "Incompatible material for "+str(role)
	return ""

static func enable(part: Dictionary) -> Dictionary:
	var result:=part.duplicate(true)
	if supported(part) and not enabled(part):
		result.submaterials={}
		if result.parameters.has("inertia"):result.parameters.inertia=0.0
		if result.type=="solenoid":result.parameters.mass=0.0
	return result

static func mass(part: Dictionary,motion: String="") -> float:
	var total:=0.0
	for spec in specs(part):
		if not motion.is_empty() and spec.motion!=motion:continue
		var id:=material(part,str(spec.role),str(spec.default))
		total+=volume(spec)*float(Materials.info(id).get("density",0.0))
	return maxf(0.000000001,total)

static func inertia(part: Dictionary) -> float:
	var total:=0.0
	for spec in specs(part):
		if spec.motion!="rotor":continue
		var id:=material(part,str(spec.role),str(spec.default))
		var m:=volume(spec)*float(Materials.info(id).get("density",0.0))
		if spec.shape=="box":
			var d: Vector3=spec.size
			var at: Vector3=spec.position
			total+=m*((d.x*d.x+d.z*d.z)/12.0+at.x*at.x+at.z*at.z)
		else:total+=.5*m*(pow(float(spec.radius),2)+pow(float(spec.bore),2))
	return maxf(1e-10,total)

static func price(part: Dictionary) -> int:
	var total:=0.0
	for spec in specs(part):
		var id:=material(part,str(spec.role),str(spec.default))
		total+=volume(spec)*float(Materials.info(id).get("cost_per_m3",0.0))
	return maxi(1,ceili(total))

## The stored winding/contact resistance is a copper reference for the same
## geometry. This accounts for relative material resistivity; it does not
## infer magnetic constants or wire temperature from generic material data.
static func resistance(part: Dictionary,nominal: float) -> float:
	if not enabled(part):return nominal
	var role:="windings" if part.type in ["dc_motor","generator","servo","coil","solenoid"] else "segments" if part.type=="commutator" else "contact_leaf" if part.type=="contact" else ""
	if role.is_empty():return nominal
	var id:=material(part,role,"copper")
	return nominal*float(CONDUCTIVITY.copper)/float(CONDUCTIVITY.get(id,CONDUCTIVITY.copper))

static func summary(part: Dictionary,role: String) -> String:
	var info: Dictionary=roles(part).get(role,{})
	if info.is_empty():return ""
	var id:=material(part,role,str(info.default))
	var density:=float(Materials.info(id).density)
	return "%.3f cm³ · %.3f g · %s"%[float(info.volume)*1e6,float(info.volume)*density*1000.0,"Moving" if info.motion!="fixed" else "Stationary"]
