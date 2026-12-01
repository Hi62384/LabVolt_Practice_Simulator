extends RefCounted
## Shared host curriculum and one-action-at-a-time teaching director.
const CurriculumSources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const CurriculumValidator=preload("res://scripts/campus/academics/curriculum_validator.gd")
const PredefinedCurriculum=preload("res://scripts/campus/academics/predefined_curriculum.gd")
const SegmentPlan=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const TeachingProfiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
const BoardPrimitives=preload("res://scripts/campus/academics/board_primitives.gd")
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const TeachingActions=preload("res://scripts/campus/academics/teaching_actions.gd")
const MIN_SEGMENT:=22.0
const MAX_SEGMENT:=90.0
const TEACHER_ACTIVITIES:={
	"mr_bro":{"lens":"fitness equipment and training","mode":"laps","chance":.35},
	"chad":{"lens":"commercial uses and product decisions","mode":"group","chance":.43},
	"dr_volts":{"lens":"an observable scientific prediction","mode":"demonstration","chance":.55},
	"stanley":{"lens":"the history of equipment and methods","mode":"break","chance":.26},
	"brian":{"lens":"common calculation mistakes and how to catch them","mode":"quiz","chance":.49},
	"mr_stone":{"lens":"professional verification and engineering practice","mode":"quiz","chance":.48},
	"ms_bird_heart":{"lens":"collaborative reasoning and peer explanation","mode":"group","chance":.52}
}
const CORE_PROMPTS:={
	"introduction":"Start from an everyday example. Explain the terms and state the objective.",
	"concept":"Build from material already introduced. Explain the current concept and its units.",
	"example":"Read the given quantities and work through the example in order. Explain the reason for each step.",
	"practice":"Give students time to attempt the supplied practice. Offer a hint without disclosing official answers.",
	"check":"Ask one concrete understanding question about the current objective. Allow time to answer.",
	"review":"Tie the results to the lesson objectives. Summarize without previewing assessment answers."
}
const ACTION_PROMPTS:={
	"explain":"State the idea in plain language, then define the technical terms.",
	"analogy":"Use a short everyday analogy and explain where the analogy stops matching the concept.",
	"work_example":"Walk through an example from the board. If the board supplies no numbers, explain the method symbolically.",
	"write_board":"Speak through the notation or statement as it is written and explain what each part means.",
	"draw_board":"Explain what the traced part represents and how it relates to the current fact.",
	"comparison":"Compare this fact with a related concept already present in the course material. Explain what they share and give one concrete way to tell them apart.",
	"misconception":"State one plausible misconception about this fact, correct it explicitly, and give students a quick way to catch the error.",
	"personal_story":"Connect this fact to a brief experience supported by your character dossier or supplied memories. If neither contains a relevant experience, explain the fact using a clearly hypothetical situation instead.",
	"static_slide":"Refer to the focused slide. Explain how its equation or illustration supports the highlighted fact.",
	"check":"Ask one short understanding question and explain the reasoning without answering it for the class.",
	"prediction":"Explain the relevant principle using the supplied material, then ask students to predict the effect of one concrete change. Leave the outcome open for their response. Use a hypothetical change if the material has no measured example.",
	"teacher_example":"Use an example from your teaching specialty and state how it applies to this fact.",
	"directed_question":"Ask the locally selected student one clear question about the current fact. Leave room for their answer; do not answer it for them.",
	"erase_board":"Briefly explain which completed board material you are clearing to make space. Do not introduce or claim to teach a new fact.",
	"physical_demo":"Describe the supported demonstration, invite a prediction, and relate its actual observed result to the supplied fact. Do not invent equipment actions or measurements."
}

static func build(presentation: Dictionary, personality: Dictionary, variation: int, dynamic := false) -> Dictionary:
	var original: Array=presentation.get("stages",[])
	var result:=presentation.duplicate(true)
	if original.is_empty():return result
	if dynamic:
		prepare_curriculum(result)
		apply_local_curriculum(result,variation)
		return result
	var seed_value:=posmod(variation,1619)
	var talk:=clampf(float(personality.get("talkativeness",.5)),0.,1.)
	var teaching:=clampf(float(personality.get("teaching",.5)),0.,1.)
	var stages: Array[Dictionary]=[]
	var cursor:=0.
	for index in original.size():
		var stage: Dictionary=original[index].duplicate(true)
		var key:=_objective(stage,index,original.size())
		if key in ["concept","example","practice"] and stage.get("steps",[]).is_empty():
			var paragraphs: Array[String]=[]
			for paragraph in str(stage.get("text",stage.get("caption",""))).split("\n",false):
				var line:=paragraph.strip_edges()
				if not line.is_empty() and line not in paragraphs:paragraphs.append(line)
			if paragraphs.size()>1:stage.steps=paragraphs
		var diagram: Variant=presentation.get("diagram",{})
		if key=="example" and not stage.has("diagram") and diagram is Dictionary and diagram.get("kind","")=="netlist":
			stage.diagram=diagram.duplicate(true)
		var words:=str(stage.get("text",stage.get("caption",""))).split(" ",false).size()
		var pace:=clampf(24.+words*.28+stage.get("steps",[]).size()*3.+talk*12.+posmod(seed_value+index*19,15),MIN_SEGMENT,MAX_SEGMENT)
		if key=="practice":pace+=12.
		cursor=_append(stages,stage,key,cursor,pace)
		if not dynamic and index+1<original.size() and key in ["concept","example"] and posmod(seed_value+index*37,7)<int(2+teaching*2.):
			var check:=stage.duplicate(true)
			check.title="Understanding check"
			check.text="Explain the main idea in your own words. What would change if one of the quantities changed?"
			check.review_material=stage.get("text",stage.get("caption",""))
			check.erase("steps")
			cursor=_append(stages,check,"check",cursor,24.+talk*6.)
	if not dynamic and not stages.any(func(step: Dictionary):return step.get("class_objective")=="check"):
		var check: Dictionary=original[-1].duplicate(true)
		check.title="Before you finish"
		check.text="Name one idea from this lesson and explain where you would use it."
		check.review_material=original[-1].get("text",original[-1].get("caption",""))
		check.erase("steps")
		cursor=_append(stages,check,"check",cursor,24.+talk*6.)
	result.stages=stages
	result.duration_seconds=cursor
	return result

static func _objective(stage: Dictionary,index: int,count: int) -> String:
	if index==0:return "introduction"
	if index==count-1:return "review"
	var title:=str(stage.get("title","")).to_lower()
	if "practice" in title or "exercise" in title:return "practice"
	if "example" in title or "worked" in title or "demonstration" in title:return "example"
	return "concept"

static func _append(stages: Array[Dictionary],stage: Dictionary,key: String,cursor: float,duration: float) -> float:
	stage.class_objective=key
	stage.start_seconds=cursor
	stage.duration_seconds=duration
	stages.append(stage)
	return cursor+duration

## Ordinary instructional labs use coverage-driven delivery but keep their native practical assessments.
static func ordinary_lab(project: Dictionary) -> bool:
	if project.get("kind","")!="lab" or project.get("is_exam",false) or project.get("assessment_type","assignment")=="exam":return false
	var standard:="lab:"+str(int(project.get("week",0)))
	for field in ["official_curriculum_id","gradebook_assessment_id"]:
		var selected:=str(project.get(field,""))
		if not selected.is_empty() and selected!=standard:return false
	return true

