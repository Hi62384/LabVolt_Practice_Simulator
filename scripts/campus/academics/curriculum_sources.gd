extends RefCounted
## Permanent educational requirements. Generated curricula may arrange these
## facts, but cannot replace, weaken or invent the authority behind them.
const VERSION := 11
const ObjectiveSource=preload("res://scripts/campus/academics/curriculum_objective_source.gd")
const TeachingAnchors=preload("res://scripts/campus/academics/curriculum_teaching_anchors.gd")
const MAX_FACTS := 128
const MAX_SOURCE_BYTES := 96000
static var additional_topics: Dictionary={}
const FOUNDATIONS := {
	"voltage":{"terms":["voltage","voltmeter"],"text":"Voltage is the difference in electrical energy per unit charge between two points. We measure it in volts (V), so a voltage measurement always needs two connection points.","requires":[],"first":{"ETY155":1}},
	"current":{"terms":["current","ammeter"],"text":"Electric current tells us how much charge passes a point each second. Its unit is the ampere (A). Conventional current direction follows positive charge; a negative measured value means the chosen reference direction is opposite.","requires":[],"first":{"ETY155":1}},
	"resistance":{"terms":["resistance","resistor","ohm"],"text":"A resistor limits current and transfers electrical energy into heat. Resistance is measured in ohms (Ω). For an ohmic resistor at constant temperature, doubling the voltage doubles its current.","requires":["voltage","current"],"first":{"ETY155":1}},
	"frequency":{"terms":["frequency","period","sinusoid","waveform"],"text":"One cycle is one complete repeat of a waveform. Period T is the time for one cycle in seconds. Frequency f counts cycles per second in hertz, so f = 1/T.","requires":[],"first":{"ELM253":2,"DGS266":1,"MTH147":9,"MTH255":6}},
	"phase":{"terms":["phase","phasor"],"text":"Phase describes where a repeating wave is in its cycle relative to a chosen reference. A phase difference is an angle, not a voltage. State whether the angle uses degrees or radians and which waveform is the reference.","requires":["frequency"],"first":{"ELM253":2,"MTH255":1}},
	"capacitor":{"terms":["capacitor","capacitance","capacitive"],"text":"A capacitor has conducting surfaces separated by insulation and stores energy in an electric field. Capacitance C tells us the separated charge stored per volt and is measured in farads (F). Moving charge onto or away from its surfaces changes its voltage; a finite current takes time to do that in the ideal model.","requires":["voltage","current"],"first":{"ELM253":3}},
	"inductor":{"terms":["inductor","inductance","inductive"],"text":"An inductor stores energy in a magnetic field produced by current. Inductance L is measured in henrys (H). Changing its current induces a voltage, so ideal inductor current cannot jump instantly under a finite voltage.","requires":["voltage","current"],"first":{"ELM253":3}},
	"reactance":{"terms":["reactance","xc","xl"],"text":"Reactance describes the opposition associated with energy storage in AC, measured in ohms. It depends on frequency: an inductor has greater reactance at higher frequency, while a capacitor has less.","requires":["frequency","capacitor","inductor"],"first":{"ELM253":3,"MTH255":2}},
	"impedance":{"terms":["impedance"],"text":"Impedance combines resistance and signed reactance into one complex ratio of AC voltage to current. Its real part is resistance, and its imaginary part describes reactive behavior. Keep both magnitude and phase when combining impedances.","requires":["resistance","reactance","phase","complex"],"first":{"ELM253":3,"MTH255":2}},
	"power":{"terms":["power","watt","efficiency","energy"],"text":"Power is the rate of energy transfer. One watt is one joule per second. Efficiency compares useful output power or energy with input using the same kind of quantity; the ratio is dimensionless.","requires":["voltage","current"],"first":{"ETY155":7,"ELM253":3}},
	"node":{"terms":["node","parallel","breadboard"],"text":"A circuit node is a set of points joined by ideal wire, so they have the same electrical potential. Components are in parallel only when their two ends connect to the same two nodes.","requires":["voltage"],"first":{"ETY155":1,"ELM253":1}},
	"logic":{"terms":["digital","logic","binary","boolean"],"text":"Digital logic represents values with discrete states, commonly 0 and 1. These labels stand for allowed voltage ranges in a circuit. A truth table lists the output for every allowed input combination.","requires":[],"first":{"DGS266":1}},
	"exponent":{"terms":["exponent","power of","powers","scientific","engineering notation"],"text":"An exponent says how many times a base is multiplied by itself for a positive whole-number exponent. Zero, negative and fractional exponents extend that pattern with stated domain rules. A power-of-ten scale changes the written number, not the measured quantity.","requires":[],"first":{"MTH147":1}},
	"equation":{"terms":["equation","equality","rearrang","quadratic"],"text":"An equation says two expressions have the same value. A solution makes that statement true. Apply the same allowed operation to both sides and check restrictions, because operations such as squaring can introduce extra candidates.","requires":[],"first":{"MTH147":3}},
	"polynomial":{"terms":["polynomial","factor","binomial"],"text":"A polynomial combines terms using addition or subtraction and nonnegative whole-number powers of variables. Factoring rewrites an expression as a product; expanding multiplies the product back out so we can check equivalence.","requires":["exponent"],"first":{"MTH147":2}},
	"fraction":{"terms":["fraction","denominator","rational"],"text":"A fraction represents division. Its denominator cannot be zero. Cancel common factors of a product, not separate terms joined by addition; keep exclusions from the original expression even after simplifying.","requires":[],"first":{"MTH147":6}},
	"trigonometry":{"terms":["trigon","sine","cosine","triangle","sin("],"text":"For an acute angle in a right triangle, sine compares the opposite side with the hypotenuse and cosine compares the adjacent side with the hypotenuse. The unit circle extends these functions to other angles and explains their signs.","requires":[],"first":{"MTH147":8}},
	"complex":{"terms":["complex","imaginary","rectangular","polar"],"text":"A complex number a + jb has a real coordinate a and an imaginary coordinate b, where j² = −1. It can be drawn as one point or vector on a plane. Its magnitude is a nonnegative distance and its argument is an angle.","requires":[],"first":{"ELM253":2,"MTH255":1}},
	"quadratic":{"terms":["quadratic","discriminant","parabola"],"text":"A quadratic equation contains a nonzero squared term and can be written ax² + bx + c = 0 with a ≠ 0. Finding its roots means finding the x values that make the expression zero. Check the requested real or complex domain.","requires":["equation","polynomial"],"first":{"MTH255":3}},
	"logarithm":{"terms":["logarithm","log(","ln("],"text":"A logarithm answers an exponent question: log_b(x) is the power to which b must be raised to give x. For real logarithms, x must be positive, b must be positive, and b cannot equal 1.","requires":["exponent"],"first":{"MTH255":7}},
	"statistics":{"terms":["mean","median","variance","standard deviation","statistics"],"text":"Statistics describes variation in a set of data. A measure of center describes a typical location; a measure of spread describes how far observations vary. State whether the data are a whole population or a sample before choosing a variance formula.","requires":[],"first":{"MTH255":9}},
	"probability":{"terms":["probability","outcome","sample space"],"text":"Probability measures how likely an event is, from 0 to 1. The sample space lists possible outcomes; an event is a set of outcomes. Counting favorable outcomes divided by all outcomes works only when those outcomes are equally likely.","requires":[],"first":{"MTH255":10}}
}
const ENTRY := {
	"ELM253":["voltage","current","resistance","power","equation","exponent"],
	"MTH255":["equation","polynomial","fraction","exponent","trigonometry","voltage","current","resistance","capacitor","inductor","frequency"],
	"DGS266":["voltage","current","resistance"],"MTH147":[],"ETY155":[]
}
const DEPTH := {
	"concept":["plain_language_definition","meaning_and_purpose","technical_terms"],
	"formula":["variable_meanings","units_and_domain","relationship_and_origin"],
	"example":["givens_and_unknown","reason_for_each_operation","check_result_and_units"],
	"application":["connect_to_principle","explain_observation"],
	"procedure":["connect_to_principle","safe_practical_sequence"],
	"misconception":["identify_error","explain_correction"]
}
## Formula explanations are permanent scientific content, not per-class AI
## requests. These anchors make variables, units, assumptions and mathematical
## origins actual coverage requirements rather than optional prompt advice.
const FORMULA_SUPPORT := [
	{"matches":["v=ir","i=v/r"],"text":"Ohm's law V = IR describes an ohmic component at constant temperature. V is the voltage across it in volts, I is its current in amperes and R is resistance in ohms. Resistance is the voltage-to-current ratio, so rearranging that ratio gives V = IR; convert prefixes before substitution."},
	{"matches":["p=vi","p=i²r","p=v²/r"],"text":"For a DC resistor, P = VI gives power in watts from voltage V in volts and current I in amperes. Voltage is energy per charge and current is charge per time; multiplying cancels charge and gives energy per time. Substituting V = IR gives P = I²R or P = V²/R for an ohmic resistor."},
	{"matches":["e=pt","energy=pt"],"text":"For constant power, E = Pt gives energy E in joules from power P in watts and elapsed time t in seconds. A watt is a joule per second, so multiplying by seconds gives joules. If power changes, add the energy delivered during the separate time intervals."},
	{"matches":["xl=2","ωl","omega*l"],"text":"Inductive reactance is XL = 2πfL. XL is measured in ohms, frequency f in hertz and inductance L in henrys. The ideal relationship v = L di/dt says voltage follows the rate of change of current; differentiating a sinusoid multiplies its amplitude by angular frequency 2πf and shifts its phase by a quarter-cycle."},
	{"matches":["xc=1/","xc=1÷"],"text":"Capacitive reactance magnitude is XC = 1/(2πfC), with XC in ohms, frequency f in hertz and capacitance C in farads. From the ideal capacitor relationship i = C dv/dt, a sinusoidal voltage produces a current amplitude 2πfC times the voltage amplitude. Dividing voltage amplitude by current amplitude gives the reactance magnitude; capacitor current leads voltage by a quarter-cycle."},
	{"matches":["vrms","vpk","vpeak"],"text":"An RMS value is the square root of the mean of the squared instantaneous values. For a sinusoidal voltage only, Vrms = Vpeak/√2 because the mean of the squared sine over a complete cycle is one half. Other waveforms can have a different peak-to-RMS ratio."},
	{"matches":["z=r+j","|z|=","sqrt(r*r"],"text":"For Z = R + jX, resistance R and signed reactance X are in ohms. The impedance magnitude |Z| = √(R² + X²) follows from the distance formula for perpendicular real and imaginary coordinates. Use atan2(X,R) for the angle so its quadrant is preserved; capacitive reactance contributes a negative imaginary part."},
	{"matches":["pf=","powerfactor"],"text":"Power factor is the ratio of real power P in watts to apparent power |S| in volt-amperes. With sinusoidal voltage and current, PF = cos(φ), where φ is their phase difference. Real power is the time average of v(t)i(t); the in-phase part contributes real power while the ideal reactive part returns stored energy."},
	{"matches":["√3vlil","sqrt(3)vlil","sqrt(3)*"],"text":"For a balanced three-phase sinusoidal load, |S| = √3 VL IL, where VL is line-to-line RMS voltage and IL is RMS line current. In wye, Vphase = VL/√3 and Iphase = IL; adding the three equal phase powers gives the line formula. This shortcut does not apply to an arbitrary unbalanced load."},
	{"matches":["np/ns","vp/vs","a²r","a^2"],"text":"For an ideal transformer, a = Np/Ns = Vp/Vs uses primary and secondary turn counts and RMS voltages. Each turn links the same changing flux, giving the voltage ratio. Ideal input and output powers are equal, so Ip = Is/a and a secondary resistance R is seen at the primary as a²R. Frequency does not change."},
	{"matches":["ns=120","120*f","s=(ns"],"text":"Motor synchronous speed ns = 120f/p is in revolutions per minute when supply frequency f is in hertz and p is the number of poles. A pole pair requires one electrical cycle per mechanical turn, giving 60f/(p/2). Slip s = (ns − nr)/ns compares rotor speed nr with the rotating field; use rotor speed for mechanical shaft power."},
	{"matches":["nδφ","n∆φ","nΔφ","inducedemf"],"text":"Faraday's law relates induced voltage to changing magnetic flux: e = −N dΦ/dt, or its average over an interval is −N ΔΦ/Δt. N is turn count, Φ is flux in webers and time is in seconds. The minus sign expresses Lenz's law: the induced effect opposes the change that produced it."},
	{"matches":["quadraticformula","discriminant","b²−4ac","b²-4ac"],"text":"Completing the square in ax² + bx + c = 0 with a ≠ 0 gives x = (−b ± √(b² − 4ac))/(2a). The letters a, b and c are fixed coefficients and x is the unknown. The discriminant b² − 4ac determines two distinct real roots, one repeated real root, or nonreal roots; check which number system the question allows."},
	{"matches":["sin²","sin^2","cos²","cos^2"],"text":"On the unit circle, cosine and sine are the horizontal and vertical coordinates of a point one unit from the origin. The distance formula therefore gives cos²θ + sin²θ = 1. Dividing an identity by a trigonometric expression is valid only where that divisor is not zero."},
	{"matches":["c(n,k)","binomial","pascal"],"text":"The coefficient C(n,k) = n!/[k!(n−k)!] counts the ways to choose k positions from n. In (A+B)^n, choosing B in exactly k factors produces A^(n−k)B^k, explaining the binomial coefficient. The term position is k+1, and factorial notation n! means the product of positive integers through n, with 0! = 1."},
	{"matches":["cramer","det(a)"],"text":"Cramer's rule x_i = det(A_i)/det(A) applies when the coefficient matrix A has a nonzero determinant. Matrix A_i replaces the column for unknown x_i with the right-hand-side values. A zero determinant makes this division unavailable and does not alone tell whether the system has no solutions or infinitely many."},
	{"matches":["ln(","log_b","logarithm"],"text":"Logarithms invert exponentials: log_b(x) = y means b^y = x. The product rule comes from b^u b^v = b^(u+v), so log_b(xy) = log_b(x)+log_b(y) for positive x and y. The base must be positive and different from one. The natural logarithm ln uses base e."},
	{"matches":["variance","standarddeviation"],"text":"Variance averages squared deviations from the mean, and standard deviation is its nonnegative square root, returning to the original data unit. Population variance divides by N observations; the usual unbiased sample-variance estimate divides by n−1 because estimating the sample mean uses one independent constraint."},
	{"courses":["MTH255"],"weeks":[10],"matches":["independent","conditionalprobability","p(a|b)"],"text":"Conditional probability P(A|B) restricts attention to outcomes where B occurs, so P(A|B) = P(A∩B)/P(B) when P(B) is positive. Independence means learning B does not change A's probability; only then may P(A∩B) be replaced by P(A)P(B). Mutually exclusive nonzero-probability events are not independent."}
]
## A zero denotes entry knowledge. Reused formula guides remain available as
## brief prerequisite reminders without becoming new compulsory topics.
const FORMULA_FIRST := [
	{"ETY155":1,"ELM253":0,"MTH255":0},
	{"ETY155":7,"ELM253":0,"MTH255":4},
	{"ETY155":7,"ELM253":0},
	{"ELM253":3,"MTH255":2},
	{"ELM253":3,"MTH255":2},
	{"ELM253":2,"MTH255":2},
	{"ELM253":3,"MTH255":1},
	{"ELM253":3,"MTH255":2},
	{"ELM253":6},
	{"ELM253":9},
	{"ELM253":8},
	{"ELM253":11},
	{"MTH255":3,"MTH147":7},
	{"MTH147":8,"MTH255":5},
	{"MTH147":5,"MTH255":10},
	{"MTH147":4},
	{"MTH255":7},
	{"MTH255":9},
	{"MTH255":10}
]

