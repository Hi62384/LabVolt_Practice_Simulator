extends RefCounted
## Compile an immutable slide independently of live ink and physical reach.
const Commands=preload("res://scripts/campus/academics/board_commands.gd")
const EquationLayout=preload("res://scripts/campus/academics/educational_equation_layout.gd")
const Layout=preload("res://scripts/campus/academics/board_layout.gd")
const AnimationDocument=preload("res://scripts/procedural_animation/document.gd")
const PresentationLayout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const Presentation=preload("res://scripts/campus/academics/educational_presentation_plan.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const SpeechMath=preload("res://scripts/campus/academics/speech_math.gd")
const Generation=preload("res://scripts/campus/academics/presentation_generation.gd")
const SemanticVisuals=preload("res://scripts/campus/academics/semantic_visual_authoring.gd")
const CONTENT:=Rect2(42,145,1516,520)
const TITLE:=Rect2(42,20,1516,112)
const MAX_ELEMENTS:=4
const MAX_BEATS:=40 # Engine-expanded short clauses; provider semantic source stays at twelve.
const BEAT_INTENTS:=["introduce","name_parts","static_relationship","process","comparison","inspect","continuous","transform","result"]
const BEAT_TRANSITIONS:=["reset_replay","freeze_inspect","viewpoint","zoom","comparison","crossfade","return_state"]

static func _text(value: String,area: Rect2,font_size: int) -> Dictionary:
	var font: Font=ThemeDB.fallback_font
	var height:=ceilf(font.get_height(font_size))+7.
	var capacity:=floori((area.size.y-20.)/height)
	if capacity<1 or value.strip_edges().is_empty():return {}
	var pages:=Layout.text_pages(value,font,font_size,area.size.x-24.,capacity)
	if pages.size()!=1:return {}
	var actual_height:=minf(area.size.y,height*pages[0].split("\n").size()+20.)
	return {"text":pages[0],"rect":Rect2(area.position,Vector2(area.size.x,actual_height)),"font_size":font_size,"line_height":height}

static func _regions(count: int,layout: String) -> Array[Rect2]:
	var regions: Array[Rect2]=[]
	var gap:=28.
	if count==1:
		regions.append(CONTENT)
		return regions
	if layout=="stacked":
		var height:=(CONTENT.size.y-gap*float(count-1))/float(count)
		for i in count:regions.append(Rect2(CONTENT.position+Vector2(0.,(height+gap)*i),Vector2(CONTENT.size.x,height)))
	elif layout=="diagram_focus":
		var wide:=CONTENT.size.x*.62
		regions.append(Rect2(CONTENT.position,Vector2(wide,CONTENT.size.y)))
		var height:=(CONTENT.size.y-gap*float(count-2))/float(count-1)
		for i in range(1,count):regions.append(Rect2(CONTENT.position+Vector2(wide+gap,(height+gap)*(i-1)),Vector2(CONTENT.size.x-wide-gap,height)))
	else:
		var rows:=ceili(float(count)/2.)
		var cell:=Vector2((CONTENT.size.x-gap)/2.,(CONTENT.size.y-gap*float(rows-1))/float(rows))
		for i in count:regions.append(Rect2(CONTENT.position+Vector2((cell.x+gap)*(i%2),(cell.y+gap)*floori(float(i)/2.)),cell))
	return regions

## Generated documents describe what the viewer sees, not the internal
## lifetime of a board slot. Infer omitted persistence only when an already
## revealed element is referenced again across stages, and never resurrect
## an explicitly hidden element or override an explicit persistence choice.
## A scene reference is exactly animation_id.object_id. Some generated
## documents interpret the old example "element.object" as a literal
## namespace. Resolve that spelling only against a declared object.
static func _canonical_reference(value: Variant,declared: Dictionary) -> Variant:
	if not value is String:return value
	var parts: PackedStringArray=value.split(".")
	if parts.size()!=3:return value
	# Raw graph curves are rendered by the graph object itself; unlike the
	# top-level plot shorthand they do not create a nested curve object.
	var graph_key:=parts[0]+"."+parts[1]
	if parts[2]=="curve" and declared.get(graph_key,"")=="graph":return graph_key
	if parts[1]!="object":return value
	var key:=parts[0]+"."+parts[2]
	return key if declared.has(key) else value

## Normalize clear, non-scientific authoring aliases before strict validation.
## Keep unknown values and conflicting fields intact so they still fail.
static func _normalize_scene_style(scene: Dictionary) -> void:
	for object in scene.objects:
		if not object is Dictionary:continue
		var kind:=str(object.get("type",""))
		if object.get("fill") is String and str(object.fill).strip_edges().to_lower()=="none":
			object.fill="00000000"
		# Use the compiler's single canonical style normalizer, including
		# rounded rectangles, components and quoted numeric thickness.
		AnimationDocument.normalize_stroke(object,scene.get("version",1))
		AnimationDocument.normalize_motion_aliases(object,scene.get("version",1))
		# In the renderer width limits the actual drawn text. An omitted width
		# is not an instruction to clip every label at the 120px default.
		if kind=="text" and not object.has("width") and object.get("text") is String and not "{" in object.text and not object.has("parent") and not object.has("anchor") and not object.has("follow") and object.get("bindings",{}) is Dictionary and object.get("tracks",{}) is Dictionary:
			if not object.get("bindings",{}).has("width") and not object.get("tracks",{}).has("width") and AnimationDocument._number(object.get("font",30.),13.,90.):
				var font_size:=clampi(roundi(float(object.get("font",30.))),13,90)
				object.width=maxf(120.,ceilf(ThemeDB.fallback_font.get_string_size(object.text,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x)+2.)

static func _valid_stage(value: Variant) -> bool:
	return AnimationDocument._number(value,0.,6.) and float(value)==float(int(value))

static func _string_references(value: Variant) -> bool:
	return value is Array and value.size()<=64 and value.all(func(ref):return ref is String and not ref.is_empty() and ref.length()<=160)

## AI replies are untrusted JSON. Establish their container/scalar types
## before normalization, layout, playback simulation or semantic checks.
## Rejection is ordinary repair feedback, never a script exception.
static func generated_input_error(spec: Variant) -> String:
	if not spec is Dictionary:return "Presentation must be an object."
	if not spec.get("title") is String or str(spec.title).strip_edges().is_empty() or str(spec.title).length()>160:return "Presentation needs a readable title."
	var elements: Variant=spec.get("elements")
	if not elements is Array or elements.is_empty() or elements.size()>32:return "Presentation needs one to 32 element objects."
	var beats: Variant=spec.get("beats")
	if not beats is Array or beats.is_empty() or beats.size()>MAX_BEATS:return "Presentation needs one to forty bounded narration beats."
	if spec.has("semantic_roles"):
		var roles: Variant=spec.semantic_roles
		if not roles is Dictionary or roles.size()>32:return "Semantic roles must be a dictionary of references."
		for role in roles:
			if not roles[role] is String:return "Semantic role references must be strings."
	if spec.has("claims") and (not spec.claims is Array or spec.claims.size()>32):return "Numeric claims must be an array of claim objects."
	for element in elements:
		if not element is Dictionary:return "Every element must be an object."
		if not element.get("id") is String or str(element.id).is_empty() or not element.get("kind") is String:return "Element IDs and kinds must be strings."
		if not _valid_stage(element.get("stage",0)):return "Element stage must be an integer from zero to six."
		if not element.get("persistent",false) is bool:return "Element persistence must be a boolean."
		if element.has("refs") and not element.refs is Array:return "Element references must be an array."
		if element.kind=="animation" and not element.get("scene") is Dictionary:return "Animation scene must be an object."
		if element.kind=="diagram" and not element.get("command") is Dictionary:return "Diagram command must be an object."
		if element.kind=="plot" and not element.get("plot") is Dictionary:return "Plot data must be an object."
		if element.kind=="table" and not element.get("cells") is Array:return "Table data must contain rows."
		if element.kind in ["text","equation"] and not element.get("text") is String:return "Visible text must be a string."
	for beat in beats:
		if not beat is Dictionary:return "Every narration beat must be an object."
		if not beat.get("id") is String or str(beat.id).is_empty() or not beat.get("narration") is String:return "Beat ID and narration must be strings."
		if not _valid_stage(beat.get("stage",0)):return "Narration stage must be an integer from zero to six."
		if beat.has("intent") and beat.intent not in BEAT_INTENTS:return "Beat "+str(beat.id)+".intent must name a supported teaching intent."
		if beat.has("transition") and beat.transition not in BEAT_TRANSITIONS:return "Beat "+str(beat.id)+".transition must name a supported presentation transition."
		for field in ["focus_ids","reveal_ids","hide_ids"]:
			if not _string_references(beat.get(field,[])):return "Beat "+field+" must contain only string references."
		var commands: Variant=beat.get("animation_commands",[])
		if not commands is Array or commands.size()>8:return "Animation commands must be an array of at most eight commands."
		for action in commands:
			if not action is Dictionary or not action.get("target") is String or not action.get("command") is Dictionary or not action.command.get("op") is String:return "Animation commands need a string target and a command object."
		var teacher: Variant=beat.get("teacher_action",{})
		if not teacher is Dictionary:return "Teacher action must be an object."
		if not teacher.is_empty() and (not teacher.get("op") is String or not teacher.get("target") is String):return "Teacher action requires string operation and target."
		if teacher.has("to") and not teacher.to is String:return "Teacher action endpoint must be a string."
		if not AnimationDocument._number(beat.get("inspection_ms",0),0.,3500.):return "Inspection time must be a finite number."
	return ""

static func normalize_generated(spec: Dictionary,construction_receipts: Dictionary={}) -> Dictionary:
	var result: Dictionary=spec.duplicate(true)
	# Partial authoring documents can be normalized without a title or
	# narration. Full structural admission remains the responsibility of
	# build(); malformed containers are never filled in with invented data.
	if not result.get("elements") is Array or not result.get("beats") is Array:return result
	if result.elements.size()>32 or result.beats.size()>MAX_BEATS:return result
	for element in result.elements:
		if not element is Dictionary or not _valid_stage(element.get("stage",0)):return result
	for beat in result.beats:
		if not beat is Dictionary or not _valid_stage(beat.get("stage",0)):return result
	SemanticVisuals.expand(result)
	var by_id: Dictionary={}
	var declared: Dictionary={}
	var animation_ids: Dictionary={}
	for raw in result.elements:
		if not raw is Dictionary or not raw.get("id") is String:continue
		by_id[raw.id]=raw
		if raw.get("kind","")=="animation" and raw.get("scene") is Dictionary and (raw.scene.get("objects") is Array or raw.scene.has("construction")):
			if raw.scene.get("objects") is Array:_normalize_scene_style(raw.scene)
			var canonical_scene:=AnimationDocument.normalize_authoring_scene(raw.scene)
			if canonical_scene.get("ok",false):
				if not canonical_scene.get("construction_metrics",{}).is_empty():
					construction_receipts[raw.id]={"metrics":canonical_scene.construction_metrics,"source_map":canonical_scene.get("construction_source_map",{})}
				raw.scene=canonical_scene.scene
			# Leave invalid construction intact for the compiler to reject with
			# its precise authoring error; never invent an empty valid scene.
			if not raw.scene.get("objects") is Array:continue
			_normalize_scene_style(raw.scene)
			SemanticVisuals.repair_label_spacing(raw.scene)
			animation_ids[raw.id]=raw.scene
			for object in raw.scene.objects:
				# An unambiguous spelling alias, not a change of geometry.
				if not object is Dictionary:continue
				if object.get("type","")=="component" and not object.has("symbol") and object.get("component") in AnimationDocument.COMPONENTS:
					object.symbol=object.component;object.erase("component")
				if object.get("id") is String:declared[str(raw.id)+"."+str(object.id)]=str(object.get("type",""))
	if result.get("semantic_roles") is Dictionary:
		for role in result.semantic_roles:
			result.semantic_roles[role]=_canonical_reference(result.semantic_roles[role],declared)
	if result.get("claims") is Array:
		for claim in result.claims:
			if claim is Dictionary and claim.get("refs") is Array:
				claim.refs=claim.refs.map(func(ref):return _canonical_reference(ref,declared))
	# Authored control sequences are authoritative. For a moving scene with
	# no explicit playback control, the first reveal starts it; runtime still
	# applies the beat only on the corresponding audible narration.
	var controlled: Dictionary={}
	for beat in result.beats:
		if not beat is Dictionary or not beat.get("animation_commands",[]) is Array:continue
		for action in beat.get("animation_commands",[]):
			if action is Dictionary and action.get("command") is Dictionary and action.command.get("op","") in ["play","pause","restart","seek","seek_cue","step","restore"]:
				controlled[str(action.get("target",""))]=true
	var auto_play: Dictionary={}
	for id in animation_ids:
		if controlled.has(id):continue
		var checked:=AnimationDocument.compile(animation_ids[id])
		if checked.get("ok",false) and checked.get("has_motion",false):auto_play[id]=true
	var revealed: Dictionary={}
	for beat in result.beats:
		if not beat is Dictionary:continue
		var stage:=int(beat.get("stage",0))
		var hidden: Variant=beat.get("hide_ids",[])
		var shows: Variant=beat.get("reveal_ids",[])
		var focuses: Variant=beat.get("focus_ids",[])
		if not hidden is Array or not shows is Array or not focuses is Array:continue
		for target in hidden:
			if target is String:revealed.erase(target)
		# Exact element.object reveal aliases mean reveal that containing
		# scene; its own composition owns individual object visibility.
		# Unknown IDs remain invalid. Never turn a subobject hide into a
		# whole-scene hide.
		var canonical_shows: Array=[]
		for target in shows:
			var owner_id:=str(target).get_slice(".",0)
			var resolved: Variant=owner_id if target is String and declared.has(target) and animation_ids.has(owner_id) else target
			if resolved not in canonical_shows:canonical_shows.append(resolved)
		beat.reveal_ids=canonical_shows
		shows=canonical_shows
		var canonical_focus: Array=[]
		for ref in focuses:
			var target: Variant=_canonical_reference(ref,declared)
			if target not in canonical_focus:canonical_focus.append(target)
		beat.focus_ids=canonical_focus
		var references: Array=beat.focus_ids.duplicate()
		var commands: Variant=beat.get("animation_commands",[])
		if commands is Array:
			for target in shows:
				if target is String and auto_play.has(target) and commands.size()<8:
					commands.push_front({"target":target,"command":{"op":"play"}})
					auto_play.erase(target)
			if not commands.is_empty():beat.animation_commands=commands
			for instruction in commands:
				if instruction is Dictionary:references.append(instruction.get("target",""))
		var teacher: Variant=beat.get("teacher_action",{})
		if teacher is Dictionary:
			for field in ["target","to"]:
				if teacher.has(field):teacher[field]=_canonical_reference(teacher[field],declared)
			references.append_array([teacher.get("target",""),teacher.get("to","")])
		for ref in references:
			if not ref is String:continue
			var parent:=str(ref).get_slice(".",0)
			if not by_id.has(parent) or not revealed.has(parent):continue
			var element: Dictionary=by_id[parent]
			if not element.has("persistent") and stage>int(element.get("stage",0)):element.persistent=true
		for target in shows:
			if target is String and by_id.has(target):revealed[target]=true
	return result

## Allocate stable, nonoverlapping cells for the full presentation. Persistent
## graphics cannot be compiled at full-board size in stage zero and then have
## a later equation laid over them. Reuse cells only in disjoint stage ranges.
static func _prepared_regions(elements: Array,layout: String) -> Dictionary:
	var ordered:=elements.duplicate()
	ordered.sort_custom(func(a,b):
		var first:=int(a.get("stage",0));var second:=int(b.get("stage",0))
		if first!=second:return first<second
		var a_visual: bool=a.get("kind","") in ["animation","diagram"]
		var b_visual: bool=b.get("kind","") in ["animation","diagram"]
		return a_visual and not b_visual)
	var ends: Array[int]=[]
	var slots: Dictionary={}
	var visual_slots: Dictionary={}
	for element: Dictionary in ordered:
		var id:=str(element.get("id",""))
		if id.is_empty() or slots.has(id):return {}
		var first:=int(element.get("stage",0))
		var last:=6 if element.get("persistent",false) else first
		var slot:=-1
		for index in ends.size():
			if ends[index]<first:slot=index;break
		if slot<0:
			slot=ends.size();ends.append(last)
		else:ends[slot]=last
		if ends.size()>MAX_ELEMENTS:return {}
		slots[id]=slot
		if element.get("kind","") in ["animation","diagram"]:visual_slots[slot]=true
	var effective:=layout
	if effective=="auto":effective="diagram_focus" if not visual_slots.is_empty() else "stacked" if ends.size()<=3 else "grid"
	if effective=="diagram_focus" and (visual_slots.size()>1 or (not visual_slots.is_empty() and not visual_slots.has(0))):effective="comparison"
	var regions:=_regions(ends.size(),effective)
	var result: Dictionary={}
	for id in slots:result[id]=regions[slots[id]]
	return result

static func _compile_stage(spec: Variant,segment: int) -> Dictionary:
	if not spec is Dictionary or JSON.stringify(spec).length()>42000:return {"ok":false,"errors":["Missing or oversized slide."]}
	var title: Variant=spec.get("title")
	var elements: Variant=spec.get("elements")
	var layout:=str(spec.get("layout","auto"))
	if not title is String or title.length()>160 or not elements is Array or elements.is_empty() or elements.size()>MAX_ELEMENTS or layout not in ["auto","diagram_focus","comparison","stacked","grid"]:return {"ok":false,"errors":["Invalid title, layout or element count."]}
	var focused: bool=spec.get("prepared_direct",false) and spec.get("_single_animation",false) and elements.size()==1 and elements[0] is Dictionary and elements[0].get("kind","")=="animation"
	var heading:=_text(title,PresentationLayout.FOCUSED_TITLE if focused else TITLE,38 if focused else 46)
	if heading.is_empty():return {"ok":false,"errors":["Title does not fit at a readable size."]}
	var ordered: Array=elements.duplicate(true)
	var handwritten: Array=spec.get("_handwritten_ids",[])
	# Keep the physical writing target in the lower allocated cell, below
	# prepared definitions/formulas. Its measured reference remains the exact
	# region both the renderer and the instructor use.
	if not handwritten.is_empty():
		var printed:=ordered.filter(func(element):return not element is Dictionary or str(element.get("id","")) not in handwritten)
		printed.append_array(ordered.filter(func(element):return element is Dictionary and str(element.get("id","")) in handwritten))
		ordered=printed
	if layout=="auto":
		layout="diagram_focus" if ordered.any(func(item):return item is Dictionary and item.get("kind","") in ["diagram","animation"]) else "stacked" if ordered.size()<=3 else "grid"
	if layout=="diagram_focus":
		for i in ordered.size():
			if ordered[i] is Dictionary and ordered[i].get("kind","") in ["diagram","animation"]:
				var diagram: Variant=ordered.pop_at(i);ordered.push_front(diagram);break
	var regions:=_regions(ordered.size(),layout)
	if focused:regions=[PresentationLayout.FOCUSED_CONTENT]
	var rendered: Array=[]
	var accepted: Array=[]
	var errors: Array[String]=[]
	var ids: Dictionary={}
	for i in ordered.size():
		var raw: Variant=ordered[i]
		if not raw is Dictionary:errors.append("Element %d is not an object."%i);continue
		var id:=str(raw.get("id",""))
		var kind:=str(raw.get("kind",""))
		if not raw.get("id") is String or id.is_empty() or id.length()>80 or "." in id or ids.has(id) or kind not in ["text","equation","diagram","animation"]:
			errors.append("Invalid or duplicate element ID/type: "+id);continue
		var cell: Rect2=regions[i] if focused else spec.get("_fixed_regions",{}).get(id,regions[i])
		var block: Dictionary={}
		if kind in ["text","equation"]:
			var value: Variant=raw.get("text")
			if value is String and value.length()<=2400:
				if kind=="equation":block=EquationLayout.compile_block(value,cell)
				if block.is_empty():block=_text(value,cell,42 if kind=="equation" else 34)
			if not block.is_empty() and id in handwritten:
				# Physical sentence strokes use up to three readable lines even
				# when the wider prepared font fits the same words on one line.
				block.rect.size.y=minf(cell.size.y,maxf(block.rect.size.y,150.))
				block.rect.position.y=cell.end.y-block.rect.size.y
		elif kind=="animation":
			var built:=AnimationDocument.compile(raw.get("scene",{}))
			if built.get("ok",false):block={"rect":cell,"scene":built.scene,"presentation_mode":focused or int(built.scene.get("version",1))==2}
			else:errors.append("Animation "+id+": "+str(built.get("error","Invalid scene.")));continue
		else:
			var command: Variant=raw.get("command")
			if command is Dictionary:
				var draw: Dictionary=command.duplicate(true)
				draw.op="draw";draw.id="slide-"+str(i);draw.layout="auto"
				for field in ["position","group","retire_ids","persistent"]:draw.erase(field)
				if draw.get("shape","")!="connect" and not draw.has("text"):
					var built:=Commands.compile([],draw,segment)
					if built.has("item"):
						var item: Dictionary=built.item
						var paths: Array=item.get("paths",[])
						var bounds:=Layout.ink_bounds(paths,Vector2.ZERO,0.)
						if bounds.has_area():
							var scale_value:=minf((cell.size.x-42.)/bounds.size.x,(cell.size.y-42.)/bounds.size.y)
							if is_finite(scale_value) and scale_value>=.8:
								var scaled: Array[PackedVector2Array]=[]
								for path: PackedVector2Array in paths:
									var points:=PackedVector2Array()
									for point in path:points.append((point-bounds.get_center())*scale_value+cell.get_center())
									scaled.append(points)
								block={"rect":cell,"paths":scaled,"color":item.get("color","#192b39"),"width":clampf(float(item.get("width",2.4))*scale_value,3.,6.),"semantic_spec":item.get("semantic_spec",{}),"label":str(item.get("label",""))}
								if command.has("circuit"):
									var component_regions: Dictionary=Commands.Semantic.circuit_regions(command.circuit)
									block.subreferences={}
									for key in component_regions:
										var region: Rect2=component_regions[key]
										block.subreferences[str(key)]=Rect2((region.position-bounds.get_center())*scale_value+cell.get_center(),region.size*scale_value).intersection(cell)
		if block.is_empty():errors.append("Element "+id+" is invalid or would not fit at a readable size.");continue
		block.id=id;block.kind=kind;block.stage=int(raw.get("stage",0));block.persistent=bool(raw.get("persistent",false))
		if raw.has("command"):block.command=raw.command
		if raw.has("refs"):block.refs=raw.refs
		ids[id]=true;rendered.append(block);accepted.append(raw)
	var focus: Array[String]=[]
	var requested: Variant=spec.get("focus_ids",[])
	if requested is Array and requested.size()<=6:
		for value in requested:
			if not value is String or not ids.has(value):
				focus.clear();break
			focus.append(value)
	return {"ok":not rendered.is_empty() and errors.is_empty(),"automatic":true,"layout":layout,"title":title,"heading":heading,"elements":rendered,"accepted":accepted,"focus_ids":focus,"errors":errors}

static func repair(spec: Variant,segment: int) -> Dictionary:
	var first:=compile(spec,segment)
	if first.get("ok",false):return first
	if spec is Dictionary and spec.has("beats"):return first # Never drop referenced instructional content.
	var accepted: Array=first.get("accepted",[])
	if accepted.is_empty():return first
	var repaired:=compile({"title":first.title,"layout":"auto","elements":accepted,"focus_ids":first.get("focus_ids",[])},segment)
	repaired.repair_errors=first.errors
	return repaired

static func _legacy_build(stage: Dictionary,item: Dictionary,fallback_diagram: String="",previous_commands: Dictionary={}) -> Dictionary:
	var segment:=int(stage.get("index",0))
	var authored:=repair(item.get("slide",{}),segment)
	if authored.get("ok",false):
		authored.origin="ai_slide_repaired" if authored.has("repair_errors") else "ai_slide"
		return authored
	var facts: Array[String]=[]
	var titles: Array[String]=[]
	for fact: Dictionary in stage.get("trusted_facts",[]):
		if str(fact.get("id","")) not in item.get("concept_ids",[]):continue
		facts.append(str(fact.get("text","")))
		var title:=str(fact.get("title",fact.get("focus",""))).strip_edges()
		if not title.is_empty():titles.append(title)
	var title: String=" / ".join(titles) if not titles.is_empty() else str(stage.get("title","Key idea"))
	if _text(title,TITLE,46).is_empty():title=str(stage.get("title","Key idea"))
	if _text(title,TITLE,46).is_empty():title="Key idea"
	var elements: Array=[]
	var visual: Variant=item.get("visual_action",{})
	var command: Dictionary={}
	if visual is Dictionary and visual.get("op","")=="board" and visual.get("command") is Dictionary:
		var legacy: Dictionary=visual.command
		if legacy.get("op","") in ["draw","replace"]:command=legacy.duplicate(true)
		elif legacy.get("op","") in ["point","highlight"]:command=previous_commands.get(str(legacy.get("id","")),{}).duplicate(true)
		if not command.is_empty() and command.has("text"):command={}
	var diagram:=str(item.get("diagram",""))
	if diagram.is_empty():diagram=fallback_diagram
	if command.is_empty() and not diagram.is_empty():
		if diagram in ["resistor","capacitor","inductor"]:command={"symbol":diagram}
		else:command={"lesson_diagram":"charge_flow" if diagram=="conductor" else "ac_current" if diagram=="ac_wave" else diagram}
	if not command.is_empty():elements.append({"id":"diagram","kind":"diagram","command":command})
	var full_text: String="\n".join(facts)
	if item.get("method","") in ["independent_reading","independent_example"]:full_text=str(item.get("material",full_text))+"\n"+str(item.get("task",""))
	if full_text.is_empty():full_text=str(item.get("narration",""))
	var note:=str(item.get("board_text","")).strip_edges()
	if not note.is_empty() and note not in full_text:elements.append({"id":"note","kind":"equation" if "=" in note else "text","text":note})
	elements.append({"id":"material","kind":"text","text":full_text})
	var fallback:=repair({"title":title,"layout":"auto","elements":elements},segment)
	if not fallback.get("elements",[]).any(func(block):return block.id=="material") and elements.size()>2:
		fallback=compile({"title":title,"layout":"diagram_focus","elements":[elements[0],elements.back()]},segment)
	# Preserve the complete source rather than clipping a dense paragraph.
	if not fallback.get("ok",false) or not fallback.get("elements",[]).any(func(block):return block.id=="material"):
		fallback=compile({"title":title,"layout":"stacked","elements":[{"id":"material","kind":"text","text":full_text}]},segment)
	if not fallback.get("ok",false):
		var pages:=Layout.text_pages(full_text,ThemeDB.fallback_font,36,700.,5)
		if pages.size()<=MAX_ELEMENTS:
			var blocks: Array=[]
			for index in pages.size():blocks.append({"id":"material-"+str(index),"kind":"text","text":pages[index]})
			fallback=compile({"title":title,"layout":"grid","elements":blocks},segment)
	fallback.origin="trusted_material"
	fallback.authored_errors=authored.get("errors",[])
	return fallback

## Stable, validated element reference for the actual delivered narration part.
static func focus_for(document: Dictionary,index: int) -> String:
	if int(document.get("presentation_version",0))>=2:return Presentation.focus_for(document,index)
	var elements: Array=document.get("elements",[])
	var ids: Array=document.get("focus_ids",[])
	if index>=0 and index<ids.size() and elements.any(func(item):return str(item.get("id",""))==str(ids[index])):return str(ids[index])
	return ""

static func compile(spec: Variant,segment: int) -> Dictionary:
	if not spec is Dictionary or not spec.has("beats"):return _compile_stage(spec,segment)
	if JSON.stringify(spec).length()>96000 or not spec.get("elements") is Array or spec.elements.size()>32:return {"ok":false,"errors":["Presentation exceeds its bounded document budget."]}
	var stages: Array[int]=[]
	for element in spec.elements:
		if not element is Dictionary:return {"ok":false,"errors":["Presentation elements must be objects."]}
		if not _valid_stage(element.get("stage",0)):return {"ok":false,"errors":["Invalid presentation stage."]}
		var stage: int=int(element.get("stage",0))
		if stage not in stages:stages.append(stage)
	stages.sort()
	var direct: bool=spec.get("prepared_direct",false)
	var fixed_regions: Dictionary={}
	if direct:
		fixed_regions=_prepared_regions(spec.elements,str(spec.get("layout","auto")))
		if fixed_regions.is_empty():return {"ok":false,"errors":["Prepared layout requires at most four simultaneous elements with unique IDs. Hide or replace old visuals in a new minisegment."],"elements":[],"beats":[]}
	var document: Dictionary={}
	var rendered: Array=[]
	var accepted: Array=[]
	var errors: Array[String]=[]
	var ids: Dictionary={}
	for stage in stages:
		var part:={"title":spec.get("title",""),"layout":spec.get("layout","auto"),"prepared_direct":direct,"_single_animation":spec.elements.size()==1,"elements":spec.elements.filter(func(element):return int(element.get("stage",0))==stage or (element.get("persistent",false) and (not direct or int(element.get("stage",0))<=stage))),"_fixed_regions":fixed_regions}
		var handwritten: Array=[]
		for beat in spec.get("beats",[]):
			if not beat is Dictionary:continue
			var action: Variant=beat.get("teacher_action",{})
			if not spec.get("prepared_direct",false) and action is Dictionary and action.get("op","")=="write" and str(action.get("text","")).is_empty():
				var target:=str(action.get("target",""))
				if target not in handwritten and part.elements.any(func(element):return str(element.id)==target and element.kind in ["text","equation"]):handwritten.append(target)
		part._handwritten_ids=handwritten
		var checked:=_compile_stage(part,segment)
		if document.is_empty():document=checked.duplicate(false)
		errors.append_array(checked.get("errors",[]))
		for element: Dictionary in checked.get("elements",[]):
			if ids.has(element.id):
				if not element.persistent:errors.append("Duplicate presentation element ID: "+str(element.id))
				continue
			ids[element.id]=true;rendered.append(element)
		for element in checked.get("accepted",[]):
			if not accepted.any(func(previous):return previous.id==element.id):accepted.append(element)
	document.elements=rendered;document.accepted=accepted;document.errors=errors;document.source_spec=spec
	document.ok=not rendered.is_empty() and errors.is_empty()
	for field in ["concept_ids","prerequisites","source_text","concept_family","reviewed_template","semantic_roles","claims","prepared_direct","session_id"]:
		if spec.has(field):document[field]=spec[field]
	# Do not report a missing focus/reveal for every object in a rejected
	# scene. Repair the actual compiler failure first, then validate cues.
	if document.get("prepared_direct",false) and not document.ok:return document
	return Presentation.compile_beats(spec,document)

static func validate_education(document: Dictionary,stage: Dictionary,item: Dictionary) -> Dictionary:
	return Presentation.validate_education(document,stage,item)

static func apply_beat(document: Dictionary,index: int) -> Dictionary:
	return Presentation.apply_beat(document,index)

## Emergency course-reference pages. No provider-authored content is admitted
## here: narration and displayed text are the exact trusted source packet.
## A new document is compiled per session, using a reference illustration only
## if it also passes the normal generated presentation checks. This is an
## explicitly degraded presentation, not an AI-generated quality pass.
static func _source_reference_spec(stage: Dictionary,fact: Dictionary,material: String,visual: Dictionary) -> Dictionary:
	var width:=CONTENT.size.x-24.
	if not visual.is_empty():width=CONTENT.size.x*(1.-.62)-28.-24.
	var font: Font=ThemeDB.fallback_font
	var capacity:=maxi(1,floori((CONTENT.size.y-20.)/(ceilf(font.get_height(34))+7.)))
	# Partition by whole words, not the line breaks returned by the layout
	# engine. Long mathematical tokens may wrap visually without changing
	# the original narration or inserting a space into a formula.
	var pages: Array[String]=[]
	var page:=""
	for word in material.split(" ",false):
		var candidate: String=word if page.is_empty() else page+" "+word
		if Layout.text_pages(candidate,font,34,width,capacity).size()<=1 and candidate.length()<=1700:
			page=candidate
			continue
		if page.is_empty():return {}
		pages.append(page)
		page=word
		if pages.size()>=7:return {}
	if not page.is_empty():pages.append(page)
	if pages.is_empty() or pages.size()>7 or Speech.presentation_text(" ".join(pages))!=material:return {}
	var title:="Course reference: "+str(fact.get("title",stage.get("title","Key idea")))
	if _text(title,TITLE,46).is_empty():title="Course reference"
	var elements: Array=[]
	if not visual.is_empty():
		var graphic:=visual.duplicate(true)
		graphic.id="reference_visual";graphic.stage=0;graphic.persistent=true
		elements.append(graphic)
	var beats: Array=[]
	for index in pages.size():
		var id:="reference_"+str(index)
		var line:=Speech.presentation_text(pages[index])
		if line.length()<8 or line.length()>1800:return {}
		elements.append({"id":id,"kind":"text","stage":index,"text":pages[index]})
		var focus: Array=[id]
		var reveal: Array=[id]
		if not visual.is_empty():
			focus.push_front("reference_visual")
			if index==0:reveal.push_front("reference_visual")
		beats.append({"id":"reference_beat_"+str(index),"stage":index,"narration":line,"focus_ids":focus,"reveal_ids":reveal})
	return {"title":title,"layout":"stacked" if visual.is_empty() else "diagram_focus","elements":elements,"beats":beats,"prepared_direct":true,"session_id":str(stage.get("presentation_session_id",""))}

static func source_reference(stage: Dictionary,fact: Dictionary) -> Dictionary:
	var material:=Speech.presentation_text(SpeechMath.display(str(fact.get("text",""))))
	if material.length()<8 or material.length()>Speech.MAX_TEXT:return {"ok":false,"errors":["Trusted source packet cannot fit bounded reference delivery."]}
	var graphic:=Content.generic_visual(fact)
	if not graphic.is_empty():
		var illustrated:=_source_reference_spec(stage,fact,material,graphic)
		if not illustrated.is_empty():
			var candidate:={"method":"consult_notes","concept_ids":[str(fact.id)],"narration":material,"slide":illustrated}
			var checked:=build(stage,candidate)
			if checked.get("ok",false) and checked.get("narration","")==material:
				checked.origin="source_recovery_visual"
				checked.source_recovery=true
				return checked
	# No dubious illustration, invented formula or failed provider text is
	# substituted. The learner still receives all authoritative material and
	# normal narration-synchronized page reveals, not a skipped concept.
	var spec:=_source_reference_spec(stage,fact,material,{})
	if spec.is_empty():return {"ok":false,"errors":["Trusted source could not be laid out without losing material."]}
	var compiled:=compile(spec,int(stage.get("index",0)))
	if not compiled.get("ok",false) or compiled.get("narration","")!=material:return {"ok":false,"errors":compiled.get("errors",["Reference narration differs from the trusted source."])}
	compiled.origin="source_recovery_reference"
	compiled.source_recovery=true
	compiled.educational_validation={"ok":true,"kind":"exact_authoritative_source_delivery","visual_quality_degraded":true}
	return compiled

static func build(stage: Dictionary,item: Dictionary,fallback_diagram: String="",previous_commands: Dictionary={}) -> Dictionary:
	var original: Variant=item.get("original_slide",item.get("slide",{}))
	var generated: bool=stage.get("generated_presentation",false)
	var construction_receipts: Dictionary={}
	var source: Variant=item.get("slide",original) if generated else Presentation.legacy_beats(item.get("slide",original),str(item.get("narration","")))
	if generated:
		var shape_error: String=generated_input_error(source)
		if not shape_error.is_empty():
			return {"ok":false,"errors":[shape_error],"origin":"ai_session_presentation","recovery":"regenerate_failed_minisegment","session_id":str(stage.get("presentation_session_id",""))}
		source=normalize_generated(source,construction_receipts)
		source.prepared_direct=true
		source.session_id=str(stage.get("presentation_session_id",""))
	var authored: Dictionary=compile(source,int(stage.get("index",0)))
	if not construction_receipts.is_empty():authored.construction_receipts=construction_receipts
	# A structurally invalid partial document is not a safe input to the
	# semantic and quality reviewers. Return precise compiler diagnostics.
	if generated and not authored.get("ok",false):
		authored.origin="ai_session_presentation"
		authored.recovery="regenerate_failed_minisegment"
		authored.session_id=str(stage.get("presentation_session_id",""))
		return authored
	var review: Dictionary=validate_education(authored,stage,item)
	if generated:
		var quality:=Generation.quality(authored,stage,item)
		if not quality.ok:review.errors.append_array(quality.errors)
		review.ok=review.errors.is_empty()
		authored.origin="ai_session_presentation"
		authored.educational_validation=review
		authored.generation_validation=quality
		authored.session_id=str(stage.get("presentation_session_id",""))
		authored.ok=bool(authored.get("ok",false)) and bool(review.ok)
		if not authored.ok:
			authored.errors=review.errors
			authored.recovery="regenerate_failed_minisegment"
		return authored
	if review.ok:
		authored.origin="ai_presentation";authored.educational_validation=review
		return authored
	var facts:=Presentation.selected_facts(stage,item)
	var spec: Dictionary={}
	if facts.size()==1 and item.get("method","") not in ["independent_reading","independent_example"]:spec=Content.authored(facts[0],str(item.get("teacher_id","")))
	if spec.is_empty():spec=Presentation.generic_spec(stage,item,facts,fallback_diagram)
	var fallback:=compile(spec,int(stage.get("index",0)))
	var validation:=validate_education(fallback,stage,item)
	fallback.origin="reviewed_concept_presentation" if spec.get("reviewed_template",false) else "trusted_material"
	fallback.authored_errors=review.errors;fallback.original_spec=original;fallback.educational_validation=validation
	fallback.ok=bool(fallback.get("ok",false)) and bool(validation.ok)
	if not validation.ok:fallback.errors.append_array(validation.errors)
	return fallback
