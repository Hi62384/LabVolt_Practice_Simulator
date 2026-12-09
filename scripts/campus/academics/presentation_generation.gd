extends RefCounted
## Policy and evidence for a newly generated lecture. Only an exact active
## session may reuse its prepared documents; no presentation is stored on disk.
const Document=preload("res://scripts/procedural_animation/document.gd")
const Formula=preload("res://scripts/procedural_animation/formula.gd")
const LengthPolicy=preload("res://scripts/campus/academics/animation_length_policy.gd")
const APPROACHES:=["start with an observable change, then explain its cause", "compare two carefully controlled cases", "build the explanation from visible parts and their relationships", "pose a short prediction, demonstrate it, then explain the result"]
const MAX_REQUESTS_PER_PORTION:=2

static func ensure_session(state: Dictionary,owner: String,source: String) -> String:
	var identity:=owner+":"+source
	if str(state.get("presentation_session_owner",""))==identity and not str(state.get("presentation_session_id","")).is_empty():return str(state.presentation_session_id)
	# Retain ordinary save data and speech caches. Stale lecture documents and
	# delivery receipts cannot become the presentation of a different class.
	for field in ["lecture_segment_plans","lecture_presentation_drafts","lecture_preparation","lecture_preparation_ready","lecture_preparation_failures","lecture_recovery_policy","lecture_recovery_summary","preparation_failed","lecture_plan_status","lecture_retry_action","lecture_retry_line","lecture_concept_progress","lecture_current_minisegment","lecture_delivery_pending","lecture_presentation_slide","presentation_playbacks","presentation_beats_seen","presentation_teacher_action_results","presentation_audio_sample","presentation_audio_delta","presentation_audio_running","question_visual_transaction","lecture_question_visuals"]:state.erase(field)
	state.presentation_session_owner=identity
	state.presentation_session_id=Crypto.new().generate_random_bytes(16).hex_encode()
	state.presentation_generation={"mode":"fresh_ai_composition","session_id":state.presentation_session_id,"requests":[],"started_ms":Time.get_ticks_msec(),"persistent_presentation_cache":false}
	return str(state.presentation_session_id)

static func context(stage: Dictionary) -> Dictionary:
	var session:=str(stage.get("presentation_session_id",""))
	var choice:=posmod((session+str(stage.get("id",""))).hash(),APPROACHES.size())
	return {"session_id":session,"fresh_composition":true,"approach_suggestion":APPROACHES[choice],"required_visual_relationships":stage.get("required_visual_relationships",[]),"reuse_completed_presentation":false}

## A class keeps the choice it started with. Changing the preference must
## not discard approved work or mix lengths halfway through preparation.
static func animation_length(state: Dictionary,configured: Variant="brief") -> String:
	var generation: Dictionary=state.get_or_add("presentation_generation",{})
	if not generation.has("animation_length_mode"):
		generation.animation_length_mode=LengthPolicy.normalize(configured)
	return LengthPolicy.normalize(generation.animation_length_mode)

