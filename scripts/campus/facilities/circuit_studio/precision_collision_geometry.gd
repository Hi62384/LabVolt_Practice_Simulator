extends RefCounted
## Local convex pieces for the nonconvex mechanical catalogue. The gear
## tooth profiles come from the same geometry as the renderer. Cache only
## shape-changing parameters; no meshes/physics nodes allocated on mouse move.
const Art=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanical_geometry.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const MAX_CACHE:=48
static var _cache: Dictionary={}
static var _order: Array=[]

static func _unique(vectors: Array[Vector3],direction: Vector3) -> void:
	if direction.length_squared()<1e-24:return
	var n:=direction.normalized()
	for existing in vectors:
		if absf(existing.dot(n))>1.0-1e-6:return
	vectors.append(n)

## For a swept polygon, cache all supporting face planes and edge directions.
## The convex hull of the two sections handles taper and moderate twist.
static func _hull(points: Array[Vector3]) -> Dictionary:
	var unique: Array[Vector3]=[]
	for point in points:
		if not unique.any(func(other):return point.distance_squared_to(other)<1e-20):unique.append(point)
	if unique.size()<4:return {}
	var center:=Vector3.ZERO
	for point in unique:center+=point
	center/=float(unique.size())
	var vertices:=PackedVector3Array()
	var half:=Vector3.ZERO
	for point in unique:
		var relative:=point-center
		vertices.append(relative);half=half.max(relative.abs())
	var normals: Array[Vector3]=[]
	var edges: Array[Vector3]=[]
	var epsilon:=maxf(1e-10,half.length()*1e-6)
	for i in vertices.size():
		for j in range(i+1,vertices.size()):
			var edge:=vertices[j]-vertices[i]
			_unique(edges,edge)
			for k in range(j+1,vertices.size()):
				var cross:=edge.cross(vertices[k]-vertices[i])
				if cross.length_squared()<1e-24:continue
				var n:=cross.normalized()
				var offset:=vertices[i].dot(n)
				var lo:=false;var hi:=false
				for point in vertices:
					var side:=point.dot(n)-offset
					if side>epsilon:hi=true
					if side<-epsilon:lo=true
					if lo and hi:break
				if not (lo and hi):_unique(normals,n)
	if normals.size()<3:return {}
	return {"center":center,"basis":Basis.IDENTITY,"half":half,"round":false,"vertices":vertices,"normals":normals,"edges":edges}

## Straight convex prisms have known face/edge axes. Avoid enumerating
## every vertex triple for ordinary racks, annular sectors and spur teeth.
static func _prism(profile: PackedVector2Array,low: float,high: float,axis: int) -> Dictionary:
	if profile.size()<3 or high-low<1e-10:return {}
	var u:=0
	var v:=2 if axis==1 else 1
	var center:=Vector3.ZERO
	for point in profile:
		center[u]+=point.x;center[v]+=point.y
	center/=float(profile.size());center[axis]=(low+high)*.5
	var half:=Vector3.ZERO
	var vertices:=PackedVector3Array()
	for level in [low,high]:
		for point in profile:
			var vertex:=Vector3.ZERO
			vertex[u]=point.x;vertex[v]=point.y;vertex[axis]=level
			vertex-=center;half=half.max(vertex.abs());vertices.append(vertex)
	var n:=Vector3.ZERO;n[axis]=1.0
	var normals: Array[Vector3]=[n]
	var edges: Array[Vector3]=[n]
	for i in profile.size():
		var delta:=profile[(i+1)%profile.size()]-profile[i]
		var edge:=Vector3.ZERO;edge[u]=delta.x;edge[v]=delta.y
		_unique(edges,edge);_unique(normals,n.cross(edge))
	return {"center":center,"basis":Basis.IDENTITY,"half":half,"round":false,"vertices":vertices,"normals":normals,"edges":edges}

static func _extrude(out: Array,profile: Array[Vector2],low: float,high: float,taper: float=1.0,twist: float=0.0) -> void:
	if profile.size()<3 or high-low<1e-10:return
	# Deduplicate profile vertices and use the true 2D convex outline.
	var outline:=Geometry2D.convex_hull(PackedVector2Array(profile))
	if outline.size()>1 and outline[0].is_equal_approx(outline[-1]):outline.remove_at(outline.size()-1)
	if outline.size()<3:return
	if is_equal_approx(taper,1.0) and absf(twist)<1e-8:
		out.append(_prism(outline,low,high,1));return
	# For large twists, use two smaller convex sections, not a full-height
	# hull that fills an entire tooth gap.
	var slices:=clampi(ceili(absf(twist)/.22),1,8)
	for i in slices:
		var points: Array[Vector3]=[]
		for t in [float(i)/slices,float(i+1)/slices]:
			for point in outline:
				var q:=point.rotated(lerpf(-twist*.5,twist*.5,float(t)))*lerpf(1.0,taper,float(t))
				points.append(Vector3(q.x,lerpf(low,high,float(t)),q.y))
		var hull:=_hull(points)
		if not hull.is_empty():out.append(hull)

static func _polar(radius: float,angle: float) -> Vector2:
	return Vector2(cos(angle),sin(angle))*radius

