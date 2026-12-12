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
const Solid=preload("res://scripts/campus/facilities/circuit_studio/precision_solid_fem.gd")
const SOLID_INTERVAL:=.033333333333
const MAX_SOLVES_PER_STEP:=4
var records: Array=[]
var active_bodies: Dictionary={}
var adjustments: Dictionary={}
var deformations: Dictionary={}
var readings: Dictionary={}
var _solid_cursor:=0
var deferred_solids:=0

## Rebuild load paths after a support breaks without discarding plastic set.
func rebuild(design: Dictionary,bodies: Array,parts: Dictionary,edges: Array) -> void:
	var previous: Dictionary={}
	for record in records:previous[record.id]=record
	var old_readings:=readings.duplicate(true)
	configure(design,bodies,parts,edges)
	for record in records:
		var old: Dictionary=previous.get(record.id,{})
		if old.is_empty():continue
		for key in ["plastic","plastic_extension","solid_plastic","fatigue","fatigue_prev","fatigue_turn","fatigue_direction","fatigue_axis","fatigue_cycles"]:
			if old.has(key):record[key]=old[key]
		if old.failed:record.failed=true
		if old_readings.has(record.id):readings[record.id]=old_readings[record.id]
		previous.erase(record.id)
	for id in previous:
		if previous[id].failed:
			records.append(previous[id])
			if old_readings.has(id):readings[id]=old_readings[id]

static func pair_key(a: String,b: String) -> String:
	return a+"|"+b if a<b else b+"|"+a

func configure(design: Dictionary,bodies: Array,parts: Dictionary,edges: Array) -> void:
	records.clear();active_bodies.clear();adjustments.clear();deformations.clear();readings.clear()
	_solid_cursor=0;deferred_solids=0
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
			# Removing the member separates true downstream loads from all
			# alternate support paths. In a loop, every neighbor still
			# reachable from the anchored root is an independent support.
			var reachable: Dictionary={root:true}
			var queue: Array=[root]
			var cursor_reach:=0
			while cursor_reach<queue.size():
				var current: String=queue[cursor_reach];cursor_reach+=1
				for other in neighbors[current]:
					if other==id or reachable.has(other):continue
					reachable[other]=true;queue.append(other)
			var support_ids: Array=[]
			var support_faces: Array=[]
			var supported: Dictionary={}
			for other in neighbors[id]:
				if not reachable.has(other):continue
				var edge: Dictionary=links[pair_key(id,other)]
				if not edge.has("a_face"):edge=P.face_contact(part,parts[other])
				if edge.is_empty():continue
				var face:=int(edge.a_face if edge.a==id else edge.b_face)
				support_ids.append(other);supported[other]=true
				var local:=P.pose(part).affine_inverse()*P.pose(parts[other])
				var bounds: AABB=local*AABB(-P.dimensions(parts[other])*.5,P.dimensions(parts[other]))
				support_faces.append({"face":face,"low":bounds.position,"high":bounds.end})
			if support_ids.is_empty():continue
			# Only one support with a genuine slender span needs the faster
			# closed-form beam. All other supported solid shapes use 3D FEM.
			var face:=int(support_faces[0].face)
			var axis:=int(face/2)
			var beam:=support_ids.size()==1 and size[axis]>=1.5*maxf(size[(axis+1)%3],size[(axis+2)%3])
			var branch: Array=[id]
			var visited: Dictionary={id:true}
			var at:=0
			while at<branch.size():
				var member: String=branch[at];at+=1
				for other in neighbors[member]:
					if reachable.has(other) or visited.has(other):continue
					visited[other]=true;branch.append(other)
			# A free block already supported directly on the floor needs no
			# cantilever solver merely because a neighbouring foot exists.
			var material:=str(part.material)
			var modulus:=Materials.property_value(material,"Stiffness")
			var tension:=Materials.property_value(material,"Tensile strength")
			if modulus<=0.0 or tension<=0.0:continue
			var yield_strength:=Materials.property_value(material,"Yield strength")
			var compression:=Materials.property_value(material,"Crushing strength",yield_strength if yield_strength>0.0 else tension)
			records.append({"id":id,"parent":support_ids[0],"supports":support_ids,"support_faces":support_faces,"branch":branch,"axis":axis,"sign":-1.0 if face%2==1 else 1.0,"size":size,"modulus":modulus,"tension":tension,"compression":compression,"yield_strength":yield_strength,"poisson":Materials.poisson_ratio(material),"mode":"beam" if beam else "solid","plastic":Vector3.ZERO,"plastic_extension":0.0,"solid_plastic":PackedVector3Array(),"solid_solver":null,"solid_result":{},"solid_elapsed":SOLID_INTERVAL,"failed":false})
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

