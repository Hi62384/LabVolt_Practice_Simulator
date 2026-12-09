extends RefCounted
## Dimension-aware package families. The canonical catalogue supplies markings,
## resistor bands, pin count and polarity; electrical ratings never follow scale.
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Bands=preload("res://scripts/electronics/component_shop_ui/resistor_bands.gd")
const Surface=preload("res://scripts/io_devices/physical_surface.gd")
const METAL:=Color("b6c3ca")
const DARK:=Color("263342")
const COPPER:=Color("cf8a50")

static func create(part: Dictionary,definitions: Dictionary={}) -> Node3D:
	var root:=Node3D.new();root.name="ElectricalArt"
	root.add_user_signal("input_requested",[{"name":"command","type":TYPE_DICTIONARY}])
	var model:=E.entry(part,definitions)
	if model.is_empty():return root
	var size:=E._vector(part.dimensions)
	var kind:=str(model.get("kind",""))
	var family:=str(model.get("worker_model",kind)) if kind=="worker_model" else kind
	var radial:=minf(size.y,size.z)*.34
	root.set_meta("kind",kind);root.set_meta("size",size)
	if family in ["R","D","diode","zener","tvs","fuse"]:
		var body:=cylinder(root,size.x*.64,radial,Color("c8aa7a") if family=="R" else DARK)
		body.rotation.z=PI*.5
		if family=="R":
			var bands:=Bands.bands(float(model.get("value",1000)),float(model.get("resistance_tolerance",.05)))
			for i in bands.size():
				var band:=cylinder(root,size.x*.025,radial*1.01,Color(bands[i].color),Vector3((float(i)/maxf(bands.size()-1,1)-.5)*size.x*.45,0,0))
				band.rotation.z=PI*.5
		else:
			var stripe:=cylinder(root,size.x*.045,radial*1.01,METAL,Vector3(size.x*.22,0,0));stripe.rotation.z=PI*.5
	elif family in ["C","polar_cap"]:
		if str(model.get("passive_family",""))=="film":box(root,size*Vector3(.72,.8,.7),Color("b96c48"))
		else:
			cylinder(root,size.y*.75,minf(size.x,size.z)*.35,Color("28556c"))
			cylinder(root,size.y*.025,minf(size.x,size.z)*.35,METAL,Vector3(0,size.y*.39,0))
			if family=="polar_cap":box(root,Vector3(size.x*.12,size.y*.67,size.z*.02),Color("c8d8df"),Vector3(size.x*.12,0,size.z*.34))
	elif family in ["LED","photodiode","io_rgb"]:
		var color:=Color(str(model.get("color","ed655d"))) if family!="photodiode" else Color("84b1cf")
		cylinder(root,size.y*.08,minf(size.x,size.z)*.4,DARK,Vector3(0,-size.y*.32,0))
		var globe:=sphere(root,minf(size.x,size.z)*.32,color.darkened(.5),Vector3(0,size.y*.08,0));globe.name="Lamp"
		globe.scale.y=size.y*.64/(minf(size.x,size.z)*.64)
		globe.set_meta("lamp_color",color)
	elif family in ["L","variable_inductor","signal_transformer"]:
		box(root,size*Vector3(.72,.6,.64),Color("46525a"))
		for i in 8:
			var ring:=TorusMesh.new();ring.inner_radius=minf(size.y,size.z)*.24;ring.outer_radius=minf(size.y,size.z)*.37;ring.rings=16;ring.ring_segments=6
			var winding:=mesh(root,ring,COPPER,Vector3((i-3.5)*size.x*.075,0,0));winding.rotation.z=PI*.5
	elif family in ["button","toggle","pot","variable_resistor","variable_cap","io_encoder","io_selector","io_joystick","io_slider"]:
		box(root,size*Vector3(.76,.55,.7),DARK,Vector3(0,-size.y*.15,0))
		var control: Node3D
		if family=="io_slider":control=box(root,size*Vector3(.14,.45,.6),METAL,Vector3(0,size.y*.2,0))
		elif family in ["toggle","io_joystick"]:
			control=cylinder(root,size.y*.68,minf(size.x,size.z)*.07,METAL,Vector3(0,size.y*.1,0))
			if family=="io_joystick":sphere(control,minf(size.x,size.z)*.22,DARK,Vector3(0,size.y*.3,0))
		else:
			control=cylinder(root,size.y*.35,minf(size.x,size.z)*.25,Color("ca6159") if family=="button" else METAL,Vector3(0,size.y*.23,0))
			box(control,Vector3(size.x*.04,size.y*.015,size.z*.28),DARK,Vector3(0,size.y*.18,-size.z*.07))
		control.name="Input";control.set_meta("rest",control.position)
	elif family in ["V","portable_source"]:
		box(root,size*Vector3(.74,.83,.78),Color("31556a"))
		box(root,size*Vector3(.74,.07,.8),COPPER,Vector3(0,size.y*.3,0))
		mark(root,E.Values.format_value(float(model.get("value",5.0)),"V"),Vector3(0,size.y*.43,0),size.x*.085)
	elif family in ["speaker","buzzer"]:
		cylinder(root,size.y*.65,minf(size.x,size.z)*.43,DARK)
		var cone:=CylinderMesh.new();cone.bottom_radius=minf(size.x,size.z)*.36;cone.top_radius=minf(size.x,size.z)*.1;cone.height=size.y*.18
		mesh(root,cone,Color("586877"),Vector3(0,size.y*.34,0))
		sphere(root,minf(size.x,size.z)*.1,DARK,Vector3(0,size.y*.34,0))
	elif family in ["bjt","mosfet","jfet","regulator"]:
		box(root,size*Vector3(.62,.8,.45),DARK)
		box(root,size*Vector3(.56,.2,.12),METAL,Vector3(0,size.y*.31,-size.z*.28))
		cylinder(root,size.y*.02,minf(size.x,size.z)*.06,DARK,Vector3(0,size.y*.42,-size.z*.28))
	elif family in ["io_motor","io_vibration","io_servo"]:
		if family=="io_servo":box(root,size*Vector3(.7,.7,.7),Color("356a99"))
		else:cylinder(root,size.y*.72,minf(size.x,size.z)*.38,METAL)
		var rotor:=Node3D.new();rotor.name="Rotor";root.add_child(rotor)
		cylinder(rotor,size.y*.24,minf(size.x,size.z)*.09,METAL,Vector3(0,size.y*.4,0))
		box(rotor,size*Vector3(.62,.04,.10),Color("e6bf71"),Vector3(0,size.y*.49,0))
	elif family in ["spi_display","seven_segment","io_graphic","hd44780","ssd1306","ili9341","xpt2046","ws2812","io_pixels","io_bar","io_matrix","io_keypad"]:
		box(root,size*Vector3(.9,.62,.82),Color("316455"))
		# Existing physical I/O renderer: persistent render target, refresh only
		# when solved state changes. Never create catalogue thumbnail viewports.
		var surface:=Surface.new();surface.name="LiveSurface";surface.position.y=size.y*.34;root.add_child(surface)
		surface.command_requested.connect(func(command):root.emit_signal("input_requested",command))
	elif family=="solar_panel":
		box(root,size*Vector3(.9,.5,.9),METAL)
		for row in 2:
			for col in 3:box(root,size*Vector3(.25,.04,.37),Color("244477"),Vector3((col-1)*size.x*.28,size.y*.28,(row-.5)*size.z*.42))
	elif family in ["native_controller","controller","module","io_bridge","io_relay","relay"]:
		var pcb: bool=model.get("category","")=="PCB" or family in ["native_controller","controller","io_bridge","io_relay","relay"]
		box(root,size*Vector3(.82,.3 if pcb else .7,.72),Color("2e7059") if pcb else DARK)
		if pcb:
			box(root,size*Vector3(.3,.3,.35),DARK,Vector3(0,size.y*.27,0))
			box(root,size*Vector3(.18,.35,.27),METAL,Vector3(-size.x*.28,size.y*.22,0))
			for i in 3:cylinder(root,size.y*.34,minf(size.x,size.z)*.055,METAL,Vector3(size.x*.27,size.y*.22,(i-1)*size.z*.17))
			if family=="module":_pcb_details(root,part,definitions,size)
		mark(root,str(model.get("name","")).split(" ")[0],Vector3(0,size.y*.46,0),size.x*.045)
	else:
		box(root,size*Vector3(.76,.7,.66),DARK)
		cylinder(root,size.y*.025,minf(size.x,size.z)*.05,Color("dfc47a"),Vector3(-size.x*.28,size.y*.37,-size.z*.2))
		mark(root,str(model.get("name","")).split(" ")[0],Vector3(0,size.y*.38,0),size.x*.05)
	for terminal in E.terminals(part,definitions):
		var at: Vector3=terminal.position
		var inside:=Vector3(at.x*.65,at.y,at.z*.64)
		line(root,inside,at,minf(size.x,minf(size.y,size.z))*.035,METAL)
		var tip:=sphere(root,minf(size.x,minf(size.y,size.z))*.045,Color("d8bd7a"),at)
		tip.name="Terminal_"+str(terminal.id);tip.set_meta("pin",terminal.id)
		if terminal.id in ["p0","p1"] and model.get("kind","") in ["V","portable_source","polar_cap","LED","D"]:
			mark(root,"+" if terminal.id=="p0" else "−",at+Vector3(0,size.y*.12,0),minf(size.x,size.z)*.12)
	return root

