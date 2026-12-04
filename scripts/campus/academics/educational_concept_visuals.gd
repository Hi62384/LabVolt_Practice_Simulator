extends RefCounted
## Reusable diagrams for later electrical and mathematical curricula. These
## display an explicitly labelled example or the source's actual example.
## They share the bounded procedural model; no generated code is executed.
const GraphGeometry=preload("res://scripts/procedural_animation/graph_geometry.gd")
const GeneratedMath=preload("res://scripts/campus/academics/educational_generated_math_examples.gd")
const MathSupport=preload("res://scripts/campus/academics/educational_math_support.gd")
const MathConcepts=preload("res://scripts/campus/academics/educational_math_concept_examples.gd")
const DigitalVisuals=preload("res://scripts/campus/academics/educational_digital_visuals.gd")

static func _scene(title: String,objects: Array,parameters: Dictionary={}) -> Dictionary:
	return {"version":1,"title":title,"duration":8.,"loop":true,"parameters":parameters,"objects":objects}
static func _label(id: String,text: String,x: float,y: float,size: int=32) -> Dictionary:
	return {"id":id,"type":"text","text":text,"x":x,"y":y,"font":size,"width":850.,"color":"e2edf4"}
static func _line(id: String,x: float,y: float,w: float,h: float=0.,color: String="82c8dc",arrow: bool=false) -> Dictionary:
	return {"id":id,"type":"arrow" if arrow else "line","x":x,"y":y,"width":w,"height":h,"stroke":4.,"color":color}
static func _box(id: String,x: float,y: float,w: float,h: float,color: String="82c8dc") -> Dictionary:
	return {"id":id,"type":"rectangle","x":x,"y":y,"width":w,"height":h,"color":color,"fill":color+"22"}
static func _graph(id: String,expression: String,xmin: float,xmax: float,ymin: float,ymax: float,color: String="46dfc1") -> Dictionary:
	return {"id":id,"type":"graph","x":110.,"y":125.,"width":740.,"height":290.,"x_min":xmin,"x_max":xmax,"y_min":ymin,"y_max":ymax,"function":expression,"x_label":"input x","y_label":"output y","color":color}

static func quadratic(source: String) -> Dictionary:
	if source.begins_with("x⁴ − 5x² + 4 = 0 becomes"):
		var curve:=_graph("function","u*u*u*u-5*u*u+4",-2.5,2.5,-3.,13.);curve.height=270.
		var roots:=curve.duplicate(true);roots.id="four_roots";roots.erase("function");roots.points=[[-2,0],[-1,0],[1,0],[2,0]];roots.plot_style="scatter";roots.color="ffc671";roots.layer=1
		return _scene("The original quartic has four real zero crossings",[curve,roots,_label("original","Source: y = x⁴ − 5x² + 4",210,120,32),_label("roots","Zeros: x = −2, −1, +1,  +2",210,440,33),_label("substitution","u = x² helps solve; plot the original x relation",100,488,29)])
	# Derive a polynomial from the supplied expression, then prove the complete
	# expression agrees exactly; three sample points alone are not a proof.
	var equation:=MathSupport.formula(source)
	if equation.is_empty():return {}
	var sides:=equation.split("=")
	if sides.size()!=2:return {}
	var expression:=MathSupport.ascii(str(sides[1]) if str(sides[0]).strip_edges()=="y" else str(sides[0]))
	if "x" not in expression:return {}
	var values: Array=[]
	for x in [0.,1.,-1.]:
		var result:=MathSupport.Math.evaluate(expression,{"x":x})
		if not result.get("ok",false):return {}
		values.append(float(result.value))
	var c: float=values[0];var b: float=(values[1]-values[2])*.5;var a: float=(values[1]+values[2])*.5-c
	if absf(a)<.000000001:return {}
	var polynomial:="(%s)*x^2+(%s)*x+(%s)"%[str(a),str(b),str(c)]
	if not MathSupport.Math.equivalent(expression,polynomial).get("equivalent",false):return {}
	var vertex_x:=-b/(2.*a);var vertex_y:=a*vertex_x*vertex_x+b*vertex_x+c
	var xmin:=minf(-1.,vertex_x-3.);var xmax:=maxf(3.,vertex_x+3.)
	var restricted:="0 ≤ x ≤ 1" in source or "0<=x<=1" in source.replace(" ","")
	if restricted:xmin=-.5;xmax=2.75
	var edge_y:=maxf(a*xmin*xmin+b*xmin+c,a*xmax*xmax+b*xmax+c) if a>0. else minf(a*xmin*xmin+b*xmin+c,a*xmax*xmax+b*xmax+c)
	var ymin:=minf(0.,minf(vertex_y,edge_y))-1.;var ymax:=maxf(0.,maxf(vertex_y,edge_y))+1.
	var rule:="(%s)*u*u+(%s)*u+(%s)"%[str(a),str(b),str(c)]
	var graph:=_graph("function",rule,xmin,xmax,ymin,ymax);graph.height=270.
	var objects: Array=[graph,_label("rule","Source: "+equation,110,440,31)]
	if restricted:
		var interval:=graph.duplicate(true);interval.id="allowed_interval";interval.color="ffc671";interval.layer=1;interval.erase("function");interval.points=[]
		for index in 31:
			var x:=float(index)/30.;interval.points.append([x,a*x*x+b*x+c])
		objects.append(interval)
		var minimum_x:=0. if c<=a+b+c else 1.
		if a>0. and vertex_x>=0. and vertex_x<=1.:minimum_x=vertex_x
		var minimum_y:=a*minimum_x*minimum_x+b*minimum_x+c
		var vertex_allowed:=vertex_x>=0. and vertex_x<=1.
		for point in [{"id":"included_endpoint","x":minimum_x,"y":minimum_y,"fill":"ffc671"},{"id":"excluded_vertex","x":vertex_x,"y":vertex_y,"fill":"ffc671" if vertex_allowed else "00000000"}]:
			var position:=GraphGeometry.point(graph,Vector2(float(point.x),float(point.y)))
			objects.append({"id":point.id,"type":"circle","x":position.x,"y":position.y,"radius":8.,"color":"ffc671","fill":point.fill,"stroke":3.,"layer":2})
		objects.append(_label("domain","Gold: 0 ≤ x ≤ 1; vertex x = %s is %s"%[str(vertex_x),"included" if vertex_allowed else "outside"],110,120,29))
		objects.append(_label("minimum","y(0) = %s; y(1) = %s; minimum: (%s, %s)"%[str(c),str(a+b+c),str(minimum_x),str(minimum_y)],75,488,29))
	else:
		var discriminant:=b*b-4.*a*c
		var roots:="No real zero: discriminant < 0"
		if discriminant>=0.:
			var first:=(-b-sqrt(discriminant))/(2.*a);var second:=(-b+sqrt(discriminant))/(2.*a)
			roots="Real zeros: x = %s and x = %s"%[str(first),str(second)]
		objects.append(_label("zeros",roots,150,488,29))
	return _scene("Use the supplied quadratic and its permitted domain",objects)

