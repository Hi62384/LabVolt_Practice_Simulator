extends RefCounted
## Bounded diagnostic recovery. Keep actual authored objects and words, never
## replace a failed explanation with a fabricated numerical model or claim
## independent approval. Each isolated beat is recompiled from source.
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Repair=preload("res://scripts/procedural_animation/semantic_repair.gd")
const Contract=preload("res://scripts/procedural_animation/semantic_authoring_contract.gd")
const MAX_RECOVERY_MS:=5000

static func _normalized(text: String) -> String:
	return RegEx.create_from_string("\\s+").sub(text," ",true).strip_edges()

static func _strings(value: Variant) -> Array:
	return value.filter(func(id):return id is String and not id.is_empty()) if value is Array else []

static func _add_id(ids: Array,value: Variant) -> void:
	if value is String and not value.is_empty() and value not in ids:ids.append(value)

static func _ids_for_beat(beat: Dictionary) -> Array:
	var ids:=_strings(beat.get("focus",[]))
	var actions: Variant=beat.get("actions",[])
	if actions is Array:
		for action in actions:
			if not action is Dictionary:continue
			for key in ["target","path","to"]:_add_id(ids,action.get(key))
	for id in _strings(beat.get("show",[])):_add_id(ids,id)
	if beat.get("annotations") is Array:
		for label in beat.annotations:
			if label is Dictionary:_add_id(ids,label.get("target"))
	return ids

static func _catalog(source: Dictionary) -> Dictionary:
	var catalog: Dictionary={}
	var rows: Variant=source.get("objects",[])
	if rows is Array:
		for row in rows:
			if row is Dictionary and row.get("id") is String and not catalog.has(row.id):catalog[row.id]=row
	return catalog

static func _links(source: Dictionary) -> Array:
	var rows: Variant=source.get("links",[])
	return rows.filter(func(row):return row is Dictionary and row.get("from") is String and row.get("to") is String) if rows is Array else []

static func _closure(ids: Array,catalog: Dictionary,links: Array) -> Array:
	var chosen: Array=[]
	for id in ids:
		if catalog.has(id):_add_id(chosen,id)
		elif id is String and "/" in id and catalog.has(id.get_slice("/",0)):_add_id(chosen,id.get_slice("/",0))
		else:
			for link: Dictionary in links:
				if link.get("id") is String and link.id==id:
					_add_id(chosen,link.from);_add_id(chosen,link.to)
	# Include parent and route dependencies, not every object in the story.
	for unused in 24:
		var before:=chosen.size()
		for id in chosen.duplicate():
			if not catalog.has(id):continue
			# A connected component cannot be isolated by discarding the other
			# endpoint. This preserves full electrical/mechanical topology.
			for link: Dictionary in links:
				if link.from==id:_add_id(chosen,link.to)
				elif link.to==id:_add_id(chosen,link.from)
			var row: Dictionary=catalog[id]
			for field in Contract.RELATIONS+["route","overlay"]:
				if row.get(field) is String and catalog.has(row[field]):_add_id(chosen,row[field])
				elif field=="route" and row.get(field) is String:
					for link: Dictionary in links:
						if link.get("id") is String and link.id==row[field]:
							_add_id(chosen,link.from);_add_id(chosen,link.to)
			if row.get("drive") is Dictionary:_add_id(chosen,row.drive.get("source"))
		if chosen.size()==before:break
	return chosen.filter(func(id):return catalog.has(id)).slice(0,24)

static func _clean_row(original: Dictionary,chosen: Array,links: Array,independent: bool) -> Dictionary:
	var row:=original.duplicate(true)
	for key in row.keys():
		if key!="id" and key not in Contract.OBJECT_FIELDS:row.erase(key)
	if not row.get("shape") is String or row.shape not in Contract.SHAPES:return {}
	if row.get("material","abstract") not in Contract.MATERIALS:row.erase("material")
	if row.get("shape")=="component" and row.get("symbol") not in Contract.SYMBOLS:return {}
	if row.get("shape") in ["path","polygon"] and (not row.get("points") is Array or row.points.size()<(3 if row.shape=="polygon" else 2)):return {}
	if row.shape=="group" and independent:return {}
	if row.get("label") is String:
		row.label=str(row.label).replace("\n"," ").strip_edges().left(40)
		if row.label.is_empty():row.erase("label")
	else:row.erase("label")
	for field in Contract.RELATIONS:
		if row.has(field) and (independent or not row[field] is String or row[field] not in chosen):
			row.erase(field);row.erase("relative_size")
	if independent:
		for field in ["drive","overlap","overlay","pivot","relative_size"]:row.erase(field)
	elif row.get("overlap") is Array:
		row.overlap=row.overlap.filter(func(id):return id is String and id in chosen)
	if row.has("route") and (not row.route is String or (row.route not in chosen and not links.any(func(link):return link.get("id") is String and link.id==row.route and link.from in chosen and link.to in chosen))):
		# A missing route is not an excuse to draw flow in a random direction.
		return {}
	if independent and row.has("route"):return {}
	return row

