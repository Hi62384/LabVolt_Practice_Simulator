extends RefCounted
## Validated whiteboard edits. Coordinates use the progressive ink canvas.
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
const LIMIT:=24
const SCHEMA:="Board action: {op:'board',command:{op:'draw',id:'unique_id',paths:[[[x,y],[x,y],...],...],color:'#192b39',width:3}}. Paths form arbitrary diagrams, graphs or arrows. Coordinates x=20..1580,y=20..680; at most 32 paths and 384 points. For text or equations use {op:'draw',id:'unique_id',text:'I = V/R',position:[800,500]}; for circuit components use symbol instead of text. Edit an existing ID with op:'move' and position, op:'highlight' and enabled, op:'erase', or op:'replace' with new paths/text/symbol. op:'erase_region' with rect:[x1,y1,x2,y2] erases intersecting objects; op:'clear' deliberately erases everything. For contextual questions, commands:[command,...] may replace command with up to four sequential edits. Optional label describes a diagram. Use only when relevant. Edits wait for any interrupted stroke to finish."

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
		var geometry: Array=[]
		if item.get("kind","")=="drawing":
			for path: PackedVector2Array in item.get("paths",[]):
				var points: Array=[]
				for index in range(0,path.size(),maxi(1,ceili(float(path.size())/12.))):points.append([roundi(p.x+path[index].x),roundi(p.y+path[index].y)])
				geometry.append(points)
				if geometry.size()>=12:break
		output.append({"id":item.id,"kind":item.get("kind","drawing"),"text":str(item.get("text","")).left(100),"position":[roundi(p.x),roundi(p.y)],"size":[roundi(size.x),roundi(size.y)],"color":item.get("color","#192b39"),"highlighted":item.get("highlighted",false),"label":str(item.get("label","")).left(100),"path_samples":geometry})
	return output

## Compile atomically without mutating the existing board or running model code.
static func compile(objects: Array,command: Variant,segment: int) -> Dictionary:
	if not command is Dictionary or JSON.stringify(command).length()>18000:return {}
	var op:=str(command.get("op",""))
	var id:=str(command.get("id",""))
	var existing: Dictionary={}
	for item: Dictionary in objects:
		if str(item.id)==id:existing=item;break
	if op=="clear":return {"erase_all":true} if not objects.is_empty() else {}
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
	if op in ["replace","move","highlight"] and existing.is_empty():return {}
	if op not in ["draw","replace","move","highlight"]:return {}
	var item:=existing.duplicate(true)
	if op=="highlight":
		if not command.get("enabled",true) is bool:return {}
		item.highlighted=command.get("enabled",true)
		return {"item":item,"instant":true}
	if op=="move":
		var pos:=_point(command.get("position"))
		if not pos.is_finite() or not _fits(_bounds(item.paths,pos)):return {}
		item.position=pos;item.slot=-1
		return {"item":item}
	var color: Variant=command.get("color",existing.get("color","#192b39"))
	var width: Variant=command.get("width",existing.get("width",2.4))
	if not color is String or color.length()!=7 or not color.begins_with("#") or not Color.html_is_valid(color):return {}
	if not _number(width) or float(width)<1. or float(width)>10.:return {}
	var paths: Array[PackedVector2Array]=[]
	var pos:=Vector2.ZERO
	var label:=""
	var semantic: Variant=command.get("label",existing.get("label",""))
	if not semantic is String or semantic.length()>120:return {}
	var kind:="drawing"
	if command.has("paths"):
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
		pos=_point(command.get("position"))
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
	var bounds:=_bounds(paths,pos)
	if not _fits(bounds):return {}
	item={"id":id,"segment":segment,"slot":-1,"position":pos,"size":bounds.size+Vector2(6,6),"kind":kind,"text":label,"label":semantic,"paths":paths,"color":color,"width":float(width),"highlighted":false,"fact_id":""}
	return {"item":item}
