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
	var next_generation_error: String=""
	var reject_grouped:=false
	var untrusted_fields: bool=false
	var next_review_error: String=""
	var reject_review_ids: Array[String]=[]
	var reject_once:=false
	var scripted_response:=""
	var generation_calls:=0
	var cancel_on_generation:=0
	var review_calls:=0
	var cancel_on_review:=0
	var guard_lease: Dictionary={}
	var oversized_first:=false
	var narration_issue:=false
	var use_vision:=false
	var rendered_requests: Array=[]
	func supports_lecture_frames() -> bool:return use_vision
	func respond_lecture_frames(prompt: String,jpeg: PackedByteArray,timeout: float,limit: int,guard: Callable) -> Dictionary:
		rendered_requests.append({"bytes":jpeg.size(),"fits":Plans._fits_prompt(prompt)})
		return respond_lecture_content(prompt,timeout,limit,"segment_review",guard)
	func respond_lecture_content(prompt: String,_timeout: float,_tokens: int,purpose: String,_guard: Callable) -> Dictionary:
		var context: Variant=JSON.parse_string(prompt.substr(prompt.rfind("\n")+1))
		requests.append({"purpose":purpose,"context":context,"prompt":prompt})
		if purpose=="segment_review":
			review_calls+=1
			if not next_review_error.is_empty():
				var code:=next_review_error;next_review_error=""
				return {"ok":false,"code":code,"error":"Controlled incomplete review."}
			if review_failure:return {"ok":false,"error":"Controlled review outage."}
			var decisions: Array=[]
			for item in context:
				var once: bool=reject_once and str(item.id).ends_with("_m2")
				var rejected: bool=item.id in reject_review_ids or once or narration_issue
				if once:reject_once=false
				decisions.append({"id":item.id,"valid":not rejected,"reason":"The narration incorrectly claims the marker has constant speed." if narration_issue else "Controlled visual mismatch." if rejected else "Controlled fixture review."})
			if review_calls==cancel_on_review and not guard_lease.is_empty():guard_lease.active=false
			return {"ok":true,"text":JSON.stringify({"decisions":decisions})}
		generation_calls+=1
		if not next_generation_error.is_empty():
			var code:=next_generation_error;next_generation_error=""
			return {"ok":false,"code":code,"error":"Controlled incomplete generated document.","partial_text":"{invalid","status":429 if code in ["rate_limit","insufficient_quota"] else 0,"retry_after_ms":250,"retryable":code=="rate_limit"}
		if not scripted_response.is_empty():return {"ok":true,"text":scripted_response}
		var entries: Array=[]
		for index in context.requirements.size():
			var fact: Dictionary=context.requirements[index]
			var entry: Dictionary=load("res://tests/campus/academics/test_fresh_presentation_generation.gd").example(str(fact.id))
			if oversized_first and generation_calls==1:
				entry.slide.beats[0].narration+=" The moving marker's position can be compared with the fixed path.".repeat(7)
				entry.narration=" ".join(entry.slide.beats.map(func(beat):return str(beat.narration)))
			if always_invalid or (reject_grouped and context.requirements.size()>1) or str(fact.id) in invalid_ids or (first_invalid and index==1):entry.erase("slide")
			if beat_only:entry.erase("narration")
			if untrusted_fields:
				entry.merge({"origin":"source_recovery","inserted":true,"prepared_slide":{"ok":true},"completion_requirements":["invented"],"executor":"erase_board","status":"completed","index":999},true)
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

# Exact rejected third composition from the ELM253 W1 report on 8731688.
# Only generated curriculum material is included; no session IDs, personal
# interactions, provider IDs, account data or private diagnostic report.
const LIVE_CURRENT_REPLY = """{"minisegments":[{"method":"explain","purpose":"Explain current as charge passing a point over time, then define one ampere using the same counting section.","concept_ids":["objective:ELM253:1:quantities:concept:current-and-charge-flow","objective:ELM253:1:quantities:concept:ampere"],"slide":{"title":"Current: charge passing a point","layout":"diagram_focus","elements":[{"id":"current_scene","kind":"animation","stage":0,"persistent":true,"scene":{"version":1,"title":"Charge moving around a closed conducting path","duration":8,"loop":true,"parameters":{"rate":[0.12,0.04,0.3]},"objects":[{"id":"wire","type":"path","points":[[170,180],[790,180],[790,390],[170,390],[170,180]],"stroke":12,"color":"#64D8FF","fill":"none"},{"id":"counting_point","type":"line","x":470,"y":155,"width":5,"height":260,"stroke":5,"color":"#FFCF56"},{"id":"charge_packets","type":"particles","points":[[170,180],[790,180],[790,390],[170,390],[170,180]],"count":8,"motion":"flow","rate":0.12,"carrier":"packet","closed":false,"color":"#FF78B4"},{"id":"wire_label","type":"text","x":245,"y":410,"text":"closed conducting path","font":22,"color":"#FFFFFF"},{"id":"point_label","type":"text","x":480,"y":125,"text":"counting section","font":20,"color":"#FFCF56"},{"id":"packet_label","type":"text","x":585,"y":215,"text":"illustrative charge packets","font":18,"color":"#FFB7D7"}]}},{"id":"current_equation","kind":"equation","stage":0,"text":"I = ΔQ/Δt","persistent":true},{"id":"ampere_equation","kind":"equation","stage":0,"text":"1 A = 1 C/s","persistent":true}],"semantic_roles":{"wire":"current_scene.object.wire","counting_point":"current_scene.object.counting_point"},"beats":[{"id":"b1","narration":"Look at the closed wire path, bro. Those pink markers are just illustrative packets of charge, moving around the path. The yellow line is our counting section: current tells us how much charge crosses that point in a given time. It is a rate, not the speed of one electron. The source supplies energy to the circuit, while charge circulates through the conducting path.","stage":0,"focus_ids":["current_scene.object.wire","current_scene.object.counting_point","current_scene.object.charge_packets"],"reveal_ids":["current_scene"],"animation_commands":[{"target":"current_scene","command":{"op":"play"}}]},{"id":"b2","narration":"We write that rate as I equals change in charge divided by change in time: ΔQ over Δt. Q is charge in coulombs, C; t is time in seconds, s; and I is current in amperes, A. One ampere means one coulomb crosses the counting point each second, so one A equals one C per s. That formula gives average current over the stated time interval, dude.","stage":0,"focus_ids":["current_scene.object.counting_point","current_equation","ampere_equation"],"reveal_ids":["current_equation","ampere_equation"]}]}}]}"""

