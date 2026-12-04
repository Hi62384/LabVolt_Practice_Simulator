extends PanelContainer
signal action_requested(operation: String, payload: Dictionary)
const UI = preload("res://scripts/ui/design_system/widgets.gd")
const Debug = preload("res://scripts/electronics/circuit_workspace/debug_instruments.gd")
const Values = preload("res://scripts/electronics/component_values/values.gd")
const Guide = preload("res://scripts/electronics/component_shop_ui/guide_content.gd")
var content: VBoxContainer
var validator := Callable()
var selected := {}
var passive_model := {}
var passive_readout: Label

static func _property_choices(entry: Dictionary,key: String) -> Array:
	var kind:=str(entry.get("kind",""))
	if kind=="R" and key=="power_rating_w":return preload("res://scripts/physical_resistors.gd").POWER_RATINGS.duplicate()
	if kind=="R" and key=="resistance_tolerance":return [.01,.05]
	if kind=="LED" and key in ["max_voltage","brightness"]:
		var ratings: Array=[]
		for index in range(1,101):ratings.append(float(index))
		return ratings
	var families: Array=[]
	if kind=="photoresistor" and key in ["light_resistance","dark_resistance"]:families=["resistor"]
	if key in ["minimum","value"]:
		if kind in ["R","pot","io_slider","variable_resistor"]:families=["resistor"]
		elif kind in ["L","variable_inductor"]:families=["rf_inductor","choke"]
		elif kind in ["C","polar_cap"]:families=[str(entry.get("passive_family","ceramic"))]
		elif kind=="variable_cap":families=["ceramic","film","electrolytic","bipolar","supercap"]
	if key=="steps":
		var steps: Array=[]
		for index in range(1,101):steps.append(float(index))
		return steps
	if families.is_empty():return []
	var result: Array=[]
	for candidate in preload("res://scripts/electronics/component_values/passive_catalog.gd").entries().values():
		if candidate.get("passive_family","") in families and not result.has(candidate.value):result.append(candidate.value)
	if key=="minimum":result.append(0.0)
	result.sort();return result

func _ready() -> void:
	custom_minimum_size.x=260
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	content=VBoxContainer.new()
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	hide()

func bind_wire(index: int,wire: Array,color: Color) -> void:
	selected={"id":"wire:"+str(index)};passive_model={};passive_readout=null
	for child in content.get_children():content.remove_child(child);child.queue_free()
	show();content.add_child(UI.header("Wire","Selected wire",clear_selection))
	content.add_child(UI.badge("%s ↔ %s"%[wire[0],wire[1]],"circuit"))
	content.add_child(UI.text("Wire color"))
	var picker:=ColorPickerButton.new();picker.name="SelectedWireColor";picker.accessibility_name="Selected wire color";picker.color=color;picker.edit_alpha=false;picker.custom_minimum_size.y=42;content.add_child(picker)
	picker.color_changed.connect(func(value: Color):action_requested.emit("wire_color",{"index":index,"color":value}))