static func _candidate(source: Dictionary,beat: Dictionary,requested: Array,independent: bool,actions: bool) -> Dictionary:
	if source.get("circuit",false) and independent:return {}
	if not actions and _needs_actions(beat):return {}
	var catalog:=_catalog(source)
	var links:=_links(source)
	var chosen: Array=requested.filter(func(id):return catalog.has(id)) if independent else _closure(requested,catalog,links)
	var rows: Array=[]
	for id in chosen:
		var row:=_clean_row(catalog[id],chosen,links,independent)
		if not row.is_empty():rows.append(row)
	var actual: Array=rows.map(func(row):return row.id)
	if actual.is_empty():return {}
	# Removing an invalid object can invalidate its dependents. Repeat
	# relationship cleanup against the objects actually retained.
	for i in range(rows.size()-1,-1,-1):
		var row:=_clean_row(rows[i],actual,links,independent)
		if row.is_empty():rows.remove_at(i)
		else:rows[i]=row
	actual=rows.map(func(row):return row.id)
	if actual.is_empty():return {}
	var kept_links: Array=[]
	if not independent:
		for link: Dictionary in links:
			if link.from in actual and link.to in actual and link.get("route","straight") in ["straight","horizontal_first","vertical_first","belt"]:
				kept_links.append(link)
				if link.get("id") is String:_add_id(actual,link.id)
	var focus: Array=[]
	for id in _strings(beat.get("focus",[])):
		if id in actual:_add_id(focus,id)
	if focus.is_empty():focus=actual.slice(0,3)
	else:focus=focus.slice(0,3)
	var reduced: Dictionary={"say":str(beat.say),"focus":focus,"intent":"inspect"}
	if beat.get("annotations") is Array:
		var labels: Array=[]
		for label in beat.annotations:
			if label is Dictionary and label.get("target") is String and label.target in actual and label.get("text") is String:labels.append(label.duplicate(true))
		if not labels.is_empty():reduced.annotations=labels.slice(0,3)
	if actions and beat.get("actions") is Array:
		var retained: Array=[]
		for action in beat.actions:
			if not action is Dictionary:continue
			if action.get("op") is String and action.op=="sweep":
				retained.append(action);continue
			if not action.get("target") is String or action.target not in actual:continue
			if action.has("path") and (not action.path is String or action.path not in actual):continue
			if action.get("to") is String and action.to not in actual:continue
			retained.append(action)
		if not retained.is_empty():reduced.actions=retained;reduced.intent="process"
	var plan: Dictionary={"title":str(source.get("title","Visual preview")).left(80),"objects":rows,"beats":[reduced]}
	if not kept_links.is_empty():plan.links=kept_links
	if source.get("model") is Dictionary:plan.model=source.model
	# A closed-circuit declaration is a physical invariant, not optional
	# presentation metadata. The previous fallback dropped it and admitted
	# a single unconnected wire as a successful circuit explanation.
	if source.has("circuit"):plan.circuit=source.circuit
	return plan

static func _needs_actions(beat: Dictionary) -> bool:
	var actions: Variant=beat.get("actions",[])
	return actions is Array and actions.any(func(action):return action is Dictionary and action.get("op") not in ["show","hide","highlight"])

