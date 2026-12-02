extends SceneTree

const School=preload("res://scripts/school_session.gd")
const RoomClasses=preload("res://scripts/campus/academics/class_start/room_classes.gd")
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Events=preload("res://scripts/campus/academics/classroom_events/controller.gd")
const EventService=preload("res://scripts/campus/academics/classroom_events/service.gd")
const TeachingBoard=preload("res://scripts/campus/academics/teaching_board.gd")
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Assessment=preload("res://scripts/campus/academics/ai_assessment_plan.gd")
const ROOM="ety155_lecture"

class SessionFixture extends Node:
	var online:=true
	var roster: Dictionary={1:{}}
	var poses: Dictionary={}
	func peer_connected_now(peer: int) -> bool:return roster.has(peer)

class RegistryFixture extends RefCounted:
	func room_contains(room: String,point: Vector3) -> bool:return room==ROOM and point.distance_to(Vector3.ZERO)<2.

class StudentsFixture extends Node3D:
	func snapshot(_activity: Dictionary,_now: float) -> Array:return []
	func record_quiz_rivals(_activity: Dictionary,_scores: Dictionary) -> void:pass

class FacultyFixture extends Node:
	var announcements:=0
	func present_class_intention(_room: String,_teacher: String,_line: String) -> void:
		announcements+=1

