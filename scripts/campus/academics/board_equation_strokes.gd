extends RefCounted
## Compile the existing two-dimensional mathematical layout into physical ink.
## This runs once per bounded expression. Clients receive the resulting paths,
## so font metrics, stroke timing and pen travel are identical on every peer.
const ExpressionView=preload("res://scripts/math_ui/expression_view.gd")
const Handwriting=preload("res://scripts/campus/academics/handwriting_centerlines.gd")
const FONT_SIZE:=38
const MAX_OPERATIONS:=64
const MAX_GLYPHS:=90
const MAX_PATHS:=256
const MAX_POINTS:=4096
const EXTENT:=Vector2(650,142)
const MIN_FONT_SIZE:=16.
## Mathematical variables retain their case. Coordinates use the shared
## 0..4 by 0..6 stroke grid; 7/8 are reserved for lowercase descenders.
const LOWERCASE:={
	"a":"142434464426160614|4446","b":"00061636464434241406",
	"c":"4434241406163646","d":"404614060616364644",
	"e":"064434241406163646","f":"2612102030|0343",
	"g":"4434241406163644|4448361608","h":"0006|0424344446",
	"i":"2122|2326","j":"3132|33380618",
	"k":"0006|440446","l":"102626",
	"m":"0603142426|2424344446","n":"06031424344446",
	"o":"142434444636160614","p":"080314243444363414",
	"q":"142434444636160614|4448","r":"0603142434",
	"s":"4434241404244446361606","t":"2025163646|0343",
	"u":"030616364643|4346","v":"032643",
	"w":"0316243643","x":"0346|4306","y":"032643|2318",
	"z":"03430646"
}
const SYMBOLS:={
	"−":"0343","·":"2324","×":"0046|4006","÷":"0343|2122|2526",
	"≤":"400344|0646","≥":"004304|0646","≈":"02113342|05143645",
	"→":"0343|214325","←":"4303|210325","…":"1516|2526|3536",
	"√":"03142640",
	"γ":"032643|2318","∠":"400646","α":"442434140616364424|2446",
	"β":"0800103040332303|033040463606","φ":"142434444636160614|2028",
	"ω":"0316262326364643","η":"06031424344448","τ":"0343|2026",
	"λ":"102026|2046","δ":"40301020342414061636464434",
	"σ":"442414060616364644342444","ε":"443424140323|2343463606",
	"ρ":"080314243444363414","ψ":"030616364643|2028",
	"Φ":"1030000646364010|2026","Θ":"1030000646364010|0343",
	"Σ":"4000230646","∞":"1323334345352525150513"
}

static func glyph(character: String,uppercase: Dictionary) -> String:
	return str(LOWERCASE.get(character,SYMBOLS.get(character,uppercase.get(character,""))))

