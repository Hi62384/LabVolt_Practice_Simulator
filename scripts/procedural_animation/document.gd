extends RefCounted
## Versioned document validator and compiler. Coordinates use logical pixels
## in a shared 960 × 520 canvas. Rejected documents never replace live state.
const Formula=preload("res://scripts/procedural_animation/formula.gd")
const Authoring=preload("res://scripts/procedural_animation/authoring_normalization.gd")
const Construction=preload("res://scripts/procedural_animation/construction.gd")
const Relationships=preload("res://scripts/procedural_animation/model_relationships.gd")
const ModelSampling=preload("res://scripts/procedural_animation/model_sampling.gd")
const Spatial=preload("res://scripts/procedural_animation/spatial_document.gd")
const MotionMath=preload("res://scripts/procedural_animation/motion_math.gd")
const MathParser=preload("res://scripts/mth147/parser.gd")
const SIZE:=Vector2(960.,520.)
const MAX_BYTES:=12000
const OBJECTS:=36
const MAX_BYTES_V2:=32000
const OBJECTS_V2:=96
const NUMERIC_KEYFRAMES_V2:=128
const KINDS:=["rectangle","round_rect","spatial","ellipse","circle","polygon","path","line","arrow","text","equation","graph","particles","group","camera","point","arc","grid","coil","component","value","table"]
const PROPERTIES:={"x":0.,"y":0.,"width":120.,"height":72.,"rotation":0.,"scale":1.,"alpha":1.,"stroke":3.,"progress":1.,"font":30.,"radius":18.,"x_min":-6.28,"x_max":6.28,"y_min":-1.5,"y_max":1.5,"u_min":0.,"u_max":TAU,"rate":.2,"phase":0.,"amplitude":.15,"value":0.,"angle_start":0.,"angle_end":360.,"turns":6.,"secondary_turns":4.,"rows":4.,"columns":8.,"jitter":0.,"closed_state":1.,"cursor":0.,"polarity":0.}
const COLORS:=["071a28","102a39","e2edf4","82c8dc","46dfc1","ffc671","ff8184","b4adff"]
const LAYOUTS:=["right","left","full"]
const ROOT_FIELDS:=["version","title","subtitle","duration","loop","parameters","objects","layout","cues","measurements","relations","derived","simulation","transitions","critical_times","topology"]
const META_FIELDS:=["id","type","parent","text","notation","color","fill","points","function","x_function","x_label","y_label","legend","plot_style","equal_axes","data_series","shade","count","bindings","tracks","dash","easing","layer","start","end","motion","closed","carrier","follow","anchor","symbol","unit","precision","cells","clip","origin","pivot","sockets","curve","spatial","curve_mode","paint","marker","route","outline_color","outline_width","label_background","label_padding","arrowhead","progress_mode","trajectory","track_easing","cursor_mode","model","quantity","connection","connection_chain","label_orientation","presentation_group","zero_tolerance"]
const BASE_NAMES:=["t","u","pi","tau","sim_t"]
const TERMINAL_COMPONENTS:=["resistor","capacitor","inductor","battery","ac_source","switch","diode","led","motor","meter"]
const COMPONENTS:=["resistor","capacitor","inductor","battery","ac_source","switch","diode","led","transistor","transformer","motor","meter","ground","and","or","not","xor","nand","nor"]
const CAPABILITIES:=["labels","geometry","path_motion","hierarchy","relative_layout","keyframes","parameter_animation","graph","parametric_graph","graph_shading","live_data","equation","dynamic_values","measurement","particle_crossings","stopwatch","electrical_symbols","magnetic_windings","digital_symbols","camera","morph","checkpoint","conditional_cues","clipping","tables","centered_pivots","named_attachments","bezier_curves","rounded_rectangles","spatial_3d","hybrid_views","spatial_materials","spatial_cutaways","paint_styles","graph_cursor","linked_particle_routes","mesh_deformation","procedural_spatial_paths","sampled_numeric_relations","graph_legends","shared_graph_models","named_quantity_sweeps","automatic_graph_ranges","quantity_drive","quantity_encodings","graph_cursor_coordinates","connected_paths","circuit_topology","nested_assemblies","per_channel_easing","screen_space_labels"]
static var id_pattern:=RegEx.create_from_string("^[a-z][a-z0-9_]{0,23}$")
static var object_id_pattern:=RegEx.create_from_string("^[A-Za-z][A-Za-z0-9_]{0,23}$")

static func parse(source: String) -> Dictionary:
	if source.to_utf8_buffer().size()>MAX_BYTES_V2:return _fail("Scene is too large.")
	var json:=JSON.new()
	if json.parse(source)!=OK:return _fail("Invalid scene JSON.")
	return compile(json.data)

## Canonical authoring contract, reused by prompts, repairs and the compiler.
static func curve_contract(mode: String) -> String:
	match mode:
		"cubic":return "curve:[start,control1,control2,end,...], 1+3n points, 1..8 segments"
		"quadratic":return "curve:[start,control,end,...], 1+2n points, 1..12 segments"
		"spline":return "curve:[[x,y],...], 2..25 interpolation points"
	return "curve_mode must be cubic, quadratic, or spline; ordinary polylines use points without curve_mode"

static func curve_examples() -> Array:
	return [
		{"id":"polyline","type":"path","points":[[0,0],[40,30],[80,0]]},
		{"id":"quadratic","type":"path","curve_mode":"quadratic","curve":[[0,0],[40,60],[80,0]]},
		{"id":"cubic","type":"path","curve_mode":"cubic","curve":[[0,0],[20,60],[60,60],[80,0]]},
		{"id":"spline","type":"path","curve_mode":"spline","curve":[[0,0],[30,40],[60,-10],[90,0]]}
	]

## SVG-style ink and quoted line thickness are common authoring aliases.
## Keep actual geometry, explicit canonical ink, and animated channels intact.
## Conflicting colors or unknown strings are NOT guessed by the compiler.
static func normalize_stroke(object: Dictionary,version: Variant=2) -> Dictionary:
	var raw: Variant=object.get("stroke")
	if not raw is String or object.get("type","") not in ["path","polygon","line","arrow","rectangle","round_rect","circle","point","ellipse","arc","grid","coil","graph","component","table"]:return {}
	var clean:=str(raw).strip_edges()
	var id:=str(object.get("id","?"))
	if _color(clean):
		# A hex ink value cannot be a numeric width. Do not silently
		# choose between two different explicitly supplied colors.
		if object.has("color") and (not _color(object.color) or Color(object.color)!=Color(clean)):return {}
		object.color=clean
		object.erase("stroke")
		# The existing path shorthand uses width as ink thickness. A line's
		# width is signed displacement, not a stroke thickness.
		if object.get("type") in ["path","polygon"] and _number(object.get("width"),.5,20.):
			object.stroke=object.width
		return {"code":"stroke_ink_alias","object_id":id,"field":"stroke","before":raw,"after":object.get("stroke",PROPERTIES.stroke),"reason":"Moved hex ink to color; kept existing path thickness or renderer default. Numeric stroke bindings/tracks are unchanged."}
	# Accept only an unambiguous numeric literal (or pixel suffix).
	# Never evaluate expressions, parse arbitrary text, or coerce geometry.
	var number:=clean.trim_suffix("px").strip_edges()
	if not number.is_valid_float():return {}
	var thickness:=float(number)
	if not _number(thickness,.5,80. if _number(version,2.,2.) else 20.):return {}
	object.stroke=thickness
	return {"code":"stroke_width_literal","object_id":id,"field":"stroke","before":raw,"after":thickness,"reason":"Converted quoted numeric line thickness to a JSON number."}

## Unambiguous authored shorthand must preserve motion, not replace it
## with a static value just to satisfy the schema. The regular compiler
## still validates every moved expression, channel and object.
static func normalize_motion_aliases(object: Dictionary,version: Variant=2) -> Array:
	var repairs: Array=[]
	var id:=str(object.get("id","?"))
	var kind:=str(object.get("type",""))
	if kind=="arrow" and object.get("arrowhead") is bool and object.arrowhead:
		object.erase("arrowhead")
		repairs.append({"code":"intrinsic_arrowhead","object_id":id,"field":"arrowhead","operation":"remove_redundant_flag","reason":"A straight arrow already has a head. Preserve signed displacement and all animation channels."})
	if not _number(version,2.,2.) or kind!="graph" or not object.get("function") is String or str(object.get("plot_style","line"))!="line" or object.has("data_series") or object.has("points"):return repairs
	var bindings: Variant=object.get("bindings",{})
	var tracks: Variant=object.get("tracks",{})
	if not bindings is Dictionary or not tracks is Dictionary:return repairs
	# A cursor explicitly requests a visible marker. Use renderer defaults;
	# do not invent a new curve, clock, or cursor value.
	if not object.has("marker") and (object.has("cursor") or bindings.has("cursor") or tracks.has("cursor")):
		object.marker={}
		repairs.append({"code":"implicit_graph_marker","object_id":id,"field":"marker","operation":"add_default","reason":"An explicit cursor requests the default graph marker; all cursor channels remain unchanged."})
	if not object.get("marker") is Dictionary:return repairs
	var raw: Variant=object.get("cursor")
	if not raw is String:return repairs
	var expression:=str(raw).strip_edges()
	if expression.is_empty() or expression.length()>1024:return repairs
	if not bindings is Dictionary or not tracks is Dictionary or tracks.has("cursor"):return repairs
	# Never choose between conflicting motion definitions. Only move the
	# exact supplied expression or remove an identical redundant alias.
	if bindings.has("cursor") and (not bindings.cursor is String or str(bindings.cursor).strip_edges()!=expression):return repairs
	bindings["cursor"]=expression
	object.bindings=bindings
	object.erase("cursor")
	repairs.append({"code":"cursor_formula_alias","object_id":id,"field":"cursor","operation":"move_to_bindings","before":raw,"after_field":"bindings.cursor","reason":"Retained the exact cursor expression; the normal formula compiler validates it."})
	return repairs

## Enumerate shared numeric expressions, not arbitrary strings. Keep
## object IDs, prose, units and the separate surface-formula namespace intact.
static func _formula_slots(owner: Dictionary,fields: Array,path: String,slots: Array) -> void:
	for key in fields:
		if owner.get(key) is String:slots.append({"owner":owner,"key":key,"path":path+str(key),"interpolation":false})

static func _binding_slots(owner: Dictionary,path: String,slots: Array) -> void:
	var bindings: Variant=owner.get("bindings",{})
	if bindings is Dictionary:_formula_slots(bindings,bindings.keys(),path+"bindings.",slots)

static func _model_formula_slots(scene: Dictionary) -> Array:
	var slots: Array=[]
	var derived: Variant=scene.get("derived",{})
	if derived is Dictionary:
		for id in derived:
			if derived[id] is Dictionary:_formula_slots(derived[id],["expression"],"derived."+str(id)+".",slots)
			elif derived[id] is String:_formula_slots(derived,[id],"derived.",slots)
	for entry in [["measurements","expression"],["cues","pause_when"],["relations","expected"]]:
		var rows: Variant=scene.get(entry[0],[])
		if not rows is Array:continue
		for index in rows.size():
			var row: Variant=rows[index]
			if row is Dictionary:_formula_slots(row,[entry[1]],str(entry[0])+"."+str(row.get("id",index))+".",slots)
	if not scene.get("objects") is Array:return slots
	for object in scene.objects:
		if not object is Dictionary:continue
		var path: String="objects."+str(object.get("id","?"))+"."
		_formula_slots(object,["function","x_function","cursor"],path,slots)
		_binding_slots(object,path,slots)
		for entry in [["follow",["progress"]],["shade",["between"]],["trajectory",["x","y"]],["model",["quantity","argument"]],["quantity",["name"]]]:
			if object.get(entry[0]) is Dictionary:_formula_slots(object[entry[0]],entry[1],path+str(entry[0])+".",slots)
		if object.get("type") in ["text","value","equation"] and object.get("text") is String:slots.append({"owner":object,"key":"text","path":path+"text","interpolation":true})
		var spatial: Variant=object.get("spatial")
		if spatial is Dictionary:
			if spatial.get("camera") is Dictionary:_binding_slots(spatial.camera,path+"spatial.camera.",slots)
			if spatial.get("nodes") is Array:
				for node in spatial.nodes:
					if node is Dictionary:_binding_slots(node,path+"spatial.nodes."+str(node.get("id","?"))+".",slots)
	return slots

static func _slot_references(slot: Dictionary,symbol: String) -> bool:
	var value: String=slot.owner[slot.key]
	return ("{"+symbol+"}") in value if slot.interpolation else symbol in Formula.references(value)

static func model_symbol_references(scene: Dictionary,symbol: String) -> Dictionary:
	var references: Dictionary={}
	for slot in _model_formula_slots(scene):
		if _slot_references(slot,symbol):references[slot.path]=slot.owner[slot.key]
	return references

## A declared seconds-valued time constant is a common collision with the
## built-in tau=2*pi. Rename it and its explicit time-ratio/readout uses
## atomically. Ambiguous angular expressions, competing declarations and
## hybrid namespaces require explicit correction; never guess their physics.
static func normalize_time_constant_alias(scene: Dictionary) -> Dictionary:
	if not _number(scene.get("version"),2.,2.):return {}
	var definitions: Variant=scene.get("derived",{})
	var params: Variant=scene.get("parameters",{})
	var measurements: Variant=scene.get("measurements",[])
	if not definitions is Dictionary or not params is Dictionary or not measurements is Array or params.has("tau") or not scene.get("objects") is Array:return {}
	if not definitions.get("tau") is Dictionary:return {}
	var definition: Dictionary=definitions.tau
	if not definition.get("unit") is String or definition.unit!="s" or not definition.get("meaning") is String or not "time constant" in str(definition.meaning).to_lower() or not definition.get("expression") is String:return {}
	if "tau" in Formula.references(definition.expression):return {}
	if measurements.any(func(row):return not row is Dictionary or str(row.get("id",""))=="tau"):return {}
	if scene.objects.any(func(object):return not object is Dictionary):return {}
	var affected: Array=[]
	var time_ratio:=RegEx.create_from_string("(?<![A-Za-z0-9_])(?:sim_t|t|u)\\s*/\\s*(?:\\(\\s*)?tau(?![A-Za-z0-9_])")
	for slot in _model_formula_slots(scene):
		if not _slot_references(slot,"tau"):continue
		var expression: String=slot.owner[slot.key]
		if not slot.interpolation and expression.strip_edges()!="tau" and "tau" in Formula.references(time_ratio.sub(expression,"1",true)):return {}
		affected.append(slot)
	# Avoid binding even a pre-existing undeclared identifier by accident.
	var encoded:=JSON.stringify(scene)
	var replacement: String=""
	for index in 32:
		var proposed: String="model_tau" if index==0 else "model_tau_"+str(index)
		if RegEx.create_from_string("(?<![A-Za-z0-9_])"+proposed+"(?![A-Za-z0-9_])").search(encoded)==null:
			replacement=proposed
			break
	if replacement.is_empty():return {}
	var pattern:=RegEx.create_from_string("(?<![A-Za-z0-9_])tau(?![A-Za-z0-9_])")
	var changed: Array=[]
	for slot in affected:
		var expression: String=slot.owner[slot.key]
		slot.owner[slot.key]=expression.replace("{tau}","{"+replacement+"}") if slot.interpolation else pattern.sub(expression,replacement,true)
		changed.append(slot.path)
	definitions.erase("tau")
	definitions[replacement]=definition
	return {"code":"reserved_time_constant_alias","object_id":"","field":"derived.tau","operation":"atomic_symbol_rename","before":"tau","after":replacement,"references":changed,"reason":"Renamed the declared time constant and all unambiguous references; built-in tau remains 2*pi."}

