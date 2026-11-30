extends SceneTree

const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Assessment=preload("res://scripts/campus/academics/ai_assessment_plan.gd")
const CourseProvider=preload("res://scripts/campus/courses/course_provider.gd")
const TeachingBoard=preload("res://scripts/campus/academics/teaching_board.gd")
const PracticeRound=preload("res://scripts/campus/academics/classroom_events/practice_round.gd")
const EventService=preload("res://scripts/campus/academics/classroom_events/service.gd")

class PowerAssessmentProvider extends Node:
	var busy:=false
	var allowed:=false
	var energy:=false
	func ready_for_class() -> bool:return true
	func respond_class_plan(request: String,_timeout: float) -> Dictionary:
		if energy:
			allowed=request.contains('"dc_energy_application":true')
			return {"ok":true,"text":'{"focus":"method","scenarios":[37,526,1044],"calculation":{"type":"dc_energy","volts":12,"milliamps":200,"seconds":60,"answer":999}}'}
		allowed=request.contains('"dc_power_application":true')
		return {"ok":true,"text":'{"focus":"method","scenarios":[37,526,1044],"calculation":{"type":"dc_power","volts":12,"milliamps":200,"answer":999}}'}

class ConceptReviewer extends Node:
	var response: String='{"decisions":[{"index":0,"valid":true}]}'
	func respond_class_plan(_request: String,_timeout: float) -> Dictionary:return {"ok":true,"text":response}

class AuthoredAssessmentProvider extends Node:
	var busy:=false
	var calls:=0
	func ready_for_class() -> bool:return true
	func respond_class_plan(_request: String,_timeout: float) -> Dictionary:
		calls+=1
		if calls==1:return {"ok":true,"text":'{"focus":"method","scenarios":[37,526,1044],"concepts":[{"source":0,"prompt":"What unit measures electrical resistance?","standalone":true,"blank":"ohms","distractors":["volts","watts","amperes"]}]}'}
		return {"ok":true,"text":'{"decisions":[{"index":0,"valid":true}]}'}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var activity:={"kind":"lecture","ai_teaching":true}
	var presentation:={"stages":[
		{"title":"Current","class_objective":"concept","duration_seconds":30.,"steps":["Definition","Units"]},
		{"title":"Voltage","class_objective":"concept","duration_seconds":30.,"text":"Potential difference"}]}
	var course_sections:=Plan.build({"stages":[{"title":"Opening"},{"title":"Theory","text":"Define current.\nState the units."},{"title":"Review"}]}, {}, 0)
	var dynamic_sections:=Plan.build({"stages":[{"title":"Opening"},{"title":"Theory","text":"Define current.\nState the units."},{"title":"Review"}]}, {}, 0, true)
	if dynamic_sections.stages.size()!=3 or dynamic_sections.stages.any(func(stage):return stage.get("class_objective")=="check"):
		push_error("Dynamic lectures must not insert mandatory check segments.")
		quit(1)
		return
	if not verify_action_variety():
		push_error("Teaching actions did not vary while preserving the current fact.")
		quit(1)
		return
	var checks: Array=course_sections.stages.filter(func(stage: Dictionary):return stage.get("class_objective","")=="check")
	if checks.is_empty() or checks[0].has("steps") or Plan.next_action(checks[0],{},{},"steady").type!="check":
		push_error("Understanding checks must use their own prompt.")
		quit(1)
		return
	if course_sections.stages[1].steps!=["Define current.","State the units."] or not verify(activity,presentation) or not verify_generated_boundaries(presentation) or not verify_assessment() or not verify_course_power_assessment() or not await verify_standalone_review() or not await verify_board_note():
		push_error("Lecture coverage or stage release failed")
		quit(1)
		return
	print("LECTURE_COVERAGE PASS")
	quit()

