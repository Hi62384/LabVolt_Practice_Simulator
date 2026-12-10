extends RefCounted
## Dimension-aware package families. The canonical catalogue supplies markings,
## resistor bands, pin count and polarity; electrical ratings never follow scale.
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Bands=preload("res://scripts/electronics/component_shop_ui/resistor_bands.gd")
const Surface=preload("res://scripts/io_devices/physical_surface.gd")
const SurfaceLayout=preload("res://scripts/pcb_design/surface_layout.gd")
const PackageGeometry=preload("res://scripts/package_editor/package_geometry.gd")
const Copper=preload("res://scripts/pcb_design/design.gd")
const Substrate=preload("res://scripts/pcb_design/substrate.gd")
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
	var axial_y:=E.axial_center(model,size)
	root.set_meta("kind",kind);root.set_meta("size",size)
	if family=="fuse":
		var radius:=minf(size.y,size.z)*.30
		var shell:=cylinder(root,size.x*.62,radius,Color("d7e6e5"),Vector3(0,axial_y,0));shell.rotation.z=PI*.5
		var glass:=shell.material_override as StandardMaterial3D
		glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;glass.albedo_color=Color(.75,.88,.87,.38);glass.roughness=.19
		line(root,Vector3(-size.x*.31,axial_y,0),Vector3(size.x*.31,axial_y,0),radius*.12,COPPER)
		for side in [-1.0,1.0]:
			var cap:=cylinder(root,size.x*.10,radius*1.05,METAL,Vector3(side*size.x*.31,axial_y,0));cap.rotation.z=PI*.5
	elif family in ["R","D","diode","zener","tvs"]:
		var body_color: Color=Color("c8aa7a") if family=="R" else Color("ba6d49") if family=="zener" else DARK
		var body:=cylinder(root,size.x*.64,radial,body_color,Vector3(0,axial_y,0))
		body.rotation.z=PI*.5
		if family=="R":
			var bands:=Bands.bands(float(model.get("value",1000)),float(model.get("resistance_tolerance",.05)))
			for i in bands.size():
				var band:=cylinder(root,size.x*.025,radial*1.01,Color(bands[i].color),Vector3((float(i)/maxf(bands.size()-1,1)-.5)*size.x*.45,axial_y,0))
				band.rotation.z=PI*.5
		else:
			var stripe:=cylinder(root,size.x*.045,radial*1.01,METAL,Vector3(size.x*.22,axial_y,0));stripe.rotation.z=PI*.5
	elif family in ["C","polar_cap"]:
		if str(model.get("passive_family",""))=="ceramic":
			var radius:=minf(size.x*.42,size.y*.49)
			var disc:=cylinder(root,size.z*.36,radius,Color("d2a054"),Vector3(0,-size.y*.5+radius,0))
			disc.rotation.x=PI*.5
			var printed:=mark(root,str(E.Values.format_value(float(model.get("value",.000001)),"F")),Vector3(0,-size.y*.5+radius,size.z*.185),radius*.3)
			printed.rotation.x=0.0
		elif str(model.get("passive_family",""))=="film":
			box(root,size*Vector3(.72,1.0,.7),Color("b96c48"))
			mark(root,E.Values.format_value(float(model.get("value",.000001)),"F"),Vector3(0,size.y*.501,0),size.x*.08)
		else:
			var radius:=minf(size.x,size.z)*.42
			var end_height:=minf(size.y*.06,radius*.12)
			var sleeve_color:=Color("373b3d") if model.get("passive_family","")=="supercap" else Color("56647b") if model.get("passive_family","")=="bipolar" else Color("28556c")
			cylinder(root,size.y-2.0*end_height,radius,sleeve_color)
			cylinder(root,end_height,radius*.97,DARK,Vector3(0,-size.y*.5+end_height*.5,0))
			cylinder(root,end_height,radius*.96,METAL,Vector3(0,size.y*.5-end_height*.5,0))
			if family=="polar_cap":
				box(root,Vector3(radius*.24,size.y*.82,radius*.035),Color("c8d8df"),Vector3(0,0,radius*.995))
				for turn in [0.0,PI*.5]:
					var vent:=box(root,Vector3(radius*1.15,end_height*.08,radius*.035),Color("697680"),Vector3(0,size.y*.501,0))
					vent.rotation.y=turn
	elif family in ["LED","photodiode","io_rgb"]:
		var color:=Color(str(model.get("color","ed655d"))) if family!="photodiode" else Color("84b1cf")
		var radius:=minf(minf(size.x,size.z)*.36,size.y*.34)
		var base_height:=minf(size.y*.18,radius*.4)
		var barrel_height:=maxf(size.y-base_height-radius,.00001)
		cylinder(root,base_height,minf(radius*1.12,minf(size.x,size.z)*.48),DARK,Vector3(0,-size.y*.5+base_height*.5,0))
		var lamp:=cylinder(root,barrel_height,radius,color.darkened(.75),Vector3(0,-size.y*.5+base_height+barrel_height*.5,0));lamp.name="Lamp"
		lamp.set_meta("lamp_color",color)
		var cap:=sphere(root,radius,color.darkened(.75),Vector3(0,size.y*.5-radius,0))
		cap.material_override=lamp.material_override
		if family in ["LED","io_rgb"]:
			var light:=OmniLight3D.new()
			light.name="OpticalLight"
			light.position=Vector3(0,size.y*.48,0)
			light.light_color=color
			light.light_energy=0.0
			light.omni_range=maxf(.015,radius*4.0)
			light.omni_attenuation=2.0
			light.shadow_enabled=false
			light.visible=false
			root.add_child(light)
			var halo:=MeshInstance3D.new()
			halo.name="OpticalHalo"
			var quad:=QuadMesh.new()
			quad.size=Vector2.ONE*maxf(.001,radius*4.0)
			halo.mesh=quad
			halo.position=light.position
			var gradient:=Gradient.new()
			gradient.set_color(0,Color.WHITE)
			gradient.set_color(1,Color(1,1,1,0))
			gradient.add_point(.28,Color(1,1,1,.22))
			var texture:=GradientTexture2D.new()
			texture.width=64;texture.height=64
			texture.gradient=gradient
			texture.fill=GradientTexture2D.FILL_RADIAL
			texture.fill_from=Vector2(.5,.5);texture.fill_to=Vector2(1,.5)
			var halo_material:=StandardMaterial3D.new()
			halo_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			halo_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			halo_material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
			halo_material.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
			halo_material.albedo_texture=texture
			halo_material.albedo_color=Color(color.r,color.g,color.b,0.0)
			halo.material_override=halo_material
			halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			halo.visible=false
			root.add_child(halo)
		# The round lens never stretches into an ellipsoid.
		(lamp.material_override as StandardMaterial3D).roughness=.28
	elif family=="signal_transformer":
		box(root,size*Vector3(.76,.9,.82),Color("53616a"),Vector3(0,-size.y*.05,0))
		for side in [-1.0,1.0]:
			var winding_color: Color=COPPER if side<0 else Color("d8ab56")
			for turn in 5:
				var ring:=TorusMesh.new()
				ring.inner_radius=minf(size.y,size.z)*.23;ring.outer_radius=minf(size.y,size.z)*.36;ring.rings=16;ring.ring_segments=8
				var winding:=mesh(root,ring,winding_color,Vector3(side*size.x*.2+(turn-2)*size.x*.035,0,0));winding.rotation.z=PI*.5
		for side in [-1.0,1.0]:box(root,size*Vector3(.78,.1,.87),DARK,Vector3(0,side*size.y*.44,0))
	elif family=="L":
		box(root,size*Vector3(.72,.6,.64),Color("46525a"),Vector3(0,axial_y,0))
		for i in 8:
			var ring:=TorusMesh.new();ring.inner_radius=minf(size.y,size.z)*.24;ring.outer_radius=minf(size.y,size.z)*.37;ring.rings=16;ring.ring_segments=6
			var winding:=mesh(root,ring,COPPER,Vector3((i-3.5)*size.x*.075,axial_y,0));winding.rotation.z=PI*.5
	elif family in ["button","toggle","pot","variable_resistor","variable_cap","variable_inductor","io_encoder","io_selector","io_joystick","io_slider"]:
		box(root,size*Vector3(.76,.65,.7),DARK,Vector3(0,-size.y*.175,0))
		var control: Node3D
		if family=="io_slider":
			box(root,size*Vector3(.66,.04,.09),Color("10191e"),Vector3(0,size.y*.17,0))
			for i in 7:box(root,size*Vector3(.008,.018,.07),METAL,Vector3((i-3)*size.x*.09,size.y*.19,size.z*.23))
			control=box(root,size*Vector3(.14,.35,.45),METAL,Vector3(0,size.y*.2,0))
		elif family in ["toggle","io_joystick"]:
			control=cylinder(root,size.y*.46,minf(size.x,size.z)*.07,METAL,Vector3(0,size.y*.17,0))
			if family=="io_joystick":sphere(control,minf(minf(size.x,size.z)*.22,size.y*.14),DARK,Vector3(0,size.y*.16,0))
		else:
			control=cylinder(root,size.y*.35,minf(size.x,size.z)*.25,Color("ca6159") if family=="button" else METAL,Vector3(0,size.y*.23,0))
			box(control,Vector3(size.x*.04,size.y*.015,size.z*.28),DARK,Vector3(0,size.y*.18,-size.z*.07))
		if family in ["pot","variable_resistor","variable_cap","variable_inductor","io_encoder","io_selector"]:
			cylinder(root,size.y*.06,minf(size.x,size.z)*.34,Color("8b969a"),Vector3(0,size.y*.18,0))
			if family=="variable_inductor":
				for i in 4:box(root,size*Vector3(.055,.04,.52),COPPER,Vector3((i-1.5)*size.x*.12,size.y*.175,0))
		control.name="Input";control.set_meta("rest",control.position)
	elif family in ["V","portable_source"]:
		box(root,size*Vector3(.74,.765,.78),Color("31556a"),Vector3(0,-size.y*.1175,0))
		box(root,size*Vector3(.744,.07,.784),COPPER,Vector3(0,size.y*.3,0))
		box(root,size*Vector3(.74,.065,.78),Color("31556a"),Vector3(0,size.y*.3675,0))
		for side in [-1.0,1.0]:
			cylinder(root,size.y*.08,minf(size.x,size.z)*.10,METAL,Vector3(side*size.x*.24,size.y*.40,0))
		if family=="portable_source":
			box(root,size*Vector3(.26,.06,.32),Color("182b36"),Vector3(0,size.y*.41,-size.z*.18))
			cylinder(root,size.y*.10,minf(size.x,size.z)*.09,Color("d8a863"),Vector3(0,size.y*.4,size.z*.22))
		var display:=mark(root,E.Values.format_slider_value(float(model.get("value",5.0)),"V"),Vector3(0,size.y*.453,-size.z*.18 if family=="portable_source" else 0.0),size.x*.075)
		display.name="SourceDisplay"
	elif family in ["buzzer","piezo"]:
		var radius:=minf(size.x,size.z)*.42
		cylinder(root,size.y*.90,radius,DARK,Vector3(0,-size.y*.05,0))
		cylinder(root,size.y*.08,radius*.93,Color("53626c"),Vector3(0,size.y*.44,0))
		cylinder(root,size.y*.015,radius*.18,Color("101820"),Vector3(0,size.y*.485,0))
	elif family=="speaker":
		cylinder(root,size.y*.73,minf(size.x,size.z)*.43,DARK,Vector3(0,-size.y*.135,0))
		var cone:=CylinderMesh.new();cone.bottom_radius=minf(size.x,size.z)*.36;cone.top_radius=minf(size.x,size.z)*.1;cone.height=size.y*.18
		mesh(root,cone,Color("586877"),Vector3(0,size.y*.34,0))
		sphere(root,minf(minf(size.x,size.z)*.1,size.y*.14),DARK,Vector3(0,size.y*.34,0))
	elif family=="photoresistor":
		var radius:=minf(size.x,size.z)*.39
		cylinder(root,size.y*.85,radius,Color("d6b979"),Vector3(0,-size.y*.075,0))
		for i in 5:
			box(root,Vector3(radius*1.5,size.y*.025,radius*.10),Color("684326"),Vector3(0,size.y*.37,(i-2)*radius*.28))
			if i<4:box(root,Vector3(radius*.10,size.y*.025,radius*.28),Color("684326"),Vector3((.7 if i%2==0 else -.7)*radius,size.y*.37,(i-1.5)*radius*.28))
	elif family in ["quartz","oscillator"]:
		box(root,size*Vector3(.76,.85,.67),METAL,Vector3(0,-size.y*.075,0))
		box(root,size*Vector3(.7,.06,.60),Color("e0e5e6"),Vector3(0,size.y*.38,0))
		mark(root,str(model.get("name","XTAL")).split(" ")[0],Vector3(0,size.y*.42,0),minf(size.x,size.z)*.18)
	elif family in ["bjt","mosfet","jfet","regulator"]:
		var package:=str(model.get("footprint",{}).get("package",""))
		if (family=="bjt" and not package.contains("220")) or package.contains("92"):
			cylinder(root,size.y*.90,minf(size.x,size.z)*.33,DARK,Vector3(0,-size.y*.05,0))
			box(root,size*Vector3(.60,.82,.14),DARK,Vector3(0,-size.y*.05,size.z*.21))
		else:box(root,size*Vector3(.62,.9,.45),DARK,Vector3(0,-size.y*.05,0))
		box(root,size*Vector3(.56,.2,.12),METAL,Vector3(0,size.y*.31,-size.z*.28))
		cylinder(root,size.y*.02,minf(size.x,size.z)*.06,DARK,Vector3(0,size.y*.42,-size.z*.28))
	elif family in ["io_motor","io_vibration","io_servo"]:
		if family=="io_servo":box(root,size*Vector3(.7,.8,.7),Color("356a99"),Vector3(0,-size.y*.1,0))
		else:cylinder(root,size.y*.80,minf(size.x,size.z)*.38,METAL,Vector3(0,-size.y*.1,0))
		var rotor:=Node3D.new();rotor.name="Rotor";root.add_child(rotor)
		cylinder(rotor,size.y*.24,minf(size.x,size.z)*.09,METAL,Vector3(0,size.y*.4,0))
		box(rotor,size*Vector3(.62,.04,.10),Color("e6bf71"),Vector3(0,size.y*.49,0))
	elif family in ["spi_display","seven_segment","io_graphic","hd44780","hd44780_20x4","ssd1306","ili9341","xpt2046","ws2812","io_pixels","io_bar","io_matrix","io_keypad"]:
		box(root,size*Vector3(.9,.80,.82),Color("316455"),Vector3(0,-size.y*.1,0))
		# Existing physical I/O renderer: persistent render target, refresh only
		# when solved state changes. Never create catalogue thumbnail viewports.
		var surface:=Surface.new();surface.name="LiveSurface";surface.position.y=size.y*.34;root.add_child(surface)
		surface.command_requested.connect(func(command):root.emit_signal("input_requested",command))
	elif family=="solar_panel":
		box(root,size*Vector3(.9,.75,.9),METAL,Vector3(0,-size.y*.125,0))
		for row in 2:
			for col in 3:box(root,size*Vector3(.25,.04,.37),Color("244477"),Vector3((col-1)*size.x*.28,size.y*.28,(row-.5)*size.z*.42))
	elif family in ["native_controller","controller","module","io_bridge","io_relay","relay","bridge"]:
		var pcb: bool=model.get("category","")=="PCB" or family in ["native_controller","controller","io_bridge","io_relay","relay"]
		if family=="module" and pcb:
			_pcb_substrate(root,definitions.get(str(part.parameters.catalog_id),{}),size)
		else:box(root,size*Vector3(.82,.3 if pcb else .85,.72),Color("2e7059") if pcb else DARK,Vector3(0,-size.y*(.35 if pcb else .075),0))
		if family in ["relay","io_relay"]:
			box(root,size*Vector3(.69,.68,.63),Color("39799b"),Vector3(0,size.y*.13,0))
			mark(root,"RELAY",Vector3(0,size.y*.48,0),minf(size.x,size.z)*.13)
		elif family=="bridge":
			box(root,size*Vector3(.72,.09,.69),Color("4d565c"),Vector3(0,size.y*.43,0))
			cylinder(root,size.y*.02,minf(size.x,size.z)*.08,METAL,Vector3(0,size.y*.485,0))
		elif pcb and family!="module":
			box(root,size*Vector3(.3,.3,.35),DARK,Vector3(0,size.y*.27,0))
			box(root,size*Vector3(.18,.35,.27),METAL,Vector3(-size.x*.28,size.y*.22,0))
			for i in 3:cylinder(root,size.y*.34,minf(size.x,size.z)*.055,METAL,Vector3(size.x*.27,size.y*.22,(i-1)*size.z*.17))
		if family=="module":_pcb_details(root,part,definitions,size)
		if family=="native_controller":
			var board_name:=str(model.get("board",""))
			var housing: Color=Color("407f80") if board_name=="pico" else Color("315e97")
			box(root,size*Vector3(.87,.16,.79),housing,Vector3(0,-size.y*.32,0))
			for side in [-1.0,1.0]:
				box(root,size*Vector3(.81,.17,.09),DARK,Vector3(0,-size.y*.13,side*size.z*.37))
			for row in 2:
				for column in 4:
					box(root,size*Vector3(.045,.035,.055),Color("bdab82"),Vector3((column-1.5)*size.x*.10,size.y*.13,(row*2-1)*size.z*.19))
			var lamp:=box(root,size*Vector3(.05,.03,.06),Color("745d2e"),Vector3(size.x*.27,size.y*.40,size.z*.26));lamp.name="Lamp"
			lamp.set_meta("lamp_color",Color("f5bb4d"));root.set_meta("indicator_pin","D13" if model.get("board","") in ["uno","nano"] else "GP25")
		mark(root,str(model.get("name","")).split(" ")[0],Vector3(0,size.y*(-.38 if family=="module" and pcb else .46),size.z*.3),size.x*.045)
	else:
		# Canonical IC packages retain their own markings and pin layout.
		var package:=str(model.get("footprint",{}).get("package","")).to_upper()
		var body_width:=.66 if package.begins_with("DIP") else .76
		box(root,size*Vector3(.78,.78,body_width),DARK,Vector3(0,-size.y*.11,0))
		box(root,size*Vector3(.69,.07,body_width*.9),Color("36434a"),Vector3(0,size.y*.30,0))
		cylinder(root,size.y*.025,minf(size.x,size.z)*.05,Color("dfc47a"),Vector3(-size.x*.28,size.y*.35,-size.z*.2))
		var title:=str(model.get("name","")).split(" ")[0].left(15)
		mark(root,title,Vector3(0,size.y*.36,0),minf(size.x*.44/maxf(1.0,float(title.length())),size.z*.17))
	for terminal in E.terminals(part,definitions):
		var at: Vector3=terminal.position
		var inside:=_lead_origin(model,family,size,at)
		var lead_radius:=minf(size.x,minf(size.y,size.z))*.025
		line(root,inside,at,lead_radius,METAL)
		var tip:=sphere(root,minf(size.x,minf(size.y,size.z))*.045,Color("d8bd7a"),at)
		(tip.material_override as StandardMaterial3D).metallic=.65
		tip.name="Terminal_"+str(terminal.id);tip.set_meta("pin",terminal.id)
		if terminal.id in ["p0","p1"] and model.get("kind","") in ["V","portable_source","polar_cap","LED","D"]:
			mark(root,"+" if terminal.id=="p0" else "−",at+Vector3(0,size.y*.12,0),minf(size.x,size.z)*.12)
	return root

