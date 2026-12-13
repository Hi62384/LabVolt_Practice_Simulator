extends RefCounted
## Local convex pieces for the nonconvex mechanical catalogue. The gear
## tooth profiles come from the same geometry as the renderer. Cache only
## shape-changing parameters; no meshes/physics nodes allocated on mouse move.
const Art=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanical_geometry.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Electrical=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const ElectricalArt=preload("res://scripts/campus/facilities/circuit_studio/precision_component_art.gd")
const Subparts=preload("res://scripts/campus/facilities/circuit_studio/precision_subparts.gd")
const MAX_CACHE:=128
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

static func _box(size: Vector3,at: Vector3=Vector3.ZERO,basis: Basis=Basis.IDENTITY) -> Dictionary:
	return {"center":at,"basis":basis,"half":size*.5,"round":false}

static func _cylinder(radius: float,height: float,at: Vector3=Vector3.ZERO,basis: Basis=Basis.IDENTITY) -> Dictionary:
	return {"center":at,"basis":basis,"half":Vector3(radius,height*.5,radius),"round":true}

static func _transformed(shape: Dictionary,transform: Transform3D) -> Dictionary:
	var result:=shape.duplicate(false)
	result.center=transform*Vector3(shape.center);result.basis=transform.basis*Basis(shape.basis)
	return result

static func _repeat_radial(out: Array,template: Array,count: int) -> void:
	for i in count:
		var turn:=Transform3D(Basis(Vector3.UP,-TAU*float(i)/float(count)),Vector3.ZERO)
		for shape in template:out.append(_transformed(shape,turn))

static func _ring(out: Array,outer: float,bore: float,low: float,high: float,taper: float=1.0,segments: int=64) -> void:
	if outer<=bore or high<=low:return
	if bore<=0.0 and is_equal_approx(taper,1.0):
		out.append(_cylinder(outer,high-low,Vector3(0,(low+high)*.5,0)))
		return
	# Every sector is identical up to rotation. Compute its supporting
	# planes once rather than solving a fresh convex hull 64 times.
	var angle:=TAU/float(segments)
	var sector: Dictionary
	if is_equal_approx(taper,1.0):
		sector=_prism(PackedVector2Array([_polar(outer,0),_polar(outer,angle),_polar(bore,angle),_polar(bore,0)]),low,high,1)
	else:
		var points: Array[Vector3]=[]
		for y in [low,high]:
			var radius:=outer if y==low else maxf(bore,outer*taper)
			for point in [_polar(radius,0),_polar(radius,angle),_polar(bore,angle),_polar(bore,0)]:points.append(Vector3(point.x,float(y),point.y))
		sector=_hull(points)
	if not sector.is_empty():_repeat_radial(out,[sector],segments)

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
		var w:=PI/count
		var points: Array[Vector3]=[]
		for layer in [Vector2(root_y,w*.66),Vector2(half+module,w*.32)]:
			for point in [_polar(inner,-layer.y),_polar(outer,-layer.y),_polar(outer,layer.y),_polar(inner,layer.y)]:points.append(Vector3(point.x,layer.x,point.y))
		var hull:=_hull(points)
		if not hull.is_empty():_repeat_radial(out,[hull],count)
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
	var polygon: Array[Vector2]=[]
	for j in range(1,stride):
		var point: Vector2=profile[j]
		polygon.append(_polar(point.x,point.y))
	var template: Array=[]
	_extrude(template,polygon,-half,half,taper,twist)
	_repeat_radial(out,template,count)

