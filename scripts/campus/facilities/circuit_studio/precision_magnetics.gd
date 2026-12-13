extends RefCounted
## Finite-volume magnetic quadrature with a softened energy-gradient kernel.
## Near sources use eight distributed dipoles; far sources use the exact
## net moment. Induced material magnetization responds to the vector sum of
## external fields with shape-dependent demagnetization and saturation.
## Explicit motor/core joints retain their specialized coupling.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const MU0:=1.2566370614359173e-6
const K:=1e-7
const MAX_FORCE:=10000.0
const MAX_PAIRS:=4096
const MAX_CANDIDATES:=32768
const MATERIAL_ITERATIONS:=3
const NEAR_WORK:=8192
var sources: Array=[]
var targets: Array=[]
var excluded: Dictionary={}
var readings: Dictionary={}
var emfs: Dictionary={}
var previous_flux: Dictionary={}
var budget_limited:=false
var advanced:=false
var mutuals: Dictionary={}
var previous_mutuals: Dictionary={}
var _mutual_baseline:=false

static func pair_key(a: String,b: String) -> String:
	return a+"|"+b if a<b else b+"|"+a

## Ellipsoid demagnetizing factors, from the standard integral with
## logarithmic quadrature. Their sum is one, even for thin plates/long rods.
static func demagnetization(dimensions: Vector3) -> Vector3:
	var a:=dimensions/maxf(dimensions.x,maxf(dimensions.y,dimensions.z))
	a=a.max(Vector3.ONE*.00001)
	var square:=a*a
	var low:=log(minf(square.x,minf(square.y,square.z)))-12.0
	var high:=log(maxf(square.x,maxf(square.y,square.z)))+12.0
	var step:=(high-low)/64.0
	var factors:=Vector3.ZERO
	for i in 64:
		var s:=exp(low+(float(i)+.5)*step)
		var d:=square+Vector3.ONE*s
		var weight:=s*step*a.x*a.y*a.z/(2.0*sqrt(d.x*d.y*d.z))
		factors+=Vector3(weight/d.x,weight/d.y,weight/d.z)
	return factors/maxf(1e-12,factors.x+factors.y+factors.z)

static func local_samples(dimensions: Vector3,kind: String,turn_area: float=0.0,turns: float=0.0) -> PackedVector3Array:
	var points:=PackedVector3Array()
	if kind in ["structural_block","rack"]:
		for bit in 8:
			points.append(Vector3(1.0 if bit&1 else -1.0,1.0 if bit&2 else -1.0,1.0 if bit&4 else -1.0)*dimensions/(2.0*sqrt(3.0)))
	else:
		var radius:=minf(dimensions.x,dimensions.z)*.5/sqrt(2.0)
		if kind=="coil" and turns>0.0:radius=minf(minf(dimensions.x,dimensions.z)*.49,sqrt(maxf(0.0,turn_area/turns)/PI)*.70710678)
		for level in [-1.0,1.0]:
			for i in 4:
				var angle: float=TAU*(float(i)+.5)/4.0
				points.append(Vector3(cos(angle)*radius,float(level)*dimensions.y/(2.0*sqrt(3.0)),sin(angle)*radius))
	return points

func configure(design: Dictionary) -> void:
	sources.clear();targets.clear();excluded.clear();readings.clear();emfs.clear();previous_flux.clear();mutuals.clear();previous_mutuals.clear()
	advanced=bool(design.get("simulation",{}).get("advanced_magnetics",false))
	_mutual_baseline=false
	for part in design.parts:
		var kind:=str(part.type)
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
		if kind!="coil" and remanence<=0.0 and absf(permeability-1.0)<1e-8:continue
		var source:=kind=="coil" or remanence>0.0
		var range_m:=float(p.get("range",clampf(radius*8.0,.015,2.0)))
		var turns:=float(p.get("turns",0.0))
		var turn_area:=turns*float(p.get("area",0.0))
		var record: Dictionary={"id":part.id,"kind":kind,"volume":volume,"radius":radius,"remanence":remanence,"permeability":permeability,"saturation":saturation,"range":range_m,"turn_area":turn_area,"inductance":float(p.get("inductance",.02)),"max_current":float(p.get("max_current",20.0)),"source":source,"demag":demagnetization(d),"samples":local_samples(d,kind,turn_area,turns)}
		targets.append(record)
		if source:sources.append(record)
	# Exclude pairs already represented by the specialized reciprocal
	# motor/commutator or guided-core model, not arbitrary nearby materials.
	for joint in design.get("joints",[]):
		if joint.kind=="magnetic":excluded[pair_key(joint.a,joint.b)]=true

