extends RefCounted
## Validated whiteboard edits. Coordinates use the progressive ink canvas.
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
const Layout=preload("res://scripts/campus/academics/board_layout.gd")
const Semantic=preload("res://scripts/campus/academics/board_semantic_geometry.gd")
const SEMANTIC_SCHEMA:="Prefer coordinate-free draw or replace with id plus one of circuit:{terminals:['A','B'],branches:[{parts:[{kind:'battery',label:'12 V'},{kind:'resistor',label:'R1'}],nodes:['C'],current:'I1',reverse:false}]} (1–4 branches of 1–4 series parts; shared named terminals; kinds battery/source/resistor/capacitor/inductor/switch/diode/ammeter/voltmeter/wire), graph:{x_range:[0,1],y_range:[-2,2],x_label:'t (s)',y_label:'I (A)',series:[{label:'I',points:[[0,0],[0.5,2],[1,0]]}]} (actual numerical data, not pixels), or comparison:[['Quantity','Unit'],['Current','A']] (up to 4 rows and columns). The runtime sizes and places the complete diagram. Use point/highlight on its ID for later references; replace with an updated topology when adding branches."
const LIMIT:=24
const SCHEMA:="Board action: {op:'board',command:{op:'draw',id:'unique_id',paths:[[[x,y],[x,y],...],...],color:'#192b39',width:3}}. Paths form arbitrary diagrams, graphs or arrows. Coordinates x=20..1580,y=20..680; at most 32 paths and 384 points. For text or equations use {op:'draw',id:'unique_id',text:'I = V/R',position:[800,500]}; for circuit components use symbol instead of text. Edit an existing ID with op:'move' and position, op:'highlight' and enabled, op:'point' for a referenced object, op:'erase', or op:'replace' with new paths/text/symbol. op:'erase_region' with rect:[x1,y1,x2,y2] erases intersecting objects; op:'clear' deliberately erases everything. For contextual questions, commands:[command,...] may replace command with up to four sequential edits. Optional label describes a diagram. For shape use shape:'line'/'arrow'/'rectangle'/'ellipse'/'table' with rect:[x1,y1,x2,y2], or shape:'polygon'/'plot' with points:[[x,y],...]; table takes rows and columns (1..8). Use shape:'connect',from_id,to_id for a line linking existing objects. Use op:'group',group:'name',ids:[...] to group, op:'select',ids:[...] to select or deselect all with empty ids, op:'move_group',group,delta:[dx,dy], op:'highlight_group',group,enabled, op:'erase_group',group. Draw may specify group. Unrelated content may not overlap. Text/symbol without position is placed automatically. For a complete ready-to-draw teaching sketch use lesson_diagram:'charge_flow'/'ac_current'/'ac_voltage'/'series'/'parallel'/'ammeter'/'voltmeter'/'meter_resolution'/'ohmic_graph'/'voltage_reference'/'quantity_units'/'rms_heating' instead of shape, paths or text. The engine packs these sketches into reachable free space. For standalone path drawings use layout:'auto' to allow uniform scaling and placement; do not use this for connectors or separately positioned parts of a group. Use the same explicit group for intentionally connected diagram parts. Use only when relevant. Draw may specify persistent:true for a reference that should survive cleanup, or retire_ids:[existing standalone IDs] for obsolete material to wipe before drawing. Prefer compact semantic diagrams or text without coordinates, preserve shared object IDs, and retire obsolete ink before space runs out. Edits wait for any interrupted stroke to finish."

static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func _point(value: Variant) -> Vector2:
	if not value is Array or value.size()!=2 or not _number(value[0]) or not _number(value[1]):return Vector2.INF
	var p:=Vector2(float(value[0]),float(value[1]))
	if p.x<20. or p.x>1580. or p.y<20. or p.y>680.:return Vector2.INF
	return p

static func _bounds(paths: Array,position: Vector2) -> Rect2:
	var bounds:=Rect2(position,Vector2.ZERO)
	var first:=true
	for path: PackedVector2Array in paths:
		for p in path:
			var absolute:=position+p
			if first:bounds=Rect2(absolute,Vector2.ZERO);first=false
			else:bounds=bounds.expand(absolute)
	return bounds

static func _fits(bounds: Rect2) -> bool:
	return bounds.position.is_finite() and bounds.end.is_finite() and Rect2(14,14,1572,672).encloses(bounds)

static func _valid_id(id: String) -> bool:
	if id.is_empty() or id.length()>100:return false
	for c in id:
		if not c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-:":return false
	return true