static func _worm(part: Dictionary,out: Array) -> void:
	var p: Dictionary=part.parameters
	var radius:=float(p.pitch_diameter)*.5
	var module:=float(p.module)
	var root:=maxf(float(p.bore)+module*.1,radius-module)
	var tip:=radius+module
	var half:=float(p.length)*.5
	var turns:=float(p.length)/(PI*module*float(p.starts))
	var steps:=clampi(ceili(turns*32.0),32,mini(512,1024/maxi(1,int(p.starts))))
	var flank:=PI*module*.23
	_ring(out,root,float(p.bore),-half,half)
	# Each short helical tooth segment is a triangular swept prism using
	# the same radial/axial profile as the displayed worm thread.
	var template: Array=[]
	for i in steps:
		var points: Array[Vector3]=[]
		for fraction in [float(i)/steps,float(i+1)/steps]:
			var angle: float=TAU*turns*float(fraction)*float(p.handedness)
			var y:=lerpf(-half,half,float(fraction))
			for sample in [Vector2(root,maxf(-half,y-flank)),Vector2(tip,y),Vector2(root,minf(half,y+flank))]:
				var at:=_polar(sample.x,angle)
				points.append(Vector3(at.x,sample.y,at.y))
		var hull:=_hull(points)
		if not hull.is_empty():template.append(hull)
	_repeat_radial(out,template,int(p.starts))

static func _mechanical(part: Dictionary,out: Array) -> void:
	var p: Dictionary=part.parameters
	var kind:=str(part.type)
	var radius:=float(p.radius);var length:=float(p.length)
	match kind:
		"crankshaft":
			_ring(out,radius,float(p.bore),-length*.5,length*.1)
			out.append(_cylinder(radius*.13,length*.4,Basis(Vector3.UP,deg_to_rad(float(p.get("crank_phase",0.0))))*Vector3(float(p.crank_throw),length*.30,0)))
		"hinge":
			_ring(out,radius,radius*.55,-length*.5,-length*.25)
			_ring(out,radius,radius*.55,length*.25,length*.38)
			_ring(out,radius,radius*.55,-length*.23,length*.23)
			out.append(_cylinder(radius*.55,length))
		"contact":
			out.append(_box(Vector3(radius*2.0,length*.4,radius),Vector3(0,-length*.3,0)))
			out.append(_box(Vector3(radius*1.8,length*.1,radius*.5),Vector3(0,length*.2,0)))
		"solenoid","piston","hydraulic_cylinder","pneumatic_cylinder":
			var c:=-length*.15
			_ring(out,radius,float(p.get("bore",radius*.4)),c-length*.35,c+length*.35)
			var plunger:=_cylinder(radius*.35,length*.9,Vector3(0,length*.05,0));plunger.motion="slider";out.append(plunger)
		"attachment_hook":
			var tube:=maxf(.0005,minf(radius*.18,length*.13))
			var span:=maxf(tube,radius-tube)
			var rise:=maxf(tube,length-2.0*tube)
			for i in 13:
				var angle:=PI*float(i)/12.0
				out.append(_box(Vector3.ONE*tube*2.1,Vector3(cos(angle)*span,-length*.5+tube+sin(angle)*rise,0)))
		"coil","bearing","commutator","shaft","rotor","pulley","sprocket","linear_rail","linear_carriage":
			_ring(out,radius,float(p.get("bore",0.0)),-length*.5,length*.5)

