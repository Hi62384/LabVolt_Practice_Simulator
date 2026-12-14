extends RefCounted
## Canonical vocabulary shared by the source compiler, repair scope and
## authoring prompt. Normalize only understood equivalents; never erase
## unknown physical constraints or infer a numerical measurement.
## Stable host-owned document protocol marker. Keep the transport and prompt
## builder on one contract even when the authoring guidance changes.
const SEMANTIC_PLAN_PREFIX:="Return ONE compact JSON animation plan"
const OBJECT_FIELDS: Array=["shape","size","relative_size","inside","around","attach","beside","above","below","left","right","side","clearance","rotation","material","label","count","pattern","teeth","turns","points","symbol","geometry","quantity","model","argument","range","x_label","y_label","function","y_range","motion","carrier","rate","route","bindings","overlap","pivot","drive","overlay","legend"]
const BEAT_FIELDS: Array=["focus","show","hide","actions","annotations","view","shot","intent","observation_reason"]
const DIRECTOR_TOOLS: Array=["material_section","particle_structure","series_circuit","flux_meter","ratio","assembly","graph","transmission","piston","comparison","cantilever","wave","oscillator","ac_circuit"]
const DIRECTOR_ACTIONS: Array=["reveal_interior","demonstrate_flow","transfer_energy","measure_between","reverse_probes","show_waveform","operate","sweep","show","hide","set_mode","increase_resistance","highlight","oscillate","reciprocate","connect","label","spin","stop_spin","stop_flow","bend_wire","stretch_wire","move_load","trace_node","compare_nodes","replace_load"]
# The operation matrix is used by the authoring prompt, preflight, and
# repair prompt. Common visibility cues are deliberately tool-independent.
const TOOL_OPERATIONS: Dictionary={
	"material_section":["reveal_interior","demonstrate_flow"],
	"particle_structure":[],
	"series_circuit":["connect","demonstrate_flow","transfer_energy","increase_resistance","measure_between","reverse_probes","bend_wire","stretch_wire","move_load","trace_node","compare_nodes","replace_load"],
	"flux_meter":["demonstrate_flow"],
	"ratio":[],
	"assembly":["move","slide","follow","rotate","spin","stop_spin","scale","expand","compress","hinge","oscillate","reciprocate","explode","reassemble","section","grab","release","surface_slide","flow","stop_flow","deform","wave","flap"],
	"graph":["draw"],
	"transmission":["operate"],
	"piston":["operate"],
	"comparison":[],
	"cantilever":["operate"],
	"wave":[],
	"oscillator":[],
	"ac_circuit":["connect","demonstrate_flow","show_waveform","set_mode","transfer_energy"]}
const COMMON_CUES: Array=["show","hide","highlight","label","sweep"]
const FLOW_TOOLS: Array=["material_section","series_circuit","flux_meter","ac_circuit"]
const ROLE_ALIASES: Dictionary={"series_circuit":{"battery":"source","voltmeter":"probes"},"ac_circuit":{"battery":"source","resistor":"load","current":"current","plot":"waveform"},"flux_meter":{"meter":"current","line":"plane"}}

const SEMANTIC_ACTIONS: Array=["move","approach","follow","rotate","hinge","scale","expand","compress","draw","sweep","flow","slide","surface_slide","grab","release","explode","reassemble","section","deform","morph","wave","flap","show","hide","highlight"]
const LINK_FIELDS: Array=["id","from","to","from_socket","to_socket","route","label"]
const RELATIONS: Array=["inside","around","attach","beside","above","below","left","right"]
const INTENTS: Array=["introduce","name_parts","static_relationship","process","comparison","inspect","continuous","transform","result"]
const SHAPES: Array=["group","box","rectangle","sphere","ellipse","cylinder","gear","pulley","spring","polygon","path","arrow","line","component","particles","graph","spatial","custom","human","phone","valve","atom","bench","sign","building","gauge","ring","arch","planet","lit_disc","caption","bus_sign"]
const MATERIALS: Array=["abstract","schematic","metal","copper","wood","glass","plastic","rubber","liquid","tissue","paper","fabric","ceramic","stone","electron","positive_charge","nucleus","atom_outline"]
const MATERIAL_ALIASES: Dictionary={"masonry":"stone","granite":"stone","limestone":"stone","sandstone":"stone","concrete":"stone","brick":"stone","steel":"metal","iron":"metal","aluminum":"metal","aluminium":"metal","brass":"metal","bronze":"metal","water":"liquid","skin":"tissue","cloth":"fabric"}
const INTENT_ALIASES: Dictionary={"relationship":"static_relationship","definition":"static_relationship","define":"static_relationship","explain":"static_relationship","compare":"comparison","contrast":"comparison","demonstrate":"process","illustrate":"inspect","observation":"inspect","observe":"inspect","summary":"result","summarize":"result","conclusion":"result","introduction":"introduce","label":"name_parts","identify":"name_parts","motion":"continuous"}
const ROUTE_ALIASES: Dictionary={"direct":"straight","horizontal-first":"horizontal_first","vertical-first":"vertical_first","horizontal first":"horizontal_first","vertical first":"vertical_first","chain":"belt"}
const SYMBOLS: Array=["resistor","capacitor","inductor","battery","ac_source","switch","diode","led","transistor","transformer","motor","meter","ground","and","or","not","xor","nand","nor"]
const COMPONENT_ALIASES: Dictionary={"cell":"battery","dc source":"battery","dc voltage source":"battery","battery":"battery","resistor":"resistor","capacitor":"capacitor","inductor":"inductor","ac source":"ac_source","alternating source":"ac_source","switch":"switch","diode":"diode","led":"led","transistor":"transistor","transformer":"transformer","motor":"motor","ammeter":"meter","voltmeter":"meter","meter":"meter","ground":"ground"}

