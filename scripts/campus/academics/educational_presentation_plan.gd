extends RefCounted
## Pure-data presentation timing and educational checks shared by preparation
## and delivery. Never depends on the board, faculty, or live scene tree.
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")

static func _references(block: Dictionary) -> Dictionary:
	var refs:={str(block.id):{"element_id":str(block.id),"rect":block.rect,"kind":str(block.kind)}}
	if block.kind=="animation":
		var cell: Rect2=block.rect
		var scale_value:=minf(cell.size.x/960.,cell.size.y/520.)
		var origin:=cell.get_center()-Vector2(960,520)*scale_value*.5
		for object: Dictionary in block.scene.objects:
			var rect:=Rect2(Vector2(float(object.get("x",0.)),float(object.get("y",0.))),Vector2(maxf(16.,float(object.get("width",36.))),maxf(24.,float(object.get("height",36.)))))
			if object.type in ["circle","ellipse"]:
				var radius:=float(object.get("radius",18.));rect=Rect2(rect.position-Vector2.ONE*radius,Vector2.ONE*radius*2.)
			if object.type in ["path","group"]:rect=Rect2(Vector2(40,95),Vector2(880,380))
			if object.type in ["text","equation"]:rect.position.y-=float(object.get("font",30.));rect.size.y=float(object.get("font",30.))+12.
			refs[str(block.id)+"."+str(object.id)]={"element_id":str(block.id),"object_id":str(object.id),"rect":Rect2(origin+rect.position*scale_value,rect.size*scale_value).intersection(cell),"kind":str(object.type)}
	for item in block.get("refs",[]):
		if not item is Dictionary or not item.get("id") is String or not item.get("rect") is Array or item.rect.size()!=4:continue
		var box: Array=item.rect
		if box.any(func(value):return not (value is int or value is float) or not is_finite(float(value))):continue
		var relative:=Rect2(float(box[0]),float(box[1]),float(box[2]),float(box[3]))
		if not Rect2(0,0,1,1).encloses(relative) or not relative.has_area():continue
		refs[str(block.id)+"."+str(item.id)]={"element_id":str(block.id),"rect":Rect2(block.rect.position+relative.position*block.rect.size,relative.size*block.rect.size),"kind":str(block.kind)}
	if block.kind=="equation":
		var font: Font=ThemeDB.fallback_font
		var words:=RegEx.create_from_string("[A-Za-zΔΩ]+")
		var row:=0
		for line in str(block.text).split("\n"):
			for match_value: RegExMatch in words.search_all(line):
				var token:=match_value.get_string()
				var x:=font.get_string_size(line.left(match_value.get_start()),HORIZONTAL_ALIGNMENT_LEFT,-1.,int(block.font_size)).x
				var width:=font.get_string_size(token,HORIZONTAL_ALIGNMENT_LEFT,-1.,int(block.font_size)).x
				refs[str(block.id)+"."+token]={"element_id":str(block.id),"rect":Rect2(block.rect.position+Vector2(12+x,10+row*float(block.line_height)),Vector2(width,float(block.line_height))),"kind":"variable"}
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
	if not value is Array or value.is_empty() or value.size()>6:
		errors.append("Use one to six reachable narration beats.");document.ok=false;document.errors=errors;return document
	var visible: Array=[]
	var previous_stage:=-1
	var cursor:=0
	for raw in value:
		if not raw is Dictionary:errors.append("Narration beat is not an object.");continue
		var beat: Dictionary=raw.duplicate(true)
		var id:=str(beat.get("id",""));var text:=str(beat.get("narration","")).replace("\r"," ").replace("\n"," ").strip_edges()
		var stage:=int(beat.get("stage",0))
		if id.is_empty() or ids.has(id) or text.length()<8 or text.length()>1800:errors.append("Invalid narration beat identity or length.");continue
		if stage<previous_stage:errors.append("Presentation stages cannot run backward.")
		if stage!=previous_stage:visible=visible.filter(func(target):return document.elements.any(func(element):return element.id==target and element.get("persistent",false)))
		previous_stage=stage
		var reveal: Variant=beat.get("reveal_ids",[])
		var focus: Variant=beat.get("focus_ids",[])
		if not reveal is Array or not focus is Array or focus.is_empty():errors.append("Every narration beat needs explicit visual references.");continue
		for target in reveal:
			if not refs.has(str(target)) or str(refs[target].element_id)!=str(target):errors.append("Unknown reveal element: "+str(target));continue
			if not document.elements.any(func(element):return element.id==target and (int(element.stage)==stage or element.persistent)):errors.append("A beat reveals an element from another stage: "+str(target));continue
			if target not in visible:visible.append(target)
		for target in focus:
			if not refs.has(str(target)):errors.append("Missing narration-referenced object: "+str(target))
			elif refs[target].element_id not in visible:errors.append("Narration refers to a hidden object: "+str(target))
		var commands: Variant=beat.get("animation_commands",[])
		if not commands is Array or commands.size()>8:errors.append("Invalid animation command sequence.")
		else:
			for instruction in commands:
				if not instruction is Dictionary or not instruction.get("command") is Dictionary or not simulators.has(str(instruction.get("target",""))):errors.append("Animation command has no declared target.");continue
				if not simulators[instruction.target].command(instruction.command):errors.append("Invalid animation command on "+str(instruction.target))
		var teacher: Variant=beat.get("teacher_action",{})
		if not teacher is Dictionary or (not teacher.is_empty() and (teacher.get("op","") not in ["point","write","circle","underline","connect","erase_annotation"] or not refs.has(str(teacher.get("target",""))))):errors.append("Invalid teacher action reference.")
		beat.id=id;beat.narration=text;beat.stage=stage;beat.inspection_ms=clampi(int(beat.get("inspection_ms",450)),0,3500)
		beat.reveal_ids=reveal;beat.focus_ids=focus;beat.animation_commands=commands
		ids[id]=true;starts.append(cursor);texts.append(text);cursor+=text.length()+1;beats.append(beat)
	var narration:=" ".join(texts)
	var mapping: Array[int]=[]
	var offset:=0
	for part in Speech.sentence_parts(narration):
		var start:=narration.find(part,offset)
		var end:=start+part.length()
		var owner:=0
		for i in starts.size():
			if starts[i]<=start:owner=i
			elif starts[i]<end:errors.append("A speech chunk crosses a beat boundary; shorten or split this minisegment.")
		mapping.append(owner);offset=end
	for i in beats.size():
		if i not in mapping:errors.append("Narration beat has no delivered speech chunk: "+str(beats[i].id))
	document.merge({"presentation_version":2,"beats":beats,"narration":narration,"part_beats":mapping,"initial_visible_ids":beats[0].get("reveal_ids",[]) if not beats.is_empty() else [],"beat_index":-1,"active_stage":0,"errors":errors},true)
	document.ok=bool(document.get("ok",false)) and errors.is_empty()
	return document

