extends RefCounted
## Expand inexpensive semantic authoring into bounded spoken visual clauses.
## This changes timing/staging only: never rewrite narration, invent a value,
## repeat a physical operation or grant semantic approval.
const MAX_AUTHORED_BEATS:=12
const MAX_COMPILED_BEATS:=40
const TARGET_WORDS:=16
const SPLIT_WORDS:=18
const MIN_CLAUSE_WORDS:=5
# Keep cue-generated parts admissible by the presentation compiler.
const MIN_PRESENTATION_CHARS:=8
const MAX_CLAUSE_CHARACTERS:=115
const STOP_WORDS:=["a","an","the","this","that","these","those","is","are","be","to","of","on","in","at","and","or","for","from","with","by","as","it","its","their","we","you","our","can","then","now","one","two","show","look","view","illustrative"]
const OP_WORDS:={"reveal_interior":["inside","interior","cutaway","atom","structure"],"demonstrate_flow":["flow","move","drift","current","circulate"],"measure_between":["voltage","measure","difference","probe","volt"],"reverse_probes":["reverse","swap","exchange","reversing","swapping"],"transfer_energy":["energy","transfer","joule","heat","convert"],"show_waveform":["wave","graph","sine","sinusoidal","plot"],"draw":["draw","trace","line","plot"],"rotate":["rotate","turn","rotation"],"hinge":["open","close","hinge"],"move":["move","travel","slide"],"flow":["flow","current","move"],"stop_flow":["stop","stops","cease","cutoff","abandon","seal"],"stop_spin":["stop","rest","halts"],"sweep":["increase","decrease","change","vary"]}

static func _words(value: String) -> PackedStringArray:
	return RegEx.create_from_string("\\s+").sub(value," ",true).strip_edges().split(" ",false)

static func _tokens(value: String) -> Array[String]:
	var found: Array[String]=[]
	for match_value: RegExMatch in RegEx.create_from_string("[a-zA-Z][a-zA-Z0-9]*").search_all(value.to_lower()):
		var word:=match_value.get_string()
		if word.ends_with("s") and word.length()>4:word=word.left(-1)
		if word.length()>1 and word not in STOP_WORDS and word not in found:found.append(word)
	return found

static func _boundary(word: String) -> int:
	var ending:=word.rstrip("\"'”’)]")
	if ending.ends_with(".") and ending.to_lower() in ["mr.","mrs.","ms.","dr.","prof.","vs.","e.g.","i.e.","a.c.","d.c."]:return 0
	if ending.ends_with(".") or ending.ends_with("!") or ending.ends_with("?"):return 3
	if ending.ends_with(";") or ending.ends_with(":"):return 2
	if ending.ends_with(","):return 1
	return 0

static func clauses(text: String,force_split: bool=false,target_words: int=TARGET_WORDS) -> Array:
	var words:=_words(text)
	if words.size()<=target_words+2 and text.length()<=MAX_CLAUSE_CHARACTERS and not force_split:return [{"text":text,"start":0,"end":words.size()}]
	var result: Array=[]
	var cursor:=0
	while cursor<words.size():
		var remaining:=words.size()-cursor
		var remainder:=" ".join(words.slice(cursor))
		if remaining<=target_words and (remainder.length()<=MAX_CLAUSE_CHARACTERS or remaining<6) and (not force_split or not result.is_empty() or remaining<10):
			result.append({"text":" ".join(words.slice(cursor)),"start":cursor,"end":words.size()});break
		var limit:=mini(target_words,remaining)
		if force_split and result.is_empty() and remaining<=target_words:limit=maxi(5,ceili(float(remaining)*.5))
		var text_size:=0
		for n in limit:
			text_size+=words[cursor+n].length()+1
			if text_size>MAX_CLAUSE_CHARACTERS and n>=6:limit=n;break
		var count:=limit
		if remaining-count<5 and remaining>count:count=ceili(float(remaining)*.5)
		var best_score:=-INF
		# Search the original interval, not a shrinking loop limit. Prefer
		# sentence boundaries; subordinate comma breaks are a last resort.
		for n in range(MIN_CLAUSE_WORDS,count+1):
			if remaining-n<MIN_CLAUSE_WORDS and remaining-n>0:continue
			var punctuation:=_boundary(words[cursor+n-1])
			if punctuation==0:continue
			var score:=float(punctuation)*8.-absf(float(n)-13.)*.45
			if score>best_score:best_score=score;count=n
		result.append({"text":" ".join(words.slice(cursor,cursor+count)),"start":cursor,"end":cursor+count})
		cursor+=count
	return result

