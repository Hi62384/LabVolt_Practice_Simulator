extends RefCounted
## The graph's logical canvas mapping, shared by rendering and authored markers.
## Insets reserve axis labels; equal axes expand the numeric range, not pixels.
const INSET:=Vector2(76.,44.)
const RESERVED:=Vector2(94.,112.)
const MINIMUM_PLOT_SIZE:=Vector2(70.,55.)

const LEGEND_HEIGHT:=32.
## Readable educational plots need space for the curve after axis furniture.
## MINIMUM_PLOT_SIZE above remains the legacy renderer's nonempty threshold.
const READABLE_PLOT_SIZE:=Vector2(180.,100.)
const READABLE_FONT:=18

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

static func axis_number(value: float) -> String:
	if value!=0. and (absf(value)<.01 or absf(value)>=100000.):
		var exponent:=floori(log(absf(value))/log(10.))
		return String.num(value/pow(10.,exponent),1)+"e"+str(exponent)
	return String.num(value,3)

## The renderer and diagnostics consume the exact same baseline, alignment,
## font size and ink bounds. Width is a layout reservation, never a claim
## that text beyond it has disappeared. Overflow is reported for repair.
static func text_entry(text: String,position: Vector2,width: float,alignment: HorizontalAlignment,pixels: int,font: Font,role: String) -> Dictionary:
	while pixels>READABLE_FONT and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1.,pixels).x>width:pixels-=1
	var measured:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1.,pixels).x
	var offset:=0.
	if alignment==HORIZONTAL_ALIGNMENT_CENTER:offset=(width-measured)*.5
	elif alignment==HORIZONTAL_ALIGNMENT_RIGHT:offset=width-measured
	var baseline:=position+Vector2(offset,0.)
	return {"text":text,"baseline":baseline,"font":pixels,"rect":Rect2(baseline-Vector2(0.,font.get_ascent(pixels)),Vector2(measured,font.get_height(pixels))),"overflow":measured>width+.5,"role":role,"reserved_width":width}

## Coordinates are relative to the plotting rectangle, as in _graph_body.
## Generated tick labels must not be omitted from collision/readability checks.
static func annotations(item: Dictionary,bounds: Rect2,dimensions: Vector2,font: Font) -> Array:
	var result: Array=[]
	var tick_width:=minf(100.,dimensions.x*.5)
	result.append(text_entry(axis_number(bounds.position.x),Vector2(0.,dimensions.y+26.),tick_width,HORIZONTAL_ALIGNMENT_LEFT,22,font,"x_tick"))
	result.append(text_entry(axis_number(bounds.end.x),Vector2(dimensions.x-tick_width,dimensions.y+26.),tick_width,HORIZONTAL_ALIGNMENT_RIGHT,22,font,"x_tick"))
	result.append(text_entry(axis_number(bounds.end.y),Vector2(-72.,24.),62.,HORIZONTAL_ALIGNMENT_RIGHT,22,font,"y_tick"))
	result.append(text_entry(axis_number(bounds.position.y),Vector2(-72.,dimensions.y),62.,HORIZONTAL_ALIGNMENT_RIGHT,22,font,"y_tick"))
	if dimensions.x>=260.:result.append(text_entry(axis_number(bounds.get_center().x),Vector2(dimensions.x*.5-50.,dimensions.y+26.),100.,HORIZONTAL_ALIGNMENT_CENTER,22,font,"x_tick"))
	if dimensions.y>=160. and not (bounds.position.y<0. and bounds.end.y>0.):result.append(text_entry(axis_number(bounds.get_center().y),Vector2(-72.,dimensions.y*.5+9.),62.,HORIZONTAL_ALIGNMENT_RIGHT,22,font,"y_tick"))
	if bounds.position.y<0. and bounds.end.y>0.:
		var y:=bounds.end.y/bounds.size.y*dimensions.y
		if y>50. and y<dimensions.y-45.:result.append(text_entry("0",Vector2(-44.,y+9.),34.,HORIZONTAL_ALIGNMENT_RIGHT,22,font,"y_tick"))
	if item.has("x_label"):result.append(text_entry(str(item.x_label),Vector2(0.,dimensions.y+61.),dimensions.x,HORIZONTAL_ALIGNMENT_CENTER,24,font,"x_label"))
	if item.has("y_label"):result.append(text_entry(str(item.y_label),Vector2(0.,-15.),dimensions.x,HORIZONTAL_ALIGNMENT_LEFT,24,font,"y_label"))
	return result

static func legend_annotations(peers: Array,dimensions: Vector2,font: Font) -> Array:
	var result: Array=[]
	if peers.is_empty():return result
	var slot:=dimensions.x/float(peers.size())
	for index in peers.size():
		var item: Dictionary=peers[index]
		var x:=float(index)*slot
		var entry:=text_entry(str(item.legend),Vector2(x+24.,-51.),maxf(1.,slot-28.),HORIZONTAL_ALIGNMENT_LEFT,20,font,"legend")
		entry.color=str(item.get("color","e2edf4"));entry.sample=[Vector2(x,-59.),Vector2(x+18.,-59.)];entry.object_id=str(item.id)
		result.append(entry)
	return result
