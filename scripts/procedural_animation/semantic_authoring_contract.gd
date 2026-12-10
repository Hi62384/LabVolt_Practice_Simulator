extends RefCounted
## Canonical vocabulary shared by the source compiler, repair scope and
## authoring prompt. Normalize only understood equivalents; never erase
## unknown physical constraints or infer a numerical measurement.
const OBJECT_FIELDS: Array=["shape","size","relative_size","inside","around","attach","beside","above","below","left","right","side","clearance","rotation","material","label","count","pattern","teeth","turns","points","symbol","geometry","quantity","model","argument","range","x_label","y_label","function","y_range","motion","carrier","rate","route","bindings","overlap","pivot","drive","overlay","legend"]
const BEAT_FIELDS: Array=["focus","show","hide","actions","annotations","view","intent","observation_reason"]
const LINK_FIELDS: Array=["id","from","to","from_socket","to_socket","route","label"]
const RELATIONS: Array=["inside","around","attach","beside","above","below","left","right"]
const INTENTS: Array=["introduce","name_parts","static_relationship","process","comparison","inspect","continuous","transform","result"]
const SHAPES: Array=["group","box","rectangle","sphere","ellipse","cylinder","gear","pulley","spring","polygon","path","arrow","line","component","particles","graph","spatial","custom","human","phone","valve","atom","bench","sign","building","gauge","ring","arch","planet","lit_disc"]
const MATERIALS: Array=["abstract","schematic","metal","copper","wood","glass","plastic","rubber","liquid","tissue","paper","fabric","ceramic","stone","electron","positive_charge","nucleus","atom_outline"]
const MATERIAL_ALIASES: Dictionary={"masonry":"stone","granite":"stone","limestone":"stone","sandstone":"stone","concrete":"stone","brick":"stone","steel":"metal","iron":"metal","aluminum":"metal","aluminium":"metal","brass":"metal","bronze":"metal","water":"liquid","skin":"tissue","cloth":"fabric"}
const INTENT_ALIASES: Dictionary={"relationship":"static_relationship","definition":"static_relationship","define":"static_relationship","explain":"static_relationship","compare":"comparison","contrast":"comparison","demonstrate":"process","illustrate":"inspect","observation":"inspect","observe":"inspect","summary":"result","summarize":"result","conclusion":"result","introduction":"introduce","label":"name_parts","identify":"name_parts","motion":"continuous"}
const ROUTE_ALIASES: Dictionary={"direct":"straight","horizontal-first":"horizontal_first","vertical-first":"vertical_first","horizontal first":"horizontal_first","vertical first":"vertical_first","chain":"belt"}
const SYMBOLS: Array=["resistor","capacitor","inductor","battery","ac_source","switch","diode","led","transistor","transformer","motor","meter","ground","and","or","not","xor","nand","nor"]
const COMPONENT_ALIASES: Dictionary={"cell":"battery","dc source":"battery","dc voltage source":"battery","battery":"battery","resistor":"resistor","capacitor":"capacitor","inductor":"inductor","ac source":"ac_source","alternating source":"ac_source","switch":"switch","diode":"diode","led":"led","transistor":"transistor","transformer":"transformer","motor":"motor","ammeter":"meter","voltmeter":"meter","meter":"meter","ground":"ground"}

static func prompt() -> String:
	return "Shapes: "+", ".join(SHAPES)+". Materials: "+", ".join(MATERIALS)+". Intents: "+", ".join(INTENTS)+". Component symbols: "+", ".join(SYMBOLS)+". Named paths need 2–64 local points or an explicitly named link. Use human, phone, valve, atom, bench, sign, building, gauge, ring, arch, planet, lit_disc for recognizable forms. A gauge needle is a centered attached line with pivot:left. Use explicit local points for an arch profile. A lit_disc depicts a fixed left-lit sphere. Do not color atomic particles as metal. "

static func _note(changes: Array,field: String,kind: String,before: Variant,after: Variant) -> void:
	changes.append({"field":field,"kind":kind,"before":before,"after":after})

static func _word(value: Variant) -> String:
	return str(value).strip_edges().to_lower().replace("_"," ").replace("-"," ") if value is String else ""

static func _name(row: Dictionary) -> String:
	return _word(row.get("id",""))

static func _label(row: Dictionary) -> String:
	return _word(row.get("label",""))