static func _catalog(source: Dictionary) -> Dictionary:
	var catalog: Dictionary={}
	var objects: Array=source.get("objects",[]) if source.get("objects",[]) is Array else []
	for object in objects:
		if object is Dictionary and object.get("id") is String:
			var names:=str(object.id)+" "+str(object.get("label",""))+" "+str(object.get("symbol",object.get("shape","")))
			catalog[object.id]={"tokens":_tokens(names),"raw":object}
	if source.get("director") is Dictionary and source.director.get("panels") is Array:
		for panel in source.director.panels:
			if not panel is Dictionary or not panel.get("id") is String:continue
			var options: Dictionary=panel.get("options",{}) if panel.get("options",{}) is Dictionary else {}
			var names:=str(panel.id)+" "+str(options.get("label",""))+" "+str(options.get("material",""))+" "+str(options.get("load",""))
			if panel.get("tool")=="particle_structure":names+=" atom nucleus proton electron"
			catalog[panel.id]={"tokens":_tokens(names),"named_tokens":_tokens(str(panel.id)+" "+str(options.get("label",""))+" "+str(options.get("material",""))),"raw":panel}
	return catalog

static func _score(tokens: Array,keywords: Array) -> int:
	var value:=0
	for token in tokens:
		if token in keywords:value+=1
	return value

static func _panel(id: String,catalog: Dictionary) -> String:
	return id if catalog.has(id) else id.get_slice("/",0)

static func _keywords(id: String,catalog: Dictionary) -> Array:
	var key:=_panel(id,catalog)
	if catalog.has(key) and catalog[key].raw.get("tool")=="assembly" and "/" in id:
		var tokens: Array=catalog[key].tokens.duplicate()
		for word in _tokens(id.get_slice("/",1).replace("."," ")):
			if word not in tokens:tokens.append(word)
		return tokens
	return catalog[key].tokens if catalog.has(key) else _tokens(id)

static func _rich_panels(focus: Array,catalog: Dictionary,director: bool) -> Array:
	var panels: Array=[]
	if not director:return panels
	for id in focus:
		if not id is String:continue
		var key:=_panel(id,catalog)
		if catalog.has(key) and catalog[key].raw.get("tool","")!="assembly" and key not in panels:panels.append(key)
	return panels

static func _mechanism_plot(focus: Array,catalog: Dictionary) -> bool:
	var panels: Array=[]
	for id in focus:
		if not id is String:return false
		var name:=_panel(id,catalog)
		if not catalog.has(name):return false
		if name not in panels:panels.append(name)
	return panels.size()==2 and panels.any(func(name):return catalog[name].raw.get("tool")=="assembly") and panels.any(func(name):return catalog[name].raw.get("tool")=="graph")

static func _panel_conflict(action: Dictionary,other: Dictionary,catalog: Dictionary) -> bool:
	# A targetless shared-model update is not a competing visual panel.
	var target:=_panel(str(action.get("target","")),catalog)
	var previous:=_panel(str(other.get("target","")),catalog)
	if target.is_empty() or previous.is_empty() or not catalog.has(target) or not catalog.has(previous) or target==previous:return false
	return not _mechanism_plot([target,previous],catalog)

## Literal spoken cue matching uses whole words, preserving the source
## narration. This is a local alignment hint, not an invented timestamp.
static func _cue_word(word: String) -> String:
	return word.to_lower().strip_edges().lstrip("(\"'“‘[").rstrip(".,;:!?)\"'”’]")

