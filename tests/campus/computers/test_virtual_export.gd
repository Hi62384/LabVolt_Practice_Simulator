extends SceneTree
const Export=preload("res://scripts/campus/computers/virtual_export.gd")
func _initialize() -> void:
	var snap:={"folders":["Course","Course/Empty","Course/Nested"],"files":{"Course/Nested/notes.txt":{"text":"A\nB","version":1}},"binary_files":{"Course/data.bin":4}}
	var plan:=Export.plan(snap,[{"path":"Course"},{"path":"Course/Nested"}])
	assert(not plan.has("error") and plan.entries.size()==5)
	assert(Export.plan(snap,[{"path":"../test"}]).has("error"))
	assert(not Export.allowed("CON.txt") and not Export.allowed("Course/..") and not Export.allowed(".campus-os.json"))
	var base: String="user://export-test-"+Crypto.new().generate_random_bytes(8).hex_encode()
	assert(DirAccess.make_dir_recursive_absolute(base)==OK)
	for entry: Dictionary in plan.entries:
		if entry.folder:assert(DirAccess.make_dir_recursive_absolute(base.path_join(str(entry.relative)))==OK)
		else:
			var data:=PackedByteArray([0,255,1,128]) if entry.source.ends_with(".bin") else "A\nB".to_utf8_buffer()
			assert(Export.write_file(base,entry,data,false).is_empty())
			assert(FileAccess.get_file_as_bytes(base.path_join(str(entry.relative)))==data)
			assert(not Export.write_file(base,entry,data,false).is_empty())
			assert(Export.write_file(base,entry,data,true).is_empty())
	assert(DirAccess.dir_exists_absolute(base.path_join("Course/Empty")))
	for entry: Dictionary in plan.entries:
		if not entry.folder:DirAccess.remove_absolute(base.path_join(str(entry.relative)))
	for folder: String in ["Course/Nested","Course/Empty","Course"]:DirAccess.remove_absolute(base.path_join(folder))
	DirAccess.remove_absolute(base)
	print("CAMPUS_EXPORT PASS");quit()
