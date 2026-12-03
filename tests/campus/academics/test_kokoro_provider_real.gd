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

func _kill_during_request(provider: Node,pid: int,request_id: String) -> void:
	if provider.worker_pid==pid and provider.jobs.has(request_id):
		assert(OS.kill(pid)==OK,"Could not terminate the fixture's own Kokoro child process.")

func _cancel_during_backoff(provider: Node,request_id: String) -> void:
	provider.cancel_speech_request(request_id)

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
	# More than the reported 4–5 interactions, with distinct uncached text and
	# alternating characters. No cloud fallback or cache can hide a dead worker.
	var turns:=["Hello there, how are you today?","I have another question about current.","That is an interesting idea.","Let's try a different example.","The resistor limits the current.","We can discuss that later.","Thanks for explaining the circuit.","One last thing before I go."]
	for index in turns.size():
		var next:=Delivery.build({"id":"mr_bro" if index%2==0 else "dr_volts"},Profiles.MODEL,1,"steady")
		next.request_id="real-repeat-"+str(index)
		var reply: Dictionary=await provider.speak(str(turns[index]),{},next.voice,next)
		if not reply.get("ok",false):
			printerr("FAIL real provider repeated interaction "+str(index)+": "+str(reply)+" diagnostics="+JSON.stringify(provider.diagnostics()))
			quit(1);return
		assert(Player.valid_stream(reply.stream))
		assert(provider.jobs.is_empty(),"Every completed request releases its queue reservation.")
	assert(provider.diagnostics().completed==10 and provider.diagnostics().paid_fallback_requests==0)
	var managed:=Provider.managed_runtime_directory()
	if not managed.is_empty() and str(Provider.runtime_paths().worker)==managed.path_join("worker.py"):
		assert(FileAccess.get_file_as_string(provider.directory.path_join("worker.py"))==FileAccess.get_file_as_string(Provider.BUNDLED_WORKER),"Existing installations must use the game's current worker without another model download.")
	var before:=int(provider.worker_launches)
	var old_pid:=int(provider.worker_pid)
	var recovery:=delivery.duplicate(true)
	recovery.request_id="real-crash-recovery"
	_kill_during_request.call_deferred(provider,old_pid,str(recovery.request_id))
	var recovered: Dictionary=await provider.speak("This is a new spoken response after the worker stops unexpectedly.",{},recovery.voice,recovery)
	if not recovered.get("ok",false):
		printerr("FAIL real provider automatic recovery: "+str(recovered)+" diagnostics="+JSON.stringify(provider.diagnostics()))
		quit(1);return
	assert(Player.valid_stream(recovered.stream))
	assert(provider.worker_launches>before and provider.worker_failures>0 and provider.worker_pid!=old_pid,"Worker must recover in the same game process.")
	assert(provider.jobs.is_empty() and provider.diagnostics().paid_fallback_requests==0)
	provider._retire_worker("fixture backoff cancellation")
	var cancelled_backoff:=delivery.duplicate(true)
	cancelled_backoff.request_id="real-backoff-cancel"
	_cancel_during_backoff.call_deferred(provider,str(cancelled_backoff.request_id))
	var cancelled_reply: Dictionary=await provider.speak("This cancelled turn must never be replayed.",{},cancelled_backoff.voice,cancelled_backoff)
	assert(cancelled_reply.get("canceled",false) and provider.jobs.is_empty())
	var final_delivery:=delivery.duplicate(true)
	final_delivery.request_id="real-after-cancel"
	var final_reply: Dictionary=await provider.speak("The next valid turn still works.",{},final_delivery.voice,final_delivery)
	assert(final_reply.get("ok",false) and Player.valid_stream(final_reply.stream) and provider.jobs.is_empty())
	assert(provider.diagnostics().paid_fallback_requests==0)
	print("KOKORO_RECOVERY "+JSON.stringify(provider.diagnostics()))
	reopened.clear();DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	provider.queue_free()
	await process_frame
	print("PASS real Kokoro Godot provider, warm cache, repeated interactions, worker restart and cancellation")
	quit()
