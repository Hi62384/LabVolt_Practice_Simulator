extends RefCounted
## Read-only, offline replay of coverage receipts. An imported report cannot
## execute commands, grant grades, contact a provider or mutate a live class.
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const LIMIT:=20000

static func verify(report: Dictionary) -> Dictionary:
	var snapshot: Dictionary=report.get("snapshot",{})
	var stages: Array=snapshot.get("Curriculum",{}).get("stages",[])
	var has_timeline: bool=report.has("teaching_timeline") and not report.get("teaching_timeline",[]).is_empty()
	var events: Array=report.get("teaching_timeline",[]) if has_timeline else report.get("events",[])
	var expected: Dictionary=snapshot.get("Curriculum",{}).get("taught_facts",{})
	var problems: Array[String]=[]
	var state: Dictionary={"lecture_segment":0}
	var receipts:=0
	var last_sequence:=0
	var seen_minisegments: Dictionary={}
	var replayable: bool=(bool(report.get("timeline_complete",false)) if has_timeline else int(report.get("dropped_events",0))==0) and report.get("export_scope","full") in ["full","replay","curriculum"] and not stages.is_empty()
	if events.size()>LIMIT or stages.size()>128:return {"ok":false,"complete":false,"errors":["Report exceeds replay limits."]}
	for event in events:
		if not event is Dictionary:continue
		var sequence:=int(event.get("sequence",0))
		if sequence<=last_sequence:
			problems.append("Event sequence is not increasing.")
			break
		last_sequence=sequence
		if event.get("type","")!="speech_delivery_result":continue
		var data: Dictionary=event.get("data",{})
		if not data.get("completed",false) or data.get("cancelled",false) or data.get("unseen",false):continue
		var action: Dictionary=data.get("action",{})
		if action.is_empty() or not action.get("curriculum_fact",false):continue
		var segment:=int(data.get("segment",-1))
		if segment<0 or segment>=stages.size():
			problems.append("Receipt references an unavailable segment at sequence "+str(sequence))
			continue
		var ids: Array=stages[segment].get("required_fact_ids",[])
		var before: int=state.get("lecture_taught_facts",{}).size()
		if data.has("coverage_before") and before!=int(data.coverage_before):replayable=false
		if action.get("segment_plan",false):
			# Plan offsets index minisegments, not facts. A plan instance can
			# group concepts or insert clarification steps without changing the
			# permanent curriculum. Replay the completed, validated fact receipt.
			var supplied: Array=action.get("expected_fact_ids",[])
			var identity:="%s:%s:%s"%[segment,action.get("plan_instance",0),action.get("minisegment_id","")]
			if supplied.is_empty() or supplied!=action.get("covered_fact_ids",[]) or not supplied.all(func(id):return id in ids) or not action.get("delivery_validated",false) or str(action.get("minisegment_id","")).is_empty() or seen_minisegments.has(identity) or (action.get("visual_required",false) and not action.get("visual_completed",false)):
				problems.append("Invalid minisegment delivery receipt at sequence "+str(sequence))
				continue
			seen_minisegments[identity]=true
			var taught: Dictionary=state.get_or_add("lecture_taught_facts",{})
			for id in supplied:taught[id]={"segment":segment,"minisegment_id":action.minisegment_id}
			if data.has("coverage_after") and taught.size()!=int(data.coverage_after) and replayable:problems.append("Minisegment coverage differs at sequence "+str(sequence))
			receipts+=1
			continue
		var offset:=int(action.get("offset",-1))
		var span:=int(action.get("fact_span",1))
		if offset<0 or span<1 or offset+span>ids.size() or action.get("expected_fact_ids",[])!=ids.slice(offset,offset+span) or not action.get("type") is String or not action.has("count"):
			problems.append("Receipt does not match the recorded curriculum at sequence "+str(sequence))
			continue
		state.lecture_segment=segment
		Plan.complete_action(state,segment,action)
		var after: int=state.get("lecture_taught_facts",{}).size()
		if data.has("coverage_after") and after!=int(data.coverage_after) and replayable:problems.append("Coverage receipt differs from replay at sequence "+str(sequence))
		receipts+=1
	var actual: Dictionary=state.get("lecture_taught_facts",{})
	var missing: Array=expected.keys().filter(func(id):return not actual.has(id))
	var extra: Array=actual.keys().filter(func(id):return not expected.has(id))
	if not missing.is_empty():replayable=false
	if not extra.is_empty():problems.append("Replayed receipts include material missing from the final snapshot.")
	var seed: Variant=snapshot.get("Runtime",{}).get("_lecture_rng_seed")
	return {"ok":problems.is_empty(),"complete":replayable and problems.is_empty(),"receipts_replayed":receipts,"recorded_fact_count":expected.size(),"replayed_fact_count":actual.size(),"missing_fact_ids":missing,"unexpected_fact_ids":extra,"session_seed":seed,"errors":problems,"scope":"Offline coverage receipt replay using production receipt logic, not a graphics, microphone, provider or exact scheduling replay."}
