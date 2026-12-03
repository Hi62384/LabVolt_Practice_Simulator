extends SceneTree
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Values=preload("res://scripts/electronics/component_values/values.gd")
const StorePanel=preload("res://scripts/electronics/component_shop_ui/store_panel.gd")
const Shop=preload("res://scripts/electronics/component_values/shop_services.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var catalog := Catalog.all()
	assert(catalog.has("r1000") and catalog.has("c1.0") and catalog.has("l1"))
	for value in [.00022,.00047,.001,.0022,.0047,.01,.022,.047,.1]:
		assert(catalog.values().any(func(entry):return entry.get("passive_family","")=="electrolytic" and absf(float(entry.value)-value)<value*1e-10))
	var panel := StorePanel.new()
	root.add_child(panel)
	panel.configure(catalog,{"describe":func(id):return Shop.describe(id,catalog),"quote":func(id,fields,quantity):return Shop.quote(id,fields,quantity,catalog,{})}, "10,000 µF")
	assert(panel.matches.has("c0.1"))
	assert(panel.products.get_child_count()<=StorePanel.PAGE_SIZE)
	assert(Values.resolve("passive_electrolytic_10e-3",catalog).ok)
	var initial: Array=panel.matches.duplicate()
	panel.state.search="10 mF";panel._filter()
	assert(panel.matches==initial)
	panel.state.search="0.01 F";panel._filter()
	assert(panel.matches==initial)
	panel.state.search="";panel.state.family="Capacitors"
	panel.minimum_filter.text="1 mF";panel.maximum_filter.text="10 mF";panel._filter()
	assert(panel.matches.has("c0.1"))
	panel.minimum_filter.text="";panel.maximum_filter.text="";panel.state.family="All";panel._filter()
	assert(panel.matches.filter(func(id):return catalog[id].kind=="C").size()==1)
	assert(panel.matches.filter(func(id):return catalog[id].kind=="R").size()==1)
	assert(panel.matches.filter(func(id):return catalog[id].kind=="L").size()==1)
	for id in ["variable_resistor","variable_cap","variable_inductor","pot10k"]:assert(panel.matches.has(id))
	panel._select("c0.1")
	var types:=panel.find_child("CapacitorType",true,false) as OptionButton
	assert(types!=null and types.item_count==5)
	var families:=["ceramic","film","electrolytic","bipolar","supercap"]
	for i in families.size():
		types=panel.find_child("CapacitorType",true,false) as OptionButton
		types.select(i);types.item_selected.emit(i)
		var cap_slider:=panel.find_child("CapacitanceRating",true,false) as HSlider
		assert(cap_slider!=null)
		cap_slider.value=cap_slider.max_value
		assert(catalog[panel.purchase_variant].passive_family==families[i])
		assert(panel.last_quote.ok and panel.last_quote.id==panel.purchase_variant)
	assert(panel._preferred_values(["resistor"]).has(330.0))
	assert(not panel._preferred_values(["resistor"]).has(331.0))
	panel.state.search="LED";panel._filter()
	assert(panel.matches.filter(func(id):return catalog[id].get("led_color_option",false)).size()==1)
	panel._select("led")
	var led_colors:=panel.find_child("LEDColor",true,false) as OptionButton
	assert(led_colors!=null and led_colors.item_count>=10)
	led_colors.select(1);led_colors.item_selected.emit(1)
	var led_id: String=panel.last_quote.id
	assert(catalog[led_id].get("led_color_option",false))
	panel._requote();assert(panel.last_quote.id==led_id)
	for id in ["variable_resistor","variable_cap","variable_inductor","pot10k"]:
		panel.state.search=str(catalog[id].name);panel._filter()
		panel._select(id)
		var low:=panel.find_child("MinimumRating",true,false) as HSlider
		var high:=panel.find_child("MaximumRating",true,false) as HSlider
		assert(low!=null and high!=null)
		low.value=2;high.value=8
		if not panel.last_quote.get("ok",false):print("RANGE DEBUG ",id," ",panel.state.fields," ",panel.last_quote)
		assert(panel.last_quote.ok and float(panel.state.fields.minimum)<float(panel.state.fields.value))
		var chosen:=Values.resolve(panel.last_quote.id,catalog)
		assert(chosen.ok and chosen.entry.minimum==panel.state.fields.minimum and chosen.entry.value==panel.state.fields.value)
	panel.queue_free()
	await process_frame
	print("PASSIVE_CATALOG PASS")
	quit()