func verify_live_contract(person: Dictionary) -> void:
	var envelope: Dictionary=JSON.parse_string(LIVE_CURRENT_REPLY)
	var original: Dictionary=envelope.minisegments[0]
	var current_id: String=original.concept_ids[0]
	var ampere_id: String=original.concept_ids[1]
	var stage:={"id":"live-current-replay","index":0,"title":"Current and charge flow","source_fingerprint":"live-current-fixture","predefined_curriculum":true,"generated_presentation":true,"presentation_session_id":"live-current-replay-session","required_fact_ids":[current_id,ampere_id],"trusted_facts":[{"id":current_id,"title":"Current and charge flow","kind":"concept","text":"Imagine drawing a line across a wire and counting how much charge crosses it each second. That rate is current, not the speed of an individual electron. A closed conducting path allows charge to circulate, and a source supplies energy.","requires":["objective:ELM253:1:quantities:concept:charge"]},{"id":ampere_id,"title":"Ampere","kind":"concept","text":"One ampere means one coulomb passes a point each second. The relation I = ΔQ/Δt is an average current over the stated interval, with I in amperes, Q in coulombs and t in seconds.","requires":[current_id,"objective:ELM253:1:quantities:concept:charge"]}],"has_board":true}
	var existing:={"lecture_taught_facts":{"objective:ELM253:1:quantities:concept:charge":true}}
	var raw_scene: Dictionary=original.slide.elements[0].scene
	check(not Slide.AnimationDocument.compile(raw_scene).ok,"Raw report fixture must reproduce invalid fill syntax.")
	var normalized:=Slide.normalize_generated(original.slide)
	check(normalized.elements[0].scene.objects[0].fill=="00000000" and normalized.semantic_roles.wire=="current_scene.wire","No-fill and exact reference aliases were not normalized.")
	check(normalized.beats[0].focus_ids==["current_scene.wire","current_scene.counting_point","current_scene.charge_packets"],"Canonical subobject references lost their target.")
	check(original.slide.elements[0].scene.objects[0].fill=="none","Normalization mutated the original provider response.")
	check(normalized==Slide.normalize_generated(normalized),"Generated normalization is not idempotent.")
	var replay:=Provider.new()
	root.add_child(replay)
	replay.scripted_response=LIVE_CURRENT_REPLY
	var repaired:=await Plans.generate_fresh(replay,stage,existing,person,"neutral",func():return true)
	check(repaired.get("ok",false),"The recorded live response still fails the production preparation path: "+str(repaired.get("errors",[])))
	check(replay.generation_calls==1,"Harmless aliases required another composition request.")
	if repaired.get("ok",false):
		check(repaired.plan.required_concepts==stage.required_fact_ids and repaired.plan.origin=="ai","Live replay changed required concepts or used non-AI fallback.")
	var omitted:=original.duplicate(true)
	omitted.slide.beats[0].erase("animation_commands")
	var automatic:=Slide.normalize_generated(omitted.slide)
	check(automatic.beats[0].get("animation_commands",[])==[{"target":"current_scene","command":{"op":"play"}}],"Moving scene without a play directive was not started on reveal.")
	omitted.slide=automatic
	omitted.narration=" ".join(automatic.beats.map(func(beat):return Plans.SpeechText.presentation_text(Plans.SpeechMathText.display(beat.narration))))
	var presentation:=Slide.build(stage,omitted)
	check(presentation.get("ok",false),"Automatic playback broke the actual presentation: "+str(presentation.get("errors",[])))
	if presentation.get("ok",false):
		var activity: Dictionary={}
		check(Visuals.prepare_presentation(activity,presentation,0.),"Recorded moving scene did not prepare.")
		check(not activity.presentation_playbacks.current_scene.playing,"Auto-play started before narration.")
		check(Visuals.apply_presentation_beat(activity,0,0.) and activity.presentation_playbacks.current_scene.playing,"First audible beat did not start the prepared animation.")
	var paused: Dictionary=original.slide.duplicate(true)
	paused.beats[0].animation_commands=[{"target":"current_scene","command":{"op":"pause"}}]
	check(Slide.normalize_generated(paused).beats[0].animation_commands==paused.beats[0].animation_commands,"Explicit pause was overridden.")
	var wrong:=original.duplicate(true)
	wrong.slide.semantic_roles.wire="current_scene.object.missing"
	wrong.narration=omitted.narration
	check(not Slide.build(stage,wrong).ok,"Unknown object alias was invented.")
	var stationary:=omitted.duplicate(true)
	stationary.slide.elements[0].scene.objects.remove_at(2)
	stationary.slide.beats[0].focus_ids.erase("current_scene.charge_packets")
	check(not Slide.build(stage,stationary).ok,"Static charge was accepted as actual motion.")
	var style: Dictionary=original.slide.duplicate(true)
	style.elements[0].scene.objects[0].stroke="#64D8FF"
	style.elements[0].scene.objects[0].width=10
	var styled:=Slide.normalize_generated(style)
	check(styled.elements[0].scene.objects[0].stroke==10 and Slide.AnimationDocument.compile(styled.elements[0].scene).ok,"Observed SVG-style stroke/color alias did not compile.")
	style.elements[0].scene.objects[0].color="#FF8184"
	check(not Slide.AnimationDocument.compile(Slide.normalize_generated(style).elements[0].scene).ok,"Conflicting ink colors were silently overwritten.")
	# A dark border on a bright solid node is visible, but dark standalone
	# text or a dark outline around a dark/transparent fill must still fail.
	var contrast_scene:={"version":1,"title":"Visible filled node","duration":2,"objects":[{"id":"node","type":"circle","x":480,"y":270,"radius":25,"fill":"#FACC15","color":"#111827"}]}
	check(Slide.AnimationDocument.quality_report(contrast_scene).ok,"Visible filled node was rejected for its dark outline.")
	contrast_scene.objects[0].fill="#111827"
	check(not Slide.AnimationDocument.quality_report(contrast_scene).ok,"Low-contrast invisible shape bypassed visual validation.")
	contrast_scene.objects[0].fill="#FACC15"
	contrast_scene.objects.append({"id":"label","type":"text","x":200,"y":350,"width":400,"font":24,"text":"Node label","color":"#111827"})
	check(not Slide.AnimationDocument.quality_report(contrast_scene).ok,"Low-contrast standalone label bypassed visual validation.")
	check(float(normalized.elements[0].scene.objects[3].width)>120.,"Omitted label width still clips the actual generated text.")
	var preview: Dictionary={}
	var full: String="a".repeat(16543)
	Plans._capture_reply_preview(preview,full)
	check(preview.response_preview==full and not preview.response_preview_truncated,"Recorded 16.5K response would still be truncated.")
	replay.queue_free()

