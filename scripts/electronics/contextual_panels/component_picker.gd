extends PanelContainer
signal chosen(type_id: String, instance_id: String)
signal lab_lead_chosen(port: String)
signal source_changed
signal wire_color_changed(color: Color)
signal closed
const UI = preload("res://scripts/ui/design_system/widgets.gd")
const Query = preload("res://scripts/electronics/inventory_value_search/query.gd")
const Values = preload("res://scripts/electronics/component_values/values.gd")
const CATEGORIES = ["All", "Basic", "Resistors", "Potentiometers", "Capacitors", "Inductors", "LEDs", "ICs", "PCBs", "Input devices", "Output devices"]
const Debug = preload("res://scripts/electronics/circuit_workspace/debug_instruments.gd")
const Tokens = preload("res://scripts/ui/design_system/tokens.gd")
const Artwork = preload("res://scripts/electronics/component_shop_ui/catalog_presentation.gd")
const VARIABLE_FAMILIES := {"R":"Resistors","variable_resistor":"Resistors","pot":"Potentiometers","C":"Capacitors","polar_cap":"Capacitors","variable_cap":"Capacitors","L":"Inductors","variable_inductor":"Inductors"}
var profile := {}
var catalog := {}
var limits := {}
var creative := false
var family := "All"
var search: LineEdit
var rows: VBoxContainer
var filters: HFlowContainer
var feedback: Label
var persistent := false
var back: Button
var debug_source := false
var physical_kit := false
var kit_only := false
var lab_leads := {}
var placed := {}
var placed_instances := {}
var placing_type := ""
var placing_instance := ""
var configuring_type := ""
var placement_settings := {}
var placement_colors := {}
var list_scroll: ScrollContainer
var saved_list_scroll := 0
var wire_color: ColorPickerButton
const PAGE_SIZE := 40
var page := 0
var page_controls: HBoxContainer
var page_label: Label
var previous_page: Button
var next_page: Button

func set_board(board: Dictionary) -> void:
	var counts := {}
	var instances := {}
	var bindings: Dictionary=board.get("instance_ids",{})
	for part in board.get("parts",[]):
		counts[part.type]=int(counts.get(part.type,0))+1
		var instance := str(bindings.get(str(part.id),""))
		if not instance.is_empty():instances[instance]=true
	if placed==counts and placed_instances==instances:return
	placed=counts
	placed_instances=instances
	_refresh()

func set_placing(type_id: String, instance_id: String) -> void:
	placing_type=type_id
	placing_instance=instance_id
	if is_instance_valid(wire_color):wire_color.visible=type_id=="wire" and not debug_source
	if not is_instance_valid(rows):return
	for button in rows.get_children():
		if button is Button:_style_placement(button)

func _style_placement(button: Button) -> void:
	var category := str(button.get_meta("placement_group",""))
	var active_group := not category.is_empty() and category==str(VARIABLE_FAMILIES.get(catalog.get(placing_type,{}).get("kind",""),""))
	var active_part: bool = not placing_type.is_empty() and button.get_meta("placement_type","")==placing_type and button.get_meta("placement_instance","")==placing_instance
	if not active_part and placing_type.begins_with("cv1:"):
		var resolved:=Values.resolve(placing_type,catalog)
		active_part=resolved.get("ok",false) and button.get_meta("placement_type","")==resolved.get("base_id","") and button.get_meta("placement_instance","")==placing_instance
	_compact_style(button,active_group or active_part)

func _remaining(type_id: String, available: int, instance_id := "") -> int:
	if not instance_id.is_empty():return 0 if placed_instances.has(instance_id) else available
	return maxi(0,available-int(placed.get(type_id,0)))

func _available_count(type_id: String) -> int:
	if physical_kit or kit_only:return int(limits.get(type_id,0))
	var owned := int(profile.get("inventory",{}).get(type_id,0))
	return owned if limits.is_empty() else mini(owned,int(limits.get(type_id,0)))

func _shows_variant(entry: Dictionary, available: int) -> bool:
	return available > 0 or (creative and not entry.get("archived", false))

