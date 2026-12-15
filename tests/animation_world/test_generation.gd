extends SceneTree
const Document=preload("res://scripts/procedural_animation/document.gd")
## Actual HostOpenAI HTTP transport with authored model responses. No live AI.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Repair=preload("res://scripts/campus/academics/animation_world_repair.gd")
const Storyboard=preload("res://scripts/campus/academics/animation_world_storyboard.gd")
const SCRIPT:="A small marker moves along a straight path. Its position changes as time passes, and the line helps us compare two positions."
const AC_SCRIPT:="In AC, voltage can reverse polarity and current can reverse direction. On a graph of current against time, the positive and negative portions indicate opposite current directions. One instantaneous reading describes only that moment, not the whole cycle."
const TOPIC_SCRIPT:="The little dragon moves along a rising path. Its wings push air down, and the upward force helps support its weight."
var failures: Array[String]=[]
var checks:=0
var fixture:=""

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func requests() -> Array:
	var http:=HTTPRequest.new();root.add_child(http)
	http.timeout=5.
	if http.request(fixture+"/fixture/requests",["Authorization: Bearer sk-test-12345678901234567890"])!=OK:
		check(false,"Request-log transport starts");http.queue_free();return []
	var response: Array=await http.request_completed
	http.queue_free()
	if response[1]!=200:check(false,"Request-log transport succeeds");return []
	return JSON.parse_string(response[3].get_string_from_utf8()).requests

