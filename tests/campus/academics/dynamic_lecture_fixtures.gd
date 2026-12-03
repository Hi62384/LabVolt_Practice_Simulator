extends RefCounted
## TEST DATA ONLY. A small, explicit subset of the shipped ELM253 W1 source
## exercises Main/HTTP/ENet without claiming whole-week or live-AI coverage.
## Neither this source selection nor these authored presentations is used by play.
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const NAME="elm253-w1-quantities-nodes"
const SCOPE="Seven unchanged ELM253 Week 1 requirements: five quantities and two nodes concepts. Test-authored presentations, mocked semantic review and synthetic PCM; not complete curriculum, live AI or voice-quality evidence."
const IDS=["objective:ELM253:1:quantities:concept:charge","objective:ELM253:1:quantities:concept:current-and-charge-flow","objective:ELM253:1:quantities:concept:ampere","objective:ELM253:1:quantities:concept:voltage-and-energy","objective:ELM253:1:quantities:concept:resistance","objective:ELM253:1:nodes:concept:electrical-node","objective:ELM253:1:nodes:concept:series-path"]
const GREEN="46dfc1"
const BLUE="82c8dc"
const AMBER="ffc671"

static func original_source() -> Dictionary:
	return Sources.build({"course_id":"ELM253","kind":"lecture","week":1,"title":"ELM253 Week 1"},{"course_id":"ELM253","kind":"lecture","week":1,"difficulty":0})

static func subset(original: Dictionary) -> Dictionary:
	var source:=original.duplicate(true)
	source.facts=original.get("facts",[]).filter(func(fact):return str(fact.id) in IDS).duplicate(true)
	source.objectives=[]
	var established: Array=[]
	for full: Dictionary in original.get("objectives",[]):
		var facts: Array=source.facts.filter(func(fact):return str(full.id) in fact.get("objective_ids",[]))
		if facts.is_empty():continue
		var objective:=full.duplicate(true)
		objective.fact_ids=facts.map(func(fact):return str(fact.id))
		objective.required_concepts=objective.fact_ids.duplicate()
		objective.concept_requirements=facts.duplicate(true)
		objective.technical_terms=facts.map(func(fact):return str(fact.title))
		objective.conceptual_explanations=facts.map(func(fact):return str(fact.text))
		objective.formula_derivations=[];objective.worked_examples=[];objective.misconceptions=[]
		objective.previously_established_concept_ids=established.duplicate()
		established.append_array(objective.fact_ids)
		source.objectives.append(objective)
	source.fixture_scope=SCOPE
	source.source_version=JSON.stringify({"original":original.source_version,"test_subset":NAME,"facts":source.facts,"objectives":source.objectives},"",true).sha256_text()
	return source

static func label(id: String,value: String,x: float,y: float,color: String=BLUE) -> Dictionary:
	return {"id":id,"type":"text","text":value,"x":x,"y":y,"width":800,"font":28,"color":color}

static func line(id: String,x: float,y: float,w: float,h: float,color: String=BLUE) -> Dictionary:
	return {"id":id,"type":"line","x":x,"y":y,"width":w,"height":h,"stroke":4,"color":color}

static func value(id: String,expression: String,unit: String,x: float,y: float) -> Dictionary:
	return {"id":id,"type":"value","bindings":{"value":expression},"unit":unit,"precision":1,"x":x,"y":y,"width":350,"font":34,"color":GREEN}

static func scene(title: String,objects: Array,parameters: Dictionary={}) -> Dictionary:
	return {"version":1,"title":title,"subtitle":"Explicit deterministic network verification fixture","duration":30.0,"loop":false,"parameters":parameters,"objects":objects}

