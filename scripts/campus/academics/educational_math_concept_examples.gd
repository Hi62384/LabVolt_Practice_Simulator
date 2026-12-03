extends RefCounted
## Spatial mathematics models for the source concepts. Unknown numeric matrices
## and generated complex-number inputs are never replaced with invented data.
const Math=preload("res://scripts/campus/academics/educational_math_support.gd")
const GraphGeometry=preload("res://scripts/procedural_animation/graph_geometry.gd")

static func _value(number: float) -> String:
	return str(roundi(number)) if absf(number-round(number))<.000000001 else String.num(number,12)

static func _scene(title: String,objects: Array) -> Dictionary:
	return {"version":1,"title":title,"duration":8.,"loop":true,"parameters":{},"objects":objects}

static func _text(id: String,value: String,x: float,y: float,size: int=32,color: String="e2edf4") -> Dictionary:
	return {"id":id,"type":"text","text":value,"x":x,"y":y,"width":900.,"font":size,"color":color}

static func _line(id: String,a: Vector2,b: Vector2,color: String="82c8dc",arrow: bool=false) -> Dictionary:
	return {"id":id,"type":"arrow" if arrow else "line","x":a.x,"y":a.y,"width":b.x-a.x,"height":b.y-a.y,"stroke":3.,"color":color}

static func _dot(id: String,point: Vector2,color: String="46dfc1",radius: float=7.) -> Dictionary:
	return {"id":id,"type":"circle","x":point.x,"y":point.y,"radius":radius,"color":color,"fill":color}

static func _path(id: String,points: Array,color: String="82c8dc") -> Dictionary:
	return {"id":id,"type":"path","points":points,"stroke":3.,"color":color}

static func _brackets(id: String,left: float,top: float,width: float,height: float) -> Array:
	return [_path(id+"_left",[[left+12,top],[left,top],[left,top+height],[left+12,top+height]]),_path(id+"_right",[[left+width-12,top],[left+width,top],[left+width,top+height],[left+width-12,top+height]])]

static func cofactors() -> Dictionary:
	var colors: Array[String]=["ffc671","82c8dc","46dfc1"]
	var objects: Array=[_text("source_caption","Symbolic matrix: expand along row 1",60,115,31)]
	objects.append_array(_brackets("matrix",70,150,255,225))
	for row in 3:
		for col in 3:
			var letter: String=["a","b","c","d","e","f","g","h","i"][row*3+col]
			objects.append(_text("entry_"+letter,letter,100.+85.*col,205.+75.*row,42,colors[col] if row==0 else "e2edf4"))
	for col in 3:
		var y:=140.+110.*col
		var letters: Array=[["e","f","h","i"],["d","f","g","i"],["d","e","g","h"]][col]
		objects.append({"id":"minor_box_"+str(col),"type":"rectangle","x":575.,"y":y,"width":250.,"height":92.,"color":colors[col],"fill":colors[col]+"15"})
		objects.append(_text("minor_top_"+str(col),str(letters[0])+"       "+str(letters[1]),625,y+36,32,colors[col]))
		objects.append(_text("minor_bottom_"+str(col),str(letters[2])+"       "+str(letters[3]),625,y+78,32,colors[col]))
		objects.append(_text("cofactor_"+str(col),["+ a ×","− b ×","+ c ×"][col],400,y+57,36,colors[col]))
	objects.append(_text("delete_row","Delete row 1",85,420,29))
	objects.append(_text("delete_column","and selected column",85,455,29))
	objects.append(_text("complete_relation","det A = a(ei−fh) − b(di−fg) + c(dh−eg)",65,493,32))
	return _scene("Three minors keep their alternating signs",objects)