static func context(objects: Array) -> Array:
	var output: Array=[]
	for item: Dictionary in objects:
		var p: Vector2=item.position
		var size: Vector2=item.size
		output.append({"id":item.id,"kind":item.get("kind","drawing"),"text":str(item.get("text","")).left(100),"position":[roundi(p.x),roundi(p.y)],"size":[roundi(size.x),roundi(size.y)],"color":item.get("color","#192b39"),"highlighted":item.get("highlighted",false),"label":str(item.get("label","")).left(120),"group":item.get("group",""),"selected":item.get("selected",false),"creation_order":item.get("creation_order",0),"persistent":item.get("persistent",false),"semantic_spec":item.get("semantic_spec",{})})
	return output

## Compile atomically without mutating the existing board or running model code.
static func compile(objects: Array,command: Variant,segment: int,area: Rect2=Layout.CANVAS,blocked: Array=[],text_region: Rect2=Rect2(),prefer_large_semantic: bool=false) -> Dictionary:
	if not command is Dictionary or JSON.stringify(command).length()>18000:return {}
	var op:=str(command.get("op",""))
	var id:=str(command.get("id",""))
	if command.has("retire_ids"):
		# Retire only named, ungrouped, nonpersistent objects before a new
		# drawing. Never discard external ink or modify the input document.
		var requested: Variant=command.retire_ids
		if op!="draw" or not requested is Array or requested.is_empty() or requested.size()>LIMIT:return {}
		var retired: Array[String]=[]
		for raw_id in requested:
			if not raw_id is String or raw_id==id or raw_id in retired:return {}
			var found:=false
			for old: Dictionary in objects:
				if old.id!=raw_id:continue
				if old.get("persistent",false) or not str(old.get("group","")).is_empty() or not area.encloses(_bounds(old.get("paths",[]),old.position)):return {}
				found=true;break
			if not found:return {}
			retired.append(raw_id)
		var clean: Dictionary=command.duplicate(true)
		clean.erase("retire_ids")
		var remaining:=objects.filter(func(old):return old.id not in retired)
		var built:=compile(remaining,clean,segment,area,blocked,text_region,prefer_large_semantic)
		if built.is_empty():return {}
		built.retire_ids=retired
		return built
	if command.has("persistent") and not command.persistent is bool:return {}
	var existing: Dictionary={}
	for item: Dictionary in objects:
		if str(item.id)==id:existing=item;break
	if op=="clear":return {"erase_all":true} if not objects.is_empty() else {}
	if op in ["group","select","move_group","highlight_group","erase_group"]:return _group_edit(objects,command,area,blocked)
	if op=="erase_region":
		var rect: Variant=command.get("rect")
		if not rect is Array or rect.size()!=4:return {}
		var a:=_point([rect[0],rect[1]])
		var b:=_point([rect[2],rect[3]])
		if not a.is_finite() or not b.is_finite():return {}
		var region:=Rect2(a,b-a).abs()
		if not region.has_area():return {}
		return {"region":region} if objects.any(func(item):return region.intersects(Rect2(item.position-item.size*.5,item.size))) else {}
	if not _valid_id(id):return {}
	if op=="erase":return {"object_ids":[id]} if not existing.is_empty() else {}
	if op=="draw" and (not existing.is_empty() or objects.size()>=LIMIT):return {}
	if op in ["replace","move","highlight","point"] and existing.is_empty():return {}
	if op not in ["draw","replace","move","highlight","point"]:return {}
	var item:=existing.duplicate(true)
	if op=="point":return {"item":item,"instant":true}
	if op=="highlight":
		if not command.get("enabled",true) is bool:return {}
		item.highlighted=command.get("enabled",true)
		return {"item":item,"instant":true}
	if op=="move":
		var pos:=_point(command.get("position"))
		if not pos.is_finite() or not _fits(_bounds(item.paths,pos)) or not area.encloses(_bounds(item.paths,pos)):return {}
		if _overlaps(_bounds(item.paths,pos),objects+blocked,[id],str(item.get("group",""))):return {}
		item.position=pos;item.slot=-1
		return {"item":item}
	var color: Variant=command.get("color",existing.get("color","#192b39"))
	var width: Variant=command.get("width",existing.get("width",2.4))
	if not color is String or color.length()!=7 or not color.begins_with("#") or not Color.html_is_valid(color):return {}
	if not _number(width) or float(width)<1. or float(width)>10.:return {}
	var paths: Array[PackedVector2Array]=[]
	var shape:=str(command.get("shape",""))
	var semantic_diagram: Variant=command.get("lesson_diagram","")
	if not semantic_diagram is String:return {}
	var semantic_fields: Array[String]=[]
	for field in ["circuit","graph","comparison"]:
		if command.has(field):semantic_fields.append(field)
	if semantic_fields.size()>1:return {}
	var semantic_kind:=semantic_fields[0] if not semantic_fields.is_empty() else ""
	var is_semantic: bool=not semantic_diagram.is_empty() or not semantic_kind.is_empty()
	if is_semantic and (not shape.is_empty() or command.has("paths") or command.has("text") or command.has("symbol") or command.has("position")):return {}
	if not semantic_kind.is_empty() and not semantic_diagram.is_empty():return {}
	if not shape.is_empty():
		var geometry:=_shape_paths(command,objects)
		if geometry.is_empty():return {}
		command=command.duplicate(true)
		command.paths=geometry
	var pos:=Vector2.ZERO
	var label:=""
	var semantic: Variant=command.get("label",existing.get("label",""))
	if not semantic is String or semantic.length()>120:return {}
	var kind:="drawing"
	if not semantic_kind.is_empty():
		match semantic_kind:
			"circuit":paths=Semantic.circuit(command.circuit)
			"graph":paths=Semantic.graph(command.graph)
			"comparison":paths=Semantic.comparison(command.comparison)
		if paths.is_empty():return {}
	elif not semantic_diagram.is_empty():
		paths=Primitives.lesson_diagram_paths(semantic_diagram)
		if paths.is_empty():return {}
	elif command.has("paths"):
		var raw: Variant=command.paths
		if not raw is Array or raw.is_empty() or raw.size()>32:return {}
		var count:=0
		for line in raw:
			if not line is Array or line.size()<2 or line.size()>128:return {}
			var path:=PackedVector2Array()
			for value in line:
				var p:=_point(value)
				if not p.is_finite():return {}
				path.append(p);count+=1
			paths.append(path)
		if count>384:return {}
		pos=_bounds(paths,Vector2.ZERO).get_center()
		for i in paths.size():
			var relative:=PackedVector2Array()
			for p in paths[i]:relative.append(p-pos)
			paths[i]=relative
	else:
		pos=_point(command.get("position")) if command.has("position") else Vector2.ZERO
		if not pos.is_finite():return {}
		if command.has("symbol"):
			if not command.symbol is String:return {}
			paths=Primitives.symbol(command.symbol)
		else:
			if not command.get("text") is String:return {}
			label=command.text
			var content:=Primitives.for_action({"fact":label})
			kind=content.kind
			paths=content.paths
		if paths.is_empty():return {}
		if command.has("text") and text_region.has_area():
			# A prepared write owns a measured text target. Fit complete glyphs
			# inside both that target and actual arm reach, with ordinary overlap
			# checks still applied below. Never shrink an unreadable note to fit.
			var available:=text_region.intersection(area).grow(-6.)
			var local:=_bounds(paths,Vector2.ZERO)
			if not available.has_area() or not local.has_area():return {}
			var scale_value:=minf(1.45,minf(available.size.x/local.size.x,available.size.y/local.size.y))
			if scale_value<.8:return {}
			var half:=local.size*scale_value*.5
			pos=Vector2(clampf(pos.x,available.position.x+half.x,available.end.x-half.x),clampf(pos.y,available.position.y+half.y,available.end.y-half.y))
			for index in paths.size():
				var fitted:=PackedVector2Array()
				for point in paths[index]:fitted.append((point-local.get_center())*scale_value)
				paths[index]=fitted
		if not command.has("position") and command.get("layout","")!="auto":
			var local:=Layout.ink_bounds(paths)
			pos=Layout.place(local.size,objects+blocked,area,[id])
			if not pos.is_finite():return {}
			for path_index in paths.size():
				var recentered:=PackedVector2Array()
				for point in paths[path_index]:recentered.append(point-local.get_center())
				paths[path_index]=recentered
	var auto_layout: bool=is_semantic or (command.get("layout","")=="auto" and shape!="connect" and str(command.get("group",existing.get("group",""))).is_empty())
	if auto_layout:
		var placed:=_pack(paths,objects+blocked,area,id,prefer_large_semantic and is_semantic)
		if placed.is_empty():return {}
		paths.assign(placed.paths)
		pos=placed.position
	var bounds:=_bounds(paths,pos)
	if not _fits(bounds) or not area.encloses(bounds):return {}
	var group_name:=str(command.get("group",existing.get("group","")))
	if not group_name.is_empty() and not _valid_id(group_name):return {}
	var ignored: Array=[id]
	if shape=="connect":ignored.append(str(command.get("from_id","")));ignored.append(str(command.get("to_id","")))
	if _overlaps(bounds,objects+blocked,ignored,group_name):return {}
	var order:=int(existing.get("creation_order",-1))
	if order<0:
		order=1
		for old: Dictionary in objects:order=maxi(order,int(old.get("creation_order",0))+1)
	item={"id":id,"segment":segment,"slot":-1,"position":pos,"size":bounds.size+Vector2(6,6),"kind":kind,"shape":shape,"text":label,"label":semantic,"paths":paths,"color":color,"width":float(width),"highlighted":bool(existing.get("highlighted",false)),"selected":bool(existing.get("selected",false)),"group":group_name,"creation_order":order,"fact_id":str(existing.get("fact_id","")),"persistent":command.get("persistent",existing.get("persistent",false))}
	if not semantic_kind.is_empty():item.semantic_spec={semantic_kind:command[semantic_kind].duplicate(true)}
	elif not semantic_diagram.is_empty():item.semantic_spec={"lesson_diagram":semantic_diagram}
	return {"item":item}

