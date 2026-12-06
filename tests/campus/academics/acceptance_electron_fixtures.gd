extends RefCounted
## TEST DATA ONLY: independently authored acceptance sequences, never templates
## selected by production generation. Speeds and electron sizes are illustrative.
const Base = preload("res://tests/campus/academics/generated_presentation_fixtures.gd")
const Motion = preload("res://scripts/procedural_animation/motion_math.gd")
const GREEN := "46dfc1"
const AMBER := "ffc671"
const BLUE := "82c8dc"
const PURPLE := "b4adff"

static func all() -> Array:
	return [microscopic_drift(), external_path(), ac_drift(), loaded_transformer()]

static func _text(id: String, value: String, x: float, y: float, color: String = "e2edf4", font: int = 26, width: float = 850.) -> Dictionary:
	var item: Dictionary = Base._label(id,value,x,y,color,font)
	item.width=width
	return item

static func _circle(id: String, x: float, y: float, radius: float, color: String, fill: String = "102a39") -> Dictionary:
	return {"id":id,"type":"circle","x":x,"y":y,"radius":radius,"color":color,"fill":fill,"stroke":3}

static func _parameter(id: String, value: float) -> Dictionary:
	return {"target":"illustration","command":{"op":"parameter","id":id,"value":value}}

static func _resistor_points(x: float, y: float, width: float, height: float) -> Array:
	# Match the public resistor symbol's conducting polyline, including leads.
	var result: Array = [[x,y+height*.5],[x+width*.24,y+height*.5]]
	for index in 9:
		result.append([x+lerpf(width*.24,width*.76,(float(index)+.5)/9.),y+height*.5+(-1. if index%2==0 else 1.)*height*.25])
	result.append_array([[x+width*.76,y+height*.5],[x+width,y+height*.5]])
	return result

static func _append_route(target: Array, values: Array) -> void:
	for point: Array in values:
		if target.is_empty() or target[-1]!=point:target.append(point)

static func _metadata(fixture: Dictionary, cases: Array, observables: Dictionary) -> Dictionary:
	fixture.acceptance_cases=cases
	fixture.observables=observables
	fixture.scientific_scope="Test-authored illustrative model through production primitives; not live AI generation, audio, microscopic simulation, or arbitrary circuit solving"
	return fixture

