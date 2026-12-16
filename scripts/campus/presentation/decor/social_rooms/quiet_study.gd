extends Node3D
var seat_anchors:={}
var mats:={}
const TABLE_SIZE := Vector3(1.30,.10,3.10)
const TABLE_CENTERS := [-2.2,2.2]
var game: Node
var tables: Array[StaticBody3D]=[]
var active_table: StaticBody3D
var panel_layer: CanvasLayer
var panel_body: Control
var close_button: Button
var desk_view: TextureRect
var desk_frame: Control
var table_caption: Label
var workspace: Control
const Share=preload("res://scripts/campus/study/study_desk_share.gd")
var share:=Share.new()
var share_button: Button
var share_notice: Label
var recover_button: Button
var share_blocked: Array=[]
var share_recovery_available:=false
var share_table:=""
var share_revision:=0
var share_base: Array=[]
var share_pending: Dictionary={}
var share_inbox: Dictionary={}
var share_ack: Dictionary={}
var share_sequence:=0
var share_scope:=""
var share_draft:=""
var share_clock:=0.0
var share_last_save: Dictionary={}
# Accepted sequence receipts are session-local and bounded to one per peer.
var share_receipts: Dictionary={}
const SHARE_RETRY_MS:=2000
var private_identity:=""
const DeskWorkspace = preload("res://scripts/campus/study/study_desk_workspace.gd")
const DESK_ART := preload("res://assets/campus/decor/social_rooms/study_desk_overhead.svg")
func build(campus: Node3D) -> bool:
 var room: Dictionary=campus.registry.get_room("study")
 if room.is_empty():return false
 position=campus.registry.vector(room.center)
 # Durable tile and a restrained two-tone finish keep the room simple.
 var tiles: Array=[]
 for x in range(10):
  for z in range(8):tiles.append(Vector3(-4.5+x,.014,-3.5+z))
 preload("res://scripts/campus/performance/lit_tile_batches.gd").build(self,tiles,Vector3(.982,.012,.982),_material("8492a0"))
 for z in [-3.91,3.91]:
  _box(self,Vector3(0,.62,z),Vector3(9.8,1.20,.025),"4e697e")
  _box(self,Vector3(0,1.23,z),Vector3(9.8,.045,.04),"b6aa97")
  _box(self,Vector3(0,.08,z),Vector3(9.8,.15,.045),"314757")
 _box(self,Vector3(-4.91,.62,0),Vector3(.025,1.20,7.8),"4e697e")
 _box(self,Vector3(-4.91,1.23,0),Vector3(.04,.045,7.8),"b6aa97")
 _box(self,Vector3(-4.91,.08,0),Vector3(.045,.15,7.8),"314757")
 game=campus.get_parent()
 for index in TABLE_CENTERS.size():
  var at:=Vector3(TABLE_CENTERS[index],0,0)
  var table:=_body(at+Vector3(0,.73,0),TABLE_SIZE,"eef0ec","table")
  table.name="StudyTable_%02d" % (index+1)
  table.set_meta("label","Study Table")
  table.set_meta("study_table",true)
  tables.append(table)
  # Four inset metal legs and a subtle apron leave knee room on all sides.
  for x in [-.50,.50]:
   for z in [-1.38,1.38]:_box(table,Vector3(x,-.39,z),Vector3(.06,.68,.06),"677982")
  _box(table,Vector3(0,-.09,0),Vector3(.95,.08,2.72),"677982")
  # Three seats on each long side and one at either end. Keep the central
  # aisle and the approach to the existing whiteboard clear.
  var spots: Array[Vector3]=[]
  var yaws: Array[float]=[]
  for side in [-1,1]:
   for z in [-1.02,0.0,1.02]:
    spots.append(Vector3(side*1.13,0,z))
    yaws.append(-PI/2 if side<0 else PI/2)
  spots.append_array([Vector3(0,0,-1.99),Vector3(0,0,1.99)])
  yaws.append_array([PI,0.0])
  for n in spots.size():
   game._add_chair(position+at+spots[n],yaws[n])
   var chair: Node3D=game.chairs.back()
   chair.name="StudyRollingChair_%02d" % (index*spots.size()+n)
   chair.set_meta("study_table",table.name)
 share.configure(tables.map(func(table):return str(table.name)))
 game.session.leaving.connect(_reset_shared_session)
 game.session.restarted.connect(_reset_shared_session)
 game.session.roster_changed.connect(_prune_shared)
 if not campus.register_content("study",self):return false
 for child in get_children():
  if child is StaticBody3D:
   child.collision_layer=1 if visible else 0
   campus.zone_activation_changed.connect(func(id: String,active: bool):
    if id=="study" and is_instance_valid(child):child.collision_layer=1 if active else 0)
 return true