static func operations_for(tool: String,options: Dictionary={}) -> Array:
	var result: Array=COMMON_CUES.duplicate()
	result.append_array(TOOL_OPERATIONS.get(tool,[]))
	if tool=="series_circuit":
		if options.get("diagram",false):
			for op in ["transfer_energy","increase_resistance","measure_between","reverse_probes","replace_load"]:result.erase(op)
		else:
			for op in ["bend_wire","stretch_wire","move_load","trace_node","compare_nodes"]:result.erase(op)
			if not bool(options.get("qualitative",false)) or options.has("resistance"):result.erase("increase_resistance")
			if not options.get("replacement",false):result.erase("replace_load")
	return result

static func operation_guidance(source: Dictionary={}) -> String:
	var entries: Array[String]=[]
	if source.get("director") is Dictionary:
		for panel in source.director.get("panels",[]):
			if panel is Dictionary and panel.get("tool") in DIRECTOR_TOOLS:
				entries.append(str(panel.id)+" ("+str(panel.tool)+"): "+", ".join(operations_for(str(panel.tool),panel.get("options",{}))))
	else:
		for tool in DIRECTOR_TOOLS:
			entries.append(str(tool)+": "+", ".join(TOOL_OPERATIONS[tool]))
	return "All panels support show/hide/highlight/label (existing geometry only), and sweep(quantity,to) for a declared parameter. Physical operations by tool: "+"; ".join(entries)+". Operate without numeric arguments on a circuit/flow panel means demonstrate_flow; on transmission use turns, on piston/cantilever use to. Never invent numerical values. "

static func canonical_target(id: String,panels: Dictionary) -> String:
	var name:=id.get_slice("/",0)
	if not panels.has(name) or not "/" in id:return id
	var role:=id.get_slice("/",1)
	var aliases: Dictionary=ROLE_ALIASES.get(str(panels[name].tool),{})
	return name+"/"+str(aliases.get(role,role))

