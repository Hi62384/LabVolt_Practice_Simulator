extends SceneTree
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const Spatial=preload("res://scripts/procedural_animation/spatial_document.gd")
const Geometry=preload("res://scripts/procedural_animation/spatial_geometry.gd")
var failures: Array[String]=[]
var checks:=0
func _initialize() -> void:call_deferred("run")
func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);push_error(message)

func run() -> void:
	create_timer(45.).timeout.connect(func():quit(1))
	var source: Dictionary={"version":2,"title":"Spatial and planar views","duration":4,"parameters":{"rate":[1,0,2]},"objects":[
		{"id":"world","type":"spatial","x":20,"y":95,"width":540,"height":385,"spatial":{"background":"#0b2030","camera":{"position":[6,4,8],"target":[0,0,0],"size":7},"nodes":[
			{"id":"joint","type":"group","bindings":{"ry":"90*t*rate"},"sockets":{"end":[1.5,0,0]}},
			{"id":"beam","parent":"joint","type":"box","size":[3,.18,.3],"color":"#82c8dc"},
			{"id":"attached","parent":"joint","attach":"end","type":"sphere","size":[.7,.7,.7],"color":"ffc671"},
			{"id":"pipe","type":"tube","path":[[-2,-1,-1],[0,-1,-1],[2,0,-1]],"radius":.2,"color":"#46dfc1ff","material":"glass"},
			{"id":"flow","type":"particles","path":[[-2,-1,-1],[0,-1,-1],[2,0,-1]],"radius":.08,"count":8,"bindings":{"progress":"t*rate"},"color":"e2edf4"},
			{"id":"shell","type":"sphere","position":[0,1,0],"size":[1.3,1.3,1.3],"color":"b4adff","cut":[0,0,1,0],"tracks":{"cut_offset":[[0,1],[4,-1]]}},
			{"id":"profile","type":"lathe","position":[-1,0,2],"profile":[[.3,-.4],[.5,0],[.2,.7]],"color":"ffc671"},
			{"id":"extruded","type":"extrusion","position":[2,0,2],"outline":[[-.5,-.5],[.5,-.5],[0,.5]],"size":[1,1,.3],"color":"82c8dc"},
			{"id":"sheet","type":"mesh","position":[0,-2,0],"vertices":[[-1,0,-1],[1,0,-1],[0,0,1]],"triangles":[[0,1,2]],"morph_vertices":[[-1,0,-1],[1,0,-1],[0,1,1]],"bindings":{"deform":"t/4"},"material":"tissue","color":"c99d89"},
			{"id":"label","type":"label","position":[0,2,0],"text":"Linked rotation","color":"e2edf4"},
			{"id":"signed_vector","type":"vector","position":[2,1,-1],"size":[.5,1,.5],"bindings":{"sy":"t-2"},"color":"#46dfc1"}
		]}},
		{"id":"graph","type":"graph","x":590,"y":135,"width":345,"height":260,"function":"sin(u*rate)","x_min":0,"x_max":6.28,"y_min":-1.5,"y_max":1.5,"color":"46dfc1"},
		{"id":"clock","type":"value","x":640,"y":450,"width":260,"text":"Time","unit":"s","bindings":{"value":"t"}}
	]}
	var compiled:=Document.compile(source)
	check(compiled.ok,"Spatial and 2D scene compile: "+str(compiled.get("error","")))
	if not compiled.ok:quit(1);return
	check(compiled.spatial_scenes.world.motion and compiled.has_motion,"Nested motion participates in shared clock")
	for color in ["82c8dc","#82c8dc","82C8DCFF","#82C8DCFF"]:
		check(Spatial.color_valid(color),"Spatial accepts standard RGB/RGBA: "+color)
	for color in ["##82c8dc","#zzzzzz","#82c","#82c8dcf","red",123]:
		check(not Spatial.color_valid(color),"Spatial rejects malformed RGB/RGBA: "+str(color))
	var bad_color:=source.duplicate(true)
	bad_color.objects[0].spatial.nodes[1].color="#nothex"
	var color_failure:=Document.compile(bad_color)
	check(not color_failure.ok and "beam.color" in str(color_failure.get("error","")),"Invalid color identifies actual node and field")
	var bad_material:=source.duplicate(true)
	bad_material.objects[0].spatial.nodes[1].material="unknown"
	var material_failure:=Document.compile(bad_material)
	check(not material_failure.ok and "beam.material" in str(material_failure.get("error","")),"Invalid material identifies actual field")
	# The triangle estimator must cover actual renderer meshes, including
	# the inexpensive vector primitive used by the captured transformer drafts.
	for kind in ["box","sphere","cylinder","cone","torus","vector"]:
		var node: Dictionary={"id":"shape","type":kind,"color":"#ffc671"}
		var spec: Dictionary={"camera":{},"nodes":[node]}
		var result:=Spatial.compile(spec,PackedStringArray(["t","pi","tau"]),4.)
		check(result.ok,"Primitive validates: "+kind)
		if not result.ok:continue
		var mesh:=Geometry.primitive(node,result)
		var arrays:=mesh.surface_get_arrays(0)
		var count: int=arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and not arrays[Mesh.ARRAY_INDEX].is_empty() else arrays[Mesh.ARRAY_VERTEX].size()
		check(count>0 and count<=3*int(result.triangles),"Budget covers actual "+kind+" triangles")
	var dense_nodes: Array=[]
	for i in 16:dense_nodes.append({"id":"arrow"+str(i),"type":"vector","color":"#46dfc1","position":[float(i%4),0.,float(i/4)]})
	for i in 6:dense_nodes.append({"id":"ball"+str(i),"type":"sphere","color":"#82c8dc"})
	dense_nodes.append({"id":"winding","type":"tube","path":[[0,0,0],[1,1,0],[1,2,0]],"radius":.05,"color":"#ffc671"})
	check(Spatial.compile({"camera":{},"nodes":dense_nodes},PackedStringArray(["t","pi","tau"]),4.).ok,"Complex generated-style region is not rejected by inflated vector costs")
	for i in 12:dense_nodes.append({"id":"extra"+str(i),"type":"sphere"})
	check(not Spatial.compile({"camera":{},"nodes":dense_nodes},PackedStringArray(["t","pi","tau"]),4.).ok,"Real triangle cap remains enforced")
	var coil_node: Dictionary={"id":"helix","type":"tube","radius":.05,"path_spec":{"kind":"helix","radius":.8,"height":2.,"turns":4,"segments":48}}
	var coil:=Spatial.compile({"camera":{},"nodes":[coil_node]},PackedStringArray(["t","pi","tau"]),4.)
	check(coil.ok,"Compact winding validates")
	if coil.ok:
		var winding_points: Array=coil.paths.helix
		check(winding_points.size()==49 and Spatial.v3(winding_points[0]).is_equal_approx(Vector3(.8,-1.,0.)) and Spatial.v3(winding_points[-1]).is_equal_approx(Vector3(.8,1.,0.)),"Helix endpoints and bounded resolution")
		var mesh:=Geometry.primitive(coil_node,coil)
		check(mesh.get_surface_count()==1 and mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()<=3*int(coil.triangles),"Helix mesh covered by actual triangle charge")
	var invalid_coil:=coil_node.duplicate(true)
	invalid_coil.path_spec.segments=1000
	check(not Spatial.compile({"camera":{},"nodes":[invalid_coil]},PackedStringArray(["t","pi","tau"]),4.).ok,"Excessive winding resolution rejected")
	invalid_coil=coil_node.duplicate(true);invalid_coil.path=[[0,0,0],[1,0,0]]
	check(not Spatial.compile({"camera":{},"nodes":[invalid_coil]},PackedStringArray(["t","pi","tau"]),4.).ok,"Ambiguous path and path_spec rejected")
	var player:=Player.new()
	check(player.load_scene(source),"Spatial scene loads through production player")
	var canvas:=Canvas.new();root.add_child(canvas);canvas.size=Vector2(960,520)
	player.seek(1.);player.playing=false
	check(canvas.show_checkpoint("spatial-test",player.snapshot()),"Shared canvas builds real spatial viewport")
	var view: SubViewport=canvas.spatial_views.get("world")
	check(is_instance_valid(view) and view.own_world_3d,"Region has an isolated native 3D world")
	if not is_instance_valid(view):quit(1);return
	if DisplayServer.get_name()!="headless":
		var evidence: Dictionary=view.framing_evidence()
		check(int(evidence.tested)>0,"Native camera review samples actual mesh bounds")
		var attached_node: Node3D=view.entries.attached.node
		var saved_position:=attached_node.position
		attached_node.position=Vector3(100,100,100)
		check("attached" in view.framing_evidence().outside,"Native review identifies a fully offscreen mesh")
		attached_node.position=saved_position
	var signed_vector: Node3D=view.entries.signed_vector.node
	check(signed_vector.visible and signed_vector.global_transform.basis.y.normalized().is_equal_approx(Vector3.DOWN),"Negative vector length reverses +Y direction")
	var attached: Node3D=view.entries.attached.node
	check(attached.global_position.is_equal_approx(Vector3(0,0,-1.5)),"3D attachment inherits animated rotation")
	check(view.entries.pipe.drawable.mesh.get_surface_count()>0 and view.entries.profile.drawable.mesh.get_surface_count()>0 and view.entries.extruded.drawable.mesh.get_surface_count()>0,"Custom meshes contain geometry")
	var sheet: MeshInstance3D=view.entries.sheet.drawable
	check(sheet.mesh.get_blend_shape_count()==1 and is_equal_approx(sheet.get_blend_shape_value(0),.25),"Native mesh morph shares scene clock")
	var first_particle: Transform3D=view.entries.flow.drawable.multimesh.get_instance_transform(0)
	player.seek(2.)
	check(canvas.show_checkpoint("spatial-test",player.snapshot()),"Seek samples same native viewport")
	check(attached.global_position.is_equal_approx(Vector3(-1.5,0,0)),"3D joint seeks to correct frame")
	check(not signed_vector.visible,"Zero vector magnitude hides native arrow")
	player.seek(3.)
	canvas.show_checkpoint("spatial-test",player.snapshot())
	check(signed_vector.visible and signed_vector.global_transform.basis.y.normalized().is_equal_approx(Vector3.UP),"Positive magnitude restores +Y vector")
	player.seek(2.)
	canvas.show_checkpoint("spatial-test",player.snapshot())
	check(is_equal_approx(sheet.get_blend_shape_value(0),.5),"Mesh deforms at new seek time")
	player.seek(1.)
	canvas.show_checkpoint("spatial-test",player.snapshot())
	check(attached.global_position.is_equal_approx(Vector3(0,0,-1.5)) and view.entries.flow.drawable.multimesh.get_instance_transform(0).is_equal_approx(first_particle),"Backward seek restores hierarchy and flow")
	var invalid:=source.duplicate(true);invalid.objects[0].spatial.nodes[8].morph_vertices=[[0,0,0],[0,0,0],[0,0,0]]
	check(not Document.compile(invalid).ok,"Collapsed morph target rejected")
	invalid=source.duplicate(true);invalid.objects[0].spatial.nodes[0].parent="attached"
	check(not Document.compile(invalid).ok,"Cyclic 3D hierarchy rejected")
	invalid=source.duplicate(true);invalid.objects[0].spatial.nodes[0].bindings.ry="OS.execute(1)"
	check(not Document.compile(invalid).ok,"3D channels reject executable code")
	invalid=source.duplicate(true);invalid.objects[0].spatial.nodes[2].attach="missing"
	check(not Document.compile(invalid).ok,"Unknown 3D socket rejected")
	invalid=source.duplicate(true);invalid.objects[0].spatial.nodes[4].count=1000
	check(not Document.compile(invalid).ok,"Particle resource budget enforced")
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")=="1" and DisplayServer.get_name()!="headless":
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		var image:=view.get_texture().get_image()
		check(not image.is_empty(),"Native spatial viewport rendered pixels")
		if not image.is_empty():
			var background:=image.get_pixel(0,0)
			var varied:=0
			for y in range(0,image.get_height(),8):
				for x in range(0,image.get_width(),8):
					var pixel:=image.get_pixel(x,y)
					if absf(pixel.r-background.r)+absf(pixel.g-background.g)+absf(pixel.b-background.b)>.18:varied+=1
			check(varied>30,"Native spatial image contains visible geometry, not just background")
			var destination:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
			if not destination.is_empty():
				check(image.save_png(destination.path_join("spatial-v2.png"))==OK,"Spatial frame saved")
				check(root.get_texture().get_image().save_png(destination.path_join("hybrid-v2.png"))==OK,"Hybrid frame saved")
	print("SPATIAL_V2 ", "PASS" if failures.is_empty() else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
