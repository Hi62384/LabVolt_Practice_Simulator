extends "res://scripts/breadboard_canvas.gd"
signal selection_updated(ids: Array)
var selected_lab_lead := ""
var lab_leads := {}
signal lab_lead_disconnected(port: String)
var maker := false
var fitted:=false
var manual_view := false
var last_rows:=0
var placement_turns:=0
var _selected_wire_key := ""
var selected_wire := -1:
	set(value):
		selected_wire=value
		_selected_wire_key=WireBoard.wire_key(board.wires[value]) if value>=0 and value<board.wires.size() else ""
var message:=""
var context: PopupMenu
var wire_context: PopupMenu
var wire_clipboard: Array=[]
var wire_clipboard_color := ""
const WireBoard=preload("res://scripts/breadboard_model.gd")
const Placement=preload("res://scripts/electronics/circuit_workspace/placement.gd")

func _ready() -> void:
	super._ready()
	set_meta("workspace_embedded",true)
	custom_minimum_size=Vector2(280,240);focus_mode=Control.FOCUS_ALL
	resized.connect(func():if not manual_view:fit_board())
	call_deferred("initial_fit")
	context=PopupMenu.new();add_child(context)
	wire_context=PopupMenu.new();add_child(wire_context)
	wire_context.id_pressed.connect(func(id):
		if id==1:copy_selected()
		elif id==2:delete_selected()
	)
	for title in ["Rotate","Copy","Duplicate","Delete","Fit selection"]:context.add_item(title)
	context.id_pressed.connect(func(id):
		match id:
			0:transform_selected(0,0,true)
			1:copy_selected()
			2:copy_selected();paste_selected()
			3:delete_selected()
			4:fit_selection()
	)

# The core breadboard workspace also commits edits through the shared host
# adapter. Reset an in-progress gesture on accept/revert; the maker subclass
# extends this with its additional grab/placement state.
func reset_interaction() -> void:
	release_io_capture()
	first=""
	_cancel_base_drag()
	dragging=false
	hovered=""
	hovered_wire=-1
	var had_wire:=selected_wire>=0
	selected_wire=-1
	selected_lab_lead=""
	if had_wire:selection_updated.emit(selected.duplicate())
	queue_redraw()

func initial_fit() -> void:
	if not fitted:fit_board()

func fit_board() -> void:
	if size.x<=0 or size.y<=0:return
	if board.get("standalone",false):fitted=true;queue_redraw();return
	var extent := board_extent()+Vector2(8,12)
	zoom=clampf(minf((size.x-48)/extent.x,(size.y-48)/extent.y),.15,4)
	pan=(size-extent*zoom)*.5
	manual_view = false
	fitted=true;last_rows=int(board.rows);queue_redraw()

func fit_selection() -> void:
	if board.get("standalone",false):fit_board();return
	var points: Array[Vector2]=[]
	for part in board.parts:
		if part.id in selected:
			for hole in preload("res://scripts/breadboard_model.gd").pins(part):points.append((at(hole)-pan)/zoom)
	if points.is_empty():return
	var bounds:=Rect2(points[0],Vector2.ONE)
	for point in points:bounds=bounds.expand(point)
	bounds=bounds.grow(35)
	zoom=clampf(minf(size.x/bounds.size.x,size.y/bounds.size.y),.15,4)
	pan=size*.5-bounds.get_center()*zoom;manual_view=true;queue_redraw()

func _disconnect_lab_lead_at(pointer: Vector2) -> bool:
	var nearest := ""
	var distance := maxf(5.0,4.5*zoom)
	for port in lab_leads:
		var hole := str(lab_leads[port].get("hole",""))
		if hole.is_empty():continue
		var pin := at(hole)
		var closest := Vector2(pin.x,clampf(pointer.y,0.0,maxf(0.0,pin.y)))
		var candidate := pointer.distance_to(closest)
		if candidate>=distance:continue
		nearest=str(port)
		distance=candidate
	if nearest.is_empty():return false
	lab_lead_disconnected.emit(nearest)
	return true

