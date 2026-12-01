extends Window
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const TABS:=["Overview","Curriculum","Segments","History","Teacher","Students","Whiteboard","Animation","AI","Audio","Microphone / STT","Performance","Validation","Runtime","Assessment"]
var session_picker: OptionButton
var search_box: LineEdit
var events_filter: OptionButton
var segment_filter: OptionButton
var selected_segment:=-1
var tab_view: TabContainer
var views: Dictionary={}
var board_preview: TextureRect
var frame_graph: Control
var sample_player: AudioStreamPlayer
var status_label: Label
var close_button: Button
var selected_id:=""
var refreshing:=false
var raw_json:=false
var summaries: Dictionary={}
signal capture_requested

func build() -> void:
	title="Classroom debug inspector (host)"
	size=Vector2i(1100,740)
	min_size=Vector2i(550,380)
	unresizable=false
	# A modal child owns its input even when the offline game is paused.
	process_mode=Node.PROCESS_MODE_ALWAYS
	transient=true
	exclusive=true
	var shell:=VBoxContainer.new()
	add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,10)
	# Keep the exit control separate from filters so it cannot be pushed offscreen.
	var header:=HBoxContainer.new();shell.add_child(header)
	close_button=Button.new();close_button.text="Close [Esc / F8]";header.add_child(close_button)
	close_button.custom_minimum_size.y=36
	close_button.pressed.connect(func():close_requested.emit())
	var heading:=Label.new();heading.text="Classroom diagnostics";header.add_child(heading)
	var bar:=HFlowContainer.new()
	shell.add_child(bar)
	session_picker=OptionButton.new();session_picker.custom_minimum_size.x=180;session_picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bar.add_child(session_picker)
	session_picker.item_selected.connect(func(index: int):sample_player.stop();selected_id=str(session_picker.get_item_metadata(index));selected_segment=-1;refresh())
	search_box=LineEdit.new();search_box.placeholder_text="Filter text, ID, segment or subsystem";search_box.custom_minimum_size.x=180;search_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bar.add_child(search_box)
	search_box.text_changed.connect(func(_value: String):refresh())
	events_filter=OptionButton.new();bar.add_child(events_filter)
	for name in ["All events","AI","Board","Speech","State","Warnings/errors","Performance","STT","Animation"]:events_filter.add_item(name)
	events_filter.item_selected.connect(func(_index: int):refresh())
	segment_filter=OptionButton.new();bar.add_child(segment_filter)
	segment_filter.add_item("All segments",-1)
	segment_filter.item_selected.connect(func(index: int):selected_segment=segment_filter.get_item_id(index) if index>0 else -1;refresh())
	var raw:=CheckButton.new();raw.text="Raw JSON";bar.add_child(raw)
	raw.toggled.connect(func(enabled: bool):raw_json=enabled;refresh())
	var copy:=Button.new();copy.text="Copy selection / tab";bar.add_child(copy)
	copy.pressed.connect(func():
		var current: String=TABS[tab_view.current_tab]
		var view: TextEdit=views[current] if raw_json else summaries[current]
		DisplayServer.clipboard_set(view.get_selected_text() if view.has_selection() else view.text))
	var export:=Button.new();export.text="Export JSON + report";bar.add_child(export)
	export.pressed.connect(func():
		capture_requested.emit()
		var result:=Log.export_session(selected_id)
		status_label.text="Saved to "+str(result.path) if result.ok else str(result.error))
	var actions:=HFlowContainer.new();shell.add_child(actions)
	var summary:=Button.new();summary.text="Copy summary";actions.add_child(summary)
	summary.pressed.connect(func():
		capture_requested.emit()
		var snap: Dictionary=Log.sessions.get(selected_id,{}).get("snapshot",{})
		DisplayServer.clipboard_set(JSON.stringify({"overview":snap.get("Overview",{}),"performance":snap.get("Performance",{}).get("current",{}),"validation":snap.get("Validation",{})},"\t"))
		status_label.text="Diagnostic summary copied.")
	var mark:=Button.new();mark.text="Mark problem";actions.add_child(mark)
	mark.pressed.connect(func():Log.mark_problem(selected_id);status_label.text="Problem marked. Export marked window after reproducing.";refresh(false))
	var detail:=Button.new();detail.text="Toggle detailed recording";actions.add_child(detail)
	detail.pressed.connect(func():
		if not Log.sessions.has(selected_id):return
		var enabled:=not bool(Log.sessions[selected_id].get("detailed_recording",false))
		Log.set_detailed(selected_id,enabled)
		status_label.text="Detailed recording "+("enabled" if enabled else "disabled"))
	var clear:=Button.new();clear.text="Clear events";actions.add_child(clear)
	clear.pressed.connect(func():Log.clear_history(selected_id);refresh();status_label.text="Event history cleared.")
	var sample:=Button.new();sample.text="Toggle local mic sample";actions.add_child(sample)
	sample.pressed.connect(func():
		if not Log.sessions.has(selected_id):return
		var enabled:=Log.audio_session!=selected_id
		Log.set_audio_capture(selected_id,enabled)
		if not enabled:sample_player.stop()
		status_label.text="Local microphone sample armed; only the next submitted host recording is kept in memory. Reports omit audio." if enabled else "Local recording discarded.")
	var playback:=Button.new();playback.text="Play local sample";actions.add_child(playback)
	playback.pressed.connect(func():
		var stream:=Log.local_audio_stream(selected_id)
		if stream==null:status_label.text="No opted-in local recording.";return
		sample_player.stream=stream;sample_player.play()
		status_label.text="Playing the captured local microphone sample.")
	var wav_export:=Button.new();wav_export.text="Export private WAV";actions.add_child(wav_export)
	wav_export.pressed.connect(func():
		var result:=Log.export_local_audio(selected_id)
		status_label.text="Saved private audio to "+str(result.path) if result.ok else str(result.error))
	sample_player=AudioStreamPlayer.new();add_child(sample_player)
	var scope_picker:=OptionButton.new();actions.add_child(scope_picker)
	for scope in ["performance","stt","curriculum","whiteboard","marked","replay"]:scope_picker.add_item(scope.capitalize());scope_picker.set_item_metadata(scope_picker.item_count-1,scope)
	var focused:=Button.new();focused.text="Export focused";actions.add_child(focused)
	focused.pressed.connect(func():
		capture_requested.emit()
		var result:=Log.export_session(selected_id,str(scope_picker.get_selected_metadata()))
		status_label.text="Saved to "+str(result.path) if result.ok else str(result.error))
	tab_view=TabContainer.new();tab_view.size_flags_vertical=Control.SIZE_EXPAND_FILL;shell.add_child(tab_view)
	for name in TABS:
		var page:=VBoxContainer.new();page.name=name;tab_view.add_child(page)
		if name=="Whiteboard":
			board_preview=TextureRect.new();board_preview.custom_minimum_size=Vector2(0,190);board_preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;board_preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;page.add_child(board_preview)
		if name=="Performance":
			var legend:=Label.new();legend.text="Frame intervals (higher = slower). Reference lines: 16.67, 33.33, 50 ms.";page.add_child(legend)
			frame_graph=preload("res://scripts/campus/academics/classroom_frame_graph.gd").new();frame_graph.custom_minimum_size.y=140;page.add_child(frame_graph)
		var summary_view:=TextEdit.new();summary_view.editable=false;summary_view.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY;summary_view.size_flags_vertical=Control.SIZE_EXPAND_FILL;page.add_child(summary_view);summaries[name]=summary_view
		var content:=TextEdit.new();content.editable=false;content.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY;content.size_flags_vertical=Control.SIZE_EXPAND_FILL;page.add_child(content);views[name]=content
	tab_view.tab_changed.connect(func(_tab: int):refresh(false))
	status_label=Label.new();status_label.text="Host-only diagnostics; oldest events may be dropped at retention limit.";status_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;shell.add_child(status_label)
	close_requested.connect(func():sample_player.stop();hide())
	window_input.connect(func(event: InputEvent):handle_dismiss_event(event))
	hide()

