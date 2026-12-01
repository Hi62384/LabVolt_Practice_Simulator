extends SceneTree
## Production permanent-curriculum startup and contrasting per-segment plans.
## Local content fixtures do not establish live model teaching quality.
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Segments=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Profiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")

class Client extends Node:
	var captured: Array=[]
	func respond_lecture_content(prompt: String,_seconds: float,_tokens: int,purpose: String,_guard: Callable) -> Dictionary:
		captured.append({"prompt":prompt,"purpose":purpose})
		return {"ok":false,"error":"No provider should be needed to load the curriculum."}
class School extends Node:
	var activity: Dictionary={}
	var phase:="lesson"
class Game extends Node:
	var school:=School.new()
	var host_openai:=Client.new()
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:pass
	func _debug_event(_room: String,_kind: String,_detail: Dictionary) -> void:pass
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);printerr(message)

func run() -> void:
	var provider:=Provider.new()
	var original: Dictionary=provider.lesson("ELM253",1,"lecture",420,2,147)
	var reference:=Plan.build(original,{},147,true)
	var fingerprint:=JSON.stringify(reference.curriculum_recipe,"",true)
	var game:=Game.new();game.add_child(game.school);game.add_child(game.host_openai)
	var faculty:=Faculty.new();game.add_child(faculty);faculty.game=game
	var prompts: Dictionary={}
	var methods: Dictionary={}
	var largest_prompt:=0
	for teacher in Profiles.TEACHERS:
		var character:=Characters.teacher(teacher)
		var state:={"id":"permanent-start-"+str(teacher),"teacher":teacher,"course_id":"ELM253","week":1,"difficulty":2,"kind":"lecture","phase":"lesson","ai_teaching":true,"lecture_segment":0}
		var presentation:=Plan.build(original,character.get("traits",{}),str(teacher).hash(),true)
		game.school.activity=state
		check(faculty._curriculum_ready("ety155_lecture",state,presentation,true),"Permanent curriculum failed to start: "+str(teacher))
		check(state.get("lecture_curriculum","")=="predefined" and not state.get("ai_waiting",false) and not state.has("preparation_failed"),"Curriculum startup entered a provider waiting state: "+str(teacher))
		check(JSON.stringify(presentation.curriculum_recipe,"",true)==fingerprint,"Teacher changed the permanent main segments: "+str(teacher))
		check(game.host_openai.captured.is_empty(),"Curriculum startup sent an obsolete generation request")
		check(not state.has("lecture_segment_plans"),"Curriculum startup generated all segment plans in advance")
		var stage: Dictionary=presentation.stages[0].duplicate(true)
		stage.has_board=true;stage.participant_count=3
		var request:=Segments.prompt(stage,state,character)
		check(request.get("ok",false),"Teacher planning context exceeded its budget: "+str(teacher))
		largest_prompt=maxi(largest_prompt,int(request.get("chars",0)))
		prompts[teacher]=request.text
		var fallback:=Segments.fallback(stage,character,state)
		check(fallback.get("ok",false),"Teacher's dependable local plan was invalid: "+str(teacher)+str(fallback.get("errors",[])))
		if fallback.get("ok",false):
			methods[teacher]=fallback.plan.minisegments.map(func(item):return item.method)
			Segments.install(state,stage,fallback.plan)
			check(state.lecture_segment_plans.size()==1 and state.lecture_segment_plans.has("0"),"Planning the first segment also generated future segments")
			check(state.get("lecture_taught_facts",{}).is_empty(),"Installing a plan falsely credited instructional delivery")
	game.free()
	check(prompts.get("mr_bro","")!=prompts.get("dr_volts",""),"Teacher personality did not reach the segment planner")
	check(methods.get("mr_bro",[])!=methods.get("dr_volts",[]),"Contrasting teachers have identical teaching methods")
	check(methods.get("mr_bro",[]).has("consult_notes") and methods.get("mr_bro",[]).has("independent_example"),"Mr Bro lost notes consultation and real independent work")
	check(methods.get("dr_volts",[]).has("draw_board"),"Dr Volts did not use relevant physical illustrations")
	var bro:=Characters.teacher("mr_bro")
	check(is_equal_approx(float(bro.traits.teaching_competence),.20) and is_equal_approx(float(bro.traits.teaching_effort),.08) and is_equal_approx(float(bro.knowledge_domains.electronics),.30),"Mr Bro's low teaching motivation or limited knowledge drifted")
	var math_assignment:={"course_id":"MTH147","kind":"lecture","week":1,"difficulty":2,"seed":1}
	var math_first: Dictionary=provider.lesson_for_assignment(math_assignment)
	math_assignment.seed=9881
	check(JSON.stringify(math_first)==JSON.stringify(provider.lesson_for_assignment(math_assignment)),"Ordinary math source content depends on assessment randomization")
	# Permanent topic structure rejects an attempted merge as well as omissions.
	var source: Dictionary=reference.curriculum_source
	var recipe:=Validator.local_recipe(source)
	var changed:=recipe.duplicate(true)
	changed.segments[0].fact_ids.append_array(changed.segments[1].fact_ids)
	changed.segments.remove_at(1)
	check(not Validator.validate(JSON.stringify(changed),source).get("ok",false),"Adjacent predefined main segments were combined")
	print("CURRICULUM_TEACHER_PROFILES ","PASS" if failures.is_empty() else "FAIL"," ",JSON.stringify({"checks":checks,"teachers":Profiles.TEACHERS.size(),"largest_prompt_chars":largest_prompt,"methods":methods,"live_ai":false,"main_scene":false}))
	quit(0 if failures.is_empty() else 1)
