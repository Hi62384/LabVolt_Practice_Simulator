extends SceneTree
const Preferences=preload("res://scripts/campus/computers/desktop_preferences.gd")
var game: Node
var service: Node
var desktop: Control
func _initialize() -> void:call_deferred("run")
func enter(station: String) -> bool:
	var point: Vector3=service.stations[station].anchor
	game.player.global_position=point
	game.session.poses[1]={"position":point}
	if not service.stations[station].power.powered:
		service.request({"op":"power","station":station})
		await create_timer(1.8).timeout
	service.request({"op":"enter","station":station})
	return service.local_snapshot.get("station","")==station
func check(condition: bool,message: String) -> bool:
	if not condition:push_error(message);quit(1)
	return condition
func run() -> void:
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for i in 4:await process_frame
	var profile=game.electronics.profile
	profile.open("campus-preferences-isolation-test")
	game.school.local_identity=profile.data.dorm.owner
	game.session.online=false
	game.session.roster[1]={}
	service=game.computers
	desktop=game.computer_room_adapter.desktop
	var a:="commons_r0_c0"
	var b:="commons_r0_c1"
	# Seed a legacy profile-wide config to ensure it cannot leak into the new UI.
	var legacy_path: String="user://campus_os_%s.cfg"%str(game.school.local_identity).sha256_text().left(24)
	var cfg:=ConfigFile.new()
	cfg.set_value("desktop","wallpaper",7)
	cfg.set_value("desktop","style",2)
	if not check(cfg.save(legacy_path)==OK,"Legacy preference fixture failed"):return
	if not check(await enter(a),"Station A entry failed"):return
	if not check(desktop.wallpaper_choice==0 and desktop.style_choice==0,"Legacy preferences were loaded"):return
	var img:=Image.create_empty(64,32,false,Image.FORMAT_RGB8)
	img.fill(Color.CORNFLOWER_BLUE)
	desktop.wallpaper_choice=Preferences.CUSTOM_WALLPAPER
	desktop.wallpaper_image=Marshalls.raw_to_base64(img.save_jpg_to_buffer(.9))
	desktop.style_choice=1
	desktop.pinned_apps=["Calculator"]
	desktop.set_workstation_volume(a,61)
	desktop._save_os_preferences()
	if not check(service.local_snapshot.desktop_preferences.wallpaper==Preferences.CUSTOM_WALLPAPER,"Preferences not stored on A"):return
	desktop.request_close()
	if not check(await enter(b),"Station B entry failed"):return
	if not check(desktop.wallpaper_choice==0 and desktop.wallpaper_image.is_empty() and desktop.style_choice==0 and desktop.pinned_apps.is_empty() and desktop.workstation_volume(b)==35,"Preferences leaked to B"):return
	desktop.wallpaper_choice=6
	desktop._save_os_preferences()
	desktop.request_close()
	if not check(await enter(a),"Station A re-entry failed"):return
	if not check(desktop.wallpaper_choice==Preferences.CUSTOM_WALLPAPER and desktop.wallpaper_panel.texture.get_size()==Vector2(64,32) and desktop.style_choice==1 and desktop.pinned_apps==["Calculator"] and desktop.workstation_volume(a)==61,"Powered station lost its own settings"):return
	service.request({"op":"power","station":a})
	if not check(await enter(a),"Station A reboot failed"):return
	if not check(desktop.wallpaper_choice==0 and desktop.wallpaper_image.is_empty() and desktop.pinned_apps.is_empty() and desktop.workstation_volume(a)==35,"Station A retained preferences across power off"):return
	desktop.request_close()
	if not check(await enter(b),"Station B re-entry failed"):return
	if not check(desktop.wallpaper_choice==6,"Station A reboot changed B"):return
	service._reset()
	if not check(service.temporary_preferences.is_empty(),"Session reset retained temporary preferences"):return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_path))
	print("CAMPUS_PREFERENCES_ISOLATION PASS")
	game.queue_free();await process_frame;quit()