static func reactive_signs() -> Dictionary:
	return _scene("Reactive power keeps its sign",[_line("real_axis",145,280,680,0,"82c8dc",true),_line("reactive_axis",400,440,0,-290,"82c8dc",true),_line("inductive",400,280,0,-80,"ffc671",true),_line("capacitive",400,280,0,135,"46dfc1",true),_label("p","P (W)",820,325),_label("q","Q (var)",435,165),_label("l","Inductive: QL > 0",475,205),_label("c","Capacitive: QC < 0",475,395),_label("sum","Qtotal = QL + QC; opposite signs can cancel",110,490,30),_label("reference","Passive load sign convention",120,115,30)])

static func balanced_phases() -> Dictionary:
	var objects: Array=[]
	for index in 3:
		var graph:=_graph("phase_"+str(index),"sin(u-(%s)*tau/3)"%str(index),0.,TAU,-1.2,1.2,["46dfc1","ffc671","b4adff"][index])
		graph.x_label="electrical angle (radians)";graph.y_label="relative phase voltage";objects.append(graph)
	objects.append(_label("spacing","Equal amplitudes, spaced 120° apart",150,120,32))
	objects.append(_label("sum","Balanced set: va + vb + vc = 0 at every instant",90,490,30))
	return _scene("Three phase voltages share one frequency",objects)

static func reactance_trends() -> Dictionary:
	var objects: Array=[_graph("inductive","u",.25,3.,0.,4.,"ffc671"),_graph("capacitive","1/u",.25,3.,0.,4.,"46dfc1"),_label("legend","Gold: XL; green: XC, with fixed L and C",115,120,30),_label("doubling","Twice the frequency: XL doubles; XC halves",110,480,31)]
	for object in objects:
		if object.type=="graph":object.x_label="frequency / reference frequency";object.y_label="reactance / reference reactance"
	return _scene("Frequency changes inductive and capacitive reactance differently",objects)

static func cancelling_currents() -> Dictionary:
	return _scene("Opposite reactive phasors cancel in the source sum",[_line("voltage",430,275,300,0,"82c8dc",true),_line("capacitive",430,275,0,-135,"46dfc1",true),_line("inductive",430,275,0,135,"ffc671",true),_label("v","Shared voltage reference V",525,325,29),_label("c","IC leads V by 90°",470,165,31),_label("l","IL lags V by 90°",470,420,31),_label("given","Ideal L and C branches; equal current magnitudes",90,110,30),_label("sum","IC + IL = 0; both branch currents remain present",95,490,30)])

