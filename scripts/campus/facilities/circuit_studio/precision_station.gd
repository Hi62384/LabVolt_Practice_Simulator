extends "res://scripts/dc_station.gd"
## Keep electromechanical companion sources live. All stepping, stateful devices,
## firmware, matrix stamps and numerical solving remain in the existing station.
var committed: Callable
var observed_time:=0.0
var failed_components: Dictionary={}

func _fixed_board_expansion() -> Dictionary:
	return {}

func finish_step(reused: bool=false) -> void:
	super.finish_step(reused)
	var duration:=maxf(0.0,float(solver.time)-observed_time)
	observed_time=float(solver.time)
	if duration>0.0 and committed.is_valid():committed.call(duration)

## Failed packages use an open-circuit approximation on subsequent steps.
func netlist() -> Array:
	var parts:=super.netlist()
	if failed_components.is_empty():return parts
	for i in parts.size():
		var primitive: Dictionary=parts[i]
		var id:=str(primitive.id)
		var owner:=id.trim_prefix("board/").get_slice("/",0)
		if not id.begins_with("board/") or not failed_components.has(owner):continue
		if not primitive.has("a") or not primitive.has("b"):continue
		parts[i]={"id":id,"kind":"R","a":primitive.a,"b":primitive.b,"value":1e9}
	return parts
