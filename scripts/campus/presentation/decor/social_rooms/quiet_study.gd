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
var pass_button: Button
var share_notice: Label
var share_table:=""
var share_revision:=0
var share_editor:=0
var share_clock:=0.0
var share_last_save: Dictionary={}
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
 pass_button=Button.new();pass_button.text="Pass editing turn";pass_button.hide();header.add_child(pass_button)
 pass_button.pressed.connect(_pass_shared_turn)
 header.add_child(close_button)
 close_button.pressed.connect(close_panel)

 # Independent top controls, clipped workspace and bottom storage drawer.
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
 workspace.build_toolbar(toolbar,column)
 panel_layer.hide()

func panel_open() -> bool:
 return is_instance_valid(panel_layer) and panel_layer.visible

func close_panel(resume: bool=true) -> void:
 if not panel_open():return
 if resume and workspace.close_expanded():return
 workspace.close()
 _leave_shared()
 panel_layer.hide()
 active_table=null
 if resume and is_instance_valid(game) and game.front.in_game and not game.front.leaving_game:game.capture()

func _update_share_controls() -> void:
 if not is_instance_valid(share_button):return
 share_button.visible=game.session.online
 share_button.text="Personal desk" if not share_table.is_empty() else "Shared desk"
 share_notice.visible=not share_table.is_empty()
 share_notice.text=("Shared · editing" if share_editor==multiplayer.get_unique_id() else "Shared · viewing") if workspace.shared_mode else "Joining shared desk…"
 pass_button.visible=workspace.shared_mode and workspace.shared_editable and not share_table.is_empty()

func _toggle_shared() -> void:
 if not panel_open() or not game.session.online:return
 if not share_table.is_empty():
  workspace.close()
  _leave_shared()
  workspace.open(private_identity)
  _update_share_controls()
  return
 share_table=str(active_table.name)
 share_revision=0;share_editor=0
 _update_share_controls()
 _send_share("join",share_table,0,[])

func _leave_shared() -> void:
 if share_table.is_empty():return
 var old:=share_table
 share_table="";share_revision=0;share_editor=0
 if game.session.online:_send_share("leave",old,0,[])

func _pass_shared_turn() -> void:
 if share_table.is_empty() or not workspace.shared_editable:return
 workspace._flush_all(true)
 workspace._save()
 if workspace.dirty:return
 _send_share("pass",share_table,share_revision,[])

func _publish_shared(items: Array) -> bool:
 if share_table.is_empty() or not game.session.online or share_editor!=multiplayer.get_unique_id():return false
 var expected:=share_revision
 share_revision+=1
 return _send_share("save",share_table,expected,items)

func _send_share(op: String,table: String,revision: int,items: Array) -> bool:
 if not game.session.online:return false
 if multiplayer.is_server():return _apply_share(multiplayer.get_unique_id(),op,table,revision,items)
 _request_share.rpc_id(1,op,table,revision,items)
 return true

@rpc("any_peer","call_remote","reliable",6)
func _request_share(op: String,table: String,revision: int,items: Array) -> void:
 if multiplayer.is_server():_apply_share(multiplayer.get_remote_sender_id(),op,table,revision,items)

func _share_allowed(peer: int,table: String) -> bool:
 if not game.session.online or not game.session.roster.has(peer) or not game.session.peer_connected_now(peer):return false
 var target: StaticBody3D=null
 for candidate in tables:
  if str(candidate.name)==table:target=candidate;break
 if not is_instance_valid(target):return false
 var point: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
 return point.is_finite() and game.campus.registry.room_contains("study",point) and point.distance_to(target.global_position)<=4.5