static func _source_system(source: String) -> Dictionary:
	var match_value:=RegEx.create_from_string("^For the system x \\+ y = ([+−0-9.-]+) and x [−-] y = ([+−0-9.-]+), det\\(A\\) = ([+−0-9.-]+); replacing the x column gives ([+−0-9.-]+), hence x = ([+−0-9.-]+)[.]").search(source)
	if match_value==null:return {}
	var values: Array=[]
	for index in range(1,6):
		var value: Variant=Math.number(match_value.get_string(index))
		if value==null or not is_finite(float(value)) or absf(float(value))>10000.:return {}
		values.append(float(value))
	var determinant:=-2.;var replacement:=-float(values[0])-float(values[1]);var x:=-replacement/2.
	if absf(values[2]-determinant)>maxf(1.,absf(determinant))*.0000000001 or absf(values[3]-replacement)>maxf(1.,absf(replacement))*.0000000001 or absf(values[4]-x)>maxf(1.,absf(x))*.0000000001:return {}
	return {"first":values[0],"second":values[1],"determinant":determinant,"replacement":replacement,"x":x,"y":float(values[0])-x}

static func replacement_column(source: String="") -> Dictionary:
	var actual:=_source_system(source)
	var caption:="Symbolic example: ax + by = e; cx + dy = f" if actual.is_empty() else "Source system: x + y = %s; x − y = %s"%[_value(actual.first),_value(actual.second)]
	var objects: Array=[_text("given",caption,90,120,33)]
	for panel in 2:
		var left:=125.+430.*panel
		objects.append_array(_brackets("matrix_"+str(panel),left,180,210,165))
		objects.append(_text("name_"+str(panel),"A" if panel==0 else "Aₓ",left+85,160,38))
		var values: Array=["a","b","c","d"] if panel==0 else ["e","b","f","d"]
		if not actual.is_empty():values=["1","1","1","−1"] if panel==0 else [_value(actual.first),"1",_value(actual.second),"−1"]
		for index in 4:
			objects.append(_text("cell_"+str(panel)+"_"+str(index),str(values[index]),left+40+100*(index%2),240+80*int(index/2),42,"ffc671" if panel==1 and index%2==0 else "e2edf4"))
	objects.append(_line("replace",Vector2(370,265),Vector2(505,265),"ffc671",true))
	objects.append(_text("operation","Replace the x column with e, f" if actual.is_empty() else "Replace the x column with %s, %s"%[_value(actual.first),_value(actual.second)],205,400,32))
	objects.append(_text("determinants","D = ad−bc; Dₓ = ed−bf" if actual.is_empty() else "D = −2; Dₓ = %s(−1) − %s = %s"%[_value(actual.first),_value(actual.second),_value(actual.replacement)],120,450,35))
	objects.append(_text("ratio","x = Dₓ / D, provided D ≠ 0" if actual.is_empty() else "x = (%s) / (−2) = %s"%[_value(actual.replacement),_value(actual.x)],215,493,34))
	return _scene("Replacement preserves the other coefficient column",objects)

static func opposite_sides() -> Dictionary:
	var a:=Vector2(150,385);var b:=Vector2(760,385);var c:=Vector2(380,145)
	var objects: Array=[_line("side_a",b,c,"ffc671"),_line("side_b",a,c,"46dfc1"),_line("side_c",a,b,"b4adff"),_dot("vertex_a",a,"ffc671"),_dot("vertex_b",b,"46dfc1"),_dot("vertex_c",c,"b4adff"),_text("angle_a","A",110,415,42,"ffc671"),_text("angle_b","B",775,415,42,"46dfc1"),_text("angle_c","C",365,126,42,"b4adff"),_text("label_a","a",605,250,42,"ffc671"),_text("label_b","b",205,245,42,"46dfc1"),_text("label_c","c",440,430,42,"b4adff"),_text("pairs","Opposite pairs: a / A, b / B, c / C",160,490,34)]
	return _scene("Each side faces the matching capital-letter angle",objects)