func bind_selection(part: Dictionary, definition: Dictionary = {}, edit_validator: Callable = Callable(), read_only_nominal := false, allow_passive_configuration := false) -> void:
	selected=part.duplicate(true);validator=edit_validator
	passive_model={};passive_readout=null
	for child in content.get_children():content.remove_child(child);child.queue_free()
	if part.is_empty():hide();return
	show()
	var kind := str(part.get("type",""))
	content.add_child(UI.header(str(definition.get("name",kind)),"Selected component",clear_selection))
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(0,80)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture = preload("res://scripts/electronics/component_shop_ui/catalog_presentation.gd").preview(definition)
	content.add_child(picture)
	var specification := UI.text(str(definition.get("rating","")),"MutedLabel")
	specification.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(specification)
	if part.has("a") and part.has("b"):
		var labels := preload("res://scripts/electronics_catalog.gd").polarity_labels(definition)
		var pins := preload("res://scripts/breadboard_model.gd").pins(part)
		if not labels.is_empty() and pins.size()==2:
			for index in 2:
				content.add_child(UI.text("%s · %s" % [definition.pins[index],pins[index]]))
		else:
			content.add_child(UI.badge("%s ↔ %s"%[part.a,part.b],"circuit"))
	var properties := Values.editable_fields(definition) if allow_passive_configuration else Values.fields(definition)
	if allow_passive_configuration and definition.get("led_color_option",false):
		var catalog: Dictionary=preload("res://scripts/electronics_catalog.gd").all()
		var colors: Array=catalog.keys().filter(func(id):return catalog[id].get("led_color_option",false))
		colors.sort_custom(func(a,b):return str(catalog[a].name)<str(catalog[b].name))
		content.add_child(UI.text("LED color"))
		var selector:=OptionButton.new();selector.name="LEDColor";selector.accessibility_name="LED color"
		for id in colors:
			selector.add_item(str(catalog[id].name).trim_suffix(" LED"))
			if catalog[id].get("color","")==definition.get("color",""):selector.select(selector.item_count-1)
		content.add_child(selector)
		selector.item_selected.connect(func(index: int):
			if not validator.is_valid():return
			var result: Dictionary=validator.call(selected.duplicate(true),"color",str(colors[index]))
			if result.get("ok",false):action_requested.emit("property",{"id":selected.get("id",""),"key":"color","value":result.value}))
	if preload("res://scripts/electronics/component_values/adjustable_passive.gd").supports(definition):
		passive_model=definition.duplicate(true)
		passive_readout=UI.text("Current value · "+preload("res://scripts/electronics/component_values/adjustable_passive.gd").display(definition,part))
		content.add_child(passive_readout)
		var direct:=HSlider.new();direct.accessibility_name="Current adjustment";direct.min_value=0;direct.max_value=1;direct.step=1.0/maxf(1.0,float(definition.get("steps",20)));direct.value=clampf(float(part.get("setting",.5)),0,1);content.add_child(direct)
		direct.value_changed.connect(func(value: float):
			var actual:=lerpf(float(definition.minimum),float(definition.value),value)
			passive_readout.text="Current value · "+Values.format_value(actual,str(definition.unit))
			action_requested.emit("passive_value",{"id":part.id,"raw":str(actual)}))
	var debug_settings := Debug.settings(kind)
	for key in debug_settings:
		var value: Variant=part.get("debug",{}).get(key,debug_settings[key])
		if Debug.CHOICES.has(key):
			_add_debug_choice(key,value)
			continue
		var field := UI.field(key.capitalize(),str(value))
		field.get_node("Input").text=str(value)
		content.add_child(field)
		field.get_node("Input").text_submitted.connect(func(value: String):_submit_property(key,value,field))
	var passive_fields := {}
	for key in properties:
		var spec: Dictionary=properties[key]
		var raw: Variant=part.get(key,definition.get(key,spec.get("default","")))
		var read_only_field: bool = (not passive_model.is_empty() and not allow_passive_configuration) or read_only_nominal and (key=="value" or (key=="frequency" and definition.get("kind","")=="portable_source"))
		if read_only_field:raw=definition.get(key,raw)
		var display := Values.format_value(float(raw),str(spec.get("unit",""))) if raw is float or raw is int else str(raw)
		if read_only_field:
			content.add_child(UI.text("%s · %s" % [spec.get("label",key),display]))
			continue
		var caption:=UI.text(str(spec.get("label",key))+" · "+display);content.add_child(caption)
		var choices:=_property_choices(definition,str(key))
		var low:=float(spec.minimum);var high:=float(spec.maximum)
		var logarithmic:=low>0.0 and high/low>1000.0
		var slider:=HSlider.new();slider.name="Property_"+str(key);slider.accessibility_name=str(spec.get("label",key));slider.min_value=0;slider.max_value=choices.size()-1 if not choices.is_empty() else 1000;slider.step=1;slider.custom_minimum_size.y=36;content.add_child(slider)
		var position:=0.0
		if not choices.is_empty():
			var difference:=INF
			for index in choices.size():
				var distance:=absf(float(choices[index])-float(raw))/maxf(maxf(absf(float(choices[index])),absf(float(raw))),1e-30)
				if distance<difference:difference=distance;position=index
		else:position=(log(float(raw)/low)/log(high/low) if logarithmic else (float(raw)-low)/maxf(high-low,1e-30))*1000.0
		slider.set_value_no_signal(clampf(position,0,slider.max_value))
		if not passive_model.is_empty():passive_fields[key]=float(raw)
		slider.value_changed.connect(func(index: float):
			var fraction:=index/1000.0
			var value:=float(choices[int(index)]) if not choices.is_empty() else low*pow(high/low,fraction) if logarithmic else lerpf(low,high,fraction)
			if key in ["steps","primary_turns","secondary_turns"]:value=roundf(value)
			else:value=Values.round_slider_value(value)
			caption.text=str(spec.get("label",key))+" · "+Values.format_slider_value(value,str(spec.get("unit","")))
			if not passive_model.is_empty():passive_fields[key]=value
			elif validator.is_valid():
				var result: Dictionary=validator.call(selected.duplicate(true),str(key),str(value))
				if result.get("ok",false):action_requested.emit("property",{"id":selected.get("id",""),"key":key,"value":result.value}))
	if not passive_fields.is_empty():
		content.add_child(UI.action("Apply range and initial value","check",func():
			var settings := {}
			for key in passive_fields:settings[key]=passive_fields[key]
			action_requested.emit("passive_config",{"id":part.id,"settings":settings})))
	var actions := HFlowContainer.new();content.add_child(actions)
	if not definition.is_empty():
		# Reuse the existing component-store lessons without leaving the editor.
		var guide_section := VBoxContainer.new()
		guide_section.visible = false
		content.add_child(guide_section)
		actions.add_child(UI.action("Guide","info",func():guide_section.visible = not guide_section.visible))
		for line in Guide.lesson(definition):
			var paragraph := UI.text(str(line),"MutedLabel")
			paragraph.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			guide_section.add_child(paragraph)
		var exercise: String = Guide.exercise(definition)
		if not exercise.is_empty():
			guide_section.add_child(UI.text("Practice","MutedLabel"))
			var tip := UI.text(exercise,"MutedLabel")
			tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			guide_section.add_child(tip)
		var roles: Dictionary = Guide.pin_roles(definition)
		if not roles.is_empty():
			guide_section.add_child(UI.text("Pin roles","MutedLabel"))
			for pin in roles:
				var role := UI.text("%s · %s" % [pin,roles[pin]],"MutedLabel")
				role.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				guide_section.add_child(role)
	actions.add_child(UI.action("Rotate","refresh",func():action_requested.emit("rotate",{"id":part.get("id","")})))
	actions.add_child(UI.action("Copy","plus",func():action_requested.emit("copy",{"id":part.get("id","")})))
	actions.add_child(UI.action("Delete Component","trash",func():action_requested.emit("remove",{"id":part.get("id","")})))
	if kind in ["lv_mcu","native_uno","native_nano","native_pico"]:
		actions.add_child(UI.action("Edit code","code",func():action_requested.emit("code",{"id":part.get("id","")})))
	if definition.has("pins"):
		var advanced := VBoxContainer.new();advanced.visible=false;content.add_child(advanced)
		advanced.add_child(UI.text("Pins: "+", ".join(definition.pins.map(func(pin):return str(pin))),"MutedLabel"))
		actions.add_child(UI.action("Pin details","info",func():advanced.visible=not advanced.visible))

