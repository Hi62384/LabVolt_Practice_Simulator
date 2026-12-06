extends SceneTree
## Real workbench scene + shared API settings with an isolated host service.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const World=preload("res://scenes/AnimationWorld.tscn")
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
	await capture("animation-world-setup-1280")
	button(ui,"Enter Animation World").pressed.emit()
	for index in 3:await process_frame
	check(ui.workspace.visible and not ui.setup_page.visible,"Enter opens input and preview")
	check(fully_visible(ui.submit_button) and fully_visible(ui.stop_button),"Submit and Stop remain above the fold at 1280 by 720")
	check(ui.submit_button.disabled and is_equal_approx(ui.speed.value,.85),"No-credential Submit disabled; slower voice default applied")
	check(ui.mode_choice.get_item_metadata(0)=="segment" and ui.mode_choice.get_item_metadata(1)=="topic","Exact script and arbitrary topic modes exposed")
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
	check(ui.progress_panel.visible and not ui.renderer.visible and "Narration" in ui.progress_body.text,"Active preview immediately shows readable progress and input narration")
	for label in ["AC example","Any-topic example"]:
		var example:=button(ui,label)
		check(is_instance_valid(example) and example.disabled,"Example button locked while generation is active: "+label)
		if is_instance_valid(example):example.pressed.emit()
	check(ui.input_field.text==SCRIPT and ui.mode_choice.get_selected_metadata()=="segment","Programmatic example activation cannot change a running request's visible input")
	check(await until(func():return ui.playback.state=="playing"),"Submitted text generates and plays in UI")
	check(ui.renderer.visible and not ui.empty_preview.visible and not ui.progress_panel.visible and not ui.subtitle.text.is_empty(),"Actual compiled renderer replaces progress panel for playback")
	check("Planned visuals" in ui.progress_body.text and "Accuracy review passed" in ui.progress_body.text,"Actual draft and review progress are retained")
	ui.pause_button.pressed.emit()
	check(ui.playback.state=="paused" and ui.pause_button.text=="Resume","UI Pause switches synchronized playback and label")
	await capture("animation-world-preview-1280")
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
	check(report.generation.diagnostics.requests.size()==2 and report.playback.completed_audio_seconds>0.,"Report contains model requests plus actual audio evidence")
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
	check(fully_visible(ui.preview_warning) and fully_visible(ui.pause_button),"Rejected preview warning and playback controls fit the small window")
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
	for frame in 4:await process_frame
	check(ui.progress_panel.visible and not ui.renderer.visible and not ui.preview_warning.visible and ui.progress_elapsed.autowrap_mode==TextServer.AUTOWRAP_OFF and ui.progress_elapsed.size.x>=86.,"Unrenderable failure shows readable progress and single-line timer")
	check(is_zero_approx(ui.progress_body.get_v_scroll_bar().value),"Failure details scroll to their beginning")
	await capture("animation-world-failure-1280")
	ui.input_field.text=SCRIPT;ui.input_field.text_changed.emit()
	ui.show_setup()
	check(ui.setup_page.visible and ui.input_field.text==SCRIPT,"Reopening API setup preserves entered text")
	ui.show_workspace()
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
		settings_page.queue_free()
		check(await until(func():return client._http_requests.is_empty() and client.active_requests.is_empty() and request_workers(client,"OpenAIModelDiscovery").is_empty(),2.),"Destroyed setup cancels HTTP and releases its model worker, iteration "+str(iteration+1))
	host.queue_free();await process_frame;await process_frame
	print("ANIMATION_WORLD_UI ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
