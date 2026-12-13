extends SceneTree
## Deterministic course/provider and presentation-receipt simulation, not live AI.
const Provider=preload("res://scripts/campus_course_provider.gd")
const Lesson=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
var failures: Array[String]=[]
var delivered:=0

class Reviewer extends Node:
	var reject_first:=true
	var requests:=0
	func respond_lecture_content(text: String,_timeout: float,_limit: int,purpose: String,_guard: Callable) -> Dictionary:
		requests+=1
		if purpose!="segment_review":return {"ok":false,"error":"Unexpected request purpose"}
		var entries: Array=JSON.parse_string(text.substr(text.rfind("\n[")+1))
		var decisions: Array=[]
		for entry: Dictionary in entries:
			var rejected:=reject_first
			reject_first=false
			decisions.append({"id":entry.id,"valid":not rejected,"reason":"Missing explanation of the selected meaning." if rejected else "Synthetic approval."})
		return {"ok":true,"text":JSON.stringify({"decisions":decisions})}

class PartProvider extends Node:
	var requests:=0
	func respond_lecture_content(text: String,_timeout: float,_limit: int,purpose: String,_guard: Callable) -> Dictionary:
		requests+=1
		if purpose!="segment_plan":return {"ok":false,"error":"Unexpected part request"}
		var data: Dictionary=JSON.parse_string(text.substr(text.rfind("\n{")+1))
		var items: Array=[]
		for fact in data.requirements:
			items.append({"id":"m"+str(items.size()+1),"method":"brief_explanation","purpose":"Explain "+str(fact.title)+" using the verified material.","concept_ids":[fact.id],"depends_on":[] if items.is_empty() else [items.back().id],"narration":fact.text})
		return {"ok":true,"text":JSON.stringify({"version":1,"segment_id":data.segment_id,"source_version":data.source_version,"minisegments":items})}

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	if not value:failures.append(message);printerr(message)

func presentation(provider: RefCounted,code: String,week: int) -> Dictionary:
	var value: Dictionary=provider.lesson(code,week,"lecture",420,2,147)
	Lesson.prepare_curriculum(value,{"course_id":code,"week":week,"difficulty":2,"kind":"lecture"})
	check(Lesson.apply_predefined_curriculum(value),"Permanent curriculum failed: %s:%d %s"%[code,week,str(value.get("curriculum_error",""))])
	return value

