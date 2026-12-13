extends RefCounted
## Two instanced meshes for all liquid parcels; no per-particle nodes.
var instances: Dictionary={}

func update(parent: Node3D,data: Dictionary) -> void:
	if not is_instance_valid(parent):return
	for id in ["1","2"]:
		var row: PackedFloat32Array=data.get(id,PackedFloat32Array())
		var count:=mini(256,int(row.size()/4))
		var node: MultiMeshInstance3D=instances.get(id)
		if not is_instance_valid(node):
			if count==0:continue
			node=MultiMeshInstance3D.new();parent.add_child(node);instances[id]=node
			var mesh:=SphereMesh.new();mesh.radius=1.0;mesh.height=2.0;mesh.radial_segments=8;mesh.rings=4
			var material:=StandardMaterial3D.new();material.albedo_color=Color("48a7db") if id=="1" else Color("ac883b");material.roughness=.19
			mesh.material=material
			var multimesh:=MultiMesh.new();multimesh.transform_format=MultiMesh.TRANSFORM_3D;multimesh.mesh=mesh;multimesh.instance_count=256
			node.multimesh=multimesh
		node.visible=count>0
		node.multimesh.visible_instance_count=count
		for i in count:
			var scale:=maxf(.001,float(row[i*4+3]))
			var position:=Vector3(row[i*4],row[i*4+1],row[i*4+2])
			node.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale),position))
