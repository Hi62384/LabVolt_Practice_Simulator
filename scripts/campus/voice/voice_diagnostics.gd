extends Window
## A stable, local diagnostic snapshot. Live updates are opt-in and never
## replace the text while the user is selecting or navigating it.
var game: Node
var readout: TextEdit
var live: CheckButton
var status: Label
var clock:=0.0

func configure(owner: Node) -> void:
 game=owner;title="Voice diagnostics";size=Vector2i(900,680);min_size=Vector2i(560,400)
 process_mode=Node.PROCESS_MODE_ALWAYS
 var shell:=VBoxContainer.new()
 add_child(shell)
 shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 shell.add_theme_constant_override("separation",8)
 var bar:=HBoxContainer.new();shell.add_child(bar)
 var refresh:=Button.new();refresh.text="Refresh snapshot";bar.add_child(refresh)
 refresh.pressed.connect(func():_refresh();status.text="Snapshot refreshed.")
 var copy:=Button.new();copy.text="Copy report";bar.add_child(copy)
 copy.pressed.connect(func():DisplayServer.clipboard_set(readout.text);status.text="Copied the entire displayed report.")
 var save:=Button.new();save.text="Save JSON";bar.add_child(save)
 save.pressed.connect(_save_report)
 live=CheckButton.new();live.text="Live refresh";bar.add_child(live)
 status=Label.new();status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 status.text="Snapshot frozen. Copy or save it after reproducing a problem. Refresh manually, or enable live refresh."
 shell.add_child(status)
 readout=TextEdit.new();readout.editable=false;readout.selecting_enabled=true
 readout.size_flags_vertical=Control.SIZE_EXPAND_FILL
 shell.add_child(readout)
 close_requested.connect(queue_free)
 popup_centered();_refresh()

func _process(delta: float) -> void:
 if not is_instance_valid(live) or not live.button_pressed or not is_instance_valid(readout):return
 if readout.has_focus() or readout.has_selection():return
 clock+=delta
 if clock>=.5:clock=0.0;_refresh()

func _set_snapshot(value: String) -> void:
 if value==readout.text:return
 var vertical:=readout.scroll_vertical
 var horizontal:=readout.scroll_horizontal
 var line:=readout.get_caret_line()
 var column:=readout.get_caret_column()
 readout.text=value
 line=clampi(line,0,readout.get_line_count()-1)
 readout.set_caret_line(line,false)
 readout.set_caret_column(mini(column,readout.get_line(line).length()),false)
 readout.scroll_vertical=vertical
 readout.scroll_horizontal=horizontal

func _save_report() -> void:
 var folder:=ProjectSettings.globalize_path("user://voice_diagnostics")
 var error:=DirAccess.make_dir_recursive_absolute(folder)
 if error!=OK:
  status.text="Could not create the report folder: "+error_string(error);return
 var stamp:=Time.get_datetime_string_from_system().replace(":","-")
 var path:=folder.path_join("voice-"+stamp+"-"+Crypto.new().generate_random_bytes(4).hex_encode()+".json")
 var file:=FileAccess.open(path,FileAccess.WRITE)
 if file==null:
  status.text="Could not save the report: "+error_string(FileAccess.get_open_error());return
 file.store_string(readout.text);file.flush()
 error=file.get_error();file.close()
 if error!=OK:status.text="Could not save the report: "+error_string(error);return
 status.text="Saved report: "+path
 DisplayServer.clipboard_set(path)

static func redact_report(value: String) -> String:
 # Never copy an accidentally echoed OpenAI API credential into a report.
 return RegEx.create_from_string("sk-[A-Za-z0-9_-]{12,}").sub(value,"[redacted API key]",true)

func _refresh() -> void:
 if not is_instance_valid(game) or not is_instance_valid(readout):return
 var microphone:=get_tree().root.get_node_or_null("MicrophoneCapture")
 var local_engine=preload("res://scripts/campus/academics/kokoro_speech_provider.gd")
 var data:={"captured_at":Time.get_datetime_string_from_system(),"microphone":microphone.diagnostic if is_instance_valid(microphone) else {"active":false},"device":AudioServer.input_device,"output":AudioServer.output_device,
  "echo_management":"The game does not provide acoustic echo cancellation. Speaker protection gates open-mic NPC recognition during playback; headphones or push-to-talk allow interruption.",
  "configured_cloud_model":game.host_openai.tts_model,"recognition_model":game.host_openai.stt_model,
  "local_voice_preferences":local_engine.preferences(),"local_assets_available":local_engine.assets_available(),
  "cloud_speech_enabled":game.host_openai.tts_enabled,"cloud_configured":game.host_openai.configured(),
  "lifecycle":preload("res://scripts/campus/ai/openai_models.gd").lifecycle(game.host_openai.tts_model)}
 if game.host_openai.has_method("request_diagnostics"):data.ai_requests=game.host_openai.request_diagnostics()
 if is_instance_valid(game.faculty):
  var faculty: Node=game.faculty
  if is_instance_valid(faculty.natural_voice):
   data.conversation=faculty.natural_voice.diagnostic
   data.recent_conversation_stages=faculty.natural_voice.recent_stages.duplicate(true)
  if is_instance_valid(faculty.speech_synth):data.synthesis=faculty.speech_synth.diagnostics()
  if is_instance_valid(faculty.speech_player):
   var player: Node=faculty.speech_player
   data.playback={"speech_enabled":player.speech_enabled,"subtitles_enabled":player.subtitles_enabled,"channels":player.active.keys(),"queued":player.queued.keys(),"suspended":player.suspended.keys(),"pending_network":faculty.pending_voice.size(),"recent_streams":player.recent_streaming_diagnostics,"recent_outcomes":player.recent_outcomes.duplicate(true)}
   var pending: Array=[]
   for channel in player.awaiting:
    for item: Dictionary in player.awaiting[channel].items.values():
     pending.append({"channel":channel,"serial":item.serial,"age_ms":maxi(0,player._playback_clock_ms()-int(item.accepted)),"expect_audio":item.expect_audio,"audio_failed":item.get("audio_failed",false)})
   data.playback.pending=pending
   var live_buffers: Dictionary={}
   for key in player.live_buffers:live_buffers[key]=player.live_buffers[key].diagnostics()
   data.playback.live_buffers=live_buffers
   data.playback.note="Audio submission and generator consumption are estimates of output timing, not microphone measurements of audible speech."
  if is_instance_valid(faculty.natural_voice):
   var character:=str(faculty.natural_voice.current.get("id",""))
   if not character.is_empty():
    var person: Dictionary=preload("res://scripts/campus/academics/class_character_profile.gd").teacher(character) if preload("res://scripts/campus/academics/faculty_roster.gd").has(character) else preload("res://scripts/campus/academics/classroom_students.gd").profile_for(character)
    if not person.is_empty():
     data.voice=preload("res://scripts/campus/academics/teacher_voice_profiles.gd").identity(person)
     data.emotion=faculty.character_mind.context(person,Time.get_ticks_msec())
 _set_snapshot(redact_report(JSON.stringify(data,"  ")))
