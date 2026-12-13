extends RefCounted
## Optional semantic layout authoring, compiled once into ordinary V2 data.
## No scene names, scientific facts or finished lessons are stored here.
## Geometry, simulation and all existing consumers keep one canonical scene.
const STAGE:=Rect2(32.,100.,896.,375.)
const MAX_STAGES:=10
const MAX_SUBJECTS:=2
const LABELS:=["text","equation","value"]
const LAYOUTS:=["single","split","comparison","diagram_graph","graph_inset","stacked"]

static func prompt_schema() -> String:
	return """V2 composition is optional engine-managed directing: composition:{layout:'single'|'split'|'comparison'|'diagram_graph'|'graph_inset'|'stacked',subjects:[1..2 top-level object/group IDs],annotations:[optional text/value IDs],essential_labels:[optional IDs],stages:[{at:scene seconds,focus:[IDs],show:[IDs],retire:[IDs],view:'overview'|'closeup'}]}. Build each physical assembly under ONE group in its natural local coordinates; all its parts stay connected. A graph can be a separate subject. The engine uniformly fits whole motion envelopes, allocates readable graphs, places attached annotations, and compiles explicit reveals/retirements/focus/real camera zooms. Stages start at 0 and increase, max10. show/retire change presentation, never model formulas. annotations contain only text/equation/value IDs; use stage focus/show/retire for geometry. Supporting labels follow focus; essential_labels stay available. Put at most 4 supporting labels in each focus, max6 essential+support labels. For closeup, focus the actual part to enlarge, not a text saying close-up. Leave camera objects out when using composition. Preserve every requested process action using bindings/tracks; composition alone does not animate the physics."""

static func supported_capabilities() -> Array:
	return ["semantic_composition","motion_envelope_layout","graph_panels","staged_visibility","annotation_focus","measured_closeups"]

static func _fail(message: String,field: String="composition") -> Dictionary:
	var issue: Dictionary={"category":"visual","code":"composition_layout","severity":"error","field":field,"object_id":field.trim_prefix("composition."),"message":message,"repair_scope":["composition","parent","anchor","x","y","width","height","font","tracks"]}
	return {"ok":false,"error":message,"issues":[issue],"repairs":[]}

static func _known(value: Dictionary,fields: Array) -> bool:
	return value.keys().all(func(key):return key in fields)

static func _ids(value: Variant,indexed: Dictionary,maximum: int=96) -> bool:
	return value is Array and value.size()<=maximum and value.all(func(id):return id is String and indexed.has(id))

static func _new_id(indexed: Dictionary,prefix: String) -> String:
	for index in 96:
		var id:=prefix+str(index)
		if not indexed.has(id):return id
	return ""

static func _descendant(id: String,root: String,indexed: Dictionary) -> bool:
	var visited: Dictionary={}
	while not id.is_empty() and indexed.has(id) and not visited.has(id):
		if id==root:return true
		visited[id]=true
		id=str(indexed[id].get("parent",""))
	return false

static func _related(id: String,focus: Array,indexed: Dictionary) -> bool:
	for target in focus:
		if _descendant(id,str(target),indexed) or _descendant(str(target),id,indexed):return true
	var anchor: Dictionary=indexed.get(id,{}).get("anchor",{})
	if anchor.has("to"):
		for target in focus:
			if _descendant(str(anchor.to),str(target),indexed):return true
	return false

static func _panel_regions(layout: String,count: int,ratio: float) -> Array:
	if count==1:return [STAGE]
	var gap:=30.
	if layout=="stacked":
		var height:=(STAGE.size.y-gap)*.5
		return [Rect2(STAGE.position,Vector2(STAGE.size.x,height)),Rect2(STAGE.position+Vector2(0.,height+gap),Vector2(STAGE.size.x,height))]
	var width:=(STAGE.size.x-gap)*ratio
	return [Rect2(STAGE.position,Vector2(width,STAGE.size.y)),Rect2(STAGE.position+Vector2(width+gap,0.),Vector2(STAGE.size.x-width-gap,STAGE.size.y))]

