extends SceneTree
## AudioServer's actual effect ring continues on its audio thread during a
## deliberately blocked gameplay frame. Source is synthetic, not a microphone.
const Capture=preload("res://scripts/campus/voice/microphone_capture.gd")
const STALL_MS:=10520
const STARTUP_LIMIT_MS:=3000
const SOURCE_RATE:=16000
const SOURCE_SECONDS:=12
const TONE_SECONDS:=3
var bytes:=0
var peak:=0.
var failures: Array[String]=[]
func _initialize() -> void:run.call_deferred()

func check(condition: bool,message: String) -> bool:
	if not condition:
		failures.append(message)
		printerr("MICROPHONE_FRAME_STALL FAIL: ",message)
	return condition

func prime_generator(mic: Node) -> WeakRef:
	var device: AudioStreamPlayer=mic.player
	device.stop()
	var stream:=AudioStreamGenerator.new()
	stream.mix_rate_mode=AudioStreamGenerator.MIX_RATE_CUSTOM
	stream.mix_rate=SOURCE_RATE
	stream.buffer_length=SOURCE_SECONDS+1.
	device.stream=stream
	device.play()
	var generator: AudioStreamGeneratorPlayback=device.get_stream_playback()
	if not check(is_instance_valid(generator),"Synthetic playback initialized"):return null
	var pcm:=PackedByteArray()
	pcm.resize(SOURCE_RATE*SOURCE_SECONDS*2)
	# A short tone followed by long silence. This makes current silence
	# unambiguous after the stall even if the dummy driver runs a little slow.
	for index in SOURCE_RATE*TONE_SECONDS:
		pcm.encode_s16(index*2,roundi(sin(float(index)*TAU*220./SOURCE_RATE)*2000.))
	var frames: PackedVector2Array=mic.processor.ToFrames(pcm)
	if not check(generator.push_buffer(frames),"Synthetic source accepted all frames"):return null
	# The fixture coroutine must not retain playback through shutdown.
	return weakref(generator)

func await_live_tone(mic: Node) -> bool:
	var deadline:=Time.get_ticks_msec()+STARTUP_LIMIT_MS
	var minimum_frames:=roundi(AudioServer.get_mix_rate()*.02)
	var observed_peak:=0.
	while Time.get_ticks_msec()<deadline:
		# Let the main thread complete source startup and allow the independent
		# audio driver to mix in wall-clock time, including on headless runners.
		await process_frame
		OS.delay_msec(5)
		var current_meter: float=mic.live_meter_rms()
		observed_peak=maxf(observed_peak,current_meter)
		if mic.capture.get_frames_available()>=minimum_frames and current_meter>.01:
			print("MICROPHONE_FRAME_STALL onset: rms=",current_meter," queued=",mic.capture.get_frames_available()," driver=",AudioServer.get_driver_name())
			return true
	check(false,"Audio-thread tone did not arrive within startup bound; peak="+str(observed_peak)+" queued="+str(mic.capture.get_frames_available())+" active="+str(mic.is_active())+" driver="+AudioServer.get_driver_name())
	return false

func run() -> void:
	var mic: Node=Capture.shared(root)
	mic.configure({"microphone_device":"Default","microphone_mode":"manual","microphone_muted":false})
	mic.subscribe("frame_stall_fixture",true)
	mic.set_process(false)
	var device: AudioStreamPlayer=mic.player
	var retired_playback: WeakRef
	var report:={}
	if check(is_instance_valid(device) and mic.capture!=null and mic.capture.buffer_length>=Capture.CAPTURE_BUFFER_SECONDS,"Capture ring initialized"):
		retired_playback=prime_generator(mic)
		var tone_ready:=false
		if retired_playback!=null:tone_ready=await await_live_tone(mic)
		if tone_ready:
			# Start with a verified live signal, then leave the recording ring
			# untouched while the actual audio thread continues to mix.
			mic.capture.clear_buffer()
			var before_discarded: int=mic.capture.get_discarded_frames()
			var before:=Time.get_ticks_msec()
			OS.delay_msec(STALL_MS)
			var stalled_ms:=Time.get_ticks_msec()-before
			var queued: int=mic.capture.get_frames_available()
			var discarded: int=mic.capture.get_discarded_frames()-before_discarded
			var current_meter: float=mic.live_meter_rms()
			check(current_meter<.005,"Live meter shows current silence, not historical queued speech: "+str(current_meter))
			check(mic.capture.get_frames_available()>=queued,"Reading the live meter must not consume recording PCM")
			var packet_ages: Array[float]=[]
			mic.packet_ready.connect(func(packet: PackedByteArray,data: Dictionary):
				bytes+=packet.size()
				peak=maxf(peak,float(data.get("peak",0.)))
				packet_ages.append(float(data.get("packet_age_ms",0.))))
			mic.drain_pending()
			check(queued>AudioServer.get_mix_rate()*8.,"Actual audio thread produced more than eight seconds during stall: "+str(queued))
			check(discarded==0,"Capture ring preserved every frame during stall: "+str(discarded))
			check(bytes>16000*8*2 and peak>.01,"Complete queued PCM retains original audible tone: bytes="+str(bytes)+" peak="+str(peak))
			check(not packet_ages.is_empty() and packet_ages[0]>8000.,"Old queued audio has stale age for live transport")
			check(not packet_ages.is_empty() and packet_ages.back()<1000.,"Catch-up progresses toward current capture time")
			report={"stalled_ms":stalled_ms,"queued_frames":queued,"input_rate":AudioServer.get_mix_rate(),"discarded_frames":discarded,"delivered_pcm_bytes":bytes,"peak_source":peak,"live_meter_during_stale_speech":current_meter,"oldest_packet_age_ms":packet_ages[0] if not packet_ages.is_empty() else -1.,"drain_ms":mic.diagnostic.capture_processing_ms,"buffer_seconds":mic.capture.buffer_length,"scope":"Synthetic generator through real AudioServer; no microphone/model accuracy claim"}
	mic.subscribe("frame_stall_fixture",false)
	# Retire the source before removing its buses; run cleanup even on failure
	# so an assertion cannot leave CI hanging until its outer timeout.
	if is_instance_valid(device):
		device.stop()
		device.stream=null
		device.queue_free()
	await process_frame
	await create_timer(.1).timeout
	mic.queue_free()
	await process_frame
	await create_timer(.1).timeout
	check(retired_playback==null or retired_playback.get_ref()==null,"Synthetic playback released after fixture cleanup")
	if failures.is_empty():
		print("MICROPHONE_FRAME_STALL PASS ",JSON.stringify(report))
	else:
		printerr("MICROPHONE_FRAME_STALL failures=",failures.size()," ",JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