## Route each connector into the actual package instead of assuming that
## every body fills the same fraction of the rectangular selection bounds.
static func _lead_origin(model: Dictionary,family: String,size: Vector3,at: Vector3) -> Vector3:
	var inside:=Vector3(at.x*.55,at.y,at.z*.4)
	var radial:=minf(size.x,size.z)
	var radius:=0.0
	match family:
		"R","D","diode","zener","tvs","fuse","L":
			inside.x=at.x*.59
			inside.y=E.axial_center(model,size)
			return inside
		"LED","photodiode","io_rgb":
			radius=minf(radial*.36,size.y*.34)
			inside.y=-size.y*.5+minf(size.y*.18,radius*.4)*.5
		"C","polar_cap":
			if model.get("passive_family","")=="film":return inside
			if model.get("passive_family","")=="ceramic":
				var disc_radius:=minf(size.x*.42,size.y*.49)
				return Vector3(clampf(at.x,-disc_radius*.5,disc_radius*.5),-size.y*.5+disc_radius,0)
			radius=radial*.42
			inside.y=-size.y*.35
		"buzzer","piezo","speaker","photoresistor","io_motor","io_vibration":
			radius=radial*.33
			inside.y=clampf(inside.y,-size.y*.4,size.y*.1)
		"native_controller","controller","io_bridge","io_relay","relay":
			inside.y=-size.y*.28
		"module":
			if model.get("category","")=="PCB":
				inside.y=-size.y*.5+minf(size.y*.2,.0016)*.5
				inside.x=at.x*.94
				inside.z=at.z*.94
	if radius>0.0:
		var radial_position:=Vector2(inside.x,inside.z).limit_length(radius*.8)
		inside.x=radial_position.x;inside.z=radial_position.y
	return inside

