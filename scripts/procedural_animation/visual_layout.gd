extends RefCounted
## Offline layout evidence and bounded deterministic label placement.
## Uses the production poses and shared generated graph text, never runs
## a collision solver in the rendering loop, and never reduces text size.
const Graph=preload("res://scripts/procedural_animation/graph_geometry.gd")
const Annotations=preload("res://scripts/procedural_animation/annotation_geometry.gd")
const Layout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const Motion=preload("res://scripts/procedural_animation/motion_math.gd")
const SpatialLayout=preload("res://scripts/procedural_animation/semantic_spatial_layout.gd")
const LABEL_TYPES:=["text","equation","value"]
const MAX_ISSUES:=80
const MAX_REPAIR_LABELS:=16
const MAX_REPAIR_SAMPLES:=25

static func _rect_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])

static func _area(polygon: PackedVector2Array) -> float:
	var twice:=0.
	for index in polygon.size():twice+=polygon[index].cross(polygon[(index+1)%polygon.size()])
	return absf(twice)*.5

static func overlap(a: Dictionary,b: Dictionary) -> float:
	if not (a.rect as Rect2).intersects(b.rect):return 0.
	var area:=0.
	for polygon: PackedVector2Array in Geometry2D.intersect_polygons(a.polygon,b.polygon):area+=_area(polygon)
	return area

static func _clipping(player: RefCounted,item: Dictionary,mapping: Transform2D,allowed: Rect2) -> Rect2:
	var id:=str(item.get("parent",""))
	while not id.is_empty():
		var group: Dictionary=player.objects[id]
		if group.has("clip"):
			var values: Array=group.clip
			var region:=Rect2(float(values[0]),float(values[1]),float(values[2]),float(values[3]))
			var transform: Transform2D=mapping*player.camera_transform()*player.object_pose(group).transform
			allowed=allowed.intersection(transform*region)
		id=str(group.get("parent",""))
	return allowed

static func _label(id: String,owner: String,rect: Rect2,transform: Transform2D,font_pixels: float,kind: String,text: String="") -> Dictionary:
	return {"id":id,"owner":owner,"rect":transform*rect,"polygon":transform*_rect_polygon(rect),"font_pixels":font_pixels,"kind":kind,"text":text}

static func _caption(player: RefCounted,text: String) -> String:
	for index in player.compiled.names.size():
		var id: String=player.compiled.names[index]
		text=text.replace("{"+id+"}",player.formatted_value(float(player.inputs[index]),2))
	return text

static func _text_region(text: String,baseline: Vector2,size: int,font: Font,outline: float,transform: Transform2D) -> PackedVector2Array:
	if text.is_empty():return PackedVector2Array()
	var rect:=Rect2(baseline-Vector2(0.,font.get_ascent(size)),Vector2(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1.,size).x,font.get_height(size))).grow(outline)
	return transform*_rect_polygon(rect)

## Match the separate draw_string calls, including partial text reveals.
## A value's caption and digits do not fill the blank space between them.
static func _text_regions(player: RefCounted,item: Dictionary,transform: Transform2D,font: Font) -> Array:
	var regions: Array=[]
	var outline:=float(item.get("outline_width",0.))
	var size:=clampi(roundi(player.property(item,"font")),18 if item.type=="value" else 13,90)
	var caption:=_caption(player,str(item.get("text","")))
	if item.type=="value":
		if not caption.is_empty():regions.append(_text_region(caption,Vector2(0.,-size-12.),maxi(18,roundi(size*.67)),font,outline,transform))
		var number: String=player.formatted_value(player.property(item,"value"),int(item.get("precision",2)),float(item.get("zero_tolerance",0.)))
		if not str(item.get("unit","")).is_empty():number+=" "+str(item.unit)
		regions.append(_text_region(number,Vector2.ZERO,size,font,outline,transform))
	else:
		caption=caption.substr(0,ceili(caption.length()*clampf(player.property(item,"progress"),0.,1.)))
		if not caption.is_empty():regions.append(_text_region(caption,Vector2.ZERO,size,font,outline,transform))
	return regions

