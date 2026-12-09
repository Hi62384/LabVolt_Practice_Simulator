extends RefCounted
## Bounded local crash recovery independent of the workbench or ZIP export.
## Each completed event is flushed to a separate file then renamed. Earlier
## evidence survives interruption of a later write. Nothing is uploaded.
const Evidence=preload("res://scripts/campus/academics/animation_world_evidence.gd")
const ROOT:="user://animation_world_debug/recovery"
const MAX_EVENTS:=256
const MAX_EVENT_BYTES:=2*1024*1024
const MAX_RUN_BYTES:=24*1024*1024
const MAX_RUNS:=12
var folder:=""
var sequence:=0
var bytes_written:=0
var error:=""

func begin(run_id: String,metadata: Dictionary) -> void:
	if RegEx.create_from_string("^[a-f0-9]{32}$").search(run_id)==null:
		error="Invalid journal run identity.";return
	var root:=ProjectSettings.globalize_path(ROOT)
	var created:=DirAccess.make_dir_recursive_absolute(root)
	if created!=OK:error=error_string(created);return
	var name:="run_"+Time.get_datetime_string_from_system(true).replace(":","-")+"_"+run_id+"_"+str(Time.get_ticks_usec())
	folder=root.path_join(name)
	created=DirAccess.make_dir_recursive_absolute(folder)
	if created!=OK:error=error_string(created);folder="";return
	_prune(root,name)
	append("run_started",metadata)

func append(kind: String,data: Variant) -> void:
	if folder.is_empty() or sequence>=MAX_EVENTS or bytes_written>=MAX_RUN_BYTES:return
	var next:=sequence+1
	var event: Dictionary={"version":1,"sequence":next,"utc":Time.get_datetime_string_from_system(true),"event":kind,"data":Evidence.snapshot(data)}
	var payload:=JSON.stringify(event).to_utf8_buffer()
	if payload.size()>MAX_EVENT_BYTES or bytes_written+payload.size()>MAX_RUN_BYTES:
		payload=JSON.stringify({"version":1,"sequence":next,"event":kind,"omission":"event exceeded local diagnostic byte budget","original_bytes":payload.size()}).to_utf8_buffer()
	if bytes_written+payload.size()>MAX_RUN_BYTES:return
	var path:=folder.path_join("%04d.json"%next)
	var temporary:=path+".part"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:error=error_string(FileAccess.get_open_error());return
	file.store_buffer(payload);file.flush()
	var written:=file.get_error()
	file.close()
	if written!=OK:error=error_string(written);return
	var moved:=DirAccess.rename_absolute(temporary,path)
	if moved!=OK:error=error_string(moved);return
	sequence=next;bytes_written+=payload.size()

func _prune(root: String,active: String) -> void:
	var root_access:=DirAccess.open(root)
	if root_access==null:return
	var names:=root_access.get_directories()
	var pattern:=RegEx.create_from_string("^run_[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}_[a-f0-9]{32}_[0-9]+$")
	var own: Array=[]
	for name in names:
		if name!=active and pattern.search(name)!=null and not root_access.is_link(name):own.append(name)
	own.sort()
	var event_pattern:=RegEx.create_from_string("^[0-9]{4}\\.json(\\.part)?$")
	while own.size()>=MAX_RUNS:
		var path:=root.path_join(str(own.pop_front()))
		var directory:=DirAccess.open(path)
		if directory==null:continue
		# Never traverse nested directories or delete unrelated user files.
		for file in directory.get_files():
			if event_pattern.search(file)!=null:directory.remove(file)
		DirAccess.remove_absolute(path)
