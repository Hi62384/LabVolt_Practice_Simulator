extends Window
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const TABS:=["Overview","Curriculum","Segments","Conversation Timeline","History","Teacher","Students","Whiteboard","Animation","AI","Audio","Microphone / STT","Performance","Validation","Runtime","Assessment"]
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
var retry_button: Button
var cancel_preparation_button: Button
var selected_id:=""
var refreshing:=false
var raw_json:=false
var summaries: Dictionary={}
const PAGE_SIZE:=40
const RAW_CHAR_LIMIT:=64000
var page_index:=0
var page_label: Label
var previous_page: Button
var next_page: Button
var pages: Dictionary={}
var last_picker_signature:=""
var last_segment_signature:=""
var rendered_signature:=""
var rendered_section:=""
var rendered_value: Variant={}
var view_statistics:={"refreshes":0,"raw_serializations":0,"rendered_sections":0}
var export_thread: Thread
var export_result: Dictionary={}
signal section_requested
signal capture_requested
signal recovery_requested(id: String,action: String)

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
	session_picker.item_selected.connect(func(index: int):sample_player.stop();selected_id=str(session_picker.get_item_metadata(index));selected_segment=-1;page_index=0;rendered_signature="";section_requested.emit();refresh())
	search_box=LineEdit.new();search_box.placeholder_text="Filter text, ID, segment or subsystem";search_box.custom_minimum_size.x=180;search_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bar.add_child(search_box)
	search_box.text_changed.connect(func(_value: String):page_index=0;rendered_signature="";refresh())
	events_filter=OptionButton.new();bar.add_child(events_filter)
	for name in ["All events","AI","Board","Speech","State","Warnings/errors","Performance","STT","Animation"]:events_filter.add_item(name)
	events_filter.item_selected.connect(func(_index: int):page_index=0;rendered_signature="";refresh())
	segment_filter=OptionButton.new();bar.add_child(segment_filter)
	segment_filter.add_item("All segments",-1)
	segment_filter.item_selected.connect(func(index: int):selected_segment=segment_filter.get_item_id(index) if index>0 else -1;page_index=0;rendered_signature="";refresh())
	var raw:=CheckButton.new();raw.text="Raw JSON";bar.add_child(raw)
	raw.toggled.connect(func(enabled: bool):set_raw_json(enabled))
	var copy:=Button.new();copy.text="Copy selection / tab";bar.add_child(copy)
	copy.pressed.connect(func():
		var current: String=TABS[tab_view.current_tab]
		if views.has(current):
			var view: TextEdit=views[current]
			DisplayServer.clipboard_set(view.get_selected_text() if view.has_selection() else view.text)
		else:DisplayServer.clipboard_set(_summary(rendered_value)))
	var export:=Button.new();export.text="Export JSON + report";bar.add_child(export)
	export.pressed.connect(func():_start_export("full"))
	var actions:=HFlowContainer.new();shell.add_child(actions)
	retry_button=Button.new();retry_button.text="Retry preparation";actions.add_child(retry_button)
	retry_button.hide()
	retry_button.pressed.connect(func():recovery_requested.emit(selected_id,"retry"))
	cancel_preparation_button=Button.new();cancel_preparation_button.text="Cancel unstarted class";actions.add_child(cancel_preparation_button)
	cancel_preparation_button.hide()
	var cancel_dialog:=ConfirmationDialog.new();cancel_dialog.dialog_text="Cancel this unstarted class? Prepared material for this class will be discarded.";add_child(cancel_dialog)
	cancel_preparation_button.pressed.connect(func():
		cancel_dialog.set_meta("class_id",selected_id)
		cancel_dialog.popup_centered())
	cancel_dialog.confirmed.connect(func():recovery_requested.emit(str(cancel_dialog.get_meta("class_id","")),"cancel"))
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
	var clear:=Button.new();clear.text="Clear session events";actions.add_child(clear)
	clear.pressed.connect(func():
		if export_thread!=null:status_label.text="Finish the current export before clearing its source.";return
		Log.clear_history(selected_id);rendered_signature="";refresh()
		status_label.text="Session history cleared; ongoing events are recorded internally.")
	var open_reports:=Button.new();open_reports.text="Open reports folder";actions.add_child(open_reports)
	open_reports.pressed.connect(func():
		var folder:=ProjectSettings.globalize_path(Log.REPORT_FOLDER)
		var error:=DirAccess.make_dir_recursive_absolute(folder)
		if error==OK:error=OS.shell_open(folder)
		if error!=OK:status_label.text="Could not open reports folder: "+error_string(error))
	var delete_reports:=Button.new();delete_reports.text="Delete exported reports…";actions.add_child(delete_reports)
	var delete_dialog:=ConfirmationDialog.new();delete_dialog.dialog_text="Delete all exported classroom diagnostic TXT, JSON and JSONL reports, including old timeline files in this folder? New internal recordings and other files will not be deleted.";add_child(delete_dialog)
	delete_reports.pressed.connect(func():
		if export_thread!=null:status_label.text="Finish the current export before deleting reports.";return
		delete_dialog.popup_centered())
	delete_dialog.confirmed.connect(func():
		if export_thread!=null:status_label.text="Finish the current export before deleting reports.";return
		var result:=Log.clear_exported_reports()
		status_label.text="Removed %d report files; %d could not be deleted."%[int(result.removed),int(result.failed)] if str(result.error).is_empty() else str(result.error))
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
	for scope in ["performance","stt","curriculum","whiteboard","marked","replay","conversation"]:scope_picker.add_item(scope.capitalize());scope_picker.set_item_metadata(scope_picker.item_count-1,scope)
	var focused:=Button.new();focused.text="Export focused";actions.add_child(focused)
	focused.pressed.connect(func():_start_export(str(scope_picker.get_selected_metadata())))
	var pagination:=HBoxContainer.new();shell.add_child(pagination)
	previous_page=Button.new();previous_page.text="Previous page";pagination.add_child(previous_page)
	previous_page.pressed.connect(func():page_index=maxi(0,page_index-1);rendered_signature="";refresh(false))
	page_label=Label.new();page_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;pagination.add_child(page_label)
	next_page=Button.new();next_page.text="Next page";pagination.add_child(next_page)
	next_page.pressed.connect(func():page_index+=1;rendered_signature="";refresh(false))
	tab_view=TabContainer.new();tab_view.size_flags_vertical=Control.SIZE_EXPAND_FILL;shell.add_child(tab_view)
	for name in TABS:
		var page:=VBoxContainer.new();page.name=name;tab_view.add_child(page);pages[name]=page
		if name=="Whiteboard":
			board_preview=TextureRect.new();board_preview.custom_minimum_size=Vector2(0,190);board_preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;board_preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;page.add_child(board_preview)
		if name=="Performance":
			var legend:=Label.new();legend.text="Frame intervals (higher = slower). Reference lines: 16.67, 33.33, 50 ms.";page.add_child(legend)
			frame_graph=preload("res://scripts/campus/academics/classroom_frame_graph.gd").new();frame_graph.custom_minimum_size.y=140;page.add_child(frame_graph)
	# One view is created for the visible section. Hidden raw JSON editors are
	# neither allocated nor populated. Their text buffers are released on exit.
	tab_view.tab_changed.connect(func(_tab: int):page_index=0;rendered_signature="";section_requested.emit();refresh(false))
	status_label=Label.new();status_label.text="Host-only diagnostics. The inspector shows recent events; full exports read the recorded class history.";status_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;shell.add_child(status_label)
	close_requested.connect(func():sample_player.stop();_release_views();hide())
	visibility_changed.connect(func():
		if not visible:sample_player.stop();_release_views())
	window_input.connect(func(event: InputEvent):handle_dismiss_event(event))
	set_process(false)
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
	if category==3:return "speech" in name or "dialogue" in name or name.begins_with("utterance_")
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

