extends Node3D
## One local print queue shared by the three independently interactable machines.
const Store = preload("res://scripts/campus/items/printed_document_store.gd")
const Renderer = preload("res://scripts/campus/computers/CampusPrintRenderer.cs")
var game: Node
var printers: Array[StaticBody3D]=[]
var layer: CanvasLayer
var picker: FileDialog
var heading: Label
var status: Label
var print_button: Button
var collect_button: Button
var cancel_button: Button
var archive: ItemList
var documents: Array[Dictionary]=[]
var renderer: RefCounted
var job: Dictionary={}
var pending_uid := ""
var pending_since := 0
var saved_revisions: Dictionary={}

func build_geometry(campus: Node3D) -> bool:
	var room: Dictionary=campus.registry.get_room(Store.ROOM_ID)
	if room.is_empty():return false
	position=campus.registry.vector(room.center)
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
		campus.box(machine,Vector3(.13,.365,0),Vector3(.78,.18,.93),"34454e",false)
		campus.box(machine,Vector3(.34,.30,0),Vector3(.38,.035,.63),"f5f6f0",false)
		campus.box(machine,Vector3(-.06,.50,0),Vector3(1.0,.12,1.01),"e7ebea",false)
		campus.box(machine,Vector3(-.14,.59,0),Vector3(.70,.075,.85),"8fa3ab",false)
		campus.box(machine,Vector3(.43,.52,-.30),Vector3(.29,.13,.32),"3b515e",false)
		campus.box(machine,Vector3(.455,.595,-.30),Vector3(.20,.02,.23),"65c6d7",false)
		campus.box(machine,Vector3(.44,.595,-.12),Vector3(.055,.025,.055),"8adba4",false)
		campus.sign_text(machine,"%02d"%(i+1),Vector3(.514,.19,.29),PI/2,22)
	# Supply shelving and a wide sorting counter away from the entry and printer aisle.
	campus.box(self,Vector3(-1,.48,-5.28),Vector3(5.6,.96,1.10),"647785")
	campus.box(self,Vector3(-1,1.00,-5.28),Vector3(5.8,.09,1.17),"d7d9d3")
	for i in range(5):campus.box(self,Vector3(-3.2+i*.98,1.10,-5.3),Vector3(.72,.13,.51),"f3f4ec",false)
	campus.box(self,Vector3(-1,.84,5.55),Vector3(5.1,1.68,.70),"637784")
	for i in range(5):campus.box(self,Vector3(-3+i,1.75,5.55),Vector3(.73,.13,.47),"e9e9e2",false)
	campus.sign_text(self,"PRINT  /  COPY  /  SCAN",Vector3(-9.89,2.65,0),PI/2,42)
	if not campus.register_content(Store.ROOM_ID,self):return false
	for machine in printers:
		machine.collision_layer=1 if visible else 0
		campus.zone_activation_changed.connect(func(id: String,active: bool):
			if id==Store.ROOM_ID and is_instance_valid(machine):machine.collision_layer=1 if active else 0)
	return true

func build(campus: Node3D,owner_game: Node) -> bool:
	game=owner_game
	if not build_geometry(campus):return false
	renderer=Renderer.new()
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
	if not is_instance_valid(layer):_build_panel()
	heading.text="Printer %02d  /  %s"%[int(target.get_meta("printer_index"))+1,str(game.campus.registry.get_room(Store.ROOM_ID).number)]
	_refresh_archive()
	status.text="Choose a file from your computer, or collect a previously printed document." if job.is_empty() else "Finishing the previous print job…"
	game.release_mouse();layer.show();_update_buttons()
	return true

func panel_open() -> bool:
	return is_instance_valid(layer) and layer.visible

func picker_open() -> bool:
	return is_instance_valid(picker) and picker.visible

func close_panel(resume := true) -> void:
	if not panel_open():return
	if picker_open():picker.hide()
	if not job.is_empty():renderer.Cancel()
	layer.hide()
	if resume and game.front.in_game and not game.front.leaving_game:game.capture()