## Reversal-based Miner damage using an illustrative S-N curve. A steady
## subcritical load does not accumulate artificial fatigue every frame.
static func fatigue_step(record: Dictionary,signed_stress: float,strength: float) -> float:
	var damage:=float(record.get("fatigue",0.0))
	if strength<=0.0:return damage
	if not record.has("fatigue_prev"):
		record.fatigue_prev=signed_stress;record.fatigue_turn=signed_stress;record.fatigue_direction=0.0;record.fatigue_cycles=0.0
		return damage
	var previous:=float(record.fatigue_prev)
	var change:=signed_stress-previous
	if absf(change)<strength*.0001:return damage
	var direction:=signf(change)
	if float(record.fatigue_direction)!=0.0 and direction!=float(record.fatigue_direction):
		var amplitude:=absf(previous-float(record.fatigue_turn))*.5
		if amplitude>strength*.2:
			var life:=maxf(1.0,1000.0*pow(strength*.7/amplitude,5.0))
			damage=minf(1.0,damage+.5/life)
			record.fatigue_cycles=float(record.fatigue_cycles)+.5
		record.fatigue_turn=previous
	record.fatigue_direction=direction;record.fatigue_prev=signed_stress;record.fatigue=damage
	return damage

static func load_signature(loads: Array,gravity: Vector3=Vector3.ZERO) -> Vector3:
	var total:=gravity
	for load in loads:
		total+=Vector3(load.get("force",Vector3.ZERO))
		var arm: Vector3=load.get("arm",load.get("point",Vector3.ZERO))
		total+=arm.cross(Vector3(load.get("force",Vector3.ZERO)))+Vector3(load.get("torque",Vector3.ZERO))
	return total

static func _fatigue_ratio(record: Dictionary,stress: float,signature: Vector3,enabled: bool) -> float:
	if not enabled:return 0.0
	if signature.length_squared()>1e-16 and not record.has("fatigue_axis"):record.fatigue_axis=signature.normalized()
	var signed:=stress*signf(signature.dot(Vector3(record.get("fatigue_axis",Vector3.UP))))
	return fatigue_step(record,signed,float(record.tension))