func run() -> void:
	var provider:=Provider.new()
	var lesson:=presentation(provider,"ELM253",1)
	if lesson.get("curriculum_provenance","")!="predefined":quit(1);return
	var state:={"lecture_segment":0}
	var stage:=Lesson.current_stage(state,lesson)
	stage.has_board=true;stage.participant_count=3
	var bro:=Characters.teacher("mr_bro")
	var volts:=Characters.teacher("dr_volts")
	var local_bro:=Plans.fallback(stage,bro,state)
	var local_volts:=Plans.fallback(stage,volts,state)
	check(local_bro.get("ok",false),"Mr Bro fallback invalid: "+str(local_bro.get("errors",[])))
	check(local_volts.get("ok",false),"Dr Volts fallback invalid: "+str(local_volts.get("errors",[])))
	if not local_bro.get("ok",false) or not local_volts.get("ok",false):quit(1);return
	check(local_bro.plan.minisegments.size()>=stage.required_fact_ids.size(),"Multiple concepts collapsed into a superficial paragraph")
	var bro_methods: Array=local_bro.plan.minisegments.map(func(item):return item.method)
	var volts_methods: Array=local_volts.plan.minisegments.map(func(item):return item.method)
	check(bro_methods!=volts_methods and "consult_notes" in bro_methods and "draw_board" in volts_methods,"Teacher competence did not change actual teaching methods")
	check(not lesson.has("lecture_segment_plans") and not state.has("lecture_segment_plans"),"Creating curricula pre-generated the whole lecture plan")
	test_invalid_plans(stage,local_bro.plan)
	test_grouped_concepts(stage,local_bro.plan)
	test_authored_board(stage,bro,local_bro.plan)
	test_automatic_teaching_diagrams()
	test_receipts_and_adaptation(stage,bro,local_bro.plan)
	test_activity_receipts(stage,bro,local_bro.plan)
	await test_review(stage,local_bro.plan)
	var parts:=PartProvider.new();root.add_child(parts)
	var assembled:=await Plans.generate_parts(parts,stage,state,bro,"neutral",func():return true)
	check(assembled.ok and parts.requests>1,"Bounded segment assembly failed: "+str(assembled.get("error","")))
	if assembled.ok:check(assembled.plan.required_concepts==stage.required_fact_ids and assembled.plan.validation.planning_parts==parts.requests,"Part assembly lost curriculum or provenance")
	check(not state.has("lecture_taught_facts") and not state.has("lecture_segment_plans"),"Preview credited undelivered teaching")
	parts.queue_free()
	# Pre-class preparation installs complete validated plans but must never
	# mark the previous segment's simulated prerequisite evidence as delivered.
	var preflight: Dictionary={"lecture_segment":0}
	for index in lesson.stages.size():
		var prepared_stage:=Plans.preparation_stage(lesson,index)
		prepared_stage.has_board=true;prepared_stage.participant_count=3
		var preview:=Plans.preparation_context(lesson,index)
		var local:=Plans.fallback(prepared_stage,bro,preview)
		check(local.get("ok",false),"Preclass fallback failed: "+str(local.get("errors",[])))
		if local.get("ok",false):Plans.install(preflight,prepared_stage,local.plan)
	for prepared: Dictionary in preflight.get("lecture_segment_plans",{}).values():
		for item: Dictionary in prepared.minisegments:
			if not item.completion_requirements.is_empty():check(item.get("prepared_slide",{}).get("ok",false),"Instructional fallback slide invalid: "+str(item.id)+" "+str(item.get("prepared_slide",{}).get("errors",[])))
	check(Plans.prepared_count(lesson,preflight)==lesson.stages.size(),"Not every segment is prepared before delivery")
	check(Plans.prepared_origins(lesson,preflight).local_fallback==lesson.stages.size(),"Local preparation provenance count lost")
	var provider_preflight: Dictionary={"lecture_segment":0}
	var fixture_review:=Reviewer.new();root.add_child(fixture_review);fixture_review.reject_first=false
	for index in lesson.stages.size():
		var prepared_stage:=Plans.preparation_stage(lesson,index)
		prepared_stage.has_board=true;prepared_stage.participant_count=3
		prepared_stage.planning_board_region=Rect2(40,300,1480,180)
		var preview:=Plans.preparation_context(lesson,index)
		var authored:=Plans.fallback(prepared_stage,bro,preview)
		if not authored.get("ok",false):continue
		var response:=payload(prepared_stage,authored.plan)
		# Reproduce a provider placing valid independent geometry outside
		# the reachable band and requiring relocation without losing teaching.
		var item: Dictionary=response.minisegments[0]
		item.erase("diagram");item.erase("board_text")
		item.visual_action={"op":"board","command":{"op":"draw","id":"fixture:%d:visual"%index,"shape":"rectangle","rect":[280,100,510,160],"label":"Fixture visual"}}
		var checked:=Plans.validate(JSON.stringify(response),prepared_stage,preview,Plans.MAX_RESPONSE_CHARS,true)
		check(checked.get("ok",false),"Fixture preflight geometry repair failed for segment "+str(index)+": "+str(checked.get("errors",[])))
		if not checked.get("ok",false):continue
		check(checked.plan.minisegments[0].get("layout_repaired",false),"Fixture relocation not recorded")
		var reviewed:=await Plans.review(fixture_review,prepared_stage,checked.plan,func():return true)
		check(reviewed.get("ok",false),"Fixture semantic review failed")
		if reviewed.get("ok",false):
			reviewed.plan.origin="ai"
			Plans.install(provider_preflight,prepared_stage,reviewed.plan)
	check(Plans.prepared_count(lesson,provider_preflight)==lesson.stages.size(),"Provider fixture did not prepare every fixed segment")
	check(Plans.prepared_origins(lesson,provider_preflight).ai==lesson.stages.size(),"AI fixture provenance count lost")
	check(not provider_preflight.has("lecture_taught_facts"),"Provider fixture credited undelivered instruction")
	fixture_review.queue_free()
	check(not preflight.has("lecture_taught_facts"),"Preclass preparation falsely credited curriculum delivery")
	check(int(preflight.lecture_segment)==0,"Preclass preparation advanced the actual lecture")
	check(not Lesson.advance_coverage(preflight,lesson),"Preclass preparation falsely enabled assessment")
	var segment_counts: Array=[]
	for teacher: Dictionary in [bro,volts]:
		var execution:={"lecture_segment":0}
		var actions:=0
		for index in lesson.stages.size():
			check(int(execution.lecture_segment)==index,"Segment order changed")
			var active:=Lesson.current_stage(execution,lesson)
			active.has_board=true;active.participant_count=3
			check(Plans.current(execution,active).is_empty(),"Next segment was planned prematurely")
			var ready:=Plans.fallback(active,teacher,execution)
			check(ready.get("ok",false),"Segment fallback failed: "+str(ready.get("errors",[])))
			if not ready.get("ok",false):continue
			Plans.install(execution,active,ready.plan)
			var budget:=Plans.prompt(active,execution,teacher)
			check(budget.ok and budget.chars<=Plans.MAX_PROMPT_CHARS,"Required planning context exceeds budget")
			while int(ready.plan.cursor)<ready.plan.minisegments.size():
				var action:=Lesson.next_action(active,execution,teacher,"neutral")
				check(not action.is_empty(),"Lost current minisegment")
				if action.is_empty():break
				deliver(execution,index,action)
				actions+=1
			check(ready.plan.get("completed",false),"Segment did not finish after complete valid delivery")
			var done:=Lesson.advance_coverage(execution,lesson)
			check(done==(index==lesson.stages.size()-1),"Assessment transition did not match actual full coverage")
		var completed:=Lesson.completed_presentation(lesson,execution)
		check(completed.coverage_complete,"Assessment material lost taught concepts")
		check(execution.lecture_concept_progress.values().all(func(item):return item.understanding=="unassessed"),"Teaching was falsely credited as student mastery")
		check(execution.lecture_concept_progress.values().all(func(item):return not item.practice),"Assigning an independent exercise was falsely credited as attempted practice")
		segment_counts.append({"teacher":teacher.id,"segments":execution.lecture_segment_plans.size(),"minisegments":actions,"concepts":execution.lecture_taught_facts.size()})
	print("SEGMENT_PLAN_METRICS ",JSON.stringify({"course":"ELM253","week":1,"teachers":segment_counts,"first_segment_methods":{"mr_bro":bro_methods,"dr_volts":volts_methods},"live_ai":false,"real_audio":false,"delivered_receipts":delivered}))
	if failures.is_empty():print("SEGMENT_MINISEGMENT_PLAN PASS");quit(0)
	else:print("SEGMENT_MINISEGMENT_PLAN FAIL ",failures.size());quit(1)

