extends SceneTree
const E=preload("res://scripts/campus/items/equipment_configuration.gd")
const Model=preload("res://scripts/campus/items/calculator_model.gd")
const CalculatorAppearance=preload("res://scripts/campus/items/calculator_skin.gd")
const Calc=preload("res://scripts/scientific_calculator.gd")
const Decoration=preload("res://scripts/campus/items/decoration_document.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	root.size=Vector2i(1280,800)
	var options:=E.defaults(E.CALCULATOR)
	options.key_colors={"7":"d044a0"}
	var layer:=Decoration.layer("text")
	layer.data="CUSTOM REAR"
	layer.color="ffcd42"
	options.decoration=[layer]
	options.materials={"case":{"color":"6942a0","roughness":.4,"metallic":.0,"emission":"ffffff","strength":0.0}}
	var prop:=Node3D.new();root.add_child(prop)
	Model.build(prop,Model.dimensions("calculator",options),"calculator",options)
	var caps: Dictionary={}
	for node in prop.get_children():
		if node.has_meta("calculator_key"):caps[str(node.get_meta("calculator_key"))]=node
	assert(caps.has("7"))
	assert(Color(caps["7"].material_override.albedo_color).is_equal_approx(Color("d044a0")))
	assert(prop.get_node_or_null("DecorationSurface")!=null)
	assert(prop.get_child(0).material_override.albedo_color.is_equal_approx(Color("6942a0")))
	var calculator:=Calc.new()
	calculator.model="calculator";calculator.equipment_options=options
	root.add_child(calculator)
	assert(calculator.skin_keys.has("7"))
	assert(Color(calculator.skin_keys["7"].get_meta("configured_key_color")).is_equal_approx(Color("d044a0")))
	calculator.press("7")
	if DisplayServer.get_name()!="headless":
		var limit:=Time.get_ticks_msec()+30000
		while calculator.baked_skin.is_empty() and Time.get_ticks_msec()<limit:await process_frame
		assert(calculator.baked_skin.has("front") and calculator.baked_skin.has("rear") and calculator.baked_skin.has("shell"))
		assert(calculator.baked_skin.keys.has("7"))
		var front: Image=calculator.baked_skin.front.get_image()
		var back: Image=calculator.baked_skin.rear.get_image()
		assert(not front.is_empty() and not front.is_invisible() and not back.is_invisible())
		assert(front.get_data()!=back.get_data(),"Front and decorated rear must be different")
		var bare:=options.duplicate(true);bare.erase("decoration")
		var unadorned:=await CalculatorAppearance._bake(self,"calculator",bare)
		assert(unadorned.has("rear") and back.get_data()!=unadorned.rear.get_image().get_data(),"The rear artwork must change the actual rendered surface")
		var output:=OS.get_environment("COLLECTED_VISUAL_DIR")
		if not output.is_empty():
			DirAccess.make_dir_recursive_absolute(output)
			assert(front.save_png(output+"/calculator-front.png")==OK)
			assert(back.save_png(output+"/calculator-rear.png")==OK)
			await process_frame
			await RenderingServer.frame_post_draw
			assert(root.get_texture().get_image().save_png(output+"/calculator-ui.png")==OK)
		print("CALCULATOR_VISUAL PASS")
	prop.queue_free();calculator.queue_free()
	print("CALCULATOR_SHARED_SKIN PASS")
	quit(0)
