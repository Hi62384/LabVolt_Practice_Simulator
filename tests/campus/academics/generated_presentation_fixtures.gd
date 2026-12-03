extends RefCounted
## TEST DATA ONLY. These independently composed documents exercise the public
## procedural language. Production generation must never select these scenes.
## Narration is deterministic fixture text, not evidence of live AI output.
const Concepts = preload("res://scripts/campus/academics/curriculum_concept_catalog.gd")
const GREEN := "46dfc1"
const AMBER := "ffc671"
const BLUE := "82c8dc"
const PURPLE := "b4adff"

static func all() -> Array:
	return [charge_measurement(), transformer(), capacitor(), inductor(), three_phase(), branching_dc(), algebra(), complex_plane(), digital_logic()]

static func _label(id: String, text: String, x: float, y: float, color: String = "e2edf4", font: int = 28) -> Dictionary:
	return {"id":id, "type":"text", "text":text, "x":x, "y":y, "width":860, "font":font, "color":color}

static func _path(id: String, points: Array, color: String = BLUE, stroke: float = 4.0) -> Dictionary:
	return {"id":id, "type":"path", "points":points, "color":color, "stroke":stroke}

static func _line(id: String, x: float, y: float, width: float, height: float, color: String = BLUE, arrow: bool = false) -> Dictionary:
	return {"id":id, "type":"arrow" if arrow else "line", "x":x, "y":y, "width":width, "height":height, "stroke":4, "color":color}

static func _graph(id: String, expression: String, x: float, y: float, width: float, height: float, x0: float, x1: float, y0: float, y1: float, xlabel: String, ylabel: String, color: String = GREEN) -> Dictionary:
	return {"id":id, "type":"graph", "function":expression, "x":x, "y":y, "width":width, "height":height, "x_min":x0, "x_max":x1, "y_min":y0, "y_max":y1, "x_label":xlabel, "y_label":ylabel, "color":color, "stroke":4}

static func _value(id: String, expression: String, unit: String, x: float, y: float, color: String = GREEN, precision: int = 2) -> Dictionary:
	return {"id":id, "type":"value", "bindings":{"value":expression}, "unit":unit, "precision":precision, "x":x, "y":y, "width":350, "font":34, "color":color}

static func _scene(title: String, objects: Array, duration: float = 8.0, parameters: Dictionary = {}, measurements: Array = []) -> Dictionary:
	return {"version":1, "title":title, "subtitle":"Deterministic verification fixture · no live AI or speech", "duration":duration, "loop":false, "parameters":parameters, "objects":objects, "measurements":measurements}

static func _pack(name: String, course: String, week: int, segment: String, slug: String, scene: Dictionary, narrations: Array, focus: Array, times: Array, commands: Dictionary = {}, roles: Dictionary = {}) -> Dictionary:
	var fact: Dictionary = {}
	for original in Concepts.for_segment(course, week, segment).get("concepts", []):
		if original.slug == slug:fact = original.duplicate(true);break
	assert(not fact.is_empty(), "Missing actual curriculum fixture requirement: " + name)
	fact.id = "objective:%s:%d:%s:concept:%s" % [course, week, segment, slug]
	fact.kind = "concept"
	var beats: Array = []
	for index in narrations.size():
		var operations: Array = commands.get(index, []).duplicate(true)
		if index == 0:operations.push_front({"target":"illustration", "command":{"op":"play"}})
		beats.append({"id":"explain_" + str(index), "narration":str(narrations[index]), "stage":0, "focus_ids":focus[index], "reveal_ids":["illustration"] if index == 0 else [], "animation_commands":operations, "inspection_ms":0})
	var spec := {"title":scene.title, "layout":"auto", "prepared_direct":true, "elements":[{"id":"illustration", "kind":"animation", "stage":0, "scene":scene}], "beats":beats, "semantic_roles":roles}
	var stage := {"index":0, "title":str(fact.title), "generated_presentation":true, "presentation_session_id":"fixture_" + name, "trusted_facts":[fact]}
	var item := {"concept_ids":[fact.id], "method":"explain", "narration":" ".join(narrations), "slide":spec}
	return {"name":name, "course":course, "week":week, "evidence_kind":"fixture", "origin":"reference_fixture", "stage":stage, "item":item, "presentation":spec, "capture_times":times, "scientific_scope":"Selected concept and stated idealized example; not whole-course generation or live narration"}

