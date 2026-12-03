extends SceneTree
const Visuals=preload("res://scripts/campus/academics/educational_switching_visuals.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
var checks:=0
var failures: Array[String]=[]
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);printerr(message)
func run() -> void:
	var deactivation:=Visuals.deactivation()
	check(Document.compile(deactivation).get("ok",false),"Source replacement scene obeys the bounded document contract")
	var objects: Dictionary={}
	for object in deactivation.objects:objects[object.id]=object
	check(objects.short.width==250. and not objects.short.has("start"),"Zero voltage source is a continuous short")
	check(objects.open_left.x+objects.open_left.width<objects.open_right.x,"Zero current source has a real circuit gap")
	check("dependent" in objects.retained.text and "resistances" in objects.retained.text,"Other source and resistance constraints remain explicit")
	check("3 V" not in JSON.stringify(deactivation),"Deactivation cannot reuse the unrelated positive-three-volt resistor example")
	var bridge:=Visuals.bridge()
	check(Document.compile(bridge).get("ok",false),"H-bridge scene compiles without increasing object or expression limits")
	var player:=Playback.new()
	check(player.load_scene(bridge),"H-bridge loads in the actual playback runtime")
	if not player.scene.is_empty():
		for time in [1.,4.]:
			player.seek(time)
			var positive: bool=time<3.
			for switch in ["s1","s2","s3","s4"]:
				var closed: bool=switch in (["s1","s4"] if positive else ["s2","s3"])
				check(is_zero_approx(player.property(player.objects[switch],"rotation"))==closed,"Only the intended diagonal conducts at "+str(time)+": "+switch)
				if not closed:check(Vector2(0,60).rotated(deg_to_rad(player.property(player.objects[switch],"rotation"))).distance_to(Vector2(0,60))>20.,"An open switch must show a legible physical gap")
			check(player.visible_at_time(player.objects.current_forward)==positive and player.visible_at_time(player.objects.current_reverse)!=positive,"Current reverses with voltage for the specified resistive load")
			check(player.visible_at_time(player.objects.positive_voltage)==positive and player.visible_at_time(player.objects.negative_voltage)!=positive,"Voltage label follows actual bridge state")
		check(player.objects.load.points[0]==[390,260] and player.objects.load.points[-1]==[570,260],"Load joins the two leg midpoints through their leads")
	var provider:=Provider.new()
	for entry in [["ETY155",9,["Zero voltage source","Zero current source"]],["ELM253",10,["Bridge states","Bipolar square wave"]]]:
		var source:=Sources.build(provider.lesson(entry[0],entry[1],"lecture",420,2,147),{"course_id":entry[0],"week":entry[1],"kind":"lecture"})
		for title in entry[2]:
			var matches: Array=source.facts.filter(func(fact):return fact.title==title)
			check(matches.size()==1,"Real curriculum fact exists: "+title)
			if matches.size()==1:check(not Visuals.build(matches[0]).is_empty(),"Real source selects its circuit model: "+title)
	check(Visuals.build({"title":"Linear equations","text":"Set x to zero in this equation."}).is_empty(),"Unrelated mathematical zero does not select an electrical diagram")
	print("EDUCATIONAL_SWITCHING_VISUALS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