func _add_debug_choice(key: String, value: Variant) -> void:
	var title := "Waveform" if key=="wave" else "Measurement"
	content.add_child(UI.text(title))
	var picker := OptionButton.new()
	picker.accessibility_name=title
	picker.custom_minimum_size.y=44
	picker.disabled=not validator.is_valid()
	var parsed := Debug.parse_field(key,value)
	var choices: Dictionary=Debug.CHOICES[key]
	for option in choices:
		var details: Array=choices[option]
		picker.add_icon_item(UI.icon(details[1]),details[0])
		var index := picker.item_count-1
		picker.set_item_metadata(index,option)
		if parsed.ok and parsed.value==option:picker.select(index)
	content.add_child(picker)
	var feedback := UI.text("","ErrorLabel")
	feedback.hide()
	content.add_child(feedback)
	picker.item_selected.connect(func(index: int):
		var result: Dictionary=validator.call(selected.duplicate(true),key,str(picker.get_item_metadata(index)))
		if not result.get("ok",false):
			feedback.text=str(result.get("error","Invalid value"))
			feedback.show()
			return
		feedback.hide()
		action_requested.emit("property",{"id":selected.get("id",""),"key":key,"value":result.value}))

func _submit_property(key: String, raw: String, field: VBoxContainer) -> void:
	if not validator.is_valid():UI.field_error(field,"Editing unavailable here.");return
	var result: Dictionary=validator.call(selected.duplicate(true),key,raw)
	if not result.get("ok",false):UI.field_error(field,str(result.get("error","Invalid value")));return
	UI.field_error(field,"")
	action_requested.emit("property",{"id":selected.get("id",""),"key":key,"value":result.value})

func clear_selection() -> void:
	selected={};hide();action_requested.emit("clear_selection",{})

func refresh_passive(part: Dictionary, control: Dictionary) -> void:
	if passive_model.is_empty() or not is_instance_valid(passive_readout):return
	var state := part.duplicate()
	state.merge(control,true)
	passive_readout.text="Current value · "+preload("res://scripts/electronics/component_values/adjustable_passive.gd").display(passive_model,state)
