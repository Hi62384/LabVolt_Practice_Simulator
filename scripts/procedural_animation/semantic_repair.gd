extends RefCounted
## Deterministic presentation aliases and exact-field semantic repair.
## No repair can award approval. The complete replacement scene is validated
## again, and a reviewer must independently approve it.
const Authoring=preload("res://scripts/procedural_animation/authoring_normalization.gd")
const Annotations=preload("res://scripts/procedural_animation/semantic_annotations.gd")
const Contract=preload("res://scripts/procedural_animation/semantic_authoring_contract.gd")
const MAX_PATCH_FIELDS:=8
const OBJECT_FIELDS=Contract.OBJECT_FIELDS
const PART_FIELDS:=["shape","size","relative_size","inside","attach","beside","side","clearance","rotation","material","count","axis","radius","profile","outline","points","turns","teeth","wall","opening","surface","vertices","triangles","morph_vertices","bindings","cut","pivot","skin","petals","wings"]
const BEAT_FIELDS=Contract.BEAT_FIELDS
const LAYOUT_CODES:=["layout","overlap","unintended_overlap","geometry_clipping","clipping","label_overlap","label_ink_obstruction","annotation","readability","graph_plot_size","graph_annotation_overflow","rendered_text_size","label_clipping","visibility"]
const CONTENT_CODES:=["physical_accuracy","wrong_formula","quantity_mismatch","motion_mismatch","missing_visual","incorrect_geometry","wrong_relationship","incorrect_motion","incorrect_quantity","scientific_error","model_mismatch","graph_mismatch","incorrect_connection"]

static func _fail(message: String) -> Dictionary:
	return {"ok":false,"error":message}

static func _record(changes: Array,field: String,kind: String) -> void:
	changes.append({"field":field,"kind":kind})

static func _refs(value: Variant) -> Variant:
	if value is String:return [value]
	if not value is Array or not value.all(func(id):return id is String):return value
	var unique: Array=[]
	for id in value:
		if id not in unique:unique.append(id)
	return unique

