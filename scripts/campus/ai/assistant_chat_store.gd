extends RefCounted
## Private, bounded chat records. A USB contains only its owner's chat archive.
## Phone copies are client-local, scoped by actual player and phone IDs.
const PATH:=".campus-chats.json"
const MAX_BYTES:=128*1024
const MAX_CHATS:=32
const MAX_RECORDS:=128
const MAX_MESSAGES:=100
const MAX_TEXT:=8000
const MAX_FILE_BYTES:=16*1024
const Downloads=preload("res://scripts/campus/computers/browser_download.gd")
const Export=preload("res://scripts/campus/computers/virtual_export.gd")

static func valid_id(value: String,length: int) -> bool:
	return value.length()==length and value==value.to_lower() and value.is_valid_hex_number()

static func empty(owner: String) -> Dictionary:
	return {"schema":1,"owner":owner,"chats":{}}

static func clean_files(value: Variant) -> Array:
	var result: Array=[]
	if not value is Array:return result
	var names: Array[String]=[]
	for item in value:
		if result.size()>=3:break
		if not item is Dictionary or not item.get("name") is String or not item.get("text") is String:continue
		var name: String=item.name
		var body: String=item.text
		if name.length()>25 or name.contains("/") or not Export.allowed(name) or not Downloads.is_text(name.get_extension()) or name.to_lower() in names or body.to_utf8_buffer().size()>MAX_FILE_BYTES:continue
		names.append(name.to_lower())
		result.append({"name":name,"text":body})
	return result

static func clean(value: Variant,owner: String) -> Dictionary:
	if not valid_id(owner,48) or not value is Dictionary or value.get("schema")!=1 or value.get("owner")!=owner or not value.get("chats") is Dictionary:return {}
	var records: Dictionary=value.chats
	if records.size()>MAX_RECORDS:return {}
	var out:=empty(owner)
	var live:=0
	for id in records:
		if not id is String or not valid_id(id,32):return {}
		var record: Variant=records[id]
		if not record is Dictionary or not (record.get("updated") is int or record.get("updated") is float) or not record.get("title") is String or record.title.length()>80 or not record.get("deleted",false) is bool:return {}
		var updated: float=float(record.updated)
		if not is_finite(updated) or updated<0 or updated>253402300799000.0:return {}
		var messages: Variant=record.get("messages",[])
		if not messages is Array or messages.size()>MAX_MESSAGES:return {}
		var deleted: bool=record.get("deleted",false)
		var cleaned: Array=[]
		if not deleted:
			live+=1
			if live>MAX_CHATS:return {}
			for message in messages:
				if not message is Dictionary or message.get("role","") not in ["user","assistant"] or not message.get("text") is String or message.text.length()>MAX_TEXT:return {}
				var files: Variant=message.get("files",[])
				var attached: Variant=message.get("attachments",[])
				if not files is Array or not attached is Array or attached.size()>4:return {}
				var artifacts:=clean_files(files)
				if artifacts.size()!=files.size() or (message.role=="user" and not artifacts.is_empty()):return {}
				var labels: Array[String]=[]
				for name in attached:
					if not name is String or name.length()>96:return {}
					labels.append(name)
				var context: Variant=message.get("context","")
				if not context is String or context.length()>8000 or (message.role=="assistant" and not context.is_empty()):return {}
				cleaned.append({"role":message.role,"text":message.text,"files":artifacts,"attachments":labels,"context":context})
		out.chats[id]={"title":record.title,"updated":int(updated),"deleted":deleted,"messages":cleaned}
	if JSON.stringify(out).to_utf8_buffer().size()>MAX_BYTES:return {}
	return out

static func decode(bytes: PackedByteArray,owner: String) -> Dictionary:
	if bytes.is_empty() or bytes.size()>MAX_BYTES:return {}
	return clean(JSON.parse_string(bytes.get_string_from_utf8()),owner)

static func read_drive(drive: RefCounted,owner: String) -> Dictionary:
	if drive==null:return {}
	var bytes: PackedByteArray=drive.entries.get(PATH,{}).get("data",PackedByteArray())
	return decode(bytes,owner)

# Preserve a damaged archive instead of replacing it with an empty one. A
# valid archive left by a previous owner is never exposed to a new owner.
static func can_replace_drive(drive: RefCounted,owner: String) -> bool:
	if not drive.entries.has(PATH):return true
	var bytes: PackedByteArray=drive.entries.get(PATH,{}).get("data",PackedByteArray())
	if bytes.is_empty() or bytes.size()>MAX_BYTES:return false
	var parsed: Variant=JSON.parse_string(bytes.get_string_from_utf8())
	if not parsed is Dictionary or not parsed.get("owner") is String:return false
	var original_owner: String=parsed.owner
	return not clean(parsed,original_owner).is_empty() and (original_owner==owner or valid_id(original_owner,48))

# Merge independent conversations, including tombstones, deterministically.
# Never discard existing messages to satisfy a storage quota.
static func merge(left: Dictionary,right: Dictionary,owner: String) -> Dictionary:
	var out:=empty(owner)
	for input in [left,right]:
		if input.is_empty():continue
		var safe:=clean(input,owner)
		if safe.is_empty():return {}
		for id in safe.chats:
			var incoming: Dictionary=safe.chats[id]
			var existing: Dictionary=out.chats.get(id,{})
			if existing.is_empty() or incoming.updated>existing.updated or (incoming.updated==existing.updated and JSON.stringify(incoming)>JSON.stringify(existing)):
				out.chats[id]=incoming.duplicate(true)
	return clean(out,owner)

static func stamp(record: Dictionary) -> int:
	return maxi(int(Time.get_unix_time_from_system()*1000.0),int(record.get("updated",0))+1)

static func phone_path(owner: String,phone: String) -> String:
	if not valid_id(owner,48) or not valid_id(phone,32):return ""
	return "user://phone_chats_%s_%s.json"%[owner,phone]

static func read_phone(owner: String,phone: String) -> Dictionary:
	var path:=phone_path(owner,phone)
	if path.is_empty() or not FileAccess.file_exists(path):return {}
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return {}
	if file.get_length()>MAX_BYTES:file.close();return {}
	var bytes:=file.get_buffer(file.get_length());file.close()
	return decode(bytes,owner)

static func save_phone(owner: String,phone: String,state: Dictionary) -> bool:
	var path:=phone_path(owner,phone)
	var safe:=clean(state,owner)
	if path.is_empty() or safe.is_empty():return false
	if FileAccess.file_exists(path) and read_phone(owner,phone).is_empty():return false
	var file:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null:return false
	file.store_buffer(JSON.stringify(safe).to_utf8_buffer());file.flush()
	var error:=file.get_error();file.close()
	if error!=OK:return false
	return DirAccess.rename_absolute(path+".tmp",path)==OK