# Replays the actual rejected teaching entries from the later f052807 report.
# No user conversation, API credentials or session metadata is included.
const LIVE_ROUTE_ENTRY = """{"method":"explain","purpose":"Connect charge moving through a wire to current, then define one ampere as a measured rate of charge flow.","concept_ids":["objective:ELM253:1:quantities:concept:current-and-charge-flow","objective:ELM253:1:quantities:concept:ampere"],"slide":{"title":"Current: charge passing a point","layout":"diagram_focus","elements":[{"id":"path","kind":"diagram","stage":0,"persistent":true,"command":{"circuit":{"terminals":["A","B"],"branches":[{"parts":[{"kind":"battery","label":"source"}]},{"parts":[{"kind":"resistor","label":"load"}],"current":"I","reverse":false}]}}},{"id":"flow","kind":"animation","stage":0,"persistent":true,"scene":{"version":1,"title":"Charge crossing a wire section","duration":6,"loop":true,"parameters":{},"objects":[{"id":"wire","type":"line","x":170,"y":300,"width":620,"height":0,"color":"#82c8dc","stroke":8},{"id":"counting_point","type":"line","x":480,"y":258,"width":0,"height":84,"color":"#ffc671","stroke":4},{"id":"packets","type":"particles","x":170,"y":300,"width":620,"height":0,"color":"#46dfc1","count":6,"motion":"flow","rate":0.2,"carrier":"packet"},{"id":"caption","type":"text","x":480,"y":220,"text":"Illustrative charge packets","font":22,"color":"#e2edf4"}],"measurements":[]}},{"id":"rate","kind":"equation","stage":0,"persistent":true,"text":"I = ΔQ/Δt     1 A = 1 C/s"},{"id":"units","kind":"text","stage":0,"persistent":true,"text":"Q: charge (C)   t: time (s)   I: current (A)"}],"semantic_roles":{"wire":"flow.wire","counting_point":"flow.counting_point"},"beats":[{"id":"b1","narration":"Start with the wire, dude. That bright line marks one spot across it; the little packets are just an illustration of charge moving past.","stage":0,"focus_ids":["flow.wire","flow.counting_point","flow.packets","flow.caption"],"reveal_ids":["flow"]},{"id":"b2","narration":"Current is how much charge crosses that spot over time. It’s a rate—not how fast one electron is zipping along. Charge can circulate around a closed conducting path, while the source supplies energy to the circuit.","stage":0,"focus_ids":["flow.packets","flow.counting_point","path"],"reveal_ids":["path"]},{"id":"b3","narration":"Here’s the relationship: average current, I, equals the change in charge, ΔQ, divided by the time interval, Δt. Q is measured in coulombs, C; time in seconds, s; and current in amperes, A. One ampere means one coulomb passes the point each second: 1 A equals 1 C/s. Simple rate, bro.","stage":0,"focus_ids":["rate","units","flow.counting_point"],"reveal_ids":["rate","units"]}]}}"""
const LIVE_PROCEDURE_ENTRY = """{"method":"brief_explanation","purpose":"Explain a safe, ordered measurement routine before energizing a circuit.","concept_ids":["objective:ELM253:1:meters:concept:safe-measurement-sequence"],"slide":{"title":"Safe measurement sequence","layout":"auto","elements":[{"id":"ssteps","kind":"text","stage":0,"text":"1 Predict quantity and range\\n2 Isolate power before changing leads\\n3 Reduce variable output to zero\\n4 Select mode and connection\\n5 Energize the intended circuit"}],"beats":[{"id":"s1","narration":"Before you touch the leads, predict what quantity you're measuring and what range you need. Then isolate power before changing leads, and reduce any variable output to zero.","stage":0,"focus_ids":["ssteps"],"reveal_ids":["ssteps"]},{"id":"s2","narration":"Next choose the suitable meter mode and make the right connection—voltmeter across, ammeter in series. Only then energize the intended circuit. Same way you don't crank gym gear blindly: set it up first, then go.","stage":0,"focus_ids":["ssteps"],"reveal_ids":[]}]}}"""