static func normalize_authoring_scene(source: Variant) -> Dictionary:
	if not source is Dictionary:return _fail("Scene must be an object.")
	if JSON.stringify(source).to_utf8_buffer().size()>MAX_BYTES_V2:return _fail("Scene is too large before normalization.")
	# Construction is an authoring operation, never a second runtime. Expand
	# novel recipes and actions before the same aliases, model checks, layout
	# and renderer that validate hand-authored scenes. Keep its receipts out
	# of the canonical document so exports/replay need no authoring library.
	var construction:=Construction.expand(source)
	if not construction.ok:return construction
	var aliases:=Authoring.normalize(construction.scene)
	if not aliases.ok:return aliases
	var scene: Dictionary=aliases.scene
	var repairs: Array=construction.get("repairs",[]).duplicate()
	repairs.append_array(aliases.repairs)
	for section in ["parameters","derived"]:
		var declarations: Variant=scene.get(section)
		if not declarations is Dictionary:continue
		var canonical: Dictionary={}
		for key in declarations:
			var name: Variant=str(key) if key is StringName else key
			if canonical.has(name):return _issue_error(scene,section,str(name),"model_name_conflict","unique shared model identifier",name,"Duplicate shared model identifier.")
			canonical[name]=declarations[key]
		scene[section]=canonical
	if scene.get("objects") is Array:
		for object in scene.objects:
			if not object is Dictionary:continue
			var id:=str(object.get("id","?"))
			if not object.get("bindings",{}) is Dictionary or not object.get("tracks",{}) is Dictionary:return _issue_error(scene,id,"bindings/tracks","invalid_animation_channels","objects mapping channels to formulas or keyframes",null,"Animation bindings and tracks must be objects.")
			if object.has("model"):
				var model: Variant=object.model
				if object.get("type")!="graph" or not model is Dictionary or not _known(model,["quantity","argument","auto_y"]) or not _model_id(model.get("quantity")) or not _model_id(model.get("argument","sim_t")) or not model.get("auto_y",false) is bool:return _issue_error(scene,id,"model","invalid_graph_model","{quantity:shared_name,argument:shared_axis_or_time,auto_y?:true}",model,"A graph model references a shared quantity and a declared argument.")
				var argument: String=str(model.get("argument","sim_t"))
				if argument not in ["sim_t","t"] and (argument in BASE_NAMES or not ((scene.get("parameters",{}) is Dictionary and scene.get("parameters",{}).has(argument)) or (scene.get("derived",{}) is Dictionary and scene.get("derived",{}).has(argument)))):return _issue_error(scene,id,"model.argument","unknown_graph_axis","time or declared shared model name",argument,"A graph argument must be a declared parameter or derived quantity, or t/sim_t.")
				if object.has("function") and object.function!=model.quantity or object.has("x_function") or object.has("points") or object.has("data_series"):return _issue_error(scene,id,"model","conflicting_graph_model","one shared graph model",model,"A shared model cannot be combined with a separate graph function or point data.")
				object.function=model.quantity
				if not object.has("marker"):object.marker={}
				if not object.has("cursor") and not object.get("bindings",{}).has("cursor") and not object.get("tracks",{}).has("cursor"):
					var bindings: Dictionary=object.get("bindings",{})
					bindings.cursor=model.get("argument","sim_t")
					if object.get("cursor_mode","domain")=="normalized":
						if object.get("tracks",{}).has("x_min") or object.get("tracks",{}).has("x_max"):return _issue_error(scene,id,"cursor","normalized_cursor_required","explicit normalized cursor when the graph domain is keyframed",null,"A shared graph with a keyframed domain needs an explicit normalized cursor formula or track.")
						var lower:=str(bindings.get("x_min",object.get("x_min",PROPERTIES.x_min)))
						var upper:=str(bindings.get("x_max",object.get("x_max",PROPERTIES.x_max)))
						bindings.cursor="("+str(bindings.cursor)+"-("+lower+"))/(("+upper+")-("+lower+"))"
					object.bindings=bindings
					repairs.append({"code":"shared_graph_cursor","object_id":id,"field":"bindings.cursor","after":bindings.cursor,"reason":"Mapped the declared model time into the selected domain or normalized cursor coordinates."})
			if object.get("quantity") is Dictionary and object.quantity.has("drive"):
				var q: Dictionary=object.quantity
				if not q.drive is bool:return _issue_error(scene,id,"quantity.drive","invalid_quantity_drive","boolean",q.drive,"Quantity drive must be a boolean.")
				if q.drive:
					var channel: String=str(q.get("channel",""))
					var property: String={"vector_x":"width","vector_y":"height","value":"value","polarity":"polarity"}.get(channel,"")
					if property.is_empty() or not _model_id(q.get("name")) or not _number(q.get("scale",1.),-10000.,10000.) or not _number(q.get("offset",0.),-10000.,10000.) or float(q.get("scale",1.))==0.:return _issue_error(scene,id,"quantity.drive","invalid_quantity_drive","direct value, polarity or axis-aligned vector quantity",q,"Choose a direct quantity channel and finite nonzero scale.")
					if object.get("bindings",{}).has(property) or object.get("tracks",{}).has(property):return _issue_error(scene,id,"quantity.drive","conflicting_quantity_drive","omit independent driven binding or track",q,"Quantity drive owns its specified channel; do not also animate it independently.")
					object.get_or_add("bindings",{})[property]="("+str(q.name)+")*("+str(q.get("scale",1.))+")+("+str(q.get("offset",0.))+")"
					if channel=="vector_x" and not object.has("height"):object.height=0.
					if channel=="vector_y" and not object.has("width"):object.width=0.
					repairs.append({"code":"quantity_drive","object_id":id,"field":"bindings."+property,"after":object.bindings[property],"reason":"Generated display channel from its declared shared quantity."})
				q.erase("drive")
			var stroke_repair:=normalize_stroke(object,scene.get("version",1))
			if not stroke_repair.is_empty():repairs.append(stroke_repair)
			repairs.append_array(normalize_motion_aliases(object,scene.get("version",1)))
			var mode:=str(object.get("curve_mode",""))
			if object.has("curve_points"):
				if mode not in ["cubic","quadratic","spline"]:return _issue_error(scene,id,"curve_points","ambiguous_curve","curve with explicit curve_mode",object.curve_points,"curve_points is not canonical; declare curve_mode before converting to curve.")
				if object.has("curve") and object.curve!=object.curve_points:return _issue_error(scene,id,"curve_points","conflicting_geometry","one consistent curve field",object.curve_points,"curve and curve_points contain different geometry.")
				object.curve=object.curve_points
				object.erase("curve_points")
				repairs.append({"code":"curve_alias","object_id":id,"field":"curve","before_field":"curve_points","operation":"rename","reason":"Explicit curve_mode makes this alias unambiguous."})
			if object.has("points") and mode in ["cubic","quadratic","spline"]:
				if object.has("curve") and object.curve!=object.points:return _issue_error(scene,id,"points","conflicting_geometry","curve only",object.points,"points and curve describe conflicting geometry; choose one.")
				object.curve=object.points
				object.erase("points")
				repairs.append({"code":"curve_alias","object_id":id,"field":"curve","before_field":"points","operation":"rename","reason":"Explicit curve_mode selects the interpretation of these coordinates."})
	if scene.get("derived") is Dictionary:
		for id in scene.derived:
			if scene.derived[id] is String:scene.derived[id]={"expression":scene.derived[id]}
	var symbol_repair:=normalize_time_constant_alias(scene)
	if not symbol_repair.is_empty():repairs.append(symbol_repair)
	var graph_ranges:=_auto_graph_ranges(scene)
	if not graph_ranges.ok:return graph_ranges
	repairs.append_array(graph_ranges.repairs)
	if scene.has("composition"):
		var composition: Script=load("res://scripts/procedural_animation/semantic_composition.gd")
		var composed: Dictionary=composition.normalize(scene)
		if not composed.ok:return composed
		scene=composed.scene
		repairs.append_array(composed.get("repairs",[]))
	return {"ok":true,"scene":scene,"repairs":repairs,"issues":[],"errors":[],"construction_metrics":construction.get("metrics",{}),"construction_source_map":construction.get("source_map",{})}

## Compile-time only; no repeated axis estimation during playback or import
## of the canonical scene. Explicit physical limits remain authoritative.
static func _auto_graph_ranges(scene: Dictionary) -> Dictionary:
	var repairs: Array=[]
	if not scene.get("objects") is Array:return {"ok":true,"repairs":repairs}
	var targets: Array=scene.objects.filter(func(object):return object is Dictionary and object.get("model") is Dictionary and object.model.has("auto_y"))
	if targets.is_empty():return {"ok":true,"repairs":repairs}
	for object: Dictionary in targets:
		if not object.model.auto_y:object.model.erase("auto_y")
	targets=targets.filter(func(object):return object.model.get("auto_y",false))
	if targets.is_empty():return {"ok":true,"repairs":repairs}
	if targets.size()>4:return _fail("Use at most four automatic shared-model graph ranges.")
	if not _number(scene.get("duration"),1.,180.):return _fail("Automatic graph bounds need a valid duration.")
	var clock:=_validate_clock(scene)
	if not clock.ok:return clock
	var params: Variant=scene.get("parameters",{})
	if not params is Dictionary or params.size()>12:return _fail("Invalid shared model parameters.")
	var names:=PackedStringArray(BASE_NAMES)
	for name in params:
		var bounds: Variant=params[name]
		if not _model_id(name) or name in names or name in Formula.FUNCTIONS or not bounds is Array or bounds.size()!=3:return _fail("Invalid shared model parameter.")
		if not _number(bounds[1],-10000.,10000.) or not _number(bounds[2],float(bounds[1]),10000.) or not _number(bounds[0],float(bounds[1]),float(bounds[2])):return _fail("Invalid shared model parameter range.")
		names.append(name)
	var derived:=_compile_derived(scene,names)
	if not derived.ok:return derived
	for object: Dictionary in targets:
		var id:=str(object.get("id","graph"))
		if object.has("y_min") or object.has("y_max") or ["x_min","x_max","y_min","y_max"].any(func(field):return object.get("bindings",{}).has(field) or object.get("tracks",{}).has(field)):return _issue_error(scene,id,"model.auto_y","conflicting_graph_range","fixed x-domain and no explicit/animated y bounds",object.model,"Auto y-range cannot be combined with explicit or animated axis bounds.")
		var low: Variant=object.get("x_min")
		var high: Variant=object.get("x_max")
		if not _number(low,-5000.,5000.) or not _number(high,float(low),5000.) or float(low)==float(high):return _issue_error(scene,id,"model.auto_y","invalid_graph_domain","finite increasing x_min/x_max",object.model,"Automatic range needs an explicit finite increasing x-domain.")
		var program:=Formula.compile(object.model.quantity,derived.names)
		if program==null:return _formula_error(scene,id,"model.quantity",object.model.quantity,derived.names)
		var sampled:=ModelSampling.display_range(program,object.model,params,derived,scene,float(low),float(high))
		if not sampled.ok:return _issue_error(scene,id,"model.auto_y","graph_range_failed","finite model samples",object.model,sampled.error)
		object.y_min=sampled.min;object.y_max=sampled.max
		object.model.erase("auto_y")
		repairs.append({"code":"automatic_graph_range","object_id":id,"field":"y_min/y_max","after":[sampled.min,sampled.max],"samples":sampled.samples,"observed":[sampled.observed_min,sampled.observed_max],"reason":"Sampled display bounds only; no physical limits or model formulas changed."})
	return {"ok":true,"repairs":repairs}

static func _validate_clock(scene: Dictionary) -> Dictionary:
	var simulation: Variant=scene.get("simulation",{})
	if not simulation is Dictionary or not _known(simulation,["clock","rate","offset","period","unit","label"]):return _fail("Invalid simulation clock fields.")
	if simulation.get("clock","scene") not in ["scene","presentation"] or not _number(simulation.get("rate",1.),0.,100.) or not _number(simulation.get("offset",0.),-Formula.LIMIT,Formula.LIMIT) or not _number(simulation.get("period",0.),0.,Formula.LIMIT):return _fail("Simulation clock needs clock scene/presentation, rate 0..100, finite offset and nonnegative period.")
	if not _text(simulation.get("unit","s"),16) or not _text(simulation.get("label",""),80):return _fail("Invalid simulation clock unit or explanation.")
	var critical: Variant=scene.get("critical_times",[])
	if not critical is Array or critical.size()>32 or critical.any(func(at):return not _number(at,0.,scene.duration)):return _fail("Use at most 32 critical_times inside the scene duration.")
	var transitions: Variant=scene.get("transitions",[])
	if not transitions is Array or transitions.size()>16:return _fail("Use at most 16 explicit transitions.")
	var previous:=-1.
	for transition in transitions:
		if not transition is Dictionary or not _known(transition,["at","kind","label","duration"]) or transition.get("kind") not in ["reset_replay","freeze_inspect","viewpoint","zoom","compare","crossfade","return"]:return _fail("Invalid transition kind or fields.")
		if not _number(transition.get("at"),0.,scene.duration) or float(transition.at)<=previous or not _number(transition.get("duration",0.),0.,10.) or not _text(transition.get("label",""),80):return _fail("Transitions need increasing scene times, bounded duration and short labels.")
		previous=float(transition.at)
	return {"ok":true}

static func _compile_derived(scene: Dictionary,base_names: PackedStringArray) -> Dictionary:
	var definitions: Variant=scene.get("derived",{})
	if not definitions is Dictionary or definitions.size()>32:return _fail("Use at most 32 shared derived calculations.")
	var names:=base_names.duplicate()
	for id in definitions:
		if not _model_id(id):return _issue_error(scene,"derived",str(id),"invalid_model_identifier","1–64 lowercase ASCII identifier characters beginning with a letter",id,"Invalid derived calculation identifier.")
		var name: String=str(id)
		if name in names or name in Formula.FUNCTIONS:return _issue_error(scene,"derived",name,"model_name_conflict","unique derived identifier",id,"Derived names must be unique and cannot shadow parameters or reserved names.")
		names.append(name)
	var programs: Dictionary={}
	var dependencies: Dictionary={}
	for id in definitions:
		var definition: Variant=definitions[id]
		if not definition is Dictionary or not _known(definition,["expression","unit","meaning","min","max"]):return _issue_error(scene,"derived",str(id),"invalid_dependency","{expression,unit?,meaning?,min?,max?}",definition,"Invalid derived calculation fields.")
		if not _text(definition.get("unit",""),24) or not _text(definition.get("meaning",""),160):return _fail("Derived units or quantity meaning is too long.")
		var low: Variant=definition.get("min",-Formula.LIMIT)
		var high: Variant=definition.get("max",Formula.LIMIT)
		if not _number(low,-Formula.LIMIT,Formula.LIMIT) or not _number(high,float(low),Formula.LIMIT):return _fail("Derived physical limits must be finite and increasing.")
		var diagnostic:=Formula.diagnose(definition.get("expression"),names)
		if not diagnostic.ok:return _formula_error(scene,"derived",str(id),definition.get("expression"),names)
		var refs:=Formula.references(definition.expression)
		if "u" in refs:return _issue_error(scene,"derived",str(id),"invalid_dependency","scene parameters, time or other derived names",definition.expression,"Shared scene calculations cannot depend on graph coordinate u; use u inside the graph or trajectory function.")
		programs[id]=diagnostic.program
		dependencies[id]=[]
		for ref in refs:
			if definitions.has(ref):dependencies[id].append(ref)
	var order: Array=[]
	var remaining: Array=definitions.keys()
	while not remaining.is_empty():
		var ready: Array=remaining.filter(func(id):return dependencies[id].all(func(dependency):return dependency in order))
		if ready.is_empty():return _issue_error(scene,"derived",str(remaining[0]),"circular_reference","acyclic derived dependencies",remaining,"Circular derived references: "+", ".join(remaining))
		for id in ready:
			order.append(id)
			remaining.erase(id)
	var animated: Array=[]
	for id in order:
		if _uses_time(definitions[id].expression) or _uses_derived(definitions[id].expression,animated):animated.append(id)
	return {"ok":true,"names":names,"programs":programs,"order":order,"animated":animated}

