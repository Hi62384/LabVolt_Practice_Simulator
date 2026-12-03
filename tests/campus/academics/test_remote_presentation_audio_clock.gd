extends SceneTree
## Actual local PCM + production receiver + actual rendering canvas. Host cues
## intentionally arrive before their guest clips, including the future beat.
const Receiver=preload("res://scripts/campus/academics/presentation_audio_receiver.gd")
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Board=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Renderer=preload("res://scripts/campus/academics/educational_slide_renderer.gd")
const ROOM="remote-audio-fixture"
var speech: Node
var receiver: RefCounted
var renderer: Control
var actor: Node3D
var projected: Dictionary={}
var failures: Array[String]=[]
var trace: Array=[]
var checks:=0
var running:=false

func _initialize() -> void:run.call_deferred()
func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);push_error(message)
func wait_ms(milliseconds: int) -> void:
	var end:=Time.get_ticks_msec()+milliseconds
	while Time.get_ticks_msec()<end:await process_frame
func _process(_delta: float) -> bool:
	if running:refresh()
	return false
func refresh() -> void:
	var sample: Dictionary=speech.playback_state(ROOM)
	projected=receiver.project(sample)
	if not projected.is_empty():renderer.configure(projected)
func scene_seconds() -> float:
	return float(renderer.animation_views.demo.player.clock) if renderer.animation_views.has("demo") else 0.
func remember(label: String) -> void:
	trace.append({"label":label,"local_playback":speech.playback_state(ROOM,1),"projected_id":projected.get("id",""),"beat":projected.get("beat_index",-1),"scene_seconds":scene_seconds(),"canvas_playing":renderer.animation_views.demo.player.playing if renderer.animation_views.has("demo") else false})
func clip(duration: float) -> AudioStreamWAV:
	var audio:=AudioStreamWAV.new();audio.format=AudioStreamWAV.FORMAT_16_BITS;audio.mix_rate=24000
	var bytes:=PackedByteArray();bytes.resize(roundi(duration*48000));bytes.fill(16);audio.data=bytes
	return audio
func await_audible(serial: int,part: int) -> bool:
	var end:=Time.get_ticks_msec()+2000
	while Time.get_ticks_msec()<end:
		var sample: Dictionary=speech.playback_state(ROOM,serial)
		if sample.get("audible",false) and not sample.get("paused",false) and int(sample.get("part_index",-1))==part:return true
		await process_frame
	return false
func public_cue(document: Dictionary,model: RefCounted,serial: int,part: int,beat: int,start: float,duration: float) -> Dictionary:
	var selected:=Slides.apply_beat(document,beat)
	selected.animation_states={"demo":model.snapshot()}
	selected.audio_sync={"serial":serial,"part_index":part,"part_duration_seconds":duration,"origins":{"demo":{"time":start,"playing":true,"speed":1.0}}}
	# Exercise the real public projection; future narration/beat instructions
	# must not be necessary on the client for locally audible synchronization.
	return Board.receive_slide(Board.project_slide(selected,Time.get_unix_time_from_system()),Time.get_unix_time_from_system())

