extends RefCounted
## Policy and evidence for a newly generated lecture. Only an exact active
## session may reuse its prepared documents; no presentation is stored on disk.
const Document=preload("res://scripts/procedural_animation/document.gd")
const APPROACHES:=["start with an observable change, then explain its cause", "compare two carefully controlled cases", "build the explanation from visible parts and their relationships", "pose a short prediction, demonstrate it, then explain the result"]
const MAX_REQUESTS_PER_PORTION:=2

static func ensure_session(state: Dictionary,owner: String,source: String) -> String:
	var identity:=owner+":"+source
	if str(state.get("presentation_session_owner",""))==identity and not str(state.get("presentation_session_id","")).is_empty():return str(state.presentation_session_id)
	# Retain ordinary save data and speech caches. Stale lecture documents and
	# delivery receipts cannot become the presentation of a different class.
	for field in ["lecture_segment_plans","lecture_presentation_drafts","lecture_preparation","lecture_preparation_ready","lecture_preparation_failures","preparation_failed","lecture_plan_status","lecture_retry_action","lecture_retry_line","lecture_concept_progress","lecture_current_minisegment","lecture_delivery_pending","lecture_presentation_slide","presentation_playbacks","presentation_beats_seen","presentation_teacher_action_results","presentation_audio_sample","presentation_audio_delta","presentation_audio_running","question_visual_transaction","lecture_question_visuals"]:state.erase(field)
	state.presentation_session_owner=identity
	state.presentation_session_id=Crypto.new().generate_random_bytes(16).hex_encode()
	state.presentation_generation={"mode":"fresh_ai_composition","session_id":state.presentation_session_id,"requests":[],"started_ms":Time.get_ticks_msec(),"persistent_presentation_cache":false}
	return str(state.presentation_session_id)

static func context(stage: Dictionary) -> Dictionary:
	var session:=str(stage.get("presentation_session_id",""))
	var choice:=posmod((session+str(stage.get("id",""))).hash(),APPROACHES.size())
	return {"session_id":session,"fresh_composition":true,"approach_suggestion":APPROACHES[choice],"required_visual_relationships":stage.get("required_visual_relationships",[]),"reuse_completed_presentation":false}

static func instructions() -> String:
	return """Generate this session's narration AND procedural presentation together. Return a new composition, demonstration, worked reasoning and narration; do not select a finished template. Keep the required curriculum unchanged. Use the approach suggestion only when it suits the concept, and vary meaningful examples and construction, not just colors or numbers.
Each teaching minisegment MUST have slide:{title,layout:'auto'|'diagram_focus'|'comparison',elements,beats,semantic_roles?,claims?}. Elements have id,kind:'flow'|'procedure'|'animation'|'diagram'|'equation'|'text',stage:0..6,persistent?:bool. Prefer high-level visual tools below; animation uses scene. Max four simultaneous elements, 32 total. Use 2..12 connected beats for a substantial concept, allowing a brief bridge to have one. A beat is {id,narration,stage,focus_ids:[exact visible references],reveal_ids:[element IDs],hide_ids?:[element IDs],animation_commands?:[{target:animationElementId,command:{op,...}}],inspection_ms?:0..1500,observation_reason?:string}. The host joins beat narration into the spoken minisegment; do not duplicate or paraphrase it in a second field. Every beat begins on audible sentence playback; no guessed speech timestamps. Finish each beat at a sentence boundary. No word-by-word TTS. Reveal, move, measure or compare during narration. Moving scenes auto-play on reveal unless explicitly controlled. A repeated highlight alone does not demonstrate a changing process. Use exactly one elements array per slide containing ALL animation, diagram, equation and text elements. Never duplicate JSON keys. reveal_ids/hide_ids contain top-level element IDs ONLY, not element.object. Subobject reference example: scene_id.wire_id (two actual IDs, no literal .object. token). Keep an animation visible across beats (same stage or persistent:true); do not increment stage merely because the next sentence begins. Advance stage to replace a composition. Use semantic_roles only to associate relevant physical roles (wire, counting_point, point_a, point_b, resistor) with real geometry.
High-level tools: {id:'f',kind:'flow',stage:0,flow:{axis:'horizontal',motion:'flow',carrier:'packet',count:6,rate:0.15,caption:'Illustrative charge packets'}} creates wire, counting_point, packets, caption; focus f.wire, f.counting_point or f.packets. For oscillation set motion:'oscillate'. No fake measured totals. It illustrates a local path, not a whole circuit. {id:'p',kind:'procedure',stage:0,steps:['short first step','short next step']} lays out 2–6 ordered labels (max64 chars each); focus p.step_1, p.step_2 etc. Use for procedures, not to assert a physical connection. For actual meter wiring use circuit topology. In raw animation a directed particle can use route:'wire_id' for a static line/path instead of repeating points. The game generates coordinates and validates the result.
Prepared content appears directly. Do NOT ask the teacher to trace or copy the prepared slide. teacher_action is optional pointing; physical handwriting is only for a genuinely additional short live annotation, with live_annotation:true and explicit text. Inspection defaults to zero; justify any pause after a sentence. Teach intuitively before formulas, preserve personality and scientific accuracy. Use large visuals, bright labels, and few ideas at once. Unrelated geometry or a topic heading is not an explanation.
Show components as real circuit symbols interrupting wires, not symbols drawn over shorting wires. Measurements must come from the simulation, not invented counters. Label charge packets as illustrative; individual electrons are not coulombs. Show the entire external conducting path, do not send free electrons through an ideal battery electrolyte. AC drift reverses; current splits and recombines at branches. Transformers need distinct windings and changing core flux; induced voltage follows the rate of flux change, with declared polarity. Ideal turns ratios require ideal assumptions. Preserve exact required numerical examples; other examples must be calculated consistently. Static geometry is suitable for a static relationship; changing processes require real visual change.
"""+"For a circuit topology you may also use a diagram element with command:{circuit:{terminals:['A','B'],branches:[{parts:[{kind:'battery',label:'12 V'}]},{parts:[{kind:'resistor',label:'R1'}],current:'I1',reverse:false}]}}. All branches share the two terminals; parts within a branch are in series. One to four branches, one to four parts. Kinds battery,source,resistor,capacitor,inductor,switch,diode,ammeter,voltmeter,wire. The runtime draws the supplied topology locally. For SERIES use exactly two branches: a source-only branch and one load branch with two or more resistors in its parts array, optionally nodes:['C'] for two parts. Never put each series resistor in a separate branch. For PARALLEL use a source-only branch and at least two separate resistor branches sharing both terminals. Do not add an empty wire bypass. Use a real circuit command for topology requirements; freehand paths alone do not encode connectivity. Use separate scene elements for microscopic motion or measured behavior when needed.\n"+Document.prompt_schema()

