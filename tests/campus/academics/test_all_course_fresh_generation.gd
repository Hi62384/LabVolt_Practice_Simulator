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
	var report:={"live_ai":false,"multiplayer":false,"scope":"all provider weeks and eligible teachers; strict generated fixture admission and installation","classes":[],"failed":0,"passed":0,"stages":0,"facts":0}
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
				var row:={"course":course,"week":week,"teacher":str(teacher),"stages":0,"facts":source.get("facts",[]).size(),"errors":[]}
				if not fixed.get("ok",false):
					row.errors.append({"phase":"curriculum","errors":fixed.get("errors",[])})
				else:
					fixture.data=Full.build(course,week,str(teacher))
					fixture.generated=0;fixture.reviewed=0
					if not fixture.data.get("errors",[]).is_empty():row.errors.append({"phase":"fixture_export","errors":fixture.data.errors})
					var presentation:=lesson.duplicate(true)
					presentation.curriculum_source=source;presentation.stages=fixed.stages
					var session_state: Dictionary={}
					var session:=Plans.Generation.ensure_session(session_state,course+":"+str(week)+":"+str(teacher),str(source.source_version))
					for index in presentation.stages.size():
						var stage:=Plans.preparation_stage(presentation,index)
						stage.generated_presentation=true;stage.presentation_session_id=session
						stage.has_board=true;stage.participant_count=1;stage.classroom_events_available=true;stage.procedural_animation_available=true
						var planning:=Plans.preparation_context(presentation,index)
						planning.presentation_session_id=session
						var result:=await Plans.generate_fresh(fixture,stage,planning,Characters.teacher(str(teacher)),"neutral",func():return true)
						if not result.get("ok",false):
							row.errors.append({"phase":"production_generation","segment":stage.id,"errors":result.get("errors",[result.get("error","unknown")])})
							continue
						Plans.install(session_state,stage,result.plan)
						if not result.plan.get("presentation_ready",false) or result.plan.get("origin","")!="ai" or result.plan.get("validation",{}).get("semantic","")!="reviewed":
							row.errors.append({"phase":"installation","segment":stage.id,"errors":result.plan.get("presentation_errors",[])})
							continue
						row.stages+=1
					if row.stages!=presentation.stages.size():row.errors.append({"phase":"coverage","expected":presentation.stages.size(),"ready":row.stages})
					row.generation_requests=fixture.generated;row.review_requests=fixture.reviewed
				row.passed=row.errors.is_empty()
				report.classes.append(row);report.stages+=int(row.stages);report.facts+=int(row.facts)
				if row.passed:report.passed+=1
				else:report.failed+=1
				print("COURSE_GENERATION ",course," week ",week," ",teacher," ", "PASS" if row.passed else "FAIL"," ready stages=",row.stages)
			await process_frame
	if report.classes.is_empty():
		report.failed+=1;printerr("No lecture classes discovered; check the course inventory.")
	if not report_path.is_empty():
		var file:=FileAccess.open(report_path,FileAccess.WRITE)
		if file==null:report.failed+=1;printerr("Cannot write all-course generation report.")
		else:file.store_string(JSON.stringify(report,"\t"));file.close()
	print("ALL_COURSE_FRESH_GENERATION ","PASS" if report.failed==0 else "FAIL"," passed=",report.passed," failed=",report.failed," validated stages=",report.stages," source facts=",report.facts)
	fixture.queue_free();await process_frame
	quit(0 if report.failed==0 else 1)