func set_raw_json(enabled: bool) -> void:
	raw_json=enabled
	rendered_signature=""
	section_requested.emit()
	refresh(false)

func _release_views() -> void:
	for collection: Dictionary in [views,summaries]:
		for control in collection.values():
			if is_instance_valid(control):
				control.get_parent().remove_child(control)
				control.queue_free()
		collection.clear()
	rendered_signature=""
	rendered_section=""
	rendered_value={}
	if is_instance_valid(board_preview):board_preview.texture=null

func _tree_row(tree: Tree,parent: TreeItem,key: String,value: Variant,depth:=0) -> void:
	var row:=tree.create_item(parent)
	row.set_text(0,key.replace("_"," ").capitalize())
	if value is Dictionary or value is Array:
		row.set_text(1,str(value.size())+" entries")
		row.set_metadata(0,{"value":value,"depth":depth,"loaded":false})
		row.collapsed=depth>0
		if depth>=6 or value.is_empty():return
		if depth==0:_expand_tree_row(tree,row)
		else:
			# A collapsed curriculum can contain thousands of authored facts. A
			# single placeholder keeps its expander without allocating all of its
			# invisible descendants and shaped text until the user opens it.
			var placeholder:=tree.create_item(row)
			placeholder.set_text(0,"Expand to inspect")
	else:row.set_text(1,str(value).left(1600))

