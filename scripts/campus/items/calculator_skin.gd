extends RefCounted
## Bake the actual configured model (including UV paint and projected decals)
## once, not a live 3D camera per calculator. Split out the controls so the
## live calculator retains its normal layout, accessibility and graphing.
const Config=preload("res://scripts/campus/items/equipment_configuration.gd")
const Model=preload("res://scripts/campus/items/calculator_model.gd")
const CACHE_LIMIT:=12
const MAX_PENDING:=32
static var cache: Dictionary={}
static var pending: Array[Dictionary]=[]
static var busy:=false

static func segment_color(options: Dictionary,segment: String,fallback: Color) -> Color:
	return Color(options.get("materials",{}).get(segment,{}).get("color",fallback.to_html(false)))

static func decorate_flat(style: StyleBoxFlat,options: Dictionary,segment: String) -> void:
	var patch: Dictionary=options.get("materials",{}).get(segment,{})
	var finish: Vector2=Config.value(Config.CALCULATOR,options,"appearance","finish",Vector2(.6,0.0))
	var roughness:=clampf(float(patch.get("roughness",finish.x)),0.0,1.0)
	var metal:=clampf(float(patch.get("metallic",finish.y)),0.0,1.0)
	style.border_color=style.bg_color.lightened(.12+.24*metal+.12*(1.0-roughness))
	style.set_border_width_all(1)
	var strength:=float(patch.get("strength",0.0))
	if strength>0.0:
		style.shadow_color=Color(Color(patch.get("emission","ffffff")),clampf(strength*.12,.08,.8))
		style.shadow_size=clampi(ceili(strength),1,12)

static func request(owner: Control,model: String,options: Dictionary) -> void:
	if DisplayServer.get_name()=="headless" or options.is_empty():return
	var key:=model+JSON.stringify(options).sha256_text()
	if cache.has(key):
		owner.call_deferred("apply_baked_skin",cache[key])
		return
	if pending.size()>=MAX_PENDING:return
	pending.append({"owner":weakref(owner),"model":model,"options":options.duplicate(true),"key":key})
	if not busy:busy=true;_render_next.call_deferred()

static func _render_next() -> void:
	var tree:=Engine.get_main_loop() as SceneTree
	if tree==null:pending.clear();busy=false;return
	while not pending.is_empty():
		var task: Dictionary=pending.pop_front()
		if not is_instance_valid(task.owner.get_ref()):continue
		if not cache.has(task.key):
			var baked:=await _bake(tree,task.model,task.options)
			if not baked.is_empty():
				if cache.size()>=CACHE_LIMIT:cache.erase(cache.keys()[0])
				cache[task.key]=baked
		var owner: Variant=task.owner.get_ref()
		if is_instance_valid(owner) and cache.has(task.key):owner.apply_baked_skin(cache[task.key])
	busy=false

static func _frame(viewport: SubViewport,tree: SceneTree) -> Image:
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	await tree.process_frame
	await RenderingServer.frame_post_draw
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	await tree.process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

static func _crop(image: Image,camera: Camera3D,node: MeshInstance3D) -> Texture2D:
	var bounds:=node.get_aabb()
	var area:=Rect2(camera.unproject_position(node.global_transform*bounds.position),Vector2.ZERO)
	for i in 8:
		var corner:=bounds.position+Vector3(bounds.size.x if i&1 else 0.0,bounds.size.y if i&2 else 0.0,bounds.size.z if i&4 else 0.0)
		area=area.expand(camera.unproject_position(node.global_transform*corner))
	var rect:=Rect2i(area.grow(1.0)).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	if rect.size.x<2 or rect.size.y<2:return null
	return ImageTexture.create_from_image(image.get_region(rect))

static func _bake(tree: SceneTree,model: String,options: Dictionary) -> Dictionary:
	var viewport:=SubViewport.new()
	var dims:=Model.dimensions(model,options)
	viewport.size=Vector2i(360,clampi(roundi(360.0*dims.z/maxf(dims.x,.01)),300,900))
	viewport.own_world_3d=true;viewport.world_3d=World3D.new();viewport.transparent_bg=true
	viewport.msaa_3d=Viewport.MSAA_2X
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	tree.root.add_child(viewport)
	var root:=Node3D.new();viewport.add_child(root)
	Model.build(root,dims,model,options)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=maxf(dims.z*1.04,dims.x*float(viewport.size.y)/viewport.size.x*1.04)
	camera.position=Vector3(0,0,1);viewport.add_child(camera);camera.make_current()
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color.WHITE
	env.environment.ambient_light_energy=.82
	viewport.add_child(env)
	for angles in [Vector3(-25,-25,0),Vector3(18,145,0)]:
		var light:=DirectionalLight3D.new()
		light.rotation_degrees=angles;light.light_energy=.75
		viewport.add_child(light)
	var front:=await _frame(viewport,tree)
	if front==null or front.is_empty() or front.is_invisible():viewport.queue_free();return {}
	var result: Dictionary={"front":ImageTexture.create_from_image(front),"keys":{}}
	# Hide printed captions, which the live buttons and LCD draw themselves.
	for node in root.get_children():
		if node.has_meta("calculator_caption"):node.hide()
	var controls:=await _frame(viewport,tree)
	if controls==null or controls.is_empty():viewport.queue_free();return {}
	var hidden: Array[MeshInstance3D]=[]
	for node in root.get_children():
		if not node is MeshInstance3D:continue
		if node.has_meta("calculator_key"):
			var texture:=_crop(controls,camera,node)
			if texture!=null:result.keys[str(node.get_meta("calculator_key"))]=texture
			hidden.append(node)
		elif node.has_meta("calculator_display"):
			var texture:=_crop(controls,camera,node)
			if texture!=null:result.display=texture
			hidden.append(node)
		elif node.has_meta("calculator_display_bezel"):hidden.append(node)
	for node in hidden:node.hide()
	var shell:=await _frame(viewport,tree)
	if shell!=null and not shell.is_empty():result.shell=ImageTexture.create_from_image(shell)
	for node in hidden:node.show()
	for node in root.get_children():
		if node.has_meta("calculator_caption"):node.show()
	camera.position=Vector3(0,0,-1);camera.rotation.y=PI
	var rear:=await _frame(viewport,tree)
	if rear!=null and not rear.is_empty():result.rear=ImageTexture.create_from_image(rear)
	viewport.queue_free()
	return result

static func style(texture: Texture2D,base: StyleBox,shade:=Color.WHITE) -> StyleBoxTexture:
	var skin:=StyleBoxTexture.new()
	skin.texture=texture
	skin.modulate_color=shade
	for side in 4:skin.set_content_margin(side,base.get_margin(side))
	return skin
