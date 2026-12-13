extends SceneTree
const Contract=preload("res://scripts/campus/facilities/circuit_studio/studio_contract.gd")

func _init() -> void:
	var room:=Contract.room_record()
	assert(Contract.valid_room_record(room))
	assert(Contract.ACTION_PAGES.ic_builder!=Contract.ACTION_PAGES.pcb_builder)
	assert(Contract.ACTION_PAGES.has("prototype_bench"))
	var low:=Contract.vector(room.bounds_min);var high:=Contract.vector(room.bounds_max)
	var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Contract.MANIFEST_PATH))
	var keep_min:=Contract.vector(manifest.clearances.door_keep_clear_min)
	var keep_max:=Contract.vector(manifest.clearances.door_keep_clear_max)
	assert(room.number=="M102" and room.title=="Invention Workshop")
	for values in manifest.workstations.values():
		var p:=Contract.vector(values)
		assert(p.x>low.x and p.x<high.x and p.z>low.z and p.z<high.z)
		assert(not (p.x>=keep_min.x and p.x<=keep_max.x and p.z>=keep_min.z and p.z<=keep_max.z))
	var mount_source:=FileAccess.get_file_as_string("res://scripts/campus/facilities/circuit_studio/mount_controller.gd")
	assert(mount_source.contains("mount_succeeded=room.is_ready()"))
	assert(mount_source.contains("return not mount_succeeded"))
	var registry:=preload("res://scripts/campus/world/room_registry.gd").new()
	assert(registry.get_room(Contract.ROOM_ID).get("center")==room.center)
	assert(registry.get_room("circuit_studio").get("number")=="M210" and registry.get_room("circuit_studio").get("kind")=="lecture")
	assert("circuit_studio" in registry.lecture_rooms())
	var ui_source:=FileAccess.get_file_as_string("res://scripts/electronics/ic_pcb_editor/converter_ui.gd")
	for action in ["Blueprint saved.","Buy · $", "Open as standalone PCB", "Duplicate as New Blueprint"]:
		assert(ui_source.contains(action),"Studio blueprint action missing: "+action)
	print("CIRCUIT_STUDIO_SOURCE_CONTRACT_OK")
	quit()

