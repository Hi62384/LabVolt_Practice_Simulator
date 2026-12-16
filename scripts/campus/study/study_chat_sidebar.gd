extends PanelContainer
## Chat stays at a fixed scale while the desk moves underneath.
const Tokens = preload("res://scripts/ui/design_system/tokens.gd")
const Widgets = preload("res://scripts/ui/design_system/widgets.gd")
const Context = preload("res://scripts/campus/study/study_context.gd")
const ReplyFormat = preload("res://scripts/campus/study/study_reply_format.gd")
const PLAYER := 0
const AI := 1
const TYPING_TIMEOUT := 1800
const TYPING_INTERVAL := 750

var game: Node
var workspace: Control
var title: Label
var settings_button: Button
var settings: VBoxContainer
var content: VBoxContainer
var modes: HBoxContainer
var player_mode: Button
var ai_mode: Button
var messages: VBoxContainer
var scroll: ScrollContainer
var empty: Label
var entry: LineEdit
var send_button: Button
var references: MenuButton
var toggle: CheckButton
var notice: Label
var all_pages: CheckButton
var cancel: Button
var collapse: Button
var grip: ColorRect
var collapsed := false
var resizing := false
var dock_width := 332.0
var history: Array[Dictionary] = []
var drafts := ["",""]
var mode := PLAYER
var ai_available := false
var progress_text := ""
var last_keystroke := 0
var next_typing_ping := 0
var typing := false
var status_elapsed := 0.0