# Keep role=table so paper, laptop, kit and food placement still works.
# Table 01 retains the original personal save; other tables use stable per-table keys.
func interact(target: StaticBody3D) -> bool:
 if not is_instance_valid(target) or not tables.has(target):return false
 if not is_instance_valid(game) or not game.front.in_game or not game.player.enabled:return true
 if not visible or target.collision_layer==0 or not game.campus.registry.room_contains("study",game.player.global_position):return true
 if game.player.global_position.distance_to(target.global_position)>4.5:return true
 if not is_instance_valid(panel_layer):_build_panel()
 active_table=target
 table_caption.text="Table %02d" % (tables.find(target)+1)
 game.release_mouse()
 panel_layer.show()
 var owner:=str(game.school.local_identity)
 private_identity=owner if tables.find(target)==0 else owner+"|study/"+str(target.name)
 workspace.open(private_identity)
 _update_share_controls()
 return true

func _build_panel() -> void:
 panel_layer=CanvasLayer.new()
 panel_layer.name="StudyTableUI"
 panel_layer.layer=27
 add_child(panel_layer)

 # An opaque 2D workspace, not a second camera or a live 3D render.
 var screen:=Control.new()
 screen.name="StudyWorkspace"
 screen.mouse_filter=Control.MOUSE_FILTER_STOP
 screen.theme=preload("res://scripts/ui/design_system/theme.gd").create()
 panel_layer.add_child(screen)
 screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var desk_back:=ColorRect.new()
 desk_back.color=Color("172731")
 desk_back.mouse_filter=Control.MOUSE_FILTER_IGNORE
 screen.add_child(desk_back)
 desk_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var margin:=MarginContainer.new()
 screen.add_child(margin)
 margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 margin.mouse_filter=Control.MOUSE_FILTER_IGNORE
 for edge in ["left","right"]:margin.add_theme_constant_override("margin_"+edge,16)
 for edge in ["top","bottom"]:margin.add_theme_constant_override("margin_"+edge,10)
 var column:=VBoxContainer.new()
 column.mouse_filter=Control.MOUSE_FILTER_IGNORE
 column.add_theme_constant_override("separation",6)
 margin.add_child(column)

 var header:=HBoxContainer.new()
 header.custom_minimum_size.y=48
 column.add_child(header)
 var identity:=VBoxContainer.new()
 identity.add_theme_constant_override("separation",0)
 identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 header.add_child(identity)
 var title:=Label.new()
 title.text="Study Table"
 title.add_theme_font_size_override("font_size",24)
 identity.add_child(title)
 table_caption=Label.new()
 table_caption.theme_type_variation="MutedLabel"
 identity.add_child(table_caption)
 close_button=Button.new()
 close_button.name="CloseStudyTable"
 close_button.text="Close"
 close_button.tooltip_text="Return to the study room (Esc)"
 close_button.custom_minimum_size=Vector2(104,40)
 close_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 share_notice=Label.new();share_notice.text="";share_notice.hide();header.add_child(share_notice)
 share_button=Button.new();share_button.text="Shared desk";share_button.tooltip_text="Join a separate shared desk. Only content created here is visible to players at this table.";header.add_child(share_button)
 share_button.pressed.connect(_toggle_shared)
 recover_button=Button.new();recover_button.text="Recover privately";recover_button.hide()
 recover_button.tooltip_text="Keep unshared changes as stored copies on your personal desk."
 header.add_child(recover_button);recover_button.pressed.connect(_recover_shared_draft)
 header.add_child(close_button)
 close_button.pressed.connect(close_panel)

 var toolbar:=VBoxContainer.new()
 toolbar.mouse_filter=Control.MOUSE_FILTER_IGNORE
 column.add_child(toolbar)
 workspace=DeskWorkspace.new()
 workspace.game=game
 workspace.size_flags_vertical=Control.SIZE_EXPAND_FILL
 column.add_child(workspace)
 desk_view=workspace.install_art(DESK_ART)
 panel_body=workspace
 desk_frame=workspace.canvas
 workspace.build_toolbar(toolbar)
 panel_layer.hide()

