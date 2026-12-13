extends RefCounted
## Compile-time construction; every expanded object still passes Document.
const Formula=preload("res://scripts/procedural_animation/formula.gd")
const Authoring=preload("res://scripts/procedural_animation/authoring_normalization.gd")
const Geometry=preload("res://scripts/procedural_animation/construction_geometry.gd")
const MAX_OBJECTS:=96
const MAX_BYTES:=32000
const MAX_ACTIONS:=96
const KINDS:=["rectangle","round_rect","spatial","ellipse","circle","polygon","path","line","arrow","text","equation","graph","particles","group","camera","point","arc","grid","coil","component","value","table"]
const GROUP_FIELDS:=["id","x","y","rotation","scale","alpha","parent","origin","pivot","sockets","anchor","follow","clip","layer","start","end","bindings","tracks","track_easing","easing"]
const META_FIELDS:=["id","type","parent","text","notation","color","fill","points","function","x_function","x_label","y_label","legend","plot_style","equal_axes","data_series","shade","count","bindings","tracks","dash","easing","layer","start","end","motion","closed","carrier","follow","anchor","symbol","unit","precision","cells","clip","origin","pivot","sockets","curve","spatial","curve_mode","paint","marker","route","outline_color","outline_width","label_background","label_padding","arrowhead","progress_mode","trajectory","track_easing","cursor_mode","model","quantity","connection","label_orientation","presentation_group","graph"]
const DEFAULTS:={"x":0.,"y":0.,"width":120.,"height":72.,"rotation":0.,"scale":1.,"alpha":1.,"stroke":3.,"progress":1.,"font":30.,"radius":18.,"x_min":-6.28,"x_max":6.28,"y_min":-1.5,"y_max":1.5,"u_min":0.,"u_max":TAU,"rate":.2,"phase":0.,"amplitude":.15,"value":0.,"angle_start":0.,"angle_end":360.,"turns":6.,"secondary_turns":4.,"rows":4.,"columns":8.,"jitter":0.,"closed_state":1.,"cursor":0.,"polarity":0.}
static var id_pattern:=RegEx.create_from_string("^[A-Za-z][A-Za-z0-9_]{0,23}$")
static var param_pattern:=RegEx.create_from_string("^[a-z][a-z0-9_]{0,23}$")
static var placeholder:=RegEx.create_from_string("\\$\\{([a-z][a-z0-9_]*)\\}")

static func supported_capabilities() -> Array:
	return ["procedural_construction","inline_asset_recipes","construction_patterns","procedural_profiles","compiled_actions","construction_source_map"]

static func prompt_schema() -> String:
	return """construction:{recipes:{name:{parameters:{length:120},parts,actions?}},parts,actions,style?:{color,fill,stroke:3,font:24}}; parts/actions are arrays. Parts: ordinary object; recipe {id,use:'name',args:{length:160},x,y,...}; repeat {id,repeat:{kind,count,...},parts}; shape {id,shape:{kind,...},x,y,...}. Groups accept children; raw objects coexist.
Recipes<=16, parameters<=12 literal numbers/strings/bools. '$length' substitutes typed values; '=length/2' computes safe arithmetic; '${length}' interpolates runtime formulas. Repeats also expose i,n,row,col. Runtime quantities use derived/bindings. Unknown args reject.
Repeats: line count/step:[dx,dy]; grid count/columns/step:[dx,dy]; radial count/radius/start_angle:0/angle_span:360/orient:true/include_end:false; path count/points:[[x,y],...]/from:0/to:1/orient:true uses equal arc length. Recipe IDs become instance_localid; repeat copy groups id_0,..., children id_0_localid. Local references resolve within recipe/repeat; '/id' selects global. IDs<=24 chars after expansion.
Shapes generate vertices: regular_polygon sides/radius/angle:-90; star points/radius/inner_radius; gear teeth:3..16/radius/depth (schematic); spiral radius/inner_radius/turns:.125..8/angle/samples:8..64; spring length/amplitude/turns:1..12/samples:8..64 (>=4 per turn+1).
Actions:{op,target,at?,duration?,...}; defaults at0, duration=remaining scene. move to:[x,y]; rotate to:degrees; tween property/to:number; reveal alpha0->1; draw progress0->1; spin rate:degrees/sec; oscillate property,amplitude,period:seconds,phase:degrees. move/rotate/tween allow from/easing:'smooth'|'linear'; reveal/draw allow to. spin/oscillate clock:'t'|'sim_t'. Oscillation centers on static property; holds initial phase before at, final phase after duration. Recipe targets are local. Sequential same-channel actions must join continuously with matching easing; overlaps/raw binding-track conflicts reject. Total<=96 objects/32KB including composition; composition uses expanded IDs."""