static func normalize_director_actions(source: Dictionary,changes: Array) -> void:
	if not source.get("director") is Dictionary or not source.director.get("panels") is Array:return
	var panels: Dictionary={}
	for panel in source.director.panels:
		if panel is Dictionary and panel.get("id") is String and panel.get("tool") in DIRECTOR_TOOLS:panels[panel.id]=panel
	for i in source.get("beats",[]).size():
		var beat: Variant=source.beats[i]
		if not beat is Dictionary:continue
		for field in ["focus","show","hide"]:
			if not beat.get(field) is Array:continue
			var prior: Array=beat[field].duplicate()
			var next: Array=[]
			for id in prior:
				var fixed: Variant=canonical_target(id,panels) if id is String else id
				if fixed not in next:next.append(fixed)
			if next!=prior:
				beat[field]=next;_note(changes,"beats[%d].%s"%[i,field],"director_role_alias",prior,next)
		if not beat.get("actions") is Array:continue
		var actions: Array=[]
		for row in beat.actions:
			if not row is Dictionary or not row.get("op") is String:
				actions.append(row);continue
			var before: Dictionary=row.duplicate(true)
			var action: Dictionary=before.duplicate(true)
			var op: String=action.op.strip_edges().to_lower().replace("-","_").replace(" ","_")
			var target: String=canonical_target(str(action.get("target","")),panels)
			var panel: Dictionary=panels.get(target.get_slice("/",0),{})
			var tool: String=str(panel.get("tool",""))
			if action.has("target"):action.target=target
			if tool=="assembly" and op in ["operate","turns"] and "/" in target and action.keys().all(func(key):return key in ["op","target","axis","turns","sustain"]):
				op="spin";action.rate=float(action.get("turns",1.))*90.;action.erase("turns")
			if tool=="assembly" and op=="rotate" and action.has("turns") and not action.has("by"):
				action.by=float(action.turns)*360.;action.erase("turns")
			elif tool=="assembly" and op=="rotate" and action.has("turns") and is_equal_approx(float(action.get("by",0.)),float(action.turns)*360.):action.erase("turns")
			if tool=="assembly" and op=="rotate" and action.get("sustain",false) and action.has("by"):
				op="spin";action.rate=float(action.by)/4.;action.erase("by")
			if op=="operate" and tool in FLOW_TOOLS and action.keys().all(func(key):return key in ["op","target","sustain"]):
				op="connect" if tool in ["series_circuit","ac_circuit"] and RegEx.create_from_string("\\bconnect(?:ing|ed)?\\b").search(str(beat.get("say","")).to_lower())!=null else "demonstrate_flow";action.erase("sustain")
			elif op=="label" and action.keys().all(func(key):return key in ["op","target"]):
				op="highlight"
			elif op in ["start_flow","flow"] and tool in FLOW_TOOLS and action.keys().all(func(key):return key in ["op","target","sustain"]):
				op="demonstrate_flow";action.erase("sustain")
			# A generic label/show cue does not manufacture a new panel.
			# In particular, introductory charge-unit narration belongs to
			# the existing conductor's unit illustration, not an atomic key.
			if tool=="particle_structure" and op in ["highlight","show"] and "coulomb" in str(beat.get("say","")).to_lower():
				for panel_id in panels:
					if panels[panel_id].tool=="material_section":
						action.target=str(panel_id)+"/charge_unit";break
			action.op=op
			if action!=before:_note(changes,"beats[%d].actions"%i,"director_operation_alias",before,action)
			# Idempotent visibility commands must not restart a demonstration.
			if action in actions and op in ["show","hide","highlight","demonstrate_flow","show_waveform","connect"]:
				_note(changes,"beats[%d].actions"%i,"duplicate_visual_command",action,null);continue
			actions.append(action)
		beat.actions=actions

## Coalesce an explicitly joint comparison of two single-quantity plots.
## Never merge separate inspections, different scales, or independent
## visibility. All references to the original plots retain their trace
## identity, and no model value or narrated word changes.
static func normalize_comparable_graphs(source: Dictionary,changes: Array) -> void:
	if source.has("raw_scene") or not source.get("director") is Dictionary or not source.director.get("panels") is Array or not source.get("beats") is Array or not source.get("model") is Dictionary:return
	var model: Dictionary=source.model
	if not model.get("parameters",{}) is Dictionary or not model.get("derived",{}) is Dictionary:return
	var panels: Array=source.director.panels
	var done: Array=[]
	for i in panels.size():
		var first: Variant=panels[i]
		if not _single_graph(first,model) or first.id in done:continue
		for j in range(i+1,panels.size()):
			var second: Variant=panels[j]
			if not _single_graph(second,model) or second.id in done or second.id==first.id:continue
			var a: Dictionary=first.options
			var b: Dictionary=second.options
			if a.quantity==b.quantity or not ["argument","range","x_label","y_label"].all(func(key):return a[key]==b[key]):continue
			var da: Variant=model.get("derived",{}).get(a.quantity,{})
			var db: Variant=model.get("derived",{}).get(b.quantity,{})
			if not da is Dictionary or not db is Dictionary or da.get("unit","")!=db.get("unit",""):continue
			var aliases: Dictionary={first.id:first.id+"/"+a.quantity,second.id:first.id+"/"+b.quantity}
			aliases[first.id+"/"+a.quantity]=aliases[first.id]
			aliases[second.id+"/"+b.quantity]=aliases[second.id]
			if not _joint_graph_use(source.beats,first.id,second.id,aliases):continue
			var label_a: String=str(a.quantity).replace("_"," ").capitalize().left(24)
			var label_b: String=str(b.quantity).replace("_"," ").capitalize().left(24)
			if label_a.is_empty() or label_b.is_empty() or label_a==label_b:continue
			var prior: Array=[first.duplicate(true),second.duplicate(true)]
			first.options.traces=[{"quantity":a.quantity,"label":label_a},{"quantity":b.quantity,"label":label_b}]
			first.options.erase("quantity")
			for beat: Dictionary in source.beats:
				if beat.has("focus"):
					var remapped: Array=[]
					for id in beat.focus:
						var target: Variant=aliases.get(id,id)
						if target not in remapped:remapped.append(target)
					beat.focus=remapped
				for action in beat.get("actions",[]):
					if action is Dictionary and action.get("target") is String and aliases.has(action.target):action.target=aliases[action.target]
			changes.append({"field":"director.panels","kind":"joint_graph_comparison","before":prior,"after":first.duplicate(true),"trace_aliases":aliases})
			done.append(first.id);done.append(second.id)
			break
	if not done.is_empty():
		var retained: Array=[]
		for panel in panels:
			if panel is Dictionary and panel.get("id") in done and panel.get("tool")=="graph" and not panel.get("options",{}).has("traces"):continue
			retained.append(panel)
		source.director.panels=retained

