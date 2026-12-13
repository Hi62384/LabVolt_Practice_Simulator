extends SceneTree
## Real ENet traffic through the production study-room RPC endpoints, with
## the real desk UI on both peers and isolated lightweight campus fixtures.
const Room=preload("res://scripts/campus/presentation/decor/social_rooms/quiet_study.gd")
const Share=preload("res://scripts/campus/study/study_desk_share.gd")
const Store=preload("res://scripts/campus/study/study_desk_store.gd")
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

func run() -> void:
 var h:=Node.new();h.name="Host";root.add_child(h)
 var c:=Node.new();c.name="Client";root.add_child(c)
 var ha:=MultiplayerAPI.create_default_interface()
 var ca:=MultiplayerAPI.create_default_interface()
 set_multiplayer(ha,h.get_path());set_multiplayer(ca,c.get_path())
 var hp:=ENetMultiplayerPeer.new();var cp:=ENetMultiplayerPeer.new()
 assert(hp.create_server(25871,2)==OK);ha.multiplayer_peer=hp
 assert(cp.create_client("127.0.0.1",25871)==OK);ca.multiplayer_peer=cp
 assert(await wait_for(func():return cp.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and ca.get_unique_id() in ha.get_peers()),"ENet connected")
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
 host.workspace._save();client.workspace._save()
 assert(await wait_for(func():return host.workspace.model.items.size()==2 and client.workspace.model.items.size()==2 and host.share_pending.is_empty() and client.share_pending.is_empty()),"Concurrent spawns converge through real RPCs")
 var original: Control=host.workspace.cards[paper.id].page
 var client_page: Control=client.workspace.cards[paper.id].page
 original.ink.current=[Vector2(.1,.2),Vector2(.2,.3)]
 client_page.ink.current=[Vector2(.7,.2),Vector2(.8,.3)]
 original.ink.finish();client_page.ink.finish()
 await create_timer(.11).timeout
 host.workspace._save();client.workspace._save()
 assert(await wait_for(func():return host.workspace.model.find(paper.id).strokes.get("0",[]).size()==2 and client.workspace.model.find(paper.id).strokes.get("0",[]).size()==2 and host.share_pending.is_empty() and client.share_pending.is_empty()),"Concurrent strokes survive on both peers")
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
 assert(await wait_for(func():return host.share.snapshot("StudyTable_02").items.size()==1 and client.share_pending.is_empty()))
 assert(host.workspace.model.items.size()==2 and host.workspace.model.find(second.id).is_empty())
 var saved:=Share.new();saved.configure(["StudyTable_01","StudyTable_02"],identity)
 assert(saved.snapshot("StudyTable_01").items.size()==2 and saved.snapshot("StudyTable_02").items.size()==1,"Durable host state survives a fresh authority")
 client.close_panel(false);host.close_panel(false)
 cp.close();hp.close()
 for table in ["StudyTable_01","StudyTable_02"]:
  var store:=Store.new();store.identity=Share.storage_identity(identity,table)
  for suffix in ["",".bak",".tmp"]:DirAccess.remove_absolute(store.path()+suffix)
 h.queue_free();c.queue_free();await process_frame
 print("STUDY_DESK_NETWORK PASS")
 quit(0)