func payload(stage: Dictionary,plan: Dictionary) -> Dictionary:
	return {"version":Plans.VERSION,"segment_id":stage.id,"source_version":stage.source_fingerprint,"minisegments":plan.minisegments.duplicate(true)}

func test_invalid_plans(stage: Dictionary,plan: Dictionary) -> void:
	var valid:=payload(stage,plan)
	check(Plans.validate(JSON.stringify(valid),stage).ok,"Complete plan rejected")
	var missing:=valid.duplicate(true);missing.minisegments.pop_back()
	check(not Plans.validate(JSON.stringify(missing),stage).ok,"Missing required concept accepted")
	var shallow:=valid.duplicate(true)
	shallow.minisegments=[{"id":"all","method":"brief_explanation","purpose":"Explain all electrical quantities.","concept_ids":stage.required_fact_ids,"depends_on":[],"narration":"Voltage, current, resistance and RMS are important electrical quantities with different units."}]
	check(not Plans.validate(JSON.stringify(shallow),stage).ok,"One shallow explanation received whole-segment credit")
	var order:=valid.duplicate(true);order.minisegments.reverse()
	check(not Plans.validate(JSON.stringify(order),stage).ok,"Reversed prerequisites accepted")
	var method:=valid.duplicate(true);method.minisegments[0].method="execute_arbitrary_code"
	check(not Plans.validate(JSON.stringify(method),stage).ok,"Unsupported executor accepted")
	var stale:=valid.duplicate(true);stale.source_version="outdated"
	check(not Plans.validate(JSON.stringify(stale),stage).ok,"Stale source accepted")
	var repeated:=valid.duplicate(true);repeated.minisegments[1].narration=repeated.minisegments[0].narration
	check(not Plans.validate(JSON.stringify(repeated),stage).ok,"Duplicate explanation accepted")
	var dependency:=valid.duplicate(true);dependency.minisegments[0].depends_on=["future"]
	check(not Plans.validate(JSON.stringify(dependency),stage).ok,"Future dependency accepted")
	var unavailable:=stage.duplicate(true);unavailable.has_board=false
	var invalid_visual:=valid.duplicate(true);invalid_visual.minisegments[0].method="draw_board";invalid_visual.minisegments[0].diagram="conductor"
	check(not Plans.validate(JSON.stringify(invalid_visual),unavailable).ok,"Unavailable board executor accepted")
	var read:=valid.duplicate(true);read.minisegments[0].method="independent_reading"
	read.minisegments[0].material="Read something";read.minisegments[0].task="Wait"
	check(not Plans.validate(JSON.stringify(read),stage).ok,"Timer-only independent study accepted")

