extends SceneTree
## Controlled provider regression for optional fresh-lecture activities.
## Runs the real planner, validator, slide compiler and delivery ledger.
const Plans = preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Examples = preload("res://tests/campus/academics/test_fresh_presentation_generation.gd")
var failures: Array[String] = []
var checks := 0

class Provider extends Node:
	var requests: Array = []
	var invalid_second_once := false
	var activity_method := "individual_practice"
	var quiz_each_portion := false
	var include_independent := true
	var leak_first_activity := false
	var generation_count := 0
	func respond_lecture_content(prompt: String, _timeout: float, _tokens: int, purpose: String, _guard: Callable) -> Dictionary:
		var context: Variant = JSON.parse_string(prompt.substr(prompt.rfind("\n")+1))
		requests.append({"purpose":purpose,"context":context})
		if purpose=="segment_review":
			var decisions: Array = []
			for item: Dictionary in context:decisions.append({"id":item.id,"valid":true,"reason":"Controlled source and activity review fixture."})
			return {"ok":true,"text":JSON.stringify({"decisions":decisions})}
		generation_count+=1
		var entries: Array = []
		var tests: Script = load("res://tests/campus/academics/test_fresh_presentation_activities.gd")
		for index in context.requirements.size():
			var id: String = str(context.requirements[index].id)
			# Deliberately supply activities before their instruction; the host
			# must put them after it without permuting equal-rank activities.
			if id=="c0" or (quiz_each_portion and index==0):
				var exercise: Dictionary = tests.activity(id,activity_method)
				if leak_first_activity and id=="c0":exercise.narration="The correct answer is location, so select that option."
				entries.append(exercise)
				if include_independent:
					entries.append(tests.independent(id))
					entries.append(tests.question(id))
			var explanation: Dictionary = tests.instruction(id)
			if invalid_second_once and generation_count==1 and id=="c1":explanation.erase("slide")
			entries.append(explanation)
		return {"ok":true,"text":JSON.stringify({"version":1,"session_id":context.session.session_id,"segment_id":context.segment_id,"source_version":context.source_version,"minisegments":entries})}

static func source(id: String) -> String:
	var reference: String = String.chr(65+int(id.trim_prefix("c")))
	return "Position describes the location of an object along a path relative to reference %s. Comparing two positions shows a change of location; changing speed changes how quickly it moves."%reference

static func instruction(id: String) -> Dictionary:
	var entry: Dictionary = Examples.example(id)
	var reference: String = String.chr(65+int(id.trim_prefix("c")))
	entry.id="teach_"+id
	entry.slide.elements[0].scene.objects[2].text="Reference "+reference
	entry.slide.beats[0].narration="Use reference %s to describe where this marker is along the path."%reference
	entry.slide.beats[1].narration="Distance from reference %s tracks the object's position as it moves."%reference
	entry.narration=" ".join(entry.slide.beats.map(func(beat):return str(beat.narration)))
	return entry

static func independent(id: String) -> Dictionary:
	var entry: Dictionary = instruction(id)
	entry.id="study_"+id;entry.method="independent_example"
	entry.purpose="Work through the supported position example independently after its explanation."
	entry.material=source(id)
	entry.task="Compare two positions along the displayed path and describe the change from its reference."
	entry.slide.layout="comparison"
	entry.slide.elements.append({"id":"reading","kind":"text","stage":0,"text":entry.material+"\nTask: "+entry.task})
	entry.slide.beats[0].narration="Work through the displayed path example using the reading beside it."
	entry.slide.beats[0].reveal_ids.append("reading")
	entry.slide.beats[0].focus_ids=["reading","motion.track"]
	entry.slide.beats[1].narration="Compare two positions and check your description against that reference."
	entry.narration=" ".join(entry.slide.beats.map(func(beat):return str(beat.narration)))
	return entry

static func activity(id: String, method: String = "individual_practice") -> Dictionary:
	return {"id":"practice_"+id,"method":method,"purpose":"Check the meaning of a position relative to its reference after instruction.","concept_ids":[id],"depends_on":[],"narration":"Try this question using the path and the reference you have just studied.","task":"Choose the word that identifies what the reference helps describe.","think_seconds":20,"question":{"prompt":"What does a position describe along this path?","answer":"location","distractors":["temperature","mass","color"]}}

static func question(id: String) -> Dictionary:
	return {"id":"check_"+id,"method":"check","purpose":"Invite a clear explanation of a previously introduced reference.","concept_ids":[id],"depends_on":[],"narration":"How would changing the reference affect your description of the marker?"}

