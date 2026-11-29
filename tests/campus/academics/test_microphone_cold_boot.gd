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
 var settings_peak := {"rms": 0.0, "meter": 0.0}
 var observe_settings := func(_pcm: PackedByteArray, data: Dictionary):
  settings_peak.rms = maxf(float(settings_peak.rms), float(data.get("rms", 0.0)))
  settings_peak.meter = maxf(float(settings_peak.meter), meter.meter.value)
 mic.packet_ready.connect(observe_settings)
 await feed(generator, int(stream.mix_rate), 20)
 mic.packet_ready.disconnect(observe_settings)
 assert(packets > 10 and float(settings_peak.rms) > .01 and float(settings_peak.meter) > .01, "Settings receives real synthetic PCM through capture effect.")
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
 # The real audio thread may deliver an underrun/silent block after the
 # final generated tone. Assert measured peak activity while packets arrive,
 # rather than assuming the most recent packet after a timer is voiced.
 # Disable only the headless focus/key polling after device handoff.
 game.voice_chat.set_process(false)
 var observed := {"rms": 0.0, "meter": 0.0, "valid_badge": false}
 var observe := func(_pcm: PackedByteArray, _data: Dictionary):
  observed.rms = maxf(float(observed.rms), float(game.voice_chat.packet_activity.get("rms", 0.0)))
  game.voice_chat.talking = true
  game.voice_chat._update_mic_meter(.02, game.client_preferences.values)
  observed.meter = maxf(float(observed.meter), game.voice_chat.mic_meter.value)
  if game.voice_chat.mic_meter.value > 0.0 and game.voice_chat.badge.text not in ["MIC · CONNECTING", "MIC · CAPTURE FAILED", "MIC · NO INPUT FRAMES", "MIC · SILENT INPUT"]:
   observed.valid_badge = true
  game.voice_chat.talking = false
 mic.packet_ready.connect(observe)
 mic.subscribe("human_voice", true)
 await feed(generator, int(stream.mix_rate), 20)
 mic.packet_ready.disconnect(observe)
 assert(packets > before + 10 and mic.capture_epoch == epoch and mic.player == device, "Gameplay receives PCM without reopening the device.")
 assert(float(observed.rms) > .01, "Actual gameplay packet listener receives microphone amplitude.")
 assert(float(observed.meter) > 0.0 and observed.valid_badge, "Gameplay HUD displays the received input amplitude while valid samples arrive.")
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
