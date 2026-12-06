extends RefCounted
## The graph's logical canvas mapping, shared by rendering and authored markers.
## Insets reserve axis labels; equal axes expand the numeric range, not pixels.
const INSET:=Vector2(76.,44.)
const RESERVED:=Vector2(94.,112.)
const MINIMUM_PLOT_SIZE:=Vector2(70.,55.)

const LEGEND_HEIGHT:=32.

static func inset(legend: bool=false) -> Vector2:
	return INSET+Vector2(0.,LEGEND_HEIGHT if legend else 0.)

static func plot_size(dimensions: Vector2,legend: bool=false) -> Vector2:
	return dimensions-RESERVED-Vector2(0.,LEGEND_HEIGHT if legend else 0.)

static func effective_bounds(bounds: Rect2,size: Vector2,equal_axes: bool=false) -> Rect2:
	if not equal_axes or size.x<=0. or size.y<=0.:return bounds
	var units_per_pixel:=maxf(bounds.size.x/size.x,bounds.size.y/size.y)
	var equal_size:=size*units_per_pixel
	return Rect2(bounds.get_center()-equal_size*.5,equal_size)

static func point(item: Dictionary,value: Vector2) -> Vector2:
	var size:=plot_size(Vector2(float(item.get("width",120.)),float(item.get("height",72.))),item.has("legend"))
	var bounds:=Rect2(float(item.get("x_min",-6.28)),float(item.get("y_min",-1.5)),float(item.get("x_max",6.28))-float(item.get("x_min",-6.28)),float(item.get("y_max",1.5))-float(item.get("y_min",-1.5)))
	bounds=effective_bounds(bounds,size,bool(item.get("equal_axes",item.has("x_function"))))
	if bounds.size.x<=0. or bounds.size.y<=0.:return Vector2.INF
	var position:=Vector2(float(item.get("x",0.)),float(item.get("y",0.)))+inset(item.has("legend"))
	return position+Vector2((value.x-bounds.position.x)/bounds.size.x,(bounds.end.y-value.y)/bounds.size.y)*size
