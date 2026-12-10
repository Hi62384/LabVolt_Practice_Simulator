extends RefCounted
## Bounded high-level planar mechanical construction. Geometry uses design
## coordinates before presentation transforms, so physical ratios survive
## arbitrary layout, framing, and narration timing.
const Document=preload("res://scripts/procedural_animation/document.gd")
const Math=preload("res://scripts/procedural_animation/motion_math.gd")

static func _fail(message: String) -> Dictionary:
	return {"ok":false,"error":"belt: "+message}

static func belt(first: Dictionary,second: Dictionary,id: String) -> Dictionary:
	if first.raw.shape not in ["pulley","gear"] or second.raw.shape not in ["pulley","gear"]:return _fail("Use two circular pulleys or gears.")
	for row in [first,second]:
		if row.raw.has("bindings") or row.raw.has("quantity") or row.raw.get("pivot","center")!="center" or row.offsets.size()!=1:return _fail("Belt pulleys must be fixed-size centered wheels, not a repeated or independently bound shape.")
	var a: Vector2=first.absolute_center
	var b: Vector2=second.absolute_center
	var ra: float=first.size.x*.5
	var rb: float=second.size.x*.5
	var length:=a.distance_to(b)
	if length<=ra+rb+6.:return _fail("The pulley bodies must be separated by at least six design pixels.")
	var axis: Vector2=(b-a)/length
	var angle:=acos(clampf((ra-rb)/length,-1.,1.))
	var points: Array=[]
	var start:=a+axis.rotated(angle)*ra
	points.append([start.x,start.y])
	# The two exact external tangent spans are joined by locally sampled
	# circular arcs. No manually specified belt coordinates or shaft ratios.
	for index in 25:
		var p:=b+axis.rotated(lerpf(angle,-angle,float(index)/24.))*rb
		points.append([p.x,p.y])
	for index in 25:
		var p:=a+axis.rotated(lerpf(-angle,angle-TAU,float(index)/25.))*ra
		points.append([p.x,p.y])
	var path:=Math.compile_path(points,true)
	if path.is_empty() or float(path.get("length",0.))<=0.:return _fail("The tangent route could not be compiled.")
	var exact_length:=2.*sqrt(length*length-pow(ra-rb,2))+2.*angle*rb+(TAU-2.*angle)*ra
	return {"ok":true,"object":{"id":id,"type":"path","parent":"art","points":points,"closed":true,"stroke":5.,"color":"98aab7","layer":2},"ratio":ra/rb,"radius":ra,"path_length":float(path.length),"analytic_length":exact_length}

static func driven_belts(belts: Array,records: Dictionary,by_id: Dictionary) -> Dictionary:
	var receipts: Array=[]
	var markers: Array=[]
	# Resolve belt graph in driver order. A downstream pulley gets the exact
	# track of its upstream driver before producing its own belt phase.
	var pending:=belts.duplicate(true)
	var driven: Dictionary={}
	for belt in pending:
		if driven.has(belt.to):return _fail("A pulley cannot receive two independent transmissions.")
		driven[belt.to]=true
	while not pending.is_empty():
		var advanced:=false
		for index in range(pending.size()-1,-1,-1):
			var belt: Dictionary=pending[index]
			if pending.any(func(other):return other.to==belt.from):continue
			if records[belt.from].raw.has("drive"):return _fail("Use one transmission graph; an explicit dependent drive cannot also drive an open belt.")
			var driver: Dictionary=by_id[records[belt.from].id]
			var follower: Dictionary=by_id[records[belt.to].id]
			# A stationary assembly may contain a centered sprocket. Every
			# ancestor must stay fixed for the precomputed tangent path.
			for endpoint in [belt.from,belt.to]:
				var ancestor: String=str(records[endpoint].parent_key)
				while not ancestor.is_empty():
					var holder: Dictionary=by_id[records[ancestor].id]
					if holder.has("follow") or holder.has("pivot") or ["x","y","scale","rotation"].any(func(channel):return holder.get("tracks",{}).has(channel) or holder.get("bindings",{}).has(channel)):return _fail("A belt wheel cannot have a moving ancestor.")
					ancestor=str(records[ancestor].parent_key)
			for item in [driver,follower]:
				if item.has("follow") or item.has("pivot") or ["x","y","scale"].any(func(channel):return item.get("tracks",{}).has(channel) or item.get("bindings",{}).has(channel)):return _fail("A fixed-length open belt cannot remain attached to translating or resizing pulleys.")
			var keys: Array=driver.get("tracks",{}).get("rotation",[])
			if follower.get("tracks",{}).has("rotation") or follower.get("bindings",{}).has("rotation") or records[belt.to].raw.has("drive"):return _fail("The driven pulley already has competing rotation.")
			if not keys.is_empty():
				# Linear speed over each authored action interval guarantees
				# exact no-slip phase and the same angular ratio at every time.
				var initial:=float(driver.get("rotation",0.))
				var output_initial:=float(follower.get("rotation",0.))
				var mapped: Array=[]
				for key in keys:mapped.append([key[0],output_initial+(float(key[1])-initial)*float(belt.ratio)])
				driver.get_or_add("track_easing",{})["rotation"]="linear"
				follower.get_or_add("tracks",{})["rotation"]=mapped
				follower.get_or_add("track_easing",{})["rotation"]="linear"
				var phase:="0"
				var factor: float=-PI/180.*float(belt.radius)/float(belt.path_length)
				for k in range(1,keys.size()):
					var a: Array=keys[k-1];var b: Array=keys[k]
					var delta: float=(float(b[1])-float(a[1]))*factor
					if absf(delta)<.000000001:continue
					phase+="+(%.9f)*clampf((t-%.5f)/%.5f,0,1)"%[delta,float(a[0]),float(b[0])-float(a[0])]
				if phase.length()>880:return _fail("Too many transmission actions for one bounded route expression.")
				for n in 2:
					markers.append({"id":str(belt.object.id)+"_m"+str(n+1),"type":"point","parent":"art","radius":5.,"color":"ffc671","fill":"ffc671","layer":8,"follow":{"path":belt.object.id,"progress":phase+"+"+str(float(n)*.5)}})
			receipts.append({"from":belt.from,"to":belt.to,"ratio":belt.ratio,"route":belt.object.id,"analytic_length":belt.analytic_length,"sampled_length":belt.path_length,"motion":"declared ideal no-slip open transmission; stationary centers"})
			pending.remove_at(index);advanced=true
		if not advanced:return _fail("Belt transmission relationships contain a cycle.")
	return {"ok":true,"markers":markers,"receipts":receipts}
