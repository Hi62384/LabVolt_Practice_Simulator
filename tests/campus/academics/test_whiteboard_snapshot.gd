extends SceneTree
const School=preload("res://scripts/school_session.gd")
const TeachingBoard=preload("res://scripts/campus/academics/teaching_board.gd")
const Motion=preload("res://scripts/campus/academics/character_motion.gd")
const Toon=preload("res://scripts/toon_character.gd")

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var state=preload("res://scripts/campus/academics/lesson_board_state.gd")
	var note: Dictionary={}
	for i in 6:
		note=state.prepare_note(note,"draw"+str(i),0,{"board_command":{"op":"draw","id":"line"+str(i),"paths":[[[100+i*120,400],[180+i*120,440]]]}},0.)
		assert(not note.is_empty())
	assert(state.settled_objects(note).size()==6)
	var moved: Dictionary=state.prepare_note(note,"move",0,{"board_command":{"op":"move","id":"line0","position":[120,560]}},0.)
	assert(state.settled_objects(moved).size()==6)
	assert(state.settled_objects(moved).any(func(item):return item.id=="line0" and item.position==Vector2(120,560)))
	assert(state.prepare_note(moved,"invalid",0,{"board_command":{"op":"draw","id":"bad","paths":[[[-100,0],[20,20]]]}},0.).is_empty())
	assert(state.prepare_note(moved,"duplicate",0,{"board_command":{"op":"draw","id":"line1","paths":[[[20,20],[80,80]]]}},0.).is_empty())
	var erased: Dictionary=state.prepare_note(moved,"erase",0,{"board_command":{"op":"erase","id":"line1"}},0.)
	assert(state.settled_objects(erased).size()==5)
	var region: Dictionary=state.prepare_note(erased,"region",0,{"board_command":{"op":"erase_region","rect":[90,530,150,590]}},0.)
	# A rectangular eraser clips the intersecting ink, not the whole object.
	# The moved line crosses both sides of the wipe and must retain both tails.
	assert(not region.is_empty() and region.target_ids==["line0"])
	var outside: Array=state.settled_objects(region)
	assert(outside.size()==5,"A partial wipe must preserve the surviving object identity.")
	var survivor: Dictionary=outside.filter(func(item):return item.id=="line0")[0]
	assert(survivor.partial_erase and survivor.position==Vector2(120,560) and survivor.paths.size()==2)
	var expected: Array[PackedVector2Array]=[PackedVector2Array([Vector2(-40,-20),Vector2(-30,-15)]),PackedVector2Array([Vector2(30,15),Vector2(40,20)])]
	for fragment in expected.size():
		assert(survivor.paths[fragment].size()==2)
		for endpoint in 2:
			assert(survivor.paths[fragment][endpoint].is_equal_approx(expected[fragment][endpoint]),"Partial wipe changed ink outside the requested rectangle.")
	for item: Dictionary in state.settled_objects(erased):
		if item.id!="line0":assert(outside.any(func(retained):return retained==item),"Partial wipe modified unrelated ink.")
	assert(not state.settled_objects(erased).any(func(item):return item.get("partial_erase",false)),"Preview mutated the original drawing.")
	# A subsequent region containing both residual fragments removes the object;
	# unrelated drawings remain, and full clear still removes the entire document.
	var contained: Dictionary=state.prepare_note(region,"contained",0,{"board_command":{"op":"erase_region","rect":[70,520,170,600]}},0.)
	assert(not contained.is_empty() and state.settled_objects(contained).size()==4)
	assert(not state.settled_objects(contained).any(func(item):return item.id=="line0"))
	var cleared: Dictionary=state.prepare_note(region,"clear",0,{"board_command":{"op":"clear"}},0.)
	assert(not cleared.is_empty() and state.settled_objects(cleared).is_empty())
	var shapes: Array=[{"op":"draw","id":"source","shape":"ellipse","rect":[100,100,200,200],"label":"Source"},{"op":"draw","id":"load","shape":"rectangle","rect":[400,100,500,200]},{"op":"draw","id":"wire","shape":"connect","from_id":"source","to_id":"load"},{"op":"group","group":"circuit","ids":["source","load","wire"]}]
	assert(state.validate_batch({},shapes,1))
	assert(not state.validate_batch({},[shapes[0],{"op":"draw","id":"invalid","shape":"connect","from_id":"source","to_id":"missing"}],1))
	var document: Dictionary={}
	for index in shapes.size():
		document=state.prepare_note(document,"shape"+str(index),1,{"board_command":shapes[index]},0.)
		assert(not document.is_empty())
	var grouped: Array=state.settled_objects(document)
	assert(grouped.size()==3 and grouped.all(func(item):return item.group=="circuit"))
	var selected: Dictionary=state.prepare_note(document,"select",1,{"board_command":{"op":"select","ids":["load"]}},0.)
	assert(state.settled_objects(selected).filter(func(item):return item.selected).size()==1)
	var shifted: Dictionary=state.prepare_note(selected,"shift",1,{"board_command":{"op":"move_group","group":"circuit","delta":[0,100]}},0.)
	assert(state.settled_objects(shifted).any(func(item):return item.id=="source" and item.position==Vector2(150,250)))
	assert(state.prepare_note(shifted,"invalid_move",1,{"board_command":{"op":"move_group","group":"circuit","delta":[0,600]}},0.).is_empty())
	assert(state.settled_objects(shifted).size()==3)
	var marked: Dictionary=state.prepare_note(shifted,"highlight",1,{"board_command":{"op":"highlight_group","group":"circuit","enabled":true}},0.)
	assert(state.settled_objects(marked).all(func(item):return item.highlighted))
	var grid: Dictionary=state.prepare_note(marked,"table",1,{"board_command":{"op":"draw","id":"table","shape":"table","rect":[700,100,1000,350],"rows":4,"columns":3}},0.)
	assert(state.settled_objects(grid).size()==4)
	var group_erased: Dictionary=state.prepare_note(grid,"group_erase",1,{"board_command":{"op":"erase_group","group":"circuit"}},0.)
	assert(state.settled_objects(group_erased).size()==1 and state.settled_objects(group_erased)[0].id=="table")
	var host:=School.new()
	root.add_child(host)
	host.project={"title":"Lesson","questions":[]}
	host.papers[7]={"id":7,"owner":0,"identity":"host-only-token","classroom_board":"ety155_lecture","position":Vector3(26,7.28,-2.7),"project":{"title":"Classroom whiteboard","questions":[]},"lesson":false,"mark":{},"answers":{},"strokes":{},"annotations":{},"revision":1,"board_lines":[[Vector2(.1,.2),Vector2(.4,.3)]],"board_notes":[{"text":"I = V / R"}]}
	var observer: Dictionary=host._public_state(2)
	assert(observer.papers[7].board_lines.size()==1 and observer.papers[7].board_notes[0].text=="I = V / R")
	assert(not observer.papers[7].has("identity"))
	host.papers[7].board_lines.append([Vector2(.4,.3),Vector2(.6,.5)])
	host.papers[7].board_notes.append({"text":"I = 6 mA"})
	host.papers[7].revision=2
	assert(observer.papers[7].board_lines.size()==1)
	var late_join: Dictionary=host._public_state(3)
	assert(late_join.papers[7].board_lines.size()==2 and late_join.papers[7].board_notes.size()==2)
	var client:=School.new()
	root.add_child(client)
	client._snapshot(late_join)
	assert(client.papers[7].revision==2 and client.papers[7].board_lines.size()==2 and client.papers[7].board_notes[1].text=="I = 6 mA")
	if not await verify_note_reveal():
		push_error("The lecture board did not reveal and erase its trace correctly.")
		quit(1)
		return
	var display:=TeachingBoard.new()
	root.add_child(display)
	display.set_room_active(true)
	display.show_public_content({"phase":"freeplay","heading":"M203","stage":{"text":"Computer classroom"}})
	if not display.projector_root.visible or display.column.get_child_count()<2:
		push_error("Dedicated public display must remain visible without a lecture slide.")
		quit(1)
		return
	display.show_public_content({"phase":"lesson","heading":"M203","stage":{"text":"Current and voltage","required_fact_ids":["example"]}})
	if not display.projector_root.visible or not is_instance_valid(display.lesson_words):
		push_error("Dedicated display must retain released lesson content.")
		quit(1)
		return
	display.queue_free()
	print("WHITEBOARD_SNAPSHOT PASS")
	client.queue_free();host.queue_free();quit(0)

