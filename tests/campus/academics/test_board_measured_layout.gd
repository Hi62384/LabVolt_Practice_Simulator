extends SceneTree
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Layout=preload("res://scripts/campus/academics/board_layout.gd")
const Commands=preload("res://scripts/campus/academics/board_commands.gd")
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
var checks:=0
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value
func run() -> void:
	var note: Dictionary={}
	for index in 16:
		note=State.prepare_note(note,"measured_"+str(index),0,{"type":"write_board","board_text":"V = IR","fact":"The complete authoritative explanation remains in narration.","objective_curriculum":true},100.)
		if not check(not note.is_empty(),"Full board should fit sixteen measured short formula objects"):return
	var objects:=State.settled_objects(note)
	if not check(objects.size()==16 and objects[0].text=="V = IR","Concise board text must not become the narration paragraph"):return
	if not check(objects.any(func(item):return item.position.y<470.),"Generic packing must use available board space beyond the former narrow strip"):return
	for i in objects.size():
		if not check(Layout.CANVAS.encloses(Layout.object_bounds(objects[i])),"Ink extends beyond canvas margins"):return
		for j in range(i+1,objects.size()):
			if not check(not Layout.object_bounds(objects[i]).intersects(Layout.object_bounds(objects[j])),"Measured formula objects overlap %s %s"%[Layout.object_bounds(objects[i]),Layout.object_bounds(objects[j])]):return
	var limited:=Rect2(20,400,1560,280)
	var note_in_reach:=State.prepare_note({},"reachable",0,{"type":"write_board","board_text":"I = V/R","objective_curriculum":true,"board_region":limited},100.)
	if not check(not note_in_reach.is_empty() and limited.encloses(Layout.object_bounds(note_in_reach.objects[0])),"Host reach restriction must constrain automatic writing"):return
	if not check(State.prepare_note({},"unreachable",0,{"type":"write_board","board_text":"I = V/R","objective_curriculum":true,"board_region":Rect2(20,400,10,10)},100.).is_empty(),"Unreadable or unreachable geometry must fail instead of being shrunk"):return
	# A standalone requested circuit should grow in a free writing band without
	# changing normal prepared diagram scale or colliding with reserved ink.
	var wide_reach:=Rect2(20,340,1560,340)
	for shape in ["series","parallel"]:
		var cmd:={"op":"draw","id":"larger-"+shape,"lesson_diagram":shape}
		var compact:=State.prepare_note({},"compact",0,{"board_command":cmd,"board_region":wide_reach},100.)
		var expanded:=State.prepare_note({},"expanded",0,{"board_command":cmd,"board_region":wide_reach,"prefer_large_semantic":true},100.)
		if not check(not compact.is_empty() and not expanded.is_empty(),"Standalone circuit did not fit a wide reachable band"):return
		if not check(expanded.objects[0].size.x>compact.objects[0].size.x*1.2 and wide_reach.encloses(Layout.object_bounds(expanded.objects[0])),"Requested circuit did not enlarge safely"):return
		var obstruction:={"id":"reserved","position":Vector2(420,510),"size":Vector2(800,340)}
		var fitted:=State.prepare_note({},"obstruction",0,{"board_command":cmd,"board_region":wide_reach,"prefer_large_semantic":true,"external_board_objects":[obstruction]},100.)
		if not check(not fitted.is_empty() and wide_reach.encloses(Layout.object_bounds(fitted.objects[0])) and not Layout.object_bounds(fitted.objects[0]).intersects(Layout.object_bounds(obstruction)),"Larger question diagram ignored reserved ink"):return
	var first:=State.prepare_note({},"first",0,{"board_command":{"op":"draw","id":"equation","text":"I = V/R","position":[400,500]}},100.)
	if not check(not first.is_empty(),"Explicit initial equation"):return
	if not check(State.prepare_note(first,"overlap",0,{"board_command":{"op":"draw","id":"overlap","text":"V = IR","position":[400,500]}},100.).is_empty(),"Unrelated explicit drawings must reject overlap"):return
	var automatic:=State.prepare_note(first,"auto",0,{"board_command":{"op":"draw","id":"automatic","text":"P = VI"}},100.)
	if not check(not automatic.is_empty(),"Declarative writing needs no model-generated pixel coordinates"):return
	var moved:=State.prepare_note(first,"move",0,{"board_command":{"op":"move","id":"equation","position":[1000,500]}},100.)
	if not check(moved.has("phases") and moved.phases[0].kind=="erase" and moved.phases[-1].kind=="write","Moving ink must erase then physically rewrite, never teleport"):return
	if not check(moved.objects.size()==2 and State.settled_objects(moved).size()==1 and State.settled_objects(moved)[0].position==Vector2(1000,500),"Animated retired strokes must not leak into settled documents"):return
	var semantic:=JSON.stringify(Commands.context(moved.objects))
	if not check(not "paths" in semantic and not "path_samples" in semantic and "I = V/R" in semantic,"AI board context must contain meaning without rendering coordinates"):return
	var board:=Board.new();root.add_child(board);board.set_room_active(true)
	board.mount_on_whiteboard(Vector3(0,2.18,0),Vector3.BACK,Vector2(5.7,2.55))
	var reach:=board.reachable_ink_region(Vector3(0,1.6,.4),.57)
	if not check(reach.has_area() and reach.position.y<470. and Layout.CANVAS.encloses(reach),"Actual taller shoulder reach must open reachable upper space"):return
	# Player ink is rendered by the interactive paper, but reserves the same
	# physical surface used by teacher strokes and measured educational pages.
	var paper:={"id":91,"revision":1,"board_size":Vector2(5.7,2.55),"board_lines":[{"points":PackedVector2Array([Vector2(.46,.5),Vector2(.54,.5)]),"width":8.}]}
	board.reserve_external_ink(paper)
	if not check(board.external_board_objects.size()==1 and Layout.object_bounds(board.external_board_objects[0]).has_point(Vector2(800,350)),"Normalized player ink must reserve its actual mounted-board position"):return
	var reservation: Rect2=Layout.object_bounds(board.external_board_objects[0])
	board.reserve_external_ink(paper)
	if not check(board.external_board_objects.size()==1 and Layout.object_bounds(board.external_board_objects[0])==reservation,"Unchanged paper revision must reuse its measured reservation"):return
	paper.revision=2;paper.board_lines.append(PackedVector2Array([Vector2(.7,.65),Vector2(.75,.65)]))
	board.reserve_external_ink(paper)
	if not check(board.external_board_objects.size()==2,"Appending player ink must retain previous occupied regions"):return
	var external: Array=board.external_board_objects.duplicate(true)
	var beside_player:=State.prepare_note({},"beside_player",0,{"board_text":"V = IR","objective_curriculum":true,"external_board_objects":external},100.)
	if not check(not beside_player.is_empty() and beside_player.objects.size()==1 and not beside_player.objects[0].id.begins_with("external:"),"Player geometry must remain on its paper rather than entering the teacher document"):return
	for obstacle: Dictionary in external:
		if not check(not Layout.object_bounds(beside_player.objects[0]).intersects(Layout.object_bounds(obstacle)),"Automatic teacher writing overlaps existing player ink"):return
	var blocked_command:={"board_command":{"op":"draw","id":"blocked","text":"V = IR","position":[800,350]},"external_board_objects":external}
	if not check(State.prepare_note({},"blocked",0,blocked_command,100.).is_empty(),"Explicit teacher drawing may not overwrite player ink"):return
	board._layout_page()
	for obstacle: Dictionary in external:
		if not check(not board.layout_diagnostic.region.intersects(Layout.object_bounds(obstacle)),"Educational pages must avoid existing player ink"):return
	paper.revision=3;paper.board_lines.clear();paper.board_notes=["Student observation"]
	board.reserve_external_ink(paper)
	if not check(board.external_board_objects.size()==1 and Layout.object_bounds(board.external_board_objects[0]).position.y>350.,"Shared paper notes panel must reserve its actual lower-board bounds"):return
	paper.revision=4;paper.board_notes.clear()
	board.reserve_external_ink(paper)
	if not check(board.external_board_objects.is_empty(),"Erased player ink and notes must release the occupied surface"):return
	var settled:=first.duplicate(true);settled.finish_at=Time.get_unix_time_from_system()-1.
	board.show_board_note(settled)
	var text:="Voltage is energy transferred per unit charge. Current measures charge per second. Resistance relates voltage and current. ".repeat(20).strip_edges()
	var measured: Dictionary=board._measured_text("Voltage, current and resistance",text)
	if not check(not measured.is_empty() and measured.pages.size()>1,"Long educational text must paginate without reducing font size"):return
	if not check(" ".join(measured.pages).replace("\n"," ")==text,"Measured pages must retain every word"):return
	var page_rect: Rect2=board.layout_diagnostic.region
	if not check(not page_rect.intersects(Layout.object_bounds(first.objects[0])) and board.projector_root.scale==Vector2.ONE,"Page must occupy genuinely free space without scaling across ink"):return
	for index in measured.pages.size():
		var page: Dictionary=board._measured_text("Voltage, current and resistance",text,index)
		var label: Label=page.label
		if not check(label.position.y+board.layout_diagnostic.text_height<=page_rect.size.y-30.,"Measured lines overflow page height"):return
		for line in label.text.split("\n"):
			if not check(ThemeDB.fallback_font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,38).x<=label.size.x+.01,"Measured line overflows width"):return
	var long_title:="A complete explanation of voltage, current and resistance in a series circuit. ".repeat(10).strip_edges()
	var titled: Dictionary=board._measured_text(long_title,"Retain the complete educational heading.")
	if not check(not titled.is_empty() and " ".join(titled.pages).replace("\n"," ").contains(long_title),"Long educational headings must paginate intact rather than losing later heading lines"):return
	# Physical events keep their page position when a question pauses them.
	var event_stage:={"text":text,"paused":false}
	board.show_event_content("ELM253","Check understanding",event_stage,"")
	board.event_page=1;board._show_measured_event()
	event_stage.paused=true
	board.show_event_content("ELM253","Check understanding",event_stage,"Paused")
	var retained_page: int=board.event_page
	var retained_ms: int=board.event_page_remaining_ms
	await create_timer(.04).timeout
	if not check(board.event_paused and board.event_page==retained_page and board.event_page_remaining_ms==retained_ms,"Question pause must preserve the actual educational page and remaining read time"):return
	event_stage.paused=false
	board.show_event_content("ELM253","Check understanding",event_stage,"")
	if not check(not board.event_paused and board.event_page==retained_page,"Resuming a classroom event must not restart its first page"):return
	board.clear_event_content()
	# A very long worked-example page uses measured subpages with a stable
	# progressive reveal across pause/resume, never tiny full-page scaling.
	var slide:={"id":"measured-long","title":"Worked example","pages":[text],"progressive":true,"page_seconds":[40.0],"duration":40.0,"finish_at":Time.get_unix_time_from_system()+20.}
	board.show_presentation_slide(slide)
	if not check(board.measured_subpages>1 and board.measured_subpage>0,"Long examples need measured, readable subpages"):return
	slide.paused_at=Time.get_unix_time_from_system()
	board.show_presentation_slide(slide)
	var frozen_text: String=board.slide_reveal_text.text
	var frozen_count: int=board.slide_reveal_text.visible_characters
	await create_timer(.04).timeout
	board._tick_slide_reveal(1.)
	if not check(board.slide_reveal_text.text==frozen_text and board.slide_reveal_text.visible_characters==frozen_count,"Paused measured worked example changed its exact text/reveal position"):return
	board.show_presentation_slide({})
	var at:=Time.get_unix_time_from_system()
	moved.finish_at=at+moved.duration;moved.paused_at=at
	board.show_board_note(moved)
	var before: Dictionary={}
	for id in board.board_objects:before[id]=board.board_objects[id].reveal
	await create_timer(.06).timeout
	for id in before:
		if not check(board.board_objects[id].reveal==before[id],"Paused erase/rewrite changed ink progress"):return
	board._set_document_progress(1.)
	if not check(board.board_objects[moved.initial_target_id].reveal==0. and board.board_objects.equation.reveal==1.,"Physical transition did not finish both erasure and rewriting"):return
	board._layout_page()
	if not check(board.layout_diagnostic.occupied_objects==1,"Finished physical moves must release their erased original bounds"):return
	var erased:=State.prepare_note(first,"erase_for_page",0,{"type":"erase_board","erase_all":true},at)
	if not check(not erased.is_empty(),"Erase fixture must target the existing teacher ink"):return
	erased.paused_at=at
	board.show_board_note(erased)
	board.show_event_content("ELM253","Clear view",{"text":"Reuse the erased writing area.","paused":true},"")
	board._set_document_progress(1.)
	if not check(board.projector_root.visible and board.layout_diagnostic.occupied_objects==0 and board.layout_diagnostic.region==Layout.CANVAS,"A completed erasure must immediately release invisible ink bounds for the educational page"):return
	board.queue_free();await process_frame
	print("BOARD_MEASURED_LAYOUT PASS checks=",checks," objects=16 text_pages=",measured.pages.size()," unchanged_font=38 exact_reach=true physical_edit=true shared_player_ink=true")
	quit(0)
