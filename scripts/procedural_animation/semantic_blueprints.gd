extends RefCounted
## Recognize a declared measurement construction and use the engine's exact
## measurement blueprint. This is structural lowering, not a topic template:
## no number, physical unit or narration is manufactured here.
const Pacing=preload("res://scripts/procedural_animation/semantic_pacing.gd")
const NUMBER_WORDS:={1:"one",2:"two",3:"three",4:"four",5:"five",6:"six",7:"seven",8:"eight",9:"nine",10:"ten"}

static func normalize(source: Dictionary,changes: Array) -> Dictionary:
	if source.has("director") or not source.get("objects") is Array or not source.get("model") is Dictionary or not source.get("beats") is Array:return source
	var objects: Array=source.objects;var model: Dictionary=source.model
	var ratio_names: Array=[]
	for name in model.get("derived",{}):
		var definition: Variant=model.derived[name]
		if not definition is Dictionary or definition.get("unit")!="A":continue
		var found:=RegEx.create_from_string("^\\s*([a-z][a-z0-9_]*)\\s*/\\s*([a-z][a-z0-9_]*)\\s*$").search(str(definition.get("expression","")))
		if found!=null:ratio_names=[found.get_string(1),found.get_string(2),name];break
	if ratio_names.is_empty():return source
	for id in ratio_names.slice(0,2):
		var parameter: Variant=model.get("parameters",{}).get(id)
		if not parameter is Array or parameter.size()!=3:return source
	if float(model.parameters[ratio_names[1]][0])<=0.:return source
	var paths:=objects.filter(func(item):return item is Dictionary and item.get("shape")=="path")
	if paths.size()!=1:return source
	var flow:=objects.filter(func(item):return item is Dictionary and item.get("shape")=="particles" and item.get("route")==paths[0].id and item.get("motion")=="flow")
	var section:=objects.filter(func(item):return item is Dictionary and item.get("shape")=="line" and item.get("attach")==paths[0].id)
	if flow.size()!=1 or section.size()!=1:return source
	# A circuit, arbitrary assembly, second mechanism or explicit physical
	# operation has additional meaning this blueprint cannot substitute.
	if source.get("circuit",false) or objects.any(func(item):return not item is Dictionary or item.get("shape") not in ["path","line","particles","caption"]):return source
	if source.beats.any(func(beat):return not beat is Dictionary or not beat.get("actions",[]).is_empty()):return source
	var examples: Array=[]
	var example_pattern:=RegEx.create_from_string("^([0-9]+(?:\\.[0-9]+)?)\\s*(?:coulombs?|C)\\s*(?:in|/)\\s*([0-9]+(?:\\.[0-9]+)?)\\s*(?:seconds?|s)\\s*=\\s*([0-9]+(?:\\.[0-9]+)?)\\s*(?:amps?|A)$")
	for item in objects:
		if item.get("shape")!="caption":continue
		var found:=example_pattern.search(str(item.get("label","")))
		if found==null:continue
		var charge:=found.get_string(1).to_float();var seconds:=found.get_string(2).to_float();var amps:=found.get_string(3).to_float()
		if charge<=0. or charge>12. or seconds<.25 or seconds>4. or absf(charge/seconds-amps)>.00001:return source
		examples.append({"charge":charge,"seconds":seconds,"current":amps,"source":item.id})
	if examples.is_empty() or examples.size()>2:return source
	var panels: Array=[]
	for i in examples.size():
		var example: Dictionary=examples[i]
		var packets:=maxi(1,int(example.charge))
		panels.append({"id":"flow"+str(i+1),"tool":"flux_meter","options":{"packets_per_interval":packets,"packet_weight":float(example.charge)/float(packets),"interval":example.seconds,"unit":"C","label":"Charge crossing a section","continuous":true}})
	panels.append({"id":"ratio","tool":"ratio","options":{"numerator":ratio_names[0],"denominator":ratio_names[1],"result":ratio_names[2],"labels":["Charge","Time","Current"],"units":["C","s","A"]}})
	var beats: Array=[];var selected:=0
	for original in source.beats:
		for clause in Pacing.clauses(str(original.get("say",""))):
			var words: String=str(clause.text).to_lower()
			for i in examples.size():
				var example: Dictionary=examples[i]
				var value:=str(example.charge)
				if is_equal_approx(float(example.charge),float(int(example.charge))):value=str(int(example.charge))
				var number: String=NUMBER_WORDS.get(int(example.charge),value) if is_equal_approx(float(example.charge),float(int(example.charge))) else value
				if (value+" coulomb") in words or (number+" coulomb") in words:selected=i
			var panel: String="flow"+str(selected+1)
			var focus: String=panel+"/plane" if "line" in words or "point" in words else panel+"/current" if "amp" in words or "current" in words else panel+"/charge"
			var actions: Array=[]
			if "average" in words or "divid" in words:
				panel="ratio";focus="ratio"
				var parameter: Array=model.parameters[ratio_names[0]]
				var target: float=float(examples[selected].charge)
				if target>=float(parameter[1]) and target<=float(parameter[2]) and not is_equal_approx(float(parameter[0]),target):actions.append({"op":"sweep","quantity":ratio_names[0],"to":target})
			beats.append({"say":clause.text,"focus":[focus],"intent":"process" if panel!="ratio" else "result","actions":actions})
	if beats.size()>12:return source
	var result: Dictionary={"title":source.get("title","Charge measurement"),"director":{"panels":panels},"model":model.duplicate(true),"beats":beats}
	changes.append({"kind":"measured_flux_blueprint","source_route":paths[0].id,"source_section":section[0].id,"declared_ratio":ratio_names,"examples":examples,"reason":"Compile declared charge/time examples with real crossing counters, shared quantity readouts and preserved narration."})
	return result
