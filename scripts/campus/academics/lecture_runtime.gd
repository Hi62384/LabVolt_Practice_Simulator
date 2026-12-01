extends RefCounted
## Shared host-owned readiness, telemetry and public projections for both entry routes.
const PUBLIC_ACTIVITY_FIELDS:=["mode","course_id","kind","week","difficulty","room","creative","teacher",
	"ai_teaching","teaching_seconds","assessment_seconds","ai_status","assessment_status","lecture_break",
	"lecture_segment","lecture_curriculum","unattended","preparation_failed","ordinary_lecture","ordinary_lab"]
const DISTRIBUTION_ATTEMPTS:=3

static func public_activity(activity: Dictionary) -> Dictionary:
	var result:={}
	for key in PUBLIC_ACTIVITY_FIELDS:
		if activity.has(key):result[key]=activity[key]
	# Never serialize the private curriculum, cached candidates, answer keys,
	# grading state, callbacks, RNG, or host's pending delivery instructions.
	return result.duplicate(true)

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

static func speaking(state: Dictionary,now_ms: int) -> void:
	var previous:=int(state.get("lecture_last_delivery_ms",0))
	if previous>0:
		var gap:=maxi(0,now_ms-previous)
		metric(state,"transition_gap_ms",gap)
		var metrics: Dictionary=state.lecture_metrics
		metrics.max_transition_gap_ms=maxf(float(metrics.get("max_transition_gap_ms",0)),gap)
	state.erase("lecture_last_delivery_ms")
