extends Control
## Local, personal desk. Cards are independent live controls; storage unmounts
## them so hidden browsers and calculators do not continue running.
const Store = preload("res://scripts/campus/study/study_desk_store.gd")
const DeskExport = preload("res://scripts/campus/study/study_desk_export.gd")
const Page = preload("res://scripts/campus/study/study_desk_page.gd")
const Calculator = preload("res://scripts/scientific_calculator.gd")
const Browser = preload("res://scripts/campus/computers/browser_surface.gd")
const Equipment = preload("res://scripts/campus/items/equipment_configuration.gd")
const CaseArt = preload("res://scripts/ui/paper_workspace/tools/body.gd")
const DocumentStore=preload("res://scripts/campus/items/printed_document_store.gd")
const PrintRenderer=preload("res://scripts/campus/computers/CampusPrintRenderer.cs")
const BoardModel=preload("res://scripts/breadboard_model.gd")
const BoardCanvas=preload("res://scripts/breadboard_canvas.gd")
const Station=preload("res://scripts/dc_station.gd")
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
var text_defaults: Dictionary={"font":"Sans","font_size":24,"angle":0.0,"equation":false}
const Supplies = preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
const Widgets = preload("res://scripts/ui/design_system/widgets.gd")
var game: Node
var desk_zoom := 1.0
var desk_pan := Vector2.ZERO
var panning := false
var tray: PanelContainer
var tray_drag := ""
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
var expanded_view: Control
var expanded_label: Label
var expanded_prev: Button
var expanded_next: Button
var expanded_types: OptionButton
var board_cursor:=0
var resize_anchor := Vector2.ZERO
var cards := {}
var opened := false
var dirty := false
var elapsed := 0.0
var tool := "answer"
var ink_color := Color("263743")
var ink_width := 4.0
var focus_id := ""
var kind_picker: OptionButton
var ruling_picker: OptionButton
var page_count: SpinBox
var spawn_button: Button
var backlog_button: Button
var status: Label
var tool_bar: HBoxContainer
var tool_buttons := {}
var backlog: PopupPanel
var backlog_rows: HBoxContainer
var confirmation: ConfirmationDialog
var pending_delete := ""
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
	var room:=desk_area.size
	var factor:=maxf(.001,minf(room.x/LOGICAL.x,room.y/LOGICAL.y)*desk_zoom)
	canvas.scale=Vector2.ONE*factor
	# Permit moving the table well past the viewport centre, retaining a visible edge.
	var scaled:=LOGICAL*factor
	var limit: Vector2=(scaled+room)*.5-Vector2(minf(scaled.x*.18,room.x*.18),minf(scaled.y*.18,room.y*.18))
	desk_pan=desk_pan.clamp(-limit,limit)
	canvas.position=(room-scaled)*.5+desk_pan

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

