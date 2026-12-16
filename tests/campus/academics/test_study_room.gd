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
 var retained_id: String=""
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
  if not _check(study.panel_body==study.workspace and study.workspace.opened,"interactive study workspace mounted"):return
  if not _check(study.desk_view is TextureRect and study.desk_view.texture!=null,"decorated desk illustration is loaded"):return
  if not _check(study.desk_view.texture.get_size()==Vector2(1600,800),"desk artwork has expected overhead aspect"):return
  if not _check(study.table_caption.text==("Table %02d" % (study.tables.find(table)+1)),"desk header follows selected table"):return
  if not _check(study.desk_view.mouse_filter==Control.MOUSE_FILTER_IGNORE and study.panel_body.mouse_filter==Control.MOUSE_FILTER_IGNORE,"art and workspace background must not intercept item controls"):return
  # Containers sort on idle, so measure the actual frame after layout.
  await process_frame
  await process_frame
  var art_rect: Rect2=study.desk_view.get_global_rect()
  var workspace_rect: Rect2=study.panel_body.get_global_rect()
  if not _check(art_rect.size.x>0 and art_rect.size.y>0 and absf(art_rect.size.aspect()-2.0)<.02,"desk illustration is fitted without stretching"):return
  if not _check(study.workspace.desk_area.get_global_rect().size.x>0 and workspace_rect.size.x>0 and workspace_rect.size.y>0,"interactive workspace stays aligned inside artwork"):return
  if not _check(study.workspace.desk_area.get_global_rect().grow(2).encloses(art_rect),"desk art stays in its own region"):return
  if not _check(not study.workspace.tray.get_global_rect().intersects(study.workspace.desk_area.get_global_rect()),"storage does not overlap the desk"):return
  if not _check(root.get_visible_rect().grow(1).encloses(study.close_button.get_global_rect()),"Close is within viewport"):return
  if not _check(not game.player.enabled and game.front.in_game and not game.front.screen.visible,"opening the table must suspend controls without leaving gameplay"):return
  if has_display and not _check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"opening the table must release the cursor"):return
  if table==study.tables[0]:
   if not await _exercise_workspace(study.workspace):return
   var retained: Dictionary=study.workspace.spawn_item("paper")
   retained_id=str(retained.id)
  else:
   if not _check(study.workspace.model.items.is_empty(),"second table has independent contents"):return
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
 if not _check(not study.workspace.model.find(retained_id).is_empty(),"first table retains its independently saved item"):return
 study.workspace.delete_item(retained_id)
 study.close_panel(false)
 if not _check(not study.panel_open() and study.active_table==null and not game.player.enabled,"transition cleanup must not resume controls"):return
 game.capture()
 print("STUDY_TABLES PASS")
 quit()

