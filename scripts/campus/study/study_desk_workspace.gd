extends Control
## Local, personal desk. Cards are independent live controls; storage unmounts
## them so hidden browsers and calculators do not continue running.
const StorageTray = preload("res://scripts/campus/study/study_storage_tray.gd")
const Store = preload("res://scripts/campus/study/study_desk_store.gd")
const DeskExport = preload("res://scripts/campus/study/study_desk_export.gd")
const Page = preload("res://scripts/campus/study/study_desk_page.gd")
const Calculator = preload("res://scripts/scientific_calculator.gd")
const Browser = preload("res://scripts/campus/computers/browser_surface.gd")
const Equipment = preload("res://scripts/campus/items/equipment_configuration.gd")
const ToolCase = preload("res://scripts/ui/paper_workspace/tools/case.gd")
const CaseArt = preload("res://scripts/ui/paper_workspace/tools/body.gd")
const DocumentStore=preload("res://scripts/campus/items/printed_document_store.gd")
const PrintRenderer=preload("res://scripts/campus/computers/CampusPrintRenderer.cs")
const BoardModel=preload("res://scripts/breadboard_model.gd")
const BoardCanvas=preload("res://scripts/electronics/circuit_workspace/maker_canvas.gd")
const Station=preload("res://scripts/dc_station.gd")
const Coupling=preload("res://scripts/dc_coupling.gd")
const IOControls=preload("res://scripts/io_devices/controls.gd")
var study_chat: Control
var import_dialog: FileDialog
var export_dialog: FileDialog
var export_menu: MenuButton
var exporter := DeskExport.new()
var export_ids: Array[String]=[]
var pending_export := ""
var export_session := 0
var import_worker: RefCounted
var import_job: Dictionary={}
var tool_properties: Dictionary = {"color":"263743","pencil_width":4.0}
var case_popup: PopupPanel
const Supplies = preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
const Widgets = preload("res://scripts/ui/design_system/widgets.gd")
var game: Node
var desk_zoom := 1.0
var desk_pan := Vector2.ZERO
var pan_button := MOUSE_BUTTON_NONE
var wire_layer: Node2D
var wire_start: Dictionary = {}
var wire_point := Vector2.ZERO
var tray: StorageTray
var tray_drag := ""
var tray_pickup := Vector2.ZERO
var tray_ghost: Sprite2D
var tray_images: Dictionary={}
var resize_id := ""
var resize_origin := Vector2.ZERO
var resize_initial := 1.0
var calculator_choices: Array = []
const LOGICAL := Vector2(1440,720)
const SIZES := {"paper":Vector2(302,446),"notebook":Vector2(330,470),"pencil_case":Vector2(230,180),"calculator":Vector2(220,370),"browser":Vector2(590,420),"document":Vector2(302,446),"breadboard":Vector2(660,340)}
const NAMES := ["Paper","Notebook","Pencil case","Calculator","Browser viewport"]
const SharedAuthority=preload("res://scripts/campus/study/study_desk_share.gd")
var model := Store.new()
var shared_mode:=false
var shared_editable:=true
var shared_save:=Callable()
var desk_area: Control
var canvas: Control
var expanded: PanelContainer
var expanded_id := ""
var board_cursor:=0
var resize_anchor := Vector2.ZERO
var cards := {}
var opened := false
var dirty := false
var elapsed := 0.0
var tool := "answer"
var focus_id := ""
var context_focus_id := ""
var kind_picker: OptionButton
var ruling_picker: OptionButton
var page_count: SpinBox
var spawn_button: Button
var status: Label
var confirmation: ConfirmationDialog
var pending_delete := ""
var add_dialog: ConfirmationDialog
var add_name: LineEdit
var add_action: Callable
var rename_dialog: ConfirmationDialog
var rename_field: LineEdit
var pending_rename := ""
var drag_id := ""
var drag_offset := Vector2.ZERO

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=true
	desk_area=Control.new()
	desk_area.name="DeskArea"
	desk_area.mouse_filter=Control.MOUSE_FILTER_IGNORE
	desk_area.clip_contents=true
	add_child(desk_area)
	desk_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas=Control.new()
	canvas.name="DeskItems"
	canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
	desk_area.add_child(canvas)
	add_child(exporter)
	canvas.size=LOGICAL
	tray=StorageTray.new()
	tray.name="StudyStorageTray"
	tray.position=Vector2(170,LOGICAL.y+8)
	canvas.add_child(tray)
	tray_ghost=Sprite2D.new()
	tray_ghost.z_index=3
	tray_ghost.modulate.a=.85
	tray_ghost.hide()
	canvas.add_child(tray_ghost)
	wire_layer = Node2D.new()
	wire_layer.z_index = 1
	canvas.add_child(wire_layer)
	wire_layer.draw.connect(_draw_desk_wires)
	desk_area.resized.connect(_fit_canvas)
	_fit_canvas()
	set_process(false)

func install_art(texture: Texture2D) -> TextureRect:
	var art:=TextureRect.new()
	art.name="DecoratedDesk"
	art.texture=texture
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_SCALE
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.move_child(art,0)
	return art

func set_chat_width(value: float) -> void:
	if is_instance_valid(desk_area):
		desk_area.offset_right=-maxf(0.0,value)

func _fit_canvas() -> void:
	if not is_instance_valid(canvas) or desk_area.size.x<1 or desk_area.size.y<1:return
	var room := desk_area.size
	var default_extent := Vector2(LOGICAL.x, tray.position.y + StorageTray.CELL.y + StorageTray.INSET.y * 2.0 + 18.0)
	var factor := maxf(.001, minf(room.x/default_extent.x,room.y/default_extent.y)*desk_zoom)
	canvas.scale = Vector2.ONE*factor
	var base := (room-default_extent*factor)*.5
	# Keep an edge reachable even when extra rows extend below the initial view.
	var extent := Vector2(LOGICAL.x, tray.position.y + tray.footprint().size.y)*factor
	var reveal := (extent*.18).min(room*.18)
	desk_pan = desk_pan.clamp(reveal-extent-base, room-reveal-base)
	canvas.position = base+desk_pan

func _zoom_desk(point: Vector2, factor: float) -> void:
	var before:=canvas.get_global_transform().affine_inverse()*point
	desk_zoom=clampf(desk_zoom*factor,.55,4.5)
	_fit_canvas()
	var after:=canvas.get_global_transform().affine_inverse()*point
	desk_pan+=(after-before)*canvas.scale
	_fit_canvas()

func reset_view() -> void:
	desk_zoom=1.0
	desk_pan=Vector2.ZERO
	_fit_canvas()

func _place_in_view(item: Dictionary,point: Vector2) -> void:
	var natural: Vector2=SIZES[item.kind]
	var wanted:=clampf(float(item.state.get("desk_scale",1.0)),.45,2.0)
	var local:=canvas.get_global_transform().affine_inverse()*point
	var inverse:=canvas.get_global_transform().affine_inverse()
	var visible:=Rect2(inverse*desk_area.get_global_rect().position,desk_area.size/canvas.scale)
	var obstacles: Array[Rect2]=[]
	for id in cards:
		if id==str(item.id):continue
		var shell: Control=cards[id].shell
		obstacles.append(Rect2(shell.position,shell.size*shell.scale))
	var best:=Vector2.ZERO
	var best_scale:=wanted
	var best_score:=INF
	# First try the requested physical size, then a modest reduction only
	# when no practical space remains. Do not shrink existing objects.
	for factor in [1.0,.88,.76,.66]:
		var scale:=maxf(.45,wanted*float(factor))
		var target:=natural*scale
		var travel: Vector2=(LOGICAL-target).max(Vector2.ONE)
		var preferred: Vector2=(local-target*.5).clamp(Vector2.ZERO,travel)
		var xs: Array[float]=[preferred.x,0.0,travel.x]
		var ys: Array[float]=[preferred.y,0.0,travel.y]
		for rect in obstacles:
			xs.append(clampf(rect.position.x-target.x-12.0,0.0,travel.x))
			xs.append(clampf(rect.end.x+12.0,0.0,travel.x))
			ys.append(clampf(rect.position.y-target.y-12.0,0.0,travel.y))
			ys.append(clampf(rect.end.y+12.0,0.0,travel.y))
		var clear:=false
		for x in xs:
			for y in ys:
				var pos:=Vector2(x,y)
				var rect:=Rect2(pos,target)
				var overlap:=0.0
				for other in obstacles:overlap+=rect.intersection(other).get_area()
				var area:=maxf(1.0,rect.get_area())
				var visible_fraction:=rect.intersection(visible).get_area()/area
				var distance:=pos.distance_squared_to(preferred)/LOGICAL.length_squared()
				var score:=overlap/area*100.0+(1.0-visible_fraction)*4.0+distance+(1.0-float(factor))*.8
				if score<best_score:best_score=score;best=pos;best_scale=scale
				if overlap<1.0 and visible_fraction>.85:clear=true
		if clear:break
	item.state.desk_scale=best_scale
	item.position=(best/(LOGICAL-natural*best_scale).max(Vector2.ONE)).clamp(Vector2.ZERO,Vector2.ONE)