## Build the authored prefix, then expose only its final narrated beat.
## Earlier actions remain in the same runtime timeline, so the displayed
## subsection inherits actual transforms, connections and measurements.
## Failed physical steps are never turned into still pictures to complete
## the coverage number.
static func _director_prefix(source: Dictionary,index: int,accept: Callable) -> Dictionary:
	var prefix:=source.duplicate(true)
	prefix.beats=prefix.beats.slice(0,index+1)
	var used: Array=[]
	for beat: Dictionary in prefix.beats:
		for id in beat.get("focus",[]):
			if id is String and id.get_slice("/",0) not in used:used.append(id.get_slice("/",0))
		for action in beat.get("actions",[]):
			if action is Dictionary and action.get("target") is String and action.target.get_slice("/",0) not in used:used.append(action.target.get_slice("/",0))
	prefix.director.panels=prefix.director.panels.filter(func(panel):return panel is Dictionary and panel.get("id") in used)
	var spoken: String=" ".join(prefix.beats.map(func(beat):return str(beat.say)))
	var built:=Semantic.compile(prefix,spoken)
	if not built.get("ok",false) or not built.get("receipt",{}).get("layout_check",{}).get("ok",true):return {}
	var segments: Array=built.receipt.get("pacing",{}).get("segments",[])
	var selected: Array=[]
	for j in built.slide.beats.size():
		if j<segments.size() and int(segments[j].get("source_index",-1))==index:selected.append(built.slide.beats[j])
	if selected.is_empty():return {}
	var current: String=str(source.beats[index].say)
	if _normalized(" ".join(selected.map(func(beat):return str(beat.narration))))!=_normalized(current):return {}
	built.narration=current;built.slide.beats=selected
	for j in selected.size():selected[j].id="beat"+str(j+1)
	selected[0].reveal_ids=["visual"]
	selected[0].animation_commands=[{"target":"visual","command":{"op":"play"}}]
	built.receipt.recovery={"kind":"state_preserving_prefix","source_beat":index+1,"runtime_window":selected[0].animation_windows.visual,"retained_prefix_beats":index+1}
	if accept.is_valid():
		var value: Variant=accept.call(built)
		if not value is Dictionary or value.is_empty():return {}
		return {"compiled":built,"preview":value}
	return {"compiled":built}

## Isolate only a dependency-closed set of director panels when a broken
## unrelated earlier panel prevents compiling the whole prefix. No shared
## model/sweep is allowed: changing the clock would change its quantities.
## Every preceding beat touching a selected panel remains verbatim.
static func _director_independent_prefix(source: Dictionary,index: int,accept: Callable) -> Dictionary:
	if not source.get("model",{}) is Dictionary or not source.get("model",{}).is_empty() or index<=0:return {}
	var references: Array=[]
	for j in range(index+1):
		var beat: Dictionary=source.beats[j]
		var names: Array=[]
		for id in _ids_for_beat(beat):
			if id is String:_add_id(names,id.get_slice("/",0))
		for id in beat.get("hide",[]):
			if id is String:_add_id(names,id.get_slice("/",0))
		for action in beat.get("actions",[]):
			if not action is Dictionary or action.get("op")=="sweep":return {}
			for field in ["carrier","surface","path"]:
				if action.get(field) is String:_add_id(names,action[field].get_slice("/",0))
		references.append(names)
	var selected: Array=references[index].duplicate()
	if selected.is_empty():return {}
	var keep: Array=[index]
	for _pass in range(index+1):
		var changed:=false
		for j in range(index):
			if j in keep or not references[j].any(func(name):return name in selected):continue
			keep.append(j);changed=true
			for name in references[j]:_add_id(selected,name)
		if not changed:break
	if keep.size()==index+1:return {}
	keep.sort()
	var prefix: Dictionary=source.duplicate(true)
	prefix.beats=keep.map(func(j):return source.beats[j].duplicate(true))
	# Time-based native bindings, running counters and autonomous AC/flow
	# depend on elapsed scene time. Keep those in the complete-prefix path.
	prefix.director.panels=prefix.director.panels.filter(func(panel):return panel is Dictionary and panel.get("id") in selected)
	for panel in prefix.director.panels:
		if panel.get("tool") in ["flux_meter","ac_circuit","wave","oscillator","series_circuit"]:return {}
		if panel.get("tool")=="assembly":
			if not panel.get("options",{}) is Dictionary or not panel.get("options",{}).get("parts",[]) is Array:return {}
			for part in panel.get("options",{}).get("parts",[]):
				if part is Dictionary and not part.get("bindings",{}).is_empty():return {}
	var result:=_director_prefix(prefix,prefix.beats.size()-1,accept)
	if not result.is_empty():result.compiled.receipt.recovery={"kind":"dependency_closed_independent_prefix","source_beat":index+1,"retained_source_beats":keep.map(func(j):return int(j)+1),"approval":"none"}
	return result

