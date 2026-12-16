extends Node3D
## Independent local print queues. Rendered content never leaves the local profile.
const Store = preload("res://scripts/campus/items/printed_document_store.gd")
const Renderer = preload("res://scripts/campus/computers/CampusPrintRenderer.cs")
var game: Node
var printers: Array[StaticBody3D]=[]
var layer: CanvasLayer
var picker: FileDialog
var heading: Label
var status: Label
var print_button: Button
var active_printer := -1
var jobs: Dictionary={}
var outputs: Dictionary={}
var sound_players: Dictionary={}
var rollers: Dictionary={}
var print_sound: AudioStreamWAV
var pending_uid := ""
var pending_since := 0
var pending_printer := -1
var saved_revisions: Dictionary={}

func build_geometry(campus: Node3D) -> bool:
	var room: Dictionary=campus.registry.get_room(Store.ROOM_ID)
	if room.is_empty():return false
	position=campus.registry.vector(room.center)
	var tile_points: Array=[]
	for x in range(20):
		for z in range(12):tile_points.append(Vector3(-9.5+x,0,-5.5+z))
	var groups: Array=[{"points":tile_points,"color":Color("a4afb8")}]
	preload("res://scripts/campus/performance/lit_tile_batches.gd").room_floor(self,groups,Vector2(.982,.982),.026,.82)
	for i in Store.MACHINE_OFFSETS.size():
		var machine := StaticBody3D.new()
		machine.name="Printer%02d"%(i+1)
		machine.position=Store.MACHINE_OFFSETS[i]
		machine.collision_layer=1;machine.collision_mask=0
		machine.set_meta("role","campus_printer")
		machine.set_meta("label","Printer %02d · Print document"%(i+1))
		machine.set_meta("printer_index",i)
		add_child(machine);printers.append(machine)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new();shape.size=Vector3(1.13,1.32,1.04)
		collision.shape=shape;machine.add_child(collision)
		campus.box(machine,Vector3(-.05,-.12,0),Vector3(.96,1.03,.96),"d4d9d9",false)
		campus.box(machine,Vector3(0,-.60,0),Vector3(.91,.12,.88),"394a55",false)
		for y in [-.35,-.08,.19]:
			campus.box(machine,Vector3(.445,y,0),Vector3(.055,.23,.88),"aebdc2",false)
			campus.box(machine,Vector3(.483,y+.035,0),Vector3(.05,.06,.36),"3b4d55",false)
		# Recessed output bay, with a supported tray and clear paper path.
		for side in [-1.0,1.0]:
			campus.box(machine,Vector3(.13,.365,side*.407),Vector3(.78,.18,.115),"34454e",false)
		campus.box(machine,Vector3(-.20,.365,0),Vector3(.12,.18,.70),"34454e",false)
		campus.box(machine,Vector3(.44,.285,0),Vector3(.47,.035,.71),"b6c0c0",false)
		campus.box(machine,Vector3(.665,.302,0),Vector3(.018,.035,.71),"71838a",false)
		campus.box(machine,Vector3(-.06,.50,0),Vector3(1.0,.12,1.01),"e7ebea",false)
		campus.box(machine,Vector3(-.14,.59,0),Vector3(.70,.075,.85),"8fa3ab",false)
		campus.box(machine,Vector3(.43,.52,-.30),Vector3(.29,.13,.32),"3b515e",false)
		campus.box(machine,Vector3(.455,.595,-.30),Vector3(.20,.02,.23),"65c6d7",false)
		campus.box(machine,Vector3(.44,.595,-.12),Vector3(.055,.025,.055),"8adba4",false)
		campus.box(machine,Vector3(.503,.19,.29),Vector3(.012,.07,.10),"52636a",false)
		var roller:=MeshInstance3D.new()
		var roller_mesh:=CylinderMesh.new()
		roller_mesh.top_radius=.028;roller_mesh.bottom_radius=.028;roller_mesh.height=.54
		roller.mesh=roller_mesh;roller.position=Vector3(.385,.348,0);roller.rotation.x=PI*.5
		var roller_mat:=StandardMaterial3D.new();roller_mat.albedo_color=Color("35404a")
		roller.material_override=roller_mat;machine.add_child(roller);rollers[i]=roller
		var audio:=AudioStreamPlayer3D.new()
		audio.unit_size=2.0;audio.max_distance=9.0;audio.volume_db=-19.0
		machine.add_child(audio);sound_players[i]=audio
	# Supply shelving and a wide sorting counter away from the entry and printer aisle.
	campus.box(self,Vector3(-1,.48,-5.28),Vector3(5.6,.96,1.10),"647785")
	campus.box(self,Vector3(-1,1.00,-5.28),Vector3(5.8,.09,1.17),"d7d9d3")
	for i in range(5):campus.box(self,Vector3(-3.2+i*.98,1.10,-5.3),Vector3(.72,.13,.51),"f3f4ec",false)
	campus.box(self,Vector3(-.8,.42,5.50),Vector3(7.95,.84,.70),"637784")
	campus.box(self,Vector3(-.8,.87,5.50),Vector3(8.01,.06,.75),"b7c0be")
	for x in [-4.3,-2.9,-1.5,-.1,1.3,2.7]:
		campus.box(self,Vector3(x,.48,5.145),Vector3(1.18,.58,.035),"8d9ca0",false)
		campus.box(self,Vector3(x,.66,5.105),Vector3(.30,.035,.07),"3b4d55",false)
	# Organize the room into print, paper supply and collating zones.
	for side in [-1.0,1.0]:
		campus.box(self,Vector3(0,.55,side*5.92),Vector3(19.8,1.10,.025),"4e697e",false)
		campus.box(self,Vector3(0,.07,side*5.90),Vector3(19.8,.14,.04),"314757",false)
	campus.box(self,Vector3(-9.90,.55,0),Vector3(.025,1.10,11.8),"4e697e",false)
	campus.box(self,Vector3(-9.88,.07,0),Vector3(.04,.14,11.8),"314757",false)
	for x in [-4.8,-3.2,-1.6,0.0,1.6,3.2]:
		campus.box(self,Vector3(x,1.52,5.44),Vector3(.035,1.24,.44),"485d68",false)
	for y in [1.10,1.64,2.12]:
		campus.box(self,Vector3(-.8,y,5.44),Vector3(7.95,.05,.48),"cfb99b",false)
		for x in [-4.45,-2.85,-1.25,.35,1.95]:
			campus.box(self,Vector3(x,y+.095,5.44),Vector3(.52,.14,.35),"f5f1e6",false)
	for x in [2.8,4.3]:
		campus.box(self,Vector3(x,.38,-5.30),Vector3(.64,.76,.62),"526570")
		campus.box(self,Vector3(x,.79,-5.30),Vector3(.68,.065,.66),"243b45")
		campus.box(self,Vector3(x,.83,-5.30),Vector3(.32,.018,.23),"8ab4af",false)
	# The wall's interior face is at z = -5.92. Keep the placards and their
	# markings on separate faces to avoid depth fighting from oblique angles.
	for x in [-3.3,-1.3,.7]:
		campus.box(self,Vector3(x,1.84,-5.898),Vector3(1.2,.65,.04),"dce4e3",false)
		for yy in [1.70,1.82,1.94]:
			campus.box(self,Vector3(x,yy,-5.868),Vector3(.84,.03,.018),"466979",false)
	# Low-key storage and sorting detail; no floating signage.
	for x in [-3.0,-1.7,-.4,0.9]:
		campus.box(self,Vector3(x,.50,-4.712),Vector3(1.08,.62,.035),"87989e",false)
		campus.box(self,Vector3(x,.72,-4.68),Vector3(.28,.035,.055),"354b58",false)
	# Place toner cartons on the separate sorting counter, not inside
	# the paper stacks or shelf uprights.
	for x in [-3.25,-1.85,-.45,.95]:
		campus.box(self,Vector3(x,1.16,-5.69),Vector3(.28,.24,.21),"a5b7bf",false)
		campus.box(self,Vector3(x,1.16,-5.574),Vector3(.20,.095,.012),"dce4e3",false)
	# Physical outlets and cable trunking behind the printer line.
	for z in [-3.6,0.0,3.6]:
		campus.box(self,Vector3(-9.805,.77,z),Vector3(.04,.105,.17),"deded6",false)
		for offset in [-.045,.045]:campus.box(self,Vector3(-9.78,.77,z+offset),Vector3(.014,.043,.035),"57616a",false)
	# A compact collating island leaves both sides of the printer aisle clear.
	campus.box(self,Vector3(1.8,.46,1.9),Vector3(2.3,.92,.92),"677986")
	campus.box(self,Vector3(1.8,.96,1.9),Vector3(2.42,.08,1.04),"d6dcd9")
	for x in [1.1,1.8,2.5]:
		campus.box(self,Vector3(x,1.027,1.9),Vector3(.52,.055,.38),"e9e9df",false)
	if not campus.register_content(Store.ROOM_ID,self):return false
	for machine in printers:
		machine.collision_layer=1 if visible else 0
		campus.zone_activation_changed.connect(func(id: String,active: bool):
			if id==Store.ROOM_ID and is_instance_valid(machine):machine.collision_layer=1 if active else 0)
	return true

