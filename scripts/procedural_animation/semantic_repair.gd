extends RefCounted
## Deterministic presentation aliases and exact-field semantic repair.
## No repair can award approval. The complete replacement scene is validated
## again, and a reviewer must independently approve it.
const Authoring=preload("res://scripts/procedural_animation/authoring_normalization.gd")
const Annotations=preload("res://scripts/procedural_animation/semantic_annotations.gd")
const Contract=preload("res://scripts/procedural_animation/semantic_authoring_contract.gd")
const Recipes=preload("res://scripts/procedural_animation/semantic_recipe_lifting.gd")
const Blueprints=preload("res://scripts/procedural_animation/semantic_blueprints.gd")
const ModelNames=preload("res://scripts/procedural_animation/semantic_model_names.gd")
const FluxStates=preload("res://scripts/procedural_animation/semantic_flux_states.gd")
const VisualStory=preload("res://scripts/procedural_animation/semantic_visual_story.gd")
const MAX_PATCH_FIELDS:=12
const COMPLEMENTARY_TOOLS:=["assembly","graph","comparison","ratio","material_section","particle_structure","wave","oscillator","transmission","piston","cantilever"]
const OBJECT_FIELDS=Contract.OBJECT_FIELDS
const PART_FIELDS:=["shape","size","relative_size","inside","attach","beside","side","clearance","rotation","material","color","taper","count","axis","radius","profile","outline","points","turns","teeth","wall","opening","surface","vertices","triangles","morph_vertices","morph_surface","bindings","cut","pivot","skin","petals","wings","offset","path_spec","morph_path","morph_path_spec","flow_rate","flow_count","flow_radius"]
const BEAT_FIELDS=Contract.BEAT_FIELDS
const LAYOUT_CODES:=["layout","overlap","unintended_overlap","geometry_clipping","clipping","label_overlap","label_ink_obstruction","annotation","readability","graph_plot_size","graph_annotation_overflow","rendered_text_size","label_clipping","visibility"]
const CONTENT_CODES:=["physical_accuracy","wrong_formula","quantity_mismatch","motion_mismatch","missing_visual","incorrect_geometry","wrong_relationship","incorrect_motion","incorrect_quantity","scientific_error","model_mismatch","graph_mismatch","incorrect_connection"]
const UNIT_DIMENSIONS: Dictionary={"voltage":"voltage","peak_voltage":"voltage","current":"current","resistance":"resistance","energy":"energy","charge":"charge","interval":"time","period":"time","cycles_per_second":"frequency"}
const UNIT_NAMES: Dictionary={"voltage":["V","volt","volts","J/C","joule per coulomb","joules per coulomb"],"current":["A","amp","amps","ampere","amperes"],"resistance":["Ω","ohm","ohms"],"energy":["J","joule","joules"],"charge":["C","coulomb","coulombs"],"time":["s","second","seconds"],"frequency":["Hz","hertz","cycles/s"],"volume":["L","liter","liters","litre","litres"],"mass":["g","gram","grams"],"count":["item","items"]}
const SMALL_NUMBERS: Dictionary={"zero":0.,"one":1.,"two":2.,"three":3.,"four":4.,"five":5.,"six":6.,"seven":7.,"eight":8.,"nine":9.,"ten":10.}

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