func _gui_input(event: InputEvent) -> void:
	# An active base endpoint gesture owns release/cancel before context menus.
	if not base_drag_pin.is_empty():
		super._gui_input(event)
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE:
		dragging=event.pressed;accept_event();return
	if event is InputEventMouseMotion and dragging:
		pan+=event.relative;manual_view=true;queue_redraw();accept_event();return
	if not read_only and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		if _disconnect_lab_lead_at(event.position):
			accept_event()
			return
	if not read_only and event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_RIGHT and first=="" and not wire_selection().is_empty():
			var wire: Array=board.wires[selected_wire]
			wire_context.clear();wire_context.add_item(str(wire[0])+" ↔ "+str(wire[1]),0);wire_context.set_item_disabled(0,true);wire_context.add_item("Copy",1);wire_context.add_item("Delete",2)
			wire_context.position=Vector2i(get_global_mouse_position());wire_context.popup();accept_event();return
		if event.button_index==MOUSE_BUTTON_RIGHT and first=="" and not selected.is_empty():
			context.position=Vector2i(get_global_mouse_position());context.popup();accept_event();return
		if event.button_index==MOUSE_BUTTON_LEFT and selected_type not in ["select","wire","remove","interact","probe+","probe-"]:
			var hole: String=hole_at(event.position)
			if first=="":first=hole
			else:
				var trial: Dictionary=Placement.candidate(board,selected_type,first,hole,placement_turns)
				message=str(trial.error)
				if message=="":
					commit();trial.part.id=str(Time.get_ticks_usec());board=trial.board;first="";design_changed.emit(board)
			queue_redraw();accept_event();return
		if event.button_index==MOUSE_BUTTON_LEFT and selected_type=="select":
			var hit:=_wire_at_pointer(event.position)
			if hit>=0:
				select_wire(hit);accept_event();return
			if selected_wire>=0:
				selected_wire=-1
				selection_updated.emit(selected.duplicate())
	if event is InputEventMouseButton and event.pressed:
		grab_focus()
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if selected_type=="interact" and not read_only and _operate_manual_input(event):
				accept_event()
				return
			_zoom_at(event.position,1.12 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.12,.15,4)
			manual_view=true
			accept_event()
			return
	var old_selection:=selected.duplicate()
	super._gui_input(event)
	if not selected.is_empty():selected_wire=-1
	if old_selection!=selected:selection_updated.emit(selected.duplicate())
	if int(board.rows)!=last_rows:fit_board()

func select_wire(index: int) -> void:
	if index<0 or index>=board.wires.size():return
	selected.clear()
	selected_wire=index
	selection_updated.emit([])
	queue_redraw()

func wire_selection() -> Dictionary:
	if selected_wire<0 or selected_wire>=board.wires.size():return {}
	var wire: Array=board.wires[selected_wire]
	var key:=WireBoard.wire_key(wire)
	if key!=_selected_wire_key:return {}
	return {"type":"wire","key":key,"a":wire[0],"b":wire[1],"color":str(board.get("wire_colors",{}).get(key,"e3ab5c"))}

func change_selected_wire_color(key: String, color: String) -> bool:
	var wire:=wire_selection()
	if read_only or wire.is_empty() or wire.key!=key or color.length()!=6 or not Color.html_is_valid(color):return false
	if Color.from_string(wire.color,Color("e3ab5c")).to_html(false)==color.to_lower():return true
	var candidate:=board.duplicate(true)
	if not candidate.has("wire_colors"):candidate.wire_colors={}
	candidate.wire_colors[key]=color.to_lower()
	if not WireBoard.validate(candidate,{},true).is_empty():return false
	commit()
	board=candidate
	design_changed.emit(board)
	# The existing save/host acknowledgement path can replace the board and
	# reset selection. Rebind only a confirmed, still-present editable wire.
	if read_only:
		queue_redraw()
		return true # Await the authoritative physical-board receipt.
	for index in board.wires.size():
		if WireBoard.wire_key(board.wires[index])==key:
			select_wire(index)
			return str(board.get("wire_colors",{}).get(key,"e3ab5c"))==color.to_lower()
	selected_wire=-1
	selection_updated.emit(selected.duplicate())
	queue_redraw()
	return false

func delete_selected() -> void:
	if read_only:return
	if not wire_selection().is_empty():
		commit();_remove_wire(selected_wire);selected_wire=-1;design_changed.emit(board);queue_redraw()
	else:
		selected_wire=-1
		super.delete_selected()
	selection_updated.emit(selected.duplicate())

func undo() -> void:
	if read_only:return
	super.undo();refresh_selection()

func redo() -> void:
	if read_only:return
	super.redo();refresh_selection()

func refresh_selection() -> void:
	var live: Array=board.parts.map(func(part):return part.id)
	selected=selected.filter(func(id):return id in live)
	selected_wire=-1;selection_updated.emit(selected.duplicate());queue_redraw()

func copy_selected() -> void:
	if not wire_selection().is_empty():
		wire_clipboard=board.wires[selected_wire].duplicate();clipboard=[]
		wire_clipboard_color=str(wire_selection().get("color","e3ab5c"))
	else:wire_clipboard=[];wire_clipboard_color="";super.copy_selected()