static func instructions(detailed: bool=true,capabilities: Array=[]) -> String:
	return """Create fresh visuals and narration; do not select a finished template. Use concise sentences with the standard technical name and a plain-language meaning together; vague metaphors must not replace precise terms. Identify each graph, line or arrow by its label, location or color, distinguishing plotted curves from physical symbols. Show referenced objects from the start of the first beat naming them, with no delayed fade-in; focus their real geometry. Keep them visible while referenced unless the narration explicitly explains their disappearance. Explain causes before formulas. End with a visible result or useful hold. Share clocks and formulas. Use connected recognizable parts and clear labels.
slide:{title,layout:'auto'|'diagram_focus'|'comparison',elements,beats,semantic_roles?,claims?}. Elements {id,kind:'flow'|'procedure'|'plot'|'table'|'animation'|'diagram'|'equation'|'text',stage:0..6,persistent?:bool}; animation has scene; text/equation has text. Max 4 simultaneous elements, 32 total. Beat {id,narration,stage,focus_ids:[visible IDs],reveal_ids:[element IDs],hide_ids?:[element IDs],animation_commands?:[{target:animationId,command:{op,...}}],inspection_ms?:0..1500,observation_reason?:string}. Use 2–12 connected sentence-boundary beats (one for a brief bridge). Host joins narration and starts each beat on audible playback. Moving scenes auto-play on reveal unless controlled. No guessed timestamps or word-by-word audio. One elements array; no duplicate JSON keys. Reveal/hide top-level IDs; focus subobjects as scene_id.wire_id, never literal .object. Keep an element visible across related beats; advance stage only to replace content. semantic_roles map wire,counting_point,point_a,point_b,resistor to real geometry.
Tools: {id:'f',kind:'flow',stage:0,flow:{axis:'horizontal',motion:'flow',carrier:'packet',count:6,rate:0.15,caption:'Illustrative charge packets'}} constructs a local path; focus f.wire, f.counting_point, f.packets or f.caption. Motion may be oscillate. Do not claim it measures a real total. {id:'p',kind:'procedure',stage:0,steps:['first step','next step']} auto-lays out 2–6 labels (≤64 chars); focus p.step_1 etc. Raw directed particles may use route:'wire_id' to follow a static line/path without points.
Prefer {id:'g',kind:'plot',stage:0,plot:{function:'sin(u)',x_range:[0,6.28],y_range:[-1.2,1.2],x_label:'angle (rad)',y_label:'sin(angle)',trace_seconds:4}} (or points:[[x,y],...] instead of function; optional parameters, equal_axes, plot_style). Focus g.curve. Use actual source quantities; tracing only reveals a curve. {id:'c',kind:'table',stage:0,cells:[['Quantity','Value'],['Resistance','20 Ω']]} lays out 2–6 rows, 2–5 columns of short cells; focus c.cells. Use genuine comparisons/related values. Fixed mathematical reasoning may use distinct equation elements revealed and focused in two or more narrated beats.
Do NOT ask the teacher to trace or copy the prepared slide. Direct display; optional teacher_action points at an existing visual. Handwriting only additional short live_annotation:true with explicit text. Inspection defaults to zero; justify pauses. Use large readable diagrams, short bright labels and successive equations. Each requirement has motion_required: true requires actual time-driven motion or a changing parameter affecting the depicted relationship. False permits relevant fixed geometry, a genuine table or progressive equations for a fixed mathematical relationship; subject-specific visual requirements still apply. Do not animate merely because a formula mentions frequency. Never substitute headings, unrelated artwork or repeated highlights for explanation.
Use real connected components, no bypasses or disconnected leads presented as connected. Charge packets are illustrative, electrons are not coulombs; no electron path through battery electrolyte. AC drift reverses; branch current splits/recombines. Transformers have separate windings and changing flux; induced voltage follows flux rate and polarity; ideal turns ratios require ideal assumptions. Counters use actual measurements. Preserve required numerical examples.
Circuit element command:{circuit:{terminals:['A','B'],branches:[{parts:[{kind:'battery',label:'12 V'}]},{parts:[{kind:'resistor',label:'R1'}],current:'I1',reverse:false}]}}. 1–4 branches share terminals; 1–4 parts per branch in series; optional nodes:['C'] between parts. Kinds battery,source,resistor,capacitor,inductor,switch,diode,ammeter,voltmeter,wire. Series: source branch plus one branch with multiple series resistors. Parallel: source branch plus multiple resistor branches. Never add an empty wire bypass. Freehand drawings do not encode topology; use circuit for actual connections, separate scene for microscopic motion.
Prefer scene.construction for custom assets: define unfamiliar parts with inline recipes, repeat patterns and short actions instead of spelling out every duplicate object and keyframe. No existing asset is required. Supply the real parts, relationships and scientific model; the engine expands geometry and motion, not missing facts. Combine construction with scene.composition for subject/graph placement, annotations and staged focus; the engine fits complete motion envelopes and preserves physical attachments. Use one shared derived model for related physical values, vectors and graph markers, with explicit cursor coordinates.\n"""+Document.prompt_schema(detailed,capabilities)

