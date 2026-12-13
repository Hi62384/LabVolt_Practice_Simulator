extends RefCounted
const RopeRoute=preload("res://scripts/campus/facilities/circuit_studio/precision_rope_route.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Fluid=preload("res://scripts/campus/facilities/circuit_studio/precision_fluid.gd")
## Cached flexible drive rendering: two straight tangent spans and circular wraps.
static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]),float(a[1]),float(a[2]))

static func path(a: Dictionary,b: Dictionary,kind: String) -> Array[Vector3]:
	var ca:=_v(a.position);var cb:=_v(b.position)
	var axis:=Basis.from_euler(_v(a.rotation)*PI/180.0).y
	var displacement:=cb-ca
	var distance:=displacement.length()
	if distance<1e-6:return []
	if kind=="spring":
		var direction:=displacement.normalized()
		var right:=direction.cross(Vector3.FORWARD if absf(direction.z)<.9 else Vector3.RIGHT).normalized()
		var up:=direction.cross(right)
		var spring_points: Array[Vector3]=[ca]
		for i in range(1,48):
			var t:=float(i)/48.0
			var envelope:=sin(PI*t)
			spring_points.append(ca.lerp(cb,t)+(.004*envelope)*(right*cos(TAU*t*6.0)+up*sin(TAU*t*6.0)))
		spring_points.append(cb)
		return spring_points
	if kind=="rope":
		var rope_points: Array[Vector3]=[]
		var rest:=float(a.parameters.get("link_length",0.0))
		var slack:=maxf(0.0,rest-distance)
		for i in range(9):
			var t:=float(i)/8.0
			rope_points.append(ca.lerp(cb,t)+Vector3.DOWN*minf(distance*.5,sqrt(slack*distance*.5))*sin(PI*t))
		return rope_points
	if kind in ["fluid","fuel_feed","turbine_out"]:
		return [Fluid.port_position(a,true),Fluid.port_position(b,false)]
	if kind=="crank":
		var basis:=Basis.from_euler(_v(a.rotation)*PI/180.0)
		var cylinder_basis:=Basis.from_euler(_v(b.rotation)*PI/180.0)
		var phase:=deg_to_rad(float(a.parameters.get("crank_phase",0.0)))
		var pin:=ca+basis.y*float(a.parameters.length)*.35+basis*Basis(Vector3.UP,phase)*Vector3.RIGHT*float(a.parameters.crank_throw)
		var initial:=Mechanics.crank_kinematics(phase,float(a.parameters.crank_throw),float(a.parameters.rod_length)).x
		var cap:=cb+cylinder_basis.y*(float(b.parameters.length)*.5+float(b.get("actuator_displacement",initial)))
		return [pin,cap]
	if kind not in ["belt","chain"]:return [ca,cb]
	var ra:=float(a.parameters.radius)*(.84 if kind=="belt" else 1.0);var rb:=float(b.parameters.radius)*(.84 if kind=="belt" else 1.0)
	if distance<=ra+rb:return []
	var direction:=displacement.normalized()
	var side:=axis.cross(direction).normalized()
	if side.length_squared()<.5:return []
	var angle:=acos(clampf((ra-rb)/distance,-.99,.99))
	var top:=direction*cos(angle)+side*sin(angle)
	var bottom:=direction*cos(angle)-side*sin(angle)
	var points: Array[Vector3]=[ca+ra*top,cb+rb*top]
	for i in range(1,13):
		var theta:=lerpf(angle,-angle,float(i)/12.0)
		points.append(cb+rb*(direction*cos(theta)+side*sin(theta)))
	points.append(ca+ra*bottom)
	for i in range(1,13):
		var theta:=lerpf(-angle,angle-TAU,float(i)/12.0)
		points.append(ca+ra*(direction*cos(theta)+side*sin(theta)))
	return points

