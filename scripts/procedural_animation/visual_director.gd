extends RefCounted
## Compact educational director -> the existing validated V2 document.
## No AI coordinates, arbitrary code, or topic-title dispatch. Recipes are
## composable reusable mechanisms, with a generic native assembly fallback.
const Assets=preload("res://scripts/procedural_animation/director_assets.gd")
const Spatial=preload("res://scripts/procedural_animation/semantic_spatial.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const InkLayout=preload("res://scripts/procedural_animation/visual_layout.gd")
const StoryFraming=preload("res://scripts/procedural_animation/visual_story_framing.gd")
const SpatialLayout=preload("res://scripts/procedural_animation/semantic_spatial_layout.gd")
const Formula=preload("res://scripts/procedural_animation/formula.gd")
const Contract=preload("res://scripts/procedural_animation/semantic_authoring_contract.gd")
const Annotations=preload("res://scripts/procedural_animation/semantic_annotations.gd")
const TOOLS=Contract.DIRECTOR_TOOLS
const BEAT_SECONDS:=4.
const MAX_PANELS:=4

static func _fail(field: String,message: String) -> Dictionary:return {"ok":false,"field":field,"error":field+": "+message}
static func _known(d: Dictionary,keys: Array) -> bool:return d.keys().all(func(k):return k in keys)
static func _number(v: Variant,a: float,b: float) -> bool:return Document._number(v,a,b)

static func prompt(request: String) -> String:
	var text:=request.to_lower()
	var electrical:=["electr","current","voltage","circuit","wire","charge","atom","copper","resistor","battery"].any(func(word):return word in text)
	var flow:=electrical or ["flow","pump","fluid","blood","water","rate","pressure","volume","mass"].any(func(word):return word in text)
	var result:="Tools (options are dictionaries): assembly {parts:[{id,shape,size:[w,h,d],inside?,attach?,beside?,side?,rotation?,material?,color?:hex,bindings?:{channel:expression}}],view?:front/side/isometric/top}; shapes box,sphere,cylinder,cone,torus,shell,gear,spring,tube,particles,lathe,extrusion,vector,mesh,surface,human,flower,leaf,insect,vessel,bottle,cell,tree,arch_bridge,lever,hinged_door. Attach to named joints (person.right_hand). Qualified targets: rotate/hinge(axis,by),move/slide(direction:above/below/left/right/front/behind,distance),wave,flap,show/hide. Graph {quantity OR traces:[{quantity,label},...],argument,range:[min,max],x_label,y_label} uses shared model and one common scale; sweep(quantity,to). Ratio {numerator,denominator,result,labels:[3],units:[3]} shows model quantities. Comparison {values:[2 quantities],labels:[2],maximum:stated common positive bound,unit?,label?} shows synchronized bars; sweep declared quantities. "
	if electrical:result+="material_section {material:copper/metal/etc,carrier:electron/packet/particle,lattice:true,label?}; reveal_interior and demonstrate_flow target the panel. particle_structure {positive:illustrative count,negative:illustrative count,label?}. series_circuit {qualitative?:bool,voltage?:declared quantity or stated number,current?,resistance?,energy?,charge?,load:resistor/led/motor,label?}; use qualitative:true when no measurements were supplied. demonstrate_flow and transfer_energy operate the same closed circuit; sweep a declared resistance or increase_resistance on a qualitative circuit. measure_between and reverse_probes show polarity or stated voltage. replacement:true enables replace_load. For ideal circuit drawings use diagram:true; bend_wire,stretch_wire,move_load(direction,distance),trace_node,compare_nodes transform the same connected diagram. "
	if electrical and ["alternating","ac circuit","ac voltage","ac current","sinus","polarity","resistive ac","direct current","dc-to-ac","dc to ac","ac-to-dc","ac to dc"].any(func(word):return word in text):result+="ac_circuit {qualitative?:bool,peak_voltage?:stated V,resistance?:stated ohms,period:illustrative display cycle in seconds (2..8),mode?:dc/ac,rms_current?:stated A,label?}; one connected resistive circuit, source polarity, charge direction and waveform share one clock. Use qualitative:true without supplied measurements. set_mode(target,mode:dc/ac) compares modes in the same circuit; show_waveform reveals its graph. Use continuous intent for oscillation. Do not use for inductive or capacitive phase shifts. "
	if ["gear","belt","pulley","wheel","motor","transmission","crank"].any(func(word):return word in text):result+="transmission {driver_radius,driven_radius,label?}; operate(target,turns) rotates both wheels and the no-slip belt together. "
	if ["piston","pump","cylinder","engine","compress","pressure"].any(func(word):return word in text):result+="piston {label?,material?,fluid:gas/liquid}; operate(target,to:0..1) moves the rigid piston and chamber volume together. "
	if ["beam","cantilever","bend","deflect","structur","balcony"].any(func(word):return word in text):result+="cantilever {material?,deflection_fraction:illustrative small tip deflection/span,label?}; operate(target,to:0..1) deforms fixed beam and moves its tip load together. "
	if ["wave","sound","light","vibration","longitudinal","transverse","seismic","acoust","ripple"].any(func(word):return word in text):result+="wave {mode:transverse/longitudinal,cycles_per_second:0.15..1,wavelength_fraction:0.5..2 of displayed span,amplitude_fraction:0.04..0.2 of span for transverse or 0.05..0.4 of particle spacing for longitudinal,label?}; shows real local oscillation and traveling phase with a highlighted tracer. Use continuous intent, no actions. "
	if ["pendulum","spring","oscillat","vibration","harmonic","period","frequency","restoring"].any(func(word):return word in text):result+="oscillator {mode:pendulum/spring_mass,cycles_per_second:0.15..1,amplitude:3..15 degrees for small-angle pendulum or 0.05..0.25 of equilibrium spring length,label?}; connected components oscillate together. Use continuous intent, no actions. "
	if flow:result+="flux_meter {packets_per_interval:integer,packet_weight:number,interval:seconds,unit:C/L/g/items,continuous?:bool,label?}; true crossing count/timer/average. continuous:true keeps counting during the explanation. Compare different stated rates using distinct fixed experiments. "
	result+="Native beats: shot:front/side/top/isometric, view:closeup. relative_size with inside/attach/beside; joint hierarchies: group,attach,offset:[x,y,z],pivot:[x,y,z]. spin(axis,rate:deg/sec,sustain:true); oscillate(axis,by,cycles:1..4,sustain:true),reciprocate(axis,distance,cycles,sustain:true) repeat at the same cadence in continuous cues. flap(by,sustain:true). Curves: path_spec:{kind:line,from,to}|{kind:arc,radius,axis,angle,segments}|{kind:spline,points,segments,closed}; 3D points; matching morph_path_spec and deform(to:0..1) update tube and tracers. flow(target:tube,rate:cycles/sec,sustain:true) builds tracers; stop_flow(target,hide_tracers?:true) holds phase. stop_spin(target,axis) holds angle. follow(target:part,path:qualified tube,to:0..1,from?,orient?:true) moves an independent assembly. label(target:panel/part,text:short caption). "
	if ["lever","door","hinge","joint","oscillat","vibration","swing","reciproc","assembly"].any(func(word):return word in text):result+="Named joints lever.pivot, hinged_door.hinge; hinge(axis,by) and sustained cycles keep attached parts together even with independent motion. "
	result+="Compose new mechanisms: explode(parent,factor:1.1..3),reassemble; section(mesh,to:-10..10) moves cut:x/y/z; grab(part,carrier:qualified joint),release preserve contact; surface_slide(part,surface:box,direction,distance) keeps face contact. Choose different visual demonstrations when a recipe cannot show the narrated event. "
	if ["flow","fluid","liquid","blood","pipe","tube"].any(func(word):return word in text):result+="Native particles {points:[[x,y,z],...],count,radius} and flow(target:particles,to:0..10) follow their declared path. "
	result+="Native mesh {vertices,triangles,morph_vertices?}; surface {surface:{x,y,z:expressions,u:[min,max],v:[min,max],resolution:[nu,nv]},morph_surface?:{x,y,z}}; deform(to:0..1) uses common topology. Bind numeric transforms to declared model expressions; angles are degrees. "
	return result

static func _mechanism_plot(names: Array,panels: Dictionary) -> bool:
	return names.size()==2 and names.any(func(name):return panels[name].tool=="assembly") and names.any(func(name):return panels[name].tool=="graph")

static func _track(object: Dictionary,channel: String,at: float,v: Variant) -> void:
	var rows: Array=object.get_or_add("tracks",{}).get_or_add(channel,[])
	# Different operations may write one channel at the same logical instant,
	# or insert a hold before an already-authored animation. Last write at an
	# equal time wins; storage order must never depend on operation order.
	for i in rows.size():
		if is_equal_approx(float(rows[i][0]),at):rows[i]=[at,v];return
		if float(rows[i][0])>at:rows.insert(i,[at,v]);return
	rows.append([at,v])

static func _channel_at(object: Dictionary,channel: String,at: float) -> float:
	var value: float=float(object.get(channel,1. if channel in ["alpha","scale","progress"] else 0.))
	var rows: Array=object.get("tracks",{}).get(channel,[])
	if rows.is_empty():return value
	if at<=float(rows[0][0]):return float(rows[0][1])
	for i in range(1,rows.size()):
		if at<=float(rows[i][0]):
			var before: Array=rows[i-1];var after: Array=rows[i]
			var fraction:=inverse_lerp(float(before[0]),float(after[0]),at)
			if object.get("track_easing",{}).get(channel,object.get("easing","smooth"))=="smooth":fraction=smoothstep(0.,1.,fraction)
			return lerpf(float(before[1]),float(after[1]),fraction)
	return float(rows[-1][1])

static func _set_channel(object: Dictionary,channel: String,at: float,v: float) -> void:
	var old:=_channel_at(object,channel,at)
	var keys: Array=object.get("tracks",{}).get(channel,[])
	# Record assignments even when the sampled value already matches. Cues
	# are inserted after operations; a later insertion at an earlier time
	# must not erase this explicit state boundary.
	if at==0.:
		object[channel]=v
		if not keys.is_empty():_track(object,channel,0.,v)
		return
	# A second operation at this boundary replaces its destination, not the
	# earlier hold or the interpolation that led into this boundary.
	for frame in keys:
		if is_equal_approx(float(frame[0]),at):_track(object,channel,at,v);return
	if keys.is_empty():_track(object,channel,0.,old)
	_track(object,channel,maxf(0.,at-.002),old);_track(object,channel,at,v)
static func _show(index: Dictionary,id: String,at: float,visible: bool) -> void:
	if index.has(id) and not index[id].get("bindings",{}).has("alpha"):_set_channel(index[id],"alpha",at,1. if visible else 0.)

static func _detail_time(index: Dictionary,roles: Dictionary,at: float) -> float:
	var id: String=str(roles.get("circuit",""))
	if not index.has(id) or absf(_channel_at(index[id],"x",at))<.001:return at
	_animate(index[id],"x",at,at+.5,0.)
	return at+.5
static func _animate(object: Dictionary,channel: String,at: float,finish: float,v: float) -> void:
	var old:=_channel_at(object,channel,at)
	var keys: Array=object.get("tracks",{}).get(channel,[])
	if keys.is_empty() and at>0.:_track(object,channel,0.,old)
	_track(object,channel,at,old);_track(object,channel,finish,v)

static func _assembly(root: String,panel: Dictionary,beats: Array) -> Dictionary:
	var options: Dictionary=panel.options
	if not _known(options,["parts","view"]):return _fail("assembly","Only named parts and view are accepted.")
	var native_beats:=beats.duplicate(true)
	for beat in native_beats:
		if beat.has("actions"):beat.actions=beat.actions.filter(func(action):return not action is Dictionary or action.get("op") not in ["label","highlight"])
	var made:=Spatial.compile(options,str(panel.id),native_beats,BEAT_SECONDS)
	if not made.ok:return made
	var body: Dictionary={"id":root+"_native","type":"spatial","parent":root,"x":20.,"y":0.,"width":800.,"height":350.,"spatial":made.geometry,"layer":3}
	return {"ok":true,"objects":[body],"main":body.id,"roles":{},"features":["native_spatial_assembly","named_parts","articulated_motion"],"operations":[],"native":made.receipt,"aliases":made.aliases}

static func _graph(root: String,options: Dictionary) -> Dictionary:
	if not _known(options,["quantity","traces","argument","range","x_label","y_label"]) or (not options.get("quantity") is String and not options.get("traces") is Array) or not options.get("argument") is String or not options.get("range") is Array or options.range.size()!=2 or not _number(options.range[0],-5000.,5000.) or not _number(options.range[1],float(options.range[0]),5000.) or float(options.range[1])==float(options.range[0]) or not options.get("x_label") is String or not options.get("y_label") is String:return _fail("graph","Shared graph needs names, finite increasing range and axis labels.")
	# Preserve the outer plot region while giving built-in ticks/axis labels
	# enough physical pixels in the actual 800×350 educational renderer.
	var traces: Array=options.get("traces",[{"quantity":options.get("quantity",""),"label":str(options.get("quantity","")).left(24)}])
	if traces.is_empty() or traces.size()>4:return _fail("graph","Use one to four shared-axis traces.")
	var objects: Array=[];var roles: Dictionary={};var labels: Array=[]
	for i in traces.size():
		var trace: Variant=traces[i]
		if not trace is Dictionary or not _known(trace,["quantity","label"]) or not trace.get("quantity") is String or not trace.get("label") is String or str(trace.label).is_empty() or str(trace.label).length()>24 or trace.label in labels:return _fail("graph","Each trace has a model quantity and unique short legend.")
		labels.append(trace.label)
		var id:=root+"_plot" if i==0 else root+"_plot"+str(i+1)
		var graph: Dictionary={"id":id,"type":"graph","parent":root,"x":35.,"y":15.,"width":770./1.5,"height":320./1.5,"scale":1.5,"model":{"quantity":trace.quantity,"argument":options.argument,"auto_y":true},"x_min":options.range[0],"x_max":options.range[1],"x_label":options.x_label,"y_label":options.y_label,"color":["59e3d0","ffd285","87baff","ff967d"][i],"stroke":4./1.5}
		if traces.size()>1:graph.legend=trace.label
		objects.append(graph);roles[str(trace.quantity)]=id
	return {"ok":true,"objects":objects,"main":root+"_plot","roles":roles,"features":["shared_model_graph","synchronized_cursor","common_scale_comparison"] if traces.size()>1 else ["shared_model_graph","synchronized_cursor"],"operations":[],"graph_traces":objects.map(func(graph):return graph.id)}

static func _build(root: String,panel: Dictionary,beats: Array,first: int,duration: float,visual_story: bool=false) -> Dictionary:
	var opt: Dictionary=panel.options
	match panel.tool:
		"material_section":return Assets.material_section(root,opt)
		"particle_structure":return Assets.particle_structure(root,opt)
		"series_circuit":
			var probes: bool=beats.any(func(beat):return beat.get("actions",[]).any(func(action):return action is Dictionary and str(action.get("target","")).get_slice("/",0)==panel.id and action.get("op") in ["measure_between","reverse_probes"]))
			return Assets.series_circuit(root,opt,probes,visual_story)
		"flux_meter":return Assets.flux_meter(root,opt,float(first)*BEAT_SECONDS,duration)
		"ratio":return Assets.ratio(root,opt)
		"assembly":return _assembly(root,panel,beats)
		"graph":return _graph(root,opt)
		"transmission":return Assets.transmission(root,opt)
		"piston":return Assets.piston(root,opt)
		"comparison":return Assets.comparison(root,opt)
		"cantilever":return Assets.cantilever(root,opt)
		"wave":return Assets.wave(root,opt,float(first)*BEAT_SECONDS)
		"oscillator":return Assets.oscillator(root,opt,float(first)*BEAT_SECONDS)
		"ac_circuit":
			var teach_rms: bool=beats.any(func(beat):return beat.get("focus",[]).any(func(id):return str(id).get_slice("/",0)==panel.id) and RegEx.create_from_string("\\b(rms|root mean square)\\b").search(str(beat.get("say","")).to_lower())!=null)
			var signs: Array=[];var details: Array=[]
			if visual_story:
				for beat in beats:
					if not beat.get("focus",[]).any(func(id):return str(id).get_slice("/",0)==panel.id):continue
					var spoken: String=str(beat.get("say","")).to_lower()
					for kind in ["coupled","power"]:
						if kind not in details and _signal_fraction(spoken,kind)>=0.:details.append(kind)
					for event in _signed_cues(spoken):
						if event.kind=="clear":continue
						for sign_name in event.signs:
							if sign_name not in signs:signs.append(sign_name)
			return Assets.ac_circuit(root,opt,float(first)*BEAT_SECONDS,teach_rms,signs,visual_story,details)
	return _fail("director.tool","Unknown tool.")

static func compile(source: Dictionary,pacing: Dictionary={}) -> Dictionary:
	var spec: Dictionary=source.director
	if not _known(spec,["panels"]) or not spec.get("panels") is Array or spec.panels.is_empty() or spec.panels.size()>MAX_PANELS:return _fail("director.panels","Use one to four named illustration panels.")
	if source.get("objects",[]) is Array and not source.get("objects",[]).is_empty():return _fail("director","Choose director panels or semantic objects, not both.")
	var beats: Array=source.beats.duplicate(true)
	var duration:=float(beats.size())*BEAT_SECONDS
	var panels: Dictionary={};var active: Array=[];var first: Dictionary={}
	for panel in spec.panels:
		if not panel is Dictionary or not _known(panel,["id","tool","options"]) or not panel.get("id") is String or panel.id.is_empty() or panel.id.length()>32 or "/" in panel.id or panels.has(panel.id) or panel.get("tool") not in TOOLS or not panel.get("options",{}) is Dictionary:return _fail("director.panels","Each panel needs unique id, tool and bounded options.")
		var definition: Dictionary=panel.duplicate(true)
		definition.options=panel.get("options",{}).duplicate(true)
		panels[panel.id]=definition
	for i in beats.size():
		var beat: Dictionary=beats[i];var shown: Array=[]
		for id in beat.get("focus",[]):
			if not id is String or not panels.has(id.get_slice("/",0)):return _fail("beats[%d].focus"%i,"Focus a declared panel or native part.")
			var name: String=id.get_slice("/",0)
			if name not in shown:shown.append(name)
			if not first.has(name):first[name]=i
		if shown.is_empty() or shown.size()>2:return _fail("beats[%d].focus"%i,"Focus one panel or two comparison panels.")
		# Rich panels need full-size typography. For numerical comparisons,
		# use the comparison recipe; native assemblies have no external labels.
		if shown.size()==2 and shown.any(func(name):return panels[name].tool not in ["assembly"]) and not _mechanism_plot(shown,panels):return _fail("beats[%d].focus"%i,"Use sequential detailed panels, one comparison recipe, or a native assembly beside its shared-model graph.")
		active.append(shown)
	var paired: Dictionary={}
	for shown in active:
		if _mechanism_plot(shown,panels):
			for name in shown:paired[name]=true
	var model: Variant=source.get("model",{})
	if not model is Dictionary or not _known(model,["parameters","derived","simulation"]):return _fail("model","Use declared shared quantities.")
	var annotation_errors:=Annotations.preflight(beats,model)
	if not annotation_errors.is_empty():
		var first_error: Dictionary=annotation_errors[0]
		return _fail(first_error.field,first_error.message).merged({"issues":annotation_errors},true)
	var scene: Dictionary={"version":2,"title":source.title,"duration":duration,"loop":false,"objects":[]}
	for key in model:scene[key]=model[key].duplicate(true) if model[key] is Dictionary else model[key]
	var index: Dictionary={};var recipes: Dictionary={};var records: Dictionary={};var expected: Array=[];var detail: Array=[]
	var ordinal:=0
	for name in panels:
		if not first.has(name):return _fail("director.panels","Every panel must be used in narration.")
		ordinal+=1
		var root: String="d"+str(ordinal)
		var made:=_build(root,panels[name],beats,int(first[name]),duration,source.get("visual_story",false)==true)
		if not made.get("ok",false):
			var reason: String=str(made.get("error","Invalid illustration."))
			var part_field:=RegEx.create_from_string("^spatial\\.(parts\\[[0-9]+\\]\\.[a-z_]+):").search(reason)
			if part_field!=null:return _fail("director."+str(name)+"."+part_field.get_string(1),reason)
			return _fail("director."+str(name),reason)
		if paired.has(name):
			for item: Dictionary in made.objects:
				if item.id!=made.main and item.id not in made.get("graph_traces",[]):continue
				item.x=0.;item.y=0.
				var object_scale:=float(item.get("scale",1.))
				item.width=(400. if panels[name].tool=="assembly" else 430.)/object_scale
				item.height=(350. if panels[name].tool=="assembly" else 320.)/object_scale
		var group: Dictionary={"id":root,"type":"group","x":60.,"y":98.,"alpha":0.,"scale":1.,"presentation_group":true}
		scene.objects.append(group);index[root]=group
		for item: Dictionary in made.objects:
			if index.has(item.id):return _fail("director","Duplicate runtime identity.")
			scene.objects.append(item);index[item.id]=item
		if made.has("topology"):
			if scene.has("topology"):return _fail("director","One connected circuit network per animation; compare values within it.")
			scene.topology=made.topology
		for parameter in made.get("parameters",{}):
			var parameters: Dictionary=scene.get_or_add("parameters",{})
			if parameters.has(parameter) or scene.get("derived",{}).has(parameter):return _fail("director."+str(name),"Generated parameter conflicts with declared quantity: "+str(parameter))
			parameters[parameter]=made.parameters[parameter].duplicate(true)
		for quantity in made.get("derived",{}):
			var definitions: Dictionary=scene.get_or_add("derived",{})
			if definitions.has(quantity) or scene.get("parameters",{}).has(quantity):return _fail("director."+str(name),"Generated model name conflicts with a declared shared quantity: "+str(quantity))
			definitions[quantity]=made.derived[quantity]
		if made.has("measurements"):
			if panels[name].tool=="flux_meter" and panels[name].options.get("continuous",false):
				var windows: Array=[]
				for i in active.size():
					if name not in active[i]:continue
					var begin:=float(i)*BEAT_SECONDS
					var finish:=begin+BEAT_SECONDS
					if not windows.is_empty() and is_equal_approx(float(windows[-1][1]),begin):windows[-1][1]=finish
					else:windows.append([begin,finish])
				var measured_duration:=0.
				for window in windows:measured_duration+=float(window[1])-float(window[0])
				for measurement in made.measurements:
					if measurement.type in ["crossings","elapsed"]:measurement.windows=windows.duplicate(true)
				index[root+"_timerbar"].bindings.width="210*clampf("+root+"_time/"+str(maxf(.001,measured_duration))+",0,1)"
				made.features.append("visible_experiment_clock")
			scene.get_or_add("measurements",[]).append_array(made.measurements)
		if made.has("expected"):expected.append(made.expected)
		made.root=root;recipes[name]=made;records[name]={"id":root,"body_id":made.main}
		for alias in made.get("aliases",{}):records[alias]={"id":root,"body_id":made.main,"spatial_part":made.aliases[alias]}
		# A provider names the teaching part; the engine resolves its actual
		# geometry. This works for mechanism recipes as well as native parts.
		for role in made.get("roles",{}):
			var id: String=str(made.roles[role])
			if index.has(id):records[str(name)+"/"+str(role)]={"id":root,"body_id":id,"director_role":role}
		for cue in made.get("cues",{}):
			var ids: Array=made.cues[cue]
			if not ids.is_empty() and index.has(ids[0]):records[str(name)+"/"+str(cue)]={"id":root,"body_id":ids[0],"director_role":cue}
		detail.append({"panel":name,"tool":panels[name].tool,"features":made.features,"drawables":made.objects.filter(func(item):return item.type not in ["group","text","value","line","arrow"]).size(),"native":made.get("native",{})})
		# Initial feature visibility is derived from the actual recipe actions.
		var operations: Array=[]
		for beat in beats:
			for action in beat.get("actions",[]):
				if action is Dictionary and action.get("target")==name:operations.append(action.get("op"))
		var roles: Dictionary=made.roles
		made.deferred_interior="reveal_interior" in operations
		if made.deferred_interior:
			_show(index,str(roles.get("interior","")),0.,false)
			if panels[name].tool=="material_section":
				# Reveal the lattice first. A premature flow request must
				# not introduce moving electrons ahead of their spoken cue.
				made.carrier_cue=_first_carrier_cue(beats,active,str(name))
				_show(index,str(roles.get("flow","")),0.,false)
		else:_show(index,str(roles.get("cover","")),0.,false)
		# Counted experiments start when their panel first appears. Their
		# actual carriers must be visible whenever their counters advance,
		# even if a later clause explicitly calls attention to that flow.
		if ("demonstrate_flow" in operations or "connect" in operations) and not made.has("measurements"):_show(index,str(roles.get("flow","")),0.,false)
		if "connect" in operations:
			for id in made.get("topology",{}).get("connections",[]):
				if index.has(id):_set_channel(index[id],"progress",0.,0.)
		made.deferred_connection="connect" in operations
		# In an explicit narrated DC/AC sequence, introduce illustrative
		# carriers on the first flow clause, not during the source introduction.
		# Never defer a counted experiment or change the circuit model.
		if source.get("visual_story",false)==true and panels[name].tool=="ac_circuit":
			var connected_at: int=-1;var flow_at: int=-1
			for j in beats.size():
				for action in beats[j].get("actions",[]):
					if not action is Dictionary or str(action.get("target","")).get_slice("/",0)!=name:continue
					if action.get("op")=="connect" and connected_at<0:connected_at=j
					if action.get("op") in ["demonstrate_flow","transfer_energy"] and flow_at<0:flow_at=j
			made.deferred_flow=connected_at>=0 and flow_at>connected_at
		_show(index,str(roles.get("probes","")),0.,false)
		_show(index,str(roles.get("reverse","")),0.,false)
		_show(index,str(roles.get("energy","")),0.,false)
		if "show_waveform" in operations:
			_show(index,str(roles.get("waveform","")),0.,false)
			index[roles.circuit].x=220.
	for i in beats.size():
		for focus in beats[i].get("focus",[]):
			if "/" in focus and not records.has(focus):return _fail("beats[%d].focus"%i,"Focus a declared panel role or native part.")
	# Pacing may select one of several declared subjects for a short clause.
	# It cannot make an invalid original part reference disappear from the
	# authoring contract merely because a different panel is named first.
	for authored: Dictionary in pacing.get("authored_focuses",[]):
		for focus in authored.get("focus",[]):
			if not records.has(focus):return _fail("beats[%d].focus"%int(authored.expanded_index),"Focus a declared panel role or native part.")
	var introductions:=_prepare_introductions(beats,recipes,active,first,index)
	var sweeps: Dictionary={};var reversed: Dictionary={};var motion_state: Dictionary={};var action_receipts: Array=[]
	var cue_receipts: Array=[];var prior_cues: Dictionary={}
	for i in beats.size():
		var beat: Dictionary=beats[i];var at:=float(i)*BEAT_SECONDS
		var visible: Array=active[i]
		for name in recipes:
			var group: Dictionary=index[recipes[name].root]
			var slot: int=visible.find(name)
			_set_channel(group,"alpha",at,0. if slot<0 else 1.)
			if slot>=0:
				var combined:=_mechanism_plot(visible,panels)
				var split: bool=visible.size()==2 and not combined
				_set_channel(group,"scale",at,.52 if split else 1.)
				var position: float=24.+float(slot)*468. if split else 60.
				if combined:position=35. if panels[name].tool=="assembly" else 475.
				elif paired.has(name):position=280. if panels[name].tool=="assembly" else 265.
				_set_channel(group,"x",at,position)
				_set_channel(group,"y",at,170. if split else 98.)
		_apply_introduction(i,introductions,recipes,index)
		# Compile presentation and physical operations in the same time order.
		# Building every action first and inserting earlier cues afterwards
		# would give the framing/callout state a fictitious future starting pose.
		cue_receipts.append_array(_choreograph_cues(beats,recipes,active,index,i,prior_cues))
		var beat_start:=at
		for scheduled in _action_schedule(beat.get("actions",[]),beat_start):
			var action: Variant=scheduled.action
			at=float(scheduled.at)
			var pace: float=float(scheduled.span)/BEAT_SECONDS
			if not action is Dictionary or not action.get("op") is String:return _fail("beats[%d].actions"%i,"Use a named operation.")
			var op: String=action.op
			if op=="sweep":
				var name: Variant=action.get("quantity")
				var params: Dictionary=scene.get("parameters",{})
				if not name is String or not params.has(name) or not params[name] is Array or params[name].size()!=3 or not _number(action.get("to"),float(params[name][1]),float(params[name][2])):return _fail("beats[%d].sweep"%i,"Sweep a bounded shared parameter.")
				sweeps.get_or_add(name,[]).append({"at":at,"to":float(action.to),"duration":3.68*pace})
				for panel_name in recipes:
					if panels[panel_name].options.get("resistance")==name:_show(index,str(recipes[panel_name].roles.get("flow","")),at,true)
				action_receipts.append({"beat":i+1,"panel":"model","operation":op,"at":at,"end":at+3.68*pace})
				continue
			var target: Variant=action.get("target")
			if not target is String:return _fail("beats[%d].actions"%i,"Operation needs a panel or named part.")
			var name: String=target.get_slice("/",0)
			if not recipes.has(name) or name not in visible:return _fail("beats[%d].actions"%i,"Operate a visible declared panel.")
			if "/" in target and panels[name].tool=="assembly" and op not in ["highlight","label"]:continue
			var recipe: Dictionary=recipes[name]
			var roles: Dictionary=recipe.roles
			# A show/label on a declared part is presentation, not a missing
			# physical operation. Never add a second copy of that geometry.
			if op in ["show","hide","label","highlight"]:
				if not records.has(target):return _fail("beats[%d].actions"%i,"Use a declared panel or role for "+op+".")
				if "/" in target and not records[target].has("spatial_part") and op in ["show","hide"]:
					var role_id: String=records[target].body_id
					if index.has(role_id) and not index[role_id].get("bindings",{}).has("alpha"):
						var premature: bool=recipe.get("deferred_interior",false) and not motion_state.has(name+"_interior") and role_id in [roles.get("interior"),roles.get("flow")]
						if role_id==roles.get("flow") and at<float(recipe.get("carrier_cue",-1.)):premature=true
						if not premature:_show(index,role_id,at,op=="show")
				action_receipts.append({"beat":i+1,"panel":name,"operation":op,"presentation_only":true})
				continue
			if op=="draw" and panels[name].tool=="graph":
				# Shared graph geometry is generated from the actual model.
				# The progressive trace has its own bounded draw channel.
				var graph_ids: Array=recipe.get("graph_traces",[recipe.main])
				if "/" in target and records.has(target):graph_ids=[records[target].body_id]
				for graph_id in graph_ids:
					if motion_state.has(str(graph_id)+"_drawn"):continue
					var graph: Dictionary=index[graph_id]
					if not graph.get("bindings",{}).has("progress"):
						_set_channel(graph,"progress",at,0.)
						_animate(graph,"progress",at,at+3.25*pace,1.)
						motion_state[str(graph_id)+"_drawn"]=true
				action_receipts.append({"beat":i+1,"panel":name,"operation":op,"at":at,"end":at+3.68*pace})
				continue
			if op not in recipe.operations and op not in ["connect","transfer_energy"]:return _fail("beats[%d].actions"%i,"Operation "+op+" is not implemented for "+str(panels[name].tool)+". Supported: "+", ".join(Contract.operations_for(str(panels[name].tool),panels[name].options))+".")
			match op:
				"bend_wire","stretch_wire","move_load","trace_node","compare_nodes":
					if not recipe.get("diagram",false):return _fail("beats[%d].actions"%i,"Use diagram:true for connected drawing transformations.")
					var done:=at+3.5*pace
					var top: String=roles.top_wire
					var bottom: String=roles.bottom_wire
					if op in ["bend_wire","stretch_wire"]:
						var wire: String=bottom if op=="stretch_wire" else top
						if target.ends_with("/bottom_wire"):wire=bottom
						elif target.ends_with("/top_wire"):wire=top
						var current:=_channel_at(index[wire],"height",at)
						var next:=(-48. if op=="bend_wire" else -80.) if wire==top else (48. if op=="bend_wire" else 80.)
						if is_equal_approx(current,next):next*=.65
						_animate(index[wire],"height",at,done,next)
						_animate(index[recipe.wire_traces[wire]],"height",at,done,next)
					elif op=="move_load":
						var direction: String=str(action.get("direction","left"))
						if direction not in ["left","right","above","below","up","down"] or not _number(action.get("distance",1.),.1,3.):return _fail("beats[%d].actions"%i,"Move load uses a bounded drawing displacement.")
						var axis: String="x" if direction in ["left","right"] else "y"
						var part: Dictionary=index[roles.load]
						var delta: float=42.*float(action.get("distance",1.))*(-1. if direction in ["left","above","up"] else 1.)
						var next:=clampf(_channel_at(part,axis,at)+delta,450. if axis=="x" else 158.,715. if axis=="x" else 203.)
						_animate(part,axis,at,done,next)
					else:
						# Trace actual equipotential edges, not labels or a
						# second copied circuit with different connectivity.
						var traces: Array=[roles.node_a,roles.node_b] if op=="compare_nodes" else [roles.node_b if target.ends_with("/node_b") else roles.node_a]
						for j in traces.size():
							var trace: String=traces[j]
							var start:=at+float(j)*.8*pace
							_show(index,trace,start,true)
							_set_channel(index[trace],"progress",start,0.)
							_animate(index[trace],"progress",start,done,1.)
							_show(index,trace+"0",start,true);_show(index,trace+"1",done,true)
				"connect":
					if motion_state.has(name+"_connected"):continue
					motion_state[name+"_connected"]=true
					for id in recipe.get("topology",{}).get("connections",[]):
						if index.has(id):
							_set_channel(index[id],"progress",at,0.)
							_animate(index[id],"progress",at,at+1.35*pace,1.)
					_show(index,str(roles.get("flow","")),at+1.35*pace,not recipe.get("diagram",false) and not recipe.get("deferred_flow",false))
				"replace_load":
					if motion_state.has(name+"_replaced"):continue
					motion_state[name+"_replaced"]=true
					var old: Dictionary=index[roles.old_load];var replacement: Dictionary=index[roles.new_load]
					for card in ["state","units","energy","probes"]:_show(index,str(roles.get(card,"")),at,false)
					_show(index,str(roles.flow),at,false)
					_animate(old,"x",at,at+1.3*pace,-110.)
					_animate(old,"alpha",at+.8*pace,at+1.45*pace,0.)
					_animate(replacement,"alpha",at+1.45*pace,at+1.85*pace,1.)
					_animate(replacement,"x",at+1.45*pace,at+3.1*pace,0.)
					_show(index,str(roles.flow),at+3.2*pace,true)
				"increase_resistance":
					var parameter: String=str(recipe.get("resistance_parameter",""))
					if parameter.is_empty() or not recipe.get("display_resistance_only",false):return _fail("beats[%d].actions"%i,"Use a declared resistance sweep for a numerical circuit.")
					sweeps.get_or_add(parameter,[]).append({"at":at,"to":2.,"duration":3.68*pace})
					for card in ["units","energy","probes"]:_show(index,str(roles.get(card,"")),at,false)
					_show(index,str(roles.get("state","")),_detail_time(index,roles,at),true)
					_show(index,str(roles.get("flow","")),at,true)
				"set_mode":
					if action.get("mode") not in ["dc","ac"] or not recipe.has("mode_name"):return _fail("beats[%d].actions"%i,"Set a current source to dc or ac.")
					var parameter: String=recipe.mode_name
					var next: float=1. if action.mode=="ac" else 0.
					var previous: float=float(motion_state.get(name+"_mode",str(scene.derived[parameter].expression).to_float()))
					var expression: String=str(scene.derived[parameter].expression)
					if at==0.:expression=str(next)
					elif not is_equal_approx(previous,next):expression+="+("+str(next-previous)+")*clampf((t-"+str(at)+")/0.002,0.0,1.0)"
					scene.derived[parameter].expression=expression
					motion_state[name+"_mode"]=next
					if source.get("visual_story",false)==true and not is_equal_approx(previous,next) and motion_state.has(name+"_waveform") and index.has(recipe.root+"_graph"):
						var graph: Dictionary=index[recipe.root+"_graph"]
						_set_channel(graph,"progress",at+.05*pace,0.)
						_animate(graph,"progress",at+.05*pace,at+2.8*pace,1.)
					if next==0. and not str(recipe.get("dc_level_name","")).is_empty():
						var spoken: String=str(beat.get("say","")).to_lower()
						if "steady" in spoken or "equivalent" in spoken or "heating" in spoken or "rms" in spoken or motion_state.has(name+"_rms_dc"):
							var dc_name: String=recipe.dc_level_name
							if not motion_state.has(name+"_rms_dc"):
								scene.derived[dc_name].expression="1+(1/sqrt(2)-1)*clampf((t-"+str(at)+")/0.002,0,1)"
								motion_state[name+"_rms_dc"]=true
				"operate":
					var tool: String=panels[name].tool
					if tool=="transmission":
						if not _number(action.get("turns"),-3.,3.) or absf(float(action.turns))<.001:return _fail("beats[%d].operate"%i,"Transmission needs a nonzero bounded number of driver turns.")
						var prior: float=float(motion_state.get(name,0.))
						var next: float=prior+360.*float(action.turns)
						_animate(index[roles.driver],"rotation",at,at+3.68*pace,next)
						_animate(index[roles.driven],"rotation",at,at+3.68*pace,next*float(recipe.ratio))
						index[roles.driver].track_easing={"rotation":"linear"};index[roles.driven].track_easing={"rotation":"linear"}
						var marker: Dictionary=index[roles.marker]
						var delta: float=-deg_to_rad(next-prior)*float(recipe.radius)/float(recipe.path_length)
						marker.follow.progress+="+"+str(delta)+"*clampf((t-"+str(at)+")/"+str(3.68*pace)+",0,1)"
						motion_state[name]=next
					elif tool=="cantilever":
						if not _number(action.get("to"),0.,1.):return _fail("beats[%d].operate"%i,"Illustrative load fraction is 0..1.")
						var prior: float=float(motion_state.get(name,0.))
						var next: float=float(action.to)
						var beam: Dictionary=index[roles.beam]
						var keys: Array=beam.get_or_add("tracks",{}).get_or_add("points",[])
						for frame in [[at,prior],[at+3.68*pace,next]]:
							var points: Array=[]
							for j in 17:
								var s:=float(j)/16.
								points.append([170.+580.*s,158.+float(recipe.tip_deflection)*float(frame[1])*s*s*(3.-s)/2.])
							if not keys.is_empty() and is_equal_approx(float(keys[-1][0]),float(frame[0])):keys[-1]=[frame[0],points]
							else:keys.append([frame[0],points])
						# Morph tracks and attached load share the same timing.
						_animate(index[roles.load],"y",at,at+3.68*pace,114.+float(recipe.tip_deflection)*next)
						motion_state[name]=next
					elif tool=="piston":
						if not _number(action.get("to"),0.,1.):return _fail("beats[%d].operate"%i,"Piston position is a fraction in 0..1.")
						var x: float=lerpf(410.,620.,float(action.to))
						_animate(index[roles.piston],"x",at,at+3.68*pace,x)
						_animate(index[roles.fluid],"x",at,at+3.68*pace,x)
						_animate(index[roles.fluid],"width",at,at+3.68*pace,729.-x)
				"reveal_interior":
					if motion_state.has(name+"_interior"):continue
					motion_state[name+"_interior"]=true
					for id in recipe.get("intro_cleanup",[]):_show(index,id,at,false)
					_show(index,roles.interior,at,true)
					var cover: Dictionary=index[roles.cover]
					# Wipe the exterior section away from right to left. A real
					# moving section boundary exposes the lattice; opacity alone
					# is not physical progression evidence in the classroom audit.
					_animate(cover,"width",at,at+1.75*pace,2.)
					_animate(cover,"alpha",at+1.5*pace,at+1.75*pace,0.)
					motion_state[name+"_reveal_end"]=at+1.75*pace
					var carrier_cue:=float(recipe.get("carrier_cue",-1.))
					if carrier_cue>=0. or motion_state.has(name+"_pending_flow"):
						var start_flow:=maxf(at+1.75*pace,carrier_cue)
						_show(index,str(roles.get("flow","")),start_flow,true)
						motion_state[name+"_flow"]=true
						action_receipts.append({"beat":i+1,"panel":name,"operation":"introduce_carriers","at":start_flow,"end":start_flow,"engine_owned":true})
				"demonstrate_flow":
					if recipe.get("deferred_interior",false) and not motion_state.has(name+"_interior"):
						motion_state[name+"_pending_flow"]=true
						continue
					if recipe.get("deferred_connection",false) and not motion_state.has(name+"_connected"):continue
					if motion_state.has(name+"_flow"):continue
					var start_flow:=maxf(at,float(recipe.get("carrier_cue",-1.)))
					if motion_state.has(name+"_reveal_end"):start_flow=maxf(start_flow,float(motion_state[name+"_reveal_end"]))
					_show(index,roles.flow,start_flow,true)
					motion_state[name+"_flow"]=true
				"transfer_energy":
					if panels[name].tool=="ac_circuit":
						_show(index,str(roles.get("heat","")),at,true)
						_show(index,str(roles.get("flow","")),at,true)
						action_receipts.append({"beat":i+1,"panel":name,"operation":op,"at":at,"end":at+3.68*pace})
						continue
					if str(roles.get("energy","")).is_empty():return _fail("beats[%d].actions"%i,"Declare energy and charge for transfer comparison.")
					_show(index,roles.energy,_detail_time(index,roles,at),true);_show(index,roles.probes,at,false)
					_show(index,roles.flow,at,true)
					_show(index,str(roles.get("state","")),at,false)
				"show_waveform":
					if motion_state.has(name+"_waveform"):continue
					motion_state[name+"_waveform"]=true
					# Make space before revealing the calibrated plot. This is
					# framing, not evidence of physical oscillation.
					_animate(index[roles.circuit],"x",at,at+.65,0.)
					_show(index,roles.waveform,at+.65,true)
					if source.get("visual_story",false)==true and index.has(recipe.root+"_graph"):
						var graph: Dictionary=index[recipe.root+"_graph"]
						_set_channel(graph,"progress",at+.65,0.)
						_animate(graph,"progress",at+.65,at+3.25,1.)
				"measure_between":
					_show(index,roles.energy,at,false);_show(index,roles.probes,_detail_time(index,roles,at),true)
					_show(index,str(roles.get("state","")),at,false)
				"reverse_probes":
					var swap_at:=_detail_time(index,roles,at)
					_show(index,roles.probes,swap_at,true);_show(index,roles.energy,at,false)
					_show(index,str(roles.get("state","")),at,false)
					var old_state: bool=bool(reversed.get(name,false))
					var state: bool=not old_state;reversed[name]=state
					var source_group: String=roles.reverse if old_state else roles.forward
					var destination_group: String=roles.forward if old_state else roles.reverse
					var finish: float=swap_at+2.*pace
					_show(index,source_group,swap_at,true);_show(index,destination_group,swap_at,false)
					_show(index,roles.reading,swap_at,false)
					# Move the actual tips away from the terminals, exchange
					# positions and reconnect. The wires' first endpoints and
					# colored tips share identical morph timing.
					for probe in [["red","a",94.],["blue","b",74.]]:
						var wire: Dictionary=index[source_group+"_"+str(probe[0])]
						var tip: Dictionary=index[source_group+"_"+str(probe[1])]
						var original: Array=wire.points.duplicate(true)
						var destination_points: Array=index[destination_group+"_"+str(probe[0])].points.duplicate(true)
						var withdrawn: Array=original.duplicate(true)
						withdrawn[0][0]=float(probe[2])
						var crossed: Array=destination_points.duplicate(true)
						crossed[0][0]=float(probe[2])
						var keys: Array=wire.get_or_add("tracks",{}).get_or_add("points",[])
						if keys.size()>18:return _fail("beats[%d].reverse_probes"%i,"Split repeated probe exchanges into separate demonstrations.")
						if keys.is_empty() and swap_at>0.:keys.append([0.,original])
						for frame in [[swap_at,original],[swap_at+.5*pace,withdrawn],[swap_at+1.5*pace,crossed],[finish,destination_points],[finish+.002,original]]:
							_track(wire,"points",float(frame[0]),frame[1])
						_animate(tip,"x",swap_at,swap_at+.5*pace,float(probe[2]))
						_animate(tip,"y",swap_at+.5*pace,swap_at+1.5*pace,float(destination_points[0][1]))
						_animate(tip,"x",swap_at+1.5*pace,finish,135.)
						_animate(tip,"y",finish,finish+.002,float(original[0][1]))
					_show(index,source_group,finish,false);_show(index,destination_group,finish,true)
					_show(index,roles.reading,finish,true)
					var reading: Dictionary=index[roles.reading]
					# A single polarity state also controls the measured value.
					var polarity: String=recipe.root+"_polarity"
					var model_values: Dictionary=scene.get_or_add("derived",{})
					if not recipe.has("polarity_name"):
						while model_values.has(polarity) or scene.get("parameters",{}).has(polarity):polarity+="_p"
						recipe.polarity_name=polarity
					else:polarity=recipe.polarity_name
					var previous: String=str(model_values.get(polarity,{}).get("expression","1.0"))
					# Use a numeric step, not arithmetic on a Boolean Variant.
					var step: String="clampf((t-"+str(finish-.002)+")/0.002,0.0,1.0)"
					var delta: float=-2. if state else 2.
					model_values[polarity]={"expression":"clampf("+previous+"+("+str(delta)+")*"+step+",-1.0,1.0)","min":-1,"max":1}
					if recipe.get("qualitative",false):
						_show(index,recipe.root+"_sign_pos",finish,not state)
						_show(index,recipe.root+"_sign_neg",finish,state)
					else:reading.bindings.value="("+recipe.voltage+")*"+polarity
			action_receipts.append({"beat":i+1,"panel":name,"operation":op,"at":at,"end":at+3.68*pace})
	# A changing R changes instantaneous speed. Integrate that speed before
	# replacing the parameter with its time-dependent shared state; multiplying
	# current speed by total elapsed time would teleport charge on each change.
	for name in recipes:
		var recipe: Dictionary=recipes[name]
		var resistance: String=str(recipe.get("resistance_parameter",""))
		if resistance.is_empty() and panels[name].options.get("resistance") is String:resistance=panels[name].options.resistance
		if resistance.is_empty() or not scene.get("parameters",{}).has(resistance) or not recipe.roles.has("flow"):continue
		var flow: Dictionary=index.get(recipe.roles.flow,{})
		if flow.get("type")!="particles" or flow.get("motion")!="flow":continue
		var initial_resistance: float=float(scene.parameters[resistance][0])
		if float(scene.parameters[resistance][1])<=0.:return _fail("model."+resistance,"Resistance must remain positive during charge-flow animation.")
		var display_speed: float=float(panels[name].options.get("flow_rate",.22))*initial_resistance
		# Relative indicators expose the same resistance/flow relationship
		# without labelling an illustrative speed as measured amperes.
		var resistance_bar: String=str(recipe.roles.get("relative_resistance",""))
		var flow_bar: String=str(recipe.roles.get("relative_flow",""))
		var bar_width: float=float(recipe.get("relative_bar_width",246.))
		if index.has(resistance_bar):index[resistance_bar].get_or_add("bindings",{}).width=str(bar_width)+"*"+resistance+"/"+str(float(scene.parameters[resistance][2]))
		if index.has(flow_bar):index[flow_bar].get_or_add("bindings",{}).width=str(bar_width*float(scene.parameters[resistance][1]))+"/"+resistance
		# The same initial circuit has the same illustrative speed whether
		# or not a later beat changes its resistance. Keep physical amperes
		# in the independently derived meter, never in this display rate.
		if not sweeps.has(resistance):
			flow.get_or_add("bindings",{}).rate=str(display_speed)+"/"+resistance
			continue
		var integrated:=_integrated_flow(scene,recipe.root,display_speed,scene.parameters[resistance],sweeps[resistance])
		if not integrated.ok:return _fail("model."+resistance,integrated.error)
		flow.get_or_add("bindings",{}).erase("rate")
		flow.bindings.progress=integrated.expression
		recipe.features.append("integrated_variable_flow")
	for name in sweeps:
		var parameter: Array=scene.parameters[name]
		var previous:=float(parameter[0]);var formula:=str(previous);var last:=-1.
		for event in sweeps[name]:
			if float(event.at)<=last:return _fail("model."+name,"One sweep per beat.")
			last=float(event.at)
			formula+="+"+str(float(event.to)-previous)+"*clampf((t-"+str(last)+")/"+str(float(event.get("duration",3.68)))+",0,1)"
			previous=float(event.to)
		var derived: Dictionary=scene.get_or_add("derived",{})
		if derived.has(name):return _fail("model."+name,"Competing model definition.")
		derived[name]={"expression":formula,"min":parameter[1],"max":parameter[2]}
		scene.parameters.erase(name)
	if source.get("visual_story",false)==true:cue_receipts.append_array(_stage_story_details(beats,recipes,active,index))
	var rms_receipts:=_rms_choreography(beats,recipes,active,index,source.get("visual_story",false)==true)
	cue_receipts.append_array(rms_receipts)
	var lifecycle:=_label_lifecycle(beats,recipes,panels,active,index,cue_receipts)
	var native_labels:=_native_callouts(beats,recipes,active,index,records)
	if not native_labels.ok:return native_labels
	if not native_labels.windows.is_empty():lifecycle.native_callout_windows=native_labels.windows
	_stage_experiment_math(beats,recipes,panels,active,index,cue_receipts)
	_compact_tracks(scene.objects)
	if scene.objects.size()>Document.OBJECTS_V2:return _fail("director","Expanded illustration exceeds the native scene budget. Use fewer panels or less repeated detail.")
	var normalized:=Document.normalize_authoring_scene(scene)
	if not normalized.ok:return _fail("director.scene",str(normalized.error))
	# Union all automatic plot ranges in each common plane. Same units
	# required; unrelated axes are never made to look comparable.
	var graph_index: Dictionary={}
	for item in normalized.scene.objects:
		if item.type=="graph":graph_index[item.id]=item
	for name in recipes:
		var ids: Array=recipes[name].get("graph_traces",[])
		if ids.size()<2:continue
		var unit: Variant=null;var low:=INF;var high:=-INF
		for id in ids:
			var graph: Dictionary=graph_index[id]
			var def: Variant=normalized.scene.get("derived",{}).get(graph.model.quantity,{})
			var next_unit: String=str(def.get("unit","")) if def is Dictionary else ""
			if unit!=null and unit!=next_unit:return _fail("director."+str(name),"Combined plot quantities need the same units.")
			unit=next_unit
			low=minf(low,float(graph.y_min));high=maxf(high,float(graph.y_max))
		for id in ids:graph_index[id].y_min=low;graph_index[id].y_max=high
	var admitted:=Document.compile(normalized.scene)
	if not admitted.ok:return _fail("director.scene",str(admitted.error))
	# Fit actual expanded meshes over the authored motion envelope.
	var native_views: Dictionary={}
	var framing_player:=Player.new()
	if not framing_player.load_scene(normalized.scene):return _fail("director.scene","Cannot frame the compiled scene.")
	var times: Array=[]
	for i in beats.size():
		for fraction in [0.,.1,.25,.5,.75,.9,.999]:
			times.append((float(i)+float(fraction))*BEAT_SECONDS)
	for name in recipes:
		if panels[name].tool!="assembly":continue
		var id: String=recipes[name].main
		var guided: bool=panels[name].options.get("view","auto")=="auto"
		var fitted:=SpatialLayout.fit(framing_player,id,beats,records,BEAT_SECONDS,times,guided,guided)
		if not fitted.ok:return _fail("director."+str(name),str(fitted.get("error","Cannot frame native assembly.")))
		for item: Dictionary in normalized.scene.objects:
			if item.id!=id:continue
			item.spatial.camera=fitted.camera
			if guided:_native_focus_windows(item,framing_player.compiled.spatial_scenes[id],beats,records,active,name)
			break
		native_views[name]=fitted.views
	# Enlarge actual visible artwork in standalone visual stories. Do not
	# touch shared comparison panes or any physical model transforms.
	var framing: Dictionary={}
	var baseline: Dictionary={}
	if source.get("visual_story",false):
		var fitted_2d:=StoryFraming.fit(normalized.scene,beats,recipes,active,panels,BEAT_SECONDS)
		if fitted_2d.get("ok",false) and not fitted_2d.get("views",[]).is_empty():
			baseline=normalized.scene
			normalized.scene=fitted_2d.scene
			framing={"views":fitted_2d.views,"policy":fitted_2d.policy,"applied":true}
	var final_check:=Document.compile(normalized.scene)
	if not final_check.ok and not baseline.is_empty():
		normalized.scene=baseline;framing.applied=false;framing.fallback="document_validation"
		final_check=Document.compile(normalized.scene)
	if not final_check.ok:return _fail("director.scene",str(final_check.error))
	var quality:=_quality(normalized.scene,beats,records,recipes,active,expected,cue_receipts)
	if framing.get("applied",false) and not quality.layout.ok:
		var previous:=_quality(baseline,beats,records,recipes,active,expected,cue_receipts)
		# Never trade larger illustrations for a new layout failure.
		if previous.layout.ok or quality.layout.issues.any(func(issue):return not previous.layout.issues.any(func(old):return old.code==issue.code and old.field==issue.field)):
			normalized.scene=baseline;quality=previous;framing.applied=false;framing.fallback="sampled_layout_regression"
	# The ordinary presentation compiler consumes the same source; only the
	# executable director operations have been expanded away.
	for beat in beats:
		beat.erase("actions");beat.erase("show");beat.erase("hide");beat.erase("annotations")
	return {"ok":true,"scene":normalized.scene,"beats":beats,"records":records,"receipt":{"director_version":1,"director_tools":detail,"director_actions":action_receipts,"director_cues":cue_receipts,"lifecycle":lifecycle,"focus_by_beat":quality.get("focus_by_beat",[]),"pacing":pacing,"director_quality":quality,"object_count":scene.objects.size(),"layout_check":quality.layout,"model_measurements":expected,"native_views":native_views,"visual_story_framing":framing}}

## Exact integral of display_speed/R over linear parameter ramps. Values here
## are path cycles, not measured coulombs. The independent crossing engine
## rejects progress-driven particles as measurement sources.
## Highlight the actual named native drawable, without changing its
## geometry, pose, scientific color identity or physical-motion evidence.
## Lower actual authored captions into bounded, cue-owned native
## callouts. A short new part-name inspection can also introduce its exact
## declared name; no scientific values or new physical identities are invented.
static func _native_callouts(beats: Array,recipes: Dictionary,active: Array,index: Dictionary,records: Dictionary) -> Dictionary:
	var windows: Array=[]
	for name in recipes:
		var recipe: Dictionary=recipes[name]
		if not recipe.has("native"):continue
		var callouts: Array=[]
		var prior: Array=[]
		for i in beats.size():
			if name not in active[i]:prior=[];continue
			var beat: Dictionary=beats[i]
			var labels: Array=[]
			for action in beat.get("actions",[]):
				if action is Dictionary and action.get("op")=="label" and str(action.get("target","")).get_slice("/",0)==name:
					labels.append({"target":action.target,"text":action.get("text","")})
			for annotation in beat.get("annotations",[]):
				if annotation is Dictionary and str(annotation.get("target","")).get_slice("/",0)==name:labels.append(annotation.duplicate(true))
			var selected: Array=beat.get("focus",[]).filter(func(focus):return records.get(focus,{}).get("body_id")==recipe.main and records.get(focus,{}).has("spatial_part"))
			if labels.is_empty() and beat.get("intent") in ["name_parts","inspect"] and selected.size()==1 and selected[0] not in prior:
				var phrase: String=str(selected[0]).get_slice("/",1).get_slice(".",str(selected[0]).get_slice("/",1).get_slice_count(".")-1).replace("_"," ").strip_edges()
				if phrase.length()>=3 and phrase.length()<=32 and phrase.to_lower() in str(beat.say).to_lower():labels.append({"target":selected[0],"text":phrase.capitalize()})
			prior=selected
			var unique: Array=[]
			for label in labels:
				if label not in unique:unique.append(label)
			if unique.size()>3:return _fail("beats[%d].annotations"%i,"Use up to three short native callouts in one spoken clause.")
			for j in unique.size():
				var label: Dictionary=unique[j]
				var target: Dictionary=records.get(label.get("target",""),{})
				if target.get("body_id")!=recipe.main or not _known(label,["target","text","quantity","unit"]) or not label.get("text") is String or label.text.strip_edges().is_empty() or label.text.length()>64 or "\n" in label.text:return _fail("beats[%d].annotations"%i,"Native callout needs an existing part and short readable text.")
				var begin:=float(i)*BEAT_SECONDS+float(j)*BEAT_SECONDS/float(unique.size())
				var finish:=float(i)*BEAT_SECONDS+float(j+1)*BEAT_SECONDS/float(unique.size())
				var row: Dictionary={"target":target.get("spatial_part",""),"text":label.text,"start":begin,"end":finish}
				for field in ["quantity","unit"]:
					if label.has(field):row[field]=label[field]
				callouts.append(row)
				windows.append({"panel":name,"part":label.target,"start":begin,"end":finish,"text":label.text})
		if not callouts.is_empty():index[recipe.main].spatial.callouts=callouts
	return {"ok":true,"windows":windows}

static func _native_focus_windows(item: Dictionary,native: Dictionary,beats: Array,records: Dictionary,active: Array,panel: String) -> void:
	var prior: Array=[]
	for i in beats.size():
		if panel not in active[i]:prior=[];continue
		var selected: Array=[]
		for focus in beats[i].get("focus",[]):
			var record: Dictionary=records.get(focus,{})
			if record.get("body_id")==item.id and record.has("spatial_part"):selected.append(record.spatial_part)
		if selected.is_empty():prior=[];continue
		selected.sort()
		if selected==prior:continue
		prior=selected.duplicate()
		for node: Dictionary in item.spatial.nodes:
			if node.type in ["group","label","particles"] or node.get("material","solid") in ["glass","water"] or node.has("cut"):continue
			if not SpatialLayout.target_mesh(node.id,selected,native):continue
			node.get_or_add("focus_windows",[]).append([float(i)*BEAT_SECONDS,float(i)*BEAT_SECONDS+.95])

static func _integrated_flow(scene: Dictionary,root: String,speed: float,parameter: Array,events: Array) -> Dictionary:
	if float(parameter[1])<=0.:return {"ok":false,"error":"Resistance must remain positive during charge-flow animation."}
	var values: Dictionary=scene.get_or_add("derived",{})
	var terms: Array[String]=[];var previous:=float(parameter[0]);var finish:=0.
	for event in events:
		var at:=float(event.at);var target:=float(event.to);var span:=float(event.get("duration",3.68))
		if at<finish or target<=0. or span<=0.:return {"ok":false,"error":"Resistance changes need nonoverlapping positive ramps."}
		if at>finish:terms.append(str(speed/previous)+"*clampf(t-"+str(finish)+",0,"+str(at-finish)+")")
		var expression: String
		if is_equal_approx(previous,target):expression=str(speed/previous)+"*clampf(t-"+str(at)+",0,"+str(span)+")"
		else:expression=str(speed*span/(target-previous))+"*log(("+str(previous)+"+("+str(target-previous)+")*clampf((t-"+str(at)+")/"+str(span)+",0,1))/"+str(previous)+")"
		var id:=root+"_travel"+str(terms.size())
		if values.has(id) or scene.get("parameters",{}).has(id):return {"ok":false,"error":"Generated flow identity conflicts with a shared quantity."}
		values[id]={"expression":expression};terms.append(id)
		previous=target;finish=at+span
	terms.append(str(speed/previous)+"*maxf(0,t-"+str(finish)+")")
	return {"ok":true,"expression":"+".join(terms)}

## A cue time is an estimated position inside the spoken clause, later
## mapped through the real audio window. Preserve exact words and never
## generate an extra speech request.
static func _spoken_fraction(text: String,pattern: String) -> float:
	var found:=RegEx.create_from_string(pattern).search(text)
	return float(found.get_start())/maxi(1,text.length()) if found!=null else -1.

static func _first_carrier_cue(beats: Array,active: Array,panel: String) -> float:
	var revealed:=false
	var fallback:=-1.
	for i in beats.size():
		if panel not in active[i]:continue
		var actions: Array=beats[i].get("actions",[])
		if actions.any(func(action):return action is Dictionary and action.get("op")=="reveal_interior" and action.get("target")==panel):revealed=true
		if not revealed:continue
		var text: String=str(beats[i].get("say","")).to_lower()
		var fraction:=_spoken_fraction(text,"\\b(?:electrons?|carriers?|mobile charge|free to move|drift(?:ing)?|flow(?:s|ing)?)\\b")
		if fraction>=0.:return float(i)*BEAT_SECONDS+minf(2.6,fraction*3.)
		if fallback<0. and actions.any(func(action):return action is Dictionary and action.get("op")=="demonstrate_flow" and action.get("target")==panel):fallback=float(i)*BEAT_SECONDS
	return fallback

static func _prepare_introductions(beats: Array,recipes: Dictionary,active: Array,first: Dictionary,index: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for name in recipes:
		var stages: Array=recipes[name].get("intro_stages",[])
		if stages.is_empty():continue
		# Exterior construction may conceal the interior only when a later
		# explicit reveal will open it. A flow-only lesson keeps the original
		# open cutaway instead of trapping its carriers behind a sealed cover.
		if not beats.any(func(beat):return beat.get("actions",[]).any(func(action):return action.get("op")=="reveal_interior" and action.get("target")==name)):continue
		var start: int=first[name];var count:=0
		for i in range(start,beats.size()):
			if name not in active[i] or beats[i].get("intent")!="introduce" or not beats[i].get("actions",[]).is_empty():break
			count+=1
		if count<2:continue
		result[name]={"start":start,"count":count,"stages":stages}
		for stage in stages:
			for id in stage.ids:_show(index,id,0.,false)
		for id in recipes[name].get("intro_hidden",[]):_show(index,id,0.,false)
	return result

static func _apply_introduction(beat: int,introductions: Dictionary,recipes: Dictionary,index: Dictionary) -> void:
	for name in introductions:
		var definition: Dictionary=introductions[name]
		for ordinal in definition.stages.size():
			var offset: int=mini(ordinal,int(definition.count)-1)
			if beat!=int(definition.start)+offset:continue
			var at:=float(beat)*BEAT_SECONDS+(1.8 if ordinal>offset else 0.)
			var stage: Dictionary=definition.stages[ordinal]
			for id in stage.ids:
				if not index.has(id):continue
				_show(index,id,at,true)
				if stage.get("channel")=="progress":
					_set_channel(index[id],"progress",at,0.);_animate(index[id],"progress",at,at+1.65,1.)

## A brief's semantic part names become visible teaching cues locally. Each
## pulse or reveal is attached to a real declared part and to words spoken in
## this beat. These cues are attention guidance, never physical-motion proof.
static func _choreograph_cues(beats: Array,recipes: Dictionary,active: Array,index: Dictionary,beat_index: int=-1,previous: Dictionary={}) -> Array:
	var receipts: Array=[]
	for i in ([beat_index] if beat_index>=0 else range(beats.size())):
		var beat: Dictionary=beats[i];var at:=float(i)*BEAT_SECONDS
		var text: String=str(beat.get("say","")).to_lower()
		for name in active[i]:
			var recipe: Dictionary=recipes[name]
			var cues: Dictionary=recipe.get("cues",{})
			var selected: Array=[];var used: Dictionary={}
			var semantic_focus: Array=beat.get("focus",[]).duplicate()
			for action in beat.get("actions",[]):
				if action is Dictionary and action.get("op") in ["show","label","highlight"] and action.get("target") is String and action.target not in semantic_focus:semantic_focus.append(action.target)
			for focus in semantic_focus:
				if str(focus).begins_with(str(name)+"/"):
					var part: String=str(focus).get_slice("/",1)
					if cues.has(part):
						var fraction:=_spoken_fraction(text,"\\b"+part.replace("_","[ -]")+"(?:s|es)?\\b")
						selected.append({"cue":part,"word_fraction":maxf(0.,fraction),"explicit":true});used[part]=true
			for cue in cues:
				if used.has(cue):continue
				var pattern:=RegEx.create_from_string("\\b"+str(cue).replace("_","[ -]")+"(?:s|es)?\\b")
				var found:=pattern.search(text)
				if found!=null:selected.append({"cue":cue,"word_fraction":float(found.get_start())/maxi(1,text.length()),"explicit":false})
			selected.sort_custom(func(a,b):return float(a.word_fraction)<float(b.word_fraction))
			var cue_ids: Array=[];var labels: Array=[];var cue_starts: Dictionary={}
			var progressive: Array=recipe.get("cue_reveals",[])
			# Visibility follows every named concept. The three-emphasis limit
			# only limits simultaneous outlines; it must not discard the third
			# unit in a spoken voltage/current/resistance comparison.
			for selected_cue in selected:
				for id in cues[selected_cue.cue]:
					if not index.has(id):continue
					if id not in cue_ids:cue_ids.append(id)
					if not cue_starts.has(id):cue_starts[id]=at+minf(2.6,float(selected_cue.word_fraction)*3.)
			var emphasized: Array=[]
			for selected_cue in selected.slice(0,3):
				for id in cues[selected_cue.cue]:
					if id in emphasized or not index.has(id) or id in progressive:continue
					emphasized.append(id)
					var item: Dictionary=index[id]
					var start: float=cue_starts[id]
					if str(id) in previous.get(name,[]):continue
					if item.type in ["text","value","equation"]:
						labels.append(id)
					elif item.type not in ["group","spatial","particles"] and not item.get("bindings",{}).has("stroke"):
						var stroke: float=float(item.get("stroke",3.))
						_track(item,"stroke",start,stroke);_track(item,"stroke",start+.35,minf(6.,stroke+2.5));_track(item,"stroke",minf(at+3.95,start+1.2),stroke)
			var exclusive: bool=beat.get("actions",[]).any(func(action):return action is Dictionary and action.get("target")==name and action.get("op") in ["measure_between","reverse_probes","transfer_energy","increase_resistance"])
			var units: String=str(recipe.roles.get("units",""))
			var show_units: bool=not units.is_empty() and units in cue_ids
			var entering_units: bool=show_units and not exclusive and index.has(units) and _channel_at(index[units],"alpha",at)<.5
			var detail_at:=_detail_time(index,recipe.roles,at) if show_units and not exclusive else at
			for id in recipe.get("cue_visibility",[]):
				var visible: bool=id in cue_ids and not exclusive and (not show_units or id==units)
				_show(index,id,_detail_time(index,recipe.roles,at) if visible else at,visible)
				if visible and (id==recipe.roles.get("state","") or id==units):
					_show(index,str(recipe.roles.get("energy","")),at,false)
					_show(index,str(recipe.roles.get("probes","")),at,false)
			if show_units and not exclusive:
				# Earlier concept mentions must not pre-fill a hidden units
				# card. Each newly introduced comparison starts with its title,
				# then adds rows at their spoken concepts and retains them.
				if entering_units:
					for id in progressive:_show(index,id,at,false)
				var named_rows: Array=progressive.filter(func(id):return id in cue_ids)
				if named_rows.is_empty() and entering_units and not progressive.is_empty():
					var following_names_rows:=false
					if i+1<beats.size() and name in active[i+1]:
						var following: String=str(beats[i+1].get("say","")).to_lower()
						for cue in cues:
							if not cues[cue].any(func(id):return id in progressive):continue
							if RegEx.create_from_string("\\b"+str(cue)+"(?:s|es)?\\b").search(following)!=null:following_names_rows=true
					# A standalone unit reminder still introduces the actual
					# three declared rows; a lead-in waits for its next clause.
					if not following_names_rows:
						named_rows=progressive.duplicate()
						for j in named_rows.size():cue_starts[named_rows[j]]=detail_at+.4+float(j)*.7
				for id in named_rows:
					var reveal_at: float=maxf(detail_at,float(cue_starts.get(id,at)))
					if _channel_at(index[id],"alpha",reveal_at)<.5:
						_show(index,id,reveal_at,true)
						_set_channel(index[id],"progress",reveal_at,0.);_animate(index[id],"progress",reveal_at,minf(at+3.8,reveal_at+.6),1.)
						labels.append(id)
			previous[name]=cue_ids
			receipts.append({"beat":i+1,"panel":name,"cue_names":selected.map(func(cue):return cue.cue),"object_ids":cue_ids,"label_ids":labels,"cue_starts":cue_starts,"physical_motion_credit":false})
	return receipts

## Explicit sign cues describe two contributions on the same axes, then
## a point reading. Keep the waveform, circuit and sign projections tied
## to the same current quantity. No arbitrary caption-based scene cuts.
static func _signed_cues(spoken: String) -> Array:
	var result: Array=[]
	for spec in [
		["positive","\\b(?:positive (?:part|half(?:[- ]cycle)?|current))\\b",["positive"]],
		["negative","\\b(?:negative (?:part|half(?:[- ]cycle)?|current))\\b",["negative"]],
		["balance","\\b(?:equal amount of time|both directions with the same magnitudes)\\b",["positive","negative"]],
		["mean","\\b(?:average signed(?: value)?|signed average|signed mean)\\b",["positive","negative","mean"]],
		["clear","\\b(?:every point|particular moment|instantaneous (?:reading|current|value))\\b",[]]]:
		var found:=RegEx.create_from_string(spec[1]).search(spoken)
		if found!=null:result.append({"kind":spec[0],"signs":spec[2],"fraction":float(found.get_start())/maxi(1,spoken.length())})
	result.sort_custom(func(a,b):return float(a.fraction)<float(b.fraction))
	return result

## A second representation is only built for a literal physical relationship.
## The two signed levels and the power curve evaluate the same live model.
static func _signal_fraction(spoken: String,kind: String) -> float:
	var pattern: String=""
	match kind:
		"coupled":pattern="\\b(?:voltage (?:increases|decreases|rises|falls)|current (?:increases|decreases|rises|falls))\\b"
		"power":pattern="\\b(?:resistor still heats up|produces heat|regardless of which direction|instantaneous power|heat is produced)\\b"
		"waveform":pattern="\\b(?:reverses its polarity|opposite direction|on a graph|positive part|negative part|every point)\\b"
	if pattern.is_empty():return -1.
	return _spoken_fraction(spoken,pattern)

static func _stage_story_details(beats: Array,recipes: Dictionary,active: Array,index: Dictionary) -> Array:
	var receipts: Array=[]
	for name in recipes:
		var recipe: Dictionary=recipes[name]
		var signed: Dictionary=recipe.get("signed_views",{})
		var shown: Dictionary={}
		var example_done:=false
		var detail_views: Dictionary=recipe.get("detail_views",{})
		var current_view: String=""
		for i in beats.size():
			if name not in active[i]:continue
			var text: String=str(beats[i].get("say","")).to_lower()
			var begin:=float(i)*BEAT_SECONDS
			var detail_events: Array=[]
			for kind in ["coupled","power","waveform"]:
				if kind=="waveform" and detail_views.is_empty():continue
				if kind!="waveform" and not detail_views.has(kind):continue
				var fraction:=_signal_fraction(text,kind)
				if fraction>=0.:detail_events.append({"kind":kind,"fraction":fraction})
			detail_events.sort_custom(func(a,b):return float(a.fraction)<float(b.fraction))
			for event in detail_events:
				var kind: String=event.kind
				if kind=="waveform" and current_view.is_empty():continue
				if kind==current_view:continue
				var at:=begin+clampf(float(event.fraction)*3.,.25,2.5)
				at=_detail_time(index,recipe.roles,at)
				for id in detail_views.values():_show(index,str(id),at,false)
				_show(index,str(recipe.roles.get("waveform","")),at,kind=="waveform")
				current_view="" if kind=="waveform" else kind
				if not current_view.is_empty():
					var id: String=detail_views[current_view]
					_show(index,id,at,true)
					if kind=="power":
						var plot: Dictionary=index[recipe.root+"_power_graph"]
						_set_channel(plot,"progress",at,0.)
						_animate(plot,"progress",at,minf(begin+3.8,at+1.25),1.)
					receipts.append({"beat":i+1,"panel":name,"cue_names":["model_"+kind],"object_ids":[id],"label_ids":[],"at":at,"physical_motion_credit":false})
			for event in _signed_cues(text) if not signed.is_empty() else []:
				var at:=begin+clampf(float(event.fraction)*3.,.25,2.2)
				if event.kind=="clear":
					for id in shown:_show(index,str(id),at,false)
					shown.clear()
					continue
				var introduced: Array=[]
				for sign_name in event.signs:
					var id: String=str(signed.get(sign_name,""))
					if id.is_empty() or shown.has(id):continue
					# A model trace reveal never changes its physical formula.
					var start:=at+float(introduced.size())*.45
					_show(index,id,start,true)
					_set_channel(index[id],"progress",start,0.)
					_animate(index[id],"progress",start,minf(begin+3.8,start+1.2),1.)
					shown[id]=true;introduced.append(id)
				if not introduced.is_empty():receipts.append({"beat":i+1,"panel":name,"cue_names":["signed_"+str(event.kind)],"object_ids":introduced,"label_ids":[],"at":at,"physical_motion_credit":false})
			var tiles: Array=recipe.get("energy_tiles",[])
			if example_done or tiles.is_empty():continue
			var example_fraction:=_spoken_fraction(text,"\\b(?:each coulomb (?:gains|receives|gets)|joules per coulomb)\\b")
			if example_fraction<0.:continue
			var at:=begin+clampf(example_fraction*3.,.15,2.)
			# The same energy/charge card is developed into a countable
			# example; its stated numeric readouts are not modified.
			var ready:=_detail_time(index,recipe.roles,at)
			_show(index,str(recipe.roles.energy),ready,true)
			for role in ["probes","state","units"]:_show(index,str(recipe.roles.get(role,"")),ready,false)
			for j in tiles.size():
				_show(index,str(tiles[j]),minf(begin+3.8,ready+.2+float(j)*.12),true)
			example_done=true
			receipts.append({"beat":i+1,"panel":name,"cue_names":["energy_charge_example"],"object_ids":tiles,"label_ids":[],"at":ready,"physical_motion_credit":false})
	return receipts

## The RMS view advances on mathematical words, not arbitrary cuts.
## Every stage uses the same analytic sinusoidal reference.
static func _rms_choreography(beats: Array,recipes: Dictionary,active: Array,index: Dictionary,visual_story: bool=false) -> Array:
	var result: Array=[]
	for name in recipes:
		var recipe: Dictionary=recipes[name]
		var rms: Dictionary=recipe.get("rms",{})
		if rms.is_empty():continue
		var stage:=-1
		var root: String=recipe.root
		for i in beats.size():
			if name not in active[i]:continue
			var spoken: String=str(beats[i].get("say","")).to_lower()
			var events: Array=[]
			for spec in [[0,"\\b(?:squar(?:e|ed|ing))(?! root)\\b"],[1,"\\b(?:calculate their average|average over|mean of|complete cycle)\\b"],[2,"\\b(?:take the square root|square root)\\b"],[3,"\\b(?:same average heating|equal average heating|same heating|equivalent dc|steady dc)\\b"]]:
				var found:=RegEx.create_from_string(str(spec[1])).search(spoken)
				if found!=null:events.append({"stage":spec[0],"fraction":float(found.get_start())/maxi(1,spoken.length())})
			events.sort_custom(func(left,right):return float(left.fraction)<float(right.fraction))
			var last_time:=float(i)*BEAT_SECONDS-.5
			for event in events:
				var next: int=int(event.stage)
				if next<=stage or (next==1 and stage<0):continue
				var at:=float(i)*BEAT_SECONDS+clampf(float(event.fraction)*3.,.2,2.8)
				at=maxf(at,last_time+.7)
				if at>=float(i+1)*BEAT_SECONDS-.15:continue
				var circuit: Dictionary=index[recipe.roles.circuit]
				if absf(_channel_at(circuit,"x",at))>.01:
					_animate(circuit,"x",at,at+.35,0.);at+=.35
				_show(index,recipe.roles.waveform,at,false)
				for id in recipe.get("detail_views",{}).values():_show(index,str(id),at,false)
				for j in rms.groups.size():_show(index,rms.groups[j],at,j==next)
				if visual_story and next==0:
					var graph: Dictionary=index[rms.square_graph]
					_set_channel(graph,"progress",at,0.)
					_animate(graph,"progress",at,minf(float(i+1)*BEAT_SECONDS-.05,at+1.5),1.)
				if visual_story and next==2 and index.has(str(rms.get("root_outline",""))):
					var outline: Dictionary=index[rms.root_outline]
					var finish:=minf(float(i+1)*BEAT_SECONDS-.05,at+1.1)
					_set_channel(outline,"progress",at,0.)
					_animate(outline,"progress",at,finish,1.)
					_show(index,str(rms.root_fill),finish,true)
				stage=next;last_time=at
				var ids: Array=[rms.square_graph] if next==0 else [root+"_m_eq"] if next==1 else [root+"_r_answer",rms.root_outline] if next==2 and visual_story else [root+"_r_answer"] if next==2 else [root+"_e_fill0",root+"_e_fill1"]
				result.append({"beat":i+1,"panel":name,"cue_names":["rms_stage_"+str(stage)],"object_ids":ids,"label_ids":[],"at":at,"physical_motion_credit":false})
	return result

## Physical state changes get distinct times. Flow and attention can
## persist alongside them without allocating a second demonstration.
static func _action_schedule(actions: Array,begin: float) -> Array:
	var result: Array=[]
	var operations:=["set_mode","operate","sweep","replace_load","increase_resistance","connect","reveal_interior","measure_between","reverse_probes","bend_wire","stretch_wire","move_load","trace_node","compare_nodes"]
	var transitions:=0
	for action in actions:
		if action is Dictionary and action.get("op") in operations:transitions+=1
	var separate:=transitions>1
	var span:=BEAT_SECONDS/float(maxi(1,transitions))
	var slot:=-1
	for action in actions:
		if action is Dictionary and action.get("op") in operations:slot+=1
		result.append({"action":action,"at":begin+float(maxi(0,slot))*span if separate else begin,"span":span if separate else BEAT_SECONDS})
	return result

## Suppress only redundant engine-generated qualifications, not actual
## quantities, measurement units or user-authored raw scenes.
static func _boilerplate(value: String) -> bool:
	var lower:=value.to_lower()
	for phrase in ["normalized signals","not measurements","not to scale","illustrative charge packets","illustrative cycle","illustrative deformation","illustrative small-angle motion","illustrative harmonic motion","schematic positions"]:
		if phrase in lower:return true
	return false

static func _label_lifecycle(beats: Array,recipes: Dictionary,panels: Dictionary,active: Array,index: Dictionary,cues: Array) -> Dictionary:
	var suppressed: Array=[]
	var scheduled: Array=[]
	var roles_by_tool: Dictionary={
		"material_section":["key","mobile"],
		"particle_structure":["positive","negative","nucleus_name","nucleus_lead","electron_lead"],
		"series_circuit":["battery_label","load_label"],
		"ac_circuit":["load_label","direction_label"],
		"flux_meter":["plane_label","relation"]
	}
	var by_beat: Dictionary={}
	for row in cues:
		var key:=str(row.beat)+":"+str(row.panel)
		if not by_beat.has(key):by_beat[key]={"object_ids":[],"cue_names":[],"cue_starts":{}}
		by_beat[key].object_ids.append_array(row.get("object_ids",[]));by_beat[key].cue_names.append_array(row.get("cue_names",[]))
		by_beat[key].cue_starts.merge(row.get("cue_starts",{}))
	for name in recipes:
		var recipe: Dictionary=recipes[name]
		var root: String=recipe.root
		var managed: Array=[]
		for suffix in roles_by_tool.get(panels[name].tool,[]):managed.append(root+"_"+str(suffix))
		for item in recipe.objects:
			if item.get("type")=="text" and _boilerplate(str(item.get("text",""))):
				item.alpha=0.
				item.get("tracks",{}).erase("alpha")
				suppressed.append({"id":item.id,"text":item.text})
		for id in managed:
			if not index.has(id):continue
			var item: Dictionary=index[id]
			if item.get("bindings",{}).has("alpha"):continue
			item.alpha=0.
			item.get("tracks",{}).erase("alpha")
			var opened:=-1
			var opening_time:=0.
			for i in range(beats.size()+1):
				var wants:=false
				var cue_time:=float(i)*BEAT_SECONDS
				if i<beats.size() and name in active[i]:
					var row: Dictionary=by_beat.get(str(i+1)+":"+str(name),{})
					wants=id in row.get("object_ids",[])
					var names: Array=row.get("cue_names",[])
					cue_time=float(row.get("cue_starts",{}).get(id,cue_time))
					if id==root+"_key":wants=names.any(func(cue):return cue in ["ion","positive","lattice"])
					elif id==root+"_nucleus_lead":wants=names.any(func(cue):return cue in ["nucleus","positive","proton"])
					elif id==root+"_electron_lead":wants=names.any(func(cue):return cue in ["electron","negative"])
					if id==root+"_direction_label":
						var words: String=str(beats[i].get("say","")).to_lower()
						wants="conventional current" in words or ("direction" in words and "current" in words)
						var fraction:=_spoken_fraction(words,"\\b(?:conventional current|direction)\\b")
						if fraction>=0.:cue_time=float(i)*BEAT_SECONDS+minf(2.6,fraction*3.)
					if id==root+"_mobile" and recipe.get("deferred_interior",false):
						cue_time=maxf(cue_time,float(recipe.get("carrier_cue",-1.)))
						if cue_time>=float(i+1)*BEAT_SECONDS:wants=false
				if wants and opened<0:
					opened=i;opening_time=clampf(cue_time,float(i)*BEAT_SECONDS,float(i+1)*BEAT_SECONDS-.7)
				if not wants and opened>=0:
					var start:=opening_time
					var finish:=float(i)*BEAT_SECONDS
					_track(item,"alpha",0.,0.)
					_track(item,"alpha",start,0.)
					_track(item,"alpha",minf(start+.25,finish-.36),1.)
					_track(item,"alpha",finish-.35,1.)
					_track(item,"alpha",finish,0.)
					scheduled.append({"id":id,"start":start,"end":finish})
					opened=-1
	return {"suppressed_notes":suppressed,"temporary_label_windows":scheduled,"policy":"Cue-owned labels fade out; scientific units and actual measurements remain."}

## Reveal the physical measurement before its mathematical result. The
## three existing live readouts retain the original measured quantities;
## only presentation timing changes, never the crossing detector.
static func _stage_experiment_math(beats: Array,recipes: Dictionary,panels: Dictionary,active: Array,index: Dictionary,cues: Array) -> void:
	for name in recipes:
		if panels[name].tool!="flux_meter":continue
		var root: String=recipes[name].root
		var started:=-1
		for i in active.size():
			if name in active[i]:started=i;break
		if started<0:continue
		var start:=float(started)*BEAT_SECONDS
		for row in [["card0","q_label","q_value"],["card1","t_label","t_value","timerbar"],["card2","avg_label","avg_value"]]:
			var ordinal: int=0 if row[0]=="card0" else (1 if row[0]=="card1" else 2)
			var reveal:=start+.35+float(ordinal)*.75
			for suffix in row:
				var item: Dictionary=index[root+"_"+str(suffix)]
				item.alpha=0.
				item.get("tracks",{}).erase("alpha")
				_track(item,"alpha",0.,0.)
				_track(item,"alpha",reveal,0.);_track(item,"alpha",reveal+.25,1.)
			cues.append({"beat":started+1,"panel":name,"cue_names":[["count_crossings","measure_elapsed","divide_amount_by_time"][ordinal]],"object_ids":[root+"_"+row[0]],"label_ids":[],"at":reveal,"physical_motion_credit":false})
		# The formula is drawn on the spoken mathematical cue, rather than
		# repeatedly flashing the same static equation at each beat.
		var relation: Dictionary=index[root+"_relation"]
		var shown:=false
		for i in range(started,beats.size()):
			if name not in active[i]:continue
			var words: String=str(beats[i].get("say","")).to_lower()
			if not ["calculat","divid","average","ratio","per second","per unit"].any(func(word):return word in words):continue
			if shown:continue
			shown=true
			var at:=maxf(start+2.25,float(i)*BEAT_SECONDS+.3)
			relation.alpha=0.;relation.get("tracks",{}).erase("alpha")
			_track(relation,"alpha",0.,0.);_track(relation,"alpha",at,0.);_track(relation,"alpha",at+.35,1.)
			_set_channel(relation,"progress",at,0.);_animate(relation,"progress",at,at+.85,1.)
			cues.append({"beat":i+1,"panel":name,"cue_names":["derive_rate"],"object_ids":[root+"_q_value",root+"_t_value",root+"_avg_value"],"label_ids":[root+"_relation"],"at":at,"physical_motion_credit":false})

static func _compact_tracks(objects: Array) -> void:
	for item in objects:
		for channel in item.get("tracks",{}):
			var frames: Array=item.tracks[channel]
			var i:=1
			while i<frames.size()-1:
				if frames[i-1][1]==frames[i][1] and frames[i][1]==frames[i+1][1]:frames.remove_at(i)
				else:i+=1

## Sample actual runtime geometry, carrier locations, native transforms and
## numeric values. Presentation-only panning cannot satisfy process motion.
static func _quality(scene: Dictionary,beats: Array,records: Dictionary,recipes: Dictionary,active: Array,expected: Array,cues: Array=[]) -> Dictionary:
	var player:=Player.new()
	if not player.load_scene(scene):return {"ok":false,"issues":[{"message":"Director scene could not be sampled."}],"layout":{"ok":false,"issues":[{"message":"Director layout could not be sampled."}]}}
	var issues: Array=[];var samples: Array=[];var layout_issues: Array=[];var layout_seen: Dictionary={}
	var allowed:=Rect2(0.,76.,960.,427.)
	var focus_by_beat: Array=[];var prior_visible: Array=[];var repeated:=0;var longest_repeat:=0;var peak_annotations:=0
	var model_checks: Dictionary={}
	for name in recipes:
		var checks: Array=[]
		for bound in recipes[name].get("bounds",[]):
			var program:=Formula.compile(bound.expression,player.compiled.names)
			if program==null:issues.append({"code":"invalid_quantity","message":"Cannot evaluate comparison quantity "+str(bound.expression)})
			else:checks.append({"program":program,"minimum":bound.minimum,"maximum":bound.maximum,"expression":bound.expression})
		model_checks[name]=checks
	for i in beats.size():
		var begin:=float(i)*BEAT_SECONDS
		var before: Dictionary={};var changed: Dictionary={};var geometry_count:=0
		var visible_counts: Dictionary={};var presentation_events:=0;var last_appearance: Array=[]
		var sampled_intervals:=0;var moving_intervals:=0;var static_tail:=0;var has_previous:=false
		for fraction in [.08,.34,.62,.88]:
			player.seek(begin+float(fraction)*BEAT_SECONDS)
			var layout:=InkLayout.sample(player,Transform2D.IDENTITY,allowed)
			for issue: Dictionary in InkLayout.sample_issues(layout,18.):
				var key:=str(issue.code)+":"+str(issue.field)
				if not layout_seen.has(key):layout_seen[key]=true;layout_issues.append(issue)
			var snapshot: Dictionary={}
			var count:=0;var annotations:=0;var appearance: Array=[]
			for label in layout.labels:
				if label.kind=="native_callout":
					annotations+=1;appearance.append([label.id,label.text])
			for item: Dictionary in player.ordered:
				if not player.visible_at_time(item) or float(player.object_pose(item).alpha)<.15:continue
				if item.type in ["group","camera"]:continue
				appearance.append([item.id,snappedf(float(player.object_pose(item).alpha),.1),snappedf(player.property(item,"progress"),.1),snappedf(player.property(item,"stroke"),.5)])
				if item.type in ["text","value","equation","table"]:annotations+=1
				visible_counts[item.id]=int(visible_counts.get(item.id,0))+1
				if item.type in ["text","value","equation","table"]:continue
				var pose: Dictionary=player.object_pose(item,false)
				var state: Array=[pose.transform,player.property(item,"progress"),player.property(item,"width"),player.property(item,"height")]
				if item.type=="path" and (item.has("connection") or item.get("tracks",{}).has("points")):state.append(player.path_geometry(item.id,false).points)
				if item.type=="component":state.append(player.property(item,"polarity"))
				if item.type=="particles":state.append(player.particle_samples(item))
				elif item.type=="spatial":
					var spatial: Script=load("res://scripts/procedural_animation/spatial_document.gd")
					var native: Dictionary=player.compiled.spatial_scenes[item.id]
					var states: Dictionary=spatial.world_states(native,player.inputs,player.clock)
					# Audit only drawable leaves visible at both samples. Hidden
					# movement, opacity, camera and container transforms cannot
					# turn a static native explanation into a motion success.
					for node: Dictionary in native.order:
						var visible: Dictionary=states[node.id]
						if node.type in ["group","label"] or not visible.visible or float(visible.alpha)<.15:continue
						var native_id: String=item.id+"/"+node.id
						var actual: Array=[visible.transform]
						var channels: Dictionary=native.programs[node.id]
						if node.type=="particles":actual.append(fposmod(float(spatial.sample(node,channels,"progress",player.inputs,player.clock,float(node.get("progress",0.)))),1.))
						if node.has("morph_vertices") or node.has("morph_path") or node.has("morph_surface"):actual.append(spatial.sample(node,channels,"deform",player.inputs,player.clock,float(node.get("deform",0.))))
						if node.has("cut"):actual.append(spatial.sample(node,channels,"cut_offset",player.inputs,player.clock,float(node.get("cut_offset",0.))))
						snapshot[native_id]=actual
						appearance.append([native_id,snappedf(float(visible.alpha),.1)])
						count+=1
					continue
				elif item.type=="graph":
					var cursor: Vector2=player.graph_cursor(item)
					if cursor.is_finite():state.append(cursor)
					if item.has("function"):
						for fraction2 in [0.,.25,.5,.75,1.]:
							var point: Vector2=player.sample_point(item.id,lerpf(player.property(item,"x_min"),player.property(item,"x_max"),float(fraction2)))
							if point.is_finite():state.append(point)
				snapshot[item.id]=state
				if item.type not in ["line","arrow","path","arc"] or (item.type=="path" and item.get("closed",false) and player.path_geometry(item.id,false).get("points",PackedVector2Array()).size()>=4):count+=1
			geometry_count=maxi(geometry_count,count)
			peak_annotations=maxi(peak_annotations,annotations)
			if not last_appearance.is_empty() and appearance!=last_appearance:presentation_events+=1
			last_appearance=appearance
			if has_previous:
				# Appearance/disappearance, opacity and presentation framing
				# alone are staging, not physical motion. Compare actual
				# geometry while the same object remains visible.
				sampled_intervals+=1
				var interval_moving:=false
				for id in snapshot:
					if before.has(id) and before[id]!=snapshot[id]:
						changed[id]=true;interval_moving=true
				if interval_moving:moving_intervals+=1;static_tail=0
				else:static_tail+=1
			has_previous=true
			for name in active[i]:
				for bound in model_checks.get(name,[]):
					var v: float=Formula.value(bound.program,player.inputs,NAN)
					var key: String="quantity_bounds:"+str(name)+":"+str(bound.expression)
					if (not is_finite(v) or v<float(bound.minimum)-.0001 or v>float(bound.maximum)+.0001) and not layout_seen.has(key):
						layout_seen[key]=true;issues.append({"code":"quantity_outside_scale","message":"Comparison quantity lies outside its declared common scale: "+str(bound.expression)})
				if not recipes[name].has("native"):continue
				var projection:=SpatialLayout.projected(player,recipes[name].main)
				if projection.is_empty():continue
				for focus in beats[i].get("focus",[]):
					if not records.has(focus) or not records[focus].has("spatial_part") or records[focus].body_id!=recipes[name].main:continue
					var evidence:=SpatialLayout.focus_evidence(projection,records[focus].spatial_part)
					var key: String="native_focus:"+str(i)+":"+str(focus)
					if evidence.get("status") in ["hidden","outside","occluded","clipped"] and not layout_seen.has(key):
						layout_seen[key]=true;issues.append({"code":"native_focus_"+str(evidence.status),"message":"Focused native part is not fully readable: "+str(focus)})
			for id in player.numeric_errors:
				var issue: Dictionary=player.numeric_errors[id]
				var key: String="numeric:"+str(id)
				if not layout_seen.has(key):
					layout_seen[key]=true;issues.append(issue.duplicate(true))
			before=snapshot
		var intent: String=str(beats[i].get("intent","inspect"))
		var moving_required: bool=intent in ["process","continuous","transform"] and not beats[i].get("actions",[]).any(func(action):return action is Dictionary and action.get("op")=="measure_between")
		var staged_outline: bool=intent=="introduce" and geometry_count>0 and active[i].any(func(name):return not recipes[name].get("intro_stages",[]).is_empty())
		if geometry_count<2 and not staged_outline and not active[i].any(func(name):return recipes[name].features.has("native_spatial_assembly") or recipes[name].features.has("shared_model_graph")):issues.append({"beat":i+1,"code":"insufficient_visual_structure","message":"Beat %d has no recognizable multi-part visual subject."%(i+1)})
		if moving_required and changed.is_empty():issues.append({"beat":i+1,"code":"missing_physical_motion","message":"Beat %d describes a process but no visible physical state changes."%(i+1)})
		var selected: Array=[]
		for name in active[i]:
			var recipe: Dictionary=recipes[name]
			var candidates: Array=[]
			for id in beats[i].get("focus",[]):
				if records.has(id) and str(id).begins_with(str(name)+"/"):candidates.append(records[id].body_id)
			for row in cues:
				if row.beat==i+1 and row.panel==name:candidates.append_array(row.object_ids)
			candidates.append(recipe.main)
			for role in ["dc_source","ac_source","load","flow","waveform"]:
				if recipe.roles.has(role):candidates.append(recipe.roles[role])
			var best:=""
			for id in candidates:
				if int(visible_counts.get(id,0))<2:continue
				if not player.objects.has(id) or player.objects[id].type in ["group","camera","text","value","equation","table"]:continue
				best=str(id);break
			if not best.is_empty() and best not in selected:selected.append(best)
		focus_by_beat.append(selected)
		if selected==prior_visible and presentation_events==0:repeated+=1
		else:repeated=0
		longest_repeat=maxi(longest_repeat,repeated)
		prior_visible=selected
		samples.append({"beat":i+1,"visible_non_line_geometry":geometry_count,"changing_objects":changed.size(),"moving_intervals":moving_intervals,"sampled_intervals":sampled_intervals,"static_tail_intervals":static_tail,"presentation_changes":presentation_events,"focus_geometry":selected,"panels":active[i]})
	for measurement in expected:
		player.seek(float(measurement.at))
		var actual: float=float(player.measurements.get(measurement.measurement,NAN))
		if not is_finite(actual) or absf(actual-float(measurement.amount))>.0001:issues.append({"code":"measurement_mismatch","message":"Illustrated packet crossings do not match the declared experiment.","expected":measurement.amount,"actual":actual})
	return {"ok":issues.is_empty(),"issues":issues,"beats":samples,"focus_by_beat":focus_by_beat,"progression":{"longest_unchanged_focus_run":longest_repeat,"peak_visible_annotations":peak_annotations},"layout":{"ok":layout_issues.is_empty(),"issues":layout_issues,"sample_count":beats.size()*4},"evidence":"sampled runtime geometry, physical poses, label metrics and measured crossings; not a human or rendered semantic review"}
