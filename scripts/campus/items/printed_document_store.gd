extends RefCounted
## Print content stays in the selecting player's local profile, never in a school
## snapshot or RPC. Only a random document UID, page count and ordinary ink state
## travel through the existing authoritative paper system.
const MAX_PAGES := 100
const ROOT := "user://printed_documents/"
const ROOM_ID := "printer_room"
const MACHINE_OFFSETS := [Vector3(-7.2,.66,-3.6),Vector3(-7.2,.66,0),Vector3(-7.2,.66,3.6)]
static var title_cache: Dictionary={}
const Notes = preload("res://scripts/notebook_store.gd")

static func valid_uid(uid: String) -> bool:
	if uid.length()!=32:return false
	for character in uid:
		if not "0123456789abcdef".contains(character):return false
	return true

static func near_station(registry: Object,pose: Vector3) -> bool:
	if registry==null or not pose.is_finite() or not registry.room_contains(ROOM_ID,pose):return false
	var center: Vector3=registry.vector(registry.get_room(ROOM_ID).center)
	for offset in MACHINE_OFFSETS:
		if pose.distance_to(center+offset)<3.6:return true
	return false

static func profile_root(identity: String) -> String:
	return ROOT+identity.sha256_text().left(32)

static func folder(identity: String, uid: String) -> String:
	if identity.is_empty() or not valid_uid(uid):return ""
	return profile_root(identity)+"/"+uid

static func valid_metadata(value: Variant) -> bool:
	return value is Dictionary and value.get("uid") is String and valid_uid(value.uid) and value.get("pages") is int and value.pages>=1 and value.pages<=MAX_PAGES

static func read(identity: String, uid: String) -> Dictionary:
	var path := folder(identity,uid)
	if path.is_empty():return {}
	var cfg := ConfigFile.new()
	if cfg.load(path+"/manifest.cfg")!=OK:return {}
	var data: Variant=cfg.get_value("print","document",{})
	if not valid_metadata(data) or data.uid!=uid:return {}
	if not data.get("title") is String or data.title.length()>160:return {}
	if data.get("mode") not in ["text","layout"]:return {}
	var ext := ".txt" if data.mode=="text" else ".png"
	for i in range(data.pages):
		if not FileAccess.file_exists(path+"/%04d"%i+ext):return {}
	return data

static func commit(identity: String, uid: String, title: String, count: int, mode: String) -> bool:
	var path := folder(identity,uid)
	var data := {"uid":uid,"title":title.left(160),"pages":count,"mode":mode}
	if path.is_empty() or not valid_metadata(data) or mode not in ["layout","text"]:return false
	var cfg := ConfigFile.new()
	cfg.set_value("print","document",data)
	if cfg.save(path+"/manifest.tmp")!=OK:return false
	if DirAccess.rename_absolute(path+"/manifest.tmp",path+"/manifest.cfg")!=OK:return false
	var saved := read(identity,uid)
	if saved.is_empty():return false
	if title_cache.size()>=256:title_cache.clear()
	title_cache[identity+":"+uid]=saved.title
	return true

static func list_documents(identity: String) -> Array[Dictionary]:
	var docs: Array[Dictionary]=[]
	var root := DirAccess.open(profile_root(identity))
	if root==null:return docs
	for uid in root.get_directories():
		var entry := read(identity,uid)
		if not entry.is_empty():docs.append(entry)
	docs.sort_custom(func(a: Dictionary,b: Dictionary):return str(a.title).naturalnocasecmp_to(str(b.title))<0)
	return docs

static func title(identity: String, paper: Dictionary) -> String:
	var uid := str(paper.get("document_uid",""))
	var key := identity+":"+uid
	if title_cache.has(key):return str(title_cache[key])
	var data := read(identity,uid)
	if not data.is_empty():
		if title_cache.size()>=256:title_cache.clear()
		title_cache[key]=data.title
	return str(data.get("title","Printed document"))

static func page_file(identity: String, uid: String, index: int) -> String:
	var data := read(identity,uid)
	if data.is_empty() or index<0 or index>=data.pages:return ""
	return folder(identity,uid)+"/%04d"%index+(".txt" if data.mode=="text" else ".png")

static func remember(identity: String, paper: Dictionary) -> bool:
	var uid := str(paper.get("document_uid",""))
	var data := read(identity,uid)
	if data.is_empty():return false
	var content := {"document_uid":uid,"pages":data.pages,"page":int(paper.get("page",0)),
		"strokes":paper.get("strokes",{}),"annotations":paper.get("annotations",{})}
	return Notes.write(identity,content,uid)

static func annotations(identity: String, uid: String) -> Dictionary:
	return Notes.read(identity,uid)