static func _alias(row: Dictionary,field: String,mapping: Dictionary,path: String,changes: Array) -> void:
	var old: Variant=row.get(field)
	if not old is String:return
	var value: String=old.strip_edges().to_lower()
	if mapping.has(value):value=str(mapping[value])
	elif field=="material" and value not in MATERIALS:return
	elif field=="intent" and value not in INTENTS:return
	elif field=="route" and value not in ["straight","horizontal_first","vertical_first","belt"]:return
	if old!=value:
		row[field]=value
		_note(changes,path+"."+field,"canonical_vocabulary",old,value)

static func _kind(row: Dictionary,shape: String,path: String,changes: Array) -> void:
	if not row.get("shape") is String or row.shape!=shape:
		_note(changes,path+".shape","recognizable_illustration",row.get("shape"),shape)
		row.shape=shape

static func _material(row: Dictionary,material: String,path: String,changes: Array) -> void:
	if not row.get("material") is String or row.material!=material:
		_note(changes,path+".material","semantic_color",row.get("material"),material)
		row.material=material

static func normalize(source: Dictionary,changes: Array) -> void:
	if source.has("raw_scene"):return
	var objects: Variant=source.get("objects",[])
	if not objects is Array:return
	var by_name: Dictionary={}
	for item in objects:
		if item is Dictionary and item.get("id") is String:by_name[item.id]=item
	for index in objects.size():
		var row: Variant=objects[index]
		if not row is Dictionary or not row.get("shape") is String:continue
		var field: String="objects[%d]"%index
		var nested: Variant=row.get("placement")
		if nested is Dictionary and not nested.is_empty() and nested.keys().all(func(key):return key in RELATIONS or key in ["side","clearance"]) and nested.keys().filter(func(key):return key in RELATIONS).size()==1:
			var conflict: bool=nested.keys().any(func(key):return row.has(key) and JSON.stringify(row[key])!=JSON.stringify(nested[key]))
			conflict=conflict or RELATIONS.any(func(key):return row.has(key) and not nested.has(key))
			if not conflict:
				for key in nested:row[key]=nested[key]
				row.erase("placement")
				_note(changes,field+".placement","flatten_placement",nested,null)
		_alias(row,"material",MATERIAL_ALIASES,field,changes)
		if row.get("shape")=="spatial" and row.get("geometry") is Dictionary and row.geometry.get("parts") is Array:
			for part_index in row.geometry.parts.size():
				var part: Variant=row.geometry.parts[part_index]
				if part is Dictionary:_alias(part,"material",MATERIAL_ALIASES,field+".geometry.parts[%d]"%part_index,changes)
		var name: String=_name(row)
		var label: String=_label(row)
		if row.get("shape")=="component" and not row.has("symbol"):
			var symbol: String=str(COMPONENT_ALIASES.get(name,COMPONENT_ALIASES.get(label,"")))
			if not symbol.is_empty():
				row.symbol=symbol
				_note(changes,field+".symbol","unambiguous_component_symbol",null,symbol)
		# The source names the physical object. A phone or check valve is not
		# an electrical schematic component and has its own bounded glyph.
		if row.get("shape")=="component" and not row.has("symbol"):
			if name=="phone" or label=="phone":_kind(row,"phone",field,changes)
			elif name in ["inlet valve","outlet valve","check valve","one way valve"] or label in ["inlet valve","outlet valve","inlet check valve","outlet check valve","check valve","one way valve"]:_kind(row,"valve",field,changes)
		if row.get("shape")=="custom" and not row.has("geometry") and (name in ["you","stranger","person","human","pedestrian","student","teacher","worker","customer","passenger"] or label in ["you","stranger","person","human","pedestrian","student","teacher","worker","customer","passenger"]):
			_kind(row,"human",field,changes)
		if row.get("shape")=="group" and name in ["nearby people","other people","people","crowd"] and not objects.any(func(other):return other is Dictionary and ["inside","attach","around"].any(func(key):return other.get(key) is String and other[key]==str(row.get("id","")))):
			_kind(row,"human",field,changes)
			row.count=3;row.pattern="row"
			_note(changes,field+".count","illustrative_people_group",null,3)
		# Recognizable silhouettes, inferred only from an explicit named object.
		if row.shape in ["box","rectangle"] and not row.has("bindings") and not row.has("quantity"):
			if name=="bench" or label=="bench":_kind(row,"bench",field,changes)
			elif name in ["stop sign","bus stop sign"] or label=="bus stop sign":_kind(row,"sign",field,changes)
			elif name in ["safe place","staffed place","building"] or label in ["staffed place","building"]:_kind(row,"building",field,changes)
		if row.shape in ["ellipse","sphere"] and not row.has("bindings") and not row.has("quantity"):
			if name in ["gauge","gauge face","pressure gauge"] or label=="pressure gauge":_kind(row,"gauge",field,changes)
			elif name=="earth" or label=="earth":_kind(row,"planet",field,changes)
			elif (name=="moon" or label=="moon") and objects.any(func(other):return other is Dictionary and _name(other) in ["sunlight","sun"]):_kind(row,"lit_disc",field,changes)
			elif name in ["wheel","rear wheel","tire"] and row.get("material") is String and row.material=="rubber":_kind(row,"ring",field,changes)
		if row.shape=="path" and row.get("material") is String and row.material=="stone" and row.get("points") is Array and (name in ["vault","flying arch","mini arch","buttress"] or label in ["stone vault","flying buttress"]):_kind(row,"arch",field,changes)
		# Semantic palettes are used only on unambiguously microscopic glyphs.
		# A copper *conductor* remains copper colored.
		if row.get("shape") in ["sphere","ellipse","atom"]:
			if name in ["atom","copper atom"] or label in ["atom","atom (schematic)","copper atom"]:
				_kind(row,"atom",field,changes)
				_material(row,"atom_outline",field,changes)
			elif name=="nucleus" or label=="nucleus":
				_material(row,"nucleus",field,changes)
			elif name in ["electron","electrons","bound electron","free electron"] or label in ["electron (−)","electron (-)","free electron (−)","free electron (-)"]:
				_material(row,"electron",field,changes)
			elif name in ["proton","protons"] or label in ["proton (+)","protons (+)"]:
				_material(row,"positive_charge",field,changes)
		if row.get("shape")=="particles" and row.get("carrier") is String and row.carrier=="electron":_material(row,"electron",field,changes)
	var links: Variant=source.get("links",[])
	if links is Array:
		for index in links.size():
			var link: Variant=links[index]
			if link is Dictionary:_alias(link,"route",ROUTE_ALIASES,"links[%d]"%index,changes)
	# A duplicate empty path can be represented by its already-declared link.
	if links is Array:
		for index in range(objects.size()-1,-1,-1):
			var row: Variant=objects[index]
			if not row is Dictionary or not row.get("shape") is String or row.shape!="path" or row.has("points"):continue
			if not row.keys().all(func(k):return k in ["id","shape","label","material"]):continue
			var matches: Array=links.filter(func(link):return link is Dictionary and link.get("id") is String and link.id==str(row.get("id","")))
			if matches.size()!=1:continue
			if row.get("label") is String and not matches[0].has("label"):matches[0].label=row.label
			objects.remove_at(index)
			_note(changes,"objects[%d]"%index,"named_endpoint_geometry",row,matches[0].id)
	_redundant_presentation_cycles(objects,changes)
	# An explicitly named ellipse orbit is a geometric curve, not a filled
	# disk. Construct points around its declared center; radius is an
	# illustrative design dimension, not a physical distance.
	var beats: Variant=source.get("beats",[])
	if not beats is Array:return
	for index in beats.size():
		var beat: Variant=beats[index]
		if not beat is Dictionary:continue
		var field: String="beats[%d]"%index
		_alias(beat,"intent",INTENT_ALIASES,field,changes)
		if not beat.get("actions") is Array:continue
		for action in beat.actions:
			if not action is Dictionary or not action.get("op") is String:continue
			var subject: Variant=by_name.get(action.get("target"),{})
			if subject is Dictionary and subject.get("shape") in ["human"] and action.op=="move" and action.get("to") is String and by_name.has(action.to) and by_name[action.to].get("shape") in ["building"]:
				action.op="approach";_note(changes,field+".actions","approach_solid_destination","move","approach")
			if action.op!="follow":continue
			# A field already moving on this exact route needs visibility, not a second whole-field follower.
			if subject is Dictionary and subject.get("shape") in ["particles"] and subject.get("motion","flow") in ["flow","oscillate"] and subject.get("route") is String and action.get("path") is String and subject.route==action.path:
				action.op="flow";_note(changes,field+".actions","routed_particles_flow","follow","flow");continue
			var path: Variant=by_name.get(action.get("path"),{})
			if not path is Dictionary or not path.get("shape") is String or path.shape!="ellipse" or not path.get("around") is String:continue
			var orbit_name: String=_name(path)
			if "orbit" not in orbit_name and "orbit" not in _label(path):continue
			var center: Dictionary=by_name.get(path.around,{})
			var size: Variant=center.get("size",[1.5,1.5])
			if not size is Array or size.size()!=2 or not (size[0] is int or size[0] is float) or not (size[1] is int or size[1] is float):continue
			var radius: float=clampf(maxf(float(size[0]),float(size[1]))*1.1,.7,2.8)
			if path.get("size") is Array and path.size.size()==2 and (path.size[0] is int or path.size[0] is float) and (path.size[1] is int or path.size[1] is float):radius=clampf(maxf(float(path.size[0]),float(path.size[1]))*.5,.2,3.)
			var points: Array=[]
			for k in 49:
				var angle: float=PI+TAU*float(k)/48.
				points.append([radius*cos(angle),radius*sin(angle)])
			var path_field: String="objects[%d]"%objects.find(path)
			_kind(path,"path",path_field,changes)
			path.erase("relative_size")
			path.size=[radius*2.,radius*2.]
			path.points=points
			_note(changes,path_field+".points","elliptical_orbit_construction",null,points.size())
	# Convert explicit two-point lines to real path geometry if they are
	# used as a route. Keep the identity and relative placement unchanged.
	for index in objects.size():
		var row: Variant=objects[index]
		if not row is Dictionary or not row.get("shape") is String or row.shape!="line":continue
		if objects.any(func(other):return other is Dictionary and other.get("route") is String and other.route==str(row.get("id",""))) or beats.any(func(beat):return beat is Dictionary and beat.get("actions") is Array and beat.actions.any(func(action):return action is Dictionary and action.get("path") is String and action.path==str(row.get("id","")))):
			var field: String="objects[%d]"%index
			_kind(row,"path",field,changes)
			if not row.has("points"):
				var length: float=1.5
				var size: Variant=row.get("size",[])
				if size is Array and size.size()==2 and (size[0] is int or size[0] is float):length=clampf(float(size[0]),.06,6.)
				row.points=[[-length*.5,0.],[length*.5,0.]]
				_note(changes,field+".points","straight_line_route",null,row.points)


