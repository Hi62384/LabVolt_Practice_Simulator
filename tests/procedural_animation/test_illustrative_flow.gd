extends SceneTree
## Independent checks for continuous, unmeasured display flow. Crossing
## measurements must keep their separate event-history implementation.
const Director=preload("res://scripts/procedural_animation/visual_director.gd")
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
var failures: Array[String]=[]
var checks:=0
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func resistance_at(at: float) -> float:
	if at<3.:return 2.
	if at<6.68:return lerpf(2.,4.,(at-3.)/3.68)
	if at<8.:return 4.
	if at<11.68:return lerpf(4.,1.,(at-8.)/3.68)
	return 1.

func independently_integrated(at: float) -> float:
	# Midpoint quadrature deliberately does not use the compiler's logarithm.
	var total:=0.
	var steps:=12000
	var dt:=at/float(steps)
	for step in steps:total+=.4/resistance_at((float(step)+.5)*dt)*dt
	return total

func test_compiled_resistance_scale() -> void:
	# The actual authoring path must normalize illustrative speed to the
	# initial resistance, even when a stated resistance is much larger than 1.
	var source: Dictionary={"title":"Resistance and relative flow","director":{"panels":[
		{"id":"circuit","tool":"series_circuit","options":{"qualitative":true,"resistance":"r"}}]},
		"model":{"parameters":{"r":[100.,100.,200.]}},"beats":[
		{"say":"Current flows around the closed circuit.","focus":["circuit"],"intent":"continuous"},
		{"say":"Increase resistance while keeping the same voltage.","focus":["circuit/resistance"],"intent":"process","actions":[{"op":"sweep","quantity":"r","to":200.}]},
		{"say":"The current now flows more slowly.","focus":["circuit/flow"],"intent":"continuous"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Qualitative resistance sweep compiles through the production authoring path: "+str(built.get("error","")))
	if not built.get("ok",false):return
	var scene: Dictionary=built.slide.elements[0].scene
	check(scene.objects.filter(func(item):return item.type=="value").is_empty(),"Qualitative circuit adds no invented numeric volt, ampere, or ohm readouts")
	check(scene.get("measurements",[]).is_empty(),"Illustrative resistance flow creates no fabricated physical measurement")
	var player:=Player.new()
	check(player.load_scene(scene),"Compiled resistance flow loads in production playback")
	var flow: Dictionary=player.objects.d1_flow
	check(flow.get("bindings",{}).has("progress") and not flow.get("bindings",{}).has("rate"),"Swept resistance uses continuous travel instead of elapsed time times the current speed")
	for row in [[1.,.22],[10.,.11]]:
		var at:=float(row[0]);var expected:=float(row[1])
		player.seek(at-.0001);var before:=player.property(flow,"progress")
		player.seek(at+.0001);var after:=player.property(flow,"progress")
		check(absf((after-before)/.0002-expected)<.00001,"100-to-200 resistance preserves relative display speed at "+str(at))
		var samples:=player.particle_samples(flow)
		check(not samples.is_empty() and samples.all(func(sample):return sample.position.is_finite()),"Compiled carrier positions remain finite at "+str(at))
		var resistance_fraction: float=.5 if at==1. else 1.
		var flow_fraction: float=1. if at==1. else .5
		check(absf(player.property(player.objects.d1_r_relative,"width")-246.*resistance_fraction)<.001,"Visible relative resistance follows the same swept model at "+str(at))
		check(absf(player.property(player.objects.d1_flow_relative,"width")-246.*flow_fraction)<.001,"Visible relative flow communicates the actual inverse relationship at "+str(at))
	player.seek(7.8);var expected_samples:=player.particle_samples(flow)
	player.seek(1.);player.seek(11.);player.seek(7.8)
	check(player.particle_samples(flow)==expected_samples,"Production resistance sweep preserves positions after backwards and forwards seeking")
	var fixed_source:=source.duplicate(true)
	fixed_source.beats=[source.beats[0].duplicate(true)]
	var fixed:=Semantic.compile(fixed_source)
	check(fixed.get("ok",false),"Otherwise identical fixed-resistance explanation compiles")
	if fixed.get("ok",false):
		var fixed_player:=Player.new();check(fixed_player.load_scene(fixed.slide.elements[0].scene),"Fixed-resistance explanation loads")
		fixed_player.seek(1.)
		check(absf(fixed_player.property(fixed_player.objects.d1_flow,"rate")-.22)<.00001,"Adding a later sweep does not change the initial display speed")

func test_scoped_zero_formatting() -> void:
	var source: Dictionary={"title":"Physical alternating current","director":{"panels":[
		{"id":"ac","tool":"ac_circuit","options":{"peak_voltage":12.,"resistance":12.,"period":8.}}]},
		"beats":[{"say":"The source voltage and current alternate together.","focus":["ac"],"intent":"continuous"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Physical AC zero formatting survives the production authoring path")
	if not built.get("ok",false):return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Physical AC with display tolerance loads")
	player.seek(2.)
	for id in ["d1_voltage","d1_current"]:
		var item: Dictionary=player.objects[id]
		var actual:=player.property(item,"value")
		check(is_finite(actual) and actual!=0.,"AC display tolerance leaves the real model value unchanged")
		check(player.formatted_value(actual,int(item.get("precision",2)),float(item.get("zero_tolerance",0.)))=="0.00","Machine epsilon at AC zero crossing prints zero")
	check(player.formatted_value(-1.602e-19,2)=="-1.60e-19","Default formatting preserves true electron charge")
	check(player.formatted_value(-1.602e-19,2,1e-30)=="-1.60e-19","A suitably scoped zero tolerance also preserves true electron charge")

func run() -> void:
	var scene: Dictionary={"version":2,"title":"Variable-speed unmeasured flow","duration":14.,"loop":false,"objects":[
		{"id":"route","type":"path","x":70.,"y":200.,"points":[[0.,0.],[100.,0.]],"color":"87baff"},
		{"id":"flow","type":"particles","route":"route","count":1,"phase":.071,"rate":.2,"motion":"flow","carrier":"packet","color":"59e3d0"}]}
	var integrated:=Director._integrated_flow(scene,"proof",.4,[2.,1.,4.],[{"at":3.,"to":4.},{"at":8.,"to":1.}])
	check(integrated.ok,"Increasing and decreasing positive ramps compile")
	scene.objects[1].bindings={"progress":integrated.expression}
	var player:=Player.new()
	check(player.load_scene(scene),"Cumulative illustrative motion is admitted")
	for at in [0.,1.,3.,4.1,6.68,8.,9.2,11.68,14.]:
		player.seek(float(at))
		var actual:=player.property(player.objects.flow,"progress")
		var independent:=independently_integrated(float(at))
		check(absf(actual-independent)<.000002,"Travel matches independent integration at "+str(at))
		var sample: Dictionary=player.particle_samples(player.objects.flow)[0]
		check(absf(float(sample.position.x)-fposmod(.071+independent,1.)*100.)<.0002,"Rendered carrier uses cumulative travel at "+str(at))
	for at in [1.,4.1,7.,9.2,12.]:
		player.seek(float(at)-.0001);var left:=player.property(player.objects.flow,"progress")
		player.seek(float(at)+.0001);var right:=player.property(player.objects.flow,"progress")
		check(absf((right-left)/.0002-.4/resistance_at(float(at)))<.00001,"Instantaneous speed follows reciprocal resistance at "+str(at))
	for boundary in [3.,6.68,8.,11.68]:
		player.seek(float(boundary)-.000001);var before:=player.property(player.objects.flow,"progress")
		player.seek(float(boundary)+.000001);var after:=player.property(player.objects.flow,"progress")
		check(absf(after-before)<.000002,"Carrier travel stays continuous at ramp boundary "+str(boundary))
	player.seek(5.25);var expected:=player.particle_samples(player.objects.flow)
	player.seek(13.);player.seek(1.);player.seek(5.25)
	check(player.particle_samples(player.objects.flow)==expected,"Arbitrary backwards and forwards seeks reproduce exact carrier positions")
	var measured:=scene.duplicate(true)
	measured.measurements=[{"id":"count","type":"crossings","source":"flow","at":.5,"start":0.,"end":14.,"direction":"net"}]
	var rejected:=Document.compile(measured)
	check(not rejected.ok and "cumulative" in str(rejected.get("error","")),"Crossing detector cannot report stale history for cumulative illustrative flow")
	var tracked:=scene.duplicate(true)
	tracked.objects[1].erase("bindings");tracked.objects[1].tracks={"progress":[[0.,0.],[14.,1.]]}
	tracked.measurements=measured.measurements
	check(not Document.compile(tracked).ok,"Tracked cumulative flow cannot bypass the measurement guard")
	check(not Director._integrated_flow({},"bad",.4,[1.,0.,4.],[{"at":0.,"to":2.}]).ok,"A zero-resistance bound is rejected before integrating")
	check(not Director._integrated_flow({},"bad",.4,[1.,1.,4.],[{"at":0.,"to":2.},{"at":1.,"to":3.}]).ok,"Overlapping ramps cannot rewrite earlier carrier travel")
	test_compiled_resistance_scale();test_scoped_zero_formatting()
	print("ILLUSTRATIVE_FLOW "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
