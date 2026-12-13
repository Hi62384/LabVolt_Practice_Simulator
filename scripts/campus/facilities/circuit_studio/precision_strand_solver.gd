extends RefCounted
## Bounded XPBD strands with real endpoint reactions. Only tension is solved:
## slack sections can sag, bend and slide around collision envelopes.
const MAX_NODES:=384
const MAX_SEGMENTS:=20
const ITERATIONS:=5
const MAX_OBSTACLE_CANDIDATES:=24
const MAX_SEGMENT_PAIRS:=1536
const MIN_SEGMENT:=.00025
var strands: Dictionary={}
var node_count:=0
var limited:=false
var capacity_limited:=false
var readings: Dictionary={}
var reactions: Array=[]

func clear() -> void:
	strands.clear();node_count=0;readings.clear();reactions.clear();limited=false;capacity_limited=false

func add(id: String,route: Array,rest: float,radius: float,linear_density: float,stiffness: float,max_force: float,break_force: float) -> bool:
	if strands.has(id) or route.size()<2 or rest<=0.0:return false
	var count:=clampi(ceili(rest/maxf(.012,radius*8.0)),6,MAX_SEGMENTS)
	if node_count+count+1>MAX_NODES:
		capacity_limited=true
		return false
	var total:=0.0
	var lengths: Array[float]=[0.0]
	for i in range(1,route.size()):
		total+=Vector3(route[i]).distance_to(Vector3(route[i-1]))
		lengths.append(total)
	var p: Array[Vector3]=[]
	var index:=1
	for i in count+1:
		var t:=total*float(i)/float(count)
		while index<lengths.size()-1 and lengths[index]<t:index+=1
		var f:=clampf((t-lengths[index-1])/maxf(1e-12,lengths[index]-lengths[index-1]),0.0,1.0)
		p.append(Vector3(route[index-1]).lerp(Vector3(route[index]),f))
	var mass:=maxf(1e-6,linear_density*rest/float(count-1))
	var lambdas: Array[float]=[]
	lambdas.resize(count);lambdas.fill(0.0)
	strands[id]={"p":p,"old":p.duplicate(),"lambda":lambdas,"segments":count,"rest":rest/float(count),"radius":maxf(.0001,radius),"inverse":1.0/mass,"mass":mass,"stiffness":maxf(.01,stiffness)*count,"max_force":max_force,"break_force":break_force,"broken":false,"candidate":[], "quiet":0.0}
	node_count+=count+1
	return true

static func bounds(p: Array,radius: float) -> AABB:
	var result:=AABB(p[0],Vector3.ZERO)
	for point in p:result=result.expand(point)
	return result.grow(radius)

static func _weight(row: Dictionary,index: int) -> float:
	return 0.0 if index==0 or index==int(row.segments) else float(row.inverse)

# Project a point out of a conservative finite collision envelope. Use the
# circular cross-section for cylinders and ellipsoids' radial approximation.
static func _push(point: Vector3,shape: Dictionary,radius: float) -> Vector3:
	var basis: Basis=shape.basis
	var local:=basis.transposed()*(point-Vector3(shape.center))
	var h: Vector3=Vector3(shape.half)+Vector3.ONE*radius
	if shape.get("sphere",false):
		var scaled:=local/h
		var distance:=scaled.length()
		if distance>=1.0:return Vector3.ZERO
		var target:=h*scaled/distance if distance>1e-9 else Vector3(h.x,0,0)
		return basis*(target-local)
	if shape.get("round",false):
		var radial:=Vector2(local.x,local.z)
		var r:=radial.length()
		var side:=maxf(h.x,h.z)-r
		var cap:=h.y-absf(local.y)
		if side<=0.0 or cap<=0.0:return Vector3.ZERO
		if cap<side:return basis*Vector3(0,cap*(1.0 if local.y>=0.0 else -1.0),0)
		var direction:=radial/r if r>1e-9 else Vector2.RIGHT
		return basis*Vector3(direction.x*side,0,direction.y*side)
	var depth:=h-local.abs()
	if minf(depth.x,minf(depth.y,depth.z))<=0.0:return Vector3.ZERO
	var axis:=0
	if depth.y<depth.x:axis=1
	if depth.z<depth[axis]:axis=2
	var delta:=Vector3.ZERO
	delta[axis]=depth[axis]*(1.0 if local[axis]>=0.0 else -1.0)
	return basis*delta

