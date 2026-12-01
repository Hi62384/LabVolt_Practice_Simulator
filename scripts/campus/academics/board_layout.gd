extends RefCounted
## Shared physical-whiteboard packing. All bounds are measured in canvas pixels;
## no page is resized according to an estimate of the remaining board height.
const CANVAS:=Rect2(20,20,1560,660)
const MARGIN:=12.0

static func ink_bounds(paths: Array,position: Vector2=Vector2.ZERO,padding: float=MARGIN) -> Rect2:
	var bounds:=Rect2()
	var found:=false
	for path: PackedVector2Array in paths:
		for point in path:
			if not found:bounds=Rect2(position+point,Vector2.ZERO);found=true
			else:bounds=bounds.expand(position+point)
	return bounds.grow(padding) if found else Rect2()

static func object_bounds(item: Dictionary) -> Rect2:
	var position: Vector2=item.get("position",Vector2.ZERO)
	var paths: Array=item.get("paths",[])
	if not paths.is_empty():return ink_bounds(paths,position,maxf(MARGIN,float(item.get("width",2.4))*.5+4.))
	var size: Vector2=item.get("size",Vector2.ZERO)
	return Rect2(position-size*.5,size)

static func occupied(objects: Array,ignored: Array=[]) -> Array[Rect2]:
	var output: Array[Rect2]=[]
	for item: Dictionary in objects:
		if str(item.get("id","")) in ignored:continue
		var bounds:=object_bounds(item)
		if bounds.has_area():output.append(bounds)
	return output

## Exact rectangle subtraction keeps multiple usable areas, including beside
## existing notes. At most four pieces are produced per intersecting rectangle.
static func free_rectangles(objects: Array,area: Rect2=CANVAS,ignored: Array=[]) -> Array[Rect2]:
	var free: Array[Rect2]=[]
	area=area.intersection(CANVAS)
	if area.has_area():free.append(area)
	for obstacle in occupied(objects,ignored):
		var next: Array[Rect2]=[]
		for rect in free:
			var cut:=rect.intersection(obstacle)
			if not cut.has_area():next.append(rect);continue
			for piece in [Rect2(rect.position,Vector2(rect.size.x,cut.position.y-rect.position.y)),
				Rect2(Vector2(rect.position.x,cut.end.y),Vector2(rect.size.x,rect.end.y-cut.end.y)),
				Rect2(Vector2(rect.position.x,cut.position.y),Vector2(cut.position.x-rect.position.x,cut.size.y)),
				Rect2(Vector2(cut.end.x,cut.position.y),Vector2(rect.end.x-cut.end.x,cut.size.y))]:
				if piece.has_area():next.append(piece)
		free=next
	return free

static func place(size: Vector2,objects: Array,area: Rect2=CANVAS,ignored: Array=[]) -> Vector2:
	if not size.is_finite() or size.x<=0. or size.y<=0.:return Vector2.INF
	# Candidate edges, rather than a scan grid, cannot overlook a narrow but
	# genuinely sufficient gap. Sort in natural top-to-bottom reading order.
	var xs: Array[float]=[area.position.x]
	var ys: Array[float]=[area.position.y]
	var obstacles:=occupied(objects,ignored)
	for rect in obstacles:
		if rect.end.x>=area.position.x and rect.end.x<=area.end.x:xs.append(ceilf(rect.end.x)+1.)
		if rect.end.y>=area.position.y and rect.end.y<=area.end.y:ys.append(ceilf(rect.end.y)+1.)
	xs.sort();ys.sort()
	for y in ys:
		for x in xs:
			var candidate:=Rect2(Vector2(x,y),size)
			if not area.encloses(candidate) or not CANVAS.encloses(candidate):continue
			if obstacles.any(func(rect):return candidate.intersects(rect)):continue
			return candidate.get_center()
	return Vector2.INF

static func fits(bounds: Rect2,objects: Array,ignored: Array=[],area: Rect2=CANVAS) -> bool:
	if not area.encloses(bounds) or not CANVAS.encloses(bounds):return false
	return not occupied(objects,ignored).any(func(rect):return bounds.intersects(rect))

static func largest_free(objects: Array,minimum: Vector2=Vector2(360,180)) -> Rect2:
	var result:=Rect2()
	for rect in free_rectangles(objects):
		if rect.size.x<minimum.x or rect.size.y<minimum.y:continue
		if rect.get_area()>result.get_area():result=rect
	return result

## Font metrics, including wide glyphs and explicit newlines, determine pages.
## The renderer uses exactly these prewrapped lines at this unchanged font size.
static func text_pages(text: String,font: Font,font_size: int,width: float,lines_per_page: int) -> Array[String]:
	var lines: Array[String]=[]
	for paragraph in text.split("\n",true):
		var line:=""
		for word in paragraph.split(" ",false):
			var next:=word if line.is_empty() else line+" "+word
			if font.get_string_size(next,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x<=width:line=next;continue
			if not line.is_empty():lines.append(line);line=""
			if font.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x<=width:line=word;continue
			# A URL or long token still remains complete over consecutive lines.
			for character in word:
				if not line.is_empty() and font.get_string_size(line+character,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>width:lines.append(line);line=""
				line+=character
		if not line.is_empty():lines.append(line)
		elif paragraph.is_empty():lines.append("")
	var pages: Array[String]=[]
	var capacity:=maxi(1,lines_per_page)
	for offset in range(0,lines.size(),capacity):pages.append("\n".join(lines.slice(offset,offset+capacity)))
	return pages
