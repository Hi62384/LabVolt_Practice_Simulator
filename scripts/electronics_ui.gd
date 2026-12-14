extends CanvasLayer
const Dorm = preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Board=preload("res://scripts/breadboard_model.gd")
const Profile = preload("res://scripts/electronics_profile.gd")
const KitUI = preload("res://scripts/ui/design_system/widgets.gd")
const KitArt = preload("res://scripts/electronics/component_shop_ui/catalog_presentation.gd")
const KitGrid = preload("res://scripts/ui/design_system/responsive_grid.gd")
const KitValues = preload("res://scripts/electronics/component_values/values.gd")
const KIT_COMPONENT_TYPES := {
	"R":"Resistors", "variable_resistor":"Resistors", "C":"Capacitors", "polar_cap":"Capacitors", "variable_cap":"Capacitors",
	"L":"Inductors", "variable_inductor":"Inductors", "D":"Diodes", "LED":"LEDs",
	"pot":"Potentiometers", "bjt":"Transistors", "V":"Power supplies", "portable_source":"Power supplies", "button":"Buttons",
	"toggle":"Switches", "logic":"Logic gates", "native_controller":"Microcontroller boards",
	"timer555":"Timers", "signal_transformer":"Transformers", "opamp":"Op-amps",
	"flip74":"Flip-flops", "shift595":"Shift registers"
}
var kit_editor_open := false
var kit_search := ""
var kit_part_groups := {"included":"","available":""}
var game: Node
var shop_adapter=preload("res://scripts/electronics/component_shop_ui/shop_adapter.gd").new()
var profile=preload("res://scripts/electronics_profile.gd").new()
var screen: PanelContainer
var body: VBoxContainer
var status: Label
var canvas: Control
var active := false
var bench := -1
var creative := false
var current_page := "shop"
var page_scroll: ScrollContainer
var view_cache := {}
var board_view := {}
var shop_search := ""
var shop_section := 0
var bundle_overlay: ColorRect
var bundle_receipts: Array[Dictionary] = []
var notebook_saved := {}
var notebook_failed_save := {}
var designing := false
var workspace: Control
var design_preview=preload("res://scripts/dc_station.gd").new()
var preview_signature := ""
var preview_clock := 0.0
var analyzer_details: Label
var retired_io_canvases: Array=[]
var panel_generation := 0
var notebook_pending := false
var kit_name_drafts := {}
var kit_name_requests := {}
var kit_name_version := 0
var kit_name_delay := -1.0
var kit_name_saving := false
var kit_name_field: LineEdit
var kit_name_id := ""
var kit_name_character := ""
# Keep pending world edits outside the disposable workspace; the server may
# acknowledge after the user closes the editor or switches inventory pages.
var pending_board_edits: Dictionary={}

func build(owner_game: Node) -> void:
	game=owner_game;layer=45
	profile.open(game.characters.selected)
	load_view()
	game.session.restarted.connect(func():
		notebook_saved.clear();notebook_failed_save.clear();panel_generation+=1;notebook_pending=false
		var interrupted_kit: String=""
		for pending in pending_board_edits.values():
			interrupted_kit=str(pending.get("kit",""))
			break
		pending_board_edits.clear()
		_reset_kit_name_requests()
		if is_instance_valid(canvas) and is_instance_valid(workspace) and workspace.maker:
			canvas.read_only=false
			# A queued edit may never reach the old host after a restart.
			# Restore its last confirmed kit instead of showing an optimistic board.
			if not interrupted_kit.is_empty() and profile.data.get("kits",{}).has(interrupted_kit):
				canvas.reset_interaction()
				canvas.board=profile.data.kits[interrupted_kit].board.duplicate(true)
				canvas.history.clear();canvas.future.clear();canvas.queue_redraw())
	game.school.updated.connect(save_notebook)
	game.characters.changed.connect(func():
		if not game.front.in_game:
			profile.open(game.characters.selected);notebook_saved.clear();notebook_failed_save.clear();load_view()
	)
	screen=PanelContainer.new();screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);screen.offset_left=24;screen.offset_right=-24;screen.offset_top=24;screen.offset_bottom=-24;add_child(screen);screen.hide()
	screen.theme = preload("res://scripts/ui/design_system/theme.gd").create()
	var skin := StyleBoxFlat.new();skin.bg_color=Color("10222c");skin.set_corner_radius_all(12)
	for side in ["left","right","top","bottom"]:skin.set("content_margin_"+side,20)
	screen.add_theme_stylebox_override("panel",skin)
func button(parent: Node,text: String,callback: Callable) -> Button:
	var b := Button.new();b.text=text;b.custom_minimum_size.y=34;parent.add_child(b)
	var generation := panel_generation
	b.pressed.connect(func():
		if active and generation==panel_generation:callback.call()
	)
	return b
func label(parent: Node,text: String) -> Label:
	var l := Label.new();l.text=text
	if parent==body:l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l);return l
# The host queue can decline an edit when full/unbound; never show it as saved.
# In offline play the DC station may acknowledge synchronously during this call.
func request_placed_board_edit(index: int,kit_id: String,candidate: Dictionary) -> bool:
	if not pending_board_edits.is_empty():return false
	if game.session.online and not game.electronics_trade.authority.bound:return false
	var request_id: String=Crypto.new().generate_random_bytes(16).hex_encode()
	pending_board_edits[request_id]={"index":index,"kit":kit_id}
	var action: Dictionary={"op":"board","design":candidate.duplicate(true),"edit_placed_kit":true,"edit_request_id":request_id}
	if not game.electronics_trade.authority.request_world(index,action):
		pending_board_edits.erase(request_id)
		return false
	return true

func complete_placed_board_edit(index: int,request_id: String,accepted: bool,authoritative: Dictionary) -> void:
	if not pending_board_edits.has(request_id):return
	var request: Dictionary=pending_board_edits[request_id]
	if int(request.index)!=index:return
	pending_board_edits.erase(request_id)
	var kit_id: String=str(request.kit)
	var kit: Dictionary=profile.data.get("kits",{}).get(kit_id,{})
	if kit.is_empty():return
	var before: Dictionary=kit.board.duplicate(true)
	var confirmed: bool=accepted and not authoritative.is_empty() and Board.validate(authoritative,kit.items,false).is_empty()
	var shown: Dictionary=authoritative.duplicate(true) if not authoritative.is_empty() and Board.validate(authoritative,{},true).is_empty() else before.duplicate(true)
	if confirmed:kit.board=authoritative.duplicate(true)
	if active and current_page=="board" and bench==index and is_instance_valid(canvas):
		if is_instance_valid(workspace) and workspace.maker:
			canvas.reset_interaction()
			canvas.board=shown.duplicate(true)
			canvas.read_only=false
			canvas.history.clear()
			canvas.future.clear()
			var adapter=workspace.get_meta("host_adapter",null)
			if adapter!=null:
				adapter.accepted_history.clear()
				adapter.accepted_future.clear()
			canvas.queue_redraw()
			workspace.notify("Board edit accepted by host." if confirmed else "Host rejected the board edit; restored the deployed circuit.")
		else:
			canvas.read_only=false
	if confirmed:
		if profile.save()!=OK:
			game.ui.log_message("The deployed circuit changed, but the kit save could not be queued. Save the kit again after reconnecting.")
	elif is_instance_valid(game.ui):
		game.ui.log_message("The host did not accept the breadboard edit.")

func close() -> void:
	clear_bundle_reveals()
	remember_view()
	active=false
	_release_design_preview()
	_flush_kit_names()
	panel_generation+=1;notebook_pending=false
	retire_io_canvas();screen.hide()
	if game.front.in_game:game.capture()
	else:game.front.screen.show()
func show_bundle_receipt(receipt: Dictionary) -> void:
	if not active or current_page != "shop" or receipt.get("items", {}).is_empty():
		return
	bundle_receipts.append(receipt)
	if not is_instance_valid(bundle_overlay):
		_show_next_bundle()

func _show_next_bundle() -> void:
	if bundle_receipts.is_empty():
		return
	bundle_overlay = preload("res://scripts/ui/store_bundles_equipment/bundle_reveal.gd").new()
	bundle_overlay.theme = screen.theme
	add_child(bundle_overlay)
	bundle_overlay.call("build", bundle_receipts.pop_front(), _dismiss_bundle_reveal)

func _dismiss_bundle_reveal() -> void:
	if is_instance_valid(bundle_overlay):
		bundle_overlay.hide()
		bundle_overlay.queue_free()
		bundle_overlay = null
	_show_next_bundle()

func clear_bundle_reveals() -> void:
	bundle_receipts.clear()
	_dismiss_bundle_reveal()

