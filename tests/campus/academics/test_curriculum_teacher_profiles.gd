extends SceneTree
## Production curriculum/cache/teacher delivery contracts with controlled transport.
## These tests exercise native code, not live model quality.
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Profiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")
const Cache=preload("res://scripts/campus/academics/curriculum_cache.gd")
const ClientScript=preload("res://scripts/campus/ai/host_openai_client.gd")

class Client extends Node:
	var model:="fixture"
	var captured: Array=[]
	var response: Dictionary={}
	var on_request: Callable
	func respond_lecture_content(prompt: String,seconds: float,tokens: int,purpose: String,guard: Callable) -> Dictionary:
		captured.append({"prompt":prompt,"timeout":seconds,"tokens":tokens,"purpose":purpose,"current":guard.call()})
		if on_request.is_valid():on_request.call()
		return response.duplicate(true)
class School extends Node:
	var activity:={}
	var phase:="lesson"
class Game extends Node:
	var school:=School.new()
	var host_openai:=Client.new()
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:pass
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:run.call_deferred()

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);printerr(message)

func run() -> void:
	var provider:=Provider.new()
	var state:={"id":"curriculum-profile-request","teacher":"mr_bro","course_id":"ELM253","week":1,"difficulty":2,"kind":"lecture","ai_teaching":true}
	var presentation: Dictionary=provider.lesson("ELM253",1,"lecture",420,2,147)
	var source:=Plan.prepare_curriculum(presentation,state)
	# Use a unique isolated test fingerprint so a previous run cannot mask a
	# provider failure or bypass the trusted-source recovery branch.
	source.source_version=(str(source.source_version)+str(Time.get_ticks_usec())).sha256_text()
	var prompt:=Plan.curriculum_prompt(state,presentation)
	var key:=Cache._key(source)
	for teacher in Profiles.TEACHERS:
		var changed:=state.duplicate(true);changed.teacher=teacher
		var character:=Characters.teacher(teacher)
		check(Plan.curriculum_prompt(changed,presentation,{"curiosity":.01},character)==prompt,"Teacher altered curriculum prompt: "+teacher)
		check(Cache._key(source,teacher,character)==key,"Teacher altered curriculum cache key: "+teacher)
	var math_assignment:={"course_id":"MTH147","kind":"lecture","week":1,"difficulty":2,"seed":1}
	var math_first: Dictionary=provider.lesson_for_assignment(math_assignment)
	math_assignment.seed=9881
	check(JSON.stringify(math_first)==JSON.stringify(provider.lesson_for_assignment(math_assignment)),"Ordinary math curriculum depends on the assessment seed")

	var recipe:=Validator.local_recipe(source,0)
	var compact:={"version":Validator.VERSION,"source_version":source.source_version,"segments":[]}
	for segment in recipe.segments:
		compact.segments.append({"title":segment.title,"learning_objective":segment.learning_objective,"fact_ids":segment.fact_ids.duplicate()})
	check(Validator.normalize(JSON.stringify(compact),source).get("ok",false),"Compact provider schema rejected valid material")
	var synonymous:=compact.duplicate(true);synonymous.segments[0].title="A different way to describe this topic"
	check(Validator.normalize(JSON.stringify(synonymous),source).get("ok",false),"Descriptive wording was not repaired")
	var missing:=compact.duplicate(true);missing.segments.pop_back()
	check(not Validator.normalize(JSON.stringify(missing),source).get("ok",false),"Missing required knowledge accepted")
	var unknown:=compact.duplicate(true);unknown.segments[0].fact_ids[0]="invented:fact"
	check(not Validator.normalize(JSON.stringify(unknown),source).get("ok",false),"Invented fact accepted")
	var duplicate:=compact.duplicate(true);duplicate.segments.append(duplicate.segments[0])
	check(not Validator.normalize(JSON.stringify(duplicate),source).get("ok",false),"Duplicated material accepted")
	check(not Validator.normalize('{"segments":[',source).get("ok",false),"Truncated JSON accepted")
	var schema:=ClientScript.curriculum_format()
	check(schema.strict and schema.schema.properties.segments.items.required.has("fact_ids"),"Provider curriculum schema does not require references")

	var game:=Game.new();game.add_child(game.school);game.add_child(game.host_openai)
	var faculty:=Faculty.new();game.add_child(faculty);faculty.game=game
	game.school.activity=state
	game.host_openai.response={"ok":false,"code":"fixture_timeout","error":"Timed out"}
	faculty.curriculum_requests["probe"]={"sent":true,"attempts":1}
	await faculty._generate_curriculum("ety155_lecture",state,presentation,true,"probe")
	check(not state.has("lecture_curriculum") and faculty.curriculum_requests.get("probe",{}).has("reason"),"First failure did not enter bounded correction")
	faculty.curriculum_requests["probe"].attempts=2
	game.host_openai.response={"ok":true,"text":'{"segments":['}
	await faculty._generate_curriculum("ety155_lecture",state,presentation,true,"probe")
	check(state.get("lecture_curriculum","")=="trusted_local" and not state.has("preparation_failed") and not state.has("ai_status") and not faculty.curriculum_requests.has("probe"),"Second failure did not recover to the validated local curriculum")
	check(game.host_openai.captured.size()==2,"Recovery made an unexpected number of provider requests")
	if game.host_openai.captured.size()==2:
		check("fixture_timeout" in str(game.host_openai.captured[1].prompt),"Correction request did not include the specific failure")
		check(game.host_openai.captured[0].tokens==Plan.CURRICULUM_OUTPUT_TOKENS and game.host_openai.captured[0].current,"Provider request lost budget or lifecycle guard")
	var other:=presentation.duplicate(true)
	check(Plan.apply_cached_curriculum(other,"dr_volts",234),"Another teacher could not reuse the recovered curriculum")
	check(JSON.stringify(other.get("curriculum_recipe",{}))==JSON.stringify(presentation.get("curriculum_recipe",{})),"Shared cache changed the accepted recipe")
	var departing:=state.duplicate(true);departing.erase("lecture_curriculum")
	var newer:={"id":"replacement"}
	game.school.activity=departing
	game.host_openai.response={"ok":true,"text":JSON.stringify(compact)}
	game.host_openai.on_request=func():game.school.activity=newer
	faculty.curriculum_requests["stale"]={"sent":true,"attempts":1}
	await faculty._generate_curriculum("ety155_lecture",departing,presentation.duplicate(true),true,"stale")
	check(not departing.has("lecture_curriculum") and not newer.has("lecture_curriculum") and not faculty.curriculum_requests.has("stale"),"Departed class received an obsolete provider result")
	game.free()

	var bro:=Characters.teacher("mr_bro")
	check(is_equal_approx(float(bro.traits.teaching_competence),.20) and is_equal_approx(float(bro.traits.teaching_effort),.08) and is_equal_approx(float(bro.knowledge_domains.electronics),.30),"Mr Bro's teaching knowledge or motivation drifted")
	var counts:={}
	var board:={"index":0,"steps":["A capacitor stores electric charge."],"course_id":"ELM253","class_objective":"concept","has_board":true,"participant_count":3,"physical_demo_available":true}
	for teacher in Profiles.TEACHERS:
		var character:=Characters.teacher(teacher)
		var distribution:={}
		var rng_state:={"_lecture_rng_seed":7891}
		for iteration in 500:
			var action:=Plan.next_action(board,rng_state,character,"neutral")
			var action_type:=str(action.get("type",""))
			distribution[action_type]=int(distribution.get(action_type,0))+1
		counts[teacher]=distribution
	var low_effort: Array=["read_notes","consult_notes","independent_reading","brief_explanation"]
	var bro_count:=0;var volts_count:=0
	for action_type in low_effort:
		bro_count+=int(counts.mr_bro.get(action_type,0));volts_count+=int(counts.dr_volts.get(action_type,0))
	check(bro_count>volts_count,"Mr Bro did not favor low-effort delivery over Dr Volts")

	var large:=Plan.prepare_curriculum(provider.lesson("ELM253",3,"lecture",420,2,147))
	var expanded:=JSON.stringify(Validator.local_recipe(large,17),"  ")
	check(Validator.validate(expanded,large).get("ok",false),"Large token-count sample is not a valid curriculum")
	var file:=FileAccess.open("user://curriculum_token_sample.json",FileAccess.WRITE)
	check(file!=null,"Could not save isolated native token-count sample")
	if file!=null:file.store_string(expanded);file.close()
	print("CURRICULUM_TEACHER_PROFILES ","PASS" if failures.is_empty() else "FAIL"," ",JSON.stringify({"checks":checks,"teachers":Profiles.TEACHERS.size(),"native_token_sample_chars":expanded.length(),"largest_prompt_chars":prompt.length(),"action_distributions":counts,"live_ai":false,"main_scene":false}))
	quit(0 if failures.is_empty() else 1)