static func _fail(field: String,message: String,code: String="construction_authoring") -> Dictionary:
	var full: String="construction: "+field+": "+message
	return {"ok":false,"error":full,"errors":[full],"issues":[{"category":"structural","severity":"error","code":code,"field":field,"object_id":"","message":message,"repair_scope":[field]}],"repairs":[]}

static func _id(value: Variant) -> bool:
	return value is String and id_pattern.search(value)!=null

static func _unknown(value: Dictionary,fields: Array,path: String) -> Dictionary:
	for key in value:
		if key not in fields:return _fail(path+"."+str(key),"Unknown construction field: "+str(key))
	return {"ok":true}

static func _scalar(value: Variant) -> bool:
	return Geometry.number(value,-5000.,5000.) or value is bool or value is String and value.length()<=160 and not value.begins_with("=") and not value.begins_with("$")

static func _compatible(value: Variant,default_value: Variant) -> bool:
	if default_value is int or default_value is float:return Geometry.number(value,-5000.,5000.)
	return typeof(value)==typeof(default_value) and _scalar(value)

static func _resolve(value: Variant,environment: Dictionary,state: Dictionary,path: String,depth: int=0) -> Dictionary:
	if depth>16:return _fail(path,"Construction value exceeds the nesting limit.")
	if value is Array:
		var result: Array=[]
		for index in value.size():
			var resolved: Dictionary=_resolve(value[index],environment,state,path+"["+str(index)+"]",depth+1)
			if not resolved.ok:return resolved
			result.append(resolved.value)
		return {"ok":true,"value":result}
	if value is Dictionary:
		var result: Dictionary={}
		for key in value:
			if not key is String:return _fail(path,"Construction object keys must be strings.")
			var resolved: Dictionary=_resolve(value[key],environment,state,path+"."+key,depth+1)
			if not resolved.ok:return resolved
			result[key]=resolved.value
		return {"ok":true,"value":result}
	if not value is String:return {"ok":true,"value":value}
	var source: String=value
	if source.begins_with("$") and param_pattern.search(source.substr(1))!=null:
		var name: String=source.substr(1)
		if not environment.has(name):return _fail(path,"Unknown construction parameter: "+name)
		return {"ok":true,"value":environment[name]}
	for found in placeholder.search_all(source):
		var name: String=found.get_string(1)
		if not environment.has(name):return _fail(path,"Unknown construction parameter: "+name)
		source=source.replace(found.get_string(),str(environment[name]))
	if not source.begins_with("="):return {"ok":true,"value":source}
	var names:=PackedStringArray()
	var inputs: Array=[]
	for key in environment:
		if environment[key] is int or environment[key] is float:
			names.append(str(key));inputs.append(float(environment[key]))
	var expression: String=source.substr(1)
	var cache_key: String=",".join(names)+":"+expression
	var program: Expression=state.expressions.get(cache_key)
	if program==null:
		var diagnosis: Dictionary=Formula.diagnose(expression,names)
		if not diagnosis.ok:return _fail(path,"Invalid construction expression: "+str(diagnosis.message))
		program=diagnosis.program;state.expressions[cache_key]=program
	var evaluated: Dictionary=Formula.evaluate(program,inputs)
	if not evaluated.ok:return _fail(path,"Construction expression failed: "+str(evaluated.message))
	return {"ok":true,"value":evaluated.value}