static func selected_facts(stage: Dictionary,item: Dictionary) -> Array[Dictionary]:
	var facts: Array[Dictionary]=[]
	for fact: Dictionary in stage.get("trusted_facts",[]):
		if str(fact.get("id","")) in item.get("concept_ids",[]):facts.append(fact)
	return facts

static func validate_education(document: Dictionary,stage: Dictionary,item: Dictionary) -> Dictionary:
	var errors: Array[String]=[]
	if not document.get("ok",false):errors.append_array(document.get("errors",["Presentation is structurally invalid."]))
	if int(document.get("presentation_version",0))<2 or document.get("beats",[]).is_empty():errors.append("Instruction needs coordinated narration beats and visual references.")
	var families: Array[String]=[]
	for fact in selected_facts(stage,item):
		var kind:=Content.family(str(fact.get("title",fact.get("focus",""))))
		if not kind.is_empty() and kind not in families:families.append(kind)
	var elements: Array=document.get("elements",[])
	var source:=""
	var diagrams: Array=[]
	var scenes: Array=[]
	for element: Dictionary in elements:
		if element.kind=="diagram":diagrams.append(element.get("command",{}))
		elif element.kind=="animation":scenes.append(element.scene)
		if element.kind in ["equation","text"]:
			source+=" "+str(element.text)
			if not numeric_equations_agree(str(element.text)):errors.append("Incorrect numerical equality in "+str(element.id))
	var objects: Dictionary={}
	for scene: Dictionary in scenes:
		for object: Dictionary in scene.get("objects",[]):objects[str(object.id)]=object
	for kind in families:
		match kind:
			"current","ampere":
				var wire: bool=objects.has("wire") and objects.wire.type in ["path","line"]
				var counting: bool=objects.has("counting_point") and objects.counting_point.type=="line"
				var motion: bool=objects.values().any(func(object):return object.get("type","")=="particles" or not object.get("bindings",{}).is_empty() or not object.get("tracks",{}).is_empty())
				if not wire or not counting or not motion:errors.append("Charge-flow teaching needs a wire, marked counting section, and moving charge.")
				if kind=="ampere" and (not ("ΔQ" in source or "Q /" in source) or not "C/s" in source):errors.append("Amperes need the visible charge/time relationship and unit meaning.")
			"voltage":
				if not (objects.has("point_a") and objects.has("point_b")) and not diagrams.any(func(command):return command.get("lesson_diagram","")=="voltage_reference" or command.has("circuit")):errors.append("Voltage needs two identifiable reference points.")
			"resistance":
				if not objects.has("resistor") and not diagrams.any(func(command):return command.has("circuit")):errors.append("Resistance needs a resistor in its circuit, not three text boxes.")
			"parallel","series":
				if not diagrams.any(func(command):return _topology_supports(command,kind)):errors.append("Circuit topology needs an actual "+kind+" circuit with identifiable shared nodes.")
			"sine":
				if not scenes.any(func(scene):return scene.objects.any(func(object):return object.get("type","")=="graph" and "sin(" in str(object.get("function","")))):errors.append("Sinusoidal AC needs a smooth mathematical sine waveform and readable axes.")
			"rms":
				if not scenes.any(func(scene):return scene.objects.any(func(object):return object.get("type","")=="graph")) and not diagrams.any(func(command):return command.has("graph")):errors.append("RMS requires a waveform, not only definitions.")
				if not "²" in source or not "√" in source or not "0 A" in source:errors.append("RMS needs the signed average, squares, and square-root calculation.")
				if document.get("beats",[]).size()<4:errors.append("RMS calculation must be explained in understandable steps.")
			"capacitor","inductor","phase","complex","quadratic","linear","trigonometry","voltmeter","ammeter":
				if diagrams.is_empty() and scenes.is_empty():errors.append("This concept needs an explanatory illustration: "+kind)
	if item.get("method","") in ["work_example","derive_formula"]:
		var worked: Array=elements.filter(func(element):return element.kind=="equation")
		var reveals: Array=[]
		for beat: Dictionary in document.get("beats",[]):
			if worked.any(func(element):return element.id in beat.get("reveal_ids",[])):reveals.append(beat.id)
		var calculation: bool=RegEx.create_from_string("[0-9]\\s*[+*/−-]\\s*[0-9]|[=]\\s*[0-9]").search(source)!=null
		if calculation and (worked.size()<2 or reveals.size()<2):errors.append("Worked teaching must reveal reasoning and calculation steps, not only a final answer.")
		elif document.get("beats",[]).size()<2:errors.append("A worked explanation needs a problem and a separate reasoning step.")
	return {"ok":errors.is_empty(),"errors":errors,"families":families,"structural":document.get("ok",false),"checked_beats":document.get("beats",[]).size(),"kind":"deterministic_educational_review"}

