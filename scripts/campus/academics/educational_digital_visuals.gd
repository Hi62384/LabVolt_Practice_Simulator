extends RefCounted
## Exact small digital models. Every input row is explicit; voltage polarity,
## storage assumptions and illustrative values remain visible in the scene.
static func _scene(title: String,objects: Array) -> Dictionary:
	return {"version":1,"title":title,"duration":8.,"loop":true,"parameters":{},"objects":objects}
static func _text(id: String,value: String,x: float,y: float,size: int=30) -> Dictionary:
	return {"id":id,"type":"text","text":value,"x":x,"y":y,"font":size,"width":850.,"color":"e2edf4"}
static func _line(id: String,x: float,y: float,w: float,h: float=0.,arrow: bool=false) -> Dictionary:
	return {"id":id,"type":"arrow" if arrow else "line","x":x,"y":y,"width":w,"height":h,"stroke":3.,"color":"82c8dc"}
static func _box(id: String,x: float,y: float,w: float,h: float) -> Dictionary:
	return {"id":id,"type":"rectangle","x":x,"y":y,"width":w,"height":h,"color":"46dfc1","fill":"46dfc122"}

## Two signals share a time axis but change at different instants. The
## moving cursor reads completed waveforms; it does not obscure or redraw them.
static func timing_diagram() -> Dictionary:
	var objects: Array=[
		_text("example","Illustrative logic signals",230,115,30),
		_text("a_name","A",55,203,35),_text("a_high","1",155,179,27),_text("a_low","0",155,229,27),
		_text("b_name","B",55,333,35),_text("b_high","1",155,309,27),_text("b_low","0",155,359,27),
		{"id":"signal_a","type":"path","points":[[230,220],[380,220],[380,170],[680,170],[680,220],[830,220]],"color":"46dfc1","stroke":5.},
		{"id":"signal_b","type":"path","points":[[230,350],[530,350],[530,300],[680,300],[680,350],[830,350]],"color":"ffc671","stroke":5.},
		_line("time_axis",230,395,630,0,true),
		_text("time_label","Time (ms)",30,425,28),
		_text("meaning","A rises at 1 ms; B rises at 2 ms.",230,490,30)]
	for tick in 5:
		var x:=230.+150.*tick
		objects.append(_line("tick_"+str(tick),x,390,0,10))
		objects.append(_text("time_"+str(tick),str(tick),x-8.,425,27))
	var cursor:=_line("time_cursor",230,140,0,240)
	cursor.color="ff8184";cursor.dash=true;cursor.layer=1
	cursor.tracks={"x":[[0.,230.],[6.,830.],[8.,830.]]}
	cursor.easing="linear"
	objects.append(cursor)
	return _scene("Compare transitions at the same time",objects)

static func truth_table(mode: String="basic") -> Dictionary:
	var headers: Array=["A","B","AND","OR","XOR"]
	var caption:="Four rows cover every two-input combination"
	if mode=="complement":headers=["A","B","NAND","NOR","NOT A"]
	elif mode=="identity":headers=["A","B","NOT B","B∨¬B","A∧(B∨¬B)"];caption="The bracket is always 1; the final column equals A"
	elif mode=="morgan_and":headers=["A","B","¬(A∧B)","¬A∨¬B"];caption="Complement AND: both result columns agree on all rows"
	elif mode=="morgan_or":headers=["A","B","¬(A∨B)","¬A∧¬B"];caption="Complement OR: both result columns agree on all rows"
	var objects: Array=[_text("caption",caption,60,490,29)]
	var xs: Array=[100.,235.,390.,565.,745.] if headers.size()==5 else [130.,300.,485.,715.]
	for column in headers.size():objects.append(_text("header_"+str(column),str(headers[column]),xs[column]-25.,115,28))
	for row in 4:
		var a:=int(row/2);var b:=row%2
		var values: Array=[a,b,a*b,maxi(a,b),int(a!=b)]
		if mode=="complement":values=[a,b,1-a*b,1-maxi(a,b),1-a]
		elif mode=="identity":values=[a,b,1-b,maxi(b,1-b),a*maxi(b,1-b)]
		elif mode=="morgan_and":values=[a,b,1-a*b,maxi(1-a,1-b)]
		elif mode=="morgan_or":values=[a,b,1-maxi(a,b),(1-a)*(1-b)]
		objects.append(_line("row_"+str(row),75,145.+76.*row,790))
		for column in values.size():objects.append(_text("cell_"+str(row)+"_"+str(column),str(values[column]),xs[column],195.+76.*row,38))
	return _scene("Check the complete input-output rule",objects)

