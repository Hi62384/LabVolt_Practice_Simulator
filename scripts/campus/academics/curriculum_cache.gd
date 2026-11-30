extends RefCounted
## Host-local, versioned curriculum recipes. These contain no minisegment or
## event sequence; those decisions remain live. Invalid/stale recipes are never
## used. Repeated sources retain several independently authored arrangements.
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")
const DIRECTORY:="user://lecture_content/curricula_v3"
const MAX_VARIANTS:=4
const MAX_FILES:=48
const MAX_FILE_BYTES:=240000
const KEY_VERSION:=2
static var metrics:={"hits":0,"misses":0,"writes":0,"invalid":0}
static var last_choice:={}

static func lookup(source: Dictionary, teacher: String, seed_value: int, teacher_context: Dictionary={}) -> Dictionary:
	var key:=_key(source,teacher,teacher_context)
	var saved:=_read(key)
	var candidates: Array=[]
	for response in saved.get("variants",[]):
		if not response is String:continue
		var result:=Validator.validate(response,source)
		if result.get("ok",false):candidates.append(result)
		else:metrics.invalid+=1
	if candidates.is_empty():metrics.misses+=1;return {}
	var chosen:=posmod(seed_value,candidates.size())
	if candidates.size()>1 and int(last_choice.get(key,-1))==chosen:chosen=(chosen+1)%candidates.size()
	last_choice[key]=chosen
	metrics.hits+=1
	var result: Dictionary=candidates[chosen]
	result.provenance="validated_cache"
	return result

static func remember(source: Dictionary, teacher: String, response: String, teacher_context: Dictionary={}) -> Error:
	if not Validator.validate(response,source).get("ok",false):return ERR_INVALID_DATA
	var key:=_key(source,teacher,teacher_context)
	var saved:=_read(key)
	var variants: Array=saved.get("variants",[])
	if response in variants:return OK
	variants.append(response)
	while variants.size()>MAX_VARIANTS:variants.pop_front()
	var error:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY))
	if error!=OK:return error
	var path:=DIRECTORY+"/"+key+".json"
	var temporary:=path+".tmp"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"version":Validator.VERSION,"source_version":source.get("source_version",""),"variants":variants}))
	file.flush()
	var write_error:=file.get_error();file.close()
	if write_error!=OK:return write_error
	error=DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(path))
	if error!=OK:return error
	metrics.writes+=1
	_trim(key+".json")
	return OK

static func _read(key: String) -> Dictionary:
	var path:=DIRECTORY+"/"+key+".json"
	if not FileAccess.file_exists(path):return {}
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return {}
	if file.get_length()>MAX_FILE_BYTES:file.close();metrics.invalid+=1;return {}
	var value: Variant=JSON.parse_string(file.get_as_text());file.close()
	if not value is Dictionary or int(value.get("version",-1))!=Validator.VERSION or not value.get("variants") is Array or value.variants.size()>MAX_VARIANTS:return {}
	return value

static func _key(source: Dictionary, teacher: String, teacher_context: Dictionary={}) -> String:
	# The recipe schema is unchanged, but an old recipe must not hide a changed
	# specialty, registered profile or persistent generated-teacher context.
	return JSON.stringify([KEY_VERSION,Validator.VERSION,source.get("source_version",""),teacher,teacher_context],"",true).sha256_text()

static func _trim(keep: String) -> void:
	var directory:=DirAccess.open(DIRECTORY)
	if directory==null:return
	var files: Array=[]
	for name in directory.get_files():
		if name.ends_with(".json") and name!=keep:files.append({"name":name,"time":FileAccess.get_modified_time(DIRECTORY+"/"+name)})
	files.sort_custom(func(a: Dictionary,b: Dictionary):return int(a.time)<int(b.time))
	while files.size()>=MAX_FILES:directory.remove(files.pop_front().name)
