extends VBoxContainer
## Additive shop controller. The host/rating adapters are supplied by the owning
## electronics UI; this file never writes profiles, inventory, prices or saves.
signal search_changed(value: String)
signal purchase_requested(request_id: String, intent: Dictionary)
const Values = preload("res://scripts/electronics/component_values/values.gd")
const Bands = preload("res://scripts/electronics/component_shop_ui/resistor_bands.gd")
const State = preload("res://scripts/electronics/component_shop_ui/shop_state.gd")
const Visual = preload("res://scripts/electronics/component_shop_ui/catalog_presentation.gd")
const GuideContent = preload("res://scripts/electronics/component_shop_ui/guide_content.gd")
const GuidePreview = preload("res://scripts/electronics/component_shop_ui/guide_preview.gd")
const UI = preload("res://scripts/ui/design_system/widgets.gd")
const Tokens = preload("res://scripts/ui/design_system/tokens.gd")
const CUSTOM_FAMILY := "Custom ICs & PCBs"
var state = State.new()
var catalog := {}
var describe := Callable()
var quote := Callable()
var snapshot := Callable()
var close_action := Callable()
var restock_quote := Callable()
var restock_id := ""
var products: GridContainer
var catalog_scroll: ScrollContainer
var details: VBoxContainer
var inspector: PanelContainer
var layout: BoxContainer
var balance: Label
var feedback: Label
var total: Label
var buy: Button
var quantity: HSlider
var rating_fields: Array[Control] = []
var grouped := {}
var rating_picture: TextureRect
var band_legend: Label
var last_quote := {}
var categories: OptionButton
var card_counts := {}
var card_index := {}
var thumbnail_cache := {}
var product_buttons := {}
var ownership: Label
var empty: Label
var modal_host: Control
var guide_overlay: ColorRect
var guide_focus: Control
var guide_definitions := {}
const PAGE_SIZE := 30
var parsed_filters := {}
var passive_filter := "All types"
var passive_types: OptionButton
var page := 0
var matches: Array = []
var page_status: Label
var previous_page: Button
var next_page: Button
var minimum_filter: LineEdit
var maximum_filter: LineEdit
var capacitor_family := "ceramic"
var purchase_variant := ""
const CAPACITOR_TYPES := {"ceramic":"Ceramic","film":"Film","electrolytic":"Electrolytic (polarized)","bipolar":"Non-polar electrolytic","supercap":"Supercapacitor"}

func configure(entries: Dictionary, services: Dictionary, initial_search := "") -> void:
	catalog=entries.duplicate(true)
	guide_definitions=services.get("blueprints",{})
	describe=services.get("describe",Callable())
	quote=services.get("quote",Callable())
	restock_quote=services.get("restock_quote",Callable())
	snapshot=services.get("snapshot",Callable())
	close_action=services.get("close",Callable())
	balance=services.get("balance") as Label
	modal_host=services.get("modal_host",self) as Control
	state.search=initial_search.left(100)
	_build()
	resized.connect(_resize_layout)
	_resize_layout()

func _label(parent: Node, text: String, size := 16) -> Label:
	var node := Label.new();node.text=text;node.add_theme_font_size_override("font_size",size)
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(node);return node

func _button(parent: Node, text: String, action: Callable) -> Button:
	var node := Button.new();node.text=text;node.custom_minimum_size.y=44
	node.focus_mode=Control.FOCUS_ALL;parent.add_child(node);node.pressed.connect(action)
	return node

