extends SubViewport
## A native isolated 3D region embedded in the shared 2D drawing surface.
const Spec=preload("res://scripts/procedural_animation/spatial_document.gd")
const Geometry=preload("res://scripts/procedural_animation/spatial_geometry.gd")
const CutShader=preload("res://scripts/procedural_animation/spatial_cut.gdshader")
var compiled: Dictionary={}
var entries: Dictionary={}
var camera: Camera3D
var framing: Dictionary={}

func configure(data: Dictionary,dims: Vector2) -> void:
	compiled=data
	own_world_3d=true
	disable_3d=false
	var gain:=minf(1.,960./maxf(dims.x,dims.y))
	size=Vector2i(maxi(64,roundi(dims.x*gain)),maxi(64,roundi(dims.y*gain)))
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	var environment:=Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color(str(data.spec.get("background","0b2030")))
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color("e0ebff")
	environment.ambient_light_energy=.7
	var world_environment:=WorldEnvironment.new();world_environment.environment=environment;add_child(world_environment)
	var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-45,-35,0);light.light_energy=1.15;light.shadow_enabled=true;add_child(light)
	camera=Camera3D.new();camera.near=.03;camera.far=500.;add_child(camera);camera.current=true
	for node: Dictionary in data.order:
		var parent: Node=self
		if node.has("parent"):parent=entries[node.parent].content
		var transform_node:=Node3D.new();transform_node.name=node.id;parent.add_child(transform_node)
		var content:=Node3D.new();transform_node.add_child(content)
		var entry: Dictionary={"node":transform_node,"content":content,"alpha":1.,"drawable":null,"material":null}
		if node.type=="label":
			var label:=Label3D.new()
			label.text=node.text;label.font_size=48;label.pixel_size=.012;label.outline_size=4;label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			content.add_child(label);entry.drawable=label
		elif node.type=="particles":
			var particles:=MultiMeshInstance3D.new()
			var mesh:=SphereMesh.new();mesh.radius=.5;mesh.height=1.;mesh.radial_segments=8;mesh.rings=4
			var multimesh:=MultiMesh.new();multimesh.transform_format=MultiMesh.TRANSFORM_3D;multimesh.mesh=mesh;multimesh.instance_count=int(node.get("count",16))
			particles.multimesh=multimesh
			entry.material=_material(node);particles.material_override=entry.material
			content.add_child(particles);entry.drawable=particles;entry.path=Geometry.compile_path(data.paths[node.id])
		elif node.type!="group":
			var mesh:=MeshInstance3D.new();mesh.mesh=Geometry.primitive(node,data)
			mesh.scale=Spec.v3(node.get("size",[1,1,1]))
			entry.material=_material(node);mesh.material_override=entry.material
			content.add_child(mesh);entry.drawable=mesh
		entries[node.id]=entry

func _material(node: Dictionary) -> Material:
	if node.has("cut"):
		var material:=ShaderMaterial.new();material.shader=CutShader
		return material
	var material:=StandardMaterial3D.new()
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	material.roughness=.55
	if node.get("material","solid")=="glass":material.roughness=.12;material.metallic=.15
	elif node.get("material","solid")=="metal":material.roughness=.25;material.metallic=.8
	elif node.get("material","solid")=="water":material.roughness=.08;material.metallic=.2
	elif node.get("material","solid")=="tissue":material.roughness=.82
	elif node.get("material","solid")=="sediment":material.roughness=1.
	elif node.get("material","solid")=="emissive":
		material.emission_enabled=true;material.emission=Color(str(node.get("color","82c8dc")));material.emission_energy_multiplier=.65
	return material

func _vector(raw: Dictionary,programs: Dictionary,keys: Array,base: Vector3,inputs: Array,time: float) -> Vector3:
	return Vector3(Spec.sample(raw,programs,keys[0],inputs,time,base.x),Spec.sample(raw,programs,keys[1],inputs,time,base.y),Spec.sample(raw,programs,keys[2],inputs,time,base.z))