static func breadboard_nodes() -> Dictionary:
	var objects: Array=[_label("example","Example: each group of five shares one node",110,115,31),_box("gap",440,120,80,270,"ffc671"),_label("trench","Gap",445,440,29),_label("meaning","Nearby holes can be electrically separate",130,490,30)]
	for group in 4:
		var x:=105. if group%2==0 else 610.;var y:=180. if group<2 else 325.
		objects.append(_line("strip_"+str(group),x,y,220))
		objects.append(_label("node_"+str(group),["Node A","Node B","Node C","Node D"][group],x+40,y-35,31))
		for hole in 5:objects.append({"id":"hole_"+str(group)+"_"+str(hole),"type":"circle","x":x+55.*hole,"y":y,"radius":10.,"color":"46dfc1","fill":"071a28"})
	return _scene("Trace conducting strips rather than physical closeness",objects)

## Source-independent comparison using normalized rather than invented
## measured quantities. This is also useful in reference-fixture generation.
static func waveform_comparison() -> Dictionary:
	var sine:=_graph("sine","sin(tau*u)",0.,1.,-1.3,1.3)
	sine.x=70.;sine.width=390.;sine.x_label="cycle fraction";sine.y_label="relative voltage"
	var square:=_graph("square","0",0.,1.,-1.3,1.3,"ffc671")
	square.erase("function");square.points=[[0,1],[.5,1],[.5,-1],[1,-1]]
	square.x=500.;square.width=390.;square.x_label="cycle fraction";square.y_label="relative voltage"
	return _scene("Equal peaks can give different RMS values",[sine,square,_label("sine_label","Sine: peak / √2",90,110,28),_label("square_label","Square: peak",530,110,28),_label("comparison","Equal peak does not mean equal RMS.",150,470,30)])

static func periodic_example(source: String) -> Dictionary:
	var hz:=RegEx.create_from_string("(?i)([0-9]+(?:[.][0-9]+)?)\\s*Hz\\b").search(source)
	if hz==null:return {}
	var frequency:=float(hz.get_string(1))
	if frequency<=0. or frequency>1000000000.:return {}
	var amplitude:=1.
	var axis:="relative value"
	var peak:=RegEx.create_from_string("(?i)([0-9]+(?:[.][0-9]+)?)\\s*V\\s*peak\\b").search(source)
	if peak!=null:
		amplitude=float(peak.get_string(1));axis="voltage (V)"
		if amplitude<=0.:return {}
	var period:=1./frequency
	var curve:=_graph("cycle","%s*sin(tau*u/%s)"%[str(amplitude),str(period)],0.,period,-1.3*amplitude,1.3*amplitude)
	curve.x_label="time (s)";curve.y_label=axis
	curve.bindings={"progress":"clampf(t / 4, 0, 1)"}
	return _scene("Period and frequency describe one cycle",[curve,_label("period","One cycle: T = 1/f = "+str(period)+" s",110,470,30)])

static func waveform(source: String) -> Dictionary:
	var offset:=2.;var amplitude:=3.;var period:=4.;var shift:=1.;var kind:="sin";var axis:="input t (time units)"
	var supplied:="y = 2 + 3 sin(360(t − 1)/4)" in source
	if "y = 3 + sin t" in source:offset=3.;amplitude=1.;period=TAU;shift=0.;axis="input t (radians)";supplied=true
	elif "3 sin(2t + π/2)" in source:offset=0.;amplitude=3.;period=PI;shift=-PI/4.;axis="input t (radians)";supplied=true
	elif "sin t + cos t = √2 sin(t + π/4)" in source:offset=0.;amplitude=sqrt(2.);period=TAU;shift=-PI/4.;axis="input t (radians)";supplied=true
	var actual:=GeneratedMath.waveform_parameters(source)
	if not actual.is_empty():
		offset=float(actual.offset);amplitude=float(actual.amplitude);period=float(actual.period);shift=float(actual.shift);kind=str(actual.kind);axis="input %s (s)"%str(actual.input_symbol);supplied=true
	var xmin:=minf(0.,shift);var xmax:=maxf(2.*period,shift+period)
	var low:=minf(0.,offset-absf(amplitude)-2.);var high:=maxf(0.,offset+absf(amplitude)+2.)
	var objects: Array=[_graph("wave","offset+amplitude*"+kind+"(tau*(u-shift)/period)",xmin,xmax,low,high),_graph("midline","offset",xmin,xmax,low,high,"ffc671"),_label("values",("Source: " if supplied else "Example: ")+"midline {offset}; signed coefficient {amplitude}",55,470,30)]
	for graph in objects:
		if graph.get("type","")=="graph":
			graph.x_label=axis
			if source.begins_with("v(t)="):graph.y_label="voltage (V)"
	return _scene("Amplitude is the magnitude of the signed coefficient",objects,{"offset":[offset,offset-1.,offset+1.],"amplitude":[amplitude,-absf(amplitude)-1.,absf(amplitude)+1.],"period":[period,period*.25,period*4.],"shift":[shift,minf(-2.,shift),maxf(2.,shift)]})

