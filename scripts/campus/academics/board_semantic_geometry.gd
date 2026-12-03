extends RefCounted
## Educational geometry from a bounded declarative description. The author
## supplies circuit topology or numerical data, never board pixel coordinates.
const P=preload("res://scripts/campus/academics/board_primitives.gd")
const Layout=preload("res://scripts/campus/academics/board_layout.gd")
const PARTS:=["resistor","capacitor","inductor","source","battery","ammeter","voltmeter","switch","diode","wire"]
const CIRCUIT_ROW_SPACING:=100.

static func _circuit_layout(branches: Array) -> Dictionary:
	var max_parts:=1
	for branch: Dictionary in branches:max_parts=maxi(max_parts,branch.get("parts",[]).size())
	var span:=maxf(200.,float(max_parts)*126.)
	var top:=-float(branches.size()-1)*CIRCUIT_ROW_SPACING*.5
	return {"span":span,"left":-span*.5,"right":span*.5,"top":top,"bottom":-top}

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value))<=1.e12

static func _label_valid(value: Variant) -> bool:
	return value is String and value.length()<=18 and (value.is_empty() or P.can_write_text(value))

static func _line(paths: Array[PackedVector2Array],a: Vector2,b: Vector2) -> void:
	if a.distance_squared_to(b)>.0001:paths.append(PackedVector2Array([a,b]))

static func _label(paths: Array[PackedVector2Array],value: String,center: Vector2,scale_value: float,max_width: float=100.) -> void:
	if value.is_empty():return
	var ink:=P.text_paths(value,true)
	var bounds:=Layout.ink_bounds(ink,Vector2.ZERO,0.)
	var factor:=minf(scale_value,max_width/maxf(1.,bounds.size.x))
	for path: PackedVector2Array in ink:
		var placed:=PackedVector2Array()
		for point in path:placed.append(center+(point-bounds.get_center())*factor)
		paths.append(placed)

## A circuit is an ordered list of branches sharing exactly two named rails.
## Each branch is an ordered series chain, optionally with intermediate nodes
## and one current direction arrow. There are no inferred wire junctions.
static func circuit(spec: Variant) -> Array[PackedVector2Array]:
	var paths: Array[PackedVector2Array]=[]
	if not spec is Dictionary:return paths
	var terminals: Variant=spec.get("terminals")
	var branches: Variant=spec.get("branches")
	if not terminals is Array or terminals.size()!=2 or not branches is Array or branches.is_empty() or branches.size()>4:return paths
	if not _label_valid(terminals[0]) or not _label_valid(terminals[1]) or terminals[0].is_empty() or terminals[1].is_empty() or terminals[0]==terminals[1]:return paths
	var names: Dictionary={}
	names[terminals[0]]=true;names[terminals[1]]=true
	for branch in branches:
		if not branch is Dictionary:return []
		var parts: Variant=branch.get("parts")
		var nodes: Variant=branch.get("nodes",[])
		if not parts is Array or parts.is_empty() or parts.size()>4 or not nodes is Array or (not nodes.is_empty() and nodes.size()!=parts.size()-1):return []
		if not _label_valid(branch.get("current","")) or not branch.get("reverse",false) is bool:return []
		for node in nodes:
			if not _label_valid(node) or node.is_empty() or names.has(node):return []
			names[node]=true
		for part in parts:
			if not part is Dictionary or part.get("kind","") not in PARTS or not _label_valid(part.get("label","")) or not part.get("reverse",false) is bool:return []
	var layout:=_circuit_layout(branches)
	var span: float=layout.span
	var left: float=layout.left
	var right: float=layout.right
	var top: float=layout.top
	var bottom: float=layout.bottom
	_line(paths,Vector2(left,top),Vector2(left,bottom))
	_line(paths,Vector2(right,top),Vector2(right,bottom))
	_label(paths,terminals[0],Vector2(left-28.,top),.75,48.)
	_label(paths,terminals[1],Vector2(right+28.,top),.75,48.)
	for row in branches.size():
		var branch: Dictionary=branches[row]
		var parts: Array=branch.parts
		var nodes: Array=branch.get("nodes",[])
		var y: float=top+CIRCUIT_ROW_SPACING*float(row)
		var step:=span/float(parts.size())
		paths.append(_dot(Vector2(left,y)))
		paths.append(_dot(Vector2(right,y)))
		for index in parts.size():
			var part: Dictionary=parts[index]
			var a:=Vector2(left+step*float(index),y)
			var b:=a+Vector2(step,0.)
			var center:=(a+b)*.5
			var kind:=str(part.kind)
			var reverse: bool=part.get("reverse",false)
			if kind=="wire":
				_line(paths,a,b)
			elif kind in ["battery","source"]:
				_line(paths,a,center-Vector2(10.,0.));_line(paths,center+Vector2(10.,0.),b)
				var first:=11. if reverse else 22.
				var second:=22. if reverse else 11.
				_line(paths,center+Vector2(-10.,-first),center+Vector2(-10.,first))
				_line(paths,center+Vector2(10.,-second),center+Vector2(10.,second))
			elif kind in ["ammeter","voltmeter"]:
				_line(paths,a,center-Vector2(20.,0.));_line(paths,center+Vector2(20.,0.),b)
				var circle:=PackedVector2Array()
				for n in 33:circle.append(center+Vector2.from_angle(TAU*float(n)/32.)*20.)
				paths.append(circle)
				_label(paths,"A" if kind=="ammeter" else "V",center,.65,30.)
			else:
				# Intrinsic symbol endpoints are +/-145. Fit their entire
				# geometry inside the slot so labels and adjacent parts stay separate.
				for raw: PackedVector2Array in P.symbol(kind):
					var ink:=PackedVector2Array()
					for point in raw:ink.append(center+Vector2(point.x*step/290.*(-1. if reverse else 1.),point.y*.45))
					paths.append(ink)
			_label(paths,str(part.get("label","")),center+Vector2(0.,-28.),.62,step-12.)
			if index<nodes.size():
				paths.append(_dot(b))
				_label(paths,str(nodes[index]),b+Vector2(0.,26.),.52,65.)
		var current:=str(branch.get("current",""))
		if not current.is_empty():
			var head:=Vector2(left+34.,y+23.)
			var tail:=Vector2(left+8.,y+23.)
			if branch.get("reverse",false):
				var swap:=head;head=tail;tail=swap
			_line(paths,tail,head)
			var back:=(tail-head).normalized()*7.
			paths.append(PackedVector2Array([head+back.rotated(.55),head,head+back.rotated(-.55)]))
			_label(paths,current,Vector2(left+53.,y+25.),.48,34.)
	return paths

