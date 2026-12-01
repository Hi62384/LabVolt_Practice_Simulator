extends RefCounted
## The lecture source model is an objective graph with authoritative content.
## facts is a compatibility projection of cohesive instructional packets used
## by narration receipts and assessment evidence, not extracted sentences.
const Catalog=preload("res://scripts/campus/academics/curriculum_objective_catalog.gd")
const Concepts=preload("res://scripts/campus/academics/curriculum_concept_catalog.gd")
const Anchors=preload("res://scripts/campus/academics/curriculum_teaching_anchors.gd")
const DEPTH={"concept":["plain_language_definition","meaning_and_purpose","technical_terms"],"formula":["variable_meanings","units_and_domain","relationship_and_origin"],"example":["givens_and_unknown","reason_for_each_operation","check_result_and_units"],"misconception":["identify_error","explain_correction"]}

static func supports(course: String,week: int) -> bool:
	return not Catalog.for_week(course,week).is_empty()

static func build(presentation: Dictionary,course: String,week: int,difficulty: int,version: int,extensions: Dictionary={}) -> Dictionary:
	var source:={"version":version,"objective_model":true,"predefined_curriculum":true,"course":course,"week":week,"kind":"lecture","content_week":week,
		"title":str(presentation.get("title",course)),"difficulty":difficulty,"source_reference":Concepts.source_reference(course,week,presentation.get("source",{})),
		"facts":[],"objectives":[],"prerequisites":[],"resources":{},"errors":Concepts.catalog_errors(),
		"reference_material":{"theory":str(presentation.get("theory","")),"formulas":str(presentation.get("formulas","")),
			"first_principles":Anchors.for_week(course,week),"course_objectives":presentation.get("objectives",[]),
			"practical_context":str(presentation.get("procedure",""))}}
	for term in presentation.get("prerequisites",presentation.get("progression",{}).get("requires",[])):
		source.prerequisites.append({"id":"known:"+str(term).sha256_text().left(12),"text":str(term)})
	var previous:=""
	for row in Catalog.for_week(course,week):
		var objective:=_objective(source,str(row[0]),str(row[1]),previous)
		var detail: Dictionary=Concepts.for_segment(course,week,str(row[0]))
		if detail.is_empty():
			source.errors.append("Missing predefined conceptual requirements: %s:%d:%s"%[course,week,str(row[0])])
			continue
		if not detail.get("concepts") is Array or detail.concepts.size()<2:
			source.errors.append("A predefined segment needs separate conceptual requirements: "+str(objective.id))
			continue
		objective.authoritative_overview=str(row[2])
		objective.variables_and_units=str(detail.get("variables_and_units",""))
		objective.prerequisite_fact_ids=[]
		objective.prerequisite_reference_ids=[]
		for prerequisite in detail.get("prerequisite_concepts",[]):
			var required_id:=str(prerequisite)
			if source.facts.any(func(fact):return fact.id==required_id):
				objective.prerequisite_fact_ids.append(required_id)
			elif required_id.begins_with("objective:%s:%d:"%[course,week]):
				source.errors.append("Unknown or forward prerequisite in "+str(objective.id)+": "+required_id)
			else:
				var parts:=required_id.split(":")
				if parts.size()>2 and parts[1]==course and int(parts[2])>week:
					source.errors.append("A prerequisite refers to a later course week: "+required_id);continue
				var reference:=Concepts.prerequisite_reference(required_id)
				if reference.is_empty():
					source.errors.append("Unknown prerequisite reference: "+required_id);continue
				if not source.prerequisites.any(func(item):return item.id==required_id):source.prerequisites.append(reference)
				objective.prerequisite_reference_ids.append(required_id)
		objective.prerequisite_knowledge=source.prerequisites.filter(func(item):return item.id in objective.prerequisite_reference_ids)
		for concept in detail.concepts:
			if not concept is Dictionary or not concept.get("slug") is String or not concept.get("title") is String or not concept.get("text") is String:
				source.errors.append("Malformed conceptual requirement in "+str(objective.id));continue
			_packet(source,objective,"concept",str(concept.text),{},concept)
		if row.size()>3:
			var formula_text:=str(row[3])
			if not objective.variables_and_units.is_empty():formula_text+="\nVariables, units and domain: "+objective.variables_and_units
			_packet(source,objective,"formula",formula_text,{}, {"slug":"relationships","title":"Relationships, derivation and units","variables_and_units":objective.variables_and_units})
		var formulas: Variant=detail.get("formula_requirements",[])
		if not formulas is Array:
			source.errors.append("Formula requirements must be an array: "+str(objective.id))
		else:
			for formula in formulas:
				if not formula is Dictionary or not formula.get("slug") is String or not formula.get("text") is String:
					source.errors.append("Malformed formula requirement in "+str(objective.id));continue
				_packet(source,objective,"formula",str(formula.text),{},formula)
		_packet(source,objective,"example",str(detail.get("application","")),{}, {"slug":"application","title":"Applying "+str(row[1]).to_lower()})
		_packet(source,objective,"misconception",str(detail.get("misconception","")),{}, {"slug":"misconception","title":"A common error and its correction"})
		previous=objective.id
	# Preserve complete authoritative worked examples, including ordered
	# mathematical solution steps, as a coherent final application objective.
	# No drawer, socket, button or worksheet procedure enters the lecture graph.
	var worked:=_worked(presentation)
	if not worked.text.is_empty():
		var objective:=_objective(source,"application","Worked application and interpretation",previous)
		objective.prerequisite_fact_ids=Concepts.application_prerequisites(course,week)
		if objective.prerequisite_fact_ids.is_empty():source.errors.append("The worked application lacks authored prerequisite concepts: "+str(objective.id))
		for required_id in objective.prerequisite_fact_ids:
			if not source.facts.any(func(fact):return fact.id==required_id):source.errors.append("The worked application has an unknown prerequisite: "+str(required_id))
		_packet(source,objective,"example",worked.text,worked.resources)
		previous=objective.id
	var misconceptions: Array=presentation.get("misconceptions",[])
	if not misconceptions.is_empty():
		var objective:=_objective(source,"misconceptions","Checking assumptions and common errors",previous)
		objective.prerequisite_fact_ids=source.facts.filter(func(fact):return fact.kind in ["concept","formula"]).map(func(fact):return fact.id)
		_packet(source,objective,"misconception","\n".join(misconceptions))
		previous=objective.id
	for topic: Dictionary in extensions.values():
		var objective:=_objective(source,"extension-"+str(topic.id),str(topic.title),previous)
		_packet(source,objective,"concept",str(topic.text))
		previous=objective.id
	if source.facts.size()<3:source.errors.append("The objective graph lacks sufficient authoritative instructional material.")
	# Difficulty is assessment metadata. Invalidate on actual educational
	# content, never on a teacher's settings or missing preview metadata.
	source.source_version=JSON.stringify({"version":version,"course":course,"week":week,"objectives":source.objectives,"facts":source.facts,"reference":source.reference_material,"prerequisites":source.prerequisites},"",true).sha256_text()
	return source

