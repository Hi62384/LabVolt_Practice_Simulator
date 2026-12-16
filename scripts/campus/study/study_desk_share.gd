extends RefCounted
## A durable, table-scoped collaboration authority. Each submission is a
## three-way merge against a bounded history of authoritative revisions.
## Independent changes combine; conflicting edits retain a separate copy.
const Store=preload("res://scripts/campus/study/study_desk_store.gd")
const MAX_BYTES:=512*1024
const HISTORY_LIMIT:=24
const PUBLIC_KINDS:=["paper","notebook","pencil_case","calculator","breadboard"]
var tables: Dictionary={}
var owner_identity:=""
var last_conflicts: Array=[]
var last_error:=""

func configure(ids: Array,owner: String="") -> void:
	tables.clear()
	owner_identity=owner
	for id in ids:
		var items: Array=[]
		if not owner.is_empty():
			var store:=Store.new()
			store.open(storage_identity(owner,str(id)))
			if valid_items(store.items):items=store.items
		tables[str(id)]={"members":[],"revision":0,"items":items,"history":{0:items.duplicate(true)}}

static func storage_identity(owner: String,table: String) -> String:
	return "shared-campus/v2/"+owner.sha256_text()+"/"+table

func table_for(peer: int) -> String:
	for id in tables:
		if peer in tables[id].members:return str(id)
	return ""

func snapshot(table: String) -> Dictionary:
	if not tables.has(table):return {}
	var row: Dictionary=tables[table]
	return {"members":row.members.duplicate(),"revision":row.revision,"items":row.items.duplicate(true),"scope":owner_identity.sha256_text()}

func join(peer: int,table: String) -> bool:
	if peer<=0 or not tables.has(table):return false
	var old:=table_for(peer)
	if not old.is_empty() and old!=table:leave(peer,old)
	var row: Dictionary=tables[table]
	if peer not in row.members:row.members.append(peer)
	return true

func leave(peer: int,table: String) -> bool:
	if not tables.has(table) or peer not in tables[table].members:return false
	tables[table].members.erase(peer)
	return true

func publish(peer: int,table: String,revision: int,items: Array) -> bool:
	last_conflicts=[];last_error=""
	if not tables.has(table) or peer not in tables[table].members:
		last_error="Not a member of this study table.";return false
	var row: Dictionary=tables[table]
	if not row.history.has(revision):
		last_error="The shared desk changed too far ahead. Rebase your local draft.";return false
	if not valid_items(items):
		last_error="Invalid or oversized desk contents.";return false
	var merged:=merge_items(row.history[revision],items,row.items)
	if not merged.ok:
		last_error="The merged desk exceeds its capacity. Your local draft is retained.";return false
	last_conflicts=merged.conflicts
	if merged.items==row.items:return true
	# Publish only after the durable host save succeeds.
	if not owner_identity.is_empty():
		var store:=Store.new()
		store.identity=storage_identity(owner_identity,table)
		store.items=merged.items
		if not store.save():
			last_error="Host could not save the shared desk.";return false
	row.items=merged.items
	row.revision+=1
	row.history[row.revision]=row.items.duplicate(true)
	while row.history.size()>HISTORY_LIMIT:row.history.erase(row.history.keys().front())
	return true

static func _map(items: Array) -> Dictionary:
	var out: Dictionary={}
	for item in items:out[str(item.id)]=item
	return out

static func _prefix(a: Array,b: Array) -> bool:
	if a.size()>b.size():return false
	for index in a.size():
		if a[index]!=b[index]:return false
	return true

# Ink arrays are append-only mergeable when both users add strokes. An
# erasure or rewrite racing another edit is a genuine conflict.
static func _merge_value(base: Variant,local: Variant,remote: Variant,path: String) -> Dictionary:
	if local==remote or local==base:return {"ok":true,"value":remote}
	if remote==base:return {"ok":true,"value":local}
	if path=="page":
		# A view change alone does not create a second notebook.
		return {"ok":true,"value":remote}
	if path.begins_with("strokes/") and local is Array and remote is Array and (base is Array or base==null):
		var original: Array=base if base is Array else []
		if _prefix(original,local) and _prefix(original,remote):
			var combined: Array=remote.duplicate(true)
			var remote_tail: Array=remote.slice(original.size())
			for stroke in local.slice(original.size()):
				var at:=remote_tail.find(stroke)
				if at>=0:remote_tail.remove_at(at)
				else:combined.append(stroke)
			return {"ok":true,"value":combined}
	if path.begins_with("annotations/") and local is Array and remote is Array and (base is Array or base==null):
		var original: Array=base if base is Array else []
		var before:=_map(original)
		var left:=_map(local)
		var right:=_map(remote)
		var combined: Array=[]
		var keys: Array=right.keys()
		for key in left:
			if key not in keys:keys.append(key)
		for key in keys:
			var annotation:=_merge_value(before.get(key),left.get(key),right.get(key),path+"/"+str(key))
			if not annotation.ok:return {"ok":false}
			if annotation.value!=null:combined.append(annotation.value)
		return {"ok":true,"value":combined}
	if local is Dictionary and remote is Dictionary and (base is Dictionary or base==null) and path!="state" and not path.begins_with("state/"):
		var before: Dictionary=base if base is Dictionary else {}
		var result: Dictionary={}
		var keys: Array=local.keys()
		for key in remote:
			if key not in keys:keys.append(key)
		for key in keys:
			var next:=_merge_value(before.get(key),local.get(key),remote.get(key),path+"/"+str(key) if not path.is_empty() else str(key))
			if not next.ok:return next
			if next.value!=null:result[key]=next.value
		return {"ok":true,"value":result}
	return {"ok":false}