static func normalize(source: Dictionary) -> Dictionary:
	var result:=source.duplicate(true)
	var changes: Array=[]
	# The provider's non-strict schema sometimes emits empty optional fields.
	# Empty raw_scene is not a request to replace an actual semantic scene.
	if result.get("raw_scene") is Dictionary and result.raw_scene.is_empty() and result.get("objects") is Array and not result.objects.is_empty():
		result.erase("raw_scene");_record(changes,"raw_scene","empty_optional_scene")
	var objects: Variant=result.get("objects",[])
	if objects is Array:
		for index in objects.size():
			var object: Variant=objects[index]
			if not object is Dictionary:continue
			var field: String="objects[%d]"%index
			if object.get("shape") in ["line","path","arrow"] and object.get("size") is Array and object.size.size()==2:
				var before: Array=object.size.duplicate()
				for axis in 2:
					var v: Variant=object.size[axis]
					if (v is float or v is int) and float(v)>=.025 and float(v)<.06:object.size[axis]=.06
				if before!=object.size:changes.append({"field":field+".size","kind":"minimum_visible_stroke","before":before,"after":object.size.duplicate()})
			if object.get("hidden") is bool and result.get("beats") is Array:
				var initial: bool=object.hidden
				if not initial or result.beats.any(func(beat):return beat is Dictionary and beat.get("show") is Array and object.get("id") in beat.show):
					object.erase("hidden");_record(changes,field+".hidden","visibility_from_declared_reveal")
			if object.has("appearance") and not object.has("material") and object.appearance is String:
				object.material=object.appearance;object.erase("appearance");_record(changes,field+".material","appearance_alias")
			if object.get("shape") is String and object.shape=="circle":
				object.shape="sphere";_record(changes,field+".shape","centered_circle_alias")
			if object.get("shape") is String and object.shape=="particle":
				object.shape="sphere";_record(changes,field+".shape","single_particle_glyph")
			if object.get("shape") is String and object.shape=="particles":
				for property in ["carrier","motion"]:
					if not object.has(property):continue
					var before: Variant=object[property]
					var canonical: Variant=Authoring.particle_alias(property,before)
					if canonical!=before:
						object[property]=canonical
						changes.append({"field":field+"."+property,"kind":"particle_vocabulary_alias","before":before,"after":canonical})
			if object.get("align") is String and object.align=="center" and (object.has("inside") or object.has("around")):
				object.erase("align");_record(changes,field+".align","implicit_center_alignment")
			if object.get("distribute") is String and str(object.distribute).begins_with("around ") and not object.has("around") and not ["inside","attach","beside","above","below","left","right"].any(func(name):return object.has(name)):
				var target:=str(object.distribute).trim_prefix("around ").strip_edges()
				if not target.is_empty():
					object.around=target;object.erase("distribute");_record(changes,field+".around","radial_distribution_alias")
	var beats: Variant=result.get("beats",[])
	if beats is Array:
		for index in beats.size():
			var beat: Variant=beats[index]
			if not beat is Dictionary:continue
			for key in ["focus","show","hide"]:
				if not beat.has(key):continue
				var next: Variant=_refs(beat[key])
				if JSON.stringify(next)!=JSON.stringify(beat[key]):
					beat[key]=next;_record(changes,"beats[%d].%s"%[index,key],"canonical_unique_references")
			if beat.get("annotations") is Dictionary:
				beat.annotations=[beat.annotations];_record(changes,"beats[%d].annotations"%index,"single_annotation_alias")
			if beat.get("annotations") is Array:
				var unique: Array=[]
				for annotation in beat.annotations:
					if annotation not in unique:unique.append(annotation)
				if unique.size()!=beat.annotations.size():
					beat.annotations=unique;_record(changes,"beats[%d].annotations"%index,"identical_annotation_deduplication")
				for annotation_index in beat.annotations.size():
					var annotation: Variant=beat.annotations[annotation_index]
					if annotation is Dictionary:Annotations.normalize(annotation,result.get("model",{}),"beats[%d].annotations[%d]"%[index,annotation_index],changes)
			if beat.get("actions") is Array and not result.has("raw_scene"):
				var actions: Array=[]
				for action in beat.actions:
					var target: Variant=null
					if action is Dictionary and action.size()==1 and action.get("highlight") is String:target=action.highlight
					elif action is Dictionary and action.size()==2 and action.get("op") is String and action.op=="highlight" and action.get("target") is String:target=action.target
					if target!=null and beat.get("focus",[]) is Array:
						var focus: Array=beat.get_or_add("focus",[])
						if target not in focus:focus.append(target)
						_record(changes,"beats[%d].focus"%index,"highlight_as_semantic_focus")
					else:actions.append(action)
				if actions.size()!=beat.actions.size():beat.actions=actions
	Contract.normalize(result,changes)
	return {"source":result,"changes":changes}

static func _find(source: Dictionary,section: String,id: String) -> Dictionary:
	if section=="panel":
		for row in source.get("director",{}).get("panels",[]):
			if row is Dictionary and row.get("id")==id:return row
	elif section=="object":
		for row in source.get("objects",[]):
			if row is Dictionary and row.get("id")==id:return row
	elif section=="part":
		var slash:=id.find("/")
		if slash<1:return {}
		var panel:=_find(source,"object",id.left(slash))
		var geometry: Variant=panel.get("geometry",{})
		if geometry is Dictionary and geometry.get("parts",[]) is Array:
			for row in geometry.parts:
				if row is Dictionary and row.get("id")==id.substr(slash+1):return row
	elif section=="beat" and id.begins_with("beat") and id.substr(4).is_valid_int():
		var index:=int(id.substr(4))-1
		var beats: Variant=source.get("beats",[])
		if beats is Array and index>=0 and index<beats.size() and beats[index] is Dictionary:return beats[index]
	elif section=="annotation":
		var matched:=RegEx.create_from_string("^beat([1-9][0-9]*)/annotation([1-9][0-9]*)$").search(id)
		if matched==null:return {}
		var beat_index:=int(matched.get_string(1))-1
		var annotation_index:=int(matched.get_string(2))-1
		var beats: Variant=source.get("beats",[])
		if not beats is Array or beat_index>=beats.size() or not beats[beat_index] is Dictionary:return {}
		var labels: Variant=beats[beat_index].get("annotations",[])
		if not labels is Array or annotation_index>=labels.size() or not labels[annotation_index] is Dictionary:return {}
		return labels[annotation_index]
	elif section=="link" and id.begins_with("link") and id.substr(4).is_valid_int():
		var index:=int(id.substr(4))-1
		var links: Variant=source.get("links",[])
		if links is Array and index>=0 and index<links.size() and links[index] is Dictionary:return links[index]
	elif section=="derived":
		var model: Variant=source.get("model",{})
		if model is Dictionary and model.get("derived",{}) is Dictionary and model.get("derived",{}).get(id) is Dictionary:return model.derived[id]
	return {}