func _button(parent: Node, title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text=title
	if action.is_valid():b.pressed.connect(action)
	parent.add_child(b)
	return b

func build_toolbar(parent: Control) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation",6)
	parent.add_child(row)
	var menu:=MenuButton.new()
	menu.text="+ Add"
	menu.name="AddStudyItem"
	row.add_child(menu)
	spawn_button=menu
	var popup:=menu.get_popup()
	var paper_menu:=PopupMenu.new()
	paper_menu.name="PaperTypes";popup.add_child(paper_menu)
	for i in Equipment.NOTEBOOK_PAGE_TYPES.size():paper_menu.add_item(str(Equipment.NOTEBOOK_PAGE_TYPES[i]).capitalize(),i)
	paper_menu.id_pressed.connect(func(i):_name_new_item("paper",Equipment.NOTEBOOK_PAGE_TYPES[i]))
	var calc_menu:=PopupMenu.new()
	calc_menu.name="CalculatorTypes";popup.add_child(calc_menu)
	popup.add_submenu_item("Paper","PaperTypes")
	popup.add_submenu_item("Calculator","CalculatorTypes")
	popup.add_item("Pencil case",20)
	popup.add_item("Browser",21)
	popup.add_item("Import file…",22)
	var boards:=PopupMenu.new();boards.name="BreadboardSizes";popup.add_child(boards)
	for rows in [10,20,30,40,50,60]:boards.add_item("%d rows"%rows,rows)
	boards.id_pressed.connect(func(rows):var board:=BoardModel.empty();board.rows=rows;_name_new_item("breadboard","blank",{"board":board}))
	popup.add_submenu_item("Breadboard","BreadboardSizes")
	popup.id_pressed.connect(func(i):
		if i==20:_name_new_item("pencil_case")
		elif i==21:_name_new_item("browser")
		elif i==22:_browse_document())
	menu.about_to_popup.connect(func():_calculator_menu(calc_menu))
	calc_menu.id_pressed.connect(func(i):_spawn_calculator_choice(i))
	export_menu=MenuButton.new()
	export_menu.name="ExportStudyPdf"
	export_menu.text="Export PDF"
	row.add_child(export_menu)
	export_menu.about_to_popup.connect(_refresh_export_menu)
	export_menu.get_popup().id_pressed.connect(_select_export)
	status=Label.new()
	status.theme_type_variation="MutedLabel"
	row.add_child(status)
	confirmation=ConfirmationDialog.new()
	confirmation.title="Delete desk item?"
	confirmation.dialog_text="This permanently deletes the item and its saved contents."
	confirmation.confirmed.connect(func():delete_item(pending_delete);pending_delete="")
	add_child(confirmation)
	add_dialog = ConfirmationDialog.new()
	add_dialog.ok_button_text = "Add"
	add_name = LineEdit.new()
	add_name.max_length = 80
	add_name.placeholder_text = "Name (optional)"
	add_name.custom_minimum_size.x = 300
	add_child(add_dialog)
	add_dialog.add_child(add_name)
	add_dialog.register_text_enter(add_name)
	add_dialog.confirmed.connect(func():
		if add_action.is_valid():add_action.call(add_name.text)
		add_action = Callable())
	add_dialog.canceled.connect(func():add_action = Callable())
	rename_dialog=ConfirmationDialog.new()
	rename_dialog.title="Rename desk item"
	rename_field=LineEdit.new()
	rename_field.max_length=80
	rename_field.custom_minimum_size.x=320
	rename_dialog.add_child(rename_field)
	rename_dialog.register_text_enter(rename_field)
	rename_dialog.confirmed.connect(func():rename_item(pending_rename,rename_field.text))
	add_child(rename_dialog)
	import_dialog=FileDialog.new()
	import_dialog.title="Import study document"
	import_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	import_dialog.access=FileDialog.ACCESS_FILESYSTEM
	import_dialog.use_native_dialog=true
	import_dialog.filters=PackedStringArray(["*.pdf ; PDF","*.doc,*.docx,*.odt,*.rtf,*.ppt,*.pptx,*.odp,*.xls,*.xlsx,*.ods ; Office","*.png,*.jpg,*.jpeg,*.webp,*.bmp ; Images","*.txt,*.md,*.csv,*.tsv,*.log ; Text"])
	add_child(import_dialog)
	import_dialog.file_selected.connect(_begin_document)
	export_dialog=FileDialog.new()
	export_dialog.title="Export study document as PDF"
	export_dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE
	export_dialog.access=FileDialog.ACCESS_FILESYSTEM
	export_dialog.use_native_dialog=true
	export_dialog.filters=PackedStringArray(["*.pdf ; PDF"])
	add_child(export_dialog)
	export_dialog.file_selected.connect(_begin_export)
	export_dialog.canceled.connect(func():pending_export="")
	_refresh_tools()
	_refresh_tray()

func _refresh_export_menu() -> void:
	var popup := export_menu.get_popup()
	popup.clear()
	export_ids.clear()
	for item in model.items:
		if item.kind not in ["paper","notebook","document"]:continue
		var index := export_ids.size()
		export_ids.append(str(item.id))
		popup.add_item("%s (%d pages)%s"%[item.name,item.page_count," · stored" if item.stored else ""],index)
	if export_ids.is_empty() or exporter.active:
		popup.clear()
		popup.add_item("Export in progress" if exporter.active else "No study documents")
		popup.set_item_disabled(0,true)

func _select_export(index: int) -> void:
	if not opened or exporter.active or index<0 or index>=export_ids.size():return
	var item := model.find(export_ids[index])
	if item.is_empty():return
	pending_export=str(item.id)
	export_dialog.current_file=str(item.name).get_basename().validate_filename()+".pdf"
	export_dialog.popup_centered_ratio(.75)

func _begin_export(path: String) -> void:
	var id := pending_export
	pending_export=""
	if not opened or exporter.active or id.is_empty():return
	var item := model.find(id)
	if item.is_empty():return
	if cards.has(id):_flush_card(id,true)
	# Never silently change a path after the save dialog has confirmed overwrite.
	if path.get_extension().to_lower()!="pdf":
		status.text="Choose a filename ending in .pdf."
		return
	var session := export_session
	status.text="Exporting PDF…"
	var error: String=await exporter.export_pdf(item,model.identity,path)
	if opened and export_session==session:
		status.text="PDF saved: "+path.get_file() if error.is_empty() else error

func _browse_document() -> void:
	if shared_mode or not shared_editable:
		status.text="Import files on your personal desk.";return
	if import_job.is_empty():import_dialog.popup_centered_ratio(.75)

func _begin_document(path: String) -> void:
	if not opened or shared_mode or not shared_editable or not import_job.is_empty():return
	if model.items.size()>=Store.MAX_ITEMS:
		status.text="Desk and storage are full.";return
	var uid:=Crypto.new().generate_random_bytes(16).hex_encode()
	import_worker=PrintRenderer.new()
	var profile: String="study-"+model.identity
	if not import_worker.Begin(path,ProjectSettings.globalize_path(DocumentStore.folder(profile,uid))):
		status.text="Import could not start"
		return
	import_job={"uid":uid,"title":path.get_file(),"profile":profile,"identity":model.identity}
	status.text="Importing pages…"

func _poll_document() -> void:
	if import_job.is_empty():return
	var result: Dictionary=import_worker.Poll()
	if not result.get("done",false):return
	var job:=import_job;import_job={};import_worker=null
	var error:=str(result.get("error",""))
	if job.identity!=model.identity:return
	if not error.is_empty():
		status.text=error
		return
	# Import finishes asynchronously. If all live card slots are occupied,
	# preserve the result in storage instead of dropping a rendered document.
	var item:=model.spawn("document","blank",1,model.active_count()>=Store.MAX_ACTIVE)
	if item.is_empty():
		status.text="Desk and storage are full; import not added.";return
	if not DocumentStore.commit(job.profile,job.uid,job.title,int(result.pages),str(result.mode)):
		model.remove(item.id)
		status.text="Could not save imported pages"
		return
	item.state={"document_uid":job.uid}
	item.name=str(job.title).left(80)
	item.page_count=int(result.pages)
	if not item.stored:
		_place_in_view(item,desk_area.get_global_rect().get_center())
		_mount(item)
	dirty=true
	_refresh_tools();_refresh_tray();_save()
	if item.stored and not dirty:status.text="Imported to storage · desk is full"

func _calculator_menu(menu: PopupMenu) -> void:
	menu.clear()
	calculator_choices=[{"model":"calculator_basic","name":"Basic calculator"},{"model":"calculator","name":"Scientific calculator"},{"model":"calculator_financial","name":"Financial calculator"}]
	if not shared_mode and is_instance_valid(game) and is_instance_valid(game.hotbar):
		for choice in game.hotbar.calculator_slots():
			calculator_choices.append({"id":str(choice.id),"model":Supplies.Keypad.model_for(choice.id),"name":"Hotbar %d · %s"%[int(choice.slot)+1,Supplies.supply_title(choice.id)]})
	for i in calculator_choices.size():menu.add_item(str(calculator_choices[i].name),i)

func _spawn_calculator_choice(i: int) -> void:
	if i<0 or i>=calculator_choices.size():return
	var choice: Dictionary=calculator_choices[i]
	var initial: Dictionary={"model":str(choice.model)}
	if choice.has("id"):
		if shared_mode:return
		if not is_instance_valid(game) or not game.hotbar.calculator_slots().any(func(c):return str(c.id)==str(choice.id)):return
		initial.configuration=Supplies.supply_configuration(game.electronics.profile.data.get("dorm",{}),choice.id).duplicate(true)
		initial.source_id=str(choice.id)
	_name_new_item("calculator","lined",initial)

func open(owner_identity: String,shared_items: Variant=null,editable: bool=true,save_callback: Callable=Callable()) -> void:
	if opened:close()
	var was_shared:=shared_mode
	shared_mode=shared_items is Array
	shared_editable=editable if shared_mode else true
	shared_save=save_callback if shared_mode else Callable()
	if was_shared or shared_mode:model=Store.new()
	# Gesture state belongs to the old desk; it must never block a new session.
	resize_id="";pan_button=MOUSE_BUTTON_NONE;elapsed=0.0
	_end_tray_drag()
	wire_start.clear()
	wire_layer.queue_redraw()
	if shared_mode:
		model.identity=owner_identity
		model.items=shared_items.duplicate(true)
		tray_images.clear()
		dirty=false
	elif model.identity!=owner_identity or model.identity.is_empty():
		model.open(owner_identity)
		tray_images.clear()
		dirty=false
	opened=true
	reset_view()
	focus_id=""
	context_focus_id=""
	drag_id=""
	tool="answer"
	for item in model.items:
		if not item.stored:_mount(item)
	_refresh_tools()
	_refresh_tray()
	set_process(true)
	if is_instance_valid(game) and is_instance_valid(game.get("study_assistant")):
		if not is_instance_valid(study_chat):
			study_chat=preload("res://scripts/campus/study/study_chat_sidebar.gd").new()
			add_child(study_chat)
			study_chat.build(game,self)
		study_chat.open_chat()
		study_chat._apply_width()

func close() -> void:
	if not opened:return
	close_expanded()
	if is_instance_valid(case_popup):case_popup.hide()
	if is_instance_valid(study_chat):study_chat.close_chat()
	_end_tray_drag()
	pan_button=MOUSE_BUTTON_NONE
	wire_start.clear()
	wire_layer.queue_redraw()
	set_chat_width(0.0)
	_flush_all(true)
	_save()
	for id in cards.keys():_unmount(id)
	opened=false
	export_session+=1
	pending_export=""
	export_dialog.hide()
	exporter.cancel()
	if not import_job.is_empty():import_worker.Cancel();import_job={};import_worker=null
	drag_id=""
	focus_id=""
	confirmation.hide()
	add_dialog.hide()
	add_action = Callable()
	rename_dialog.hide()
	set_process(false)

func _name_new_item(kind: String,ruling := "lined",initial: Dictionary = {}) -> void:
	if not opened or not shared_editable:
		return
	add_name.clear()
	add_dialog.title = "Add " + kind.replace("_"," ")
	add_action = func(value: String):spawn_item(kind,ruling,1,initial,value)
	add_dialog.popup_centered()
	add_name.grab_focus()

func spawn_item(kind: String,ruling := "lined",pages := 16,initial_state: Dictionary={}, chosen_name := "") -> Dictionary:
	if not opened or not shared_editable:return {}
	# Keep the last total item slot available for the in-flight file import.
	if not import_job.is_empty() and model.items.size()>=Store.MAX_ITEMS-1:
		status.text="The final storage slot is reserved for the pending import.";return {}
	if shared_mode and kind not in SharedAuthority.PUBLIC_KINDS:
		status.text="Imported documents and browsing stay on your personal desk."
		return {}
	var item := model.spawn(kind,ruling,pages)
	if item.is_empty():
		status.text="Desk or storage is full."
		return {}
	if not chosen_name.strip_edges().is_empty():item.name = chosen_name.strip_edges().left(80)
	item.state=initial_state.duplicate(true)
	close_expanded()
	_place_in_view(item,desk_area.get_global_rect().get_center())
	_mount(item)
	# If a deliberately over-panned view points outside the table, return
	# the new object to view without changing the selected zoom.
	var placed: Control=cards[item.id].shell
	var viewport_rect:=desk_area.get_global_rect()
	if not placed.get_global_rect().intersects(viewport_rect):
		desk_pan+=viewport_rect.get_center()-placed.get_global_rect().get_center()
		_fit_canvas()
	dirty=true
	_refresh_tools()
	_refresh_tray()
	return item

func store_item(id: String) -> bool:
	if not shared_editable:return false
	if not cards.has(id):return false
	if expanded_id==id:close_expanded()
	_flush_card(id,true)
	if not model.store(id):return false
	# Render object artwork, never a crop of the composited viewport or other UI.
	tray_images[id]=_tray_preview(model.find(id))
	_unmount(id)
	dirty=true
	_refresh_tools()
	_refresh_tray()
	_save()
	return true

func restore_item(id: String) -> bool:
	if not shared_editable:return false
	if not model.restore(id):return false
	if not focus_id.is_empty():_toggle_focus(focus_id)
	_mount(model.find(id))
	dirty=true
	_refresh_tools()
	_refresh_tray()
	_save()
	return true

func delete_item(id: String) -> bool:
	if not shared_editable:return false
	if expanded_id==id:close_expanded()
	if not model.remove(id):return false
	tray_images.erase(id)
	if cards.has(id):_unmount(id)
	dirty=true
	_refresh_tools()
	_refresh_tray()
	_save()
	return true

func rename_item(id: String,value: String) -> bool:
	if not shared_editable:return false
	var item := model.find(id)
	var clean := value.strip_edges().left(80)
	if item.is_empty() or clean.is_empty():return false
	item.name=clean
	if cards.has(id):cards[id].move.tooltip_text = clean + " · Drag to move · Double-click to rename"
	dirty=true
	_refresh_tray()
	return true

func _ask_rename(id: String) -> void:
	var item := model.find(id)
	if item.is_empty():return
	pending_rename=id
	rename_field.text=item.name
	rename_dialog.popup_centered(Vector2i(440,160))
	rename_field.grab_focus()
	rename_field.select_all()

func _ask_delete(id: String) -> void:
	pending_delete=id
	confirmation.popup_centered(Vector2i(440,160))

func _refresh_tray() -> void:
	tray.items.clear()
	for item in model.items:
		if not item.stored:
			continue
		var id: String = item.id
		if not tray_images.has(id):
			tray_images[id] = _tray_preview(item)
		tray.items.append({"id":id, "label":str(item.name), "texture":tray_images[id]})
	tray.queue_redraw()
	_fit_canvas()
	spawn_button.disabled = not shared_editable or model.items.size() >= Store.MAX_ITEMS or model.active_count() >= Store.MAX_ACTIVE

func _update_tray_drag(point: Vector2) -> void:
	if not tray_ghost.visible and tray_pickup.distance_squared_to(point) >= 36.0:
		tray.holding = tray_drag
		tray.queue_redraw()
		tray_ghost.texture = tray_images[tray_drag]
		var natural := tray_ghost.texture.get_size()
		tray_ghost.scale = Vector2.ONE * minf(74.0/natural.x,65.0/natural.y)
		tray_ghost.show()
	tray_ghost.position = canvas.get_global_transform().affine_inverse()*point

func _end_tray_drag() -> void:
	tray_drag = ""
	tray.holding = ""
	tray.drop_hover = false
	tray.queue_redraw()
	tray_ghost.hide()
	tray_ghost.texture = null

func _toolbar_style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(3)
	return style

func _style_toolbar_button(button: Button, icon_name: String, hint: String) -> void:
	button.flat = false
	button.icon = Widgets.icon(icon_name)
	button.expand_icon = true
	button.custom_minimum_size = Vector2(25,25)
	button.add_theme_constant_override("icon_max_width",14)
	button.add_theme_stylebox_override("normal",_toolbar_style(Color("12252de8"),Color("adc6cb")))
	button.add_theme_stylebox_override("hover",_toolbar_style(Color("31575eea"),Color("d2f9ee")))
	button.add_theme_stylebox_override("pressed",_toolbar_style(Color("244951"),Color("8de4cc")))
	button.add_theme_stylebox_override("hover_pressed",button.get_theme_stylebox("pressed"))
	button.add_theme_stylebox_override("disabled",_toolbar_style(Color("12252db0"),Color("849da4")))
	button.add_theme_color_override("icon_disabled_color",Color("8ca0a6"))
	button.tooltip_text = hint
	button.focus_mode = Control.FOCUS_NONE

func _icon_button(parent: Node, icon_name: String, hint: String, action: Callable) -> Button:
	var button := Button.new()
	_style_toolbar_button(button,icon_name,hint)
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button

func _toolbar_row(parent: Container) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",3)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)
	return row

func _description(item: Dictionary) -> String:
	var name: String=item.name
	if item.kind=="paper":name+=" · "+str(item.ruling).capitalize()
	if item.kind=="notebook":name+=" · %s · %d pages"%[str(item.ruling).capitalize(),item.page_count]
	return name

func _mount(item: Dictionary) -> void:
	var id: String=item.id
	var shell := Control.new()
	shell.name="DeskItem_"+id
	shell.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(shell)
	var body := VBoxContainer.new()
	body.mouse_filter=Control.MOUSE_FILTER_IGNORE
	shell.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bar := VBoxContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.z_index = 2
	bar.add_theme_constant_override("separation",3)
	shell.add_child(bar)
	var header := _toolbar_row(bar)
	var move := _icon_button(header,"move",str(item.name)+" · Drag to move · Double-click to rename",Callable())
	move.mouse_default_cursor_shape = Control.CURSOR_MOVE
	move.gui_input.connect(func(event):_drag(event,id,move))
	if item.kind == "pencil_case":
		_icon_button(header,"settings","Tool properties",_open_case_properties)
	else:
		_icon_button(header,"folder","Edit breadboard" if item.kind=="breadboard" else "Open item",func():_toggle_focus(id))
	var scale_button := _icon_button(header,"resize","Drag right to enlarge, left to shrink",Callable())
	scale_button.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	scale_button.gui_input.connect(func(event):_resize_item(event,id))
	_icon_button(header,"inventory","Move item to tray",func():store_item(id))
	_icon_button(header,"trash","Delete item",func():_ask_delete(id))
	var simulation: Button
	if item.kind == "breadboard":
		simulation = _icon_button(header,"play","Start simulation",Callable())
		simulation.toggle_mode = true
		simulation.toggled.connect(func(enabled):_toggle_desk_simulation(id,enabled))
	cards[id] = {"shell":shell,"body":body,"item":item,"bar":bar,"move":move}
	match item.kind:
		"paper","notebook","document":_mount_page(id)
		"breadboard":
			cards[id].simulation = simulation
			cards[id].simulating = false
			_mount_board(id)
		"pencil_case":_mount_case(id)
		"calculator":_mount_calculator(id)
		"browser":_mount_browser(id)
	_layout_card(id)
	bar.minimum_size_changed.connect(func():_layout_header(id))
	_layout_header(id)

func _layout_card(id: String) -> void:
	wire_layer.queue_redraw()
	if not cards.has(id):return
	var card: Dictionary=cards[id]
	var shell: Control=card.shell
	var target: Vector2=SIZES[card.item.kind]
	shell.size=target
	var object_scale:=clampf(float(card.item.state.get("desk_scale",1.0)),.45,2.0)
	shell.scale=Vector2.ONE*object_scale
	var travel: Vector2=(LOGICAL-shell.size*shell.scale).max(Vector2.ZERO)
	shell.position=Vector2(card.item.position)*travel
	_layout_header(id)

func _layout_header(id: String) -> void:
	if not cards.has(id):return
	var card: Dictionary=cards[id]
	var bar: Control=card.bar
	var shell: Control=card.shell
	var object_factor:=maxf(.001,canvas.scale.x*shell.scale.x)
	var region:=desk_area.get_global_rect()
	var bounds := _visible_item_bounds(card)
	bar.size=bar.get_combined_minimum_size()
	var available := minf(maxf(bounds.size.x,bar.size.x*.82),region.size.x-8.0)
	var screen_scale := clampf(available/maxf(1.0,bar.size.x),.2,1.0)
	bar.scale = Vector2.ONE * screen_scale / object_factor
	var extent := bar.size * screen_scale
	var x := clampf(bounds.get_center().x-extent.x*.5,region.position.x+4.0,maxf(region.position.x+4.0,region.end.x-extent.x-4.0))
	var y := maxf(region.position.y,bounds.position.y-extent.y-3.0)
	bar.position = (Vector2(x,y)-shell.get_global_rect().position)/object_factor

func _visible_item_bounds(card: Dictionary) -> Rect2:
	if card.has("board"):
		var board: Control = card.board
		var view := board.get_global_transform()
		var origin: Vector2 = board.pan + Vector2(8,12)*board.zoom
		var extent: Vector2 = board.board_extent()*board.zoom
		return Rect2(view*origin,extent*view.get_scale())
	for key in ["page","art"]:
		if card.has(key):
			return card[key].get_global_rect()
	return card.shell.get_global_rect()

func _resize_item(event: InputEvent,id: String) -> void:
	if not shared_editable:return
	if not cards.has(id):return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			resize_id=id
			resize_origin=canvas.get_local_mouse_position()
			resize_initial=float(cards[id].item.state.get("desk_scale",1.0))
			resize_anchor=cards[id].shell.position
		else:resize_id=""

func _resize_motion() -> void:
	if not cards.has(resize_id):return
	var card: Dictionary=cards[resize_id]
	var amount: Vector2=canvas.get_local_mouse_position()-resize_origin
	card.item.state.desk_scale=clampf(resize_initial+amount.x/maxf(1.0,SIZES[card.item.kind].x),.45,2.0)
	var travel: Vector2=(LOGICAL-SIZES[card.item.kind]*float(card.item.state.desk_scale)).max(Vector2.ONE)
	card.item.position=(resize_anchor/travel).clamp(Vector2.ZERO,Vector2.ONE)
	_layout_card(resize_id)
	dirty=true

func _toggle_focus(id: String) -> void:
	if not shared_editable or not cards.has(id):
		return
	var card: Dictionary = cards[id]
	if card.item.kind == "pencil_case":
		return
	if expanded_id == id:
		close_expanded()
		return
	close_expanded()
	wire_start.clear()
	wire_layer.queue_redraw()
	if card.has("board"):
		_open_board_editor(id)
	elif not card.has("page"):
		_open_object_view(id)
	elif is_instance_valid(game) and is_instance_valid(game.get("paper_ui")):
		_flush_card(id,true)
		expanded_id = id
		context_focus_id = id
		focus_id = id
		var calc: Control
		if game.hotbar.calculator_slots().is_empty():
			for candidate in cards.values():
				if candidate.has("calculator"):
					calc = candidate.calculator
					calc.scale = Vector2.ONE
					break
		game.paper_ui.open_study_page(self,id,card.page,calc)
		desk_area.hide()

func reader_has_case() -> bool:
	return shared_editable and (_has_case() or (is_instance_valid(game) and is_instance_valid(game.hotbar) and game.hotbar.has_item("pencil_case")))

func return_reader_calculator(calc: Control) -> void:
	if not is_instance_valid(calc):
		return
	for card in cards.values():
		if card.get("calculator") == calc:
			calc.reparent(card.calculator_home,false)
			card.fit_calculator.call()
			return

func _open_object_view(id: String) -> void:
	var card: Dictionary=cards[id]
	expanded_id=id
	focus_id=id
	expanded=PanelContainer.new()
	expanded.name="ExpandedStudyObject"
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("172731");style.set_content_margin_all(12)
	expanded.add_theme_stylebox_override("panel",style)
	add_child(expanded)
	expanded.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column:=VBoxContainer.new()
	expanded.add_child(column)
	var header:=HFlowContainer.new()
	column.add_child(header)
	var title:=Label.new()
	title.text=card.item.name;title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_button(header,"Return to desk",close_expanded)
	var body: Control=card.body
	body.reparent(column,false)
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	desk_area.hide()

func close_expanded() -> bool:
	if is_instance_valid(game) and is_instance_valid(game.get("paper_ui")) and game.paper_ui.study_desk == self:
		var card: Dictionary = cards[expanded_id]
		_flush_card(expanded_id,true)
		card.page.reparent(card.holder,false)
		card.fit.call()
		game.paper_ui.close_study_page()
		desk_area.show()
		pan_button = MOUSE_BUTTON_NONE
		expanded_id = ""
		focus_id = ""
		_refresh_tools()
		return true
	if not is_instance_valid(expanded):return false
	if cards.has(expanded_id):
		var card: Dictionary=cards[expanded_id]
		if is_instance_valid(card.get("editor")):
			card.editor.canvas.release_io_capture()
			if BoardModel.validate(card.editor.canvas.board,{},true).is_empty():_desk_board_changed(expanded_id,card.editor.canvas.board)
			card.board.board=card.item.state.board.duplicate(true)
			_fit_board(card.board)
			card.erase("editor")
		if card.body.get_parent()!=card.shell:
			card.body.reparent(card.shell,false)
			card.body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if card.has("page"):
			card.page.finish()
			_snapshot_page(card)
			if card.page.get_parent()!=card.holder:
				card.page.reparent(card.holder,false)
				card.fit.call()
			dirty=true
	remove_child(expanded)
	expanded.queue_free()
	expanded=null
	desk_area.show()
	pan_button=MOUSE_BUTTON_NONE
	expanded_id=""
	focus_id=""
	return true

func _drag(event: InputEvent,id: String,title: Control) -> void:
	if not shared_editable:return
	if not cards.has(id):return
	var card: Dictionary=cards[id]
	var shell: Control=card.shell
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			if event.double_click:
				drag_id=""
				_ask_rename(id)
				title.accept_event()
				return
			shell.move_to_front()
			drag_id=id
			drag_offset=canvas.get_local_mouse_position()-shell.position
		else:drag_id=""
		title.accept_event()
	elif event is InputEventMouseMotion and drag_id==id:
		var travel := (LOGICAL-shell.size*shell.scale).max(Vector2.ONE)
		var pos := (canvas.get_local_mouse_position()-drag_offset).clamp(Vector2.ZERO,travel)
		card.item.position=pos/travel
		shell.position=pos
		dirty=true
		title.accept_event()

func _hole_position(id: String,hole: String) -> Vector2:
	var board: Control = cards[id].board
	return canvas.get_global_transform().affine_inverse() * (board.get_global_transform() * board.at(hole))

func _wire_path(start: Vector2,finish: Vector2) -> PackedVector2Array:
	var pull := Vector2.DOWN * clampf(start.distance_to(finish)*.12,8.0,40.0)
	var points := PackedVector2Array()
	for index in range(17):
		var t := float(index)/16.0
		points.append(start.lerp(finish,t) + pull*4.0*t*(1.0-t))
	return points

func _draw_desk_wires() -> void:
	for connection in model.desk_wires():
		var wire: Dictionary = connection.wire
		if not cards.has(connection.owner) or not cards.has(wire.other):
			continue
		var first := _hole_position(connection.owner,wire.from)
		var last := _hole_position(wire.other,wire.to)
		var path := _wire_path(first,last)
		wire_layer.draw_polyline(path,Color("422c22"),5.5,true)
		wire_layer.draw_polyline(path,Color("d68647"),3.2,true)
		wire_layer.draw_circle(first,3.8,Color("8a5237"))
		wire_layer.draw_circle(last,3.8,Color("8a5237"))
	if not wire_start.is_empty() and cards.has(wire_start.id):
		var start := _hole_position(wire_start.id,wire_start.hole)
		wire_layer.draw_polyline(_wire_path(start,wire_point),Color("edc07f"),3.0,true)
		wire_layer.draw_circle(start,4.5,Color("f8d99c"))

func _validate_pending_wire() -> void:
	if wire_start.is_empty():
		return
	if not cards.has(wire_start.id) or not BoardModel.valid_hole(cards[wire_start.id].board.board,wire_start.hole):
		wire_start.clear()

func _wire_at(point: Vector2) -> Dictionary:
	var nearest := 7.0/maxf(canvas.scale.x,.001)
	var found := {}
	for connection in model.desk_wires():
		var wire: Dictionary = connection.wire
		if not cards.has(connection.owner) or not cards.has(wire.other):
			continue
		var path := _wire_path(_hole_position(connection.owner,wire.from),_hole_position(wire.other,wire.to))
		for index in path.size()-1:
			var distance := Geometry2D.get_closest_point_to_segment(point,path[index],path[index+1]).distance_to(point)
			if distance < nearest:
				nearest = distance
				found = connection
	return found

func _click_wire_hole(id: String,hole: String) -> void:
	var endpoint := {"id":id,"hole":hole}
	if wire_start.is_empty():
		wire_start = endpoint
		wire_point = _hole_position(id,hole)
	elif model.connect_holes(wire_start,endpoint):
		wire_start.clear()
		dirty = true
		if _wired_boards(id).any(func(other):return cards[other].simulating):
			_toggle_desk_simulation(id,true)
	wire_layer.queue_redraw()

func _input(event: InputEvent) -> void:
	if not opened or not is_visible_in_tree() or not desk_area.visible:
		return
	if event is InputEventMouseButton:
		if not event.pressed and event.button_index == pan_button:
			pan_button = MOUSE_BUTTON_NONE
			get_viewport().set_input_as_handled()
			return
		var pan_gesture: bool = event.button_index == MOUSE_BUTTON_MIDDLE or (event.button_index == MOUSE_BUTTON_LEFT and event.shift_pressed)
		if event.pressed and pan_gesture and drag_id.is_empty() and tray_drag.is_empty() and resize_id.is_empty():
			if desk_area.get_global_rect().has_point(event.position):
				pan_button = event.button_index
				get_viewport().set_input_as_handled()
				return
	if event is InputEventMouseMotion and pan_button != MOUSE_BUTTON_NONE:
		desk_pan += event.relative
		_fit_canvas()
		get_viewport().set_input_as_handled()
		return
	if not shared_editable and event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT] and desk_area.get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if not wire_start.is_empty():
			wire_point = canvas.get_global_transform().affine_inverse()*event.position
			wire_layer.queue_redraw()
		if not tray_drag.is_empty():
			_update_tray_drag(event.position)
			get_viewport().set_input_as_handled()
			return
		if not resize_id.is_empty():
			_resize_motion()
			get_viewport().set_input_as_handled()
			return
		if cards.has(drag_id):
			var card: Dictionary=cards[drag_id]
			var shell: Control=card.shell
			var travel: Vector2=(LOGICAL-shell.size*shell.scale).max(Vector2.ONE)
			shell.position=(canvas.get_local_mouse_position()-drag_offset).clamp(Vector2.ZERO,travel)
			card.item.position=shell.position/travel
			dirty=true
			tray.drop_hover = desk_area.get_global_rect().has_point(event.position) and tray.contains_point(event.position)
			tray.queue_redraw()
			wire_layer.queue_redraw()
			get_viewport().set_input_as_handled()
			return
	if not event is InputEventMouseButton:
		return
	var in_desk := desk_area.get_global_rect().has_point(event.position)
	var in_tray := in_desk and tray.contains_point(event.position)
	if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		resize_id=""
		if not tray_drag.is_empty():
			var stored_id := tray_drag
			var moved := tray_ghost.visible
			_end_tray_drag()
			if not moved and in_tray and tray.item_at(event.position) == stored_id:
				restore_item(stored_id)
			elif moved and in_desk and not in_tray and model.active_count() < Store.MAX_ACTIVE:
				var item := model.find(stored_id)
				if not item.is_empty() and item.stored:
					_place_in_view(item,event.position)
					restore_item(stored_id)
			get_viewport().set_input_as_handled()
			return
		if not drag_id.is_empty():
			var moved:=drag_id
			drag_id=""
			tray.drop_hover = false
			tray.queue_redraw()
			if in_tray:store_item(moved)
			get_viewport().set_input_as_handled()
			return
	if not in_desk:
		return
	if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if not wire_start.is_empty():
			wire_start.clear()
			wire_layer.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		var wire := _wire_at(canvas.get_global_transform().affine_inverse()*event.position)
		if not wire.is_empty():
			model.disconnect_wire(wire)
			wire_layer.queue_redraw()
			dirty = true
			get_viewport().set_input_as_handled()
			return
	if in_tray and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tray_drag = tray.item_at(event.position)
		tray_pickup = event.position
		get_viewport().set_input_as_handled()
		return
	# A floating toolbar can overlap another item. Never raise that other
	# item when the user is actually pressing a visible toolbar button.
	if event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		for id in cards:
			var bar: Control=cards[id].bar
			if bar.modulate.a>.5 and bar.get_global_rect().has_point(event.position):return
	var children:=canvas.get_children()
	children.reverse()
	var hit: Control
	var hit_item: Dictionary={}
	for child in children:
		if child is Control and str(child.name).begins_with("DeskItem_"):
			var id := str(child.name).trim_prefix("DeskItem_")
			if cards.has(id) and _visible_item_bounds(cards[id]).has_point(event.position):
				hit=child
				hit_item=model.find(id)
				break
	if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if hit_item.get("kind","")=="browser" and not event.ctrl_pressed:return
		if hit_item.get("kind","")=="breadboard" and not event.ctrl_pressed and cards.has(hit_item.id):
			var board: Control=cards[hit_item.id].board
			var local: Vector2=board.get_local_mouse_position()
			for control in board.exposed_controls():
				if not BoardModel.manual_input_type(str(control.type)).is_empty() and Vector2(control.center).distance_to(local)<=float(control.radius):return
		_zoom_desk(event.position,1.12 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.12)
		get_viewport().set_input_as_handled()
	elif event.pressed and event.button_index==MOUSE_BUTTON_LEFT and hit!=null:
		if hit_item.kind == "breadboard":
			var board: Control = cards[hit_item.id].board
			var local: Vector2 = board.get_global_transform().affine_inverse()*event.position
			var hole: String = board.hole_at(local)
			if not hole.is_empty():
				var over_control := false
				if wire_start.is_empty():
					for control in board.exposed_controls():
						if not BoardModel.manual_input_type(str(control.type)).is_empty() and Vector2(control.center).distance_to(local) <= float(control.radius):
							over_control = true
							break
				if not over_control:
					_click_wire_hole(hit_item.id,hole)
					get_viewport().set_input_as_handled()
					return
		hit.move_to_front.call_deferred()
		if hit_item.get("kind","") in ["paper","notebook","document","browser"]:
			context_focus_id = str(hit_item.id)

