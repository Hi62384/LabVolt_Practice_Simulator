extends SceneTree
## Real predefined curriculum -> production prompt -> HTTP fixture -> validator.
## The fixture supplies authored paper data and mocked semantic judgments only.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Assessment=preload("res://scripts/campus/academics/authored_assessment.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Predefined=preload("res://scripts/campus/academics/predefined_curriculum.gd")
var failures: Array[String]=[]

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	if not value:failures.append(message);push_error(message)

func run() -> void:
	create_timer(35.).timeout.connect(func():push_error("ASSESSMENT_PROVIDER_CONTRACT timeout");quit(1))
	var client:=Client.new();client._environment_key_disconnected=true;root.add_child(client)
	client.set_session_key("sk-test-12345678901234567890")
	client.configure("gpt-5.4-mini",7000,"",true)
	var port:=OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")
	check(not port.is_empty() and client.set_local_test_endpoint("http://127.0.0.1:"+port+"/v1"),"Local HTTP fixture endpoint is required.")
	if failures.is_empty():
		var provider:=Provider.new()
		for course in ["ELM253","ETY155","MTH147","MTH255"]:
			var project:={"course_id":course,"week":1,"kind":"lecture","difficulty":2}
			var lesson: Dictionary=provider.lesson(course,1,"lecture",420,2,147)
			var source:=Sources.build(lesson,project)
			var curriculum:=Predefined.from_source(source)
			check(curriculum.get("ok",false),"Predefined curriculum rejected for "+course)
			if not curriculum.get("ok",false):continue
			lesson.curriculum_source=source;lesson.stages=curriculum.stages;lesson.dynamic_curriculum=true;lesson.coverage_complete=true
			var context:=Assessment.context(project,lesson)
			check(not context.has("error"),"Assessment context rejected for "+course)
			if context.has("error"):continue
			var response: Dictionary=await client.respond_lecture_content(Assessment.generation_prompt(context),15.,7000,"assessment",func():return true)
			check(response.get("ok",false),"Real assessment prompt failed HTTP fixture transport for "+course+": "+str(response.get("error","")))
			if not response.get("ok",false):continue
			var accepted:=Assessment.validate(JSON.parse_string(str(response.get("text",""))),context)
			check(not accepted.has("error"),"Authored paper rejected for "+course+": "+str(accepted.get("error","")))
			if accepted.has("error"):continue
			var reviewed: Dictionary=await client.respond_lecture_content(Assessment.review_prompt(context,accepted),15.,2000,"assessment_review",func():return true)
			check(not Assessment.review_result(str(reviewed.get("text","")),accepted.questions.size()).has("error"),"Authored paper semantic fixture review failed for "+course)
			check(accepted.source=="ai_generated" and accepted.questions.size()>=6,"Fixture paper silently used a local/course-engine fallback.")
	client.queue_free();await process_frame
	print("ASSESSMENT_PROVIDER_CONTRACT ","PASS" if failures.is_empty() else "FAIL "+str(failures.size()))
	quit(0 if failures.is_empty() else 1)
