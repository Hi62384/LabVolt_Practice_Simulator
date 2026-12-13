extends VBoxContainer
const Units=preload("res://scripts/campus/facilities/circuit_studio/precision_units.gd")
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const Subparts=preload("res://scripts/campus/facilities/circuit_studio/precision_subparts.gd")
const View=preload("res://scripts/campus/facilities/circuit_studio/precision_viewport.gd")
const Electrical=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Transforms=preload("res://scripts/campus/facilities/circuit_studio/precision_transform.gd")
var custom_library: Dictionary={}
var workspace:="build"
var workspace_buttons: Dictionary={}
var selected_wire:=""
var simulation: RefCounted
var running:=false
var simulation_speed:=1.0
var simulation_clock:=0.0
var readout: Label
var simulation_bar: HFlowContainer
var construction_bar: HFlowContainer
var build_only_controls: Array[Control]=[]
var save_button: Button
var last_snapshot: Dictionary={}
var catalogue: Dictionary={}
var save_state: Label
var program_dialog: Window
var program_target: Control
var program_part_id:=""
var icon_cache: Dictionary={}
var probe_points: Array=[]
var probe_label: Label
var probe_button: Button
var palette_panel: Control
var hint_label: Label
signal changed(value: Dictionary)
signal save_requested
var blueprint: Dictionary={}
var selection: Array=[]
var raw_selection: Array=[]
var assembly_library: Dictionary={}
var tree_items: Dictionary={}
var tree_signature: Array=[]
var invalid_fields: Dictionary={}
var mass_label: Label
var attachment_label: Label
var undo: Array[Dictionary]=[]
var redo: Array[Dictionary]=[]
var view: View
var tree: Tree
var inspector: VBoxContainer
var inspector_tab:=0
var status: Label
var title_field: LineEdit
var library: Tree
var library_rebuilding:=false
var layout_splits: Array[SplitContainer]=[]
var layout_timer: Timer
const LAYOUT_PATH="user://precision_editor_layout.cfg"
const LAYOUT_VERSION:=3
var active_buttons: Dictionary={}
var tree_sync:=false
var field_sync:=false
var field_edit_key:=""
var field_edit_time:=0
var locked:=false
var open_categories: Dictionary={}
var search_text:=""
var library_filter:="All"
var library_selected:=""
var library_favorites: Dictionary={}
var library_recent: Array[String]=[]
var library_info: Label
var favorite_button: Button
var inspector_panel: VBoxContainer
var assembly_panel: VBoxContainer
var material_summary: VBoxContainer
var material_values: Dictionary={}
var placement_inspector:=false
var placement_bar: VBoxContainer
var placement_metrics: VBoxContainer
var placement_values: Dictionary={}
var tree_menu: PopupMenu
var assembly_search:=""
var numeric_fields: Dictionary={}
var numeric_drag: Dictionary={}
var numeric_message:=""

func _ready() -> void:
	_compact_theme()
	resized.connect(queue_redraw)
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	var top:=HBoxContainer.new()
	add_child(top)
	title_field=LineEdit.new()
	title_field.text=str(blueprint.name)
	title_field.max_length=40
	title_field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(title_field)
	title_field.text_changed.connect(_rename)
	save_state=_label(top,"Draft")
	save_state.theme_type_variation="MutedLabel"
	save_button=_button(top,"Save blueprint",_request_save)
	save_button.theme_type_variation="PrimaryButton"
	var workspaces:=ButtonGroup.new()
	for entry in [["build","▧ Build"],["wire","⌁ Wire"],["rope","Rope"],["fluid","Fluid & Gas"],["simulate","▶ Simulate"]]:
		var button:=_button(top,entry[1],_workspace.bind(entry[0]))
		button.toggle_mode=true;button.button_group=workspaces;button.button_pressed=entry[0]=="build"
		button.tooltip_text={"build":"Place, resize and connect components","wire":"Connect electrical terminals with routed cables","rope":"Connect hooks and route ropes through pulleys","fluid":"Build fluid circuits, pressure actuators and fuel connections","simulate":"Run, interact and measure the invention"}[entry[0]]
		workspace_buttons[entry[0]]=button
	var split:=HSplitContainer.new()
	split.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(split)
	var palette:=VBoxContainer.new()
	palette_panel=palette
	palette.custom_minimum_size.x=205
	palette.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	palette.size_flags_stretch_ratio=.21
	palette.clip_contents=true
	split.add_child(palette)
	_panel_heading(palette,"COMPONENT LIBRARY")
	var search:=LineEdit.new()
	search.placeholder_text="Search library…"
	palette.add_child(search)
	var filters:=HFlowContainer.new()
	filters.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	palette.add_child(filters)
	var filter_group:=ButtonGroup.new()
	for mode in ["All","Materials","Components","Favorites","Recent"]:
		var filter:=_button(filters,{"All":"All","Materials":"Materials","Components":"Parts","Favorites":"★","Recent":"Recent"}[mode],_set_library_filter.bind(str(mode)))
		filter.tooltip_text=mode
		filter.toggle_mode=true;filter.button_group=filter_group;filter.button_pressed=mode==library_filter
	library=Tree.new()
	library.name="ComponentLibraryTree"
	library.hide_root=true
	library.select_mode=Tree.SELECT_ROW
	# Selecting the same component again must also re-enter Place.
	library.allow_reselect=true
	library.set_column_clip_content(0,true)
	library.size_flags_vertical=Control.SIZE_EXPAND_FILL
	library.custom_minimum_size.y=80
	palette.add_child(library)
	library.item_collapsed.connect(func(item):
		if library_rebuilding:return
		var key: Variant=item.get_metadata(0)
		if key is Dictionary:open_categories[str(key.category)]=not item.collapsed)
	# The selected item is authoritative. Re-hit-testing the position carried
	# by item_mouse_selected mixes Tree-local and internal scroll coordinates.
	# A single selection signal also avoids double insertion of saved assemblies.
	library.item_selected.connect(func():_library_choose(library.get_selected()))
	search.text_changed.connect(func(value):search_text=value;_fill_library())
	var info_row:=HBoxContainer.new()
	palette.add_child(info_row)
	library_info=_label(info_row,"Choose a component")
	library_info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	library_info.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	favorite_button=_button(info_row,"☆",_toggle_favorite)
	favorite_button.tooltip_text="Toggle favorite"
	favorite_button.disabled=true

	var right_split:=HSplitContainer.new()
	right_split.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	right_split.size_flags_stretch_ratio=.79
	split.add_child(right_split)
	var central:=VBoxContainer.new()
	central.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	central.custom_minimum_size.x=240
	central.size_flags_stretch_ratio=.56
	central.clip_contents=true
	right_split.add_child(central)
	var toolbar:=HFlowContainer.new()
	construction_bar=toolbar
	toolbar.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	central.add_child(toolbar)
	var tool_panel:=_toolbar_group(toolbar,"Tools")
	var tools:=ButtonGroup.new()
	for tool in ["select","move","scale","rotate","place"]:
		var b:=_tool_button(tool_panel,tool.capitalize(),tool,_tool.bind(tool))
		b.tooltip_text={"select":"Select · V · individual axis handles","place":"Place selected component · P","move":"Move selection · G","scale":"Scale selection · S","rotate":"Rotate selection · R","rope":"Rope · click hook, pulleys, end hook"}[tool]
		b.toggle_mode=true
		b.button_group=tools
		b.button_pressed=tool=="select"
		active_buttons[tool]=b
		build_only_controls.append(b)
	var editing:=_toolbar_group(toolbar,"History")
	_tool_button(editing,"Undo","undo",_history.bind(false)).tooltip_text="Undo · Ctrl+Z"
	_tool_button(editing,"Redo","redo",_history.bind(true)).tooltip_text="Redo · Ctrl+Y"
	var view_panel:=_toolbar_group(toolbar,"View")
	_tool_button(view_panel,"Fit","fit",func():view.fit_view(not selection.is_empty())).tooltip_text="Fit selection or assembly · F"
	var constraints:=_toolbar_group(toolbar,"Placement")
	var magnet:=_tool_button(constraints,"Snap","snap",func():pass)
	magnet.toggle_mode=true
	magnet.button_pressed=true
	magnet.tooltip_text="Snap grid and compatible mechanical connections; independent of obstruction."
	magnet.toggled.connect(func(on):view.snap_enabled=on;view.update_grid();view.refresh_placement_preview();_status())
	var obstruct:=_tool_button(constraints,"Obstruct","obstruct",func():pass)
	build_only_controls.append(obstruct)
	obstruct.toggle_mode=true;obstruct.button_pressed=true
	obstruct.tooltip_text="Stop at obstructions. Disable to deliberately overlap parts; invalid drafts are marked red and cannot be saved or simulated."
	obstruct.toggled.connect(func(on):view.cancel_action();view.obstruct_enabled=on;view.refresh_placement_preview();_status())

	var increments:=OptionButton.new()
	for mm in [.1,.5,1,5,10,20,50,100,250,300,500,1000]:
		increments.add_item(String.num(float(mm),3)+" mm")
		increments.set_item_metadata(increments.item_count-1,float(mm)/1000.0)
	increments.add_item("Custom…")
	increments.set_item_metadata(increments.item_count-1,-1.0)
	increments.select(4)
	constraints.add_child(increments)
	var custom:=SpinBox.new()
	custom.min_value=.1;custom.max_value=10000.0;custom.step=.1;custom.value=10.0;custom.suffix=" mm"
	custom.hide();constraints.add_child(custom)
	custom.value_changed.connect(func(value):view.snap_step=value/1000.0;view.update_grid();_status())
	increments.item_selected.connect(func(index):
		var step: float=float(increments.get_item_metadata(index))
		custom.visible=step<0.0
		view.snap_step=custom.value/1000.0 if step<0.0 else step
		view.update_grid();_status())
	var orientation_panel:=_toolbar_group(toolbar,"Orientation")
	var angular:=OptionButton.new()
	for value in [0,1,5,15,30,45,90]:
		angular.add_item("Free angle" if value==0 else "%d°"%value)
		angular.set_item_metadata(angular.item_count-1,value)
	orientation_panel.add_child(angular)
	build_only_controls.append(angular)
	angular.item_selected.connect(func(index):view.angle_step=float(angular.get_item_metadata(index)))
	var axes:=_tool_button(orientation_panel,"Local axes","axes",func():pass)
	build_only_controls.append(axes)
	axes.toggle_mode=true
	axes.button_pressed=true
	axes.toggled.connect(func(on):view.local_axes=on;axes.tooltip_text="Local axes" if on else "World axes";view.queue_redraw();view.overlay.queue_redraw())
	var projection:=_tool_button(view_panel,"Perspective","view",func():pass)
	projection.toggle_mode=true
	projection.toggled.connect(func(on):view.orthographic=on;projection.tooltip_text="Orthographic" if on else "Perspective";view._camera_update())
	placement_bar=VBoxContainer.new()
	placement_bar.name="PlacementScaleRow"
	placement_bar.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	placement_bar.custom_minimum_size.y=26
	palette.add_child(placement_bar)
	_label(placement_bar,"PLACEMENT SCALE").theme_type_variation="MutedLabel"
	var scale_controls:=HBoxContainer.new()
	scale_controls.add_theme_constant_override("separation",3)
	placement_bar.add_child(scale_controls)
	var placement_slider:=HSlider.new()
	placement_slider.min_value=.05;placement_slider.max_value=5.0;placement_slider.step=.01;placement_slider.value=1.0
	placement_slider.custom_minimum_size.x=52
	placement_slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	placement_slider.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	scale_controls.add_child(placement_slider)
	placement_slider.tooltip_text="Size multiplier for the next component"
	var multiplier:=SpinBox.new()
	multiplier.min_value=.001;multiplier.max_value=50.0;multiplier.step=.001;multiplier.value=1.0;multiplier.suffix=" ×"
	multiplier.custom_minimum_size.x=94
	multiplier.get_line_edit().add_theme_constant_override("minimum_character_width",5)
	multiplier.get_line_edit().alignment=HORIZONTAL_ALIGNMENT_CENTER
	multiplier.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	scale_controls.add_child(multiplier)
	placement_slider.value_changed.connect(func(value):multiplier.value=value)
	multiplier.value_changed.connect(func(value):
		placement_slider.set_value_no_signal(clampf(value,placement_slider.min_value,placement_slider.max_value))
		view.placement_multiplier=value
		view.refresh_placement_preview()
		_update_placement_metrics())
	_button(scale_controls,"1×",func():multiplier.value=1.0).tooltip_text="Reset placement size"
	placement_bar.hide()
	simulation_bar=HFlowContainer.new()
	simulation_bar.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	central.add_child(simulation_bar)
	_button(simulation_bar,"▶ Run",func():running=true;_status())
	_button(simulation_bar,"Ⅱ Pause",func():running=false;_status())
	_button(simulation_bar,"↺ Reset",_reset_simulation)
	var speed:=OptionButton.new()
	for factor in [.1,.25,.5,1.0,2.0]:
		speed.add_item(str(factor)+"×");speed.set_item_metadata(speed.item_count-1,factor)
	speed.select(3);simulation_bar.add_child(speed)
	speed.item_selected.connect(func(index):simulation_speed=float(speed.get_item_metadata(index)))
	probe_button=_button(simulation_bar,"◉ Probe",func():pass)
	probe_button.toggle_mode=true
	probe_button.toggled.connect(func(on):view.probe_mode=on;view.overlay.queue_redraw();probe_label.text="Choose + then − terminal" if on else "")
	probe_label=_label(simulation_bar,"")
	_button(simulation_bar,"Fit",func():view.fit_view())
	_button(simulation_bar,"Return to Build",_workspace.bind("build"))
	simulation_bar.hide()
	view=View.new()
	view.blueprint=blueprint.duplicate(true)
	view.custom_library=custom_library.duplicate(true)
	view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	view.custom_minimum_size=Vector2(150,120)
	view.clip_contents=true
	central.add_child(view)
	view.selection_changed.connect(_selection)
	view.committed.connect(_commit)
	view.wire_selected.connect(_select_wire)
	view.rope_selected.connect(_select_rope)
	view.input_requested.connect(_simulation_input)
	view.probe_requested.connect(_probe_endpoint)
	view.feedback.connect(func(message):status.text=message)
	hint_label=_label(central,"Drag to move · Rings rotate · Face handles resize · Shift multi-select · Ctrl select part")
	hint_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint_label.theme_type_variation="MutedLabel"
	var detail_split:=HSplitContainer.new()
	detail_split.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	detail_split.size_flags_stretch_ratio=.44
	right_split.add_child(detail_split)
	var side:=VBoxContainer.new()
	assembly_panel=side
	side.custom_minimum_size.x=90
	side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	side.size_flags_stretch_ratio=.36
	side.clip_contents=true
	detail_split.add_child(side)
	_panel_heading(side,"ASSEMBLY")
	var assembly_filter:=LineEdit.new();assembly_filter.placeholder_text="Find in assembly";side.add_child(assembly_filter)
	assembly_filter.text_changed.connect(func(value):assembly_search=value;_filter_tree())
	tree=Tree.new()
	tree.hide_root=true
	tree.set_column_clip_content(0,true)
	tree.select_mode=Tree.SELECT_MULTI
	tree.custom_minimum_size.y=95
	tree.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tree.size_flags_stretch_ratio=.65
	tree.multi_selected.connect(_tree_selected)
	tree.item_activated.connect(func():view.fit_view(true))
	tree.allow_rmb_select=true
	tree.item_mouse_selected.connect(_tree_context)
	side.add_child(tree)
	tree_menu=PopupMenu.new();tree.add_child(tree_menu)
	tree_menu.id_pressed.connect(_tree_action)
	inspector_panel=VBoxContainer.new()
	inspector_panel.custom_minimum_size.x=230
	inspector_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	inspector_panel.size_flags_stretch_ratio=.64
	inspector_panel.clip_contents=true
	detail_split.add_child(inspector_panel)
	_panel_heading(inspector_panel,"INSPECTOR")
	var panels:=_button(top,"Panels",func():pass)
	var panel_menu:=PopupMenu.new()
	panels.add_child(panel_menu)
	for title in ["Component Library","Assembly","Inspector"]:panel_menu.add_check_item(title)
	panels.pressed.connect(func():
		panel_menu.set_item_checked(0,palette.visible)
		panel_menu.set_item_checked(1,side.visible)
		panel_menu.set_item_checked(2,inspector_panel.visible)
		panel_menu.popup(Rect2i(Vector2i(panels.get_screen_position()+Vector2(0,panels.size.y)),Vector2i.ZERO)))
	panel_menu.id_pressed.connect(func(id):
		if id==0:palette.visible=not palette.visible and workspace!="simulate"
		elif id==1:side.visible=not side.visible
		elif id==2:inspector_panel.visible=not inspector_panel.visible
	)
	var props:=ScrollContainer.new()
	# Disabled (not SHOW_NEVER): the real minimum of the reflowing content
	# is still honored. No invisible horizontal scroll or clipped fields.
	props.name="InspectorScroll"
	props.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	props.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	props.size_flags_vertical=Control.SIZE_EXPAND_FILL
	props.size_flags_stretch_ratio=1.5
	inspector_panel.add_child(props)
	inspector=VBoxContainer.new()
	inspector.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	props.add_child(inspector)
	layout_splits=[split,right_split,detail_split]
	layout_timer=Timer.new();layout_timer.one_shot=true;layout_timer.wait_time=.35
	add_child(layout_timer)
	layout_timer.timeout.connect(_save_layout)
	for divider in layout_splits:divider.dragged.connect(func(_offset):layout_timer.start())
	_restore_layout.call_deferred()
	status=_label(self,"")
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_fill_library()
	_refresh_tree()
	_refresh_inspector()
	_status()

func _restore_layout() -> void:
	var config:=ConfigFile.new()
	if config.load(LAYOUT_PATH)!=OK:return
	# Old pixel offsets were calibrated to the narrower inspector allocation.
	# Start once from the new proportions instead of restoring a pinned panel.
	if int(config.get_value("panels","version",0))!=LAYOUT_VERSION:return
	for i in layout_splits.size():layout_splits[i].split_offset=int(config.get_value("panels","split_"+str(i),0))

func _save_layout() -> void:
	var config:=ConfigFile.new()
	config.set_value("panels","version",LAYOUT_VERSION)
	for i in layout_splits.size():config.set_value("panels","split_"+str(i),layout_splits[i].split_offset)
	config.save(LAYOUT_PATH)

func _toolbar_group(parent: Control,title: String) -> HBoxContainer:
	var panel:=PanelContainer.new()
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("142c39")
	style.border_color=Color("31505e")
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left=4;style.content_margin_right=4
	style.content_margin_top=2;style.content_margin_bottom=3
	panel.add_theme_stylebox_override("panel",style)
	parent.add_child(panel)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",1)
	panel.add_child(column)
	var title_label:=_label(column,title)
	title_label.theme_type_variation="MutedLabel"
	title_label.add_theme_font_size_override("font_size",10)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",2)
	column.add_child(row)
	return row