func build(campus: Node3D,owner_game: Node) -> bool:
	game=owner_game
	if not build_geometry(campus):return false
	print_sound=_make_print_sound()
	game.school.updated.connect(_paper_updated)
	game.session.leaving.connect(_leave)
	game.session.restarted.connect(_leave)
	set_process(false)
	return true

func _profile() -> String:
	var selected := str(game.characters.selected)
	return selected if not selected.is_empty() else "__default__"

func interact(target: StaticBody3D) -> bool:
	if target not in printers:return false
	if not game.front.in_game or not game.player.enabled or not visible:return true
	if not Store.near_station(game.campus.registry,game.player.global_position):return true
	var index:=int(target.get_meta("printer_index"))
	if target.global_position.distance_to(game.player.global_position)>3.6:return true
	if outputs.has(index):
		var output: Dictionary=outputs[index]
		if output.profile!=_profile() or not output.get("ready",false):return true
		if not is_instance_valid(layer):_build_panel()
		_collect(index,output.document)
		return true
	if jobs.has(index):return true
	if not is_instance_valid(layer):_build_panel()
	active_printer=index
	heading.text="Printer %02d"%[index+1]
	status.text=""
	game.release_mouse();layer.show()
	return true

func panel_open() -> bool:
	return is_instance_valid(layer) and layer.visible

