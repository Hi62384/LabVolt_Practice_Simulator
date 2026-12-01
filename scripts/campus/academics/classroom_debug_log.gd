extends RefCounted
## Private, bounded application diagnostics. No RPCs and no arbitrary objects,
## callbacks, audio, request headers, account identity keys or credentials.
const MAX_SESSIONS:=6
const MAX_EVENTS:=600
const MAX_BYTES:=4000000
static var sessions: Dictionary={}
static var order: Array[String]=[]
static var secret_pattern: RegEx
static var identity_pattern: RegEx

static func _secret_field(name: String) -> bool:
	var key:=name.to_lower().replace("-","_")
	return key in ["authorization","headers","identity","identities","local_identity","host_profile","profile_id","account","account_id","password","credential","credentials","api_key","apikey","secret","access_token","refresh_token","session_token","cookie","cookies","audio","pcm","wav","_valid","_request_metadata"] or key.ends_with("_key_secret") or key.ends_with("_password") or key.ends_with("_token")

static func _redact(value: String) -> String:
	var text:=value.left(80000)
	if secret_pattern==null:secret_pattern=RegEx.create_from_string("(?i)(?:sk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{10,}|bearer\\s+[A-Za-z0-9_.-]{12,}|(?:api[_ -]?key|access[_ -]?token|password)\\s*[:=]\\s*[\"']?[^\\s,}\"']+)")
	return secret_pattern.sub(text,"[redacted]",true)

static func safe(value: Variant,depth: int=0) -> Variant:
	if depth>12:return "[depth limit]"
	if value is Dictionary:
		var result: Dictionary={}
		var count:=0
		for key in value:
			if count>=512:break
			var name:=str(key)
			if _secret_field(name):continue
			var safe_name:=_redact(name)
			# Account/identity hashes used as map keys are not useful to diagnostics.
			if safe_name.length()>=32 and safe_name.length()<=128:
				if identity_pattern==null:identity_pattern=RegEx.create_from_string("^[a-fA-F0-9]{32,128}$")
				if identity_pattern.search(safe_name):safe_name="ref:"+safe_name.sha256_text().left(12)
			result[safe_name]=safe(value[key],depth+1);count+=1
		return result
	if value is Array or value is PackedStringArray or value is PackedVector2Array or value is PackedVector3Array:
		var output: Array=[]
		for i in mini(value.size(),512):output.append(safe(value[i],depth+1))
		return output
	if value is Vector2:return [value.x,value.y]
	if value is Vector3:return [value.x,value.y,value.z]
	if value is Rect2:return {"position":safe(value.position),"size":safe(value.size)}
	if value is Color:return value.to_html()
	if value is String or value is StringName:return _redact(str(value))
	if value==null or value is bool or value is int:return value
	if value is float:return value if is_finite(value) else null
	return "[non-serializable]"

static func ensure(id: String) -> Dictionary:
	if id.is_empty():return {}
	if not sessions.has(id):
		while order.size()>=MAX_SESSIONS:sessions.erase(order.pop_front())
		order.append(id)
		sessions[id]={"id":id,"started_at":Time.get_unix_time_from_system(),"active":true,"snapshot":{},"events":[],"event_bytes":0,"dropped_events":0,"next_sequence":0}
	return sessions[id]

static func record(id: String,kind: String,data: Dictionary) -> void:
	if id.is_empty():return
	var session:=ensure(id)
	session.next_sequence=int(session.next_sequence)+1
	var event:={"sequence":session.next_sequence,"at":Time.get_unix_time_from_system(),"monotonic_us":Time.get_ticks_usec(),"type":kind,"data":safe(data)}
	var bytes:=JSON.stringify(event).length()
	if bytes>MAX_BYTES:
		event.data={"truncated":true,"original_chars":bytes}
		bytes=JSON.stringify(event).length()
	session.events.append(event)
	session.event_bytes=int(session.event_bytes)+bytes
	while session.events.size()>MAX_EVENTS or (int(session.event_bytes)>MAX_BYTES and session.events.size()>1):
		session.event_bytes=maxi(0,int(session.event_bytes)-JSON.stringify(session.events.pop_front()).length())
		session.dropped_events=int(session.dropped_events)+1

static func snapshot_overview(id: String,current: Dictionary) -> void:
	var session:=ensure(id)
	if session.is_empty():return
	var previous: Dictionary=session.snapshot.get("Overview",{})
	for key in ["phase","segment","objective","selected_activity","paused","generation_status","curriculum_provenance","board_revision"]:
		if previous.get(key)!=current.get(key):
			record(id,"state_transition",{"field":key,"from":previous.get(key),"to":current.get(key),"segment":current.get("segment",0)})
	session.snapshot["Overview"]=safe(current)
	session.active=true

