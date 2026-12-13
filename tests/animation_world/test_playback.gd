extends SceneTree
## Real production speech requests and Godot PCM clocks with synthetic audio.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Playback=preload("res://scripts/campus/academics/animation_world_playback.gd")
const Storyboard=preload("res://scripts/campus/academics/animation_world_storyboard.gd")
const SCRIPT:="A small marker moves along a straight path. Its position changes as time passes, and the line helps us compare two positions."
var checks:=0
var failures: Array[String]=[]
var fixture:=""

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func until(predicate: Callable,seconds:=5.) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.)
	while not predicate.call() and Time.get_ticks_msec()<deadline:await process_frame
	return bool(predicate.call())

func requests() -> Array:
	var http:=HTTPRequest.new();root.add_child(http)
	http.timeout=5.
	if http.request(fixture+"/fixture/requests",["Authorization: Bearer sk-test-12345678901234567890"])!=OK:
		check(false,"Request-log transport starts");http.queue_free();return []
	var response: Array=await http.request_completed
	http.queue_free()
	if response[1]!=200:check(false,"Request-log transport succeeds");return []
	return JSON.parse_string(response[3].get_string_from_utf8()).requests

func clock(player: Node) -> float:
	var players: Dictionary=player.activity.get("presentation_playbacks",{})
	return float(players.motion.clock) if players.has("motion") else 0.

func check_compatibility_windows() -> void:
	var document: Dictionary={"elements":[{"id":"motion","kind":"animation","stage":0,"scene":{"version":2,"title":"Finite events","duration":12.,"objects":[{"id":"marker","type":"circle","x":100.,"y":200.,"radius":10.,"tracks":{"x":[[0.,100.],[6.,300.],[12.,100.]]}}]}}],"beats":[{"id":"b1","stage":0,"reveal_ids":["motion"],"narration":"The marker moves away."},{"id":"b2","stage":0,"narration":"The marker comes back."}]}
	var mapped:=Storyboard.compatibility_windows(document)
	check(mapped.beats[0].animation_windows.motion==[0.,6.] and mapped.beats[1].animation_windows.motion==[6.,12.],"Explicit finite motion receives complete narration windows")
	check(not document.beats[0].has("animation_windows"),"Compatibility mapping preserves the original authored document")
	var continuous:=document.duplicate(true)
	continuous.elements[0].scene.objects[0].erase("tracks")
	continuous.elements[0].scene.objects[0].bindings={"x":"100+20*t"}
	check(not Storyboard.compatibility_windows(continuous).beats[0].has("animation_windows"),"Continuous physical time formula is not stretched into a finite action")
	var follow:=continuous.duplicate(true)
	follow.elements[0].scene.objects[0].erase("bindings")
	follow.elements[0].scene.objects[0].follow={"path":"track","progress":"t*.1"}
	check(not Storyboard.compatibility_windows(follow).beats[0].has("animation_windows"),"Formula-driven path retains independent clock")
	var simulation:=document.duplicate(true)
	simulation.elements[0].scene.simulation={"clock":"presentation"}
	check(not Storyboard.compatibility_windows(simulation).beats[0].has("animation_windows"),"Explicit independent simulation clock remains untouched")
	var explicit:=document.duplicate(true)
	explicit.beats[0].animation_windows={"motion":[0.,2.]}
	check(Storyboard.compatibility_windows(explicit).beats[0].animation_windows.motion==[0.,2.],"Explicit narration timing is never overwritten")