func apply_state(inputs: Array,time: float) -> void:
	if compiled.is_empty():return
	for node: Dictionary in compiled.order:
		var entry: Dictionary=entries[node.id]
		var programs: Dictionary=compiled.programs[node.id]
		var transform_node: Node3D=entry.node
		var content: Node3D=entry.content
		var position:=_vector(node,programs,["x","y","z"],Spec.v3(node.get("position",[0,0,0])),inputs,time).clamp(Vector3.ONE*-100.,Vector3.ONE*100.)
		var parent_alpha:=1.
		if node.has("parent"):
			parent_alpha=float(entries[node.parent].alpha)
			if node.has("attach"):position+=Spec.v3(compiled.indexed[node.parent].sockets[node.attach])
		transform_node.position=position
		transform_node.rotation_degrees=_vector(node,programs,["rx","ry","rz"],Spec.v3(node.get("rotation",[0,0,0])),inputs,time)
		var evaluated_scale:=_vector(node,programs,["sx","sy","sz"],Spec.v3(node.get("scale",[1,1,1])),inputs,time)
		var zero_vector: bool=node.type=="vector" and absf(evaluated_scale.y)<.001
		if node.type=="vector" and evaluated_scale.y<0.:
			# Reverse the local +Y direction without mirroring the mesh.
			evaluated_scale.y=absf(evaluated_scale.y)
			transform_node.quaternion=transform_node.quaternion*Quaternion(Vector3.RIGHT,PI)
		transform_node.scale=evaluated_scale.clamp(Vector3.ONE*.01,Vector3.ONE*100.)
		if node.type=="vector" and not zero_vector:
			var vector_scale:=transform_node.scale
			vector_scale.y=clampf(evaluated_scale.y,.001,100.)
			transform_node.scale=vector_scale
		content.position=-Spec.v3(node.get("pivot",[0,0,0]))
		if node.has("follow_path"):
			var route: Node3D=entries[node.follow_path.id].content
			transform_node.transform=Spec.follow_transform(node,compiled,inputs,time,route.global_transform,transform_node.transform.basis)
		if node.has("grips"):
			var grip:=Spec.grip_at(node,time)
			if not grip.is_empty():
				var carrier: Node3D=entries[grip.carrier].content
				transform_node.transform=Spec.grip_transform(grip,carrier.global_transform,transform_node.scale,time)
		entry.alpha=parent_alpha*clampf(Spec.sample(node,programs,"alpha",inputs,time,float(node.get("alpha",1.))),0.,1.)
		transform_node.visible=time>=float(node.get("start",0.)) and time<float(node.get("end",INF)) and float(entry.alpha)>.001 and not zero_vector
		var paint:=Color(str(node.get("color","82c8dc")));paint.a*=float(entry.alpha)
		if node.get("material","solid")=="glass":paint.a*=.30
		if node.get("material","solid")=="water":paint.a*=.65
		if (node.has("morph_vertices") or node.has("morph_path") or node.has("morph_surface")) and entry.drawable is MeshInstance3D and entry.drawable.mesh!=null and entry.drawable.mesh.get_blend_shape_count()>0:
			entry.drawable.set_blend_shape_value(0,clampf(Spec.sample(node,programs,"deform",inputs,time,float(node.get("deform",0.))),0.,1.))
		if entry.drawable is Label3D:
			var label: Label3D=entry.drawable;label.modulate=paint
		if entry.material is StandardMaterial3D:
			var material: StandardMaterial3D=entry.material
			material.albedo_color=paint
			if node.has("focus_windows"):
				var emphasis: float=Spec.focus_intensity(node,time)
				var original_emissive: bool=node.get("material","solid")=="emissive"
				material.emission_enabled=original_emissive or emphasis>.001
				material.emission=Color(str(node.get("color","82c8dc")))
				material.emission_energy_multiplier=(.65 if original_emissive else 0.)+.85*emphasis
			material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA if paint.a<.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
		elif entry.material is ShaderMaterial:
			var material: ShaderMaterial=entry.material
			var cut: Array=node.cut
			material.set_shader_parameter("plane",Vector4(float(cut[0]),float(cut[1]),float(cut[2]),float(cut[3])+clampf(Spec.sample(node,programs,"cut_offset",inputs,time,float(node.get("cut_offset",0.))),-100.,100.)))
			material.set_shader_parameter("paint",paint)
		if node.type=="particles":
			var instance: MultiMeshInstance3D=entry.drawable
			var progress:=Spec.sample(node,programs,"progress",inputs,time,float(node.get("progress",0.)))
			if node.has("morph_path"):
				var weight:=clampf(Spec.sample(node,programs,"deform",inputs,time,float(node.get("deform",0.))),0.,1.)
				if not entry.has("last_weight") or not is_equal_approx(float(entry.last_weight),weight):
					entry.path=Geometry.compile_path(Spec.interpolate_path(compiled.paths[node.id],node.morph_path,weight))
					entry.last_weight=weight
			for i in instance.multimesh.instance_count:
				var fraction:=fposmod(progress+float(i)/instance.multimesh.instance_count,1.)
				var point:=Geometry.sample_path(entry.path,fraction)
				var diameter:=2.*float(node.get("radius",.12))
				instance.multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*diameter),point))
	var spec: Dictionary=compiled.spec.camera
	var programs: Dictionary=compiled.camera_programs
	camera.position=_vector(spec,programs,["x","y","z"],Spec.v3(spec.get("position",[6,4,8])),inputs,time).clamp(Vector3.ONE*-100.,Vector3.ONE*100.)
	var target:=_vector(spec,programs,["tx","ty","tz"],Spec.v3(spec.get("target",[0,0,0])),inputs,time).clamp(Vector3.ONE*-100.,Vector3.ONE*100.)
	if spec.has("frame_ids"):
		if framing.is_empty():framing=_initial_framing(spec)
		if not framing.is_empty():
			camera.position+=framing.target-target
			target=framing.target
	var direction:=target-camera.position
	if direction.length_squared()<.0001:target=camera.position+Vector3.FORWARD;direction=Vector3.FORWARD
	if camera.is_inside_tree():camera.look_at(target,Vector3.UP if absf(direction.normalized().y)<.999 else Vector3.FORWARD)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL if spec.get("projection","orthographic")=="orthographic" else Camera3D.PROJECTION_PERSPECTIVE
	camera.size=clampf(Spec.sample(spec,programs,"size",inputs,time,float(spec.get("size",8.))),.1,200.)
	if not framing.is_empty():camera.size=float(framing.size)
	camera.fov=clampf(Spec.sample(spec,programs,"fov",inputs,time,float(spec.get("fov",50.))),10.,120.)
	if not framing.is_empty() and not framing.get("projected_fit",false):
		_refine_framing(spec)
	render_target_update_mode=SubViewport.UPDATE_ONCE