func _panel_heading(parent: Control,title: String) -> void:
	var label:=_label(parent,title)
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text=title

func _glyph(id: String) -> Texture2D:
	var key:="glyph:"+id
	if icon_cache.has(key):return icon_cache[key]
	var paths: Dictionary={
		"select":"M3 2L17 11L10 12L7 19Z",
		"move":"M12 2V22M2 12H22M9 5L12 2L15 5M9 19L12 22L15 19M5 9L2 12L5 15M19 9L22 12L19 15",
		"scale":"M3 3H10V10H3ZM14 14H21V21H14ZM10 10L14 14M15 3H21V9M21 3L15 9M3 15V21H9M3 21L9 15",
		"rotate":"M20 9A8 8 0 1 0 20 15M20 3V9H14",
		"place":"M12 2L21 7V17L12 22L3 17V7ZM3 7L12 12L21 7M12 12V22",
		"rope":"M3 6C1 20 12 21 12 11S23 2 21 18",
		"undo":"M8 4L3 9L8 14M3 9H14A6 6 0 0 1 14 21",
		"redo":"M16 4L21 9L16 14M21 9H10A6 6 0 0 0 10 21",
		"fit":"M3 9V3H9M15 3H21V9M21 15V21H15M9 21H3V15M9 9H15V15H9Z",
		"snap":"M5 3H10V13A2 2 0 0 0 14 13V3H19V13A7 7 0 0 1 5 13ZM5 8H10M14 8H19",
		"obstruct":"M12 2L21 6V13C21 17 16 21 12 23C8 21 3 17 3 13V6ZM8 12L16 12",
		"axes":"M12 12V3M12 12L21 16M12 12L3 19M9 6L12 3L15 6",
		"view":"M12 2L21 7V17L12 22L3 17V7ZM3 7L12 12L21 7M12 12V22",
		"structural":"M12 2L22 8V17L12 23L2 17V8ZM2 8L12 14L22 8M12 14V23",
		"mechanical":"M9 2H15L16 6L20 5L23 10L20 13L21 18L16 22L12 20L8 22L3 18L4 13L1 10L4 5L8 6ZM12 8A4 4 0 1 0 12 16A4 4 0 1 0 12 8",
		"electrical":"M13 2L4 14H11L10 22L20 10H13Z"}
	var colors: Dictionary={"select":"87c6f7","move":"72d8b9","scale":"bca6f7","rotate":"efa86f","place":"e6c376","undo":"82c6df","redo":"82c6df","fit":"94c5f2","snap":"f18b84","obstruct":"7bd6a6","axes":"80baff","view":"aebfe8","structural":"d9ad77","mechanical":"d6b36e","electrical":"f2cb5b"}
	var body: String=_category_art(id)
	if body.is_empty():
		var color: String=str(colors.get(id,"a1c2d6"))
		body='<path d="'+str(paths.get(id,paths.structural))+'" fill="'+("#"+color if id in ["select","place","obstruct","structural","mechanical","electrical"] else "none")+'" fill-opacity=".22" stroke="#'+color+'" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>'
		if id=="axes":body='<path d="M12 13V3" stroke="#76d29d" stroke-width="3"/><path d="M12 13L3 19" stroke="#ef827f" stroke-width="3"/><path d="M12 13L22 18" stroke="#7daaff" stroke-width="3"/><circle cx="12" cy="13" r="2.5" fill="#e3e8ee"/>'
		if id=="snap":body='<path d="M5 3H10V13A2 2 0 0 0 14 13V3H19V13A7 7 0 0 1 5 13Z" fill="#b75862" stroke="#ef9599" stroke-width="1.1"/><path d="M5 3H10V8H5ZM14 3H19V8H14Z" fill="#a8c8e9"/>'
	var image:=Image.new()
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26" viewBox="0 0 24 24">'+body+'</svg>')
	var texture:=ImageTexture.create_from_image(image)
	icon_cache[key]=texture
	return texture

func _category_art(id: String) -> String:
	match id:
		"wood":return '<path d="M2 7L12 2L22 7V18L12 23L2 18Z" fill="#a77348"/><path d="M2 7L12 12L22 7" fill="#d9af75"/><path d="M12 12V23M5 10V18M8 12V20M15 14V20M19 11V17" stroke="#684731" stroke-width="1.2"/><path d="M6 6L11 9L18 6" stroke="#f5d4a3" fill="none"/>'
		"metals":return '<path d="M2 14L7 8H20L23 14V20H2Z" fill="#8499ad"/><path d="M2 14L7 8H20L23 14Z" fill="#d5e2e8"/><path d="M5 8L9 3H18L21 8Z" fill="#a9bdca"/><path d="M4 17H20" stroke="#536c80" stroke-width="2"/>'
		"plastics":return '<rect x="2" y="10" width="12" height="12" rx="2" fill="#57b6cd"/><rect x="10" y="2" width="12" height="12" rx="2" fill="#e4a85f"/><path d="M12 5H20M4 13H11" stroke="#ffffff" opacity=".5" stroke-width="2"/>'
		"rubber & polymers":return '<ellipse cx="12" cy="13" rx="10" ry="8" fill="#687783"/><ellipse cx="12" cy="11" rx="10" ry="8" fill="#374953" stroke="#9aacb7"/><ellipse cx="12" cy="11" rx="5" ry="4" fill="#10232e"/>'
		"glass & ceramics":return '<path d="M3 5L15 2V19L3 22Z" fill="#70c2df" fill-opacity=".65" stroke="#b2e8f8"/><path d="M9 6L5 12M12 9L5 18" stroke="#e1f7fb"/><path d="M15 8H22L21 20H15Z" fill="#ede2c7" stroke="#aeb5a8"/>'
		"composites":return '<rect x="2" y="2" width="20" height="20" rx="2" fill="#344a59"/><path d="M3 5H9V11H3ZM9 11H15V17H9ZM15 5H21V11H15ZM3 17H9V21H3ZM15 17H21V21H15Z" fill="#8da4ae"/><path d="M9 5H15V11H9ZM3 11H9V17H3ZM15 11H21V17H15Z" fill="#526b7d"/>'
		"magnetic materials":return '<path d="M3 3H9V13A3 3 0 0 0 15 13V3H21V13A9 9 0 0 1 3 13Z" fill="#c65d67" stroke="#ee9794"/><path d="M3 3H9V8H3ZM15 3H21V8H15Z" fill="#8cb3e1"/>'
		"flexible drives","pulley","sprocket","attachment_hook":return '<circle cx="7" cy="12" r="4" stroke="#f5dfb5" stroke-width="2" fill="none"/><circle cx="17" cy="12" r="4" stroke="#f5dfb5" stroke-width="2" fill="none"/><path d="M7 8H17M7 16H17" stroke="#dfbb85" stroke-width="1.6"/>'
		"fluid & gas":return '<path d="M12 2C9 7 5 11 5 16A7 7 0 0 0 19 16C19 11 15 7 12 2Z" fill="#65afce" stroke="#b4e2f3"/><path d="M9 17Q10 20 14 19" stroke="#d9f2fd" fill="none" stroke-width="2"/>'
		"engine mechanisms":return '<circle cx="7" cy="17" r="5" fill="#bda577" stroke="#f7dbac"/><path d="M9 15L17 6" stroke="#d0dce0" stroke-width="3"/><rect x="14" y="2" width="8" height="7" rx="1" fill="#839cab"/>'
		"linear guides":return '<path d="M12 1V23" stroke="#a9c0ce" stroke-width="4"/><rect x="4" y="8" width="16" height="9" rx="2" fill="#c8a566" stroke="#f0d8aa"/><path d="M12 8V17" stroke="#56768c" stroke-width="2"/>'
		"manual controls","physical_input":return '<path d="M7 13V5A1.5 1.5 0 0 1 10 5V11V3A1.5 1.5 0 0 1 13 3V10V4A1.5 1.5 0 0 1 16 4V11V7A1.5 1.5 0 0 1 19 7V16Q19 22 13 22Q8 22 5 17L2 13Q2 10 5 11L7 13Z" fill="#dfbb85" stroke="#f5dfb5" stroke-width="1.2" stroke-linejoin="round"/>'
		"hinges & shafts":return '<path d="M2 15L14 3L21 10L9 22Z" fill="#94a9b8" stroke="#dbe7eb"/><path d="M5 12L12 19M10 7L17 14" stroke="#526779" stroke-width="3"/><circle cx="6" cy="18" r="2" fill="#e4bb6b"/><circle cx="17" cy="7" r="2" fill="#e4bb6b"/>'
		"gears","spur gears","helical gears","bevel gears","face gears","internal gears","worm drives","rack & pinion":
			var gear:='<path d="M9 2H15L16 6L20 5L23 10L20 13L21 18L16 22L12 20L8 22L3 18L4 13L1 10L4 5L8 6Z" fill="#c9ab6d" stroke="#f4d6a2"/><circle cx="12" cy="12" r="4.5" fill="#233949"/>'
			match id:
				"helical gears":return gear+'<path d="M3 11L8 6M14 21L20 15M17 6L21 10" stroke="#8c7045" stroke-width="2"/>'
				"bevel gears":return '<path d="M2 15L7 4H17L22 15V20L12 23L2 20Z" fill="#ae8c58"/><ellipse cx="12" cy="15" rx="10" ry="5" fill="#d9b87c"/><path d="M7 4L5 13M10 4L9 12M14 4L15 12M17 4L19 13" stroke="#705e48"/><ellipse cx="12" cy="6" rx="4" ry="2.5" fill="#374756"/>'
				"internal gears":return '<circle cx="12" cy="12" r="10" fill="#c9ab6d" stroke="#f0d5a3" stroke-width="2"/><path d="M8 5H11V8H14V5H17V9H20V12H17V15H20V18H16V20H12V17H9V20H6V16H4V12H7V9H4V6H8Z" fill="#1f3342"/>'
				"worm drives":return '<path d="M3 19L19 3" stroke="#a6bbc6" stroke-width="7"/><path d="M4 13L11 20M8 9L15 16M12 5L19 12" stroke="#d9b77a" stroke-width="3"/>'
				"rack & pinion":return '<path d="M1 16H4V13H7V16H10V13H13V16H16V13H19V16H23V22H1Z" fill="#c4a369"/><circle cx="12" cy="7" r="6" fill="#98acbc" stroke="#dde8eb"/><circle cx="12" cy="7" r="2" fill="#344756"/>'
			return gear
		"power sources":return '<rect x="5" y="5" width="14" height="17" rx="2" fill="#478b9e"/><path d="M9 2H15V6H9Z" fill="#d9bd86"/><path d="M8 11H16M12 7V15M9 18H15" stroke="#ecedc9" stroke-width="2"/>'
		"passive components":return '<path d="M1 12H23" stroke="#becbd5" stroke-width="2"/><rect x="5" y="7" width="14" height="10" rx="3" fill="#d3ad77"/><path d="M9 7V17M12 7V17M16 7V17" stroke="#81513c" stroke-width="2"/>'
		"semiconductors and sensors":return '<path d="M2 12H22" stroke="#a5b5c5" stroke-width="2"/><rect x="5" y="8" width="14" height="8" rx="3" fill="#d96a68"/><path d="M15 8V16" stroke="#f0e7c8" stroke-width="2"/><path d="M14 5L18 1M18 5L22 1" stroke="#f6d883" stroke-width="1.5"/>'
		"switches and inputs","switches & inputs":return '<rect x="2" y="12" width="20" height="10" rx="2" fill="#58768d"/><circle cx="12" cy="12" r="5" fill="#c97063"/><path d="M12 11L18 3" stroke="#d8e3e9" stroke-width="4" stroke-linecap="round"/>'
		"actuators","electromagnetic components":return '<rect x="4" y="6" width="16" height="16" rx="4" fill="#8098a9"/><path d="M10 1H14V7H10Z" fill="#cbd9e2"/><path d="M6 11H18M6 15H18M6 19H18" stroke="#c88a58" stroke-width="2"/>'
		"displays and outputs":return '<rect x="2" y="3" width="20" height="17" rx="2" fill="#477467"/><rect x="4" y="5" width="16" height="11" rx="1" fill="#183a47"/><path d="M6 11L9 8L12 13L16 7L19 10" stroke="#76e2b9" fill="none"/><path d="M7 22H17" stroke="#bfaa75" stroke-width="2"/>'
		"programmable components","logic","analog ics","integrated circuits","custom ics","custom pcbs","custom","custom components","saved assemblies":return '<rect x="2" y="2" width="20" height="20" rx="3" fill="#387865"/><path d="M3 7H8V17H21M3 17H6V5H21M15 3V8H21" stroke="#d8b972" stroke-width="1.3" fill="none"/><rect x="8" y="7" width="9" height="10" rx="1" fill="#243749" stroke="#a1b3bd"/><circle cx="11" cy="10" r="1" fill="#8cd9ac"/>'
		"other","components","folder":return '<path d="M2 6L12 2L22 6L12 11Z" fill="#9dbdce"/><path d="M2 6V12L12 17V11Z" fill="#688c9f"/><path d="M22 6V12L12 17V11Z" fill="#4c6d81"/><path d="M2 15L12 20L22 15" fill="none" stroke="#e7b77d" stroke-width="3"/>'
	return ""

func _tool_button(parent: Node,title: String,id: String,action: Callable) -> Button:
	var button:=_button(parent,"",action)
	button.icon=_glyph(id)
	button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width",21)
	button.tooltip_text=title
	button.name="Tool_"+id
	button.custom_minimum_size=Vector2(34,29)
	return button

func _button(parent: Node,title: String,action: Callable) -> Button:
	var button:=Button.new()
	button.text=title
	if is_instance_valid(inspector) and (parent==inspector or inspector.is_ancestor_of(parent)):
		# Long action captions must not establish the whole inspector's width.
		button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text=title
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _label(parent: Node,title: String) -> Label:
	var label:=Label.new()
	label.text=title
	if is_instance_valid(inspector) and (parent==inspector or inspector.is_ancestor_of(parent)):
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _set_library_filter(mode: String) -> void:
	library_filter=mode
	_fill_library()

func _library_choose(item: TreeItem) -> void:
	if item==null or library_rebuilding or not item.is_selectable(0):return
	var id: Variant=item.get_metadata(0)
	if id is String and catalogue.has(id):_choose_catalogue(id)

func _tree_folder(target: Tree,parent: TreeItem,title: String,key: String,expanded: bool,icon: String="folder") -> TreeItem:
	var item:=target.create_item(parent)
	item.set_text(0,title)
	var category_icon:=str(key.get_slice("/",key.get_slice_count("/")-1)).to_lower()
	item.set_icon(0,_glyph(category_icon if icon=="folder" else icon))
	item.set_icon_max_width(0,20)
	item.set_selectable(0,false)
	item.set_metadata(0,{"category":key})
	item.collapsed=not expanded
	return item

func _tree_leaf(target: Tree,parent: TreeItem,entry: Dictionary) -> TreeItem:
	var item:=target.create_item(parent)
	item.set_text(0,str(entry.name))
	item.set_tooltip_text(0,str(entry.name)+" · "+str(entry.get("subcategory","")))
	item.set_metadata(0,str(entry.id))
	item.set_icon(0,_catalogue_icon(entry))
	item.set_icon_max_width(0,19)
	return item

func _fill_library() -> void:
	library_rebuilding=true
	library.clear()
	catalogue.clear()
	var entries: Array=[]
	for id in M.DATA:
		var info:=M.info(id)
		entries.append({"id":"material:"+id,"name":info.name,"category":"Structural","subcategory":info.category,"color":info.color})
	entries.append_array(Mechanics.catalogue())
	entries.append_array(Electrical.catalogue(_definitions()))
	var grouped: Dictionary={}
	var needle:=search_text.strip_edges().to_lower()
	for entry in entries:
		catalogue[entry.id]=entry
		if workspace=="fluid" and entry.id not in Mechanics.FLUID_TYPES+["crankshaft"]:continue
		var is_material:=str(entry.id).begins_with("material:")
		if library_filter=="Materials" and not is_material:continue
		if library_filter=="Components" and is_material:continue
		if library_filter=="Favorites" and not library_favorites.has(entry.id):continue
		if library_filter=="Recent" and entry.id not in library_recent:continue
		var category:=str(entry.category)
		var subcategory:=str(entry.get("subcategory","Components"))
		if not needle.is_empty() and not (str(entry.name)+" "+category+" "+subcategory).to_lower().contains(needle):continue
		if not grouped.has(category):grouped[category]={}
		if not grouped[category].has(subcategory):grouped[category][subcategory]=[]
		grouped[category][subcategory].append(entry)
	var root:=library.create_item()
	for category in grouped:
		var count:=0
		for subcategory in grouped[category]:count+=grouped[category][subcategory].size()
		var expanded: bool=bool(open_categories.get(category,category=="Structural")) or not needle.is_empty() or library_filter in ["Favorites","Recent"] or workspace=="fluid"
		var heading:=_tree_folder(library,root,str(category)+" · "+str(count),category,expanded,str(category).to_lower() if str(category).to_lower() in ["structural","mechanical","electrical"] else "folder")
		var first:=true
		for subcategory in grouped[category]:
			var key:=str(category)+"/"+str(subcategory)
			var sub:=_tree_folder(library,heading,str(subcategory)+" · "+str(grouped[category][subcategory].size()),key,bool(open_categories.get(key,first and category=="Structural")) or not needle.is_empty() or library_filter in ["Favorites","Recent"] or workspace=="fluid")
			for entry in grouped[category][subcategory]:
				var item:=_tree_leaf(library,sub,entry)
				if entry.id==library_selected:item.select(0)
			first=false
	if grouped.is_empty():
		var item:=library.create_item(root)
		item.set_text(0,"No matching components");item.set_selectable(0,false)
	library_rebuilding=false

