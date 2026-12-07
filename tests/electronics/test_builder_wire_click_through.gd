extends SceneTree
## Real GUI input events on the Circuit Maker canvas. Occupied holes must not
## silently lift components/jumpers when Wire or Place is selected.
const Board=preload("res://scripts/breadboard_model.gd")
const Maker=preload("res://scripts/electronics/circuit_workspace/maker_canvas.gd")

func _click(point: Vector2, alternate := false) -> InputEventMouseButton:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=point
	event.pressed=true
	event.alt_pressed=alternate
	return event

func _release(point: Vector2) -> InputEventMouseButton:
	var event := _click(point)
	event.pressed=false
	return event

func _drag(canvas: Control, source: Vector2, destination: Vector2) -> void:
	canvas._gui_input(_click(source))
	var motion:=InputEventMouseMotion.new()
	motion.position=destination
	motion.relative=destination-source
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	canvas._gui_input(motion)
	canvas._gui_input(_release(destination))

func _right_click(point: Vector2) -> InputEventMouseButton:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_RIGHT
	event.position=point
	event.pressed=true
	return event

func _initialize() -> void:call_deferred("_run")

func _run() -> void:
	var design: Dictionary=Board.empty()
	design.parts=[{"id":"resistor","type":"r1000","a":"A1","b":"F1"}]
	design.wires=[["F1","F2"]]
	assert(Board.validate(design,{},true)=="")
	var canvas:=Maker.new()
	canvas.board=design.duplicate(true)
	canvas.inventory_catalog=Board.catalog(design)
	canvas.stock_limits={}
	canvas.unlimited=true
	canvas.custom_minimum_size=Vector2(1000,690)
	root.add_child(canvas)
	await process_frame
	canvas.zoom=1.0
	canvas.pan=Vector2.ZERO
	assert(canvas.hole_at(canvas.at("A1"))=="A1","Could not hit component lead hole")
	assert(canvas.hole_at(canvas.at("F2"))=="F2","Could not hit existing wire endpoint")

	canvas.selected_type="wire"
	canvas._gui_input(_click(canvas.at("A1")))
	var body_point: Vector2=(canvas.at("A1")+canvas.at("F1"))*.5
	assert(canvas._body_at(canvas.board.parts[0],body_point),
		"The cancellation fixture must target the physical resistor body")
	canvas._gui_input(_right_click(body_point))
	assert(canvas.first.is_empty() and canvas.board.parts.size()==1 and canvas.board.wires.size()==1,
		"Right-click cancellation destroyed a component instead of cancelling the pending wire")
	assert(canvas.selected_type=="select","Right-click must leave wire placement")
	canvas.selected_type="wire"
	canvas._gui_input(_click(canvas.at("A1")))
	assert(canvas.first.is_empty() and canvas.grabbed_hole.is_empty() and canvas.hidden_wire_index<0,
		"An occupied component pin must reject a new jumper")
	canvas._gui_input(_click(canvas.at("B1")))
	assert(canvas.first=="B1")
	canvas._gui_input(_click(canvas.at("F2")))
	assert(canvas.first=="B1" and canvas.board.wires.size()==1,"Occupied second endpoint must be rejected")
	var bend:=_click(canvas.at("C2"));bend.shift_pressed=true
	canvas._gui_input(bend)
	canvas._gui_input(_click(canvas.at("B2")))
	assert(design.wires.size()+1==canvas.board.wires.size() and canvas.board.wires.has(["B1","B2"]))
	assert(Board.wire_bends(canvas.board,["B1","B2"])==["C2"])
	assert(Board.wire_bends(canvas.board,["B2","B1"])==["C2"])
	assert(not Board.hole_counts(canvas.board).has("C2"),"Bend points are not electrical terminals")
	# The same right-click, with no pending wire, should favor the actual
	# jumper crossing the component body over destructive part deletion.
	canvas.board.wires.append(["A1","F1"])
	var wire_count: int=canvas.board.wires.size()
	assert(canvas._wire_at(body_point)>=0)
	canvas.selected_type="select"
	canvas._gui_input(_right_click(body_point))
	assert(canvas.board.parts.size()==1 and canvas.board.wires.size()==wire_count-1
		and not canvas.board.wires.has(["A1","F1"]),
		"Right-clicking an overlapping jumper deleted the resistor instead of its wire")
	canvas.selected_type="wire"
	canvas.first=""
	canvas._gui_input(_click(canvas.at("F2")))
	assert(canvas.first.is_empty() and canvas.hidden_wire_index<0 and canvas.grabbed_hole.is_empty(),
		"Wire click at an existing jumper endpoint mistakenly began moving it")
	canvas.first=""
	canvas._gui_input(_click(canvas.at("F2"),true))
	assert(canvas.hidden_wire_index>=0 and canvas.grabbed_hole=="F2",
		"Explicit Alt-click should still permit moving an existing jumper endpoint")
	canvas.cancel_grab()
	canvas.board.wires.append(["B3","E6"])
	canvas.selected_type="select"
	var wire_events: Array=[]
	canvas.selection_updated.connect(func(ids):wire_events.append(ids))
	var wire_midpoint: Vector2=(canvas.at("B3")+canvas.at("E6"))*.5
	canvas._gui_input(_click(wire_midpoint))
	assert(canvas.selected_wire==canvas.board.wires.size()-1 and wire_events.back()==["wire:"+str(canvas.selected_wire)])
	canvas.board.wires.pop_back();canvas.selected_wire=-1

	canvas.selected_type="select"
	var before: Dictionary=canvas.board.duplicate(true)
	for scale in [0.25,1.0,3.0]:
		canvas.zoom=scale
		canvas.pan=Vector2(21,17)
		_drag(canvas,canvas.at("A1"),canvas.at("A3"))
		assert(canvas.board.parts[0].a=="A3" and canvas.board.parts[0].b=="F1",
			"First lead must move alone at every zoom")
		assert(Board.validate(canvas.board,{},true)=="")
		canvas.undo()
		assert(canvas.board==before)
		canvas.redo()
		assert(canvas.board.parts[0].a=="A3")
		canvas.undo()
		_drag(canvas,canvas.at("F1"),canvas.at("F3"))
		assert(canvas.board.parts[0].a=="A1" and canvas.board.parts[0].b=="F3",
			"Second lead must move alone")
		canvas.undo()
		var body: Vector2=(canvas.at("A1")+canvas.at("F1"))*.5
		_drag(canvas,body,body+Vector2(46*scale,0))
		assert(canvas.board.parts[0].a=="A3" and canvas.board.parts[0].b=="F3",
			"Body drag must translate both leads")
		canvas.undo()
		var history_count: int=canvas.history.size()
		_drag(canvas,canvas.at("A1"),canvas.at("F1"))
		assert(canvas.board==before and canvas.history.size()==history_count,
			"Invalid endpoint placement must not consume Undo")
		canvas.cancel_grab()
		canvas._gui_input(_click(canvas.at("A1")))
		canvas._gui_input(_right_click(canvas.at("A3")))
		canvas._gui_input(_release(canvas.at("A3")))
		assert(canvas.board==before and not canvas.moving and canvas.lead_drag_hole.is_empty())
	canvas.zoom=1.0
	canvas.pan=Vector2.ZERO
	canvas.selected_type="r1000"
	canvas._gui_input(_click(canvas.at("A1")))
	assert(canvas.grabbed_hole.is_empty(),
		"Place mode must not steal an existing component through its pin")
	canvas._gui_input(_right_click(canvas.at("A1")))
	assert(canvas.selected_type=="select" and canvas.board==before,"Right-click must cancel component placement")
	canvas._gui_input(_click(canvas.at("A1")))
	assert(canvas.grabbed_hole=="A1","A click on a lead must pick it up")
	canvas._gui_input(_click(canvas.at("A3")))
	assert(canvas.board.parts[0].a=="A3","A second click must place the lead")
	canvas.undo()
	canvas._gui_input(_click(canvas.at("F2")))
	assert(canvas.hidden_wire_index>=0,"A click on a wire endpoint must pick it up")
	canvas._gui_input(_right_click(canvas.at("F3")))
	assert(canvas.hidden_wire_index<0 and canvas.board==before,"Right-click must cancel moving a wire")
	canvas.queue_free()
	await process_frame
	print("BUILDER_WIRE_CLICK_THROUGH PASS")
	quit()