func verify_note_reveal() -> bool:
	var board:=TeachingBoard.new()
	root.add_child(board)
	board.set_room_active(true)
	var path:=PackedVector2Array([Vector2.ZERO,Vector2(60.,0.),Vector2(60.,60.)])
	var note:={"id":"voltage-trace","trace":path,"duration":20.,"finish_at":Time.get_unix_time_from_system()+15.}
	board.show_board_note(note)
	if not board.viewport.transparent_bg or board.projector_root.visible or board.viewport!=board.projector_viewport or board.surface!=board.projector_surface:
		board.queue_free();return false
	var drawn:=board.drawn_note.points
	if drawn.size()!=2 or not is_equal_approx(drawn[1].y,0.) or absf(drawn[1].x-30.)>1.:
		board.queue_free()
		return false
	board.position=Vector3(2.,3.,4.)
	board.rotation.y=PI
	var target:=board.stroke_target()
	var expected:=Vector3(2.-drawn[1].x*5.55/1600.,3.-215.*2.43/700.,4.)
	if not target.is_equal_approx(expected) or not verify_board_tool(target):
		board.queue_free()
		return false
	# An existing smaller saved physical board uses its actual world geometry.
	board.mount_on_whiteboard(Vector3(2.,3.,4.),Vector3.BACK,Vector2(5.4,1.62))
	var fitted:=board.writing_size
	var physical_expected:=Vector3(2.+drawn[1].x*fitted.x/1600.,3.-215.*fitted.y/700.,4.006)
	if fitted.x>5.4 or fitted.y>1.62 or not board.stroke_target().is_equal_approx(physical_expected):
		board.queue_free();return false
	var ink_signature:=board.note_signature
	board.show_presentation_slide({"id":"projection-regression","title":"Temporary slide","pages":["A circuit example"],"duration":5.,"finish_at":Time.get_unix_time_from_system()+5.})
	if not board.projector_root.visible or board.note_signature!=ink_signature or board.drawn_note.points.is_empty():
		board.queue_free();return false
	board.show_presentation_slide({})
	if board.projector_root.visible or board.note_signature!=ink_signature or board.drawn_note.points.is_empty():
		board.queue_free();return false
	note.id="voltage-trace-erase"
	note.erasing=true
	note.duration=.18
	note.finish_at=Time.get_unix_time_from_system()+.18
	board.show_board_note(note)
	if board.drawn_note.points.size()<2 or board.stroke_gesture()!="erase_board":
		board.queue_free()
		return false
	await create_timer(.28).timeout
	var cleared:=board.drawn_note.points.is_empty() and not board.stroke_target().is_finite() and board.stroke_gesture().is_empty()
	board.queue_free()
	return cleared