static func cue_span(narration: String,cue: Variant) -> Dictionary:
	if not cue is String or cue.strip_edges().is_empty() or cue.length()>120:return {}
	var words:=_words(narration)
	var wanted:=_words(cue)
	if wanted.is_empty() or wanted.size()>16 or wanted.size()>words.size():return {}
	var matches: Array=[]
	for start in range(words.size()-wanted.size()+1):
		var equal:=true
		for j in wanted.size():
			if _cue_word(words[start+j])!=_cue_word(wanted[j]):equal=false;break
		if equal:matches.append(start)
	if matches.size()!=1:return {}
	return {"start":matches[0],"end":int(matches[0])+wanted.size()}

static func _cue_parts(narration: String,parts: Array,spans: Array) -> Array:
	if spans.is_empty():return parts
	var words:=_words(narration)
	var cuts: Array=[0,words.size()]
	var required: Array=[0,words.size()]
	for part in parts:
		var at: int=part.start
		if not spans.any(func(span):return at>int(span.start) and at<int(span.end)) and at not in cuts:cuts.append(at)
	for span in spans:
		if int(span.start) not in cuts:cuts.append(int(span.start))
		if int(span.start) not in required:required.append(int(span.start))
	cuts.sort()
	# An exact action cut may sit just after a sentence boundary and
	# leave a fragment such as "If we" that cannot be played. Remove
	# optional cuts first, preserving literal operation starts whenever
	# possible. If two required cuts are too close, keep the complete
	# phrase in one playable clause and record the true word offset.
	var i:=0
	while i<cuts.size()-1 and cuts.size()>2:
		var part_text: String=" ".join(words.slice(int(cuts[i]),int(cuts[i+1])))
		if part_text.length()>=MIN_PRESENTATION_CHARS:
			i+=1;continue
		var remove_at: int
		if cuts[i+1] not in required:remove_at=i+1
		elif cuts[i] not in required:remove_at=i
		elif i+1<cuts.size()-1:remove_at=i+1
		else:remove_at=i
		cuts.remove_at(remove_at)
		i=maxi(0,remove_at-1)
	var result: Array=[]
	for j in range(cuts.size()-1):result.append({"text":" ".join(words.slice(int(cuts[j]),int(cuts[j+1]))),"start":cuts[j],"end":cuts[j+1]})
	return result

static func _action_slot(action: Dictionary,parts: Array,catalog: Dictionary,start: int=0) -> int:
	var keywords: Array=OP_WORDS.get(str(action.get("op","")),[])
	var target_words:=_keywords(str(action.get("target",action.get("quantity",""))),catalog)
	if action.get("op")=="set_mode":keywords=["alternating","switch","polarity","reverse","ac"] if action.get("mode")=="ac" else ["steady","direct","dc","same"]
	elif action.get("op")=="show_waveform":keywords=["graph","waveform","plot","sine","trace","point"]
	var best:=start
	var score:=-1
	for i in range(start,parts.size()):
		var tokens:=_tokens(parts[i].text)
		var verb_score:=_score(tokens,keywords)
		var rank:=verb_score*3+_score(tokens,target_words)*4
		if action.get("op")=="reverse_probes" and verb_score>0:rank+=100
		if rank>score:best=i;score=rank
	return best

