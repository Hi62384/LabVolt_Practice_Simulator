extends RefCounted
## Reduced-order structural mechanics, not a continuum/finite-element mesh.
## Detect end-supported rectangular members with a single load path, evaluate
## combined axial/bending/shear stress and Euler buckling, keep plastic set,
## and physically sever overloaded support bridges in the runtime body graph.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const Deform=preload("res://scripts/campus/facilities/circuit_studio/precision_deformation.gd")
const MIN_VISIBLE:=.000005
var records: Array=[]
var active_bodies: Dictionary={}
var adjustments: Dictionary={}
var deformations: Dictionary={}
var readings: Dictionary={}

static func pair_key(a: String,b: String) -> String:
	return a+"|"+b if a<b else b+"|"+a

func configure(design: Dictionary,bodies: Array,parts: Dictionary,edges: Array) -> void:
	records.clear();active_bodies.clear();adjustments.clear();deformations.clear();readings.clear()
	if not design.parts.any(func(part):return part.type=="structural_block" and P.dimensions(part).length_squared()>0.0):return
	var neighbors: Dictionary={}
	var links: Dictionary={}
	for part in design.parts:neighbors[part.id]=[]
	for edge in edges:
		var a:=str(edge.a);var b:=str(edge.b)
		var key:=pair_key(a,b)
		if not links.has(key):
			neighbors[a].append(b);neighbors[b].append(a);links[key]=edge
		elif edge.has("a_face"):links[key]=edge
	for index in bodies.size():
		var body: Dictionary=bodies[index]
		if body.members.size()<2:continue
		var root: String=body.members[0]
		if not body.fixed:
			var low:=INF
			for id in body.members:
				if parts[id].type=="physical_input":continue
				var y:=P.world_bounds(parts[id]).position.y
				if y<low:low=y;root=id
		var parents: Dictionary={root:""}
		var pending: Array=[root]
		var cursor:=0
		while cursor<pending.size():
			var id: String=pending[cursor];cursor+=1
			for other in neighbors[id]:
				if parents.has(other):continue
				parents[other]=id;pending.append(other)
		for id in pending:
			var part: Dictionary=parts[id]
			var parent:=str(parents[id])
			if parent.is_empty() or part.type!="structural_block":continue
			var size:=P.dimensions(part)
			var edge: Dictionary=links[pair_key(id,parent)]
			if not edge.has("a_face"):
				edge=P.face_contact(part,parts[parent])
				if edge.is_empty():continue
			var face:=int(edge.a_face if edge.a==id else edge.b_face)
			var axis:=int(face/2)
			# Only a clear end mounting qualifies as a cantilever. Plates
			# supported on several sides need a plate/FE solver instead.
			if size[axis]<1.5*maxf(size[(axis+1)%3],size[(axis+2)%3]):continue
			var branch: Array=[id]
			var visited: Dictionary={id:true}
			var at:=0
			var redundant:=false
			while at<branch.size():
				var member: String=branch[at];at+=1
				for other in neighbors[member]:
					if member==id and other==parent:continue
					if other==parent:redundant=true;break
					if not visited.has(other):visited[other]=true;branch.append(other)
				if redundant:break
			if redundant:continue
			var material:=str(part.material)
			var modulus:=Materials.property_value(material,"Stiffness")
			var tension:=Materials.property_value(material,"Tensile strength")
			if modulus<=0.0 or tension<=0.0:continue
			var yield_strength:=Materials.property_value(material,"Yield strength")
			var compression:=Materials.property_value(material,"Crushing strength",yield_strength if yield_strength>0.0 else tension)
			records.append({"id":id,"parent":parent,"branch":branch,"axis":axis,"sign":-1.0 if face%2==1 else 1.0,"size":size,"modulus":modulus,"tension":tension,"compression":compression,"yield_strength":yield_strength,"plastic":Vector3.ZERO,"plastic_extension":0.0,"failed":false})
			active_bodies[index]=true

