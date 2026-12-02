extends SceneTree
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Renderer=preload("res://scripts/campus/academics/educational_slide_renderer.gd")
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const Interaction=preload("res://scripts/campus/academics/character_interaction.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
var errors: Array[String]=[]

func check(condition: bool,message: String) -> void:
	if not condition:errors.append(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	check(Interaction._retry_classroom_reply({"ok":false,"code":"queue_full"},{}),"Transient request was not recoverable")
	check(Interaction._retry_classroom_reply({"ok":true},{}),"Malformed reply was not recoverable")
	check(not Interaction._retry_classroom_reply({"ok":true},{"speech":"A valid reply."}),"Valid reply would be duplicated")
	check(not Interaction._retry_classroom_reply({"ok":true},{"speech":"","behavior":{"mode":"silence"}}),"Intentional silence would be retried")
	check(not Interaction._retry_classroom_reply({"ok":false,"cancelled":true,"code":"queue_full"},{}),"Cancelled turn would be retried")
	check(Visuals.presentation_request("Could you move aside?").get("op","")=="move_aside","Board visibility request not recognized")
	var inspection:={"sample_ms":0,"remaining_ms":2500}
	for index in range(1,11):check(Runtime.advance_slide_inspection(inspection,index*100,true,false)=="waiting","Slide advanced too early")
	check(int(inspection.remaining_ms)==1500,"Inspection did not count elapsed visible time")
	check(Runtime.advance_slide_inspection(inspection,1100,false,false)=="waiting" and int(inspection.remaining_ms)==1500,"Invisible slide counted as inspection")
	check(Runtime.advance_slide_inspection(inspection,1200,true,true)=="waiting" and int(inspection.remaining_ms)==1500,"Paused slide advanced inspection")
	for index in range(13,27):Runtime.advance_slide_inspection(inspection,index*100,true,false)
	check(Runtime.advance_slide_inspection(inspection,2700,true,false)=="ready","Visible inspection did not complete")
	Log.snapshot("slide-class",{"Overview":{"room":"fixture","course":"ELM253","phase":"lesson"}})
	Log.conversation_session("slide-campus")
	check(Log.preferred_session("fixture")=="slide-class","Campus archive replaced the active classroom")
	var exported:=Log.prepare_export("slide-class","whiteboard")
	check(exported.get("ok",false) and exported.session.session_kind=="classroom","Classroom export mislabeled")
	var spec:={"title":"Current through a conductor","layout":"diagram_focus","elements":[{"id":"flow","kind":"diagram","command":{"lesson_diagram":"charge_flow"}},{"id":"equation","kind":"equation","text":"I = ΔQ / Δt"},{"id":"meaning","kind":"text","text":"Current measures charge passing a point per second."}]}
	spec.focus_ids=["flow","equation","meaning"]
	var slide:=Slides.compile(spec,0)
	check(slide.get("ok",false),"Valid slide was rejected")
	if slide.get("ok",false):
		check(slide.elements.size()==3,"Missing elements")
		check(Slides.focus_for(slide,1)=="equation","Narration focus lost stable element reference")
		for i in slide.elements.size():
			var block: Dictionary=slide.elements[i]
			check(Slides.CONTENT.encloses(block.rect),"Element outside content region")
			for j in range(i+1,slide.elements.size()):check(not block.rect.intersects(slide.elements[j].rect),"Overlapping content")
			if block.kind=="diagram":
				for path: PackedVector2Array in block.paths:
					for point in path:check(block.rect.has_point(point),"Diagram outside allocated area")
		var view:=Renderer.new();root.add_child(view);view.configure(slide)
		await process_frame
		check(view.document.elements.size()==3,"Renderer lost slide content")
		view.queue_free()
		var physical:=Board.new();root.add_child(physical);physical.set_room_active(true)
		slide.id="test-slide";slide.duration=0.;slide.finish_at=100.
		var snapshot:=State.receive_slide(State.project_slide(slide,100.),200.)
		physical.show_presentation_slide(snapshot)
		await process_frame
		check(physical.automatic_slide_ready("test-slide"),"Snapshot slide was not visible on physical board")
		var original=physical.automatic_slide_view
		physical.show_presentation_slide(snapshot)
		check(is_same(original,physical.automatic_slide_view),"Unchanged slide rebuilt on refresh")
		snapshot=snapshot.duplicate(true);snapshot.highlight_id="equation"
		physical.show_presentation_slide(snapshot)
		check(is_same(original,physical.automatic_slide_view) and physical.automatic_slide_view.document.highlight_id=="equation","Highlight did not update the existing slide")
		snapshot=snapshot.duplicate(true);snapshot.hidden=true
		physical.show_presentation_slide(snapshot)
		check(not physical.automatic_slide_ready("test-slide"),"Hidden slide still visible")
		snapshot=snapshot.duplicate(true);snapshot.hidden=false
		physical.show_presentation_slide(snapshot)
		check(physical.automatic_slide_ready("test-slide") and is_same(original,physical.automatic_slide_view),"Restoring a slide rebuilt or lost it")
		physical.show_presentation_slide({})
		check(not physical.automatic_slide_ready("test-slide"),"Removed slide remained visible")
		physical.queue_free()
	# The same standalone renderer must support real circuit topology,
	# numerical plots, and labeled comparison tables, not only canned sketches.
	var visual_cases: Array=[
		{"id":"network","kind":"diagram","command":{"circuit":{"terminals":["A","B"],"branches":[{"parts":[{"kind":"battery","label":"12 V"},{"kind":"resistor","label":"R1"}],"nodes":["C"],"current":"I1","reverse":false}]}}},
		{"id":"plot","kind":"diagram","command":{"graph":{"x_range":[0,2],"y_range":[-2,2],"x_label":"t (s)","y_label":"I (A)","series":[{"label":"I","points":[[0,0],[0.5,2],[1,0],[1.5,-2],[2,0]]}]}}},
		{"id":"table","kind":"diagram","command":{"comparison":[["Quantity","Unit"],["Voltage","V"],["Current","A"]]}},
		{"id":"math","kind":"equation","text":"f(x) = 2x² + 3x − 1"}
	]
	for element: Dictionary in visual_cases:
		var compiled:=Slides.compile({"title":"Teaching example","layout":"stacked","elements":[element]},0)
		check(compiled.get("ok",false),"Standalone visual rejected: "+str(element.id)+" "+str(compiled.get("errors",[])))
		if compiled.get("ok",false) and element.kind=="diagram":
			check(not compiled.elements[0].get("semantic_spec",{}).is_empty(),"Semantic source lost in standalone diagram")
			check(not compiled.elements[0].get("paths",[]).is_empty(),"Diagram contains no visible geometry")
	var damaged:=spec.duplicate(true)
	damaged.elements[0].command={"lesson_diagram":"not-a-real-diagram"}
	var repaired:=Slides.repair(damaged,0)
	check(repaired.get("ok",false) and repaired.get("elements",[]).size()==2 and repaired.has("repair_errors"),"Invalid diagram not repaired individually")
	var oversized:={"title":"Overflow","layout":"stacked","elements":[{"id":"long","kind":"text","text":"A long sentence that must not be clipped. ".repeat(150)}]}
	check(not Slides.compile(oversized,0).get("ok",false),"Oversized text accepted")
	var fallback:=Slides.build({"index":0,"title":"Current","trusted_facts":[{"id":"current","title":"Current","text":"Current measures charge flow in amperes."}]},{"concept_ids":["current"],"narration":"Current measures charge flow."},"conductor")
	check(fallback.get("ok",false) and fallback.get("elements",[]).size()==2,"Trusted visual fallback failed")
	for error in errors:push_error(error)
	print("EDUCATIONAL_SLIDE ","PASS" if errors.is_empty() else "FAIL")
	quit(0 if errors.is_empty() else 1)