static func _polarity_ink(entry: Dictionary,font: Font) -> PackedVector2Array:
	# The renderer emits one upright +, minus or zero. Its raster metrics
	# exclude unused line height and background padding near the terminal.
	var server: TextServer=TextServerManager.get_primary_interface()
	var size:=int(entry.font)
	for rid: RID in font.get_rids():
		var glyph:=server.font_get_glyph_index(rid,size,str(entry.text).unicode_at(0),0)
		if glyph==0:continue
		var offset:=server.font_get_glyph_offset(rid,Vector2i(size,0),glyph)
		var extent:=server.font_get_glyph_size(rid,Vector2i(size,0),glyph)
		if extent.x>0. and extent.y>0.:
			return (entry.transform as Transform2D)*_rect_polygon(Rect2((entry.baseline as Vector2)+offset,extent).grow(1.))
	return (entry.transform as Transform2D)*_rect_polygon(entry.rect)

static func _clip_owner(player: RefCounted,item: Dictionary) -> String:
	if item.has("route"):return _clip_owner(player,player.objects[item.route])
	var id:=str(item.get("parent",""))
	while not id.is_empty():
		var group: Dictionary=player.objects[id]
		if group.has("clip"):return id
		id=str(group.get("parent",""))
	return ""

static func _clip_polygons(player: RefCounted,item: Dictionary,mapping: Transform2D,allowed: Rect2) -> Array:
	var clips: Array=[_rect_polygon(allowed)]
	var id:=str(item.get("parent",""))
	while not id.is_empty():
		var group: Dictionary=player.objects[id]
		if group.has("clip"):
			var values: Array=group.clip
			var transform: Transform2D=mapping*player.camera_transform()*player.object_pose(group).transform
			clips.append(transform*_rect_polygon(Rect2(float(values[0]),float(values[1]),float(values[2]),float(values[3]))))
		id=str(group.get("parent",""))
	return clips

static func _polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var rect:=Rect2(polygon[0],Vector2.ZERO)
	for point in polygon:rect=rect.expand(point)
	return rect

static func _append_polygon(shapes: Array,id: String,polygon: PackedVector2Array,transform: Transform2D,crop: Rect2,clips: Array) -> void:
	var transformed:=transform*polygon
	if not crop.intersects(_polygon_bounds(transformed)):return
	var visible: Array=[transformed]
	for clip: PackedVector2Array in clips:
		var next: Array=[]
		for region: PackedVector2Array in visible:next.append_array(Geometry2D.intersect_polygons(region,clip))
		visible=next
		if visible.is_empty():return
	for region: PackedVector2Array in visible:
		if region.size()>=3:shapes.append({"id":id,"rect":_polygon_bounds(region),"polygon":region,"kind":"stroke"})

static func _append_segment(shapes: Array,id: String,from: Vector2,to: Vector2,width: float,transform: Transform2D,crop: Rect2,clips: Array) -> void:
	if from.is_equal_approx(to):return
	var normal:=(to-from).normalized().orthogonal()*width*.5
	_append_polygon(shapes,id,PackedVector2Array([from+normal,to+normal,to-normal,from-normal]),transform,crop,clips)

## CanvasItem.draw_dashed_line uses 12px aligned dashes in the renderer.
## Its endpoint dashes absorb the alignment remainder; each path segment
## starts a fresh pattern. Restrict enumeration to the visible crop first.
static func _append_dashes(shapes: Array,id: String,from: Vector2,to: Vector2,width: float,transform: Transform2D,crop: Rect2,clips: Array) -> void:
	var length:=from.distance_to(to)
	if length<12.:
		_append_segment(shapes,id,from,to,width,transform,crop,clips)
		return
	var steps:=ceili(length/12.)
	if steps%2==0:steps-=1
	var direction:=(to-from)/length
	var offset:=(length-float(steps)*12.)*.5
	var local_crop: Rect2=transform.affine_inverse()*crop
	var low:=INF;var high:=-INF
	for point in _rect_polygon(local_crop.grow(width*.5)):
		var distance: float=(point-from).dot(direction)
		low=minf(low,distance);high=maxf(high,distance)
	var first:=maxi(0,floori((low-offset)/24.)-1)
	var last:=mini((steps-1)/2,ceili((high-offset)/24.)+1)
	for index in range(first,last+1):
		var start:=from if index==0 else from+direction*(offset+float(index)*24.)
		var end:=to if index==(steps-1)/2 else from+direction*(offset+float(index)*24.+12.)
		_append_segment(shapes,id,start,end,width,transform,crop,clips)

