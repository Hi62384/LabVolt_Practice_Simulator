extends RefCounted
## Developer-authored vector strokes. Generated once per board object, not per frame.
## Coordinates are local to a 660 x 150 pixel reachable board region.
const MAX_TEXT := 90
const Math=preload("res://scripts/mth147/math_core.gd")
const EquationStrokes=preload("res://scripts/campus/academics/board_equation_strokes.gd")
const Handwriting=preload("res://scripts/campus/academics/handwriting_centerlines.gd")
static var _equation_cache: Dictionary={}
const GLYPHS := {
	"A":"062046|1434","B":"00063046433303|0330403000",
	"C":"4030100006063646","D":"000603063646403000","E":"40000646|0333",
	"F":"400006|0333","G":"40301000060636464323","H":"0006|4046|0343",
	"I":"0040|2026|0646","J":"00404046361606","K":"0006|400346",
	"L":"000646","M":"0600224046","N":"06004640","O":"1030000646364010",
	"P":"06003040433303","Q":"1030000646364010|2446","R":"06003040433303|2346",
	"S":"4030100003234346461606","T":"0040|2026","U":"0006364640",
	"V":"002640","W":"0006234640","X":"0046|4006","Y":"002340|2326",
	"Z":"00400646","0":"1030000646364010|0541","1":"012026|1646",
	"2":"0010304042030646","3":"0030404323|2343463606","4":"000343|4046",
	"5":"4000033343463606","6":"40301000063646433303","7":"004016",
	"8":"1030404323030010|03434636060603","9":"4340301000033343|40463606",
	"+":"0323 43|2026","-":"0343","=":"0242|0444","/":"0640","*":"0343|0026|2046",
	".":"2526",",":"252706",":":"2122|2526",";":"2122|252706","?":"001030404223|2526",
	"!":"2024|2526","(":"4021032646",
	")":"0021432606","[":"40000646",
	"]":"00404606","%":"0046|0010201000|3444544434","^":"032043","_":"0646",
	"<":"400346",">":"004306","|":"2026","'":"2022","\"":"1012|3032",
	"Ω":"0646161503304043453646","μ":"0306354340|0308","π":"0040|1016|3036",
	"θ":"1030000646364010|0343","Δ":"20064620","°":"1012212010"
}

## Marker contact speed is limited by short hand strokes; horizontal travel
## across the board remains close to the teacher's walking speed.
static func stroke_travel_seconds(a: Vector2,b: Vector2,pen_down: bool) -> float:
	var distance:=a.distance_to(b)
	var speed:=650. if pen_down else (850. if distance<=80. else 290.)
	return maxf(distance/speed,absf(b.x-a.x)/225.)

static func writing_seconds(paths: Array) -> float:
	var elapsed:=0.
	var previous:=Vector2.INF
	for path: PackedVector2Array in paths:
		if path.size()<2:continue
		if previous.is_finite() and previous.distance_to(path[0])>1.5:elapsed+=stroke_travel_seconds(previous,path[0],false)
		for index in range(1,path.size()):elapsed+=stroke_travel_seconds(path[index-1],path[index],true)
		previous=path[-1]
	return elapsed

static func text_lines(value: String) -> Array[String]:
	var lines: Array[String] = []
	var current := ""
	for word in value.replace("\n"," ").split(" ",false):
		if current.length()+word.length()+(1 if not current.is_empty() else 0)>30 and not current.is_empty():lines.append(current);current=""
		current += (" " if not current.is_empty() else "")+word
	if not current.is_empty():lines.append(current)
	return lines

static func can_write_text(value: String) -> bool:
	if value.is_empty() or value.length()>MAX_TEXT:return false
	var notation:=equation_geometry(value)
	if notation.get("parsed",false):return not notation.get("paths",[]).is_empty()
	var lines:=text_lines(value)
	if lines.size()>3 or lines.any(func(line):return line.length()>30):return false
	for character in value.replace("\n"," "):
		if character!=" " and EquationStrokes.glyph(character,GLYPHS).is_empty():return false
	return true

