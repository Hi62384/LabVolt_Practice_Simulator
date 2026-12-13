extends SceneTree
const Document=preload("res://scripts/procedural_animation/document.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Layout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
var checks:=0

func _initialize() -> void:call_deferred("run")

func expect(condition: bool,message: String) -> void:
	checks+=1
	if not condition:
		push_error(message)
		quit(1)
		assert(condition,message)

func scene() -> Dictionary:
	return {"version":1,"title":"Measure moving charge","duration":20.,"parameters":{"drive":[.5,-4.,4.]},"objects":[
		{"id":"wire","type":"path","x":100.,"y":130.,"points":[[0.,0.],[100.,0.],[100.,300.]],"color":"82c8dc"},
		{"id":"charges","type":"particles","x":100.,"y":130.,"points":[[0.,0.],[100.,0.],[100.,300.]],"count":4,"radius":5.,"motion":"flow","carrier":"packet","bindings":{"rate":"drive"}},
		{"id":"charge_value","type":"value","x":400.,"y":260.,"width":350.,"text":"Illustrative charge packets","unit":"C","bindings":{"value":"charge"}},
		{"id":"time_value","type":"value","x":400.,"y":350.,"width":350.,"text":"Elapsed time","unit":"s","bindings":{"value":"seconds"}},
		{"id":"current_value","type":"value","x":400.,"y":440.,"width":350.,"text":"Measured average current","unit":"A","bindings":{"value":"current"}}],"measurements":[
		{"id":"crossings","type":"crossings","source":"charges","at":.5,"start":0.,"end":10.,"direction":"net"},
		{"id":"charge","type":"derived","expression":"crossings*.25","unit":"C"},
		{"id":"seconds","type":"elapsed","start":0.,"end":10.,"unit":"s"},
		{"id":"current","type":"derived","expression":"charge/maxf(seconds,.001)","unit":"A"}]}

func run() -> void:
	var original:=scene()
	var checked:=Document.compile(original)
	expect(checked.ok,str(checked.get("error","")))
	var player:=Playback.new()
	expect(player.load_scene(original),"Scene loads")
	expect(player.formatted_value(-1.602176634e-19,3)=="-1.602e-19","Electron-scale signed values use supported scientific formatting")
	expect(player.formatted_value(1e9,2)=="1.00e+09","Large values have an explicit signed exponent")
	expect(player.formatted_value(999999999.,2)=="1.00e+09","Scientific rounding carry normalizes the significand and exponent")
	expect(player.formatted_value(.009999,2)=="1.00e-02","Small-value rounding carry preserves the correct magnitude")
	expect(player.formatted_value(0.,2)=="0.00" and player.formatted_value(-0.,2)=="0.00","Zero has stable fixed notation without a negative-zero label")
	expect(player.formatted_value(-12.345,2)=="-12.35" and player.formatted_value(.001,0)=="1e-03","Fixed rounding and zero-digit scientific notation remain readable")
	expect(player.formatted_value(1e-300,2)=="1.00e-300","Very small finite values retain their exponent")
	expect(player.formatted_value(NAN)=="—" and player.formatted_value(INF)=="—","Nonfinite values have an explicit nondiagnostic display fallback")
	player.seek(.5)
	expect(player.measurements.crossings==1.,"One actual crossing by t=.5; initial boundary isn't counted")
	var moving: Array=player.particle_samples(player.objects.charges)
	expect(moving[1].position.distance_to(Vector2(100.,100.))<.001,"Particles move by complete path arclength, including vertical wire")
	player.seek(2.)
	expect(player.measurements.crossings==4. and player.measurements.charge==1. and player.measurements.current==.5,"Current uses observed charge / elapsed seconds")
	var positions_before:=player.particle_samples(player.objects.charges)
	expect(player.command({"op":"parameter","id":"drive","value":1.}),"Change current during measurement")
	expect(player.particle_samples(player.objects.charges)==positions_before,"Rate change preserves every carrier position")
	expect(player.measurements.crossings==4.,"Changing rate does not rewrite prior crossings")
	expect(not player.command({"op":"update","id":"charges","set":{"count":8}}),"Changing particle population cannot rewrite an active measurement")
	player.advance(1.)
	expect(player.measurements.crossings==8.,"New rate only affects the next second")
	expect(is_equal_approx(player.measurements.current,2./3.),"Average current includes both measured intervals")
	var checkpoint:=player.snapshot()
	var mirror:=Playback.new()
	expect(mirror.restore_checkpoint(JSON.parse_string(JSON.stringify(checkpoint))),"JSON checkpoint preserves serializable measurement state")
	expect(mirror.measurements==player.measurements and mirror.particle_samples(mirror.objects.charges)==player.particle_samples(player.objects.charges),"Restored viewer matches events and particle geometry")
	var revised_history: Dictionary=mirror.motion_history.duplicate(true)
	revised_history.charges[0].rate=.25
	revised_history.charges[1].cycles=.5
	expect(mirror.set_motion_history(revised_history) and mirror.measurements.crossings==6.,"Authoritative replacement recomputes earlier crossings even with the same segment count and final edit time")
	player.command({"op":"pause"});player.advance(8.)
	expect(player.measurements==checkpoint.measurements,"Paused simulation does not accrue time or charge")
	player.command({"op":"seek","value":1.})
	expect(player.measurements.crossings==2.,"Backward seek reconstructs original rate segment")
	player.command({"op":"seek","value":3.})
	expect(player.measurements.crossings==8.,"Forward seek does not double count events")
	var invalid:=checkpoint.duplicate(true)
	invalid.motion_history.charges[0].rate="bad"
	var atomic_before:=player.snapshot()
	expect(not player.restore_checkpoint(invalid) and player.snapshot()==atomic_before,"Invalid measurement state is rejected atomically")
	player.command({"op":"restart"})
	expect(player.measurements.crossings==0. and player.motion_history.charges.size()==1,"Restart begins a new bounded measurement")
	_frames_and_reverse()
	_follow_and_anchor()
	_validation()
	var paused:=Playback.new()
	var cue_scene:=scene();cue_scene.cues=[{"id":"charge_cue","at":2.,"label":"Inspect measured charge","pause":true,"pause_when":"charge>=1"}]
	expect(paused.load_scene(cue_scene),"Measurement-driven pause condition compiles")
	paused.advance(8.)
	expect(not paused.playing and paused.clock==2. and paused.measurements.charge==1.,"Conditional cue uses the charge at its exact event time, not a stale previous frame")
	var canvas:=Canvas.new()
	canvas.size=Vector2(960.,520.)
	root.add_child(canvas)
	expect(canvas.show_checkpoint("measured",checkpoint),"Renderer accepts measured checkpoint")
	expect(canvas._caption("Q={charge} C")=="Q=2.00 C","Caption uses the measured quantity")
	var highlight: Rect2=canvas._highlight_rect(canvas.player.objects.charge_value)
	expect(highlight.end.y<15. and highlight.position.y<0.,"Value focus bounds follow glyph ascent/descent, not a large box below the number")
	canvas.presentation_mode=true;canvas.size=Layout.FOCUSED_CONTENT.size
	var mapping:=Layout.transform(Layout.FOCUSED_CONTENT,true)
	var actual:=canvas.artwork.position+canvas.stage_clip.position
	expect((actual+Layout.FOCUSED_CONTENT.position-mapping.origin).length()<.001,"Focus renderer and compiled reference transform have identical offsets")
	expect(is_equal_approx(canvas.artwork.scale.x,mapping.get_scale().x) and mapping.get_scale().x>1.3,"Single-scene board preserves geometry and enlarges diagrams by over30percent")
	var primitives:=_all_primitives()
	expect(canvas.show_checkpoint("primitives",_checkpoint(primitives)),"Every new primitive loads in the real renderer")
	for i in 3:await process_frame
	expect(canvas.clip_nodes.size()==1,"Group clipping uses an actual native clipping surface")
	canvas.queue_free()
	await process_frame
	print("MEASURED_PROCEDURAL_MOTION PASS checks=",checks)
	quit()

func _checkpoint(document: Dictionary) -> Dictionary:
	var player:=Playback.new()
	expect(player.load_scene(document),"Primitive fixture validates: "+str(Document.compile(document)))
	return player.snapshot()

func _frames_and_reverse() -> void:
	var reverse:=scene();reverse.parameters.drive=[-.5,-4.,4.]
	var backward:=Playback.new();expect(backward.load_scene(reverse),"Reverse-directed current loads")
	backward.seek(.1)
	expect(backward.measurements.crossings==0.,"Reverse departure from counting line at t=0 is excluded")
	backward.seek(.5)
	expect(backward.measurements.crossings==-1.,"Reverse crossing exactly at the endpoint is included")
	var document:=scene()
	document.objects[1].motion="oscillate"
	document.objects[1].count=1
	document.objects[1].phase=.5
	document.objects[1].amplitude=.4
	document.parameters.drive=[3.,-4.,4.]
	document.measurements[0].direction="total"
	var slow:=Playback.new();var fast:=Playback.new()
	expect(slow.load_scene(document) and fast.load_scene(document),"Alternating drift is supported")
	for i in 300:slow.advance(.01)
	fast.advance(3.)
	expect(slow.measurements.crossings==18. and fast.measurements.crossings==18.,"All forward and reverse crossings survive large frame gaps")
	expect(slow.measurements.crossings==fast.measurements.crossings,"Measurement count is independent of frame rate")
	document.measurements[0].direction="net"
	expect(fast.load_scene(document),"Signed AC measurement loads")
	fast.seek(3.)
	expect(fast.measurements.crossings==0.,"Equal forward/backward AC drift has zero net transferred charge")
	document.objects[1].phase=0.
	expect(fast.load_scene(document),"Open-path AC at a source boundary loads")
	fast.seek(.25)
	expect(not fast.particle_samples(fast.objects.charges)[0].visible,"Open AC carriers cannot teleport to the opposite terminal")
	document.parameters.drive=[-1.,-4.,4.];document.objects[1].phase=.5
	expect(fast.load_scene(document),"Reversed sinusoidal phase loads")
	fast.seek(.25)
	expect(fast.measurements.crossings==0.,"Reverse AC start event is excluded")
	fast.seek(.5)
	expect(fast.measurements.crossings==1.,"Reversed AC crosses forward at its half-period")
	var thermal:=document.duplicate(true)
	thermal.objects[1].motion="thermal";thermal.objects[1].erase("points")
	expect(not Document.compile(thermal).ok,"An unrelated random illustration cannot masquerade as measured flow")
	var large:=scene();large.duration=180.;large.objects[1].count=48;large.parameters.drive=[3.,-4.,4.]
	large.measurements[0].end=180.
	expect(fast.load_scene(large),"Bounded long measurement loads")
	var start:=Time.get_ticks_usec()
	fast.seek(120.)
	var elapsed:=Time.get_ticks_usec()-start
	expect(fast.measurements.crossings==17280.,"Long seek counts all actual crossings analytically")
	print("MEASUREMENT_SEEK_BENCHMARK particles=48 seconds=120 elapsed_us=",elapsed)

func _follow_and_anchor() -> void:
	var document:={"version":1,"title":"Relative geometric motion","duration":8.,"objects":[
		{"id":"group","type":"group","x":100.,"y":120.,"scale":2.},
		{"id":"route","type":"path","parent":"group","points":[[0.,0.],[100.,0.],[100.,100.]]},
		{"id":"ball","type":"point","parent":"group","radius":5.,"follow":{"path":"route","progress":"t/4","rotate":true}},
		{"id":"label","type":"text","text":"Marker","width":100.,"anchor":{"to":"ball","side":"right","offset":[12.,0.]}},
		{"id":"cam","type":"camera","follow":{"path":"route","progress":"t/4"}}]}
	var player:=Playback.new()
	expect(player.load_scene(document),"Relative paths and anchors compile")
	player.seek(3.)
	var pos: Vector2=player.object_pose(player.objects.ball).transform.origin
	expect(pos.distance_to(Vector2(300.,220.))<.001,"Following a transformed path does not double-apply its parent transform")
	var label: Vector2=player.object_pose(player.objects.label).transform.origin
	expect(label.distance_to(Vector2(312.,230.))<.001,"Anchor follows the rotated and scaled marker's right edge")
	expect((player.camera_transform()*Vector2(300.,220.)).distance_to(Vector2(480.,278.))<.001,"Camera follows moving path target")
	document.objects[1].anchor={"to":"label"}
	expect(not Document.compile(document).ok,"Cyclic relative dependencies fail before playback")

func _validation() -> void:
	for bad_expression in ["OS.execute(1)","load('x')","self.queue_free()","randf()","pow(2, 999999999)"]:
		var document:=scene()
		document.measurements[-1].expression=bad_expression
		var result:=Document.compile(document)
		if result.ok:
			var player:=Playback.new();player.load_scene(document);player.seek(1.)
			expect(not is_finite(player.measurements.current) and not player.numeric_errors.is_empty() and not Document.quality_report(document).ok,"Nonfinite math remains explicit and cannot approve a fabricated finite value")
		else:expect(true,"Unsafe expression is rejected")
	var wrong_charge:=scene()
	wrong_charge.objects[1].carrier="electron"
	wrong_charge.measurements[0].unit="C"
	expect(not Document.compile(wrong_charge).ok,"An electron cannot be labelled as a one-coulomb packet")
	wrong_charge.measurements[0].weight=-1.602176634e-19
	expect(Document.compile(wrong_charge).ok,"Real electron charge is allowed")
	var timed_rate:=scene();timed_rate.objects[1].bindings.rate="t"
	expect(not Document.compile(timed_rate).ok,"Unintegrated time-varying speed is rejected")
	var circular:=scene();circular.measurements[1].expression="current*seconds"
	expect(not Document.compile(circular).ok,"Derived measurement cycles/forward references are rejected")
	var invisible:={"version":1,"title":"Only prose","duration":4.,"objects":[{"id":"paragraph","type":"text","text":"A static sentence.","x":50.,"y":140.}]}
	expect(not Document.quality_report(invisible).ok,"A paragraph is not an explanatory scene")
	expect(Document.prompt_schema(false).length()<4000,"Core AI schema remains compact; capabilities are selected separately")
	var empty_plot:={"version":1,"title":"Invalid plot","duration":4.,"objects":[{"id":"plot","type":"graph","x":80.,"y":120.,"width":600.,"height":300.,"function":"sqrt(-1)"}]}
	expect(not Document.quality_report(empty_plot).ok,"Valid syntax without any finite plotted values fails scientific review")
	empty_plot.objects[0].function="u";empty_plot.objects[0].x_max=-7.
	expect(not Document.quality_report(empty_plot).ok,"Reversed graph axes cannot silently render nothing")
	empty_plot.objects[0].x_max=6.28;empty_plot.objects[0].width=100.
	expect(not Document.quality_report(empty_plot).ok,"Axis labels cannot consume an unreadably tiny graph")

func _all_primitives() -> Dictionary:
	return {"version":1,"title":"Reusable tools","duration":8.,"objects":[
		{"id":"crop","type":"group","x":20.,"y":110.,"clip":[0.,0.,920.,350.]},
		{"id":"field","parent":"crop","type":"grid","width":120.,"height":100.,"rows":3.,"columns":4.},
		{"id":"angle","parent":"crop","type":"arc","x":200.,"y":50.,"radius":45.,"angle_start":-90.,"angle_end":45.},
		{"id":"windings","parent":"crop","type":"coil","x":300.,"y":0.,"width":90.,"height":110.,"turns":8.},
		{"id":"transformer","parent":"crop","type":"component","symbol":"transformer","x":460.,"y":0.,"width":240.,"height":180.,"turns":8.,"secondary_turns":4.,"value":1.},
		{"id":"switch","parent":"crop","type":"component","symbol":"switch","x":40.,"y":200.,"width":120.,"height":60.,"closed_state":0.},
		{"id":"gate","parent":"crop","type":"component","symbol":"xor","x":210.,"y":200.,"width":140.,"height":90.},
		{"id":"table","parent":"crop","type":"table","x":420.,"y":200.,"width":260.,"height":100.,"font":22.,"cells":[["Q","t"],["2 C","4 s"]]}]}
