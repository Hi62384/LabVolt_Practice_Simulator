extends RefCounted
## Shared host-owned readiness, telemetry and public projections for both entry routes.
const PUBLIC_ACTIVITY_FIELDS:=["mode","course_id","kind","week","difficulty","room","creative","teacher",
	"ai_teaching","teaching_seconds","assessment_seconds","ai_status","assessment_status","lecture_break",
	"lecture_segment","lecture_curriculum","unattended","preparation_failed","ordinary_lecture","ordinary_lab"]
const DISTRIBUTION_ATTEMPTS:=3
const INSPECTION_SAMPLE_CAP_MS:=1000
const HAND_FOLLOWUP_GRACE_MS:=1500

## Keep a short grace period after active input stops, without resetting a
## separate long wait on every polling frame. Initial invitation deadlines
## remain independent of the post-answer interval.
static func hand_followup_deadline(now_ms: int,deadline_ms: int,hard_until_ms: int,input_active: bool) -> int:
	if input_active:return mini(hard_until_ms,maxi(deadline_ms,now_ms+HAND_FOLLOWUP_GRACE_MS))
	return deadline_ms

static func public_activity(activity: Dictionary) -> Dictionary:
	var result:={}
	for key in PUBLIC_ACTIVITY_FIELDS:
		if activity.has(key):result[key]=activity[key]
	# Never serialize the private curriculum, cached candidates, answer keys,
	# grading state, callbacks, RNG, or host's pending delivery instructions.
	return result.duplicate(true)

## This is the complete classroom HUD label, not a fragment for a caller
## to append to. Assessment readiness supersedes stale teaching retry text.
## Keep legacy timed lessons readable; do not show preparation in assignment
## or completion even if a delayed observer still has an old status value.
static func progress_label(phase: String,remaining: float,activity: Dictionary,coverage: bool,stage: Dictionary={}) -> String:
	var seconds:=maxi(0,ceili(remaining))
	var clock:="%02d:%02d"%[floori(float(seconds)/60.),seconds%60]
	var timed:=phase.capitalize()+" · "+clock
	var preparation:=str(activity.get("ai_status","")).strip_edges()
	if phase=="travel" and not preparation.is_empty():return "Class starts in "+clock+" · "+preparation
	if phase!="lesson":return timed
	var assessment:=str(activity.get("assessment_status","")).strip_edges()
	if not assessment.is_empty():return assessment
	if coverage:
		if activity.get("lecture_break",false):return "Short lecture break"
		if not preparation.is_empty():return preparation
		if stage.is_empty():return "Preparing the lecture…"
		if stage.get("awaiting_answer",false):return "Teacher is waiting for an answer"
		return "Lesson · Segment %d / %d"%[int(stage.get("index",0))+1,int(stage.get("count",1))]
	return timed if preparation.is_empty() else timed+"\n"+preparation

static func distribute(state: Dictionary,participants: Array,issue: Callable,exists: Callable,now: float) -> bool:
	var delivery: Dictionary=state.get_or_add("assessment_distribution",{"papers":{},"attempts":0,"next_retry":0.0})
	var missing: Array=[]
	for participant: Dictionary in participants:
		var identity:=str(participant.get("identity",""))
		if identity.is_empty() or int(participant.get("peer",0))<=0:continue
		var paper:=int(delivery.papers.get(identity,0))
		if paper<=0 or not bool(exists.call(paper)):missing.append(participant)
	if missing.is_empty():return _distribution_ready(state,delivery)
	if delivery.get("failed",false) or now<float(delivery.next_retry):return false
	delivery.attempts=int(delivery.attempts)+1
	var failed:=false
	for participant: Dictionary in missing:
		var paper:=int(issue.call(int(participant.peer),str(participant.identity)))
		if paper>0 and bool(exists.call(paper)):delivery.papers[str(participant.identity)]=paper
		else:failed=true
	if failed:
		delivery.next_retry=now+minf(8.0,pow(2.,int(delivery.attempts)))
		delivery.failed=int(delivery.attempts)>=DISTRIBUTION_ATTEMPTS
		state.preparation_failed=delivery.failed
		state.assessment_status="Assessment papers could not be delivered. The host can retry preparation." if delivery.failed else "Preparing assessment papers…"
	return false if failed else _distribution_ready(state,delivery)

static func _distribution_ready(state: Dictionary,delivery: Dictionary) -> bool:
	delivery.failed=false
	state.erase("preparation_failed")
	state.erase("assessment_status")
	return true

static func retry_distribution(state: Dictionary) -> void:
	var delivery: Dictionary=state.get("assessment_distribution",{})
	if not delivery.is_empty():
		delivery.attempts=0;delivery.next_retry=0.0;delivery.failed=false
	state.erase("preparation_failed")
	state.erase("assessment_status")