static func _sample_times(scene: Dictionary) -> Array[float]:
	var duration:=float(scene.get("duration",1.))
	var result: Array[float]=[]
	for index in 17:result.append(duration*float(index)/16.)
	for item: Dictionary in scene.objects:
		for channel in item.get("tracks",{}):
			for key in item.tracks[channel]:
				if key is Array and not key.is_empty() and result.size()<49:
					var at:=clampf(float(key[0]),0.,duration)
					if at not in result:result.append(at)
	for at in scene.get("critical_times",[]):
		if result.size()<65 and float(at) not in result:result.append(float(at))
	result.sort()
	return result

static func _envelope(player: RefCounted,id: String,times: Array,indexed: Dictionary) -> Rect2:
	var bounds:=Rect2()
	var found:=false
	for at in times:
		player.seek(float(at))
		for item: Dictionary in player.ordered:
			if item.type in ["group","camera"] or not _descendant(str(item.id),id,indexed):continue
			var pose: Dictionary=player.object_pose(item)
			var region: Rect2=(pose.transform as Transform2D)*(player.visual_bounds(item) as Rect2)
			if not region.has_area():region=region.grow(maxf(2.,player.property(item,"stroke")))
			if not region.position.is_finite() or not region.size.is_finite():continue
			bounds=region if not found else bounds.merge(region)
			found=true
	return bounds

static func _wrapper(scene: Dictionary,indexed: Dictionary,id: String,prefix: String="cp_stage_") -> Dictionary:
	var item: Dictionary=indexed[id]
	var wrapper_id:=_new_id(indexed,prefix)
	var wrapper: Dictionary={"id":wrapper_id,"type":"group"}
	if item.has("parent"):wrapper.parent=item.parent
	item.parent=wrapper_id
	indexed[wrapper_id]=wrapper
	scene.objects.append(wrapper)
	return wrapper

static func _add_key(keys: Array,at: float,value: float) -> void:
	if not keys.is_empty() and is_equal_approx(float(keys[-1][0]),at):keys[-1]=[at,value]
	else:keys.append([at,value])

static func _transition_span(stages: Array,index: int,duration: float) -> float:
	var remaining:=duration-float(stages[index].at)
	if index+1<stages.size():remaining=minf(remaining,float(stages[index+1].at)-float(stages[index].at))
	return minf(.45,remaining*.8)

static func _transition_keys(stages: Array,values: Array,duration: float,phase: String="alpha",camera_changes: Array=[]) -> Array:
	var keys: Array=[]
	var previous:=float(values[0])
	_add_key(keys,0.,previous)
	for index in range(1,stages.size()):
		var at:=float(stages[index].at)
		var next:=float(values[index])
		if is_equal_approx(next,previous):continue
		var span:=_transition_span(stages,index,duration)
		var begin:=at
		var finish:=at+span
		if index<camera_changes.size() and camera_changes[index]:
			# Retire old annotations/panels before moving their coordinate
			# system. Reveal the next panel only once its camera is in place.
			# Concurrent reveal/zoom briefly clipped axes at every transition.
			if phase=="camera":begin=at+span/3.;finish=at+span*2./3.
			elif previous>=.15 and next<.15:finish=at+span/3.
			elif previous<.15 and next>=.15:begin=at+span*2./3.
		_add_key(keys,begin,previous)
		_add_key(keys,finish,next)
		previous=next
	if keys.size()==1:keys.append([duration,previous])
	return keys

## Correct classification, never the referenced object's geometry.
## Unknown IDs and malformed lists still fail normal validation.
static func normalize_annotation_roles(descriptor: Dictionary,indexed: Dictionary) -> Array:
	var repairs: Array=[]
	for field in ["annotations","essential_labels"]:
		var supplied: Variant=descriptor.get(field,[])
		if not _ids(supplied,indexed,24):continue
		var labels: Array=[]
		var geometry: Array=[]
		for id in supplied:
			if indexed[id].get("type") in LABELS:
				if id not in labels:labels.append(id)
			else:geometry.append(id)
		if labels!=supplied:
			descriptor[field]=labels
			repairs.append({"code":"annotation_roles","field":"composition."+field,"before":supplied,"after":labels,"geometry_ids":geometry,"reason":"Only text, equations and values are labels; preserve geometry and explicit stage controls."})
	return repairs