func verify_standalone_review() -> bool:
	var evidence: Array[String]=["Electrical resistance is measured in ohms."]
	var draft:={"source":0,"prompt":"What unit measures electrical resistance?","standalone":true,"blank":"ohms","distractors":["volts","watts","amperes"]}
	if not Assessment.compile_concepts([draft],evidence).is_empty():return false
	var reviewer:=ConceptReviewer.new()
	root.add_child(reviewer)
	var approved: Array=await Assessment._verify_standalone(reviewer,[draft],evidence)
	var questions:=Assessment.compile_concepts(approved,evidence,2,true)
	if questions.size()!=1 or questions[0].prompt!=draft.prompt or questions[0].options[questions[0].answer]!="ohms":
		reviewer.queue_free();return false
	reviewer.response='{"decisions":[{"index":0,"valid":false}]}'
	if not (await Assessment._verify_standalone(reviewer,[draft],evidence)).is_empty():
		reviewer.queue_free();return false
	reviewer.response='{"decisions":[{"index":0,"valid":true},{"index":0,"valid":true}]}'
	var rejected: Array=await Assessment._verify_standalone(reviewer,[draft],evidence)
	reviewer.queue_free()
	if not rejected.is_empty():return false
	var provider:=AuthoredAssessmentProvider.new()
	root.add_child(provider)
	var state:={}
	var lesson:={"stages":[{"text":evidence[0]}]}
	Assessment.plan(provider,state,{"kind":"lecture","course_id":"ELM253"},{},func():return true,lesson)
	var approved_plan: Dictionary=state.get("approved",{})
	provider.queue_free()
	return provider.calls==2 and approved_plan.get("concepts",[]).size()==1 and approved_plan.concepts[0].prompt==draft.prompt

func verify_action_variety() -> bool:
	var board:={"class_objective":"concept","index":0,"steps":["Definition","Units"],"formulas":"I = V / R"}
	var teacher:={"id":"dr_volts","activities":{"board":.8},"traits":{"creativity":.85,"demonstrations":.8}}
	var actions: Dictionary={}
	for i in 400:
		var action:=Plan.next_action(board,{},teacher,"steady")
		if action.fact!="Definition" or action.offset!=0:return false
		actions[action.type]=true
	if not ["teacher_example","write_board","comparison","misconception","personal_story","static_slide","prediction","check"].all(func(kind: String):return actions.has(kind)):return false
	var state:={}
	Plan.complete_action(state,0,{"type":"prediction","offset":0,"count":2})
	if state.lecture_covered_facts!=0 or state.has("lecture_completed_segment"):return false
	Plan.complete_action(state,0,{"type":"check","offset":0,"count":2})
	for attempt in 100:
		if Plan.next_action(board,state,teacher,"steady").type in ["prediction","check"]:return false
	var delivery:={"lecture_delivery_pending":{"serial":12,"segment":0,"action":{"type":"explain","offset":0,"count":2}}}
	if Plan.finish_delivery(delivery,11,false) or not delivery.has("lecture_delivery_pending"):return false
	if Plan.finish_delivery(delivery,12,true) or delivery.has("lecture_covered_facts"):return false
	delivery.lecture_delivery_pending={"serial":13,"segment":0,"action":{"type":"explain","offset":0,"count":2}}
	if not Plan.finish_delivery(delivery,13,false) or delivery.lecture_covered_facts!=1:return false
	var first:={"_lecture_rng_seed":414}
	var second:={"_lecture_rng_seed":414}
	for attempt in 30:
		var a:=Plan.next_action(board,first,teacher,"steady")
		var b:=Plan.next_action(board,second,teacher,"steady")
		if a.type!=b.type:return false
		Plan.complete_action(first,0,a)
		Plan.complete_action(second,0,b)
	return true