func picker_open() -> bool:
	return is_instance_valid(picker) and picker.visible

func close_panel(resume := true) -> void:
	if not panel_open():return
	if picker_open():picker.hide()
	layer.hide()
	if resume and game.front.in_game and not game.front.leaving_game:game.capture()

func _leave() -> void:
	close_panel(false)
	pending_uid=""
	saved_revisions.clear()
	for index in jobs:
		jobs[index].cancelled=true
		jobs[index].renderer.Cancel()
	for index in outputs.keys():_clear_output(int(index))
	for index in sound_players:sound_players[index].stop()
	active_printer=-1;pending_printer=-1
	set_process(not jobs.is_empty())

func _build_panel() -> void:
	layer=CanvasLayer.new();layer.layer=27;add_child(layer)
	var screen := Control.new()
	screen.theme=preload("res://scripts/ui/design_system/theme.gd").create()
	screen.mouse_filter=Control.MOUSE_FILTER_STOP
	layer.add_child(screen);screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new();shade.color=Color("17242bf2");shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	screen.add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new();screen.add_child(center);center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new();panel.custom_minimum_size=Vector2(620,0);center.add_child(panel)
	var margin := MarginContainer.new();panel.add_child(margin)
	for edge in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+edge,24)
	var column := VBoxContainer.new();column.add_theme_constant_override("separation",12);margin.add_child(column)
	var header := HBoxContainer.new();column.add_child(header)
	heading=Label.new();heading.add_theme_font_size_override("font_size",24);heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;header.add_child(heading)
	var close := Button.new();close.text="Close";header.add_child(close);close.pressed.connect(close_panel)
	var description := Label.new()
	description.text="PDF, Office documents, images and text"
	column.add_child(description)
	print_button=Button.new();print_button.text="Browse";column.add_child(print_button);print_button.pressed.connect(_browse)
	status=Label.new();status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;column.add_child(status)
	picker=FileDialog.new();picker.title="Choose a document to print";picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	picker.access=FileDialog.ACCESS_FILESYSTEM;picker.use_native_dialog=true
	picker.filters=PackedStringArray(["*.pdf ; PDF documents","*.doc,*.docx,*.odt,*.rtf,*.ppt,*.pptx,*.odp,*.xls,*.xlsx,*.ods ; Office documents","*.png,*.jpg,*.jpeg,*.webp,*.bmp ; Images","*.txt,*.md,*.csv,*.tsv,*.log ; Text files"])
	screen.add_child(picker);picker.file_selected.connect(_selected)