static func _single_graph(panel: Variant,model: Dictionary) -> bool:
	if not panel is Dictionary or not panel.keys().all(func(key):return key in ["id","tool","options"]) or panel.get("tool")!="graph" or not panel.get("id") is String or not panel.get("options") is Dictionary:return false
	var options: Dictionary=panel.options
	if options.size()!=5 or not ["quantity","argument","range","x_label","y_label"].all(func(key):return options.has(key)):return false
	if not options.quantity is String or not options.argument is String or not options.range is Array or not options.x_label is String or not options.y_label is String:return false
	return model.get("parameters",{}).has(options.quantity) or model.get("derived",{}).has(options.quantity)

static func _joint_graph_use(beats: Array,a: String,b: String,aliases: Dictionary) -> bool:
	var joint:=false
	for beat in beats:
		if not beat is Dictionary or not beat.get("focus",[]) is Array or not beat.get("actions",[]) is Array or not beat.get("show",[]) is Array or not beat.get("hide",[]) is Array or not beat.get("annotations",[]) is Array:return false
		var used: Array=[]
		for id in beat.get("focus",[]):
			if not id is String:return false
			if id.get_slice("/",0) in [a,b]:
				if not aliases.has(id):return false
				var panel: String=id.get_slice("/",0)
				if panel not in used:used.append(panel)
		if used.size()==1:return false
		if used.size()==2:joint=true
		for field in ["show","hide"]:
			for id in beat.get(field,[]):
				if id is String and id.get_slice("/",0) in [a,b]:return false
		for annotation in beat.get("annotations",[]):
			if annotation is Dictionary and str(annotation.get("target","")).get_slice("/",0) in [a,b]:return false
		for action in beat.get("actions",[]):
			if not action is Dictionary or not action.get("target") is String:continue
			if action.target.get_slice("/",0) not in [a,b]:continue
			if used.size()!=2 or not aliases.has(action.target) or action.get("op") not in ["draw","highlight","label"]:return false
	return joint

static func director_guidance() -> String:
	return "Reuse engine recipes and their panel IDs across beats, NOT identical artwork. Focus one detailed panel (two assemblies or assembly + graph sharing a model allowed). Keep action targets visible (panel/part or role). Use comparisons, closeups and transformations. Without supplied values use qualitative:true and omit those measurements; never invent volts, amps or ohms. set_mode(target,mode:dc/ac) changes source mode; reverse_probes changes measurement polarity only. Short temporary labels, no disclaimers; qualitative values stay unitless. "+operation_guidance()

static func prompt() -> String:
	return director_guidance()+"Shapes: "+", ".join(SHAPES)+". Materials: "+", ".join(MATERIALS)+". Intents: "+", ".join(INTENTS)+". Component symbols: "+", ".join(SYMBOLS)+". Named paths need 2–64 local points or an explicitly named link. Use human, phone, valve, atom, bench, sign, building, gauge, ring, arch, planet, lit_disc for recognizable forms. A gauge needle is a centered attached line with pivot:left. Use explicit local points for an arch profile. A lit_disc depicts a fixed left-lit sphere. Do not color atomic particles as metal. "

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
			elif name in ["stop sign","bus stop sign"] or label=="bus stop sign":_kind(row,"bus_sign",field,changes)
			elif name in ["safe place","staffed place","building"] or label in ["staffed place","building"]:_kind(row,"building",field,changes)
		if row.shape in ["ellipse","sphere"] and not row.has("bindings") and not row.has("quantity"):
			if name in ["gauge","gauge face","pressure gauge"] or label=="pressure gauge":_kind(row,"gauge",field,changes)
			elif name=="earth" or label=="earth":_kind(row,"planet",field,changes)
			elif (name=="moon" or label=="moon") and objects.any(func(other):return other is Dictionary and _name(other) in ["sunlight","sun"]):_kind(row,"lit_disc",field,changes)
			elif name in ["wheel","rear wheel","tire"] and row.get("material") is String and row.material=="rubber":_kind(row,"ring",field,changes)
		if row.shape=="path" and row.get("material") is String and row.material=="stone" and row.get("points") is Array and (name in ["vault","flying arch","mini arch","buttress"] or label in ["stone vault","flying buttress"]):_kind(row,"arch",field,changes)
		if row.shape=="sign" and (name in ["stop sign","bus stop sign"] or label=="bus stop sign"):_kind(row,"bus_sign",field,changes)
		elif row.shape=="sign":_kind(row,"caption",field,changes)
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
	_route_aliases(source,objects,by_name,changes)
	_redundant_presentation_cycles(objects,changes)
	# An explicitly named ellipse orbit is a geometric curve, not a filled
	# disk. Construct points around its declared center; radius is an
	# illustrative design dimension, not a physical distance.
	var beats: Variant=source.get("beats",[])
	if not beats is Array:return
	_assembly_details(objects,by_name,beats,links if links is Array else [],changes)
	if links is Array:_switch_inlet_flow(objects,by_name,beats,links,changes)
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
			if not path is Dictionary or not path.get("shape") is String or path.shape not in ["ellipse","path"] or not path.get("around") is String:continue
			var orbit_name: String=_name(path)
			if "orbit" not in orbit_name and "orbit" not in _label(path):continue
			if subject is Dictionary and subject.get("shape") in ["lit_disc"] and not action.has("quantity") and source.get("model") is Dictionary and source.model.get("parameters") is Dictionary:
				var params: Dictionary=source.model.parameters
				if params.get("orbit_fraction") is Array and params.orbit_fraction.size()==3 and params.orbit_fraction.all(func(v):return v is float or v is int) and float(params.orbit_fraction[1])==0. and float(params.orbit_fraction[2])==1.:
					action.quantity="orbit_fraction"
					_note(changes,field+".actions","shared_orbit_progress",null,"orbit_fraction")
			if path.shape!="ellipse":continue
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