func cancel_workspace_action() -> bool:
	if is_instance_valid(bundle_overlay):
		_dismiss_bundle_reveal()
		return true
	if active and current_page=="shop" and is_instance_valid(shop_adapter.panel) and shop_adapter.panel.close_guide():return true
	if active and designing and is_instance_valid(workspace):
		var projects: Node=workspace.get_meta("host_adapter").projects
		if is_instance_valid(projects.confirmation):projects.close_confirmation()
		elif is_instance_valid(projects.browser):projects.leave_browser()
		elif not workspace.cancel_action():workspace.invoke("close")
		return true
	return active and current_page in ["board", "design"] and is_instance_valid(workspace) and workspace.cancel_action()
func open(page := "shop",index := -1,show_projects := true) -> void:
	if page != "shop": clear_bundle_reveals()
	if page=="kits" and (not active or current_page!="kits"):
		kit_editor_open=false
		kit_search=""
		kit_part_groups={"included":"","available":""}
	if page in ["kits","counter"] and not at_kit_builder():
		game.ui.log_message("Use the Components Counter in the Electronics Workshop.")
		if active: status.text = "Use the Components Counter in the Electronics Workshop."
		return
	var name_editor_state := _kit_name_editor_state(page)
	_flush_kit_name_navigation(page,index)
	panel_generation+=1;notebook_pending=false
	remember_view();retire_io_canvas();_release_design_preview();active=true;current_page=page;bench=index;creative=game.school.mode=="Creative Freeplay";designing=page=="design"
	game.release_mouse();game.front.screen.hide()
	if page=="kit_world":
		screen.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		screen.offset_left=-150;screen.offset_right=150
		screen.offset_top=-100;screen.offset_bottom=100
	else:
		screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		screen.offset_left=24;screen.offset_right=-24;screen.offset_top=24;screen.offset_bottom=-24
	screen.show()
	for child in screen.get_children():screen.remove_child(child);child.queue_free()
	var column := VBoxContainer.new();screen.add_child(column)
	var bar := HBoxContainer.new();column.add_child(bar)
	var title: Label
	if page in ["shop","design"] or (page=="board" and index>=0):bar.hide()
	if page!="shop":
		title=label(bar,"ELECTRONICS STUDIO");title.add_theme_font_size_override("font_size",26);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if page in ["kits","counter"]:title.text="COMPONENTS COUNTER"
		elif page=="supplies":title.text="STUDY SUPPLIES"
		elif page=="inventory":title.text="INVENTORY"
		elif page=="kit_world":title.text="Portable kit"
	var economy: Dictionary=profile.get_meta("economy_display",{}) if profile.authority_submit.is_valid() else preload("res://scripts/economy/temporary_playtest/policy.gd").display_snapshot(true)
	if page=="kit_world":button(bar,"Close",close)
	elif page not in ["shop","design"]:
		label(bar,"$%d"%profile.data.dollars)
		button(bar,"Close",close)
	status=label(column,"" if page=="shop" else "Creative access · ordinary inventory unchanged" if creative else "")
	if page in ["inventory","kit_world"]:status.hide()
	var scroll := ScrollContainer.new();page_scroll=scroll;scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;column.add_child(scroll)
	if page=="shop":scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	body=VBoxContainer.new();body.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(body)
	if page=="shop":body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	if page=="kit_world":
		scroll.remove_child(body);column.remove_child(scroll);scroll.queue_free();page_scroll=null
		column.add_child(body)
	if page in ["board","design","ics","physical_pcb"]:
		scroll.remove_child(body);column.remove_child(scroll);scroll.queue_free();page_scroll=null
		body.size_flags_vertical=Control.SIZE_EXPAND_FILL;column.add_child(body)
		title.text={"ics":"IC / PCB Builder","design":"Custom Circuit Maker","physical_pcb":"Custom PCB"}.get(page,"Breadboard")
		status.hide()
	if page in ["kits","counter"]:
		scroll.remove_child(body);column.remove_child(scroll);scroll.queue_free();page_scroll=null
		body.size_flags_vertical=Control.SIZE_EXPAND_FILL;column.add_child(body)
	if not profile.data.get("pending_trade",{}).is_empty() and page!="trade":
		label(body,"A trade is being saved. Reconnect to the same host if interrupted; your inventory stays reserved until its decision is recovered.");return
	match page:
		"inventory":game.hotbar.manager(body)
		"shop":shop()
		"supplies":study_supplies()
		"kits","counter":
			_counter_sections(page)
			if page=="kits":kits()
			else:_owned_components()
		"board", "design":breadboard(show_projects)
		"physical_pcb":_physical_pcb_details(title)
		"notes":notes()
		"ics":custom_ics()
		"code":
			var ide=preload("res://scripts/firmware_ide.gd").new();body.add_child(ide);ide.build(self)
		"kit_world":game.kit_world.menu(body)
		"trade":game.electronics_trade.menu(body)
	_restore_kit_name_editor(name_editor_state)
	_show_kit_name_notice()
	restore_view.call_deferred(page,panel_generation)

func _physical_pcb_details(title: Label) -> void:
	var board: Dictionary=game.dc_lab.states[bench].get("board",{})
	if not board.get("standalone",false) or board.get("parts",[]).is_empty():return
	var id := str(board.parts[0].type)
	var definitions: Dictionary=board.get("definitions",{})
	var blueprint: Dictionary=definitions.get(id,{})
	if blueprint.is_empty():return
	title.text=str(blueprint.get("name","Custom PCB"))
	label(body,"%d external pins · Right-click a connected lead to unplug it." % blueprint.get("pins",[]).size())
	label(body,"Click or drag inputs to operate them. Scroll over a knob to adjust it.")
	if blueprint.has("layout"):
		var preview_button := KitUI.action("Preview source circuit","",Callable())
		body.add_child(preview_button)
		preview_button.pressed.connect(_toggle_pcb_source.bind(preview_button,blueprint,definitions))
	canvas=preload("res://scripts/electronics/circuit_workspace/workspace_canvas.gd").new()
	canvas.board=board.duplicate(true)
	canvas.lab_leads=game.dc_lab.pcb_leads(bench)
	canvas.lab_lead_disconnected.connect(func(port: String):game.dc_lab._interact_port(bench,port,true))
	canvas.live_manual_inputs=true
	canvas.selected_type="interact"
	canvas.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_child(canvas)
	wire_io_canvas(canvas)

func _toggle_pcb_source(toggle: Button, blueprint: Dictionary, definitions: Dictionary) -> void:
	var preview: Control
	if toggle.has_meta("source_preview"):preview=toggle.get_meta("source_preview")
	if not is_instance_valid(preview):
		preview=preload("res://scripts/electronics/ic_pcb_editor/source_canvas.gd").new()
		var source := Board.empty()
		source.merge(blueprint.layout.duplicate(true),true)
		source.definitions=definitions.duplicate(true)
		preview.board=source
		preview.inventory_catalog=Board.catalog(source)
		preview.markers=_pcb_source_pin_markers(source,blueprint.get("pins",[]))
		preview.size_flags_vertical=Control.SIZE_EXPAND_FILL
		canvas.release_io_capture()
		body.add_child(preview)
		toggle.set_meta("source_preview",preview)
	else:
		preview.visible=not preview.visible
	canvas.visible=not preview.visible
	toggle.text="Back to PCB" if preview.visible else "Preview source circuit"

func _pcb_source_pin_markers(source: Dictionary, pins: Array) -> Dictionary:
	var markers := {}
	for index in pins.size():
		var pin: Dictionary=pins[index]
		var hole := str(pin.get("source_hole",""))
		if not Board.valid_hole(source,hole):
			# Older PCB saves only identify the electrical node.
			hole=""
			for row in Board.hole_letters(source):
				for column in range(1,int(source.rows)+1):
					var candidate := row+str(column)
					if Board.node(candidate,int(source.rows))==pin.get("node",""):
						hole=candidate
						break
				if not hole.is_empty():break
		if hole.is_empty():continue
		var name := "X%d" % (index+1)
		markers[hole]=str(markers[hole])+"/"+name if markers.has(hole) else name
	return markers

