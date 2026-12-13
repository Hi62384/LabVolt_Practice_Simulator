extends RefCounted
## Session-only, table-scoped collaboration. Private desks are never imported
## into this authority. One editing turn at a time avoids concurrent ink,
## circuit and layout transactions overwriting each other.
const Store=preload("res://scripts/campus/study/study_desk_store.gd")
const MAX_BYTES:=512*1024
const PUBLIC_KINDS:=["paper","notebook","pencil_case","calculator","breadboard"]
var tables: Dictionary={}

func configure(ids: Array) -> void:
	tables.clear()
	for id in ids:tables[str(id)]={"members":[],"editor":0,"revision":0,"items":[]}

func table_for(peer: int) -> String:
	for id in tables:
		if peer in tables[id].members:return str(id)
	return ""

func snapshot(table: String) -> Dictionary:
	return tables.get(table,{}).duplicate(true)

func join(peer: int,table: String) -> bool:
	if peer<=0 or not tables.has(table):return false
	var old:=table_for(peer)
	if not old.is_empty() and old!=table:leave(peer,old)
	var row: Dictionary=tables[table]
	if peer not in row.members:row.members.append(peer)
	if int(row.editor)==0:
		row.editor=peer
		row.revision+=1
	return true

func leave(peer: int,table: String) -> bool:
	if not tables.has(table) or peer not in tables[table].members:return false
	var row: Dictionary=tables[table]
	row.members.erase(peer)
	if int(row.editor)==peer:
		row.editor=0 if row.members.is_empty() else int(row.members[0])
		row.revision+=1
	return true

func pass_turn(peer: int,table: String) -> bool:
	if not tables.has(table):return false
	var row: Dictionary=tables[table]
	if int(row.editor)!=peer or row.members.size()<2:return false
	var index: int=row.members.find(peer)
	row.editor=int(row.members[(index+1)%row.members.size()])
	row.revision+=1
	return true

func publish(peer: int,table: String,revision: int,items: Array) -> bool:
	if not tables.has(table):return false
	var row: Dictionary=tables[table]
	if peer not in row.members or int(row.editor)!=peer or int(row.revision)!=revision:return false
	if not valid_items(items):return false
	row.items=items.duplicate(true)
	row.revision+=1
	return true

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
			if not key is String or key.length()>256 or not _plain(value[key],depth+1,count):return false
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
				allowed.append("board")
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
			for note in page:
				if not note is Dictionary or not note.get("id") is String or note.id.length()!=32 or not note.id.is_valid_hex_number(false):return false
				if note.get("kind","") not in ["text","equation"] or not note.get("text") is String or note.text.length()>2048:return false
				if not _point(note.get("position"),-2,3) or not _number(note.get("angle",0),-TAU,TAU) or not _number(note.get("font_size",0),8,96) or not _color(note.get("color","")):return false
				if note.get("font","Sans") not in ["Sans","Serif","Mono"]:return false
				for key in ["box_width","box_height"]:
					if note.has(key) and not _number(note[key],0,2000):return false
				if not _number(note.get("opacity",1),0,1):return false
	return Store.valid(items)
