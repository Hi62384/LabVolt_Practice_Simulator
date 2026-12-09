extends SceneTree
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
var checks:=0
var failures: Array[String]=[]
class Fixture extends Node:
	var purposes: Array[String]=[]
	var prompts: Array[String]=[]
	var fail_primary:=false
	var targeted:=false
	var patched:=false
	var reviews:=0
	func ready_for_class() -> bool:return true
	func respond_lecture_content(prompt: String,_timeout: float,_output_limit: int,purpose: String,_guard: Callable) -> Dictionary:
		purposes.append(purpose);prompts.append(prompt)
		if fail_primary:return {"ok":false,"error":"Synthetic provider unavailable","retryable":false}
		if purpose=="teaching_content":
			if targeted and prompt.begins_with("Repair only"):
				patched=true
				return {"ok":true,"text":JSON.stringify({"semantic_patch":[{"section":"object","id":"nucleus","field":"relative_size","value":.4}]})}
			return {"ok":true,"text":JSON.stringify({"title":"A centered nucleus","objects":[{"id":"atom","shape":"sphere","size":[4,4],"material":"glass"},{"id":"nucleus","shape":"sphere","inside":"atom","relative_size":.3,"material":"metal"}],"beats":[{"say":"The nucleus is centered within the simplified atom model.","focus":["nucleus"],"intent":"inspect"}]})}
		if purpose=="segment_review":
			reviews+=1
			if targeted and not patched:
				return {"ok":true,"text":JSON.stringify({"decisions":[{"id":"semantic_scene","valid":false,"reason":"The fixture requests a precise nucleus dimension change.","problem_type":"visual","findings":[{"code":"incorrect_geometry","reason":"The nucleus relative size should be .4 for this authored fixture.","object_id":"visual.o2_b1","semantic_field":{"section":"object","id":"nucleus","field":"relative_size"}}]}]})}
			if targeted and patched:
				return {"ok":true,"text":JSON.stringify({"decisions":[{"id":"semantic_scene","valid":true,"reason":"Authored protocol fixture acceptance after the specific repair.","checks":[{"relationship":"Centered nucleus fixture","objects":["visual.o2_b1"],"evidence":"The authored nucleus remains centered within the simplified atom model.","source":"source_spec"}]}]})}
			# Exercise independent rejection and diagnostic preview; never forge
			# approval for source-only synthetic visuals.
			return {"ok":true,"text":JSON.stringify({"decisions":[{"id":"semantic_scene","valid":false,"reason":"Fixture deliberately declines scientific approval.","problem_type":"visual"}]})}
		return {"ok":false,"error":"Unexpected provider purpose","retryable":false}
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)
func run() -> void:
	create_timer(120.).timeout.connect(func():quit(1))
	var fixture:=Fixture.new();root.add_child(fixture)
	var prompt:=Generation.semantic_prompt("Explain an atom.","topic","brief",.9)
	check(prompt.length()<6500,"Compact semantic authoring prompt")
	var guard:=func():return true
	var result:=await Generation.generate(fixture,"Explain an atom.","topic",guard,Callable(),{"semantic_authoring":true})
	check(fixture.purposes.count("teaching_content")==1,"Single primary semantic provider request")
	check(not result.get("ok",false),"Independent rejection cannot be converted into approval")
	check(result.get("diagnostics",{}).get("pipeline")=="semantic_animation_v1","Production path records semantic pipeline identity")
	check(result.get("diagnostics",{}).has("semantic_compilation"),"Production diagnostics contain actual compiler receipt")
	check(fixture.purposes.count("segment_review")==1,"Exactly one independent review for the compiled draft")
	check(result.get("playable_preview",false),"A safe rejected draft is retained for preview")
	fixture.purposes.clear();fixture.targeted=true;fixture.reviews=0
	result=await Generation.generate(fixture,"Explain an atom.","topic",guard,Callable(),{"semantic_authoring":true})
	check(fixture.patched and fixture.reviews==2 and fixture.purposes.size()==4,"Concrete semantic correction uses one patch and fresh review, never a full replacement")
	check(result.get("ok",false),"Fresh independent fixture approval admits the corrected semantic source")
	fixture.purposes.clear();fixture.fail_primary=true
	result=await Generation.generate(fixture,"Explain an atom.","topic",guard,Callable(),{"semantic_authoring":true})
	check(not result.get("ok",false) and fixture.purposes.size()==1,"Provider unavailability is bounded without purchasing a legacy composition")
	fixture.queue_free()
	print("SEMANTIC_GENERATION "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