static func ssa() -> Dictionary:
	# Construct the three cases from the same actual ray/circle intersection.
	# A=30°, b=4, so the perpendicular height is h=b sin(A)=2.
	var objects: Array=[_text("given","Example: A = 30°, AC = b = 4; BC = a",115,116,32),_text("condition","h = b sin A = 2; two solutions require h < a < b",65,488,30)]
	var b:=4.;var angle:=PI/6.;var scale:=30.
	for panel in 3:
		var a: float=[1.5,2.,3.][panel]
		var origin:=Vector2(35.+315.*panel,345.)
		var center:=origin+Vector2(b*cos(angle),-b*sin(angle))*scale
		var color: String=["ff8184","82c8dc","46dfc1"][panel]
		objects.append(_line("ray_"+str(panel),origin,origin+Vector2(270,0),"82c8dc",true))
		objects.append(_line("given_b_"+str(panel),origin,center,"ffc671"))
		objects.append({"id":"circle_"+str(panel),"type":"circle","x":center.x,"y":center.y,"radius":a*scale,"color":color,"stroke":2.})
		var altitude:=_line("height_"+str(panel),center,Vector2(center.x,origin.y),"82c8dc");altitude.dash=true;objects.append(altitude)
		objects.append(_text("a_label_"+str(panel),"A",origin.x-14,origin.y+38,30))
		objects.append(_text("c_label_"+str(panel),"C",center.x-10,center.y-14,30,"ffc671"))
		objects.append(_text("count_"+str(panel),["a = 1.5: none","a = 2: one","a = 3: two"][panel],origin.x+10,435,29,color))
		var discriminant:=a*a-pow(b*sin(angle),2.)
		if discriminant<-.000001:continue
		var offsets: Array[float]=[b*cos(angle)-sqrt(maxf(0.,discriminant))]
		if discriminant>.000001:offsets.append(b*cos(angle)+sqrt(discriminant))
		for index in offsets.size():
			var vertex:=origin+Vector2(offsets[index]*scale,0)
			objects.append(_line("side_a_"+str(panel)+"_"+str(index),center,vertex,color))
			objects.append(_dot("solution_"+str(panel)+"_"+str(index),vertex,color,6.))
			objects.append(_text("b_label_"+str(panel)+"_"+str(index),"B" if offsets.size()==1 else "B₁" if index==0 else "B₂",vertex.x-13,vertex.y-13,29,color))
	return _scene("A circle meets the permitted ray zero, one or two times",objects)

static func _complex_axes() -> Array:
	return [_line("real_axis",Vector2(180,285),Vector2(780,285),"82c8dc",true),_line("imag_axis",Vector2(470,440),Vector2(470,105),"82c8dc",true),{"id":"unit_circle","type":"circle","x":470.,"y":285.,"radius":135.,"color":"82c8dc","stroke":2.},_text("real","Re",785,296,31),_text("imag","Im",488,125,31),_text("origin","0",480,315,28)]

static func roots_of_one() -> Dictionary:
	var objects:=_complex_axes()
	objects.append_array([_line("positive_root",Vector2(470,285),Vector2(605,285),"46dfc1",true),_line("negative_root",Vector2(470,285),Vector2(335,285),"ffc671",true),_dot("root_plus_one",Vector2(605,285),"46dfc1"),_dot("root_minus_one",Vector2(335,285),"ffc671"),_text("positive","+1, angle 0",610,265,31,"46dfc1"),_text("negative","−1, angle π",150,265,31,"ffc671"),_text("both","Example z² = 1: (+1)² = 1 and (−1)² = 1",125,448,32),_text("doubling","Doubling angles 0 and π gives 0 and 2π: the same point",55,488,29)])
	return _scene("Both square roots occupy distinct points on the unit circle",objects)

static func quarter_turns() -> Dictionary:
	var objects:=_complex_axes()
	objects.append_array([_text("one","1",620,295,38),_text("j","j",455,140,38),_text("minus_one","−1",280,295,38),_text("minus_j","−j",450,445,38),_text("rule","Example: 1 × j = j; j² = −1; j³ = −j; j⁴ = 1",85,488,31),{"id":"rotating_vector","type":"arrow","x":470.,"y":285.,"width":130.,"height":0.,"color":"ffc671","stroke":4.,"tracks":{"rotation":[[0,0],[1,0],[2,-90],[3,-90],[4,-180],[5,-180],[6,-270],[7,-270],[8,-360]]}}])
	return _scene("Multiplying by j makes a counterclockwise quarter-turn",objects)

static func _factor(root: float) -> String:
	if is_zero_approx(root):return "x"
	return "x − "+_value(root) if root>0. else "x + "+_value(-root)

