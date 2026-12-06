extends RefCounted
## Animation World only. Neither a source fallback nor an admission bypass.
const Document=preload("res://scripts/procedural_animation/document.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const DebugLog=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const MAX_PATCH_OPS:=24

static func draft_from(items: Array) -> Dictionary:
	if items.size()!=1 or not items[0] is Dictionary:return {}
	var item: Dictionary=items[0]
	var slide: Variant=item.get("slide")
	if not slide is Dictionary or not Slide.generated_input_error(slide).is_empty():return {}
	var draft: Dictionary={}
	for field in ["method","purpose","concept_ids","depends_on","slide"]:
		if item.has(field):draft[field]=item[field]
	return draft.duplicate(true)

static func repair_prompt(prompt: String,draft: Dictionary) -> String:
	if draft.is_empty():return prompt
	var split:=prompt.rfind("\n")
	if split<0:return prompt
	var context: Variant=JSON.parse_string(prompt.substr(split+1))
	if not context is Dictionary or not context.has("validation_feedback"):return prompt
	context.rejected_draft=draft
	var instructions:="\nRepair the rejected draft using the validation feedback. Preserve unrelated objects, IDs, narration, cues and layout. Prefer returning {\"animation_world_patch\":[...]} with 1–24 operations. Operations: {op:'replace_object'|'add_object'|'remove_object',element:'animation element id',id:'object id',value:complete object (omit for remove)}; {op:'replace_element'|'add_element'|'remove_element',id:'element id',value:complete element}; {op:'replace_beat',id:'beat id',value:complete beat with unchanged narration}; {op:'update_beat',id,set:{fields},unset:[field names]} (do not change narration); {op:'update_camera',element,region:'spatial object id',id:'camera',set:{fields},unset:[field names]}; {op:'update_element',id,set:{fields},unset:[field names]}; {op:'update_scene',element,id:'scene',set:{duration,parameters,relations,cues,...},unset:[fields]}; {op:'update_object',element,id,set:{fields},unset:[field names]}; {op:'replace_node'|'add_node'|'remove_node'|'update_node',element,region:'spatial object id',id,value or set/unset}. Update operations preserve every unspecified field. Use double quoted JSON keys and strings. Replacements keep the same id. Only use a full minisegments document if the patch cannot express the needed correction. The host applies patches to this exact rejected draft, then checks the entire animation again.\n"
	var combined:=prompt.left(split)+instructions+JSON.stringify(context)
	if combined.length()<=23000 and JSON.stringify(combined).length()<=22000:return combined
	# A detailed scene can fit by itself while the original lecture authoring
	# instructions plus that scene do not. Keep the exact draft, source and
	# feedback; omit unrelated classroom policy and repeated context first.
	var compact: Dictionary={}
	for field in ["animation_world_text","animation_world_request","validation_feedback","requirements","available_methods","plan_part","segment_id","source_kind","source_version"]:
		if context.has(field):compact[field]=context[field]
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

static func _find_id(items: Array,id: String) -> int:
	var found:=-1
	for index in items.size():
		if not items[index] is Dictionary or str(items[index].get("id",""))!=id:continue
		if found>=0:return -2
		found=index
	return found

static func apply_patch(draft: Dictionary,operations: Variant) -> Dictionary:
	if draft.is_empty() or not operations is Array or operations.is_empty() or operations.size()>MAX_PATCH_OPS:return {}
	if not draft.get("slide") is Dictionary or not Slide.generated_input_error(draft.slide).is_empty():return {}
	var next: Dictionary=draft.duplicate(true)
	var slide: Dictionary=next.slide
	for operation in operations:
		if not operation is Dictionary or not operation.get("id") is String:return {}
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
			if region.get("type")!="spatial" or not region.get("spatial") is Dictionary or not region.spatial.get("camera",{}) is Dictionary:return {}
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
				if region.get("type")!="spatial" or not region.get("spatial") is Dictionary or not region.spatial.get("nodes") is Array:return {}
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
		if not value is Dictionary or value.get("id")!=id:return {}
		if op.begins_with("add"):
			if index!=-1:return {}
			values.append(value.duplicate(true))
		else:
			if index<0:return {}
			if op=="replace_beat" and value.get("narration")!=values[index].get("narration"):return {}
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

static func local_formatting(item: Dictionary) -> Array[String]:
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
	return repairs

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
