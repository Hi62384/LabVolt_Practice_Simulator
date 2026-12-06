extends RefCounted
## Drive the same decade selector and integer slider used by the player.
static func choose(slider: HSlider, value: float) -> void:
	assert(is_instance_valid(slider))
	var choices: Array=slider.get_meta("selectable_values")
	var index:=choices.find(value)
	if index<0:
		for i in choices.size():
			if absf(float(choices[i])-value)<=maxf(absf(value)*1e-12,1e-30):index=i;break
	assert(index>=0,"Missing selectable value: "+str(value))
	var selector: OptionButton=slider.get_meta("range_selector")
	var bands: Array=selector.get_meta("choice_bands")
	for band_index in bands.size():
		var band: Vector2i=bands[band_index]
		if index>=band.x and index<=band.y:
			if selector.selected!=band_index:
				selector.select(band_index)
				selector.item_selected.emit(band_index)
			slider.value=index
			return
	assert(false,"Missing selectable range")
