extends SceneTree
const Pacing=preload("res://scripts/procedural_animation/semantic_pacing.gd")
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
var errors: Array[String]=[]
var checks:=0

func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:errors.append(message);push_error(message)

func sample(text: String) -> Dictionary:
	return {"title":"A narrated mechanism","objects":[{"id":"wheel","shape":"gear","material":"metal","teeth":12,"bindings":{"rotation":"30*t"}}],"beats":[{"say":text,"focus":["wheel"],"intent":"continuous"}]}

func run() -> void:
	var recordings: Array=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/pacing_recorded_narration.json"))
	for recording: Dictionary in recordings:
		var source:=sample(recording.narration)
		var before:=JSON.stringify(source)
		var result:=Pacing.expand(source)
		check(result.ok,"Recorded narration expands")
		if not result.ok:continue
		check(JSON.stringify(source)==before,"Pacing never changes the supplied source")
		check(" ".join(result.source.beats.map(func(beat):return beat.say))==recording.narration,"Every recorded word remains in the original order")
		check(result.source.beats.size()>=7,"A 38–47 second source cannot remain one visual cue")
		check(result.source.beats.all(func(beat):return str(beat.say).split(" ",false).size()<=16),"Recorded long narration becomes clauses of at most sixteen words")
		check(result.receipt.segments.all(func(segment):return segment.source_index==0 and segment.word_end>segment.word_start),"Every expansion identifies its original beat and ordered words")
		var compiled:=Semantic.compile(source,recording.narration)
		check(compiled.get("ok",false),"Exact narration compiles after automatic pacing: "+str(compiled.get("error","")))
		if compiled.get("ok",false):
			check(compiled.slide.beats.size()==result.source.beats.size(),"Every clause reaches the actual slide")
			check(compiled.semantic_source.beats.size()==1,"Repair retains original authored beat indices")
			check(compiled.receipt.pacing.segments.size()==compiled.slide.beats.size(),"Compiled receipt includes actual cue provenance")
			var clock:=0.
			for beat: Dictionary in compiled.slide.beats:
				check(is_equal_approx(beat.animation_windows.visual[0],clock),"Paced scene windows have no gap or reset")
				clock=float(beat.animation_windows.visual[1])
			var player:=Player.new()
			check(player.load_scene(compiled.slide.elements[0].scene),"Paced scene loads in production playback")
			player.seek(clock*.7)
			var state:=player.object_pose(player.objects[compiled.receipt.identities.wheel.group])
			player.seek(0.);player.seek(clock*.7)
			check((state.transform as Transform2D).is_equal_approx(player.object_pose(player.objects[compiled.receipt.identities.wheel.group]).transform),"Pacing preserves deterministic seeking")
	var two_panels: Dictionary={"title":"Inside a wire","director":{"panels":[{"id":"copper","tool":"material_section","options":{"material":"copper"}},{"id":"atoms","tool":"particle_structure","options":{}}]},"beats":[{"say":"Let's start by looking inside a copper wire. Everything is made of atoms, and inside these atoms are particles called electrons.","focus":["copper","atoms"],"intent":"inspect","actions":[{"op":"reveal_interior","target":"copper"}]}]}
	var split:=Pacing.expand(two_panels)
	check(split.ok,"Two detailed panels can be sequenced by narration")
	if split.ok:
		check(split.source.beats[0].focus==["copper"] and split.source.beats[-1].focus==["atoms"],"Wire inspection precedes the narrated atom detail")
		var actions: Array=[]
		for beat in split.source.beats:
			actions.append_array(beat.get("actions",[]))
			for action in beat.get("actions",[]):check(action.target in beat.focus,"An operated panel always remains visible")
		check(actions==two_panels.beats[0].actions,"A cutaway operation executes once rather than restarting for each clause")
	var wrong_focus:=two_panels.duplicate(true)
	wrong_focus.beats[0].focus=["atoms"];wrong_focus.beats[0].actions=[]
	var corrected:=Pacing.expand(wrong_focus)
	check(corrected.ok and corrected.source.beats[0].focus==["copper"] and corrected.source.beats[-1].focus==["atoms"],"An explicitly named declared wire is shown before its narrated atomic detail, even when the source focused the atom too early")
	var invalid_role:=two_panels.duplicate(true)
	invalid_role.beats=[{"say":"The atom contains positive protons and negative electrons.","focus":["copper/not_a_real_role","atoms"],"intent":"inspect"},{"say":"A copper wire carries mobile charge.","focus":["copper"],"intent":"inspect"}]
	var retained:=Pacing.expand(invalid_role)
	check(retained.ok and retained.receipt.authored_focuses[0].focus==invalid_role.beats[0].focus,"Pacing retains every original role reference for downstream validation even when the active view changes")
	var invalid_result:=Semantic.compile(invalid_role)
	check(not invalid_result.get("ok",false) and str(invalid_result.get("field","")).begins_with("beats[0].focus"),"An invalid qualified focus cannot disappear during otherwise valid view selection")
	var shared_name: Dictionary={"title":"Current and its calculation","director":{"panels":[{"id":"two_amps","tool":"flux_meter","options":{}},{"id":"current_ratio","tool":"ratio","options":{}}]},"beats":[{"say":"This is what we call electric current. The more charge that passes through the wire each second, the greater the current.","focus":["two_amps"],"intent":"process","actions":[{"op":"demonstrate_flow","target":"two_amps"}]},{"say":"To calculate current, divide the charge by the elapsed time.","focus":["current_ratio"],"intent":"inspect","actions":[]}]}
	var shared_name_result:=Pacing.expand(shared_name)
	check(shared_name_result.ok and shared_name_result.source.beats[0].focus==["two_amps"],"A generic quantity name does not steal focus from the running experiment")
	check(shared_name_result.ok and shared_name_result.source.beats.back().focus==["current_ratio"],"The calculation remains a distinct narrated step")
	var shared_update: Dictionary={"title":"Charge crosses a plane","director":{"panels":[{"id":"meter","tool":"flux_meter","options":{}}]},"beats":[{"say":"Two packets cross the counting plane as the charge increases.","focus":["meter"],"intent":"process","actions":[{"op":"demonstrate_flow","target":"meter"},{"op":"sweep","quantity":"charge","to":2.}]}]}
	var shared_result:=Pacing.expand(shared_update)
	check(shared_result.ok and shared_result.source.beats.size()==1 and shared_result.source.beats[0].actions==shared_update.beats[0].actions,"A targetless shared-model sweep stays with the visible mechanism rather than requiring another panel")
	var paired: Dictionary={"title":"Mechanism and measurement","director":{"panels":[{"id":"mechanism","tool":"assembly","options":{}},{"id":"trace","tool":"graph","options":{}}]},"beats":[{"say":"The rotor turns while its linked measurement appears on the graph.","focus":["mechanism","trace"],"intent":"process","actions":[{"op":"rotate","target":"mechanism/rotor","by":180.},{"op":"draw","target":"trace"}]}]}
	var paired_result:=Pacing.expand(paired)
	check(paired_result.ok and paired_result.source.beats.size()==1 and paired_result.source.beats[0].focus==paired.beats[0].focus and paired_result.source.beats[0].actions==paired.beats[0].actions,"An explicit assembly and shared-model graph retain one joint view while either is operated")
	var fragmented:=sample("Before we start working with AC circuits, there are a few important things")
	fragmented.beats.append({"say":"we need to understand.","focus":["wheel"],"intent":"inspect","actions":[]})
	var joined:=Pacing.expand(fragmented)
	check(joined.ok and joined.source.beats.size()==1 and joined.source.beats[0].say=="Before we start working with AC circuits, there are a few important things we need to understand.","Provider-authored trailing fragment is merged without rewriting the sentence")
	check(joined.receipt.segments[0].source_indices==[0,1],"Merged narration preserves both original source beat indices")
	var short:=sample("The wheel turns around its fixed central axle.")
	check(Pacing.expand(short).source==short,"Already short authored cues retain their data")
	var long_action:=sample(recordings[0].narration)
	long_action.beats[0].actions=[{"op":"rotate","target":"wheel","by":180.}]
	var action_result:=Pacing.expand(long_action)
	var operations: Array=[]
	for beat in action_result.source.beats:operations.append_array(beat.get("actions",[]))
	check(operations.size()==1 and operations[0].by==180.,"Splitting does not multiply a physical turn")
	var mapped:=Pacing.remap_failure({"ok":false,"field":"beats[6].actions","error":"beats[6].actions: Invalid target.","errors":["beats[6].actions: Invalid target."]},action_result.receipt)
	check(mapped.field=="beats[0].actions" and mapped.errors[0].begins_with("beats[0]"),"Compiler repair maps back to the provider's original beat")
	var raw:=sample(recordings[0].narration)
	raw.erase("objects")
	raw.raw_scene={"version":2,"title":"Authored timeline","duration":12.,"objects":[{"id":"wheel","type":"circle","x":200.,"y":220.,"radius":24.,"bindings":{"x":"200+10*t"}}]}
	raw.beats.append({"say":"The marker finally reaches the end of its path.","focus":["wheel"],"intent":"result"})
	var raw_result:=Semantic.compile(raw)
	check(raw_result.get("ok",false),"An explicit renderer timeline accepts additional narration cues")
	if raw_result.get("ok",false):
		check(is_equal_approx(raw_result.slide.beats[-1].animation_windows.visual[0],6.) and is_equal_approx(raw_result.slide.beats[-1].animation_windows.visual[1],12.),"Pacing does not shift another authored raw-scene interval")
	var many:=sample(recordings[1].narration)
	many.beats=[]
	for _i in 12:many.beats.append({"say":recordings[1].narration,"focus":["wheel"]})
	check(not Pacing.expand(many).ok,"Expansion is bounded and never silently truncates narration")
	print("SEMANTIC_PACING ","PASS" if errors.is_empty() else "FAIL"," checks=",checks)
	quit(0 if errors.is_empty() else 1)