static func _append_trace(shapes: Array,id: String,points: PackedVector2Array,width: float,dashed: bool,transform: Transform2D,crop: Rect2,clips: Array) -> void:
	for index in range(1,points.size()):
		if dashed:_append_dashes(shapes,id,points[index-1],points[index],width,transform,crop,clips)
		else:_append_segment(shapes,id,points[index-1],points[index],width,transform,crop,clips)

static func _ink_overlap(label: Dictionary,shape: Dictionary) -> float:
	if not (label.rect as Rect2).intersects(shape.rect):return 0.
	# Separate clipping surfaces are separate native draw passes. Only infer
	# masking when their relative draw order is actually known.
	if label.get("opaque_background",false) and label.get("clip_owner","")==shape.get("clip_owner","") and int(label.get("draw_index",-1))>int(shape.get("draw_index",-1)):return 0.
	var area:=0.
	for region: PackedVector2Array in label.get("ink_regions",[label.polygon]):
		for polygon: PackedVector2Array in Geometry2D.intersect_polygons(region,shape.polygon):area+=_area(polygon)
	return area

static func _root_id(id: String,objects: Dictionary) -> String:
	var result:=id
	while not str(objects[result].get("parent","")).is_empty():result=str(objects[result].parent)
	return result

## A single exact evaluator sample, reusable by native frame metadata.
## No pixels are inferred to be unoccluded; native render evidence is separate.
static func sample(player: RefCounted,mapping: Transform2D,allowed: Rect2) -> Dictionary:
	var labels: Array=[];var shapes: Array=[];var graphs: Array=[]
	var native_callout_issues: Array=[]
	var units: Dictionary={};var seen_planes: Array=[]
	var draw_order: Dictionary={};var clip_owners: Dictionary={}
	var font: Font=ThemeDB.fallback_font
	for item: Dictionary in player.ordered:
		draw_order[item.id]=draw_order.size();clip_owners[item.id]=_clip_owner(player,item)
		if item.type in ["group","camera"] or not player.visible_at_time(item):continue
		var pose: Dictionary=player.object_pose(item)
		var ink:=Color(str(item.get("color","e2edf4")))
		if float(pose.alpha)*ink.a<.15:continue
		var transform: Transform2D=mapping*player.camera_transform()*(pose.transform as Transform2D)
		var local: Rect2=player.visual_bounds(item)
		var rect: Rect2=transform*local
		var crop:=_clipping(player,item,mapping,allowed)
		if not crop.intersects(rect.grow(1.)):continue
		var id:=str(item.id)
		if item.type in LABEL_TYPES:
			var pixels: float=player.property(item,"font")*minf(transform.x.length(),transform.y.length())
			var entry:=_label(id,id,local,transform,pixels,"authored",str(item.get("text","")))
			entry.allowed=crop;entry.transform=transform
			if not player.compiled.notation.has(id):
				entry.ink_regions=_text_regions(player,item,transform,font)
				entry.opaque_background=item.has("label_background") and Color(str(item.get("label_background","00000000"))).a*float(pose.alpha)>=.999 and float(item.get("label_padding",4.))>=float(item.get("outline_width",0.))
			entry.shift_basis=Transform2D.IDENTITY
			if not item.has("anchor") and not item.has("follow") and item.has("parent"):
				var parent_transform: Transform2D=player.object_pose(player.objects[item.parent]).transform
				entry.shift_basis=mapping*player.camera_transform()*parent_transform
			else:entry.shift_basis=mapping*player.camera_transform()
			labels.append(entry)
			continue
		units[_root_id(id,player.objects)]=true
		if item.type=="spatial":
			var layout:=SpatialLayout.callout_layout(player,id,font)
			native_callout_issues.append_array(layout.issues)
			for entry: Dictionary in layout.entries:
				var generated:=_label(entry.id,id,entry.rect,transform,float(entry.font)*minf(transform.x.length(),transform.y.length()),"native_callout",entry.text)
				generated.allowed=crop
				generated.ink_regions=entry.lines.map(func(row):return transform*_rect_polygon(row.rect))
				labels.append(generated)
		if item.type=="component" and item.get("symbol","") in ["ac_source","battery"] and (item.has("polarity") or item.get("bindings",{}).has("polarity") or item.get("tracks",{}).has("polarity")):
			var entries:=Annotations.polarity(Vector2(player.property(item,"width"),player.property(item,"height")),player.property(item,"polarity"),transform,font,roundi(player.property(item,"font",24.)))
			for index in entries.size():
				var entry: Dictionary=entries[index]
				var generated:=_label(id+"::polarity::"+str(index),id,entry.rect,entry.transform,float(entry.font)*(entry.transform as Transform2D).x.length(),"terminal_polarity",str(entry.text))
				generated.allowed=crop;generated.opaque_background=float(pose.alpha)>=.999
				generated.ink_regions=[_polarity_ink(entry,font)];labels.append(generated)
		if item.type=="graph":
			var dims:=Vector2(player.property(item,"width"),player.property(item,"height"))
			var size:=Graph.plot_size(dims,item.has("legend"))
			var bounds:=Rect2(player.property(item,"x_min"),player.property(item,"y_min"),player.property(item,"x_max")-player.property(item,"x_min"),player.property(item,"y_max")-player.property(item,"y_min"))
			bounds=Graph.effective_bounds(bounds,size,bool(item.get("equal_axes",item.has("x_function"))))
			var plot_transform:=transform.translated_local(Graph.inset(item.has("legend")))
			var key: Array=[transform,bounds,size]
			var first:=key not in seen_planes
			if first:
				seen_planes.append(key)
				graphs.append({"id":id,"plot_pixels":Vector2(size.x*transform.x.length(),size.y*transform.y.length()),"rect":plot_transform*Rect2(Vector2.ZERO,size),"polygon":plot_transform*_rect_polygon(Rect2(Vector2.ZERO,size)),"allowed":crop})
				var text_entries:=Graph.annotations(item,bounds,size,font)
				if item.has("legend"):
					var peers: Array=[]
					for other: Dictionary in player.ordered:
						if other.type!="graph" or not other.has("legend") or not player.visible_at_time(other):continue
						var other_pose: Dictionary=player.object_pose(other)
						if float(other_pose.alpha)<.15 or not (other_pose.transform as Transform2D).is_equal_approx(pose.transform):continue
						var other_size:=Graph.plot_size(Vector2(player.property(other,"width"),player.property(other,"height")),true)
						var other_bounds:=Rect2(player.property(other,"x_min"),player.property(other,"y_min"),player.property(other,"x_max")-player.property(other,"x_min"),player.property(other,"y_max")-player.property(other,"y_min"))
						other_bounds=Graph.effective_bounds(other_bounds,other_size,bool(other.get("equal_axes",other.has("x_function"))))
						if other_size.is_equal_approx(size) and other_bounds.is_equal_approx(bounds):peers.append(other)
					text_entries.append_array(Graph.legend_annotations(peers,size,font))
				for index in text_entries.size():
					var entry: Dictionary=text_entries[index]
					var generated:=_label(id+"::"+str(entry.role)+"::"+str(index),id,entry.rect,plot_transform,float(entry.font)*minf(transform.x.length(),transform.y.length()),str(entry.role),str(entry.text))
					generated.overflow=entry.overflow;generated.allowed=crop;labels.append(generated)
			# Plot ink is sampled as narrow segment polygons, not a solid box;
			# an annotation in empty graph space is not automatically an error.
			if item.has("function") or item.has("model") or item.has("points") or item.has("data_series"):
				var previous:=Vector2.INF
				var from: float=player.property(item,"u_min" if item.has("x_function") else "x_min")
				var to: float=player.property(item,"u_max" if item.has("x_function") else "x_max")
				var points:=PackedVector2Array()
				if item.has("data_series"):points=player.live_series.get(item.data_series,PackedVector2Array())
				elif item.has("points"):
					for value: Array in item.points:points.append(Vector2(float(value[0]),float(value[1])))
				else:
					# Match the renderer's 97 source samples and index-based
					# reveal. Unrevealed ink must not obstruct an earlier label.
					for index in 97:points.append(player.sample_point(id,lerpf(from,to,float(index)/96.)))
				var progress:=clampf(player.property(item,"progress"),0.,1.)
				for index in mini(points.size(),ceili(progress*maxi(0,points.size()-1))+1):
					var value: Vector2=points[index]
					if not value.is_finite() or not bounds.grow(.00001).has_point(value):previous=Vector2.INF;continue
					var local_pixel:=Vector2((value.x-bounds.position.x)/bounds.size.x,(bounds.end.y-value.y)/bounds.size.y)*size
					var pixel: Vector2=plot_transform*local_pixel
					if item.get("plot_style","line")=="scatter":
						var radius:=maxf(2.5,player.property(item,"stroke"))
						var polygon:=PackedVector2Array()
						for edge in 16:polygon.append(plot_transform*(local_pixel+Vector2.from_angle(TAU*float(edge)/16.)*radius))
						shapes.append({"id":id,"rect":plot_transform*Rect2(local_pixel-Vector2.ONE*radius,Vector2.ONE*radius*2.),"polygon":polygon,"kind":"graph_curve"})
					elif previous.is_finite():
						var normal:=(pixel-previous).normalized().orthogonal()*maxf(1.,player.property(item,"stroke")*minf(transform.x.length(),transform.y.length())*.5)
						var polygon:=PackedVector2Array([previous+normal,pixel+normal,pixel-normal,previous-normal])
						var segment:=Rect2(previous,Vector2.ZERO).expand(pixel).grow(normal.length())
						shapes.append({"id":id,"rect":segment,"polygon":polygon,"kind":"graph_curve"})
					previous=pixel
			continue
		if item.type=="arrow":
			var endpoint:=Vector2(player.property(item,"width"),player.property(item,"height"))*clampf(player.property(item,"progress"),0.,1.)
			var geometry:=Motion.arrow_geometry(Vector2.ZERO,endpoint,player.property(item,"stroke"))
			if geometry.is_empty():continue
			for polygon: PackedVector2Array in [geometry.head,geometry.shaft]:
				if polygon.size()>=3:shapes.append({"id":id,"rect":rect,"polygon":transform*polygon,"kind":"arrow"})
		elif item.type in ["line","path"]:
			var points:=PackedVector2Array()
			if item.type=="line":points=PackedVector2Array([Vector2.ZERO,Vector2(player.property(item,"width"),player.property(item,"height"))*clampf(player.property(item,"progress"),0.,1.)])
			else:
				var raw: PackedVector2Array=player.morph_points(id,item.get("easing","smooth")) if player.compiled.morph_tracks.has(id) else player.path_geometry(id).points
				var canvas: Script=load("res://scripts/procedural_animation/canvas.gd")
				points=canvas.traced_points(raw,player.path_reveal_progress(item))
			var stroke:=clampf(player.property(item,"stroke"),.5,80. if player.scene.get("version",1)==2 else 20.)
			var outline:=float(item.get("outline_width",0.))
			var clips:=_clip_polygons(player,item,mapping,allowed)
			var width:=stroke
			if Color(str(item.get("outline_color","0b2030"))).a*float(pose.alpha)>=.15:width+=outline*2.
			_append_trace(shapes,id,points,width,bool(item.get("dash",false)),transform,crop,clips)
			if item.type=="path" and item.get("arrowhead",false) and points.size()>1:
				var geometry:=Motion.arrow_geometry(points[-2],points[-1],stroke)
				if not geometry.is_empty():
					_append_polygon(shapes,id,geometry.head,transform,crop,clips)
					if width>stroke:
						var edge: PackedVector2Array=geometry.head.duplicate();edge.append(edge[0])
						_append_trace(shapes,id,edge,outline*2.,false,transform,crop,clips)
		else:shapes.append({"id":id,"rect":rect,"polygon":transform*_rect_polygon(local),"kind":"body"})
	for label: Dictionary in labels:label.draw_index=draw_order[label.owner];label.clip_owner=clip_owners[label.owner]
	for shape: Dictionary in shapes:shape.draw_index=draw_order[shape.id];shape.clip_owner=clip_owners[shape.id]
	return {"labels":labels,"shapes":shapes,"graphs":graphs,"semantic_units":units.keys(),"scene_time":player.clock,"native_callout_issues":native_callout_issues}