static func pack(id: String,title: String,objects: Array,narrations: Array,focus: Array,parameters: Dictionary={},commands: Dictionary={},roles: Dictionary={},extras: Array=[]) -> Dictionary:
	var elements: Array=[{"id":"illustration","kind":"animation","stage":0,"scene":scene(title,objects,parameters)}]
	elements.append_array(extras)
	var beats: Array=[]
	for index in narrations.size():
		var operations: Array=commands.get(index,[]).duplicate(true)
		if index==0:operations.push_front({"target":"illustration","command":{"op":"play"}})
		beats.append({"id":"beat_"+str(index),"narration":narrations[index],"stage":0,"focus_ids":focus[index],"reveal_ids":elements.map(func(element):return str(element.id)) if index==0 else [],"animation_commands":operations,"inspection_ms":0})
	return {"id":id.get_slice(":",5),"method":"brief_explanation","purpose":"Explain the supplied meaning and relationships of "+title.to_lower()+" using coordinated visible evidence.","concept_ids":[id],"depends_on":[],"narration":" ".join(narrations),"slide":{"title":title,"prepared_direct":true,"layout":"auto","elements":elements,"beats":beats,"semantic_roles":roles}}

static func charge() -> Dictionary:
	var objects: Array=[{"id":"conductor","type":"rectangle","x":90,"y":210,"width":760,"height":140,"fill":"163c46","color":BLUE},
		{"id":"protons","type":"particles","points":[[150,245],[790,245]],"count":7,"motion":"flow","rate":0,"radius":10,"color":AMBER},
		{"id":"electrons","type":"particles","points":[[150,315],[790,315]],"count":7,"motion":"flow","rate":0.18,"radius":9,"color":GREEN},
		label("positive","Positive protons",110,170,AMBER),label("negative","Negative mobile electrons",110,405,GREEN),label("unit","Charge is measured in coulombs (C)",110,465)]
	return pack(IDS[0],"Charge in a metal",objects,["Electric charge is a property of particles. Electrons carry negative charge and protons carry positive charge.","In a metal, some electrons can move through the material. Charge is measured in coulombs and is moved around a circuit rather than used up."],[["illustration.protons","illustration.electrons"],["illustration.conductor","illustration.electrons"]])

static func current() -> Dictionary:
	var objects: Array=[{"id":"conductor","type":"path","points":[[100,270],[850,270]],"color":BLUE,"stroke":5},
		{"id":"packets","type":"particles","points":[[100,270],[850,270]],"count":8,"motion":"flow","rate":0.2,"radius":10,"color":GREEN},
		line("section",480,210,0,120,AMBER),label("count","Count charge crossing this section",190,160,AMBER),label("meaning","Current is charge per second",220,405),label("difference","It is not one electron's speed",220,465)]
	return pack(IDS[1],"Current counts moving charge",objects,["Imagine drawing a line across a wire and counting how much charge crosses it each second. That rate is current, not the speed of an individual electron.","A closed conducting path allows charge to circulate. The source supplies energy while charge moves through the complete path."],[["illustration.section","illustration.packets"],["illustration.conductor","illustration.packets"]],{}, {},{"wire":"illustration.conductor","counting_point":"illustration.section"})

static func ampere() -> Dictionary:
	var objects: Array=[{"id":"conductor","type":"path","points":[[110,210],[840,210]],"color":BLUE,"stroke":5},
		{"id":"packets","type":"particles","points":[[110,210],[840,210]],"count":10,"motion":"flow","rate":0.1,"radius":8,"color":GREEN},line("section",475,150,0,120,AMBER),
		label("interval","Elapsed interval",85,330),value("seconds","t","s",85,390),label("amount","Charge at 1 coulomb per second",405,330),value("coulombs","t","C",405,390)]
	var extras: Array=[{"id":"relationship","kind":"equation","stage":0,"text":"I = ΔQ / Δt\n1 A = 1 C/s"}]
	return pack(IDS[2],"One ampere means one coulomb per second",objects,["One ampere means one coulomb passes a point each second. The charge counter and elapsed time rise together in this one ampere illustration.","Average current is the charge transferred divided by the stated time interval. Current is in amperes, charge in coulombs and time in seconds."],[["illustration.section","illustration.coulombs"],["relationship","illustration.seconds"]],{}, {},{"wire":"illustration.conductor","counting_point":"illustration.section"},extras)