static func microscopic_drift() -> Dictionary:
	var objects: Array = [
		{"id":"zoom","type":"camera","x":480,"y":278,"scale":1.2,"tracks":{"scale":[[0,1.2],[4,1.2],[6,1]]}},
		{"id":"micro","type":"group","bindings":{"alpha":"1-clampf((t-4)/2,0,1)"}},
		{"id":"macro","type":"group","bindings":{"alpha":"clampf((t-4)/2,0,1)"}},
		{"id":"metal","type":"rectangle","x":240,"y":175,"width":480,"height":190,"color":BLUE,"fill":"102a39","parent":"micro","layer":-2},
		_text("micro_caption","Positive ions (+) · mobile electrons",240,135,BLUE,24,520)
	]
	objects[-1].parent="micro"
	for row in 2:
		for column in 3:
			var suffix: String = str(row*3+column)
			var x: float = 325.+column*155.
			var y: float = 220.+row*110.
			var ion: Dictionary = _circle("ion_"+suffix,x,y,16,AMBER)
			ion.parent="micro";ion.layer=1;objects.append(ion)
			var sign_label: Dictionary = _text("ion_sign_"+suffix,"+",x-8,y+8,AMBER,25,25)
			sign_label.parent="micro";sign_label.layer=2;objects.append(sign_label)
	# Equal-and-opposite pairs deliberately isolate the ensemble drift from
	# bounded random-looking thermal motion. This is not a microscopic solver.
	for pair in 3:
		for member in 2:
			var direction: int = 1 if member==0 else -1
			var phase: float = float(pair)*1.7
			var electron: Dictionary = _circle("electron_"+str(pair*2+member),350.+pair*130.,278,7,GREEN,GREEN)
			electron.parent="micro"
			electron.layer=3
			electron.bindings={"x":"%s+%s*(12*sin(2.3*t+%s)+4*sin(5.7*t+%s))+2.5*bias*maxf(t-2,0)"%[str(350.+pair*130.),str(direction),str(phase),str(phase+.7)],"y":"278+%s*(23*cos(2.9*t+%s)+5*sin(6.1*t+%s))"%[str(direction),str(phase),str(phase+.4)]}
			objects.append(electron)
	var electric: Dictionary = Base._line("field",400,398,-90,0,AMBER,true)
	electric.bindings={"alpha":"clampf(bias,0,1)"};electric.parent="micro";objects.append(electric)
	var drift: Dictionary = Base._line("drift",555,398,90,0,GREEN,true)
	drift.bindings={"alpha":"clampf(bias,0,1)"};drift.parent="micro";objects.append(drift)
	for item: Dictionary in [_text("field_label","Electric field",280,430,AMBER,23,220),_text("drift_label","Electron drift",535,430,GREEN,23,230),_text("bias_label","Bias: {bias} V · motion and sizes exaggerated",245,455,BLUE,21,580)]:
		item.parent="micro";objects.append(item)
	var macro_objects: Array = [
		Base._path("macro_out",[[540,385],[800,385],[800,175],[550,175]]),
		Base._path("macro_back",[[390,175],[160,175],[160,385],[420,385]]),
		{"id":"macro_cell","type":"component","symbol":"battery","x":420,"y":355,"width":120,"height":60,"color":AMBER},
		{"id":"macro_load","type":"component","symbol":"resistor","x":390,"y":155,"width":160,"height":40,"color":AMBER},
		_text("macro_caption","Zoom out: drift belongs to the external conducting path",160,137,BLUE,24,720),
		Base._line("macro_drift",580,420,140,0,GREEN,true)
	]
	for item: Dictionary in macro_objects:item.parent="macro";objects.append(item)
	var scene: Dictionary = Base._scene("Thermal motion and directed electron drift",objects,8,{"bias":[0,0,2]})
	return _metadata(Base._pack("electron_microscopic_drift","ELM253",1,"quantities","charge",scene,
		["The positive ions stay at their lattice sites while the green electrons move thermally; these paired illustrative paths have zero ensemble displacement.",
		"Applying two volts adds a small rightward electron drift opposite the electric field, while the ions stay in place and thermal motion continues.",
		"The average electron position now shifts; sizes and speeds are exaggerated, and this motion does not represent electrical signal propagation speed.",
		"Zoom out to the external circuit, where the battery exchanges electrons at its terminals without any free-electron path through its electrolyte."],
		[["illustration.ion_0","illustration.electron_0"],["illustration.field","illustration.drift"],["illustration.electron_2"],["illustration.macro_cell","illustration.macro_out"]],[0.,2.,4.,6.],{1:[_parameter("bias",2)]}),
		["A"],{"ions":"ion_0..ion_5: invariant world positions","electrons":"Three opposite thermal pairs; mean x=480 before bias, then 480+5*(t-2)","camera":"Scale 1.2 until t=4, smoothly reaches 1 at t=6","limit":"Illustrative paired thermal paths; no thermal statistics or signal-speed claim"})

