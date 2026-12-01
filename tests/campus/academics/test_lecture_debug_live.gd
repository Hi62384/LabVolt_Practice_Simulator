extends SceneTree
## Real Main/class authorities and inspector controls. Deterministic local
## narration and drawing exercise diagnostics without contacting an AI provider.
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const Inspector=preload("res://scripts/campus/academics/classroom_debug_inspector.gd")
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const Legacy=preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")
var game: Node
var classes: Node
var school: Node
var faculty: Node
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:run.call_deferred()

func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:failures.append(message);printerr("LECTURE DEBUG LIVE FAIL: "+message)
	return value

func _publish() -> void:
	classes._publish();classes._update_views();game.school_world.refresh()

func _snapshot(id: String) -> Dictionary:
	return Log.sessions.get(id,{}).get("snapshot",{})

func _select(id: String) -> void:
	var inspector: Window=classes.debug_inspector
	for index in inspector.session_picker.item_count:
		if str(inspector.session_picker.get_item_metadata(index))!=id:continue
		inspector.session_picker.select(index)
		inspector.session_picker.item_selected.emit(index)
		return
	check(false,"The session picker retains "+id)

func _verify_tabs(id: String,state: Dictionary,presentation: Dictionary,room: String,phase: String) -> void:
	classes._capture_classroom_debug();_select(id)
	var inspector: Window=classes.debug_inspector
	var snapshot:=_snapshot(id)
	check(inspector.tab_view.get_tab_count()==12 and inspector.views.size()==12,"All twelve real inspector tabs exist")
	for index in Inspector.TABS.size():
		var section: String=Inspector.TABS[index]
		inspector.tab_view.current_tab=index
		var raw: Variant=JSON.parse_string(inspector.views[section].text)
		check(raw is Dictionary,section+": rendered tab contains structured session data")
		if not raw is Dictionary:continue
		var shown: Variant=raw.get("snapshot",{}) if section in ["History","AI","Validation"] else raw
		# JSON numbers are parsed as floats; normalize both sides through the
		# same serialization boundary before comparing the rendered document.
		var expected: Variant=JSON.parse_string(JSON.stringify(snapshot.get(section,{})))
		check(shown==expected,section+": actual control reflects the selected authority snapshot")
	var overview: Dictionary=snapshot.get("Overview",{})
	var curriculum: Dictionary=snapshot.get("Curriculum",{})
	var segments: Dictionary=snapshot.get("Segments",{})
	var index:=int(state.get("lecture_segment",0))
	var stages: Array=presentation.get("stages",[])
	var source: Dictionary=presentation.get("curriculum_source",{})
	var taught: Dictionary=state.get("lecture_taught_facts",{})
	check(overview.get("room")==room and overview.get("phase")==phase and overview.get("teacher")==state.get("teacher"),"Overview follows the real room, phase and teacher")
	check(overview.get("segment")==index and JSON.stringify(segments.get("current",{}))==JSON.stringify(Log.safe(stages[index])),"Current segment follows the authoritative curriculum index")
	check(JSON.stringify(segments.get("planned",[]))==JSON.stringify(Log.safe(stages)) and JSON.stringify(curriculum.get("stages",[]))==JSON.stringify(Log.safe(stages)),"Planned segments retain their source order")
	check(int(overview.get("coverage",{}).get("delivered",-1))==taught.size() and int(overview.get("coverage",{}).get("required",-1))==source.get("facts",[]).size(),"Coverage counts reflect recorded delivery, not the planned outline")
	var uncovered: Array=[]
	for fact: Dictionary in source.get("facts",[]):
		if not taught.has(fact.id):uncovered.append(fact.id)
	check(curriculum.get("uncovered",[])==uncovered and snapshot.get("Assessment",{}).get("uncovered_facts",[])==uncovered and snapshot.get("Validation",{}).get("uncovered",[])==uncovered,"Curriculum, assessment and validation agree on uncovered facts")
	check(JSON.stringify(snapshot.get("Assessment",{}).get("covered_facts",{}))==JSON.stringify(Log.safe(taught)),"Assessment shows the same delivered facts as the live lesson")
	check(snapshot.get("Teacher",{}).get("character",{}).get("id")==state.get("teacher"),"Teacher tab resolves the actual selected character")
	check(snapshot.get("AI",{}).get("model")==game.host_openai.model,"AI tab uses the host's configured model")
	check(snapshot.get("Whiteboard",{}).get("note",{})==Log.safe(state.get("lecture_board_note",{})),"Whiteboard tab uses the live board document")
	check(snapshot.get("Runtime",{}).get("lecture_segment",0)==index,"Runtime tab follows the same current segment")