static func _issue(code: String,field: String,message: String,at: float,actual: Variant=null,severity: String="error") -> Dictionary:
	return {"category":"layout","code":code,"severity":severity,"field":field,"object_id":field.split("::")[0],"message":message,"scene_time":at,"actual":actual,"repair_scope":["x","y","anchor","tracks","bindings","parent","composition"]}

static func _record(issues: Array,seen: Dictionary,issue: Dictionary) -> void:
	var key:=str(issue.code)+":"+str(issue.field)
	if seen.has(key) or issues.size()>=MAX_ISSUES:return
	seen[key]=true;issues.append(issue)

static func sample_issues(state: Dictionary,minimum_font: float=18.) -> Array:
	var issues: Array=[];var seen: Dictionary={}
	var labels: Array=state.labels
	var at:=float(state.scene_time)
	for issue: Dictionary in state.get("native_callout_issues",[]):_record(issues,seen,_issue(issue.code,issue.id,issue.message,at))
	for label: Dictionary in labels:
		if float(label.font_pixels)<minimum_font-.1:_record(issues,seen,_issue("rendered_text_size",str(label.id),"Text is below the minimum readable size after all display transforms.",at,{"font_pixels":label.font_pixels,"minimum":minimum_font}))
		if not (label.allowed as Rect2).grow(1.).encloses(label.rect):_record(issues,seen,_issue("label_clipping",str(label.id),"Visible text clips outside the artwork or its parent clipping region.",at))
		if label.get("overflow",false):_record(issues,seen,_issue("graph_annotation_overflow",str(label.id),"Generated graph text exceeds its reserved axis or legend area; allocate a larger graph or shorten the label.",at))
	for i in labels.size():
		for j in range(i+1,labels.size()):
			var area:=overlap(labels[i],labels[j])
			if area>4.:_record(issues,seen,_issue("label_overlap",str(labels[i].id)+" / "+str(labels[j].id),"Visible label ink overlaps another label, including generated graph ticks and units.",at,{"overlap_pixels":area,"a":labels[i].id,"b":labels[j].id}))
	for graph: Dictionary in state.graphs:
		var plot: Vector2=graph.plot_pixels
		if plot.x<Graph.READABLE_PLOT_SIZE.x or plot.y<Graph.READABLE_PLOT_SIZE.y:_record(issues,seen,_issue("graph_plot_size",str(graph.id),"The actual graph plotting area is too small after axis/legend margins and presentation scaling.",at,{"plot_pixels":[plot.x,plot.y],"minimum":[Graph.READABLE_PLOT_SIZE.x,Graph.READABLE_PLOT_SIZE.y]}))
	for label: Dictionary in labels:
		var obstruction: Dictionary={}
		for shape: Dictionary in state.shapes:
			if shape.kind=="body" or shape.id==label.owner:continue
			var area:=_ink_overlap(label,shape)
			# The tolerance applies to an object's whole visible stroke. A
			# densely sampled curve must not hide behind tiny individual pieces.
			if area>0.:obstruction[shape.id]=float(obstruction.get(shape.id,0.))+area
		for id in obstruction:
			if float(obstruction[id])>4.:_record(issues,seen,_issue("label_ink_obstruction",str(label.id)+" / "+str(id),"A visible line, path, arrow or plotted curve passes through text.",at,{"label":label.id,"geometry":id,"overlap_pixels":obstruction[id]}))
	return issues

