extends RefCounted
## The model authors topics and grouping. Every teachable technical statement
## is reconstructed from host-owned sources, never accepted as an AI assertion.
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const TeachingActions=preload("res://scripts/campus/academics/teaching_actions.gd")
const VERSION:=5
const MAX_RESPONSE_BYTES:=160000
const MAX_SEGMENTS:=128
const MAX_FACTS_PER_SEGMENT:=8
const CAPABILITIES:=["explain","analogy","write_board","draw_board","work_example","static_slide","comparison","misconception","personal_story","check","directed_question","prediction","teacher_example","physical_demo","procedural_animation"]

static func prompt(source: Dictionary, _preferences: Dictionary={}, _specialty: Dictionary={}) -> String:
	if source.get("objective_model",false):
		var material:=source.duplicate(true)
		material.erase("resources");material.erase("errors")
		material.reference_material.erase("practical_context")
		for fact: Dictionary in material.facts:fact.erase("resources")
		return """Plan a coherent first-principles lecture around the supplied learning objectives, not isolated statements. Each objective has an authoritative group of instructional packet IDs (fact_ids). Keep each objective intact, including its formulas and explanations; adjacent dependent objectives can be joined when they form one educational subject, but do not split an objective into miniature topics. Preserve prerequisite order. Worked applications must follow the theory. Supporting course material is evidence, not additional mandatory steps. No equipment operating instructions belong in a lecture. Return JSON: {"version":5,"source_version":"exact supplied source_version","segments":[{"title":"Meaningful educational topic","learning_objective":"What students will understand","fact_ids":["objective:...:concept:0"]}]}. Use every required packet exactly once. Do not add unverified equations or facts.\nTrusted learning objectives and materials: %s"""%JSON.stringify(material)
	var material:=source.duplicate(true)
	material.erase("resources")
	material.erase("errors")
	for fact: Dictionary in material.get("facts",[]):
		fact.erase("resources")
	return """Organize this shared course/week curriculum into small coherent topics, from foundational concepts to technical applications. Include every required fact exactly once, in prerequisite order, including within a topic. Use up to 8 connected facts per topic, grouping related concepts into a meaningful objective rather than making each sentence its own lesson. Introduce foundations and explanatory anchors before practical instructions. Put equipment-specific commands under practical applications with a concise conceptual or practical topic title, never title a topic with a worksheet instruction. Preserve procedure order. Do not combine unrelated topics or add teacher-specific topics. Titles and learning goals are descriptive labels only; never introduce equations, numbers, or technical claims not present in the selected facts.
Return compact JSON: {"version":5,"source_version":"exact supplied source_version","segments":[{"title":"A concise topic title","learning_objective":"Describe the selected facts","fact_ids":["fact:..."]}]}
The host calculates topic IDs, objectives, depth, prerequisites, completion requirements and available teaching capabilities. Do not repeat this metadata.
Trusted source: %s"""%JSON.stringify(material)