static func charge_measurement() -> Dictionary:
	var objects: Array = [
		_path("conduit_delta", [[90,265],[870,265]]),
		{"id":"parcel_stream", "type":"particles", "points":[[90,265],[870,265]], "count":8, "motion":"flow", "rate":0.25, "carrier":"packet", "color":GREEN, "radius":9},
		_line("detector_lime", 480,205,0,125,AMBER),
		_label("detector_caption", "Counting point",360,185,AMBER),
		_label("packet_caption", "Illustrative packets: 0.5 C each",80,120,GREEN),
		_label("time_caption", "Measured time",95,375), _value("time_readout","elapsed_delta","s",95,425),
		_label("charge_caption", "Charge crossing the line",420,375), _value("charge_readout","charge_delta","C",480,425),
		_label("rate_caption", "Current = charge / time",235,485,AMBER)
	]
	# Exact crossing integration deliberately accepts only parameter-bound rate;
	# pause playback at the measured interval rather than synthesize fake totals.
	objects[-1].end=4
	objects.append(_label("measured_result","I = {charge_delta} C / {elapsed_delta} s = {current_delta} A",95,485,AMBER))
	objects[-1].start=4
	var measurements: Array = [{"id":"elapsed_delta","type":"elapsed","start":0,"end":4,"unit":"s"}, {"id":"charge_delta","type":"crossings","source":"parcel_stream","at":0.5,"start":0,"end":4,"direction":"forward","weight":0.5,"unit":"C"}, {"id":"current_delta","type":"derived","expression":"charge_delta/maxf(elapsed_delta,.001)","unit":"A"}]
	var scene := _scene("Current comes from counting charge", objects, 6, {}, measurements)
	return _pack("current_measurement","ELM253",1,"quantities","current-and-charge-flow",scene,
		["Each green dot stands for half a coulomb of charge. These are illustrative packets, not individual electrons.", "The timer starts at zero. Every packet crossing the yellow line adds its charge to the counter.", "In four seconds, four coulombs cross the line. Four coulombs divided by four seconds gives one ampere."],
		[["illustration.parcel_stream"],["illustration.detector_lime","illustration.charge_readout"],["illustration.charge_readout","illustration.time_readout"]], [0.0,2.0,4.0], {2:[{"target":"illustration","command":{"op":"pause"}}]}, {"wire":"illustration.conduit_delta","counting_point":"illustration.detector_lime"})

static func transformer() -> Dictionary:
	var objects: Array = [
		{"id":"coupler_amber","type":"component","symbol":"transformer","x":110,"y":185,"width":330,"height":210,"turns":6,"secondary_turns":3,"bindings":{"secondary_turns":"6*turn_ratio"},"color":BLUE},
		_label("primary_caption","Primary: 6 turns",65,135,AMBER),
		_label("secondary_caption","Secondary: {secondary_turn_count} turns",435,135,BLUE),
		_line("flux_heading",220,220,100,0,PURPLE,true),
		_label("flux_caption","Shared changing flux",115,445,PURPLE),
		_graph("voltage_reference","sin(u)",480,170,440,260,0,TAU,-2.2,2.2,"cycle phase (rad)","voltage / primary peak",AMBER),
		_graph("voltage_secondary","turn_ratio*sin(u)",480,170,440,260,0,TAU,-2.2,2.2,"cycle phase (rad)","voltage / primary peak",BLUE),
		_label("input_voltage_label","Primary RMS",80,485,AMBER),_value("input_voltage","12","V",270,485,AMBER,1),
		_label("output_voltage_label","Secondary RMS",480,485,BLUE),_value("output_voltage","12*turn_ratio","V",750,485,BLUE,1)
	]
	objects[3].bindings = {"width":"100*cos(tau*t/4)"}
	var scene := _scene("Shared flux links two separate windings",objects,8,{"turn_ratio":[0.5,0.5,2]},[{"id":"secondary_turn_count","type":"derived","expression":"6*turn_ratio","unit":"turns"}])
	scene.subtitle = "Ideal transformer · normalized flux cos(phase), induced voltage sin(phase)"
	return _pack("transformer_ratio","ELM253",9,"ratio","turns-and-voltage-ratio",scene,
		["The primary and secondary wires are separate. Both windings link the same changing magnetic flux in this core.", "Each turn links the same flux change. Three secondary turns give half the voltage of six primary turns.", "Now the secondary has twelve turns. Twice as many turns as the primary gives twice its voltage in this ideal model."],
		[["illustration.coupler_amber"],["illustration.voltage_reference","illustration.voltage_secondary"],["illustration.output_voltage"]], [0.5,2.0,4.0], {2:[{"target":"illustration","command":{"op":"parameter","id":"turn_ratio","value":2}}]})