func verify_semantic_tools(person: Dictionary) -> void:
	var entry: Dictionary=JSON.parse_string(LIVE_ROUTE_ENTRY)
	var original: Dictionary=entry.slide
	var current_id: String=entry.concept_ids[0]
	var ampere_id: String=entry.concept_ids[1]
	var stage:={"id":"route-replay","index":0,"title":"Current and charge flow","source_fingerprint":"route-replay-source","predefined_curriculum":true,"generated_presentation":true,"presentation_session_id":"route-replay-session","required_fact_ids":[current_id,ampere_id],"trusted_facts":[{"id":current_id,"title":"Current and charge flow","kind":"concept","text":"Imagine drawing a line across a wire and counting how much charge crosses it each second. That rate is current, not the speed of an individual electron. A closed conducting path allows charge to circulate, and a source supplies energy."},{"id":ampere_id,"title":"Ampere","kind":"concept","text":"One ampere means one coulomb passes a point each second. The relation I = ΔQ/Δt is an average current over the stated interval, with I in amperes, Q in coulombs and t in seconds.","requires":[current_id]}],"has_board":true}
	check(not Slide.AnimationDocument.compile(original.elements[1].scene).ok,"Original particle path failure did not reproduce.")
	var normalized:=Slide.normalize_generated(original)
	check(normalized.elements[1].scene.objects[2].points==[[0.,0.],[620.,0.]],"The reported particle strip did not inherit the matching wire path.")
	check(not original.elements[1].scene.objects[2].has("points"),"Normalization mutated the original report fixture.")
	check(normalized==Slide.normalize_generated(normalized),"Semantic expansion must be idempotent.")
	var replay:=Provider.new();root.add_child(replay)
	replay.scripted_response=JSON.stringify({"minisegments":[entry]})
	var repaired:=await Plans.generate_fresh(replay,stage,{},person,"neutral",func():return true)
	check(repaired.get("ok",false),"Actual report route still fails: "+str(repaired.get("errors",[])))
	check(replay.generation_calls==1,"Local route compilation required another generation request.")
	var simple: Dictionary=entry.duplicate(true)
	simple.slide.elements[1]={"id":"flow","kind":"flow","stage":0,"persistent":true,"flow":{"axis":"horizontal","motion":"flow","carrier":"packet","count":6,"rate":.2,"caption":"Illustrative charge packets"}}
	simple.narration=" ".join(simple.slide.beats.map(func(beat):return Plans.SpeechText.presentation_text(Plans.SpeechMathText.display(beat.narration))))
	var compiled:=Slide.build(stage,simple)
	check(compiled.ok,"High-level path-flow authoring did not compile: "+str(compiled.get("errors",[])))
	if compiled.ok:
		var activity: Dictionary={}
		check(Visuals.prepare_presentation(activity,compiled,0.),"Semantic flow failed runtime preparation.")
		var player: RefCounted=activity.presentation_playbacks.get("flow")
		if player!=null:
			var start: Vector2=player.particle_samples(player.objects.packets)[0].position
			check(not player.playing and player.clock==0.,"Semantic flow ran before audible narration.")
			check(Visuals.apply_presentation_beat(activity,0,0.),"Semantic flow beat could not start.")
			player.advance(.25)
			var finish: Vector2=player.particle_samples(player.objects.packets)[0].position
			check(finish.x>start.x and is_equal_approx(finish.y,start.y),"Compiled charge particles did not move along their wire.")
	var conflict: Dictionary=original.duplicate(true)
	var route_scene: Dictionary=conflict.elements[1].scene
	var other: Dictionary=route_scene.objects[0].duplicate(true)
	other.id="other_wire";route_scene.objects.append(other)
	check(not Slide.AnimationDocument.compile(Slide.normalize_generated(conflict).elements[1].scene).ok,"Ambiguous particle path was silently invented.")
	route_scene.objects[2].route="wire"
	check(Slide.AnimationDocument.compile(Slide.normalize_generated(conflict).elements[1].scene).ok,"Explicit route should disambiguate two lines.")
	route_scene.objects[2].route="missing"
	check(not Slide.AnimationDocument.compile(Slide.normalize_generated(conflict).elements[1].scene).ok,"Unknown route was silently accepted.")
	var mismatch: Dictionary=original.duplicate(true)
	mismatch.elements[1].scene.objects[2].x=200
	check(not Slide.AnimationDocument.compile(Slide.normalize_generated(mismatch).elements[1].scene).ok,"Nonmatching particle geometry was attached to a random wire.")
	var procedure: Dictionary=JSON.parse_string(LIVE_PROCEDURE_ENTRY)
	var safety_id: String=procedure.concept_ids[0]
	var safety_stage: Dictionary=stage.duplicate(true)
	safety_stage.id="procedure-replay"
	safety_stage.required_fact_ids=[safety_id]
	safety_stage.trusted_facts=[{"id":safety_id,"title":"Safe measurement sequence","kind":"concept","text":"Predict the quantity and range, isolate power before changing leads and reduce variable output to zero. Select a suitable mode and connection before energizing the intended circuit."}]
	replay.generation_calls=0
	replay.scripted_response=JSON.stringify({"minisegments":[procedure]})
	var safety:=await Plans.generate_fresh(replay,safety_stage,{},person,"neutral",func():return true)
	check(safety.get("ok",false),"Actual ordered safety procedure was rejected: "+str(safety.get("errors",[])))
	check(replay.generation_calls==1,"Ordered safety procedure consumed another generation request.")
	if safety.get("ok",false):
		Plans.install({},safety_stage,safety.plan)
		var prepared: Dictionary=safety.plan.minisegments[0].prepared_slide
		check(prepared.ok and prepared.references.has("ssteps.step_3") and prepared.references.has("ssteps.step_5"),"Prepared procedure does not contain real step references.")
		var labels: Array=prepared.elements[0].scene.objects.filter(func(object):return object.type=="text").map(func(object):return object.text)
		check(labels==["1. Predict quantity and range","2. Isolate power before changing leads","3. Reduce variable output to zero","4. Select mode and connection","5. Energize the intended circuit"],"Procedure changed or omitted the supplied safety steps.")
	var authored: Dictionary=procedure.duplicate(true)
	authored.slide.elements[0]={"id":"ssteps","kind":"procedure","stage":0,"steps":["Predict quantity and range","Isolate power before changing leads","Reduce variable output to zero","Select mode and connection","Energize the intended circuit"]}
	authored.slide.beats[0].focus_ids=["ssteps.step_1","ssteps.step_2","ssteps.step_3"]
	authored.slide.beats[1].focus_ids=["ssteps.step_4","ssteps.step_5"]
	authored.narration=" ".join(authored.slide.beats.map(func(beat):return Plans.SpeechText.presentation_text(Plans.SpeechMathText.display(beat.narration))))
	check(Slide.build(safety_stage,authored).ok,"Explicit semantic procedure did not compile.")
	authored.slide.elements[0].steps=[" ".repeat(70),"Next"]
	check(not Slide.build(safety_stage,authored).ok,"Invalid high-level procedure silently lost its labels.")
	replay.queue_free()