## Parse an entire literal of the expected dimension. A model identifier is
## never parsed, a wrong unit is never discarded, and illustrative prose is
## not a measured value. This deliberately does not evaluate arithmetic.
static func quantity_literal(value: Variant,dimension: String,model: Dictionary={}) -> Variant:
	if not value is String:return value
	if model.get("parameters",{}).has(value) or model.get("derived",{}).has(value):return value
	var text: String=value.strip_edges()
	var number: RegExMatch=RegEx.create_from_string("^([+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?|zero|one|two|three|four|five|six|seven|eight|nine|ten)(?:\\s*([^0-9\\s].*))?$").search(text)
	if number==null:return value
	var unit:=number.get_string(2).strip_edges()
	if not unit.is_empty() and unit not in UNIT_NAMES.get(dimension,[]):return value
	var token:=number.get_string(1)
	# Spelled-out numbers need an explicit unit to avoid converting a name
	# such as "one" into a quantity accidentally.
	if SMALL_NUMBERS.has(token) and unit.is_empty():return value
	if token.length()>64:return value
	var exponent:=RegEx.create_from_string("[eE]([+-]?[0-9]+)$").search(token)
	if exponent!=null and abs(int(exponent.get_string(1)))>308:return value
	var parsed: float=float(SMALL_NUMBERS[token]) if SMALL_NUMBERS.has(token) else token.to_float()
	return parsed if is_finite(parsed) else value

static func _director_normalize(source: Dictionary,changes: Array) -> void:
	if not source.get("director") is Dictionary:return
	var panels: Variant=source.director.get("panels",[])
	if not panels is Array:return
	var model: Dictionary=source.get("model",{}) if source.get("model",{}) is Dictionary else {}
	for index in panels.size():
		var panel: Variant=panels[index]
		if not panel is Dictionary:continue
		var path: String="director.panels[%d]"%index
		if panel.get("tool") is String:
			var canonical: String=panel.tool.strip_edges().to_lower().replace("-","_").replace(" ","_")
			if canonical in Contract.DIRECTOR_TOOLS and panel.tool!=canonical:
				changes.append({"field":path+".tool","kind":"canonical_director_tool","before":panel.tool,"after":canonical});panel.tool=canonical
		if not panel.get("options") is Dictionary:continue
		if panel.get("tool")=="assembly" and panel.options.get("parts") is Array:
			for part_index in panel.options.parts.size():
				var part: Variant=panel.options.parts[part_index]
				if part is Dictionary and part.get("shape")=="path" and (part.get("path_spec") is Dictionary or (part.get("points") is Array and part.points.size()>=2 and part.points.all(func(point):return point is Array and point.size()==3))):
					part.shape="tube"
					changes.append({"field":path+".options.parts[%d].shape"%part_index,"kind":"explicit_native_path_alias","before":"path","after":"tube"})
		for key in panel.options:
			var dimension: String=str(UNIT_DIMENSIONS.get(key,""))
			if key=="packet_weight":dimension=str({"C":"charge","L":"volume","g":"mass","items":"count"}.get(panel.options.get("unit",""),""))
			if dimension.is_empty():continue
			var before: Variant=panel.options[key]
			var parsed: Variant=quantity_literal(before,dimension,model)
			if typeof(before)!=typeof(parsed):
				panel.options[key]=parsed
				changes.append({"field":path+".options."+str(key),"kind":"dimension_checked_literal","before":before,"after":parsed})
		# A provider can put energy-per-charge in its energy slot. That is
		# not an energy literal: use E=(E/Q)*Q only when both explicit numeric
		# charge and voltage corroborate the same dimensional relationship.
		if panel.get("tool")=="series_circuit" and panel.options.get("energy") is String and (panel.options.get("charge") is int or panel.options.get("charge") is float) and (panel.options.get("voltage") is int or panel.options.get("voltage") is float):
			var energy_text: String=panel.options.energy
			var per_charge: Variant=quantity_literal(energy_text,"voltage",model)
			if ("per coulomb" in energy_text or "J/C" in energy_text) and (per_charge is int or per_charge is float) and float(panel.options.charge)>0. and is_equal_approx(float(per_charge),float(panel.options.voltage)):
				panel.options.energy=float(per_charge)*float(panel.options.charge)
				changes.append({"field":path+".options.energy","kind":"dimension_checked_energy_product","before":energy_text,"after":panel.options.energy,"charge":panel.options.charge,"voltage":panel.options.voltage})
	var beats: Variant=source.get("beats",[])
	if not beats is Array:return
	for index in beats.size():
		var beat: Variant=beats[index]
		if not beat is Dictionary or not beat.get("actions") is Array:continue
		for action in beat.actions:
			if not action is Dictionary or not action.get("op") is String:continue
			var canonical: String=action.op.strip_edges().to_lower().replace("-","_").replace(" ","_")
			if canonical in Contract.DIRECTOR_ACTIONS+Contract.SEMANTIC_ACTIONS and canonical!=action.op:
				changes.append({"field":"beats[%d].actions"%index,"kind":"canonical_director_operation","before":action.op,"after":canonical});action.op=canonical

