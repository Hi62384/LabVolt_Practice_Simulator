extends SceneTree
## Real notation layout, canonical board preparation, vector renderer and wire
## projection. No Main or provider; native marker contact is tested separately.
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
const Geometry=preload("res://scripts/campus/academics/board_equation_strokes.gd")
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Ink=preload("res://scripts/campus/academics/board_ink.gd")
var checks:=0
var samples:=0
var examples: Array=[]

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var fraction:=Primitives.equation_geometry("I = V / R^2")
	if not check(not fraction.get("paths",[]).is_empty() and fraction.rules.size()==1,"Fraction notation has no actual glyph/rule paths"):return
	var numerator:=glyph(fraction,"V")
	var denominator:=glyph(fraction,"R")
	var exponent:=glyph(fraction,"2")
	var rule: PackedVector2Array=fraction.rules[0]
	if not check(numerator.end.y<rule[0].y and denominator.position.y>rule[0].y,"Numerator and denominator are not separated by the fraction bar"):return
	if not check(exponent.end.y<denominator.get_center().y and exponent.position.x>denominator.end.x,"The power is not a raised superscript"):return
	var lower:=Primitives.equation_geometry("y = x^2 / t")
	var upper:=Primitives.equation_geometry("Y = X^2 / T")
	if not check(lower.paths!=upper.paths and lower.glyphs.any(func(item):return item.character=="x") and not lower.glyphs.any(func(item):return item.character=="X"),"Mathematical lowercase was replaced with uppercase"):return
	var logarithm:=Primitives.equation_geometry("y = log(x,2)")
	if not check(not logarithm.get("paths",[]).is_empty() and glyph(logarithm,"2").get_center().y>glyph(logarithm,"g").get_center().y,"The logarithm base is not a lower script"):return
	var radical:=Primitives.equation_geometry("y = sqrt(x)")
	if not check(not radical.get("paths",[]).is_empty() and radical.rules.size()==1 and radical.glyphs.any(func(item):return item.character=="√"),"A square root lost its radical or overbar"):return
	# Indexed circuit quantities are labels, not products of a variable and
	# its branch number. Verify real physical glyph input, including the unit
	# and explicit multiplication sign from the authoritative worked example.
	for value in ["P1 = 12 × 2 = 24 W","I1 = 12/6 = 2 A","V2 = I2 * R2"]:
		var literal:=Primitives.for_action({"fact":value})
		var letters: Array=[]
		Primitives.text_paths(value,true,letters)
		var written:=""
		for item: Dictionary in letters:written+=str(item.character)
		if not check(Primitives.equation_geometry(value).is_empty() and literal.kind=="text" and literal.text==value and not literal.paths.is_empty(),"Indexed quantity was interpreted as multiplication: "+value):return
		if not check(written==value.replace(" ",""),"Literal engineering ink changed a branch label, multiplication sign or unit: "+value):return
	if not check(not Primitives.equation_terms("y = atan2(x,2)").is_empty(),"Indexed-label guard misclassified atan2"):return
	for value in ["y = 2x","y = 1e3","y = 1e-3"]:
		if not verify(value):return
	for value in ["I = V / R^2","P = V^2 / R","y = x^2 / t","ω = 2*pi*f","y = sqrt(x)","y = log(x,2)","y = exp(x)","y = 1e-3","z = (x+1)/(t-2)","12^2 / 6 = 24"]:
		if not verify(value):return
	for letter in "abcdefghijklmnopqrstuvwxyz":
		if not verify(letter+" = "+letter+"^2"):return
	for name in ["pi","alpha","beta","gamma","delta","epsilon","theta","lambda","mu","rho","sigma","phi","omega"]:
		if not verify("y = "+name+"/2"):return
	var names:=Primitives.equation_geometry("y = mu+phi+omega")
	for expected in ["μ","φ","ω"]:
		if not check(names.glyphs.any(func(item):return item.character==expected),"A Greek variable was rendered as a different Latin name"):return
	# Complexity/unknown-glyph rejection must retain the complete trusted fact
	# in an explicit slide, never cut off an equation or substitute a box.
	for value in ["y = cbrt(x)","y = x^(x^(x^(x^(x^(x^(x^2))))))","y = ∫x dx"]:
		if not check(not Primitives.can_write_text(value),"Unsupported or unreadable notation accepted physical writing: "+value):return
		var action:=State.presentation_action({"type":"write_board","fact":value},true)
		if not check(action.type=="static_slide" and action.fact==value,"Unsupported notation was not routed to its complete slide"):return
		var slide:=State.slide_for({"title":"Mathematical notation"},action,1000.)
		if not check(" ".join(slide.pages)==value and State.prepare_note({},"bad",0,{"type":"write_board","fact":value},1000.).is_empty(),"Unsupported notation was clipped or generated partial physical ink"):return
	var cache: Dictionary=Primitives.equation_geometry("I = V / R^2")
	if not check(is_same(cache,Primitives.equation_geometry("I = V / R^2")),"Unchanged notation recompiles its font/layout geometry"):return
	var report:={"passed":true,"checks":checks,"examples":examples,"sampled_reveal_states":samples,"actual_fraction_paths":true,"actual_superscript_paths":true,"case_and_greek_preserved":true,"complete_slide_fallback":true,"scope":"Production notation layout, board paths, renderer and serialized late-join state; no Main, native graphics or AI provider."}
	var output:=OS.get_environment("LABVOLT_EQUATION_REPORT")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file==null:push_error("Cannot write notation report");quit(1);return
		file.store_string(JSON.stringify(report,"\t"));file.close()
	print("EQUATION_BOARD_STROKES PASS "+JSON.stringify({"checks":checks,"examples":examples.size(),"sampled_reveal_states":samples}));quit(0)

