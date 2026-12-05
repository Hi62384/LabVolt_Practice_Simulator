extends SceneTree
## Genuine alternative primitive compositions through the strict production
## compiler, including adversarial science checks. No provider or template use.
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Plan=preload("res://scripts/campus/academics/educational_presentation_plan.gd")
const Generation=preload("res://scripts/campus/academics/presentation_generation.gd")
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:run.call_deferred()
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error(message)

func fixture(title: String,objects: Array,roles: Dictionary,narrations: Array) -> Dictionary:
	var beats: Array=[]
	for index in narrations.size():beats.append({"id":"beat"+str(index),"narration":narrations[index],"stage":0,"focus_ids":["scene."+str(objects[index].id)],"reveal_ids":["scene"] if index==0 else [],"animation_commands":[{"target":"scene","command":{"op":"play"}}] if index==0 else []})
	return {"stage":{"generated_presentation":true,"presentation_session_id":"alternative-scientific-composition","trusted_facts":[{"id":"required","kind":"concept","title":title,"text":title}]},"item":{"concept_ids":["required"],"method":"explain","narration":" ".join(narrations),"slide":{"title":title,"elements":[{"id":"scene","kind":"animation","stage":0,"scene":{"version":1,"title":title,"duration":4,"objects":objects}}],"beats":beats,"semantic_roles":roles}}}

func build(value: Dictionary) -> Dictionary:return Slides.build(value.stage,value.item)

