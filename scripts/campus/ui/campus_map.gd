extends Control
signal room_selected(room_id: String)
var rooms: Array=[]
var floor_index := 0
var hit_boxes := {}
func _ready() -> void:
	custom_minimum_size=Vector2(280,330)
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tooltip_text="Select a room to set walking directions. Use the room list for keyboard navigation."
	mouse_filter=Control.MOUSE_FILTER_STOP
func _draw() -> void:
	hit_boxes.clear()
	draw_rect(Rect2(Vector2.ZERO,size),Color("101e2a"))
	var registry := preload("res://scripts/campus/world/room_registry.gd").new()
	var end := float(registry.data.corridor.z_max if floor_index==0 else registry.data.corridor.upper_z_max)
	var min_z := -18.0 if floor_index==0 else -4.0
	var max_x := float(registry.data.movement_bounds_max[0]) if floor_index==0 else 36.0
	var scale_factor := maxf(.1,minf((size.x-24.0)/(max_x+10.0),(size.y-48.0)/(end-min_z)))
	var origin := Vector2((size.x-(max_x+10.0)*scale_factor)*.5+20.0*scale_factor,38.0-min_z*scale_factor)
	var start := -11.0 if floor_index==0 else -4.0
	draw_rect(Rect2(origin+Vector2(0,start)*scale_factor,Vector2(6,end-start)*scale_factor),Color("365566"))
	if floor_index==0:
		for bounds in [[registry.data.plaza.connector_min,registry.data.plaza.connector_max],[registry.data.plaza.concourse_min,registry.data.plaza.concourse_max],[registry.data.plaza.annex_min,registry.data.plaza.annex_max]]:
			var low: Array=bounds[0]
			var high: Array=bounds[1]
			draw_rect(Rect2(origin+Vector2(float(low[0])-10.0,float(low[2]))*scale_factor,Vector2(float(high[0])-float(low[0]),float(high[2])-float(low[2]))*scale_factor),Color("526c6c"))
	for room in rooms:
		if int(room.get("floor",0))!=floor_index: continue
		var center: Array=room.get("center",[0,0,0]); var dimensions: Array=room.get("size",[8,4,8])
		var point := origin+Vector2(float(center[0])-10,float(center[2]))*scale_factor
		var rect := Rect2(point-Vector2(float(dimensions[0]),float(dimensions[2]))*scale_factor*.5,Vector2(float(dimensions[0]),float(dimensions[2]))*scale_factor)
		hit_boxes[str(room.id)]=rect
		draw_rect(rect,Color("244a55")); draw_rect(rect,Color("80dfc5"),false,1)
		var font_size := clampi(floori(rect.size.x/3.3),8,13)
		draw_string(ThemeDB.fallback_font,rect.position+Vector2(2,minf(rect.size.y-2,font_size+2)),str(room.get("number","")),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color.WHITE)
	draw_string(ThemeDB.fallback_font,Vector2(14,24),"Floor %d · select a room for directions"%(floor_index+1),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("80dfc5"))
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		for id in hit_boxes:
			if hit_boxes[id].has_point(event.position): room_selected.emit(id); accept_event(); break
