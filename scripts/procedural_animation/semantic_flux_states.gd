extends RefCounted
## A counted flow experiment has a fixed rate. An authored change to a
## recipe setting selects another exact experiment; it must not become a
## time-varying particle binding that invalidates crossing measurements.

static func _number(value: Variant,low: float,high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=low and float(value)<=high

static func _ref(id: Variant,original: String,selected: String) -> Variant:
	if not id is String:return id
	if id==original:return selected
	if id.begins_with(original+"/"):return selected+id.substr(original.length())
	return id

static func _compatible_ratio(panel: Dictionary,meter: Dictionary,model: Dictionary) -> Dictionary:
	if panel.get("tool")!="ratio" or not panel.get("options") is Dictionary:return {}
	var options: Dictionary=panel.options
	var units: Variant=options.get("units",[])
	var unit: String=str(meter.options.get("unit","C"))
	if not units is Array or units.size()!=3 or units[0]!=unit or units[1]!="s" or units[2]!=("A" if unit=="C" else unit+"/s"):return {}
	var numerator: Variant=options.get("numerator");var denominator: Variant=options.get("denominator")
	if not numerator is String or not denominator is String:return {}
	var params: Variant=model.get("parameters",{})
	var derived: Variant=model.get("derived",{})
	if not params is Dictionary or not derived is Dictionary or not params.get(numerator) is Array or not params.get(denominator) is Array or params[numerator].size()!=3 or params[denominator].size()!=3:return {}
	var result: Variant=derived.get(options.get("result"),{})
	if not result is Dictionary or not result.get("expression") is String:return {}
	var compact:=str(result.expression).replace(" ","").replace("\t","")
	if compact!=numerator+"/"+denominator:return {}
	var initial_amount: float=float(meter.options.packets_per_interval)*float(meter.options.packet_weight)
	var interval: float=float(meter.options.get("interval",1.))
	if not _number(params[numerator][0],initial_amount,initial_amount) or not _number(params[denominator][0],interval,interval):return {}
	return {"numerator":numerator,"denominator":denominator,"result":options.result}

static func normalize(source: Dictionary,changes: Array) -> Dictionary:
	if not source.get("director") is Dictionary or not source.director.get("panels") is Array or not source.get("beats") is Array:return source
	var original_panels: Array=source.director.panels
	if original_panels.size()>4 or original_panels.any(func(panel):return not panel is Dictionary):return source
	if not source.get("model",{}) is Dictionary or not source.get("model",{}).get("parameters",{}) is Dictionary:return source
	var affected: Array=[]
	for panel in original_panels:
		if not panel is Dictionary or panel.get("tool")!="flux_meter" or not panel.get("id") is String or not panel.get("options") is Dictionary:continue
		if source.beats.any(func(beat):return beat is Dictionary and beat.get("actions",[]) is Array and beat.get("actions",[]).any(func(action):return action is Dictionary and action.get("op")=="sweep" and action.get("target")==panel.id and action.get("quantity")=="packets_per_interval")):
			affected.append(panel.id)
	if affected.is_empty():return source
	# A parameter with this name is a real shared-model sweep, not an
	# unambiguous request to change a recipe setting.
	if source.get("model",{}).get("parameters",{}).has("packets_per_interval"):return source
	var revised:=source.duplicate(true)
	var panels: Array=revised.director.panels
	var receipts: Array=[]
	for id in affected:
		var matches: Array=panels.filter(func(panel):return panel is Dictionary and panel.get("id")==id)
		if matches.size()!=1:return source
		var original: Dictionary=matches[0]
		var opt: Dictionary=original.options
		if not _number(opt.get("packets_per_interval"),1.,12.) or not is_equal_approx(float(opt.packets_per_interval),float(int(opt.packets_per_interval))) or not _number(opt.get("packet_weight"),.000001,100.) or not _number(opt.get("interval",1.),.25,4.):return source
		var states: Dictionary={int(opt.packets_per_interval):id}
		var values: Array=[int(opt.packets_per_interval)]
		var beat_values: Dictionary={}
		for i in revised.beats.size():
			var beat: Variant=revised.beats[i]
			if not beat is Dictionary or not beat.get("actions",[]) is Array:return source
			for action in beat.get("actions",[]):
				if not action is Dictionary or action.get("op")!="sweep" or action.get("target")!=id or action.get("quantity")!="packets_per_interval":continue
				if not action.keys().all(func(key):return key in ["op","target","quantity","to"]) or not _number(action.get("to"),1.,12.) or float(action.to)!=float(int(action.to)):return source
				var count:=int(action.to)
				if beat_values.has(i) and int(beat_values[i])!=count:return source
				beat_values[i]=count
				if count not in values:values.append(count)
		if panels.size()+values.size()-1>4:return source
		for count in values:
			if states.has(count):continue
			var base: String=str(id).left(21)+"_count_"+str(count)
			var name:=base
			for suffix in 4:
				if not panels.any(func(panel):return panel is Dictionary and panel.get("id")==name):break
				name=base+"_"+str(suffix+1)
			if panels.any(func(panel):return panel is Dictionary and panel.get("id")==name):return source
			var variant:=original.duplicate(true);variant.id=name;variant.options.packets_per_interval=count;variant.options.continuous=true
			panels.append(variant);states[count]=name
		opt.continuous=true
		var model: Dictionary=revised.get("model",{}) if revised.get("model",{}) is Dictionary else {}
		var ratios: Array=[]
		for panel in panels:
			var relationship:=_compatible_ratio(panel,original,model)
			if not relationship.is_empty():ratios.append(relationship)
		if ratios.size()>1:return source
		var ratio: Dictionary=ratios[0] if ratios.size()==1 else {}
		if not ratio.is_empty():
			var parameter: Array=model.parameters[ratio.numerator]
			for count in values:
				if not _number(parameter[1],-10000.,10000.) or not _number(parameter[2],float(parameter[1]),10000.) or not _number(float(count)*float(opt.packet_weight),float(parameter[1]),float(parameter[2])):return source
		var selected: String=str(id)
		for i in revised.beats.size():
			var beat: Dictionary=revised.beats[i]
			if beat_values.has(i):selected=str(states[int(beat_values[i])])
			for field in ["focus","show","hide"]:
				if not beat.has(field):continue
				if not beat[field] is Array:return source
				beat[field]=beat[field].map(func(reference):return _ref(reference,str(id),selected))
			var actions: Array=[]
			for original_action in beat.get("actions",[]):
				if not original_action is Dictionary:return source
				var action: Dictionary=original_action.duplicate(true)
				if action.get("op")=="sweep" and action.get("target")==id and action.get("quantity")=="packets_per_interval":
					if not actions.any(func(op):return op.get("op")=="demonstrate_flow" and op.get("target")==selected):actions.append({"op":"demonstrate_flow","target":selected})
					if not ratio.is_empty():actions.append({"op":"sweep","target":selected,"quantity":ratio.numerator,"to":float(action.to)*float(opt.packet_weight)})
				else:
					if action.has("target"):action.target=_ref(action.target,str(id),selected)
					actions.append(action)
			beat.actions=actions
			if beat.get("annotations") is Array:
				for annotation in beat.annotations:
					if annotation is Dictionary and annotation.has("target"):annotation.target=_ref(annotation.target,str(id),selected)
			# The measured recipe already contains the material path. When
			# this beat changes only its measured rate, keep that comparison
			# visible rather than switching back to a microscopic overview.
			if beat_values.has(i) and actions.all(func(action):return action.get("op")=="sweep" or action.get("target")==selected) and beat.get("focus") is Array:
				beat.focus=beat.focus.filter(func(reference):return not panels.any(func(panel):return panel is Dictionary and panel.get("tool")=="material_section" and reference is String and reference.get_slice("/",0)==panel.get("id")))
				if selected not in beat.focus and selected+"/current" not in beat.focus:beat.focus.append(selected+"/current")
		receipts.append({"panel":id,"states":states.duplicate(),"packet_counts":values.duplicate(),"shared_ratio":ratio,"continuous_measurements":true})
	changes.append({"kind":"fixed_measurement_experiments","experiments":receipts,"reason":"Each explicit packet count owns one fixed-rate crossing measurement. Later views reuse that experiment and its clock; the declared ratio follows the same stated amount and interval."})
	return revised
