extends CanvasLayer
const MenuTheme = preload("res://scripts/ui/design_system/theme.gd")
const MenuTokens = preload("res://scripts/ui/design_system/tokens.gd")
const MenuWidgets = preload("res://scripts/ui/design_system/widgets.gd")
const Session = preload("res://scripts/session.gd")
const RelayAccount = preload("res://scripts/relay_account.gd")
const JOIN_HISTORY := "user://join_history.cfg"
var campus_adapter: Object
var campus_dashboard: Control
var campus_hud: HBoxContainer
var navigation_room := ""
var campus_navigation = preload("res://scripts/campus/world/navigation.gd").new()
var campus_tick := 0.0
var game: Node
var screen: Control
var body: VBoxContainer
var openai_offline := true
var title: Label
var status: Label
var in_game := false
var owns_game_pause := false
var leaving_game := false
var joining := false
var page := "home"
var panel: PanelContainer
var menu_page: Control
var menu_scroll: ScrollContainer
var join_address: LineEdit
var join_port: LineEdit
var join_code: LineEdit
var direct_join: CheckButton
var pending_host: MultiplayerPeer
var relay_account := RelayAccount.new()
var relay_identity := {}
var relay_onboarding_url := ""
var relay_setup_waiting := false
var relay_login_pending := false
var room_notice: Label
var notice_time := 0.0
var join_connect: Button
var join_back: Button
var join_spinner: ProgressBar
var join_timeout: Timer
var page_transition: Tween
var menu_subtitle: Label
func build(owner_game: Node) -> void:
	game=owner_game
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(relay_account)
	layer=60 # Menus must remain usable above the death overlay.
	screen=Control.new()
	screen.theme=_startup_theme()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	var shade := ColorRect.new()
	shade.color=Color(.018,.034,.056,.18)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(shade)
	panel = PanelContainer.new()
	panel.position=Vector2(64,64)
	panel.custom_minimum_size=Vector2(440,580)
	var menu_skin:=StyleBoxFlat.new()
	menu_skin.bg_color=Color(.027,.055,.085,.92)
	menu_skin.border_color=Color(.29,.46,.52,.62)
	menu_skin.set_border_width_all(1)
	menu_skin.set_corner_radius_all(18)
	menu_skin.set_content_margin_all(22)
	menu_skin.shadow_color=Color(0,0,0,.26)
	menu_skin.shadow_size=18
	panel.add_theme_stylebox_override("panel",menu_skin)
	screen.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	panel.add_child(column)
	title=Label.new()
	title.add_theme_font_size_override("font_size",34)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	menu_subtitle=Label.new()
	menu_subtitle.text="CAMPUS LIFE  /  LEARN · EXPLORE · CONNECT"
	menu_subtitle.modulate=Color("80dfc5")
	menu_subtitle.add_theme_font_size_override("font_size",11)
	menu_subtitle.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	column.add_child(menu_subtitle)
	menu_scroll=ScrollContainer.new()
	menu_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	menu_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(menu_scroll)
	body=VBoxContainer.new()
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",12)
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	menu_scroll.add_child(body)
	status=Label.new()
	status.custom_minimum_size=Vector2(0,40)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size",14)
	column.add_child(status)
	screen.resized.connect(_layout_menu)
	panel.minimum_size_changed.connect(func():
		if page in ["host","singleplayer"]:_layout_menu.call_deferred())
	game.ui.menu.hide()

	game.session.message_received.connect(func(text):status.text=text)
	game.session.roster_changed.connect(func():
		if not joining:return
		if not game.session.online:
			_set_join_pending(false)
		elif game.session.roster.has(multiplayer.get_unique_id()):
			var history := ConfigFile.new()
			if _joining_direct():
				history.set_value("connection", "address", _join_host(join_address.text))
				history.set_value("connection", "port", int(join_port.text.strip_edges()))
				history.save(JOIN_HISTORY)
			_set_join_pending(false)
			status.text = "Connected."
			game.capture()
	)
	join_timeout = Timer.new()
	join_timeout.one_shot = true
	join_timeout.wait_time = 12.0
	add_child(join_timeout)
	join_timeout.timeout.connect(func():
		if not joining:return
		_set_join_pending(false)
		game.session.leave()
		status.text = "Connection timed out. Check the address and port." if _joining_direct() else "Connection timed out. Ask the host to check the room code.")
	home()
	call_deferred("_refresh_initial_home")