func panel_open() -> bool:
 return is_instance_valid(panel_layer) and panel_layer.visible

func close_panel(resume: bool=true) -> void:
 if not panel_open():return
 if resume and game.paper_ui.study_desk==workspace and game.paper_ui.cancel_inline_text():return
 if resume and workspace.close_expanded():return
 _checkpoint_shared_draft()
 workspace.close()
 _checkpoint_shared_draft()
 _leave_shared()
 panel_layer.hide()
 active_table=null
 if resume and is_instance_valid(game) and game.front.in_game and not game.front.leaving_game:game.capture()

func _update_share_controls() -> void:
 if not is_instance_valid(share_button):return
 share_button.visible=game.session.online
 share_button.text="Personal desk" if not share_table.is_empty() else "Shared desk"
 share_notice.visible=not share_table.is_empty()
 share_notice.text="Shared · live" if workspace.shared_mode else "Joining shared desk…"
 recover_button.visible=share_recovery_available and workspace.shared_mode

func _toggle_shared() -> void:
 if not panel_open() or not game.session.online:return
 if not share_table.is_empty():
  _checkpoint_shared_draft()
  workspace.close()
  _checkpoint_shared_draft()
  _leave_shared()
  workspace.open(private_identity)
  _update_share_controls()
  return
 share_table=str(active_table.name)
 share_revision=0
 share_base=[];share_pending={};share_inbox={};share_ack={};share_blocked=[];share_recovery_available=false
 _update_share_controls()
 if not _send_share("join",share_table,0,[],0) and not workspace.shared_mode:
  share_table="";_update_share_controls()
  workspace.status.text="Could not join the shared desk. Your personal desk is unchanged."

func _checkpoint_shared_draft() -> void:
 if share_table.is_empty() or share_draft.is_empty() or not is_instance_valid(workspace) or not workspace.shared_mode or not workspace.shared_editable:return
 if workspace.opened:workspace._flush_all(true)
 _reconcile_shared(true)
 var snapshot: Array=workspace.shared_snapshot()
 if snapshot!=share_base:
  Share.save_draft(share_draft,share_base,snapshot)
 elif share_pending.is_empty() and not share_recovery_available:Share.clear_draft(share_draft)

func _leave_shared() -> void:
 if share_table.is_empty():return
 var old:=share_table
 share_table="";share_revision=0;share_base=[];share_pending={};share_inbox={};share_ack={};share_draft="";share_scope="";share_blocked=[];share_recovery_available=false
 if game.session.online:_send_share("leave",old,0,[],0)

func _publish_shared(items: Array) -> bool:
 if share_table.is_empty() or not workspace.shared_mode:return false
 if items==share_base and share_pending.is_empty():
  if not share_recovery_available:Share.clear_draft(share_draft)
  return true
 if not share_blocked.is_empty() and items==share_blocked:return false
 if not Share.save_draft(share_draft,share_base,items):
  workspace.status.text="Could not save local shared draft.";return false
 if not Share.valid_items(items):
  share_blocked=items.duplicate(true);share_recovery_available=true
  workspace.status.text="Shared capacity exceeded or unsupported content. Draft saved locally."
  _update_share_controls()
  return false
 # Save the local draft even when connectivity is already gone.
 if not game.session.online or not share_pending.is_empty():return false
 share_blocked=[]
 share_sequence+=1
 share_pending={"sequence":share_sequence,"revision":share_revision,"items":items.duplicate(true),"base":share_base.duplicate(true),"sent_at":Time.get_ticks_msec()}
 if not _send_share("save",share_table,share_revision,items,share_sequence):
  share_pending={}
  return false
 return true