func test_automatic_teaching_diagrams() -> void:
	var commands=preload("res://scripts/campus/academics/board_commands.gd")
	var area:=Rect2(40,200,1500,180)
	for kind in ["charge_flow","ac_current","ac_voltage","series","parallel","ammeter","voltmeter","meter_resolution","ohmic_graph","voltage_reference","quantity_units","rms_heating"]:
		var built: Dictionary=commands.compile([],{"op":"draw","id":"diagram","lesson_diagram":kind},0,area)
		check(not built.is_empty(),"Reachable semantic diagram failed: "+kind)
		if built.is_empty():continue
		check(built.item.paths.size()>5,"Incomplete teaching diagram: "+kind)
		var highlight: Dictionary=commands.compile([built.item],{"op":"highlight","id":"diagram"},0,area)
		check(not highlight.is_empty() and highlight.item.highlighted,"Existing sketch could not be reused")
	var circuit:={"terminals":["A","B"],"branches":[{"parts":[{"kind":"battery","label":"12 V"}]},{"parts":[{"kind":"resistor","label":"R1"},{"kind":"ammeter","label":"A"}],"nodes":["C"],"current":"I"}]}
	var built_circuit: Dictionary=commands.compile([],{"op":"draw","id":"circuit","circuit":circuit},0,area)
	check(not built_circuit.is_empty() and built_circuit.item.get("semantic_spec",{}).get("circuit",{})==circuit,"Coordinate-free topology could not be packed or retained")
	var graph:={"x_range":[0,4],"y_range":[-2,2],"x_label":"t","y_label":"I","series":[{"label":"I","points":[[0,0],[1,2],[2,0],[3,-2],[4,0]]}]}
	check(not commands.compile([],{"op":"draw","id":"wave","graph":graph},0,area).is_empty(),"Numerical graph could not be packed")
	graph.series[0].points[2]=[20,0]
	check(commands.compile([],{"op":"draw","id":"wave","graph":graph},0,area).is_empty(),"Graph accepted data outside the declared axis range")
	check(not commands.compile([],{"op":"draw","id":"units","comparison":[["Quantity","Unit"],["Current","A"],["Voltage","V"]]},0,area).is_empty(),"Comparison table could not be packed")
	circuit.branches[1].nodes=["A"]
	check(commands.compile([],{"op":"draw","id":"invalid","circuit":circuit},0,area).is_empty(),"Circuit accepted an ambiguous duplicate node")
	var outside:={"op":"draw","id":"sketch","layout":"auto","paths":[[[200,40],[300,100],[400,40]]]}
	var packed: Dictionary=commands.compile([],outside,0,area)
	check(not packed.is_empty(),"Automatic packing did not relocate valid standalone geometry")
	outside.paths=[[[200,-40],[300,100]]]
	check(commands.compile([],outside,0,area).is_empty(),"Automatic packing accepted invalid raw coordinates")
	var board_state=preload("res://scripts/campus/academics/lesson_board_state.gd")
	var narrow:=Rect2(40,250,500,155)
	var first:=board_state.prepare_note({},"old",0,{"board_command":{"op":"draw","id":"old","lesson_diagram":"series"},"board_region":narrow},0.)
	check(not first.is_empty(),"Initial diagram did not fit the restricted board")
	if first.is_empty():return
	var replacement:={"op":"draw","id":"new","lesson_diagram":"parallel","retire_ids":["old"]}
	var next:=board_state.prepare_note(first,"new",0,{"board_command":replacement,"board_region":narrow},0.)
	check(not next.is_empty() and next.get("retired_ids",[])==["old"] and next.get("phases",[]).size()==3,"Replacing obsolete ink must schedule physical erase, travel and writing")
	if not next.is_empty():
		var settled:=board_state.settled_objects(next)
		check(settled.size()==1 and settled[0].id=="new","Retired objects survived the settled canvas")
	check(board_state.settled_objects(first).size()==1 and board_state.settled_objects(first)[0].id=="old","Preview retirement mutated earlier board state")
	var persistent:=first.duplicate(true)
	persistent.objects[0].persistent=true
	check(board_state.prepare_note(persistent,"blocked",0,{"board_command":replacement,"board_region":narrow},0.).is_empty(),"Protected reference ink was erased automatically")
	replacement.retire_ids=["missing"]
	check(board_state.prepare_note(first,"bad",0,{"board_command":replacement,"board_region":narrow},0.).is_empty(),"Unknown retirement reference was accepted")