func _build() -> void:
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",16)
	if not is_instance_valid(balance):
		var heading := HBoxContainer.new();add_child(heading)
		_label(heading,"Component Store",21)
		balance=_label(heading,"Checking funds…",18);balance.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		if close_action.is_valid():_button(heading,"Close",close_action)
	var controls := HBoxContainer.new();add_child(controls)
	var search := LineEdit.new();search.name="ComponentSearch";search.placeholder_text="Search components or ratings";search.text=state.search;search.max_length=100
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	search.custom_minimum_size.y=44;search.accessibility_name="Search components";controls.add_child(search)
	search.text_changed.connect(func(value: String):state.search=value;page=0;_filter();search_changed.emit(value))
	categories=OptionButton.new();categories.custom_minimum_size=Vector2(185,38);categories.accessibility_name="Component category";controls.add_child(categories)
	var names: Array[String]=["All"]
	for entry in catalog.values():
		var family: String=_family(entry)
		if not family in names:names.append(family)
	if not CUSTOM_FAMILY in names:names.append(CUSTOM_FAMILY)
	for family in names:categories.add_item(family)
	categories.item_selected.connect(func(index: int):state.family=categories.get_item_text(index);page=0;_filter())
	passive_types=OptionButton.new();passive_types.accessibility_name="Passive component type";controls.add_child(passive_types)
	for label in ["All types","Fixed value","Adjustable"]:passive_types.add_item(label)
	passive_types.item_selected.connect(func(index: int):passive_filter=passive_types.get_item_text(index);page=0;_filter())
	var ranges := HBoxContainer.new();add_child(ranges)
	minimum_filter=LineEdit.new();maximum_filter=LineEdit.new()
	for input in [minimum_filter,maximum_filter]:
		input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		input.max_length=80
		ranges.add_child(input)
		input.text_changed.connect(func(_value: String):page=0;_filter())
	minimum_filter.placeholder_text="Minimum value (e.g. 100 µF)"
	maximum_filter.placeholder_text="Maximum value (e.g. 10 mF)"
	layout=BoxContainer.new();layout.size_flags_vertical=Control.SIZE_EXPAND_FILL;layout.add_theme_constant_override("separation",20);add_child(layout)
	var list_panel := PanelContainer.new();list_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL;list_panel.size_flags_vertical=Control.SIZE_EXPAND_FILL;layout.add_child(list_panel)
	var list_column := VBoxContainer.new();list_column.size_flags_vertical=Control.SIZE_EXPAND_FILL;list_panel.add_child(list_column)
	catalog_scroll=ScrollContainer.new();catalog_scroll.custom_minimum_size=Vector2(0,164);catalog_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;catalog_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;catalog_scroll.follow_focus=true;list_column.add_child(catalog_scroll)
	products=GridContainer.new();products.columns=1;products.size_flags_horizontal=Control.SIZE_EXPAND_FILL;products.add_theme_constant_override("h_separation",10);products.add_theme_constant_override("v_separation",10);catalog_scroll.add_child(products)
	catalog_scroll.resized.connect(_resize_columns)
	_group_ratings()
	var navigation := HBoxContainer.new();list_column.add_child(navigation)
	previous_page=_button(navigation,"Previous",func():_change_page(-1))
	page_status=_label(navigation,"")
	page_status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	next_page=_button(navigation,"Next",func():_change_page(1))
	empty=_label(list_column,"No components match. Try a different search or family.");empty.hide()
	inspector=PanelContainer.new();inspector.custom_minimum_size=Vector2(320,164);layout.add_child(inspector)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.follow_focus = true
	inspector.add_child(detail_scroll)
	details=VBoxContainer.new();details.size_flags_horizontal=Control.SIZE_EXPAND_FILL;details.add_theme_constant_override("separation",10);detail_scroll.add_child(details)
	feedback=_label(self,"");feedback.name="PurchaseResult";feedback.hide()
	_filter()
	if catalog.is_empty():empty.text="Component catalog unavailable."
	refresh_snapshot()

func _group_ratings() -> void:
	var groups := {}
	for id in catalog:
		var entry: Dictionary = catalog[id]
		var kind := str(entry.get("kind",""))
		var family := "LED" if entry.get("led_color_option",false) else "C:"+str(entry.get("passive_family","electrolytic" if kind=="polar_cap" else "ceramic")) if kind in ["C","polar_cap"] else kind if kind in ["R","L","V","pot"] else str(id)
		if not groups.has(family): groups[family] = []
		groups[family].append(id)
	for family in groups:
		var ids: Array = groups[family]
		var representative: String = ids[0]
		if family == "R" and "r1000_t5_w25" in ids: representative = "r1000_t5_w25"
		if family == "C:ceramic" and "c0.1" in ids: representative = "c0.1"
		if family.begins_with("C:") and family!="C:ceramic":
			for candidate in ids:
				if catalog[candidate].has("passive_family"):
					representative=str(candidate);break
		if family == "L" and "l1" in ids: representative = "l1"
		if family == "LED" and "led" in ids: representative = "led"
		grouped[representative] = ids
	for id in grouped:
		var entry: Dictionary=catalog[id]
		var searchable := PackedStringArray([_product_name(id), _family(entry), str(entry.get("category","")), str(entry.get("rarity",""))])
		for member in grouped[id]:
			searchable.append(str(catalog[member].get("name", member)))
			if catalog[member].has("value"):
				searchable.append(Values.format_value(float(catalog[member].value), str(catalog[member].get("unit",""))))
		card_index[id] = " ".join(searchable)

func _product_name(id: String) -> String:
	var entry: Dictionary = catalog[id]
	if entry.get("kind","") in ["C","polar_cap"]:
		var family:=str(entry.get("passive_family","electrolytic" if entry.kind=="polar_cap" else "ceramic"))
		return str(CAPACITOR_TYPES.get(family,"Capacitor")) + ("" if family=="supercap" else " capacitor")
	if entry.get("fixed_catalog_variant",false):return str(entry.name)
	return {"R":"Resistor","C":"Capacitor","L":"Inductor","V":"Battery","pot":"Potentiometer","LED":"LED"}.get(entry.get("kind"), str(entry.get("name",id)))

func _family(entry: Dictionary) -> String:
	if entry.get("kind") == "module" and entry.get("category") in ["IC", "PCB"]:
		return CUSTOM_FAMILY
	return Visual.family(entry)

func _icon(parent: Node, entry: Dictionary, pixels: int) -> TextureRect:
	var tile := PanelContainer.new();tile.custom_minimum_size=Vector2(pixels,pixels);tile.size_flags_vertical=Control.SIZE_SHRINK_CENTER;tile.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new();box.bg_color=Visual.rarity_color(str(entry.get("rarity","Common")));box.set_corner_radius_all(10);box.set_content_margin_all(5);tile.add_theme_stylebox_override("panel",box);parent.add_child(tile)
	var picture := TextureRect.new();picture.texture=_thumbnail(entry);picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;picture.mouse_filter=Control.MOUSE_FILTER_IGNORE;tile.add_child(picture)
	return picture

