extends SceneTree
## Local deterministic fixtures. No OpenAI connection is used by this test.
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
const Profiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
const Registry=preload("res://scripts/campus/academics/classroom_events/event_registry.gd")
const Round=preload("res://scripts/campus/academics/classroom_events/practice_round.gd")
const Memory=preload("res://scripts/campus/academics/classroom_events/memory_round.gd")
const Discussion=preload("res://scripts/campus/academics/classroom_events/discussion_round.gd")
const Bank=preload("res://scripts/campus/academics/classroom_events/event_question_bank.gd")
const Laps=preload("res://scripts/campus/academics/classroom_events/lap_round.gd")
const Shared=preload("res://scripts/campus/academics/classroom_events/shared_work.gd")
const Service=preload("res://scripts/campus/academics/classroom_events/service.gd")

func _initialize() -> void:call_deferred("run")

func run() -> void:
	create_timer(45.).timeout.connect(func():quit(1))
	for id in Profiles.TEACHERS:
		var profile:=Profiles.for_character({"id":id})
		assert(profile.actions.size()>=15 and profile.events.size()>=22)
		assert(profile.event_chance[0]<profile.event_chance[4])
	assert(Profiles.for_character({"id":"brian"}).events.rapid_fire>Profiles.for_character({"id":"stanley"}).events.rapid_fire)
	var future:={"id":"future_teacher","traits":{"energy":.7,"patience":.8,"demonstrations":.5}}
	assert(Profiles.for_character(future)==Profiles.for_character(future))
	assert(Profiles.register("fixture_teacher",{"actions":{"write_board":60.},"event_chance":[.1,.2,.4,.5,.6],"lens":"Check the measurement."}))
	assert(Profiles.for_character({"id":"fixture_teacher"}).actions.write_board==60.)
	assert(not Profiles.register("unsafe_teacher",{"actions":{"explain":INF}}))
	assert(not Profiles.register("unsafe_teacher",{"event_chance":[.5,.4,.3,.2,.1]}))
	assert(not Registry.permitted("quiz",2,true,{"quiz":1},"mr_bro"))
	assert(Registry.permitted("rapid_fire",2,true,{"quiz":1},"brian"))
	assert(not Registry.permitted("laps",2,true,{},"chad"))
	for name in ["quiz","pop_quiz","rapid_fire","memory","presentation","discussion","peer_tutoring","practical","trivia","break","laps","entrepreneur"]:assert(not Registry.get_event(name).is_empty())
	assert(Registry.register("fixture_event",{"executor":"discussion","seconds":30.,"minimum":1}))
	assert(not Registry.register("unsafe_event",{"executor":"arbitrary_code","seconds":30.}))
	var now:=Time.get_ticks_msec()/1000.
	var note: Dictionary={}
	var ids: Array[String]=[]
	for index in 2:
		note=BoardState.prepare_note(note,"note"+str(index),0,{"type":"write_board","fact":"Voltage is the potential difference between two circuit nodes."},now)
		ids.append(str(note.active_id))
	assert(note.objects.size()==2 and BoardState.settled_objects(note).size()==2)
	var erase:=BoardState.prepare_note(note,"erase1",0,{"type":"erase_board","object_ids":[ids[1]]},now)
	assert(erase.target_ids==[ids[1]] and BoardState.settled_objects(erase).size()==1)
	assert(BoardState.settled_objects(erase).all(func(object):return object.id!=ids[1]))
	var region:=BoardState.erase_targets(note,{"region":Rect2(Vector2(70,505),Vector2(700,150))})
	assert(region==[ids[0]])
	assert(BoardState.erase_targets(note,{"erase_all":true}).size()==2)
	var replacement:=BoardState.prepare_note(note,"replacement",1,{"type":"draw_board","symbol":"capacitor","fact":"Capacitor"},now)
	assert(replacement.replaced_id==ids[0] and replacement.erase_seconds>0. and replacement.objects.size()==3)
	assert(BoardState.settled_objects(replacement).size()==2)
	var state:={"lecture_board_note":replacement}
	assert(BoardState.set_pause(state,"question",true,now+1.))
	assert(BoardState.set_pause(state,"disruption",true,now+2.))
	assert(BoardState.set_pause(state,"question",false,now+4.) and replacement.has("paused_at"))
	var original_end:=float(replacement.finish_at)
	assert(BoardState.set_pause(state,"disruption",false,now+5.) and not replacement.has("paused_at"))
	assert(is_equal_approx(float(replacement.finish_at),original_end+4.))
	for skew in [-120.,120.]:
		var wire:=BoardState.project_note({"id":"clock-test","duration":10.,"finish_at":1010.},1004.)
		var received:=BoardState.receive_note(wire,1004.+skew)
		assert(is_equal_approx(BoardState.remaining(received,1006.+skew),4.))
		wire.paused_at=1005.
		received=BoardState.receive_note(wire,1006.+skew)
		assert(is_equal_approx(BoardState.remaining(received,1100.+skew),5.))
	for kind in ["resistor","capacitor","inductor","voltage","current","ground","diode","switch","arrow"]:assert(not Primitives.symbol(kind).is_empty())
	var netlist:={"kind":"netlist","parts":[{"id":"V1","kind":"V","a":"p","b":"n","value":12.},{"id":"R1","kind":"R","a":"p","b":"n","value":1000.}]}
	assert(Primitives.diagram_paths(netlist).size()>10)
	assert(Primitives.diagram_paths({"kind":"circuit","topology":"unknown","components":[{}]}).is_empty())
	assert(not Primitives.diagram_paths({"kind":"triangle","vertices":[{"x":0,"y":0},{"x":4,"y":0},{"x":0,"y":3}]}).is_empty())
	var slide:=BoardState.slide_for({"title":"Ohm's law","diagram":netlist},{"id":"slide1","type":"static_slide","fact":"Current is measured in amperes and voltage in volts.","slide_template":"formula_definitions"})
	assert(slide.layout=="split" and slide.template=="formula_definitions" and slide.pages.size()==1)
	var board:=Board.new();root.add_child(board);board.set_room_active(true)
	board.show_content("ETY155","lesson","Circuit quantities",{"title":"Core relationships","index":0,"count":3,"board_note":note},"Teaching")
	board._set_document_progress(.5)
	assert(board.board_objects.size()==2 and board.stroke_target().is_finite())
	var active: Control=board.board_objects[note.active_id]
	assert(is_equal_approx(active.reveal,.5))
	var endpoint: Vector3=board.stroke_target()
	board._set_document_progress(.75)
	assert(not board.stroke_target().is_equal_approx(endpoint))
	board.show_content("ETY155","lesson","Circuit quantities",{"title":"Core relationships","index":0,"count":3,"board_note":erase},"Teaching")
	board._set_document_progress(.5)
	assert(is_equal_approx(board.board_objects[ids[1]].reveal,.5))
	assert(is_equal_approx(board.board_objects[ids[0]].reveal,1.))
	board.show_content("ETY155","lesson","Circuit quantities",{"title":"Core relationships","index":0,"count":3,"board_note":note,"presentation_slide":slide},"Teaching")
	assert(board.board_objects.values().all(func(ink):return not ink.visible))
	var clock_note:=BoardState.prepare_note({},"wall-clock",0,{"type":"write_board","fact":"Voltage is measured in volts."},Time.get_unix_time_from_system())
	clock_note.finish_at=Time.get_unix_time_from_system()+float(clock_note.duration)*.5
	board.show_board_note(clock_note);board._tick_document(.01)
	assert(absf(float(board.board_objects[clock_note.active_id].reveal)-.5)<.01,"A capped simulation delta changed the authoritative board clock")
	var q:={"id":"event.q0","kind":"choice","prompt":"Which unit measures current?","options":["amperes","volts","ohms","watts"],"answer":0,"answer_type":"choice","unit":"","explanation":"Current is measured in amperes.","input":{"kind":"choice","options":[]},"source_ids":["f0"]}
	var round:=Round.new();assert(round.prepare_authored("round","MTH147",q,3,130.,["alice","npc"]))
	assert(not Round.has_private_fields(round.snapshot("alice",101.)))
	assert(round.submit(true,"alice","round",str(round.private_assignment.questions[0].answer),101.)=="accepted")
	assert(round.finish(true) and round.result("alice").correct)
	var memory:=Memory.new();assert(memory.prepare_authored("memory","ETY155",q,8,145.,["alice"]))
	memory.mode="memory";memory.set_preview(q.explanation,100.,7.)
	assert(memory.snapshot("alice",103.).preview and not memory.snapshot("alice",103.).can_submit)
	assert(memory.submit(true,"alice","memory","0",103.)=="previewing")
	assert(not memory.snapshot("alice",108.).has("preview") and memory.snapshot("alice",108.).can_submit)
	var discussion:=Discussion.new();assert(discussion.prepare_discussion("discussion",160.,["alice","bob"],"Explain the relationship between current and resistance.",true))
	assert(discussion.submit(true,"bob","discussion","Because the resistance changes the current.",101.)=="not_selected")
	assert(discussion.submit(true,"alice","discussion","Higher resistance gives less current at the same voltage.",101.)=="accepted")
	assert(not discussion.submissions.alice.has("correct") and discussion.snapshot("bob",102.).contributions.size()==1)
	assert(discussion.decline(true,"bob","discussion",102.)=="accepted")
	var shared:=Shared.new();assert(shared.begin("group",["alice","npc"],true))
	assert(shared.groups.alice==shared.groups.npc)
	assert(shared.contribute("alice","First check the stated voltage.")=="accepted")
	assert(shared.explain("npc","Then divide by the resistance in ohms.")=="accepted")
	var activity:={"private_event_bank":{"ready":true,"questions":[q]},"lecture_taught_facts":{}}
	assert(Bank.available(activity).is_empty())
	activity.lecture_taught_facts.f0=true
	assert(Bank.available(activity).size()==1 and Bank.available(activity,[Bank.identity(q)]).is_empty())
	for answer in [0.,.000000001,1e12,6.]:
		var numeric:={"id":"numeric","answer":answer,"answer_type":"lecture_numeric","unit":"A","options":[],"relative_tolerance":.005,"absolute_tolerance_si":1e-8}
		var choice:=Bank.choices(numeric)
		assert(not choice.is_empty() and choice.options.size()==4)
		var distinct: Dictionary={}
		for option in choice.options:distinct[option]=true
		assert(distinct.size()==4)
	var laps:=Laps.new();assert(laps.prepare_laps("laps",1000.,["alice","bob"],Vector3(-6,0,-6),Vector3(6,0,6)))
	assert(laps.decline(true,"bob","laps",10.)=="accepted")
	for checkpoint in 41:laps.observe_position("alice",laps.checkpoints[checkpoint%4],20.+checkpoint)
	assert(laps.snapshot("alice",100.).laps==10 and laps.submissions.alice.correct)
	for seed_value in 40:
		var demonstration=preload("res://scripts/campus/academics/classroom_events/math_demonstration_round.gd").new()
		assert(demonstration.prepare(true,"math-demo","MTH147",1,0,seed_value,120.,["alice"]))
		var distinct: Dictionary={}
		for option in demonstration.public_question.options:distinct[option]=true
		assert(distinct.size()==4 and int(demonstration.public_question.options[demonstration.correct_option])==demonstration.result_value)
	print("TEACHING_PRESENTATION_OVERHAUL LOCAL_FIXTURE PASS objects=2 profiles=%d registered_events=%d snapshot_bytes=%d"%[Profiles.TEACHERS.size(),Registry.ids().size(),var_to_bytes(note).size()])
	board.queue_free();await process_frame;quit(0)