static func capacitor() -> Dictionary:
	var objects: Array = [
		_line("plate_left",320,185,0,170,BLUE), _line("plate_right",390,185,0,170,AMBER),
		_path("supply_lead",[[80,250],[80,170],[170,170]]), _path("return_lead",[[390,270],[480,270],[480,375],[80,375],[80,280]]),
		_line("cell_mu",50,250,60,0,BLUE),
		_label("source_label","5 V DC",55,130),_label("gap_label","Insulator",280,405,AMBER),
		_graph("charging_curve","5*(1-exp(-u))",510,140,420,300,0,5,0,5,"time (s)","capacitor voltage (V)",GREEN),
		_label("plate_label","C = 1 mF",330,465,BLUE),
		_label("current_label","Charging current",60,445),_value("current_meter","5*exp(-elapsed_c)","mA",65,485,AMBER,2),
		_value("capacitor_meter","voltage_c","V",720,485,GREEN,2)
	]
	objects.append(_line("cell_negative",65,280,30,0,BLUE))
	objects.append({"id":"charging_resistor","type":"component","symbol":"resistor","x":170,"y":155,"width":110,"height":30,"color":AMBER})
	objects.append(_path("plate_feed",[[280,170],[320,170],[320,270]]))
	objects.append(_label("charging_resistor_label","1 kΩ",190,130,AMBER))
	for index in 4:
		objects.append({"id":"positive_"+str(index),"type":"text","text":"+","x":290,"y":210+index*40,"font":30,"color":BLUE,"bindings":{"alpha":"voltage_c/5"}})
		objects.append({"id":"negative_"+str(index),"type":"text","text":"−","x":400,"y":210+index*40,"font":30,"color":AMBER,"bindings":{"alpha":"voltage_c/5"}})
	objects[7].bindings = {"progress":"clampf(t/5,0,1)"}
	var scene := _scene("A capacitor changes voltage gradually",objects,6,{},[{"id":"elapsed_c","type":"elapsed","start":0,"end":5,"unit":"s"},{"id":"voltage_c","type":"derived","expression":"5*(1-exp(-elapsed_c))","unit":"V"}])
	return _pack("capacitor_charging","ELM253",3,"capacitor","changing-voltage",scene,
		["A capacitor has two conducting plates with insulation between them. Charge builds up on opposite plates without crossing that insulation.", "A five-volt supply charges this capacitor through a resistor. The capacitor voltage rises quickly at first, then rises more slowly.", "As its voltage gets closer to the supply voltage, less current flows through the resistor. The graph and the readouts come from the same charging equation."],
		[["illustration.plate_left","illustration.plate_right"],["illustration.charging_curve"],["illustration.current_meter","illustration.capacitor_meter"]],[0.0,1.0,4.0])

static func inductor() -> Dictionary:
	var objects: Array = [
		{"id":"winding_sigma","type":"coil","x":130,"y":230,"width":270,"height":100,"turns":7,"color":BLUE},
		_line("field_east",150,200,230,0,PURPLE,true),_line("field_west",380,370,-230,0,PURPLE,true),
		_label("component_values","5 V, 10 Ω, 10 H",80,135),
		_label("field_label","Magnetic field grows",90,435,PURPLE),
		_graph("rising_current","0.5*(1-exp(-u))",480,140,450,300,0,5,0,0.55,"time (s)","inductor current (A)",GREEN),
		_label("current_caption","Current",500,480,GREEN),_value("current_number","current_l","A",640,480,GREEN,3),
		_label("voltage_caption","Inductor voltage",60,485,AMBER),_value("voltage_number","5*exp(-elapsed_l)","V",310,485,AMBER,2)
	]
	objects[1].bindings = {"alpha":".15+1.7*current_l"}
	objects[2].bindings = {"alpha":".15+1.7*current_l"}
	objects[5].bindings = {"progress":"clampf(t/5,0,1)"}
	var scene := _scene("An inductor resists a sudden current change",objects,6,{},[{"id":"elapsed_l","type":"elapsed","start":0,"end":5,"unit":"s"},{"id":"current_l","type":"derived","expression":".5*(1-exp(-elapsed_l))","unit":"A"}])
	return _pack("inductor_current","ELM253",3,"inductor","continuous-current-and-phase",scene,
		["Current through a coil produces a magnetic field. Changing that current also changes the field.", "A sudden supply voltage cannot make this ideal inductor current jump. It rises gradually as energy enters the magnetic field.", "The current approaches half an ampere through the ten-ohm resistor. The inductor voltage gets smaller as the current changes more slowly."],
		[["illustration.winding_sigma","illustration.field_east"],["illustration.rising_current"],["illustration.current_number","illustration.voltage_number"]],[0.0,1.0,4.0])