func _send_share(op: String,table: String,revision: int,items: Array,sequence: int=0) -> bool:
 if not game.session.online or not multiplayer.has_multiplayer_peer():return false
 if multiplayer.multiplayer_peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED:return false
 if multiplayer.is_server():return _apply_share(multiplayer.get_unique_id(),op,table,revision,items,sequence)
 # Node.rpc_id returns Error, whereas the annotated callable RPC is void.
 return rpc_id(1,"_request_share",op,table,revision,items,sequence)==OK

@rpc("any_peer","call_remote","reliable",6)
func _request_share(op: String,table: String,revision: int,items: Array,sequence: int) -> void:
 if multiplayer.is_server():_apply_share(multiplayer.get_remote_sender_id(),op,table,revision,items,sequence)

func _share_allowed(peer: int,table: String) -> bool:
 if not game.session.online or not game.session.roster.has(peer) or not game.session.peer_connected_now(peer):return false
 var target: StaticBody3D=null
 for candidate in tables:
  if str(candidate.name)==table:target=candidate;break
 if not is_instance_valid(target):return false
 var point: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
 return point.is_finite() and game.campus.registry.room_contains("study",point) and point.distance_to(target.global_position)<=4.5

func _apply_share(peer: int,op: String,table: String,revision: int,items: Array,sequence: int=0) -> bool:
 if not multiplayer.is_server() or op.length()>16 or table.length()>32:return false
 if op=="leave":
  if share.leave(peer,table):_broadcast_shared(table)
  share_last_save.erase(peer);share_receipts.erase(peer)
  return true
 if not _share_allowed(peer,table):
  _reject_share(peer,table,sequence,"You must remain beside this study table.");return false
 var owner:=str(game.school.local_identity)
 if owner.is_empty():
  _reject_share(peer,table,sequence,"Host profile is not ready.");return false
 if share.owner_identity!=owner:
  share.configure(tables.map(func(target):return str(target.name)),owner)
  share_last_save.clear();share_receipts.clear()
 var accepted:=false
 var conflicts: Array=[]
 var problem: String="Shared desk request rejected."
 if op=="join" and items.is_empty():
  var old:=share.table_for(peer)
  accepted=share.join(peer,table)
  if accepted and old!=table:
   share_last_save.erase(peer);share_receipts.erase(peer)
   if not old.is_empty():_broadcast_shared(old)
 elif op=="save" and sequence>0:
  # Retransmit the current authority receipt without replaying a mutation.
  # Check membership before serving it; a departed peer cannot read a desk.
  var receipt: Dictionary=share_receipts.get(peer,{})
  if share.table_for(peer)==table and receipt.get("table","")==table:
   if sequence==int(receipt.sequence):
    _broadcast_shared(table,peer,sequence,receipt.conflicts);return true
   if sequence<int(receipt.sequence):
    _reject_share(peer,table,sequence,"This desk update is older than the last accepted update.");return false
  var now:=Time.get_ticks_msec()
  if now-int(share_last_save.get(peer,-1000))<80:
   _reject_share(peer,table,sequence,"Shared desk updates are arriving too quickly.");return false
  share_last_save[peer]=now
  accepted=share.publish(peer,table,revision,items)
  conflicts=share.last_conflicts.duplicate()
  problem=share.last_error
  if accepted:share_receipts[peer]={"table":table,"sequence":sequence,"conflicts":conflicts.duplicate()}
 if accepted:_broadcast_shared(table,peer if op=="save" else 0,sequence,conflicts)
 else:_reject_share(peer,table,sequence,problem)
 return accepted

func _broadcast_shared(table: String,ack_peer: int=0,sequence: int=0,conflicts: Array=[]) -> void:
 var data:=share.snapshot(table)
 if data.is_empty():return
 for peer in data.members:
  if not game.session.peer_connected_now(int(peer)):continue
  var packet:=data.duplicate(true)
  packet.ack=sequence if int(peer)==ack_peer else 0
  packet.conflicts=conflicts if int(peer)==ack_peer else []
  if int(peer)==multiplayer.get_unique_id():_receive_shared(table,packet)
  else:_shared_snapshot.rpc_id(int(peer),table,packet)

