extends RefCounted
## Bounded Lagrangian free-surface liquid parcels. The network owns pending
## fluid until it is emitted. Each parcel owns a finite volume; captures
## return that volume to a real collector. No decorative mass is created.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const S=preload("res://scripts/campus/facilities/circuit_studio/precision_strand_solver.gd")
const MAX_PARTICLES:=256
const PARCEL_VOLUME:=.0000005
const CELL:=.04
const MAX_SHAPES_PER_QUERY:=24
const MAX_PAIR_WORK:=4096
var particles: Array=[]
var limited:=false
var _clock:=0.0
var _cursor:=0
var pending_age: Dictionary={}
var discharged: Dictionary={}
var total_recovered:=0.0
var spilled: Dictionary={1:0.0,2:0.0}

func clear() -> void:
	particles.clear();limited=false;_clock=0.0;_cursor=0;total_recovered=0.0;spilled={1:0.0,2:0.0};pending_age.clear();discharged.clear()

static func radius(volume: float) -> float:
	return maxf(.0015,pow(3.0*volume/(4.0*PI),1.0/3.0))

static func cell(point: Vector3) -> Vector3i:
	return Vector3i(floori(point.x/CELL),floori(point.y/CELL),floori(point.z/CELL))

func volume(medium: int) -> float:
	var total:=float(spilled.get(medium,0.0))
	for row in particles:
		if int(row.medium)==medium:total+=float(row.volume)
	return total

func _emit(fluid: RefCounted,env: RefCounted,poses: Dictionary,dt: float) -> void:
	var count: int=fluid.open_liquid_ids.size()
	if count==0:return
	var emitted:=0
	for i in count:
		var id: String=fluid.open_liquid_ids[(_cursor+i)%count]
		var n: Dictionary=fluid.nodes[id]
		if n.part.type!="liquid_outlet":continue
		if float(n.quantity)<=1e-15:pending_age[id]=0.0;continue
		pending_age[id]=float(pending_age.get(id,0.0))+dt
		if float(n.quantity)<PARCEL_VOLUME and float(pending_age[id])<.12:continue
		if particles.size()>=MAX_PARTICLES:limited=true;break
		var pose: Transform3D=env.world_pose(id,poses[id])
		var axis:=pose.basis.y.normalized()
		var available:=float(n.quantity)
		var amount:=minf(PARCEL_VOLUME,available)
		var point:=pose.origin+axis*(float(n.part.parameters.length)*.5+radius(amount)*1.1)
		var speed:=float(n.jet_speed)
		var v: Vector3=env._link_velocity(id,point,poses)+axis*speed
		particles.append({"p":point,"v":v,"volume":amount,"medium":int(n.medium),"source":id,"age":0.0})
		n.quantity-=amount;pending_age[id]=0.0
		discharged[id]=float(discharged.get(id,0.0))+amount
		var density:=1000.0 if int(n.medium)==1 else 860.0
		env._apply_link_force(id,point,-axis*speed*amount*density/maxf(dt,1e-6),poses,dt)
		emitted+=1
		if emitted>=8:break
	_cursor=(_cursor+maxi(1,emitted))%count

func _index_shapes(env: RefCounted,poses: Dictionary) -> Dictionary:
	var grid: Dictionary={}
	var broad: Array=[]
	var shape_index:=0
	for id in env.parts:
		var part: Dictionary=env.parts[id]
		var transform: Transform3D=env.world_pose(id,poses[id])
		for shape in P.collision_shapes(part,transform,true,false):
			var bounds:=P.shape_aabb(shape).grow(.012)
			var low:=cell(bounds.position);var high:=cell(bounds.end)
			var span:=high-low+Vector3i.ONE
			var row: Dictionary={"id":id,"shape":shape,"bounds":bounds,"index":shape_index}
			shape_index+=1
			if span.x*span.y*span.z>32:
				broad.append(row);continue
			for x in range(low.x,high.x+1):
				for y in range(low.y,high.y+1):
					for z in range(low.z,high.z+1):
						var key:=Vector3i(x,y,z)
						if not grid.has(key):grid[key]=[]
						grid[key].append(row)
	return {"grid":grid,"broad":broad}