static func normalize(source: Dictionary) -> Dictionary:
	var result:=source.duplicate(true)
	var changes: Array=[]
	ModelNames.normalize(result,changes)
	_director_normalize(result,changes)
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
	result=Recipes.normalize(result,changes)
	result=FluxStates.normalize(result,changes)
	result=Blueprints.normalize(result,changes)
	Contract.normalize_director_actions(result,changes)
	Contract.normalize_comparable_graphs(result,changes)
	# Recipe lowering can replace the root dictionary. Preserve the
	# caller's quality policy even when its geometry is compiled into a
	# different representation; invalid non-boolean values still fail.
	if source.has("visual_story"):result.visual_story=source.visual_story
	VisualStory.normalize(result,changes)
	return {"source":result,"changes":changes}

static func _find(source: Dictionary,section: String,id: String) -> Dictionary:
	if section=="director" and id=="story" and source.get("director") is Dictionary:return source.director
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
		if panel.is_empty():
			panel=_find(source,"panel",id.left(slash))
			if panel.get("tool")=="assembly":geometry=panel.get("options",{})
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
	if section=="director":
		return not layout_only and field=="append_panel" and id=="story" and source.get("visual_story",false) is bool and bool(source.get("visual_story",false)) and row.get("panels") is Array and row.panels.size()<4
	if section=="panel":return not layout_only and field in ["options","tool"]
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
	# Real local progression findings are mapped back to the original
	# authored clause, not the expanded playback beat or a guessed object.
	var progression_issues: Array=receipt.get("visual_progression",{}).get("issues",[]).duplicate(true)
	progression_issues.append_array(outcome.get("local_motion_issues",[]))
	if source.get("visual_story",false) is bool and bool(source.get("visual_story",false)):
		# Map actual local motion failures to original authored cues.
		var segments: Array=receipt.get("pacing",{}).get("segments",[])
		for issue in receipt.get("director_quality",{}).get("issues",[]):
			if not issue is Dictionary or issue.get("code") not in ["missing_physical_motion","insufficient_visual_structure"]:continue
			var compiled_index:=int(issue.get("beat",0))-1
			if compiled_index<0 or compiled_index>=segments.size():continue
			var mapped: Dictionary=issue.duplicate(true);mapped.source_index=segments[compiled_index].source_index
			progression_issues.append(mapped)
	# First reserve the coupled action/focus fields for each affected
	# authored beat. Optional panel edits must not starve later defects.
	var diagnosed: Array=[]
	for issue in progression_issues:
		if not issue is Dictionary:continue
		var index:=int(issue.get("source_index",-1))
		if index<0 or index>=source.get("beats",[]).size() or index in diagnosed:continue
		diagnosed.append(index)
		var id: String="beat"+str(index+1)
		var reason: String=str(issue.get("message","The visible demonstration does not advance."))
		_add(allowed,source,{"section":"beat","id":id,"field":"actions"},false,reason)
		_add(allowed,source,{"section":"beat","id":id,"field":"focus"},false,"Keep the changed geometry visible during its spoken cue.")
	for issue in progression_issues:
		if not issue is Dictionary:continue
		var index:=int(issue.get("source_index",-1))
		if index<0 or index>=source.get("beats",[]).size():continue
		var id: String="beat"+str(index+1)
		var reason: String=str(issue.get("message","The visible demonstration does not advance."))
		_add(allowed,source,{"section":"beat","id":id,"field":"actions"},false,reason)
		_add(allowed,source,{"section":"beat","id":id,"field":"focus"},false,"Keep the changed geometry visible during its spoken cue.")
		if issue.get("code") in ["stagnant_visual_story","undemonstrated_change","unrealized_spoken_action","idle_motion_window","missing_physical_motion","insufficient_visual_structure"] and allowed.any(func(row):return row.target=={"section":"beat","id":id,"field":"focus"}):
			_add(allowed,source,{"section":"director","id":"story","field":"append_panel"},false,"If the existing mechanism cannot explain this concept, append ONE complementary physical assembly, graph or comparison with a new ID; use it in an allowed beat and keep existing panels and their facts intact.")
		if issue.get("code")=="stagnant_visual_story":_add(allowed,source,{"section":"beat","id":id,"field":"view"},false,"Use a relevant new view only when it reveals actual geometry; do not replace physical changes with zoom.")
		# A static assembly may actually lack a part or deformation
		# needed by the requested demonstration. Give one bounded repair
		# authority over its geometry rather than retrying impossible actions.
		var beat: Dictionary=source.beats[index]
		for reference in beat.get("focus",[]):
			if not reference is String:continue
			var panel_id: String=reference.get_slice("/",0)
			var panel:=_find(source,"panel",panel_id)
			if panel.get("tool")=="assembly":
				_add(allowed,source,{"section":"panel","id":panel_id,"field":"options"},false,"Add or revise only the necessary physical parts, bindings or morph geometry. Preserve existing part identities, attachments, narration and supplied measurements.")
				break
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
		var part_match:=RegEx.create_from_string("^director\\.([^./]+)\\.parts\\[([0-9]+)\\]\\.([a-z_]+)$").search(field)
		if part_match!=null:
			var panel_id: String=part_match.get_string(1)
			var panel:=_find(source,"panel",panel_id)
			var parts: Variant=panel.get("options",{}).get("parts",[])
			var part_index:=int(part_match.get_string(2))
			if parts is Array and part_index<parts.size() and parts[part_index] is Dictionary:
				_add(allowed,source,{"section":"part","id":panel_id+"/"+str(parts[part_index].get("id","")),"field":part_match.get_string(3)},false,error)
			if not allowed.is_empty():return
		var panel_field:=RegEx.create_from_string("^director\\.panels\\[([0-9]+)\\]\\.(tool|options)$").search(field)
		if panel_field!=null:
			var rows: Variant=source.get("director",{}).get("panels",[])
			var index:=int(panel_field.get_string(1))
			if rows is Array and index<rows.size() and rows[index] is Dictionary:
				_add(allowed,source,{"section":"panel","id":str(rows[index].get("id","")),"field":panel_field.get_string(2)},false,error)
			return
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
	# Visibility and operations are a dependency pair: a focus-only patch
	# must not leave an operation pointing at a panel that it just hid.
	if kind=="beat" and member in ["focus","actions"] and source.get("director") is Dictionary:
		_add(allowed,source,{"section":"beat","id":id,"field":"actions" if member=="focus" else "focus"},false,"Keep operation targets visible while repairing this beat. "+error)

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
		var current:=_find(source,str(target.section),str(target.id))
		if target.section=="director":
			current={"existing_panel_ids":current.get("panels",[]).map(func(panel):return panel.get("id","")),"remaining_slots":4-current.get("panels",[]).size()}
		# For a long authored beat, repeat only its field and spoken
		# context, not every action/annotation for every allowed target.
		if target.section=="beat":
			var excerpt: Dictionary={"say":current.get("say",""),"focus":current.get("focus",[])}
			excerpt[target.field]=current.get(target.field)
			current=excerpt
		excerpts.append({"target":target,"current":current,"reason":row.reason})
	var names: Array=[]
	for object in source.get("objects",[]):
		if object is Dictionary:names.append({"id":object.get("id"),"shape":object.get("shape")})
	for panel in source.get("director",{}).get("panels",[]):
		if panel is Dictionary:names.append({"id":panel.get("id"),"tool":panel.get("tool")})
	var context: Dictionary={"allowed":excerpts,"available_objects":names,"model":source.get("model",{}),"narration":exact_narration}
	# Exact neighboring geometry and original cue order matter for route
	# repairs and named joints. Include a compact inventory of the affected
	# assemblies, never a second full unscoped composition request.
	var native_ids: Array=[]
	for row in allowed:
		var target: Dictionary=row.target
		if target.section=="part":
			var panel_id: String=target.id.get_slice("/",0)
			if panel_id not in native_ids:native_ids.append(panel_id)
		elif target.section=="beat":
			var beat:=_find(source,"beat",target.id)
			for focus in beat.get("focus",[]):
				var panel_id: String=str(focus).get_slice("/",0)
				if _find(source,"panel",panel_id).get("tool")=="assembly" and panel_id not in native_ids:native_ids.append(panel_id)
	var native_context: Array=[]
	for id in native_ids:
		var panel:=_find(source,"panel",id)
		if panel.get("tool")!="assembly":continue
		var parts: Array=[]
		for part in panel.get("options",{}).get("parts",[]):
			if not part is Dictionary:continue
			var descriptor: Dictionary={}
			for key in ["id","shape","size","inside","attach","beside","side","offset","pivot","rotation","color","taper","radius","path_spec","morph_path_spec","surface","morph_surface","bindings"]:
				if part.has(key):descriptor[key]=part[key]
			parts.append(descriptor)
		var cues: Array=[]
		for i in source.get("beats",[]).size():
			var beat: Dictionary=source.beats[i]
			if beat.get("focus",[]).any(func(focus):return str(focus).get_slice("/",0)==id) or beat.get("actions",[]).any(func(action):return action is Dictionary and str(action.get("target","")).get_slice("/",0)==id):
				cues.append({"id":"beat"+str(i+1),"say":beat.get("say",""),"focus":beat.get("focus",[]),"actions":beat.get("actions",[])})
		native_context.append({"panel":id,"parts":parts,"cues":cues})
	if not native_context.is_empty() and JSON.stringify(native_context).length()<=6500:context.native_dependencies=native_context
	var result: String="Repair only the explicitly allowed semantic fields; fix related allowed defects together. Native curves use path_spec:{kind:line,from,to}|{kind:arc,radius,axis,angle,segments}|{kind:spline,points,segments,closed} with local 3D geometry. A deforming curve needs matching morph_path_spec; surfaces use morph_surface:{x,y,z} on the existing grid. Supply explicit geometry, not a size-only path. Use parent groups, offset and pivot to preserve joint axes. Return one JSON object {\"semantic_patch\":[{\"section\":\"object|part|beat|derived|annotation|link|panel|director\",\"id\":\"exact allowed id\",\"field\":\"exact allowed field\",\"value\":replacement}]}. Do not change unrelated values, narration, identities, or invent intentional contact to bypass layout. Correct missing demonstrations with visible geometry and physical actions; labels alone are not a correction. An action cue is an exact unique phrase in that beat's narration. Beat IDs are beat1, beat2, etc.; annotation IDs are beat1/annotation1; link IDs are link1, link2, etc. Use the allowed canonical field names. If director/story/append_panel is allowed, value is ONE {id,tool,options} with a new ID; existing panels cannot be replaced. Use the new panel in a permitted beat's focus and add relevant physical actions. Supported complementary tools: assembly, graph, comparison, ratio, material_section, particle_structure, wave, oscillator, transmission, piston, cantilever. Numeric annotations require exact declared model names. Panel values are numbers without unit suffixes or exact declared quantity names; qualitative:true is required for a circuit without numerical measurements. Keep every operation's target visible in focus. When focus and actions are both allowed, repair that dependency together; do not delete the mechanism or its requested physical operation to make validation pass. Set an optional annotation quantity or unit to null to remove that field; never invent numbers. Use semantic fields, not renderer coordinates. If impossible, return an empty semantic_patch. No Markdown. The host recompiles and independently reviews every change.\n"+Contract.operation_guidance(source)+"\n"+JSON.stringify(context)
	return result if result.length()<=18000 else ""