func _ready() -> void:
	custom_minimum_size = Vector2.ZERO if persistent else Vector2(340, 320)
	clip_contents = persistent
	var root := VBoxContainer.new();add_child(root)
	if persistent:
		add_theme_stylebox_override("panel",Tokens.surface(Tokens.SURFACE,Tokens.BORDER,8))
		root.add_theme_constant_override("separation",5)
		var source := OptionButton.new()
		source.accessibility_name="Component source"
		source.add_item("Components")
		source.add_item("Connected lab wires" if physical_kit else "Debug components")
		_compact_style(source)
		source.item_selected.connect(_change_source)
		root.add_child(source)
	else:
		root.add_child(UI.header("Add component", "Choose an owned part, then choose its mounting holes.", close_picker))
	search = LineEdit.new();search.placeholder_text="Search name or value";search.accessibility_name="Search components";root.add_child(search)
	if persistent:
		search.add_theme_font_size_override("font_size",14)
		search.add_theme_stylebox_override("normal",Tokens.surface(Color("0d202c"),Tokens.BORDER,5))
	search.text_changed.connect(func(_value):page=0;_refresh())
	if persistent:
		wire_color=ColorPickerButton.new()
		wire_color.name="WireColor";wire_color.accessibility_name="Wire color";wire_color.tooltip_text="Choose the color for new wires"
		wire_color.color=Color("ed5555");wire_color.edit_alpha=false;wire_color.custom_minimum_size.y=34
		wire_color.color_changed.connect(func(color: Color):wire_color_changed.emit(color))
		root.add_child(wire_color);wire_color.hide()
	if persistent:
		back=Button.new()
		back.icon=UI.icon("back")
		back.expand_icon=true
		back.alignment=HORIZONTAL_ALIGNMENT_LEFT
		_compact_style(back)
		back.pressed.connect(func():
			var returning_from_edit:=not configuring_type.is_empty()
			if returning_from_edit:configuring_type=""
			else:family="All";page=0
			_refresh()
			if returning_from_edit:_restore_list_scroll())
		root.add_child(back)
	else:
		filters = HFlowContainer.new()
		root.add_child(filters)
	list_scroll=ScrollContainer.new();list_scroll.custom_minimum_size.y=80 if persistent else 220;list_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;list_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;root.add_child(list_scroll)
	rows=VBoxContainer.new();rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL;list_scroll.add_child(rows)
	if persistent:rows.add_theme_constant_override("separation",3)
	page_controls=HBoxContainer.new();root.add_child(page_controls)
	previous_page=UI.action("Previous","back",_move_page.bind(-1));page_controls.add_child(previous_page)
	page_label=UI.text("","MutedLabel");page_controls.add_child(page_label)
	next_page=UI.action("Next","plus",_move_page.bind(1));page_controls.add_child(next_page)
	feedback=UI.text("", "MutedLabel");root.add_child(feedback)
	hide()

func configure(source_profile: Dictionary, source_catalog: Dictionary, kit_limits: Dictionary = {}, free_placement: bool = false, restrict_to_kit: bool = false) -> void:
	profile=source_profile.duplicate(true);catalog=source_catalog.duplicate(true);limits=kit_limits.duplicate(true);creative=free_placement;kit_only=restrict_to_kit
	if is_node_ready():_refresh_filters();_refresh()

func open_picker() -> void:
	if not is_node_ready():return
	show();_refresh_filters();_refresh();search.grab_focus()

func close_picker() -> void:
	hide();closed.emit()

func _change_source(index: int) -> void:
	debug_source=index==1
	if is_instance_valid(wire_color):wire_color.visible=placing_type=="wire" and not debug_source
	family="All"
	page=0
	search.clear()
	search.placeholder_text=("Search lab wires" if physical_kit else "Search debug components") if debug_source else "Search name or value"
	source_changed.emit()
	_refresh()

func _compact_style(control: Control, active := false) -> void:
	control.custom_minimum_size.y=30
	control.add_theme_font_size_override("font_size",14)
	control.add_theme_constant_override("icon_max_width",20)
	for state in ["normal","hover","pressed","hover_pressed"]:
		var fill := Color("285c59") if active else Tokens.RAISED if state=="normal" else Color("284956")
		var style := Tokens.surface(fill,Tokens.ACCENT if active else Tokens.BORDER,4)
		style.set_corner_radius_all(5)
		control.add_theme_stylebox_override(state,style)