## Public physical description only. Circuit nodes, wires, source code, images
## and private device state never enter another player's package definition.
static func public_definition(bp: Dictionary,definitions: Dictionary={}) -> Dictionary:
	var out: Dictionary={"name":str(bp.get("name","Custom IC")),"package":str(bp.get("package","IC")),"pins":[]}
	for key in ["revision","marking","orientation_marker","pin_grid"]:
		if bp.has(key):out[key]=bp[key]
	if bp.has("footprint"):
		out.footprint={}
		for key in ["width","height","color","body_height_mm","thickness_mm"]:
			if bp.footprint.has(key):out.footprint[key]=bp.footprint[key]
	for pin in bp.get("pins",[]):
		var safe: Dictionary={"name":str(pin.get("name","Pin"))}
		for key in ["id","role","connector"]:
			if pin.has(key):safe[key]=pin[key]
		if pin.has("position"):safe.position={"x":int(pin.position.x),"y":int(pin.position.y)}
		out.pins.append(safe)
	out.visual_parts=_visual_parts(bp,definitions)
	if Copper.active(bp):out.visual_outline=bp.pcb_design.outline.duplicate(true)
	return out

static func _package_size(bp: Dictionary) -> Vector3:
	var size:=E.default_dimensions(E.Custom.catalog_entry(bp))
	var footprint: Dictionary=bp.get("footprint",{})
	if not footprint.is_empty():size=Vector3(float(footprint.get("width",8))*.00254,maxf(.005,float(footprint.get("body_height_mm",25))*.001),float(footprint.get("height",8))*.00254)
	return size