static func coverage_driven(activity: Dictionary, presentation: Dictionary) -> bool:
	var kind:=str(activity.get("kind",""))
	var eligible: bool=(kind=="lecture" and activity.get("ordinary_lecture",true)) or (kind=="lab" and activity.get("ordinary_lab",false))
	return eligible and not presentation.get("stages",[]).is_empty() and (presentation.get("dynamic_curriculum",false) or activity.get("ai_teaching",false))

static func prepare_curriculum(presentation: Dictionary, activity: Dictionary={}) -> Dictionary:
	var source: Dictionary=presentation.get("curriculum_source",{})
	var course:=str(activity.get("course_id",activity.get("course",presentation.get("course_id",presentation.get("course","")))))
	var week:=int(activity.get("week",source.get("week",presentation.get("week",0))))
	var difficulty:=int(activity.get("difficulty",source.get("difficulty",presentation.get("difficulty",0))))
	var kind:=str(activity.get("kind",presentation.get("kind",source.get("kind","lecture"))))
	if source.get("kind","")!=kind or source.is_empty() or int(source.get("version",-1))!=CurriculumSources.VERSION or (not course.is_empty() and source.get("course","")!=course) or week!=int(source.get("week",0)) or difficulty!=int(source.get("difficulty",0)):
		# Keep the original trusted source available when the activity supplies
		# missing course metadata after an initial UI preview was built.
		var trusted: Dictionary=presentation.get("_trusted_presentation",presentation).duplicate(true)
		trusted.erase("_trusted_presentation");trusted.erase("curriculum_source")
		presentation._trusted_presentation=trusted
		source=CurriculumSources.build(trusted,activity)
		presentation.curriculum_source=source
	presentation.dynamic_curriculum=true
	return source

static func apply_local_curriculum(presentation: Dictionary, _variation: int=0) -> bool:
	var source:=prepare_curriculum(presentation)
	if source.get("predefined_curriculum",false):return apply_predefined_curriculum(presentation)
	var recipe:=CurriculumValidator.local_recipe(source,0)
	var accepted:=CurriculumValidator.normalize(JSON.stringify(recipe),source)
	if not accepted.get("ok",false):
		presentation.curriculum_error=accepted.get("reason","Trusted lesson could not be ordered")
		return false
	_apply_accepted(presentation,accepted,"trusted_local")
	return true

static func apply_predefined_curriculum(presentation: Dictionary,activity: Dictionary={}) -> bool:
	var source:=prepare_curriculum(presentation,activity)
	var accepted:=PredefinedCurriculum.from_source(source)
	if not accepted.get("ok",false):
		presentation.curriculum_error=accepted.get("reason",accepted.get("error","Invalid permanent curriculum"))
		return false
	_apply_accepted(presentation,accepted,"predefined")
	presentation.predefined_curriculum=true
	return true

static func _apply_accepted(presentation: Dictionary, accepted: Dictionary, provenance: String) -> void:
	presentation.stages=accepted.stages
	presentation.curriculum_recipe=accepted.recipe
	presentation.curriculum_provenance=provenance
	presentation.curriculum_version=CurriculumValidator.VERSION
	presentation.duration_seconds=0.0
	presentation.duration=0.0
	presentation.erase("curriculum_error")
	presentation.erase("timeline")
	presentation.erase("private_classroom_quiz")
	presentation.erase("private_classroom_quizzes")

static func completed_presentation(presentation: Dictionary, state: Dictionary) -> Dictionary:
	var result:=presentation.duplicate(true)
	var recorded: Dictionary=state.get("lecture_taught_facts",{})
	var taught: Dictionary={}
	for id in recorded:
		var receipt: Variant=recorded[id]
		# Earlier checkpoints stored a true completion flag without a delivery
		# mode. Preserve that coverage without inventing how it was presented.
		if receipt is Dictionary or (receipt is bool and receipt):
			if presentation.get("curriculum_source",{}).get("objective_model",false) and receipt is Dictionary and receipt.get("delivery_mode","")=="independent_material":continue
			taught[id]=receipt
	var stages: Array=[]
	for stage: Dictionary in presentation.get("stages",[]):
		if stage.get("supplementary",false):continue
		var copy:=stage.duplicate(true)
		var ids: Array=[];var steps: Array=[];var facts: Array=[]
		for index in stage.get("required_fact_ids",[]).size():
			var id: String=stage.required_fact_ids[index]
			if not taught.has(id):continue
			ids.append(id);steps.append(stage.steps[index]);facts.append(stage.trusted_facts[index])
		if ids.is_empty():continue
		copy.required_fact_ids=ids;copy.steps=steps;copy.trusted_facts=facts;copy.text="\n".join(steps)
		var formulas: Array[String]=[]
		for fact: Dictionary in facts:
			if fact.kind=="formula":formulas.append(str(fact.text))
		copy.formulas="; ".join(formulas)
		copy.completion_requirements=ids.duplicate()
		copy.taught=true
		stages.append(copy)
	result.stages=stages
	result.taught_fact_ids=taught.keys()
	result.explained_fact_ids=taught.keys().filter(func(id):return taught[id] is Dictionary and taught[id].get("delivery_mode","explained")=="explained")
	result.independent_fact_ids=taught.keys().filter(func(id):return taught[id] is Dictionary and taught[id].get("delivery_mode","")=="independent_material")
	result.read_aloud_fact_ids=taught.keys().filter(func(id):return taught[id] is Dictionary and taught[id].get("delivery_mode","")=="read_aloud")
	result.delivery_unspecified_fact_ids=taught.keys().filter(func(id):return not taught[id] is Dictionary)
	result.objective_progress=objective_progress(presentation,state)
	result.coverage_complete=not presentation.get("curriculum_source",{}).get("facts",[]).is_empty() and presentation.curriculum_source.facts.all(func(fact):return taught.has(str(fact.id)))
	result.erase("_trusted_presentation")
	result.erase("practice");result.erase("worked_examples")
	return result