static func metric(state: Dictionary,name: String,value: float=1.0) -> void:
	if not is_finite(value):return
	var metrics: Dictionary=state.get_or_add("lecture_metrics",{})
	metrics[name]=float(metrics.get(name,0.0))+value

static func delivered(state: Dictionary,now_ms: int) -> void:
	state.lecture_last_delivery_ms=now_ms
	metric(state,"delivered_actions")

## A short review interval follows completed instructional beats; it is
## deliberately separate from stalls and provider latency.
static func begin_processing(state: Dictionary,action: Dictionary,now_ms: int) -> void:
	if not action.get("segment_plan",false) and int(action.get("presentation_version",1))<2:return
	if not action.get("curriculum_fact",false) and not action.get("clarification_review",false):return
	if action.get("delivery_mode","")=="independent_material":return
	if action.get("prepared_slide",{}).get("prepared_direct",false):
		var beats: Array=action.prepared_slide.get("beats",[])
		var pause_ms:=int(beats.back().get("inspection_ms",0)) if not beats.is_empty() else 0
		if pause_ms>0:
			state.lecture_processing_until=now_ms+pause_ms
			metric(state,"planned_processing_ms",pause_ms)
		return
	var duration:=2500 if action.get("automatic_slide",false) else 1400 if action.get("visual_completed",false) else 700
	state.lecture_processing_until=now_ms+duration
	metric(state,"planned_processing_ms",duration)

static func processing(state: Dictionary,now_ms: int,question: bool=false) -> bool:
	var until:=int(state.get("lecture_processing_until",0))
	if question:
		if until>now_ms:
			state.lecture_processing_remaining_ms=until-now_ms
			state.erase("lecture_processing_until")
		return true
	if state.has("lecture_processing_remaining_ms"):
		until=now_ms+int(state.lecture_processing_remaining_ms)
		state.lecture_processing_until=until
		state.erase("lecture_processing_remaining_ms")
	if until>now_ms:return true
	if until>0:
		state.erase("lecture_processing_until")
		# Do not attribute planned reflection time to a generation stall.
		state.lecture_last_delivery_ms=now_ms
	return false

static func speaking(state: Dictionary,now_ms: int) -> void:
	var previous:=int(state.get("lecture_last_delivery_ms",0))
	if previous>0:
		var gap:=maxi(0,now_ms-previous)
		metric(state,"transition_gap_ms",gap)
		var metrics: Dictionary=state.lecture_metrics
		metrics.max_transition_gap_ms=maxf(float(metrics.get("max_transition_gap_ms",0)),gap)
	state.erase("lecture_last_delivery_ms")

## Shift absolute simulation deadlines, not provider deadlines. A countdown
## that was already expired stays expired. Preserve zero/negative sentinels.
static func shift_class_timers(state: Dictionary,seconds: float,pause_started: float) -> void:
	if not is_finite(seconds) or seconds<=0.:return
	for key in ["deadline","teaching_started_at","lesson_tick","next_hand","social_next","last_social_at","player_greeting_next","enrollment_retry_at","unattended_at"]:
		if state.has(key) and float(state[key])>0.:state[key]=float(state[key])+seconds
	var ms:=roundi(seconds*1000.)
	# Both inspection clocks must exclude explicit simulation pauses. A visual
	# request may be created during the pause, so never shift its sample into
	# the future. The slide timer uses the same monotonic clock.
	var resumed_ms:=Time.get_ticks_msec()
	for field in ["lecture_slide_inspection","question_visual_transaction"]:
		var inspection: Dictionary=state.get(field,{})
		if inspection.has("sample_ms"):inspection.sample_ms=mini(resumed_ms,int(inspection.sample_ms)+ms)
	for key in ["lecture_answer_until","lecture_processing_until","lecture_delivery_retry_at","question_pause_sample","lecture_last_delivery_ms"]:
		if int(state.get(key,0))>0:state[key]=int(state[key])+ms
	for member: Dictionary in state.get("classmates",{}).values():
		for key in ["next","arrival","gesture_until","next_social","last_action_at","next_decision","next_at"]:
			if member.has(key) and (member[key] is int or member[key] is float) and is_finite(float(member[key])):member[key]=float(member[key])+seconds
		var walk: Dictionary=member.get("walk",{})
		if walk.has("wait_until") and is_finite(float(walk.wait_until)):walk.wait_until=float(walk.wait_until)+seconds
	for student: Dictionary in state.get("students",{}).values():
		if float(student.get("retry_at",0.))>0.:student.retry_at=float(student.retry_at)+seconds
	# The visual playback delta is sampled on the next simulated frame.
	if state.has("visual_last_tick"):state.visual_last_tick=pause_started+seconds

