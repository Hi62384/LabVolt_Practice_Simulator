extends SceneTree
## AudioServer's actual effect ring continues on its audio thread during a
## deliberately blocked gameplay frame. Source is synthetic, not a microphone.
const Capture=preload("res://scripts/campus/voice/microphone_capture.gd")
var bytes:=0
var peak:=0.
func _initialize() -> void:run.call_deferred()
func prime_generator(mic: Node) -> WeakRef:
	var device: AudioStreamPlayer=mic.player
	device.stop()
	var stream:=AudioStreamGenerator.new();stream.mix_rate=16000;stream.buffer_length=12.
	device.stream=stream;device.play()
	var generator: AudioStreamGeneratorPlayback=device.get_stream_playback()
	var pcm:=PackedByteArray();pcm.resize(16000*11*2)
	# Old speech remains in the ring when the latest audio is silence.
	for index in 16000*11:
		pcm.encode_s16(index*2,roundi(sin(float(index)*TAU*220./16000.)*2000.) if index<16000*9 else 0)
	var frames: PackedVector2Array=mic.processor.ToFrames(pcm)
	assert(generator.push_buffer(frames))
	# End the setup scope before yielding: the fixture's coroutine must not
	# retain temporary strong references to the playback during shutdown.
	return weakref(generator)
func run() -> void:
	var mic: Node=Capture.shared(root)
	mic.configure({"microphone_device":"Default","microphone_mode":"manual","microphone_muted":false})
	mic.subscribe("frame_stall_fixture",true)
	mic.set_process(false)
	var device: AudioStreamPlayer=mic.player
	assert(is_instance_valid(device) and mic.capture.buffer_length>=Capture.CAPTURE_BUFFER_SECONDS)
	var retired_playback: WeakRef=prime_generator(mic)
	# Let the source replacement finish its normal main-thread lifecycle before
	# simulating a stall during gameplay, rather than stalling engine startup.
	await process_frame;await create_timer(.1).timeout
	assert(mic.live_meter_rms()>.01,"Audio-thread meter sees the current synthetic tone without draining PCM")
	mic.capture.clear_buffer()
	var before_discarded: int=mic.capture.get_discarded_frames()
	var before:=Time.get_ticks_msec()
	OS.delay_msec(10520)
	var stalled_ms:=Time.get_ticks_msec()-before
	var queued: int=mic.capture.get_frames_available()
	var discarded: int=mic.capture.get_discarded_frames()-before_discarded
	var current_meter: float=mic.live_meter_rms()
	assert(current_meter<.005,"The live meter must show current silence, not the seconds of queued speech")
	assert(mic.capture.get_frames_available()>=queued,"Reading the live meter must not consume recording PCM")
	var packet_ages: Array[float]=[]
	mic.packet_ready.connect(func(packet: PackedByteArray,data: Dictionary):
		bytes+=packet.size()
		peak=maxf(peak,float(data.get("peak",0.)))
		packet_ages.append(float(data.get("packet_age_ms",0.))))
	mic.drain_pending()
	assert(not packet_ages.is_empty() and packet_ages[0]>8000.,"Old queued audio must have a stale age for live transport")
	assert(packet_ages.back()<1000.,"Catch-up must progress toward current capture time")
	assert(queued>AudioServer.get_mix_rate()*8.,"The audio thread did not produce the expected synthetic stall fixture")
	assert(discarded==0,"The capture ring discarded frames during the reported gameplay stall")
	assert(bytes>16000*8*2 and peak>.01,"Queued speech-sized PCM did not survive the frame stall")
	var report:={"stalled_ms":stalled_ms,"queued_frames":queued,"input_rate":AudioServer.get_mix_rate(),"discarded_frames":discarded,"delivered_pcm_bytes":bytes,"live_meter_during_stale_speech":current_meter,"oldest_packet_age_ms":packet_ages[0],"drain_ms":mic.diagnostic.capture_processing_ms,"buffer_seconds":mic.capture.buffer_length,"scope":"Synthetic generator through real AudioServer; no microphone/model accuracy claim"}
	mic.subscribe("frame_stall_fixture",false)
	# The fixture owns the replacement generator. Retire its player while the
	# capture bus still exists, then remove the service and verify that no
	# synthetic playback survives either owner.
	device.stream=null
	device.queue_free();await process_frame;await create_timer(.1).timeout
	mic.queue_free();await process_frame;await create_timer(.1).timeout
	if retired_playback.get_ref()!=null:
		push_error("Synthetic playback remained alive after fixture cleanup");quit(1);return
	print("MICROPHONE_FRAME_STALL PASS ",JSON.stringify(report))
	quit(0)
