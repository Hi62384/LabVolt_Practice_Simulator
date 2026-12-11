extends RefCounted
## Shared runtime geometry for a rectangular beam. Its mounted end stays put,
## its centerline follows a cubic cantilever curve, and axial extension
## follows the same strain used by the material solver.
const SEGMENTS:=12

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

static func mesh(size: Vector3,data: Dictionary) -> ArrayMesh:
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