static func gate_order() -> Dictionary:
	return _scene("Calculate each gate after its inputs",[_text("expression","Example: N = A AND B; Y = N OR C",120,120,34),_text("a","A",90,200,38),_text("b","B",90,300,38),_text("c","C",390,390,38),_line("a_to_and",130,185,160,35,true),_line("b_to_and",130,285,160,-35,true),_box("and_gate",290,190,160,100),_text("and_name","AND",325,255,38),_line("node_wire",450,240,170,0,true),_text("node","N",510,210,36),_line("c_to_or",430,380,190,-100,true),_box("or_gate",620,205,145,100),_text("or_name","OR",660,270,38),_line("output_wire",765,255,105,0,true),_text("output","Y",885,270,38),_text("check","If Y differs, compare N before the final OR result",100,490,30)])

static func segments() -> Dictionary:
	var rectangles: Array=[[345,150,210,18],[555,170,18,110],[555,300,18,110],[345,415,210,18],[325,300,18,110],[325,170,18,110],[345,282,210,18]]
	var labels: Array=[[440,140],[605,235],[605,365],[440,475],[275,365],[275,235],[440,270]]
	var objects: Array=[_text("example","Digit 8: all seven segments selected",180,118,32)]
	for index in 7:
		var rectangle: Array=rectangles[index];var position: Array=labels[index]
		objects.append(_box("segment_"+str(index),rectangle[0],rectangle[1],rectangle[2],rectangle[3]))
		objects.append(_text("name_"+str(index),"abcdefg"[index],position[0],position[1],34))
	return _scene("A through g name seven separate LED segments",objects)

static func common_anode() -> Dictionary:
	return _scene("A low output completes the selected segment path",[_text("supply","+Vs",85,220,38),_line("supply_wire",155,210,145),_box("led",300,175,155,70),_text("segment","LED a",325,220,31),_text("anode","Anode +",270,140,29),_line("led_to_r",455,210,80),{"id":"resistor","type":"path","points":[[535,210],[550,190],[575,230],[600,190],[625,230],[650,190],[665,210]],"stroke":4.,"color":"ffc671"},_text("r","R a",570,150,31),_line("r_to_output",665,210,100),_box("driver",765,170,130,90),_text("low","LOW",785,225,33),_line("current",250,315,470,0,true),_text("flow","Conventional current through the LED and resistor",105,375,29),_text("meaning","Common anode: selected cathode driven low",145,440,30),_text("limit","Each segment requires its own current limiting",145,490,29)])