func study_supplies() -> void:
	status.text=""
	body.add_child(KitUI.text("Orders go to your hotbar, equipped backpack, or dorm cabinet, in that order.","MutedLabel"))
	var grid := KitGrid.new()
	grid.minimum_card_width=210
	grid.maximum_columns=4
	body.add_child(grid)
	var dorm := preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
	for id in dorm.TOOLS:
		if id not in ["lab_goggles","notebook"] and id not in dorm.CALCULATORS:_study_supply_card(grid,id)
	body.add_child(KitUI.text("CONFIGURABLE EQUIPMENT","Title"))
	var electronics:=preload("res://scripts/ui/store_bundles_equipment/module.gd")
	electronics.populate(body,profile,func(message: String):open("supplies");status.text=message,status,"equipment",Callable(),["usb","portable_laptop","smartphone","notebook","backpack","calculator","power_bank"],_equipment_preview)

func _equipment_preview(kind: String,parent: Node3D,options: Dictionary = {}) -> Node3D:
	const Config = preload("res://scripts/campus/items/equipment_configuration.gd")
	const Finish = preload("res://scripts/campus/items/equipment_finish.gd")
	if kind=="usb":
		var usb: Node3D=game.computer_room_adapter._build_usb_visual(parent,Vector3(0,0,-.02))
		Finish.apply_finish(usb,kind,options)
		return usb
	if kind=="smartphone":
		const Handset=preload("res://scripts/campus/phones/phone_handset.gd")
		Handset.build(parent)
		Handset.apply_appearance(parent,Config.phone_appearance({"configuration":options}))
		return parent
	if kind=="notebook":return preload("res://scripts/campus/items/notebook_model.gd").build(parent,options)
	if kind=="backpack":
		var model: String=Config.value(kind,options,"hardware","size","backpack_small")
		return preload("res://scripts/campus/items/backpack_model.gd").build(parent,model,options)
	if kind=="power_bank":return preload("res://scripts/campus/items/power_bank_model.gd").build(parent,options,60)
	if kind=="calculator":
		var dimensions: Vector3=Config.value(kind,options,"hardware","size",Vector3(.135,.026,.215))
		var calculator: String=Config.value(kind,options,"hardware","model","calculator_basic")
		game.school_world._build_calculator_prop(parent,dimensions,calculator,options)
		return parent
	if kind=="kit":
		var size: String=Config.value(kind,options,"hardware","size","compact")
		var kit: Node3D=game.kit_world._create_kit_view(0,{"id":"preview","name":"Electronics kit","tier":size,"configuration":options},parent)
		kit.position.y=-.26
		var lid: Node3D=kit.get_node("Lid")
		lid.position=kit.get_meta("lid_open")
		lid.rotation.x=-1.3
		preload("res://scripts/campus/items/mesh_decoration.gd").apply(kit,options.get("decoration",[]))
		return kit
	var model:=Node3D.new()
	model.position=Vector3(0,-.15,.05)
	parent.add_child(model)
	game.ac_laptops._build_laptop(model,-1)
	Finish.apply_finish(model,kind,options)
	return model

func decorate_owned(item: Dictionary) -> void:
	const Ownership=preload("res://scripts/campus/items/equipment_ownership.gd")
	var kind:=str(item.get("kind",""))
	var key:=Ownership.key(item)
	var slot:=Ownership.slot(profile.data,kind,key)
	if slot.is_empty():return
	var dialog:=preload("res://scripts/ui/store_bundles_equipment/equipment_configurator.gd").new()
	screen.add_child(dialog)
	var page:=current_page
	var station:=bench
	dialog.build(profile,func(message: String):
		game.hotbar.refresh_portraits()
		open(page,station)
		status.text=message,{"kind":kind,"price":0,"name":game.hotbar.title(item)},_equipment_preview,slot.configuration,key)
	dialog.present()

func _study_supply_card(parent: Control, id: String) -> void:
	const Dorm = preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
	const Tokens = preload("res://scripts/ui/design_system/tokens.gd")
	var descriptions := {
		"notebook":"A physical notebook for class and lab notes.",
		"pencil_case":"Writing and drawing tools for worksheets.",
		"calculator":"Scientific functions, powers, and memory.",
		"calculator_basic":"A large black calculator for basic arithmetic.",
		"calculator_financial":"Compound value and payment calculations.",
		"lab_goggles":"Protective eyewear for your head accessory slot.",
		"flashlight":"Hold it and right click to toggle the beam.",
		"whiteboard":"Hold it and right-click a wall to mount it.",
		"marker":"Left-click to draw and right-click to erase on any whiteboard."
	}
	var bag: Dictionary=Dorm.Backpacks.SIZES.get(id,{})
	var item := {"kind":"backpack" if not bag.is_empty() else "calculator" if id in Dorm.CALCULATORS else id,"type":id}
	var rarity: String = game.hotbar.item_rarity(item)
	var card := PanelContainer.new()
	card.theme_type_variation="CardPanel"
	card.add_theme_stylebox_override("panel",Tokens.card_style(rarity))
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var copy := VBoxContainer.new()
	card.add_child(copy)
	var icon := TextureRect.new()
	icon.custom_minimum_size.y=78
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture=game.hotbar.portraits.texture(item,profile)
	copy.add_child(icon)
	copy.add_child(KitUI.text(str(Dorm.TOOLS.get(id,bag.get("name","Supply"))),"SubtitleLabel"))
	var rarity_label := KitUI.text(rarity,"MutedLabel")
	rarity_label.add_theme_color_override("font_color",Tokens.rarity_color(rarity))
	copy.add_child(rarity_label)
	copy.add_child(KitUI.text("%d inventory slots when equipped." % int(bag.capacity) if not bag.is_empty() else str(descriptions.get(id,"")),"MutedLabel"))
	copy.add_child(KitUI.action("Buy · $%d" % int(Dorm.TOOL_PRICES.get(id,bag.get("price",0))),"cart",func():
		status.show()
		status.text=profile.buy_study_tool(id),true))

func shop() -> void:
	var economy: Dictionary=profile.get_meta("economy_display",{}) if profile.authority_submit.is_valid() else preload("res://scripts/economy/temporary_playtest/policy.gd").display_snapshot(true)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title := label(header, "ELECTRONICS STORE")
	title.add_theme_font_size_override("font_size", 23)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var wallet := label(header, "$%d" % int(profile.data.dollars))
	var section := OptionButton.new();section.add_item("Components");section.add_item("Bundles");section.add_item("Equipment");section.accessibility_name="Store section";header.add_child(section)
	button(header, "Close", close)
	var components := VBoxContainer.new();components.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_child(components)
	shop_adapter.build(self,components,{"economy":economy,"balance":wallet})
	var bundles := ScrollContainer.new();bundles.size_flags_vertical=Control.SIZE_EXPAND_FILL;bundles.hide();body.add_child(bundles)
	var bundle_mount := VBoxContainer.new();bundle_mount.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bundles.add_child(bundle_mount)
	var supplies=preload("res://scripts/ui/store_bundles_equipment/module.gd")
	supplies.populate(bundle_mount,profile,func(message: String):open("shop",bench);status.text=message,status,"bundles",show_bundle_receipt)
	var equipment := ScrollContainer.new()
	equipment.size_flags_vertical=Control.SIZE_EXPAND_FILL
	equipment.hide()
	body.add_child(equipment)
	var equipment_mount := VBoxContainer.new()
	equipment_mount.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	equipment.add_child(equipment_mount)
	supplies.populate(equipment_mount,profile,func(message: String):open("shop",bench);status.text=message,status,"equipment",Callable(),["lab_goggles","kit"],_equipment_preview)
	section.item_selected.connect(func(index: int):
		shop_section=index
		components.visible=index==0
		bundles.visible=index==1
		equipment.visible=index==2)
	section.select(shop_section)
	section.item_selected.emit(shop_section)

func _counter_sections(page: String) -> void:
	var section := OptionButton.new()
	section.add_item("My Components")
	section.add_item("Kit Builder")
	section.select(1 if page=="kits" else 0)
	body.add_child(section)
	section.item_selected.connect(func(index: int):open("kits" if index==1 else "counter"))

func _owned_components() -> void:
	var owned := preload("res://scripts/electronics/component_shop_ui/inventory_view.gd").new()
	var economy: Dictionary=profile.get_meta("economy_display",{}) if profile.authority_submit.is_valid() else preload("res://scripts/economy/temporary_playtest/policy.gd").display_snapshot(true)
	owned.earnings_suppressed=bool(economy.get("earnings_suppressed",false))
	body.add_child(owned)
	owned.build(profile)
	owned.take_pcb_requested.connect(_checkout_counter_pcb)
	owned.sale_requested.connect(func(id: String):
		var previous: Callable = profile.craft_reservations
		profile.craft_reservations = game.electronics_trade.authority.local_craft_reservations
		status.text = profile.sell_component(id)
		profile.craft_reservations = previous
		owned.refresh())
	for index in game.dc_lab.states.size():
		var state: Dictionary = game.dc_lab.states[index]
		var checked_out: Dictionary = state.get("board",{})
		if state.get("board_owner", 0) == multiplayer.get_unique_id() and checked_out.get("standalone",false) and checked_out.get("authority_kit_id", "existing_kit") == "" and (state.get("board_held", false) or state.get("board_stowed", false)):
			var type := str(checked_out.parts[0].type)
			var name := str(checked_out.definitions.get(type,{}).get("name","PCB"))
			button(body, "Return " + name, func():
				game.dc_lab.request(index, {"op":"counter_return"})
				close())