func advance(env: RefCounted,poses: Dictionary,dt: float) -> void:
	adjustments.clear();deformations.clear()
	if records.is_empty():return
	var gravity:=float(env.blueprint.get("simulation",{}).get("gravity",9.81))
	var grounded: Dictionary={}
	# Reserve a round-robin slice of due solid solves. Traverse the original
	# structural order below so parent transforms still precede descendants.
	var scheduled: Dictionary={}
	deferred_solids=0
	var next_cursor:=_solid_cursor
	for offset in records.size():
		var at:=(_solid_cursor+offset)%records.size()
		var candidate: Dictionary=records[at]
		if candidate.failed or candidate.mode!="solid" or float(candidate.solid_elapsed)+dt<SOLID_INTERVAL:continue
		if scheduled.size()<MAX_SOLVES_PER_STEP:
			scheduled[candidate.id]=true
			next_cursor=(at+1)%records.size()
		else:deferred_solids+=1
	_solid_cursor=next_cursor
	for record in records:
		var id: String=record.id
		if record.failed:
			if record.mode=="solid":_store_solid(record,record.solid_plastic)
			else:_store_shape(record,record.plastic,float(record.plastic_extension))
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
			for source in [env.grab_loads,env.magnetic_loads,env.contact_loads,env.flexible_loads]:
				if not source.has(member):continue
				f+=source[member].force
				torque+=source[member].get("torque",Vector3.ZERO)
			if f.length_squared()<1e-20 and torque.length_squared()<1e-20:continue
			loads.append({"force":inverse*f,"arm":inverse*(member_pose.origin-root),"torque":inverse*torque})
		if record.mode=="solid":
			var gravity_density: Vector3=inverse*(Vector3.DOWN*gravity*float(Materials.info(str(env.parts[id].material)).density)) if grounded[index] and not supported_elsewhere else Vector3.ZERO
			var solid_loads: Array=[]
			for member in members:
				var local_pose: Transform3D=beam_pose.affine_inverse()*env.world_pose(member,poses[member])
				var f:=Vector3.DOWN*(M.mass(env.parts[member])*gravity if member!=id and grounded[index] and not supported_elsewhere else 0.0)
				var torque:=Vector3.ZERO
				for source in [env.grab_loads,env.magnetic_loads,env.contact_loads,env.flexible_loads]:
					if source.has(member):f+=source[member].force;torque+=source[member].get("torque",Vector3.ZERO)
				if f.length_squared()>1e-20 or torque.length_squared()>1e-20:solid_loads.append({"point":local_pose.origin,"force":inverse*f,"torque":inverse*torque})
			_advance_solid(record,env,poses,members,beam_pose,body,gravity_density,solid_loads,dt,scheduled.has(id))
			continue
		var fatigue_enabled:=bool(env.blueprint.get("simulation",{}).get("fracture_physics",false))
		var stiffness_factor:=maxf(.25,1.0-.6*float(record.get("fatigue",0.0))) if fatigue_enabled else 1.0
		var result:=response(size,int(record.axis),float(record.sign),float(record.modulus)*stiffness_factor,loads)
		var stress:=float(result.equivalent)
		var ultimate:=maxf(float(result.tension)/float(record.tension),float(result.compression)/float(record.compression))
		ultimate=maxf(ultimate,float(result.shear)/maxf(1.0,minf(float(record.tension),float(record.compression))*.58))
		ultimate=maxf(ultimate,float(result.buckling_ratio))
		var fatigue:=_fatigue_ratio(record,stress,load_signature(loads),fatigue_enabled)
		ultimate/=maxf(.25,1.0-.75*fatigue)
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
		readings[id]={"stress_pa":stress,"strain":extension/length,"deflection":bend.length(),"structural_health":clampf(1.0-maxf(0.0,ultimate-.75)*4.0,0.0,1.0),"yielded":yielded,"structural_failed":false,"fatigue_damage":fatigue,"fatigue_cycles":float(record.get("fatigue_cycles",0.0))}
		readings[id].structural_health=minf(float(readings[id].structural_health),1.0-fatigue)
		if ultimate>=1.0 or fatigue>=1.0:
			if fatigue_enabled and env.fracture_support(record,poses):
				readings[id].warning="One support fractured; load redistributed"
				continue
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