func _thumbnail(entry: Dictionary) -> Texture2D:
	var key := str(entry.get("kind","")) + str(entry.get("worker_model","")) + str(entry.get("pins",[])) + str(entry.get("color","")) + str(entry.get("passive_family","")) + str(entry.get("source_mode",""))
	var category := str(entry.get("category",""))
	if category in ["IC","PCB"]: key += category + str(entry.get("name",""))
	if entry.get("kind") == "R": key += str(entry.get("value")) + str(entry.get("resistance_tolerance"))
	if not thumbnail_cache.has(key): thumbnail_cache[key] = Visual.preview(entry)
	return thumbnail_cache[key]

func _match_value(entry: Dictionary, raw: String, comparison: int) -> bool:
	if not entry.has("value"):return false
	var unit := str(entry.get("unit",""))
	var key := unit+"\n"+raw
	if not parsed_filters.has(key):parsed_filters[key]=Values.parse(raw.replace(",",""),unit)
	var parsed: Dictionary=parsed_filters[key]
	if not parsed.ok:return false
	var actual := float(entry.value)
	var target := float(parsed.value)
	var equal := absf(actual-target)<=maxf(absf(target),absf(actual))*1e-10
	return equal or (comparison<0 and actual<target) or (comparison>0 and actual>target)

func _filter() -> void:
	if not state.pending_id.is_empty():return
	var raw: String=state.search.strip_edges()
	var needle := raw.to_lower()
	matches.clear()
	parsed_filters.clear()
	for id in grouped:
		var entry: Dictionary=catalog[id]
		if state.family!="All" and _family(entry)!=state.family:continue
		var adjustable: bool=entry.get("kind","") in ["variable_resistor","variable_cap","variable_inductor","pot"]
		if passive_filter=="Adjustable" and not adjustable:continue
		if passive_filter=="Fixed value" and entry.get("kind","") not in ["R","C","polar_cap","L"]:continue
		var text_match := needle.is_empty() or str(card_index[id]).to_lower().contains(needle)
		for member in grouped[id]:
			var option: Dictionary=catalog[member]
			if not text_match and not _match_value(option,raw,0):continue
			if not minimum_filter.text.strip_edges().is_empty() and not _match_value(option,minimum_filter.text,1):continue
			if not maximum_filter.text.strip_edges().is_empty() and not _match_value(option,maximum_filter.text,-1):continue
			matches.append(id)
			break
	matches.sort_custom(func(a,b):
		var first: Dictionary=catalog[a]
		var second: Dictionary=catalog[b]
		if _family(first)!=_family(second):return _family(first)<_family(second)
		if str(first.get("unit",""))!=str(second.get("unit","")):return str(first.get("unit",""))<str(second.get("unit",""))
		if float(first.get("value",-1.0))!=float(second.get("value",-1.0)):return float(first.get("value",-1.0))<float(second.get("value",-1.0))
		return str(a)<str(b))
	_render_page()

func _change_page(delta: int) -> void:
	if not state.pending_id.is_empty():return
	page+=delta
	_render_page()

func _render_page() -> void:
	var pages := maxi(1,ceili(float(matches.size())/PAGE_SIZE))
	page=clampi(page,0,pages-1)
	for child in products.get_children():
		products.remove_child(child)
		child.queue_free()
	product_buttons.clear();card_counts.clear()
	for index in range(page*PAGE_SIZE,mini(matches.size(),(page+1)*PAGE_SIZE)):
		var id: String=matches[index]
		var entry: Dictionary=catalog[id]
		var item := _button(products,"",func():_select(str(id)))
		item.toggle_mode=true
		item.custom_minimum_size=Vector2(218,108);item.size_flags_horizontal=Control.SIZE_EXPAND_FILL;item.alignment=HORIZONTAL_ALIGNMENT_LEFT
		item.tooltip_text="%s · %s"%[entry.get("name",id),entry.get("rarity","Common")]
		item.accessibility_name=item.tooltip_text;product_buttons[id]=item
		var row := HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE;item.add_child(row);row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);row.offset_left=12;row.offset_right=-12;row.offset_top=10;row.offset_bottom=-10;row.add_theme_constant_override("separation",12)
		var artwork_entry:=entry
		if id=="c0.1":
			artwork_entry=entry.duplicate();artwork_entry.passive_family="ceramic"
		_icon(row,artwork_entry,64)
		var text := VBoxContainer.new();text.mouse_filter=Control.MOUSE_FILTER_IGNORE;text.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(text)
		var name_label := _label(text,_product_name(id),16)
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		name_label.custom_minimum_size.y = 24
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var amount := _label(text,"",14);amount.mouse_filter=Control.MOUSE_FILTER_IGNORE;card_counts[id]=amount
		amount.autowrap_mode=TextServer.AUTOWRAP_OFF;amount.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;amount.max_lines_visible=2

		for child in text.get_children():child.mouse_filter=Control.MOUSE_FILTER_IGNORE
	empty.text="No components match. Try another search, unit, range or family."
	empty.visible=matches.is_empty()
	page_status.text="%d / %d · %d results" %[page+1,pages,matches.size()]
	previous_page.disabled=page==0
	next_page.disabled=page+1>=pages
	if not state.selected_id.is_empty() and not product_buttons.has(state.selected_id):
		state.selected_id="";state.invalidate_confirmation();restock_id=""
		for child in details.get_children():details.remove_child(child);child.queue_free()
		ownership=null;buy=null;quantity=null;rating_fields.clear()
	elif product_buttons.has(state.selected_id):
		product_buttons[state.selected_id].set_pressed_no_signal(true)
	refresh_snapshot()

