extends SceneTree
## Real installed Python/ONNX model through the actual Godot host provider.
## Runs independently of cloud credentials; this is not a complete lecture.
const Provider=preload("res://scripts/campus/academics/kokoro_speech_provider.gd")
const Profiles=preload("res://scripts/campus/academics/kokoro_voice_profiles.gd")
const Delivery=preload("res://scripts/campus/academics/character_voice_delivery.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Cache=preload("res://scripts/campus/academics/persistent_speech_cache.gd")
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var provider=Provider.new()
	root.add_child(provider)
	assert(Provider.assets_available())
	assert(provider.fallback_model().is_empty())
	var delivery:=Delivery.build({"id":"mr_bro"},Profiles.MODEL,2,"steady")
	delivery.request_id="real-cold"
	delivery.projection="lecture"
	var line:="Voltage is the difference in electric potential between two points."
	var started:=Time.get_ticks_msec()
	var cold: Dictionary=await provider.speak(line,{},delivery.voice,delivery)
	if not cold.get("ok",false):
		printerr("FAIL real provider: "+str(cold))
		quit(1);return
	assert(Player.valid_stream(cold.stream) and cold.provider=="kokoro")
	print("KOKORO_GODOT_COLD "+JSON.stringify({"elapsed_ms":Time.get_ticks_msec()-started,"metrics":cold.local_metrics}))
	var path:="user://kokoro_real_test_"+Crypto.new().generate_random_bytes(8).hex_encode()
	var cache:=Cache.new(path)
	var key:=Synth.part_signature(line,delivery)
	assert(cache.store(key,cold.stream))
	var reopened:=Cache.new(path)
	started=Time.get_ticks_msec()
	var warm: AudioStreamWAV=reopened.lookup(key)
	assert(Player.valid_stream(warm) and warm.data==cold.stream.data)
	print("KOKORO_GODOT_WARM "+JSON.stringify({"elapsed_ms":Time.get_ticks_msec()-started,"bytes":warm.data.size()}))
	var warm_delivery:=Delivery.build({"id":"dr_volts"},Profiles.MODEL,2,"excited")
	warm_delivery.request_id="real-warm"
	var second: Dictionary=await provider.speak("A capacitor stores energy in its electric field.",{},warm_delivery.voice,warm_delivery)
	assert(second.ok and Player.valid_stream(second.stream))
	assert(provider.diagnostics().completed==2 and provider.diagnostics().paid_fallback_requests==0)
	var canceled:=delivery.duplicate(true);canceled.request_id="real-cancel";canceled._valid=func():return false
	var canceled_result: Dictionary=await provider.speak(line,{},canceled.voice,canceled)
	assert(canceled_result.get("canceled",false))
	# Exercise repeated uncached turns, not merely warm-cache lookups.
	var turns:=["Hello there, how are you today?","I have another question about current.","That is an interesting idea.","Let us try a different example.","The resistor limits the current.","We can discuss that later.","Thanks for explaining the circuit.","One last thing before I go."]
	for index in turns.size():
		var next:=Delivery.build({"id":"mr_bro" if index%2==0 else "dr_volts"},Profiles.MODEL,1,"steady")
		next.request_id="real-repeat-"+str(index)
		var reply: Dictionary=await provider.speak(turns[index],{},next.voice,next)
		if not reply.get("ok",false):
			printerr("FAIL real provider repeated interaction "+str(index)+": "+str(reply))
			quit(1);return
		assert(Player.valid_stream(reply.stream) and provider.jobs.is_empty())
	assert(provider.diagnostics().completed==10 and provider.diagnostics().paid_fallback_requests==0)
	var managed:=Provider.managed_runtime_directory()
	if not managed.is_empty() and str(Provider.runtime_paths().worker)==managed.path_join("worker.py"):
		assert(FileAccess.get_file_as_string(provider.directory.path_join("worker.py"))==FileAccess.get_file_as_string(Provider.BUNDLED_WORKER))
	# The production synthesizer owns retry scheduling. Verify the native
	# provider exposes a retryable crash and the next attempt restarts it.
	var old_pid:=int(provider.worker_pid)
	var recovery:=delivery.duplicate(true)
	recovery.request_id="real-crash-recovery"
	var kill_child:=func():
		if provider.worker_pid==old_pid and provider.jobs.has(recovery.request_id):OS.kill(old_pid)
	kill_child.call_deferred()
	var crashed: Dictionary=await provider.speak("This is a spoken response during a worker restart.",{},recovery.voice,recovery)
	assert(crashed.get("retryable",false) and Synth._safe_to_retry(crashed) and provider.jobs.is_empty())
	while Time.get_ticks_msec()<=provider.restart_after_ms:await process_frame
	recovery.request_id="real-crash-retry"
	var recovered: Dictionary=await provider.speak("This is a spoken response during a worker restart.",{},recovery.voice,recovery)
	assert(recovered.get("ok",false) and Player.valid_stream(recovered.stream) and provider.worker_restarts>0)
	assert(provider.jobs.is_empty() and provider.diagnostics().paid_fallback_requests==0)
	print("KOKORO_RECOVERY "+JSON.stringify(provider.diagnostics()))
	reopened.clear();DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	provider.queue_free()
	await process_frame
	print("PASS real Kokoro Godot provider, warm cache, identity and cancellation")
	quit()
