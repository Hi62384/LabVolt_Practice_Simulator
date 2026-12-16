extends RefCounted
## Personal study workspace, deliberately independent of graded documents and inventory.
const Equipment = preload("res://scripts/campus/items/equipment_configuration.gd")
const BoardModel = preload("res://scripts/breadboard_model.gd")
const MAX_DESK_WIRES := 96
const KINDS := ["paper", "notebook", "pencil_case", "calculator", "browser","document","breadboard"]
const MAX_ACTIVE := 16
const MAX_ITEMS := 96
const MAX_PAGES := 100
const MAX_BYTES := 32 * 1024 * 1024
var items: Array = []
var identity := ""

func open(owner_identity: String) -> void:
	identity = owner_identity
	items = []
	if identity.is_empty():return
	for file in [path(), path()+".bak"]:
		var cfg := ConfigFile.new()
		if cfg.load(file) != OK:continue
		var candidate: Variant = cfg.get_value("study", "items", null)
		if valid(candidate):
			items = candidate
			return

func path() -> String:
	return "user://study_desk_" + identity.sha256_text().left(32) + ".cfg"

func save() -> bool:
	if identity.is_empty():return false
	if not valid(items):return false
	var file := path()
	var cfg := ConfigFile.new()
	cfg.set_value("study", "items", items)
	if cfg.save(file+".tmp") != OK:return false
	if FileAccess.file_exists(file):
		if DirAccess.copy_absolute(file,file+".bak") != OK:return false
	return DirAccess.rename_absolute(file+".tmp",file) == OK

func active_count() -> int:
	var count := 0
	for item in items:
		if not item.stored:count += 1
	return count

func spawn(kind: String, ruling := "lined", pages := 16, stored := false) -> Dictionary:
	if kind not in KINDS or items.size() >= MAX_ITEMS or (not stored and active_count() >= MAX_ACTIVE):return {}
	if ruling not in Equipment.NOTEBOOK_PAGE_TYPES and not (kind == "notebook" and ruling == "hybrid"):return {}
	var count := clampi(pages,1,MAX_PAGES) if kind == "notebook" else 1
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	var position := Vector2(fmod(float(active_count())*.17,.75),fmod(float(active_count())*.14,.55))
	var number := 1
	var title := kind.replace("_"," ").capitalize()
	while items.any(func(existing):return existing.name=="%s %02d"%[title,number]):number+=1
	var item := {"id":id,"kind":kind,"name":"%s %02d"%[title,number],"stored":stored,"position":position,"ruling":ruling,"page":0,"page_count":count,"page_rulings":{},"strokes":{},"annotations":{},"state":{}}
	items.append(item)
	return item

func find(id: String) -> Dictionary:
	for item in items:
		if item.id == id:return item
	return {}

func store(id: String) -> bool:
	var item := find(id)
	if item.is_empty() or item.stored:return false
	item.stored = true
	return true

func restore(id: String) -> bool:
	var item := find(id)
	if item.is_empty() or not item.stored or active_count() >= MAX_ACTIVE:return false
	item.stored = false
	return true

func remove(id: String) -> bool:
	var item := find(id)
	if item.is_empty():return false
	items.erase(item)
	prune_wires(items)
	return true

func page_ruling(item: Dictionary) -> String:
	if item.ruling != "hybrid":return item.ruling
	return str(item.page_rulings.get(str(item.page),"lined"))

func set_page_ruling(id: String, ruling: String) -> bool:
	var item := find(id)
	if item.is_empty() or item.kind != "notebook" or item.ruling != "hybrid" or ruling not in Equipment.NOTEBOOK_PAGE_TYPES:return false
	item.page_rulings[str(item.page)] = ruling
	return true

func turn_page(id: String, delta: int) -> bool:
	var item := find(id)
	if item.is_empty() or item.kind not in ["paper","notebook","document"]:return false
	if item.kind!="document" and delta>0 and item.page==item.page_count-1 and item.page_count<MAX_PAGES:item.page_count+=1
	var next := clampi(int(item.page)+delta,0,int(item.page_count)-1)
	if next == item.page:return false
	item.page = next
	return true

func delete_page(id: String) -> bool:
	var item:=find(id)
	if item.is_empty() or item.kind not in ["paper","notebook"]:return false
	var removed:=int(item.page)
	for field in ["page_rulings","strokes","annotations"]:
		var shifted: Dictionary={}
		for key in item[field]:
			var index:=int(key)
			if index!=removed:shifted[str(index-1 if index>removed else index)]=item[field][key]
		item[field]=shifted
	item.page_count=maxi(1,int(item.page_count)-1)
	item.page=mini(removed,int(item.page_count)-1)
	return true

func desk_wires() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in items:
		if item.kind != "breadboard" or item.stored:
			continue
		for wire in item.state.get("desk_wires",[]):
			var other := find(wire.other)
			if not other.is_empty() and not other.stored:
				result.append({"owner":item.id,"wire":wire})
	return result

