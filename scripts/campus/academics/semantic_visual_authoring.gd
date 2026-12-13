extends RefCounted
## Compile small, composable authoring tools into the existing bounded scene
## language. No curriculum facts, narration, or finished lesson templates
## live here. The normal compiler and scientific reviewer still run on the
## exact expanded document that the student will see.
const Document=preload("res://scripts/procedural_animation/document.gd")
const GEOMETRY_FIELDS: Array[String]=["x","y","width","height","rotation","scale","points","progress"]
const POSITION_FIELDS: Array[String]=["x","y","rotation","scale"]

static func _static_route(object: Dictionary) -> bool:
	if object.get("type","") not in ["line","path"]:return false
	for field in ["parent","anchor","follow"]: 
		if object.has(field):return false
	for channel in ["bindings","tracks"]:
		var values: Variant=object.get(channel,{})
		if not values is Dictionary:return false
		for field in GEOMETRY_FIELDS:
			if values.has(field):return false
	if not Document._number(object.get("progress",1.),1.,1.):return false
	# Keep this tool's coordinate conversion explicit; rotating/scaling a
	# source path with an independent transform is not a harmless omission.
	if not Document._number(object.get("rotation",0.),0.,0.) or not Document._number(object.get("scale",1.),1.,1.):return false
	for field in ["x","y"]:
		if not Document._number(object.get(field,0.),-1920.,1920.):return false
	return true

static func _route_points(object: Dictionary) -> Array:
	if not _static_route(object):return []
	if object.type=="path":
		var points: Variant=object.get("points",[])
		if not Document._valid_points(points) or points.size()<2:return []
		return points.duplicate(true)
	if not Document._number(object.get("width",120.),-1920.,1920.) or not Document._number(object.get("height",72.),-1920.,1920.):return []
	var endpoint:=[float(object.get("width",120.)),float(object.get("height",72.))]
	if is_zero_approx(float(endpoint[0])) and is_zero_approx(float(endpoint[1])):return []
	return [[0.,0.],endpoint]

static func bind_routes(scene: Dictionary) -> void:
	if not scene.get("objects") is Array:return
	var routes: Dictionary={}
	for object in scene.objects:
		if not object is Dictionary or not object.get("id") is String:continue
		if routes.has(object.id):
			# Duplicate identities must remain invalid, never pick a winner.
			routes[object.id]={}
		else:routes[object.id]=object
	for particle in scene.objects:
		if not particle is Dictionary or particle.get("type","")!="particles" or particle.get("motion","") not in ["flow","oscillate"]:continue
		if particle.has("points") and (not particle.points is Array or not particle.points.is_empty()):continue
		var source: Dictionary={}
		if particle.has("route"):
			if not particle.route is String:continue
			source=routes.get(particle.route,{})
			# V2 path references are resolved by the compiler and evaluated live.
			if scene.get("version",1)==2 and source.get("type","")=="path":continue
		else:
			# Backward compatibility for a generated particle strip which
			# explicitly repeats the exact origin and displacement of ONE line.
			# Never infer a route from a name or pick between competing wires.
			if not ["x","y","width","height"].all(func(field):return Document._number(particle.get(field),-1920.,1920.)):continue
			var matches: Array=[]
			for object: Dictionary in routes.values():
				if object.get("type","")!="line" or not _static_route(object):continue
				if ["x","y","width","height"].all(func(field):return is_equal_approx(float(particle[field]),float(object.get(field,Document.PROPERTIES[field])))):matches.append(object)
			if matches.size()!=1:continue
			source=matches[0]
		if source.is_empty():continue
		var points:=_route_points(source)
		if points.is_empty():continue
		var compatible:=true
		for field in POSITION_FIELDS:
			var expected: Variant=source.get(field,Document.PROPERTIES[field])
			if particle.has(field) and (not Document._number(particle[field],-1920.,1920.) or not is_equal_approx(float(particle[field]),float(expected))):compatible=false
			for channel in ["bindings","tracks"]:
				var properties: Variant=particle.get(channel,{})
				if not properties is Dictionary or properties.has(field):compatible=false
		for field in ["parent","anchor","follow"]:
			if particle.has(field):compatible=false
		if particle.has("closed") and particle.closed!=source.get("closed",false):compatible=false
		if not compatible:continue
		particle.points=points
		particle.x=source.get("x",0.)
		particle.y=source.get("y",0.)
		particle.closed=source.get("closed",false)
		particle.erase("route")

