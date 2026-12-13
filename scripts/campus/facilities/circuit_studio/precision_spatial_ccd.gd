extends RefCounted
## Spatial continuous contact: analytic linear sweeps and conservative
## angular interval subdivision. Shapes are local to the body's COM.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Sweep=preload("res://scripts/campus/facilities/circuit_studio/precision_transform.gd")
const SKIN:=.000002
const MAX_INTERVALS:=128
const MAX_PAIRS:=1024

static func transformed(shape: Dictionary,pose: Transform3D) -> Dictionary:
	var out:=shape.duplicate(false)
	out.center=pose*Vector3(shape.center)
	out.basis=pose.basis*Basis(shape.basis)
	return out

static func angle(a: Transform3D,b: Transform3D) -> float:
	return a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())

static func pose_at(a: Transform3D,b: Transform3D,t: float) -> Transform3D:
	var q:=a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(),t)
	return Transform3D(Basis(q),a.origin.lerp(b.origin,t))

static func radius(shape: Dictionary) -> float:
	return Vector3(shape.center).length()+Vector3(shape.half).length()

static func sweep_bounds(shape: Dictionary,a: Transform3D,b: Transform3D) -> AABB:
	var bounds:=P.shape_aabb(transformed(shape,a)).merge(P.shape_aabb(transformed(shape,b)))
	var bulge:=radius(shape)*(1.0-cos(minf(PI,angle(a,b))*.5))
	return bounds.grow(bulge+SKIN)

# The maximum separating distance is a valid lower bound on the true
# distance. Its axis is also a useful contact normal near the first hit.
static func separation(a: Dictionary,b: Dictionary) -> Dictionary:
	var gap:=-INF
	var normal:=Vector3.UP
	for axis in P.shape_axes(a,b):
		var av:=P.shape_interval(a,axis);var bv:=P.shape_interval(b,axis)
		var first:=av.x-bv.y;var second:=bv.x-av.y
		var distance:=maxf(first,second)
		if distance>gap:
			gap=distance;normal=axis if first>second else -axis
	return {"gap":gap,"normal":normal}

static func contact_at(a: Dictionary,b: Dictionary,normal: Vector3,fraction: float) -> Dictionary:
	return {"fraction":fraction,"normal":normal,"point":(P.shape_point(a,-normal)+P.shape_point(b,normal))*.5}

static func sweep(a: Dictionary,b: Dictionary,aa: Transform3D,ab: Transform3D,ba: Transform3D,bb: Transform3D) -> Dictionary:
	if not sweep_bounds(a,aa,ab).intersects(sweep_bounds(b,ba,bb)):return {}
	var start_a:=transformed(a,aa);var start_b:=transformed(b,ba)
	var initial:=separation(start_a,start_b)
	# Initial contact belongs to the resting/discrete manifold. Sweeps handle
	# newly approaching shapes, not repeatedly stopping sliding supports.
	if float(initial.gap)<=SKIN:return {}
	var angular_a:=angle(aa,ab);var angular_b:=angle(ba,bb)
	var delta: Vector3=(ab.origin-aa.origin)-(bb.origin-ba.origin)
	if angular_a<1e-7 and angular_b<1e-7:
		var hit:=Sweep._shape_entry(start_a,start_b,delta,SKIN)
		if hit.is_empty():return {}
		var t:=float(hit.fraction)
		return contact_at(transformed(a,pose_at(aa,ab,t)),transformed(b,pose_at(ba,bb,t)),hit.normal,t)
	var ra:=radius(a);var rb:=radius(b)
	var relative_speed:=delta.length()
	var pending: Array=[Vector2(0.0,1.0)]
	var visited:=0
	while not pending.is_empty():
		var interval: Vector2=pending.pop_back()
		var width:=interval.y-interval.x
		var middle: float=(interval.x+interval.y)*.5
		var sa:=transformed(a,pose_at(aa,ab,middle));var sb:=transformed(b,pose_at(ba,bb,middle))
		var sep:=separation(sa,sb)
		# Relative translational and angular displacement from the midpoint.
		var margin:=relative_speed*width*.5+2.0*ra*sin(angular_a*width*.25)+2.0*rb*sin(angular_b*width*.25)
		if float(sep.gap)>margin+SKIN:continue
		visited+=1
		if margin<SKIN or width<1e-6 or visited>=MAX_INTERVALS:
			var left_a:=transformed(a,pose_at(aa,ab,interval.x))
			var left_b:=transformed(b,pose_at(ba,bb,interval.x))
			var left:=separation(left_a,left_b)
			return contact_at(left_a,left_b,left.normal,interval.x)
		pending.append(Vector2(middle,interval.y));pending.append(Vector2(interval.x,middle))
	return {}