func _checkout_counter_pcb(id: String) -> void:
	if {} not in game.hotbar.slots:
		status.text = "Free a hotbar slot first"
		status.show()
		return
	if not game.hotbar.stow(): return
	game.dc_lab.request(0, {"op":"counter_checkout","id":id})
	close()

func in_own_dorm() -> bool:
	var dorm = game.dorm_interactions
	if not is_instance_valid(dorm): return false
	return dorm.is_in_own_room(multiplayer.get_unique_id(), game.player.global_position)

func at_kit_builder() -> bool:
	return game.front.in_game and is_instance_valid(game.shop_room) and game.shop_room.near_kit_builder(game.player.global_position)

func kits() -> void:
	status.text = ""
	if kit_editor_open:
		_kit_contents()
	else:
		_kit_library()

func _kit_library() -> void:
	var grid := _kit_grid(body,220)
	var dorm: Dictionary=profile.data.get("dorm",{})
	for id in Profile.Dorm.Backpacks.carried_kits(dorm):
		var kit_id := str(id)
		if not profile.data.kits.has(kit_id):continue
		var card := PanelContainer.new()
		card.theme_type_variation = "CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		var contents := VBoxContainer.new()
		card.add_child(contents)
		var picture := TextureRect.new()
		picture.texture = game.hotbar.portraits.texture({"kind":"kit","id":kit_id},profile)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size.y = 50
		contents.add_child(picture)
		contents.add_child(KitUI.text(_kit_name_text(kit_id),"SubtitleLabel"))
		contents.add_child(KitUI.text(_kit_capacity_text(kit_id),"MutedLabel"))
		var actions := HBoxContainer.new()
		contents.add_child(actions)
		actions.add_child(KitUI.action("Edit","edit",_open_kit.bind(kit_id,false),true))
		actions.add_child(KitUI.action("Rename","edit",_open_kit.bind(kit_id,true)))
		if profile.data.kits[kit_id].has("configuration"):
			actions.add_child(KitUI.action("Decorate","",decorate_owned.bind({"kind":"kit","id":kit_id})))

	if grid.get_child_count()==0:label(body,"Bring a kit from your dorm cabinet in the hotbar or your equipped backpack.")

func _open_kit(id: String, rename: bool) -> void:
	_flush_kit_names()
	var previous: String = profile.data.equipped
	profile.data.equipped = id
	if previous!=id and profile.save()!=OK:
		profile.data.equipped=previous
		status.text="Kit selection could not be saved."
		return
	kit_search=""
	kit_part_groups={"included":"","available":""}
	kit_editor_open=true
	open("kits",bench)
	if rename and is_instance_valid(kit_name_field):
		kit_name_field.grab_focus()
		kit_name_field.select_all()

func _kit_contents() -> void:
	var kit_id := str(profile.data.equipped)
	var kit: Dictionary = profile.data.kits[kit_id]
	var controls := HFlowContainer.new()
	body.add_child(controls)
	controls.add_child(KitUI.action("All kits","back",func():
		_flush_kit_names()
		kit_editor_open=false
		open("kits",bench)))
	var generation := panel_generation
	var character := str(game.characters.selected)
	var name_field := LineEdit.new()
	name_field.text=_kit_name_text(kit_id)
	name_field.max_length=32
	name_field.custom_minimum_size.x=210
	name_field.accessibility_name="Kit name"
	controls.add_child(name_field)
	kit_name_field=name_field;kit_name_id=kit_id;kit_name_character=character
	name_field.text_changed.connect(func(v):_queue_kit_name(generation,character,kit_id,v))
	controls.add_child(KitUI.action("Duplicate","plus",func():
		_flush_kit_names()
		var message: String=profile.duplicate_kit()
		open("kits",bench)
		status.text=message))
	var remove := KitUI.action("Delete kit","trash",func():
		for station in game.dc_lab.benches:
			if station.board_owner==multiplayer.get_unique_id() and station.board.get("authority_kit_id","")==kit_id:
				status.text="Put this kit's breadboard back before deleting it."
				return
		var message: String=profile.delete_kit()
		kit_editor_open=false
		open("kits",bench)
		status.text=message)
	remove.disabled=profile.data.kits.size()<=1
	controls.add_child(remove)
	var clear_board := KitUI.action("Remove all components from breadboard","minus",_remove_kit_board_components.bind(kit_id))
	clear_board.disabled=kit.board.parts.is_empty()
	controls.add_child(clear_board)
	body.add_child(KitUI.text(_kit_capacity_text(kit_id),"MutedLabel"))
	var search := LineEdit.new()
	search.placeholder_text="Search component type, name, or value"
	search.accessibility_name="Search kit components"
	search.clear_button_enabled=true
	search.text=kit_search
	body.add_child(search)
	var split := HBoxContainer.new()
	split.size_flags_vertical=Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation",12)
	body.add_child(split)
	var left := _kit_column(split,"In this kit","Select a component to remove one. Groups open a list of variants.")
	var right := _kit_column(split,"Available components","Select a component to add one. Groups open a list of variants.")
	_kit_part_browser(left,"included",kit.items,search)
	_kit_part_browser(right,"available",kit.items,search)

func _remove_kit_board_components(kit_id: String) -> void:
	if not game.session.online:
		for station in game.dc_lab.benches:
			if station.board_owner==multiplayer.get_unique_id() and station.board.get("authority_kit_id","")==kit_id:
				status.text="Put the breadboard back in its kit first."
				return
	_flush_kit_names()
	if profile.authority_submit.is_valid():
		status.text="Request sent to laboratory host"
		profile.remove_kit_board_components(kit_id)
		return
	var message: String = profile.remove_kit_board_components(kit_id)
	open("kits",bench)
	status.text=message

func _kit_part_browser(column: VBoxContainer, side: String, items: Dictionary, search: LineEdit) -> void:
	var back := KitUI.action("All component types","back",Callable())
	column.add_child(back)
	var empty := KitUI.text("","MutedLabel")
	column.add_child(empty)
	var grid := _kit_grid(column,132)
	var catalog: Dictionary=profile.catalog()
	var types: Array=profile.data.inventory.keys()
	for type in items:
		if not types.has(type):types.append(type)
	var refresh := func():
		_render_kit_parts(grid,back,empty,side,items,catalog,types)
	back.pressed.connect(func():
		kit_part_groups[side]=""
		refresh.call())
	search.text_changed.connect(func(value: String):
		kit_search=value
		kit_part_groups[side]=""
		refresh.call())
	refresh.call()

func _kit_search_key(value: String) -> String:
	return value.to_lower().replace("µ","u").replace("μ","u").replace("ω","ohm").replace(" ","")

func _render_kit_parts(grid: GridContainer, back: Button, empty: Label, side: String, items: Dictionary, catalog: Dictionary, types: Array) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var included := side=="included"
	var used: Dictionary = Profile.Dorm.stock_used(profile.data) if not included else {}
	var active_group := str(kit_part_groups[side])
	var groups := {}
	var query := _kit_search_key(kit_search.strip_edges())
	for type in types:
		var amount := int(items.get(type,0))
		var count := amount if included else int(profile.data.inventory.get(type,0))-int(used.get(type,0))
		if count<=0:continue
		var entry: Dictionary=catalog.get(type,{"name":str(type),"space":0})
		var kind := str(entry.get("worker_model",entry.get("kind","")))
		var group := str(KIT_COMPONENT_TYPES.get(kind,kind.capitalize() if not kind.is_empty() else "Other components"))
		if str(type).begins_with("ic:"):
			group = "Custom PCBs" if entry.get("category") == "PCB" else "Custom ICs"
		var raw: Variant=entry.get("value")
		var value := KitValues.format_value(float(raw),str(entry.get("unit",""))) if raw is float or raw is int else ""
		if not query.is_empty() and query not in _kit_search_key(group+" "+str(entry.name)+" "+value):continue
		if not groups.has(group):groups[group]=[]
		groups[group].append({"entry":entry,"type":str(type),"count":count,"amount":amount})
	back.visible=not active_group.is_empty()
	back.text="All types  /  "+active_group
	if active_group.is_empty():
		var names: Array=groups.keys()
		names.sort()
		for group in names:
			var variants: Array=groups[group]
			if variants.size()==1:
				_kit_variant_tile(grid,variants[0],included)
				continue
			var artwork: Dictionary=variants[0].entry.duplicate()
			artwork.name=group
			var detail := "%d variants" % variants.size()
			var tile := _kit_part(grid,artwork,detail,"folder",func():
				kit_part_groups[side]=group
				_render_kit_parts(grid,back,empty,side,items,catalog,types))
			tile.tooltip_text="Browse "+str(group)
	else:
		for variant in groups.get(active_group,[]):
			_kit_variant_tile(grid,variant,included)
	empty.visible=grid.get_child_count()==0
	if not query.is_empty():empty.text="No matching components."
	elif not active_group.is_empty():empty.text="No components of this type."
	else:empty.text="This kit is empty." if included else "No components available to add."

