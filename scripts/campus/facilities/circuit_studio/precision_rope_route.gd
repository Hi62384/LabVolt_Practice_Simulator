extends RefCounted
## Taut rope geometry, retained wrap branches and groove release/recapture.
const MAX_GUIDES=6
static func _v(raw: Array) -> Vector3:
	return Vector3(float(raw[0]),float(raw[1]),float(raw[2]))

static func guide(part: Dictionary) -> Dictionary:
	var outer:=float(part.parameters.radius)
	var width:=float(part.parameters.length)
	var rope_radius:=minf(.002,minf(outer*.07,width*.12))
	return {"id":part.id,"center":_v(part.position),"axis":Basis.from_euler(_v(part.rotation)*PI/180.0).y,"radius":outer*.84+rope_radius,"width":width,"rope_radius":rope_radius}

static func _candidate(points: Array,rs: Array,axis: Vector3,signs: Array) -> Dictionary:
	var segments: Array=[]
	var length:=0.0
	for i in range(points.size()-1):
		var a: Vector3=points[i];var b: Vector3=points[i+1]
		var delta:=b-a;var planar:=delta-axis*delta.dot(axis)
		var distance:=planar.length()
		var ra:=float(rs[i]);var rb:=float(rs[i+1])
		if distance<=ra+rb+1e-7:return {}
		var sine: float=(ra*float(signs[i])-rb*float(signs[i+1]))/distance
		if absf(sine)>=1.0:return {}
		var u:=planar/distance
		var tangent:=u*sqrt(maxf(0.0,1.0-sine*sine))+axis.cross(u)*sine
		var from:=a-axis.cross(tangent)*(ra*float(signs[i]))
		var to:=b-axis.cross(tangent)*(rb*float(signs[i+1]))
		var direction: Vector3=(to-from).normalized()
		segments.append({"from":from,"to":to,"direction":direction})
		length+=from.distance_to(to)
	var wraps: Array=[]
	for i in range(1,points.size()-1):
		var center: Vector3=points[i]
		var entry: Vector3=segments[i-1].to-center
		var exit: Vector3=segments[i].from-center
		var signed_angle:=atan2(axis.dot(entry.cross(exit)),entry.dot(exit))
		var turn:=fposmod(float(signs[i])*signed_angle,TAU)
		if turn>TAU-1e-7:turn=0.0
		length+=turn*float(rs[i])
		wraps.append(turn)
	return {"segments":segments,"wraps":wraps,"length":length,"signs":signs.slice(1,signs.size()-1)}

static func solve(a: Vector3,b: Vector3,guides: Array,fixed_signs: Array=[]) -> Dictionary:
	if guides.is_empty():
		var delta:=b-a
		if delta.length_squared()<1e-14:return {"length":0.0,"points":[a,b],"forces":[Vector3.ZERO,Vector3.ZERO],"signs":[]}
		var direction:=delta.normalized()
		return {"length":delta.length(),"points":[a,b],"forces":[direction,-direction],"signs":[]}
	if guides.size()>MAX_GUIDES:return {}
	var axis: Vector3=Vector3(guides[0].axis).normalized()
	var origin: Vector3=guides[0].center
	var coplanar:=true
	var points: Array=[a];var radii: Array=[0.0]
	for g in guides:
		if axis.dot(Vector3(g.axis))<.999999 or absf((Vector3(g.center)-origin).dot(axis))>1e-6:coplanar=false
		points.append(g.center);radii.append(g.radius)
	points.append(b);radii.append(0.0)
	var best: Dictionary={}
	if fixed_signs.size()==guides.size():
		var signs: Array=[0];signs.append_array(fixed_signs);signs.append(0)
		best=_candidate(points,radii,axis,signs) if coplanar else _spatial_candidate(a,b,guides,fixed_signs)
	else:
		for mask in (1<<guides.size()):
			var signs: Array=[0]
			for index in guides.size():signs.append(1 if mask&(1<<index) else -1)
			signs.append(0)
			var candidate:=_candidate(points,radii,axis,signs) if coplanar else _spatial_candidate(a,b,guides,signs.slice(1,signs.size()-1))
			if not candidate.is_empty() and (best.is_empty() or float(candidate.length)<float(best.length)):best=candidate
	if best.is_empty():return {}
	var segments: Array=best.segments
	var route: Array[Vector3]=[a]
	var forces: Array[Vector3]=[segments[0].direction]
	for i in guides.size():
		var center: Vector3=guides[i].center
		var entry: Vector3=segments[i].to
		var radial:=entry-center
		route.append(entry)
		var turn:=float(best.wraps[i])*float(best.signs[i])
		var count:=maxi(1,ceili(absf(turn)*32.0/PI))
		for j in range(1,count+1):route.append(center+radial.rotated(Vector3(guides[i].axis).normalized(),turn*float(j)/count))
		forces.append(Vector3(segments[i+1].direction)-Vector3(segments[i].direction))
	route.append(b)
	forces.append(-Vector3(segments[-1].direction))
	return {"length":float(best.length),"points":route,"forces":forces,"signs":best.signs,"segments":segments,"wraps":best.wraps}