static func _visual_parts(bp: Dictionary,definitions: Dictionary) -> Array:
	var result: Array=[]
	var size:=_package_size(bp)
	var layout: Array=bp.get("layout",{}).get("parts",[])
	var placements: Dictionary={}
	for record in layout:placements[record.id]=record
	var view:=Rect2(-Vector2(size.x,size.z)*.5,Vector2(size.x,size.z))
	var top:=-size.y*.5+minf(size.y*.2,float(bp.get("footprint",{}).get("thickness_mm",1.6))*.001) if bp.get("package","")=="PCB" else size.y*.35
	var visible: Array=bp.get("parts",[]).filter(func(p):return SurfaceLayout.visible(bp,str(p.id)))
	for index in visible.size():
		var source: Dictionary=visible[index]
		var child:=E.make_part(str(source.type),Vector3.ZERO,definitions)
		if child.is_empty():continue
		var shape:=Rect2(Vector2.ZERO,Vector2.ONE)
		var turns:=0
		if bp.get("surface_layout",{}).has(source.id):
			var record: Dictionary=bp.surface_layout[source.id]
			shape=SurfaceLayout.view_rect(bp,record,str(source.type),definitions,view)
			turns=posmod(int(record.turns)+int(bp.get("orientation_turns",0)),4)
		elif Copper.active(bp):
			var points: Array=[]
			for pad_id in bp.pcb_design.pads:
				if str(pad_id).begins_with("p:"+str(source.id)+":"):points.append(_copper_point(bp,bp.pcb_design.pads[pad_id].position,size,0))
			if not points.is_empty():
				shape=Rect2(Vector2(points[0].x,points[0].z),Vector2.ZERO)
				for point in points:shape=shape.expand(Vector2(point.x,point.z))
				shape=shape.grow(minf(size.x,size.z)*.045)
			else:shape=Rect2(Vector2(-size.x*.1,-size.z*.1),Vector2(size.x*.2,size.z*.2))
		elif placements.has(source.id):
			var record: Dictionary=placements[source.id]
			var pins: Array=record.get("pins",[record.get("a","A1"),record.get("b","F1")])
			var center:=Vector2.ZERO
			for pin in pins:
				var point:=PackageGeometry.grid(str(pin))
				center+=Vector2((float(point.x+.5)/maxf(1,float(bp.get("layout",{}).get("rows",30)))-.5)*size.x*.9,(float(posmod(point.y,12)+.5)/12.0-.5)*size.z*.9)
			center/=maxi(1,pins.size())
			var extent:=Vector2(minf(size.x*.24,float(child.dimensions[0])),minf(size.z*.32,float(child.dimensions[2])))
			shape=Rect2(center-extent*.5,extent)
		else:
			var columns:=maxi(1,ceili(sqrt(float(visible.size()))))
			var extent:=Vector2(size.x/columns,size.z/columns)*.75
			var center:=Vector2((float(index%columns)+.5)/columns-.5,(float(index/columns)+.5)/columns-.5)*Vector2(size.x,size.z)
			shape=Rect2(center-extent*.5,extent)
		var height:=minf(float(child.dimensions[1]),size.y*(.75 if bp.get("package","")=="PCB" else .15))
		var footprint:=shape.size*.88
		if turns%2==1:footprint=Vector2(footprint.y,footprint.x)
		var dimensions:=Vector3(maxf(.0005,footprint.x),maxf(.0005,height),maxf(.0005,footprint.y))/size
		var position:=Vector3(shape.get_center().x,top+height*.5,shape.get_center().y)/size
		result.append({"id":str(source.id),"type":str(source.type),"dimensions":[dimensions.x,dimensions.y,dimensions.z],"position":[position.x,position.y,position.z],"rotation":[0,-turns*90,0]})
	return result