func _advance_solid(record: Dictionary,env: RefCounted,poses: Dictionary,members: Array,beam_pose: Transform3D,body: Dictionary,gravity_density: Vector3,loads: Array,dt: float,budget: bool) -> bool:
	var solved:=false
	record.solid_elapsed=float(record.solid_elapsed)+dt
	var id: String=record.id
	var size: Vector3=record.size
	var zero_load:=gravity_density.length_squared()<1e-20 and loads.is_empty()
	if zero_load:
		if record.solid_result.is_empty() and record.solid_plastic.is_empty():return false
		var empty:=PackedVector3Array();empty.resize(Solid.NODES)
		record.solid_result={"displacements":empty,"equivalent":0.0,"tension":0.0,"compression":0.0,"shear":0.0,"strain":0.0}
	elif budget and float(record.solid_elapsed)>=SOLID_INTERVAL:
		record.solid_elapsed=0.0
		if record.solid_solver==null:
			var solver:=Solid.new()
			if not solver.configure(size,float(record.poisson),record.support_faces):return false
			record.solid_solver=solver
		var fatigue_enabled:=bool(env.blueprint.get("simulation",{}).get("fracture_physics",false))
		var stiffness_factor:=maxf(.25,1.0-.6*float(record.get("fatigue",0.0))) if fatigue_enabled else 1.0
		record.solid_result=record.solid_solver.solve(float(record.modulus)*stiffness_factor,gravity_density,loads)
		solved=true
	var result: Dictionary=record.solid_result
	if result.is_empty():return solved
	var stress:=float(result.equivalent)
	var ultimate:=maxf(float(result.tension)/float(record.tension),float(result.compression)/float(record.compression))
	ultimate=maxf(ultimate,float(result.shear)/maxf(1.0,minf(float(record.tension),float(record.compression))*.58))
	var fatigue_enabled:=bool(env.blueprint.get("simulation",{}).get("fracture_physics",false))
	var fatigue:=_fatigue_ratio(record,stress,load_signature(loads,gravity_density*size.x*size.y*size.z),fatigue_enabled) if solved or zero_load else float(record.get("fatigue",0.0))
	ultimate/=maxf(.25,1.0-.75*fatigue)
	var yield_strength:=float(record.yield_strength)
	var yielded:=yield_strength>0.0 and stress>yield_strength
	var plastic: PackedVector3Array=record.solid_plastic
	if plastic.size()!=Solid.NODES:plastic.resize(Solid.NODES)
	var offsets:=PackedVector3Array()
	var limit:=maxf(.00001,minf(size.x,minf(size.y,size.z))*.2)
	var deflection:=0.0
	for i in Solid.NODES:
		var elastic: Vector3=result.displacements[i]
		if yielded and ultimate<1.0:
			plastic[i]=(plastic[i]+elastic*clampf((stress/yield_strength-1.0)*dt*4.0,0.0,.2)).limit_length(limit)
		var displacement: Vector3=(elastic+plastic[i]).limit_length(limit)
		offsets.append(displacement);deflection=maxf(deflection,displacement.length())
	record.solid_plastic=plastic
	readings[id]={"stress_pa":stress,"strain":float(result.strain),"deflection":deflection,"structural_health":clampf(1.0-maxf(0.0,ultimate-.75)*4.0,0.0,1.0),"yielded":yielded,"structural_failed":false,"structural_model":"solid","fatigue_damage":fatigue,"fatigue_cycles":float(record.get("fatigue_cycles",0.0))}
	readings[id].structural_health=minf(float(readings[id].structural_health),1.0-fatigue)
	if ultimate>=1.0 or fatigue>=1.0:
		if fatigue_enabled and env.fracture_support(record,poses):
			readings[id].warning="One support fractured; load redistributed"
			return solved
		if env.fracture_branch(record,members,poses):
			record.failed=true
			readings[id].structural_failed=true;readings[id].structural_health=0.0
			readings[id].warning="Structural failure · solid strength exceeded"
			_store_solid(record,plastic)
			return solved
		readings[id].warning="Structural limit exceeded; constrained branch cannot separate"
	elif yielded:readings[id].warning="Yield strength exceeded · permanent set"
	if not _store_solid(record,offsets):return solved
	var data: Dictionary=deformations[id]
	var bt: Transform3D=env.body_transform(body)
	for member in members:
		if member==id:continue
		var local: Vector3=beam_pose.affine_inverse()*env.world_pose(member,poses[member]).origin
		var shift:=beam_pose.basis*Deform.solid_offset(size,data,local)
		adjustments[member]=Transform3D(Basis.IDENTITY,bt.basis.inverse()*shift)*adjustments.get(member,Transform3D.IDENTITY)
	return solved

func _store_solid(record: Dictionary,offsets: PackedVector3Array) -> bool:
	if offsets.size()!=Solid.NODES:return false
	var visible:=false
	for offset in offsets:
		if offset.length()>=MIN_VISIBLE:visible=true;break
	if not visible:return false
	var values: Array=[]
	# Compact JSON arrays; quantize only the public geometry, never stress.
	for offset in offsets:values.append(P.encode(offset.snapped(Vector3.ONE*.0000001)))
	var data: Dictionary={"mode":"solid","nodes":values}
	deformations[record.id]=data
	if readings.has(record.id):readings[record.id].deformation=data
	return true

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