func verify_semantic_authoring() -> void:
	var fact: Dictionary={"id":"fact","title":"A comparison of counts","kind":"concept","text":"Case A has two objects; case B has four objects."}
	var stage: Dictionary={"generated_presentation":true,"presentation_session_id":"semantic-tool-test","trusted_facts":[fact]}
	var item: Dictionary={"method":"explain","concept_ids":["fact"],"narration":"Case A contains two objects and case B contains four.","slide":{"title":"Compare counts","elements":[{"id":"data","kind":"table","cells":[["Case","Count"],["A","2"],["B","4"]]}],"beats":[{"id":"show","narration":"Case A contains two objects and case B contains four.","reveal_ids":["data"],"focus_ids":["data.cells"]}]}}
	var result: Dictionary=Slides.build(stage,item)
	check(result.get("ok",false),"Standalone comparison table did not compile: "+str(result.get("errors",[])))
	if result.get("ok",false):check(result.elements[0].scene.objects[0].cells==item.slide.elements[0].cells,"Table compilation changed supplied cell data.")
	var broken: Dictionary=item.duplicate(true)
	broken.slide.elements[0].cells=[["Case","Count"],["A","2+2=5"]]
	check(not Slides.build(stage,broken).get("ok",false),"Incorrect arithmetic inside a table passed review.")
	broken=item.duplicate(true)
	broken.slide.elements[0].cells=[["Case","Count"],["A"]]
	check(not Slides.build(stage,broken).get("ok",false),"Ragged high-level table silently invented cells.")
	fact.title="Signal reversal";fact.text="The signal changes between positive and negative values."
	item.narration="Trace the sinusoid as its value changes sign."
	item.slide={"title":"Signal reversal","elements":[{"id":"signal","kind":"plot","plot":{"function":"sin(u)","x_range":[0.,6.28],"y_range":[-1.2,1.2],"x_label":"time (s)","y_label":"relative signal","trace_seconds":4.}}],"beats":[{"id":"show","narration":item.narration,"reveal_ids":["signal"],"focus_ids":["signal.curve"]}]}
	result=Slides.build(stage,item)
	check(result.get("ok",false),"Semantic plot failed dynamic presentation validation: "+str(result.get("errors",[])))
	if result.get("ok",false):
		check(result.elements[0].scene.objects[0].function=="sin(u)" and result.generation_validation.meaningful_commands>0,"Plot compiler changed the function or lost narration-synchronized motion.")
	broken=item.duplicate(true);broken.slide.elements[0].plot.trace_seconds=0.
	check(not Slides.build(stage,broken).get("ok",false),"Stationary plot was accepted for actual changing behavior.")
	broken=item.duplicate(true);broken.slide.elements[0].plot.x_range=[5.,0.]
	check(not Slides.build(stage,broken).get("ok",false),"Reversed plot range was accepted.")
	fact.title="Solving an equation";fact.kind="example";fact.text="For 2x + 3 = 7, subtract 3 to get 2x = 4, then divide by 2 to get x = 2."
	var lines: Array[String]=["Start with two x plus three equals seven.","Subtract three from both sides to isolate two x.","Divide both sides by two, leaving x equal to two."]
	item.method="work_example";item.narration=" ".join(lines)
	item.slide={"title":"Solving an equation","elements":[{"id":"given","kind":"equation","stage":0,"text":"2x + 3 = 7"},{"id":"subtract","kind":"equation","stage":1,"text":"2x = 4"},{"id":"result","kind":"equation","stage":2,"text":"x = 2"}],"beats":[]}
	var equation_ids: Array[String]=["given","subtract","result"]
	for index in lines.size():item.slide.beats.append({"id":"step"+str(index),"stage":index,"narration":lines[index],"focus_ids":[equation_ids[index]],"reveal_ids":[equation_ids[index]]})
	result=Slides.build(stage,item)
	check(result.get("ok",false) and result.get("generation_validation",{}).get("equation_progress",0)==3,"Valid staged algebra incorrectly required decorative geometry: "+str(result.get("errors",[])))
	broken=item.duplicate(true)
	for element: Dictionary in broken.slide.elements:element.text="x = 2"
	check(not Slides.build(stage,broken).get("ok",false),"Repeated final answers were accepted as progressive reasoning.")
	broken=item.duplicate(true);broken.slide.elements[1].text="7 - 3 = 5"
	check(not Slides.build(stage,broken).get("ok",false),"False numerical equality escaped staged equation validation.")
	# A valid worked calculation can start with actual given values in a
	# table and then reveal a single correct equation. A made-up title and
	# simultaneous table/answer are not separate instructional steps.
	fact.title="Calculate a total";fact.text="Four groups of three objects contain 4 × 3 = 12 objects."
	item.narration="Each of the four groups contains three objects. Multiply the group count by the size to obtain twelve objects."
	item.slide={"title":"Total objects","elements":[{"id":"givens","kind":"table","stage":0,"cells":[["Quantity","Value"],["Groups","4"],["Objects per group","3"]]},{"id":"total","kind":"equation","stage":1,"text":"4 × 3 = 12"}],"beats":[{"id":"given","stage":0,"narration":"Each of the four groups contains three objects.","focus_ids":["givens.cells"],"reveal_ids":["givens"]},{"id":"calculate","stage":1,"narration":"Multiply the group count by the size to obtain twelve objects.","focus_ids":["total"],"reveal_ids":["total"]}]}
	result=Slides.build(stage,item)
	check(result.get("ok",false),"A concrete visual setup followed by a correct calculation was rejected: "+str(result.get("errors",[])))
	broken=item.duplicate(true)
	broken.slide.elements[0].stage=1
	broken.slide.elements.append({"id":"heading","kind":"text","stage":0,"text":"The problem"})
	broken.slide.beats[0].focus_ids=["heading"];broken.slide.beats[0].reveal_ids=["heading"]
	broken.slide.beats[1].reveal_ids=["givens","total"];broken.slide.beats[1].focus_ids=["givens.cells","total"]
	check(not Slides.build(stage,broken).get("ok",false),"A heading followed by simultaneous givens and answer was accepted as a worked sequence.")