static func _select_focus(original: Array,part: Dictionary,catalog: Dictionary,director: bool,actions: Array,ordinal: int,total: int) -> Dictionary:
	if director and original.any(func(id):return not id is String or not catalog.has(_panel(str(id),catalog))):return {"ok":true,"focus":original.duplicate(),"reason":"invalid_authored_reference"}
	var required: Array=[]
	for action in actions:
		if not action is Dictionary:continue
		for field in ["target","path"]:
			if action.get(field) is String and catalog.has(_panel(action[field],catalog)) and action[field] not in required:required.append(action[field])
	if director and _rich_panels(required,catalog,true).size()>1:return {"ok":false,"reason":"Narration clause combines operations on separate detailed panels; place those operations in successive spoken clauses."}
	var focus: Array=[]
	var tokens:=_tokens(part.text)
	var highest:=0
	for id in original:
		if not id is String:focus.append(id);continue
		var score:=_score(tokens,_keywords(id,catalog))
		if score>highest:focus=[id];highest=score
		elif score>0 and score==highest:focus.append(id)
	var reason:="named_content" if highest>0 else "authored_focus"
	if director:
		if not required.is_empty():
			focus=required.duplicate();reason="visible_action_target"
			for id in original:
				if id is String and "/" in id and _panel(id,catalog) in required.map(func(value):return _panel(str(value),catalog)) and id not in focus:focus.append(id)
		else:
			# Resolve an explicit named view already present in the source.
			# A model may focus the atom while saying "inside the copper wire";
			# the declared names make the intended panel unambiguous locally.
			var named: Array=[];var best_named:=0;var authored_named:=0
			for id in original:
				if id is String and catalog.has(_panel(id,catalog)):authored_named=maxi(authored_named,_score(tokens,catalog[_panel(id,catalog)].get("named_tokens",[])))
			var authored_panels: Array=original.filter(func(id):return id is String).map(func(id):return _panel(id,catalog))
			var calculation: bool=tokens.any(func(word):return word in ["ratio","calculate","calculating","calculation","divide","dividing","division","formula","equation"])
			for id in catalog:
				var tool: String=catalog[id].raw.get("tool","")
				if tool=="assembly":continue
				# A shared quantity name (e.g. current) is not an instruction
				# to replace a running measurement with its static ratio card.
				if tool=="ratio" and id not in authored_panels and not calculation:continue
				var rank:=_score(tokens,catalog[id].get("named_tokens",[]))
				if rank>best_named:named=[id];best_named=rank
				elif rank>0 and rank==best_named:named.append(id)
			if named.size()==1 and best_named>authored_named:
				focus=named;reason="explicit_declared_panel"
			elif focus.is_empty():
				if original.size()>1 and total>1:
					focus=[original[mini(original.size()-1,floori(float(ordinal)*float(original.size())/float(total)))]];reason="authored_panel_order"
				else:focus=original.duplicate()
		if _rich_panels(focus,catalog,true).size()>1:focus=[focus[0]]
		# The authored mechanism and its shared-model plot are a single
		# instructional view; operating one must not discard the other.
		if _mechanism_plot(original,catalog):
			var paired:=original.map(func(id):return _panel(str(id),catalog))
			if not focus.is_empty() and focus.all(func(id):return _panel(str(id),catalog) in paired) and required.all(func(id):return _panel(str(id),catalog) in paired):
				focus=original.duplicate();reason="paired_mechanism_plot"
	else:
		if focus.is_empty():focus=original.duplicate()
		for id in required:
			if id not in focus:focus.append(id)
	return {"ok":true,"focus":focus,"reason":reason}

static func _stage_annotations(labels: Array,parts: Array,catalog: Dictionary) -> Array:
	var staged: Array=[]
	for _part in parts:staged.append([])
	for label in labels:
		if not label is Dictionary:staged[0].append(label);continue
		var keywords:=_tokens(str(label.get("text","")))
		var target_words:=_keywords(str(label.get("target","")),catalog)
		var best:=0;var score:=-1
		for i in parts.size():
			var tokens:=_tokens(parts[i].text)
			var rank:=_score(tokens,keywords)*2+_score(tokens,target_words)
			if rank>score:best=i;score=rank
		staged[best].append(label.duplicate(true))
	return staged