class GameFixture extends Node:
	var session:=SessionFixture.new()
	var player:=Node3D.new()
	var campus: Dictionary={"registry":RegistryFixture.new()}
	var school:=School.new()
	var classes:=RoomClasses.new()
	var lecture_classes: Node=classes
	var faculty:=FacultyFixture.new()
	var classroom_events:=EventService.new()
	func _ready() -> void:
		school.name="School"
		school.game=self
		classes.name="RoomClasses"
		classes.game=self
		classes.school=school
		classes.classroom_students=StudentsFixture.new()
		add_child(session)
		add_child(player)
		add_child(faculty)
		add_child(school)
		add_child(classes)
		classroom_events.name="ClassroomEvents"
		classroom_events.configure(self)
		add_child(classroom_events)
		classes.add_child(classes.classroom_students)
		school.set_process(false)
		classes.set_process(false)

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var host:=GameFixture.new()
	host.name="Host"
	var guest:=GameFixture.new()
	guest.name="Guest"
	root.add_child(host)
	root.add_child(guest)
	var server:=ENetMultiplayerPeer.new()
	var port:=51507
	if server.create_server(port,1)!=OK:
		fail("Host could not bind the test port.")
		return
	var client:=ENetMultiplayerPeer.new()
	if client.create_client("127.0.0.1",port)!=OK:
		fail("Client could not start.")
		return
	var host_api:=MultiplayerAPI.create_default_interface()
	var guest_api:=MultiplayerAPI.create_default_interface()
	set_multiplayer(host_api,host.get_path())
	set_multiplayer(guest_api,guest.get_path())
	host_api.multiplayer_peer=server
	guest_api.multiplayer_peer=client
	if not await until(func():return host_api.get_peers().size()==1):
		fail("Client did not connect.")
		return
	var peer:=int(host_api.get_peers()[0])
	host.session.roster[peer]={}
	host.session.poses[peer]={"position":Vector3.ZERO}
	host.school.identities[peer]="guest"
	var presentation:={"stages":[
		{"title":"Current","class_objective":"concept","text":"Charge flow","duration_seconds":30.},
		{"title":"Voltage","class_objective":"concept","text":"Potential difference","duration_seconds":30.}]}
	var activity:={"id":"room-class","course":"ETY155","course_id":"ETY155","kind":"lecture","title":"Circuit quantities",
		"phase":"lesson","week":1,"difficulty":0,"room":{"number":"M201","id":ROOM},"students":{"guest":{"peer":peer}},
		"teaching":presentation,"deadline":host.classes._now()+420.,"ai_teaching":true,"lecture_curriculum":"transport_fixture"}
	var stroke:={"id":"current-trace","segment":0,"trace":PackedVector2Array([Vector2.ZERO,Vector2(70.,0.),Vector2(70.,35.)]),
		"extra_traces":[PackedVector2Array([Vector2(0.,-40.),Vector2(70.,-40.)])],
		"duration":40.,"finish_at":Time.get_unix_time_from_system()+30.}
	activity.lecture_board_note=stroke
	activity.lecture_focus_slide={"segment":0,"text":"Current is charge flowing per second."}
	activity.lecture_answer_until=Time.get_ticks_msec()+8000
	activity.hands=["guest"]
	host.classes.classes[ROOM]=activity
	host.classes._publish()
	if not await until(func():return guest.classes.public_classes.get(ROOM,{}).get("stage",{}).get("title","")=="Current"):
		fail("The room-started lesson did not release the initial stage.")
		return
	if not verify_joined_stroke(guest,guest.classes.public_classes[ROOM].stage,stroke):
		fail("The guest could not reconstruct the in-progress room-started board stroke.")
		return
	if guest.classes.public_classes[ROOM].get("raised_peers",[])!=[peer]:
		fail("The ordinary room volunteer was not projected to the actual guest.")
		return
	activity.hands=[]
	host.classes._publish()
	if not await until(func():return guest.classes.public_classes[ROOM].get("raised_peers",[peer]).is_empty()):
		fail("The ordinary room hand did not lower on the guest.")
		return
	var paused_at:=Time.get_unix_time_from_system()
	if not BoardState.set_pause(activity,"question",true,paused_at):
		fail("The active board stroke did not pause.")
		return
	host.classes._publish()
	if not await until(func():return guest.classes.public_classes.get(ROOM,{}).get("stage",{}).get("board_note",{}).has("paused_at")):
		fail("The board pause did not reach the client.")
		return
	var old_end: float=activity.lecture_board_note.finish_at
	if not BoardState.set_pause(activity,"question",false,paused_at+2.):
		fail("The board stroke did not resume.")
		return
	host.classes._publish()
	if not await until(func():
		var note: Dictionary=guest.classes.public_classes.get(ROOM,{}).get("stage",{}).get("board_note",{})
		return not note.has("paused_at") and is_equal_approx(float(note.get("finish_at",0.)),old_end+2.)
	):
		fail("The resumed board timing did not reach the client.")
		return
	if not guest.classes.public_classes[ROOM].stage.get("awaiting_answer",false) or guest.classes.public_classes[ROOM].stage.has("lecture_answer_until"):
		fail("The room guest did not receive the public answer prompt.")
		return
	activity.erase("lecture_answer_until")
	activity.lecture_completed_segment=0
	Plan.advance_coverage(activity,presentation)
	host.classes._publish()
	if not await until(func():return guest.classes.public_classes[ROOM].get("stage",{}).get("title","")=="Voltage"):
		fail("The next room-started stage did not reach the client.")
		return
	var room_next: Dictionary=guest.classes.public_classes[ROOM].stage
	if room_next.get("board_note",{}).get("id","")!=stroke.id or room_next.get("board_note",{}).get("trace",PackedVector2Array())!=stroke.trace or room_next.has("focus_slide"):
		fail("The room-started board did not retain the written object while retiring the previous segment's focus slide.")
		return
	host.classes.classes.clear()
	host.classes._publish()
	host.school.mode="Class"
	host.school.phase="lesson"
	host.school.assessment_id="formal-class"
	host.school.presentation=presentation
	host.school.activity=activity.duplicate(true)
	host.school.activity.lecture_segment=0
	host.school.activity.lecture_answer_until=Time.get_ticks_msec()+8000
	host.school.class_students={"guest":{"done":false}}
	host.school.broadcast()
	if not await until(func():return guest.school.teaching_stage().get("title","")=="Current"):
		fail("The formal lesson did not release the initial stage.")
		return
	if guest.school.presentation.stages.size()!=1:
		fail("The formal snapshot exposed future stages.")
		return
	host.classes.formal_class=host.school.activity.duplicate(true)
	host.classes.formal_class.hands=["guest"]
	host.classes._publish_formal_students()
	if not await until(func():return guest.classes.formal_public.get("raised_peers",[])==[peer]):
		fail("The ordinary formal volunteer was not projected to the actual guest.")
		return
	if guest.classes.formal_public.has("students") or guest.classes.formal_public.has("hands"):
		fail("Formal gesture replication exposed the private identity ledger.")
		return
	host.classes.formal_class.hands=[]
	host.classes._publish_formal_students()
	if not await until(func():return guest.classes.formal_public.get("raised_peers",[peer]).is_empty()):
		fail("The ordinary formal hand did not lower on the guest.")
		return
	if not verify_joined_stroke(guest,guest.school.teaching_stage(),stroke):
		fail("The guest could not reconstruct the in-progress formal board stroke.")
		return
	var formal_paused:=Time.get_unix_time_from_system()
	if not BoardState.set_pause(host.school.activity,"question",true,formal_paused):
		fail("The formal board stroke did not pause.")
		return
	host.school.broadcast()
	if not await until(func():return guest.school.teaching_stage().get("board_note",{}).has("paused_at")):
		fail("The formal board pause did not reach the client.")
		return
	BoardState.set_pause(host.school.activity,"question",false,formal_paused+2.)
	host.school.broadcast()
	if not await until(func():return not guest.school.teaching_stage().get("board_note",{}).has("paused_at")):
		fail("The formal board resume did not reach the client.")
		return
	if guest.school.class_progress_label()!="Teacher is waiting for an answer":
		fail("The formal guest did not receive the answer prompt.")
		return
	host.school.activity.erase("lecture_answer_until")
	Plan.advance_coverage(host.school.activity,presentation)
	host.school.broadcast()
	if not await until(func():return guest.school.teaching_stage().get("title","")=="Voltage"):
		fail("The next formal stage did not reach the client.")
		return
	if guest.school.class_progress_label()!="Lesson · Segment 2 / 2":
		fail("The client did not display the current segment.")
		return
	var formal_next: Dictionary=guest.school.teaching_stage()
	if formal_next.get("board_note",{}).get("id","")!=stroke.id or formal_next.get("board_note",{}).get("trace",PackedVector2Array())!=stroke.trace or formal_next.has("focus_slide"):
		fail("The formal board did not preserve its written object across the segment boundary.")
		return
	host.school.activity.assessment_status="Preparing the assessment…"
	host.school.broadcast()
	if not await until(func():return guest.school.class_progress_label()=="Preparing the assessment…"):
		fail("The client did not display assessment preparation.")
		return
	if not await verify_compact_documents(host,guest,activity):return
	if not await verify_presentation_clocks(host,guest,activity):return
	if not verify_break(host,activity):
		fail("Stanley’s break did not pause and resume the lecture exactly once.")
		return
	if not await verify_quizzes(host,guest,activity):
		return
	if "benchmark" in OS.get_cmdline_user_args():benchmark_formal_snapshots(host.school)
	print("LECTURE_STAGE_NETWORK PASS")
	quit()

