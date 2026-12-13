extends RefCounted
## Pure-data presentation timing and educational checks shared by preparation
## and delivery. Never depends on the board, faculty, or live scene tree.
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const SpeechMath=preload("res://scripts/campus/academics/speech_math.gd")
const GeneratedMathExamples=preload("res://scripts/campus/academics/educational_generated_math_examples.gd")
const MathConceptExamples=preload("res://scripts/campus/academics/educational_math_concept_examples.gd")
const ElectricalExamples=preload("res://scripts/campus/academics/educational_electrical_examples.gd")
const DigitalExamples=preload("res://scripts/campus/academics/educational_digital_examples.gd")
const WorkedExamples=preload("res://scripts/campus/academics/educational_worked_examples.gd")
const MathSupport=preload("res://scripts/campus/academics/educational_math_support.gd")
const SemanticReview=preload("res://scripts/campus/academics/educational_semantic_review.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const PresentationLayout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")
const MAX_BEATS:=40

static func _references(block: Dictionary) -> Dictionary:
	var refs:={str(block.id):{"element_id":str(block.id),"rect":block.rect,"kind":str(block.kind)}}
	for key in block.get("subreferences",{}):refs[str(block.id)+"."+str(key)]={"element_id":str(block.id),"rect":block.subreferences[key],"kind":"circuit_component"}
	if block.kind=="animation":
		var cell: Rect2=block.rect
		var player:=Playback.new()
		if not player.load_scene(block.scene):return refs
		for object: Dictionary in block.scene.objects:
			refs[str(block.id)+"."+str(object.id)]={"element_id":str(block.id),"object_id":str(object.id),"rect":PresentationLayout.object_reference(player,str(object.id),cell,block.get("presentation_mode",false)),"kind":str(object.type)}
	for item in block.get("refs",[]):
		if not item is Dictionary or not item.get("id") is String or not item.get("rect") is Array or item.rect.size()!=4:continue
		var box: Array=item.rect
		if box.any(func(value):return not (value is int or value is float) or not is_finite(float(value))):continue
		var relative:=Rect2(float(box[0]),float(box[1]),float(box[2]),float(box[3]))
		if not Rect2(0,0,1,1).encloses(relative) or not relative.has_area():continue
		refs[str(block.id)+"."+str(item.id)]={"element_id":str(block.id),"rect":Rect2(block.rect.position+relative.position*block.rect.size,relative.size*block.rect.size),"kind":str(block.kind)}
	if block.kind=="equation" and block.has("math_refs"):
		for token: String in block.math_refs:
			var measured: Rect2=block.math_refs[token]
			measured.position+=block.rect.position
			refs[str(block.id)+"."+token]={"element_id":str(block.id),"rect":measured.intersection(block.rect),"kind":"variable"}
		# Legacy reference aliases can still select the whole formula if a
		# source token was expanded into separate mathematical glyphs.
		for token: RegExMatch in RegEx.create_from_string("[A-Za-zΔΩ]+|[0-9]+(?:[.][0-9]+)?").search_all(str(block.text)):
			var key:=str(block.id)+"."+token.get_string()
			if not refs.has(key):refs[key]={"element_id":str(block.id),"rect":block.rect,"kind":"equation"}
	elif block.kind=="equation":
		var font: Font=ThemeDB.fallback_font
		var words:=RegEx.create_from_string("[A-Za-zΔΩ]+|[0-9]+(?:[.][0-9]+)?")
		var row:=0
		var token_index:=0
		for line in str(block.text).split("\n"):
			for match_value: RegExMatch in words.search_all(line):
				var token:=match_value.get_string()
				var x:=font.get_string_size(line.left(match_value.get_start()),HORIZONTAL_ALIGNMENT_LEFT,-1.,int(block.font_size)).x
				var width:=font.get_string_size(token,HORIZONTAL_ALIGNMENT_LEFT,-1.,int(block.font_size)).x
				refs[str(block.id)+"."+token]={"element_id":str(block.id),"rect":Rect2(block.rect.position+Vector2(12+x,10+row*float(block.line_height)),Vector2(width,float(block.line_height))),"kind":"variable"}
				refs[str(block.id)+".token_"+str(token_index)]=refs[str(block.id)+"."+token]
				token_index+=1
			row+=1
	return refs