func paste_selected() -> bool:
	if read_only:return false
	if wire_clipboard.is_empty():
		var success: bool=super.paste_selected();selection_updated.emit(selected.duplicate());return success
	for offset in range(1,int(board.rows)):
		var wire: Array=[]
		for hole in wire_clipboard:wire.append(str(hole).left(1)+str(int(str(hole).substr(1))+offset))
		var key:=WireBoard.wire_key(wire)
		if board.wires.any(func(existing):return WireBoard.wire_key(existing)==key):continue
		var candidate: Dictionary=board.duplicate(true);candidate.wires.append(wire)
		if not candidate.has("wire_colors"):candidate.wire_colors={}
		candidate.wire_colors[key]=wire_clipboard_color if not wire_clipboard_color.is_empty() else "e3ab5c"
		if WireBoard.validate(candidate,{},true)=="":
			commit();board=candidate;design_changed.emit(board)
			if not read_only:
				for index in board.wires.size():
					if WireBoard.wire_key(board.wires[index])==key:select_wire(index);break
			queue_redraw();return true
	return false

func rotate_or_preview() -> void:
	if selected_type not in ["select","wire","remove","interact","probe+","probe-"]:
		placement_turns=posmod(placement_turns+1,4);queue_redraw()
	else:transform_selected(0,0,true)

func resize_board(rows: int) -> bool:
	if read_only:return false
	var changed: bool=super.resize_board(rows)
	if changed:fit_board()
	return changed

func _draw() -> void:
	super._draw()
	for port in lab_leads:
		var lead: Dictionary=lab_leads[port]
		var hole := hovered if port==selected_lab_lead and not hovered.is_empty() else str(lead.get("hole",""))
		if hole.is_empty():continue
		var pin := at(hole)
		var viewport_top := Vector2(pin.x, 0.0)
		var tint: Color=lead.color
		if pin.y >= 0.0:
			draw_line(pin,viewport_top,tint,maxf(2.0,3.8*zoom),true)
		draw_circle(pin,4.5*zoom,tint,true,-1,true)
	if not wire_selection().is_empty() and selected_wire!=hidden_wire_index:
		var wire: Array=board.wires[selected_wire]
		for hole in wire:draw_arc(at(hole),maxf(6.0,7.0*zoom),0,TAU,24,Color("8de4cc"),2,true)
	if maker: return
	if first=="" and hovered!="" and selected_type not in ["wire","select","remove","interact","probe+","probe-"]:
		var other: String=("F" if hovered.left(1) in "PNABCDE" else "A")+hovered.substr(1)
		draw_placement(Placement.candidate(board,selected_type,hovered,other,placement_turns))
	if hovered!="":
		draw_arc(at(hovered),10*zoom,0,TAU,24,Color("8de4cc"),2,true)
	if first!="":
		draw_line(at(first),get_local_mouse_position(),Color("8de4cc"),2,true)
		if selected_type not in ["wire","select","remove","interact","probe+","probe-"]:
			var trial: Dictionary=Placement.candidate(board,selected_type,first,hovered,placement_turns)
			draw_placement(trial)
			var tint:=Color("8de4cc") if trial.error=="" else Color("ffb6b9")
			if trial.has("part"):
				for hole in preload("res://scripts/breadboard_model.gd").pins(trial.part):draw_circle(at(str(hole)),7*zoom,tint)
			var occupied: Dictionary={}
			for part in board.parts:
				for pin in preload("res://scripts/breadboard_model.gd").pins(part):occupied[str(pin)]=true
			for row in range(1,int(board.rows)+1):
				for col in hole_letters():
					var hole: String=col+str(row)
					if not occupied.has(hole):draw_arc(at(hole),5*zoom,0,TAU,12,Color("8de4cc",.25),1)
	if moving:
		var offset: Vector2=get_local_mouse_position()-move_start
		var trial: Dictionary=Placement.translated(board,selected,roundi(offset.x/(23*zoom)),roundi(offset.y/(23*zoom)))
		var tint:=Color("8de4cc",.7) if trial.error=="" else Color("ffb6b9",.7)
		for part in board.parts:
			if part.id in selected:draw_line(at(part.a)+offset,at(part.b)+offset,tint,8*zoom,true)

func draw_placement(trial: Dictionary) -> void:
	var tint:=Color("8de4cc") if trial.error=="" else Color("ffb6b9")
	if trial.has("part"):
		var part: Dictionary=trial.part
		var center: Vector2=(at(part.a)+at(part.b))*.5
		for pin in preload("res://scripts/breadboard_model.gd").pins(part):
			draw_line(at(str(pin)),center,tint,2,true)
			draw_arc(at(str(pin)),7*zoom,0,TAU,16,tint,2,true)
		draw_rect(Rect2(center-Vector2(14,9)*zoom,Vector2(28,18)*zoom),tint,false,2)
	var label: String=str(preload("res://scripts/breadboard_model.gd").catalog(board).get(selected_type,{}).get("name",selected_type)) if trial.error=="" else str(trial.error)
	draw_string(ThemeDB.fallback_font,get_local_mouse_position()+Vector2(16,-14),label,HORIZONTAL_ALIGNMENT_LEFT,360,14,tint)
