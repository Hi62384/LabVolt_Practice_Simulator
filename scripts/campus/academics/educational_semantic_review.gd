extends RefCounted
## Bounded checks over the actual rendered model. These catch concrete
## contradictions; they do not pretend to prove arbitrary teaching prose.
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const MathSupport=preload("res://scripts/campus/academics/educational_math_support.gd")
const GeneratedMath=preload("res://scripts/campus/academics/educational_generated_math_examples.gd")
const GraphGeometry=preload("res://scripts/procedural_animation/graph_geometry.gd")
const NUMBERS:={"zero":0.,"one":1.,"two":2.,"three":3.,"four":4.,"five":5.,"six":6.,"seven":7.,"eight":8.,"nine":9.,"ten":10.}

static func visible_artwork(document: Dictionary) -> Array[String]:
	var errors: Array[String]=[]
	var font: Font=ThemeDB.fallback_font
	for element in document.get("elements",[]):
		if element.kind!="animation":continue
		for object in element.scene.get("objects",[]):
			if object.type=="graph":
				var size:=GraphGeometry.plot_size(Vector2(float(object.get("width",120.)),float(object.get("height",72.))),object.has("legend"))
				if size.x<GraphGeometry.MINIMUM_PLOT_SIZE.x or size.y<GraphGeometry.MINIMUM_PLOT_SIZE.y:errors.append("Graph "+str(object.id)+" is too small to render after its axis margins.")
			if object.type!="text" or object.has("parent") or object.get("bindings",{}).has("y") or object.get("tracks",{}).has("y") or not is_zero_approx(float(object.get("rotation",0.))):continue
			var font_size:=int(object.get("font",30));var baseline:=float(object.get("y",0.))
			if baseline-font.get_ascent(font_size)<76.-.001 or baseline+font.get_descent(font_size)>503.+.001:errors.append("Label "+str(object.id)+" clips under the canvas header or footer.")
	return errors

static func _source_expression(source: String) -> String:
	var waveform:=GeneratedMath.waveform_parameters(source)
	if not waveform.is_empty():return "(%s)+(%s)*%s(2*pi*(x-(%s))/(%s))"%[str(waveform.offset),str(waveform.amplitude),str(waveform.kind),str(waveform.shift),str(waveform.period)]
	if "y = 3 + sin t" in source:return "3+sin(x)"
	if "y = 2 + 3 sin(360(t − 1)/4)" in source:return "2+3*sin(2*pi*(x-1)/4)"
	if "3 sin(2t + π/2)" in source:return "3*sin(2*x+pi/2)"
	if "sin t + cos t = √2 sin(t + π/4)" in source:return "sin(x)+cos(x)"
	var equation:=MathSupport.formula(source).split("=")
	if equation.size()!=2:return ""
	var lhs:=str(equation[0]).strip_edges();var rhs:=str(equation[1]).strip_edges()
	var expression:=MathSupport.ascii(rhs if lhs=="y" else lhs if rhs=="0" else "")
	if "x" not in expression or "^2" not in expression:return ""
	# This rejects unresolved coefficient symbols before any graph comparison.
	return expression if MathSupport.Math.evaluate(expression,{"x":.375},"radians").get("ok",false) else ""

static func source_graphs(document: Dictionary,facts: Array) -> Array[String]:
	# A counterexample is sufficient to reject a plotted curve. Agreement at
	# these bounded samples is not presented as a general symbolic proof.
	var errors: Array[String]=[]
	var graphs: Array=[]
	for element in document.get("elements",[]):
		if element.kind!="animation":continue
		var player:=Playback.new()
		if not player.load_scene(element.scene):continue
		for object in player.scene.objects:
			if object.type=="graph" and object.has("function") and not object.has("x_function"):graphs.append({"player":player,"object":object})
	if graphs.is_empty():return errors
	for fact in facts:
		var source:=str(fact.get("text",""));var expression:=_source_expression(source)
		if expression.is_empty():continue
		var matches:=false
		for graph in graphs:
			var agrees:=true
			for index in 11:
				var x:=lerpf(float(graph.object.x_min),float(graph.object.x_max),float(index)/10.)
				var expected:=MathSupport.Math.evaluate(expression,{"x":x},"radians")
				if not expected.get("ok",false):continue
				var actual: float=graph.player.sample(graph.object.id,x)
				if not is_finite(actual) or absf(actual-float(expected.value))>.0001*maxf(1.,absf(float(expected.value))):agrees=false;break
			if agrees:matches=true;break
		if not matches:errors.append("The rendered curve contradicts the supplied mathematical expression.")
	return errors