static func three_phase() -> Dictionary:
	var objects: Array = [{"id":"reference_ring","type":"circle","x":200,"y":280,"radius":100,"color":BLUE},_label("phase_legend","A  •  B  •  C",95,445),_label("phase_spacing","120° apart",110,130,AMBER)]
	var colors: Array = [GREEN,AMBER,PURPLE]
	for index in 3:
		var offset := "0" if index==0 else "-tau/3" if index==1 else "tau/3"
		var arm := _line("rotor_"+str(index),200,280,100,0,str(colors[index]),true)
		arm.bindings = {"width":"100*cos(tau*t/4+(%s))"%offset,"height":"-100*sin(tau*t/4+(%s))"%offset}
		objects.append(arm)
		var graph := _graph("phase_trace_"+str(index),"sin(u+(%s))"%offset,365,135,555,320,0,TAU,-1.2,1.2,"cycle phase (rad)","normalized voltage",str(colors[index]))
		graph.bindings = {"progress":"clampf(t/4,0,1)"}
		objects.append(graph)
	objects.append(_label("balance_label","Equal amplitudes • same frequency • zero instantaneous sum",70,490))
	var scene := _scene("Three balanced phases share one frequency",objects,6)
	return _pack("balanced_three_phase","ELM253",6,"three-phase","balanced-phases",scene,
		["A balanced three-phase supply has three equal voltage waves. They repeat at the same frequency.", "Each wave is a third of a cycle from the next. The rotating arrows stay one hundred and twenty degrees apart.", "At every instant these three phase voltages add to zero. This balance depends on equal amplitudes and the correct phase spacing."],
		[["illustration.reference_ring"],["illustration.rotor_0","illustration.phase_trace_1"],["illustration.phase_trace_0","illustration.phase_trace_1","illustration.phase_trace_2"]],[0.0,1.5,4.0])