static func apply(source: Dictionary,allowed: Array,reply: Variant) -> Dictionary:
	if not reply is Dictionary or reply.size()!=1 or not reply.get("semantic_patch") is Array:return _fail("Expected a single semantic_patch array.")
	var operations: Array=reply.semantic_patch
	if operations.is_empty() or operations.size()>MAX_PATCH_FIELDS:return _fail("The provider did not supply a bounded correction.")
	var revised:=source.duplicate(true)
	var changes: Array=[];var visited: Array=[];var appended:=""
	for operation in operations:
		if not operation is Dictionary or operation.size()!=4 or not operation.has("value"):return _fail("Each patch replaces one exact allowed field.")
		var target: Dictionary={"section":operation.get("section"),"id":operation.get("id"),"field":operation.get("field")}
		if not allowed.any(func(row):return row.target==target) or visited.has(target):return _fail("Patch changes an unrelated or duplicate field.")
		visited.append(target)
		var row:=_find(revised,str(target.section),str(target.id))
		if row.is_empty():return _fail("Patch target is missing.")
		if target.section=="director":
			var panel: Variant=operation.value
			if not _field_allowed(revised,target,false) or not appended.is_empty() or not panel is Dictionary or panel.size()!=3 or not panel.get("id") is String or RegEx.create_from_string("^[a-z][a-z0-9_]{0,23}$").search(panel.id)==null or panel.get("tool") not in COMPLEMENTARY_TOOLS or not panel.get("options") is Dictionary:return _fail("Complementary repair must append one bounded semantic panel.")
			if row.panels.any(func(existing):return not existing is Dictionary or existing.get("id")==panel.id):return _fail("Complementary repair cannot replace an existing panel.")
			row.panels.append(panel.duplicate(true));appended=panel.id
			changes.append(target);continue
		if JSON.stringify(row.get(target.field))==JSON.stringify(operation.value):continue
		if target.section=="annotation" and target.field in ["quantity","unit"] and operation.value==null:row.erase(target.field)
		else:row[target.field]=operation.value
		changes.append(target)
	if changes.is_empty():return _fail("Patch contains no effective correction.")
	if not appended.is_empty():
		var used:=false
		for target in changes:
			if target.section!="beat" or target.field!="focus":continue
			var beat:=_find(revised,"beat",str(target.id))
			if beat.get("focus",[]) is Array and beat.focus.any(func(id):return id is String and id.get_slice("/",0)==appended):used=true
		if not used:return _fail("Complementary panel must be used in an explicitly repaired beat.")
	if revised.get("director") is Dictionary:
		for target in changes:
			if target.section!="beat" or target.field not in ["focus","actions"]:continue
			var beat:=_find(revised,"beat",str(target.id))
			if not beat.get("focus") is Array or not beat.get("actions",[]) is Array:continue
			var visible: Array=[]
			for id in beat.focus:
				if id is String:visible.append(id.get_slice("/",0))
			for action in beat.get("actions",[]):
				if action is Dictionary and action.get("target") is String and action.get("op") not in ["sweep","show"] and action.target.get_slice("/",0) not in visible:
					return _fail("Patch hides an operation target. Repair focus and actions together without dropping the physical explanation.")
	if JSON.stringify(revised).to_utf8_buffer().size()>24000:return _fail("Patched source exceeds the semantic byte budget.")
	return {"ok":true,"source":revised,"changes":changes}
