extends "res://scripts/dc_station.gd"
## Keep all runtime damage private to this precision station.
const Flow=preload("res://scripts/campus/facilities/circuit_studio/precision_wire_flow.gd")
var committed: Callable
var observed_time:=0.0
var failed_components: Dictionary={}
var component_health: Dictionary={}
var failed_wire_pairs: Dictionary={}
var solved_parts: Array=[]
var solved_wires: Array=[]

func _fixed_board_expansion() -> Dictionary:
	return {}

func finish_step(reused: bool=false) -> void:
	super.finish_step(reused)
	var duration:=maxf(0.0,float(solver.time)-observed_time)
	observed_time=float(solver.time)
	if duration>0.0 and committed.is_valid():committed.call(duration)

func board_wires() -> Array:
	var links:=super.board_wires()
	if not failed_wire_pairs.is_empty():
		links=links.filter(func(link):return not failed_wire_pairs.has(Flow.key(str(link[0]),str(link[1]))))
	solved_wires=links
	return links

func netlist() -> Array:
	var parts:=super.netlist()
	for i in parts.size():
		var primitive: Dictionary=parts[i]
		var id:=str(primitive.id)
		var relative:=id.trim_prefix("board/")
		var owner:=relative.get_slice("/",0)
		if not id.begins_with("board/"):continue
		var state: Dictionary=component_health.get(relative,component_health.get(owner,{}))
		var failed: bool=failed_components.has(relative) or failed_components.has(owner)
		if not failed and state.is_empty():continue
		if not primitive.has("a") or not primitive.has("b"):continue
		if failed:
			parts[i]={"id":id,"kind":"R","a":primitive.a,"b":primitive.b,"value":1e9}
			continue
		var health:=clampf(float(state.get("health",1.0)),.01,1.0)
		if health>=.999:continue
		var next:=primitive.duplicate(true)
		match str(next.kind):
			"C":next.value=maxf(1e-12,float(next.value)*(.2+.8*health))
			"R":next.value=minf(1e9,float(next.value)/health)
			"LED","D":next.ron=minf(1e9,float(next.get("ron",10.0))/health)
			"L","V":next.resistance=minf(1e9,float(next.get("resistance",.0))/health)
		parts[i]=next
	solved_parts=parts
	return parts