func _unmount(id: String) -> void:
	var card: Dictionary=cards.get(id,{})
	if card.is_empty():return
	if wire_start.get("id") == id:wire_start.clear()
	wire_layer.queue_redraw()
	if card.has("calculator") and is_instance_valid(game) and is_instance_valid(game.get("paper_ui")) and game.paper_ui.study_desk == self and game.paper_ui.calculator_widget == card.calculator:
		close_expanded()
	if card.has("browser"):card.browser.close_session()
	if card.has("board"):card.board.release_io_capture()
	if card.has("station"):card.station.release_native()
	var shell: Control=card.shell
	canvas.remove_child(shell)
	shell.queue_free()
	cards.erase(id)
	if focus_id==id:focus_id=""
	if drag_id==id:drag_id=""

func _mount_page(id: String) -> void:
	var card: Dictionary=cards[id]
	var item: Dictionary=card.item
	var body: Control=card.body
	var nav := _toolbar_row(card.bar)
	card.prev = _icon_button(nav,"back","Previous page",func():turn_page(id,-1))
	var counter := Label.new()
	counter.add_theme_font_size_override("font_size",12)
	counter.add_theme_stylebox_override("normal",_toolbar_style(Color("12252de8"),Color("849da4")))
	counter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_child(counter)
	card.page_label = counter
	card.next = _icon_button(nav,"plus","Next page or add a new one",func():turn_page(id,1))
	if item.kind != "document":
		_icon_button(nav,"minus","Delete current page",func():_delete_page(id))
	if item.ruling == "hybrid":
		var types := MenuButton.new()
		_style_toolbar_button(types,"course","Page ruling")
		nav.add_child(types)
		var popup := types.get_popup()
		for ruling in Equipment.NOTEBOOK_PAGE_TYPES:
			popup.add_radio_check_item(ruling.capitalize())
		card.types = types
		popup.index_pressed.connect(func(index):
			if model.set_page_ruling(id,Equipment.NOTEBOOK_PAGE_TYPES[index]):
				card.page.ruling = model.page_ruling(item)
				card.page.queue_redraw()
				_update_ruling_menu(card)
				dirty = true)
	var holder := Control.new()
	holder.mouse_filter=Control.MOUSE_FILTER_IGNORE
	holder.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_child(holder)
	var sheet := Page.new()
	holder.add_child(sheet)
	card.holder=holder
	card.page=sheet
	var fit := func():
		if sheet.get_parent()!=holder:return
		var factor := minf(holder.size.x/Page.DIMENSIONS.x,holder.size.y/Page.DIMENSIONS.y)
		sheet.scale=Vector2.ONE*maxf(.001,factor)
		sheet.position=(holder.size-Page.DIMENSIONS*factor)*.5
	card.fit=fit
	holder.resized.connect(fit)
	fit.call()
	sheet.changed.connect(func():
		dirty=true
		_snapshot_page(card))
	_load_page(card)