static func _pcb_details(root: Node3D,part: Dictionary,definitions: Dictionary,size: Vector3) -> void:
	var bp: Dictionary=definitions.get(str(part.get("parameters",{}).get("catalog_id","")),{})
	# Full authoring definitions derive their geometry from validated layout.
	# A peer receives only the server-generated normalized physical records.
	var records: Array=bp.get("visual_parts",[]) if not bp.has("parts") else _visual_parts(bp,definitions)
	for index in records.size():
		var record: Dictionary=records[index]
		var child:=E.make_part(str(record.type),Vector3.ZERO,definitions)
		if child.is_empty():continue
		var dimensions:=E._vector(record.dimensions)*size
		child.id=str(record.id);child.dimensions=[dimensions.x,dimensions.y,dimensions.z]
		var node:=create(child,definitions)
		node.position=E._vector(record.position)*size
		node.rotation=E._vector(record.rotation)*PI/180.0
		node.set_meta("nested_id",str(record.id))
		node.name="Component_"+str(index)
		node.connect("input_requested",_nested_input.bind(root,str(record.id)))
		root.add_child(node)

static func _nested_input(command: Dictionary,root: Node3D,id: String) -> void:
	var routed:=command.duplicate(true)
	routed.device_path=id+("/"+str(command.device_path) if command.has("device_path") else "")
	root.emit_signal("input_requested",routed)