static func complex_power(source: String) -> Dictionary:
	var p:=GeneratedMath.complex_power_parameters(source)
	if p.is_empty():return {}
	var objects: Array=[]
	for index in 2:
		var radius:=float(p.magnitude if index==0 else p.result_magnitude)
		var real_value:=float(p.real if index==0 else p.result_real);var imaginary:=float(p.imaginary if index==0 else p.result_imaginary)
		var graph:=_graph("base_direction" if index==0 else "power_direction","0",-1.2,1.2,-1.2,1.2,"46dfc1" if index==0 else "ffc671")
		graph.erase("function");graph.points=[[0,0],[real_value/radius,imaginary/radius]];graph.x=85.+440.*index;graph.y=135.;graph.width=330.;graph.height=255.;graph.equal_axes=true
		graph.x_label="real / magnitude";graph.y_label="imaginary / magnitude";objects.append(graph)
		objects.append(_label("name_"+str(index),"Direction of z" if index==0 else "Direction of z^%d"%int(p.power),105.+440.*index,120,31))
		objects.append(_label("radius_"+str(index),"Magnitude ≈ %.3f"%radius,80.+440.*index,445,29))
	objects.append(_label("result","Source result: z^%d = %s %s %sj"%[int(p.power),str(p.result_real),"+" if float(p.result_imaginary)>=0. else "−",str(absf(float(p.result_imaginary)))],130,488,30))
	return _scene("Power raises magnitude and multiplies angle",objects)

static func triangle() -> Dictionary:
	return _scene("Choose the angle before naming sides",[{"id":"triangle","type":"path","points":[[210,380],[610,380],[610,80],[210,380]],"color":"46dfc1","stroke":5.},_line("right_a",580,380,0,-30),_line("right_b",580,350,30),_label("angle","θ",295,365,38),_label("opposite","Opposite: 3",640,250),_label("adjacent","Adjacent: 4",330,430),_label("hypotenuse","Hypotenuse: 5",150,150),_label("caption","Example: a 3–4–5 right triangle",220,490)])

static func capacitor_structure() -> Dictionary:
	var objects: Array=[_line("plate_a",300,160,0,230,"ffc671"),_line("plate_b",650,160,0,230,"82c8dc"),_label("positive","+Q",240,125,38),_label("negative","−Q",620,125,38),_label("gap","Insulating gap",350,440),_label("meaning","Separated charge stores energy in an electric field",80,490,30)]
	for index in 4:objects.append(_line("field_"+str(index),330,165+60*index,290,0,"46dfc1",true))
	return _scene("A capacitor has two separated conducting plates",objects)

static func algebra_area(difference: bool) -> Dictionary:
	var objects: Array=[_box("whole",250,135,320,320),_line("split_v",490,135,0,320),_line("split_h",250,375,320),_label("square","x²",345,270,42),_label("right","2x",510,270,38),_label("lower","2x",345,430,38),_label("corner","4",520,430,38),_label("width_x","x",355,120),_label("width_two","2",520,120),_label("height","x",200,270),_label("height_two","2",200,430),_label("identity","Example: (x + 2)² = x² + 4x + 4",140,490)]
	if difference:
		objects=[_box("whole",250,135,320,320),_box("removed",470,355,100,100,"ff8184"),_label("large","Area x²",320,270,40),_label("removed_label","Remove 2²",610,410),_label("identity","Example: x² − 4 = (x − 2)(x + 2)",150,490),_label("condition","Geometric illustration: x > 2",200,120)]
	return _scene("Area accounts for every product term",objects)

static func equality() -> Dictionary:
	return _scene("Keep both sides equal",[_line("beam",220,260,510),{"id":"pivot","type":"polygon","points":[[475,260],[430,360],[520,360]],"color":"ffc671","fill":"ffc67144"},_box("left",160,125,270,125),_box("right",520,125,270,125),_label("lhs","x + 2",225,205,46),_label("rhs","5",635,205,46),_line("left_change",290,280,0,90,"46dfc1",true),_line("right_change",655,280,0,90,"46dfc1",true),_label("operation","Subtract 2 on both sides",220,420),_label("result","Example: x = 3",325,485,38)])