func _expand_tree_row(tree: Tree,row: TreeItem) -> void:
	var data: Variant=row.get_metadata(0)
	if not data is Dictionary or data.get("loaded",false) or int(data.get("depth",0))>=6:return
	data.loaded=true
	row.set_metadata(0,data)
	for child in row.get_children():child.free()
	var value: Variant=data.value
	var depth:=int(data.depth)+1
	if value is Dictionary:
		for child in value:_tree_row(tree,row,str(child),value[child],depth)
	elif value is Array:
		for i in mini(value.size(),PAGE_SIZE):
			var item: Variant=value[i]
			var label: String=str(item.get("title",item.get("id",item.get("name",i+1)))) if item is Dictionary else str(i+1)
			_tree_row(tree,row,label,item,depth)
		if value.size()>PAGE_SIZE:_tree_row(tree,row,"More",str(value.size()-PAGE_SIZE)+" entries; use page controls or export",depth)

func _paginated(value: Variant,depth:=0) -> Variant:
	if depth>8:return "Expand this material in the exported report."
	if value is Array:
		var result: Array=[]
		var start:=page_index*PAGE_SIZE if value.size()>PAGE_SIZE else 0
		for entry in value.slice(start,start+PAGE_SIZE):result.append(_paginated(entry,depth+1))
		return result
	if value is Dictionary:
		var result: Dictionary={}
		for key in value:result[key]=_paginated(value[key],depth+1)
		return result
	return value

func _largest_array(value: Variant,depth:=0) -> int:
	if depth>7:return 0
	var count:=0
	if value is Array:
		count=value.size()
		for child in value.slice(0,PAGE_SIZE):count=maxi(count,_largest_array(child,depth+1))
	elif value is Dictionary:
		for child in value.values():count=maxi(count,_largest_array(child,depth+1))
	return count

func _event_value(selected: Dictionary,section: String,value: Variant) -> Dictionary:
	if section=="Conversation Timeline":
		var matcher:=Callable()
		var search:=search_box.text.strip_edges().to_lower()
		if events_filter.selected!=0 or selected_segment>=0 or not search.is_empty():
			matcher=func(event: Dictionary):return _matches_event(event) and (selected_segment<0 or int(event.get("data",{}).get("segment",-1))==selected_segment) and (search.is_empty() or _contains(event,search))
		var page:=Log.timeline_page(selected,page_index,PAGE_SIZE,matcher)
		page_index=int(page.page)-1
		page.snapshot={}
		return page
	var matches: Array=[]
	var query:=search_box.text.strip_edges().to_lower()
	for event: Dictionary in selected.get("events",[]):
		if not _matches_event(event):continue
		if selected_segment>=0 and int(event.get("data",{}).get("segment",-1))!=selected_segment:continue
		if section=="AI" and not ("ai" in str(event.type) or "curriculum" in str(event.type) or "segment_plan" in str(event.type)):continue
		if section=="Validation" and not ("validation" in str(event.type) or "curriculum" in str(event.type) or "board" in str(event.type) or "segment_plan" in str(event.type)):continue
		if not query.is_empty() and not _contains(event,query):continue
		matches.append(event)
	# Most recent page first, while preserving chronological order within a page.
	var total:=matches.size()
	page_index=clampi(page_index,0,maxi(0,ceili(float(total)/PAGE_SIZE)-1))
	var end:=maxi(0,total-page_index*PAGE_SIZE)
	return {"snapshot":_paginated(value),"dropped_events":selected.get("dropped_events",0),"matching_events":total,"page":page_index+1,"events":matches.slice(maxi(0,end-PAGE_SIZE),end)}