static func text_paths(value: String,preserve_case: bool=false,glyphs: Variant=null) -> Array[PackedVector2Array]:
	var paths: Array[PackedVector2Array] = []
	var lines:=text_lines(value.left(MAX_TEXT))
	var line_count := mini(3,lines.size())
	for row in line_count:
		var line := lines[row].left(30)
		if row==2 and lines.size()>3:line=line.left(27)+"..."
		var width:=0.
		for character in line:width+=Handwriting.advance(character)*4.4
		var origin:=Vector2(-width*.5,-float(line_count)*22.+float(row)*44.)
		var cursor:=0.
		for index in line.length():
			var character:=line[index] if preserve_case else line[index].to_upper()
			var advance:=Handwriting.advance(character)*4.4
			if character!=" ":
				var definition:=EquationStrokes.glyph(character,GLYPHS)
				var first:=paths.size()
				for stroke in Handwriting.paths(character,definition):
					var points:=PackedVector2Array()
					for point in stroke:points.append(origin+Vector2(cursor+(point.x+(6.-point.y)*.06)*minf(4.4,(advance-2.)/4.),point.y*5.4))
					if points.size()>1:paths.append(points)
				if glyphs is Array and paths.size()>first:glyphs.append({"character":character,"first":first,"last":paths.size()})
			cursor+=advance
	return paths

static func for_action(action: Dictionary) -> Dictionary:
	var fact: Variant = action.get("fact","")
	var value := str(action.get("board_text",fact.get("text","") if fact is Dictionary else fact)).strip_edges()
	var paths: Array[PackedVector2Array] = []
	var trace: Variant = action.get("trace",PackedVector2Array())
	if trace is PackedVector2Array and trace.size()>=2:
		paths.append(trace)
		for extra in action.get("extra_traces",[]):
			if extra is PackedVector2Array and extra.size()>=2 and paths.size()<256:paths.append(extra)
		return {"text":"","paths":paths,"kind":"drawing"}
	if action.has("symbol"):
		paths = symbol(str(action.symbol))
		if not paths.is_empty():return {"text":value,"paths":paths,"kind":"drawing"}
	if not can_write_text(value):return {"text":"","paths":paths,"kind":"text"}
	# Host and clients use these identical mathematical glyph/fraction paths.
	# Unsupported complexity returns through the complete-slide routing above.
	var notation:=equation_geometry(value)
	if notation.get("parsed",false):return {"text":value,"paths":notation.paths.duplicate(),"kind":"equation"}
	# Preserve ordinary handwritten sentence case as well as mathematical
	# symbols, and center/scale the complete note in the reachable ink region.
	var ink:=text_paths(value,true)
	var teacher:=str(action.get("teacher_id",""))
	if not teacher.is_empty():
		var slant:=.12 if teacher=="mr_bro" else (.015 if teacher=="mr_stone" else float(posmod(teacher.hash(),11)-5)*.012)
		var baseline:=3.0 if teacher=="mr_bro" else .5
		for index in ink.size():
			var stroke:=ink[index]
			for j in stroke.size():
				var q:=stroke[j]
				stroke[j]=Vector2(q.x-q.y*slant,q.y+sin(q.x*.022)*baseline)
			ink[index]=stroke
	return {"text":value,"paths":_fit_note_paths(ink),"kind":"text"}