func restock(id: String) -> void:
	if not state.pending_id.is_empty() or not restock_quote.is_valid(): return
	for representative in grouped:
		if id not in grouped[representative]: continue
		var search := find_child("ComponentSearch", true, false) as LineEdit
		search.text = ""
		search.text_changed.emit("")
		categories.select(0)
		categories.item_selected.emit(0)
		minimum_filter.text="";maximum_filter.text=""
		passive_types.select(0);passive_filter="All types"
		_filter()
		var index := matches.find(representative)
		if index<0:return
		page=floori(float(index)/PAGE_SIZE)
		_render_page()
		state.quantity_text = "1"
		_select(representative, id)
		quantity.grab_focus()
		return

func _select(id: String, exact_id := "") -> void:
	if not state.pending_id.is_empty() or not catalog.has(id) or not product_buttons.has(id) or not product_buttons[id].visible:return
	inspector.show()
	restock_id = exact_id
	state.selected_id=id;state.fields={};state.invalidate_confirmation();rating_fields.clear();purchase_variant=""
	for product_id in product_buttons:product_buttons[product_id].set_pressed_no_signal(product_id==id)
	for child in details.get_children():details.remove_child(child);child.queue_free()
	var entry: Dictionary=catalog[id if exact_id.is_empty() else exact_id]
	var head := HBoxContainer.new();head.add_theme_constant_override("separation",12);details.add_child(head);rating_picture=_icon(head,entry,85)
	var text := VBoxContainer.new();text.size_flags_horizontal=Control.SIZE_EXPAND_FILL;head.add_child(text)
	_label(text,_product_name(id) if exact_id.is_empty() else str(entry.name),22)
	_label(text,"%s · %s"%[entry.get("rarity","Common"),entry.get("category") if _family(entry)==CUSTOM_FAMILY else _family(entry)],14)
	var kind := str(entry.get("kind",""))
	var guide_button := _button(details,"Guide",func():_show_guide(id if exact_id.is_empty() else exact_id, entry))
	guide_button.accessibility_name="Guide for "+str(entry.name)
	band_legend = null
	if kind == "R" and exact_id.is_empty():
		_label(details, "Color bands", 14)
		band_legend = _label(details, "", 14)
		band_legend.autowrap_mode = TextServer.AUTOWRAP_OFF
		band_legend.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		band_legend.max_lines_visible = 1
	_label(details, "%d pins" % entry.get("pins",[]).size(), 14)
	if kind!="C" or not exact_id.is_empty():_label(details,str(entry.get("rating","")),14)
	ownership=_label(details,"")
	var description: Dictionary=describe.call(id) if describe.is_valid() else {}
	var specs: Array=description.get("fields",[]) if exact_id.is_empty() else []
	if kind in ["C","polar_cap"] and exact_id.is_empty():
		_capacitor_controls(id)
		specs=[]
	if entry.get("led_color_option",false) and exact_id.is_empty():
		_led_controls(id)
		specs=[]
	if kind in ["variable_resistor","variable_cap","variable_inductor","pot","io_slider"] and exact_id.is_empty():
		_adjustable_controls(entry)
		specs=[]
	if kind=="portable_source" and entry.get("source_mode","") in ["battery_adjustable","battery_generator_adjustable"] and exact_id.is_empty():
		_adjustable_controls(entry)
		specs=specs.filter(func(spec):return spec.get("key","")=="frequency")
	if specs.is_empty() and (not exact_id.is_empty() or (kind not in ["C","polar_cap","variable_resistor","variable_cap","variable_inductor","pot","io_slider","portable_source"] and not entry.get("led_color_option",false))):_label(details,"Fixed specification · sold as listed",14)
	for spec in specs:
		var key := str(spec.get("key",""))
		if key.is_empty():continue
		if kind == "R" and key == "resistance_tolerance":
			_label(details, "Resistance tolerance", 14)
			var tolerance := OptionButton.new()
			tolerance.accessibility_name = "Resistance tolerance"
			tolerance.add_item("1%")
			tolerance.add_item("5%")
			var parsed := Values.parse(spec.default, str(spec.unit))
			tolerance.select(0 if parsed.ok and is_equal_approx(float(parsed.value), .01) else 1)
			state.fields[key] = .01 if tolerance.selected == 0 else .05
			rating_fields.append(tolerance)
			details.add_child(tolerance)
			tolerance.item_selected.connect(func(index: int):
				state.fields["resistance_tolerance"] = .01 if index == 0 else .05
				_requote())
			continue
		_label(details,str(spec.get("label",key))+(" ("+str(spec.unit)+")" if not str(spec.get("unit","")).is_empty() else ""),14)
		var choices: Array = []
		if kind == "R":
			match key:
				"value": choices = _preferred_values(["resistor"])
				"power_rating_w": choices = preload("res://scripts/physical_resistors.gd").POWER_RATINGS.duplicate()
		if kind == "V" and key == "value": choices = [1.5,3.0,3.7,4.5,5.0,6.0,9.0,12.0,24.0]
		if kind == "L" and key == "value": choices = _preferred_values(["rf_inductor","choke"])
		if kind == "pot" and key == "value": choices = _preferred_values(["resistor"])
		if kind == "photoresistor" and key in ["light_resistance","dark_resistance"]: choices = _preferred_values(["resistor"])
		if not choices.is_empty():
			choices.sort()
			var slider := HSlider.new()
			slider.custom_minimum_size.y = 36
			slider.accessibility_name = str(spec.get("label",key))
			slider.max_value=choices.size()-1
			slider.step=1
			var default := Values.parse(spec.default, str(spec.unit))
			var selected := _nearest_choice(choices,float(default.value)) if default.ok else 0
			slider.value=selected
			state.fields[key] = choices[selected]
			var format_choice := func(index: int) -> String:
				return Values.format_value(float(choices[index]),str(spec.unit))
			var current := _label(details,format_choice.call(selected),15)
			rating_fields.append(slider)
			details.add_child(slider)
			slider.value_changed.connect(func(index: float):
				state.fields[key]=choices[int(index)]
				current.text=format_choice.call(int(index))
				_requote())
			continue
		var parsed:=Values.parse(spec.get("default",0),str(spec.get("unit","")))
		if not parsed.ok:continue
		var low:=float(spec.get("minimum",0.0));var high:=float(spec.get("maximum",100.0))
		var logarithmic:=low>0.0 and high/low>1000.0
		var input:=HSlider.new();input.custom_minimum_size.y=36;input.min_value=0;input.max_value=1000;input.step=1
		input.accessibility_name=str(spec.get("label",key));input.tooltip_text=str(spec.get("help",""));details.add_child(input);rating_fields.append(input)
		var position:=log(float(parsed.value)/low)/log(high/low) if logarithmic else (float(parsed.value)-low)/maxf(high-low,1e-30)
		input.set_value_no_signal(clampf(position*1000.0,0,1000))
		var current:=_label(details,Values.format_value(float(parsed.value),str(spec.get("unit",""))),15)
		state.fields[key]=float(parsed.value)
		input.value_changed.connect(func(position_value: float):
			var fraction:=position_value/1000.0
			var value:=low*pow(high/low,fraction) if logarithmic else lerpf(low,high,fraction)
			if key in ["primary_turns","secondary_turns","steps"]:value=roundf(value)
			else:value=Values.round_slider_value(value)
			state.fields[key]=value;current.text=Values.format_slider_value(value,str(spec.get("unit","")));_requote())
	var count_label := _label(details,"Quantity · "+state.quantity_text,14)
	quantity=HSlider.new();quantity.name="PurchaseQuantity";quantity.accessibility_name="Purchase quantity in whole units";quantity.custom_minimum_size.y=36
	quantity.min_value=1;quantity.max_value=20;quantity.step=1;quantity.value=clampi(int(state.quantity_text),1,20);details.add_child(quantity)
	state.quantity_text=str(int(quantity.value))
	count_label.text="Quantity · "+state.quantity_text
	quantity.value_changed.connect(func(value: float):
		state.quantity_text=str(int(value))
		count_label.text="Quantity · "+state.quantity_text
		_requote())
	total=_label(details,"",20)
	buy=_button(details,"Review purchase",_review_or_purchase);buy.name="ConfirmPurchase"
	refresh_snapshot();_requote()

