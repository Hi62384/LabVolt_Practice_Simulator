extends RefCounted
## External, softened dipole model for exposed magnets, powered coils and
## bulk magnetic materials. Explicit motor/core joints retain their own model.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const MU0:=1.2566370614359173e-6
const K:=1e-7
const MAX_FORCE:=10000.0
const MAX_PAIRS:=4096
var sources: Array=[]
var targets: Array=[]
var excluded: Dictionary={}
var readings: Dictionary={}

static func pair_key(a: String,b: String) -> String:
	return a+"|"+b if a<b else b+"|"+a

func configure(design: Dictionary) -> void:
	sources.clear();targets.clear();excluded.clear();readings.clear()
	for part in design.parts:
		var kind:=str(part.type)
		# Internal motor/solenoid fields are already represented by their
		# electromechanical model, not by an external unshielded dipole.
		if kind not in ["structural_block","magnet","magnetic_core","coil","shaft","rotor","spur_gear","helical_gear","bevel_gear","face_gear","worm_wheel","internal_gear","bearing","rack"]:continue
		var profile:=Materials.magnetic_profile(str(part.material))
		var d:=P.dimensions(part)
		var volume:=d.x*d.y*d.z if kind in ["structural_block","rack"] else PI*d.x*d.z*d.y*.25
		var p: Dictionary=part.get("parameters",{})
		var radius:=maxf(.0001,d.length()*.35)
		var remanence:=float(profile.remanence)
		var permeability:=float(profile.permeability)
		var saturation:=float(profile.saturation)
		if kind=="magnet":remanence=float(p.field_tesla);permeability=1.05;saturation=maxf(saturation,remanence)
		if kind=="magnetic_core":permeability=float(p.permeability);saturation=float(p.saturation)
		if kind=="coil":remanence=0.0;permeability=1.0
		if kind!="coil" and remanence<=0.0 and permeability<=1.0:continue
		var source:=kind=="coil" or remanence>0.0
		var range_m:=float(p.get("range",clampf(radius*8.0,.015,2.0)))
		var record: Dictionary={"id":part.id,"kind":kind,"volume":volume,"radius":radius,"remanence":remanence,"permeability":permeability,"saturation":saturation,"range":range_m,"turn_area":float(p.get("turns",0))*float(p.get("area",0)),"source":source}
		targets.append(record)
		if source:sources.append(record)
	for joint in design.get("joints",[]):
		if joint.kind=="magnetic":excluded[pair_key(joint.a,joint.b)]=true

static func field(moment: Vector3,direction: Vector3,distance: float) -> Vector3:
	return K*(3.0*direction*moment.dot(direction)-moment)/pow(maxf(distance,.0001),3.0)

static func dipole_force(first: Vector3,second: Vector3,direction: Vector3,distance: float) -> Vector3:
	# Force on the second dipole, direction from first to second.
	var a:=first.dot(direction)
	var b:=second.dot(direction)
	return 3.0*K/pow(maxf(distance,.0001),4.0)*(a*second+b*first+direction*(first.dot(second)-5.0*a*b))

static func induced_moment(profile: Dictionary,local_field: Vector3) -> Vector3:
	var chi:=maxf(0.0,float(profile.permeability)-1.0)
	var effective:=chi/(1.0+chi/3.0)
	var volume:=float(profile.volume)
	return (local_field*(effective*volume/MU0)).limit_length(float(profile.saturation)*volume/MU0)

func _moment(record: Dictionary,pose: Transform3D,signals: Dictionary) -> Vector3:
	if record.kind=="coil":return pose.basis.y*float(signals.get(record.id,{}).get("current",0.0))*float(record.turn_area)
	return pose.basis.y*float(record.remanence)*float(record.volume)/MU0

func forces(poses: Dictionary,signals: Dictionary,body_for: Dictionary,owners: Dictionary) -> Dictionary:
	readings.clear()
	var out: Dictionary={}
	if sources.is_empty():return out
	var spatial: Array=[]
	for target in targets:
		if not poses.has(target.id):continue
		var pose: Transform3D=poses[target.id]
		spatial.append({"record":target,"pose":pose,"x":pose.origin.x})
	spatial.sort_custom(func(a,b):return float(a.x)<float(b.x))
	var seen: Dictionary={}
	var count:=0
	for first in sources:
		if not poses.has(first.id):continue
		var a: Transform3D=poses[first.id]
		var ma:=_moment(first,a,signals)
		if ma.length_squared()<1e-20:continue
		var reach:=float(first.range)
		for item in spatial:
			if float(item.x)<a.origin.x-reach:continue
			if float(item.x)>a.origin.x+reach:break
			var second: Dictionary=item.record
			if first.id==second.id:continue
			var key:=pair_key(first.id,second.id)
			if excluded.has(key) or seen.has(key):continue
			if body_for.get(first.id,-1)==body_for.get(second.id,-2) and str(owners.get(first.id,""))==str(owners.get(second.id,"")):continue
			var b: Transform3D=item.pose
			var offset:=b.origin-a.origin
			var gap:=offset.length()
			if gap<1e-8 or gap>=reach:continue
			var direction:=offset/gap
			var distance:=sqrt(gap*gap+pow((float(first.radius)+float(second.radius))*.5,2.0))
			var fa:=field(ma,direction,distance)
			var mb:=_moment(second,b,signals) if second.source else induced_moment(second,fa)
			if mb.length_squared()<1e-20:continue
			seen[key]=true
			count+=1
			var fade:=1.0-smoothstep(reach*.8,reach,gap)
			var force: Vector3=(dipole_force(ma,mb,direction,distance)*fade).limit_length(MAX_FORCE)
			var torque_a:=ma.cross(field(mb,-direction,distance))*fade
			var torque_b:=mb.cross(fa)*fade
			_add(out,str(first.id),-force,torque_a,field(mb,-direction,distance).length()*fade)
			_add(out,str(second.id),force,torque_b,fa.length()*fade)
			if count>=MAX_PAIRS:return out
	return out

func _add(out: Dictionary,id: String,force: Vector3,torque: Vector3,field_strength: float) -> void:
	if not out.has(id):out[id]={"force":Vector3.ZERO,"torque":Vector3.ZERO}
	out[id].force+=force;out[id].torque+=torque
	var total: Vector3=out[id].force
	var reading: Dictionary=readings.get(id,{"magnetic_force":0.0,"external_field":0.0})
	reading.magnetic_force=total.length()
	reading.external_field=float(reading.external_field)+field_strength
	readings[id]=reading
