extends RefCounted
## Reusable, reviewed illustrations. These are concept building blocks, not a
## course schedule: the permanent curriculum still selects and orders facts.
const Speech=preload("res://scripts/campus/academics/character_speech.gd")

static func family(title: String,text: String="") -> String:
	var name:=title.to_lower()
	if "rms meaning" in name or "root mean square" in name:return "rms"
	if "parallel" in name or "electrical node" in name or "node potential" in name or "connections in a drawing" in name:return "parallel"
	if "series path" in name:return "series"
	if "voltage and" in name or name=="voltage":return "voltage"
	if "ampere" in name:return "ampere"
	if "current and charge" in name or "charge and complete" in name:return "current"
	if name=="charge":return "charge"
	if name=="resistance" or "resistance and heat" in name or "ohm's law" in name or "ohmic" in name or "proportional behavior" in name:return "resistance"
	if "alternating current" in name or "sinusoid" in name:return "sine"
	if "capacitor" in name and "reactance" not in name:return "capacitor"
	if "inductor" in name and "reactance" not in name:return "inductor"
	if "phase" in name and "three" not in name:return "phase"
	if "complex number" in name or "complex plane" in name or "rectangular" in name or name in ["perpendicular components","imaginary unit","magnitude","projections","quadrant and zero","radians and equivalent angles","exponential form"]:return "complex"
	if "quadratic" in name or "parabola" in name:return "quadratic"
	if "unit circle" in name or "trigonometric" in name or "sine and cosine" in name:return "trigonometry"
	if "linear function" in name or "straight line" in name or "slope" in name:return "linear"
	if "voltage measurement" in name or "voltmeter" in name:return "voltmeter"
	if "current measurement" in name or "ammeter" in name:return "ammeter"
	if "resolution" in name:return "resolution"
	if "place value" in name or "scientific" in name or "engineering form" in name or "engineering prefixes" in name or "exponent" in name or "scaling" in name or "significant" in name:return "scaling"
	if "range" in name or "accuracy" in name or "rounding" in name or "measurement and units" in name:return "measurement"
	# Composite applications retain their own complete source, rather than
	# receiving a different hardcoded example because one keyword matched.
	if name.is_empty():return family(text.left(100))
	return ""

static func simple_language(text: String) -> String:
	var replacements:={"per unit charge":"for each coulomb of charge","DC-equivalent heating value":"steady DC value that gives the same heating","Squaring prevents opposite signs from cancelling.":"Squaring makes both the positive and negative values positive.","instantaneous values":"values at each moment","instantaneous reading":"reading at one moment","electrical potential":"voltage relative to a reference","proportional":"changes by the same factor","ambiguous":"unclear","magnitude":"size","energizing":"switching on","Finite":"Limited","finite":"limited","dissipates":"transfers","dissipation":"transfer to heat"}
	var result:=text
	for before: String in replacements:result=result.replace(before,replacements[before])
	return result

static func _scene(title: String,objects: Array,parameters: Dictionary={},duration: float=8.) -> Dictionary:
	return {"version":1,"title":title,"duration":duration,"loop":true,"parameters":parameters,"objects":objects}

static func _label(id: String,text: String,x: float,y: float,font: int=30,color: String="e2edf4") -> Dictionary:
	return {"id":id,"type":"text","text":text,"x":x,"y":y,"font":font,"width":850.,"color":color}

static func _line(id: String,x: float,y: float,w: float,h: float=0.,kind: String="line",color: String="82c8dc") -> Dictionary:
	return {"id":id,"type":kind,"x":x,"y":y,"width":w,"height":h,"color":color,"stroke":4.}

static func _circle(id: String,x: float,y: float,radius: float,color: String="46dfc1") -> Dictionary:
	return {"id":id,"type":"circle","x":x,"y":y,"radius":radius,"color":color,"fill":color}

static func charge_scene() -> Dictionary:
	return _scene("Charge belongs to particles",[_circle("electron",240,225,40,"82c8dc"),_label("minus","−",222,237,48),_label("electron_label","Electron: negative charge",80,325),_circle("proton",690,225,40,"ffc671"),_label("plus","+",672,237,48),_label("proton_label","Proton: positive charge",520,325),_label("unit","Charge Q is measured in coulombs (C)",100,420)])

static func flow_scene() -> Dictionary:
	var objects: Array=[{"id":"wire","type":"path","points":[[100,175],[830,175],[830,370],[100,370],[100,175]],"color":"82c8dc","stroke":5.},_line("counting_point",470,135,0,80,"line","ffc671"),_label("count_label","Count charge crossing here",300,110,28,"ffc671"),_line("current_direction",540,225,170,0,"arrow","46dfc1"),_label("current_label","Conventional current →",430,275,25),_line("electron_direction",350,310,-170,0,"arrow","82c8dc"),_label("electron_label","Electrons drift the other way",180,345,25),{"id":"source","type":"rectangle","x":65,"y":245,"width":70,"height":55,"color":"ffc671"},_label("source_label","Energy source",30,425,25)]
	for i in 7:
		var carrier:=_circle("carrier_"+str(i),0,175,8,"82c8dc")
		carrier.bindings={"x":"830 - fmod(t * 65 + %d, 730)"%(i*104)}
		objects.append(carrier)
	return _scene("Charge flow in a complete path",objects)