## Objective state is derived from actual completed narration receipts, never from a planned activity.
static func objective_progress(presentation: Dictionary,state: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var taught: Dictionary=state.get("lecture_taught_facts",{})
	var supported: Dictionary=state.get("lecture_support_material",{})
	for objective: Dictionary in presentation.get("curriculum_source",{}).get("objectives",[]):
		var ids: Array=objective.get("fact_ids",[])
		var done: Array=ids.filter(func(id):return taught.has(id) and (taught[id] is Dictionary or taught[id]==true) and not (taught[id] is Dictionary and taught[id].get("delivery_mode","")=="independent_material"))
		var reading: Array=ids.filter(func(id):return supported.has(id))
		var understanding: Dictionary=state.get("lecture_objective_understanding",{}).get(str(objective.id),{})
		result.append({"id":objective.id,"title":objective.get("title",objective.get("text","")),"covered":done.size(),"required":ids.size(),"complete":not ids.is_empty() and done.size()==ids.size(),"support_material":reading.size(),"understanding":understanding.duplicate(true)})
	return result

static func current_stage(activity: Dictionary, presentation: Dictionary) -> Dictionary:
	if presentation.get("dynamic_curriculum",false) and not presentation.has("curriculum_provenance"):return {}
	var board:=preload("res://scripts/campus/academics/lesson_board_state.gd").at_index(presentation,int(activity.get("lecture_segment",0)))
	board.source_fingerprint=str(presentation.get("curriculum_source",{}).get("source_version",""))
	board["teaching_step"]=step(board,0.,0.)
	var note: Dictionary=activity.get("lecture_board_note",{})
	if not note.is_empty():board["board_note"]=note
	var slide: Dictionary=activity.get("lecture_focus_slide",{})
	if int(slide.get("segment",-1))==int(board.get("index",0)):board["focus_slide"]=slide.text
	var presentation_slide: Dictionary=activity.get("lecture_presentation_slide",{})
	if int(presentation_slide.get("segment",-1))==int(board.get("index",0)):board["presentation_slide"]=presentation_slide.duplicate(true)
	if int(activity.get("lecture_answer_until",0))>0:board["awaiting_answer"]=true
	var pending: Dictionary=activity.get("lecture_delivery_pending",{})
	if int(pending.get("segment",-1))==int(board.get("index",0)):
		board.activity_label=str(pending.get("action",{}).get("delivery_method",pending.get("action",{}).get("type",""))).replace("_"," ").capitalize()
	return board

## Explicit learner feedback records readiness/confusion, not mastery or a grade.
## At most one review of an already-delivered objective is scheduled per check.
static func record_understanding(state: Dictionary,prompt: Dictionary,signals: Array) -> void:
	if int(prompt.get("segment",-1))!=int(state.get("lecture_segment",0)):return
	if prompt.get("segment_plan",false):
		var plan: Dictionary=state.get("lecture_segment_plans",{}).get(str(prompt.segment),{})
		if plan.is_empty():return
		var concepts: Array=prompt.get("concept_ids",[])
		for id in concepts:
			var progress: Dictionary=state.get_or_add("lecture_concept_progress",{}).get_or_add(str(id),{})
			progress.understanding="clarification_requested" if signals.has("clarify") else "self_reported_ready"
		# The live host owns the stage and inserts the bounded review there.
		if signals.has("clarify"):
			state.lecture_requested_clarification=concepts.duplicate()
			state.erase("lecture_completed_segment");plan.completed=false
		return
	var objective_ids: Array=prompt.get("objective_ids",[])
	if objective_ids.is_empty():return
	var ledger: Dictionary=state.get_or_add("lecture_objective_understanding",{})
	var ready:=signals.count("ready")
	var clarify:=signals.count("clarify")
	for id in objective_ids:
		var item: Dictionary=ledger.get_or_add(str(id),{})
		item.merge({"ready":ready,"clarify":clarify,"status":"clarification_requested" if clarify>0 else "self_reported_ready","serial":state.get("lecture_action_serial",0)},true)
	if clarify<=0 or not prompt.get("objective_check",false):return
	var reviewed: Dictionary=state.get_or_add("lecture_objective_reviewed",{})
	if objective_ids.any(func(id):return reviewed.has(str(id))):return
	for id in objective_ids:reviewed[str(id)]=true
	state.lecture_objective_followup={"segment":int(prompt.segment),"mode":"review","objective_ids":objective_ids.duplicate(),"material":str(prompt.get("material",""))}
	state.erase("lecture_completed_segment")

# Called by the host after the segment's narration and interruptions have finished.
static func advance_coverage(activity: Dictionary, presentation: Dictionary) -> bool:
	var index:=int(activity.get("lecture_segment",0))
	if int(activity.get("lecture_completed_segment",-1))!=index or int(activity.get("lecture_objective_followup",{}).get("segment",-1))==index:return false
	if presentation.get("dynamic_curriculum",false):
		var stages: Array=presentation.get("stages",[])
		if index<0 or index>=stages.size():return false
		var stage: Dictionary=stages[index]
		if SegmentPlan.enabled(stage):
			var plan: Dictionary=activity.get("lecture_segment_plans",{}).get(str(index),{})
			if not plan.get("completed",false) or int(plan.get("cursor",0))!=plan.get("minisegments",[]).size():
				activity.erase("lecture_completed_segment")
				return false
		var taught: Dictionary=activity.get("lecture_taught_facts",{})
		if not stage.get("supplementary",false) and not stage.get("required_fact_ids",[]).all(func(id):return taught.has(str(id)) and (taught[str(id)] is Dictionary or taught[str(id)]==true) and (not stage.get("objective_curriculum",false) or not (taught[str(id)] is Dictionary and taught[str(id)].get("delivery_mode","")=="independent_material"))):
			activity.erase("lecture_completed_segment")
			return false
	if index+1>=presentation.get("stages",[]).size():return true
	activity.lecture_segment=index+1
	return false

static func next_action(board: Dictionary, state: Dictionary, character: Dictionary, mood: String) -> Dictionary:
	if SegmentPlan.enabled(board):
		# Runtime enters through the asynchronous segment readiness gate. Direct
		# offline callers receive a complete validated local plan before step one.
		if SegmentPlan.current(state,board).is_empty():
			var local:=SegmentPlan.fallback(board,character,state)
			if not local.get("ok",false):return {}
			SegmentPlan.install(state,board,local.plan)
		return SegmentPlan.next_action(board,state,character)
	var segment:=int(board.get("index",0))
	var covered:=int(state.get("lecture_covered_facts",0)) if int(state.get("lecture_action_segment",-1))==segment else 0
	var facts: Array=board.get("steps",[])
	var ids: Array=board.get("required_fact_ids",[])
	var followup: Dictionary=state.get("lecture_objective_followup",{})
	if board.get("objective_curriculum",false) and int(followup.get("segment",-1))==segment:
		var reviewing: bool=followup.mode=="review"
		var kind:="explain" if reviewing else "check"
		var material:=str(followup.get("material",board.get("text","")))
		state.lecture_debug_selection={"segment":segment,"selected":kind,"reason":"learner clarification" if reviewing else "objective understanding check","objective_ids":followup.objective_ids}
		return {"type":kind,"executor":kind,"fact":material,"offset":ids.size(),"count":ids.size(),"fact_span":0,"objective_curriculum":true,"objective_followup":followup.mode,"objective_ids":followup.objective_ids.duplicate(),"teacher_id":str(character.get("id","")),"learning_objective":board.get("learning_objective",""),"educational_depth":board.get("educational_depth",[]),"delivery_mode":"explained","teaching_effort":float(character.get("traits",{}).get("teaching_effort",.5)),"teaching_competence":float(character.get("traits",{}).get("teaching_competence",.5)),"subject_knowledge":float(character.get("knowledge_domains",{}).get("math" if str(board.get("course_id","")).begins_with("MTH") else "electronics",.5))}
	if not ids.is_empty():
		covered=0
		while covered<ids.size() and state.get("lecture_taught_facts",{}).has(str(ids[covered])) and not board.get("supplementary",false):covered+=1
		if board.get("supplementary",false):covered=int(state.get("lecture_covered_facts",0)) if int(state.get("lecture_action_segment",-1))==segment else 0
	covered=mini(covered,maxi(0,facts.size()-1))
	var profile:=TeachingProfiles.for_character(character)
	var actions: Dictionary=profile.actions.duplicate()
	var note: Dictionary=state.get("lecture_board_note",{})
	if note.is_empty():note={"objects":board.get("board_objects",[])}
	var objects:=BoardState.settled_objects(note)
	var protected:=_protected_board_objects(board,objects)
	var removable: Array[Dictionary]=objects.filter(func(item):return str(item.id) not in protected)
	for id in TeachingActions.registered:
		if TeachingActions.eligible(id,board):actions[id]=float(profile.actions.get(id,TeachingActions.registered[id].base_weight))
	var traits: Dictionary=character.get("traits",{})
	var preferences: Dictionary=character.get("activities",{})
	if preferences.has("board") and actions.has("write_board"):actions.write_board*=lerpf(.35,2.15,clampf(float(preferences.board),0.,1.))
	var fact: Variant=facts[covered] if covered<facts.size() else board.get("text",board.get("caption",""))
	var fact_text:=str(fact.get("text","") if fact is Dictionary else fact)
	var domains: Dictionary=character.get("knowledge_domains",{})
	var course:=str(board.get("course",board.get("course_id",state.get("course",""))))
	var domain:="math" if course.begins_with("MTH") else "electronics"
	var knowledge:=clampf(float(domains.get(domain,.5)),0.,1.)
	var effort:=clampf(float(traits.get("teaching_effort",.5)),0.,1.)
	var competence:=clampf(float(traits.get("teaching_competence",.5)),0.,1.)
	for key in ["detailed_explanation","derive_formula","work_example","physical_demo","procedural_animation","comparison","misconception"]:
		if actions.has(key):actions[key]*=.1+knowledge*1.5
	for key in ["read_notes","consult_notes","independent_reading"]:
		if actions.has(key):actions[key]*=.5+(1.-knowledge)*2.
	if "=" not in fact_text and str(board.get("formulas","")).is_empty():
		actions.erase("write_formula");actions.erase("derive_formula")
	if str(board.get("class_objective",""))!="example":actions.erase("independent_example")
	var trace:=diagram_trace(board)
	var extra_traces:=additional_graph_traces(board)
	var diagram: Variant=board.get("diagram",board.get("problem",{}).get("diagram",{}))
	if diagram is Dictionary:
		var paths:=BoardPrimitives.diagram_paths(diagram)
		if not paths.is_empty():
			trace=paths[0]
			extra_traces.clear()
			for path_index in range(1,paths.size()):extra_traces.append(paths[path_index])
	var symbol:=""
	for item in ["capacitor","inductor","resistor","diode","switch","ground"]:
		if item in fact_text.to_lower():symbol=item;break
	if trace.is_empty() and symbol.is_empty() and not board.get("procedural_animation_available",false):actions.erase("draw_board")
	if board.has("capabilities"):
		for key in actions.keys():
			if key not in board.capabilities and TeachingActions.executor(key) not in board.capabilities and key!="erase_board":actions.erase(key)
	for key in actions.keys():
		var executor:=TeachingActions.executor(str(key))
		if executor in ["write_board","draw_board","erase_board"] and not board.get("has_board",true):actions.erase(key)
		elif executor=="draw_board" and trace.is_empty() and symbol.is_empty() and not board.get("procedural_animation_available",false):actions.erase(key)
		elif executor=="erase_board" and removable.is_empty():actions.erase(key)
		elif executor in ["directed_question","check","prediction"] and int(board.get("participant_count",1))<=0:actions.erase(key)
		elif executor=="physical_demo" and not board.get("physical_demo_available",false):actions.erase(key)
		elif executor=="procedural_animation" and not board.get("procedural_animation_available",false):actions.erase(key)
	if not board.get("has_board",true):
		for key in ["write_board","draw_board","erase_board"]:actions.erase(key)
	if removable.is_empty():actions.erase("erase_board")
	if int(board.get("participant_count",1))<=0:
		actions.erase("directed_question");actions.erase("check");actions.erase("prediction")
	if not board.get("physical_demo_available",false):actions.erase("physical_demo")
	# A worked-example label requires an actual example in the source, not a
	# random definition passed through the worked-example executor.
	var technical: Array=board.get("trusted_facts",[])
	var is_example: bool=board.get("class_objective","")=="example" or (covered<technical.size() and technical[covered].get("kind","")=="example")
	var practical_instruction: bool=covered<technical.size() and technical[covered].get("kind","")=="procedure"
	if practical_instruction:
		# Equipment instructions belong together as a visible procedural guide,
		# not a series of context-free lecture topics or conversational analogies.
		actions={"independent_reading":1.}
	if not is_example:actions.erase("work_example")
	if not is_example and (covered>=technical.size() or technical[covered].get("kind","")!="formula"):actions.erase("derive_formula")
	if board.get("class_objective","")=="check" and ids.is_empty():
		return {"type":"check","fact":fact,"offset":0,"count":1,"trace":PackedVector2Array(),"teaching_lens":"","question_stage":true}
	# Context modifiers affect probabilities, never impose an action sequence.
	if int(board.get("clarification_requests",0))>0:
		for key in ["explain","analogy","work_example","misconception"]:
			if actions.has(key):actions[key]*=1.8
	if mood in ["frustrated","irritated","angry"]:
		if actions.has("directed_question"):actions.directed_question*=1.3
		if actions.has("personal_story"):actions.personal_story*=.5
	if mood in ["tired","bored","uninterested"]:
		if actions.has("explain"):actions.explain*=1.35
		if actions.has("physical_demo"):actions.physical_demo*=.4
	var no_progress:=int(state.get("lecture_nonprogress_actions",0))
	# Reading and practice can support the current objective, but cannot
	# replace teaching it. After a support turn, choose a teaching method.
	if board.get("objective_curriculum",false) and (no_progress>=1 or (covered<ids.size() and state.get("lecture_support_material",{}).has(str(ids[covered])))):
		actions.erase("independent_reading");actions.erase("independent_example")
	for key in actions.keys():
		if TeachingActions.executor(str(key)) in ["check","prediction","directed_question","erase_board"]:
			if no_progress>=2:actions.erase(key)
		else:actions[key]*=1.+float(no_progress)*.8+float(traits.get("teaching_effort",.5))*.2
	var recent: Array=state.get("lecture_recent_actions",[])
	for key in actions:
		var repetitions:=recent.count(key)
		if key==str(state.get("lecture_previous_action","")):repetitions=maxi(1,repetitions)
		if repetitions>0:actions[key]*=pow(float(profile.get("repetition_penalty",.25)),repetitions)
	if actions.is_empty() or actions.values().all(func(weight):return float(weight)<=0.):actions={"brief_explanation":1.}
	var rng:=RandomNumberGenerator.new()
	if state.has("_lecture_rng_state"):rng.state=int(state._lecture_rng_state)
	elif state.has("_lecture_rng_seed"):rng.seed=int(state._lecture_rng_seed)
	else:rng.randomize()
	var total:=0.
	for weight in actions.values():total+=maxf(0.,float(weight))
	var draw:=rng.randf()*total
	state._lecture_rng_state=rng.state
	var selected:="explain"
	for option in actions:
		draw-=maxf(0.,float(actions[option]))
		if draw<=0.:selected=option;break
	state.lecture_debug_selection={"segment":segment,"fact":fact_text,"selected":selected,"candidates":actions.duplicate(true),"profile":profile.duplicate(true),"mood":mood}
	var executor:=TeachingActions.executor(selected)
	var span:=1
	if selected in ["independent_reading","independent_example"] or (executor=="work_example" and is_example):
		# Each activity can deliver a complete sequence from the same objective.
		# Keep different educational roles separate even inside a mixed topic.
		var kind:=str(technical[covered].get("kind","")) if covered<technical.size() else ""
		while covered+span<facts.size() and span<8:
			if covered+span>=technical.size() or str(technical[covered+span].get("kind",""))!=kind:break
			span+=1
	elif executor in ["explain","analogy","comparison"] and selected not in ["brief_explanation","read_notes","consult_notes"] and effort>=.4 and competence>=.45 and not ids.is_empty() and covered<technical.size():
		# An instructional turn can deliver several connected, ordered facts
		# from the same topic; the existing receipt validates the whole span.
		var limit:=3 if effort>=.65 and competence>=.65 else 2
		var kinds: Array=["concept","formula","misconception","application"]
		if technical[covered].get("kind","") in kinds:
			while covered+span<mini(facts.size(),ids.size()) and span<limit:
				if covered+span>=technical.size() or technical[covered+span].get("kind","") not in kinds:break
				if board.get("objective_curriculum",false) and technical[covered+span].get("objective_ids",[])!=technical[covered].get("objective_ids",[]):break
				span+=1
	if span>1:
		var material: Array[String]=[]
		for offset in range(covered,covered+span):
			var piece: Variant=facts[offset]
			material.append(str(piece.get("text","") if piece is Dictionary else piece))
		fact="\n".join(material)
	var result:={"type":selected,"executor":executor,"fact":fact,"offset":covered,"count":maxi(1,facts.size()),
		"fact_span":span,"delivery_variant":int(state.get("lecture_action_serial",0)),"trace":trace if executor=="draw_board" else PackedVector2Array(),"extra_traces":extra_traces if executor=="draw_board" else [],
		"teaching_lens":str(board.get("teaching_lens","")) if board.get("supplementary",false) else (str(profile.lens) if executor=="teacher_example" else ""),
		"educational_depth":board.get("educational_depth",[]),"learning_objective":board.get("learning_objective",board.get("title","")),
		"supplementary":bool(board.get("supplementary",false)),"objective_curriculum":bool(board.get("objective_curriculum",false)),
		"teacher_id":str(character.get("id","")),"teaching_effort":effort,"teaching_competence":competence,"subject_knowledge":knowledge,
		"delivery_mode":"independent_material" if selected in ["independent_reading","independent_example"] else ("read_aloud" if selected in ["read_notes","consult_notes"] else "explained")}
	if executor=="draw_board" and trace.is_empty() and not symbol.is_empty():result.symbol=symbol
	if executor in ["write_board","draw_board","work_example"]:result.preserve_object_ids=protected
	# Supporting visuals are independent of the speaking method. Use an
	# actual source diagram/symbol, not invented geometry or arbitrary slides.
	# Do not force a teacher with low board preference to draw every concept.
	var board_preference:=float(preferences.get("board",.5))
	var already_illustrated: bool=objects.any(func(item):return int(item.get("segment",-1))==segment and item.get("kind","")!="text")
	if executor in ["explain","analogy","comparison"] and selected not in ["read_notes","consult_notes","brief_explanation"] and board.get("has_board",true) and effort>=.5 and competence>=.55 and board_preference>=.5 and not already_illustrated and (not trace.is_empty() or not symbol.is_empty()):
		result.supporting_visual={"trace":trace,"extra_traces":extra_traces,"symbol":symbol,"preserve_object_ids":protected}
	if executor=="erase_board":
		result.merge(_select_board_erase(objects,removable,rng))
		state._lecture_rng_state=rng.state
	if executor=="static_slide":
		var templates: Array[String]=["concept_intro","practical_application"]
		if not str(board.get("formulas","")).is_empty():templates.append("formula_definitions")
		if board.get("class_objective","")=="example":templates.append("worked_example")
		if diagram is Dictionary and not diagram.is_empty():templates.append("graph_interpretation" if diagram.get("kind","")=="graph" else "diagram_explanation")
		if "misconception" in str(board.get("educational_depth",[])):templates.append("misconception")
		result.slide_template=templates[rng.randi_range(0,templates.size()-1)]
		state._lecture_rng_state=rng.state
	if covered<ids.size():
		result.expected_fact_id=ids[covered]
		result.expected_fact_ids=ids.slice(covered,mini(ids.size(),covered+span))
		result.curriculum_fact=true
		result.objective_ids=technical[covered].get("objective_ids",board.get("objective_ids",[])) if covered<technical.size() else board.get("objective_ids",[])
		if board.get("objective_curriculum",false) and covered+span>=ids.size() and int(board.get("participant_count",1))>0 and executor not in ["check","prediction","directed_question","erase_board","static_slide"]:
			# This is a weighted end-of-objective activity, not a fixed slide
			# schedule. Low-effort teachers may omit optional understanding checks.
			result.schedule_objective_check=rng.randf()<clampf(.08+.55*effort+.15*float(traits.get("patience",.5)),.05,.8)
			result.check_material="\n".join(facts).left(3000)
			state._lecture_rng_state=rng.state
	return result

## Forecast a cacheable next turn on a detached copy. It does not reserve
## that choice, advance the authoritative RNG, or credit any actual facts.
static func preview_next_action(board: Dictionary,state: Dictionary,character: Dictionary,mood: String,delivered: Dictionary) -> Dictionary:
	if not delivered.get("curriculum_fact",false) or not delivered.get("delivery_validated",false) or delivered.get("delivery_mode","")=="independent_material":return {}
	if str(delivered.get("executor",TeachingActions.executor(str(delivered.get("type",""))))) in ["check","prediction","directed_question","erase_board"]:return {}
	var preview: Dictionary={}
	for key in ["lecture_segment","lecture_action_segment","lecture_covered_facts","lecture_taught_facts","lecture_previous_action","lecture_action_serial","lecture_recent_actions","lecture_nonprogress_actions","lecture_question_streak","lecture_delivery_methods","lecture_support_material","lecture_objective_followup","lecture_objective_understanding","lecture_objective_reviewed","lecture_board_note","_lecture_rng_seed","_lecture_rng_state"]:
		if not state.has(key):continue
		var value: Variant=state[key]
		preview[key]=value.duplicate(true) if value is Dictionary or value is Array else value
	var segment:=int(board.get("index",0))
	var before: int=preview.get("lecture_taught_facts",{}).size()
	complete_action(preview,segment,delivered)
	if int(preview.get("lecture_completed_segment",-1))==segment or preview.get("lecture_taught_facts",{}).size()<=before:return {}
	return next_action(board,preview,character,mood)

static func _protected_board_objects(board: Dictionary,objects: Array[Dictionary]) -> Array[String]:
	var protected: Array[String]=[]
	var needed: Array=board.get("required_fact_ids",[])+board.get("prerequisites",[])
	for item in objects:
		# Current-topic work and established equations needed by the new topic
		# remain available. Older unlabeled documents use their segment index.
		if int(item.get("segment",-1))>=int(board.get("index",0)) or str(item.get("fact_id","")) in needed:protected.append(str(item.id))
	return protected

static func _select_board_erase(objects: Array[Dictionary],removable: Array[Dictionary],rng: RandomNumberGenerator) -> Dictionary:
	if removable.is_empty():return {}
	# One local choice per selected erase action; never a fixed clearing cycle.
	if removable.size()==objects.size() and objects.size()>1 and rng.randf()<.2:return {"erase_all":true,"erase_mode":"all"}
	var target: Dictionary=removable[rng.randi_range(0,removable.size()-1)]
	if rng.randf()<.45:
		var region:=Rect2(target.position-target.size*.5,target.size).grow(4.)
		var protected_overlap:=objects.any(func(item):return item not in removable and region.intersects(Rect2(item.position-item.size*.5,item.size)))
		if not protected_overlap:return {"region":region,"erase_mode":"region"}
	return {"object_ids":[str(target.id)],"erase_mode":"object"}

static func local_delivery(action: Dictionary) -> String:
	var fact: Variant=action.get("fact","")
	var trusted:=str(fact.get("text","") if fact is Dictionary else fact).strip_edges()
	if trusted.is_empty():return ""
	var method:=str(action.get("type",""))
	var teacher:=str(action.get("teacher_id",""))
	# The complete source text is on the reading display. Avoid repeating a
	# canned introduction or reading the instructions aloud a second time.
	if method in ["independent_reading","independent_example"]:
		var options: Array[String]=[]
		if teacher=="mr_bro":
			options.assign(["Try this one.","You guys got this. Give it a shot.","Your turn. Work through that.","Okay, have a go."] if method=="independent_example" else ["Take a look at that.","Go through this part yourselves.","Give that a read.","Alright, check the material up there."])
		elif teacher=="stanley":
			options.assign(["Work at your own pace.","Take a moment with the material.","Read through the next part."])
		else:
			options.assign(["Try the example before we continue.","Work through the steps and check your result.","Take a moment to solve this."] if method=="independent_example" else ["Read the displayed material.","Take a moment to review the steps.","Check how each step follows from the previous one."])
		return options[posmod(int(action.get("delivery_variant",0)),options.size())]
	return trusted

static func grounded_delivery(board: Dictionary, action: Dictionary, line: String) -> Dictionary:
	var fact: Variant=action.get("fact","")
	var trusted:=str(fact.get("text","") if fact is Dictionary else fact).strip_edges()
	var result:={"text":line.strip_edges(),"fact_ids":[],"validated":false,"fallback":false}
	if action.get("segment_plan",false) and action.get("plan_validated",false) and not line.is_empty() and line==str(action.get("planned_narration","")):
		# The entire plan was checked before its first action; reuse that exact
		# narration rather than issuing another generation/review per concept.
		result.validated=true
		result.fact_ids=action.get("expected_fact_ids",[]).duplicate()
		return result
	var executor:=str(action.get("executor",TeachingActions.executor(str(action.get("type","")))))
	if executor in ["check","directed_question","prediction","erase_board"]:
		var related: bool=executor=="erase_board" or CurriculumSources.keywords(trusted).any(func(word):return word in result.text.to_lower())
		if result.text.is_empty() or result.text.length()>1800 or not related:
			var topic:=str(board.get("title","")).strip_edges().replace("\n"," ")
			if topic.is_empty() or topic.length()>100 or topic==trusted or "=" in topic:topic="the current topic"
			if executor=="erase_board":result.text="I will clear the completed material so we have space for the next idea."
			elif executor=="prediction":result.text="For %s, choose one quantity or condition to change. Before we check it, what do you predict will happen, and why?"%topic
			else:result.text="How would you explain %s in your own words, and what part needs clarification?"%topic
			result.fallback=true
		result.validated=true
		return result
	if trusted.is_empty():return result
	if action.get("type","") in ["independent_reading","independent_example"]:
		result.text=local_delivery(action)
		result.validated=true
		result.fallback=true
		result.fact_ids=action.get("expected_fact_ids",[str(action.get("expected_fact_id",""))]) if action.has("expected_fact_id") else []
		return result
	# New numerical examples cannot be trusted just because they sound plausible.
	# Reuse source numbers, or fall back to the verified fact without a second API
	# request. The trusted course engine owns worked examples and calculations.
	var source_text:=trusted+" "+str(board.get("text",""))+" "+str(board.get("formulas",""))+" "+str(board.get("worked",""))
	# Reusing known numbers does not prove a new equation. Only exact trusted
	# relationships (normalizing spacing/operator glyphs) pass here. A different
	# rearrangement or calculation needs an independently verified course source;
	# otherwise the bounded fallback speaks the authoritative fact instead.
	var trusted_equations:=equation_signatures(source_text)
	for equation in equation_signatures(result.text):
		if equation=="unsupported" or equation not in trusted_equations:
			result.text=trusted;result.fallback=true;break
	var numbers:=RegEx.create_from_string("(?<![A-Za-z0-9])[-+]?[0-9]+(?:\\.[0-9]+)?(?:[eE][-+]?[0-9]+)?")
	var trusted_numbers:={}
	for known in numbers.search_all(source_text):trusted_numbers[known.get_string().to_float()]=true
	for found in numbers.search_all(result.text):
		if not trusted_numbers.has(found.get_string().to_float()):
			result.text=trusted;result.fallback=true;break
	if result.text.is_empty():result.text=local_delivery(action);result.fallback=true
	# AI narration is separately reviewed by the host before playback. Do not
	# append the worksheet verbatim to an approved natural explanation.
	# Deterministic fallback still delivers the complete authoritative fact.
	if result.fallback:result.text=local_delivery(action)
	result.validated=true
	if action.has("expected_fact_id"):result.fact_ids=action.get("expected_fact_ids",[str(action.expected_fact_id)])
	return result

static func equation_signatures(text: String) -> Array[String]:
	var result: Array[String]=[]
	if "=" not in text:return result
	var tokens:=RegEx.create_from_string("[A-Za-z_][A-Za-z0-9_]*|[0-9]+(?:\\.[0-9]+)?(?:[eE][-+]?[0-9]+)?|\\S").search_all(text.left(16000))
	for index in tokens.size():
		if tokens[index].get_string()!="=":continue
		var left: Array[String]=[];var right: Array[String]=[]
		var cursor:=index-1
		while cursor>=0 and _math_token(tokens[cursor].get_string()) and left.size()<48:
			left.push_front(tokens[cursor].get_string());cursor-=1
		cursor=index+1
		while cursor<tokens.size() and _math_token(tokens[cursor].get_string()) and right.size()<48:
			right.append(tokens[cursor].get_string());cursor+=1
		while not left.is_empty() and left[0] in [",","+","−","-"]:left.pop_front()
		while not right.is_empty() and right[-1] in [",","+","−","-"]:right.pop_back()
		var signature:="unsupported" if left.is_empty() or right.is_empty() else "".join(left)+"="+"".join(right)
		signature=signature.replace("×","*").replace("·","*").replace("÷","/").replace("−","-").replace("²","^2").replace("³","^3")
		if signature not in result:result.append(signature)
	return result

static func _math_token(token: String) -> bool:
	if token.is_valid_float() or token in ["+","-","−","*","×","·","/","÷","^","(",")","[","]","|","√","π","θ","φ","ω","Ω","Φ","Σ","η","τ","Δ","±","²","³",",","%"]:return true
	if token.length()==1 and token.to_lower()!=token.to_upper():return true
	if token.length()<=6 and token.to_upper()==token and RegEx.create_from_string("^[A-Z][A-Z0-9_]*$").search(token):return true
	if RegEx.create_from_string("^[A-Z][a-z]?[0-9]+$").search(token):return true
	return token in ["sin","cos","tan","sec","csc","cot","asin","acos","atan","atan2","sqrt","exp","ln","log","log10","det","sum","min","max","abs","theta","phi","omega","tau","ns","nr","Vrms","Vpk","Vpeak","Vphase","Iphase","VL","IL","Rnom","Rmin","Rmax","Req","Rth","Vth","Iload","Vload","Rload","Vin","Vout","Pin","Pout","Pmax","Rtotal","Itotal","Vtotal","Ztotal","Ytotal","Zseries","Zparallel","I_total","Vab","Va","Vb","Rk","Vk","Ik","mA","kΩ","mW","mV","mF","mH"]

static func teacher_activity(teacher: String) -> Dictionary:
	return TEACHER_ACTIVITIES.get(teacher,{})

static func action_prompt(action: Dictionary) -> String:
	var definition:=TeachingActions.definition(str(action.get("type","")))
	return str(definition.get("prompt",ACTION_PROMPTS.get(str(action.get("executor",action.get("type",""))),ACTION_PROMPTS.explain)))

static func diagram_trace(board: Dictionary) -> PackedVector2Array:
	var problem: Dictionary=board.get("problem",{})
	var diagram: Variant=board.get("diagram",problem.get("diagram",{}))
	if not diagram is Dictionary:return PackedVector2Array()
	var kind:=str(diagram.get("kind",diagram.get("type","")))
	if kind=="netlist":
		var paths:=BoardPrimitives.diagram_paths(diagram)
		return paths[0] if not paths.is_empty() else PackedVector2Array()
	if kind=="graph":
		return graph_trace(diagram)
	if kind!="triangle":return PackedVector2Array()
	var vertices: Variant=diagram.get("vertices",[])
	if not vertices is Array or vertices.size()!=3:return PackedVector2Array()
	var points:=PackedVector2Array()
	var bounds:=Rect2()
	for vertex in vertices:
		if not vertex is Dictionary or not (vertex.get("x") is float or vertex.get("x") is int) or not (vertex.get("y") is float or vertex.get("y") is int):return PackedVector2Array()
		var p:=Vector2(float(vertex.x),-float(vertex.y))
		if not p.is_finite():return PackedVector2Array()
		bounds=Rect2(p,Vector2.ZERO) if points.is_empty() else bounds.expand(p)
		points.append(p)
	if bounds.size.x<=0. or bounds.size.y<=0.:return PackedVector2Array()
	var scale_value:=minf(300./bounds.size.x,132./bounds.size.y)
	for i in points.size():points[i]=(points[i]-bounds.get_center())*scale_value
	points.append(points[0])
	return points

static func graph_trace(diagram: Dictionary) -> PackedVector2Array:
	var points:=PackedVector2Array()
	var domain: Variant=diagram.get("domain",[-10.,10.])
	var bounds: Variant=diagram.get("range",[-5.,5.])
	if not domain is Array or domain.size()!=2 or not bounds is Array or bounds.size()!=2:return points
	for value in domain+bounds:
		if not (value is float or value is int) or not is_finite(float(value)):return points
	var low:=Vector2(float(domain[0]),float(bounds[0]))
	var span:=Vector2(float(domain[1]),float(bounds[1]))-low
	if not span.is_finite() or span.x<=0. or span.y<=0.:return points
	var curve: Variant=diagram.get("function",{})
	var curves: Variant=diagram.get("curves",[])
	if curve is Dictionary and curve.is_empty() and curves is Array and not curves.is_empty():curve=curves[0]
	if not curve is Dictionary or curve.is_empty():return points
	var model:=preload("res://scripts/math_ui/plot_model.gd")
	var samples: Variant=curve.get("points",[])
	var sampled: bool=curve.get("kind","")=="samples"
	if sampled and not samples is Array:return points
	if not sampled:
		for field in ["offset","amplitude","period","phase","base","rate","a","b","c","slope"]:
			var value: Variant=curve.get(field,0.)
			if not (value is float or value is int) or not is_finite(float(value)):return points
	var count:=mini(128,samples.size()) if sampled else 65
	for i in count:
		var position: Vector2
		if sampled:
			var sample: Variant=samples[i]
			if not sample is Dictionary or not (sample.get("x") is float or sample.get("x") is int) or not (sample.get("y") is float or sample.get("y") is int):break
			position=Vector2(float(sample.x),float(sample.y))
		else:
			var x:=low.x+span.x*float(i)/float(count-1)
			position=Vector2(x,model.evaluate(curve,x))
		var uv:=(position-low)/span
		if not uv.is_finite() or uv.x<0. or uv.x>1. or uv.y<0. or uv.y>1.:
			if points.size()>=2:break
			points.clear()
			continue
		points.append((uv-Vector2(.5,.5))*Vector2(300.,-132.))
	return points if points.size()>=2 else PackedVector2Array()

static func additional_graph_traces(board: Dictionary) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array]=[]
	var problem: Dictionary=board.get("problem",{})
	var diagram: Variant=board.get("diagram",problem.get("diagram",{}))
	if not diagram is Dictionary or diagram.get("kind",diagram.get("type",""))!="graph":return result
	var curves: Variant=diagram.get("curves",[])
	if not curves is Array:return result
	var first: Variant=diagram.get("function",{})
	var start:=0 if first is Dictionary and not first.is_empty() else 1
	for curve in curves.slice(start,start+3):
		if not curve is Dictionary:continue
		var descriptor: Dictionary=diagram.duplicate()
		descriptor.function=curve
		var trace:=graph_trace(descriptor)
		if not trace.is_empty():result.append(trace)
	return result