static func _direction(row: Dictionary,key: String) -> Vector2:
	if key in ["above","below","left","right"]:return {"above":Vector2.UP,"below":Vector2.DOWN,"left":Vector2.LEFT,"right":Vector2.RIGHT}[key]
	if key=="beside":return {"top":Vector2.UP,"bottom":Vector2.DOWN,"left":Vector2.LEFT,"right":Vector2.RIGHT}.get(row.get("side","right"),Vector2.ZERO)
	return Vector2.ZERO

static func _redundant_presentation_cycles(objects: Array,changes: Array) -> void:
	var rows: Dictionary={}
	for row in objects:
		if row is Dictionary and row.get("id") is String:rows[row.id]=row
	for candidate in objects:
		if not candidate is Dictionary or not candidate.get("id") is String or candidate.has("relative_size") or candidate.has("clearance"):continue
		var relations: Array=RELATIONS.filter(func(key):return candidate.has(key))
		if relations.size()!=1:continue
		var edge: String=relations[0]
		var direction:=_direction(candidate,edge)
		if direction==Vector2.ZERO or not candidate.get(edge) is String:continue
		var target: String=candidate[edge]
		var seen: Array=[candidate.id]
		var valid:=true
		var implied:=false
		while target!=candidate.id:
			if not rows.has(target) or target in seen:valid=false;break
			seen.append(target)
			var row: Dictionary=rows[target]
			var next: Array=RELATIONS.filter(func(key):return row.has(key))
			if next.size()!=1 or not row.get(next[0]) is String:valid=false;break
			var step:=_direction(row,next[0])
			if step==Vector2.ZERO or step.dot(direction)>0.:valid=false;break
			if step.dot(direction)<0.:implied=true
			target=row[next[0]]
		if valid and implied and seen.size()>2:
			var old: String=candidate[edge]
			candidate.erase(edge);candidate.erase("side")
			_note(changes,"objects[%d].%s"%[objects.find(candidate),edge],"redundant_directional_cycle",old,null)