static func _uses_derived(source: String,animated: Array) -> bool:
	return Array(Formula.references(source)).any(func(id):return id in animated)

static func _formula_error(scene: Dictionary,id: String,field: String,source: Variant,names: PackedStringArray) -> Dictionary:
	var diagnosis:=Formula.diagnose(source,names)
	return _issue_error(scene,id,field,str(diagnosis.get("code","invalid_syntax")),"safe numeric expression with declared variables",source,str(diagnosis.get("message","Invalid formula.")))

static func _issue_error(scene: Dictionary,id: String,field: String,code: String,expected: Variant,actual: Variant,message: String) -> Dictionary:
	var location: String=str(scene.get("title","untitled"))+" / "+(id+"." if not id.is_empty() else "")+field
	var issue: Dictionary={"category":"structural","code":code,"severity":"error","scene_id":str(scene.get("title","untitled")),"object_id":id,"property":field,"field":id+"."+field if not id.is_empty() else field,"expected":expected,"actual":actual,"message":message,"permitted_operations":["set","remove"],"repair_scope":[field]}
	return {"ok":false,"error":location+": "+message,"issues":[issue],"errors":[location+": "+message]}

static func compile(raw: Variant) -> Dictionary:
	var normalized:=normalize_authoring_scene(raw)
	if not normalized.ok:return normalized
	raw=normalized.scene
	if not raw is Dictionary or not _known(raw,ROOT_FIELDS):return _fail("Unknown scene fields.")
	var version: Variant=raw.get("version")
	# Godot JSON numbers are floats, unlike direct GDScript integer literals.
	# Array.has/in compares Variant types; use explicit numeric validation.
	if not _number(version,1.,2.) or (float(version)!=1. and float(version)!=2.):return _fail("Unsupported scene version.")
	var modern: bool=float(version)==2.
	if not modern and ["derived","simulation","transitions","critical_times","topology"].any(func(field):return raw.has(field)):return _fail("Shared models and explicit clocks require scene version 2.")
	if raw.get("layout","right") not in LAYOUTS:return _fail("Unknown presentation layout.")
	if not _text(raw.get("title"),80) or str(raw.title).is_empty() or not _text(raw.get("subtitle",""),120):return _fail("Invalid scene title.")
	if not _number(raw.get("duration"),1.,180.) or not raw.get("loop",false) is bool:return _fail("Invalid playback settings.")
	var clock_check:=_validate_clock(raw)
	if not clock_check.ok:return clock_check
	var cues: Variant=raw.get("cues",[])
	if not cues is Array or cues.size()>12:return _fail("Too many or invalid timeline cues.")
	var cue_ids: Dictionary={}
	var previous_cue:=0.
	for cue in cues:
		if not cue is Dictionary or not _known(cue,["id","at","label","pause","pause_when"]):return _fail("Invalid timeline cue.")
		if not _id(cue.get("id")) or cue_ids.has(cue.id) or not _text(cue.get("label"),54):return _fail("Invalid cue name or label.")
		if not _number(cue.get("at"),.001,raw.duration) or float(cue.at)<=previous_cue or not cue.get("pause",false) is bool:
			return _fail("Timeline cues must be sorted by time.")
		cue_ids[cue.id]=true
		previous_cue=float(cue.at)
	var params: Variant=raw.get("parameters",{})
	if not params is Dictionary or params.size()>12:return _fail("Too many or invalid parameters.")
	var names:=PackedStringArray(BASE_NAMES)
	for id in params:
		var p: Variant=params[id]
		if not _model_id(id) or id in names or id in Formula.FUNCTIONS or not p is Array or p.size()!=3:return _fail("Invalid parameter.")
		if not _number(p[1],-10000.,10000.) or not _number(p[2],float(p[1]),10000.) or not _number(p[0],float(p[1]),float(p[2])):return _fail("Invalid parameter range.")
		names.append(id)
	var parameter_names:=names.duplicate()
	var derived_check:=_compile_derived(raw,names)
	if not derived_check.ok:return derived_check
	var derived_programs: Dictionary=derived_check.programs
	var derived_order: Array=derived_check.order
	names=derived_check.names
	var measurements: Variant=raw.get("measurements",[])
	if not measurements is Array or measurements.size()>12:return _fail("Invalid measurement count.")
	var measure_programs: Dictionary={}
	for measure in measurements:
		if not measure is Dictionary or not _known(measure,["id","type","source","at","start","end","direction","weight","unit","expression","target","windows"]):return _fail("Unknown measurement fields.")
		if not _id(measure.get("id")) or measure.id in names or measure.id in Formula.FUNCTIONS:return _fail("Invalid measurement identity.")
		if measure.get("type") not in ["elapsed","crossings","derived","distance","angle"]:return _fail("Unknown measurement type.")
		if not _text(measure.get("unit",""),16):return _fail("Invalid measurement unit.")
		if not _number(measure.get("start",0.),0.,raw.duration) or not _number(measure.get("end",raw.duration),float(measure.get("start",0.)),raw.duration):return _fail("Invalid measurement interval.")
		if measure.has("windows"):
			if measure.type not in ["elapsed","crossings"] or not measure.windows is Array or measure.windows.is_empty() or measure.windows.size()>40:return _fail("Measurement windows require elapsed or crossing measurements and at most 40 intervals.")
			var last: float=float(measure.get("start",0.))
			for window in measure.windows:
				if not window is Array or window.size()!=2 or not _number(window[0],last,float(measure.get("end",raw.duration))) or not _number(window[1],float(window[0]),float(measure.get("end",raw.duration))) or float(window[1])<=float(window[0]):return _fail("Measurement windows must be ordered, disjoint, nonempty intervals inside the measurement.")
				last=float(window[1])
		if measure.type=="derived":
			var program:=Formula.compile(measure.get("expression"),names)
			if program==null:return _formula_error(raw,str(measure.id),"expression",measure.get("expression"),names)
			measure_programs[measure.id]=program
		elif measure.type=="crossings":
			if not _object_id(measure.get("source")) or not _number(measure.get("at"),0.,1.) or measure.get("direction","net") not in ["net","forward","backward","total"]:return _fail("Invalid crossing detector.")
			if not _number(measure.get("weight",1.),-1000000.,1000000.):return _fail("Invalid crossing weight.")
		elif measure.type in ["distance","angle"]:
			if not _object_id(measure.get("source")) or not _object_id(measure.get("target")):return _fail("A geometric measurement needs two objects.")
		names.append(measure.id)
	var cue_conditions: Dictionary={}
	for cue in cues:
		if not cue.has("pause_when"):continue
		var condition:=Formula.compile(cue.pause_when,names)
		if condition==null or not cue.get("pause",false):return _fail("Invalid cue pause condition.")
		cue_conditions[cue.id]=condition
	var value: Variant=raw.get("objects")
	if not value is Array or value.is_empty() or value.size()>(OBJECTS_V2 if modern else OBJECTS):return _fail("Invalid object count.")
	var objects: Dictionary={}
	var programs: Dictionary={}
	var animated_plots: Dictionary={}
	var animated_shades: Dictionary={}
	var series: Dictionary={}
	var notation: Dictionary={}
	var morph_tracks: Dictionary={}
	var camera_id:=""
	var paths: Dictionary={}
	var followers: Dictionary={}
	var anchors: Dictionary={}
	var spatial_scenes: Dictionary={}
	var trajectory_programs: Dictionary={}
	var complexity:=0
	for object in value:
		if not object is Dictionary:return _fail("Scene object must be a dictionary.")
		var id: Variant=object.get("id")
		var kind: Variant=object.get("type")
		var unknown: Array=object.keys().filter(func(field):return field not in META_FIELDS and not PROPERTIES.has(field))
		if not unknown.is_empty():return _issue_error(raw,str(id),str(unknown[0]),"unknown_field","documented object fields",object.get(unknown[0]),"Unknown fields: "+", ".join(unknown)+(". For type component use symbol, not component." if kind=="component" and "component" in unknown else ""))
		if not _object_id(id):return _fail("Invalid object ID "+str(id)+": use 1-24 letters/digits/underscores starting with a letter.")
		if objects.has(id):return _fail("Duplicate object ID: "+str(id))
		if not kind in KINDS:return _fail("Unsupported object type "+str(kind)+" on "+str(id))
		if not modern and (kind in ["round_rect","spatial"] or ["origin","pivot","sockets","curve","spatial","curve_mode","paint","marker","cursor","route"].any(func(field):return object.has(field))):return _fail("Extended geometry requires scene version 2.")
		if kind=="spatial":
			if spatial_scenes.size()>=3:return _fail("At most three spatial regions per scene.")
			if not _number(object.get("width",120.),96.,960.) or not _number(object.get("height",72.),96.,427.):return _fail("Invalid spatial region dimensions.")
			var spatial:=Spatial.compile(object.get("spatial"),names,float(raw.duration))
			if not spatial.ok:return _fail("Spatial region "+str(id)+": "+str(spatial.error))
			spatial_scenes[id]=spatial
			object.spatial=spatial.spec
			complexity+=spatial.order.size()+ceili(float(spatial.triangles)/256.)
		elif object.has("spatial"):return _fail("Spatial data requires a spatial region.")
		if object.has("presentation_group"):
			if not modern or kind!="group" or not object.presentation_group is bool:return _fail("presentation_group is a version 2 group setting.")
			if object.presentation_group and (float(object.get("rotation",0.))!=0. or object.get("bindings",{}).has("rotation") or object.get("tracks",{}).has("rotation")):return _fail("Presentation groups may translate and uniformly scale, but physical rotations belong inside the assembly.")
		if object.has("label_orientation") and (not modern or kind not in ["text","equation","value"] or object.label_orientation not in ["inherited","screen"]):return _fail("Screen orientation is a version 2 label setting.")
		if object.has("origin") and (object.origin not in ["legacy","center"] or object.has("pivot")):return _fail("Choose one origin convention.")
		if object.has("pivot") and not _coordinate(object.pivot):return _fail("Invalid local pivot.")
		if object.has("sockets"):
			if not object.sockets is Dictionary or object.sockets.size()>12:return _fail("Invalid named attachment points.")
			for socket in object.sockets:
				if not _id(socket) or not _coordinate(object.sockets[socket]):return _fail("Invalid named attachment point.")
				if kind=="component" and object.get("symbol") in TERMINAL_COMPONENTS and socket in ["terminal_a","terminal_b"]:
					if not _number(object.get("width",PROPERTIES.width),-1920.,1920.) or not _number(object.get("height",PROPERTIES.height),-1920.,1920.):return _fail("Component terminal geometry needs finite numeric dimensions.")
					var expected:=Vector2(0. if socket=="terminal_a" else float(object.get("width",PROPERTIES.width)),float(object.get("height",PROPERTIES.height))*.5)
					if Vector2(float(object.sockets[socket][0]),float(object.sockets[socket][1])).distance_to(expected)>.000001:return _fail("Built-in component terminal sockets cannot be moved away from the rendered electrical leads.")
			complexity+=object.sockets.size()
		if kind=="camera":
			if not camera_id.is_empty() or not _known(object,["id","type","x","y","scale","easing","tracks","bindings","track_easing","follow","anchor"]):
				return _fail("Only one independent camera is supported.")
			camera_id=id
		if not _text(object.get("text",""),160) or not _text(object.get("parent",""),24):return _fail("Invalid object text or parent.")
		if object.has("notation"):
			if kind!="equation":return _fail("Mathematical notation requires an equation object.")
			var parsed:=_notation(object.notation)
			if parsed.is_empty():return _fail("Invalid mathematical notation.")
			notation[id]=parsed
			complexity+=4
		if object.has("unit") and (kind not in ["value","component"] or not _text(object.unit,16)):return _fail("Invalid display unit.")
		if not _number(object.get("precision",2),0.,6.) or int(object.get("precision",2))!=float(object.get("precision",2)):return _fail("Invalid numerical precision.")
		if object.has("zero_tolerance") and (kind!="value" or not _number(object.zero_tolerance,0.,1.)):return _fail("Display zero tolerance belongs to numeric readouts and must be in 0..1.")
		if object.has("motion") and (kind!="particles" or object.motion not in Authoring.PARTICLE_MOTIONS):return _issue_error(raw,str(id),"motion","invalid_particle_motion",Authoring.PARTICLE_MOTIONS,object.motion,"Motion belongs to particles and must be flow, oscillate, or thermal.")
		if object.has("carrier") and (kind!="particles" or object.carrier not in Authoring.PARTICLE_CARRIERS):return _issue_error(raw,str(id),"carrier","invalid_charge_carrier",Authoring.PARTICLE_CARRIERS,object.carrier,"Invalid charge carrier. Use electron, packet, or particle on a particle field.")
		if not object.get("closed",false) is bool:return _fail("Invalid closed-path flag.")
		if object.has("symbol") and (kind!="component" or object.symbol not in COMPONENTS):return _fail("Unknown component symbol.")
		if object.has("polarity") or object.get("bindings",{}).has("polarity") or object.get("tracks",{}).has("polarity"):
			if not modern or kind!="component" or object.get("symbol","") not in ["ac_source","battery"]:return _fail("Polarity is a version 2 AC source or battery channel.")
			if object.has("polarity") and not _number(object.polarity,-1.,1.):return _fail("Polarity must be -1..1; zero displays a neutral terminal.")
		if kind=="component" and not object.has("symbol"):return _fail("Component needs a symbol.")
		if object.has("clip"):
			var region: Variant=object.clip
			if kind!="group" or not region is Array or region.size()!=4 or region.any(func(v):return not _number(v,-1920.,1920.)) or float(region[2])<=0. or float(region[3])<=0.:return _fail("Invalid group clipping region.")
		if object.has("cells"):
			var cells: Variant=object.cells
			if kind!="table" or not cells is Array or cells.is_empty() or cells.size()>6:return _fail("Invalid table rows.")
			for row in cells:
				if not row is Array or row.is_empty() or row.size()>5 or row.any(func(cell):return not _text(cell,48)):return _fail("Invalid table cells.")
		if object.has("follow"):
			var follow: Variant=object.follow
			if not follow is Dictionary or not _known(follow,["path","progress","rotate","mode"]) or not _object_id(follow.get("path")) or not follow.get("rotate",false) is bool or follow.get("mode","distance") not in ["distance","parameter"]:return _fail("Invalid path follower; mode is distance or parameter.")
			var route:=Formula.compile(follow.get("progress"),names)
			if route==null:return _formula_error(raw,str(id),"follow.progress",follow.get("progress"),names)
			followers[id]=route
		if object.has("anchor"):
			var anchor: Variant=object.anchor
			if not anchor is Dictionary or not _known(anchor,["to","side","offset","socket","rotate"] if modern else ["to","side","offset"]) or not _object_id(anchor.get("to")) or anchor.get("side","center") not in ["center","top","bottom","left","right"]:return _fail("Invalid relative anchor.")
			if anchor.has("socket") and (anchor.has("side") or not _id(anchor.socket)):return _fail("Choose a named socket or bounds side.")
			if not anchor.get("rotate",false) is bool:return _fail("Invalid anchor rotation flag.")
			var offset: Variant=anchor.get("offset",[0.,0.])
			if not offset is Array or offset.size()!=2 or offset.any(func(v):return not _number(v,-1920.,1920.)):return _fail("Invalid anchor offset.")
			anchors[id]=anchor
		if object.has("anchor") and object.has("follow"):return _fail("Choose one relative positioning rule.")
		if not _number(object.get("start",0.),0.,raw.duration) or not _number(object.get("end",raw.duration),float(object.get("start",0.)),raw.duration):
			return _fail("Invalid object visibility interval.")
		for field in ["x_label","y_label"]:
			if object.has(field) and (kind!="graph" or not _text(object[field],36)):return _fail("Invalid graph axis label.")
		if object.has("legend") and (not modern or kind!="graph" or not _text(object.legend,28) or str(object.legend).strip_edges().is_empty()):return _fail("Graph legend needs a short nonempty name in version 2.")
		if object.has("cursor_mode") and (not modern or kind!="graph" or object.cursor_mode not in ["domain","normalized"]):return _fail("Graph cursor_mode is domain or normalized; legacy cursors retain domain coordinates.")
		if object.has("model") and not (params.has(object.model.quantity) or raw.get("derived",{}).has(object.model.quantity)):return _fail("Graph model quantity is not declared in the shared model.")
		if object.has("model") and str(object.model.quantity) in BASE_NAMES:return _fail("Graph model quantity must be a declared parameter or derived quantity.")
		if object.has("plot_style") and (kind!="graph" or object.plot_style not in ["line","scatter"]):return _fail("Invalid plot style.")
		if object.has("equal_axes") and (kind!="graph" or not object.equal_axes is bool):return _fail("Invalid graph scale.")
		if object.has("x_function") and (kind!="graph" or not object.has("function")):return _fail("A parametric graph needs both coordinate functions.")
		for field in ["color","fill","outline_color","label_background"]:
			if object.has(field) and not _color(object[field]):return _fail("Object "+str(id)+"."+field+" needs RGB/RGBA hex; use 00000000 for transparent fill.")
		if object.has("outline_width") and (not modern or not _number(object.outline_width,0.,20.)):return _fail("Outline width must be 0..20 logical pixels in version 2.")
		if object.has("label_padding") and (not modern or not _number(object.label_padding,0.,32.)):return _fail("Label padding must be 0..32 logical pixels in version 2.")
		if (object.has("label_background") or object.has("label_padding")) and kind not in ["text","equation","value"]:return _fail("Label backgrounds and padding require text, equation, or value.")
		if object.has("arrowhead") and (not modern or kind not in ["path","arc"] or not object.arrowhead is bool):return _fail("Object "+str(id)+".arrowhead: a directional arrowhead flag requires a version 2 path or arc; straight arrows already have heads.")
		if object.has("progress_mode") and (not modern or kind not in ["path","polygon"] or object.progress_mode not in ["distance","parameter"]):return _fail("Path progress_mode must be distance or parameter in version 2.")
		if not _number(object.get("layer",0.),-32.,32.) or not object.get("dash",false) is bool or object.get("easing","smooth") not in ["linear","smooth"]:return _fail("Invalid object styles.")
		if object.has("paint"):
			var paint: Variant=object.paint
			if kind not in ["rectangle","round_rect","ellipse","circle","polygon"] or not object.has("fill") or not paint is Dictionary or not _known(paint,["kind","color","angle","spacing"]):return _fail("Paint needs a filled shape and a supported paint object.")
			if paint.get("kind") not in ["linear","stripes","dots","weave"] or not _color(paint.get("color")) or not _number(paint.get("angle",0.),-360.,360.) or not _number(paint.get("spacing",16.),4.,128.):return _fail("Invalid bounded paint.")
		if object.has("marker"):
			var marker: Variant=object.marker
			if kind!="graph" or not object.has("function") or object.get("plot_style","line")!="line" or not marker is Dictionary or not _known(marker,["color","radius","guide"]):return _issue_error(raw,str(id),"marker","graph_cursor_marker","V2 line formula graph with marker:{} and a valid cursor channel",marker,"Graph marker requires a function trace.")
			if not _color(marker.get("color","ffc671")) or not _number(marker.get("radius",5.),2.,16.) or not marker.get("guide",true) is bool:return _fail("Invalid graph marker.")
		if object.has("curve_mode") and not object.has("curve"):return _issue_error(raw,str(id),"curve_mode","missing_curve","curve:[[x,y],...]",object.curve_mode,"curve_mode requires the curve field containing its control/interpolation points.")
		var points: Variant=object.get("points",[])
		if object.has("connection"):
			var connection: Variant=object.connection
			if not modern or kind!="path" or not connection is Dictionary or not _known(connection,["from","to","route"]):return _fail("A connected path needs version 2 connection from/to socket references.")
			if ["points","curve","trajectory","origin","pivot","follow","anchor"].any(func(field):return object.has(field)) or object.get("tracks",{}).has("points"):return _fail("A connected path derives its geometry from endpoints; separate geometry or pivots conflict.")
			if connection.get("route","straight") not in ["straight","horizontal_first","vertical_first","offset"]:return _fail("Connection route is straight, horizontal_first, vertical_first or offset (animated local height).")
			for endpoint in [connection.get("from"),connection.get("to")]:
				if not endpoint is Dictionary or not _known(endpoint,["object","socket"]) or not _object_id(endpoint.get("object")) or not _id(endpoint.get("socket")):return _fail("Connection endpoints need object and socket names.")
			points=[[0.,0.],[1.,0.]] # Bounded placeholder; playback resolves the actual transformed sockets.
			complexity+=4
		if object.has("connection_chain"):
			var chain: Variant=object.connection_chain
			if not modern or kind!="path" or not chain is Array or chain.size()<2 or chain.size()>8 or not object.get("closed",false) or ["points","connection","curve","trajectory","follow","anchor","pivot"].any(func(field):return object.has(field)) or object.get("tracks",{}).has("points"):return _fail("A closed connection chain needs 2–8 oriented connected paths without independent geometry.")
			for entry in chain:
				if not entry is Dictionary or not _known(entry,["id","reverse"]) or not _object_id(entry.get("id")) or not entry.get("reverse",false) is bool:return _fail("Connection chain entries require id and optional reverse.")
			points=[[0.,0.],[1.,0.],[1.,1.]]
			complexity+=chain.size()*2
		if not _valid_points(points):return _fail("Invalid points.")
		if object.has("curve"):
			if kind not in ["path","polygon"] or object.has("points"):return _issue_error(raw,str(id),"curve","conflicting_geometry","one curve representation on a path or polygon",object.curve,"Choose curve or ordinary polyline points; do not supply both.")
			points=_curve_points(object.curve,str(object.get("curve_mode","cubic")))
			if points.size()<2:return _issue_error(raw,str(id),"curve","invalid_curve",curve_contract(str(object.get("curve_mode","cubic"))),object.curve,"Curve points do not match the selected curve_mode.")
		if object.has("trajectory"):
			if not modern or kind!="path" or object.has("points") or object.has("curve"):return _issue_error(raw,str(id),"trajectory","conflicting_geometry","one version 2 path trajectory",object.trajectory,"A trajectory replaces points/curve and requires a version 2 path.")
			var spec: Variant=object.trajectory
			if not spec is Dictionary or not _known(spec,["x","y","from","to","samples"]) or not _number(spec.get("from",0.),-5000.,5000.) or not _number(spec.get("to",1.),float(spec.get("from",0.)),5000.) or float(spec.get("from",0.))==float(spec.get("to",1.)):return _fail("Trajectory needs x/y formulas and an increasing from/to parameter domain.")
			if not _number(spec.get("samples",64),8.,128.) or float(spec.get("samples",64))!=float(int(spec.get("samples",64))):return _fail("Trajectory samples must be an integer 8..128.")
			var axes: Dictionary={}
			for axis in ["x","y"]:
				var program:=Formula.compile(spec.get(axis),names)
				if program==null:return _formula_error(raw,str(id),"trajectory."+axis,spec.get(axis),names)
				if _uses_time(spec[axis]) or _uses_derived(spec[axis],derived_check.animated) or _uses_measurements(spec[axis],measurements):return _fail("Trajectory geometry uses u, fixed parameters and fixed derived quantities; animate the follower/trace progress instead of changing the route with time.")
				axes[axis]=program
			trajectory_programs[id]=axes
			var initial: Array=[0.,0.,PI,TAU,0.]
			for name in names.slice(BASE_NAMES.size()):initial.append(float(params.get(name,[0.])[0]))
			for name in derived_order:initial[names.find(name)]=Formula.value(derived_programs[name],initial,NAN)
			var generated:=sample_trajectory(spec,axes,initial)
			if not generated.ok:return _issue_error(raw,str(id),"trajectory",generated.code,"finite coordinates within ±1920 pixels",spec,generated.message)
			points=generated.points
		if modern:complexity+=ceili(float(points.size())/8.)
		if object.has("route"):
			if kind!="particles" or not _object_id(object.route) or object.get("motion","") not in ["flow","oscillate"] or not points.is_empty():return _fail("Linked particles need a path ID and no separate points.")
			if ["x","y","rotation","scale","origin","pivot","parent","anchor","follow","closed"].any(func(field):return object.has(field)):return _fail("Linked particles inherit the route's complete transform and closure.")
		if kind=="particles":
			if not _number(object.get("count",12),1.,48.) or int(object.get("count",12))!=float(object.get("count",12)):return _issue_error(raw,str(id),"count","invalid_particle_count","integer 1..48",object.get("count",12),"Invalid particle count.")
			if object.get("motion","")=="thermal" and not points.is_empty():return _fail("Thermal motion uses the enclosing region, not a path.")
			if object.get("motion","") in ["flow","oscillate"] and points.size()<2 and not object.has("route"):return _fail("Directed particle motion needs a conducting path.")
		if kind in ["particles","path","polygon"] and points.size()>=2:
			paths[id]=MotionMath.compile_path(points,bool(object.get("closed",kind=="polygon")))
			if object.has("curve"):paths[id].parameters=_curve_parameters(object.curve,str(object.get("curve_mode","cubic")))
			if float(paths[id].length)<.001:return _fail("A motion path must have nonzero length.")
		if kind in ["polygon","path"] and points.size()<(3 if kind=="polygon" else 2):return _fail("Too few path points.")
		if object.has("data_series"):
			if kind!="graph" or object.has("function") or not points.is_empty() or not _id(object.data_series):return _fail("Invalid graph data source.")
			series[object.data_series]=true
			if series.size()>4:return _fail("Too many graph data sources.")
			complexity+=4
		elif kind=="graph":
			if points.is_empty():
				var plot:=Formula.compile(object.get("function"),names)
				if plot==null:return _formula_error(raw,str(id),"function",object.get("function"),names)
				programs[id+":plot"]=plot
				var expressions: String=object.function
				if object.has("x_function"):
					var x_plot:=Formula.compile(object.x_function,names)
					if x_plot==null:return _formula_error(raw,str(id),"x_function",object.x_function,names)
					programs[id+":plot_x"]=x_plot
					expressions+=" "+object.x_function
					complexity+=3
				animated_plots[id]=_uses_time(expressions) or _uses_measurements(expressions,measurements) or _uses_derived(expressions,derived_check.animated)
				if object.has("model"):animated_plots[id]=_model_other_time(raw,str(object.model.quantity),str(object.model.get("argument","sim_t")),[])
			elif object.has("function"):return _fail("A graph must choose points or formulas.")
			complexity+=4
		if object.has("shade"):
			var shade: Variant=object.shade
			if kind!="graph" or not object.has("function") or object.has("x_function") or object.get("plot_style","line")!="line":
				return _fail("Shading requires a Cartesian function graph.")
			if not shade is Dictionary or not _known(shade,["between","from","to","color"]):return _fail("Invalid shaded region.")
			if not _number(shade.get("from",-5000.),-5000.,5000.) or not _number(shade.get("to",5000.),float(shade.get("from",-5000.)),5000.):
				return _fail("Invalid shaded interval.")
			if shade.has("color") and not _color(shade.color):return _fail("Invalid shading color.")
			var baseline: Variant=shade.get("between","0")
			var boundary:=Formula.compile(baseline,names)
			if boundary==null:return _fail("Invalid second curve.")
			programs[id+":shade"]=boundary
			animated_shades[id]=animated_plots[id] or _uses_time(baseline) or _uses_measurements(baseline,measurements) or _uses_derived(baseline,derived_check.animated)
			complexity+=7
		var bindings: Variant=object.get("bindings",{})
		var tracks: Variant=object.get("tracks",{})
		if not bindings is Dictionary or not tracks is Dictionary or bindings.size()+tracks.size()>12:return _fail("Invalid animation channels.")
		var easing: Variant=object.get("track_easing",{})
		if not easing is Dictionary or easing.keys().any(func(field):return not tracks.has(field) or easing[field] not in ["linear","smooth"]):return _fail("Per-channel easing must name an existing track and linear or smooth interpolation.")
		if object.has("route") and ["x","y","rotation","scale"].any(func(field):return bindings.has(field) or tracks.has(field)):return _fail("Linked particles cannot override route transforms.")
		if (object.has("cursor") or bindings.has("cursor") or tracks.has("cursor")) and (not modern or not object.has("marker")):return _issue_error(raw,str(id),"marker","graph_cursor_marker","V2 line formula graph with marker:{} and a valid cursor channel",object.get("marker"),"Cursor requires a version 2 formula graph marker.")
		if kind=="spatial" and ["width","height"].any(func(field):return bindings.has(field) or tracks.has(field)):return _fail("Spatial regions use fixed dimensions; animate scale or camera.")
		if kind=="camera" and not _known(bindings,["x","y","scale"]):return _fail("Invalid camera binding.")
		if kind=="camera" and not _known(tracks,["x","y","scale"]):return _fail("Invalid camera track.")
		for field in PROPERTIES:
			if object.has(field) and not _number(object[field],-5000.,5000.):return _fail("Object "+str(id)+"."+field+" needs a finite numeric value; stroke is width, color is ink.")
		for field in bindings:
			if not PROPERTIES.has(field) or tracks.has(field):return _fail("Invalid bound property.")
			var program:=Formula.compile(bindings[field],names)
			if program==null:return _formula_error(raw,str(id),"bindings."+str(field),bindings[field],names)
			if kind=="particles" and field in ["rate","phase","amplitude"] and (Formula.compile(bindings[field],parameter_names)==null or _uses_time(bindings[field]) or RegEx.create_from_string("\\bu\\b").search(bindings[field])!=null):return _fail("Measured particle motion uses parameters, not time or measurement feedback.")
			programs[id+":"+field]=program
		for field in tracks:
			var frames: Variant=tracks[field]
			if kind=="particles" and field in ["rate","phase","amplitude"]:return _fail("Change measured motion with parameter commands so crossing history is preserved.")
			if field=="points":
				if kind not in ["polygon","path"] or object.has("curve") or object.has("trajectory"):return _fail("Only point-based paths and polygons can morph.")
				var morph:=_morph_frames(points,frames,float(raw.duration),kind=="polygon")
				if morph.is_empty():return _fail("Morph frames require increasing times and a valid outline.")
				morph_tracks[id]=morph
				complexity+=ceili(float(morph.vertices)/8.)
				continue
			if not PROPERTIES.has(field) or not frames is Array or frames.is_empty() or frames.size()>(NUMERIC_KEYFRAMES_V2 if modern else 24):return _fail("Invalid keyframes.")
			var last:=-1.
			for frame in frames:
				if not frame is Array or frame.size()!=2 or not _number(frame[0],0.,raw.duration) or not _number(frame[1],-5000.,5000.) or float(frame[0])<=last:return _fail("Unsorted or invalid keyframes.")
				last=float(frame[0])
		objects[id]=object
		complexity+=1+bindings.size()
		if modern:
			complexity+=tracks.size()
			if kind=="particles":complexity+=ceili(float(object.get("count",12))/8.)
	for object in value:
		if not object.has("route"):continue
		var target: Dictionary=objects.get(object.route,{})
		if target.get("type")!="path" or not paths.has(object.route):return _fail("Linked particles must reference a declared path.")
		paths[object.id]=paths[object.route]
	for measure in measurements:
		if measure.type=="crossings":
			var source: Dictionary=objects.get(measure.source,{})
			if source.get("type")!="particles" or source.get("motion","") not in ["flow","oscillate"] or not paths.has(measure.source):return _fail("A crossing detector needs directed path particles.")
			if source.get("bindings",{}).has("progress") or source.get("tracks",{}).has("progress"):return _fail("Crossing measurements require measured rate history, not an illustrative cumulative path-progress override.")
			if source.has("route") and (morph_tracks.has(source.route) or objects[source.route].has("connection") or objects[source.route].has("connection_chain")):return _fail("Crossing measurements need a fixed route geometry.")
			if measure.get("unit","")=="C" and (source.get("carrier","") not in ["packet","electron"] or float(measure.get("weight",1.))==0.):return _fail("A charge measurement must declare nonzero electron charge or explicitly illustrative charge packets.")
			if source.get("carrier","")=="electron" and measure.get("unit","")=="C" and absf(absf(float(measure.get("weight",1.)))/1.602176634e-19-1.)>1e-6:return _fail("An individual electron carries 1.602176634e-19 coulombs in magnitude; use packet carriers for illustrative coulombs.")
		elif measure.type in ["distance","angle"]:
			if not objects.has(measure.source) or not objects.has(measure.target):return _fail("Unknown geometric measurement target.")
	for id in followers:
		var path_id: String=objects[id].follow.path
		if not paths.has(path_id) or objects[path_id].type!="path" or id==path_id:return _fail("Path follower references an unknown path.")
	for id in anchors:
		if not objects.has(anchors[id].to) or anchors[id].to==id:return _fail("Unknown relative anchor target.")
		if anchors[id].has("socket") and not has_socket(objects[anchors[id].to],str(anchors[id].socket)):return _fail("Unknown named attachment point.")
	for id in objects:
		if _relative_cycle(id,objects,[]):return _fail("Relative transforms must form an acyclic hierarchy.")
		var object: Dictionary=objects[id]
		if object.has("connection"):
			for endpoint: Dictionary in [object.connection.from,object.connection.to]:
				if not objects.has(endpoint.object) or not has_socket(objects[endpoint.object],str(endpoint.socket)):return _fail("Connection references an unknown object/socket.")
		if object.has("connection_chain"):
			var ports: Array=[]
			var visited_paths: Array=[]
			for entry in object.connection_chain:
				var wire: Dictionary=objects.get(entry.id,{})
				if not wire.has("connection") or entry.id in visited_paths:return _fail("Connection chain references unique actual connected paths.")
				visited_paths.append(entry.id)
				ports.append([wire.connection.to,wire.connection.from] if entry.get("reverse",false) else [wire.connection.from,wire.connection.to])
			for j in ports.size():
				var exit_port: Dictionary=ports[j][1]
				var enter_port: Dictionary=ports[(j+1)%ports.size()][0]
				if exit_port.object!=enter_port.object or exit_port.socket==enter_port.socket or objects[exit_port.object].get("type")!="component":return _fail("Closed connection chain must join consecutive wire endpoints through the same declared component.")
		if object.has("quantity"):
			var quantity: Variant=object.quantity
			if not quantity is Dictionary or not _known(quantity,["name","channel","scale","offset","unit","tolerance"]) or not _model_id(quantity.get("name")) or str(quantity.name) not in names or str(quantity.name) in BASE_NAMES:return _fail("Quantity encoding needs a declared model name and actual displayed channel.")
			if not _relation_endpoint({"object":id,"channel":quantity.get("channel")},objects):return _fail("Quantity encoding refers to an unsupported displayed channel.")
			if not _number(quantity.get("scale",1.),-10000.,10000.) or float(quantity.get("scale",1.))==0. or not _number(quantity.get("offset",0.),-10000.,10000.) or not _number(quantity.get("tolerance",.01),.000001,1.) or not _text(quantity.get("unit",""),16):return _fail("Quantity encoding requires a finite nonzero scale, bounded offset and tolerance.")
			var unit:=str(raw.get("derived",{}).get(quantity.name,{}).get("unit",""))
			if quantity.has("unit") and not unit.is_empty() and quantity.unit!=unit:return _fail("Displayed quantity units conflict with the shared model.")
	var topology_check:=_validate_topology(raw.get("topology"),objects)
	if not topology_check.ok:return topology_check
	var relations: Variant=raw.get("relations",[])
	if not relations is Array or relations.size()>12 or (not modern and not relations.is_empty()):return _fail("Use at most 12 version 2 numeric relations.")
	var relation_programs: Dictionary={}
	var relation_ids: Dictionary={}
	for relation in relations:
		if not relation is Dictionary or not _known(relation,["id","target","source","expected","factor","offset","tolerance","relative_tolerance","meaning"]) or not _id(relation.get("id")) or relation_ids.has(relation.id):return _fail("Invalid numeric relation ID or fields.")
		relation_ids[relation.id]=true
		if not _relation_endpoint(relation.get("target"),objects) or relation.has("source")==relation.has("expected"):return _fail("Relation "+str(relation.id)+" needs a valid target and exactly one source or expected expression.")
		if relation.has("source"):
			if not _relation_endpoint(relation.source,objects):return _fail("Relation "+str(relation.id)+" has an unknown source channel.")
			if relation.source==relation.target and float(relation.get("factor",1.))==1. and float(relation.get("offset",0.))==0.:return _fail("Relation "+str(relation.id)+" compares the same quantity with itself; compare independent objects or model evidence.")
		else:
			var program:=Formula.compile(relation.expected,names)
			if program==null:return _fail("Relation "+str(relation.id)+" has an invalid formula.")
			relation_programs[relation.id]=program
		if not _number(relation.get("factor",1.),-10000.,10000.) or not _number(relation.get("offset",0.),-10000.,10000.) or not _number(relation.get("tolerance",.01),.000001,1.):return _fail("Invalid relation scale, offset or absolute tolerance.")
		if not _number(relation.get("relative_tolerance",0.),0.,1.) or not _text(relation.get("meaning",""),160):return _fail("Invalid relative tolerance or relation meaning.")
	complexity+=measurements.size()*2+relations.size()*2+derived_order.size()*2
	if complexity>(280 if modern else 120):return _fail("Scene exceeds the rendering budget.")
	for object in value:
		var parent: String=object.get("parent","")
		var visited: Array=[object.id]
		while not parent.is_empty():
			if visited.size()>6 or parent in visited or not objects.has(parent) or objects[parent].type!="group":return _fail("Invalid or cyclic object hierarchy.")
			visited.append(parent)
			parent=objects[parent].get("parent","")
	if JSON.stringify(raw).to_utf8_buffer().size()>(MAX_BYTES_V2 if modern else MAX_BYTES):return _fail("Scene is too large.")
	return {"ok":true,"scene":raw.duplicate(true),"programs":programs,"names":names,"animated_plots":animated_plots,"animated_shades":animated_shades,"series":series,"camera_id":camera_id,"notation":notation,"cue_conditions":cue_conditions,"morph_tracks":morph_tracks,"parameter_names":parameter_names,"measure_programs":measure_programs,"paths":paths,"followers":followers,"anchors":anchors,"spatial_scenes":spatial_scenes,"relation_programs":relation_programs,"derived_programs":derived_programs,"derived_order":derived_order,"trajectory_programs":trajectory_programs,"normalization_repairs":normalized.repairs,"construction_metrics":normalized.get("construction_metrics",{}),"construction_source_map":normalized.get("construction_source_map",{}),"has_motion":_has_motion(raw) or spatial_scenes.values().any(func(view):return view.motion) or not derived_check.animated.is_empty()}