static func resistor_trace(diagram: Dictionary) -> PackedVector2Array:
	var parts: Variant=diagram.get("parts",[])
	if not parts is Array:return PackedVector2Array()
	for part in parts:
		if not part is Dictionary or part.get("kind","")!="R":continue
		var points:=PackedVector2Array([Vector2(-144,0),Vector2(-88,0)])
		for i in 8:points.append(Vector2(-77+22*i,22 if i%2==0 else -22))
		points.append(Vector2(88,0))
		points.append(Vector2(144,0))
		if parts.size()==2:
			var source: Variant=parts[0] if parts[1]==part else parts[1]
			var a:=str(part.get("a",""))
			var b:=str(part.get("b",""))
			if source is Dictionary and source.get("kind","")=="V" and not a.is_empty() and not b.is_empty() and a!=b:
				if [source.get("a"),source.get("b")] in [[a,b],[b,a]]:
					return source_resistor_loop(points)
		return points
	return PackedVector2Array()

static func source_resistor_loop(resistor: PackedVector2Array) -> PackedVector2Array:
	var trace:=PackedVector2Array()
	for point in resistor:trace.append(point+Vector2(0,-50))
	trace.append(Vector2(144,47))
	# Trace the source outline with the two wires meeting opposite terminals.
	for i in range(25):
		var angle:=TAU*float(i)/24.
		trace.append(Vector2(0,47)+Vector2.from_angle(angle)*19.)
	for i in range(1,13):
		trace.append(Vector2(0,47)+Vector2.from_angle(TAU*float(i)/24.)*19.)
	trace.append(Vector2(-144,47))
	trace.append(trace[0])
	return trace