func _room_class(room: String,course: String,kind: String) -> Dictionary:
	game.campus.request_room(room)
	game.player.global_position=game.campus.registry.vector(game.campus.registry.get_room(room).center)+Vector3(2,0,1)
	game.campus.set_viewer_position(game.player.global_position)
	if not check(classes._start(room,{"kind":kind,"course_id":course,"week":1,"difficulty":0}).is_empty(),"Actual room class starts in "+room):return {}
	if not check(classes._sign(1,room).is_empty(),"Actual attendance succeeds in "+room):return {}
	var state: Dictionary=classes.classes[room]
	state.phase="lesson";state.ai_teaching=false;state.deadline=classes._now()+600.;state.lecture_segment=0
	if not check(faculty._curriculum_ready(room,state,state.teaching,false),"Validated curriculum releases the real room stage"):return {}
	_publish();faculty._sync_lab_teachers();faculty._sync_lectures()
	return state

func _deliver_source_fact(room: String,state: Dictionary) -> void:
	var stage: Dictionary=classes._stage(state)
	var ids: Array=stage.get("required_fact_ids",[])
	if not check(not ids.is_empty() and not stage.get("steps",[]).is_empty(),"The real lesson supplies a fact for caption delivery"):return
	# A deterministic retry selects one real fact. Generation, grounding,
	# visible caption delivery, receipt and coverage use the production path.
	var action:={"type":"read_notes","executor":"explain","fact":stage.steps[0],"offset":0,"count":stage.steps.size(),"fact_span":1,"curriculum_fact":true,"expected_fact_id":ids[0],"expected_fact_ids":[ids[0]],"delivery_mode":"read_aloud"}
	state.lecture_retry_action={"segment":0,"action":action}
	faculty._queue_ai_lesson(room,faculty._ai_activity(room),state,stage,false)
	var limit:=Time.get_ticks_msec()+15000
	while not state.has("lecture_delivery_pending") and Time.get_ticks_msec()<limit:await process_frame
	classes._capture_classroom_debug()
	var snapshot:=_snapshot(str(state.id))
	check(snapshot.get("Overview",{}).get("selected_activity")=="read_notes" and snapshot.get("Segments",{}).get("pending_delivery",{}).get("action",{}).get("expected_fact_id")==ids[0],"Inspector records the actual pending cue before coverage is credited")
	check(state.get("lecture_taught_facts",{}).is_empty(),"Pending narration has no invented delivery credit")
	while state.get("lecture_taught_facts",{}).is_empty() and Time.get_ticks_msec()<limit:
		faculty.lecture_segment_idle(room,state)
		await process_frame
	check(state.get("lecture_taught_facts",{}).has(ids[0]),"The actual visible caption receipt credits its source fact")
	classes._capture_classroom_debug()
	check(_snapshot(str(state.id)).get("Overview",{}).get("coverage",{}).get("delivered")==1,"Inspector updates coverage after the real receipt")