static func sample_trajectory(spec: Dictionary,programs: Dictionary,values: Array) -> Dictionary:
	var points: Array=[]
	var inputs:=values.duplicate()
	var count:=int(spec.get("samples",64))
	for index in count+1:
		inputs[1]=lerpf(float(spec.get("from",0.)),float(spec.get("to",1.)),float(index)/float(count))
		var x:=Formula.evaluate(programs.x,inputs)
		var y:=Formula.evaluate(programs.y,inputs)
		if not x.ok:return x
		if not y.ok:return y
		if absf(float(x.value))>1920. or absf(float(y.value))>1920.:return {"ok":false,"code":"out_of_range","message":"Trajectory coordinate is outside the supported ±1920-pixel geometry range."}
		points.append([float(x.value),float(y.value)])
	return {"ok":true,"points":points}

static func _relation_endpoint(endpoint: Variant,objects: Dictionary) -> bool:
	if not endpoint is Dictionary or not _known(endpoint,["object","channel","socket","node"]) or not endpoint.get("object") is String or not endpoint.get("channel") is String:return false
	var object: Dictionary=objects.get(endpoint.object,{})
	if object.is_empty():return false
	var channel:=str(endpoint.channel)
	if endpoint.has("socket") and (not has_socket(object,str(endpoint.socket)) or channel not in ["world_x","world_y"]):return false
	if endpoint.has("node"):
		return object.type=="spatial" and object.spatial.nodes.any(func(node):return node.id==endpoint.node) and channel in ["x","y","z","rx","ry","rz","sx","sy","sz","alpha","progress"]
	if channel in ["world_x","world_y","world_rotation","velocity_x","velocity_y","acceleration_x","acceleration_y"]:return true
	if channel in ["path_x","path_y","path_progress"]:return object.type=="path"
	if channel in ["vector_x","vector_y","vector_magnitude"]:return object.type in ["line","arrow"]
	match str(object.get("type","")):
		"graph":return channel in ["cursor_x","cursor_y","cursor_argument"] and object.has("marker")
		"value":return channel=="value"
		"component":return channel in ["polarity","closed_state"]
		"arrow","line":return channel in ["width","height","rotation"]
		"point","circle","ellipse","group","rectangle","round_rect":return channel in ["x","y","rotation","width","height","radius","scale"]
	return false