static func _references(parts: Variant,result: Array,depth: int=0) -> bool:
	if not parts is Array or parts.size()>MAX_OBJECTS or depth>4:return false
	for part in parts:
		if not part is Dictionary:return false
		if part.has("use"):
			if not part.use is String:return false
			if part.use not in result:result.append(part.use)
		for field in ["children","parts"]:
			if part.has(field) and not _references(part[field],result,depth+1):return false
	return true

static func _cycle(name: String,dependencies: Dictionary,trail: Array,finished: Dictionary) -> bool:
	if finished.has(name):return false
	if name in trail:return true
	var next: Array=trail.duplicate();next.append(name)
	for target in dependencies[name]:
		if _cycle(str(target),dependencies,next,finished):return true
	finished[name]=true
	return false

static func _validate_recipes(recipes: Variant) -> Dictionary:
	if not recipes is Dictionary or recipes.size()>16:return _fail("construction.recipes","Use at most 16 inline recipes.")
	var dependencies: Dictionary={}
	for name in recipes:
		var recipe: Variant=recipes[name]
		if not _id(name) or not recipe is Dictionary:return _fail("construction.recipes."+str(name),"Recipe must have a valid name and object definition.")
		var known: Dictionary=_unknown(recipe,["parameters","parts","actions"],"construction.recipes."+str(name))
		if not known.ok:return known
		var parameters: Variant=recipe.get("parameters",{})
		if not parameters is Dictionary or parameters.size()>12:return _fail("construction.recipes."+str(name)+".parameters","Use at most 12 literal construction parameters.")
		for key in parameters:
			if not key is String or param_pattern.search(key)==null or key in ["i","n","row","col","pi","tau"] or key in Formula.FUNCTIONS or not _scalar(parameters[key]):return _fail("construction.recipes."+str(name)+".parameters."+str(key),"Parameter names must be non-reserved lowercase IDs and defaults finite literal scalars.")
		var references: Array=[]
		if not _references(recipe.get("parts"),references) or recipe.parts.is_empty():return _fail("construction.recipes."+str(name)+".parts","Recipe parts must be a nonempty bounded array with at most four nested groups.")
		for reference in references:
			if not recipes.has(reference):return _fail("construction.recipes."+str(name),"Unknown nested recipe: "+str(reference))
		if not recipe.get("actions",[]) is Array or recipe.get("actions",[]).size()>32:return _fail("construction.recipes."+str(name)+".actions","Recipe actions must be an array of at most 32 instructions.")
		dependencies[name]=references
	var finished: Dictionary={}
	for name in recipes:
		if _cycle(str(name),dependencies,[],finished):return _fail("construction.recipes."+str(name),"Recursive recipe dependency.","construction_cycle")
	return {"ok":true}

static func _scope(parts: Array,prefix: String,environment: Dictionary,state: Dictionary,path: String,depth: int=0) -> Dictionary:
	if depth>4:return _fail(path,"Ordinary groups exceed four nested levels.")
	var names: Dictionary={}
	for index in parts.size():
		var part: Variant=parts[index]
		if not part is Dictionary:return _fail(path+"["+str(index)+"]","Each construction part must be an object.")
		var resolved: Dictionary=_resolve(part.get("id"),environment,state,path+"["+str(index)+"].id")
		if not resolved.ok:return resolved
		var id: Variant=resolved.value
		if not _id(id) or not _id(prefix+str(id)):return _fail(path+"["+str(index)+"].id","Use an ID starting with a letter and at most 24 characters AFTER instance prefixes.")
		if names.has(id):return _fail(path,"Duplicate local ID: "+str(id),"construction_duplicate")
		names[id]=prefix+str(id)
		if part.has("children"):
			if not part.children is Array:return _fail(path+"["+str(index)+"].children","children must be an array.")
			var child_scope: Dictionary=_scope(part.children,prefix,environment,state,path+"["+str(index)+"].children",depth+1)
			if not child_scope.ok:return child_scope
			for key in child_scope.names:
				if names.has(key):return _fail(path,"Duplicate local ID: "+str(key),"construction_duplicate")
				names[key]=child_scope.names[key]
	return {"ok":true,"names":names}

static func _reference(raw: Variant,scopes: Array) -> Variant:
	if not raw is String:return raw
	if raw.begins_with("/"):return raw.substr(1)
	for index in range(scopes.size()-1,-1,-1):
		if scopes[index].has(raw):return scopes[index][raw]
	return raw

