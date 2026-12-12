extends RefCounted
## Normalize declared quantity identifiers once, with collision checks and
## exact reference rewriting. Spoken text, labels, object IDs and arithmetic
## punctuation are never reinterpreted as quantity names.
const Formula=preload("res://scripts/procedural_animation/formula.gd")
const REFERENCES: Array=["quantity","model","argument","voltage","peak_voltage","current","resistance","energy","charge","numerator","denominator","result"]
const EXPRESSIONS: Array=["expression","function"]

static func _canonical(name: String) -> String:
	var stripped:=name.strip_edges()
	# A hyphen may be subtraction in a valid expression; do not guess.
	if RegEx.create_from_string("^[A-Za-z][A-Za-z0-9_]*(?:[ \\t]+[A-Za-z0-9_]+)*$").search(stripped)==null:return ""
	var result:=RegEx.create_from_string("[ \\t]+").sub(stripped.to_lower(),"_",true)
	return result if result.length()<=64 else ""

static func _formula(source: String,mapping: Dictionary) -> String:
	var result:=source
	var names: Array=mapping.keys()
	names.sort_custom(func(a,b):return str(a).length()>str(b).length())
	for name in names:
		var words: String="\\s+".join(str(name).strip_edges().replace("\t"," ").split(" ",false))
		var pattern:=RegEx.create_from_string("(?<![A-Za-z0-9_])(?i:"+words+")(?![A-Za-z0-9_])")
		result=pattern.sub(result,str(mapping[name]),true)
	return result

static func _reference(value: String,mapping: Dictionary) -> String:
	for name in mapping:
		if value.strip_edges().to_lower()==str(name).strip_edges().to_lower():return str(mapping[name])
	return value

static func _rewrite(value: Variant,mapping: Dictionary,context: String="") -> Variant:
	if value is Dictionary:
		for field in value:
			var child: Variant=value[field]
			if child is String:
				if field in REFERENCES or (field=="name" and context=="quantity"):value[field]=_reference(child,mapping)
				elif field in EXPRESSIONS or context=="bindings":value[field]=_formula(child,mapping)
			elif child is Array and field=="values":
				for i in child.size():
					if child[i] is String:child[i]=_reference(child[i],mapping)
			else:value[field]=_rewrite(child,mapping,str(field))
	elif value is Array:
		for i in value.size():value[i]=_rewrite(value[i],mapping,context)
	return value

static func normalize(source: Dictionary,changes: Array) -> void:
	if not source.get("model") is Dictionary:return
	var model: Dictionary=source.model
	var mapping: Dictionary={};var occupied: Dictionary={}
	for section in ["parameters","derived"]:
		if not model.get(section,{}) is Dictionary:return
		for key in model.get(section,{}):
			if not (key is String or key is StringName):return
			var name: String=str(key)
			var canonical:=_canonical(name)
			if canonical.is_empty():return
			if occupied.has(canonical):return
			occupied[canonical]=name
			if canonical!=name:
				if canonical in ["t","u","pi","tau","sim_t"]+Formula.FUNCTIONS:return
				mapping[name]=canonical
	if mapping.is_empty():return
	for section in ["parameters","derived"]:
		if not model.has(section):continue
		var renamed: Dictionary={}
		for key in model[section]:renamed[str(mapping.get(str(key),str(key)))]=model[section][key]
		model[section]=renamed
	_rewrite(source,mapping)
	changes.append({"kind":"canonical_quantity_identifiers","mapping":mapping.duplicate(),"reason":"Case and word spacing only; collision-checked declarations, references and numeric expressions stay synchronized."})