## Auto framing is computed once for the initial composition, then stays
## stable during playback. It does not make the camera chase moving parts.
func _framed_drawables(spec: Dictionary) -> Array:
	var result: Array=[]
	var requested: Array=spec.get("frame_ids",[])
	for id in entries:
		if not entries[id].drawable is GeometryInstance3D:continue
		var ancestor:=str(id)
		while not ancestor.is_empty():
			if ancestor in requested:result.append(entries[id].drawable);break
			ancestor=str(compiled.indexed[ancestor].get("parent",""))
	return result

func _initial_framing(spec: Dictionary) -> Dictionary:
	var bounds:=AABB()
	var found:=false
	for drawable: GeometryInstance3D in _framed_drawables(spec):
		var mesh_bounds: AABB=drawable.global_transform*drawable.get_aabb()
		bounds=mesh_bounds if not found else bounds.merge(mesh_bounds)
		found=true
	if not found:return {}
	var aspect:=float(size.x)/maxf(1.,float(size.y))
	var diameter:=maxf(.1,bounds.size.length())
	return {"target":bounds.get_center(),"size":clampf(diameter*float(spec.get("frame_padding",1.2))/minf(1.,aspect),.1,200.)}

func _refine_framing(spec: Dictionary) -> void:
	# Fit using the real camera projection and region aspect ratio. A bounding
	# sphere alone leaves a narrow/tall mechanism needlessly tiny in a wide
	# region. Orthographic projection makes this one bounded adjustment exact
	# for the sampled initial world bounds, while preserving the viewing angle.
	var center:=Vector2(size)*.5
	var extent:=Vector2.ZERO
	for drawable: GeometryInstance3D in _framed_drawables(spec):
		var bounds:=drawable.get_aabb()
		for index in 8:
			var world_point:=drawable.global_transform*bounds.get_endpoint(index)
			if camera.is_position_behind(world_point):continue
			var projected:=camera.unproject_position(world_point)
			if projected.is_finite():extent=extent.max((projected-center).abs())
	var occupied:=maxf(extent.x/maxf(1.,center.x),extent.y/maxf(1.,center.y))
	if occupied>.0001:
		camera.size=clampf(camera.size*occupied*float(spec.get("frame_padding",1.2)),.1,200.)
		framing.size=camera.size
	framing.projected_fit=true

