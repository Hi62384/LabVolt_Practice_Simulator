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
	if found==null:return ""
	var phrase:=text.substr(found.get_start(),found.get_end()-found.get_start())
	return phrase if text.to_lower().count(phrase.to_lower())==1 else ""

static func _literal_number(raw: String) -> float:
	var words: Array=["zero","one","two","three","four","five","six","seven","eight","nine","ten"]
	return float(words.find(raw)) if raw in words else raw.to_float()

static func _stated_examples(source: Dictionary,changes: Array) -> void:
	var number: String="([0-9]+(?:[.][0-9]+)?|one|two|three|four|five|six|seven|eight|nine|ten)"
	for panel in source.director.panels:
		if not panel is Dictionary or not panel.get("options") is Dictionary or not panel.get("id") is String:continue
		var opt: Dictionary=panel.options
		var related: Array=source.beats.filter(func(beat):return beat is Dictionary and beat.get("say") is String and beat.get("focus",[]) is Array and beat.get("focus",[]).any(func(id):return id is String and id.get_slice("/",0)==panel.id))
		if panel.get("tool")=="series_circuit" and not opt.get("diagram",false):
			for beat in related:
				var spoken: String=beat.say.to_lower()
				var energy:=RegEx.create_from_string("each coulomb (?:gains|receives|gets) "+number+" joules?").search(spoken)
				var volts:=RegEx.create_from_string("(?:voltage difference|voltage) is "+number+" volts?").search(spoken)
				if opt.get("qualitative",false) and energy!=null and volts!=null:
					var v:=_literal_number(volts.get_string(1))
					var e:=_literal_number(energy.get_string(1))
					if v>0. and is_equal_approx(v,e) and (not opt.has("voltage") or opt.voltage==v) and (not opt.has("energy") or opt.energy==e) and (not opt.has("charge") or opt.charge==1):
						var prior:=opt.duplicate(true)
						opt.qualitative=false;opt.voltage=v;opt.energy=e;opt.charge=1.
						changes.append({"kind":"explicit_energy_charge_example","panel":panel.id,"before":prior,"after":opt.duplicate(true)})
				if opt.get("load","resistor")!="resistor" or not beat.get("actions",[]) is Array:continue
				var phrase:=_cue(beat.say,"replace (?:our |the |a )?resistor with one that has a higher resistance")
				if not phrase.is_empty() and not beat.get("actions",[]).any(func(a):return a is Dictionary and a.get("op")=="replace_load"):
					opt.replacement=true
					beat.get_or_add("actions",[]).append({"op":"replace_load","target":panel.id,"cue":phrase})
					changes.append({"kind":"spoken_resistor_replacement","panel":panel.id,"cue":phrase})
		elif panel.get("tool")=="ac_circuit" and opt.get("qualitative",false) and not opt.has("rms_current"):
			for beat in related:
				var spoken: String=beat.say.to_lower()
				var ac:=RegEx.create_from_string(number+" (?:amps?|amperes?) rms").search(spoken)
				var dc:=RegEx.create_from_string("steady dc current of "+number+" (?:amps?|amperes?)").search(spoken)
				if ac==null or dc==null:continue
				var amount:=_literal_number(ac.get_string(1))
				if amount<=0. or not is_equal_approx(amount,_literal_number(dc.get_string(1))):continue
				opt.rms_current=amount
				changes.append({"kind":"explicit_equal_rms_dc_current","panel":panel.id,"current_A":amount})
				break