## Embedded and native windows receive their own focused keyboard events.
## The main viewport also calls this when a platform routes input to it.
func handle_dismiss_event(event: InputEvent) -> bool:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:return false
	var escape: bool=event.keycode==KEY_ESCAPE or event.physical_keycode==KEY_ESCAPE
	var shortcut: bool=(event.keycode==KEY_F8 or event.physical_keycode==KEY_F8) and not event.ctrl_pressed
	if not escape and not shortcut:return false
	set_input_as_handled()
	close_requested.emit()
	return true

func _matches_event(event: Dictionary) -> bool:
	var category:=events_filter.selected
	var name:=str(event.type).to_lower()
	if category==1:return "ai" in name or "curriculum" in name
	if category==2:return "board" in name or "visual" in name
	if category==3:return "speech" in name or "dialogue" in name
	if category==4:return "transition" in name or "interrupt" in name
	if category==5:
		var text:=JSON.stringify(event).to_lower()
		return "error" in text or "fail" in text or "reject" in text or "cancel" in text or "fallback" in text
	if category==6:return "spike" in name or "sample" in name or "problem_marked"==name
	if category==7:return "transcri" in name or "microphone" in name or "voice" in name
	if category==8:return "gesture" in name or "animation" in name
	return true

func _filtered(value: Variant) -> String:
	var body:=JSON.stringify(value,"\t")
	var query:=search_box.text.strip_edges().to_lower()
	if query.is_empty():return body
	var hits: Array[String]=[]
	for line in body.split("\n"):
		if query in line.to_lower():hits.append(line)
	return "\n".join(hits) if not hits.is_empty() else "No matches."

