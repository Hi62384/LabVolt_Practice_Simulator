extends SceneTree
const Archive=preload("res://scripts/campus/computers/usb_archive.gd")
const Drive=preload("res://scripts/campus/computers/device_filesystem.gd")
const Chats=preload("res://scripts/campus/ai/assistant_chat_store.gd")
var game: Node
var service: Node
func _initialize() -> void:call_deferred("run")
func move(station: String) -> void:
	var point: Vector3=service.stations[station].anchor
	game.player.global_position=point
	game.session.poses[1]={"position":point}
func mount(station: String,usb: String) -> bool:
	move(station)
	game.hotbar._sync_dorm_items()
	for index in game.hotbar.slots.size():
		if game.hotbar.slots[index].get("id","")==usb:game.hotbar.active=index
	service.request({"op":"usb_port","station":station})
	if service.stations[station].power.usb.is_empty():return false
	service.request({"op":"power","station":station})
	await create_timer(1.8).timeout
	service.request({"op":"enter","station":station})
	return service.local_snapshot.has("usb_storage")
func check(condition: bool,message: String) -> bool:
	if not condition:push_error(message);quit(1)
	return condition
func run() -> void:
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for i in 4:await process_frame
	var profile=game.electronics.profile
	profile.open("campus-assistant-sync-test")
	game.school.local_identity=profile.data.dorm.owner
	var owner: String=game.school.local_identity
	profile.data.dollars=10000
	var usb:=Crypto.new().generate_random_bytes(16).hex_encode()
	var phone:=Crypto.new().generate_random_bytes(16).hex_encode()
	profile.buy_usb(8,6,usb)
	profile.buy_smartphone("basic",6,phone)
	if not check(profile.data.dorm.usb_drives.has(usb) and profile.data.dorm.smartphones.has(phone),"Device purchases failed"):return
	if not check(Archive.save(owner,usb,"USB drive",8,Drive.new(8*1024*1024))==OK,"USB archive setup failed"):return
	game.session.online=false
	game.session.roster[1]={}
	service=game.computers
	var assistant: Node=game.browser_assistant
	var a:="commons_r0_c0"
	var b:="commons_r0_c1"
	if not check(await mount(a,usb),"USB mount A failed"):return
	var state: Dictionary=assistant.chat_history("computer",a,str(service.local_snapshot.lease))
	if not check(state.get("owner","")==owner,"Missing computer chat store"):return
	var first:=Crypto.new().generate_random_bytes(16).hex_encode()
	state.chats[first]={"title":"Circuits","updated":Chats.stamp({}),"messages":[{"role":"user","text":"What is voltage?","files":[],"attachments":[]},{"role":"assistant","text":"A file","files":[{"name":"lesson.txt","text":"Voltage"}],"attachments":[]}]}
	if not check(assistant.save_chat_history("computer",a,str(service.local_snapshot.lease),state),"Computer save failed"):return
	assistant.flush_chat_history()
	await create_timer(.3).timeout
	var loaded: Dictionary=Archive.load(owner,usb,8)
	if not check(not loaded.has("error") and Chats.read_drive(loaded.drive,owner).get("chats",{}).has(first),"USB did not persist chat"):return
	if not check(not service.local_snapshot.get("files",{}).has(Chats.PATH) and not service.local_snapshot.get("binary_files",{}).has(Chats.PATH),"Private metadata exposed in Files"):return
	if not check(Chats.read_phone(owner,phone).get("chats",{}).has(first),"Phone did not receive computer chat"):return
	var pdf: PackedByteArray="%PDF-1.7\nExport fixture".to_ascii_buffer()
	service.last_request.erase(1)
	service.request({"op":"download","lease":service.local_snapshot.lease,"revision":service.local_snapshot.revision,"name":"fixture.pdf","bytes":pdf})
	var received: Array=[]
	service.export_file_opened.connect(func(token: String,path: String,bytes: PackedByteArray):received.append([token,path,bytes]))
	var token:=Crypto.new().generate_random_bytes(16).hex_encode()
	service.request({"op":"export_read","lease":service.local_snapshot.lease,"revision":service.local_snapshot.revision,"path":"Downloads/fixture.pdf","size":pdf.size(),"token":token})
	if not check(received.size()==1 and received[0][2]==pdf,"USB binary export changed file bytes"):return
	service.request({"op":"export_read","lease":service.local_snapshot.lease,"revision":service.local_snapshot.revision,"path":Chats.PATH,"size":1,"token":token})
	if not check(received.size()==1,"Export leaked private chat metadata"):return
	service.request({"op":"power","station":a})
	service.request({"op":"usb_port","station":a})
	if not check(service.stations[a].power.usb.is_empty(),"USB removal failed"):return
	var phone_state: Dictionary=assistant.chat_history("phone",phone,phone)
	var second:=Crypto.new().generate_random_bytes(16).hex_encode()
	phone_state.chats[second]={"title":"Math","updated":Chats.stamp({}),"messages":[{"role":"user","text":"What is a derivative?","files":[],"attachments":[]}]}
	if not check(assistant.save_chat_history("phone",phone,phone,phone_state),"Phone-only chat save failed"):return
	if not check(await mount(b,usb),"USB mount B failed"):return
	assistant._sync_current_usb()
	assistant.flush_chat_history()
	await create_timer(.3).timeout
	loaded=Archive.load(owner,usb,8)
	var synced: Dictionary=Chats.read_drive(loaded.drive,owner)
	if not check(synced.chats.has(first) and synced.chats.has(second),"Phone/USB history did not merge on B"):return
	if not check(Chats.read_drive(loaded.drive,"f".repeat(48)).is_empty(),"Wrong owner read private chat"):return
	var reopened: Dictionary=assistant.chat_history("computer",b,str(service.local_snapshot.lease))
	reopened.chats[first].deleted=true
	reopened.chats[first].messages=[]
	reopened.chats[first].updated=Chats.stamp(reopened.chats[first])
	if not check(assistant.save_chat_history("computer",b,str(service.local_snapshot.lease),reopened),"Delete chat failed"):return
	assistant.flush_chat_history()
	await create_timer(.3).timeout
	loaded=Archive.load(owner,usb,8)
	if not check(Chats.read_drive(loaded.drive,owner).chats[first].deleted and Chats.read_phone(owner,phone).chats[first].deleted,"Deletion did not sync to both devices"):return
	print("CAMPUS_CHAT_SYNC PASS")
	game.queue_free();await process_frame;quit()