static func _objective(source: Dictionary,slug: String,title: String,previous: String) -> Dictionary:
	var id:="objective:%s:%d:%s"%[str(source.course),int(source.week),slug]
	var objective:={"id":id,"title":title,"text":"Explain and apply: "+title,"educational_intent":"Understand "+title.to_lower()+" and justify its application.",
		"purpose":"Understand "+title.to_lower()+" and explain the reason for each application.",
		"prerequisite_objective_ids":[] if previous.is_empty() else [previous],"previously_established_objective_ids":[] if previous.is_empty() else [previous],"prerequisite_knowledge":source.prerequisites.duplicate(true),"previously_established_concept_ids":source.facts.map(func(item):return item.id),"fact_ids":[],"required_concepts":[],"concept_requirements":[],"technical_terms":[],
		"conceptual_explanations":[],"formula_derivations":[],"worked_examples":[],"misconceptions":[],
		"completion_criteria":["Address each named concept, relationship, application and misconception through successfully delivered instruction or accessible material with a meaningful learning activity.","Keep delivery evidence separate from demonstrated student understanding; do not require a correct student answer to finish the segment."],
		"source_references":[source.source_reference,{"document":Concepts.PATH,"segment":"%s:%d:%s"%[str(source.course),int(source.week),slug]},{"document":"res://scripts/campus/academics/curriculum_objective_catalog.gd","segment":slug}],"visual_resources":[]}
	source.objectives.append(objective)
	return objective

