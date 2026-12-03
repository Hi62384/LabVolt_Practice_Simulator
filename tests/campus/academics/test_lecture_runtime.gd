extends SceneTree
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const Cache=preload("res://scripts/campus/academics/lecture_content_cache.gd")

func _initialize() -> void:call_deferred("run")

func run() -> void:
	assert(Runtime.HAND_FOLLOWUP_GRACE_MS==1500)
	assert(Runtime.hand_followup_deadline(1200,1500,180000,false)==1500)
	assert(Runtime.hand_followup_deadline(1200,1500,180000,true)==2700)
	assert(Runtime.hand_followup_deadline(179000,179500,180000,true)==180000)
	var state:={"phase":"lesson","deadline":0.0}
	var participants:=[{"identity":"host","peer":1},{"identity":"guest","peer":2}]
	var papers:={}
	var calls:={"host":0,"guest":0}
	var storage:={"available":false}
	var issue:=func(_peer: int,identity: String) -> int:
		calls[identity]+=1
		if identity=="guest" and not storage.available:return 0
		var id:=1 if identity=="host" else 2
		papers[id]=true
		return id
	var exists:=func(id: int):return papers.has(id)
	assert(not Runtime.distribute(state,participants,issue,exists,100.0))
	assert(calls.host==1 and calls.guest==1 and state.phase=="lesson" and state.deadline==0.)
	assert(not Runtime.distribute(state,participants,issue,exists,100.5))
	assert(calls.host==1 and calls.guest==1)
	assert(not Runtime.distribute(state,participants,issue,exists,103.0))
	assert(not Runtime.distribute(state,participants,issue,exists,110.0))
	assert(state.preparation_failed and calls.host==1 and calls.guest==3)
	assert(not Runtime.distribute(state,participants,issue,exists,1000.0))
	assert(calls.guest==3)
	Runtime.retry_distribution(state)
	storage.available=true
	assert(Runtime.distribute(state,participants,issue,exists,1001.0))
	assert(calls.host==1 and calls.guest==4 and state.assessment_distribution.papers.size()==2)
	assert(Runtime.distribute(state,participants,issue,exists,1002.0))
	assert(calls.guest==4)
	# A disconnected guest does not block the remaining participant; an
	# already issued paper remains available for the same reconnecting identity.
	assert(Runtime.distribute(state,[participants[0]],issue,exists,1003.0))
	assert(Runtime.distribute(state,participants,issue,exists,1004.0))
	assert(calls.host==1 and calls.guest==4)
	# Recovery without a manual reset must also clear stale preparation errors.
	var recovered:={"assessment_distribution":{"papers":{"host":1},"attempts":1,"next_retry":0.0},"preparation_failed":false,"assessment_status":"Preparing assessment papers…"}
	assert(Runtime.distribute(recovered,participants,issue,exists,1005.0))
	assert(not recovered.has("assessment_status") and not recovered.has("preparation_failed"))
	var departed:={"assessment_distribution":{"papers":{"host":1},"attempts":3,"next_retry":0.0,"failed":true},"preparation_failed":true,"assessment_status":"Assessment papers could not be delivered."}
	assert(Runtime.distribute(departed,[participants[0]],issue,exists,1006.0))
	assert(not departed.has("preparation_failed") and not departed.assessment_distribution.failed)
	state.merge({"teacher":"brian","lecture_taught_facts":{"fact:secret":true},"private_event_bank":{"answer":42},
		"assessment_plan_state":{"plan":{"rubric":["private"]}},"lecture_delivery_pending":{"action":{"fact":"private"}},
		"_lecture_rng_state":123,"_classroom_event_context":{"private_event_used":["private"]}},true)
	var public:=Runtime.public_activity(state)
	assert(public.teacher=="brian")
	for forbidden in ["lecture_taught_facts","private_event_bank","assessment_plan_state","lecture_delivery_pending","_lecture_rng_state","_classroom_event_context","assessment_distribution"]:
		assert(not public.has(forbidden))
	Runtime.delivered(state,1000);Runtime.speaking(state,1075)
	assert(state.lecture_metrics.delivered_actions==1. and state.lecture_metrics.transition_gap_ms==75. and state.lecture_metrics.max_transition_gap_ms==75.)
	var reflection: Dictionary={}
	Runtime.delivered(reflection,1000)
	Runtime.begin_processing(reflection,{"segment_plan":true,"curriculum_fact":true,"visual_completed":true},1000)
	assert(Runtime.processing(reflection,1500))
	assert(Runtime.processing(reflection,1500,true))
	assert(reflection.lecture_processing_remaining_ms==900)
	assert(Runtime.processing(reflection,5000))
	Runtime.shift_class_timers(reflection,2.,0.)
	assert(Runtime.processing(reflection,7800))
	assert(not Runtime.processing(reflection,7900))
	Runtime.speaking(reflection,8000)
	assert(reflection.lecture_metrics.planned_processing_ms==1400. and reflection.lecture_metrics.transition_gap_ms==100.)
	var board:={"course_id":"ETY155","difficulty":1,"source_fingerprint":"v3-test","learning_objective":"Voltage drives current"}
	var action:={"type":"explain","fact":"Current is charge flow.","teaching_lens":""}
	var key:=Cache.key_for("brian",board,action,"steady")
	assert(Cache.variants(key).is_empty())
	assert(Cache.remember(key,{"text":"Unvalidated material.","validated":false})==ERR_INVALID_DATA)
	for index in 6:assert(Cache.remember(key,{"text":"Validated explanation variant "+str(index),"validated":true})==OK)
	assert(Cache.variants(key).size()==4)
	assert(Cache.remember(key,{"text":"Validated explanation variant 5","validated":true})==OK)
	assert(Cache.variants(key).size()==4)
	board.source_fingerprint="changed-course-source"
	assert(Cache.variants(Cache.key_for("brian",board,action,"steady")).is_empty())
	assert(Cache.variants("../../private").is_empty())
	assert(Cache.variants(key)[-1].text=="Validated explanation variant 5")
	print("LECTURE_RUNTIME PASS: bounded retries, idempotent distribution, reconnect, private state, telemetry, versioned cache")
	quit()