## Determine whether a routed rope still fits a pulley groove. Retain a
## contacted wheel while the fleet angle is reasonable; after release, only
## reacquire it if the direct span actually passes close to the wheel.
static func contacts(a: Vector3,b: Vector3,guides: Array,previous: Array) -> Array:
	var active: Array=[]
	for i in guides.size():
		var g: Dictionary=guides[i]
		var c: Vector3=g.center
		var axis: Vector3=Vector3(g.axis).normalized()
		var left: Vector3=a if i==0 else guides[i-1].center
		var right: Vector3=b if i==guides.size()-1 else guides[i+1].center
		var held: bool=g.id in previous
		var angle_limit:=.42 if held else .22
		var fits:=true
		for endpoint in [left,right]:
			var d: Vector3=endpoint-c
			var axial:=absf(d.dot(axis))
			var radial: float=(d-axis*d.dot(axis)).length()
			if axial>float(g.width)*.5+radial*angle_limit:fits=false
		if not fits:continue
		if not held:
			var nearest:=Geometry3D.get_closest_point_to_segment(c,left,right)
			var d:=nearest-c
			if absf(d.dot(axis))>float(g.width)*.5 or (d-axis*d.dot(axis)).length()>float(g.radius)*1.12:continue
		active.append(g)
	return active

## A unilateral velocity constraint: no compressive force, no spring recoil
## while slack. Correct residual length error gradually rather than injecting
## a full positional impulse in one substep.
static func tension(length: float,rest: float,speed: float,inverse_mass: float,dt: float) -> float:
	if inverse_mass<=1e-12 or dt<=0.0:return 0.0
	var error:=length-rest
	var bias:=error/dt if error<0.0 else minf(error*.24/dt,2.0)
	return maxf(0.0,(speed+bias)/(inverse_mass*dt))

## Add hanging slack to the longest free span, leaving pulley wraps intact.
## A bounded bisection gives the specified arc length, rather than an
## arbitrary visual stretch. Vertical spans use a sideways fold direction.
static func slack_points(raw: Array,rest: float) -> Array:
	if raw.size()<2:return raw
	var length:=0.0
	var longest:=0.0
	var span:=0
	for i in range(raw.size()-1):
		var d: float=Vector3(raw[i]).distance_to(raw[i+1])
		length+=d
		if d>longest:longest=d;span=i
	var extra:=rest-length
	if extra<=.00005 or longest<.000001:return raw
	var a: Vector3=raw[span];var b: Vector3=raw[span+1]
	var direction: Vector3=(b-a).normalized()
	var down: Vector3=Vector3.DOWN-direction*direction.dot(Vector3.DOWN)
	if down.length_squared()<1e-6:down=Vector3.RIGHT-direction*direction.dot(Vector3.RIGHT)
	down=down.normalized()
	var low:=0.0;var high:=rest
	for iteration in 16:
		var sag: float=(low+high)*.5
		var measured:=0.0
		var last:=a
		for j in range(1,25):
			var t:=float(j)/24.0
			var point:=a.lerp(b,t)+down*(sin(PI*t)*sag)
			measured+=last.distance_to(point);last=point
		if measured<longest+extra:low=sag
		else:high=sag
	var result: Array=raw.slice(0,span+1)
	for j in range(1,24):
		var t:=float(j)/24.0
		result.append(a.lerp(b,t)+down*(sin(PI*t)*(low+high)*.5))
	result.append_array(raw.slice(span+1))
	return result

static func blueprint_route(design: Dictionary,origin: String,target: String="") -> Dictionary:
	var parts: Dictionary={}
	for part in design.get("parts",[]):parts[part.id]=part
	var guides: Array=[]
	for joint in design.get("joints",[]):
		if joint.a!=origin:continue
		if joint.kind=="rope" and target.is_empty():target=joint.b
		elif joint.kind=="rope_guide" and parts.has(joint.b):guides.append(guide(parts[joint.b]))
	if not parts.has(origin) or not parts.has(target):return {}
	return solve(_v(parts[origin].position),_v(parts[target].position),guides)

