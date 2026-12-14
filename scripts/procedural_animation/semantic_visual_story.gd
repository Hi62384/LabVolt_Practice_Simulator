extends RefCounted
## Local, narrowly scoped enrichment of explicit ideal-drawing concepts.
## Preserve every spoken word and physical quantity. These transformations
## affect the drawing, never the circuit law or electrical component values.
const DIAGRAM_OPS:=["bend_wire","stretch_wire","move_load","trace_node","compare_nodes"]
const DRAWING_CUES:=[
	["bend_wire","\\b(?:bend|bending|reshape|reshaping)\\s+(?:the |a |our )?wires?\\b"],
	["stretch_wire","\\b(?:make (?:it|the wire) longer|stretch(?:ing)? (?:the |a |our )?wires?|lengthen(?:ing)? (?:the |a |our )?wires?)\\b"],
	["move_load","\\b(?:move|moving|reposition|repositioning) (?:the |a |our )?(?:resistor|load|component)\\b"],
	["trace_node","\\b(?:all points connected directly|same electrical potential|same potential|one node|a node)\\b"],
	["compare_nodes","\\b(?:which nodes|terminal connections|same connections|same topology)\\b"]]

static func _cue(text: String,pattern: String) -> String:
	var found:=RegEx.create_from_string(pattern).search(text.to_lower())
	return text.substr(found.get_start(),found.get_end()-found.get_start()) if found!=null else ""

static func normalize(source: Dictionary,changes: Array) -> void:
	if source.has("raw_scene") or not source.get("director") is Dictionary or not source.director.get("panels") is Array or not source.get("beats") is Array:return
	for panel in source.director.panels:
		if not panel is Dictionary or panel.get("tool")!="series_circuit" or not panel.get("id") is String or not panel.get("options") is Dictionary:continue
		var name: String=panel.id
		var relevant: Array=[]
		var explicit:=false
		var drawing_change:=false
		var ideal_drawing:=false
		var compatible:=true
		for i in source.beats.size():
			var beat: Variant=source.beats[i]
			if not beat is Dictionary or not beat.get("say") is String or not beat.get("actions",[]) is Array or not beat.get("focus",[]) is Array:continue
			if not beat.get("focus",[]).any(func(id):return id is String and id.get_slice("/",0)==name):continue
			relevant.append(i)
			var spoken: String=beat.say.to_lower()
			ideal_drawing=ideal_drawing or ("ideal" in spoken and ("circuit" in spoken or "wire" in spoken)) or "circuit diagram" in spoken
			for row in DRAWING_CUES.slice(0,3):
				if not _cue(beat.say,row[1]).is_empty():drawing_change=true
			for action in beat.get("actions",[]):
				if not action is Dictionary or str(action.get("target","")).get_slice("/",0)!=name:continue
				if action.get("op") in DIAGRAM_OPS:explicit=true
				elif action.get("op") not in ["connect","demonstrate_flow","label","highlight","show","hide","move","deform","stretch"]:compatible=false
		if not explicit and not panel.options.get("diagram",false) and (not compatible or not drawing_change or not ideal_drawing):continue
		if not panel.options.get("diagram",false):
			panel.options.diagram=true
			changes.append({"field":"director."+name+".options.diagram","kind":"explicit_ideal_drawing","before":false,"after":true})
		for i in relevant:
			var beat: Dictionary=source.beats[i]
			var prior: Array=beat.get("actions",[]).duplicate(true)
			var next: Array=[]
			var added: Array=[]
			for row in DRAWING_CUES:
				var phrase:=_cue(beat.say,row[1])
				if phrase.is_empty():continue
				# Retain an existing explicit operation; only normalize
				# an unambiguous generic equivalent on this drawing.
				var alias: Array={"bend_wire":["deform"],"stretch_wire":["stretch"],"move_load":["move"]}.get(row[0],[])
				var existing: Dictionary={}
				for action in prior:
					if action is Dictionary and str(action.get("target","")).get_slice("/",0)==name and action.get("op") in ([row[0]]+alias):
						existing=action.duplicate(true);break
				var suffix: String={"bend_wire":"/top_wire","stretch_wire":"/bottom_wire","move_load":"/load","trace_node":"/node_a","compare_nodes":""}[row[0]]
				var op: Dictionary={"op":row[0],"target":name+suffix,"cue":phrase}
				if row[0]=="move_load":
					for field in ["distance","direction"]:
						if existing.has(field):op[field]=existing[field]
				if not existing.is_empty() and existing.get("op")==row[0]:
					op=existing
					if not op.has("cue"):op.cue=phrase
				added.append(op)
			if added.is_empty():continue
			for action in prior:
				if action is Dictionary and str(action.get("target","")).get_slice("/",0)==name and (action.get("op") in DIAGRAM_OPS or action.get("op") in ["move","deform","stretch"]) and added.any(func(op):return op.op==action.op or (op.op=="move_load" and action.op=="move") or (op.op=="bend_wire" and action.op=="deform") or (op.op=="stretch_wire" and action.op=="stretch")):continue
				next.append(action)
			added.sort_custom(func(a,b):return beat.say.find(a.cue)<beat.say.find(b.cue))
			next.append_array(added)
			beat.actions=next
			if next!=prior:changes.append({"field":"beats[%d].actions"%i,"kind":"spoken_drawing_demonstrations","before":prior,"after":next.duplicate(true)})