## Bounded requests retain every source fact and capability.
## Omit repeated policy for unusually large curriculum or scene metadata.
static func compact_instructions(capabilities: Array=[]) -> String:
	return """Create fresh visuals; do not select a finished template. Do NOT ask the teacher to trace or copy the prepared slide. Display directly; live annotations are additional brief explicit text. Explain with connected recognizable parts, causes, precise labels and shared quantities. No executable code.
slide:{title,layout:'auto'|'diagram_focus'|'comparison',elements,beats}. Element:{id,kind:'animation'|'flow'|'plot'|'procedure'|'table'|'diagram'|'equation'|'text',stage:0..6}; animation has scene; text/equation has text. Beat:{id,narration,stage,focus_ids:[element or element.object],reveal_ids:[elements],hide_ids?,animation_commands?:[{target,command}],inspection_ms?:0..1500,observation_reason?}. Keep narration exact and connected; show named objects immediately, retain relevant context, end visibly. Changing processes need motion; fixed relationships may use progressive equations/tables.
flow:{axis:'horizontal',motion:'flow'|'oscillate',carrier:'packet',count:6,rate:.15,caption} creates wire/counting_point/packets/caption. plot:{function:'sin(u)' OR points,x_range:[0,6.28],y_range:[-1.2,1.2],x_label,y_label,trace_seconds:4}; focus element.curve. procedure steps:[2..6 short strings]; table cells:[[strings]]. These are not measurements.
Prefer scene.construction recipes/patterns/actions and scene.composition layout/focus. Supply unfamiliar subjects' defining geometry, relationships and laws. Preserve assumptions, qualifications and exact source numbers. Connect circuit terminals without bypasses; use shared model quantities, explicit graph cursor units and labeled axes/arrows.
"""+Document.prompt_schema(false,capabilities)

## Standalone workbench already owns narration and the teaching storyboard.
## Prefer engine tools, retain the complete supported geometry escape hatch.
static func workbench_instructions(capabilities: Array=[]) -> String:
	return """Create one connected animated explanation from the supplied narration. Use construction recipes/repeats/actions for custom assemblies and repeated detail; use ordinary geometry for genuinely unique parts. The engine handles placement, transforms and animation expansion. No named asset required. Use composition for readable staging. For quantitative visuals write the governing derived model once, use model graphs and quantity drive; never hand-compute graph points or guessed min/max. For circuits use terminal connections and topology; never present disconnected equipment as connected. Use separate labeled vectors for distinct physical quantities, with correct units and signs.
slide:{title,layout:'auto',elements,beats}. Element:{id,kind:'animation',stage:0,persistent:true,scene}. For fixed ideas also use equation/text/plot/diagram/table/procedure/flow. Beat:{id,narration,stage,focus_ids:[element.object],reveal_ids:[element],hide_ids?,animation_windows:{element:[start,end]},intent}. Reveal/hide lists name top-level elements only; composition stages show/retire subobjects. Keep the main scene visible through successive beats. Narration must match exactly. No code or independent guessed speech timestamps.
"""+Document.prompt_schema(false,capabilities)

## Distinguish actual time-domain behavior from incidental references to
## frequency, phase, period, or other quantities in a fixed relationship.
## The same policy is used in composition, compilation and semantic review.
static func motion_required(fact: Dictionary) -> bool:
	var intent:=str(fact.get("animation_world_intent",""))
	if fact.get("animation_world_motion_required",false):return true
	if intent in ["introduce","name_parts","static_relationship","inspect","result"]:return false
	if intent in ["process","continuous","transform"]:return true
	var title:=str(fact.get("title",fact.get("focus",""))).to_lower()
	var source:=str(fact.get("text","")).to_lower()
	var temporal: RegEx=RegEx.create_from_string("\\b(?:charge flow|electron drift|charge (?:crosses|passing|passes|moving)|alternating current|charging|discharging|changing flux|rotating (?:reference|point|vector|arrow|field)|transient response|timing diagram|clock edges?)\\b")
	if temporal.search(title)!=null or temporal.search(source)!=null:return true
	if RegEx.create_from_string("\\b(?:changes?|varies|reverses?|repeats?|rises?|falls?|decays?)\\b[^.!?;]{0,45}\\b(?:over time|with time|after one cycle|between positive and negative values)\\b").search(source)!=null:return true
	var oscillation: RegEx=RegEx.create_from_string("\\boscillat(?:e|es|ing|ion|ions)\\b")
	if oscillation.search(title+" "+source)==null:return false
	# Describing an algebraic function's midline, scale or zeros is not
	# itself a time-domain mechanism. A fixed labeled curve can teach it.
	# Explicit time behavior above still takes precedence.
	return RegEx.create_from_string("\\b(?:midline|amplitude|zeros?|roots?|extrema|graph|function|domain|range)\\b").search(title+" "+source)==null

## Follow the bounded dependency graph without expanding formula strings.
## An unused animated derived quantity is not evidence of visible motion.
static func _expression_inputs(expression: String,derived: Dictionary) -> Array:
	var pending: Array=Array(Formula.references(expression))
	var visited: Array=[]
	while not pending.is_empty() and visited.size()<128:
		var id: String=str(pending.pop_back())
		if id in visited:continue
		visited.append(id)
		if not derived.has(id):continue
		var definition: Variant=derived[id]
		var source: String=str(definition.get("expression","")) if definition is Dictionary else str(definition)
		for dependency in Formula.references(source):
			if dependency not in visited:pending.append(dependency)
	return visited

