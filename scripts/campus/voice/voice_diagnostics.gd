extends Window
var game: Node
var readout: TextEdit
var auto_refresh: CheckButton
var copy_button: Button
var clock:=0.0
func configure(owner: Node) -> void:
 game=owner;title="Voice diagnostics";size=Vector2i(850,650);min_size=Vector2i(540,400)
 var layout:=VBoxContainer.new();layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(layout)
 var controls:=HBoxContainer.new();layout.add_child(controls)
 copy_button=Button.new();copy_button.text="Copy report";copy_button.pressed.connect(_copy_report);controls.add_child(copy_button)
 var refresh:=Button.new();refresh.text="Refresh now";refresh.pressed.connect(func():_refresh(true));controls.add_child(refresh)
 auto_refresh=CheckButton.new();auto_refresh.text="Auto refresh";auto_refresh.button_pressed=true;controls.add_child(auto_refresh)
 readout=TextEdit.new();readout.editable=false;readout.size_flags_vertical=Control.SIZE_EXPAND_FILL;layout.add_child(readout)
 close_requested.connect(queue_free)
 popup_centered();_refresh()
func _process(delta: float) -> void:
 clock+=delta
 if clock>=.5:clock=0.0;_refresh()
func _copy_report() -> void:
 if readout==null:return
 auto_refresh.button_pressed=false
 DisplayServer.clipboard_set(readout.text)
 copy_button.text="Copied report"

func _refresh(force: bool=false) -> void:
 if not is_instance_valid(game) or readout==null:return
 # Keep the inspected snapshot and text selection stable until the user
 # requests another refresh. Copy always captures exactly what is visible.
 if not force and (not auto_refresh.button_pressed or readout.has_selection() or readout.has_focus()):return
 var microphone:=get_tree().root.get_node_or_null("MicrophoneCapture")
 var data:={"microphone":microphone.diagnostic if is_instance_valid(microphone) else {"active":false},"device":AudioServer.input_device,"output":AudioServer.output_device,
  "echo_management":"The game does not provide acoustic echo cancellation. Speaker protection gates open-mic NPC recognition during playback; headphones or push-to-talk allow interruption.",
  "speech_model":game.host_openai.tts_model,"recognition_model":game.host_openai.stt_model,
  "lifecycle":preload("res://scripts/campus/ai/openai_models.gd").lifecycle(game.host_openai.tts_model)}
 if game.host_openai.has_method("request_diagnostics"):data.ai_requests=game.host_openai.request_diagnostics()
 if is_instance_valid(game.faculty):
  data.conversation=game.faculty.natural_voice.diagnostic
  data.synthesis=game.faculty.speech_synth.diagnostics()
  data.playback=game.faculty.speech_player.diagnostics()
  data.playback.pending_network=game.faculty.pending_voice.size()
  var live: Dictionary={}
  for key in game.faculty.speech_player.live_buffers:live[key]=game.faculty.speech_player.live_buffers[key].diagnostics()
  data.playback.live_buffers=live
  data.playback.note="Audio submission and generator consumption are estimates of output timing, not microphone measurements of audible speech."
  var character:=str(game.faculty.natural_voice.current.get("id",""))
  if not character.is_empty():
   var person: Dictionary=preload("res://scripts/campus/academics/class_character_profile.gd").teacher(character) if preload("res://scripts/campus/academics/faculty_roster.gd").has(character) else preload("res://scripts/campus/academics/classroom_students.gd").profile_for(character)
   if not person.is_empty():
    data.voice=preload("res://scripts/campus/academics/teacher_voice_profiles.gd").identity(person)
    data.emotion=game.faculty.character_mind.context(person,Time.get_ticks_msec())
 var contents:=JSON.stringify(preload("res://scripts/campus/academics/classroom_debug_log.gd").safe(data),"  ")
 if readout.text==contents:return
 var vertical:=readout.scroll_vertical
 var horizontal:=readout.scroll_horizontal
 var line:=readout.get_caret_line()
 var column:=readout.get_caret_column()
 readout.text=contents
 readout.set_caret_line(mini(line,readout.get_line_count()-1))
 readout.set_caret_column(column)
 readout.scroll_vertical=vertical;readout.scroll_horizontal=horizontal
 copy_button.text="Copy report"