@rpc("authority","call_remote","reliable",6)
func _shared_snapshot(table: String,data: Dictionary) -> void:
 if multiplayer.get_remote_sender_id()==1:_receive_shared(table,data)

func _receive_shared(table: String,data: Dictionary) -> void:
 if table!=share_table or not panel_open() or not _valid_shared(data):return
 if not workspace.shared_mode:
  share_scope=str(data.scope)
  share_revision=int(data.revision);share_base=data.items.duplicate(true)
  share_draft=Share.draft_path(private_identity,share_scope,table)
  workspace.open("shared:"+share_scope+":"+table,data.items,true,_publish_shared)
  var draft:=Share.load_draft(share_draft)
  if not draft.is_empty():
   var recovered:=Share.merge_items(draft.base,draft.items,share_base)
   if recovered.ok:
    workspace.install_shared_snapshot(recovered.items,true)
    workspace.dirty=recovered.items!=share_base
    if not workspace.dirty:Share.clear_draft(share_draft)
    else:workspace.status.text="Recovered unsent shared edits"
   else:
    share_recovery_available=true
    workspace.install_shared_snapshot(share_base,false)
    workspace.status.text="Unsaved draft exceeds desk capacity; recover it privately."
  _update_share_controls()
  return
 if str(data.scope)!=share_scope or int(data.revision)<share_revision:return
 if share_inbox.is_empty() or int(data.revision)>=int(share_inbox.revision):share_inbox=data
 if not share_pending.is_empty() and int(data.get("ack",0))==int(share_pending.sequence):share_ack=data
 # Defer to avoid re-entering the host UI from its synchronous save callback.
 # The regular process tick retries when an actual editing gesture is active.
 call_deferred("_reconcile_shared")

func _valid_shared(data: Dictionary) -> bool:
 return data.get("revision") is int and data.get("scope") is String and data.scope.length()==64 and data.get("items") is Array and Share.valid_items(data.items)

func _reconcile_shared(force: bool=false) -> void:
 if not panel_open() or share_table.is_empty() or not workspace.shared_mode or not workspace.shared_editable:return
 if not force and workspace.shared_busy():return
 if share_inbox.is_empty() and share_ack.is_empty():return
 if not share_pending.is_empty() and share_ack.is_empty():return
 var remote: Dictionary=share_inbox if not share_inbox.is_empty() else share_ack
 if not share_ack.is_empty() and int(share_ack.revision)>int(remote.revision):remote=share_ack
 var base: Array=share_base
 var conflicts: Array=[]
 if not share_ack.is_empty():
  conflicts=share_ack.get("conflicts",[])
  if not share_pending.is_empty():base=share_pending.items
 workspace._flush_all(false)
 var local: Array=workspace.shared_snapshot()
 var merged:=Share.merge_items(base,local,remote.items)
 if not merged.ok:
  # Preserve the draft; never replace a user's edits with a capacity error.
  workspace.status.text="Shared merge exceeds capacity; local draft retained."
  Share.save_draft(share_draft,share_base,local)
  share_blocked=local.duplicate(true);share_recovery_available=true
  share_pending={};share_ack={};share_inbox={}
  workspace.dirty=true;_update_share_controls()
  return
 share_revision=int(remote.revision);share_base=remote.items.duplicate(true)
 share_pending={};share_ack={};share_inbox={}
 if workspace.opened:workspace.install_shared_snapshot(merged.items,true)
 else:workspace.model.items=merged.items.duplicate(true)
 share_blocked=[];share_recovery_available=false;_update_share_controls()
 workspace.dirty=merged.items!=share_base
 if workspace.dirty:Share.save_draft(share_draft,share_base,merged.items)
 else:Share.clear_draft(share_draft)
 conflicts.append_array(merged.conflicts)
 if not conflicts.is_empty():workspace.status.text="Concurrent edits preserved; conflict copies are in Storage."

