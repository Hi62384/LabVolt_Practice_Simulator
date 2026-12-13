extends Control
## Local, personal desk. Cards are independent live controls; storage unmounts
## them so hidden browsers and calculators do not continue running.
const Store = preload("res://scripts/campus/study/study_desk_store.gd")
const Page = preload("res://scripts/campus/study/study_desk_page.gd")
const Calculator = preload("res://scripts/scientific_calculator.gd")
const Browser = preload("res://scripts/campus/computers/browser_surface.gd")
const Equipment = preload("res://scripts/campus/items/equipment_configuration.gd")
const CaseArt = preload("res://scripts/ui/paper_workspace/tools/body.gd")
const LOGICAL := Vector2(1440,720)
const SIZES := {"paper":Vector2(302,446),"notebook":Vector2(350,510),"pencil_case":Vector2(310,260),"calculator":Vector2(330,560),"browser":Vector2(660,490)}
const NAMES := ["Paper","Notebook","Pencil case","Calculator","Browser viewport"]
var model := Store.new()
var canvas: Control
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
var backlog_rows: VBoxContainer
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
	canvas=Control.new()
	canvas.name="DeskItems"
	canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	canvas.size=LOGICAL
	resized.connect(_fit_canvas)
	_fit_canvas()
	set_process(false)

func _fit_canvas() -> void:
	if not is_instance_valid(canvas):return
	var factor := minf(size.x/LOGICAL.x,size.y/LOGICAL.y)
	canvas.scale=Vector2.ONE*maxf(.001,factor)
	canvas.position=(size-LOGICAL*factor)*.5

