extends RefCounted
## Compile an immutable slide independently of live ink and physical reach.
const Commands=preload("res://scripts/campus/academics/board_commands.gd")
const Layout=preload("res://scripts/campus/academics/board_layout.gd")
const CONTENT:=Rect2(42,145,1516,520)
const TITLE:=Rect2(42,20,1516,112)
const MAX_ELEMENTS:=4

static func _text(value: String,area: Rect2,font_size: int) -> Dictionary:
	var font: Font=ThemeDB.fallback_font
	var height:=ceilf(font.get_height(font_size))+7.
	var capacity:=floori((area.size.y-20.)/height)
	if capacity<1 or value.strip_edges().is_empty():return {}
	var pages:=Layout.text_pages(value,font,font_size,area.size.x-24.,capacity)
	if pages.size()!=1:return {}
	return {"text":pages[0],"rect":area,"font_size":font_size,"line_height":height}

static func _regions(count: int,layout: String) -> Array[Rect2]:
	var regions: Array[Rect2]=[]
	var gap:=28.
	if count==1:
		regions.append(CONTENT)
		return regions
	if layout=="stacked":
		var height:=(CONTENT.size.y-gap*float(count-1))/float(count)
		for i in count:regions.append(Rect2(CONTENT.position+Vector2(0.,(height+gap)*i),Vector2(CONTENT.size.x,height)))
	elif layout=="diagram_focus" and count<4:
		var wide:=CONTENT.size.x*.56
		regions.append(Rect2(CONTENT.position,Vector2(wide,CONTENT.size.y)))
		var height:=(CONTENT.size.y-gap*float(count-2))/float(count-1)
		for i in range(1,count):regions.append(Rect2(CONTENT.position+Vector2(wide+gap,(height+gap)*(i-1)),Vector2(CONTENT.size.x-wide-gap,height)))
	else:
		var rows:=ceili(float(count)/2.)
		var cell:=Vector2((CONTENT.size.x-gap)/2.,(CONTENT.size.y-gap*float(rows-1))/float(rows))
		for i in count:regions.append(Rect2(CONTENT.position+Vector2((cell.x+gap)*(i%2),(cell.y+gap)*floori(float(i)/2.)),cell))
	return regions

static func compile(spec: Variant,segment: int) -> Dictionary:
	if not spec is Dictionary or JSON.stringify(spec).length()>42000:return {"ok":false,"errors":["Missing or oversized slide."]}
	var title: Variant=spec.get("title")
	var elements: Variant=spec.get("elements")
	var layout:=str(spec.get("layout","auto"))
	if not title is String or title.length()>160 or not elements is Array or elements.is_empty() or elements.size()>MAX_ELEMENTS or layout not in ["auto","diagram_focus","comparison","stacked","grid"]:return {"ok":false,"errors":["Invalid title, layout or element count."]}
	var heading:=_text(title,TITLE,46)
	if heading.is_empty():return {"ok":false,"errors":["Title does not fit at a readable size."]}
	var ordered: Array=elements.duplicate(true)
	if layout=="auto":
		layout="diagram_focus" if ordered.any(func(item):return item is Dictionary and item.get("kind","")=="diagram") else "stacked" if ordered.size()<=2 else "grid"
	if layout=="diagram_focus":
		for i in ordered.size():
			if ordered[i] is Dictionary and ordered[i].get("kind","")=="diagram":
				var diagram: Variant=ordered.pop_at(i);ordered.push_front(diagram);break
	var regions:=_regions(ordered.size(),layout)
	var rendered: Array=[]
	var accepted: Array=[]
	var errors: Array[String]=[]
	var ids: Dictionary={}
	for i in ordered.size():
		var raw: Variant=ordered[i]
		if not raw is Dictionary:errors.append("Element %d is not an object."%i);continue
		var id:=str(raw.get("id",""))
		var kind:=str(raw.get("kind",""))
		if id.is_empty() or id.length()>80 or ids.has(id) or kind not in ["text","equation","diagram"]:
			errors.append("Invalid or duplicate element ID/type: "+id);continue
		var cell: Rect2=regions[i]
		var block: Dictionary={}
		if kind in ["text","equation"]:
			var value: Variant=raw.get("text")
			if value is String and value.length()<=1600:block=_text(value,cell,48 if kind=="equation" else 36)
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
		if block.is_empty():errors.append("Element "+id+" is invalid or would not fit at a readable size.");continue
		block.id=id;block.kind=kind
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
	var accepted: Array=first.get("accepted",[])
	if accepted.is_empty():return first
	var repaired:=compile({"title":first.title,"layout":"auto","elements":accepted,"focus_ids":first.get("focus_ids",[])},segment)
	repaired.repair_errors=first.errors
	return repaired

static func build(stage: Dictionary,item: Dictionary,fallback_diagram: String="",previous_commands: Dictionary={}) -> Dictionary:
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
	var elements: Array=document.get("elements",[])
	var ids: Array=document.get("focus_ids",[])
	if index>=0 and index<ids.size() and elements.any(func(item):return str(item.get("id",""))==str(ids[index])):return str(ids[index])
	for item: Dictionary in elements:
		if item.get("kind","")=="diagram":return str(item.id)
	return str(elements[0].id) if not elements.is_empty() else ""