static func _field_allowed(source: Dictionary,target: Dictionary,layout_only: bool) -> bool:
	if target.keys().any(func(key):return key not in ["section","id","field"]):return false
	for key in ["section","id","field"]:
		if not target.get(key) is String or str(target[key]).is_empty():return false
	var section: String=target.section
	var id: String=target.id
	var field: String=target.field
	var row:=_find(source,section,id)
	if row.is_empty():return false
	if section=="panel":return not layout_only and field=="options" and row.get("options") is Dictionary
	if section=="beat":
		if field not in BEAT_FIELDS:return false
		return not layout_only or field in ["focus","show","hide","annotations","view"]
	if section=="annotation":return field in (["text","target"] if layout_only else ["quantity","unit","text","target"])
	if section=="link":return not layout_only and field in ["route","from_socket","to_socket"]
	if section=="derived":return not layout_only and field in ["expression","unit","min","max"] and row.has(field)
	if section not in ["object","part"]:return false
	if layout_only:
		if section=="object" and field in ["side","clearance"] and ["beside","above","below","left","right"].any(func(key):return row.has(key)):
			return field=="clearance" or row.has("beside")
		return section=="object" and field=="label"
	return field in (OBJECT_FIELDS if section=="object" else PART_FIELDS)

static func _add(scope: Array,source: Dictionary,target: Dictionary,layout_only: bool,reason: String) -> void:
	if scope.size()>=MAX_PATCH_FIELDS or not _field_allowed(source,target,layout_only):return
	if scope.any(func(row):return row.target==target):return
	scope.append({"target":target.duplicate(true),"reason":reason.left(400)})

static func scope(source: Dictionary,receipt: Dictionary,outcome: Dictionary) -> Array:
	var allowed: Array=[]
	for issue in receipt.get("layout_check",{}).get("issues",[]):
		if not issue is Dictionary or issue.get("code")!="unintended_overlap":continue
		var ids: Variant=issue.get("field",[])
		if not ids is Array:continue
		for id in ids:
			if not id is String:continue
			_add(allowed,source,{"section":"object","id":id,"field":"clearance"},true,str(issue.get("message","Unintended overlap")))
	for entry in outcome.get("review_findings",[]):
		if not entry is Dictionary or not entry.get("finding") is Dictionary:continue
		var finding: Dictionary=entry.finding
		var code:=str(finding.get("code",""))
		var target: Variant=finding.get("semantic_field")
		if not target is Dictionary or not finding.get("reason") is String or str(finding.reason).length()<10:continue
		if code not in LAYOUT_CODES and code not in CONTENT_CODES:continue
		_add(allowed,source,target,code in LAYOUT_CODES,str(finding.reason))
	return allowed

static func _annotation_address(field: String) -> Dictionary:
	var matched:=RegEx.create_from_string("^beats\\[([0-9]+)\\]\\.annotations\\[([0-9]+)\\]\\.(quantity|unit|text|target)$").search(field)
	if matched==null:return {}
	return {"section":"annotation","id":"beat%d/annotation%d"%[int(matched.get_string(1))+1,int(matched.get_string(2))+1],"field":matched.get_string(3)}

static func _compiler_field(allowed: Array,source: Dictionary,field: String,error: String) -> void:
	if field.begins_with("director."):
		var id:=field.trim_prefix("director.")
		_add(allowed,source,{"section":"panel","id":id,"field":"options"},false,error)
		return
	var annotation:=_annotation_address(field)
	if not annotation.is_empty():
		_add(allowed,source,annotation,false,error);return
	var matched:=RegEx.create_from_string("^(objects|beats|links)\\[([0-9]+)\\]\\.([A-Za-z_]+)$").search(field)
	if matched==null:return
	var section:=matched.get_string(1)
	var rows: Variant=source.get(section,[])
	var index:=int(matched.get_string(2))
	if not rows is Array or index>=rows.size() or not rows[index] is Dictionary:return
	var kind: String={"objects":"object","beats":"beat","links":"link"}[section]
	var id:=str(rows[index].get("id","")) if section=="objects" else kind+str(index+1)
	var member:=matched.get_string(3)
	if kind=="beat" and member in ["follow","move","approach","rotate","scale","draw","orbit","motion"]:member="actions"
	_add(allowed,source,{"section":kind,"id":id,"field":member},false,error)

