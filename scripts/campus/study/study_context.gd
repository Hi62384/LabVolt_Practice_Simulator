extends RefCounted
## Every active document page has a stable (item, page) address. The host
## requests bounded page batches; no local file paths or hidden tabs are sent.
const Documents=preload("res://scripts/campus/items/printed_document_store.gd")
const Coverage=preload("res://scripts/ui/paper_workspace/PaperStrokeCoverage.cs")
const BATCH:=4
const MAX_IMAGE:=160000
const MAX_TEXT:=12000
const MAX_MANIFEST:=16
const MAX_PAGES:=100
const PAGE_KINDS:=["paper","notebook","document","browser"]

static func valid_manifest(raw: Variant) -> bool:
	if not raw is Array or raw.size()>MAX_MANIFEST:return false
	var seen: Dictionary={}
	for item in raw:
		if not item is Dictionary or item.size()>6:return false
		if not item.get("id") is String or not Documents.valid_uid(item.id) or seen.has(item.id):return false
		if item.get("kind") not in PAGE_KINDS or not item.get("name") is String or item.name.length()>80:return false
		if not item.get("pages") is int or item.pages<1 or item.pages>MAX_PAGES:return false
		if not item.get("current") is int or item.current<1 or item.current>item.pages:return false
		if item.kind=="browser" and item.pages!=1:return false
		if not item.get("authored") is Array or item.authored.size()>MAX_PAGES:return false
		for page in item.authored:
			if not page is int or page<1 or page>item.pages:return false
		seen[item.id]=true
	return true

static func page_numbers(question: String) -> Array[int]:
	var out: Array[int]=[]
	var regex:=RegEx.new()
	regex.compile("(?i)\\bpages?\\s+(\\d{1,3})(?:\\s*(?:-|–|to|through)\\s*(\\d{1,3}))?")
	for match in regex.search_all(question):
		var first:=int(match.get_string(1))
		var last:=first if match.get_string(2).is_empty() else int(match.get_string(2))
		for page in range(mini(first,last),maxi(first,last)+1):
			if page not in out:out.append(page)
	return out

static func item_reference(title: String) -> String:
	return "@" + JSON.stringify(title)

static func _matches(pattern: String, text: String) -> bool:
	var regex := RegEx.new()
	regex.compile(pattern)
	return regex.search(text) != null

static func plan(manifest: Array,question: String,scan_all: bool=true,focused_id := "") -> Array:
	if not valid_manifest(manifest):
		return []
	var lower := question.to_lower()
	var numbers := page_numbers(question)
	if _matches(r"\bfirst page\b",lower) and 1 not in numbers:numbers.append(1)
	if _matches(r"\blast page\b",lower):numbers.append(-1)
	var current_only := _matches(r"\b(?:current|this|visible) page\b",lower)
	var specific_problem := _matches(r"\b(?:(?:first|second|third|next|last|this) (?:question|problem|exercise)|(?:question|problem|exercise) (?:#\s*)?\d+)\b",lower)
	var at_start := _matches(r"\b(?:first (?:question|problem|exercise)|(?:question|problem|exercise) (?:#\s*)?1)\b",lower)
	var wide := scan_all and not current_only and not specific_problem and _matches(r"\b(?:all pages|every page|entire|whole|throughout|summari[sz]e|review|compare)\b",lower)
	var named := []
	var quoted := _matches(r'@"',lower)
	for item in manifest:
		var name: String = str(item.name).to_lower()
		var stem := name.get_basename()
		if item_reference(name) in lower or (not quoted and ((name.length()>=3 and name in lower) or (stem.length()>=3 and stem in lower))):
			named.append(item)
	if quoted and named.is_empty():
		return []
	var candidates := named
	if candidates.is_empty():
		var desk_reference := _matches(r"\b(?:this|the|my|open|attached) (?:document|notes|paper|notebook|file|browser|worksheet|assignment|handout|pdf)\b",lower)
		if numbers.is_empty() and not desk_reference and not specific_problem and not current_only and not _matches(r"\b(?:all|every) pages\b",lower):
			return []
		candidates = manifest.duplicate()
		var source_kind := "browser" if _matches(r"\bbrowser\b",lower) else "document" if specific_problem or _matches(r"\b(?:document|file|pdf|worksheet|handout|assignment)\b",lower) else ""
		if not source_kind.is_empty():
			var filtered := candidates.filter(func(item):return item.kind == source_kind)
			if not filtered.is_empty():candidates = filtered
		if not numbers.is_empty():
			var with_pages := candidates.filter(func(item):
				return item.kind != "browser" and numbers.any(func(page):return page == -1 or page in range(1,item.pages+1)))
			if not with_pages.is_empty():candidates = with_pages
		if not wide and candidates.size() > 1:
			var focus: Array = candidates.filter(func(item):return item.id == focused_id)
			if not focus.is_empty():
				candidates = focus
			else:
				candidates = [candidates[0]]
	var result := []
	for item in candidates:
		var pages: Array = []
		if item.kind == "browser":
			if numbers.is_empty():pages = [1]
		elif not numbers.is_empty():
			for number in numbers:
				var page: int = item.pages if number == -1 else number
				if page >= 1 and page <= item.pages and page not in pages:pages.append(page)
		elif wide and item.kind == "document":
			pages = range(1,item.pages+1)
		elif wide:
			pages = item.authored.duplicate()
			if item.current not in pages:pages.append(item.current)
		else:
			pages = [1 if at_start and not current_only else item.current]
		pages.sort()
		for page in pages:result.append({"id":item.id,"page":page})
	return result