static func _copper_point(bp: Dictionary,point: Array,size: Vector3,height: float) -> Vector3:
	return Vector3((float(point[0])+.5)/maxf(1,float(bp.footprint.width))*size.x-size.x*.5,height,(float(point[1])+.5)/maxf(1,float(bp.footprint.height))*size.z-size.z*.5)

static func _pcb_substrate(root: Node3D,bp: Dictionary,size: Vector3) -> void:
	var thickness:=minf(size.y*.2,float(bp.get("footprint",{}).get("thickness_mm",1.6))*.001)
	var top:=-size.y*.5+thickness
	var color:=Color(str(bp.get("footprint",{}).get("color","2e7059")))
	if Copper.active(bp) or bp.has("visual_outline"):
		var width:=maxf(1,float(bp.footprint.width));var height:=maxf(1,float(bp.footprint.height))
		var rect:=Rect2(Vector2(500.0/width,220.0/height),Vector2(1000.0*(width-1.0)/width,440.0*(height-1.0)/height))
		var shape: Dictionary=bp if Copper.active(bp) else {"footprint":bp.footprint,"pcb_design":{"outline":bp.visual_outline}}
		var body:=mesh(root,Substrate.mesh(shape,rect,-size.y*.5,top),color)
		body.scale=Vector3(size.x/1.88,1,size.z/.78);body.set_meta("pcb_outline",true)
		body.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
		if not Copper.active(bp):return
		var pitch:=minf(size.x/width,size.z/height)
		for pad in bp.pcb_design.pads.values():cylinder(root,.00015,pitch*float(bp.pcb_design.pad_radius),COPPER,_copper_point(bp,pad.position,size,top+.0001))
		for route in bp.pcb_design.routes:
			for i in range(1,route.points.size()):line(root,_copper_point(bp,route.points[i-1],size,top+.0001),_copper_point(bp,route.points[i],size,top+.0001),maxf(.000025,pitch*float(route.width)*.5),COPPER)
	else:box(root,Vector3(size.x,thickness,size.z),color,Vector3(0,-size.y*.5+thickness*.5,0))

