extends SceneTree
## Actual Main and host services with two authenticated identity fixtures. The
## curriculum delivery callbacks and provider reviews are explicit local fixtures;
## this is an assessment lifecycle regression, not a full teaching/network run.
const Assessment=preload("res://scripts/campus/academics/authored_assessment.gd")
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const Pending=preload("res://scripts/campus/academics/pending_assessment.gd")
const Progression=preload("res://scripts/campus/academics/course_progression_adapter.gd")
const PopulationFixture=preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")

class Grader extends Node:
	var busy:=false
	var calls:=0
	var reject:=true
	var purposes: Array[String]=[]
	func ready_for_class() -> bool:return true
	func _connection_signature() -> String:return "math-lifecycle-grade-fixture"
	func respond_lecture_content(prompt: String,_timeout: float,_limit: int,purpose: String,guard: Callable) -> Dictionary:
		if guard.is_valid() and not guard.call():return {"ok":false,"cancelled":true}
		purposes.append(purpose)
		return respond_class_plan(prompt,_timeout)
	func respond_class_plan(prompt: String,_timeout: float) -> Dictionary:
		calls+=1
		if reject:return {"ok":true,"text":'{"items":[]}'}
		var marker:="Assessment data: "
		var payload: Dictionary=JSON.parse_string(prompt.substr(prompt.find(marker)+marker.length()))
		var items: Array=[]
		for item: Dictionary in payload.items:
			var criteria: Array=[]
			for criterion in item.rubric:criteria.append(1. if not str(item.answer).is_empty() else 0.)
			items.append({"index":item.index,"criteria":criteria,"feedback":"Local fixture: every supplied criterion was demonstrated."})
		return {"ok":true,"text":JSON.stringify({"items":items})}

var game: Node
var school: Node
var rooms: Node
var grader: Grader
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("run")
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error("MATH_ASSESSMENT_LIFECYCLE: "+message)

func run() -> void:
	create_timer(120.).timeout.connect(func():push_error("MATH_ASSESSMENT_LIFECYCLE timeout");quit(2))
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for frame in 4:await process_frame
	game.front.entered();school=game.school;rooms=game.lecture_classes
	game.faculty.set_process(false);school.set_process(false);rooms.set_process(false);game.assessment_focus_guard.set_process(false)
	PopulationFixture.seed(rooms.classroom_students.population,24)
	grader=Grader.new();game.add_child(grader)
	var original_client: Node=game.host_openai
	formal_case()
	game.host_openai=original_client
	room_case()
	game.host_openai=original_client
	exam_policy_cases()
	check(grader.purposes.all(func(value):return value=="assessment_grade"),"Authored rubric calls lost their bounded grading purpose.")
	game.queue_free();await process_frame
	print("MATH_ASSESSMENT_LIFECYCLE ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," live_ai=false actual_main=true simulated_identities=true")
	quit(0 if failures.is_empty() else 1)

func join(peer: int,identity: String,position: Vector3) -> void:
	game.session.roster[peer]={"name":"Lifecycle student"}
	game.session.poses[peer]={"position":position}
	school._identify(peer,identity)

func move_host(position: Vector3) -> void:
	game.player.global_position=position;game.session.poses[1]={"position":position}

func completed_fixture(teaching: Dictionary,state: Dictionary) -> void:
	for segment in teaching.stages.size():
		state.lecture_segment=segment
		var stage: Dictionary=teaching.stages[segment]
		for offset in stage.required_fact_ids.size():
			var action:={"type":"explain","offset":offset,"count":stage.required_fact_ids.size(),"fact":stage.steps[offset],"expected_fact_id":stage.required_fact_ids[offset],"curriculum_fact":true,"supplementary":stage.get("supplementary",false)}
			var verified:=Plan.grounded_delivery(stage,action,str(action.fact))
			action.delivery_validated=verified.validated;action.covered_fact_ids=verified.fact_ids
			state.lecture_delivery_pending={"serial":offset+1,"segment":segment,"action":action}
			check(Plan.finish_delivery(state,offset+1,false),"Completed-delivery fixture rejected a trusted fact.")
	check(Plan.completed_presentation(teaching,state).coverage_complete,"Completed-delivery fixture lacks required curriculum evidence.")

func approved(project: Dictionary,teaching: Dictionary,state: Dictionary) -> Dictionary:
	var context:=Assessment.context(project,Plan.completed_presentation(teaching,state))
	var input:=ProjectSettings.globalize_path("user://math_lifecycle_context.json")
	var output:=ProjectSettings.globalize_path("user://math_lifecycle_draft.json")
	var file:=FileAccess.open(input,FileAccess.WRITE);file.store_string(JSON.stringify({"case":context}));file.close()
	var messages: Array=[]
	check(OS.execute("python",[ProjectSettings.globalize_path("res://tests/campus/ai/lecture_fixture_content.py"),"--contexts",input,"--output",output],messages,true)==0,"Local authoring fixture failed.")
	var draft: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(output))
	var plan:=Assessment.validate(draft.get("case"),context)
	check(not plan.has("error"),"Authored mathematics fixture failed: "+str(plan.get("error","")))
	plan.reviewed=true;plan.salt="local-math-lifecycle-review-fixture"
	return plan