func _contains(value: Variant,query: String) -> bool:
	if value is Dictionary:
		for key in value:
			if query in str(key).to_lower() or _contains(value[key],query):return true
	elif value is Array:
		for child in value:
			if _contains(child,query):return true
	else:return query in str(value).to_lower()
	return false

func refresh(_all_tabs:=true) -> void:
	if not is_node_ready() or not is_instance_valid(session_picker) or refreshing:return
	refreshing=true
	view_statistics.refreshes+=1
	if selected_id.is_empty() or not Log.sessions.has(selected_id):selected_id=Log.preferred_session()
	var picker_signature:=str(Log.order)+":"+selected_id
	for id in Log.order:picker_signature+=str(Log.sessions[id].active)
	if picker_signature!=last_picker_signature:
		last_picker_signature=picker_signature
		session_picker.clear()
		for id in Log.order:
			var session: Dictionary=Log.sessions[id]
			var overview: Dictionary=session.snapshot.get("Overview",{})
			session_picker.add_item("%s · %s · %s"%[overview.get("course","Class"),overview.get("room",""),"campus archive" if session.get("conversation_session",false) else "live" if session.active else "ended"])
			session_picker.set_item_metadata(session_picker.item_count-1,id)
			if id==selected_id:session_picker.select(session_picker.item_count-1)
	var selected: Dictionary=Log.sessions.get(selected_id,{})
	var overview: Dictionary=selected.get("snapshot",{}).get("Overview",{})
	retry_button.visible=selected.get("active",false) and overview.get("preparation_failed",false)
	cancel_preparation_button.visible=selected.get("active",false) and overview.get("can_cancel_preparation",false)
	var planned: Array=selected.get("snapshot",{}).get("Curriculum",{}).get("stages",[])
	if selected_segment>=planned.size():selected_segment=-1
	var segment_signature:=selected_id+":"+str(planned.size())+":"+str(selected_segment)
	if segment_signature!=last_segment_signature:
		last_segment_signature=segment_signature
		segment_filter.clear();segment_filter.add_item("All segments")
		for index in planned.size():segment_filter.add_item("Segment "+str(index+1),index)
		segment_filter.select(selected_segment+1)
	var section: String=TABS[tab_view.current_tab]
	var revision: int=int(selected.get("section_revisions",{}).get(section,0))
	var signature:=str([selected_id,section,raw_json,revision,selected.get("next_sequence",0) if section in ["History","AI","Validation","Conversation Timeline"] else 0,page_index,selected_segment,events_filter.selected,search_box.text])
	if signature==rendered_signature:
		refreshing=false
		return
	var value: Variant=selected.get("snapshot",{}).get(section,{})
	if section in ["History","AI","Validation","Conversation Timeline"]:value=_event_value(selected,section,value)
	var count:=int(value.get("matching_events",0)) if section in ["History","AI","Validation","Conversation Timeline"] else _largest_array(value)
	var page_count:=maxi(1,ceili(float(count)/PAGE_SIZE))
	page_index=clampi(page_index,0,page_count-1)
	previous_page.disabled=page_index==0;next_page.disabled=page_index>=page_count-1
	page_label.text="Page %d / %d · %d entries · expand rows for details"%[page_index+1,page_count,count]
	if section=="Performance" and is_instance_valid(frame_graph):frame_graph.set_samples(value.get("recent_frame_ms",[]) if value is Dictionary else [])
	if section not in ["History","AI","Validation","Conversation Timeline"]:value=_paginated(value)
	if rendered_section!=section or (raw_json and views.is_empty()) or (not raw_json and summaries.is_empty()):_release_views()
	rendered_section=section;rendered_value=value
	if raw_json:
		if not views.has(section):
			var view:=TextEdit.new();view.editable=false;view.wrap_mode=TextEdit.LINE_WRAPPING_NONE;view.size_flags_vertical=Control.SIZE_EXPAND_FILL;pages[section].add_child(view);views[section]=view
		view_statistics.raw_serializations+=1
		var text:=JSON.stringify(value,"\t")
		if text.length()>RAW_CHAR_LIMIT and value is Dictionary and value.has("events") and value.has("snapshot"):
			var raw_page: Dictionary=value.duplicate(false)
			raw_page.snapshot={"summary":_summary(value.snapshot),"notice":"Open the matching section or export for complete snapshot details."}
			text=JSON.stringify(raw_page,"\t")
		if text.length()>RAW_CHAR_LIMIT:
			text=JSON.stringify({"notice":"This page is too large for an interactive raw editor. Full content is preserved by Export JSON + report.","page":page_index+1,"chars":text.length(),"summary":_summary(value)},"\t")
		var view: TextEdit=views[section]
		if view.text!=text:
			var offset:=view.scroll_vertical;view.text=text;view.scroll_vertical=offset
	else:
		if not summaries.has(section):
			var tree:=Tree.new();tree.columns=2;tree.column_titles_visible=true;tree.set_column_title(0,"Field / activity");tree.set_column_title(1,"Content / status");tree.set_column_expand_ratio(0,1);tree.set_column_expand_ratio(1,3);tree.hide_root=true;tree.size_flags_vertical=Control.SIZE_EXPAND_FILL;pages[section].add_child(tree);summaries[section]=tree
			tree.item_collapsed.connect(func(row: TreeItem):
				if not row.collapsed:_expand_tree_row(tree,row))
		var tree: Tree=summaries[section]
		var expanded: Dictionary={}
		_collect_expanded(tree.get_root(),expanded)
		tree.clear()
		var root:=tree.create_item()
		var query:=search_box.text.strip_edges().to_lower()
		if section=="Conversation Timeline":
			for event: Dictionary in value.get("events",[]):
				var data: Dictionary=event.get("data",{})
				var row:=tree.create_item(root)
				row.set_text(0,"#%d · %s"%[int(event.sequence),Time.get_time_string_from_unix_time(int(event.at))])
				var line:=str(data.get("dialogue",data.get("reply",data.get("question",event.type))))
				row.set_text(1,str(data.get("speaker",data.get("teacher","")))+": "+line.replace("\n"," "))
				row.set_tooltip_text(1,line)
				_tree_row(tree,row,"Details",event)
				row.collapsed=true
		elif value is Dictionary:
			for key in value:
				if query.is_empty() or _contains({key:value[key]},query):_tree_row(tree,root,str(key),value[key])
		else:_tree_row(tree,root,section,value)
		_restore_expanded(tree.get_root(),expanded)
	view_statistics.rendered_sections+=1
	rendered_signature=signature
	refreshing=false