## Compact, readable summaries are separate from the exact raw JSON controls.
## Keep detailed fields available through Raw JSON and the exported report.
func _summary(value: Variant,depth:=0) -> String:
	if depth>3:return "…"
	var lines: Array[String]=[]
	if value is Dictionary:
		for key in value:
			var child: Variant=value[key]
			if child is Dictionary or child is Array:
				lines.append("  ".repeat(depth)+str(key).replace("_"," ").capitalize()+" ("+str(child.size())+")")
				if depth<3:lines.append(_summary(child,depth+1))
			else:lines.append("  ".repeat(depth)+str(key).replace("_"," ").capitalize()+": "+str(child).left(500))
	elif value is Array:
		for index in mini(value.size(),40):
			var child: Variant=value[index]
			if child is Dictionary or child is Array:lines.append(_summary(child,depth+1))
			else:lines.append("  ".repeat(depth)+"• "+str(child).left(400))
		if value.size()>40:lines.append("  ".repeat(depth)+"… "+str(value.size()-40)+" more entries; see Raw JSON.")
	else:return str(value).left(500)
	return "\n".join(lines).left(18000)

func refresh(all_tabs:=true) -> void:
	if not is_node_ready() or not is_instance_valid(session_picker) or refreshing:return
	refreshing=true
	if selected_id.is_empty() or not Log.sessions.has(selected_id):
		selected_id=Log.order.back() if not Log.order.is_empty() else ""
	session_picker.clear()
	for id in Log.order:
		var session: Dictionary=Log.sessions[id]
		var overview: Dictionary=session.snapshot.get("Overview",{})
		session_picker.add_item("%s · %s · %s"%[overview.get("course","Class"),overview.get("room",""),"live" if session.active else "ended"])
		session_picker.set_item_metadata(session_picker.item_count-1,id)
		if id==selected_id:session_picker.select(session_picker.item_count-1)
	var selected: Dictionary=Log.sessions.get(selected_id,{})
	var planned: Array=selected.get("snapshot",{}).get("Curriculum",{}).get("stages",[])
	if selected_segment>=planned.size():selected_segment=-1
	segment_filter.clear();segment_filter.add_item("All segments")
	for index in planned.size():segment_filter.add_item("Segment "+str(index+1),index)
	segment_filter.select(selected_segment+1)
	for section in TABS:
		if not all_tabs and section!=TABS[tab_view.current_tab]:continue
		var value: Variant=selected.get("snapshot",{}).get(section,{})
		if section in ["History","AI","Validation"]:
			var events: Array=[]
			for event: Dictionary in selected.get("events",[]):
				if not _matches_event(event):continue
				if selected_segment>=0 and int(event.get("data",{}).get("segment",-1))!=selected_segment:continue
				if section=="AI" and not ("ai" in str(event.type) or "curriculum" in str(event.type)):continue
				if section=="Validation" and not ("validation" in str(event.type) or "curriculum" in str(event.type) or "board" in str(event.type)):continue
				if not search_box.text.is_empty() and search_box.text.to_lower() not in JSON.stringify(event).to_lower():continue
				events.append(event)
			value={"snapshot":value,"dropped_events":selected.get("dropped_events",0),"events":events}
		if section=="Performance" and is_instance_valid(frame_graph):frame_graph.set_samples(value.get("recent_frame_ms",[]) if value is Dictionary else [])
		var next:=_filtered(value) if section not in ["History","AI","Validation"] else JSON.stringify(value,"\t")
		var view: TextEdit=views[section]
		view.visible=raw_json
		var readable: TextEdit=summaries[section]
		readable.visible=not raw_json
		if not raw_json and section==TABS[tab_view.current_tab]:readable.text=_summary(value)
		if view.text!=next:
			var offset:=view.scroll_vertical
			view.text=next
			view.scroll_vertical=offset
	refreshing=false