static func build(presentation: Dictionary, activity: Dictionary={}) -> Dictionary:
	var course:=str(activity.get("course_id",activity.get("course",presentation.get("course_id",presentation.get("course","")))))
	var week:=int(activity.get("week",presentation.get("week",0)))
	var activity_kind:=str(activity.get("kind",presentation.get("kind","lecture")))
	if activity_kind=="lecture" and ObjectiveSource.supports(course,week):
		return ObjectiveSource.build(presentation,course,week,int(activity.get("difficulty",presentation.get("difficulty",0))),VERSION,additional_topics.get(course+":"+str(week),{}))
	# The AC lab schedule maps practical sessions to theory topics, not to the same-numbered lecture.
	var content_week:=int(presentation.get("topic",week-1))+1 if activity_kind=="lab" and course=="ELM253" else week
	var result:={"version":VERSION,"course":course,"week":week,"kind":activity_kind,"content_week":content_week,"title":str(presentation.get("title",course)),
		"difficulty":int(activity.get("difficulty",presentation.get("difficulty",0))),"source_reference":presentation.get("source",{}),"facts":[],"objectives":[],"prerequisites":[],"resources":{},"errors":[]}
	var texts: Array[String]=[]
	var facts: Array= result.facts
	var anchor_start:=facts.size()
	_append_text(facts,texts,TeachingAnchors.for_week(course,content_week),"concept",result.title,{})
	for anchor_index in range(anchor_start,facts.size()):
		facts[anchor_index].teaching_anchor=true
		if anchor_index>anchor_start:facts[anchor_index].requires.append(facts[anchor_index-1].id)
		facts[anchor_index].depth.append_array(["units_and_domain","relationship_and_origin"])
	for topic: Dictionary in additional_topics.get(course+":"+str(week),{}).values():
		var first_added:=facts.size()
		_append_text(facts,texts,topic.text,"concept",topic.title,{})
		for fact_index in range(first_added,facts.size()):
			facts[fact_index].id="extension:"+course+":"+str(week)+":"+str(topic.id)+":"+str(fact_index-first_added)
			facts[fact_index].requires.append_array(topic.get("after",[]))
	var established: Array=ENTRY.get(course,[]).duplicate()
	for name: String in FOUNDATIONS:
		var first: int=int(FOUNDATIONS[name].first.get(course,1000))
		if first<content_week and name not in established:established.append(name)
	for name: String in established:
		result.prerequisites.append({"id":"known:"+name,"text":FOUNDATIONS[name].text})
	for term in presentation.get("prerequisites",presentation.get("progression",{}).get("requires",[])):
		result.prerequisites.append({"id":"known:"+str(term).sha256_text().left(12),"text":str(term)})
	var body:=str(presentation.get("theory",""))
	if presentation.get("rules") is Array:body="\n".join(presentation.rules)
	_append_text(facts,texts,body,"concept",result.title,{})
	_append_text(facts,texts,str(presentation.get("formulas","")),"formula",result.title,{})
	if presentation.get("worked") is String:
		_append_text(facts,texts,presentation.worked,"example",result.title,{"diagram":presentation.get("diagram",{})})
	# Stages are source documents, never the generated curriculum structure.
	# Worked-step order is retained inside one example; unrelated concept facts
	# remain free to be grouped and ordered by the model's educational plan.
	var previous_example:=""
	for stage: Dictionary in presentation.get("stages",[]):
		var title:=str(stage.get("title",""))
		if _administrative(title):continue
		var kind:=_kind(title)
		var resources:={}
		for field in ["diagram","problem","math"]:
			if stage.has(field):resources[field]=stage[field].duplicate(true) if stage[field] is Dictionary or stage[field] is Array else stage[field]
		if resources.get("diagram",{}).is_empty() and kind=="example" and presentation.get("diagram",{}).get("kind","")=="netlist":resources.diagram=presentation.diagram.duplicate(true)
		var first:=facts.size()
		if stage.get("steps") is Array and not stage.steps.is_empty():
			for step in stage.steps:_append_text(facts,texts,str(step.get("text","") if step is Dictionary else step),kind,title,resources)
		else:_append_text(facts,texts,str(stage.get("text",stage.get("caption",""))),kind,title,resources)
		if stage.get("math") is String:_append_text(facts,texts,stage.math,"example" if kind=="example" else "formula",title,resources)
		_append_text(facts,texts,str(stage.get("formulas","")),"formula",title,resources)
		if title.to_lower().begins_with("worked step"):
			for index in range(first,facts.size()):
				if not previous_example.is_empty():facts[index].requires.append(previous_example)
				previous_example=facts[index].id
	for misconception in presentation.get("misconceptions",[]):_append_text(facts,texts,str(misconception),"misconception",result.title,{})
	var formula_context:=" ".join(texts).replace(" ","")
	for guide_index in FORMULA_SUPPORT.size():
		var guide: Dictionary=FORMULA_SUPPORT[guide_index]
		if guide.has("courses") and course not in guide.courses:continue
		if guide.has("weeks") and content_week not in guide.weeks:continue
		if not course.is_empty() and not FORMULA_FIRST[guide_index].has(course):continue
		var first_week:=int(FORMULA_FIRST[guide_index].get(course,content_week))
		if content_week<first_week:continue
		if _guide_matches(guide_index,formula_context):
			if first_week<content_week:
				result.prerequisites.append({"id":"known:formula:"+str(guide_index),"text":guide.text})
			else:_append_text(facts,texts,guide.text,"formula",result.title,{})
	# Add first-principles anchors once when a concept is first introduced.
	# Existing prerequisite concepts remain context, not new mandatory segments.
	var all_text:=" ".join(texts).to_lower()
	var foundations: Array=[]
	var introduced: Array=[]
	for name: String in FOUNDATIONS:
		var descriptor: Dictionary=FOUNDATIONS[name]
		if name in established or int(descriptor.first.get(course,1000))>content_week:continue
		if descriptor.terms.any(func(term):return str(term) in all_text):introduced.append(name)
	# Close prerequisite dependencies using permanent definitions, so a topic
	# such as impedance cannot silently omit reactance merely because that word
	# was absent from a terse legacy slide.
	var dependency_index:=0
	while dependency_index<introduced.size():
		for dependency in FOUNDATIONS[introduced[dependency_index]].requires:
			if dependency not in established and dependency not in introduced:introduced.append(dependency)
		dependency_index+=1
	for name: String in introduced:
		var descriptor: Dictionary=FOUNDATIONS[name]
		var item:=_fact(str(descriptor.text),"concept",name.capitalize(),{})
		item.id="foundation:"+name
		item.concepts=[name]
		item.foundation=true
		foundations.append(item)
	facts=foundations+facts
	result.facts=facts
	var by_concept:={}
	for fact: Dictionary in facts:
		if fact.get("foundation",false):by_concept[fact.concepts[0]]=fact.id
	for fact: Dictionary in facts:
		for name: String in FOUNDATIONS:
			if not FOUNDATIONS[name].terms.any(func(term):return str(term) in str(fact.text).to_lower()):continue
			if name not in fact.concepts:fact.concepts.append(name)
			if name in established and "known:"+name not in fact.established:fact.established.append("known:"+name)
			if by_concept.has(name) and by_concept[name]!=fact.id and by_concept[name] not in fact.requires:fact.requires.append(by_concept[name])
		if fact.concepts.is_empty():fact.concepts=["topic:"+str(fact.topic).sha256_text().left(12)]
		fact.focus=_focus(fact,course)
	for fact: Dictionary in facts:
		if fact.get("foundation",false):
			for dependency in FOUNDATIONS[fact.concepts[0]].requires:
				if by_concept.has(dependency) and by_concept[dependency]!=fact.id and by_concept[dependency] not in fact.requires:fact.requires.append(by_concept[dependency])
		# Formula use follows related definitions; worked calculations follow
		# related formulas, rather than relying on a model's self-declared order.
		if fact.kind in ["formula","example","application","procedure"]:
			for candidate: Dictionary in facts:
				if candidate.id==fact.id or candidate.kind not in (["concept"] if fact.kind=="formula" else ["concept","formula"]):continue
				if candidate.get("foundation",false):continue
				if not _related(fact,candidate):continue
				if candidate.id not in fact.requires:fact.requires.append(candidate.id)
	# Equipment operations are supporting practical material, never the entry
	# point to the lesson. Preserve the original step order within each source
	# section and introduce the week's explanatory anchors before using them.
	var previous_procedure:={}
	for fact: Dictionary in facts:
		if fact.kind!="procedure":continue
		for anchor: Dictionary in facts:
			if anchor.get("teaching_anchor",false) or anchor.get("foundation",false):
				if anchor.id not in fact.requires:fact.requires.append(anchor.id)
		if previous_procedure.has(fact.topic) and previous_procedure[fact.topic] not in fact.requires:
			fact.requires.append(previous_procedure[fact.topic])
		previous_procedure[fact.topic]=fact.id
	var objectives: Array=presentation.get("objectives",[]).duplicate()
	if objectives.is_empty():
		for focus in presentation.get("focuses",[]):
			if focus is Dictionary:objectives.append("Explain and apply "+str(focus.get("title",result.title)))
	if objectives.is_empty():objectives.append("Explain and apply "+result.title)
	for index in objectives.size():
		var objective:={"id":"objective:%d"%index,"text":str(objectives[index]),"fact_ids":[]}
		var words:=keywords(objective.text)
		for fact: Dictionary in facts:
			if words.any(func(word):return word in str(fact.text).to_lower()):objective.fact_ids.append(fact.id)
		if objective.fact_ids.is_empty():
			for fact: Dictionary in facts:
				if fact.kind=="concept":objective.fact_ids.append(fact.id)
		result.objectives.append(objective)
	for fact: Dictionary in facts:
		for objective: Dictionary in result.objectives:
			if fact.id in objective.fact_ids:fact.objective_ids.append(objective.id)
		if fact.objective_ids.is_empty():fact.objective_ids=[result.objectives[0].id];result.objectives[0].fact_ids.append(fact.id)
		if not fact.resources.is_empty():result.resources[fact.id]=fact.resources
	if facts.is_empty():result.errors.append("The selected lecture has no trusted educational facts.")
	if facts.size()>MAX_FACTS:result.errors.append("The trusted lecture exceeds the fact limit; split the selected unit explicitly.")
	if facts.size()<=MAX_FACTS:
		var pending:=index(result)
		var ready:={}
		while not pending.is_empty():
			var available: Array=[]
			for id in pending:
				if pending[id].requires.all(func(dependency):return ready.has(dependency)):available.append(id)
			if available.is_empty():
				result.errors.append("The trusted prerequisites contain a cycle or unknown required fact.")
				break
			for id in available:ready[id]=true;pending.erase(id)
	if JSON.stringify(result).length()>MAX_SOURCE_BYTES:result.errors.append("The trusted lecture exceeds the curriculum context limit.")
	result.source_version=JSON.stringify({"version":VERSION,"course":course,"week":week,"kind":activity_kind,"content_week":content_week,"difficulty":result.difficulty,"facts":facts,"objectives":result.objectives,"prerequisites":result.prerequisites},"",true).sha256_text()
	return result