func test_authored_board(stage: Dictionary,teacher: Dictionary,plan: Dictionary) -> void:
	var authored:=payload(stage,plan)
	for index in 2:
		authored.minisegments[index].erase("board_text")
		authored.minisegments[index].erase("diagram")
	authored.minisegments[0].visual_action={"op":"board","command":{"op":"draw","id":"conductor","shape":"rectangle","rect":[300,200,550,280],"label":"Conductor"}}
	authored.minisegments[1].visual_action={"op":"board","command":{"op":"highlight","id":"conductor"}}
	var reachable:=stage.duplicate(true);reachable.planning_board_region=Rect2(40,300,1400,180)
	var relocated:=Plans.validate(JSON.stringify(authored),reachable,{},Plans.MAX_RESPONSE_CHARS,true)
	check(relocated.get("ok",false) and relocated.get("plan",{}).get("minisegments",[{}])[0].get("layout_repaired",false),"AI candidate did not repair valid but unreachable standalone geometry.")
	var validated:=Plans.validate(JSON.stringify(authored),stage)
	check(validated.ok,"Connected authored physical board plan rejected: "+str(validated.get("errors",[])))
	if not validated.ok:return
	var state:={"lecture_segment":0}
	validated.plan.validation.semantic="reviewed"
	Plans.install(state,stage,validated.plan)
	var action:=Plans.next_action(stage,state,teacher)
	var presented:=preload("res://scripts/campus/academics/lesson_board_state.gd").presentation_action(action,true)
	check(presented.get("board_command",{}).get("id","")=="conductor","Ordinary narration discarded its authored diagram")
	action.delivery_validated=true
	action.covered_fact_ids=action.expected_fact_ids.duplicate()
	check(not Plans.finish(state,0,action,true),"Missing physical diagram was falsely credited")
	action.visual_completed=true
	check(Plans.finish(state,0,action,true),"Completed physical diagram and narration were not credited")
	authored.minisegments[1].visual_action.command.id="missing"
	check(not Plans.validate(JSON.stringify(authored),stage).ok,"Accepted a reference to nonexistent board ink")
	authored.minisegments[1].visual_action.command.id="conductor"
	authored.minisegments[0].visual_action.command.rect=[-500,200,550,280]
	check(not Plans.validate(JSON.stringify(authored),stage).ok,"Accepted off-board geometry")

func test_grouped_concepts(stage: Dictionary,plan: Dictionary) -> void:
	var grouped:=payload(stage,plan)
	var first: Dictionary=grouped.minisegments[0]
	var second: Dictionary=grouped.minisegments[1]
	first.concept_ids.append_array(second.concept_ids)
	first.narration+="\n"+str(second.narration)
	grouped.minisegments.remove_at(1)
	for item: Dictionary in grouped.minisegments:
		item.depends_on=item.depends_on.map(func(id):return first.id if id==second.id else id)
	var accepted:=Plans.validate(JSON.stringify(grouped),stage)
	check(accepted.ok,"Coherent grouped explanation rejected: "+str(accepted.get("errors",[])))
	check(grouped.minisegments.size()<plan.minisegments.size(),"Different valid minisegment counts were not exercised")
	first.concept_ids.reverse()
	check(not Plans.validate(JSON.stringify(grouped),stage).ok,"Internal prerequisite order was ignored")