static func _fit_note_paths(paths: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	if paths.is_empty():return paths
	var low:=paths[0][0]
	var high:=low
	for path in paths:
		for point in path:
			low=low.min(point);high=high.max(point)
	var extent:=high-low
	var scale_value:=minf(1.45,minf(650.0/maxf(1.,extent.x),138.0/maxf(1.,extent.y)))
	var center:=(low+high)*.5
	var result: Array[PackedVector2Array]=[]
	for path in paths:result.append(_transform(path,Vector2.ONE*scale_value,-center*scale_value))
	return result

static func _math_syntax(value: String) -> bool:
	return "=" in value or "^" in value or "/" in value or ("(" in value and ")" in value)

static func equation_geometry(value: String) -> Dictionary:
	if not _math_syntax(value) or value.is_empty() or value.length()>MAX_TEXT:return {}
	if _equation_cache.has(value):return _equation_cache[value]
	var terms:=equation_terms(value)
	var result: Dictionary={}
	if not terms.is_empty():
		result=EquationStrokes.compile(terms,GLYPHS)
		result.parsed=true
		if not result.has("paths"):result.paths=[]
	_equation_cache[value]=result
	while _equation_cache.size()>64:_equation_cache.erase(_equation_cache.keys()[0])
	return result

static func equation_terms(value: String) -> Array[Dictionary]:
	# The algebra parser has single-letter variables: P1 becomes P * 1.
	# Engineering branch/component labels must keep their literal identity in
	# physical ink. The existing text route preserves the complete expression,
	# including explicit multiplication and units. Do not match atan2, 1e3,
	# or a coefficient followed by its variable (2x).
	if RegEx.create_from_string("(?<![A-Za-z0-9_.])[A-Za-z][0-9]+(?![A-Za-z0-9_])").search(value)!=null:return []
	var parts:=value.split("=")
	var terms: Array[Dictionary]=[]
	if parts.is_empty() or parts.size()>3:return terms
	for part in parts:
		var parsed:=Math.parse(part.strip_edges())
		if not parsed.get("ok",false):return []
		terms.append(parsed.ast)
	return terms

static func symbol(kind: String) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	match kind.to_lower():
		"r","resistor":
			var points := PackedVector2Array([Vector2(-145,0),Vector2(-90,0)])
			for i in 8:points.append(Vector2(-77+i*22,22 if i%2==0 else -22))
			points.append(Vector2(90,0));points.append(Vector2(145,0));result.append(points)
		"c","capacitor":
			result.assign([PackedVector2Array([Vector2(-145,0),Vector2(-13,0)]),PackedVector2Array([Vector2(-13,-45),Vector2(-13,45)]),PackedVector2Array([Vector2(13,-45),Vector2(13,45)]),PackedVector2Array([Vector2(13,0),Vector2(145,0)])])
		"l","inductor":
			result.append(PackedVector2Array([Vector2(-145,0),Vector2(-80,0)]))
			for coil in 4:
				var arc := PackedVector2Array()
				for i in 13:arc.append(Vector2(-60+coil*40,0)+Vector2.from_angle(PI+PI*float(i)/12.)*20.)
				result.append(arc)
			result.append(PackedVector2Array([Vector2(80,0),Vector2(145,0)]))
		"ground":
			result.assign([PackedVector2Array([Vector2(0,-55),Vector2(0,0)]),PackedVector2Array([Vector2(-45,0),Vector2(45,0)]),PackedVector2Array([Vector2(-30,14),Vector2(30,14)]),PackedVector2Array([Vector2(-15,28),Vector2(15,28)])])
		"source","voltage","v","current","i":
			result.append(PackedVector2Array([Vector2(-145,0),Vector2(-42,0)]))
			var circle := PackedVector2Array()
			for i in 33:circle.append(Vector2.from_angle(TAU*float(i)/32.)*42.)
			result.append(circle)
			result.append(PackedVector2Array([Vector2(42,0),Vector2(145,0)]))
			if kind.to_lower() in ["current","i"]:
				result.append(PackedVector2Array([Vector2(-18,0),Vector2(18,0),Vector2(7,-9)]))
				result.append(PackedVector2Array([Vector2(18,0),Vector2(7,9)]))
			else:
				result.append(PackedVector2Array([Vector2(-10,-17),Vector2(10,-17)]))
				result.append(PackedVector2Array([Vector2(0,-27),Vector2(0,-7)]))
				result.append(PackedVector2Array([Vector2(-10,17),Vector2(10,17)]))
		"diode":
			result.assign([PackedVector2Array([Vector2(-145,0),Vector2(-35,0)]),PackedVector2Array([Vector2(-35,-35),Vector2(35,0),Vector2(-35,35),Vector2(-35,-35)]),PackedVector2Array([Vector2(35,-35),Vector2(35,35)]),PackedVector2Array([Vector2(35,0),Vector2(145,0)])])
		"switch":
			result.assign([PackedVector2Array([Vector2(-145,0),Vector2(-40,0),Vector2(35,-40)]),PackedVector2Array([Vector2(40,0),Vector2(145,0)])])
		"arrow":
			result.assign([PackedVector2Array([Vector2(-145,0),Vector2(145,0),Vector2(115,-20)]),PackedVector2Array([Vector2(145,0),Vector2(115,20)])])
	return result

## Coordinates are generated from the supplied diagram, never from its label.
## Unsupported large diagrams keep the ordinary presentation renderer instead.
## Compact pedagogical diagrams, not arbitrary provider geometry. Their
## coordinates are intrinsic and packed by the board command compiler.
static func lesson_diagram_paths(kind: String) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array]=[]
	match kind:
		"charge_flow":
			result.append(PackedVector2Array([Vector2(-210,-24),Vector2(210,-24)]))
			result.append(PackedVector2Array([Vector2(-210,24),Vector2(210,24)]))
			for x in [-165,-95,-25,45,115,185]:
				result.append(_circle(Vector2(x,0),8.))
				result.append(PackedVector2Array([Vector2(x-4,0),Vector2(x+4,0)]))
			result.append(PackedVector2Array([Vector2(0,-34),Vector2(0,34)]))
			result.append(PackedVector2Array([Vector2(150,-42),Vector2(-145,-42),Vector2(-128,-50),Vector2(-145,-42),Vector2(-128,-34)]))
			_label_paths(result,"electron flow",Vector2(-10,-58),.55)
			_label_paths(result,"cross section",Vector2(0,48),.5)
		"ac_current","ac_voltage":
			result.append(PackedVector2Array([Vector2(-195,0),Vector2(220,0),Vector2(209,-5),Vector2(220,0),Vector2(209,5)]))
			result.append(PackedVector2Array([Vector2(-180,65),Vector2(-180,-65),Vector2(-185,-55),Vector2(-180,-65),Vector2(-175,-55)]))
			var wave:=PackedVector2Array()
			for i in 81:
				var angle:=float(i)*TAU/40.
				wave.append(Vector2(-180.+float(i)*4.5,-42.*sin(angle)))
			result.append(wave)
			_label_paths(result,"I" if kind=="ac_current" else "V",Vector2(-197,-58),.7)
			_label_paths(result,"t",Vector2(231,0),.65)
			_label_paths(result,"0",Vector2(-194,11),.5)
			_label_paths(result,"+",Vector2(-195,-30),.5)
			_label_paths(result,"-",Vector2(-195,35),.5)
		"voltage_reference":
			result.append(PackedVector2Array([Vector2(-205,0),Vector2(-130,0)]))
			result.append(PackedVector2Array([Vector2(-130,-35),Vector2(-130,35)]))
			result.append(PackedVector2Array([Vector2(-105,-18),Vector2(-105,18)]))
			result.append(PackedVector2Array([Vector2(-105,0),Vector2(-30,0)]))
			result.append(_circle(Vector2(-205,0),4.))
			result.append(_circle(Vector2(-30,0),4.))
			_label_paths(result,"A +",Vector2(-205,-24),.7)
			_label_paths(result,"B -",Vector2(-30,-24),.7)
			_label_paths(result,"V = E/Q",Vector2(112,-24),1.)
			_label_paths(result,"1 V = 1 J/C",Vector2(112,12),.8)
			_label_paths(result,"Vab = -Vba",Vector2(112,43),.7)
		"quantity_units":
			for y in [-63,-21,21,63]:
				result.append(PackedVector2Array([Vector2(-205,y),Vector2(205,y)]))
			for x in [-205,-50,55,205]:
				result.append(PackedVector2Array([Vector2(x,-63),Vector2(x,63)]))
			_label_paths(result,"Voltage",Vector2(-127,-42),.8)
			_label_paths(result,"V",Vector2(2,-42),.9)
			_label_paths(result,"volt",Vector2(130,-42),.8)
			_label_paths(result,"Current",Vector2(-127,0),.8)
			_label_paths(result,"I",Vector2(2,0),.9)
			_label_paths(result,"ampere",Vector2(130,0),.8)
			_label_paths(result,"Resistance",Vector2(-127,42),.65)
			_label_paths(result,"R",Vector2(2,42),.9)
			_label_paths(result,"ohm",Vector2(130,42),.8)
		"rms_heating":
			result.append(PackedVector2Array([Vector2(-205,0),Vector2(5,0)]))
			result.append(PackedVector2Array([Vector2(-205,63),Vector2(-205,-63)]))
			result.append(PackedVector2Array([Vector2(-205,-37),Vector2(-105,-37),Vector2(-105,37),Vector2(-5,37)]))
			_label_paths(result,"+2 A",Vector2(-150,-54),.65)
			_label_paths(result,"-2 A",Vector2(-55,54),.65)
			_label_paths(result,"t",Vector2(9,12),.6)
			_label_paths(result,"Mean I = 0",Vector2(117,-51),.65)
			_label_paths(result,"Squares: 4, 4",Vector2(117,-19),.65)
			_label_paths(result,"Mean square: 4",Vector2(117,13),.6)
			_label_paths(result,"RMS = 2 A",Vector2(117,45),.85)
		"meter_resolution":
			result.append(_box(Vector2(-115,0),Vector2(176,58)))
			result.append(_box(Vector2(115,0),Vector2(176,58)))
			_label_paths(result,"2.1 V",Vector2(-115,0),.85)
			_label_paths(result,"2.14 V",Vector2(115,0),.85)
			_label_paths(result,"0.1 V step",Vector2(-115,50),.5)
			_label_paths(result,"0.01 V step",Vector2(115,50),.5)
		"ohmic_graph":
			result.append(PackedVector2Array([Vector2(-140,65),Vector2(145,65),Vector2(133,60),Vector2(145,65),Vector2(133,70)]))
			result.append(PackedVector2Array([Vector2(-140,65),Vector2(-140,-68),Vector2(-145,-56),Vector2(-140,-68),Vector2(-135,-56)]))
			result.append(PackedVector2Array([Vector2(-140,65),Vector2(116,-50)]))
			_label_paths(result,"V",Vector2(-157,-60),.65)
			_label_paths(result,"I",Vector2(157,65),.65)
			_label_paths(result,"0",Vector2(-153,77),.5)
			_label_paths(result,"slope = R",Vector2(24,-20),.55)
		"series","parallel","ammeter","voltmeter":
			var upper:=-52.
			var lower:=52.
			result.append(_circle(Vector2(-200,0),20.))
			result.append(PackedVector2Array([Vector2(-200,-20),Vector2(-200,upper),Vector2(-130,upper)]))
			result.append(PackedVector2Array([Vector2(-200,20),Vector2(-200,lower),Vector2(200,lower)]))
			_label_paths(result,"+",Vector2(-200,-9),.5)
			_label_paths(result,"-",Vector2(-200,9),.5)
			if kind=="parallel":
				result.append(PackedVector2Array([Vector2(-130,upper),Vector2(170,upper)]))
				for x in [-35,170]:
					result.append(PackedVector2Array([Vector2(x,upper),Vector2(x,-19)]))
					result.append(_box(Vector2(x,0),Vector2(24,38)))
					result.append(PackedVector2Array([Vector2(x,19),Vector2(x,lower)]))
					result.append(_circle(Vector2(x,upper),3.))
					result.append(_circle(Vector2(x,lower),3.))
				_label_paths(result,"R1",Vector2(0,0),.6)
				_label_paths(result,"R2",Vector2(200,0),.6)
			else:
				var x1:=-65.
				var x2:=100.
				result.append(PackedVector2Array([Vector2(-130,upper),Vector2(x1-25,upper)]))
				result.append(_box(Vector2(x1,upper),Vector2(50,20)))
				_label_paths(result,"R",Vector2(x1,upper+25),.6)
				result.append(PackedVector2Array([Vector2(x1+25,upper),Vector2(x2-20,upper)]))
				if kind=="series":
					result.append(_box(Vector2(x2,upper),Vector2(40,20)))
					_label_paths(result,"R2",Vector2(x2,upper+25),.6)
				elif kind=="ammeter":
					result.append(_circle(Vector2(x2,upper),20.))
					_label_paths(result,"A",Vector2(x2,upper),.7)
				else:
					result.append(PackedVector2Array([Vector2(x2-20,upper),Vector2(x2+20,upper)]))
					result.append(PackedVector2Array([Vector2(x1-40,upper),Vector2(x1-40,8),Vector2(x1-17,8)]))
					result.append(_circle(Vector2(x1,8),17.))
					_label_paths(result,"V",Vector2(x1,8),.7)
					result.append(PackedVector2Array([Vector2(x1+17,8),Vector2(x1+40,8),Vector2(x1+40,upper)]))
					result.append(_circle(Vector2(x1-40,upper),3.))
					result.append(_circle(Vector2(x1+40,upper),3.))
				result.append(PackedVector2Array([Vector2(x2+20,upper),Vector2(200,upper),Vector2(200,lower)]))
	return result