static func next_target_page(manifest: Array,question: String,refs: Array,scan_all: bool) -> Array:
	if not scan_all or refs.size() != 1 or not page_numbers(question).is_empty():
		return []
	var lower := question.to_lower()
	if _matches(r"\b(?:current|this|visible|first|last) page\b",lower):
		return []
	if not _matches(r"\b(?:question|problem|exercise)\b",lower):
		return []
	var ref: Dictionary = refs[0]
	for item in manifest:
		if item.id == ref.id and item.kind == "document" and ref.page < item.pages:
			return [{"id":ref.id,"page":ref.page+1}]
	return []

static func manifest_entry(item: Dictionary) -> Dictionary:
	var authored: Array[int]=[]
	for index in int(item.get("page_count",1)):
		var key:=str(index)
		if not item.get("strokes",{}).get(key,[]).is_empty() or not item.get("annotations",{}).get(key,[]).is_empty():authored.append(index+1)
	return {"id":str(item.id),"kind":str(item.kind),"name":str(item.name).left(80),"pages":int(item.page_count),"current":int(item.page)+1,"authored":authored}

static func valid_refs(refs: Variant,manifest: Array) -> bool:
	if not refs is Array or refs.is_empty() or refs.size()>BATCH:return false
	var seen: Dictionary={}
	for ref in refs:
		if not ref is Dictionary or ref.size()!=2 or not ref.get("id") is String or not ref.get("page") is int:return false
		var key:=str(ref.id)+":"+str(ref.page)
		if seen.has(key):return false
		seen[key]=true
		if not manifest.any(func(item):return item.id==ref.id and ref.page>=1 and ref.page<=item.pages):return false
	return true

static func valid_batch(rows: Variant,expected: Array) -> bool:
	if not rows is Array or rows.size()!=expected.size():return false
	for index in rows.size():
		var row: Variant=rows[index]
		if not row is Dictionary or row.size()!=5 or row.get("id")!=expected[index].id or row.get("page")!=expected[index].page:return false
		if not row.get("text") is String or row.text.length()>MAX_TEXT or not row.get("missing") is bool:return false
		var jpeg: Variant=row.get("image")
		if not jpeg is PackedByteArray or jpeg.size()>MAX_IMAGE:return false
		if not jpeg.is_empty() and (jpeg.size()<4 or jpeg[0]!=255 or jpeg[1]!=216):return false
	return true

