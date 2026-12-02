extends SceneTree
## Lightweight production faculty/board fixtures. No Main scene, provider,
## network peers, or rendered native classroom is claimed by this test.
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
const ROOM:="ety155_lecture"

class Classes extends Node:
	var classes:={}
	var classroom_events: Node
	var publications:=0
	func lecture_paused(_room: String) -> bool:return false
	func _publish() -> void:publications+=1
	func _now() -> float:return Time.get_ticks_msec()/1000.
class School extends Node:
	var activity:={}
	var phase:="freeplay"
	var publications:=0
	func broadcast() -> void:publications+=1
	func classroom_event_activity(_room: String) -> Dictionary:return activity
class EventService extends Node:
	var rooms:={}
class Events extends Node:
	var service:=EventService.new()
	var accept_demo:=false
	func start_minisegment_demo(room: String,_activity: Dictionary,_board: Dictionary,_action: Dictionary,_now: float) -> bool:
		if not accept_demo:return false
		service.rooms[room]={"delivery_receipt":{"resolved":false,"presented":false}}
		return true
class Game extends Node:
	var lecture_classes:=Classes.new()
	var school:=School.new()
	var host_openai: Node
class Player extends Node:
	var active:={}
	var presentations:={}
	var queued:={}
	var awaiting:={}
	func has_suspended(_room: String) -> bool:return false
	func cancellation_revision(_room: String) -> int:return 0
	func was_cancelled(_room: String,_serial: int) -> bool:return false
	func presentation_result(_room: String,_serial: int) -> Dictionary:return {"presented":true,"caption":true}
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var state:={}
	var write_actions: Array[Dictionary]=[]
	var fail_approach:=false
	var publications:=0
	var last_line:=""
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _ai_activity(_room: String) -> Dictionary:return state
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:publications+=1
	func _write_lesson_note(_room: String,_id: String,key: String,owned: Dictionary,segment: int,action: Dictionary,_formal: bool) -> Vector3:
		write_actions.append(action.duplicate(true))
		if fail_approach:return Vector3.INF
		owned.lecture_board_note=State.prepare_note({},key,segment,action,Time.get_unix_time_from_system())
		return Vector3.ZERO
	func _finish_lesson_cue(room: String,_activity: Dictionary,owned: Dictionary,key: String,_board: Dictionary,_formal: bool,text: String,_point: Vector3) -> int:
		_release_lesson_wait(room,owned,key)
		last_line=text
		return 17
	func _prefetch_lesson_content(_room: String,_owned: Dictionary,_board: Dictionary,_action: Dictionary,_teacher: String) -> void:pass

var checks:=0
var evidence:={}
var game: Game
var faculty: Faculty
var board: Node3D

func _initialize() -> void:call_deferred("run")