func _load_page(card: Dictionary) -> void:
	var item: Dictionary=card.item
	var key := str(item.page)
	card.page.load_page(model.page_ruling(item),item.strokes.get(key,[]),item.annotations.get(key,[]))
	card.page.annotations.selection=""
	if item.kind=="document":card.page.load_document(DocumentStore.page_file("study-"+model.identity,str(item.state.document_uid),int(item.page)))
	if card.has("page_label"):
		card.page_label.text="%d / %d"%[int(item.page)+1,item.page_count]
		card.prev.disabled=item.page==0
		card.next.disabled=item.page==item.page_count-1 and (item.kind=="document" or item.page_count>=Store.MAX_PAGES)
	_update_ruling_menu(card)
	if expanded_id == str(item.id) and is_instance_valid(game):game.paper_ui.update_study_page()

func _update_ruling_menu(card: Dictionary) -> void:
	if not card.has("types"):
		return
	var popup: PopupMenu = card.types.get_popup()
	var ruling: String = model.page_ruling(card.item)
	for index in popup.item_count:
		popup.set_item_checked(index,Equipment.NOTEBOOK_PAGE_TYPES[index] == ruling)
	card.types.tooltip_text = "Page ruling · " + ruling.capitalize()

func turn_page(id: String,delta: int) -> bool:
	if not shared_editable:return false
	if not cards.has(id):return false
	var card: Dictionary=cards[id]
	if not card.has("page"):return false
	_flush_card(id,true)
	if not model.turn_page(id,delta):return false
	_load_page(card)
	dirty=true
	return true

