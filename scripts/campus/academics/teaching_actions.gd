extends RefCounted
## Trusted developer extension points. A model response cannot register code,
## executors, weights or prerequisites. Register once from a project module.
const EXECUTORS:=["explain","analogy","write_board","draw_board","erase_board","work_example","static_slide","comparison","misconception","personal_story","check","directed_question","prediction","teacher_example","physical_demo","procedural_animation","classroom_event"]
const RESOURCES:=["board","students","equipment","animation"]
const BUILTIN={
	"individual_practice":{"executor":"classroom_event","prompt":"Let students attempt the validated question independently, then review the result."},
	"group_practice":{"executor":"classroom_event","prompt":"Have students work together on the validated task and explain their reasoning."},
	"discussion":{"executor":"classroom_event","prompt":"Invite contributions on the specific supplied task; allow students to pass."},
	"classroom_quiz":{"executor":"classroom_event","prompt":"Run the validated classroom quiz; do not disclose its answer before students respond."},
	"detailed_explanation":{"executor":"explain","prompt":"Explain the selected fact carefully, using only supported reasoning and your actual knowledge."},
	"brief_explanation":{"executor":"explain","prompt":"Give a brief accurate statement, without extra explanation or artificial enthusiasm."},
	"read_notes":{"executor":"explain","prompt":"Use the course notes as reference. State the useful point naturally and briefly without narrating that you are reading notes."},
	"consult_notes":{"executor":"explain","prompt":"Consult the supplied notes and state the verified point. Only admit uncertainty when actually relevant, never as a catchphrase."},
	"independent_reading":{"executor":"static_slide","prompt":"Direct students to read the displayed trusted course material themselves; avoid a full lecture."},
	"independent_example":{"executor":"static_slide","prompt":"Ask students to work through the supplied example independently, using the displayed trusted material."},
	"write_definition":{"executor":"write_board","prompt":"Write the selected accurate definition and give only the explanation your character would provide."},
	"write_formula":{"executor":"write_board","prompt":"Write the verified formula. Do not invent a derivation."},
	"derive_formula":{"executor":"work_example","prompt":"Work through only the supported steps and assumptions; do not invent a mathematical derivation."}}
static var registered: Dictionary={}

static func register(id: String,definition: Dictionary) -> bool:
	if id in EXECUTORS or BUILTIN.has(id) or registered.has(id) or registered.size()>=32 or not RegEx.create_from_string("^[a-z][a-z0-9_]{2,47}$").search(id):return false
	if definition.get("executor","") not in EXECUTORS or not definition.get("prompt") is String or str(definition.prompt).length()<12 or str(definition.prompt).length()>900:return false
	var weight: Variant=definition.get("base_weight",.15)
	if not (weight is float or weight is int) or not is_finite(float(weight)) or float(weight)<=0. or float(weight)>10.:return false
	var requires: Variant=definition.get("requires",[])
	if not requires is Array or requires.any(func(value):return value not in RESOURCES):return false
	var copy:={"executor":str(definition.executor),"prompt":str(definition.prompt),"base_weight":float(weight),"requires":requires.duplicate()}
	if copy.executor=="procedural_animation":
		var callback: Variant=definition.get("play")
		if not callback is Callable or not callback.is_valid():return false
		copy.play=callback
		if "animation" not in copy.requires:copy.requires.append("animation")
	registered[id]=copy
	return true

static func unregister(id: String) -> void:registered.erase(id)

static func definition(id: String) -> Dictionary:return registered.get(id,BUILTIN.get(id,{}))

static func executor(id: String) -> String:return str(definition(id).get("executor",id))

static func capabilities(base: Array) -> Array:
	var result:=base.duplicate()
	for id in BUILTIN.keys()+registered.keys():
		if id not in result:result.append(id)
	return result

static func eligible(id: String,board: Dictionary) -> bool:
	if executor(id)=="procedural_animation":
		var callback: Variant=registered.get(id,{}).get("play")
		if not callback is Callable or not callback.is_valid():return false
	var requirements: Array=registered.get(id,{}).get("requires",[])
	for requirement in requirements:
		if requirement=="board" and not board.get("has_board",true):return false
		if requirement=="students" and int(board.get("participant_count",0))<=0:return false
		if requirement=="equipment" and not board.get("physical_demo_available",false):return false
		if requirement=="animation" and not board.get("procedural_animation_available",false):return false
	return true

## Only a trusted project module can register this callback. The host executor
## supplies its live context (board, teacher, room and a cancellation guard).
## A callback returns true only after successful presentation; cancellation or
## a failed resource check returns false so unfinished material is retried.
static func play(action: Dictionary,context: Dictionary) -> bool:
	var entry:=definition(str(action.get("type","")))
	if entry.get("executor","")!="procedural_animation":return false
	var callback: Variant=entry.get("play")
	if not callback is Callable or not callback.is_valid():return false
	var result: Variant=await callback.call(action,context)
	return result is bool and result
