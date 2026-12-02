extends SceneTree
## Real compiler + declarative playback tests. No AI or synthetic voice is
## mistaken for native classroom readability or actual provider voice quality.
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")
const Plan=preload("res://scripts/campus/academics/educational_presentation_plan.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const MathSupport=preload("res://scripts/campus/academics/educational_math_support.gd")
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
	# Inspect actual rendered graph values without trusting an optional claims
	# field supplied by the same author who wrote the narration.
	var claimed_peak:=Content.authored({"id":"ac","title":"Alternating current","text":"Current reverses direction."})
	claimed_peak.beats[0].narration="The peak current is 2 amperes."
	claimed_peak.beats[0].focus_ids=["demo.wave"]
	var bad_peak:=Slides.compile(claimed_peak,0)
	check(bad_peak.ok and not bad_peak.has("claims"),"Peak contradiction fixture was not structurally independent of authored claims")
	check(not Slides.validate_education(bad_peak,{"trusted_facts":[{"id":"ac","title":"Alternating current"}]},{"concept_ids":["ac"]}).ok,"Narrated two-ampere peak was accepted for an actual one-ampere plot")
	claimed_peak.beats[0].narration="The peak current is 1 ampere."
	check(Slides.validate_education(Slides.compile(claimed_peak,0),{"trusted_facts":[{"id":"ac","title":"Alternating current"}]},{"concept_ids":["ac"]}).ok,"Correct plotted peak was rejected")
	claimed_peak.beats[0].narration="The peak voltage is 1 volt."
	check(not Slides.validate_education(Slides.compile(claimed_peak,0),{"trusted_facts":[{"id":"ac","title":"Alternating current"}]},{"concept_ids":["ac"]}).ok,"Narrated voltage was accepted for a current axis")
	var series:=Content.circuit("series")
	check(Plan._topology_supports(series,"series"),"Real single-path series circuit was rejected")
	series.circuit.branches.append({"parts":[{"kind":"resistor","label":"Bypass"}]})
	check(not Plan._topology_supports(series,"series"),"Two resistors with a parallel bypass were accepted as one series path")
	series.lesson_diagram="series"
	check(not Plan._topology_supports(series,"series"),"A series label overrode the actual parallel topology")
	var volt:=Content.authored({"id":"v","title":"Voltage and energy","text":"Energy transferred for each coulomb."})
	var component: Array=volt.elements[0].scene.objects.filter(func(object):return object.id=="resistor")
	check(component.size()==1 and component[0].type=="path" and "opposite sides of this resistor" in str(volt.beats[0].narration),"Voltage difference was illustrated across an uninterrupted ideal wire")
	var flow:=Slides.compile(Content.authored({"id":"i","title":"Current and charge flow","text":"Charge crossing a marked section."}),0)
	var arrow_rect: Rect2=flow.references["demo.electron_direction"].rect
	var demo_rect: Rect2=flow.elements.filter(func(element):return element.id=="demo")[0].rect
	var scale_value:=minf(demo_rect.size.x/960.,demo_rect.size.y/520.)
	var origin:=demo_rect.get_center()-Vector2(960,520)*scale_value*.5
	check(arrow_rect.has_point(origin+Vector2(185,225)*scale_value) and arrow_rect.size.x>160.*scale_value,"Leftward arrow reference did not include its actual tip and shaft")
	for pair in [["change of base gives ln 8/ln 2 = 3.","ln 8/ln 2 = 3"],["The wave y = 3 + sin t never reaches zero.","y = 3 + sin t"],["The angle gives sin θ = 3/5 and cos θ = 4/5.","sin θ = 3/5"],["Angular frequency is given by ω = 2πf.","ω = 2πf"]]:
		check(MathSupport.formula(pair[0])==pair[1],"Formula excerpt changed the mathematical expression: "+str(pair))
	check(MathSupport.formulas("V = 12 V\nR = 15000 Ω\nFind current I")==["V = 12 V","R = 15000 Ω"],"A worked-example given quantity disappeared during excerpting")
	check("infinitely" in Content.simple_language("There are infinitely many solutions."),"Plain-language wording changed a mathematical qualifier")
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