func add_reader_page(id: String) -> void:
	if not shared_editable or not cards.has(id):
		return
	var card: Dictionary = cards[id]
	var item: Dictionary = card.item
	if item.kind == "document" or item.page_count >= Store.MAX_PAGES:
		return
	_flush_card(id,true)
	item.page = item.page_count
	item.page_count += 1
	_load_page(card)
	dirty = true

func set_reader_ruling(id: String,ruling: String) -> void:
	if not shared_editable or not cards.has(id) or not model.set_page_ruling(id,ruling):
		return
	var card: Dictionary = cards[id]
	card.page.ruling = model.page_ruling(card.item)
	card.page.queue_redraw()
	_update_ruling_menu(card)
	dirty = true

func undo_reader_mark(id: String,redo: bool) -> void:
	if not reader_has_case() or not cards.has(id):
		return
	_flush_card(id,true)
	var card: Dictionary = cards[id]
	var key := str(card.item.page)
	var history: Dictionary = card.get("mark_history",{}).get(key,{})
	if history.is_empty():
		return
	var source: Array = history.redo if redo else history.undo
	var target: Array = history.undo if redo else history.redo
	if source.is_empty():
		return
	target.append({"strokes":card.item.strokes.get(key,[]),"annotations":card.item.annotations.get(key,[])})
	var entry: Dictionary = source.pop_back()
	card.item.strokes[key] = entry.strokes
	card.item.annotations[key] = entry.annotations
	_load_page(card)
	dirty = true

func _delete_page(id: String) -> void:
	if not shared_editable:return
	if not cards.has(id):return
	_flush_card(id,true)
	if model.delete_page(id):
		cards[id].erase("mark_history")
		_load_page(cards[id])
		dirty=true

func _snapshot_page(card: Dictionary) -> void:
	var item: Dictionary=card.item
	var key := str(item.page)
	var strokes: Array = card.page.ink.strokes
	var notes: Array = card.page.annotations.items
	var previous := {"strokes":item.strokes.get(key,[]),"annotations":item.annotations.get(key,[])}
	if previous.strokes == strokes and previous.annotations == notes:
		return
	if not card.has("mark_history"):card.mark_history = {}
	if not card.mark_history.has(key):card.mark_history[key] = {"undo":[],"redo":[]}
	var history: Dictionary = card.mark_history[key]
	history.undo.append(previous)
	if history.undo.size() > 12:history.undo.pop_front()
	history.redo.clear()
	item.strokes[key] = strokes.duplicate(true)
	item.annotations[key] = notes.duplicate(true)

func _mount_board(id: String) -> void:
	var card: Dictionary=cards[id]
	var board:=BoardCanvas.new()
	board.board=card.item.state.get("board",BoardModel.empty()).duplicate(true)
	board.set_meta("workspace_embedded",true)
	board.physical_surface=true
	board.selected_type="interact"
	card.body.add_child(board)
	board.custom_minimum_size=Vector2.ZERO
	board.size_flags_vertical=Control.SIZE_EXPAND_FILL
	card.board=board
	card.board_elapsed=0.0
	card.board_dirty=true
	board.resized.connect(func():_fit_board(board))
	board.design_changed.connect(func(design):_desk_board_changed(id,design))
	board.io_command_requested.connect(func(device,command):_desk_board_io(board,device,command))
	_fit_board(board)
	# No catalogue enumeration, editor, or solver is created for an empty board.