func _exercise_workspace(workspace: Control) -> bool:
 if not _check(not workspace.model.identity.is_empty(),"desk has local player identity"):return false
 if not _check(workspace.cards.is_empty(),"fresh desk starts clear"):return false
 # Use the same spawn controls as the player for the first paper.
 var paper_menu: PopupMenu=workspace.spawn_button.get_popup().get_node("PaperTypes")
 paper_menu.id_pressed.emit(1)
 if not _check(workspace.model.items.size()==1 and workspace.model.items[0].ruling=="grid","spawn toolbar creates grid paper"):return false
 var paper: Dictionary=workspace.model.items[0]
 var book: Dictionary=workspace.spawn_item("notebook","hybrid",3)
 var case_item: Dictionary=workspace.spawn_item("pencil_case")
 var first: Dictionary=workspace.spawn_item("calculator")
 var second: Dictionary=workspace.spawn_item("calculator")
 if not _check(workspace.cards.size()==5,"multiple independent live items"):return false
 for id in workspace.cards:
  var shell: Control=workspace.cards[id].shell
  var rect:=Rect2(shell.position,shell.size*shell.scale)
  for other_id in workspace.cards:
   if other_id==id:continue
   var other: Control=workspace.cards[other_id].shell
   if not _check(rect.intersection(Rect2(other.position,other.size*other.scale)).get_area()<rect.get_area()*.12,"new objects have usable nonoverlapping desk positions"):return false
 await process_frame
 await process_frame
 var sheet: Control=workspace.cards[paper.id].page
 if not _check(not sheet.ink.editable and sheet.ruling=="grid","paper ruling and pointer mode"):return false
 workspace.select_tool("pencil")
 if not _check(sheet.ink.editable,"pencil case unlocks drawing"):return false
 var click:=InputEventMouseButton.new()
 click.button_index=MOUSE_BUTTON_LEFT
 click.position=Vector2(100,100)
 click.pressed=true
 sheet.ink._gui_input(click)
 var motion:=InputEventMouseMotion.new()
 motion.position=Vector2(200,180)
 motion.relative=Vector2(100,80)
 motion.button_mask=MOUSE_BUTTON_MASK_LEFT
 sheet.ink._gui_input(motion)
 click.position=motion.position
 click.pressed=false
 sheet.ink._gui_input(click)
 if not _check(paper.strokes.get("0",[]).size()==1,"real ink input updates model"):return false
 workspace.select_tool("text")
 click.pressed=true
 click.position=Vector2(200,250)
 sheet.annotations._gui_input(click)
 if not _check(paper.annotations.get("0",[]).size()==1,"text tool creates saved annotation"):return false
 workspace.select_tool("pencil")
 var book_sheet: Control=workspace.cards[book.id].page
 book_sheet.ink.current=[Vector2(.2,.3),Vector2(.6,.7)]
 book_sheet.ink.finish()
 if not _check(workspace.turn_page(book.id,1) and book_sheet.ink.strokes.is_empty(),"notebook next page independent"):return false
 workspace.cards[book.id].types.select(3)
 workspace.cards[book.id].types.item_selected.emit(3)
 if not _check(book_sheet.ruling=="dotted" and workspace.turn_page(book.id,-1) and book_sheet.ink.strokes.size()==1 and book_sheet.ruling=="lined","hybrid ruling and writing survive page navigation"):return false
 var calc: Control=workspace.cards[first.id].calculator
 calc.display.text="2+3"
 if not _check(calc.evaluate() and is_equal_approx(calc.answer,5.0),"live scientific calculator"):return false
 if not _check(workspace.cards[second.id].calculator.display.text!=calc.display.text,"second calculator is independent"):return false
 workspace._toggle_focus(first.id)
 if not _check(workspace.expanded_id==first.id and workspace.cards[first.id].body.get_parent()!=workspace.cards[first.id].shell,"calculator opens separate view"):return false
 workspace.close_expanded()
 if not _check(workspace.cards[first.id].body.get_parent()==workspace.cards[first.id].shell and is_equal_approx(calc.answer,5.0),"calculator returns without losing state"):return false
 workspace._toggle_focus(book.id)
 if not _check(workspace.focus_id==book.id and is_instance_valid(workspace.expanded) and workspace.cards[book.id].page.get_parent()==workspace.expanded_view,"expand desk item"):return false
 workspace._toggle_focus(book.id)
 if not _check(workspace.focus_id.is_empty() and workspace.cards[book.id].page.get_parent()==workspace.cards[book.id].holder,"return to desk preserves page"):return false
 if not _check(workspace.rename_item(book.id,"My hybrid notes") and workspace.store_item(book.id) and workspace.store_item(first.id),"rename and store notebook/calculator"):return false
 if not _check(not workspace.cards.has(book.id) and book.stored and book.strokes["0"].size()==1,"storage unmounts while retaining contents"):return false
 if not await _capture_native("study-desk-active"):return false
 var identity: String=workspace.model.identity
 workspace.close()
 # Force a disk reload, rather than simply reusing the model in memory.
 workspace.model.identity=""
 workspace.open(identity)
 if not _check(workspace.cards.size()==3 and workspace.model.find(book.id).stored,"desk reopen restores active and stored objects"):return false
 if not _check(workspace.restore_item(book.id) and workspace.restore_item(first.id),"restore stored items"):return false
 if not _check(workspace.cards[book.id].page.ink.strokes.size()==1 and workspace.model.find(book.id).name=="My hybrid notes" and is_equal_approx(workspace.cards[first.id].calculator.answer,5.0),"restored notebook ink and calculator answer"):return false
 if not _check(workspace.store_item(case_item.id) and not workspace.cards[paper.id].page.ink.editable,"removing last pencil case disables drawing"):return false
 if not _check(workspace.restore_item(case_item.id),"restore pencil case"):return false
 workspace.select_tool("eraser")
 sheet=workspace.cards[paper.id].page
 var before: Array=sheet.ink.strokes.duplicate(true)
 sheet.ink.erase_at(Vector2(100,100))
 if not _check(sheet.ink.strokes!=before and workspace.model.find(paper.id).strokes["0"]==sheet.ink.strokes,"eraser updates persisted ink"):return false
 # Native browser is optional on systems without the installed Windows renderer.
 # The live card still builds, provides the existing unavailable-runtime status,
 # and is safely released from the desk when stored.
 var browser: Dictionary=workspace.spawn_item("browser")
 if not _check(not browser.is_empty() and workspace.cards[browser.id].browser.address!=null,"browser viewport mounted"):return false
 workspace._toggle_focus(browser.id)
 if not _check(workspace.expanded_id==browser.id and workspace.cards[browser.id].body.get_parent()!=workspace.cards[browser.id].shell,"browser expands existing live viewport"):return false
 workspace.close_expanded()
 if not _check(workspace.store_item(browser.id) and not workspace.cards.has(browser.id),"browser session unmounted on storage"):return false
 var board: Dictionary=workspace.spawn_item("breadboard")
 if not _check(not board.is_empty() and workspace.cards[board.id].board.physical_surface and not workspace.cards[board.id].has("station"),"empty desk breadboard mounts without creating solver"):return false
 workspace._toggle_focus(board.id)
 if not _check(is_instance_valid(workspace.cards[board.id].get("editor")),"breadboard opens full circuit editor"):return false
 var editor: Control=workspace.cards[board.id].editor
 var design: Dictionary=editor.canvas.board.duplicate(true)
 design.parts=[{"id":"supply","type":"debug_source","a":"A1","b":"F1"},{"id":"load","type":"r1000","a":"B1","b":"G1"}]
 editor.canvas.board=design
 editor.canvas.design_changed.emit(design)
 editor.simulation_button.button_pressed=true
 workspace._step_desk_board(board.id,.01,40)
 var station: RefCounted=workspace.cards[board.id].get("station")
 if not _check(is_instance_valid(station) and station.result.get("ok",false) and absf(absf(float(station.result.get("i",{}).get("board/load",0.0)))-.005)<.00002,"real circuit editor drives a 5V/1k load"):return false
 workspace.close_expanded()
 if not _check(not workspace.cards[board.id].has("editor") and workspace.cards[board.id].board.board.parts.size()==2,"closing breadboard returns to physical view with edited circuit"):return false
 if not _check(workspace.store_item(board.id) and not workspace.cards.has(board.id) and workspace.restore_item(board.id),"circuit storage releases and recreates controls"):return false
 workspace._step_desk_board(board.id,.01,40)
 station=workspace.cards[board.id].get("station")
 if not _check(is_instance_valid(station) and station.result.get("ok",false) and absf(absf(float(station.result.get("i",{}).get("board/load",0.0)))-.005)<.00002,"restored physical circuit simulates"):return false
 if not await _capture_native("study-desk-storage"):return false
 for item in workspace.model.items.duplicate():
  if not _check(workspace.delete_item(item.id),"delete each active or stored item"):return false
 return _check(workspace.cards.is_empty() and workspace.model.items.is_empty(),"desk cleared")

func _capture_native(name: String) -> bool:
 var output:=OS.get_environment("COLLECTED_VISUAL_DIR")
 if output.is_empty() or DisplayServer.get_name()=="headless":return true
 DirAccess.make_dir_recursive_absolute(output)
 await process_frame
 await RenderingServer.frame_post_draw
 var image:=root.get_texture().get_image()
 return _check(image!=null and not image.is_empty() and image.save_png(output.path_join(name+".png"))==OK,"Native screenshot "+name)