func run() -> void:
	game=Game.new();game.add_child(game.lecture_classes);game.add_child(game.school)
	var events:=Events.new();game.add_child(events);events.add_child(events.service);game.lecture_classes.classroom_events=events
	faculty=Faculty.new();faculty.game=game;game.add_child(faculty)
	var speech:=Player.new();game.add_child(speech);faculty.speech_player=speech;root.add_child(game)
	board=Board.new();root.add_child(board);board.set_room_active(true)
	var short_text:="I = 12 / 6 = 2 A."
	var long_text:="Identify the voltage in volts and resistance in ohms before substituting into the relationship. "
	long_text+="The resistance controls how much current flows for this fixed potential difference. ".repeat(20)
	long_text+="Final calculation: I = 12 / 6 = 2 A."
	if not check(long_text.length()>1400,"Long fixture must exercise the old clipping boundary"):return
	if not check(Primitives.can_write_text(short_text) and not Primitives.can_write_text(long_text),"Physical fit detection is wrong"):return
	if not check(not Primitives.can_write_text("1234567890123456789012345678901"),"An oversized unbroken word can be silently clipped"):return
	var calculation_note:=State.prepare_note({},"mixed-calculation",0,{"type":"write_board","fact":short_text},1000.)
	var calculation_ink:=preload("res://scripts/campus/academics/board_ink.gd").new()
	calculation_ink.configure(calculation_note.objects[0])
	if not check(calculation_note.objects[0].kind=="text" and not calculation_note.objects[0].paths.is_empty() and calculation_ink.paths==calculation_note.objects[0].paths,"Mixed calculation geometry differs between host and renderer"):return
	# The old weighted-length/200 test treated every pen lift as an ink
	# stroke. The renderer now uses separate timed strokes and keeps long
	# horizontal movement at the teacher's walking speed.
	var calculation_seconds:=float(calculation_note.duration)
	if not check(is_equal_approx(calculation_seconds,maxf(1.2,calculation_ink.total_seconds)) and calculation_seconds<=maxf(1.2,calculation_ink.total_length/200.),"The timed calculation does not match the faster host ink clock"):return
	for stroke: Dictionary in calculation_ink.segments:
		var displacement: Vector2=stroke.b-stroke.a
		var seconds:=float(stroke.seconds)
		if displacement.length_squared()<.000001:continue
		var max_tip_speed:=650. if stroke.ink else (850. if displacement.length()<=80. else 290.)
		if not check(seconds>0. and absf(displacement.x)/seconds<=225.01 and displacement.length()/seconds<=max_tip_speed+.01,"Marker travel exceeds its bounded physical speed"):return
	calculation_ink.free()
	if not check(Primitives.for_action({"fact":"I = V / R"}).kind=="equation","Valid mathematical notation lost the equation renderer"):return
	if not check(State.prepare_note({},"long-direct",0,{"type":"write_board","fact":long_text},1000.).is_empty(),"Direct preparation silently truncates unsupported physical text"):return
	for route in ["room","formal"]:
		if not await execute(route,short_text,true,false):return
		if not await execute(route,long_text,true,false):return
		if not await execute(route,short_text,false,false):return
		if not await execute(route,short_text,true,true):return
		for text in [short_text,long_text,"The derivative is dy/dx = −2x.","1234567890123456789012345678901"]:
			if not await execute(route,text,true,false,"write_board"):return
		for kind in ["physical_demo","write_board","draw_board"]:
			if not await execute_failed_visual(route,kind):return
		if not await execute_demo_receipt(route,false):return
		if not await execute_demo_receipt(route,true):return
	var slide:=State.slide_for({"title":"Ohm's law"},{"type":"static_slide","fact":long_text,"slide_template":"worked_example"},1000.)
	if not check(slide.text==long_text and " ".join(slide.pages)==long_text,"A long worked example lost trusted text"):return
	if not check(str(slide.pages[-1])=="Final calculation: I = 12 / 6 = 2 A.","The final calculation was split or truncated"):return
	var cursor:=1000.
	for index in slide.pages.size():
		var progress:=State.slide_progress(slide,cursor+.25)
		if not check(int(progress.index)==index and float(progress.reveal)>0. and float(progress.reveal)<1.,"Worked page did not progressively reveal"):return
		cursor+=float(slide.page_seconds[index])
	if not check(not State.slide_progress(slide,float(slide.finish_at)-.1).complete and State.slide_progress(slide,float(slide.finish_at)).complete,"Final page reading time was skipped"):return
	var static_slide:=State.slide_for({"title":"Concept"},{"type":"static_slide","fact":long_text},1000.)
	if not check(static_slide.text==long_text and " ".join(static_slide.pages)==long_text and not static_slide.progressive,"Static slides silently clip the complete fact"):return
	var pause_at:=1000.+float(slide.page_seconds[0])+1.25
	var paused_state:={"lecture_presentation_slide":slide}
	var before:=State.slide_progress(slide,pause_at)
	if not check(State.set_pause(paused_state,"question",true,pause_at),"A slide without a board note did not pause"):return
	if not check(State.set_pause(paused_state,"unattended",true,pause_at+1.),"Overlapping slide interruption was ignored"):return
	if not check(State.slide_progress(slide,pause_at+600.)==before,"A question consumed slide progress"):return
	if not check(State.set_pause(paused_state,"question",false,pause_at+3.) and slide.has("paused_at"),"A second interruption was resumed early"):return
	var old_finish:=float(slide.finish_at)
	if not check(State.set_pause(paused_state,"unattended",false,pause_at+8.),"Slide did not resume"):return
	if not check(is_equal_approx(float(slide.finish_at),old_finish+8.) and State.slide_progress(slide,pause_at+8.)==before,"Slide resume restarted or skipped its calculation"):return
	for skew in [-120.,120.]:
		var host_now:=pause_at+8.5
		var received:=State.receive_slide(State.project_slide(slide,host_now),host_now+skew)
		if not check(State.slide_progress(received,host_now+skew+1.)==State.slide_progress(slide,host_now+1.),"A skewed late join restarted slide pages"):return
		if not check(State.set_pause(paused_state,"question",true,host_now+1.),"Late-join pause failed"):return
		received=State.receive_slide(State.project_slide(slide,host_now+2.),host_now+skew+2.)
		if not check(State.slide_progress(received,host_now+skew+100.)==State.slide_progress(slide,host_now+2.),"A paused late join used its local wall clock"):return
		State.set_pause(paused_state,"question",false,host_now+3.)
	if not renderer_checks(long_text):return
	if not transition_checks():return
	var presentation:=preload("res://scripts/campus/courses/course_provider.gd").teaching("ETY155","lecture",3)
	var planned:=preload("res://scripts/campus/academics/class_lesson_plan.gd").build(presentation,{},3,true)
	var eligible:=0;var total:=0
	for stage: Dictionary in planned.stages:
		for fact in stage.get("steps",[]):
			total+=1
			var physical_action:=State.presentation_action({"type":"write_board","fact":fact,"objective_curriculum":true,"objective_title":"Circuit concepts"},true)
			if physical_action.type=="write_board" and Primitives.can_write_text(str(physical_action.board_text)):eligible+=1
	if not check(eligible>0,"Concise physical notes became unavailable for the actual ETY155 week 3 curriculum"):return
	evidence["ety155_week3_objective_note_eligibility"]={"eligible":eligible,"total":total}
	var packed: Dictionary={}
	for index in 5:
		var next:=State.prepare_note(packed,"compact-"+str(index),0,{"type":"write_board","fact":"V = IR","objective_curriculum":true},1000.)
		if not check(not next.is_empty(),"Adaptive layout failed to place five short notes"):return
		packed=next
	var items:=State.settled_objects(packed)
	for i in items.size():
		for j in range(i+1,items.size()):
			if not check(not Rect2(items[i].position-items[i].size*.5,items[i].size).intersects(Rect2(items[j].position-items[j].size*.5,items[j].size)),"Adaptive ink objects overlap"):return
	var bro:=Primitives.for_action({"fact":"Resistance opposes current","teacher_id":"mr_bro"})
	var stone:=Primitives.for_action({"fact":"Resistance opposes current","teacher_id":"mr_stone"})
	if not check(bro.paths!=stone.paths,"Handwriting profiles are identical"):return
	evidence["mixed_calculation_duration_seconds"]=calculation_note.duration
	evidence["passed"]=true;evidence["checks"]=checks;evidence["worked_pages"]=slide.pages.size();evidence["retained_characters"]=long_text.length()
	evidence["scope"]="Lightweight production faculty and board fixtures; controlled speech completion and physical approach, simulated host/client clocks, no Main, network or OpenAI"
	var output:=OS.get_environment("LABVOLT_PRESENTATION_REPORT")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if not check(file!=null,"Cannot save presentation evidence"):return
		file.store_string(JSON.stringify(evidence,"\t"));file.close()
	board.queue_free();game.queue_free();await process_frame
	print("PROGRESSIVE_PRESENTATIONS PASS "+JSON.stringify(evidence));quit(0)