func paper_for(identity: String,id: String) -> Dictionary:
	for paper: Dictionary in school.papers.values():
		if paper.get("identity","")==identity and paper.get("assessment_id","")==id and not paper.get("lesson",true):return paper
	return {}

func verify_private(project: Dictionary) -> void:
	for question: Dictionary in project.get("questions",[]):
		for field in ["answer","rubric","task","source_indices","source_ids","explanation","solution"]:
			check(not question.has(field),"Client project leaked private "+field)

func fill_correct(paper: Dictionary) -> void:
	for index in paper.project.questions.size():
		var question: Dictionary=paper.project.questions[index]
		paper.answers[str(index)]=" ".join(question.rubric) if question.get("answer_type","")=="explanation" else str(question.answer)

func grade_tick() -> void:
	school.explanation_retry_at=0
	for job: Dictionary in school.explanation_retry_jobs.values():job.next=0
	school._retry_explanation_grading()

func verify_retry(paper: Dictionary) -> void:
	game.host_openai=grader;grader.reject=true
	school._mark(paper,false)
	check(paper.get("grading_pending",false) and paper.get("mark",{}).is_empty(),"Submitted prose was not retained for grading.")
	var initial:=grader.calls
	for attempt in 3:grade_tick()
	check(grader.calls==initial+3 and paper.get("grading_retry_paused",false),"Authored rubric retries did not pause after three failed calls.")
	for frame in 4:grade_tick()
	check(grader.calls==initial+3 and not Pending.submitted(school.archive).is_empty(),"Paused grading kept calling AI or lost submitted work.")
	game.paper_ui.open_sheet(int(paper.id))
	var controls: Array=game.paper_ui.column.find_children("*","Button",true,false).filter(func(button):return button.text=="Retry grading")
	check(controls.size()==1,"The host paper lacks the grading retry control.")
	if not controls.is_empty():controls[0].pressed.emit()
	check(not school.grading_retry_available() and paper.get("grading_pending",false),"Host retry did not resume saved work.")
	grader.reject=false;grade_tick()
	check(not paper.get("grading_pending",false) and float(paper.mark.get("score",-1))==100.,"Valid retry did not return the correctly graded paper.")
	game.paper_ui.close()

func finish_npcs(activity: Dictionary) -> void:
	check(not activity.get("classmates",{}).is_empty(),"MTH class had no NPC classmates.")
	check(activity.get("classmate_assessment",{}).get("engine","")==Assessment.ENGINE,"NPC mathematics paper bypassed authored compilation.")
	for member: Dictionary in activity.get("classmates",{}).values():rooms.classroom_students._assessment_step(activity,member,rooms._now()+100.)
	check(rooms.classroom_students.assessment_finished(activity),"NPC mathematics submissions did not settle.")

