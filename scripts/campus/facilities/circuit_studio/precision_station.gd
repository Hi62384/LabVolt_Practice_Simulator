extends "res://scripts/dc_station.gd"
## Keep electromechanical companion sources live. All stepping, stateful devices,
## firmware, matrix stamps and numerical solving remain in the existing station.
var committed: Callable
var observed_time:=0.0

func _fixed_board_expansion() -> Dictionary:
	return {}

func finish_step(reused: bool=false) -> void:
	super.finish_step(reused)
	var duration:=maxf(0.0,float(solver.time)-observed_time)
	observed_time=float(solver.time)
	if duration>0.0 and committed.is_valid():committed.call(duration)