static func compile_beats(spec: Dictionary,document: Dictionary) -> Dictionary:
	var errors: Array=document.get("errors",[])
	var beats: Array=[]
	var texts: Array[String]=[]
	var starts: Array[int]=[]
	var ids: Dictionary={}
	var simulators: Dictionary={}
	var refs: Dictionary={}
	for element: Dictionary in document.get("elements",[]):
		refs.merge(_references(element),false)
		if element.kind=="animation":
			var player:=Playback.new();player.load_scene(element.scene);simulators[element.id]=player
	document.references=refs
	var value: Variant=spec.get("beats")
	if not value is Array or value.is_empty() or value.size()>MAX_BEATS:
		errors.append("Use one to forty reachable narration beats.");document.ok=false;document.errors=errors;return document
	var visible: Array=[]
	var previous_stage:=-1
	var cursor:=0
	for raw in value:
		if not raw is Dictionary:errors.append("Narration beat is not an object.");continue
		var beat: Dictionary=raw.duplicate(true)
		var id:=str(beat.get("id",""));var text:=Speech.presentation_text(SpeechMath.display(str(beat.get("narration",""))))
		var stage:=int(beat.get("stage",0))
		if id.is_empty() or ids.has(id) or text.length()<8 or text.length()>1800:errors.append("Invalid narration beat identity or length.");continue
		if stage<previous_stage:errors.append("Presentation stages cannot run backward.")
		if stage!=previous_stage:visible=visible.filter(func(target):return document.elements.any(func(element):return element.id==target and element.get("persistent",false)))
		previous_stage=stage
		var reveal: Variant=beat.get("reveal_ids",[])
		var hide: Variant=beat.get("hide_ids",[])
		var focus: Variant=beat.get("focus_ids",[])
		if not reveal is Array or not focus is Array or focus.is_empty():errors.append("Every narration beat needs explicit visual references.");continue
		if not hide is Array:errors.append("Hidden element IDs must be an array.");continue
		for target in hide:
			if not target is String or not refs.has(str(target)) or str(refs[str(target)].element_id)!=str(target):errors.append("Unknown hidden element: "+str(target));continue
			visible.erase(target)
		for target in reveal:
			if not target is String:errors.append("Reveal references must be stable string IDs.");continue
			if not refs.has(str(target)) or str(refs[target].element_id)!=str(target):errors.append("Unknown reveal element: "+str(target));continue
			if not document.elements.any(func(element):return element.id==target and (int(element.stage)==stage or (element.persistent and (not document.get("prepared_direct",false) or int(element.stage)<=stage)))):errors.append("A beat reveals an element from another stage: "+str(target));continue
			if target not in visible:visible.append(target)
		var commands: Variant=beat.get("animation_commands",[])
		if not commands is Array or commands.size()>8:errors.append("Invalid animation command sequence.")
		else:
			for instruction in commands:
				if not instruction is Dictionary or not instruction.get("command") is Dictionary or not simulators.has(str(instruction.get("target",""))):errors.append("Animation command has no declared target.");continue
				if not simulators[instruction.target].command(instruction.command):errors.append("Invalid animation command on "+str(instruction.target))
				elif instruction.command.get("op","") in ["add","update","duplicate","remove","restore"]:
					for element: Dictionary in document.elements:
						if element.id==instruction.target:
							var edited:=element.duplicate(false);edited.scene=simulators[instruction.target].scene
							refs.merge(_references(edited),true)
		# Validate actual simultaneous placement, including persistent visuals.
		if document.get("prepared_direct",false):
			var on_screen: Array=document.elements.filter(func(element):return element.id in visible)
			for i in on_screen.size():
				for j in range(i+1,on_screen.size()):
					if on_screen[i].rect.intersects(on_screen[j].rect):errors.append("Visible elements overlap: "+str(on_screen[i].id)+" and "+str(on_screen[j].id))
		for target in focus:
			if not target is String:errors.append("Focus references must be stable string IDs.");continue
			if not refs.has(str(target)):errors.append("Missing narration-referenced object: "+str(target))
			elif refs[target].element_id not in visible:errors.append("Narration refers to a hidden object: "+str(target))
			elif refs[target].has("object_id") and simulators.has(refs[target].element_id) and not simulators[refs[target].element_id].objects.has(refs[target].object_id):errors.append("Narration refers to a removed animation object: "+str(target))
		var teacher: Variant=beat.get("teacher_action",{})
		if not teacher is Dictionary or (not teacher.is_empty() and (teacher.get("op","") not in ["point","write","circle","underline","connect","erase_annotation"] or not refs.has(str(teacher.get("target",""))))):errors.append("Invalid teacher action reference.")
		elif not teacher.is_empty():
			if teacher.has("command") or teacher.has("code") or teacher.has("script"):errors.append("Teacher actions use validated references, not generated commands or scripts.")
			if teacher.op=="connect" and not refs.has(str(teacher.get("to",""))):errors.append("A connection needs a second declared visual reference.")
			if teacher.op!="erase_annotation" and refs[str(teacher.target)].element_id not in visible:errors.append("The teacher cannot act on a hidden visual.")
			if teacher.op=="connect" and refs.has(str(teacher.get("to",""))) and refs[str(teacher.to)].element_id not in visible:errors.append("The connection endpoint is hidden.")
			# An AI plan may ask to copy its own prose. Keep that material as
			# a prepared reveal and point at it; reserve handwriting for math,
			# short labels and explicit educational annotations.
			if document.get("prepared_direct",false) and teacher.op!="point" and (not teacher.get("live_annotation",false) or (teacher.op=="write" and str(teacher.get("text","")).is_empty())):
				beat.teacher_action={"op":"point","target":str(teacher.target)}
			elif teacher.op=="write":
				var target_id:=str(teacher.target)
				var target_ref: Dictionary=refs.get(target_id,{})
				var explicit:=str(teacher.get("text",""))
				var copy_prose:=false
				if explicit.is_empty() and target_ref.get("kind","")=="text":
					for element: Dictionary in document.elements:
						if str(element.id)==target_id:
							var printed:=str(element.get("text",""))
							copy_prose=printed.length()>48 or printed.split(" ",false).size()>8 or "\n" in printed
							break
				elif explicit.length()>80 and MathSupport.has_prose(explicit):copy_prose=true
				if copy_prose:beat.teacher_action={"op":"point","target":target_id}
		beat.id=id;beat.narration=text;beat.stage=stage
		beat.inspection_ms=clampi(int(beat.get("inspection_ms",0)),0,1500 if document.get("prepared_direct",false) else 3500)
		if document.get("prepared_direct",false) and str(beat.get("observation_reason","")).strip_edges().is_empty():beat.inspection_ms=0
		beat.reveal_ids=reveal;beat.hide_ids=hide;beat.focus_ids=focus;beat.animation_commands=commands
		ids[id]=true;starts.append(cursor);texts.append(text);cursor+=text.length()+1;beats.append(beat)
	var narration:=" ".join(texts)
	var parts:=Speech.presentation_parts(narration,texts)
	if parts.is_empty():errors.append("Presentation narration must fit forty-eight exact speech cues of at most 1600 characters without crossing a beat boundary.")
	var mapping: Array[int]=[]
	var offset:=0
	for part in parts:
		var start:=narration.find(part,offset)
		if start<0:errors.append("A presentation speech part does not match its narration.");continue
		var end:=start+part.length()
		var owner:=0
		for i in starts.size():
			if starts[i]<=start:owner=i
			elif starts[i]<end:errors.append("A speech chunk crosses a beat boundary; shorten or split this minisegment.")
		mapping.append(owner);offset=end
	for i in beats.size():
		if i not in mapping:errors.append("Narration beat has no delivered speech chunk: "+str(beats[i].id))
	document.merge({"presentation_version":2,"beats":beats,"narration":narration,"presentation_parts":parts,"part_beats":mapping,"initial_visible_ids":beats[0].get("reveal_ids",[]) if not beats.is_empty() else [],"beat_index":-1,"active_stage":0,"errors":errors},true)
	document.ok=bool(document.get("ok",false)) and errors.is_empty()
	return document