static func update_state(root: Node3D,measurement: Dictionary,input_state: Dictionary={}) -> void:
	var state: Dictionary=measurement.get("device_state",{})
	var kind:=str(root.get_meta("kind",""))
	var source_display:=root.get_node_or_null("SourceDisplay") as Label3D
	if source_display!=null and input_state.has("source_voltage"):
		source_display.text=E.Values.format_slider_value(float(input_state.source_voltage),"V")
	var lamp:=root.get_node_or_null("Lamp") as MeshInstance3D
	if lamp!=null:
		var color: Color=lamp.get_meta("lamp_color",Color("ef665b"))
		var material:=lamp.material_override as StandardMaterial3D
		var brightness:=clampf(float(measurement.get("brightness",0)),0,1)
		if kind=="native_controller":brightness=1.0 if state.get("powered",false) and float(state.get("outputs",{}).get(str(root.get_meta("indicator_pin","D13")),0))>.5 else 0.0
		if kind=="io_rgb" and state.get("levels",[]).size()==3:
			color=Color(float(state.levels[0]),float(state.levels[1]),float(state.levels[2]));brightness=maxf(color.r,maxf(color.g,color.b))
		var output:=clampf(brightness*float(measurement.get("brightness_max",1.0)),0.0,10000.0)
		var optical_level:=log(1.0+output)/log(101.0)
		material.albedo_color=color.darkened(.8*(1.0-clampf(optical_level,0.0,1.0)))
		material.emission_enabled=output>.001
		material.emission=color
		material.emission_energy_multiplier=1.6*optical_level
		var optical:=root.get_node_or_null("OpticalLight") as OmniLight3D
		if optical!=null:
			optical.visible=output>.001
			optical.light_color=color
			optical.light_energy=output*.016
			optical.omni_range=clampf(.25+sqrt(output)*.14,.25,8.0)
			optical.shadow_enabled=output>=20.0
		var halo:=root.get_node_or_null("OpticalHalo") as MeshInstance3D
		if halo!=null:
			halo.visible=output>.02
			var glow_material:=halo.material_override as StandardMaterial3D
			glow_material.albedo_color=Color(color.r,color.g,color.b,clampf(optical_level*.28,0.0,.75))
			halo.scale=Vector3.ONE*(1.0+optical_level*2.5)
	if measurement.has("health"):
		var wear:=1.0-clampf(float(measurement.health),0.0,1.0)
		if absf(wear-float(root.get_meta("display_wear",-1.0)))>.015 or (wear>=1.0 and float(root.get_meta("display_wear",-1.0))<1.0):
			root.set_meta("display_wear",wear)
			for child in root.get_children():
				if not child is MeshInstance3D or child==lamp or (lamp!=null and child.material_override==lamp.material_override):continue
				var material:=child.material_override as StandardMaterial3D
				if material==null:continue
				if not child.has_meta("undamaged_color"):child.set_meta("undamaged_color",material.albedo_color)
				var original: Color=child.get_meta("undamaged_color")
				material.albedo_color=original.lerp(Color("362825"),wear*.86)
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
	var children: Dictionary=measurement.get("children",{})
	for child in root.get_children():
		if not child is Node3D or not child.has_meta("nested_id"):continue
		var id:=str(child.get_meta("nested_id"))
		var reading: Dictionary=children.get(id,{}).duplicate(true)
		var descendants: Dictionary={}
		for path in children:
			if str(path).begins_with(id+"/"):descendants[str(path).substr(id.length()+1)]=children[path]
		reading.children=descendants
		update_state(child,reading,reading.get("input_state",{}))

