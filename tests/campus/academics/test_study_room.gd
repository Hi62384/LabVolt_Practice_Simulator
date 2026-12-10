extends SceneTree
func _initialize():call_deferred("run")

func _check(condition: bool, message: String) -> bool:
 if not condition:
  push_error("STUDY_TABLES FAIL: "+message)
  quit(1)
 return condition

func run():
 var game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
 for i in 4:await physics_frame
 var room: Dictionary=game.campus.registry.get_room("study")
 if not _check(room.get("size",[]).size()==3 and float(room["size"][0])==10.0 and float(room["size"][2])==8.0,"Study room contract: room.get(\"size\",[]).size()==3 and float(room[\"size\"][0])==10.0 and float(room[\"size\"][2])==8.0"):return
 if not _check(game.campus.registry.locate(Vector3(5,5.1,33))=="study","Study room contract: game.campus.registry.locate(Vector3(5,5.1,33))==\"study\""):return
 game.school._ensure_classroom_whiteboards()
 var board: Dictionary={}
 for paper in game.school.papers.values():
  if paper.get("classroom_board","")=="study":board=paper
 if not _check(not board.is_empty() and board.board_size.x>=5.0,"Study room contract: not board.is_empty() and board.board_size.x>=5.0"):return
 if not _check(game.campus.registry.locate(board.position)=="study","Study room contract: game.campus.registry.locate(board.position)==\"study\""):return
 var study: Node3D=game.campus.get_node("QuietStudy")
 if not _check(game.campus_services.quiet_study==study,"Study room contract: game.campus_services.quiet_study==study"):return
 if not _check(study.tables.size()==2,"Study room contract: study.tables.size()==2"):return
 var chairs: Array[Node3D]=[]
 for chair in game.chairs:
  if chair.name.begins_with("StudyRollingChair_"):chairs.append(chair)
 if not _check(chairs.size()==16,"Study room contract: chairs.size()==16"):return
 for table in study.tables:
  if not _check(table.get_meta("role")=="table" and table.get_meta("label")=="Study Table" and table.get_meta("study_table"),"Study room contract: table.get_meta(\"role\")==\"table\" and table.get_meta(\"label\")==\"Study Table\" and table.get_meta(\"study_table\")"):return
  if not _check(game.campus.registry.room_contains("study",table.global_position),"Study room contract: game.campus.registry.room_contains(\"study\",table.global_position)"):return
  var count:=0
  for chair in chairs:
   if chair.get_meta("study_table")==table.name:
    count+=1
    if not _check(game.campus.registry.room_contains("study",chair.global_position),"Study room contract: game.campus.registry.room_contains(\"study\",chair.global_position)"):return
    var relative: Vector3=table.to_local(chair.global_position)
    if not _check(absf(relative.x)>=1.0 or absf(relative.z)>=1.85,"Study room contract: absf(relative.x)>=1.0 or absf(relative.z)>=1.85"):return
   for other in chairs:
    if other!=chair:
     if not _check(Vector2(chair.position.x-other.position.x,chair.position.z-other.position.z).length()>.72,"Study room contract: Vector2(chair.position.x-other.position.x,chair.position.z-other.position.z).length()>.72"):return
  if not _check(count==8,"Study room contract: count==8"):return
 # Both real tabletop targets open the decorated local desk interface, while
 # the ordinary role and physics collider remain available for placement.
 # The headless DisplayServer in Godot 4.5.1 discards mouse_set_mode
 # and always returns MOUSE_MODE_VISIBLE. A native run checks the
 # actual cursor mode; both runs must check gameplay state.
 var has_display:=DisplayServer.get_name()!="headless"
 if not has_display:print("STUDY_TABLES: headless cursor capture is not observable")
 game.capture()
 if not _check(game.player.enabled and game.front.in_game and not game.front.screen.visible,"gameplay must be active before opening a table"):return
 if has_display and not _check(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"initial gameplay cursor capture"):return
 game.player.global_position=study.global_position+Vector3(0,.1,2.8)
 game.campus.set_viewer_position(game.player.global_position)
 game.campus.request_room("study")
 game.campus.streamer.advance(0)
 if not _check(study.visible,"Study room contract: study.visible"):return
 for table in study.tables:
  game.player.global_position=table.global_position+Vector3(0,-.63,2.8)
  if not _check(table.collision_layer==1,"Study room contract: table.collision_layer==1"):return
  await physics_frame
  var query:=PhysicsRayQueryParameters3D.create(table.global_position+Vector3.UP,table.global_position-Vector3.UP*.1,5)
  var hit:=root.world_3d.direct_space_state.intersect_ray(query)
  if not _check(hit.get("collider")==table,"Study room contract: hit.get(\"collider\")==table"):return
  game.current_target=table
  game.activate()
  if not _check(study.panel_open() and study.active_table==table,"Study room contract: study.panel_open() and study.active_table==table"):return
  if not _check(study.panel_body.get_child_count()==0,"reserved study workspace must remain empty"):return
  if not _check(study.desk_view is TextureRect and study.desk_view.texture!=null,"decorated desk illustration is loaded"):return
  if not _check(study.desk_view.texture.get_size()==Vector2(1600,800),"desk artwork has expected overhead aspect"):return
  if not _check(study.table_caption.text==("Table %02d" % (study.tables.find(table)+1)),"desk header follows selected table"):return
  if not _check(study.desk_view.mouse_filter==Control.MOUSE_FILTER_IGNORE and study.panel_body.mouse_filter==Control.MOUSE_FILTER_IGNORE,"art and empty workspace must not intercept future item controls"):return
  # Containers sort on idle, so measure the actual frame after layout.
  await process_frame
  await process_frame
  var art_rect: Rect2=study.desk_view.get_global_rect()
  var workspace_rect: Rect2=study.panel_body.get_global_rect()
  if not _check(art_rect.size.x>0 and art_rect.size.y>0 and absf(art_rect.size.aspect()-2.0)<.02,"desk illustration is fitted without stretching"):return
  if not _check(art_rect.encloses(workspace_rect) and workspace_rect.size.x>0 and workspace_rect.size.y>0,"empty workspace stays aligned inside artwork"):return
  if not _check(root.get_visible_rect().grow(1).encloses(art_rect),"desk art remains inside the viewport"):return
  if not _check(root.get_visible_rect().grow(1).encloses(study.close_button.get_global_rect()),"Close is within viewport"):return
  if not _check(not game.player.enabled and game.front.in_game and not game.front.screen.visible,"opening the table must suspend controls without leaving gameplay"):return
  if has_display and not _check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"opening the table must release the cursor"):return
  # Gameplay shortcuts must not open another overlay behind the study UI.
  var inventory:=InputEventKey.new()
  inventory.pressed=true;inventory.physical_keycode=KEY_TAB
  game._input(inventory)
  if not _check(study.panel_open() and not game.electronics.active,"inventory must not open behind the study panel"):return
  if table==study.tables[0]:
   study.close_button.pressed.emit()
  else:
   var escape:=InputEventKey.new()
   escape.pressed=true;escape.physical_keycode=KEY_ESCAPE
   game._input(escape)
  var method: String="Close button" if table==study.tables[0] else "Escape"
  if not _check(not study.panel_open() and study.active_table==null,method+" must close the table and clear its selection"):return
  if not _check(game.player.enabled and game.front.in_game and not game.front.screen.visible and not paused,method+" must restore gameplay without opening pause menu"):return
  if has_display and not _check(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,method+" must recapture the cursor"):return
  print("STUDY_TABLES: "+method+" restored gameplay")
 # An out-of-room player cannot open the interface using a stale target.
 game.player.global_position=study.global_position+Vector3(0,-5,0)
 game.current_target=study.tables[0]
 game.activate()
 if not _check(not study.panel_open(),"Study room contract: not study.panel_open()"):return
 # Session reset/leave cleanup must not accidentally recapture gameplay.
 game.player.global_position=study.global_position+Vector3(0,.1,2.8)
 game.current_target=study.tables[0]
 game.activate()
 if not _check(study.panel_open(),"table must reopen after dismissal"):return
 study.close_panel(false)
 if not _check(not study.panel_open() and study.active_table==null and not game.player.enabled,"transition cleanup must not resume controls"):return
 game.capture()
 print("STUDY_TABLES PASS")
 quit()
