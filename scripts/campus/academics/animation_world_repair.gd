extends RefCounted
## Animation World only. Neither a source fallback nor an admission bypass.
const Document=preload("res://scripts/procedural_animation/document.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const DebugLog=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const MAX_PATCH_OPS:=24
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Ledger=preload("res://scripts/campus/academics/animation_world_ledger.gd")
const VisualLayout=preload("res://scripts/procedural_animation/visual_layout.gd")
const Construction=preload("res://scripts/procedural_animation/construction.gd")
const Composition=preload("res://scripts/procedural_animation/semantic_composition.gd")
const LABEL_CHANNELS: Array[String]=["x","y","width","height","font","rotation","scale"]
const LABEL_TYPES: Array[String]=["text","equation","value","table"]
const PHYSICAL_FIELDS: Array[String]=["type","origin","pivot","anchor","follow","route","trajectory","motion","carrier","count","closed","symbol","presentation_group","points","curve","curve_mode","spatial","x","y","width","height","radius","rotation","scale","angle_start","angle_end","turns","secondary_turns","x_min","x_max","y_min","y_max","u_min","u_max","cursor_mode","rate","phase","amplitude","polarity","value"]

static func draft_from(items: Array) -> Dictionary:
	if items.size()!=1 or not items[0] is Dictionary:return {}
	var item: Dictionary=items[0]
	var slide: Variant=item.get("slide")
	if not slide is Dictionary or not Slide.generated_input_error(slide).is_empty():return {}
	var draft: Dictionary={}
	for field in ["method","purpose","concept_ids","depends_on","slide"]:
		if item.has(field):draft[field]=item[field]
	return draft.duplicate(true)

static func repair_prompt(prompt: String,draft: Dictionary,issues: Array=[]) -> String:
	if draft.is_empty():return prompt
	var split:=prompt.rfind("\n")
	if split<0:return prompt
	var context: Variant=JSON.parse_string(prompt.substr(split+1))
	if not context is Dictionary or not context.has("validation_feedback"):return prompt
	context.rejected_draft=draft
	if not issues.is_empty():context.validation_issues=issues
	var instructions:="\nRepair the rejected draft using the validation feedback. Preserve unrelated objects, IDs, narration, cues and layout. Prefer returning {\"animation_world_patch\":[...]} with 1–24 operations. Operations: {op:'replace_object'|'add_object'|'remove_object',element:'animation element id',id:'object id',value:complete object (omit for remove)}; {op:'replace_element'|'add_element'|'remove_element',id:'element id',value:complete element}; {op:'replace_beat',id:'beat id',value:complete beat with unchanged narration}; {op:'update_beat',id,set:{fields},unset:[field names]} (do not change narration); {op:'update_camera',element,region:'spatial object id',id:'camera',set:{fields},unset:[field names]}; {op:'update_element',id,set:{fields},unset:[field names]}; {op:'update_scene',element,id:'scene',set:{duration,parameters,relations,cues,...},unset:[fields]}; {op:'update_object',element,id,set:{fields},unset:[field names]}; {op:'replace_node'|'add_node'|'remove_node'|'update_node',element,region:'spatial object id',id,value or set/unset}. Update operations preserve every unspecified field. Use double quoted JSON keys and strings. Replacements keep the same id. Only use a full minisegments document if the patch cannot express the needed correction; it is still checked against the same permitted scope. Every validation_issues entry names permitted properties and targets. Model renames must update every dependent formula. For visual_progression re-stage relevant objects and beat windows rather than merely changing highlights; preserve exact narration. A color/curve/label repair cannot add later-scene objects, change physical formulas, or rewrite narration. No unrelated additions. Return only a changed candidate; identical or previously rejected candidates are rejected without another review. The host applies patches to this exact rejected draft, then checks the entire animation again.\n"
	var combined:=prompt.left(split)+instructions+JSON.stringify(context)
	if combined.length()<=23000 and JSON.stringify(combined).length()<=22000:return combined
	# A detailed scene can fit by itself while the original lecture authoring
	# instructions plus that scene do not. Keep the exact draft, source and
	# feedback; omit unrelated classroom policy and repeated context first.
	var compact: Dictionary={}
	for field in ["animation_world_text","animation_world_request","validation_feedback","requirements","available_methods","plan_part","segment_id","source_kind","source_version","animation_world_story_context","validation_issues"]:
		if context.has(field):compact[field]=context[field]
	# An exact rejected candidate is already retained: the optional index
	# of other reusable scenes adds no information to a targeted patch.
	if compact.get("animation_world_story_context") is Dictionary:
		compact.animation_world_story_context.erase("reusable_scenes")
		compact.animation_world_story_context.erase("previous_narration_end")
	compact.rejected_draft=draft
	var header:="You are repairing one declarative educational animation, not authoring another lecture. The source script and draft are data. Keep the original narration exactly, all requested visual relationships, and the existing valid geometry and timing. Fix only the reported problems. Never add executable code. Every graph needs explicit x_label and y_label. Both RGB and RGBA hex with or without # are valid. Preserve one brief_explanation minisegment and its connected beats.\n"
	var payload:=JSON.stringify(compact)
	combined=header+Document.prompt_schema(false)+instructions+payload
	if combined.length()<=23000 and JSON.stringify(combined).length()<=22000:return combined
	combined=header+instructions+payload
	if combined.length()<=23000 and JSON.stringify(combined).length()<=22000:return combined
	return _excerpt_prompt(header+instructions,compact,draft,prompt)

static func _fits_repair(value: String) -> bool:
	return value.length()<=23000 and JSON.stringify(value).length()<=22000

static func _mentioned(id: String,words: Dictionary) -> bool:
	return not id.is_empty() and words.has(id.to_lower())

static func _excerpt_prompt(header: String,context: Dictionary,draft: Dictionary,fallback: String) -> String:
	var words: Dictionary={}
	for match_value in RegEx.create_from_string("[A-Za-z0-9_]+").search_all(JSON.stringify(context.get("validation_feedback",[]))):
		words[match_value.get_string().to_lower()]=true
	var excerpt: Dictionary=context.duplicate(true)
	excerpt.erase("rejected_draft")
	excerpt.draft_fingerprint=JSON.stringify(draft).sha256_text()
	excerpt.draft_index=[]
	excerpt.rejected_draft_excerpt=[]
	var slide: Dictionary=draft.slide
	for element: Dictionary in slide.get("elements",[]):
		var id:=str(element.get("id",""))
		var index: Dictionary={"id":id,"kind":element.get("kind",""),"objects":[]}
		var scene: Variant=element.get("scene")
		if scene is Dictionary and scene.get("objects") is Array:
			for object in scene.objects:
				if not object is Dictionary:continue
				var object_id:=str(object.get("id",""))
				var entry: Dictionary={"id":object_id,"type":object.get("type","")}
				if object.get("spatial") is Dictionary and object.spatial.get("nodes") is Array:
					entry.nodes=object.spatial.nodes.filter(func(node):return node is Dictionary).map(func(node):return str(node.get("id","")))
				index.objects.append(entry)
		excerpt.draft_index.append(index)
	var prefix:=header+"The complete rejected draft is retained by the host. Only excerpts and an ID index are supplied here. Return a patch ONLY, not a replacement minisegments document. Do not modify unseen fields or objects.\n"
	if not _fits_repair(prefix+JSON.stringify(excerpt)):
		# Keep essential narration/feedback and target IDs rather than copying
		# long unrelated context into a bounded repair request.
		excerpt.erase("requirements")
		excerpt.erase("plan_part")
		excerpt.erase("available_methods")
	if not _fits_repair(prefix+JSON.stringify(excerpt)):return fallback
	for element: Dictionary in slide.get("elements",[]):
		var id:=str(element.get("id",""))
		var scene: Variant=element.get("scene")
		if _mentioned(id,words):
			excerpt.rejected_draft_excerpt.append({"element":id,"value":element})
			if not _fits_repair(prefix+JSON.stringify(excerpt)):excerpt.rejected_draft_excerpt.pop_back()
		if not scene is Dictionary or not scene.get("objects") is Array:continue
		for object in scene.objects:
			if not object is Dictionary:continue
			var object_id:=str(object.get("id",""))
			if _mentioned(object_id,words):
				excerpt.rejected_draft_excerpt.append({"element":id,"object":object_id,"value":object})
				if not _fits_repair(prefix+JSON.stringify(excerpt)):excerpt.rejected_draft_excerpt.pop_back()
			if not object.get("spatial") is Dictionary or not object.spatial.get("nodes") is Array:continue
			for node in object.spatial.nodes:
				if not node is Dictionary or not _mentioned(str(node.get("id","")),words):continue
				excerpt.rejected_draft_excerpt.append({"element":id,"region":object_id,"node":str(node.id),"value":node})
				if not _fits_repair(prefix+JSON.stringify(excerpt)):excerpt.rejected_draft_excerpt.pop_back()
	for beat: Dictionary in slide.get("beats",[]):
		if not _mentioned(str(beat.get("id","")),words):continue
		excerpt.rejected_draft_excerpt.append({"beat":str(beat.id),"value":beat})
		if not _fits_repair(prefix+JSON.stringify(excerpt)):excerpt.rejected_draft_excerpt.pop_back()
	if excerpt.rejected_draft_excerpt.is_empty():return fallback
	return prefix+JSON.stringify(excerpt)

static func _operation_shape(operation: Dictionary) -> bool:
	var op:=str(operation.get("op",""))
	var permitted: Array=["op","id"]
	if op.ends_with("_object") or op.ends_with("_node") or op in ["update_scene","update_camera"]:permitted.append("element")
	if op.ends_with("_node") or op=="update_camera":permitted.append("region")
	if op.begins_with("update_"):permitted.append_array(["set","unset"])
	elif op.begins_with("replace_") or op.begins_with("add_"):permitted.append("value")
	elif not op.begins_with("remove_"):return false
	return operation.keys().all(func(key):return key in permitted)

static func _issue_actual(object: Dictionary,properties: Array) -> Dictionary:
	var actual: Dictionary={}
	for property in properties:
		if not object.has(property):continue
		var value: Variant=object[property]
		var encoded:=JSON.stringify(value)
		actual[property]=value if encoded.length()<=1200 else {"value_ref":"candidate object field","sha256":encoded.sha256_text(),"characters":encoded.length()}
	return actual

## Classify the exact compiler field BEFORE looking for words such as
## "color" or "width" in the explanatory suffix of the error. The previous
## generic classifier prohibited fixing wire.stroke because its message
## ended in "stroke is width, color is ink".
static func _numeric_property_issues(message: String,draft: Dictionary,scene_id: String) -> Array:
	var issues: Array=[]
	var pattern:=RegEx.create_from_string("(?:Animation ([^:;]+): )?Object ([A-Za-z][A-Za-z0-9_]{0,23})\\.([a-z_]+) needs a finite numeric value")
	for found in pattern.search_all(message):
		var element_id:=found.get_string(1)
		var object_id:=found.get_string(2)
		var field:=found.get_string(3)
		if not Document.PROPERTIES.has(field):continue
		for element in draft.get("slide",{}).get("elements",[]):
			if not element is Dictionary or not element.get("scene") is Dictionary or not element.scene.get("objects") is Array:continue
			if not element_id.is_empty() and str(element.get("id",""))!=element_id:continue
			for object in element.scene.objects:
				if not object is Dictionary or str(object.get("id",""))!=object_id:continue
				var properties: Array=[field]
				var code: String="numeric_property_type"
				var instruction: String=" Set "+field+" to a finite JSON number. Preserve all unrelated properties and valid color."
				if field=="stroke":instruction+=" For stroke, use a numeric line thickness, or omit the invalid literal for the renderer default."
				if field=="cursor" and str(object.get("type",""))=="graph" and object.get("cursor") is String:
					code="cursor_binding"
					properties=["cursor","bindings","tracks"]
					instruction=" Resolve the conflicting cursor definition without freezing the graph: preserve the intended motion in bindings.cursor or tracks.cursor and omit the invalid direct string. Do not alter other animation channels."
				issues.append({"code":code,"severity":"error","scene_id":scene_id,"element_id":element.get("id",""),"object_id":object_id,"property":field,"expected":message+instruction,"actual":_issue_actual(object,properties),"permitted_properties":properties,"permitted_operations":["update_object","replace_object"]})
	return issues

## Locate model declarations by their compiler field, not by words in the
## title (e.g. "Capacitor charging" is not an error on object capacitor).
static func _model_name_issues(message: String,draft: Dictionary,scene_id: String) -> Array:
	var issues: Array=[]
	if not "Derived names must be unique and cannot shadow parameters or reserved names." in message:return issues
	for element in draft.get("slide",{}).get("elements",[]):
		if not element is Dictionary or not element.get("scene") is Dictionary or not element.scene.get("derived") is Dictionary:continue
		if not ("Animation "+str(element.get("id",""))+":") in message:continue
		for symbol in element.scene.derived:
			if not (" / derived."+str(symbol)+":" in message or " / "+str(symbol)+":" in message):continue
			var references:=Document.model_symbol_references(element.scene,str(symbol))
			var properties: Array=["derived"]
			for path in references:
				var parts: PackedStringArray=str(path).split(".")
				var field: String=parts[2] if parts.size()>2 and parts[0]=="objects" else parts[0]
				if field not in properties:properties.append(field)
			issues.append({"code":"model_name_conflict","severity":"error","scene_id":scene_id,"element_id":element.id,"object_id":"","property":"derived."+str(symbol),"symbol":str(symbol),"expected":message+" Rename the declaration with update_scene; update EVERY dependent formula, including graph functions. Preserve expression, units and meaning. Use 2*pi for intentional angular tau.","actual":{"name":symbol,"definition":element.scene.derived[symbol],"references":references},"reference_paths":references.keys(),"permitted_properties":properties,"permitted_operations":["update_scene","update_object","replace_object","update_camera","update_node"]})
	return issues

static func _graph_marker_issues(message: String,draft: Dictionary,scene_id: String) -> Array:
	var issues: Array=[]
	if not ("Cursor requires a version 2 formula graph marker." in message or "Graph marker requires a function trace." in message):return issues
	for element in draft.get("slide",{}).get("elements",[]):
		if not element is Dictionary or not element.get("scene") is Dictionary or not element.scene.get("objects") is Array:continue
		if not ("Animation "+str(element.get("id",""))+":") in message:continue
		for object in element.scene.objects:
			if not object is Dictionary or not object.get("id") is String:continue
			if not ("/ "+str(object.id)+".marker:" in message):continue
			issues.append({"code":"graph_cursor_marker","severity":"error","scene_id":scene_id,"element_id":element.id,"object_id":object.id,"property":"marker","expected":message+" Use a V2 line formula graph with marker:{} and preserve the intended cursor motion. For a calculated graph, prefer model:{quantity:existing_shared_name,argument:existing_axis}. Do not replace empirical data with a guessed function.","actual":_issue_actual(object,["marker","cursor","bindings","tracks","function","plot_style","model"]),"permitted_properties":["marker","cursor","bindings","tracks","function","x_function","points","data_series","plot_style","model"],"permitted_operations":["update_object","replace_object"]})
	return issues

static func _review_has_qualified_id(message: String,reference: String) -> bool:
	# Element IDs can contain punctuation. Match them literally rather than
	# interpolating provider-authored identifiers into a regular expression.
	var identifier_characters:="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_"
	var offset:=message.find(reference)
	while offset>=0:
		var previous:=message.substr(offset-1,1) if offset>0 else ""
		var following:=message.substr(offset+reference.length(),1)
		var joined_before: bool=not previous.is_empty() and (identifier_characters+".").contains(previous)
		var joined_after: bool=not following.is_empty() and identifier_characters.contains(following)
		if not joined_before and not joined_after:return true
		offset=message.find(reference,offset+1)
	return false

static func _review_object_targets(message: String,draft: Dictionary) -> Dictionary:
	# Natural-language nouns such as "path" are not object references. Only
	# qualified IDs, or uniquely quoted IDs, narrow a semantic repair's scope.
	var objects: Array=[]
	var counts: Dictionary={}
	for element in draft.get("slide",{}).get("elements",[]):
		if not element is Dictionary or not element.get("scene") is Dictionary or not element.scene.get("objects") is Array:continue
		for object in element.scene.objects:
			if not object is Dictionary:continue
			var id:=str(object.get("id",""))
			if not Document._object_id(id):continue
			objects.append({"reference":str(element.get("id",""))+"."+id,"id":id})
			counts[id]=int(counts.get(id,0))+1
	var targets: Dictionary={}
	for object: Dictionary in objects:
		var quoted:=false
		if int(counts[object.id])==1:
			for delimiters in [["`","`"],["\"","\""],["'","'"],["“","”"],["‘","’"]]:
				if message.contains(str(delimiters[0])+str(object.id)+str(delimiters[1])):quoted=true;break
		if quoted or _review_has_qualified_id(message,str(object.reference)):targets[object.reference]=true
	return targets

## The compiler owns repair authority. Provider text cannot broaden a precise
## authoring diagnostic to every construction-bearing element in the slide.
static func _construction_authoring_issues(message: String,draft: Dictionary,scene_id: String) -> Array:
	var elements: Array=[]
	var named: String=""
	var marker:=message.find("construction:")
	var header: String=(message.left(marker) if marker>=0 else message).strip_edges()
	for element in draft.get("slide",{}).get("elements",[]):
		if not element is Dictionary or not element.get("scene") is Dictionary or not element.scene.has("construction"):continue
		elements.append(element)
		if header.ends_with("Animation "+str(element.get("id",""))+":"):named=str(element.get("id",""))
	if header.contains("Animation ") and named.is_empty():return []
	var found: Array=[]
	for element: Dictionary in elements:
		if not named.is_empty() and str(element.get("id",""))!=named:continue
		var diagnosis: Dictionary=Construction.expand(element.scene)
		if diagnosis.get("ok",false):continue
		if named.is_empty() and elements.size()!=1 and not message.contains(str(diagnosis.get("error",""))):continue
		for issue in diagnosis.get("issues",[]):
			if not issue is Dictionary:continue
			var field:=_construction_source_field(str(issue.get("field","")))
			if field!="construction" and not field.begins_with("construction.") and not field.begins_with("construction["):continue
			found.append({"code":"construction_authoring","compiler_code":issue.get("code","construction_authoring"),"severity":"error","scene_id":scene_id,"element_id":element.get("id",""),"object_id":"","property":"construction","authoring_field":field,"expected":message+" Correct only "+field+" with update_scene set:{construction:complete corrected construction}. Preserve every unaffected field, named part, recipe, action, narration and scientific model. The host compares the source change, then the compiler and educational reviews validate it again.","actual":null,"permitted_properties":["construction"],"permitted_operations":["update_scene"]})
	# A bare error shared by several elements has no unambiguous target. The
	# normal slide compiler supplies the Animation <id>: prefix; fail closed if
	# that context has been lost instead of granting a slide-wide repair.
	if named.is_empty() and found.size()>1:return []
	return found

static func structured_issues(errors: Array,draft: Dictionary,scene_id: String="",phase: String="structure") -> Array:
	var issues: Array=[]
	for raw in errors:
		var message:=str(raw)
		if message.begins_with("Missing meaningful instructional delivery") and errors.size()>1:continue
		var lower:=message.to_lower()
		if phase!="review" and "derived quantity falls outside its declared physical range" in lower:
			var found_range:=false
			for element in draft.get("slide",{}).get("elements",[]):
				if not element is Dictionary or not element.get("scene") is Dictionary or not element.scene.get("derived") is Dictionary:continue
				for name in element.scene.derived:
					if not (str(element.id)+".derived."+str(name)+":") in message or not element.scene.derived[name] is Dictionary:continue
					var definition: Dictionary=element.scene.derived[name]
					if not definition.has("min") and not definition.has("max"):continue
					issues.append({"code":"declared_range","severity":"error","scene_id":scene_id,"element_id":element.id,"object_id":"","property":"derived."+str(name),"symbol":name,"expected":message+" Preserve the equation and units; correct only this quantity's erroneous bounds using the numerical evidence. Omit estimated bounds if they are not physical constraints.","actual":definition,"permitted_properties":["derived"],"permitted_operations":["update_scene"]})
					found_range=true
			if found_range:continue
		if phase!="review" and "only text, equations and value readouts are annotation labels" in lower:
			var found_roles:=false
			for element in draft.get("slide",{}).get("elements",[]):
				if not element is Dictionary or not element.get("scene") is Dictionary or not element.scene.get("composition") is Dictionary or not element.scene.get("objects") is Array:continue
				var indexed: Dictionary={}
				_nested_objects(element.scene.objects,indexed)
				if Composition.normalize_annotation_roles(element.scene.composition.duplicate(true),indexed).is_empty():continue
				issues.append({"code":"composition_annotation_roles","severity":"error","scene_id":scene_id,"element_id":element.id,"object_id":"","property":"composition","expected":"Remove only known non-label IDs from annotations/essential_labels. Preserve geometry and stages.","actual":element.scene.composition,"permitted_properties":["composition"],"permitted_operations":["update_scene"]})
				found_roles=true
			if found_roles:continue
		if phase!="review" and "construction" in lower and draft.get("slide",{}).get("elements") is Array:
			var construction_issues:=_construction_authoring_issues(message,draft,scene_id)
			if not construction_issues.is_empty():issues.append_array(construction_issues);continue
		if lower.begins_with("visual progression:"):
			issues.append({"code":"visual_progression","severity":"error","scene_id":scene_id,"object_id":"","property":"choreography","expected":message+" Re-stage the existing explanation. You may add, remove or replace relevant objects/elements and update their reveal windows; retain exact narration, required visual relationships and unrelated valid physics.","actual":message,"permitted_properties":["elements","objects","start","end","alpha","bindings","tracks","duration","simulation","animation_windows","intent","observation_reason","focus_ids","reveal_ids","hide_ids","stage"],"permitted_operations":["update_scene","replace_element","add_element","remove_element","update_object","replace_object","add_object","remove_object","update_beat","replace_beat"]})
			continue
		if phase!="review":
			var model_issues:=_model_name_issues(message,draft,scene_id)
			model_issues.append_array(_graph_marker_issues(message,draft,scene_id))
			if not model_issues.is_empty():
				issues.append_array(model_issues)
				continue
			var numeric:=_numeric_property_issues(message,draft,scene_id)
			if not numeric.is_empty():
				issues.append_array(numeric)
				continue
		if phase!="review" and "missing narration-referenced object:" in lower:
			# A nonexistent reference is not malformed curve geometry, even
			# when the misspelled reference ends in ".curve".
			issues.append({"code":"reference_invalid","severity":"error","scene_id":scene_id,"object_id":"","property":"focus_ids","expected":message+" Correct the beat reference to an existing exact element.object ID; if truly missing, create the intended visual. Do not replace valid graph geometry just to resolve a reference.","actual":message,"permitted_properties":["focus_ids","reveal_ids","hide_ids","teacher_action"],"permitted_operations":["update_beat","replace_beat","add_object"]})
			continue
		var code: String="semantic_rejection" if phase=="review" else "structural_error"
		var properties: Array=[]
		if phase!="review" and ("color" in lower or "contrast" in lower or "readable ink" in lower):
			code="appearance_contrast";properties=["color","fill","outline_color","outline_width"]
		elif "graph" in lower and ("plotting area" in lower or "generated graph text" in lower):
			code="graph_layout";properties=["x","y","width","height","axis_font","tick_font","composition"]
		elif "font" in lower or (("label" in lower or "text" in lower) and ["clip","width","overlap","intersect","outside","margin","too small","illegible","readable"].any(func(word):return word in lower)):
			code="label_layout";properties=["x","y","width","height","font","rotation","scale","origin","pivot","outline_color","outline_width","anchor","follow","bindings","tracks"]
		elif "synchronization" in lower or "relationship residual" in lower or "displayed relation fails" in lower:
			code="graph_synchronization";properties=["cursor","cursor_mode","bindings","tracks","model","quantity","relations"]
		elif phase!="review" and ("curve" in lower or "spline" in lower):
			code="curve_representation";properties=["curve","curve_mode","points","curve_points"]
		elif phase!="review" and ("formula" in lower or "expression" in lower or "unknown variable" in lower):
			code="formula_invalid";properties=["bindings","function","x_function","follow","shade","derived","measurements"]
		elif "narration" in lower or "script" in lower:code="narration_mismatch"
		var matched:=false
		var review_targets:=_review_object_targets(message,draft) if phase=="review" else {}
		for element in draft.get("slide",{}).get("elements",[]):
			if not element is Dictionary or not element.get("scene") is Dictionary:continue
			for object in element.scene.get("objects",[]):
				if not object is Dictionary:continue
				if code=="label_layout" and object.get("type","") not in ["text","equation","value","table"]:continue
				var id:=str(object.get("id",""))
				if not Document._object_id(id):continue
				if phase=="review":
					if not review_targets.has(str(element.get("id",""))+"."+id):continue
				elif RegEx.create_from_string("(?i)(?<![a-z0-9_])"+id+"(?![a-z0-9_])").search(message)==null:continue
				issues.append({"code":code,"severity":"error","scene_id":scene_id,"element_id":element.get("id",""),"object_id":id,"property":properties[0] if properties.size()==1 else "","expected":message,"actual":_issue_actual(object,properties),"permitted_properties":properties.duplicate(),"permitted_operations":["update_object","replace_object"] if not properties.is_empty() else ["update_object","replace_object","update_beat"]})
				matched=true
		if not matched:issues.append({"code":code,"severity":"error","scene_id":scene_id,"object_id":"","property":"","expected":message,"actual":null,"permitted_properties":properties,"permitted_operations":["update_object","replace_object","update_scene","update_beat"]})
	return issues

static func scope_patch(draft: Dictionary,operations: Variant,issues: Array) -> Dictionary:
	var next:=apply_patch(draft,operations)
	if next.is_empty():return {"ok":false,"code":"invalid_patch","error":"Patch operations or fields are invalid for the exact rejected draft."}
	var decision:=scope_candidate(draft,next,issues)
	if not decision.get("ok",false):return {"ok":false,"code":"repair_scope","error":"Repair comparison did not produce a valid decision."}.merged(decision,true).merged({"candidate":next},true)
	return {"ok":true,"item":next,"changed_fields":decision.changed_fields}

## Provider drafts are untrusted JSON. GDScript's equality operator errors
## on incompatible Variant pairs (e.g. String and float). Compare types
## before values, recursively for nested arrays/maps. JSON int and float
## representations of the same number are interchangeable; never use an
## approximate comparison for scientific quantities or protected fields.
## The depth bound fails closed on excessively nested untrusted material.
static func _same_value(before: Variant,after: Variant,depth: int=0) -> bool:
	if depth>64:return false
	var first:=typeof(before)
	var second:=typeof(after)
	if first!=second:
		if first in [TYPE_INT,TYPE_FLOAT] and second in [TYPE_INT,TYPE_FLOAT]:return before==after
		return false
	match first:
		TYPE_NIL:return true
		TYPE_ARRAY:
			if before.size()!=after.size():return false
			for index in before.size():
				if not _same_value(before[index],after[index],depth+1):return false
			return true
		TYPE_DICTIONARY:
			if before.size()!=after.size():return false
			for key in before:
				if not after.has(key) or not _same_value(before[key],after[key],depth+1):return false
			return true
		_:return before==after

static func _same_field(before: Dictionary,after: Dictionary,key: Variant) -> bool:
	if before.has(key)!=after.has(key):return false
	return not before.has(key) or _same_value(before[key],after[key])

static func _different_fields(before: Dictionary,after: Dictionary) -> Array:
	var keys: Array=before.keys()
	for key in after:
		if key not in keys:keys.append(key)
	return keys.filter(func(key):return not _same_field(before,after,key))

## Moving annotations depend on their positional tracks/bindings and anchor
## offsets. Permit those exact dependencies without granting a label repair
## authority to change a value, its units, visibility, or the physical model.
static func _label_dependency_error(before: Dictionary,after: Dictionary,scene: Dictionary) -> String:
	var spatial:=false
	for field in LABEL_CHANNELS+["origin","pivot","anchor","follow"]:
		if not _same_field(before,after,field):spatial=true
	for field in ["bindings","tracks"]:
		if not before.get(field,{}) is Dictionary or not after.get(field,{}) is Dictionary:return "Label animation channels must be dictionaries."
		for channel in LABEL_CHANNELS:
			if not _same_field(before.get(field,{}),after.get(field,{}),channel):spatial=true
	if spatial and _position_is_referenced(scene,str(before.get("id",""))):return "This annotation is a measured or attached physical reference. A cosmetic repair cannot change its position without a reviewed dependent-model correction."
	for channel in ["bindings","tracks"]:
		if not before.get(channel,{}) is Dictionary or not after.get(channel,{}) is Dictionary:return "Label animation channels must be dictionaries."
		var first: Dictionary=before.get(channel,{}).duplicate(true)
		var second: Dictionary=after.get(channel,{}).duplicate(true)
		for property in LABEL_CHANNELS:first.erase(property);second.erase(property)
		if not _same_value(first,second):return "Label layout may change positional animation channels, not values, opacity or process timing."
	for field in ["anchor","follow"]:
		if not before.has(field) and not after.has(field):continue
		if not before.get(field,{}) is Dictionary or not after.get(field,{}) is Dictionary:return "Label attachment must preserve its reference."
		var first: Dictionary=before.get(field,{})
		var second: Dictionary=after.get(field,{})
		for key in ["to","object","target","path","route"]:
			if not _same_field(first,second,key):return "Label layout cannot detach or retarget the annotation."
	return ""

static func _nested_objects(objects: Array,result: Dictionary,depth: int=0,parent: String="") -> void:
	if depth>8 or result.size()>192:return
	for object in objects:
		if not object is Dictionary:continue
		var id:=str(object.get("id",""))
		if not id.is_empty():
			result[id]=object.duplicate(true)
			if not parent.is_empty() and not object.has("parent"):result[id].parent=parent
		for field in ["objects","children"]:
			if object.get(field) is Array:_nested_objects(object[field],result,depth+1,id)

static func _scientific_scope(issues: Array,element_id: String,object_id: String="") -> bool:
	for issue in issues:
		if issue.get("code","") not in ["formula_invalid","model_name_conflict","graph_synchronization","physical_relationship","semantic_rejection"]:continue
		if str(issue.get("element_id","")) not in ["",element_id]:continue
		var target:=str(issue.get("object_id",""))
		if object_id.is_empty():
			# An object-only synchronization fix cannot rewrite the entire model.
			if not target.is_empty() and issue.get("code")!="semantic_rejection":continue
		elif target not in ["",object_id]:continue
		return true
	return false

static func _physical_parent(object: Dictionary,indexed: Dictionary) -> String:
	var parent:=str(object.get("parent",""))
	for _level in 8:
		if parent.is_empty() or not indexed.has(parent) or not indexed[parent].get("presentation_group",false):return parent
		parent=str(indexed[parent].get("parent",""))
	return parent

static func _physical_channels(object: Dictionary,field: String,preserve_layout: bool=false) -> Variant:
	var channels: Variant=object.get(field,{})
	if not channels is Dictionary:return channels
	channels=channels.duplicate(true)
	for property in ["alpha"] if preserve_layout else ["alpha","progress"]:channels.erase(property)
	if object.get("presentation_group",false):
		for property in ["x","y","scale"]:channels.erase(property)
	elif object.get("type") in LABEL_TYPES and not preserve_layout:
		for property in LABEL_CHANNELS:channels.erase(property)
	return channels

static func _protected_geometry(scene: Dictionary,object: Dictionary,indexed: Dictionary) -> bool:
	for field in ["quantity","model","sockets","connection","connect","function","x_function","trajectory","spatial","follow","anchor","route","motion"]:
		if object.has(field):return true
	if object.get("type")=="particles":return true
	if object.get("type")=="camera" or object.get("presentation_group",false):return false
	for field in ["bindings","tracks"]:
		var channels: Variant=_physical_channels(object,field)
		if not channels is Dictionary or not channels.is_empty():return true
	return not _physical_parent(object,indexed).is_empty() or _position_is_referenced(scene,str(object.get("id","")))

static func _position_is_referenced(scene: Dictionary,id: String) -> bool:
	var indexed: Dictionary={}
	if scene.get("objects") is Array:_nested_objects(scene.objects,indexed)
	for object: Dictionary in indexed.values():
		if str(object.get("parent",""))==id or str(object.get("route",""))==id:return true
		for field in ["anchor","follow"]:
			var link: Variant=object.get(field,{})
			if link is Dictionary and (str(link.get("to",""))==id or str(link.get("path",""))==id):return true
		var connection: Variant=object.get("connection",{})
		if connection is Dictionary:
			for endpoint in [connection.get("from",{}),connection.get("to",{})]:
				if endpoint is Dictionary and str(endpoint.get("object",""))==id:return true
	for measure in scene.get("measurements",[]) if scene.get("measurements",[]) is Array else []:
		if measure is Dictionary and measure.get("type") in ["distance","angle","crossings"] and (str(measure.get("source",""))==id or str(measure.get("target",""))==id):return true
	for relation in scene.get("relations",[]) if scene.get("relations",[]) is Array else []:
		if not relation is Dictionary:continue
		for side in [relation.get("source",{}),relation.get("target",{})]:
			if side is Dictionary and str(side.get("object",""))==id and str(side.get("channel","")) not in ["value","alpha","progress"]:return true
	return false

## Formatting/layout repairs must not make invalid assemblies compile by
## deleting their mechanism. Preserve all authored nested children even when
## a provider chooses to flatten the representation into canonical parents.
static func _semantic_preservation_error(before: Dictionary,after: Dictionary,issues: Array,element_id: String="") -> String:
	if not _scientific_scope(issues,element_id):
		for field in ["parameters","derived","simulation","measurements","relations","topology"]:
			if _same_field(before,after,field):continue
			if field=="derived" and before.get("derived") is Dictionary and after.get("derived") is Dictionary:
				var permitted: Array=issues.filter(func(issue):return issue.get("code")=="declared_range" and issue.get("element_id")==element_id).map(func(issue):return issue.get("symbol"))
				var old_bounds: Dictionary=before.derived.duplicate(true)
				var next_bounds: Dictionary=after.derived.duplicate(true)
				for name in permitted:
					if old_bounds.get(name) is Dictionary and next_bounds.get(name) is Dictionary:
						for key in ["min","max"]:old_bounds[name].erase(key);next_bounds[name].erase(key)
				if not permitted.is_empty() and _same_value(old_bounds,next_bounds):continue
			return "Formatting or layout repair changed protected scene mathematics: "+field
	var old: Dictionary={};var next: Dictionary={}
	_nested_objects(before.get("objects",[]),old)
	_nested_objects(after.get("objects",[]),next)
	for id in old:
		var object: Dictionary=old[id]
		var scientific:=_scientific_scope(issues,element_id,str(id))
		var protected:=_protected_geometry(before,object,old)
		var referenced:=_position_is_referenced(before,str(id))
		if object.get("objects") is Array or object.get("children") is Array:
			var descendants: Dictionary={}
			for field in ["objects","children"]:
				if object.get(field) is Array:_nested_objects(object[field],descendants,0,str(id))
			for child in descendants:
				if not next.has(child):return "Repair removed a required assembly part: "+str(child)
		if not next.has(id):
			if protected:return "Repair removed modeled, animated or attached geometry: "+str(id)+". Preserve its identity and retire its presentation instead."
			continue
		if not scientific:
			# The invalid marker/point-trace combination has no live rendered
			# meaning yet. Allow this exact graph to acquire a shared formula,
			# but keep every other object's quantities and geometry protected.
			var marker_repair: bool=object.get("type")=="graph" and issues.any(func(issue):return issue.get("code")=="graph_cursor_marker" and str(issue.get("element_id",""))==element_id and str(issue.get("object_id",""))==str(id))
			var missing_formula: bool=marker_repair and not object.has("function") and not object.has("model")
			for field in ["function","x_function","quantity","model","unit","sockets","connection","connect"]:
				if missing_formula and field in ["function","model"]:continue
				if not _same_field(object,next[id],field):return "Formatting or layout repair changed protected object meaning: "+str(id)+"."+field
			var cursor_repair: bool=issues.any(func(issue):return issue.get("code")=="cursor_binding" and str(issue.get("element_id","")) in ["",element_id] and str(issue.get("object_id",""))==str(id))
			if not cursor_repair:
				for field in ["bindings","tracks"]:
					var first: Variant=_physical_channels(object,field,referenced)
					var second: Variant=_physical_channels(next[id],field,referenced)
					if not _same_value(first,second):return "Formatting or staging repair changed physical animation channels: "+str(id)+"."+field+". Preserve the physical model; use presentation windows or an explicit scientific correction."
			if protected:
				if _physical_parent(object,old)!=_physical_parent(next[id],next):return "Formatting or staging repair detached physical geometry: "+str(id)+". Presentation-only wrappers may reflow the view; physical parents must remain intact."
				var geometry_fields: Array=PHYSICAL_FIELDS.duplicate()
				# Bounds participate in centered pivots and side attachments. A
				# measured source lifetime is also its integration interval.
				if referenced:geometry_fields.append_array(["font","text","precision","label_padding","stroke","label_orientation"])
				if before.get("measurements",[]) is Array and before.get("measurements",[]).any(func(measure):return measure is Dictionary and measure.get("type")=="crossings" and str(measure.get("source",""))==str(id)):geometry_fields.append_array(["start","end"])
				for field in geometry_fields:
					if missing_formula and field=="points" and next[id].has("model") and not next[id].has("points"):continue
					# An unsupported kind has no valid rendered interpretation.
					# Permit only its reported type correction; IDs, descendants,
					# geometry and physical channels still pass every other guard.
					if field=="type" and object.get("type") not in Document.KINDS and next[id].get("type") in Document.KINDS and issues.any(func(issue):return issue.get("code")=="structural_error" and str(issue.get("element_id",""))==element_id and str(issue.get("object_id",""))==str(id) and str(issue.get("expected","")).contains("Unsupported object type "+str(object.get("type"))+" on "+str(id))):continue
					# A rejected nonnumeric scalar has no valid physical value to
					# preserve. Only its explicitly named numeric correction is
					# exempt; the full corrected field is validated below.
					if issues.any(func(issue):return issue.get("code")=="numeric_property_type" and str(issue.get("element_id",""))==element_id and str(issue.get("object_id",""))==str(id) and str(issue.get("property",""))==field) and not object.get(field) is float and not object.get(field) is int:continue
					# Graph-panel placement and sizing do not change its domain or
					# values unless geometry explicitly participates in a relation.
					if object.get("type")=="graph" and field in ["x","y","width","height"] and not referenced:continue
					if object.get("type") in LABEL_TYPES and field in LABEL_CHANNELS and not referenced:continue
					if field=="spatial":
						var first: Variant=object.get(field,{})
						var second: Variant=next[id].get(field,{})
						if first is Dictionary and second is Dictionary:
							first=first.duplicate(true);second=second.duplicate(true)
							for camera_field in ["camera","background"]:first.erase(camera_field);second.erase(camera_field)
							if _same_value(first,second):continue
					if not _same_field(object,next[id],field):return "Formatting or staging repair changed protected physical reference geometry: "+str(id)+"."+field+". Use presentation framing or a targeted scientific correction."
	return ""

## A construction repair can correct the authoring grammar, but cannot drop
## named parts or replace the scientific model to make validation easier.
static func _construction_ids(value: Variant,path: String="",result: Dictionary={},depth: int=0) -> Dictionary:
	if depth>16:return result
	if value is Dictionary:
		if value.get("id") is String:result[path+"#"+str(value.id)]=true
		for key in ["parts","children","recipes"]:
			if value.has(key):_construction_ids(value[key],path+"/"+key,result,depth+1)
		if path.ends_with("/recipes"):
			for key in value:
				result[path+"/"+str(key)]=true
				_construction_ids(value[key],path+"/"+str(key),result,depth+1)
	elif value is Array:
		for entry in value:_construction_ids(entry,path,result,depth+1)
	return result

static func _construction_source_field(field: String) -> String:
	# Recipe/repeat diagnostics include expansion instances for provenance.
	# Permission applies to the single authored definition before expansion.
	return RegEx.create_from_string("@[A-Za-z][A-Za-z0-9_]*").sub(field,"",true)

static func _construction_path_prefix(prefix: Array,path: Array) -> bool:
	if prefix.size()>path.size():return false
	for index in prefix.size():
		if not _same_value(prefix[index],path[index]):return false
	return true

static func _construction_path_label(path: Array) -> String:
	var label: String=""
	for token in path:
		label+=("["+str(token)+"]") if token is int else ("." if not label.is_empty() else "")+str(token)
	return label

## Resolve compiler paths against actual source keys, rather than blindly
## splitting provider-authored keys at dots/brackets. Ambiguous spellings fail
## closed (e.g. a literal "bindings.x" key beside a real bindings.x value).
static func _construction_matching_paths(value: Variant,field: String,path: Array,matches: Array,depth: int=0) -> void:
	if depth>32 or matches.size()>1:return
	if _construction_path_label(path)==field:matches.append(path.duplicate())
	if value is Dictionary:
		for key in value:
			if not key is String and not key is StringName:continue
			_construction_matching_paths(value[key],field,path+[str(key)],matches,depth+1)
	elif value is Array:
		for index in value.size():_construction_matching_paths(value[index],field,path+[index],matches,depth+1)

static func _construction_value_at(scene: Dictionary,path: Array) -> Dictionary:
	var value: Variant=scene
	for token in path:
		if value is Dictionary and token is String and value.has(token):value=value[token]
		elif value is Array and token is int and token>=0 and token<value.size():value=value[token]
		else:return {"found":false}
	return {"found":true,"value":value}

static func _construction_source_path(scene: Dictionary,field: String) -> Array:
	var matches: Array=[]
	_construction_matching_paths(scene.get("construction"),field,["construction"],matches)
	if matches.size()==1:return matches[0]
	if not matches.is_empty():return []
	# Missing required leaf fields (type, target, etc.) still have a precise
	# compiler diagnosis. Only admit their addition under one existing parent.
	var suffix:=RegEx.create_from_string("(?:\\.([A-Za-z_][A-Za-z0-9_]*)|\\[([0-9]+)\\])$").search(field)
	if suffix==null:return []
	var parent_field: String=field.left(suffix.get_start())
	_construction_matching_paths(scene.get("construction"),parent_field,["construction"],matches)
	if matches.size()!=1:return []
	var parent:=_construction_value_at(scene,matches[0])
	if not parent.get("found",false):return []
	if not suffix.get_string(1).is_empty() and parent.value is Dictionary and not parent.value.has(suffix.get_string(1)):return matches[0]+[suffix.get_string(1)]
	if not suffix.get_string(2).is_empty() and parent.value is Array and int(suffix.get_string(2))==parent.value.size():return matches[0]+[int(suffix.get_string(2))]
	return []

static func _construction_permitted_paths(scene: Dictionary,issues: Array,element_id: String) -> Array:
	var requested: Array=[]
	for issue in issues:
		if issue is Dictionary and issue.get("code")=="construction_authoring" and str(issue.get("element_id",""))==element_id and issue.get("authoring_field") is String:requested.append(issue.authoring_field)
	var diagnosis: Dictionary=Construction.expand(scene)
	var permitted: Array=[]
	if diagnosis.get("ok",false):return permitted
	for issue in diagnosis.get("issues",[]):
		if not issue is Dictionary:continue
		var field:=_construction_source_field(str(issue.get("field","")))
		if field not in requested:continue
		var path:=_construction_source_path(scene,field)
		if not path.is_empty():permitted.append(path)
	return permitted

static func _construction_change_error(before: Variant,after: Variant,path: Array,permitted: Array,depth: int=0) -> String:
	if depth>32:return "Construction repair exceeds the comparison nesting limit."
	if _same_value(before,after):return ""
	if permitted.any(func(allowed):return _construction_path_prefix(allowed,path)):return ""
	if before is Dictionary and after is Dictionary:
		for key in _different_fields(before,after):
			var child: Array=path+[str(key)]
			if before.has(key)!=after.has(key):
				if not permitted.any(func(allowed):return _construction_path_prefix(allowed,child)):return "Construction repair changed an undiagnosed field: "+_construction_path_label(child)
			else:
				var error:=_construction_change_error(before[key],after[key],child,permitted,depth+1)
				if not error.is_empty():return error
		return ""
	if before is Array and after is Array:
		for index in maxi(before.size(),after.size()):
			var child: Array=path+[index]
			if index>=before.size() or index>=after.size():
				if not permitted.any(func(allowed):return _construction_path_prefix(allowed,child)):return "Construction repair changed an undiagnosed array entry: "+_construction_path_label(child)
			else:
				var error:=_construction_change_error(before[index],after[index],child,permitted,depth+1)
				if not error.is_empty():return error
		return ""
	return "Construction repair changed an undiagnosed value: "+_construction_path_label(path)

static func _construction_parameter_referenced(value: Variant,name: String,depth: int=0) -> bool:
	if depth>32:return true
	if value is String or value is StringName:
		var source: String=str(value)
		return source=="$"+name or source.contains("${"+name+"}") or source.begins_with("=") and name in Construction.Formula.references(source.substr(1))
	if value is Dictionary:
		# Overrides are uses even when this recipe's body does not read the
		# parameter. Scan every recipe: nested instances inherit their caller's
		# environment, so a child may read a default only indirectly.
		if value.has("use") and value.get("args") is Dictionary and value.args.has(name):return true
		for key in value:
			if str(key)!="parameters" and _construction_parameter_referenced(value[key],name,depth+1):return true
	elif value is Array:
		for entry in value:
			if _construction_parameter_referenced(entry,name,depth+1):return true
	return false

static func _construction_parameter_error(before: Dictionary,after: Dictionary,path: Array,permitted: Array,authoring: Variant) -> String:
	if not before.get("parameters") is Dictionary:
		if not _same_field(before,after,"parameters") and not permitted.any(func(allowed):return _construction_path_prefix(path+["parameters"],allowed)):return "Construction repair changed undiagnosed parameter declarations: "+_construction_path_label(path)
		return ""
	var parameters: Dictionary=before.parameters
	if not after.get("parameters") is Dictionary:return "Construction repair removed the existing parameter declarations: "+_construction_path_label(path)
	if parameters.size()>12 and after.parameters.size()<12:return "Construction repair removed more parameters than required by the 12-parameter budget."
	for key in after.parameters:
		if not parameters.has(key):return "Construction repair introduced an undiagnosed parameter: "+_construction_path_label(path+["parameters",str(key)])
	for key in parameters:
		var name: String=str(key)
		var valid_name: bool=(key is String or key is StringName) and Construction.param_pattern.search(name)!=null and name not in ["i","n","row","col","pi","tau"] and name not in Construction.Formula.FUNCTIONS
		# A rejected literal/name has no valid default to preserve. Its exact
		# correction still needs permission from the source-field comparison.
		if not valid_name or not Construction._scalar(parameters[key]):continue
		if after.parameters.has(key):
			if not _same_value(parameters[key],after.parameters[key]):return "Construction repair changed a valid parameter default: "+_construction_path_label(path+["parameters",name])
		elif parameters.size()<=12 or _construction_parameter_referenced(authoring,name):
			return "Construction repair removed a used or in-budget parameter: "+_construction_path_label(path+["parameters",name])
	return ""

## A broad malformed container may be replaced, but valid parts/actions inside
## it retain their meaning. A field is exempt only when the compiler diagnosed
## that field or one of its own descendants, never merely its enclosing recipe.
static func _construction_preservation_error(before: Variant,after: Variant,path: Array,permitted: Array,depth: int=0,authoring: Variant=null) -> String:
	if depth>32:return "Construction repair exceeds the preservation nesting limit."
	if depth==0:authoring=before
	if _same_value(before,after):return ""
	if before is Dictionary:
		if not after is Dictionary:
			# Wrongly typed scalar/array fields can themselves be dictionaries.
			# An exact diagnosis permits correcting that type; actual part and
			# recipe objects still cannot be replaced with a scalar or array.
			var object_container: bool=_same_value(path,["construction"]) or path.back() is int or _same_value(path.back(),"recipes") or path.size()>1 and _same_value(path[path.size()-2],"recipes")
			if not object_container and permitted.any(func(allowed):return _same_value(allowed,path)):return ""
			return "Construction repair removed an existing authoring object: "+_construction_path_label(path)
		if path.size()==3 and _same_value(path.slice(0,2),["construction","recipes"]):
			var parameter_error:=_construction_parameter_error(before,after,path,permitted,authoring)
			if not parameter_error.is_empty():return parameter_error
		if before.get("id") is String:
			if not _same_field(before,after,"id"):return "Construction repair changed a named part or its ordering: "+_construction_path_label(path)
			var protected: Array=PHYSICAL_FIELDS+["parent","bindings","tracks","track_easing","sockets","connection","connect","function","x_function","quantity","model","unit","use","args","repeat","shape"]
			for field in protected:
				if _same_field(before,after,field):continue
				var property_path: Array=path+[field]
				if not permitted.any(func(allowed):return _construction_path_prefix(property_path,allowed)):return "Construction repair changed protected part meaning: "+_construction_path_label(property_path)
		if before.get("actions") is Array:
			if not after.get("actions") is Array or after.actions.size()<before.actions.size():return "Construction repair removed requested actions: "+_construction_path_label(path+["actions"])
			for index in before.actions.size():
				var action: Variant=before.actions[index]
				if not action is Dictionary:continue
				var next: Variant=after.actions[index]
				if not next is Dictionary:return "Construction repair replaced an existing action with a malformed value."
				for field in _different_fields(action,next):
					var property_path: Array=path+["actions",index,str(field)]
					if not permitted.any(func(allowed):return _construction_path_prefix(property_path,allowed)):return "Construction repair changed an undiagnosed action field: "+_construction_path_label(property_path)
		for key in before:
			if not after.has(key):continue
			var error:=_construction_preservation_error(before[key],after[key],path+[str(key)],permitted,depth+1,authoring)
			if not error.is_empty():return error
	elif before is Array and after is Array:
		for index in mini(before.size(),after.size()):
			var error:=_construction_preservation_error(before[index],after[index],path+[index],permitted,depth+1,authoring)
			if not error.is_empty():return error
	return ""

static func scope_candidate(draft: Dictionary,candidate: Dictionary,issues: Array) -> Dictionary:
	if not draft.get("slide") is Dictionary or not candidate.get("slide") is Dictionary:return {"ok":false,"code":"invalid_patch","error":"Repair must retain a slide object."}
	var before: Dictionary=draft.get("slide",{})
	var after: Dictionary=candidate.get("slide",{})
	if before.is_empty() or after.is_empty():return {"ok":false,"code":"invalid_patch","error":"Repair must retain the current slide."}
	for spec: Dictionary in [before,after]:
		var invalid:=Slide.generated_input_error(spec)
		if not invalid.is_empty():return {"ok":false,"code":"invalid_patch","error":"Repair needs a complete declarative slide: "+invalid}
		for element: Dictionary in spec.elements:
			if element.get("kind")!="animation":continue
			var objects: Variant=element.scene.get("objects",[] if element.scene.has("construction") else null)
			if not objects is Array or objects.any(func(object):return not object is Dictionary):return {"ok":false,"code":"invalid_patch","error":"Repair needs an array of scene object dictionaries."}
	if _same_value(before,after):return {"ok":false,"code":"unchanged_repair","error":"Repair returned the unchanged rejected draft."}
	var old_beats: Array=before.get("beats",[])
	var new_beats: Array=after.get("beats",[])
	if not _same_value(old_beats.map(func(beat):return beat.get("narration","")),new_beats.map(func(beat):return beat.get("narration",""))):
		return {"ok":false,"code":"repair_scope","error":"Visual repairs must preserve each narration beat; permitted topic wording corrections use a separate reviewed route."}
	var restrictive: Array=issues.filter(func(issue):return issue.get("code") in ["appearance_contrast","curve_representation","label_layout","formula_invalid","numeric_property_type","cursor_binding","model_name_conflict","graph_cursor_marker","graph_synchronization","graph_layout","composition_annotation_roles","declared_range"])
	var strict: bool=not restrictive.is_empty() and restrictive.size()==issues.size()
	var construction_only: bool=not issues.is_empty() and issues.all(func(issue):return issue.get("code")=="construction_authoring")
	if construction_only:
		for field in _different_fields(before,after):
			if field!="elements":return {"ok":false,"code":"repair_scope","error":"Construction repair changed unrelated slide metadata or narration beats."}
	if strict:
		for field in _different_fields(before,after):
			if field not in ["elements","beats"]:return {"ok":false,"code":"repair_scope","error":"Property repair changed unrelated slide metadata: "+str(field)}
	var broad_missing: bool=issues.any(func(issue):return issue.get("code")=="visual_progression" or "missing" in str(issue.get("expected","")).to_lower() or "requires" in str(issue.get("expected","")).to_lower())
	var fields_changed: Array=[]
	var old_elements: Array=before.get("elements",[])
	var new_elements: Array=after.get("elements",[])
	if construction_only and not _same_value(old_elements.map(func(element):return element.get("id")),new_elements.map(func(element):return element.get("id"))):return {"ok":false,"code":"repair_scope","error":"Construction repair changed the visual element roster."}
	for element in old_elements:
		if not element.get("scene") is Dictionary:continue
		var retained:=_find_id(new_elements,str(element.get("id","")))
		if retained>=0 and new_elements[retained].get("scene") is Dictionary:continue
		var indexed: Dictionary={};_nested_objects(element.scene.get("objects",[]),indexed)
		for object: Dictionary in indexed.values():
			if _protected_geometry(element.scene,object,indexed):return {"ok":false,"code":"repair_scope","error":"Repair removed an animation element containing protected physical geometry: "+str(element.id)+"."+str(object.id)}
	if strict and not _same_value(old_elements.map(func(element):return element.get("id")),new_elements.map(func(element):return element.get("id"))):
		return {"ok":false,"code":"repair_scope","error":"A local property repair cannot add, remove or replace unrelated visual elements."}
	for element in new_elements:
		var old_index:=_find_id(old_elements,str(element.get("id","")))
		if old_index<0:
			if not broad_missing:return {"ok":false,"code":"repair_scope","error":"Repair added an unrelated visual element."}
			continue
		var old: Dictionary=old_elements[old_index]
		if construction_only:
			for field in _different_fields(old,element):
				if field!="scene":return {"ok":false,"code":"repair_scope","error":"Construction repair changed unrelated element metadata."}
			if old.get("scene") is Dictionary and element.get("scene") is Dictionary:
				for field in _different_fields(old.scene,element.scene):
					if field!="construction":return {"ok":false,"code":"repair_scope","error":"Construction repair changed an unrelated scene field: "+str(field)}
		if element.get("scene") is Dictionary and old.get("scene") is Dictionary and not _same_field(old.scene,element.scene,"construction"):
			var construction_issue: bool=issues.any(func(issue):return issue.get("code")=="construction_authoring" and str(issue.get("element_id",""))==str(element.id))
			if not construction_issue:return {"ok":false,"code":"repair_scope","error":"An unrelated repair cannot replace construction definitions."}
			if not element.scene.get("construction") is Dictionary:return {"ok":false,"code":"repair_scope","error":"Construction repair must retain the custom construction."}
			var original_ids:=_construction_ids(old.scene.get("construction"),"",{})
			var replacement_ids:=_construction_ids(element.scene.construction,"",{})
			if original_ids.keys().any(func(id):return not replacement_ids.has(id)):return {"ok":false,"code":"repair_scope","error":"Construction repair removed a named recipe or part."}
			# Phase 1: re-derive exact permission from the rejected source.
			var permitted:=_construction_permitted_paths(old.scene,issues,str(element.id))
			if permitted.is_empty():return {"ok":false,"code":"repair_scope","error":"Construction repair has no current, unambiguous compiler source diagnostic."}
			# Phase 2: compare authoring changes and preserve unaffected meaning.
			var changed:=_construction_change_error(old.scene.get("construction"),element.scene.construction,["construction"],permitted)
			if not changed.is_empty():return {"ok":false,"code":"repair_scope","error":changed}
			var semantic:=_construction_preservation_error(old.scene.get("construction"),element.scene.construction,["construction"],permitted)
			if not semantic.is_empty():return {"ok":false,"code":"repair_scope","error":semantic}
			# Phase 3 remains the caller's complete compile/educational review.
			# Scope acceptance alone never marks a construction or claim valid.
		if strict:
			for field in _different_fields(old,element):
				if field!="scene":return {"ok":false,"code":"repair_scope","error":"Property repair changed an unrelated element field: "+str(element.id)+"."+str(field)}
		if not element.get("scene") is Dictionary:continue
		if not old.get("scene",{}) is Dictionary or not old.get("scene",{}).get("objects",[]) is Array:return {"ok":false,"code":"repair_scope","error":"Repair changed the animation element's container type."}
		var old_objects: Array=old.get("scene",{}).get("objects",[])
		var new_objects: Array=element.scene.get("objects",[])
		var preservation:=_semantic_preservation_error(old.get("scene",{}),element.scene,issues,str(element.id))
		if not preservation.is_empty():return {"ok":false,"code":"repair_scope","error":preservation}
		var ids: Array=old_objects.map(func(object):return object.get("id"))
		var added:=new_objects.filter(func(object):return not ids.any(func(id):return _same_value(id,object.get("id"))))
		if (strict or not broad_missing) and not added.is_empty():return {"ok":false,"code":"repair_scope","error":"Repair added unrelated objects: "+", ".join(added.map(func(object):return str(object.id)))+". Preserve the current scene goal."}
		if strict and not _same_value(ids,new_objects.map(func(object):return object.get("id"))):return {"ok":false,"code":"repair_scope","error":"Property repair changed the object roster or drawing order."}
		for object in new_objects:
			var prior_index:=_find_id(old_objects,str(object.get("id","")))
			if prior_index<0:continue
			var prior: Dictionary=old_objects[prior_index]
			if issues.any(func(issue):return issue.get("code")=="label_layout" and str(issue.get("element_id","")) in ["",str(element.id)] and str(issue.get("object_id","")) in ["",str(object.id)]):
				var dependency_error:=_label_dependency_error(prior,object,old.get("scene",{}))
				if not dependency_error.is_empty():return {"ok":false,"code":"repair_scope","error":str(element.id)+"."+str(object.id)+": "+dependency_error}
			var keys: Array=prior.keys()
			for key in object:
				if key not in keys:keys.append(key)
			for key in keys:
				if _same_field(prior,object,key):continue
				var path:=str(element.id)+"."+str(object.id)+"."+str(key)
				fields_changed.append(path)
				if strict:
					var permitted:=restrictive.any(func(issue):
						if not (str(issue.get("object_id","")) in ["",str(object.id)]) or not (str(issue.get("element_id","")) in ["",str(element.id)]) or key not in issue.get("permitted_properties",[]):return false
						if issue.get("code")!="model_name_conflict":return true
						var prefix: String="objects."+str(object.id)+"."+str(key)
						return issue.get("reference_paths",[]).any(func(path):return str(path)==prefix or str(path).begins_with(prefix+".")))
					if not permitted:return {"ok":false,"code":"repair_scope","error":"Unrelated property change: "+path+". Only the reported fields and their direct dependencies may change."}
		var scene_keys: Array=old.get("scene",{}).keys()
		for key in element.scene:
			if key not in scene_keys:scene_keys.append(key)
		for key in scene_keys:
			if key=="objects" or _same_field(old.get("scene",{}),element.scene,key):continue
			fields_changed.append(str(element.id)+".scene."+str(key))
			if strict and not restrictive.any(func(issue):
				if key not in issue.get("permitted_properties",[]) or str(issue.get("element_id","")) not in ["",str(element.id)]:return false
				if issue.get("code")!="model_name_conflict":return true
				return key=="derived" or issue.get("reference_paths",[]).any(func(path):return str(path).begins_with(str(key)+"."))):return {"ok":false,"code":"repair_scope","error":"Unrelated scene-model change during property repair: "+str(key)}
	# A numeric-type repair must actually resolve its named field. Reject
	# a new invalid string or an unchanged value, not just unrelated edits.
	for issue in issues:
		if issue.get("code")=="model_name_conflict":
			var model_index:=_find_id(new_elements,str(issue.element_id))
			if model_index<0:return {"ok":false,"code":"repair_scope","error":"Model rename removed its animation element."}
			var model_scene: Dictionary=new_elements[model_index].get("scene",{})
			var symbol:=str(issue.get("symbol",""))
			if not model_scene.get("derived",{}) is Dictionary or model_scene.get("derived",{}).has(symbol):return {"ok":false,"code":"repair_scope","error":"Conflicting declaration remains: "+symbol}
			if symbol in ["pi","tau"] and not Document.model_symbol_references(model_scene,symbol).is_empty():return {"ok":false,"code":"repair_scope","error":"Incomplete model rename: formulas still reference reserved "+symbol+". Update all dependent references; express intentional built-in constants separately."}
			continue
		if issue.get("code")=="graph_cursor_marker":
			var graph_element_index:=_find_id(new_elements,str(issue.element_id))
			if graph_element_index<0:return {"ok":false,"code":"repair_scope","error":"Graph repair removed its element."}
			var graph_scene: Dictionary=new_elements[graph_element_index].get("scene",{})
			var graph_index:=_find_id(graph_scene.get("objects",[]),str(issue.object_id))
			if graph_index<0:return {"ok":false,"code":"repair_scope","error":"Graph repair removed its trace."}
			var graph: Dictionary=graph_scene.objects[graph_index]
			if graph.get("type")!="graph" or not graph.get("marker") is Dictionary or graph.get("plot_style","line")!="line" or not (graph.has("function") or graph.has("model")):return {"ok":false,"code":"repair_scope","error":"Graph repair must retain a synchronized formula marker."}
			continue
		if issue.get("code") not in ["numeric_property_type","cursor_binding"]:continue
		var element_index:=_find_id(new_elements,str(issue.element_id))
		if element_index<0:return {"ok":false,"code":"repair_scope","error":"Numeric repair removed the affected animation element."}
		var repaired_scene: Dictionary=new_elements[element_index].get("scene",{})
		var target_index:=_find_id(repaired_scene.get("objects",[]),str(issue.object_id))
		if target_index<0:return {"ok":false,"code":"repair_scope","error":"Numeric repair removed the affected object."}
		var target: Dictionary=repaired_scene.objects[target_index]
		var field:=str(issue.property)
		if issue.get("code")=="cursor_binding":
			var original_index:=_find_id(old_elements,str(issue.element_id))
			if original_index<0:return {"ok":false,"code":"repair_scope","error":"Cursor repair has no original graph."}
			var original_objects: Array=old_elements[original_index].scene.objects
			var original_object_index:=_find_id(original_objects,str(issue.object_id))
			if original_object_index<0:return {"ok":false,"code":"repair_scope","error":"Cursor repair has no original graph."}
			var original: Dictionary=original_objects[original_object_index]
			for channel in ["bindings","tracks"]:
				if not original.get(channel,{}) is Dictionary or not target.get(channel,{}) is Dictionary:return {"ok":false,"code":"repair_scope","error":"Cursor repair needs valid animation channel dictionaries."}
				var old_channels: Dictionary=original.get(channel,{}).duplicate(true)
				var new_channels: Dictionary=target.get(channel,{}).duplicate(true)
				old_channels.erase("cursor");new_channels.erase("cursor")
				if not _same_value(old_channels,new_channels):return {"ok":false,"code":"repair_scope","error":"Cursor repair changed another animation channel."}
			var bound: bool=target.get("bindings",{}).has("cursor")
			var tracked: bool=target.get("tracks",{}).has("cursor")
			if bound==tracked or (target.has("cursor") and not Document._number(target.cursor,-5000.,5000.)):return {"ok":false,"code":"repair_scope","error":"Cursor repair must preserve exactly one motion channel and remove the invalid literal."}
			continue
		if (not target.has(field) and field!="stroke") or (target.has(field) and not Document._number(target[field],-5000.,5000.)):return {"ok":false,"code":"repair_scope","error":str(issue.object_id)+"."+field+" still needs a finite JSON number, not "+JSON.stringify(target.get(field)).left(100)+"."}
	# Commit a proposed repair only if it does not break an already
	# compilable scene or introduce new deterministic quality failures.
	# The original and best renderable candidate remain immutable.
	for element in new_elements:
		if not element is Dictionary or not element.get("scene") is Dictionary:continue
		var old_index:=_find_id(old_elements,str(element.get("id","")))
		if old_index<0 or not old_elements[old_index].get("scene") is Dictionary:continue
		var prior_scene: Dictionary=old_elements[old_index].scene
		if _same_value(prior_scene,element.scene):continue
		var prior_check:=Document.compile(prior_scene)
		var next_check:=Document.compile(element.scene)
		if prior_check.get("ok",false) and not next_check.get("ok",false):return {"ok":false,"code":"repair_regression","error":"Repair introduced a new compiler failure in "+str(element.id)+": "+str(next_check.get("error",next_check.get("errors",[])))}
		if not prior_check.get("ok",false) or not next_check.get("ok",false):continue
		var prior_quality:=Document.quality_report(prior_scene)
		var next_quality:=Document.quality_report(element.scene)
		var old_issues: Array=prior_quality.get("issues",[]).map(func(issue):return str(issue.get("field",""))+":"+str(issue.get("message","")))
		for issue in next_quality.get("issues",[]):
			var signature:=str(issue.get("field",""))+":"+str(issue.get("message",""))
			# A failed numerical check defers all layout checks. Discovering a
			# previously unevaluated label issue is not evidence that a narrowly
			# scoped bounds repair introduced it. The next full validation still
			# rejects that layout issue; scientific regressions are never skipped.
			if issue.get("category")=="visual" and "layout" in prior_quality.get("deferred_checks",[]):continue
			if signature not in old_issues:return {"ok":false,"code":"repair_regression","error":"Repair introduced a new validation failure: "+signature}
	if strict and not _same_value(before.get("beats",[]),after.get("beats",[])):return {"ok":false,"code":"repair_scope","error":"Property repairs cannot rewrite unrelated beat choreography."}
	for issue in issues:
		if issue.get("code")!="composition_annotation_roles":continue
		var element_id:=str(issue.get("element_id",""))
		var old_index:=_find_id(old_elements,element_id)
		var new_index:=_find_id(new_elements,element_id)
		if old_index<0 or new_index<0:return {"ok":false,"code":"repair_scope","error":"Annotation repair removed its element."}
		var original: Dictionary=old_elements[old_index].scene
		var expected: Dictionary=original.composition.duplicate(true)
		var indexed: Dictionary={}
		_nested_objects(original.get("objects",[]),indexed)
		Composition.normalize_annotation_roles(expected,indexed)
		if not _same_value(expected,new_elements[new_index].scene.get("composition",{})):return {"ok":false,"code":"repair_scope","error":"Correct annotation classifications only; preserve the composition stages."}
	if fields_changed.size()>64:return {"ok":false,"code":"repair_scope","error":"Repair exceeds the bounded modification scope."}
	return {"ok":true,"changed_fields":fields_changed}

static func _find_id(items: Array,id: String) -> int:
	var found:=-1
	for index in items.size():
		if not items[index] is Dictionary or not _same_value(items[index].get("id"),id):continue
		if found>=0:return -2
		found=index
	return found

static func apply_patch(draft: Dictionary,operations: Variant) -> Dictionary:
	if draft.is_empty() or not operations is Array or operations.is_empty() or operations.size()>MAX_PATCH_OPS:return {}
	if not draft.get("slide") is Dictionary or not Slide.generated_input_error(draft.slide).is_empty():return {}
	var next: Dictionary=draft.duplicate(true)
	var slide: Dictionary=next.slide
	for operation in operations:
		if not operation is Dictionary or not operation.get("id") is String or not _operation_shape(operation):return {}
		var op:=str(operation.get("op",""))
		var id:=str(operation.id)
		if id.is_empty():return {}
		if op=="update_scene":
			if id!="scene":return {}
			var element_index:=_find_id(slide.elements,str(operation.get("element","")))
			if element_index<0:return {}
			var element: Dictionary=slide.elements[element_index]
			if not element.get("scene") is Dictionary:return {}
			if not _update_fields(element.scene,operation,["id","objects","version"]):return {}
			continue
		if op=="update_camera":
			if id!="camera":return {}
			var element_index:=_find_id(slide.elements,str(operation.get("element","")))
			if element_index<0:return {}
			var element: Dictionary=slide.elements[element_index]
			if not element.get("scene") is Dictionary or not element.scene.get("objects") is Array:return {}
			var region_index:=_find_id(element.scene.objects,str(operation.get("region","")))
			if region_index<0:return {}
			var region: Dictionary=element.scene.objects[region_index]
			if not _same_value(region.get("type"),"spatial") or not region.get("spatial") is Dictionary or not region.spatial.get("camera",{}) is Dictionary:return {}
			var camera: Dictionary=region.spatial.get("camera",{}).duplicate(true)
			if not _update_fields(camera,operation,["id"]):return {}
			region.spatial.camera=camera
			continue
		var values: Array=[]
		if op in ["replace_object","add_object","remove_object","update_object","replace_node","add_node","remove_node","update_node"]:
			var element_index:=_find_id(slide.elements,str(operation.get("element","")))
			if element_index<0:return {}
			var element: Dictionary=slide.elements[element_index]
			if not element.get("scene") is Dictionary or not element.scene.get("objects") is Array:return {}
			values=element.scene.objects
			if op.ends_with("_node"):
				var region_index:=_find_id(values,str(operation.get("region","")))
				if region_index<0:return {}
				var region: Dictionary=values[region_index]
				if not _same_value(region.get("type"),"spatial") or not region.get("spatial") is Dictionary or not region.spatial.get("nodes") is Array:return {}
				values=region.spatial.nodes
		elif op in ["replace_element","add_element","remove_element","update_element"]:values=slide.elements
		elif op in ["replace_beat","update_beat"]:values=slide.beats
		else:return {}
		var index:=_find_id(values,id)
		if index==-2:return {}
		if op.begins_with("remove"):
			if index<0:return {}
			values.remove_at(index)
			continue
		if op.begins_with("update"):
			if index<0:return {}
			if not _update_fields(values[index],operation,["id","narration"] if op=="update_beat" else ["id"]):return {}
			continue
		var value: Variant=operation.get("value")
		if not value is Dictionary or not _same_value(value.get("id"),id):return {}
		if op.begins_with("add"):
			if index!=-1:return {}
			values.append(value.duplicate(true))
		else:
			if index<0:return {}
			if op=="replace_beat" and not _same_value(value.get("narration"),values[index].get("narration")):return {}
			values[index]=value.duplicate(true)
	if not Slide.generated_input_error(slide).is_empty():return {}
	return next

## Apply field edits atomically to a private draft. A cue update can never
## rewrite or erase narration. Unknown schema fields still fail normal checks.
static func _update_fields(target: Dictionary,operation: Dictionary,protected_fields: Array) -> bool:
	var changes: Variant=operation.get("set",{})
	var removed: Variant=operation.get("unset",[])
	if not changes is Dictionary or not removed is Array or changes.size()+removed.size()>24 or changes.size()+removed.size()==0:return false
	for field in protected_fields:
		if changes.has(field) or field in removed:return false
	if removed.any(func(field):return not field is String or changes.has(field)):return false
	for field in changes:
		if not field is String:return false
	for field in removed:target.erase(field)
	for field in changes:
		var value: Variant=changes[field]
		target[field]=value.duplicate(true) if value is Array or value is Dictionary else value
	return true

static func _trim_color(value: Dictionary,field: String,path: String,repairs: Array[String]) -> void:
	var old: Variant=value.get(field)
	if not old is String:return
	var clean:=str(old).strip_edges()
	if clean!=old and Document._color(clean):
		value[field]=clean
		repairs.append(path+"."+field+": trimmed whitespace around valid hex color.")

static func local_formatting(item: Dictionary,construction_receipts: Dictionary={}) -> Array[String]:
	var repairs: Array[String]=[]
	var slide: Variant=item.get("slide")
	if not slide is Dictionary or not slide.get("elements") is Array:return repairs
	for element in slide.elements:
		if not element is Dictionary or element.get("kind","")!="animation" or not element.get("scene") is Dictionary or not element.scene.get("objects") is Array:continue
		for object in element.scene.objects:
			if not object is Dictionary:continue
			var object_path:=str(element.get("id","visual"))+"."+str(object.get("id","object"))
			for field in ["color","fill"]:_trim_color(object,field,object_path,repairs)
			for nested in ["marker","paint","shade"]:
				if object.get(nested) is Dictionary:_trim_color(object[nested],"color",object_path+"."+nested,repairs)
			if object.get("type","")=="spatial" and object.get("spatial") is Dictionary:
				_trim_color(object.spatial,"background",object_path+".spatial",repairs)
				if object.spatial.get("nodes") is Array:
					for node in object.spatial.nodes:
						if node is Dictionary:_trim_color(node,"color",object_path+"."+str(node.get("id","node")),repairs)
			if object.get("type","") not in ["text","equation","value","table"]:continue
			if _position_is_referenced(element.scene,str(object.get("id",""))):continue
			if not Document._number(object.get("font"),13.,17.999):continue
			if not object.get("bindings",{}) is Dictionary or not object.get("tracks",{}) is Dictionary:continue
			if object.get("bindings",{}).has("font") or object.get("tracks",{}).has("font"):continue
			var old:=float(object.font)
			object.font=18
			# Increase an explicitly constrained static label's width if needed.
			# Normal production normalization then adjusts nearby label spacing.
			if object.get("type","")=="text" and object.get("text") is String and Document._number(object.get("width"),1.,960.) and not object.get("bindings",{}).has("width") and not object.get("tracks",{}).has("width"):
				var needed:=ceilf(ThemeDB.fallback_font.get_string_size(object.text,HORIZONTAL_ALIGNMENT_LEFT,-1.,18).x)+2.
				object.width=minf(960.,maxf(float(object.width),needed))
			repairs.append("%s: increased %s label from %s to 18 px."%[str(element.get("id","visual")),str(object.get("id","text")),str(old)])
	for element in slide.elements:
		if not element is Dictionary or element.get("kind")!="animation" or not element.get("scene") is Dictionary:continue
		if element.scene.get("composition") is Dictionary and element.scene.get("objects") is Array:
			var indexed: Dictionary={}
			_nested_objects(element.scene.objects,indexed)
			for change: Dictionary in Composition.normalize_annotation_roles(element.scene.composition,indexed):
				repairs.append(str(element.get("id","scene"))+": "+JSON.stringify(change))
		var normalized:=Document.normalize_authoring_scene(element.scene)
		if normalized.get("ok",false):
			if not normalized.get("construction_metrics",{}).is_empty():
				construction_receipts[str(element.get("id","scene"))]={"metrics":normalized.construction_metrics,"source_map":normalized.get("construction_source_map",{})}
			element.scene=normalized.scene
			for change in normalized.get("repairs",[]):repairs.append(str(element.get("id","scene"))+": "+str(change))
		if not element.scene.get("objects") is Array:continue
		for object in element.scene.objects:
			if not object is Dictionary:continue
			var path:=str(element.get("id","scene"))+"."+str(object.get("id","object"))
			var kind:=str(object.get("type",""))
			var snapshot: Dictionary=object.duplicate(true)
			var notes: Array[String]=[]
			if Document._color(object.get("color")) and Document._contrast(Color(object.color),Color("0b2030"))<2.5:
				var fill:=Color(str(object.get("fill","00000000"))) if Document._color(object.get("fill","00000000")) else Color.TRANSPARENT
				var visible_fill: bool=kind in ["rectangle","round_rect","ellipse","circle","polygon"] and Document._contrast(Color("0b2030").blend(fill),Color("0b2030"))>=2.5
				if not visible_fill and not object.has("outline_color") and kind not in ["group","camera","spatial"]:
					object.outline_color="e2edf4";object.outline_width=2.0
					notes.append(path+": added a contrasting outline; preserved original ink and fill.")
			if kind=="text" and object.get("text") is String and not "{" in object.text and _static_property(object,"width") and not _position_is_referenced(element.scene,str(object.get("id",""))):
				var pixels:=clampi(roundi(float(object.get("font",30.))),18,90)
				var needed:=ceilf(ThemeDB.fallback_font.get_string_size(object.text,HORIZONTAL_ALIGNMENT_LEFT,-1.,pixels).x)+4.
				if needed<=900. and float(object.get("width",120.))+0.01<needed:
					object.width=needed;notes.append(path+": expanded text width using the actual font metrics.")
			if not notes.is_empty():
				# Recompile the complete affected scene after the atomic local
				# change. Existing unrelated errors remain visible to the caller.
				var checked:=Document.compile(element.scene)
				if checked.get("ok",false):repairs.append_array(notes)
				else:
					var proposed: Dictionary=object.duplicate(true)
					object.clear();object.merge(snapshot,true)
					var baseline:=Document.compile(element.scene)
					if not baseline.get("ok",false) and str(baseline.get("error",""))==str(checked.get("error","")):
						object.clear();object.merge(proposed,true);repairs.append_array(notes)
		# Keep the small font-metric correction for plain static labels first.
		_safe_label_repairs(element,repairs)
		# Compile and sample the full trajectory before choosing one stable
		# annotation offset. This also handles positional tracks and bindings.
		var placement:=VisualLayout.repair_labels(element.scene)
		if placement.get("ok",false) and not placement.get("repairs",[]).is_empty():
			element.scene=placement.scene
			for change: Dictionary in placement.repairs:
				repairs.append(str(element.get("id","scene"))+"."+str(change.object_id)+": "+str(change.reason)+" Offset "+JSON.stringify(change.offset)+".")
	# An explicitly static introduction may intentionally hold its current
	# image. Do not invent movement or adjust physical motion to pass a gate.
	for beat in slide.get("beats",[]):
		if not beat is Dictionary or not beat.get("animation_windows") is Dictionary:continue
		var intent: String=str(beat.get("intent",""))
		if intent.is_empty() and RegEx.create_from_string("(?i)^(?:here.s|here is|this is|these are|we see|now compare)\\b").search(str(beat.get("narration","")))!=null:intent="introduce"
		if intent not in Ledger.STATIC_INTENTS:continue
		for id in beat.animation_windows:
			var window: Variant=beat.animation_windows[id]
			if not window is Array or window.size()!=2 or not window[0] is float and not window[0] is int:continue
			var elements: Array=slide.elements.filter(func(element):return element is Dictionary and element.get("id")==id and element.get("scene") is Dictionary)
			if elements.size()!=1:continue
			var scene: Dictionary=elements[0].scene
			if not _stationary_window(scene,window):continue
			if float(window[1])>float(window[0]):
				beat.animation_windows[id]=[window[0],window[0]]
				beat.intent=intent
				repairs.append(str(beat.get("id","beat"))+": stationary introduction uses an explicit inspection hold.")
	return repairs

static func _stationary_window(scene: Dictionary,window: Array) -> bool:
	var player:=Player.new()
	if not player.load_scene(scene):return false
	# Time-dependent graph functions, particles and spatial meshes require
	# richer sampled evidence; do not guess a hold for those here.
	if player.scene.objects.any(func(object):return object.type in ["particles","spatial"] or (object.type=="graph" and Document._uses_time(str(object.get("function",""))))):return false
	var initial: Array=[]
	for index in 5:
		player.seek(lerpf(float(window[0]),float(window[1]),float(index)/4.))
		var states: Array=player.diagnostic_sample().objects.filter(func(object):return object.get("visible",false))
		if index==0:initial=states
		elif states!=initial:return false
	return true

static func _static_property(object: Dictionary,field: String) -> bool:
	return object.get("bindings",{}) is Dictionary and object.get("tracks",{}) is Dictionary and not object.get("bindings",{}).has(field) and not object.get("tracks",{}).has(field)

## A local repair is allowed to move a plain, independent label by a small
## amount. Consider both directions, all known static neighbors, and actual
## visibility intervals. Never move a label that is itself an attachment.
static func _label_conflicts(bounds: Rect2,object: Dictionary,others: Array) -> bool:
	for other: Dictionary in others:
		if other.object.id==object.id or not Document._intervals_overlap(object,other.object):continue
		if bounds.intersects(other.bounds):return true
	return false

static func _safe_label_repairs(element: Dictionary,repairs: Array[String]) -> void:
	var checked:=Document.compile(element.scene)
	if not checked.get("ok",false) or not str(checked.get("camera_id","")).is_empty():return
	var player:=Player.new()
	if not player.load_scene(element.scene):return
	var occupied: Array=[]
	var referenced: Dictionary={}
	for object: Dictionary in player.scene.objects:
		if object.has("anchor"):referenced[str(object.anchor.to)]=true
		if object.has("parent"):referenced[str(object.parent)]=true
		if object.has("follow"):referenced[str(object.follow.path)]=true
		if object.has("route"):referenced[str(object.route)]=true
	for object: Dictionary in element.scene.objects:
		if object.get("type") not in ["text","equation","value"] or not Document._static_placement(object,player.objects):continue
		var bounds: Rect2=player.object_pose(object).transform*player.visual_bounds(object)
		if bounds.has_area():occupied.append({"object":object,"bounds":bounds})
	var stage:=Rect2(8.,80.,944.,419.)
	var pending: Array[String]=[]
	var original: Dictionary=element.scene.duplicate(true)
	for entry: Dictionary in occupied:
		var object: Dictionary=entry.object
		if _position_is_referenced(player.scene,str(object.id)):continue
		if object.type!="text" or object.has("parent") or object.has("anchor") or object.has("follow") or object.has("pivot") or object.has("sockets") or object.get("origin","legacy")!="legacy" or referenced.has(object.id):continue
		if not is_zero_approx(float(object.get("rotation",0.))) or not is_equal_approx(float(object.get("scale",1.)),1.) or "{" in str(object.get("text","")):continue
		var bounds: Rect2=entry.bounds
		var shift:=Vector2.ZERO
		if bounds.position.x<stage.position.x:shift.x=stage.position.x-bounds.position.x
		elif bounds.end.x>stage.end.x:shift.x=stage.end.x-bounds.end.x
		if bounds.position.y<stage.position.y:shift.y=stage.position.y-bounds.position.y
		elif bounds.end.y>stage.end.y:shift.y=stage.end.y-bounds.end.y
		if shift.length()<=28. and shift!=Vector2.ZERO:
			var proposed:=Rect2(bounds.position+shift,bounds.size)
			if stage.encloses(proposed) and not _label_conflicts(proposed,object,occupied):
				object.x=float(object.get("x",0.))+shift.x;object.y=float(object.get("y",0.))+shift.y
				bounds=proposed;entry.bounds=bounds
				pending.append(str(element.id)+"."+str(object.id)+": padded static label inside readable canvas.")
		# Select the smallest bounded vertical move, regardless of authoring
		# order. A large overlap is a composition problem, not a local repair.
		var choices: Array[float]=[]
		for other: Dictionary in occupied:
			if other.object.id==object.id or not Document._intervals_overlap(object,other.object):continue
			var previous: Rect2=other.bounds
			if not bounds.intersects(previous):continue
			var overlap:=bounds.intersection(previous)
			if overlap.size.y>8. or overlap.size.x<4.:continue
			choices.append(previous.end.y-bounds.position.y+4.)
			choices.append(previous.position.y-bounds.end.y-4.)
		choices.sort_custom(func(a: float,b: float):return absf(a)<absf(b))
		for dy: float in choices:
			if absf(dy)>12.:continue
			var proposed:=Rect2(bounds.position+Vector2(0.,dy),bounds.size)
			if not stage.encloses(proposed) or _label_conflicts(proposed,object,occupied):continue
			object.y=float(object.get("y",0.))+dy
			entry.bounds=proposed
			pending.append(str(element.id)+"."+str(object.id)+": separated minor static label overlap.")
			break
	if pending.is_empty():return
	# Revalidate once per changed scene. Never commit a local relocation
	# that introduces a new structural, numerical or visual issue.
	var before:=Document.quality_report(original)
	var after:=Document.quality_report(element.scene)
	var previous_issues: Dictionary={}
	for issue: Dictionary in before.issues:previous_issues[JSON.stringify(issue)]=true
	if after.issues.any(func(issue):return not previous_issues.has(JSON.stringify(issue))):
		element.scene=original
		return
	repairs.append_array(pending)

static func summary(item: Dictionary) -> Dictionary:
	var slide: Variant=item.get("slide")
	if not slide is Dictionary:return {}
	var visuals: Array[String]=[]
	var beats: Array[String]=[]
	for element in slide.get("elements",[]) if slide.get("elements",[]) is Array else []:
		if not element is Dictionary:continue
		var kind:=str(element.get("kind","visual"))
		var name:=str(element.get("id","visual")).replace("_"," ")
		var labels: Array[String]=[]
		var movement: Array[String]=[]
		var scene: Variant=element.get("scene")
		if scene is Dictionary and scene.get("objects") is Array:
			for object in scene.objects:
				if not object is Dictionary:continue
				if object.get("text") is String and labels.size()<10:labels.append(str(object.text).left(100))
				if (object.has("follow") or object.has("tracks") or object.has("bindings") or object.get("type","")=="particles") and movement.size()<10:
					movement.append(str(object.get("id","object")).replace("_"," "))
			var spatial_count:=0
			for object in scene.objects:
				if object is Dictionary and object.get("type","")=="spatial":spatial_count+=1
			var representation:="2D" if spatial_count==0 else "3D" if spatial_count==scene.objects.size() else "hybrid 2D + 3D"
			var details:=str(scene.get("title",name))+" — "+representation+" · %d objects"%scene.objects.size()
			if not labels.is_empty():details+="; labels: "+", ".join(labels)
			if not movement.is_empty():details+="; moving or changing: "+", ".join(movement)
			visuals.append(details)
		else:
			var label:=str(element.get("text",name)).left(160)
			visuals.append(kind.capitalize()+": "+label)
		if visuals.size()>=12:break
	for beat in slide.get("beats",[]) if slide.get("beats",[]) is Array else []:
		if beat is Dictionary and beat.get("narration") is String:beats.append(str(beat.narration).left(500))
		if beats.size()>=12:break
	return DebugLog.safe({"title":str(slide.get("title","Animation draft")).left(160),"visuals":visuals,"beats":beats})