static func _pcb_details(root: Node3D,part: Dictionary,definitions: Dictionary,size: Vector3) -> void:
	var bp: Dictionary=definitions.get(str(part.get("parameters",{}).get("catalog_id","")),{})
	var layout: Array=bp.get("layout",{}).get("parts",[])
	var rows:=maxi(1,int(bp.get("layout",{}).get("rows",30)))
	for p in layout:
		var hole:=str(p.get("a","A1"));var column:=float(int(hole.substr(1))-1)/rows-.5
		var bank:=-.2 if hole.left(1) in "PNABCDE" else .2
		box(root,Vector3(size.x*.07,size.y*.2,size.z*.10),Color("ba9a6e") if str(p.get("type","")).begins_with("r") else DARK,Vector3(column*size.x*.75,size.y*.28,bank*size.z))

static func update_state(root: Node3D,measurement: Dictionary,input_state: Dictionary={}) -> void:
	var state: Dictionary=measurement.get("device_state",{})
	var kind:=str(root.get_meta("kind",""))
	var lamp:=root.get_node_or_null("Lamp") as MeshInstance3D
	if lamp!=null:
		var color: Color=lamp.get_meta("lamp_color",Color("ef665b"))
		var material:=lamp.material_override as StandardMaterial3D
		var brightness:=clampf(float(measurement.get("brightness",0)),0,1)
		if kind=="io_rgb" and state.get("levels",[]).size()==3:
			color=Color(float(state.levels[0]),float(state.levels[1]),float(state.levels[2]));brightness=maxf(color.r,maxf(color.g,color.b))
		material.albedo_color=color.darkened(.65*(1-brightness));material.emission_enabled=brightness>.001;material.emission=color;material.emission_energy_multiplier=brightness*1.5
	var input:=root.get_node_or_null("Input") as Node3D
	if input!=null:
		var values: Dictionary=input_state.get("state",input_state)
		input.position=input.get_meta("rest",Vector3.ZERO)
		if kind=="toggle":input.rotation.z=-.4 if values.get("pressed",false) else .4
		elif kind=="button":input.position.y-=float(root.get_meta("size",Vector3.ONE).y)*(.1 if values.get("pressed",false) else 0)
		elif kind=="io_slider":input.position.x=(float(values.get("x",.5))-.5)*float(root.get_meta("size",Vector3.ONE).x)*.6
		else:input.rotation.y=(float(values.get("setting",.5))-.5)*PI*1.5
	var rotor:=root.get_node_or_null("Rotor") as Node3D
	if rotor!=null:rotor.rotation.y=deg_to_rad(float(state.get("angle",90))) if kind=="io_servo" else float(state.get("angle",0))
	var surface:=root.get_node_or_null("LiveSurface")
	if surface!=null and surface.is_node_ready():
		var values: Dictionary=input_state.get("state",input_state)
		surface.present(kind,state,values)
		var size: Vector3=root.get_meta("size",Vector3.ONE)
		surface.scale=Vector3(size.x*.78/surface.physical_size.x,1.0,size.z*.68/surface.physical_size.y)