func _collide(row: Dictionary,old: Vector3,env: RefCounted,poses: Dictionary,fluid: RefCounted,index: Dictionary,dt: float) -> bool:
	var point: Vector3=row.p
	var r:=radius(float(row.volume))
	var bounds:=AABB(old,Vector3.ZERO).expand(point).grow(r)
	var low:=cell(bounds.position);var high:=cell(bounds.end)
	var candidates: Array=[]
	var seen: Dictionary={}
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):
			for z in range(low.z,high.z+1):
				for candidate in index.grid.get(Vector3i(x,y,z),[]):
					var key: int=candidate.index
					if not seen.has(key):seen[key]=true;candidates.append(candidate)
	for candidate in index.broad:
		if candidate.bounds.intersects(bounds):candidates.append(candidate)
	var work:=0
	for candidate in candidates:
		if not candidate.bounds.intersects(bounds):continue
		var id: String=candidate.id
		if id==row.source and float(row.age)<.06:continue
		work+=1
		if work>MAX_SHAPES_PER_QUERY:
			limited=true;row.p=old;row.v=Vector3.ZERO;return false
		var shape: Dictionary=candidate.shape
		var crossing:=S._crossing(old,point,shape,r)
		var displacement:=S._push(point,shape,r)
		if displacement.length_squared()<=1e-18 and crossing<0.0:continue
		if fluid.nodes.has(id):
			var n: Dictionary=fluid.nodes[id]
			if n.part.type=="liquid_collector" and int(n.medium)==int(row.medium):
				var pose: Transform3D=env.world_pose(id,poses[id])
				var local:=pose.affine_inverse()*old
				var normal:=pose.basis.y.normalized()
				var incoming: Vector3=Vector3(row.v)-env._link_velocity(id,old,poses)
				var finish:=pose.affine_inverse()*point
				var mouth:=float(n.part.parameters.length)*.5+r
				var relative_travel:=local.y-finish.y
				var fraction:=clampf((local.y-mouth)/maxf(1e-9,relative_travel),0.0,1.0)
				var entry:=local.lerp(finish,fraction)
				var mouth_radius:=float(n.part.parameters.radius)*.86
				if local.y>=mouth-1e-6 and finish.y<=mouth+1e-6 and incoming.dot(normal)<0.0 and Vector2(entry.x,entry.z).length()<=maxf(0.0,mouth_radius-r):
					var accepted:=minf(float(row.volume),maxf(0.0,float(n.volume)-float(n.quantity)))
					if accepted>0.0:
						var density:=1000.0 if int(row.medium)==1 else 860.0
						env._apply_link_force(id,pose*entry,incoming*accepted*density/maxf(dt,1e-6),poses,dt)
						n.quantity+=accepted;row.volume-=accepted;total_recovered+=accepted
						if float(row.volume)<1e-15:return true
		# Resolve a swept hit, then project the residual penetration.
		if crossing>=0.0:
			point=old.lerp(point,maxf(0.0,crossing-.0001))
			displacement=S._push(point,shape,r)
		if displacement.length_squared()<1e-18:
			var direction: Vector3=old-Vector3(shape.center)
			displacement=direction.normalized()*r if direction.length_squared()>1e-18 else Vector3.UP*r
		var normal:=displacement.normalized()
		point+=displacement
		var prior: Vector3=row.v
		var surface_velocity: Vector3=env._link_velocity(id,point,poses)
		var relative:=prior-surface_velocity
		var inward:=relative.dot(normal)
		if inward<0.0:
			row.v=surface_velocity+(relative-normal*inward)*.72-normal*inward*.12
			var density:=1000.0 if int(row.medium)==1 else 860.0
			env._apply_link_force(id,point,(prior-Vector3(row.v))*density*float(row.volume)/maxf(dt,1e-6),poses,dt)
	row.p=point
	return false