static func branching_dc() -> Dictionary:
	var upper: Array = [[100,250],[100,160],[350,160],[350,220],[720,220],[720,400],[100,400],[100,280]]
	var lower: Array = [[100,250],[100,160],[350,160],[350,330],[720,330],[720,400],[100,400],[100,280]]
	var objects: Array = [
		_path("upper_external",[[350,160],[350,220],[460,220]]),_path("lower_external",[[350,220],[350,330],[460,330]]),
		_line("source_eta",70,250,60,0,AMBER),
		{"id":"load_short","type":"component","symbol":"resistor","x":460,"y":205,"width":125,"height":30,"color":AMBER},
		{"id":"load_long","type":"component","symbol":"resistor","x":460,"y":315,"width":125,"height":30,"color":PURPLE},
		{"id":"upper_carriers","type":"particles","points":upper,"count":8,"motion":"flow","carrier":"packet","rate":.25,"radius":6,"color":GREEN,"bindings":{"rate":".25*voltage_scale*closed"}},
		{"id":"lower_carriers","type":"particles","points":lower,"count":4,"motion":"flow","carrier":"packet","rate":.25,"radius":6,"color":PURPLE,"bindings":{"rate":".25*voltage_scale*closed"}},
		{"id":"control_break","type":"component","symbol":"switch","x":200,"y":145,"width":90,"height":30,"color":BLUE,"bindings":{"closed_state":"closed"}},
		_label("source_caption","12 V",40,335,AMBER),_label("load_upper_caption","6 Ω",480,185,AMBER),_label("load_lower_caption","12 Ω",480,300,PURPLE),
		_value("branch_upper_current","branch_u","A",755,230,GREEN,1),_value("branch_lower_current","branch_l","A",755,340,PURPLE,1),
		_label("junction_label","At the junction: {branch_u} + {branch_l} = {feed_sum} A",155,455),
		_label("packet_note","Positive charge packets illustrate flow; sources replenish at terminals",55,495,BLUE,23)
	]
	objects.append(_line("source_negative",85,280,30,0,AMBER))
	objects.append(_label("positive_terminal","+",140,255,AMBER,24))
	objects.append(_label("negative_terminal","−",140,290,AMBER,24))
	objects.append(_path("before_switch",[[100,250],[100,160],[200,160]]))
	objects.append(_path("after_switch",[[290,160],[350,160]]))
	objects.append(_path("upper_return",[[585,220],[720,220],[720,400]]))
	objects.append(_path("lower_return",[[585,330],[720,330]]))
	objects.append(_path("common_return",[[720,400],[100,400],[100,280]]))
	var measures: Array=[{"id":"branch_u","type":"derived","expression":"2*voltage_scale*closed","unit":"A"},{"id":"branch_l","type":"derived","expression":"voltage_scale*closed","unit":"A"},{"id":"feed_sum","type":"derived","expression":"branch_u+branch_l","unit":"A"}]
	var scene := _scene("Branch currents split and recombine",objects,8,{"voltage_scale":[1,.5,1],"closed":[1,0,1]},measures)
	return _pack("dc_branch_conservation","ETY155",5,"kcl","junction-conservation",scene,
		["Both resistors connect to the same two nodes. The twelve-volt source drives two amperes through six ohms and one ampere through twelve ohms.", "Three amperes arrive at the junction. Two take the upper branch and one takes the lower branch, then they recombine into three amperes.", "Opening the switch breaks both paths back to the source. Both currents stop; the charge is still present in the conductors."],
		[["illustration.upper_external","illustration.lower_external"],["illustration.branch_upper_current","illustration.branch_lower_current"],["illustration.control_break"]],[0.0,2.0,4.0],{2:[{"target":"illustration","command":{"op":"parameter","id":"closed","value":0}}]})

static func algebra() -> Dictionary:
	var objects: Array = [
		{"id":"unknown_one","type":"rectangle","x":75,"y":220,"width":120,"height":90,"fill":"164944","color":GREEN},
		{"id":"unknown_two","type":"rectangle","x":195,"y":220,"width":120,"height":90,"fill":"164944","color":GREEN},
		{"id":"left_three","type":"rectangle","x":315,"y":220,"width":90,"height":90,"fill":"4b3b23","color":AMBER,"end":2},
		{"id":"eight_units","type":"rectangle","x":550,"y":220,"width":240,"height":90,"fill":"253b50","color":BLUE},
		{"id":"right_three","type":"rectangle","x":790,"y":220,"width":90,"height":90,"fill":"4b3b23","color":AMBER,"end":2},
		_label("x_first","x",125,275,GREEN,38),_label("x_second","x",245,275,GREEN,38),
		_label("three_left","3",345,275,AMBER,38),_label("equal_sign","=",455,275,"e2edf4",48),
		_label("eleven_right","11",690,365,BLUE,36),
		_label("step_one","2x + 3 = 11",270,135),_label("step_two","2x = 8",325,135),_label("step_three","x = 4",325,135,GREEN,36),
		_label("reason","Use the same operation on both sides",170,450),
		_line("divide_mark",670,215,0,100,BLUE)
	]
	objects[7].end=2;objects[9].end=2;objects[10].end=2
	objects[11].start=2;objects[11].end=4
	objects[12].start=4;objects[14].start=4
	objects[14].layer=2
	objects.append(_label("eight_result","8",655,365,BLUE,36));objects[-1].start=2;objects[-1].end=4
	objects.append(_label("four_result_a","4",595,365,GREEN,36));objects[-1].start=4
	objects.append(_label("four_result_b","4",720,365,GREEN,36));objects[-1].start=4
	return _pack("math147_equation_balance","MTH147",3,"equality","equation-and-solution",_scene("An equation keeps both sides equal",objects,6),
		["Two equal unknown parts and three extra units have the same total as eleven units.", "Take three units away from both sides. Two equal parts now make eight units, so the equality still holds.", "Split each side into two equal parts. Each unknown part is four units; putting four back into the original equation gives eleven."],
		[["illustration.unknown_one","illustration.eight_units"],["illustration.step_two","illustration.left_three"],["illustration.step_three","illustration.divide_mark"]],[0.0,2.1,4.1])

