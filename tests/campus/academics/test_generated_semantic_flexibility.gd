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

func run() -> void:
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
		{"title":"Waveform calculation","text":"At 50 Hz the period is 0.020 s.","kind":"example"}
	]:
		check(not Generation.motion_required(fact),"Static relationship was classified as a time process: "+str(fact.title))
	for fact in [
		{"title":"Rotating reference","text":"A rotating reference supplies the common time dependence.","kind":"concept"},
		{"title":"Signal reversal","text":"The signal changes between positive and negative values.","kind":"concept"},
		{"title":"Charging","text":"The voltage changes over time.","kind":"concept"}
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