static func selected_facts(stage: Dictionary,item: Dictionary) -> Array[Dictionary]:
	var facts: Array[Dictionary]=[]
	for fact: Dictionary in stage.get("trusted_facts",[]):
		if str(fact.get("id","")) in item.get("concept_ids",[]):facts.append(fact)
	return facts

## The generation prompt and validator must classify facts the same way.
static func education_family(fact: Dictionary) -> String:
	var title:=str(fact.get("title",fact.get("focus","")))
	var kind:=Content.family(title)
	if kind=="parallel" and not "parallel" in title.to_lower() and ["electrical node","node potential","connections in a drawing"].any(func(term):return term in title.to_lower()):return "node"
	return kind

static func visual_contract(fact: Dictionary) -> String:
	if "safe measurement sequence" in str(fact.get("title","")).to_lower():return "Use a procedure element for ordered safety steps, including isolated power, output zero, suitable mode/connection before energizing. Use circuit topology for any depicted hookup, never loose leads that imply connection."
	if "connections in a drawing" in str(fact.get("title","")).to_lower():return "Compare an unconnected crossing with a marked junction, and trace source/load/return in a real circuit. Do not draw a continuous wire bypassing a component. Use diagram.command.circuit for actual circuit topology and simple geometry for crossing illustrations."
	match education_family(fact):
		"node":return "Show a conducting wire (path, line or polygon) and two distinct circle/ellipse/point markers on it. For an animation, map semantic_roles.wire to e.g. node_scene.wire; map point_a and point_b to the distinct markers. Or use a diagram.command.circuit with actual shared nodes. No need for parallel loads just to explain a node."
		"current","ampere":
			return "Prefer kind:flow for a wire section with moving charge and counting marker. Map wire/counting_point to f.wire/f.counting_point. Also show the closed circuit when explaining circulation; for ampere show ΔQ/Δt and C/s."
		"voltage":return "Show two identifiable reference points or a real circuit. Never depict a nonzero voltage across one uninterrupted ideal wire; use points on opposite sides of a component or clearly distinct nodes."
		"resistance":return "Show a resistor in its circuit, or identify the actual resistor geometry with semantic_roles.resistor."
		"series":return "Use diagram.command.circuit with one source branch and one load branch containing two or more series resistor parts; no bypass."
		"parallel":return "Use diagram.command.circuit with at least two separate resistor load branches sharing both named terminals."
		"sine":return "Show a smooth animation graph with sin(...) and labeled axes."
		"rms":return "Show a waveform, zero signed average (0 A), squares (²) and square root (√), with at least four progressive narration beats."
	return ""