static func _link_name(link: Dictionary,objects: Dictionary,side: String) -> String:
	var row: Variant=objects.get(link.get(side),{})
	return _name(row) if row is Dictionary else ""

static func _route_aliases(source: Dictionary,objects: Array,by_name: Dictionary,changes: Array) -> void:
	var links: Variant=source.get("links",[])
	var beats: Variant=source.get("beats",[])
	if not links is Array or not beats is Array:return
	# Named endpoint geometry is authoritative. A provider sometimes uses
	# an unnamed existing link plus a separate empty inlet/outlet path.
	for row in objects.duplicate():
		if not row is Dictionary or row.get("shape") not in ["path"] or row.has("points") or not row.get("id") is String:continue
		if not row.keys().all(func(key):return key in ["id","shape","label","material"]):continue
		var tokens:=_name(row).split(" ")
		var role: String="inlet" if "inlet" in tokens else "outlet" if "outlet" in tokens else ""
		if role.is_empty():continue
		var matches: Array=[]
		for link in links:
			if not link is Dictionary or link.has("id") or link.get("route","straight") not in ["straight","horizontal_first","vertical_first"]:continue
			if role=="outlet" and _link_name(link,by_name,"from").begins_with("outlet "):matches.append(link)
			if role=="inlet" and (_link_name(link,by_name,"to").begins_with("inlet ") or _link_name(link,by_name,"from").begins_with("inlet ")):matches.append(link)
		if matches.size()!=1:continue
		var link: Dictionary=matches[0]
		if role=="inlet" and _link_name(link,by_name,"to").begins_with("inlet "):
			# Incoming flow is from the explicitly named inlet to its container.
			var first: Variant=link.from
			link.from=link.to;link.to=first
			var a: Variant=link.get("from_socket");var b: Variant=link.get("to_socket")
			link.erase("from_socket");link.erase("to_socket")
			if a!=null:link.to_socket=a
			if b!=null:link.from_socket=b
		link.id=row.id
		if row.get("label") is String:link.label=row.label
		objects.erase(row)
		_note(changes,"links."+str(row.id),"route_from_unique_declared_endpoints",row.id,link.duplicate(true))
	# A named orbital path on a link from center to satellite is not an
	# orthogonal wire. It is an explicit path association.
	for index in range(links.size()-1,-1,-1):
		var link: Variant=links[index]
		if not link is Dictionary or not link.get("route") is String or not link.get("from") is String or not link.get("to") is String:continue
		var path: Variant=by_name.get(link.route,{})
		var satellite: Variant=by_name.get(link.to,{})
		if not path is Dictionary or not satellite is Dictionary or path.get("shape") not in ["ellipse","path"] or "orbit" not in _name(path) or not by_name.has(link.from):continue
		if RELATIONS.any(func(k):return path.has(k) and (k!="around" or str(path[k])!=str(link.from))):continue
		if RELATIONS.any(func(k):return satellite.has(k) and (k!="around" or str(satellite[k])!=str(link.from))):continue
		if not beats.any(func(beat):return beat is Dictionary and beat.get("actions") is Array and beat.actions.any(func(action):return action is Dictionary and action.get("op") in ["follow"] and str(action.get("target"))==str(link.to) and str(action.get("path"))==str(link.route))):continue
		path.around=link.from;satellite.around=link.from
		links.remove_at(index)
		_note(changes,"links[%d]"%index,"explicit_orbital_path_association",link,path.id)
	# A route supplies the carrier transform. Centered containment must not
	# become a second conflicting motion parent; the declared path is kept.
	for row in objects:
		if not row is Dictionary or row.get("shape") not in ["particles"] or row.get("motion","flow") not in ["flow","oscillate"] or not row.get("route") is String:continue
		if row.has("inside") and links.any(func(link):return link is Dictionary and str(link.get("id",""))==str(row.route) and (str(link.get("to"))==str(row.inside) or str(link.get("from"))==str(row.inside))):
			var old: Variant=row.inside
			row.erase("inside");row.erase("relative_size")
			_note(changes,"objects."+str(row.id)+".inside","route_supplies_position",old,null)

