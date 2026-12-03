extends SceneTree
## Actual native generator starvation, suspended arrival and audible recovery.
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
var failures: Array[String]=[]
var events: Array[Dictionary]=[]
var starts:=0

func _initialize() -> void:run.call_deferred()
func check(ok: bool,message: String) -> void:
	if not ok:failures.append(message);push_error(message)
func wait_ms(duration: int) -> void:
	var deadline:=Time.get_ticks_msec()+duration
	while Time.get_ticks_msec()<deadline:await process_frame

func run() -> void:
	create_timer(10.).timeout.connect(func():push_error("SPEECH_LIVE_REBUFFER timeout");quit(1))
	var player:=Player.new();root.add_child(player)
	var actor:=Node3D.new();root.add_child(actor)
	player.playback_started.connect(func(_channel,_serial,_at_ms):starts+=1)
	player.utterance_lifecycle.connect(func(_channel,_serial,stage,details):events.append({"stage":stage,"details":details.duplicate(true)}))
	check(player.accept("stream","Teacher",1,"Compare the current throughout this complete explanation.",2,actor,null,1.,{"expect_audio":true}),"Streaming speech is accepted before PCM exists.")
	var pcm:=PackedByteArray();pcm.resize(12000)
	for index in 6000:pcm.encode_s16(index*2,2500)
	check(player.append_live_pcm("stream",1,0,pcm),"The first quarter second enters the real bounded native generator.")
	var queued: Dictionary=player.playback_state("stream",1)
	check(not queued.audible and is_zero_approx(queued.part_seconds) and starts==0,"Queued generator samples cannot claim audible playback before consumption.")
	var buffer: RefCounted=player.active.stream.live_buffer
	while not buffer.rebuffering:await process_frame
	var frozen: Dictionary=player.playback_state("stream",1)
	check(frozen.audible and frozen.paused and frozen.clock_source=="consumed_stream_frames" and frozen.part_seconds>0.,"A drained native ring freezes its measured sample cursor.")
	var progress:=events.filter(func(event):return event.stage=="part_progress" and event.details.reason=="audio_starvation")
	check(progress.size()==1 and not progress[0].details.playback.paused,"The final consumed samples are published before the starvation freeze.")
	await wait_ms(120)
	check(is_equal_approx(player.playback_state("stream",1).part_seconds,frozen.part_seconds),"Time waiting for provider packets is never counted as heard speech.")
	check(player.pause_for_interruption("stream"),"A question can suspend the rebuffering stream.")
	check(player.append_live_pcm("stream",1,12000,pcm) and player.finish_live_pcm("stream",1,true,24000),"The remaining audio can arrive and finalize while the question holds playback.")
	await wait_ms(55)
	check(is_equal_approx(player.playback_state("stream",1).part_seconds,frozen.part_seconds),"Incoming packets cannot advance a suspended utterance.")
	check(player.resume_suspended("stream"),"The same native stream resumes after the question.")
	check(player.playback_state("stream",1).paused,"Recovery waits for the newly queued samples to be consumed.")
	while player.has_utterance("stream",1):await process_frame
	var recovered:=events.filter(func(event):return event.stage=="part_progress" and event.details.reason=="audio_recovered")
	check(recovered.size()==1 and not recovered[0].details.playback.paused and recovered[0].details.playback.part_seconds>frozen.part_seconds,"Recovery publishes a running clock only after new native frames have played.")
	var completed:=events.filter(func(event):return event.stage=="part_completed")
	check(starts==1 and completed.size()==1 and absf(float(completed[0].details.playback.part_seconds)-.5)<.000001,"One rendition completes exactly once with its full half-second duration.")
	check(buffer.played_frames==12000 and player.presentation_result("stream",1).audio,"Both PCM sections played once without dropping or replaying frames.")
	check(player.recent_speech_gaps.any(func(gap):return gap.reason=="audio_starvation" and gap.duration_ms>=120 and not gap.intentional),"The true packet starvation duration remains separately diagnosed.")
	player.clear_session();player.queue_free();actor.queue_free()
	await process_frame;await create_timer(.12).timeout
	print("SPEECH_LIVE_REBUFFER ","PASS" if failures.is_empty() else "FAIL"," native consumed frames, starvation freeze, interrupted recovery and exact completion")
	quit(0 if failures.is_empty() else 1)