## Pack a complete sketch atomically: never move individual strokes apart.
static func _pack(paths: Array[PackedVector2Array],objects: Array,area: Rect2,id: String,prefer_large: bool=false) -> Dictionary:
	if paths.is_empty() or not area.has_area():return {}
	var bounds:=_bounds(paths,Vector2.ZERO)
	var center:=bounds.get_center()
	var scales: Array[float]=[1.,.9,.8,.7,.65]
	if prefer_large and bounds.has_area():
		# Fresh standalone question diagrams can use more of the physical
		# writing band. Preserve aspect ratio and the original stroke budget;
		# every candidate still passes the same exact occupancy/reach tests.
		var room:=area.size-Vector2.ONE*(Layout.MARGIN*2.)
		var fit:=minf(2.,minf(room.x/bounds.size.x,room.y/bounds.size.y))
		if fit>1.05:
			scales.push_front(lerpf(1.,fit,.33))
			scales.push_front(lerpf(1.,fit,.67))
			scales.push_front(fit)
	for scale_value: float in scales:
		var scaled: Array[PackedVector2Array]=[]
		for path in paths:
			var stroke:=PackedVector2Array()
			for point in path:stroke.append((point-center)*scale_value)
			scaled.append(stroke)
		var local:=Layout.ink_bounds(scaled)
		var pos:=Layout.place(local.size,objects,area,[id])
		if pos.is_finite() and not _overlaps(_bounds(scaled,pos),objects,[id]):return {"paths":scaled,"position":pos}
	return {}