func _preferred_values(families: Array) -> Array:
	var values: Array=[]
	for entry in catalog.values():
		if str(entry.get("passive_family","")) not in families:continue
		var value: float=float(entry.value)
		if not values.has(value):values.append(value)
	if values.is_empty() and families==["resistor"]:values=Bands.ratings()
	values.sort()
	return values

func _nearest_choice(choices: Array,value: float) -> int:
	var best:=0
	var difference:=INF
	for i in choices.size():
		var candidate:=float(choices[i])
		var distance:=absf(candidate-value)/maxf(maxf(absf(candidate),absf(value)),1e-30)
		if distance<difference:difference=distance;best=i
	return best

func _capacitor_controls(id: String) -> void:
	var variants: Array=[]
	for member in grouped[id]:
		if catalog[member].has("passive_family"):variants.append(member)
	if variants.is_empty():variants=grouped[id].duplicate()
	variants.sort_custom(func(a,b):return float(catalog[a].value)<float(catalog[b].value))
	var values: Array=variants.map(func(member):return float(catalog[member].value))
	var selected:=_nearest_choice(values,1e-7)
	_label(details,"Capacitance",14)
	var current:=_label(details,Values.format_value(values[selected],"F"),15)
	var slider:=HSlider.new();slider.name="CapacitanceRating";slider.accessibility_name="Capacitance rating"
	slider.custom_minimum_size.y=36;slider.max_value=variants.size()-1;slider.step=1;slider.value=selected
	details.add_child(slider);rating_fields.append(slider)
	purchase_variant=str(variants[selected])
	rating_picture.texture=_thumbnail(catalog[purchase_variant])
	var rating:=_label(details,"",14)
	var voltage_label:=_label(details,"",15)
	var voltage:=HSlider.new();voltage.name="CapacitorVoltage";voltage.accessibility_name="Capacitor maximum voltage";voltage.custom_minimum_size.y=36
	voltage.min_value=1;voltage.max_value=1000;voltage.step=.1;voltage.value=float(catalog[purchase_variant].get("max_voltage",25.0))
	details.add_child(voltage);rating_fields.append(voltage)
	state.fields["max_voltage"]=voltage.value;voltage_label.text="Maximum voltage · %s V"%str(voltage.value)
	var update_rating:=func():
		var description:=str(catalog[purchase_variant].get("rating",""))
		var separator:=description.find(" · ")
		rating.text=description.substr(separator+3) if separator>=0 else description
	update_rating.call()
	voltage.value_changed.connect(func(value: float):state.fields["max_voltage"]=value;voltage_label.text="Maximum voltage · %s V"%str(value);_requote())
	slider.value_changed.connect(func(index: float):
		purchase_variant=str(variants[int(index)])
		current.text=Values.format_value(values[int(index)],"F")
		update_rating.call()
		rating_picture.texture=_thumbnail(catalog[purchase_variant])
		_requote())