func _compact_row(title: String, detail: String, entry: Dictionary, select: Callable, group := false, type_id := "", instance_id := "") -> void:
	var button := Button.new()
	button.set_meta("placement_type",type_id)
	button.set_meta("placement_instance",instance_id)
	button.set_meta("placement_group",title if group else "")
	_style_placement(button)
	button.accessibility_name=title+" "+detail
	button.tooltip_text=button.accessibility_name
	var editable:=persistent and creative and not physical_kit and not debug_source and not group and not type_id.is_empty() and not Values.fields(entry).is_empty()
	if editable:
		var summary:=PackedStringArray()
		var settings: Dictionary=placement_settings.get(type_id,{})
		for key in Values.fields(entry):
			var spec: Dictionary=Values.fields(entry)[key]
			summary.append(str(spec.label)+": "+Values.format_value(float(settings.get(key,spec.default)),str(spec.unit)))
		if entry.get("led_color_option",false):summary.append("Color: "+str(catalog.get(placement_colors.get(type_id,type_id),entry).get("name","LED")))
		button.tooltip_text=title+"\n"+"\n".join(summary)
	rows.add_child(button)
	button.pressed.connect(select)
	var contents := HBoxContainer.new()
	contents.mouse_filter=Control.MOUSE_FILTER_IGNORE
	contents.add_theme_constant_override("separation",5)
	button.add_child(contents)
	contents.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	contents.offset_left=5
	contents.offset_right=-60 if editable else -6
	var preview := TextureRect.new()
	preview.custom_minimum_size=Vector2(38,0)
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture=UI.icon("mode_wire") if type_id=="wire" else Artwork.preview(entry)
	preview.mouse_filter=Control.MOUSE_FILTER_IGNORE
	contents.add_child(preview)
	var name_label := UI.text(title)
	name_label.autowrap_mode=TextServer.AUTOWRAP_OFF
	name_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size",14)
	contents.add_child(name_label)
	var count := UI.text(detail,"MutedLabel")
	count.size_flags_horizontal=Control.SIZE_SHRINK_END
	count.autowrap_mode=TextServer.AUTOWRAP_OFF
	count.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	count.add_theme_font_size_override("font_size",12)
	contents.add_child(count)
	if group:
		var chevron := UI.text("›","MutedLabel")
		chevron.size_flags_horizontal=Control.SIZE_SHRINK_END
		chevron.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		contents.add_child(chevron)
	if editable:
		var edit:=Button.new();edit.name="Edit_"+type_id;edit.text="Edit";edit.tooltip_text="Edit placement properties";edit.accessibility_name="Edit "+title+" placement properties"
		_compact_style(edit);button.add_child(edit)
		edit.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		edit.offset_left=-56;edit.offset_right=-3;edit.offset_top=-14;edit.offset_bottom=14
		edit.pressed.connect(func():_edit_configuration(type_id))

func _category(entry: Dictionary) -> String:
	var category := str(entry.get("category",""))
	if category=="Simulation":return "Simulation"
	if category=="Input":return "Input devices"
	if category=="Output":return "Output devices"
	if category=="PCB":return "PCBs"
	if category=="IC" or str(entry.get("kind","")).begins_with("ic:"):return "ICs"
	return "Basic"

func _icon(entry: Dictionary) -> String:
	match str(entry.get("kind","")):
		"R","resistor":return "resistor"
		"C","capacitor":return "capacitor"
		"L","inductor":return "inductor"
		"D","diode":return "diode"
		"LED":return "led"
		"button","toggle":return "switch"
	if _category(entry)=="ICs" or _category(entry)=="PCBs":return "chip"
	return "component"

func _refresh_filters() -> void:
	if persistent: return
	for child in filters.get_children():filters.remove_child(child);child.queue_free()
	for category in CATEGORIES:
		var button := Button.new()
		button.text = category
		button.toggle_mode = true
		button.button_pressed = family == category
		button.pressed.connect(func():family=category;page=0;_refresh_filters();_refresh())
		filters.add_child(button)

