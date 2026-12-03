extends SceneTree
## Exercise the production presentation projection with actual ENet delivery.
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const Board=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
var checks:=0

class Receiver extends Node:
	const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
	var slide: Dictionary={}
	var packets:=0
	@rpc("authority","call_remote","reliable")
	func checkpoint(data: Dictionary) -> void:
		slide=State.receive_slide(data,Time.get_unix_time_from_system(),slide)
		packets+=1

func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:push_error(message);quit(1);assert(value,message)
func wait_until(predicate: Callable) -> bool:
	var until:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<until:
		if predicate.call():return true
		await create_timer(.02).timeout
	return false

func run() -> void:
	var scene:={"version":1,"title":"Charge passing a detector","duration":30.,"parameters":{"rate":[.25,0.,2.]},"objects":[
		{"id":"carriers","type":"particles","x":120.,"y":180.,"points":[[0.,0.],[240.,0.],[240.,160.],[0.,160.]],"motion":"flow","count":8,"carrier":"packet","bindings":{"rate":"rate"}},
		{"id":"readout","type":"value","x":490.,"y":300.,"width":360.,"text":"Measured charge","unit":"C","bindings":{"value":"charge"}}],"measurements":[
		{"id":"charge","type":"crossings","source":"carriers","at":.5,"start":0.,"end":20.,"direction":"net","weight":.25,"unit":"C"}]}
	var source:={"title":"Measure the charge","layout":"diagram_focus","elements":[{"id":"demo","kind":"animation","scene":scene}],"beats":[
		{"id":"observe","narration":"Watch the illustrative packets pass the marked point. The counter measures their charge.","focus_ids":["demo.carriers","demo.readout"],"reveal_ids":["demo"],"animation_commands":[{"target":"demo","command":{"op":"play"}}]}]}
	var slide:=Slides.compile(source,0);slide.id="measured-network";slide.segment=0
	check(slide.ok,"Measured presentation compiles: "+str(slide.get("errors",[])))
	var activity:={"phase":"lesson","lecture_board_note":{"id":"original_ink","objects":[]}}
	check(Visuals.prepare_presentation(activity,slide,100.),"Measured presentation prepares")
	check(Visuals.apply_presentation_beat(activity,0,100.),"First measured beat activates")
	var model: RefCounted=activity.presentation_playbacks.demo
	model.seek(2.)
	var host:=Node.new();host.name="MeasuredHost";root.add_child(host)
	var guest:=Node.new();guest.name="MeasuredGuest";root.add_child(guest)
	var sender:=Receiver.new();sender.name="Transport";host.add_child(sender)
	var receiver:=Receiver.new();receiver.name="Transport";guest.add_child(receiver)
	var server:=ENetMultiplayerPeer.new();var client:=ENetMultiplayerPeer.new()
	var port:=43200+posmod(OS.get_process_id(),1000)
	check(server.create_server(port,2)==OK,"ENet server binds")
	check(client.create_client("127.0.0.1",port)==OK,"ENet client starts")
	var host_api:=MultiplayerAPI.create_default_interface();var guest_api:=MultiplayerAPI.create_default_interface()
	set_multiplayer(host_api,host.get_path());set_multiplayer(guest_api,guest.get_path())
	host_api.multiplayer_peer=server;guest_api.multiplayer_peer=client
	check(await wait_until(func():return host_api.get_peers().size()==1),"ENet peer connects")
	var peer:=int(host_api.get_peers()[0])
	var visible:=Board.visible_slide(activity,0)
	var transport:=Board.prepare_slide_transport(visible,"measured-session")
	var packet:=Board.project_slide(visible,100.,true,{},transport.geometry)
	sender.checkpoint.rpc_id(peer,packet)
	check(await wait_until(func():return receiver.packets==1),"Full measured snapshot arrives")
	var viewer:=Playback.new()
	check(viewer.restore_checkpoint(receiver.slide.animation_states.demo),"Viewer restores full measurement state")
	check(viewer.measurements.charge==1.,"Guest sees the four actual 0.25-C packet crossings")
	check(model.command({"op":"parameter","id":"rate","value":.5}),"Host changes flow without resetting counter")
	model.advance(1.)
	var receipt:=Board.slide_transport_receipt(receiver.slide)
	packet=Board.project_slide(Board.visible_slide(activity,0),101.,false,receipt.scenes,transport.geometry)
	check(packet.animation_states.demo.has("scene"),"Parameter revision includes changed scene definitions")
	sender.checkpoint.rpc_id(peer,packet)
	check(await wait_until(func():return receiver.packets==2),"Changed flow checkpoint arrives")
	check(viewer.restore_checkpoint(receiver.slide.animation_states.demo),"Viewer restores piecewise flow history")
	check(viewer.measurements.charge==2. and viewer.motion_history.carriers.size()==2,"Prior charge is preserved after networked rate change")
	model.advance(1.)
	receipt=Board.slide_transport_receipt(receiver.slide)
	packet=Board.project_slide(Board.visible_slide(activity,0),102.,false,receipt.scenes,transport.geometry)
	check(not packet.animation_states.demo.has("scene") and packet.animation_states.demo.has("motion_history"),"Compact delta retains measurement history without retransmitting geometry")
	sender.checkpoint.rpc_id(peer,packet)
	check(await wait_until(func():return receiver.packets==3),"Compact measurement delta arrives")
	check(viewer.restore_checkpoint(receiver.slide.animation_states.demo),"Viewer reconstructs measured delta using cached geometry")
	check(viewer.measurements.charge==3. and viewer.particle_samples(viewer.objects.carriers)==model.particle_samples(model.objects.carriers),"Network viewer matches host count and every carrier position")
	var saved:=Visuals.presentation_checkpoint(activity)
	activity.question_visual_transaction={"phase":"answer"}
	Visuals.advance(activity,200.,true)
	check(model.measurements.charge==3.,"Question freezes measured demonstration")
	activity.erase("question_visual_transaction")
	check(Visuals.restore_presentation_checkpoint(activity,saved,200.),"Question resumes exact measured state")
	var restored: RefCounted=activity.presentation_playbacks.demo
	check(restored.measurements.charge==3. and restored.clock==4. and restored.motion_history.carriers.size()==2,"Restoration preserves clock and historical rate segments")
	var late:=Playback.new()
	var full:=Board.project_slide(Board.visible_slide(activity,0),200.)
	check(late.restore_checkpoint(full.animation_states.demo) and late.measurements.charge==3.,"Late join checkpoint includes all measurement history")
	print("MEASUREMENT_TRANSPORT PASS ",JSON.stringify({"checks":checks,"delta_bytes":var_to_bytes(packet).size(),"full_bytes":var_to_bytes(full).size(),"charge_C":restored.measurements.charge,"scope":"Production slide projections over real two-peer ENet, plus question and late-join checkpoint restoration"}))
	host_api.multiplayer_peer.close();guest_api.multiplayer_peer.close()
	host.queue_free();guest.queue_free();await process_frame;quit()
