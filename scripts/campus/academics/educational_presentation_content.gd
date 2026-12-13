extends RefCounted
## Reusable, reviewed illustrations. These are concept building blocks, not a
## course schedule: the permanent curriculum still selects and orders facts.
const SwitchingVisuals=preload("res://scripts/campus/academics/educational_switching_visuals.gd")
const ConceptVisuals=preload("res://scripts/campus/academics/educational_concept_visuals.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const GraphGeometry=preload("res://scripts/procedural_animation/graph_geometry.gd")

static func family(title: String,text: String="") -> String:
	var name:=title.to_lower()
	if "rms meaning" in name or "root mean square" in name:return "rms"
	if "series and parallel" in name or "series-parallel" in name:return ""
	if "parallel" in name or "electrical node" in name or "node potential" in name or "connections in a drawing" in name:return "parallel"
	if "series path" in name:return "series"
	if "voltage and energy" in name or "voltage and reference" in name or name=="voltage":return "voltage"
	if "ampere" in name:return "ampere"
	if "current and charge" in name or "charge and complete" in name or name in ["current","current flow"]:return "current"
	if name=="charge":return "charge"
	if name=="resistance" or "resistance and heat" in name or "ohm's law" in name or "ohmic" in name or "proportional behavior" in name:return "resistance"
	if "alternating current" in name or "sinusoid" in name:return "sine"
	if "midline" in name or "waveform" in name or "amplitude" in name:return "wave"
	if "capacitor" in name and "reactance" not in name:return "capacitor"
	if "inductor" in name and "reactance" not in name:return "inductor"
	if "phase" in name and "three" not in name:return "phase"
	if "complex number" in name or "complex plane" in name or "rectangular" in name or name in ["perpendicular components","imaginary unit","magnitude","projections","quadrant and zero","radians and equivalent angles","exponential form"]:return "complex"
	if "quadratic" in name or "parabola" in name:return "quadratic"
	if "unit circle" in name or "unit-circle" in name or "trigonometric" in name or "sine and cosine" in name:return "trigonometry"
	if "linear function" in name or "straight line" in name or "slope" in name:return "linear"
	if "voltage measurement" in name or "voltmeter" in name:return "voltmeter"
	if "current measurement" in name or "ammeter" in name:return "ammeter"
	if "resolution" in name:return "resolution"
	if "transformer" in name or "turns" in name or "reflected load" in name:return "transformer"
	if "magnetic" in name or "flux" in name or "induction" in name:return "magnetic"
	if "motor" in name or "rotor" in name or "torque" in name or "shaft" in name:return "motor"
	if "place value" in name or "scientific" in name or "engineering form" in name or "engineering prefixes" in name or "exponent" in name or "scaling" in name or "significant" in name:return "scaling"
	if "range" in name or "accuracy" in name or "rounding" in name or "measurement and units" in name:return "measurement"
	# Composite applications retain their own complete source, rather than
	# receiving a different hardcoded example because one keyword matched.
	if name.is_empty():return family(text.left(100))
	return ""

static func simple_language(text: String) -> String:
	var replacements:={"per unit charge":"for each coulomb of charge","DC-equivalent heating value":"steady DC value that gives the same heating","Squaring prevents opposite signs from cancelling.":"Squaring makes both the positive and negative values positive.","instantaneous values":"values at each moment","instantaneous reading":"reading at one moment","electrical potential":"voltage relative to a reference","ambiguous":"unclear","magnitude":"size","energizing":"switching on","Finite":"Limited","finite":"limited","dissipates":"transfers","dissipation":"transfer to heat"}
	var result:=text
	for before: String in replacements:
		result=RegEx.create_from_string("\\b"+before.replace(".","\\.")+"\\b" if before[-1].to_lower()!=before[-1].to_upper() else "\\b"+before.replace(".","\\.")).sub(result,replacements[before],true)
	return result

static func _scene(title: String,objects: Array,parameters: Dictionary={},duration: float=8.) -> Dictionary:
	return {"version":1,"title":title,"duration":duration,"loop":true,"parameters":parameters,"objects":objects}

static func _label(id: String,text: String,x: float,y: float,font: int=30,color: String="e2edf4") -> Dictionary:
	return {"id":id,"type":"text","text":text,"x":x,"y":y,"font":maxi(30,font),"width":850.,"color":color}

static func _line(id: String,x: float,y: float,w: float,h: float=0.,kind: String="line",color: String="82c8dc") -> Dictionary:
	return {"id":id,"type":kind,"x":x,"y":y,"width":w,"height":h,"color":color,"stroke":4.}

static func _circle(id: String,x: float,y: float,radius: float,color: String="46dfc1") -> Dictionary:
	return {"id":id,"type":"circle","x":x,"y":y,"radius":radius,"color":color,"fill":color}

static func charge_scene() -> Dictionary:
	return _scene("Charge belongs to particles",[_circle("electron",240,225,40,"82c8dc"),_label("minus","−",222,237,48),_label("electron_label","Electron: negative charge",80,325),_circle("proton",690,225,40,"ffc671"),_label("plus","+",672,237,48),_label("proton_label","Proton: positive charge",520,325),_label("unit","Charge Q is measured in coulombs (C)",100,420)])

static func flow_scene() -> Dictionary:
	var objects: Array=[{"id":"wire","type":"path","points":[[100,255],[100,175],[830,175],[830,400],[555,400]],"color":"82c8dc","stroke":5.},{"id":"wire_return","type":"path","points":[[425,400],[100,400],[100,280]],"color":"82c8dc","stroke":5.},{"id":"load","type":"path","points":[[555,400],[540,380],[520,420],[500,380],[480,420],[460,380],[440,420],[425,400]],"color":"ffc671","stroke":5.},_label("load_label","Resistive load",455,465,32),_line("counting_point",470,135,0,75,"line","ffc671"),_label("count_label","Count charge crossing here",275,118,32,"ffc671"),_line("current_direction",550,225,170,0,"arrow","46dfc1"),_label("current_label","Current →",550,278,32),_line("electron_direction",350,225,-170,0,"arrow","82c8dc"),_label("electron_label","Electron drift ←",210,278,32),{"id":"source","type":"path","points":[[60,255],[140,255]],"color":"ffc671","stroke":5.},_line("source_negative",75,280,50,0,"line","ffc671"),_label("positive","+",145,263,30,"ffc671"),_label("negative","−",140,310,30,"ffc671"),_label("source_label","Battery supplies energy",40,465,32),_label("direction_note","Opposite directions in this same top wire",200,340,30)]
	for i in 7:
		var carrier:=_circle("carrier_"+str(i),0,175,8,"82c8dc")
		carrier.bindings={"x":"830 - fmod(t * 65 + %d, 730)"%(i*104)}
		objects.append(carrier)
	return _scene("Charge flow in a complete path",objects)

static func voltage_scene() -> Dictionary:
	# An actual 5 V divider gives a 2 V node and a 3 V resistor drop.
	# The meter alone changes reference; the circuit and node values stay put.
	var objects: Array=[
		{"id":"wire_a","type":"path","points":[[110,260],[110,200],[210,200]],"color":"82c8dc","stroke":5.},
		{"id":"resistor","type":"path","points":[[210,200],[230,184],[255,216],[280,184],[305,216],[330,184],[355,216],[380,200]],"color":"ffc671","stroke":5.},
		_line("wire_b",380,200,100),_circle("point_a",150,200,10,"ffc671"),_circle("point_b",480,200,10,"46dfc1"),
		_label("a","A: 5 V",100,150,32,"ffc671"),_label("b","B: 2 V",420,150,32,"46dfc1"),
		_label("component","3 kΩ",250,250,30),
		_line("cell_positive",75,260,70,0,"line","ffc671"),_line("cell_negative",90,285,40,0,"line","ffc671"),
		{"id":"ground_wire","type":"path","points":[[110,285],[110,422],[480,422],[480,365]],"color":"82c8dc","stroke":5.},
		{"id":"resistor_return","type":"path","points":[[480,200],[480,245],[464,260],[496,280],[464,300],[496,320],[464,340],[480,365]],"color":"ffc671","stroke":5.},
		_label("load","2 kΩ",380,335,30),_label("source","5 V",135,285,30),
		_line("ground_stem",280,422,0,12),_line("ground_1",250,434,60),_line("ground_2",260,445,40),_line("ground_3",270,456,20),
		_label("ground_label","0 V reference",125,490,30),
		{"id":"meter","type":"rectangle","x":620,"y":190,"width":275,"height":205,"color":"82c8dc","fill":"102a39","stroke":4.,"layer":2},
		_label("meter_label","Voltmeter",665,233,30),
		{"id":"display","type":"rectangle","x":646,"y":248,"width":222,"height":70,"color":"46dfc1","stroke":3.,"layer":3},
		_label("voltage","+3 V",688,302,42,"46dfc1"),
		_label("disconnected","—",735,302,42,"e2edf4"),
		_label("negative_reading","−3 V",688,302,42,"46dfc1"),
		_circle("red_port",672,368,10,"ff8184"),_circle("black_port",840,368,10,"e2edf4"),
		_label("energy","3 joules / coulomb",620,465,30,"ffc671")]
	var red_x:="lerpf(150,480,clampf((t-0.5)/2.6,0,1))"
	var black_x:="lerpf(480,150,clampf((t-0.5)/2.6,0,1))"
	var red_y:="200-58*sin(pi*clampf((t-0.5)/2.6,0,1))"
	var black_y:="200+50*sin(pi*clampf((t-0.5)/2.6,0,1))"
	var red:=_circle("red_probe",150,200,8,"ff8184")
	red.bindings={"x":red_x,"y":red_y};red.layer=5
	var black:=_circle("black_probe",480,200,8,"e2edf4")
	black.bindings={"x":black_x,"y":black_y};black.layer=5
	var red_lead:=_line("reference",672,368,-522,-168,"line","ff8184")
	red_lead.bindings={"width":red_x+"-672","height":red_y+"-368"};red_lead.layer=1
	var black_lead:=_line("black_lead",840,368,-360,-168,"line","e2edf4")
	black_lead.bindings={"width":black_x+"-840","height":black_y+"-368"};black_lead.layer=1
	objects.append_array([red,black,red_lead,black_lead])
	for object: Dictionary in objects:
		if object.id in ["meter_label","voltage","disconnected","negative_reading","red_port","black_port"]:object.layer=4
		if object.id=="voltage":object.end=.5
		elif object.id=="disconnected":object.start=.5001;object.end=3.0999
		elif object.id=="negative_reading":object.start=3.1
	var scene:=_scene("Measure the same two points in either order",objects,{},4.)
	scene.loop=false
	return scene

static func ampere_scene() -> Dictionary:
	var objects: Array=[{"id":"wire","type":"rectangle","x":80,"y":185,"width":820,"height":90,"color":"82c8dc"},_line("counting_point",600,145,0,170,"line","ffc671"),_label("count_label","Counting point",485,125,28,"ffc671"),_label("unit_packets","Each dot represents 1 C of positive charge",90,355,28),_label("example","Illustrative charge packets, not individual electrons",75,465,25)]
	for i in 6:
		var carrier:=_circle("charge_"+str(i),520.-80.*i,220.+20.*(i%2),10.,"46dfc1")
		carrier.bindings={"x":"minf(%s + 240 * minf(t,2), 880)"%str(520.-80.*i)}
		objects.append(carrier)
	for i in 7:
		var counter:=_label("count_"+str(i),"Charge counted: %d C / 6 C"%i,190,415,34,"ffc671")
		counter.start=float(i)/3.;counter.end=float(i+1)/3. if i<6 else 4.
		objects.append(counter)
	var result:=_scene("Six coulombs pass in two seconds",objects,{},4.)
	result.loop=false
	return result

static func resistor_scene() -> Dictionary:
	return _scene("Same current enters and leaves",[_line("wire_in",100,240,230),{"id":"resistor","type":"path","points":[[330,240],[350,210],[380,270],[410,210],[440,270],[470,210],[500,270],[530,240]],"color":"ffc671","stroke":5.},_line("wire_out",530,240,320),_line("current_in",150,180,150,0,"arrow","46dfc1"),_line("current_out",620,180,150,0,"arrow","46dfc1"),_label("current","Current in = current out",220,135,32),_line("voltage",330,320,200,0,"arrow"),_label("voltage_label","Voltage across R",300,365,28),_label("heat","Electrical energy → heat",250,440,30,"ffc671"),{"id":"heating","type":"circle","x":430,"y":240,"radius":50,"color":"ff8184","bindings":{"alpha":"0.15 + 0.25 * (1 + sin(t * 2))"}}])

static func sine_scene(kind: String="sine") -> Dictionary:
	# Match the graph's *plot* (after its axis margins) to the circle:
	# a unit sine amplitude is exactly the same 105 pixels as the vector.
	var wave:={"id":"wave","type":"graph","x":355.,"y":89.5,"width":540.,"height":385.,"x_min":0.,"x_max":8.,"y_min":-1.3,"y_max":1.3,"function":"sin(tau*u/8)","x_label":"time (s)","y_label":"current (A)","color":"46dfc1","bindings":{"progress":"clampf(t / 8, 0, 1)"}}
	var zero:=GraphGeometry.point(wave,Vector2.ZERO)
	var peak:=GraphGeometry.point(wave,Vector2(0.,1.))
	var end:=GraphGeometry.point(wave,Vector2(8.,0.))
	var radius:=zero.y-peak.y
	var center:=Vector2(185.,zero.y)
	var circle:={"id":"circle","type":"circle","x":center.x,"y":center.y,"radius":radius,"color":"82c8dc"}
	var vector:=_line("vector",center.x,center.y,radius,0,"arrow","ffc671")
	vector.bindings={"rotation":"-t * 360 / 8"}
	var tip:=_circle("projection_point",center.x,center.y,9,"ffc671")
	var tip_x:="%.4f + %.4f * cos(t * tau / 8)"%[center.x,radius]
	var tip_y:="%.4f - %.4f * sin(t * tau / 8)"%[center.y,radius]
	var marker_x:="%.4f + %.4f * clampf(t / 8, 0, 1)"%[zero.x,end.x-zero.x]
	tip.bindings={"x":tip_x,"y":tip_y}
	tip.layer=3
	var projection:=_line("projection_line",center.x,center.y,1.,0.,"line","ffc671")
	projection.bindings={"x":tip_x,"y":tip_y,"width":"("+marker_x+") - ("+tip_x+")"}
	projection.dash=true
	projection.layer=2
	var marker:=_circle("wave_point",zero.x,zero.y,8.,"46dfc1")
	marker.bindings={"x":marker_x,"y":tip_y}
	marker.layer=3
	var objects: Array=[circle,vector,wave,tip,projection,marker,_label("angle","One turn = one cycle",34,420,30),_label("projection","Same height",82,490,30,"ffc671")]
	if kind=="phase":
		wave.y_label="relative value"
		vector.color="46dfc1";tip.color="46dfc1";tip.fill="46dfc1"
		var second:=wave.duplicate(true)
		second.id="second_wave";second.function="sin(tau*u/8 + phase)";second.color="ffc671"
		objects.append(second)
		return _scene("Compare where two waves are in their cycles",objects,{"phase":[1.570796,-3.141593,3.141593]})
	return _scene("A rotating vector traces a sine wave",objects)

static func rms_scene() -> Dictionary:
	return _scene("Equal time forward and backward",[{"id":"wave","type":"graph","x":100,"y":140,"width":750,"height":250,"x_min":0.,"x_max":2.,"y_min":-2.5,"y_max":2.5,"points":[[0,2],[1,2],[1,-2],[2,-2]],"x_label":"time (s)","y_label":"current (A)","color":"46dfc1"},_label("forward","+2 A: resistor heats",120,430,28,"ffc671"),_label("backward","−2 A: resistor heats",520,430,28,"ffc671")],{},2.)

static func wave_scene() -> Dictionary:
	return _scene("Amplitude and midline are separate",[{"id":"wave","type":"graph","x":100,"y":140,"width":750,"height":260,"x_min":0.,"x_max":8.,"y_min":-2.,"y_max":6.,"function":"offset+amplitude*sin(tau*(u-shift)/period)","x_label":"input t","y_label":"output y","color":"46dfc1"},{"id":"midline","type":"graph","x":100,"y":140,"width":750,"height":260,"x_min":0.,"x_max":8.,"y_min":-2.,"y_max":6.,"function":"offset","x_label":"input t","y_label":"output y","color":"ffc671"},_label("meaning","Example: midline {offset}; amplitude {amplitude}",110,470,32)],{"offset":[2.,-2.,2.],"amplitude":[3.,-3.,3.],"shift":[1.,-2.,2.],"period":[4.,1.,8.]})

static func storage_scene(kind: String) -> Dictionary:
	var capacitor:=kind=="capacitor"
	var objects: Array=[{"id":"curve","type":"graph","x":330,"y":145,"width":570,"height":255,"x_min":0.,"x_max":5.,"y_min":0.,"y_max":1.1,"function":"1-exp(-u)","x_label":"time / time constant","y_label":"voltage / final" if capacitor else "current / final","color":"46dfc1","bindings":{"progress":"minf(t / 8, 1)"}},_label("meaning","Electric field stores energy" if capacitor else "Magnetic field stores energy",150,455,31),_label("model","Ideal RC charging example" if capacitor else "Ideal RL current-rise example",120,115,27,"ffc671")]
	if capacitor:
		objects.append_array([_line("lead_a",65,280,75),_line("plate_a",140,205,0,150),_line("plate_b",210,205,0,150),_line("lead_b",210,280,80),_label("component","C",155,175,40)])
	else:
		var coil: Array=[]
		for i in 61:coil.append([70.+float(i)*200./60.,280.+sin(float(i)*TAU/12.)*35.])
		objects.append({"id":"coil","type":"path","points":coil,"color":"ffc671","stroke":4.})
		objects.append(_label("component","L",155,175,40))
	return _scene("A change takes time",objects)

static func math_scene(kind: String,source: String="") -> Dictionary:
	if kind=="complex":
		var a:=-3. if "quadrant" in source.to_lower() else 3.;var b:=2.
		var supplied:=RegEx.create_from_string("([−-]?[0-9]+(?:[.][0-9]+)?)\\s*([+−-])\\s*j([0-9]+(?:[.][0-9]+)?)").search(source)
		if supplied!=null:a=float(supplied.get_string(1).replace("−","-"));b=float(supplied.get_string(3))*(-1. if supplied.get_string(2) in ["-","−"] else 1.)
		var extent:=maxf(6.,maxf(absf(a),absf(b))+1.)
		return _scene("Perpendicular components locate one number",[{"id":"plane","type":"graph","x":160,"y":130,"width":610,"height":290,"x_min":-extent,"x_max":extent,"y_min":-extent,"y_max":extent,"points":[[0,0],[a,0],[a,b],[0,0]],"x_label":"real coordinate","y_label":"imaginary coordinate","equal_axes":true,"color":"46dfc1"},_label("number","Example: %s %s j%s"%[str(a),"+" if b>=0. else "−",str(absf(b))],300,470,34)])
	if kind=="quadratic":
		var actual:=ConceptVisuals.quadratic(source)
		if not actual.is_empty():return actual
	var expression:="u*u" if kind=="quadratic" else "slope*u+intercept"
	return _scene("A graph connects inputs to outputs",[{"id":"function","type":"graph","x":135,"y":130,"width":700,"height":290,"x_min":-3.,"x_max":3.,"y_min":-1. if kind=="quadratic" else -7.,"y_max":10. if kind=="quadratic" else 7.,"function":expression,"x_label":"input x","y_label":"output y","color":"46dfc1"},_label("rule","Example: y = x²" if kind=="quadratic" else "Example: m = {slope}; b = {intercept}",250,470,34)],{} if kind=="quadratic" else {"slope":[2.,-2.,2.],"intercept":[0.,-1.,1.]})

static func scaling_scene() -> Dictionary:
	return _scene("Different units, the same quantity",[_label("value","0.00450 A",90,220,44),_line("scale",360,205,180,0,"arrow","ffc671"),_label("converted","4.50 mA",590,220,44),_label("factor","× 1000 in the number",290,165,25,"ffc671"),_label("unit","÷ 1000 in the unit size",290,270,25,"ffc671"),{"id":"small_units","type":"rectangle","x":110,"y":330,"width":720,"height":55,"color":"46dfc1"},_label("same","Same amount of current; same three significant digits",90,445,28)])

static func measurement_scene() -> Dictionary:
	return _scene("Read the quantity, the number, and the unit",[{"id":"display","type":"rectangle","x":165,"y":140,"width":620,"height":130,"color":"82c8dc"},_label("reading","12.00 V",310,230,62,"46dfc1"),_line("number_arrow",335,320,0,-50,"arrow","ffc671"),_line("unit_arrow",590,320,0,-50,"arrow","ffc671"),_label("number","Number",270,370),_label("unit","Unit: volts",540,370),_label("qualification","More digits do not prove greater accuracy",145,455,30)])

static func crossing_scene() -> Dictionary:
	return _scene("Crossing wires and connected wires",[_line("left_horizontal",80,220,310),{"id":"bridge","type":"path","points":[[235,110],[235,190],[217,205],[217,235],[235,250],[235,340]],"color":"ffc671","stroke":5.},_label("separate","No junction: separate wires",55,410,28),_line("right_horizontal",570,220,300),_line("right_vertical",720,110,0,230,"line","ffc671"),_circle("junction",720,220,12,"46dfc1"),_label("connected","Junction dot: connected",565,410,28)])

static func field_scene() -> Dictionary:
	var objects: Array=[{"id":"area","type":"rectangle","x":400,"y":140,"width":150,"height":250,"color":"ffc671","fill":"ffc67122"},_label("area_label","Perpendicular area A",310,445,30,"ffc671"),_label("flux_label","Magnetic flux Φ passes through the area",150,110,28),_label("relationship","Uniform field: B = Φ / A",235,490,29)]
	for i in 4:objects.append(_line("field_"+str(i),140,175+i*60,650,0,"arrow","46dfc1"))
	return _scene("Magnetic field through an area",objects)

static func transformer_scene() -> Dictionary:
	var objects: Array=[{"id":"core","type":"rectangle","x":380,"y":145,"width":200,"height":245,"color":"82c8dc"},_label("primary","Primary: Np turns",65,130,28),_label("secondary","Secondary: Ns turns",610,130,28),_label("ratio","Ideal voltage ratio: Vp / Vs = Np / Ns",155,460,30),_label("field","Changing linked flux",335,110,25,"ffc671")]
	for side in 2:
		var points: Array=[]
		for i in 97:
			var angle:=float(i)*TAU/24.
			points.append([float(315+330*side)+sin(angle)*48.,165.+float(i)*2.1])
		objects.append({"id":"primary_coil" if side==0 else "secondary_coil","type":"path","points":points.slice(0,64),"color":"46dfc1" if side==0 else "ffc671","stroke":4.})
	objects.append({"id":"flux","type":"arrow","x":480,"y":180,"width":0.,"height":150.,"color":"ffc671","bindings":{"alpha":"0.35 + 0.6 * absf(sin(t))"}})
	return _scene("Two coils share changing magnetic flux",objects)

static func motor_scene() -> Dictionary:
	return _scene("Torque turns a shaft",[{"id":"stator","type":"circle","x":330,"y":275,"radius":145,"color":"82c8dc"},{"id":"rotor","type":"circle","x":330,"y":275,"radius":105,"color":"46dfc1"},{"id":"shaft_direction","type":"arrow","x":330,"y":275,"width":95.,"height":0.,"color":"ffc671","bindings":{"rotation":"-t*90"}},_label("fixed","Stator",80,130,30),_label("moving","Rotor and shaft",500,220,30),_label("torque","Torque (N·m)",500,285,27),_label("speed","Angular speed: rad/s",500,340,27),_label("power","Shaft power = torque × angular speed",135,465,30)])

static func circuit(kind: String) -> Dictionary:
	var branches: Array=[{"parts":[{"kind":"battery","label":"Source"}],"reverse":true,"current":"I" if kind=="series" else "Itotal"}]
	if kind=="series":branches.append({"parts":[{"kind":"resistor","label":"R1"},{"kind":"resistor","label":"R2"}],"nodes":["C"],"current":"I"})
	else:
		branches.append({"parts":[{"kind":"resistor","label":"R1"}],"current":"I1"})
		branches.append({"parts":[{"kind":"resistor","label":"R2"}],"current":"I2"})
	return {"circuit":{"terminals":["A","B"],"branches":branches}}

static func _element(id: String,kind: String,value: Variant,stage: int=0) -> Dictionary:
	var result:={"id":id,"kind":kind,"stage":stage}
	result["scene" if kind=="animation" else "command" if kind=="diagram" else "text"]=value
	return result

static func _beat(id: String,narration: String,focus: Array,reveal: Array,stage: int=0,commands: Array=[]) -> Dictionary:
	return {"id":id,"narration":narration,"focus_ids":focus,"reveal_ids":reveal,"stage":stage,"animation_commands":commands,"inspection_ms":700 if not commands.is_empty() else 450,"teacher_action":{"op":"point","target":focus[0]} if not focus.is_empty() else {}}

static func _command(op: String,value: Variant=null,target: String="demo") -> Dictionary:
	var command:={"op":op}
	if value!=null:command.value=value
	return {"target":target,"command":command}

static func authored(fact: Dictionary,teacher: String="") -> Dictionary:
	var title:=str(fact.get("title",fact.get("focus","Key idea")))
	var source:=str(fact.get("text",""))
	var kind:=family(title)
	if str(fact.get("kind","concept")) not in ["concept",""]:return {}
	var reviewed_titles:=["charge","current","current flow","current and charge flow","charge and complete paths","ampere","current and amperes","voltage","voltage and energy","voltage and reference points","resistance","resistance and heat","alternating current","rms meaning","electrical node","series path","series paths","parallel endpoints","connections in a drawing"]
	if title.to_lower() not in reviewed_titles:return {}
	var elements: Array=[]
	var beats: Array=[]
	match kind:
		"charge":
			elements=[_element("demo","animation",charge_scene()),_element("meaning","text","Q: charge\nUnit: coulomb (C)\nCharge moves; it is not used up.")]
			beats=[_beat("particles","Charge is a property of particles: electrons carry negative charge and protons carry positive charge.",["demo.electron","demo.proton"],["demo"]),_beat("metal","Some electrons can move through a metal, so the circuit moves charge rather than using it up.",["demo.electron","meaning"],["meaning"]),_beat("units","We measure the amount of charge in coulombs, written C.",["meaning"],[])]
		"current":
			elements=[_element("demo","animation",flow_scene()),_element("meaning","text","Current = charge passing per second\nNot the speed of one electron\nCharge: coulombs (C)\nClosed path + energy source")]
			beats=[_beat("wire","Look at this wire and the marked counting line.",["demo.wire","demo.counting_point"],["demo"]),_beat("rate","Current tells us how much charge crosses that line each second, not how fast one electron moves.",["demo.counting_point","meaning"],["meaning"],0,[_command("play")]),_beat("path","A complete conducting path lets charge circulate, while the source supplies energy.",["demo.wire","demo.source"],[]),_beat("direction","The green arrow is conventional current; the electrons in this metal drift the other way.",["demo.current_direction","demo.electron_direction"],[])]
		"ampere":
			elements=[_element("demo","animation",ampere_scene()),_element("formula","equation","I = ΔQ / Δt\n1 A = 1 C/s"),_element("given","text","6 C passes in 2 s\nQ: charge (C)\nt: time (s)\nI: average current (A)"),_element("result","equation","I = 6 C / 2 s = 3 A",1)]
			beats=[_beat("unit","One ampere means one coulomb of charge passes this line each second.",["demo.counting_point","formula"],["demo","formula"],0,[_command("pause")]),_beat("relationship","For average current over an interval, divide the charge that passed by the time it took.",["formula"],[]),_beat("given","Here six coulombs pass in two seconds; Q is charge in coulombs and t is time in seconds.",["given","demo.counting_point"],["given"],0,[_command("restart")]),_beat("calculation","Six divided by two gives three amperes of average current.",["result"],["result"],1)]
		"voltage":
			elements=[_element("demo","animation",voltage_scene()),_element("formula","equation","V = energy / charge\n1 V = 1 J/C"),_element("reference","text","VAB = +3 V\nVBA = −3 V\nSame points, reversed reference")]
			beats=[_beat("points","Voltage compares two points: A is at five volts and B is at two volts, measured from the same zero reference on opposite sides of this resistor.",["demo.point_a","demo.point_b"],["demo"],0,[_command("pause")]),_beat("reading","With the red probe on A and the black probe on B, five minus two gives positive three volts.",["demo.reference","demo.black_lead","demo.voltage"],[]),_beat("energy","Each coulomb of charge moving through this resistor transfers three joules of energy.",["formula","demo.energy","demo.resistor"],["formula"]),_beat("unit","One volt means one joule per coulomb, so three joules per coulomb gives three volts.",["formula","demo.energy"],[]),_beat("swap","Watch the probes trade places: the meter now measures two minus five, which is negative three volts.",["demo.reference","demo.red_probe","demo.black_probe"],[],0,[_command("restart")]),_beat("sign","The resistor and its current have not changed; only the direction of the voltage measurement changed.",["reference","demo.negative_reading"],["reference"],0,[_command("seek",3.5),_command("pause")])]
		"resistance":
			elements=[_element("demo","animation",resistor_scene()),_element("formula","equation","R = V / I\nUnit: ohm (Ω)"),_element("comparison","text","Same voltage, more resistance → less current\nFor an ohmic resistor at fixed temperature")]
			beats=[_beat("resistor","This resistor needs a voltage across it to make current flow, and it transfers electrical energy into heat.",["demo.resistor","demo.heat"],["demo"]),_beat("ratio","Resistance compares that voltage with the current through an ohmic component; we measure it in ohms.",["formula","demo.voltage"],["formula"]),_beat("conservation","The same current enters and leaves: the resistor uses electrical energy, not charge.",["demo.current_in","demo.current_out"],[]),_beat("change","With the same voltage and temperature, increasing the resistance reduces the current.",["comparison"],["comparison"])]
		"sine":
			elements=[_element("demo","animation",sine_scene()),_element("meaning","text","Above zero: one direction\nBelow zero: opposite direction\nThis example is sinusoidal AC")]
			beats=[_beat("motion","Watch the rotating arrow: its height traces this smooth sine wave.",["demo.vector","demo.wave"],["demo"],0,[_command("restart")]),_beat("positive","Above zero, current flows in our chosen positive direction.",["demo.wave","meaning"],["meaning"],0,[_command("seek",2.),_command("pause")]),_beat("negative","Below zero, current flows the other way; AC voltage can also reverse polarity.",["demo.wave"],[],0,[_command("seek",6.)]),_beat("moment","One reading tells us only that moment; a full turn shows a complete repeating cycle.",["demo.vector","demo.wave"],[],0,[_command("play")]),_beat("shape","This is sinusoidal AC, but other wave shapes can also alternate direction.",["meaning"],[])]
		"rms":
			elements=[_element("demo","animation",rms_scene()),_element("average","equation","Average = (2 − 2) / 2\n= 0 A"),_element("heat","text","Both directions heat the same resistor."),_element("square","equation","2² = 4\n(−2)² = 4",1),_element("mean","equation","Mean square = (4 + 4) / 2\n= 4 A²",1),_element("root","equation","RMS = √4 = 2 A",1),_element("result","equation","RMS = √((2² + (−2)²) / 2)\n= 2 A",2),_element("dc","text","Same heating as steady 2 A DC\nSame fixed resistance\nPeak / √2 applies to a sine wave, not every AC shape",2)]
			beats=[_beat("two_directions","Say the current goes forward at two amps, then backward at two amps, for equal amounts of time.",["demo.wave"],["demo"]),_beat("average","Average those signed numbers and we get zero, even though the same resistor keeps getting hot in both directions.",["average","heat"],["average","heat"]),_beat("square","Square each number first, so both two squared and negative two squared become four.",["square"],["square"],1),_beat("mean","Average those squares: four plus four, divided by two, is four amps squared.",["mean"],["mean"],1),_beat("root","Take the square root and we get two amps; that is root mean square, or RMS.",["root"],["root"],1),_beat("dc","This heats the same fixed resistor like steady two-amp DC; peak divided by the square root of two is a sine-wave rule, not a rule for every AC shape.",["result","dc"],["result","dc"],2)]
		"parallel","series":
			elements=[_element("circuit","diagram",circuit(kind)),_element("rule","text","Both ends must connect to the same two nodes." if kind=="parallel" else "One unbranched path: the same current throughout."),_element("equation","equation","V1 = V2\nI = I1 + I2" if kind=="parallel" else "I1 = I2\nV = V1 + V2")]
			if title.to_lower()=="connections in a drawing":
				elements=[_element("demo","animation",crossing_scene()),_element("circuit","diagram",circuit("parallel"),1),_element("rule","text","Trace the source → load → return\nUse nodes, not nearby positions",1)]
				beats=[_beat("crossing","These wires cross on the page, but the bridge keeps them separate.",["demo.bridge"],["demo"]),_beat("junction","Here the dot marks an electrical junction, so the wires are connected.",["demo.junction"],[]),_beat("trace","Trace the source, load and return using connected nodes instead of guessing from positions on the page.",["circuit","rule"],["circuit","rule"],1)]
			elif title.to_lower()=="electrical node":beats=[_beat("node","All points joined by ideal wire are one node and share the same voltage relative to a reference.",["circuit.A","circuit.B"],["circuit"]),_beat("shape","Bending or stretching a drawn wire changes its shape, not which points are connected.",["circuit.A","rule"],["rule"])]
			elif kind=="series":beats=[_beat("path","Trace this single path through both resistors: there is no junction where the current can split.",["circuit.R1","circuit.R2"],["circuit"]),_beat("current","That makes the current through both components the same, although their voltage drops can differ.",["rule","equation"],["rule","equation"])]
			else:beats=[_beat("ends","Trace the two ends of each branch: both resistors connect between the same two labelled nodes.",["circuit.A","circuit.B","circuit.R1","circuit.R2"],["circuit"]),_beat("definition","That makes them parallel; sharing just one junction would not be enough.",["rule"],["rule"]),_beat("voltage","They share the same voltage because both branches start and finish at the same two nodes.",["equation","circuit.A","circuit.B"],["equation"]),_beat("current","Current can divide between the branches and then rejoin; nearby lines are connected only when the circuit marks a connection.",["equation","circuit.I1","circuit.I2"],[])]
		_:
			return {}
	var result:={"title":title,"layout":"auto","elements":elements,"beats":beats,"concept_ids":[str(fact.get("id",""))],"prerequisites":fact.get("requires",[]),"source_text":source,"concept_family":kind,"reviewed_template":true}
	if teacher=="mr_bro" and not beats.is_empty():
		# Tone changes the opening, not the scientific relationships or diagram.
		beats[0].narration="Alright, "+str(beats[0].narration).left(1).to_lower()+str(beats[0].narration).substr(1)
	return result

static func generic_visual(fact: Dictionary,diagram: String="") -> Dictionary:
	var source:=str(fact.get("text",""))
	var body:=source.to_lower()
	var exact_example:=ConceptVisuals.source_application(source)
	if not exact_example.is_empty():return _element("demo","animation",exact_example)
	if ("sine" in body or "sinusoid" in body) and "square" in body and ("rms" in body or "peak" in body):
		return _element("demo","animation",ConceptVisuals.waveform_comparison())
	if "rotating reference" in body:
		var reference:=sine_scene()
		for object: Dictionary in reference.objects:
			if object.id=="wave":object.y_label="relative value"
		return _element("demo","animation",reference)
	if ("sinusoid" in body or "sine wave" in body or "cycle" in body or "period" in body) and ("frequency" in body or "hz" in body):
		var periodic:=ConceptVisuals.periodic_example(source)
		if not periodic.is_empty():return _element("demo","animation",periodic)
	var switching:=SwitchingVisuals.build(fact)
	if not switching.is_empty():return _element("demo","animation",switching)
	var spatial_math:=ConceptVisuals.MathConcepts.build(fact)
	if not spatial_math.is_empty():return _element("demo","animation",spatial_math)
	if "DGS266" in str(fact.get("id","")):
		var digital:=ConceptVisuals.digital(str(fact.get("text","")),str(fact.get("title","")))
		return _element("demo","animation",digital) if not digital.is_empty() else {}
	var kind:=family(str(fact.get("title",fact.get("focus",""))))
	var text:=str(fact.get("text","")).to_lower()
	var title:=str(fact.get("title",fact.get("focus",""))).to_lower()
	var electrical: bool="ELM253" in str(fact.get("id","")) or "ETY155" in str(fact.get("id",""))
	var mathematics: bool="MTH147" in str(fact.get("id","")) or "MTH255" in str(fact.get("id",""))
	if mathematics:
		var actual_quadratic:=ConceptVisuals.quadratic(str(fact.get("text","")))
		if not actual_quadratic.is_empty():return _element("demo","animation",actual_quadratic)
		var actual_power:=ConceptVisuals.complex_power(str(fact.get("text","")))
		if not actual_power.is_empty():return _element("demo","animation",actual_power)
		if not ConceptVisuals.GeneratedMath.waveform_parameters(str(fact.get("text",""))).is_empty():return _element("demo","animation",ConceptVisuals.waveform(str(fact.get("text",""))))
	if mathematics and kind=="sine":kind="wave"
	if electrical:
		if title in ["cycle and polarity","period and frequency"]:
			var periodic:=sine_scene()
			periodic.objects[2].y_label="relative signal"
			periodic.objects[4].text="Example: T = 8 s; f = 0.125 Hz"
			return _element("demo","animation",periodic)
		if title=="relative cycle position":return _element("demo","animation",sine_scene("phase"))
		if "fixed inductor" in text and "fixed capacitor" in text:return _element("demo","animation",ConceptVisuals.reactance_trends())
		if "branch-current magnitudes cancel" in text or "sum of all branch-current magnitudes" in text:return _element("demo","animation",ConceptVisuals.cancelling_currents())
		if title=="node identity" and "breadboard" in text:return _element("demo","animation",ConceptVisuals.breadboard_nodes())
		if title in ["two-terminal boundary","load current","load power","nonnegative square argument","equality condition"]:
			return _element("diagram","diagram",{"circuit":{"terminals":["A","B"],"branches":[{"parts":[{"kind":"battery","label":"Vth"},{"kind":"resistor","label":"Rth"}],"reverse":true,"current":"I"},{"parts":[{"kind":"resistor","label":"RL"}],"current":"I"}]}})
		if title in ["one series current","resistance addition","one series path and voltage drops"]:kind="series"
		elif title in ["adding branches","measurement check","nodes and shared voltage","node tracing"]:kind="parallel"
		elif title in ["changing voltage","capacitance"]:kind="capacitor"
		elif title in ["induced opposition","real coil losses"] or ("inductors oppose changes" in text):kind="inductor"
		elif title in ["reactive sign convention","applying real and reactive branch power"]:return _element("demo","animation",ConceptVisuals.reactive_signs())
		elif title in ["voltage per turn","ac operating condition","practical differences"]:kind="transformer"
		elif title=="applying three phase sources and connections":return _element("demo","animation",ConceptVisuals.balanced_phases())
		elif title in ["magnitude and quadrant","angle and reference"]:kind="complex"
		elif title=="uniform track fraction":return _element("demo","animation",ConceptVisuals.potentiometer())
	if kind.is_empty():
		if "crossing" in text and "junction" in text:return _element("demo","animation",crossing_scene())
		if "digits" in text and ("accuracy" in text or "precise" in text):return _element("demo","animation",measurement_scene())
		if "15 rather than 15000" in text:
			var conversion:=scaling_scene()
			conversion.objects[0].text="15 kΩ";conversion.objects[2].text="15000 Ω";conversion.objects[-1].text="The same resistance; 15 Ω is 1000 times smaller"
			return _element("demo","animation",conversion)
		var related:=ConceptVisuals.build(fact)
		if not related.is_empty():return _element("demo","animation",related)
		if "DGS266" in str(fact.get("id","")):return {}
		if "capacitor" in text and ("time constant" in text or "electric field" in text):kind="capacitor"
		elif "inductor" in text and ("time constant" in text or "magnetic field" in text):kind="inductor"
		elif "phasor" in text or "imaginary" in text or "reactive" in text or "impedance" in text or "admittance" in text or "reactance" in text:kind="complex"
		elif "sinusoid" in text or "waveform" in text or ("frequency" in text and "period" in text):kind="wave"
		elif "unit-circle" in text or "unit circle" in text or "angle families" in text:kind="trigonometry"
		elif "parallel" in text or "same two nodes" in text or ("junction" in text and "current" in text) or "two unequal resistors connected across" in text:kind="parallel"
		elif "primary" in text and "secondary" in text:kind="transformer"
		elif "magnetic" in text or "flux" in text:kind="magnetic"
		elif "torque" in text or "rotor" in text or "rpm" in text:kind="motor"
		elif "voltmeter" in text or "voltage measurement" in text:kind="voltmeter"
		elif "ammeter" in text or "current meter" in text:kind="ammeter"
		elif "coulomb" in text and "second" in text:kind="ampere"
		elif "resistor" in text or "Ω" in str(fact.get("text","")) or "watts" in text:kind="resistance"
		elif "voltage" in text:kind="voltage"
		elif "perpendicular" in text or "quadrant" in text or "polar" in text or "j²" in text:kind="complex"
		elif "exponent" in text or "significant" in text or "prefix" in text or "decimal" in text:kind="scaling"
	if kind in ["current","ampere"]:return _element("demo","animation",flow_scene())
	if kind=="sine":return _element("demo","animation",sine_scene())
	if kind=="wave":return _element("demo","animation",ConceptVisuals.waveform(str(fact.get("text",""))))
	if kind=="rms":return _element("demo","animation",rms_scene())
	if kind=="voltage":return _element("demo","animation",voltage_scene())
	if kind=="resistance":return _element("demo","animation",resistor_scene())
	if kind in ["parallel","series"]:return _element("diagram","diagram",circuit(kind))
	if kind=="scaling":return _element("demo","animation",scaling_scene())
	if kind=="measurement":return _element("demo","animation",measurement_scene())
	if kind=="magnetic":return _element("demo","animation",field_scene())
	if kind=="transformer":return _element("demo","animation",transformer_scene())
	if kind=="motor":return _element("demo","animation",motor_scene())
	if kind in ["capacitor","inductor"]:return _element("demo","animation",storage_scene(kind))
	if kind in ["phase","trigonometry"]:
		var scene:=sine_scene("phase" if kind=="phase" else "sine")
		if kind=="trigonometry":
			for object in scene.objects:
				if object.id=="wave":object.x_min=0.;object.x_max=TAU;object.function="sin(u)";object.x_label="angle (radians)";object.y_label="sin(angle)"
				elif object.id=="projection":object.text="Vertical coordinate = sin(angle)"
			scene.title="A unit-circle height is the sine of its angle"
		return _element("demo","animation",scene)
	if kind in ["complex","quadratic","linear"]:return _element("demo","animation",math_scene(kind,str(fact.get("text",""))))
	if kind in ["voltmeter","ammeter","resolution"]:return _element("diagram","diagram",{"lesson_diagram":"meter_resolution" if kind=="resolution" else kind})
	if not diagram.is_empty():return _element("diagram","diagram",{"symbol":diagram} if diagram in ["resistor","capacitor","inductor"] else {"lesson_diagram":"charge_flow" if diagram=="conductor" else "ac_current" if diagram=="ac_wave" else diagram})
	return {}
