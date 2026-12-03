extends SceneTree
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Values=preload("res://scripts/electronics/component_values/values.gd")
const StorePanel=preload("res://scripts/electronics/component_shop_ui/store_panel.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var catalog := Catalog.all()
	assert(catalog.has("r1000") and catalog.has("c1.0") and catalog.has("l1"))
	for value in [.00022,.00047,.001,.0022,.0047,.01,.022,.047,.1]:
		assert(catalog.values().any(func(entry):return entry.get("passive_family","")=="electrolytic" and absf(float(entry.value)-value)<value*1e-10))
	var panel := StorePanel.new()
	root.add_child(panel)
	panel.configure(catalog,{}, "10,000 µF")
	assert(panel.matches.has("passive_electrolytic_10e-3"))
	assert(panel.products.get_child_count()<=StorePanel.PAGE_SIZE)
	assert(Values.resolve("passive_electrolytic_10e-3",catalog).ok)
	var initial: Array=panel.matches.duplicate()
	panel.state.search="10 mF";panel._filter()
	assert(panel.matches==initial)
	panel.state.search="0.01 F";panel._filter()
	assert(panel.matches==initial)
	panel.state.search="";panel.state.family="Capacitors"
	panel.minimum_filter.text="1 mF";panel.maximum_filter.text="10 mF";panel._filter()
	assert(panel.matches.has("passive_electrolytic_10e-3"))
	assert(not panel.matches.has("passive_electrolytic_10e-2"))
	panel.queue_free()
	await process_frame
	print("PASSIVE_CATALOG PASS")
	quit()