func _collect_expanded(item: TreeItem,states: Dictionary,path: String="") -> void:
	if item==null:return
	path+="/"+item.get_text(0)
	states[path]=item.collapsed
	for child in item.get_children():_collect_expanded(child,states,path)

func _restore_expanded(item: TreeItem,states: Dictionary,path: String="") -> void:
	if item==null:return
	path+="/"+item.get_text(0)
	if states.has(path):item.collapsed=states[path]
	for child in item.get_children():_restore_expanded(child,states,path)

func _start_export(scope: String) -> void:
	if export_thread!=null:status_label.text="An export is already running.";return
	capture_requested.emit()
	var prepared:=Log.prepare_export(selected_id,scope,true)
	if not prepared.get("ok",false):status_label.text=str(prepared.get("error","Export failed."));return
	export_thread=Thread.new()
	var payload: Dictionary=prepared.session
	var folder:=ProjectSettings.globalize_path(Log.REPORT_FOLDER)
	var error:=export_thread.start(func():return Log.write_export(payload,folder))
	if error!=OK:export_thread=null;status_label.text=error_string(error);return
	status_label.text="Exporting diagnostics…"
	set_process(true)

func _process(_delta: float) -> void:
	if export_thread==null or export_thread.is_alive():return
	var result: Dictionary=export_thread.wait_to_finish();export_thread=null
	status_label.text="Saved to "+str(result.path) if result.get("ok",false) else str(result.get("error","Export failed."))
	set_process(false)

func _exit_tree() -> void:
	if export_thread!=null:export_thread.wait_to_finish();export_thread=null
