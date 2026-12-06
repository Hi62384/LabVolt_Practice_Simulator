extends RefCounted
## One discrete control used by purchase, placement and selected-part editors.
const Choices = preload("res://scripts/electronics/component_values/selectable_values.gd")

static func add(parent: Control, entry: Dictionary, key: String, original: Dictionary, current: float, changed: Callable, commit_on_release := false, control_name := "") -> Array[Control]:
	var spec:=Choices.specification(entry,key,original)
	var values:=Choices.choices(entry,key,original,current)
	var caption:=Label.new()
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(caption)
	var bands: Array[Vector2i]=[]
	if values.size()<=1000:bands.append(Vector2i(0,values.size()-1))
	else:
		var start:=0
		var last_key:=""
		for index in values.size():
			var value:=float(values[index])
			var band_key:="zero" if value==0.0 else ("-" if value<0.0 else "+")+str(floori(log(absf(value))/log(10.0)+1e-9))
			if index>0 and band_key!=last_key:
				bands.append(Vector2i(start,index-1));start=index
			last_key=band_key
		bands.append(Vector2i(start,values.size()-1))
	var decade:=OptionButton.new()
	decade.accessibility_name=str(spec.label)+" range"
	for band in bands:
		var first:=Choices.display(key,float(values[band.x]),str(spec.unit))
		var last:=Choices.display(key,float(values[band.y]),str(spec.unit))
		decade.add_item(first if band.x==band.y else first+" – "+last)
	decade.visible=bands.size()>1
	parent.add_child(decade)
	var row:=HBoxContainer.new()
	parent.add_child(row)
	var minus:=Button.new()
	minus.text="−";minus.accessibility_name="Decrease "+str(spec.label);row.add_child(minus)
	var slider:=HSlider.new()
	slider.name=control_name if not control_name.is_empty() else "Property_"+key
	slider.accessibility_name=str(spec.label)
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y=34
	slider.step=1.0
	slider.set_meta("selectable_values",values)
	slider.set_meta("range_selector",decade)
	decade.set_meta("choice_bands",bands)
	row.add_child(slider)
	var plus:=Button.new()
	plus.text="+";plus.accessibility_name="Increase "+str(spec.label);row.add_child(plus)
	var update:=func(index: int, notify: bool):
		index=clampi(index,0,values.size()-1)
		for band_index in bands.size():
			var band:=bands[band_index]
			if index>=band.x and index<=band.y:
				decade.select(band_index)
				slider.set_block_signals(true)
				slider.min_value=0;slider.max_value=values.size()-1
				slider.min_value=band.x;slider.max_value=band.y
				slider.set_value_no_signal(index)
				slider.set_block_signals(false)
				break
		var value:=float(values[index])
		caption.text=str(spec.label)+" · "+Choices.display(key,value,str(spec.unit))
		if value<float(spec.minimum) or value>float(spec.maximum):caption.text+=" (saved value outside recommended range)"
		minus.disabled=index==0;plus.disabled=index==values.size()-1
		if notify:changed.call(value)
	var initial:=values.find(current)
	update.call(maxi(0,initial),false)
	slider.drag_started.connect(func():slider.set_meta("dragging_property",true))
	slider.drag_ended.connect(func(value_changed: bool):
		slider.set_meta("dragging_property",false)
		if commit_on_release and value_changed:changed.call(float(values[int(slider.value)])))
	slider.value_changed.connect(func(index: float):
		caption.text=str(spec.label)+" · "+Choices.display(key,float(values[int(index)]),str(spec.unit))
		minus.disabled=int(index)==0;plus.disabled=int(index)==values.size()-1
		if not commit_on_release or (not slider.get_meta("dragging_property",false) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):changed.call(float(values[int(index)])))
	decade.item_selected.connect(func(index: int):
		update.call(bands[index].x,true))
	minus.pressed.connect(func():update.call(int(slider.value)-1,true))
	plus.pressed.connect(func():update.call(int(slider.value)+1,true))
	return [slider,decade,minus,plus]