func _catalogue_icon(entry: Dictionary) -> Texture2D:
	var kind:=str(entry.get("entry",{}).get("kind",entry.id))
	if str(entry.id).begins_with("material:"):
		var swatch:=M.swatch(str(entry.id).trim_prefix("material:"))
		if swatch!=null:return swatch
		kind="block"
	var color:=str(entry.get("color",M.info(str(entry.id).trim_prefix("material:")).get("color","64cfbe"))).trim_prefix("#")
	var key:=kind+":"+str(entry.id)+":"+color
	if icon_cache.has(key):return icon_cache[key]
	var body:=""
	body=_part_icon_art(kind,entry.get("entry",{}))
	if not body.is_empty():pass
	elif kind=="physical_input":body=_category_art("physical_input")
	elif kind in Mechanics.WHEELS or kind=="attachment_hook":body=_category_art(kind)
	elif kind=="block":body='<path d="M3 8L13 3L23 8V20L13 24L3 20Z" fill="#'+color+'"/><path d="M3 8L13 13L23 8M13 13V24" fill="none" stroke="#edf5f5" opacity=".55"/>'
	elif kind in ["R","D","LED","C","polar_cap","L","variable_resistor","variable_cap","variable_inductor"]:
		body='<path d="M1 13H7M19 13H25" stroke="#c9d4da" stroke-width="2"/><rect x="6" y="8" width="14" height="10" rx="3" fill="#c6a878"/>'
		if kind in ["R","variable_resistor"]:body+='<path d="M10 8V18M14 8V18M17 8V18" stroke="#664b39" stroke-width="2"/>'
		elif kind in ["L","variable_inductor"]:body+='<path d="M8 9V17M11 9V17M14 9V17M17 9V17" stroke="#b36238" stroke-width="2"/>'
		elif kind in ["C","polar_cap","variable_cap"]:body+='<rect x="8" y="5" width="10" height="16" rx="3" fill="#4b82aa"/><ellipse cx="13" cy="6" rx="5" ry="2" fill="#c1d5df"/>'
		else:body+='<rect x="7" y="8" width="12" height="10" rx="2" fill="#d1665d"/><path d="M16 8V18" stroke="#fff1d7" stroke-width="2"/>'
	elif kind in ["shaft","hinge","bearing","rotor","worm","magnetic_core"]:
		body='<path d="M3 20L20 3" stroke="#9eafba" stroke-width="6"/><path d="M8 17L17 8" stroke="#e4bd70" stroke-width="9"/>'
		if kind=="worm":body+='<path d="M5 16L11 21M8 12L15 18M12 9L19 14M16 5L22 10" stroke="#8f6d4d" stroke-width="2"/>'
	elif kind in ["spur_gear","helical_gear","bevel_gear","face_gear","worm_wheel","internal_gear"]:
		body='<path d="M10 2H16V6L20 4L23 9L20 12L24 14L21 20L17 19L16 24H10L9 20L5 22L2 17L6 14L2 11L5 6L9 7Z" fill="#d5b373"/><circle cx="13" cy="13" r="4" fill="#213947"/>'
	elif kind=="rack":body='<path d="M2 10H5V6H8V10H11V6H14V10H17V6H20V10H24V20H2Z" fill="#d5b373"/>'
	elif kind in ["dc_motor","servo","generator","io_motor","io_servo","solenoid","coil","commutator"]:
		body='<rect x="4" y="7" width="17" height="15" rx="4" fill="#7e9db1"/><path d="M11 1H15V8H11Z" fill="#d7c4a1"/><path d="M5 12H20M5 16H20" stroke="#c98855" stroke-width="2"/>'
	elif kind in ["V","portable_source"]:
		body='<rect x="5" y="5" width="16" height="19" rx="3" fill="#3a7788"/><path d="M9 2H17V6H9Z" fill="#d8bc84"/><path d="M10 12H16M13 9V15M10 19H16" stroke="#f1ebd5" stroke-width="2"/>'
	elif kind in ["button","toggle","pot","io_encoder","io_selector"]:
		body='<rect x="4" y="9" width="18" height="14" rx="3" fill="#6b8799"/><circle cx="13" cy="11" r="7" fill="#cb7167"/><path d="M13 7V12" stroke="#fff0cc" stroke-width="2"/>'
	else:
		body=_package_icon(entry.get("entry",{}),kind)
	var image:=Image.new()
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26" viewBox="0 0 26 26">'+body+'</svg>')
	var texture:=ImageTexture.create_from_image(image)
	icon_cache[key]=texture
	return texture

func _toggle_favorite() -> void:
	if library_selected.is_empty():return
	if library_favorites.has(library_selected):library_favorites.erase(library_selected)
	else:library_favorites[library_selected]=true
	favorite_button.text="★" if library_favorites.has(library_selected) else "☆"
	if library_filter=="Favorites":_fill_library()

func _choose_catalogue(id: String) -> void:
	if locked or workspace=="simulate":return
	var entry: Dictionary=catalogue.get(id,{})
	library_selected=id
	library_recent.erase(id)
	library_recent.push_front(id)
	if library_recent.size()>24:library_recent.pop_back()
	library_info.text=str(entry.get("name",id))+" · "+str(entry.get("subcategory",""))
	favorite_button.disabled=false
	favorite_button.text="★" if library_favorites.has(id) else "☆"
	if id.begins_with("material:"):_choose(id.trim_prefix("material:"));return
	var component: Dictionary
	if entry.get("category")=="Mechanical" or entry.get("mechanical",false):component=Mechanics.component(id)
	else:
		component=Electrical.make_part(id,Vector3(0,.15,0),_definitions())
		if component.is_empty():component=Mechanics.component(id)
	if component.is_empty():status.text="Component is unavailable";return
	view.prototype=Subparts.enable(component)
	_workspace("fluid" if workspace=="fluid" and component.type in Mechanics.FLUID_TYPES+["crankshaft"] else "build")
	_tool("place")
	_update_placement_metrics()
	_refresh_inspector()

func _choose(id: String) -> void:
	if locked or workspace=="simulate":return
	view.material_id=id
	view.prototype={}
	_workspace("build")
	_tool("place")
	_update_placement_metrics()
	_refresh_inspector()

func _tool(kind: String) -> void:
	if locked or workspace=="simulate":return
	view.cancel_action()
	if kind in ["wire","rope"] and workspace!=kind:_workspace(kind);return
	if kind not in ["wire","rope"] and workspace in ["wire","rope"]:_workspace("build")
	var was_placing: bool=view.tool=="place"
	view.set_tool(kind)
	if active_buttons.has(kind):active_buttons[kind].button_pressed=true
	placement_bar.visible=workspace in ["build","fluid"] and kind=="place"
	if kind=="place":_update_placement_metrics()
	if was_placing!=(kind=="place"):_refresh_inspector()
	_status()

var selected_rope: String=""

func _select_rope(id: String) -> void:
	_selection([id])
	selected_rope=id
	_refresh_inspector()

func _selection(ids: Array) -> void:
	selected_rope=""
	selected_wire=""
	if is_instance_valid(view):view.selected_wire=""
	var known: Array=blueprint.parts.map(func(part):return part.id)
	known.append_array(P.group_map(blueprint).keys())
	var incoming: Array=ids.filter(func(id):return id in known)
	# Viewport transform selections are canonicalized for stable geometry.
	# Retain the order of existing clicks before adding newly picked IDs.
	var ordered: Array=raw_selection.filter(func(id):return id in incoming)
	for id in incoming:
		if id not in ordered:ordered.append(id)
	raw_selection=ordered
	selection=P.leaves(blueprint,raw_selection) if view.individual_selection else P.expand_rigid(blueprint,raw_selection)
	field_edit_key=""
	invalid_fields.clear()
	view.set_selection(selection)
	_refresh_tree()
	_refresh_inspector()
	_status()

func _tree_selected(item: TreeItem,_column: int,selected: bool) -> void:
	if tree_sync or locked:return
	var id: String=str(item.get_metadata(0))
	if id.is_empty():return
	selected_wire="";view.selected_wire=""
	view.individual_selection=false
	if selected and id not in raw_selection:raw_selection.append(id)
	elif not selected:raw_selection.erase(id)
	selection=P.expand_rigid(blueprint,raw_selection)
	field_edit_key=""
	invalid_fields.clear()
	view.set_selection(selection)
	_refresh_inspector()
	_status()

func _refresh_tree() -> void:
	tree_sync=true
	var ids: Array=blueprint.parts.map(func(part):return part.id)
	var signature: Array=[ids,blueprint.get("groups",[]).duplicate(true)]
	if signature!=tree_signature or tree.get_root()==null:
		var collapsed: Dictionary={}
		for id in tree_items:
			collapsed[id]=tree_items[id].collapsed
		tree.clear()
		tree_items.clear()
		tree_signature=signature
		var root:=tree.create_item()
		var owner:=P.parents(blueprint)
		var groups:=P.group_map(blueprint)
		for group in blueprint.get("groups",[]):
			if not owner.has(group.id):_add_group(group.id,root,groups,collapsed)
		for part in blueprint.parts:
			if not owner.has(part.id):_add_leaf(part.id,root)
	var unanchored:=P.unanchored(blueprint)
	for part in blueprint.parts:
		var item: TreeItem=tree_items[part.id]
		var overlaps: Array=view.overlap_warnings.get(part.id,[])
		item.set_text(0,("⚠ " if part.id in unanchored or not overlaps.is_empty() else "")+str(part.name))
		item.set_custom_color(0,Color("f58b82") if not overlaps.is_empty() else Color("e0edf2"))
		item.set_icon(0,_catalogue_icon({"id":"material:"+str(part.material),"color":M.info(str(part.material)).color}) if part.type=="structural_block" else _catalogue_icon({"id":str(part.type),"entry":Electrical.entry(part,_definitions()) if part.type=="electrical" else {}}))
		item.set_icon_max_width(0,19)
		item.set_tooltip_text(0,"Intersects: "+", ".join(overlaps) if not overlaps.is_empty() else "Disconnected from base assembly" if part.id in unanchored else "Attached")
		if part.id in raw_selection:item.select(0)
		else:item.deselect(0)
	for group in blueprint.get("groups",[]):
		var item: TreeItem=tree_items[group.id]
		if group.id in raw_selection:item.select(0)
		else:item.deselect(0)
	_filter_tree()
	tree_sync=false

func _filter_branch(item: TreeItem,needle: String) -> bool:
	var own_match:=needle.is_empty() or item.get_text(0).to_lower().contains(needle)
	var matches:=own_match
	var child:=item.get_first_child()
	while child!=null:
		if _filter_branch(child,needle if not own_match or item==tree.get_root() else ""):matches=true
		child=child.get_next()
	item.visible=matches or item==tree.get_root()
	if not needle.is_empty() and matches:item.collapsed=false
	return matches

func _filter_tree() -> void:
	if is_instance_valid(tree) and tree.get_root()!=null:_filter_branch(tree.get_root(),assembly_search.strip_edges().to_lower())

func _tree_context(position: Vector2,mouse_button: int) -> void:
	if mouse_button!=MOUSE_BUTTON_RIGHT or locked:return
	var item:=tree.get_item_at_position(position)
	if item==null:return
	var id:=str(item.get_metadata(0))
	if id not in raw_selection:_selection([id])
	tree_menu.clear()
	if workspace!="simulate":
		for entry in [[0,"Rename"],[1,"Duplicate"],[2,"Delete"],[3,"Group"],[4,"Join rigid"],[5,"Ungroup / Separate"]]:
			tree_menu.add_item(entry[1],entry[0])
		tree_menu.set_item_disabled(0,raw_selection.size()!=1)
		tree_menu.set_item_disabled(3,selection.size()<2)
		tree_menu.set_item_disabled(4,selection.size()<2)
		tree_menu.add_separator()
	tree_menu.add_item("Focus camera",6)
	tree_menu.add_item("Inspect properties / connections",7)
	tree_menu.popup(Rect2i(Vector2i(tree.get_screen_position()+position),Vector2i.ZERO))

func _tree_action(id: int) -> void:
	match id:
		0:
			_tool("select")
			_refresh_inspector()
			for control in inspector.get_children():
				if control is LineEdit:control.grab_focus();control.select_all();break
		1:_duplicate()
		2:_delete()
		3:_group("organization")
		4:_group("rigid")
		5:_separate()
		6:view.fit_view(true)
		7:
			inspector_panel.show()
			if workspace in ["build","fluid"]:_tool("select")
			_refresh_inspector()

func _add_leaf(id: String,parent: TreeItem) -> void:
	var item:=tree.create_item(parent)
	item.set_metadata(0,id)
	tree_items[id]=item

func _add_group(id: String,parent: TreeItem,groups: Dictionary,collapsed: Dictionary) -> void:
	var group: Dictionary=groups[id]
	var item:=tree.create_item(parent)
	item.set_text(0,("▣ " if group.kind=="rigid" else "▸ ")+str(group.name))
	item.set_metadata(0,id)
	item.collapsed=bool(collapsed.get(id,false))
	tree_items[id]=item
	for member in group.members:
		if groups.has(member):_add_group(member,item,groups,collapsed)
		else:_add_leaf(member,item)

func _refresh_inspector() -> void:
	readout=null
	mass_label=null
	attachment_label=null
	material_summary=null
	material_values.clear()
	placement_metrics=null
	placement_values.clear()
	placement_inspector=false
	numeric_fields.clear()
	_clear(inspector)
	if not selected_wire.is_empty():_wire_inspector();return
	if workspace=="rope" and not selected_rope.is_empty():
		_label(inspector,"SELECTED ROPE")
		_button(inspector,"Delete rope",_delete)
	if workspace=="simulate":_simulation_inspector();return
	if workspace in ["build","fluid"] and view.tool=="place":
		placement_inspector=true
		_label(inspector,"PLACEMENT · before construction")
		placement_metrics=VBoxContainer.new()
		inspector.add_child(placement_metrics)
		for key in ["Dimensions","Mass","Estimated cost"]:placement_values[key]=_stat_row(placement_metrics,key,"")
		_update_placement_metrics()
		if view.prototype.is_empty():
			_show_material_details(view.material_id)
		else:
			_label(inspector,str(view.prototype.name)).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			if view.prototype.type=="electrical":
				var entry:=Electrical.entry(view.prototype,_definitions())
				_label(inspector,str(entry.get("rating",""))).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			else:_show_material_details(str(view.prototype.material))
			_label(inspector,"Place to edit component properties.")
		return
	var group_lookup:=P.group_map(blueprint)
	if raw_selection.size()==1 and group_lookup.has(raw_selection[0]):
		var group: Dictionary=group_lookup[raw_selection[0]]
		var group_name:=LineEdit.new()
		group_name.text=group.name;group_name.max_length=80;inspector.add_child(group_name)
		group_name.text_changed.connect(func(value):
			var candidate:=blueprint.duplicate(true)
			for member in candidate.get("groups",[]):
				if member.id==group.id:member.name=value
			_apply(candidate,"group_name",false))
	if selection.is_empty():
		_label(inspector,"Select a component to inspect it.")
		var find_loose:=_button(inspector,"Locate disconnected",func():_selection(P.unanchored(blueprint));view.fit_view(true))
		find_loose.disabled=P.unanchored(blueprint).is_empty()
		if workspace=="wire":_wire_defaults()
		else:_simulation_environment()
		return
	if selection.size()!=1:
		_label(inspector,"%d components selected"%selection.size())
		_label(inspector,"Move, rotate or scale together.")
		if selection.size()==2:
			var joints:=OptionButton.new()
			joints.fit_to_longest_item=false
			joints.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			for kind in (["fluid","fuel_feed","turbine_out","crank","slider","intake_cam","exhaust_cam","fuel_cam","spark","fixed"] if workspace=="fluid" else ["shaft","rotor","hinge","fixed","magnetic","commutator","belt","chain","rope","rope_guide","spring","damper","fluid","fuel_feed","turbine_out","crank","slider","intake_cam","exhaust_cam","fuel_cam","spark"]):joints.add_item(kind.replace("_"," ").capitalize());joints.set_item_metadata(joints.item_count-1,kind)
			joints.tooltip_text="Mount two hooks, then connect Rope, Spring or Damper. For a routed rope, connect its first hook to each pulley using Rope guide, in route order. The first hook sets length, stiffness, damping and force limit. Belt connects pulleys; chain connects compatible sprockets. Fluid connects equal media; fuel feed connects injector to combustion chamber. Slider attaches a cylinder payload."
			inspector.add_child(joints)
			var ordered:=_ordered_joint_selection()
			if ordered.size()==2:
				var names: Dictionary={}
				for part in blueprint.parts:names[part.id]=part.name
				var direction_label:=_label(inspector,str(names.get(ordered[0],"Source"))+" → "+str(names.get(ordered[1],"Target")))
				direction_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				_button(inspector,"Reverse connection direction",func():
					raw_selection=ordered.duplicate();raw_selection.reverse();_refresh_inspector())
			_button(inspector,"Connect selected parts",func():_connect_joint(str(joints.get_item_metadata(joints.selected))))
		if blueprint.parts.filter(func(part):return part.id in selection and part.get("type")=="structural_block").size()==selection.size():_material_selector()
		return
	var part: Dictionary=_selected_part()
	if part.is_empty():return
	var name_edit:=LineEdit.new()
	name_edit.text=part.name
	name_edit.max_length=80
	inspector.add_child(name_edit)
	name_edit.text_changed.connect(func(value):_change_property("name",value))
	var unanchored:=P.unanchored(blueprint)
	attachment_label=_label(inspector,_attachment_text(part,unanchored))
	attachment_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var mass:=Mechanics.mass(part)
	mass_label=_label(inspector,"Mass: "+_quantity(mass*1000.0,"g"))
	var root_inspector:=inspector
	var tabs:=TabContainer.new()
	tabs.name="ComponentInspectorTabs"
	tabs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	root_inspector.add_child(tabs)
	var property_panel:=VBoxContainer.new();property_panel.name="Props";tabs.add_child(property_panel)
	var material_panel:=VBoxContainer.new();material_panel.name="Material";tabs.add_child(material_panel)
	var connection_panel:=VBoxContainer.new();connection_panel.name="Links";tabs.add_child(connection_panel)
	inspector=property_panel
	var transform:=_inspector_section(inspector,"Transform","inspector.transform","move",true)
	var table:=GridContainer.new()
	table.columns=4
	table.add_theme_constant_override("h_separation",4)
	table.add_theme_constant_override("v_separation",5)
	table.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	transform.add_child(table)
	_label(table,"").autowrap_mode=TextServer.AUTOWRAP_OFF
	for axis in 3:
		var axis_label:=_label(table,["X","Y","Z"][axis])
		axis_label.modulate=[Color("f2918e"),Color("82d5ac"),Color("8eb8f3")][axis]
		axis_label.autowrap_mode=TextServer.AUTOWRAP_OFF
		axis_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		axis_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for field in ["position","rotation","dimensions"]:
		var caption:=_label(table,{"position":"Pos mm","rotation":"Rot °","dimensions":"Size mm"}[field])
		caption.theme_type_variation="MutedLabel"
		caption.autowrap_mode=TextServer.AUTOWRAP_OFF
		caption.custom_minimum_size.x=55
		caption.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		for axis in 3:
			var number:=LineEdit.new()
			number.name=field.capitalize()+str(axis)
			number.custom_minimum_size=Vector2(38,28)
			number.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			number.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			number.expand_to_text_length=false
			number.text=_display_number(float(part[field][axis])*(1.0 if field=="rotation" else 1000.0))
			number.tooltip_text="Degrees" if field=="rotation" else "Millimetres"
			number.add_theme_constant_override("minimum_character_width",1)
			table.add_child(number)
			_bind_numeric_commit(number,field+str(axis),func(raw):_numeric_text(field,axis,raw))
			var minimum: float=-360.0 if field=="rotation" else P.MIN_DIMENSION*1000.0 if field=="dimensions" else -P.MAX_POSITION*1000.0
			var maximum: float=360.0 if field=="rotation" else P.MAX_DIMENSION*1000.0 if field=="dimensions" else P.MAX_POSITION*1000.0
			_register_numeric(number,field+str(axis),0.5 if field=="rotation" else 1.0,minimum,maximum)
	_functional_inspector(part)
	inspector=connection_panel
	_connections_inspector(part)
	if connection_panel.get_child_count()==0:_label(connection_panel,"No connections")
	inspector=material_panel
	_subparts_inspector(part)
	if part.get("type")!="electrical":
		_material_selector()
		_show_material_details(str(part.material))
		if part.type=="structural_block":
			material_summary=VBoxContainer.new()
			inspector.add_child(material_summary)
			for key in ["Volume","Surface area","Material cost"]:material_values[key]=_stat_row(material_summary,key,"")
			_update_material_summary(part)
	else:_label(material_panel,"Material set by electrical component design.")
	inspector=root_inspector
	tabs.current_tab=clampi(inspector_tab,0,2)
	tabs.tab_changed.connect(func(index):inspector_tab=index)