## Stable references use exactly the same source coordinates as circuit().
## Labels are aliases; canonical part/branch IDs remain unambiguous when two
## components legitimately have the same displayed value.
static func circuit_regions(spec: Dictionary) -> Dictionary:
	var branches: Array=spec.get("branches",[])
	if branches.is_empty() or circuit(spec).is_empty():return {}
	var layout:=_circuit_layout(branches)
	var left: float=layout.left
	var right: float=layout.right
	var top: float=layout.top
	var regions: Dictionary={}
	var aliases: Dictionary={}
	var terminals: Array=spec.terminals
	regions[str(terminals[0])]=Rect2(left-52.,top-18.,60.,float(layout.bottom)-top+36.)
	regions[str(terminals[1])]=Rect2(right-8.,top-18.,60.,float(layout.bottom)-top+36.)
	for row in branches.size():
		var branch: Dictionary=branches[row]
		var parts: Array=branch.parts
		var nodes: Array=branch.get("nodes",[])
		var y:=top+CIRCUIT_ROW_SPACING*float(row)
		var step:=float(layout.span)/float(parts.size())
		regions["branch_%d"%row]=Rect2(left-4.,y-8.,float(layout.span)+8.,16.)
		for index in parts.size():
			var region:=Rect2(left+step*float(index)+5.,y-43.,step-10.,65.)
			regions["part_%d_%d"%[row,index]]=region
			var label:=str(parts[index].get("label",""))
			if not label.is_empty():
				if aliases.has(label):aliases[label]=null
				else:aliases[label]=region
			if index<nodes.size():regions[str(nodes[index])]=Rect2(left+step*float(index+1)-25.,y-8.,50.,46.)
		var current:=str(branch.get("current",""))
		if not current.is_empty():
			var region:=Rect2(left+3.,y+13.,75.,28.)
			regions["current_%d"%row]=region
			if aliases.has(current):aliases[current]=null
			else:aliases[current]=region
	for label in aliases:
		if aliases[label]!=null and not regions.has(label):regions[label]=aliases[label]
	return regions

static func _dot(center: Vector2) -> PackedVector2Array:
	return PackedVector2Array([center+Vector2(-2.,0.),center+Vector2(2.,0.),center,center+Vector2(0.,-2.),center+Vector2(0.,2.)])