func _neighbors(dt: float) -> void:
	var grid: Dictionary={}
	for i in particles.size():
		var key:=cell(particles[i].p)
		if not grid.has(key):grid[key]=[]
		grid[key].append(i)
	var work:=0
	for i in particles.size():
		var a: Dictionary=particles[i]
		var p: Vector3=a.p
		var key:=cell(p)
		for x in [-1,0,1]:
			for y in [-1,0,1]:
				for z in [-1,0,1]:
					for j in grid.get(key+Vector3i(x,y,z),[]):
						if j<=i:continue
						work+=1
						if work>MAX_PAIR_WORK:limited=true;return
						var b: Dictionary=particles[j]
						var offset:=Vector3(b.p)-Vector3(a.p)
						var distance:=offset.length()
						var desired:=radius(float(a.volume))+radius(float(b.volume))
						if distance>=desired*1.6:continue
						var normal:=offset/distance if distance>1e-8 else Vector3.RIGHT
						var total:=float(a.volume)+float(b.volume)
						var weight_a:=float(b.volume)/total;var weight_b:=float(a.volume)/total
						if distance<desired:
							var correction:=normal*(desired-distance)*.5
							a.p=Vector3(a.p)-correction*weight_a;b.p=Vector3(b.p)+correction*weight_b
						var delta_v:=Vector3(b.v)-Vector3(a.v)
						var viscosity:=.65 if int(a.medium)==2 or int(b.medium)==2 else .18
						var impulse:=delta_v*minf(.5,viscosity*dt*60.0)*(1.0-distance/(desired*1.6))
						a.v=Vector3(a.v)+impulse*weight_a;b.v=Vector3(b.v)-impulse*weight_b

func advance(fluid: RefCounted,env: RefCounted,poses: Dictionary,delta: float) -> void:
	_clock+=maxf(0.0,delta)
	if _clock<1.0/120.0:return
	var dt:=minf(_clock,.025);_clock-=dt;limited=false
	_emit(fluid,env,poses,dt)
	if particles.is_empty():return
	var index:=_index_shapes(env,poses)
	var gravity:=float(env.blueprint.get("simulation",{}).get("gravity",9.81))
	var survivors: Array=[]
	for row in particles:
		var old: Vector3=row.p
		row.age+=dt
		row.v=(Vector3(row.v)+Vector3.DOWN*gravity*dt).limit_length(12.0)
		row.p=old+Vector3(row.v)*dt
		if _collide(row,old,env,poses,fluid,index,dt):continue
		var point: Vector3=row.p
		var r:=radius(float(row.volume))
		if point.y<env.floor_height+r:
			point.y=env.floor_height+r
			var v: Vector3=row.v
			row.v=Vector3(v.x*.85,maxf(0.0,-v.y*.08),v.z*.85)
			row.p=point
		# A parcel that has left the local simulation is counted as a spill,
		# rather than returned to a reservoir or silently re-created.
		if point.length()>100.0 or float(row.age)>30.0:
			spilled[int(row.medium)]=float(spilled.get(int(row.medium),0.0))+float(row.volume)
		else:survivors.append(row)
	particles=survivors
	_neighbors(dt)
	fluid._refresh()
	for id in discharged:
		if fluid.readings.has(id):fluid.readings[id].open_liquid_volume=discharged[id]

func snapshot() -> Dictionary:
	var result: Dictionary={}
	for row in particles:
		var id:=str(row.medium)
		if not result.has(id):result[id]=PackedFloat32Array()
		var p: Vector3=row.p
		result[id].append_array(PackedFloat32Array([p.x,p.y,p.z,radius(float(row.volume))]))
	return result