## The provider chooses grouping and ordering, never authoritative technical
## prose. Reconstruct deterministic metadata and replace ungrounded labels with
## source-owned excerpts instead of failing an otherwise valid arrangement.
static func normalize(response: String, source: Dictionary) -> Dictionary:
	if response.length()>MAX_RESPONSE_BYTES:return _failure("Curriculum response exceeds its size limit.")
	var cleaned:=response.strip_edges()
	if cleaned.begins_with("```") and cleaned.ends_with("```"):
		var first_line:=cleaned.find("\n")
		if first_line>=0:cleaned=cleaned.substr(first_line+1,cleaned.length()-first_line-4).strip_edges()
	var parser:=JSON.new()
	if parser.parse(cleaned)!=OK:return _failure("Malformed curriculum JSON at line %d: %s"%[parser.get_error_line(),parser.get_error_message()])
	var raw: Variant=parser.data
	if not raw is Dictionary:return _failure("Curriculum must be a JSON object.")
	if raw.has("version") and (not (raw.version is int or raw.version is float) or int(raw.version)!=VERSION):return _failure("Unsupported curriculum schema version.")
	if raw.has("source_version") and raw.source_version!=source.get("source_version",""):return _failure("Curriculum source version is stale.")
	for key in raw:
		if key not in ["version","source_version","segments"]:return _failure("Unexpected curriculum field: "+str(key))
	var supplied: Variant=raw.get("segments")
	if not supplied is Array or supplied.is_empty() or supplied.size()>MAX_SEGMENTS:return _failure("Curriculum needs a bounded, nonempty topic list.")
	var facts:=Sources.index(source)
	var seen:={}
	var titles:={}
	var segments: Array=[]
	for value in supplied:
		if not value is Dictionary:return _failure("A topic is not an object.")
		for key in value:
			if key not in ["id","title","learning_objective","fact_ids","objectives","prerequisites","educational_depth","completion_requirements","capabilities","mandatory","teaching_lens"]:return _failure("Unsupported topic field: "+str(key))
		var references: Variant=value.get("fact_ids")
		if not _string_set(references,1,MAX_FACTS_PER_SEGMENT):return _failure("Topic requires distinct trusted fact ids.")
		if value.has("mandatory") and not value.mandatory is bool:return _failure("Malformed mandatory flag.")
		var mandatory: bool=value.get("mandatory",true)
		var available_text:=""
		var objectives: Array=[]
		var depth: Array=[]
		for id: String in references:
			if not facts.has(id):return _failure("Topic references an unknown fact: "+id)
			if mandatory and seen.has(id):return _failure("Required material is duplicated: "+id)
			if not mandatory and not seen.has(id):return _failure("Supplementary material precedes its required explanation.")
			var fact: Dictionary=facts[id]
			available_text+=" "+str(fact.text)+" "+str(fact.topic)+" "+str(fact.get("focus",""))
			for objective in fact.objective_ids:
				if objective not in objectives:objectives.append(objective)
			for tag in fact.depth:
				if tag not in depth:depth.append(tag)
		# Legacy optional material is not part of the shared curriculum.
		if not mandatory:continue
		var first: Dictionary=facts[references[0]]
		var title:=str(value.get("title","")).strip_edges()
		var goal:=str(value.get("learning_objective","")).strip_edges()
		if not _label(title,4,110) or not _relevant(title,available_text) or _instruction_title(title,references,facts):
			title=_topic_label(first)
		title=_unique_title(title,titles)
		if not _label(goal,12,360) or not _relevant(goal,available_text) or Sources.is_procedural_instruction(goal):
			goal="Explain and apply: "+str(first.get("focus",first.topic)).strip_edges().left(320)
		titles[title.to_lower()]=true
		for id in references:seen[id]=true
		segments.append({"id":"topic-"+str(segments.size())+"-"+str(references[0]).sha256_text().left(8),
			"title":title,"learning_objective":goal,"fact_ids":references.duplicate(),"objectives":objectives,
			"prerequisites":[],"educational_depth":depth,"completion_requirements":references.duplicate(),
			"capabilities":TeachingActions.capabilities(CAPABILITIES),"mandatory":true})
	var recipe:={"version":VERSION,"source_version":source.get("source_version",""),"segments":segments}
	var accepted:=validate(JSON.stringify(recipe),source)
	if not accepted.get("ok",false):return accepted
	if source.get("objective_model",false):return accepted
	# Repair fragmented provider plans without an additional API request.
	# Keep the already-validated fact order, never combine unrelated focuses,
	# and revalidate the complete result before using it.
	var grouped:=_merge_adjacent_topics(recipe,facts)
	if grouped.segments.size()==segments.size():return accepted
	var verified:=validate(JSON.stringify(grouped),source)
	return verified if verified.get("ok",false) else accepted

