extends SceneTree
const Examples=preload("res://scripts/campus/academics/educational_math_concept_examples.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:run.call_deferred()

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);printerr(message)

func object(scene: Dictionary,id: String) -> Dictionary:
	for item: Dictionary in scene.get("objects",[]):
		if item.id==id:return item
	return {}

func point(item: Dictionary) -> Vector2:
	return Vector2(float(item.get("x",0.)),float(item.get("y",0.)))

func run() -> void:
	var facts: Array=[
		{"title":"Three-by-three determinant signs","text":"For rows (a,b,c), (d,e,f), (g,h,i), cofactor expansion along the first row gives det = a(ei − fh) − b(di − fg) + c(dh − eg). Each bracket is the remaining 2×2 minor and the signs alternate +, −, +."},
		{"title":"Replacement column","text":"Cramer rule replaces the column for the desired unknown with the right-hand-side values."},
		{"title":"Opposite labels","text":"Side a lies opposite angle A, and similarly for b/B and c/C."},
		{"title":"Ambiguous side-side-angle","text":"A side-side-angle description can permit zero, one or two triangles."},
		{"title":"Applying de moivre powers and all roots","text":"The square roots of 1 are 1 at angle 0 and −1 at angle π; returning only the principal root misses one."},
		{"title":"Repeated rotations","text":"Repeated complex multiplication raises the magnitude and adds the angle repeatedly."},
		{"title":"Inverse power","text":"Finding nth roots reverses the magnitude scaling and angle multiplication."}]
	var scenes: Array=[]
	for fact: Dictionary in facts:
		var scene:=Examples.build(fact)
		var compiled:=Document.compile(scene)
		check(compiled.get("ok",false),str(fact.title)+" validates: "+str(compiled.get("error","")))
		check(scene.get("objects",[]).size()<=Document.OBJECTS,"Scene exceeds the actual renderer object limit")
		scenes.append(scene)
	var matrix: Dictionary=scenes[0]
	for letter in "abcdefghi":check(str(object(matrix,"entry_"+letter).get("text",""))==letter,"Cofactor source matrix lost entry "+letter)
	for index in 3:
		check(str(object(matrix,"cofactor_"+str(index)).get("text",""))==["+ a ×","− b ×","+ c ×"][index],"Cofactor multiplier or sign changed")
		check(str(object(matrix,"minor_top_"+str(index)).get("text",""))==["e       f","d       f","d       e"][index],"Deleting source row/column yields the wrong first minor row")
		check(str(object(matrix,"minor_bottom_"+str(index)).get("text",""))==["h       i","g       i","g       h"][index],"Deleting source row/column yields the wrong second minor row")
	check(str(object(matrix,"complete_relation").get("text","")).ends_with("+ c(dh−eg)"),"Complete determinant relation lost its final cofactor")
	var working:=Examples.steps(str(facts[0].text))
	check(working.size()==5 and str(working[4].text)=="det A = a(ei − fh) − b(di − fg) + c(dh − eg)","Source-derived cofactor working must retain all three full contributions")
	var replacement: Dictionary=scenes[1]
	check(object(replacement,"cell_1_0").text=="e" and object(replacement,"cell_1_2").text=="f" and object(replacement,"cell_1_1").text=="b" and object(replacement,"cell_1_3").text=="d","Replacement matrix must preserve the other coefficient column")
	check("Dₓ = ed−bf" in str(object(replacement,"determinants").text),"Replacement determinant multiplication order is wrong")
	var actual_system:="For the system x + y = 5 and x − y = 1, det(A) = −2; replacing the x column gives −6, hence x = 3."
	var actual_matrix:=Examples.build({"text":actual_system})
	check(Document.compile(actual_matrix).get("ok",false),"Actual-source Cramer matrix must compile")
	check(object(actual_matrix,"cell_0_0").text=="1" and object(actual_matrix,"cell_0_3").text=="−1" and object(actual_matrix,"cell_1_0").text=="5" and object(actual_matrix,"cell_1_2").text=="1","Actual source coefficients and replacement values must replace the symbolic illustration")
	check("D = −2; Dₓ = 5(−1) − 1 = -6"==str(object(actual_matrix,"determinants").text) and str(object(actual_matrix,"ratio").text).ends_with("= 3"),"Actual source determinant division must produce x=3")
	var actual_steps:=Examples.steps(actual_system)
	check(actual_steps.size()==5 and str(actual_steps.back().text)=="3 + (2) = 5\n3 − (2) = 1","Actual source Cramer working must check both original equations")
	check(Examples.build({"text":actual_system.replace("gives −6","gives −8")}).is_empty(),"An inconsistent supplied determinant must not generate a misleading illustration")
	var alternate_system:=actual_system.replace("= 5 and", "= 8 and").replace("= 1, det", "= 2, det").replace("gives −6", "gives −10").replace("x = 3.", "x = 5.")
	var alternate_matrix:=Examples.build({"text":alternate_system})
	check(str(object(alternate_matrix,"ratio").get("text","")).ends_with("= 5") and str(Examples.steps(alternate_system).back().text)=="5 + (3) = 8\n5 − (3) = 2","Different source right-hand sides must receive their own determinants and solution")
	var precise_system:=actual_system.replace("= 5 and", "= 8.00002 and").replace("= 1, det", "= 2, det").replace("gives −6", "gives −10.00002").replace("x = 3.", "x = 5.00001.")
	check(str(object(Examples.build({"text":precise_system}),"ratio").get("text","")).ends_with("= 5.00001"),"A source value close to an integer must not be silently rounded to that integer")
	var triangle: Dictionary=scenes[2]
	for letter in ["a","b","c"]:
		var side:=object(triangle,"side_"+letter)
		var vertex:=point(object(triangle,"vertex_"+letter))
		check(not vertex.is_equal_approx(point(side)) and not vertex.is_equal_approx(point(side)+Vector2(side.width,side.height)),"Side "+letter+" must not touch its opposite vertex")
		check(side.color==object(triangle,"angle_"+letter).color,"Opposite angle and side lose their shared visual identity")
	var ssa: Dictionary=scenes[3]
	for panel in 3:
		var circle:=object(ssa,"circle_"+str(panel))
		var solutions: Array=ssa.objects.filter(func(item):return str(item.id).begins_with("solution_"+str(panel)+"_"))
		check(solutions.size()==panel,"Ray/circle example has the wrong number of admissible SSA triangles")
		for solution: Dictionary in solutions:
			check(is_equal_approx(point(solution).distance_to(point(circle)),float(circle.radius)),"SSA B point is not on the required radius-a circle")
			check(is_equal_approx(float(solution.y),345.) and float(solution.x)>35.+315.*panel,"SSA B point is not on the positive permitted ray")
	var roots: Dictionary=scenes[4]
	var plus:=point(object(roots,"root_plus_one"));var minus:=point(object(roots,"root_minus_one"))
	check(plus==Vector2(605,285) and minus==Vector2(335,285),"Roots of one must be opposite real points of equal unit magnitude")
	check(pow((plus.x-470.)/135.,2.)==1. and pow((minus.x-470.)/135.,2.)==1.,"Both displayed roots must square to one")
	var playback:=Playback.new()
	check(playback.load_scene(scenes[5]),"Quarter-turn model did not load in the real playback engine")
	for turn in range(1,5):
		playback.seek(float(turn)*2.)
		check(is_equal_approx(playback.property(playback.objects.rotating_vector,"rotation"),-90.*turn),"Multiplication by j must rotate counterclockwise by a full quarter-turn")
	check(Examples.build({"text":"Solve this system using elimination. The coefficient determinant is D=847/9."}).is_empty(),"A supplied determinant without its matrix must not receive an invented numeric matrix")
	check(Examples.build({"title":"De Moivre powers","text":"Calculate (-6.0+j*(-3.0))^5 in rectangular form using De Moivre's theorem."}).is_empty(),"A generated complex-number power must not silently reuse the unit-j example")
	check(Examples.build({"text":"An unrelated electrical fact."}).is_empty(),"Unrelated facts must not receive a generic mathematical illustration")
	var rational_source:="Simplify fully and list all original excluded values: ((x-(-6))*(x-(-1)))/((x-(-6))*(x-(-3)))"
	var rational:=Examples.rational_parameters(rational_source)
	check(rational.get("excluded",[])==[-6.,-3.] and rational.get("numerator_root",0)==-1. and rational.get("hole_text","")=="5/3","Generated rational source retains both original exclusions and exact hole height")
	var rational_scene:=Examples.build({"text":rational_source})
	check(Document.compile(rational_scene).get("ok",false),"Exact rational source graph must compile in the production model")
	var branches: Array=rational_scene.get("objects",[]).filter(func(item):return str(item.id).begins_with("branch_"))
	check(branches.size()==3,"Curve must be split around both the removed hole and the vertical asymptote")
	# The real Canvas reserves (76,44) for axes and labels, leaving a 646×138
	# plot inside this 740×250 graph. Check actual expected canvas coordinates,
	# not an outer-rectangle mapping that can pass source-value checks off-curve.
	check(point(object(rational_scene,"excluded_hole")).distance_to(Vector2(319.555555555556,234.25))<.000001,"The hole ring must be centered on (-6,5/3) in the renderer's inner plot")
	var asymptote:=object(rational_scene,"vertical_asymptote")
	check(point(asymptote).distance_to(Vector2(534.888888888889,194))<.000001 and Vector2(asymptote.width,asymptote.height).is_equal_approx(Vector2(0,138)),"The vertical asymptote must share the plotted x=-3 and stay within the actual plot")
	check(str(rational_scene.title)=="Cancellation keeps both exclusions","The source graph header must fit without clipping its final condition")
	for branch: Dictionary in branches:
		var first_x:=float(branch.points.front()[0]);var last_x:=float(branch.points.back()[0])
		check(not (first_x<-6. and last_x>-6.) and not (first_x<-3. and last_x>-3.),"A sampled curve cannot bridge an excluded input")
		for sample: Array in branch.points:
			var x:=float(sample[0]);var original:=((x+6.)*(x+1.))/((x+6.)*(x+3.))
			check(absf(original-float(sample[1]))<.000000001,"A rational curve point differs from the original source expression")
	var rational_steps:=Examples.steps(rational_source)
	check(rational_steps.size()==5 and "(x + 1) / (x + 3)" in str(rational_steps[2].text) and "x ≠ -6; x ≠ -3" in str(rational_steps[2].text),"Worked simplification must preserve its original excluded values")
	check("Hole: (-6, 5/3)" in str(rational_steps[3].text) and "Vertical asymptote: x = -3" in str(rational_steps[3].text),"Hole and pole must be distinguished with the actual source values")
	check(str(rational_steps[4].text).ends_with("(1)/(3) = 1/3"),"An allowed source input must check against the original product fraction")
	var rational_summary:=Examples.closing_summary(rational_source)
	check(rational_summary.get("equation","")=="y = (x + 1) / (x + 3)","Final rational equation must show the actual reduced fraction")
	check(rational_summary.get("meaning","")=="Original exclusions: x ≠ -6, x ≠ -3\nHole: (-6, 5/3)\nVertical asymptote: x = -3","Final rational summary must preserve both original exclusions and the distinct hole/pole")
	check(Examples.closing_summary("(x²−1)/(x−1)").is_empty(),"An unrelated rational source must not inherit the generated example's final exclusions")
	var alternative:="Simplify fully and list all original excluded values: ((x-(1))*(x-(4)))/((x-(1))*(x-(2)))"
	check(Examples.rational_parameters(alternative).get("hole_text","")=="3" and "(x − 4) / (x − 2)" in str(Examples.steps(alternative)[2].text),"A different signed factor source must calculate its own graph and simplification")
	check(Examples.rational_parameters(rational_source.replace("/((x-(-6))", "/((x-(-5))")).is_empty(),"Different numerator/denominator factors cannot be cancelled")
	check(Examples.rational_parameters("(x²−1)/(x−1)").is_empty(),"Separate original-domain example must not inherit the generated source's exclusions")
	var rotations:=Examples.build({"title":"Rotating twice","text":"Projecting a point after two successive rotations yields the sine and cosine sum identities."})
	check(Document.compile(rotations).get("ok",false),"Successive-rotation model must compile")
	var origin:=point(object(rotations,"circle"));var radius:=float(object(rotations,"circle").radius)
	var first_unit:=(point(object(rotations,"first_point"))-origin)/radius
	var final_unit:=(point(object(rotations,"sum_point"))-origin)/radius
	check(absf(first_unit.x-cos(PI/6.))<.000001 and absf(first_unit.y+sin(PI/6.))<.000001,"First rotation must match the explicitly labeled thirty degrees")
	check(absf(final_unit.x-(cos(PI/6.)*cos(PI/4.)-sin(PI/6.)*sin(PI/4.)))<.000001 and absf(-final_unit.y-(sin(PI/6.)*cos(PI/4.)+cos(PI/6.)*sin(PI/4.)))<.000001,"Second rotation must satisfy both actual sum identities and canvas-axis orientation")
	check(object(rotations,"sum_sine").text=="sin(A+B) = sin A cos B + cos A sin B" and object(rotations,"sum_cosine").text=="cos(A+B) = cos A cos B − sin A sin B","Both complete rotation identities must retain their cross-term signs")
	for scene: Dictionary in scenes+[actual_matrix,rational_scene,rotations]:
		for item: Dictionary in scene.get("objects",[]):
			if item.get("type","")!="text":continue
			var baseline:=float(item.y)
			var ascent:=ThemeDB.fallback_font.get_ascent(int(item.get("font",32)))
			var descent:=ThemeDB.fallback_font.get_descent(int(item.get("font",32)))
			check(baseline-ascent>=76. and baseline<=495. and baseline+descent<=503.,"Caption must remain within the real canvas body clip: "+str(item.id))
	print("EDUCATIONAL_MATH_CONCEPTS ","PASS" if failures.is_empty() else "FAIL"," scenes=",scenes.size()," checks=",checks)
	quit(0 if failures.is_empty() else 1)
