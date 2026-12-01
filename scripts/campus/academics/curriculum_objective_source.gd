extends RefCounted
## The lecture source model is an objective graph with authoritative content.
## facts is a compatibility projection of cohesive instructional packets used
## by narration receipts and assessment evidence, not extracted sentences.
const Catalog=preload("res://scripts/campus/academics/curriculum_objective_catalog.gd")
const Anchors=preload("res://scripts/campus/academics/curriculum_teaching_anchors.gd")
const DEPTH={"concept":["plain_language_definition","meaning_and_purpose","technical_terms"],"formula":["variable_meanings","units_and_domain","relationship_and_origin"],"example":["givens_and_unknown","reason_for_each_operation","check_result_and_units"],"misconception":["identify_error","explain_correction"]}

static func supports(course: String,week: int) -> bool:
	return not Catalog.for_week(course,week).is_empty()

static func build(presentation: Dictionary,course: String,week: int,difficulty: int,version: int,extensions: Dictionary={}) -> Dictionary:
	var source:={"version":version,"objective_model":true,"course":course,"week":week,"kind":"lecture","content_week":week,
		"title":str(presentation.get("title",course)),"difficulty":difficulty,"source_reference":presentation.get("source",{}),
		"facts":[],"objectives":[],"prerequisites":[],"resources":{},"errors":[],
		"reference_material":{"theory":str(presentation.get("theory","")),"formulas":str(presentation.get("formulas","")),
			"first_principles":Anchors.for_week(course,week),"course_objectives":presentation.get("objectives",[]),
			"practical_context":str(presentation.get("procedure",""))}}
	for term in presentation.get("prerequisites",presentation.get("progression",{}).get("requires",[])):
		source.prerequisites.append({"id":"known:"+str(term).sha256_text().left(12),"text":str(term)})
	var previous:=""
	for row in Catalog.for_week(course,week):
		var objective:=_objective(source,str(row[0]),str(row[1]),previous)
		_packet(source,objective,"concept",str(row[2]))
		if row.size()>3:_packet(source,objective,"formula",str(row[3]))
		previous=objective.id
	# Preserve complete authoritative worked examples, including ordered
	# mathematical solution steps, as a coherent final application objective.
	# No drawer, socket, button or worksheet procedure enters the lecture graph.
	var worked:=_worked(presentation)
	if not worked.text.is_empty():
		var objective:=_objective(source,"application","Worked application and interpretation",previous)
		_packet(source,objective,"example",worked.text,worked.resources)
		previous=objective.id
	var misconceptions: Array=presentation.get("misconceptions",[])
	if not misconceptions.is_empty():
		var objective:=_objective(source,"misconceptions","Checking assumptions and common errors",previous)
		_packet(source,objective,"misconception","\n".join(misconceptions))
		previous=objective.id
	for topic: Dictionary in extensions.values():
		var objective:=_objective(source,"extension-"+str(topic.id),str(topic.title),previous)
		_packet(source,objective,"concept",str(topic.text))
		previous=objective.id
	if source.facts.size()<3:source.errors.append("The objective graph lacks sufficient authoritative instructional material.")
	source.source_version=JSON.stringify({"version":version,"course":course,"week":week,"difficulty":difficulty,"objectives":source.objectives,"facts":source.facts,"reference":source.reference_material,"prerequisites":source.prerequisites},"",true).sha256_text()
	return source

static func _objective(source: Dictionary,slug: String,title: String,previous: String) -> Dictionary:
	var id:="objective:%s:%d:%s"%[str(source.course),int(source.week),slug]
	var objective:={"id":id,"title":title,"text":"Explain and apply: "+title,"educational_intent":"Understand "+title.to_lower()+" and justify its application.",
		"prerequisite_objective_ids":[] if previous.is_empty() else [previous],"fact_ids":[],"required_concepts":[slug],
		"conceptual_explanations":[],"formula_derivations":[],"worked_examples":[],"misconceptions":[],
		"completion_criteria":["Deliver the objective's instructional packets with their explanation or demonstrated application."],
		"source_references":[source.source_reference],"visual_resources":[]}
	source.objectives.append(objective)
	return objective

static func _packet(source: Dictionary,objective: Dictionary,kind: String,body: String,resources: Dictionary={}) -> void:
	var content:=body.strip_edges()
	if content.is_empty():return
	var id:=str(objective.id)+":"+kind+":"+str(objective.fact_ids.size())
	var dependencies: Array=[]
	if not source.facts.is_empty():dependencies.append(source.facts.back().id)
	var fact:={"id":id,"text":content,"kind":kind,"topic":objective.title,"focus":objective.title,
		"concepts":objective.required_concepts.duplicate(),"requires":dependencies,"established":[],"objective_ids":[objective.id],
		"depth":DEPTH[kind].duplicate(),"resources":resources.duplicate(true),"teaching_anchor":kind=="concept","objective_packet":true}
	source.facts.append(fact)
	objective.fact_ids.append(id)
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
	elif not presentation.get("worked_examples",[]).is_empty():
		pass
	if text_value.is_empty() and not presentation.get("worked_examples",[]).is_empty():
		var example_data: Dictionary=presentation.worked_examples[0]
		var lines: Array[String]=[str(example_data.get("prompt",""))]
		for step in example_data.get("steps",[]):lines.append(str(step.get("text","") if step is Dictionary else step))
		text_value="\n".join(lines).strip_edges()
		resources.diagram=example_data.get("diagram",{})
	if resources.get("diagram",{}).is_empty() and presentation.get("diagram",{}) is Dictionary:
		resources.diagram=presentation.get("diagram",{})
	return {"text":text_value,"resources":resources}
