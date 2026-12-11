extends RefCounted
## Shared runtime geometry for a rectangular beam. Its mounted end stays put,
## its centerline follows a cubic cantilever curve, and axial extension
## follows the same strain used by the material solver.
const SEGMENTS:=12
const Solid=preload("res://scripts/campus/facilities/circuit_studio/precision_solid_fem.gd")

static func direction(data: Dictionary) -> Vector3:
	var n:=Vector3.ZERO
	n[int(data.axis)]=float(data.sign)
	return n

static func tip(data: Dictionary) -> Vector3:
	var v: Array=data.get("tip",[0.0,0.0,0.0])
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

static func frame(size: Vector3,data: Dictionary,t: float) -> Transform3D:
	var n:=direction(data)
	var length:=size[int(data.axis)]
	var bend:=tip(data)
	var extension:=float(data.get("extension",0.0))
	var u:=clampf(t,0.0,1.0)
	var f:=u*u*(3.0-u)*.5
	var slope:=bend*(3.0*u-1.5*u*u)/maxf(.000001,length+extension)
	var basis:=Basis(Quaternion(n,(n+slope).normalized()))
	return Transform3D(basis,n*(-length*.5+(length+extension)*u)+bend*f)

static func sections(size: Vector3,data: Dictionary) -> Array:
	var out: Array=[]
	var axis:=int(data.axis)
	for i in SEGMENTS:
		var a:=frame(size,data,float(i)/SEGMENTS)
		var b:=frame(size,data,float(i+1)/SEGMENTS)
		var n:=direction(data)
		var delta:=b.origin-a.origin
		var basis:=Basis(Quaternion(n,delta.normalized()))
		var d:=size
		d[axis]=maxf(.000001,delta.length())
		out.append({"pose":Transform3D(basis,(a.origin+b.origin)*.5),"half":d*.5})
	return out

static func solid_points(size: Vector3,data: Dictionary) -> PackedVector3Array:
	var points:=Solid.grid_points(size)
	var offsets: Array=data.get("nodes",[])
	if offsets.size()!=points.size():return points
	for i in points.size():
		var u: Array=offsets[i]
		points[i]+=Vector3(float(u[0]),float(u[1]),float(u[2]))
	return points

static func solid_offset(size: Vector3,data: Dictionary,point: Vector3) -> Vector3:
	var t: Vector3=((point/size+Vector3.ONE*.5)*float(Solid.CELLS)).clamp(Vector3.ZERO,Vector3.ONE*float(Solid.CELLS))
	var cell:=Vector3i(mini(Solid.CELLS-1,floori(t.x)),mini(Solid.CELLS-1,floori(t.y)),mini(Solid.CELLS-1,floori(t.z)))
	t-=Vector3(cell)
	var out:=Vector3.ZERO
	for bit in 8:
		var id:=Solid.index(cell.x+(bit&1),cell.y+((bit>>1)&1),cell.z+((bit>>2)&1))
		var raw: Array=data.nodes[id]
		var weight: float=(t.x if bit&1 else 1.0-t.x)*(t.y if bit&2 else 1.0-t.y)*(t.z if bit&4 else 1.0-t.z)
		out+=Vector3(float(raw[0]),float(raw[1]),float(raw[2]))*weight
	return out

static func _solid_mesh(size: Vector3,data: Dictionary) -> ArrayMesh:
	var points:=solid_points(size,data)
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for axis in 3:
		var u:=(axis+1)%3;var v:=(axis+2)%3
		for side in [0,Solid.CELLS]:
			for i in Solid.CELLS:
				for j in Solid.CELLS:
					var face:=PackedVector3Array()
					for corner in [[0,0],[1,0],[1,1],[0,1]]:
						var grid:=Vector3i.ZERO;grid[axis]=side;grid[u]=i+corner[0];grid[v]=j+corner[1]
						face.append(points[Solid.index(grid.x,grid.y,grid.z)])
					# Godot front faces wind clockwise viewed from outside.
					_quad(surface,face[0],face[1],face[2],face[3],side!=0)
	surface.generate_normals()
	return surface.commit()

static func mesh(size: Vector3,data: Dictionary) -> ArrayMesh:
	if data.get("mode","")=="solid":return _solid_mesh(size,data)
	var axis:=int(data.axis)
	var u:=(axis+1)%3
	var v:=(axis+2)%3
	var ring: Array=[]
	for i in SEGMENTS+1:
		var t:=frame(size,data,float(i)/SEGMENTS)
		var points:=PackedVector3Array()
		for corner in [[-1,-1],[1,-1],[1,1],[-1,1]]:
			var local:=Vector3.ZERO
			local[u]=float(corner[0])*size[u]*.5;local[v]=float(corner[1])*size[v]*.5
			points.append(t*local)
		ring.append(points)
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in SEGMENTS:
		for j in 4:
			var k:=(j+1)%4
			_quad(surface,ring[i][j],ring[i+1][j],ring[i+1][k],ring[i][k],float(data.sign)<0.0)
	_quad(surface,ring[0][0],ring[0][1],ring[0][2],ring[0][3],float(data.sign)<0.0)
	_quad(surface,ring[SEGMENTS][3],ring[SEGMENTS][2],ring[SEGMENTS][1],ring[SEGMENTS][0],float(data.sign)<0.0)
	surface.generate_normals()
	return surface.commit()

static func _quad(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,reverse: bool) -> void:
	for point in ([a,c,b,a,d,c] if reverse else [a,b,c,a,c,d]):surface.add_vertex(point)
