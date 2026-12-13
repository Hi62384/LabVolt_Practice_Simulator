extends SceneTree
## Sentence windows preserve spoken math and exact beat boundaries.
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
var failures: Array[String]=[]

func check(ok: bool,message: String) -> void:
	if not ok:failures.append(message);push_error(message)

func _initialize() -> void:
	for pair in [
		["The sum is three plus four j.","Draw the complex number on the plane."],
		["We measure 12 V.","Compare the two readings."],
		["Current is 2 A.","Keep the current constant."],
		["Set the variable X.","Now substitute its value."],
		["The unknown is a.","Solve for that unknown."],
		["Dr. J. Smith measured 12.5 volts.","The second result is 6.25 volts."],
		["John Q. Public compares the circuits.","The voltages agree."],
		["J. R. R. Tolkien wrote this.","Another complete sentence follows."],
		["Use the U.S. standard for this example.","Now compare the alternative."]
	]:
		var line:=" ".join(pair)
		check(Speech.sentence_parts(line)==pair,"Whole-sentence narration must retain exactly these boundaries: "+line)
		check(Speech.sentence_parts(line,false)==[pair[0]],"Streaming lookahead emits the completed first sentence without splitting its titles, initials or decimals: "+line)
	check(Speech.sentence_parts("The voltage is 12.",false).is_empty(),"An unfinished stream cannot mistake a possible decimal for a completed sentence.")
	var long_line:="First. Second. Third. Fourth. Fifth. Sixth. Seventh."
	var bounded:=Speech.sentence_parts(long_line)
	check(bounded.size()==Speech.MAX_SENTENCE_PARTS and " ".join(bounded)==long_line,"The bounded synthesis window retains every word in a long reply.")
	print("SPEECH_SENTENCE_BOUNDARIES ","PASS" if failures.is_empty() else "FAIL"," math variables, SI units, titles, name initials, decimals and streaming lookahead")
	quit(0 if failures.is_empty() else 1)