static func simultaneous(source: String,title: String="") -> Dictionary:
	var first:="2-u";var second:="u"
	var caption:="Example: x + y = 2 and y = x meet at (1, 1)"
	var context:=(source+" "+title).to_lower()
	if "x + y = 5" in source and "x − y = 1" in source:first="5-u";second="u-1";caption="Source: x + y = 5 and x − y = 1 meet at (3, 2)"
	elif "contradict" in title.to_lower():second="2.5-u";caption="Example: x + y = 2 and 2x + 2y = 5 never meet"
	elif "2x + 2y = 4" in source or "dependent" in context:second="2-u";caption="Example: doubled equations trace the same line"
	elif "contradict" in context:second="2.5-u";caption="Example: parallel distinct lines have no shared point"
	return _scene("One pair must lie on both graphs",[_graph("first",first,-1.,5.,-2.,6.),_graph("second",second,-1.,5.,-2.,6.,"ffc671"),_label("caption",caption,65,475,29)])

static func exponential(source: String,logarithm: bool) -> Dictionary:
	var function:="log(u)" if logarithm else "exp(-u)"
	var caption:="Example: y = ln(x); only x > 0" if logarithm else "Example: y = exp(−x); a positive value decays"
	var ymax:=3. if logarithm else 1.2
	if "A = 10 and k = −1" in source:function="10*exp(-u)";caption="Source example: y = 10 exp(−t)";ymax=11.
	return _scene("The graph makes the domain visible",[_graph("curve",function,.15 if logarithm else 0.,8. if logarithm else 5.,-2. if logarithm else 0.,ymax),_label("caption",caption,95,480,31)])

static func potentiometer() -> Dictionary:
	return _scene("The wiper divides one resistive track",[_line("left_wire",100,230,100),_box("track",200,190,540,80),_line("right_wire",740,230,110),{"id":"wiper","type":"arrow","x":470.,"y":380.,"width":0.,"height":-105.,"color":"ffc671","bindings":{"x":"200+540*fraction"}},_label("a","A",90,185,40),_label("b","B",820,185,40),_label("w","W: movable wiper",345,430),_label("law","RAW = xRAB; RWB = (1 − x)RAB",135,490),_label("model","Uniform track; unloaded example",160,120)],{"fraction":[.5,0.,1.]})

static func three_phase(delta: bool) -> Dictionary:
	var points: Array=[[250,150],[710,150],[480,390]]
	var objects: Array=[]
	for i in 3:
		var start: Array=points[i]
		var finish: Array=points[(i+1)%3] if delta else [480,245]
		objects.append(_line("phase_"+str(i),start[0],start[1],finish[0]-start[0],finish[1]-start[1],"46dfc1"))
		objects.append(_label("terminal_"+str(i),["A","B","C"][i],start[0]-15,start[1]-25,40))
		objects.append(_label("winding_"+str(i),["Phase a","Phase b","Phase c"][i],(float(start[0])+float(finish[0]))*.5-45,(float(start[1])+float(finish[1]))*.5+35,30))
	if not delta:objects.append({"id":"neutral","type":"circle","x":480.,"y":245.,"radius":9.,"color":"ffc671","fill":"ffc671"});objects.append(_label("n","N",500,245,36))
	objects.append(_label("caption","Delta: phases join end to end" if delta else "Wye: phase ends share neutral N",145,475))
	return _scene("Trace the phase and line terminals",objects)

static func power_triangle() -> Dictionary:
	return _scene("Real and reactive components form apparent power",[{"id":"triangle","type":"path","points":[[180,370],[720,370],[720,130],[180,370]],"color":"46dfc1","stroke":5.},_label("p","P: real power (W)",300,425),_label("q","Q (var)",745,265),_label("s","S: apparent power (VA)",210,125),_label("angle","φ",260,355,40),_label("relationship","Sinusoidal example: PF = P/S = cos φ",135,490)])

static func efficiency() -> Dictionary:
	return _scene("Input is divided into useful output and loss",[_line("input",100,240,270,0,"82c8dc",true),_line("useful",380,240,400,-80,"46dfc1",true),_line("loss",380,240,400,110,"ffc671",true),_label("in","Input: 20 W",100,190),_label("out","Useful: 15 W",570,125),_label("lost","Loss: 5 W",585,415),_label("total","Example: 20 = 15 + 5; efficiency = 15/20 = 75%",75,490,30)])