func _button(parent: Node, title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text=title
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func build_toolbar(parent: Control) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation",6)
	parent.add_child(row)
	kind_picker=OptionButton.new()
	for title in NAMES:kind_picker.add_item(title)
	row.add_child(kind_picker)
	ruling_picker=OptionButton.new()
	row.add_child(ruling_picker)
	page_count=SpinBox.new()
	page_count.min_value=1
	page_count.max_value=Store.MAX_PAGES
	page_count.value=16
	page_count.suffix=" pages"
	row.add_child(page_count)
	kind_picker.item_selected.connect(func(_i):_spawn_options())
	spawn_button=_button(row,"+ Spawn",func():
		var ruling := "lined"
		if ruling_picker.selected>=0:ruling=ruling_picker.get_item_text(ruling_picker.selected).to_lower()
		spawn_item(Store.KINDS[kind_picker.selected],ruling,int(page_count.value)))
	backlog_button=_button(row,"Stored items (0)",_show_backlog)
	status=Label.new()
	status.theme_type_variation="MutedLabel"
	row.add_child(status)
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
	var help := Label.new()
	help.text="Drag item titles • Double-click text to edit"
	help.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tool_bar.add_child(help)
	backlog=PopupPanel.new()
	backlog.name="StudyBacklog"
	add_child(backlog)
	var list := VBoxContainer.new()
	backlog.add_child(list)
	list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := Label.new()
	title.text="Stored items"
	list.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	list.add_child(scroll)
	backlog_rows=VBoxContainer.new()
	backlog_rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(backlog_rows)
	_button(list,"Close storage",backlog.hide)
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
	_spawn_options()
	_refresh_tools()
	_refresh_backlog()

func _spawn_options() -> void:
	var index := kind_picker.selected
	ruling_picker.clear()
	for value in Equipment.NOTEBOOK_PAGE_TYPES:ruling_picker.add_item(value.capitalize())
	if index==1:ruling_picker.add_item("Hybrid")
	ruling_picker.select(0)
	ruling_picker.visible=index in [0,1]
	page_count.visible=index==1

func open(owner_identity: String) -> void:
	if opened:close()
	if model.identity!=owner_identity or model.identity.is_empty():
		model.open(owner_identity)
		dirty=false
	opened=true
	focus_id=""
	drag_id=""
	tool="answer"
	for item in model.items:
		if not item.stored:_mount(item)
	_refresh_tools()
	_refresh_backlog()
	set_process(true)

func close() -> void:
	if not opened:return
	_flush_all(true)
	_save()
	for id in cards.keys():_unmount(id)
	opened=false
	drag_id=""
	focus_id=""
	backlog.hide()
	confirmation.hide()
	rename_dialog.hide()
	set_process(false)

func spawn_item(kind: String,ruling := "lined",pages := 16) -> Dictionary:
	if not opened:return {}
	var item := model.spawn(kind,ruling,pages)
	if item.is_empty():
		status.text="Desk or storage is full."
		return {}
	if not focus_id.is_empty():_toggle_focus(focus_id)
	_mount(item)
	dirty=true
	_refresh_tools()
	_refresh_backlog()
	return item

func store_item(id: String) -> bool:
	if not cards.has(id):return false
	_flush_card(id,true)
	if not model.store(id):return false
	_unmount(id)
	dirty=true
	_refresh_tools()
	_refresh_backlog()
	_save()
	return true

func restore_item(id: String) -> bool:
	if not model.restore(id):return false
	if not focus_id.is_empty():_toggle_focus(focus_id)
	_mount(model.find(id))
	dirty=true
	_refresh_tools()
	_refresh_backlog()
	_save()
	return true

func delete_item(id: String) -> bool:
	if not model.remove(id):return false
	if cards.has(id):_unmount(id)
	dirty=true
	_refresh_tools()
	_refresh_backlog()
	_save()
	return true

func rename_item(id: String,value: String) -> bool:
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
	backlog.hide()
	pending_rename=id
	rename_field.text=item.name
	rename_dialog.popup_centered(Vector2i(440,160))
	rename_field.grab_focus()
	rename_field.select_all()

func _ask_delete(id: String) -> void:
	backlog.hide()
	pending_delete=id
	confirmation.popup_centered(Vector2i(440,160))

func _show_backlog() -> void:
	_refresh_backlog()
	backlog.popup_centered(Vector2i(570,440))

func _refresh_backlog() -> void:
	if not is_instance_valid(backlog_rows):return
	for child in backlog_rows.get_children():
		backlog_rows.remove_child(child)
		child.queue_free()
	var count := 0
	for item in model.items:
		if not item.stored:continue
		count+=1
		var id: String=item.id
		var line := HBoxContainer.new()
		backlog_rows.add_child(line)
		var label := Label.new()
		label.text=_description(item)
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		line.add_child(label)
		var restore := _button(line,"Restore",func():restore_item(id))
		restore.disabled=model.active_count()>=Store.MAX_ACTIVE
		_button(line,"Rename",func():_ask_rename(id))
		_button(line,"Delete",func():_ask_delete(id))
	if count==0:
		var empty := Label.new()
		empty.text="No stored items. Use Store on any desk item."
		backlog_rows.add_child(empty)
	backlog_button.text="Stored items (%d)"%count
	spawn_button.disabled=model.items.size()>=Store.MAX_ITEMS or model.active_count()>=Store.MAX_ACTIVE

func _description(item: Dictionary) -> String:
	var name: String=item.name
	if item.kind=="paper":name+=" · "+str(item.ruling).capitalize()
	if item.kind=="notebook":name+=" · %s · %d pages"%[str(item.ruling).capitalize(),item.page_count]
	return name

func _mount(item: Dictionary) -> void:
	var id: String=item.id
	var shell := PanelContainer.new()
	shell.name="DeskItem_"+id
	shell.clip_contents=true
	var style := StyleBoxFlat.new()
	style.bg_color=Color("253b45")
	style.border_color=Color("8aa5ad")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left=8
	style.content_margin_right=8
	style.content_margin_top=6
	style.content_margin_bottom=8
	shell.add_theme_stylebox_override("panel",style)
	canvas.add_child(shell)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",5)
	shell.add_child(stack)
	var header := HBoxContainer.new()
	stack.add_child(header)
	var title := Label.new()
	title.text=_description(item)
	title.clip_text=true
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.mouse_filter=Control.MOUSE_FILTER_STOP
	title.mouse_default_cursor_shape=Control.CURSOR_MOVE
	title.tooltip_text="Drag to move; double-click to rename"
	header.add_child(title)
	title.gui_input.connect(func(event):_drag(event,id,title))
	var zoom := _button(header,"Expand",func():_toggle_focus(id))
	_button(header,"Store",func():store_item(id))
	var delete := _button(header,"×",func():_ask_delete(id))
	delete.tooltip_text="Permanently delete this item"
	var body := VBoxContainer.new()
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	stack.add_child(body)
	cards[id]={"shell":shell,"body":body,"zoom":zoom,"item":item,"title":title}
	match item.kind:
		"paper","notebook":_mount_page(id)
		"pencil_case":_mount_case(id)
		"calculator":_mount_calculator(id)
		"browser":_mount_browser(id)
	_layout_card(id)
	shell.minimum_size_changed.connect(func():_layout_card(id))

func _layout_card(id: String) -> void:
	if not cards.has(id):return
	var card: Dictionary=cards[id]
	var shell: Control=card.shell
	var target: Vector2=SIZES[card.item.kind]
	if focus_id==id:target=LOGICAL-Vector2(36,24)
	shell.size=target
	var travel := (LOGICAL-shell.size).max(Vector2.ZERO)
	shell.position=travel*.5 if focus_id==id else Vector2(card.item.position)*travel
	card.zoom.text="Shrink" if focus_id==id else "Expand"

func _toggle_focus(id: String) -> void:
	if not cards.has(id):return
	var previous := focus_id
	focus_id="" if previous==id else id
	if not previous.is_empty():_layout_card(previous)
	if not focus_id.is_empty():
		_layout_card(focus_id)
		cards[focus_id].shell.move_to_front()

func _drag(event: InputEvent,id: String,title: Label) -> void:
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
			if focus_id==id:_toggle_focus(id)
			shell.move_to_front()
			drag_id=id
			drag_offset=canvas.get_local_mouse_position()-shell.position
		else:drag_id=""
		title.accept_event()
	elif event is InputEventMouseMotion and drag_id==id:
		var travel := (LOGICAL-shell.size).max(Vector2.ONE)
		var pos := (canvas.get_local_mouse_position()-drag_offset).clamp(Vector2.ZERO,travel)
		card.item.position=pos/travel
		shell.position=pos
		dirty=true
		title.accept_event()

func _input(event: InputEvent) -> void:
	if not opened or not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:return
	if not canvas.get_global_rect().has_point(event.position):return
	# Raise the topmost object under the pointer, even when clicked in its body.
	var children := canvas.get_children()
	children.reverse()
	for child in children:
		if child is Control and child.get_global_rect().has_point(event.position):
			child.move_to_front()
			return

func _unmount(id: String) -> void:
	var card: Dictionary=cards.get(id,{})
	if card.is_empty():return
	if card.has("browser"):card.browser.close_session()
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
	if item.kind=="notebook":
		var nav := HBoxContainer.new()
		body.add_child(nav)
		card.prev=_button(nav,"‹",func():turn_page(id,-1))
		card.page_label=Label.new()
		card.page_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		nav.add_child(card.page_label)
		card.next=_button(nav,"›",func():turn_page(id,1))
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
	card.page=sheet
	var fit := func():
		var factor := minf(holder.size.x/Page.DIMENSIONS.x,holder.size.y/Page.DIMENSIONS.y)
		sheet.scale=Vector2.ONE*maxf(.001,factor)
		sheet.position=(holder.size-Page.DIMENSIONS*factor)*.5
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
	if card.has("page_label"):
		card.page_label.text="%d / %d"%[int(item.page)+1,item.page_count]
		card.prev.disabled=item.page==0
		card.next.disabled=item.page==item.page_count-1
	if card.has("types"):card.types.select(Equipment.NOTEBOOK_PAGE_TYPES.find(model.page_ruling(item)))

func turn_page(id: String,delta: int) -> bool:
	if not cards.has(id):return false
	var card: Dictionary=cards[id]
	if not card.has("page"):return false
	_flush_card(id,true)
	if not model.turn_page(id,delta):return false
	_load_page(card)
	dirty=true
	return true

func _snapshot_page(card: Dictionary) -> void:
	var item: Dictionary=card.item
	var key := str(item.page)
	item.strokes[key]=card.page.ink.strokes.duplicate(true)
	item.annotations[key]=card.page.annotations.items.duplicate(true)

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
	var buttons := HBoxContainer.new()
	body.add_child(buttons)
	for value in ["pencil","eraser","text"]:
		var chosen: String=value
		var button := _button(buttons,chosen.capitalize(),func():select_tool(chosen))
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _mount_calculator(id: String) -> void:
	var card: Dictionary=cards[id]
	var calc := Calculator.new()
	calc.graph_storage_key="study_"+model.identity.sha256_text().left(16)+"_"+id
	var center := CenterContainer.new()
	center.size_flags_vertical=Control.SIZE_EXPAND_FILL
	card.body.add_child(center)
	center.add_child(calc)
	card.calculator=calc
	var saved: Dictionary=card.item.state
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
	var available := _has_case()
	if not available:tool="answer"
	tool_bar.visible=available
	for value in tool_buttons:tool_buttons[value].set_pressed_no_signal(value==tool)
	for card in cards.values():
		if card.has("page"):card.page.set_tool(tool,ink_color,ink_width)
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
		if item.state!=snapshot:item.state=snapshot;dirty=true
	elif card.has("browser"):
		var snapshot: Dictionary=card.browser.parked_tabs()
		# Do not overwrite saved URLs if Chromium is unavailable.
		var urls: Array=snapshot.get("urls",[])
		if urls.any(func(url):return str(url).begins_with("https://") or str(url).begins_with("http://")) and item.state!=snapshot:item.state=snapshot;dirty=true

func _flush_all(finish: bool) -> void:
	for id in cards.keys():_flush_card(id,finish)

func _save() -> void:
	if not dirty:return
	if model.save():
		dirty=false
		status.text="Saved locally"
	else:status.text="Save failed — desk retained in memory"

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and opened:
		_flush_all(true)
		_save()

func _process(delta: float) -> void:
	if not opened:return
	elapsed+=delta
	if elapsed>=2.0:
		elapsed=0.0
		_flush_all(false)
		_save()
