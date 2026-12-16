extends SceneTree
const Session=preload("res://scripts/session.gd")
func _initialize():call_deferred("run")
func run():
 var h:=Node.new();h.name="Host";root.add_child(h)
 var c:=Node.new();c.name="Client";root.add_child(c)
 var ha=MultiplayerAPI.create_default_interface();var ca=MultiplayerAPI.create_default_interface()
 set_multiplayer(ha,h.get_path());set_multiplayer(ca,c.get_path())
 var hp:=ENetMultiplayerPeer.new();var cp:=ENetMultiplayerPeer.new()
 assert(hp.create_server(25785,2)==OK);ha.multiplayer_peer=hp
 assert(cp.create_client("127.0.0.1",25785)==OK);ca.multiplayer_peer=cp
 for i in 180:
  if cp.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and ca.get_unique_id() in ha.get_peers():break
  await process_frame
 var id:=ca.get_unique_id();assert(id in ha.get_peers())
 var host=Session.new();host.name="Session";h.add_child(host)
 var client=Session.new();client.name="Session";c.add_child(client)
 host.online=true;client.online=true
 host.roster={1:{"name":"Host"},id:{"name":"Student"}};client.roster=host.roster.duplicate(true)
 host.poses={1:{"position":Vector3.ZERO},id:{"position":Vector3(19.9,0,0)}}
 var got:={"host":"","client":"","sender":"","count":0}
 host.chat_received.connect(func(_id,_name,msg):got.host=msg)
 client.chat_received.connect(func(_id,name,msg):got.client=msg;got.sender=name;got.count+=1)
 client.chat("Hello from the client")
 for i in 180:
  if not got.client.is_empty():break
  await process_frame
 assert(got.host=="Hello from the client" and got.client==got.host)
 host.last_chat[id]=-1000
 host.accept_chat(id," ")
 assert(got.host=="Hello from the client" and int(host.last_chat[id])==-1000)
 host.accept_chat(id,"X".repeat(1001))
 assert(got.host=="Hello from the client" and int(host.last_chat[id])==-1000)
 host.last_chat[id]=-1000
 host.accept_chat(id,"A".repeat(150)+"\r\t")
 assert(got.host.length()==100 and got.host=="A".repeat(100))
 for i in 180:
  if got.client==got.host:break
  await process_frame
 assert(got.client==got.host)
 host.poses[id].position=Vector3(20.1,0,0)
 host.last_chat[id]=-1000
 host.accept_chat(id,"Out of range")
 for i in 180:
  if got.client=="Out of range":break
  await process_frame
 assert(got.client=="Out of range" and got.host=="A".repeat(100))
 host.poses[id].position=Vector3(20,0,0)
 assert(host.chat_in_range(id,1))
 host.chat_room_guard=func(_a: Vector3,_b: Vector3):return false
 assert(not host.chat_in_range(id,1) and host.chat_in_range(id,id))
 host.chat_room_guard=Callable()
 host._accept_chat_typing(id,true);assert(host.chat_typing_active(id))
 host._accept_chat_typing(id,false);assert(not host.chat_typing_active(id))
 host.set_chat_typing(true)
 for i in 180:
  if client.chat_typing_visible(1):break
  await process_frame
 assert(client.chat_typing_visible(1))
 host.set_chat_typing(false)
 for i in 180:
  if not client.chat_typing_visible(1):break
  await process_frame
 assert(not client.chat_typing_visible(1))
 host.poses.erase(id)
 assert(not host.chat_in_range(id,1) and host.chat_in_range(id,id))
 var before_count: int=got.count
 client._player_chat(id,"Impostor","From the host")
 assert(got.sender=="Student" and got.count==before_count+1)
 client.roster.erase(id)
 before_count=got.count
 client._player_chat(id,"Impostor","Stale peer")
 assert(got.count==before_count)
 host.roster.erase(id)
 host.last_chat.erase(id)
 host.accept_chat(id,"Stale request")
 assert(got.host=="A".repeat(100))
 print("PASS host-relayed multiplayer text chat")
 cp.close();hp.close();await process_frame
 h.queue_free();c.queue_free();await process_frame
 quit()