func _stat_row(parent: Control,key: String,value: String) -> Label:
	var panel:=PanelContainer.new()
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("142c39")
	style.set_corner_radius_all(4)
	style.content_margin_left=7;style.content_margin_right=7;style.content_margin_top=4;style.content_margin_bottom=4
	panel.add_theme_stylebox_override("panel",style)
	parent.add_child(panel)
	var row:=VBoxContainer.new()
	row.add_theme_constant_override("separation",1)
	panel.add_child(row)
	var label:=_label(row,key)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.theme_type_variation="MutedLabel"
	label.tooltip_text=key
	var result:=_label(row,"N/A" if value=="—" else value)
	result.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	result.tooltip_text=value
	result.add_theme_color_override("font_color",Color("cce9ef") if value!="—" else Color("788e9e"))
	return result

func _inspector_section(parent: Control,title: String,key: String,icon: String,default_open: bool=true) -> VBoxContainer:
	var toggle:=_button(parent,title,func():pass)
	toggle.icon=_glyph(icon)
	toggle.alignment=HORIZONTAL_ALIGNMENT_LEFT
	toggle.toggle_mode=true
	toggle.tooltip_text=title
	toggle.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var details:=VBoxContainer.new()
	details.add_theme_constant_override("separation",5)
	parent.add_child(details)
	toggle.button_pressed=bool(open_categories.get(key,default_open))
	details.visible=toggle.button_pressed
	toggle.text=("▾ " if toggle.button_pressed else "▸ ")+title
	toggle.toggled.connect(func(on):details.visible=on;open_categories[key]=on;toggle.text=("▾ " if on else "▸ ")+title)
	return details

func _section_rows(parent: Control,title: String,rows: Dictionary,key: String,default_open:=true) -> void:
	var details:=_inspector_section(parent,title,key,"structural",default_open)
	for property in rows:
		_compact_stat(details,str(property),str(rows[property]),str(property))

func _compact_stat(parent: Control,name: String,value: String,help: String) -> void:
	var line:=VBoxContainer.new()
	line.add_theme_constant_override("separation",4)
	parent.add_child(line)
	var title_label:=_label(line,name)
	title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title_label.clip_text=false
	title_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	title_label.theme_type_variation="MutedLabel"
	var reading:=_label(line,value)
	reading.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	reading.clip_text=false
	reading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	reading.custom_minimum_size.x=0
	reading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title_label.tooltip_text=help;reading.tooltip_text=help

func _show_material_details(id: String) -> void:
	var info:=M.info(id)
	if info.is_empty():return
	_label(inspector,str(info.name)+" · "+str(info.category)).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var properties:=_inspector_section(inspector,"Simulated material","material.physical","structural",true)
	_compact_stat(properties,"Density",_quantity(float(info.density),"kg/m³"),"Mass per cubic metre; determines mass and inertia.")
	_compact_stat(properties,"Cost","$"+str(info.cost_per_m3)+"/m³","Workshop material price per cubic metre.")
	_compact_stat(properties,"Friction",_display_number(M.friction(id)),"Coefficient of friction; higher means more resistance to sliding.")
	_compact_stat(properties,"Rebound",_display_number(M.restitution(id)),"Approximate fraction of impact speed retained after a hard floor impact.")
	var magnetism:=M.magnetic_profile(id)
	var magnetic:=_inspector_section(properties,"Magnetism","material.magnetic","structural",false)
	_compact_stat(magnetic,"Rel. permeability",_display_number(float(magnetism.permeability)),"Representative low-field permeability; determines induced dipole attraction.")
	if float(magnetism.saturation)>0.0:_compact_stat(magnetic,"Saturation",_quantity(float(magnetism.saturation),"T"),"Limits the induced magnetic moment.")
	if float(magnetism.remanence)>0.0:_compact_stat(magnetic,"Remanence",_quantity(float(magnetism.remanence),"T"),"Permanent field aligned to local Y; rotate the block to reverse its poles.")
	_compact_stat(properties,"Poisson ratio",_display_number(M.poisson_ratio(id)),"Approximate lateral strain response used by the solid-element stiffness matrix.")
	var reference:=M.representative_properties(id)
	if reference.is_empty():return
	properties.tooltip_text="Representative generic-grade properties used by the reduced-order material simulation."
	var help: Dictionary={"Stiffness":"Resistance to elastic bending or stretching.","Tensile strength":"Resistance to being pulled apart.","Crushing strength":"Resistance to compression.","Yield strength":"Stress at which permanent deformation starts.","Conductivity":"How easily current flows.","Resistivity":"How strongly the material resists current.","Heat conduction":"Heat transferred through the material.","Specific heat":"Energy needed to warm one kilogram by one degree.","Temperature limit":"Approximate limit for generic material grades."}
	for category in ["mechanical","electrical","thermal"]:
		var section:=_inspector_section(properties,category.capitalize(),"material."+category,"structural",false)
		for name in reference:
			var item: Dictionary=reference[name]
			if item.category!=category:continue
			_compact_stat(section,str(name),_quantity(float(item.value),str(item.unit)),str(name)+" · "+str(item.source)+"\n"+str(help.get(name,""))+("\nUsed by the beam and 3D solid-element stress, deformation and support-failure models. Generic isotropic small-strain properties." if category=="mechanical" else "\nApproximate bulk model. Wire opposite local X faces for current; heat transfers across attached surfaces in an active electrical simulation."))

func _quantity(value: float,unit: String) -> String:
	return Units.quantity(value,unit)

func _display_number(value: float) -> String:
	return Units.decimal(value)

func _rounded(value: float) -> String:
	return Units.decimal(value)

func _update_material_summary(part: Dictionary) -> void:
	if not is_instance_valid(material_summary):return
	var d:=P.dimensions(part)
	material_values.Volume.text=_quantity(d.x*d.y*d.z,"m³")
	material_values["Surface area"].text=_quantity(2.0*(d.x*d.y+d.y*d.z+d.z*d.x),"m²")
	material_values["Material cost"].text="$"+str(M.price(str(part.material),d))

func _update_placement_metrics() -> void:
	if not is_instance_valid(placement_metrics) or not is_instance_valid(view):return
	var part: Dictionary=view.prototype if not view.prototype.is_empty() else P.block(view.material_id)
	part=P.scaled_part(part,view.placement_multiplier)
	var d:=P.dimensions(part)*1000.0
	var design: Dictionary={"parts":[part]}
	if part.type=="electrical":design.definitions=_definitions()
	placement_values.Dimensions.text=String.num(d.x,2)+" × "+String.num(d.y,2)+" × "+String.num(d.z,2)+" mm"
	placement_values.Mass.text=_quantity(Mechanics.mass(part),"kg")
	placement_values["Estimated cost"].text="$"+str(P.price(design))

func _material_selector(role: String="",parent: Control=null,display_title: String="Change material…",current_id: String="") -> void:
	if parent==null:parent=inspector
	var toggle:=_button(parent,display_title,func():pass)
	toggle.tooltip_text="Choose material"
	toggle.alignment=HORIZONTAL_ALIGNMENT_LEFT
	toggle.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if not current_id.is_empty():
		toggle.icon=_catalogue_icon({"id":"material:"+current_id,"color":M.info(current_id).get("color","8ea2ae")})
	toggle.toggle_mode=true
	var picker:=VBoxContainer.new()
	parent.add_child(picker)
	picker.hide()
	var search:=LineEdit.new()
	search.placeholder_text="Search materials"
	picker.add_child(search)
	var choices:=Tree.new()
	choices.name="MaterialPickerTree"
	choices.hide_root=true
	choices.set_column_clip_content(0,true)
	choices.custom_minimum_size.y=180
	picker.add_child(choices)
	var populate:=func():
		choices.clear()
		var root:=choices.create_item()
		var categories: Dictionary={}
		var needle:=search.text.strip_edges().to_lower()
		var current: Dictionary=view.prototype if placement_inspector else _selected_part()
		var current_material:=str(current.get("material",""))
		if not role.is_empty():
			var details: Dictionary=Subparts.roles(current).get(role,{})
			current_material=Subparts.material(current,role,str(details.get("default",current_material)))
		for id in M.DATA:
			if not role.is_empty() and not Subparts.allowed(role,id):continue
			var info:=M.info(id)
			if not needle.is_empty() and not (str(info.name)+" "+str(info.category)).to_lower().contains(needle):continue
			if not categories.has(info.category):
				categories[info.category]=_tree_folder(choices,root,str(info.category),"material/"+str(info.category),not needle.is_empty() or str(info.category)==str(M.info(current_material).get("category","")))
			var item:=_tree_leaf(choices,categories[info.category],{"id":"material:"+id,"name":str(info.name)+(" · current" if current_material==id else ""),"subcategory":info.category,"color":info.color})
			item.set_metadata(0,id)
			item.set_tooltip_text(0,"%s · %s kg/m³ · $%s/m³"%[info.name,info.density,info.cost_per_m3])
	var choose:=func():
		var item:=choices.get_selected()
		if item==null or not item.get_metadata(0) is String:return
		# Defer rebuilding the inspector until the Tree selection signal returns.
		_apply_material_pick.call_deferred(str(item.get_metadata(0)),role,selection.duplicate(),placement_inspector,picker,toggle)
	choices.item_selected.connect(choose)
	search.text_changed.connect(func(_value):populate.call())
	toggle.toggled.connect(func(on):
		picker.visible=on
		if on:populate.call();search.grab_focus())

func _apply_material_pick(id: String,role: String,expected: Array,placing: bool,picker: Control,toggle: Button) -> void:
	if locked or not is_instance_valid(picker) or picker.is_queued_for_deletion() or expected!=selection or not selected_wire.is_empty() or placing!=placement_inspector:return
	picker.hide()
	toggle.set_pressed_no_signal(false)
	if not role.is_empty():_subpart_change(role,id)
	elif placing:
		if view.prototype.is_empty():view.material_id=id
		else:view.prototype.material=id
		view.refresh_placement_preview();_refresh_inspector()
	else:_change_property("material",id)

func _subparts_inspector(part: Dictionary) -> void:
	if not Subparts.supported(part):return
	var section:=_inspector_section(inspector,"Physical subparts","inspector.subparts","mechanical",true)
	if not Subparts.enabled(part):
		_button(section,"Enable independent subparts",_enable_subparts).tooltip_text="Enable material-specific geometry and mass."
		return
	section.tooltip_text="Mass and cost are derived from each subpart. Zero inertia/moving-mass overrides use geometry."
	var preview: Dictionary=P.scaled_part(part,view.placement_multiplier) if placement_inspector else part
	for role in Subparts.roles(part):
		var info: Dictionary=Subparts.roles(part)[role]
		var current:=Subparts.material(part,role,str(info.default))
		var role_row:=VBoxContainer.new()
		role_row.add_theme_constant_override("separation",2)
		section.add_child(role_row)
		var heading:=HBoxContainer.new()
		role_row.add_child(heading)
		var title:=_label(heading,role.capitalize().replace("_"," "))
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		if not placement_inspector:
			_tool_button(heading,"Isolate "+str(role),"fit",view.focus_subpart.bind(role))
		_material_selector(role,role_row,str(M.info(current).name)+"  ▾",current)
		heading.tooltip_text=Subparts.summary(preview,role)
		if heading.get_child_count()>0:heading.get_child(0).tooltip_text=heading.tooltip_text
	if not placement_inspector:_button(section,"Show whole component",view.focus_subpart.bind(""))
	_stat_row(section,"Subpart mass",_quantity(Subparts.mass(preview),"kg"))
	_stat_row(section,"Raw material cost","$"+str(Subparts.price(preview)))

func _enable_subparts() -> void:
	if locked or workspace=="simulate":return
	if placement_inspector:
		view.prototype=Subparts.enable(view.prototype)
		view.refresh_placement_preview();_update_placement_metrics();_refresh_inspector()
		return
	var candidate:=blueprint.duplicate(true)
	for i in candidate.parts.size():
		if candidate.parts[i].id in selection:candidate.parts[i]=Subparts.enable(candidate.parts[i])
	_apply(candidate,"subparts",true)

func _subpart_change(role: String,id: String) -> void:
	if locked or workspace=="simulate" or not Subparts.allowed(role,id):return
	if placement_inspector:
		var part:=Subparts.enable(view.prototype)
		part.submaterials[role]=id
		var issue:=Mechanics.part_error(part)
		if not issue.is_empty():status.text=issue;return
		view.prototype=part
		view.refresh_placement_preview();_update_placement_metrics();_refresh_inspector()
		return
	var candidate:=blueprint.duplicate(true)
	for i in candidate.parts.size():
		if candidate.parts[i].id not in selection:continue
		var part:=Subparts.enable(candidate.parts[i])
		part.submaterials[role]=id
		candidate.parts[i]=part
	_apply(candidate,"subparts."+role,true)

func _selected_part() -> Dictionary:
	for part in blueprint.parts:
		if part.id in selection:return part
	return {}

## The same controls support click-to-type and relative horizontal dragging.
## Keep an explicit undo transaction for a drag, regardless of its duration.
## Text editing is transactional: the displayed draft can be incomplete
## while the committed geometry stays stable. Mouse scrubbing remains live.
func _bind_numeric_commit(number: LineEdit,key: String,action: Callable) -> void:
	var expected:=selection.duplicate()
	var expected_wire:=selected_wire
	var placing:=placement_inspector
	var finish:=func():
		if field_sync or not is_instance_valid(number) or number.is_queued_for_deletion() or expected!=selection or expected_wire!=selected_wire or placing!=placement_inspector:return
		if not number.get_meta("numeric_pending",false):return
		number.set_meta("numeric_pending",false)
		invalid_fields.erase(key)
		if not number.text.is_valid_float() or not is_finite(float(number.text)):
			_restore_numeric(key,"Invalid number; restored the previous value.")
			return
		field_edit_key=""
		var bounds: Dictionary=numeric_fields.get(key,{})
		var value:=clampf(float(number.text),float(bounds.get("minimum",-1e15)),float(bounds.get("maximum",1e15)))
		action.call(number.text if value==float(number.text) else String.num_scientific(value))
		_sync_numeric_fields("",true)
	number.text_changed.connect(func(raw):
		if field_sync:return
		if numeric_drag.get("active",false) and numeric_drag.get("key","")==key:
			action.call(raw)
			return
		number.set_meta("numeric_pending",true)
		if not raw.is_valid_float() or not is_finite(float(raw)):invalid_fields[key]=true
		else:invalid_fields.erase(key))
	number.text_submitted.connect(func(_raw):finish.call())
	number.focus_exited.connect(finish)

func _cancel_numeric_text() -> bool:
	var focused:=get_viewport().gui_get_focus_owner()
	for key in numeric_fields:
		var number: LineEdit=numeric_fields[key].control
		if number!=focused or not number.get_meta("numeric_pending",false):continue
		number.set_meta("numeric_pending",false)
		_restore_numeric(key,"Numeric edit cancelled")
		return true
	return false

func _register_numeric(number: LineEdit,key: String,step: float,minimum: float,maximum: float,scale: float=1.0) -> void:
	numeric_fields[key]={"control":number,"scale":scale,"minimum":minimum,"maximum":maximum}
	number.tooltip_text+=" · Drag horizontally; Shift for precision; Enter commits text; right click or Esc cancels drag"
	number.gui_input.connect(func(event):_numeric_input(number,key,step,minimum,maximum,event))
	number.focus_exited.connect(func():
		if numeric_drag.get("key","")==key:numeric_drag.clear()
		_sync_numeric_fields(""))

func _field_value(key: String) -> Variant:
	if key.begins_with("wire."):
		for wire in blueprint.get("wires",[]):
			if wire.id!=selected_wire:continue
			if key=="wire.thickness":return float(wire.thickness)*1000.0
			if key.begins_with("wire.point."):
				var fields:=key.split(".")
				if fields.size()==4 and int(fields[2])<wire.points.size():return float(wire.points[int(fields[2])][int(fields[3])])
		return null
	var part: Dictionary=view.prototype if placement_inspector else _selected_part()
	if part.is_empty():return null
	if key.begins_with("functional."):
		var parameter:=key.trim_prefix("functional.")
		if part.type=="electrical":
			var schema:=Electrical.property_schema(part,_definitions())
			return schema.get(parameter,{}).get("value",schema.get(parameter,{}).get("default",null))
		return part.get("parameters",{}).get(parameter,null)
	var field:=key.left(-1)
	if not part.has(field) or not key.right(1).is_valid_int():return null
	var axis:=int(key.right(1))
	return float(part[field][axis])*(1.0 if field=="rotation" else 1000.0)

func _sync_numeric_fields(except_key: String="",force: bool=false) -> void:
	field_sync=true
	for key in numeric_fields:
		if key==except_key and not force:continue
		var control: LineEdit=numeric_fields[key].control
		if not is_instance_valid(control):continue
		if not force and control.get_meta("numeric_pending",false):continue
		var value: Variant=_field_value(key)
		if not (value is float or value is int):continue
		var displayed:=float(value)*float(numeric_fields[key].scale)
		control.text=_display_number(displayed)
	field_sync=false

func _restore_numeric(key: String,message: String) -> void:
	if not numeric_fields.has(key):return
	invalid_fields.erase(key)
	_sync_numeric_fields("",true)
	status.text=message

