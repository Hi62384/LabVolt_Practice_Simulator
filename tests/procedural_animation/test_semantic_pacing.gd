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

func test_contiguous_follow() -> void:
	var script: String="A small marker moves along a straight path. Its position changes as time passes, and the line helps us compare two positions."
	var source: Dictionary={"title":"Motion observation","visual_story":true,"objects":[{"id":"track","shape":"path","size":[6,.3],"points":[[-3,0],[3,0]],"material":"schematic"},{"id":"marker","shape":"sphere","size":[.4,.4],"material":"abstract"}],"beats":[{"say":"A small marker moves along a straight path.","focus":["track","marker"],"intent":"process","actions":[{"op":"follow","target":"marker","path":"track","to":.5}]},{"say":"Its position changes as time passes, and the line helps us compare two positions.","focus":["track","marker"],"intent":"process","actions":[{"op":"follow","target":"marker","path":"track","to":1.}]}]}
	var built:=Semantic.compile(source,script)
	check(built.get("ok",false),"Split motion fixture compiles: "+str(built.get("error","")))
	if not built.get("ok",false):return
	check(built.narration==script and built.receipt.pacing.scheduled_steps.size()==2,"Keep each spoken word and the two authored follow operations")
	check(built.receipt.pacing.motion_spans.size()==1,"The second movement spans both short cues")
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Paced follower loads")
	var id: String=built.receipt.identities.marker.body
	for beat in built.slide.beats:
		var window: Array=beat.animation_windows.visual
		player.seek(lerpf(float(window[0]),float(window[1]),.08))
		var before: Vector2=player.object_pose(player.objects[id],false).transform.origin
		player.seek(lerpf(float(window[0]),float(window[1]),.88))
		check(player.object_pose(player.objects[id],false).transform.origin.distance_to(before)>1.,"Every narrated movement cue contains real marker motion")
	player.seek(player.scene.duration)
	var end_pose: Transform2D=player.object_pose(player.objects[id],false).transform
	player.seek(0.);player.seek(player.scene.duration)
	check(end_pose.is_equal_approx(player.object_pose(player.objects[id],false).transform),"The continued transition seeks deterministically to its original endpoint")
	var literal:=source.duplicate(true)
	literal.beats[1].actions[0].cue="compare two positions"
	var paced:=Pacing.expand(literal)
	check(paced.ok and paced.receipt.motion_spans.is_empty(),"Literal later action never starts prematurely through continuation")

func run() -> void:
	test_contiguous_follow()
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
	# The three recorded voltage plans contain this exact final beat.
	# The new reversal cue previously split out a five-character "If we",
	# which compiled as geometry but was rejected by presentation playback.
	var reversal_text: String="Voltage is always measured between two points. If we reverse which point we're measuring relative to the other, the voltage changes sign."
	var reversal: Dictionary={"title":"Voltage polarity","director":{"panels":[{"id":"circuit","tool":"series_circuit","options":{"voltage":3.}}]},"beats":[{"say":reversal_text,"focus":["circuit"],"intent":"transform","actions":[{"op":"measure_between","target":"circuit"},{"op":"reverse_probes","target":"circuit","cue":"reverse which point"}]}]}
	for strict in [false,true]:
		var plan:=reversal.duplicate(true)
		plan.visual_story=strict
		var paced:=Pacing.expand(plan)
		check(paced.ok,"Exact voltage reversal cue expands in either pacing policy")
		if not paced.ok:continue
		check(" ".join(paced.source.beats.map(func(beat):return beat.say))==reversal_text,"Reversal pacing preserves every word")
		check(paced.source.beats.all(func(beat):return str(beat.say).length()>=Pacing.MIN_PRESENTATION_CHARS),"Every reversal clause meets the presentation minimum")
		var aligned: Array=paced.receipt.aligned_action_cues
		check(aligned.size()==1 and aligned[0].word_start==9 and aligned[0].clause_word_offset==0,"The reverse operation still starts on its exact literal cue")
		if aligned.size()==1:
			var spoken: Dictionary=paced.source.beats[int(aligned[0].compiled_index)]
			check(str(spoken.say).begins_with("reverse which point"),"Reversal is not shifted ahead of its spoken explanation")
		check(paced.receipt.scheduled_steps.filter(func(row):return row.operation=="reverse_probes").size()==1,"The physical probe reversal runs exactly once")
	# A cue immediately after a tiny introductory fragment cannot retain
	# a separate valid beat. The action stays in the enclosing clause.
	var early:=sample("Go. Turn the wheel through half a revolution.")
	early.beats[0].actions=[{"op":"rotate","target":"wheel","by":180.,"cue":"Turn the wheel"}]
	var early_result:=Pacing.expand(early)
	check(early_result.ok and early_result.source.beats.size()==1 and early_result.source.beats[0].say==early.beats[0].say,"A short lead-in remains part of a playable exact clause")
	if early_result.ok:
		var command: Dictionary=early_result.source.beats[0].actions[0]
		check(command.op=="rotate" and command.by==180. and not command.has("cue"),"A single-clause action is lowered without discarding its actual operation")
		check(early_result.receipt.aligned_action_cues.size()==1 and early_result.receipt.aligned_action_cues[0].clause_word_offset==1,"The receipt explicitly retains the cue's offset inside the merged clause")
	var many:=sample(recordings[1].narration)
	many.beats=[]
	for _i in 12:many.beats.append({"say":recordings[1].narration,"focus":["wheel"]})
	check(not Pacing.expand(many).ok,"Expansion is bounded and never silently truncates narration")
	print("SEMANTIC_PACING ","PASS" if errors.is_empty() else "FAIL"," checks=",checks)
	quit(0 if errors.is_empty() else 1)
