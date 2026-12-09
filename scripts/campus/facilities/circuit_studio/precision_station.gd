extends "res://scripts/dc_station.gd"
## Keep electromechanical companion sources live. All stepping, stateful devices,
## firmware, matrix stamps and numerical solving remain in the existing station.
func _fixed_board_expansion() -> Dictionary:
	return {}