static func storage(latch: bool) -> Dictionary:
	var clock: Array=[[0,0],[1,0],[1,1],[3,1],[3,0],[4,0]] if latch else [[0,0],[1,0],[1,1],[1.5,1],[1.5,0],[3,0],[3,1],[3.5,1],[3.5,0],[4,0]]
	var data: Array=[[0,1],[2,1],[2,0],[4,0]]
	var q: Array=[[0,0],[1,0],[1,1],[2,1],[2,0],[4,0]] if latch else [[0,0],[1,0],[1,1],[3,1],[3,0],[4,0]]
	var objects: Array=[_text("assumptions","Ideal latch: active-high enable; Q starts at zero" if latch else "Enabled D flip-flop: asynchronous controls inactive",70,110,29)]
	for index in 3:
		var points: Array=[]
		for point in [clock,data,q][index]:points.append([250.+150.*float(point[0]),210.+90.*index-45.*float(point[1])])
		objects.append({"id":["clock","data","stored"][index],"type":"path","points":points,"color":["82c8dc","ffc671","46dfc1"][index],"stroke":4.})
		objects.append(_text("signal_"+str(index),["Enable" if latch else "Clock","Data D","Stored Q"][index],65,200.+90.*index,31))
		objects.append(_text("high_"+str(index),"1",210,175.+90.*index,26))
		objects.append(_text("low_"+str(index),"0",210,220.+90.*index,26))
	for edge in ([1.] if latch else [1.,3.]):
		var reference:=_line("edge_"+str(int(edge)),250.+150.*edge,145,0,255);reference.dash=true;objects.append(reference)
	objects.append(_line("time_axis",250,410,600))
	for tick in 5:objects.append(_text("time_"+str(tick),str(tick),242.+150.*tick,438,25))
	objects.append(_text("time_label","Time",90,438,27))
	objects.append(_text("rule","Q follows D while enable is high" if latch else "Q changes at rising edges; D changes between them",95,490,29))
	return _scene("A latch is level-sensitive" if latch else "A D flip-flop captures at specified edges",objects)

static func plc_scan() -> Dictionary:
	var objects: Array=[_text("caption","One input change passes through the scan stages",105,120,31)]
	for index in 3:
		objects.append(_box("stage_"+str(index),65.+305.*index,195,220,115))
		objects.append(_text("stage_name_"+str(index),["Read inputs","Run logic","Update outputs"][index],85.+305.*index,260,28))
		if index<2:objects.append(_line("next_"+str(index),285.+305.*index,250,82,0,true))
	objects.append({"id":"repeat","type":"path","points":[[785,315],[785,390],[175,390],[175,315]],"color":"ffc671","stroke":3.})
	objects.append(_line("repeat_arrow",175,355,0,-35,true))
	objects.append(_text("cycle","Repeat; an input does not instantly rewrite every output",70,480,29))
	return _scene("A controller repeats a defined scan sequence",objects)

static func karnaugh() -> Dictionary:
	var objects: Array=[_text("example","Example F = A: group the row where A = 1",130,115,31),_box("grid",300,175,360,250),_line("vertical",480,175,0,250),_line("horizontal",300,300,360),_box("group",310,310,340,105),_text("b_zero","B = 0",325,160),_text("b_one","B = 1",505,160),_text("a_zero","A = 0",180,255),_text("a_one","A = 1",180,380),_text("zero_zero","0",375,260,40),_text("zero_one","0",555,260,40),_text("one_zero","1",375,385,40),_text("one_one","1",555,385,40),_text("reason","Only B changes across this pair; A remains 1",130,480,31)]
	return _scene("Adjacent cells differ in one input bit",objects)

static func build(source: String,title: String) -> Dictionary:
	var text:=(source+" "+title).to_lower()
	if title.to_lower()=="timing diagram":return timing_diagram()
	if "common-anode" in text or "current limiting" in text or "active-low" in text:return common_anode()
	if "segment" in text or "decoder" in text or "driver mapping" in text:return segments()
	if "karnaugh" in text:return karnaugh()
	if "scan" in text or "inputs logic outputs" in text:return plc_scan()
	if "latch" in text or "flip-flop" in text or "stored" in text or "preset" in text or "sequential" in text:return storage("latch" in text and "flip-flop" not in text)
	if "dependency" in text or "intermediate" in text or "and node" in text or "later gate" in text or "no stored state" in text:return gate_order()
	if "not(a and b)" in text or "complementing an and" in text:return truth_table("morgan_and")
	if "not(a or b)" in text or "complementing an or" in text:return truth_table("morgan_or")
	if "b or not b" in text or "identity and complement" in text:return truth_table("identity")
	if "nand" in text or "nor complements" in text:return truth_table("complement")
	if "gate" in text or "truth table" in text or "truth-table" in text or "input combination" in text or "boolean" in text or "xor" in text or "interlock" in text or "all input rows" in text or "all four" in text:return truth_table()
	return {}