static func report(scene: Dictionary,viewport_size: Vector2=Vector2(960.,427.),options: Dictionary={}) -> Dictionary:
	var player_script: Script=load("res://scripts/procedural_animation/playback.gd")
	var document_script: Script=load("res://scripts/procedural_animation/document.gd")
	var player: RefCounted=player_script.new()
	if not player.load_scene(scene):return {"ok":false,"status":"unavailable","issues":[],"sample_count":0,"reason":"Scene does not compile for layout sampling."}
	if not viewport_size.is_finite() or viewport_size.x<1. or viewport_size.y<1.:return {"ok":false,"status":"unavailable","issues":[],"sample_count":0,"reason":"Actual viewport dimensions must be finite and positive."}
	var mapping:=Layout.transform(Rect2(Vector2.ZERO,viewport_size),true)
	var allowed:=mapping*Layout.FOCUSED_SOURCE
	var issues: Array=[];var seen: Dictionary={};var samples: Array=[]
	var minimum_font:=clampf(float(options.get("minimum_font_pixels",18.)),12.,32.)
	var times: Array=document_script.layout_sample_times(player.scene)
	for at in times:
		player.seek(float(at))
		var state:=sample(player,mapping,allowed)
		for issue: Dictionary in sample_issues(state,minimum_font):_record(issues,seen,issue)
		var smallest:=INF
		for label: Dictionary in state.labels:smallest=minf(smallest,float(label.font_pixels))
		samples.append({"scene_time":at,"visible_labels":state.labels.size(),"semantic_units":state.semantic_units.size(),"minimum_font_pixels":smallest if is_finite(smallest) else null,"graphs":state.graphs.map(func(graph):return {"id":graph.id,"plot_pixels":[graph.plot_pixels.x,graph.plot_pixels.y]})})
	return {"ok":not issues.any(func(issue):return issue.severity=="error"),"status":"sampled","issues":issues,"sample_count":times.size(),"viewport_pixels":[viewport_size.x,viewport_size.y],"samples":samples,"limitations":"Bounded evaluator samples, actual font metrics, transformed text regions and revealed line/path/graph segments. Opaque label masking is inferred only within the same native drawing surface. Does not prove all continuous states, exact glyph pixels, stroke joins, 3D occlusion or semantic recognizability."}

