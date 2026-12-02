extends RefCounted
## Bounded checks over the actual rendered model. These catch concrete
## contradictions; they do not pretend to prove arbitrary teaching prose.
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const NUMBERS:={"zero":0.,"one":1.,"two":2.,"three":3.,"four":4.,"five":5.,"six":6.,"seven":7.,"eight":8.,"nine":9.,"ten":10.}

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
	var pattern:=RegEx.create_from_string("^\\s*([IVRQtP])\\s*=.*?(?:\\(([AVCWsΩ])\\)|\\s+([AVCWsΩ]))[.]?$")
	for line in text.split("\n"):
		var match_value:=pattern.search(line)
		if match_value==null:continue
		var unit:=match_value.get_string(2)+match_value.get_string(3)
		if expected[match_value.get_string(1)]!=unit:return false
	return true
