extends RefCounted
## Compile-time geometry only. Profiles are illustrative outlines, not a
## mechanical solver: tooth depth, winding and dimensions remain authored.
const MotionMath=preload("res://scripts/procedural_animation/motion_math.gd")

static func number(value: Variant,low: float,high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=low and float(value)<=high

static func integer(value: Variant,low: int,high: int) -> bool:
	return number(value,float(low),float(high)) and float(value)==float(int(value))

static func pair(value: Variant) -> bool:
	return value is Array and value.size()==2 and number(value[0],-1920.,1920.) and number(value[1],-1920.,1920.)

static func known(value: Dictionary,fields: Array) -> bool:
	return value.keys().all(func(key):return key in fields)

static func fail(message: String) -> Dictionary:
	return {"ok":false,"error":message}

static var profile_cache: Dictionary={}
static var profile_order: Array[String]=[]

static func profile(raw: Variant) -> Dictionary:
	if not raw is Dictionary:return fail("shape must be an object.")
	var key:=JSON.stringify([1,raw]).sha256_text()
	if profile_cache.has(key):return profile_cache[key].duplicate(true)
	var built:=_profile(raw)
	if built.ok:
		while profile_order.size()>=64:profile_cache.erase(profile_order.pop_front())
		profile_order.append(key);profile_cache[key]=built.duplicate(true)
	return built

static func _profile(raw: Variant) -> Dictionary:
	if not raw is Dictionary:return fail("shape must be an object.")
	var kind: String=str(raw.get("kind",""))
	var points: Array=[]
	var output_type: String="polygon"
	match kind:
		"regular_polygon","star","gear":
			var fields: Array=["kind","radius","angle"]
			fields.append_array(["sides"] if kind=="regular_polygon" else (["points","inner_radius"] if kind=="star" else ["teeth","depth"]))
			if not known(raw,fields) or not number(raw.get("radius",40.),.1,960.) or not number(raw.get("angle",-90.),-3600.,3600.):return fail("Invalid polygon, star or gear fields/dimensions.")
			var radius: float=float(raw.get("radius",40.))
			var angle: float=deg_to_rad(float(raw.get("angle",-90.)))
			var count: int=0
			if kind=="regular_polygon":
				if not integer(raw.get("sides",6),3,64):return fail("regular_polygon sides must be an integer 3..64.")
				count=int(raw.get("sides",6))
			elif kind=="star":
				if not integer(raw.get("points",5),3,32) or not number(raw.get("inner_radius",radius*.45),.01,radius-.001):return fail("star needs 3..32 points and an inner radius below its outer radius.")
				count=int(raw.get("points",5))*2
			else:
				if not integer(raw.get("teeth",12),3,16) or not number(raw.get("depth",radius*.18),.01,radius-.001):return fail("gear needs 3..16 teeth and a positive depth below its radius.")
				count=int(raw.get("teeth",12))*4
			for i in count:
				var r: float=radius
				if kind=="star" and i%2==1:r=float(raw.get("inner_radius",radius*.45))
				if kind=="gear" and i%4 in [0,3]:r=radius-float(raw.get("depth",radius*.18))
				var point:=Vector2.from_angle(angle+TAU*float(i)/float(count))*r
				points.append([point.x,point.y])
		"spiral":
			if not known(raw,["kind","radius","inner_radius","turns","angle","samples"]) or not number(raw.get("radius",60.),.1,960.) or not number(raw.get("inner_radius",5.),0.,float(raw.get("radius",60.))) or not number(raw.get("turns",3.),.125,8.) or not number(raw.get("angle",0.),-3600.,3600.) or not integer(raw.get("samples",64),8,64):return fail("Invalid spiral profile; use finite radii, 0.125..8 turns and 8..64 samples.")
			var count: int=int(raw.get("samples",64))
			if count<ceili(float(raw.get("turns",3.))*4.)+1:return fail("A spiral needs at least four samples per turn plus its endpoint.")
			for i in count:
				var fraction: float=float(i)/float(count-1)
				var radius: float=lerpf(float(raw.get("inner_radius",5.)),float(raw.get("radius",60.)),fraction)
				var angle: float=deg_to_rad(float(raw.get("angle",0.)))+TAU*float(raw.get("turns",3.))*fraction
				var point:=Vector2.from_angle(angle)*radius
				points.append([point.x,point.y])
			output_type="path"
		"spring":
			if not known(raw,["kind","length","amplitude","turns","samples"]) or not number(raw.get("length",160.),.1,1920.) or not number(raw.get("amplitude",16.),.01,960.) or not integer(raw.get("turns",6),1,12) or not integer(raw.get("samples",49),8,64):return fail("Invalid spring profile; use finite length/amplitude, 1..12 turns and 8..64 samples.")
			var count: int=int(raw.get("samples",49))
			if count<int(raw.get("turns",6))*4+1:return fail("A spring needs at least four samples per turn plus its endpoint.")
			for i in count:
				var fraction: float=float(i)/float(count-1)
				points.append([float(raw.get("length",160.))*fraction,float(raw.get("amplitude",16.))*sin(TAU*float(raw.get("turns",6))*fraction)])
			output_type="path"
		_:
			return fail("Unknown procedural shape: "+kind)
	return {"ok":true,"type":output_type,"points":points}

## Pattern transforms are local to the repeat group. Path copies are placed
## by arc length, sharing the production path kernel rather than index spacing.
static func pattern(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not integer(raw.get("count"),1,48):return fail("repeat needs an integer count 1..48.")
	var kind: String=str(raw.get("kind","line"))
	var count: int=int(raw.count)
	var poses: Array=[]
	var path: Dictionary={}
	match kind:
		"line":
			if not known(raw,["kind","count","step"]) or not pair(raw.get("step")):return fail("line repeat needs step:[dx,dy].")
		"grid":
			if not known(raw,["kind","count","step","columns"]) or not pair(raw.get("step")) or not integer(raw.get("columns"),1,count):return fail("grid repeat needs step:[dx,dy] and columns:1..count.")
		"radial":
			if not known(raw,["kind","count","radius","start_angle","angle_span","orient","include_end"]) or not number(raw.get("radius",60.),0.,960.) or not number(raw.get("start_angle",0.),-3600.,3600.) or not number(raw.get("angle_span",360.),-360.,360.) or not raw.get("orient",true) is bool or not raw.get("include_end",false) is bool:return fail("Invalid radial repeat fields; angles are degrees.")
		"path":
			if not known(raw,["kind","count","points","from","to","orient"]) or not raw.get("points") is Array or raw.points.size()<2 or raw.points.size()>64 or not raw.points.all(func(point):return pair(point)) or not number(raw.get("from",0.),0.,1.) or not number(raw.get("to",1.),float(raw.get("from",0.)),1.) or not raw.get("orient",true) is bool:return fail("path repeat needs 2..64 points and increasing from/to fractions in 0..1.")
			path=MotionMath.compile_path(raw.points,false)
			if float(path.length)<.001:return fail("A repeated path must have nonzero length.")
		_:
			return fail("Unknown repeat pattern: "+kind)
	for i in count:
		var position:=Vector2.ZERO
		var angle: float=0.
		var row: int=0
		var column: int=i
		match kind:
			"line":position=Vector2(float(raw.step[0]),float(raw.step[1]))*float(i)
			"grid":
				row=floori(float(i)/float(raw.columns));column=i%int(raw.columns)
				position=Vector2(float(raw.step[0])*float(column),float(raw.step[1])*float(row))
			"radial":
				var divisor: int=maxi(1,count-1) if raw.get("include_end",false) else count
				var theta: float=float(raw.get("start_angle",0.))+float(raw.get("angle_span",360.))*float(i)/float(divisor)
				position=Vector2.from_angle(deg_to_rad(theta))*float(raw.get("radius",60.))
				if raw.get("orient",true):angle=theta
			"path":
				var fraction: float=lerpf(float(raw.get("from",0.)),float(raw.get("to",1.)),float(i)/float(maxi(1,count-1)))
				var sampled: Dictionary=MotionMath.path_sample(path,fraction)
				position=sampled.position
				if raw.get("orient",true):angle=rad_to_deg(float(sampled.angle))
		if not pair([position.x,position.y]):return fail("Repeated position exceeds the supported ±1920-pixel range.")
		poses.append({"x":position.x,"y":position.y,"rotation":angle,"i":i,"n":count,"row":row,"col":column})
	return {"ok":true,"poses":poses}
