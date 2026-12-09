extends RefCounted
## Shared-model declarations and conservative legacy relationship discovery.
## This module never corrects a formula, assumes a subject, or awards approval.
## Rules compare evaluated production geometry/readouts with the shared model.
const Formula=preload("res://scripts/procedural_animation/formula.gd")

static func compact(expression: String) -> String:
	var words:=PackedStringArray()
	for word in Formula.token.search_all(expression):words.append(word.get_string())
	var result: String="".join(words)
	while result.begins_with("(") and result.ends_with(")"):
		var depth:=0
		var enclosing:=true
		for index in result.length()-1:
			if result[index]=="(":depth+=1
			elif result[index]==")":depth-=1
			if depth==0:enclosing=false;break
		if not enclosing:break
		result=result.substr(1,result.length()-2)
	return result

static func substitute(expression: String,source: String,target: String) -> String:
	return RegEx.create_from_string("(?<![A-Za-z0-9_])"+source+"(?![A-Za-z0-9_])").sub(expression,target,true)

## Only syntactically identical formulas with an explicit constant unit scale
## are linked automatically. No numerical curve-fitting or topic heuristics.
static func proportional(expression: String,reference: String) -> float:
	var actual:=compact(expression)
	var wanted:=compact(reference)
	if actual==wanted:return 1.
	var number:="([+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?)"
	var prefix:=RegEx.create_from_string("^"+number+"\\*(.+)$").search(actual)
	if prefix!=null and compact(prefix.get_string(2))==wanted:return float(prefix.get_string(1))
	var suffix:=RegEx.create_from_string("^(.+)\\*"+number+"$").search(actual)
	if suffix!=null and compact(suffix.get_string(1))==wanted:return float(suffix.get_string(2))
	var division:=RegEx.create_from_string("^(.+)/"+number+"$").search(actual)
	if division!=null and compact(division.get_string(1))==wanted and float(division.get_string(2))!=0.:return 1./float(division.get_string(2))
	return NAN

static func unrotated(object: Dictionary,objects: Dictionary) -> bool:
	var current:=object
	var depth:=0
	while true:
		if current.has("follow") or current.has("anchor") or absf(float(current.get("rotation",0.)))>.00001 or not current.get("presentation_group",false) and absf(float(current.get("scale",1.))-1.)>.00001:return false
		for field in ["rotation","scale"]:
			if field=="scale" and current.get("presentation_group",false):continue
			if current.get("bindings",{}).has(field) or current.get("tracks",{}).has(field):return false
		var parent:=str(current.get("parent",""))
		if parent.is_empty():return true
		depth+=1
		if depth>4 or not objects.has(parent):return false
		current=objects[parent]
	return false

static func rules(scene: Dictionary) -> Array:
	var rules: Array=scene.get("relations",[]).duplicate(true)
	var objects: Dictionary={}
	for item: Dictionary in scene.objects:objects[item.id]=item
	for item: Dictionary in scene.objects:
		if item.has("quantity"):
			var quantity: Dictionary=item.quantity
			rules.append({"id":"quantity:"+str(item.id),"target":{"object":item.id,"channel":quantity.channel},"expected":quantity.name,"factor":quantity.get("scale",1.),"offset":quantity.get("offset",0.),"tolerance":quantity.get("tolerance",.01),"relative_tolerance":.001,"origin":"declared_quantity","meaning":"Displayed encoding of shared quantity "+str(quantity.name)})
		if item.type=="graph" and item.has("model"):
			rules.append({"id":"model:"+str(item.id),"target":{"object":item.id,"channel":"cursor_y"},"expected":item.model.quantity,"tolerance":.001,"relative_tolerance":.001,"origin":"shared_graph_model","meaning":"Instantaneous graph marker must agree with the live shared model."})
			var axis:=str(item.model.get("argument","sim_t"))
			if axis not in ["t","sim_t"]:
				rules.append({"id":"model_axis:"+str(item.id),"target":{"object":item.id,"channel":"cursor_argument"},"expected":axis,"tolerance":.001,"relative_tolerance":.001,"origin":"shared_graph_axis","meaning":"The graph cursor uses the actual shared independent quantity, not an unrelated time."})
	# Historic documents remain playable with unchanged cursor semantics. A
	# mathematically identical graph and scalar/vector establish an unambiguous
	# relationship, so a wrong cursor cannot escape by omitting relations.
	var inferred:=0
	for graph: Dictionary in scene.objects:
		if graph.type!="graph" or graph.has("model") or graph.has("x_function") or not graph.has("marker") or not graph.get("function") is String or "u" not in Formula.references(graph.function):continue
		if not graph.get("bindings",{}).get("cursor") is String:continue
		var clocks: Array=[]
		for clock in ["sim_t","t"]:
			if clock in Formula.references(graph.bindings.cursor):clocks.append(clock)
		if clocks.size()!=1:continue
		var reference:=substitute(graph.function,"u",str(clocks[0]))
		for object: Dictionary in scene.objects:
			var channel:=""
			var expression:=""
			if object.type=="value" and object.get("bindings",{}).get("value") is String:
				channel="value";expression=object.bindings.value
			elif object.type in ["line","arrow"] and unrotated(object,objects):
				if object.get("bindings",{}).get("width") is String and float(object.get("height",72.))==0. and not object.get("bindings",{}).has("height") and not object.get("tracks",{}).has("height"):
					channel="vector_x";expression=object.bindings.width
				elif object.get("bindings",{}).get("height") is String and float(object.get("width",120.))==0. and not object.get("bindings",{}).has("width") and not object.get("tracks",{}).has("width"):
					channel="vector_y";expression=object.bindings.height
			if channel.is_empty():continue
			var factor:=proportional(expression,reference)
			if not is_finite(factor) or absf(factor)<.000001 or absf(factor)>1000000.:continue
			if rules.any(func(rule):return rule.target.get("object")==graph.id and rule.get("source",{}).get("object")==object.id):continue
			rules.append({"id":"inferred:"+str(inferred),"target":{"object":graph.id,"channel":"cursor_y"},"source":{"object":object.id,"channel":channel},"factor":1./factor,"tolerance":.001,"relative_tolerance":.001,"origin":"identical_legacy_formula","meaning":"Graph formula and displayed quantity are token-identical after explicit clock substitution and constant unit scaling."})
			inferred+=1
			if inferred>=16:return rules
	return rules
