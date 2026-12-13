extends RefCounted
## Unit/regression setup for ledger and recovery tests, not gameplay evidence.
## Submit validated completion callbacks for each trusted fact. The separate
## two-peer test requires actual production presentation before every callback.
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")

static func deliver(activity: Dictionary) -> bool:
	var presentation: Dictionary=activity.get("teaching",{})
	if not presentation.get("dynamic_curriculum",false):return false
	if not presentation.has("curriculum_provenance") and not Plan.apply_local_curriculum(presentation):return false
	activity.lecture_curriculum=str(presentation.curriculum_provenance)
	activity.phase="lesson"
	activity.ai_waiting=false
	var serial:=0
	for segment in presentation.stages.size():
		activity.lecture_segment=segment
		var stage: Dictionary=Plan.current_stage(activity,presentation)
		if Plan.SegmentPlan.enabled(stage):
			var prior:=Plan.SegmentPlan.current(activity,stage)
			var taught: Dictionary=activity.get("lecture_taught_facts",{})
			if prior.get("completed",false) and int(prior.get("cursor",-1))==prior.get("minisegments",[]).size() and stage.required_fact_ids.all(func(id):return taught.has(str(id))):
				activity.lecture_completed_segment=segment
				continue
			var person: Dictionary=preload("res://scripts/campus/academics/class_character_profile.gd").teacher(str(activity.get("teacher","mr_bro")))
			var local:=Plan.SegmentPlan.fallback(stage,person,activity)
			if not local.get("ok",false):return false
			Plan.SegmentPlan.install(activity,stage,local.plan)
			while int(local.plan.cursor)<local.plan.minisegments.size():
				var action:=Plan.next_action(stage,activity,person,"neutral")
				if action.is_empty():return false
				serial+=1
				action.delivery_validated=true;action.covered_fact_ids=action.expected_fact_ids.duplicate()
				action.delivery_method=action.executor;action.material_presented=true;action.visual_completed=true
				activity.lecture_delivery_pending={"serial":serial,"segment":segment,"action":action}
				if not Plan.finish_delivery(activity,serial,false):return false
			continue
		for offset in stage.required_fact_ids.size():
			serial+=1
			var action:={"type":"explain","offset":offset,"count":stage.required_fact_ids.size(),"fact":stage.steps[offset],"expected_fact_id":stage.required_fact_ids[offset],"curriculum_fact":true,"supplementary":stage.get("supplementary",false)}
			var delivered:=Plan.grounded_delivery(stage,action,str(action.fact))
			action.delivery_validated=delivered.validated
			action.covered_fact_ids=delivered.fact_ids
			activity.lecture_delivery_pending={"serial":serial,"segment":segment,"action":action}
			if not Plan.finish_delivery(activity,serial,false):return false
	return Plan.completed_presentation(presentation,activity).coverage_complete