func _adjustable_controls(entry: Dictionary) -> void:
	var kind:=str(entry.kind)
	var families: Array=["resistor"]
	if kind=="variable_cap":families=["ceramic","film","electrolytic","bipolar","supercap"]
	elif kind=="variable_inductor":families=["rf_inductor","choke"]
	var choices:=_preferred_values(families)
	if kind=="portable_source":
		choices=[]
		for index in 61:choices.append(float(index)*.5)
	else:choices.push_front(0.0)
	if choices.size()<2:return
	var minimum_index:=_nearest_choice(choices,float(entry.get("minimum",0.0)))
	var maximum_index:=_nearest_choice(choices,float(entry.get("maximum",30.0) if kind=="portable_source" else entry.value))
	minimum_index=mini(minimum_index,maximum_index)
	var unit:=str(entry.unit)
	_label(details,"Adjustment range",14)
	var minimum_label:=_label(details,"",15)
	var minimum:=HSlider.new();minimum.name="MinimumRating";minimum.accessibility_name="Minimum rating"
	minimum.custom_minimum_size.y=36;minimum.max_value=choices.size()-1;minimum.step=1;minimum.value=minimum_index
	details.add_child(minimum);rating_fields.append(minimum)
	var maximum_label:=_label(details,"",15)
	var maximum:=HSlider.new();maximum.name="MaximumRating";maximum.accessibility_name="Maximum rating"
	maximum.custom_minimum_size.y=36;maximum.max_value=choices.size()-1;maximum.step=1
	if kind in ["pot","io_slider"]:maximum.min_value=1
	maximum.value=maximum_index
	details.add_child(maximum);rating_fields.append(maximum)
	var steps_label:=_label(details,"",15)
	var steps:=HSlider.new();steps.name="AdjustmentSteps";steps.accessibility_name="Number of adjustment steps"
	steps.custom_minimum_size.y=36;steps.min_value=1;steps.max_value=100;steps.step=1;steps.value=clampi(int(entry.get("steps",60 if kind=="portable_source" else 20)),1,100)
	details.add_child(steps);rating_fields.append(steps)
	if kind=="variable_cap":
		var voltage_label:=_label(details,"Maximum voltage · "+str(float(entry.get("max_voltage",50.0)))+" V",15)
		var voltage:=HSlider.new();voltage.name="CapacitorVoltage";voltage.accessibility_name="Capacitor maximum voltage";voltage.custom_minimum_size.y=36;voltage.min_value=1;voltage.max_value=1000;voltage.step=.1;voltage.value=float(entry.get("max_voltage",50.0))
		details.add_child(voltage);rating_fields.append(voltage);state.fields["max_voltage"]=voltage.value
		voltage.value_changed.connect(func(value: float):state.fields["max_voltage"]=value;voltage_label.text="Maximum voltage · "+str(value)+" V";_requote())
	var update:=func():
		var low:=float(choices[int(minimum.value)])
		var high:=float(choices[int(maximum.value)])
		minimum_label.text="Minimum · "+Values.format_value(low,unit)
		maximum_label.text="Maximum · "+Values.format_value(high,unit)
		steps_label.text="Steps · "+str(int(steps.value))
		state.fields["minimum"]=low;state.fields["value"]=high
		state.fields["steps"]=int(steps.value)
		if kind not in ["pot","io_slider","portable_source"]:
			state.fields["initial"]=low
			state.fields["step"]=maxf(1e-30,(high-low)/steps.value)
	minimum.value_changed.connect(func(_value: float):
		if minimum.value>maximum.value:maximum.set_value_no_signal(minimum.value)
		update.call();_requote())
	maximum.value_changed.connect(func(_value: float):
		if maximum.value<minimum.value:minimum.set_value_no_signal(maximum.value)
		update.call();_requote())
	steps.value_changed.connect(func(_value: float):update.call();_requote())
	update.call()

