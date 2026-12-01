extends RefCounted
## Read-only, offline replay of coverage receipts. An imported report cannot
## execute commands, grant grades, contact a provider or mutate a live class.
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const LIMIT:=600

static func verify(report: Dictionary) -> Dictionary:
	var snapshot: Dictionary=report.get("snapshot",{})
	var stages: Array=snapshot.get("Curriculum",{}).get("stages",[])
	var events: Array=report.get("events",[])
	var expected: Dictionary=snapshot.get("Curriculum",{}).get("taught_facts",{})
	var problems: Array[String]=[]
	var state: Dictionary={"lecture_segment":0}
	var receipts:=0
	var last_sequence:=0
	var replayable: bool=int(report.get("dropped_events",0))==0 and report.get("export_scope","full") in ["full","replay","curriculum"] and not stages.is_empty()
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
		var offset:=int(action.get("offset",-1))
		var span:=int(action.get("fact_span",1))
		if offset<0 or span<1 or offset+span>ids.size() or action.get("expected_fact_ids",[])!=ids.slice(offset,offset+span) or not action.get("type") is String or not action.has("count"):
			problems.append("Receipt does not match the recorded curriculum at sequence "+str(sequence))
			continue
		var before: int=state.get("lecture_taught_facts",{}).size()
		if data.has("coverage_before") and before!=int(data.coverage_before):replayable=false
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
