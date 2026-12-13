extends RefCounted
## Bounded static geometry; frame updates need no remeshing.
const Spec=preload("res://scripts/procedural_animation/spatial_document.gd")
const Formula=preload("res://scripts/procedural_animation/formula.gd")

## All instances own their material, transform and morph weight. Static
## meshes are immutable resources shared across views and recompiled
## layouts. Exact geometry fields (not names, tracks or display framing)
## key a bounded LRU; changing a label does not regenerate a mesh.
const MESH_CACHE_BYTES:=12*1024*1024
static var mesh_cache: Dictionary={}
static var mesh_order: Array[String]=[]
static var mesh_bytes:=0

static func primitive(node: Dictionary,compiled: Dictionary) -> Mesh:
	var shape: Dictionary={"type":node.type}
	for key in ["radius","inner_radius","angle_start","angle_span","segments","caps","profile","outline","taper","vertices","triangles","morph_vertices","morph_path","surface","morph_surface"]:
		if node.has(key):shape[key]=node[key]
	if node.type=="tube":shape.path=compiled.paths[node.id]
	var key:=JSON.stringify([1,shape]).sha256_text()
	if mesh_cache.has(key):
		mesh_order.erase(key);mesh_order.append(key)
		return mesh_cache[key].mesh
	var built:=_primitive(node,compiled)
	if built==null:return null
	var bytes:=0
	for index in built.get_surface_count():
		# Mesh.surface_get_arrays is implemented by both PrimitiveMesh and
		# ArrayMesh. The length-only methods belong to ArrayMesh alone.
		var arrays: Array=built.surface_get_arrays(index)
		if arrays.size()!=Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_VERTEX]==null:continue
		var vertex_count: int=arrays[Mesh.ARRAY_VERTEX].size()
		var index_count: int=arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else 0
		bytes+=vertex_count*64+index_count*4
		if node.has("morph_vertices") or node.has("morph_path") or node.has("morph_surface"):bytes+=vertex_count*32
	if bytes>0 and bytes<=MESH_CACHE_BYTES:
		while not mesh_order.is_empty() and (mesh_order.size()>=48 or mesh_bytes+bytes>MESH_CACHE_BYTES):
			var old: String=mesh_order.pop_front()
			mesh_bytes-=int(mesh_cache[old].bytes);mesh_cache.erase(old)
		mesh_order.append(key);mesh_cache[key]={"mesh":built,"bytes":bytes};mesh_bytes+=bytes
	return built

static func _primitive(node: Dictionary,compiled: Dictionary) -> Mesh:
	match str(node.type):
		"box":return BoxMesh.new()
		"sphere":
			var mesh:=SphereMesh.new();mesh.radius=.5;mesh.height=1.;mesh.radial_segments=24;mesh.rings=12
			return mesh
		"cylinder","cone":
			var mesh:=CylinderMesh.new();mesh.height=1.;mesh.bottom_radius=.5;mesh.top_radius=0. if node.type=="cone" else .5;mesh.radial_segments=24;mesh.rings=1
			return mesh
		"torus":
			var mesh:=TorusMesh.new();mesh.inner_radius=.28;mesh.outer_radius=.5;mesh.rings=24;mesh.ring_segments=12
			return mesh
		"shell":return shell(node)
		"vector":return lathe([[.07,0.],[.07,.7],[.19,.7],[0.,1.]],24)
		"tube":
			var radius:=float(node.get("radius",.12))
			if node.has("morph_path"):
				var first:=tube(compiled.paths[node.id],radius)
				var last:=tube(node.morph_path,radius)
				if first.get_surface_count()!=1 or last.get_surface_count()!=1:return null
				var base: Array=first.surface_get_arrays(0)
				var target: Array=last.surface_get_arrays(0)
				if base[Mesh.ARRAY_VERTEX].size()!=target[Mesh.ARRAY_VERTEX].size():return null
				var blend:=ArrayMesh.new()
				blend.add_blend_shape("deform");blend.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
				blend.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,base,[target])
				return blend
			return tube(compiled.paths[node.id],radius)
		"lathe":return lathe(node.profile,32)
		"extrusion":return extrusion(node.outline,float(node.get("taper",1.)))
		"mesh":
			if node.has("morph_vertices"):return morph_mesh(node)
			var tool:=builder()
			for face in node.triangles:triangle(tool,Spec.v3(node.vertices[int(face[0])]),Spec.v3(node.vertices[int(face[1])]),Spec.v3(node.vertices[int(face[2])]))
			return finish(tool)
		"surface":
			if node.has("morph_surface"):return morph_surface(compiled.surface_morphs[node.id])
			return surface(node.surface,compiled.surfaces[node.id])
	return null

