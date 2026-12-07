extends SceneTree
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Values=preload("res://scripts/electronics/component_values/values.gd")
const StorePanel=preload("res://scripts/electronics/component_shop_ui/store_panel.gd")
const Shop=preload("res://scripts/electronics/component_values/shop_services.gd")
const ControlFixture=preload("res://tests/electronics/discrete_control_fixture.gd")
func _initialize() -> void:call_deferred("run")
# Select the actual visible shop page, not an off-page product.
func _select_product(panel: Control, id: String) -> void:
	var index: int=panel.matches.find(id)
	assert(index>=0,"Missing product: "+id)
	panel.page=floori(float(index)/StorePanel.PAGE_SIZE)
	panel._render_page()
	panel._select(id)
	assert(panel.state.selected_id==id,"Could not select product: "+id)

func run() -> void:
	var catalog := Catalog.all()
	assert(Values.format_slider_value(Values.round_slider_value(.00654636174067274),"Ω")=="6.546 mΩ")
	assert(catalog.has("r1000") and catalog.has("c1.0") and catalog.has("l1"))
	for value in [.00022,.00047,.001,.0022,.0047,.01,.022,.047,.1]:
		assert(catalog.values().any(func(entry):return entry.get("passive_family","")=="electrolytic" and absf(float(entry.value)-value)<value*1e-10))
	var panel := StorePanel.new()
	root.add_child(panel)
	panel.configure(catalog,{"describe":func(id):return Shop.describe(id,catalog),"quote":func(id,fields,quantity):return Shop.quote(id,fields,quantity,catalog,{})}, "10,000 µF")
	assert(panel.matches.any(func(id):return catalog[id].get("passive_family","")=="film"))
	assert(panel.products.get_child_count()<=StorePanel.PAGE_SIZE)
	assert(Values.resolve("passive_electrolytic_10e-3",catalog).ok)
	var initial: Array=panel.matches.duplicate()
	panel.state.search="10 mF";panel._filter()
	assert(panel.matches==initial)
	panel.state.search="0.01 F";panel._filter()
	assert(panel.matches==initial)
	panel.state.search="";panel.state.family="Capacitors"
	panel.minimum_filter.text="1 mF";panel.maximum_filter.text="10 mF";panel._filter()
	assert(panel.matches.any(func(id):return catalog[id].get("passive_family","")=="film"))
	panel.minimum_filter.text="";panel.maximum_filter.text="";panel.state.family="All";panel._filter()
	assert(panel.matches.filter(func(id):return catalog[id].get("passive_family","") in ["film","electrolytic","bipolar","supercap"] or id=="c0.1").size()==5)
	assert(panel.matches.filter(func(id):return catalog[id].kind=="R").size()==1)
	assert(panel.matches.filter(func(id):return catalog[id].kind=="L").size()==1)
	panel.state.search="Photoresistor";panel._filter();_select_product(panel,"photoresistor")
	var photo_controls:=panel.last_quote.intent.args[1] as Dictionary
	assert(photo_controls.has("light_resistance") and photo_controls.has("dark_resistance"))
	var photo:=Values.configure("photoresistor",{"light_resistance":2200.0,"dark_resistance":470000.0},catalog)
	assert(photo.ok and Values.resolve(photo.id,catalog).ok)
	var dark:=preload("res://scripts/device_models.gd").expand(photo.entry,"ldr",["a","b"],{"setting":0.0})
	var lit:=preload("res://scripts/device_models.gd").expand(photo.entry,"ldr",["a","b"],{"setting":1.0})
	assert(float(dark[0].value)==470000.0 and float(lit[0].value)==2200.0)
	assert(not Values.configure("photoresistor",{"light_resistance":470000.0,"dark_resistance":2200.0},catalog).ok)
	assert(preload("res://scripts/breadboard_model.gd").manual_input_type(photo.id)=="photoresistor")
	var transistor:=Values.configure("npn",{"junction_voltage":.8,"forward_gain":.9},catalog)
	assert(transistor.ok)
	var transistor_parts:=preload("res://scripts/device_models.gd").expand(transistor.entry,"q",["c","b","e"],{})
	assert(float(transistor_parts[0].vf)==.8 and float(transistor_parts[2].gain)==.9)
	var amplifier:=Values.configure("opamp",{"gain":1000,"output_resistance":25},catalog)
	assert(amplifier.ok)
	var amplifier_parts:=preload("res://scripts/device_models.gd").expand(amplifier.entry,"amp",["a","b","p","n","out"],{})
	assert(float(amplifier_parts[0].gain)==1000 and float(amplifier_parts[0].resistance)==25)
	var switch:=Values.configure("button",{"value":2.0},catalog)
	assert(switch.ok and float(preload("res://scripts/device_models.gd").expand(switch.entry,"switch",["a","b"],{"pressed":true})[0].value)==2.0)
	var motor:=Values.configure("io_motor",{"winding_resistance":40.0,"motor_constant":.04},catalog)
	assert(motor.ok and Values.resolve(motor.id,catalog).ok)
	var motor_parts:=preload("res://scripts/io_devices/devices.gd").expand(motor.entry,"motor",["a","b"],{})
	assert(float(motor_parts[1].value)==40.0 and float(motor_parts[0].config.motor_constant)==.04)
	var relay:=Values.configure("io_relay",{"pickup_voltage":8.0,"release_voltage":2.0,"coil_resistance":250.0},catalog)
	assert(relay.ok and not Values.configure("io_relay",{"pickup_voltage":2.0,"release_voltage":8.0},catalog).ok)
	var relay_parts:=preload("res://scripts/io_devices/devices.gd").expand(relay.entry,"relay",["a","b","c","d","e"],{})
	assert(float(relay_parts[1].value)==250.0)
	var crystal:=Values.configure("quartz",{"frequency":100000.0,"motional_resistance":1200.0},catalog)
	assert(crystal.ok and Values.resolve(crystal.id,catalog).ok)
	var crystal_parts:=preload("res://scripts/device_models.gd").expand(crystal.entry,"crystal",["a","b"],{})
	assert(float(crystal_parts[0].value)==1200.0)
	assert(is_equal_approx(1.0/(TAU*sqrt(float(crystal_parts[1].value)*float(crystal_parts[2].value))),100000.0))
	panel.state.search="";panel._filter()
	for id in ["variable_resistor","variable_cap","variable_inductor","pot10k"]:assert(panel.matches.has(id))
	var families:=["ceramic","film","electrolytic","bipolar","supercap"]
	for family in families:
		var group_id: String="c0.1" if family=="ceramic" else str(panel.matches.filter(func(id):return catalog[id].get("passive_family","")==family)[0])
		_select_product(panel,group_id)
		var cap_slider:=panel.find_child("CapacitanceRating",true,false) as HSlider
		assert(cap_slider!=null)
		var target: float={"ceramic":1.23e-9,"film":.000123,"electrolytic":.000123,"bipolar":.000123,"supercap":.123}[family]
		ControlFixture.choose(cap_slider,target)
		assert(panel.last_quote.ok,"Capacitor quote failed: "+family+" "+str(panel.last_quote))
		var configured:=Values.resolve(panel.last_quote.id,catalog)
		assert(configured.ok and configured.entry.passive_family==family,"Capacitor configuration: "+str(configured))
		assert(absf(float(configured.entry.value)-target)<target*1e-10)
		var voltage_slider:=panel.find_child("CapacitorVoltage",true,false) as HSlider
		assert(voltage_slider!=null);ControlFixture.choose(voltage_slider,1.0)
		var low_price: int=panel.last_quote.unit_price
		ControlFixture.choose(voltage_slider,1000.0)
		assert(panel.last_quote.ok and panel.last_quote.unit_price>low_price)
	_select_product(panel,"r1000_t5_w25")
	var resistor:=panel.find_child("Property_value",true,false) as HSlider
	ControlFixture.choose(resistor,331.0)
	assert(panel.last_quote.ok and Values.resolve(panel.last_quote.id,catalog).entry.value==331.0)
	panel.state.search="LED";panel._filter()
	assert(panel.matches.filter(func(id):return catalog[id].get("led_color_option",false)).size()==1)
	_select_product(panel,"led")
	var led_colors:=panel.find_child("LEDColor",true,false) as OptionButton
	assert(led_colors!=null and led_colors.item_count>=10)
	led_colors.select(1);led_colors.item_selected.emit(1)
	var led_id: String=panel.last_quote.id
	assert(catalog[led_id].get("led_color_option",false))
	panel._requote();assert(panel.last_quote.id==led_id)
	var brightness:=panel.find_child("LED_brightness",true,false) as HSlider
	var voltage:=panel.find_child("LED_max_voltage",true,false) as HSlider
	assert(brightness!=null and voltage!=null)
	ControlFixture.choose(brightness,80.0);ControlFixture.choose(voltage,12.0)
	var led_variant:=Values.resolve(panel.last_quote.id,catalog)
	assert(led_variant.ok and led_variant.entry.brightness==80 and led_variant.entry.max_voltage==12)
	var electrical:=preload("res://scripts/device_models.gd").expand(led_variant.entry,"lamp",["a","b"],{})
	assert(float(electrical[0].ron)<10.0)
	panel.state.search="Linear slider";panel._filter();_select_product(panel,"io_slider")
	var slider_steps:=panel.find_child("AdjustmentSteps",true,false) as HSlider
	assert(slider_steps!=null);ControlFixture.choose(slider_steps,50.0)
	var slider_variant:=Values.resolve(panel.last_quote.id,catalog)
	assert(slider_variant.ok and slider_variant.entry.steps==50)
	panel.state.search="Adjustable Battery";panel._filter();_select_product(panel,"battery_adjustable")
	var battery_steps:=panel.find_child("AdjustmentSteps",true,false) as HSlider
	assert(battery_steps!=null);ControlFixture.choose(battery_steps,10.0)
	var battery_variant:=Values.resolve(panel.last_quote.id,catalog)
	assert(battery_variant.ok and battery_variant.entry.steps==10)
	var battery_state:={};preload("res://scripts/electronics/portable_sources.gd").adjust(battery_variant.entry,battery_state,{"source_adjust":"voltage"})
	assert(is_equal_approx(float(battery_state.source_voltage),8.0))
	for id in ["variable_resistor","variable_cap","variable_inductor","pot10k"]:
		panel.state.search=str(catalog[id].name);panel._filter()
		_select_product(panel,id)
		var low:=panel.find_child("MinimumRating",true,false) as HSlider
		var high:=panel.find_child("MaximumRating",true,false) as HSlider
		assert(low!=null and high!=null)
		ControlFixture.choose(low,0.0)
		var maximum: float={"variable_resistor":10000.0,"variable_cap":1.0,"variable_inductor":10.0,"pot10k":100000.0}[id]
		ControlFixture.choose(high,maximum)
		if id=="pot10k":
			var steps:=panel.find_child("AdjustmentSteps",true,false) as HSlider
			ControlFixture.choose(steps,1.0)
			var cheap: int=panel.last_quote.unit_price
			ControlFixture.choose(steps,100.0)
			assert(panel.last_quote.unit_price>cheap)
		else:
			var step:=panel.find_child("AdjustmentStep",true,false) as HSlider
			var initial_slider:=panel.find_child("InitialRating",true,false) as HSlider
			var step_value: float={"variable_resistor":1.0,"variable_cap":1e-6,"variable_inductor":.001}[id]
			ControlFixture.choose(step,step_value)
			ControlFixture.choose(initial_slider,0.0)
		assert(panel.last_quote.ok,"Adjustable part quote failed: "+id+" "+str(panel.last_quote))
		var chosen:=Values.resolve(panel.last_quote.id,catalog)
		assert(chosen.ok and chosen.entry.minimum==0.0 and chosen.entry.value==maximum,"Adjustable part configuration: "+str(chosen))
		if id!="pot10k":
			var parsed_step:=Values.parse(panel.state.fields.step,str(chosen.entry.unit),1e-30)
			assert(parsed_step.ok and chosen.entry.step==parsed_step.value and chosen.entry.initial==0.0)
		if id=="variable_cap":
			var voltage_slider:=panel.find_child("CapacitorVoltage",true,false) as HSlider
			ControlFixture.choose(voltage_slider,10.0)
			var low_price: int=panel.last_quote.unit_price
			ControlFixture.choose(voltage_slider,1000.0)
			assert(panel.last_quote.ok and panel.last_quote.unit_price>low_price and Values.resolve(panel.last_quote.id,catalog).entry.max_voltage==1000.0)
	panel.queue_free()
	await process_frame
	print("PASSIVE_CATALOG PASS")
	quit()
