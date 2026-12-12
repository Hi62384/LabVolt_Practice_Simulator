extends SceneTree
## Production world RPCs over real ENet, with a small fixture replacing only
## the campus and inventory storage. Host input validation is not mocked.
const World=preload("res://scripts/campus/facilities/circuit_studio/invention_world.gd")
const Examples=preload("res://scripts/campus/facilities/circuit_studio/precision_examples.gd")
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Model=preload("res://scripts/campus/facilities/circuit_studio/assembly_model.gd")
const Board=preload("res://scripts/breadboard_model.gd")
const PhysicalView=preload("res://scripts/campus/facilities/circuit_studio/precision_world_view.gd")
const LivePanel=preload("res://scripts/campus/facilities/circuit_studio/precision_live_panel.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Settings=preload("res://scripts/electronics/component_values/invention_settings.gd")

class TestSession extends Node:
	var online:=true
	var roster: Dictionary={}
	var poses: Dictionary={}
	signal restarted
	signal roster_changed
	func connected_peers() -> Array:return Array(multiplayer.get_peers())

# Only storage is substituted, as with the existing world fixture.
# The host's actual settings validator is used for every update.
class TestInventory extends RefCounted:
	var accounts: Dictionary={}
	var fail_save:=false
	func save_invention_passives(peer: int,updates: Array) -> String:
		if fail_save:return "Fixture storage unavailable"
		if not accounts.has(peer):return "Profile not bound"
		return Settings.apply_updates(accounts[peer],updates)

class TestGame extends Node3D:
	var session:=TestSession.new()
	var player:=Node3D.new()
	var front: Dictionary={"in_game":true}
	var ui: Node
	var invention_world: Node
	var electronics_trade: Dictionary={}
	func release_mouse() -> void:pass
	func capture() -> void:pass

class TestWorld extends World:
	var accounts: Dictionary={}
	var result:=""
	var peer_positions: Dictionary={}
	var sent_motion: Dictionary={}
	func _profile(peer: int) -> Dictionary:return accounts.get(peer,{})
	func _pose(peer: int) -> Vector3:return peer_positions.get(peer,Vector3.ZERO)
	func _placement(_pose: Vector3,_peer: int,_bounds: Dictionary) -> Vector3:return Vector3.ZERO
	func _placement_result(_peer: int,message: String) -> void:result=message
	func notice(_message: String) -> void:pass
	func _send_motion(peer: int,updates: Dictionary) -> void:
		sent_motion[peer]=updates.duplicate(true)
		super._send_motion(peer,updates)

var failures: Array=[]
var checks:=0
var apis: Array=[]
var worlds: Array=[]

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures.append(label);push_error(label)

func _initialize() -> void:call_deferred("run")

func peer(transport: ENetMultiplayerPeer) -> TestWorld:
	var game:=TestGame.new();root.add_child(game)
	var api:=SceneMultiplayer.new();set_multiplayer(api,game.get_path());api.multiplayer_peer=transport;apis.append(api)
	game.add_child(game.session);game.add_child(game.player)
	var world:=TestWorld.new();world.name="InventionWorld";game.add_child(world);game.invention_world=world;world.build(game)
	world.set_process(false);world.set_physics_process(false);worlds.append(world)
	return world

func wait_for(condition: Callable) -> bool:
	var deadline:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<deadline:
		for api in apis:api.poll()
		if condition.call():return true
		await create_timer(.005).timeout
	return false

func run() -> void:
	multiplayer_poll=false
	var server:=ENetMultiplayerPeer.new()
	var opened:=server.create_server(29837,3)
	check(opened==OK,"real ENet server opens")
	if opened!=OK:quit(1);return
	var host:=peer(server)
	var client_transport:=ENetMultiplayerPeer.new();client_transport.create_client("127.0.0.1",29837)
	var client:=peer(client_transport)
	check(await wait_for(func():return host.game.session.connected_peers().size()==1),"client connects to production RPC tree")
	var client_id:=client.multiplayer.get_unique_id()
	for world in worlds:world.game.session.roster={1:{},client_id:{}}
	var design:=Examples.make("wired_motor")
	check(P.validate(design).is_empty(),"world fixture is a valid wired invention")
	host.accounts={1:{"inventions":{"inv:test":design},"invention_copies":{"inv:test":1}},client_id:{"inventions":{},"invention_copies":{}}}
	host._apply(1,{"op":"place","id":"inv:test"})
	check(host.result=="Invention placed successfully.","host deploys actual precision runtime: "+host.result)
	if host.placed.is_empty():quit(1);return
	var key: String=host.placed.keys()[0]
	check(await wait_for(func():return client.placed.has(key)),"precision structure synchronizes to client")
	check(host.precision_simulators.size()==1 and client.precision_simulators.is_empty(),"only host owns physical simulation")
	var switch_id:="";var motor_id:=""
	for part in design.parts:
		if part.type=="dc_motor":motor_id=part.id
		elif part.type=="electrical" and part.parameters.catalog_id=="toggle":switch_id=part.id
	client.request_precision_input(key,switch_id,{"toggle":true})
	for i in 10:
		for api in apis:api.poll()
		await create_timer(.005).timeout
	check(not host.precision_simulators[key].snapshot().inputs[switch_id].state.pressed,"nonowner cannot change protected invention inputs")
	host.request_precision_input(key,switch_id,{"toggle":true})
	for i in 12:host._physics_process(.01)
	check(float(host.precision_simulators[key].snapshot().measurements[motor_id].rpm)>0.0,"host wires drive real motor current and rotation")
	check(await wait_for(func():return float(client.placed[key].get("precision_motion",{}).get("time",0.0))>.05),"bounded motion packet synchronizes mechanical time")
	check(float(client.placed[key].precision_motion.measurements[motor_id].rpm)>0.0,"client receives genuine simulation measurements")
	var view:=client._create_view(key,client.placed[key])
	check(view.nodes.size()==design.parts.size() and view.routes.size()==design.wires.size(),"deployed 3D art includes components and real wire routes")
	var instance: int=view.nodes[motor_id].get_instance_id()
	view.update_state(client.placed[key].precision_motion)
	check(view.shapes[motor_id].shape is ConcavePolygonShape3D,"Deployed motor uses actual casing collision rather than a full rectangular box")
	check(view.moving_shapes.has(motor_id),"Exposed rotating shaft has a separate physical collision shape")
	check(view.nodes[motor_id].get_instance_id()==instance,"world state changes preserve render resources")
	view.queue_free()
	var panel:=preload("res://scripts/campus/facilities/circuit_studio/precision_live_panel.gd").new()
	host.add_child(panel);panel.open_invention(host.game,key);panel.selected=motor_id;panel._refresh()
	check("rpm" in panel.measurements.text and "V" in panel.measurements.text,"deployed input panel renders real units and numeric measurements")
	check(host.precision_simulators.size()==1,"opening live panel reuses authoritative runtime")
	panel._close()
	var coil_design:=Examples.make("custom_motor")
	var coil_id:=""
	for part in coil_design.parts:
		if part.type=="coil":coil_id=part.id
	var coil_view:=host._create_view("rotor-regression",{"precision":coil_design,"name":coil_design.name,"position":Vector3.ZERO})
	coil_view.update_state({"measurements":{coil_id:{"angle":.75}}})
	check(is_zero_approx(coil_view.nodes[coil_id].get_node("Rotor").rotation.y),"world winding is not rotated twice when its whole part pose rotates")
	coil_view.queue_free()
	await nested_inputs(host,client)

	var late_transport:=ENetMultiplayerPeer.new();late_transport.create_client("127.0.0.1",29837)
	var late:=peer(late_transport)
	check(await wait_for(func():return host.game.session.connected_peers().size()==2),"late peer connects")
	var late_id:=late.multiplayer.get_unique_id()
	for world in worlds:world.game.session.roster[late_id]={}
	host._sync()
	check(await wait_for(func():return late.placed.has(key)),"late join receives current geometry, wires and state")
	check(float(late.placed[key].precision_motion.time)>.05,"late join starts at authoritative simulation time")
	await motion_deltas(host,client,late)
	var private_design:=Examples.make("pcb")
	private_design.parts.append(E.make_part("lv_mcu",Vector3(.24,.03,.15)))
	private_design.parts.back().parameters.firmware="write D0 1\nhalt"
	var record: Dictionary={"owner":1,"parts":private_design.parts,"precision":private_design}
	var public_record:=World._public_item(record,client_id)
	check(not public_record.precision.parts.back().parameters.has("firmware"),"nearby peers never receive another owner's firmware source")
	var private_id: String=private_design.definitions.keys()[0]
	check(not public_record.precision.definitions[private_id].has("parts"),"public custom package hides its internal circuit netlist")
	check(World._public_item(record,1).precision==private_design,"owner retains the exact private revision")
	var encoded:=var_to_bytes({"kind":"motion","payload":{key:{"angle":.75}}})
	var half:=int(encoded.size()/2)
	client.receive_precision_chunk(101,1,2,encoded.slice(half))
	check(float(client.placed[key].angle)!=.75,"partial transfer never changes structural state")
	client.receive_precision_chunk(101,0,2,encoded.slice(0,half))
	check(is_equal_approx(float(client.placed[key].angle),.75),"chunked transfer reassembles atomically out of order")
	client.receive_precision_chunk(102,0,65,PackedByteArray())
	check(not client.precision_transfers.has(102),"oversized transfer is rejected")
	# An authorized near-limit blueprint must serialize once, not duplicate
	# its firmware-bearing parts through compatibility fields.
	var large:=P.empty("Transfer boundary")
	large.parts=[]
	var program:="#"+"x".repeat(8139)+"\nhalt"
	for i in 120:
		var controller:=E.make_part("lv_mcu",Vector3(float(i%20)*.05,.05,float(i/20)*.05))
		controller.parameters.firmware=program
		large.parts.append(controller)
	large.parts.push_front(P.block("aluminum",Vector3(.475,.02,.125),Vector3(1,.04,.3)))
	large=P.with_contacts(large)
	check(P.validate(large).is_empty() and var_to_bytes(large).size()>1000000,"near-limit transfer fixture is a valid precision blueprint")
	var large_row: Dictionary={"owner":client_id,"parts":large.parts,"precision":large,"precision_inputs":{},"precision_motion":{"measurements":{},"poses":{},"inputs":{}},"angle":0.0}
	for part in large.parts:
		large_row.precision_motion.poses[part.id]=[part.position,part.rotation]
		large_row.precision_motion.measurements[part.id]={"voltage":0.0,"current":0.0,"power":0.0,"device_state":{},"native_state":{}}
	var compact:=World._wire_item(large_row,client_id)
	check(not compact.has("parts") and large_row.has("parts"),"wire representation removes duplicate parts without mutating host record")
	check(var_to_bytes({"kind":"structure","payload":{"boundary":compact}}).size()<World.MAX_PRECISION_TRANSFER_BYTES,"maximum blueprint fits a bounded structure transfer")
	check(host._send_large(client_id,"structure",{"boundary":compact}),"large valid structure queues successfully")
	check(await wait_for(func():return client.placed.has("boundary")),"large owner blueprint arrives over actual ENet chunks")
	if client.placed.has("boundary"):
		check(client.placed.boundary.precision==large and client.placed.boundary.parts==large.parts,"receiver restores compatibility aliases and exact private revision")
		client.placed.erase("boundary")
	var aggregate: Dictionary={}
	for i in 3:
		var motion_key:="motion-%d"%i
		client.placed[motion_key]={"angle":0.0}
		aggregate[motion_key]={"angle":float(i+1),"transport_fixture":"x".repeat(740000)}
	check(var_to_bytes(aggregate).size()>World.MAX_PRECISION_TRANSFER_BYTES,"motion stress fixture exceeds one aggregate transfer")
	host._send_motion(client_id,aggregate)
	check(await wait_for(func():return client.placed["motion-2"].angle==3.0),"motion is partitioned by invention rather than dropped at aggregate cap")
	for i in 3:client.placed.erase("motion-%d"%i)
	host._apply(client_id,{"op":"pickup","key":key})
	check(host.placed.has(key),"nonowner cannot retrieve protected invention")
	var runtime: RefCounted=host.precision_simulators[key]
	host._apply(1,{"op":"pickup","key":key})
	check(host.placed.is_empty() and host.precision_simulators.is_empty(),"owner retrieval closes physical runtime")
	check(runtime._closed,"retrieval stops electrical workers")
	check(await wait_for(func():return client.placed.is_empty() and late.placed.is_empty()),"retrieval removes all synchronized copies")
	check(host.precision_motion_baselines.is_empty() and host.precision_motion_join_baselines.is_empty(),"retrieval clears all motion baselines and pending interest snapshots")
	await consumable_deployment(host,client,client_id)
	host.precision_motion_baselines={"restart-fixture":{}}
	host.precision_motion_join_baselines={client_id:{"restart-fixture":{}}}
	host.game.session.restarted.emit()
	check(host.precision_motion_baselines.is_empty() and host.precision_motion_join_baselines.is_empty(),"session restart clears cached motion and joining-peer observations")
	for api in apis:api.multiplayer_peer.close()
	for world in worlds:world.get_parent().queue_free()
	await process_frame
	if failures.is_empty():print("PRECISION_WORLD_PASS ",checks);quit(0)
	else:print("PRECISION_WORLD_FAIL ",failures);quit(1)

func consumable_deployment(host: TestWorld,client: TestWorld,client_id: int) -> void:
	var authority:=TestInventory.new()
	authority.accounts=host.accounts
	host.game.electronics_trade={"authority":authority}
	var tank:=Mechanics.component("air_reservoir",Vector3(0,.06,0))
	tank.parameters.initial_pressure=800000.0
	tank.parameters.pressure_rating=200000.0
	tank.parameters.seal_leak=.000001
	var design:=P.empty("Deployable pressure reservoir")
	design.parts=[tank];design=P.with_contacts(design)
	var id: String="inv:fluid-world"
	host.accounts[1].inventions[id]=design
	host.accounts[1].invention_copies[id]=2
	host._apply(1,{"op":"place","id":id})
	var key:=host._key(1,id,0)
	check(host.placed.has(key),"Host deploys fabricated pressure reservoir")
	if not host.placed.has(key):return
	var runtime: RefCounted=host.precision_simulators[key]
	var initial:=float(runtime.fluid.nodes[tank.id].quantity)
	for i in 40:runtime.advance(.01)
	var depleted:=float(runtime.fluid.nodes[tank.id].quantity)
	check(depleted<initial and float(runtime.fluid.nodes[tank.id].seal_health)<1.0,"Actual deployed reservoir loses gas and seal condition")
	host.checkpoint_passives()
	var stored: Dictionary=host.accounts[1].get("invention_passive_settings",{}).get(id,{}).get("0",{})
	check(not stored.is_empty() and absf(float(stored.get("nodes",{}).get(tank.id,[0])[0])-depleted)<1e-9,"Explicit host checkpoint saves latest depletion")
	for i in 20:runtime.advance(.01)
	depleted=float(runtime.fluid.nodes[tank.id].quantity)
	var health:=float(runtime.fluid.nodes[tank.id].seal_health)
	authority.fail_save=true
	host._apply(1,{"op":"pickup","key":key})
	check(host.placed.has(key) and host.pending_passives.has(key),"Failed save blocks retrieval rather than losing inventory")
	authority.fail_save=false
	host._apply(1,{"op":"pickup","key":key})
	check(not host.placed.has(key) and runtime._closed,"Successful save permits normal retrieval")
	if host.placed.has(key):return
	host.accounts[1].invention_passive_settings=JSON.parse_string(JSON.stringify(host.accounts[1].invention_passive_settings))
	host._apply(1,{"op":"place","id":id})
	check(host.placed.has(key),"Reloaded per-copy fluid state permits redeployment")
	if not host.placed.has(key):return
	runtime=host.precision_simulators[key]
	check(absf(float(runtime.fluid.nodes[tank.id].quantity)-depleted)<1e-9 and absf(float(runtime.fluid.nodes[tank.id].seal_health)-health)<1e-9,"Redeployment restores quantity and seal damage")
	host._apply(1,{"op":"place","id":id})
	var second_key:=host._key(1,id,1)
	check(host.placed.has(second_key),"Second fabricated reservoir can be deployed independently")
	if host.placed.has(second_key):
		check(absf(float(host.precision_simulators[second_key].fluid.nodes[tank.id].quantity)-initial)<1e-9,"Independent copy starts at configured full inventory")
		host._apply(1,{"op":"pickup","key":second_key})
	host._apply(client_id,{"op":"precision_input","key":key,"id":tank.id,"values":{"refill":true}})
	check(absf(float(runtime.fluid.nodes[tank.id].quantity)-depleted)<1e-9,"Nonowner cannot refill a deployed reservoir")
	host._apply(1,{"op":"precision_input","key":key,"id":tank.id,"values":{"refill":true}})
	check(absf(float(runtime.fluid.nodes[tank.id].quantity)-initial)<1e-9 and absf(float(runtime.fluid.nodes[tank.id].seal_health)-health)<1e-9,"Owner refill restores inventory but not damaged seals")
	host._apply(1,{"op":"pickup","key":key})
	check(not host.placed.has(key) and Settings.valid(host.accounts[1]),"Refilled state persists and remains valid")
	await wait_for(func():return not client.placed.has(key))

func motion_deltas(host: TestWorld,client: TestWorld,late: TestWorld) -> void:
	var design:=P.empty("1024 independent shafts")
	design.parts=[]
	design.simulation={"fixed":true,"gravity":0.0}
	for index in 1024:design.parts.append(Mechanics.component("shaft",Vector3(float(index%32)*.04,.20,float(int(index/32))*.04)))
	design=P.with_contacts(design)
	check(P.validate(design).is_empty(),"maximum-size mechanical delta fixture is valid")
	var runtime:=Runtime.new()
	var issue:=runtime.configure(design)
	check(issue.is_empty(),"1024 physical shafts configure for replication: "+issue)
	if not issue.is_empty():runtime.close();return
	var owner:=client.multiplayer.get_unique_id()
	var viewer:=late.multiplayer.get_unique_id()
	var key:="delta:1024"
	var first: String=design.parts[0].id
	var last: String=design.parts[-1].id
	var initial:=World._precision_motion(runtime.snapshot())
	host.placed[key]={"owner":owner,"name":design.name,"parts":design.parts,"precision":design,"precision_inputs":initial.inputs,"precision_motion":initial.duplicate(true),"position":Vector3.ZERO,"yaw":0.0,"angle":0.0,"bounds":host._bounds(design.parts)}
	var replacement: Dictionary=host.placed[key].duplicate(true)
	host._sync()
	check(await wait_for(func():return client.placed.has(key) and late.placed.has(key)),"full 1024-part state reaches owner and nearby peer")
	host.pending_motion[key]=true;host._broadcast_motion()
	runtime.advance(.01)
	host.placed[key].precision_motion=World._precision_motion(runtime.snapshot())
	var full_bytes:=var_to_bytes({key:World._motion_row(host.placed[key])}).size()
	host.sent_motion.clear();host.pending_motion[key]=true
	var started:=Time.get_ticks_usec()
	host._broadcast_motion()
	var broadcast_usec:=Time.get_ticks_usec()-started
	check(await wait_for(func():return float(client.placed[key].precision_motion.time)>.005),"stationary delta advances remote authoritative time")
	var stationary: Dictionary=host.sent_motion.get(owner,{}).get(key,{})
	var delta_bytes:=var_to_bytes({key:stationary}).size()
	check(not stationary.is_empty() and delta_bytes*100<full_bytes,"stationary 1024-part payload shrinks by more than 99 percent")
	check(not stationary.precision_motion.has("poses") and not stationary.precision_motion.has("measurements"),"stationary parts do not repeat unchanged poses or numerical readings")
	check(client.placed[key].precision_motion.poses.size()==1024 and client.placed[key].precision_motion.measurements.size()==1024,"delta merge preserves all unchanged physical entries")
	print("PRECISION_MOTION_BYTES full=",full_bytes," stationary=",delta_bytes," two_peer_broadcast_us=",broadcast_usec)
	# The viewer leaves, receives a full transient value on re-entry, then the
	# value changes back before broadcast. A global baseline alone misses this.
	host.peer_positions[viewer]=Vector3(100,0,0);host._sync()
	check(await wait_for(func():return not late.placed.has(key)),"interest exit removes large physical state")
	host.placed[key].precision_motion.measurements[first].torque=.123
	host.peer_positions[viewer]=Vector3.ZERO;host._sync()
	check(await wait_for(func():return late.placed.has(key) and is_equal_approx(float(late.placed[key].precision_motion.measurements[first].torque),.123)),"interest re-entry carries exact current full observation")
	host.placed[key].precision_motion.measurements[first].torque=0.0
	host.sent_motion.clear();host.pending_motion[key]=true;host._broadcast_motion()
	check(await wait_for(func():return is_zero_approx(float(late.placed[key].precision_motion.measurements[first].torque))),"first delta corrects a changed-back observation relative to the joining peer")
	check(not host.sent_motion.get(owner,{}).has(key),"unchanged existing owner avoids the joining peer's correction payload")
	for part in design.parts:runtime.set_input(part.id,{"torque":.001})
	runtime.advance(.01)
	host.placed[key].precision_motion=World._precision_motion(runtime.snapshot())
	host.sent_motion.clear();host.pending_motion[key]=true;host._broadcast_motion()
	check(await wait_for(func():return float(client.placed[key].precision_motion.measurements[last].rpm)>0.0),"real rotating shaft updates arrive through chunked delta transport")
	var rotating: Dictionary=host.sent_motion[owner][key].precision_motion
	check(rotating.poses.size()==1024 and rotating.measurements.size()==1024,"every rotating physical part is included in the motion delta")
	check(client.placed[key].precision_motion.poses==host.placed[key].precision_motion.poses,"remote poses exactly match all 1024 rotating shafts")
	# Owner-only debugger state must remain private after switching from full
	# snapshots to changed-part messages.
	host.placed[key].precision_motion.measurements[first].native_state={"registers":{"R0":123},"outputs":{"D0":1}}
	host.pending_motion[key]=true;host._broadcast_motion()
	check(await wait_for(func():return client.placed[key].precision_motion.measurements[first].has("native_state") and late.placed[key].precision_motion.measurements[first].has("native_state")),"owner and observer receive changed device state")
	check(client.placed[key].precision_motion.measurements[first].native_state.has("registers") and not late.placed[key].precision_motion.measurements[first].native_state.has("registers"),"motion delta preserves owner debugger privacy")
	var before: Dictionary={"poses":{"keep":[[0,0,0],[0,0,0]],"remove":[[1,0,0],[0,0,0]]},"measurements":{"keep":{"rpm":1,"old":true},"other":{"rpm":2}},"inputs":{"a":{"state":false},"b":{"state":true}},"wire_points":{"route":[[1,2,3]],"obsolete":[]},"audio":{"active":true},"warnings":["old"],"time":1.0}
	var after:=before.duplicate(true)
	after.poses.erase("remove");after.measurements.keep={"rpm":3};after.inputs.erase("b");after.inputs.a={"state":true};after.wire_points.erase("obsolete");after.wire_points.route=[[4,5,6]];after.audio={};after.warnings=[];after.time=2.0
	var patch:=World._precision_motion_delta(after,before)
	check(World._merge_precision_motion(before,patch)==after,"nested delta handles removals, replacement readings, routes, warnings and stopped audio exactly")
	check(before.measurements.keep.has("old") and before.inputs.has("b"),"receiver merge leaves its source snapshot unchanged")
	# Queue an old motion message, remove, replace the same slot, then send a
	# new delta without waiting between RPCs. Reliable order keeps generations.
	host.placed[key].precision_motion.time=4.0;host.pending_motion[key]=true;host._broadcast_motion()
	host._remove_placed(key);host._sync()
	check(not host.precision_motion_baselines.has(key) and not host.precision_motion_join_baselines.get(owner,{}).has(key),"retrieval forgets the old slot baseline")
	replacement.name="Replacement shafts";host.placed[key]=replacement
	host._sync()
	host.placed[key].precision_motion.time=.02
	host.placed[key].precision_motion.measurements[first].torque=.222
	host.pending_motion[key]=true;host._broadcast_motion()
	check(await wait_for(func():return client.placed.has(key) and client.placed[key].name=="Replacement shafts" and is_equal_approx(float(client.placed[key].precision_motion.time),.02)),"reliable remove/reuse ordering delivers replacement state")
	check(is_equal_approx(float(client.placed[key].precision_motion.measurements[first].torque),.222) and client.placed[key].precision_motion.poses==initial.poses,"old motion cannot alter the new slot's unchanged physical entries")
	host._remove_placed(key);host._sync()
	check(await wait_for(func():return not client.placed.has(key) and not late.placed.has(key)),"large delta fixture leaves no synchronized residue")
	runtime.close()

func nested_fixture() -> Dictionary:
	var source:=Board.empty()
	source.parts=[{"id":"first","type":"button","a":"A1","b":"A2"},{"id":"second","type":"button","a":"A1","b":"A3"},{"id":"keypad","type":"io_keypad","a":"A6","b":"F6","pins":["A6","F6","A7","F7","A8","F8","A9"]}]
	var bp:=Board.blueprint(source,"Mounted world inputs")
	bp.package="PCB";bp.footprint={"width":20,"height":16,"color":"24775b","thickness_mm":1.6};bp.layout={"rows":30,"parts":source.parts.duplicate(true),"wires":[]}
	bp.width_intervals=19;bp.length_positions=16;bp.orientation_turns=0
	bp.surface_layout={"first":{"x":2,"y":2,"turns":0},"second":{"x":5,"y":2,"turns":0},"keypad":{"x":11,"y":2,"turns":0}}
	bp.pins=[{"id":"supply","name":"V+","node":"L1","position":{"x":0,"y":0}},{"id":"return","name":"GND","node":"R1","position":{"x":19,"y":15}}]
	var design:=P.empty("Physical PCB controls")
	design.definitions={"ic:world_inputs":bp}
	var pcb:=E.make_part("ic:world_inputs",Vector3.ZERO,design.definitions)
	pcb.position=[.035,.02+float(pcb.dimensions[1])*.5,0]
	var battery:=E.make_part("battery");battery.position=[-.07,.02+float(battery.dimensions[1])*.5,0]
	design.parts=[P.block("aluminum",Vector3(0,.01,0),Vector3(.24,.02,.16)),battery,pcb]
	design.wires=[E.new_wire({"part":battery.id,"pin":"p0"},{"part":pcb.id,"pin":"p0"},[[0,.06,-.04]]),E.new_wire({"part":pcb.id,"pin":"p1"},{"part":battery.id,"pin":"p1"})]
	return P.with_contacts(design)

func nested_inputs(host: TestWorld,client: TestWorld) -> void:
	var design:=nested_fixture()
	var error:=P.validate(design)
	check(error.is_empty(),"world nested controls fixture validates: "+error)
	if not error.is_empty():return
	var pcb: Dictionary=design.parts[2]
	host.accounts[1].inventions["inv:nested"]=design
	host.accounts[1].invention_copies["inv:nested"]=1
	host._apply(1,{"op":"place","id":"inv:nested"})
	var key:=""
	for candidate in host.placed:
		if host.placed[candidate].id=="inv:nested":key=candidate
	check(not key.is_empty(),"nested controls deploy through the real host")
	if key.is_empty():return
	check(await wait_for(func():return client.placed.has(key)),"public mounted PCB arrives on nearby client")
	var physical:=PhysicalView.new();host.add_child(physical);physical.build(key,host.placed[key])
	physical.input_requested.connect(func(id,values):host.request_precision_input(key,id,values))
	var first: Node3D
	for child in physical.nodes[pcb.id].get_children():
		if child.get_meta("nested_id","")=="first":first=child
	check(is_instance_valid(first),"world art exposes actual nested input geometry")
	if is_instance_valid(first):
		check(physical.begin_input(first.global_position+Vector3.UP*.1,Vector3.DOWN),"world ray targets mounted PCB pushbutton")
		check(host.precision_simulators[key].snapshot().inputs[pcb.id+"/first"].state.pressed,"direct world ray reaches authoritative nested reducer")
		var lease:=""
		for token in host.precision_holders:
			if str(token).begins_with(key+"|"+pcb.id+"/first:"):lease=token;host.precision_holders[token].expiry=0
		physical.renew_input()
		check(not lease.is_empty() and int(host.precision_holders.get(lease,{}).get("expiry",0))>Time.get_ticks_msec(),"direct world hold renews its canonical input lease")
		physical.end_input()
		check(not host.precision_simulators[key].snapshot().inputs[pcb.id+"/first"].state.pressed,"direct world release retains nested device identity")
	var moved_point:=Vector3(.025,.08,-.03)
	physical.update_state({"wire_points":{design.wires[0].id:[P.encode(moved_point)]}})
	var segment: Node3D=physical.routes[design.wires[0].id].get_child(0)
	var endpoint:=E.terminal_position(design.parts[1],"p0",design.definitions)
	check(segment.position.is_equal_approx((endpoint+moved_point)*.5) and physical.blueprint.wires[0].points==design.wires[0].points,"world cable bends follow live body transform without mutating construction")
	var extra_points: Array=[]
	for i in 10:extra_points.append(P.encode(moved_point+Vector3(float(i)*.001,0,0)))
	physical.update_state({"wire_points":{design.wires[0].id:extra_points},"wire_measurements":{design.wires[0].id:{"failed":true,"health":0.0}}})
	check(physical.routes[design.wires[0].id].get_child_count()>=11,"Deployed renderer grows its cable segment pool for a simulated strand")
	physical.update_state({"wire_points":{design.wires[0].id:[]}})
	check(not physical.routes[design.wires[0].id].get_child(1).visible,"Deployed renderer hides unused cable segments after reset")
	var panel:=LivePanel.new();host.add_child(panel);panel.open_invention(host.game,key)
	panel._submit(pcb.id,{"device_path":"first","pressed":true})
	panel._submit(pcb.id,{"device_path":"second","pressed":true})
	check(panel.held.size()==2 and host.precision_holders.keys().filter(func(token):return str(token).begins_with(key+"|")).size()==2,"distinct mounted controls hold independent host and panel leases")
	panel._submit(pcb.id,{"device_path":"first","pressed":false})
	var inputs: Dictionary=host.precision_simulators[key].snapshot().inputs
	check(not inputs[pcb.id+"/first"].state.pressed and inputs[pcb.id+"/second"].state.pressed,"releasing one nested button preserves another held input")
	panel._submit(pcb.id,{"device_path":"keypad","op":"key","key":0,"pressed":true,"revision":0})
	panel._submit(pcb.id,{"device_path":"keypad","op":"key","key":1,"pressed":true,"revision":0})
	panel._process(.21)
	check(int(host.precision_simulators[key].snapshot().inputs[pcb.id+"/keypad"].state.keys)==3,"physical keypad leases use current host revisions during rapid chords and heartbeat")
	panel._close()
	inputs=host.precision_simulators[key].snapshot().inputs
	check(not inputs[pcb.id+"/second"].state.pressed and int(inputs[pcb.id+"/keypad"].state.keys)==0,"closing live panel releases every held nested input")
	var revision:=int(inputs[pcb.id+"/keypad"].state.revision)
	host.request_precision_input(key,pcb.id,{"device_path":"keypad","op":"key","key":2,"pressed":true,"revision":revision})
	for token in host.precision_holders:
		if str(token).begins_with(key+"|"):host.precision_holders[token].expiry=0
	host._physics_process(0.0)
	check(int(host.precision_simulators[key].snapshot().inputs[pcb.id+"/keypad"].state.keys)==0,"expired world keypad lease releases using current revision")
	for index in [0,1]:host.request_precision_input(key,pcb.id,{"device_path":"keypad","op":"key","key":index,"pressed":true})
	host.request_precision_input(key,pcb.id,{"device_path":"keypad","op":"release"})
	check(int(host.precision_simulators[key].snapshot().inputs[pcb.id+"/keypad"].state.keys)==0 and host.precision_holders.values().filter(func(hold):return hold.key==key and hold.id==pcb.id+"/keypad").is_empty(),"release-all clears every independent keypad lease")
	if client.placed.has(key):
		var remote: Dictionary=client.placed[key].precision
		check(E.terminal_position(pcb,"p0",remote.definitions).is_equal_approx(E.terminal_position(pcb,"p0",design.definitions)),"public custom package preserves exact physical pin geometry")
		check(not remote.definitions["ic:world_inputs"].has("parts") and remote.definitions["ic:world_inputs"].get("visual_parts",[]).size()==3,"public package keeps exposed visual components without private netlist")
		var public_view:=PhysicalView.new();client.add_child(public_view);public_view.build(key,client.placed[key])
		check(public_view.nodes[pcb.id].get_children().filter(func(child):return child.has_meta("nested_id")).size()==3,"nearby peer renders mounted controls from private-safe geometry")
		public_view.queue_free()
	var orphan:=TestGame.new();root.add_child(orphan)
	orphan.add_child(orphan.session);orphan.add_child(orphan.player)
	orphan.invention_world=Node.new();orphan.add_child(orphan.invention_world)
	var stale:=LivePanel.new();host.add_child(stale);stale.game=orphan;stale.key=key;stale.held={"old":{"id":pcb.id+"/second","values":{"pressed":true}}}
	orphan.invention_world.free()
	stale._submit(pcb.id,{"pressed":false});stale._process(.2)
	check(stale.closing and stale.held.is_empty(),"live panel safely tears down after world service is freed")
	orphan.queue_free()
	if is_instance_valid(first):physical.begin_input(first.global_position+Vector3.UP*.1,Vector3.DOWN)
	physical.free()
	check(not host.precision_simulators[key].snapshot().inputs[pcb.id+"/first"].state.pressed,"removing physical world view releases active nested hold")
	host._apply(1,{"op":"pickup","key":key})
	check(await wait_for(func():return not client.placed.has(key)),"nested fixture retrieval removes synchronized copy")