# The expanded OBB gives a cheap segment interval. Evaluating its midpoint
# prevents long segments from simply bridging thin plates between particles.
static func _crossing(a: Vector3,b: Vector3,shape: Dictionary,radius: float) -> float:
	var basis: Basis=shape.basis
	var origin:=basis.transposed()*(a-Vector3(shape.center))
	var direction:=basis.transposed()*(b-a)
	var half: Vector3=Vector3(shape.half)+Vector3.ONE*radius
	var low:=0.0;var high:=1.0
	for axis in 3:
		if absf(direction[axis])<1e-10:
			if absf(origin[axis])>=half[axis]:return -1.0
			continue
		var first:=(-half[axis]-origin[axis])/direction[axis]
		var second:=(half[axis]-origin[axis])/direction[axis]
		low=maxf(low,minf(first,second));high=minf(high,maxf(first,second))
		if low>=high:return -1.0
	return (low+high)*.5

func _stretch(row: Dictionary,dt: float) -> void:
	var p: Array=row.p
	var lambda: Array=row.lambda
	var alpha:=1.0/(float(row.stiffness)*dt*dt)
	for index in int(row.segments):
		var a: Vector3=p[index];var b: Vector3=p[index+1]
		var delta:=b-a
		var length:=delta.length()
		if length<1e-9:continue
		var wa:=_weight(row,index);var wb:=_weight(row,index+1)
		var current:=float(lambda[index])
		var change:=maxf(-current,(length-float(row.rest)-alpha*current)/(wa+wb+alpha))
		if absf(change)<1e-15:continue
		var correction:=delta*(change/length)
		p[index]+=correction*wa;p[index+1]-=correction*wb
		lambda[index]=current+change

func _obstacle_contacts(row: Dictionary,endpoints: Dictionary,floor: float,dt: float) -> void:
	var p: Array=row.p
	var radius:=float(row.radius)
	var count:=int(row.segments)
	for i in range(1,count):
		var point: Vector3=p[i]
		if point.y<floor+radius:point.y=floor+radius
		p[i]=point
	# Contact impulse is shared with the actual part (not with render nodes).
	for item in row.candidate:
		for index in count:
			if (index==0 and item.body==endpoints.body_a) or (index==count-1 and item.body==endpoints.body_b):continue
			var a: Vector3=p[index];var b: Vector3=p[index+1]
			var box:=AABB(a,Vector3.ZERO).expand(b).grow(radius)
			if not box.intersects(item.bounds):continue
			var t:=_crossing(a,b,item.shape,radius)
			if t<0.0:continue
			var point:=a.lerp(b,t)
			var delta:=_push(point,item.shape,radius)
			if delta.length_squared()<1e-16:continue
			var wa:=_weight(row,index);var wb:=_weight(row,index+1)
			var denom:=wa*(1.0-t)*(1.0-t)+wb*t*t
			if denom<=1e-16:continue
			var correction:=delta/denom
			p[index]+=correction*(wa*(1.0-t))
			p[index+1]+=correction*(wb*t)
			if not item.fixed:
				reactions.append({"id":item.id,"point":point,"impulse":(-correction/dt).limit_length(float(row.max_force)*dt)})