## Structured helpers compile into the same bounded progressive ink paths as
## arbitrary freehand strokes. No generated expression or script is executed.
static func _shape_paths(command: Dictionary,objects: Array) -> Array:
	var shape:=str(command.get("shape",""))
	var output: Array=[]
	if shape in ["polygon","plot"]:
		var points: Variant=command.get("points")
		if not points is Array or points.size()<(3 if shape=="polygon" else 2) or points.size()>127:return []
		var line: Array=[]
		for value in points:
			if not _point(value).is_finite():return []
			line.append(value.duplicate())
		if shape=="polygon":line.append(line[0].duplicate())
		return [line]
	var a:=Vector2.INF
	var b:=Vector2.INF
	if shape=="connect":
		for item: Dictionary in objects:
			if item.id==command.get("from_id"):a=item.position
			if item.id==command.get("to_id"):b=item.position
	else:
		var rect: Variant=command.get("rect")
		if not rect is Array or rect.size()!=4:return []
		a=_point([rect[0],rect[1]])
		b=_point([rect[2],rect[3]])
	if not a.is_finite() or not b.is_finite() or a.distance_to(b)<1.:return []
	match shape:
		"line","connect":output.append(_coordinates(PackedVector2Array([a,b])))
		"arrow":
			var backwards: Vector2=(a-b).normalized()*minf(24.,a.distance_to(b)*.28)
			output.append(_coordinates(PackedVector2Array([a,b])))
			output.append(_coordinates(PackedVector2Array([b+backwards.rotated(.5),b,b+backwards.rotated(-.5)])))
		"rectangle","table","ellipse":
			var area:=Rect2(a,b-a).abs()
			if area.size.x<4. or area.size.y<4.:return []
			var lo:=area.position
			var hi:=area.end
			if shape=="ellipse":
				var points:=PackedVector2Array()
				for index in 49:
					var angle:=TAU*float(index)/48.
					points.append(area.get_center()+Vector2(cos(angle),sin(angle))*area.size*.5)
				output.append(_coordinates(points))
			else:
				output.append(_coordinates(PackedVector2Array([lo,Vector2(hi.x,lo.y),hi,Vector2(lo.x,hi.y),lo])))
				if shape=="table":
					var rows: Variant=command.get("rows",2)
					var columns: Variant=command.get("columns",2)
					if not _number(rows) or not _number(columns) or float(rows)!=floorf(float(rows)) or float(columns)!=floorf(float(columns)) or rows<1 or rows>8 or columns<1 or columns>8:return []
					for index in range(1,int(rows)):
						var y:=lerpf(lo.y,hi.y,float(index)/float(rows))
						output.append(_coordinates(PackedVector2Array([Vector2(lo.x,y),Vector2(hi.x,y)])))
					for index in range(1,int(columns)):
						var x:=lerpf(lo.x,hi.x,float(index)/float(columns))
						output.append(_coordinates(PackedVector2Array([Vector2(x,lo.y),Vector2(x,hi.y)])))
		_:return []
	return output

