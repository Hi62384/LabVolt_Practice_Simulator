extends SceneTree
## Local fixtures validate question schemas across every content context,
## including native exam topics. Runtime authored routing excludes those exams.
## This does not establish live model authoring quality.
const Assessment=preload("res://scripts/campus/academics/authored_assessment.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
var failures: Array[String]=[]
var checks:=0
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func run() -> void:
	var provider:=Provider.new()
	var contexts: Dictionary={}
	var drafts: Dictionary={}
	var fixture_python:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("author_fixture_python="):fixture_python=arg.trim_prefix("author_fixture_python=")
		if arg.begins_with("fixture="):
			var file:=FileAccess.open(arg.trim_prefix("fixture="),FileAccess.READ)
			if file!=null:
				var parsed: Variant=JSON.parse_string(file.get_as_text())
				if parsed is Dictionary:drafts=parsed
	var operations:=0;var authored:=0;var diagrams:=0;var max_context:=0
	var ordinary_contexts:=0;var exam_contexts:=0
	var started:=Time.get_ticks_usec()
	for course: Dictionary in provider.catalog():
		var code:=str(course.id)
		for week: Dictionary in provider.weeks(code,"lecture"):
			var number:=int(week.week);var key:=code+":"+str(number)
			if week.get("is_exam",false):exam_contexts+=1
			else:ordinary_contexts+=1
			var lesson: Dictionary=provider.lesson(code,number,"lecture",420,2,147)
			var source:=Sources.build(lesson,{"course_id":code,"week":number,"difficulty":2})
			var recipe:=Validator.local_recipe(source,number+29)
			var checked:=Validator.validate(JSON.stringify(recipe),source)
			check(checked.get("ok",false),"Invalid prerequisite fixture "+key)
			if not checked.get("ok",false):continue
			var presentation:=lesson.duplicate(true)
			presentation.curriculum_source=source;presentation.dynamic_curriculum=true;presentation.stages=checked.stages
			var delivered:={"lecture_taught_facts":{}}
			for fact: Dictionary in source.facts:delivered.lecture_taught_facts[fact.id]=true
			var complete:=Plan.completed_presentation(presentation,delivered)
			var project:={"course_id":code,"week":number,"kind":"lecture","difficulty":2}
			var ctx:=Assessment.context(project,complete)
			check(not ctx.has("error"),"Assessment evidence failed "+key+": "+str(ctx.get("error","")))
			if ctx.has("error"):continue
			check(ctx.sources.size()==source.facts.size(),"Completed evidence was dropped "+key)
			check(ctx.objectives.size()==source.objectives.size(),"Completed objectives were dropped "+key)
			check(Assessment.generation_prompt(ctx).length()<=64000,"Request exceeds host context bound "+key)
			max_context=maxi(max_context,Assessment.generation_prompt(ctx).length())
			contexts[key]=ctx;diagrams+=ctx.diagrams.size()
			if code=="MTH255" and number==7:
				check("ln" in ctx.allowed_functions,"Taught inverse-exponential logarithms are unavailable to week 7 assessments.")
				var log_source: int=ctx.sources.find_custom(func(fact):return "ln(y/A)" in str(fact.text))
				check(log_source>=0,"Trusted inverse-exponential evidence is missing.")
				if log_source>=0:
					var logarithm:=Assessment.validate_question({"kind":"numeric","prompt":"Apply the inverse-exponential time relationship for a ratio of 2 and unit growth constant.","sources":[log_source],"task":{"operation":"evaluate","parameters":{"expression":"ln(2)","angle_unit":"radians"}}},ctx)
					check(not logarithm.has("error") and absf(float(logarithm.get("answer",0))-.69314718056)<1e-10,"Taught natural-log application cannot be independently validated.")
			for operation: Dictionary in ctx.calculations:
				var result:=Assessment.solve({"operation":operation.operation,"parameters":operation.parameters_example})
				check(result.get("ok",false),"Unsupported advertised calculation "+key+" "+str(operation.operation));operations+=1
			# Alternate valid groupings of identical facts share a content bank.
			var alternate:=Validator.validate(JSON.stringify(Validator.local_recipe(source,number+1009)),source)
			presentation.stages=alternate.stages
			var other:=Assessment.context(project,Plan.completed_presentation(presentation,delivered))
			check(other.get("fingerprint")==ctx.fingerprint,"Regrouping invalidated identical trusted content "+key)
			# A single changed trusted source must invalidate it.
			var changed:=complete.duplicate(true);changed.curriculum_source.source_version="changed"
			check(Assessment.context(project,changed).get("fingerprint")!=ctx.fingerprint,"Source version failed to invalidate a paper "+key)
			if drafts.has(key):
				var paper:=Assessment.validate(drafts[key],ctx)
				check(not paper.has("error"),"Authored provider fixture rejected "+key+": "+str(paper.get("error","")))
				if not paper.has("error"):authored+=1
	var dump:=FileAccess.open("user://assessment_contexts.json",FileAccess.WRITE)
	if dump!=null:dump.store_string(JSON.stringify(contexts));dump.close()
	if not fixture_python.is_empty():
		var output: Array=[]
		var output_path:=ProjectSettings.globalize_path("user://assessment_drafts.json")
		var status:=OS.execute(fixture_python,[ProjectSettings.globalize_path("res://tests/campus/ai/lecture_fixture_content.py"),"--contexts",ProjectSettings.globalize_path("user://assessment_contexts.json"),"--output",output_path],output,true)
		check(status==0,"Python provider fixture failed: "+str(output))
		var file:=FileAccess.open(output_path,FileAccess.READ)
		if status==0 and file!=null:
			var parsed: Variant=JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:drafts=parsed
		for key in contexts:
			var paper:=Assessment.validate(drafts.get(key),contexts[key])
			check(not paper.has("error"),"Authored provider fixture rejected "+key+": "+str(paper.get("error","")))
			if not paper.has("error"):authored+=1
	if not drafts.is_empty():check(authored==contexts.size(),"Not every course/week received a complete authored fixture")
	print("ASSESSMENT_CURRICULUM_METRICS ",JSON.stringify({"weeks":contexts.size(),"ordinary_lecture_contexts":ordinary_contexts,"native_exam_contexts":exam_contexts,"authored_fixture_papers":authored,"scope":"Question-schema validation; native exams excluded from runtime authored-paper routing.","advertised_operations":operations,"supported_diagrams":diagrams,"max_request_chars":max_context,"caller_ms":(Time.get_ticks_usec()-started)/1000.,"context_path":ProjectSettings.globalize_path("user://assessment_contexts.json"),"live_ai":false}))
	print("ASSESSMENT_CURRICULUM ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