static func diagram_paths(diagram: Dictionary) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array]=[]
	match str(diagram.get("kind",diagram.get("type",""))):
		"triangle":
			var source: Dictionary=diagram.get("descriptor",diagram)
			var vertices: Array=source.get("vertices",[])
			if vertices.size()!=3:return result
			var points:=PackedVector2Array()
			for vertex in vertices:
				if not vertex is Dictionary or not vertex.has("x") or not vertex.has("y"):return []
				var point:=Vector2(float(vertex.x),float(vertex.y))
				if not point.is_finite():return []
				points.append(point)
			if absf((points[1]-points[0]).cross(points[2]-points[0]))<.00001:return result
			var mapped:=_fit(points,Vector2(500,100),true)
			var outline:=mapped.duplicate();outline.append(mapped[0]);result.append(outline)
			for index in 3:_label_paths(result,str(vertices[index].get("label",["A","B","C"][index])).left(3),mapped[index]+Vector2(0,-14),.6)
		"netlist":
			var parts: Array=diagram.get("parts",[])
			if parts.is_empty() or parts.size()>4:return result
			# Node-labelled strips are explicit electrical connectivity, matching
			# the trusted course renderer; a netlist is not guessed as a series loop.
			for index in parts.size():
				var part: Dictionary=parts[index]
				var paths:=symbol(str(part.get("kind","")))
				if paths.is_empty() or not part.has("a") or not part.has("b"):return []
				var y:=-float(parts.size()-1)*18.+float(index)*36.
				_label_paths(result,str(part.get("id",""))+"  "+str(part.a),Vector2(-210,y),.65)
				for path in paths:result.append(_transform(path,Vector2(.5,.3),Vector2(0,y)))
				var label:=str(part.b)
				if part.has("value"):label+="  "+preload("res://scripts/campus/courses/course_diagram.gd").display_value(part)
				_label_paths(result,label.left(22),Vector2(210,y),.65)
		"circuit":
			var components: Array=diagram.get("components",[])
			var topology:=str(diagram.get("topology",""))
			if components.is_empty() or components.size()>3 or topology not in ["series","parallel","series_parallel"]:return result
			if topology=="series_parallel" and components.size()!=3:return result
			result.append(_circle(Vector2(-270,0),21.))
			result.append(PackedVector2Array([Vector2(-270,-21),Vector2(-270,-54)]))
			result.append(PackedVector2Array([Vector2(-270,21),Vector2(-270,54),Vector2(270,54)]))
			if topology=="series":
				var previous:=Vector2(-270,-54)
				for index in components.size():
					var center:=Vector2(-140.+float(index)*360./maxi(1,components.size()-1),-54.)
					result.append(PackedVector2Array([previous,center-Vector2(32,0)]))
					result.append(_box(center,Vector2(64,24)))
					_label_paths(result,str(components[index].get("id","Z")),center+Vector2(0,32),.7)
					previous=center+Vector2(32,0)
				result.append(PackedVector2Array([previous,Vector2(270,-54),Vector2(270,54)]))
			else:
				var left:=-270.
				var first:=0
				if topology=="series_parallel":
					result.append(PackedVector2Array([Vector2(-270,-54),Vector2(-182,-54)]))
					result.append(_box(Vector2(-150,-54),Vector2(64,24)))
					_label_paths(result,str(components[0].get("id","Z1")),Vector2(-150,-20),.7)
					left=-118.;first=1
				result.append(PackedVector2Array([Vector2(left,-54),Vector2(270,-54)]))
				for index in range(first,components.size()):
					var x:=-30.+float(index-first)*240./maxi(1,components.size()-first-1)
					result.append(PackedVector2Array([Vector2(x,-54),Vector2(x,-18)]))
					result.append(_box(Vector2(x,0),Vector2(40,36)))
					result.append(PackedVector2Array([Vector2(x,18),Vector2(x,54)]))
					_label_paths(result,str(components[index].get("id","Z")),Vector2(x+48,0),.65)
		"graph":
			var curves: Array=diagram.get("curves",[])
			if curves.is_empty() and diagram.get("points") is Array:curves=[{"points":diagram.points}]
			var domain: Array=diagram.get("domain",[-5,5]);var bounds: Array=diagram.get("range",[-5,5])
			if domain.size()!=2 or bounds.size()!=2 or float(domain[1])<=float(domain[0]) or float(bounds[1])<=float(bounds[0]):return result
			var axis_x:=lerpf(-300.,300.,clampf(-float(domain[0])/(float(domain[1])-float(domain[0])),0.,1.))
			var axis_y:=lerpf(60.,-60.,clampf(-float(bounds[0])/(float(bounds[1])-float(bounds[0])),0.,1.))
			result.append(PackedVector2Array([Vector2(-300,axis_y),Vector2(300,axis_y)]))
			result.append(PackedVector2Array([Vector2(axis_x,60),Vector2(axis_x,-60)]))
			for curve in curves.slice(0,3):
				if not curve is Dictionary or not curve.get("points") is Array:continue
				var line:=PackedVector2Array()
				for sample in curve.points.slice(0,120):
					if not sample is Dictionary or not sample.has("x") or not sample.has("y"):return []
					var point:=Vector2(float(sample.x),float(sample.y))
					if not point.is_finite():return []
					if point.x<float(domain[0]) or point.x>float(domain[1]) or point.y<float(bounds[0]) or point.y>float(bounds[1]):return []
					line.append(Vector2(lerpf(-300.,300.,clampf((point.x-float(domain[0]))/(float(domain[1])-float(domain[0])),0.,1.)),lerpf(60.,-60.,clampf((point.y-float(bounds[0]))/(float(bounds[1])-float(bounds[0])),0.,1.))))
				if line.size()>=2:result.append(line)
			if result.size()==2:return []
			_label_paths(result,str(domain[0]),Vector2(-290,80),.5)
			_label_paths(result,str(domain[1]),Vector2(290,80),.5)
			_label_paths(result,str(bounds[1]),Vector2(axis_x+20,-65),.5)
			_label_paths(result,str(diagram.get("x_label","x")).left(12),Vector2(230,axis_y-17),.5)
	return result if result.size()<=256 else []