func verify(activity: Dictionary,presentation: Dictionary) -> bool:
	if not Plan.coverage_driven(activity,presentation) or Plan.advance_coverage(activity,presentation):return false
	var first:=Plan.current_stage(activity,presentation)
	activity.lecture_focus_slide={"segment":0,"text":"Current = charge per unit time"}
	if Plan.current_stage(activity,presentation).get("focus_slide","")!="Current = charge per unit time":return false
	var action:=Plan.next_action(first,activity,{},"steady")
	if action.fact!="Definition":return false
	Plan.complete_action(activity,0,action)
	for attempt in 3:
		if int(activity.get("lecture_covered_facts",0))!=0:break
		action=Plan.next_action(first,activity,{},"steady")
		Plan.complete_action(activity,0,action)
	if Plan.advance_coverage(activity,presentation) or Plan.current_stage(activity,presentation).index!=0:return false
	action=Plan.next_action(first,activity,{},"steady")
	if action.fact!="Units":return false
	Plan.complete_action(activity,0,action)
	for attempt in 3:
		if int(activity.get("lecture_covered_facts",0))!=1:break
		action=Plan.next_action(first,activity,{},"steady")
		Plan.complete_action(activity,0,action)
	if Plan.advance_coverage(activity,presentation):return false
	var second:=Plan.current_stage(activity,presentation)
	if second.index!=1 or second.board_history.size()!=1 or second.has("focus_slide"):return false
	action=Plan.next_action(second,activity,{},"steady")
	if action.fact!="Potential difference" or Plan.advance_coverage(activity,presentation):return false
	Plan.complete_action(activity,1,action)
	for attempt in 3:
		if int(activity.get("lecture_completed_segment",-1))==1:break
		action=Plan.next_action(second,activity,{},"steady")
		Plan.complete_action(activity,1,action)
	return Plan.advance_coverage(activity,presentation)

func verify_generated_boundaries(presentation: Dictionary) -> bool:
	var generated:=presentation.duplicate(true)
	if Plan.apply_curriculum(generated,'{"segment_ends":[[1],[1]]}') or generated!=presentation:return false
	if Plan.apply_curriculum(generated,'{"segment_ends":[[2,1],[1]]}') or generated!=presentation:return false
	if not Plan.apply_curriculum(generated,'{"segment_ends":[[1,2],[1]]}'):return false
	var stages: Array=generated.stages
	if stages.size()!=3 or stages[0].steps!=["Definition"] or stages[1].steps!=["Units"] or stages[2].text!="Potential difference":return false
	var personalized:=presentation.duplicate(true)
	if not Plan.apply_curriculum(personalized,'{"segment_ends":[[2],[1]],"supplement_after":0}',"dr_volts"):return false
	return personalized.stages.size()==3 and personalized.stages[0].steps==["Definition","Units"] and personalized.stages[1].supplementary and personalized.stages[1].text=="Definition" and personalized.stages[2].title=="Voltage"