static func complex_plane() -> Dictionary:
	var objects: Array = [
		_line("real_axis",190,290,570,0,BLUE,true),_line("imaginary_axis",450,475,0,-365,BLUE,true),
		{"id":"constant_length","type":"circle","x":450,"y":290,"radius":165,"color":"41627e"},
		_line("complex_vector",450,290,99,-132,GREEN,true),
		_label("real_label","Real",785,300,BLUE),_label("imaginary_label","Imaginary",400,112,BLUE,25),
		_label("starting_value","Start: 3 + 4j",65,135,GREEN),_label("ending_value","After ×j: −4 + 3j",70,180,AMBER),
		_label("length_note","Length stays 5",60,435,GREEN),_label("rotation_note","Multiplying by j rotates 90°",75,480),
		_line("initial_horizontal",450,290,99,0,AMBER),_line("initial_vertical",549,290,0,-132,PURPLE),
		_label("three_real","3",495,330,AMBER),_label("four_imaginary","4j",565,220,PURPLE)
	]
	var angle := "pi*.5*clampf((t-1)/3,0,1)"
	objects[3].bindings = {"width":"33*(3*cos(%s)-4*sin(%s))"%[angle,angle],"height":"-33*(3*sin(%s)+4*cos(%s))"%[angle,angle]}
	objects[7].start=4
	for index in [10,11,12,13]:objects[index].end=1
	return _pack("math255_complex_rotation","MTH255",1,"coordinates","perpendicular-components",_scene("Real and imaginary parts are perpendicular",objects,6),
		["The real part moves three units to the right. The imaginary part moves four units up, so this arrow represents three plus four j.", "The arrow has length five because the two parts are perpendicular. Its direction can change without changing that length.", "Multiplying by j turns the arrow ninety degrees. The result is four units left on the real axis and three units up on the imaginary axis."],
		[["illustration.initial_horizontal","illustration.initial_vertical"],["illustration.complex_vector","illustration.constant_length"],["illustration.ending_value","illustration.complex_vector"]],[0.0,2.5,4.5])

static func digital_logic() -> Dictionary:
	var objects: Array = [
		{"id":"gate_lambda","type":"component","symbol":"and","x":260,"y":205,"width":160,"height":125,"color":BLUE},
		_line("input_a_trace",110,245,150,0,GREEN),_line("input_b_trace",110,290,150,0,AMBER),_line("output_trace",420,267.5,125,0,PURPLE),
		_label("a_caption","A",70,250,GREEN),_label("b_caption","B",70,295,AMBER),_label("output_caption","Q",565,275,PURPLE),
		_value("a_state","logic_a","",145,225,GREEN,0),_value("b_state","logic_b","",145,330,AMBER,0),_value("q_state","logic_q","",465,240,PURPLE,0),
		{"id":"truth_values","type":"table","x":650,"y":120,"width":250,"height":230,"font":26,"cells":[["A","B","Q"],["0","0","0"],["0","1","0"],["1","0","0"],["1","1","1"]],"color":BLUE},
		_label("rule_caption","AND: output is 1 only when BOTH inputs are 1",100,425),
		_label("state_caption","Inputs and output use the same simulated state",100,480,BLUE,25)
	]
	objects[1].bindings={"alpha":".25+.75*logic_a"};objects[2].bindings={"alpha":".25+.75*logic_b"};objects[3].bindings={"alpha":".25+.75*logic_q"}
	var measurements: Array=[{"id":"logic_seconds","type":"elapsed","start":0,"end":3.99,"unit":"s"},{"id":"logic_a","type":"derived","expression":"fmod(floorf(logic_seconds/2),2)","unit":""},{"id":"logic_b","type":"derived","expression":"fmod(floorf(logic_seconds),2)","unit":""},{"id":"logic_q","type":"derived","expression":"logic_a*logic_b","unit":""}]
	return _pack("digital_and_truth_table","DGS266",3,"truth","applying-the-rule",_scene("Check every input combination",objects,5,{},measurements),
		["An AND gate gives one only when both inputs are one. Start with both inputs at zero; the output is zero.", "Changing just one input to one is not enough. These middle two rows still give an output of zero.", "Now both inputs are one, and the output becomes one. The four-row table checks every possible pair of input states."],
		[["illustration.gate_lambda","illustration.q_state"],["illustration.a_state","illustration.b_state"],["illustration.truth_values","illustration.q_state"]],[0.25,1.25,3.25])