func verify_malformed_presentations(stage: Dictionary) -> void:
	for mode in range(10):
		var invalid: Dictionary=example("first")
		match mode:
			0:invalid.slide.elements[0].stage={}
			1:invalid.slide.beats[0].animation_commands=[false]
			2:invalid.slide.claims=12
			3:invalid.slide.elements[0].refs=null
			4:invalid.slide.beats[0].focus_ids=[{}]
			5:invalid.slide.beats[0].narration={}
			6:invalid.slide.beats[0].teacher_action=[]
			7:invalid.slide.elements[0].scene.objects=[false]
			8:invalid.slide.beats[0].stage=null
			9:invalid.slide.beats[0].inspection_ms={}
		var rejected: Dictionary=Slide.build(stage,invalid)
		check(not rejected.get("ok",false) and not rejected.get("errors",[]).is_empty(),"Malformed presentation case %d did not produce normal repair feedback."%mode)

func verify_preparation_queue() -> void:
	var stages: Array=[]
	for i in 6:stages.append({"id":"segment_"+str(i),"predefined_curriculum":true,"required_fact_ids":["fact_"+str(i)]})
	var presentation:={"stages":stages,"curriculum_source":{"source_version":"source"}}
	var state:={"presentation_session_id":"session","lecture_segment_plans":{"1":{"segment_id":"segment_1","source_version":"source","session_id":"session","presentation_ready":true,"validation":{"semantic":"reviewed"}}},"lecture_preparation_failures":{"0":{"recovery":"retry_failed_portion"}}}
	check(Plans.preparation_candidates(presentation,state,[2])==[3],"A failed content segment prevented the next independent request.")
	state.lecture_preparation_failures["2"]={"recovery":"retry_failed_portion"}
	check(Plans.preparation_candidates(presentation,state,[])==[3,4],"Two content failures stopped the remaining segments or exceeded concurrency.")
	state.lecture_preparation_failures["2"].provider_unavailable=true
	check(Plans.preparation_candidates(presentation,state,[]).is_empty(),"Provider outage continued launching paid work.")
	state.lecture_preparation_failures.clear()
	check(Plans.preparation_candidates(presentation,state,[])==[0,2],"Explicit retry did not select only missing work.")
	state.preparation_failed=true
	check(Plans.preparation_candidates(presentation,state,[]).is_empty(),"Terminal preparation resumed without explicit retry.")