func _leave() -> void:
	close_panel(false)
	pending_uid=""
	saved_revisions.clear()
	if not job.is_empty():renderer.Cancel()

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
	description.text="Print a local document as a single paper with multiple pages.\nPDFs, Office documents, images and text are supported.\nPrint content stays on this computer; Office layout needs LibreOffice."
	column.add_child(description)
	print_button=Button.new();print_button.text="Browse computer and print";column.add_child(print_button);print_button.pressed.connect(_browse)
	cancel_button=Button.new();cancel_button.text="Cancel print job";column.add_child(cancel_button);cancel_button.pressed.connect(func():renderer.Cancel();status.text="Cancelling print job…")
	var title := Label.new();title.text="Saved printouts";title.add_theme_font_size_override("font_size",18);column.add_child(title)
	archive=ItemList.new();archive.custom_minimum_size=Vector2(0,180);archive.size_flags_vertical=Control.SIZE_EXPAND_FILL;column.add_child(archive)
	archive.item_selected.connect(func(_index: int):_update_buttons())
	collect_button=Button.new();collect_button.text="Collect selected printout";column.add_child(collect_button);collect_button.pressed.connect(_collect_selected)
	status=Label.new();status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;status.custom_minimum_size=Vector2(540,70);column.add_child(status)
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
	if not job.is_empty() or not pending_uid.is_empty():return
	if not _ready_to_collect():return
	picker.popup_centered_ratio(.75)

func _selected(path: String) -> void:
	if not panel_open() or not job.is_empty() or not pending_uid.is_empty():return
	var uid := Crypto.new().generate_random_bytes(16).hex_encode()
	var profile := _profile()
	if not renderer.Begin(path,ProjectSettings.globalize_path(Store.folder(profile,uid))):
		status.text="The printer is busy.";return
	job={"uid":uid,"profile":profile,"title":path.get_file()}
	status.text="Rendering document pages…"
	set_process(true);_update_buttons()

func _process(_delta: float) -> void:
	if not job.is_empty():
		var result: Dictionary=renderer.Poll()
		if not result.get("done",false):return
		var finished := job;job={}
		var error := str(result.get("error",""))
		if not error.is_empty():
			status.text=error
		elif not Store.commit(finished.profile,finished.uid,finished.title,int(result.pages),str(result.mode)):
			status.text="The rendered pages could not be saved."
		elif panel_open() and finished.profile==_profile():
			_refresh_archive()
			status.text="Saved %d pages. "%int(result.pages)
			if result.mode=="text":status.text+="Text-only print; use PDF or install LibreOffice for the original Office layout. "
			_collect(Store.read(finished.profile,finished.uid),status.text)
	if not pending_uid.is_empty() and Time.get_ticks_msec()-pending_since>5000:
		pending_uid=""
		status.text="Printout saved locally. Free a slot and select it again if no paper appeared."
	_update_buttons()
	if job.is_empty() and pending_uid.is_empty():set_process(false)

func _refresh_archive() -> void:
	documents=Store.list_documents(_profile());archive.clear()
	for document in documents:archive.add_item("%s  ·  %d page%s"%[document.title,document.pages,"" if document.pages==1 else "s"])
	_update_buttons()

func _collect_selected() -> void:
	var selection := archive.get_selected_items()
	if selection.is_empty():return
	_collect(documents[selection[0]])

func _collect(document: Dictionary,prefix := "") -> void:
	if not panel_open() or not job.is_empty() or not pending_uid.is_empty() or not Store.valid_metadata(document):return
	var peer := multiplayer.get_unique_id()
	for paper in game.school.papers.values():
		if paper.owner==peer and paper.get("document_uid","")==document.uid:
			status.text="That printout is already in this session.";return
	if not _ready_to_collect():return
	pending_uid=document.uid;pending_since=Time.get_ticks_msec()
	status.text=prefix+"Collecting paper…"
	set_process(true);_update_buttons()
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
			pending_uid=""
			if panel_open():
				var document := Store.read(_profile(),uid)
				status.text="Collected %d pages. Open the paper from your hotbar. Saved for later."%paper.project.guide_pages.size()
				if document.get("mode")=="text":status.text+=" Text-only layout."
			_update_buttons()

func _update_buttons() -> void:
	if not is_instance_valid(print_button):return
	var busy := not job.is_empty() or not pending_uid.is_empty()
	print_button.disabled=busy
	collect_button.disabled=busy or archive.get_selected_items().is_empty()
	cancel_button.visible=not job.is_empty()
