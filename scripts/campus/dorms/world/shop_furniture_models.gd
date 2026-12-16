extends RefCounted

static func build(sku: String) -> Node3D:
	var model := Node3D.new()
	match sku:
		"accent_rug":
			_box(model, Vector3(0, 0.012, 0), Vector3(0.99, 0.024, 1.79), Color("dcba91"))
			_box(model, Vector3(0, 0.024, 0), Vector3(0.86, 0.006, 1.63), Color("a25745"))
			for z in [-0.66, -0.51, 0.51, 0.66]:
				_box(model, Vector3(0, 0.028, z), Vector3(0.86, 0.003, 0.035), Color("df9f75"))
		"oak_end_table":
			var oak := Color("ba926a")
			_box(model, Vector3(0, 0.53, 0), Vector3(0.65, 0.06, 0.55), oak)
			_box(model, Vector3(0, 0.17, 0), Vector3(0.56, 0.035, 0.46), oak)
			for x in [-0.27, 0.27]:
				for z in [-0.22, 0.22]:
					_box(model, Vector3(x, 0.25, z), Vector3(0.05, 0.5, 0.05), Color("594436"))
		"reading_lamp":
			_round(model, 0.024, 0.048, 0.19, 0.21, Color("3a4443"))
			_round(model, 0.68, 1.3, 0.023, 0.023, Color("a78a56"))
			_round(model, 1.43, 0.24, 0.14, 0.23, Color("eee0bf"))
		"low_bookcase":
			var walnut := Color("79543c")
			_box(model, Vector3(0, 0.44, -0.18), Vector3(1.08, 0.84, 0.04), Color("4f382b"))
			for x in [-0.52, 0.52]:
				_box(model, Vector3(x, 0.44, 0), Vector3(0.06, 0.88, 0.4), walnut)
			for y in [0.08, 0.45, 0.855]:
				_box(model, Vector3(0, y, 0), Vector3(1.06, 0.05, 0.4), walnut)
	return model

static func _box(parent: Node3D, point: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(parent, mesh, point, color)

static func _round(parent: Node3D, y: float, height: float, top: float, bottom: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 24
	_add_mesh(parent, mesh, Vector3(0, y, 0), color)

static func _add_mesh(parent: Node3D, mesh: Mesh, point: Vector3, color: Color) -> void:
	var node := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	node.mesh = mesh
	node.material_override = material
	node.position = point
	parent.add_child(node)