## Host-clock slide inspection: no SceneTreeTimer or captured coroutine ownership.
static func advance_slide_inspection(inspection: Dictionary,now_ms: int,visible: bool,paused: bool) -> String:
	# A slow frame still leaves the same board visible. Cap its contribution
	# instead of dropping every sample on a machine rendering below one FPS.
	# Explicit pauses are excluded below and by shift_class_timers.
	var elapsed:=clampi(now_ms-int(inspection.get("sample_ms",now_ms)),0,INSPECTION_SAMPLE_CAP_MS)
	inspection.sample_ms=now_ms
	if paused:return "waiting"
	if not visible:
		inspection.unready_ms=int(inspection.get("unready_ms",0))+elapsed
		return "unavailable" if int(inspection.unready_ms)>=6000 else "waiting"
	inspection.unready_ms=0
	inspection.remaining_ms=maxi(0,int(inspection.get("remaining_ms",2500))-elapsed)
	return "ready" if int(inspection.remaining_ms)==0 else "waiting"

## Request-owned clock and checkpoint identity. The faculty keeps Node and
## playback ownership outside this pure-data countdown, which is regression-tested.
static func question_visual_transaction(class_id: String,generation: int,segment: int,request_id: String,now_ms: int) -> Dictionary:
	return {"class_id":class_id,"generation":generation,"segment":segment,"request_id":request_id,"phase":"starting","accepted_ms":now_ms,"sample_ms":now_ms,"remaining_ms":3000,"reply_serials":[]}

static func question_visual_current(transaction: Dictionary,class_id: String,generation: int,segment: int) -> bool:
	return not transaction.is_empty() and str(transaction.get("class_id",""))==class_id and int(transaction.get("generation",-1))==generation and int(transaction.get("segment",-1))==segment

static func advance_question_visual(transaction: Dictionary,now_ms: int,visible: bool,answering: bool,paused: bool) -> String:
	var elapsed:=clampi(now_ms-int(transaction.get("sample_ms",now_ms)),0,INSPECTION_SAMPLE_CAP_MS)
	transaction.sample_ms=now_ms
	if paused or answering:return "waiting"
	if transaction.get("phase","")=="failed":return "failed"
	if transaction.get("phase","")!="inspecting":return "waiting"
	if not visible:
		transaction.unready_ms=int(transaction.get("unready_ms",0))+elapsed
		return "unavailable" if int(transaction.unready_ms)>=6000 else "waiting"
	transaction.unready_ms=0
	transaction.remaining_ms=maxi(0,int(transaction.get("remaining_ms",3000))-elapsed)
	return "ready" if int(transaction.remaining_ms)==0 else "waiting"

## Marks on an already visible visual may accompany speech. An implicit
## handwriting replacement is not readable until its strokes finish.
static func annotation_overlaps_speech(action: Dictionary) -> bool:
	return str(action.get("op","")) in ["circle","underline","connect"] or (action.get("op","")=="write" and not str(action.get("text","")).is_empty() and str(action.text).length()<=32)

## Preserve exact validated speech part boundaries even with a caption-only or
## cached-audio presentation. Pause only at the end of a meaningful beat.
static func presentation_speech_options(slide: Dictionary,text: String) -> Dictionary:
	if int(slide.get("presentation_version",1))<2:return {}
	var speech=preload("res://scripts/campus/academics/character_speech.gd")
	var mapping: Array=slide.get("part_beats",[])
	var beats: Array=slide.get("beats",[])
	var parts: Variant=slide.get("presentation_parts")
	if parts==null:
		var narrations: Array=beats.map(func(beat):return str(beat.get("narration","")))
		parts=speech.presentation_parts(text,narrations)
	if not speech.valid_presentation_parts(parts,text) or parts.size()!=mapping.size():return {}
	var pauses: Array[int]=[]
	for index in parts.size():
		var beat:=int(mapping[index])
		if beat<0 or beat>=beats.size():return {}
		pauses.append(clampi(int(beats[beat].get("inspection_ms",0)),0,5000) if index+1<mapping.size() and mapping[index+1]!=mapping[index] else 0)
	var result:={"presentation_parts":parts.duplicate(),"part_pause_ms":pauses}
	# Procedural lessons share the same visual-cue/continuous-utterance contract
	# as Animation World. Ordinary dialogue keeps its existing delivery policy.
	if slide.get("elements",[]).any(func(element):return element is Dictionary and element.get("kind","")=="animation"):
		result.continuous_narration=true
	return result