func _ready_to_collect() -> bool:
	var peer := multiplayer.get_unique_id()
	if game.school.held(peer)!=0 or game.school._holding_cable(peer) or game.school._holding_kit(peer):
		status.text="Put down or stow your held item first.";return false
	if not game.hotbar.slots.any(func(slot):return slot.is_empty()):
		status.text="Free a hotbar slot before collecting a printout.";return false
	if not Store.near_station(game.campus.registry,game.player.global_position):
		status.text="Stand next to a printer to collect your document.";return false
	return true

func _browse() -> void:
	if active_printer<0 or jobs.has(active_printer) or outputs.has(active_printer):return
	picker.popup_centered_ratio(.75)

func _selected(path: String) -> void:
	if not panel_open() or active_printer<0 or jobs.has(active_printer) or outputs.has(active_printer):return
	var uid:=Crypto.new().generate_random_bytes(16).hex_encode()
	var profile:=_profile()
	var renderer:=Renderer.new()
	if not renderer.Begin(path,ProjectSettings.globalize_path(Store.folder(profile,uid))):
		status.text="Unable to start the printer.";return
	var index:=active_printer
	jobs[index]={"renderer":renderer,"uid":uid,"profile":profile,"title":path.get_file(),"started":Time.get_ticks_msec(),"cancelled":false}
	printers[index].set_meta("label","Printer %02d · Printing…"%(index+1))
	var audio: AudioStreamPlayer3D=sound_players[index]
	audio.stream=print_sound;audio.play()
	close_panel()
	set_process(true)

func _make_print_sound() -> AudioStreamWAV:
	var sample:=AudioStreamWAV.new()
	sample.format=AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate=16000
	var data:=PackedByteArray();data.resize(32000)
	for i in 16000:
		var t:=float(i)/16000.0
		var feed:=.65+.35*sin(TAU*5.0*t)
		var motor:=sin(TAU*120.0*t)*.32+sin(TAU*240.0*t)*.12
		var click:=sin(TAU*880.0*t)*maxf(0.0,sin(TAU*4.0*t)-.92)*2.5
		data.encode_s16(i*2,roundi(clampf((motor+click)*feed,-1.0,1.0)*16000.0))
	sample.data=data
	sample.loop_mode=AudioStreamWAV.LOOP_FORWARD
	sample.loop_end=16000
	return sample

func _process(delta: float) -> void:
	for index in jobs.keys():
		var running: Dictionary=jobs[index]
		var roller: MeshInstance3D=rollers[index]
		roller.rotate_object_local(Vector3.UP,delta*8.0)
		if not running.has("result"):
			var result: Dictionary=running.renderer.Poll()
			if not result.get("done",false):continue
			running.result=result
		if Time.get_ticks_msec()-int(running.started)<1400:continue
		jobs.erase(index)
		sound_players[index].stop()
		var result: Dictionary=running.result
		var error:=str(result.get("error",""))
		if running.cancelled or not game.front.in_game or running.profile!=_profile():
			_reset_label(index)
			continue
		if not error.is_empty() or not Store.commit(running.profile,running.uid,running.title,int(result.get("pages",0)),str(result.get("mode",""))):
			_reset_label(index)
			if is_instance_valid(status):status.text=error if not error.is_empty() else "Could not save rendered pages."
			continue
		_present_output(int(index),running.profile,Store.read(running.profile,running.uid))
	if not pending_uid.is_empty() and Time.get_ticks_msec()-pending_since>5000:
		pending_uid="";pending_printer=-1
	if jobs.is_empty() and pending_uid.is_empty():set_process(false)

