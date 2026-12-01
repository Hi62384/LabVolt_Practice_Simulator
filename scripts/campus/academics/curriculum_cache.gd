extends RefCounted
## One authoritative arrangement per host-owned course context. Old
## teacher-specific caches are deliberately not read. No project-directory writes.
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")
const DIRECTORY:="user://lecture_content/curricula_objectives_v2"
const MAX_FILES:=48
const MAX_FILE_BYTES:=500000
const KEY_VERSION:=5
static var metrics:={"hits":0,"misses":0,"writes":0,"invalid":0}
static var memory: Dictionary={}

static func lookup(source: Dictionary, _teacher: String="", _seed_value: int=0, _teacher_context: Dictionary={}, allow_local: bool=true) -> Dictionary:
	var key:=_key(source)
	var saved: Dictionary=memory.get(key,{})
	if saved.is_empty():saved=_read(key)
	if saved.is_empty():metrics.misses+=1;return {}
	if not allow_local and saved.get("origin","")=="trusted_local":metrics.misses+=1;return {}
	# Existing validated layouts can be repaired locally rather than requesting
	# another provider curriculum or preserving one-fact topic fragmentation.
	var result:=Validator.normalize(str(saved.get("recipe","")),source)
	if not result.get("ok",false) or result.stages.any(func(stage):return stage.get("supplementary",false)):
		metrics.invalid+=1;memory.erase(key);return {}
	metrics.hits+=1
	result.provenance="trusted_local" if saved.get("origin","")=="trusted_local" else "validated_cache"
	saved.recipe=JSON.stringify(result.recipe)
	_retain(key,saved)
	return result

static func remember(source: Dictionary, _teacher: String, response: String, _teacher_context: Dictionary={}, origin: String="generated") -> Error:
	var accepted:=Validator.normalize(response,source)
	if not accepted.get("ok",false):return ERR_INVALID_DATA
	var key:=_key(source)
	# Never replace an accepted arrangement simply because a different teacher
	# or session requested this context.
	if not lookup(source,"",0,{},origin=="trusted_local").is_empty():return OK
	var saved:={"key":key,"version":Validator.VERSION,"source_version":source.get("source_version",""),
		"origin":"trusted_local" if origin=="trusted_local" else "generated","recipe":JSON.stringify(accepted.recipe)}
	_retain(key,saved)
	var error:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY))
	if error!=OK:return error
	var path:=DIRECTORY+"/"+key+".json"
	var temporary:=path+".tmp"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:return FileAccess.get_open_error()
	file.store_string(JSON.stringify(saved))
	file.flush()
	var write_error:=file.get_error();file.close()
	if write_error!=OK:return write_error
	error=DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(path))
	if error!=OK:return error
	metrics.writes+=1
	_trim(key+".json")
	return OK

static func _retain(key: String,saved: Dictionary) -> void:
	memory.erase(key)
	memory[key]=saved
	while memory.size()>MAX_FILES:memory.erase(memory.keys()[0])

static func _read(key: String) -> Dictionary:
	var path:=DIRECTORY+"/"+key+".json"
	if not FileAccess.file_exists(path):return {}
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return {}
	if file.get_length()>MAX_FILE_BYTES:file.close();metrics.invalid+=1;return {}
	var parser:=JSON.new()
	var error:=parser.parse(file.get_as_text());file.close()
	if error!=OK or not parser.data is Dictionary:return {}
	var saved: Dictionary=parser.data
	if saved.get("key","")!=key or int(saved.get("version",-1))!=Validator.VERSION or not saved.get("recipe") is String:return {}
	return saved

static func _key(source: Dictionary, _teacher: String="", _teacher_context: Dictionary={}) -> String:
	return JSON.stringify([KEY_VERSION,Validator.VERSION,source.get("course",""),source.get("week",0),
		source.get("difficulty",0),source.get("source_version","")],"",true).sha256_text()

static func _trim(keep: String) -> void:
	var directory:=DirAccess.open(DIRECTORY)
	if directory==null:return
	var files: Array=[]
	for name in directory.get_files():
		if name.ends_with(".json") and name!=keep:files.append({"name":name,"time":FileAccess.get_modified_time(DIRECTORY+"/"+name)})
	files.sort_custom(func(a: Dictionary,b: Dictionary):return int(a.time)<int(b.time))
	while files.size()>=MAX_FILES:directory.remove(files.pop_front().name)
