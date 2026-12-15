extends SceneTree
## Exact authoritative applications plus their lesson-provider variants.
## Validate all Boolean rows, timing arithmetic and narration boundaries.
const Examples=preload("res://scripts/campus/academics/educational_digital_examples.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const Visuals=preload("res://scripts/campus/academics/educational_concept_visuals.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const GraphGeometry=preload("res://scripts/procedural_animation/graph_geometry.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Curriculum=preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const FullFixtures=preload("res://tests/campus/academics/full_dynamic_lecture_fixtures.gd")
var failures: Array[String]=[]
var checks:=0
func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);printerr(message)
func _initialize() -> void:run.call_deferred()
func verify_timing_presentations() -> void:
	var lesson:=Provider.new().lesson_for_assignment({"course_id":"DGS266","kind":"lecture","week":1,"difficulty":0,"seed":147})
	var source:=Sources.build(lesson,{"course_id":"DGS266","week":1,"kind":"lecture","difficulty":0})
	var curriculum:=Curriculum.from_source(source)
	check(curriculum.get("ok",false),"Actual digital week-one curriculum must load")
	if not curriculum.get("ok",false):return
	var known: Dictionary={}
	for prerequisite: Dictionary in source.get("prerequisites",[]):known[str(prerequisite.id)]=true
	var tested_timing:=false
	var tested_frequency:=false
	var tested_duty:=false
	for original: Dictionary in curriculum.stages:
		# The playback smoke failed on the first segment. Also exercise the
		# next segment's frequency, duty cycle and dependent calculation.
		if not original.trusted_facts.any(func(fact):return str(fact.id).begins_with("objective:DGS266:1:logic:") or str(fact.id).begins_with("objective:DGS266:1:period:")):
			for fact: Dictionary in original.trusted_facts:known[str(fact.id)]=true
			continue
		var stage: Dictionary=original.duplicate(true)
		stage.has_board=true;stage.participant_count=1
		var items: Array=[]
		for fact: Dictionary in stage.trusted_facts:
			var item: Dictionary={"id":"digital_"+str(items.size()),"method":"work_example" if fact.get("kind","")=="example" else "detailed_explanation","purpose":"Explain "+str(fact.title)+" from the unchanged curriculum.","concept_ids":[str(fact.id)],"depends_on":[],"narration":str(fact.text),"teacher_id":"mr_stone"}
			var legacy:=Slides.build(stage,item,Plans._diagram_for(fact))
			check(legacy.get("ok",false),"Digital source composition failed: "+str(fact.id)+" "+str(legacy.get("errors",[])))
			item.slide=FullFixtures._fixture_spec(FullFixtures._direct_spec(legacy.get("source_spec",{})),fact)
			item.narration=FullFixtures._narration(item.slide)
			items.append(item)
			var generated: Dictionary=stage.duplicate(true)
			generated.generated_presentation=true;generated.presentation_session_id="digital_timing_regression"
			var compiled:=Slides.build(generated,item)
			check(compiled.get("ok",false),"Strict generated digital composition failed: "+str(fact.id)+" "+str(compiled.get("errors",[])))
			if str(fact.id).ends_with(":timing-diagram"):
				tested_timing=true
				check(compiled.get("generation_validation",{}).get("changing_geometry",false) and int(compiled.get("generation_validation",{}).get("meaningful_commands",0))>0,"Timing diagram must animate in sync with narration")
				# The actual scene keeps both traces readable while a cursor
				# follows their common time axis.
				var scene:=Visuals.digital(str(fact.text),str(fact.title))
				var playback:=Playback.new()
				var timing_quality:=Document.quality_report(scene)
				check(timing_quality.ok and playback.load_scene(scene),"Timing scene must compile and load: "+str(timing_quality.get("issues",[])))
				if playback.scene.is_empty():continue
				check(playback.objects.has("signal_a") and playback.objects.has("signal_b"),"Timing diagram compares two signals")
				var a: Array=playback.objects.signal_a.points
				var b: Array=playback.objects.signal_b.points
				check(a[1][0]==a[2][0] and b[1][0]==b[2][0] and a[1][0]<b[1][0],"Signals have distinct rising-edge times on the same axis")
				playback.seek(0.);check(is_equal_approx(playback.property(playback.objects.time_cursor,"x"),230.),"Cursor begins at zero time")
				playback.seek(1.5);check(is_equal_approx(playback.property(playback.objects.time_cursor,"x"),float(a[1][0])),"Cursor reaches A's rising edge at 1 ms")
				playback.seek(3.);check(is_equal_approx(playback.property(playback.objects.time_cursor,"x"),float(b[1][0])),"Cursor reaches B's rising edge at 2 ms")
				playback.seek(6.);check(is_equal_approx(playback.property(playback.objects.time_cursor,"x"),830.),"Cursor reaches the end of the timeline")
			elif str(fact.id).ends_with(":frequency") or str(fact.id).ends_with(":duty-cycle"):
				tested_frequency=tested_frequency or str(fact.id).ends_with(":frequency")
				tested_duty=tested_duty or str(fact.id).ends_with(":duty-cycle")
				check(compiled.get("generation_validation",{}).get("changing_geometry",false),"Frequency and duty cycle require time-dependent geometry")
				var scene:=Visuals.digital(str(fact.text),str(fact.title))
				var playback:=Playback.new()
				check(Document.quality_report(scene).ok and playback.load_scene(scene),"Waveform must compile and load")
				if playback.scene.is_empty():continue
				var graph: Dictionary=playback.objects.signal
				var left:=GraphGeometry.point(graph,Vector2(float(graph.x_min),float(graph.y_max)))
				var right:=GraphGeometry.point(graph,Vector2(float(graph.x_max),float(graph.y_min)))
				playback.seek(0.);check(is_equal_approx(playback.property(playback.objects.time_cursor,"x"),left.x),"Cursor starts at the actual graph origin")
				playback.seek(3.);check(is_equal_approx(playback.property(playback.objects.time_cursor,"x"),(left.x+right.x)*.5),"Cursor tracks the actual graph midpoint")
				playback.seek(6.);check(is_equal_approx(playback.property(playback.objects.time_cursor,"x"),right.x),"Cursor ends at the actual graph limit")
		stage.generated_presentation=true;stage.presentation_session_id="digital_timing_regression"
		var result:=Plans.validate(JSON.stringify({"version":Plans.VERSION,"session_id":stage.presentation_session_id,"segment_id":stage.id,"source_version":stage.source_fingerprint,"minisegments":items}),stage,{"lecture_taught_facts":known.duplicate()},Plans.MAX_ASSEMBLED_CHARS,true)
		check(result.get("ok",false),"Complete digital segment must accept timing diagram and dependent worked example: "+str(result.get("errors",[])))
		for fact: Dictionary in stage.trusted_facts:known[str(fact.id)]=true
	check(tested_timing and tested_frequency and tested_duty,"Regression must exercise real timing, frequency and duty-cycle curriculum facts")

func run() -> void:
	verify_timing_presentations()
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