static func _grid_arrays(points: PackedVector3Array,faces: Array) -> Array:
	var tool:=builder()
	for face in faces:triangle(tool,points[face[0]],points[face[1]],points[face[2]])
	tool.generate_normals()
	return tool.commit_to_arrays()

static func morph_surface(data: Dictionary) -> ArrayMesh:
	var mesh:=ArrayMesh.new()
	mesh.add_blend_shape("deform")
	mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_grid_arrays(data.base,data.faces),[_grid_arrays(data.target,data.faces)])
	return mesh

static func _mesh_arrays(vertices: Array,faces: Array) -> Array:
	var tool:=builder()
	for face in faces:triangle(tool,Spec.v3(vertices[int(face[0])]),Spec.v3(vertices[int(face[1])]),Spec.v3(vertices[int(face[2])]))
	tool.generate_normals()
	return tool.commit_to_arrays()

static func morph_mesh(node: Dictionary) -> ArrayMesh:
	var mesh:=ArrayMesh.new()
	mesh.add_blend_shape("deform")
	mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var base:=_mesh_arrays(node.vertices,node.triangles)
	var target:=_mesh_arrays(node.morph_vertices,node.triangles)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,base,[target])
	return mesh

static func builder() -> SurfaceTool:
	var tool:=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

static func triangle(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3) -> void:
	if (b-a).cross(c-a).length_squared()<.000000000001:return
	tool.add_vertex(a);tool.add_vertex(b);tool.add_vertex(c)

static func quad(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	triangle(tool,a,b,c);triangle(tool,a,c,d)

static func finish(tool: SurfaceTool) -> ArrayMesh:
	# Return a safe empty mesh if a finite parametric surface degenerates.
	var arrays:=tool.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX]==null or arrays[Mesh.ARRAY_VERTEX].is_empty():return ArrayMesh.new()
	tool.generate_normals()
	return tool.commit()

static func lathe(profile: Array,segments: int) -> ArrayMesh:
	var tool:=builder()
	for i in range(1,profile.size()):
		var a:=Spec.v2(profile[i-1]);var b:=Spec.v2(profile[i])
		for j in segments:
			var angle:=TAU*float(j)/float(segments)
			var next:=TAU*float(j+1)/float(segments)
			quad(tool,Vector3(cos(angle)*a.x,a.y,sin(angle)*a.x),Vector3(cos(next)*a.x,a.y,sin(next)*a.x),Vector3(cos(next)*b.x,b.y,sin(next)*b.x),Vector3(cos(angle)*b.x,b.y,sin(angle)*b.x))
	for end_index in [0,profile.size()-1]:
		var point:=Spec.v2(profile[end_index])
		if point.x<=0.:continue
		for j in segments:
			var a:=TAU*float(j)/float(segments);var b:=TAU*float(j+1)/float(segments)
			var first:=Vector3(cos(a)*point.x,point.y,sin(a)*point.x)
			var second:=Vector3(cos(b)*point.x,point.y,sin(b)*point.x)
			if end_index==0:triangle(tool,Vector3(0.,point.y,0.),second,first)
			else:triangle(tool,Vector3(0.,point.y,0.),first,second)
	return finish(tool)

## Closed annular walls with an optional open sector. Unlike a clipped solid
## cylinder, the bore and wall thickness remain visible at the cutaway edges.
static func shell(node: Dictionary) -> ArrayMesh:
	var tool:=builder()
	var inner:=float(node.get("inner_radius",.4))
	var start:=deg_to_rad(float(node.get("angle_start",0.)))
	var span:=deg_to_rad(float(node.get("angle_span",360.)))
	var segments:=int(node.get("segments",32))
	for index in segments:
		var angle:=start+span*float(index)/segments
		var next:=start+span*float(index+1)/segments
		var a:=Vector3(cos(angle)*.5,-.5,sin(angle)*.5)
		var b:=Vector3(cos(next)*.5,-.5,sin(next)*.5)
		var c:=Vector3(cos(angle)*inner,-.5,sin(angle)*inner)
		var d:=Vector3(cos(next)*inner,-.5,sin(next)*inner)
		quad(tool,a,b,b+Vector3.UP,a+Vector3.UP)
		if inner>0.:quad(tool,d,c,c+Vector3.UP,d+Vector3.UP)
		quad(tool,b,a,c,d)
		quad(tool,a+Vector3.UP,b+Vector3.UP,d+Vector3.UP,c+Vector3.UP)
	if span<TAU-.00001 and node.get("caps",true):
		for angle in [start,start+span]:
			var outer:=Vector3(cos(angle)*.5,-.5,sin(angle)*.5)
			var bore:=Vector3(cos(angle)*inner,-.5,sin(angle)*inner)
			if angle==start:quad(tool,outer,outer+Vector3.UP,bore+Vector3.UP,bore)
			else:quad(tool,bore,bore+Vector3.UP,outer+Vector3.UP,outer)
	return finish(tool)

