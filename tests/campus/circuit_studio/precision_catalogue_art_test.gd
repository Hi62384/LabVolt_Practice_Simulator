extends SceneTree
## Exercises every selectable physical package at three scales and an
## independent dimension change. Native runs also render catalogue pages.
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const A=preload("res://scripts/campus/facilities/circuit_studio/precision_component_art.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const G=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanical_geometry.gd")
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const T=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const S=preload("res://scripts/campus/facilities/circuit_studio/precision_subparts.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("_run")

func check(value: bool,context: String) -> void:
	checks+=1
	if not value:failures.append(context);printerr("FAIL: "+context)

func _local_mesh_bounds(node: Node3D,mesh_node: MeshInstance3D) -> AABB:
	var local:=Transform3D.IDENTITY
	var current: Node3D=mesh_node
	while current!=node:
		local=current.transform*local
		current=current.get_parent() as Node3D
		if current==null:return AABB()
	return local*mesh_node.mesh.get_aabb()

func inspect_art(part: Dictionary,node: Node3D,label: String) -> void:
	var meshes:=node.find_children("*","MeshInstance3D",true,false)
	check(not meshes.is_empty(),label+" has visible geometry")
	var combined:=AABB()
	var initialized:=false
	for item in meshes:
		var mesh_node:=item as MeshInstance3D
		if mesh_node.mesh==null:check(false,label+" null mesh");continue
		var bounds:=mesh_node.mesh.get_aabb()
		check(bounds.position.is_finite() and bounds.size.is_finite() and bounds.size.length_squared()>0.0,label+" finite mesh "+str(mesh_node.name))
		check(mesh_node.position.is_finite() and mesh_node.scale.is_finite() and mesh_node.scale.abs().length_squared()>0.0,label+" finite transform")
		var local:=_local_mesh_bounds(node,mesh_node)
		combined=combined.merge(local) if initialized else local
		initialized=true
	if initialized:
		var size:=P.dimensions(part)
		check(combined.position.y<=-size.y*.47 and combined.position.y>=-size.y*.58,label+" rest geometry meets mounting plane: "+str(combined.position.y)+" / "+str(size.y))
	if part.type=="electrical":
		for terminal in E.terminals(part):
			var pin:=node.get_node_or_null("Terminal_"+str(terminal.id)) as Node3D
			check(pin!=null and pin.position.distance_to(terminal.position)<.000001,label+" terminal "+str(terminal.id))
		if E.entry(part).get("kind","")=="LED":
			var lamp:=node.get_node_or_null("Lamp") as MeshInstance3D
			check(lamp!=null and lamp.scale.is_equal_approx(Vector3.ONE),label+" circular LED lens")

func _run() -> void:
	var rows: Array=[]
	var fingerprints: Dictionary={}
	for id in T.DATA:
		var image:=T.source_image(str(id))
		check(image!=null and not image.is_empty() and image.get_width()>=64 and image.get_height()>=64,"Material source "+str(id))
		if image!=null and not image.is_empty():
			var fingerprint:=image.get_data().hex_encode().sha256_text()
			check(not fingerprints.has(fingerprint),"Distinct texture "+str(id))
			fingerprints[fingerprint]=true
		check(T.swatch(str(id))!=null,"Material preview "+str(id))
		rows.append({"kind":"material","id":id,"name":str(T.info(id).name)})
	var catalogue:=E.catalogue()
	for entry in catalogue:
		var original:=E.make_part(str(entry.id))
		check(not original.is_empty(),"Catalogue identity "+str(entry.id))
		if original.is_empty():continue
		for factor in [.5,1.0,2.0]:
			var part:=P.scaled_part(original,float(factor))
			var art:=A.create(part)
			inspect_art(part,art,str(entry.id)+" @ "+str(factor))
			art.free()
		var stretched:=original.duplicate(true)
		var d:=P.dimensions(original)*Vector3(1.4,.65,1.1)
		stretched.dimensions=P.encode(d)
		var art:=A.create(stretched)
		inspect_art(stretched,art,str(entry.id)+" independent dimensions")
		art.free()
		rows.append({"kind":"electrical","id":entry.id,"name":entry.name})
	for entry in M.catalogue():
		var original:=M.component(str(entry.id))
		for factor in [.5,1.0,2.0]:
			var part:=M.scaled(original,float(factor))
			check(M.part_error(part).is_empty(),"Mechanical scale "+str(entry.id)+" "+str(factor))
			var art:=G.build(part)
			inspect_art(part,art,str(entry.id)+" @ "+str(factor));art.free()
		if entry.id in S.KINDS:
			var detailed:=S.enable(original)
			var art:=G.build(detailed)
			inspect_art(detailed,art,str(entry.id)+" independent subparts");art.free()
		rows.append({"kind":"mechanical","id":entry.id,"name":entry.name})
	if DisplayServer.get_name()!="headless":await atlas(rows)
	print("Catalogue entries: ",catalogue.size(),"; mechanical: ",M.catalogue().size(),"; materials: ",T.DATA.size(),"; checks: ",checks)
	if failures.is_empty():print("PRECISION_CATALOGUE_ART PASS");quit(0)
	else:print("PRECISION_CATALOGUE_ART FAIL ",failures.size());quit(1)

func atlas(rows: Array) -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	var scene:=Node3D.new();root.add_child(scene)
	var camera:=Camera3D.new();scene.add_child(camera)
	camera.position=Vector3(0,14,10);camera.look_at(Vector3.ZERO);camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=9.0;camera.current=true
	var light:=DirectionalLight3D.new();scene.add_child(light);light.rotation_degrees=Vector3(-50,-25,0);light.light_energy=1.45
	var environment:=WorldEnvironment.new();scene.add_child(environment)
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color("142b3a")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color("c8d8e5")
	environment.environment.ambient_light_energy=.65
	var page:=Node3D.new();scene.add_child(page)
	var directory:=OS.get_environment("LABVOLT_PRECISION_VISUAL_DIR")
	if directory.is_empty():directory=ProjectSettings.globalize_path("user://precision-visual")
	DirAccess.make_dir_recursive_absolute(directory)
	for start in range(0,rows.size(),24):
		for child in page.get_children():child.free()
		for index in mini(24,rows.size()-start):
			var row: Dictionary=rows[start+index]
			var cell:=Node3D.new();page.add_child(cell)
			cell.position=Vector3((index%6-2.5)*1.8,0,(floori(float(index)/6.0)-1.5)*2.0)
			var art: Node3D
			if row.kind=="material":
				var sample:=MeshInstance3D.new();var cube:=BoxMesh.new();cube.size=Vector3(.65,.65,.65);sample.mesh=cube;sample.material_override=T.surface(str(row.id));art=sample
			else:
				var part: Dictionary=E.make_part(str(row.id)) if row.kind=="electrical" else M.component(str(row.id))
				art=A.create(part) if row.kind=="electrical" else G.build(part)
				var dimensions:=P.dimensions(part)
				art.scale=Vector3.ONE*(.92/maxf(dimensions.x,maxf(dimensions.y,dimensions.z)))
			cell.add_child(art)
			var label:=Label3D.new();label.text=str(row.name).left(27);label.font_size=28;label.pixel_size=.006;label.modulate=Color("e5eef3");label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			label.position=Vector3(0,-.05,.75);cell.add_child(label)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		check(image!=null and not image.is_empty(),"Native atlas page")
		if image!=null:check(image.save_png(directory.path_join("catalogue-%02d.png"%int(start/24)))==OK,"Save native atlas page")
	scene.free()