static func _map_references(part: Dictionary,scopes: Array) -> void:
	for key in ["parent","route"]:
		if part.has(key):part[key]=_reference(part[key],scopes)
	for entry in [["anchor","to"],["follow","path"]]:
		if part.get(entry[0]) is Dictionary and part[entry[0]].has(entry[1]):part[entry[0]][entry[1]]=_reference(part[entry[0]][entry[1]],scopes)
	if part.get("connection") is Dictionary:
		for key in ["from","to"]:
			if part.connection.get(key) is Dictionary and part.connection[key].has("object"):part.connection[key].object=_reference(part.connection[key].object,scopes)

static func _emit(part: Dictionary,state: Dictionary,path: String) -> Dictionary:
	if state.objects.size()>=MAX_OBJECTS:return _fail(path,"Expanded construction exceeds the 96-object scene budget.","construction_budget")
	if not _id(part.get("id")) or state.indexed.has(part.id):return _fail(path,"Duplicate or invalid expanded ID: "+str(part.get("id")),"construction_duplicate")
	state.objects.append(part);state.indexed[part.id]=part;state.source_map[part.id]=path
	return {"ok":true}

static func _queue_actions(raw: Variant,environment: Dictionary,scopes: Array,state: Dictionary,path: String) -> Dictionary:
	if not raw is Array or raw.size()>MAX_ACTIONS:return _fail(path,"Actions must be a bounded array.")
	for index in raw.size():
		if state.actions.size()>=MAX_ACTIONS:return _fail(path,"Expanded actions exceed 96 instructions.","construction_budget")
		var resolved: Dictionary=_resolve(raw[index],environment,state,path+"["+str(index)+"]")
		if not resolved.ok:return resolved
		if not resolved.value is Dictionary:return _fail(path,"Each action must be an object.")
		var action: Dictionary=resolved.value
		action.target=_reference(action.get("target"),scopes)
		state.actions.append({"action":action,"path":path+"["+str(index)+"]"})
	return {"ok":true}

static func _style(part: Dictionary,style: Dictionary) -> void:
	if part.type in ["group","camera","spatial"]:return
	var text: bool=part.type in ["text","value","equation"]
	if not part.has("color"):part.color=style.get("color","e2edf4" if text else "82c8dc")
	if not part.has("stroke") and not text:part.stroke=style.get("stroke",3.)
	if text and not part.has("font"):part.font=style.get("font",24.)
	if style.has("fill") and not part.has("fill") and part.type in ["rectangle","round_rect","ellipse","circle","polygon"]:part.fill=style.fill