func _numeric_input(number: LineEdit,key: String,step: float,minimum: float,maximum: float,event: InputEvent) -> void:
	if locked or workspace=="simulate":return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed and numeric_drag.get("active",false):
		number.accept_event()
		_cancel_numeric_drag()
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			if number.get_meta("numeric_pending",false) or event.double_click or not number.text.is_valid_float():numeric_drag.clear();return
			var stored: Variant=_field_value(key)
			var exact: float=float(stored)*float(numeric_fields.get(key,{}).get("scale",1.0)) if stored is float or stored is int else float(number.text)
			numeric_drag={"key":key,"start_x":event.position.x,"value":exact,"active":false}
		elif numeric_drag.get("key","")==key:
			if numeric_drag.get("active",false):
				_sync_numeric_fields("",true)
				number.accept_event()
			numeric_drag.clear()
	elif event is InputEventMouseMotion and numeric_drag.get("key","")==key and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		if not numeric_drag.get("active",false):
			if absf(event.position.x-float(numeric_drag.start_x))<4.0:return
			numeric_drag.active=true
			numeric_drag.before=blueprint.duplicate(true)
			numeric_drag.prototype=view.prototype.duplicate(true)
			numeric_drag.undo=undo.duplicate(true)
			numeric_drag.redo=redo.duplicate(true)
			field_edit_key=""
		numeric_drag.value=clampf(float(numeric_drag.value)+event.relative.x*step*(0.1 if event.shift_pressed else 1.0),minimum,maximum)
		number.text=String.num(float(numeric_drag.value),10)
		number.text_changed.emit(number.text)
		_sync_numeric_fields("",true)
		# A blocked or rounded value is authoritative; avoid accumulating an
		# inaccessible distance behind the obstruction when reversing the drag.
		var stored: Variant=_field_value(key)
		if stored is float or stored is int:numeric_drag.value=float(stored)*float(numeric_fields.get(key,{}).get("scale",1.0))
		number.accept_event()
	elif event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		if _cancel_numeric_drag() or _cancel_numeric_text():number.accept_event()

func _cancel_numeric_drag() -> bool:
	if not numeric_drag.get("active",false):return false
	var restore: Dictionary=numeric_drag.duplicate(true)
	numeric_drag.clear()
	undo.assign(restore.undo);redo.assign(restore.redo)
	field_edit_key=""
	view.prototype=restore.prototype
	_install_blueprint(restore.before,true)
	_update_placement_metrics()
	status.text="Numeric drag cancelled"
	return true

func _numeric_text(field: String,axis: int,raw: String) -> void:
	if locked or field_sync:return
	if not raw.is_valid_float() or not is_finite(float(raw)):
		invalid_fields[field+str(axis)]=true
		status.text="Enter a finite number before saving."
		return
	_number(field,axis,float(raw))
	_sync_numeric_fields("",true)

func _number(field: String,axis: int,raw: float) -> void:
	if locked or field_sync or selection.size()!=1:return
	if not is_finite(raw):
		invalid_fields[field+str(axis)]=true
		_status()
		return
	var candidate:=blueprint.duplicate(true)
	for i in candidate.parts.size():
		var part: Dictionary=candidate.parts[i]
		if part.id!=selection[0]:continue
		if field=="dimensions":
			var dimensions:=P.dimensions(part)
			dimensions[axis]=clampf(raw/1000.0,P.MIN_DIMENSION,P.MAX_DIMENSION)
			candidate.parts[i]=Transforms.preserve_mount(part,P.normalize_dimensions(part,dimensions),blueprint)
		else:part[field][axis]=raw if field=="rotation" else raw/1000.0
	_apply(candidate,field+str(axis),false)

func _change_property(field: String,value: Variant) -> void:
	if locked or field_sync:return
	var candidate:=blueprint.duplicate(true)
	for part in candidate.parts:
		if part.id not in selection:continue
		if field=="material" and part.type=="structural_block" and part.name==M.info(str(part.material)).name:part.name=M.info(str(value)).name
		part[field]=value
	_apply(candidate,"" if field=="material" else field,field=="material")

func _rename(value: String) -> void:
	if locked or field_sync:return
	if value.strip_edges().is_empty():
		invalid_fields["title"]=true
		status.text="Blueprint name cannot be blank."
		return
	var candidate:=blueprint.duplicate(true)
	candidate.name=value.strip_edges()
	_apply(candidate,"title",false,true)

func _commit(candidate: Dictionary) -> void:
	_apply(candidate,"",true)

func _apply(candidate: Dictionary,key: String,rebuild: bool,allow_empty_title:=false) -> void:
	if locked or workspace=="simulate":return
	if candidate==blueprint:
		invalid_fields.erase(key)
		_status()
		return
	var limited_message:=""
	if selection.size()==1 and (key.begins_with("dimensions") or key.begins_with("functional.")):
		candidate=Transforms.reflow_mesh(blueprint,candidate,str(selection[0]),key.begins_with("dimensions"))
		if candidate==blueprint:
			_restore_numeric(key,"Requested gear size cannot preserve its shaft or compatible mesh.");return
	if view.obstruct_enabled and selection.size()==1 and numeric_fields.has(key):
		var limit:=Transforms.inspector_limit(blueprint,candidate,str(selection[0]),key,_definitions())
		candidate=limit.design
		limited_message=str(limit.warning)
		if candidate==blueprint and not limited_message.is_empty():
			_restore_numeric(key,limited_message);return
	candidate=P.move_routes(blueprint,candidate)
	for part in candidate.parts:
		if part.get("type")=="electrical":
			var captured:=Electrical.capture_definitions(str(part.get("parameters",{}).get("catalog_id","")),_definitions())
			if not captured.is_empty():
				if not candidate.has("definitions"):candidate.definitions={}
				for id in captured:
					if candidate.definitions.has(id) and candidate.definitions[id]!=captured[id]:status.text="A custom component revision conflicts with this assembly.";return
					candidate.definitions[id]=captured[id]
	var definitions:=custom_library.duplicate(true)
	definitions.merge(candidate.get("definitions",{}),true)
	var error:=P.transition_error(blueprint.parts,candidate.parts,[],definitions) if view.obstruct_enabled else P.geometry_error(candidate.parts,[],definitions,true)
	if not error.is_empty():
		if not key.is_empty():invalid_fields[key]=true
		status.text=error
		view.set_blueprint(blueprint)
		_restore_numeric(key,error)
		return
	if not allow_empty_title:
		for part in candidate.parts:
			if str(part.name).strip_edges().is_empty():
				if not key.is_empty():invalid_fields[key]=true
				status.text="Component name cannot be blank"
				return
	candidate=P.with_contacts(candidate)
	var group_error:=P.validate(candidate,true) if not candidate.parts.is_empty() else P.group_error(candidate)
	if not group_error.is_empty():
		if not key.is_empty():invalid_fields[key]=true
		status.text=group_error
		view.set_blueprint(blueprint)
		_restore_numeric(key,group_error)
		return
	invalid_fields.erase(key)
	var now:=Time.get_ticks_msec()
	if key.is_empty() or field_edit_key!=key or (now-field_edit_time>750 and not numeric_drag.get("active",false)):
		undo.append(blueprint.duplicate(true))
		if undo.size()>40:undo.pop_front()
	field_edit_key=key
	field_edit_time=now
	redo.clear()
	_install_blueprint(candidate,rebuild)
	_sync_numeric_fields(key,not limited_message.is_empty())
	if not limited_message.is_empty():status.text=limited_message

func _install_blueprint(candidate: Dictionary,rebuild: bool) -> void:
	blueprint=candidate.duplicate(true)
	var ids: Array=blueprint.parts.map(func(part):return part.id)
	ids.append_array(P.group_map(blueprint).keys())
	raw_selection=raw_selection.filter(func(id):return id in ids)
	selection=P.leaves(blueprint,raw_selection) if view.individual_selection else P.expand_rigid(blueprint,raw_selection)
	view.set_blueprint(blueprint)
	view.set_selection(selection)
	_refresh_tree()
	if rebuild:
		invalid_fields.clear()
		field_sync=true
		title_field.text=str(blueprint.name)
		_refresh_inspector()
		field_sync=false
	_status()
	if is_instance_valid(save_state):save_state.text="Unsaved"
	changed.emit(blueprint.duplicate(true))

func _history(is_redo: bool) -> void:
	if locked or workspace=="simulate":return
	view.cancel_action()
	var source:=redo if is_redo else undo
	var target:=undo if is_redo else redo
	if source.is_empty():return
	target.append(blueprint.duplicate(true))
	field_edit_key=""
	_install_blueprint(source.pop_back(),true)

func _delete() -> void:
	if locked or workspace=="simulate":return
	if not selected_rope.is_empty():
		var rope_candidate:=blueprint.duplicate(true)
		rope_candidate.joints=rope_candidate.get("joints",[]).filter(func(j):return not (j.a==selected_rope and j.kind in ["rope","rope_guide"]))
		selected_rope=""
		_commit(rope_candidate)
		return
	if not selected_wire.is_empty():
		var candidate:=blueprint.duplicate(true)
		candidate.wires=candidate.get("wires",[]).filter(func(wire):return wire.id!=selected_wire)
		selected_wire="";view.selected_wire=""
		_commit(candidate)
		return
	if selection.is_empty():return
	_commit(P.remove_parts(blueprint,selection))

func _duplicate() -> void:
	if locked or selection.is_empty():return
	var copies:=P.copied(blueprint,selection,Vector3.ZERO)
	if copies.parts.is_empty():return
	view.begin_duplicate(copies)
	status.text="Move duplicate preview · click to confirm · Esc cancels"

func _attachment_text(part: Dictionary,unanchored: Array) -> String:
	var overlaps: Array=view.overlap_warnings.get(part.id,[])
	if not overlaps.is_empty():return "⚠ Intersects: "+", ".join(overlaps)
	return "⚠ Unanchored" if part.id in unanchored else "Connected"

func _status() -> void:
	if not is_instance_valid(status):return
	if workspace=="simulate":
		status.text="%s · %.3f s · %.2f× · %d components"%["Running" if running else "Paused",float(last_snapshot.get("time",0.0)),simulation_speed,blueprint.parts.size()]
		var warnings: Array=last_snapshot.get("warnings",[])
		if not warnings.is_empty():status.text+=" · "+str(warnings[0])
		return
	var disconnected:=P.unanchored(blueprint)
	var unanchored:=disconnected.size()
	status.text="%s · %d selected · %d components · %d disconnected · %s"%[view.tool.capitalize(),selection.size(),blueprint.parts.size(),unanchored,"%.3f mm snap"%(view.snap_step*1000.0) if view.snap_enabled else "Free placement"]
	if unanchored>0:status.text+=" · Connect before fabrication"
	if selection.size()==1:
		var part:=_selected_part()
		if not part.is_empty():
			if is_instance_valid(mass_label):mass_label.text="Mass: "+_quantity(Mechanics.mass(part)*1000.0,"g")
			if is_instance_valid(material_summary):_update_material_summary(part)
			if is_instance_valid(attachment_label):attachment_label.text=_attachment_text(part,disconnected)
	var warning:=P.geometry_error(blueprint.parts,[],_definitions())
	if not warning.is_empty():status.text+=" · "+warning+" · Resolve before saving/simulating"
	if not invalid_fields.is_empty():status.text+=" · Correct the invalid inspector entry"

func set_locked(on: bool) -> void:
	locked=on
	if is_instance_valid(view):
		view.cancel_action()
		view.locked=on
	if is_instance_valid(title_field):title_field.editable=not on

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not is_instance_valid(view) or locked or workspace=="simulate":return
	if not event is InputEventKey or not event.pressed or event.echo or not event.ctrl_pressed:return
	if event.keycode not in [KEY_Z,KEY_Y]:return
	var focus:=get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:return
	_history(event.keycode==KEY_Y or event.shift_pressed)
	get_viewport().set_input_as_handled()

func handle_key(event: InputEventKey) -> bool:
	if locked:return true
	if event.keycode==KEY_ESCAPE:
		if _cancel_numeric_drag() or _cancel_numeric_text():return true
		if view.cancel_action():return true
		if view.tool!="select":_tool("select");return true
		return false
	if get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit:return false
	if workspace=="simulate":
		if event.keycode==KEY_SPACE:running=not running;_status();return true
		if event.keycode==KEY_F:view.fit_view(not selection.is_empty());return true
		return false
	if event.keycode==KEY_DELETE:_delete();return true
	if event.ctrl_pressed and event.keycode==KEY_Z:_history(event.shift_pressed);return true
	if event.ctrl_pressed and event.keycode==KEY_Y:_history(true);return true
	if event.ctrl_pressed and event.keycode==KEY_D:_duplicate();return true
	if event.keycode in [KEY_V,KEY_P,KEY_G,KEY_S,KEY_R,KEY_W]:
		_tool({KEY_V:"select",KEY_P:"place",KEY_G:"move",KEY_S:"scale",KEY_R:"rotate",KEY_W:"wire"}[event.keycode]);return true
	if event.keycode==KEY_F:view.fit_view(not selection.is_empty());return true
	return false


func _request_save() -> void:
	if locked:return
	if title_field.text.strip_edges().is_empty():
		status.text="Blueprint name cannot be blank."
		return
	if not invalid_fields.is_empty():
		status.text="Correct the invalid inspector entry or select another component to discard it."
		return
	var error:=P.validate(blueprint)
	if not error.is_empty():status.text=error;return
	save_requested.emit()

func _group(kind: String) -> void:
	if locked:return
	var candidate:=P.grouped(blueprint,selection,kind,"Joined structure" if kind=="rigid" else "Assembly")
	if candidate.is_empty():
		status.text="Select at least two ungrouped members; a rigid join needs connected faces."
		return
	var group: Dictionary=candidate.groups.back()
	_commit(candidate)
	if not P.group_map(blueprint).has(group.id):return
	raw_selection=[group.id]
	view.individual_selection=false
	selection=P.expand_rigid(blueprint,raw_selection)
	view.set_selection(selection)
	_refresh_tree();_refresh_inspector();_status()

func _separate() -> void:
	if locked:return
	var candidate:=P.separated(blueprint,raw_selection)
	_commit(candidate)

func _insert(id: String) -> void:
	if locked or not assembly_library.has(id):return
	var source: Dictionary=assembly_library[id]
	if P.validate(source)!="":return
	var source_ids: Array=source.parts.map(func(part):return part.id)
	var low:=P.world_bounds(source.parts[0]).position.x
	for part in source.parts:low=minf(low,P.world_bounds(part).position.x)
	var high:=0.0
	for part in blueprint.parts:high=maxf(high,P.world_bounds(part).end.x)
	var candidate:=P.insert_snapshot(blueprint,source,Vector3(high-low+.01,0,0))
	if candidate.is_empty():status.text="Assembly cannot be inserted: check size, connections and saved component revisions.";return
	var previous_ids: Array=blueprint.parts.map(func(part):return part.id)
	var inserted_ids: Array=candidate.parts.filter(func(part):return part.id not in previous_ids).map(func(part):return part.id)
	var grouped:=P.grouped(candidate,inserted_ids,"assembly",str(source.name))
	if not grouped.is_empty():candidate=grouped
	_commit(candidate)
	var current_ids: Array=blueprint.parts.map(func(part):return part.id)
	if inserted_ids.all(func(part_id):return part_id in current_ids):_selection(inserted_ids)


func _definitions() -> Dictionary:
	var result:=custom_library.duplicate(true)
	result.merge(blueprint.get("definitions",{}),true)
	return result

func _workspace(kind: String) -> void:
	if locked or not is_instance_valid(view):return
	if kind==workspace:
		if kind in ["wire","rope"]:view.set_tool(kind)
		return
	view.cancel_action()
	if workspace=="simulate" and simulation!=null:
		simulation.close();simulation=null;running=false
	if kind=="simulate":
		if not invalid_fields.is_empty():status.text="Correct the invalid entry before simulating.";return
		var candidate:=P.with_contacts(blueprint)
		var error:=P.validate(candidate)
		if not error.is_empty():status.text=error;return
		simulation=Runtime.new()
		error=simulation.configure(candidate,_definitions())
		if not error.is_empty():simulation.close();simulation=null;status.text=error;return
		last_snapshot=simulation.snapshot()
		running=false
		probe_points.clear();view.probe_points.clear()
		probe_button.button_pressed=false
		probe_label.text=""
	var was_fluid:=workspace=="fluid"
	workspace=kind
	view.set_workspace("build" if kind=="fluid" else kind)
	view.set_fluid_mode(kind=="fluid")
	view.set_tool(kind if kind in ["wire","rope"] else "select")
	if kind in ["build","fluid"]:active_buttons[view.tool].button_pressed=true
	workspace_buttons[kind].button_pressed=true
	# Wiring is an editing workspace too: keep history, fit, projection and
	# routing snap controls reachable without switching back to Build.
	# Hide transform-specific controls rather than the whole toolbar.
	construction_bar.visible=kind!="simulate"
	for control in build_only_controls:control.visible=kind in ["build","fluid"]
	placement_bar.hide()
	palette_panel.visible=kind not in ["simulate","rope"]
	hint_label.text={"build":"Drag to move · Rings rotate · Face handles resize · Shift multi-select · Ctrl select part","fluid":"Click OUT then IN to connect a fluid line · Select components for pressure and timing settings","wire":"Click terminals to wire · Click empty space for bends · Drag cable handles to reroute · Escape cancels","rope":"Click first hook, optional pulleys, then final hook · Select rope span to edit or delete · Escape cancels","simulate":"Click switches and inputs to operate · Select to measure · Space pauses · Right-drag orbits"}[kind]
	simulation_bar.visible=kind=="simulate"
	title_field.editable=kind!="simulate"
	save_button.disabled=kind=="simulate"
	selected_wire="";view.selected_wire="";selected_rope=""
	if kind=="simulate":view.set_simulation(last_snapshot)
	if was_fluid or kind=="fluid":_fill_library()
	_refresh_inspector()
	_status()

func _process(delta: float) -> void:
	if workspace=="build" and is_instance_valid(view) and is_instance_valid(hint_label):
		var hint: String={"select":"Drag to move · Rings rotate · Face handles resize · Shift multi-select · Ctrl select part","move":"Drag to move · Axis and plane handles constrain motion","rotate":"Drag to rotate · Rings constrain axis","scale":"Drag to resize · Shift for symmetric scale","place":"Click to place · Escape cancels"}.get(view.tool,"Build components")
		if view.dragging and str(view.handle.get("kind",""))=="move":
			var active:= " · Centered surface snap ACTIVE" if Input.is_key_pressed(KEY_CTRL) else " · Surface snap ACTIVE" if Input.is_key_pressed(KEY_SHIFT) else ""
			hint="Hold Shift: snap to surface · Hold Ctrl: center on surface"+active
		if hint_label.text!=hint:hint_label.text=hint
	if workspace!="simulate" or simulation==null:return
	if running:simulation.advance(minf(delta,.1)*simulation_speed,5000)
	simulation_clock+=delta
	if simulation_clock<.033:return
	simulation_clock=0.0
	last_snapshot=simulation.snapshot()
	view.set_simulation(last_snapshot)
	view.update_audio(last_snapshot.get("audio",{}),running)
	_update_readout()
	_update_probe()
	if is_instance_valid(program_target) and program_target.has_method("set_snapshot"):
		program_target.set_snapshot(last_snapshot.get("measurements",{}).get(program_part_id,{}).get("native_state",{}))
	_status()

func _exit_tree() -> void:
	if simulation!=null:simulation.close();simulation=null