func verify_compact_documents(host: GameFixture,guest: GameFixture,prior_activity: Dictionary) -> bool:
	var host_board:=TeachingBoard.new();host.add_child(host_board);host_board.set_room_active(true)
	var guest_board:=TeachingBoard.new();guest.add_child(guest_board);guest_board.set_room_active(true)
	var blank:=PackedByteArray()
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		blank=host_board.viewport.get_texture().get_image().get_data()
	var old_activity: Dictionary=host.school.activity
	var old_classes: Dictionary=host.classes.classes
	var note: Dictionary={}
	var notes: Array[Dictionary]=[]
	var now:=Time.get_unix_time_from_system()
	note=BoardState.prepare_note(note,"compact-writing",0,{"type":"write_board","fact":"Measure source voltage before current and choose the correct meter mode."},now)
	var text_id:=str(note.active_id)
	notes.append(note)
	note=BoardState.prepare_note(note,"compact-drawing",0,{"type":"draw_board","symbol":"resistor","fact":"Resistance"},now)
	notes.append(note)
	notes.append(BoardState.prepare_note(note,"compact-erasing",0,{"type":"erase_board","object_ids":[text_id]},now))
	notes.append(BoardState.prepare_note(note,"compact-clearing",0,{"type":"erase_board","erase_all":true},now))
	notes.append(BoardState.prepare_note(note,"compact-replacing",0,{"board_command":{"op":"replace","id":str(note.active_id),"text":"P = V^2 / R"}},now))
	# Clearing can use one continuous sweep; replacement still exercises the
	# separate eraser, lifted travel and writing phases on both actual peers.
	if notes[3].get("phases",[]).is_empty() or notes[4].get("phases",[]).size()!=3:
		fail("The network fixture did not create erase/travel/contact phases.");return false
	var saved_bytes:=0
	for formal in [false,true]:
		var state:=prior_activity.duplicate(true)
		state.lecture_segment=0
		state.erase("assessment_status")
		if formal:host.school.activity=state;host.classes.classes={}
		else:host.classes.classes={ROOM:state}
		for original: Dictionary in notes:
			var host_aliases: Array=[original.has("trace"),original.has("extra_traces")]
			original.finish_at=Time.get_unix_time_from_system()+float(original.duration)*.75
			state.lecture_board_note=original
			if formal:host.school.broadcast()
			else:host.classes._publish()
			if not await until(func():
				var stage: Dictionary=guest.school.teaching_stage() if formal else guest.classes.public_classes.get(ROOM,{}).get("stage",{})
				return stage.get("board_note",{}).get("id","")==original.id
			):fail("The compact board document did not reach its peer.");return false
			var stage: Dictionary=guest.school.teaching_stage() if formal else guest.classes.public_classes[ROOM].stage
			var received: Dictionary=stage.board_note
			if received.has("trace") or received.has("extra_traces") or received.objects!=original.objects:
				fail("The compact projection duplicates or loses the modern object's paths.");return false
			if received.get("phases",[])!=original.get("phases",[]):
				fail("The guest lost authoritative erasure or lifted travel phases.");return false
			if host_aliases!=[original.has("trace"),original.has("extra_traces")]:
				fail("Public projection mutated the host's legacy aliases.");return false
			var before:=received.duplicate(true)
			if original.has("trace"):before.trace=original.trace
			if original.has("extra_traces"):before.extra_traces=original.extra_traces
			saved_bytes+=var_to_bytes(before).size()-var_to_bytes(received).size()
			host_board.show_board_note(original);guest_board.show_board_note(received)
			if host_board.initial_stroke_target(original).distance_to(guest_board.initial_stroke_target(received))>.00001:
				fail("The compact document changes the initial marker or eraser target.");return false
			if is_instance_valid(host_board.note_tween):host_board.note_tween.kill()
			if is_instance_valid(guest_board.note_tween):guest_board.note_tween.kill()
			var samples: Array=[.25,.5,.85]
			var phase_start:=0.
			for phase: Dictionary in original.get("phases",[]):
				samples.append((phase_start+float(phase.seconds)*.5)/float(original.duration))
				phase_start+=float(phase.seconds)
			for progress in samples:
				# Rendering deliberately ignores approximately unchanged reveals.
				# Clear each viewport's arrival-time cache before requesting the
				# exact same logical sample; keep the strict endpoint tolerance.
				for board in [host_board,guest_board]:
					for ink in board.board_objects.values():ink.set_reveal(1.);ink.set_reveal(0.)
				host_board._set_document_progress(progress);guest_board._set_document_progress(progress)
				if not host_board.stroke_target().is_finite() or host_board.stroke_target().distance_to(guest_board.stroke_target())>.00001:
					fail("The guest's marker or eraser diverged after compact projection: %s formal=%s progress=%s host=%s guest=%s"%[original.id,formal,progress,host_board.stroke_target(),guest_board.stroke_target()]);return false
				if host_board.stroke_lifted()!=guest_board.stroke_lifted():
					fail("The guest's marker or eraser changed surface contact during travel.");return false
				for id in host_board.board_objects:
					if not guest_board.board_objects.has(id) or not is_equal_approx(host_board.board_objects[id].reveal,guest_board.board_objects[id].reveal):
						fail("The compact document changed progressive ink or erasure.");return false
			if DisplayServer.get_name()!="headless":
				# Freeze both real viewports at the same progress before comparing
				# rendered pixels; network arrival times may differ slightly.
				if is_instance_valid(host_board.note_tween):host_board.note_tween.kill()
				if is_instance_valid(guest_board.note_tween):guest_board.note_tween.kill()
				await RenderingServer.frame_post_draw
				var rendered:=host_board.viewport.get_texture().get_image().get_data()
				var remote:=guest_board.viewport.get_texture().get_image().get_data()
				if rendered.is_empty() or rendered==blank or rendered!=remote:
					fail("Host and guest rendered pixels differ after compact board projection.");return false
	host.school.activity=old_activity;host.classes.classes=old_classes
	host_board.queue_free();guest_board.queue_free()
	if saved_bytes<=4000:fail("The representative compact board snapshots did not reduce payload size.");return false
	print("COMPACT_BOARD_PEERS PASS documents=",notes.size()*2," saved_serialized_bytes=",saved_bytes," rendered_pixels=",DisplayServer.get_name()!="headless")
	return true