static func _coordinates(points: PackedVector2Array) -> Array:
	var result: Array=[]
	for point in points:result.append([point.x,point.y])
	return result

## Validate the complete group edit before returning a replacement snapshot.
## All IDs and offsets are checked before changing any of the original objects.
static func _group_edit(objects: Array,command: Dictionary,area: Rect2=Layout.CANVAS,blocked: Array=[]) -> Dictionary:
	var op:=str(command.op)
	var group_name:=str(command.get("group",""))
	if op!="select" and not _valid_id(group_name):return {}
	var ids: Array=[]
	if op in ["group","select"]:
		var supplied: Variant=command.get("ids")
		if not supplied is Array or supplied.size()>LIMIT or (supplied.is_empty() and op=="group"):return {}
		for id in supplied:
			if not id is String or id in ids or not objects.any(func(item):return item.id==id):return {}
			ids.append(id)
	else:
		for item: Dictionary in objects:
			if item.get("group","")==group_name:ids.append(item.id)
		if ids.is_empty():return {}
	if op=="erase_group":return {"object_ids":ids}
	var delta:=Vector2.ZERO
	if op=="move_group":
		var raw: Variant=command.get("delta")
		if not raw is Array or raw.size()!=2 or not _number(raw[0]) or not _number(raw[1]):return {}
		delta=Vector2(float(raw[0]),float(raw[1]))
		if absf(delta.x)>1560. or absf(delta.y)>660.:return {}
	if op=="highlight_group" and not command.get("enabled",true) is bool:return {}
	var next: Array[Dictionary]=[]
	for original: Dictionary in objects:
		var item:=original.duplicate(true)
		if op=="select":item.selected=item.id in ids
		elif item.id in ids:
			match op:
				"group":item.group=group_name
				"highlight_group":item.highlighted=command.get("enabled",true)
				"move_group":
					var target: Vector2=item.position+delta
					if not _fits(_bounds(item.paths,target)) or not area.encloses(_bounds(item.paths,target)):return {}
					item.position=target;item.slot=-1
		next.append(item)
	if next.is_empty():return {}
	if op=="move_group":
		for item in next:
			if item.id in ids and _overlaps(_bounds(item.paths,item.position),next+blocked,ids):return {}
	return {"items":next,"focus":next[0].position,"instant":op!="move_group","physical_move":op=="move_group"}

static func _overlaps(bounds: Rect2,objects: Array,ignored: Array=[],group_name: String="") -> bool:
	for old: Dictionary in objects:
		if str(old.id) in ignored or (not group_name.is_empty() and old.get("group","")==group_name):continue
		# Automatic packing leaves generous reading margins. An explicitly
		# placed adjacent diagram stroke only needs its actual marker clearance;
		# using those layout margins here rejected a valid 10px connection gap.
		var occupied:=Layout.ink_bounds(old.get("paths",[]),old.position,maxf(2.,float(old.get("width",2.4))*.5+1.))
		if not occupied.has_area():occupied=Layout.object_bounds(old)
		if bounds.grow(6.).intersects(occupied):return true
	return false
