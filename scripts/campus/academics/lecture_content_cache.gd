extends RefCounted
## Reusable validated content, never an action sequence or a character's memory.
const VERSION:=6
const ROOT:="user://lecture_content/explanations_v6"
const MAX_FILES:=128
const MAX_VARIANTS:=4
const MAX_BYTES:=60000
const CACHEABLE:=["explain","analogy","comparison","misconception","work_example","write_board","draw_board","static_slide","custom"]

static func key_for(teacher: String,board: Dictionary,action: Dictionary,mood: String) -> String:
	var fact: Variant=action.get("fact","")
	return JSON.stringify([VERSION,teacher,board.get("course_id",""),board.get("difficulty",0),
		board.get("source_fingerprint",""),board.get("learning_objective",board.get("title","")),
		action.get("type",""),fact,action.get("teaching_lens",""),mood,action.get("teaching_effort",.5),action.get("teaching_competence",.5),action.get("subject_knowledge",.5),action.get("delivery_mode","explained")]).sha256_text()

static func variants(key: String) -> Array:
	if not _valid_key(key):return []
	var path:=ROOT+"/"+key+".json"
	if not FileAccess.file_exists(path):return []
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>MAX_BYTES:return []
	var parsed: Variant=JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or int(parsed.get("version",0))!=VERSION or parsed.get("key")!=key:return []
	var items: Variant=parsed.get("variants",[])
	if not items is Array or items.size()>MAX_VARIANTS:return []
	return items.filter(func(item):return item is Dictionary and item.get("validated",false) and item.get("text") is String and not str(item.text).is_empty() and str(item.text).length()<=6000)

static func remember(key: String,content: Dictionary) -> Error:
	if not _valid_key(key) or not content.get("validated",false) or not content.get("text") is String or str(content.text).is_empty() or str(content.text).length()>6000:return ERR_INVALID_DATA
	var items:=variants(key)
	if items.any(func(item):return str(item.text)==str(content.text)):return OK
	items.append({"text":str(content.text),"validated":true})
	if items.size()>MAX_VARIANTS:items.pop_front()
	var error:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	if error!=OK:return error
	var path:=ROOT+"/"+key+".json"
	var temporary:=path+".tmp"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"version":VERSION,"key":key,"variants":items}))
	file.flush();error=file.get_error();file.close()
	if error!=OK:return error
	error=DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(path))
	if error==OK:_prune()
	return error

static func _valid_key(key: String) -> bool:
	return key.length()==64 and key.is_valid_hex_number(false)

static func _prune() -> void:
	var files:=DirAccess.get_files_at(ROOT)
	var entries: Array=[]
	for file in files:
		if file.ends_with(".json"):entries.append({"path":ROOT+"/"+file,"time":FileAccess.get_modified_time(ROOT+"/"+file)})
	if entries.size()<=MAX_FILES:return
	entries.sort_custom(func(a,b):return a.time<b.time)
	for i in entries.size()-MAX_FILES:DirAccess.remove_absolute(ProjectSettings.globalize_path(entries[i].path))