static func external_path() -> Dictionary:
	var route: Array = [[540,385],[810,385],[810,175],[550,175]]
	var resistor: Array = _resistor_points(390,155,160,40)
	resistor.reverse();_append_route(route,resistor)
	_append_route(route,[[160,175],[160,385],[220,385],[340,385],[420,385]])
	var geometry: Dictionary = Motion.compile_path(route,false)
	var switch_mid: float = 0.
	for index in geometry.points.size():
		if geometry.points[index].is_equal_approx(Vector2(220,385)):switch_mid=(float(geometry.distances[index])+60.)/float(geometry.length)
	# Put the opened contacts between adjacent carriers at the stop instant.
	var phase: float = fposmod(switch_mid+.5/12.,1./12.)
	var objects: Array = [
		Base._path("source_out",[[540,385],[810,385],[810,175],[550,175]]),
		Base._path("load_return",[[390,175],[160,175],[160,385],[220,385]]),
		Base._path("source_return",[[340,385],[420,385]]),
		{"id":"cell","type":"component","symbol":"battery","x":420,"y":355,"width":120,"height":60,"color":AMBER},
		{"id":"load","type":"component","symbol":"resistor","x":390,"y":155,"width":160,"height":40,"color":AMBER},
		{"id":"switch","type":"component","symbol":"switch","x":220,"y":365,"width":120,"height":40,"color":BLUE,"bindings":{"closed_state":"closed"}},
		{"id":"electrons","type":"particles","points":route,"motion":"flow","closed":false,"count":12,"phase":phase,"rate":.125,"carrier":"electron","radius":7,"color":GREEN,"bindings":{"rate":".125*closed"}},
		Base._line("detector",780,270,60,0,PURPLE),
		Base._line("electron_arrow",720,220,-110,0,GREEN,true),
		_text("electron_label","Electron drift",580,260,GREEN,25,220),
		Base._line("conventional",230,220,115,0,AMBER,true),
		_text("current_label","Conventional current",190,260,AMBER,24,300),
		_text("load_label","Resistor: carriers continue through",300,125,AMBER,25,500),
		_text("terminal_note","Negative terminal → external path → positive terminal",140,455,BLUE,25,750),
		_text("closed_note","Closed switch · steady drift",195,495,GREEN,23,650),
		_text("open_note","Open switch · drift stops; charge remains",195,495,GREEN,23,650)
	]
	objects[8].bindings={"width":"-110*closed"}
	objects[10].bindings={"alpha":"show_i","width":"115*closed"};objects[11].bindings={"alpha":"show_i"}
	objects[14].end=8.;objects[15].start=8.
	var scene: Dictionary = Base._scene("Follow electrons around the external circuit",objects,10,{"closed":[1,0,1],"show_i":[0,0,1]})
	var fixture: Dictionary = _metadata(Base._pack("electron_external_path","ELM253",1,"quantities","current-and-charge-flow",scene,
		["Electrons leave the negative terminal, follow the full external wire through the resistor, and return to the positive terminal without crossing the battery electrolyte.",
		"Carriers continue around bends and through the resistor; a carrier absorbed at the positive terminal is distinct from the next carrier supplied at the negative terminal.",
		"Now the amber conventional-current arrow points right, opposite electron drift in this top wire, consistent with current leaving the positive battery terminal.",
		"Opening the switch stops drift while the charge markers stay in the conductors; this steady-state illustration omits the brief switching transient."],
		[["illustration.cell","illustration.electrons"],["illustration.load","illustration.electrons"],["illustration.conventional","illustration.electron_arrow"],["illustration.switch","illustration.electrons"]],
		[0.,2.,4.,8.],{2:[_parameter("show_i",1)],3:[_parameter("closed",0)]},{"wire":"illustration.source_out","counting_point":"illustration.detector"}),
		["C","D"],{"path":"Starts (540,385), negative; ends (420,385), positive; source interior excluded","carriers":"12 stable slots; generation changes only at source exchange, complete resistor geometry followed","reveal":"show_i=0 before beat 2, 1 at t=4","switch":"closed=0 at t=8; all positions/counts remain fixed thereafter","limit":"Steady resistive drift; instantaneous field settling; no battery chemistry or transient simulation"})
	fixture.capture_samples=[{"time":9.,"beat":3,"label":"after_switch_open","seated":false}]
	return fixture