static func validate_education(document: Dictionary,stage: Dictionary,item: Dictionary) -> Dictionary:
	var errors: Array[String]=[]
	if not document.get("ok",false):errors.append_array(document.get("errors",["Presentation is structurally invalid."]))
	if int(document.get("presentation_version",0))<2 or document.get("beats",[]).is_empty():errors.append("Instruction needs coordinated narration beats and visual references.")
	var families: Array[String]=[]
	for fact in selected_facts(stage,item):
		var kind:=education_family(fact)
		if not kind.is_empty() and kind not in families:families.append(kind)
	var elements: Array=document.get("elements",[])
	var source:=""
	var diagrams: Array=[]
	var scenes: Array=[]
	for element: Dictionary in elements:
		if element.kind=="diagram":diagrams.append(element.get("command",{}))
		elif element.kind=="animation":scenes.append(element.scene)
		if element.kind in ["equation","text"]:
			var authored: Array=document.get("accepted",[]).filter(func(raw):return raw.get("id","")==element.id)
			# Layout wrapping can split a product or fraction across display lines.
			# Validate the unchanged authored expression, not artificial line breaks.
			var exact_text:=str(authored[0].get("text",element.text)) if not authored.is_empty() else str(element.text)
			source+=" "+exact_text
			if not numeric_equations_agree(exact_text):errors.append("Incorrect numerical equality in "+str(element.id))
			if not SemanticReview.equation_units(exact_text,families.any(func(kind):return kind in ["current","ampere","voltage","resistance","series","parallel","sine","rms"])):errors.append("Electrical variable and its displayed unit disagree in "+str(element.id))
	errors.append_array(SemanticReview.graph_claims(document))
	errors.append_array(SemanticReview.source_graphs(document,selected_facts(stage,item)))
	errors.append_array(SemanticReview.visible_artwork(document))
	var objects: Dictionary={}
	for scene: Dictionary in scenes:
		for object: Dictionary in scene.get("objects",[]):
			objects[str(object.id)]=object
			# Equations embedded in the arbitrary scene are just as visible as
			# top-level slide elements, and must satisfy the same checks.
			var visible_texts: Array[String]=[]
			if object.get("type","") in ["text","equation"]:visible_texts.append(str(object.get("text","")))
			elif object.get("type","")=="table":
				for row: Array in object.get("cells",[]):
					for cell: String in row:visible_texts.append(cell)
					# Also check expressions deliberately split across cells.
					if "=" in row:visible_texts.append(" ".join(row))
			for exact_text: String in visible_texts:
				source+=" "+exact_text
				if not numeric_equations_agree(exact_text):errors.append("Incorrect numerical equality in scene object "+str(object.id))
				if not SemanticReview.equation_units(exact_text,families.any(func(kind):return kind in ["current","ampere","voltage","resistance","series","parallel","sine","rms"])):errors.append("Electrical variable and its displayed unit disagree in scene object "+str(object.id))
	# Authors may use their own IDs. Explicit roles resolve to existing typed
	# geometry, so an arbitrary label cannot impersonate a wire or a graph.
	var roles: Variant=document.get("semantic_roles",{})
	if not roles is Dictionary:errors.append("Semantic roles must reference declared objects.")
	else:
		for role in roles:
			var reference:=str(roles[role])
			var resolved: Dictionary=document.get("references",{}).get(reference,{})
			if resolved.is_empty():errors.append("Unknown semantic role reference: "+reference);continue
			var element: Dictionary={}
			for candidate in elements:
				if candidate.id==resolved.element_id:element=candidate;break
			if element.get("kind","")=="animation":
				for object in element.scene.objects:
					if object.id==resolved.get("object_id",""):objects[str(role)]=object
	for scene in scenes:
		for object in scene.objects:
			if object.type!="graph":continue
			var x_label:=str(object.get("x_label",""))
			var y_label:=str(object.get("y_label",""))
			if x_label.is_empty() or y_label.is_empty():errors.append("Graphs need readable quantity and axis labels.")
			var lower:=y_label.to_lower()
			if ("current" in lower and "(v)" in lower) or ("voltage" in lower and "(a)" in lower):errors.append("Graph quantity and unit disagree: "+y_label)
	for claim in document.get("claims",[]):
		if not claim is Dictionary or not claim.get("expression") is String or not (claim.get("value") is float or claim.get("value") is int):errors.append("Invalid numeric teaching claim.");continue
		var actual: Variant=_numeric_value(claim.expression)
		if actual==null or not is_equal_approx(float(actual),float(claim.value)):errors.append("Formula and stated numerical value disagree.")
		if not claim.get("refs") is Array or claim.refs.is_empty() or claim.refs.any(func(reference):return not document.get("references",{}).has(str(reference))):errors.append("A numeric teaching claim needs actual visible references.")
	for beat in document.get("beats",[]):
		var narration:=str(beat.get("narration","")).to_lower()
		var points_at_art: bool=["this wire","marked counting","this resistor","these branches","the graph","this sine wave"].any(func(term):return term in narration)
		if points_at_art and not beat.get("focus_ids",[]).any(func(reference):return document.get("references",{}).get(str(reference),{}).get("kind","") not in ["","text","equation","variable"]):errors.append("Narration points at a physical illustration but focuses only on text.")
	for kind in families:
		match kind:
			"current","ampere":
				var wire: bool=objects.has("wire") and objects.wire.type in ["path","line","rectangle","polygon"]
				var counting: bool=objects.has("counting_point") and objects.counting_point.type=="line"
				var motion: bool=objects.values().any(func(object):return object.get("type","")=="particles" or object.has("follow") or not object.get("bindings",{}).is_empty() or not object.get("tracks",{}).is_empty())
				if not wire or not counting or not motion:errors.append("Charge-flow teaching needs a wire, marked counting section, and moving charge.")
				if kind=="ampere" and (not ("ΔQ" in source or "Q /" in source) or not "C/s" in source):errors.append("Amperes need the visible charge/time relationship and unit meaning.")
			"voltage":
				if not (objects.has("point_a") and objects.has("point_b")) and not diagrams.any(func(command):return command.get("lesson_diagram","")=="voltage_reference" or command.has("circuit")):errors.append("Voltage needs two identifiable reference points.")
			"resistance":
				if not objects.has("resistor") and not diagrams.any(func(command):return command.has("circuit")):errors.append("Resistance needs a resistor in its circuit, not three text boxes.")
			"parallel","series":
				if not diagrams.any(func(command):return _topology_supports(command,kind)):
					var shape:="a source branch and one load branch containing at least two resistor parts in series; no bypass branch" if kind=="series" else "a source branch and at least two separate resistor load branches sharing both named terminals"
					errors.append("Circuit topology needs an actual "+kind+" circuit: use diagram.command.circuit with "+shape+".")
			"node":
				var circuit: bool=diagrams.any(func(command):return command.has("circuit") or command.get("lesson_diagram","")=="parallel")
				var conductor: bool=objects.has("wire") and objects.wire.type in ["path","line","polygon"]
				var point_ids: Dictionary={}
				for object: Dictionary in objects.values():
					if object.get("type","") in ["circle","ellipse","point"]:point_ids[str(object.id)]=true
				if not circuit and (not conductor or point_ids.size()<2):errors.append("An electrical node needs a conducting path with identifiable points, or an actual circuit showing shared nodes. Use semantic_roles.wire = e.g. node_scene.wire for a path/line/polygon and two distinct circle/ellipse/point markers. Do not substitute text labels for geometry.")
			"sine":
				if not scenes.any(func(scene):return scene.objects.any(func(object):return object.get("type","")=="graph" and "sin(" in str(object.get("function","")))):errors.append("Sinusoidal AC needs a smooth mathematical sine waveform and readable axes.")
			"rms":
				if not scenes.any(func(scene):return scene.objects.any(func(object):return object.get("type","")=="graph")) and not diagrams.any(func(command):return command.has("graph")):errors.append("RMS requires a waveform, not only definitions.")
				if not "²" in source or not "√" in source or not "0 A" in source:errors.append("RMS needs the signed average, squares, and square-root calculation.")
				if document.get("beats",[]).size()<4:errors.append("RMS calculation must be explained in understandable steps.")
			"capacitor","inductor","phase","complex","quadratic","linear","trigonometry","voltmeter","ammeter":
				if diagrams.is_empty() and scenes.is_empty():errors.append("This concept needs an explanatory illustration: "+kind)
	if selected_facts(stage,item).any(func(fact):return fact.get("kind","")=="example") and item.get("method","") not in ["independent_reading","independent_example"]:
		var reasoning: Array=document.get("beats",[]).filter(func(beat):return not str(beat.get("narration","")).begins_with("First identify the given information and what this example asks us to find."))
		if reasoning.size()<2:errors.append("A problem-title preface followed only by the supplied answer is not a worked explanation.")
	if item.get("method","") in ["work_example","derive_formula"]:
		var worked: Array=elements.filter(func(element):return element.kind=="equation")
		var reveals: Array=[]
		for beat: Dictionary in document.get("beats",[]):
			if worked.any(func(element):return element.id in beat.get("reveal_ids",[])):reveals.append(beat.id)
		var calculation: bool=item.get("method","")=="work_example" and RegEx.create_from_string("[0-9]\\s*[+*/−-]\\s*[0-9]|[=]\\s*[0-9]").search(source)!=null
		var progressive: bool=worked.size()>=2 and reveals.size()>=2
		if calculation and stage.get("generated_presentation",false) and not progressive:
			progressive=_worked_visual_then_equation(document)
		if calculation and not progressive:errors.append("Worked teaching must reveal reasoning and calculation steps, not only a final answer.")
		elif document.get("beats",[]).size()<2:errors.append("A worked explanation needs a problem and a separate reasoning step.")
	return {"ok":errors.is_empty(),"errors":errors,"families":families,"structural":document.get("ok",false),"checked_beats":document.get("beats",[]).size(),"kind":"deterministic_educational_review"}

