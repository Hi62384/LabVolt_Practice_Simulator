extends SceneTree
## Real ENet host/guest/late-join paths, including loss of the receiver's cached
## baseline. Source/validation data remains in the authoritative host document.
const Fixtures=preload("res://tests/campus/academics/test_lecture_stage_network.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")
const Board=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const ROOM:="ety155_lecture"
var checks:=0
var host: Node
var guest: Node
var late: Node
var host_api: MultiplayerAPI
var guest_api: MultiplayerAPI
var late_api: MultiplayerAPI
var peer:=0
var port:=0
var activity: Dictionary={}
var report: Dictionary={}

func _initialize() -> void:call_deferred("run")
func check(condition: bool,message: String) -> bool:
	checks+=1
	if not condition:push_error(message);quit(1)
	return condition
func until(predicate: Callable) -> bool:
	var deadline:=Time.get_ticks_msec()+7000
	while Time.get_ticks_msec()<deadline:
		if predicate.call():return true
		await create_timer(.02).timeout
	return false
func current(node: Node,formal: bool=false) -> Dictionary:
	return node.school.teaching_stage().get("presentation_slide",{}) if formal else node.classes.public_classes.get(ROOM,{}).get("stage",{}).get("presentation_slide",{})
func current_note(node: Node,formal: bool=false) -> Dictionary:
	return node.school.teaching_stage().get("board_note",{}) if formal else node.classes.public_classes.get(ROOM,{}).get("stage",{}).get("board_note",{})
func write_target(target: String) -> void:
	var slide: Dictionary=activity.lecture_presentation_slide
	var element: Dictionary={}
	for candidate: Dictionary in slide.elements:
		if candidate.id==target:element=candidate;break
	var key:="transport-ink-"+target
	activity.lecture_board_note=Board.prepare_note(activity.get("lecture_board_note",{}),key,0,{"board_command":{"op":"draw","id":key,"group":"transport-annotations","text":element.text,"position":[1200,500]},"presentation_id":slide.id,"presentation_stage":slide.active_stage,"presentation_targets":[target],"presentation_replaces":target},Time.get_unix_time_from_system())
	activity.lecture_board_note.finish_at=Time.get_unix_time_from_system()-1.
func document(title: String="Current responds to voltage") -> Dictionary:
	var source:={"title":title,"layout":"diagram_focus","elements":[
		{"id":"flow","kind":"animation","scene":Content.flow_scene(),"persistent":true},
		{"id":"given","kind":"equation","text":"I = V / R","stage":0},
		{"id":"answer","kind":"equation","text":"I = 2 A","stage":1}],"beats":[
		{"id":"initial","narration":"Current equals voltage divided by resistance.","stage":0,"focus_ids":["given.V"],"reveal_ids":["flow","given"],"animation_commands":[{"target":"flow","command":{"op":"play"}}]},
		{"id":"result","narration":"The current is two amps.","stage":1,"focus_ids":["answer.I"],"reveal_ids":["answer"],"animation_commands":[{"target":"flow","command":{"op":"pause"}}]}]}
	var result:=Slide.compile(source,0)
	result.id="transport-document";result.segment=0;result.duration=0.;result.finish_at=Time.get_unix_time_from_system()
	result.original={"authoring_context":"private planning evidence ".repeat(400)}
	return result