func _fit_board(board: Control) -> void:
	var extent: Vector2=board.board_extent()
	board.manual_view = true
	board.fitted = true
	board.last_rows = int(board.board.rows)
	board.zoom=maxf(.05,minf((board.size.x-12.0)/(extent.x+16.0),(board.size.y-12.0)/(extent.y+24.0)))
	board.pan=(board.size-extent*board.zoom)*.5-Vector2(8,12)*board.zoom
	board.queue_redraw()
	wire_layer.queue_redraw()

func _desk_board_changed(id: String,design: Dictionary) -> void:
	if not cards.has(id):return
	var card: Dictionary=cards[id]
	if shared_mode:
		var proposed: Dictionary=card.item.duplicate(true)
		proposed.state.board=design
		proposed.state.erase("desk_wires")
		if not SharedAuthority.valid_items([proposed]):
			card.board.board=card.item.state.get("board",BoardModel.empty()).duplicate(true)
			card.board.queue_redraw()
			return
	card.item.state.board=design.duplicate(true)
	Store.prune_wires(model.items)
	_validate_pending_wire()
	wire_layer.queue_redraw()
	card.board_dirty=true
	dirty=true

func _open_board_editor(id: String) -> void:
	var card: Dictionary=cards[id]
	expanded_id=id;focus_id=id
	expanded=PanelContainer.new()
	expanded.name="ExpandedStudyCircuit"
	var style:=StyleBoxFlat.new();style.bg_color=Color("172731");style.set_content_margin_all(10)
	expanded.add_theme_stylebox_override("panel",style)
	add_child(expanded)
	expanded.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column:=VBoxContainer.new()
	expanded.add_child(column)
	var maker:=preload("res://scripts/electronics/circuit_workspace/workspace.gd").new()
	column.add_child(maker)
	var catalog:=BoardModel.catalog(card.board.board)
	catalog.merge(BoardModel.Debug.entries())
	if shared_mode:
		for key in catalog.keys():
			if str(key).begins_with("native_") or str(key).begins_with("ic:") or key=="lv_mcu":catalog.erase(key)
	var projects:=preload("res://scripts/electronics/circuit_workspace/projects.gd").new()
	maker.add_child(projects)
	maker.configure_maker(card.board.board,{"close":close_expanded,"save":projects.save_project,"new":projects.new_project,"open":projects.open_projects},catalog,{},true)
	projects.setup(maker,expanded,model.identity,func(design: Dictionary)->String:
		var issue:=BoardModel.validate(design,{},true)
		if not issue.is_empty():return issue
		maker.canvas.commit()
		maker.canvas.reset_interaction()
		maker.canvas.board=design.duplicate(true)
		maker.canvas.design_changed.emit(maker.canvas.board)
		return "")
	maker.canvas.io_command_requested.connect(func(device,command):_desk_board_io(maker.canvas,device,command))
	maker.project_name.text=card.item.name
	maker.canvas.analyzer_enabled=true
	var panels:=preload("res://scripts/electronics/contextual_panels/panel_host.gd").new()
	maker.sidebar.add_child(panels)
	panels.configure(maker,{"profile":{},"catalog":catalog,"limits":{},"creative":true,"kit_only":false,"analyzer_allowed":true},{
		"validate_property":func(part,key,raw):return _board_validate_property(maker,part,key,raw),
		"apply_property":func(payload):return _board_apply_property(maker,payload),
		"apply_passive_configuration":func(payload):return _board_apply_passive_configuration(maker,payload)})
	maker.set_meta("panels",panels)
	card.editor=maker
	maker.simulation_button.toggled.connect(func(_enabled):_set_board_simulation(id,maker.simulating))
	maker.simulation_button.button_pressed = card.simulating
	maker.design_changed.connect(func(design):
		var issue:=BoardModel.validate(design,{},true)
		if shared_mode and issue.is_empty():
			var proposed: Dictionary=card.item.duplicate(true);proposed.state.board=design
			proposed.state.erase("desk_wires")
			if not SharedAuthority.valid_items([proposed]):issue="This circuit contains private or unsupported shared-mode content."
		if not issue.is_empty():
			maker.canvas.board=card.item.state.get("board",BoardModel.empty()).duplicate(true)
			maker.canvas.queue_redraw()
			maker.notify(issue);return
		projects.mark_dirty()
		_desk_board_changed(id,design)
		card.board.board=design.duplicate(true)
		_fit_board(card.board))
	maker.canvas.fit_board.call_deferred()
	desk_area.hide()

func _board_validate_property(maker: Control,part: Dictionary, key: String, raw: String) -> Dictionary:
	if str(part.type) in [BoardModel.Debug.SOURCE,BoardModel.Debug.METER]:
		return BoardModel.Debug.parse_field(key,raw)
	var values=preload("res://scripts/electronics/component_values/values.gd")
	var catalog: Dictionary=maker.canvas.inventory_catalog
	var resolved: Dictionary=values.resolve(str(part.type),catalog)
	if not resolved.ok:return resolved
	if key=="color" and true and resolved.entry.get("led_color_option",false):
		var color_entry: Dictionary=catalog.get(raw,{})
		if not color_entry.get("led_color_option",false):return {"ok":false,"error":"Choose a supported LED color."}
		var changed: Dictionary=values.configure(raw,resolved.settings,catalog)
		return {"ok":true,"value":changed.id} if changed.ok else changed
	var settings: Dictionary={}
	if true and resolved.entry.get("fixed_catalog_variant",false) and resolved.entry.get("kind","") not in ["C","polar_cap"]:
		var base: String={"R":"r1000","C":"c0.1","polar_cap":"polar_cap","L":"l1"}.get(str(resolved.entry.kind),"")
		if base.is_empty() or not catalog.has(base):return {"ok":false,"error":"This component cannot be configured."}
		settings["value"]=resolved.entry.value
		resolved.base_id=base
	else:
		var properties: Dictionary=values.fields(resolved.entry)
		for field in properties:settings[str(field)]=resolved.entry.get(field,properties[field].default)
	settings[key]=raw
	var checked: Dictionary=values.configure(resolved.base_id,settings,catalog)
	if not checked.ok:return checked
	return {"ok":true,"value":checked.id}

func _board_apply_property(maker: Control,payload: Dictionary) -> Dictionary:
	if maker.canvas.read_only:return {"ok":false,"error":"Wait for the host to confirm the previous board edit."}
	var candidate: Dictionary=maker.canvas.board.duplicate(true)
	for part in candidate.parts:
		if str(part.id)==str(payload.id):
			if str(part.type) in [BoardModel.Debug.SOURCE,BoardModel.Debug.METER]:
				if not part.has("debug"):part.debug={}
				part.debug[str(payload.key)]=payload.value
			else:
				part.type=str(payload.value)
			if candidate.has("instance_ids"):candidate.instance_ids.erase(str(part.id))
			var error: String=BoardModel.validate(candidate,{},true)
			if error!="":return {"ok":false,"error":error}
			maker.canvas.commit();maker.canvas.reset_interaction();maker.canvas.board=candidate
			maker.canvas.design_changed.emit(candidate)
			maker.canvas.refresh_selection()
			return {"ok":true}
	return {"ok":false,"error":"Component no longer exists"}

func _board_apply_passive_configuration(maker: Control,payload: Dictionary) -> Dictionary:
	if not true or maker.canvas.read_only:return {"ok":false,"error":"Purchased ranges cannot be modified."}
	var candidate: Dictionary=maker.canvas.board.duplicate(true)
	var values=preload("res://scripts/electronics/component_values/values.gd")
	var passive=preload("res://scripts/electronics/component_values/adjustable_passive.gd")
	var catalog: Dictionary=preload("res://scripts/electronics_catalog.gd").all()
	for part in candidate.parts:
		if str(part.id)!=str(payload.get("id","")):continue
		var resolved: Dictionary=values.resolve(str(part.type),catalog)
		if not resolved.ok:return resolved
		if not passive.supports(resolved.entry):return {"ok":false,"error":"Not an adjustable passive component"}
		var checked: Dictionary=values.configure(resolved.base_id,payload.get("settings",{}),catalog)
		if not checked.ok:return checked
		part.type=checked.id
		part.setting=passive.default_setting(checked.entry)
		if not candidate.has("controls"):candidate.controls={}
		candidate.controls["board/"+str(part.id)]={"setting":part.setting}
		var error := BoardModel.validate(candidate,{},true)
		if not error.is_empty():return {"ok":false,"error":error}
		maker.canvas.commit();maker.canvas.reset_interaction();maker.canvas.board=candidate
		maker.canvas.design_changed.emit(candidate)
		maker.canvas.refresh_selection()
		return {"ok":true}
	return {"ok":false,"error":"Component no longer exists"}

func _desk_board_io(target: Control,device: String,command: Dictionary) -> void:
	var kind:=""
	for entry in BoardModel.devices(target.board):
		if str(entry.id)==device:kind=str(entry.part.type);break
	var old: Dictionary=BoardModel.io_inputs(target.board).get(device,IOControls.defaults(kind))
	var changed: Dictionary=IOControls.apply(kind,old,command)
	if not changed.ok:
		target.acknowledge_io(device,old)
		return
	if not target.board.has("io_controls"):target.board.io_controls={}
	target.board.io_controls[device]=changed.state
	target.acknowledge_io(device,changed.state)
	target.design_changed.emit(target.board)
	target.queue_redraw()

func _set_board_simulation(id: String,running: bool) -> void:
	if not cards.has(id) or not shared_editable:
		return
	var card: Dictionary = cards[id]
	card.simulating = running
	card.simulation.set_pressed_no_signal(running)
	card.simulation.icon = Widgets.icon("stop" if running else "play")
	card.simulation.tooltip_text = "Stop simulation" if running else "Start simulation"
	card.simulation.accessibility_name = card.simulation.tooltip_text
	if running:
		return
	if card.has("station"):
		card.station.release_native()
		card.erase("station")
	card.board_elapsed = 0.0
	card.board_signature = ""
	card.board.currents.clear()
	card.board.device_states.clear()
	card.board.accept_measurements({})
	card.board.queue_redraw()

func _wired_boards(id: String) -> Array[String]:
	var group: Array[String] = [id]
	var links := model.desk_wires()
	var next := 0
	while next < group.size():
		var board_id := group[next]
		for connection in links:
			var other: String = ""
			if connection.owner == board_id:
				other = connection.wire.other
			elif connection.wire.other == board_id:
				other = connection.owner
			if not other.is_empty() and other not in group and cards.has(other):
				group.append(other)
		next += 1
	group.sort()
	return group

func _toggle_desk_simulation(id: String,running: bool) -> void:
	for other in _wired_boards(id):
		_set_board_simulation(other,running)