static func _ring(out: Array,outer: float,bore: float,low: float,high: float,taper: float=1.0,segments: int=64) -> void:
	if outer<=bore or high<=low:return
	if bore<=0.0 and is_equal_approx(taper,1.0):
		out.append({"center":Vector3(0,(low+high)*.5,0),"basis":Basis.IDENTITY,"half":Vector3(outer,(high-low)*.5,outer),"round":true})
		return
	for i in segments:
		var a:=TAU*float(i)/segments;var b:=TAU*float(i+1)/segments
		if is_equal_approx(taper,1.0):
			out.append(_prism(PackedVector2Array([_polar(outer,a),_polar(outer,b),_polar(bore,b),_polar(bore,a)]),low,high,1))
			continue
		var points: Array[Vector3]=[]
		for y in [low,high]:
			var radius:=outer if y==low else outer*taper
			for point in [_polar(radius,a),_polar(radius,b),_polar(bore,b),_polar(bore,a)]:
				points.append(Vector3(point.x,float(y),point.y))
		var hull:=_hull(points)
		if not hull.is_empty():out.append(hull)

static func _rack(part: Dictionary,out: Array) -> void:
	var p: Dictionary=part.parameters
	var pitch:=PI*float(p.module)
	var length:=pitch*float(p.teeth)
	var bottom:=-(float(p.height)+2.0*float(p.module))*.5
	var root:=bottom+float(p.height)
	var tip:=root+2.0*float(p.module)
	var half_z:=float(p.face_width)*.5
	out.append({"center":Vector3(0,(bottom+root)*.5,0),"basis":Basis.IDENTITY,"half":Vector3(length*.5,(root-bottom)*.5,half_z),"round":false})
	for i in int(p.teeth):
		var x:=-length*.5+float(i)*pitch
		out.append(_prism(PackedVector2Array([Vector2(x+pitch*.15,root),Vector2(x+pitch*.38,tip),Vector2(x+pitch*.62,tip),Vector2(x+pitch*.85,root)]),-half_z,half_z,2))

static func _gear(part: Dictionary,out: Array) -> void:
	var p: Dictionary=part.parameters
	var radius:=Mechanics.pitch_radius(part)
	var module:=float(p.module)
	var half:=float(p.face_width)*.5
	var count:=int(p.teeth)
	var bore:=float(p.bore)
	if part.type=="face_gear":
		var outer:=radius+module
		var inner:=maxf(bore+module*.1,radius-module*1.5)
		var root_y:=half-module
		_ring(out,outer,bore,-half-module,root_y)
		for tooth in count:
			var angle:=TAU*float(tooth)/count
			var w:=PI/count
			var points: Array[Vector3]=[]
			for layer in [Vector2(root_y,w*.66),Vector2(half+module,w*.32)]:
				for point in [_polar(inner,angle-layer.y),_polar(outer,angle-layer.y),_polar(outer,angle+layer.y),_polar(inner,angle+layer.y)]:
					points.append(Vector3(point.x,layer.x,point.y))
			var hull:=_hull(points)
			if not hull.is_empty():out.append(hull)
		return
	var internal: bool=part.type=="internal_gear"
	var root:=radius+1.25*module if internal else maxf(bore+module*.2,radius-1.25*module)
	var twist:=0.0
	var taper:=1.0
	if part.type=="helical_gear":twist=tan(deg_to_rad(float(p.helix_angle)))*float(p.face_width)/radius*float(p.handedness)
	if part.type=="bevel_gear":taper=maxf(.2,1.0-float(p.face_width)*sin(deg_to_rad(float(p.cone_angle)))/radius)
	_ring(out,radius+2.5*module if internal else root,root if internal else bore,-half,half,taper)
	var profile:=Art._profile(part)
	var stride:=int(profile.size()/count)
	for tooth in count:
		var polygon: Array[Vector2]=[]
		for j in range(1,stride):
			var point: Vector2=profile[tooth*stride+j]
			polygon.append(_polar(point.x,point.y))
		_extrude(out,polygon,-half,half,taper,twist)

static func has_detail(part: Dictionary) -> bool:
	return part.type in ["rack","spur_gear","helical_gear","bevel_gear","worm_wheel","internal_gear","face_gear"] or (part.type in ["shaft","rotor","bearing","coil","commutator"] and float(part.get("parameters",{}).get("bore",0.0))>0.0)

static func local_shapes(part: Dictionary) -> Array:
	var p: Dictionary=part.get("parameters",{})
	var key:=str(part.type)
	for field in ["height","module","teeth","face_width","pressure_angle","helix_angle","handedness","cone_angle","bore","radius","length"]:
		if p.has(field):key+="|"+str(p[field])
	if _cache.has(key):return _cache[key]
	var out: Array=[]
	if part.type=="rack":_rack(part,out)
	elif part.type in ["spur_gear","helical_gear","bevel_gear","worm_wheel","internal_gear","face_gear"]:_gear(part,out)
	elif has_detail(part):_ring(out,float(p.radius),float(p.bore),-float(p.length)*.5,float(p.length)*.5)
	_cache[key]=out;_order.append(key)
	if _order.size()>MAX_CACHE:_cache.erase(_order.pop_front())
	return out