static func _merge_adjacent_topics(recipe: Dictionary,facts: Dictionary) -> Dictionary:
	var output:=recipe.duplicate(true)
	var merged: Array=[]
	var conceptual_kinds:=["concept","formula","misconception","application"]
	for topic: Dictionary in output.segments:
		if merged.is_empty():
			merged.append(topic);continue
		var previous: Dictionary=merged.back()
		var combined: Array=previous.fact_ids+topic.fact_ids
		var focus:=str(facts[combined[0]].get("focus",facts[combined[0]].get("topic","")))
		var connected: bool=not focus.is_empty() and combined.size()<=MAX_FACTS_PER_SEGMENT and combined.all(func(id):
			var fact: Dictionary=facts[id]
			return str(fact.get("focus",fact.get("topic","")))==focus and fact.get("kind","") in conceptual_kinds)
		if not connected:
			merged.append(topic);continue
		previous.fact_ids=combined
		previous.completion_requirements=combined.duplicate()
		for field in ["objectives","educational_depth"]:
			for value in topic[field]:
				if value not in previous[field]:previous[field].append(value)
		# External prerequisites are reconstructed by validate().
		previous.prerequisites=[]
	output.segments=merged
	return output

static func validate(response: String, source: Dictionary) -> Dictionary:
	if not source.get("errors",[]).is_empty():return _failure("Trusted source is incomplete: "+" ".join(source.errors))
	if response.length()>MAX_RESPONSE_BYTES:return _failure("Curriculum response exceeds its size limit.")
	var raw: Variant=JSON.parse_string(response)
	if not raw is Dictionary:return _failure("Curriculum is not a JSON object.")
	if int(raw.get("version",-1))!=VERSION or raw.get("source_version","")!=source.get("source_version",""):return _failure("Curriculum source version is stale or unsupported.")
	for key in raw:
		if key not in ["version","source_version","segments"]:return _failure("Unexpected curriculum field: "+str(key))
	var segments: Variant=raw.get("segments")
	if not segments is Array or segments.is_empty() or segments.size()>MAX_SEGMENTS:return _failure("Curriculum must contain a bounded, nonempty topic list.")
	var facts:=Sources.index(source)
	if source.get("objective_model",false):
		var objective_error:=_validate_objective_groups(segments,source)
		if not objective_error.is_empty():return _failure(objective_error)
	var known:={}
	for item: Dictionary in source.get("prerequisites",[]):known[item.id]=true
	var seen:={}
	var covered:={}
	var titles:={}
	var ids:={}
	var result: Array[Dictionary]=[]
	var supplemental:=0
	var objective_ids: Array=[]
	for objective: Dictionary in source.objectives:objective_ids.append(objective.id)
	for index in segments.size():
		var segment: Variant=segments[index]
		if not segment is Dictionary:return _failure("A topic is not an object.")
		for key in segment:
			if key not in ["id","title","learning_objective","fact_ids","objectives","prerequisites","educational_depth","completion_requirements","capabilities","mandatory","teaching_lens"]:return _failure("Unsupported topic field: "+str(key))
		var id: Variant=segment.get("id")
		if not id is String or not RegEx.create_from_string("^[a-zA-Z][a-zA-Z0-9_.:-]{0,79}$").search(id) or ids.has(id):return _failure("Topic ids must be valid and unique.")
		ids[id]=true
		var title: Variant=segment.get("title")
		var objective: Variant=segment.get("learning_objective")
		if not _label(title,4,110) or not _label(objective,12,360):return _failure("Topic title or learning objective is missing or too long.")
		# Labels describe objectives rather than copying worksheet instructions.
		if titles.has(title.to_lower()):return _failure("Duplicate topic title: "+str(title))
		titles[title.to_lower()]=true
		var references: Variant=segment.get("fact_ids")
		if not _string_set(references,1,MAX_FACTS_PER_SEGMENT):return _failure("A topic needs distinct trusted fact ids within the topic-size limit.")
		if not segment.get("mandatory") is bool:return _failure("Topic must declare whether it is mandatory.")
		var mandatory: bool=segment.mandatory
		if not mandatory:
			supplemental+=1
			if supplemental>2 or index==0 or not _label(segment.get("teaching_lens"),5,180):return _failure("Supplementary topics require a supported teaching lens and previous teaching.")
		var available_text:=""
		var required_depth: Array=[]
		var required_objectives: Array=[]
		var required_prerequisites: Array=[]
		var local_seen:=seen.duplicate()
		for reference: String in references:
			if not facts.has(reference):return _failure("Topic references an unknown fact: "+reference)
			var fact: Dictionary=facts[reference]
			if mandatory and seen.has(reference):return _failure("Required material is duplicated: "+reference)
			if not mandatory and not seen.has(reference):return _failure("Supplementary material precedes its required explanation.")
			for prerequisite: String in fact.requires:
				if not local_seen.has(prerequisite):return _failure("A required prerequisite must be taught first: "+prerequisite)
				if prerequisite not in references and prerequisite not in required_prerequisites:required_prerequisites.append(prerequisite)
			for prerequisite: String in fact.get("established",[]):
				if not known.has(prerequisite):return _failure("A source prerequisite is not established: "+prerequisite)
				if prerequisite not in required_prerequisites:required_prerequisites.append(prerequisite)
			local_seen[reference]=true
			available_text+=" "+str(fact.text)+" "+str(fact.topic)+" "+str(fact.get("focus",""))
			for depth in fact.depth:
				if depth not in required_depth:required_depth.append(depth)
			for objective_id in fact.objective_ids:
				if objective_id not in required_objectives:required_objectives.append(objective_id)
		if _instruction_title(title,references,facts):return _failure("A worksheet instruction is not a learning-objective title.")
		if not _coherent(references,facts):return _failure("A topic combines disconnected concepts without a trusted relationship.")
		if not _relevant(title,available_text) or not _relevant(objective,available_text):return _failure("A topic title or goal is not grounded in its selected material.")
		if not _same_set(segment.get("completion_requirements"),references):return _failure("Completion requirements must retain every selected fact.")
		if not _string_set(segment.get("objectives"),1,source.objectives.size()) or not required_objectives.all(func(value):return value in segment.objectives):return _failure("A topic has omitted its required learning objectives.")
		for value in segment.objectives:
			if value not in objective_ids:return _failure("A topic invented a learning objective id.")
		if not _string_set(segment.get("educational_depth"),1,20) or not required_depth.all(func(value):return value in segment.educational_depth):return _failure("A topic weakened its required educational depth.")
		for value in segment.educational_depth:
			if value not in required_depth:return _failure("A topic introduced unsupported educational depth.")
		var prerequisites: Variant=segment.get("prerequisites",[])
		if not _string_set(prerequisites,0,128):return _failure("Topic prerequisites are malformed.")
		for value in prerequisites:
			if not seen.has(value) and not known.has(value):return _failure("A declared prerequisite has not been established.")
			if value not in required_prerequisites:required_prerequisites.append(value)
		var capabilities: Variant=segment.get("capabilities")
		var allowed_capabilities:=TeachingActions.capabilities(CAPABILITIES)
		if not _string_set(capabilities,1,allowed_capabilities.size()):return _failure("Topic capabilities are malformed.")
		for value in capabilities:
			if value not in allowed_capabilities:return _failure("Unknown teaching capability.")
		if not capabilities.any(func(value):return TeachingActions.executor(str(value)) in ["explain","write_board","work_example","static_slide","analogy","teacher_example","procedural_animation"]):return _failure("A topic cannot be taught using questions alone.")
		if mandatory:
			for reference: String in references:seen[reference]=true
			for objective_id in required_objectives:covered[objective_id]=true
		var stage:=_stage(segment,facts,required_prerequisites,required_objectives,required_depth,index)
		if source.get("objective_model",false):
			stage.objective_curriculum=true
			stage.learning_objectives=source.objectives.filter(func(item):return item.id in required_objectives).duplicate(true)
			stage.completion_criteria=["Complete each objective's explanation and application; reading-only material does not satisfy core delivery."]
		result.append(stage)
	if seen.size()!=facts.size():
		var missing: Array=facts.keys().filter(func(id):return not seen.has(id))
		return _failure("The curriculum omits required facts: "+", ".join(missing))
	if covered.size()!=source.objectives.size():return _failure("The curriculum omits a weekly learning objective.")
	if supplemental>maxi(1,floori(float(result.size()-supplemental)/5.)):return _failure("Supplementary material dominates the curriculum.")
	return {"ok":true,"stages":result,"recipe":raw,"source_version":source.source_version,"required_fact_count":facts.size(),"objective_count":source.objectives.size()}