static func _scene_motion(scene: Dictionary) -> Dictionary:
	var temporal:=false
	var parameters: Dictionary={}
	var authored: Array=scene.get("objects",[]).duplicate()
	for object: Dictionary in scene.get("objects",[]):
		if object.get("type","")=="spatial":
			var spatial: Dictionary=object.get("spatial",{})
			authored.append_array(spatial.get("nodes",[]))
			authored.append(spatial.get("camera",{}))
	for object: Dictionary in authored:
		var kind:=str(object.get("type",""))
		if kind in ["text","equation","label"]:continue
		if kind=="particles" and not object.has("path") and not is_zero_approx(float(object.get("rate",.2))):temporal=true
		if not object.get("tracks",{}).is_empty() or object.has("start") or object.has("end"):temporal=true
		var expressions: Array=object.get("bindings",{}).values()
		for key in ["function","x_function"]:
			if object.has(key):expressions.append(str(object[key]))
		if object.has("follow"):expressions.append(str(object.follow.get("progress","")))
		if object.get("shade") is Dictionary:expressions.append(str(object.shade.get("between","")))
		for expression in expressions:
			var inputs:=_expression_inputs(str(expression),scene.get("derived",{}))
			if "t" in inputs or "sim_t" in inputs:temporal=true
			for id in scene.get("parameters",{}):
				if str(id) in inputs:parameters[str(id)]=true
	return {"temporal":temporal,"parameters":parameters}

## Distinct, focused equation reveals are a legitimate visual explanation
## of static mathematical reasoning. Repeated or hidden expressions and a
## single displayed answer are not a worked sequence.
static func equation_progress(document: Dictionary) -> int:
	var expressions: Dictionary={}
	for element: Dictionary in document.get("elements",[]):
		if element.get("kind","")!="equation":continue
		var exact: String=str(element.get("text",""))
		for original: Dictionary in document.get("accepted",[]):
			if original.get("id","")==element.id:exact=str(original.get("text",exact));break
		var normalized: String=RegEx.create_from_string("\\s+").sub(exact,"",true)
		if normalized.length()>=3 and RegEx.create_from_string("[=≈≠≤≥<>]").search(normalized)!=null:expressions[str(element.id)]=normalized
	var seen: Dictionary={}
	var count: int=0
	for beat: Dictionary in document.get("beats",[]):
		var fresh: bool=false
		for id in beat.get("reveal_ids",[]):
			if not expressions.has(str(id)):continue
			if not beat.get("focus_ids",[]).any(func(target):return str(target)==str(id) or str(target).begins_with(str(id)+".")):continue
			var expression: String=expressions[str(id)]
			if seen.has(expression):continue
			seen[expression]=true;fresh=true
		if fresh:count+=1
	return count

