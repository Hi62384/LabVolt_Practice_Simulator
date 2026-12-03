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
	reopened.clear();DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	provider.queue_free()
	await process_frame
	print("PASS real Kokoro Godot provider, warm cache, identity and cancellation")
	quit()