func verify_presentation_clocks(host: GameFixture,guest: GameFixture,prior_activity: Dictionary) -> bool:
	var guest_board:=TeachingBoard.new();guest.add_child(guest_board);guest_board.set_room_active(true)
	var old_activity: Dictionary=host.school.activity
	var old_classes: Dictionary=host.classes.classes
	var cases:=0
	for formal in [false,true]:
		for progressive in [false,true]:
			var state:=prior_activity.duplicate(true)
			state.lecture_segment=0;state.erase("assessment_status");state.erase("lecture_focus_slide");state.erase("lecture_board_note")
			if formal:host.school.activity=state;host.classes.classes={}
			else:host.classes.classes={ROOM:state}
			var text:="First identify the stated voltage and resistance. "+"Keep volts and ohms consistent while substituting the known quantities. ".repeat(6)+"Final calculation: I = 12 / 6 = 2 A."
			var slide:=BoardState.slide_for({"title":"Calculate current"},{"id":"clock-"+str(formal)+"-"+str(progressive),"type":"static_slide","fact":text,"slide_template":"worked_example" if progressive else "concept_intro"})
			slide.segment=0
			slide.finish_at=Time.get_unix_time_from_system()+float(slide.duration)-float(slide.page_seconds[0])-.8
			state.lecture_presentation_slide=slide
			if formal:host.school.broadcast()
			else:host.classes._publish()
			if not await until(func():
				var released: Dictionary=guest.school.teaching_stage() if formal else guest.classes.public_classes.get(ROOM,{}).get("stage",{})
				return released.get("presentation_slide",{}).get("id","")==slide.id
			):fail("A timed presentation did not reach the peer.");return false
			var stage: Dictionary=guest.school.teaching_stage() if formal else guest.classes.public_classes[ROOM].stage
			var received: Dictionary=stage.presentation_slide
			if not received.has("clock_at") or not received.has("_received_at") or received.pages!=slide.pages or received.text!=text:
				fail("The presentation projection lost clock alignment or trusted pages.");return false
			# Creating the display after the first page tests real RPC late joining;
			# the guest must not start its own page-zero clock.
			guest_board.show_content("ETY155","lesson","Current",stage,"Teaching")
			if guest_board.slide_page!=1:
				fail("The peer started an already-running presentation from page one.");return false
			var now:=Time.get_unix_time_from_system()
			if not BoardState.set_pause(state,"question",true,now):fail("Presentation pause was rejected.");return false
			BoardState.set_pause(state,"unattended",true,now)
			if formal:host.school.broadcast()
			else:host.classes._publish()
			if not await until(func():
				var released: Dictionary=guest.school.teaching_stage() if formal else guest.classes.public_classes[ROOM].stage
				return released.get("presentation_slide",{}).has("paused_at")
			):fail("The same presentation id did not deliver its pause.");return false
			stage=guest.school.teaching_stage() if formal else guest.classes.public_classes[ROOM].stage
			received=stage.presentation_slide
			guest_board.show_presentation_slide(received)
			var frozen:=BoardState.slide_progress(received,Time.get_unix_time_from_system())
			await create_timer(.08).timeout
			if BoardState.slide_progress(received,Time.get_unix_time_from_system()+120.)!=frozen or (is_instance_valid(guest_board.slide_tween) and guest_board.slide_tween.is_running()):
				fail("A received question pause continued exposing presentation text.");return false
			BoardState.set_pause(state,"question",false,Time.get_unix_time_from_system())
			if not slide.has("paused_at"):fail("The second interruption was cleared early.");return false
			BoardState.set_pause(state,"unattended",false,Time.get_unix_time_from_system())
			if formal:host.school.broadcast()
			else:host.classes._publish()
			if not await until(func():
				var released: Dictionary=guest.school.teaching_stage() if formal else guest.classes.public_classes[ROOM].stage
				return not released.get("presentation_slide",{}).has("paused_at")
			):fail("The presentation did not resume on the peer.");return false
			stage=guest.school.teaching_stage() if formal else guest.classes.public_classes[ROOM].stage
			received=stage.presentation_slide;guest_board.show_presentation_slide(received)
			if guest_board.slide_page!=1 or not is_equal_approx(float(received.finish_at),float(slide.finish_at)):
				fail("The presentation resumed on another page or clock.");return false
			# Only the test controls the clock to reach the last page without a
			# wall-clock reading wait. Production advances it from host timing.
			slide.finish_at=Time.get_unix_time_from_system()-1.
			if formal:host.school.broadcast()
			else:host.classes._publish()
			if not await until(func():
				var released: Dictionary=guest.school.teaching_stage() if formal else guest.classes.public_classes[ROOM].stage
				return float(released.get("presentation_slide",{}).get("finish_at",INF))==float(slide.finish_at)
			):fail("The final presentation clock did not reach the peer.");return false
			stage=guest.school.teaching_stage() if formal else guest.classes.public_classes[ROOM].stage
			guest_board.show_presentation_slide(stage.presentation_slide)
			if guest_board.slide_page!=slide.pages.size()-1 or not str(slide.pages[-1]).ends_with("I = 12 / 6 = 2 A."):
				fail("The peer omitted the final calculation page.");return false
			if progressive and guest_board.slide_reveal_text.visible_characters!=guest_board.slide_reveal_text.text.length():
				fail("The peer completed before showing the whole final calculation.");return false
			cases+=1
	host.school.activity=old_activity;host.classes.classes=old_classes
	guest_board.queue_free()
	print("PRESENTATION_CLOCK_PEERS PASS cases=",cases," adapters=formal,room modes=static,progressive late_join=true nested_pause=true final_calculation=true")
	return true