static func merge_items(base: Array,local: Array,remote: Array) -> Dictionary:
	# Local recovery drafts may exceed transport capacity or contain invalid
	# page data. Never walk their annotations until all inputs are validated.
	if not valid_items(base) or not valid_items(local) or not valid_items(remote):
		return {"ok":false,"items":remote.duplicate(true),"conflicts":[]}
	var before:=_map(base)
	var changed:=_map(local)
	var current:=_map(remote)
	var result: Array=[]
	var conflicts: Array=[]
	var keys: Array=current.keys()
	for key in changed:
		if key not in keys:keys.append(key)
	for key in keys:
		var b: Variant=before.get(key)
		var l: Variant=changed.get(key)
		var r: Variant=current.get(key)
		var merged: Dictionary
		# Page deletion shifts indices; never merge that with another
		# edit to the same notebook unless only one branch changed it.
		if b is Dictionary and l is Dictionary and r is Dictionary and l!=b and r!=b and l!=r and (int(l.page_count)<int(b.page_count) or int(r.page_count)<int(b.page_count)):
			merged={"ok":false}
		else:merged=_merge_value(b,l,r,"")
		if merged.ok:
			if merged.value!=null:result.append(merged.value.duplicate(true))
			continue
		if r!=null:result.append(r.duplicate(true))
		conflicts.append(str(l.get("name",key) if l is Dictionary else r.get("name",key) if r is Dictionary else key))
		if l is Dictionary:
			var copy: Dictionary=l.duplicate(true)
			# Stable IDs make retries and reconnects idempotent.
			copy.id=("study-conflict|"+str(l.id)+"|"+JSON.stringify(l,"",true)).sha256_text().left(32)
			copy.name=("Conflict copy · "+str(l.name)).left(80)
			copy.stored=true
			# A conflict copy is a separate board, without the original boards’ desk cables.
			copy.state.erase("desk_wires")
			if not current.has(copy.id) and not result.any(func(item):return item.id==copy.id):result.append(copy)
	Store.prune_wires(result)
	if not valid_items(result):
		return {"ok":false,"items":remote.duplicate(true),"conflicts":conflicts}
	return {"ok":true,"items":result,"conflicts":conflicts}

# A client keeps an atomic local journal until the host acknowledges its
# edits. Rejoining the same host/table rebases this draft, not a blind upload.
static func draft_path(identity: String,scope: String,table: String) -> String:
	return "user://study_shared_draft_"+(identity+"|"+scope+"|"+table).sha256_text().left(32)+".cfg"

static func save_draft(path: String,base: Array,items: Array) -> bool:
	if path.is_empty() or not valid_items(base) or not Store.valid(items):return false
	var cfg:=ConfigFile.new()
	cfg.set_value("draft","base",base);cfg.set_value("draft","items",items)
	if cfg.save(path+".tmp")!=OK:return false
	if FileAccess.file_exists(path) and DirAccess.copy_absolute(path,path+".bak")!=OK:return false
	return DirAccess.rename_absolute(path+".tmp",path)==OK

static func load_draft(path: String) -> Dictionary:
	for file in [path,path+".bak"]:
		var cfg:=ConfigFile.new()
		if cfg.load(file)!=OK:continue
		var base: Variant=cfg.get_value("draft","base",null)
		var items: Variant=cfg.get_value("draft","items",null)
		if base is Array and items is Array and valid_items(base) and Store.valid(items):return {"base":base,"items":items}
	return {}

# Explicit private recovery copies only changed items. It never replaces
# the personal desk, and a repeated recovery cannot duplicate its copies.
static func recover_private(path: String,identity: String) -> bool:
	var draft:=load_draft(path)
	if draft.is_empty() or identity.is_empty():return false
	var before:=_map(draft.base)
	var store:=Store.new()
	store.open(identity)
	var existing:=_map(store.items)
	for item in draft.items:
		if before.get(item.id)==item:continue
		var copy: Dictionary=item.duplicate(true)
		copy.id=("study-recovered|"+path+"|"+JSON.stringify(item,"",true)).sha256_text().left(32)
		if existing.has(copy.id):continue
		copy.name=("Recovered · "+str(item.name)).left(80)
		copy.stored=true
		copy.state.erase("desk_wires")
		store.items.append(copy)
		existing[copy.id]=copy
	return Store.valid(store.items) and store.save()