func verify_board_tool(target: Vector3) -> bool:
	var teacher:=Toon.build({})
	root.add_child(teacher)
	var arm:=teacher.get_node("Body/ArmR") as Node3D
	Motion.express(teacher,"steady",4.,"write_board",0.,target,{}, {},Vector3.INF,true)
	var marker:=arm.get_node_or_null("ClassroomMarker") as MeshInstance3D
	var aimed:=marker!=null and marker.visible and (-arm.global_basis.y.normalized()).dot(arm.global_position.direction_to(target))>.999
	var contact:=arm.global_position+Vector3(.08,.12,.54)
	Motion.express(teacher,"steady",4.,"write_board",0.,contact,{}, {},Vector3.INF,true)
	var marker_tip:=marker.to_global(Vector3.DOWN*(marker.mesh as BoxMesh).size.y*.5)
	var touched:=marker_tip.distance_to(contact)<.005
	Motion.express(teacher,"steady",4.,"erase_board",0.,target,{}, {},Vector3.INF,true)
	var eraser:=arm.get_node_or_null("ClassroomEraser") as MeshInstance3D
	var switched:=eraser!=null and eraser.visible
	Motion.express(teacher,"steady",4.)
	var hidden:=eraser!=null and not eraser.visible
	teacher.queue_free()
	return aimed and touched and switched and hidden