static func jpeg(image: Image) -> PackedByteArray:
	if image==null or image.is_empty():return PackedByteArray()
	var scale:=minf(1.0,1600.0/maxf(image.get_width(),image.get_height()))
	if scale<1.0:image.resize(maxi(1,roundi(image.get_width()*scale)),maxi(1,roundi(image.get_height()*scale)),Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGB8)
	var data:=image.save_jpg_to_buffer(.86)
	for attempt in 6:
		if data.size()<=MAX_IMAGE:return data
		if attempt<2:data=image.save_jpg_to_buffer(.73-.12*attempt)
		else:
			image.resize(maxi(1,roundi(image.get_width()*.82)),maxi(1,roundi(image.get_height()*.82)),Image.INTERPOLATE_LANCZOS)
			data=image.save_jpg_to_buffer(.76)
	return data if data.size()<=MAX_IMAGE else PackedByteArray()

static func read_page(source: Dictionary,ref: Dictionary,identity: String) -> Dictionary:
	var row: Dictionary={"id":ref.id,"page":ref.page,"text":"","image":PackedByteArray(),"missing":false}
	if source.is_empty():row.missing=true;return row
	if source.get("kind")=="browser":
		row.image=source.get("preview",PackedByteArray())
		row.missing=row.image.is_empty()
		return row
	var index:=int(ref.page)-1
	if index<0 or index>=int(source.get("page_count",0)):row.missing=true;return row
	var key:=str(index)
	var strokes: Array=source.get("strokes",{}).get(key,[])
	var notes: Array=source.get("annotations",{}).get(key,[])
	var lines: PackedStringArray=[]
	var background: Image=null
	if source.kind=="document":
		var meta: Dictionary=source.get("document",{})
		var uid:=str(source.get("state",{}).get("document_uid",""))
		if meta.is_empty() or index>=int(meta.get("pages",0)):row.missing=true
		else:
			var path:=Documents.folder("study-"+identity,uid)+"/%04d"%index+(".txt" if meta.mode=="text" else ".png")
			if not FileAccess.file_exists(path):row.missing=true
			elif meta.mode=="text":lines.append(FileAccess.get_file_as_string(path))
			else:
				background=Image.load_from_file(path)
				if background==null or background.is_empty():row.missing=true
	for note in notes:
		if not note is Dictionary:continue
		lines.append("Annotation at "+str(note.get("position",""))+" ("+str(note.get("kind","text"))+"): "+str(note.get("text","")))
	var text: String="\n".join(lines)
	if text.length()>MAX_TEXT:
		row.text=text.left(MAX_TEXT-85)+"\n[Additional annotation text exceeds the per-page transport limit.]"
	else:row.text=text
	if strokes.is_empty():
		if background!=null and not background.is_empty():
			row.image=jpeg(background)
			if row.image.is_empty():row.missing=true
		return row
	# Match the actual paper coordinate system; include the complete ink layer
	# even for a page not currently open or when running headlessly.
	var page:=Image.create_empty(1000,1410,false,Image.FORMAT_RGBA8)
	page.fill(Color("fcfaf2"))
	if background!=null and not background.is_empty():
		background.convert(Image.FORMAT_RGBA8)
		var scale:=minf(1000.0/background.get_width(),1410.0/background.get_height())
		background.resize(maxi(1,roundi(background.get_width()*scale)),maxi(1,roundi(background.get_height()*scale)),Image.INTERPOLATE_LANCZOS)
		page.blit_rect(background,Rect2i(Vector2i.ZERO,background.get_size()),(page.get_size()-background.get_size())/2)
	var raster:=Coverage.new()
	for stroke in strokes:
		var points: Array=stroke if stroke is Array else stroke.get("points",[])
		if points.is_empty():continue
		var valid: PackedVector2Array=PackedVector2Array()
		for point in points:
			if point is Vector2 and point.is_finite():valid.append(point.clamp(Vector2.ZERO,Vector2.ONE))
		if valid.is_empty():continue
		var color:=Color("263743") if stroke is Array else Color(stroke.get("color","263743"))
		var width:=2.0 if stroke is Array else clampf(float(stroke.get("width",2.0)),1.0,32.0)
		var hardness:=1.0 if stroke is Array else clampf(float(stroke.get("hardness",1.0)),0.0,1.0)
		if stroke is Dictionary:color.a*=clampf(float(stroke.get("opacity",1.0)),0.05,1.0)
		raster.CompositeStroke(page,valid,width*1000.0/780.0,hardness,color)
	raster.Release()
	row.image=jpeg(page)
	if row.image.is_empty():row.missing=true
	return row