func build_toolbar(parent: Control,storage_parent: Control=null) -> void:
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
	paper_menu.id_pressed.connect(func(i):spawn_item("paper",Equipment.NOTEBOOK_PAGE_TYPES[i]))
	var calc_menu:=PopupMenu.new()
	calc_menu.name="CalculatorTypes";popup.add_child(calc_menu)
	popup.add_submenu_item("Paper","PaperTypes")
	popup.add_submenu_item("Calculator","CalculatorTypes")
	var books:=PopupMenu.new();books.name="NotebookTypes";popup.add_child(books)
	var styles: Array=Equipment.NOTEBOOK_PAGE_TYPES.duplicate();styles.append("hybrid")
	for i in styles.size():books.add_item(str(styles[i]).capitalize(),i)
	books.id_pressed.connect(func(i):spawn_item("notebook",str(styles[i]),16))
	popup.add_submenu_item("Notebook","NotebookTypes")
	popup.add_item("Pencil case",20)
	popup.add_item("Browser",21)
	popup.add_item("Import file…",22)
	var boards:=PopupMenu.new();boards.name="BreadboardSizes";popup.add_child(boards)
	for rows in [10,20,30,40,50,60]:boards.add_item("%d rows"%rows,rows)
	boards.id_pressed.connect(func(rows):var board:=BoardModel.empty();board.rows=rows;spawn_item("breadboard","blank",1,{"board":board}))
	popup.add_submenu_item("Breadboard","BreadboardSizes")
	popup.id_pressed.connect(func(i):
		if i==20:spawn_item("pencil_case")
		elif i==21:spawn_item("browser")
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
	_button(row,"Reset view",reset_view)
	var storage_toggle:=_button(row,"Storage",func():tray.visible=not tray.visible)
	storage_toggle.tooltip_text="Show or hide the storage drawer"
	tool_bar=HBoxContainer.new()
	parent.add_child(tool_bar)
	for pair in [["answer","Pointer"],["pencil","Pencil"],["eraser","Eraser"],["text","Text"],["equation","Equation"]]:
		var value: String=pair[0]
		var b := _button(tool_bar,pair[1],func():select_tool(value))
		b.toggle_mode=true
		tool_buttons[value]=b
	var color := ColorPickerButton.new()
	color.color=ink_color
	color.custom_minimum_size=Vector2(52,32)
	color.color_changed.connect(func(value):ink_color=value;_refresh_tools())
	tool_bar.add_child(color)
	var width := SpinBox.new()
	width.min_value=1
	width.max_value=32
	width.value=ink_width
	width.suffix=" px"
	width.value_changed.connect(func(value):ink_width=value;_refresh_tools())
	tool_bar.add_child(width)
	var font_picker:=OptionButton.new()
	for name in ["Sans","Serif","Mono"]:font_picker.add_item(name)
	font_picker.item_selected.connect(func(i):text_defaults.font=font_picker.get_item_text(i);_refresh_tools())
	tool_bar.add_child(font_picker)
	var font_size:=SpinBox.new();font_size.min_value=8;font_size.max_value=96;font_size.value=24;font_size.suffix=" pt"
	font_size.value_changed.connect(func(value):text_defaults.font_size=int(value);_refresh_tools())
	tool_bar.add_child(font_size)
	var help := Label.new()
	help.text="Wheel: zoom · Middle drag: pan"
	help.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tool_bar.add_child(help)
	tray=PanelContainer.new()
	tray.name="StudyStorageTray"
	var tray_style:=StyleBoxFlat.new()
	tray_style.bg_color=Color("927c62")
	tray_style.border_color=Color("675c4e")
	tray_style.set_border_width_all(2)
	tray_style.set_corner_radius_all(9)
	tray_style.set_content_margin_all(6)
	tray.add_theme_stylebox_override("panel",tray_style)
	(storage_parent if is_instance_valid(storage_parent) else parent).add_child(tray)
	tray.custom_minimum_size.y=110
	tray.clip_contents=true
	var scroll:=ScrollContainer.new()
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tray.add_child(scroll)
	backlog_rows=HBoxContainer.new()
	backlog_rows.add_theme_constant_override("separation",8)
	scroll.add_child(backlog_rows)
	confirmation=ConfirmationDialog.new()
	confirmation.title="Delete desk item?"
	confirmation.dialog_text="This permanently deletes the item and its saved contents."
	confirmation.confirmed.connect(func():delete_item(pending_delete);pending_delete="")
	add_child(confirmation)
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
	_refresh_backlog()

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
	_refresh_tools();_refresh_backlog();_save()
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
	spawn_item("calculator","lined",1,initial)

func open(owner_identity: String,shared_items: Variant=null,editable: bool=true,save_callback: Callable=Callable()) -> void:
	if opened:close()
	var was_shared:=shared_mode
	shared_mode=shared_items is Array
	shared_editable=editable if shared_mode else true
	shared_save=save_callback if shared_mode else Callable()
	if was_shared or shared_mode:model=Store.new()
	# Gesture state belongs to the old desk; it must never block a new session.
	resize_id="";tray_drag="";panning=false;elapsed=0.0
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
	drag_id=""
	tool="answer"
	for item in model.items:
		if not item.stored:_mount(item)
	_refresh_tools()
	_refresh_backlog()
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
	if is_instance_valid(study_chat):study_chat.close_chat()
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
	rename_dialog.hide()
	set_process(false)

func spawn_item(kind: String,ruling := "lined",pages := 16,initial_state: Dictionary={}) -> Dictionary:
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
	_refresh_backlog()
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
	_refresh_backlog()
	_save()
	return true

func restore_item(id: String) -> bool:
	if not shared_editable:return false
	if not model.restore(id):return false
	if not focus_id.is_empty():_toggle_focus(focus_id)
	_mount(model.find(id))
	dirty=true
	_refresh_tools()
	_refresh_backlog()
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
	_refresh_backlog()
	_save()
	return true

func rename_item(id: String,value: String) -> bool:
	if not shared_editable:return false
	var item := model.find(id)
	var clean := value.strip_edges().left(80)
	if item.is_empty() or clean.is_empty():return false
	item.name=clean
	if cards.has(id):cards[id].title.text=_description(item)
	dirty=true
	_refresh_backlog()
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

func _refresh_backlog() -> void:
	if not is_instance_valid(backlog_rows):return
	for child in backlog_rows.get_children():
		backlog_rows.remove_child(child)
		child.queue_free()
	var count:=0
	for item in model.items:
		if not item.stored:continue
		count+=1
		var id: String=item.id
		var tile:=Button.new()
		tile.custom_minimum_size=Vector2(120,92)
		tile.flat=true
		tile.tooltip_text=_description(item)+" · drag onto desk"
		if not tray_images.has(id):tray_images[id]=_tray_preview(item)
		var preview_column:=VBoxContainer.new()
		preview_column.mouse_filter=Control.MOUSE_FILTER_IGNORE
		tile.add_child(preview_column)
		preview_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		preview_column.add_theme_constant_override("separation",2)
		var preview:=TextureRect.new()
		preview.texture=tray_images[id]
		preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.mouse_filter=Control.MOUSE_FILTER_IGNORE
		preview.custom_minimum_size.y=65
		preview.size_flags_vertical=Control.SIZE_EXPAND_FILL
		preview_column.add_child(preview)
		var caption:=Label.new()
		caption.text=str(item.name)
		caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		caption.clip_text=true
		caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.add_theme_font_size_override("font_size",12)
		caption.add_theme_color_override("font_color",Color("302820"))
		caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
		preview_column.add_child(caption)
		tile.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:tray_drag=id)
		tile.pressed.connect(func():
			if model.find(id).get("stored",false):restore_item(id))
		backlog_rows.add_child(tile)
	if count==0:
		var hint:=Label.new()
		hint.text="Storage tray · drag objects here"
		hint.add_theme_color_override("font_color",Color("44382c"))
		backlog_rows.add_child(hint)
	spawn_button.disabled=not shared_editable or model.items.size()>=Store.MAX_ITEMS or model.active_count()>=Store.MAX_ACTIVE
	for child in backlog_rows.get_children():
		if child is Button:child.disabled=not shared_editable