static func _topology_supports(command: Dictionary,kind: String) -> bool:
	if command.get("lesson_diagram","")==kind:return true
	var circuit: Dictionary=command.get("circuit",{})
	var branches: Array=circuit.get("branches",[])
	if kind=="parallel":return branches.filter(func(branch):return branch.get("parts",[]).any(func(part):return part.get("kind","")=="resistor")).size()>=2
	return branches.any(func(branch):return branch.get("parts",[]).filter(func(part):return part.get("kind","")=="resistor").size()>=2)

static func _numeric_value(raw: String) -> Variant:
	var text:=raw.strip_edges().replace("−","-").replace("×","*").replace("÷","/").replace("²","^2").replace("³","^3")
	var unit:=RegEx.create_from_string("\\s+([mkµ]?)(A|V|C|s|J|Ω|W|ohms|amps)(\\^2)?[.]?$").search(text)
	var factor:=1.
	if unit!=null:
		factor={"m":.001,"k":1000.,"µ":.000001}.get(unit.get_string(1),1.)
		if not unit.get_string(3).is_empty():factor*=factor
		text=text.left(unit.get_start())
	if RegEx.create_from_string("^[0-9 .+*/()^\\-]+$").search(text)==null:return null
	text=RegEx.create_from_string("([0-9.]+|\\([^()]+\\))\\^([23])").sub(text,"pow($1,$2)",true)
	# Expression follows GDScript integer-division rules; educational numeric
	# equalities use real arithmetic, including small currents such as 12/15000.
	text=RegEx.create_from_string("(?<![A-Za-z0-9_.])([0-9]+)(?![A-Za-z0-9_.])").sub(text,"$1.0",true)
	var expression:=Expression.new()
	if expression.parse(text)!=OK:return null
	var value: Variant=expression.execute([],null,false)
	return float(value)*factor if not expression.has_execute_failed() and (value is int or value is float) and is_finite(float(value)) else null

static func numeric_equations_agree(text: String) -> bool:
	for line in text.split("\n"):
		var previous: Variant=null
		for piece in line.split("="):
			var number: Variant=_numeric_value(piece)
			if number!=null and previous!=null and absf(float(number)-float(previous))>.00001*maxf(1.,absf(float(number))):return false
			previous=number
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
		var kind:="equation" if "=" in text and text.length()<180 else "text"
		elements.append({"id":id,"kind":kind,"text":text,"stage":index})
		var focus: Array=[id]
		var reveal: Array=[id]
		if not visual.is_empty():
			focus.push_front(visual.id)
			if index==0:reveal.push_front(visual.id)
		beats.append({"id":"beat-"+str(index),"narration":text,"focus_ids":focus,"reveal_ids":reveal,"stage":index,"inspection_ms":650,"teacher_action":{"op":"point","target":focus[0]}})
	return {"title":title,"layout":"auto","elements":elements,"beats":beats,"concept_ids":item.get("concept_ids",[]),"prerequisites":stage.get("prerequisites",[]),"source_text":" ".join(facts.map(func(fact):return str(fact.get("text",""))))}