func verify_progress(identity: String,course: String,week: int,id: String) -> void:
	var records: Dictionary=school.archive.get(identity,{})
	var matched: Array=records.values().filter(func(record):return record.get("assessment_id","")==id)
	check(matched.size()==1 and matched[0].get("course_attempt",0)==1 and matched[0].get("gradebook_assessment_id","")=="lecture:"+str(week),"Official attempt identity was lost or duplicated.")
	var summary:=Progression.summary(records,identity,course,school.course_bridge)
	check(summary.current_attempt.get("completed_slots",{}).has("lecture:"+str(week)),"Authored mathematics result did not reach official progression.")
	var file: Variant=JSON.parse_string(FileAccess.get_file_as_string("user://teacher_records.json"))
	check(file is Dictionary and file.get(identity,{}).size()==records.size(),"Official mathematics result was not persisted.")

func formal_case() -> void:
	var result: Dictionary=school.start_activity({"mode":"Course","course_id":"MTH147","kind":"lecture","week":3,"difficulty":2,"ai_teaching":true})
	check(result.get("ok",false),"Formal MTH147 class did not start.")
	var room:=str(school.activity.room.id);var id:=str(school.assessment_id)
	var desk: Vector3=rooms.signs[room].desk;move_host(desk)
	school.phase="lesson";school.remaining=0
	rooms._sync_formal_students(rooms._now(),.2)
	school.advance(0.)
	check(school.phase=="lesson" and school.assessment_deadline==0.,"Untaught formal mathematics started its assessment timer.")
	completed_fixture(school.presentation,school.activity)
	var plan:=approved(school.project,school.presentation,school.activity)
	school.formal_assessment_plan={"id":id,"approved":plan}
	check(school._prepare_formal_ai_assessments(),"Formal authored mathematics preparation failed.")
	var guest:="formal-math-guest".sha256_text().left(48)
	join(90,guest,desk)
	check(not school.activity.get("lecture_assessment_prepared",false),"Late lesson enrollment did not invalidate prepared individual papers.")
	check(school._prepare_formal_ai_assessments() and school.class_students[guest].project.engine==Assessment.ENGINE,"Late MTH enrollee received a native course-engine fallback.")
	school.project.practice_scope="ungraded"
	school.advance(0.)
	check(school.phase=="lesson" and school.assessment_deadline==0.,"Failed formal distribution started the timer.")
	school.project.erase("practice_scope");Runtime.retry_distribution(school.activity);school.advance(0.)
	check(school.phase=="assignment" and absf(school.remaining-1200.)<.01,"Formal ordinary mathematics did not start with twenty minutes.")
	var deadline: float=school.assessment_deadline
	var host:=str(school.identities[1]);var host_paper:=paper_for(host,id);var guest_paper:=paper_for(guest,id)
	check(not host_paper.is_empty() and not guest_paper.is_empty() and host_paper.project.engine==Assessment.ENGINE and guest_paper.project.engine==Assessment.ENGINE,"Formal per-human papers were not authored.")
	guest_paper.answers["0"]="saved before reconnect";guest_paper.held=true
	game.session.roster.erase(90);game.session.poses.erase(90);school.roster_changed()
	join(91,guest,desk)
	check(guest_paper.owner==91 and not guest_paper.get("stowed",false) and guest_paper.answers["0"]=="saved before reconnect" and school.assessment_deadline==deadline,"Formal reconnect replaced work, hid the paper or extended the timer.")
	var late:="late-formal-math-practice".sha256_text().left(48);join(92,late,desk)
	var late_papers: Array=school.papers.values().filter(func(paper):return paper.get("identity","")==late and not paper.get("lesson",true))
	check(late_papers.size()==1 and not school._official(late_papers[0]) and not school.class_students.has(late),"An assessment-time late join received official credit eligibility.")
	for paper: Dictionary in school._public_state(91).papers.values():verify_private(paper.project)
	fill_correct(host_paper);verify_retry(host_paper)
	var early: Dictionary=school._public_state(1).papers[host_paper.id].mark
	check(early.feedback.all(func(row):return not row.has("expected") and not row.has("explanation")),"Early formal feedback disclosed solutions to a still-active paper.")
	var host_record: Dictionary=school.archive[host].values().filter(func(record):return record.get("assessment_id","")==id)[0]
	var early_record: Dictionary=school._public_grade_record(host_record)
	check(not early_record.has("submitted_work") and early_record.written_result.feedback.all(func(row):return not row.has("expected") and not row.has("explanation")),"Early formal grade RPC/reconnect record disclosed private grading data.")
	fill_correct(guest_paper);school._mark(guest_paper,false)
	rooms._sync_formal_students(rooms._now(),.2);finish_npcs(rooms.formal_class)
	school.advance(0.)
	check(school.phase=="assignment" and school.assessment_grading_pending(id,school.class_students.keys()),"Formal class completed before the guest's rubric grade.")
	grade_tick();school.advance(0.)
	check(school.phase=="complete","Formal class did not complete after all human and NPC marks.")
	verify_progress(host,"MTH147",3,id);verify_progress(guest,"MTH147",3,id)
	for paper: Dictionary in school._public_state(91).papers.values():verify_private(paper.project)
	check(school._public_state(91).papers[guest_paper.id].mark.feedback.any(func(row):return row.has("expected")),"Closed-class guest feedback lacks released explanations.")
	for peer in [90,91,92]:game.session.roster.erase(peer);game.session.poses.erase(peer)
	school.roster_changed();rooms._sync_formal_students(rooms._now(),.2)