func run() -> void:
	create_timer(110.).timeout.connect(func():push_error("Animation generation test timed out");quit(1))
	fixture="http://127.0.0.1:%s/v1"%OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")
	var client:=Client.new();root.add_child(client)
	check(client.set_local_test_endpoint(fixture),"Client accepts isolated loopback endpoint")
	check(client.set_session_key("sk-test-12345678901234567890"),"Client accepts fake test credential")
	check(client.configure("gpt-5.4-mini",64,"low",true)==OK,"Text configuration is accepted")
	check((await client.verify_class_connection()).get("ok",false) and client.ready_for_class(),"Actual provider connection verifies")
	var initial: int=(await requests()).size()
	for invalid in [["","segment"],["   ","segment"],["x".repeat(4001),"segment"],["orbit","invalid"],["orbit","segment"]]:
		var failed: Dictionary=await Generation.generate(client,invalid[0],invalid[1])
		check(not failed.ok and failed.minisegments.is_empty() and not str(failed.error).is_empty(),"Invalid input rejected with actionable error: "+str(invalid[1]))
	check((await requests()).size()==initial,"Invalid input sends no provider request")
	var progress: Array=[]
	var result: Dictionary=await Generation.generate(client,SCRIPT,"segment",Callable(),func(message,details):progress.append({"message":message,"details":details}))
	check(result.ok,"Entered narration compiles through production pipeline: "+str(result.get("error",result.get("errors",[]))))
	if not result.ok: print("GENERATION_FAILURE_DETAILS ",JSON.stringify(result.diagnostics.get("requests",[]).map(func(row):return {"purpose":row.purpose,"ok":row.get("ok"),"error":row.get("error"),"code":row.get("code"),"response_text":row.get("response_text","").left(300)})))
	if result.ok:
		check(result.narration==SCRIPT and result.minisegments.size()==1,"Exact entered narration preserved in one instructional segment")
		var document: Dictionary=result.minisegments[0].slide_document
		check(document.ok and document.narration==SCRIPT and document.beats.size()==2,"Slide and audio share exact beat narration")
		check(document.presentation_parts==["A small marker moves along a straight path.","Its position changes as time passes, and the line helps us compare two positions."],"Speech parts respect actual beat boundaries")
		check(result.diagnostics.status=="ready" and not result.diagnostics.persistent_presentation_cache,"Ready report records fresh generation")
		check(result.diagnostics.requests.map(func(row):return row.purpose)==["segment_plan","segment_review"],"Production composer and independent review both executed")
		var layers: Dictionary=result.diagnostics.validation.layers
		check(layers.document.status=="passed" and layers.mathematical_physical.status=="passed" and layers.layout_readability.status=="passed" and layers.choreography.status=="passed","Accepted candidate retains independent deterministic layer evidence")
		check(layers.rendered_visual.status=="unavailable" and layers.narration_playback.status=="pending","Headless text review and unprepared audio are not reported as completed visual/speech checks")
		check(progress.any(func(row):return row.details.get("phase","")=="compile"),"Progress exposes actual compile phase")
		check(not "sk-test-" in JSON.stringify(result.diagnostics),"Provider credential excluded from captured prompts/results")
	var repeated: Dictionary=await Generation.generate(client,SCRIPT)
	check(repeated.ok and result.run_id!=repeated.run_id,"Repeated Submit owns a new fresh session")
	check(repeated.diagnostics.requests.size()==2,"Repeated Submit executes composer and reviewer again")
	var whitespace:="  A small marker moves along a straight path.\n\nIts position changes as time passes, and the line helps us compare two positions.  "
	var normalized: Dictionary=await Generation.generate(client,whitespace)
	check(normalized.ok and normalized.get("narration","")==SCRIPT,"Only harmless whitespace normalized before exact narration lock")
	var arbitrary: Dictionary=await Generation.generate(client,"Animate a dragon flying and explain how its wings help it rise.","topic")
	check(arbitrary.ok and arbitrary.get("narration","")==TOPIC_SCRIPT,"Topic input generates an explanation outside course subjects")
	check(arbitrary.diagnostics.requests.map(func(row):return row.purpose)==["teaching_content","segment_plan","segment_review"],"Topic explanation precedes the same production pipeline")
	check(arbitrary.diagnostics.source_kind=="generated_explanation","Report distinguishes generated explanation from supplied narration")
	check(arbitrary.diagnostics.requests.any(func(row):return row.purpose=="segment_review" and "animation_world_request" in row.prompt and "wings help it rise" in row.prompt),"Independent reviewer retains the original requested action")
	var ac: Dictionary=await Generation.generate(client,AC_SCRIPT)
	check(ac.ok and ac.get("narration","")==AC_SCRIPT,"User's complete AC example survives actual generation and compilation: "+str(ac.get("errors",[])))
	check(ac.get("minisegments",[]).size()==1 and ac.minisegments[0].slide_document.beats.size()==3,"AC example has three synchronized sentence beats")
	var malformed_topic: Dictionary=await Generation.generate(client,"AW_TOPIC_MALFORMED a fictional story","topic")
	check(not malformed_topic.ok and malformed_topic.diagnostics.requests.size()==2,"Invalid topic explanation is retried only within explicit bound")
	check(malformed_topic.diagnostics.get("failure_code","")=="explanation_invalid_fields" and malformed_topic.diagnostics.get("explanation_attempts",[]).size()==2,"Failed explanation records both validation attempts and a specific failure code")
	var recovered_plan: Dictionary=await Generation.generate(client,"AW_BAD_COORDINATED_PLAN","topic",Callable(),Callable(),{"animation_length_mode":"standard"})
	check(recovered_plan.ok and recovered_plan.get("narration","")==TOPIC_SCRIPT and recovered_plan.get("minisegments",[]).size()==2,"Valid narration survives rejected coordinated plan and independently rebuilt storyboard")
	check(recovered_plan.diagnostics.get("generation_strategy","")=="staged_storyboard" and recovered_plan.diagnostics.has("explanation_plan_recovery"),"Report identifies independent storyboard recovery rather than approving the invalid plan")
	check(recovered_plan.diagnostics.requests.map(func(row):return row.purpose)==["teaching_content","teaching_content","segment_plan","segment_review","segment_plan","segment_review","segment_review"],"Recovery reuses narration, composes both scenes, and independently reviews the assembled coverage")
	check(recovered_plan.diagnostics.get("explanation_attempts",[]).size()==1,"Valid narration does not incur a redundant explanation request")
	for marker in ["AW_REWRITE","AW_MALFORMED","AW_REVIEW_REJECT","AW_PROVIDER_FAIL"]:
		var failed: Dictionary=await Generation.generate(client,marker+". "+SCRIPT)
		check(not failed.ok and failed.minisegments.is_empty(),marker+" cannot enter playback or silently use source fallback")
		check(failed.diagnostics.status==("preview_ready" if marker=="AW_REVIEW_REJECT" else "failed") and not str(failed.get("error","")).is_empty(),marker+" retains its rejection status and explanation")
		check(bool(failed.get("playable_preview",false))==(marker=="AW_REVIEW_REJECT"),marker+" only permits a safely compiled preview for renderable exact narration")
		if failed.get("playable_preview",false):
			check(failed.preview_items.size()==1 and failed.preview_items[0].slide_document.ok and failed.preview_items[0].preview_only and failed.preview_items[0].completion_requirements.is_empty(),"Rejected draft is renderable, clearly marked, and earns no lecture credit")
			check(JSON.parse_string(failed.diagnostics.preview_source_json) is Dictionary,"Single rejected preview records its replayable slide source")
			check("Injected semantic mismatch" in str(failed.errors[0]) and failed.diagnostics.scene_ledger[0].status=="semantically_rejected","Rejected repair retains selected candidate's original reviewer reason and semantic status")
			check(failed.preview_items[0].candidate_id==failed.diagnostics.scene_ledger[0].selected_validation.candidate_id,"Preview identity matches its selected validation evidence")
		check(failed.diagnostics.requests.size()<=8,marker+" requests stay bounded")
		check(not "sk-secretfixture" in JSON.stringify(failed.diagnostics),marker+" report redacts injected secret text")
		if marker=="AW_REWRITE":check(not failed.diagnostics.requests.any(func(row):return row.purpose=="segment_review"),"Changed narration fails structural validation before semantic approval")
	var transient_plan: Dictionary=await Generation.generate(client,"AW_TRANSIENT_PLAN. "+SCRIPT)
	check(transient_plan.ok and transient_plan.diagnostics.requests.map(func(row):return row.purpose)==["segment_plan","segment_plan","segment_review"],"Transient composition failure retries only the original request")
	check(transient_plan.diagnostics.get("transient_retries",0)==1,"Composition retry recorded")
	var transient_review: Dictionary=await Generation.generate(client,"AW_TRANSIENT_REVIEW. "+SCRIPT)
	check(transient_review.ok and transient_review.diagnostics.requests.map(func(row):return row.purpose)==["segment_plan","segment_review","segment_review"],"Transient review failure preserves accepted composition")
	var persistent: Dictionary=await Generation.generate(client,"AW_PERSISTENT_TRANSIENT. "+SCRIPT)
	check(not persistent.ok and persistent.diagnostics.requests.size()==2,"Repeated transient provider failure stops after one retry of the same request")
	var retry_lease: Dictionary={"active":true}
	var retry_cancel: Dictionary=await Generation.generate(client,"AW_RETRY_CANCEL. "+SCRIPT,"segment",func():return retry_lease.active,func(_message,details):
		if details.get("phase")=="transient_retry":create_timer(.12).timeout.connect(func():retry_lease.active=false))
	check(retry_cancel.get("cancelled",false) and retry_cancel.diagnostics.requests.size()==1,"Cancel during backoff prevents another provider request")
	# Replay the user's two exact rejected drafts with no private request metadata.
	var tides: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/tides_recorded.json"))
	var first: Dictionary=tides.drafts[0].minisegments[0].duplicate(true)
	var original: Dictionary=first.duplicate(true)
	var repair_context: Dictionary={"animation_world_text":str(tides.get("input","")),"validation_feedback":["Correct the named property."]}
	var oversized_prompt: String="Repeated classroom instructions. ".repeat(560)+"\n"+JSON.stringify(repair_context)
	var compact_prompt:=Repair.repair_prompt(oversized_prompt,original)
	var compact_context: Variant=JSON.parse_string(compact_prompt.substr(compact_prompt.rfind("\n")+1))
	check(compact_prompt!=oversized_prompt and compact_prompt.length()<=23000 and JSON.stringify(compact_prompt).length()<=22000,"Large repair uses bounded compact prompt instead of regenerating")
	check(compact_context is Dictionary and compact_context.get("rejected_draft")==original and compact_context.get("validation_feedback")==repair_context.validation_feedback,"Compact repair preserves exact rejected draft and feedback")
	var large_draft:=original.duplicate(true)
	var large_objects: Array=large_draft.slide.elements[0].scene.objects
	for index in 65:
		var points: Array=[]
		for j in 40:points.append([float(j)*11.234567,float(j)*5.876543])
		large_objects.append({"id":"extra"+str(index),"type":"path","points":points})
	var large_context: Dictionary={"animation_world_text":str(tides.get("input","")),"validation_feedback":["Fix earth.color without changing other objects."]}
	var large_prompt: String="Compose the animation.\n"+JSON.stringify(large_context)
	var excerpt_prompt:=Repair.repair_prompt(large_prompt,large_draft)
	var excerpt: Variant=JSON.parse_string(excerpt_prompt.substr(excerpt_prompt.rfind("\n")+1))
	check(excerpt_prompt!=large_prompt and excerpt_prompt.length()<=23000 and JSON.stringify(excerpt_prompt).length()<=22000,"Oversized scene gets a bounded targeted repair")
	check(excerpt is Dictionary and excerpt.has("draft_fingerprint") and not excerpt.get("rejected_draft_excerpt",[]).is_empty(),"Targeted excerpt keeps draft identity and relevant object")
	var color_draft:=original.duplicate(true)
	color_draft.slide.elements[0].scene.objects[0].color=" #82c8dc "
	var color_repairs:=Repair.local_formatting(color_draft)
	check(color_draft.slide.elements[0].scene.objects[0].color=="#82c8dc" and color_repairs.any(func(note):return "hex color" in note),"Local color whitespace repair is deterministic")
	var local_repairs:=Repair.local_formatting(first)
	check(local_repairs.size()>=3,"All three undersized labels and actual clipping from the captured tides failure are repaired locally")
	var original_objects: Array=original.slide.elements[0].scene.objects
	var repaired_objects: Array=first.slide.elements[0].scene.objects
	for i in original_objects.size():
		var expected: Dictionary=original_objects[i].duplicate(true)
		if expected.get("type")=="text":
			for key in ["font","width","x","y"]:
				if repaired_objects[i].has(key):expected[key]=repaired_objects[i][key]
		check(expected==repaired_objects[i],"Formatting repair preserves geometry, content and all unrelated fields: "+str(expected.id))
	var font_progress: Array=[]
	var fixed_font: Dictionary=await Generation.generate(client,"AW_LOCAL_FONT. "+SCRIPT,"segment",Callable(),func(message,details):font_progress.append(details))
	check(fixed_font.ok and fixed_font.diagnostics.requests.size()==2,"Small font issue is corrected without an extra composition request")
	check(font_progress.any(func(row):return row.get("phase")=="local_repair"),"Actual local correction is reported")
	var stroke_alias: Dictionary=await Generation.generate(client,"AW_STROKE_ALIAS. "+SCRIPT)
	check(stroke_alias.ok and stroke_alias.diagnostics.requests.map(func(row):return row.purpose)==["segment_plan","segment_review"],"Quoted thickness and nonconflicting SVG ink are repaired locally without another generation request: "+str(stroke_alias.get("errors",[])))
	check(stroke_alias.diagnostics.requests[0].get("local_repairs",[]).any(func(note):return "stroke_width_literal" in note) and stroke_alias.diagnostics.requests[0].get("local_repairs",[]).any(func(note):return "stroke_ink_alias" in note),"Local style normalization is captured in diagnostics")
	var graph_alias: Dictionary=await Generation.generate(client,"AW_GRAPH_ALIASES. "+SCRIPT)
	check(graph_alias.ok and graph_alias.diagnostics.requests.map(func(row):return row.purpose)==["segment_plan","segment_review"],"Redundant arrowhead, moving cursor shorthand and nested graph focus all recover before another API request: "+str(graph_alias.get("errors",[])))
	if graph_alias.ok:
		var alias_objects: Dictionary={}
		for object in graph_alias.minisegments[0].slide_document.elements[0].scene.objects:alias_objects[object.id]=object
		check(alias_objects.wave.bindings.cursor=="clampf(t/12,0,1)" and alias_objects.direction.type=="arrow","HTTP integration retains motion and native arrow type")
		check(graph_alias.diagnostics.requests[0].get("local_repairs",[]).any(func(note):return "cursor_formula_alias" in note),"Cursor normalization is logged")
	var stroke_conflict: Dictionary=await Generation.generate(client,"AW_STROKE_CONFLICT. "+SCRIPT)
	check(stroke_conflict.ok and stroke_conflict.diagnostics.requests.map(func(row):return row.purpose)==["segment_plan","segment_plan","segment_review"],"Conflicting stroke ink receives one correctly scoped numeric patch and independent review: "+str(stroke_conflict.get("errors",[])))
	if stroke_conflict.ok:
		var track: Dictionary=stroke_conflict.minisegments[0].slide.elements[0].scene.objects[0]
		check(track.stroke==4 and track.color=="#82c8dc" and stroke_conflict.narration=="AW_STROKE_CONFLICT. "+SCRIPT,"Targeted stroke repair preserves the canonical color, geometry and exact narration")
		check(stroke_conflict.diagnostics.requests[1].get("targeted_patch",false),"Numeric-field repair is an applied patch, not a regenerated scene")
	var repair_progress: Array=[]
	var fixed_review: Dictionary=await Generation.generate(client,"AW_REVIEW_REPAIR. "+SCRIPT,"segment",Callable(),func(message,details):repair_progress.append(details))
	check(fixed_review.ok,"Structural failure followed by semantic failure receives a separate repair opportunity: "+str(fixed_review.get("errors",[])))
	check(fixed_review.diagnostics.requests.map(func(row):return row.purpose)==["segment_plan","segment_plan","segment_review","segment_plan","segment_review"],"Independent bounded repair budgets use the expected request sequence")
	check(repair_progress.any(func(row):return row.get("phase")=="structure_validation" and not row.get("ok",true)) and repair_progress.any(func(row):return row.get("phase")=="review_validation" and not row.get("ok",true)),"Progress publishes real structural and semantic rejection reasons")
	check(fixed_review.diagnostics.requests.any(func(row):return row.get("targeted_patch",false)),"Successful repair is an object patch, not full regeneration")
	if fixed_review.ok:
		check(fixed_review.narration=="AW_REVIEW_REPAIR. "+SCRIPT,"Targeted repair preserves exact narration")
	var tides_progress: Array=[]
	var replayed: Dictionary=await Generation.generate(client,str(tides.input),"topic",Callable(),func(message,details):tides_progress.append(details),{"animation_length_mode":"standard"})
	check(tides_progress.any(func(row):return row.get("phase") in ["structure_validation","review_validation","storyboard_audit"] and not row.get("ok",true)),"Captured tides scenario exposes a real validation rejection")
	check(replayed.diagnostics.requests.filter(func(row):return row.purpose=="segment_plan").size()>=3,"Captured scenario proceeds beyond the old two-composition ceiling")
	check(replayed.diagnostics.requests.size()<=10,"Captured scenario remains bounded")
	var bad: Dictionary=Repair.apply_patch(original,[{"op":"replace_object","element":"tides","id":"unknown","value":{"id":"unknown"}}])
	check(bad.is_empty(),"Patch cannot replace an unknown object")
	var beat: Dictionary=original.slide.beats[0].duplicate(true)
	beat.narration="Invented narration."
	check(Repair.apply_patch(original,[{"op":"replace_beat","id":"b1","value":beat}]).is_empty(),"Patch cannot rewrite narration")
	check(Repair.apply_patch(original,[{"op":"update_beat","id":"b1","set":{"narration":"Changed text"}}]).is_empty(),"Partial cue patch cannot rewrite narration")
	check(Repair.apply_patch(original,[{"op":"update_beat","id":"b1","unset":["narration"]}]).is_empty(),"Partial cue patch cannot erase narration")
	var cue_patch:=Repair.apply_patch(original,[{"op":"update_beat","id":"b1","set":{"inspection_ms":300}}])
	check(not cue_patch.is_empty() and cue_patch.slide.beats[0].narration==original.slide.beats[0].narration and cue_patch.slide.elements==original.slide.elements,"Cue-only patch preserves narration and geometry")
	var replace_object: Dictionary=original_objects[2].duplicate(true)
	replace_object.color="#e2edf4"
	var patched: Dictionary=Repair.apply_patch(original,[{"op":"replace_object","element":"tides","id":"earth","value":replace_object}])
	check(not patched.is_empty() and patched.slide.elements[0].scene.objects[0]==original_objects[0] and patched.slide.beats==original.slide.beats,"Targeted patch leaves unrelated objects and narration intact")
	var catalyst: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/catalyst_recorded.json"))
	var audited:=Storyboard.audit(catalyst.slide)
	check(not audited.ok and audited.samples[0].max_visible_labels==7,"Actual weak catalyst draft is no longer accepted as a readable visual story")
	check(audited.errors.any(func(error):return "same visual focus" in str(error)),"Detect repeated static composition across narration beats")
	var catalyst_run: Dictionary=await Generation.generate(client,str(catalyst.input),"topic")
	check(not catalyst_run.ok and catalyst_run.get("playable_preview",false),"Weak but renderable live-report fixture plays only as unvalidated preview")
	check(catalyst_run.diagnostics.requests.any(func(row):return row.purpose=="segment_plan" and "animation_world_request" in row.prompt and "reactant dots crossing two" in row.prompt),"Actual original animation request is retained alongside spoken explanation")
	check(catalyst_run.diagnostics.storyboard_audits.size()>0,"Readability sampling evidence captured in report")
	var timed: Dictionary=await Generation.generate(client,"AW_STORYBOARD. "+SCRIPT)
	check(timed.ok and timed.minisegments[0].slide_document.beats[0].has("animation_windows"),"Validated beat windows survive production compilation")
	if timed.ok:
		var invalid_window: Dictionary=timed.minisegments[0].slide.duplicate(true)
		invalid_window.beats[0].animation_windows={"motion":[0,999]}
		check(not Storyboard.window_errors(invalid_window).is_empty(),"Out-of-range scene timing cannot enter validated playback")
		check(Storyboard.window_errors(timed.minisegments[0].slide).is_empty(),"Valid forward windows accepted")
	var lease:={"active":false}
	var before: int=(await requests()).size()
	var canceled: Dictionary=await Generation.generate(client,SCRIPT,"segment",func():return lease.active)
	check(canceled.get("cancelled",false) and (await requests()).size()==before,"Canceled lease before start sends no request")
	lease.active=true
	create_timer(.12).timeout.connect(func():lease.active=false)
	var start:=Time.get_ticks_msec()
	var delayed: Dictionary=await Generation.generate(client,"AW_DELAY. "+SCRIPT,"segment",func():return lease.active)
	check(delayed.get("cancelled",false) and delayed.minisegments.is_empty(),"Canceled real in-flight request cannot produce stale playback")
	check(Time.get_ticks_msec()-start<3000,"Canceled HTTP returns promptly")
	var after_cancel: Dictionary=await Generation.generate(client,SCRIPT)
	check(after_cancel.ok and after_cancel.run_id!=delayed.run_id,"Fresh run succeeds after canceled HTTP and ignores old result")
	var clean: Dictionary=Generation.safe_diagnostics({"headers":{"Authorization":"Bearer fakeprivate12345678"},"api_key":"sk-fake1234567890123","note":"key sk-proj-secret123456789 and password=fixture-secret","nested":[{"access_token":"private","error":"Bearer fixturetoken123456789"}],"pcm":PackedByteArray([1,2,3]),"useful":{"phase":"compile","count":2}})
	var serialized:=JSON.stringify(clean)
	check(not clean.has("headers") and not clean.has("api_key") and not clean.has("pcm"),"Unsafe report fields omitted recursively")
	check(not "secret123456" in serialized and not "fixture-secret" in serialized and not "fixturetoken" in serialized and not "private" in serialized,"Inline secrets redacted in nested errors")
	check(clean.useful=={"phase":"compile","count":2},"Safe diagnostics retain useful technical evidence")
	check(not Generation.decode_explanation('{"title":"a","narration":"A valid long explanation.","narration":"A duplicate value."}').ok,"Duplicate explanation JSON keys rejected")
	var recovery_document: Dictionary={"title":"Marker","narration":SCRIPT,"learning_plan":[]}
	var recovery_decoded:=Generation.decode_explanation(JSON.stringify(recovery_document))
	check(recovery_decoded.ok and recovery_decoded.narration==SCRIPT and recovery_decoded.has("learning_plan_error") and not recovery_decoded.has("learning_plan"),"Invalid plan type is discarded without rewriting valid narration")
	var first_line: String="The marker moves along the track."
	var second_line: String="The marker moves back along the track."
	var dependencies: Dictionary={"shared_visuals":"Same track","scenes":[{"narration":first_line,"goal":"First movement"},{"narration":second_line,"goal":"Second movement","dependencies":["scene_01"]}]}
	var canonical:=Generation.decode_story_plan(JSON.stringify(dependencies),first_line+" "+second_line)
	check(not canonical.is_empty() and canonical.scenes[1].dependencies==["scene_1"],"Numerically valid dependency IDs canonicalize to actual ledger IDs")
	# Exact representation mismatch from the live AC explanation: notes
	# arrived as an array rather than the planner's preferred string.
	dependencies.shared_visuals=["Closed loop with source terminals and a current-limiting part","Electron dots and a conventional current arrow on the top wire","Signed current sine wave with a moving marker synchronized to the circuit"]
	dependencies.shared_model={"assumptions":["Sinusoidal source and a purely resistive loop, so voltage and current cross zero together."]}
	var array_plan:=Generation.decode_story_plan(JSON.stringify(dependencies),first_line+" "+second_line)
	check(not array_plan.is_empty() and array_plan.shared_visuals=="\n".join(dependencies.shared_visuals) and array_plan.shared_model==dependencies.shared_model,"Live list-shaped shared visuals normalize without losing the model or narration")
	dependencies.shared_visuals=["Valid note",42]
	check(Generation.decode_story_plan(JSON.stringify(dependencies),first_line+" "+second_line).is_empty(),"Non-string visual notes remain invalid")
	dependencies.shared_visuals=["x".repeat(1001)]
	check(Generation.decode_story_plan(JSON.stringify(dependencies),first_line+" "+second_line).is_empty(),"Normalization does not bypass shared visual size limits")
	dependencies.shared_visuals="Same track"
	dependencies.scenes[1].dependencies=["scene_2"]
	check(Generation.decode_story_plan(JSON.stringify(dependencies),first_line+" "+second_line).is_empty(),"Self and forward dependencies still fail closed")
	var marker_scene: Dictionary={"version":2,"title":"Graph cursor motion","duration":8.,"objects":[{"id":"wave","type":"graph","x":80,"y":110,"width":760,"height":320,"function":"cos(u)","x_min":0,"x_max":8,"y_min":-2,"y_max":2,"marker":{"guide":true},"bindings":{"cursor":"t"}}]}
	var marker_spec: Dictionary={"elements":[{"id":"motion","kind":"animation","scene":marker_scene}],"beats":[{"stage":0,"reveal_ids":["motion"],"animation_windows":{"motion":[0.,8.]}}]}
	check(Storyboard.audit(marker_spec).ok,"Graph cursor motion is recognized without changing the whole graph or layout")
	marker_scene.objects[0].erase("bindings")
	check(not Storyboard.audit(marker_spec).ok,"A static cursor does not count as changing explanatory geometry")
	var collision_scene: Dictionary={"version":2,"title":"Moving current direction","duration":8.,"objects":[{"id":"direction","type":"arrow","x":100,"y":240,"width":150,"height":0,"stroke":18,"bindings":{"x":"100+90*t"}},{"id":"direction_label","type":"text","text":"Current direction","font":24,"width":240,"x":450,"y":250}]}
	var collision_spec: Dictionary={"elements":[{"id":"moving","kind":"animation","scene":collision_scene}],"beats":[]}
	var collision_audit:=Storyboard.audit(collision_spec)
	check(not collision_audit.ok and not collision_audit.samples.is_empty() and collision_audit.samples[0].sampled_arrow_label_overlaps.any(func(pair):return "direction" in str(pair) and "direction_label" in str(pair)),"Moving arrow crossing a label only in intermediate frames is rejected")
	collision_scene.objects[1].y=180
	check(Storyboard.audit(collision_spec).ok,"Moving label out of full arrow path resolves collision")
	collision_scene.objects[0].erase("bindings")
	collision_scene.objects[0].width=600
	collision_scene.objects[0].height=200
	collision_scene.objects[1].x=150
	collision_scene.objects[1].y=420
	check(Storyboard.audit(collision_spec).ok,"Diagonal arrow bounding box is not mistaken for actual arrow ink")
	var keyframe_scene: Dictionary={"version":2,"title":"Moving label","duration":8.,"objects":[{"id":"body","type":"circle","x":450,"y":250,"radius":25},{"id":"label","type":"text","text":"Moving label","x":300,"y":250,"width":200,"font":24,"tracks":{"x":[[0.,300.],[.17,950.],[.35,300.],[8.,300.]]}}]}
	var keyframe_quality:=Document.quality_report(keyframe_scene)
	check(not keyframe_quality.ok and keyframe_quality.issues.any(func(issue):return issue.field=="label" and "Moving label clips" in issue.message),"Moving label clipping at a brief authored keyframe is rejected")
	keyframe_scene.objects[1].tracks.x[1][1]=650.
	check(Document.quality_report(keyframe_scene).ok,"Moving labels staying within the safe canvas pass")
	var stage:=Generation.stage_for_text(AC_SCRIPT,"test-session")
	check(stage.animation_world_text==AC_SCRIPT and stage.required_fact_ids==["animation_world_text"] and not stage.has("course"),"User AC example retains full text without curriculum substitution")
	var staged_first: String="The moving marker follows a straight track from the left side of the screen towards the right side, so its position changes while the track stays still. The fixed track is a reference that makes it possible to see how far the marker has moved, even when the marker itself is moving slowly. We can compare the marker with the starting point to see that its position has changed."
	var staged_second: String="The marker continues to move along the same track instead of jumping to a new track, so we can compare its new position with the earlier position. A longer distance from the starting point means that the marker is farther along the track, not that the track itself has become longer. Watch the marker and the track together to understand the relationship."
	var staged_script: String=staged_first+" "+staged_second
	check(staged_script.length()>=Generation.STAGED_NARRATION_CHARS,"Fixture exercises the staged route")
	var staged: Dictionary=await Generation.generate(client,staged_script)
	check(staged.ok and staged.minisegments.size()==2 and staged.narration==staged_script,"Long exact narration composes into two independently approved scenes")
	check(staged.diagnostics.get("generation_strategy")=="staged_storyboard" and staged.diagnostics.get("reused_scene_count",0)==1,"Later scene reuses a validated scene in the same session")
	if staged.ok:
		check(staged.minisegments[0].slide.elements[0].scene.objects[2].text=="Watch the position change" and staged.minisegments[1].slide.elements[0].scene.objects[2].text=="Observe the next movement","Reuse patch does not mutate previously approved geometry")
	var staged_failure: Dictionary=await Generation.generate(client,staged_first+" AW_PROVIDER_FAIL. "+staged_second)
	check(not staged_failure.ok and staged_failure.get("partial_preview",false) and staged_failure.get("preview_items",[]).size()==1,"Failed later scene retains approved prefix as an explicitly partial preview")
	if staged_failure.get("partial_preview",false):
		var recorded: Variant=JSON.parse_string(staged_failure.diagnostics.preview_source_json)
		check(recorded is Array and recorded.size()==staged_failure.preview_items.size(),"Partial preview records retained scene sources")
	check(Generation.decode_story_plan(JSON.stringify({"shared_visuals":"same track","scenes":[{"narration":staged_first,"goal":"first"},{"narration":"changed words here","goal":"second"}]}),staged_script).is_empty(),"Storyboard cannot change or drop submitted narration")
	# Reproduce a realistic later-scene prompt: a full visual tool schema,
	# long shared visual notes, mandatory relationships, and optional reuse.
	# The live failure occurred only after the first compile error was added.
	var late_stage:=Generation.stage_for_text("AW_LATE_FORMULA. "+SCRIPT,"late-formula","generated_explanation")
	late_stage.id="animation_world_scene_4"
	late_stage.generation_complexity="complex"
	late_stage.animation_world_request="Animate the current graph, cutaway wire, motion, time, and the change in direction."
	var reuse_objects: Array=[]
	for i in 34:reuse_objects.append({"id":"marker_"+str(i),"type":"circle","color":"#54E8FF"})
	late_stage.animation_world_story_context={"index":4,"count":4,"goal":"Show the synchronized reversal and a clearly visible change in motion.","objectives":["Show the instant of zero current","Connect the polarity reversal to the direction of motion","Show the synchronized cycle repeating"],"required_relationships":["At the zero crossing, both the current and the drift speed are zero.","Show the reversal without moving the source or disconnecting the geometry."],"dependencies":["scene_2","scene_3"],"intent":"result","shared_model":{"assumptions":["Use one common time axis and preserve the chosen reference direction."]},"shared_visuals":"Use a fixed cutaway of the wire, current graph and time marker. Keep the same coordinate frame and readable labels. ".repeat(8).strip_edges(),"previous_narration_end":SCRIPT,"reusable_scenes":[{"key":"scene_1.a","title":"Previously approved animation","duration":8.,"objects":reuse_objects}]}
	var original_context:=JSON.stringify(late_stage.animation_world_story_context)
	var late_narrator: Dictionary={"id":"animation_world_narrator","name":"Animation World narrator","style":"Clear, calm and natural."}
	var late_feedback: Dictionary={"errors":["p1_a1_m1: Presentation: Animation motion / label.bindings.x: Unknown variable 'if_placeholder'; declare a parameter or derived calculation."]}
	var bounded_prompt:=Generation.Plans.prompt(late_stage,{},late_narrator,"neutral",late_feedback,{"index":1,"count":1,"namespace":"p1_a2_","retained_ids":[],"previous_narration_end":""})
	check(bounded_prompt.ok and Generation.Plans._fits_prompt(bounded_prompt.text),"Late-scene repair preflight fits despite full schema and reuse index: "+str(bounded_prompt.get("error","")))
	var prompt_context: Variant=JSON.parse_string(bounded_prompt.text.substr(bounded_prompt.text.rfind("\n")+1))
	check(prompt_context is Dictionary and prompt_context.animation_world_text==late_stage.animation_world_text and prompt_context.animation_world_story_context.required_relationships==late_stage.animation_world_story_context.required_relationships and prompt_context.animation_world_story_context.shared_model==late_stage.animation_world_story_context.shared_model,"Prompt compaction retains exact required material and shared model")
	check(JSON.stringify(late_stage.animation_world_story_context)==original_context,"Prompt compaction never mutates the saved storyboard")
	var capture:=Generation.RequestCapture.new()
	capture.client=client;capture.stage=late_stage;capture.scene_index=4
	client.add_child(capture)
	var repaired_late: Dictionary=await Generation.Plans.generate_fresh(capture,late_stage,{},late_narrator,"neutral",func():return true)
	check(repaired_late.ok and capture.requests.map(func(row):return row.purpose)==["segment_plan","segment_plan","segment_review"],"Real HTTP late-scene invalid formula receives one targeted repair and independent review: "+str(repaired_late.get("errors",[])))
	check(capture.requests.size()>=2 and capture.requests[1].get("targeted_patch",false) and Generation.Plans._fits_prompt(str(capture.requests[1].prompt)),"Actual repair request stays within wire budget and applies the exact candidate patch")
	capture.queue_free()
	# A large rendered contact sheet must not inflate the reviewer prompt
	# with repeated per-object state or lose the mapping of frames to beats.
	var frame_samples: Array=[]
	for i in 8:frame_samples.append({"frame":i+1,"beat":"b"+str(i),"fraction":.5,"scene_times":{"motion":float(i)},"simulation_times":{"motion":float(i)},"visible_objects":reuse_objects,"narration":SCRIPT.repeat(8),"numeric_errors":{"motion":[]},"label_overlaps":[]})
	var fake_visual: Dictionary={"samples":frame_samples,"motion_analysis":{"sample_count":80,"objects":{"motion.marker":{"distance_pixels":32.,"max_speed_pixels_per_second":1.39,"direction_changes":1}}}}
	var compact_evidence:=Generation.Plans.RenderedReview.provider_evidence(fake_visual)
	check(compact_evidence.frames.size()==8 and compact_evidence.frames[7].beat=="b7" and JSON.stringify(compact_evidence).length()<3000 and compact_evidence.motion.moving_objects.has("motion.marker"),"Compact frame map retains frame identity and sampled motion without duplicating narration or geometry")
	check(fake_visual.samples[0].has("visible_objects"),"Compacting provider evidence leaves the full local diagnostic intact")
	var ordinary_source: String="Here is a complete explanation. ".repeat(150).left(4000)
	var boundary: Dictionary=Generation.Plans.prompt(Generation.stage_for_text(ordinary_source,"boundary"),{},{"id":"narrator","name":"Narrator"})
	check(boundary.ok and boundary.chars<=Generation.Plans.MAX_PROMPT_CHARS and boundary.encoded_chars<=Generation.Plans.MAX_PROMPT_ENCODED_CHARS,"4000-character ordinary input fits actual encoded production prompt")
	var request_count: int=(await requests()).size()
	var escaped: Dictionary=await Generation.generate(client,"\\".repeat(4000))
	check(not escaped.ok and (await requests()).size()==request_count and not escaped.minisegments.size(),"Pathological escaped input reports prompt-budget failure before HTTP; no silent truncation")
	# Actual HTTP regression for the reported live "Invalid charge carrier".
	var electron_script: String="In a copper conductor, mobile electrons are free to move through the metal. The coulomb is the unit of electric charge."
	var electrons: Dictionary=await Generation.generate(client,electron_script,"segment",Callable(),Callable(),{"semantic_authoring":true})
	check(electrons.get("ok",false),"Generated plural electron carrier compiles and passes fixture review: "+str(electrons.get("error","")))
	var electron_report: Dictionary=electrons.get("diagnostics",{})
	var electron_http: Array=(await requests()).slice(request_count)
	var compositions: Array=electron_http.filter(func(row):return row.get("path","")=="/v1/responses" and row.get("body",{}).get("input") is String and str(row.body.input).begins_with(Generation.SemanticContract.SEMANTIC_PLAN_PREFIX) and electron_script in row.body.input)
	check(compositions.size()==1,"Semantic generation sends exactly one primary HTTP composition")
	if compositions.size()==1:
		var format: Dictionary=compositions[0].body.get("text",{}).get("format",{})
		check(format.get("type")=="json_schema" and format.get("name")=="animation_semantic_v2" and format.get("schema",{}).get("properties",{}).has("visual_story"),"Actual semantic provider request uses the animation schema including visual-first policy")
	check(electron_report.get("semantic_compile_attempts",[]).size()==1 and electron_report.get("requests",[]).map(func(row):return row.purpose)==["teaching_content","segment_review"],"Electron vocabulary normalization avoids a second composition request")
	if electrons.get("ok",false):
		check(electrons.narration==electron_script,"Electron animation preserves exact submitted narration")
		var objects: Array=electrons.minisegments[0].slide_document.elements[0].scene.objects
		var particles: Array=objects.filter(func(row):return row.type=="particles")
		check(particles.size()==1 and particles[0].carrier=="electron" and particles[0].motion=="flow" and int(particles[0].count)==24,"Production scene contains the real canonical electron field")
		check(objects.any(func(row):return row.type=="text" and row.get("text")=="Unit: C") and not objects.any(func(row):return row.type=="value"),"Production unit caption does not create an undefined numeric readout")
	client.queue_free();await process_frame;await process_frame
	print("ANIMATION_WORLD_GENERATION ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