func _board_station(card: Dictionary,board: Control) -> RefCounted:
	if not card.has("station") or bool(card.board_dirty):
		var topology: Dictionary=board.board.duplicate(true)
		topology.erase("controls");topology.erase("io_controls")
		for part in topology.parts:
			for field in ["pressed","setting","source_voltage","source_frequency","source_wave","debug"]:part.erase(field)
		var signature:=str(topology)
		if not card.has("station") or str(card.get("board_signature",""))!=signature:
			if card.has("station"):card.station.release_native()
			card.station=Station.new()
			card.station.portable_slot=true
			card.station.apply({"op":"board","design":board.board.duplicate(true)})
			card.board_signature=signature
		else:
			card.station.board=board.board.duplicate(true)
			card.station.revision+=1
		card.board_dirty=false
	return card.station

func _step_desk_board(id: String,delta: float,budget: int=40,deadline: int=0) -> int:
	var card: Dictionary = cards[id]
	if not card.simulating:
		return 0
	var group: Array[String] = [id]
	if not is_instance_valid(card.get("editor")):
		group = _wired_boards(id).filter(func(other):return cards[other].simulating)
	return _step_desk_group(group,delta,budget,deadline)

func _step_desk_group(group: Array[String],delta: float,budget: int,deadline: int) -> int:
	var anchor: Dictionary = cards[group[0]]
	anchor.board_elapsed = minf(.2,float(anchor.board_elapsed)+maxf(0.0,delta))
	if budget <= 0 or (deadline > 0 and Time.get_ticks_usec() >= deadline):
		return 0
	var surface_boards: Array[Control] = []
	var stations := []
	var cross_links := []
	var local_links: Array[Array] = []
	var editing := is_instance_valid(anchor.get("editor"))
	for id in group:
		var card: Dictionary = cards[id]
		var board: Control = card.editor.canvas if editing else card.board
		if group.size() == 1 and board.board.parts.is_empty():
			if card.has("station"):
				card.station.release_native()
				card.erase("station")
			card.board_signature = ""
			return 0
		surface_boards.append(board)
		stations.append(_board_station(card,board))
		local_links.append([])
	if not editing:
		for connection in model.desk_wires():
			var first := group.find(connection.owner)
			var last := group.find(connection.wire.other)
			if first < 0 or last < 0:
				continue
			var a := "board/" + BoardModel.node(connection.wire.from,int(surface_boards[first].board.rows))
			var b := "board/" + BoardModel.node(connection.wire.to,int(surface_boards[last].board.rows))
			if first == last:
				local_links[first].append([a,b])
			else:
				cross_links.append({"a":{"station":first,"port":a},"b":{"station":last,"port":b}})
	for index in stations.size():
		stations[index].wires = local_links[index]
	var circuit_groups := Coupling.groups_for(stations.size(),cross_links)
	var cost := group.size()
	var steps := 0
	while float(anchor.board_elapsed)+1e-10 >= .0005 and steps+cost <= budget:
		if steps > 0 and deadline > 0 and Time.get_ticks_usec() >= deadline:
			break
		Coupling.step(stations,cross_links,.0005,circuit_groups)
		anchor.board_elapsed = maxf(0.0,float(anchor.board_elapsed)-.0005)
		steps += cost
	for index in surface_boards.size():
		var board := surface_boards[index]
		var station: RefCounted = stations[index]
		board.accept_measurements(station.result)
		board.currents = station.result.get("i",{})
		board.device_states = station.firmware_states
		board.queue_redraw()
	return steps

func _mount_case(id: String) -> void:
	var card: Dictionary=cards[id]
	var body: Control=card.body
	var tray := Control.new()
	tray.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tray.mouse_filter=Control.MOUSE_FILTER_IGNORE
	body.add_child(tray)
	var art := CaseArt.new()
	tray.add_child(art)
	art.size=Vector2(292,332)
	var fit := func():
		var factor := minf(tray.size.x/292.0,tray.size.y/332.0)
		art.scale=Vector2.ONE*maxf(.001,factor)
		art.position=(tray.size-Vector2(292,332)*factor)*.5
	tray.resized.connect(fit)
	fit.call()
	card.art=art
	art.mouse_filter = Control.MOUSE_FILTER_STOP
	art.gui_input.connect(func(event: InputEvent):
		if not shared_editable or not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
			return
		var chosen := CaseArt.tool_at(event.position)
		if chosen.is_empty():
			return
		if chosen == "text" and bool(tool_properties.get("equation",false)):
			chosen = "equation"
		select_tool("answer" if chosen == tool else chosen)
		art.accept_event())

func _open_case_properties() -> void:
	if is_instance_valid(case_popup):
		case_popup.queue_free()
	case_popup = PopupPanel.new()
	add_child(case_popup)
	var settings := ToolCase.new()
	settings.properties_only = true
	settings.configure("pencil" if tool == "answer" else "text" if tool == "equation" else tool,tool_properties)
	case_popup.add_child(settings)
	settings.properties_changed.connect(set_tool_properties)
	settings.properties_closed.connect(case_popup.hide)
	case_popup.popup_centered(Vector2i(304,426))

func _mount_calculator(id: String) -> void:
	var card: Dictionary=cards[id]
	var calc := Calculator.new()
	calc.model=str(card.item.state.get("model","calculator"))
	calc.equipment_options=card.item.state.get("configuration",{}).duplicate(true)
	calc.graph_storage_key="study_"+model.identity.sha256_text().left(16)+"_"+id
	var center := Control.new()
	center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	center.size_flags_vertical=Control.SIZE_EXPAND_FILL
	card.body.add_child(center)
	center.add_child(calc)
	var fit_calculator:=func():
		if calc.get_parent() != center:return
		var natural:=calc.get_combined_minimum_size().max(Vector2(1,1))
		calc.size=natural
		var factor:=minf(center.size.x/natural.x,center.size.y/natural.y)
		calc.scale=Vector2.ONE*maxf(.001,factor)
		calc.position=(center.size-natural*factor)*.5
	center.resized.connect(fit_calculator)
	calc.minimum_size_changed.connect(fit_calculator)
	fit_calculator.call_deferred()
	card.calculator=calc
	card.calculator_home=center
	card.fit_calculator=fit_calculator
	_restore_calculator(calc,card.item.state)

func _restore_calculator(calc: Control,saved: Dictionary) -> void:
	if not saved.is_empty():
		calc.display.text=str(saved.get("text",""))
		calc.result.text=str(saved.get("result","0"))
		calc.answer=float(saved.get("answer",0))
		calc.memory=float(saved.get("memory",0))
		calc.memory_label.visible=calc.memory!=0
		calc.pending_number=float(saved.get("pending_number",0))
		calc.pending_operator=str(saved.get("pending_operator",""))
		calc.replace_number=bool(saved.get("replace_number",true))

func _mount_browser(id: String) -> void:
	var card: Dictionary=cards[id]
	var browser := Browser.new()
	browser.size_flags_vertical=Control.SIZE_EXPAND_FILL
	card.body.add_child(browser)
	card.browser=browser
	# Study browsing is personal, not an authorized phone/computer device.
	# Use the existing isolated native renderer, without device file or AI access.
	browser.configure("study",id,"",[])
	browser.assistant_toggle.hide()
	browser.restore_parked_tabs(card.item.state)

func _has_case() -> bool:
	for card in cards.values():
		if card.item.kind=="pencil_case":return true
	return false

func select_tool(value: String) -> void:
	tool = value if value in ["pencil","eraser","text","equation"] and reader_has_case() else "answer"
	_refresh_tools()

func set_tool_properties(properties: Dictionary) -> void:
	tool_properties.merge(properties,true)
	if tool in ["text","equation"]:
		tool = "equation" if bool(tool_properties.get("equation",false)) else "text"
	_refresh_tools()

func _refresh_tools() -> void:
	if not reader_has_case():
		tool = "answer"
	var color := Color(str(tool_properties.get("color","263743")))
	var width := float(tool_properties.get("pencil_width",4.0))
	for card in cards.values():
		if card.has("page"):
			var page: Control = card.page
			page.set_tool(tool,color,width)
			page.ink.eraser_radius = float(tool_properties.get("eraser_radius",12.0))
			page.ink.pencil_hardness = float(tool_properties.get("hardness",.8))
			page.ink.pencil_opacity = float(tool_properties.get("opacity",1.0))
			page.annotations.text_defaults.merge(tool_properties,true)
			page.annotations.text_defaults.equation = tool == "equation"
		if card.has("art"):
			card.art.selected = "text" if tool == "equation" else tool
			card.art.queue_redraw()

func _flush_card(id: String,finish: bool) -> void:
	var card: Dictionary=cards[id]
	var item: Dictionary=card.item
	if card.has("page"):
		if finish:
			card.page.finish()
			_snapshot_page(card)
	elif card.has("calculator"):
		var calc: Control=card.calculator
		var snapshot := {"text":calc.display.text,"result":calc.result.text,"answer":calc.answer,"memory":calc.memory,"pending_number":calc.pending_number,"pending_operator":calc.pending_operator,"replace_number":calc.replace_number}
		if snapshot.keys().any(func(key):return item.state.get(key)!=snapshot[key]):item.state.merge(snapshot,true);dirty=true
	elif card.has("browser"):
		var snapshot: Dictionary=card.browser.parked_tabs()
		# Do not overwrite saved URLs if Chromium is unavailable.
		var urls: Array=snapshot.get("urls",[])
		if urls.any(func(url):return str(url).begins_with("https://") or str(url).begins_with("http://")) and snapshot.keys().any(func(key):return item.state.get(key)!=snapshot[key]):item.state.merge(snapshot,true);dirty=true

func _flush_all(finish: bool) -> void:
	for id in cards.keys():_flush_card(id,finish)

func _save() -> void:
	if not dirty:return
	if shared_mode:
		if not shared_editable:return
		var snapshot:=shared_snapshot()
		# The callback journals local work before enforcing network limits.
		if shared_save.is_valid() and bool(shared_save.call(snapshot)):
			dirty=false;status.text="Shared desk · update sent"
		return
	if model.save():
		dirty=false
		status.text="Saved locally"
	else:status.text="Save failed — desk retained in memory"

func shared_snapshot() -> Array:
	var items: Array=model.items.duplicate(true)
	for item in items:
		if item.kind in ["paper","notebook"]:
			item.page=0
			# Visiting a blank page is not a collaborative mutation.
			for field in ["strokes","annotations"]:
				for key in item[field].keys():
					if item[field][key].is_empty():item[field].erase(key)
	return items