static func _translated(entry: Dictionary,delta: Vector2) -> Dictionary:
	var result:=entry.duplicate()
	result.rect=(entry.rect as Rect2);result.rect.position+=delta
	var polygon: PackedVector2Array=entry.polygon.duplicate()
	for index in polygon.size():polygon[index]+=delta
	result.polygon=polygon
	if entry.has("ink_regions"):
		result.ink_regions=[]
		for region: PackedVector2Array in entry.ink_regions:
			var shifted:=region.duplicate()
			for index in shifted.size():shifted[index]+=delta
			result.ink_regions.append(shifted)
	return result

static func _placement_cost(id: String,states: Array,delta: Vector2) -> float:
	var cost:=0.
	for state: Dictionary in states:
		for entry: Dictionary in state.labels:
			if entry.id!=id:continue
			var shift: Vector2=(entry.shift_basis as Transform2D).basis_xform(delta)
			var moved:=_translated(entry,shift)
			if not (entry.allowed as Rect2).grow(1.).encloses(moved.rect):cost+=100000.+(moved.rect as Rect2).get_area()-(moved.rect as Rect2).intersection(entry.allowed).get_area()
			for other: Dictionary in state.labels:
				if other.id!=id:cost+=overlap(moved,other)*10.
			for shape: Dictionary in state.shapes:
				# Keep labels out of visible strokes. A labeled physical
				# object can intentionally contain text; never infer otherwise.
				if shape.kind in ["arrow","graph_curve","stroke"] and shape.id!=entry.owner:cost+=_ink_overlap(moved,shape)*5.
	return cost