func run() -> void:
	create_timer(15).timeout.connect(func():push_error("REMOTE_PRESENTATION_AUDIO_CLOCK timeout");quit(1))
	speech=Speech.new();root.add_child(speech)
	receiver=Receiver.new();renderer=Renderer.new();root.add_child(renderer)
	actor=Node3D.new();root.add_child(actor)
	speech.utterance_lifecycle.connect(func(_room,serial,event,details):
		var sample: Dictionary=details.get("playback",{})
		if not sample.is_empty():receiver.observe(sample,event)
		elif event in ["completed","cancelled"]:receiver.observe({"serial":serial},event)
		if event in ["part_audible","part_completed","paused","resumed"]:trace.append({"event":event,"serial":serial,"playback":sample.duplicate(true)}))
	var scene:={"version":1,"title":"A clock driven by local audio","duration":4.,"parameters":{"gain":[1.,1.,2.]},"objects":[{"id":"ball","type":"circle","x":120.,"y":240.,"radius":26.,"color":"46dfc1","fill":"46dfc1","bindings":{"x":"120+60*t*gain"}},{"id":"readout","type":"value","x":620.,"y":240.,"unit":"s","bindings":{"value":"elapsed"}}],"measurements":[{"id":"elapsed","type":"elapsed","start":0.,"end":4.,"unit":"s"}]}
	var words:=["The first movement follows the words you hear.","The next movement starts with this second explanation."]
	var document:=Slides.compile({"title":"Hear the explanation before its cue","prepared_direct":true,"elements":[{"id":"demo","kind":"animation","scene":scene}],"beats":[{"id":"first","narration":words[0],"stage":0,"focus_ids":["demo.ball"],"reveal_ids":["demo"]},{"id":"second","narration":words[1],"stage":0,"focus_ids":["demo.readout"],"reveal_ids":["demo"]}]},0)
	check(document.get("ok",false),"Actual production slide compiler accepts the receiver fixture")
	if not document.get("ok",false):quit(1);return
	document.id="class-one:original";document.segment=0;document.prepared_direct=true
	var model:=Playback.new();check(model.load_scene(scene),"Actual procedural player compiles the host scene");model.playing=true
	var first:=public_cue(document,model,1,0,0,0.,.24)
	model.advance(.24);model.command({"op":"parameter","id":"gain","value":2.})
	var second:=public_cue(document,model,1,1,1,.24,.24)
	check(first.has("audio_sync") and second.has("audio_sync"),"Public transport preserves current audio cue identity")
	check(not first.has("beats") and not first.has("narration"),"Receiver does not depend on private future narration or beat instructions")
	receiver.offer(first);receiver.offer(second)
	check(speech.accept(ROOM,"Teacher",1," ".join(words),2,actor,null,1.,{"expect_audio":true,"presentation_parts":words}),"Guest receives narration while both PCM clips are delayed")
	running=true;refresh();var preview_time:=scene_seconds();await wait_ms(180);remember("before_pcm")
	check(int(projected.get("beat_index",-1))<0,"A received future host beat does not become visible before local audio")
	check(is_equal_approx(scene_seconds(),preview_time) and not renderer.animation_views.demo.player.playing,"Actual guest canvas cannot extrapolate while its first PCM is delayed")
	check(speech.deliver_segment(ROOM,1,clip(.24),0,2,words[0]),"First delayed clip enters the actual playback queue")
	refresh();check(int(projected.get("beat_index",-1))<0,"Scheduling PCM is not yet an audible cue")
	check(await await_audible(1,0),"First guest clip becomes actually audible")
	await wait_ms(45);refresh();remember("first_audible")
	check(int(projected.get("beat_index",-1))==0,"Guest renders the locally audible first beat despite an early second host cue")
	check(scene_seconds()>0. and scene_seconds()<.24,"Guest scene advances from its own consumed first-part PCM")
	check(not renderer.animation_views.demo.player.playing,"Canvas wall-clock extrapolation remains disabled for audio-owned motion")
	var end:=Time.get_ticks_msec()+2000
	while int(speech.playback_state(ROOM,1).get("part_index",-1))!=1 and Time.get_ticks_msec()<end:await process_frame
	await wait_ms(150);refresh();remember("second_clip_starved")
	check(int(projected.get("beat_index",-1))==0,"Missing second PCM freezes the old cue instead of exposing the future host beat")
	check(absf(scene_seconds()-.24)<.000001,"First exact audio tail is retained while the next clip is starved")
	check(speech.deliver_segment(ROOM,1,clip(.24),1,2,words[1]),"Missing second clip recovers")
	check(await await_audible(1,1),"Second local clip becomes audible")
	await wait_ms(35);refresh()
	check(int(projected.get("beat_index",-1))==1,"Second cue begins with its own audible PCM")
	check(speech.pause_for_interruption(ROOM),"Local question pauses actual playback")
	refresh();var frozen:=scene_seconds();remember("interrupted")
	await wait_ms(160);refresh()
	check(absf(scene_seconds()-frozen)<.000001,"Question time does not move the actual guest renderer")
	check(speech.resume_suspended(ROOM),"The exact local interrupted clip resumes")
	end=Time.get_ticks_msec()+2000
	while speech.has_utterance(ROOM,1) and Time.get_ticks_msec()<end:await process_frame
	await wait_ms(50);refresh();remember("completed")
	check(absf(scene_seconds()-.48)<.000001,"Guest rendered time equals both native clip lengths including final samples")
	check(not renderer.animation_views.demo.player.playing,"Completed local narration cannot continue from host extrapolation")

	# An old delivered public cue must not replace a newer active serial.
	var later:=document.duplicate(true);later.id="class-one:newer"
	var later_model:=Playback.new();later_model.load_scene(scene);later_model.playing=true
	var next:=public_cue(later,later_model,2,0,0,0.,.3)
	receiver.offer(next)
	speech.accept(ROOM,"Teacher",2,words[0],2,actor,clip(.3))
	check(await await_audible(2,0),"Newer utterance becomes audible")
	receiver.offer(first);receiver.offer(second);refresh()
	check(str(projected.get("id",""))=="class-one:newer","Late older serial packets do not replace the currently audible presentation")
	check(int(projected.get("audio_sync",{}).get("serial",0))==2,"Projection retains the actual active audio serial")

	# A streaming provider initially knows only its received prefix. Its actual
	# local duration can grow without another host cue for the same spoken part.
	speech.cancel_utterance(ROOM,2)
	var streaming:=document.duplicate(true);streaming.id="class-one:streaming"
	var stream_model:=Playback.new();stream_model.load_scene(scene);stream_model.playing=true
	receiver.offer(public_cue(streaming,stream_model,3,0,0,0.,.25))
	check(speech.accept(ROOM,"Teacher",3,"A streamed explanation keeps moving as new audio arrives.",2,actor,null,1.,{"expect_audio":true}),"Guest accepts growing streamed audio")
	var packet:=clip(.25).data
	check(speech.append_live_pcm(ROOM,3,0,packet),"Actual native generator accepts its first quarter-second prefix")
	var buffer: RefCounted=speech.active[ROOM].live_buffer
	end=Time.get_ticks_msec()+2000
	while not buffer.rebuffering and Time.get_ticks_msec()<end:await process_frame
	refresh();var starved:=scene_seconds()
	await wait_ms(100);refresh()
	check(absf(scene_seconds()-starved)<.000001,"Native streamed starvation freezes the guest scene")
	check(speech.append_live_pcm(ROOM,3,12000,packet) and speech.finish_live_pcm(ROOM,3,true,24000),"The same spoken part grows to a verified half second")
	end=Time.get_ticks_msec()+2000
	while speech.has_utterance(ROOM,3) and Time.get_ticks_msec()<end:await process_frame
	await wait_ms(40);refresh()
	trace.append({"label":"growing_stream_completed","scene_seconds":scene_seconds(),"initial_host_duration":.25,"actual_pcm_duration":.5,"played_frames":buffer.played_frames})
	check(buffer.played_frames==12000 and speech.presentation_result(ROOM,3).get("audio",false),"Both streamed PCM packets actually played once")
	check(absf(scene_seconds()-.5)<.000001,"Guest simulation follows the full growing clip rather than its initial host prefix")
	running=false;speech.clear_session();renderer.queue_free();speech.queue_free();actor.queue_free();await process_frame
	var output:=OS.get_environment("LABVOLT_REMOTE_AUDIO_TRACE")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"scope":"Actual PCM, public projection, receiver and renderer; deliberately early host cues and delayed guest clips","events":trace},"\t"));file.close()
	print("REMOTE_PRESENTATION_AUDIO_CLOCK ","PASS" if failures.is_empty() else "FAIL"," (",checks," checks; delayed PCM, early cues, starvation, interruption, exact tails and stale serials)")
	quit(0 if failures.is_empty() else 1)
