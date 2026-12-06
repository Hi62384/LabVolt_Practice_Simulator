extends RefCounted
## Generation evidence is bounded separately from the compact classroom log.
## Preserve authored arrays and exact nonsecret strings so exported candidates
## remain replayable. Every protective omission is explicit.
const DebugLog=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const MAX_NODES:=500000
const MAX_DEPTH:=48
const MAX_OMISSIONS:=128
static var _secrets:=RegEx.create_from_string("(?i)(?:sk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{10,}|bearer\\s+[A-Za-z0-9_.-]{12,}|(?:api[_ -]?key|access[_ -]?token|password)[\"']?\\s*[:=]\\s*[\"']?[^\\s,}\"']+)")

static func redact(text: String) -> String:
	return _secrets.sub(text,"[redacted]",true)

static func snapshot(value: Variant) -> Variant:
	var omissions: Array=[]
	var result: Variant=sanitize(value,omissions)
	if result is Dictionary and not omissions.is_empty():
		result.get_or_add("diagnostic_omissions",[]).append_array(omissions)
	return result

static func _omission(omissions: Array,path: String,reason: String,remaining: int=0) -> void:
	if omissions.size()<MAX_OMISSIONS:
		var item: Dictionary={"path":path,"reason":reason}
		if remaining>0:item.remaining=remaining
		omissions.append(item)

static func sanitize(value: Variant,omissions: Array,state: Dictionary={},path: String="$",depth: int=0) -> Variant:
	state.nodes=int(state.get("nodes",0))+1
	if depth>MAX_DEPTH or int(state.nodes)>MAX_NODES:
		_omission(omissions,path,"diagnostic_structure_budget")
		return null
	if value is Dictionary:
		var result: Dictionary={}
		for key in value:
			var name:=str(key)
			if DebugLog._secret_field(name) or name in ["session_state","review_images"]:
				_omission(omissions,path+"."+name,"protected_field")
				continue
			if int(state.nodes)>MAX_NODES:
				_omission(omissions,path,"diagnostic_structure_budget")
				break
			result[redact(name)]=sanitize(value[key],omissions,state,path+"."+name,depth+1)
		return result
	if value is Array or value is PackedStringArray or value is PackedVector2Array or value is PackedVector3Array:
		var result: Array=[]
		for index in value.size():
			if int(state.nodes)>MAX_NODES:
				_omission(omissions,path,"diagnostic_array_budget",value.size()-index)
				break
			result.append(sanitize(value[index],omissions,state,"%s[%d]"%[path,index],depth+1))
		return result
	if value is Vector2 or value is Vector2i:return [value.x,value.y]
	if value is Vector3 or value is Vector3i:return [value.x,value.y,value.z]
	if value is Rect2:return {"position":[value.position.x,value.position.y],"size":[value.size.x,value.size.y]}
	if value is Color:return value.to_html()
	if value is String or value is StringName:
		var text:=str(value)
		var clean:=redact(text)
		if text!=clean:_omission(omissions,path,"credential_redacted")
		return clean
	if value==null or value is bool or value is int:return value
	if value is float:return value if is_finite(value) else null
	_omission(omissions,path,"non_serializable_runtime_value")
	return null