func verify_joined_stroke(guest: GameFixture,stage: Dictionary,host_stroke: Dictionary) -> bool:
	if stage.get("focus_slide","")!="Current is charge flowing per second.":return false
	var note: Dictionary=stage.get("board_note",{})
	if note.is_empty() or note.id!=host_stroke.id or note.trace!=host_stroke.trace or note.get("extra_traces",[])!=host_stroke.extra_traces:return false
	var board:=TeachingBoard.new()
	guest.add_child(board)
	board.set_room_active(true)
	board.show_board_note(note)
	var endpoint:=board.stroke_target()
	var count:=board.drawn_note.get_point_count()
	var gesture:=board.stroke_gesture()
	var second_hidden:=board.extra_lines.size()==1 and board.extra_lines[0].get_point_count()==0
	board.queue_free()
	var midpoint:=TeachingBoard.trace_local_position(host_stroke.trace[1])
	return second_hidden and gesture=="write_board" and endpoint.is_finite() and count>=2 and endpoint.distance_to(midpoint)<.06

func verify_quizzes(host: GameFixture, guest: GameFixture, prior_activity: Dictionary) -> bool:
	var service: Node=host.classroom_events
	var snapshots: Dictionary={}
	var statuses: Dictionary={}
	var receive_view:=func(room: String,view: Dictionary):snapshots[room]=view
	var receive_status:=func(_class_id: String,event_id: String,_op: String,status: String):statuses[event_id]=status
	guest.classroom_events.view_received.connect(receive_view)
	guest.classroom_events.action_status_received.connect(receive_status)
	for teacher: String in ["brian","mr_stone"]:
		var activity:=prior_activity.duplicate(true)
		activity.id="quiz-"+teacher
		activity.teacher=teacher
		activity.course="DGS266" if teacher=="brian" else "ETY155"
		var facts: Array[String]=["Electrical resistance is measured in ohms.","Electrical current is measured in amperes."]
		var questions:=Assessment.compile_concepts([
			{"source":0,"blank":"ohms","distractors":["volts","watts","amperes"]},
			{"source":1,"blank":"amperes","distractors":["volts","watts","ohms"]}],facts,6)
		for index in questions.size():
			questions[index].answer_type="choice";questions[index].kind="choice"
			questions[index].id="event-test:"+str(index)
			questions[index].source_ids=["test-fact:"+str(index)]
		activity.teaching={"stages":[{"text":facts[0]+"\n"+facts[1]}]}
		activity.private_event_bank={"ready":true,"questions":questions}
		activity.lecture_taught_facts={"test-fact:0":{},"test-fact:1":{}}
		activity.lecture_segment=0
		var now:=Time.get_ticks_msec()/1000.0
		activity.deadline=now+420.
		host.classes.classes[ROOM]=activity
		var mode_flag:="rapid_fire" if teacher=="brian" else "pop_quiz"
		if not service.start(ROOM,now,[],mode_flag,{},teacher=="mr_stone"):
			fail("Could not start "+teacher+"'s quiz.")
			return false
		var state: Dictionary=service.rooms[ROOM]
		if state.series.get("generated_quiz_ids",[]).size()!=1:
			fail("The first generated quiz question was not used.")
			return false
		var event_id: String=state.round.event_id
		service.publish(ROOM,now)
		if not await until(func():return snapshots.get(ROOM,{}).get("event_id","")==event_id):
			fail("Guest did not receive "+teacher+"'s quiz.")
			return false
		var view: Dictionary=snapshots[ROOM]
		var expected_seconds:=15. if teacher=="brian" else 35.
		if not view.get(mode_flag,false) or not view.can_submit or not is_equal_approx(float(view.seconds_left),expected_seconds) or view.has("reveal") or view.question.has("answer"):
			fail("Guest quiz opening snapshot was incorrect for "+teacher+".")
			return false
		var answer: Variant=state.round.private_assignment.questions[state.round.question_index].answer
		guest.classroom_events.request.rpc_id(1,ROOM,activity.id,event_id,"submit",answer)
		if not await until(func():return statuses.has(event_id)):
			fail("Guest did not receive a submission acknowledgement.")
			return false
		if statuses[event_id]!="accepted" or not state.round.submissions.get("guest",{}).get("correct",false):
			fail("Host did not score the guest's answer as correct.")
			return false
		service.tick(float(state.round.deadline))
		if not await until(func():return snapshots.get(ROOM,{}).has("reveal")):
			fail("Guest did not receive the quiz reveal.")
			return false
		if int(snapshots[ROOM].personal_points)<=0:
			fail("Guest did not receive their points.")
			return false
		var series: Dictionary=state.series
		service._cancel_room(ROOM,state,float(state.round.deadline))
		if not service.start(ROOM,now+1.,[],mode_flag,series):
			fail("Could not start the next generated quiz question.")
			return false
		var next: Dictionary=service.rooms[ROOM]
		if next.series.get("generated_quiz_ids",[]).size()!=2 or next.series.generated_quiz_ids[0]==next.series.generated_quiz_ids[1]:
			fail("Generated quiz questions repeated instead of using the remaining source.")
			return false
		service._cancel_room(ROOM,next,now+1.)
	guest.classroom_events.view_received.disconnect(receive_view)
	guest.classroom_events.action_status_received.disconnect(receive_status)
	host.classes.classes.clear()
	print("LECTURE_QUIZ_NETWORK PASS")
	return true