static func ac_drift() -> Dictionary:
	var route: Array = [[330,365],[500,365],[500,185],[350,185]]
	var resistor: Array = _resistor_points(220,165,130,40)
	resistor.reverse();_append_route(route,resistor)
	_append_route(route,[[80,185],[80,365],[210,365]])
	var geometry: Dictionary = Motion.compile_path(route,false)
	var detector_position: Vector2 = Motion.path_sample(geometry,.425).position
	var objects: Array = [
		Base._path("ac_out",[[330,365],[500,365],[500,185],[350,185]]),
		Base._path("ac_return",[[220,185],[80,185],[80,365],[210,365]]),
		{"id":"ac_supply","type":"component","symbol":"ac_source","x":210,"y":325,"width":120,"height":80,"color":BLUE},
		{"id":"ac_load","type":"component","symbol":"resistor","x":220,"y":165,"width":130,"height":40,"color":AMBER},
		{"id":"ac_electrons","type":"particles","points":route,"motion":"oscillate","closed":false,"count":10,"rate":.25,"phase":.05,"amplitude":.045,"carrier":"electron","radius":7,"color":GREEN},
		Base._line("ac_detector",detector_position.x,detector_position.y-22,0,44,PURPLE),
		Base._line("ac_drift_arrow",350,235,-95,0,GREEN,true),
		Base._line("ac_current_arrow",255,290,95,0,AMBER,true),
		_text("ac_drift_label","Electron drift",165,268,GREEN,23,300),
		_text("ac_current_label","Conventional current",145,325,AMBER,23,340),
		Base._graph("displacement_wave","sin(u)",565,155,355,245,0,TAU,-1.15,1.15,"phase (rad)","relative shift",GREEN),
		_text("ac_period","One illustrated cycle: 4 s",560,120,BLUE,25,390),
		_text("ac_count","Net crossings: {ac_net} · total: {ac_total}",560,455,PURPLE,23,390),
		_text("ac_limit","Bounded drift reverses; no electron travels around the circuit each cycle",65,495,BLUE,22,870),
		_text("terminal_a","A",195,418,BLUE,24,30),_text("terminal_b","B",325,418,BLUE,24,30),
		_text("ac_voltage","V(A−B) = {ac_voltage} V",105,135,AMBER,25,400)
	]
	objects[6].bindings={"width":"-95*cos(tau*t/4)"}
	objects[7].bindings={"width":"95*cos(tau*t/4)"}
	# GraphGeometry reserves margins: trace coordinates are verified in the
	# numeric test; a separate phase value avoids an approximate overlay dot.
	objects.append({"id":"phase_value","type":"value","x":565,"y":425,"font":23,"unit":"rad","precision":2,"bindings":{"value":"tau*t/4"},"color":AMBER})
	var measurements: Array = [
		{"id":"ac_voltage","type":"derived","expression":"12*roundf(cos(tau*t/4)*1000000000)/1000000000","unit":"V"},
		{"id":"ac_net","type":"crossings","source":"ac_electrons","at":.425,"start":0,"end":4,"direction":"net","unit":"crossings"},
		{"id":"ac_total","type":"crossings","source":"ac_electrons","at":.425,"start":0,"end":4,"direction":"total","unit":"crossings"}
	]
	var scene: Dictionary = Base._scene("AC makes local electron drift reverse",objects,5,{},measurements)
	return _metadata(Base._pack("electron_ac_drift","ELM253",1,"quantities","alternating-current",scene,
		["In this resistive AC circuit, terminal A is currently positive relative to B, conventional current points right in the top wire, and electrons drift left.",
		"At a quarter cycle the local displacement is greatest and the drift velocity is zero, after electrons travel only a short distance along the conductor.",
		"Half a cycle later the source polarity and both arrows reverse, while conventional current and electron drift still point in opposite directions.",
		"At three quarters of a cycle the carriers reach the opposite displacement extreme within their bounded neighborhoods, without circulating around the whole circuit.",
		"After this deliberately slowed four-second cycle, every electron returns to its start and the detector records two opposite crossings with zero net crossings."],
		[["illustration.ac_supply","illustration.ac_drift_arrow"],["illustration.displacement_wave","illustration.ac_electrons"],["illustration.ac_current_arrow","illustration.ac_drift_arrow"],["illustration.ac_electrons"],["illustration.ac_count","illustration.displacement_wave"]],
		[0.,1.,2.,3.,4.]),["C"],{"period_seconds":4,"coordinate":"i/10 + .05 + .045*sin(tau*t/4), always in [.005,.995]","terminal_voltage":"A minus B = 12*cos(tau*t/4); resistance only","crossings":"Detector .425: net 0 and total 2 over (0,4]","limit":"Local electron displacement is schematic; oscillation speed is unrelated to electrical propagation"})