static func quality(document: Dictionary,stage: Dictionary,item: Dictionary) -> Dictionary:
	var errors: Array[String]=[]
	var elements: Array=document.get("elements",[])
	var beats: Array=document.get("beats",[])
	var visible_geometry:=false
	var changing_geometry:=false
	var text_characters:=0
	for element: Dictionary in elements:
		if element.get("kind","") in ["text","equation"]:text_characters+=str(element.get("text","")).length()
		if element.get("kind","")=="diagram":visible_geometry=true
		if element.get("kind","")!="animation":continue
		var scene_quality:=Document.quality_report(element.get("scene",{}))
		for issue: Dictionary in scene_quality.get("issues",[]):errors.append(str(element.get("id",""))+"."+str(issue.get("field",""))+": "+str(issue.get("message","Invalid visual.")))
		for object: Dictionary in element.get("scene",{}).get("objects",[]):
			if object.get("type","") not in ["text","equation","value","group","camera"]:visible_geometry=true
			if object.get("type","")=="particles" or object.has("follow") or not object.get("bindings",{}).is_empty() or not object.get("tracks",{}).is_empty():changing_geometry=true
	if not visible_geometry:errors.append("A generated explanation needs relevant visible geometry; text/equations alone are not a presentation.")
	var requirement_text:=""
	for fact: Dictionary in stage.get("trusted_facts",[]):
		if str(fact.get("id","")) in item.get("concept_ids",[]):requirement_text+=" "+str(fact.get("title",fact.get("focus","")))+" "+str(fact.get("text",""))
	var dynamic: bool=["alternating", "charging", "discharging", "changing flux", "electron drift", "charge flow", "frequency", "rotating", "transient", "oscillat", "time constant", "waveform", "timing diagram"].any(func(word):return word in requirement_text.to_lower())
	var meaningful_commands:=0
	for beat: Dictionary in beats:
		for action: Dictionary in beat.get("animation_commands",[]):
			if action.get("command",{}).get("op","") not in ["highlight","pause"]:meaningful_commands+=1
	if dynamic and (not changing_geometry or meaningful_commands==0):errors.append("This changing process needs motion or parameter changes started by its narration, not an unchanged diagram.")
	if text_characters>1200:errors.append("Too much prepared text; explain through diagrams and short successive labels.")
	if beats.is_empty():errors.append("No narration synchronization cues.")
	var expected:=str(item.get("narration","")).replace("\n"," ").strip_edges()
	var actual:=str(document.get("narration","")).strip_edges()
	# Only harmless whitespace differences are repaired locally. Never replace
	# independently authored narration with a different template's explanation.
	var spaces:=RegEx.create_from_string("\\s+")
	if spaces.sub(expected," ",true)!=spaces.sub(actual," ",true):errors.append("The minisegment narration and its visual beats must be the same spoken explanation.")
	return {"ok":errors.is_empty(),"errors":errors,"dynamic_required":dynamic,"visible_geometry":visible_geometry,"changing_geometry":changing_geometry,"meaningful_commands":meaningful_commands,"evidence":"deterministic_document_review"}

static func request_record(response: Dictionary,portion: int,attempt: int,prompt_chars: int) -> Dictionary:
	# HostOpenAIClient consumes private API metadata after recording it and
	# returns a normalized measurement. Preserve that actual accounting result.
	var measurement: Dictionary=response.get("measurement",{})
	var usage: Dictionary=measurement.get("usage",response.get("_api_metadata",{}).get("usage",{}))
	var record:={"portion":portion,"attempt":attempt,"request_id":response.get("request_id",measurement.get("request_id","")),"ok":response.get("ok",false),"code":response.get("code",""),"error":response.get("error",""),"prompt_chars":prompt_chars,"response_chars":str(response.get("text","")).length(),"timing":response.get("timing",measurement.get("timing",{})),"usage":usage,"usage_source":measurement.get("usage_source","provider" if not usage.is_empty() else "unreported"),"cost_kind":"unreported"}
	if measurement.has("latency_ms"):record.latency_ms=int(measurement.latency_ms)
	if int(measurement.get("cost",-1))>=0:
		record.cost_estimate_usd=float(measurement.cost)/1000000000.
		record.cost_kind="local_estimate_from_recorded_usage"
	return record