func room_case() -> void:
	check(school.start_activity({"mode":"Freeplay"}).get("ok",false),"Could not enter Freeplay for room mathematics.")
	var info: Dictionary=school.room_bridge.room("MTH255","lecture","")
	var room:=str(info.id);var desk: Vector3=rooms.signs[room].desk;move_host(desk)
	var guest:="room-math-guest".sha256_text().left(48);join(100,guest,desk)
	check(rooms._start(room,{"kind":"lecture","course_id":"MTH255","week":7,"difficulty":2})=="","Room MTH255 class did not start.")
	var activity: Dictionary=rooms.classes[room];activity.phase="lesson";activity.ai_teaching=true
	# Room attendance may legitimately roll zero classmates. This test needs
	# the NPC branch, so use the production allocator's explicit minimum.
	if activity.get("classmates",{}).is_empty():
		var present: Array[Vector3]=[desk]
		rooms.classroom_students.start(activity,activity.room,present,rooms._now(),1)
		activity.classmate_assessment=school.course_bridge.generate("MTH255",7,"lecture",2,2557)
	check(rooms._sign(1,room)=="" and rooms._sign(100,room)=="","Room mathematics identities could not sign attendance.")
	check(not rooms._begin_assignment(room,activity) and activity.phase=="lesson","Untaught room mathematics was assessed.")
	completed_fixture(activity.teaching,activity)
	var plan:=approved(activity.students[guest].project,activity.teaching,activity)
	activity.assessment_plan_state={"approved":plan}
	check(rooms._prepare_ai_assessments(room,activity),"Room authored mathematics preparation failed.")
	activity.students[guest].project.practice_scope="ungraded"
	check(not rooms._begin_assignment(room,activity) and activity.phase=="lesson","Failed room distribution started its timer.")
	var issued_host:=int(activity.students[school.identities[1]].paper)
	activity.students[guest].project.erase("practice_scope");Runtime.retry_distribution(activity)
	check(rooms._begin_assignment(room,activity),"Room distribution did not recover.")
	check(int(activity.students[school.identities[1]].paper)==issued_host and absf(float(activity.deadline)-rooms._now()-1200.)<1.,"Room retry duplicated a paper or changed the default duration.")
	var id:=str(activity.id);var deadline: float=activity.deadline;var host:=str(school.identities[1])
	var host_paper:=paper_for(host,id);var guest_paper:=paper_for(guest,id)
	check(host_paper.project.engine==Assessment.ENGINE and guest_paper.project.engine==Assessment.ENGINE,"Room per-human mathematics fell back to course-engine questions.")
	check(guest_paper.project.get("course_attempt",0)==1,"Room distribution lost enrollment metadata before issuing its paper.")
	guest_paper.answers["0"]="saved room answer";guest_paper.held=true
	game.session.roster.erase(100);game.session.poses.erase(100);school.roster_changed()
	join(101,guest,desk);rooms._check_students()
	check(guest_paper.owner==101 and not guest_paper.get("stowed",false) and guest_paper.answers["0"]=="saved room answer" and activity.deadline==deadline,"Room reconnect hid its held paper, lost answers or extended the timer.")
	for paper: Dictionary in school._public_state(101).papers.values():verify_private(paper.project)
	fill_correct(host_paper);verify_retry(host_paper)
	var early: Dictionary=school._public_state(1).papers[host_paper.id].mark
	check(early.feedback.all(func(row):return not row.has("expected") and not row.has("explanation")),"Early room feedback disclosed solutions.")
	var host_record: Dictionary=school.archive[host].values().filter(func(record):return record.get("assessment_id","")==id)[0]
	var early_record: Dictionary=school._public_grade_record(host_record)
	check(not early_record.has("submitted_work") and early_record.written_result.feedback.all(func(row):return not row.has("expected") and not row.has("explanation")),"Early room grade RPC/reconnect record disclosed private grading data.")
	fill_correct(guest_paper);school._mark(guest_paper,false);finish_npcs(activity)
	rooms._advance()
	check(rooms.classes.has(room) and school.assessment_grading_pending(id,activity.students.keys()),"Room class completed before its last rubric grade.")
	grade_tick();rooms._advance()
	check(not rooms.classes.has(room),"Room class remained active after human/NPC marks.")
	verify_progress(host,"MTH255",7,id);verify_progress(guest,"MTH255",7,id)
	for paper: Dictionary in school._public_state(101).papers.values():verify_private(paper.project)
	for peer in [100,101]:game.session.roster.erase(peer);game.session.poses.erase(peer)
	school.roster_changed()