static func _shift_channel(item: Dictionary,channel: String,amount: float) -> void:
	if is_zero_approx(amount):return
	if item.get("bindings",{}).has(channel):item.bindings[channel]="("+str(item.bindings[channel])+")+("+str(amount)+")"
	elif item.get("tracks",{}).has(channel):
		for point: Array in item.tracks[channel]:point[1]=float(point[1])+amount
	else:item[channel]=float(item.get(channel,0.))+amount

static func _position_dependency(scene: Dictionary,id: String) -> bool:
	# A label may be an explicitly measured point or an attachment target.
	# Moving it then changes physical meaning and needs a coherent semantic
	# repair instead of an automatic cosmetic offset.
	for item: Dictionary in scene.objects:
		if item.get("parent","")==id or item.get("anchor",{}).get("to","")==id or item.get("follow",{}).get("path","")==id:return true
		if item.has("connection"):
			for endpoint: Dictionary in [item.connection.from,item.connection.to]:
				if endpoint.object==id:return true
	for measurement: Dictionary in scene.get("measurements",[]):
		if measurement.get("type","") in ["distance","angle"] and (measurement.get("source","")==id or measurement.get("target","")==id):return true
	for relation: Dictionary in scene.get("relations",[]):
		for side in ["source","target"]:
			var reference: Variant=relation.get(side,{})
			if reference is Dictionary and reference.get("object","")==id and str(reference.get("channel","")) not in ["value","alpha","progress"]:return true
	return false