func _led_controls(id: String) -> void:
	_label(details,"LED color",14)
	var ids: Array=grouped[id].duplicate()
	ids.sort_custom(func(a,b):return str(catalog[a].name)<str(catalog[b].name))
	var selector:=OptionButton.new();selector.name="LEDColor";selector.accessibility_name="LED color"
	for member in ids:selector.add_item(str(catalog[member].name).trim_suffix(" LED"))
	var selected:=ids.find("led")
	if selected<0:selected=0
	selector.select(selected);purchase_variant=str(ids[selected])
	rating_picture.texture=_thumbnail(catalog[purchase_variant])
	details.add_child(selector);rating_fields.append(selector)
	for specification in [["max_voltage","Maximum voltage"," V",5.0,1.0,100.0],["brightness","Maximum brightness","×",1.0,1.0,100.0]]:
		var key: String=specification[0]
		var caption:=_label(details,"",15)
		var slider:=HSlider.new();slider.name="LED_"+key;slider.accessibility_name=str(specification[1]);slider.custom_minimum_size.y=36
		slider.min_value=float(specification[4]);slider.max_value=float(specification[5]);slider.step=1;slider.value=float(specification[3]);details.add_child(slider);rating_fields.append(slider)
		state.fields[key]=slider.value
		caption.text=str(specification[1])+" · "+str(int(slider.value))+str(specification[2])
		slider.value_changed.connect(func(value: float):
			state.fields[key]=value;caption.text=str(specification[1])+" · "+str(int(value))+str(specification[2]);_requote())
	selector.item_selected.connect(func(index: int):
		purchase_variant=str(ids[index]);rating_picture.texture=_thumbnail(catalog[purchase_variant]);_requote())

func _show_guide(type_id: String, entry: Dictionary) -> void:
	if is_instance_valid(guide_overlay):return
	guide_focus=get_viewport().gui_get_focus_owner()
	guide_overlay=ColorRect.new()
	guide_overlay.color=Color(0,0,0,.60)
	guide_overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	modal_host.add_child(guide_overlay)
	guide_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	guide_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",Tokens.surface(Tokens.SURFACE))
	panel.custom_minimum_size=Vector2(clampf(modal_host.size.x-54,0,740),clampf(modal_host.size.y-54,0,660))
	center.add_child(panel)
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation",12)
	panel.add_child(contents)
	var heading := HBoxContainer.new()
	contents.add_child(heading)
	_icon(heading,entry,58)
	var labels := VBoxContainer.new()
	labels.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.add_child(labels)
	labels.add_child(UI.text("COMPONENT GUIDE","MutedLabel"))
	labels.add_child(UI.text(str(entry.get("name","Component")),"SubtitleLabel"))
	var close := UI.action("Close","close",close_guide)
	close.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	heading.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.focus_mode=Control.FOCUS_ALL
	contents.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	body.add_child(UI.text("Breadboard preview", "SubtitleLabel"))
	var preview := GuidePreview.new()
	preview.configure(type_id, entry, guide_definitions)
	body.add_child(preview)
	body.add_child(UI.text("Numbered arrows point to the mounted terminals. The terminal names are listed below.", "MutedLabel"))
	var lesson := GuideContent.lesson(entry)
	body.add_child(UI.text("What it does", "SubtitleLabel"))
	body.add_child(UI.text(str(lesson[0])))
	body.add_child(UI.text("How to use it", "SubtitleLabel"))
	body.add_child(UI.text(str(lesson[1])))
	var exercise := GuideContent.exercise(entry)
	if not exercise.is_empty():
		body.add_child(UI.text("Try it in the simulator", "SubtitleLabel"))
		body.add_child(UI.text(exercise))
	var pin_roles := GuideContent.pin_roles(entry)
	if not pin_roles.is_empty():
		body.add_child(UI.text("Pin reference", "SubtitleLabel"))
		for pin in entry.get("pins", []):
			if pin_roles.has(pin):
				body.add_child(UI.text("%s  ·  %s" % [pin, pin_roles[pin]]))
	var rating := str(entry.get("rating", ""))
	if not rating.is_empty():
		body.add_child(UI.text("Model details", "SubtitleLabel"))
		body.add_child(UI.text(rating))
	close.focus_next=close.get_path_to(scroll)
	close.focus_previous=close.focus_next
	scroll.focus_next=scroll.get_path_to(close)
	scroll.focus_previous=scroll.focus_next
	close.grab_focus()

func close_guide() -> bool:
	if not is_instance_valid(guide_overlay):return false
	guide_overlay.hide()
	guide_overlay.queue_free()
	guide_overlay=null
	if is_instance_valid(guide_focus):guide_focus.grab_focus()
	guide_focus=null
	return true

