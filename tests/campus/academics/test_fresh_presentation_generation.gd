extends SceneTree
## Production preparation with a controlled provider: this establishes routing,
## bounded repair, validation and session ownership, not live AI visual quality.
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Generation=preload("res://scripts/campus/academics/presentation_generation.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const Board=preload("res://scripts/campus/academics/lesson_board_state.gd")
var failures: Array[String]=[]
var checks:=0

class Provider extends Node:
	var requests: Array=[]
	var first_invalid:=true
	var always_invalid:=false
	var stale_session:=false
	var content_only:=false
	var beat_only:=false
	var invalid_ids: Array=[]
	var review_failure:=false
	var generation_calls:=0
	var cancel_on_generation:=0
	var review_calls:=0
	var cancel_on_review:=0
	var guard_lease: Dictionary={}
	func respond_lecture_content(prompt: String,_timeout: float,_tokens: int,purpose: String,_guard: Callable) -> Dictionary:
		var context: Variant=JSON.parse_string(prompt.substr(prompt.rfind("\n")+1))
		requests.append({"purpose":purpose,"context":context})
		if purpose=="segment_review":
			review_calls+=1
			if review_failure:return {"ok":false,"error":"Controlled review outage."}
			var decisions: Array=[]
			for item in context:decisions.append({"id":item.id,"valid":true,"reason":"Controlled fixture review."})
			if review_calls==cancel_on_review and not guard_lease.is_empty():guard_lease.active=false
			return {"ok":true,"text":JSON.stringify({"decisions":decisions})}
		generation_calls+=1
		var entries: Array=[]
		for index in context.requirements.size():
			var fact: Dictionary=context.requirements[index]
			var entry: Dictionary=load("res://tests/campus/academics/test_fresh_presentation_generation.gd").example(str(fact.id))
			if always_invalid or str(fact.id) in invalid_ids or (first_invalid and index==1):entry.erase("slide")
			if beat_only:entry.erase("narration")
			entries.append(entry)
		first_invalid=false
		if generation_calls==cancel_on_generation and not guard_lease.is_empty():guard_lease.active=false
		var envelope:={"minisegments":entries} if content_only else {"version":1,"session_id":"stale" if stale_session else context.session.session_id,"segment_id":context.segment_id,"source_version":context.source_version,"minisegments":entries}
		return {"ok":true,"text":JSON.stringify(envelope),"request_id":"fixture-"+str(requests.size()),"_api_metadata":{"usage":{"input_tokens":100,"output_tokens":200}},"timing":{"fixture":true}}

static func example(id: String="position") -> Dictionary:
	var scene:={"version":1,"title":"Position along a path","duration":12.,"parameters":{"pace":[.1,0.,1.]},"objects":[
		{"id":"track","type":"path","x":140.,"y":280.,"points":[[0.,0.],[600.,0.]],"color":"#82c8dc"},
		{"id":"moving","type":"circle","radius":16.,"color":"#46dfc1","fill":"#46dfc1","follow":{"path":"track","progress":"t*pace"}},
		{"id":"label","type":"text","x":140.,"y":180.,"width":650.,"font":30.,"text":"Watch the position change","color":"#e2edf4"}]}
	var beats:=[{"id":"show","narration":"This dot moves along the marked path.","stage":0,"reveal_ids":["motion"],"focus_ids":["motion.moving"],"animation_commands":[{"target":"motion","command":{"op":"play"}}]},
		{"id":"change","narration":"We can change its speed and watch its position.","stage":0,"focus_ids":["motion.track"],"animation_commands":[{"target":"motion","command":{"op":"parameter","id":"pace","value":.2}}]}]
	if id=="second":
		beats[0].narration="Compare the object's current position with its earlier position on this track."
		beats[1].narration="Increasing its speed makes the same position change take less time."
	var narration:=" ".join(beats.map(func(beat):return str(beat.narration)))
	return {"id":id,"method":"brief_explanation","purpose":"Observe how position changes as a visible object follows a path.","concept_ids":[id],"depends_on":[],"narration":narration,"slide":{"title":"Where is the moving object?","elements":[{"id":"motion","kind":"animation","stage":0,"scene":scene}],"beats":beats}}

func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func run() -> void:
	var state:={"voice_profile":"keep","lecture_segment_plans":{"old":{}},"lecture_preparation_ready":true}
	var session:=Generation.ensure_session(state,"class-one","source-one")
	check(session.length()==32 and not state.has("lecture_segment_plans") and not state.has("lecture_preparation_ready"),"A new class reused old prepared content.")
	state.lecture_segment_plans={"active":{"id":"keep"}}
	check(Generation.ensure_session(state,"class-one","source-one")==session and state.lecture_segment_plans.has("active"),"Exact-session recovery lost the prepared plan.")
	check(Generation.ensure_session(state,"class-two","source-one")!=session and state.voice_profile=="keep","New sessions or unrelated voice settings were not isolated.")
	session=state.presentation_session_id
	var stage:={"id":"movement","index":0,"title":"Observe positions","source_fingerprint":"source-one","predefined_curriculum":true,"generated_presentation":true,"presentation_session_id":session,"required_fact_ids":["first","second"],"trusted_facts":[{"id":"first","title":"Position","text":"Position says where an object is along a path.","kind":"concept"},{"id":"second","title":"Compare positions","text":"An object's changing position can be compared at different speeds.","kind":"concept","requires":["first"]}],"has_board":true}
	var person:={"id":"mr_bro","name":"Mr Bro","traits":{"teaching_effort":.2,"teaching_competence":.4}}
	var provider:=Provider.new();root.add_child(provider)
	var result:=await Plans.generate_fresh(provider,stage,{},person,"neutral",func():return true)
	check(result.get("ok",false),"Fresh generation/targeted repair failed: "+str(result.get("errors",[])))
	var generations: Array=provider.requests.filter(func(request):return request.purpose=="segment_plan")
	check(generations.size()==2,"A valid/invalid two-concept portion did not use exactly one bounded repair.")
	if generations.size()==2:check(generations[1].context.requirements.size()==1 and generations[1].context.requirements[0].id=="second","Repair regenerated the already accepted concept.")
	if result.get("ok",false):
		Plans.install(state,stage,result.plan)
		check(result.plan.presentation_ready and result.plan.session_id==session,"Installed presentation lacked validated session ownership.")
		check(result.plan.minisegments[0].prepared_slide.origin=="ai_session_presentation","Live preparation selected a reviewed/static fallback.")
		check(result.plan.minisegments[0].id.begins_with("p1_a1_"),"Targeted repair replaced the valid first composition.")
		check(result.generation_requests.size()==3 and result.generation_requests[0].usage.input_tokens==100,"Generation/review usage evidence was lost.")
	provider.always_invalid=true;provider.requests.clear()
	var invalid:=await Plans.generate_fresh(provider,stage,{},person,"neutral",func():return true)
	check(not invalid.get("ok",false) and provider.requests.size()==2 and invalid.get("recovery","")=="retry_failed_portion","Failed generation silently used a fallback or retried without a bound.")
	provider.always_invalid=false;provider.stale_session=true;provider.requests.clear()
	check(not (await Plans.generate_fresh(provider,stage,{},person,"neutral",func():return true)).get("ok",false),"A different session's provider output was accepted.")
	provider.stale_session=false;provider.first_invalid=false;provider.invalid_ids=["second"];provider.requests.clear()
	var recovery_state:={}
	var partial:=await Plans.generate_fresh(provider,stage,recovery_state,person,"neutral",func():return true)
	check(not partial.get("ok",false) and partial.get("retained_minisegments",[]).size()==1,"A failed repair did not retain the already validated concept.")
	check(provider.requests.filter(func(request):return request.purpose=="segment_plan").size()==2,"A repair that made no new progress purchased an unnecessary third request.")
	var rejected_records: Array=partial.get("generation_requests",[])
	check(not rejected_records.is_empty() and rejected_records.back().has("response_preview") and not rejected_records.back().get("validation_errors",[]).is_empty(),"Rejected generated content is not reproducible from the per-attempt diagnostics.")
	provider.invalid_ids=[];provider.requests.clear()
	var recovered:=await Plans.generate_fresh(provider,stage,recovery_state,person,"neutral",func():return true)
	var retry_requests: Array=provider.requests.filter(func(request):return request.purpose=="segment_plan")
	check(recovered.get("ok",false) and retry_requests.size()==1 and retry_requests[0].context.requirements.size()==1 and retry_requests[0].context.requirements[0].id=="second","Explicit retry regenerated an accepted portion instead of only missing work.")
	if recovered.get("ok",false):check(recovered.plan.minisegments[0].id.begins_with("p1_a1_"),"Explicit retry lost the accepted composition identity.")
	# A deadline or an explicit retry can invalidate an in-flight repair after
	# the preceding response already supplied one valid composition.
	var cancellation_lease:={"active":true}
	var cancellation_state:={}
	provider.requests.clear();provider.generation_calls=0
	provider.invalid_ids=["second"];provider.cancel_on_generation=2;provider.guard_lease=cancellation_lease
	var cancelled:=await Plans.generate_fresh(provider,stage,cancellation_state,person,"neutral",func():return bool(cancellation_lease.active))
	check(cancelled.get("cancelled",false) and cancelled.get("generation_requests",[]).size()==2,"Cancelling a repair lost the completed request evidence.")
	var cancelled_portion: Dictionary=cancellation_state.get("lecture_presentation_drafts",{}).get("movement",{}).get("portions",{}).get("0",{})
	check(cancelled_portion.get("retained",[]).size()==1,"Cancelling an in-flight repair discarded its preceding valid composition.")
	provider.requests.clear();provider.invalid_ids=[];provider.cancel_on_generation=0
	cancellation_lease.active=true
	var resumed:=await Plans.generate_fresh(provider,stage,cancellation_state,person,"neutral",func():return bool(cancellation_lease.active))
	var resumed_requests: Array=provider.requests.filter(func(request):return request.purpose=="segment_plan")
	check(resumed.get("ok",false) and resumed_requests.size()==1 and resumed_requests[0].context.requirements.size()==1 and resumed_requests[0].context.requirements[0].id=="second","Resuming cancelled preparation regenerated the retained concept instead of only the missing one.")
	if resumed.get("ok",false):check(resumed.plan.minisegments[0].id.begins_with("p1_a1_"),"Resuming cancelled preparation replaced the retained composition identity.")
	provider.requests.clear();provider.review_calls=0;provider.cancel_on_review=1
	var cancelled_review_state:={}
	var cancelled_review:=await Plans.generate_fresh(provider,stage,cancelled_review_state,person,"neutral",func():return bool(cancellation_lease.active))
	check(cancelled_review.get("cancelled",false) and cancelled_review.get("generation_requests",[]).size()==2,"Cancelling semantic review discarded its completed provider request record.")
	var review_portion: Dictionary=cancelled_review_state.get("lecture_presentation_drafts",{}).get("movement",{}).get("portions",{}).get("0",{})
	check(review_portion.get("retained",[]).size()==2,"Cancelling semantic review discarded the complete structurally validated composition.")
	provider.requests.clear();provider.cancel_on_review=0;cancellation_lease.active=true
	var resumed_review:=await Plans.generate_fresh(provider,stage,cancelled_review_state,person,"neutral",func():return bool(cancellation_lease.active))
	check(resumed_review.get("ok",false) and provider.requests.size()==1 and provider.requests[0].purpose=="segment_review","Resuming cancelled semantic review regenerated the prepared composition.")
	provider.guard_lease={}
	provider.review_failure=true;provider.requests.clear();recovery_state={}
	var review_outage:=await Plans.generate_fresh(provider,stage,recovery_state,person,"neutral",func():return true)
	check(not review_outage.get("ok",false) and provider.requests.size()==2,"Review outage caused unbounded regeneration or accepted unreviewed content.")
	provider.review_failure=false;provider.requests.clear()
	var review_recovery:=await Plans.generate_fresh(provider,stage,recovery_state,person,"neutral",func():return true)
	check(review_recovery.get("ok",false) and provider.requests.size()==1 and provider.requests[0].purpose=="segment_review","Review recovery regenerated a complete composition unnecessarily.")
	provider.content_only=true;provider.beat_only=true;provider.requests.clear()
	var host_owned:=await Plans.generate_fresh(provider,stage,{},person,"neutral",func():return true)
	check(host_owned.get("ok",false) and host_owned.get("plan",{}).get("session_id","")==session,"Content-only JSON with beat-only narration did not acquire current host-owned identity.")
	provider.beat_only=false
	check(not Plans.decode_generated_response("{broken",stage).get("ok",false),"Malformed JSON was accepted.")
	var document_json:=JSON.stringify({"minisegments":[example("first")]})
	check(Plans.decode_generated_response("Here is the requested JSON:\n"+document_json+"\nDone.",stage).get("ok",false),"A complete document surrounded by harmless prose was discarded.")
	check(not Plans.decode_generated_response(document_json+"\n"+document_json,stage).get("ok",false),"Two conflicting JSON documents were silently accepted.")
	var quoted_json:=JSON.stringify({"minisegments":[{"narration":"A literal } and { inside a string; a quote: \"."}]})
	check(Plans.decode_generated_response("JSON:\n"+quoted_json+"\nEnd.",stage).get("ok",false),"Braces and escaped quotes inside strings broke the single-object scanner.")
	var node_stage:=stage.duplicate(true)
	node_stage.trusted_facts=[{"id":"first","title":"Electrical node","text":"Points joined by ideal wire form one node.","kind":"concept"}]
	node_stage.required_fact_ids=["first"]
	var node_prompt:=Plans.prompt(node_stage,{},person,"neutral")
	var node_context: Variant=JSON.parse_string(str(node_prompt.text).substr(str(node_prompt.text).rfind("\n")+1))
	check(node_prompt.ok and node_context is Dictionary and "semantic_roles.wire" in str(node_context.requirements[0].get("visual_requirements","")),"Node prompt omitted the validator's geometry requirements.")
	check(not Plans.decode_generated_response(JSON.stringify({"session_id":"wrong","minisegments":[example()]}),stage).get("ok",false),"Explicit stale identity was accepted.")
	var independent_stage:=stage.duplicate(true)
	independent_stage.trusted_facts[1].requires=[]
	provider.invalid_ids=["first"];provider.requests.clear()
	var independent_state:={}
	var retained_later:=await Plans.generate_fresh(provider,independent_stage,independent_state,person,"neutral",func():return true)
	check(not retained_later.get("ok",false) and retained_later.get("retained_minisegments",[]).size()==1 and retained_later.retained_minisegments[0].concept_ids==["second"],"Rejected first visual discarded unrelated valid second concept.")
	provider.invalid_ids=[];provider.requests.clear()
	var repaired_first:=await Plans.generate_fresh(provider,independent_stage,independent_state,person,"neutral",func():return true)
	check(repaired_first.get("ok",false),"Independent partial recovery failed.")
	# Regression: a real generation failure used stage 0 for the animation,
	# stage 1 for continued narration and stage 2 for the equation, without
	# specifying persistence. The board should infer and reserve its slot.
	var progressive:=example("first")
	progressive.slide.elements.append({"id":"rule","kind":"text","stage":2,"text":"Speed changes position."})
	progressive.slide.beats[1].stage=1
	progressive.slide.beats.append({"id":"rule_beat","stage":2,"narration":"This rule summarizes the relationship.","focus_ids":["motion.moving","rule"],"reveal_ids":["rule"]})
	progressive.narration=" ".join(progressive.slide.beats.map(func(beat):return str(beat.narration)))
	var progressive_compiled:=Slide.build(stage,progressive)
	check(progressive_compiled.get("ok",false),"Omitted persistence or fixed layout rejected a continued visual: "+str(progressive_compiled.get("errors",[])))
	if progressive_compiled.get("ok",false):
		var middle:=Slide.apply_beat(progressive_compiled,1)
		var last:=Slide.apply_beat(progressive_compiled,2)
		check("motion" in middle.visible_ids and "motion" in last.visible_ids and "rule" in last.visible_ids,"Repaired animation disappears during narration")
		check(not last.elements[0].rect.intersects(last.elements[1].rect),"Persistent animation overlaps the later explanation")
	var explicitly_hidden:=progressive.duplicate(true)
	explicitly_hidden.slide.beats[1].hide_ids=["motion"]
	check(not Slide.build(stage,explicitly_hidden).get("ok",false),"Explicitly hidden visual was silently resurrected")
	var explicit_false:=progressive.duplicate(true)
	explicit_false.slide.elements[0].persistent=false
	check(not Slide.build(stage,explicit_false).get("ok",false),"Explicit non-persistence was silently overridden")
	var alias_slide:={"elements":[{"id":"circuit","kind":"animation","scene":{"version":1,"title":"Named component","duration":4,"objects":[{"id":"loadPart","type":"component","component":"resistor","x":480,"y":280,"width":100,"height":40}]}}],"beats":[]}
	var normalized:=Slide.normalize_generated(alias_slide)
	var scene: Dictionary=normalized.elements[0].scene
	check(scene.objects[0].get("symbol","")=="resistor" and not scene.objects[0].has("component") and scene.objects[0].id=="loadPart","Unambiguous component alias or case-sensitive identity was not preserved")
	check(Slide.AnimationDocument.compile(scene).get("ok",false),"Case-sensitive object identity and repaired component alias failed the scene compiler")
	var unsupported:=scene.duplicate(true)
	unsupported.objects[0].component="invented"
	check(not Slide.AnimationDocument.compile(unsupported).get("ok",false),"Unrecognized component field bypassed strict validation")
	var duplicate_json:="{\"minisegments\":[{\"slide\":{\"elements\":[],\"elements\":[]}}]}"
	check(not Plans.decode_generated_response(duplicate_json,stage).get("ok",false),"Repeated elements silently discarded an earlier array")
	check(Plans.decode_generated_response("{\"minisegments\":[{\"slide\":{\"elements\":[]}},{\"slide\":{\"elements\":[]}}]}",stage).get("ok",false),"Independent slide objects incorrectly counted as duplicate JSON keys")
	var item:=example("first")
	var compiled:=Slide.build(stage,item)
	check(compiled.get("ok",false),"Direct visual fixture failed: "+str(compiled.get("errors",[])))
	check(not Slide.build(stage,{"concept_ids":["first"],"narration":item.narration}).get("ok",false),"A missing slide became generic text.")
	var no_beats:=item.duplicate(true);no_beats.slide.erase("beats")
	check(not Slide.build(stage,no_beats).get("ok",false),"A generated presentation without coordinated cues used automatic legacy beats.")
	var wrong:=item.duplicate(true);wrong.narration="A completely different explanation without matching cues."
	check(not Slide.build(stage,wrong).get("ok",false),"Independent narration replaced the planned presentation speech.")
	var writing:=item.duplicate(true);writing.slide.beats[0].teacher_action={"op":"write","target":"motion.label"};writing.slide.beats[0].inspection_ms=3500
	var direct:=Slide.build(stage,writing)
	check(direct.get("ok",false) and direct.beats[0].teacher_action.op=="point" and direct.beats[0].inspection_ms==0,"Prepared content entered slow handwriting or an unexplained pause.")
	var question:=Visuals.decode(JSON.stringify({"speech":item.narration,"action":{"op":"present","slide":item.slide}}))
	check(not question.is_empty() and question.action.op=="present","Supplementary answers cannot use the same coordinated presentation format.")
	var activity:={"phase":"lesson","lecture_segment":0,"presentation_session_id":session}
	compiled.id="clock-test";compiled.segment=0
	check(Visuals.prepare_presentation(activity,compiled,0.),"Speech-clock fixture did not prepare.")
	Visuals.advance(activity,12.,false,true)
	check(activity.presentation_playbacks.motion.clock==0.,"Visuals moved while waiting for synthesized audio.")
	Visuals.apply_presentation_beat(activity,0,12.)
	Visuals.speech_clock(activity,{"serial":1,"part_index":0,"mode":"audio","audible":true,"part_seconds":.25},12.)
	Visuals.advance(activity,14.,false,true)
	check(is_equal_approx(activity.presentation_playbacks.motion.clock,.25),"A wall clock estimate replaced the actual played audio position.")
	var live_reference:=Board.presentation_reference({},activity.lecture_presentation_slide,"motion.moving",14.,activity.presentation_playbacks)
	check(live_reference.rect.get_center().x>compiled.references["motion.moving"].rect.get_center().x,"The instructor's target ignored the actual path-following position.")
	Visuals.speech_clock(activity,{"serial":1,"part_index":0,"mode":"audio","audible":true,"paused":true,"part_seconds":.25},15.)
	Visuals.advance(activity,22.,false,true)
	check(is_equal_approx(activity.presentation_playbacks.motion.clock,.25),"Visuals advanced during an interruption.")
	var checkpoint:=Visuals.presentation_checkpoint(activity)
	activity.presentation_playbacks.motion.command({"op":"parameter","id":"pace","value":.8})
	Visuals.restore_presentation_checkpoint(activity,checkpoint,30.)
	check(is_equal_approx(activity.presentation_playbacks.motion.clock,.25) and activity.lecture_presentation_slide.beat_index==0,"Question restoration lost the exact lecture position.")
	var projection:=Board.visible_slide(activity,0)
	check(projection.animation_states.motion.has("motion_history"),"Multiplayer projection lost measured-motion history.")
	var processing:={}
	var accounted:=Generation.request_record({"ok":true,"measurement":{"usage":{"input":42,"output":8},"usage_source":"provider","cost":1000,"latency_ms":250}},1,1,100)
	check(accounted.usage.input==42 and accounted.usage_source=="provider" and accounted.latency_ms==250 and is_equal_approx(accounted.cost_estimate_usd,.000001),"Production normalized provider usage/cost was discarded.")
	check(Generation.request_record({"ok":true},1,1,100).usage.is_empty(),"Unknown provider usage was fabricated as zero.")
	Runtime.begin_processing(processing,{"segment_plan":true,"curriculum_fact":true,"prepared_slide":compiled},1000)
	check(not processing.has("lecture_processing_until"),"A new lecture acquired an automatic post-minisegment silence.")
	provider.queue_free()
	print("FRESH_PRESENTATION_GENERATION ","PASS" if failures.is_empty() else "FAIL"," (",checks," checks; mocked provider, no live AI claim)")
	quit(0 if failures.is_empty() else 1)