## Bounded diagnostic data for the production transforms. This is sampled
## only by review/export, never on the ordinary per-frame playback path.
func state_evidence() -> Dictionary:
	var nodes: Dictionary={}
	for id in entries:
		var entry: Dictionary=entries[id]
		var transform: Node3D=entry.node
		var p:=transform.global_position
		var r:=transform.global_rotation_degrees
		var s:=transform.global_basis.get_scale()
		nodes[id]={"position":[p.x,p.y,p.z],"rotation_degrees":[r.x,r.y,r.z],"scale":[s.x,s.y,s.z],"visible":transform.is_visible_in_tree(),"alpha":entry.alpha}
		if not camera.is_position_behind(p):
			var projected:=camera.unproject_position(p)
			if projected.is_finite():nodes[id].position_region_pixels=[projected.x,projected.y]
	var position:=camera.global_position
	var rotation:=camera.global_rotation_degrees
	return {"nodes":nodes,"viewport_size":[size.x,size.y],"camera":{"position":[position.x,position.y,position.z],"rotation_degrees":[rotation.x,rotation.y,rotation.z],"size":camera.size,"fov":camera.fov,"projection":"orthographic" if camera.projection==Camera3D.PROJECTION_ORTHOGONAL else "perspective"},"framing":framing_evidence()}

## Called only while capturing review frames. Transform the mesh bounds
## through the actual native camera, retaining clipping as evidence rather
## than banning intentional crops, cutaways, or offscreen entrances.
func framing_evidence() -> Dictionary:
	var outside: Array[String]=[]
	var clipped: Array[String]=[]
	var tested:=0
	if not is_instance_valid(camera) or not camera.is_inside_tree():return {"tested":0,"outside":[],"clipped":[]}
	for id in entries:
		var drawable: Variant=entries[id].drawable
		if not drawable is GeometryInstance3D or not drawable.is_visible_in_tree():continue
		var visual: GeometryInstance3D=drawable
		var bounds: AABB=visual.get_aabb()
		var points: Array[Vector3]=[]
		if drawable is Label3D:points.append(visual.global_position)
		else:
			for index in 8:points.append(visual.global_transform*bounds.get_endpoint(index))
		tested+=1
		var projected:=0
		var min_point:=Vector2(INF,INF)
		var max_point:=Vector2(-INF,-INF)
		var crop:=false
		for point in points:
			if camera.is_position_behind(point):
				crop=true
				continue
			var pixel:=camera.unproject_position(point)
			if not pixel.is_finite():continue
			projected+=1
			min_point=min_point.min(pixel)
			max_point=max_point.max(pixel)
			if pixel.x<0. or pixel.y<0. or pixel.x>float(size.x) or pixel.y>float(size.y):crop=true
		if projected==0 or max_point.x<0. or max_point.y<0. or min_point.x>float(size.x) or min_point.y>float(size.y):
			if outside.size()<8:outside.append(str(id))
		elif crop and clipped.size()<8:clipped.append(str(id))
	return {"tested":tested,"outside":outside,"clipped":clipped}