func benchmark_formal_snapshots(school: Node) -> void:
	var assignment: Dictionary=school.course_bridge.generate("ETY155",1,"lecture",2,1214)
	school.project=assignment
	school.presentation=Plan.build(school.course_bridge.lesson_for_assignment(assignment,420.),{},1214)
	school.activity.erase("assessment_status")
	for coverage_driven in [false,true]:
		school.activity.ai_teaching=coverage_driven
		var samples: Array[int]=[]
		var total_bytes:=0
		for sample in 21:
			var start:=Time.get_ticks_usec()
			var bytes:=0
			for repeat in 32:
				for recipient in [2,3,4,5]:
					bytes+=var_to_bytes(school._public_state(recipient)).size()
			if sample>0:
				samples.append(Time.get_ticks_usec()-start)
				total_bytes+=bytes
		samples.sort()
		print("LECTURE_SNAPSHOT_BENCHMARK coverage=%s median_us=%.2f bytes_per_peer=%.1f"%[
			str(coverage_driven),float(samples[10])/128.,float(total_bytes)/(128.*samples.size())])

func verify_break(host: GameFixture, prior_activity: Dictionary) -> bool:
	var events:=Events.new()
	var service:=EventService.new()
	events.game=host
	events.service=service
	events.enabled=true
	events.add_child(service)
	host.add_child(events)
	events.set_process(false)
	var activity:=prior_activity.duplicate(true)
	activity.teacher="stanley"
	activity.lecture_segment=0
	activity.phase="lesson"
	activity.kind="lecture"
	# This tests the legacy boundary scheduler. Prepared curricula own their
	# activity schedule and must never receive an extra random interlude.
	activity.teaching={"stages":[{"title":"Current","text":"Current is charge passing a point.","duration_seconds":30.},{"title":"Voltage","text":"Voltage compares two points.","duration_seconds":30.}]}
	activity.lecture_metrics={"delivered_actions":Events.MIN_DELIVERED_ACTIONS_BEFORE_BREAK,"delivered_instruction_words":Events.MIN_DELIVERED_WORDS_BEFORE_BREAK}
	var announcements_before:=host.faculty.announcements
	var predefined:=activity.duplicate(true)
	predefined.id="prepared-boundary-fixture"
	predefined.teaching.stages[0].predefined_curriculum=true
	if events.teaching_boundary(ROOM,predefined,100.) or host.faculty.announcements!=announcements_before:return false
	var rng:=RandomNumberGenerator.new()
	var profiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
	var characters=preload("res://scripts/campus/academics/class_character_profile.gd")
	var selector=preload("res://scripts/campus/academics/classroom_events/event_selector.gd")
	var personality: Dictionary=preload("res://scripts/campus/academics/teacher_dialogue.gd").personalities().get("stanley",{})
	var selected:=false
	# Select a reproducible naturally eligible break using the current profile
	# and weighted event selector, instead of assuming the retired .26 chance.
	for candidate in 5000:
		activity.id="break-%d"%candidate
		rng.seed=hash([activity.id,0,activity.teacher])
		if rng.randf()>=profiles.event_probability(characters.teacher("stanley"),1):continue
		var modes: Array=selector.rank(activity,personality,events._present_count(ROOM,activity),[],rng.randi(),100.,false,{})
		if not modes.is_empty() and modes[0]=="break":selected=true;break
	if not selected:return false
	var started:=events.teaching_boundary(ROOM,activity,100.)
	var holding:=events.teaching_boundary(ROOM,activity,119.9)
	var resumed:=not events.teaching_boundary(ROOM,activity,120.)
	return started and holding and resumed and host.faculty.announcements==announcements_before+1 and events.teaching_break_remaining(str(activity.id),120.)==0.

func until(check: Callable) -> bool:
	var deadline:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<deadline:
		if check.call():return true
		await create_timer(.03).timeout
	return false

func fail(message: String) -> void:
	push_error(message)
	quit(1)
