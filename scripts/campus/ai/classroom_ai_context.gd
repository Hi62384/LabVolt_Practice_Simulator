extends RefCounted
## Provider-facing context is a semantic document, never a rendering snapshot.
## Inputs remain host owned. These functions allocate only the selected fields,
## preserve mandatory educational text, and never slice serialized JSON.
const PURPOSES := ["minisegment_planning","instructional_delivery","conversation","academic_question","visual_generation"]
const COMMON := ["character","character_core","authored_identity","identity_drivers","temperament","emotional_state","relationship","reputation","beliefs","belief_revision_policy","conversation_orientation","social_character","conversation_willingness","conversation_timing","memory_trust","knowledge_restrictions","assessment_rules","assessment_help_blocked","administrative_rules","interpretation","decision","activity","interlocutor","intention","topic","initiate","official_communication","available_actions","executed_action","discipline","observed_event","observations","reconsideration_evidence","biography","personal_records","life_history","dialogue_examples","prior_turns","earlier_turns","memories","reported_facts","topic_summaries","recent_experiences","academic_patterns","interlocutor_academic_patterns","academic_experience"]
const EDUCATION := ["teaching_step","teaching_delivery","station_readings","classroom","current_segment","segment","requirements","concept_requirements","previously_taught_concepts","delivered_concepts","outstanding_requirements","teacher_profile","teaching_methods","classroom_state","validation_feedback","previous_plan"]
const GEOMETRY := ["paths","trace","extra_traces","path_samples","stroke_points","strokes","vertices","indices","mesh","render_geometry","glyphs","glyph_paths","handwriting","geometry","checkpoint","visual_checkpoint","diagnostic_history","request_history","_retrieval","curriculum_recipe","curriculum_source","_request_metadata"]
const PRIVATE := ["api_key","apikey","authorization","headers","credentials","access_token","refresh_token","password","answer_key","correct_answer","assessment_answers","audio","pcm","wav"]
const OPTIONAL_ORDER := ["recent_experiences","academic_experience","interlocutor_academic_patterns","academic_patterns","topic_summaries","dialogue_examples","life_history","earlier_turns","memories","reported_facts","personal_records","prior_turns"]

static func purpose(context: Dictionary) -> String:
	var selected:=str(context.get("_context_purpose",context.get("request_purpose","")))
	if selected in PURPOSES:return selected
	if selected in ["segment_plan","segment_plan_repair"]:return "minisegment_planning"
	if context.get("official_communication",false):return "instructional_delivery"
	if context.has("teaching_step") or context.has("station_readings") or context.has("classroom"):return "academic_question"
	return "conversation"

static func build(request_purpose: String, source: Dictionary) -> Dictionary:
	if request_purpose not in PURPOSES:request_purpose=purpose(source)
	var result: Dictionary={"request_purpose":request_purpose}
	for field in COMMON:
		if source.has(field):result[field]=semantic(source[field])
	if request_purpose!="conversation":
		for field in EDUCATION:
			if source.has(field):result[field]=teaching_context(source[field]) if field=="teaching_step" and source[field] is Dictionary else semantic(source[field])
	if request_purpose in ["minisegment_planning","instructional_delivery","academic_question","visual_generation"] and source.has("current_display"):
		result.current_display=semantic(source.current_display)
	# Authored faculty identity is canonical; do not send it a second time inside
	# character_core or repeat the same speaking style as an identity driver.
	if result.has("authored_identity") and result.authored_identity is Dictionary:
		var identity: Dictionary=result.authored_identity
		var core:=str(result.get("character_core",""))
		if not str(identity.get("personality","")).is_empty() and str(identity.personality) in core:result.erase("character_core")
		if result.get("identity_drivers") is Dictionary and result.identity_drivers.get("manner")==identity.get("speech_style"):
			result.identity_drivers.erase("manner")
	return result

## Production stages contain multiple identical concept arrays plus complete
## presentation pages. Retain one authoritative packet, not every projection.
static func teaching_context(stage: Dictionary) -> Dictionary:
	if not stage.get("predefined_curriculum",false) and not stage.get("trusted_facts") is Array:return semantic(stage)
	var result: Dictionary={}
	for field in ["id","index","title","learning_objective","objective_title","objective_ids","source_fingerprint","predefined_curriculum","required_fact_ids","prerequisites","prerequisite_material","educational_depth","board_note","awaiting_answer","activity_label","teaching_step","current_action","clarification_prompt","focus_slide","board_history","previously_established_concept_ids"]:
		if stage.has(field):result[field]=board(stage[field]) if field=="board_note" and stage[field] is Dictionary else semantic(stage[field])
	var concepts: Array=stage.get("concept_requirements",stage.get("trusted_facts",[]))
	var selected: Array=[]
	for concept in concepts:
		if not concept is Dictionary:continue
		var fact: Dictionary={}
		for field in ["id","kind","title","text","explanation","formula","variables","requires","technical_terms","completion_criteria"]:
			if concept.has(field):fact[field]=semantic(concept[field])
		selected.append(fact)
	result.concept_requirements=selected
	if result.get("current_action") is Dictionary:
		var action: Dictionary={}
		for field in ["type","minisegment_id","purpose","concept_ids","planned_narration","actual_narration","expected_fact_ids"]:
			if result.current_action.has(field):action[field]=result.current_action[field]
		result.current_action=action
	return result