static func _ratio(numerator: float,denominator: float) -> String:
	if absf(numerator-round(numerator))>.000000001 or absf(denominator-round(denominator))>.000000001:return _value(numerator/denominator)
	var top:=roundi(numerator);var bottom:=roundi(denominator)
	if bottom<0:top=-top;bottom=-bottom
	var a:=absi(top);var b:=bottom
	while b!=0:
		var remainder:=a%b;a=b;b=remainder
	var divisor:=maxi(1,a);top=int(top/divisor);bottom=int(bottom/divisor)
	return str(top) if bottom==1 else "%d/%d"%[top,bottom]

static func rational_parameters(source: String) -> Dictionary:
	if source.length()>16000:return {}
	var literal:="([+−0-9.-]+)"
	var factor:="\\(x-\\("+literal+"\\)\\)"
	var found:=RegEx.create_from_string("^Simplify fully and list all original excluded values: \\("+factor+"\\*"+factor+"\\)/\\("+factor+"\\*"+factor+"\\)").search(source)
	if found==null:return {}
	var values: Array=[]
	for index in range(1,5):
		var value: Variant=Math.number(found.get_string(index))
		if value==null or not is_finite(float(value)) or absf(float(value))>10000.:return {}
		values.append(float(value))
	var common:=float(values[0]);var numerator:=float(values[1]);var denominator:=float(values[3])
	if absf(common-float(values[2]))>.000000001 or absf(common-denominator)<.000000001 or absf(numerator-denominator)<.000000001 or absf(common-numerator)<.000000001:return {}
	return {"common_root":common,"numerator_root":numerator,"denominator_root":denominator,"excluded":[common,denominator],"hole_y":(common-numerator)/(common-denominator),"hole_text":_ratio(common-numerator,common-denominator)}

static func closing_summary(source: String) -> Dictionary:
	var p:=rational_parameters(source)
	if p.is_empty():return {}
	var common:=_value(float(p.common_root));var pole:=_value(float(p.denominator_root))
	var reduced:="(%s) / (%s)"%[_factor(float(p.numerator_root)),_factor(float(p.denominator_root))]
	return {"equation":"y = "+reduced,"meaning":"Original exclusions: x ≠ %s, x ≠ %s\nHole: (%s, %s)\nVertical asymptote: x = %s"%[common,pole,common,str(p.hole_text),pole],"narration":"The expression simplifies to %s for every input except %s and %s. Cancellation leaves a hole at (%s, %s), while x = %s remains a vertical asymptote."%[reduced,common,pole,common,str(p.hole_text),pole]}

static func rational_graph(source: String) -> Dictionary:
	var p:=rational_parameters(source)
	if p.is_empty():return {}
	var hole:=float(p.common_root);var pole:=float(p.denominator_root);var zero:=float(p.numerator_root)
	var xmin:=minf(hole,minf(pole,zero))-2.;var xmax:=maxf(hole,maxf(pole,zero))+2.
	var ymin:=minf(-4.,float(p.hole_y)-2.);var ymax:=maxf(4.,float(p.hole_y)+2.)
	var boundaries: Array[float]=[xmin,hole,pole,xmax];boundaries.sort()
	var gap:=minf((xmax-xmin)*.009,absf(hole-pole)*.05)
	var objects: Array=[_text("expression","Source: y = (%s) / (%s)"%[_factor(zero),_factor(pole)],100,118,31)]
	for interval in range(boundaries.size()-1):
		var left:=boundaries[interval]+(gap if interval>0 else 0.)
		var right:=boundaries[interval+1]-(gap if interval<boundaries.size()-2 else 0.)
		if right<=left:continue
		var points: Array=[]
		for index in 49:
			var x:=lerpf(left,right,float(index)/48.)
			points.append([x,(x-zero)/(x-pole)])
		objects.append({"id":"branch_"+str(interval),"type":"graph","x":100.,"y":150.,"width":740.,"height":250.,"x_min":xmin,"x_max":xmax,"y_min":ymin,"y_max":ymax,"x_label":"input x","y_label":"expression value","points":points,"color":"46dfc1"})
	# Markers share the renderer's inner plotting rectangle, including the space
	# reserved for labels; using the outer graph rectangle moves them off the curve.
	var graph: Dictionary=objects[1]
	var asymptote:=_line("vertical_asymptote",GraphGeometry.point(graph,Vector2(pole,ymax)),GraphGeometry.point(graph,Vector2(pole,ymin)),"ffc671");asymptote.dash=true;objects.append(asymptote)
	var hole_position:=GraphGeometry.point(graph,Vector2(hole,float(p.hole_y)))
	objects.append({"id":"excluded_hole","type":"circle","x":hole_position.x,"y":hole_position.y,"radius":7.,"stroke":3.,"color":"ff8184"})
	objects.append(_text("hole_label","Hole: (%s, %s)"%[_value(hole),str(p.hole_text)],100,452,30,"ff8184"))
	objects.append(_text("pole_label","Asymptote: x = "+_value(pole),510,452,30,"ffc671"))
	objects.append(_text("restrictions","Original exclusions remain: x ≠ %s, x ≠ %s"%[_value(hole),_value(pole)],100,494,30))
	return _scene("Cancellation keeps both exclusions",objects)