static func voltage_scene() -> Dictionary:
	return _scene("Voltage compares two points",[_line("wire",150,250,660),_circle("point_a",210,250,12,"ffc671"),_circle("point_b",750,250,12,"46dfc1"),_label("a","A",195,205,38,"ffc671"),_label("b","B",735,205,38,"46dfc1"),_line("reference",230,320,500,0,"arrow"),_label("voltage","VAB = +3 V     VBA = −3 V",200,385,32),_label("energy","3 joules transferred for each coulomb",145,450,28)])

static func resistor_scene() -> Dictionary:
	return _scene("Same current enters and leaves",[_line("wire_in",100,240,230),{"id":"resistor","type":"path","points":[[330,240],[350,210],[380,270],[410,210],[440,270],[470,210],[500,270],[530,240]],"color":"ffc671","stroke":5.},_line("wire_out",530,240,320),_line("current_in",150,180,150,0,"arrow","46dfc1"),_line("current_out",620,180,150,0,"arrow","46dfc1"),_label("current","Current in = current out",220,135,32),_line("voltage",330,320,200,0,"arrow"),_label("voltage_label","Voltage across R",300,365,28),_label("heat","Electrical energy → heat",250,440,30,"ffc671"),{"id":"heating","type":"circle","x":430,"y":240,"radius":50,"color":"ff8184","bindings":{"alpha":"0.15 + 0.25 * (1 + sin(t * 2))"}}])

static func sine_scene(kind: String="sine") -> Dictionary:
	var objects: Array=[{"id":"circle","type":"circle","x":185,"y":270,"radius":105,"color":"82c8dc"},_line("vector",185,270,105,0,"arrow","ffc671"),{"id":"wave","type":"graph","x":355,"y":140,"width":540,"height":280,"x_min":0.,"x_max":8.,"y_min":-1.3,"y_max":1.3,"function":"sin(tau*u/8)","x_label":"time (s)","y_label":"current (A)","color":"46dfc1","bindings":{"progress":"fmod(t, 8) / 8"}},_label("angle","One turn = one cycle",60,455,27),_label("projection","Vertical position gives the current",355,470,26),_circle("projection_point",185,270,9,"ffc671")]
	objects[1].bindings={"rotation":"-t * 360 / 8"}
	objects[-1].bindings={"x":"185 + 105 * cos(t * tau / 8)","y":"270 - 105 * sin(t * tau / 8)"}
	if kind=="phase":
		objects.append({"id":"second_wave","type":"graph","x":355,"y":140,"width":540,"height":280,"x_min":0.,"x_max":8.,"y_min":-1.3,"y_max":1.3,"function":"sin(tau*u/8 + phase)","x_label":"time (s)","y_label":"relative value","color":"ffc671","bindings":{"progress":"fmod(t, 8) / 8"}})
		return _scene("Compare where two waves are in their cycles",objects,{"phase":[1.570796,-3.141593,3.141593]})
	return _scene("A rotating vector traces a sine wave",objects)

static func rms_scene() -> Dictionary:
	return _scene("Equal time forward and backward",[{"id":"wave","type":"graph","x":100,"y":140,"width":750,"height":250,"x_min":0.,"x_max":2.,"y_min":-2.5,"y_max":2.5,"points":[[0,2],[1,2],[1,-2],[2,-2]],"x_label":"time (s)","y_label":"current (A)","color":"46dfc1"},_label("forward","+2 A: resistor heats",120,430,28,"ffc671"),_label("backward","−2 A: resistor heats",520,430,28,"ffc671")],{},2.)

static func storage_scene(kind: String) -> Dictionary:
	var capacitor:=kind=="capacitor"
	var objects: Array=[{"id":"curve","type":"graph","x":90,"y":145,"width":780,"height":255,"x_min":0.,"x_max":5.,"y_min":0.,"y_max":1.1,"function":"1-exp(-u)","x_label":"time / time constant","y_label":"voltage / final" if capacitor else "current / final","color":"46dfc1","bindings":{"progress":"minf(t / 8, 1)"}},_label("meaning","Electric field stores energy" if capacitor else "Magnetic field stores energy",150,455,31),_label("model","Ideal RC charging example" if capacitor else "Ideal RL current-rise example",120,115,27,"ffc671")]
	return _scene("A change takes time",objects)