func _reset_simulation() -> void:
	if simulation==null:return
	view.reset_audio()
	running=false
	simulation.reset()
	last_snapshot=simulation.snapshot()
	view.set_simulation(last_snapshot)
	_update_readout();_status()

func _simulation_input(id: String,values: Dictionary) -> void:
	if simulation==null:return
	if simulation.set_input(id,values):
		if values.has("grab_target") or values.has("grab_release"):return
		last_snapshot=simulation.snapshot()
		_update_readout()

func _simulation_environment() -> void:
	_label(inspector,"Simulation environment")
	var fixed:=CheckBox.new()
	fixed.text="Fix base to floor"
	fixed.button_pressed=bool(blueprint.get("simulation",{}).get("fixed",true))
	inspector.add_child(fixed)
	fixed.toggled.connect(func(on):
		var candidate:=blueprint.duplicate(true)
		candidate.simulation=candidate.get("simulation",{}).duplicate()
		candidate.simulation.fixed=on
		_apply(candidate,"simulation.fixed",false))
	var spatial:=CheckBox.new()
	spatial.text="Full 3D body rotation"
	spatial.tooltip_text="Allow free assemblies to tip, roll and tumble. Upright mode retains the lightweight chassis solver."
	spatial.button_pressed=bool(blueprint.get("simulation",{}).get("spatial",false))
	inspector.add_child(spatial)
	spatial.toggled.connect(func(on):
		var candidate:=blueprint.duplicate(true)
		candidate.simulation=candidate.get("simulation",{}).duplicate()
		candidate.simulation.spatial=on
		_apply(candidate,"simulation.spatial",false))
	_physics_toggle("Physical electrical cables","physical_cables","Enable cable tension, stretching and mechanical open-circuit failure between separate bodies.")
	_physics_toggle("Compressible / orifice flow","advanced_flow","Use compressible gas flow with choking, enthalpy transport and pressure-dependent liquid restrictions.")
	_physics_toggle("Colliding ropes and cables","strand_physics","Simulate sag, mass, tension and bounded strand collision. Guided pulley routes retain their exact analytic solver.")
	_physics_toggle("Progressive material failure","fracture_physics","Enable cyclic fatigue, progressive support failure and impact fracture of isolated brittle blocks.")
	_physics_toggle("Species thermochemistry","advanced_combustion","Track combustion products, gas mass, temperature-dependent heat capacity and enthalpy.")
	_physics_toggle("Coupled magnetic fields","advanced_magnetics","Iterated magnetic material response and reciprocal multi-winding induction in the electrical solver.")
	_physics_toggle("Compliant gear teeth","gear_physics","Simulate backlash, material stiffness, tooth stress, fatigue and overload. Worm constraints stay ideal.")

func _physics_toggle(label: String,key: String,description: String) -> void:
	var toggle:=CheckBox.new()
	toggle.text=label
	toggle.tooltip_text=description
	toggle.button_pressed=bool(blueprint.get("simulation",{}).get(key,false))
	inspector.add_child(toggle)
	toggle.toggled.connect(func(on):
		var candidate:=blueprint.duplicate(true)
		candidate.simulation=candidate.get("simulation",{}).duplicate()
		candidate.simulation[key]=on
		_apply(candidate,"simulation."+key,false))


func _functional_inspector(part: Dictionary) -> void:
	if part.get("type")=="structural_block":return
	var schema: Array=[]
	if part.get("type")=="electrical":
		var fields: Dictionary=Electrical.property_schema(part,_definitions())
		for key in fields:
			var field: Dictionary=fields[key].duplicate(true)
			field.key=key
			schema.append(field)
	else:schema=Mechanics.schema(part)
	if schema.is_empty():return
	if str(part.get("type","")) in ["spur_gear","helical_gear","bevel_gear","worm_wheel","internal_gear"]:
		var derived:=_label(inspector,"Pitch Ø "+_display_number(Mechanics.pitch_radius(part)*2000.0)+" mm · outer Ø "+_display_number(float(part.dimensions[0])*1000.0)+" mm")
		derived.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;derived.theme_type_variation="MutedLabel"
		_rotational_support(part)
		if int(part.parameters.get("teeth",24))<17:
			_label(inspector,"⚠ Low tooth count: conventional involute teeth may undercut. Educational mesh only.").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if part.type in Mechanics.WHEELS or part.type in ["crankshaft","fluid_turbine"]:_rotational_support(part)
	var groups: Dictionary={}
	var advanced_keys: Array=["friction","damping","inertia","load_torque","load_force","efficiency","gain","max_current","off_resistance","saturation","permeability","spring","mass"]
	var gear_keys: Array=["teeth","module","pressure_angle","helix_angle","handedness","cone_angle","starts","pitch_diameter","face_width","bore"]
	var geometry_keys: Array=["length","radius","shaft_radius","shaft_length","height","stroke","travel","gap","area"]
	var electrical_keys: Array=["resistance","inductance","kt","ke","voltage","turns","pole_pairs","field_tesla","segments","phase","duty"]
	for group in ["Geometry","Gear geometry","Electrical properties","Mechanical properties","Advanced simulation"]:
		var entries: Array=[]
		for field in schema:
			var key:=str(field.key)
			var category: String="Electrical properties" if part.type=="electrical" else "Advanced simulation" if key in advanced_keys else "Gear geometry" if key in gear_keys and part.type in Mechanics.GEARS else "Geometry" if key in geometry_keys or key=="bore" else "Electrical properties" if key in electrical_keys else "Mechanical properties"
			if category==group:entries.append(field)
		if entries.is_empty():continue
		var icon: String="electrical" if group=="Electrical properties" else "mechanical" if group=="Mechanical properties" else "spur gears" if group=="Gear geometry" else "scale" if group=="Geometry" else "other"
		var section:=_inspector_section(inspector,group,"functional."+group,icon,group!="Advanced simulation")
		for field in entries:groups[field.key]=section
	for field in schema:
		var row:=HBoxContainer.new()
		row.add_theme_constant_override("separation",4)
		groups[field.key].add_child(row)
		var label:=_label(row,str(field.get("label",field.key)))
		label.theme_type_variation="MutedLabel"
		label.autowrap_mode=TextServer.AUTOWRAP_OFF
		label.clip_text=true
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		label.tooltip_text=str(field.get("label",field.key))

		var current: Variant=part.get("parameters",{}).get(field.key,field.get("value",field.get("default",0.0)))
		if field.get("type")=="bool":
			var check:=CheckBox.new();check.button_pressed=bool(current);row.add_child(check)
			check.toggled.connect(func(value):_functional_change(str(field.key),value))
		elif field.has("options"):
			var options:=OptionButton.new();options.fit_to_longest_item=false;options.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;options.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(options)
			for option in field.options:
				var option_label:=str(option)
				if field.key=="color":option_label=option_label.trim_prefix("led_").capitalize() if option_label!="led" else "Red"
				options.add_item(option_label);options.set_item_metadata(options.item_count-1,option)
				if current==option:options.select(options.item_count-1)
			options.item_selected.connect(func(index):_functional_change(str(field.key),options.get_item_metadata(index)))
		else:
			var number:=LineEdit.new()
			number.custom_minimum_size=Vector2(64,26);number.add_theme_constant_override("minimum_character_width",1)
			number.size_flags_horizontal=Control.SIZE_SHRINK_END
			number.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			var unit:=str(field.get("unit",""))
			var multiplier:=1000.0 if unit=="m" else 1.0
			number.text=_display_number(float(current)*multiplier)
			var minimum:=float(field.get("minimum",field.get("min",-1e15)))*multiplier
			if field.key=="link_length" and part.type=="attachment_hook":
				var route:=Mechanics.RopeRoute.blueprint_route(blueprint,str(part.id))
				if not route.is_empty():
					minimum=maxf(minimum,float(route.length)*multiplier)
					number.text=_display_number(maxf(float(current)*multiplier,minimum))
			var maximum:=float(field.get("maximum",field.get("max",1e15)))*multiplier
			number.tooltip_text=("mm" if unit=="m" else unit)+" · "+str(minimum)+" … "+str(maximum)
			row.add_child(number)
			if not unit.is_empty():
				var unit_label:=_label(row,"mm" if unit=="m" else unit)
				unit_label.autowrap_mode=TextServer.AUTOWRAP_OFF
				unit_label.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			_bind_numeric_commit(number,"functional."+str(field.key),func(raw):
				if field_sync:return
				if not raw.is_valid_float() or not is_finite(float(raw)):
					invalid_fields["functional."+str(field.key)]=true;status.text="Enter a finite functional value";return
				var value:=float(raw)/multiplier
				if field.get("type")=="int" or str(field.key) in ["steps","primary_turns","secondary_turns"]:value=roundf(value)
				_functional_change(str(field.key),value))
			_register_numeric(number,"functional."+str(field.key),maxf(float(field.get("step",maxf(absf(float(current))*.01,1e-10)))*multiplier,1e-12),minimum,maximum,multiplier)
	if part.get("type")=="electrical":
		var catalog_id:=str(part.get("parameters",{}).get("catalog_id",""))
		var entry:=Electrical.entry(part,_definitions())
		if not placement_inspector and str(entry.get("kind","")) in ["controller","native_controller"]:
			_button(inspector,"⌨ Firmware studio",_open_program.bind(part.id))
		inspector.tooltip_text="Catalogue identity: "+catalog_id

func _functional_change(key: String,value: Variant) -> void:
	if locked or workspace=="simulate":return
	if placement_inspector:return
	if selection.size()!=1:return
	var candidate:=blueprint.duplicate(true)
	for i in candidate.parts.size():
		var part: Dictionary=candidate.parts[i]
		if part.id!=selection[0]:continue
		if part.get("type")=="electrical":
			var configured:=Electrical.configure_property(part,key,value,_definitions())
			if not configured.get("ok",false):_restore_numeric("functional."+key,str(configured.get("error","Invalid value")));return
			candidate.parts[i]=configured.part
		else:
			if not part.has("parameters"):part.parameters={}
			if key=="link_length" and part.type=="attachment_hook":
				var route:=Mechanics.RopeRoute.blueprint_route(candidate,str(part.id))
				if not route.is_empty():value=maxf(float(value),float(route.length))
			part.parameters[key]=value
			candidate.parts[i]=Transforms.preserve_mount(blueprint.parts[i],Mechanics.normalize(part),blueprint)
	_apply(candidate,"functional."+key,false)

func _rotational_support(part: Dictionary) -> void:
	var panel:=_inspector_section(inspector,"Rotational support","functional.rotational_support","spur gears",true)
	_button(panel,"Create shaft & bearing below",func():_create_rotational_support(str(part.id)))
	var shafts:=OptionButton.new()
	shafts.fit_to_longest_item=false
	shafts.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	for target in blueprint.parts:
		if target.id!=part.id and target.type in ["shaft","hinge","dc_motor","servo","generator","fluid_turbine"]:
			shafts.add_item(str(target.name)+" · "+str(target.id).right(5))
			shafts.set_item_metadata(shafts.item_count-1,target.id)
	if shafts.item_count>0:
		panel.add_child(shafts)
		_button(panel,"Center on shaft",func():_mount_gear(str(part.id),str(shafts.get_item_metadata(shafts.selected))))
	else:shafts.free()
	var gears:=OptionButton.new()
	gears.fit_to_longest_item=false
	gears.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	for target in blueprint.parts:
		if target.id==part.id or target.type not in Mechanics.GEARS:continue
		gears.add_item(str(target.name)+" · "+str(target.id).right(5))
		gears.set_item_metadata(gears.item_count-1,target.id)
	if gears.item_count>0:
		panel.add_child(gears)
		_button(panel,"Match teeth & mesh",func():_mesh_gear(str(part.id),str(gears.get_item_metadata(gears.selected))))
	else:gears.free()

func _mesh_gear(id: String,target_id: String) -> void:
	var candidate:=blueprint.duplicate(true)
	var source: Dictionary={}
	var target: Dictionary={}
	for part in candidate.parts:
		if part.id==id:source=part
		elif part.id==target_id:target=part
	if source.is_empty() or target.is_empty():return
	var matched:=Mechanics.match_gear(source,target)
	if matched.is_empty():status.text="These gear types or dimensions cannot be matched.";return
	var aligned:=Mechanics.snap_to(matched,target)
	if Mechanics.engagement(aligned,target).is_empty():status.text="Cannot mesh: check gear type, axis and tooth spacing.";return
	var support:=Transforms._gear_support(blueprint,id)
	if Transforms._gear_pinned(source,blueprint,support):status.text="Move the other gear; this gear is mounted to a fixed shaft.";return
	var delta:=P.center(aligned)-P.center(source)
	for i in candidate.parts.size():
		var member: Dictionary=candidate.parts[i]
		if member.id==id:candidate.parts[i]=aligned
		elif member.id in support:member.position=P.encode(P.center(member)+delta)
	_apply(candidate,"",true)

func _create_rotational_support(id: String) -> void:
	var candidate:=blueprint.duplicate(true)
	var gear: Dictionary={}
	for part in candidate.parts:
		if part.id==id:gear=part;break
	if gear.is_empty() or not gear.parameters.has("bore"):return
	var bore:=float(gear.parameters.bore)
	if bore<.0001:status.text="Set a positive bore radius before creating support.";return
	var axis:=Mechanics.axis(gear)
	var bottom:=P.center(gear)-axis*P.dimensions(gear).y*.5
	var excluded: Array=[id]
	for part in candidate.parts:
		if part.type in Mechanics.GEARS:excluded.append(part.id)
	var hit:=P.ray_hit(bottom-axis*.00001,-axis,candidate.parts,excluded)
	if hit.is_empty() or Vector3(hit.normal).dot(axis)<.999:
		status.text="No aligned mounting surface below the gear. Place a base or use Center on shaft.";return
	var surface: Vector3=hit.point
	var gap: float=(bottom-surface).dot(axis)
	if gap<.0004:status.text="Leave room for a bearing below the gear.";return
	var height:=minf(gap*.65,maxf(.002,bore*2.0))
	var shaft_length:=gap+P.dimensions(gear).y
	var shaft:=Mechanics.component("shaft",surface+axis*shaft_length*.5)
	shaft.rotation=gear.rotation.duplicate()
	shaft.parameters.radius=bore*.99
	shaft.parameters.length=shaft_length
	shaft=Mechanics.normalize(shaft)
	var bearing:=Mechanics.component("bearing",surface+axis*height*.5)
	bearing.rotation=gear.rotation.duplicate()
	bearing.parameters.bore=bore
	bearing.parameters.radius=bore*1.5
	bearing.parameters.length=height
	bearing=Mechanics.normalize(bearing)
	candidate.parts.append_array([shaft,bearing])
	var issue:=P.geometry_error(candidate.parts,[shaft.id,bearing.id],_definitions())
	if not issue.is_empty():status.text="Cannot add support: "+issue;return
	var grouped:=P.grouped(P.with_contacts(candidate),[gear.id,shaft.id,bearing.id],"assembly","Rotational support")
	_apply(grouped if not grouped.is_empty() else candidate,"",true)

func _mount_gear(id: String,target_id: String) -> void:
	var candidate:=blueprint.duplicate(true)
	var target: Dictionary={}
	var index: int=-1
	for i in candidate.parts.size():
		if candidate.parts[i].id==target_id:target=candidate.parts[i]
		if candidate.parts[i].id==id:index=i
	if index<0 or target.is_empty():return
	var next:=Mechanics.fit_bore_to_shaft(candidate.parts[index],target)
	if next.is_empty():status.text="The shaft cannot fit inside this gear.";return
	candidate.parts[index]=next
	_apply(candidate,"",true)

func _connections_inspector(part: Dictionary) -> void:
	var wires: Array=blueprint.get("wires",[]).filter(func(wire):return wire.a.part==part.id or wire.b.part==part.id)
	var joints: Array=blueprint.get("joints",[]).filter(func(joint):return joint.a==part.id or joint.b==part.id)
	var automatic: Array=Mechanics.inferred_attachments(blueprint).filter(func(joint):return joint.a==part.id or joint.b==part.id)
	var graph:=Mechanics.connections(blueprint.parts,blueprint.get("joints",[]))
	var edges: Array=graph.get("edges",[]).filter(func(edge):return edge.get("a")==part.id or edge.get("b")==part.id)
	if part.type in Mechanics.GEARS:
		var meshed:=edges.filter(func(edge):return edge.kind in ["gear","internal","worm","bevel","face","rack"])
		_label(inspector,"Gear mesh: "+("Engaged (%d)"%meshed.size() if not meshed.is_empty() else "Not engaged")).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		for message in graph.get("diagnostics",[]):
			if str(part.name) in str(message):_label(inspector,str(message)).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if wires.is_empty() and joints.is_empty() and edges.is_empty() and automatic.is_empty():return
	_label(inspector,"Connections")
	for joint in automatic:
		_label(inspector,"Automatic "+str(joint.kind)+" · "+("driving payload" if joint.a==part.id else "follows moving part")).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for wire in wires:
		var pin:=str(wire.a.pin if wire.a.part==part.id else wire.b.pin)
		_button(inspector,"⌁ "+pin+" · cable "+str(wire.id).right(4),_select_wire.bind(wire.id))
	for joint in joints:
		var row:=HBoxContainer.new();inspector.add_child(row)
		_label(row,str(joint.kind).capitalize()+" joint").size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_button(row,"×",_disconnect_joint.bind(joint))
	for edge in edges:
		var label:=_label(inspector,"↻ "+str(edge.get("kind","engaged"))+" · ratio "+str(edge.get("ratio",1.0)))
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _ordered_joint_selection() -> Array:
	var ordered: Array=[]
	for raw in raw_selection:
		for id in P.leaves(blueprint,[raw]):
			if id in selection and id not in ordered:ordered.append(id)
	for id in selection:
		if id not in ordered:ordered.append(id)
	return ordered

func _connect_joint(kind: String) -> void:
	if selection.size()!=2:return
	var candidate:=blueprint.duplicate(true)
	if not candidate.has("joints"):candidate.joints=[]
	var ordered:=_ordered_joint_selection()
	if ordered.size()!=2:return
	var lookup: Dictionary={}
	for part in candidate.parts:lookup[part.id]=part
	var first: Dictionary=lookup[ordered[0]];var second: Dictionary=lookup[ordered[1]]
	# A typed source is unambiguous regardless of the selection order.
	if (kind in ["crank","intake_cam","exhaust_cam","fuel_cam","spark"] and second.type=="crankshaft" and first.type!="crankshaft") or (kind=="turbine_out" and second.type=="fluid_turbine" and first.type!="fluid_turbine") or (kind=="fuel_feed" and second.type=="fuel_injector" and first.type!="fuel_injector") or (kind=="rope_guide" and second.type=="attachment_hook" and first.type=="pulley") or (kind=="slider" and second.type in Mechanics.CYLINDERS and first.type not in Mechanics.CYLINDERS) or (kind=="magnetic" and second.type=="coil" and first.type!="coil") or (kind in ["rotor","hinge","fixed"] and first.type=="attachment_hook" and second.type!="attachment_hook"):
		ordered.reverse()
	if kind=="crank":
		var crank: Dictionary={};var cylinder: Dictionary={};var cylinder_index:=-1
		for i in candidate.parts.size():
			if candidate.parts[i].id==ordered[0]:crank=candidate.parts[i]
			if candidate.parts[i].id==ordered[1]:cylinder=candidate.parts[i];cylinder_index=i
		if crank.get("type")!="crankshaft" or cylinder.get("type") not in Mechanics.CYLINDERS:
			status.text="Select a crankshaft first, then a pressure cylinder";return
		candidate.parts[cylinder_index]=Mechanics.align_crank(crank,cylinder)
	candidate.joints.append({"a":ordered[0],"b":ordered[1],"kind":kind})
	_apply(candidate,"",true)