static func stage(count: int = 2) -> Dictionary:
	var facts: Array = []
	for index in count:
		var id: String = "c"+str(index)
		facts.append({"id":id,"title":"Reference "+String.chr(65+index),"text":source(id),"kind":"concept"})
	return {"id":"position-activities","index":0,"title":"Position and its reference","source_fingerprint":"activities-v1","predefined_curriculum":true,"generated_presentation":true,"presentation_session_id":"activities-session","required_fact_ids":facts.map(func(fact):return str(fact.id)),"trusted_facts":facts,"has_board":true,"classroom_events_available":true,"participant_count":2,"planning_allow_quiz":true}

static func payload(board: Dictionary, entries: Array) -> String:
	return JSON.stringify({"version":1,"session_id":board.presentation_session_id,"segment_id":board.id,"source_version":board.source_fingerprint,"minisegments":entries})

func _initialize() -> void:run.call_deferred()

func check(value: bool, message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func _valid(board: Dictionary, entries: Array, state: Dictionary = {}) -> Dictionary:
	return Plans.validate(payload(board,entries),board,state,Plans.MAX_RESPONSE_CHARS,true)

func _gates_and_validation() -> void:
	var board: Dictionary = stage(1)
	var methods: Array = Plans.available_methods(board)
	for method: String in ["check","prediction","directed_question","independent_reading","independent_example","individual_practice","group_practice","discussion","classroom_quiz"]:
		check(method in methods,"Fresh presentation permits supported activity: "+method)
	check("erase_board" not in methods and "physical_demo" not in methods and "write_definition" not in methods,"Fresh composition still excludes incompatible physical or unavailable methods")
	var one: Dictionary = board.duplicate(true);one.participant_count=1
	check("individual_practice" in Plans.available_methods(one) and "group_practice" not in Plans.available_methods(one) and "classroom_quiz" not in Plans.available_methods(one),"Group/quiz participant gate is preserved")
	var empty: Dictionary = board.duplicate(true);empty.participant_count=0
	check(not Plans.available_methods(empty).any(func(method):return method in ["check","prediction","directed_question","individual_practice","group_practice","discussion","classroom_quiz"]),"Empty classrooms cannot schedule participant-dependent activities")
	var unavailable: Dictionary = board.duplicate(true);unavailable.classroom_events_available=false
	check("individual_practice" not in Plans.available_methods(unavailable),"Missing classroom-event executor remains unavailable")
	var no_quiz: Dictionary = board.duplicate(true);no_quiz.planning_allow_quiz=false
	check("classroom_quiz" not in Plans.available_methods(no_quiz),"Segment quiz-eligibility gate is preserved")
	var prepared: Dictionary = Plans.prompt(board,{}, {"id":"mr_bro","traits":{"teaching_effort":.2}})
	check(prepared.ok and "Optional material, task, question, think_seconds." in prepared.text,"Compact fresh schema documents the optional material, task/question and activity timing fields")
	check("Activities follow teaching and earn no teaching credit" in prepared.text and "Independent reading/example needs supported material (60+ chars), task and slide" in prepared.text and "At most one quiz per lecture, including earlier portions." in prepared.text,"Compact prompt retains instructional-credit, independent-material and whole-lecture quiz constraints")
	for method: String in ["check","prediction","directed_question"]:
		var query: Dictionary = question("c0");query.method=method
		check(_valid(board,[instruction("c0"),query]).get("ok",false),"Explained-concept question validates: "+method)
		check(not _valid(board,[query,instruction("c0")]).get("ok",false),"Question before explanation is rejected: "+method)
	var independent_only: Dictionary = _valid(board,[independent("c0")])
	# The validator now reports the actionable ordering error before the
	# dependent coverage check. Verify actual coverage rather than requiring a
	# redundant error string when no valid instructional item was accepted.
	check(not independent_only.ok and independent_only.get("missing_concepts",[])==["c0"] and independent_only.get("valid_minisegments",[]).is_empty() and "An activity cannot precede its concept explanation" in str(independent_only.errors),"Independent study cannot replace the required explanatory composition or earn fact credit")
	var supported_independent: Dictionary = _valid(board,[instruction("c0"),independent("c0")])
	check(supported_independent.ok,"Supported independent slide validates: "+str(supported_independent.get("errors",[])))
	var missing_slide: Dictionary = independent("c0");missing_slide.erase("slide")
	var invalid_slide: Dictionary = _valid(board,[instruction("c0"),missing_slide])
	check(not invalid_slide.ok and invalid_slide.valid_minisegments.size()==1 and "Presentation:" in str(invalid_slide.errors),"Missing independent slide fails during validation before installation")
	var malformed: Dictionary = independent("c0");malformed.material="Read later."
	check(not _valid(board,[instruction("c0"),malformed]).ok,"Timer-only independent study without actual material is rejected")
	var missing_task: Dictionary = activity("c0");missing_task.erase("task")
	check(not _valid(board,[instruction("c0"),missing_task]).ok,"Practice requires a concrete task")
	var bad_question: Dictionary = activity("c0");bad_question.question.erase("answer")
	check(not _valid(board,[instruction("c0"),bad_question]).ok,"Malformed practice question is rejected")
	var unsupported: Dictionary = activity("c0");unsupported.question.answer="impedance"
	check(not _valid(board,[instruction("c0"),unsupported]).ok,"Practice answer must occur in selected trusted source material")
	for field: String in ["narration","task","prompt"]:
		var leaked: Dictionary = activity("c0")
		if field=="prompt":leaked.question.prompt="The correct answer is LOCATION; which option is correct?"
		else:leaked[field]="The answer is location, so select that option."
		check(not _valid(board,[instruction("c0"),leaked]).ok,"Answer leakage is rejected from "+field)
	var distractors: Dictionary = activity("c0");distractors.question.distractors=["mass","mass","color"]
	check(not _valid(board,[instruction("c0"),distractors]).ok,"Repeated distractors remain invalid")
	var fast: Dictionary = activity("c0");fast.think_seconds=7
	check(not _valid(board,[instruction("c0"),fast]).ok,"Practice timing cannot bypass its lower bound")
	var quiz: Dictionary = activity("c0","classroom_quiz")
	check(not _valid(board,[instruction("c0"),quiz],{"lecture_classroom_quizzes":1}).ok,"An actually used lecture quiz prevents a second planned quiz")
	var invalid_quiz: Dictionary = quiz.duplicate(true);invalid_quiz.id="invalid_quiz";invalid_quiz.question.distractors=["mass","mass","color"]
	var valid_after_invalid: Dictionary = _valid(board,[instruction("c0"),invalid_quiz,quiz])
	check(not valid_after_invalid.ok and valid_after_invalid.valid_minisegments.any(func(item):return item.id==quiz.id),"A malformed rejected quiz cannot consume the quota of a later valid planned quiz")

func _stable_order() -> void:
	var board: Dictionary = stage(2)
	var entries: Array = []
	for index in 20:
		var item: Dictionary = question("c0");item.id="activity_"+str(index);entries.append(item)
	entries.insert(3,instruction("c1"));entries.insert(8,instruction("c0"))
	var spanning: Dictionary = question("c0");spanning.id="both_concepts";spanning.concept_ids=["c0","c1"];entries.push_front(spanning)
	var ordered: Array = Plans._ordered_generated_entries(entries,board)
	check(ordered[0].id=="teach_c0","Instruction precedes all same-concept activities even when provider listed them first")
	for index in 20:check(ordered[index+1].id=="activity_"+str(index),"Same-concept activity order is stable at index "+str(index))
	check(ordered[-2].id=="teach_c1" and ordered[-1].id=="both_concepts","Multi-concept activity follows its last selected source explanation")
	var again: Array = Plans._ordered_generated_entries(ordered,board)
	check(JSON.stringify(again)==JSON.stringify(ordered),"Ordering is idempotent across validation and repair passes")
	check(entries[0].id=="both_concepts","Ordering does not mutate provider or retained input arrays")

func _deliver(state: Dictionary, action: Dictionary) -> bool:
	action.delivery_validated=true
	action.covered_fact_ids=action.expected_fact_ids.duplicate()
	action.audio_presented=true;action.caption_presented=true
	action.actual_narration=action.planned_narration
	return Plans.finish(state,0,action,true)

func _generation_and_delivery() -> void:
	var board: Dictionary = stage(2)
	var teacher: Dictionary = {"id":"mr_bro","name":"Mr Bro","traits":{"teaching_effort":.2,"teaching_competence":.4}}
	var state: Dictionary = {"lecture_segment":0,"lecture_taught_facts":{"prior":{"delivered":true}},"lecture_classroom_quizzes":0,"lecture_covered_facts":7}
	var coverage: Dictionary = state.lecture_taught_facts.duplicate(true)
	var provider := Provider.new();root.add_child(provider);provider.invalid_second_once=true
	var result: Dictionary = await Plans.generate_fresh(provider,board,state,teacher,"neutral",func():return true)
	check(result.get("ok",false),"Fresh instruction/activity generation and targeted repair succeeds: "+str(result.get("errors",[])))
	check(state.lecture_taught_facts==coverage and state.lecture_classroom_quizzes==0 and state.lecture_covered_facts==7,"Planning and review do not mutate actual teaching, quiz or coverage receipts")
	var requests: Array = provider.requests.filter(func(request):return request.purpose=="segment_plan")
	check(requests.size()==2 and requests[1].context.requirements.size()==1 and requests[1].context.requirements[0].id=="c1","Repair regenerates only the missing instruction, retaining accepted activities")
	if result.get("ok",false):
		check(result.plan.origin=="ai" and result.plan.validation.semantic=="reviewed","The accepted plan uses reviewed generated content without local fallback")
		var items: Array = result.plan.minisegments
		check(items.map(func(item):return str(item.method))==["brief_explanation","individual_practice","independent_example","check","brief_explanation"],"Stable fresh plan preserves instruction → practice → independent → question sequence: "+str(items.map(func(item):return str(item.method)))+" feedback="+str(requests[-1].context.get("validation_feedback",[])))
		if items.size()!=5:provider.queue_free();return
		check(items.slice(0,4).all(func(item):return str(item.id).begins_with("p1_a1_")) and str(items[-1].id).begins_with("p1_a2_"),"Targeted repair preserves the exact accepted instruction/activity identities")
		check(items.slice(1,4).all(func(item):return item.completion_requirements.is_empty()),"Activities never receive mandatory fact-completion requirements")
		Plans.install(state,board,result.plan)
		check(result.plan.presentation_ready and result.plan.presentation_errors.is_empty(),"Independent and instructional slides are fully ready after install")
		check(items[2].prepared_slide.origin=="ai_session_presentation" and items[2].prepared_slide.elements.any(func(element):return element.id=="reading"),"Mr Bro's independent example uses its actual generated reading/example slide")
		check(state.lecture_taught_facts==coverage,"Installing activity material grants no teaching credit")
		var first: Dictionary = Plans.next_action(board,state,teacher)
		check(first.curriculum_fact and first.expected_fact_ids==["c0"] and first.has("prepared_slide"),"First action is the required fresh instructional slide")
		check(_deliver(state,first),"Required instruction completes through the normal receipt gate")
		check(state.lecture_taught_facts.has("c0") and not state.lecture_taught_facts.has("c1"),"Only delivered instruction earns its own fact credit")
		var taught: Dictionary = state.lecture_taught_facts.duplicate(true)
		var practice: Dictionary = Plans.next_action(board,state,teacher)
		check(practice.executor=="classroom_event" and practice.classroom_event_kind=="practice" and practice.authored_question.options[0]=="location","Fresh practice reaches the existing classroom event with its validated question")
		check(not practice.curriculum_fact and practice.expected_fact_ids.is_empty(),"Practice action cannot masquerade as required instruction")
		practice.activity_presented=true;practice.practice_outcome={"attempts":0}
		check(_deliver(state,practice),"Presented practice invitation advances only its own plan item")
		check(state.lecture_taught_facts==taught and not state.lecture_concept_progress.c0.practice and state.lecture_concept_progress.c0.understanding=="unassessed","Unattempted practice invents neither fact credit, practice attempts nor understanding")
		var study: Dictionary = Plans.next_action(board,state,teacher)
		check(study.type=="independent_example" and study.delivery_mode=="independent_material" and study.independent_material==source("c0") and study.has("prepared_slide"),"Independent example reaches its material-bearing delivery action")
		check(not _deliver(state,study),"An independent task cannot complete before its material is presented")
		study.material_presented=true
		check(_deliver(state,study),"Actual independent material presentation satisfies its normal receipt gate")
		check(state.lecture_taught_facts==taught and state.lecture_concept_progress.c0.independent_material and state.lecture_concept_progress.c0.practice_assigned and not state.lecture_concept_progress.c0.practice,"Independent assignment records material and assignment without fake teaching or attempted-practice credit")
		var query: Dictionary = Plans.next_action(board,state,teacher)
		check(query.executor=="check" and not query.curriculum_fact and _deliver(state,query),"The restored question method reaches its existing non-teaching executor")
		var second: Dictionary = Plans.next_action(board,state,teacher)
		check(second.expected_fact_ids==["c1"] and _deliver(state,second),"The next required fact still needs and receives its own delivered instruction")
		check(result.plan.completed and state.lecture_taught_facts.has("c1") and state.lecture_covered_facts==2,"Segment completion counts delivered source requirements, never optional activity count")
	provider.queue_free()

func _optional_repair() -> void:
	var provider := Provider.new();root.add_child(provider);provider.leak_first_activity=true
	var result: Dictionary = await Plans.generate_fresh(provider,stage(2),{}, {"id":"mr_bro"},"neutral",func():return true)
	check(result.get("ok",false),"Malformed optional activity can be removed while valid instruction is retained: "+str(result.get("errors",[])))
	var requests: Array = provider.requests.filter(func(request):return request.purpose=="segment_plan")
	check(requests.size()==1,"An invalid optional activity does not force regeneration of already valid source explanations")
	if result.get("ok",false):
		check(result.plan.minisegments.map(func(item):return str(item.method))==["brief_explanation","independent_example","check","brief_explanation"],"Optional repair retains other valid activities in stable order and drops the answer-leaking task")
		check(result.plan.minisegments.all(func(item):return str(item.id).begins_with("p1_a1_")),"Optional repair preserves every retained composition identity")
	provider.queue_free()

func _quiz_portions() -> void:
	var teacher: Dictionary = {"id":"mr_bro"}
	var provider := Provider.new();root.add_child(provider)
	provider.activity_method="classroom_quiz";provider.include_independent=false
	var state: Dictionary = {"lecture_classroom_quizzes":0,"lecture_taught_facts":{}}
	var result: Dictionary = await Plans.generate_fresh(provider,stage(5),state,teacher,"neutral",func():return true)
	check(result.get("ok",false),"A five-fact plan with one quiz succeeds across two portions: "+str(result.get("errors",[])))
	var requests: Array = provider.requests.filter(func(request):return request.purpose=="segment_plan")
	check(requests.size()==2 and int(requests[0].context.classroom.classroom_quizzes_used)==0 and int(requests[1].context.classroom.classroom_quizzes_used)==1,"Accepted quiz count is carried into the next portion's planning context")
	check("classroom_quiz" not in requests[-1].context.available_methods,"A later portion is not offered a quiz that would exceed the whole-lecture quota")
	check(state.lecture_classroom_quizzes==0 and state.lecture_taught_facts.is_empty(),"Planned quiz and prerequisites never become actual student receipts")
	if result.get("ok",false):check(result.plan.minisegments.filter(func(item):return item.method=="classroom_quiz").size()==1,"Assembled plan has exactly the one permitted quiz")
	provider.requests.clear();provider.generation_count=0;provider.invalid_second_once=true
	var repaired: Dictionary = await Plans.generate_fresh(provider,stage(2),{},teacher,"neutral",func():return true)
	var repair_requests: Array = provider.requests.filter(func(request):return request.purpose=="segment_plan")
	check(repaired.get("ok",false) and repair_requests.size()==2 and int(repair_requests[1].context.classroom.classroom_quizzes_used)==1 and "classroom_quiz" not in repair_requests[1].context.available_methods,"Within-portion repair also accounts for a retained planned quiz without generating it twice")
	var board: Dictionary = stage(2)
	var second_quiz: Dictionary = activity("c1","classroom_quiz");second_quiz.id="second_quiz";second_quiz.narration="Try this second question using the reference introduced in the next example."
	var rejected: Dictionary = _valid(board,[instruction("c0"),activity("c0","classroom_quiz"),instruction("c1"),second_quiz])
	check(not rejected.ok and "Only one classroom quiz" in str(rejected.errors),"Complete validation rejects two quizzes even when their concepts and narration differ")
	provider.requests.clear();provider.generation_count=0;provider.invalid_second_once=false;provider.quiz_each_portion=true
	var bounded: Dictionary = await Plans.generate_fresh(provider,stage(5),{},teacher,"neutral",func():return true)
	check(bounded.get("ok",false) and bounded.plan.minisegments.filter(func(item):return item.method=="classroom_quiz").size()==1,"A provider ignoring the later-portion quota cannot install a second quiz; valid instruction survives bounded repair")
	provider.queue_free()

func run() -> void:
	_gates_and_validation()
	_stable_order()
	await _generation_and_delivery()
	await _optional_repair()
	await _quiz_portions()
	print("FRESH_PRESENTATION_ACTIVITIES ","PASS" if failures.is_empty() else "FAIL"," (",checks," checks; controlled provider, no live AI claim)")
	quit(0 if failures.is_empty() else 1)
