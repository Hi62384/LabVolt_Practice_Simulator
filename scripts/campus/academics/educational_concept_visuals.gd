extends RefCounted
## Reusable diagrams for later electrical and mathematical curricula. These
## display an explicitly labelled example or the source's actual example.
## They share the bounded procedural model; no generated code is executed.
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

static func waveform(source: String) -> Dictionary:
	var offset:=2.;var amplitude:=3.;var period:=4.;var shift:=1.
	if "y = 3 + sin t" in source:offset=3.;amplitude=1.;period=TAU;shift=0.
	elif "3 sin(2t + π/2)" in source:offset=0.;amplitude=3.;period=PI;shift=-PI/4.
	var objects: Array=[_graph("wave","offset+amplitude*sin(tau*(u-shift)/period)",0.,2.*period,minf(0.,offset-amplitude-1.),maxf(0.,offset+amplitude+1.)),_graph("midline","offset",0.,2.*period,minf(0.,offset-amplitude-1.),maxf(0.,offset+amplitude+1.),"ffc671"),_label("values","Example: midline {offset}; amplitude {amplitude}",100,470)]
	for graph in objects:
		if graph.get("type","")=="graph":graph.x_label="input t (radians)" if "y = 3 + sin t" in source else "input t (time units)"
	return _scene("Amplitude and midline are separate",objects,{"offset":[offset,-4.,4.],"amplitude":[amplitude,0.,4.],"period":[period,.5,8.],"shift":[shift,-2.,2.]})

static func triangle() -> Dictionary:
	return _scene("Choose the angle before naming sides",[{"id":"triangle","type":"path","points":[[210,380],[610,380],[610,80],[210,380]],"color":"46dfc1","stroke":5.},_line("right_a",580,380,0,-30),_line("right_b",580,350,30),_label("angle","θ",295,365,38),_label("opposite","Opposite: 3",640,250),_label("adjacent","Adjacent: 4",330,430),_label("hypotenuse","Hypotenuse: 5",150,150),_label("caption","Example: a 3–4–5 right triangle",220,490)])

static func capacitor_structure() -> Dictionary:
	var objects: Array=[_line("plate_a",300,130,0,260,"ffc671"),_line("plate_b",650,130,0,260,"82c8dc"),_label("positive","+Q",240,95,38),_label("negative","−Q",620,95,38),_label("gap","Insulating gap",350,440),_label("meaning","Separated charge stores energy in an electric field",80,495,30)]
	for index in 4:objects.append(_line("field_"+str(index),330,165+60*index,290,0,"46dfc1",true))
	return _scene("A capacitor has two separated conducting plates",objects)

static func algebra_area(difference: bool) -> Dictionary:
	var objects: Array=[_box("whole",180,120,440,300),_line("split_v",500,120,0,300),_line("split_h",180,340,440),_label("square","x²",305,250,42),_label("right","2x",530,250,38),_label("lower","2x",305,390,38),_label("corner","4",545,390,38),_label("width","x              2",300,95),_label("height","x",115,250),_label("height_two","2",115,390),_label("identity","Example: (x + 2)² = x² + 4x + 4",140,485)]
	if difference:
		objects=[_box("whole",200,110,400,320),_box("removed",480,330,120,100,"ff8184"),_label("large","Area x²",300,245,40),_label("removed_label","Remove 2²",635,390),_label("identity","Example: x² − 4 = (x − 2)(x + 2)",150,490),_label("condition","Geometric illustration: x > 2",200,75)]
	return _scene("Area accounts for every product term",objects)

static func equality() -> Dictionary:
	return _scene("Keep both sides equal",[_line("beam",220,260,510),{"id":"pivot","type":"polygon","points":[[475,260],[430,360],[520,360]],"color":"ffc671","fill":"ffc67144"},_box("left",160,125,270,125),_box("right",520,125,270,125),_label("lhs","x + 2",225,205,46),_label("rhs","5",635,205,46),_line("left_change",290,280,0,90,"46dfc1",true),_line("right_change",655,280,0,90,"46dfc1",true),_label("operation","Subtract 2 on both sides",220,420),_label("result","Example: x = 3",325,485,38)])

static func simultaneous(source: String) -> Dictionary:
	var second:="u"
	var caption:="Example: x + y = 2 and y = x meet at (1, 1)"
	if "2x + 2y = 4" in source or "dependent" in source.to_lower():second="2-u";caption="Example: doubled equations trace the same line"
	elif "contradict" in source.to_lower():second="2.5-u";caption="Example: parallel distinct lines have no shared point"
	return _scene("One pair must lie on both graphs",[_graph("first","2-u",-1.,4.,-2.,4.),_graph("second",second,-1.,4.,-2.,4.,"ffc671"),_label("caption",caption,95,475,30)])

static func exponential(source: String,logarithm: bool) -> Dictionary:
	var function:="log(u)" if logarithm else "exp(-u)"
	var caption:="Example: y = ln(x); only x > 0" if logarithm else "Example: y = exp(−x); a positive value decays"
	var ymax:=3. if logarithm else 1.2
	if "A = 10 and k = −1" in source:function="10*exp(-u)";caption="Source example: y = 10 exp(−t)";ymax=11.
	return _scene("The graph makes the domain visible",[_graph("curve",function,.15 if logarithm else 0.,8. if logarithm else 5.,-2. if logarithm else 0.,ymax),_label("caption",caption,95,480,31)])

