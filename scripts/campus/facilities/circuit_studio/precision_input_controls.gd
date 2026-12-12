extends RefCounted
## The editor and deployed inventions share the same physical-device controls.
## A reducer/authority supplied by the caller owns all state changes.
static func build(parent: Control,id: String,schema: Dictionary,record: Dictionary,submit: Callable) -> void:
	var kind:=str(schema.get("kind",record.get("kind","")))
	var state: Dictionary=record.get("state",record)
	if kind=="fluid":
		var timing_kind:=str(schema.get("timed",""))
		if not timing_kind.is_empty():_label(parent,"Crank-controlled "+timing_kind.replace("_"," "))
		if schema.get("opening",false):
			_label(parent,"Maximum timed opening" if not timing_kind.is_empty() else "Valve / pump opening")
			var slider:=HSlider.new();slider.min_value=0.0;slider.max_value=1.0;slider.step=.01;slider.value=float(state.get("fluid_opening",1.0));parent.add_child(slider)
			slider.value_changed.connect(func(value):submit.call(id,{"fluid_opening":value}))
		if schema.get("ignition",false):_button(parent,"Ignite chamber",submit.bind(id,{"ignite":true}))
		if schema.get("refill",false):_button(parent,"Refill reservoir",submit.bind(id,{"refill":true}))
	elif kind in ["controller","native_controller"]:
		var row:=HFlowContainer.new();parent.add_child(row)
		for item in [["Run",{"run":true}],["Stop",{"run":false}],["Reset",{"reset":true}]]:
			_button(row,item[0],submit.bind(id,{"native_control":item[1]} if kind=="native_controller" else item[1]))
	elif kind=="toggle":_button(parent,"Toggle switch",submit.bind(id,{"toggle":true}))
	elif kind=="button":
		_held_button(parent,"Hold pushbutton",submit.bind(id,{"pressed":true}),submit.bind(id,{"pressed":false}))
	elif kind=="io_encoder":
		var row:=HFlowContainer.new();parent.add_child(row)
		_button(row,"↶ Turn",submit.bind(id,{"op":"turn","steps":-1}))
		_button(row,"↷ Turn",submit.bind(id,{"op":"turn","steps":1}))
	elif kind=="io_keypad":
		var keys:=GridContainer.new();keys.columns=3;parent.add_child(keys)
		for i in 12:
			_held_button(keys,str(i+1) if i<9 else ["*","0","#"][i-9],submit.bind(id,{"op":"key","key":i,"pressed":true}),submit.bind(id,{"op":"key","key":i,"pressed":false}))
	elif kind=="io_selector":
		var selector:=OptionButton.new();selector.fit_to_longest_item=false;parent.add_child(selector)
		for i in 3:selector.add_item("Position %d"%(i+1))
		selector.select(int(state.get("position",0)))
		selector.item_selected.connect(func(index):submit.call(id,{"op":"select","position":index}))
	elif kind in ["io_slider","io_joystick","xpt2046"]:
		var values: Dictionary={"x":float(state.get("x",.5)),"y":float(state.get("y",.5))}
		for axis in (["x"] if kind=="io_slider" else ["x","y"]):
			_label(parent,axis.to_upper())
			var slider:=HSlider.new();slider.min_value=0;slider.max_value=1;slider.step=.001;slider.value=values[axis];parent.add_child(slider)
			slider.value_changed.connect(func(value):
				values[axis]=value
				var command: Dictionary={"op":"touch" if kind=="xpt2046" else "move","x":values.x,"y":values.y}
				if kind=="xpt2046":command.pressed=true
				submit.call(id,command))
		if kind!="io_slider":_button(parent,"Release",submit.bind(id,{"op":"release"}))
	elif schema.has("source_adjust") or kind in ["dc","ac","function"]:
		var row:=HFlowContainer.new();parent.add_child(row)
		var voltage: Dictionary=schema.get("voltage",{})
		if not voltage.is_empty():
			var label:=_label(parent,"Output setting · V")
			var slider:=HSlider.new()
			slider.min_value=float(voltage.minimum);slider.max_value=float(voltage.maximum)
			slider.step=maxf(.000001,(slider.max_value-slider.min_value)/float(voltage.steps))
			slider.value=float(state.get("source_voltage",voltage.initial))
			parent.add_child(slider)
			var number:=SpinBox.new()
			number.min_value=slider.min_value;number.max_value=slider.max_value;number.step=slider.step;number.suffix=" V"
			number.value=slider.value
			parent.add_child(number)
			slider.value_changed.connect(func(value):number.set_value_no_signal(value);submit.call(id,{"source_voltage":value}))
			number.value_changed.connect(func(value):slider.set_value_no_signal(value);submit.call(id,{"source_voltage":value}))
			label.tooltip_text="Source setpoint. Measured terminal voltage can differ because of internal resistance and load."
		for property in schema.get("source_adjust",{}).get("options",["voltage"]):
			if property=="voltage" and not voltage.is_empty():continue
			_button(row,property.capitalize(),submit.bind(id,{"source_adjust":property}))
	elif schema.has("setting") or kind in ["pot","variable_resistor","variable_cap","variable_inductor","photoresistor","photodiode","solar_panel"]:
		_label(parent,str(schema.get("setting",{}).get("label","Setting")))
		var slider:=HSlider.new();slider.min_value=0;slider.max_value=1;slider.step=.001;slider.value=float(state.get("setting",.5));parent.add_child(slider)
		slider.value_changed.connect(func(value):submit.call(id,{"setting":value}))

static func rotary(parent: Control,id: String,submit: Callable,torque: float=.1) -> void:
	_label(parent,"Manual torque · %.2f N·m"%torque)
	var row:=HFlowContainer.new();parent.add_child(row)
	for direction in [-1,1]:
		_held_button(row,"Hold ↶" if direction<0 else "Hold ↷",submit.bind(id,{"torque":float(direction)*torque}),submit.bind(id,{"torque":0.0}))

static func _held_button(parent: Node,title: String,pressed: Callable,released: Callable) -> Button:
	var button:=Button.new();button.text=title;parent.add_child(button)
	var state: Dictionary={"held":false}
	button.button_down.connect(func():state.held=true;pressed.call())
	button.button_up.connect(func():
		if state.held:state.held=false;released.call())
	button.tree_exiting.connect(func():
		if state.held:state.held=false;released.call())
	return button

static func _label(parent: Node,title: String) -> Label:
	var label:=Label.new();label.text=title;label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;parent.add_child(label)
	return label

static func _button(parent: Node,title: String,action: Callable) -> Button:
	var button:=Button.new();button.text=title;parent.add_child(button);button.pressed.connect(action)
	return button
