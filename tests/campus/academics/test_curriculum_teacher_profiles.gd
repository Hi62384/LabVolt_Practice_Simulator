extends SceneTree
## Production curriculum prompt/cache contracts using real course/teacher data.
## No Main scene, network provider or generated-model quality claim.
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Profiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
const Dialogue=preload("res://scripts/campus/academics/teacher_dialogue.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")
const Cache=preload("res://scripts/campus/academics/curriculum_cache.gd")
class Client extends Node:
	var captured:={}
	var response:=""
	func respond_lecture_content(prompt: String,seconds: float,tokens: int,purpose: String,guard: Callable) -> Dictionary:
		captured={"prompt":prompt,"timeout":seconds,"tokens":tokens,"purpose":purpose,"current":guard.call()}
		return {"ok":true,"text":response}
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

func supplied(prompt: String) -> Dictionary:
	const MARKER:="Trusted source: "
	var offset:=prompt.rfind(MARKER)
	if offset<0:return {}
	var parsed: Variant=JSON.parse_string(prompt.substr(offset+MARKER.length()))
	return parsed if parsed is Dictionary else {}

func normalized(value: Variant) -> Variant:return JSON.parse_string(JSON.stringify(value))

func curriculum_profile(profile: Dictionary) -> Dictionary:
	return {"version":profile.version,"lens":profile.lens,"custom_segment":profile.custom_segment}