func _icon_button(parent: Node, icon_name: String, hint: String, action: Callable) -> Button:
	var b:=Button.new()
	b.flat=true
	b.icon=Widgets.icon(icon_name)
	b.expand_icon=true
	b.custom_minimum_size=Vector2(32,32)
	b.add_theme_constant_override("icon_max_width",20)
	b.tooltip_text=hint
	b.focus_mode=Control.FOCUS_NONE
	if action.is_valid():b.pressed.connect(action)
	parent.add_child(b)
	return b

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
	var bar:=PanelContainer.new()
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var bar_style:=StyleBoxFlat.new();bar_style.bg_color=Color("1c3442");bar_style.border_color=Color("718a96");bar_style.set_border_width_all(1);bar_style.set_corner_radius_all(6);bar_style.set_content_margin_all(3)
	bar.add_theme_stylebox_override("panel",bar_style)
	shell.add_child(bar)
	var header:=HBoxContainer.new()
	header.mouse_filter=Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation",3)
	header.alignment=BoxContainer.ALIGNMENT_CENTER
	bar.add_child(header)
	var title:=Label.new()
	title.text=_description(item)
	title.hide()
	header.add_child(title)
	var move:=_button(header,"Move",Callable())
	move.tooltip_text="Drag to move · double-click to rename"
	move.mouse_default_cursor_shape=Control.CURSOR_MOVE
	move.gui_input.connect(func(event):_drag(event,id,move))
	var zoom:=_button(header,"Edit" if item.kind=="breadboard" else "Open",func():_toggle_focus(id))
	var scale_button:=_button(header,"Size",Callable())
	scale_button.tooltip_text="Drag right to enlarge, left to shrink"
	scale_button.mouse_default_cursor_shape=Control.CURSOR_FDIAGSIZE
	scale_button.gui_input.connect(func(event):_resize_item(event,id))
	_button(header,"Store",func():store_item(id))
	_button(header,"Delete",func():_ask_delete(id))
	cards[id]={"shell":shell,"body":body,"zoom":zoom,"item":item,"title":title,"header":header,"bar":bar}
	match item.kind:
		"paper","notebook","document":_mount_page(id)
		"breadboard":_mount_board(id)
		"pencil_case":_mount_case(id)
		"calculator":_mount_calculator(id)
		"browser":_mount_browser(id)
	_layout_card(id)
	bar.minimum_size_changed.connect(func():_layout_header(id))
	_layout_header(id)