## The input representation (table, graph, circuit or geometric model)
## must be newly revealed and explicitly focused in an earlier spoken beat.
## A later beat must reveal and focus a real equation. Never count a title
## or text heading, or an image shown at the same time as a final answer.
static func _worked_visual_then_equation(document: Dictionary) -> bool:
	var kinds: Dictionary={}
	for element: Dictionary in document.get("elements",[]):kinds[str(element.id)]=str(element.kind)
	var setup_seen: bool=false
	var references: Dictionary=document.get("references",{})
	for beat: Dictionary in document.get("beats",[]):
		var focused_visual: bool=false
		var focused_equation: bool=false
		for target in beat.get("focus_ids",[]):
			var reference: Dictionary=references.get(str(target),{})
			var id: String=str(reference.get("element_id",""))
			if id not in beat.get("reveal_ids",[]):continue
			var kind: String=str(kinds.get(id,""))
			if kind=="equation":focused_equation=true
			elif kind in ["diagram","animation"] and reference.get("kind","") not in ["","text","equation","variable"]:
				focused_visual=true
		if setup_seen and focused_equation:return true
		if focused_visual and str(beat.get("narration","")).length()>=20 and not str(beat.get("narration","")).begins_with("First identify the given information and what this example asks us to find."):setup_seen=true
	return false

static func _topology_supports(command: Dictionary,kind: String) -> bool:
	if not command.has("circuit") and command.get("lesson_diagram","")==kind:return true
	var circuit: Dictionary=command.get("circuit",{})
	var branches: Array=circuit.get("branches",[])
	var loads: Array=branches.filter(func(branch):return not branch.get("parts",[]).any(func(part):return part.get("kind","") in ["battery","source"]))
	if kind=="parallel":return loads.size()>=2 and loads.all(func(branch):return branch.get("parts",[]).any(func(part):return part.get("kind","")=="resistor"))
	# The declared branches all span the same rails. A second load branch or
	# an empty wire branch is a bypass, even if one branch has two resistors.
	return loads.size()==1 and loads[0].get("parts",[]).filter(func(part):return part.get("kind","")=="resistor").size()>=2

static func _numeric_value(raw: String) -> Variant:
	return MathSupport.number(raw)

static func numeric_equations_agree(text: String) -> bool:
	for line in text.split("\n"):
		var previous: Variant=null
		var previous_unit:=""
		var previous_rounding:=0.
		for piece in line.split("="):
			var number: Variant=_numeric_value(piece)
			var rounding:=MathSupport.rounding_error(piece)
			if number!=null and previous!=null and absf(float(number)-float(previous))>maxf(.00001*maxf(1.,absf(float(number))),maxf(rounding,previous_rounding)):return false
			var unit:=RegEx.create_from_string("\\s+[mkµ]?(A|V|C|s|J|Ω|W)(²)?[.]?$").search(piece.strip_edges())
			var name: String=unit.get_string(1)+unit.get_string(2) if unit!=null else ""
			if number!=null and previous!=null and not name.is_empty() and not previous_unit.is_empty() and name!=previous_unit:return false
			previous=number
			previous_unit=name
			previous_rounding=rounding
	return true

