extends RefCounted
## The model authors topics and grouping. Every teachable technical statement
## is reconstructed from host-owned sources, never accepted as an AI assertion.
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const TeachingActions=preload("res://scripts/campus/academics/teaching_actions.gd")
const VERSION:=3
const MAX_RESPONSE_BYTES:=160000
const MAX_SEGMENTS:=128
const MAX_FACTS_PER_SEGMENT:=8
const CAPABILITIES:=["explain","analogy","write_board","draw_board","work_example","static_slide","comparison","misconception","personal_story","check","directed_question","prediction","teacher_example","physical_demo"]

static func prompt(source: Dictionary, _preferences: Dictionary={}, _specialty: Dictionary={}) -> String:
	var material:=source.duplicate(true)
	material.erase("resources")
	material.erase("errors")
	for fact: Dictionary in material.get("facts",[]):
		fact.erase("resources")
	return """Organize this shared course/week curriculum into small coherent topics, from foundational concepts to technical applications. Include every required fact exactly once, in prerequisite order, including within a topic. Use 1–8 connected facts per topic; do not combine unrelated topics. Do not add new facts or teacher-specific topics. Titles and learning goals are descriptive labels only; never introduce equations, numbers, or technical claims not present in the selected facts.
Return compact JSON: {"version":3,"source_version":"exact supplied source_version","segments":[{"title":"A concise topic title","learning_objective":"Describe the selected facts","fact_ids":["fact:..."]}]}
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
			available_text+=" "+str(fact.text)+" "+str(fact.topic)
			for objective in fact.objective_ids:
				if objective not in objectives:objectives.append(objective)
			for tag in fact.depth:
				if tag not in depth:depth.append(tag)
		# Legacy optional material is not part of the shared curriculum.
		if not mandatory:continue
		var first: Dictionary=facts[references[0]]
		var title:=str(value.get("title","")).strip_edges()
		var goal:=str(value.get("learning_objective","")).strip_edges()
		if not _label(title,4,110) or not _relevant(title,available_text) or titles.has(title.to_lower()):title=str(first.text).left(110).strip_edges()
		if titles.has(title.to_lower()):title=str(first.text).right(110).strip_edges()
		if not _label(goal,12,360) or not _relevant(goal,available_text):goal="Explain and apply: "+str(first.text).left(320).strip_edges()
		titles[title.to_lower()]=true
		for id in references:seen[id]=true
		segments.append({"id":"topic-"+str(segments.size())+"-"+str(references[0]).sha256_text().left(8),
			"title":title,"learning_objective":goal,"fact_ids":references.duplicate(),"objectives":objectives,
			"prerequisites":[],"educational_depth":depth,"completion_requirements":references.duplicate(),
			"capabilities":TeachingActions.capabilities(CAPABILITIES),"mandatory":true})
	var recipe:={"version":VERSION,"source_version":source.get("source_version",""),"segments":segments}
	return validate(JSON.stringify(recipe),source)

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
		# Titles are presentation labels, not knowledge identities. Distinct
		# validated facts may have the same truncated source-owned title.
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
			available_text+=" "+str(fact.text)+" "+str(fact.topic)
			for depth in fact.depth:
				if depth not in required_depth:required_depth.append(depth)
			for objective_id in fact.objective_ids:
				if objective_id not in required_objectives:required_objectives.append(objective_id)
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
		result.append(_stage(segment,facts,required_prerequisites,required_objectives,required_depth,index))
	if seen.size()!=facts.size():
		var missing: Array=facts.keys().filter(func(id):return not seen.has(id))
		return _failure("The curriculum omits required facts: "+", ".join(missing))
	if covered.size()!=source.objectives.size():return _failure("The curriculum omits a weekly learning objective.")
	if supplemental>maxi(1,floori(float(result.size()-supplemental)/5.)):return _failure("Supplementary material dominates the curriculum.")
	return {"ok":true,"stages":result,"recipe":raw,"source_version":source.source_version,"required_fact_count":facts.size(),"objective_count":source.objectives.size()}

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
				var same_topic: bool=not str(fact.get("topic","")).is_empty() and fact.topic==prior.get("topic","")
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

static func local_recipe(source: Dictionary, variation: int=0) -> Dictionary:
	# Offline recovery uses the same dependency graph and validator. This is
	# explicitly local provenance, never reported as a generated AI curriculum.
	var remaining:=Sources.index(source)
	var taught:={}
	var ordered: Array=[]
	var rng:=RandomNumberGenerator.new();rng.seed=variation
	while not remaining.is_empty():
		var choices: Array=[]
		for id in remaining:
			if remaining[id].requires.all(func(value):return taught.has(value)):choices.append(id)
		if choices.is_empty():return {}
		var chosen: String=choices[rng.randi_range(0,choices.size()-1)]
		ordered.append(remaining[chosen]);taught[chosen]=true;remaining.erase(chosen)
	var segments: Array=[]
	var cursor:=0
	while cursor<ordered.size():
		var first: Dictionary=ordered[cursor]
		var selected: Array=[first]
		cursor+=1
		while cursor<ordered.size() and selected.size()<3:
			var next: Dictionary=ordered[cursor]
			if first.topic!=next.topic or first.kind!=next.kind or first.get("foundation",false) or next.get("foundation",false):break
			selected.append(next);cursor+=1
		var ids: Array=[];var objectives: Array=[];var depth: Array=[]
		for fact: Dictionary in selected:
			ids.append(fact.id)
			for value in fact.objective_ids:
				if value not in objectives:objectives.append(value)
			for value in fact.depth:
				if value not in depth:depth.append(value)
		var title:=str(first.text).left(110).strip_edges()
		segments.append({"id":"local-"+str(segments.size())+"-"+str(first.id).sha256_text().left(8),"title":title,
			"learning_objective":"Explain and apply: "+str(first.text).left(320),"fact_ids":ids,"objectives":objectives,"prerequisites":[],"educational_depth":depth,
			"completion_requirements":ids.duplicate(),"capabilities":["explain","write_board","work_example","analogy","check","directed_question","static_slide","misconception","comparison","personal_story","teacher_example","prediction","draw_board","physical_demo"],"mandatory":true})
	return {"version":VERSION,"source_version":source.get("source_version",""),"segments":segments}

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
	if label.trim_prefix("Explain and apply: ") in source:return true
	var tokens:=Sources.keywords(label)
	if tokens.is_empty():return false
	if not tokens.any(func(value):return value in source.to_lower()):return false
	var vocabulary:=Sources.keywords(source)
	var connective:=["understanding","introduction","fundamentals","basic","basics","meaning","purpose","reason","reasons","relationship","relationships","between","practical","application","applications","example","examples","worked","working","method","methods","step","steps","definition","definitions","interpret","interpretation","identify","describe","demonstrate","recognize","distinguish","relate","determine","express","evaluate","verify","reasoning","build","predict","prediction","comparison","compare","calculate","calculation","calculations","solve","solving","finding","derive","derivation","connect","connecting","check","checking","read","reading","use","using","term","terms","quantity","quantities","unit","units","result","results","simple","explanation"]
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