func _board_and_pause(room: String,state: Dictionary) -> void:
	var key:=str(state.id)+":debug-board"
	var command:={"op":"draw","id":"debug-loop","paths":[[[690,550],[750,550],[750,580],[690,580],[690,550]]],"label":"Circuit loop","color":"#193f67","width":4.}
	faculty.ai_stage[room]=key
	var point: Vector3=await faculty._write_lesson_note(room,str(state.teacher),key,state,0,{"type":"draw_board","board_command":command},false)
	if not check(point.is_finite(),"The actual instructor publishes a real board command"):return
	_publish()
	faculty.ai_busy[1]=room;faculty._sync_board_interruptions();_publish()
	check(faculty._queue_question_board(state,{"op":"highlight","id":"debug-loop","enabled":true},0),"A real contextual edit enters the question queue")
	classes._capture_classroom_debug()
	var snapshot:=_snapshot(str(state.id))
	check(snapshot.get("Overview",{}).get("paused",false) and snapshot.get("Whiteboard",{}).get("note",{}).has("paused_at"),"Overview and board document expose the actual question pause")
	check(snapshot.get("Whiteboard",{}).get("queued_commands",[]).size()==1 and snapshot.Whiteboard.queued_commands[0].command.id=="debug-loop","Inspector exposes the validated queued edit and stable object ID")
	check(Log.sessions[str(state.id)].events.any(func(event):return event.type=="board_write_started" and event.data.command.board_command.id=="debug-loop"),"History captures the executed board command before the inspector opens")
	classes._toggle_debug()
	check(is_instance_valid(classes.debug_inspector) and classes.debug_inspector.visible,"Host opens the actual inspector window")
	_verify_tabs(str(state.id),state,state.teaching,room,"lesson")
	check(classes.debug_inspector.board_preview.texture!=null,"Whiteboard tab has the actual live board texture")
	var inspector: Window=classes.debug_inspector
	inspector.events_filter.select(2);inspector.events_filter.item_selected.emit(2)
	var filtered: Variant=JSON.parse_string(inspector.views.History.text)
	check(filtered is Dictionary and not filtered.get("events",[]).is_empty() and filtered.events.all(func(event):return "board" in str(event.type) or "visual" in str(event.type)),"Board filter operates on real captured events")
	inspector.search_box.text="debug-loop";inspector.refresh()
	filtered=JSON.parse_string(inspector.views.History.text)
	check(filtered is Dictionary and filtered.events.all(func(event):return "debug-loop" in JSON.stringify(event)),"Search filters the recorded object history")
	inspector.events_filter.select(0);inspector.search_box.clear();inspector.segment_filter.select(1);inspector.segment_filter.item_selected.emit(1)
	filtered=JSON.parse_string(inspector.views.History.text)
	check(filtered is Dictionary and filtered.events.all(func(event):return int(event.data.get("segment",-1))==0),"Segment selection filters the real event history")
	inspector.segment_filter.select(0);inspector.segment_filter.item_selected.emit(0)
	faculty.ai_busy.erase(1);faculty._sync_board_interruptions();_publish();classes._capture_classroom_debug()
	snapshot=_snapshot(str(state.id))
	check(not snapshot.Overview.paused and not snapshot.Whiteboard.note.has("paused_at"),"Inspector follows actual question resume")
	var pauses: Array=Log.sessions[str(state.id)].events.filter(func(event):return event.type=="state_transition" and event.data.get("field","")=="paused")
	check(pauses.any(func(event):return event.data.get("to")==true) and pauses.back().data.get("to")==false,"Pause and resume remain in event history")
	# Cleanup of an unexecuted edit does not claim that it was delivered.
	state.question_board_queue.clear()

func _verify_export(id: String) -> void:
	_select(id)
	var inspector: Window=classes.debug_inspector
	var export_button: Button
	for control: Node in inspector.find_children("*","Button",true,false):
		if control.text=="Export JSON + report":export_button=control;break
	if not check(is_instance_valid(export_button),"The actual export button is available"):return
	export_button.pressed.emit()
	var label: String=inspector.status_label.text
	if not check(label.begins_with("Saved to "),"The inspector export action reports success"):return
	var path:=label.trim_prefix("Saved to ")
	var folder:=ProjectSettings.globalize_path("user://classroom_debug")
	if not check(path.begins_with(folder+"/"),"Export is confined to the Godot user-data directory"):return
	var json:=FileAccess.get_file_as_string(path+".json")
	var report:=FileAccess.get_file_as_string(path+".txt")
	var parsed: Variant=JSON.parse_string(json)
	check(parsed is Dictionary and parsed.get("id")==id and not parsed.get("active",true),"JSON export preserves the selected ended session")
	check(report.begins_with("CLASSROOM DEBUG REPORT") and "=== EVENT HISTORY ===" in report and "=== Curriculum ===" in report,"Text export includes the source curriculum and retained event history")
	for forbidden in ["fixture-secret-value","debugexportsecret123456789","hidden-password-fixture",str(school.local_identity)]:
		if not forbidden.is_empty():check(forbidden not in json and forbidden not in report,"Both exports redact private fixture fields and account identity")
	check("[redacted]" in json and "[redacted]" in report,"Exports retain an explicit redaction marker")
	check("board_write_started" in json and "session_ended" in json and "debug-loop" in report,"Export preserves board history across session completion")
	DirAccess.remove_absolute(path+".json");DirAccess.remove_absolute(path+".txt")

func _formal_lab() -> void:
	var started: Dictionary=school.start_activity({"mode":"Course","course_id":"ETY155","kind":"lab","week":1,"difficulty":0,"ai_teaching":false})
	if not check(started.get("ok",false),"An actual formal lab starts for inspector integration"):return
	var room:="dc_lab"
	var state: Dictionary=school.activity
	game.player.global_position=game.campus.registry.vector(state.room.center)
	game.campus.set_viewer_position(game.player.global_position)
	school.phase="lesson";state.lecture_segment=0
	classes._sync_formal_students(classes._now(),.2)
	check(faculty._curriculum_ready(room,state,school.presentation,true),"Formal inspector uses released source curriculum")
	classes._capture_classroom_debug()
	_verify_tabs(str(school.assessment_id),state,school.presentation,room,"lesson")
	check(not _snapshot(str(school.assessment_id)).Students.classmates.is_empty(),"Formal lab Students tab contains the actual selected roster")
	state.lecture_segment=1
	_verify_tabs(str(school.assessment_id),state,school.presentation,room,"lesson")
	var id: String=school.assessment_id
	school.end_unattended_lecture(id)
	classes._capture_classroom_debug()
	check(school.phase=="complete" and not Log.sessions[id].active and Log.sessions[id].events.any(func(event):return event.type=="session_ended"),"Actual formal completion retains the ended diagnostic session")
	_select(id)
	check("ended" in classes.debug_inspector.session_picker.get_item_text(classes.debug_inspector.session_picker.selected),"The completed formal session stays selectable")
	check(classes.debug_inspector.board_preview.texture==null,"An ended session does not show another room's live board preview")

