extends Window
var game: Node
var readout: TextEdit
var auto_refresh: CheckButton
var copy_button: Button
var status: Label
var clock:=0.0
func configure(owner: Node) -> void:
 game=owner;title="Voice diagnostics";size=Vector2i(900,680);min_size=Vector2i(560,400)
 process_mode=Node.PROCESS_MODE_ALWAYS
 var layout:=VBoxContainer.new();layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(layout)
 var controls:=HBoxContainer.new();layout.add_child(controls)
 copy_button=Button.new();copy_button.text="Copy report";copy_button.pressed.connect(_copy_report);controls.add_child(copy_button)
 var refresh:=Button.new();refresh.text="Refresh now";refresh.pressed.connect(func():_refresh(true));controls.add_child(refresh)
 var save:=Button.new();save.text="Save JSON";save.pressed.connect(_save_report);controls.add_child(save)
 auto_refresh=CheckButton.new();auto_refresh.text="Live refresh";auto_refresh.button_pressed=false;controls.add_child(auto_refresh)
 status=Label.new();status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;layout.add_child(status)
 status.text="Snapshot frozen. Refresh after reproducing an issue, then copy or save."
 readout=TextEdit.new();readout.editable=false;readout.size_flags_vertical=Control.SIZE_EXPAND_FILL;layout.add_child(readout)
 close_requested.connect(queue_free)
 popup_centered();_refresh(true)
func _process(delta: float) -> void:
 clock+=delta
 if clock>=.5:clock=0.0;_refresh()
func _copy_report() -> void:
 if readout==null:return
 auto_refresh.button_pressed=false
 DisplayServer.clipboard_set(readout.text)
 copy_button.text="Copied report"

func _save_report() -> void:
 if not is_instance_valid(readout):return
 auto_refresh.button_pressed=false
 var folder:=ProjectSettings.globalize_path("user://voice_diagnostics")
 var error:=DirAccess.make_dir_recursive_absolute(folder)
 if error!=OK:status.text="Could not create report folder: "+error_string(error);return
 var stamp:=Time.get_datetime_string_from_system().replace(":","-")
 var path:=folder.path_join("voice-"+stamp+"-"+Crypto.new().generate_random_bytes(4).hex_encode()+".json")
 var file:=FileAccess.open(path,FileAccess.WRITE)
 if file==null:status.text="Could not save report: "+error_string(FileAccess.get_open_error());return
 file.store_string(readout.text);file.flush()
 error=file.get_error();file.close()
 if error!=OK:status.text="Could not save report: "+error_string(error);return
 status.text="Saved report: "+path
 DisplayServer.clipboard_set(path)

static func redact_report(value: String) -> String:
 return RegEx.create_from_string("sk-[A-Za-z0-9_-]{12,}").sub(value,"[redacted API key]",true)

func _refresh(force: bool=false) -> void:
 if not is_instance_valid(game) or readout==null:return
 # Keep the inspected snapshot and text selection stable until the user
 # requests another refresh. Copy always captures exactly what is visible.
 if not force and (not auto_refresh.button_pressed or readout.has_selection() or readout.has_focus()):return
 var microphone:=get_tree().root.get_node_or_null("MicrophoneCapture")
 var local_engine=preload("res://scripts/campus/academics/kokoro_speech_provider.gd")
 var data:={"captured_at":Time.get_datetime_string_from_system(),"local_voice_preferences":local_engine.preferences(),"local_assets_available":local_engine.assets_available(),"cloud_speech_enabled":game.host_openai.tts_enabled,"cloud_configured":game.host_openai.configured(),"microphone":microphone.diagnostic if is_instance_valid(microphone) else {"active":false},"device":AudioServer.input_device,"output":AudioServer.output_device,
  "echo_management":"The game does not provide acoustic echo cancellation. Speaker protection gates open-mic NPC recognition during playback; headphones or push-to-talk allow interruption.",
  "speech_model":game.host_openai.tts_model,"recognition_model":game.host_openai.stt_model,
  "lifecycle":preload("res://scripts/campus/ai/openai_models.gd").lifecycle(game.host_openai.tts_model)}
 if game.host_openai.has_method("request_diagnostics"):data.ai_requests=game.host_openai.request_diagnostics()
 if is_instance_valid(game.faculty):
  data.conversation=game.faculty.natural_voice.diagnostic
  data.recent_conversation_stages=game.faculty.natural_voice.recent_stages.duplicate(true)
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
 _set_snapshot(redact_report(JSON.stringify(preload("res://scripts/campus/academics/classroom_debug_log.gd").safe(data),"  ")))

func _set_snapshot(contents: String) -> void:
 if readout.text==contents:return
 var vertical:=readout.scroll_vertical
 var horizontal:=readout.scroll_horizontal
 var line:=readout.get_caret_line()
 var column:=readout.get_caret_column()
 readout.text=contents
 line=clampi(line,0,readout.get_line_count()-1)
 readout.set_caret_line(line,false)
 readout.set_caret_column(mini(column,readout.get_line(line).length()),false)
 readout.scroll_vertical=vertical;readout.scroll_horizontal=horizontal
 copy_button.text="Copy report"
