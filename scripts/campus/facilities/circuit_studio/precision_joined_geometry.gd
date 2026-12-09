extends RefCounted
## Rigid structural unions preserve each constituent's local geometry/material.
## Coplanar internal contact patches are subtracted before triangulation, so a
## partial or rotated face contact produces no hidden overlapping solid faces.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const EPS:=0.0000005

static func _clip_half(polygon: PackedVector2Array,a: Vector2,b: Vector2,inside: bool) -> PackedVector2Array:
	var output:=PackedVector2Array()
	if polygon.is_empty():return output
	var edge:=b-a
	var length:=edge.length()
	if length<1e-12:return polygon
	for i in polygon.size():
		var current:=polygon[i]
		var next:=polygon[(i+1)%polygon.size()]
		# Compare signed distance in metres, not area. An unnormalized cross
		# product makes the same tolerance swallow submillimetre face edges.
		var dc:=edge.cross(current-a)/length
		var dn:=edge.cross(next-a)/length
		var keep_current: bool=dc>=-EPS if inside else dc<=EPS
		var keep_next: bool=dn>=-EPS if inside else dn<=EPS
		if keep_current:output.append(current)
		if keep_current!=keep_next and absf(dc-dn)>1e-12:output.append(current.lerp(next,clampf(dc/(dc-dn),0,1)))
	return output

static func _subtract(subject: PackedVector2Array,clip: PackedVector2Array) -> Array:
	var out: Array=[]
	var remaining:=subject
	var boundary:=clip
	if Geometry2D.is_polygon_clockwise(boundary):boundary.reverse()
	for i in boundary.size():
		var outside:=_clip_half(remaining,boundary[i],boundary[(i+1)%boundary.size()],false)
		if outside.size()>=3:out.append(outside)
		remaining=_clip_half(remaining,boundary[i],boundary[(i+1)%boundary.size()],true)
		if remaining.size()<3:break
	return out

static func mesh(part: Dictionary,neighbors: Array) -> ArrayMesh:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var half:=P.dimensions(part)*.5
	var transform:=P.pose(part)
	var inverse:=transform.affine_inverse()
	for axis in 3:
		for sign_value in [-1.0,1.0]:
			var u: Vector3=P.AXES[(axis+1)%3]
			var v: Vector3=P.AXES[(axis+2)%3]*sign_value
			var normal: Vector3=P.AXES[axis]*sign_value
			var origin:=normal*half[axis]
			var hu:=half[(axis+1)%3]
			var hv:=half[(axis+2)%3]
			var polygons: Array=[PackedVector2Array([Vector2(-hu,-hv),Vector2(hu,-hv),Vector2(hu,hv),Vector2(-hu,hv)])]
			var face:=axis*2+(1 if sign_value>0 else 0)
			for other in neighbors:
				if other.id==part.id:continue
				var contact:=P.face_contact(part,other)
				if contact.is_empty() or int(contact.a_face)!=face:continue
				var other_face:=int(contact.b_face)
				var other_axis:=int(other_face/2)
				var other_normal:=P.AXES[other_axis]*(1.0 if other_face%2 else -1.0)
				var other_half:=P.dimensions(other)*.5
				var other_origin:=other_normal*other_half[other_axis]
				var other_u:=P.AXES[(other_axis+1)%3]*other_half[(other_axis+1)%3]
				var other_v:=P.AXES[(other_axis+2)%3]*other_half[(other_axis+2)%3]
				var clip:=PackedVector2Array()
				for corner in [other_origin-other_u-other_v,other_origin+other_u-other_v,other_origin+other_u+other_v,other_origin-other_u+other_v]:
					var point: Vector3=inverse*P.pose(other)*corner-origin
					clip.append(Vector2(point.dot(u),point.dot(v)))
				var cut: Array=[]
				for polygon in polygons:cut.append_array(_subtract(polygon,clip))
				polygons=cut
			for polygon in polygons:
				if polygon.size()<3:continue
				for i in range(1,polygon.size()-1):
					if absf((polygon[i]-polygon[0]).cross(polygon[i+1]-polygon[0]))<1e-14:continue
					# Godot uses clockwise front faces when viewed from outside.
					for index in [0,i+1,i]:
						var point: Vector2=polygon[index]
						vertices.append(origin+u*point.x+v*point.y)
						normals.append(normal)
	var result:=ArrayMesh.new()
	if vertices.is_empty():return result
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result