func _layout_card(id: String) -> void:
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
	var bounds:=shell.get_global_rect()
	bar.size=bar.get_combined_minimum_size()
	var screen_scale:=minf(1.0,maxf(.2,(region.size.x-8.0)/maxf(1.0,bar.size.x)))
	var inverse:=screen_scale/object_factor
	bar.scale=Vector2.ONE*inverse
	var extent:=bar.size*screen_scale
	var x:=clampf(bounds.position.x,region.position.x+4.0,maxf(region.position.x+4.0,region.end.x-extent.x-4.0))
	var y:=bounds.position.y-extent.y
	if y<region.position.y:y=bounds.position.y
	bar.position=Vector2(x-bounds.position.x,y-bounds.position.y)/object_factor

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
	if not shared_editable:return
	if not cards.has(id):return
	if expanded_id==id:
		close_expanded()
		return
	close_expanded()
	var card: Dictionary=cards[id]
	if card.has("board"):
		_open_board_editor(id)
		return
	if not card.has("page"):
		_open_object_view(id)
		return
	_flush_card(id,true)
	expanded_id=id
	focus_id=id
	expanded=PanelContainer.new()
	expanded.name="ExpandedStudyPage"
	var style:=StyleBoxFlat.new();style.bg_color=Color("172731");style.set_content_margin_all(12)
	expanded.add_theme_stylebox_override("panel",style)
	add_child(expanded)
	expanded.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column:=VBoxContainer.new();expanded.add_child(column)
	var top:=HFlowContainer.new();column.add_child(top)
	var title:=Label.new();title.text=card.item.name;title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;top.add_child(title)
	expanded_prev=_button(top,"Previous",func():turn_page(id,-1))
	expanded_label=Label.new();top.add_child(expanded_label)
	expanded_next=_button(top,"Next",func():turn_page(id,1))
	if card.item.kind!="document":_button(top,"Delete page",func():_delete_page(id))
	if card.item.ruling=="hybrid":
		expanded_types=OptionButton.new()
		for ruling in Equipment.NOTEBOOK_PAGE_TYPES:expanded_types.add_item(str(ruling).capitalize())
		top.add_child(expanded_types)
		expanded_types.item_selected.connect(func(index):
			if model.set_page_ruling(id,Equipment.NOTEBOOK_PAGE_TYPES[index]):
				card.page.ruling=model.page_ruling(card.item);card.page.queue_redraw();dirty=true
				if card.has("types"):card.types.select(index))
	for pair in [["pencil","Pencil"],["eraser","Eraser"],["text","Text"],["equation","Equation"],["answer","Pointer"]]:
		var selected_tool: String=pair[0]
		var control:=_button(top,pair[1],func():select_tool(selected_tool))
		control.disabled=selected_tool!="answer" and not _has_case()
	_button(top,"Fit",func():expanded_view.fit())
	_button(top,"Return to desk",func():close_expanded())
	expanded_view=preload("res://scripts/ui/paper_workspace/workspace/viewport.gd").new()
	expanded_view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	expanded_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	expanded_view.clip_contents=true
	column.add_child(expanded_view)
	expanded_view.mount(card.page)
	_update_expanded_page()
	expanded_view.fit.call_deferred()
	desk_area.hide()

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
	if card.item.kind=="pencil_case":
		for pair in [["pencil","Pencil"],["eraser","Eraser"],["text","Text"],["equation","Equation"]]:
			var choice: String=pair[0]
			_button(header,pair[1],func():select_tool(choice))
	_button(header,"Return to desk",close_expanded)
	var body: Control=card.body
	body.reparent(column,false)
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	desk_area.hide()

