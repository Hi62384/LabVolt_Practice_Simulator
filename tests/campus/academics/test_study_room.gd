extends SceneTree
func _initialize():call_deferred("run")
func run():
 var game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
 for i in 4:await physics_frame
 var room: Dictionary=game.campus.registry.get_room("study")
 assert(room.get("size",[]).size()==3 and float(room["size"][0])==10.0 and float(room["size"][2])==8.0)
 assert(game.campus.registry.locate(Vector3(5,5.1,33))=="study")
 game.school._ensure_classroom_whiteboards()
 var board: Dictionary={}
 for paper in game.school.papers.values():
  if paper.get("classroom_board","")=="study":board=paper
 assert(not board.is_empty() and board.board_size.x>=5.0)
 assert(game.campus.registry.locate(board.position)=="study")
 var study: Node3D=game.campus.get_node("QuietStudy")
 assert(game.campus_services.quiet_study==study)
 assert(study.tables.size()==2)
 var chairs: Array[Node3D]=[]
 for chair in game.chairs:
  if chair.name.begins_with("StudyRollingChair_"):chairs.append(chair)
 assert(chairs.size()==16)
 for table in study.tables:
  assert(table.get_meta("role")=="table" and table.get_meta("label")=="Study Table" and table.get_meta("study_table"))
  assert(game.campus.registry.room_contains("study",table.global_position))
  var count:=0
  for chair in chairs:
   if chair.get_meta("study_table")==table.name:
    count+=1
    assert(game.campus.registry.room_contains("study",chair.global_position))
    var relative: Vector3=table.to_local(chair.global_position)
    assert(absf(relative.x)>=1.0 or absf(relative.z)>=1.85)
   for other in chairs:
    if other!=chair:
     assert(Vector2(chair.position.x-other.position.x,chair.position.z-other.position.z).length()>.72)
  assert(count==8)
 # Both real tabletop targets open the same empty local interface, while
 # the ordinary role and physics collider remain available for placement.
 game.capture()
 game.player.global_position=study.global_position+Vector3(0,.1,2.8)
 game.campus.set_viewer_position(game.player.global_position)
 game.campus.request_room("study")
 game.campus.streamer.advance(0)
 assert(study.visible)
 for table in study.tables:
  game.player.global_position=table.global_position+Vector3(0,-.63,2.8)
  assert(table.collision_layer==1)
  await physics_frame
  var query:=PhysicsRayQueryParameters3D.create(table.global_position+Vector3.UP,table.global_position-Vector3.UP*.1,5)
  var hit:=root.world_3d.direct_space_state.intersect_ray(query)
  assert(hit.get("collider")==table)
  game.current_target=table
  game.activate()
  assert(study.panel_open() and study.active_table==table)
  assert(study.panel_body.get_child_count()==0)
  assert(not game.player.enabled and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE)
  if table==study.tables[0]:
   study.close_button.pressed.emit()
  else:
   var escape:=InputEventKey.new()
   escape.pressed=true;escape.physical_keycode=KEY_ESCAPE
   game._input(escape)
  assert(not study.panel_open() and study.active_table==null)
  assert(game.player.enabled and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and not game.front.screen.visible)
 # An out-of-room player cannot open the interface using a stale target.
 game.player.global_position=study.global_position+Vector3(0,-5,0)
 game.current_target=study.tables[0]
 game.activate()
 assert(not study.panel_open())
 print("STUDY_TABLES PASS")
 quit()