static func _fit_font(text: String,width: float,maximum: int,minimum: int) -> int:
	for font_size in range(maximum,minimum-1,-1):
		if ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x<=width-4.:return font_size
	return 0

## A local section of a path, not an invented complete electrical circuit.
## Authors choose the carrier, axis, direction/rate, labels and meaning.
## No numerical measurement is implied by the number of illustrated dots.
static func flow_scene(value: Variant) -> Dictionary:
	if not value is Dictionary or not Document._known(value,["axis","motion","carrier","count","rate","caption"]):return {}
	if value.get("axis","horizontal") not in ["horizontal","vertical"] or value.get("motion","flow") not in ["flow","oscillate"] or value.get("carrier") not in ["packet","electron"]:return {}
	if not Document._number(value.get("count",8),2.,24.) or float(value.get("count",8))!=float(int(value.get("count",8))):return {}
	if not Document._number(value.get("rate",.15),-1.,1.) or absf(float(value.get("rate",.15)))<.02:return {}
	var caption: Variant=value.get("caption")
	if not caption is String or caption.strip_edges().is_empty() or caption.length()>64 or "{" in caption or "\n" in caption:return {}
	var font_size:=_fit_font(caption,820.,30,24)
	if font_size==0:return {}
	var vertical: bool=value.get("axis","horizontal")=="vertical"
	var start:=[480.,155.] if vertical else [130.,285.]
	var displacement:=[0.,270.] if vertical else [700.,0.]
	var center:=[float(start[0])+float(displacement[0])*.5,float(start[1])+float(displacement[1])*.5]
	var motion: String=value.get("motion","flow")
	var objects: Array=[
		{"id":"wire","type":"line","x":start[0],"y":start[1],"width":displacement[0],"height":displacement[1],"stroke":8,"color":"82c8dc","layer":0},
		{"id":"counting_point","type":"line","x":center[0]-42. if vertical else center[0],"y":center[1] if vertical else center[1]-42.,"width":84. if vertical else 0.,"height":0. if vertical else 84.,"stroke":4,"color":"ffc671","layer":2},
		{"id":"packets","type":"particles","x":start[0],"y":start[1],"points":[[0.,0.],displacement],"count":int(value.get("count",8)),"motion":motion,"bindings":{"rate":"pace"},"carrier":value.carrier,"radius":9,"color":"46dfc1","layer":1},
		{"id":"caption","type":"text","x":70,"y":125,"font":font_size,"width":820,"text":caption,"color":"e2edf4","layer":3}]
	return {"version":1,"title":"Path flow","duration":12.,"loop":true,"parameters":{"pace":[float(value.get("rate",.15)),-1.,1.]},"objects":objects}

## Lay out an actual ordered process from short author-supplied step labels.
## This is a procedural diagram, not a picture claiming leads are connected.
## A separate circuit element can depict the actual topology if required.
static func procedure_scene(value: Variant) -> Dictionary:
	if not value is Array or value.size()<2 or value.size()>6:return {}
	var height:=minf(68.,(380.-12.*float(value.size()-1))/float(value.size()))
	var gap:=12.
	var start_y:=90.+(380.-(height+gap)*float(value.size())+gap)*.5
	var objects: Array=[]
	for index in value.size():
		var text: Variant=value[index]
		if not text is String or text.strip_edges().is_empty() or text.length()>64 or "{" in text or "\n" in text:return {}
		var label: String="%d. %s"%[index+1,text]
		var font_size:=_fit_font(label,740.,32,24)
		if font_size==0:return {}
		var y:=start_y+float(index)*(height+gap)
		var font: Font=ThemeDB.fallback_font
		var baseline:=y+(height-font.get_height(font_size))*.5+font.get_ascent(font_size)
		objects.append({"id":"card_"+str(index+1),"type":"rectangle","x":90,"y":y,"width":780,"height":height,"fill":"174b60","color":"82c8dc","stroke":2,"layer":0})
		objects.append({"id":"step_"+str(index+1),"type":"text","x":110,"y":baseline,"width":740,"font":font_size,"text":label,"color":"e2edf4","layer":2})
		if index<value.size()-1:
			objects.append({"id":"link_"+str(index+1),"type":"line","x":480,"y":y+height,"width":0,"height":gap,"color":"ffc671","stroke":4,"layer":1})
	return {"version":1,"title":"Ordered procedure","duration":1.,"loop":false,"objects":objects}