static func preflight(source: Dictionary) -> Array:
	var issues: Array=[]
	if source.has("raw_scene"):return issues
	var objects: Variant=source.get("objects")
	if objects is Array:
		for index in objects.size():
			var row: Variant=objects[index]
			if not row is Dictionary:continue
			var field: String="objects[%d]"%index
			for key in row:
				if key!="id" and key not in OBJECT_FIELDS:issues.append({"field":field+"."+str(key),"code":"unknown_object_field","message":"Unknown object field '"+str(key)+"'. Use a canonical field or remove only irrelevant metadata."})
			if row.get("material","abstract") not in MATERIALS:issues.append({"field":field+".material","code":"unknown_material","message":"Use a supported material style: "+", ".join(MATERIALS)+"."})
			if row.get("shape") not in SHAPES:issues.append({"field":field+".shape","code":"unknown_shape","message":"Use a supported semantic shape."})
			if row.get("shape") is String and row.shape=="component" and row.get("symbol") not in SYMBOLS:issues.append({"field":field+".symbol","code":"unknown_component","message":"Use an exact electrical component symbol; for a non-electrical object use an appropriate shape."})
			if row.get("shape") in ["path","polygon"] and (not row.get("points") is Array or row.points.size()<(3 if row.shape=="polygon" else 2) or row.points.size()>64):issues.append({"field":field+".points","code":"missing_path_geometry","message":"Provide bounded local points or an explicit named endpoint connection."})
	var beats: Variant=source.get("beats")
	if beats is Array:
		for index in beats.size():
			var beat: Variant=beats[index]
			if beat is Dictionary and beat.has("intent") and beat.intent not in INTENTS:issues.append({"field":"beats[%d].intent"%index,"code":"unknown_intent","message":"Use a supported teaching intent: "+", ".join(INTENTS)+"."})
	var links: Variant=source.get("links",[])
	if links is Array:
		for index in links.size():
			var link: Variant=links[index]
			if link is Dictionary and link.get("route","straight") not in ["straight","horizontal_first","vertical_first","belt"]:issues.append({"field":"links[%d].route"%index,"code":"unknown_route","message":"Use straight, horizontal_first, vertical_first or belt; explicit path names belong in motion actions."})
	return issues.slice(0,32)