# Merge provider-authored dangling sentence tails before scheduling. Raw
# timelines keep their authored boundaries. Do not merge distinct subjects,
# physical commands, or an independently punctuated short sentence.
static func _spoken_units(source: Dictionary) -> Array:
	var units: Array=[]
	var raw: bool=source.has("raw_scene")
	for i in source.get("beats",[]).size():
		var beat: Dictionary=source.beats[i]
		var words:=_words(str(beat.say))
		if not raw and not units.is_empty() and words.size()<=MIN_CLAUSE_WORDS:
			var prior: Dictionary=units[-1]
			var prior_words:=_words(str(prior.beat.say))
			var same_focus: bool=prior.beat.get("focus",[])==beat.get("focus",[])
			var safe_actions: bool=beat.get("actions",[]).all(func(action):return action is Dictionary and (action.get("op") in ["highlight","show","label"] or action in prior.beat.get("actions",[])))
			if not prior_words.is_empty() and _boundary(prior_words[-1])<2 and same_focus and safe_actions:
				prior.beat.say=str(prior.beat.say)+" "+str(beat.say)
				for field in ["actions","annotations","show","hide"]:
					for item in beat.get(field,[]):
						var target: Array=prior.beat.get_or_add(field,[])
						if item not in target:target.append(item.duplicate(true) if item is Dictionary else item)
				prior.indices.append(i)
				continue
		units.append({"beat":beat.duplicate(true),"indices":[i]})
	return units