## The story compiler owns timing hints for existing, explicitly narrated
## circuit operations. These are exact phrases, not invented state changes.
static func _align_story_actions(source: Dictionary,changes: Array) -> void:
	if not source.get("visual_story",false) is bool or not bool(source.get("visual_story",false)):return
	for panel in source.director.panels:
		if not panel is Dictionary or panel.get("tool") not in ["ac_circuit","series_circuit"] or not panel.get("id") is String or not panel.get("options") is Dictionary:continue
		if panel.options.get("diagram",false):continue
		var name: String=panel.id
		var waveform_seen:=false
		for i in source.beats.size():
			var beat: Variant=source.beats[i]
			if not beat is Dictionary or not beat.get("say") is String or not beat.get("focus",[]) is Array or not beat.get("actions",[]) is Array:continue
			if not beat.get("focus",[]).any(func(id):return id is String and id.get_slice("/",0)==name):continue
			var actions: Array=beat.get_or_add("actions",[])
			var prior:=actions.duplicate(true)
			for action in actions:
				if not action is Dictionary or action.has("cue") or str(action.get("target","")).get_slice("/",0)!=name:continue
				var op: String=str(action.get("op",""))
				var pattern: String=""
				match op:
					"connect":pattern="\\b(?:connect(?:ing)? (?:our|the|a|that) (?:wire|circuit|ac source|battery)|our battery|equal amount of time|wire connecting)\\b"
					"set_mode":
						if action.get("mode")=="ac":pattern="\\b(?:switch(?:es|ing)? (?:its|the) polarity|alternating current)\\b"
						elif action.get("mode")=="dc":pattern="\\b(?:steady dc|equivalent dc|direct current)\\b"
					"demonstrate_flow":pattern="\\b(?:current (?:therefore )?flows|current begins flowing|charge is moving|electrons (?:begin to )?move)\\b"
					"measure_between":pattern="\\b(?:difference in electrical potential|voltage difference is|measured between two points)\\b"
					"transfer_energy":pattern="\\b(?:energy is transferred|energy transfers|resistor still heats up|produces heat|each coulomb (?:gains|receives|gets))\\b"
					"show_waveform":pattern="\\b(?:equal amount of time|same polarity|direct current|current on a graph|on a graph|waveform|positive part|negative part)\\b"
				if pattern.is_empty() or actions.filter(func(other):return other is Dictionary and other.get("op")==op and str(other.get("target","")).get_slice("/",0)==name).size()!=1:continue
				var phrase:=_cue(beat.say,pattern)
				if not phrase.is_empty():
					var before_connection:=false
					if op=="demonstrate_flow":
						for other in actions:
							if other is Dictionary and other.get("op")=="connect" and str(other.get("target","")).get_slice("/",0)==name and other.get("cue") is String and beat.say.find(str(other.cue))>beat.say.find(phrase):
								before_connection=true
					if not before_connection:action.cue=phrase
			if panel.tool=="ac_circuit":
				var existing: bool=actions.any(func(action):return action is Dictionary and action.get("op")=="show_waveform" and str(action.get("target","")).get_slice("/",0)==name)
				var graph_phrase:=_cue(beat.say,"\\bdirect current\\b")
				if graph_phrase.is_empty():graph_phrase=_cue(beat.say,"\\b(?:same polarity|same direction|equal amount of time|average signed value|positive part|negative part|positive half|negative half)\\b")
				if not waveform_seen and not existing and not graph_phrase.is_empty():
					actions.append({"op":"show_waveform","target":name,"cue":graph_phrase})
					existing=true
				waveform_seen=waveform_seen or existing
			if actions!=prior:changes.append({"kind":"literal_visual_story_cues","field":"beats[%d].actions"%i,"before":prior,"after":actions.duplicate(true)})

static func normalize(source: Dictionary,changes: Array) -> void:
	if source.has("raw_scene") or not source.get("director") is Dictionary or not source.director.get("panels") is Array or not source.get("beats") is Array:return
	# A provider may use an imprecise semantic operation without a cue.
	# Attach only a uniquely matched, explicit reversal phrase; do not
	# confuse a discussion of negative current with swapping meter leads.
	for i in source.beats.size():
		var beat: Variant=source.beats[i]
		if not beat is Dictionary or not beat.get("say") is String or not beat.get("actions",[]) is Array:continue
		for action in beat.get("actions",[]):
			if not action is Dictionary or action.has("cue") or action.get("op")!="reverse_probes":continue
			var phrase:=_cue(beat.say,"\\b(?:reverse|swap|exchange) (?:which point|the (?:probes|leads)|the reference)\\b")
			if not phrase.is_empty():
				action.cue=phrase
				changes.append({"kind":"explicit_probe_reversal_cue","field":"beats[%d].actions"%i,"cue":phrase})
	_stated_examples(source,changes)
	_align_story_actions(source,changes)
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
			# Connect on the spoken description of the wire, before its
			# geometry is bent. Otherwise keyword pacing can place connection
			# at the later mention of the circuit while the bend is invisible.
			var connection_phrase:=_cue(beat.say,"\\bwire connecting\\b")
			if not connection_phrase.is_empty():
				for action in beat.get("actions",[]):
					if action is Dictionary and action.get("op")=="connect" and str(action.get("target","")).get_slice("/",0)==name and not action.has("cue"):
						action.cue=connection_phrase
						changes.append({"kind":"spoken_drawing_connection","field":"beats[%d].actions"%i,"cue":connection_phrase})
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
			if source.get("visual_story",false) is bool and bool(source.get("visual_story",false)) and added.any(func(op):return op.op=="compare_nodes") and not prior.any(func(op):return op is Dictionary and op.get("op") in ["move","move_load"]):
				var position_phrase:=_cue(beat.say,"\\bwhere components are drawn\\b")
				if not position_phrase.is_empty():
					var direction: String="right"
					for previous_index in relevant:
						if previous_index>=i:break
						for previous_action in source.beats[previous_index].get("actions",[]):
							if previous_action is Dictionary and previous_action.get("op")=="move_load" and str(previous_action.get("target","")).get_slice("/",0)==name:
								direction="left" if previous_action.get("direction","left")=="right" else "right"
					added.append({"op":"move_load","target":name+"/load","direction":direction,"distance":1.,"cue":position_phrase})
			if added.is_empty():continue
			for action in prior:
				if action is Dictionary and str(action.get("target","")).get_slice("/",0)==name and (action.get("op") in DIAGRAM_OPS or action.get("op") in ["move","deform","stretch"]) and added.any(func(op):return op.op==action.op or (op.op=="move_load" and action.op=="move") or (op.op=="bend_wire" and action.op=="deform") or (op.op=="stretch_wire" and action.op=="stretch")):continue
				next.append(action)
			added.sort_custom(func(a,b):return beat.say.find(a.cue)<beat.say.find(b.cue))
			next.append_array(added)
			beat.actions=next
			if next!=prior:changes.append({"field":"beats[%d].actions"%i,"kind":"spoken_drawing_demonstrations","before":prior,"after":next.duplicate(true)})