func connect_holes(from: Dictionary,to: Dictionary) -> bool:
	var owner := find(from.id)
	var other := find(to.id)
	if owner.is_empty() or other.is_empty() or owner.stored or other.stored:
		return false
	var wire := {"from":from.hole,"other":to.id,"to":to.hole}
	if not _valid_wire(owner,wire,other):
		return false
	for connection in desk_wires():
		var existing: Dictionary = connection.wire
		if (connection.owner == owner.id and wire == existing) or (connection.owner == other.id and existing.other == owner.id and existing.from == wire.to and existing.to == wire.from):
			return false
	var count := 0
	for item in items:
		count += item.state.get("desk_wires",[]).size()
	if count >= MAX_DESK_WIRES:
		return false
	var links: Array = owner.state.get("desk_wires",[])
	links.append(wire)
	owner.state.desk_wires = links
	return true

func disconnect_wire(connection: Dictionary) -> void:
	var item := find(connection.owner)
	if not item.is_empty() and item.state.has("desk_wires"):
		item.state.desk_wires.erase(connection.wire)
		if item.state.desk_wires.is_empty():
			item.state.erase("desk_wires")

static func _valid_wire(owner: Dictionary,wire: Dictionary,other: Dictionary) -> bool:
	if owner.get("kind","") != "breadboard" or other.get("kind","") != "breadboard":
		return false
	if wire.size() != 3 or not wire.get("from") is String or not wire.get("to") is String or wire.from.length() > 3 or wire.to.length() > 3:
		return false
	if owner.id == other.id and wire.from == wire.to:
		return false
	return BoardModel.valid_hole(owner.state.get("board",BoardModel.empty()),wire.from) and BoardModel.valid_hole(other.state.get("board",BoardModel.empty()),wire.to)

static func prune_wires(items_to_clean: Array) -> void:
	var by_id := {}
	for item in items_to_clean:
		by_id[item.id] = item
	for item in items_to_clean:
		if not item.state.has("desk_wires"):
			continue
		item.state.desk_wires = item.state.desk_wires.filter(func(wire):return _valid_wire(item,wire,by_id.get(wire.other,{})))
		if item.state.desk_wires.is_empty():
			item.state.erase("desk_wires")

static func valid(candidate: Variant) -> bool:
	if not candidate is Array or candidate.size() > MAX_ITEMS or var_to_bytes(candidate).size() > MAX_BYTES:return false
	var ids := {}
	var active := 0
	for item in candidate:
		if not item is Dictionary:return false
		for key in ["id","kind","name","stored","position","ruling","page","page_count","page_rulings","strokes","annotations","state"]:
			if not item.has(key):return false
		if not item.id is String or item.id.length()!=32 or not item.id.is_valid_hex_number(false) or ids.has(item.id):return false
		ids[item.id] = item
		if item.kind not in KINDS or not item.name is String or item.name.length()>80 or not item.stored is bool:return false
		if not item.stored:active += 1
		if not item.position is Vector2 or not item.position.is_finite() or item.position != item.position.clamp(Vector2.ZERO,Vector2.ONE):return false
		if item.ruling not in Equipment.NOTEBOOK_PAGE_TYPES and not (item.kind=="notebook" and item.ruling=="hybrid"):return false
		if not item.page_count is int or item.page_count not in range(1,MAX_PAGES+1) or not item.page is int or item.page not in range(item.page_count):return false
		if item.kind not in ["paper","notebook","document"] and item.page_count!=1:return false
		if not item.state is Dictionary:return false
		if item.kind=="document" and not preload("res://scripts/campus/items/printed_document_store.gd").valid_uid(str(item.state.get("document_uid",""))):return false
		if item.kind=="breadboard" and item.state.has("board") and (not item.state.board is Dictionary or not preload("res://scripts/breadboard_model.gd").validate(item.state.board,{},true).is_empty()):return false
		for key in ["page_rulings","strokes","annotations"]:
			if not item[key] is Dictionary:return false
			for page in item[key]:
				if not page is String or not page.is_valid_int() or str(int(page))!=page or int(page) not in range(item.page_count):return false
				if key=="page_rulings":
					if item[key][page] not in Equipment.NOTEBOOK_PAGE_TYPES:return false
				elif not item[key][page] is Array:return false
	var wire_count := 0
	for item in candidate:
		var desk_wires: Variant = item.state.get("desk_wires",[])
		if not desk_wires is Array or wire_count + desk_wires.size() > MAX_DESK_WIRES:
			return false
		for wire in desk_wires:
			if not wire is Dictionary or not wire.get("other") is String or not _valid_wire(item,wire,ids.get(wire.other,{})):
				return false
		wire_count += desk_wires.size()
	return active <= MAX_ACTIVE