func verify_assessment() -> bool:
	var evidence:=Assessment.curriculum_evidence({"stages":[
		{"text":"Electrical resistance is measured in ohms."},
		{"text":"Electrical current is measured in amperes. The reference current is 0.25 amperes."},
		{"class_objective":"check","text":"This review prompt should not be a source."}]})
	var drafts: Array=[
		{"source":0,"blank":"ohms","distractors":["volts","watts","amperes"]},
		{"source":1,"blank":"amper","distractors":["grams","joules","tesla"]}]
	var questions:=Assessment.compile_concepts(drafts,evidence)
	if evidence.size()!=3 or evidence[2]!="The reference current is 0.25 amperes." or questions.size()!=1 or questions[0].options[questions[0].answer]!="ohms" or "ohms" in questions[0].prompt:return false
	var explanations:=Assessment.compile_explanations([{"prompt":"Explain how resistance is measured.","sources":[0]}],evidence)
	if explanations.size()!=1 or explanations[0].rubric!=[evidence[0]]:return false
	if not Assessment.compile_explanations([{"prompt":"Explain this invented topic.","sources":[99]}],evidence).is_empty():return false
	var connected:=Assessment.compile_explanations([
		{"prompt":"Explain this invented topic.","sources":[99]},
		{"prompt":"Explain current and resistance measurements.","sources":[0,1,2]},
		{"prompt":"EXPLAIN CURRENT AND RESISTANCE MEASUREMENTS.","sources":[0]},
		{"prompt":"Explain the reference current.","sources":[2]}],evidence)
	if connected.size()!=2 or connected[0].rubric!=evidence or connected[1].rubric!=[evidence[2]]:return false
	var quiz:=PracticeRound.new()
	quiz.private_assignment={"course_id":"ETY155","questions":[]}
	if not quiz.use_quiz_question(questions[0],1) or quiz.public_question.has("answer") or quiz.public_question.options[3]!="ohms":return false
	quiz.mode="quiz";quiz.event_id="choice-test";quiz.deadline=30.
	var uncertain:="student"
	while posmod(hash([uncertain,quiz.event_id,quiz.question_index]),10000)==0:uncertain+="x"
	quiz.present[uncertain]=true
	if quiz.simulate_quiz_answer(uncertain,0.0,10.)!="accepted" or quiz.submissions[uncertain].correct:return false
	if CourseProvider.grade(quiz.private_assignment,{"0":"3"}).score!=100.:return false
	if not CourseProvider.grade({"questions":[{"answer_type":"explanation"}]},{"0":"A reason"}).has("error"):return false
	var lesson:={"stages":[{"title":"Resistance","class_objective":"concept","text":evidence[0],"duration_seconds":30.}]}
	if not Plan.apply_curriculum(lesson,'{"segment_ends":[[1]],"quiz":{"source":0,"blank":"ohms","distractors":["volts","watts","amperes"]}}'):return false
	if not lesson.has("private_classroom_quiz") or Plan.current_stage({},lesson).has("private_classroom_quiz"):return false
	var quiz_lesson:={"stages":[{"title":"Resistance","class_objective":"concept","text":evidence[0],"duration_seconds":30.},{"title":"Current","class_objective":"concept","text":evidence[1],"duration_seconds":30.}]}
	var quiz_plan:={"segment_ends":[[1],[1]],"quizzes":[{"source":0,"prompt":"Which unit measures electrical resistance?","blank":"ohms","distractors":["volts","watts","amperes"]},{"source":1,"prompt":"Which unit measures electrical current?","blank":"amperes","distractors":["volts","watts","ohms"]}]}
	if not Plan.apply_curriculum(quiz_lesson,JSON.stringify(quiz_plan)):return false
	if quiz_lesson.get("private_classroom_quizzes",[]).size()!=2 or not quiz_lesson.private_classroom_quizzes[0].prompt.begins_with("Which unit"):return false
	if not Assessment.compile_concepts([{"source":0,"prompt":"Why are ohms used for resistance?","blank":"ohms","distractors":["volts","watts","amperes"]}],evidence).is_empty():return false
	var eligible:=EventService.available_generated_quizzes(quiz_lesson,[evidence[0]],[])
	if eligible.size()!=1 or eligible[0].explanation!=evidence[0]:return false
	var used:=[EventService._quiz_identity(eligible[0])]
	eligible=EventService.available_generated_quizzes(quiz_lesson,[evidence[0],evidence[1]],used)
	if eligible.size()!=1 or eligible[0].explanation!=evidence[1]:return false
	var short_answers:=Assessment.compile_concepts([{"format":"short_answer","source":1,"blank":"amperes"}],evidence)
	if short_answers.size()!=1 or short_answers[0].answer!="amperes":return false
	var term_project:={"questions":short_answers}
	if CourseProvider.grade(term_project,{"0":" AMPERES "}).score!=100. or CourseProvider.grade(term_project,{"0":"volts"}).score!=0.:return false
	var calculation:=Assessment.compile_ohms_law({"volts":12,"ohms":15000,"answer":999})
	if calculation.is_empty() or not is_equal_approx(float(calculation.answer),.0008) or not Assessment.compile_ohms_law({"volts":12,"ohms":0}).is_empty():return false
	if CourseProvider.grade({"questions":[calculation]},{"0":"0.8 mA"}).score!=100.:return false
	var voltage:=Assessment.compile_ohms_law({"volts":12,"ohms":15000,"find":"voltage"})
	var resistance:=Assessment.compile_ohms_law({"volts":12,"ohms":15000,"find":"resistance"})
	if CourseProvider.grade({"questions":[voltage,resistance]},{"0":"12 V","1":"15 kΩ"}).score!=100.:return false
	var power_lesson:={"stages":[{"text":"Use P = V × I to calculate DC power."}]}
	if not Assessment.taught_dc_power({"kind":"lecture","course_id":"ETY155"},power_lesson) or Assessment.taught_dc_power({"kind":"lab","course_id":"ETY155"},power_lesson):return false
	var power:=Assessment.compile_dc_power({"volts":12,"milliamps":200,"answer":999})
	var private_question:={"answer_type":"explanation","prompt":"Explain","rubric":["criterion"],"answer":"reference","options":[]}
	var private_copy:=CourseProvider.public_copy({"questions":[private_question]})
	if private_copy.questions[0].has("rubric") or not private_question.has("rubric"):return false
	if power.is_empty() or CourseProvider.grade({"questions":[power]},{"0":"2.4 W"}).score!=100. or not Assessment.compile_dc_power({"volts":12,"milliamps":0}).is_empty():return false
	var dc_project:={"course_id":"ETY155","kind":"lecture"}
	var dc_lesson:=CourseProvider.lesson("ETY155",1)
	var dc_diagrams:=Assessment.diagram_questions(dc_project,Plan.build(dc_lesson,{},17))
	if dc_diagrams.size()!=1 or not dc_diagrams.has("R") or not Assessment.diagram_questions(dc_project,dc_lesson).is_empty():return false
	if CourseProvider.grade({"questions":[dc_diagrams.R]},{"0":"12 V"}).score!=100. or not CourseProvider.public_copy({"questions":[dc_diagrams.R]}).questions[0].has("diagram"):return false
	var project:={"questions":questions}
	return CourseProvider.grade(project,{"0":"0"}).score==100. and CourseProvider.grade(project,{"0":"1"}).score==0. and not CourseProvider.public_copy(project).questions[0].has("answer")