## Objectives are atomic educational planning units; a model may combine
## adjacent, prerequisite-connected objectives but may never fragment them.
static func _validate_objective_groups(segments: Array,source: Dictionary) -> String:
	var expected: Array=[]
	for objective: Dictionary in source.objectives:expected.append_array(objective.fact_ids)
	var actual: Array=[]
	for segment in segments:
		if not segment is Dictionary or not segment.get("fact_ids") is Array:return "Invalid objective group."
		var refs: Array=segment.fact_ids
		if refs.is_empty():return "Empty educational objective."
		for objective: Dictionary in source.objectives:
			var intersection: Array=objective.fact_ids.filter(func(id):return id in refs)
			if not intersection.is_empty() and intersection.size()!=objective.fact_ids.size():
				return "An educational objective was fragmented: "+str(objective.title)
		actual.append_array(refs)
	if actual!=expected:return "Educational objectives must retain all instructional packets in prerequisite order."
	return ""

static func _coherent(references: Array,facts: Dictionary) -> bool:
	# A label matching just one member cannot justify an arbitrary bundle.
	# Keep a connected topic using project-owned identities and dependencies;
	# different source sections can still combine into a real explanation.
	var connected: Dictionary={references[0]:true}
	for pass_index in references.size():
		for reference: String in references:
			if connected.has(reference):continue
			var fact: Dictionary=facts[reference]
			for known: String in connected.keys():
				var prior: Dictionary=facts[known]
				var focus:=str(fact.get("focus",fact.get("topic","")))
				var same_topic: bool=not focus.is_empty() and focus==str(prior.get("focus",prior.get("topic","")))
				var shared_concept: bool=fact.get("concepts",[]).any(func(concept):return concept in prior.get("concepts",[]))
				var prerequisite: bool=known in fact.get("requires",[]) or reference in prior.get("requires",[])
				if same_topic or shared_concept or prerequisite:connected[reference]=true;break
		if connected.size()==references.size():return true
	return false