static func _numbered_steps(text: String) -> Array:
	var result: Array=[]
	var line_pattern:=RegEx.create_from_string("^([1-6])[.)]?\\s+(.+)$")
	for line in text.split("\n",false):
		var matched:=line_pattern.search(line.strip_edges())
		if matched==null or int(matched.get_string(1))!=result.size()+1:return []
		result.append(matched.get_string(2))
	return result

## Resolve small, unambiguous label collisions without moving the actual
## graph, circuit, component, or motion geometry. All normal validation still
## runs after this bounded normalization. Labels tied to animated or relative
## geometry keep their authored positions.
static func _label_rect(label: Dictionary) -> Rect2:
	var size:=clampi(roundi(float(label.get("font",30.))),18,90)
	var font: Font=ThemeDB.fallback_font
	var width:=minf(float(label.get("width",120.)),font.get_string_size(str(label.get("text","")),HORIZONTAL_ALIGNMENT_LEFT,-1.,size).x)
	return Rect2(float(label.get("x",0.)),float(label.get("y",0.))-font.get_ascent(size),width,font.get_height(size))

static func repair_label_spacing(scene: Dictionary) -> void:
	if not scene.get("objects") is Array:return
	var labels: Array=[]
	for raw in scene.objects:
		if not raw is Dictionary or raw.get("type","")!="text" or not raw.get("text") is String:continue
		if raw.has("origin") or raw.has("pivot") or raw.has("parent") or raw.has("anchor") or raw.has("follow") or raw.has("bindings") or raw.has("tracks") or not Document._number(raw.get("rotation",0.),0.,0.):continue
		if not Document._number(raw.get("x"),-1920.,1920.) or not Document._number(raw.get("y"),-1920.,1920.) or not Document._number(raw.get("font",30.),18.,90.) or not Document._number(raw.get("width",120.),1.,1920.):continue
		labels.append(raw)
	for index in labels.size():
		var label: Dictionary=labels[index]
		var rect:=_label_rect(label)
		var collisions:=labels.slice(0,index).filter(func(other):return Document._intervals_overlap(label,other) and rect.intersects(_label_rect(other)))
		if collisions.is_empty():continue
		var original:=Vector2(float(label.x),float(label.y))
		var size:=float(label.get("font",30.))
		var font: Font=ThemeDB.fallback_font
		var drawn_width:=minf(float(label.get("width",120.)),font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1.,int(size)).x)
		var found:=false
		for distance in [size+5.,size*1.5+5.,size*2.+5.]:
			for offset in [Vector2(0.,distance),Vector2(0.,-distance),Vector2(distance,0.),Vector2(-distance,0.)]:
				var target: Vector2=original+offset
				if target.x<4. or target.x+drawn_width>956. or target.y-font.get_ascent(int(size))<77. or target.y+font.get_descent(int(size))>502.:continue
				var trial:=Rect2(rect.position+offset,rect.size)
				if labels.any(func(other):return not is_same(other,label) and Document._intervals_overlap(label,other) and trial.intersects(_label_rect(other))):continue
				label.x=target.x;label.y=target.y;found=true
				break
			if found:break

