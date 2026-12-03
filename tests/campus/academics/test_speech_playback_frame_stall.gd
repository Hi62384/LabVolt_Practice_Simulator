extends SceneTree
## Real AudioStreamPlayer completion after a blocked main thread. Wall time
## alone must neither reject an already played clip nor credit a stuck player.
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
var failures: Array[String]=[]
var native_completions:=0

func _initialize() -> void:call_deferred("run")

func check(value: bool,message: String) -> void:
	if not value:failures.append(message);push_error(message)

func run() -> void:
	var speech:=Speech.new();root.add_child(speech);speech.set_process(false)
	var actor:=Node3D.new();root.add_child(actor)
	var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000
	var samples:=PackedByteArray();samples.resize(9600);samples.fill(20);wav.data=samples
	check(speech.accept("stalled","Teacher",1,"Keep the complete sentence.",2,actor,wav),"Actual clip must be accepted.")
	var audio: AudioStreamPlayer3D=speech.active.stalled.player
	audio.finished.connect(func():native_completions+=1)
	await create_timer(.05).timeout
	# The mixer keeps running while the render/game thread cannot dispatch its
	# completion signal. Reproduce the production watchdog's first resumed tick.
	OS.delay_msec(1300)
	speech._process_playback(1.3)
	check(speech.presentation_result("stalled",1).is_empty(),"A stale wall deadline must allow the queued native completion to dispatch.")
	for frame in 4:await process_frame
	var delivered: Dictionary=speech.presentation_result("stalled",1)
	check(native_completions==1 and delivered.get("presented",false) and delivered.get("audio",false),"Only the actual native completion may credit the played sentence.")
	check(float(delivered.get("audio_playback_ms",0.))<=301.,"Main-thread stall time must not inflate actual fixed-clip playback duration.")

	check(speech.accept("stuck","Teacher",1,"Do not credit unplayed speech.",2,actor,wav),"Stuck-player scenario must be accepted.")
	await create_timer(.05).timeout
	speech.active.stuck.player.stream_paused=true
	speech.set_process(true)
	var deadline:=Time.get_ticks_msec()+3500
	while speech.presentation_result("stuck",1).is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	var rejected: Dictionary=speech.presentation_result("stuck",1)
	check(not rejected.is_empty() and not rejected.get("presented",true),"A genuinely stalled player must still fail within the bounded watchdog grace.")

	# Segments share one utterance serial. An already queued signal from an old
	# player must not finish the following segment with that same serial.
	speech.set_process(false)
	var parts:=["The first sentence.","The following sentence."]
	check(speech.accept("late-part","Teacher",1," ".join(parts),2,actor,null,1.,{"expect_audio":true,"presentation_parts":parts}),"Segment identity scenario must be accepted.")
	check(speech.deliver_segment("late-part",1,wav,0,2,parts[0]) and speech.deliver_segment("late-part",1,wav,1,2,parts[1]),"Both native segments must be queued.")
	var first_player: AudioStreamPlayer3D=speech.active["late-part"].player
	first_player.finished.emit()
	check(speech.active.has("late-part") and int(speech.active["late-part"].item.segment_index)==1,"The first completion must advance exactly one segment.")
	first_player.finished.emit()
	check(speech.active.has("late-part") and int(speech.active["late-part"].item.segment_index)==1 and speech.presentation_result("late-part",1).is_empty(),"A stale segment completion must not credit the current segment.")
	speech.clear_session();speech.queue_free();actor.queue_free()
	await process_frame;await create_timer(.12).timeout
	if failures.is_empty():print("SPEECH_PLAYBACK_FRAME_STALL PASS (native completion, bounded watchdog, accurate duration, stale segment)")
	else:print("SPEECH_PLAYBACK_FRAME_STALL FAIL ",failures)
	quit(0 if failures.is_empty() else 1)