static func voltage() -> Dictionary:
	var objects: Array=[{"id":"terminal_a","type":"circle","x":240,"y":270,"radius":24,"fill":AMBER,"color":AMBER},{"id":"terminal_b","type":"circle","x":720,"y":270,"radius":24,"fill":BLUE,"color":BLUE},line("comparison",275,270,410,0),
		label("name_a","A: 2 J per coulomb",110,185,AMBER),label("name_b","B: 0 J per coulomb",575,185),label("reading","Voltage between the selected reference points",110,390),value("difference","2*order","V",365,455)]
	return pack(IDS[3],"Voltage compares two reference points",objects,["Current tells us how much charge moves each second. Voltage tells us how much electrical energy is transferred per coulomb between two points.","A one volt difference means one joule per coulomb. Reversing the order of the two reference points reverses the voltage sign."],[["illustration.terminal_a","illustration.terminal_b"],["illustration.difference","illustration.terminal_b"]],{"order":[1,-1,1]},{1:[{"target":"illustration","command":{"op":"parameter","id":"order","value":-1}}]},{"point_a":"illustration.terminal_a","point_b":"illustration.terminal_b"})

static func resistance() -> Dictionary:
	var objects: Array=[line("lead_left",100,255,240,0),{"id":"load","type":"component","symbol":"resistor","x":340,"y":215,"width":250,"height":80,"color":AMBER},line("lead_right",590,255,250,0),
		label("setting","Resistance",85,365),value("ohms","resistance","Ω",85,425),label("supply","At 6 volts, current is",430,365),value("amps","6/resistance","A",430,425),label("heat","Electrical energy becomes heat in the resistor",100,490,AMBER)]
	return pack(IDS[4],"Resistance relates voltage and current",objects,["Resistance describes the voltage needed for a given current through an ohmic component. It is measured in ohms.","Increasing resistance at the same voltage reduces the current. An ordinary resistor transfers electrical energy into heat."],[["illustration.load","illustration.ohms"],["illustration.amps","illustration.load"]],{"resistance":[3,1,12]},{1:[{"target":"illustration","command":{"op":"parameter","id":"resistance","value":6}}]},{"resistor":"illustration.load"})

static func topology(id: String,title: String,parallel: bool,narrations: Array) -> Dictionary:
	var branches: Array=[{"parts":[{"kind":"battery","label":"6 V"}]}]
	if parallel:
		branches.append({"parts":[{"kind":"resistor","label":"R1"}],"current":"I1"})
		branches.append({"parts":[{"kind":"resistor","label":"R2"}],"current":"I2"})
	else:branches.append({"parts":[{"kind":"resistor","label":"R1"},{"kind":"resistor","label":"R2"}],"nodes":["C"],"current":"I"})
	var beats: Array=[]
	for index in narrations.size():beats.append({"id":"beat_"+str(index),"narration":narrations[index],"stage":0,"focus_ids":["network"],"reveal_ids":["network"] if index==0 else [],"inspection_ms":0})
	return {"id":id.get_slice(":",5),"method":"detailed_explanation","purpose":"Trace actual electrical nodes and current paths in the supplied circuit.","concept_ids":[id],"depends_on":[],"narration":" ".join(narrations),"slide":{"title":title,"prepared_direct":true,"layout":"auto","elements":[{"id":"network","kind":"diagram","stage":0,"command":{"circuit":{"terminals":["A","B"],"branches":branches}}}],"beats":beats}}

static func items() -> Dictionary:
	var result: Dictionary={}
	for item in [charge(),current(),ampere(),voltage(),resistance(),topology(IDS[5],"One wire joins one electrical node",true,["Points joined by ideal wire form one electrical node. Every point along that node shares the same electrical potential.","Follow the wire at terminal A to both resistors. Bending or stretching the drawing does not create another electrical node."]),topology(IDS[6],"An unbranched path shares one current",false,["The two resistors here lie in a single unbranched path. The same current passes through both components.","Charge has nowhere else to go at their joining node. A bend in the wire changes the drawing but creates no extra current path."])]:result[str(item.concept_ids[0])]=item
	return result