func _update_expanded_page() -> void:
	if is_instance_valid(expanded_label) and cards.has(expanded_id):
		var item: Dictionary=cards[expanded_id].item
		expanded_label.text="%d / %d"%[int(item.page)+1,item.page_count]
		if is_instance_valid(expanded_prev):expanded_prev.disabled=int(item.page)==0
		if is_instance_valid(expanded_next):expanded_next.disabled=int(item.page)==int(item.page_count)-1 and (item.kind=="document" or item.page_count>=Store.MAX_PAGES)
		if is_instance_valid(expanded_types):expanded_types.select(Equipment.NOTEBOOK_PAGE_TYPES.find(model.page_ruling(item)))

func close_expanded() -> bool:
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
	expanded_view=null
	expanded_label=null
	expanded_prev=null
	expanded_next=null
	expanded_types=null
	desk_area.show()
	panning=false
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

func _input(event: InputEvent) -> void:
	if not opened or not is_visible_in_tree():return
	if not shared_editable and event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT] and desk_area.get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled();return
	if is_instance_valid(expanded):
		if not is_instance_valid(expanded_view):return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE:
			panning=event.pressed and expanded_view.get_global_rect().has_point(event.position)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and panning:
			expanded_view.move_by(event.relative)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and expanded_view.get_global_rect().has_point(event.position):
			expanded_view.zoom_at(expanded_view.get_local_mouse_position(),1.12 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.12)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if panning:
			desk_pan+=event.relative
			_fit_canvas()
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
			get_viewport().set_input_as_handled()
			return
	if not event is InputEventMouseButton:return
	if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		resize_id=""
		if not tray_drag.is_empty():
			var stored_id:=tray_drag
			tray_drag=""
			if desk_area.get_global_rect().has_point(event.position):
				var item:=model.find(stored_id)
				if not item.is_empty():_place_in_view(item,event.position)
				restore_item(stored_id)
				get_viewport().set_input_as_handled()
			return
		if not drag_id.is_empty():
			var moved:=drag_id
			drag_id=""
			if tray.visible and tray.get_global_rect().has_point(event.position):store_item(moved)
			get_viewport().set_input_as_handled()
			return
	if event.button_index==MOUSE_BUTTON_MIDDLE:
		if event.pressed and not desk_area.get_global_rect().has_point(event.position):return
		panning=event.pressed
		get_viewport().set_input_as_handled()
		return
	if not desk_area.get_global_rect().has_point(event.position):return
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
		if child is Control and str(child.name).begins_with("DeskItem_") and child.get_global_rect().has_point(event.position):
			hit=child
			hit_item=model.find(str(child.name).trim_prefix("DeskItem_"))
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
	elif event.pressed and event.button_index==MOUSE_BUTTON_LEFT and hit!=null:hit.move_to_front()

