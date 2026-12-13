extends RefCounted
## Export never sends real filesystem paths to the server. All destination
## paths are derived from validated virtual names under a user-selected folder.
const Files=preload("res://scripts/campus/computers/virtual_files.gd")
const Apps=preload("res://scripts/campus/computers/application_registry.gd")
const MAX_FILE_BYTES:=150*1024*1024
static func allowed(path: String) -> bool:
	if Files.path(path)!=path or path.is_empty() or Apps.managed(path):return false
	for part: String in path.split("/"):
		if part.to_lower() in [".campus-os.json",".campus-chats.json",".recycle"] or part.ends_with(".") or part.ends_with(" "):return false
		var stem:=part.get_slice(".",0).to_upper()
		if stem in ["CON","PRN","AUX","NUL","COM1","COM2","COM3","COM4","COM5","COM6","COM7","COM8","COM9","LPT1","LPT2","LPT3","LPT4","LPT5","LPT6","LPT7","LPT8","LPT9"]:return false
	return true

static func plan(snapshot: Dictionary,selected: Array) -> Dictionary:
	var paths: Dictionary={}
	for path: String in snapshot.get("folders",[]):paths[path]={"folder":true}
	for path: String in snapshot.get("files",{}):
		paths[path]={"folder":false,"bytes":str(snapshot.files[path].get("text","")).to_utf8_buffer().size()}
	for path: String in snapshot.get("binary_files",{}):
		paths[path]={"folder":false,"bytes":int(snapshot.binary_files[path])}
	var roots: Array[String]=[]
	for entry: Variant in selected:
		if not entry is Dictionary:return {"error":"Invalid selection."}
		var source:=str(entry.get("path",""))
		if not paths.has(source) or not allowed(source):return {"error":"Choose ordinary files or folders to export."}
		if source not in roots:roots.append(source)
	roots.sort_custom(func(a,b):return a.length()<b.length())
	var top: Array[String]=[]
	for source in roots:
		if not top.any(func(parent):return source.begins_with(str(parent)+"/")):top.append(source)
	if top.is_empty():return {"error":"Select files or folders to export."}
	var result: Array=[]
	var used: Dictionary={}
	for source in top:
		var base:=source.get_base_dir()
		for path: String in paths:
			if path!=source and not path.begins_with(source+"/"):continue
			if not allowed(path):return {"error":"A selected folder contains a reserved or unsupported path: "+path}
			var relative:=path if base.is_empty() else path.substr(base.length()+1)
			var key:=relative.to_lower()
			if used.has(key):return {"error":"Two selected entries would have the same destination: "+relative}
			used[key]=true
			var record: Dictionary=paths[path].duplicate()
			record.source=path;record.relative=relative
			if not record.folder and (record.bytes<0 or record.bytes>MAX_FILE_BYTES):return {"error":"Unsupported export size: "+path}
			result.append(record)
	result.sort_custom(func(a,b):return str(a.relative).length()<str(b.relative).length() if a.folder==b.folder else bool(a.folder))
	return {"entries":result}

# Refuse to traverse links or replace files with directories and vice versa.
static func check_target(base: String,entry: Dictionary) -> String:
	var relative: String=entry.relative
	if not allowed(relative):return "Unsafe export path."
	var parts:=relative.split("/")
	var current:=base
	for i in parts.size():
		var dir:=DirAccess.open(current)
		if dir==null:
			if not DirAccess.dir_exists_absolute(current):return ""
			return "Cannot open destination folder."
		var part: String=parts[i]
		if dir.is_link(part):return "Destination contains a symbolic link: "+relative
		var folder: bool=i<parts.size()-1 or entry.folder
		if (folder and dir.file_exists(part)) or (not folder and dir.dir_exists(part)):return "Destination file/folder conflict: "+relative
		current=current.path_join(part)
	return ""

static func write_file(base: String,entry: Dictionary,bytes: PackedByteArray,overwrite: bool) -> String:
	var error:=check_target(base,entry)
	if not error.is_empty():return error
	if bytes.size()!=int(entry.bytes):return "The virtual file changed during export: "+str(entry.source)
	var target:=base.path_join(str(entry.relative))
	if FileAccess.file_exists(target) and not overwrite:return "A destination file already exists: "+str(entry.relative)
	var temp:=target+".labvolt-"+Crypto.new().generate_random_bytes(8).hex_encode()+".tmp"
	var file:=FileAccess.open(temp,FileAccess.WRITE)
	if file==null:return "Cannot write "+str(entry.relative)
	file.store_buffer(bytes);file.flush()
	var code:=file.get_error();file.close()
	if code==OK and check_target(base,entry).is_empty() and (overwrite or not FileAccess.file_exists(target)):
		code=DirAccess.rename_absolute(temp,target)
	else:code=FAILED
	if code!=OK:
		DirAccess.remove_absolute(temp)
		return "Could not export "+str(entry.relative)
	return ""
