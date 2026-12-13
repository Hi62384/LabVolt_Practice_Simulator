extends RefCounted
## Lower unambiguous semantic mechanisms to engine-owned blueprints. This is
## selected by declared component/connection types, never a lesson title.
## Unknown circuits keep the full custom compiler and its strict validation.

static func _word(value: Variant) -> String:
	return str(value).to_lower().replace("_"," ").replace("-"," ") if value is String else ""

static func _role(row: Dictionary) -> String:
	var tokens: PackedStringArray=(_word(row.get("id",""))+" "+_word(row.get("label",""))).split(" ",false)
	if ["old","original","low","lower"].any(func(token):return token in tokens):return "old"
	if ["new","high","higher"].any(func(token):return token in tokens):return "new"
	return ""

static func _named_quantity(model: Dictionary,names: Array) -> String:
	var matches: Array=[]
	for kind in ["parameters","derived"]:
		var values: Variant=model.get(kind,{})
		if not values is Dictionary:continue
		for name in values:
			if _word(name) in names:matches.append(str(name))
	return str(matches[0]) if matches.size()==1 else ""

static func _symbol(row: Dictionary) -> String:
	return str(row.get("symbol","")) if row.get("shape")=="component" else ""

static func _declared_rate(row: Dictionary) -> float:
	var rate: Variant=row.get("rate")
	return float(rate) if (rate is float or rate is int) and is_finite(float(rate)) and float(rate)>0. and float(rate)<=10. else -1.

