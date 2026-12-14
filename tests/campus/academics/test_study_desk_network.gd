extends SceneTree
## Real ENet or WebSocket relay traffic through production study-room RPC endpoints, with
## the real desk UI on both peers and isolated lightweight campus fixtures.
const Room=preload("res://scripts/campus/presentation/decor/social_rooms/quiet_study.gd")
const Share=preload("res://scripts/campus/study/study_desk_share.gd")
const Store=preload("res://scripts/campus/study/study_desk_store.gd")
const RelayPeer=preload("res://scripts/lab_relay_peer.gd")
var endpoint:=OS.get_environment("LABVOLT_RELAY_URL")
class Session:
 var online:=true
 var roster: Dictionary={}
 var poses: Dictionary={}
 var api: MultiplayerAPI
 func peer_connected_now(id: int) -> bool:return id==1 or id in api.get_peers()
class Registry:
 func room_contains(id: String,point: Vector3) -> bool:return id=="study" and point.is_finite() and absf(point.x)<5.0
class Campus:
 var registry:=Registry.new()
class Player:
 extends Node3D
 var enabled:=true
class Game:
 extends Node
 var session:=Session.new()
 var campus:=Campus.new()
 var school: Dictionary={}
 var front: Dictionary={"in_game":true,"leaving_game":false}
 var player:=Player.new()
 var study_assistant: Node
 func release_mouse() -> void:player.enabled=false
 func capture() -> void:player.enabled=true

func _initialize() -> void:call_deferred("run")
func wait_for(predicate: Callable,seconds: float=8.0) -> bool:
 var deadline:=Time.get_ticks_msec()+roundi(seconds*1000.0)
 while Time.get_ticks_msec()<deadline:
  if predicate.call():return true
  await create_timer(.015).timeout
 return false

# Emit bounded protocol state, not private document contents, on failure.
func trace(room: Node3D) -> Dictionary:
 var snapshot: Array=room.workspace.shared_snapshot()
 var shape: Array=[]
 for item in snapshot:
  shape.append({"kind":item.get("kind",""),"position_finite":Vector2(item.position).is_finite(),"scale":item.state.get("desk_scale",0.0),"scale_key_types":item.state.keys().map(func(key):return type_string(typeof(key)))})
 return {"store_valid":Store.valid(snapshot),"plain":Share._plain(snapshot,0,[0]),"shape":shape,"table":room.share_table,"revision":room.share_revision,"count":room.workspace.model.items.size(),"valid":Share.valid_items(room.workspace.shared_snapshot()),"busy":room.workspace.shared_busy(),"dirty":room.workspace.dirty,"pending":room.share_pending.get("sequence",0),"inbox":room.share_inbox.get("revision",-1),"ack":room.share_ack.get("ack",0),"status":room.workspace.status.text,"authority_count":room.share.snapshot(room.share_table).get("items",[]).size(),"authority_revision":room.share.snapshot(room.share_table).get("revision",-1),"authority_error":room.share.last_error}
func require(value: bool,label: String,host: Node3D,client: Node3D) -> bool:
 if value:return true
 push_error(label+" HOST "+str(trace(host))+" CLIENT "+str(trace(client)))
 quit(1)
 return false

func fixture(parent: Node,api: MultiplayerAPI,identity: String) -> Node3D:
 var game:=Game.new();game.name="Game";parent.add_child(game)
 game.add_child(game.player);game.school.local_identity=identity;game.session.api=api
 var room:=Room.new();room.name="Study";game.add_child(room);room.game=game
 for index in 2:
  var table:=StaticBody3D.new()
  table.name="StudyTable_%02d"%(index+1)
  room.add_child(table);table.position=Vector3(-2.2+4.4*index,.73,0)
  room.tables.append(table)
 room.share.configure(["StudyTable_01","StudyTable_02"])
 return room

func connect_guest(host: MultiplayerPeer) -> MultiplayerPeer:
 if endpoint.is_empty():
  var guest:=ENetMultiplayerPeer.new()
  if guest.create_client("127.0.0.1",25871)!=OK:return null
  return guest
 var guest:=RelayPeer.new()
 if guest.open(endpoint,str(host.get("room_code")))!=OK:return null
 return guest