static func complete_action(state: Dictionary, segment: int, action: Dictionary) -> void:
	if segment!=int(state.get("lecture_segment",segment)):return
	state.lecture_action_segment=segment
	state.lecture_previous_action=action.type
	state.lecture_action_serial=int(state.get("lecture_action_serial",0))+1
	var delivery_method:=str(action.get("delivery_method",action.get("executor",action.type)))
	state.lecture_last_delivery={"selected":str(action.type),"method":delivery_method,"fallback":str(action.get("delivery_fallback","")),"serial":state.lecture_action_serial}
	var delivered: Dictionary=state.get_or_add("lecture_delivery_methods",{})
	delivered[delivery_method]=int(delivered.get(delivery_method,0))+1
	var recent: Array=state.get_or_add("lecture_recent_actions",[])
	recent.append(action.type)
	while recent.size()>3:recent.pop_front()
	if action.get("segment_plan",false):
		SegmentPlan.finish(state,segment,action,true)
		return
	if action.has("objective_followup"):
		if not action.get("delivery_validated",false):return
		var ledger: Dictionary=state.get_or_add("lecture_objective_understanding",{})
		for id in action.get("objective_ids",[]):
			var item: Dictionary=ledger.get_or_add(str(id),{})
			if action.objective_followup=="review":item.status="review_delivered"
			else:item.merge({"status":"check_delivered_no_answer","ready":0,"clarify":0,"serial":state.lecture_action_serial},true)
		state.erase("lecture_objective_followup")
		state.lecture_completed_segment=segment
		state.lecture_nonprogress_actions=0
		return
	var educational: bool=str(action.get("executor",TeachingActions.executor(str(action.type)))) not in ["check","prediction","directed_question","erase_board"] or action.get("question_stage",false)
	if action.get("curriculum_fact",false):
		educational=educational and action.get("delivery_validated",false) and action.get("covered_fact_ids",[])==action.get("expected_fact_ids",[str(action.get("expected_fact_id",""))])
	if action.get("delivery_mode","")=="independent_material":
		educational=educational and action.get("delivery_method","")=="static_slide" and action.get("material_presented",false)
		if action.get("objective_curriculum",false):
			if educational:
				var supporting: Dictionary=state.get_or_add("lecture_support_material",{})
				for id in action.get("expected_fact_ids",[]):supporting[str(id)]=true
			educational=false
	if not educational:
		state.lecture_covered_facts=int(action.offset)
		state.lecture_question_streak=int(state.get("lecture_question_streak",0))+1
		state.lecture_nonprogress_actions=int(state.get("lecture_nonprogress_actions",0))+1
		return
	state.lecture_question_streak=0
	state.lecture_nonprogress_actions=0
	state.lecture_covered_facts=int(action.offset)+maxi(1,int(action.get("fact_span",1)))
	if action.get("curriculum_fact",false) and not action.get("supplementary",false):
		var taught: Dictionary=state.get_or_add("lecture_taught_facts",{})
		var mode:=str(action.get("delivery_mode","explained"))
		if mode=="independent_material" and str(action.get("delivery_method",""))!="static_slide":mode="read_aloud"
		for fact_id in action.get("expected_fact_ids",[str(action.expected_fact_id)]):
			taught[str(fact_id)]={"segment":segment,"serial":state.lecture_action_serial,"delivery_mode":mode}
	if int(state.lecture_covered_facts)>=int(action.count):
		if action.get("schedule_objective_check",false):
			state.lecture_objective_followup={"segment":segment,"mode":"check","objective_ids":action.get("objective_ids",[]).duplicate(),"material":str(action.get("check_material",action.fact))}
		else:state.lecture_completed_segment=segment