static func has_socket(object: Dictionary,socket: String) -> bool:
	if socket in ["terminal_a","terminal_b"] and object.get("type")=="component" and object.get("symbol") in TERMINAL_COMPONENTS:return true
	return object.get("sockets",{}).has(socket)

## Electrical topology is explicit rather than guessed from a lesson title.
## Ideal wires join nodes; components join two distinct nodes. Every component
## in a declared closed circuit must have a return path without itself.
static func _validate_topology(topology: Variant,objects: Dictionary) -> Dictionary:
	if topology==null:return {"ok":true}
	if not topology is Dictionary or not _known(topology,["closed","components","connections"]) or not topology.get("closed",false) is bool:return _fail("Topology requires closed, components and connections.")
	var components: Variant=topology.get("components")
	var connections: Variant=topology.get("connections")
	if not components is Array or components.is_empty() or components.size()>24 or not connections is Array or connections.is_empty() or connections.size()>48:return _fail("Topology requires 1..24 components and 1..48 connections.")
	var nodes: Dictionary={}
	var attached: Dictionary={}
	var unique: Dictionary={}
	for id in components:
		if not id is String or unique.has(id) or not objects.has(id) or not has_socket(objects[id],"terminal_a") or not has_socket(objects[id],"terminal_b"):return _fail("Topology components must be unique two-terminal electrical symbols.")
		unique[id]=true
		for socket in ["terminal_a","terminal_b"]:nodes[id+":"+socket]=id+":"+socket
	unique.clear()
	for id in connections:
		if not id is String or unique.has(id) or not objects.has(id) or not objects[id].has("connection"):return _fail("Topology connections must be unique connected-path IDs.")
		unique[id]=true
		var connection: Dictionary=objects[id].connection
		var ends: Array=[]
		for endpoint: Dictionary in [connection.from,connection.to]:
			var key: String=endpoint.object+":"+endpoint.socket
			if not nodes.has(key):nodes[key]=key
			attached[key]=true
			ends.append(key)
		var a:=_node_root(nodes,ends[0]);var b:=_node_root(nodes,ends[1])
		if a!=b:nodes[b]=a
	var edges: Array=[]
	for id: String in components:
		var a: String=id+":terminal_a";var b: String=id+":terminal_b"
		if topology.get("closed",false) and (not attached.has(a) or not attached.has(b)):return _fail("Declared closed circuit leaves an unconnected terminal on "+id+".")
		a=_node_root(nodes,a);b=_node_root(nodes,b)
		if a==b:return _fail("Ideal connection wires bypass component "+id+".")
		edges.append({"id":id,"a":a,"b":b})
	if topology.get("closed",false):
		for edge: Dictionary in edges:
			if not _node_reachable(edges,str(edge.a),str(edge.b),str(edge.id)):return _fail("Declared closed circuit has no return path around "+str(edge.id)+".")
		for edge: Dictionary in edges:
			if not _node_reachable(edges,str(edges[0].a),str(edge.a),""):return _fail("Declared circuit contains disconnected component networks.")
	return {"ok":true,"nodes":nodes,"edges":edges}

static func _node_root(nodes: Dictionary,key: String) -> String:
	var current:=key
	for _index in nodes.size():
		if nodes[current]==current:return current
		current=nodes[current]
	return current

static func _node_reachable(edges: Array,start: String,target: String,exclude: String) -> bool:
	var pending: Array[String]=[start]
	var seen: Dictionary={}
	while not pending.is_empty():
		var current: String=pending.pop_back()
		if current==target:return true
		if seen.has(current):continue
		seen[current]=true
		for edge: Dictionary in edges:
			if edge.id==exclude:continue
			if edge.a==current and not seen.has(edge.b):pending.append(edge.b)
			if edge.b==current and not seen.has(edge.a):pending.append(edge.a)
	return false

static func _relation_value(player: RefCounted,endpoint: Dictionary) -> float:
	return player.sample_quantity(endpoint)

## Deterministic counterexample search using the actual playback clock and
## evaluated properties. It is not a symbolic proof of the authored science.
static func _relation_issues(checked: Dictionary) -> Array:
	return _relationship_report(checked).issues

static func relationship_report(raw: Variant) -> Dictionary:
	var checked:=compile(raw)
	return _relationship_report(checked) if checked.ok else {"ok":false,"issues":checked.get("issues",[{"category":"structural","field":"scene","message":checked.error}]),"sample_count":0,"relations":[]}

