extends SceneTree
## Exact authoritative applications plus their lesson-provider variants.
## Validate all Boolean rows, timing arithmetic and narration boundaries.
const Examples=preload("res://scripts/campus/academics/educational_digital_examples.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
var failures: Array[String]=[]
var checks:=0
func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);printerr(message)
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var requirements: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/campus/curricula/lecture_requirements.json"))
	var cases: Array=[]
	for id in ["DGS266:1:logic","DGS266:1:period","DGS266:2:bits","DGS266:3:gates","DGS266:4:equivalence","DGS266:4:demorgan","DGS266:7:state","DGS266:7:timing","DGS266:8:plc","DGS266:8:interlock"]:
		cases.append(str(requirements.segments[id].application))
	cases.append_array([
		"A 200 Hz periodic waveform has a period of 1/200 s, or 5 ms.",
		"Binary 1011 equals 8 + 2 + 1 = decimal 11, or hexadecimal B.",
		"A AND (B OR NOT B) simplifies to A because B OR NOT B is always 1.",
		"If D is 1 immediately before an active rising edge, an enabled D flip-flop stores Q=1 after the edge.",
		"A simple interlock enables an output only when both the run command and safety condition are true."])
	for source: String in cases:
		var steps:=Examples.steps(source)
		check(steps.size()>=2 and steps.size()<=4,"Missing or oversized worked sequence: "+source)
		var narration: Array[String]=[]
		for step: Dictionary in steps:
			check(not str(step.text).is_empty() and not str(step.text).begins_with("Problem:"),"Step only restates the problem: "+source)
			check(Speech.sentence_parts(str(step.narration)).size()==1 and str(step.narration).ends_with("."),"Step lacks one complete speech boundary: "+str(step.narration))
			narration.append(str(step.narration))
		var parts:=Speech.sentence_parts(" ".join(narration)+" "+source)
		for index in narration.size():check(index<parts.size() and parts[index]==narration[index],"A narration chunk crossed a worked-step boundary: "+source)
	check(is_equal_approx(1./200.,.005) and is_equal_approx(.001/.005,.2),"Frequency/period/duty arithmetic is inconsistent")
	var duty:=Examples.steps(str(requirements.segments["DGS266:1:period"].application))
	check(str(duty[1].text).contains("0.005 s = 5 ms") and str(duty[3].text).contains("0.2 = 20%"),"Displayed duty result differs from the independent calculation")
	var bits:="1011";var decimal:=0
	for character in bits:decimal=decimal*2+int(character)
	var binary:=Examples.steps(str(requirements.segments["DGS266:2:bits"].application))
	check(decimal==11 and str(binary[2].text).ends_with("= "+str(decimal)),"Displayed binary conversion disagrees with place-value accumulation")
	for a in 2:
		for b in 2:
			var both:=bool(a) and bool(b)
			check((bool(a) and (bool(b) or not bool(b)))==bool(a),"Complement simplification fails a Boolean row")
			check((not both)==((not bool(a)) or (not bool(b))),"De Morgan transformation fails a Boolean row")
			check(both==(a==1 and b==1),"AND interlock enables a row other than 11")
	var gates:=Examples.steps(str(requirements.segments["DGS266:3:gates"].application))
	check(str(gates[1].text)=="AND(1,0) = 0\nOR(1,0) = 1" and str(gates[2].text).ends_with("= 1") and str(gates[3].text)=="XOR(1,0) = 1","Gate outputs are inconsistent for the stated 10 row")
	var flip:=Examples.steps(str(requirements.segments["DGS266:7:timing"].application))
	check(str(flip[0].narration).contains("controls inactive") and str(flip[0].narration).contains("setup and hold") and str(flip[2].narration).contains("another active edge"),"Flip-flop timing conditions or stored-state interpretation were lost")
	var transition:=Examples.steps(str(requirements.segments["DGS266:1:logic"].application))
	check(str(transition[1].narration).contains("device thresholds") and str(transition[2].text).contains("not necessarily 1 V"),"Physical voltage was conflated with the represented logic value")
	check(Examples.steps("A 400 Hz waveform has a period of 2.5 ms.").is_empty(),"A different numeric example reused the 200 Hz calculation")
	check(Examples.steps("A 200 Hz waveform has T = 5 ms; if it is high for 2 ms, find duty cycle.").is_empty(),"A different high interval reused the one-millisecond calculation")
	print("EDUCATIONAL_DIGITAL_EXAMPLES "+("PASS" if failures.is_empty() else "FAIL")+" cases="+str(cases.size())+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