static func legacy_beats(spec: Variant,narration: String) -> Variant:
	if not spec is Dictionary or not spec.has("elements") or spec.has("beats"):return spec
	var result: Dictionary=spec.duplicate(true)
	var parts:=Speech.sentence_parts(narration)
	var focus: Array=result.get("focus_ids",[])
	if focus.size()!=parts.size():return result
	var beats: Array=[]
	var reveal: Array=result.elements.map(func(element):return str(element.id))
	for index in parts.size():beats.append({"id":"beat-"+str(index),"narration":parts[index],"focus_ids":[focus[index]],"reveal_ids":reveal if index==0 else [],"inspection_ms":450})
	result.beats=beats
	return result

static func generic_spec(stage: Dictionary,item: Dictionary,facts: Array[Dictionary],diagram: String) -> Dictionary:
	var title:=str(facts[0].get("title",stage.get("title","Key idea"))) if not facts.is_empty() else str(stage.get("title","Key idea"))
	if title.length()>90:title=str(stage.get("title","Key idea"))
	var narration:=" ".join(facts.map(func(fact):return Content.simple_language(str(fact.get("text","")))))
	if narration.is_empty():narration=Content.simple_language(str(item.get("narration","")))
	if item.get("method","") in ["independent_reading","independent_example"]:narration=str(item.get("material",narration))+" "+str(item.get("task",""))
	var worked:=worked_spec(stage,item,facts,diagram)
	if not worked.is_empty():return worked
	var visual: Dictionary=Content.generic_visual(facts[0] if not facts.is_empty() else {},diagram)
	var elements: Array=[]
	var beats: Array=[]
	if not visual.is_empty():visual.persistent=true;elements.append(visual)
	var parts:=Speech.sentence_parts(narration)
	if item.get("method","") in ["work_example","derive_formula"] and parts.size()<2:parts.push_front("Use the shown information to work through "+title.to_lower()+".")
	for index in parts.size():
		var id:="step-"+str(index)
		var text:=parts[index]
		var equation:=MathSupport.formula(text)
		var cue:=MathSupport.board_cues(text,equation)
		var kind:="equation" if not equation.is_empty() else "text"
		elements.append({"id":id,"kind":kind,"text":equation if not equation.is_empty() else cue,"stage":index})
		var focus: Array=[id]
		var reveal: Array=[id]
		if not equation.is_empty() and not cue.is_empty():
			var note:=id+"-meaning"
			elements.append({"id":note,"kind":"text","text":cue,"stage":index});focus.append(note);reveal.append(note)
		if not visual.is_empty():
			focus.push_front(visual.id)
			if index==0:reveal.push_front(visual.id)
		beats.append({"id":"beat-"+str(index),"narration":text,"focus_ids":focus,"reveal_ids":reveal,"stage":index,"inspection_ms":650,"teacher_action":{"op":"point","target":focus[0]}})
	return {"title":title,"layout":"auto","elements":elements,"beats":beats,"concept_ids":item.get("concept_ids",[]),"prerequisites":stage.get("prerequisites",[]),"source_text":" ".join(facts.map(func(fact):return str(fact.get("text",""))))}

static func _source_steps(source: String) -> Array:
	# Split only complete source clauses, preserving coefficients, roots and
	# qualifications. Never guess where an equation starts inside prose.
	var clauses: Array[String]=[]
	var start:=0;var depth:=0
	for index in source.length():
		var character:=source[index]
		if character in "([{":depth+=1
		elif character in ")]}" :depth=maxi(0,depth-1)
		var boundary: bool=depth==0 and (character in ";\n" or (character in ",." and index+1<source.length() and source[index+1]==" "))
		if not boundary:continue
		var clause:=source.substr(start,index-start).strip_edges()
		if not clause.is_empty():clauses.append(clause)
		start=index+1
	var tail:=source.substr(start).strip_edges().trim_suffix(".")
	if not tail.is_empty():clauses.append(tail)
	var output: Array=[]
	for clause in clauses:
		var text:=clause
		if text.length()<8 and not output.is_empty():
			output.back().text+="; "+text
			output.back().narration=Content.simple_language(str(output.back().text))+"."
			continue
		var narration:=Content.simple_language(text)
		var last:=narration.get_slice(" ",narration.get_slice_count(" ")-1)
		if last.length()==1 and last.to_lower()!=last.to_upper():narration+=" as shown"
		if narration.length()<8:narration="The notation is "+narration
		output.append({"text":text,"narration":narration+"."})
	for step in output:
		var narration:=Content.simple_language(str(step.text)).replace("\n"," ").replace(". ","; ").trim_suffix(".").strip_edges()
		var last:=narration.get_slice(" ",narration.get_slice_count(" ")-1)
		if last.length()==1 and last.to_lower()!=last.to_upper():narration+=" as shown"
		if narration.length()<8:narration="The notation is "+narration
		step.narration=narration+"."
	return output

static func _closing_narration(source: String) -> String:
	# Some generated provider lessons repeat this exact pair for each rubric
	# result. Collapse repetitions without deleting any distinct source clause.
	var repeated:=RegEx.create_from_string("(?:Final verified result[.]\\s*Check the required form and original conditions[.]\\s*){2,}")
	return repeated.sub(source,"Final verified result. Check the required form and original conditions. ",true).strip_edges()