## Compose data-driven artwork without asking the provider to calculate
## coordinates. All values, equations and axis units remain author-supplied.
static func plot_scene(value: Variant) -> Dictionary:
	if not value is Dictionary or not Document._known(value,["function","points","x_range","y_range","x_label","y_label","trace_seconds","parameters","plot_style","equal_axes"]):return {}
	for field in ["x_range","y_range"]:
		var bounds: Variant=value.get(field)
		if not bounds is Array or bounds.size()!=2 or not Document._number(bounds[0],-5000.,5000.) or not Document._number(bounds[1],-5000.,5000.) or float(bounds[1])<=float(bounds[0]):return {}
	for field in ["x_label","y_label"]:
		var label: Variant=value.get(field)
		if not label is String or label.strip_edges().is_empty() or label.length()>36 or "\n" in label:return {}
	if value.has("function")==value.has("points"):return {}
	if value.has("function") and (not value.function is String or value.function.is_empty()):return {}
	if value.has("points") and not Document._valid_points(value.points):return {}
	if value.get("plot_style","line") not in ["line","scatter"] or not value.get("equal_axes",false) is bool:return {}
	if not Document._number(value.get("trace_seconds",0.),0.,20.):return {}
	var trace: float=float(value.get("trace_seconds",0.))
	if trace>0. and (trace<1. or value.get("plot_style","line")=="scatter"):return {}
	# A plot is commonly paired with a physical view in a 744px slide cell.
	# Fitting an entire 960px scene into that cell made its 22px tick labels
	# only 17px on the actual board. Reserve larger typography while keeping
	# the curve inside the same logical artwork area. This is presentation
	# scaling, not a change to the author-supplied scientific coordinates.
	var graph: Dictionary={"id":"curve","type":"graph","x":32.,"y":100.,"width":640.,"height":268.,"scale":1.4,"x_min":value.x_range[0],"x_max":value.x_range[1],"y_min":value.y_range[0],"y_max":value.y_range[1],"x_label":value.x_label,"y_label":value.y_label,"color":"46dfc1","stroke":4,"plot_style":value.get("plot_style","line"),"equal_axes":value.get("equal_axes",false)}
	if value.has("function"):graph.function=value.function
	else:graph.points=value.points.duplicate(true)
	if trace>0.:graph.bindings={"progress":"clampf(t/"+str(trace)+",0,1)"}
	var scene: Dictionary={"version":2,"title":"Function and relationship","duration":maxf(4.,trace),"loop":false,"objects":[graph],"parameters":value.get("parameters",{})}
	return scene if Document.compile(scene).get("ok",false) else {}

## Tables for actual comparisons, truth tables and values. Measure every
## cell and retain its text verbatim, rather than clipping or guessing it.
static func table_scene(value: Variant) -> Dictionary:
	if not value is Array or value.size()<2 or value.size()>6:return {}
	if not value[0] is Array or value[0].size()<2 or value[0].size()>5:return {}
	var columns: int=value[0].size()
	var font_size: int=32
	var cell_width: float=840./float(columns)-16.
	for row in value:
		if not row is Array or row.size()!=columns:return {}
		for cell in row:
			if not cell is String or cell.strip_edges().is_empty() or cell.length()>48 or "\n" in cell or "{" in cell:return {}
			var fit: int=_fit_font(cell,cell_width,32,22)
			if fit==0:return {}
			font_size=mini(font_size,fit)
	var height: float=maxf(116.,float(value.size())*maxf(42.,float(font_size)+14.))
	if height>382.:return {}
	var scene: Dictionary={"version":1,"title":"Comparison table","duration":1.,"loop":false,"objects":[{"id":"cells","type":"table","x":60.,"y":290.-height*.5,"width":840.,"height":height,"font":font_size,"color":"e2edf4","stroke":2,"cells":value.duplicate(true)}]}
	return scene if Document.compile(scene).get("ok",false) else {}

static func expand(spec: Dictionary) -> void:
	if not spec.get("elements") is Array:return
	for element in spec.elements:
		if not element is Dictionary:continue
		var scene: Dictionary={}
		var kind:=str(element.get("kind",""))
		if kind=="flow" and Document._known(element,["id","kind","stage","persistent","flow"]):
			scene=flow_scene(element.get("flow"))
		elif kind=="procedure" and Document._known(element,["id","kind","stage","persistent","steps"]):
			scene=procedure_scene(element.get("steps"))
		elif kind=="plot" and Document._known(element,["id","kind","stage","persistent","plot"]):
			scene=plot_scene(element.get("plot"))
		elif kind=="table" and Document._known(element,["id","kind","stage","persistent","cells"]):
			scene=table_scene(element.get("cells"))
		elif kind=="text" and spec.elements.size()==1 and element.get("text") is String and Document._known(element,["id","kind","stage","persistent","text"]):
			# The earlier authoring contract encouraged a plain numbered list.
			# Promote it only when explicitly titled as an ordered procedure.
			var title:=str(spec.get("title","")).to_lower()
			if ["procedure","sequence","routine","steps"].any(func(word):return word in title):
				scene=procedure_scene(_numbered_steps(element.text))
		if not scene.is_empty():
			element.kind="animation"
			element.scene=scene
			for field in ["flow","steps","text","plot","cells"]:element.erase(field)
		if element.get("kind","")=="animation" and element.get("scene") is Dictionary:bind_routes(element.scene)
