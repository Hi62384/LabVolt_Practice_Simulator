extends SceneTree

const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Assessment=preload("res://scripts/campus/academics/ai_assessment_plan.gd")
const CourseProvider=preload("res://scripts/campus/courses/course_provider.gd")
const TeachingBoard=preload("res://scripts/campus/academics/teaching_board.gd")
const PracticeRound=preload("res://scripts/campus/academics/classroom_events/practice_round.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var activity:={"kind":"lecture","ai_teaching":true}
	var presentation:={"stages":[
		{"title":"Current","class_objective":"concept","duration_seconds":30.,"steps":["Definition","Units"]},
		{"title":"Voltage","class_objective":"concept","duration_seconds":30.,"text":"Potential difference"}]}
	var course_sections:=Plan.build({"stages":[{"title":"Opening"},{"title":"Theory","text":"Define current.\nState the units."},{"title":"Review"}]}, {}, 0)
	if not verify_action_variety():
		push_error("Teaching actions did not vary while preserving the current fact.")
		quit(1)
		return
	var checks: Array=course_sections.stages.filter(func(stage: Dictionary):return stage.get("class_objective","")=="check")
	if checks.is_empty() or checks[0].has("steps") or Plan.next_action(checks[0],{},{},"steady").type!="check":
		push_error("Understanding checks must use their own prompt.")
		quit(1)
		return
	if course_sections.stages[1].steps!=["Define current.","State the units."] or not verify(activity,presentation) or not verify_generated_boundaries(presentation) or not verify_assessment() or not await verify_board_note():
		push_error("Lecture coverage or stage release failed")
		quit(1)
		return
	print("LECTURE_COVERAGE PASS")
	quit()

func verify_action_variety() -> bool:
	var board:={"class_objective":"concept","index":0,"steps":["Definition","Units"],"formulas":"I = V / R"}
	var teacher:={"id":"dr_volts","activities":{"board":.8},"traits":{"creativity":.85,"demonstrations":.8}}
	var actions: Dictionary={}
	for i in 400:
		var action:=Plan.next_action(board,{},teacher,"steady")
		if action.fact!="Definition" or action.offset!=0:return false
		actions[action.type]=true
	return ["teacher_example","write_board","comparison","misconception","personal_story","static_slide"].all(func(kind: String):return actions.has(kind))

func verify(activity: Dictionary,presentation: Dictionary) -> bool:
	if not Plan.coverage_driven(activity,presentation) or Plan.advance_coverage(activity,presentation):return false
	var first:=Plan.current_stage(activity,presentation)
	activity.lecture_focus_slide={"segment":0,"text":"Current = charge per unit time"}
	if Plan.current_stage(activity,presentation).get("focus_slide","")!="Current = charge per unit time":return false
	var action:=Plan.next_action(first,activity,{},"steady")
	if action.fact!="Definition":return false
	Plan.complete_action(activity,0,action)
	if Plan.advance_coverage(activity,presentation) or Plan.current_stage(activity,presentation).index!=0:return false
	action=Plan.next_action(first,activity,{},"steady")
	if action.fact!="Units":return false
	Plan.complete_action(activity,0,action)
	if Plan.advance_coverage(activity,presentation):return false
	var second:=Plan.current_stage(activity,presentation)
	if second.index!=1 or second.board_history.size()!=1 or second.has("focus_slide"):return false
	action=Plan.next_action(second,activity,{},"steady")
	if action.fact!="Potential difference" or Plan.advance_coverage(activity,presentation):return false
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
	var quiz:=PracticeRound.new()
	quiz.private_assignment={"course_id":"ETY155","questions":[]}
	if not quiz.use_quiz_question(questions[0],1) or quiz.public_question.has("answer") or quiz.public_question.options[3]!="ohms":return false
	if CourseProvider.grade(quiz.private_assignment,{"0":"3"}).score!=100.:return false
	var lesson:={"stages":[{"title":"Resistance","class_objective":"concept","text":evidence[0],"duration_seconds":30.}]}
	if not Plan.apply_curriculum(lesson,'{"segment_ends":[[1]],"quiz":{"source":0,"blank":"ohms","distractors":["volts","watts","amperes"]}}'):return false
	if not lesson.has("private_classroom_quiz") or Plan.current_stage({},lesson).has("private_classroom_quiz"):return false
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
	var project:={"questions":questions}
	return CourseProvider.grade(project,{"0":"0"}).score==100. and CourseProvider.grade(project,{"0":"1"}).score==0. and not CourseProvider.public_copy(project).questions[0].has("answer")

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
	board.free()
	return started_hidden and completed and wiped and erased and traced and trace_erased and graph_ok and separate and resistor.size()==12 and resistor[0].y==0. and resistor[-1].y==0. and circuit.size()>resistor.size() and circuit[0]==circuit[-1]