func glyph(geometry: Dictionary,character: String) -> Rect2:
	for item in geometry.get("glyphs",[]):
		if item.character==character:return item.bounds
	return Rect2()

func verify(value: String) -> bool:
	var geometry:=Primitives.equation_geometry(value)
	if not check(Primitives.can_write_text(value) and not geometry.get("paths",[]).is_empty(),"Supported expression has no physical ink: "+value):return false
	if not check(geometry.paths.size()<=Geometry.MAX_PATHS and int(geometry.points)<=Geometry.MAX_POINTS and geometry.bounds.size.x<=650.01 and geometry.bounds.size.y<=142.01,"Equation exceeds the reachable bounded region"):return false
	for item: Dictionary in geometry.glyphs:
		if not check(float(item.font_size)>=Geometry.MIN_FONT_SIZE,"Equation shrank a variable below the readable bound"):return false
	var note:=State.prepare_note({},value,0,{"type":"write_board","fact":value},1000.)
	if not check(not note.is_empty() and note.objects[0].kind=="equation" and note.objects[0].text==value and note.objects[0].paths==geometry.paths,"Host note did not retain the complete mathematical geometry"):return false
	var ink:=Ink.new();ink.configure(note.objects[0])
	if not check(ink.get_child_count()==0 and ink.paths==note.objects[0].paths and not ink.segments.is_empty(),"Equation renderer still uses an untraced widget/clip"):ink.free();return false
	if not check(is_equal_approx(float(note.duration),maxf(1.2,ink.total_seconds)) and absf(ink.total_length-float(geometry.travel_length))<1.5 and float(note.duration)<=maxf(1.2,ink.total_length/200.),"Host duration and rendered pen travel disagree"):ink.free();return false
	var snapshot: Dictionary=bytes_to_var(var_to_bytes(State.project_note(note,1001.)))
	var received:=State.receive_note(snapshot,881.)
	var remote:=Ink.new();remote.configure(received.objects[0])
	if not check(remote.paths==ink.paths and is_equal_approx(remote.total_length,ink.total_length) and is_equal_approx(State.remaining(received,882.),State.remaining(note,1002.)),"A skewed client reconstructed different paths or timing"):ink.free();remote.free();return false
	for index in 41:
		var ratio:=float(index)/40.
		ink.set_reveal(ratio);remote.set_reveal(ratio);samples+=1
		if not check(ink.marker_pixel().is_equal_approx(remote.marker_pixel()) and ink.completed_segments==remote.completed_segments and ink.pen_lifted==remote.pen_lifted,"Host/client stroke prefix or marker endpoint differs"):ink.free();remote.free();return false
		if ink.pen_lifted:
			if not check(ink.partial_segment.is_empty(),"Pen travel draws unwanted ink between glyphs"):ink.free();remote.free();return false
		elif not ink.partial_segment.is_empty():
			if not check(ink.partial_segment[-1].is_equal_approx(ink.endpoint),"Marker target differs from the actual revealed stroke end"):ink.free();remote.free();return false
	if not check(not ink.completed_segments.is_empty() and ink.endpoint.is_equal_approx(ink.paths[-1][-1]),"Full notation never finished its last physical stroke"):ink.free();remote.free();return false
	var complete_points:=ink.segments.filter(func(segment):return segment.ink).size()*2
	ink.set_reveal(.99);ink.set_reveal(.999999);ink.set_reveal(1.)
	if not check(ink.reveal==1. and ink.partial_segment.is_empty() and ink.completed_segments.size()==complete_points and ink.endpoint==ink.paths[-1][-1],"Near-complete cache skipped exact final ink: "+value):ink.free();remote.free();return false
	ink.set_reveal(.000001);ink.set_reveal(0.)
	if not check(ink.reveal==0. and ink.completed_segments.is_empty() and ink.partial_segment.is_empty() and ink.endpoint==ink.paths[0][0],"Near-empty cache retained ink after a complete erase: "+value):ink.free();remote.free();return false
	examples.append({"expression":value,"paths":ink.paths.size(),"duration_seconds":note.duration,"points":geometry.points})
	ink.free();remote.free()
	return true

func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value
