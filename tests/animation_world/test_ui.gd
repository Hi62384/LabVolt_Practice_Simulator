extends SceneTree
## Real workbench scene + shared API settings with an isolated host service.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const World=preload("res://scenes/AnimationWorld.tscn")
const ManualPlayer=preload("res://scripts/procedural_animation/playback.gd")
const MANUAL_PACKAGE="res://tests/animation_world/fixtures/manual_ac_reference.zip"
const SCRIPT:="A small marker moves along a straight path. Its position changes as time passes, and the line helps us compare two positions."
var failures: Array[String]=[]
var checks:=0

class Host extends Node:
	var host_openai: Node
	var faculty: Node

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func until(predicate: Callable,seconds:=8.) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.)
	while not predicate.call() and Time.get_ticks_msec()<deadline:await process_frame
	return bool(predicate.call())

func button(parent: Node,label: String) -> Button:
	for candidate in parent.find_children("*","Button",true,false):
		if candidate.text==label and candidate.is_visible_in_tree():return candidate
	return null

func fully_visible(control: Control) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree():return false
	var bounds:=control.get_global_rect()
	if bounds.size.x<=0. or bounds.size.y<=0. or not root.get_visible_rect().encloses(bounds):return false
	var parent:=control.get_parent()
	while is_instance_valid(parent):
		if parent is Control and (parent is ScrollContainer or parent.clip_contents) and not parent.get_global_rect().encloses(bounds):return false
		parent=parent.get_parent()
	return true

func request_workers(client: Node,worker_name: String) -> Array:
	return client.find_children("*","Node",true,false).filter(func(child):
		var script: Script=child.get_script()
		return worker_name in str(child.name) or (worker_name=="AnimationWorldGeneration" and script!=null and script.resource_path=="res://scripts/campus/academics/animation_world_generation_job.gd"))

func generation_jobs(client: Node) -> Array:
	return client.get_children().filter(func(child):
		var script: Script=child.get_script()
		return script!=null and script.resource_path=="res://scripts/campus/academics/animation_world_generation_job.gd")

func capture(name: String) -> void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var destination:=OS.get_environment("LABVOLT_ANIMATION_TEST_OUTPUT").path_join(name+".png")
	check(root.get_texture().get_image().save_png(destination)==OK,"Capture "+name)

func warning_has_ink(control: Control) -> bool:
	if DisplayServer.get_name()=="headless":return true
	await RenderingServer.frame_post_draw
	var pixels:=root.get_texture().get_image()
	var scale:=Vector2(pixels.get_size())/root.get_visible_rect().size
	var bounds:=control.get_global_rect()
	var start:=Vector2i(bounds.position*scale)
	var end:=Vector2i(bounds.end*scale)
	var ink:=0
	for y in range(maxi(0,start.y),mini(pixels.get_height(),end.y)):
		for x in range(maxi(0,start.x),mini(pixels.get_width(),end.x)):
			var color:=pixels.get_pixel(x,y)
			if color.r>.65 and color.g>.35 and color.b<.6 and color.r>color.g*1.12:ink+=1
	return ink>20

func imported_tts_state(ui: Control, client: Node) -> String:
	return JSON.stringify({"visible":ui.imported_tts_button.visible,"visible_in_tree":ui.imported_tts_button.is_visible_in_tree(),"disabled":ui.imported_tts_button.disabled,"blocked_reason":ui._imported_tts_block_reason(),"tab":ui.tabs.current_tab,"state":ui.playback.state,"awaiting_first_voice":ui._awaiting_first_voice,"speech_pending":ui.playback.speech_preparation_pending(),"configured":client.configured(),"enabled":client.enabled,"tts_enabled":client.tts_enabled,"candidate":ui._candidate_preview_id})

