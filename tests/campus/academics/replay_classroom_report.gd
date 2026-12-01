extends SceneTree
const Replay=preload("res://scripts/campus/academics/classroom_report_replay.gd")
func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		printerr("Supply a full or replay-scope classroom JSON report.")
		quit(2);return
	var file:=FileAccess.open(args[0],FileAccess.READ)
	if file==null or file.get_length()>16000000:
		printerr("Missing or oversized diagnostic report.")
		quit(2);return
	var parsed: Variant=JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		printerr("Invalid diagnostic report JSON.")
		quit(2);return
	var result:=Replay.verify(parsed)
	print(JSON.stringify(result,"\t"))
	quit(0 if result.ok and result.complete else 1)
