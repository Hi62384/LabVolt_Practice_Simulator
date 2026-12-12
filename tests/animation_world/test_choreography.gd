extends SceneTree
## Authored regression scenes reproduce the reported visual failure patterns.
## No fabricated live-provider approval or science-quality claim.
const Choreography=preload("res://scripts/campus/academics/animation_choreography.gd")
const Storyboard=preload("res://scripts/campus/academics/animation_world_storyboard.gd")
const Repair=preload("res://scripts/campus/academics/animation_world_repair.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func composition() -> Dictionary:
	var scene: Dictionary={"version":2,"title":"A moving ball","duration":12.,"loop":false,"objects":[{"id":"path","type":"line","x":120.,"y":270.,"width":680.,"height":0.,"stroke":4.},{"id":"ball","type":"circle","x":120.,"y":270.,"radius":22.,"fill":"46dfc1","bindings":{"x":"120+680*clampf(t/3,0,1)"}}]}
	var beats: Array=[
		{"id":"b1","narration":"The ball begins to move along the horizontal path.","stage":0,"focus_ids":["shot.ball"],"reveal_ids":["shot"],"intent":"process"},
		{"id":"b2","narration":"Now observe how the ball continues to change its position.","stage":0,"focus_ids":["shot.path","shot.ball"],"reveal_ids":[],"intent":"process"},
		{"id":"b3","narration":"The ball keeps moving so we can compare the changing distance.","stage":0,"focus_ids":["shot.ball"],"reveal_ids":[],"intent":"process"}]
	return {"title":"Observe a moving ball","layout":"diagram_focus","elements":[{"id":"shot","kind":"animation","stage":0,"scene":scene}],"beats":beats}

func run() -> void:
	var options: Dictionary={"beat_durations":[6.,6.,6.]}
	var early:=composition()
	var before:=JSON.stringify(early)
	var audit:=Choreography.probe(early,options)
	check(audit.status=="sampled" and audit.beats.size()==3,"Use the compiled narration timeline")
	if audit.beats.size()==3:
		check(audit.beats[0].moving_geometry_count>0 and audit.beats[1].moving_geometry_count==0 and audit.beats[2].moving_geometry_count==0,"Detect a ball that reaches its destination early and never moves again")
		check(audit.errors.size()>=2 and audit.findings.any(func(f):return f.code=="long_unchanged_explanation"),"Reject the narrated process's static tail; report duration evidence")
	check(JSON.stringify(early)==before,"Sampling does not mutate original scene or cues")
	var staged:=early.duplicate(true)
	staged.elements[0].scene.objects[1].bindings.x="120+680*t/12"
	for index in 3:staged.beats[index].animation_windows={"shot":[float(index)*4.,float(index+1)*4.]}
	var good:=Choreography.probe(staged,options)
	check(good.errors.is_empty() and good.beats.size()==3 and good.beats.all(func(row):return row.moving_geometry_count>0),"Beat windows keep the intended action visible throughout all process beats")
	var static_hold:=early.duplicate(true)
	static_hold.beats[1].intent="inspect";static_hold.beats[2].intent="result"
	check(Choreography.probe(static_hold,options).errors.is_empty(),"Explicit focused inspection and final hold remain valid")
	var crowded:=staged.duplicate(true)
	var crowded_scene: Dictionary=crowded.elements[0].scene
	for index in 8:
		crowded_scene.objects.append({"id":"label"+str(index),"type":"text","text":"Extra detail "+str(index),"x":40.+float(index%4)*220.,"y":120.+floorf(float(index)/4.)*310.,"font":20.,"width":185.})
		crowded_scene.objects.append({"id":"detail"+str(index),"type":"circle","x":70.+float(index%4)*220.,"y":150.+floorf(float(index)/4.)*310.,"radius":8.,"color":"82c8dc"})
	var dense:=Choreography.probe(crowded,options)
	check(dense.status=="sampled" and dense.findings.any(func(f):return f.code=="crowded_unchanging_composition") and not dense.errors.is_empty(),"Reject a persistently crowded process with one moving object")
	var progressive:=crowded.duplicate(true)
	# No blanket label-count limit: arrange ancillary details across the
	# relevant windows so that they do not all remain on screen.
	for index in range(2,progressive.elements[0].scene.objects.size()):
		var phase:=floori(float(index-2)/2.)%3
		progressive.elements[0].scene.objects[index].start=float(phase)*4.
		if phase<2:progressive.elements[0].scene.objects[index].end=float(phase+1)*4.
	var reflowed:=Choreography.probe(progressive,options)
	check(reflowed.status=="sampled" and reflowed.errors.is_empty() and not reflowed.findings.any(func(f):return f.code=="crowded_unchanging_composition"),"Progressive visibility removes the crowding fault without dropping any authored detail")
	var wave:=composition()
	wave.elements[0].scene={"version":2,"title":"A moving graph cursor","duration":3.,"loop":true,"objects":[{"id":"curve","type":"graph","x":130.,"y":100.,"width":680.,"height":370.,"x_min":0.,"x_max":3.,"y_min":-1.2,"y_max":1.2,"function":"sin(tau*u/3)","marker":{},"bindings":{"cursor":"t"}}]}
	for beat in wave.beats:beat.focus_ids=["shot.curve"];beat.intent="continuous"
	var wave_report:=Choreography.probe(wave,options)
	check(wave_report.status=="sampled" and wave_report.errors.is_empty() and wave_report.beats.all(func(row):return row.moving_geometry_count==1),"A moving graph marker is recognized even while graph bounds are stationary")
	var issue:=Repair.structured_issues(["Visual progression: beat b2 has no visible explanatory change."],{"slide":early},"scene_1")
	check(issue.size()==1 and issue[0].code=="visual_progression" and "update_beat" in issue[0].permitted_operations,"Choreography repair is not misclassified as a stroke/color/label problem")
	var integrated:=Storyboard.audit(early,options)
	check(not integrated.ok and integrated.get("progression",{}).get("status","")=="sampled","Production storyboard gate applies the actual timeline check")
	var blink:=composition()
	blink.elements[0].scene.objects[1].erase("bindings")
	blink.elements[0].scene.objects[1].bindings={"alpha":"0.5+0.5*sin(tau*t/2)"}
	var blink_report:=Choreography.probe(blink,options)
	check(not blink_report.errors.is_empty() and blink_report.beats.all(func(row):return row.moving_geometry_count==0),"Blinking opacity cannot satisfy physical action")
	check(not blink_report.get("cyclic_visibility",[]).is_empty(),"Repeated visibility changes are reported as cycles, not successive teaching stages")
	var pan:=composition()
	pan.elements[0].scene.objects[1].erase("bindings")
	pan.elements[0].scene.objects.append({"id":"view","type":"camera","bindings":{"x":"10*t"}})
	var pan_report:=Choreography.probe(pan,options)
	check(not pan_report.errors.is_empty() and pan_report.beats.all(func(row):return row.moving_geometry_count==0),"Moving the camera over stationary parts cannot satisfy a requested physical process")
	var carriers:=composition()
	carriers.elements[0].scene={"version":2,"title":"Repetitive charge field","duration":12.,"loop":true,"objects":[{"id":"wire","type":"line","x":120.,"y":270.,"width":680.,"height":0.,"stroke":4.},{"id":"charge","type":"particles","motion":"flow","count":6,"rate":.2,"points":[[120.,270.],[800.,270.]]}]}
	for beat in carriers.beats:beat.focus_ids=["shot.wire","shot.charge"]
	var carrier_audit:=Choreography.probe(carriers,options)
	check(carrier_audit.beats.all(func(row):return row.moving_geometry_count>0),"A repetitive carrier field really does move")
	check(not carrier_audit.errors.is_empty() and carrier_audit.findings.any(func(f):return f.code=="repetitive_carriers_without_progression"),"Splitting a homogeneous particle loop into small beats does not evade useful progression checks")
	var recap:=carriers.duplicate(true)
	recap.elements[0].scene.duration=16.;recap.elements[0].scene.loop=false
	recap.beats.append(recap.beats[-1].duplicate(true));recap.beats[-1].id="b4"
	for index in recap.beats.size():
		recap.beats[index].animation_windows={"shot":[float(index)*4.,float(index+1)*4.]}
		recap.beats[index].narration="Resistance opposes the current in this wire."
	recap.elements[0].scene.objects.append({"id":"resistance_unit","type":"text","text":"Resistance → ohm","x":280.,"y":340.,"width":300.,"font":24.,"alpha":0.,"tracks":{"alpha":[[0.,0.],[3.998,0.],[4.,1.],[7.998,1.],[8.,0.],[11.998,0.],[12.,1.]]}})
	var recap_options: Dictionary={"beat_durations":[4.,4.,4.,4.]}
	var recap_audit:=Choreography.probe(recap,recap_options)
	check(recap_audit.errors.is_empty() and recap_audit.beats[1].first_instructional_reveals==["shot.resistance_unit"] and recap_audit.beats[1].revealed.has("shot.resistance_unit"),"A persistent narration-linked unit label is credited when first taught even if reused in a later recap")
	check(not recap_audit.beats[3].revealed.has("shot.resistance_unit") and recap_audit.beats[3].first_instructional_reveals.is_empty(),"The repeated recap of that same unit is not a second new concept")
	var short_unit:=recap.duplicate(true)
	short_unit.elements[0].scene.objects[-1].text="R: ohm (Ω)"
	for beat in short_unit.beats:beat.narration="We measure resistance in ohms."
	var short_unit_audit:=Choreography.probe(short_unit,recap_options)
	check(short_unit_audit.errors.is_empty() and short_unit_audit.beats[1].first_instructional_reveals==["shot.resistance_unit"] and short_unit_audit.beats[3].first_instructional_reveals.is_empty(),"A compact unit caption still teaches its narrated three-letter unit exactly once")
	var flashing:=recap.duplicate(true)
	flashing.elements[0].scene.objects[-1].erase("tracks")
	flashing.elements[0].scene.objects[-1].bindings={"alpha":"clampf(sin(tau*t/2),0,1)"}
	var flashing_audit:=Choreography.probe(flashing,recap_options)
	check(not flashing_audit.errors.is_empty() and flashing_audit.beats.all(func(row):return row.first_instructional_reveals.is_empty()),"A repeating particle field plus blinking narration-linked labels still fails useful progression")
	var counted:=carriers.duplicate(true)
	counted.elements[0].scene.objects.append({"id":"quantity","type":"value","x":330.,"y":360.,"width":220.,"font":26.,"unit":"C","bindings":{"value":"t"}})
	var counted_audit:=Choreography.probe(counted,options)
	check(counted_audit.errors.is_empty(),"A changing visible measurement provides explanatory development alongside carrier motion")
	var single:=carriers.duplicate(true)
	single.beats=single.beats.slice(0,1)
	single.beats[0].narration="Charge continues to move through this same wire while the explanation discusses current, the ampere, a coulomb, the measuring plane, and then the calculation of average current."
	var long_audit:=Choreography.probe(single,{"beat_durations":[38.3],"timing_source":"measured_audio"})
	check(long_audit.findings.any(func(f):return f.code=="overlong_visual_clause") and not long_audit.errors.is_empty(),"The measured 38-second single-cue failure is rejected despite physical particle motion")
	var boundary:=composition()
	boundary.elements[0].scene.objects[1].erase("bindings")
	boundary.elements[0].scene.objects.append({"id":"next_label","type":"text","text":"Next visual idea","x":300.,"y":340.,"width":280.,"font":24.,"start":4.})
	for index in boundary.beats.size():boundary.beats[index].animation_windows={"shot":[float(index)*4.,float(index+1)*4.]}
	var boundary_audit:=Choreography.probe(boundary,options)
	check(boundary_audit.beats[0].revealed.is_empty() and boundary_audit.beats[1].revealed.has("shot.next_label"),"A reveal exactly at the next cue boundary cannot disguise an unchanged preceding sentence")
	boundary.elements[0].scene.objects[-1].erase("start")
	boundary.elements[0].scene.objects[-1].alpha=0.
	boundary.elements[0].scene.objects[-1].tracks={"alpha":[[0.,0.],[3.998,0.],[4.,1.]]}
	boundary_audit=Choreography.probe(boundary,options)
	check(boundary_audit.beats[0].revealed.is_empty() and boundary_audit.beats[1].revealed.has("shot.next_label"),"A subframe visibility hold at the next boundary belongs to the next cue, including interpolated tracks")
	print("ANIMATION_CHOREOGRAPHY ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
