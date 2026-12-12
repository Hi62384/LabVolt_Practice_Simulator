extends RefCounted
## Compact educational director -> the existing validated V2 document.
## No AI coordinates, arbitrary code, or topic-title dispatch. Recipes are
## composable reusable mechanisms, with a generic native assembly fallback.
const Assets=preload("res://scripts/procedural_animation/director_assets.gd")
const Spatial=preload("res://scripts/procedural_animation/semantic_spatial.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const InkLayout=preload("res://scripts/procedural_animation/visual_layout.gd")
const SpatialLayout=preload("res://scripts/procedural_animation/semantic_spatial_layout.gd")
const Formula=preload("res://scripts/procedural_animation/formula.gd")
const TOOLS=["material_section","particle_structure","series_circuit","flux_meter","ratio","assembly","graph","transmission","piston","comparison","cantilever","wave","oscillator","ac_circuit"]
const BEAT_SECONDS:=4.
const MAX_PANELS:=4

static func _fail(field: String,message: String) -> Dictionary:return {"ok":false,"field":field,"error":field+": "+message}
static func _known(d: Dictionary,keys: Array) -> bool:return d.keys().all(func(k):return k in keys)
static func _number(v: Variant,a: float,b: float) -> bool:return Document._number(v,a,b)

static func prompt(request: String) -> String:
	var text:=request.to_lower()
	var electrical:=["electr","current","voltage","circuit","wire","charge","atom","copper","resistor","battery"].any(func(word):return word in text)
	var flow:=electrical or ["flow","pump","fluid","blood","water","rate","pressure","volume","mass"].any(func(word):return word in text)
	var result:="Tools (options are dictionaries): assembly {parts:[{id,shape,size:[w,h,d],inside?,attach?,beside?,side?,rotation?,material?}],view?:front/side/isometric/top}; shapes box,sphere,cylinder,cone,torus,shell(wall,opening),gear(teeth),spring,tube(points,radius),lathe(profile),extrusion(outline),human(skin),flower,leaf,insect,vessel,bottle. Use qualified panel/part targets with rotate/hinge(axis,by), move/slide(direction:above/below/left/right/front/behind,distance), wave, flap, show/hide qualified parts. Graph {quantity,argument,range:[min,max],x_label,y_label} uses shared model; sweep(quantity,to). Ratio {numerator,denominator,result,labels:[3],units:[3]} shows model quantities. Comparison {values:[2 quantities],labels:[2],maximum:stated common positive bound,unit?,label?} shows synchronized bars; sweep declared quantities. "
	if electrical:result+="material_section {material:copper/metal/etc,carrier:electron/packet/particle,lattice:true,label?}; reveal_interior and demonstrate_flow target the panel. particle_structure {positive:illustrative count,negative:illustrative count,label?}. series_circuit {voltage:declared name or stated number,energy?,charge?,load:resistor/led/motor,label?}; demonstrate_flow, transfer_energy, measure_between, reverse_probes. "
	if electrical and ["alternating","ac circuit","ac voltage","ac current","sinus","polarity","resistive ac"].any(func(word):return word in text):result+="ac_circuit {peak_voltage:stated illustrative V, resistance:stated ohms, period:illustrative display cycle in seconds (2..8),label?}; one connected resistive AC circuit, signed voltage/current, real oscillating electron positions, and synchronized current waveform. show_waveform reveals graph beside circuit; continuous intent for oscillation. Do not use for inductive or capacitive phase shifts. "
	if ["gear","belt","pulley","wheel","motor","transmission","crank"].any(func(word):return word in text):result+="transmission {driver_radius,driven_radius,label?}; operate(target,turns) rotates both wheels and the no-slip belt together. "
	if ["piston","pump","cylinder","engine","compress","pressure"].any(func(word):return word in text):result+="piston {label?,material?,fluid:gas/liquid}; operate(target,to:0..1) moves the rigid piston and chamber volume together. "
	if ["beam","cantilever","bend","deflect","structur","balcony"].any(func(word):return word in text):result+="cantilever {material?,deflection_fraction:illustrative small tip deflection/span,label?}; operate(target,to:0..1) deforms fixed beam and moves its tip load together. "
	if ["wave","sound","light","vibration","longitudinal","transverse","seismic","acoust","ripple"].any(func(word):return word in text):result+="wave {mode:transverse/longitudinal,cycles_per_second:0.15..1,wavelength_fraction:0.5..2 of displayed span,amplitude_fraction:0.04..0.2 of span for transverse or 0.05..0.4 of particle spacing for longitudinal,label?}; shows real local oscillation and traveling phase with a highlighted tracer. Use continuous intent, no actions. "
	if ["pendulum","spring","oscillat","vibration","harmonic","period","frequency","restoring"].any(func(word):return word in text):result+="oscillator {mode:pendulum/spring_mass,cycles_per_second:0.15..1,amplitude:3..15 degrees for small-angle pendulum or 0.05..0.25 of equilibrium spring length,label?}; connected components oscillate together. Use continuous intent, no actions. "
	if flow:result+="flux_meter {packets_per_interval:integer,packet_weight:number,interval:seconds,unit:C/L/g/items,label?}; true crossing count/timer/average. Compare different stated rates using distinct fixed experiments. "
	return result

static func _track(object: Dictionary,channel: String,at: float,v: float) -> void:
	var rows: Array=object.get_or_add("tracks",{}).get_or_add(channel,[])
	if not rows.is_empty() and is_equal_approx(float(rows[-1][0]),at):rows[-1]=[at,v]
	else:rows.append([at,v])
static func _set_channel(object: Dictionary,channel: String,at: float,v: float) -> void:
	var old: float=float(object.get(channel,1. if channel in ["alpha","scale"] else 0.))
	var keys: Array=object.get("tracks",{}).get(channel,[])
	if not keys.is_empty():old=float(keys[-1][1])
	if is_equal_approx(old,v):return
	if at==0.:object[channel]=v;return
	if keys.is_empty():_track(object,channel,0.,old)
	_track(object,channel,maxf(0.,at-.002),old);_track(object,channel,at,v)
static func _show(index: Dictionary,id: String,at: float,visible: bool) -> void:
	if index.has(id):_set_channel(index[id],"alpha",at,1. if visible else 0.)
static func _animate(object: Dictionary,channel: String,at: float,finish: float,v: float) -> void:
	var old: float=float(object.get(channel,1. if channel in ["alpha","scale"] else 0.))
	var keys: Array=object.get("tracks",{}).get(channel,[])
	if not keys.is_empty():old=float(keys[-1][1])
	if keys.is_empty() and at>0.:_track(object,channel,0.,old)
	_track(object,channel,at,old);_track(object,channel,finish,v)

static func _assembly(root: String,panel: Dictionary,beats: Array) -> Dictionary:
	var options: Dictionary=panel.options
	if not _known(options,["parts","view"]):return _fail("assembly","Only named parts and view are accepted.")
	var made:=Spatial.compile(options,str(panel.id),beats,BEAT_SECONDS)
	if not made.ok:return made
	var body: Dictionary={"id":root+"_native","type":"spatial","parent":root,"x":20.,"y":0.,"width":800.,"height":350.,"spatial":made.geometry,"layer":3}
	return {"ok":true,"objects":[body],"main":body.id,"roles":{},"features":["native_spatial_assembly","named_parts","articulated_motion"],"operations":[],"native":made.receipt,"aliases":made.aliases}

static func _graph(root: String,options: Dictionary) -> Dictionary:
	if not _known(options,["quantity","argument","range","x_label","y_label"]) or not options.get("quantity") is String or not options.get("argument") is String or not options.get("range") is Array or options.range.size()!=2 or not _number(options.range[0],-5000.,5000.) or not _number(options.range[1],float(options.range[0]),5000.) or float(options.range[1])==float(options.range[0]) or not options.get("x_label") is String or not options.get("y_label") is String:return _fail("graph","Shared graph needs names, finite increasing range and axis labels.")
	return {"ok":true,"objects":[{"id":root+"_plot","type":"graph","parent":root,"x":35.,"y":15.,"width":770.,"height":320.,"model":{"quantity":options.quantity,"argument":options.argument,"auto_y":true},"x_min":options.range[0],"x_max":options.range[1],"x_label":options.x_label,"y_label":options.y_label,"color":"59e3d0","stroke":4.}],"main":root+"_plot","roles":{},"features":["shared_model_graph","synchronized_cursor"],"operations":[]}

static func _build(root: String,panel: Dictionary,beats: Array,first: int,duration: float) -> Dictionary:
	var opt: Dictionary=panel.options
	match panel.tool:
		"material_section":return Assets.material_section(root,opt)
		"particle_structure":return Assets.particle_structure(root,opt)
		"series_circuit":return Assets.series_circuit(root,opt)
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
		"ac_circuit":return Assets.ac_circuit(root,opt,float(first)*BEAT_SECONDS)
	return _fail("director.tool","Unknown tool.")

static func compile(source: Dictionary) -> Dictionary:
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
		if shown.size()==2 and shown.any(func(name):return panels[name].tool not in ["assembly"]):return _fail("beats[%d].focus"%i,"Use sequential detailed panels or one comparison recipe; only two native assemblies can share the view.")
		active.append(shown)
	var model: Variant=source.get("model",{})
	if not model is Dictionary or not _known(model,["parameters","derived","simulation"]):return _fail("model","Use declared shared quantities.")
	var scene: Dictionary={"version":2,"title":source.title,"duration":duration,"loop":false,"objects":[]}
	for key in model:scene[key]=model[key].duplicate(true) if model[key] is Dictionary else model[key]
	var index: Dictionary={};var recipes: Dictionary={};var records: Dictionary={};var expected: Array=[];var detail: Array=[]
	var ordinal:=0
	for name in panels:
		if not first.has(name):return _fail("director.panels","Every panel must be used in narration.")
		ordinal+=1
		var root: String="d"+str(ordinal)
		var made:=_build(root,panels[name],beats,int(first[name]),duration)
		if not made.get("ok",false):return _fail("director."+str(name),str(made.get("error","Invalid illustration.")))
		var group: Dictionary={"id":root,"type":"group","x":60.,"y":98.,"alpha":0.,"scale":1.,"presentation_group":true}
		scene.objects.append(group);index[root]=group
		for item: Dictionary in made.objects:
			if index.has(item.id):return _fail("director","Duplicate runtime identity.")
			scene.objects.append(item);index[item.id]=item
		if made.has("topology"):
			if scene.has("topology"):return _fail("director","One connected circuit network per animation; compare values within it.")
			scene.topology=made.topology
		for quantity in made.get("derived",{}):
			var definitions: Dictionary=scene.get_or_add("derived",{})
			if definitions.has(quantity) or scene.get("parameters",{}).has(quantity):return _fail("director."+str(name),"Generated model name conflicts with a declared shared quantity: "+str(quantity))
			definitions[quantity]=made.derived[quantity]
		if made.has("measurements"):scene.get_or_add("measurements",[]).append_array(made.measurements)
		if made.has("expected"):expected.append(made.expected)
		made.root=root;recipes[name]=made;records[name]={"id":root,"body_id":made.main}
		for alias in made.get("aliases",{}):records[alias]={"id":root,"body_id":made.main,"spatial_part":made.aliases[alias]}
		detail.append({"panel":name,"tool":panels[name].tool,"features":made.features,"drawables":made.objects.filter(func(item):return item.type not in ["group","text","value","line","arrow"]).size(),"native":made.get("native",{})})
		# Initial feature visibility is derived from the actual recipe actions.
		var operations: Array=[]
		for beat in beats:
			for action in beat.get("actions",[]):
				if action is Dictionary and action.get("target")==name:operations.append(action.get("op"))
		var roles: Dictionary=made.roles
		if "reveal_interior" in operations:_show(index,str(roles.get("interior","")),0.,false)
		else:_show(index,str(roles.get("cover","")),0.,false)
		if "demonstrate_flow" in operations:_show(index,str(roles.get("flow","")),0.,false)
		_show(index,str(roles.get("probes","")),0.,false)
		_show(index,str(roles.get("reverse","")),0.,false)
		_show(index,str(roles.get("energy","")),0.,false)
		if "show_waveform" in operations:
			_show(index,str(roles.get("waveform","")),0.,false)
			index[roles.circuit].x=220.
	var sweeps: Dictionary={};var reversed: Dictionary={};var motion_state: Dictionary={};var action_receipts: Array=[]
	for i in beats.size():
		var beat: Dictionary=beats[i];var at:=float(i)*BEAT_SECONDS
		var visible: Array=active[i]
		for name in recipes:
			var group: Dictionary=index[recipes[name].root]
			var slot: int=visible.find(name)
			_set_channel(group,"alpha",at,0. if slot<0 else 1.)
			if slot>=0:
				var split: bool=visible.size()==2
				_set_channel(group,"scale",at,.52 if split else 1.)
				_set_channel(group,"x",at,24.+float(slot)*468. if split else 60.)
				_set_channel(group,"y",at,170. if split else 98.)
		for action in beat.get("actions",[]):
			if not action is Dictionary or not action.get("op") is String:return _fail("beats[%d].actions"%i,"Use a named operation.")
			var op: String=action.op
			if op=="sweep":
				var name: Variant=action.get("quantity")
				var params: Dictionary=scene.get("parameters",{})
				if not name is String or not params.has(name) or not params[name] is Array or params[name].size()!=3 or not _number(action.get("to"),float(params[name][1]),float(params[name][2])):return _fail("beats[%d].sweep"%i,"Sweep a bounded shared parameter.")
				sweeps.get_or_add(name,[]).append({"at":at,"to":float(action.to)});continue
			var target: Variant=action.get("target")
			if not target is String:return _fail("beats[%d].actions"%i,"Operation needs a panel or named part.")
			var name: String=target.get_slice("/",0)
			if not recipes.has(name) or name not in visible:return _fail("beats[%d].actions"%i,"Operate a visible declared panel.")
			if "/" in target and panels[name].tool=="assembly":continue
			var recipe: Dictionary=recipes[name]
			var roles: Dictionary=recipe.roles
			if op not in recipe.operations:return _fail("beats[%d].actions"%i,"Operation "+op+" is not implemented for "+str(panels[name].tool)+".")
			match op:
				"operate":
					var tool: String=panels[name].tool
					if tool=="transmission":
						if not _number(action.get("turns"),-3.,3.) or absf(float(action.turns))<.001:return _fail("beats[%d].operate"%i,"Transmission needs a nonzero bounded number of driver turns.")
						var prior: float=float(motion_state.get(name,0.))
						var next: float=prior+360.*float(action.turns)
						_animate(index[roles.driver],"rotation",at,at+3.68,next)
						_animate(index[roles.driven],"rotation",at,at+3.68,next*float(recipe.ratio))
						index[roles.driver].track_easing={"rotation":"linear"};index[roles.driven].track_easing={"rotation":"linear"}
						var marker: Dictionary=index[roles.marker]
						var delta: float=-deg_to_rad(next-prior)*float(recipe.radius)/float(recipe.path_length)
						marker.follow.progress+="+"+str(delta)+"*clampf((t-"+str(at)+")/3.68,0,1)"
						motion_state[name]=next
					elif tool=="cantilever":
						if not _number(action.get("to"),0.,1.):return _fail("beats[%d].operate"%i,"Illustrative load fraction is 0..1.")
						var prior: float=float(motion_state.get(name,0.))
						var next: float=float(action.to)
						var beam: Dictionary=index[roles.beam]
						var keys: Array=beam.get_or_add("tracks",{}).get_or_add("points",[])
						for frame in [[at,prior],[at+3.68,next]]:
							var points: Array=[]
							for j in 17:
								var s:=float(j)/16.
								points.append([170.+580.*s,158.+float(recipe.tip_deflection)*float(frame[1])*s*s*(3.-s)/2.])
							if not keys.is_empty() and is_equal_approx(float(keys[-1][0]),float(frame[0])):keys[-1]=[frame[0],points]
							else:keys.append([frame[0],points])
						# Morph tracks and attached load share the same timing.
						_animate(index[roles.load],"y",at,at+3.68,114.+float(recipe.tip_deflection)*next)
						motion_state[name]=next
					elif tool=="piston":
						if not _number(action.get("to"),0.,1.):return _fail("beats[%d].operate"%i,"Piston position is a fraction in 0..1.")
						var x: float=lerpf(410.,620.,float(action.to))
						_animate(index[roles.piston],"x",at,at+3.68,x)
						_animate(index[roles.fluid],"x",at,at+3.68,x)
						_animate(index[roles.fluid],"width",at,at+3.68,729.-x)
				"reveal_interior":
					_show(index,roles.interior,at,true)
					var cover: Dictionary=index[roles.cover]
					# Wipe the exterior section away from right to left. A real
					# moving section boundary exposes the lattice; opacity alone
					# is not physical progression evidence in the classroom audit.
					_animate(cover,"width",at,at+1.75,2.)
					_animate(cover,"alpha",at+1.5,at+1.75,0.)
				"demonstrate_flow":_show(index,roles.flow,at,true)
				"transfer_energy":
					if str(roles.get("energy","")).is_empty():return _fail("beats[%d].actions"%i,"Declare energy and charge for transfer comparison.")
					_show(index,roles.energy,at,true);_show(index,roles.probes,at,false)
					_show(index,roles.flow,at,true)
				"show_waveform":
					# Make space before revealing the calibrated plot. This is
					# framing, not evidence of physical oscillation.
					_animate(index[roles.circuit],"x",at,at+.65,0.)
					_show(index,roles.waveform,at+.65,true)
				"measure_between":
					_show(index,roles.energy,at,false);_show(index,roles.probes,at,true)
				"reverse_probes":
					_show(index,roles.probes,at,true);_show(index,roles.energy,at,false)
					var old_state: bool=bool(reversed.get(name,false))
					var state: bool=not old_state;reversed[name]=state
					var source_group: String=roles.reverse if old_state else roles.forward
					var destination_group: String=roles.forward if old_state else roles.reverse
					var finish: float=at+2.
					_show(index,source_group,at,true);_show(index,destination_group,at,false)
					_show(index,roles.reading,at,false)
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
						if keys.is_empty() and at>0.:keys.append([0.,original])
						for frame in [[at,original],[at+.5,withdrawn],[at+1.5,crossed],[finish,destination_points],[finish+.002,original]]:
							if not keys.is_empty() and is_equal_approx(float(keys[-1][0]),float(frame[0])):keys[-1]=frame
							else:keys.append(frame)
						_animate(tip,"x",at,at+.5,float(probe[2]))
						_animate(tip,"y",at+.5,at+1.5,float(destination_points[0][1]))
						_animate(tip,"x",at+1.5,finish,135.)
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
					reading.bindings.value="("+recipe.voltage+")*"+polarity
			action_receipts.append({"beat":i+1,"panel":name,"operation":op})
	for name in sweeps:
		var parameter: Array=scene.parameters[name]
		var previous:=float(parameter[0]);var formula:=str(previous);var last:=-1.
		for event in sweeps[name]:
			if float(event.at)<=last:return _fail("model."+name,"One sweep per beat.")
			last=float(event.at)
			formula+="+"+str(float(event.to)-previous)+"*clampf((t-"+str(last)+")/3.68,0,1)"
			previous=float(event.to)
		var derived: Dictionary=scene.get_or_add("derived",{})
		if derived.has(name):return _fail("model."+name,"Competing model definition.")
		derived[name]={"expression":formula,"min":parameter[1],"max":parameter[2]}
		scene.parameters.erase(name)
	if scene.objects.size()>Document.OBJECTS_V2:return _fail("director","Expanded illustration exceeds the native scene budget. Use fewer panels or less repeated detail.")
	var normalized:=Document.normalize_authoring_scene(scene)
	if not normalized.ok:return _fail("director.scene",str(normalized.error))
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
		var fitted:=SpatialLayout.fit(framing_player,id,beats,records,BEAT_SECONDS,times,panels[name].options.get("view","auto")=="auto")
		if not fitted.ok:return _fail("director."+str(name),str(fitted.get("error","Cannot frame native assembly.")))
		for item: Dictionary in normalized.scene.objects:
			if item.id==id:item.spatial.camera=fitted.camera;break
		native_views[name]=fitted.views
	var final_check:=Document.compile(normalized.scene)
	if not final_check.ok:return _fail("director.scene",str(final_check.error))
	var quality:=_quality(normalized.scene,beats,records,recipes,active,expected)
	# The ordinary presentation compiler consumes the same source; only the
	# executable director operations have been expanded away.
	for beat in beats:
		beat.erase("actions");beat.erase("show");beat.erase("hide");beat.erase("annotations")
	return {"ok":true,"scene":normalized.scene,"beats":beats,"records":records,"receipt":{"director_version":1,"director_tools":detail,"director_actions":action_receipts,"director_quality":quality,"object_count":scene.objects.size(),"layout_check":quality.layout,"model_measurements":expected,"native_views":native_views}}

## Sample actual runtime geometry, carrier locations, native transforms and
## numeric values. Presentation-only panning cannot satisfy process motion.
static func _quality(scene: Dictionary,beats: Array,records: Dictionary,recipes: Dictionary,active: Array,expected: Array) -> Dictionary:
	var player:=Player.new()
	if not player.load_scene(scene):return {"ok":false,"issues":[{"message":"Director scene could not be sampled."}],"layout":{"ok":false,"issues":[{"message":"Director layout could not be sampled."}]}}
	var issues: Array=[];var samples: Array=[];var layout_issues: Array=[];var layout_seen: Dictionary={}
	var allowed:=Rect2(0.,76.,960.,427.)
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
		for fraction in [.08,.34,.62,.88]:
			player.seek(begin+float(fraction)*BEAT_SECONDS)
			var layout:=InkLayout.sample(player,Transform2D.IDENTITY,allowed)
			for issue: Dictionary in InkLayout.sample_issues(layout,18.):
				var key:=str(issue.code)+":"+str(issue.field)
				if not layout_seen.has(key):layout_seen[key]=true;layout_issues.append(issue)
			var snapshot: Dictionary={}
			var count:=0
			for item: Dictionary in player.ordered:
				if item.type in ["group","camera","text","value","equation","table"] or not player.visible_at_time(item) or float(player.object_pose(item).alpha)<.15:continue
				var pose: Dictionary=player.object_pose(item,false)
				var state: Array=[pose.transform,player.property(item,"progress"),player.property(item,"width"),player.property(item,"height")]
				if item.type=="path" and (item.has("connection") or item.get("tracks",{}).has("points")):state.append(player.path_geometry(item.id,false).points)
				if item.type=="component":state.append(player.property(item,"polarity"))
				if item.type=="particles":state.append(player.particle_samples(item))
				elif item.type=="spatial":
					var spatial: Script=load("res://scripts/procedural_animation/spatial_document.gd")
					state.append(spatial.world_states(player.compiled.spatial_scenes[item.id],player.inputs,player.clock))
				elif item.type=="graph":
					var cursor: Vector2=player.graph_cursor(item)
					if cursor.is_finite():state.append(cursor)
					if item.has("function"):
						for fraction2 in [0.,.25,.5,.75,1.]:
							var point: Vector2=player.sample_point(item.id,lerpf(player.property(item,"x_min"),player.property(item,"x_max"),float(fraction2)))
							if point.is_finite():state.append(point)
				snapshot[item.id]=state
				if item.type not in ["line","arrow","path","arc"]:count+=1
			geometry_count=maxi(geometry_count,count)
			if not before.is_empty():
				# Appearance/disappearance, opacity and presentation framing
				# alone are staging, not physical motion. Compare actual
				# geometry while the same object remains visible.
				for id in snapshot:
					if before.has(id) and before[id]!=snapshot[id]:changed[id]=true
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
		if geometry_count<2 and not active[i].any(func(name):return recipes[name].features.has("native_spatial_assembly") or recipes[name].features.has("shared_model_graph")):issues.append({"beat":i+1,"code":"insufficient_visual_structure","message":"Beat %d has no recognizable multi-part visual subject."%(i+1)})
		if moving_required and changed.is_empty():issues.append({"beat":i+1,"code":"missing_physical_motion","message":"Beat %d describes a process but no visible physical state changes."%(i+1)})
		samples.append({"beat":i+1,"visible_non_line_geometry":geometry_count,"changing_objects":changed.size(),"panels":active[i]})
	for measurement in expected:
		player.seek(float(measurement.at))
		var actual: float=float(player.measurements.get(measurement.measurement,NAN))
		if not is_finite(actual) or absf(actual-float(measurement.amount))>.0001:issues.append({"code":"measurement_mismatch","message":"Illustrated packet crossings do not match the declared experiment.","expected":measurement.amount,"actual":actual})
	return {"ok":issues.is_empty(),"issues":issues,"beats":samples,"layout":{"ok":layout_issues.is_empty(),"issues":layout_issues,"sample_count":beats.size()*4},"evidence":"sampled runtime geometry, physical poses, label metrics and measured crossings; not a human or rendered semantic review"}