func _unmount(id: String) -> void:
	var card: Dictionary=cards.get(id,{})
	if card.is_empty():return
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
	if item.kind in ["paper","notebook","document"]:
		var nav: HBoxContainer=card.header
		card.prev=_icon_button(nav,"back","Previous page",func():turn_page(id,-1))
		card.page_label=Label.new()
		card.page_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		nav.add_child(card.page_label)
		card.next=_icon_button(nav,"plus","Next page",func():turn_page(id,1))
		if item.kind!="document":_icon_button(nav,"minus","Delete current page",func():_delete_page(id))
		if item.ruling=="hybrid":
			var types := OptionButton.new()
			for ruling in Equipment.NOTEBOOK_PAGE_TYPES:types.add_item(ruling.capitalize())
			nav.add_child(types)
			card.types=types
			types.item_selected.connect(func(index):
				if model.set_page_ruling(id,Equipment.NOTEBOOK_PAGE_TYPES[index]):
					card.page.ruling=model.page_ruling(item)
					card.page.queue_redraw()
					dirty=true)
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
	if card.has("types"):card.types.select(Equipment.NOTEBOOK_PAGE_TYPES.find(model.page_ruling(item)))
	_update_expanded_page()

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

func _delete_page(id: String) -> void:
	if not shared_editable:return
	if not cards.has(id):return
	_flush_card(id,true)
	if model.delete_page(id):
		_load_page(cards[id])
		dirty=true

func _snapshot_page(card: Dictionary) -> void:
	var item: Dictionary=card.item
	var key := str(item.page)
	item.strokes[key]=card.page.ink.strokes.duplicate(true)
	item.annotations[key]=card.page.annotations.items.duplicate(true)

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
	board.zoom=maxf(.05,minf((board.size.x-12.0)/(extent.x+16.0),(board.size.y-12.0)/(extent.y+24.0)))
	board.pan=(board.size-extent*board.zoom)*.5-Vector2(8,12)*board.zoom
	board.queue_redraw()