static func _rational_steps(source: String) -> Array:
	var p:=rational_parameters(source)
	if p.is_empty():return []
	var a:=float(p.common_root);var b:=float(p.numerator_root);var c:=float(p.denominator_root)
	var sample:=0. if absf(a)>.000001 and absf(c)>.000001 else maxf(a,maxf(b,c))+1.
	var ratio:=_ratio(sample-b,sample-c)
	return [{"text":"y = ((%s)(%s)) / ((%s)(%s))"%[_factor(a),_factor(b),_factor(a),_factor(c)],"narration":"Let y denote the value of the supplied expression and preserve both original denominator factors."},{"text":"%s ≠ 0; %s ≠ 0\nx ≠ %s; x ≠ %s"%[_factor(a),_factor(c),_value(a),_value(c)],"narration":"Set each original denominator factor unequal to zero before cancelling anything; both excluded inputs remain forbidden."},{"text":"y = (%s) / (%s)\nx ≠ %s; x ≠ %s"%[_factor(b),_factor(c),_value(a),_value(c)],"narration":"Cancel the identical nonzero factor from numerator and denominator; this changes the expression form but does not restore an excluded input."},{"text":"Hole: (%s, %s)\nVertical asymptote: x = %s"%[_value(a),str(p.hole_text),_value(c)],"narration":"The cancelled factor leaves a hole at its original excluded input; the remaining denominator zero gives a vertical asymptote because its numerator is nonzero."},{"text":"At x = %s: (%s × %s)/(%s × %s) = %s\n(%s)/(%s) = %s"%[_value(sample),_value(sample-a),_value(sample-b),_value(sample-a),_value(sample-c),ratio,_value(sample-b),_value(sample-c),ratio],"narration":"At an allowed input, the original product fraction and the reduced fraction agree; keep both original restrictions with the final answer."}]

static func successive_rotations() -> Dictionary:
	var center:=Vector2(330,285);var radius:=135.;var a:=PI/6.;var b:=PI/4.
	var first:=center+Vector2(cos(a),-sin(a))*radius
	var result:=center+Vector2(cos(a+b),-sin(a+b))*radius
	var objects: Array=[_line("horizontal",Vector2(110,285),Vector2(550,285),"82c8dc",true),_line("vertical",Vector2(330,430),Vector2(330,105),"82c8dc",true),{"id":"circle","type":"circle","x":center.x,"y":center.y,"radius":radius,"color":"82c8dc","stroke":2.},_line("first_turn",center,first,"ffc671",true),_line("sum_turn",center,result,"46dfc1",true),_dot("first_point",first,"ffc671"),_dot("sum_point",result,"46dfc1"),_text("example","Example: A = 30°, B = 45°",585,145,29),_text("result_angle","A + B = 75°",620,190,32),_text("real_part","x = cos(75°)",620,250,32),_text("real_value","≈ 0.258819",620,290,32),_text("imag_part","y = sin(75°)",620,350,32),_text("imag_value","≈ 0.965926",620,390,32),_text("a","A",407,273,32,"ffc671"),_text("b","B",406,212,32,"46dfc1"),_text("sum_sine","sin(A+B) = sin A cos B + cos A sin B",105,448,31),_text("sum_cosine","cos(A+B) = cos A cos B − sin A sin B",105,488,31)]
	var first_arc: Array=[];var second_arc: Array=[]
	for index in 25:
		var angle:=a*float(index)/24.;var point:=center+Vector2(cos(angle),-sin(angle))*65.
		first_arc.append([point.x,point.y]);angle=a+b*float(index)/24.;point=center+Vector2(cos(angle),-sin(angle))*95.;second_arc.append([point.x,point.y])
	objects.append(_path("arc_a",first_arc,"ffc671"));objects.append(_path("arc_b",second_arc,"46dfc1"))
	var projection:=_line("vertical_projection",result,Vector2(result.x,center.y),"46dfc1");projection.dash=true;objects.append(projection)
	return _scene("Two successive rotations add their angles and projections",objects)