## Scoped presentation: no mutation of the gameplay HUD or global themes.
func _startup_theme() -> Theme:
	var skin:=MenuTheme.create()
	skin.default_font_size=15
	for type in ["Button","PrimaryButton","QuietButton","DangerButton","OptionButton"]:
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var fill:=Color("172c40")
			if type=="PrimaryButton":fill=Color("23665f")
			elif type=="DangerButton":fill=Color("47313e")
			if state=="hover":fill=fill.lightened(.12)
			elif state in ["pressed","hover_pressed"]:fill=fill.darkened(.14)
			elif state=="disabled":fill=Color("253442")
			var style:=StyleBoxFlat.new()
			style.bg_color=fill
			style.border_color=Color("4d827f") if type=="PrimaryButton" else Color("2c4759")
			style.set_border_width_all(1 if type=="PrimaryButton" or state=="hover" else 0)
			style.set_corner_radius_all(8)
			style.content_margin_left=12;style.content_margin_right=12
			style.content_margin_top=7;style.content_margin_bottom=7
			skin.set_stylebox(state,type,style)
		skin.set_font_size("font_size",type,15)
	return skin

func _animate_page() -> void:
	if is_instance_valid(page_transition):page_transition.kill()
	if game.client_preferences.values.reduced_motion:
		body.modulate.a=1.0
		return
	body.modulate.a=.7
	page_transition=create_tween()
	page_transition.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	page_transition.tween_property(body,"modulate:a",1.0,.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _refresh_initial_home() -> void:
	if page=="home" and not in_game:home()
func clear(next_page: String,heading: String) -> void:
	if is_instance_valid(menu_page):
		screen.remove_child(menu_page)
		menu_page.queue_free()
		menu_page = null
	panel.visible = next_page not in ["view_courses", "characters", "settings", "animation_world"]
	page=next_page
	body.add_theme_constant_override("separation", 7 if next_page=="home" else 12)
	title.text=heading
	# Play options fit without a scroll bar at normal sizes. The layout
	# method can enable a scrollbar only if the actual window is too short.
	menu_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED if next_page in ["host","singleplayer"] else ScrollContainer.SCROLL_MODE_AUTO
	menu_scroll.set_deferred("scroll_vertical",0)
	status.custom_minimum_size.y=0 if next_page in ["host","singleplayer","home"] else 28
	title.add_theme_font_size_override("font_size", 27 if next_page in ["join","host","singleplayer"] else 34)
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	status.text=""
	status.visible = next_page != "pause"
	panel.custom_minimum_size=Vector2.ZERO
	call_deferred("_layout_menu")
	_animate_page()
func _layout_menu() -> void:
	if not is_instance_valid(panel):return
	var edge:=clampf(screen.size.x*.035,12.0,48.0)
	var available:=Vector2(maxf(1.0,screen.size.x-edge*2.0),maxf(1.0,screen.size.y-24.0))
	panel.custom_minimum_size=Vector2.ZERO
	var target_width:=460.0 if page in ["host","singleplayer","join"] else 408.0
	if page in ["openai","programming"]:target_width=580.0
	var target_height:=530.0 if page=="home" else 450.0 if page in ["host","singleplayer","join"] else 610.0
	if page in ["host","singleplayer"]:
		# Measure the entire form, including headers, margins and actions.
		# Measuring body independently of scroll mode avoids toggling between
		# a small scrollable minimum and a larger non-scrollable minimum.
		var scroll_min:=menu_scroll.get_combined_minimum_size().y
		var form_height:=panel.get_combined_minimum_size().y-scroll_min+maxf(scroll_min,body.get_combined_minimum_size().y)
		var fits:=form_height<=available.y
		var mode:=ScrollContainer.SCROLL_MODE_DISABLED if fits else ScrollContainer.SCROLL_MODE_AUTO
		if menu_scroll.vertical_scroll_mode!=mode:menu_scroll.vertical_scroll_mode=mode
		target_height=form_height if fits else available.y
	panel.size=Vector2(minf(target_width,available.x),minf(target_height,available.y))
	panel.position=Vector2(edge,maxf(12.0,(screen.size.y-panel.size.y)*.5))

func _action_icon(value: String) -> String:
	if "Back" in value or "Leave" in value:return "back"
	if "Course" in value or "Class" in value or "Lecture" in value:return "course"
	if "Settings" in value:return "settings"
	if "Character" in value:return "palette"
	if "Shop" in value:return "cart"
	if "Join" in value or "Connect" in value:return "network"
	if "Quit" in value:return "close"
	if "sheet" in value:return "inventory"
	return "play"
func button(text: String,callback: Callable) -> void:
	var control := _host_button(text,body,callback)
	if page=="home":control.custom_minimum_size.y=40
	if text in ["Singleplayer","Host Game","Connect","Resume"]:control.theme_type_variation="PrimaryButton"
	elif text in ["Quit","Leave to Main Menu"]:control.theme_type_variation="DangerButton"
func text(value: String) -> void:
	var label := Label.new()
	label.text=value
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(label)
func field(value: String,hint: String) -> LineEdit:
	_host_label(hint,body,14)
	var input := LineEdit.new()
	input.text=value
	input.placeholder_text=hint
	input.custom_minimum_size.y=38
	body.add_child(input)
	return input
func home() -> void:
	if pending_host != null:
		pending_host.close()
		pending_host = null
		game.menu_campus.hold(false)
	if joining:
		_set_join_pending(false)
		game.session.leave()
	if not in_game and is_instance_valid(game.menu_campus):game.menu_campus.show_menu()
	screen.show()
	clear("home","College Simulator")
	text("Make the campus your own.")
	button("Host Game",func():network_page(false))
	button("Singleplayer",singleplayer_page)
	button("Join Game",func():network_page(true))
	var separator:=HSeparator.new()
	body.add_child(separator)
	button("View Courses",view_courses_page)
	button("Character Customizer",characters_page)
	button("Settings",settings_page)
	button("Animation World (Debug)",animation_world_page)
	button("Quit",func():game.session.quit_gracefully())
func network_page(join: bool) -> void:
	clear("join" if join else "host","JOIN GAME" if join else "HOST GAME")
	if join:
		_build_join()
		return
	_build_play(false)

func _build_join() -> void:
	text("Connect to a hosted college session.")
	var fields := _session_form()
	var room_fields := VBoxContainer.new()
	fields.add_child(room_fields)
	join_code = _join_field(room_fields, "Room code", "", "Enter your host’s code")
	join_code.max_length = 85
	direct_join = CheckButton.new()
	direct_join.text = "Use direct IP"
	fields.add_child(direct_join)
	var address_fields := VBoxContainer.new()
	fields.add_child(address_fields)
	var history := ConfigFile.new()
	history.load(JOIN_HISTORY)
	join_address = _join_field(address_fields, "Host address", str(history.get_value("connection", "address", "")), "IP or hostname, e.g. 192.168.1.20")
	join_address.max_length = 253
	join_port = _join_field(address_fields, "Port", str(history.get_value("connection", "port", Session.PORT)), str(Session.PORT))
	join_port.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	join_port.custom_minimum_size.x = 110
	join_port.max_length = 5
	var actions := _session_actions("Connect", "network", _connect_to_host)
	join_back = actions.get_child(0)
	join_connect = actions.get_child(1)
	join_spinner = ProgressBar.new()
	join_spinner.indeterminate = true
	join_spinner.show_percentage = false
	join_spinner.custom_minimum_size.y = 6
	body.add_child(join_spinner)
	join_spinner.hide()
	join_address.text_submitted.connect(func(_value: String): _connect_to_host())
	join_port.text_submitted.connect(func(_value: String): _connect_to_host())
	join_code.text_submitted.connect(func(_value: String): _connect_to_host())
	address_fields.hide()
	direct_join.toggled.connect(func(direct: bool):
		room_fields.visible = not direct
		address_fields.visible = direct
	)
	join_code.grab_focus.call_deferred()

func _session_form() -> VBoxContainer:
	var form := PanelContainer.new()
	body.add_child(form)
	var fields := VBoxContainer.new()
	fields.add_theme_constant_override("separation", 7)
	form.add_child(fields)
	_host_label("Playing as " + game.characters.display_name(), fields, 17)
	return fields

func _session_actions(caption: String, icon: String, action: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	body.add_child(row)
	var back := MenuWidgets.action("Back", "back", home)
	var primary := MenuWidgets.action(caption, icon, action, true)
	for control in [back, primary]:
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		control.custom_minimum_size.y = 46
		row.add_child(control)
	return row

func _build_play(offline: bool) -> void:
	text("Explore the campus on your own." if offline else "Host a college session for other players to join.")
	var fields := _session_form()
	if not offline:
		var connected := relay_account.connected()
		var caption := "Relay account · Connected" if connected else "Relay account · Not connected"
		fields.add_child(MenuWidgets.action(caption, "settings", relay_account_page))
	fields.add_child(MenuWidgets.action("OpenAI Settings","settings",_openai_page.bind(offline)))
	fields.add_child(MenuWidgets.action("Programming Setup","code",_programming_page.bind(offline)))
	var actions := _session_actions("Play", "play", _start_play.bind(offline))
	actions.get_child(1).disabled = not offline and not relay_account.connected() and Session.relay_endpoint().is_empty()

func _programming_page(offline: bool) -> void:
	clear("programming","Programming Setup")
	text("Judge0 runs code on a remote server. The Code Editor asks before sending a program and its input. HTML previews and JSON checks run locally.")
	var runner:=preload("res://scripts/campus/computers/ide_execution.gd").new()
	body.add_child(runner)
	runner.configure_from_host()
	var address:=LineEdit.new()
	address.placeholder_text="HTTPS compiler address"
	address.text=runner.endpoint
	body.add_child(address)
	var token:=LineEdit.new()
	token.placeholder_text="Optional API token for this run"
	token.secret=true
	token.text=runner.credential
	body.add_child(token)
	address.text_changed.connect(func(_value: String):token.clear())
	_host_button("Use public Judge0",body,func():address.text=runner.PUBLIC_ENDPOINT;token.clear())
	var feedback:=_host_label("",body)
	_host_button("Test Connection",body,func():
		if not runner.set_provider(address.text,token.text) or runner.endpoint.is_empty():
			feedback.text="Enter a valid compiler address."
			return
		feedback.text="Checking available languages…"
		var result: Dictionary=await runner.supported_runtimes()
		if is_instance_valid(feedback):
			feedback.text=str(result.error) if result.has("error") else "Connected · %d runtimes"%result.runtimes.size())
	var back:=func():
		if offline:singleplayer_page()
		else:network_page(false)
	_host_button("Save",body,func():
		if not runner.set_provider(address.text,token.text):
			feedback.text="Enter a valid HTTPS compiler address."
		elif runner.save_provider()!=OK:feedback.text="Could not save programming settings."
		else:back.call())
	_host_button("Cancel",body,back)

func _openai_page(offline: bool) -> void:
	openai_offline=offline
	clear("openai","OpenAI Settings")
	_host_button("Back",body,_back_from_openai)
	var controls:=preload("res://scripts/campus/ui/openai_settings.gd").new()
	controls.add_theme_constant_override("separation",8)
	body.add_child(controls)
	controls.build(game,func(value: String):status.text=value,_back_from_openai)

func _back_from_openai() -> void:
	if openai_offline:singleplayer_page()
	else:network_page(false)

func relay_account_page() -> void:
	clear("relay_account", "RELAY ACCOUNT")
	if relay_login_pending:
		text("Complete Cloudflare verification in your browser. To use a different email, cancel sign in, then switch users on the Cloudflare website.")
		button("Cancel Sign In", _relay_cancel_login)
	elif relay_account.connected():
		text("Connected · " + str(relay_account.identity.get("name", "Cloudflare")))
		text(str(relay_account.identity.get("email", "")))
		button("View Cloudflare Account", func(): OS.shell_open(RelayAccount.dashboard(relay_account.identity.account_id)))
		button("Log Out", _relay_logout)
	elif relay_identity.has("accounts"):
		if not relay_onboarding_url.is_empty():
			text("Finish Cloudflare Workers setup in your browser. College Simulator will connect the relay automatically when it is ready.")
			button("Open Cloudflare Workers Setup", func(): OS.shell_open(relay_onboarding_url))
		else:
			text("Choose the Cloudflare account to use for hosting.")
		for account: Dictionary in relay_identity.accounts:
			button(str(account.get("name", "Cloudflare")), _relay_deploy.bind(account))
		button("Sign In Again", _relay_login)
	else:
		text("Authorize College Simulator in your browser. You can create a Cloudflare account there if needed.")
		button("Log In with Cloudflare", _relay_login)
	if not relay_account.connected():
		button("Open Cloudflare Dashboard", func(): OS.shell_open("https://dash.cloudflare.com/"))
	button("Back", network_page.bind(false))

func _relay_cancel_login() -> void:
	var error := relay_account.cancel_login()
	status.text = "Cancelling Cloudflare sign in…" if error == OK else "Could not cancel Cloudflare sign in: " + error_string(error)

func _relay_login() -> void:
	if relay_account.busy or relay_setup_waiting:
		status.text = "Cloudflare setup is already running."
		return
	relay_login_pending = true
	relay_account_page()
	status.text = "Preparing Cloudflare tools. Your browser will open if sign-in is needed."
	relay_onboarding_url = ""
	var result := await relay_account.run("login")
	relay_login_pending = false
	relay_identity = result if result.ok else {}
	if page != "relay_account":
		return
	relay_account_page()
	if not result.ok:
		status.text = result.error
	elif relay_identity.accounts.size() == 1:
		_relay_deploy(relay_identity.accounts[0])

func _relay_deploy(account: Dictionary) -> void:
	if relay_account.busy or relay_setup_waiting:
		return
	status.text = "Setting up your relay…"
	var result := await relay_account.run("deploy", str(account.id))
	for attempt in range(3):
		if not result.get("needs_onboarding", false):
			break
		# A new Workers account can become ready shortly after the first attempt.
		await get_tree().create_timer(2.0).timeout
		result = await relay_account.run("deploy", str(account.id))
	if result.get("needs_onboarding", false):
		relay_onboarding_url = result.onboarding_url
		if page == "relay_account":
			relay_account_page()
			OS.shell_open(relay_onboarding_url)
			relay_setup_waiting = true
			status.text = "Waiting for Cloudflare Workers setup…"
			for attempt in range(20):
				await get_tree().create_timer(15.0).timeout
				if page != "relay_account":
					break
				result = await relay_account.run("deploy", str(account.id))
				if not result.get("needs_onboarding", false):
					break
			relay_setup_waiting = false
			if page == "relay_account" and result.get("needs_onboarding", false):
				status.text = "Cloudflare Workers setup is still incomplete. Select your account to try again."
		if result.get("needs_onboarding", false):
			return
	if result.ok:
		relay_onboarding_url = ""
		result["name"] = account.get("name", "Cloudflare")
		result["email"] = relay_identity.get("email", "")
		if relay_account.set_identity(result) != OK:
			result = {"ok": false, "error": "Could not save your relay account."}
	if page == "relay_account":
		relay_account_page()
		status.text = "Relay connected. You can now host a game." if result.ok else result.error
	elif page == "host":
		network_page(false)

func _relay_logout() -> void:
	if relay_account.busy:
		return
	var result := await relay_account.run("logout")
	if result.ok and relay_account.set_identity({}) == OK:
		relay_identity.clear()
		if page == "relay_account":
			relay_account_page()
		elif page == "host":
			network_page(false)
	elif page == "relay_account":
		status.text = str(result.get("error", "Could not clear your saved relay account."))

func _start_play(offline: bool) -> void:
	if pending_host != null:
		return
	if not offline and not relay_account.connected() and Session.relay_endpoint().is_empty():
		return
	var id: String = game.characters.selected
	if not id.is_empty() and not game.characters.profiles.any(func(profile): return profile.id == id):
		status.text = "Select an available character before playing."
		return
	var player_name: String = game.characters.display_name()
	game.menu_campus.hold(true)
	if offline:
		game.session.local_name = player_name
		game.session.leave()
	else:
		var peer := Session.RelayPeer.new()
		var endpoint := relay_account.endpoint() if relay_account.connected() else Session.relay_endpoint()
		var error := peer.open(endpoint, "", str(relay_account.identity.get("host_key", "")))
		if error == OK:
			pending_host = peer
			status.text = "Creating a room…"
			while pending_host == peer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
				await get_tree().process_frame
				peer.poll()
			if pending_host != peer:
				return
			pending_host = null
		if error != OK or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			game.menu_campus.hold(false)
			status.text = peer.failure if error == OK else error_string(error)
			return
		game.session.start_relay_host(peer, player_name)
		if relay_account.connected():
			peer.room_code = RelayAccount.invite(str(relay_account.identity.host), peer.room_code)
	var result: Dictionary = game.school.start_activity({"mode": "Freeplay"})
	if not result.get("ok", false):
		game.session.leave()
		game.menu_campus.hold(false)
		status.text = str(result.get("error", "Could not start Play."))
		return
	game.ui.name_input.text = player_name
	if offline:game.dc_lab.restore_carried_pcbs(1)
	game.capture()
	if not game.session.room_code().is_empty():
		_show_room_notice(game.session.room_code())

func _join_field(parent: VBoxContainer, caption: String, value: String, placeholder: String) -> LineEdit:
	_host_label(caption, parent, 14)
	var input := LineEdit.new()
	input.accessibility_name = caption
	input.text = value
	input.placeholder_text = placeholder
	input.custom_minimum_size.y = 40
	parent.add_child(input)
	return input

func _joining_direct() -> bool:
	return direct_join.button_pressed

func _connect_to_host() -> void:
	if joining:return
	var id: String = game.characters.selected
	if not id.is_empty() and not game.characters.profiles.any(func(profile):return profile.id == id):
		status.text = "Select an available character before connecting."
		return
	if not _joining_direct():
		var invite := RelayAccount.parse_invite(join_code.text, Session.relay_endpoint())
		if invite.is_empty():
			status.text = "Paste the full room code from your host."
			return
		var name: String = game.characters.display_name()
		var error: Error = game.session.join_relay(invite.code, name, invite.endpoint)
		if error != OK:
			status.text = "Could not connect to the relay. " + error_string(error)
			return
		game.ui.name_input.text = name
		_set_join_pending(true)
		status.text = "Connecting…"
		return
	var address := _join_host(join_address.text)
	if address.is_empty():
		status.text = "Enter a valid IP address or hostname."
		join_address.grab_focus()
		return
	var port_value := join_port.text.strip_edges()
	if not port_value.is_valid_int() or int(port_value) < 1 or int(port_value) > 65535:
		status.text = "Enter a port from 1 to 65535."
		join_port.grab_focus()
		return
	var player_name: String = game.characters.display_name()
	var result: Error = game.session.join_game(address, player_name, int(port_value))
	if result != OK:
		status.text = "Could not start the connection. " + error_string(result)
		return
	game.ui.name_input.text = player_name
	_set_join_pending(true)
	status.text = "Connecting…"

func _set_join_pending(value: bool) -> void:
	joining = value
	if not is_instance_valid(join_connect):return
	join_connect.disabled = value
	join_code.editable = not value
	direct_join.disabled = value
	join_address.editable = not value
	join_port.editable = not value
	join_back.text = "Cancel" if value else "Back"
	join_spinner.visible = value
	if value:join_timeout.start()
	else:join_timeout.stop()

static func _join_host(raw: String) -> String:
	var value := raw.strip_edges()
	if value.begins_with("[") and value.ends_with("]"):value = value.substr(1, value.length() - 2)
	if value.is_valid_ip_address():return value
	var hostname := value.trim_suffix(".")
	if hostname.is_empty() or hostname.length() > 253:return ""
	var pattern := RegEx.create_from_string("^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$")
	var numeric := RegEx.create_from_string("^[0-9.]+$")
	if numeric.search(hostname):return ""
	for part in hostname.split("."):
		if not pattern.search(part):return ""
	return value

func singleplayer_page() -> void:
	clear("singleplayer","SINGLEPLAYER")
	_build_play(true)

func _mount_page(control: Control, source: Node) -> void:
	menu_page = control
	screen.add_child(menu_page)
	menu_page.build(source)
	menu_page.closed.connect(pause_menu if in_game else home)

func _host_label(value: String,parent: Node,size := 16) -> Label:
	var label := MenuWidgets.text(value,"SubtitleLabel" if size>=18 else "Label");label.add_theme_font_size_override("font_size",size);parent.add_child(label);return label

func _host_button(value: String,parent: Node,callback: Callable,toggle := false) -> Button:
	var control := MenuWidgets.action(value,_action_icon(value),callback);control.custom_minimum_size.y=52;control.alignment=HORIZONTAL_ALIGNMENT_LEFT;control.toggle_mode=toggle
	control.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	control.pressed.connect(func():game.sfx.play("ui"));parent.add_child(control)
	if toggle:control.toggled.connect(func(selected):control.theme_type_variation="PrimaryButton" if selected else "Button")
	return control

func view_courses_page() -> void:
	if not is_instance_valid(game.school):return
	clear("view_courses","View Courses")
	_mount_page(preload("res://scripts/campus/ui/gradebook_page.gd").new(), game.school)

func set_campus_adapter(adapter: Object) -> void:
	campus_adapter=adapter
	if adapter.has_signal("navigation_requested") and not adapter.navigation_requested.is_connected(_campus_navigate): adapter.navigation_requested.connect(_campus_navigate)
	if not is_instance_valid(campus_hud):
		campus_hud=preload("res://scripts/campus/ui/campus_hud.gd").new(); campus_hud.position=Vector2(28,128); add_child(campus_hud)
func _campus_navigate(room_id: String) -> void:
	if room_id.is_empty():
		navigation_room=""
		campus_navigation.clear()
	elif campus_navigation.select_room(room_id,game.player.global_position):
		navigation_room=room_id
func campus_page() -> void:
	if not is_instance_valid(campus_adapter) and ResourceLoader.exists("res://scripts/campus/world/room_registry.gd") and ResourceLoader.exists("res://scripts/campus_course_provider.gd"):
		campus_adapter=preload("res://scripts/campus/ui/campus_adapter.gd").new()
		campus_adapter.configure(game.school,load("res://scripts/campus/world/room_registry.gd").new(),load("res://scripts/campus_course_provider.gd").new())
		set_campus_adapter(campus_adapter)
	if not is_instance_valid(campus_adapter):
		status.text="Campus services are not connected yet. Use the laboratory menus below."
		return
	if is_instance_valid(campus_dashboard): return
	campus_dashboard=preload("res://scripts/campus/ui/campus_dashboard.gd").new()
	screen.add_child(campus_dashboard)
	campus_dashboard.build(campus_adapter)
	campus_dashboard.activity_started.connect(func():campus_dashboard.queue_free(); game.capture())
func settings_page() -> void:
	clear("settings","Settings")
	_mount_page(preload("res://scripts/campus/ui/settings_page.gd").new(), game)
func animation_world_page() -> void:
	clear("animation_world","Animation World")
	_mount_page(preload("res://scenes/AnimationWorld.tscn").instantiate(), game)
func pause_menu() -> void:
	game.release_mouse()
	if in_game and not game.session.online and not get_tree().paused:
		owns_game_pause = true
		_set_classroom_simulation_pause(true)
		get_tree().paused = true
	screen.show()
	clear("pause","MENU")
	var code: String = game.session.room_code()
	if not code.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		body.add_child(row)
		var code_label := _host_label("Room code  " + code, row, 16)
		code_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		code_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		var copy := Button.new()
		copy.text = "Copy"
		row.add_child(copy)
		copy.pressed.connect(func():
			DisplayServer.clipboard_set(code)
			copy.text = "Copied"
		)
	var connections:=HBoxContainer.new()
	connections.add_theme_constant_override("separation",12)
	body.add_child(connections)
	var runner:=preload("res://scripts/campus/computers/ide_execution.gd").new()
	runner.configure_from_host()
	var ai_status: String="Not connected"
	if game.host_openai.configured() and game.host_openai.enabled:
		ai_status="Connected" if game.host_openai.verified_for_class() else "Key connected"
	for service in [["OpenAI",ai_status],["Judge0",runner.connection_status()]]:
		var badge:=PanelContainer.new()
		badge.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		badge.theme_type_variation="CardPanel"
		connections.add_child(badge)
		var label:=_host_label("%s · %s"%service,badge,13)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	runner.free()
	button("Resume",func():game.capture())
	button("View Courses",view_courses_page)
	button("Settings",settings_page)
	button("Leave to Main Menu",leave_game)
func leave_game() -> void:
	if leaving_game:return
	leaving_game=true
	_release_game_pause()
	joining=false
	notice_time = 0.0
	_campus_navigate("")
	game._stand_from_chair()
	if not await game.session.leave_gracefully():
		leaving_game=false
		return
	in_game=false
	game.school._identity_changed()
	game.school.start("Freeplay",0)
	game.shop_room.active=false
	game.release_mouse()
	home()
	leaving_game=false
func entered() -> void:
	_release_game_pause()
	in_game=true
	screen.hide()
	if is_instance_valid(game.menu_campus):game.menu_campus.enter_game()
	game.camera.current=true

func _set_classroom_simulation_pause(value: bool) -> void:
	# Only the offline host menu owns the scene pause. Opening a menu on
	# a multiplayer peer must never suspend the host's classroom.
	for field in ["school","lecture_classes","faculty"]:
		var node: Node=game.get(field)
		if is_instance_valid(node) and node.has_method("set_simulation_paused"):node.set_simulation_paused(value)

func _release_game_pause() -> void:
	if owns_game_pause:
		owns_game_pause = false
		_set_classroom_simulation_pause(false)
		get_tree().paused = false

func _input(event: InputEvent) -> void:
	if not owns_game_pause or not screen.visible: return
	if page == "settings" and is_instance_valid(menu_page) and menu_page.handle_binding(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		escape()

func escape() -> void:
	if screen.visible:
		if page=="openai":_back_from_openai();return
		if page not in ["home","pause"]:
			if in_game:pause_menu()
			else:home()
		elif in_game:game.capture()
	else:pause_menu()
func characters_page() -> void:
	clear("characters","Your Characters")
	_mount_page(preload("res://scripts/campus/ui/character_selector.gd").new(), game)

func _show_room_notice(code: String) -> void:
	if not is_instance_valid(room_notice):
		room_notice = Label.new()
		room_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		room_notice.add_theme_font_size_override("font_size", 22)
		room_notice.add_theme_color_override("font_shadow_color", Color.BLACK)
		room_notice.add_theme_constant_override("shadow_offset_x", 2)
		room_notice.add_theme_constant_override("shadow_offset_y", 2)
		add_child(room_notice)
	room_notice.text = "Room code  " + code
	notice_time = 5.0

func _process(delta: float) -> void:
	campus_tick+=delta
	if is_instance_valid(campus_hud):
		var computer_open: bool=is_instance_valid(game.computer_room_adapter) and is_instance_valid(game.computer_room_adapter.desktop) and game.computer_room_adapter.desktop.visible
		var paper_open: bool=is_instance_valid(game.paper_ui) and game.paper_ui.screen.visible
		var phone_open: bool=is_instance_valid(game.smartphones) and game.smartphones.is_ui_open()
		campus_hud.visible=in_game and not screen.visible and not computer_open and not paper_open and not phone_open and game.client_preferences.values.hud
		if in_game and campus_tick>=0.25 and is_instance_valid(campus_adapter) and is_instance_valid(campus_adapter.registry):
			campus_tick=0.0
			var registry: Object=campus_adapter.registry
			var room: Dictionary=registry.call("get_room",registry.call("locate",game.player.global_position))
			var state: Dictionary=game.school.get("activity") if game.school.has_method("start_activity") else {"mode":game.school.mode}
			campus_hud.update_state(room,state,float(game.school.remaining) if game.school.phase=="assignment" else -1.0,campus_navigation.update(game.player.global_position))
			if not game.client_preferences.values.room_names:
				campus_hud.location.get_parent().get_parent().hide()
	if is_instance_valid(room_notice):
		notice_time = maxf(0, notice_time - delta)
		room_notice.visible = notice_time > 0 and in_game and not screen.visible
		var notice_top := 24.0
		if is_instance_valid(campus_hud) and campus_hud.is_visible_in_tree():
			notice_top = maxf(notice_top, campus_hud.get_global_rect().end.y + 8.0)
		room_notice.position = Vector2((get_viewport().get_visible_rect().size.x - room_notice.size.x) * 0.5, notice_top)

func experiment_page() -> void:
	clear("experiment","EXPERIMENT")
	text("Configure the nearest workstation.")
	var mode := OptionButton.new()
	for name in ["Free Laboratory","Guided Learning","Practical Exam","Cooperative Challenge"]:mode.add_item(name)
	body.add_child(mode)
	var task := OptionButton.new()
	for name in ["Balanced Wye","Balanced Delta","Power factor correction"]:task.add_item(name)
	body.add_child(task)
	var component := OptionButton.new()
	for name in ["Resistors","Inductors","Capacitors"]:component.add_item(name)
	body.add_child(component)
	button("Apply",func():game._request({"op":"configure","mode":mode.get_item_text(mode.selected),"task":task.selected,"element":component.selected});status.text="Requested workstation setup.")
	button("Back",pause_menu)