static func graph_claims(document: Dictionary) -> Array[String]:
	var errors: Array[String]=[]
	var players: Dictionary={}
	for element in document.get("elements",[]):
		if element.kind!="animation":continue
		var player:=Playback.new()
		if player.load_scene(element.scene):players[element.id]=player
	var pattern:=RegEx.create_from_string("(?i)\\b(peak|amplitude|maximum|minimum)\\s*(?:current|voltage|value)?\\s*(?:is|of|equals|=|:)\\s*([−-]?[0-9]+(?:[.][0-9]+)?|zero|one|two|three|four|five|six|seven|eight|nine|ten)\\s*(amperes?|amps?|volts?|A\\b|V\\b)?")
	for beat in document.get("beats",[]):
		for instruction in beat.get("animation_commands",[]):
			if players.has(str(instruction.get("target",""))):players[instruction.target].command(instruction.command)
		for claim: RegExMatch in pattern.search_all(str(beat.narration)):
			var graphs: Dictionary={}
			for ref in beat.get("focus_ids",[]):
				var reference: Dictionary=document.get("references",{}).get(str(ref),{})
				var id:=str(reference.get("element_id",""))
				if not players.has(id):continue
				var player: RefCounted=players[id]
				for object in player.scene.get("objects",[]):
					if object.type=="graph" and (not reference.has("object_id") or reference.object_id==object.id):graphs[id+"."+str(object.id)]={"player":player,"object":object}
			# Two overlaid waveforms need an exact graph reference to disambiguate.
			if graphs.size()!=1:continue
			var graph: Dictionary=graphs.values()[0]
			var object: Dictionary=graph.object
			if object.has("x_function") or object.has("data_series"):continue
			var values: Array[float]=[]
			if object.has("function"):
				for index in 129:
					var value: float=graph.player.sample(object.id,lerpf(float(object.x_min),float(object.x_max),float(index)/128.))
					if is_finite(value):values.append(value)
			else:
				for point in object.get("points",[]):values.append(float(point[1]))
			if values.is_empty():continue
			var low: float=values.min();var high: float=values.max()
			var actual:=low if claim.get_string(1).to_lower()=="minimum" else (high-low)*.5 if claim.get_string(1).to_lower()=="amplitude" else high
			var literal:=claim.get_string(2).to_lower()
			var claimed: float=NUMBERS.get(literal,float(literal.replace("−","-")))
			var unit:=claim.get_string(3).to_lower()
			var axis:=str(object.get("y_label","")).to_lower()
			if not unit.is_empty() and ((unit.begins_with("a") and "(v)" in axis) or (unit.begins_with("v") and "(a)" in axis)):errors.append("Narrated graph quantity and axis unit disagree.")
			if absf(actual-claimed)>.015*maxf(1.,absf(actual)):errors.append("Narrated "+claim.get_string(1)+" disagrees with the plotted values.")
	return errors

static func equation_units(text: String,electrical: bool) -> bool:
	if not electrical:return true
	# Only explicitly labelled electrical assignments are checked. Mathematical
	# uses of the same letters and unlabeled expressions are not guessed at.
	var expected:={"I":"A","V":"V","R":"Ω","Q":"C","t":"s","P":"W"}
	var pattern:=RegEx.create_from_string("^\\s*([IVRQtP])(?:[0-9₀₁₂₃₄₅₆₇₈₉]+)?\\s*=.*?(?:\\(([AVCWsΩ])\\)|\\s+([AVCWsΩ]))[.]?$")
	# Two givens on one visual line remain two independent assignments.
	# Otherwise `V = 12 V; R1 = 6 Ω` assigns the last unit to the first symbol.
	for line in text.replace(";","\n").split("\n"):
		var match_value:=pattern.search(line)
		if match_value==null:continue
		var unit:=match_value.get_string(2)+match_value.get_string(3)
		if expected[match_value.get_string(1)]!=unit:return false
	return true