static func _relationship_report(checked: Dictionary) -> Dictionary:
	var issues: Array=[]
	var relations:=Relationships.rules(checked.scene)
	if relations.is_empty():return {"ok":true,"issues":[],"sample_count":0,"relations":[],"coverage":"No declared or unambiguously inferred relationships. Scientific agreement has not been established."}
	var script: Script=load("res://scripts/procedural_animation/playback.gd")
	var player: RefCounted=script.new()
	if not player.load_scene(checked.scene):return {"ok":false,"issues":[{"category":"scientific","field":"scene","message":"Cannot load relationship evidence."}],"sample_count":0,"relations":[]}
	var programs: Dictionary={}
	var records: Dictionary={}
	for relation: Dictionary in relations:
		if relation.has("expected"):programs[relation.id]=Formula.compile(relation.expected,checked.names)
		records[relation.id]={"id":relation.id,"origin":relation.get("origin","authored_relation"),"target":relation.target,"source":relation.get("source",{}),"model":relation.get("expected",""),"factor":relation.get("factor",1.),"offset":relation.get("offset",0.),"sample_count":0,"maximum_residual":0.,"passed":true,"examples":[]}
	var requests: Array=[]
	for at in layout_sample_times(checked.scene):requests.append({"at":at,"parameters":{}})
	for id in checked.scene.get("parameters",{}):
		for extreme in [checked.scene.parameters[id][1],checked.scene.parameters[id][2]]:
			for fraction in [.25,.5,.75]:requests.append({"at":float(checked.scene.duration)*float(fraction),"parameters":{id:extreme}})
	var failed: Dictionary={}
	var comparisons:=0
	for request: Dictionary in requests:
		var at:=float(request.at)
		player.set_live_parameters(request.parameters,false)
		player.seek(at)
		for relation: Dictionary in relations:
			var derivative: bool=str(relation.target.channel).begins_with("velocity_") or str(relation.target.channel).begins_with("acceleration_") or str(relation.get("source",{}).get("channel","")).begins_with("velocity_") or str(relation.get("source",{}).get("channel","")).begins_with("acceleration_")
			if derivative and (at<.001 or at>float(checked.scene.duration)-.001):continue
			var target: Dictionary=player.objects[relation.target.object]
			if not player.visible_at_time(target) or float(player.object_pose(target).alpha)<.01:continue
			if relation.has("source"):
				var source: Dictionary=player.objects[relation.source.object]
				if not player.visible_at_time(source) or float(player.object_pose(source).alpha)<.01:continue
			var actual:=_relation_value(player,relation.target)
			var source_value: float=_relation_value(player,relation.source) if relation.has("source") else Formula.value(programs[relation.id],player.inputs,NAN)
			if (not is_finite(actual) and (target.type=="graph" or player.is_reset_instant(at))) or (not is_finite(source_value) and relation.has("source") and (player.objects[relation.source.object].type=="graph" or player.is_reset_instant(at))):continue
			var display_scale:=1.
			if relation.get("origin","")=="declared_quantity" and relation.target.channel in ["vector_x","vector_y","vector_magnitude"]:display_scale=player.presentation_scale(target)
			if relation.get("origin","")=="identical_legacy_formula" and relation.has("source") and relation.source.channel in ["vector_x","vector_y","vector_magnitude"]:display_scale=1./player.presentation_scale(player.objects[relation.source.object])
			var expected:=(source_value*float(relation.get("factor",1.))+float(relation.get("offset",0.)))*display_scale
			var tolerance:=float(relation.get("tolerance",.01))+float(relation.get("relative_tolerance",0.))*maxf(absf(actual),absf(expected))
			var residual:=absf(actual-expected) if is_finite(actual) and is_finite(expected) else INF
			var example: Dictionary={"scene_time":at,"presentation_time":player.presentation_clock,"simulation_time":player.simulation_time,"actual":actual,"source_value":source_value,"expected":expected,"residual":residual,"tolerance":tolerance,"presentation_scale":display_scale,"parameters":request.parameters}
			if target.type=="graph":
				example.cursor_input=player.property(target,"cursor")
				example.cursor_argument=player.graph_cursor_argument(target)
				example.cursor_mode=target.get("cursor_mode","domain")
			var record: Dictionary=records[relation.id]
			record.sample_count+=1;comparisons+=1
			if record.examples.size()<4:record.examples.append(example)
			if residual>=float(record.maximum_residual):record.maximum_residual=residual;record.worst_sample=example
			if residual>tolerance:
				record.passed=false
				if not failed.has(relation.id):
					failed[relation.id]=true
					issues.append({"category":"scientific","code":"synchronization_mismatch","field":str(relation.id),"object_id":str(relation.target.object),"source_object":str(relation.get("source",{}).get("object","")),"evidence":example,"message":"Displayed relation fails at t=%.3f: %s.%s = %.6f, expected %.6f (source %.6f)."%[at,relation.target.object,relation.target.channel,actual,expected,source_value],"repair_scope":["model","cursor","cursor_mode","bindings","quantity","relations"]})
	for relation: Dictionary in relations:
		if int(records[relation.id].sample_count)==0:
			records[relation.id].passed=false
			issues.append({"category":"scientific","code":"relationship_unobserved","field":str(relation.id),"message":"No finite co-visible sample verifies this numeric relation."})
	return {"ok":issues.is_empty(),"issues":issues,"sample_count":comparisons,"relations":records.values(),"coverage":"Actual transformed geometry, evaluated graph cursors and displayed values compared with shared models or independent displayed quantities; finite samples are counterexample searches, not proofs."}

static func _model_other_time(scene: Dictionary,id: String,argument: String,visited: Array) -> bool:
	if id==argument or id in visited:return false
	var definitions: Dictionary=scene.get("derived",{})
	if not definitions.has(id):return false
	var seen:=visited.duplicate();seen.append(id)
	for reference in Formula.references(definitions[id].expression):
		if reference in ["sim_t","t"] and reference!=argument:return true
		if _model_other_time(scene,reference,argument,seen):return true
	return false

static func _uses_time(source: String) -> bool:
	return Formula.token.search_all(source).any(func(word: RegExMatch):return word.get_string() in ["t","sim_t"])

static func _coordinate(value: Variant) -> bool:
	return value is Array and value.size()==2 and _number(value[0],-1920.,1920.) and _number(value[1],-1920.,1920.)

## One start point followed by up to eight triples (control, control, end).
## Compile once. Every follower and renderer sees the same sampled geometry.
static func _curve_points(raw: Variant,mode: String="cubic") -> Array:
	if not raw is Array or raw.size()<2 or raw.size()>25 or mode not in ["cubic","quadratic","spline"]:return []
	if mode=="cubic" and (raw.size()<4 or (raw.size()-1)%3!=0):return []
	if mode=="quadratic" and (raw.size()<3 or (raw.size()-1)%2!=0):return []
	for point in raw:
		if not _coordinate(point):return []
	var result: Array=[raw[0].duplicate()]
	if mode=="quadratic":
		for i in range(1,raw.size(),2):
			var a:=Vector2(raw[i-1][0],raw[i-1][1])
			var b:=Vector2(raw[i][0],raw[i][1])
			var c:=Vector2(raw[i+1][0],raw[i+1][1])
			for j in range(1,17):
				var t:=float(j)/16.
				var p:=a.lerp(b,t).lerp(b.lerp(c,t),t)
				result.append([p.x,p.y])
		return result
	if mode=="spline":
		var vertices:=PackedVector2Array()
		for point in raw:vertices.append(Vector2(point[0],point[1]))
		for i in range(vertices.size()-1):
			for j in range(1,9):
				var p:=vertices[i].cubic_interpolate(vertices[i+1],vertices[maxi(0,i-1)],vertices[mini(vertices.size()-1,i+2)],float(j)/8.)
				result.append([p.x,p.y])
		return result
	for i in range(1,raw.size(),3):
		var a:=Vector2(raw[i-1][0],raw[i-1][1])
		var b:=Vector2(raw[i][0],raw[i][1])
		var c:=Vector2(raw[i+1][0],raw[i+1][1])
		var d:=Vector2(raw[i+2][0],raw[i+2][1])
		var steps:=clampi(ceili((a.distance_to(b)+b.distance_to(c)+c.distance_to(d))/12.),8,24)
		for j in range(1,steps+1):
			var t:=float(j)/float(steps)
			var point:=a.lerp(b,t).lerp(b.lerp(c,t),t).lerp(b.lerp(c,t).lerp(c.lerp(d,t),t),t)
			result.append([point.x,point.y])
	return result

static func _curve_parameters(raw: Array,mode: String) -> PackedFloat64Array:
	var result:=PackedFloat64Array([0.])
	var stride:=3 if mode=="cubic" else 2 if mode=="quadratic" else 1
	var segments: int=(raw.size()-1)/stride
	for segment in segments:
		var steps:=16 if mode=="quadratic" else 8
		if mode=="cubic":
			var i:=segment*3
			var a:=Vector2(raw[i][0],raw[i][1]);var b:=Vector2(raw[i+1][0],raw[i+1][1])
			var c:=Vector2(raw[i+2][0],raw[i+2][1]);var d:=Vector2(raw[i+3][0],raw[i+3][1])
			steps=clampi(ceili((a.distance_to(b)+b.distance_to(c)+c.distance_to(d))/12.),8,24)
		for sample in range(1,steps+1):result.append((float(segment)+float(sample)/float(steps))/float(segments))
	return result

static func _valid_points(points: Variant) -> bool:
	if not points is Array or points.size()>64:return false
	for point in points:
		if not point is Array or point.size()!=2 or not _number(point[0],-1920.,1920.) or not _number(point[1],-1920.,1920.):
			return false
	return true

static func _morph_frames(points: Array,frames: Variant,duration: float,closed: bool) -> Dictionary:
	if not frames is Array or frames.is_empty() or frames.size()>12:return {}
	var result: Array=[]
	var last:=-1.
	for frame in frames:
		if not frame is Array or frame.size()!=2 or not _number(frame[0],0.,duration) or float(frame[0])<=last:
			return {}
		if not _valid_points(frame[1]) or frame[1].size()<(3 if closed else 2):return {}
		last=float(frame[0])
		var vertices:=PackedVector2Array()
		for point in frame[1]:vertices.append(Vector2(point[0],point[1]))
		result.append([last,vertices])
	if float(result[0][0])>0.:
		var base:=PackedVector2Array()
		for point in points:base.append(Vector2(point[0],point[1]))
		result.push_front([0.,base])
	var segments: Array=[]
	var largest: int=result[0][1].size()
	for i in range(1,result.size()):
		var a: PackedVector2Array=result[i-1][1]
		var b: PackedVector2Array=result[i][1]
		var pair: Array=[a,b] if a.size()==b.size() else _match_outlines(a,b,closed)
		segments.append(pair)
		largest=maxi(largest,pair[0].size())
	return {"frames":result,"segments":segments,"vertices":largest}

static func _match_outlines(a: PackedVector2Array,b: PackedVector2Array,closed: bool) -> Array:
	var a_distances:=_outline_distances(a,closed)
	var b_distances:=_outline_distances(b,closed)
	# Keep the original corners of both outlines as interpolation anchors.
	var samples:=a_distances.duplicate()
	samples.append_array(b_distances)
	samples.sort()
	var positions:=PackedFloat32Array()
	for distance in samples:
		if closed and distance>=1.:break
		if positions.is_empty() or distance>positions[-1]:positions.append(distance)
	return [_sample_outline(a,a_distances,positions),_sample_outline(b,b_distances,positions)]

static func _outline_distances(points: PackedVector2Array,closed: bool) -> PackedFloat32Array:
	var segments:=points.size() if closed else points.size()-1
	var distances:=PackedFloat32Array([0.])
	for i in segments:distances.append(distances[-1]+points[i].distance_to(points[(i+1)%points.size()]))
	var total:=distances[-1]
	for i in distances.size():
		distances[i]=distances[i]/total if total>0. else float(i)/float(segments)
	return distances

static func _sample_outline(points: PackedVector2Array,distances: PackedFloat32Array,positions: PackedFloat32Array) -> PackedVector2Array:
	var vertices:=PackedVector2Array()
	var segment:=0
	for position in positions:
		while segment<distances.size()-2 and position>=distances[segment+1]:segment+=1
		var span:=distances[segment+1]-distances[segment]
		var weight: float=(position-distances[segment])/span if span>0. else 0.
		vertices.append(points[segment].lerp(points[(segment+1)%points.size()],weight))
	return vertices

static func _notation(source: Variant) -> Dictionary:
	var parser:=MathParser.new()
	if _text(source,128):
		var sides: PackedStringArray=source.split("=")
		if sides.size()>2:return {}
		var args: Array[Dictionary]=[]
		for side in sides:
			var parsed:=parser.parse(side)
			if not parsed.ok:return {}
			args.append(parsed.ast)
		return args[0] if args.size()==1 else {"op":"equation","args":args}
	if not source is Array or source.is_empty() or source.size()>4:return {}
	var rows: Array=[]
	var cols:=0
	for row in source:
		if not row is Array or row.is_empty() or row.size()>4:return {}
		if cols==0:cols=row.size()
		if cols!=row.size():return {}
		var cells: Array[Dictionary]=[]
		for expression in row:
			if not _text(expression,32):return {}
			var parsed:=parser.parse(expression)
			if not parsed.ok:return {}
			cells.append(parsed.ast)
		rows.append(cells)
	return {"op":"matrix","rows":rows}

static func _known(value: Dictionary, allowed: Array) -> bool:
	for field in value:
		if field not in allowed:return false
	return true

static func _text(value: Variant,count: int) -> bool:
	return value is String and value.length()<=count