static func _transform(path: PackedVector2Array,scale_value: Vector2,offset: Vector2) -> PackedVector2Array:
	var result:=PackedVector2Array()
	for point in path:result.append(point*scale_value+offset)
	return result

static func _label_paths(result: Array[PackedVector2Array],label: String,point: Vector2,scale_value: float) -> void:
	for path in text_paths(label.left(17),true):result.append(_transform(path,Vector2.ONE*scale_value,point))

static func _circle(center: Vector2,radius: float) -> PackedVector2Array:
	var result:=PackedVector2Array()
	for index in 25:result.append(center+Vector2.from_angle(TAU*float(index)/24.)*radius)
	return result

static func _box(center: Vector2,extent: Vector2) -> PackedVector2Array:
	var half:=extent*.5
	return PackedVector2Array([center-half,center+Vector2(half.x,-half.y),center+half,center+Vector2(-half.x,half.y),center-half])

static func _fit(points: PackedVector2Array,extent: Vector2,flip_y: bool=false) -> PackedVector2Array:
	var low:=points[0];var high:=points[0]
	for point in points:low=low.min(point);high=high.max(point)
	var scale_value:=minf(extent.x/maxf(.001,high.x-low.x),extent.y/maxf(.001,high.y-low.y))
	return _transform(points,Vector2(scale_value,-scale_value if flip_y else scale_value),-(high+low)*.5*Vector2(scale_value,-scale_value if flip_y else scale_value))