static func _shared_source_and_waveform(source: Dictionary,changes: Array) -> void:
	if not source.get("director") is Dictionary or not source.get("beats") is Array:return
	if source.has("objects") and (not source.objects is Array or not source.objects.is_empty()):return
	var panels: Variant=source.director.get("panels",[])
	if not panels is Array or panels.is_empty() or panels.size()>2:return
	if panels.any(func(panel):return not panel is Dictionary or panel.get("tool")!="ac_circuit" or not panel.get("options") is Dictionary):return
	var primary: Dictionary=panels[0]
	var duplicate_id:=""
	if panels.size()==2:
		var a: Dictionary=primary.options.duplicate(true);a.erase("label")
		var b: Dictionary=panels[1].options.duplicate(true);b.erase("label")
		var role: String=_word(panels[1].get("id",""))+" "+_word(panels[1].options.get("label",""))
		if a!=b or not ("waveform" in role or "graph" in role):return
		duplicate_id=str(panels[1].id)
	var script: String=" ".join(source.beats.map(func(beat):return str(beat.get("say",""))))
	var illustrative_voltage: bool=primary.options.get("peak_voltage") is String and RegEx.create_from_string("^illustrative\\s+[0-9]+(?:\\.[0-9]+)?\\s+(?:V|volts?)$").search(primary.options.peak_voltage)!=null
	var illustrative_resistance: bool=primary.options.get("resistance") is String and RegEx.create_from_string("^illustrative\\s+[0-9]+(?:\\.[0-9]+)?\\s+(?:Ω|ohms?)$").search(primary.options.resistance)!=null
	var narrated_measurement: bool=RegEx.create_from_string("(?i)\\b(?:[0-9]+(?:\\.[0-9]+)?|one|two|three|four|five|six|seven|eight|nine|ten)\\s*(?:volts?|ohms?|amperes?|amps?|[VAΩ])\\b").search(script)!=null
	if illustrative_voltage and illustrative_resistance and not narrated_measurement:
		var before: Dictionary={"peak_voltage":primary.options.peak_voltage,"resistance":primary.options.resistance}
		primary.options.erase("peak_voltage");primary.options.erase("resistance");primary.options.qualitative=true
		changes.append({"kind":"explicit_illustration_to_qualitative","panel":primary.id,"before":before,"reason":"The plan marks these values illustrative and the narration supplies no measurements. Keep the physical relationship without displaying invented values."})
	if not duplicate_id.is_empty():
		panels.remove_at(1)
		changes.append({"kind":"shared_circuit_waveform","retained_panel":primary.id,"folded_waveform_panel":duplicate_id,"reason":"Identical source/load options and an explicit waveform view share one circuit and one clock."})
	var first: String=str(source.beats[0].get("say","")).to_lower()
	var starts_dc: bool=("direct current" in first or RegEx.create_from_string("\\bdc\\b").search(first)!=null) and not ("alternating current" in first or RegEx.create_from_string("\\bac\\b").search(first)!=null)
	var no_probe_lesson: bool=RegEx.create_from_string("(?i)\\b(?:probe|probes|meter|voltmeter|lead|leads)\\b").search(script)==null
	if starts_dc and no_probe_lesson:
		var changed_mode: bool=primary.options.get("mode")!="dc"
		primary.options.mode="dc"
		if changed_mode:changes.append({"kind":"declared_source_mode","panel":primary.id,"mode":"dc","reason":"The opening narration explicitly names direct current before its source changes polarity."})
	var transitioned:=false
	for index in source.beats.size():
		var beat: Dictionary=source.beats[index]
		var focus: Array=[]
		for id in beat.get("focus",[]):
			var mapped: Variant=(str(primary.id)+"/waveform") if id==duplicate_id else id
			if mapped not in focus:focus.append(mapped)
		beat.focus=focus
		var text: String=str(beat.get("say","")).to_lower()
		var changes_source: bool="source" in text and "polarity" in text and ["switch","revers","chang"].any(func(word):return word in text)
		var names_ac: bool="alternating current" in text or RegEx.create_from_string("\\bac\\b").search(text)!=null
		var mode_action:=false
		for action in beat.get("actions",[]):
			if not action is Dictionary:continue
			if action.get("target")==duplicate_id:action.target=primary.id
			if action.get("op")=="set_mode" and action.get("target")==primary.id and action.get("mode")=="ac":mode_action=true
			if starts_dc and no_probe_lesson and action.get("op")=="reverse_probes" and action.get("target")==primary.id and changes_source:
				action.clear();action.merge({"op":"set_mode","target":primary.id,"mode":"ac"});mode_action=true
				changes.append({"kind":"source_polarity_operation","beat":index+1,"reason":"The narration explicitly switches source polarity, with no probe or meter exchange. Operate the shared source rather than invent probes."})
		if starts_dc and no_probe_lesson and index>0 and not transitioned and (changes_source or names_ac):
			if not mode_action:beat.get_or_add("actions",[]).push_front({"op":"set_mode","target":primary.id,"mode":"ac"})
			transitioned=true