static func math_scene(kind: String) -> Dictionary:
	if kind=="complex":
		return _scene("A complex number is a point on a plane",[{"id":"plane","type":"graph","x":160,"y":130,"width":610,"height":290,"x_min":-1.,"x_max":4.,"y_min":-1.,"y_max":4.,"points":[[0,0],[3,2]],"x_label":"real coordinate","y_label":"imaginary coordinate","equal_axes":true,"color":"46dfc1"},_label("number","Example: 3 + j2",300,470,34)])
	var expression:="u*u" if kind=="quadratic" else "slope*u"
	return _scene("A graph connects inputs to outputs",[{"id":"function","type":"graph","x":135,"y":130,"width":700,"height":290,"x_min":-3.,"x_max":3.,"y_min":-1. if kind=="quadratic" else -6.,"y_max":10. if kind=="quadratic" else 6.,"function":expression,"x_label":"input x","y_label":"output y","color":"46dfc1"},_label("rule","Example: y = x²" if kind=="quadratic" else "Example: y = {slope}x",250,470,34)],{} if kind=="quadratic" else {"slope":[2.,-2.,2.]})

static func scaling_scene() -> Dictionary:
	return _scene("Different units, the same quantity",[_label("value","0.00450 A",90,220,44),_line("scale",360,205,180,0,"arrow","ffc671"),_label("converted","4.50 mA",590,220,44),_label("factor","× 1000 in the number",290,165,25,"ffc671"),_label("unit","÷ 1000 in the unit size",290,270,25,"ffc671"),{"id":"small_units","type":"rectangle","x":110,"y":330,"width":720,"height":55,"color":"46dfc1"},_label("same","Same amount of current; same three significant digits",90,445,28)])

static func measurement_scene() -> Dictionary:
	return _scene("Read the quantity, the number, and the unit",[{"id":"display","type":"rectangle","x":165,"y":140,"width":620,"height":130,"color":"82c8dc"},_label("reading","12.00 V",310,230,62,"46dfc1"),_line("number_arrow",335,320,0,-50,"arrow","ffc671"),_line("unit_arrow",590,320,0,-50,"arrow","ffc671"),_label("number","Number",270,370),_label("unit","Unit: volts",540,370),_label("qualification","More digits do not prove greater accuracy",145,455,30)])

static func crossing_scene() -> Dictionary:
	return _scene("Crossing wires and connected wires",[_line("left_horizontal",80,220,310),{"id":"bridge","type":"path","points":[[235,110],[235,190],[217,205],[217,235],[235,250],[235,340]],"color":"ffc671","stroke":5.},_label("separate","No junction: separate wires",55,410,28),_line("right_horizontal",570,220,300),_line("right_vertical",720,110,0,230,"line","ffc671"),_circle("junction",720,220,12,"46dfc1"),_label("connected","Junction dot: connected",565,410,28)])