func _kit_variant_tile(grid: GridContainer, variant: Dictionary, included: bool) -> void:
	var entry: Dictionary=variant.entry
	var detail := "%d in kit" % variant.count if included else "%d available · %d space" % [variant.count,int(entry.space)]
	_kit_part(grid,entry,detail,"minus" if included else "plus",_change_kit_part.bind(variant.type,int(variant.amount)+(-1 if included else 1)))

func _kit_column(parent: Control, title: String, detail: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation="CardPanel"
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.add_child(KitUI.text(title,"SubtitleLabel"))
	column.add_child(KitUI.text(detail,"MutedLabel"))
	return column

func _kit_grid(parent: Control, card_width: int) -> GridContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var grid := KitGrid.new()
	grid.minimum_card_width=card_width
	grid.maximum_columns=5
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	scroll.add_child(grid)
	return grid

func _kit_part(grid: GridContainer, entry: Dictionary, amount: String, action: String, change: Callable) -> Button:
	var tile := KitUI.action(str(entry.name)+"\n"+amount,action,change)
	tile.icon = KitArt.preview(entry)
	tile.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tile.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
	tile.custom_minimum_size=Vector2(124,82)
	tile.add_theme_constant_override("icon_max_width",52)
	tile.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tile.tooltip_text=("%s one" % ("Add" if action=="plus" else "Remove"))+" · "+str(entry.name)
	grid.add_child(tile)
	return tile

func _change_kit_part(type: String, amount: int) -> void:
	_flush_kit_names()
	var kit_id:=str(profile.data.equipped)
	for station in game.dc_lab.benches:
		if station.board_owner==multiplayer.get_unique_id() and station.board.get("authority_kit_id","")==kit_id:
			status.text="Put this kit's breadboard back before changing its components."
			return
	var message: String=profile.set_quantity(type,amount)
	open("kits",bench)
	status.text=message

func _kit_capacity_text(id: String) -> String:
	var slots: Dictionary=profile.kit_compartments(id)
	if int(slots.get("tray",0))>0:
		return "Main %d/%d  ·  Passive tray %d/%d  %s" % [slots.main_used,slots.main,slots.tray_used,slots.tray,profile.kit_error(id)]
	return "Capacity  %d/%d  %s" % [profile.kit_used(id),profile.kit_capacity(id),profile.kit_error(id)]
func _queue_kit_name(generation: int,character: String,id: String,value: String) -> void:
	if not active or generation!=panel_generation or character!=str(game.characters.selected) or not profile.data.kits.has(id):return
	kit_name_version+=1
	if not kit_name_drafts.has(character):kit_name_drafts[character]={}
	kit_name_drafts[character][id]={"value":value.left(32),"version":kit_name_version,"submitted":false,"request":"","error":""}
	kit_name_delay=.5
	_show_kit_name_notice()
func _kit_name_text(id: String) -> String:
	var drafts: Dictionary=kit_name_drafts.get(str(game.characters.selected),{})
	return str(drafts.get(id,{}).get("value",profile.data.kits[id].name))
func _tick_kit_names(delta: float) -> void:
	if kit_name_delay<0 or kit_name_saving:return
	kit_name_delay-=delta
	if kit_name_delay<=0:_flush_kit_names()
func _flush_kit_names() -> void:
	if kit_name_saving:return
	kit_name_delay=-1.0
	var character := str(game.characters.selected)
	var drafts: Dictionary=kit_name_drafts.get(character,{})
	var sent := {}
	for id in drafts.keys():
		if drafts[id].submitted or not profile.data.kits.has(id):continue
		sent[id]=int(drafts[id].version)
		drafts[id].submitted=true;drafts[id].request="";drafts[id].error=""
		profile.data.kits[id].name=str(drafts[id].value)
	if sent.is_empty():return
	var authority_mode: bool=profile.authority_submit.is_valid()
	kit_name_saving=true
	var error: int=profile.save()
	kit_name_saving=false
	if error!=OK:
		for id in sent:
			if drafts.has(id) and int(drafts[id].version)==int(sent[id]):
				drafts[id].submitted=false;drafts[id].request=""
				drafts[id].error="Kit name could not be saved. Draft retained; edit or navigate to retry."
		_show_kit_name_notice()
	elif not authority_mode:
		for id in sent:
			if drafts.has(id) and int(drafts[id].version)==int(sent[id]):drafts.erase(id)
func kit_names_submitted(request_id: String,snapshot: Dictionary) -> void:
	var character := str(game.characters.selected)
	var drafts: Dictionary=kit_name_drafts.get(character,{})
	var versions := {}
	var kits: Dictionary=snapshot.get("kits",{})
	for id in drafts:
		if not kits.has(id) or str(kits[id].name)!=str(drafts[id].value):continue
		versions[id]=int(drafts[id].version)
		drafts[id].submitted=true;drafts[id].request=request_id
	if not versions.is_empty():kit_name_requests[request_id]={"character":character,"versions":versions}
	_show_kit_name_notice()
func kit_names_submission_failed(snapshot: Dictionary,message: String) -> void:
	var drafts: Dictionary=kit_name_drafts.get(str(game.characters.selected),{})
	var kits: Dictionary=snapshot.get("kits",{})
	for id in drafts:
		if not drafts[id].submitted or str(drafts[id].request)!="" or not kits.has(id) or str(kits[id].name)!=str(drafts[id].value):continue
		drafts[id].submitted=false
		drafts[id].error="Kit name rejected: "+message+". Draft retained; edit or navigate to retry."
	_show_kit_name_notice()
func kit_names_result(request_id: String,ok: bool,authoritative: Dictionary,message: String) -> void:
	var record: Dictionary=kit_name_requests.get(request_id,{})
	kit_name_requests.erase(request_id)
	if record.is_empty():return
	var selected := str(game.characters.selected)
	var character := str(record.character)
	var drafts: Dictionary=kit_name_drafts.get(character,{})
	var kits: Dictionary=authoritative.get("kits",{})
	for id in record.versions:
		if not drafts.has(id) or int(drafts[id].version)!=int(record.versions[id]) or str(drafts[id].request)!=request_id:continue
		if ok and kits.has(id) and str(kits[id].name)==str(drafts[id].value):
			drafts.erase(id)
		else:
			drafts[id].submitted=false;drafts[id].request=""
			drafts[id].error=("Host did not confirm kit name" if ok else "Kit name rejected: "+message)+". Draft retained; edit or navigate to retry."
	if character==selected:_show_kit_name_notice()
func _reset_kit_name_requests() -> void:
	kit_name_requests.clear();kit_name_delay=-1.0
	for character in kit_name_drafts:
		var drafts: Dictionary=kit_name_drafts[character]
		for id in drafts:
			if not drafts[id].submitted:continue
			drafts[id].submitted=false;drafts[id].request=""
			drafts[id].error="Inventory session changed. Draft retained; edit or navigate to retry."
func _show_kit_name_notice() -> void:
	if not is_instance_valid(status):return
	var drafts: Dictionary=kit_name_drafts.get(str(game.characters.selected),{})
	for id in drafts:
		if str(drafts[id].error)!="":status.text=str(drafts[id].error);return
	for id in drafts:
		if drafts[id].submitted:status.text="Kit name submitted; waiting for host.";return
	if not drafts.is_empty():status.text="Kit name draft; waiting to save."
func _kit_name_editor_state(page: String) -> Dictionary:
	if not active or current_page!="kits" or page!="kits" or not is_instance_valid(kit_name_field):return {}
	if kit_name_character!=str(game.characters.selected) or kit_name_id!=str(profile.data.equipped) or not kit_name_field.has_focus():return {}
	return {"character":kit_name_character,"id":kit_name_id,"caret":kit_name_field.caret_column,"start":kit_name_field.get_selection_from_column() if kit_name_field.has_selection() else kit_name_field.caret_column,"end":kit_name_field.get_selection_to_column() if kit_name_field.has_selection() else kit_name_field.caret_column,"selected":kit_name_field.has_selection()}
func _restore_kit_name_editor(state: Dictionary) -> void:
	if state.is_empty() or not active or current_page!="kits" or not is_instance_valid(kit_name_field):return
	if str(state.character)!=str(game.characters.selected) or str(state.id)!=kit_name_id:return
	kit_name_field.grab_focus()
	kit_name_field.caret_column=int(state.caret)
	if state.selected:kit_name_field.select(int(state.start),int(state.end))
	else:kit_name_field.deselect()
func _flush_kit_name_navigation(page: String,index: int) -> void:
	if not active:return
	if page==current_page and index==bench and (current_page!="kits" or kit_name_id==str(profile.data.equipped)):return
	active=false
	_flush_kit_names()
	active=true
func breadboard(show_projects := true) -> void:
	var adapter=preload("res://scripts/electronics/circuit_workspace/host_adapter.gd").new()
	workspace=adapter.mount(self)
	workspace.set_meta("host_adapter",adapter)
	if designing:
		if show_projects:adapter.projects.open_projects()
		else:adapter.projects.editor_opened=true

func deploy() -> void:
	if not game.front.in_game:status.text="Start a laboratory and walk to a DC bench to deploy.";return
	if bench<0:
		bench=clampi(roundi(game.player.position.x/6)+1,0,2)
	var origin: Vector3=game.dc_lab.states[bench].get("board_position",Vector3.ZERO)
	if origin==Vector3.ZERO:origin=Vector3((bench-1)*6,0,8)+game.dc_lab.campus_offset
	if game.player.position.distance_to(origin)>4 and not game.dc_lab.states[bench].get("board_held",false):status.text="Walk to the board or DC bench first.";return
	var kit: Dictionary=profile.data.kits[profile.data.equipped]
	if Board.Debug.contains(kit.board):status.text="Remove simulation instruments before deploying.";return
	var error: String=profile.kit_error(profile.data.equipped)
	if error!="" and not creative:status.text=error;return
	var design_error: String=Board.validate(kit.board,kit.items,creative)
	if design_error!="":status.text=design_error;return
	var design: Dictionary=kit.board.duplicate(true)
	design.authority_kit_id=profile.data.equipped
	game.electronics_trade.authority.request_world(bench,{"op":"board","design":design})
	status.text="Deployment requested · B1–B4 connect this board to the instruments"
func notes() -> void:
	label(body,"Your notebook is the same paper you carry in the laboratory. Writing, drawings and the last page are saved with your character.")
	var notebook_keys: Array=profile.data.get("dorm",{}).get("carry_items",[]).filter(func(key):return Dorm.is_notebook(key))
	if notebook_keys.size()>1:
		for key in notebook_keys:button(body,"Open "+Dorm.supply_title(key),open_notebook.bind(key))
	else:button(body,"Open my notebook",open_notebook)
	if profile.data.notebook!="":
		label(body,"Earlier typed notes · preserved from the previous notebook")
		var text := TextEdit.new();text.text=profile.data.notebook;text.custom_minimum_size=Vector2(500,250);body.add_child(text)
		text.text_changed.connect(func():profile.data.notebook=text.text.left(100000);profile.save())
func _notebook_current(generation: int,character: String,peer: int) -> bool:
	return active and current_page=="notes" and generation==panel_generation and character==str(game.characters.selected) and game.front.in_game and peer==multiplayer.get_unique_id()
func open_notebook(selected_copy := "") -> void:
	if notebook_pending or not active or current_page!="notes":return
	if not game.front.in_game:status.text="Start a laboratory to open your notebook.";return
	var peer := multiplayer.get_unique_id()
	var generation := panel_generation
	var character := str(game.characters.selected)
	if selected_copy.is_empty():
		var held: Dictionary=game.school.papers.get(game.school.held(peer),{})
		if held.get("notebook",false):selected_copy=Dorm.paper_supply(held)
		else:
			for key in profile.data.get("dorm",{}).get("carry_items",[]):
				if Dorm.is_notebook(key):
					selected_copy=key
					break
	if selected_copy.is_empty():selected_copy="notebook"
	notebook_pending=true
	for paper in game.school.papers.values():
		if paper.owner==peer and paper.get("notebook",false) and Dorm.paper_supply(paper)==selected_copy:
			close()
			game.paper_ui.open_sheet(int(paper.id))
			return
	game.school.request({"op":selected_copy})
	for attempt in 20:
		await get_tree().create_timer(.1).timeout
		if not _notebook_current(generation,character,peer):
			if generation==panel_generation:notebook_pending=false
			return
		for paper in game.school.papers.values():
			if paper.owner==peer and paper.get("notebook",false) and Dorm.paper_supply(paper)==selected_copy:
				close()
				game.paper_ui.open_sheet(int(paper.id))
				return
	notebook_pending=false
	status.text="Carry the notebook and leave your hands free to open it."

func remember_view() -> void:
	if not active:return
	if is_instance_valid(page_scroll):view_cache[current_page]=Vector2(page_scroll.scroll_horizontal,page_scroll.scroll_vertical)
	if current_page in ["board","design"] and is_instance_valid(canvas):board_view[profile.data.equipped]={"zoom":canvas.zoom,"pan":canvas.pan,"manual":canvas.manual_view}
	var cfg := ConfigFile.new();cfg.set_value("view","scroll",view_cache);cfg.set_value("view","boards",board_view);cfg.set_value("view","shop_search",shop_search)
	if cfg.save(view_path()+".tmp")==OK:DirAccess.rename_absolute(view_path()+".tmp",view_path())
func restore_view(page: String,generation: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not active or generation!=panel_generation or page!=current_page or not is_instance_valid(page_scroll):return
	var offset: Vector2=view_cache.get(page,Vector2.ZERO)
	page_scroll.scroll_horizontal=int(offset.x);page_scroll.scroll_vertical=int(offset.y)

func save_notebook() -> void:
	const Store = preload("res://scripts/notebook_store.gd")
	for paper in game.school.papers.values():
		if paper.owner!=multiplayer.get_unique_id() or not paper.get("notebook",false):continue
		var key := Dorm.paper_supply(paper)
		var version := Vector2i(int(paper.id),int(paper.revision))
		if notebook_saved.get(key)==version:continue
		var uid := str(paper.get("document_uid",(game.characters.selected+":legacy notebook").sha256_text().left(32)))
		var data := {"document_uid":uid,"page":paper.page,"pages":paper.project.guide_pages.size(),"strokes":paper.strokes,"annotations":paper.get("annotations",{}),"page_rulings":paper.get("page_rulings",{})}
		if Store.write(game.characters.selected,data,Dorm.notebook_uid(key)):
			notebook_saved[key]=version
			notebook_failed_save.erase(key)
		elif notebook_failed_save.get(key)!=version:
			notebook_failed_save[key]=version
			game.ui.log_message("Notebook changes could not be saved. The previous copy is still on disk.")

func custom_ics() -> void:
	var draft: Dictionary=profile.data.kits[profile.data.equipped].get("package_draft",{}).duplicate(true)
	var kind: String=str(draft.get("package","IC"))
	preload("res://scripts/electronics/circuit_workspace/package_mount.gd").mount(self,body,kind,draft)

func view_path() -> String:return "user://electronics_view_"+game.characters.selected.sha256_text().left(24)+".cfg"
func load_view() -> void:
	view_cache={};board_view={};shop_search=""
	var cfg := ConfigFile.new()
	if cfg.load(view_path())!=OK:return
	var saved_search=cfg.get_value("view","shop_search","")
	if saved_search is String:shop_search=saved_search.left(100)
	var scroll=cfg.get_value("view","scroll",{});var boards=cfg.get_value("view","boards",{})
	if scroll is Dictionary:
		for key in scroll:
			if scroll[key] is Vector2 and scroll[key].is_finite():view_cache[key]=scroll[key]
	if boards is Dictionary:
		for key in boards:
			var item=boards[key]
			if item is Dictionary and item.get("pan") is Vector2 and item.pan.is_finite() and is_finite(float(item.get("zoom",1))):board_view[key]={"pan":item.pan,"zoom":clampf(float(item.get("zoom",1)),.6,2)}

func _process(_delta: float) -> void:
	_tick_kit_names(_delta)
	refresh_retired_io()
	if active and is_instance_valid(canvas) and is_instance_valid(analyzer_details):
		analyzer_details.text=canvas.inspection_text();analyzer_details.visible=canvas.analyzer_enabled and analyzer_details.text!=""
	if active and designing and is_instance_valid(canvas):
		if not canvas.is_visible_in_tree():return
		if is_instance_valid(workspace) and workspace.maker and not workspace.simulating:
			if not preview_signature.is_empty():_release_design_preview()
			return
		var structural: Dictionary=canvas.board.duplicate(true)
		# Interactive controls are not topology edits. Retain stored capacitor,
		# inductor, battery and firmware state while a switch or knob changes.
		structural.erase("io_controls");structural.erase("controls")
		for part in structural.get("parts",[]):
			if part is Dictionary:
				for field in ["pressed","setting","source_voltage","source_frequency","source_wave","debug"]:
					part.erase(field)
		var signature := str(structural)
		if signature!=preview_signature:
			design_preview.release_native()
			preview_signature=signature;canvas.capture.samples.clear();design_preview=preload("res://scripts/dc_station.gd").new();design_preview.apply({"op":"board","design":canvas.board.duplicate(true)})
		else:
			var inputs_changed: bool=design_preview.board.get("controls",{})!=canvas.board.get("controls",{}) or design_preview.board.get("io_controls",{})!=canvas.board.get("io_controls",{})
			if inputs_changed:
				design_preview.board.controls=canvas.board.get("controls",{}).duplicate(true)
				design_preview.board.io_controls=canvas.board.get("io_controls",{}).duplicate(true)
			for index in canvas.board.get("parts",[]).size():
				var from_part: Dictionary=canvas.board.parts[index]
				var to_part: Dictionary=design_preview.board.parts[index]
				for field in ["pressed","setting","source_voltage","source_frequency","source_wave"]:
					if from_part.get(field)!=to_part.get(field):
						inputs_changed=true
						if from_part.has(field):to_part[field]=from_part[field]
						else:to_part.erase(field)
				# Debug generator ratings and meter modes alter live stamps, not
				# the physical board or its transient history.
				if from_part.get("debug",{})!=to_part.get("debug",{}):
					inputs_changed=true
					if from_part.has("debug"):to_part.debug=from_part.debug.duplicate(true)
					else:to_part.erase("debug")
			if inputs_changed:design_preview.revision+=1
		# Preserve the backlog instead of losing electrical time on a slow frame.
		# Bound integration work per rendered frame to keep the editor responsive.
		preview_clock+=maxf(0.0,_delta)
		var preview_steps:=0
		while preview_clock+1e-10>=.0005 and preview_steps<200:
			design_preview.step(.0005)
			preview_clock=maxf(0.0,preview_clock-.0005)
			preview_steps+=1
			if canvas.analyzer_enabled:canvas.accept_measurements(design_preview.result)
		if not canvas.analyzer_enabled:canvas.accept_measurements(design_preview.result)
		canvas.currents=design_preview.result.get("i",{});canvas.device_states=design_preview.firmware_states;canvas.queue_redraw()
		return
	if not active or current_page not in ["board","physical_pcb"] or bench not in range(game.dc_lab.states.size()) or not is_instance_valid(canvas):return
	var state: Dictionary=game.dc_lab.states[bench]
	if state.get("board_owner",0)!=multiplayer.get_unique_id():return
	if current_page=="board" and is_instance_valid(workspace) and workspace.maker:
		workspace.get_meta("host_adapter").refresh_lab_leads()
		canvas.set_meta("io_epoch",int(state.get("board_epoch",0)))
	elif current_page=="physical_pcb":
		canvas.lab_leads=game.dc_lab.pcb_leads(bench)
	for part in canvas.board.parts:
		for live in state.get("board",{}).get("parts",[]):
			if str(part.id)==str(live.id):
				for key in ["pressed","setting"]:
					if live.has(key):part[key]=live[key]
	canvas.board.controls=state.get("board",{}).get("controls",{}).duplicate(true)
	var io_now: Dictionary=state.get("board",{}).get("io_controls",{}).duplicate(true)
	canvas.board.io_controls=io_now
	var kit: Dictionary=profile.data.kits.get(canvas.board.get("authority_kit_id",profile.data.equipped),{}) if current_page=="board" else {}
	if pending_board_edits.is_empty() and not kit.is_empty() and kit.board.get("io_controls",{})!=io_now:
		kit.board.io_controls=io_now.duplicate(true)
		profile.save()
	canvas.device_states=state.get("firmware",{})
	canvas.queue_redraw()
	canvas.accept_measurements(state.get("result",{}))
	var measured: Dictionary=state.get("result",{}).get("i",{})
	if measured!=canvas.currents:canvas.currents=measured;canvas.queue_redraw()

func prepare_standalone(id: String) -> void:
	if not creative and int(profile.data.inventory.get(id,0))<1:status.text="Buy or craft this PCB first.";return
	var design: Dictionary=Board.standalone(id,profile.data.blueprints)
	if design.is_empty():status.text="Invalid PCB definition";return
	var key := "standalone_"+id.trim_prefix("ic:")
	if not profile.data.kits.has(key):profile.data.kits[key]={"name":profile.data.blueprints[id].name,"items":{id:1},"board":design}
	profile.data.equipped=key
	if profile.save()!=OK:status.text="Could not save the PCB loadout";return
	open("board",bench)
func pcb_inspector() -> void:
	label(body,"STANDALONE PCB · Each X pin uses the name you assigned in the builder.")
	var tools := HFlowContainer.new();body.add_child(tools)
	button(tools,"Deploy at DC bench",deploy)
	button(tools,"Carry",func():
		if bench>=0:game.dc_lab.request(bench,{"op":"carry_board"});close()
	)
	button(tools,"Code",func():open("code",bench))
	button(tools,"Recall / disconnect",func():
		if bench>=0:game.dc_lab.request(bench,{"op":"recall"})
	)
	canvas=preload("res://scripts/breadboard_canvas.gd").new();canvas.board=profile.data.kits[profile.data.equipped].board.duplicate(true);canvas.read_only=true;body.add_child(canvas)
	wire_io_canvas(canvas)
	button(tools,"Interact with I/O",func():canvas.selected_type="interact")
	var analyzer := CheckButton.new();analyzer.text="Circuit Analyzer";analyzer.disabled=not (creative or profile.data.get("analyzer",false));tools.add_child(analyzer)
	analyzer.toggled.connect(func(on):canvas.analyzer_enabled=on;canvas.queue_redraw())
	analyzer_tools(tools,analyzer)
	label(body,"Use its named pins to connect leads. Operate switches and knobs directly on the PCB in the room. Disconnect leads before carrying or stowing it.")

func edit_package(id: String) -> void:
	if profile.data.blueprints.get(id,{}).has("pcb_design"):
		open_pcb_routing(id);return
	var bp: Dictionary=profile.data.blueprints.get(id,{})
	if not bp.has("layout"):status.text="This older definition has no saved physical layout.";return
	var design: Dictionary=Board.empty()
	design.rows=int(bp.layout.rows);design.parts=bp.layout.parts.duplicate(true);design.wires=bp.layout.wires.duplicate(true)
	design.expanded=bool(bp.layout.get("expanded",false))
	design.definitions=profile.data.blueprints.duplicate(true);design.programs={}
	design.io_controls={}
	for key in bp.get("io_controls",{}):design.io_controls["board/"+str(key)]=bp.io_controls[key].duplicate(true)
	for key in bp.get("programs",{}):design.programs["board/"+str(key)]=bp.programs[key].duplicate(true)
	for i in mini(4,bp.pins.size()):
		for row in range(1,int(design.rows)+1):
			for letter in Board.hole_letters(design):
				var hole := letter+str(row)
				if Board.node(hole,int(design.rows))==str(bp.pins[i].node):design.ports[i]=hole
	var key := "edit_"+str(Time.get_ticks_usec());var items := {}
	for part in design.parts:items[part.type]=int(items.get(part.type,0))+1
	profile.data.kits[key]={"name":str(bp.name)+" · edit","items":items,"board":design,"package_draft":bp.duplicate(true)}
	profile.data.equipped=key
	if profile.save()!=OK:status.text="Could not save the editable copy";return
	open("design",bench)
	status.text="Editing a copy. Save a new package in IC / PCB builder; existing owned copies stay unchanged."

func analyzer_tools(parent: Node,toggle: CheckButton) -> void:
	var tools := HFlowContainer.new();body.add_child(tools)
	for pair in [["+ probe","probe+"],["− probe","probe-"]]:
		var control := button(tools,pair[0],func():canvas.selected_type=pair[1])
		control.disabled=toggle.disabled
	var volts := CheckButton.new();volts.text="Node colors";volts.button_pressed=true;tools.add_child(volts)
	volts.toggled.connect(func(on):canvas.voltage_overlay=on;canvas.queue_redraw())
	var amps := CheckButton.new();amps.text="Current arrows";amps.button_pressed=true;tools.add_child(amps)
	amps.toggled.connect(func(on):canvas.current_overlay=on;canvas.queue_redraw())
	var timing := CheckButton.new();timing.text="Voltage / timing trace";tools.add_child(timing)
	timing.toggled.connect(func(on):canvas.timing_visible=on;canvas.queue_redraw())
	var hold := CheckButton.new();hold.text="Hold capture";tools.add_child(hold)
	hold.toggled.connect(func(on):canvas.capture.held=on)
	button(tools,"Clear capture",func():canvas.capture.samples.clear();canvas.queue_redraw())
	label(tools,"Logic threshold V")
	var threshold := SpinBox.new();threshold.min_value=-1000;threshold.max_value=1000;threshold.step=.1;threshold.value=2.5;tools.add_child(threshold)
	threshold.value_changed.connect(func(value):canvas.capture.threshold=value;canvas.queue_redraw())
	label(body,"Trace uses received solver timestamps only. Fast signals may alias in live network snapshots. HIGH/LOW is a configurable voltage comparison; high impedance requires backend drive-state data.")
	analyzer_details=label(body,"");analyzer_details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func inspect_package(bp: Dictionary) -> void:
	var dialog := AcceptDialog.new();dialog.title=str(bp.get("name","Package"));screen.add_child(dialog)
	var scroll := ScrollContainer.new();scroll.custom_minimum_size=Vector2(700,420);dialog.add_child(scroll)
	var lines: Array=[str(bp.get("description",""))]
	var fp: Dictionary=bp.get("footprint",{})
	lines.append("%s · %d pins · footprint %s × %s grid"%[bp.get("package","IC"),bp.pins.size(),fp.get("width","legacy"),fp.get("height","legacy")])
	lines.append("IC body height: %s mm · PCB thickness: %s mm"%[fp.get("body_height_mm","legacy default"),fp.get("thickness_mm","legacy default")])
	lines.append("Marking: %s · marker: %s"%[bp.get("marking",""),bp.get("orientation_marker","dot")])
	for index in bp.pins.size():
		var pin: Dictionary=bp.pins[index]
		lines.append("X%d · %s [%s] → %s · grid %s · %s / %s"%[index+1,pin.name,pin.get("id","pin_%d"%(index+1)),pin.node,str(pin.get("position","legacy")),pin.get("role","unspecified"),pin.get("connector","male_header")])
	var text := label(scroll,"\n".join(lines));text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	dialog.confirmed.connect(dialog.queue_free);dialog.canceled.connect(dialog.queue_free);dialog.popup_centered()

func wire_io_canvas(target: Control) -> void:
	var target_bench := bench;var target_kit: String=str(target.board.get("authority_kit_id",""));var preview := designing
	target.set_meta("io_bench",target_bench);target.set_meta("io_kit",target_kit)
	var bound_epoch: int=int(game.dc_lab.states[target_bench].get("board_epoch",0)) if target_bench>=0 and target_bench<game.dc_lab.states.size() else -1
	target.set_meta("io_epoch",bound_epoch)
	target.code_requested.connect(func(_id):open("code",target_bench))
	var view_token := str(target.get_instance_id())
	target.set_meta("io_view_token",view_token)
	target.manual_input_requested.connect(func(action: Dictionary):
		if target_bench not in range(game.dc_lab.states.size()):return
		action.board_epoch=int(target.get_meta("io_epoch",bound_epoch))
		game.dc_lab.request(target_bench,action))
	target.io_command_requested.connect(func(id,command):
		if preview:apply_preview_io(target,id,command)
		elif target_bench>=0:game.dc_lab.request(target_bench,{"op":"input","id":id,"command":command,"board_epoch":int(target.get_meta("io_epoch",bound_epoch)),"view_token":view_token})
		else:
			if is_instance_valid(status):status.text="Deploy this circuit at a DC bench, or use the isolated designer to operate its inputs."
			target.acknowledge_io(id,Board.io_inputs(target.board).get(id,{}))
	)
func apply_preview_io(target: Control,id: String,command: Dictionary) -> void:
	if not ResourceLoader.exists("res://scripts/io_devices/controls.gd"):return
	var controls=load("res://scripts/io_devices/controls.gd")
	var kind := ""
	for device in Board.devices(target.board):
		if str(device.id)==id:kind=str(device.part.type);break
	var old: Dictionary=Board.io_inputs(target.board).get(id,controls.defaults(kind))
	var changed: Dictionary=controls.apply(kind,old,command)
	if not changed.ok:
		target.acknowledge_io(id,old)
		if is_instance_valid(status):status.text=str(changed.error)
		return
	var before: Dictionary=profile.data.duplicate(true)
	var saved: Dictionary=target.board.get("io_controls",{}).duplicate(true);saved[id]=changed.state
	profile.data.circuit_draft=target.board.duplicate(true)
	profile.data.circuit_draft.io_controls=saved.duplicate(true)
	if profile.save()!=OK:
		profile.data=before;target.acknowledge_io(id,old)
		if is_instance_valid(status):status.text="Could not save this I/O input state"
		return
	target.board.io_controls=saved
	# This is the one isolated preview authority; changing input never reapplies the board.
	if target==canvas and not design_preview.board.is_empty():design_preview.board.io_controls=saved.duplicate(true)
	target.acknowledge_io(id,changed.state);target.queue_redraw()
func retire_io_canvas() -> void:
	if not is_instance_valid(canvas):canvas=null;return
	canvas.release_io_capture()
	if canvas.has_pending_io():
		var target: Control=canvas
		if target.get_parent()!=null:target.get_parent().remove_child(target)
		add_child(target);target.hide()
		retired_io_canvases.append({"canvas":target,"bench":int(target.get_meta("io_bench",-1)),"kit":str(target.get_meta("io_kit",""))})
	canvas=null
func refresh_retired_io() -> void:
	for entry in retired_io_canvases.duplicate():
		var target: Control=entry.canvas
		if not is_instance_valid(target):retired_io_canvases.erase(entry);continue
		if int(entry.bench)>=0 and int(entry.bench)<game.dc_lab.states.size():
			var state: Dictionary=game.dc_lab.states[int(entry.bench)]
			target.board.io_controls=state.get("board",{}).get("io_controls",{}).duplicate(true);target.device_states=state.get("firmware",{})
			if state.get("board_owner",0)==multiplayer.get_unique_id() and state.get("board",{}).get("authority_kit_id","")==str(entry.kit) and profile.data.kits.has(str(entry.kit)):
				var kit: Dictionary=profile.data.kits[str(entry.kit)]
				if kit.board.get("io_controls",{})!=target.board.io_controls:kit.board.io_controls=target.board.io_controls.duplicate(true);profile.save()
			target.refresh_io_surfaces()
		if not target.has_pending_io():target.queue_free();retired_io_canvases.erase(entry)
## Core calls this on input rejection too; same-revision snapshots alone cannot acknowledge rejection.
func acknowledge_io_input(index: int,id: String,control: Dictionary,epoch: int=-1,view := "") -> void:
	if is_instance_valid(canvas) and int(canvas.get_meta("io_bench",-1))==index and (epoch<0 or int(canvas.get_meta("io_epoch",-1))==epoch) and (view=="" or str(canvas.get_meta("io_view_token",""))==view):canvas.acknowledge_io(id,control)
	for entry in retired_io_canvases:
		if int(entry.bench)==index and is_instance_valid(entry.canvas) and (epoch<0 or int(entry.canvas.get_meta("io_epoch",-1))==epoch) and (view=="" or str(entry.canvas.get_meta("io_view_token",""))==view):entry.canvas.acknowledge_io(id,control)

func open_pcb_routing(id: String) -> void:
	var bp: Dictionary=profile.data.get("blueprints",{}).get(id,{})
	if bp.get("package","")!="PCB":return
	open("pcb_routing",bench)
	var editor=preload("res://scripts/pcb_design/editor.gd").new()
	body.add_child(editor);editor.build(profile,bp)
	editor.saved.connect(func(message: String):status.text=message)

func _release_design_preview() -> void:
	# A stopped or dismissed simulation must not retain its native kernel.
	# A new run reinitializes the preview from the current editable draft.
	if is_instance_valid(design_preview):design_preview.release_native()
	preview_signature=""
	preview_clock=0.0

func _exit_tree() -> void:
	_release_design_preview()