func _requote() -> void:
	state.invalidate_confirmation();last_quote={}
	if not is_instance_valid(buy):return
	buy.text="Review purchase";buy.disabled=true
	var error := State.quantity_error(state.quantity_text)
	if not error.is_empty():total.text=error;return
	if not quote.is_valid():total.text="Pricing unavailable. Reopen when the host is ready.";return
	# Raw field strings go to the canonical service. No electrical unit parser here.
	last_quote=quote.call(purchase_variant,state.fields.duplicate(true),int(state.quantity_text)) if not purchase_variant.is_empty() else (quote.call(state.selected_id,state.fields.duplicate(true),int(state.quantity_text)) if restock_id.is_empty() else restock_quote.call(restock_id,{},int(state.quantity_text)))
	if not last_quote.get("ok",false):total.text=str(last_quote.get("error","This specification is unavailable."));return
	_refresh_ownership(str(last_quote.get("id",state.selected_id)))
	if is_instance_valid(band_legend):
		var entry: Dictionary = catalog[state.selected_id].duplicate()
		entry.value = state.fields.get("value", entry.value)
		entry.resistance_tolerance = state.fields.get("resistance_tolerance", .05)
		rating_picture.texture = _thumbnail(entry)
		var names := PackedStringArray()
		for band in Bands.bands(float(entry.value), float(entry.resistance_tolerance)): names.append(band.name.capitalize())
		band_legend.text = " · ".join(names)
		band_legend.tooltip_text = band_legend.text
	total.text="$%d total · %d × $%d"%[int(last_quote.get("total",0)),int(state.quantity_text),int(last_quote.get("unit_price",0))]
	buy.disabled=not state.pending_id.is_empty()

func _review_or_purchase() -> void:
	if not state.pending_id.is_empty() or buy.disabled:return
	if state.confirmation.is_empty():
		# Confirm the exact validated intent. Any edit invalidates this confirmation.
		if not last_quote.get("intent") is Dictionary:return
		state.confirmation=last_quote.duplicate(true)
		buy.text="Confirm · buy %s for $%d"%[state.quantity_text,int(last_quote.get("total",0))]
		return
	var intent: Dictionary=state.confirmation.intent.duplicate(true)
	var request_id: String=state.begin_request()
	if request_id.is_empty():return
	_set_pending(true)
	_message("Sending purchase to the host…",false)
	purchase_requested.emit(request_id,intent)

func complete_purchase(request_id: String, result: Dictionary) -> void:
	# Only the adapter processing the matching authoritative response calls this.
	if not state.finish_request(request_id):return
	_set_pending(false);refresh_snapshot();_requote()
	_message(str(result.get("message", "Purchase saved." if result.get("ok",false) else "Purchase could not be saved.")),not result.get("ok",false))

func _set_pending(value: bool) -> void:
	if is_instance_valid(quantity):quantity.editable=not value
	for field in rating_fields:
		if field is LineEdit or field is Slider: field.editable = not value
		else: field.disabled = value
	for item in product_buttons.values():item.disabled=value
	if is_instance_valid(buy):
		buy.disabled=value
		if value:buy.text="Awaiting host confirmation…"

func _message(text: String, failed: bool) -> void:
	feedback.text=("Purchase failed · " if failed else "")+text;feedback.show()
	feedback.add_theme_color_override("font_color",Color("ffc6be") if failed else Color("b5f1d2"))

func refresh_snapshot() -> void:
	var view: Dictionary=snapshot.call() if snapshot.is_valid() else {}
	# Unlimited status must come from the host policy snapshot, never a UI flag.
	var policy: Dictionary=view.get("economy",{})
	balance.text="$∞" if policy.get("ok",false) and policy.get("unlimited_purchases",false) else "$%s"%_commas(int(view.get("dollars",0)))
	if view.is_empty():balance.text="Funds unavailable"
	_refresh_ownership(str(last_quote.get("id",state.selected_id)))
	for id in card_counts:
		var owned := 0
		for member in grouped[id]: owned += int(view.get("loose_inventory",view.get("inventory",{})).get(member,0))
		card_counts[id].text="$%d · Loose %d\n%s"%[int(catalog[id].get("price",0)),owned,catalog[id].get("rarity","Common")]

func _refresh_ownership(component_id: String) -> void:
	if not is_instance_valid(ownership):return
	var view: Dictionary=snapshot.call() if snapshot.is_valid() else {}
	var total := int(view.get("inventory",{}).get(component_id,0))
	var loose := int(view.get("loose_inventory",view.get("inventory",{})).get(component_id,0))
	var display_id: String=purchase_variant if not purchase_variant.is_empty() else str(state.selected_id)
	ownership.text="Loose: %d · Total owned: %d · Kit space: %d each" % [loose,total,int(catalog.get(display_id,{}).get("space",0))]

func _resize_layout() -> void:
	if is_instance_valid(layout):
		layout.vertical=size.x<640
		inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL if layout.vertical else Control.SIZE_FILL

func _resize_columns() -> void:
	products.columns = clampi(floori((catalog_scroll.size.x - 8) / 228.0), 1, 5)

func _commas(amount: int) -> String:
	var digits := str(amount);var result := ""
	while digits.length()>3:
		result=","+digits.right(3)+result;digits=digits.left(-3)
	return digits+result