static func _parts(raw: Variant,prefix: String,parent: String,environment: Dictionary,outer_scopes: Array,state: Dictionary,path: String,depth: int=0,strict_parent: bool=false) -> Dictionary:
	if not raw is Array or raw.size()>MAX_OBJECTS or depth>4:return _fail(path,"Parts must be a bounded array within four levels of parent groups.")
	var declared: Dictionary=_scope(raw,prefix,environment,state,path)
	if not declared.ok:return declared
	var scopes: Array=outer_scopes.duplicate();scopes.append(declared.names)
	for index in raw.size():
		var location: String=path+"["+str(index)+"]"
		var source: Dictionary=raw[index]
		var part: Dictionary={}
		for key in source:
			if key in ["children","parts"]:continue
			var resolved: Dictionary=_resolve(source[key],environment,state,location+"."+str(key))
			if not resolved.ok:return resolved
			part[key]=resolved.value
		part.id=declared.names[part.id]
		_map_references(part,scopes)
		if not parent.is_empty() and not (part.get("type")=="particles" and part.has("route")):
			# Flat recipe members may name another group in the same instance.
			# Explicit children, however, cannot escape their declared container.
			if part.has("parent") and part.parent!=parent and (strict_parent or part.parent not in declared.names.values()):return _fail(location+".parent","An explicit child must keep its container; flat recipe parents must be in the same instance.")
			if not part.has("parent"):part.parent=parent
		if part.has("use"):
			var known: Dictionary=_unknown(part,GROUP_FIELDS+["use","args"],location)
			if not known.ok:return known
			if source.has("children"):return _fail(location+".children","Recipe instances cannot override children.")
			if source.has("parts"):return _fail(location+".parts","Recipe instances cannot override parts.")
			if not part.use is String or not state.recipes.has(part.use):return _fail(location+".use","Recipe must exist.")
			var name: String=part.use
			var recipe: Dictionary=state.recipes[name]
			var args: Variant=part.get("args",{})
			var parameters: Dictionary=recipe.get("parameters",{})
			if not args is Dictionary:return _fail(location+".args","Recipe arguments must be an object.")
			known=_unknown(args,parameters.keys(),location+".args")
			if not known.ok:return known
			var local: Dictionary=environment.duplicate()
			for key in parameters:
				var value: Variant=args.get(key,parameters[key])
				if not _compatible(value,parameters[key]):return _fail(location+".args."+str(key),"Recipe argument must match the literal default's type and bounds.")
				local[key]=value
			part.erase("use");part.erase("args");part.type="group"
			var emitted: Dictionary=_emit(part,state,location)
			if not emitted.ok:return emitted
			var child_prefix: String=str(part.id)+"_"
			var expanded: Dictionary=_parts(recipe.parts,child_prefix,str(part.id),local,scopes,state,"construction.recipes."+name+".parts@"+str(part.id),depth+1)
			if not expanded.ok:return expanded
			var queued: Dictionary=_queue_actions(recipe.get("actions",[]),local,expanded.scopes,state,"construction.recipes."+name+".actions@"+str(part.id))
			if not queued.ok:return queued
		elif part.has("repeat"):
			var known: Dictionary=_unknown(part,GROUP_FIELDS+["repeat"],location)
			if not known.ok:return known
			if source.has("children"):return _fail(location+".children","Repeat groups use parts, not children.")
			if not source.get("parts") is Array or source.parts.is_empty():return _fail(location+".parts","Repeat groups need nonempty parts.")
			var pattern: Dictionary=Geometry.pattern(part.repeat)
			if not pattern.ok:return _fail(location+".repeat",str(pattern.error))
			part.erase("repeat");part.type="group"
			var emitted: Dictionary=_emit(part,state,location)
			if not emitted.ok:return emitted
			for pose in pattern.poses:
				var copy_id: String=str(part.id)+"_"+str(pose.i)
				var copied: Dictionary=_emit({"id":copy_id,"type":"group","parent":part.id,"x":pose.x,"y":pose.y,"rotation":pose.rotation},state,location+".repeat["+str(pose.i)+"]")
				if not copied.ok:return copied
				var local: Dictionary=environment.duplicate()
				for key in ["i","n","row","col"]:local[key]=pose[key]
				var expanded: Dictionary=_parts(source.parts,copy_id+"_",copy_id,local,scopes,state,location+".parts@"+copy_id,depth+2)
				if not expanded.ok:return expanded
		else:
			if source.has("parts"):return _fail(location+".parts","Primitive groups use children, not parts.")
			var known: Dictionary=_unknown(part,META_FIELDS+Authoring.NUMERIC_FIELDS+["shape"],location)
			if not known.ok:return known
			if part.has("shape"):
				if ["points","curve","trajectory"].any(func(key):return part.has(key)):return _fail(location,"A procedural shape cannot also supply independent geometry.")
				var profile: Dictionary=Geometry.profile(part.shape)
				if not profile.ok:return _fail(location+".shape",str(profile.error))
				if part.has("type") and part.type!=profile.type:return _fail(location+".type","Explicit type conflicts with the procedural shape.")
				part.erase("shape");part.type=profile.type;part.points=profile.points
			if part.get("type") not in KINDS:return _fail(location+".type","Primitive needs a supported type or a procedural shape.")
			_style(part,state.style)
			var emitted: Dictionary=_emit(part,state,location)
			if not emitted.ok:return emitted
			if source.has("children"):
				if part.type!="group":return _fail(location+".children","Only group primitives can contain children.")
				var expanded: Dictionary=_parts(source.children,prefix,str(part.id),environment,scopes,state,location+".children",depth+1,true)
				if not expanded.ok:return expanded
	return {"ok":true,"scopes":scopes}