static func _stage(segment: Dictionary, facts: Dictionary, prerequisites: Array, objectives: Array, depth: Array, index: int) -> Dictionary:
	var steps: Array[String]=[]
	var concepts: Array=[]
	var technical: Array=[]
	var formulas: Array[String]=[]
	var resources:={}
	for id: String in segment.fact_ids:
		var fact: Dictionary=facts[id]
		steps.append(fact.text)
		technical.append({"id":id,"text":fact.text,"kind":fact.kind,"concepts":fact.concepts.duplicate(),"objective_ids":fact.objective_ids.duplicate()})
		for concept in fact.concepts:
			if concept not in concepts:concepts.append(concept)
		if fact.kind=="formula":formulas.append(fact.text)
		for field in fact.resources:
			if not resources.has(field) or (resources[field] is Dictionary and resources[field].is_empty()):resources[field]=fact.resources[field]
	var stage:={"id":segment.id,"segment_id":segment.id,"title":segment.title,"learning_objective":segment.learning_objective,
		"objective_ids":objectives.duplicate(),"required_concepts":concepts,"prerequisites":prerequisites.duplicate(),"required_fact_ids":segment.fact_ids.duplicate(),
		"trusted_facts":technical,"educational_depth":depth.duplicate(),"completion_requirements":segment.fact_ids.duplicate(),"capabilities":segment.capabilities.duplicate(),
		"supplementary":not segment.mandatory,"class_objective":"concept","steps":steps,"text":"\n".join(steps),"caption":segment.learning_objective,
		"formulas":"; ".join(formulas),"duration_seconds":0.0,"start_seconds":0.0,"index":index}
	if not segment.mandatory:stage.teaching_lens=segment.teaching_lens
	if technical.all(func(fact):return fact.kind=="example"):stage.class_objective="example"
	stage.merge(resources,false)
	return stage