static func expand(source: Dictionary) -> Dictionary:
	var output:=source.duplicate(true)
	var beats: Array=source.get("beats",[])
	var expanded: Array=[]
	var segments: Array=[]
	var authored_focuses: Array=[]
	var displaced_cues: Array=[]
	var aligned_cues: Array=[]
	var scheduled_steps: Array=[]
	var motion_spans: Array=[]
	var catalog:=_catalog(source)
	var director: bool=source.get("director") is Dictionary and not source.director.is_empty()
	for unit in _spoken_units(source):
		var original: Dictionary=unit.beat
		var index: int=unit.indices[0]
		var focus: Array=original.get("focus",[])
		for original_index in unit.indices:
			authored_focuses.append({"source_index":original_index,"expanded_index":expanded.size(),"focus":beats[original_index].get("focus",[]).duplicate(true)})
		var rich:=_rich_panels(focus,catalog,director)
		# New visual-first compositions use shorter spoken ideas, while
		# archived timelines retain their original pacing contract.
		var target_words:=10 if source.get("visual_story",false) and not source.has("raw_scene") else TARGET_WORDS
		var parts:=clauses(str(original.say),rich.size()>1,target_words)
		var spans: Array=[]
		for action in original.get("actions",[]):
			if not action is Dictionary or not action.has("cue"):continue
			var span:=cue_span(str(original.say),action.cue)
			if span.is_empty():return {"ok":false,"field":"beats[%d].actions"%index,"error":"Every action cue must be a unique exact spoken phrase in its beat."}
			spans.append(span)
		parts=_cue_parts(str(original.say),parts,spans)
		# A short continuous movement can straddle two speech cues. Keep
		# its one authored endpoint; the compiler lengthens the transition
		# itself. Never duplicate a turn, replay a finished movement, or
		# override a literal action cue or a native/raw timeline.
		var stretch_motion:=false
		var authored_actions: Array=original.get("actions",[])
		if source.get("visual_story",false)==true and not director and not source.has("raw_scene") and spans.is_empty() and parts.size()==2 and _words(str(original.say)).size()<=20 and authored_actions.size()==1 and authored_actions[0] is Dictionary and original.get("show",[]).is_empty() and original.get("hide",[]).is_empty():
			var command: Dictionary=authored_actions[0]
			var target: String=str(command.get("target",""))
			var op: String=str(command.get("op",""))
			var shape: String=str(catalog.get(target,{}).get("raw",{}).get("shape",""))
			stretch_motion=not shape.is_empty() and shape!="spatial" and target in focus and op in ["follow","move","rotate","hinge","scale","expand","compress","draw","morph"] and original.get("intent") in ["process","continuous","transform"]
			if stretch_motion:motion_spans.append({"compiled_index":expanded.size(),"source_index":index,"operation":op,"target":target,"span_beats":2})
		# An explicit raw renderer scene owns its timeline. Repartition its
		# presentation windows below; never regenerate or stretch its tracks.
		var scheduled: Array=[]
		for _part in parts:scheduled.append([])
		var last_action:=0
		for action in original.get("actions",[]):
			if not action is Dictionary:scheduled[0].append(action);continue
			var optional: bool=director and action.get("op") in ["show","highlight","label"]
			var literal: Dictionary=cue_span(str(original.say),action.cue) if action.has("cue") else {}
			var slot:=0 if stretch_motion else _action_slot(action,parts,catalog,0 if optional else last_action)
			if not literal.is_empty():
				for j in parts.size():
					if int(parts[j].start)<=int(literal.start) and int(literal.start)<int(parts[j].end):slot=j;break
				if director and scheduled[slot].any(func(other):return other is Dictionary and _panel_conflict(action,other,catalog)):return {"ok":false,"field":"beats[%d].actions"%index,"error":"Conflicting detailed panels share one exact spoken cue; use successive cues."}
			if director and literal.is_empty():
				var preferred:=slot
				while slot<parts.size() and scheduled[slot].any(func(other):return other is Dictionary and _panel_conflict(action,other,catalog)):slot+=1
				if slot>=parts.size() and optional:
					# Attention cues need not dictate the chronology of physical
					# operations. Try a compatible earlier spoken clause.
					for j in range(0,preferred):
						if not scheduled[j].any(func(other):return other is Dictionary and _panel_conflict(action,other,catalog)):
							slot=j;break
				if slot>=parts.size() and not optional:
					# A redundant show/highlight may yield to a real state
					# change. Never drop or reorder a conflicting physical one.
					for j in range(last_action,parts.size()):
						var blockers: Array=scheduled[j].filter(func(other):return other is Dictionary and _panel_conflict(action,other,catalog))
						if blockers.all(func(other):return other.get("op") in ["show","highlight","label"]):
							for blocker in blockers:
								scheduled[j].erase(blocker)
								displaced_cues.append({"source_index":index,"action":blocker,"reason":"physical_operation_priority"})
							slot=j;break
				if slot>=parts.size() and optional:
					displaced_cues.append({"source_index":index,"action":action,"reason":"redundant_attention_cue"})
					continue
				if slot>=parts.size():return {"ok":false,"field":"beats[%d].actions"%index,"error":"beats[%d].actions: Use successive clauses for operations on separate detailed panels."%index}
			var command: Dictionary=action.duplicate(true)
			if not literal.is_empty():
				aligned_cues.append({"source_index":index,"compiled_index":expanded.size()+slot,"operation":command.get("op",""),"target":command.get("target",""),"cue":command.cue,"word_start":literal.start,"clause_word_offset":int(literal.start)-int(parts[slot].start)})
				command.erase("cue")
			scheduled[slot].append(command)
			if not optional:last_action=maxi(last_action,slot)
		var labels:=_stage_annotations(original.get("annotations",[]),parts,catalog)
		for ordinal in parts.size():
			var part: Dictionary=parts[ordinal]
			var beat:=original.duplicate(true)
			beat.say=part.text
			# An exact-cue split may isolate a genuine invitation before
			# its first action. Do not treat "let's look ... when we" as
			# a claim that the replacement has already occurred.
			if ordinal==0 and parts.size()>1 and not spans.is_empty() and scheduled[ordinal].all(func(action):return action is Dictionary and action.get("op") in ["show","label","highlight"]) and spans.all(func(span):return int(span.start)>=int(part.end)) and (int(part.end)-int(part.start)<=4 or RegEx.create_from_string("\\?\\s*(?:let.s)?\\s*$").search(str(beat.say).to_lower())!=null or RegEx.create_from_string("^let.s (?:look at|see) what happens when we$").search(str(beat.say).to_lower())!=null):
				beat.intent="introduce"
			# A split can isolate an explicit fixed-state explanation
			# from the subsequent action. Keep this intent narrowly tied
			# to a stated absence of change, never to failed motion evidence.
			if source.get("visual_story",false)==true and parts.size()>1 and beat.get("intent")=="process" and scheduled[ordinal].all(func(action):return action is Dictionary and action.get("op") in ["show","highlight","label"]):
				if RegEx.create_from_string("\\b(?:haven.t|hasn.t|have not|has not) (?:switched|changed|reversed)\\b").search(str(beat.say).to_lower())!=null:
					beat.intent="static_relationship"
					beat.observation_reason="Observe the explicitly unchanged state before the next operation."
			var selected: Dictionary={"ok":true,"focus":focus.duplicate(),"reason":"authored_focus"}
			if parts.size()>1 or director:
				var focus_actions: Array=scheduled[ordinal].duplicate()
				if director:
					for label in labels[ordinal]:
						if not label is Dictionary or not label.get("target") is String:continue
						var panel:=_panel(label.target,catalog)
						if catalog.get(panel,{}).get("raw",{}).get("tool")=="assembly":focus_actions.append({"op":"label","target":label.target})
				selected=_select_focus(focus,part,catalog,director,focus_actions,ordinal,parts.size())
				if not selected.ok:return {"ok":false,"field":"beats[%d].actions"%index,"error":"beats[%d].actions: "%index+str(selected.reason)}
				beat.focus=selected.focus
			if parts.size()>1 or scheduled[ordinal]!=original.get("actions",[]):
				beat.actions=scheduled[ordinal]
				beat.annotations=labels[ordinal]
				if ordinal>0:beat.erase("show");beat.erase("hide")
			# Save final scheduled commands after conflict resolution, so the
			# audit can distinguish a new physical operation from ambient motion.
			for action in beat.get("actions",[]):
				if action is Dictionary and action.get("op") is String:
					scheduled_steps.append({"compiled_index":expanded.size(),"source_index":index,"operation":action.op,"target":action.get("target",""),"quantity":action.get("quantity","")})
			expanded.append(beat)
			segments.append({"source_index":index,"source_indices":unit.indices.duplicate(),"clause_index":ordinal,"clause_count":parts.size(),"word_start":int(part.start),"word_end":int(part.end),"estimated_seconds":snappedf(maxf(float(part.end-part.start)*.43,float(str(part.text).length())*.055),.01),"focus_reason":selected.reason,"semantic_focus":beat.get("focus",[]).duplicate()})
	if expanded.size()>MAX_COMPILED_BEATS:return {"ok":false,"field":"beats","error":"beats: Narration exceeds forty bounded visual clauses; split the lesson into shorter scenes."}
	output.beats=expanded
	return {"ok":true,"source":output,"receipt":{"source_beat_count":beats.size(),"expanded_beat_count":expanded.size(),"segments":segments,"authored_focuses":authored_focuses,"displaced_cues":displaced_cues,"aligned_action_cues":aligned_cues,"scheduled_steps":scheduled_steps,"motion_spans":motion_spans,"policy":"Exact ordered narration; short clauses; each operation once; declared content determines focus; no provider request."}}

static func remap_failure(failure: Dictionary,receipt: Dictionary) -> Dictionary:
	if failure.get("ok",false):return failure
	var result:=failure.duplicate(true)
	var segments: Array=receipt.get("segments",[])
	var pattern:=RegEx.create_from_string("beats\\[(\\d+)\\]")
	for field in ["field","error"]:
		if not result.get(field) is String:continue
		var matches:=pattern.search_all(result[field])
		matches.reverse()
		for found: RegExMatch in matches:
			var index:=int(found.get_string(1))
			if index>=segments.size():continue
			var text: String=result[field]
			result[field]=text.left(found.get_start())+"beats[%d]"%int(segments[index].source_index)+text.substr(found.get_end())
	if result.get("errors") is Array:result.errors=result.errors.map(func(value):return remap_failure({"error":value},receipt).get("error",value))
	if result.get("issues") is Array:result.issues=result.issues.map(func(value):return remap_failure(value,receipt) if value is Dictionary else value)
	result.pacing=receipt
	return result
