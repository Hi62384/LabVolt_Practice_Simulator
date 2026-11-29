extends Node
## Launch as a real scene, not --script. Main initializes while root is
## propagating readiness, precisely where the former lazy singleton failed.
## The generator substitutes ONLY for microphone hardware; all actual service,
## UI, handoff, PCM processing and gameplay packet listeners are exercised.
const Capture = preload("res://scripts/campus/voice/microphone_capture.gd")
var packets := 0

func _ready() -> void:
 run.call_deferred()

func run() -> void:
 var game: Node = get_node("Main")
 var mic: Node = get_tree().root.get_node_or_null("MicrophoneCapture")
 assert(is_instance_valid(mic) and mic.is_inside_tree() and mic.can_process(), "Capture autoload must exist before Main initializes.")
 assert(game.faculty.shared_microphone == mic, "Faculty must bind the actual autoload on cold boot.")
 assert(game.faculty.natural_voice.microphone == mic, "Natural NPC voice must bind the same capture owner.")
 assert(game.voice_chat.microphone == mic, "Gameplay V-key capture must bind the same capture owner.")
 assert(Capture.shared(game) == mic)
 game.host_openai.enabled = false
 game.player.set_physics_process(false)
 game.front.settings_page()
 var settings: Node = game.front.menu_page
 settings._select("Audio")
 var meter: Node
 for child in settings.body.get_children():
  if child.get_script() != null and child.get_script().resource_path == "res://scripts/campus/voice/microphone_meter.gd":
   meter = child
   break
 assert(is_instance_valid(meter) and meter._start(), "Actual main-menu settings meter must start.")
 assert(meter.microphone == mic, "Settings and gameplay must never use separate capture objects.")
 var device: AudioStreamPlayer = mic.player
 assert(is_instance_valid(device) and device.is_inside_tree() and mic.is_active())
 device.stop()
 var stream := AudioStreamGenerator.new()
 stream.mix_rate = AudioServer.get_mix_rate()
 stream.buffer_length = .5
 device.stream = stream
 device.play()
 var generator: AudioStreamGeneratorPlayback = device.get_stream_playback()
 assert(generator != null)
 mic.packet_ready.connect(func(_pcm: PackedByteArray, _data: Dictionary): packets += 1)
 await feed(generator, int(stream.mix_rate), 20)
 assert(packets > 10 and float(mic.diagnostic.rms) > .01 and meter.meter.value > .01, "Settings receives real synthetic PCM through capture effect.")
 var epoch: int = mic.capture_epoch
 settings.closed.emit()
 for i in 3: await get_tree().process_frame
 assert(not mic._has_meter_consumer() and mic.consumers.has("settings_handoff"), "Closing settings preserves the working device without a recording consumer.")
 assert(mic.is_active() and mic.player == device and mic.capture_epoch == epoch)
 game.front.entered()
 for i in 3: await get_tree().process_frame
 assert(mic.consumers.has("device_ready") and not mic.consumers.has("settings_handoff"), "Gameplay claims the exact working settings stream.")
 assert(mic.player == device and mic.capture_epoch == epoch and not mic._has_recording_consumer())
 # Headless windows cannot produce a real physical V key or focus event.
 # Authorize the same recording consumer that the V-key handler subscribes.
 var before := packets
 mic.subscribe("human_voice", true)
 await feed(generator, int(stream.mix_rate), 20)
 assert(packets > before + 10 and mic.capture_epoch == epoch and mic.player == device, "Gameplay receives PCM without reopening the device.")
 assert(float(game.voice_chat.packet_activity.get("rms", 0.0)) > .01, "Actual gameplay packet listener receives microphone amplitude.")
 game.voice_chat.talking = true
 game.voice_chat._update_mic_meter(.2, game.client_preferences.values)
 assert(game.voice_chat.mic_meter.value > 0.0, "Gameplay HUD displays the received input amplitude.")
 assert(game.voice_chat.badge.text not in ["MIC · CONNECTING", "MIC · CAPTURE FAILED", "MIC · NO INPUT FRAMES"])
 game.voice_chat.talking = false
 mic.subscribe("human_voice", false)
 game.voice_chat._stop()
 print("MICROPHONE_COLD_BOOT PASS (real scene startup, shared settings/gameplay owner, handoff and gameplay PCM/HUD)")
 get_tree().quit(0)

func feed(generator: AudioStreamGeneratorPlayback, rate: int, blocks: int) -> void:
 var count := int(rate * .04)
 for block in blocks:
  var frames := PackedVector2Array()
  frames.resize(count)
  for i in count:
   var v := sin(float(block * count + i) * TAU * 220.0 / rate) * .08
   frames[i] = Vector2(v, v)
  generator.push_buffer(frames)
  await get_tree().create_timer(.04).timeout