static func _try(plan: Dictionary,script: String,accept: Callable) -> Dictionary:
	if plan.is_empty():return {}
	var built:=Semantic.compile(plan,script)
	if (not built.get("ok",false) or not built.get("receipt",{}).get("layout_check",{}).get("ok",true)) and plan.get("beats") is Array and plan.beats.size()==1 and not plan.beats[0].get("annotations",[]).is_empty():
		# A tight or invalid annotation can be omitted in diagnostic playback,
		# but only after trying the actual authored callouts unchanged.
		var simplified:=plan.duplicate(true)
		simplified.beats[0].erase("annotations")
		built=Semantic.compile(simplified,script)
		if built.get("ok",false):built.receipt.recovery_omitted_annotations=true
	if not built.get("ok",false) or not built.get("receipt",{}).get("layout_check",{}).get("ok",true):return {}
	if accept.is_valid():
		var value: Variant=accept.call(built)
		if value is Dictionary and not value.is_empty():return {"compiled":built,"preview":value}
		return {}
	return {"compiled":built}

## A changing transmission is recovered as discrete, physically fixed
## configurations. The belt never stretches to fake a gear change. The
## result remains an unapproved preview and retains the spoken comparison.
static func _fixed_transmission(source: Dictionary,beat: Dictionary,scales: Dictionary) -> Dictionary:
	var plan:=source.duplicate(true)
	var catalog:=_catalog(plan)
	var links:=_links(plan)
	var belts: Array=links.filter(func(link):return link.get("route","")=="belt")
	if belts.is_empty():return {"source":source,"beat":beat,"notes":[]}
	var next:=beat.duplicate(true)
	var notes: Array=[]
	var actions: Array=next.get("actions",[]) if next.get("actions",[]) is Array else []
	var retained: Array=[]
	for action in actions:
		var id: String=str(action.get("target","")) if action is Dictionary else ""
		var factor: Variant=action.get("factor") if action is Dictionary else null
		if action is Dictionary and action.get("op") in ["expand","compress","scale"] and catalog.has(id) and belts.any(func(link):return link.from==id or link.to==id) and (factor is float or factor is int) and float(factor)>=.1 and float(factor)<=4.:
			var total: float=float(scales.get(id,1.))*float(factor)
			var row: Dictionary=catalog[id]
			var dimensions: Variant=row.get("size",[1.5,1.5])
			var relative: Variant=row.get("relative_size")
			var valid: bool=total>=.1 and total<=4.
			if relative is float or relative is int:valid=valid and float(relative)*total>=.03 and float(relative)*total<=2.
			elif dimensions is Array and dimensions.size()==2 and (dimensions[0] is float or dimensions[0] is int) and (dimensions[1] is float or dimensions[1] is int):valid=valid and float(dimensions[0])*total>=.06 and float(dimensions[0])*total<=6. and float(dimensions[1])*total>=.06 and float(dimensions[1])*total<=6.
			else:valid=false
			if valid:
				scales[id]=total
				notes.append("Gear change shown as a new fixed-size transmission, not a continuously stretching belt.")
				continue
		retained.append(action)
	for id in scales:
		if not catalog.has(id):continue
		var row: Dictionary=catalog[id]
		var factor: float=float(scales[id])
		if row.get("relative_size") is float or row.get("relative_size") is int:row.relative_size=float(row.relative_size)*factor
		else:
			var dimensions: Array=row.get("size",[1.5,1.5])
			row.size=[float(dimensions[0])*factor,float(dimensions[1])*factor]
	# Select a single explicitly actuated alternate transmission. Competing
	# direct rotations are reconciled only when the authored ratio agrees
	# with the declared sizes, or sizes were not authored at all.
	var rotates: Dictionary={}
	for action in retained:
		if action is Dictionary and action.get("op") in ["rotate","hinge"] and action.get("target") is String and (action.get("by") is float or action.get("by") is int):rotates[action.target]=float(action.by)
	var active: Array=belts.filter(func(link):return rotates.has(link.from) and rotates.has(link.to))
	if belts.size()>1 and active.size()==1:
		var belt: Dictionary=active[0]
		var driver: Dictionary=catalog.get(belt.from,{})
		var driven: Dictionary=catalog.get(belt.to,{})
		if not driver.is_empty() and not driven.is_empty() and not driver.has("size") and not driver.has("relative_size") and not driven.has("size") and not driven.has("relative_size") and absf(float(rotates[belt.to]))>.001:
			var ratio: float=float(rotates[belt.from])/float(rotates[belt.to])
			if ratio>=.1 and ratio<=4.:
				driver.size=[1.5,1.5];driven.size=[1.5*ratio,1.5*ratio]
				retained=retained.filter(func(action):return not (action is Dictionary and action.get("op") in ["rotate","hinge"] and str(action.get("target",""))==str(belt.to)))
				plan.links=links.filter(func(link):return link.get("route","")!="belt" or link==belt)
				belts=[belt]
				notes.append("Selected the authored active sprocket; its fixed radius ratio follows the stated rotations.")
	if belts.size()==1:
		var belt: Dictionary=belts[0]
		var ids:=_ids_for_beat(next)
		if belt.from in ids or belt.to in ids:
			var aliases: Array=plan.objects.filter(func(row):return row is Dictionary and row.get("shape") in ["path","line"] and row.get("id") is String and (str(row.id)=="chain" or (str(row.id).begins_with("chain_") and row.id in ids)))
			if aliases.size()==1 and not belt.has("id"):
				var chain: Dictionary=aliases[0]
				if not retained.any(func(action):return action is Dictionary and str(action.get("target",""))==str(chain.id)):
					belt.id=chain.id
					if chain.get("label") is String:belt.label=chain.label
					plan.objects.erase(chain)
					notes.append("Chain artwork is reconstructed from its actual fixed sprocket connection.")
			# Ensure the driven mechanism keeps the driver in the isolated view.
			var focus: Array=_strings(next.get("focus",[]))
			_add_id(focus,belt.from);_add_id(focus,belt.to)
			next.focus=focus
	next.actions=retained
	return {"source":plan,"beat":next,"notes":notes}

