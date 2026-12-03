extends SceneTree
## Permanent lecture data, actual local plan receipts, and retained lab contracts.
## These are native fixtures, not a live model quality evaluation.
const Provider=preload("res://scripts/campus_course_provider.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Segments=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Predefined=preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Profiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
var failures: Array[String]=[]

func _initialize() -> void:call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:failures.append(message);printerr(message)

func run() -> void:
	var provider:=Provider.new()
	var tested:=0
	var fact_total:=0
	var source_variants:=0
	var first_source: Dictionary={}
	var begin:=Time.get_ticks_usec()
	test_offline_build(provider)
	test_lab_curricula(provider)
	test_grouped_material()
	test_connected_explanation()
	test_debug_export()
	for course: Dictionary in provider.catalog():
		var code:=str(course.id)
		for week: Dictionary in provider.weeks(code,"lecture"):
			var number:=int(week.week)
			var lesson: Dictionary=provider.lesson(code,number,"lecture",420,2,147)
			check(not lesson.has("error"),"Lesson failed %s:%d %s"%[code,number,lesson.get("error","")])
			var source:=Sources.build(lesson,{"course_id":code,"week":number,"difficulty":2})
			check(source.errors.is_empty(),"Source failed %s:%d %s"%[code,number,source.errors])
			check(source.facts.any(func(fact):return fact.get("teaching_anchor",false)),"No actual first-principles support for "+code+str(number))
			check(source.facts.all(func(fact):return not fact.concepts.is_empty()),"An educational requirement has no concept identity")
			if code=="ELM253" and number==3:
				check(source.facts.any(func(fact):return ":capacitor:" in str(fact.id)) and source.facts.any(func(fact):return ":inductor:" in str(fact.id)),"Reactance was treated as established before it was introduced")
			if code=="ELM253" and number==4:
				check(not source.facts.any(func(fact):return ":capacitor:" in str(fact.id)),"A later lecture unnecessarily reteaches required capacitor fundamentals")
			if code=="ETY155":
				check(not source.facts.any(func(fact):return "Inductive reactance is XL" in fact.text or "For an ideal transformer" in fact.text),"DC source acquired an unrelated AC formula")
			if code=="MTH147" or (code=="ELM253" and number<9):
				check(not source.facts.any(func(fact):return "For an ideal transformer" in fact.text),"An algebraic square incorrectly introduced transformer material")
			var recipe:=Validator.local_recipe(source,7919+number)
			var result:=Validator.validate(JSON.stringify(recipe),source)
			check(result.get("ok",false),"Curriculum failed %s:%d %s (%d facts)"%[code,number,result.get("reason",""),source.facts.size()])
			if not result.get("ok",false):continue
			fact_total+=source.facts.size();tested+=1
			if first_source.is_empty():first_source=source
			var alternative:=Validator.local_recipe(source,104729+number)
			check(Validator.validate(JSON.stringify(alternative),source).get("ok",false),"Alternative order was invalid "+code+str(number))
			if JSON.stringify(alternative.segments)!=JSON.stringify(recipe.segments):source_variants+=1
			var missing:=recipe.duplicate(true);missing.segments.pop_back()
			check(not Validator.validate(JSON.stringify(missing),source).get("ok",false),"Omitted material accepted "+code+str(number))
			var stale:=recipe.duplicate(true);stale.source_version="obsolete"
			check(not Validator.validate(JSON.stringify(stale),source).get("ok",false),"Stale source accepted")
			var invented:=recipe.duplicate(true);invented.segments[0].fact_ids[0]="fact:invented"
			check(not Validator.validate(JSON.stringify(invented),source).get("ok",false),"Invented fact accepted")
			var duplicate:=recipe.duplicate(true);duplicate.segments.append(duplicate.segments[0])
			check(not Validator.validate(JSON.stringify(duplicate),source).get("ok",false),"Duplicated curriculum accepted")
			var source_immutable:=JSON.stringify(source)
			Validator.validate(JSON.stringify(recipe),source)
			check(JSON.stringify(source)==source_immutable,"Validation mutated trusted requirements")
			var presentation:=lesson.duplicate(true)
			presentation.curriculum_source=source;presentation.dynamic_curriculum=true
			check(Plan.apply_predefined_curriculum(presentation),"Permanent curriculum could not be integrated")
			check(Plan.coverage_driven({"kind":"lecture","ai_teaching":false},presentation),"Offline lecture still uses timed advancement")
			test_coverage(presentation)
			if code=="ELM253" and number==1:test_measurement_objectives(source,presentation)
	if not first_source.is_empty():test_dependencies(first_source);test_permanent_reload(first_source);test_topic_coherence(first_source)
	check(source_variants==0,"Fallback curriculum ordering must be independent of class seed")
	test_selection()
	await test_extensions()
	print("DYNAMIC_CURRICULUM_METRICS ",JSON.stringify({"courses":provider.catalog().size(),"weeks":tested,"facts":fact_total,"different_structures":source_variants,"caller_ms":float(Time.get_ticks_usec()-begin)/1000.,"live_ai":false}))
	if failures.is_empty():print("DYNAMIC_CURRICULUM PASS");quit(0)
	else:print("DYNAMIC_CURRICULUM FAIL ",failures.size());quit(1)

func test_objective_followup() -> void:
	var board:={"index":0,"title":"Electrical quantities","objective_curriculum":true,"steps":["Voltage is energy transferred per charge."],"required_fact_ids":["v"],"objective_ids":["voltage"]}
	var state:={"lecture_segment":0,"lecture_taught_facts":{}}
	var action:={"type":"explain","fact":board.steps[0],"offset":0,"count":1,"curriculum_fact":true,"objective_curriculum":true,"objective_ids":["voltage"],"expected_fact_id":"v","expected_fact_ids":["v"],"covered_fact_ids":["v"],"delivery_validated":true,"schedule_objective_check":true,"check_material":board.steps[0]}
	Plan.complete_action(state,0,action)
	check(not state.has("lecture_completed_segment") and state.lecture_taught_facts.has("v"),"Objective check was skipped at the delivery boundary")
	var followup:=Plan.next_action(board,state,{"id":"mr_bro"},"neutral")
	check(followup.type=="check" and followup.objective_followup=="check","Director repeated taught material instead of checking understanding")
	followup.delivery_validated=true
	Plan.complete_action(state,0,followup)
	check(state.lecture_completed_segment==0 and state.lecture_objective_understanding.voltage.status=="check_delivered_no_answer","An unanswered check was confused with mastery")
	var prompt:={"segment":0,"objective_ids":["voltage"],"objective_check":true,"material":board.steps[0]}
	Plan.record_understanding(state,prompt,["clarify"])
	check(not state.has("lecture_completed_segment") and state.lecture_objective_followup.mode=="review","Explicit confusion did not schedule a targeted review")
	var review:=Plan.next_action(board,state,{"id":"mr_bro"},"neutral")
	review.delivery_validated=true
	Plan.complete_action(state,0,review)
	check(state.lecture_completed_segment==0 and state.lecture_taught_facts.size()==1 and state.lecture_objective_understanding.voltage.status=="review_delivered","Targeted clarification altered original coverage")
	Plan.record_understanding(state,prompt,["clarify"])
	check(not state.has("lecture_objective_followup"),"Repeated clarification created an unbounded review loop")

func test_measurement_objectives(source: Dictionary,presentation: Dictionary) -> void:
	test_objective_followup()
	check(source.get("objective_model",false),"Equipment familiarization did not use the objective curriculum")
	check(source.objectives.size()>=5 and source.objectives.size()<=8,"Measurement lecture must contain meaningful connected objectives")
	check(source.facts.any(func(fact):return fact.kind=="formula" and "V = IR" in fact.text and "P = VI" in fact.text),"Week one lost the derivation and power relationship")
	check(not source.facts.any(func(fact):return fact.kind=="procedure" or "drawer" in str(fact.text).to_lower() or "click" in str(fact.text).to_lower()),"Equipment UI instructions entered mandatory lecture coverage")
	var recipe:=Validator.local_recipe(source,0)
	var split: Dictionary=recipe.duplicate(true)
	for i in split.segments.size():
		if split.segments[i].fact_ids.size()<2:continue
		var fragment: Dictionary=split.segments[i].duplicate(true)
		fragment.fact_ids=[split.segments[i].fact_ids.pop_back()]
		split.segments.insert(i+1,fragment)
		check(not Validator.normalize(JSON.stringify(split),source).get("ok",false),"Fragmented instructional objective was accepted")
		break
	var first: Dictionary=presentation.stages[0]
	var id: String=first.required_fact_ids[0]
	var state:={"lecture_segment":0}
	var reading:={"type":"independent_reading","executor":"static_slide","offset":0,"count":first.steps.size(),"curriculum_fact":true,"objective_curriculum":true,"delivery_validated":true,"expected_fact_id":id,"expected_fact_ids":[id],"covered_fact_ids":[id],"delivery_mode":"independent_material","delivery_method":"static_slide","material_presented":true}
	Plan.complete_action(state,0,reading)
	check(state.get("lecture_support_material",{}).has(id),"Independent support material was not recorded")
	check(not state.get("lecture_taught_facts",{}).has(id),"Independent reading falsely completed a core teaching objective")
	check(not Plan.completed_presentation(presentation,state).coverage_complete,"Independent reading opened the assessment")

func test_offline_build(provider: RefCounted) -> void:
	# Both real class starters pass ordinary_lecture to build independently of
	# the AI setting, even when the host supplied an old explicit duration.
	for course: Dictionary in provider.catalog():
		var project: Dictionary=provider.generate(str(course.id),1,"lecture",2,147)
		var ordinary:=preload("res://scripts/campus/academics/authored_assessment.gd").ordinary_lecture(project)
		check(ordinary,"Ordinary first-week fixture was classified as an exam")
		var original: Dictionary=provider.lesson_for_assignment(project,17)
		var built:=Plan.build(original,{},147,ordinary)
		var state:={"kind":"lecture","ordinary_lecture":ordinary,"ai_teaching":false,"teaching_seconds":17.0}
		check(Plan.coverage_driven(state,built),"Real offline build missed coverage mode: "+str(course.id))
		check(built.get("curriculum_provenance","")=="predefined","Offline build did not load permanent curriculum")
		check(float(built.get("duration_seconds",-1))==0.0 and float(built.get("duration",-1))==0.0,"Explicit legacy duration survived an ordinary lecture build")
		check(not Plan.advance_coverage(state,built),"An offline lecture advanced without teaching its required facts")
	# Separately configured native exam, extra and lab policies still use their
	# existing timed presentation builder; they are not ordinary lectures.
	for policy: Dictionary in [{"kind":"lecture","is_exam":true},{"kind":"lecture","official_curriculum_id":"midterm"},{"kind":"lab"}]:
		var project: Dictionary=provider.generate("ETY155",1,str(policy.kind),2,147)
		project.merge(policy,true)
		var ordinary:=preload("res://scripts/campus/academics/authored_assessment.gd").ordinary_lecture(project)
		var built:=Plan.build(provider.lesson_for_assignment(project,17),{},147,ordinary)
		check(not ordinary and not Plan.coverage_driven({"kind":policy.kind,"ordinary_lecture":ordinary,"ai_teaching":false},built),"Exam, extra or laboratory entered ordinary lecture coverage mode")
		check(not built.get("dynamic_curriculum",false) and float(built.get("duration_seconds",0))>0.,"Native exam/lab duration policy was removed")

func test_lab_curricula(provider: RefCounted) -> void:
	for course: Dictionary in provider.catalog():
		var code:=str(course.id)
		for week: Dictionary in provider.weeks(code,"lab"):
			var number:=int(week.week)
			var original: Dictionary=provider.lesson(code,number,"lab",420,2,147)
			original.kind="lab"
			var built:=Plan.build(original,{},147,true)
			var source: Dictionary=built.get("curriculum_source",{})
			var state:={"kind":"lab","ordinary_lab":true,"ai_teaching":false,"lecture_segment":0}
			check(Plan.coverage_driven(state,built),"Lab curriculum disabled %s:%d"%[code,number])
			check(built.get("curriculum_provenance","")=="trusted_local","Invalid lab curriculum %s:%d: %s"%[code,number,built.get("curriculum_error","")])
			check(source.get("kind","")=="lab","Lab source identity not preserved")
			check(not Plan.advance_coverage(state,built),"Untaught lab advanced to practical assessment")
			if code=="ELM253":
				check(int(source.get("content_week",0))==int(original.get("topic",number-1))+1,"AC lab schedule used incorrect theory topic")
	check(not Plan.ordinary_lab({"kind":"lab","week":1,"is_exam":true}),"Lab exam incorrectly enabled instructional coverage")
	check(not Plan.ordinary_lab({"kind":"lab","week":1,"official_curriculum_id":"extra"}),"Extra lab assessment incorrectly enabled instructional coverage")
	var material: Dictionary=provider.lesson("ELM253",1,"lecture",420,2,147)
	var first:=Plan.build(material,{},3,true)
	var used: Dictionary={}
	for stage in first.get("stages",[]):
		var title:=str(stage.title).to_lower()
		check(not used.has(title),"Duplicate fallback objective title: "+title)
		used[title]=true
		check(not Sources.is_procedural_instruction(str(stage.title)),"Instruction masquerades as an objective")
	var identity:=Plan.build(material,{},999,true)
	check(first.get("curriculum_recipe",{})==identity.get("curriculum_recipe",{}),"Fallback depends on session or teacher variation")

func test_grouped_material() -> void:
	var board:={"index":0,"title":"Measure voltage","steps":["Turn off the source.","Connect the voltmeter in parallel.","Set the correct range."],"required_fact_ids":["p1","p2","p3"],"trusted_facts":[{"kind":"procedure"},{"kind":"procedure"},{"kind":"procedure"}]}
	var state:={"lecture_segment":0,"_lecture_rng_seed":19}
	var action:=Plan.next_action(board,state,{"id":"mr_bro","traits":{}},"neutral")
	check(action.type=="independent_reading" and int(action.get("fact_span",0))==3,"Procedure steps were not grouped into independent material")
	var grounded:=Plan.grounded_delivery(board,action,"")
	var slide:=preload("res://scripts/campus/academics/lesson_board_state.gd").slide_for(board,action,0.)
	check(not slide.is_empty() and board.steps.all(func(step):return step in slide.text),"Grouped material lost source instructions")
	check(not str(board.steps[0]) in grounded.text,"Independent reading spoke the whole procedure")
	action.delivery_validated=grounded.validated;action.covered_fact_ids=grounded.fact_ids;action.delivery_method="static_slide"
	Plan.complete_action(state,0,action)
	check(state.get("lecture_taught_facts",{}).is_empty(),"Unpresented independent material was credited")
	action.material_presented=true
	Plan.complete_action(state,0,action)
	check(state.get("lecture_taught_facts",{}).size()==3,"Presented grouped material did not credit every source requirement")

func test_connected_explanation() -> void:
	var board:={"index":0,"title":"Resistor measurements","course_id":"ELM253","steps":["A resistor limits current.","Voltage is measured between two points.","Resistance is expressed in ohms."],"required_fact_ids":["a","b","c"],"trusted_facts":[{"kind":"concept"},{"kind":"concept"},{"kind":"concept"}],"capabilities":["explain"],"has_board":true,"participant_count":0}
	var person:={"id":"dr_volts","traits":{"teaching_effort":.9,"teaching_competence":.9},"knowledge_domains":{"electronics":.9},"activities":{"board":.9}}
	var grouped: Dictionary={}
	for seed in 64:
		var action:=Plan.next_action(board,{"lecture_segment":0,"_lecture_rng_seed":seed},person,"neutral")
		if int(action.get("fact_span",1))==3 and action.has("supporting_visual"):
			grouped=action;break
	check(not grouped.is_empty(),"A skilled teacher never combined a connected explanation and a source-backed drawing")
	if grouped.is_empty():return
	var receipt:=Plan.grounded_delivery(board,grouped,"")
	check(receipt.fact_ids==board.required_fact_ids and board.steps.all(func(step):return step in receipt.text),"Multi-fact delivery dropped a required statement")
	var display:=preload("res://scripts/campus/academics/lesson_board_state.gd").presentation_action(grouped,true)
	check(display.type=="draw_board" and display.get("symbol","")=="resistor","Concurrent narration lost its source illustration")
	# A forecast uses a real detached receipt and the same RNG as the director.
	board.steps.append_array(["A current meter is in series.","A voltmeter is in parallel."])
	board.required_fact_ids.append_array(["d","e"])
	board.trusted_facts.append_array([{"kind":"concept"},{"kind":"concept"}])
	var state:={"lecture_segment":0,"_lecture_rng_seed":19}
	var delivered:=Plan.next_action(board,state,person,"neutral")
	delivered.delivery_validated=true;delivered.covered_fact_ids=delivered.expected_fact_ids
	var before:=JSON.stringify(state)
	var forecast:=Plan.preview_next_action(board,state,person,"neutral",delivered)
	check(before==JSON.stringify(state),"Speculative preparation changed authoritative curriculum or RNG")
	if not forecast.is_empty():
		Plan.complete_action(state,0,delivered)
		var actual:=Plan.next_action(board,state,person,"neutral")
		check(actual.type==forecast.type and actual.fact==forecast.fact and actual.expected_fact_ids==forecast.expected_fact_ids,"Predicted cache key does not match the next teaching action")

func test_debug_export() -> void:
	var log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
	var id:="test-debug-export"
	log.record(id,"dialogue",{"api_key":"fixture_secret","text":"Bearer fixturesecret123456789","nested":{"access_token":"private_fixture"}})
	log.snapshot(id,{"Overview":{"phase":"lesson","segment":0},"Curriculum":{"title":"Test"}})
	log.finish_absent([])
	var exported: Dictionary=log.export_session(id)
	check(exported.get("ok",false),"Debug export failed")
	if exported.get("ok",false):
		var file:=FileAccess.open(str(exported.path)+".json",FileAccess.READ)
		check(file!=null,"JSON debug export was not created")
		if file!=null:
			var json:=file.get_as_text()
			file.close()
			check("dialogue" in json and "session_ended" in json,"Debug history was not retained")
			check(not "fixture_secret" in json and not "fixturesecret123456789" in json and not "private_fixture" in json,"Debug export leaked a credential fixture")
		DirAccess.remove_absolute(str(exported.path)+".json")
		DirAccess.remove_absolute(str(exported.path)+".txt")
	log._close_journal(log.sessions.get(id,{}))
	log.sessions.erase(id);log.order.erase(id)

func test_coverage(presentation: Dictionary) -> void:
	check(not Plan.coverage_driven({"kind":"lecture","ai_teaching":true,"ordinary_lecture":false},presentation),"Official exam/extra slot acquired ordinary lecture coverage rules")
	check(not Plan.coverage_driven({"kind":"lab","ai_teaching":true},presentation),"Laboratory acquired ordinary lecture coverage rules")
	var state:={"kind":"lecture","lecture_segment":0,"_lecture_rng_seed":19}
	var person:={"id":"mr_bro","traits":{"teaching_effort":.8}}
	var empty:=Plan.completed_presentation(presentation,state)
	check(empty.stages.is_empty() and not empty.coverage_complete,"Planned facts leaked into completed curriculum")
	var forged:={"kind":"lecture","lecture_segment":0,"lecture_completed_segment":0}
	check(not Plan.advance_coverage(forged,presentation) and not forged.has("lecture_completed_segment"),"A completion claim bypassed actual delivered knowledge")
	var cancelled_tested:=false
	for index in presentation.stages.size():
		state.lecture_segment=index
		var stage: Dictionary=presentation.stages[index].duplicate(true);stage.index=index
		var planned:=Segments.fallback(stage,person,state)
		check(planned.get("ok",false),"Local segment plan failed: "+str(planned.get("errors",[])))
		if not planned.get("ok",false):continue
		Segments.install(state,stage,planned.plan)
		var actions:=0
		while int(state.get("lecture_completed_segment",-1))!=index and actions<stage.steps.size()*10:
			var action:=Plan.next_action(stage,state,person,"neutral")
			check(not action.is_empty(),"No ready presentation for "+str(presentation.get("course_id",""))+":"+str(presentation.get("week",0))+" "+str(stage.get("title",""))+": "+str(state.get("lecture_segment_plans",{}).get(str(index),{}).get("presentation_errors",[])))
			if action.is_empty():break
			var grounded:=Plan.grounded_delivery(stage,action,"")
			if action.get("delivery_mode","")=="independent_material":action.delivery_method="static_slide";action.material_presented=true
			action.delivery_validated=grounded.validated;action.covered_fact_ids=grounded.fact_ids
			if not grounded.fact_ids.is_empty() and action.get("delivery_mode","")!="independent_material":
				check(str(action.fact) in grounded.text,"The validated teaching line did not actually contain its fact")
			if not cancelled_tested and not grounded.fact_ids.is_empty():
				state.lecture_delivery_pending={"serial":1,"segment":index,"action":action}
				check(not Plan.finish_delivery(state,1,true),"Cancelled teaching counted as delivered")
				check(state.get("lecture_taught_facts",{}).is_empty(),"Cancelled fact was credited")
				cancelled_tested=true
			state.lecture_delivery_pending={"serial":actions+2,"segment":index,"action":action}
			Plan.finish_delivery(state,actions+2,false)
			actions+=1
		check(int(state.get("lecture_completed_segment",-1))==index,"Question-only choices prevented curriculum completion")
	var completed:=Plan.completed_presentation(presentation,state)
	check(completed.coverage_complete,"Delivered required material was missing from assessment coverage")
	check(completed.taught_fact_ids.size()==presentation.curriculum_source.facts.size(),"Coverage did not preserve every trusted fact exactly once")
	var legacy:=state.duplicate(true)
	var legacy_id: String=presentation.curriculum_source.facts[0].id
	legacy.lecture_taught_facts[legacy_id]=true
	var migrated:=Plan.completed_presentation(presentation,legacy)
	check(migrated.coverage_complete and legacy_id in migrated.delivery_unspecified_fact_ids,"Legacy completion flag lost its delivered coverage")
	check(legacy_id not in migrated.explained_fact_ids and legacy_id not in migrated.independent_fact_ids and legacy_id not in migrated.read_aloud_fact_ids,"Legacy completion invented an unrecorded teaching method")
	legacy.lecture_taught_facts[legacy_id]=false
	var incomplete:=Plan.completed_presentation(presentation,legacy)
	check(not incomplete.coverage_complete and legacy_id not in incomplete.taught_fact_ids,"An explicitly incomplete legacy flag counted as taught")
	var first: Dictionary=presentation.stages[0].duplicate(true);first.index=0
	var action:={"type":"explain","fact":first.steps[0],"expected_fact_id":first.required_fact_ids[0]}
	var invalid:=Plan.grounded_delivery(first,action,"The new answer is 987654321 amperes.")
	check(invalid.fallback and "987654321" not in invalid.text,"Unverified numerical content was credited")
	var equation_board:={"text":"V = IR and I = V/R. V = 12 V and R = 1000 Ω.","formulas":"V = IR; I = V/R"}
	var equation_action:={"type":"explain","fact":"V = IR","expected_fact_id":"fact:ohm"}
	var wrong_equation:=Plan.grounded_delivery(equation_board,equation_action,"Use I = R/V for this resistor.")
	check(wrong_equation.fallback and "I = R/V" not in wrong_equation.text,"An invented equation passed by reusing trusted quantities")
	var correct_equation:=Plan.grounded_delivery(equation_board,equation_action,"Use V = IR for this resistor.")
	check(not correct_equation.fallback,"An exact trusted formula was unnecessarily rejected")

func test_dependencies(source: Dictionary) -> void:
	var recipe:=Validator.local_recipe(source,34)
	var broken:=recipe.duplicate(true)
	broken.segments.reverse()
	check(not Validator.validate(JSON.stringify(broken),source).get("ok",false),"Reversed prerequisite order was accepted")
	var bad_depth:=recipe.duplicate(true);bad_depth.segments[0].educational_depth=[]
	check(not Validator.validate(JSON.stringify(bad_depth),source).get("ok",false),"Weakened educational depth was accepted")
	var off_topic:=recipe.duplicate(true);off_topic.segments[0].title="Bananas from Neptune"
	check(not Validator.validate(JSON.stringify(off_topic),source).get("ok",false),"Unrelated generated topic accepted")

func test_permanent_reload(source: Dictionary) -> void:
	var loaded:=Predefined.from_source(source)
	check(loaded.get("ok",false) and loaded.get("provenance","")=="predefined","Permanent curriculum failed its source validation")
	var changed:=source.duplicate(true);changed.source_version="changed"
	var newer:=Predefined.from_source(changed)
	check(newer.get("ok",false) and newer.get("source_version","")=="changed","Permanent curriculum reused a stale cached source")

func test_topic_coherence(original: Dictionary) -> void:
	var source:=original.duplicate(true)
	source.erase("objective_model") # Exercise legacy lab coherence independently.
	source.erase("predefined_curriculum")
	source.objectives=[source.objectives[0]]
	var objective: String=source.objectives[0].id
	var first:={"id":"fact:potential","text":"Voltage compares electrical potentials between two nodes.","kind":"concept","topic":"potential difference","concepts":["voltage"],"requires":[],"established":[],"objective_ids":[objective],"depth":["definition"],"resources":{}}
	var second:={"id":"fact:triangle","text":"Trigonometry compares the lengths of sides in a triangle.","kind":"concept","topic":"triangle ratios","concepts":["trigonometry"],"requires":[],"established":[],"objective_ids":[objective],"depth":["definition"],"resources":{}}
	source.facts=[first,second]
	var recipe:=Validator.local_recipe(source,3)
	check(Validator.validate(JSON.stringify(recipe),source).get("ok",false),"Separate legitimate topics were rejected")
	var merged: Dictionary=recipe.segments[0].duplicate(true)
	merged.fact_ids=[first.id,second.id];merged.completion_requirements=merged.fact_ids.duplicate()
	recipe.segments=[merged]
	var rejected:=Validator.validate(JSON.stringify(recipe),source)
	check(not rejected.get("ok",false) and "disconnected" in str(rejected.get("reason","")),"A source-matching label admitted an unrelated second concept")
	var related:=first.duplicate(true);related.id="fact:reference";related.text="A named reference fixes the zero for a voltage comparison.";related.requires=[first.id]
	source.facts.append(related);merged.fact_ids.append(related.id);merged.completion_requirements=merged.fact_ids.duplicate()
	check(not Validator.validate(JSON.stringify(recipe),source).get("ok",false),"One connected pair hid another disconnected fact")
	second.id="fact:resistance";second.text="Resistance relates the current through a resistor to its voltage.";second.topic="resistance relationship";second.concepts=["resistance"];second.requires=[first.id]
	source.facts=[first,second]
	recipe=Validator.local_recipe(source,3);merged=recipe.segments[0].duplicate(true)
	merged.fact_ids=[first.id,second.id];merged.completion_requirements=merged.fact_ids.duplicate();recipe.segments=[merged]
	check(Validator.validate(JSON.stringify(recipe),source).get("ok",false),"A real prerequisite relationship could not connect different source topics")

func test_selection() -> void:
	var source:={"index":0,"title":"A resistor","text":"A resistor limits electric current.","steps":["A resistor limits electric current."],"participant_count":3,"has_board":true,"physical_demo_available":true}
	var distributions:={}
	var varied:={}
	for id in ["mr_bro","stanley","dr_volts","brian","mr_stone","ms_bird_heart"]:
		var counts:={};var sequences:={}
		for seed_value in 200:
			var state:={"_lecture_rng_seed":seed_value+1};var sequence: Array=[]
			for round_id in 8:
				var action:=Plan.next_action(source,state,{"id":id,"traits":{}},"neutral")
				counts[action.type]=int(counts.get(action.type,0))+1;sequence.append(action.type)
				Plan.complete_action(state,0,action)
			sequences["|".join(sequence)]=true
		check(sequences.size()>170,"Minisegment selection is repetitive for "+id)
		distributions[id]=counts;varied[id]=sequences.size()
	check(int(distributions.dr_volts.get("physical_demo",0))>int(distributions.stanley.get("physical_demo",0))*2,"Scientific and traditional teachers did not have distinct demonstration frequencies")
	check(int(distributions.brian.get("directed_question",0))>int(distributions.ms_bird_heart.get("directed_question",0)),"Teacher questioning profiles are indistinguishable")
	print("DYNAMIC_SELECTION_METRICS ",JSON.stringify({"draws":9600,"counts":distributions,"unique_sequences":varied}))

func test_extensions() -> void:
	var registry=preload("res://scripts/campus/academics/teaching_actions.gd")
	check(not registry.register("unsafe_example",{"executor":"execute_code","prompt":"Run arbitrary generated code now."}),"Untrusted executor registration was accepted")
	check(registry.register("precise_explanation",{"executor":"explain","prompt":"Explain the trusted relationship with a precise local example.","base_weight":.4}),"Developer teaching alias could not be registered")
	check(not registry.register("animated_explanation",{"executor":"procedural_animation","prompt":"Explain the registered trusted procedural animation.","base_weight":.2}),"Animation was registered without an implemented project callback")
	var callback:=func(action: Dictionary,context: Dictionary)->bool:return action.get("type","")=="animated_explanation" and context.get("resource_ready",false)
	check(registry.register("animated_explanation",{"executor":"procedural_animation","prompt":"Explain the registered trusted procedural animation.","base_weight":.2,"play":callback}),"Procedural animation extension hook is absent")
	check(not registry.eligible("animated_explanation",{}),"Animation became available without an explicitly supported resource")
	check(registry.eligible("animated_explanation",{"procedural_animation_available":true}),"Supported animation remained unavailable")
	check(not await registry.play({"type":"animated_explanation"},{}),"A failed animation reported successful playback")
	check(await registry.play({"type":"animated_explanation"},{"resource_ready":true}),"Registered procedural playback did not return its actual result")
	check(Plan.action_prompt({"type":"precise_explanation","executor":"explain"}).begins_with("Explain the trusted relationship"),"Registered action lost its trusted prompt")
	check(Sources.register_required_topic("ETY155",1,{"id":"reference_practice","title":"Reference point consistency","text":"A named voltage reference keeps comparisons between points consistent.","after":["foundation:voltage"]}),"Developer curriculum topic could not be registered")
	var lesson:=Provider.new().lesson("ETY155",1,"lecture",420,0,147)
	var source:=Sources.build(lesson)
	check(source.errors.is_empty() and source.facts.any(func(fact):return str(fact.id).begins_with("objective:ETY155:1:extension-reference_practice:")),"Registered required topic did not enter trusted curriculum coverage")
	var recipe:=Validator.local_recipe(source,17)
	check(Validator.validate(JSON.stringify(recipe),source).get("ok",false),"Registered topic cannot participate in validated curriculum generation")
	Sources.additional_topics.clear()
	registry.unregister("precise_explanation");registry.unregister("animated_explanation")