static func semantic(value: Variant,depth: int=0) -> Variant:
	if depth>14:return null
	if value is Dictionary:
		var result: Dictionary={}
		for key in value:
			var name:=str(key)
			if name in GEOMETRY or name.to_lower() in PRIVATE or name.begins_with("_"):continue
			if name in ["board_note","lecture_board_note"] and value[key] is Dictionary:
				result[name]=board(value[key]);continue
			var selected: Variant=semantic(value[key],depth+1)
			if selected!=null:result[name]=selected
		return result
	if value is Array or value is PackedStringArray:
		var result: Array=[]
		for entry in value:
			var selected: Variant=semantic(entry,depth+1)
			if selected!=null:result.append(selected)
		return result
	if value is Vector2:return [snappedf(value.x,.1),snappedf(value.y,.1)]
	if value is Vector3:return [snappedf(value.x,.1),snappedf(value.y,.1),snappedf(value.z,.1)]
	if value is Rect2:return {"position":semantic(value.position),"size":semantic(value.size)}
	if value is Color:return value.to_html()
	if value is String or value is StringName:return str(value)
	if value is bool or value is int:return value
	if value is float:return value if is_finite(value) else null
	return null

static func board(note: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for field in ["id","segment","text","active_id","target_ids","erasing","paused_at","duration","finish_at"]:
		if note.has(field):result[field]=semantic(note[field])
	var objects: Array=[]
	for item in note.get("objects",[]):
		if not item is Dictionary:continue
		var row: Dictionary={}
		for field in ["id","kind","type","text","formula","label","meaning","position","size","bounds","occupied_region","group","highlighted","selected","fact_id","segment"]:
			if item.has(field):row[field]=semantic(item[field])
		row.state="erasing" if str(item.get("id","")) in note.get("target_ids",[]) and note.get("erasing",false) else ("writing" if str(item.get("id",""))==str(note.get("active_id","")) else "settled")
		objects.append(row)
	result.objects=objects
	return result

static func budget(instructions: String, source: Dictionary, dialogue: String, max_chars: int=24000, request_purpose: String="") -> Dictionary:
	var started:=Time.get_ticks_usec()
	if request_purpose.is_empty():request_purpose=purpose(source)
	var before_chars:=JSON.stringify({"context":source,"player_dialogue":dialogue}).length()
	var context:=build(request_purpose,source)
	var request: Dictionary={"context":context,"player_dialogue":dialogue}
	var input:=JSON.stringify(request)
	var reduced: Array[String]=[]
	# Keep identity, current mood, relationship and recent continuity. Do
	# not compact academic requests or disciplinary/action context.
	if request_purpose=="conversation" and simple_greeting(dialogue,source):
		for field in ["dialogue_examples","life_history","recent_experiences","academic_patterns","interlocutor_academic_patterns","academic_experience","topic_summaries","reported_facts","personal_records"]:
			if context.has(field):context.erase(field);reduced.append(field)
		for field in ["prior_turns","earlier_turns","memories"]:
			var entries: Variant=context.get(field)
			if entries is Array and entries.size()>(1 if field=="memories" else 2):
				context[field]=entries.slice(0,1) if field=="memories" else entries.slice(-2)
				reduced.append(field)
		input=JSON.stringify(request)
	if input.length()<before_chars:reduced.append("render_geometry_internal_state_and_duplicate_identity")
	# Remove complete, lowest-priority retrieval entries in batches. Character
	# identity, state, the current message and all instructional requirements have
	# reserved space and are never trimmed to make a request appear valid.
	for field in OPTIONAL_ORDER:
		if input.length()<=max_chars:break
		var entries: Variant=context.get(field)
		if entries is Array:
			var keep:=2 if field=="prior_turns" else 1
			while entries.size()>keep and input.length()>max_chars:
				var remove:=maxi(1,(entries.size()-keep+1)/2)
				if field in ["prior_turns","earlier_turns","recent_experiences"]:entries=entries.slice(remove)
				else:entries=entries.slice(0,entries.size()-remove)
				context[field]=entries
				input=JSON.stringify(request)
				if field not in reduced:reduced.append(field)
		elif entries is Dictionary and field in ["academic_patterns","interlocutor_academic_patterns"]:
			context.erase(field);reduced.append(field);input=JSON.stringify(request)
	# A large optional biography or anecdote cannot suppress a current question.
	# Keep the two newest conversational turns and one highest-ranked memory.
	for field in OPTIONAL_ORDER:
		if input.length()<=max_chars:break
		if field in ["prior_turns","memories","personal_records"]:continue
		if context.has(field):context.erase(field);reduced.append(field);input=JSON.stringify(request)
	# A single very long anecdote or history entry is optional too. Preserve
	# character identity, current state, the player message and required facts.
	for field in ["personal_records","memories","prior_turns"]:
		if input.length()<=max_chars:break
		if context.has(field):context.erase(field);reduced.append(field);input=JSON.stringify(request)
	var ok:=input.length()<=max_chars
	return {"ok":ok,"input":input,"context":context,"request_purpose":request_purpose,"before_chars":before_chars,"context_chars":input.length(),"instruction_chars":instructions.length(),"reduced_fields":reduced,"build_ms":float(Time.get_ticks_usec()-started)/1000.0,"error":"" if ok else "Required character and teaching context exceeds the bounded budget; no required content was truncated."}

static func simple_greeting(dialogue: String,source: Dictionary) -> bool:
	if purpose(source)!="conversation" or source.get("official_communication",false):return false
	for field in ["discipline","observed_event","executed_action","reconsideration_evidence","teaching_step","classroom","station_readings"]:
		if source.has(field) and not source[field] in [null,{},[],false,""]:return false
	var clean:=dialogue.strip_edges().to_lower()
	for mark in [".","!","?",","]:clean=clean.replace(mark,"")
	return clean in ["hi","hey","hello","yo","hiya","good morning","good afternoon","good evening","whats up","what's up","how are you","how's it going"]