static func score(candidate: Dictionary) -> float:
	var sections: Array=candidate.get("scenes",[])
	if sections.is_empty():return -1.
	var available_chars:=0;var total_chars:=0;var intact_actions:=0
	for section: Dictionary in sections:
		var length:=str(section.get("narration","")).length()
		total_chars+=length
		if section.get("result",{}).is_empty():continue
		available_chars+=length
		var receipt: Dictionary=section.result.compiled.get("receipt",{})
		for beat in receipt.get("director_quality",{}).get("beats",[]):intact_actions+=int(beat.get("changing_objects",0))
	return 1000.*float(available_chars)/float(maxi(1,total_chars))+(300. if candidate.get("kind")=="full_source_preview" else 0.)+minf(80.,float(intact_actions))-float(sections.size())

static func recover(raw: Dictionary,exact: String="",accept: Callable=Callable(),guard: Callable=Callable()) -> Dictionary:
	var source: Dictionary=Repair.normalize(raw).source
	var beats: Variant=source.get("beats",[])
	if not beats is Array or beats.is_empty() or beats.size()>12:return {}
	var spoken: Array=[]
	for beat in beats:
		if not beat is Dictionary or not beat.get("say") is String or str(beat.say).strip_edges().is_empty():return {}
		spoken.append(str(beat.say))
	var script: String=" ".join(spoken)
	if not exact.is_empty() and _normalized(script)!=_normalized(exact):return {}
	var title: String=str(source.get("title","Visual preview")).left(80)
	var started:=Time.get_ticks_msec()
	var scenes: Array=[]
	var whole:=_try(source,script,accept)
	if not whole.is_empty():
		return {"title":title,"narration":script,"scenes":[{"narration":script,"result":whole,"notes":["Full authored scene retained for unapproved playback."]}],"available":1,"complete":true,"kind":"full_source_preview"}
	if source.get("director") is Dictionary:
		var count:=0
		for index in beats.size():
			var result: Dictionary={}
			if (not guard.is_valid() or bool(guard.call())) and Time.get_ticks_msec()-started<MAX_RECOVERY_MS:
				result=_director_prefix(source,index,accept)
				if result.is_empty() and Time.get_ticks_msec()-started<MAX_RECOVERY_MS:result=_director_independent_prefix(source,index,accept)
			if not result.is_empty():count+=1
			var notes: Array=["This physical step could not be reconstructed with its dependencies; no static substitute was admitted."]
			if not result.is_empty():
				notes=["Unapproved prefix preview preserves the complete mechanism and every earlier operation."]
				if result.compiled.receipt.get("recovery",{}).get("kind")=="dependency_closed_independent_prefix":notes=["Independent unapproved view preserves all operations on its selected mechanism; unrelated failed panels and their elapsed time are omitted."]
			scenes.append({"narration":str(beats[index].say),"result":result,"notes":notes})
		return {"title":title,"narration":script,"scenes":scenes,"available":count,"complete":count==scenes.size(),"kind":"state_preserving_prefix_preview","elapsed_ms":Time.get_ticks_msec()-started}
	var catalog:=_catalog(source)
	var available:=0
	var previous: Array=[]
	var last_progress: Dictionary={}
	var gear_scales: Dictionary={}
	for authored: Dictionary in beats:
		var configuration:=_fixed_transmission(source,authored,gear_scales)
		var beat: Dictionary=configuration.beat.duplicate(true)
		var section_source: Dictionary=configuration.source
		var ids:=_ids_for_beat(beat)
		if beat.get("actions") is Array:
			for action in beat.actions:
				if not action is Dictionary or action.get("op") not in ["follow"] or not action.get("target") is String or not action.get("path") is String:continue
				var key:=JSON.stringify([action.target,action.path])
				if last_progress.has(key) and not action.has("from"):action.from=last_progress[key]
				if action.get("to") is float or action.get("to") is int:last_progress[key]=action.to
		if ids.is_empty():ids=previous.duplicate()
		if not ids.is_empty():previous=ids.duplicate()
		var result: Dictionary={}
		var notes: Array=["Isolated view: continuous scene state and omitted relationships are not independently approved."]
		notes.append_array(configuration.notes)
		if (not guard.is_valid() or bool(guard.call())) and Time.get_ticks_msec()-started<MAX_RECOVERY_MS:
			# Keep individually valid original actions when a different action
			# is malformed; do not turn an entire mechanism into a still image.
			var intact:=_candidate(section_source,beat,ids,false,true)
			if not intact.is_empty():
				result=_try(intact,str(beat.say),accept)
				if result.is_empty() and not _needs_actions(beat) and intact.beats[0].get("actions",[]).size()>1:
					var original_actions: Array=intact.beats[0].actions.duplicate(true)
					for omit in mini(4,original_actions.size()):
						var partial:=intact.duplicate(true)
						partial.beats[0].actions.remove_at(omit)
						result=_try(partial,str(beat.say),accept)
						if not result.is_empty():
							notes.append("Could not reconstruct action: "+JSON.stringify(original_actions[omit]).left(160))
							break
			# Only then try a smaller, explicitly unapproved inspection.
			for pass_index in range(1,3):
				if not result.is_empty():break
				if _needs_actions(beat):break
				var independent: bool=pass_index==2
				var names: Array=ids.slice(0,4) if independent else ids
				result=_try(_candidate(section_source,beat,names,independent,pass_index==0),str(beat.say),accept)
				if not result.is_empty():
					if pass_index>0:notes.append("This inspection omits actions that could not be safely reconstructed.")
					break
			if result.is_empty() and not _needs_actions(beat) and not source.get("circuit",false):
				for id in ids:
					if not catalog.has(id):continue
					result=_try(_candidate(section_source,beat,[id],true,false),str(beat.say),accept)
					if not result.is_empty():
						notes.append("Only the named valid part "+str(id)+" could be reconstructed; additional parts or motion are missing.")
						break
		if not result.is_empty():
			available+=1
			if result.compiled.receipt.get("recovery_omitted_annotations",false):notes.append("Some callouts could not be fitted or resolved.")
		scenes.append({"narration":str(beat.say),"result":result,"notes":notes if not result.is_empty() else ["No valid referenced artwork could be reconstructed for this narration beat."]})
	return {"title":title,"narration":script,"scenes":scenes,"available":available,"complete":available==scenes.size(),"kind":"isolated_beat_preview","elapsed_ms":Time.get_ticks_msec()-started}
