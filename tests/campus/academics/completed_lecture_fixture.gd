extends RefCounted
## Unit/regression setup for ledger and recovery tests, not gameplay evidence.
## Submit validated completion callbacks for each trusted fact. The separate
## two-peer test requires actual production presentation before every callback.
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")

static func deliver(activity: Dictionary) -> bool:
	var presentation: Dictionary=activity.get("teaching",{})
	if not presentation.get("dynamic_curriculum",false):return false
	activity.phase="lesson"
	activity.ai_waiting=false
	var serial:=0
	for segment in presentation.stages.size():
		activity.lecture_segment=segment
		var stage: Dictionary=presentation.stages[segment]
		for offset in stage.required_fact_ids.size():
			serial+=1
			var action:={"type":"explain","offset":offset,"count":stage.required_fact_ids.size(),"fact":stage.steps[offset],"expected_fact_id":stage.required_fact_ids[offset],"curriculum_fact":true,"supplementary":stage.get("supplementary",false)}
			var delivered:=Plan.grounded_delivery(stage,action,str(action.fact))
			action.delivery_validated=delivered.validated
			action.covered_fact_ids=delivered.fact_ids
			activity.lecture_delivery_pending={"serial":serial,"segment":segment,"action":action}
			if not Plan.finish_delivery(activity,serial,false):return false
	return Plan.completed_presentation(presentation,activity).coverage_complete