static func circuit(kind: String) -> Dictionary:
	var branches: Array=[{"parts":[{"kind":"battery","label":"Source"}],"reverse":true,"current":"I"}]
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
	var elements: Array=[]
	var beats: Array=[]
	match kind:
		"charge":
			elements=[_element("demo","animation",charge_scene()),_element("meaning","text","Q: charge\nUnit: coulomb (C)\nCharge moves; it is not used up.")]
			beats=[_beat("particles","Charge is a property of particles: electrons carry negative charge and protons carry positive charge.",["demo.electron","demo.proton"],["demo"]),_beat("metal","Some electrons can move through a metal, so the circuit moves charge rather than using it up.",["demo.electron","meaning"],["meaning"]),_beat("units","We measure the amount of charge in coulombs, written C.",["meaning"],[])]
		"current":
			elements=[_element("demo","animation",flow_scene()),_element("meaning","text","Current = charge passing per second\nNot the speed of one electron\nClosed path + energy source")]
			beats=[_beat("wire","Look at this wire and the marked counting line.",["demo.wire","demo.counting_point"],["demo"]),_beat("rate","Current tells us how much charge crosses that line each second, not how fast one electron moves.",["demo.counting_point","meaning"],["meaning"],0,[_command("play")]),_beat("path","A complete conducting path lets charge circulate, while the source supplies energy.",["demo.wire","demo.source"],[]),_beat("direction","The green arrow is conventional current; the electrons in this metal drift the other way.",["demo.current_direction","demo.electron_direction"],[])]
		"ampere":
			elements=[_element("demo","animation",flow_scene()),_element("formula","equation","I = ΔQ / Δt\n1 A = 1 C/s"),_element("given","text","6 C passes in 2 s\nQ: charge (C)\nt: time (s)\nI: average current (A)"),_element("answer","equation","I = 6 C / 2 s = 3 A",1)]
			beats=[_beat("unit","One ampere means one coulomb of charge passes this line each second.",["demo.counting_point","formula"],["demo","formula"]),_beat("relationship","For average current over an interval, divide the charge that passed by the time it took.",["formula"],[]),_beat("given","Here six coulombs pass in two seconds; Q is charge in coulombs and t is time in seconds.",["given","demo.counting_point"],["given"]),_beat("calculation","Six divided by two gives three amperes of average current.",["answer"],["answer"],1)]
		"voltage":
			elements=[_element("demo","animation",voltage_scene()),_element("formula","equation","V = energy / charge\n1 V = 1 J/C"),_element("reference","text","VAB = +3 V\nVBA = −3 V\nSame points, reversed reference")]
			beats=[_beat("points","Voltage compares two points, labelled A and B on this wire.",["demo.point_a","demo.point_b"],["demo"]),_beat("energy","Current counts charge per second; voltage tells us how much energy transfers for each coulomb between these points.",["formula","demo.energy"],["formula"]),_beat("unit","One volt means one joule for each coulomb, so three joules per coulomb gives three volts.",["formula","demo.energy"],[]),_beat("sign","Swap which point you measure from and the same voltage changes sign.",["reference","demo.reference"],["reference"])]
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
			elif title.to_lower()=="electrical node":beats=[_beat("node","All points joined by ideal wire are one node and share the same voltage relative to a reference.",["circuit"],["circuit"]),_beat("shape","Bending or stretching a drawn wire changes its shape, not which points are connected.",["circuit","rule"],["rule"])]
			elif kind=="series":beats=[_beat("path","Trace this single path through both resistors: there is no junction where the current can split.",["circuit"],["circuit"]),_beat("current","That makes the current through both components the same, although their voltage drops can differ.",["rule","equation"],["rule","equation"])]
			else:beats=[_beat("ends","Trace the two ends of each branch: both resistors connect between the same two labelled nodes.",["circuit"],["circuit"]),_beat("definition","That makes them parallel; sharing just one junction would not be enough.",["rule"],["rule"]),_beat("voltage","They share the same voltage because both branches start and finish at the same two nodes.",["equation","circuit"],["equation"]),_beat("current","Current can divide between the branches and then rejoin; nearby lines are connected only when the circuit marks a connection.",["equation","circuit"],[])]
		_:
			return {}
	var result:={"title":title,"layout":"auto","elements":elements,"beats":beats,"concept_ids":[str(fact.get("id",""))],"prerequisites":fact.get("requires",[]),"source_text":source,"concept_family":kind,"reviewed_template":true}
	if teacher=="mr_bro" and not beats.is_empty():
		# Tone changes the opening, not the scientific relationships or diagram.
		beats[0].narration="Alright, "+str(beats[0].narration).left(1).to_lower()+str(beats[0].narration).substr(1)
	return result

static func generic_visual(fact: Dictionary,diagram: String="") -> Dictionary:
	var kind:=family(str(fact.get("title",fact.get("focus",""))))
	var text:=str(fact.get("text","")).to_lower()
	if kind.is_empty():
		if "parallel" in text or "same two nodes" in text:kind="parallel"
		elif "voltmeter" in text or "voltage measurement" in text:kind="voltmeter"
		elif "ammeter" in text or "current meter" in text:kind="ammeter"
		elif "coulomb" in text and "second" in text:kind="ampere"
		elif "voltage" in text or "resistor" in text or "ω" in text or "watts" in text:kind="resistance"
		elif "perpendicular" in text or "quadrant" in text or "polar" in text or "j²" in text:kind="complex"
		elif "exponent" in text or "significant" in text or "prefix" in text or "decimal" in text:kind="scaling"
	if kind in ["current","ampere"]:return _element("demo","animation",flow_scene())
	if kind=="voltage":return _element("demo","animation",voltage_scene())
	if kind=="resistance":return _element("demo","animation",resistor_scene())
	if kind in ["parallel","series"]:return _element("diagram","diagram",circuit(kind))
	if kind=="scaling":return _element("demo","animation",scaling_scene())
	if kind=="measurement":return _element("demo","animation",measurement_scene())
	if kind in ["capacitor","inductor"]:return _element("demo","animation",storage_scene(kind))
	if kind in ["phase","trigonometry"]:return _element("demo","animation",sine_scene("phase" if kind=="phase" else "sine"))
	if kind in ["complex","quadratic","linear"]:return _element("demo","animation",math_scene(kind))
	if kind in ["voltmeter","ammeter","resolution"]:return _element("diagram","diagram",{"lesson_diagram":"meter_resolution" if kind=="resolution" else kind})
	if not diagram.is_empty():return _element("diagram","diagram",{"symbol":diagram} if diagram in ["resistor","capacitor","inductor"] else {"lesson_diagram":"charge_flow" if diagram=="conductor" else "ac_current" if diagram=="ac_wave" else diagram})
	return {}