func verify_course_power_assessment() -> bool:
	var week:=0
	for row: Dictionary in CourseProvider.dc_content():
		if str(row.formulas).contains("P = VI"):
			week=int(row.week)
			break
	if week==0:return false
	var provider:=preload("res://scripts/campus_course_provider.gd").new()
	var assignment:=provider.generate("ETY155",week,"lecture",2,872)
	var lesson:=provider.lesson_for_assignment(assignment)
	var client:=PowerAssessmentProvider.new()
	root.add_child(client)
	# Waiting behind another request must not consume the assessment request's
	# timeout or silently replace the authored assessment with a standard one.
	client.busy=true
	var state:={"started_at":Time.get_ticks_msec()-60000}
	if not Assessment.plan(client,state,assignment,lesson.stages[-1],func():return true,lesson).is_empty() or state.has("approved"):
		client.queue_free()
		return false
	client.busy=false
	Assessment.plan(client,state,assignment,lesson.stages[-1],func():return true,lesson)
	var approved: Dictionary=state.get("approved",{})
	var accepted: bool=client.allowed and approved.get("concepts",[]).size()==1
	client.queue_free()
	if not accepted:return false
	var generated:=Assessment.compile(provider,assignment,approved,"test-student")
	if generated.is_empty():return false
	var power: Dictionary=generated.questions[-1]
	if not is_equal_approx(float(power.answer),2.4) or power.unit!="W" or provider.public_copy(generated).questions[-1].has("answer"):return false
	var full_plan: Dictionary=approved.duplicate(true)
	full_plan.concepts=[]
	for i in 5:
		var question: Dictionary=Assessment.compile_dc_power({"volts":12.+i,"milliamps":200.})
		full_plan.concepts.append(question)
	var authored:=Assessment.compile(provider,assignment,full_plan,"test-student")
	if not authored.get("ai_authored_assessment",false) or authored.questions.size()!=5 or not is_equal_approx(float(authored.questions[0].answer),2.4):return false
	if provider.public_copy(authored).questions.any(func(question):return question.has("answer")):return false
	var sparse_plan: Dictionary=full_plan.duplicate(true)
	sparse_plan.concepts=sparse_plan.concepts.slice(0,4)
	var sparse:=Assessment.compile(provider,assignment,sparse_plan,"test-student")
	if sparse.get("ai_authored_assessment",false) or sparse.questions.size()<=4:return false
	var energy_client:=PowerAssessmentProvider.new()
	energy_client.energy=true
	root.add_child(energy_client)
	var energy_state:={}
	Assessment.plan(energy_client,energy_state,assignment,lesson.stages[-1],func():return true,lesson)
	var energy_plan: Dictionary=energy_state.get("approved",{})
	var permitted:=energy_client.allowed
	energy_client.queue_free()
	if not permitted or energy_plan.get("concepts",[]).size()!=1:return false
	var energy_question: Dictionary=energy_plan.concepts[0]
	return energy_question.unit=="J" and CourseProvider.grade({"questions":[energy_question]},{"0":"144 J"}).score==100.

