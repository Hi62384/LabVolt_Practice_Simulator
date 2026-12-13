extends SceneTree
## Enumerate real provider lectures and eligible teachers. Exercise actual
## strict generation, review admission and installation with source-specific
## fixture compositions; no live AI credentials, multiplayer or runtime fallback.
const Provider=preload("res://scripts/campus_course_provider.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Curriculum=preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Full=preload("res://tests/campus/academics/full_dynamic_lecture_fixtures.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
const Roster=preload("res://scripts/campus/academics/faculty_roster.gd")

class FixtureProvider extends Node:
	var data: Dictionary={}
	var generated:=0
	var reviewed:=0
	var alternate_responses: int=0
	var adapted_ids: Dictionary={}
	func respond_lecture_content(prompt: String,_timeout: float,_tokens: int,purpose: String,guard: Callable) -> Dictionary:
		if not guard.call():return {"ok":false,"cancelled":true}
		var context: Variant=JSON.parse_string(prompt.substr(prompt.rfind("\n")+1))
		if purpose=="segment_review" and context is Array:
			reviewed+=1
			var decisions: Array=[]
			for item: Dictionary in context:decisions.append({"id":item.id,"valid":true,"reason":"Controlled test semantic decision."})
			return {"ok":true,"text":JSON.stringify({"decisions":decisions})}
		if purpose!="segment_plan" or not context is Dictionary:return {"ok":false,"error":"Unexpected generation request."}
		if context.get("source_version","")!=data.get("source_version",""):return {"ok":false,"error":"Source mismatch."}
		generated+=1
		var entries: Array=[]
		for fact: Dictionary in context.get("requirements",[]):
			var item: Dictionary=data.get("items",{}).get(str(fact.id),{})
			if item.is_empty():return {"ok":false,"error":"No source-specific fixture for "+str(fact.id)}
			if not context.get("validation_feedback",[]).is_empty() or context.get("recovery_mode","")=="single_required_concept":
				var alternate: Dictionary=data.get("repair_items",{}).get(str(fact.id),{})
				if not alternate.is_empty():
					item=alternate;alternate_responses+=1;adapted_ids[str(fact.id)]=true
			entries.append(item.duplicate(true))
			for activity: Dictionary in data.get("activities",{}).get(str(fact.id),[]):
				if activity.method in context.get("available_methods",[]):entries.append(activity.duplicate(true))
		return {"ok":true,"text":JSON.stringify({"minisegments":entries})}

func _initialize() -> void:call_deferred("run")
func run() -> void:
	var report_path:=""
	var selected_course:=""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):report_path=argument.trim_prefix("--report=")
		if argument.begins_with("--course="):selected_course=argument.trim_prefix("--course=")
	var provider:=Provider.new()
	var fixture:=FixtureProvider.new();root.add_child(fixture)
	var report:={"live_ai":false,"multiplayer":false,"scope":"all provider weeks and eligible teachers; fresh generation, bounded repair, explicit source recovery and installation","classes":[],"failed":0,"passed":0,"strict_classes":0,"recovered_classes":0,"stages":0,"facts":0,"source_recovered_facts":0,"reference_only_facts":0,"forced_reference_stages":0}
	for course_info: Dictionary in provider.catalog():
		var course:=str(course_info.id)
		if not selected_course.is_empty() and course!=selected_course:continue
		var teachers: Array=Roster.eligible([course])
		if teachers.is_empty():
			report.failed+=1;printerr("No eligible teachers for "+course)
		for week_info: Dictionary in provider.weeks(course,"lecture"):
			var week:=int(week_info.week)
			var lesson:=provider.lesson_for_assignment({"course_id":course,"kind":"lecture","week":week,"difficulty":0,"seed":147})
			var source:=Sources.build(lesson,{"course_id":course,"week":week,"kind":"lecture","difficulty":0})
			var fixed:=Curriculum.from_source(source)
			for teacher in teachers:
				var row:={"course":course,"week":week,"teacher":str(teacher),"stages":0,"facts":source.get("facts",[]).size(),"errors":[],"strict_fixture_errors":[],"source_recovered_facts":0,"reference_only_facts":0,"recovered_stages":[]}
				if not fixed.get("ok",false):
					row.errors.append({"phase":"curriculum","errors":fixed.get("errors",[])})
				else:
					fixture.data=Full.build(course,week,str(teacher))
					fixture.generated=0;fixture.reviewed=0;fixture.alternate_responses=0;fixture.adapted_ids.clear()
					# A bad composition is a deliberately exercised reliability
					# input, not proof that generation passed. Source identity
					# mismatches and missing curriculum remain fatal.
					row.strict_fixture_errors=fixture.data.get("errors",[]).duplicate(true)
					var source_ids: Array=source.get("facts",[]).map(func(fact):return str(fact.id))
					if fixture.data.get("source_ids",[])!=source_ids or fixture.data.get("source_version","")!=source.get("source_version","") or fixture.data.get("items",{}).size()!=source_ids.size() or fixture.data.get("validation",[]).size()!=source_ids.size() or fixture.data.get("validation",[]).any(func(item):return not item.get("source_unchanged",false)):
						row.errors.append({"phase":"fixture_source_identity","errors":fixture.data.get("errors",[])})
					var presentation:=lesson.duplicate(true)
					presentation.curriculum_source=source;presentation.stages=fixed.stages
					var session_state: Dictionary={}
					var session:=Plans.Generation.ensure_session(session_state,course+":"+str(week)+":"+str(teacher),str(source.source_version))
					var policy: Dictionary={}
					for index in presentation.stages.size():
						var stage:=Plans.preparation_stage(presentation,index)
						stage.generated_presentation=true;stage.presentation_session_id=session
						stage.has_board=true;stage.participant_count=1;stage.classroom_events_available=true;stage.procedural_animation_available=true
						var planning:=Plans.preparation_context(presentation,index)
						planning.presentation_session_id=session
						# Force complete source recovery once per real course/week
						# (not per teacher; the source layout is teacher-independent).
						if teacher==teachers[0]:
							var forced:=Plans.recover_from_source(stage,planning,Characters.teacher(str(teacher)),"neutral",{"ok":false,"error":"Controlled provider outage."},func():return true)
							if not forced.get("ok",false):
								row.errors.append({"phase":"forced_reference_recovery","segment":stage.id,"errors":forced.get("errors",[])})
							else:
								var isolated: Dictionary={}
								Plans.install(isolated,stage,forced.plan)
								if not forced.plan.get("presentation_ready",false) or forced.plan.validation.source_recovered_ids!=stage.required_fact_ids:
									row.errors.append({"phase":"forced_reference_installation","segment":stage.id,"errors":forced.plan.get("presentation_errors",[])})
								else:
									for entry: Dictionary in forced.plan.minisegments:
										var trusted: Array=stage.trusted_facts.filter(func(fact):return entry.concept_ids==[str(fact.id)])
										if trusted.size()!=1 or entry.narration!=Plans.SpeechText.presentation_text(Plans.SpeechMathText.display(str(trusted[0].text))):
											row.errors.append({"phase":"forced_reference_content","segment":stage.id,"item":entry.id})
									if isolated.has("lecture_taught_facts"):row.errors.append({"phase":"forced_reference_premature_receipt","segment":stage.id})
									report.forced_reference_stages+=1
						var result:=await Plans.generate_resilient(fixture,stage,planning,Characters.teacher(str(teacher)),"neutral",func():return true,policy)
						if not result.get("ok",false):
							row.errors.append({"phase":"production_generation","segment":stage.id,"errors":result.get("errors",[result.get("error","unknown")])})
							continue
						Plans.install(session_state,stage,result.plan)
						if not Plans.prepared_for_session(result.plan,stage,str(stage.source_fingerprint),session):
							row.errors.append({"phase":"installation","segment":stage.id,"errors":result.plan.get("presentation_errors",[])})
							continue
						var covered: Dictionary={}
						for entry: Dictionary in result.plan.minisegments:
							for id in entry.get("completion_requirements",[]):covered[str(id)]=true
							if entry.get("origin","")=="source_recovery":
								if not entry.prepared_slide.get("source_recovery",false):row.errors.append({"phase":"recovery_provenance","segment":stage.id,"item":entry.id})
								var trusted: Array=stage.trusted_facts.filter(func(fact):return entry.concept_ids==[str(fact.id)])
								if trusted.size()!=1 or entry.narration!=Plans.SpeechText.presentation_text(Plans.SpeechMathText.display(str(trusted[0].text))):
									row.errors.append({"phase":"recovery_content","segment":stage.id,"item":entry.id})
								if entry.prepared_slide.get("origin","")=="source_recovery_reference":row.reference_only_facts+=entry.completion_requirements.size()
						if covered.size()!=stage.required_fact_ids.size() or not stage.required_fact_ids.all(func(id):return covered.has(str(id))):row.errors.append({"phase":"source_coverage","segment":stage.id})
						var recovery_ids: Array=result.plan.get("validation",{}).get("source_recovered_ids",[])
						if not recovery_ids.is_empty():
							row.source_recovered_facts+=recovery_ids.size()
							row.recovered_stages.append({"segment":stage.id,"facts":recovery_ids,"reason":result.plan.get("recovery_reason",""),"errors":result.plan.get("recovery_errors",[])})
						row.stages+=1
					if row.stages!=presentation.stages.size():row.errors.append({"phase":"coverage","expected":presentation.stages.size(),"ready":row.stages})
					if session_state.has("lecture_taught_facts"):row.errors.append({"phase":"premature_delivery_receipt"})
					row.generation_requests=fixture.generated;row.review_requests=fixture.reviewed
					row.alternate_responses=fixture.alternate_responses
					row.adapted_fact_ids=fixture.adapted_ids.keys()
					report["alternate_responses"]=int(report.get("alternate_responses",0))+fixture.alternate_responses
				row.passed=row.errors.is_empty()
				report.classes.append(row);report.stages+=int(row.stages);report.facts+=int(row.facts)
				report.source_recovered_facts+=int(row.source_recovered_facts)
				report.reference_only_facts+=int(row.reference_only_facts)
				if row.passed:
					report.passed+=1
					if row.source_recovered_facts==0:report.strict_classes+=1
					else:report.recovered_classes+=1
				else:
					report.failed+=1
					printerr("COURSE_GENERATION_FAILURE ",JSON.stringify(row.errors))
				print("COURSE_GENERATION ",course," week ",week," ",teacher," ", "PASS" if row.passed else "FAIL"," ready stages=",row.stages," source recovered=",row.source_recovered_facts," reference only=",row.reference_only_facts)
			await process_frame
	if report.classes.is_empty():
		report.failed+=1;printerr("No lecture classes discovered; check the course inventory.")
	if not report_path.is_empty():
		var file:=FileAccess.open(report_path,FileAccess.WRITE)
		if file==null:report.failed+=1;printerr("Cannot write all-course generation report.")
		else:file.store_string(JSON.stringify(report,"\t"));file.close()
	print("ALL_COURSE_FRESH_GENERATION ","PASS" if report.failed==0 else "FAIL"," passed=",report.passed," failed=",report.failed," validated stages=",report.stages," source facts=",report.facts," strict classes=",report.strict_classes," recovered classes=",report.recovered_classes," recovered facts=",report.source_recovered_facts," reference only=",report.reference_only_facts," forced reference stages=",report.forced_reference_stages," alternate responses=",report.get("alternate_responses",0))
	fixture.queue_free();await process_frame
	quit(0 if report.failed==0 else 1)