static func _administrative(title: String) -> bool:
	return title.to_lower() in ["objectives and prediction","synthesis and assessment briefing","prepare for the test","predict and connect","assessment preparation","check understanding","practice","try and explain"]

## Register trusted optional course extensions once during project setup. The
## text becomes mandatory source material; only its educational grouping is
## left to AI. Dependencies use stable source/extension fact IDs, never code.
static func register_required_topic(course: String,week: int,topic: Dictionary) -> bool:
	if not RegEx.create_from_string("^[A-Z][A-Z0-9]{2,15}$").search(course) or week<1 or week>52:return false
	var id:=str(topic.get("id",""))
	if not RegEx.create_from_string("^[a-z][a-z0-9_-]{2,47}$").search(id):return false
	if not topic.get("title") is String or str(topic.title).length()<4 or str(topic.title).length()>110 or not topic.get("text") is String or str(topic.text).length()<12 or str(topic.text).length()>4000:return false
	var after: Variant=topic.get("after",[])
	if not after is Array or after.size()>16 or after.any(func(value):return not value is String or value.length()>140):return false
	var key:=course+":"+str(week)
	var topics: Dictionary=additional_topics.get_or_add(key,{})
	if topics.has(id) or topics.size()>=8:return false
	topics[id]={"id":id,"title":topic.title,"text":topic.text,"after":after.duplicate()}
	return true

