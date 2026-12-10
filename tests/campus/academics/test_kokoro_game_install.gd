extends SceneTree
## Windows fresh-profile end-to-end: select in actual settings, install using
## the game's embedded resources (not launcher/Python environment), reopen,
## verify and reuse. The next CI process exercises real provider synthesis.
const Settings=preload("res://scripts/campus/ui/openai_settings.gd")
const Provider=preload("res://scripts/campus/academics/kokoro_speech_provider.gd")
const Bridge=preload("res://scripts/campus/academics/KokoroInstallBridge.cs")

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> bool:
	if condition:return true
	printerr("FAIL KOKORO_GAME_INSTALL: "+message)
	quit(1)
	return false

func open_panel() -> Control:
	var panel:=Settings.new()
	root.add_child(panel)
	panel._build_local_voice_settings()
	return panel

func run() -> void:
	var bridge=Bridge.new()
	if not check(bridge.Supported(),"Windows x64 required"):return
	for key: String in Provider.RUNTIME_ENV:
		OS.unset_environment(str(Provider.RUNTIME_ENV[key]))
	if not check(not Provider.assets_available(),"fresh runtime required"):return
	# An incomplete install must not be mistaken for an activated runtime.
	var fixture:="user://kokoro_unready_fixture"
	DirAccess.make_dir_recursive_absolute(fixture)
	for key: String in Provider.RUNTIME_FILES:
		var file:=FileAccess.open(fixture.path_join(str(Provider.RUNTIME_FILES[key])),FileAccess.WRITE)
		file.store_string("fixture")
		file.close()
	if not check(Provider.managed_runtime_paths(fixture).is_empty(),"missing ready marker accepted"):return
	var marker:=FileAccess.open(fixture.path_join("ready"),FileAccess.WRITE)
	marker.store_string(Provider.RUNTIME_VERSION);marker.close()
	if not check(Provider.managed_runtime_paths(fixture).is_empty(),"missing runtime dependency accepted"):return
	for filename: String in DirAccess.get_files_at(fixture):DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture.path_join(filename)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture))
	var panel:=open_panel()
	var mode:=panel.find_children("*","OptionButton",true,false)[0] as OptionButton
	mode.select(1)
	mode.item_selected.emit(1)
	if not check(Provider.selected() and not bool(Provider.preferences().paid_fallback),"local choice or fallback policy not saved"):return
	if not check(bridge.GetStatus().state=="running","selecting Kokoro did not start installation"):return
	var first_installer: WeakRef=weakref(panel.local_installer)
	panel.queue_free()
	await process_frame
	if not check(first_installer.get_ref()==null,"closed panel retained installer bridge"):return
	panel=open_panel()
	if not check((panel.find_children("*","OptionButton",true,false)[0] as OptionButton).selected==1,"local choice lost on reopen"):return
	if not check(bridge.StartInstall(),"duplicate start should attach to current operation"):return
	var deadline:=Time.get_ticks_msec()+600000
	var previous:=""
	while Time.get_ticks_msec()<deadline:
		var snapshot: Dictionary=bridge.GetStatus()
		var state:=str(snapshot.state)
		if str(snapshot.message)!=previous:
			previous=str(snapshot.message)
			print("KOKORO_INSTALL_PROGRESS ",snapshot.progress," ",previous)
		if state=="complete":break
		if not check(state=="running","installation failed: "+str(snapshot.message)):return
		await create_timer(.25,true,false,true).timeout
	if not check(bridge.GetStatus().state=="complete" and Provider.assets_available(),"install did not activate runtime"):return
	var paths:=Provider.runtime_paths()
	if not check(str(paths.model).ends_with("kokoro-v1.0.onnx"),"direct launch model path invalid"):return
	var report:=Provider.managed_runtime_directory().path_join("performance.json")
	var timestamp:=FileAccess.get_modified_time(report)
	if not check(timestamp>0,"real self-test report missing"):return
	if not check(bridge.StartInstall(),"reuse request failed"):return
	deadline=Time.get_ticks_msec()+15000
	while bridge.GetStatus().state=="running" and Time.get_ticks_msec()<deadline:
		await create_timer(.1,true,false,true).timeout
	if not check(bridge.GetStatus().state=="complete" and FileAccess.get_modified_time(report)==timestamp,"already-installed runtime was not reused"):return
	var reopened_installer: WeakRef=weakref(panel.local_installer)
	panel.queue_free()
	await process_frame
	if not check(reopened_installer.get_ref()==null,"reopened panel retained installer bridge"):return
	var bridge_ref: WeakRef=weakref(bridge)
	bridge.Release()
	bridge=null
	if not check(bridge_ref.get_ref()==null,"test's independent bridge was not released"):return
	print("KOKORO_GAME_INSTALL PASS")
	quit()