## Deterministic prerequisite-aware recovery. Source order is the tie-breaker,
## not an RNG; related ready facts from the same source section are bundled.
## The provider may choose different valid groupings but the local route never
## starts a lecture with a randomly chosen equipment command.
static func local_recipe(source: Dictionary, _variation: int=0) -> Dictionary:
	if source.get("objective_model",false):return _objective_recipe(source)
	var remaining:=Sources.index(source)
	var taught:={}
	var segments: Array=[]
	var titles: Dictionary={}
	while not remaining.is_empty():
		var choices:=_ready_facts(remaining,taught)
		if choices.is_empty():return {}
		var first: Dictionary=remaining[choices[0]]
		var selected: Array=[first]
		taught[first.id]=true
		remaining.erase(first.id)
		while selected.size()<MAX_FACTS_PER_SEGMENT:
			var next_id:=""
			for id in _ready_facts(remaining,taught):
				var candidate: Dictionary=remaining[id]
				var same_focus: bool=candidate.get("focus",candidate.topic)==first.get("focus",first.topic)
				var follows: bool=selected.any(func(prior):return prior.id in candidate.get("requires",[]))
				var examples: bool=first.kind=="example" and candidate.kind=="example" and follows
				if not same_focus and not examples:continue
				# A topic can include its concept, prerequisite-ready formula and
				# application rather than splitting each educational role apart.
				# Preserve procedure/example chains and the order of foundations.
				if first.kind in ["procedure","example"] or candidate.kind in ["procedure","example"]:
					if first.kind!=candidate.kind:continue
				elif candidate.get("foundation",false) and not first.get("foundation",false):continue
				elif not same_focus:continue
				next_id=id
				break
			if next_id.is_empty():break
			selected.append(remaining[next_id]);taught[next_id]=true;remaining.erase(next_id)
		var ids: Array=[];var objectives: Array=[];var depth: Array=[]
		for fact: Dictionary in selected:
			ids.append(fact.id)
			for value in fact.objective_ids:
				if value not in objectives:objectives.append(value)
			for value in fact.depth:
				if value not in depth:depth.append(value)
		var title:=_unique_title(_topic_label(first),titles)
		titles[title.to_lower()]=true
		segments.append({"id":"local-"+str(segments.size())+"-"+str(first.id).sha256_text().left(8),"title":title,
			"learning_objective":"Explain and apply: "+str(first.get("focus",first.topic)).strip_edges().left(320),"fact_ids":ids,"objectives":objectives,"prerequisites":[],"educational_depth":depth,
			"completion_requirements":ids.duplicate(),"capabilities":TeachingActions.capabilities(CAPABILITIES),"mandatory":true})
	return {"version":VERSION,"source_version":source.get("source_version",""),"segments":segments}

static func _objective_recipe(source: Dictionary) -> Dictionary:
	var facts:=Sources.index(source)
	var segments: Array=[]
	for objective: Dictionary in source.objectives:
		var depth: Array=[]
		for id in objective.fact_ids:
			for tag in facts[id].depth:
				if tag not in depth:depth.append(tag)
		segments.append({"id":"topic-"+str(objective.id).sha256_text().left(16),"title":objective.title,
			"learning_objective":objective.text,"fact_ids":objective.fact_ids.duplicate(),"objectives":[objective.id],
			"prerequisites":[],"educational_depth":depth,"completion_requirements":objective.fact_ids.duplicate(),
			"capabilities":TeachingActions.capabilities(CAPABILITIES),"mandatory":true})
	return {"version":VERSION,"source_version":source.source_version,"segments":segments}

static func _ready_facts(remaining: Dictionary,taught: Dictionary) -> Array:
	var choices: Array=[]
	for id in remaining:
		if remaining[id].requires.all(func(value):return taught.has(value)):choices.append(id)
	# Stable insertion by educational role retains source order on equal ranks.
	var ordered: Array=[]
	for id in choices:
		var at:=ordered.size()
		while at>0 and _priority(remaining[id])<_priority(remaining[ordered[at-1]]):at-=1
		ordered.insert(at,id)
	return ordered

static func _priority(fact: Dictionary) -> int:
	if fact.get("foundation",false):return 0
	if fact.get("teaching_anchor",false):return 1
	return int({"concept":2,"formula":3,"misconception":4,"example":5,"application":6,"procedure":7}.get(fact.kind,6))