static func _kind(title: String) -> String:
	var lower:=title.to_lower()
	if "worked" in lower or "example" in lower:return "example"
	if "application" in lower or "demonstration" in lower or "practice" in lower or "independently" in lower:return "application"
	if "mistake" in lower or "misconception" in lower:return "misconception"
	return "concept"

static func _append_text(facts: Array, seen: Array[String], text_value: String, kind: String, title: String, resources: Dictionary) -> void:
	var normalized:=text_value.strip_edges()
	if normalized.is_empty():return
	var sentences:=RegEx.create_from_string("[^.!?\\n]+(?:[.!?](?!\\s|$)[^.!?\\n]*)*[.!?]?")
	for found in sentences.search_all(normalized):
		var line:=found.get_string().strip_edges()
		if line.length()<5 or line in seen:continue
		# These are presentation instructions, not weekly learning content.
		if line.begins_with("Pause to ") or line.begins_with("Write the equation on the board") or line.begins_with("Now change one stated") or line.begins_with("Discuss your reasoning") or line.begins_with("Feedback:") or line.begins_with("Your assessment uses") or line.begins_with("The test uses"):continue
		seen.append(line)
		facts.append(_fact(line,"procedure" if kind=="application" and is_procedural_instruction(line) else kind,title,resources))

## Imperative worksheet steps are retained as practical source knowledge, not
## allowed to become standalone conceptual lesson headings.
static func is_procedural_instruction(text_value: String) -> bool:
	var text:=text_value.strip_edges().to_lower()
	return RegEx.create_from_string("^(?:(?:first|then|next|afterwards|carefully|with power (?:off|isolated))[,:]?\\s+)*(?:turn|set|use|connect|disconnect|plug|unplug|repeat|move|switch|record|click|open|close|join|insert|remove|enable|disable|adjust|select|trace|identify|aim|check)\\b").search(text)!=null