## Loads use local coordinates from the fixed end, with their actual lever arm.
## Point-force and couple deflections are analytical Euler-Bernoulli solutions.
static func response(size: Vector3,axis: int,sign_axis: float,modulus: float,loads: Array) -> Dictionary:
	var n:=Vector3.ZERO;n[axis]=sign_axis
	var length:=size[axis]
	var u:=(axis+1)%3
	var v:=(axis+2)%3
	var area:=size[u]*size[v]
	var force:=Vector3.ZERO
	var moment:=Vector3.ZERO
	var bend:=Vector3.ZERO
	var extension:=0.0
	var min_inertia:=INF
	for i in [u,v]:
		var cross_axis:=3-axis-int(i)
		var inertia:=size[cross_axis]*pow(size[i],3.0)/12.0
		min_inertia=minf(min_inertia,inertia)
	for load in loads:
		var f: Vector3=load.force
		var arm: Vector3=load.arm
		var torque: Vector3=load.get("torque",Vector3.ZERO)
		var lever:=clampf(arm.dot(n),0.0,length)
		var m:=arm.cross(f)+torque
		force+=f;moment+=m
		extension+=f.dot(n)*lever/maxf(1e-18,modulus*area)
		for i in [u,v]:
			var transverse:=Vector3.ZERO;transverse[i]=1.0
			var cross_axis:=3-axis-int(i)
			var inertia:=size[cross_axis]*pow(size[i],3.0)/12.0
			var couple:=m.dot(n.cross(transverse))-f[i]*lever
			bend[i]+=(f[i]*lever*lever*(3.0*length-lever)/6.0+couple*lever*(2.0*length-lever)*.5)/maxf(1e-18,modulus*inertia)
	var axial:=force.dot(n)/maxf(area,1e-18)
	var bending:=0.0
	for i in [u,v]:
		var transverse:=Vector3.ZERO;transverse[i]=1.0
		var cross_axis:=3-axis-int(i)
		var inertia:=size[cross_axis]*pow(size[i],3.0)/12.0
		bending+=absf(moment.dot(n.cross(transverse)))*size[i]*.5/maxf(inertia,1e-18)
	var shear:=1.5*(force-n*force.dot(n)).length()/maxf(area,1e-18)
	var tension:=maxf(0.0,axial+bending)
	var compression:=maxf(0.0,-axial+bending)
	var buckling:=PI*PI*modulus*min_inertia/(4.0*length*length)
	return {"bend":bend,"extension":extension,"tension":tension,"compression":compression,"equivalent":sqrt(pow(maxf(tension,compression),2.0)+3.0*shear*shear),"shear":shear,"buckling_ratio":maxf(0.0,-force.dot(n))/maxf(buckling,1e-18)}