static func _channel(part: Dictionary,channel: String,state: Dictionary,path: String,continuous: bool=false) -> Dictionary:
	if not DEFAULTS.has(channel):return _fail(path+".property","Action names an unsupported numeric property: "+channel)
	for field in ["bindings","tracks"]:
		if not part.get(field,{}) is Dictionary:return _fail(str(state.source_map.get(part.id,path))+"."+field,"Existing "+field+" must be an object.")
	var key: String=str(part.id)+":"+channel
	if part.get("bindings",{}).has(channel) or part.get("tracks",{}).has(channel) and not state.channels.has(key):return _fail(path,"Action conflicts with an explicitly authored binding/track on "+key,"construction_channel_conflict")
	if continuous and state.channels.has(key):return _fail(path,"Continuous motion cannot overwrite another action on "+key,"construction_channel_conflict")
	if not Geometry.number(part.get(channel,DEFAULTS[channel]),-5000.,5000.):return _fail(str(state.source_map.get(part.id,path))+"."+channel,"Action needs a finite numeric initial property on "+key)
	return {"ok":true,"key":key,"initial":float(part.get(channel,DEFAULTS[channel]))}

static func _tween(part: Dictionary,channel: String,to: Variant,from: Variant,at: float,duration: float,easing: String,state: Dictionary,path: String) -> Dictionary:
	var checked: Dictionary=_channel(part,channel,state,path)
	if not checked.ok:return checked
	if not Geometry.number(to,-5000.,5000.):return _fail(path+".to","Action endpoint must be a finite number within ±5000.")
	if from!=null and not Geometry.number(from,-5000.,5000.):return _fail(path+".from","Action starting point must be a finite number within ±5000.")
	var key: String=checked.key
	var previous: Dictionary=state.channels.get(key,{})
	var initial: float=float(previous.get("value",checked.initial))
	if from!=null:
		if not previous.is_empty() and not is_equal_approx(float(from),initial):return _fail(path+".from","Sequential actions must meet continuously on "+key)
		initial=float(from)
	if not previous.is_empty() and at<float(previous.end)-.0000001:return _fail(path+".at","Overlapping actions on "+key,"construction_channel_conflict")
	if not previous.is_empty() and easing!=previous.easing:return _fail(path+".easing","Inconsistent channel easing on "+key,"construction_channel_conflict")
	var tracks: Dictionary=part.get("tracks",{})
	var frames: Array=tracks.get(channel,[])
	if frames.is_empty():frames.append([0.,initial])
	if at>float(frames[-1][0]):frames.append([at,initial])
	frames.append([at+duration,float(to)])
	if frames.size()>24:return _fail(path,"Actions exceed the 24-keyframe channel budget.","construction_budget")
	tracks[channel]=frames;part.tracks=tracks
	var easings: Variant=part.get("track_easing",{})
	if not easings is Dictionary:return _fail(str(state.source_map.get(part.id,path))+".track_easing","track_easing must be an object.")
	if easings.has(channel) and easings[channel]!=easing:return _fail(path+".easing","Action conflicts with explicit channel easing.")
	easings[channel]=easing;part.track_easing=easings
	state.channels[key]={"end":at+duration,"value":float(to),"easing":easing}
	return {"ok":true}