func verify_board_note() -> bool:
	var board:=TeachingBoard.new()
	root.add_child(board)
	board.set_room_active(true)
	board.show_board_note({"id":"section:0","text":"Resistance is measured in ohms.","duration":.1,"finish_at":Time.get_unix_time_from_system()+.1})
	var started_hidden:=board.written_note.visible_ratio<1.
	await create_timer(.2).timeout
	var completed:=board.written_note.visible_ratio==1.
	board.show_board_note({"id":"section:0:erase","text":"Resistance is measured in ohms.","duration":.1,"finish_at":Time.get_unix_time_from_system()+.1,"erasing":true})
	await create_timer(.2).timeout
	var wiped:=board.written_note.visible_ratio==0.
	board.show_board_note({})
	await create_timer(.55).timeout
	var erased:=board.written_note.text.is_empty()
	var trace:=Plan.diagram_trace({"diagram":{"kind":"triangle","vertices":[{"x":0,"y":0},{"x":4,"y":0},{"x":4,"y":3}]}})
	board.show_board_note({"id":"triangle","trace":trace,"duration":.1,"finish_at":Time.get_unix_time_from_system()+.1})
	await create_timer(.2).timeout
	var traced:=trace.size()==4 and trace[0]==trace[3] and board.drawn_note.points==trace
	board.show_board_note({"id":"triangle:erase","trace":trace,"duration":.1,"finish_at":Time.get_unix_time_from_system()+.1,"erasing":true})
	await create_timer(.2).timeout
	var trace_erased:=board.drawn_note.points.is_empty()
	var resistor:=Plan.diagram_trace({"diagram":{"kind":"netlist","parts":[{"kind":"V"},{"kind":"R","id":"R1"}]}})
	var circuit:=Plan.diagram_trace({"diagram":{"kind":"netlist","parts":[{"kind":"V","a":"p","b":"g"},{"kind":"R","a":"g","b":"p"}]}})
	var waveform:=Plan.diagram_trace({"diagram":{"kind":"graph","domain":[0,4],"range":[-1,1],"function":{"kind":"sin","period":4}}})
	var graph_ok:=waveform.size()==65 and waveform[16].is_equal_approx(Vector2(-75.,-66.)) and waveform[48].is_equal_approx(Vector2(75.,66.))
	var second:=Plan.additional_graph_traces({"diagram":{"kind":"graph","domain":[0,4],"range":[-1,1],
		"function":{"kind":"sin","period":4},"curves":[{"kind":"cos","period":4}]}})
	board.show_board_note({"id":"two-curves","trace":waveform,"extra_traces":second,"duration":1.,"finish_at":0.})
	var separate:=second.size()==1 and board.drawn_note.points==waveform and board.extra_lines.size()==1 and board.extra_lines[0].points==second[0]
	board.show_board_note({"id":"equation","text":"V = I / R^2","duration":10.,"finish_at":Time.get_unix_time_from_system()+5.})
	var notation: Dictionary=board.written_equation.ast
	var formatted: bool=not board.written_note.visible and board.equation_clip.visible and notation.get("op","")=="equation" and notation.args[1].op=="div" and notation.args[1].args[1].op=="pow" and board.equation_clip.size.x<board.written_equation.size.x
	formatted=formatted and board.stroke_gesture()=="write_board" and board.stroke_target().distance_to(TeachingBoard.trace_local_position(Vector2.ZERO))<.04
	board.show_board_note({"id":"equation:erase","text":"V = I / R^2","duration":.1,"finish_at":Time.get_unix_time_from_system()+.1,"erasing":true})
	await create_timer(.2).timeout
	formatted=formatted and not board.equation_clip.visible
	board.free()
	return started_hidden and completed and wiped and erased and traced and trace_erased and graph_ok and separate and formatted and resistor.size()==12 and resistor[0].y==0. and resistor[-1].y==0. and circuit.size()>resistor.size() and circuit[0]==circuit[-1]