func run() -> void:
	var provider:=Provider.new()
	var presentation: Dictionary=provider.lesson("ETY155",1,"lecture",420,2,147)
	var preferences:=Dialogue.personalities()
	var largest_prompt:=0
	for teacher: String in Profiles.TEACHERS:
		var person:=Characters.teacher(teacher)
		var profile:=Profiles.for_character(person)
		var activity:={"teacher":teacher,"course_id":"ETY155","week":1,"difficulty":2}
		# Existing three-argument callers still derive from the full current person.
		var prompt:=Plan.curriculum_prompt(activity,presentation,preferences.get(teacher,{}))
		largest_prompt=maxi(largest_prompt,prompt.length())
		var material:=supplied(prompt)
		check(not material.is_empty(),"The curriculum request lost its structured source: "+teacher)
		if material.is_empty():continue
		check(material.specialty==profile.custom_segment,"The permanent custom segment did not reach curriculum generation: "+teacher)
		check(material.teacher.profile==normalized(curriculum_profile(profile)),"The curriculum request omitted the permanent teaching specialty: "+teacher)
		check(material.teacher.traits==normalized(person.traits),"The curriculum request weakened current character traits: "+teacher)
		check(not material.teacher.profile.has("actions") and not material.teacher.profile.has("events"),"The curriculum request sent locally selected action/event weights: "+teacher)
		check(str(material.teacher.interest)==str(person.get("interest","")),"The curriculum request lost the teacher's interest: "+teacher)
		check(material.teacher.id==teacher,"The curriculum request lost teacher identity: "+teacher)
	var outside:="mr_allu"
	check(not Plan.TEACHER_ACTIVITIES.has(outside),"The representative must be outside the legacy seven-teacher specialty map")
	var initial:=supplied(Plan.curriculum_prompt({"teacher":outside},presentation,{}))
	check("radio-repair" in str(initial.get("specialty","")),"The outside-seven teacher did not receive the authored specialty")
	var source:=Plan.prepare_curriculum(presentation)
	var fingerprint: String=source.source_version
	var recipe:=JSON.stringify(Validator.local_recipe(source,17))
	check(Validator.validate(recipe,source).get("ok",false),"Cache fixture is not a complete grounded curriculum")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Cache.DIRECTORY))
	var legacy_key:=(str(Validator.VERSION)+":"+fingerprint+":"+outside).sha256_text()
	var file:=FileAccess.open(Cache.DIRECTORY+"/"+legacy_key+".json",FileAccess.WRITE)
	check(file!=null,"Could not write isolated legacy-cache fixture")
	if file!=null:
		file.store_string(JSON.stringify({"version":Validator.VERSION,"source_version":fingerprint,"variants":[recipe]}));file.close()
	check(not Plan.apply_cached_curriculum(presentation.duplicate(true),outside,17),"A legacy cache without teaching-profile identity bypassed the new request")
	check(Plan.cache_curriculum(presentation,outside,recipe)==OK,"The complete-profile cache could not persist")
	check(Plan.apply_cached_curriculum(presentation.duplicate(true),outside,17),"An unchanged teacher/profile could not reuse validated curriculum")
	var original_key:=Cache._key(source,outside,Plan.curriculum_teacher_context(outside))
	var custom:="Connect the supplied circuit ideas to a safe radio fault-tracing application."
	check(Profiles.register(outside,{"custom_segment":custom}),"Could not register the trusted custom segment preference")
	var changed:=supplied(Plan.curriculum_prompt({"teacher":outside},presentation,{}))
	check(changed.specialty==custom and changed.teacher.profile.custom_segment==custom,"A registered custom segment did not override the legacy/default lens")
	check(str(changed.teacher.profile.lens)!=custom,"The test did not distinguish custom_segment from the ordinary teaching lens")
	check(Cache._key(source,outside,Plan.curriculum_teacher_context(outside))!=original_key,"A custom segment change retained a stale curriculum cache key")
	check(not Plan.apply_cached_curriculum(presentation.duplicate(true),outside,17),"A changed specialty reused the previous teacher's curriculum semantics")
	check(Plan.cache_curriculum(presentation,outside,recipe)==OK and Plan.apply_cached_curriculum(presentation.duplicate(true),outside,17),"The updated specialty could not create/reuse its own validated cache")
	check(source.source_version==fingerprint and Validator.VERSION==3,"Teacher configuration changed trusted material or the curriculum response schema")
	Profiles.authored_profiles.erase(outside);Profiles.derived_profiles.erase(outside)
	var generated:={"id":"generated_curriculum_probe","name":"Generated Teacher","interest":"optical instruments","style":"Quiet and precise","worldview":"Check observations carefully.","traits":{"energy":.14,"patience":.92,"demonstrations":.88,"sociability":.17,"creativity":.81,"teaching_effort":.72}}
	var generated_material:=supplied(Plan.curriculum_prompt({"teacher":generated.id},presentation,{},generated))
	check(generated_material.teacher.traits==normalized(generated.traits),"Explicit generated-teacher traits were replaced with a roster fallback")
	check(generated_material.teacher.interest==generated.interest and generated_material.specialty==generated.interest,"Generated-teacher specialty was not derived from its persistent interest")
	check(generated_material.teacher.profile==normalized(curriculum_profile(Profiles.for_character(generated))),"Generated-teacher preferences did not use the full current character")
	check(Plan.cache_curriculum(presentation,generated.id,recipe,generated)==OK and Plan.apply_cached_curriculum(presentation.duplicate(true),generated.id,17,generated),"Explicit generated-teacher context was not used consistently for cache write/read")
	var changed_character:=generated.duplicate(true);changed_character.traits.energy=.86
	check(Cache._key(source,generated.id,Plan.curriculum_teacher_context(generated.id,generated))!=Cache._key(source,generated.id,Plan.curriculum_teacher_context(generated.id,changed_character)),"Changed persistent traits retained a stale curriculum cache identity")
	# Invoke the real Faculty request path; only provider transport/display are controlled.
	var game:=Game.new();game.add_child(game.school);game.add_child(game.host_openai)
	var faculty:=Faculty.new();game.add_child(faculty);faculty.game=game
	var state:={"id":"curriculum-profile-request","teacher":outside,"course_id":"ETY155","week":1,"kind":"lecture"}
	game.school.activity=state;game.host_openai.response=recipe
	faculty.curriculum_requests["probe"]={"sent":true,"attempts":1}
	await faculty._generate_curriculum("ety155_lecture",state,presentation,true,"probe")
	var request: Dictionary=game.host_openai.captured
	check(request.get("tokens",0)==10000 and request.tokens==Plan.CURRICULUM_OUTPUT_TOKENS,"The production curriculum request did not use its measured bounded output budget")
	check(request.get("purpose","")=="curriculum" and request.get("timeout",0.)==45. and request.get("current",false),"The production curriculum request changed its purpose, timeout or lifecycle guard")
	check("compact JSON" in str(request.get("prompt","")),"The production curriculum request did not request compact JSON")
	check(supplied(str(request.get("prompt",""))).get("teacher",{})==normalized(Plan.curriculum_teacher_context(outside)).merged(preferences.get(outside,{}),false),"The production faculty request lost the current character/specialty context")
	check(state.get("lecture_curriculum","")=="generated" and not faculty.curriculum_requests.has("probe"),"The actual faculty request did not accept/finish a complete grounded curriculum")
	game.free()
	# Save the exact native formatting fixture for offline output-token counting.
	var large:=Plan.prepare_curriculum(provider.lesson("ELM253",3,"lecture",420,2,147))
	var expanded:=JSON.stringify(Validator.local_recipe(large,17),"  ")
	check(Validator.validate(expanded,large).get("ok",false),"Large token-count sample is not a valid curriculum")
	file=FileAccess.open("user://curriculum_token_sample.json",FileAccess.WRITE)
	check(file!=null,"Could not save isolated native token-count sample")
	if file!=null:file.store_string(expanded);file.close()
	print("CURRICULUM_TEACHER_PROFILES ","PASS" if failures.is_empty() else "FAIL"," ",JSON.stringify({"checks":checks,"teachers":Profiles.TEACHERS.size(),"largest_prompt_chars":largest_prompt,"native_token_sample_chars":expanded.length(),"live_ai":false,"main_scene":false}))
	quit(0 if failures.is_empty() else 1)