static func worked_spec(stage: Dictionary,item: Dictionary,facts: Array[Dictionary],diagram: String) -> Dictionary:
	if facts.size()!=1 or item.get("method","") in ["independent_reading","independent_example"]:return {}
	var fact: Dictionary=facts[0]
	if fact.get("kind","") not in ["formula","example"]:return {}
	var source:=str(fact.get("text",""))
	var title:=str(fact.get("title",stage.get("title","Worked example")))
	var steps: Array=[]
	var given:=RegEx.create_from_string("([0-9.]+) V across ([0-9.]+)\\s*(k?Ω)").search(source)
	if given!=null:
		var volts:=float(given.get_string(1));var resistance:=float(given.get_string(2))*(1000. if given.get_string(3)=="kΩ" else 1.)
		if resistance<=0.:return {}
		var current:=volts/resistance
		steps=[{"text":"V = %s V\nR = %s Ω\nFind current I"%[str(volts),str(resistance)],"narration":"First identify the given voltage and resistance, and convert the resistance to ohms."},{"text":"I = V / R","narration":"For this ohmic resistor, current equals voltage divided by resistance."},{"text":"I = %s / %s\n= %s A"%[str(volts),str(resistance),str(current)],"narration":"Substitute the values and divide to get the current in amperes."}]
		if "P =" in source or "power" in source.to_lower():steps.append({"text":"P = V × I\n= %s × %s\n= %s W"%[str(volts),str(current),str(volts*current)],"narration":"Multiply the voltage by that current to find resistor power in watts."})
		steps.append({"text":source,"narration":Content.simple_language(source)})
	elif fact.get("kind","")=="formula" and ("V = IR" in source or "I = V/R" in source or "V=IR" in source):
		steps=[{"text":"R = V / I","narration":"Resistance is the voltage across an ohmic component divided by its current."},{"text":"R × I = (V / I) × I\nRI = V","narration":"Multiply both sides by the same current so the division by current cancels."},{"text":"V = IR\nI = V / R","narration":"That gives voltage equals current times resistance, and dividing by nonzero resistance gives the current formula."},{"text":source,"narration":Content.simple_language(source)}]
	else:
		# Retain each equality in a source's calculation chain as a separate
		# visible step, rather than revealing a solved chain immediately.
		var chains:=RegEx.create_from_string("([A-Za-z][A-Za-z0-9_]*|[0-9.]+)\\s*=\\s*([^.;\\n]+=[^.;\\n]+)").search_all(source)
		for chain: RegExMatch in chains:
			var pieces:=chain.get_string().split("=",false)
			if pieces.size()<3:continue
			for index in range(1,mini(pieces.size(),4)):
				steps.append({"text":pieces[0].strip_edges()+" = "+pieces[index].strip_edges(),"narration":"Start with the stated relationship and values." if index==1 else "Carry out the next operation, keeping the same quantity and checking its units."})
			break
		if steps.size()>=2:steps.append({"text":source,"narration":Content.simple_language(source)})
	if steps.is_empty():return {}
	var visual:=Content.generic_visual(fact,diagram)
	var elements: Array=[]
	var beats: Array=[]
	# The final stage preserves the full authoritative qualifications. Its
	# narration may own several audio chunks, so keep total parts bounded.
	for index in steps.size():
		var entry: Dictionary=steps[index]
		var id:="working-"+str(index)
		var kind:="equation" if index<steps.size()-1 else "text"
		elements.append({"id":id,"kind":kind,"text":entry.text,"stage":index})
		var reveals: Array=[id];var focus: Array=[id]
		if index==0 and not visual.is_empty():
			visual.stage=0;elements.push_front(visual);reveals.push_front(visual.id);focus.push_front(visual.id)
		beats.append({"id":"work-"+str(index),"narration":entry.narration,"focus_ids":focus,"reveal_ids":reveals,"stage":index,"inspection_ms":900,"teacher_action":{"op":"write","target":id}})
	return {"title":title,"layout":"auto","elements":elements,"beats":beats,"concept_ids":item.get("concept_ids",[]),"source_text":source}

static func apply_beat(document: Dictionary,index: int) -> Dictionary:
	var beats: Array=document.get("beats",[])
	if index<0 or index>=beats.size():return document
	var result:=document.duplicate(false)
	var active_stage:=int(beats[index].get("stage",0))
	var visible: Array=[]
	for i in range(index+1):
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