func exam_policy_cases() -> void:
	for course in ["MTH147","MTH255"]:
		var final_week: int=school.course_bridge.weeks(course,"lecture").size()
		var result: Dictionary=school.start_activity({"mode":"Course","course_id":course,"kind":"lecture","week":final_week,"difficulty":2,"ai_teaching":true})
		check(result.get("ok",false) and school.project.get("is_exam",false),"Native math exam fixture was not identified.")
		var native_seconds:=float(school.project.get("assessment_policy",{}).get("default_seconds",1800.))
		check(not school.activity.get("ordinary_lecture",true) and school.assessment_seconds==native_seconds and not Plan.coverage_driven(school.activity,school.presentation),"Weekly math exam received ordinary-lecture timing or progression.")
		check(Assessment.compile(school.project,{"engine":Assessment.ENGINE,"reviewed":true,"questions":[{},{},{},{},{},{}]},"exam").is_empty(),"Authored compile replaced a native exam.")
		school.phase="complete";school.class_start.cancel()
		check(school.start_activity({"mode":"Freeplay"}).get("ok",false),"Exam-policy fixture could not return to Freeplay.")
		var room_info: Dictionary=school.room_bridge.room(course,"lecture","")
		var room:=str(room_info.id);move_host(rooms.signs[room].desk)
		check(rooms._start(room,{"kind":"lecture","course_id":course,"week":final_week,"difficulty":2})=="","Native room mathematics exam did not start.")
		var activity: Dictionary=rooms.classes[room];activity.ai_teaching=true
		check(not activity.get("ordinary_lecture",true) and activity.assessment_seconds==native_seconds and not Plan.coverage_driven(activity,activity.teaching),"Room exam did not preserve native timing and curriculum behavior.")
		rooms.classes.erase(room)
	check(not Assessment.ordinary_lecture({"kind":"lecture","week":3,"official_curriculum_id":"midterm"}),"An explicitly configured extra assessment was classified as ordinary.")