func run() -> void:
	verify_preparation_queue()
	var state:={"voice_profile":"keep","lecture_segment_plans":{"old":{}},"lecture_preparation_ready":true}
	var session:=Generation.ensure_session(state,"class-one","source-one")
	check(session.length()==32 and not state.has("lecture_segment_plans") and not state.has("lecture_preparation_ready"),"A new class reused old prepared content.")
	state.lecture_segment_plans={"active":{"id":"keep"}}
	check(Generation.ensure_session(state,"class-one","source-one")==session and state.lecture_segment_plans.has("active"),"Exact-session recovery lost the prepared plan.")
	check(Generation.ensure_session(state,"class-two","source-one")!=session and state.voice_profile=="keep","New sessions or unrelated voice settings were not isolated.")
	session=state.presentation_session_id
	var stage:={"id":"movement","index":0,"title":"Observe positions","source_fingerprint":"source-one","predefined_curriculum":true,"generated_presentation":true,"presentation_session_id":session,"required_fact_ids":["first","second"],"trusted_facts":[{"id":"first","title":"Position","text":"Position says where an object is along a path.","kind":"concept"},{"id":"second","title":"Compare positions","text":"An object's changing position can be compared at different speeds.","kind":"concept","requires":["first"]}],"has_board":true}
	var person:={"id":"mr_bro","name":"Mr Bro","traits":{"teaching_effort":.2,"teaching_competence":.4}}
	await verify_animation_length_modes(person)
	verify_malformed_presentations(stage)
	await verify_live_contract(person)
	await verify_semantic_tools(person)
	# The actual Responses decoder emits output_token_limit for a truncated
	# answer, not a transport outage. A bounded repair must reach validation.
	var repair_provider:=Provider.new();root.add_child(repair_provider)
	repair_provider.first_invalid=false
	for code in ["output_token_limit","response_text_size","response_size","response_empty_text"]:
		repair_provider.requests.clear()
		repair_provider.next_generation_error=code
		var repaired:=await Plans.generate_fresh(repair_provider,stage,{},person,"neutral",func():return true)
		check(repaired.get("ok",false) and repair_provider.requests.filter(func(request):return request.purpose=="segment_plan").size()==2,code+": content error blocked lecture preparation instead of bounded repair.")
		repair_provider.requests.clear()
		repair_provider.next_review_error=code
		var reviewed:=await Plans.generate_fresh(repair_provider,stage,{},person,"neutral",func():return true)
		check(reviewed.get("ok",false) and repair_provider.requests.filter(func(request):return request.purpose=="segment_plan").size()==1 and repair_provider.requests.filter(func(request):return request.purpose=="segment_review").size()==2,code+": incomplete review regenerated instruction or blocked preparation.")
	repair_provider.queue_free()
	# Reliability mode must keep the normal AI path, recover temporary
	# rate limits, preserve approved facts and fall back only to exact source.
	var resilience:=Provider.new();root.add_child(resilience)
	resilience.first_invalid=false
	resilience.untrusted_fields=true
	var healthy: Dictionary=await Plans.generate_resilient(resilience,stage,{},person,"neutral",func():return true,{})
	check(healthy.get("ok",false) and healthy.plan.origin=="ai" and healthy.plan.validation.semantic=="reviewed","Healthy fresh generation unexpectedly used local reference material.")
	if healthy.get("ok",false):
		for item: Dictionary in healthy.plan.minisegments:
			check(not item.has("inserted") and not item.has("prepared_slide") and not item.has("origin") and item.executor=="explain" and item.status=="planned" and item.completion_requirements==item.concept_ids,"Provider overrode host-owned execution metadata.")
	resilience.untrusted_fields=false
	resilience.requests.clear()
	resilience.next_generation_error="rate_limit"
	var transient:=await Plans.generate_resilient(resilience,stage,{},person,"neutral",func():return true,{})
	check(transient.get("ok",false) and transient.plan.origin=="ai" and transient.get("generation_requests",[]).size()>=3,"Transient rate rejection did not recover through fresh generation.")
	resilience.requests.clear()
	resilience.invalid_ids=["second"]
	var emergency_state: Dictionary={}
	var emergency:=await Plans.generate_resilient(resilience,stage,emergency_state,person,"neutral",func():return true,{})
	check(emergency.get("ok",false),"Persistent rejected visual prevented authoritative recovery.")
	if emergency.get("ok",false):
		Plans.install(emergency_state,stage,emergency.plan)
		check(emergency.plan.presentation_ready and Plans.prepared_for_session(emergency.plan,stage,stage.source_fingerprint,stage.presentation_session_id),"The recovered plan was not admissible in its exact session.")
		check(emergency.plan.validation.get("source_recovered_ids",[])==["second"] and emergency.plan.validation.get("reviewed_ai_ids",[])==["first"],"Recovery discarded reviewed content or mislabeled unreviewed output.")
		for entry: Dictionary in emergency.plan.minisegments:
			if entry.get("origin","")=="source_recovery":
				check(entry.narration==stage.trusted_facts[1].text and entry.prepared_slide.narration==entry.narration and entry.prepared_slide.get("source_recovery",false),"Reference recovery changed the authoritative material.")
		check(not Plans.prepared_for_session(emergency.plan,stage,stage.source_fingerprint,"another-session"),"Recovered presentation leaked across sessions.")
		var rejected_plan: Dictionary=emergency.plan.duplicate(true)
		rejected_plan.minisegments=[]
		Plans.install(emergency_state,stage,rejected_plan)
		check(not rejected_plan.get("presentation_ready",true) and is_same(Plans.current(emergency_state,stage),emergency.plan),"A broken final installation displaced a valid plan.")
		check(not Plans.prepared_for_session(rejected_plan,stage,stage.source_fingerprint,stage.presentation_session_id),"A plan missing all mandatory instruction counted as prepared.")
	# In the old recovery loop the first failed concept blocked its healthy
	# dependent. The host must reserve the verified prerequisite for source
	# delivery and continue generating the dependent rather than lose both.
	resilience.requests.clear()
	resilience.invalid_ids=["first"]
	var first_failure_state: Dictionary={}
	var isolated: Dictionary=await Plans.generate_resilient(resilience,stage,first_failure_state,person,"neutral",func():return true,{})
	check(isolated.get("ok",false),"A failed prerequisite blocked whole-segment recovery.")
	if isolated.get("ok",false):
		Plans.install(first_failure_state,stage,isolated.plan)
		check(isolated.plan.get("presentation_ready",false) and isolated.plan.validation.get("source_recovered_ids",[])==["first"] and isolated.plan.validation.get("reviewed_ai_ids",[])==["second"],"One rejected prerequisite caused unnecessary fallback of a valid dependent.")
		check(not first_failure_state.has("lecture_taught_facts"),"Simulated recovery prerequisites leaked into actual delivery receipts.")
	var later_requests: Array=resilience.requests.filter(func(request):return request.purpose=="segment_plan" and request.context.requirements.size()==1 and request.context.requirements[0].id=="second")
	check(not later_requests.is_empty(),"Compact recovery never attempted the healthy dependent.")
	resilience.invalid_ids=[]
	resilience.next_generation_error="insufficient_quota"
	var blocked: Dictionary={}
	var denied:=await Plans.generate_resilient(resilience,stage,{},person,"neutral",func():return true,blocked)
	check(denied.get("ok",false) and blocked.get("provider_blocked",false) and denied.plan.validation.source_recovered_ids==["first","second"],"Quota exhaustion did not switch to bounded authoritative recovery.")
	resilience.requests.clear()
	var no_requests:=await Plans.generate_resilient(resilience,stage,{},person,"neutral",func():return true,blocked)
	check(no_requests.get("ok",false) and resilience.requests.is_empty(),"A blocked provider was retried for the next segment.")
	resilience.requests.clear()
	var expired_stage: Dictionary=stage.duplicate(true)
	expired_stage.generation_deadline_ms=Time.get_ticks_msec()+100
	var deadline_policy: Dictionary={}
	var deadline_result: Dictionary=await Plans.generate_resilient(resilience,expired_stage,{},person,"neutral",func():return true,deadline_policy)
	check(deadline_result.get("ok",false) and resilience.requests.is_empty() and not deadline_policy.get("provider_blocked",false),"A short local deadline bought new requests or disabled the provider.")
	check(Plans._request_timeout({"generation_deadline_ms":Time.get_ticks_msec()+30000},90.,6000)<25.,"Provider timeout ignored its remaining segment budget.")
	resilience.queue_free()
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
	check(not invalid.get("ok",false) and provider.requests.size()==3 and invalid.get("recovery","")=="retry_failed_portion","Failed generation used a fallback or exceeded the grouped plus one failed focused request bound.")
	provider.always_invalid=false;provider.reject_grouped=true;provider.requests.clear()
	var focused:=await Plans.generate_fresh(provider,stage,{},person,"neutral",func():return true)
	var focused_requests: Array=provider.requests.filter(func(request):return request.purpose=="segment_plan")
	check(focused.get("ok",false) and focused_requests.size()==4,"Grouped rejection did not recover through bounded individual concept generation.")
	if focused_requests.size()==4:
		check(focused_requests[2].context.requirements.size()==1 and focused_requests[2].context.requirements[0].id=="first" and focused_requests[3].context.requirements.size()==1 and focused_requests[3].context.requirements[0].id=="second","Focused repair regenerated accepted work or skipped a prerequisite.")
	provider.reject_grouped=false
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
	check(review_outage.get("provider_unavailable",false),"A provider review outage was not propagated to the preparation scheduler.")
	provider.requests.clear();provider.reject_once=true
	var semantic_repair:=await Plans.generate_fresh(provider,stage,{},person,"neutral",func():return true)
	check(semantic_repair.get("ok",false),"A semantic rejection was not repaired in isolation: "+str(semantic_repair.get("errors",[])))
	var semantic_generations: Array=provider.requests.filter(func(request):return request.purpose=="segment_plan")
	check(semantic_generations.size()==2 and semantic_generations[1].context.requirements.size()==1 and semantic_generations[1].context.requirements[0].id=="second","A rejected semantic item regenerated accepted teaching.")
	var semantic_reviews: Array=provider.requests.filter(func(request):return request.purpose=="segment_review")
	check(semantic_reviews.size()==2 and semantic_reviews[0].context.size()==2 and semantic_reviews[1].context.size()==1 and semantic_reviews[1].context[0].id.begins_with("p1_a2_"),"Semantic repair purchased another review of unchanged approved teaching.")
	# A different session or different authored candidate must not inherit
	# an approval even when it happens to use the same minisegment ID.
	if semantic_repair.get("ok",false):
		var proof: Dictionary={}
		var reviewed_plan: Dictionary=semantic_repair.plan.duplicate(true)
		provider.requests.clear()
		check((await Plans.review(provider,stage,reviewed_plan,func():return true,proof)).ok,"Approval fixture did not review.")
		check(proof.size()==2,"Approval evidence is incomplete.")
		provider.requests.clear()
		check((await Plans.review(provider,stage,reviewed_plan,func():return true,proof)).ok and provider.requests.is_empty(),"Exact same reviewed composition was billed twice.")
		reviewed_plan.minisegments[0].narration+=" An extra sentence."
		check((await Plans.review(provider,stage,reviewed_plan,func():return true,proof)).ok and provider.requests.size()==1 and provider.requests[0].context.size()==1,"Changed narration reused an old reviewer approval.")
		var another_session: Dictionary=stage.duplicate(true)
		another_session.presentation_session_id="different-session"
		provider.requests.clear()
		check((await Plans.review(provider,another_session,reviewed_plan,func():return true,proof)).ok and provider.requests.size()==1 and provider.requests[0].context.size()==2,"A fresh class inherited another class's review approvals.")
	var rejected_review: Array=semantic_repair.get("generation_requests",[]).filter(func(record):return record.get("response_preview_kind","")=="rejected_review_composition")
	check(rejected_review.size()==1 and not rejected_review[0].get("validation_errors",[]).is_empty(),"Semantic rejection did not retain replayable evidence.")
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