## Resolve real mounted controls and live display surfaces, including components
## exposed by nested custom PCBs. Points are world-space; surface methods accept
## surface.to_local(point), preserving their existing input/acknowledgement path.
static func hit_input(root: Node3D,origin: Vector3,direction: Vector3,path: String="") -> Dictionary:
	var best: Dictionary={};var distance:=INF
	var kind:=str(root.get_meta("kind",""))
	var surface:=root.get_node_or_null("LiveSurface") as Node3D
	if surface!=null and surface.is_visible_in_tree():
		var ray_origin:=surface.to_local(origin);var ray_direction:=surface.global_basis.inverse()*direction
		if absf(ray_direction.y)>1e-9:
			var t:=-ray_origin.y/ray_direction.y
			var point:=ray_origin+ray_direction*t
			if t>=0 and absf(point.x)<=surface.physical_size.x*.5 and absf(point.z)<=surface.physical_size.y*.5:
				var world:=surface.to_global(point);distance=origin.distance_to(world)
				best={"surface":surface,"point":world,"device_path":path,"kind":kind}
	elif kind in ["button","toggle"]:
		var size: Vector3=root.get_meta("size",Vector3.ONE)
		var local: Variant=AABB(-size*.5,size).intersects_ray(root.to_local(origin),root.global_basis.inverse()*direction)
		if local is Vector3:
			var world:=root.to_global(local);distance=origin.distance_to(world)
			best={"point":world,"device_path":path,"kind":kind}
	for child in root.get_children():
		if not child is Node3D or not child.has_meta("nested_id") or not child.is_visible_in_tree():continue
		var id:=str(child.get_meta("nested_id"))
		var nested:=hit_input(child,origin,direction,path+("/" if not path.is_empty() else "")+id)
		if not nested.is_empty() and origin.distance_to(nested.point)<distance:distance=origin.distance_to(nested.point);best=nested
	return best

static func mesh(parent: Node3D,shape: Mesh,color: Color,at: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var node:=MeshInstance3D.new();node.mesh=shape;node.position=at
	var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=.65
	node.material_override=material;parent.add_child(node);return node
static func box(parent: Node3D,size: Vector3,color: Color,at: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var shape:=BoxMesh.new();shape.size=size;return mesh(parent,shape,color,at)
static func cylinder(parent: Node3D,height: float,radius: float,color: Color,at: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var shape:=CylinderMesh.new();shape.top_radius=radius;shape.bottom_radius=radius;shape.height=height;shape.radial_segments=32;return mesh(parent,shape,color,at)
static func sphere(parent: Node3D,radius: float,color: Color,at: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var shape:=SphereMesh.new();shape.radius=radius;shape.height=radius*2;shape.radial_segments=24;shape.rings=12;return mesh(parent,shape,color,at)
static func line(parent: Node3D,a: Vector3,b: Vector3,radius: float,color: Color) -> void:
	var delta:=b-a
	if delta.length()<1e-9:return
	var node:=cylinder(parent,delta.length(),radius,color,(a+b)*.5)
	node.quaternion=Quaternion(Vector3.UP,delta.normalized())
static func mark(parent: Node3D,text: String,at: Vector3,height: float) -> Label3D:
	var label:=Label3D.new();label.text=text;label.position=at;label.rotation.x=-PI*.5;label.font_size=40;label.pixel_size=height/40.0;label.modulate=Color("e2e7df");label.outline_size=0;parent.add_child(label);return label