static func clear_draft(path: String) -> void:
	if path.is_empty():return
	for file in [path,path+".bak",path+".tmp"]:
		if FileAccess.file_exists(file):DirAccess.remove_absolute(file)

static func _number(value: Variant,lo: float,hi: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=lo and float(value)<=hi

static func _color(value: Variant) -> bool:
	return value is String and value.length() in [6,8] and value.is_valid_hex_number(false)

static func _point(value: Variant,lo: float=0.0,hi: float=1.0) -> bool:
	return value is Vector2 and value.is_finite() and value.x>=lo and value.x<=hi and value.y>=lo and value.y<=hi

# Bound all recursively decoded variants before model validation; never
# accept resources, node paths, objects, bytecode or unbounded nesting.
static func _plain(value: Variant,depth: int,count: Array) -> bool:
	count[0]+=1
	if depth>16 or int(count[0])>120000:return false
	if value==null or value is bool or value is int:return true
	if value is float:return is_finite(value)
	if value is String:return value.length()<=4096
	if value is Vector2:return value.is_finite()
	if value is Vector2i:return true
	if value is Array:
		if value.size()>4096:return false
		for child in value:
			if not _plain(child,depth+1,count):return false
		return true
	if value is Dictionary:
		if value.size()>512:return false
		for key in value:
			# Dictionary dot assignment in GDScript can create StringName keys.
			# They are equivalent to string keys; still reject other key types.
			if not (key is String or key is StringName) or str(key).length()>256 or not _plain(value[key],depth+1,count):return false
		return true
	return false

static func valid_items(items: Array) -> bool:
	if items.size()>Store.MAX_ITEMS or not _plain(items,0,[0]) or var_to_bytes(items).size()>MAX_BYTES:return false
	for item in items:
		if not item is Dictionary or item.get("kind","") not in PUBLIC_KINDS:return false
		if not item.get("state") is Dictionary or not item.get("strokes") is Dictionary or not item.get("annotations") is Dictionary:return false
		var state: Dictionary=item.state
		if state.has("desk_scale") and not _number(state.desk_scale,.45,2.0):return false
		var allowed:=["desk_scale"]
		match str(item.kind):
			"calculator":
				allowed.append_array(["model","text","result","answer","memory","pending_number","pending_operator","replace_number"])
				if state.get("model","calculator") not in ["calculator","calculator_basic","calculator_financial"]:return false
				for field in ["answer","memory","pending_number"]:
					if state.has(field) and not _number(state[field],-1e300,1e300):return false
				for field in ["text","result","pending_operator"]:
					if state.has(field) and (not state[field] is String or state[field].length()>4096):return false
				if state.has("replace_number") and not state.replace_number is bool:return false
			"breadboard":
				allowed.append_array(["board","desk_wires"])
				var board: Variant=state.get("board",{})
				if not board is Dictionary:return false
				# Shared-mode circuit simulation is confined to built-in
				# components; local custom packages and firmware stay private.
				for key in ["definitions","programs","instance_ids"]:
					if not board.get(key,{}) is Dictionary or not board.get(key,{}).is_empty():return false
				if not board.get("parts",[]) is Array:return false
				for part in board.get("parts",[]):
					if not part is Dictionary or str(part.get("type","")).begins_with("native_") or part.get("type","")=="lv_mcu":return false
					for key in ["firmware","native_program","program","source_path","compiled_image"]:
						if part.has(key):return false
		for key in state:
			if key not in allowed:return false
		for page in item.strokes.values():
			if not page is Array or page.size()>1024:return false
			for stroke in page:
				if not stroke is Dictionary or not stroke.get("points") is Array:return false
				if stroke.points.is_empty() or stroke.points.size()>1024 or not _color(stroke.get("color","")) or not _number(stroke.get("width",0),1,32):return false
				if not _number(stroke.get("hardness",1),0,1) or not _number(stroke.get("opacity",1),0,1):return false
				for point in stroke.points:
					if not _point(point):return false
		for page in item.annotations.values():
			if not page is Array or page.size()>256:return false
			var note_ids: Dictionary={}
			for note in page:
				if not note is Dictionary or not note.get("id") is String or note.id.length()!=32 or not note.id.is_valid_hex_number(false) or note_ids.has(note.id):return false
				note_ids[note.id]=true
				if note.get("kind","") not in ["text","equation"] or not note.get("text") is String or note.text.length()>2048:return false
				if not _point(note.get("position"),-2,3) or not _number(note.get("angle",0),-TAU,TAU) or not _number(note.get("font_size",0),8,96) or not _color(note.get("color","")):return false
				if note.get("font","Sans") not in ["Sans","Serif","Mono"]:return false
				for key in ["box_width","box_height"]:
					if note.has(key) and not _number(note[key],0,2000):return false
				if not _number(note.get("opacity",1),0,1):return false
	return Store.valid(items)