func set_lab_leads(leads: Dictionary) -> void:
	lab_leads=leads
	if debug_source:_refresh()

func _move_page(delta: int) -> void:
	page+=delta
	_refresh()

func _page_bounds(count: int) -> Vector2i:
	var pages := maxi(1,ceili(float(count)/PAGE_SIZE))
	page=clampi(page,0,pages-1)
	page_controls.visible=pages>1
	page_label.text="%d / %d"%[page+1,pages]
	previous_page.disabled=page==0
	next_page.disabled=page+1>=pages
	return Vector2i(page*PAGE_SIZE,mini(count,(page+1)*PAGE_SIZE))

func _refresh() -> void:
	if not is_instance_valid(rows):return
	for child in rows.get_children():rows.remove_child(child);child.queue_free()
	if is_instance_valid(back):
		back.visible=family!="All" or not configuring_type.is_empty()
		back.text="Components / "+(str(catalog.get(configuring_type,{}).get("name","Configure")) if not configuring_type.is_empty() else family)
	var text := search.text.strip_edges()
	page_controls.hide()
	if not configuring_type.is_empty():
		_show_configuration(configuring_type)
		return
	if physical_kit and debug_source:
		for port in lab_leads:
			var lead: Dictionary=lab_leads[port]
			if not text.is_empty() and not str(lead.label).to_lower().contains(text.to_lower()):continue
			var button := UI.action(str(lead.label),"mode_wire",lab_lead_chosen.emit.bind(port))
			_compact_style(button)
			rows.add_child(button)
		feedback.text="Plug a lead into a lab device first." if lab_leads.is_empty() else "Choose a lead and click a breadboard hole."
		return
	if persistent and not debug_source and family in ["All","Basic"] and (text.is_empty() or "wire".contains(text.to_lower())):
		_compact_row("Wire","Choose a color",{"kind":"wire"},func():chosen.emit("wire",""),false,"wire","")
	var kind_filter: String = {"Resistors":"R","Potentiometers":"pot","Capacitors":"C","Inductors":"L","LEDs":"LED"}.get(family,"")
	var numeric: bool = kind_filter in ["R", "C", "L"] and text != "" and (text[0].is_valid_int() or text[0] in ["-", "+", "."])
	if numeric and not creative:
		var search_profile: Dictionary=profile
		if creative:
			var preview_stock := {}
			for type_id in catalog:preview_stock[type_id]=1
			search_profile={"inventory":preview_stock,"component_instances":{}}
		elif physical_kit:
			search_profile=profile.duplicate()
			search_profile.inventory=limits
		var result: Dictionary=Query.search_owned(search_profile,catalog,kind_filter,text,{},{} if creative else limits)
		if str(result.get("error",""))!="":feedback.text=str(result.error);return
		var bounds := _page_bounds(result.rows.size())
		for index in range(bounds.x,bounds.y):
			var row: Dictionary=result.rows[index]
			_add_row(str(row.type),str(row.instance_id),str(row.value_label),int(row.quantity))
		feedback.text=str(result.message) if result.rows.is_empty() else "%d closest owned parts"%result.rows.size()
		return
	var matches: Array=[]
	var listed_groups := {}
	var group_counts := {}
	var group_variants := {}
	var group_families := persistent and not creative and family=="All" and text.is_empty() and not debug_source
	if group_families:
		for id in catalog:
			var group := str(VARIABLE_FAMILIES.get(catalog[id].get("kind",""),""))
			var available := _available_count(id)
			if not group.is_empty() and _shows_variant(catalog[id],available):
				group_variants[group]=int(group_variants.get(group,0))+1
				group_counts[group]=int(group_counts.get(group,0))+_remaining(id,available)
	var ordered: Array=catalog.keys()
	ordered.sort_custom(func(a,b):
		var first: Dictionary=catalog[a]
		var second: Dictionary=catalog[b]
		if creative and not debug_source:
			var priority:={"R":0,"C":1,"polar_cap":2,"L":3,"pot":4,"variable_resistor":5,"variable_cap":6,"variable_inductor":7}
			var left: int=priority.get(str(first.get("kind","")),8)
			var right: int=priority.get(str(second.get("kind","")),8)
			if left!=right:return left<right
		if str(first.get("unit",""))!=str(second.get("unit","")):return str(first.get("unit",""))<str(second.get("unit",""))
		if float(first.get("value",-1.0))!=float(second.get("value",-1.0)):return float(first.get("value",-1.0))<float(second.get("value",-1.0))
		return str(a)<str(b))
	for id in ordered:
		var entry: Dictionary=catalog[id]
		var debug_part: bool=id in [Debug.SOURCE,Debug.METER]
		if debug_part!=debug_source:continue
		if persistent and creative and not physical_kit and not debug_part:
			if str(id).begins_with("cv1:") or entry.get("fixed_catalog_variant",false):continue
			if entry.get("led_color_option",false) and id!="led":continue
			var canonical: String={"R":"r1000_t5_w25","C":"c0.1","polar_cap":"polar_cap","L":"l1","pot":"pot10k"}.get(str(entry.get("kind","")),"")
			if not canonical.is_empty() and catalog.has(canonical) and id!=canonical:continue
		var grouped_family := str(VARIABLE_FAMILIES.get(str(entry.get("kind","")),""))
		if family not in ["All","Basic"] and _category(entry)!=family and str(entry.get("kind",""))!=kind_filter and grouped_family!=family:continue
		if family=="Basic" and _category(entry)!="Basic":continue
		var available := _available_count(id)
		if not debug_part and not _shows_variant(entry,available):continue
		var raw_value: Variant=entry.get("value")
		var value_text := Values.format_value(float(raw_value),str(entry.get("unit",""))) if raw_value is float or raw_value is int else ""
		if text!="" and text.to_lower() not in (str(entry.get("name",id))+" "+value_text+" "+str(entry.get("category",""))).to_lower():continue
		if group_families and int(group_variants.get(grouped_family,0))>1:
			if not listed_groups.has(grouped_family):
				listed_groups[grouped_family]=true
				matches.append({"group":grouped_family,"entry":entry,"count":group_counts[grouped_family]})
			continue
		matches.append({"id":str(id),"value":value_text,"available":available})
	var bounds := _page_bounds(matches.size())
	for index in range(bounds.x,bounds.y):
		var item: Dictionary=matches[index]
		if item.has("group"):
			var group: String=item.group
			_compact_row(group,"Unlimited" if creative else "%d remaining"%item.count,item.entry,func():
				family=group
				page=0
				_refresh(),true)
		else:_add_row(item.id,"",item.value,item.available)
	feedback.text="Simulation only · no inventory required" if debug_source and not matches.is_empty() else "%d matching parts"%matches.size()