func execute(route: String,text: String,has_board: bool,failed_approach: bool,kind: String="work_example") -> bool:
	var action:={"type":kind,"executor":kind,"fact":text,"offset":0,"count":1,"expected_fact_id":"calculation","curriculum_fact":true,"trace":PackedVector2Array([Vector2.ZERO,Vector2.ONE]),"extra_traces":[],"symbol":"resistor"}
	var state:={"id":"worked-"+route,"kind":"lecture","ordinary_lecture":true,"phase":"lesson","teacher":"mr_phillips","course":"ETY155","room":{"id":ROOM},"lecture_segment":0,"lecture_retry_action":{"segment":0,"action":action},"lecture_retry_line":text,"ai_wait_key":"cue","ai_waiting":true}
	faculty.state=state;faculty.ai_stage[ROOM]="cue";faculty.write_actions.clear();faculty.fail_approach=failed_approach
	game.lecture_classes.classes.clear();game.school.activity={};game.school.phase="freeplay"
	if route=="formal":game.school.activity=state;game.school.phase="lesson"
	else:game.lecture_classes.classes[ROOM]=state
	var stage:={"index":0,"title":"Calculate current","steps":[text],"required_fact_ids":["calculation"],"text":text,"has_board":has_board}
	await faculty._generate_ai_lesson(ROOM,state,state,"cue",stage,route=="formal")
	if not check(state.has("lecture_delivery_pending") and state.lecture_delivery_pending.action.type==kind,"Display routing replaced the selected minisegment identity"):return false
	var physical:=has_board and Primitives.can_write_text(text) and not failed_approach
	if physical:
		if not check(faculty.write_actions.size()==1 and faculty.write_actions[0].type=="write_board","Short worked example did not use the physical writing executor"):return false
		if not check(not faculty.write_actions[0].has("symbol") and faculty.write_actions[0].trace.is_empty() and faculty.write_actions[0].extra_traces.is_empty(),"Worked calculation drew unrelated diagram geometry"):return false
		if not check(state.lecture_board_note.text==text,"Physical worked calculation was clipped"):return false
	else:
		if not check(state.has("lecture_presentation_slide") and state.lecture_presentation_slide.progressive==(kind=="work_example"),"Long or unreachable writing has no appropriate complete display"):return false
		if not check(" ".join(state.lecture_presentation_slide.pages)==text,"The executor lost a worked example step"):return false
		if not check(state.lecture_delivery_pending.action.delivery_method=="static_slide","Actual full-text slide delivery was mislabeled as physical writing"):return false
		if kind=="write_board" and not check(faculty.last_line==text and state.lecture_delivery_pending.action.get("delivery_fallback","")=="board_content_requires_slide","Long writing narration claims unsupported physical action"):return false
	if not check(not faculty.lecture_segment_idle(ROOM,state) and not state.has("lecture_taught_facts"),"Finished narration credited an unfinished visual example"):return false
	faculty.ai_busy[2]=ROOM;faculty._sync_board_interruptions()
	var display: Dictionary=state.lecture_board_note if physical else state.lecture_presentation_slide
	if not check(display.has("paused_at") and not faculty.lecture_segment_idle(ROOM,state),"Question failed to freeze the worked display"):return false
	faculty.ai_busy.erase(2);faculty._sync_board_interruptions()
	if not check(not display.has("paused_at"),"Worked display failed to resume"):return false
	display.finish_at=Time.get_unix_time_from_system()-1.
	if not check(faculty.lecture_segment_idle(ROOM,state) and state.lecture_taught_facts.has("calculation") and state.lecture_previous_action==kind,"Fully shown example was not credited exactly once under its selected identity"):return false
	if not check(faculty.lecture_segment_idle(ROOM,state) and int(state.lecture_action_serial)==1,"Worked example was credited twice"):return false
	return true