func exercise_debug_ui(ui: Control, client: Node) -> void:
	ui.tabs.current_tab=2
	for frame in 3:await process_frame
	check(ui.scene_tree.get_root().get_child_count()==1 and ui.scene_objects.item_count>1,"Scene overview exposes actual scene and rendered object definitions")
	check(ui.retry_scene_button.disabled,"Approved scene cannot be accidentally regenerated from the retry action")
	ui.scene_objects.select(1);ui._inspect_object(1)
	var inspected: Dictionary=ui.scene_objects.get_item_metadata(1)
	check("Object definition" in ui.scene_detail.text and "track" in inspected.get("semantic_names",[]) and inspected.definition.type=="path" and inspected.definition.has("points"),"Object inspector shows actual drawable geometry and source semantic name: "+str(inspected.get("runtime_id","missing"))+" / "+str(inspected.get("semantic_names",[])))
	ui._compare_candidates()
	check(not ui._candidate_records.is_empty() and ui.candidate_choice.item_count>0,"Scene comparison retains original candidate versions")
	check(ui.scene_detail.size.y>=130. and fully_visible(ui.scene_detail),"Scene inspector reserves readable space for source and validation details")
	await capture("animation-world-scenes-1280")
	var requests_before: int=client.session_requests
	ui._preview_candidate()
	check(ui.playback.report_snapshot().offline_diagnostic and not ui._candidate_preview_id.is_empty() and "not approved" in ui.preview_warning.text,"Candidate preview runs safely offline with a persistent diagnostic status")
	check(client.session_requests==requests_before,"Previewing a retained candidate makes no provider request")
	ui._candidate_preview_id="";ui._start_playback()
	check(await until(func():return ui.playback.state=="playing"),"Returning from candidate preview restores the selected animation")
	ui.playback.pause()
	ui.speed.value=1.1;ui.playback.set_speed(1.1)
	var original_review_count: int=ui._review_images.size()
	var frozen_position: float=ui.playback.timeline_position()
	ui.tabs.current_tab=1
	for frame in 3:await process_frame
	for label in ["Copy Summary","Copy Detailed Report","Export Full Debug Package","Open Export Folder","Import Debug Animation","View Captured Frames"]:
		check(fully_visible(button(ui,label)),"Debug action is visible and usable: "+label)
	ui.report_view.select(0,0,0,12)
	ui._export_full_pressed()
	check(ui._exporting and ui.cancel_export_button.visible and ui.export_progress.visible,"One-click full export displays progress and cancellation")
	check(await until(func():return not ui._exporting,25.),"Full diagnostic export completes through its detached UI job")
	check(not ui._last_package_path.is_empty() and FileAccess.file_exists(ui._last_package_path),"Full export creates the single uploadable ZIP")
	check(ui.playback.state=="paused" and is_equal_approx(ui.playback.timeline_position(),frozen_position) and ui.report_view.has_selection(),"Export preserves pause, playback position and text selection")
	var saved_path: String=ui._last_package_path
	requests_before=client.session_requests
	ui.speed.value=.7
	await ui._import_debug_animation(saved_path)
	check(ui._result.get("imported_debug",false) and ui.playback.report_snapshot().offline_diagnostic and not ui._result.get("ok",true),"UI imports exact scene data as an unapproved offline diagnostic: "+ui.export_notice.text)
	check(await until(func():return ui.playback.state in ["playing","completed"]),"Imported diagnostic plays without preparing cloud speech")
	check(is_equal_approx(ui.speed.value,1.1) and is_equal_approx(ui.playback.speed,1.1),"Import restores the recorded presentation rate even when the previous UI setting differs")
	check(ui._review_images.size()==original_review_count and not ui._result.diagnostics.requests.is_empty(),"Import preserves original review images and generation requests")
	var imported_map: Array=ui._result.get("diagnostics",{}).get("semantic_compilation",{}).get("object_source_map",[])
	check(imported_map.any(func(row):return row.get("semantic_name")=="track" and row.get("body")==inspected.runtime_id),"Export and offline re-import preserve semantic drawable names")
	ui._inspect_scene()
	var imported_object: Dictionary=ui.scene_objects.get_item_metadata(1) if ui.scene_objects.item_count>1 else {}
	check("track" in imported_object.get("semantic_names",[]) and imported_object.get("definition",{}).get("type")=="path","Imported object inspector resolves the real path by its preserved semantic name")
	ui.playback.pause();ui.playback.seek(.3);ui.playback.step_frame(1);ui.playback.skip_beat(1)
	check(client.session_requests==requests_before and ui.retry_scene_button.disabled,"Imported navigation never calls the provider or grants a generation session")
	check(ui.preview_warning.visible and "Imported diagnostic" in ui.preview_warning.text,"Imported status remains visible while navigating")
	# The selected tab can still be awaiting Godot's visibility notification.
	# Its own action must already be enabled; after layout require both actual
	# on-screen visibility and enabled state, not merely the local flag.
	check(ui.imported_tts_button.visible and not ui.imported_tts_button.disabled and ui._imported_tts_block_reason().is_empty(),"Imported TTS is logically available after seeking: "+imported_tts_state(ui,client))
	for frame in 3:await process_frame
	check(fully_visible(ui.imported_tts_button) and not ui.imported_tts_button.disabled,"Imported TTS action is visible and enabled in the settled 1280 by 720 layout: "+imported_tts_state(ui,client))
	root.size=Vector2i(960,600)
	for frame in 4:await process_frame
	check(fully_visible(ui.imported_tts_button) and not ui.imported_tts_button.disabled and fully_visible(ui.pause_button) and fully_visible(ui.seek_slider),"Imported TTS, timeline and pause remain reachable at 960 by 600: "+imported_tts_state(ui,client))
	ui.set_enlarged_view(true)
	for frame in 4:await process_frame
	check(fully_visible(ui.imported_tts_button) and not ui.imported_tts_button.disabled and fully_visible(ui.enlarge_button),"Imported speech remains enabled and reachable in enlarged view: "+imported_tts_state(ui,client))
	ui.set_enlarged_view(false)
	root.size=Vector2i(1280,720)
	for frame in 4:await process_frame
	client.tts_enabled=false;ui._refresh_controls()
	check(ui.imported_tts_button.disabled,"Imported voice requires enabled speech")
	ui._generate_imported_tts()
	check(client.session_requests==requests_before and ui.playback.report_snapshot().offline_diagnostic,"Disabled speech cannot request audio even through direct invocation")
	client.tts_enabled=true;ui._refresh_controls()
	ui.tabs.current_tab=2;ui._compare_candidates()
	check(not ui._candidate_records.is_empty(),"Imported original candidates remain available for comparison")
	ui._export_full_pressed()
	check(await until(func():return not ui._exporting,25.),"An imported diagnostic can be exported again")
	var repeated: Dictionary=preload("res://scripts/campus/academics/animation_world_diagnostics.gd").import_package(ui._last_package_path)
	check(repeated.get("ok",false) and repeated.get("review_images",[]).size()==original_review_count and not repeated.get("diagnostics",{}).get("requests",[]).is_empty() and repeated.get("report",{}).get("original_report",{}).get("input_text")==SCRIPT,"Re-export preserves original requests, review pixels and report provenance")
	ui.tabs.current_tab=0
	await capture("animation-world-imported-1280")
	ui.stop()
	# Start a real generation during the import dialog's responsive frame yield.
	# The old import must not overwrite its serial and strand its busy state.
	ui._import_debug_animation(saved_path)
	ui.input_field.text=SCRIPT;ui.input_field.text_changed.emit();ui.submit()
	check(await until(func():return not ui._generating and ui._result.get("ok",false),10.),"A generation started during import completes normally")
	check(not ui._result.get("imported_debug",false),"Superseded import cannot replace the newer generation")