static func _simple_circuit(source: Dictionary) -> Dictionary:
	if source.get("circuit",false)!=true or source.has("director") or source.has("raw_scene"):return {}
	var objects: Variant=source.get("objects",[])
	var beats: Variant=source.get("beats",[])
	var links: Variant=source.get("links",[])
	if not objects is Array or not beats is Array or not links is Array or objects.is_empty() or beats.is_empty():return {}
	var sources: Array=[];var loads: Array=[];var catalog: Dictionary={}
	for row in objects:
		if not row is Dictionary or not row.get("id") is String or catalog.has(row.id):return {}
		catalog[row.id]=row
		if _symbol(row)=="battery":sources.append(row)
		elif _symbol(row)=="resistor":loads.append(row)
		elif row.get("shape") not in ["path","line","particles","caption"]:return {}
		if row.has("bindings") or row.has("drive") or row.has("geometry"):return {}
	if sources.size()!=1 or loads.is_empty() or loads.size()>2:return {}
	var alternate:=loads.size()==2
	if alternate and not (_role(loads[0]) in ["old","new"] and _role(loads[1]) in ["old","new"] and _role(loads[0])!=_role(loads[1])):return {}
	var source_id: String=sources[0].id
	var load_ids: Array=loads.map(func(row):return row.id)
	for link in links:
		if not link is Dictionary or not catalog.has(link.get("from")) or not catalog.has(link.get("to")) or link.get("route","straight") not in ["straight","horizontal_first","vertical_first"]:return {}
		# Two connected loads form a series/parallel network, not alternative
		# configurations of one load. Never collapse such a circuit.
		if link.from in load_ids and link.to in load_ids:return {}
	if alternate and links.size()>2:return {}
	var allowed_ops: Array=["demonstrate_flow","flow","transfer_energy","sweep","show","hide","highlight"]
	for beat in beats:
		if not beat is Dictionary or not beat.get("say") is String or not beat.get("actions",[]) is Array:return {}
		for action in beat.get("actions",[]):
			if not action is Dictionary or action.get("op") not in allowed_ops:return {}
			if action.has("target") and not catalog.has(action.target):return {}
	var model: Dictionary=source.get("model",{}).duplicate(true) if source.get("model",{}) is Dictionary else {}
	if model.has("simulation"):return {}
	var options: Dictionary={"qualitative":true,"load":"resistor","label":"Source, resistor and connected charge flow"}
	var quantities: Dictionary={"voltage":["voltage","source voltage","v"],"resistance":["resistance","r"],"current":["current","current amperes","i"],"energy":["energy","e"],"charge":["charge","q"]}
	for key in quantities:
		var name:=_named_quantity(model,quantities[key])
		if not name.is_empty():options[key]=name
	# Explicit model measurements are retained as measurements. Only an
	# unmeasured circuit is lowered to the qualitative blueprint.
	options.qualitative=not options.has("voltage")
	if options.has("energy")!=options.has("charge"):
		options.erase("energy");options.erase("charge")
	var roles: Dictionary={source_id:"source"}
	var flow_rates: Dictionary={}
	for row in loads:roles[row.id]="resistance" if alternate else "load"
	for id in catalog:
		var row: Dictionary=catalog[id]
		if row.shape in ["path","line"]:roles[id]="circuit"
		elif row.shape=="particles":
			roles[id]="heat" if row.get("motion")=="thermal" else "flow"
			if row.get("motion")=="flow" and _declared_rate(row)>0.:
				for link in links:
					if link.get("id")==row.get("route"):
						var other: Variant=link.to if link.from==source_id else link.from if link.to==source_id else null
						if other in load_ids and not _role(catalog[other]).is_empty():flow_rates[_role(catalog[other])]=_declared_rate(row)
		elif row.shape=="caption":
			var text:=_word(row.get("id",""))+" "+_word(row.get("label",""))
			roles[id]="resistance" if "resistance" in text else "current" if "current" in text else "voltage" if "voltage" in text else "units"
	var ratio: float=-1.
	if flow_rates.has("old") and flow_rates.has("new") and float(flow_rates.new)<float(flow_rates.old):ratio=float(flow_rates.old)/float(flow_rates.new)
	# A sweep of an explicitly named particle speed is a visual control,
	# not a missing physical quantity. Preserve its authored speed ratio.
	for beat in beats:
		for action in beat.get("actions",[]):
			if action.get("op")=="sweep" and action.get("quantity") in ["flow_speed","rate"] and catalog.get(action.get("target"),{}).get("shape")=="particles":
				var initial:=_declared_rate(catalog[action.target])
				if (action.get("to") is float or action.get("to") is int) and initial>0. and float(action.to)>0. and float(action.to)<initial:ratio=initial/float(action.to)
	var relative_name:=""
	if not options.has("resistance") and ratio>1. and ratio<=10.:
		relative_name="illustrative_resistance_ratio"
		if model.get("parameters",{}).has(relative_name) or model.get("derived",{}).has(relative_name):return {}
		model.get_or_add("parameters",{})[relative_name]=[1.,1.,ratio]
		options.resistance=relative_name
	var converted: Array=[]
	var changed:=false
	for original: Dictionary in beats:
		var beat:=original.duplicate(true)
		var focus: Array=[]
		var refs: Array=original.get("focus",[]).duplicate() if original.get("focus",[]) is Array else []
		refs.append_array(original.get("show",[]) if original.get("show",[]) is Array else [])
		for id in refs:
			if not roles.has(id):return {}
			var mapped: String="circuit/"+str(roles[id])
			if mapped not in focus:focus.append(mapped)
		if focus.is_empty():focus=["circuit"]
		var actions: Array=[]
		var higher_visible: bool=alternate and refs.any(func(id):return catalog.has(id) and _role(catalog[id])=="new" and id not in original.get("hide",[]))
		var lower_visible: bool=alternate and refs.any(func(id):return catalog.has(id) and _role(catalog[id])=="old" and id not in original.get("hide",[]))
		var narration: String=str(original.get("say","")).to_lower()
		var replacement_event: bool=alternate and original.get("intent")=="transform" and ("replac" in narration or "swap" in narration) and refs.any(func(id):return id in load_ids and _role(catalog[id])=="old") and refs.any(func(id):return id in load_ids and _role(catalog[id])=="new")
		# The explicit alternative is selected after the introduction, or by
		# the authored show/hide switch. The same source and loop persist.
		if (replacement_event or (higher_visible and not lower_visible)) and not changed:
			if not relative_name.is_empty():actions.append({"op":"sweep","quantity":relative_name,"to":ratio})
			else:actions.append({"op":"increase_resistance","target":"circuit"})
			changed=true
		for action: Dictionary in original.get("actions",[]):
			if action.op in ["show","hide","highlight"]:continue
			if action.op in ["flow","demonstrate_flow"]:actions.append({"op":"demonstrate_flow","target":"circuit"})
			elif action.op=="transfer_energy":actions.append({"op":"transfer_energy","target":"circuit"})
			elif action.op=="sweep":
				if model.get("parameters",{}).has(action.get("quantity")):actions.append({"op":"sweep","quantity":action.quantity,"to":action.get("to")})
				elif action.get("quantity") in ["flow_speed","rate"] and not relative_name.is_empty():
					if not actions.any(func(op):return op.get("quantity")==relative_name):actions.append({"op":"sweep","quantity":relative_name,"to":ratio})
				else:return {}
		if refs.any(func(id):return roles.get(id)=="heat") and not actions.any(func(op):return op.op=="transfer_energy"):actions.append({"op":"transfer_energy","target":"circuit"})
		if refs.any(func(id):return roles.get(id)=="flow") and not actions.any(func(op):return op.op=="demonstrate_flow"):actions.append({"op":"demonstrate_flow","target":"circuit"})
		beat.focus=focus;beat.actions=actions
		beat.erase("show");beat.erase("hide")
		if beat.get("annotations") is Array:
			for annotation in beat.annotations:
				if not annotation is Dictionary or not roles.has(annotation.get("target")):return {}
				annotation.target="circuit/"+str(roles[annotation.target])
		converted.append(beat)
	var lifted: Dictionary={"title":source.get("title","Connected circuit"),"director":{"panels":[{"id":"circuit","tool":"series_circuit","options":options}]},"beats":converted}
	if not model.is_empty():lifted.model=model
	return {"source":lifted,"receipt":{"kind":"connected_series_blueprint","declared_circuit":true,"source_components":sources.map(func(row):return row.id)+load_ids,"replacement":alternate,"qualitative":options.qualitative,"relative_resistance_from_authored_flow":ratio if not relative_name.is_empty() else null,"preserved_model_names":model.get("parameters",{}).keys(),"reason":"Compile the declared simple source/load mechanism with a closed terminal topology and continuous state."}}

static func normalize(source: Dictionary,changes: Array) -> Dictionary:
	_shared_source_and_waveform(source,changes)
	var lifted:=_simple_circuit(source)
	if lifted.is_empty():return source
	changes.append(lifted.receipt)
	return lifted.source