static func quality(document: Dictionary,stage: Dictionary,item: Dictionary) -> Dictionary:
	var errors: Array[String]=[]
	var elements: Array=document.get("elements",[])
	var beats: Array=document.get("beats",[])
	var visible_geometry:=false
	var changing_geometry:=false
	var text_characters:=0
	var revealed: Dictionary={}
	var motion: Dictionary={}
	var numerical: Dictionary={}
	for beat: Dictionary in beats:
		for id in beat.get("reveal_ids",[]):revealed[str(id)]=true
	for element: Dictionary in elements:
		var id:=str(element.get("id",""))
		if element.get("kind","") in ["text","equation"]:text_characters+=str(element.get("text","")).length()
		if element.get("kind","")=="diagram" and revealed.has(id):visible_geometry=true
		if element.get("kind","")!="animation":continue
		var scene: Dictionary=element.get("scene",{})
		var scene_quality:=Document.quality_report(scene)
		numerical[id]=scene_quality.get("numerical_evidence",{})
		for issue: Dictionary in scene_quality.get("issues",[]):
			var detail:=str(issue.get("message","Invalid visual."))
			if issue.get("code")=="physical_range":detail+=" Actual "+str(issue.get("actual"))+" at t="+str(issue.get("scene_time"))+"; declared ["+str(issue.get("minimum"))+", "+str(issue.get("maximum"))+"]."
			errors.append(id+"."+str(issue.get("field",""))+": "+detail)
		if not revealed.has(id) or not scene_quality.ok:continue
		for object: Dictionary in scene.get("objects",[]):
			if object.get("type","") not in ["text","equation","value","group","camera"] and float(object.get("alpha",1.))>0.:visible_geometry=true
		motion[id]=_scene_motion(scene)
		motion[id]["parameter_values"]={}
		for parameter in scene.get("parameters",{}):motion[id]["parameter_values"][str(parameter)]=float(scene.parameters[parameter][0])
		changing_geometry=changing_geometry or bool(motion[id].temporal) or not motion[id].parameters.is_empty()
	var reasoning_steps: int=equation_progress(document)
	var dynamic:=false
	var dynamic_ids: Array[String]=[]
	for fact: Dictionary in stage.get("trusted_facts",[]):
		if str(fact.get("id","")) in item.get("concept_ids",[]) and motion_required(fact):
			dynamic=true;dynamic_ids.append(str(fact.id))
	if not visible_geometry and (dynamic or reasoning_steps<2):errors.append("A generated explanation needs relevant geometry, a structured table, or two distinct narrated equation reveals for a fixed mathematical relationship.")
	var meaningful_commands:=0
	for beat: Dictionary in beats:
		for action: Dictionary in beat.get("animation_commands",[]):
			var target:=str(action.get("target",""))
			if not motion.has(target):continue
			var command: Dictionary=action.get("command",{})
			var op:=str(command.get("op",""))
			if motion[target].temporal and op in ["play","restart","seek","seek_cue","step"]:meaningful_commands+=1
			elif op=="parameter":
				var id:=str(command.get("id",""))
				if motion[target].parameters.has(id) and not is_equal_approx(float(motion[target]["parameter_values"].get(id,0.)),float(command.get("value",0.))):
					meaningful_commands+=1
					motion[target]["parameter_values"][id]=float(command.value)
	if dynamic and meaningful_commands==0:errors.append("These requirements teach actual change: "+", ".join(dynamic_ids)+". Use a revealed scene with time-driven geometry or a parameter that changes the depicted relationship. Playing a stationary scene is not motion.")
	if text_characters>1200:errors.append("Too much prepared text; explain through diagrams and short successive labels.")
	if beats.is_empty():errors.append("No narration synchronization cues.")
	var expected:=str(item.get("narration","")).replace("\n"," ").strip_edges()
	var actual:=str(document.get("narration","")).strip_edges()
	# Only harmless whitespace differences are repaired locally. Never replace
	# independently authored narration with a different template's explanation.
	var spaces:=RegEx.create_from_string("\\s+")
	if spaces.sub(expected," ",true)!=spaces.sub(actual," ",true):errors.append("The minisegment narration and its visual beats must be the same spoken explanation.")
	return {"ok":errors.is_empty(),"errors":errors,"dynamic_required":dynamic,"visible_geometry":visible_geometry,"equation_progress":reasoning_steps,"changing_geometry":changing_geometry,"meaningful_commands":meaningful_commands,"numerical_evidence":numerical,"evidence":"deterministic_document_review"}

static func request_record(response: Dictionary,portion: int,attempt: int,prompt_chars: int) -> Dictionary:
	# HostOpenAIClient consumes private API metadata after recording it and
	# returns a normalized measurement. Preserve that actual accounting result.
	var measurement: Dictionary=response.get("measurement",{})
	var usage: Dictionary=measurement.get("usage",response.get("_api_metadata",{}).get("usage",{}))
	var record:={"portion":portion,"attempt":attempt,"request_id":response.get("request_id",measurement.get("request_id","")),"ok":response.get("ok",false),"code":response.get("code",""),"error":response.get("error",""),"prompt_chars":prompt_chars,"response_chars":str(response.get("text","")).length(),"timing":response.get("timing",measurement.get("timing",{})),"usage":usage,"usage_source":measurement.get("usage_source","provider" if not usage.is_empty() else "unreported"),"cost_kind":"unreported"}
	record.http_status=int(response.get("status",0))
	# A transport failure or an interrupted request may have been billed
	# even if the provider never returned usage. Never report it as free.
	record.usage_uncertain=not response.get("ok",false) and usage.is_empty() and not str(record.request_id).is_empty() and (record.http_status==0 or record.http_status>=500)
	if measurement.has("latency_ms"):record.latency_ms=int(measurement.latency_ms)
	if int(measurement.get("cost",-1))>=0:
		record.cost_estimate_usd=float(measurement.cost)/1000000000.
		record.cost_kind="local_estimate_from_recorded_usage"
	return record