static func extrusion(raw: Array,taper: float=1.) -> ArrayMesh:
	var outline:=PackedVector2Array()
	for point in raw:outline.append(Spec.v2(point))
	if Geometry2D.is_polygon_clockwise(outline):outline.reverse()
	var indices:=Geometry2D.triangulate_polygon(outline)
	var tool:=builder()
	for i in range(0,indices.size(),3):
		var a:=outline[indices[i]];var b:=outline[indices[i+1]];var c:=outline[indices[i+2]]
		triangle(tool,Vector3(a.x,a.y,-.5),Vector3(b.x,b.y,-.5),Vector3(c.x,c.y,-.5))
		triangle(tool,Vector3(c.x*taper,c.y*taper,.5),Vector3(b.x*taper,b.y*taper,.5),Vector3(a.x*taper,a.y*taper,.5))
	for i in outline.size():
		var a:=outline[i];var b:=outline[(i+1)%outline.size()]
		quad(tool,Vector3(a.x,a.y,-.5),Vector3(a.x*taper,a.y*taper,.5),Vector3(b.x*taper,b.y*taper,.5),Vector3(b.x,b.y,-.5))
	return finish(tool)

static func tube(raw: Array,radius: float) -> ArrayMesh:
	var points: Array[Vector3]=[]
	for point in raw:points.append(Spec.v3(point))
	var rings: Array[PackedVector3Array]=[]
	var normal:=Vector3.ZERO
	const SEGMENTS:=16
	for i in points.size():
		var tangent: Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(0,i-1)]).normalized()
		if tangent.length_squared()<.001:tangent=(points[mini(i+1,points.size()-1)]-points[i]).normalized()
		normal=(normal-tangent*tangent.dot(normal)).normalized()
		if normal.length_squared()<.001:normal=tangent.cross(Vector3.UP if absf(tangent.y)<.9 else Vector3.RIGHT).normalized()
		var binormal:=tangent.cross(normal).normalized()
		var ring:=PackedVector3Array()
		for j in SEGMENTS:
			var angle:=TAU*float(j)/SEGMENTS
			ring.append(points[i]+radius*(cos(angle)*normal+sin(angle)*binormal))
		rings.append(ring)
	var tool:=builder()
	for i in range(1,rings.size()):
		for j in SEGMENTS:
			var k: int=(j+1)%SEGMENTS
			quad(tool,rings[i-1][j],rings[i-1][k],rings[i][k],rings[i][j])
	for j in SEGMENTS:
		var k: int=(j+1)%SEGMENTS
		triangle(tool,points[0],rings[0][k],rings[0][j])
		triangle(tool,points[-1],rings[-1][j],rings[-1][k])
	return finish(tool)

static func surface(spec: Dictionary,axes: Array) -> ArrayMesh:
	var resolution: Array=spec.get("resolution",[16,16])
	var nu:=int(resolution[0]);var nv:=int(resolution[1])
	var points:=PackedVector3Array()
	for i in range(nu+1):
		for j in range(nv+1):
			var inputs: Array=[lerpf(float(spec.u[0]),float(spec.u[1]),float(i)/nu),lerpf(float(spec.v[0]),float(spec.v[1]),float(j)/nv),PI,TAU]
			points.append(Vector3(clampf(Formula.value(axes[0],inputs,0.),-100.,100.),clampf(Formula.value(axes[1],inputs,0.),-100.,100.),clampf(Formula.value(axes[2],inputs,0.),-100.,100.)))
	var tool:=builder()
	for i in nu:
		for j in nv:
			var index:=i*(nv+1)+j
			quad(tool,points[index],points[index+nv+1],points[index+nv+2],points[index+1])
	return finish(tool)

static func compile_path(raw: Array) -> Dictionary:
	return Spec.path_metrics(raw)

static func sample_path(path: Dictionary,fraction: float) -> Vector3:
	return Spec.path_point(path,fraction)