static func _packet(source: Dictionary,objective: Dictionary,kind: String,body: String,resources: Dictionary={},detail: Dictionary={}) -> void:
	var content:=body.strip_edges()
	if content.is_empty():return
	var id:=str(objective.id)+":"+kind+":"+str(detail.get("slug",str(objective.fact_ids.size())))
	var dependencies: Array=objective.get("prerequisite_fact_ids",[]).duplicate()
	# Authored educational dependencies, not a chain of every source packet.
	# The fixed main-segment order is enforced separately by the curriculum.
	if kind=="concept":
		for prerequisite in detail.get("requires",[]):
			dependencies.append(str(objective.id)+":concept:"+str(prerequisite))
	elif kind=="formula":
		for requirement: Dictionary in objective.concept_requirements:
			if requirement.kind=="concept":dependencies.append(requirement.id)
		for prerequisite in detail.get("requires_formulas",[]):
			dependencies.append(str(objective.id)+":formula:"+str(prerequisite))
	else:
		for requirement: Dictionary in objective.concept_requirements:
			if requirement.kind in ["concept","formula"]:dependencies.append(requirement.id)
	var title:=str(detail.get("title",objective.title))
	var completion: Array[String]=[]
	match kind:
		"concept":completion.append("Explain "+title.to_lower()+" in accessible language, including its meaning and the relationship stated in the authoritative content.")
		"formula":completion.append("Explain the relationship and its origin, define variables, units and applicable conditions before substitution.")
		"example":completion.append("Present the stated application with reasoning and a check of the resulting interpretation or units.")
		"misconception":completion.append("State the mistaken assumption and explain the supplied correction.")
	var fact:={"id":id,"text":content,"kind":kind,"title":title,"topic":objective.title,"focus":objective.title,
		"concepts":[id],"requires":dependencies,"established":objective.get("prerequisite_reference_ids",[]).duplicate(),"objective_ids":[objective.id],
		"technical_terms":[title],"completion_criteria":completion,"source_references":objective.source_references.duplicate(true),
		"variables_and_units":str(detail.get("variables_and_units",objective.get("variables_and_units",""))),
		"depth":DEPTH[kind].duplicate(),"resources":resources.duplicate(true),"teaching_anchor":kind=="concept","objective_packet":true}
	source.facts.append(fact)
	objective.fact_ids.append(id)
	objective.required_concepts.append(id)
	# Both are immutable views of the same authored requirement. Do not allocate
	# a second deep graph of text and references for every curriculum concept.
	objective.concept_requirements.append(fact)
	if title not in objective.technical_terms:objective.technical_terms.append(title)
	match kind:
		"concept":objective.conceptual_explanations.append(content)
		"formula":objective.formula_derivations.append(content)
		"example":objective.worked_examples.append(content)
		"misconception":objective.misconceptions.append(content)
	if not resources.is_empty():
		source.resources[id]=resources.duplicate(true)
		objective.visual_resources.append(resources.duplicate(true))

static func _worked(presentation: Dictionary) -> Dictionary:
	var example: Variant=presentation.get("worked","")
	var text_value:=""
	var resources:={}
	if example is String:
		text_value=example.strip_edges()
	elif example is Dictionary:
		var lines: Array[String]=[str(example.get("prompt",""))]
		for step in example.get("steps",[]):
			lines.append(str(step.get("text","") if step is Dictionary else step))
		text_value="\n".join(lines).strip_edges()
		resources.diagram=example.get("diagram",{})
	if text_value.is_empty() and not presentation.get("worked_examples",[]).is_empty():
		var example_data: Dictionary=presentation.worked_examples[0]
		var lines: Array[String]=[str(example_data.get("prompt",""))]
		for step in example_data.get("steps",[]):lines.append(str(step.get("text","") if step is Dictionary else step))
		text_value="\n".join(lines).strip_edges()
		resources.diagram=example_data.get("diagram",{})
	if resources.get("diagram",{}).is_empty() and presentation.get("diagram",{}) is Dictionary:
		resources.diagram=presentation.get("diagram",{})
	return {"text":text_value,"resources":resources}
