extends RefCounted
## Single physical model for world props, store and the interactive UI skin.
const Equipment=preload("res://scripts/campus/items/equipment_configuration.gd")
const Toon=preload("res://scripts/toon_character.gd")

static func dimensions(model: String,options: Dictionary) -> Vector3:
	return Equipment.value(Equipment.CALCULATOR,options,"hardware","size",Vector3(.122,.027,.182) if model=="calculator_basic" else Vector3(.151,.033,.219))

static func _box(parent: Node3D,position: Vector3,extent: Vector3,color: Color) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	var mesh:=BoxMesh.new();mesh.size=extent
	node.mesh=mesh
	var material:=StandardMaterial3D.new();material.albedo_color=color
	node.material_override=material
	node.position=position
	parent.add_child(node)
	return node

static func build(prop: Node3D, dimensions: Vector3, model: String, options: Dictionary = {}) -> void:
	var width := dimensions.x
	var length := dimensions.z
	var keypad_length := length / Equipment.calculator_length_scale(options)
	var keypad_offset := (length - keypad_length) * .5
	var face := dimensions.y*.5
	var basic := model=="calculator_basic"
	var shell: Color = {"calculator_basic":Color("171b1f"),"calculator_financial":Color("39473c")}.get(model,Color("293748"))
	shell=Color(Equipment.value(Equipment.CALCULATOR,options,"appearance","shell",shell.to_html(false)))
	var casing: MeshInstance3D=_box(prop,Vector3.ZERO,Vector3(width,length,dimensions.y),shell)
	var plate: MeshInstance3D=_box(prop,Vector3(0,0,face),Vector3(width*.95,length*.96,.004),shell.lightened(.10))
	casing.set_meta("calculator_body",true);plate.set_meta("calculator_body",true)
	casing.set_meta("material_segment","case")
	plate.set_meta("material_segment","trim")
	var finish: Vector2=Equipment.value(Equipment.CALCULATOR,options,"appearance","finish",Vector2(.60,0))
	for surface in [casing,plate]:
		surface.material_override=surface.get_active_material(0).duplicate()
		surface.material_override.roughness=finish.x
		surface.material_override.metallic=finish.y
	var display_scale: float=Equipment.value(Equipment.CALCULATOR,options,"hardware","screen",1.0)
	if Equipment.graph_mask(options) != 0:
		display_scale *= 2.0
	var display_center := keypad_length * .30
	var display_color:=Color(Equipment.value(Equipment.CALCULATOR,options,"appearance","screen_color","b0c398"))
	var bezel:=_box(prop,Vector3(0,display_center,face+.003),Vector3(width*.88,keypad_length*Equipment.CALCULATOR_BEZEL_RATIO*display_scale,.006),Color("141f24"))
	bezel.set_meta("calculator_display_bezel",true)
	var panel:=_box(prop,Vector3(0,display_center,face+.006),Vector3(width*.81,keypad_length*.185*display_scale,.002),display_color)
	panel.set_meta("material_segment","display")
	panel.set_meta("calculator_display",true)
	_mark(prop,"0",Vector3(width*.33,display_center-keypad_length*.01,face+.0075),.00053,Color("233b30"))
	var keys: Array=options.get("keypad",Equipment.Keypad.keys(model))
	var key_colors: Dictionary=options.get("key_colors",{})
	var spatial:=options.has("body") and int(options.get("version",1))>=Equipment.DESIGN_VERSION
	if options.has("body") and not spatial:keys=Equipment.Keypad.with_required(keys)
	var columns: int=Equipment.value(Equipment.CALCULATOR,options,"hardware","columns",4 if basic else 5)
	keys=Equipment.Keypad.display_slots(keys,columns,spatial)
	var round_keys: bool=Equipment.value(Equipment.CALCULATOR,options,"appearance","key_style",false)
	var rows := maxi(1,Equipment.Keypad.occupied_rows(keys,columns))
	var step := Vector2(width*.88/columns,keypad_length*.60/rows)
	for index in keys.size():
		var key: String=keys[index]
		if key.is_empty():continue
		var span:=Equipment.Keypad.span(key)
		var cap_width:=step.x*(span-.14)
		var at := Vector3((index%columns+(span-1)*.5-(columns-1)*.5)*step.x,keypad_length*.13-keypad_offset-(floorf(float(index)/columns)+.5)*step.y,face+.005)
		var custom_color: String = key_colors.get(key, "")
		var tint := Equipment.calculator_key_color(key, options, custom_color, false)
		var cap: MeshInstance3D
		if round_keys:cap=Toon.ellipsoid(prop,at,Vector3(cap_width*.5,step.y*.395,.0035),Toon.material(tint.to_html(false)),key+" key")
		else:cap=_box(prop,at,Vector3(cap_width,step.y*.79,.007 if basic else .004),tint)
		cap.set_meta("calculator_key",key)
		cap.set_meta("material_segment","keys")
		cap.set_meta("material_color_multiplier",tint)
		var key_material: StandardMaterial3D = cap.get_active_material(0).duplicate()
		key_material.albedo_color = tint
		key_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cap.material_override = key_material
		var caption:=Equipment.Keypad.caption(key)
		var font:=ThemeDB.fallback_font
		var text_width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,26).x
		var pixel:=minf(.00032 if basic else .00022,minf(cap_width*.82/maxf(1.0,text_width),step.y*.58/font.get_height(26)))
		var ink := Equipment.Keypad.key_ink(Equipment.calculator_key_color(key, options, custom_color))
		_mark(prop,caption,at+Vector3(0,0,.004),pixel,ink)
	Equipment.Materials.apply(prop,options)
	preload("res://scripts/campus/items/decoration_surface.gd").attach(prop,options.get("decoration",[]),Vector3(0,0,-face-.0005),Vector3(0,PI,0),Vector2(width*.83,length*.86))

static func _mark(parent: Node3D, value: String, at: Vector3, pixel: float, tint: Color) -> void:
	var mark := Label3D.new()
	mark.text=value
	mark.font=ThemeDB.fallback_font
	mark.font_size=26
	mark.pixel_size=pixel
	mark.modulate=tint
	mark.outline_size=0
	mark.position=at
	mark.set_meta("calculator_caption",true)
	parent.add_child(mark)