func test_activity_receipts(stage: Dictionary,person: Dictionary,plan: Dictionary) -> void:
	var available:=stage.duplicate(true);available.classroom_events_available=true
	var payload_with_event:=payload(available,plan)
	var concept:=str(available.trusted_facts[0].id)
	payload_with_event.minisegments.append({"id":"practice-end","method":"individual_practice","purpose":"Identify the quantity carried by electrons after its explanation.","concept_ids":[concept],"depends_on":[plan.minisegments.back().id],"narration":"Try this question and check the meaning against your notes.","task":"Identify the quantity carried by electrons in the supplied explanation.","question":{"prompt":"Which quantity is carried by electrons?","answer":"charge","distractors":["distance","area","time"]}})
	for attempted in [false,true]:
		var result:=Plans.validate(JSON.stringify(payload_with_event),available)
		check(result.ok,"Supported planned activity rejected: "+str(result.get("errors",[])))
		if not result.ok:return
		result.plan.validation.semantic="authoritative_local_material"
		var state:={"lecture_segment":0}
		Plans.install(state,available,result.plan)
		while int(result.plan.cursor)<result.plan.minisegments.size():
			var action:=Plans.next_action(available,state,person)
			if action.executor=="classroom_event":
				action.activity_presented=attempted
				action.practice_outcome={"attempts":1 if attempted else 0,"correct":0,"declined":0}
				action.delivery_fallback="" if attempted else "classroom_activity_unavailable"
			deliver(state,0,action)
		check(state.lecture_concept_progress[concept].practice==attempted,"Unavailable or unattempted activity received practice credit")
		check(state.lecture_concept_progress[concept].understanding=="unassessed","Practice was mistaken for demonstrated understanding")

func test_review(stage: Dictionary,plan: Dictionary) -> void:
	var reviewer:=Reviewer.new();root.add_child(reviewer)
	var result:=await Plans.review(reviewer,stage,plan.duplicate(true),func():return true)
	check(not result.ok and not result.errors.is_empty() and result.valid_minisegments.size()==plan.minisegments.size()-1,"Semantic rejection did not preserve valid repair material: "+str(result.get("errors",[])))
	# Force the batching boundary independently of normal prompt length;
	# rejecting one exact item must not reject the first item of every batch.
	var large: Dictionary=plan.duplicate(true)
	for item: Dictionary in large.minisegments:item.material="Supported source explanation. ".repeat(170)
	reviewer.reject_first=true
	var prior_calls:=reviewer.requests
	var split:=await Plans.review(reviewer,stage,large,func():return true)
	check(reviewer.requests>prior_calls+1 and not split.ok and split.get("reviewed_valid_minisegments",[]).size()==large.minisegments.size()-1,"Multi-batch review lost approved siblings.")
	var oversized: Dictionary=plan.duplicate(true)
	oversized.minisegments[0].material="x".repeat(Plans.MAX_PROMPT_ENCODED_CHARS)
	var budget:=await Plans.review(reviewer,stage,oversized,func():return true)
	check(not budget.ok and budget.get("reviewed_valid_minisegments",[]).size()==oversized.minisegments.size()-1 and not budget.get("reviewed_valid_minisegments",[]).any(func(item):return item.id==oversized.minisegments[0].id),"Oversized item discarded independent review or was approved without evidence.")
	var repaired:=Plans.repair_reviewed(stage,{"id":"mr_bro"}, {},result.get("reviewed_valid_minisegments",[]),"fixture_rejection")
	check(repaired.get("ok",false),"Reviewed-item repair failed to assemble a complete valid sequence")
	if repaired.get("ok",false):check(repaired.plan.validation.semantic in ["reviewed","authoritative_local_material"],"Repair published an unreviewed plan")
	reviewer.reject_first=false
	result=await Plans.review(reviewer,stage,plan.duplicate(true),func():return true)
	check(result.ok and result.plan.validation.semantic=="reviewed","Complete semantic approval was not recorded")
	var before:=reviewer.requests
	result=await Plans.review(reviewer,stage,plan.duplicate(true),func():return false)
	check(result.get("cancelled",false) and reviewer.requests==before,"Cancelled plan sent a stale review request")
	reviewer.queue_free()