func _recover_shared_draft() -> void:
 if share_draft.is_empty() or not workspace.shared_mode:return
 _checkpoint_shared_draft()
 var path:=share_draft
 if not Share.recover_private(path,private_identity):
  workspace.status.text="Personal storage is full or unavailable. Draft retained locally."
  return
 workspace.shared_save=Callable()
 workspace.close()
 _leave_shared()
 Share.clear_draft(path)
 workspace.open(private_identity)
 _update_share_controls()
 workspace.status.text="Recovered shared edits into personal storage."

func _reject_share(peer: int,table: String,sequence: int,reason: String) -> void:
 var state:=share.snapshot(table) if share.table_for(peer)==table else {}
 if peer==multiplayer.get_unique_id():_receive_share_error(table,sequence,reason,state)
 elif game.session.peer_connected_now(peer):_shared_error.rpc_id(peer,table,sequence,reason,state)

@rpc("authority","call_remote","reliable",6)
func _shared_error(table: String,sequence: int,reason: String,state: Dictionary) -> void:
 if multiplayer.get_remote_sender_id()==1:_receive_share_error(table,sequence,reason,state)

func _receive_share_error(table: String,sequence: int,reason: String,state: Dictionary) -> void:
 if table!=share_table or not panel_open():return
 if not workspace.shared_mode:
  share_table="";_update_share_controls()
 elif state.is_empty():
  _checkpoint_shared_draft()
  workspace.shared_save=Callable()
  workspace.close()
  _leave_shared()
  workspace.open(private_identity)
  _update_share_controls()
 elif not share_pending.is_empty() and int(share_pending.sequence)==sequence:
  share_pending={};share_ack={}
  workspace.dirty=true
  if not state.is_empty() and _valid_shared(state):share_inbox=state
 workspace.status.text=reason

func _process(delta: float) -> void:
 if not is_instance_valid(game) or not game.session.online:return
 _reconcile_shared()
 # Keep the submitted base until its acknowledgement is consumed. A lost
 # response must not stall all future edits; resend the identical operation.
 if panel_open() and not share_pending.is_empty() and share_ack.is_empty() and Time.get_ticks_msec()-int(share_pending.sent_at)>=SHARE_RETRY_MS:
  share_pending.sent_at=Time.get_ticks_msec()
  _send_share("save",share_table,int(share_pending.revision),share_pending.items,int(share_pending.sequence))
 if not multiplayer.is_server():return
 share_clock+=delta
 if share_clock>=.5:share_clock=0.0;_prune_shared()

func _prune_shared() -> void:
 if not is_instance_valid(game) or not multiplayer.is_server():return
 for table in share.tables:
  var changed:=false
  for peer in share.tables[table].members.duplicate():
   if not _share_allowed(int(peer),str(table)):
    share.leave(int(peer),str(table));share_last_save.erase(peer);share_receipts.erase(peer);changed=true
    _reject_share(int(peer),str(table),0,"You have left this study table.")
  if changed:_broadcast_shared(str(table))

func _reset_shared_session() -> void:
 close_panel(false)
 share.configure(tables.map(func(table):return str(table.name)))
 share_last_save.clear();share_receipts.clear()

func _material(color: String) -> StandardMaterial3D:
 if not mats.has(color):
  var mat:=StandardMaterial3D.new();mat.albedo_color=Color(color);mat.roughness=.58;mats[color]=mat
 return mats[color]
func _box(parent: Node3D,pos: Vector3,size: Vector3,color: String) -> void:
 var mesh:=BoxMesh.new();mesh.size=size
 var node:=MeshInstance3D.new();node.position=pos;node.mesh=mesh;node.material_override=_material(color);parent.add_child(node)
func _body(pos: Vector3,size: Vector3,color: String,role: String) -> StaticBody3D:
 var body:=StaticBody3D.new();body.position=pos;body.collision_mask=0;body.set_meta("role",role);add_child(body)
 var hit:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size;hit.shape=shape;body.add_child(hit)
 _box(body,Vector3.ZERO,size,color)
 return body