func visual_state(route: String,kind: String) -> Dictionary:
	var fact:="Ohm's law is I = V / R."
	var action:={"type":kind,"executor":kind,"fact":fact,"offset":0,"count":1,"expected_fact_id":"visual-fact","curriculum_fact":true}
	# Exercise an unreachable real drawing. A geometry-free draw request is a
	# different generation-failure path that truthfully falls back to explanation.
	if kind=="draw_board":action.symbol="resistor"
	var state:={"id":"visual-"+route,"kind":"lecture","ordinary_lecture":true,"phase":"lesson","teacher":"mr_phillips","course":"ETY155","room":{"id":ROOM},"lecture_segment":0,"lecture_retry_action":{"segment":0,"action":action},"lecture_retry_line":"Observe this demonstration. "+fact,"ai_wait_key":"visual-cue","ai_waiting":true}
	faculty.state=state;faculty.ai_stage[ROOM]="visual-cue";faculty.write_actions.clear()
	game.lecture_classes.classes.clear();game.school.activity={};game.school.phase="freeplay"
	if route=="formal":game.school.activity=state;game.school.phase="lesson"
	else:game.lecture_classes.classes[ROOM]=state
	return state

func visual_stage() -> Dictionary:
	return {"index":0,"title":"Ohm's law","text":"Ohm's law is I = V / R.","steps":["Ohm's law is I = V / R."],"required_fact_ids":["visual-fact"],"has_board":true}