## The same machine-readable vocabulary drives the provider format and
## the compiler. Optional fields remain optional; numeric formulas and
## geometry still pass the authoritative local compiler.
static func _array(items: Dictionary) -> Dictionary:
	return {"type":"array","items":items}

static func _enum(values: Array) -> Dictionary:
	return {"type":"string","enum":values.duplicate()}

static func _object(properties: Dictionary,required: Array=[]) -> Dictionary:
	return {"type":"object","properties":properties,"required":required,"additionalProperties":false}

static func response_format() -> Dictionary:
	var string: Dictionary={"type":"string"}
	var number: Dictionary={"type":"number"}
	var generic: Dictionary={"type":"object"}
	var props: Dictionary={"id":string}
	for field in OBJECT_FIELDS:props[field]=string
	for field in ["size","range","y_range"]:props[field]=_array(number)
	for field in ["relative_size","clearance","rotation","rate"]:props[field]=number
	for field in ["count","teeth","turns"]:props[field]={"type":"integer"}
	for field in ["geometry","bindings","quantity","drive"]:props[field]=generic
	props.shape=_enum(SHAPES);props.material=_enum(MATERIALS);props.symbol=_enum(SYMBOLS)
	props.points=_array(_array(number));props.overlap=_array(string)
	props.side=_enum(["top","bottom","left","right","center"])
	props.pivot=props.side;props.pattern=_enum(["grid","row","radial"])
	props.carrier=_enum(["electron","packet","particle"])
	props.motion=_enum(["flow","oscillate","thermal"])
	var annotation:=_object({"target":string,"text":string,"quantity":string,"unit":string},["target","text"])
	var beat:=_object({"say":string,"focus":_array(string),"intent":_enum(INTENTS),"show":_array(string),"hide":_array(string),"actions":_array(generic),"annotations":_array(annotation),"view":_enum(["auto","overview","closeup"]),"observation_reason":string},["say","focus","intent"])
	var link:=_object({"id":string,"from":string,"to":string,"from_socket":string,"to_socket":string,"route":_enum(["straight","horizontal_first","vertical_first","belt"]),"label":string},["from","to"])
	var root:=_object({"title":string,"objects":_array(_object(props,["id","shape"])),"beats":_array(beat),"links":_array(link),"model":generic,"circuit":{"type":"boolean"},"raw_scene":generic},["title","beats"])
	return {"type":"json_schema","name":"animation_semantic_v2","strict":false,"schema":root}