static func _actions(state: Dictionary,duration: float) -> Dictionary:
	# Scheduling is declarative; input array order is not a hidden dependency.
	# Keep source paths intact so a sorted instruction still reports its author.
	for entry in state.actions:
		if not Geometry.number(entry.action.get("at",0.),0.,duration):return _fail(str(entry.path)+".at","Action start must be within the scene.")
	state.actions.sort_custom(func(a,b):return float(a.action.get("at",0.))<float(b.action.get("at",0.)))
	for entry in state.actions:
		var action: Dictionary=entry.action
		var path: String=entry.path
		var op: String=str(action.get("op",""))
		var fields: Array=["op","target","at","duration"]
		match op:
			"move","rotate":fields.append_array(["to","from","easing"])
			"tween":fields.append_array(["property","to","from","easing"])
			"reveal","draw":fields.append_array(["to","easing"])
			"spin":fields.append_array(["rate","clock"])
			"oscillate":fields.append_array(["property","amplitude","period","phase","clock"])
			_:return _fail(path+".op","Unknown construction action: "+op)
		var known: Dictionary=_unknown(action,fields,path)
		if not known.ok:return known
		if not action.get("target") is String or not state.indexed.has(action.target):return _fail(path+".target","Action needs an existing target ID.")
		if not Geometry.number(action.get("at",0.),0.,duration):return _fail(path+".at","Action start must be within the scene.")
		var at: float=float(action.get("at",0.))
		if not Geometry.number(action.get("duration",duration-at),.000001,duration-at):return _fail(path+".duration","Action duration must be positive and end within the scene.")
		var span: float=float(action.get("duration",duration-at))
		var part: Dictionary=state.indexed[action.target]
		if op=="draw" and part.type not in ["round_rect","ellipse","circle","point","arc","line","arrow","path","polygon","text","equation","graph"]:return _fail(path,"draw requires traced geometry, text or a graph; use reveal for whole groups, filled objects, components and tables.")
		var easing: String=str(action.get("easing","smooth"))
		if easing not in ["smooth","linear"]:return _fail(path+".easing","Action easing must be smooth or linear.")
		if op in ["spin","oscillate"]:
			var channel: String="rotation" if op=="spin" else str(action.get("property","rotation"))
			var checked: Dictionary=_channel(part,channel,state,path,true)
			if not checked.ok:return checked
			if action.get("clock","t") not in ["t","sim_t"]:return _fail(path+".clock","Action clock must be t or sim_t.")
			var time: String="clampf("+str(action.get("clock","t"))+"-"+str(at)+",0,"+str(span)+")"
			var formula: String=str(checked.initial)
			if op=="spin":
				if not Geometry.number(action.get("rate"),-5000.,5000.):return _fail(path+".rate","spin needs rate in degrees/second.")
				formula+="+("+str(action.rate)+")*"+time
			else:
				if not Geometry.number(action.get("amplitude"),0.,5000.):return _fail(path+".amplitude","oscillate needs nonnegative amplitude.")
				if not Geometry.number(action.get("period"),.001,180.):return _fail(path+".period","oscillate needs a positive period in seconds.")
				if not Geometry.number(action.get("phase",0.),-3600.,3600.):return _fail(path+".phase","oscillate phase must be bounded degrees.")
				formula+="+"+str(action.amplitude)+"*sin(tau*"+time+"/"+str(action.period)+"+"+str(deg_to_rad(float(action.get("phase",0.))))+")"
			var bindings: Dictionary=part.get("bindings",{});bindings[channel]=formula;part.bindings=bindings
			state.channels[checked.key]={"end":duration,"value":checked.initial,"easing":"continuous"}
		elif op=="move":
			if not Geometry.pair(action.get("to")):return _fail(path+".to","move needs to:[x,y].")
			if action.has("from") and not Geometry.pair(action.from):return _fail(path+".from","move starting point must be from:[x,y].")
			for index in 2:
				var result: Dictionary=_tween(part,["x","y"][index],action.to[index],action.from[index] if action.has("from") else null,at,span,easing,state,path)
				if not result.ok:return result
		else:
			var channel: String={"rotate":"rotation","reveal":"alpha","draw":"progress"}.get(op,str(action.get("property","")))
			var initial: Variant=0. if op in ["reveal","draw"] else action.get("from")
			var to: Variant=action.get("to",1. if op in ["reveal","draw"] else null)
			if op in ["reveal","draw"] and not Geometry.number(to,0.,1.):return _fail(path+".to","Reveal/draw endpoints must stay within 0..1.")
			var result: Dictionary=_tween(part,channel,to,initial,at,span,easing,state,path)
			if not result.ok:return result
	return {"ok":true}

static func _authored_count(parts: Variant) -> int:
	if not parts is Array:return 0
	var count: int=parts.size()
	for part in parts:
		if part is Dictionary:count+=_authored_count(part.get("children",[]))+_authored_count(part.get("parts",[]))
	return count