func build(owner: Node,desk: Control) -> void:
	game = owner
	workspace = desk
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	add_theme_stylebox_override("panel",Tokens.surface(Color("11252f"),Color("3a555e"),10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",4)
	add_child(row)
	grip = ColorRect.new()
	grip.color = Color.TRANSPARENT
	grip.custom_minimum_size.x = 5
	grip.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	row.add_child(grip)
	grip.mouse_entered.connect(func():grip.color = Color("42646d"))
	grip.mouse_exited.connect(func():grip.color = Color.TRANSPARENT)
	grip.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			resizing = event.pressed)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",10)
	row.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",4)
	column.add_child(header)
	title = Widgets.text("Study chat","SubtitleLabel")
	header.add_child(title)
	settings_button = _header_button(header,"settings","AI settings")
	settings_button.toggle_mode = true
	settings_button.toggled.connect(_show_settings)
	collapse = _header_button(header,"minus","Collapse chat")
	collapse.pressed.connect(_collapse)

	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",9)
	column.add_child(content)
	var settings_card := PanelContainer.new()
	settings_card.add_theme_stylebox_override("panel",Tokens.surface(Color("182f39"),Color("324f57"),8))
	content.add_child(settings_card)
	settings = VBoxContainer.new()
	settings.add_theme_constant_override("separation",4)
	settings_card.add_child(settings)
	settings_card.hide()
	toggle = CheckButton.new()
	toggle.text = "Enable Study AI"
	toggle.tooltip_text = "Allow the host AI service to receive your study questions, desk context and held-V recordings."
	toggle.add_theme_font_size_override("font_size",14)
	settings.add_child(toggle)
	settings.add_child(Widgets.text("Shares desk context and held-V recordings with the host AI service.","MutedLabel"))
	all_pages = CheckButton.new()
	all_pages.text = "Search open pages"
	all_pages.add_theme_font_size_override("font_size",14)
	all_pages.tooltip_text = "Allow the tutor to inspect all pages of open documents. Page-number requests always work."
	settings.add_child(all_pages)
	toggle.toggled.connect(_toggle_ai)
	all_pages.toggled.connect(func(on):game.study_assistant.scan_all = on)

	modes = HBoxContainer.new()
	modes.add_theme_constant_override("separation",4)
	content.add_child(modes)
	player_mode = _mode_button("Players",PLAYER)
	ai_mode = _mode_button("Study AI",AI)
	var thread := PanelContainer.new()
	thread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thread.add_theme_stylebox_override("panel",Tokens.surface(Color("0d2029"),Color("243e47"),6))
	content.add_child(thread)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	thread.add_child(scroll)
	messages = VBoxContainer.new()
	messages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	messages.add_theme_constant_override("separation",6)
	scroll.add_child(messages)
	empty = Widgets.text("","MutedLabel")
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.add_theme_stylebox_override("normal",Tokens.surface(Color.TRANSPARENT,Color.TRANSPARENT,10))
	messages.add_child(empty)

	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation",5)
	content.add_child(status)
	notice = Widgets.text("","MutedLabel")
	notice.add_theme_font_size_override("font_size",12)
	status.add_child(notice)
	cancel = Button.new()
	cancel.text = "Cancel"
	cancel.add_theme_font_size_override("font_size",12)
	cancel.pressed.connect(func():game.study_assistant.cancel_request())
	status.add_child(cancel)

	var composer := HBoxContainer.new()
	composer.add_theme_constant_override("separation",5)
	content.add_child(composer)
	references = MenuButton.new()
	references.icon = Widgets.icon("course")
	references.expand_icon = true
	references.add_theme_constant_override("icon_max_width",16)
	references.custom_minimum_size = Vector2(32,38)
	references.tooltip_text = "Reference an open desk item"
	references.accessibility_name = references.tooltip_text
	composer.add_child(references)
	references.about_to_popup.connect(_reference_menu)
	references.get_popup().index_pressed.connect(func(index):
		var name: String = references.get_popup().get_item_metadata(index)
		if not entry.text.is_empty() and not entry.text.ends_with(" "):entry.insert_text_at_caret(" ")
		entry.insert_text_at_caret(Context.item_reference(name) + " ")
		entry.grab_focus()
		_sync_composer())
	entry = LineEdit.new()
	entry.custom_minimum_size = Vector2(0,38)
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.add_theme_font_size_override("font_size",14)
	composer.add_child(entry)
	send_button = Button.new()
	send_button.text = "Send"
	send_button.theme_type_variation = "PrimaryButton"
	send_button.add_theme_font_size_override("font_size",14)
	composer.add_child(send_button)
	entry.text_submitted.connect(_send)
	entry.text_changed.connect(_draft_changed)
	entry.focus_exited.connect(_stop_typing)
	send_button.pressed.connect(func():_send(entry.text))
	game.session.chat_received.connect(_received)
	game.session.restarted.connect(_clear_thread)
	game.study_assistant.reply.connect(_ai_reply)
	game.study_assistant.transcript.connect(_transcribed)
	game.study_assistant.availability_changed.connect(_availability)
	game.study_assistant.progress.connect(_progress)
	workspace.resized.connect(_apply_width)
	set_process(false)
	_apply_width()

func _header_button(parent: HBoxContainer,icon_name: String,hint: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(30,30)
	button.icon = Widgets.icon(icon_name)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width",16)
	button.add_theme_stylebox_override("normal",Tokens.surface(Color("192e38"),Color("41616a"),4))
	button.add_theme_stylebox_override("hover",Tokens.surface(Color("23434c"),Tokens.ACCENT,4))
	button.add_theme_stylebox_override("pressed",Tokens.surface(Color("23434c"),Tokens.ACCENT,4))
	button.tooltip_text = hint
	parent.add_child(button)
	return button

func _mode_button(label: String,target: int) -> Button:
	var button := Button.new()
	button.text = label
	button.toggle_mode = true
	button.custom_minimum_size.y = 30
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size",13)
	button.add_theme_stylebox_override("normal",Tokens.surface(Color("172e38"),Color("304953"),4))
	button.add_theme_stylebox_override("hover",Tokens.surface(Color("25454e"),Color("61868b"),4))
	button.add_theme_stylebox_override("pressed",Tokens.surface(Color("244a4d"),Color("679b96"),4))
	button.add_theme_stylebox_override("hover_pressed",button.get_theme_stylebox("pressed"))
	modes.add_child(button)
	button.pressed.connect(func():_select_mode(target))
	return button

func open_chat() -> void:
	show()
	game.study_assistant.open(workspace)
	toggle.set_pressed_no_signal(false)
	all_pages.set_pressed_no_signal(game.study_assistant.scan_all)
	progress_text = ""
	_availability(game.study_assistant.available)
	_select_mode(PLAYER)
	set_process(true)

func close_chat() -> void:
	_stop_typing()
	resizing = false
	game.study_assistant.close()
	toggle.set_pressed_no_signal(false)
	_show_settings(false)
	entry.release_focus()
	set_process(false)
	hide()

func _availability(enabled: bool) -> void:
	ai_available = enabled and not workspace.shared_mode
	settings_button.visible = ai_available and not collapsed
	modes.visible = ai_available
	if not ai_available:
		toggle.set_pressed_no_signal(false)
		_show_settings(false)
		_select_mode(PLAYER)
	else:
		_sync_composer()

func _toggle_ai(on: bool) -> void:
	game.study_assistant.set_opt_in(on)
	_sync_composer()

func _show_settings(on: bool) -> void:
	var visible_now := on and ai_available and not collapsed
	settings.get_parent().visible = visible_now
	settings_button.set_pressed_no_signal(visible_now)

func _select_mode(target: int) -> void:
	if not ai_available:
		target = PLAYER
	if target != mode:
		_stop_typing()
		drafts[mode] = entry.text
		mode = target
		entry.max_length = 500
		entry.text = drafts[mode]
		entry.caret_column = entry.text.length()
	player_mode.set_pressed_no_signal(mode == PLAYER)
	ai_mode.set_pressed_no_signal(mode == AI)
	if mode == AI and not game.study_assistant.opt_in:
		_show_settings(true)
	for line in history:
		line.card.visible = line.mode == mode
	_refresh_empty()
	_sync_composer()
	for index in range(history.size()-1,-1,-1):
		if history[index].mode == mode:
			scroll.ensure_control_visible.call_deferred(history[index].card)
			break

func _sync_composer() -> void:
	var can_ask: bool = ai_available and game.study_assistant.opt_in
	var waiting: bool = mode == AI and (game.study_assistant.active_request != 0 or game.study_assistant.recording_held)
	entry.placeholder_text = "Message nearby players…" if mode == PLAYER else ("Ask a study question…" if can_ask else "Enable Study AI first")
	entry.max_length = 500 if mode == AI or entry.text.to_lower().begins_with("@ai") else 100
	references.visible = mode == AI
	references.disabled = not can_ask
	entry.editable = mode == PLAYER or can_ask
	send_button.disabled = not entry.editable or waiting or entry.text.strip_edges().is_empty()
	all_pages.disabled = not can_ask
	_refresh_status()

func _reference_menu() -> void:
	var popup := references.get_popup()
	popup.clear()
	for item in workspace.model.items:
		if not item.stored:
			popup.add_item(str(item.name))
			popup.set_item_metadata(popup.item_count-1,str(item.name))
	if popup.item_count == 0:
		popup.add_item("No open desk items")
		popup.set_item_disabled(0,true)

func _refresh_empty() -> void:
	empty.text = "Nearby player messages appear here." if mode == PLAYER else "Ask about the work on your desk."
	empty.visible = not history.any(func(line):return line.mode == mode)

func _width_limit() -> float:
	return clampf(workspace.size.x*.37,226.0,420.0)

func _apply_width() -> void:
	var width := 52.0 if collapsed else clampf(dock_width,226.0,_width_limit())
	offset_left = -width
	offset_right = 0
	workspace.set_chat_width(width)

func _collapse() -> void:
	collapsed = not collapsed
	resizing = false
	if collapsed:
		_stop_typing()
		entry.release_focus()
		_show_settings(false)
	collapse.icon = Widgets.icon("chat" if collapsed else "minus")
	collapse.tooltip_text = "Open study chat" if collapsed else "Collapse chat"
	title.visible = not collapsed
	content.visible = not collapsed
	grip.visible = not collapsed
	settings_button.visible = ai_available and not collapsed
	_apply_width()

func _input(event: InputEvent) -> void:
	if not visible or not resizing:
		return
	if event is InputEventMouseMotion:
		dock_width = clampf(dock_width-event.relative.x,226.0,_width_limit())
		_apply_width()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		resizing = false

func _send(value: String) -> void:
	var message := value.strip_edges()
	if message.is_empty():
		return
	var ai_shortcut := message.to_lower().begins_with("@ai")
	if ai_shortcut or mode == AI:
		if not ai_available or not game.study_assistant.opt_in:
			if ai_available:
				_select_mode(AI)
			else:
				_line("System","Study AI is unavailable.",PLAYER)
			return
		if ai_shortcut:
			message = message.substr(3).strip_edges()
		if message.is_empty() or game.study_assistant.active_request != 0 or game.study_assistant.recording_held:
			return
		entry.clear()
		_stop_typing()
		_select_mode(AI)
		_line("You",message,AI,true)
		game.study_assistant.ask(message)
	else:
		entry.clear()
		_stop_typing()
		game.session.chat(message)
	_sync_composer()

func _draft_changed(value: String) -> void:
	_sync_composer()
	if mode == PLAYER and not value.strip_edges().is_empty() and not value.to_lower().begins_with("@ai"):
		last_keystroke = Time.get_ticks_msec()
		_update_typing(last_keystroke)
	else:
		_stop_typing()

func _update_typing(now: int) -> void:
	if mode != PLAYER or not entry.has_focus() or now-last_keystroke >= TYPING_TIMEOUT or last_keystroke == 0:
		_stop_typing()
	elif not typing or now >= next_typing_ping:
		game.session.set_chat_typing(true)
		typing = true
		next_typing_ping = now + TYPING_INTERVAL

func _stop_typing() -> void:
	if typing:
		game.session.set_chat_typing(false)
	typing = false
	last_keystroke = 0

func _process(delta: float) -> void:
	if collapsed:
		return
	status_elapsed += delta
	if status_elapsed < .2:
		return
	status_elapsed = 0.0
	_update_typing(Time.get_ticks_msec())
	_refresh_status()

func _refresh_status() -> void:
	var text := ""
	if mode == AI:
		text = progress_text
		if text.is_empty() and game.study_assistant.opt_in:
			text = "Hold V to talk"
	else:
		var names := PackedStringArray()
		for peer in game.session.roster:
			if int(peer) != multiplayer.get_unique_id() and game.session.chat_typing_visible(int(peer)):
				names.append(str(game.session.roster[peer].get("name","Student")))
		if names.size() == 1:
			text = names[0] + " is typing…"
		elif names.size() == 2:
			text = " and ".join(names) + " are typing…"
		elif names.size() > 2:
			text = "%d players are typing…" % names.size()
	notice.text = text
	notice.visible = not text.is_empty()
	cancel.visible = mode == AI and game.study_assistant.active_request != 0

func _received(peer: int,sender: String,message: String) -> void:
	if not visible:
		return
	var own := peer == multiplayer.get_unique_id()
	_line("You" if own else sender,message,PLAYER,own)
	if own and game.study_assistant.opt_in:
		game.study_assistant.remember_message(message)

func _progress(text: String) -> void:
	if not visible:
		return
	progress_text = text
	if game.study_assistant.recording_held and ai_available:
		_select_mode(AI)
	_sync_composer()

func _transcribed(text: String) -> void:
	if visible and ai_available:
		_line("You",text,AI,true)

func _ai_reply(text: String) -> void:
	if visible and ai_available:
		_line("Study AI",text,AI)

func _line(sender: String,message: String,channel: int,own := false) -> void:
	var bar := scroll.get_v_scroll_bar()
	var follow := bar.max_value - bar.page - bar.value < 35.0
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",Tokens.surface(Color("22424a") if own else Color("182f39"),Color("34545d"),8))
	var bubble := VBoxContainer.new()
	bubble.add_theme_constant_override("separation",3)
	card.add_child(bubble)
	var author := Widgets.text(sender,"MutedLabel")
	author.add_theme_font_size_override("font_size",12)
	author.add_theme_color_override("font_color",Tokens.ACCENT if channel == AI and not own else Tokens.MUTED)
	bubble.add_child(author)
	if channel == AI and not own:
		ReplyFormat.append(bubble,message)
	else:
		var body := RichTextLabel.new()
		body.text = message
		body.fit_content = true
		body.scroll_active = false
		body.selection_enabled = true
		body.add_theme_font_size_override("normal_font_size",15)
		body.add_theme_color_override("default_color",Tokens.INK)
		bubble.add_child(body)
	messages.add_child(card)
	card.visible = channel == mode
	history.append({"mode":channel,"card":card})
	if history.size() > 100:
		var old: Dictionary = history.pop_front()
		old.card.queue_free()
	_refresh_empty()
	if card.visible and follow:
		scroll.ensure_control_visible.call_deferred(card)

func _clear_thread() -> void:
	for line in history:
		line.card.queue_free()
	history.clear()
	drafts = ["",""]
	entry.clear()
	_stop_typing()
	_refresh_empty()
	_sync_composer()