static func data_scene(quartiles: bool) -> Dictionary:
	if quartiles:return _scene("The middle half spans the interquartile range",[_line("axis",120,280,720),_box("middle",360,200,360,150,"46dfc1"),_line("q1",360,180,0,195),_line("q3",720,180,0,195),_label("q1_label","Q1 = 4",290,420),_label("q3_label","Q3 = 9",650,420),_label("width","IQR = 9 − 4 = 5",380,145),_label("note","Example uses already specified quartiles",155,485,30)])
	var objects: Array=[_line("axis",140,355,680),_label("data","Example observations: 1, 1, 3, 7",160,120),_label("unit","Each dot is one observation",185,160,30),_label("centers","Mean = 3; median = 2; mode = 1",155,485,30)]
	for index in 8:objects.append(_label("tick_"+str(index),str(index),130+85*index,400,30))
	for index in 4:
		var value: float=[1.,1.,3.,7.][index]
		objects.append({"id":"observation_"+str(index),"type":"circle","x":140.+85.*value,"y":265. if index==1 else 315.,"radius":15.,"color":"46dfc1","fill":"46dfc1"})
	return _scene("Position and frequency answer different questions",objects)

static func probability(source: String) -> Dictionary:
	if source.begins_with("Two fair dice have 36 equally likely ordered pairs"):
		var outcomes:=_graph("ordered_pairs","0",.5,6.5,.5,6.5)
		outcomes.erase("function");outcomes.points=[];outcomes.plot_style="scatter"
		outcomes.x_label="first die";outcomes.y_label="second die"
		var sevens:=outcomes.duplicate(true);sevens.id="sum_seven";sevens.color="ffc671";sevens.layer=1
		for first in range(1,7):
			for second in range(1,7):outcomes.points.append([first,second])
			sevens.points.append([first,7-first])
		var two:=outcomes.duplicate(true);two.id="sum_two";two.points=[[1,1]];two.color="b4adff";two.layer=1
		return _scene("Count ordered die pairs, not distinct sums",[outcomes,sevens,two,_label("total","6 × 6 = 36 equally likely ordered pairs",150,115,30),_label("legend","Violet: sum 2, one pair; gold: sum 7, six pairs",65,485,29)])
	var bag:="bag with two red" in source or "without replacement" in source.to_lower()
	var first:="R: 2/3" if bag else "H: 1/2"
	var second:="B: 1/3" if bag else "T: 1/2"
	var leaves: Array=["RR: 1/3","RB: 1/3","BR: 1/3","BB: impossible"] if bag else ["HH: 1/4","HT: 1/4","TH: 1/4","TT: 1/4"]
	var objects: Array=[_line("top",130,260,250,-110),_line("bottom",130,260,250,110),_label("first",first,200,150),_label("second",second,200,415),_label("caption","Example: two draws without replacement" if bag else "Example: two independent fair tosses",130,490,30)]
	for i in 4:
		var y:=100.+100.*i
		objects.append(_line("path_"+str(i),380,150. if i<2 else 370.,240,y-(150. if i<2 else 370.)))
		objects.append(_label("leaf_"+str(i),leaves[i],650,y+10,30))
		objects.append(_label("conditional_"+str(i),["1/2","1/2","1","0"][i] if bag else "1/2",480,y+20,30))
	return _scene("Multiply along paths; add disjoint outcomes",objects)

static func switch_timing() -> Dictionary:
	var high:=_graph("high_gate","0",0.,6.,-.2,1.2)
	high.erase("function");high.points=[[0,1],[2,1],[2,0],[6,0]];high.x_label="time";high.y_label="gate command"
	var low:=high.duplicate(true);low.id="low_gate";low.color="ffc671";low.points=[[0,0],[3,0],[3,1],[5,1],[5,0],[6,0]]
	return _scene("Dead time prevents simultaneous gate commands",[high,low,_label("legend","Green: high switch; amber: low switch",125,120,30),_label("gap","Both off from time 2 to 3; no overlap",145,480,30)])

static func junction() -> Dictionary:
	var objects: Array=[_line("wire_in",90,235,70),_line("wire_between",280,235,300),_line("wire_out",700,235,150),_line("third_branch",480,235,0,145,"ffc671",true),{"id":"junction","type":"circle","x":480.,"y":235.,"radius":10.,"color":"e2edf4","fill":"e2edf4"},_line("current_in",120,150,180,0,"82c8dc",true),_line("current_out",630,150,180,0,"46dfc1",true),_label("in","Iin",150,125),_label("out","Iout",690,125),_label("r1_label","R1",195,190),_label("r2_label","R2",615,190),_label("third","Ibranch",515,360),_label("law","Iin = Iout + Ibranch",280,455),_label("reason","The shared node has a third path",180,490,30)]
	for x in [160,580]:objects.append({"id":"resistor_"+str(x),"type":"path","points":[[x,235],[x+15,215],[x+40,255],[x+65,215],[x+90,255],[x+110,215],[x+120,235]],"color":"82c8dc","stroke":4.})
	return _scene("An extra branch changes the joining node",objects)

