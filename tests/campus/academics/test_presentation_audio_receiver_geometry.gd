extends SceneTree
## Actual receiver/Playback/Canvas integration with deterministic local sample
## cursors. Native PCM generation and network delivery are tested separately.
const Receiver=preload("res://scripts/campus/academics/presentation_audio_receiver.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
var checks:=0
var failures: Array[String]=[]
var observations: Array=[]

func _initialize() -> void:run.call_deferred()

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func scene() -> Dictionary:
	return {"version":1,"title":"Receive the measured demonstration","duration":4.,"parameters":{"gain":[1.,.5,4.],"rate":[.25,0.,1.]},"objects":[
		{"id":"marker","type":"circle","x":120.,"y":170.,"radius":24.,"bindings":{"x":"120+40*t*gain"}},
		{"id":"carriers","type":"particles","x":120.,"y":260.,"points":[[0.,0.],[600.,0.]],"count":8,"motion":"flow","carrier":"packet","bindings":{"rate":"rate"}},
		{"id":"counter","type":"value","x":300.,"y":400.,"text":"Observed crossings","bindings":{"value":"transfers"}}],"measurements":[
		{"id":"transfers","type":"crossings","source":"carriers","at":.5,"start":0.,"end":4.,"direction":"net"}]}

func cue(player: RefCounted,serial: int,part: int,origin: float=-1.,duration: float=1.) -> Dictionary:
	return {"id":"measured-lesson","_geometry_key":"receiver-geometry","document_revision":1,"prepared_direct":true,"initial_visible_ids":["demo"],"visible_ids":["demo"],"beat_index":part,"animation_states":{"demo":player.snapshot(false)},"audio_sync":{"serial":serial,"part_index":part,"part_duration_seconds":duration,"origins":{"demo":{"time":player.clock if origin<0. else origin,"playing":player.playing,"speed":player.speed}}}}

func sample(serial: int,part: int,seconds: float,paused: bool=false) -> Dictionary:
	return {"serial":serial,"part_index":part,"part_seconds":seconds,"audible":true,"mode":"audio","paused":paused}

func display(view: Control,projection: Dictionary) -> void:
	var state: Dictionary=projection.animation_states.demo
	check(view.show_checkpoint("receiver-geometry:demo:"+str(state.scene_revision),state),"The actual Canvas accepts the projected checkpoint")

func _revisions_and_history(view: Control) -> void:
	var host:=Playback.new();check(host.load_scene(scene()),"Measured receiver fixture compiles")
	var receiver:=Receiver.new()
	var first:=cue(host,101,0)
	receiver.offer(first)
	var preview:=receiver.project()
	check(preview.animation_states.demo.time==0. and not preview.animation_states.demo.playing,"An unheard cue remains at its origin without wall-clock playback")
	var projection:=receiver.project(sample(101,0,.5))
	display(view,projection)
	check(is_equal_approx(view.player.property(view.player.objects.marker,"x"),140.) and view.player.measurements.transfers==1.,"The first local half-second reaches the actual renderer and counter")
	host.advance(1.)
	check(host.command({"op":"parameter","id":"gain","value":3.}) and host.command({"op":"parameter","id":"rate","value":.5}),"The host changes semantic and motion parameters at the next cue")
	var second:=cue(host,101,1)
	receiver.offer(second)
	projection=receiver.project(sample(101,0,.5))
	check(projection.beat_index==0 and projection.animation_states.demo.scene.parameters.gain[0]==1.,"An offered future cue cannot replace the still-heard cue's semantic parameters")
	projection=receiver.project(sample(101,1,.25))
	check(projection.animation_states.demo.scene_revision==second.animation_states.demo.scene_revision and projection.animation_states.demo.scene_revision!=first.animation_states.demo.scene_revision,"Projected revisions retain the authoritative scene identity across rebuilt local players")
	display(view,projection)
	check(view.player.scene.parameters.gain[0]==3. and is_equal_approx(view.player.property(view.player.objects.marker,"x"),270.),"Canvas reloads changed parameter geometry instead of keeping the previous cue's scene")
	check(view.player.measurements.transfers==3. and view.player.motion_history.carriers.size()==2,"The new cue retains measured crossings from both rate intervals")
	host.advance(.75)
	receiver.offer(cue(host,101,1,1.))
	projection=receiver.project(sample(101,1,.5))
	display(view,projection)
	check(is_equal_approx(view.player.clock,1.5) and view.player.measurements.transfers==4.,"A later host checkpoint cannot add host elapsed time to local samples")
	projection=receiver.project(sample(101,1,.5,true))
	check(is_equal_approx(projection.animation_states.demo.time,1.5) and not projection.animation_states.demo.playing,"An interrupted local cursor stays frozen and disables Canvas interpolation")
	receiver.observe(sample(101,1,1.),"part_completed")
	projection=receiver.project({"serial":101,"part_index":2,"part_seconds":0.,"audible":false,"mode":"waiting"})
	check(projection.beat_index==1 and is_equal_approx(projection.animation_states.demo.time,2.) and projection.animation_states.demo.measurements.transfers==6.,"Exact completion reaches the detector endpoint while an unheard next part cannot reveal or advance")
	projection=receiver.project(sample(101,1,.4))
	check(is_equal_approx(projection.animation_states.demo.time,2.),"A temporary mixer cursor reset cannot rewind a completed part")
	observations.append({"case":"scene_revision_and_measured_history","time":projection.animation_states.demo.time,"crossings":projection.animation_states.demo.measurements.transfers,"revision":projection.animation_states.demo.scene_revision})

func _loop_origin_history(view: Control) -> void:
	var source:=scene();source.loop=true
	var host:=Playback.new();check(host.load_scene(source),"The looping measured fixture compiles")
	host.advance(1.)
	check(host.command({"op":"parameter","id":"rate","value":.5}),"A loop begins with two physically distinct rate intervals")
	host.advance(2.)
	var expected: float=host.measurements.transfers
	check(expected==10.,"The cue begins at three seconds with ten observed crossings")
	var original_origins: Dictionary=Visuals.presentation_audio_origins({"presentation_playbacks":{"demo":host}})
	check(not original_origins.demo.has("scene") and not original_origins.demo.has("measurements") and original_origins.demo.motion_history.carriers.size()==2,"The production origin helper retains bounded reconstruction state without duplicating scene geometry")
	var receiver:=Receiver.new()
	receiver.offer(cue(host,202,0,-1.,2.))
	# Audio has not arrived locally. The host wraps and publishes another
	# checkpoint for the same cue, whose current-cycle history is different.
	host.advance(2.)
	check(is_equal_approx(host.clock,1.) and host.motion_history.carriers.size()==1,"The host really crossed the loop boundary and began fresh cycle history")
	receiver.offer(cue(host,202,0,3.,2.))
	var projection:=receiver.project(sample(202,0,0.))
	var received_origin: float=projection.animation_states.demo.measurements.transfers
	check(projection.animation_states.demo.measurements.transfers==expected,"A delayed listener restores the original cue history, not the host's later loop history")
	projection=receiver.project(sample(202,0,1.5))
	check(is_equal_approx(projection.animation_states.demo.time,.5) and projection.animation_states.demo.measurements.transfers==2.,"The local receiver then wraps on its own heard samples using normal Playback semantics")
	observations.append({"case":"loop_history","origin_expected_crossings":expected,"origin_received_crossings":received_origin,"local_wrapped_time":projection.animation_states.demo.time,"local_wrapped_crossings":projection.animation_states.demo.measurements.transfers})
	var late:=Receiver.new()
	var current:=cue(host,202,0,3.,2.)
	current.audio_sync.origins=original_origins
	late.offer(current)
	projection=late.project()
	display(view,projection)
	check(is_equal_approx(view.player.clock,3.) and view.player.measurements.transfers==expected,"A late viewer's unheard preview pairs the origin clock with its original measured history")
	projection=late.project(sample(202,0,0.))
	display(view,projection)
	check(view.player.measurements.transfers==expected and view.player.motion_history.carriers.size()==2,"First hearing after late join reconstructs the cue from the production origin helper")
	observations.append({"case":"late_join_after_host_loop","local_time":view.player.clock,"crossings":view.player.measurements.transfers,"origin_history_segments":view.player.motion_history.carriers.size()})

func _within_part_anchor(view: Control) -> void:
	var host:=Playback.new();check(host.load_scene(scene()),"The within-part edit fixture compiles")
	var receiver:=Receiver.new();receiver.offer(cue(host,404,0,-1.,2.))
	var projection:=receiver.project(sample(404,0,.25))
	display(view,projection)
	host.advance(.5)
	check(host.command({"op":"parameter","id":"gain","value":3.}) and host.command({"op":"parameter","id":"rate","value":.5}),"A published within-part edit changes both semantic and motion state")
	var edited:=cue(host,404,0,-1.,2.)
	edited.audio_sync.anchor_seconds=.5;edited.audio_sync.revision=1
	receiver.offer(edited)
	projection=receiver.project(sample(404,0,.25))
	display(view,projection)
	check(view.player.scene.parameters.gain[0]==1. and is_equal_approx(view.player.property(view.player.objects.marker,"x"),130.),"An already-published future anchor cannot change the scene before its local audio position")
	projection=receiver.project(sample(404,0,.75))
	display(view,projection)
	check(is_equal_approx(view.player.clock,.75) and is_equal_approx(view.player.property(view.player.objects.marker,"x"),210.),"Crossing the edit anchor applies only the post-anchor audio delta")
	check(view.player.measurements.transfers==2. and view.player.motion_history.carriers.size()==2,"An anchored rate edit preserves measured pre-anchor crossings")
	check(is_equal_approx(float(projection.local_audio_sync.part_seconds),.75),"Local sync diagnostics retain the absolute part cursor after an anchor")
	observations.append({"case":"within_part_anchor","part_seconds":projection.local_audio_sync.part_seconds,"animation_seconds":projection.animation_states.demo.time,"crossings":projection.animation_states.demo.measurements.transfers})

func _conditional_stop() -> void:
	var source:=scene();source.cues=[{"id":"measured_stop","at":1.,"label":"Inspect two crossings","pause":true,"pause_when":"transfers>=2"}]
	var host:=Playback.new();check(host.load_scene(source),"The measured conditional stop compiles")
	var receiver:=Receiver.new();receiver.offer(cue(host,303,0,-1.,3.))
	var projection:=receiver.project(sample(303,0,2.))
	check(is_equal_approx(projection.animation_states.demo.time,1.) and projection.animation_states.demo.measurements.transfers==2.,"A large local sample delta honors the exact conditional stop rather than seeking past it")
	projection=receiver.project(sample(303,0,3.))
	check(is_equal_approx(projection.animation_states.demo.time,1.) and not receiver.players.demo.playing,"Later audio samples cannot restart a stopped local animation")
	observations.append({"case":"conditional_stop","heard_seconds":3.,"animation_seconds":projection.animation_states.demo.time,"crossings":projection.animation_states.demo.measurements.transfers})

func _same_clock_history_redraw(view: Control) -> void:
	var host:=Playback.new();check(host.load_scene(scene()),"The history-only redraw fixture compiles")
	host.advance(1.)
	check(host.command({"op":"parameter","id":"rate","value":.5}),"History-only correction starts from two measured rate intervals")
	host.advance(1.);host.playing=false
	var state:=host.snapshot()
	check(view.show_checkpoint("history-only",state),"Canvas accepts the original paused history")
	var events:={"frames":0}
	var callback:=func():events.frames+=1
	view.frame_changed.connect(callback)
	var corrected:=state.duplicate(true)
	corrected.motion_history.carriers[0].rate=.125
	corrected.motion_history.carriers[1].cycles=.125
	check(view.show_checkpoint("history-only",corrected),"A corrected history is accepted without changing the clock or geometry key")
	check(state.measurements.transfers==6. and view.player.measurements.transfers==5. and view.player.clock==state.time,"History-only replacement recomputes the displayed count at the same paused instant")
	check(events.frames==1,"A changed history requests a redraw of the native board viewport")
	check(view.show_checkpoint("history-only",corrected) and events.frames==1,"An identical corrected history does not request redundant redraws")
	view.frame_changed.disconnect(callback)
	observations.append({"case":"same_clock_history_redraw","before_crossings":state.measurements.transfers,"after_crossings":view.player.measurements.transfers,"frame_changed":events.frames})

func _bounded_caller_cost(view: Control) -> void:
	var host:=Playback.new();check(host.load_scene(scene()),"The repeated caller measurement uses a valid measured scene")
	var receiver:=Receiver.new()
	for serial in range(600,666):receiver.offer(cue(host,serial,0,-1.,4.))
	for serial in range(630,666):receiver.observe(sample(serial,0,0.))
	var projection:=receiver.project(sample(665,0,0.))
	display(view,projection)
	var accepted:=true
	var started:=Time.get_ticks_usec()
	for step in range(1,201):
		projection=receiver.project(sample(665,0,float(step)*.02))
		var state: Dictionary=projection.animation_states.demo
		accepted=view.show_checkpoint("receiver-geometry:demo:"+str(state.scene_revision),state) and accepted
	var elapsed_us:=Time.get_ticks_usec()-started
	check(accepted and is_equal_approx(view.player.clock,4.) and view.player.measurements.transfers==8.,"The measured caller reaches the actual endpoint and measured count through 200 updates")
	check(receiver.cues.size()==Receiver.MAX_CUES and receiver.samples.size()==Receiver.MAX_UTTERANCES,"Repeated projection retains bounded cue and utterance collections")
	observations.append({"case":"receiver_canvas_caller_cost","updates":200,"elapsed_us":elapsed_us,"mean_us_per_call":float(elapsed_us)/200.,"cue_count":receiver.cues.size(),"utterance_count":receiver.samples.size(),"animation_seconds":view.player.clock,"crossings":view.player.measurements.transfers,"scope":"Warmed production receiver.project plus Canvas.show_checkpoint and redraw scheduling; no rasterization, PCM or network timing and no performance threshold."})

func run() -> void:
	var view:=Canvas.new();view.size=Vector2(960.,520.);root.add_child(view)
	_revisions_and_history(view)
	_within_part_anchor(view)
	_loop_origin_history(view)
	_conditional_stop()
	_same_clock_history_redraw(view)
	_bounded_caller_cost(view)
	var report:={"passed":failures.is_empty(),"checks":checks,"failures":failures,"observations":observations,"scope":"Production receiver, Playback and actual Canvas model with deterministic sample cursors; no native PCM or network claim."}
	var output:=OS.get_environment("LABVOLT_RECEIVER_GEOMETRY_OUTPUT")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	view.queue_free();await process_frame
	print("PRESENTATION_AUDIO_RECEIVER_GEOMETRY ","PASS" if failures.is_empty() else "FAIL"," ",JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