func run() -> void:
	check_compatibility_windows()
	create_timer(110.).timeout.connect(func():push_error("Animation playback test timed out");quit(1))
	fixture="http://127.0.0.1:%s/v1"%OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")
	var client:=Client.new();root.add_child(client)
	check(client.set_local_test_endpoint(fixture) and client.set_session_key("sk-test-12345678901234567890"),"Fake HTTP connection configured")
	client.configure("gpt-5.4-mini",64,"low",true)
	client.tts_model="gpt-4o-mini-tts";client.tts_enabled=true
	check((await client.verify_class_connection()).get("ok",false),"Real text request verified")
	var generated: Dictionary=await Generation.generate(client,SCRIPT)
	check(generated.ok,"Production composition ready for playback")
	if not generated.ok:client.queue_free();finish();return
	var player:=Playback.new();root.add_child(player);player.configure(client)
	var subtitles: Array[String]=[]
	var slides: Array=[]
	player.subtitle_changed.connect(func(value):subtitles.append(value))
	player.slide_changed.connect(func(value):slides.append(value))
	check(not player.start([], .85) and player.state=="failed","Empty playback cannot start")
	check(not player.start(generated.minisegments,NAN) and player.state=="failed","Nonfinite speaking speed rejected")
	check(player.start(generated.minisegments,.85),"Valid presentation starts at slower speed")
	check(player.state=="preparing" and is_zero_approx(clock(player)),"Pending TTS holds animation clock at zero")
	check(await until(func():return player.state=="playing"),"Synthetic PCM begins actual Godot playback")
	check(await until(func():return clock(player)>.05),"Animation follows actual audible PCM clock")
	player.pause()
	var paused_clock:=clock(player)
	var paused_part: int=player.part_index
	check(player.state=="paused" and player.audio.stream_paused,"Pause pauses both state and audio")
	await create_timer(.2).timeout
	check(is_equal_approx(clock(player),paused_clock) and player.part_index==paused_part,"Paused animation and beat stay fixed")
	player.resume()
	check(player.state=="playing" and not player.audio.stream_paused,"Resume restores actual audio")
	check(await until(func():return player.state=="completed"),"All synchronized parts finish")
	var completed: Dictionary=player.report_snapshot()
	check(completed.caption_parts==0 and is_equal_approx(completed.completed_audio_seconds,.6),"Finished report records the complete continuous PCM duration")
	check(absf(clock(player)-.6)<.02,"Animation finishes at the measured utterance duration without wall-clock drift")
	check(completed.audio_stream_starts==1,"Visual cue transitions never stop or restart the continuous native audio stream")
	check(completed.utterances[0].size()==1 and completed.utterances[0][0].parts.size()==2,"Two visual cues share one independently synthesized utterance")
	check(completed.utterances[0][0].alignment_source=="measured_utterance_estimated_cues" and completed.utterances[0][0].transcript_verification=="unavailable","Audio duration, estimated cue timing and unavailable transcript verification are reported honestly")
	check(completed.validation.status=="passed" and completed.validation.evidence.audio_status=="completed_measured_pcm" and completed.validation.evidence.audio_provenance=="local_http_fixture" and not completed.validation.limitations.is_empty(),"Playback validation identifies measured PCM, synthetic fixture provenance and timing limitations separately")
	var spoken: Array=subtitles.filter(func(text):return not str(text).is_empty())
	check(spoken==generated.minisegments[0].slide_document.presentation_parts,"Subtitles equal actual spoken parts in order")
	check(slides.size()>2 and slides.all(func(slide):return slide.get("animation_states",{}).values().all(func(state):return not state.get("playing",true))),"Renderer receives clock snapshots without a second running animation clock")
	var wires:=await requests()
	var speech: Array=wires.filter(func(row):return row.path=="/v1/audio/speech")
	check(speech.size()==1 and speech[0].body.input==SCRIPT,"A short scene is one real TTS request containing every narration word exactly once")
	check(speech.all(func(row):return is_equal_approx(float(row.body.speed),1.0) and row.body.voice=="alloy"),"Neutral synthesis speed and selected supported voice reach actual TTS HTTP payload")
	var before_replay:=wires.size()
	subtitles.clear()
	check(player.start(generated.minisegments,.85),"Replay starts prepared presentation")
	check(await until(func():return player.state=="completed"),"Replay completes")
	check((await requests()).size()==before_replay and player.report_snapshot().cache_hits==1,"Replay reuses the complete utterance without new provider calls")
	check(player.start(generated.minisegments,.65),"Slower replay begins")
	check(await until(func():return player.state=="playing"),"Slow replay uses prepared PCM")
	var slow_start:=Time.get_ticks_msec()
	check(await until(func():return player.state=="completed"),"Slow replay completes")
	var slow_elapsed:=Time.get_ticks_msec()-slow_start
	check(player.start(generated.minisegments,1.2),"Faster replay begins")
	check(await until(func():return player.state=="playing"),"Fast replay uses prepared PCM")
	var fast_start:=Time.get_ticks_msec()
	check(await until(func():return player.state=="completed"),"Fast replay completes")
	check(slow_elapsed>Time.get_ticks_msec()-fast_start+250,"Voice speed changes actual PCM playback duration")
	check((await requests()).filter(func(row):return row.path=="/v1/audio/speech").size()==1,"Speed changes reuse neutral-rate voice without additional synthesis")
	check(player.timeline_duration()>.55 and player.seek(.15) and player.state=="paused","Seek from completed playback rebuilds a paused frame")
	check(absf(player.timeline_position()-.15)<.025 and absf(clock(player)-.15)<.025,"Backward seek restores exact narration and motion position")
	check(player.seek(.45) and absf(clock(player)-.45)<.025,"Forward seek reconstructs previous beat then current part")
	check(player.set_speed(.85) and is_equal_approx(player.audio.pitch_scale,.85),"Live rate updates the playback player")
	var prior_frame:=player.timeline_position()
	check(player.step_frame(1) and player.state=="paused" and absf(player.timeline_position()-prior_frame-.85/60.)<.005,"Frame step stays paused and advances one display frame")
	check(player.step_frame(-1) and absf(player.timeline_position()-prior_frame)<.005,"Backward frame restores the source time")
	player.resume()
	check(await until(func():return player.state=="completed"),"Seeked voice resumes to completion")
	check((await requests()).size()==before_replay,"Seeking and rate changes do not call the provider")
	check(player.replay_prepared() and await until(func():return player.state=="completed"),"Prepared manifest replays without starting a new run")
	check((await requests()).size()==before_replay,"Prepared replay made no provider request")
	check(player.replay_prepared() and await until(func():return player.state=="playing"),"Completion-pause race fixture starts from prepared audio")
	player.pause()
	var starts_before_finish: int=player.report_snapshot().audio_stream_starts
	player.audio.stop()
	player._audio_finished(player._revision,player._serial,player._active_utterance)
	check(player.state=="paused" and not player._pending_audio_finish.is_empty(),"A native endpoint arriving while paused is retained without advancing visuals")
	player.resume()
	check(player.state=="completed" and player.report_snapshot().audio_stream_starts==starts_before_finish and is_equal_approx(float(player.report_snapshot().completed_audio_seconds),.6),"Resuming a completed native source consumes its endpoint exactly once without replaying narration")
	client.tts_enabled=false
	var disabled_count: int=(await requests()).size()
	check(player.start(generated.minisegments,.85),"Disabled speech still permits animation with explicit captions")
	check(await until(func():return player.report_snapshot().mode=="caption"),"Disabled speech cannot replay cached voice")
	check((await requests()).size()==disabled_count and not player.audio.playing,"Disabled speech makes no provider call and emits no cached audio")
	player.stop();client.tts_enabled=true
	var slow: Dictionary=await Generation.generate(client,"AW_SLOW_SPEECH. "+SCRIPT)
	check(slow.ok and player.start(slow.minisegments,.85),"Delayed TTS test starts")
	await create_timer(.12).timeout
	check(player.state=="preparing" and is_zero_approx(clock(player)),"Provider latency does not animate or advance subtitles")
	player.stop()
	check(player.state=="canceled" and not player.audio.playing,"Stop immediately halts active request/playback")
	check(player.start(generated.minisegments,.85),"Fresh playback may start after cancellation")
	subtitles.clear()
	check(await until(func():return player.state=="completed"),"New playback completes while old response arrives")
	check(not subtitles.any(func(text):return "AW_SLOW_SPEECH" in text),"Late canceled TTS cannot replace new subtitles")
	var failure: Dictionary=await Generation.generate(client,"AW_TTS_ERROR. The marker shows this moment.")
	check(failure.ok and player.start(failure.minisegments,.85),"Voice-failure playback starts")
	check(await until(func():return player.report_snapshot().mode=="caption"),"TTS failure explicitly falls back to captions")
	check(player.report_snapshot().caption_parts>0 and player.report_snapshot().outcomes.any(func(row):return row.event=="caption_fallback"),"Debug evidence identifies caption fallback and cause")
	check(player.validation_snapshot().status=="failed" and player.validation_snapshot().evidence.audio_status=="caption_only","A renderable caption fallback cannot claim speech validation passed")
	player.stop()
	check(not player.audio.playing and player.synth.cloud_active.is_empty() and player.synth.cloud_pending.is_empty(),"Stop cancels all owned synth work")
	var timed: Dictionary=await Generation.generate(client,"AW_STORYBOARD. "+SCRIPT)
	check(timed.ok and player.start(timed.minisegments,.85),"Narration-paced storyboard starts through the actual playback path")
	if timed.ok:
		check(await until(func():return player.state=="playing"),"First timed narration begins")
		check(await until(func():return player.part_index>=1),"First timed beat completes")
		check(clock(player)>=3.9,"Timed scene reaches the first authored beat endpoint even with short synthetic audio")
		check(await until(func():return player.state=="completed"),"All timed narration beats complete")
		check(absf(clock(player)-12.)<.02,"Last audible beat reaches scene end regardless of synthesized duration")
		check(player.report_snapshot().caption_parts==0,"Timed preview uses actual voice audio")
	player.queue_free();client.queue_free();await process_frame;await process_frame
	finish()

func finish() -> void:
	print("ANIMATION_WORLD_PLAYBACK ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