static func build(fact: Dictionary) -> Dictionary:
	var source:=str(fact.get("text",""));var text:=(str(fact.get("title",""))+" "+source).to_lower()
	if source.begins_with("Solve this system") or source.begins_with("Calculate ("):return {}
	if source.begins_with("Simplify fully and list all original excluded values:"):return rational_graph(source)
	if "rotating twice" in text or "two successive rotations" in text:return successive_rotations()
	if source.begins_with("For the system") and "replacing the x column" in source:return replacement_column(source) if not _source_system(source).is_empty() else {}
	if "cofactor" in text or "three-by-three determinant" in text or "3×3 determinant" in text:return cofactors()
	if "replacement column" in text or "cramer" in text or "det(a)" in text:return replacement_column()
	if "side-side-angle" in text or "ssa input" in text:return ssa()
	if "opposite labels" in text or "side a lies opposite" in text or "side a is opposite" in text:return opposite_sides()
	if "square roots of 1" in text or "finding nth roots" in text or "principal angle" in text and "roots" in text:return roots_of_one()
	if "repeated rotations" in text or "repeated complex multiplication" in text or "multiplication by j rotates" in text:return quarter_turns()
	return {}

static func steps(source: String) -> Array:
	if source.begins_with("Simplify fully and list all original excluded values:"):return _rational_steps(source)
	var system:=_source_system(source)
	if not system.is_empty():
		var first:=_value(system.first);var second:=_value(system.second);var replacement:=_value(system.replacement);var x:=_value(system.x);var y:=_value(system.y)
		return [{"text":"x + y = %s\nx − y = %s"%[first,second],"narration":"Keep the coefficients in x then y order and record the two supplied right-hand-side values."},{"text":"D = 1(−1) − 1(1) = −2","narration":"Multiply the diagonals of the coefficient matrix and subtract; its nonzero determinant gives one solution."},{"text":"Dₓ = (%s)(−1) − 1(%s) = %s"%[first,second,replacement],"narration":"Replace only the x column with the right-hand-side values, then compute the replacement determinant."},{"text":"x = Dₓ / D = (%s)/(−2) = %s\ny = %s − (%s) = %s"%[replacement,x,first,x,y],"narration":"Divide the replacement determinant by the coefficient determinant, then recover y from the first original equation."},{"text":"%s + (%s) = %s\n%s − (%s) = %s"%[x,y,first,x,y,second],"narration":"Substitute both values into both original equations; each equality holds."}]
	if not source.begins_with("For rows (a,b,c), (d,e,f), (g,h,i),"):return []
	return [{"text":"Rows: (a,b,c), (d,e,f), (g,h,i)","narration":"Keep all three supplied rows in their original order and expand along the first row."},{"text":"First contribution: +a(ei − fh)","narration":"Delete row one and column one; the first minor is e times i minus f times h, multiplied by a."},{"text":"Second contribution: −b(di − fg)","narration":"Delete row one and column two; subtract b times the minor d times i minus f times g."},{"text":"Third contribution: +c(dh − eg)","narration":"Delete row one and column three; add c times the minor d times h minus e times g."},{"text":"det A = a(ei − fh) − b(di − fg) + c(dh − eg)","narration":"Combine the three complete contributions with the alternating signs plus, minus, plus."}]
