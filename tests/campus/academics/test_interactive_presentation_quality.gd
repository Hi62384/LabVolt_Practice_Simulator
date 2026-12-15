extends SceneTree
## Real compiler + declarative playback tests. No AI or synthetic voice is
## mistaken for native classroom readability or actual provider voice quality.
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")
const Plan=preload("res://scripts/campus/academics/educational_presentation_plan.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const MathSupport=preload("res://scripts/campus/academics/educational_math_support.gd")
const LengthPolicy=preload("res://scripts/campus/academics/animation_length_policy.gd")
var failures: Array[String]=[]
var checks:=0

func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);printerr(message)

func curriculum_fact(requirements: Dictionary,code: String,title: String) -> Dictionary:
	for key: String in requirements.segments:
		if not key.begins_with(code+":"):continue
		for original: Dictionary in requirements.segments[key].concepts:
			if original.title==title:
				var fact:=original.duplicate(true);fact.id=key+":"+str(fact.slug);return fact
	return {}

func source_visual_regressions(requirements: Dictionary) -> void:
	check(Slides.AnimationDocument.quality_report(Content.flow_scene()).get("ok",false),"Charge-flow polarity labels must not overlap")
	var cancellation:=Playback.new()
	check(cancellation.load_scene(Content.ConceptVisuals.cancelling_currents()),"Reactive cancellation illustration must compile")
	check(is_equal_approx(absf(cancellation.objects.capacitive.height),absf(cancellation.objects.inductive.height)) and cancellation.objects.capacitive.height==-cancellation.objects.inductive.height,"Equal opposite branch currents must have equal drawn lengths and opposite directions")
	var dice_source:="Two fair dice have 36 equally likely ordered pairs; sum 2 has one pair while sum 7 has six pairs."
	var dice:=Playback.new();check(dice.load_scene(Content.ConceptVisuals.probability(dice_source)),"Die sample space must compile in the production renderer")
	check(dice.objects.ordered_pairs.points.size()==36 and dice.objects.sum_two.points==[[1,1]] and dice.objects.sum_seven.points.size()==6,"The dice example must show all thirty-six ordered pairs and the correct favorable sets")
	check(dice.objects.sum_seven.points.all(func(pair):return pair[0]+pair[1]==7.),"Every highlighted sum-seven outcome must total seven")
	var frequency_source:="Construct the frequency distribution for generated observations [8, 8, 6, 6, 6, 6, 8, 6, 7, 8, 7, 5, 7, 5, 6, 7]."
	var frequencies:=Playback.new();check(frequencies.load_scene(Content.generic_visual({"id":"MTH255:9:worked","text":frequency_source}).get("scene",{})),"Actual frequency data must compile into a source-specific diagram")
	for index in 4:
		check(frequencies.objects["reading_"+str(index)].text==str([5,6,7,8][index]) and frequencies.objects["count_"+str(index)].text==str([2,6,4,4][index]),"Frequency diagram must use the actual reading and occurrence count")
	check(is_equal_approx(frequencies.objects.frequency_0.height/frequencies.objects.frequency_1.height,1./3.),"Frequency bar heights must reflect the actual count ratio")
	var radical:=Playback.new();check(radical.load_scene(Content.generic_visual({"id":"MTH255:4:worked","text":"Solve sqrt(x+42)=x over the reals."}).get("scene",{})),"Original radical equation must have its own graph")
	check(is_equal_approx(radical.sample("square_root",7.),7.) and is_equal_approx(radical.sample("right_hand_side",7.),7.),"Both original sides must meet at the valid radical root")
	check(MathSupport.formula("The line y = mx + b has slope m and vertical intercept b.")=="y = mx + b","The line's implicit product was lost or replaced by a prose paragraph")
	check(MathSupport.formula("(a+b)² = a²+2ab+b²")=="(a+b)² = a²+2ab+b²","An implicit cross term was truncated into a false polynomial equality")
	check(MathSupport.formula("x = 2unrecognized").is_empty(),"Unknown attached notation was cut after its coefficient")
	check(MathSupport.formula("y = D + A*sin(360*(t-h)/T)")=="y = D + A*sin(360*(t-h)/T)","A complete transformed wave was reduced to its midline")
	check(MathSupport.formula("y = D + A*unrecognized(t)").is_empty(),"Unsupported continuing mathematics was shortened into a different equality")
	var too_small:={"elements":[{"kind":"animation","scene":{"objects":[{"id":"signal","type":"graph","width":690.,"height":85.}]}}]}
	check(not Plan.SemanticReview.visible_artwork(too_small).is_empty(),"A chart too small for its axes was accepted as visual support")
	var clipped:={"elements":[{"kind":"animation","scene":{"objects":[{"id":"label","type":"text","text":"Original domain","y":90.,"font":32}]}}]}
	check(not Plan.SemanticReview.visible_artwork(clipped).is_empty(),"A defining label hidden under the canvas header was accepted")
	clipped.elements[0].scene.objects[0].y=120.
	check(Plan.SemanticReview.visible_artwork(clipped).is_empty(),"A readable label inside the true artwork region was rejected")
	check(Plan.numeric_equations_agree("√2 sin(π/4) = 1"),"Explicit pi angle was evaluated in degrees")
	check(not Plan.numeric_equations_agree("√2 sin(π/4) = 2"),"Incorrect radian result was accepted")
	check(not Plan.SemanticReview.equation_units("V1 = 3 A; I1 = 2 A",true),"A numbered voltage variable used current units")
	for item in [["ELM253","One series current","series"],["ETY155","Resistance addition","series"],["ETY155","Adding branches","parallel"]]:
		var fact:=curriculum_fact(requirements,item[0],item[1]);check(not fact.is_empty(),"Missing actual curriculum source "+item[1])
		var visual:=Content.generic_visual(fact)
		check(visual.get("kind","")=="diagram" and Plan._topology_supports(visual.get("command",{}),item[2]),"Source topology was replaced by an unrelated graph or algebra area: "+item[1])
	for item in [["ELM253","Changing voltage","plate_a"],["ELM253","Induced opposition","coil"],["ELM253","Reactive sign convention","reactive_axis"],["ELM253","Voltage per turn","primary_coil"],["ELM253","Bridge states","s1"],["ETY155","Zero voltage source","short"],["ETY155","Zero current source","open_left"]]:
		var fact:=curriculum_fact(requirements,item[0],item[1]);check(not fact.is_empty(),"Missing actual electrical source "+item[1])
		var visual:=Content.generic_visual(fact)
		var player:=Playback.new();var loaded:=player.load_scene(visual.get("scene",{}))
		check(loaded and player.objects.has(item[2]),"Wrong or invalid component model for actual source: "+item[1])
	var power:=Content.generic_visual(curriculum_fact(requirements,"ELM253","Power triangle"))
	var power_objects: Array=power.get("scene",{}).get("objects",[])
	check(power_objects.any(func(object):return object.id=="p" and "(W)" in str(object.get("text",""))) and power_objects.any(func(object):return object.id=="q" and "var" in str(object.get("text",""))),"Power triangle was routed to a generic trigonometry triangle")
	check(MathSupport.board_cues(str(curriculum_fact(requirements,"ETY155","Zero voltage source").get("text",""))).contains("→ short"),"Source deactivation's defining cue was truncated before its meaning")
	var phase:=Content.sine_scene("phase")
	for object in phase.objects:
		if object.id in ["vector","projection_point","wave"]:check(object.color=="46dfc1","Phase vector color disagrees with the curve it traces")
	for difference in [false,true]:
		var area:=Content.ConceptVisuals.algebra_area(difference)
		for object in area.objects:
			if object.id in ["whole","removed"]:check(is_equal_approx(float(object.width),float(object.height)),"A squared area was drawn as a non-square rectangle")
	for title in ["Dependent equations","Contradictory equations"]:
		var visual:=Content.generic_visual(curriculum_fact(requirements,"MTH147",title));var player:=Playback.new()
		check(player.load_scene(visual.get("scene",{})),"Actual simultaneous-equation model failed: "+title)
		if player.objects.has("first"):
			var gap_a:=player.sample("first",0.)-player.sample("second",0.);var gap_b:=player.sample("first",3.)-player.sample("second",3.)
			check(is_equal_approx(gap_a,gap_b) and (is_zero_approx(gap_a) if title=="Dependent equations" else not is_zero_approx(gap_a)),"Dependent/contradictory equations falsely had a unique crossing: "+title)
	var simultaneous:=Playback.new()
	check(simultaneous.load_scene(Content.ConceptVisuals.simultaneous("Adding x + y = 5 and x − y = 1 gives 2x = 6, so x = 3 and y = 2; both original equations check.")),"Source simultaneous model failed")
	check(is_equal_approx(simultaneous.sample("first",3.),2.) and is_equal_approx(simultaneous.sample("second",3.),2.),"Actual source intersection was replaced by (1,1)")
	for item in [["x² − 5x + 6 = 0 factors as (x − 2)(x − 3) = 0, giving x = 2 or 3.",[[0.,6.],[2.,0.],[3.,0.]]],["x² + 1 = 0 has no real solution; over complex numbers its roots are j and −j, both verified by squaring.",[[0.,1.],[1.,2.]]],["For y = (x − 2)² + 1 with 0 ≤ x ≤ 1, the unconstrained vertex x = 2 is excluded; the minimum in the interval is y = 2 at x = 1.",[[0.,5.],[1.,2.],[2.,1.]]],["x⁴ − 5x² + 4 = 0 becomes a quadratic in u = x².",[[-2.,0.],[-1.,0.],[1.,0.],[2.,0.]]]]:
		var scene:=Content.ConceptVisuals.quadratic(item[0]);var player:=Playback.new()
		check(player.load_scene(scene),"The actual polynomial graph was invalid: "+item[0])
		if player.scene.is_empty():continue
		for point in item[1]:check(absf(player.sample("function",point[0])-float(point[1]))<.00001,"Graph disagrees with an independent source substitution: "+item[0])
		var fact:={"id":"MTH255:source","text":item[0]};var document:={"elements":[{"kind":"animation","scene":scene}]}
		check(Plan.SemanticReview.source_graphs(document,[fact]).is_empty(),"Source-consistent polynomial was rejected")
		scene=scene.duplicate(true);scene.objects[0].function="u*u";document.elements[0].scene=scene
		check(not Plan.SemanticReview.source_graphs(document,[fact]).is_empty(),"Generic x² silently replaced a supplied different polynomial")
	var degree_source:="For y=-4.0+(6.0)*sin(360*(x-(-0.4))/(0.8)), find amplitude, period (s), frequency (Hz), displayed horizontal shift (s), midline, maximum and minimum."
	var source_wave:=Content.generic_visual({"id":"MTH147:9:source","title":"Worked application and interpretation","text":degree_source})
	var wave:=Playback.new();check(wave.load_scene(source_wave.get("scene",{})),"Actual degree waveform did not compile")
	for point in [[-.4,-4.],[-.2,2.],[0.,-4.],[.2,-10.],[.4,-4.]]:check(absf(wave.sample("wave",point[0])-float(point[1]))<.00001,"Generated waveform lost its source offset, period or shift")
	var placeholder:="Final verified result. Check the required form and original conditions."
	var repeated_source:=degree_source+"\n"+placeholder+"\n"+placeholder+"\nRetain every original restriction."
	var closing:=Plan._closing_narration(repeated_source)
	check(closing.count("Final verified result.")==1 and closing.contains("Retain every original restriction."),"Closing narration repeated a placeholder or deleted a distinct source qualification")
	var source_fact:={"id":"MTH147:9:worked","kind":"example","title":"Worked application and interpretation","text":repeated_source}
	var worked:=Slides.build({"index":0,"title":source_fact.title,"trusted_facts":[source_fact]},{"concept_ids":[source_fact.id],"method":"work_example","narration":source_fact.text})
	check(worked.get("ok",false),"Actual waveform's closing summary failed preparation: "+str(worked.get("errors",[])))
	if worked.get("ok",false):
		check(worked.get("source_text","")==repeated_source,"Source audit metadata was changed while deduplicating speech")
		var final_equation: Array=worked.accepted.filter(func(element):return element.id=="working-5-formula")
		var final_meaning: Array=worked.accepted.filter(func(element):return element.id=="working-5")
		check(final_equation.size()==1 and "sin" in final_equation[0].text and final_equation[0].text!="y = D","Final waveform stage lost the actual curve equation")
		check(final_meaning.size()==1 and "1.25 Hz" in final_meaning[0].text and "-10 ≤ y ≤ 2" in final_meaning[0].text,"Final waveform stage lost its source units or range")
	var sum_wave:=Playback.new();check(sum_wave.load_scene(Content.ConceptVisuals.waveform("sin t + cos t = √2 sin(t + π/4)")),"Combined waveform failed")
	check(absf(sum_wave.sample("wave",0.)-1.)<.00001 and absf(sum_wave.sample("wave",PI/4.)-sqrt(2.))<.00001,"Combined sine/cosine graph retained unrelated default parameters")
	for mode in ["basic","complement","identity","morgan_and","morgan_or"]:
		var scene:=Content.ConceptVisuals.DigitalVisuals.truth_table(mode);var player:=Playback.new();check(player.load_scene(scene),"Invalid digital truth table "+mode)
		check(player.objects.has("cell_0_0") and player.objects.has("cell_3_0"),"Digital truth table omitted allowed rows")
		if mode=="basic":check(player.objects.cell_3_3.text=="1" and player.objects.cell_3_4.text=="0","OR and XOR were conflated on both-high inputs")
	for scene in [Content.ConceptVisuals.DigitalVisuals.segments(),Content.ConceptVisuals.DigitalVisuals.common_anode(),Content.ConceptVisuals.DigitalVisuals.storage(true),Content.ConceptVisuals.DigitalVisuals.storage(false),Content.ConceptVisuals.DigitalVisuals.plc_scan(),Content.ConceptVisuals.DigitalVisuals.karnaugh(),Content.ConceptVisuals.DigitalVisuals.gate_order()]:check(Playback.new().load_scene(scene),"Digital explanatory scene failed its actual bounded compiler: "+str(scene.title))

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var requirements: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/campus/curricula/lecture_requirements.json"))
	var fixtures: Array=[]
	for key in ["ELM253:1:quantities","ELM253:1:nodes"]:
		for original: Dictionary in requirements.segments[key].concepts:
			var fact:=original.duplicate(true);fact.id=key+":"+str(fact.slug);fixtures.append(fact)
	for fact: Dictionary in fixtures:
		var spec:=Content.authored(fact,"mr_bro")
		if spec.is_empty():continue
		var document:=Slides.compile(spec,0)
		check(document.get("ok",false),"Template rejected: "+str(fact.title)+" "+str(document.get("errors",[])))
		if not document.get("ok",false):continue
		var item:={"concept_ids":[fact.id],"method":"explain"}
		var review:=Slides.validate_education(document,{"trusted_facts":[fact]},item)
		check(review.ok,"Educational review rejected "+str(fact.title)+" "+str(review.errors))
		# Presentation parts retain authored beat boundaries and can exceed the
		# six-part limit for ordinary conversation. Verify actual delivery.
		var parts: Array=document.presentation_parts
		var mapping: Array=document.part_beats
		check(mapping.size()==parts.size() and Speech.valid_presentation_parts(parts,document.narration),"Speech mapping length/content differs: "+str(fact.title))
		check(mapping.all(func(owner):return owner is int and owner>=0 and owner<document.beats.size()),"Speech mapping references an invalid beat")
		var prior_owner:=-1
		for owner in mapping:
			check(int(owner)>=prior_owner,"Speech parts must follow narration beat order")
			prior_owner=int(owner)
		for owner in document.beats.size():
			var spoken: Array[String]=[]
			for part_index in mini(parts.size(),mapping.size()):
				if mapping[part_index]==owner:spoken.append(str(parts[part_index]))
			check(" ".join(spoken)==str(document.beats[owner].narration),"Speech mapping crossed or omitted an authored beat: "+str(document.beats[owner].id))
		for beat in range(document.beats.size()):
			var state:=Slides.apply_beat(document,beat)
			for ref in state.highlight_ids:check(state.visible_ids.has(document.references[ref].element_id),"Narration highlighted a hidden object")
			var visible: Array=document.elements.filter(func(element):return element.id in state.visible_ids)
			for i in visible.size():
				check(Slides.CONTENT.encloses(visible[i].rect),"Element outside readable canvas")
				for j in range(i+1,visible.size()):check(not visible[i].rect.intersects(visible[j].rect),"Visible elements overlap")
		var bad:=spec.duplicate(true)
		bad.beats[0].focus_ids=["absent.wire"]
		check(not Slides.compile(bad,0).get("ok",false),"Missing narration-referenced diagram accepted")
		bad=spec.duplicate(true);bad.beats[0].animation_commands=[{"target":"missing","command":{"op":"play"}}]
		check(not Slides.compile(bad,0).get("ok",false),"Unknown animation target accepted")
	for name in ["Current and charge flow","Parallel endpoints","RMS meaning"]:
		var fact:={"id":"test","title":name,"text":"The required concept has meaningful scientific content."}
		var document:=Slides.compile({"title":name,"elements":[{"id":"text","kind":"text","text":"A definition without any explanatory illustration."}],"beats":[{"id":"b","narration":"Imagine the missing drawing while I talk about it.","focus_ids":["text"],"reveal_ids":["text"]}]},0)
		check(document.ok,"Negative fixture should be structurally valid")
		check(not Slides.validate_education(document,{"trusted_facts":[fact]},{"concept_ids":["test"],"method":"explain"}).ok,"Text-only educational failure accepted: "+name)
	check(Plan.numeric_equations_agree("(2 + (-2)) / 2 = 0 A"),"Correct signed average rejected")
	check(not Plan.numeric_equations_agree("6 / 2 = 4 A"),"Wrong calculation accepted")
	check(Plan.numeric_equations_agree("12/15000 = 0.0008 A = 0.8 mA"),"Correct real division and SI prefixes rejected")
	check(not Plan.numeric_equations_agree("2 A = 2 V"),"Incompatible physical units accepted")
	check(Plan.SemanticReview.equation_units("V = 12 V; R1 = 6 Ω\nI1 = 12/6 = 2 A",true),"Independent given assignments were treated as a single physical quantity")
	var sine_spec:=Content.authored({"id":"ac","title":"Alternating current","text":"Current reverses direction."})
	for object in sine_spec.elements[0].scene.objects:
		if object.id=="wave":object.y_label="current (V)"
	var inconsistent:=Slides.compile(sine_spec,0)
	check(not Slides.validate_education(inconsistent,{"trusted_facts":[{"id":"ac","title":"Alternating current"}]},{"concept_ids":["ac"]}).ok,"Graph quantity/unit inconsistency accepted")
	# Inspect actual rendered graph values without trusting an optional claims
	# field supplied by the same author who wrote the narration.
	var claimed_peak:=Content.authored({"id":"ac","title":"Alternating current","text":"Current reverses direction."})
	claimed_peak.beats[0].narration="The peak current is 2 amperes."
	claimed_peak.beats[0].focus_ids=["demo.wave"]
	var bad_peak:=Slides.compile(claimed_peak,0)
	check(bad_peak.ok and not bad_peak.has("claims"),"Peak contradiction fixture was not structurally independent of authored claims")
	check(not Slides.validate_education(bad_peak,{"trusted_facts":[{"id":"ac","title":"Alternating current"}]},{"concept_ids":["ac"]}).ok,"Narrated two-ampere peak was accepted for an actual one-ampere plot")
	claimed_peak.beats[0].narration="The peak current is 1 ampere."
	check(Slides.validate_education(Slides.compile(claimed_peak,0),{"trusted_facts":[{"id":"ac","title":"Alternating current"}]},{"concept_ids":["ac"]}).ok,"Correct plotted peak was rejected")
	claimed_peak.beats[0].narration="The peak voltage is 1 volt."
	check(not Slides.validate_education(Slides.compile(claimed_peak,0),{"trusted_facts":[{"id":"ac","title":"Alternating current"}]},{"concept_ids":["ac"]}).ok,"Narrated voltage was accepted for a current axis")
	var series:=Content.circuit("series")
	check(Plan._topology_supports(series,"series"),"Real single-path series circuit was rejected")
	series.circuit.branches.append({"parts":[{"kind":"resistor","label":"Bypass"}]})
	check(not Plan._topology_supports(series,"series"),"Two resistors with a parallel bypass were accepted as one series path")
	series.lesson_diagram="series"
	check(not Plan._topology_supports(series,"series"),"A series label overrode the actual parallel topology")
	# Reviewed reference sequences also feed the deterministic classroom HTTP
	# fixture. Check the actual compiled spoken text, not just the raw source.
	for title in ["Voltage and energy","Voltage and reference points","RMS meaning"]:
		for teacher in ["mr_bro","dr_volts"]:
			var brief:=Slides.compile(Content.authored({"id":"brief","title":title,"text":"Verified electrical concept."},teacher),0)
			check(brief.get("ok",false) and LengthPolicy.accepts_narration(str(brief.get("narration","")),"brief"),"Reviewed sequence exceeds the brief animation contract: "+title+" / "+teacher)
	var volt:=Content.authored({"id":"v","title":"Voltage and energy","text":"Energy transferred for each coulomb."})
	var voltage_player:=Playback.new()
	check(voltage_player.load_scene(volt.elements[0].scene),"Voltmeter demonstration was rejected")
	if voltage_player.objects.has("red_probe"):
		voltage_player.seek(0.)
		check(is_equal_approx(voltage_player.property(voltage_player.objects.red_probe,"x"),150.) and voltage_player.visible_at_time(voltage_player.objects.voltage),"Initial meter probes do not show positive three volts")
		voltage_player.seek(3.5)
		check(is_equal_approx(voltage_player.property(voltage_player.objects.red_probe,"x"),480.) and voltage_player.visible_at_time(voltage_player.objects.negative_reading),"Swapped probes do not show negative three volts")
	var component: Array=volt.elements[0].scene.objects.filter(func(object):return object.id=="resistor")
	check(component.size()==1 and component[0].type=="path" and "opposite sides of this resistor" in str(volt.beats[0].narration),"Voltage difference was illustrated across an uninterrupted ideal wire")
	var flow:=Slides.compile(Content.authored({"id":"i","title":"Current and charge flow","text":"Charge crossing a marked section."}),0)
	var arrow_rect: Rect2=flow.references["demo.electron_direction"].rect
	var demo_rect: Rect2=flow.elements.filter(func(element):return element.id=="demo")[0].rect
	var scale_value:=minf(demo_rect.size.x/960.,demo_rect.size.y/520.)
	var origin:=demo_rect.get_center()-Vector2(960,520)*scale_value*.5
	check(arrow_rect.has_point(origin+Vector2(185,225)*scale_value) and arrow_rect.size.x>160.*scale_value,"Leftward arrow reference did not include its actual tip and shaft")
	for pair in [["change of base gives ln 8/ln 2 = 3.","ln 8/ln 2 = 3"],["The wave y = 3 + sin t never reaches zero.","y = 3 + sin t"],["The angle gives sin θ = 3/5 and cos θ = 4/5.","sin θ = 3/5"],["Angular frequency is given by ω = 2πf.","ω = 2πf"]]:
		check(MathSupport.formula(pair[0])==pair[1],"Formula excerpt changed the mathematical expression: "+str(pair))
	check(MathSupport.formulas("V = 12 V\nR = 15000 Ω\nFind current I")==["V = 12 V","R = 15000 Ω"],"A worked-example given quantity disappeared during excerpting")
	check("infinitely" in Content.simple_language("There are infinitely many solutions."),"Plain-language wording changed a mathematical qualifier")
	check(Plan.numeric_equations_agree("120√2 = 169.71 V"),"A source result rounded to its displayed decimal place was rejected")
	check(not Plan.numeric_equations_agree("120√2 = 160.00 V"),"A wrong peak escaped the bounded rounding tolerance")
	check(Plan.numeric_equations_agree("1/60 = 0.016667 s = 16.667 ms"),"Source time conversion lost its millisecond scale")
	check(Plan.numeric_equations_agree("0.2 = 20%"),"A percentage was compared as an unscaled integer")
	check(not Plan.numeric_equations_agree("2 A = 2.4 A"),"Integer values acquired an excessive rounding tolerance")
	check(not Plan.numeric_equations_agree("AND(1,0) = 1"),"False Boolean calculation escaped deterministic review")
	var cancellation:={"id":"cancel","kind":"example","title":"Rational expressions","text":"(x² − 1)/(x − 1) simplifies to x + 1 only with the original restriction x ≠ 1."}
	var insufficient:=Slides.compile({"title":"Rational expressions","elements":[{"id":"problem","kind":"text","text":"Problem: rational expressions","stage":0},{"id":"answer","kind":"text","text":cancellation.text,"stage":1}],"beats":[{"id":"preface","narration":"First identify the given information and what this example asks us to find.","focus_ids":["problem"],"reveal_ids":["problem"],"stage":0},{"id":"answer","narration":cancellation.text,"focus_ids":["answer"],"reveal_ids":["answer"],"stage":1}]},0)
	check(insufficient.ok and not Slides.validate_education(insufficient,{"trusted_facts":[cancellation]},{"concept_ids":["cancel"],"method":"brief_explanation"}).ok,"A generic problem preface counted as intermediate reasoning")
	var worked:=Slides.build({"index":0,"title":"Rational expressions","trusted_facts":[cancellation]},{"concept_ids":["cancel"],"method":"work_example","narration":cancellation.text})
	check(worked.get("ok",false) and worked.narration.contains("common nonzero factor") and worked.narration.contains("excluded value"),"Rational cancellation omitted factorization or its original domain")
	var flow_objects: Array=Content.flow_scene().objects
	var load: Dictionary=flow_objects.filter(func(object):return object.id=="load")[0]
	var wire: Dictionary=flow_objects.filter(func(object):return object.id=="wire")[0]
	var wire_return: Dictionary=flow_objects.filter(func(object):return object.id=="wire_return")[0]
	check(wire.points[-1]==load.points[0] and wire_return.points[0]==load.points[-1],"The battery's illustrative loop bypassed its resistive load")
	var waveform_source:="v(t)=4.0*sin(2*pi*51*t+(-4*pi/6)) V, t in seconds and angle in radians. Find amplitude V, period s, angular frequency rad/s, phase shift s, and v(1/612) V."
	var source_wave:=Playback.new()
	check(source_wave.load_scene(Content.ConceptVisuals.waveform(waveform_source)),"Source-matched waveform was invalid")
	if not source_wave.scene.is_empty():
		check(absf(source_wave.sample("wave",1./612.)+4.)<.0001,"Generated waveform graph did not match the actual source values")
		check(source_wave.objects.wave.y_label=="voltage (V)","Generated voltage waveform used a different quantity's axis")
	var offset_scene:=Content.ConceptVisuals.waveform("The wave y = 3 + sin t never reaches zero because its range is 2 to 4.")
	check(offset_scene.objects[0].y_min<=0. and offset_scene.objects[0].x_label=="input t (radians)","No-zero claim hid zero or used the wrong input symbol")
	var rms:=Slides.compile(Content.authored({"id":"rms","title":"RMS meaning","text":"Both directions heat a fixed resistor."}),0)
	if rms.get("ok",false):
		check("root" not in Slides.apply_beat(rms,0).visible_ids,"RMS answer revealed before working")
		check("root" in Slides.apply_beat(rms,4).visible_ids,"RMS square-root step never revealed")
		check("demo" not in Slides.apply_beat(rms,4).visible_ids,"Old stage clutter survived a staged transition")
	var player:=Playback.new()
	check(player.load_scene(Content.sine_scene()),"Sine animation is invalid")
	if not player.scene.is_empty():
		player.seek(2.)
		check(absf(player.property(player.objects.vector,"rotation")+90.)<.001,"Quarter-turn vector does not match sine peak")
		check(absf(player.property(player.objects.projection_point,"y")-165.)<.001,"Sine projection is incorrect")
		player.command({"op":"pause"});var paused:=player.clock;player.advance(1.)
		check(is_equal_approx(player.clock,paused),"Paused animation advanced")
		player.command({"op":"play"});player.advance(1.)
		check(player.clock>paused,"Animation did not resume")
		check(player.command({"op":"seek","value":6.}),"Animation seek failed")
		check(player.command({"op":"speed","value":.5}),"Animation speed failed")
	check(player.load_scene(Content.math_scene("linear")),"Mathematical parameter demo failed")
	check(player.command({"op":"parameter","id":"slope","value":-1.}),"Validated parameter change failed")
	check(not player.command({"op":"parameter","id":"slope","value":1000.}),"Out-of-range parameter accepted")
	for kind in ["capacitor","inductor","complex","quadratic","linear","phase","trigonometry"]:
		var scene:=Content.storage_scene(kind) if kind in ["capacitor","inductor"] else Content.sine_scene("phase") if kind in ["phase","trigonometry"] else Content.math_scene(kind)
		check(Playback.new().load_scene(scene),"General concept animation invalid: "+kind)
	# Review the actual source values, not just a generic scaling/triangle template.
	var worked_examples=preload("res://scripts/campus/academics/educational_worked_examples.gd")
	var electrical_examples=preload("res://scripts/campus/academics/educational_electrical_examples.gd")
	var notation_source:="0.0047 equals 4.7 × 10^−3, and 47000 equals 4.7 × 10^4 or 47 × 10^3."
	var notation_steps: Array=worked_examples.steps(notation_source)
	check(notation_steps.size()==3 and notation_steps[2].text.contains("47 × 10^3"),"Engineering notation needs its own calculation step")
	var triangle_summary: Dictionary=worked_examples.closing_summary("In a 3–4–5 right triangle, choosing the angle opposite side 3 gives sin θ = 3/5 and cos θ = 4/5.")
	check(triangle_summary.get("equation","").contains("3/5") and triangle_summary.get("equation","").contains("4/5"),"Closing triangle stage dropped a required ratio")
	var signed_source:=str(requirements.segments["ETY155:9:linear"].application)
	var signed_steps: Array=electrical_examples.steps(signed_source)
	check(signed_steps.size()==3 and signed_steps[2].text.contains("(+2 − 0.5) mA = 1.5 mA"),"Signed current requires an explicit addition step")
	check(not Plan.numeric_equations_agree("I = (+2) + (−0.5) = 1.5 mA"),"Bare numbers must not silently become milliamperes")
	for step: Dictionary in signed_steps:
		check(Plan.numeric_equations_agree(str(step.text)),"Signed-current working must preserve SI scaling at every equality")
	var signed_fact:={"id":"ETY155:9:linear:application","kind":"example","title":"Applying linearity and superposition","text":signed_source}
	var signed_slide:=Slides.build({"index":0,"title":signed_fact.title,"trusted_facts":[signed_fact]},{"concept_ids":[signed_fact.id],"method":"work_example","narration":signed_source})
	check(signed_slide.get("ok",false),"Actual signed-current worked presentation must pass the complete educational gate: "+str(signed_slide.get("errors",[])))
	source_visual_regressions(requirements)
	print("INTERACTIVE_PRESENTATION_QUALITY ","PASS" if failures.is_empty() else "FAIL", " (",checks," checks, ",fixtures.size()," initial curriculum fixtures)")
	quit(0 if failures.is_empty() else 1)