static func expand(source: Variant) -> Dictionary:
	if not source is Dictionary:return _fail("construction","Scene must be an object.")
	if not source.has("construction"):return {"ok":true,"scene":source.duplicate(true),"repairs":[],"metrics":{},"source_map":{}}
	var source_bytes: int=JSON.stringify(source).to_utf8_buffer().size()
	if source_bytes>MAX_BYTES:return _fail("construction","Authored scene exceeds 32KB before expansion.","construction_budget")
	if not Geometry.number(source.get("version"),2.,2.) or not Geometry.number(source.get("duration"),1.,180.):return _fail("construction","Construction requires V2 and a finite 1..180-second duration.")
	var spec: Variant=source.construction
	if not spec is Dictionary:return _fail("construction","Construction must be an object.")
	var known: Dictionary=_unknown(spec,["recipes","parts","actions","style"],"construction")
	if not known.ok:return known
	var recipes: Variant=spec.get("recipes",{})
	var recipe_check: Dictionary=_validate_recipes(recipes)
	if not recipe_check.ok:return recipe_check
	var style: Variant=spec.get("style",{})
	if not style is Dictionary:return _fail("construction.style","Style must be an object.")
	known=_unknown(style,["color","fill","stroke","font"],"construction.style")
	if not known.ok:return known
	for field in ["color","fill"]:
		if style.has(field) and (not style[field] is String or not style[field].length() in [6,7,8,9] or not Color.html_is_valid(style[field])):return _fail("construction.style."+field,field+" must be RGB/RGBA hex.")
	if not Geometry.number(style.get("stroke",3.),.5,20.):return _fail("construction.style.stroke","Use stroke0.5..20.")
	if not Geometry.number(style.get("font",24.),18.,80.):return _fail("construction.style.font","Use font18..80.")
	var normalized: Dictionary=Authoring.normalize(source)
	if not normalized.ok:return normalized
	var scene: Dictionary=normalized.scene
	if not scene.get("objects",[]) is Array:return _fail("objects","Raw objects must be an array.")
	var state: Dictionary={"objects":[],"indexed":{},"recipes":recipes,"style":style,"actions":[],"channels":{},"source_map":{},"expressions":{}}
	for index in scene.get("objects",[]).size():
		var emitted: Dictionary=_emit(scene.objects[index],state,"objects["+str(index)+"]")
		if not emitted.ok:return emitted
	var environment: Dictionary={"pi":PI,"tau":TAU}
	var expanded: Dictionary=_parts(spec.get("parts",[]),"","",environment,[],state,"construction.parts")
	if not expanded.ok:return expanded
	var queued: Dictionary=_queue_actions(spec.get("actions",[]),environment,expanded.scopes,state,"construction.actions")
	if not queued.ok:return queued
	var actions: Dictionary=_actions(state,float(scene.duration))
	if not actions.ok:return actions
	scene.erase("construction");scene.objects=state.objects
	var expanded_bytes: int=JSON.stringify(scene).to_utf8_buffer().size()
	if expanded_bytes>MAX_BYTES:return _fail("construction","Expanded scene exceeds the unchanged 32KB V2 budget.","construction_budget")
	var authored_parts: int=_authored_count(spec.get("parts",[]))+_authored_count(source.get("objects",[]))
	for recipe in recipes.values():authored_parts+=_authored_count(recipe.parts)
	var metrics: Dictionary={"source_bytes":source_bytes,"expanded_bytes":expanded_bytes,"authored_parts":authored_parts,"expanded_objects":state.objects.size(),"recipes":recipes.size(),"actions":state.actions.size()}
	var repairs: Array=normalized.repairs
	repairs.append({"code":"procedural_construction","field":"construction","object_id":"","before":metrics.source_bytes,"after":metrics.expanded_bytes,"reason":"Expanded inline recipes, patterns, profiles and actions into canonical V2; source facts and declared laws are unchanged.","metrics":metrics})
	return {"ok":true,"scene":scene,"repairs":repairs,"metrics":metrics,"source_map":state.source_map,"issues":[],"errors":[]}