## Exact analytic primitive descriptors taken from the same generated
## component art. Visual decorations and lighting are not solid geometry.
static func _electrical_meshes(node: Node3D,transform: Transform3D,out: Array) -> void:
	if str(node.name)=="OpticalHalo":return
	if node is MeshInstance3D and node.mesh!=null:
		var mesh: Mesh=node.mesh
		var local: Array=[]
		if mesh is BoxMesh:local.append(_box(mesh.size))
		elif mesh is CylinderMesh:
			# Circular cylinders remain analytical. A tapered cylinder is
			# bounded by an inexpensive 16-sided convex frustum.
			var top: float=mesh.top_radius;var bottom: float=mesh.bottom_radius
			if is_equal_approx(top,bottom):local.append(_cylinder(top,mesh.height))
			else:
				var vertices:=PackedVector3Array()
				var normals: Array[Vector3]=[Vector3.UP]
				var edges: Array[Vector3]=[]
				var half:=Vector3(maxf(top,bottom),mesh.height*.5,maxf(top,bottom))
				for i in 16:
					var angle:=TAU*float(i)/16.0;var next:=TAU*float(i+1)/16.0
					var low:=_polar(bottom,angle);var high:=_polar(top,angle);var next_low:=_polar(bottom,next)
					vertices.append(Vector3(low.x,-half.y,low.y));vertices.append(Vector3(high.x,half.y,high.y))
					var along:=Vector3(next_low.x-low.x,0,next_low.y-low.y)
					var slope:=Vector3(high.x-low.x,2.0*half.y,high.y-low.y)
					_unique(edges,along);_unique(edges,slope);_unique(normals,along.cross(slope))
				local.append({"center":Vector3.ZERO,"basis":Basis.IDENTITY,"half":half,"round":false,"vertices":vertices,"normals":normals,"edges":edges})
		elif mesh is SphereMesh:local.append({"center":Vector3.ZERO,"basis":Basis.IDENTITY,"half":Vector3(mesh.radius,mesh.height*.5,mesh.radius),"round":false,"sphere":true})
		elif mesh is TorusMesh:
			# Hollow winding envelope, rather than filling its central hole.
			var tube: float=(mesh.outer_radius-mesh.inner_radius)*.5
			_ring(local,mesh.outer_radius,mesh.inner_radius,-tube,tube,1.0,16)
		elif mesh is ArrayMesh:
			var bounds:=mesh.get_aabb()
			if bounds.size.length_squared()>1e-12:local.append(_box(bounds.size,bounds.get_center()))
		for shape in local:out.append(_transformed(shape,transform))
	for child in node.get_children():
		if child is Node3D and not child is Label3D:_electrical_meshes(child,transform*child.transform,out)

static func _electrical(part: Dictionary,out: Array) -> void:
	var art:=ElectricalArt.create(part,{})
	_electrical_meshes(art,Transform3D.IDENTITY,out)
	art.free()
	var model:=Electrical.entry(part)
	var kind:=str(model.get("kind",""))
	var family:=str(model.get("worker_model",kind)) if kind=="worker_model" else kind
	if family in ["spi_display","seven_segment","io_graphic","hd44780","hd44780_20x4","ssd1306","ili9341","xpt2046","ws2812","io_pixels","io_bar","io_matrix","io_keypad"]:
		var size:=Electrical._vector(part.dimensions)
		out.append(_box(size*Vector3(.84,.10,.78),Vector3(0,size.y*.34,0)))

static func has_detail(part: Dictionary) -> bool:
	return part.type in ["crankshaft","rack","spur_gear","helical_gear","bevel_gear","worm","worm_wheel","internal_gear","face_gear","hinge","solenoid","contact","piston","hydraulic_cylinder","pneumatic_cylinder"] or (part.type=="electrical" and not str(part.get("parameters",{}).get("catalog_id","")).begins_with("ic:")) or (part.type in ["shaft","rotor","bearing","coil","commutator","pulley","sprocket","attachment_hook","linear_carriage"] and float(part.get("parameters",{}).get("bore",0.0))>0.0)

static func local_shapes(part: Dictionary) -> Array:
	var p: Dictionary=part.get("parameters",{})
	var key:=str(part.type)
	if part.type=="electrical":key+="|"+str(p.get("catalog_id",""))+"|"+str(part.dimensions)
	for field in ["height","module","teeth","face_width","pressure_angle","helix_angle","handedness","cone_angle","bore","radius","length","pitch_diameter","starts","crank_throw","crank_phase"]:
		if p.has(field):key+="|"+str(p[field])
	if _cache.has(key):return _cache[key]
	var out: Array=[]
	if part.type=="rack":_rack(part,out)
	elif part.type in ["spur_gear","helical_gear","bevel_gear","worm_wheel","internal_gear","face_gear"]:_gear(part,out)
	elif part.type=="worm":_worm(part,out)
	elif part.type=="electrical" and has_detail(part):_electrical(part,out)
	elif has_detail(part):_mechanical(part,out)
	_cache[key]=out;_order.append(key)
	if _order.size()>MAX_CACHE:_cache.erase(_order.pop_front())
	return out
