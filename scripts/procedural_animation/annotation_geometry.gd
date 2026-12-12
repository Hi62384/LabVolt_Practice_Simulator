extends RefCounted
## Renderer-generated symbols share their actual screen-oriented text bounds
## with offline readability diagnostics. Rotation moves the anchor, never
## turns a meaningful minus sign into a vertical line.
static func polarity(dimensions: Vector2,value: float,transform: Transform2D,font: Font,pixels: int=24) -> Array:
	var result: Array=[]
	pixels=clampi(pixels,18,48)
	var neutral:=absf(value)<.0001
	var signs: Array=["0","0"] if neutral else ["+","−"] if value>0. else ["−","+"]
	var gain:=minf(transform.x.length(),transform.y.length())
	for index in 2:
		var text:=str(signs[index])
		var width:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1.,pixels).x
		var local:=Vector2(-16. if index==0 else dimensions.x+16.,dimensions.y*.5)
		var upright:=Transform2D(0.,Vector2.ONE*gain,0.,transform*local)
		var baseline:=Vector2(-width*.5,(font.get_ascent(pixels)-font.get_descent(pixels))*.5)
		var rectangle:=Rect2(Vector2(-width*.5,-font.get_height(pixels)*.5),Vector2(width,font.get_height(pixels))).grow(3.)
		result.append({"text":text,"font":pixels,"baseline":baseline,"rect":rectangle,"transform":upright,"color":"e2edf4" if neutral else "ff8184" if text=="+" else "82c8dc","role":"terminal_polarity"})
	return result