static func field(moment: Vector3,direction: Vector3,distance: float) -> Vector3:
	return softened_field(moment,direction*distance,0.0)

static func softened_field(moment: Vector3,offset: Vector3,softness: float) -> Vector3:
	var s2:=maxf(1e-12,offset.length_squared()+softness*softness)
	var inv3:=1.0/(s2*sqrt(s2))
	return K*inv3*(3.0*offset*moment.dot(offset)/s2-moment)

static func dipole_force(first: Vector3,second: Vector3,direction: Vector3,distance: float) -> Vector3:
	return softened_force(first,second,direction*distance,0.0)

static func softened_force(first: Vector3,second: Vector3,offset: Vector3,softness: float) -> Vector3:
	# Exact derivative of -m2 dot B1 for the same softened potential.
	var s2:=maxf(1e-12,offset.length_squared()+softness*softness)
	var a:=first.dot(offset);var b:=second.dot(offset)
	return (3.0*K/(s2*s2*sqrt(s2)))*(a*second+b*first+offset*(first.dot(second)-5.0*a*b/s2))

static func induced_moment(profile: Dictionary,local_field: Vector3,basis: Basis=Basis.IDENTITY) -> Vector3:
	var chi:=float(profile.permeability)-1.0
	var n: Vector3=profile.get("demag",Vector3.ONE/3.0)
	var susceptibility:=Vector3.ONE*chi/(Vector3.ONE+n*chi)
	var volume:=float(profile.volume)
	var moment:=basis*((basis.inverse()*local_field)*susceptibility)*(volume/MU0)
	var saturation:=float(profile.saturation)
	return moment.limit_length(saturation*volume/MU0) if saturation>0.0 else moment

func _moment(record: Dictionary,pose: Transform3D,signals: Dictionary) -> Vector3:
	if record.kind=="coil":
		var current:=clampf(float(signals.get(record.id,{}).get("current",0.0)),-float(record.max_current),float(record.max_current))
		return pose.basis.y*current*float(record.turn_area) if is_finite(current) else Vector3.ZERO
	return pose.basis.y*float(record.remanence)*float(record.volume)/MU0

static func _cloud(record: Dictionary,pose: Transform3D,near: bool) -> PackedVector3Array:
	var cloud:=PackedVector3Array()
	if not near:cloud.append(pose.origin);return cloud
	for point in record.samples:cloud.append(pose*point)
	return cloud

static func _field_from(cloud: PackedVector3Array,moment: Vector3,point: Vector3,softness: float) -> Vector3:
	var out:=Vector3.ZERO
	var sample:=moment/float(cloud.size())
	for center in cloud:out+=softened_field(sample,point-center,softness)
	return out

## Pair force and both torques are integrated over the same sample pairs,
## preserving action/reaction and angular momentum (up to float rounding).
static func pair_wrench(a: PackedVector3Array,b: PackedVector3Array,ma: Vector3,mb: Vector3,center_a: Vector3,center_b: Vector3,softness: float) -> Dictionary:
	var fa:=Vector3.ZERO;var ta:=Vector3.ZERO;var tb:=Vector3.ZERO
	var am:=ma/float(a.size());var bm:=mb/float(b.size())
	for pa in a:
		for pb in b:
			var offset: Vector3=pb-pa
			var f:=softened_force(am,bm,offset,softness)
			fa+=f
			ta+=am.cross(softened_field(bm,-offset,softness))-(pa-center_a).cross(f)
			tb+=bm.cross(softened_field(am,offset,softness))+(pb-center_b).cross(f)
	return {"force":fa,"torque_a":ta,"torque_b":tb}