static func mesh(parent: Node3D,shape: Mesh,color: Color,at: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var node:=MeshInstance3D.new();node.mesh=shape;node.position=at
	var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=.65
	node.material_override=material;parent.add_child(node);return node
static func box(parent: Node3D,size: Vector3,color: Color,at: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var shape:=BoxMesh.new();shape.size=size;return mesh(parent,shape,color,at)
static func cylinder(parent: Node3D,height: float,radius: float,color: Color,at: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var shape:=CylinderMesh.new();shape.top_radius=radius;shape.bottom_radius=radius;shape.height=height;shape.radial_segments=24;return mesh(parent,shape,color,at)
static func sphere(parent: Node3D,radius: float,color: Color,at: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var shape:=SphereMesh.new();shape.radius=radius;shape.height=radius*2;shape.radial_segments=16;shape.rings=8;return mesh(parent,shape,color,at)
static func line(parent: Node3D,a: Vector3,b: Vector3,radius: float,color: Color) -> void:
	var delta:=b-a
	if delta.length()<1e-9:return
	var node:=cylinder(parent,delta.length(),radius,color,(a+b)*.5)
	node.quaternion=Quaternion(Vector3.UP,delta.normalized())
static func mark(parent: Node3D,text: String,at: Vector3,height: float) -> Label3D:
	var label:=Label3D.new();label.text=text;label.position=at;label.rotation.x=-PI*.5;label.font_size=40;label.pixel_size=height/40.0;label.modulate=Color("e2e7df");label.outline_size=0;parent.add_child(label);return label