func execute_failed_visual(route: String,kind: String) -> bool:
	var state:=visual_state(route,kind)
	faculty.fail_approach=true
	var events: Events=game.lecture_classes.classroom_events
	events.accept_demo=false;events.service.rooms.clear()
	await faculty._generate_ai_lesson(ROOM,state,state,"visual-cue",visual_stage(),route=="formal")
	if not check(not faculty.lecture_segment_idle(ROOM,state) and not state.has("lecture_taught_facts"),"A failed "+kind+" was credited without an equivalent visual presentation"):return false
	if not check(state.get("lecture_presentation_slide",{}).get("text","")=="Ohm's law is I = V / R.","A failed visual did not retain the trusted explanation"):return false
	if not check(faculty.last_line=="Ohm's law is I = V / R.","Fallback narration claimed an unperformed demonstration"):return false
	if not check(state.lecture_delivery_pending.action.delivery_method=="static_slide" and state.lecture_delivery_pending.action.type==kind and not str(state.lecture_delivery_pending.action.get("delivery_fallback","")).is_empty(),"Chosen identity and actual visual fallback were conflated"):return false
	state.lecture_presentation_slide.finish_at=Time.get_unix_time_from_system()-1.
	if not check(faculty.lecture_segment_idle(ROOM,state) and state.lecture_last_delivery.method=="static_slide" and state.lecture_last_delivery.selected==kind and state.lecture_taught_facts.has("visual-fact"),"The completed grounded fallback was not credited accurately"):return false
	return true

func execute_demo_receipt(route: String,cancelled: bool) -> bool:
	var state:=visual_state(route,"physical_demo")
	var events: Events=game.lecture_classes.classroom_events
	events.accept_demo=true;events.service.rooms.clear()
	await faculty._generate_ai_lesson(ROOM,state,state,"visual-cue",visual_stage(),route=="formal")
	if not check(not faculty.lecture_segment_idle(ROOM,state),"An active physical demonstration advanced"):return false
	var receipt: Dictionary=events.service.rooms[ROOM].delivery_receipt
	if not check(is_same(receipt,state.lecture_delivery_pending.get("visual_receipt")),"Physical execution receipt was detached from the live demonstration"):return false
	receipt.resolved=true;receipt.presented=not cancelled;events.service.rooms.clear()
	faculty.lecture_segment_idle(ROOM,state)
	if not check(state.get("lecture_taught_facts",{}).has("visual-fact")==not cancelled,"Demonstration cancellation granted coverage or completed presentation was lost"):return false
	if cancelled:
		if not check(state.has("lecture_retry_action") and not state.has("lecture_last_delivery"),"Cancelled demonstration was not retained for truthful retry"):return false
	else:
		if not check(state.lecture_last_delivery.method=="physical_demo" and state.lecture_last_delivery.fallback.is_empty(),"Completed demonstration was mislabeled as a fallback"):return false
	events.accept_demo=false
	return true