func _desk_board_changed(id: String,design: Dictionary) -> void:
	if not cards.has(id):return
	var card: Dictionary=cards[id]
	if shared_mode:
		var proposed: Dictionary=card.item.duplicate(true)
		proposed.state.board=design
		if not SharedAuthority.valid_items([proposed]):
			card.board.board=card.item.state.get("board",BoardModel.empty()).duplicate(true)
			card.board.queue_redraw()
			return
	card.item.state.board=design.duplicate(true)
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
	maker.design_changed.connect(func(design):
		var issue:=BoardModel.validate(design,{},true)
		if shared_mode and issue.is_empty():
			var proposed: Dictionary=card.item.duplicate(true);proposed.state.board=design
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

func _step_desk_board(id: String,delta: float,budget: int=40,deadline: int=0) -> int:
	var card: Dictionary=cards[id]
	var board: Control=card.board
	var editing: bool=is_instance_valid(card.get("editor"))
	if editing:
		board=card.editor.canvas
		if not card.editor.simulating:return 0
	if board.board.parts.is_empty():
		if card.has("station"):
			card.station.release_native()
			card.erase("station")
		card.board_signature=""
		return 0
	card.board_elapsed=minf(.2,float(card.board_elapsed)+maxf(0.0,delta))
	if budget<=0 or (deadline>0 and Time.get_ticks_usec()>=deadline):return 0
	if not card.has("station") or bool(card.board_dirty):
		var topology: Dictionary=board.board.duplicate(true)
		topology.erase("controls");topology.erase("io_controls")
		for part in topology.parts:
			for field in ["pressed","setting","source_voltage","source_frequency","source_wave","debug"]:part.erase(field)
		var signature:=str(topology)
		if not card.has("station") or str(card.get("board_signature",""))!=signature:
			if card.has("station"):card.station.release_native()
			card.station=Station.new()
			card.station.apply({"op":"board","design":board.board.duplicate(true)})
			card.board_signature=signature
		else:
			card.station.board=board.board.duplicate(true)
			card.station.revision+=1
		card.board_dirty=false
	var station: RefCounted=card.station
	var steps:=0
	while float(card.board_elapsed)+1e-10>=.0005 and steps<budget:
		if steps>0 and deadline>0 and Time.get_ticks_usec()>=deadline:break
		station.step(.0005)
		card.board_elapsed=maxf(0.0,float(card.board_elapsed)-.0005)
		steps+=1
	board.accept_measurements(station.result)
	board.currents=station.result.get("i",{})
	board.device_states=station.firmware_states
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
	var buttons: HBoxContainer=card.header
	for value in ["pencil","eraser","text"]:
		var chosen: String=value
		var button := _icon_button(buttons,"mode_wire" if chosen=="pencil" else "minus" if chosen=="eraser" else "keyboard",chosen.capitalize(),func():select_tool(chosen))
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL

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
		var natural:=calc.get_combined_minimum_size().max(Vector2(1,1))
		calc.size=natural
		var factor:=minf(center.size.x/natural.x,center.size.y/natural.y)
		calc.scale=Vector2.ONE*maxf(.001,factor)
		calc.position=(center.size-natural*factor)*.5
	center.resized.connect(fit_calculator)
	calc.minimum_size_changed.connect(fit_calculator)
	fit_calculator.call_deferred()
	card.calculator=calc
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
	tool=value if value in ["pencil","eraser","text","equation"] and _has_case() else "answer"
	_refresh_tools()

func _refresh_tools() -> void:
	if not is_instance_valid(tool_bar):return
	var available := shared_editable and _has_case()
	if not available:tool="answer"
	tool_bar.visible=available
	for value in tool_buttons:tool_buttons[value].set_pressed_no_signal(value==tool)
	for card in cards.values():
		if card.has("page"):
			card.page.set_tool(tool,ink_color,ink_width)
			card.page.annotations.text_defaults.merge(text_defaults,true)
		if card.has("art"):
			card.art.selected=tool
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
	if not drag_id.is_empty() or not resize_id.is_empty() or not tray_drag.is_empty() or panning:return true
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
				card.title.text=_description(old)
				_layout_card(id)
				if card.has("page") and (old.page!=previous.page or old.page_count!=previous.page_count or old.page_rulings!=previous.page_rulings or old.strokes!=previous.strokes or old.annotations!=previous.annotations):_load_page(card)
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
	shared_editable=editable
	dirty=false
	_refresh_tools();_refresh_backlog()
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
		if shared_editable and cards[id].has("board") and (expanded_id.is_empty() or expanded_id==id):boards.append(id)
	if not boards.is_empty():
		var remaining:=160 if not expanded_id.is_empty() else 80
		var deadline:=Time.get_ticks_usec()+5500
		for index in boards.size():
			var id: String=boards[(board_cursor+index)%boards.size()]
			var allowance:=mini(remaining,maxi(1,ceili(float(remaining)/float(boards.size()-index))))
			remaining-=_step_desk_board(id,delta,allowance,deadline)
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
			if cards[id].shell.get_global_rect().intersects(desk_area.get_global_rect()) and cards[id].bar.get_global_rect().grow(6.0).has_point(mouse):
				hover_id=id;break
			if child.get_global_rect().has_point(mouse):break
	for id in cards:
		var card: Dictionary=cards[id]
		_layout_header(id)
		var header: Control=card.header
		var bar: Control=card.bar
		var hovered: bool=shared_editable and not is_instance_valid(expanded) and (hover_id==id or drag_id==id or resize_id==id)
		bar.modulate.a=1.0 if hovered else 0.0
		for child in header.get_children():
			if child is Control:child.mouse_filter=Control.MOUSE_FILTER_STOP if hovered else Control.MOUSE_FILTER_IGNORE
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
			entry.tool=tool;entry.ink_color=ink_color.to_html();entry.ink_width=ink_width;entry.text_settings=text_defaults
		info.append(entry)
	var context:=JSON.stringify(info)
	if context.length()>22000:
		# Keep valid JSON and explicitly indicate oversized component data.
		for entry in info:
			if entry.has("board"):
				entry.board_summary={"parts":entry.board.get("parts",[]).size(),"wires":entry.board.get("wires",[]).size(),"notice":"Detailed circuit context exceeds the transport budget."}
				entry.erase("board");entry.erase("measurements")
		context=JSON.stringify(info)
	return {"context":context,"manifest":manifest,"sources":sources,"identity":model.identity}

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