func test_receipts_and_adaptation(stage: Dictionary,person: Dictionary,source_plan: Dictionary) -> void:
	var state:={"lecture_segment":0}
	var plan:=source_plan.duplicate(true)
	Plans.install(state,stage,plan)
	var action:=Lesson.next_action(stage,state,person,"neutral")
	state.lecture_delivery_pending={"serial":1,"segment":0,"action":action}
	check(not Lesson.finish_delivery(state,1,true),"Cancelled narration received credit")
	check(int(plan.cursor)==0 and state.get("lecture_taught_facts",{}).is_empty(),"Cancelled action advanced concepts")
	check(not Lesson.finish_delivery(state,99,false),"Stale serial received credit")
	check(not Plans.insert_clarification(state,stage,[stage.trusted_facts[-1].id],"Please explain a later concept before its foundations."),"Clarification jumped ahead of prerequisite instruction")
	var current_id:=str(action.minisegment_id)
	var original_next:=str(plan.minisegments[1].id)
	check(Plans.insert_clarification(state,stage,action.concept_ids,"Please clarify the current idea."),"Clarification could not be inserted")
	check(plan.minisegments[0].id==current_id and plan.minisegments[2].id==original_next,"Clarification replaced suspended or upcoming original content")
	check(plan.revisions.size()==1 and plan.minisegments[1].get("inserted",false),"Plan revision history missing")
	check(plan.minisegments[1].narration!=plan.minisegments[0].narration and plan.minisegments[1].get("prepared_slide",{}).get("ok",false),"Clarification merely repeated the original explanation or lacked its own valid slide")
	deliver(state,0,action)
	check(int(plan.cursor)==1 and plan.minisegments[0].status=="completed","Resumed receipt did not finish exact original minisegment")
	var clarification:=Lesson.next_action(stage,state,person,"neutral")
	check(clarification.minisegment_id.begins_with("clarification-"),"Inserted explanation did not execute next")
	var original_receipt: Dictionary=state.lecture_taught_facts[action.concept_ids[0]].duplicate(true)
	deliver(state,0,clarification)
	check(state.lecture_taught_facts.size()==1 and state.lecture_taught_facts[action.concept_ids[0]]==original_receipt,"Clarification double-counted or rewrote the original teaching receipt")
	check(not state.has("lecture_completed_segment"),"Partial plan completed a segment")
	var invalid:=action.duplicate(true);invalid.minisegment_id="stale-id"
	check(not Plans.finish(state,0,invalid,true),"Stale action id advanced current plan")
	var replacement_state:={"lecture_segment":0}
	Plans.install(replacement_state,stage,source_plan.duplicate(true))
	var superseded:=Plans.next_action(stage,replacement_state,person)
	superseded.delivery_validated=true;superseded.covered_fact_ids=superseded.expected_fact_ids.duplicate()
	Plans.install(replacement_state,stage,source_plan.duplicate(true))
	check(not Plans.finish(replacement_state,0,superseded,true),"A replaced plan accepted an old receipt with the same minisegment id")
	for _i in 5:Plans.insert_clarification(state,stage,action.concept_ids,"Repeated confusion")
	check(int(plan.clarification_counts[action.concept_ids[0]])<=Plans.MAX_CLARIFICATIONS,"Clarifications can repeat forever")

func deliver(state: Dictionary,segment: int,action: Dictionary) -> void:
	var serial:=int(state.get("lecture_action_serial",0))+1
	action.delivery_validated=true
	action.covered_fact_ids=action.expected_fact_ids.duplicate()
	action.delivery_method=action.executor
	if action.delivery_mode=="independent_material":action.material_presented=true
	state.lecture_delivery_pending={"serial":serial,"segment":segment,"action":action}
	check(Lesson.finish_delivery(state,serial,false),"Valid presentation receipt failed: "+str(action.minisegment_id))
	delivered+=1