func renderer_checks(text: String) -> bool:
	var slide:=State.slide_for({"title":"Current","math":"12/6"},{"id":"render-clock","type":"static_slide","fact":text,"slide_template":"worked_example"},1000.)
	var now:=Time.get_unix_time_from_system()
	var host_now:=1000.+float(slide.page_seconds[0])+1.
	var local:=State.receive_slide(State.project_slide(slide,host_now),now)
	board.show_content("ETY155","lesson","Worked example",{"index":0,"count":1,"title":"Current","presentation_slide":local},"Teaching")
	if not check(board.slide_page==1 and board.slide_reveal_text.visible_characters>0 and board.slide_reveal_text.visible_characters<board.slide_reveal_text.text.length(),"Renderer did not join the host's partially revealed current page"):return false
	var generation: int=board.slide_generation
	var row: Node=board.slide_nodes[0]
	for refresh in 1000:board.show_presentation_slide(local)
	if not check(board.slide_generation==generation and is_same(row,board.slide_nodes[0]),"Unchanged refresh rebuilt the presentation"):return false
	var state:={"lecture_presentation_slide":slide}
	State.set_pause(state,"question",true,host_now)
	local=State.receive_slide(State.project_slide(slide,host_now+1.),now)
	board.show_presentation_slide(local)
	if not check(board.slide_page==1 and (not is_instance_valid(board.slide_tween) or not board.slide_tween.is_running()),"Same-id pause update left the reveal tween running"):return false
	var visible_count: int=board.slide_reveal_text.visible_characters
	board._tick_slide_reveal(1.)
	if not check(board.slide_reveal_text.visible_characters==visible_count,"A paused calculation exposed more text"):return false
	State.set_pause(state,"question",false,host_now+8.)
	local=State.receive_slide(State.project_slide(slide,host_now+8.),Time.get_unix_time_from_system())
	board.show_presentation_slide(local)
	if not check(board.slide_page==1 and abs(board.slide_reveal_text.visible_characters-visible_count)<=1 and board.slide_tween.is_running(),"Renderer resumed at a different calculation position"):return false
	local=State.receive_slide(State.project_slide(slide,float(slide.finish_at)),Time.get_unix_time_from_system())
	board.show_presentation_slide(local,true)
	if not check(board.slide_page==slide.pages.size()-1 and board.slide_reveal_text.visible_characters==board.slide_reveal_text.text.length() and board.slide_reveal_text.text.ends_with("I = 12 / 6 = 2 A.") and board.slide_math.visible,"Final calculation was not fully visible at completion"):return false
	evidence["same_id_pause_resume"]=true;evidence["late_join_clock_skew_seconds"]=[-120,120];evidence["unchanged_refreshes_without_rebuild"]=1000
	return true