static func compile(terms: Array[Dictionary],glyphs: Dictionary) -> Dictionary:
	if terms.is_empty() or terms.size()>3:return {}
	var ast: Dictionary=(terms[0] if terms.size()==1 else {"op":"equation","args":terms}).duplicate(true)
	_named_symbols(ast)
	if not _bounded(ast,0,[0]):return {}
	var view:=ExpressionView.new()
	view.set_expression(ast,FONT_SIZE)
	var operations: Array=view.operations.duplicate(true)
	var font: Font=view.font
	view.free()
	if operations.is_empty() or operations.size()>MAX_OPERATIONS:return {}
	var paths: Array[PackedVector2Array]=[]
	var labels: Array[Dictionary]=[]
	var rules: Array[PackedVector2Array]=[]
	var glyph_count:=0
	var points:=0
	var smallest_font:=float(FONT_SIZE)
	for operation in operations:
		if operation[0]=="line":
			var rule:=PackedVector2Array([operation[1],operation[2]])
			paths.append(rule);rules.append(rule);points+=2
		elif operation[0]=="text":
			var text:=str(operation[1]);var baseline: Vector2=operation[2];var size:=int(operation[3])
			smallest_font=minf(smallest_font,float(size))
			for index in text.length():
				var character:=text[index]
				if character==" ":continue
				var definition:=glyph(character,glyphs)
				# No uppercase substitution or placeholder boxes in mathematical ink.
				if definition.is_empty():return {}
				glyph_count+=1
				if glyph_count>MAX_GLYPHS:return {}
				var left:=font.get_string_size(text.left(index),HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
				var right:=font.get_string_size(text.left(index+1),HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
				var advance:=maxf(1.,right-left)
				var scale_value:=Vector2(advance*.82/4.,float(size)*.74/6.)
				var origin:=baseline+Vector2(left+advance*.09,-float(size)*.74)
				var first:=paths.size()
				for stroke in Handwriting.paths(character,definition):
					var path:=PackedVector2Array()
					for point in stroke:path.append(origin+point*scale_value)
					if path.size()>1:paths.append(path);points+=path.size()
				labels.append({"character":character,"first":first,"last":paths.size(),"font_size":size})
		else:return {}
		if paths.size()>MAX_PATHS or points>MAX_POINTS:return {}
	if paths.is_empty():return {}
	var low:=paths[0][0];var high:=low
	for path in paths:
		for point in path:
			if not point.is_finite():return {}
			low=low.min(point);high=high.max(point)
	var extent:=high-low
	var fit:=minf(1.,minf(EXTENT.x/maxf(1.,extent.x),EXTENT.y/maxf(1.,extent.y)))
	if smallest_font*fit<MIN_FONT_SIZE:return {}
	var center:=(low+high)*.5
	for index in paths.size():paths[index]=_map(paths[index],center,fit)
	for index in rules.size():rules[index]=_map(rules[index],center,fit)
	for label: Dictionary in labels:
		var first_point: Vector2=paths[int(label.first)][0]
		var minimum:=first_point;var maximum:=first_point
		for index in range(int(label.first),int(label.last)):
			for point in paths[index]:minimum=minimum.min(point);maximum=maximum.max(point)
		label.bounds=Rect2(minimum,maximum-minimum)
		label.font_size=float(label.font_size)*fit
	var distance:=0.
	var prior:=Vector2.INF
	for path in paths:
		if prior.is_finite() and prior.distance_to(path[0])>1.5:
			var gap:=prior.distance_to(path[0]);distance+=gap*(3. if gap>80. else .55)
		for index in range(1,path.size()):distance+=path[index-1].distance_to(path[index])
		prior=path[-1]
	if distance>18000.:return {}
	return {"paths":paths,"glyphs":labels,"rules":rules,"bounds":Rect2(-extent*fit*.5,extent*fit),"points":points,"layout_operations":operations.size(),"travel_length":distance}

static func _map(path: PackedVector2Array,center: Vector2,fit: float) -> PackedVector2Array:
	var result:=PackedVector2Array()
	for point in path:result.append((point-center)*fit)
	return result

static func _bounded(ast: Dictionary,depth: int,count: Array) -> bool:
	count[0]=int(count[0])+1
	if depth>6 or int(count[0])>64:return false
	if ast.get("op","") in ["matrix","determinant","text"]:return false
	for child in ast.get("args",[]):
		if not child is Dictionary or not _bounded(child,depth+1,count):return false
	return true

static func _named_symbols(ast: Dictionary) -> void:
	if ast.get("op","")=="symbol":
		var names:={"pi":"π","alpha":"α","beta":"β","gamma":"γ","delta":"δ","epsilon":"ε","theta":"θ","lambda":"λ","mu":"μ","rho":"ρ","sigma":"σ","phi":"φ","omega":"ω"}
		var name:=str(ast.get("name",""))
		if names.has(name):ast.name=names[name]
	for child in ast.get("args",[]):
		if child is Dictionary:_named_symbols(child)