static func worked_spec(stage: Dictionary,item: Dictionary,facts: Array[Dictionary],diagram: String) -> Dictionary:
	if facts.size()!=1 or item.get("method","") in ["independent_reading","independent_example"]:return {}
	var fact: Dictionary=facts[0]
	if fact.get("kind","") not in ["formula","example"]:return {}
	var source:=str(fact.get("text",""))
	var title:=str(fact.get("title",stage.get("title","Worked example")))
	var steps: Array=MathConceptExamples.steps(source)
	if steps.is_empty():steps=GeneratedMathExamples.steps(source,fact.get("resources",{}))
	if steps.is_empty():steps=ElectricalExamples.steps(source)
	if steps.is_empty():steps=DigitalExamples.steps(source)
	if steps.is_empty():steps=WorkedExamples.steps(source)
	var given:=RegEx.create_from_string("([0-9.]+) V across ([0-9.]+)\\s*(k?Ω)").search(source)
	var shaft:=RegEx.create_from_string("([0-9.]+) N·m and ([0-9.]+) rpm").search(source)
	var ratio:=RegEx.create_from_string("a = ([0-9.]+), a ([0-9.]+) V primary").search(source)
	var reflected:=RegEx.create_from_string("a = ([0-9.]+), an? ([0-9.]+) Ω secondary").search(source)
	var flux:=RegEx.create_from_string("([0-9.]+) Wb.*?([0-9.]+) m²").search(source)
	if not steps.is_empty():
		var closing:={"text":source,"narration":Content.simple_language(_closing_narration(source)),"closing_source":true}
		var summary:=MathConceptExamples.closing_summary(source)
		if summary.is_empty():summary=GeneratedMathExamples.closing_summary(source)
		if summary.is_empty():summary=WorkedExamples.closing_summary(source)
		if not summary.is_empty():closing.display_equation=summary.equation;closing.display_meaning=summary.meaning
		steps.append(closing)
	elif given!=null:
		var volts:=float(given.get_string(1));var resistance:=float(given.get_string(2))*(1000. if given.get_string(3)=="kΩ" else 1.)
		if resistance<=0.:return {}
		var current:=volts/resistance
		steps=[{"text":"V = %s V\nR = %s Ω\nFind current I"%[str(volts),str(resistance)],"narration":"First identify the given voltage and resistance, and convert the resistance to ohms."},{"text":"I = V / R","narration":"For this ohmic resistor, current equals voltage divided by resistance."},{"text":"I = %s / %s\n= %s A"%[str(volts),str(resistance),str(current)],"narration":"Substitute the values and divide to get the current in amperes."}]
		if "P =" in source or "power" in source.to_lower():steps.append({"text":"P = V × I\n= %s × %s\n= %s W"%[str(volts),str(current),str(volts*current)],"narration":"Multiply the voltage by that current to find resistor power in watts."})
		steps.append({"text":source,"narration":Content.simple_language(source),"closing_source":true})
	elif shaft!=null:
		var torque:=float(shaft.get_string(1));var rpm:=float(shaft.get_string(2));var angular:=rpm*TAU/60.
		steps=[{"text":"Torque = %s N·m\nSpeed = %s rpm"%[str(torque),str(rpm)],"narration":"Identify the torque and rotational speed; revolutions per minute need converting before we calculate power."},{"text":"ω = rpm × 2π / 60\n= %s × 2π / 60\n≈ %.3f rad/s"%[str(rpm),angular],"narration":"Each revolution is two pi radians, and each minute is sixty seconds."},{"text":"P = torque × ω\n≈ %s × %.3f\n≈ %.0f W"%[str(torque),angular,torque*angular],"narration":"Multiply torque by angular speed to get shaft power in watts."},{"text":source,"narration":Content.simple_language(source)}]
	elif ratio!=null:
		var turns:=float(ratio.get_string(1));var primary:=float(ratio.get_string(2))
		if turns<=0.:return {}
		steps=[{"text":"a = Np / Ns = Vp / Vs\nVp = %s V; a = %s"%[str(primary),str(turns)],"narration":"Identify the ideal turns ratio and the primary voltage."},{"text":"Vs = Vp / a\n= %s / %s\n= %s V"%[str(primary),str(turns),str(primary/turns)],"narration":"Divide the primary voltage by the turns ratio to find the secondary voltage."}]
		var secondary:=RegEx.create_from_string("([0-9.]+) A secondary").search(source)
		if secondary!=null:
			var current:=float(secondary.get_string(1))
			steps.append({"text":"Ip = Is / a\n= %s / %s\n= %s A"%[str(current),str(turns),str(current/turns)],"narration":"The ideal transformer transfers the same power, so divide secondary current by the turns ratio to get primary current."})
		steps.append({"text":source,"narration":Content.simple_language(source),"closing_source":true})
	elif reflected!=null:
		var turns:=float(reflected.get_string(1));var resistance:=float(reflected.get_string(2))
		steps=[{"text":"a = %s\nSecondary load = %s Ω"%[str(turns),str(resistance)],"narration":"Start with the turns ratio and the load on the secondary side."},{"text":"Rp = a² × Rs\n= %s² × %s\n= %s Ω"%[str(turns),str(resistance),str(turns*turns*resistance)],"narration":"The primary sees the secondary resistance multiplied by the square of the ideal turns ratio."},{"text":source,"narration":Content.simple_language(source)}]
	elif flux!=null:
		var amount:=float(flux.get_string(1));var area:=float(flux.get_string(2))
		if area<=0.:return {}
		steps=[{"text":"Flux Φ = %s Wb\nPerpendicular area A = %s m²"%[str(amount),str(area)],"narration":"Identify the magnetic flux and the area perpendicular to it."},{"text":"B = Φ / A\n= %s / %s\n= %s T"%[str(amount),str(area),str(amount/area)],"narration":"For this uniform field, divide flux by perpendicular area to find flux density in teslas."},{"text":source,"narration":Content.simple_language(source)}]
	elif fact.get("kind","")=="formula" and ("V = IR" in source or "I = V/R" in source or "V=IR" in source):
		steps=[{"text":"R = V / I","narration":"Resistance is the voltage across an ohmic component divided by its current."},{"text":"R × I = (V / I) × I\nRI = V","narration":"Multiply both sides by the same current so the division by current cancels."},{"text":"V = IR\nI = V / R","narration":"That gives voltage equals current times resistance, and dividing by nonzero resistance gives the current formula."},{"text":source,"narration":Content.simple_language(source)}]
	else:
		steps=_source_steps(source)
		if fact.get("kind","")=="example" and steps.size()>0:
			for prerequisite: Dictionary in stage.get("trusted_facts",[]):
				if prerequisite.get("kind","")!="formula" or prerequisite.id not in fact.get("requires",[]):continue
				var formulas:=_source_steps(str(prerequisite.text))
				for formula: Dictionary in formulas:
					if "=" in str(formula.text) and str(formula.text).length()<220:
						steps.insert(mini(1,steps.size()),{"text":formula.text,"narration":"Use this relationship to connect the known values to the quantity we need."})
						break
				break
		if steps.size()==1:
			steps.push_front({"text":"Problem: "+title.replace("Applying ",""),"narration":"First identify the given information and what this example asks us to find."})
		while steps.size()>6:
			var final: Dictionary=steps.pop_back()
			steps.back().text+="\n"+str(final.text)
			steps.back().narration+=" "+str(final.narration)

	if steps.is_empty():return {}
	var visual:=Content.generic_visual(fact,diagram)
	if not visual.is_empty():visual.persistent=true
	var elements: Array=[]
	var beats: Array=[]
	# The final stage preserves the full authoritative qualifications. Its
	# narration may own several audio chunks, so keep total parts bounded.
	for index in steps.size():
		var entry: Dictionary=steps[index]
		var id:="working-"+str(index)
		var board_text:=str(entry.text)
		var equation:="\n".join(MathSupport.formulas(board_text))
		if entry.get("closing_source",false):
			var excerpts:=MathSupport.formulas(board_text)
			equation=excerpts[0] if not excerpts.is_empty() and excerpts[0].length()<=70 else ""
		var prose: bool=MathSupport.has_prose(board_text)
		var kind:="equation" if "=" in board_text and board_text.length()<240 and not prose else "text"
		if entry.has("display_equation"):
			equation=str(entry.display_equation);board_text=str(entry.display_meaning);kind="text"
		elif kind=="text":board_text=MathSupport.board_cues(board_text,equation,bool(entry.get("closing_source",false)))
		if board_text.is_empty():board_text=equation;kind="equation"
		elements.append({"id":id,"kind":kind,"text":board_text,"stage":index})
		var reveals: Array=[id];var focus: Array=[id]
		if kind=="text" and not equation.is_empty():
			var equation_id:=id+"-formula"
			elements.append({"id":equation_id,"kind":"equation","text":equation,"stage":index});reveals.append(equation_id);focus.append(equation_id)
		if not visual.is_empty():
			focus.push_front(visual.id)
			if index==0:visual.stage=0;elements.push_front(visual);reveals.push_front(visual.id)
		var line:=str(entry.narration).replace("\n"," ").replace(". ","; ").trim_suffix(".")
		# The speech sentence splitter must see a genuine boundary, not a
		# factorial followed by space or a one-letter unit abbreviation.
		line=RegEx.create_from_string("!\\s+").sub(line," factorial ",true)
		line=RegEx.create_from_string("\\bms\\b").sub(line,"milliseconds",true).replace("µs","microseconds")
		if (line.right(2).left(1)==" " and line.right(1).to_lower()!=line.right(1).to_upper()) or RegEx.create_from_string("[A-Za-z]\\.$").search(line)!=null:line+=" as shown"
		var physical:={"op":"point","target":focus[0]}
		if not entry.get("closing_source",false):
			if kind=="equation":physical={"op":"write","target":id}
			elif not equation.is_empty():physical={"op":"write","target":id+"-formula"}
		beats.append({"id":"work-"+str(index),"narration":line+".","focus_ids":focus,"reveal_ids":reveals,"stage":index,"inspection_ms":900,"teacher_action":physical})
	return {"title":title,"layout":"auto","elements":elements,"beats":beats,"concept_ids":item.get("concept_ids",[]),"source_text":source}

static func apply_beat(document: Dictionary,index: int) -> Dictionary:
	var beats: Array=document.get("beats",[])
	if index<0 or index>=beats.size():return document
	var result:=document.duplicate(false)
	var active_stage:=int(beats[index].get("stage",0))
	var visible: Array=[]
	for i in range(index+1):
		for id in beats[i].get("hide_ids",[]):visible.erase(id)
		for id in beats[i].get("reveal_ids",[]):
			if id in visible:continue
			if document.elements.any(func(element):return element.id==id and (int(element.get("stage",0))==active_stage or element.get("persistent",false))):visible.append(id)
	result.beat_index=index;result.active_stage=active_stage;result.visible_ids=visible
	result.highlight_ids=beats[index].get("focus_ids",[])
	result.highlight_id=str(result.highlight_ids[0]) if not result.highlight_ids.is_empty() else ""
	return result

static func focus_for(document: Dictionary,index: int) -> String:
	var mapping: Array=document.get("part_beats",[])
	if index<0 or index>=mapping.size():return ""
	var beat: Dictionary=document.beats[int(mapping[index])]
	return str(beat.focus_ids[0]) if not beat.get("focus_ids",[]).is_empty() else ""