func _guest_guard() -> void:
	var inspector: Window=classes.debug_inspector
	var before:=JSON.stringify(Log.sessions)
	game.process_mode=Node.PROCESS_MODE_DISABLED
	var peer:=ENetMultiplayerPeer.new()
	if not check(peer.create_client("127.0.0.1",45991)==OK,"Client-role authority fixture initializes"):return
	root.multiplayer.multiplayer_peer=peer
	check(not classes.multiplayer.is_server(),"Permission checks run with actual client authority")
	classes._process(0.)
	check(not inspector.visible and not classes.debug_button.visible,"Changing to guest authority hides the host inspector and entry point")
	classes._toggle_debug();classes._capture_classroom_debug()
	check(not inspector.visible and before==JSON.stringify(Log.sessions),"Guest cannot open the host inspector or capture private state")
	peer.close();root.multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()

func run() -> void:
	create_timer(55.).timeout.connect(func():printerr("LECTURE DEBUG LIVE TIMEOUT");quit(1))
	Log.sessions.clear();Log.order.clear()
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for frame in 4:await process_frame
	game.front.entered();game.player.set_physics_process(false)
	classes=game.lecture_classes;school=game.school;faculty=game.faculty
	game.host_openai.enabled=false;game.client_preferences.values.teacher_speech=false;game.client_preferences.values.teacher_subtitles=true
	faculty.lecture_clock=-100000.
	game.session.roster[1]={"name":"Debug integration fixture"}
	if not school.identities.has(1):school._identify(1,school.local_identity)
	Legacy.seed(classes.classroom_students.population,24)
	var state:=_room_class("ac_lab","ELM253","lab")
	if state.is_empty():quit(1);return
	var id:=str(state.id)
	var deadline:=Time.get_ticks_msec()+4000
	while _snapshot(id).is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	check(not _snapshot(id).is_empty() and not Log.sessions.get(id,{}).get("events",[]).is_empty(),"Normal classroom processing captures history before the inspector opens")
	check(not is_instance_valid(classes.debug_inspector),"Automatic history collection does not require opening the window")
	classes.set_process(false);school.set_process(false)
	await _deliver_source_fact("ac_lab",state)
	await _board_and_pause("ac_lab",state)
	if not is_instance_valid(classes.debug_inspector):quit(1);return
	var scene:={"version":1,"title":"Live diagnostic animation","duration":4.,"objects":[{"id":"load","type":"rectangle","x":300.,"y":200.,"width":140.,"height":80.}]}
	check(Visuals.apply(state,{"op":"create","scene":scene},classes._now()),"Actual lesson accepts the deterministic animation fixture")
	Visuals.apply(state,{"op":"seek","value":1.5},classes._now());Visuals.apply(state,{"op":"pause"},classes._now())
	faculty._debug_event("ac_lab","debug_fixture_validation",{"api_key":"fixture-secret-value","text":"Bearer debugexportsecret123456789","nested":{"password":"hidden-password-fixture"}})
	_verify_tabs(id,state,state.teaching,"ac_lab","lesson")
	check(not _snapshot(id).Animation.checkpoint.is_empty() and not _snapshot(id).Animation.checkpoint.get("playing",true),"Animation tab shows the real paused playback checkpoint")
	classes._reset();classes._capture_classroom_debug();_publish()
	check(Log.sessions.has(id) and not Log.sessions[id].active and Log.sessions[id].has("ended_at"),"Ended room class retains its complete captured history")
	_verify_export(id)
	_formal_lab()
	classes._reset()
	var lecture:=_room_class("ety155_lecture","ETY155","lecture")
	if not lecture.is_empty():_verify_tabs(str(lecture.id),lecture,lecture.teaching,"ety155_lecture","lesson")
	classes._reset();classes._capture_classroom_debug()
	_guest_guard()
	game.queue_free();await process_frame
	Log.sessions.clear();Log.order.clear()
	print("LECTURE_DEBUG_LIVE %s checks=%d failures=%d (actual Main/inspector; deterministic local actions, no live AI)"%["PASS" if failures.is_empty() else "FAIL",checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