## Separate inlet and outlet carrier fields rather than teleporting particles
## across valves. Only an explicitly named and uniquely connected inlet is
## sufficient to resolve this shorthand. Never invent a missing connection.
static func _switch_inlet_flow(objects: Array,by_name: Dictionary,beats: Array,links: Array,changes: Array) -> void:
	var switched: Dictionary={}
	for beat in beats:
		if not beat is Dictionary or not beat.get("actions") is Array or not beat.get("show",[]) is Array or not beat.get("hide",[]) is Array:continue
		var switched_now: Array=[]
		for action in beat.actions:
			if not action is Dictionary or action.get("op") not in ["move"] or not action.get("target") is String or not action.get("to") is String:continue
			var original: Variant=by_name.get(action.target,{})
			if not original is Dictionary or original.get("shape") not in ["particles"] or original.get("carrier","packet") not in ["particle"] or original.get("motion","flow") not in ["flow"] or not original.get("route") is String or original.has("bindings") or original.has("quantity"):continue
			var destination: String=action.to
			var candidates: Array=[]
			for link in links:
				if not link is Dictionary or link.get("route","straight") not in ["straight","horizontal_first","vertical_first"]:continue
				var other: Variant=link.get("from") if str(link.get("to"))==destination else link.get("to") if str(link.get("from"))==destination else null
				if other is String and by_name.has(other) and by_name[other].get("shape")=="valve" and _name(by_name[other]).begins_with("inlet "):candidates.append(link)
			if candidates.size()!=1:continue
			var link: Dictionary=candidates[0]
			var clone_id: String=str(original.id)+"_inlet"
			if by_name.has(clone_id) or objects.size()>=24:continue
			var route_id: String=str(link.get("id","inlet_"+destination))
			if by_name.has(route_id) or links.any(func(row):return row is Dictionary and row!=link and str(row.get("id",""))==route_id):continue
			if str(link.get("from"))==destination:
				var previous: Variant=link.from
				link.from=link.to;link.to=previous
				var a: Variant=link.get("from_socket");var b: Variant=link.get("to_socket")
				link.erase("from_socket");link.erase("to_socket")
				if a!=null:link.to_socket=a
				if b!=null:link.from_socket=b
			link.id=route_id
			var clone: Dictionary=original.duplicate(true)
			clone.id=clone_id;clone.route=route_id
			for key in RELATIONS+["relative_size","overlap"]:clone.erase(key)
			objects.append(clone);by_name[clone_id]=clone
			switched[original.id]=clone_id;switched_now.append(original.id)
			action.clear();action.merge({"op":"flow","target":clone_id,"path":route_id})
			for key in ["focus","show"]:
				if beat.get(key) is Array:
					var values: Array=beat[key]
					for index in values.size():
						if values[index]==original.id:values[index]=clone_id
			if beat.get("annotations") is Array:
				for annotation in beat.annotations:
					if annotation is Dictionary and str(annotation.get("target",""))==str(original.id):annotation.target=clone_id
			var show: Array=beat.get("show",[]);var hide: Array=beat.get("hide",[])
			if clone_id not in show:show.append(clone_id)
			if original.id not in hide:hide.append(original.id)
			beat.show=show;beat.hide=hide
			_note(changes,"beats.actions","separate_inlet_carriers_on_declared_route",original.id,clone_id)
		for original_id in switched:
			if original_id in switched_now or original_id not in beat.get("focus",[]):continue
			# Subsequent outlet-focused narration restores the outlet field.
			var show: Array=beat.get("show",[]);var hide: Array=beat.get("hide",[])
			if original_id not in show:show.append(original_id)
			if switched[original_id] not in hide:hide.append(switched[original_id])
			beat.show=show;beat.hide=hide