static func compiler_scope(source: Dictionary,field: String,error: String,issues: Array=[]) -> Array:
	var allowed: Array=[]
	_compiler_field(allowed,source,field,error)
	for issue in issues:
		if issue is Dictionary:_compiler_field(allowed,source,str(issue.get("field","")),str(issue.get("message",error)))
	return allowed

## Explicitly unapproved diagnostic recovery for undefined optional
## annotations. No geometry, narration, model or declared readout changes.
static func annotation_preview(source: Dictionary,issues: Array) -> Dictionary:
	if issues.is_empty() or issues.size()>36:return {}
	var revised:=source.duplicate(true)
	var changes: Array=[]
	for issue in issues:
		if not issue is Dictionary or issue.get("code")!="undefined_annotation_quantity":return {}
		var target:=_annotation_address(str(issue.get("field","")))
		if target.is_empty() or target.field!="quantity":return {}
		var row:=_find(revised,"annotation",str(target.id))
		if row.is_empty() or not row.get("quantity") is String or Annotations.declared(revised.get("model",{}),row.quantity):return {}
		var omitted: String=row.quantity
		row.erase("quantity")
		changes.append({"target":target,"omitted_quantity":omitted,"reason":"Undeclared number omitted; text and unit retained."})
	return {"source":revised,"changes":changes}

static func prompt(source: Dictionary,allowed: Array,exact_narration: String) -> String:
	var excerpts: Array=[]
	for row: Dictionary in allowed:
		var target: Dictionary=row.target
		excerpts.append({"target":target,"current":_find(source,str(target.section),str(target.id)),"reason":row.reason})
	var names: Array=[]
	for object in source.get("objects",[]):
		if object is Dictionary:names.append({"id":object.get("id"),"shape":object.get("shape")})
	for panel in source.get("director",{}).get("panels",[]):
		if panel is Dictionary:names.append({"id":panel.get("id"),"tool":panel.get("tool")})
	var context: Dictionary={"allowed":excerpts,"available_objects":names,"model":source.get("model",{}),"narration":exact_narration}
	var result: String="Repair only the explicitly allowed semantic fields in this JSON context. Return one JSON object {\"semantic_patch\":[{\"section\":\"object|part|beat|derived|annotation|link|panel\",\"id\":\"exact allowed id\",\"field\":\"exact allowed field\",\"value\":replacement}]}. Do not change unrelated values, narration, identities, or invent intentional contact to bypass layout. Beat IDs are beat1, beat2, etc.; annotation IDs are beat1/annotation1; link IDs are link1, link2, etc. Use the allowed canonical field names. Numeric annotations require exact declared model names. Set an optional annotation quantity or unit to null to remove that field; never invent numbers. Use semantic fields, not renderer coordinates. If impossible, return an empty semantic_patch. No Markdown. The host recompiles and independently reviews every change.\n"+JSON.stringify(context)
	return result if result.length()<=18000 else ""

static func apply(source: Dictionary,allowed: Array,reply: Variant) -> Dictionary:
	if not reply is Dictionary or reply.size()!=1 or not reply.get("semantic_patch") is Array:return _fail("Expected a single semantic_patch array.")
	var operations: Array=reply.semantic_patch
	if operations.is_empty() or operations.size()>MAX_PATCH_FIELDS:return _fail("The provider did not supply a bounded correction.")
	var revised:=source.duplicate(true)
	var changes: Array=[]
	for operation in operations:
		if not operation is Dictionary or operation.size()!=4 or not operation.has("value"):return _fail("Each patch replaces one exact allowed field.")
		var target: Dictionary={"section":operation.get("section"),"id":operation.get("id"),"field":operation.get("field")}
		if not allowed.any(func(row):return row.target==target) or changes.has(target):return _fail("Patch changes an unrelated or duplicate field.")
		var row:=_find(revised,str(target.section),str(target.id))
		if row.is_empty() or JSON.stringify(row.get(target.field))==JSON.stringify(operation.value):return _fail("Patch target is missing or unchanged.")
		if target.section=="annotation" and target.field in ["quantity","unit"] and operation.value==null:row.erase(target.field)
		else:row[target.field]=operation.value
		changes.append(target)
	if JSON.stringify(revised).to_utf8_buffer().size()>24000:return _fail("Patched source exceeds the semantic byte budget.")
	return {"ok":true,"source":revised,"changes":changes}