func forces(poses: Dictionary,signals: Dictionary,body_for: Dictionary,owners: Dictionary,dt: float=0.0) -> Dictionary:
	readings.clear();emfs.clear();mutuals.clear();budget_limited=false
	var out: Dictionary={}
	if sources.is_empty():return out
	var by_id: Dictionary={}
	var moments: Dictionary={}
	var fields: Dictionary={}
	var permanent_fields: Dictionary={}
	var spatial: Array=[]
	var reach_max:=0.0
	for target in targets:
		if not poses.has(target.id):continue
		var pose: Transform3D=poses[target.id]
		by_id[target.id]=target;fields[target.id]=Vector3.ZERO;permanent_fields[target.id]=Vector3.ZERO
		if target.source:
			moments[target.id]=_moment(target,pose,signals)
			reach_max=maxf(reach_max,float(target.range))
		spatial.append({"record":target,"pose":pose,"x":pose.origin.x})
	spatial.sort_custom(func(a,b):return float(a.x)<float(b.x))
	var pairs: Array=[]
	var first_records:=sources.duplicate()
	if advanced:
		for target in targets:
			if not target.source:first_records.append(target)
	var checked:=0
	for first in first_records:
		if checked>=MAX_CANDIDATES:budget_limited=true;break
		if not poses.has(first.id):continue
		var a: Transform3D=poses[first.id]
		# Binary-search the sweep interval instead of rescanning distant targets.
		var low:=0;var high:=spatial.size()
		while low<high:
			var mid: int=(low+high)>>1
			if float(spatial[mid].x)<a.origin.x-reach_max:low=mid+1
			else:high=mid
		for index in range(low,spatial.size()):
			var item: Dictionary=spatial[index]
			if float(item.x)>a.origin.x+reach_max:break
			var second: Dictionary=item.record
			if first.id==second.id:continue
			if first.source:
				if second.source and str(first.id)>str(second.id):continue
			elif second.source or str(first.id)>str(second.id):continue
			checked+=1
			if checked>MAX_CANDIDATES:budget_limited=true;break
			var b: Transform3D=item.pose
			var reach:=maxf(float(first.range),float(second.range) if second.source or advanced else 0.0)
			var gap_squared:=a.origin.distance_squared_to(b.origin)
			if gap_squared<1e-16 or gap_squared>=reach*reach:continue
			var key:=pair_key(first.id,second.id)
			if excluded.has(key):continue
			var gap:=sqrt(gap_squared)
			pairs.append({"a":first.id,"b":second.id,"gap":gap,"reach":reach,"key":key})
	# Closest interactions receive finite-volume integration first, with
	# deterministic ordering independent of catalogue insertion order.
	pairs.sort_custom(func(a,b):return str(a.key)<str(b.key) if float(a.gap)==float(b.gap) else float(a.gap)<float(b.gap))
	if pairs.size()>MAX_PAIRS:pairs.resize(MAX_PAIRS);budget_limited=true
	var work:=0
	var near_clouds: Dictionary={};var far_clouds: Dictionary={}
	for pair in pairs:
		var a: Dictionary=by_id[pair.a];var b: Dictionary=by_id[pair.b]
		var pa: Transform3D=poses[pair.a];var pb: Transform3D=poses[pair.b]
		var scale:=float(a.radius)+float(b.radius)
		var near:=float(pair.gap)<scale*4.0 and work+64<=NEAR_WORK
		if float(pair.gap)<scale*4.0 and not near:budget_limited=true
		if near:work+=64
		var clouds: Dictionary=near_clouds if near else far_clouds
		if not clouds.has(pair.a):clouds[pair.a]=_cloud(a,pa,near)
		if not clouds.has(pair.b):clouds[pair.b]=_cloud(b,pb,near)
		pair.cloud_a=clouds[pair.a];pair.cloud_b=clouds[pair.b]
		pair.softness=maxf(.00001,scale*.12)
		pair.fade=1.0-smoothstep(float(pair.reach)*.8,float(pair.reach),float(pair.gap))
		var ma: Vector3=moments.get(pair.a,Vector3.ZERO)
		var mb: Vector3=moments.get(pair.b,Vector3.ZERO)
		var field_a:=_field_from(pair.cloud_b,mb,pa.origin,float(pair.softness))*float(pair.fade)
		var field_b:=_field_from(pair.cloud_a,ma,pb.origin,float(pair.softness))*float(pair.fade)
		fields[pair.a]+=field_a;fields[pair.b]+=field_b
		if float(b.remanence)>0.0:permanent_fields[pair.a]+=field_a
		if float(a.remanence)>0.0:permanent_fields[pair.b]+=field_b
	# Superposition before saturation: two opposing external fields cancel
	# rather than magnetizing the same material independently twice.
	for target in targets:
		if target.source or not poses.has(target.id):continue
		moments[target.id]=induced_moment(target,fields[target.id],poses[target.id].basis)
	# Iterated material response includes the field of other induced bodies.
	# Under-relaxation and saturation keep dense high-permeability networks
	# finite. Far pairs remain single-dipole interactions.
	if advanced:
		for _iteration in MATERIAL_ITERATIONS:
			var next_fields: Dictionary={}
			for id in fields:next_fields[id]=Vector3.ZERO
			for pair in pairs:
				var ma: Vector3=moments.get(pair.a,Vector3.ZERO)
				var mb: Vector3=moments.get(pair.b,Vector3.ZERO)
				if mb.length_squared()>1e-24 and not by_id[pair.a].source:next_fields[pair.a]+=_field_from(pair.cloud_b,mb,poses[pair.a].origin,float(pair.softness))*float(pair.fade)
				if ma.length_squared()>1e-24 and not by_id[pair.b].source:next_fields[pair.b]+=_field_from(pair.cloud_a,ma,poses[pair.b].origin,float(pair.softness))*float(pair.fade)
			for target in targets:
				if target.source or not poses.has(target.id):continue
				var prior: Vector3=moments.get(target.id,Vector3.ZERO)
				var desired:=induced_moment(target,next_fields[target.id],poses[target.id].basis)
				moments[target.id]=prior.lerp(desired,.5)
		for id in fields:fields[id]=Vector3.ZERO
		_compile_mutuals(pairs,by_id,poses,signals,dt)
	for pair in pairs:
		var ma: Vector3=moments.get(pair.a,Vector3.ZERO);var mb: Vector3=moments.get(pair.b,Vector3.ZERO)
		if advanced:
			if mb.length_squared()>1e-24:fields[pair.a]+=_field_from(pair.cloud_b,mb,poses[pair.a].origin,float(pair.softness))*float(pair.fade)
			if ma.length_squared()>1e-24:fields[pair.b]+=_field_from(pair.cloud_a,ma,poses[pair.b].origin,float(pair.softness))*float(pair.fade)
		if ma.length_squared()<1e-24 or mb.length_squared()<1e-24:continue
		var pa: Transform3D=poses[pair.a];var pb: Transform3D=poses[pair.b]
		var wrench:=pair_wrench(pair.cloud_a,pair.cloud_b,ma,mb,pa.origin,pb.origin,float(pair.softness))
		var force: Vector3=wrench.force
		var cap:=minf(1.0,MAX_FORCE/maxf(1e-9,force.length()))*float(pair.fade)
		var ta: Vector3=wrench.torque_a*cap;var tb: Vector3=wrench.torque_b*cap
		force*=cap
		_add(out,str(pair.a),-force,ta)
		_add(out,str(pair.b),force,tb)
		# Publish the induced target's field back to the hard source too.
		if not advanced and not by_id[pair.b].source:fields[pair.a]+=_field_from(pair.cloud_b,mb,pa.origin,float(pair.softness))*float(pair.fade)
		if not advanced and not by_id[pair.a].source:fields[pair.b]+=_field_from(pair.cloud_a,ma,pb.origin,float(pair.softness))*float(pair.fade)
	for target in targets:
		if not poses.has(target.id):continue
		var f: Vector3=fields[target.id]
		if out.has(target.id) or f.length_squared()>1e-20:
			var force: Vector3=out.get(target.id,{}).get("force",Vector3.ZERO)
			readings[target.id]={"magnetic_force":force.length(),"external_field":f.length(),"external_field_vector":P.encode(f)}
		if advanced and readings.has(target.id):readings[target.id].magnetic_moment=Vector3(moments.get(target.id,Vector3.ZERO)).length()
		if target.kind=="coil":
			var external: Vector3=permanent_fields[target.id]
			var flux:=float(target.turn_area)*external.dot(poses[target.id].basis.y)
			# Voltage opposing changing permanent-magnet flux. Keep coil
			# self-inductance in the electrical solver; do not double-count it.
			var emf:=clampf((flux-float(previous_flux[target.id]))/dt,-1000.0,1000.0) if dt>0.0 and previous_flux.has(target.id) else 0.0
			previous_flux[target.id]=flux;emfs[target.id]=clampf(emf+float(emfs.get(target.id,0.0)),-1000.0,1000.0)
			if readings.has(target.id):
				readings[target.id].external_emf=emfs[target.id]
				readings[target.id].magnetic_flux=float(target.turn_area)*f.dot(poses[target.id].basis.y)
				if advanced:readings[target.id].mutual_inductances=mutuals.get(target.id,{}).duplicate()
	return out