static func loaded_transformer() -> Dictionary:
	var objects: Array = [
		{"id":"transformer","type":"component","symbol":"transformer","x":110,"y":185,"width":330,"height":210,"turns":12,"secondary_turns":6,"bindings":{"secondary_turns":"12*ratio"},"color":BLUE},
		{"id":"primary_source","type":"component","symbol":"ac_source","x":30,"y":250,"width":80,"height":90,"color":AMBER},
		Base._path("primary_top",[[30,295],[25,295],[25,205],[202.4,205],[202.4,231.2]],AMBER),
		Base._path("primary_bottom",[[202.4,348.8],[202.4,390],[110,390],[110,295]],AMBER),
		Base._path("secondary_top",[[347.6,231.2],[465,231.2],[465,390],[440,390]],BLUE),
		Base._path("secondary_bottom",[[330,390],[315,390],[315,348.8],[347.6,348.8]],BLUE),
		{"id":"load_r","type":"component","symbol":"resistor","x":330,"y":372,"width":110,"height":36,"color":BLUE},
		_circle("primary_dot",188,226,5,AMBER,AMBER),_circle("secondary_dot",363,226,5,BLUE,BLUE),
		Base._line("primary_current",155,270,0,50,AMBER,true),
		Base._line("secondary_current",480,270,0,50,BLUE,true),
		Base._line("core_flux",245,210,60,0,PURPLE,true),
		Base._graph("primary_wave","cos(u)",530,165,390,210,0,TAU,-1.2,1.2,"phase (rad)","normalized V and flux",AMBER),
		Base._graph("flux_wave","sin(u)",530,165,390,210,0,TAU,-1.2,1.2,"phase (rad)","normalized V and flux",PURPLE),
		_text("primary_turns","Primary: 12 turns",40,135,AMBER,23,280),
		_text("secondary_turns","Secondary: {ns} turns",330,135,BLUE,23,320),
		_text("wave_legend","Voltage (amber) · flux (violet)",540,410,BLUE,23,410),
		_text("primary_amps","Ip: {ip} A",35,455,AMBER,25,235),
		_text("secondary_amps","Is: {isec} A",210,455,BLUE,25,145),
		_text("rms_output","Secondary RMS: {vs_rms} V",535,455,BLUE,25,410),
		_text("load_label","12 Ω",365,425,BLUE,23,100),
		_text("ideal_note","Ideal · 12 V RMS input · resistive load",35,495,BLUE,22,500),
		_text("power_note","Input = load: {p_avg} W",555,495,GREEN,23,390)
	]
	objects[9].bindings={"height":"50*cos(tau*t/4)"}
	objects[10].bindings={"height":"50*cos(tau*t/4)"}
	objects[11].bindings={"width":"60*sin(tau*t/4)"}
	var measurements: Array = [
		{"id":"ns","type":"derived","expression":"12*ratio","unit":"turns"},
		# Remove floating-point residue at analytic zeros in this illustrative
		# sinusoid; retain nine decimal places of relative amplitude elsewhere.
		{"id":"vp","type":"derived","expression":"12*sqrt(2)*roundf(cos(tau*t/4)*1000000000)/1000000000","unit":"V"},
		{"id":"vs","type":"derived","expression":"ratio*vp","unit":"V"},
		{"id":"isec","type":"derived","expression":"vs/12","unit":"A"},
		{"id":"ip","type":"derived","expression":"ratio*isec","unit":"A"},
		{"id":"vs_rms","type":"derived","expression":"12*ratio","unit":"V"},
		{"id":"p_avg","type":"derived","expression":"vs_rms*vs_rms/12","unit":"W"}
	]
	var scene: Dictionary = Base._scene("An ideal loaded transformer transfers AC power",objects,8,{"ratio":[.5,.5,2]},measurements)
	return _metadata(Base._pack("transformer_loaded_process","ELM253",9,"ratio","current-and-power",scene,
		["The separate circuits share core flux, with voltages measured dot-to-undotted, primary current entering its dot, and secondary current leaving its dot toward the twelve-ohm load.",
		"At the violet flux extreme its derivative is zero, giving zero terminal voltages and resistive currents; terminal voltage follows turns times the flux derivative with the stated polarity.",
		"Half a cycle later both voltages and currents reverse, with load ampere-turns opposing because primary current enters its dot while secondary current leaves its dot.",
		"Changing from six to twenty-four secondary turns compares step-down with step-up operation, so the twelve-volt RMS primary now gives twenty-four volts RMS at the secondary.",
		"The load now draws two amperes RMS and the primary draws four, transferring forty-eight watts in this ideal steady-state comparison that omits losses and magnetizing current."],
		[["illustration.transformer","illustration.primary_current","illustration.secondary_current"],["illustration.core_flux","illustration.primary_wave","illustration.flux_wave"],["illustration.primary_current","illustration.secondary_current"],["illustration.secondary_turns","illustration.rms_output"],["illustration.power_note","illustration.load_r"]],
		[0.,1.,2.,4.,6.],{3:[_parameter("ratio",2)]}),["F"],{"references":"vp/vs dot-to-undotted; ip into primary dot, isec out of secondary dot","relations":"vs=ratio*vp; ip=ratio*isec; vp*ip=vs*isec; flux proportional sin(tau*t/4)","rms":"Step-down: Vs=6, Is=.5, Ip=.25, P=3; step-up: Vs=24, Is=2, Ip=4, P=48","limit":"Ideal, lossless, perfect coupling, no magnetizing current; a parameter change compares steady conditions"})
