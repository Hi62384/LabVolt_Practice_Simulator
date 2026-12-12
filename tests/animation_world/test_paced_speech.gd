extends SceneTree
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const Narration=preload("res://scripts/campus/academics/animation_narration.gd")
const Pacing=preload("res://scripts/procedural_animation/semantic_pacing.gd")
var errors: Array[String]=[]
var checks:=0
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:errors.append(message);push_error(message)
func run() -> void:
	var recordings: Array=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/pacing_recorded_narration.json"))
	for recording: Dictionary in recordings:
		var cues:=Pacing.clauses(recording.narration).map(func(part):return part.text)
		var parts:=Speech.presentation_parts(recording.narration,cues)
		check(Speech.valid_presentation_parts(parts,recording.narration),"Every measured narration retains exact spoken text")
		var pauses: Array=[]
		for _part in parts:pauses.append(0)
		var utterances:=Narration.plan(parts,pauses,recording.narration)
		check(utterances.size()==1,"Short visual clauses still use a single continuous provider utterance")
		var aligned:=Narration.align(parts,float(recording.measured_original_seconds))
		check(not aligned.is_empty() and aligned.durations.size()==parts.size(),"Measured utterance duration covers each visual cue")
		if not aligned.is_empty():
			var total:=0.
			for duration in aligned.durations:total+=duration
			check(absf(total-float(recording.measured_original_seconds))<.001,"Cue alignment preserves the complete measured audio duration")
			check(aligned.durations.max()<8.,"The original 38–47 second cue now has bounded audible visual intervals")
			check(not aligned.alignment_measured and aligned.alignment_source=="measured_utterance_estimated_cues","Estimated inner cues are not misrepresented as provider word timestamps")
	var many: Array=[]
	for _i in 35:many.append("The wheel turns around its fixed axle.")
	var exact:=" ".join(many)
	var parts:=Speech.presentation_parts(exact,many)
	check(parts.size()==35,"More than sixteen visual cues remain deliverable")
	var pauses: Array=[]
	for _part in parts:pauses.append(0)
	check(Narration.plan(parts,pauses,exact).size()==1,"Thirty-five short cues do not imply thirty-five provider calls")
	var oversized:=many.duplicate()
	for _i in 14:oversized.append("Another clearly bounded cue.")
	check(Speech.presentation_parts(" ".join(oversized),oversized).is_empty(),"Speech cue expansion retains a firm admission limit")
	print("PACED_SPEECH ","PASS" if errors.is_empty() else "FAIL"," checks=",checks)
	quit(0 if errors.is_empty() else 1)