func _disconnect_joint(joint: Dictionary) -> void:
	var candidate:=blueprint.duplicate(true)
	candidate.joints=candidate.get("joints",[]).filter(func(value):return value!=joint)
	P.prune_rope_guides(candidate)
	_apply(candidate,"",true)

func _select_wire(id: String) -> void:
	if workspace!="simulate" and workspace!="wire":_workspace("wire")
	selected_wire=id
	raw_selection=[];selection=[]
	view.set_selection([]);view.selected_wire=id
	view._sync_wires(view._display_parts())
	view.overlay.queue_redraw()
	_refresh_tree();_refresh_inspector();_status()

func _wire_inspector() -> void:
	var selected: Dictionary={}
	for wire in blueprint.get("wires",[]):
		if wire.id==selected_wire:selected=wire
	if selected.is_empty():selected_wire="";return
	_label(inspector,"Electrical cable")
	if workspace=="simulate":
		readout=_label(inspector,"")
		readout.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		_update_readout()
		return
	var label:=_label(inspector,str(selected.a.pin)+" → "+str(selected.b.pin))
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var colors:=HFlowContainer.new();inspector.add_child(colors)
	for color in ["e86161","252b35","49cdb8","f1c765","66a4eb","dddddd"]:
		var button:=_button(colors,"●",_wire_property.bind("color",color))
		button.modulate=Color(color);button.tooltip_text="Cable color"
	_label(inspector,"Cable diameter · mm")
	var thickness:=LineEdit.new()
	thickness.text=String.num(float(selected.get("thickness",.002))*1000.0,4)
	inspector.add_child(thickness)
	_bind_numeric_commit(thickness,"wire.thickness",func(raw):_wire_property("thickness",float(raw)*.001))
	_register_numeric(thickness,"wire.thickness",.05,.1,50.0)
	_label(inspector,"Route points · metres")
	for i in selected.get("points",[]).size():
		var row:=HBoxContainer.new();inspector.add_child(row)
		for axis in 3:
			var number:=LineEdit.new();number.text=String.num(float(selected.points[i][axis]),4)
			number.custom_minimum_size.x=34;number.add_theme_constant_override("minimum_character_width",1)
			number.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(number)
			var key: String="wire.point.%d.%d"%[i,axis]
			_bind_numeric_commit(number,key,func(raw):_wire_point(i,axis,float(raw)))
			_register_numeric(number,key,.001,-100.0,100.0)
		_button(row,"×",_remove_wire_point.bind(i)).custom_minimum_size.x=24
	var hint:=_label(inspector,"Double-click a cable to add a bend. Drag a square to reroute. Crossings remain separate; connect to the same terminal to make a junction.")
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;hint.theme_type_variation="MutedLabel"
	_button(inspector,"Delete cable",_delete)

func _wire_property(key: String,value: Variant) -> void:
	var candidate:=blueprint.duplicate(true)
	for wire in candidate.get("wires",[]):
		if wire.id==selected_wire:wire[key]=value
	_apply(candidate,"wire."+key,false)

func _wire_point(index: int,axis: int,value: float) -> void:
	var candidate:=blueprint.duplicate(true)
	for wire in candidate.get("wires",[]):
		if wire.id==selected_wire and index<wire.points.size():wire.points[index][axis]=value
	_apply(candidate,"wire.point.%d.%d"%[index,axis],false)

func _remove_wire_point(index: int) -> void:
	var candidate:=blueprint.duplicate(true)
	for wire in candidate.get("wires",[]):
		if wire.id==selected_wire and index<wire.points.size():wire.points.remove_at(index)
	_apply(candidate,"",true)

func _simulation_inspector() -> void:
	if selection.is_empty():
		_label(inspector,"Select a component to measure.")
		var hint:=_label(inspector,"Operate switches and pushbuttons directly in the viewport. Space pauses or resumes. Reset restores the construction state.")
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		return
	var part:=_selected_part()
	_label(inspector,str(part.get("name","Component")))
	readout=_label(inspector,"")
	readout.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_update_readout()
	var schema:=Electrical.input_schema(part,_definitions())
	var input_record: Dictionary=last_snapshot.get("inputs",{}).get(part.id,{})
	_input_controls(inspector,part.id,input_record.get("schema",schema),input_record)
	if part.get("type","")=="physical_input":
		_label(inspector,"Maximum grab force (N)")
		var limit:=SpinBox.new()
		limit.min_value=.01;limit.max_value=10000.0;limit.step=.01
		limit.value=float(last_snapshot.get("measurements",{}).get(part.id,{}).get("max_force",part.parameters.max_force))
		limit.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		inspector.add_child(limit)
		var part_id:=str(part.id)
		limit.value_changed.connect(func(value):_simulation_input(part_id,{"max_force":value}))
	if str(part.get("type","")) in Mechanics.ROTARY:
		preload("res://scripts/campus/facilities/circuit_studio/precision_input_controls.gd").rotary(inspector,part.id,_simulation_input)
	var entry:=Electrical.entry(part,_definitions())
	if str(entry.get("kind","")) in ["controller","native_controller"]:_button(inspector,"⌨ Firmware and debugger",_open_program.bind(part.id))
	for id in last_snapshot.get("inputs",{}):
		if str(id)==str(part.id):continue
		var record: Dictionary=last_snapshot.inputs[id]
		if not str(id).contains(str(part.id)+"/"):continue
		_label(inspector,str(record.get("name","PCB input")))
		_input_controls(inspector,str(id),record.get("schema",record),record)

func _input_controls(parent: Control,id: String,schema: Dictionary,record: Dictionary) -> void:
	preload("res://scripts/campus/facilities/circuit_studio/precision_input_controls.gd").build(parent,id,schema,record,_simulation_input)


func _update_readout() -> void:
	if not is_instance_valid(readout):return
	if not selected_wire.is_empty():
		var cable: Dictionary=last_snapshot.get("wire_measurements",{}).get(selected_wire,{})
		if cable.is_empty():readout.text="No cable measurements";return
		var current:=_quantity(float(cable.get("current",0.0)),"A") if cable.get("current_valid",false) else "Unavailable"
		readout.text="Current: "+current+"\nEstimated continuous rating: "+" "+_quantity(float(cable.get("rated_current",0.0)),"A")+"\nEstimated temperature: "+String.num(float(cable.get("temperature",20.0)),1)+" °C\nCondition: "+String.num(float(cable.get("health",1.0))*100.0,1)+"%"
		if cable.has("tension"):readout.text+="\nTension: "+_quantity(float(cable.tension),"N")+"\nStrain: "+_display_number(float(cable.get("strain",0.0))*100.0)+"%"
		if not str(cable.get("warning","")).is_empty():readout.text+="\n⚠ "+str(cable.warning)
		return
	if selection.is_empty():return
	var values: Dictionary=last_snapshot.get("measurements",{}).get(selection[0],{})
	var lines: PackedStringArray=[]
	var source: Dictionary=last_snapshot.get("inputs",{}).get(selection[0],{}).get("state",{})
	if source.has("source_voltage"):lines.append("Output setting: "+_quantity(float(source.source_voltage),"V"))
	var units: Dictionary={"voltage":"V","current":"A","power":"W","rpm":"RPM","torque":"N·m","angle_degrees":"°","angle":"rad","displacement":"m","force":"N","emf":"V","back_emf":"V","ratio":"","field_tesla":"T","magnetic_force":"N","external_field":"T","external_emf":"V","stress_pa":"Pa","strain":"","deflection":"m","structural_health":"%","mass":"kg","brightness":"%","health":"%","temperature":"°C"}
	var labels: Dictionary={"rpm":"Speed","torque":"Local drive torque","emf":"Back EMF","back_emf":"Back EMF","angle_degrees":"Position","angle":"Position","field_tesla":"Magnetic field","magnetic_force":"Magnetic force","external_field":"External field","external_emf":"Induced voltage","stress_pa":"Structural stress","strain":"Axial strain","deflection":"Beam deflection","structural_health":"Structural condition","ratio":"Transmission ratio","brightness":"Brightness","temperature":"Estimated temperature","health":"Condition"}
	var part:=_selected_part()
	var mechanical: bool=str(part.get("type","")) not in ["electrical","structural_block"]
	if values.has("fatigue_damage"):lines.append("Fatigue damage: "+_display_number(float(values.fatigue_damage)*100.0)+"% · "+_display_number(float(values.get("fatigue_cycles",0.0)))+" equivalent cycles")
	if values.has("link_force"):lines.append("Flexible link force: "+_quantity(float(values.link_force),"N"))
	if values.has("link_length"):lines.append("Link length: "+_quantity(float(values.link_length),"m"))
	if values.has("link_rest_length"):lines.append("Unstretched length: "+_quantity(float(values.link_rest_length),"m"))
	if values.get("link_broken",false):lines.append("⚠ Flexible link failed under load")
	if values.has("rope_torque"):
		lines.append("Rope traction: "+_quantity(float(values.rope_traction_force),"N")+" · "+_quantity(float(values.rope_torque),"N·m"))
		lines.append("Span tensions: "+_quantity(float(values.rope_tension_low),"N")+" / "+_quantity(float(values.rope_tension_high),"N"))
		lines.append("Rope slip: "+_quantity(float(values.rope_slip_speed),"m/s")+" · Loss: "+_quantity(float(values.rope_friction_loss),"W"))
	if values.has("friction_normal"):
		lines.append("Contact: "+str(values.get("friction_surface","Workshop floor"))+" · "+str(values.get("friction_state","Resting")))
		lines.append("Static / kinetic friction: %.3f / %.3f"%[float(values.friction_static),float(values.friction_kinetic)])
		lines.append("Normal force: "+_quantity(float(values.friction_normal),"N"))
		lines.append("Friction force: "+_quantity(float(values.friction_force),"N"))
		lines.append("Applied assembly force: "+_quantity(float(values.get("applied_force",0.0)),"N"))
		lines.append("Sliding speed: "+_quantity(float(values.friction_speed),"m/s"))
	if values.has("guide_status"):
		lines.append("Sliding guide: "+str(values.guide_status))
		lines.append("Position: "+_quantity(float(values.guide_position),"m")+" · Speed: "+_quantity(float(values.guide_speed),"m/s"))
		lines.append("Reaction: "+_quantity(float(values.guide_force),"N")+" / "+_quantity(float(values.guide_rating),"N"))
		lines.append("Reaction moment: "+_quantity(float(values.guide_moment),"N·m"))
	if values.has("flex_drive_status"):
		lines.append("Drive condition: "+str(values.flex_drive_status))
		lines.append("Traction force: "+_quantity(float(values.flex_drive_force),"N")+" / "+_quantity(float(values.flex_drive_limit),"N"))
		lines.append("Belt slip speed: "+_quantity(float(values.slip_speed),"m/s"))
		lines.append("Sliding loss: "+_quantity(float(values.slip_loss_power),"W"))
	if str(part.get("type","")) in Mechanics.ROTARY:
		if values.has("available_torque"):
			lines.append("Estimated available torque: "+_quantity(absf(float(values.available_torque)),"N·m"))
			lines.append("Estimated available shaft power: "+_quantity(absf(float(values.available_torque)*float(values.get("omega",0.0))),"W"))
		if values.has("load"):
			lines.append("Resisting torque: "+_quantity(float(values.load),"N·m"))
			lines.append("Resisting-load power: "+_quantity(absf(float(values.load)*float(values.get("omega",0.0))),"W"))
		if values.has("torque"):lines.append("Local drive power: "+_quantity(float(values.torque)*float(values.get("omega",0.0)),"W"))
	if values.has("gear_status"):
		lines.append("Tooth contact: "+str(values.gear_status))
		for field in [["tooth_force","Tangential tooth force","N"],["tooth_stress","Estimated tooth stress","Pa"],["tooth_deflection","Flank displacement","m"],["gear_contact_effort","Contact effort","N" if part.type=="rack" else "N·m"],["gear_contact_power","Contact power","W"],["gear_loss_power","Contact damping loss","W"]]:
			lines.append(str(field[1])+": "+_quantity(float(values.get(field[0],0.0)),str(field[2])))
		lines.append("Tooth damage: "+_display_number(float(values.get("tooth_wear",0.0))*100.0)+"%")
	if values.has("transmission_estimated"):
		for field in [["transmitted_torque","Modeled transmitted effort","N" if part.type=="rack" else "N·m"],["mechanical_input_power","Mechanical input","W"],["mechanical_output_power","Mechanical output","W"],["mesh_loss_power","Mesh loss","W"],["friction_loss_power","Bearing / drag loss","W"],["kinetic_power","Inertia energy rate","W"],["train_loss_power","Train modeled losses","W"]]:
			if values.has(field[0]):lines.append(str(field[1])+": "+_quantity(float(values[field[0]]),str(field[2])))
		if values.has("path_efficiency"):lines.append("Path efficiency: "+_display_number(float(values.path_efficiency)*100.0)+"%")
		if values.has("useful_efficiency"):lines.append("Useful output / drive: "+_display_number(float(values.useful_efficiency)*100.0)+"%")
		if values.get("stalled",false):lines.append("⚠ Drive stalled under load or a constraint")
	if part.type in Mechanics.FLUID_TYPES:
		if values.has("cycle_stage"):lines.append("Engine phase: "+str(values.cycle_stage)+" · "+_display_number(float(values.get("cycle_angle",0.0)))+"°")
		if values.has("effective_opening"):lines.append("Actual valve opening: "+_display_number(float(values.effective_opening)*100.0)+"%")
		if values.has("ignitions"):lines.append("Ignition events: "+str(values.ignitions))
		if values.has("seal_health"):lines.append("Seal integrity: "+_display_number(float(values.seal_health)*100.0)+"%")
		if values.has("fill_fraction"):lines.append("Reservoir fill: "+_display_number(float(values.fill_fraction)*100.0)+"%")
		for field in [["fluid_pressure","Pressure (absolute)","Pa"],["fluid_temperature","Gas / liquid temperature","K"],["fluid_flow","Net volumetric flow","m³/s"],["fluid_volume","Chamber volume","m³"],["fuel_mass","Fuel remaining","kg"],["fuel_burned","Fuel consumed","kg"],["gas_mass","Gas mixture mass","kg"],["co2_fraction","CO₂ mole fraction",""],["steam_fraction","Water vapor mole fraction",""],["open_liquid_volume","Discharged liquid","m³"],["pump_power","External pump power","W"],["fluid_force","Pressure force","N"],["leaked_mass","Fluid lost through seal","kg"],["turbine_torque","Pressure-driven torque","N·m"],["turbine_power","Turbine shaft power","W"],["turbine_pressure_drop","Turbine pressure drop","Pa"]]:
			if values.has(field[0]):lines.append(str(field[1])+": "+_quantity(float(values[field[0]]),str(field[2])))
	for key in units:
		if not values.has(key):continue
		if key=="angle" and values.has("angle_degrees"):continue
		if key=="brightness" and str(values.get("kind","")) not in ["LED","io_rgb"]:continue
		if key in ["displacement","force"] and str(part.get("type","")) not in ["solenoid","rack","magnetic_core"]+Mechanics.CYLINDERS:continue
		if key=="field_tesla" and str(part.get("type","")) not in ["coil","magnet","magnetic_core","solenoid"]:continue
		if key=="mass" and not str(part.get("type",""))=="structural_block":continue
		if key in ["rpm","torque","angle","angle_degrees","emf","ratio"] and not mechanical:continue
		if key=="voltage" and not bool(values.get("voltage_valid",true)):
			lines.append("Voltage: isolated terminals");continue
		var value: Variant=values[key]
		if value is float or value is int:
			var display_value:=float(value)*100.0 if key in ["brightness","health","structural_health"] else float(value)
			lines.append(str(labels.get(key,str(key).capitalize()))+": "+_quantity(display_value,str(units[key])))
	if values.has("brightness_output"):lines.append("Light output: "+_display_number(float(values.brightness_output))+" / "+_display_number(float(values.get("brightness_max",1.0)))+" lm")
	if values.has("limit_detail"):
		var detail: Dictionary=values.limit_detail
		lines.append("Limit exceeded: "+_quantity(float(detail.actual),str(detail.unit))+" / "+_quantity(float(detail.limit),str(detail.unit)))
	if bool(values.get("structural_failed",false)):lines.append("⚠ Structural connection fractured")
	elif bool(values.get("yielded",false)):lines.append("⚠ Permanent material deformation")
	if bool(values.get("locked",false)):lines.append("⚠ Mechanism is locked")
	if not str(values.get("warning","")).is_empty():lines.append("⚠ "+str(values.warning))
	readout.text="\n".join(lines) if not lines.is_empty() else "No active measurement for this component."

func _open_program(id: String) -> void:
	var part: Dictionary={}
	for item in blueprint.parts:
		if item.id==id:part=item;break
	if part.is_empty():return
	if is_instance_valid(program_dialog):program_dialog.queue_free()
	program_dialog=Window.new()
	program_dialog.title=str(part.name)+" · Firmware studio"
	program_dialog.size=Vector2i(900,700)
	program_dialog.min_size=Vector2i(600,400)
	program_dialog.close_requested.connect(func():program_dialog.queue_free();program_target=null)
	add_child(program_dialog)
	var scroll:=ScrollContainer.new();scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);program_dialog.add_child(scroll)
	var body:=VBoxContainer.new();body.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(body)
	var entry:=Electrical.entry(part,_definitions())
	program_part_id=id
	if str(entry.get("kind",""))=="native_controller":
		program_target=preload("res://scripts/firmware_backends/native_ide.gd").new()
		body.add_child(program_target)
		var board:=str(part.parameters.catalog_id).trim_prefix("native_")
		program_target.build(board,part.parameters.get("native_firmware",{}),part.parameters.get("native_sources",{}))
		program_target.save_requested.connect(func(firmware,sources):_save_program(id,{"native_firmware":firmware,"native_sources":sources}))
		program_target.upload_requested.connect(func(firmware,sources):_save_program(id,{"native_firmware":firmware,"native_sources":sources}))
		program_target.draft_requested.connect(func(sources):_save_program(id,{"native_sources":sources}))
		program_target.control_requested.connect(func(controls):
			if workspace=="simulate":_simulation_input(id,{"native_control":controls})
			elif controls.has("run"):_save_program(id,{"run":bool(controls.run)})
			else:program_target.status.text="Open Simulate to operate the CPU.")
	else:
		_label(body,"LabVolt Script · existing controller language")
		var code:=CodeEdit.new();code.custom_minimum_size=Vector2(600,460);code.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		code.gutters_draw_line_numbers=true;code.text=str(part.parameters.get("firmware",preload("res://scripts/firmware_runtime.gd").TEMPLATE));body.add_child(code)
		var notice:=_label(body,"")
		_button(body,"Validate and save firmware",func():
			var checked:=preload("res://scripts/firmware_runtime.gd").compile(code.text)
			if not checked.get("ok",false):notice.text=str(checked.get("error","Invalid firmware"));return
			_save_program(id,{"firmware":code.text,"run":true})
			notice.text="Firmware stored in this invention draft." if workspace!="simulate" else "Return to Build before changing the program.")
	program_dialog.popup_centered(Vector2i(mini(900,int(get_viewport_rect().size.x)-30),mini(700,int(get_viewport_rect().size.y)-30)))