## Preserve anchor, bindings, keyframe easing and mathematical state. One
## constant offset is chosen across the full sampled trajectory, so labels
## never jump between candidate positions while the animation plays.
static func repair_labels(scene: Dictionary) -> Dictionary:
	var player_script: Script=load("res://scripts/procedural_animation/playback.gd")
	var document_script: Script=load("res://scripts/procedural_animation/document.gd")
	var player: RefCounted=player_script.new()
	if not player.load_scene(scene):return {"ok":false,"scene":scene,"repairs":[],"reason":"Scene must compile before annotation placement."}
	var canonical: Dictionary=player.scene.duplicate(true)
	var mapping:=Transform2D.IDENTITY
	var allowed:=Layout.FOCUSED_SOURCE
	var times: Array=document_script.layout_sample_times(canonical)
	var selected: Array=[]
	for index in mini(MAX_REPAIR_SAMPLES,times.size()):selected.append(times[roundi(float(index)*float(times.size()-1)/float(maxi(1,mini(MAX_REPAIR_SAMPLES,times.size())-1)))])
	var states: Array=[]
	for at in selected:player.seek(float(at));states.append(sample(player,mapping,allowed))
	var repairs: Array=[];var examined:=0
	for item: Dictionary in canonical.objects:
		if item.type not in LABEL_TYPES:continue
		if _position_dependency(canonical,str(item.id)):continue
		examined+=1
		if examined>MAX_REPAIR_LABELS:break
		var id:=str(item.id)
		var original:=_placement_cost(id,states,Vector2.ZERO)
		if original<=4.:continue
		var best:=Vector2.ZERO;var best_cost:=original
		# Nearby alternatives first. The stable order breaks ties reproducibly.
		for radius in [28.,56.,92.,140.]:
			for direction in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2(-1.,-1.),Vector2(1.,-1.),Vector2(-1.,1.),Vector2(1.,1.)]:
				var delta: Vector2=direction*float(radius)
				var cost:=_placement_cost(id,states,delta)
				if cost<best_cost-.01:best=delta;best_cost=cost
			if best_cost<=4.:break
		# An incomplete relocation can create a different obstruction. Only
		# accept a candidate that resolves all sampled collisions/clipping.
		if best.is_zero_approx() or best_cost>4.:continue
		_shift_channel(item,"x",best.x);_shift_channel(item,"y",best.y)
		for state: Dictionary in states:
			for index in state.labels.size():
				var entry: Dictionary=state.labels[index]
				if entry.id==id:state.labels[index]=_translated(entry,(entry.shift_basis as Transform2D).basis_xform(best))
		repairs.append({"code":"stable_annotation_offset","object_id":id,"field":"position","offset":[best.x,best.y],"sample_count":states.size(),"reason":"One stable offset clears sampled label/stroke collisions and clipping; anchor, motion/easing, formula relationships and font size are preserved."})
	var checked: Dictionary=document_script.compile(canonical)
	if not checked.ok:return {"ok":false,"scene":scene,"repairs":[],"reason":"Proposed annotation offset did not compile; original scene retained."}
	return {"ok":true,"scene":checked.scene,"repairs":repairs,"sample_count":states.size()}