func run() -> void:
	verify_semantic_authoring()
	var wire:={"id":"arbitrary_route","type":"path","points":[[100,260],[850,260]],"color":"82c8dc","stroke":5}
	var marker:={"id":"cross_section","type":"line","x":470,"y":210,"height":100,"width":0,"color":"ffc671","stroke":4}
	var carrier:={"id":"packet","type":"point","radius":12,"color":"46dfc1","follow":{"path":"arbitrary_route","progress":"t/4"}}
	var label:={"id":"quantity","type":"text","text":"I = ΔQ / Δt; 1 A = 1 C/s","x":100,"y":390,"font":32,"width":800,"color":"e2edf4"}
	var current:=fixture("Current and charge flow",[wire,marker,carrier,label],{"wire":"scene.arbitrary_route","counting_point":"scene.cross_section"},["This illustrative charge packet moves along a conductor.","Current measures charge crossing the marked section during an interval."])
	var compiled:=build(current)
	check(compiled.ok,"A path-following charge cannot be rejected merely because it has no tracks or bindings: "+str(compiled.get("errors",[])))
	current.stage.trusted_facts[0].title="Ampere"
	current.stage.trusted_facts[0].text="An ampere is one coulomb per second."
	compiled=build(current)
	check(compiled.ok,"The charge/time equation and units inside a scene must count as visible teaching: "+str(compiled.get("errors",[])))
	var wrong:=current.duplicate(true)
	wrong.item.slide.elements[0].scene.objects[3].text="I = ΔQ / Δt; 2 + 2 = 5"
	check(not build(wrong).ok,"An incorrect numerical equality embedded in a scene must fail.")
	wrong=current.duplicate(true)
	wrong.item.slide.elements[0].scene.objects[3].text="I = ΔQ / Δt; 1 A = 1 C/s; I = 2 V"
	check(not build(wrong).ok,"A wrong electrical unit embedded in the scene must fail.")
	wrong=current.duplicate(true)
	wrong.item.slide.elements[0].scene.objects[2].erase("follow")
	check(not build(wrong).ok,"Static charge with no measured or parameter motion must still fail.")
	var node:=fixture("Electrical node",[wire,{"id":"end_a","type":"circle","x":100,"y":260,"radius":12,"fill":"ffc671"},{"id":"end_b","type":"circle","x":850,"y":260,"radius":12,"fill":"ffc671"},{"id":"meaning","type":"text","text":"Two points on one ideal wire: the same node","x":100,"y":390,"width":800,"font":30,"color":"e2edf4"}],{"wire":"scene.arbitrary_route","point_a":"scene.end_a","point_b":"scene.end_b"},["These two marked points lie on the same ideal conducting wire.","They belong to one electrical node; bending the wire does not create another node."])
	compiled=build(node)
	check(compiled.ok,"A valid single node must not require an unrelated parallel resistor circuit: "+str(compiled.get("errors",[])))
	check(compiled.get("educational_validation",{}).get("families",[])==["node"],"Node validation must be separate from the legacy parallel illustration family.")
	wrong=node.duplicate(true)
	wrong.item.slide.semantic_roles.erase("wire")
	check(not build(wrong).ok,"A node explanation must identify its real conducting geometry.")
	wrong=node.duplicate(true)
	wrong.item.slide.elements[0].scene.objects.remove_at(2)
	wrong.item.slide.semantic_roles.point_b="scene.end_a"
	check(not build(wrong).ok,"Aliasing one point under two roles must not invent two node points.")
	for fact in [
		{"title":"Vector addition","text":"Same-frequency phasors add by their real and imaginary components.","kind":"concept"},
		{"title":"Frequency table","text":"Frequency is the count of each observed value.","kind":"concept"},
		{"title":"Waveform calculation","text":"At 50 Hz the period is 0.020 s.","kind":"example"},
		{"title":"Midline and amplitude","text":"A sinusoid oscillates around a midline D. Its amplitude is the magnitude of vertical scale.","kind":"concept"},
		{"title":"Actual zeros","text":"A zero occurs when the oscillating term cancels the offset.","kind":"concept"}
	]:
		check(not Generation.motion_required(fact),"Static relationship was classified as a time process: "+str(fact.title))
	for fact in [
		{"title":"Rotating reference","text":"A rotating reference supplies the common time dependence.","kind":"concept"},
		{"title":"Signal reversal","text":"The signal changes between positive and negative values.","kind":"concept"},
		{"title":"Charging","text":"The voltage changes over time.","kind":"concept"},
		{"title":"Clock edge","text":"A flip-flop stores the data at a clock edge.","kind":"concept"},
		{"title":"Changing flux linkage","text":"A voltage is induced when the magnetic flux linked by a coil changes.","kind":"concept"}
	]:
		check(Generation.motion_required(fact),"An actual temporal process lost its motion requirement: "+str(fact.title))
	var static_relation:=node.duplicate(true)
	static_relation.stage.trusted_facts[0]={"id":"required","title":"Frequency table","text":"Frequency is the count of each observed value.","kind":"concept"}
	check(build(static_relation).ok,"A fixed geometric relationship was rejected solely for mentioning frequency.")
	var dynamic_relation:=node.duplicate(true)
	dynamic_relation.stage.trusted_facts[0]={"id":"required","title":"Signal reversal","text":"The signal changes between positive and negative values.","kind":"concept"}
	check(not build(dynamic_relation).ok,"A play command on a stationary picture was accepted as motion.")
	print("GENERATED_SEMANTIC_FLEXIBILITY ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," live_ai=false")
	quit(0 if failures.is_empty() else 1)