func _present_output(index: int,profile: String,document: Dictionary) -> void:
	if not Store.valid_metadata(document):_reset_label(index);return
	var sheet:=MeshInstance3D.new()
	var mesh:=BoxMesh.new();mesh.size=Vector3(.295,.006+minf(.03,float(document.pages)*.0005),.21)
	sheet.mesh=mesh
	var paper:=StandardMaterial3D.new();paper.albedo_color=Color("fffef5");paper.roughness=.87
	sheet.material_override=paper
	printers[index].add_child(sheet)
	var resting_y:=.285+.035*.5+mesh.size.y*.5+.0005
	sheet.position=Vector3(.30,resting_y,0)
	_printed_surface(sheet,mesh.size,profile,document)
	outputs[index]={"document":document,"profile":profile,"mesh":sheet,"ready":false}
	var tween:=sheet.create_tween()
	tween.tween_property(sheet,"position",Vector3(.49,resting_y,0),.85).set_trans(Tween.TRANS_SINE)
	tween.finished.connect(func():
		if outputs.has(index):
			outputs[index].ready=true
			printers[index].set_meta("label","Printer %02d · Collect printout"%(index+1)))

func _printed_surface(sheet: MeshInstance3D,dimensions: Vector3,profile: String,document: Dictionary) -> void:
	var path:=Store.page_file(profile,str(document.uid),0)
	if path.is_empty():return
	var texture: Texture2D
	if path.ends_with(".png"):
		var image:=Image.load_from_file(path)
		if image==null or image.is_empty():return
		if maxi(image.get_width(),image.get_height())>1024:
			var factor:=1024.0/float(maxi(image.get_width(),image.get_height()))
			image.resize(maxi(1,roundi(image.get_width()*factor)),maxi(1,roundi(image.get_height()*factor)),Image.INTERPOLATE_LANCZOS)
		texture=ImageTexture.create_from_image(image)
	else:
		var viewport:=SubViewport.new()
		viewport.size=Vector2i(420,594)
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		sheet.add_child(viewport)
		var white:=ColorRect.new();white.color=Color("fffef5")
		viewport.add_child(white);white.size=Vector2(viewport.size)
		var label:=Label.new();label.text=FileAccess.get_file_as_string(path).left(6000)
		label.add_theme_color_override("font_color",Color("26343b"))
		label.add_theme_font_size_override("font_size",11)
		label.position=Vector2(20,20);label.size=Vector2(380,554)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.clip_text=true
		white.add_child(label)
		texture=viewport.get_texture()
	var face:=MeshInstance3D.new()
	face.name="PrintedPageSurface"
	var plane:=PlaneMesh.new()
	var image_aspect:=float(texture.get_width())/maxf(1.0,float(texture.get_height()))
	var face_size:=Vector2(dimensions.x*.92,dimensions.z*.92)
	var portrait_size:=Vector2(face_size.y,face_size.x)
	if portrait_size.x/portrait_size.y>image_aspect:portrait_size.x=portrait_size.y*image_aspect
	else:portrait_size.y=portrait_size.x/image_aspect
	plane.size=portrait_size
	face.mesh=plane
	face.position.y=dimensions.y*.5+.0003
	face.rotation.y=PI*.5
	var material:=StandardMaterial3D.new()
	material.albedo_texture=texture;material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	face.material_override=material
	sheet.add_child(face)

func _reset_label(index: int) -> void:
	if index>=0 and index<printers.size():printers[index].set_meta("label","Printer %02d · Print document"%(index+1))

func _clear_output(index: int) -> void:
	if not outputs.has(index):return
	var sheet: Node3D=outputs[index].mesh
	if is_instance_valid(sheet):sheet.queue_free()
	outputs.erase(index)
	_reset_label(index)

func _collect(index: int,document: Dictionary) -> void:
	if not pending_uid.is_empty() or not Store.valid_metadata(document):return
	var peer:=multiplayer.get_unique_id()
	for paper in game.school.papers.values():
		if paper.owner==peer and paper.get("document_uid","")==document.uid:
			_clear_output(index)
			return
	if not _ready_to_collect():return
	pending_uid=document.uid;pending_since=Time.get_ticks_msec();pending_printer=index
	set_process(true)
	game.school.request({"op":"print_document","uid":document.uid,"pages":document.pages,"content":Store.annotations(_profile(),document.uid)})

func _paper_updated() -> void:
	var peer := multiplayer.get_unique_id()
	for paper in game.school.papers.values():
		if paper.owner!=peer or not paper.get("printed",false):continue
		var uid := str(paper.get("document_uid",""))
		var key := _profile()+":"+uid+":"+str(paper.id)
		if saved_revisions.get(key,-1)!=int(paper.revision):
			if Store.remember(_profile(),paper):saved_revisions[key]=int(paper.revision)
		if uid==pending_uid:
			_clear_output(pending_printer)
			pending_uid="";pending_printer=-1