func run() -> void:
 var h:=Node.new();h.name="Host";root.add_child(h)
 var c:=Node.new();c.name="Client";root.add_child(c)
 var ha:=MultiplayerAPI.create_default_interface()
 var ca:=MultiplayerAPI.create_default_interface()
 set_multiplayer(ha,h.get_path());set_multiplayer(ca,c.get_path())
 var hp: MultiplayerPeer
 if endpoint.is_empty():
  var enet:=ENetMultiplayerPeer.new()
  assert(enet.create_server(25871,2)==OK)
  hp=enet
 else:
  var relay:=RelayPeer.new()
  assert(relay.open(endpoint)==OK)
  assert(await wait_for(func():
   relay.poll()
   return relay.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED,15.0),"WebSocket host connected")
  hp=relay
 ha.multiplayer_peer=hp
 var cp: MultiplayerPeer=connect_guest(hp)
 assert(cp!=null,"Guest transport opened")
 ca.multiplayer_peer=cp
 assert(await wait_for(func():return cp.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and ca.get_unique_id() in ha.get_peers(),15.0),"Guest transport connected")
 var id:=ca.get_unique_id()
 var identity: String="network-study-"+Crypto.new().generate_random_bytes(8).hex_encode()
 var host:=fixture(h,ha,identity)
 var client:=fixture(c,ca,identity+"-client")
 for room in [host,client]:
  room.game.session.roster={1:{},id:{}}
  room.game.session.poses={1:{"position":Vector3(-2.2,0,0)},id:{"position":Vector3(-2.2,0,0)}}
  room.game.player.position=Vector3(-2.2,0,0)
  assert(room.interact(room.tables[0]))
  assert(room.panel_open())
  room._toggle_shared()
 assert(await wait_for(func():return host.workspace.shared_mode and client.workspace.shared_mode),"Both peers join the shared desk")
 assert(host.workspace.shared_editable and client.workspace.shared_editable)
 var paper: Dictionary=host.workspace.spawn_item("paper")
 var book: Dictionary=client.workspace.spawn_item("notebook","hybrid",3)
 if not require(not paper.is_empty() and not book.is_empty() and Share.valid_items(host.workspace.shared_snapshot()) and Share.valid_items(client.workspace.shared_snapshot()),"Both UI-created items must pass transport validation",host,client):return
 if not require(Share.valid_items(bytes_to_var(var_to_bytes(client.workspace.shared_snapshot()))),"Client desk survives Variant serialization",host,client):return
 var retry_base: int=client.share_revision
 var retry_items: Array=client.workspace.shared_snapshot()
 host.workspace._save();client.workspace._save()
 var retry_sequence: int=client.share_sequence
 if not require(await wait_for(func():return host.workspace.model.items.size()==2 and client.workspace.model.items.size()==2 and host.share_pending.is_empty() and client.share_pending.is_empty()),"Concurrent spawns converge through real RPCs",host,client):return
 var accepted_revision: int=host.share.snapshot("StudyTable_01").revision
 if not require(client._send_share("save","StudyTable_01",retry_base,retry_items,retry_sequence),"Replay dispatch succeeds",host,client):return
 await create_timer(.15).timeout
 if not require(int(host.share.snapshot("StudyTable_01").revision)==accepted_revision and host.share.snapshot("StudyTable_01").items.size()==2,"Duplicate sequence does not mutate the desk",host,client):return
 var original: Control=host.workspace.cards[paper.id].page
 var client_page: Control=client.workspace.cards[paper.id].page
 original.ink.current=[Vector2(.1,.2),Vector2(.2,.3)]
 client_page.ink.current=[Vector2(.7,.2),Vector2(.8,.3)]
 original.ink.finish();client_page.ink.finish()
 await create_timer(.11).timeout
 host.workspace._save();client.workspace._save()
 if not require(await wait_for(func():return host.workspace.model.find(paper.id).strokes.get("0",[]).size()==2 and client.workspace.model.find(paper.id).strokes.get("0",[]).size()==2 and host.share_pending.is_empty() and client.share_pending.is_empty()),"Concurrent strokes survive on both peers",host,client):return
 assert(host.workspace.cards[paper.id].page==original and client.workspace.cards[paper.id].page==client_page,"Remote edits preserve active nodes")
 assert(host.workspace.turn_page(book.id,1))
 await create_timer(.6).timeout
 assert(int(client.workspace.model.find(book.id).page)==0,"Notebook navigation remains local")
 # Private desk items cannot leak into shared mode.
 assert(client.workspace.spawn_item("browser").is_empty())
 client._toggle_shared()
 assert(not client.workspace.shared_mode)
 var personal: Dictionary=client.workspace.spawn_item("browser")
 assert(not personal.is_empty())
 client._toggle_shared()
 assert(await wait_for(func():return client.workspace.shared_mode and client.workspace.model.items.size()==2))
 assert(client.workspace.model.find(personal.id).is_empty())
 # Switch to another table; the first table remains independent.
 client.close_panel(false);client.game.player.enabled=true
 client.game.player.position=Vector3(2.2,0,0)
 host.game.session.poses[id].position=Vector3(2.2,0,0)
 assert(client.interact(client.tables[1]));client._toggle_shared()
 assert(await wait_for(func():return client.workspace.shared_mode and client.share_table=="StudyTable_02"))
 assert(client.workspace.model.items.is_empty())
 var second: Dictionary=client.workspace.spawn_item("calculator")
 client.workspace._save()
 if not require(await wait_for(func():return host.share.snapshot("StudyTable_02").items.size()==1 and client.share_pending.is_empty()),"Second table accepts calculator",host,client):return
 assert(host.workspace.model.items.size()==2 and host.workspace.model.find(second.id).is_empty())
 var saved:=Share.new();saved.configure(["StudyTable_01","StudyTable_02"],identity)
 assert(saved.snapshot("StudyTable_01").items.size()==2 and saved.snapshot("StudyTable_02").items.size()==1,"Durable host state survives a fresh authority")
 client.close_panel(false)
 client.game.player.enabled=true
 client.game.player.position=Vector3(-2.2,0,0)
 host.game.session.poses[id].position=Vector3(-2.2,0,0)
 assert(client.interact(client.tables[0]));client._toggle_shared()
 assert(await wait_for(func():return client.workspace.shared_mode and client.workspace.model.items.size()==2))
 var circuit: Dictionary=host.workspace.spawn_item("breadboard")
 host.workspace._save()
 if not require(await wait_for(func():return not client.workspace.model.find(circuit.id).is_empty() and host.share_pending.is_empty()),"Breadboard spawn reaches guest",host,client):return
 var client_board: Control=client.workspace.cards[circuit.id].board
 var design: Dictionary=client_board.board.duplicate(true)
 design.parts=[{"id":"source","type":"debug_source","a":"A1","b":"F1"},{"id":"resistor","type":"r1000","a":"B1","b":"G1"}]
 client_board.board=design
 client_board.design_changed.emit(design)
 client.workspace._save()
 if not require(await wait_for(func():return host.workspace.model.find(circuit.id).state.get("board",{}).get("parts",[]).size()==2 and client.share_pending.is_empty()),"Guest circuit changes reach host",host,client):return
 if not require(host.workspace.cards[circuit.id].board.board==design,"Host live board updates",host,client):return
 # Disconnect before a local edit is submitted. The production close
 # path journals the unacknowledged draft; rejoining recovers and submits it.
 var draft: Dictionary=client.workspace.spawn_item("paper")
 assert(not draft.is_empty())
 client.game.session.online=false
 cp.close()
 ca.multiplayer_peer=null
 client.close_panel(false)
 assert(await wait_for(func():return id not in ha.get_peers() and host.share.table_for(id).is_empty(),15.0),"Disconnected guest removed from table")
 cp=connect_guest(hp)
 assert(cp!=null,"Reconnect transport opened")
 ca.multiplayer_peer=cp
 assert(await wait_for(func():return cp.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and ca.get_unique_id() in ha.get_peers(),15.0),"Guest reconnected")
 var new_id:=ca.get_unique_id()
 for room in [host,client]:
  room.game.session.online=true
  room.game.session.roster={1:{},new_id:{}}
  room.game.session.poses={1:{"position":Vector3(-2.2,0,0)},new_id:{"position":Vector3(-2.2,0,0)}}
 client.game.player.enabled=true
 assert(client.interact(client.tables[0]))
 client._toggle_shared()
 if not require(await wait_for(func():return client.workspace.shared_mode and not client.workspace.model.find(draft.id).is_empty() and not host.workspace.model.find(draft.id).is_empty() and client.share_pending.is_empty(),15.0),"Recovered unsent edit converges after reconnection",host,client):return
 if not require(client.workspace.model.find(circuit.id).state.board==design and client.workspace.model.find(personal.id).is_empty(),"Rejoin restores shared circuit and keeps private items private",host,client):return
 client.close_panel(false);host.close_panel(false)
 cp.close();hp.close()
 ca.multiplayer_peer=null;ha.multiplayer_peer=null
 for table in ["StudyTable_01","StudyTable_02"]:
  var store:=Store.new();store.identity=Share.storage_identity(identity,table)
  for suffix in ["",".bak",".tmp"]:DirAccess.remove_absolute(store.path()+suffix)
 h.queue_free();c.queue_free();await process_frame
 print("STUDY_DESK_NETWORK PASS" if endpoint.is_empty() else "STUDY_DESK_RELAY PASS")
 quit(0)