func _apply_share(peer: int,op: String,table: String,revision: int,items: Array) -> bool:
 if not multiplayer.is_server() or op.length()>16 or table.length()>32:return false
 if op=="leave":
  if share.leave(peer,table):_broadcast_shared(table)
  share_last_save.erase(peer)
  return true
 if not _share_allowed(peer,table):
  _reject_share(peer,table,"You must remain beside this study table.");return false
 var accepted:=false
 if op=="join" and items.is_empty():
  var old:=share.table_for(peer)
  accepted=share.join(peer,table)
  if not old.is_empty() and old!=table:_broadcast_shared(old)
 elif op=="save":
  # A single editor sends bounded snapshots; reject abusive bursts.
  var now:=Time.get_ticks_msec()
  if now-int(share_last_save.get(peer,-1000))<80:
   _reject_share(peer,table,"Shared desk updates are arriving too quickly.");return false
  share_last_save[peer]=now
  accepted=share.publish(peer,table,revision,items)
 elif op=="pass" and items.is_empty():
  accepted=share.pass_turn(peer,table)
 if accepted:_broadcast_shared(table)
 else:_reject_share(peer,table,"Shared edit rejected: stale turn, invalid content or no other participant.")
 return accepted

func _broadcast_shared(table: String) -> void:
 var data:=share.snapshot(table)
 if data.is_empty():return
 for peer in data.members:
  if not game.session.peer_connected_now(int(peer)):continue
  if int(peer)==multiplayer.get_unique_id():_receive_shared(table,data)
  else:_shared_snapshot.rpc_id(int(peer),table,data)

@rpc("authority","call_remote","reliable",6)
func _shared_snapshot(table: String,data: Dictionary) -> void:
 if multiplayer.get_remote_sender_id()==1:_receive_shared(table,data)

func _receive_shared(table: String,data: Dictionary) -> void:
 if table!=share_table or not panel_open() or not SharedAuthorityValid(data):return
 var previous:=share_editor
 share_editor=int(data.editor)
 var editable:=share_editor==multiplayer.get_unique_id()
 share_revision=maxi(share_revision,int(data.revision)) if editable and previous==share_editor else int(data.revision)
 if not workspace.shared_mode:
  workspace.open("shared:"+table,data.items,editable,_publish_shared)
 elif not editable or previous!=share_editor:
  workspace.install_shared_snapshot(data.items,editable)
 _update_share_controls()

func SharedAuthorityValid(data: Dictionary) -> bool:
 return data.get("editor") is int and data.get("revision") is int and data.get("items") is Array and Share.valid_items(data.items)

func _reject_share(peer: int,table: String,reason: String) -> void:
 var revision:=int(share.snapshot(table).get("revision",0)) if share.table_for(peer)==table else 0
 if peer==multiplayer.get_unique_id():_receive_share_error(table,revision,reason)
 elif game.session.peer_connected_now(peer):_shared_error.rpc_id(peer,table,revision,reason)

@rpc("authority","call_remote","reliable",6)
func _shared_error(table: String,revision: int,reason: String) -> void:
 if multiplayer.get_remote_sender_id()==1:_receive_share_error(table,revision,reason)

func _receive_share_error(table: String,revision: int,reason: String) -> void:
 if table!=share_table or not panel_open():return
 share_revision=revision
 if not workspace.shared_mode:
  share_table="";share_editor=0;_update_share_controls()
 elif workspace.shared_editable:workspace.dirty=true
 workspace.status.text=reason

func _process(delta: float) -> void:
 if not is_instance_valid(game) or not multiplayer.is_server() or not game.session.online:return
 share_clock+=delta
 if share_clock>=.5:share_clock=0.0;_prune_shared()

func _prune_shared() -> void:
 if not is_instance_valid(game) or not multiplayer.is_server():return
 for table in share.tables:
  var changed:=false
  for peer in share.tables[table].members.duplicate():
   if not _share_allowed(int(peer),str(table)):
    share.leave(int(peer),str(table));share_last_save.erase(peer);changed=true
  if changed:_broadcast_shared(str(table))

func _reset_shared_session() -> void:
 close_panel(false)
 share.configure(tables.map(func(table):return str(table.name)))
 share_last_save.clear()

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
