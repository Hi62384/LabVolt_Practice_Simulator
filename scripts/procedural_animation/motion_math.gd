extends RefCounted
## Small, bounded geometric kernels. No frame-step integration or stochastic
## mutable state: the same checkpoint gives the same particle and event state.
const EPS:=1e-9

static func compile_path(raw: Array,closed: bool) -> Dictionary:
	var points:=PackedVector2Array()
	for point in raw:points.append(Vector2(float(point[0]),float(point[1])))
	return compile_points(points,closed)

static func compile_points(raw: PackedVector2Array,closed: bool) -> Dictionary:
	var points:=raw.duplicate()
	if closed and not points[-1].is_equal_approx(points[0]):points.append(points[0])
	var distances:=PackedFloat64Array([0.])
	for i in range(1,points.size()):distances.append(distances[-1]+points[i-1].distance_to(points[i]))
	return {"points":points,"distances":distances,"length":distances[-1],"closed":closed}

static func path_sample(path: Dictionary,progress: float,wrap: bool=false,mode: String="distance") -> Dictionary:
	var distances: PackedFloat64Array=path.distances
	var points: PackedVector2Array=path.points
	var fraction:=fposmod(progress,1.) if wrap else clampf(progress,0.,1.)
	var at:=fraction*float(path.length)
	if mode=="parameter":
		var parameters: PackedFloat64Array=path.get("parameters",PackedFloat64Array())
		if parameters.size()!=points.size():
			parameters.resize(points.size())
			for i in points.size():parameters[i]=float(i)/float(points.size()-1)
		distances=parameters
		at=fraction
	var low:=1
	var high:=distances.size()-1
	while low<high:
		var middle: int=(low+high)/2
		if distances[middle]<at:low=middle+1
		else:high=middle
	var index:=low
	var span:=float(distances[index]-distances[index-1])
	var weight:=(at-float(distances[index-1]))/span if span>EPS else 0.
	var delta:=points[index]-points[index-1]
	var result: Dictionary={"position":points[index-1].lerp(points[index],weight),"angle":delta.angle()}
	if mode=="parameter":result.distance_progress=lerpf(float(path.distances[index-1]),float(path.distances[index]),weight)/float(path.length)
	return result

## Convert parameter progress to the exact same arc-length fraction consumed
## by the renderer's continuous trace. Never confuse a sampled function's
## parameter with distance travelled along its nonuniform curve.
static func distance_progress(path: Dictionary,progress: float,mode: String="distance") -> float:
	return float(path_sample(path,progress,false,"parameter").distance_progress) if mode=="parameter" else clampf(progress,0.,1.)

static func cycles(segment: Dictionary,time: float) -> float:
	return float(segment.cycles)+float(segment.rate)*(time-float(segment.at))

static func coordinate(segment: Dictionary,time: float,motion: String) -> float:
	var phase:=cycles(segment,time)
	return float(segment.phase)+(float(segment.amplitude)*sin(TAU*phase) if motion=="oscillate" else phase)

static func crossings(segment: Dictionary,from: float,to: float,base: float,at: float,motion: String,closed: bool) -> Vector2i:
	if to<=from or absf(float(segment.rate))<EPS:return Vector2i.ZERO
	if motion=="flow":
		var a:=base+coordinate(segment,from,motion)-at
		var b:=base+coordinate(segment,to,motion)-at
		# Open paths are replenished at their source terminal. Each integer
		# crossing is a distinct carrier generation, never an invisible wire.
		if b>=a:return Vector2i(maxi(0,floori(b+EPS)-floori(a+EPS)),0)
		return Vector2i(0,maxi(0,ceili(a-EPS)-ceili(b-EPS)))
	var amplitude:=float(segment.amplitude)
	if amplitude<EPS:return Vector2i.ZERO
	var offset:=base+float(segment.phase)
	var lower:=ceili(offset-amplitude-at-EPS) if closed else 0
	var upper:=floori(offset+amplitude-at+EPS) if closed else 0
	var start_phase:=cycles(segment,from)
	var end_phase:=cycles(segment,to)
	var ascending:=end_phase>start_phase
	var lo:=minf(start_phase,end_phase)
	var hi:=maxf(start_phase,end_phase)
	var result:=Vector2i.ZERO
	for winding in range(lower,upper+1):
		var value:=(at+float(winding)-offset)/amplitude
		# Tangency has zero velocity and is not a crossing event.
		if absf(value)>=1.-EPS:continue
		var angle:=asin(value)/TAU
		for root in [angle,.5-angle]:
			var count:=floori(hi-root+EPS)-floori(lo-root+EPS) if ascending else ceili(hi-root-EPS)-ceili(lo-root-EPS)
			if count<=0:continue
			var forward: bool=(cos(TAU*float(root))>0.)==ascending
			if forward:result.x+=count
			else:result.y+=count
	return result

static func count_crossings(history: Array,from: float,to: float,count: int,at: float,motion: String,closed: bool) -> Vector2i:
	var result:=Vector2i.ZERO
	for index in history.size():
		var segment: Dictionary=history[index]
		var a:=maxf(from,float(segment.at))
		var b:=minf(to,float(history[index+1].at)) if index+1<history.size() else to
		if b<=a:continue
		for particle in count:
			result+=crossings(segment,a,b,float(particle)/float(count),at,motion,closed)
	return result

## Local-space arrow geometry shared by drawing, bounds and collision checks.
## The tip is the requested endpoint. For very short arrows, shrink the shaft
## as well as the head instead of extending the drawing beyond that endpoint.
static func arrow_geometry(from: Vector2,to: Vector2,stroke: float) -> Dictionary:
	var distance:=from.distance_to(to)
	if distance<.001:return {}
	var direction:=(to-from)/distance
	var normal:=Vector2(-direction.y,direction.x)
	var shaft_width:=minf(maxf(.5,stroke),distance*.34)
	var head_length:=minf(distance,maxf(12.,shaft_width*2.4))
	var half_head:=maxf(shaft_width*.9,head_length*.42)
	var base:=to-direction*head_length
	var head:=PackedVector2Array([to,base+normal*half_head,base-normal*half_head])
	var half_shaft:=normal*shaft_width*.5
	var shaft:=PackedVector2Array([from+half_shaft,base+half_shaft,base-half_shaft,from-half_shaft])
	var bounds:=Rect2(to,Vector2.ZERO)
	for point in head:bounds=bounds.expand(point)
	if from.distance_squared_to(base)>.000001:
		for point in shaft:bounds=bounds.expand(point)
	else:shaft.clear()
	return {"base":base,"head":head,"shaft":shaft,"stroke":shaft_width,"bounds":bounds}
