extends RefCounted
## Broad-contact whiteboard erasure. A bounded serpentine sweep is computed
## from occupied area, not handwriting length. Geometry is clipped only
## when an explicit region is committed; animation masks the cached ink.
const Layout=preload("res://scripts/campus/academics/board_layout.gd")
const FOOTPRINT:=Vector2(96.,80.)
const WALK_PIXELS_PER_SECOND:=225.
const VERTICAL_PIXELS_PER_SECOND:=420.

static func bounds(item: Dictionary) -> Rect2:
	var ink:=Layout.ink_bounds(item.get("paths",[]),item.position,maxf(8.,float(item.get("width",2.4))*.5+5.))
	if not ink.has_area():ink=Rect2(item.position-item.size*.5,item.size)
	return ink

static func duration(rect: Rect2) -> float:
	var rows:=maxi(1,ceili(rect.size.y/FOOTPRINT.y))
	var lane_height:=rect.size.y/float(rows)
	var pass_seconds:=maxf(.55,maxf(0.,rect.size.x-FOOTPRINT.x)/WALK_PIXELS_PER_SECOND)
	return rows*pass_seconds+(rows-1)*lane_height/VERTICAL_PIXELS_PER_SECOND

static func sample(rect: Rect2,progress: float) -> Dictionary:
	var rows:=maxi(1,ceili(rect.size.y/FOOTPRINT.y))
	var lane_height:=rect.size.y/float(rows)
	var pass_seconds:=maxf(.55,maxf(0.,rect.size.x-FOOTPRINT.x)/WALK_PIXELS_PER_SECOND)
	var transfer:=lane_height/VERTICAL_PIXELS_PER_SECOND
	var elapsed:=clampf(progress,0.,1.)*duration(rect)
	var row:=mini(rows-1,floori(elapsed/(pass_seconds+transfer)))
	var local:=elapsed-row*(pass_seconds+transfer)
	var ratio:=clampf(local/pass_seconds,0.,1.)
	var reverse:=row%2==1
	var half_width:=minf(FOOTPRINT.x*.5,rect.size.x*.5)
	var x:=lerpf(rect.position.x+half_width,rect.end.x-half_width,1.-ratio if reverse else ratio)
	var top:=rect.position.y+row*lane_height
	var bottom:=top+lane_height
	var y:=top+lane_height*.5
	if row<rows-1 and local>pass_seconds:y+=lane_height*clampf((local-pass_seconds)/maxf(transfer,.001),0.,1.)
	var cut:=clampf(x+(-half_width if reverse else half_width),rect.position.x,rect.end.x)
	if progress>=1.:cut=rect.position.x if reverse else rect.end.x
	return {"point":Vector2(x,y),"top":top,"bottom":bottom,"cut":cut,"reverse":reverse}

## Return the parametric interval of the segment inside the rectangular wipe.
## A missing or tangent intersection does not remove a nonzero stroke.
static func _inside_interval(a: Vector2,b: Vector2,rect: Rect2) -> Vector2:
	var delta:=b-a
	var lo:=0.
	var hi:=1.
	for axis in 2:
		if absf(delta[axis])<.00001:
			if a[axis]<rect.position[axis] or a[axis]>rect.end[axis]:return Vector2.INF
			continue
		var t0: float=(rect.position[axis]-a[axis])/delta[axis]
		var t1: float=(rect.end[axis]-a[axis])/delta[axis]
		lo=maxf(lo,minf(t0,t1));hi=minf(hi,maxf(t0,t1))
		if hi<=lo:return Vector2.INF
	return Vector2(lo,hi)

## Clip centerlines at the rectangle boundary, keeping connected outside
## pieces and stable object IDs. No work proportional to stroke length is
## performed per animation frame.
static func outside(paths: Array,rect: Rect2) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array]=[]
	for path: PackedVector2Array in paths:
		var run:=PackedVector2Array()
		for i in range(1,path.size()):
			var a:=path[i-1]
			var b:=path[i]
			var interval:=_inside_interval(a,b,rect)
			if not interval.is_finite():
				if run.is_empty():run.append(a)
				run.append(b)
				continue
			if interval.x>0.:
				if run.is_empty():run.append(a)
				run.append(_boundary(a,b,interval.x,rect))
			if run.size()>=2:result.append(run)
			run=PackedVector2Array()
			if interval.y<1.:
				run.append(_boundary(a,b,interval.y,rect));run.append(b)
		if run.size()>=2:result.append(run)
	return result

## Snap only the coordinate that actually lies on the clipping boundary.
## Vector2 stores single-precision coordinates in the standard Godot build.
static func _boundary(a: Vector2,b: Vector2,t: float,rect: Rect2) -> Vector2:
	var point:=a.lerp(b,t)
	for axis in 2:
		if absf(point[axis]-rect.position[axis])<.0001:point[axis]=rect.position[axis]
		elif absf(point[axis]-rect.end[axis])<.0001:point[axis]=rect.end[axis]
	return point