static func _fact(text_value: String,kind: String,title: String,resources: Dictionary) -> Dictionary:
	return {"id":"fact:"+text_value.sha256_text().left(16),"text":text_value,"kind":kind,"topic":title,"concepts":[],"requires":[],"established":[],"objective_ids":[],"depth":DEPTH.get(kind,DEPTH.concept).duplicate(),"resources":resources.duplicate(true)}

static func _guide_matches(index_value: int,context: String) -> bool:
	# Greek uppercase omega is the ohm unit; lowercasing an expression such as
	# "100 Ω load" must never turn it into the inductive product omega times L.
	if index_value==3:return "xl=2" in context.to_lower() or "ωL" in context or "omega*L" in context
	# An ordinary squared algebraic variable does not introduce transformers.
	if index_value==9:return "transformer" in context.to_lower() or "Np/Ns" in context
	return FORMULA_SUPPORT[index_value].matches.any(func(pattern):return str(pattern).to_lower() in context.to_lower())

## Derive concise source-owned learning topics, not sentence excerpts.
## Preserve the original section and procedure chains separately.
static func _focus(fact: Dictionary,course: String) -> String:
	var topic:=str(fact.get("topic",""))
	if fact.get("foundation",false) or fact.kind in ["procedure","example"]:return topic
	var content:=str(fact.text).to_lower()
	var measurement_groups: Array=[["Current measurement",["ammeter","current meter"]],["Voltage measurement",["voltmeter","voltage meter"]],["Measurement ranges and resolution",["range","resolution","scale","accuracy","uncertainty"]],["Electrical measurement",["measurement","measured quantity","instrument"]]]
	for group in measurement_groups:
		if course in ["ELM253","ETY155","DGS266"] and group[1].any(func(term):return str(term) in content):return str(group[0])
	# Select the most specific concept introduced by the fact, using only
	# existing trusted concept vocabulary. Avoid arbitrary generated labels.
	var best:=""
	var best_position:=100000
	var best_length:=0
	for name in fact.get("concepts",[]):
		if not FOUNDATIONS.has(name):continue
		for term in FOUNDATIONS[name].terms:
			var at:=content.find(str(term))
			if at<0:continue
			if str(term).length()>best_length or (str(term).length()==best_length and at<best_position):
				best=str(name).capitalize();best_length=str(term).length();best_position=at
	return best if not best.is_empty() else topic

static func _related(a: Dictionary,b: Dictionary) -> bool:
	if not a.concepts.is_empty() and a.concepts.any(func(value):return value in b.concepts):return true
	var common:=0
	for word in keywords(str(a.text)):
		if word in str(b.text).to_lower():common+=1
	return common>=2

static func keywords(text_value: String) -> Array[String]:
	var result: Array[String]=[]
	var words:=RegEx.create_from_string("[A-Za-z][A-Za-z0-9_-]{3,}")
	for found in words.search_all(text_value.to_lower()):
		var word:=found.get_string()
		if word in ["this","that","with","from","which","where","when","then","each","their","have","into","same","before","after","using","through","explain","apply","understand","given","show","state","result","calculate","equation","quantity","units","value","course","lecture"]:continue
		if word not in result:result.append(word)
	return result

static func index(source: Dictionary) -> Dictionary:
	var result:={}
	for fact: Dictionary in source.get("facts",[]):result[fact.id]=fact
	return result