func _add_row(id: String, instance_id: String, value_text: String, available: int) -> void:
	var entry: Dictionary=catalog.get(id,{})
	if persistent:
		var title := str(entry.get("name",id))
		if not value_text.is_empty() and not instance_id.is_empty():title+=" · "+value_text
		var details := "%d remaining" % _remaining(id,available,instance_id) if not creative else "Unlimited"
		if id in [Debug.SOURCE,Debug.METER]:details="Unlimited"
		if creative and not physical_kit:title={"R":"Resistor","C":"Capacitor","polar_cap":"Polarized capacitor","L":"Inductor","pot":"Potentiometer","LED":"LED"}.get(str(entry.get("kind","")),title)
		_compact_row(title,details,entry,func():_choose_or_configure(id,instance_id),false,id,instance_id)
		return
	var card := UI.card(str(entry.get("name",id)),value_text+" · "+("Available: "+str(available) if not creative else "Design preview"),_icon(entry),str(entry.get("rarity","Common")))
	rows.add_child(card)
	var copy := card.get_node("Content/Copy")
	var place := UI.action("Place", "plus", func():
		chosen.emit(id,instance_id)
		if not persistent: close_picker(),true)
	copy.add_child(place)

func _choose_or_configure(id: String,instance_id: String) -> void:
	if persistent and creative and not physical_kit and not debug_source and not Values.fields(catalog.get(id,{})).is_empty():
		var selected_id:=str(placement_colors.get(id,id))
		var result:=Values.configure(selected_id,placement_settings.get(id,{}),catalog)
		if not result.ok:feedback.text=str(result.error);return
		chosen.emit(str(result.id),instance_id)
		return
	chosen.emit(id,instance_id)