static func _topic_label(fact: Dictionary) -> String:
	var topic:=str(fact.get("focus",fact.get("topic",""))).strip_edges().replace("\n"," ")
	if topic.length()<4:topic="Understanding "+topic
	# Distinguish an actual practical or worked activity from a definition.
	if fact.kind=="procedure":topic=topic.left(84)+" — practical procedure"
	elif fact.kind=="example" and "worked step" in topic.to_lower():topic="Worked example"
	elif fact.kind=="formula":topic=topic.left(90)+" — formulas"
	return topic.left(110).strip_edges()

static func _unique_title(value: String,used: Dictionary) -> String:
	var title:=value.left(96).strip_edges()
	var base:=title
	var part:=1
	while used.has(title.to_lower()):
		part+=1
		title=base+" — part "+str(part)
	return title

static func _instruction_title(title: String,references: Array,facts: Dictionary) -> bool:
	# "Use Ohm's law" is a reasonable learning goal; exact procedural steps
	# are not. Require a different title for any imperative source excerpt.
	for id in references:
		var fact: Dictionary=facts[id]
		var source_text:=str(fact.text).strip_edges()
		if Sources.is_procedural_instruction(source_text) and (title==source_text or source_text.begins_with(title) and title.length()>=20):return true
	return false

static func _label(value: Variant, minimum: int, maximum: int) -> bool:
	return value is String and value==value.strip_edges() and value.length()>=minimum and value.length()<=maximum and "\n" not in value and "\r" not in value

static func _string_set(value: Variant, minimum: int, maximum: int) -> bool:
	if not value is Array or value.size()<minimum or value.size()>maximum:return false
	var seen:={}
	for item in value:
		if not item is String or item.is_empty() or seen.has(item):return false
		seen[item]=true
	return true

static func _same_set(value: Variant, expected: Array) -> bool:
	return _string_set(value,expected.size(),expected.size()) and expected.all(func(item):return item in value)

static func _relevant(label: String, source: String) -> bool:
	# Continuation numbering is display metadata, not an educational quantity.
	var continuation:=label.rfind(" — part ")
	if continuation>=0 and label.substr(continuation+8).is_valid_int():label=label.left(continuation)
	if label.trim_prefix("Explain and apply: ") in source:return true
	var tokens:=Sources.keywords(label)
	if tokens.is_empty():return false
	if not tokens.any(func(value):return value in source.to_lower()):return false
	var vocabulary:=Sources.keywords(source)
	var connective:=["understanding","introduction","fundamentals","basic","basics","meaning","purpose","reason","reasons","relationship","relationships","between","practical","application","applications","example","examples","worked","working","method","methods","step","steps","definition","definitions","interpret","interpretation","identify","describe","demonstrate","recognize","distinguish","relate","determine","express","evaluate","verify","reasoning","build","predict","prediction","comparison","compare","calculate","calculation","calculations","solve","solving","finding","derive","derivation","connect","connecting","check","checking","read","reading","use","using","term","terms","quantity","quantities","unit","units","result","results","simple","explanation","procedure","procedures","formulas","part"]
	for token in tokens:
		if token in connective:continue
		if not vocabulary.any(func(word):return _stem(word)==_stem(token)):return false
	# Titles and goals cannot inject an unsupported number or equation.
	var numbers:=RegEx.create_from_string("(?<![A-Za-z])[-+]?[0-9]+(?:\\.[0-9]+)?")
	var allowed_numbers:={}
	for found in numbers.search_all(source):allowed_numbers[found.get_string().to_float()]=true
	for found in numbers.search_all(label):
		if not allowed_numbers.has(found.get_string().to_float()):return false
	if "=" in label or "≠" in label or "≤" in label or "≥" in label:return false
	return true

static func _stem(word: String) -> String:
	if word.length()>6 and word.ends_with("ies"):return word.left(-3)+"y"
	for ending in ["ing","ed","ly","s"]:
		if word.length()>ending.length()+3 and word.ends_with(ending):
			var stem:=word.left(word.length()-ending.length())
			return stem.trim_suffix("e") if stem.length()>4 else stem
	if word.length()>4:return word.trim_suffix("e")
	return word

static func _failure(reason: String) -> Dictionary:return {"ok":false,"reason":reason}