func fixture_requests() -> Array:
	var http:=HTTPRequest.new()
	root.add_child(http)
	http.timeout=5.
	var endpoint: String="http://127.0.0.1:%s/v1/fixture/requests"%OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")
	if http.request(endpoint,["Authorization: Bearer sk-test-12345678901234567890"])!=OK:
		check(false,"Request-log transport starts");http.queue_free();return []
	var response: Array=await http.request_completed
	http.queue_free()
	if response[1]!=200:check(false,"Request-log transport succeeds");return []
	return JSON.parse_string(response[3].get_string_from_utf8()).requests

## The exact downloadable, hand-authored package exercises the production
## ZIP reader, slide compiler, timeline, renderer and speech-only UI route.
## Fixture audio is synthetic PCM, not evidence of natural speech quality.
func exercise_manual_import(ui: Control,client: Node) -> void:
	var before:=await fixture_requests()
	client.tts_enabled=false
	await ui._import_debug_animation(ProjectSettings.globalize_path(MANUAL_PACKAGE))
	check(ui._result.get("imported_debug",false) and ui._playable(),"Directly authored ZIP compiles through the safe production importer: "+ui.export_notice.text)
	if not ui._playable():
		client.tts_enabled=true
		return
	check(await until(func():return ui.playback.state in ["playing","completed"]),"Manual ZIP starts caption-only playback")
	check(ui.playback.report_snapshot().offline_diagnostic and ui._result.diagnostics.coverage.approved==0,"Manual package never grants independent approval or classroom credit")
	check(ui._result.preview_items.size()==1 and ui._result.preview_items[0].slide_document.beats.size()==7,"All seven cues share one prepared animation")
	var document: Dictionary=ui._result.preview_items[0].slide_document
	var narration: String=document.narration
	var speech_parts: Array=document.presentation_parts.duplicate()
	var player:=ManualPlayer.new()
	var loaded: bool=player.load_scene(document.elements[0].scene)
	check(loaded,"Manual circuit loads in the production procedural evaluator")
	if loaded:
		for at: float in [0.,2.,4.,6.,8.,10.,12.,14.,16.,20.,24.]:
			player.seek(at,at)
			var expected:=cos(TAU*fposmod(at,8.)/8.)
			check(absf(player.sample_quantity({"object":"current","channel":"vector_x"})-100.*expected)<.001,"Actual current arrow agrees with the independent expected phase at "+str(at))
			check(absf(player.property(player.objects.reading,"value")-expected)<.0001,"Current readout agrees at "+str(at))
			check(absf(player.property(player.objects.source,"polarity")-expected)<.0001,"Source polarity agrees, including neutral zero crossing at "+str(at))
			if at>=6.:
				var cursor: Vector2=player.graph_cursor(player.objects.graph)
				check(absf(cursor.x-fposmod(at,8.))<.0001 and absf(cursor.y-expected)<.0001,"Actual graph marker agrees with the independent expected phase at "+str(at))
			for path_id: String in ["upper","lower"]:
				var wire: Dictionary=player.objects[path_id]
				var path_points: PackedVector2Array=player.path_geometry(path_id).points
				var transform: Transform2D=player.object_pose(wire).transform
				var first: Vector2=player.socket_world(wire.connection.from.object,wire.connection.from.socket)
				var last: Vector2=player.socket_world(wire.connection.to.object,wire.connection.to.socket)
				check((transform*path_points[0]).distance_to(first)<.001 and (transform*path_points[-1]).distance_to(last)<.001,"Wire remains attached during the composition transition: "+path_id)
		player.seek(0.,0.)
		check(not player.visible_at_time(player.objects.graph),"Graph starts hidden")
		player.seek(6.,6.)
		check(player.visible_at_time(player.objects.graph) and player.property(player.objects.graph,"alpha")>.99,"Graph is revealed after the circuit demonstration")
	ui.playback.pause()
	ui.playback.seek(0.)
	ui.set_enlarged_view(true)
	for frame in 3:await process_frame
	await capture("manual-ac-introduction")
	var markers: Array=ui.playback.timeline_markers()
	check(markers.size()==7,"All seven manual narration cues have accessible timeline markers")
	if markers.size()==7:
		ui.playback.seek(lerpf(float(markers[4]),float(markers[5]),.5))
		for frame in 3:await process_frame
		await capture("manual-ac-positive")
		ui.playback.seek(lerpf(float(markers[5]),float(markers[6]),.5))
		for frame in 3:await process_frame
		await capture("manual-ac-negative")
	ui.set_enlarged_view(false)
	check((await fixture_requests()).size()==before.size(),"Manual import, native playback and seeking make zero provider requests")
	for frame in 3:await process_frame
	check(fully_visible(ui.imported_tts_button) and ui.imported_tts_button.disabled,"Import is available without voice permission, but the visible TTS action is disabled")
	client.tts_enabled=true
	ui._refresh_controls()
	check(not ui.imported_tts_button.disabled,"Enabling configured voice exposes explicit imported TTS")
	ui.imported_tts_button.pressed.emit()
	check(ui.playback.speech_preparation_pending() and ui.imported_tts_button.disabled and ui.replay_button.disabled,"Pending imported speech blocks duplicate requests and replay: "+imported_tts_state(ui,client))
	ui._generate_imported_tts()
	ui.replay()
	check(ui.playback.speech_preparation_pending(),"Duplicate activation and Replay cannot interrupt in-flight speech preparation")
	check(await until(func():return ui.playback.state=="completed",10.),"Imported narration plays to completion using prepared fixture audio")
	check(not ui.playback.speech_preparation_pending() and not ui.imported_tts_button.disabled,"Completed imported speech restores its action: "+imported_tts_state(ui,client))
	var after:=await fixture_requests()
	var added: Array=after.slice(before.size())
	var inputs: Array=added.map(func(value):return str(value.body.get("input","")))
	var expected_inputs: Array=speech_parts.map(func(value):return preload("res://scripts/campus/ai/speech_transcript.gd").spoken_form(str(value)))
	inputs.sort();expected_inputs.sort()
	check(added.size()==speech_parts.size() and added.all(func(value):return value.path=="/v1/audio/speech") and inputs==expected_inputs and " ".join(speech_parts)==narration,"Explicit import TTS renders every original cue without text-generation requests")
	var voice_report: Dictionary=ui.playback.report_snapshot()
	check(not voice_report.offline_diagnostic and voice_report.audio_stream_starts==1 and voice_report.caption_parts==0 and voice_report.validation.evidence.cue_alignment=="independent_pcm_boundaries" and ui._result.diagnostics.coverage.approved==0,"Measured cue audio joins into one continuous native stream without promoting imported geometry")
	ui.replay()
	check(await until(func():return ui.playback.state=="completed",10.),"Audible imported animation replays")
	check((await fixture_requests()).size()==after.size(),"Replay reuses prepared voice without another provider request")
	ui.stop()