## Graph values are numerical coordinates in the labelled mathematical
## domain, not drawing pixels. Reject values outside the declared axes.
static func graph(spec: Variant) -> Array[PackedVector2Array]:
	var paths: Array[PackedVector2Array]=[]
	if not spec is Dictionary:return paths
	var x_range: Variant=spec.get("x_range")
	var y_range: Variant=spec.get("y_range")
	var series: Variant=spec.get("series")
	if not x_range is Array or x_range.size()!=2 or not y_range is Array or y_range.size()!=2 or not series is Array or series.is_empty() or series.size()>2:return paths
	for value in x_range+y_range:
		if not _number(value):return []
	var xmin:=float(x_range[0]);var xmax:=float(x_range[1])
	var ymin:=float(y_range[0]);var ymax:=float(y_range[1])
	if xmax<=xmin or ymax<=ymin:return []
	if not _label_valid(spec.get("x_label","")) or not _label_valid(spec.get("y_label","")):return []
	var rect:=Rect2(-190.,-58.,380.,116.)
	var axis_x:=lerpf(rect.position.x,rect.end.x,clampf((0.-xmin)/(xmax-xmin),0.,1.))
	var axis_y:=lerpf(rect.end.y,rect.position.y,clampf((0.-ymin)/(ymax-ymin),0.,1.))
	_line(paths,Vector2(rect.position.x,axis_y),Vector2(rect.end.x,axis_y))
	_line(paths,Vector2(axis_x,rect.position.y),Vector2(axis_x,rect.end.y))
	_label(paths,str(spec.get("x_label","")),Vector2(rect.end.x+25.,axis_y),.65,48.)
	_label(paths,str(spec.get("y_label","")),Vector2(axis_x,rect.position.y-17.),.65,72.)
	for value in [xmin,xmax]:
		var x:=lerpf(rect.position.x,rect.end.x,(float(value)-xmin)/(xmax-xmin))
		_line(paths,Vector2(x,axis_y-4.),Vector2(x,axis_y+4.))
		_label(paths,str(value),Vector2(x,axis_y+15.),.48,65.)
	for value in [ymin,ymax]:
		var y:=lerpf(rect.end.y,rect.position.y,(float(value)-ymin)/(ymax-ymin))
		_line(paths,Vector2(axis_x-4.,y),Vector2(axis_x+4.,y))
		_label(paths,str(value),Vector2(axis_x-27.,y),.48,48.)
	for raw in series:
		if not raw is Dictionary or not raw.get("points") is Array or raw.points.size()<2 or raw.points.size()>128 or not _label_valid(raw.get("label","")):return []
		var curve:=PackedVector2Array()
		for point in raw.points:
			if not point is Array or point.size()!=2 or not _number(point[0]) or not _number(point[1]):return []
			var x:=float(point[0]);var y:=float(point[1])
			if x<xmin or x>xmax or y<ymin or y>ymax:return []
			curve.append(Vector2(lerpf(rect.position.x,rect.end.x,(x-xmin)/(xmax-xmin)),lerpf(rect.end.y,rect.position.y,(y-ymin)/(ymax-ymin))))
		paths.append(curve)
		_label(paths,str(raw.get("label","")),curve[-1]+Vector2(0.,-14.),.58,80.)
	return paths

static func comparison(spec: Variant) -> Array[PackedVector2Array]:
	var paths: Array[PackedVector2Array]=[]
	if not spec is Array or spec.is_empty() or spec.size()>4 or not spec[0] is Array:return paths
	var columns: int=spec[0].size()
	if columns<2 or columns>4:return paths
	for row in spec:
		if not row is Array or row.size()!=columns:return []
		for cell in row:
			if not _label_valid(cell) or cell.is_empty():return []
	var cell_size:=Vector2(125.,38.)
	var origin:=-Vector2(columns,spec.size())*cell_size*.5
	for x in columns+1:_line(paths,origin+Vector2(x*cell_size.x,0.),origin+Vector2(x*cell_size.x,spec.size()*cell_size.y))
	for y in spec.size()+1:_line(paths,origin+Vector2(0.,y*cell_size.y),origin+Vector2(columns*cell_size.x,y*cell_size.y))
	for y in spec.size():
		for x in columns:
			_label(paths,str(spec[y][x]),origin+Vector2(x+.5,y+.5)*cell_size,.75,cell_size.x-12.)
	return paths