static func snapshot(id: String,sections: Dictionary) -> void:
	snapshot_overview(id,sections.get("Overview",{}))
	var session:=ensure(id)
	if session.is_empty():return
	# Overview was already sanitized by snapshot_overview; do not traverse it twice.
	for section in sections:
		if section!="Overview":session.snapshot[section]=safe(sections[section])

static func finish_absent(active: Array[String]) -> void:
	for id in order:
		if sessions[id].active and id not in active:
			sessions[id].active=false
			sessions[id].ended_at=Time.get_unix_time_from_system()
			record(id,"session_ended",{})

static func mark_problem(id: String) -> void:
	if not sessions.has(id):return
	sessions[id].last_mark_us=Time.get_ticks_usec()
	record(id,"problem_marked",{"note":"Player marked a problem."})

static func clear_history(id: String) -> void:
	if not sessions.has(id):return
	var session: Dictionary=sessions[id]
	session.events=[]
	session.event_bytes=0
	session.dropped_events=0
	session.erase("last_mark_us")

static func set_detailed(id: String,enabled: bool) -> void:
	if not sessions.has(id):return
	sessions[id].detailed_recording=enabled
	record(id,"diagnostic_recording",{"enabled":enabled})

static func export_session(id: String,scope: String="full") -> Dictionary:
	if not sessions.has(id):return {"ok":false,"error":"No session selected."}
	var folder:="user://classroom_debug"
	var error:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	if error!=OK:return {"ok":false,"error":error_string(error)}
	if scope not in ["full","performance","stt","curriculum","marked"]:return {"ok":false,"error":"Unknown export scope."}
	var original: Dictionary=sessions[id]
	var session:=original.duplicate(false)
	session.export_scope=scope
	var sections: Dictionary=original.snapshot
	var events: Array=original.events
	if scope=="marked":
		if not original.has("last_mark_us"):return {"ok":false,"error":"Mark a problem before exporting the surrounding events."}
		var mark:=int(original.last_mark_us)
		var start:=mark-15000000
		var end:=mark+10000000
		session.mark_window={"from_us":start,"to_us":end,"captured_through_us":Time.get_ticks_usec(),"note":"Retained events only; post-mark events may still be arriving."}
		events=events.filter(func(e: Dictionary):return int(e.get("monotonic_us",0))>=start and int(e.get("monotonic_us",0))<=end)
	elif scope!="full":
		var names: Array=["Overview","Performance","Animation"] if scope=="performance" else (["Overview","Microphone / STT","Audio","AI"] if scope=="stt" else ["Overview","Curriculum","Segments","Whiteboard","Validation","Assessment"])
		var filtered: Dictionary={}
		for section in names:
			if sections.has(section):filtered[section]=sections[section]
		sections=filtered
		events=events.filter(func(e: Dictionary):
			var kind:=str(e.get("type",""))
			if scope=="performance":return "spike" in kind or "gesture" in kind or "transition" in kind or "sample" in kind
			if scope=="stt":return "speech" in kind or "voice" in kind or "transcri" in kind or "microphone" in kind
			return "curriculum" in kind or "lecture" in kind or "board" in kind or "segment" in kind or "transition" in kind)
	session.snapshot=sections
	session.events=events
	var name:=id.sha256_text().left(16)+"_"+str(int(Time.get_unix_time_from_system()))+"_"+str(Time.get_ticks_usec())+"_"+scope
	var path:=folder+"/"+name
	var file:=FileAccess.open(path+".json",FileAccess.WRITE)
	if file==null:return {"ok":false,"error":error_string(FileAccess.get_open_error())}
	file.store_string(JSON.stringify(session,"\t"));file.close()
	file=FileAccess.open(path+".txt",FileAccess.WRITE)
	if file==null:return {"ok":false,"error":error_string(FileAccess.get_open_error())}
	file.store_string("CLASSROOM DEBUG REPORT\nSession: "+id+"\n")
	for section in session.snapshot:
		file.store_string("\n=== "+str(section)+" ===\n"+JSON.stringify(session.snapshot[section],"\t")+"\n")
	file.store_string("\n=== EVENT HISTORY ===\n")
	for event in session.events:file.store_string(JSON.stringify(event)+"\n")
	file.close()
	return {"ok":true,"path":ProjectSettings.globalize_path(path)}