## For skewed guides, solve each tangency in its own groove plane. A bounded
## Gauss-Seidel iteration finds the common spatial spans; the fleet-angle
## check rejects routes that would climb the flange rather than inventing
## a contact. Parallel, coplanar routes keep the exact fast analytic path.
static func _groove_tangent(point: Vector3,g: Dictionary,spin: float,incoming: bool) -> Variant:
	var center: Vector3=g.center
	var axis:=Vector3(g.axis).normalized()
	var planar: Vector3=(point-center).slide(axis)
	var radius:=float(g.radius)
	var distance:=planar.length()
	if distance<=radius+1e-7:return null
	var u:=planar/distance
	var c:=radius/distance
	var s:=sqrt(maxf(0.0,1.0-c*c))
	return center+radius*(u*c+axis.cross(u)*s*spin*(1.0 if incoming else -1.0))

static func _spatial_candidate(a: Vector3,b: Vector3,guides: Array,signs: Array) -> Dictionary:
	var entry: Array=[];var exit: Array=[]
	for g in guides:
		entry.append(g.center);exit.append(g.center)
	for iteration in range(12):
		var change:=0.0
		for i in guides.size():
			var left: Vector3=a if i==0 else exit[i-1]
			var right: Vector3=b if i==guides.size()-1 else entry[i+1]
			var next_entry: Variant=_groove_tangent(left,guides[i],float(signs[i]),true)
			var next_exit: Variant=_groove_tangent(right,guides[i],float(signs[i]),false)
			if next_entry==null or next_exit==null:return {}
			change=maxf(change,Vector3(next_entry).distance_to(entry[i]))
			change=maxf(change,Vector3(next_exit).distance_to(exit[i]))
			entry[i]=next_entry;exit[i]=next_exit
		if change<0.000001:break
	var segments: Array=[];var wraps: Array=[];var length:=0.0
	for i in range(guides.size()+1):
		var from: Vector3=a if i==0 else exit[i-1]
		var to: Vector3=b if i==guides.size() else entry[i]
		var delta:=to-from
		if delta.length()<1e-7:return {}
		var direction:=delta.normalized()
		# A roughly 24 degree maximum fleet angle is a conservative
		# approximation of the flange retaining a finite rope.
		if i>0 and absf(direction.dot(Vector3(guides[i-1].axis).normalized()))>.41:return {}
		if i<guides.size() and absf(direction.dot(Vector3(guides[i].axis).normalized()))>.41:return {}
		segments.append({"from":from,"to":to,"direction":direction})
		length+=delta.length()
	for i in guides.size():
		var center: Vector3=guides[i].center
		var axis:=Vector3(guides[i].axis).normalized()
		var first: Vector3=entry[i]-center
		var last: Vector3=exit[i]-center
		var angle:=fposmod(float(signs[i])*atan2(axis.dot(first.cross(last)),first.dot(last)),TAU)
		if angle>TAU-1e-7:angle=0.0
		wraps.append(angle);length+=angle*float(guides[i].radius)
	return {"segments":segments,"wraps":wraps,"length":length,"signs":signs.duplicate()}

## Capstan law written as a tension-difference bound about mean tension.
## This also guarantees both individual span tensions remain nonnegative.
static func traction_limit(tension_n: float,coefficient: float,wrap_radians: float) -> float:
	return 2.0*maxf(0.0,tension_n)*tanh(clampf(coefficient,0.0,2.0)*maxf(0.0,wrap_radians)*0.5)

## Broken ends no longer follow a shared taut path. Render two independent
## hanging strands with their original half lengths and a floor-safe curl.
static func broken_tail(anchor: Vector3,length: float,floor_y: float,side: float) -> Array[Vector3]:
	var points: Array[Vector3]=[anchor]
	var down:=minf(maxf(0.0,anchor.y-floor_y-.002),length)
	var remaining:=maxf(0.0,length-down)
	if down>1e-6:points.append(anchor+Vector3.DOWN*down)
	var base: Vector3=points.back()
	if remaining>1e-6:
		var direction:=Vector3(side,0.0,0.0)
		var count:=clampi(ceili(remaining/.02),2,32)
		for i in range(1,count+1):points.append(base+direction*(remaining*float(i)/count))
	return points