## Commit coverage only for the current cue after its presentation finishes.
## A cancelled or superseded cue must be retried against the same fact.
static func finish_delivery(state: Dictionary, serial: int, cancelled: bool) -> bool:
	var pending: Variant=state.get("lecture_delivery_pending",{})
	if not pending is Dictionary or pending.is_empty() or int(pending.get("serial",-1))!=serial:return false
	state.erase("lecture_delivery_pending")
	if cancelled:
		state.lecture_last_failed_delivery={"segment":pending.get("segment",-1),"serial":serial,"reason":"cancelled"}
		if pending.get("action",{}).get("segment_plan",false):SegmentPlan.finish(state,int(pending.get("segment",-1)),pending.action,false)
		return false
	var action: Variant=pending.get("action")
	if not action is Dictionary or action.is_empty():return false
	complete_action(state,int(pending.get("segment",-1)),action)
	if action.get("segment_plan",false):
		var plan: Dictionary=state.get("lecture_segment_plans",{}).get(str(pending.get("segment",-1)),{})
		return plan.get("minisegments",[]).any(func(item):return item.id==action.get("minisegment_id","") and item.status=="completed")
	return true

static func step(board: Dictionary,elapsed: float,duration: float) -> Dictionary:
	var key:=str(board.get("class_objective",""))
	if not CORE_PROMPTS.has(key):
		return preload("res://scripts/campus/academics/adaptive_lesson.gd").window(elapsed,duration)
	var start:=float(board.get("start_seconds",0.))
	return {"index":int(board.get("index",0)),"key":key,"title":str(board.get("title","")),
		"prompt":CORE_PROMPTS[key]+teaching_guidance(board),"start":start,"end":start+float(board.get("duration_seconds",0.))}

static func teaching_guidance(board: Dictionary) -> String:
	if not board.has("learning_objective"):return ""
	return " Learning goal: "+str(board.learning_objective)+". Explain unfamiliar ideas in everyday words first, like teaching a twelve-year-old, then connect to the precise college-level statement. Define every new term; explain why the relationship works rather than only reading a formula. Identify each variable, its unit and domain before substitution. Use only supplied verified worked examples, explain the reason for each operation, and check the result. Keep analogies honest about their limits. Required depth: "+", ".join(board.get("educational_depth",[]))+". Established prerequisites need only a short reminder when useful."
