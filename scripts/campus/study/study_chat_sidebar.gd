extends PanelContainer
## A fixed-screen chat dock, independent of desk zoom and object coordinates.
var game: Node
var workspace: Control
var column: VBoxContainer
var messages: VBoxContainer
var scroll: ScrollContainer
var entry: LineEdit
var toggle: CheckButton
var notice: Label
var all_pages: CheckButton
var cancel: Button
var collapse: Button
var collapsed:=false
var resizing:=false
var dock_width:=300.0
var history: Array=[]

func build(owner: Node,desk: Control) -> void:
	game=owner;workspace=desk
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_top=0;offset_bottom=0
	var style:=StyleBoxFlat.new();style.bg_color=Color("162b35f4");style.set_content_margin_all(8)
	style.border_color=Color("7d9ca7");style.set_border_width_all(1)
	add_theme_stylebox_override("panel",style)
	var row:=HBoxContainer.new();add_child(row)
	var grip:=ColorRect.new();grip.color=Color("7d9ca7");grip.custom_minimum_size.x=5;grip.mouse_default_cursor_shape=Control.CURSOR_HSIZE;row.add_child(grip)
	grip.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:resizing=event.pressed and not collapsed)
	column=VBoxContainer.new();column.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(column)
	collapse=Button.new();collapse.text="›";collapse.tooltip_text="Minimize or restore study chat";column.add_child(collapse);collapse.pressed.connect(_collapse)
	toggle=CheckButton.new();toggle.text="Enable AI";toggle.tooltip_text="Opt in: send your own study questions, desk context and held-V recordings to the host AI service."
	column.add_child(toggle);toggle.toggled.connect(func(on):game.study_assistant.set_opt_in(on))
	all_pages=CheckButton.new();all_pages.text="Search all pages";all_pages.button_pressed=true;all_pages.tooltip_text="Allow the tutor to inspect all pages of open documents in bounded requests. Page-number requests always work.";column.add_child(all_pages)
	all_pages.toggled.connect(func(on):game.study_assistant.scan_all=on)
	cancel=Button.new();cancel.text="Cancel AI request";cancel.hide();column.add_child(cancel)
	cancel.pressed.connect(func():game.study_assistant.cancel_request())
	notice=Label.new();notice.text="Hold V to talk";notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;column.add_child(notice)
	scroll=ScrollContainer.new();scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;column.add_child(scroll)
	messages=VBoxContainer.new();messages.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(messages)
	entry=LineEdit.new();entry.placeholder_text="Message players / @AI question";entry.max_length=500;column.add_child(entry)
	entry.text_submitted.connect(_send)
	game.session.chat_received.connect(_received)
	game.study_assistant.reply.connect(_ai_reply)
	game.study_assistant.availability_changed.connect(_availability)
	game.study_assistant.progress.connect(_progress)
	workspace.resized.connect(_apply_width)
	_apply_width()

func open_chat() -> void:
	show()
	game.study_assistant.open(workspace)
	_availability(game.study_assistant.available)
	toggle.set_pressed_no_signal(false)

func close_chat() -> void:
	game.study_assistant.close()
	toggle.set_pressed_no_signal(false)
	hide()

func _availability(enabled: bool) -> void:
	enabled=enabled and not workspace.shared_mode
	toggle.visible=enabled and not collapsed
	all_pages.visible=enabled and not collapsed
	if not enabled:toggle.set_pressed_no_signal(false)

func _apply_width() -> void:
	var width:=48.0 if collapsed else clampf(dock_width,200.0,maxf(200.0,workspace.size.x*.36))
	offset_left=-width
	offset_right=0
	workspace.set_chat_width(width)

func _collapse() -> void:
	collapsed=not collapsed
	collapse.text="‹" if collapsed else "›"
	for node in [notice,scroll,entry]:node.visible=not collapsed
	all_pages.visible=not collapsed and game.study_assistant.available and not workspace.shared_mode
	cancel.visible=not collapsed and game.study_assistant.active_request!=0
	toggle.visible=not collapsed and game.study_assistant.available and not workspace.shared_mode
	_apply_width()

func _input(event: InputEvent) -> void:
	if not visible or not resizing:return
	if event is InputEventMouseMotion:
		dock_width=clampf(dock_width-event.relative.x,200.0,maxf(200.0,workspace.size.x*.36))
		_apply_width()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:resizing=false

func _send(value: String) -> void:
	var message:=value.strip_edges()
	entry.clear()
	if message.is_empty():return
	if message.to_lower().begins_with("@ai"):
		if not workspace.shared_mode and game.study_assistant.opt_in:game.study_assistant.ask(message.substr(3).strip_edges())
		else:_line("System","Enable AI before sharing desk content.")
	else:game.session.chat(message)

func _received(_peer: int,sender: String,message: String) -> void:
	if visible:
		_line(sender,message)
		if _peer==multiplayer.get_unique_id() and game.study_assistant.opt_in:game.study_assistant.remember_message(message)

func _progress(text: String) -> void:
	if not visible:return
	notice.text=text if not text.is_empty() else "Hold V to talk"
	cancel.visible=not collapsed and game.study_assistant.active_request!=0

func _ai_reply(text: String) -> void:
	if visible:_line("Study AI",text)

func _line(sender: String,message: String) -> void:
	history.append({"sender":sender,"message":message})
	if history.size()>100:history.pop_front()
	var label:=Label.new();label.text=sender+": "+message
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color",Color("deecef"))
	messages.add_child(label)
	while messages.get_child_count()>100:messages.get_child(0).free()
	scroll.set_deferred("scroll_vertical",int(scroll.get_v_scroll_bar().max_value))