static func sync(parent: Node3D,holders: Dictionary,parts: Array,joints: Array,measurements: Dictionary={}) -> void:
	var lookup: Dictionary={}
	var retained: Dictionary={}
	for part in parts:lookup[part.id]=part
	var guides: Dictionary={}
	for joint in joints:
		if joint.kind=="rope_guide" and lookup.has(joint.b):
			if not guides.has(joint.a):guides[joint.a]=[]
			guides[joint.a].append(RopeRoute.guide(lookup[joint.b]))
	for joint in joints:
		var kind:=str(joint.kind)
		if kind not in ["belt","chain","rope","spring","damper","fluid","fuel_feed","turbine_out","crank","intake_cam","exhaust_cam","fuel_cam","spark"] or not lookup.has(joint.a) or not lookup.has(joint.b):continue
		var id:=kind+":"+str(joint.a)+":"+str(joint.b)
		var reading: Dictionary=measurements.get(joint.a,{}).get("link_states",{}).get(id,{})
		var drive: Dictionary=measurements.get(joint.a,{}).get("drive_states",{}).get(id,{})
		if (reading.get("broken",false) and kind!="rope") or drive.get("broken",false):continue
		# Unchanged routes need no new pulley tangents or segment transforms.
		var source: Dictionary=lookup[joint.a];var target: Dictionary=lookup[joint.b]
		var signature: Array=[source.position,target.position,source.rotation,target.rotation,source.parameters,target.parameters,source.get("actuator_displacement",null),target.get("actuator_displacement",null),guides.get(joint.a,[]),reading.get("signs",[]),drive.get("status",""),reading.get("points",[]),reading.get("broken",false)]
		var cached: Node3D=holders.get(id)
		if is_instance_valid(cached) and cached.get_meta("route_signature",[])==signature:
			retained[id]=true;continue
		var points:=path(source,target,kind)
		if kind=="rope" and reading.get("points",[]).size()>1:
			points.assign(reading.points.map(func(point):return _v(point)))
		elif kind=="rope" and guides.has(joint.a):
			var route:=RopeRoute.solve(_v(lookup[joint.a].position),_v(lookup[joint.b].position),guides[joint.a],reading.get("signs",[]))
			if route.is_empty():continue
			points.assign(route.points)
		if kind=="rope" and reading.get("points",[]).is_empty():
			points.assign(RopeRoute.slack_points(points,float(source.parameters.get("link_length",0.0))))
		if points.size()<2:continue
		var broken_gap:=-1
		if kind=="rope" and reading.get("broken",false):
			# Keep both broken ends visible, rather than deleting the rope.
			var mid:=int(points.size()/2)-1
			var start: Vector3=points[mid];var end: Vector3=points[mid+1]
			points.insert(mid+1,start.lerp(end,.42))
			points.insert(mid+2,start.lerp(end,.58))
			broken_gap=mid+1
		retained[id]=true
		var root: Node3D=holders.get(id)
		if not is_instance_valid(root):
			root=Node3D.new();parent.add_child(root);holders[id]=root
		root.set_meta("route_signature",signature.duplicate(true))
		while root.get_child_count()>points.size()-1:
			var child:=root.get_child(root.get_child_count()-1)
			root.remove_child(child);child.queue_free()
		while root.get_child_count()<points.size()-1:
			var item:=MeshInstance3D.new()
			var mesh:=CylinderMesh.new();mesh.top_radius=1.0;mesh.bottom_radius=1.0;mesh.height=1.0;mesh.radial_segments=6
			item.mesh=mesh
			var mat:=StandardMaterial3D.new()
			mat.albedo_color=Color("aeb8c0") if kind=="chain" else Color("2c3134") if kind=="belt" else Color("55a5cf") if kind in ["fluid","turbine_out"] else Color("d4a34e") if kind=="fuel_feed" else Color("a98cc9") if kind in ["intake_cam","exhaust_cam","fuel_cam","spark"] else Color("b6a68a")
			mat.roughness=.77;mat.metallic=.7 if kind=="chain" else .05
			item.material_override=mat
			root.add_child(item)
		for i in range(points.size()-1):
			var item:=root.get_child(i) as MeshInstance3D
			var delta:=points[i+1]-points[i];var length:=delta.length()
			item.visible=length>1e-6 and i!=broken_gap
			if not item.visible:continue
			var direction:=delta/length
			var right:=direction.cross(Vector3.FORWARD if absf(direction.z)<.9 else Vector3.RIGHT).normalized()
			var radius: float=.0015 if kind=="chain" else .002
			if kind=="belt":
				var pulley_axis:=Basis.from_euler(_v(lookup[joint.a].rotation)*PI/180.0).y
				right=direction.cross(pulley_axis).normalized()
				var width:=minf(float(lookup[joint.a].parameters.length),float(lookup[joint.b].parameters.length))*.6
				item.transform=Transform3D(Basis(right*.0015,direction*length,right.cross(direction)*width*.5),(points[i]+points[i+1])*.5)
				var material:=item.material_override as StandardMaterial3D
				material.albedo_color=Color("835d32") if drive.get("status","")=="slipping" else Color("2c3134")
			else:item.transform=Transform3D(Basis(right*radius,direction*length,right.cross(direction)*radius),(points[i]+points[i+1])*.5)
	for id in holders.keys():
		if retained.has(id):continue
		var holder: Node3D=holders[id]
		parent.remove_child(holder);holder.queue_free();holders.erase(id)