static func norton() -> Dictionary:
	var objects: Array=[_line("upper",210,140,520),_line("lower",210,380,520),_line("source_top",210,140,0,80),_line("source_bottom",210,300,0,80),{"id":"source","type":"circle","x":210.,"y":260.,"radius":40.,"color":"46dfc1"},_line("source_direction",210,285,0,-50,"46dfc1",true),_label("source_label","In",110,270),_label("rn","Rn",505,265),_label("load","Load",755,265),_line("load_current",830,180,0,140,"ffc671",true),_label("load_current_label","Iload",780,125),_label("vplus","+",865,180,38),_label("vminus","−",865,380,38),_label("vload","Vload",810,440),_label("law","In = Iload + Vload/Rn",215,490)]
	for x in [480,730]:
		objects.append({"id":"resistor_"+str(x),"type":"path","points":[[x,140],[x,180],[x-15,200],[x+15,225],[x-15,250],[x+15,275],[x-15,300],[x,320],[x,380]],"color":"82c8dc","stroke":4.})
	return _scene("The source current splits between two parallel paths",objects)

static func digital(source: String,title: String) -> Dictionary:
	var exact:=DigitalVisuals.build(source,title)
	if not exact.is_empty():return exact
	var text:=(source+" "+title).to_lower()
	if "timing" in text or "transition" in text or "period" in text or "frequency" in text or "duty" in text or "logic level" in text or "voltage" in text:
		var graph:=_graph("signal","0",0.,10.,-.2,1.2);graph.erase("function")
		graph.x_label="time (ms)";graph.y_label="logic level"
		var high:=1. if "high for 1 ms" in source else 2.5
		graph.points=[[0,1],[high,1],[high,0],[5,0],[5,1],[5+high,1],[5+high,0],[10,0]]
		var caption:="Example 200 Hz: period 5 ms; duty shown 50%"
		if "high for 1 ms" in source:caption="200 Hz: period 5 ms; high 1 ms; duty 20%"
		if "low-to-high" in text or ("voltage" in text and "period" not in text and "frequency" not in text):
			graph.points=[[0,0],[4,0],[5,5],[10,5]];graph.y_min=-.5;graph.y_max=5.5;graph.y_label="example voltage (V)"
			caption="Example LOW → HIGH; thresholds depend on device"
		# Keep the full waveform visible and move a time cursor across the actual
		# graph plot. GraphGeometry shares the renderer's axis insets, so the
		# cursor stays aligned with physical time regardless of signal units.
		var left:=GraphGeometry.point(graph,Vector2(float(graph.x_min),float(graph.y_max)))
		var right:=GraphGeometry.point(graph,Vector2(float(graph.x_max),float(graph.y_min)))
		var cursor:=_line("time_cursor",left.x,left.y,0.,right.y-left.y,"ff8184")
		cursor.dash=true;cursor.layer=1
		cursor.tracks={"x":[[0.,left.x],[6.,right.x],[8.,right.x]]}
		cursor.easing="linear"
		return _scene("Read time and signal level separately",[graph,cursor,_label("caption",caption,90,480,30)])
	if "binary" in text or "weights" in text or "powers of two" in text or "1011" in text:
		var objects: Array=[_label("caption","Example 1011: only the one bits contribute",120,470,30)]
		for index in 4:
			var x:=130.+185.*index
			objects.append(_box("bit_"+str(index),x,135,130,120,"ffc671" if index==1 else "46dfc1"))
			objects.append(_label("digit_"+str(index),"0" if index==1 else "1",x+45,215,52))
			objects.append(_label("weight_"+str(index),["8","4","2","1"][index],x+48,330,36))
		objects.append(_label("labels","Position weights",300,395,30))
		return _scene("Each binary position has its own weight",objects)
	return {}