func _save_program(id: String,values: Dictionary) -> void:
	if workspace=="simulate":
		if is_instance_valid(program_target):program_target.status.text="Return to Build before changing firmware. CPU controls remain available here."
		return
	var candidate:=blueprint.duplicate(true)
	for part in candidate.parts:
		if part.id==id:part.parameters.merge(values.duplicate(true),true)
	_apply(candidate,"firmware."+id,false)
	if is_instance_valid(program_target):program_target.status.text="Program saved in the invention draft. Save blueprint to retain this revision."


func _probe_endpoint(endpoint: Dictionary) -> void:
	if probe_points.size()==2:probe_points.clear()
	probe_points.append(endpoint.duplicate())
	view.probe_points=probe_points.duplicate(true)
	view.overlay.queue_redraw()
	_update_probe()

func _update_probe() -> void:
	if simulation==null or not is_instance_valid(probe_label) or probe_points.size()!=2:return
	var reading: Dictionary=simulation.probe(probe_points[0],probe_points[1])
	probe_label.text="ΔV %.6f V"%float(reading.voltage) if reading.get("ok",false) else str(reading.get("error","No probe measurement"))

func _wire_defaults() -> void:
	_label(inspector,"Cable routing")
	var colors:=HFlowContainer.new();inspector.add_child(colors)
	for color in ["e86161","252b35","49cdb8","f1c765","66a4eb","dddddd"]:
		var button:=_button(colors,"●",func():view.wire_color=color)
		button.modulate=Color(color);button.tooltip_text="New cable color"
	var thickness:=SpinBox.new();thickness.min_value=.05;thickness.max_value=20;thickness.step=.05
	thickness.value=view.wire_thickness*1000.0;thickness.suffix=" mm";inspector.add_child(thickness)
	thickness.value_changed.connect(func(value):view.wire_thickness=value/1000.0)
	var guide:=_label(inspector,"Click a highlighted terminal, then add route points in space and finish at another terminal. Right click or Escape cancels. Select a cable to edit its bends.")
	guide.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("10232f"))

func _compact_theme() -> void:
	# Scope the workstation density locally. The general game theme uses large
	# touch-style padding, which otherwise makes the inspector overflow.
	theme=preload("res://scripts/ui/design_system/theme.gd").create()
	theme.default_font_size=13
	for type in ["Label","Button","OptionButton","LineEdit","Tree","CheckBox","CheckButton","PopupMenu","SpinBox"]:
		theme.set_font_size("font_size",type,13)
	for type in ["HBoxContainer","VBoxContainer"]:theme.set_constant("separation",type,5)
	theme.set_constant("minimum_character_width","LineEdit",1)
	theme.set_constant("minimum_character_width","LineEdit",1)
	var focus_box:=StyleBoxFlat.new()
	focus_box.bg_color=Color(0,0,0,0);focus_box.border_color=Color("69d9c1")
	focus_box.set_border_width_all(1);focus_box.set_corner_radius_all(4)
	focus_box.content_margin_top=0;focus_box.content_margin_bottom=0
	theme.set_stylebox("focus","LineEdit",focus_box)
	for state in ["tab_selected","tab_unselected","tab_hovered","tab_disabled"]:
		var tab_style:=StyleBoxFlat.new()
		tab_style.bg_color=Color("285951") if state=="tab_selected" else Color("1a3543")
		tab_style.content_margin_left=4;tab_style.content_margin_right=4;tab_style.content_margin_top=3;tab_style.content_margin_bottom=3
		theme.set_stylebox(state,"TabContainer",tab_style)
	theme.set_font_size("font_size","TabContainer",11)
	theme.set_constant("icon_max_width","Button",19)
	theme.set_constant("icon_max_width","OptionButton",19)
	for type in ["GridContainer","HFlowContainer","VFlowContainer"]:
		theme.set_constant("h_separation",type,5);theme.set_constant("v_separation",type,5)
	for type in ["Button","PrimaryButton","OptionButton"]:
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var box:=StyleBoxFlat.new()
			box.bg_color=Color("285951") if state in ["pressed","hover_pressed"] else Color("264553") if state=="hover" else Color("1a3543")
			if type=="PrimaryButton":box.bg_color=Color("28665e")
			if state=="disabled":box.bg_color=Color("142b38")
			box.border_color=Color("69d9c1") if state in ["pressed","hover_pressed"] else Color("3e6170")
			box.set_border_width_all(1);box.set_corner_radius_all(4)
			box.content_margin_left=6;box.content_margin_right=6;box.content_margin_top=3;box.content_margin_bottom=3
			theme.set_stylebox(state,type,box)
		theme.set_constant("h_separation",type,6)
	for type in ["LineEdit","Tree"]:
		var box:=StyleBoxFlat.new();box.bg_color=Color("0c1e29");box.border_color=Color("355665")
		box.set_border_width_all(1);box.set_corner_radius_all(4)
		box.content_margin_left=4;box.content_margin_right=4;box.content_margin_top=2;box.content_margin_bottom=2
		theme.set_stylebox("panel" if type=="Tree" else "normal",type,box)
		theme.set_stylebox("read_only",type,box)
	theme.set_font_size("font_size","MutedLabel",12)
	theme.set_constant("v_separation","Tree",1)
	theme.set_constant("inner_item_margin_top","Tree",2)
	theme.set_constant("inner_item_margin_bottom","Tree",2)
	theme.set_constant("item_margin","Tree",16)
	var selection_style:=StyleBoxFlat.new()
	selection_style.bg_color=Color("285951");selection_style.set_corner_radius_all(3)
	theme.set_stylebox("selected","Tree",selection_style)
	theme.set_stylebox("selected_focus","Tree",selection_style)


func mark_saved() -> void:
	if is_instance_valid(save_state):save_state.text="Saved"

## Compact physical silhouettes, independent of the generic category glyphs.
func _part_icon_art(kind: String,model: Dictionary) -> String:
	match kind:
		"attachment_hook":return '<path d="M6 21V11A7 7 0 0 1 20 11V21" stroke="#c7d6dc" stroke-width="4" fill="none"/><path d="M2 22H10M16 22H24" stroke="#8da7b5" stroke-width="3"/>'
		"pulley":return '<circle cx="13" cy="13" r="10" fill="#748e9c" stroke="#dce7ea" stroke-width="2"/><circle cx="13" cy="13" r="7" fill="none" stroke="#344b57" stroke-width="3"/><circle cx="13" cy="13" r="2.5" fill="#e2c189"/>'
		"sprocket":return '<path d="M10 1H16V5L20 3L24 8L21 11L25 14L22 20L18 19L16 25H10L8 20L4 22L1 16L5 13L1 10L5 4L9 6Z" fill="#98adb7" stroke="#c9d5dc"/><circle cx="13" cy="13" r="5" fill="#263c48"/><circle cx="13" cy="13" r="2" fill="#d7b97d"/>'
		"linear_rail":return '<path d="M5 22L22 5" stroke="#879da9" stroke-width="5" stroke-linecap="round"/><path d="M5 21L21 5" stroke="#e0eaf0" stroke-width="1.4"/><rect x="2" y="20" width="7" height="4" fill="#4b6878"/>'
		"linear_carriage":return '<rect x="5" y="3" width="16" height="20" rx="3" fill="#8da7b7" stroke="#d5e1e8"/><ellipse cx="13" cy="6" rx="5" ry="3" fill="#1f3542"/><path d="M8 10V20M18 10V20" stroke="#486775" stroke-width="2"/>'
		"fluid_tank","fuel_tank","air_reservoir","fluid_chamber","combustion_chamber":
			var fill:=str({"fluid_tank":"4f99c6","fuel_tank":"c99b54","air_reservoir":"a0b9c8","fluid_chamber":"689a96","combustion_chamber":"cc7150"}[kind])
			var body:='<rect x="5" y="4" width="16" height="18" rx="5" fill="#'+fill+'" stroke="#d5e2e8"/><path d="M10 1H16V5M10 22V25H16" stroke="#d9e2e5" stroke-width="2"/>'
			if kind=="combustion_chamber":body+='<path d="M13 7Q9 13 12 14Q15 11 16 17Q16 21 12 21Q6 19 9 13Z" fill="#ffd377"/>'
			elif kind=="fluid_tank" or kind=="fuel_tank":body+='<path d="M6 14Q10 11 13 14T20 14V21H6Z" fill="#294e69" opacity=".65"/>'
			else:body+='<circle cx="13" cy="12" r="4" fill="#eff0d9"/><path d="M13 12L15 9" stroke="#304b59" stroke-width="1.5"/>'
			return body
		"piston","hydraulic_cylinder","pneumatic_cylinder","solenoid":
			var fill:=str({"piston":"9caebb","hydraulic_cylinder":"487fa7","pneumatic_cylinder":"5da899","solenoid":"be8057"}[kind])
			return '<rect x="5" y="11" width="16" height="12" rx="2" fill="#'+fill+'" stroke="#dae4e9"/><path d="M13 2V12" stroke="#cddce3" stroke-width="4"/><path d="M3 10H23M3 23H23" stroke="#536c7b" stroke-width="2"/><path d="M17 13V21M9 13V21" stroke="#e2d7bf" stroke-width="1.4"/>'
		"fluid_pipe":return '<path d="M3 20H14Q20 20 20 14V3" fill="none" stroke="#8eacbf" stroke-width="7"/><path d="M3 17V23M17 3H23" stroke="#d8e5e8" stroke-width="3"/>'
		"fluid_hose":return '<path d="M3 5C24 5 2 21 23 21" stroke="#253b44" stroke-width="7" fill="none"/><path d="M3 5C24 5 2 21 23 21" stroke="#8cacb5" stroke-width="4" fill="none" stroke-dasharray="2 2"/><path d="M1 2V8M25 18V24" stroke="#d8d6b8" stroke-width="3"/>'
		"fluid_valve":return '<path d="M1 13H25" stroke="#bacbd0" stroke-width="5"/><path d="M5 7L13 13L21 7V19L13 13L5 19Z" fill="#749fa9" stroke="#e1e8e8"/><path d="M13 13V4M7 4H19" stroke="#dca976" stroke-width="2"/>'
		"fluid_pump":return '<circle cx="12" cy="14" r="9" fill="#659baf" stroke="#cddfe5" stroke-width="2"/><path d="M12 5V1H24V7H19M1 13H5" fill="none" stroke="#b5cad4" stroke-width="4"/><path d="M9 9L18 14L9 19Z" fill="#e6cca1"/>'
		"fluid_turbine":return '<circle cx="13" cy="13" r="10" fill="#587f91" stroke="#cce0e9" stroke-width="2"/><path d="M13 13L10 4Q20 5 18 10L13 13L22 15Q18 23 13 18L13 13L5 17Q2 8 9 9Z" fill="#c6d4d9"/><circle cx="13" cy="13" r="2" fill="#dcb977"/>'
		"fluid_vent":return '<path d="M2 7H24M2 13H24M2 19H24" stroke="#9cb8c9" stroke-width="4" stroke-linecap="round"/><path d="M5 2L21 24" stroke="#dce8ed" stroke-width="1.5"/>'
		"liquid_outlet","fuel_injector":return '<path d="M8 3H18L16 13L13 17L10 13Z" fill="#a0b5c2" stroke="#d9e4e7"/><path d="M13 18V24M10 18L6 24M16 18L20 24" stroke="#65b3e2" stroke-width="2" stroke-linecap="round"/>'
		"liquid_collector":return '<path d="M3 3H23L16 17V23H10V17Z" fill="#729eb4" stroke="#d0e3ec"/><path d="M5 7H21L19 11H7Z" fill="#68c1e7"/>'
		"crankshaft":return '<circle cx="8" cy="17" r="7" fill="#8fa6b4" stroke="#d3e0e8"/><path d="M10 15L19 5" stroke="#d9c28b" stroke-width="4" stroke-linecap="round"/><circle cx="19" cy="5" r="3" fill="#d5e1e6"/>'
		"bearing":return '<circle cx="13" cy="13" r="10" fill="#8fa5b2" stroke="#e1ebf0" stroke-width="2"/><circle cx="13" cy="13" r="7" fill="#2a4051" stroke="#bacbd3" stroke-width="2"/><circle cx="13" cy="13" r="4" fill="#142c3a"/><circle cx="13" cy="5" r="2" fill="#f0d3a1"/><circle cx="21" cy="13" r="2" fill="#f0d3a1"/>'
		"shaft","rotor","hinge","magnetic_core":return '<path d="M4 22L22 4" stroke="#a9bfcb" stroke-width="6" stroke-linecap="round"/><path d="M5 21L21 5" stroke="#e3eced" stroke-width="1.8"/>' if kind=="shaft" else '<ellipse cx="13" cy="13" rx="10" ry="8" fill="#819baa" stroke="#d8e3e7"/><path d="M5 17L21 9" stroke="#b6c8d1" stroke-width="3"/><circle cx="13" cy="13" r="3" fill="#29414f"/>'
		"magnet":return _category_art("magnetic materials")
		"spur_gear","helical_gear","bevel_gear","face_gear","internal_gear","worm","worm_wheel","rack":
			return _category_art(str({"spur_gear":"spur gears","helical_gear":"helical gears","bevel_gear":"bevel gears","face_gear":"face gears","internal_gear":"internal gears","worm":"worm drives","worm_wheel":"worm drives","rack":"rack & pinion"}[kind]))
		"LED","photodiode","io_rgb":return '<path d="M6 16V24M19 16V24" stroke="#bccbd0" stroke-width="2"/><path d="M6 16V9A6.5 6.5 0 0 1 19 9V16Z" fill="#e57263" stroke="#ffd4bc"/><path d="M9 6L11 4" stroke="#fff0db" stroke-width="2"/><path d="M5 17H20" stroke="#ec9b81" stroke-width="3"/>'
		"photoresistor":return '<path d="M1 13H25" stroke="#b8cad4" stroke-width="2"/><circle cx="13" cy="13" r="9" fill="#deca98" stroke="#f2e2bd"/><path d="M7 7L18 9L7 12L18 15L7 18" fill="none" stroke="#985a45" stroke-width="2"/>'
		"solar_panel":return '<rect x="2" y="3" width="22" height="18" rx="1" fill="#42658f" stroke="#c7d9e4"/><path d="M9 3V21M17 3V21M2 9H24M2 15H24" stroke="#8ab7d7" stroke-width="1"/><path d="M3 23H23" stroke="#9eb5c4" stroke-width="2"/>'
		"speaker","buzzer","piezo","io_vibration":return '<circle cx="13" cy="13" r="10" fill="#4d6777" stroke="#b2c8d4" stroke-width="2"/><circle cx="13" cy="13" r="7" fill="#263b4b"/><circle cx="13" cy="13" r="3" fill="#8ca7b8"/><path d="M9 24H17" stroke="#d1b27c" stroke-width="2"/>'
		"spi_display","seven_segment","io_graphic","hd44780","hd44780_20x4","ssd1306","ili9341","xpt2046","ws2812","io_pixels","io_bar","io_matrix","io_keypad":return _category_art("displays and outputs")
		"fuse","quartz","oscillator":return '<path d="M1 13H25" stroke="#bdcbd5" stroke-width="2"/><rect x="5" y="8" width="16" height="10" rx="3" fill="#b7c8d0" stroke="#e1e7ea"/><rect x="9" y="10" width="8" height="6" fill="#3b6174"/><path d="M10 13H16" stroke="#d3b56d" stroke-width="1.5"/>'
		"signal_transformer":return '<path d="M1 6H6M1 20H6M20 6H25M20 20H25" stroke="#cdd5dc" stroke-width="2"/><rect x="6" y="4" width="14" height="18" rx="2" fill="#566c79"/><path d="M8 6V20M11 6V20M15 6V20M18 6V20" stroke="#c88658" stroke-width="2"/>'
		"bjt","mosfet","jfet","regulator":return '<path d="M7 15V24M13 15V24M19 15V24" stroke="#b9cbd3" stroke-width="2"/><rect x="5" y="4" width="16" height="13" rx="3" fill="#465d6d" stroke="#9eafbd"/><path d="M8 7H18" stroke="#d1dce1" stroke-width="2"/>'
		"variable_resistor","variable_cap","variable_inductor","io_encoder","io_selector","io_joystick","io_slider":return '<rect x="3" y="10" width="20" height="13" rx="2" fill="#7396ac"/><circle cx="13" cy="10" r="7" fill="#b3c2cc" stroke="#e7e9e8"/><path d="M13 5V10" stroke="#34586e" stroke-width="3"/>'
	return ""

## Pin-count-aware package for actual ICs and custom modules, not a
## universal placeholder shared by motors, sensors, pulleys and fluid parts.
func _package_icon(model: Dictionary,kind: String) -> String:
	var pins: Variant=model.get("pins",[])
	var count:=clampi(pins.size() if pins is Array or pins is Dictionary else 8,4,40)
	var side:=clampi(ceili(float(count)*.5),2,12)
	var body:='<rect x="6" y="3" width="14" height="20" rx="2" fill="#354e5e" stroke="#b8ccd5"/><path d="M10 3Q13 8 16 3" fill="#91a4af"/><circle cx="9" cy="7" r="1" fill="#cddbbd"/>'
	for i in side:
		var y:=4.0+18.0*(float(i)+.5)/float(side)
		body+='<path d="M1 %sH6M20 %sH25" stroke="#cfbb91" stroke-width="1.4"/>'%[str(y),str(y)]
	if kind in ["logic","flip74","shift595"]:body+='<path d="M9 10H14Q21 13 14 17H9Z" fill="#86b9a4"/>'
	elif kind in ["opamp","timer555"]:body+='<path d="M9 9L18 13L9 18Z" fill="#e5c087"/>'
	else:body+='<rect x="9" y="10" width="8" height="7" rx="1" fill="#79a397"/><path d="M10 12H16M10 15H16" stroke="#d4e1db" stroke-width="1"/>'
	return body