# Never replace controls during a drag, an unfinished stroke or a text edit.
func shared_busy() -> bool:
	if not drag_id.is_empty() or not resize_id.is_empty() or not tray_drag.is_empty() or pan_button != MOUSE_BUTTON_NONE:return true
	# A mouse gesture outside this desk must not hold up acknowledgements.
	# Explicit drag state protects moved cards.
	if (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)) and get_global_rect().has_point(get_global_mouse_position()):return true
	for card in cards.values():
		if card.has("page"):
			var page: Control=card.page
			if not page.ink.current.is_empty() or page.annotations.dragging or not page.annotations.transform_drag.is_empty() or is_instance_valid(page.annotations.inline_editor):return true
		if card.has("board"):
			var board: Control=card.editor.canvas if is_instance_valid(card.get("editor")) else card.board
			if board.moving or board.dragging or not board.base_drag_pin.is_empty() or not board.held_manual_input.is_empty():return true
			if is_instance_valid(card.get("editor")) and (not board.grabbed_part.is_empty() or not board.lead_drag_hole.is_empty()):return true
	# Inline editors and active gestures are protected above. A persistent
	# selection in another LineEdit is not an active edit of this desk.
	return false

func install_shared_snapshot(items: Array,editable: bool) -> void:
	if not opened or not shared_mode:return
	if not editable and shared_editable:
		close_expanded()
		for id in cards:
			if cards[id].get("simulating",false):_set_board_simulation(id,false)
	# Keep unchanged objects and their existing editor/solver nodes alive.
	# Preserve dictionary references captured by page and toolbar callbacks.
	var desired: Dictionary={}
	for item in items:desired[str(item.id)]=item
	for old in model.items.duplicate():
		var id: String=old.id
		if desired.has(id):continue
		if expanded_id==id:close_expanded()
		if cards.has(id):_unmount(id)
		model.items.erase(old)
		tray_images.erase(id)
	var ordered: Array=[]
	for raw in items:
		var incoming: Dictionary=raw.duplicate(true)
		var id: String=incoming.id
		var old:=model.find(id)
		if not old.is_empty() and incoming.kind in ["paper","notebook"]:
			incoming.page=clampi(int(old.page),0,int(incoming.page_count)-1)
		if old.is_empty():
			old=incoming.duplicate(true)
			model.items.append(old)
			if not old.stored:_mount(old)
		elif old!=incoming:
			var previous: Dictionary=old.duplicate(true)
			if incoming.stored and cards.has(id):
				if expanded_id==id:close_expanded()
				_unmount(id)
			old.clear();old.merge(incoming.duplicate(true),true)
			tray_images.erase(id)
			if not old.stored and not cards.has(id):_mount(old)
			elif cards.has(id):
				var card: Dictionary=cards[id]
				_layout_card(id)
				if card.has("page") and (old.page!=previous.page or old.page_count!=previous.page_count or old.page_rulings!=previous.page_rulings or old.strokes!=previous.strokes or old.annotations!=previous.annotations):
					card.erase("mark_history")
					_load_page(card)
				elif card.has("calculator") and old.state!=previous.state:_restore_calculator(card.calculator,old.state)
				elif card.has("board") and old.state.get("board",{})!=previous.state.get("board",{}):
					var design: Dictionary=old.state.get("board",BoardModel.empty())
					card.board.board=design.duplicate(true)
					card.board_dirty=true
					_fit_board(card.board)
					if is_instance_valid(card.get("editor")):
						card.editor.canvas.reset_interaction()
						card.editor.canvas.board=design.duplicate(true)
						card.editor.canvas.refresh_selection()
						card.editor.canvas.queue_redraw()
		ordered.append(old)
	model.items=ordered
	_validate_pending_wire()
	wire_layer.queue_redraw()
	shared_editable=editable
	dirty=false
	_refresh_tools();_refresh_tray()
	status.text="Shared desk · synchronized"

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and opened:
		_flush_all(true)
		_save()

func _process(delta: float) -> void:
	if not opened:return
	_poll_document()
	# One aggregate solver budget for the whole table, rotating priority
	# so several boards cannot each consume a full frame.
	var boards: Array=[]
	for id in cards:
		if shared_editable and cards[id].get("simulating",false) and (expanded_id.is_empty() or expanded_id==id):boards.append(id)
	if not boards.is_empty():
		var remaining:=160 if not expanded_id.is_empty() else 80
		var deadline:=Time.get_ticks_usec()+5500
		var visited := {}
		for index in boards.size():
			var id: String = boards[(board_cursor+index)%boards.size()]
			if visited.has(id):
				continue
			var group: Array[String] = [id]
			if expanded_id.is_empty():
				group = _wired_boards(id).filter(func(other):return other in boards)
			for other in group:visited[other] = true
			var allowance := mini(remaining,maxi(group.size(),ceili(float(remaining)/float(boards.size()-index))))
			remaining -= _step_desk_group(group,delta,allowance,deadline)
		board_cursor=(board_cursor+1)%boards.size()
	var hover_id: String=""
	var mouse:=get_global_mouse_position()
	if shared_editable and expanded_id.is_empty() and desk_area.get_global_rect().has_point(mouse):
		var children:=canvas.get_children()
		children.reverse()
		for child in children:
			if not child is Control:continue
			var id:=str(child.name).trim_prefix("DeskItem_")
			if not cards.has(id):continue
			_layout_header(id)
			var item_bounds := _visible_item_bounds(cards[id])
			if item_bounds.intersects(desk_area.get_global_rect()) and (item_bounds.has_point(mouse) or cards[id].bar.get_global_rect().grow(5.0).has_point(mouse)):
				hover_id=id;break
	for id in cards:
		var card: Dictionary=cards[id]
		_layout_header(id)
		var bar: Control=card.bar
		var hovered: bool=shared_editable and expanded_id.is_empty() and (hover_id==id or drag_id==id or resize_id==id)
		bar.modulate.a=1.0 if hovered else 0.0
		for row in bar.get_children():
			for child in row.get_children():
				if child is Button:child.mouse_filter=Control.MOUSE_FILTER_STOP if hovered else Control.MOUSE_FILTER_IGNORE
	elapsed+=delta
	if elapsed>=(.5 if shared_mode else 2.0):
		elapsed=0.0
		_flush_all(false)
		_save()

## Freeze local desk state once. Images are read on demand, not copied or
## downsampled into a tiny collage. All open pages remain individually addressable.
func assistant_context(_question: String) -> Dictionary:
	_flush_all(true)
	var Context=preload("res://scripts/campus/study/study_context.gd")
	var manifest: Array=[]
	var sources: Dictionary={}
	var info: Array=[]
	for id in cards:
		var card: Dictionary=cards[id]
		var item: Dictionary=card.item
		var entry: Dictionary={"id":id,"kind":item.kind,"name":item.name}
		if card.has("page") or card.has("browser"):
			manifest.append(Context.manifest_entry(item))
			var source: Dictionary=item.duplicate(true)
			if item.kind=="document":
				source.document=DocumentStore.read("study-"+model.identity,str(item.state.get("document_uid","")))
			if card.has("browser"):
				var texture: Texture2D=card.browser.preview_texture()
				if texture!=null and DisplayServer.get_name()!="headless":
					source.preview=Context.jpeg(texture.get_image())
				entry.scope="Active browser tab only."
			sources[id]=source
		elif card.has("calculator"):
			entry.calculation={"expression":card.calculator.display.text,"result":card.calculator.result.text,"answer":card.calculator.answer,"memory":card.calculator.memory}
		elif card.has("board"):
			entry.board=card.board.board
			entry.measurements=card.board.measurements
		elif card.has("art"):
			entry.tool=tool;entry.text_settings=tool_properties
		info.append(entry)
	var context:=JSON.stringify(info)
	if context.length()>22000:
		# Keep valid JSON and explicitly indicate oversized component data.
		for entry in info:
			if entry.has("board"):
				entry.board_summary={"parts":entry.board.get("parts",[]).size(),"wires":entry.board.get("wires",[]).size(),"notice":"Detailed circuit context exceeds the transport budget."}
				entry.erase("board");entry.erase("measurements")
		context=JSON.stringify(info)
	return {"context":context,"manifest":manifest,"sources":sources,"identity":model.identity,"focused_id":context_focus_id}

func _tray_preview(item: Dictionary) -> Texture2D:
	var body: String=""
	match str(item.kind):
		"paper","document","notebook":
			body='<rect x="21" y="3" width="38" height="54" rx="2" fill="#fffdf2" stroke="#9b998b"/>'
			if item.kind=="notebook":body+='<rect x="19" y="3" width="6" height="54" fill="#526c74"/>'
			if item.ruling!="blank":
				for i in range(12,54,7):body+='<path d="M27 %dH55" stroke="#c3cdd2"/>'%i
		"calculator":
			body='<rect x="26" y="2" width="29" height="56" rx="4" fill="#354651"/><rect x="30" y="7" width="21" height="13" rx="1" fill="#a4bda8"/>'
			for y in range(24,55,8):
				for x in range(30,51,8):body+='<rect x="%d" y="%d" width="5" height="5" rx="1" fill="#d6dde1"/>'%[x,y]
		"pencil_case":body='<rect x="8" y="15" width="64" height="30" rx="9" fill="#8d7e68" stroke="#4b4539"/><path d="M10 20H70" stroke="#d4be8c" stroke-width="3" stroke-dasharray="2 2"/><rect x="30" y="24" width="33" height="4" rx="1" fill="#e1b36c"/>'
		"browser":body='<rect x="5" y="5" width="70" height="50" rx="4" fill="#4c606d"/><rect x="9" y="10" width="62" height="41" fill="#f7f9fa"/><path d="M10 17H70" stroke="#a3b8c4" stroke-width="5"/><rect x="13" y="24" width="22" height="20" fill="#779eaf"/><path d="M40 26H65M40 31H65M40 36H65M40 41H61" stroke="#9cabb3"/>'
		"breadboard":
			body='<rect x="3" y="15" width="74" height="30" rx="2" fill="#f0e9d7" stroke="#b1ad9f"/><path d="M7 19H73M7 41H73" stroke="#bf6966" stroke-width="1.2"/>'
			for y in [24,28,34,38]:
				for x in range(9,74,5):body+='<circle cx="%d" cy="%d" r="1" fill="#56595a"/>'%[x,y]
	var image:=Image.new()
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="160" height="120" viewBox="0 0 80 60">'+body+'</svg>')
	var used:=image.get_used_rect()
	if used.has_area():image=image.get_region(used)
	return ImageTexture.create_from_image(image)