# A reciprocal finite-area coil coefficient is stamped implicitly into
# the electrical solver. Normalize the row sums so the inductance matrix
# remains positive definite even with many tightly packed windings.
func _compile_mutuals(pairs: Array,by_id: Dictionary,poses: Dictionary,signals: Dictionary,dt: float) -> void:
	var candidates: Array=[]
	var sums: Dictionary={}
	for pair in pairs:
		var a: Dictionary=by_id[pair.a];var b: Dictionary=by_id[pair.b]
		if a.kind!="coil" or b.kind!="coil":continue
		var pa: Transform3D=poses[pair.a];var pb: Transform3D=poses[pair.b]
		var ua:=pa.basis.y*float(a.turn_area)
		var ub:=pb.basis.y*float(b.turn_area)
		var coefficient:=0.0
		for point in pair.cloud_a:
			coefficient+=ua.dot(_field_from(pair.cloud_b,ub,point,float(pair.softness)))
		coefficient*=float(pair.fade)/float(pair.cloud_a.size())
		var scale:=sqrt(maxf(1e-18,float(a.inductance)*float(b.inductance)))
		var normalized:=clampf(coefficient/scale,-.8,.8)
		if absf(normalized)<1e-7:continue
		candidates.append({"a":pair.a,"b":pair.b,"key":pair.key,"scale":scale,"normalized":normalized})
		sums[pair.a]=float(sums.get(pair.a,0.0))+absf(normalized)
		sums[pair.b]=float(sums.get(pair.b,0.0))+absf(normalized)
	var current: Dictionary={}
	for pair in candidates:
		var scale_factor:=minf(1.0,.8/maxf(.8,maxf(float(sums[pair.a]),float(sums[pair.b]))))
		# Relative quantization retains physically weak air-core coupling
		# instead of rounding small, valid mutual inductances to zero.
		var normalized:=float(pair.normalized)*scale_factor
		var quantum:=pow(10.0,floorf(log(maxf(1e-15,absf(normalized)))/log(10.0))-3.0)
		var value:=snappedf(normalized,quantum)*float(pair.scale)
		if value==0.0:continue
		if not mutuals.has(pair.a):mutuals[pair.a]={}
		if not mutuals.has(pair.b):mutuals[pair.b]={}
		mutuals[pair.a][pair.b]=value;mutuals[pair.b][pair.a]=value
		current[pair.key]={"a":pair.a,"b":pair.b,"m":value}
		if dt>0.0 and _mutual_baseline:
			var rate: float=(value-float(previous_mutuals.get(pair.key,{}).get("m",0.0)))/dt
			emfs[pair.a]=float(emfs.get(pair.a,0.0))+rate*float(signals.get(pair.b,{}).get("current",0.0))
			emfs[pair.b]=float(emfs.get(pair.b,0.0))+rate*float(signals.get(pair.a,{}).get("current",0.0))
	if dt>0.0 and _mutual_baseline:
		for key in previous_mutuals:
			if current.has(key):continue
			var old: Dictionary=previous_mutuals[key]
			var rate: float=-float(old.m)/dt
			emfs[old.a]=float(emfs.get(old.a,0.0))+rate*float(signals.get(old.b,{}).get("current",0.0))
			emfs[old.b]=float(emfs.get(old.b,0.0))+rate*float(signals.get(old.a,{}).get("current",0.0))
	previous_mutuals=current
	_mutual_baseline=true

func _add(out: Dictionary,id: String,force: Vector3,torque: Vector3) -> void:
	if not out.has(id):out[id]={"force":Vector3.ZERO,"torque":Vector3.ZERO}
	out[id].force+=force;out[id].torque+=torque