func run() -> void:
	create_timer(110.).timeout.connect(func():push_error("Animation UI test timed out");quit(1))
	root.size=Vector2i(1280,720)
	var host:=Host.new();root.add_child(host)
	host.host_openai=Client.new();host.add_child(host.host_openai)
	var client: Node=host.host_openai
	client.set_local_test_endpoint("http://127.0.0.1:%s/v1"%OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT"))
	var ui: Control=World.instantiate();root.add_child(ui);ui.build(host)
	for index in 4:await process_frame
	check(ui.setup_page.visible and not ui.workspace.visible,"Initial scene shows existing OpenAI setup")
	check(is_instance_valid(button(ui,"Connect API Key")) and is_instance_valid(button(ui,"Enter Animation World")),"Existing API connection and workspace entry controls present")
	check(client.session_requests==0 and client._http_requests.is_empty(),"Browsing disconnected setup makes no provider request")
	var settings: Node=ui.settings_host.get_child(0)
	check(settings.animation_length.get_selected_metadata()=="brief" and settings.animation_length.item_count==3,"Shared settings expose three approximate animation length modes with Brief default")
	await capture("animation-world-setup-1280")
	button(ui,"Enter Animation World").pressed.emit()
	for index in 3:await process_frame
	check(ui.workspace.visible and not ui.setup_page.visible,"Enter opens input and preview")
	check(fully_visible(ui.submit_button) and fully_visible(ui.stop_button),"Submit and Stop remain above the fold at 1280 by 720")
	check(ui.submit_button.disabled and is_equal_approx(ui.speed.value,.85),"No-credential Submit disabled; slower voice default applied")
	check(ui.mode_choice.get_item_metadata(0)=="segment" and ui.mode_choice.get_item_metadata(1)=="topic","Exact script and arbitrary topic modes exposed")
	check(ui.length_choice.disabled and "exact narration" in ui.length_hint.text,"Exact narration keeps its own duration instead of suggesting it will be shortened")
	ui.mode_choice.select(1);ui._update_mode()
	ui.length_choice.select(1);ui.length_choice.item_selected.emit(1)
	check(not ui.length_choice.disabled and client.animation_length_mode=="standard","Topic mode length selection updates the shared lecture default")
	var saved_settings:=ConfigFile.new()
	check(saved_settings.load(Client.SETTINGS_PATH)==OK and saved_settings.get_value("openai","animation_length_mode","")=="standard","Length selection persists without a provider request")
	ui.mode_choice.select(0);ui._update_mode()
	check(not ui.report_view.editable,"Report is selectable read-only text")
	client.set_session_key("sk-test-12345678901234567890")
	client.configure("gpt-5.4-mini",64,"low",true)
	client.tts_model="gpt-4o-mini-tts";client.tts_enabled=true
	await client.verify_class_connection()
	ui.input_field.text=SCRIPT;ui.input_field.text_changed.emit()
	check(not ui.submit_button.disabled,"Configured nonempty input enables Submit")
	var example_before: int=client.session_requests
	ui._example_button.pressed.emit()
	check(ui._example_pending and ui.submit_button.disabled and not ui.input_field.editable and not ui.stop_button.disabled,"Random example shows cancellable busy state")
	check(await until(func():return not ui._example_pending),"Selected AI returns example")
	var example_one: String=ui.input_field.text
	check(example_one!=SCRIPT and ui.mode_choice.get_selected_metadata()=="topic" and client.session_requests>example_before,"Any-topic example comes from actual provider, selects topic mode, and does not submit")
	ui._example_button.pressed.emit()
	check(await until(func():return not ui._example_pending),"Second example returns")
	check(ui.input_field.text!=example_one,"Repeated example generates a distinct request")
	var retained_input: String=ui.input_field.text
	ui._example_button.pressed.emit()
	await create_timer(.05).timeout
	ui.stop()
	check(not ui._example_pending and ui.input_field.text==retained_input and ui.input_field.editable,"Canceled example preserves input")
	await create_timer(.5).timeout
	check(ui.input_field.text==retained_input,"Late canceled example cannot overwrite input")
	ui.mode_choice.select(0);ui._update_mode()
	ui.input_field.text="x".repeat(4001);ui.input_field.text_changed.emit()
	check(ui.submit_button.disabled,"Over-limit input cannot start request")
	ui.input_field.text=SCRIPT;ui.input_field.text_changed.emit()
	ui.submit_button.pressed.emit()
	check(ui._generating and not ui.input_field.editable and not ui.stop_button.disabled,"Submitting shows cancellable generation state")
	check(ui.length_choice.disabled and ui._generation_job.options.animation_length_mode=="standard" and is_equal_approx(ui._generation_job.options.voice_speed,.85) and ui._generation_job.options.get("semantic_authoring",false) and ui._generation_job.options.get("visual_first",false),"Generation snapshots the chosen length and voice speed and locks the selection")
	check(ui.progress_panel.visible and not ui.renderer.visible and "Narration" in ui.progress_body.text,"Active preview immediately shows readable progress and input narration")
	for label in ["AC example","Any-topic example"]:
		var example:=button(ui,label)
		check(is_instance_valid(example) and example.disabled,"Example button locked while generation is active: "+label)
		if is_instance_valid(example):example.pressed.emit()
	check(ui.input_field.text==SCRIPT and ui.mode_choice.get_selected_metadata()=="segment","Programmatic example activation cannot change a running request's visible input")
	check(await until(func():return ui.playback.state=="playing"),"Submitted semantic text generates and plays in UI: "+str(ui._result.get("error","")))
	if ui.playback.state!="playing":
		host.queue_free();await process_frame
		quit(1);return
	check(ui.renderer.visible and not ui.empty_preview.visible and not ui.progress_panel.visible and not ui.subtitle.text.is_empty(),"Actual compiled renderer replaces progress panel for playback")
	check("Planned visuals" in ui.progress_body.text and "Accuracy review passed" in ui.progress_body.text,"Actual draft and review progress are retained: "+str(ui._result.get("errors",[]))+" / "+str(ui._result.get("error","")))
	ui.pause_button.pressed.emit()
	check(ui.playback.state=="paused" and ui.pause_button.text=="Resume","UI Pause switches synchronized playback and label")
	await capture("animation-world-preview-1280")
	var compact_scale: float=ui.renderer.scale.x
	ui.set_enlarged_view(true)
	for frame in 4:await process_frame
	check(not ui.input_panel.visible and ui.enlarge_button.text=="Restore editor","Enlarged view gives the stage the editor's screen area and keeps an exit control")
	check(ui.renderer.scale.x>compact_scale*1.15 and ui.preview.size.y>ui.subtitle_panel.size.y*3.,"Enlarged mode measurably increases actual rendered size and makes the animation dominant")
	check(fully_visible(ui.pause_button) and fully_visible(ui.enlarge_button),"Pause and restore controls remain usable in enlarged mode")
	check(ui.report_snapshot().renderer.enlarged_view and float(ui.report_snapshot().renderer.display_scale)>compact_scale,"Debug report records the actual composed display scale")
	await capture("animation-world-enlarged-1280")
	ui._show_validation_details()
	for frame in 3:await process_frame
	check(ui._validation_dialog.visible and "Speech and visual timing" in ui._validation_detail_text.text,"Validation details expose full scrollable timing and transcript evidence")
	ui._validation_dialog.hide()
	ui.set_enlarged_view(false)
	for frame in 3:await process_frame
	check(ui.input_panel.visible and ui.enlarge_button.text=="Enlarge view","Restoring the editor preserves the prepared animation")
	root.size=Vector2i(960,600)
	for index in 4:await process_frame
	check(root.get_visible_rect().encloses(ui.preview.get_global_rect()),"Animation preview fits 960 by 600")
	check(fully_visible(ui.submit_button) and fully_visible(ui.stop_button),"Submit and Stop remain above the fold at 960 by 600")
	ui._set_subtitle("A long valid narration part remains scrollable. ".repeat(34).left(1590))
	for index in 3:await process_frame
	check(root.get_visible_rect().encloses(ui.pause_button.get_global_rect()) and ui.subtitle_scroll.size.y<=98.,"Long narration cannot push playback controls out of the window")
	ui._set_subtitle("A small marker moves along a straight path.")
	await capture("animation-world-preview-960")
	root.size=Vector2i(1280,720)
	for index in 4:await process_frame
	ui.tabs.current_tab=1
	await process_frame
	var frozen: String=ui.report_view.text
	ui.report_view.select(0,0,0,12)
	ui.playback.resume()
	check(await until(func():return ui.playback.state=="completed"),"UI narration finishes")
	check(ui.report_view.text==frozen and ui.report_view.has_selection(),"Report does not reset while user selects or playback updates")
	ui._record_event("redaction_test",{"error":"sk-secretfixture123456789","headers":{"Authorization":"Bearer privatedebug123456789"}})
	ui.refresh_report()
	check(not "sk-test-" in ui.report_text() and not "sk-secretfixture" in ui.report_text() and not "privatedebug" in ui.report_text(),"Report excludes configured keys and nested secrets")
	var report: Dictionary=JSON.parse_string(ui.report_text())
	check(report.input_text==SCRIPT and report.status=="completed" and report.generation.ok,"Report identifies submitted input and completed pipeline")
	check(report.generation.diagnostics.requests.size()==2 and report.generation.diagnostics.pipeline=="semantic_animation_v1" and report.generation.diagnostics.has("semantic_compilation") and report.playback.completed_audio_seconds>0.,"Report contains model requests plus actual audio evidence")
	var progression: Dictionary=report.generation.diagnostics.get("semantic_compilation",{}).get("visual_progression",{})
	check(report.generation.diagnostics.get("visual_first",false) and progression.get("ok",false) and progression.get("beats",[]).any(func(row):return row.get("foreground_intervals",0)>0),"Actual submitted workbench animation passes sampled physical progression, not just transport and playback")
	check(report.validation.layers.narration_playback.status=="passed" and report.validation.layers.narration_playback.evidence.cue_alignment=="independent_pcm_boundaries" and report.validation_status=="playable_with_limitations","Semantic playback uses measured independent cue boundaries and preserves within-cue timing limitations")
	if DisplayServer.get_name()!="headless" and client.supports_lecture_frames():
		check(report.generation.diagnostics.requests.any(func(row):return row.purpose=="segment_review" and row.get("review_input","")=="rendered_frames"),"Native animation review sends actual bounded rendered frames through the provider")
	var exported: Dictionary=ui.export_report()
	check(exported.ok and exported.paths.size()==2,"Both JSON and readable text report export")
	if exported.ok:
		if DisplayServer.get_name()!="headless":
			check(not exported.image_paths.is_empty(),"Native review contact sheet exported beside report")
			for image_path: String in exported.image_paths:
				var jpeg:=FileAccess.get_file_as_bytes(image_path)
				check(jpeg.size()>4 and jpeg[0]==255 and jpeg[1]==216,"Export is actual captured JPEG pixels")
		else:check(exported.image_paths.is_empty(),"Headless review does not fabricate frame evidence")
	if exported.ok:
		for path: String in exported.paths:
			check(FileAccess.file_exists(path) and FileAccess.get_file_as_string(path).contains(SCRIPT),"Export preserves exact script: "+path.get_extension())
	await capture("animation-world-report-1280")
	var usage_before: int=client.session_requests
	ui.replay()
	check(await until(func():return ui.playback.state=="completed"),"Replay works from report tab")
	check(client.session_requests==usage_before,"Replay adds no provider request")
	await exercise_debug_ui(ui,client)
	ui.input_field.text="AW_DELAY. "+SCRIPT;ui.input_field.text_changed.emit()
	ui.submit()
	await create_timer(.08).timeout
	ui.stop()
	check(not ui._generating and ui.input_field.editable and ui.report_snapshot().status=="canceled","Stop unlocks editing and records canceled generation")
	check(await until(func():return ui.report_snapshot().generation.get("cancelled",false),3.),"Canceled current generation retains its request diagnostics")
	check(ui.report_snapshot().generation.get("diagnostics",{}).get("requests",[]).size()>0,"Canceled report preserves the attempted provider request")
	ui.input_field.text="AW_DELAY. "+SCRIPT;ui.input_field.text_changed.emit();ui.submit()
	await create_timer(.08).timeout
	ui.stop()
	ui.input_field.text=SCRIPT;ui.input_field.text_changed.emit();ui.submit()
	check(await until(func():return not ui._generating and ui.playback.state=="completed" and ui._result.get("ok",false)),"Submit succeeds immediately after canceled generation")
	check(ui.report_snapshot().input_text==SCRIPT and ui._result.get("ok",false),"Late canceled request cannot overwrite latest UI result")
	ui.input_field.text="AW_REVIEW_REJECT. "+SCRIPT;ui.input_field.text_changed.emit();ui.submit()
	check(await until(func():return not ui._generating),"Persistent invalid visuals finish within a bounded failure path")
	var rejection_record:=FileAccess.open(OS.get_environment("LABVOLT_ANIMATION_TEST_OUTPUT").path_join("rejection-ui-state.json"),FileAccess.WRITE)
	rejection_record.store_string(JSON.stringify({"result":ui.report_snapshot().generation,"warning_visible":ui.preview_warning.visible,"warning_text":ui.preview_warning.text,"warning_tooltip":ui.preview_warning.tooltip_text},"\t"));rejection_record.close()
	check(ui._result.get("playable_preview",false) and not ui._result.ok and ui.preview_warning.visible and "Injected semantic mismatch" in ui.preview_warning.text,"Rejected renderable draft displays persistent warning with reviewer reason")
	check("Injected semantic mismatch" in ui.preview_warning.tooltip_text,"Full rejection reason remains available on hover")
	var long_reason: String="A detailed rejection reason. ".repeat(30)
	var partial_warning: Dictionary=ui._preview_warning_content({"partial_preview":true,"errors":["",long_reason,"Another issue"]})
	check(partial_warning.text.begins_with("Incomplete, unvalidated preview") and partial_warning.text.length()<200 and long_reason.strip_edges() in partial_warning.reason and "Another issue" in partial_warning.reason,"Partial previews retain complete reasons while keeping the banner bounded")
	var fallback_warning: Dictionary=ui._preview_warning_content({"errors":[],"error":"Provider did not finish."})
	check("Provider did not finish." in fallback_warning.text,"Preview without specific review errors displays the available failure reason")
	check(await until(func():return ui.playback.state=="playing"),"Rejected renderable draft automatically plays")
	check(ui.renderer.visible and not ui.replay_button.disabled and ui.preview_warning.visible,"Unvalidated draft renders and can be replayed")
	root.size=Vector2i(960,600)
	for frame in 4:await process_frame
	check(fully_visible(ui.preview_warning) and ui.preview_warning.size.y>=28. and fully_visible(ui.pause_button),"Rejected preview warning has real text height and playback controls fit the small window")
	check(await warning_has_ink(ui.preview_warning),"Native rejection banner contains actual visible warning glyphs")
	var warning_bounds:=FileAccess.open(OS.get_environment("LABVOLT_ANIMATION_TEST_OUTPUT").path_join("warning-layout.json"),FileAccess.WRITE)
	warning_bounds.store_string(JSON.stringify({"bounds":str(ui.preview_warning.get_global_rect()),"lines":ui.preview_warning.get_line_count(),"font":str(ui.preview_warning.get_theme_color("font_color")),"visible":ui.preview_warning.is_visible_in_tree(),"text":ui.preview_warning.text,"minimum":str(ui.preview_warning.get_combined_minimum_size()),"preview":str(ui.preview.get_global_rect())},"\t"));warning_bounds.close()
	await capture("animation-world-unvalidated-960")
	root.size=Vector2i(1280,720)
	for frame in 4:await process_frame
	check(await until(func():return ui.playback.state=="completed"),"Unvalidated preview narration completes")
	check(ui.report_snapshot().status=="completed_unvalidated" and ui.report_snapshot().validation_status=="unvalidated_preview","Debug report never confuses preview with approval")
	ui.replay()
	check(await until(func():return ui.playback.state=="completed"),"Unvalidated draft is replayable")
	check(ui.preview_warning.visible and "Injected semantic mismatch" in ui.preview_warning.text,"Replaying a rejected draft retains its original warning")
	ui.input_field.text="AW_MALFORMED. "+SCRIPT;ui.input_field.text_changed.emit();ui.submit()
	check(ui.playback.timeline_duration()==0. and ui.playback.timeline_markers().is_empty() and ui.seek_label.text=="0:00 / 0:00","New submission clears the previous animation timeline immediately")
	check(not ui.preview_warning.visible and ui.preview_warning.text.is_empty() and ui.preview_warning.tooltip_text.is_empty(),"New submission removes the previous rejection banner and tooltip")
	check(await until(func():return not ui._generating),"Unrenderable input finishes without unsafe preview")
	check(ui.playback.state=="idle" and ui.playback.timeline_duration()==0. and ui.playback.report_snapshot().outcomes.is_empty(),"Failed new generation cannot inherit previous playback")
	check(ui.navigation_buttons.all(func(control):return control.disabled),"Navigation is disabled when there is no prepared animation")
	check(ui.report_snapshot().playback.speech.is_empty(),"Failed generation does not report stale speech diagnostics")
	check(ui._candidate_records.is_empty(),"New generation cannot preview candidates belonging to an older run")
	for frame in 4:await process_frame
	check(ui.progress_panel.visible and not ui.renderer.visible and ui.preview_warning.visible and "Generation failed" in ui.preview_warning.text and ui.progress_elapsed.autowrap_mode==TextServer.AUTOWRAP_OFF and ui.progress_elapsed.size.x>=86.,"Unrenderable failure retains its status, readable progress and single-line timer")
	check(is_zero_approx(ui.progress_body.get_v_scroll_bar().value),"Failure details scroll to their beginning")
	await capture("animation-world-failure-1280")
	ui._export_full_pressed()
	check(await until(func():return not ui._exporting,15.),"A structurally failed run can export from the same UI action")
	await ui._import_debug_animation(ui._last_package_path)
	check(ui._result.get("imported_debug",false) and not ui._playable() and not ui.renderer.visible and ui._candidate_preview_id.is_empty(),"An empty diagnostic import cannot display stale geometry or a previous candidate banner")
	ui.input_field.text=SCRIPT;ui.input_field.text_changed.emit()
	var before_setup:=await fixture_requests()
	ui.show_setup()
	check(ui.setup_page.visible and ui.input_field.text==SCRIPT,"Reopening API setup preserves entered text")
	ui.show_workspace()
	check(ui.settings_host.get_child_count()==0,"Entering workspace detaches the settings request owner immediately")
	for frame in 4:await process_frame
	check(request_workers(client,"OpenAIModelDiscovery").is_empty(),"Deferred catalog discovery cannot start after leaving Setup")
	check((await fixture_requests()).size()==before_setup.size(),"Immediate Setup exit makes no provider requests before manual import")
	await exercise_manual_import(ui,client)
	var closed:={"value":false}
	ui.closed.connect(func():closed.value=true)
	ui.input_field.text="AW_DELAY. "+SCRIPT;ui.input_field.text_changed.emit();ui.submit()
	check(generation_jobs(client).size()==1,"Active generation awaits on a persistent client-owned job")
	await create_timer(.05).timeout
	button(ui,"Back to Menu").pressed.emit()
	check(closed.value and ui._closing and not ui.playback.audio.playing,"Back signals host and stops narration")
	ui.queue_free()
	await create_timer(.9).timeout
	check(client._http_requests.is_empty() and client.active_requests.is_empty(),"Leaving scene cancels pending owned HTTP work")
	check(generation_jobs(client).is_empty() and request_workers(client,"AnimationWorldGeneration").is_empty(),"Leaving scene releases both generation job and request capture after cancellation")
	for iteration in 3:
		var settings_page: Control=World.instantiate();root.add_child(settings_page);settings_page.build(host)
		var refresh:=button(settings_page,"Refresh models")
		check(is_instance_valid(refresh),"Repeated settings setup retains model refresh control")
		if is_instance_valid(refresh):refresh.pressed.emit()
		check(await until(func():return not client._http_requests.is_empty() and not request_workers(client,"OpenAIModelDiscovery").is_empty(),2.),"Repeated setup starts actual delayed model discovery")
		if iteration==0:
			settings_page.show_workspace()
			check(settings_page.settings_host.get_child_count()==0,"Entering workspace detaches an in-flight catalog request owner")
			check(await until(func():return client._http_requests.is_empty() and client.active_requests.is_empty() and request_workers(client,"OpenAIModelDiscovery").is_empty(),2.),"Entering workspace cancels in-flight catalog discovery and releases its worker")
		settings_page.queue_free()
		check(await until(func():return client._http_requests.is_empty() and client.active_requests.is_empty() and request_workers(client,"OpenAIModelDiscovery").is_empty(),2.),"Destroyed setup cancels HTTP and releases its model worker, iteration "+str(iteration+1))
	host.queue_free();await process_frame;await process_frame
	print("ANIMATION_WORLD_UI ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