static func normalize(source: Dictionary) -> Dictionary:
	if not source.has("composition"):return {"ok":true,"scene":source,"repairs":[],"issues":[]}
	var scene:=source.duplicate(true)
	var descriptor: Variant=scene.get("composition")
	if not descriptor is Dictionary or not _known(descriptor,["layout","subjects","annotations","essential_labels","stages","ratio"]):return _fail("Composition uses layout, subjects, annotations, essential_labels, stages and optional ratio only.")
	var version: Variant=scene.get("version",1)
	if not (version is float or version is int) or float(version)!=2.:return _fail("Semantic composition requires version 2.")
	if not scene.get("objects") is Array or scene.objects.size()>80:return _fail("Composition reserves space for presentation groups; author at most 80 objects.")
	var indexed: Dictionary={}
	for item in scene.objects:
		if not item is Dictionary or not item.get("id") is String or indexed.has(item.id):return _fail("Composition needs unique object identities before layout.")
		indexed[item.id]=item
		if item.get("type")=="camera":return _fail("Use composition closeup/overview stages or a custom camera, not both.")
	var subjects: Variant=descriptor.get("subjects",[])
	if not _ids(subjects,indexed,MAX_SUBJECTS) or subjects.is_empty():return _fail("Composition needs one or two existing subject IDs.","composition.subjects")
	if subjects.size()==2 and subjects[0]==subjects[1]:return _fail("Each subject has one unique layout slot.","composition.subjects")
	for id in subjects:
		if indexed[id].has("parent") or indexed[id].has("anchor") or indexed[id].has("follow") or indexed[id].get("type") in ["text","value","equation","camera"]:return _fail("A subject must be an independent top-level physical group, object, graph or spatial region: "+str(id),"composition.subjects")
	var layout:=str(descriptor.get("layout","single" if subjects.size()==1 else "split"))
	if layout not in LAYOUTS or (layout=="single" and subjects.size()!=1):return _fail("Choose a supported layout matching the subject count.")
	var ratio: Variant=descriptor.get("ratio",.4 if layout=="diagram_graph" else .65 if layout=="graph_inset" else .5)
	if not (ratio is float or ratio is int) or not is_finite(float(ratio)) or float(ratio)<.3 or float(ratio)>.7:return _fail("Composition ratio must be a finite number between 0.3 and 0.7.")
	var role_repairs:=normalize_annotation_roles(descriptor,indexed)
	var annotations: Variant=descriptor.get("annotations",[])
	var essential: Variant=descriptor.get("essential_labels",[])
	if not _ids(annotations,indexed,24) or not _ids(essential,indexed,6):return _fail("Annotations and essential labels must name existing labels, with at most six essential labels.")
	for id in annotations+essential:
		if indexed[id].get("type") not in LABELS:return _fail("Only text, equations and value readouts are annotation labels: "+str(id))
	var stages: Variant=descriptor.get("stages",[])
	if not stages is Array or stages.size()>MAX_STAGES:return _fail("Composition supports at most ten ordered stages.")
	var raw_duration: Variant=scene.get("duration",0.)
	if not (raw_duration is float or raw_duration is int):return _fail("Composition requires a numeric scene duration.")
	var duration:=float(raw_duration)
	if duration<=0. or not is_finite(duration):return _fail("Composition requires a valid scene duration.")
	var previous:=-1.
	for stage in stages:
		if not stage is Dictionary or not _known(stage,["at","focus","show","retire","view"]):return _fail("Stage uses at, focus, show, retire and optional view only.")
		var at: Variant=stage.get("at")
		if not (at is float or at is int) or not is_finite(float(at)) or float(at)<=previous or float(at)>=duration or (previous<0. and float(at)!=0.):return _fail("Stages start at zero and use increasing scene times before the end.")
		previous=float(at)
		for field in ["focus","show","retire"]:
			if not _ids(stage.get(field,[]),indexed,24):return _fail("Stage "+field+" must name existing objects.")
		if stage.get("view","overview") not in ["overview","closeup"]:return _fail("A stage view is overview or closeup.")
		if stage.get("view","")=="closeup" and stage.get("focus",[]).is_empty():return _fail("A real closeup needs the part or group to frame.")
		for id in stage.get("show",[]):
			if id in stage.get("retire",[]):return _fail("An object cannot be shown and retired in the same stage: "+str(id))
	scene.erase("composition")
	# Dynamic load prevents a preload cycle with Document. The stripped scene
	# re-enters normal validation once, so unsafe formulas never reach layout.
	var player_script: Script=load("res://scripts/procedural_animation/playback.gd")
	var player: RefCounted=player_script.new()
	if not player.load_scene(scene):return _fail("The underlying scene must compile before semantic layout: "+str(load("res://scripts/procedural_animation/document.gd").compile(scene).get("error","unknown structural issue")))
	var repairs: Array=role_repairs
	var times:=_sample_times(scene)
	var regions:=_panel_regions(layout,subjects.size(),float(ratio))
	var wrappers: Dictionary={}
	for index in subjects.size():
		var id:=str(subjects[index])
		var item: Dictionary=indexed[id]
		var region: Rect2=regions[index]
		if item.type in ["graph","spatial"]:
			for channel in ["x","y","width","height","rotation","scale"]:
				if item.get("bindings",{}).has(channel) or item.get("tracks",{}).has(channel):return _fail("Panel "+id+" has an authored "+channel+" animation; place it in a group for uniform fitting instead of panel reflow.")
			if not is_zero_approx(float(item.get("rotation",0.))) or not is_equal_approx(float(item.get("scale",1.)),1.) or item.has("pivot") or item.has("origin"):return _fail("A reflowed graph/spatial subject uses an unrotated top-left panel. Put custom transforms inside a group.")
			item.x=region.position.x;item.y=region.position.y;item.width=region.size.x;item.height=region.size.y
			if item.type=="graph" and region.size.y<244.:return _fail("This layout leaves too little plotting height after readable graph labels; use side-by-side panels.")
			wrappers[id]=_wrapper(scene,indexed,id,"cp_panel_")
			repairs.append({"code":"semantic_panel_layout","object_id":id,"field":"composition","after":[region.position.x,region.position.y,region.size.x,region.size.y],"reason":"Allocated a complete readable panel; mathematical domain and values are unchanged."})
			continue
		var envelope:=_envelope(player,id,times,indexed).grow(12.)
		if not envelope.has_area():return _fail("Subject "+id+" has no measurable artwork to frame.")
		var gain:=minf(region.size.x/envelope.size.x,region.size.y/envelope.size.y)
		gain=minf(gain,4.)
		for child: Dictionary in player.ordered:
			if child.type not in LABELS or not _descendant(str(child.id),id,indexed):continue
			for at in times:
				player.seek(float(at))
				var transform: Transform2D=player.object_pose(child).transform
				if player.property(child,"font")*minf(transform.x.length(),transform.y.length())*gain<18.:return _fail("Fitting "+id+" would make "+str(child.id)+" unreadable. Split stages or move supporting labels outside the physical assembly.")
		var wrapper:=_wrapper(scene,indexed,id,"cp_subject_")
		wrapper.presentation_group=true
		wrapper.scale=gain
		var offset:=region.get_center()-envelope.get_center()*gain
		wrapper.x=offset.x;wrapper.y=offset.y
		wrappers[id]=wrapper
		repairs.append({"code":"semantic_subject_layout","object_id":id,"field":"composition","scale":gain,"motion_samples":times.size(),"reason":"Uniformly fitted the complete sampled motion envelope; all child geometry keeps its proportions and attachment transforms."})
	if not player.load_scene(scene):return _fail("Expanded subject layout failed validation: "+str(load("res://scripts/procedural_animation/document.gd").compile(scene).get("error","unknown structural issue")))
	if stages.is_empty():stages=[{"at":0.,"focus":subjects}]
	var managed: Dictionary={}
	for stage: Dictionary in stages:
		for id in stage.get("show",[])+stage.get("retire",[]):managed[id]=true
	for id in annotations:managed[id]=true
	for id in subjects:managed[id]=true
	var shown: Dictionary={}
	for id in managed:
		var first_show:=-1.
		for stage: Dictionary in stages:
			if id in stage.get("show",[]):first_show=float(stage.at);break
		shown[id]=first_show<=0.
	var values: Dictionary={}
	for id in managed:values[id]=[]
	var camera_x: Array=[];var camera_y: Array=[];var camera_scale: Array=[]
	var need_camera:=false
	for stage: Dictionary in stages:
		var focus: Array=stage.get("focus",[])
		for id in stage.get("retire",[]):shown[id]=false
		for id in stage.get("show",[]):shown[id]=true
		var visible_labels:=0
		for id in managed:
			var alpha:=1. if shown[id] else 0.
			if id in annotations and id not in essential and not focus.is_empty() and not _related(str(id),focus,indexed):alpha=0.
			if id in subjects and not focus.is_empty() and not _related(str(id),focus,indexed):alpha*=.42
			if id in annotations and alpha>.15:visible_labels+=1
			values[id].append(alpha)
		for id in essential:
			if id not in annotations:visible_labels+=1
		if visible_labels>6:return _fail("Stage at "+str(stage.at)+" has more than six independent annotation labels. Focus fewer labels or introduce them in later stages.")
		var target:=Vector2(480.,278.)
		var zoom:=1.
		# A later supporting panel must not reserve half an empty screen.
		# Frame the lone visible assembly while teaching its opening state,
		# then return to the coordinated split when the second view appears.
		var visible_subjects: Array=[]
		for id in subjects:
			if bool(shown.get(id,true)):visible_subjects.append(id)
		if subjects.size()>1 and visible_subjects.size()==1:
			var visible_bounds:=_envelope(player,str(visible_subjects[0]),[float(stage.at)],indexed).grow(28.)
			if visible_bounds.has_area():
				zoom=clampf(minf(STAGE.size.x/visible_bounds.size.x,STAGE.size.y/visible_bounds.size.y),1.,2.5)
				target=visible_bounds.get_center();need_camera=true
		if stage.get("view","overview")=="closeup":
			var bounds:=Rect2();var found:=false
			for id in focus:
				var envelope:=_envelope(player,str(id),[float(stage.at)],indexed)
				if not envelope.has_area():continue
				bounds=envelope if not found else bounds.merge(envelope);found=true
			if not found:return _fail("Closeup focus has no visible geometry.")
			bounds=bounds.grow(28.)
			zoom=clampf(minf(STAGE.size.x/bounds.size.x,STAGE.size.y/bounds.size.y),1.,3.)
			if zoom<1.15:return _fail("The requested closeup would not enlarge the selected feature; select a smaller part.")
			target=bounds.get_center();need_camera=true
		camera_x.append(target.x);camera_y.append(target.y);camera_scale.append(zoom)
	var camera_changes: Array=[false]
	for index in range(1,stages.size()):
		camera_changes.append(not is_equal_approx(float(camera_x[index]),float(camera_x[index-1])) or not is_equal_approx(float(camera_y[index]),float(camera_y[index-1])) or not is_equal_approx(float(camera_scale[index]),float(camera_scale[index-1])))
	for id in managed:
		var wrapper: Dictionary=wrappers[id] if wrappers.has(id) else _wrapper(scene,indexed,str(id))
		wrapper.tracks={"alpha":_transition_keys(stages,values[id],duration,"alpha",camera_changes)}
		wrapper.easing="smooth"
	if need_camera:
		var camera_id:=_new_id(indexed,"cp_camera_")
		scene.objects.append({"id":camera_id,"type":"camera","easing":"smooth","tracks":{"x":_transition_keys(stages,camera_x,duration,"camera",camera_changes),"y":_transition_keys(stages,camera_y,duration,"camera",camera_changes),"scale":_transition_keys(stages,camera_scale,duration,"camera",camera_changes)}})
		var critical: Array=scene.get("critical_times",[]).duplicate()
		for index in range(1,stages.size()):
			if not camera_changes[index]:continue
			for fraction in [1./6.,.5,5./6.]:
				var at:=float(stages[index].at)+_transition_span(stages,index,duration)*float(fraction)
				if critical.size()<32 and at not in critical:critical.append(at)
		scene.critical_times=critical
	for id in annotations+essential:indexed[id].label_orientation="screen"
	if scene.objects.size()>96:return _fail("Composition expansion exceeds the 96-object safety limit. Reduce independent staging groups.")
	repairs.append({"code":"semantic_staging","field":"composition.stages","stages":stages.size(),"managed_annotations":annotations.size(),"real_camera":need_camera,"reason":"Compiled presentation-only groups and camera tracks; simulation properties remain unchanged."})
	return {"ok":true,"scene":scene,"repairs":repairs,"issues":[]}