# Sweep the segment boxes and resolve non-adjacent capsule contacts. The
# contact budget bounds dense entanglements; no all-pairs on sparse strands.
func _self_contacts(active: Array) -> void:
	var segments: Array=[]
	for id in active:
		var row: Dictionary=strands[id]
		var p: Array=row.p
		for i in int(row.segments):
			var box:=AABB(p[i],Vector3.ZERO).expand(p[i+1]).grow(float(row.radius))
			segments.append({"id":id,"index":i,"box":box})
	segments.sort_custom(func(a,b):return a.box.position.x<b.box.position.x)
	var checks:=0
	for i in segments.size():
		var first: Dictionary=segments[i]
		for j in range(i+1,segments.size()):
			var second: Dictionary=segments[j]
			if second.box.position.x>=first.box.end.x:break
			if first.id==second.id and absi(int(first.index)-int(second.index))<=2:continue
			if not first.box.intersects(second.box):continue
			checks+=1
			if checks>MAX_SEGMENT_PAIRS:limited=true;return
			var ra: Dictionary=strands[first.id];var rb: Dictionary=strands[second.id]
			var a: Array=ra.p;var b: Array=rb.p
			var ai:=int(first.index);var bi:=int(second.index)
			var da: Vector3=a[ai+1]-a[ai];var db: Vector3=b[bi+1]-b[bi]
			if da.length_squared()<1e-16 or db.length_squared()<1e-16:continue
			var closest:=Geometry3D.get_closest_points_between_segments(a[ai],a[ai+1],b[bi],b[bi+1])
			var separation: Vector3=closest[0]-closest[1]
			var distance:=separation.length()
			var depth:=float(ra.radius)+float(rb.radius)-distance
			if depth<=0.0:continue
			var normal:=separation/distance if distance>1e-8 else da.cross(db).normalized()
			if normal.length_squared()<.1:
				normal=da.normalized().cross(Vector3.UP if absf(da.normalized().y)<.9 else Vector3.RIGHT).normalized()
			var ta:=clampf((closest[0]-Vector3(a[ai])).dot(da)/da.length_squared(),0.0,1.0)
			var tb:=clampf((closest[1]-Vector3(b[bi])).dot(db)/db.length_squared(),0.0,1.0)
			var w0:=_weight(ra,ai);var w1:=_weight(ra,ai+1)
			var w2:=_weight(rb,bi);var w3:=_weight(rb,bi+1)
			var denom:=w0*pow(1.0-ta,2)+w1*ta*ta+w2*pow(1.0-tb,2)+w3*tb*tb
			if denom<=1e-12:continue
			var correction:=normal*(depth/denom)
			a[ai]+=correction*w0*(1.0-ta);a[ai+1]+=correction*w1*ta
			b[bi]-=correction*w2*(1.0-tb);b[bi+1]-=correction*w3*tb

func step(endpoints: Dictionary,obstacles: Array,gravity: float,floor: float,dt: float) -> void:
	readings.clear();reactions.clear();limited=capacity_limited
	if dt<=0.0:return
	var active: Array=[]
	for id in strands:
		var row: Dictionary=strands[id]
		if not endpoints.has(id) or row.broken:continue
		var ep: Dictionary=endpoints[id]
		if ep.get("disabled",false):continue
		var p: Array=row.p;var old: Array=row.old
		var count:=int(row.segments)
		p[0]=ep.a;p[count]=ep.b
		old[0]=ep.a;old[count]=ep.b
		row.lambda.fill(0.0)
		for index in range(1,count):
			var current: Vector3=p[index]
			var motion: Vector3=(current-Vector3(old[index])).limit_length(dt*40.0)*exp(-3.0*dt)
			p[index]=current+motion+Vector3.DOWN*(gravity*dt*dt)
			old[index]=current
		var broad:=bounds(p,float(row.radius)+dt*40.0)
		var candidates: Array=[]
		for item in obstacles:
			if item.bounds.position.x>broad.end.x:break
			if not broad.intersects(item.bounds):continue
			candidates.append(item)
		if candidates.size()>MAX_OBSTACLE_CANDIDATES:
			candidates.sort_custom(func(a,b):return broad.get_center().distance_squared_to(a.bounds.get_center())<broad.get_center().distance_squared_to(b.bounds.get_center()))
			candidates.resize(MAX_OBSTACLE_CANDIDATES);limited=true
		row.candidate=candidates
		active.append(id)
	for iteration in ITERATIONS:
		for id in active:
			var row: Dictionary=strands[id]
			_stretch(row,dt)
			_obstacle_contacts(row,endpoints[id],floor,dt)
		if iteration>=ITERATIONS-2:_self_contacts(active)
	for id in active:
		var row: Dictionary=strands[id]
		var p: Array=row.p
		var count:=int(row.segments)
		var max_tension:=0.0
		for value in row.lambda:max_tension=maxf(max_tension,float(value)/(dt*dt))
		var length:=0.0
		for i in count:length+=Vector3(p[i]).distance_to(p[i+1])
		if max_tension>float(row.break_force):row.broken=true
		var a: Vector3=(Vector3(p[1])-Vector3(p[0])).normalized()
		var b: Vector3=(Vector3(p[count-1])-Vector3(p[count])).normalized()
		var ta:=minf(float(row.max_force),float(row.lambda[0])/(dt*dt))
		var tb:=minf(float(row.max_force),float(row.lambda[count-1])/(dt*dt))
		if row.broken:ta=0.0;tb=0.0
		readings[id]={"points":p.duplicate(),"length":length,"force":maxf(ta,tb),"a_force":a*ta,"b_force":b*tb,"broken":bool(row.broken)}