func advance(env: RefCounted,poses: Dictionary,dt: float) -> void:
	adjustments.clear();deformations.clear()
	if records.is_empty():return
	var gravity:=float(env.blueprint.get("simulation",{}).get("gravity",9.81))
	var grounded: Dictionary={}
	for record in records:
		var id: String=record.id
		if record.failed:
			_store_shape(record,record.plastic,float(record.plastic_extension))
			continue
		var index: int=env.body_for[id]
		if env.body_for[record.parent]!=index:continue
		var body: Dictionary=env.bodies[index]
		var members: Array=record.branch.filter(func(member):return env.body_for.get(member,-1)==index)
		if not grounded.has(index):grounded[index]=body.fixed or env._bounds(body,poses).position.y<=env.floor_height+.00005
		var beam_pose: Transform3D=env.world_pose(id,poses[id])
		var data: Dictionary={"axis":record.axis,"sign":record.sign}
		var n:=Deform.direction(data)
		var size: Vector3=record.size
		var length:=size[int(record.axis)]
		var root:=beam_pose* (-n*length*.5)
		var inverse:=beam_pose.basis.inverse()
		var supported_elsewhere:=false
		if not body.fixed and grounded[index]:
			for member in members:
				if env.parts[member].type=="physical_input":continue
				var member_pose: Transform3D=env.world_pose(member,poses[member])
				if env.support_point(env.parts[member],member_pose,Vector3.DOWN).y<=env.floor_height+.00005:
					supported_elsewhere=true;break
		var loads: Array=[]
		for member in members:
			var member_pose: Transform3D=env.world_pose(member,poses[member])
			var f:=Vector3.DOWN*(M.mass(env.parts[member])*gravity if grounded[index] and not supported_elsewhere else 0.0)
			var torque:=Vector3.ZERO
			for source in [env.grab_loads,env.magnetic_loads]:
				if not source.has(member):continue
				f+=source[member].force
				torque+=source[member].get("torque",Vector3.ZERO)
			if f.length_squared()<1e-20 and torque.length_squared()<1e-20:continue
			loads.append({"force":inverse*f,"arm":inverse*(member_pose.origin-root),"torque":inverse*torque})
		var result:=response(size,int(record.axis),float(record.sign),float(record.modulus),loads)
		var stress:=float(result.equivalent)
		var ultimate:=maxf(float(result.tension)/float(record.tension),float(result.compression)/float(record.compression))
		ultimate=maxf(ultimate,float(result.shear)/maxf(1.0,minf(float(record.tension),float(record.compression))*.58))
		ultimate=maxf(ultimate,float(result.buckling_ratio))
		var elastic: Vector3=result.bend
		var extension:=float(result.extension)
		var yield_strength:=float(record.yield_strength)
		var yielded:=yield_strength>0.0 and stress>yield_strength
		if yielded and ultimate<1.0:
			var flow:=clampf((stress/yield_strength-1.0)*dt*4.0,0.0,.2)
			record.plastic=(Vector3(record.plastic)+elastic*flow).limit_length(length*.2)
			record.plastic_extension=clampf(float(record.plastic_extension)+extension*flow,-length*.1,length*.1)
		var bend: Vector3=(elastic+Vector3(record.plastic)).limit_length(length*.25)
		var stretch:=clampf(extension+float(record.plastic_extension),-length*.12,length*.12)
		readings[id]={"stress_pa":stress,"strain":extension/length,"deflection":bend.length(),"structural_health":clampf(1.0-maxf(0.0,ultimate-.75)*4.0,0.0,1.0),"yielded":yielded,"structural_failed":false}
		if ultimate>=1.0:
			if env.fracture_branch(record,members,poses):
				record.failed=true
				readings[id].structural_failed=true;readings[id].structural_health=0.0
				readings[id].warning="Structural failure · "+("buckling" if float(result.buckling_ratio)>=1.0 else "strength exceeded")
				_store_shape(record,record.plastic,float(record.plastic_extension))
				continue
			readings[id].warning="Structural limit exceeded; constrained branch cannot separate"
		elif yielded:readings[id].warning="Yield strength exceeded · permanent set"
		if not _store_shape(record,bend,stretch):continue
		data=deformations[id]
		# Apply tip/section motion to the actual connected components, not
		# only the visual mesh. Compose transforms in the body's local frame.
		var bt: Transform3D=env.body_transform(body)
		for member in members:
			if member==id:continue
			var member_pose: Transform3D=env.world_pose(member,poses[member])
			var t:=clampf((inverse*(member_pose.origin-root)).dot(n)/length,0.0,1.0)
			var before:=Transform3D(Basis.IDENTITY,n*(-length*.5+length*t))
			var after:=Deform.frame(size,data,t)
			var delta:=beam_pose*after*before.affine_inverse()*beam_pose.affine_inverse()
			adjustments[member]=bt.affine_inverse()*delta*bt*adjustments.get(member,Transform3D.IDENTITY)

func _store_shape(record: Dictionary,bend: Vector3,extension: float) -> bool:
	if bend.length()<MIN_VISIBLE and absf(extension)<MIN_VISIBLE:return false
	var data: Dictionary={"axis":int(record.axis),"sign":float(record.sign),"tip":P.encode(bend),"extension":extension}
	deformations[record.id]=data
	if readings.has(record.id):readings[record.id].deformation=data
	return true

func piece(part: Dictionary) -> Dictionary:
	if not deformations.has(part.id):return part
	var out:=part.duplicate(false)
	out.deformation=deformations[part.id]
	return out