func verify_animation_length_modes(person: Dictionary) -> void:
	var session_state: Dictionary={}
	Generation.ensure_session(session_state,"length-class","length-source")
	check(Generation.animation_length(session_state,"standard")=="standard","Lecture did not use the configured animation length.")
	check(Generation.animation_length(session_state,"brief")=="standard","Changing settings halfway through preparation changed the active lecture length.")
	Generation.ensure_session(session_state,"next-length-class","length-source")
	check(Generation.animation_length(session_state,"brief")=="brief","A new lecture did not pick up the newly selected length.")
	var stage: Dictionary={"id":"length-fixture","index":0,"title":"Position","source_fingerprint":"length-source","predefined_curriculum":true,"generated_presentation":true,"presentation_session_id":session_state.presentation_session_id,"animation_length_mode":"brief","required_fact_ids":["position"],"trusted_facts":[{"id":"position","title":"Position","text":"Position says where an object is along a path.","kind":"concept"}],"has_board":true}
	var provider:=Provider.new();root.add_child(provider)
	provider.first_invalid=false;provider.oversized_first=true
	var result:=await Plans.generate_fresh(provider,stage,{},person,"neutral",func():return true)
	check(result.get("ok",false),"An overlong animation did not recover with a short complete explanation: "+str(result.get("errors",[])))
	check(provider.generation_calls==2 and provider.review_calls==1,"Overlong animation should be repaired locally before buying semantic review.")
	check(provider.requests[0].context.animation_length_mode=="brief" and provider.requests[1].context.animation_length_mode=="brief","Length preference was lost on generation retry.")
	check(provider.requests[0].context.requirements[0].text==stage.trusted_facts[0].text,"Length targeting truncated trusted curriculum material.")
	var review_input: Dictionary=provider.requests.back().context[0]
	check(not review_input.has("narration") and not review_input.slide.beats.is_empty(),"Lecture review paid for duplicate narration or lost the beat-to-narration mapping.")
	if result.get("ok",false):
		check(result.plan.animation_length_mode=="brief","Prepared plan did not retain its length provenance.")
		Plans.install({},stage,result.plan)
		check(Plans.prepared_for_session(result.plan,stage,str(stage.source_fingerprint),str(stage.presentation_session_id)),"A ready plan was not reusable at its selected length.")
		var changed:=stage.duplicate(true);changed.animation_length_mode="detailed"
		check(not Plans.prepared_for_session(result.plan,changed,str(stage.source_fingerprint),str(stage.presentation_session_id)),"A prepared plan was reused under a different length contract.")
	# Multiple concise minisegments may exceed one animation's budget in sum.
	var items: Array=[]
	var many:=stage.duplicate(true);many.required_fact_ids=[];many.trusted_facts=[]
	for index in 4:
		var id:="position"+str(index)
		many.required_fact_ids.append(id)
		many.trusted_facts.append({"id":id,"title":"Position","text":"Position says where an object is along a path.","kind":"concept"})
		var entry:=example(id)
		entry.slide.beats[0].narration="For case %d, the bright dot moves along the marked path."%(index+1)
		entry.narration=" ".join(entry.slide.beats.map(func(beat):return str(beat.narration)))
		items.append(entry)
	var envelope:={"version":1,"session_id":many.presentation_session_id,"source_version":many.source_fingerprint,"segment_id":many.id,"minisegments":items}
	check(Plans.validate(JSON.stringify(envelope),many,{},Plans.MAX_ASSEMBLED_CHARS,true).get("ok",false),"A per-animation length target incorrectly capped the entire curriculum segment.")
	if DisplayServer.get_name()!="headless":
		provider.requests.clear();provider.oversized_first=false;provider.use_vision=true
		var rendered:=await Plans.generate_fresh(provider,stage,{},person,"neutral",func():return true)
		check(rendered.get("ok",false) and provider.rendered_requests.size()==1,"Lecture animation review did not send actual renderer frames.")
		if not provider.rendered_requests.is_empty():check(provider.rendered_requests[0].bytes<=262144 and provider.rendered_requests[0].fits,"Lecture frames or frame map exceeded actual provider transport limits.")
		provider.use_vision=false
	check(Plans._narration_revision_required({"reason":"The narration incorrectly says current is the electron's speed."}),"Older narration-only rejection was sent to futile geometry repair.")
	check(not Plans._narration_revision_required({"reason":"The narration mentions electrons but the dots are invisible."}),"Missing dots were misclassified as a reason to change spoken words.")
	check(not Plans._narration_revision_required({"problem_type":"visual","reason":"The narration is inaccurate because a visual label is wrong."}),"Explicit visual rejection was overridden by wording heuristics.")
	var world:=stage.duplicate(true)
	var exact:=example("position")
	world.animation_world_text=exact.narration
	world.source_kind="generated_explanation"
	world.animation_world_story_context={"count":1,"shared_model":{"assumption":"illustrative marker"}}
	world.narration_word_budget=55
	world.trusted_facts[0].text=exact.narration
	provider.requests.clear();provider.generation_calls=0;provider.review_calls=0
	provider.oversized_first=false;provider.narration_issue=true
	var rejected:=await Plans.generate_fresh(provider,world,{},person,"neutral",func():return true)
	check(not rejected.get("ok",false) and not rejected.get("narration_needs_revision",{}).is_empty(),"Generated narration rejection without a proposed replacement did not request targeted text correction.")
	check(provider.generation_calls==1 and provider.review_calls==1,"Narration-only error consumed repeated visual authoring/review requests.")
	check("This single scene is the complete requested animation" in provider.requests[0].prompt and "This single scene is the complete requested animation" in provider.requests[1].prompt,"A one-scene animation incorrectly received the multi-scene coverage exemption.")
	check(provider.requests[1].context[0].narration_word_budget==55,"Generated narration reviewer did not receive the remaining scene word budget.")
	provider.queue_free()