static func build(fact: Dictionary) -> Dictionary:
	var source:=str(fact.get("text",""))
	var text:=(str(fact.get("title",""))+" "+source).to_lower()
	var id:=str(fact.get("id",""))
	var electrical:="ELM253" in id or "ETY155" in id
	if "DGS266" in str(fact.get("id","")):return digital(source,str(fact.get("title","")))
	var spatial_math:=MathConcepts.build(fact)
	if not spatial_math.is_empty():return spatial_math
	if source.begins_with("Two components that share one node with a third branch"):return junction()
	if "norton" in text or "in = iload" in text:return norton()
	if "power triangle" in text or "power factor" in text or "pf to cos" in text:return power_triangle()
	if "right triangle" in text or "hypotenuse" in text or "side names" in text or "sine-law" in text:return triangle()
	if "quartile" in text or "interquartile" in text:return data_scene(true)
	if "frequency table" in text or "observations" in text or "median" in text or "mode" in text and "data" in text:return data_scene(false)
	if "probabilit" in text or "sample space" in text or "coin toss" in text or "equally likely" in text or "conditional" in text and "counts" in text:return probability(source)
	if "two conductors separated" in text or "capacitor" in text and "physical structure" in text:return capacitor_structure()
	if "potentiometer" in text or "wiper" in text or "track sections" in text:return potentiometer()
	if "dead time" in text or "shoot-through" in text or "non-overlap" in text:return switch_timing()
	if "wye" in text or "delta connection" in text:return three_phase("delta connection" in text and "wye" not in text)
	if "efficiency" in text or "useful output" in text:return efficiency()
	if "logarithm" in text or "natural logarithm" in text or "ln(" in text:return exponential(source,true)
	if "exponential" in text or "exp(kt)" in text or "k = −1 per second" in text:return exponential(source,false)
	if not electrical and ("waveform" in text or "sin t" in text or "amplitude" in text or "midline" in text or "quarter-cycle" in text or "period" in text and "cycle" in text):return waveform(source)
	if not electrical and ("simultaneous" in text or "system" in text and "equation" in text or "dependent equations" in text or "contradictory equations" in text):return simultaneous(source,str(fact.get("title","")))
	if not electrical and ("cross terms" in text or "polynomial" in text or "distribution" in text or "complete expansion" in text or "factoring" in text or "factorization" in text):return algebra_area("difference" in text or "conjugate" in text)
	if "equation" in text and ("reversible" in text or "both sides" in text or "isolate" in text):return equality()
	return {}

static func source_application(source: String) -> Dictionary:
	var frequencies:=GeneratedMath.frequency_parameters(source)
	if not frequencies.is_empty():
		var rows: Array=frequencies.rows
		var largest:=1
		for row: Array in rows:largest=maxi(largest,int(row[1]))
		var width:=700./float(rows.size())
		var objects: Array=[_line("baseline",120,400,720),_label("meaning","Bar height counts occurrences of each reading",115,110,29),_label("count","Total observations: %d"%int(frequencies.count),220,485,30)]
		for index in rows.size():
			var x:=130.+float(index)*width;var height:=220.*float(rows[index][1])/float(largest)
			objects.append(_box("frequency_"+str(index),x,400.-height,width-28.,height,"46dfc1"))
			objects.append(_label("reading_"+str(index),str(rows[index][0]),x,440,28))
			objects.append(_label("count_"+str(index),str(rows[index][1]),x+(width-28.)*.5-10.,385.-height,30))
		return _scene("Count the actual supplied observations",objects)
	var radical:=GeneratedMath.radical_parameters(source)
	if not radical.is_empty():
		var extent:=maxf(3.,float(radical.valid)*1.5)
		var left:=_graph("square_root","sqrt(u+(%d))"%int(radical.offset),0.,extent,0.,extent)
		left.x_label="candidate x";left.y_label="value";left.equal_axes=true
		var right:=left.duplicate(true);right.id="right_hand_side";right.function="u";right.color="ffc671"
		return _scene("Check the original equation before keeping a root",[left,right,_label("domain","Original equation requires x ≥ 0",155,110,31),_label("solution","√(x + %d) and x meet at x = %d"%[int(radical.offset),int(radical.valid)],100,475,31)])
	var conversion:=GeneratedMath.complex_conversion_parameters(source)
	if not conversion.is_empty():
		var a:=float(conversion.real);var b:=float(conversion.imaginary);var radius:=float(conversion.radius)
		var extent:=maxf(1.,radius*1.3)
		var vector:=_graph("source_vector","0",-extent,extent,-extent,extent)
		vector.erase("function");vector.points=[[0,0],[a,b]];vector.equal_axes=true
		vector.x_label="real";vector.y_label="imaginary"
		var projection:=vector.duplicate(true);projection.id="components";projection.points=[[0,0],[a,0],[a,b]];projection.color="ffc671";projection.layer=1
		return _scene("The same complex number in two forms",[vector,projection,_label("polar","r ≈ %.5f; θ ≈ %.5f°"%[radius,float(conversion.degrees)],100,110,29),_label("rectangular","a ≈ %.5f; b ≈ %.5f"%[a,b],100,455,29)])
	var notation:=GeneratedMath.scientific_parameters(source)
	if not notation.is_empty():
		return _scene("Move the decimal and compensate the exponent",[_label("original","Given: %s"%str(notation.original),80,150,35),_label("coefficient","Coefficient: %d → %s"%[int(notation.coefficient),str(notation.mantissa)],80,225,35),_line("compensation",100,265,650,0,"ffc671",true),_label("exponent","Exponent: %d + %d = %d"%[int(notation.exponent),int(notation.shift),int(notation.normalized_exponent)],80,335,33),_label("result","%s × 10^(%d)"%[str(notation.mantissa),int(notation.normalized_exponent)],80,440,38)])
	return {}
