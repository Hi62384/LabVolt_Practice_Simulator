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
var inspector_scroll: ScrollContainer

func _ready() -> void:
	custom_minimum_size.x=260
	var scroll := ScrollContainer.new()
	inspector_scroll=scroll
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
	var picker:=preload("res://scripts/electronics/component_values/wire_palette.gd").add(content,color,func(value: Color):action_requested.emit("wire_color",{"index":index,"color":value}))
	picker.name="SelectedWireColor"

func bind_selection(part: Dictionary, definition: Dictionary = {}, edit_validator: Callable = Callable(), read_only_nominal := false, allow_passive_configuration := false) -> void:
	var previous_scroll:=inspector_scroll.scroll_vertical if selected.get("id","") == part.get("id","") else 0
	selected=part.duplicate(true);validator=edit_validator
	passive_model={};passive_readout=null
	for child in content.get_children():content.remove_child(child);child.queue_free()
	if part.is_empty():hide();return
	show()
	var kind := str(part.get("type",""))
	var header:=UI.header(preload("res://scripts/electronics/component_values/selectable_values.gd").title(definition,kind),"Selected component",clear_selection)
	var close_button: Control=header.get_child(0).get_child(1)
	close_button.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	content.add_child(header)
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(0,80)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture = preload("res://scripts/electronics/component_shop_ui/catalog_presentation.gd").preview(definition)
	content.add_child(picture)
	var specification := UI.text(str(definition.get("rating","")),"MutedLabel")
	specification.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not str(part.get("type","")).begins_with(Values.PREFIX):content.add_child(specification)
	else:specification.queue_free()
	if part.has("a") and part.has("b"):
		var labels := preload("res://scripts/electronics_catalog.gd").polarity_labels(definition)
		var pins := preload("res://scripts/breadboard_model.gd").pins(part)
		if definition.has("pins") and definition.pins.size()==pins.size() and (not labels.is_empty() or pins.size()>2):
			for index in pins.size():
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
		var direct:=HSlider.new();direct.accessibility_name="Current adjustment";direct.min_value=0;direct.max_value=1;direct.step=0.0;direct.value=clampf(float(part.get("setting",(float(definition.initial)-float(definition.minimum))/maxf(1e-30,float(definition.value)-float(definition.minimum)))),0,1);content.add_child(direct)
		direct.value_changed.connect(func(value: float):
			var low:=float(definition.minimum)
			var high:=float(definition.value)
			var actual:=high if value>=1.0 else clampf(low+roundf((high-low)*value/float(definition.step))*float(definition.step),low,high)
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
		if not passive_model.is_empty() and key=="steps":continue
		var spec: Dictionary=properties[key]
		var raw: Variant=definition.get(key,spec.get("default",part.get(key,0.0)))
		var read_only_field: bool = (not passive_model.is_empty() and not allow_passive_configuration) or read_only_nominal and (key=="value" or (key=="frequency" and definition.get("kind","")=="portable_source"))
		if read_only_field:raw=definition.get(key,raw)
		var display := preload("res://scripts/electronics/component_values/selectable_values.gd").display(str(key),float(raw),str(spec.get("unit",""))) if raw is float or raw is int else str(raw)
		if read_only_field:
			content.add_child(UI.text("%s · %s" % [spec.get("label",key),display]))
			continue
		if not passive_model.is_empty():passive_fields[key]=float(raw)
		preload("res://scripts/electronics/component_values/property_control.gd").add(content,definition,str(key),spec,float(raw),func(value: float):
			if not passive_model.is_empty():passive_fields[key]=value
			elif validator.is_valid():
				var result: Dictionary=validator.call(selected.duplicate(true),str(key),str(value))
				if result.get("ok",false):call_deferred("emit_signal","action_requested","property",{"id":selected.get("id",""),"key":key,"value":result.value})
				else:content.add_child(UI.text(str(result.get("error","Invalid value")),"ErrorLabel")),passive_model.is_empty())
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

	_restore_scroll.call_deferred(previous_scroll)

func _restore_scroll(position: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(inspector_scroll):inspector_scroll.scroll_vertical=position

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