func transition_checks() -> bool:
	var eraser=preload("res://scripts/campus/academics/board_eraser.gd")
	var fixture_rect:=Rect2(100.,100.,260.,130.)
	var sparse:={"position":Vector2.ZERO,"size":Vector2(260,130),"paths":[PackedVector2Array([fixture_rect.position,fixture_rect.end])]}
	var dense:=sparse.duplicate(true)
	for i in 200:dense.paths.append(PackedVector2Array([fixture_rect.position,fixture_rect.end]))
	if not check(is_equal_approx(eraser.duration(eraser.bounds(sparse)),eraser.duration(eraser.bounds(dense))),"Wipe duration depends on stroke density instead of area"):return false
	var clipped: Array=eraser.outside([PackedVector2Array([Vector2(10,50),Vector2(190,50)])],Rect2(60,20,80,60))
	if not check(clipped.size()==2 and clipped[0]==PackedVector2Array([Vector2(10,50),Vector2(60,50)]) and clipped[1]==PackedVector2Array([Vector2(140,50),Vector2(190,50)]),"Region erasure did not preserve both outside stroke fragments"):return false
	var reverse: Array=eraser.outside([PackedVector2Array([Vector2(190,50),Vector2(10,50)])],Rect2(60,20,80,60))
	if not check(reverse.size()==2 and reverse[0]==PackedVector2Array([Vector2(190,50),Vector2(140,50)]) and reverse[1]==PackedVector2Array([Vector2(60,50),Vector2(10,50)]),"Reverse-oriented stroke was not clipped at the same boundaries"):return false
	var first:=State.prepare_note({},"transition-first",0,{"type":"write_board","fact":"Voltage is measured in volts."},1000.)
	var second:=State.prepare_note(first,"transition-second",0,{"type":"write_board","fact":"I = V / R"},1000.)
	var erase_all:=State.prepare_note(second,"transition-erase-all",1,{"type":"erase_board","erase_all":true},1000.)
	var additional:=State.prepare_note(second,"transition-add",1,{"type":"write_board","fact":"R = V / I"},1000.)
	if not check(State.settled_objects(additional).size()==3 and additional.objects[0]==second.objects[0] and additional.objects[1]==second.objects[1] and not additional.has("replaced_id"),"New writing automatically replaced persistent explanations"):return false
	var selected:=State.prepare_note(additional,"transition-erase-selected",1,{"type":"erase_board","object_ids":[first.active_id,additional.active_id]},1000.)
	if not check(State.settled_objects(selected).size()==1 and State.settled_objects(selected)[0].id==second.active_id,"Explicit erasure removed an unselected equation"):return false
	if not check(State.settled_objects(erase_all).is_empty(),"Full erasure left teaching objects behind"):return false
	if erase_all.phases.size()==1:
		if not check(erase_all.phases[0].get("ids",[]).size()==2 and erase_all.phases[0].has("rect"),"Combined full sweep does not cover both targets"):return false
		board.show_board_note(erase_all)
		if is_instance_valid(board.note_tween):board.note_tween.kill()
		board._set_document_progress(.5)
		if not check(board.board_objects[erase_all.phases[0].id].wipe_point.is_finite(),"Combined sweep has no physical eraser target"):return false
		board._set_document_progress(1.)
		for ink in board.board_objects.values():
			if not check(ink.reveal==0.,"Combined full sweep left visible ink"):return false
	var layout=preload("res://scripts/campus/academics/classroom_layout.gd")
	var old_center:=Vector3(0,2.18,0)
	var actual_center: Vector3=layout.whiteboard_position({"center":Vector3.ZERO,"size":Vector3(20,4,12),"id":"lecture"})
	var saved: Transform3D=board.global_transform
	board.global_transform=Transform3D(Basis.IDENTITY,old_center)
	var old_region: Rect2=board.reachable_ink_region(Vector3(0,1.24,.34),.57)
	board.global_transform=Transform3D(Basis.IDENTITY,Vector3(0,actual_center.y,0))
	var new_region: Rect2=board.reachable_ink_region(Vector3(0,1.24,.34),.57)
	board.global_transform=saved
	if not check(new_region.size.y>old_region.size.y and new_region.size.y<700.,"Board mounting did not improve physically bounded standing reach"):return false
	var transitions: Array=[selected]
	if erase_all.phases.size()>1:transitions.push_front(erase_all)
	for note in transitions:
		if not check(note.phases.size()==3 and note.phases[1].kind=="travel" and float(note.phases[1].seconds)>0.,"A multi-object transition has no explicit pen travel"):return false
		board.show_board_note(note)
		if is_instance_valid(board.note_tween):board.note_tween.kill()
		var before:=float(note.phases[0].seconds)
		var travel:=float(note.phases[1].seconds)
		if not check(note.phases[0].has("rect"),"Erasure still follows individual original pen strokes"):return false
		board._set_document_progress(before*.5/float(note.duration))
		var wiping: Control=board.board_objects[note.phases[0].id]
		if not check(wiping.wipe_point.is_finite() and wiping.reveal==1. and not board.stroke_lifted(),"Broad eraser did not mask cached full ink while touching the board"):return false
		board._set_document_progress((before+travel*.001)/float(note.duration))
		var start: Vector3=board.stroke_target()
		board._set_document_progress((before+travel*.999)/float(note.duration))
		var end: Vector3=board.stroke_target()
		# Equation end points do not lift themselves; the dedicated transfer does.
		board._set_document_progress((before+travel*.5)/float(note.duration))
		if not check(board.stroke_lifted() and board.stroke_target().distance_to(start.lerp(end,.5))<.0001,"Inter-object motion jumps instead of interpolating without ink"):return false
		var visibility:={}
		for id in board.board_objects:visibility[id]=board.board_objects[id].reveal
		board._set_document_progress((before+travel*.8)/float(note.duration))
		for id in board.board_objects:
			if not check(is_equal_approx(float(visibility[id]),float(board.board_objects[id].reveal)),"Pen travel reveals or erases uncontacted content"):return false
		var held:={"lecture_board_note":note}
		var at:=1000.+before+travel*.5
		State.set_pause(held,"question",true,at)
		var received:=State.receive_note(State.project_note(note,at+20.),at-120.)
		if not check(is_equal_approx(State.remaining(received,at+500.),float(note.duration)-before-travel*.5),"A paused late join consumed inter-object travel"):return false
		State.set_pause(held,"question",false,at+30.)
		if not check(is_equal_approx(State.remaining(note,at+30.),float(note.duration)-before-travel*.5),"Question resumption skipped pen travel"):return false
		board._set_document_progress(1.)
		if not check(not board.stroke_lifted() and not board.document_travel_point.is_finite(),"Completed document retains a moving transfer tool"):return false
	evidence["pen_lifted_object_transitions"]={"cases":2,"whole_board_erase":true,"selected_objects_erase":true,"new_writing_preserves_prior_objects":true,"pause_late_join":true}
	return true

func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value
