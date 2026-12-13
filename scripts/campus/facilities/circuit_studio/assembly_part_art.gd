extends RefCounted
## Visual-only assembly detail. Collision and authoritative motion remain unchanged.

static func _add_detail(parent: Node3D,mesh: Mesh,color: Color,at: Vector3) -> void:
	var detail:=MeshInstance3D.new();detail.mesh=mesh;detail.position=at
	var material:=StandardMaterial3D.new();material.albedo_color=color;detail.material_override=material
	parent.add_child(detail)

static func add_details(parent: Node3D,kind: String) -> void:
	if kind in ["dc_motor","wheel"]:
		var hub:=CylinderMesh.new();hub.top_radius=.048 if kind=="wheel" else .025;hub.bottom_radius=hub.top_radius;hub.height=.105 if kind=="wheel" else .26
		_add_detail(parent,hub,Color("a4b6be"),Vector3.ZERO)
		if kind=="wheel":
			# Asymmetric marker on each face makes rotation visible.
			for y in [-.048,.048]:
				var spoke:=BoxMesh.new();spoke.size=Vector3(.085,.008,.019)
				_add_detail(parent,spoke,Color("b8c9cd"),Vector3(.073,y,0))
	elif kind=="battery":
		for x in [-.075,.075]:
			var terminal:=CylinderMesh.new();terminal.top_radius=.025;terminal.bottom_radius=.025;terminal.height=.018
			_add_detail(parent,terminal,Color("d9d6b8") if x<0 else Color("8d5347"),Vector3(x,.065,0))
	elif kind=="switch":
		var cap:=BoxMesh.new();cap.size=Vector3(.11,.05,.11)
		_add_detail(parent,cap,Color("d57560"),Vector3(0,.085,0))
	elif kind=="pcb":
		var chip:=BoxMesh.new();chip.size=Vector3(.09,.035,.1)
		_add_detail(parent,chip,Color("283940"),Vector3(0,.078,0))
	elif kind=="servo":
		var horn:=BoxMesh.new();horn.size=Vector3(.16,.025,.055)
		_add_detail(parent,horn,Color("a4b6be"),Vector3(0,.115,0))
	elif kind=="hinge":
		var pivot:=CylinderMesh.new();pivot.top_radius=.038;pivot.bottom_radius=.038;pivot.height=.23
		_add_detail(parent,pivot,Color("b4babe"),Vector3.ZERO)

