extends SceneTree
## Real compiler + declarative playback tests. No AI or synthetic voice is
## mistaken for native classroom readability or actual provider voice quality.
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")
const Plan=preload("res://scripts/campus/academics/educational_presentation_plan.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
var failures: Array[String]=[]

func check(condition: bool,message: String) -> void:
	if not condition:failures.append(message);printerr(message)

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var requirements: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/campus/curricula/lecture_requirements.json"))
	var fixtures: Array=[]
	for key in ["ELM253:1:quantities","ELM253:1:nodes"]:
		for original: Dictionary in requirements.segments[key].concepts:
			var fact:=original.duplicate(true);fact.id=key+":"+str(fact.slug);fixtures.append(fact)
	for fact: Dictionary in fixtures:
		var spec:=Content.authored(fact,"mr_bro")
		if spec.is_empty():continue
		var document:=Slides.compile(spec,0)
		check(document.get("ok",false),"Template rejected: "+str(fact.title)+" "+str(document.get("errors",[])))
		if not document.get("ok",false):continue
		var item:={"concept_ids":[fact.id],"method":"explain"}
		var review:=Slides.validate_education(document,{"trusted_facts":[fact]},item)
		check(review.ok,"Educational review rejected "+str(fact.title)+" "+str(review.errors))
		check(document.part_beats.size()==Speech.sentence_parts(document.narration).size(),"Speech mapping length differs")
		for beat in range(document.beats.size()):
			var state:=Slides.apply_beat(document,beat)
			for ref in state.highlight_ids:check(state.visible_ids.has(document.references[ref].element_id),"Narration highlighted a hidden object")
			var visible: Array=document.elements.filter(func(element):return element.id in state.visible_ids)
			for i in visible.size():
				check(Slides.CONTENT.encloses(visible[i].rect),"Element outside readable canvas")
				for j in range(i+1,visible.size()):check(not visible[i].rect.intersects(visible[j].rect),"Visible elements overlap")
		var bad:=spec.duplicate(true)
		bad.beats[0].focus_ids=["absent.wire"]
		check(not Slides.compile(bad,0).get("ok",false),"Missing narration-referenced diagram accepted")
		bad=spec.duplicate(true);bad.beats[0].animation_commands=[{"target":"missing","command":{"op":"play"}}]
		check(not Slides.compile(bad,0).get("ok",false),"Unknown animation target accepted")
	for name in ["Current and charge flow","Parallel endpoints","RMS meaning"]:
		var fact:={"id":"test","title":name,"text":"The required concept has meaningful scientific content."}
		var document:=Slides.compile({"title":name,"elements":[{"id":"text","kind":"text","text":"A definition without any explanatory illustration."}],"beats":[{"id":"b","narration":"Imagine the missing drawing while I talk about it.","focus_ids":["text"],"reveal_ids":["text"]}]},0)
		check(document.ok,"Negative fixture should be structurally valid")
		check(not Slides.validate_education(document,{"trusted_facts":[fact]},{"concept_ids":["test"],"method":"explain"}).ok,"Text-only educational failure accepted: "+name)
	check(Plan.numeric_equations_agree("(2 + (-2)) / 2 = 0 A"),"Correct signed average rejected")
	check(not Plan.numeric_equations_agree("6 / 2 = 4 A"),"Wrong calculation accepted")
	check(Plan.numeric_equations_agree("12/15000 = 0.0008 A = 0.8 mA"),"Correct real division and SI prefixes rejected")
	check(not Plan.numeric_equations_agree("2 A = 2 V"),"Incompatible physical units accepted")
	var sine_spec:=Content.authored({"id":"ac","title":"Alternating current","text":"Current reverses direction."})
	for object in sine_spec.elements[0].scene.objects:
		if object.id=="wave":object.y_label="current (V)"
	var inconsistent:=Slides.compile(sine_spec,0)
	check(not Slides.validate_education(inconsistent,{"trusted_facts":[{"id":"ac","title":"Alternating current"}]},{"concept_ids":["ac"]}).ok,"Graph quantity/unit inconsistency accepted")
	var rms:=Slides.compile(Content.authored({"id":"rms","title":"RMS meaning","text":"Both directions heat a fixed resistor."}),0)
	if rms.get("ok",false):
		check("root" not in Slides.apply_beat(rms,0).visible_ids,"RMS answer revealed before working")
		check("root" in Slides.apply_beat(rms,4).visible_ids,"RMS square-root step never revealed")
		check("demo" not in Slides.apply_beat(rms,4).visible_ids,"Old stage clutter survived a staged transition")
	var player:=Playback.new()
	check(player.load_scene(Content.sine_scene()),"Sine animation is invalid")
	if not player.scene.is_empty():
		player.seek(2.)
		check(absf(player.property(player.objects.vector,"rotation")+90.)<.001,"Quarter-turn vector does not match sine peak")
		check(absf(player.property(player.objects.projection_point,"y")-165.)<.001,"Sine projection is incorrect")
		player.command({"op":"pause"});var paused:=player.clock;player.advance(1.)
		check(is_equal_approx(player.clock,paused),"Paused animation advanced")
		player.command({"op":"play"});player.advance(1.)
		check(player.clock>paused,"Animation did not resume")
		check(player.command({"op":"seek","value":6.}),"Animation seek failed")
		check(player.command({"op":"speed","value":.5}),"Animation speed failed")
	check(player.load_scene(Content.math_scene("linear")),"Mathematical parameter demo failed")
	check(player.command({"op":"parameter","id":"slope","value":-1.}),"Validated parameter change failed")
	check(not player.command({"op":"parameter","id":"slope","value":1000.}),"Out-of-range parameter accepted")
	for kind in ["capacitor","inductor","complex","quadratic","linear","phase","trigonometry"]:
		var scene:=Content.storage_scene(kind) if kind in ["capacitor","inductor"] else Content.sine_scene("phase") if kind in ["phase","trigonometry"] else Content.math_scene(kind)
		check(Playback.new().load_scene(scene),"General concept animation invalid: "+kind)
	print("INTERACTIVE_PRESENTATION_QUALITY ","PASS" if failures.is_empty() else "FAIL", " (",fixtures.size()," curriculum fixtures)")
	quit(0 if failures.is_empty() else 1)