static func _number(value: Variant,low: float,high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=low and float(value)<=high

static func _id(value: Variant) -> bool:
	return value is String and value.length()<=24 and id_pattern.search(value)!=null

## Keep opaque geometry/socket identifiers short; descriptive shared model
## names can be longer without changing formula byte/operation budgets.
static func _model_id(value: Variant) -> bool:
	if not (value is String or value is StringName):return false
	var identifier: String=str(value)
	var bytes:=identifier.to_utf8_buffer()
	if bytes.is_empty() or bytes.size()>64 or bytes[0]<97 or bytes[0]>122:return false
	for code in bytes:
		if not ((code>=97 and code<=122) or (code>=48 and code<=57) or code==95):return false
	return true

## Geometry IDs are opaque case-sensitive keys, not formula identifiers.
static func _object_id(value: Variant) -> bool:
	return value is String and value.length()<=24 and object_id_pattern.search(value)!=null

static func _color(value: Variant) -> bool:
	return value is String and value.length() in [6,7,8,9] and Color.html_is_valid(value)

static func _fail(message: String) -> Dictionary:
	return {"ok":false,"error":message}

static func _relative_cycle(id: String,objects: Dictionary,visited: Array) -> bool:
	if id in visited or visited.size()>8:return true
	var item: Dictionary=objects[id]
	var chain:=visited.duplicate();chain.append(id)
	var dependencies: Array=[str(item.get("parent","")),str(item.get("anchor",{}).get("to","")),str(item.get("follow",{}).get("path","")),str(item.get("route","")),str(item.get("connection",{}).get("from",{}).get("object","")),str(item.get("connection",{}).get("to",{}).get("object",""))]
	for entry in item.get("connection_chain",[]):dependencies.append(str(entry.id))
	for dependency in dependencies:
		if dependency.is_empty():continue
		if not objects.has(dependency) or _relative_cycle(dependency,objects,chain):return true
	return false

static func supported_capabilities() -> Array:
	var composition: Script=load("res://scripts/procedural_animation/semantic_composition.gd")
	return CAPABILITIES.duplicate()+["shared_models","simulation_clock","parametric_trajectories","parameter_progress","transition_events","numerical_diagnostics","readable_outlines","terminal_polarity"]+composition.supported_capabilities()+Construction.supported_capabilities()

static func prompt_schema(detailed: bool=true,requested: Array=[]) -> String:
	var core:="""Safe JSON scene {version:2,title,duration:1..180,loop:false,parameters:{name:[initial,min,max]},derived:{name:{expression,unit,meaning,min,max}},objects:[...]}. V2 <=32KB/96 objects/12 parameters/32 derived; V1 <=12KB/36 objects. Object/socket IDs <=24 letters/digits/underscore, start with letter; shared parameter/derived names lowercase <=64. Canvas960x520, artwork x0..960/y76..503. Colors RGB/RGBA hex; bright ink on #0b2030, omit fill for transparency.
Objects {id,type,parent,x,y,width,height,radius,rotation:degrees,scale,alpha,stroke,color,fill,font,layer,start,end,bindings,tracks}. Types group,rectangle,round_rect,ellipse,circle,point,arc,line,arrow,path,polygon,particles,text,equation,value,table,graph,grid,coil,component,camera,spatial. Circle/ellipse centered; boxes top-left; text left baseline; line/arrow width,height SIGNED displacement. stroke is numeric thickness; color is hex. Straight arrows already have heads. V2 path/arc arrowhead:true adds tangent head. start/end are scene seconds; end exclusive.
Group passes transform/opacity; children:[objects] safely flattens with parent references. Local layers add ancestor layers; labels default8. origin:'center' OR pivot:[localx,localy]. sockets:{name:[x,y]}; anchor:{to,socket,offset:[x,y],rotate:true} OR {to,side:'top'|'bottom'|'left'|'right'|'center',offset}. Omit x/y for exact attachment. Acyclic references. clip:[x,y,w,h] on groups. label_orientation:'screen' keeps attached text upright.
Bindings map numeric properties to formulas. Tracks map properties to increasing [[seconds,value],...] <=128 in V2 (24 in V1); <=12 channels/object; never bind AND track one property. easing:'linear'|'smooth'; track_easing:{channel:'linear'|'smooth'} overrides per channel. Wrapped {values,easing} accepted without losing easing. t=scene/reveal seconds, sim_t=simulation seconds, u=graph/trajectory argument, pi, tau=2*pi. Those and function names are reserved; use rc_tau for RC time constant. Safe functions sin cos tan asin acos atan atan2 absf sqrt pow exp log minf maxf clampf floorf ceilf roundf signf fmod lerpf. <=1024chars/256tokens/128 operations/depth16 per formula. No code/resources. Derived cannot use u; omit min/max unless known physical constraints; never clamp.
simulation:{clock:'scene'|'presentation',rate:1,offset:0,period:0,unit:'s',label}; period0 unwrapped. sim_t drives physical motion, t reveals; speech clock supplied by player. critical_times:[seconds]<=32. Explicit transitions identify resets/inspection; never claim camera motion proves physical motion.
Path/polygon points:[[x,y],...]<=64 OR curve with curve_mode:'cubic' (start+control/control/end triples),'quadratic' (start+control/end pairs),'spline' (2..25 points). progress reveals geometry. follow:{path,progress:'formula',mode:'distance'|'parameter',rotate:true}; share progress basis with path progress_mode. trajectory:{x:'u',y:'u*u',from:0,to:1,samples:8..128} generates a static route from u/parameters; animate follower/trace.
Text short labels,font>=18,text<=160; speech carries paragraphs. value {value,unit,precision:0..6,text:caption,zero_tolerance?:0..1}. zero_tolerance affects formatting only; default0 preserves microscopic nonzero values. Text {name} reads shared quantities. Optional outline_color,outline_width,label_background,label_padding. component uses symbol, not component. For coordinated diagrams/graphs use one derived model, declare quantity encodings, and select graphs/connections/composition capability details."""
	var sections: Dictionary={
		"graphs":"""Graph {function:'sin(u)' OR model:{quantity:'current',argument:'frequency',auto_y:true} OR points OR data_series}. Model sweeps a declared variable or t/sim_t, computes graph/marker from the same laws. auto_y omits y_min/y_max; engine samples display bounds. Never hand-enter calculated points. x_function selects a parametric curve (uses u_min/u_max); Cartesian graphs use x_min/x_max. y_min/y_max increasing; x_label/y_label include units; legend optional short string. Width>=360,height>=240 (more with legend). marker:{color,radius:2..16,guide:true}; cursor static number or bindings.cursor formula. cursor_mode:'domain' DEFAULT expects actual x/u coordinate, e.g. fmod(sim_t,4) for 0..4s. cursor_mode:'normalized' explicitly maps 0..1 to full x/u range; never divide domain time by period without this mode. equal_axes preserves units/pixel. plot_style:'line'|'scatter'; shade:{between:'0',from,to,color}.
Object quantity:{name:'current',channel:'vector_x'|'vector_y'|'vector_magnitude'|'value'|'polarity',scale:1,offset:0,unit,tolerance:.01} declares displayed = shared quantity*scale+offset, verified using actual transformed/revealed geometry. drive:true creates value/polarity/vector_x/vector_y binding; omit duplicate channel. Root relations<=12 {id,target:{object,channel,socket?,node?},source:{object,channel} OR expected:'formula',factor:1,offset:0,tolerance:.01,relative_tolerance:0,meaning}. Other channels world_x/y/rotation, path_x/y/progress, graph cursor_x/y/argument, velocity_x/y and acceleration_x/y (scene-second derivatives undefined at resets). Spatial channels x/y/z/rx/ry/rz/sx/sy/sz/alpha/progress. Model graph + quantity declarations create mandatory checks automatically. Compare independent displayed quantities, not identical copied formulas.""",
		"connections":"""Components symbol resistor,capacitor,inductor,battery,ac_source,switch,diode,led,motor,meter have built-in terminal_a:[0,height/2],terminal_b:[width,height/2], transformed with the complete assembly. Use rotation:90 for vertical orientation, never stretch a horizontal symbol into a vertical wire. Path connection:{from:{object,socket},to:{object,socket},route:'straight'|'horizontal_first'|'vertical_first'} creates exact dynamic endpoint geometry; omit points/curve/pivot. General objects can define their own sockets. For a declared circuit add root topology:{closed:true,components:[IDs],connections:[path IDs]}; every component needs a return path and bypass wires are rejected. This validates declared connections, not an arbitrary circuit solver. Ground/transistor/transformer/digital symbols require explicit correct custom sockets. AC/battery polarity:-1..1 has one clear state per terminal,0 neutral. Their sign and every current/vector must derive from the shared model. Nested group children preserve joints; do not replace assemblies with decorative lines.""",
		"measurements":"""Particles points OR route:path_id (inherits its transform/shape), count1..48,motion:'flow'|'oscillate'|'thermal',rate:cycles/sec,phase,amplitude:path fraction,closed,carrier:'particle' (generic, no charge measurement)|'packet' (illustrative charge)|'electron'. Flow samples arc length. Unmeasured illustrative flow may bind progress to cumulative path cycles for continuous variable-speed travel; such particles cannot be crossing-measurement sources. Rate/phase/amplitude bind parameters only (no time/feedback); change using parameter commands to retain crossing history. Measurements<=12, dependency order: {id,type:'elapsed',start,end,unit}; {id,type:'crossings',source,at:0..1,start,end,direction:'net'|'forward'|'backward'|'total',weight,unit}; {id,type:'derived',expression,unit}; {id,type:'distance'|'angle',source,target,unit}. True electron charge magnitude1.602176634e-19C; larger packets must be labelled illustrative. Never invent counts. Text {name} substitutes model/measurement values. Tables cells<=6x5; equation notation math string or <=4x4 matrix. Camera x/y focus,scale zoom. Path tracks.points supports bounded morphs.""",
		"spatial":"""Native V2 spatial object {id,type:'spatial',x,y,width:96..960,height:96..427,spatial:{camera:{position:[6,4,8],target:[0,0,0],projection:'orthographic'|'perspective',size:8,fov:50,frame_ids?:[node_ids],frame_padding?:1.3},nodes:[...]}}. <=3 regions,48 expanded nodes/12000 triangles each. Camera frame_ids fits initial fixed view; don't combine with animated target/size. Node {id,type,parent,position:[x,y,z],rotation:[rx,ry,rz] in degrees,scale:[sx,sy,sz],size:[w,h,d],pivot,sockets:{name:[x,y,z]},attach:parent_socket,color,material,alpha,start,end,bindings,tracks}. Types group,box,sphere,cylinder,cone,torus,shell,vector,label,tube,particles,lathe,extrusion,mesh,surface. vector points+Y; sy signed length,zero hidden. label text<=64. Tube/particles path:[[x,y,z],...] OR path_spec:{kind:'helix',radius:1,height:2,turns:4,segments:48,start_angle:0}; height0 gives ring. radius bounded; particles count/progress. lathe profile:[[r,y],...]; extrusion outline:[[x,y],...]; mesh vertices and triangles of zero-based indices (optional morph_vertices same count/deform0..1). surface:{x:'u',y:'sin(u)',z:'v',u:[-3,3],v:[-3,3],resolution:[16,16]}, static only. Shell node fields: type:'shell',inner_radius:.4,angle_start:0,angle_span:270,segments:32,caps:true; outer radius.5, inner0..0.49; size scales to housing/cutaway/ring. Leaf node repeat:{count:2..24,axis:'z',radius:1,start_angle:0,angle_span:360,orient:true}; clones retain base ID then id_2,etc within budgets. Bind/track x/y/z/rx/ry/rz/sx/sy/sz/alpha/progress/cut_offset/deform. Camera x/y/z/tx/ty/tz/size/fov. material solid/glass/emissive/metal/water/tissue/sediment. cut:[nx,ny,nz,d] discards local surface (no cap). Transparent shells and 2D graphs can share sim_t. No scripts,resources,shaders,external files."""
	}
	if detailed or not requested.is_empty():
		for capability in sections:
			if detailed or capability in requested:core+="\n"+str(sections[capability])
	if detailed or "construction" in requested:
		core+="\n"+Construction.prompt_schema()
	if detailed or "composition" in requested:
		var composition: Script=load("res://scripts/procedural_animation/semantic_composition.gd")
		core+="\n"+composition.prompt_schema()
	return core

static func quality_report(raw: Variant) -> Dictionary:
	var checked:=compile(raw)
	var issues: Array=[]
	if not checked.ok:
		issues.append_array(checked.get("issues",[{"category":"structural","field":"scene","message":checked.error}]))
		return {"ok":false,"issues":issues,"capabilities":[]}
	var numeric:=_numeric_report(checked)
	if not numeric.ok:return {"ok":false,"issues":numeric.issues,"capabilities":[],"numerical_evidence":numeric,"deferred_checks":["layout","rendered_review","educational_review"]}
	var capabilities: Array[String]=[]
	if not checked.derived_order.is_empty():_capability(capabilities,"shared_models")
	if checked.scene.has("simulation"):_capability(capabilities,"simulation_clock")
	if checked.scene.has("transitions"):_capability(capabilities,"transition_events")
	var graphic_count:=0
	var text_characters:=0
	var labels: Array=[]
	for item: Dictionary in checked.scene.objects:
		var kind:=str(item.type)
		if kind in ["text","equation","value","table"]:
			text_characters+=str(item.get("text","")).length()
			if float(item.get("font",30.))<18.:issues.append({"category":"visual","field":str(item.id)+".font","message":"Text is too small for classroom viewing."})
			if kind=="text" and str(item.get("text","")).length()>90:issues.append({"category":"visual","field":str(item.id)+".text","message":"Use short labels; put narration in its speech beat."})
		else:
			if kind not in ["group","camera"] and float(item.get("alpha",1.))>0.:graphic_count+=1
		if kind=="graph":
			_capability(capabilities,"graph")
			if float(item.get("width",120.))<164. or float(item.get("height",72.))<(199. if item.has("legend") else 167.):issues.append({"category":"visual","field":str(item.id),"message":"Graph is too small after reserving readable axis labels."})
			if float(item.get("x_max",6.28))<=float(item.get("x_min",-6.28)) or float(item.get("y_max",1.5))<=float(item.get("y_min",-1.5)):issues.append({"category":"scientific","field":str(item.id),"message":"Graph axis ranges must increase."})
			if item.has("function") and not _finite_graph(checked,item):issues.append({"category":"scientific","field":str(item.id),"message":"Graph has no finite values in its displayed domain."})
			if item.has("points") and item.points.size()<2 and item.get("plot_style","line")=="line":issues.append({"category":"visual","field":str(item.id),"message":"A line graph requires at least two points."})
		if kind=="text":_capability(capabilities,"labels")
		if kind=="equation":_capability(capabilities,"equation")
		if kind=="value":_capability(capabilities,"dynamic_values")
		if kind=="component":_capability(capabilities,"electrical_symbols" if item.symbol not in ["and","or","not","xor","nand","nor"] else "digital_symbols")
		if kind=="coil":_capability(capabilities,"magnetic_windings")
		if kind in ["circle","arc","path","polygon","rectangle","round_rect","ellipse","line","arrow","point","grid"]:_capability(capabilities,"geometry")
		if item.has("origin") or item.has("pivot"):_capability(capabilities,"centered_pivots")
		if item.has("sockets") or item.get("anchor",{}).has("socket"):_capability(capabilities,"named_attachments")
		if item.has("curve"):_capability(capabilities,"bezier_curves")
		if item.has("paint"):_capability(capabilities,"paint_styles")
		if item.has("marker"):_capability(capabilities,"graph_cursor")
		if item.has("route"):_capability(capabilities,"linked_particle_routes")
		if item.has("trajectory"):_capability(capabilities,"parametric_trajectories")
		if item.get("progress_mode","")=="parameter" or item.get("follow",{}).get("mode","")=="parameter":_capability(capabilities,"parameter_progress")
		if item.has("outline_color"):_capability(capabilities,"readable_outlines")
		if item.has("polarity") or item.get("bindings",{}).has("polarity"):_capability(capabilities,"terminal_polarity")
		if kind=="round_rect":_capability(capabilities,"rounded_rectangles")
		if kind=="spatial":
			_capability(capabilities,"spatial_3d")
			_capability(capabilities,"spatial_materials")
			if checked.scene.objects.any(func(other):return other.type not in ["spatial","group","camera"]):_capability(capabilities,"hybrid_views")
			if item.spatial.nodes.any(func(node):return node.has("morph_vertices") or node.has("morph_path") or node.has("morph_path_spec") or node.has("morph_surface")):_capability(capabilities,"mesh_deformation")
			if item.spatial.nodes.any(func(node):return node.has("follow_path") or node.type=="particles"):_capability(capabilities,"path_motion")
			if not item.spatial.get("callouts",[]).is_empty():_capability(capabilities,"labels")
			if item.spatial.nodes.any(func(node):return node.has("cut") or node.get("material","")=="glass"):_capability(capabilities,"spatial_cutaways")
		if kind=="particles" and item.get("motion","") in ["flow","oscillate"]:_capability(capabilities,"path_motion")
		if item.has("follow"):_capability(capabilities,"path_motion")
		if item.has("parent"):_capability(capabilities,"hierarchy")
		if item.has("anchor"):_capability(capabilities,"relative_layout")
		if item.has("bindings"):_capability(capabilities,"parameter_animation")
		if item.has("tracks"):_capability(capabilities,"keyframes")
		if item.has("clip"):_capability(capabilities,"clipping")
		if item.has("data_series"):_capability(capabilities,"live_data")
		if item.has("x_function"):_capability(capabilities,"parametric_graph")
		if item.has("shade"):_capability(capabilities,"graph_shading")
		if kind=="camera":_capability(capabilities,"camera")
		if kind=="table":
			_capability(capabilities,"tables")
			var cells: Array=item.get("cells",[])
			var columns: int=0
			for row: Array in cells:columns=maxi(columns,row.size())
			if cells.size()>=2 and columns>=2 and float(item.get("alpha",1.))>0.:
				graphic_count+=1
				var font_size: int=clampi(roundi(float(item.get("font",30.))),18,48)
				var width: float=float(item.get("width",120.))/float(columns)-16.
				var height: float=float(item.get("height",72.))/float(cells.size())
				for row: Array in cells:
					for cell: String in row:
						text_characters+=cell.length()
						if ThemeDB.fallback_font.get_string_size(cell,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x>width or ThemeDB.fallback_font.get_height(font_size)>height:
							issues.append({"category":"visual","field":str(item.id),"message":"Table cells do not fit at a readable size."})
							break
			else:issues.append({"category":"visual","field":str(item.id),"message":"A structured table needs at least two rows and two columns."})
		if item.get("tracks",{}).has("points"):_capability(capabilities,"morph")
		if item.has("color") and _contrast(Color(item.color),Color("0b2030"))<2.5:
			# Dark outlines on visible filled shapes are intentional styling,
			# not invisible artwork. The fill must itself contrast with the
			# dark stage after compositing; text and paths still need ink.
			var fill:=Color(item.get("fill","00000000"))
			fill.a*=clampf(float(item.get("alpha",1.)),0.,1.)
			var visible_fill: bool=kind in ["rectangle","round_rect","ellipse","circle","polygon"] and _contrast(Color("0b2030").blend(fill),Color("0b2030"))>=2.5
			var visible_outline: bool=float(item.get("outline_width",0.))>=1. and item.has("outline_color") and _contrast(Color(item.outline_color),Color("0b2030"))>=2.5
			if not visible_fill and not visible_outline:issues.append({"category":"visual","field":str(item.id)+".color","message":"Artwork needs readable ink, contrasting fill, or a visible contrasting outline on dark stage #0b2030."})
		if kind=="text" and not item.has("parent") and not item.has("anchor") and not item.has("follow") and not item.has("bindings"):
			var font_size:=float(item.get("font",30.))
			var font: Font=ThemeDB.fallback_font
			var pixels:=clampi(roundi(font_size),13,90)
			var region:=Rect2(float(item.get("x",0.)),float(item.get("y",0.))-font.get_ascent(pixels),minf(float(item.get("width",120.)),font.get_string_size(str(item.get("text","")),HORIZONTAL_ALIGNMENT_LEFT,-1.,pixels).x),font.get_height(pixels))
			for previous: Dictionary in labels:
				if region.intersects(previous.rect) and _intervals_overlap(item,previous.item):issues.append({"category":"visual","field":str(item.id),"message":"Label overlaps "+str(previous.item.id)+"."})
			labels.append({"rect":region,"item":item})
	if graphic_count==0:issues.append({"category":"visual","field":"objects","message":"No visible explanatory geometry or graph."})
	if text_characters>420:issues.append({"category":"visual","field":"objects","message":"Excessive text density."})
	for measure: Dictionary in checked.scene.get("measurements",[]):
		_capability(capabilities,"measurement")
		if measure.type=="crossings":_capability(capabilities,"particle_crossings")
		if measure.type=="elapsed":_capability(capabilities,"stopwatch")
	issues.append_array(_static_bounds_issues(checked))
	issues.append_array(_animated_label_bounds_issues(checked))
	return {"ok":issues.is_empty(),"issues":issues,"capabilities":capabilities,"numerical_evidence":numeric}

static func numerical_report(raw: Variant) -> Dictionary:
	var checked:=compile(raw)
	return _numeric_report(checked) if checked.ok else {"ok":false,"issues":checked.get("issues",[{"category":"structural","field":"scene","message":checked.error}]),"sample_count":0}

## A bounded counterexample search, including single-parameter extremes. It
## makes no claim of a proof over all times or Cartesian parameter products.
static func _numeric_report(checked: Dictionary) -> Dictionary:
	var surface_issues:=_surface_numeric_issues(checked)
	if not surface_issues.is_empty():return {"ok":false,"issues":surface_issues,"sample_count":0,"time_strategy":"native parametric mesh vertex coordinates","limitation":"Only the bounded sampled mesh vertices were checked."}
	var script: Script=load("res://scripts/procedural_animation/playback.gd")
	var player: RefCounted=script.new()
	if not player.load_scene(checked.scene):return {"ok":false,"issues":[{"category":"numerical","code":"load_failed","field":"scene","message":"Validated scene could not be sampled."}],"sample_count":0}
	var requests: Array=[]
	for at in layout_sample_times(checked.scene):requests.append({"at":at,"parameters":{}})
	for id in checked.scene.get("parameters",{}):
		var bounds: Array=checked.scene.parameters[id]
		for extreme in [bounds[1],bounds[2]]:
			for at in [0.,float(checked.scene.duration)*.5,float(checked.scene.duration)]:requests.append({"at":at,"parameters":{id:extreme}})
	var found: Dictionary={}
	var sampled:=0
	for request: Dictionary in requests:
		player.set_live_parameters(request.parameters,false)
		player.seek(float(request.at))
		for item: Dictionary in checked.scene.objects:
			if not player.visible_at_time(item):continue
			for field in item.get("bindings",{}):player.property(item,str(field))
			if item.get("model") is Dictionary and item.model.get("argument","sim_t") not in ["t","sim_t"] and float(player.object_pose(item).alpha)>.01 and player.property(item,"progress")>=.999:
				var cursor: float=player.graph_cursor_argument(item)
				var lower: float=player.property(item,"x_min")
				var upper: float=player.property(item,"x_max")
				if not is_finite(cursor) or cursor<lower-.00001 or cursor>upper+.00001:
					var field:=str(item.id)+".cursor"
					if not found.has(field):found[field]={"category":"numerical","code":"graph_cursor_domain","field":field,"message":"Visible graph cursor leaves its declared domain.","actual":cursor,"minimum":lower,"maximum":upper,"scene_time":request.at}
			if item.has("trajectory"):player.path_geometry(str(item.id))
			if item.has("follow"):player.object_pose(item)
			if item.type=="spatial":
				var spatial: Dictionary=checked.spatial_scenes[item.id]
				for node: Dictionary in spatial.order:
					if float(request.at)<float(node.get("start",0.)) or float(request.at)>=float(node.get("end",INF)):continue
					for field in node.get("bindings",{}):player.sample_quantity({"object":item.id,"node":node.id,"channel":str(field)})
				for field in spatial.camera_programs:player._numeric_value(spatial.camera_programs[field],str(item.id)+".camera."+str(field),NAN)
		for issue: Dictionary in player.numeric_errors.values():
			var field:=str(issue.field)
			if found.has(field):continue
			var evidence:=issue.duplicate(true)
			evidence.category="numerical"
			evidence.parameters=request.parameters
			evidence.expected="finite numerical evaluation within declared bounds"
			found[field]=evidence
		sampled+=1
		if found.size()>=32:break
	var relationships: Dictionary=_relationship_report(checked) if found.is_empty() else {"ok":false,"issues":[],"relations":[],"sample_count":0,"coverage":"Deferred because model evaluation failed."}
	var combined: Array=found.values()
	combined.append_array(relationships.issues)
	return {"ok":combined.is_empty(),"issues":combined,"relationships":relationships,"sample_count":sampled,"parameter_strategy":"initial values and each parameter minimum/maximum separately","time_strategy":"uniform samples, visibility/keyframe boundaries, explicit critical times and transitions","limitation":"Finite samples find counterexamples; they do not prove arbitrary expressions or combined parameter extremes."}

static func _surface_numeric_issues(checked: Dictionary) -> Array:
	var issues: Array=[]
	for region_id in checked.spatial_scenes:
		var region: Dictionary=checked.spatial_scenes[region_id]
		for id in region.surfaces:
			var node: Dictionary=region.indexed[id]
			var spec: Dictionary=node.surface
			var size: Array=spec.get("resolution",[16,16])
			var failed:=false
			for row in int(size[1])+1:
				if failed:break
				for column in int(size[0])+1:
					var inputs: Array=[lerpf(float(spec.u[0]),float(spec.u[1]),float(column)/float(size[0])),lerpf(float(spec.v[0]),float(spec.v[1]),float(row)/float(size[1])),PI,TAU]
					for axis in 3:
						var value:=Formula.evaluate(region.surfaces[id][axis],inputs)
						if not value.ok or absf(float(value.get("value",0.)))>100.:
							issues.append({"category":"numerical","code":value.get("code","out_of_range"),"severity":"error","field":str(region_id)+"."+str(id)+".surface."+["x","y","z"][axis],"message":value.get("message","Parametric mesh coordinate exceeds its supported ±100 range; it must not be silently clamped."),"sample_u":inputs[0],"sample_v":inputs[1]})
							failed=true
							break
					if failed:break
	return issues

static func _capability(values: Array[String],value: String) -> void:
	if value not in values:values.append(value)

static func _intervals_overlap(a: Dictionary,b: Dictionary) -> bool:
	return float(a.get("start",0.))<float(b.get("end",INF)) and float(b.get("start",0.))<float(a.get("end",INF))

static func _contrast(a: Color,b: Color) -> float:
	var la:=a.srgb_to_linear().get_luminance()
	var lb:=b.srgb_to_linear().get_luminance()
	return (maxf(la,lb)+.05)/(minf(la,lb)+.05)

static func _uses_measurements(source: String,measurements: Array) -> bool:
	var ids: Array=[]
	for measure: Dictionary in measurements:ids.append(measure.id)
	return Formula.token.search_all(source).any(func(word: RegExMatch):return word.get_string() in ids)

static func _has_motion(raw: Dictionary) -> bool:
	if not raw.get("measurements",[]).is_empty() or not raw.get("cues",[]).is_empty():return true
	for item: Dictionary in raw.objects:
		if item.type=="particles" or not item.get("tracks",{}).is_empty() or item.has("start") or item.has("end"):return true
		for expression in item.get("bindings",{}).values():
			if _uses_time(expression):return true
		if _uses_time(str(item.get("function",""))) or _uses_time(str(item.get("x_function",""))) or _uses_time(str(item.get("shade",{}).get("between",""))):return true
		if item.has("follow") and _uses_time(str(item.follow.progress)):return true
	return false

static func _finite_graph(checked: Dictionary,item: Dictionary) -> bool:
	var script: Script=load("res://scripts/procedural_animation/playback.gd")
	var player: RefCounted=script.new()
	if not player.load_scene(checked.scene):return false
	var minimum:=float(item.get("u_min",0.)) if item.has("x_function") else float(item.get("x_min",-6.28))
	var maximum:=float(item.get("u_max",TAU)) if item.has("x_function") else float(item.get("x_max",6.28))
	for at in [0.,float(checked.scene.duration)*.5,float(checked.scene.duration)]:
		player.seek(at)
		for sample in 9:
			if not player.sample_point(str(item.id),lerpf(minimum,maximum,float(sample)/8.)).is_finite():continue
			return true
	return false

## Bounded samples of the actual timeline, including authored visibility
## transitions and keyframes. This is evidence, not a proof for arbitrary
## continuously evaluated expressions.
static func layout_sample_times(scene: Dictionary) -> Array[float]:
	var duration:=float(scene.duration)
	var samples: Array[float]=[]
	for index in 17:samples.append(duration*float(index)/16.)
	var critical: Array[float]=[]
	var simulation: Dictionary=scene.get("simulation",{})
	var period:=float(simulation.get("period",0.))
	var rate:=float(simulation.get("rate",1.))
	if period>0. and rate>0.:
		# Deliberately include both peaks, zero crossings and intermediate phases
		# for three representative cycles, even when the uniform grid aliases.
		for cycle in 3:
			for phase in 9:
				var at: float=(period*(float(cycle)+float(phase)/8.)-float(simulation.get("offset",0.)))/rate
				if at>=0. and at<=duration:critical.append(at)
	for at in scene.get("critical_times",[]):
		for offset in [-.001,0.,.001]:critical.append(clampf(float(at)+float(offset),0.,duration))
	for transition in scene.get("transitions",[]):
		for offset in [-.001,0.,.001]:critical.append(clampf(float(transition.at)+float(offset),0.,duration))
	for object: Dictionary in scene.objects:
		for field in ["start","end"]:
			if object.has(field):
				var at:=float(object[field])
				for offset in [-.001,0.,.001]:
					critical.append(clampf(at+float(offset),0.,duration))
		for channel in object.get("tracks",{}):
			for keyframe in object.tracks[channel]:
				critical.append(clampf(float(keyframe[0]),0.,duration))
	critical.sort()
	if not critical.is_empty():
		for index in mini(48,critical.size()):
			var at:=critical[roundi(float(index)*float(critical.size()-1)/float(maxi(1,mini(48,critical.size())-1)))]
			if at not in samples:samples.append(at)
	samples.sort()
	return samples

## Check transformed moving labels with actual font bounds. An explicit
## 2D camera or a clip group can deliberately crop artwork; its frames are
## reviewed separately rather than guessing the author's intent here.
static func _animated_label_bounds_issues(checked: Dictionary) -> Array:
	var issues: Array=[]
	if not str(checked.camera_id).is_empty():return issues
	var playback_script: Script=load("res://scripts/procedural_animation/playback.gd")
	var player: RefCounted=playback_script.new()
	if not player.load_scene(checked.scene):return issues
	var candidates: Array=[]
	for item: Dictionary in checked.scene.objects:
		if (item.type!="text" and not item.has("connection")) or _static_placement(item,player.objects):continue
		var parent:=str(item.get("parent",""))
		var clipped:=false
		while not parent.is_empty():
			var group: Dictionary=player.objects[parent]
			if group.has("clip"):
				clipped=true
				break
			parent=str(group.get("parent",""))
		if not clipped:candidates.append(item)
	if candidates.is_empty():return issues
	var stage:=Rect2(0.,76.,960.,427.).grow(2.)
	var failed: Dictionary={}
	for at in layout_sample_times(checked.scene):
		player.seek(at)
		for item: Dictionary in candidates:
			if failed.has(item.id) or not player.visible_at_time(item) or player.property(item,"progress")<=.001:continue
			var pose: Dictionary=player.object_pose(item)
			if float(pose.alpha)<.15:continue
			var bounds: Rect2=(pose.transform as Transform2D)*(player.visual_bounds(item) as Rect2)
			if bounds.has_area() and not stage.encloses(bounds):
				failed[item.id]=true
				var label: bool=item.type=="text"
				var subject: String="label" if label else "connection"
				issues.append({"category":"visual","field":str(item.id),"code":"moving_label_clipping" if label else "moving_connection_clipping","time":at,"message":"Moving %s clips outside the readable artwork at %.3fs. Reposition the anchor or reserve room along the full trajectory."%[subject,at]})
	return issues

static func _static_bounds_issues(checked: Dictionary) -> Array:
	var issues: Array=[]
	# Camera movement and intentional clipping can admit offstage objects.
	# Their visible composition needs frame-sequence review; do not pretend
	# a few samples prove bounds for an arbitrary mathematical trajectory.
	if not str(checked.camera_id).is_empty():return issues
	var playback_script: Script=load("res://scripts/procedural_animation/playback.gd")
	var player: RefCounted=playback_script.new()
	if not player.load_scene(checked.scene):return issues
	var stage:=Rect2(0.,76.,960.,427.)
	for item: Dictionary in checked.scene.objects:
		if item.type in ["group","camera"] or not _static_placement(item,player.objects):continue
		var pose: Dictionary=player.object_pose(item)
		var bounds: Rect2=(pose.transform as Transform2D)*(player.visual_bounds(item) as Rect2)
		if not bounds.has_area():bounds=bounds.grow(maxf(2.,float(item.get("stroke",3.))))
		# A backing plane may deliberately extend to every cropped edge.
		if item.type=="rectangle" and bounds.encloses(stage):continue
		if not stage.encloses(bounds):issues.append({"category":"visual","field":str(item.id),"message":"Authored geometry extends outside the visible 960 by427 artwork region (y76..503)."})
	return issues

static func _static_placement(item: Dictionary,objects: Dictionary) -> bool:
	if item.has("follow") or item.has("anchor") or item.has("clip") or item.has("route") or item.has("connection"):return false
	for field in ["x","y","width","height","radius","rotation","scale","font","points"]:
		if item.get("bindings",{}).has(field) or item.get("tracks",{}).has(field):return false
	var parent:=str(item.get("parent",""))
	return parent.is_empty() or _static_placement(objects[parent],objects)