static func potentiometer() -> Dictionary:
	return _scene("The wiper divides one resistive track",[_line("left_wire",100,230,100),_box("track",200,190,540,80),_line("right_wire",740,230,110),{"id":"wiper","type":"arrow","x":470.,"y":380.,"width":0.,"height":-105.,"color":"ffc671","bindings":{"x":"200+540*fraction"}},_label("a","A",90,185,40),_label("b","B",820,185,40),_label("w","W: movable wiper",345,430),_label("law","RAW = xRAB; RWB = (1 − x)RAB",135,490),_label("model","Uniform track; unloaded example",160,100)],{"fraction":[.5,0.,1.]})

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
	return _scene("Real and reactive components form apparent power",[{"id":"triangle","type":"path","points":[[180,370],[720,370],[720,130],[180,370]],"color":"46dfc1","stroke":5.},_label("p","P: real power (W)",300,425),_label("q","Q (var)",745,265),_label("s","S: apparent power (VA)",295,190),_label("angle","φ",260,355,40),_label("relationship","Sinusoidal example: PF = P/S = cos φ",135,495)])

static func efficiency() -> Dictionary:
	return _scene("Input is divided into useful output and loss",[_line("input",100,240,270,0,"82c8dc",true),_line("useful",380,240,400,-80,"46dfc1",true),_line("loss",380,240,400,110,"ffc671",true),_label("in","Input: 20 W",100,190),_label("out","Useful: 15 W",570,125),_label("lost","Loss: 5 W",585,415),_label("total","Example: 20 = 15 + 5; efficiency = 15/20 = 75%",75,490,30)])

static func data_scene(quartiles: bool) -> Dictionary:
	if quartiles:return _scene("The middle half spans the interquartile range",[_line("axis",120,280,720),_box("middle",360,200,360,150,"46dfc1"),_line("q1",360,180,0,195),_line("q3",720,180,0,195),_label("q1_label","Q1 = 4",290,420),_label("q3_label","Q3 = 9",650,420),_label("width","IQR = 9 − 4 = 5",380,145),_label("note","Example uses already specified quartiles",155,485,30)])
	var objects: Array=[_line("axis",140,355,680),_label("data","Example observations: 1, 1, 3, 7",160,95),_label("unit","Each dot is one observation",185,160,30),_label("centers","Mean = 3; median = 2; mode = 1",155,485,30)]
	for index in 8:objects.append(_label("tick_"+str(index),str(index),130+85*index,400,30))
	for index in 4:
		var value: float=[1.,1.,3.,7.][index]
		objects.append({"id":"observation_"+str(index),"type":"circle","x":140.+85.*value,"y":265. if index==1 else 315.,"radius":15.,"color":"46dfc1","fill":"46dfc1"})
	return _scene("Position and frequency answer different questions",objects)

static func probability(source: String) -> Dictionary:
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
	return _scene("Dead time prevents simultaneous gate commands",[high,low,_label("legend","Green: high switch; amber: low switch",125,95,30),_label("gap","Both off from time 2 to 3; no overlap",145,480,30)])

static func build(fact: Dictionary) -> Dictionary:
	var source:=str(fact.get("text",""))
	var text:=(str(fact.get("title",""))+" "+source).to_lower()
	if "right triangle" in text or "hypotenuse" in text or "side names" in text or "sine-law" in text:return triangle()
	if "quartile" in text or "interquartile" in text:return data_scene(true)
	if "frequency table" in text or "observations" in text or "median" in text or "mode" in text and "data" in text:return data_scene(false)
	if "probabilit" in text or "sample space" in text or "coin toss" in text or "equally likely" in text or "conditional" in text and "counts" in text:return probability(source)
	if "two conductors separated" in text or "capacitor" in text and "physical structure" in text:return capacitor_structure()
	if "potentiometer" in text or "wiper" in text or "track sections" in text:return potentiometer()
	if "dead time" in text or "shoot-through" in text or "non-overlap" in text:return switch_timing()
	if "wye" in text or "delta connection" in text:return three_phase("delta connection" in text and "wye" not in text)
	if "power triangle" in text or "power factor" in text or "pf to cos" in text:return power_triangle()
	if "efficiency" in text or "useful output" in text:return efficiency()
	if "logarithm" in text or "natural logarithm" in text or "ln(" in text:return exponential(source,true)
	if "exponential" in text or "exp(kt)" in text or "k = −1 per second" in text:return exponential(source,false)
	if "waveform" in text or "sin t" in text or "amplitude" in text or "midline" in text or "quarter-cycle" in text or "period" in text and "cycle" in text:return waveform(source)
	if "simultaneous" in text or "system" in text and "equation" in text or "dependent equations" in text or "contradictory equations" in text:return simultaneous(source)
	if "cross terms" in text or "polynomial" in text or "distribution" in text or "complete expansion" in text or "factoring" in text or "factorization" in text:return algebra_area("difference" in text or "conjugate" in text)
	if "equation" in text and ("reversible" in text or "both sides" in text or "isolate" in text):return equality()
	return {}