func run() -> void:
	host=Fixtures.GameFixture.new();host.name="Host"
	guest=Fixtures.GameFixture.new();guest.name="Guest"
	root.add_child(host);root.add_child(guest)
	var server:=ENetMultiplayerPeer.new()
	port=51940+posmod(OS.get_process_id(),300)
	if not check(server.create_server(port,3)==OK,"Could not bind ENet transport fixture"):return
	var client:=ENetMultiplayerPeer.new()
	if not check(client.create_client("127.0.0.1",port)==OK,"Could not create ENet guest"):return
	host_api=MultiplayerAPI.create_default_interface();guest_api=MultiplayerAPI.create_default_interface()
	set_multiplayer(host_api,host.get_path());set_multiplayer(guest_api,guest.get_path())
	host_api.multiplayer_peer=server;guest_api.multiplayer_peer=client
	if not check(await until(func():return host_api.get_peers().size()==1),"ENet guest did not connect"):return
	peer=int(host_api.get_peers()[0]);host.session.roster[peer]={};host.session.poses[peer]={"position":Vector3.ZERO};host.school.identities[peer]="guest"
	var presentation:={"stages":[{"title":"Current","class_objective":"concept","text":"Charge flow","duration_seconds":30.}]}
	activity={"id":"transport-room","course":"ETY155","course_id":"ETY155","kind":"lecture","title":"Charge flow","phase":"lesson","week":1,"difficulty":0,"room":{"number":"M201","id":ROOM},"students":{"guest":{"peer":peer}},"teaching":presentation,"deadline":host.classes._now()+420.,"ai_teaching":true,"lecture_curriculum":"transport_fixture","lecture_segment":0,"_lecture_generation":3}
	var slide:=document()
	if not check(slide.get("ok",false),"Prepared transport slide failed validation: "+str(slide.get("errors",[]))):return
	if not check(Visuals.prepare_presentation(activity,slide,host.classes._now()) and Visuals.apply_presentation_beat(activity,0,host.classes._now()),"Authoritative playback could not start"):return
	write_target("given")
	host.classes.classes[ROOM]=activity;host.classes._publish()
	if not check(await until(func():return current(guest).has("elements")),"Initial prepared geometry did not reach actual guest"):return
	var received:=current(guest)
	if not check(received.references.has("answer.I") and received.animation_states.flow.has("scene"),"Reference or embedded animation geometry was lost"):return
	if not check(received.get("handwritten_ids",[])==["given"] and current_note(guest).objects[0].get("presentation_stage",-1)==0 and current_note(guest).objects[0].get("presentation_targets",[])==["given"],"First stroke checkpoint lost atomic handwriting suppression or annotation ownership"):return
	for forbidden in ["source_spec","original","narration","beats","part_beats","educational_validation","repair_errors","validation"]:
		if not check(not received.has(forbidden),"Host planning field leaked into renderer projection: "+forbidden):return
	if not check(activity.lecture_presentation_slide.has("original") and activity.lecture_presentation_slide.has("narration"),"Projection changed authoritative evidence"):return
	var cache: Dictionary=host.classes.presentation_geometry_cache[ROOM]
	var visible:=Board.visible_slide(activity,0)
	var full:=Board.project_slide(visible,Time.get_unix_time_from_system(),true,{},cache.geometry)
	var delta:=Board.project_slide(visible,Time.get_unix_time_from_system(),false,Board.slide_transport_receipt(full).scenes,cache.geometry)
	var before:=visible.duplicate(true);before.clock_at=Time.get_unix_time_from_system()
	report.legacy_slide_bytes=var_to_bytes(before).size();report.first_slide_bytes=var_to_bytes(full).size();report.repeat_slide_bytes=var_to_bytes(delta).size()
	if not check(not delta.has("elements") and not delta.animation_states.flow.has("scene") and report.repeat_slide_bytes<float(report.legacy_slide_bytes)*.2,"Repeated update resends prepared geometry"):return
	# A receiver-only marker proves that the actual RPC used its cached geometry.
	received.elements[0].receiver_marker=true
	Visuals.apply_presentation_beat(activity,1,host.classes._now());host.classes._publish()
	if not check(await until(func():return int(current(guest).get("beat_index",-1))==1),"Beat checkpoint did not reach the actual guest"):return
	if not check(current(guest).elements[0].get("receiver_marker",false) and current(guest).highlight_ids==["answer.I"] and current(guest).visible_ids.has("answer"),"Delta merge lost immutable geometry or precise focus"):return
	if not check(current(guest).get("handwritten_ids",[])==[] and not Board.annotation_visible(current_note(guest).objects[0],current(guest)),"Stage-only delta retained earlier ink or stale text suppression"):return
	write_target("answer");host.classes._publish()
	if not check(await until(func():return current(guest).get("handwritten_ids",[])==["answer"] and current_note(guest).get("objects",[]).size()==2),"Current-stage ink and complete history did not reach the guest together"):return
	if not check(current(guest).elements[0].get("receiver_marker",false),"Handwriting-only update resent immutable slide geometry"):return
	var model: RefCounted=activity.presentation_playbacks.flow
	var scene: Dictionary=model.scene.duplicate(true);scene.title="Updated live demonstration"
	if not check(model.load_scene(scene),"Scene revision fixture failed"):return
	host.classes._publish()
	if not check(await until(func():return current(guest).get("animation_states",{}).get("flow",{}).get("scene",{}).get("title","")==scene.title),"Changed embedded scene was incorrectly omitted"):return
	if not check(current(guest).elements[0].get("receiver_marker",false),"Animation-only edit rebuilt prepared geometry"):return
	activity.lecture_presentation_slide.duration=30.;activity.lecture_presentation_slide.finish_at=Time.get_unix_time_from_system()+30.
	activity.lecture_presentation_slide.hidden=true;Board.set_pause(activity,"transport",true,Time.get_unix_time_from_system());host.classes._publish()
	if not check(await until(func():return current(guest).has("paused_at") and current(guest).get("hidden",false)),"Hidden/paused checkpoint was not applied"):return
	activity.lecture_presentation_slide.erase("hidden");Board.set_pause(activity,"transport",false,Time.get_unix_time_from_system());host.classes._publish()
	if not check(await until(func():return not current(guest).has("paused_at") and not current(guest).get("hidden",false)),"Delta retained a cleared pause or visibility flag"):return
	guest.classes.public_classes[ROOM].stage.presentation_slide={};host.classes._publish()
	if not check(await until(func():return current(guest).has("elements") and not current(guest).elements[0].has("receiver_marker")),"Missing room baseline did not trigger a reliable full resync"):return
	if not check(host.classes.presentation_resync_at.has("send:%d:%s"%[peer,ROOM]),"Room cache recovery did not exercise its production RPC"):return
	host.session.poses[peer].position=Vector3(20,0,0);host.classes._publish()
	if not check(await until(func():return guest.classes.public_classes.get(ROOM,{}).get("stage",{}).is_empty()),"Leaving the room retained its geometry in the public stage"):return
	host.session.poses[peer].position=Vector3.ZERO;host.classes._publish()
	if not check(await until(func():return current(guest).has("elements")),"Room re-entry did not receive a new full baseline"):return
	var old_key:=str(current(guest)._geometry_key)
	activity.id="replacement-class";host.classes._publish()
	if not check(await until(func():return current(guest).get("_geometry_key",old_key)!=old_key),"A new class reused the previous class geometry key"):return
	old_key=str(current(guest)._geometry_key)
	var replacement:=document("Same identity, repaired content")
	if not check(Visuals.prepare_presentation(activity,replacement,host.classes._now()) and Visuals.apply_presentation_beat(activity,0,host.classes._now()),"Same-ID replacement failed"):return
	activity.lecture_board_note={};write_target("given")
	host.classes._publish()
	if not check(await until(func():return current(guest).get("title","")==replacement.title and current(guest).get("_geometry_key",old_key)!=old_key),"Same-ID repaired content did not invalidate cached geometry"):return
	late=Fixtures.GameFixture.new();late.name="Late";root.add_child(late)
	late_api=MultiplayerAPI.create_default_interface();set_multiplayer(late_api,late.get_path())
	var late_client:=ENetMultiplayerPeer.new();late_client.create_client("127.0.0.1",port);late_api.multiplayer_peer=late_client
	if not check(await until(func():return host_api.get_peers().size()==2),"Late joining ENet peer did not connect"):return
	var late_peer:=int(late_api.get_unique_id());host.session.roster[late_peer]={};host.session.poses[late_peer]={"position":Vector3.ZERO};host.school.identities[late_peer]="late"
	host.classes._publish()
	if not check(await until(func():return current(late).get("title","")==replacement.title and current(late).get("animation_states",{}).get("flow",{}).has("scene")),"Late join missed full geometry or current playback scene"):return
	if not check(current(late).get("handwritten_ids",[])==["given"] and current_note(late).objects[0].get("presentation_replaces","")=="given" and Board.annotation_visible(current_note(late).objects[0],current(late)),"Late join displayed both prepared text and owned handwritten replacement"):return
	var late_numerator:=Board.presentation_reference(current_note(late),current(late),"given.V",Time.get_unix_time_from_system())
	var late_denominator:=Board.presentation_reference(current_note(late),current(late),"given.R",Time.get_unix_time_from_system())
	if not check(late_numerator.get("exact",false) and late_denominator.get("exact",false) and late_numerator.rect.end.y<late_denominator.rect.position.y and late_denominator.rect==current_note(late).objects[0].presentation_reference_rects["given.R"],"Late join did not reconstruct the written fraction's precise numerator and denominator bounds"):return
	# Scheduled classes use the same checkpoint/geometry helpers over their
	# existing channel-4 school snapshot route, with independent sender caches.
	host.classes.classes.clear();host.classes._publish()
	host.school.mode="Class";host.school.phase="lesson";host.school.assessment_id="formal-transport";host.school.activity=activity;host.school.presentation=presentation;host.school.broadcast()
	if not check(await until(func():return current(guest,true).has("elements") and current(late,true).has("elements")),"Formal initial prepared slide did not reach both actual peers"):return
	current(guest,true).elements[0].receiver_marker=true
	Visuals.apply_presentation_beat(activity,1,host.classes._now());host.school.broadcast()
	if not check(await until(func():return int(current(guest,true).get("beat_index",-1))==1),"Formal beat delta did not arrive"):return
	if not check(current(guest,true).elements[0].get("receiver_marker",false),"Formal regular snapshot resent immutable geometry"):return
	if not check(current(guest,true).get("handwritten_ids",[])==[] and not Board.annotation_visible(current_note(guest,true).objects[0],current(guest,true)),"Formal stage delta retained an earlier handwritten target"):return
	write_target("answer");host.school.broadcast()
	if not check(await until(func():return current(guest,true).get("handwritten_ids",[])==["answer"] and current(late,true).get("handwritten_ids",[])==["answer"]),"Formal handwriting checkpoint did not reach both peers"):return
	activity.lecture_board_note=Board.prepare_note(activity.lecture_board_note,"transport-erase",0,{"type":"erase_board","object_ids":["transport-ink-answer"]},Time.get_unix_time_from_system())
	activity.lecture_board_note.finish_at=Time.get_unix_time_from_system()-1.;host.school.broadcast()
	if not check(await until(func():return current(guest,true).get("handwritten_ids",[])==[] and current(late,true).get("handwritten_ids",[])==[]),"Completed owned erasure did not restore prepared text on both peers"):return
	guest.school.presentation.stages[0].presentation_slide={};host.school.broadcast()
	if not check(await until(func():return current(guest,true).has("elements") and not current(guest,true).elements[0].has("receiver_marker")),"Formal missing baseline did not recover"):return
	if not check(host.school.presentation_resync_at.has(peer),"Formal baseline recovery bypassed the production request RPC"):return
	var fresh: Dictionary=host.school._public_state(peer)
	if not check(fresh.presentation.stages[0].presentation_slide.has("elements"),"Explicit public snapshot must remain self-contained"):return
	var bad:=delta.duplicate(true);bad._geometry_key="other-class"
	if not check(Board.receive_slide(bad,Time.get_unix_time_from_system(),full).is_empty(),"Mismatched checkpoint silently reused another geometry baseline"):return
	var received_skew:=Board.receive_slide(full,Time.get_unix_time_from_system()-120.)
	if not check(received_skew._received_at<received_skew.clock_at-110. and received_skew.animation_states.flow.time==full.animation_states.flow.time,"Clock-skew normalization changed the authoritative animation checkpoint"):return
	report.checks=checks;report.scope="Actual ENet room/formal snapshots, three peers in one SceneTree; no Main or provider"
	print("PRESENTATION_TRANSPORT PASS ",JSON.stringify(report))
	host_api.multiplayer_peer.close();guest_api.multiplayer_peer.close();late_api.multiplayer_peer.close()
	host.queue_free();guest.queue_free();late.queue_free();await process_frame;quit(0)