func _edit_configuration(id: String) -> void:
	if is_instance_valid(list_scroll):saved_list_scroll=list_scroll.scroll_vertical
	configuring_type=id
	_refresh()

func _restore_list_scroll() -> void:
	await get_tree().process_frame
	if is_instance_valid(list_scroll) and configuring_type.is_empty():list_scroll.scroll_vertical=saved_list_scroll

func _show_configuration(id: String) -> void:
	var entry: Dictionary=catalog.get(id,{})
	if entry.is_empty():configuring_type="";return
	var fields:=Values.fields(entry)
	var inputs:={}
	var heading:=UI.text("Set component properties","SubtitleLabel")
	rows.add_child(heading)
	if entry.get("led_color_option",false):
		var colors: Array=catalog.keys().filter(func(option):return catalog[option].get("led_color_option",false))
		colors.sort_custom(func(a,b):return str(catalog[a].name)<str(catalog[b].name))
		var selector:=OptionButton.new();selector.name="LEDColor";selector.accessibility_name="LED color"
		for color_id in colors:selector.add_item(str(catalog[color_id].name).trim_suffix(" LED"))
		selector.select(colors.find(str(placement_colors.get(id,id))));rows.add_child(selector)
		selector.item_selected.connect(func(index: int):placement_colors[id]=str(colors[index]))
	for key in fields:
		var spec: Dictionary=fields[key]
		var saved: Dictionary=placement_settings.get(id,{})
		var value:=float(saved.get(key,spec.default))
		var low:=float(spec.minimum);var high:=float(spec.maximum)
		var logarithmic:=low>0.0 and high/low>1000.0
		var choices:=preload("res://scripts/electronics/contextual_panels/selection_inspector.gd")._property_choices(entry,str(key))
		var caption:=UI.text(str(spec.label)+" · "+Values.format_value(value,str(spec.unit)),"MutedLabel");rows.add_child(caption)
		var input:=HSlider.new();input.name="Property_"+str(key);input.accessibility_name=str(spec.label);input.min_value=0;input.max_value=choices.size()-1 if not choices.is_empty() else 1000;input.step=1;input.custom_minimum_size.y=30
		var position:=0.0
		if not choices.is_empty():
			var difference:=INF
			for index in choices.size():
				var distance:=absf(float(choices[index])-value)/maxf(maxf(absf(float(choices[index])),absf(value)),1e-30)
				if distance<difference:difference=distance;position=index
		else:position=(log(value/low)/log(high/low) if logarithmic else (value-low)/maxf(high-low,1e-30))*1000.0
		input.set_value_no_signal(clampf(position,0,input.max_value));rows.add_child(input)
		inputs[str(key)]=value
		input.value_changed.connect(func(position_value: float):
			var fraction:=position_value/1000.0
			var next:=float(choices[int(position_value)]) if not choices.is_empty() else low*pow(high/low,fraction) if logarithmic else lerpf(low,high,fraction)
			if key in ["steps","primary_turns","secondary_turns"]:next=roundf(next)
			else:next=Values.round_slider_value(next)
			inputs[str(key)]=next
			var cache: Dictionary=placement_settings.get(id,{})
			cache[str(key)]=next;placement_settings[id]=cache
			caption.text=str(spec.label)+" · "+Values.format_slider_value(next,str(spec.unit)))
	var place:=UI.action("Choose for placement","plus",func():
		var settings:={}
		for key in inputs:settings[key]=inputs[key]
		var result:=Values.configure(str(placement_colors.get(id,id)),settings,catalog)
		if not result.ok:feedback.text=str(result.error);return
		placement_settings[id]=settings.duplicate(true)
		configuring_type=""
		chosen.emit(str(result.id),"")
		_refresh();_restore_list_scroll())
	place.name="ConfirmComponentProperties"
	rows.add_child(place)
	feedback.text="Choose values, then select the mounting holes."