static func _assembly_details(objects: Array,by_name: Dictionary,beats: Array,links: Array,changes: Array) -> void:
	# An observer on a planet is a surface marker, not another celestial body.
	for row in objects:
		if not row is Dictionary or _name(row)!="observer" or row.get("shape") not in ["ellipse","sphere"] or row.has("size") or row.has("relative_size") or not row.get("attach") is String:continue
		var planet: Variant=by_name.get(row.attach,{})
		if planet is Dictionary and planet.get("shape")=="planet":
			row.relative_size=.08
			_note(changes,"objects."+str(row.id)+".relative_size","schematic_observer_surface_marker",null,.08)
	# A dial's named needle turns about its hub, not around a detached line.
	var gauges: Array=objects.filter(func(row):return row is Dictionary and row.get("shape") in ["gauge"])
	for row in objects:
		if not row is Dictionary or row.get("shape") not in ["line"] or row.has("points"):continue
		if _name(row) not in ["gauge needle","needle"] and _label(row)!="gauge needle":continue
		var target: Variant=by_name.get(row.get("attach"),{})
		if target.is_empty() and gauges.size()==1 and not RELATIONS.any(func(k):return row.has(k)):target=gauges[0]
		if not target is Dictionary or target.get("shape") not in ["gauge"] or row.has("size") or row.has("relative_size"):continue
		var size: Variant=target.get("size",[1.375,1.375])
		if not size is Array or size.size()!=2 or not (size[0] is float or size[0] is int) or not (size[1] is float or size[1] is int):continue
		var length: float=clampf(minf(float(size[0]),float(size[1]))*.35,.08,2.)
		row.attach=target.id;row.side="center";row.pivot="center"
		row.points=[[0,0],[-length,0]]
		row.size=[length*2.,.06]
		if not row.has("rotation"):row.rotation=25.
		_note(changes,"objects."+str(row.id),"centered_gauge_needle",null,target.id)
	# An attached crank with an explicitly centered pivot shares the
	# sprocket axle; rotating the crank must turn the sprocket as well.
	for row in objects:
		if not row is Dictionary or _name(row)!="crank" or not row.get("attach") is String or row.get("pivot","center")!="center":continue
		var wheel: Variant=by_name.get(row.attach,{})
		if not wheel is Dictionary or wheel.get("shape") not in ["gear","pulley"] or not links.any(func(link):return link is Dictionary and str(link.get("from"))==str(wheel.id) and link.get("route")=="belt"):continue
		if row.has("side") and row.side!="center":continue
		row.side="center"
		for beat in beats:
			if not beat is Dictionary or not beat.get("actions") is Array:continue
			if beat.actions.any(func(action):return action is Dictionary and action.get("op") in ["rotate","hinge"] and str(action.get("target"))==str(wheel.id)):continue
			for action in beat.actions:
				if action is Dictionary and action.get("op") in ["rotate","hinge"] and str(action.get("target"))==str(row.id):
					action.target=wheel.id
					_note(changes,"beats.actions","rigid_axle_rotation",row.id,wheel.id)
	# Named wheel attached to a sprocket is coaxial when it has no competing
	# displacement. Preserve an explicitly different attachment face.
	for row in objects:
		if not row is Dictionary or row.get("shape") not in ["ring"] or not row.get("attach") is String or row.has("side"):continue
		var gear: Variant=by_name.get(row.attach,{})
		if gear is Dictionary and gear.get("shape") in ["gear","pulley"]:
			row.side="center"
			_note(changes,"objects."+str(row.id)+".side","coaxial_wheel",null,"center")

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
	if source.get("director") is Dictionary and source.director.get("panels") is Array:
		for index in source.director.panels.size():
			var panel: Variant=source.director.panels[index]
			if not panel is Dictionary:continue
			if panel.get("tool") not in DIRECTOR_TOOLS:issues.append({"field":"director.panels[%d].tool"%index,"code":"unknown_director_tool","message":"Choose an exact supported engine tool: "+", ".join(DIRECTOR_TOOLS)+"."})
			if not panel.get("options",{}) is Dictionary:issues.append({"field":"director.panels[%d].options"%index,"code":"invalid_director_options","message":"Tool options must be a dictionary using that tool's declared fields."})
			elif panel.get("tool")=="assembly" and panel.options.get("parts") is Array:
				for part_index in panel.options.parts.size():
					var part: Variant=panel.options.parts[part_index]
					if not part is Dictionary:continue
					var field: String="director.%s.parts[%d]"%[str(panel.get("id","")),part_index]
					if part.get("shape")=="path":issues.append({"field":field+".shape","code":"native_path_shape","message":"Native curves use shape:tube or particles; supply explicit local geometry."})
					if part.get("shape") in ["tube","particles","path"] and not part.has("points") and not part.has("path_spec"):issues.append({"field":field+".path_spec","code":"missing_native_path","message":"Supply a local 3D line, arc, spline or polyline path_spec with concrete geometry."})
					var qualified: String=str(panel.get("id",""))+"/"+str(part.get("id",""))
					if part.get("shape") in ["tube","particles","path"] and not part.has("morph_path") and not part.has("morph_path_spec"):
						var needs_morph:=false
						for beat in source.get("beats",[]):
							if not beat is Dictionary or not beat.get("actions",[]) is Array:continue
							if beat.get("actions",[]).any(func(action):return action is Dictionary and action.get("op")=="deform" and action.get("target")==qualified):needs_morph=true
						if needs_morph:issues.append({"field":field+".morph_path_spec","code":"missing_native_morph","message":"Deformation needs an explicit destination curve with the same sample count as the original."})
					if part.get("shape")=="surface" and not part.has("morph_surface"):
						for beat in source.get("beats",[]):
							if beat is Dictionary and beat.get("actions",[]) is Array and beat.get("actions",[]).any(func(action):return action is Dictionary and action.get("op")=="deform" and action.get("target")==qualified):
								issues.append({"field":field+".morph_surface","code":"missing_surface_morph","message":"Give destination x/y/z expressions on the base surface's existing parameter grid."});break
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
			if not beat is Dictionary or not beat.get("actions",[]) is Array or not source.get("director") is Dictionary:continue
			var panels: Array=source.director.get("panels",[])
			for action in beat.get("actions",[]):
				if not action is Dictionary or not action.get("op") is String:continue
				var op: String=action.op
				var target: String=str(action.get("target","")).get_slice("/",0)
				if op=="sweep":continue
				for panel in panels:
					if not panel is Dictionary or panel.get("id")!=target or panel.get("tool") not in DIRECTOR_TOOLS:continue
					var supported:=operations_for(str(panel.tool),panel.get("options",{}))
					if op not in supported:
						issues.append({"field":"beats[%d].actions"%index,"code":"unsupported_director_operation","message":"Operation "+op+" is not implemented for "+str(panel.tool)+". Supported operations: "+", ".join(supported)+". Keep the physical operation if it has a valid equivalent."})
					elif panel.tool=="assembly" and op in ["oscillate","rotate","hinge"] and not action.has("by"):
						issues.append({"field":"beats[%d].actions"%index,"code":"missing_rotation_amplitude","message":"Rotation and oscillation need a stated illustrative angular excursion (by, degrees). Use spin(axis,rate,sustain) for continued rotation."})
					break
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
	# Even a non-strict provider format should expose the actual tool and
	# operation names. Options remain tool-specific and are checked locally;
	# the model does not have to discover spelling errors through a paid retry.
	var operations: Array=DIRECTOR_ACTIONS.duplicate()
	for op in SEMANTIC_ACTIONS:
		if op not in operations:operations.append(op)
	var action: Dictionary={"type":"object","properties":{"op":_enum(operations),"target":string,"cue":string,"path":string,"from":number,"orient":{"type":"boolean"},"hide_tracers":{"type":"boolean"},"quantity":string,"to":number,"turns":number,"rate":number,"mode":_enum(["dc","ac"]),"axis":_enum(["x","y","z"]),"direction":string,"cycles":{"type":"integer"},"sustain":{"type":"boolean"},"by":number,"distance":number,"factor":number,"carrier":string,"surface":string,"text":string},"required":["op"]}
	var beat:=_object({"say":string,"focus":_array(string),"intent":_enum(INTENTS),"show":_array(string),"hide":_array(string),"actions":_array(action),"annotations":_array(annotation),"view":_enum(["auto","overview","closeup"]),"shot":_enum(["front","side","top","isometric"]),"observation_reason":string},["say","focus","intent"])
	var link:=_object({"id":string,"from":string,"to":string,"from_socket":string,"to_socket":string,"route":_enum(["straight","horizontal_first","vertical_first","belt"]),"label":string},["from","to"])
	var panel:=_object({"id":string,"tool":_enum(DIRECTOR_TOOLS),"options":generic},["id","tool","options"])
	var director:=_object({"panels":{"type":"array","minItems":1,"maxItems":4,"items":panel}},["panels"])
	var root:=_object({"title":string,"visual_story":{"type":"boolean"},"director":director,"objects":_array(_object(props,["id","shape"])),"beats":_array(beat),"links":_array(link),"model":generic,"circuit":{"type":"boolean"},"raw_scene":generic},["title","beats"])
	return {"type":"json_schema","name":"animation_semantic_v2","strict":false,"schema":root}
