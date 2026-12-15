extends RefCounted
## Fit the visible ink of a standalone 2D illustration, not its abstract
## recipe rectangle. The scene model, attachments, units and motion stay
## exactly the same. A framing transition never supplies physical credit.
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Layout=preload("res://scripts/procedural_animation/visual_layout.gd")
const REGION:=Rect2(26.,92.,908.,394.)
const FRACTIONS:=[.001,.08,.25,.34,.5,.62,.75,.88,.999]
const MAX_GAIN:=1.7

static func _bounds(player: RefCounted,root: String,begin: float,span: float) -> Rect2:
	var bounds:=Rect2()
	var found:=false
	for fraction in FRACTIONS:
		player.seek(begin+float(fraction)*span)
		var pose: Transform2D=player.object_pose(player.objects[root]).transform
		var inverse:=pose.affine_inverse()
		# Use actual drawn path segments and generated labels (including
		# graph axes and terminal polarity), not transparent carrier routes.
		var state:=Layout.sample(player,Transform2D.IDENTITY,Rect2(-5000.,-5000.,10000.,10000.))
		for row in state.labels+state.shapes+state.graphs:
			var rect: Rect2=inverse*(row.rect as Rect2)
			if not rect.position.is_finite() or not rect.size.is_finite() or not rect.has_area():continue
			bounds=rect if not found else bounds.merge(rect);found=true
	return bounds.grow(8.) if found else Rect2()

static func _transform(view: Dictionary) -> Transform2D:
	return Transform2D(0.,Vector2.ONE*float(view.scale),0.,Vector2(view.x,view.y))

static func _safe(view: Dictionary,bounds: Rect2) -> bool:
	return bounds.has_area() and REGION.grow(.1).encloses(_transform(view)*bounds)

static func _same(a: Dictionary,b: Dictionary) -> bool:
	return absf(float(a.scale)-float(b.scale))<.025 and Vector2(a.x,a.y).distance_to(Vector2(b.x,b.y))<7.

static func _keys(rows: Array,channel: String,span: float) -> Array:
	var keys: Array=[[0.,float(rows[0][channel])]]
	for i in range(1,rows.size()):
		var previous: Dictionary=rows[i-1]
		var next: Dictionary=rows[i]
		var at:=float(i)*span
		if is_equal_approx(float(previous[channel]),float(next[channel])):continue
		if next.get("smooth",false):
			if at>float(keys[-1][0]):keys.append([at,float(previous[channel])])
			keys.append([at+.5,float(next[channel])])
		else:
			if at-.002>float(keys[-1][0]):keys.append([at-.002,float(previous[channel])])
			keys.append([at,float(next[channel])])
	return keys

static func fit(scene: Dictionary,beats: Array,recipes: Dictionary,active: Array,panels: Dictionary,span: float) -> Dictionary:
	var candidates: Array=[]
	for name in recipes:
		if panels[name].tool=="assembly":continue
		# A panel used in a shared view keeps that exact layout.
		if active.any(func(row):return name in row and row.size()!=1):continue
		candidates.append(name)
	if candidates.is_empty():return {"ok":true,"scene":scene,"views":[]}
	var player:=Player.new()
	if not player.load_scene(scene):return {"ok":false}
	var updated:=scene.duplicate(true)
	var views: Array=[]
	for name in candidates:
		var root: String=recipes[name].root
		var rows: Array=[]
		var changed:=false
		for i in beats.size():
			var begin:=float(i)*span
			player.seek(begin+.002)
			var group: Dictionary=player.objects[root]
			var baseline: Dictionary={"scale":player.property(group,"scale"),"x":player.property(group,"x"),"y":player.property(group,"y")}
			if name not in active[i]:
				rows.append(rows[-1].duplicate(true) if not rows.is_empty() else baseline)
				continue
			var bounds:=_bounds(player,root,begin,span)
			var view:=baseline.duplicate(true)
			view.bounds=bounds
			if bounds.has_area():
				var gain:=minf(MAX_GAIN,minf(REGION.size.x/bounds.size.x,REGION.size.y/bounds.size.y))
				# Only enlarge; never shrink already-readable artwork.
				if gain>=1.035:
					var position:=REGION.get_center()-bounds.get_center()*gain
					view.scale=gain;view.x=position.x;view.y=position.y
			if not rows.is_empty() and name in active[i-1]:
				var prior: Dictionary=rows[-1]
				if _same(view,prior) and _safe(prior,bounds):
					for key in ["x","y","scale"]:view[key]=prior[key]
				elif _safe(prior,bounds) and _safe(view,prior.get("bounds",Rect2())):view.smooth=true
			if not _same(view,baseline):changed=true
			rows.append(view)
		if not changed:continue
		for item: Dictionary in updated.objects:
			if item.id!=root:continue
			for channel in ["x","y","scale"]:
				var frames:=_keys(rows,channel,span)
				item[channel]=frames[0][1]
				if frames.size()>1:item.get_or_add("tracks",{})[channel]=frames
				else:item.get("tracks",{}).erase(channel)
				if item.get("track_easing",{}).has(channel):item.track_easing.erase(channel)
			break
		for i in rows.size():
			if name not in active[i]:continue
			var row: Dictionary=rows[i]
			views.append({"panel":name,"root":root,"beat":i+1,"scale":snappedf(float(row.scale),.001),"smooth":row.get("smooth",false),"presentation_only":true})
	return {"ok":true,"scene":updated,"views":views,"policy":"Sample actual visible ink and generated text; enlarge standalone planar artwork, hold stable framing, interpolate only inside shared safe bounds. No physical-motion credit."}
