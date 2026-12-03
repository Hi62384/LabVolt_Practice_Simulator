extends RefCounted
## Private, bounded application diagnostics. No RPCs and no arbitrary objects,
## callbacks, audio, request headers, account identity keys or credentials.
const MAX_SESSIONS:=6
const REPORT_FOLDER:="user://classroom_debug"
const JOURNAL_FOLDER:="user://classroom_debug_internal"
const MAX_EVENTS:=600
const MAX_BYTES:=4000000
const MAX_EVENT_BYTES:=96000
const Journal=preload("res://scripts/campus/academics/classroom_event_journal.gd")
const OMIT_GEOMETRY:=["paths","trace","extra_traces","path_samples","strokes","stroke_points","vertices","indices","glyph_paths"]
# These are installed authored data. Delivery receipts and all unlisted fields
# remain live. Inserting/replacing a plan changes its instance or revision.
const PLAN_ITEM_IMMUTABLE:=["prepared_slide","slide_preparation","slide","narration","original_narration","board_text","material","task","question","visual_action","concept_ids","depends_on","completion_requirements","purpose"]
static var sessions: Dictionary={}
static var order: Array[String]=[]
static var secret_pattern: RegEx
static var identity_pattern: RegEx
# Raw audio is deliberately outside sessions/snapshots and never included in
# text/JSON exports. One explicitly armed, host-local sample at a time.
static var audio_session:=""
static var audio_sample:=PackedByteArray()
static var audio_armed:=false
static var build_metadata: Dictionary={}

static func build_info() -> Dictionary:
	if not build_metadata.is_empty():return build_metadata
	var revision:=str(ProjectSettings.get_setting("application/config/git_commit",""))
	if revision.is_empty():revision=OS.get_environment("LABVOLT_GIT_COMMIT")
	if revision.is_empty() and OS.has_feature("editor"):
		var head_path:="res://.git/HEAD"
		if FileAccess.file_exists(head_path):
			var head:=FileAccess.get_file_as_string(head_path).strip_edges()
			if head.begins_with("ref: "):
				var ref:=head.trim_prefix("ref: ")
				if ref.begins_with("refs/") and not ".." in ref and not "\\" in ref:
					var path:="res://.git/"+ref
					if FileAccess.file_exists(path):revision=FileAccess.get_file_as_string(path).strip_edges()
			else:revision=head
	var valid_sha:=RegEx.create_from_string("^[a-fA-F0-9]{40,64}$")
	build_metadata={"game_version":str(ProjectSettings.get_setting("application/config/version","not configured")),"git_commit":revision if valid_sha.search(revision)!=null else "unavailable","engine_version":Engine.get_version_info().get("string","unknown")}
	return build_metadata

static func set_audio_capture(id: String,enabled: bool) -> void:
	if enabled and sessions.has(id):
		audio_session=id
		audio_sample=PackedByteArray()
		audio_armed=true
	elif audio_session==id:
		audio_session=""
		audio_sample=PackedByteArray()
		audio_armed=false

static func remember_local_audio(id: String,wav: PackedByteArray) -> void:
	if not audio_armed or id!=audio_session or id.is_empty() or not sessions.has(id):return
	if wav.size()<4844 or wav.size()>5760044 or wav.size()%2!=0:return
	if wav.slice(0,4).get_string_from_ascii()!="RIFF" or wav.slice(8,16).get_string_from_ascii()!="WAVEfmt " or wav.slice(36,40).get_string_from_ascii()!="data":return
	if wav.decode_u32(4)!=wav.size()-8 or wav.decode_u32(16)!=16 or wav.decode_u16(20)!=1 or wav.decode_u16(22)!=1 or wav.decode_u32(24)!=16000 or wav.decode_u32(28)!=32000 or wav.decode_u16(32)!=2 or wav.decode_u16(34)!=16 or wav.decode_u32(40)!=wav.size()-44:return
	audio_sample=wav.duplicate()
	audio_armed=false

static func local_audio_stream(id: String) -> AudioStreamWAV:
	if id!=audio_session or audio_sample.is_empty():return null
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=16000
	stream.stereo=false
	stream.data=audio_sample.slice(44)
	return stream

static func export_local_audio(id: String) -> Dictionary:
	if id!=audio_session or audio_sample.is_empty():return {"ok":false,"error":"No opted-in local recording."}
	var folder:="user://classroom_debug"
	var error:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	if error!=OK:return {"ok":false,"error":error_string(error)}
	var path:=folder+"/"+id.sha256_text().left(16)+"_"+str(Time.get_ticks_usec())+"_private_mic.wav"
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:return {"ok":false,"error":error_string(FileAccess.get_open_error())}
	file.store_buffer(audio_sample);file.close()
	return {"ok":true,"path":ProjectSettings.globalize_path(path)}

static func _secret_field(name: String) -> bool:
	var key:=name.to_lower().replace("-","_")
	return key in ["authorization","headers","identity","identities","local_identity","host_profile","profile_id","account","account_id","password","credential","credentials","api_key","apikey","secret","access_token","refresh_token","session_token","cookie","cookies","dossier","life_history","established_biography","conversation_history","prior_turns","earlier_turns","personal_records","memories","reported_facts","topic_summaries","reconsideration_evidence","private_notes","answer_key","correct_answer","audio","pcm","wav","_valid","_request_metadata"] or key.ends_with("_key_secret") or key.ends_with("_password") or key.ends_with("_token")

static func _redact(value: String) -> String:
	var text:=value.left(80000)
	var lower:=text.to_lower()
	if not ("sk-" in lower or "bearer" in lower or "api" in lower or "access" in lower or "password" in lower):return text
	if secret_pattern==null:secret_pattern=RegEx.create_from_string("(?i)(?:sk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{10,}|bearer\\s+[A-Za-z0-9_.-]{12,}|(?:api[_ -]?key|access[_ -]?token|password)\\s*[:=]\\s*[\"']?[^\\s,}\"']+)")
	return secret_pattern.sub(text,"[redacted]",true)

static func safe(value: Variant,depth: int=0,compact: bool=false) -> Variant:
	if depth>12:return "[depth limit]"
	if value is Dictionary:
		var result: Dictionary={}
		var count:=0
		for key in value:
			if count>=512:break
			var name:=str(key)
			if (_secret_field(name) and not (name=="audio" and value[key] is bool)) or (compact and name in OMIT_GEOMETRY):continue
			var safe_name:=_redact(name)
			# Account/identity hashes used as map keys are not useful to diagnostics.
			if safe_name.length()>=32 and safe_name.length()<=128:
				if identity_pattern==null:identity_pattern=RegEx.create_from_string("^[a-fA-F0-9]{32,128}$")
				if identity_pattern.search(safe_name):safe_name="ref:"+safe_name.sha256_text().left(12)
			result[safe_name]=safe(value[key],depth+1,compact);count+=1
		return result
	if value is Array or value is PackedStringArray or value is PackedVector2Array or value is PackedVector3Array:
		var output: Array=[]
		for i in mini(value.size(),512):output.append(safe(value[i],depth+1,compact))
		return output
	if value is Vector2:return [safe(value.x,depth+1),safe(value.y,depth+1)]
	if value is Vector3:return [safe(value.x,depth+1),safe(value.y,depth+1),safe(value.z,depth+1)]
	if value is Rect2:return {"position":safe(value.position),"size":safe(value.size)}
	if value is Color:return value.to_html()
	if value is String or value is StringName:return _redact(str(value))
	if value==null or value is bool or value is int:return value
	if value is float:return value if is_finite(value) else null
	return "[non-serializable]"

static func ensure(id: String) -> Dictionary:
	if id.is_empty():return {}
	var tree:=Engine.get_main_loop() as SceneTree
	if tree!=null and is_instance_valid(tree.root) and not tree.root.tree_exiting.is_connected(close_all):
		tree.root.tree_exiting.connect(close_all,CONNECT_ONE_SHOT)
	if not sessions.has(id):
		while order.size()>=MAX_SESSIONS:
			var old_id: String=order.pop_front()
			if audio_session==old_id:set_audio_capture(old_id,false)
			_close_journal(sessions[old_id])
			sessions.erase(old_id)
		order.append(id)
		sessions[id]={"timeline_offsets":[],"timeline_path":JOURNAL_FOLDER+"/timeline_"+id.sha256_text().left(16)+"_"+str(Time.get_ticks_usec())+".jsonl","timeline_count":0,"timeline_bytes":0,"timeline_lost":0,"id":id,"started_at":Time.get_unix_time_from_system(),"active":true,"snapshot":{},"events":[],"event_sizes":[],"event_bytes":0,"dropped_events":0,"next_sequence":0,"section_revisions":{}}
	return sessions[id]

static func record(id: String,kind: String,data: Dictionary) -> void:
	if id.is_empty():return
	var session:=ensure(id)
	if not session.get("active",false):return
	session.next_sequence=int(session.next_sequence)+1
	var event:={"sequence":session.next_sequence,"at":Time.get_unix_time_from_system(),"monotonic_us":Time.get_ticks_usec(),"type":kind,"class_id":id,"data":safe(data,0,not bool(session.get("detailed_recording",false)))}
	var bytes:=JSON.stringify(event).length()
	# Budget the detached archive by conservative UTF-8 size, not only event
	# count. A burst of small receipts must not exhaust a 512-item queue while
	# its worker is briefly descheduled by rendering.
	var archive_bytes:=bytes*4+256
	if bytes>MAX_EVENT_BYTES:
		event.data={"truncated":true,"original_chars":bytes}
		bytes=JSON.stringify(event).length()
	if _timeline_kind(kind):
		var archive:=event.duplicate(false)
		if bool(event.data.get("truncated",false)):
			archive.data=safe(data,0,true)
			# Detailed geometry may dwarf the compact archived event. Charge the
			# final payload, not the discarded geometry, to the waiting queue.
			archive_bytes=JSON.stringify(archive).length()*4+256
		_append_timeline(session,archive,archive_bytes)
	var sizes: Array=session.get_or_add("event_sizes",[])
	if sizes.size()!=session.events.size():
		sizes.clear()
		for old in session.events:sizes.append(JSON.stringify(old).length())
	session.events.append(event)
	sizes.append(bytes)
	session.event_bytes=int(session.event_bytes)+bytes
	while session.events.size()>MAX_EVENTS or (int(session.event_bytes)>MAX_BYTES and session.events.size()>1):
		session.events.pop_front()
		session.event_bytes=maxi(0,int(session.event_bytes)-int(sizes.pop_front()))
		session.dropped_events=int(session.dropped_events)+1

## Keep instructional history separate from the small, frequently refreshed
## technical ring. Only already-sanitized records are written; no audio.
static func _timeline_kind(kind: String) -> bool:
	# Every event, including provider retries and performance samples, belongs
	# to the durable class history. The inspector still retains only a ring.
	return not kind.is_empty()

static func _append_timeline(session: Dictionary,event: Dictionary,estimated_bytes: int) -> void:
	var journal: RefCounted=session.get("_journal")
	if journal==null:
		journal=Journal.new()
		var error: Error=journal.start(str(session.timeline_path),int(session.timeline_count))
		if error!=OK:
			session.timeline_lost=int(session.timeline_lost)+1
			session.timeline_error=error_string(error)
			return
		session._journal=journal
	if journal.append(event,estimated_bytes):session.timeline_count=int(session.timeline_count)+1
	else:
		session.timeline_lost=int(session.timeline_lost)+1
		session.timeline_error=journal.state().get("error","Journal unavailable.")

static func _close_journal(session: Dictionary) -> void:
	var journal: RefCounted=session.get("_journal")
	if journal==null:return
	journal.close()
	var status: Dictionary=journal.state()
	session.timeline_bytes=int(status.bytes)
	session.timeline_lost=int(session.get("timeline_lost",0))+int(status.failed)
	session.timeline_write_failures=0
	if not str(status.error).is_empty():session.timeline_error=status.error
	session.erase("_journal")

static func close_all() -> void:
	for session: Dictionary in sessions.values():_close_journal(session)

static func _remove_timeline(session: Dictionary) -> void:
	_close_journal(session)
	var path:=str(session.get("timeline_path",""))
	for suffix in ["",".index"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

static func _read_timeline(session: Dictionary) -> Array:
	var result: Array=[]
	var target:=int(session.get("timeline_count",0))
	var journal: RefCounted=session.get("_journal")
	if journal!=null:
		journal.wait_through(target)
		var status: Dictionary=journal.state()
		session.timeline_write_failures=int(status.failed)
		session.timeline_bytes=int(status.bytes)
		if not str(status.error).is_empty():session.timeline_error=status.error
	var path:=str(session.get("timeline_path",""))
	if path.is_empty() or not FileAccess.file_exists(path):return result
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return result
	while not file.eof_reached() and result.size()<target:
		var line:=file.get_line()
		if line.is_empty():continue
		var event: Variant=JSON.parse_string(line)
		if event is Dictionary:result.append(event)
	file.close()
	return result

## The offset index lives beside the journal, so even a very long class does
## not accumulate an unbounded in-memory list. Only the requested page is read.
static func timeline_page(session: Dictionary,page: int,page_size: int,matcher: Callable=Callable()) -> Dictionary:
	var target:=int(session.get("timeline_count",0))
	var journal: RefCounted=session.get("_journal")
	if journal!=null:journal.wait_through(target)
	var path:=str(session.get("timeline_path",""))
	if target==0 or not FileAccess.file_exists(path):return {"events":[],"matching_events":0,"page":1,"timeline_lost":session.get("timeline_lost",0)}
	var file:=FileAccess.open(path,FileAccess.READ)
	var index:=FileAccess.open(path+".index",FileAccess.READ)
	if file==null or index==null:return {"events":[],"matching_events":0,"page":1,"timeline_lost":target}
	target=mini(target,int(index.get_length()/8))
	var matches: Array[int]=[]
	if matcher.is_valid():
		for i in target:
			index.seek(i*8);var offset:=index.get_64();file.seek(offset)
			var item: Variant=JSON.parse_string(file.get_line())
			if item is Dictionary and matcher.call(item):matches.append(offset)
	var count:=matches.size() if matcher.is_valid() else target
	page=clampi(page,0,maxi(0,ceili(float(count)/page_size)-1))
	var end:=maxi(0,count-page*page_size)
	var events: Array=[]
	for i in range(maxi(0,end-page_size),end):
		var offset: int
		if matcher.is_valid():offset=matches[i]
		else:index.seek(i*8);offset=index.get_64()
		file.seek(offset)
		var item: Variant=JSON.parse_string(file.get_line())
		if item is Dictionary:events.append(item)
	file.close();index.close()
	return {"events":events,"matching_events":count,"page":page+1,"timeline_lost":session.get("timeline_lost",0)}

## Prefer the player's current live class, then another live class; a
## campus conversation archive must never silently replace a classroom report.
static func preferred_session(room: String="") -> String:
	var recent_class:=""
	var active_class:=""
	for index in range(order.size()-1,-1,-1):
		var id: String=order[index]
		var session: Dictionary=sessions.get(id,{})
		if session.is_empty() or session.get("conversation_session",false):continue
		if recent_class.is_empty():recent_class=id
		if not session.get("active",false):continue
		if not room.is_empty() and session.get("snapshot",{}).get("Overview",{}).get("room","")==room:return id
		if active_class.is_empty():active_class=id
	if not active_class.is_empty():return active_class
	if not recent_class.is_empty():return recent_class
	return order.back() if not order.is_empty() else ""

static func conversation_session(id: String) -> void:
	var session:=ensure(id)
	session.conversation_session=true
	if not session.snapshot.has("Overview"):session.snapshot.Overview={"course":"Campus conversations","room":"All local rooms"}

static func finish_conversation_session(id: String) -> void:
	_finish_session(id)

static func _finish_session(id: String) -> void:
	if not sessions.has(id) or not sessions[id].active:return
	record(id,"session_ended",{})
	var session: Dictionary=sessions[id]
	session.active=false
	session.ended_at=Time.get_unix_time_from_system()
	_close_journal(session)

static func finish_all_sessions() -> void:
	for id in order:_finish_session(id)

static func snapshot_overview(id: String,current: Dictionary) -> void:
	var session:=ensure(id)
	if session.is_empty():return
	var previous: Dictionary=session.snapshot.get("Overview",{})
	for key in ["phase","segment","objective","selected_activity","paused","generation_status","curriculum_provenance","board_revision","pause_reason"]:
		if previous.get(key)!=current.get(key):
			record(id,"state_transition",{"field":key,"from":previous.get(key),"to":current.get(key),"segment":current.get("segment",0)})
	var sanitized: Dictionary=safe(current)
	if session.snapshot.get("Overview",{})!=sanitized:
		session.snapshot["Overview"]=sanitized
		var revisions: Dictionary=session.get_or_add("section_revisions",{})
		revisions["Overview"]=int(revisions.get("Overview",0))+1
	session.active=true

static func snapshot(id: String,sections: Dictionary,immutable_curriculum:=false) -> void:
	snapshot_overview(id,sections.get("Overview",{}))
	var session:=ensure(id)
	if session.is_empty():return
	# Overview was already sanitized by snapshot_overview; do not traverse it twice.
	for section in sections:
		if section=="Overview":continue
		var sanitized: Variant
		var raw: Variant=sections[section]
		# The trusted catalogue's source_version hashes the complete authored
		# source graph. Reuse only its already redacted immutable view; progress,
		# recipe, minisegments and other changing sections are sanitized afresh.
		if immutable_curriculum and section=="Curriculum" and raw is Dictionary and raw.get("source") is Dictionary:
			var rest: Dictionary=raw.duplicate(false)
			var source: Dictionary=rest.source
			rest.erase("source")
			var previous: Dictionary=session.snapshot.get("Curriculum",{})
			var version:=str(source.get("source_version",""))
			var same_source: bool=not version.is_empty() and version==previous.get("source",{}).get("source_version","")
			# Predefined stages and recipe are authored data. Cache their redacted
			# values by source identity; never cache changing delivery state.
			var fixed_fields: Dictionary={}
			if raw.get("provenance","")=="predefined":
				for field in ["stages","recipe"]:
					if rest.has(field):
						fixed_fields[field]=previous[field] if same_source and previous.has(field) else safe(rest[field],1)
						rest.erase(field)
			sanitized=safe(rest)
			sanitized.merge(fixed_fields,true)
			sanitized.source=previous.source if same_source else safe(source,1)
		elif immutable_curriculum and section=="Segments" and raw is Dictionary and raw.get("segment_plans") is Dictionary:
			var rest: Dictionary=raw.duplicate(false)
			rest.erase("segment_plans")
			sanitized=safe(rest)
			sanitized.segment_plans=_safe_segment_plans(session,raw.segment_plans)
		else:sanitized=safe(raw)
		if session.snapshot.get(section)!=sanitized:
			session.snapshot[section]=sanitized
			var revisions: Dictionary=session.get_or_add("section_revisions",{})
			revisions[section]=int(revisions.get(section,0))+1

static func _safe_segment_plans(session: Dictionary,plans: Dictionary) -> Dictionary:
	# Cache only redacted immutable values, never live source Dictionaries.
	# Each refresh overlays freshly sanitized progress, failures and receipts.
	var previous: Dictionary=session.get("_plan_snapshot_cache",{})
	var retained: Dictionary={}
	var output: Dictionary={}
	for key in plans:
		if not plans[key] is Dictionary:continue
		var plan: Dictionary=plans[key]
		var identity: Array=[plan.get("instance",0),plan.get("revision",0),plan.get("prepared_ms",0),plan.get("segment_id",""),plan.get("source_version","")]
		var cache: Dictionary=previous.get(key,{})
		var reusable: bool=int(plan.get("instance",0))>0 and cache.get("identity",[])==identity
		if not reusable:cache={"identity":identity,"items":{}}
		var rest:=plan.duplicate(false)
		rest.erase("minisegments")
		var view: Dictionary=safe(rest,1,true)
		var items: Array=[]
		for index in plan.get("minisegments",[]).size():
			var item: Dictionary=plan.minisegments[index]
			var item_key:=str(index)+":"+str(item.get("id",""))
			var fixed: Dictionary=cache.items.get(item_key,{})
			var dynamic:=item.duplicate(false)
			for field in PLAN_ITEM_IMMUTABLE:
				if not item.has(field):continue
				if not reusable or not fixed.has(field):
					fixed[field]=safe(item[field],1,true)
					session.plan_snapshot_cache_builds=int(session.get("plan_snapshot_cache_builds",0))+1
				dynamic.erase(field)
			var live: Dictionary=safe(dynamic,1,true)
			live.merge(fixed,false)
			items.append(live)
			cache.items[item_key]=fixed
		view.minisegments=items
		output[str(key)]=view
		retained[key]=cache
	# Dropped/replaced plans release their cached documents at this boundary.
	session._plan_snapshot_cache=retained
	return output

static func finish_absent(active: Array[String]) -> void:
	for id in order:
		if sessions[id].active and not sessions[id].get("conversation_session",false) and id not in active:
			_finish_session(id)

static func mark_problem(id: String) -> void:
	if not sessions.has(id):return
	sessions[id].last_mark_us=Time.get_ticks_usec()
	record(id,"problem_marked",{"note":"Player marked a problem."})

static func clear_history(id: String) -> void:
	if not sessions.has(id):return
	var session: Dictionary=sessions[id]
	_remove_timeline(session)
	session.timeline_lost=int(session.get("timeline_lost",0))+int(session.get("timeline_count",0))
	session.timeline_count=0;session.timeline_bytes=0;session.timeline_offsets=[]
	session.events=[]
	session.event_sizes=[]
	session.event_bytes=0
	session.dropped_events=0
	session.erase("last_mark_us")
	if audio_session==id:set_audio_capture(id,false)

static func set_detailed(id: String,enabled: bool) -> void:
	if not sessions.has(id):return
	sessions[id].detailed_recording=enabled
	record(id,"diagnostic_recording",{"enabled":enabled})

static func prepare_export(id: String,scope: String="full",defer_timeline: bool=false) -> Dictionary:
	if not sessions.has(id):return {"ok":false,"error":"No session selected."}
	if scope not in ["full","performance","stt","curriculum","whiteboard","marked","replay","conversation"]:return {"ok":false,"error":"Unknown export scope."}
	var original: Dictionary=sessions[id]
	var session:=original.duplicate(false)
	session.erase("event_sizes")
	session.erase("_plan_snapshot_cache")
	session.erase("timeline_path");session.erase("timeline_offsets");session.erase("_journal")
	session.export_scope=scope
	session.session_kind="campus_conversations" if original.get("conversation_session",false) else "classroom"
	if scope in ["full","replay","curriculum","conversation","whiteboard"]:
		if defer_timeline:
			session._archive_source={"timeline_path":ProjectSettings.globalize_path(str(original.timeline_path)),"timeline_count":int(original.timeline_count),"timeline_lost":int(original.timeline_lost),"_journal":original.get("_journal")}
		else:
			session.teaching_timeline=_read_timeline(original)
			session.timeline_lost=int(original.get("timeline_lost",0))+int(original.get("timeline_write_failures",0))
			session.timeline_error=original.get("timeline_error","")
			session.timeline_complete=int(session.timeline_lost)==0 and session.teaching_timeline.size()==int(original.get("timeline_count",-1))
	var sections: Dictionary=original.snapshot
	var events: Array=session.get("teaching_timeline",original.events) if scope=="full" else original.events
	if scope=="full":session.inspector_evicted_events=int(original.get("dropped_events",0));session.dropped_events=int(session.get("timeline_lost",0))
	if scope=="conversation":
		sections={"Overview":sections.get("Overview",{})}
		events=[]
	elif scope=="marked":
		if not original.has("last_mark_us"):return {"ok":false,"error":"Mark a problem before exporting the surrounding events."}
		var mark:=int(original.last_mark_us)
		var start:=mark-15000000
		var end:=mark+10000000
		session.mark_window={"from_us":start,"to_us":end,"captured_through_us":Time.get_ticks_usec(),"note":"Retained events only; post-mark events may still be arriving."}
		events=events.filter(func(e: Dictionary):return int(e.get("monotonic_us",0))>=start and int(e.get("monotonic_us",0))<=end)
	elif scope!="full":
		var names: Array=["Overview","Performance","Animation"] if scope=="performance" else (["Overview","Microphone / STT","Audio","AI"] if scope=="stt" else ["Overview","Curriculum","Segments","Whiteboard","Validation","Assessment","Runtime"])
		if scope=="whiteboard":names=["Overview","Whiteboard","Animation","Performance"]
		var filtered: Dictionary={}
		for section in names:
			if sections.has(section):filtered[section]=sections[section]
		sections=filtered
		events=events.filter(func(e: Dictionary):
			var kind:=str(e.get("type",""))
			if scope=="performance":return "spike" in kind or "gesture" in kind or "transition" in kind or "sample" in kind
			if scope=="stt":return "speech" in kind or "voice" in kind or "transcri" in kind or "microphone" in kind
			if scope=="whiteboard":return "board" in kind or "slide" in kind or "gesture" in kind or "transition" in kind
			return "curriculum" in kind or "lecture" in kind or "board" in kind or "slide" in kind or "segment" in kind or "transition" in kind or "speech_delivery" in kind or "speech_queued" in kind or "activity_selected" in kind or "replay_teaching" in kind or "student_dialogue" in kind)
	session.snapshot=sections
	session.events=events
	# Detach the bounded, already sanitized document on the main thread. The
	# worker owns this copy, and never reads live session dictionaries or Nodes.
	return {"ok":true,"session":session.duplicate(true)}

static func export_session(id: String,scope: String="full") -> Dictionary:
	var prepared:=prepare_export(id,scope)
	if not prepared.ok:return prepared
	return write_export(prepared.session,ProjectSettings.globalize_path(REPORT_FOLDER))

## Delete only generated report names and old journals from the pre-separation
## reports folder. Never touch unrelated saves, the new internal journal, or private microphone WAVs.
static func clear_exported_reports(folder: String=REPORT_FOLDER) -> Dictionary:
	var directory:=DirAccess.open(folder)
	if directory==null:return {"removed":0,"failed":0,"error":"" if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(folder)) else "Unable to open report folder."}
	var pattern:=RegEx.create_from_string("^[0-9a-f]{16}_[0-9]+_[0-9]+_(full|performance|stt|curriculum|whiteboard|marked|replay|conversation)\\.(json|txt|jsonl)$")
	var legacy_pattern:=RegEx.create_from_string("^timeline_[0-9a-f]{16}_[0-9]+\\.jsonl(\\.index)?$")
	var removed:=0
	var failed:=0
	for name in directory.get_files():
		if pattern.search(name)==null and legacy_pattern.search(name)==null:continue
		if directory.remove(name)==OK:removed+=1
		else:failed+=1
	return {"removed":removed,"failed":failed,"error":""}

static func _export_failure(path: String,message: String,published: Array=[]) -> Dictionary:
	for suffix in [".json",".txt",".jsonl"]:
		if FileAccess.file_exists(path+suffix+".part"):DirAccess.remove_absolute(path+suffix+".part")
		if suffix in published and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	return {"ok":false,"error":message}

static func write_export(session: Dictionary,folder: String) -> Dictionary:
	# The inspector invokes this on a worker: no archive parsing or large JSON
	# construction occurs during an active gameplay frame.
	if session.has("_archive_source"):
		var source: Dictionary=session._archive_source
		session.teaching_timeline=_read_timeline(source)
		session.timeline_lost=int(source.get("timeline_lost",0))+int(source.get("timeline_write_failures",0))
		session.timeline_error=source.get("timeline_error","")
		session.timeline_complete=int(session.timeline_lost)==0 and session.teaching_timeline.size()==int(source.get("timeline_count",-1))
		session.erase("_archive_source")
		if session.get("export_scope","")=="full":session.events=session.teaching_timeline;session.dropped_events=session.timeline_lost
	var error:=DirAccess.make_dir_recursive_absolute(folder)
	if error!=OK:return {"ok":false,"error":error_string(error)}
	var scope:=str(session.get("export_scope","full"))
	var id:=str(session.get("id",""))
	if scope in ["full","replay","curriculum"]:
		session.reproduction=preload("res://scripts/campus/academics/classroom_report_replay.gd").verify(session)
	var name:=id.sha256_text().left(16)+"_"+str(int(Time.get_unix_time_from_system()))+"_"+str(Time.get_ticks_usec())+"_"+scope
	var path:=folder+"/"+name
	# Write into temporary files. Final names are never exposed while open,
	# and a failed export cannot leave a seemingly complete partial bundle.
	var suffixes: Array=[".json",".txt"]
	if session.has("teaching_timeline"):suffixes.append(".jsonl")
	for suffix in suffixes:
		if FileAccess.file_exists(path+suffix):return {"ok":false,"error":"Report filename already exists."}
	var file:=FileAccess.open(path+".json.part",FileAccess.WRITE)
	if file==null:return _export_failure(path,error_string(FileAccess.get_open_error()))
	file.store_string(JSON.stringify(session,"\t"));file.flush()
	var write_error:=file.get_error()
	file.close()
	if write_error!=OK:return _export_failure(path,"Writing diagnostic JSON failed.")
	file=FileAccess.open(path+".txt.part",FileAccess.WRITE)
	if file==null:return _export_failure(path,error_string(FileAccess.get_open_error()))
	file.store_string("CLASSROOM DEBUG REPORT\nSession: "+id+"\n")
	for section in session.snapshot:
		file.store_string("\n=== "+str(section)+" ===\n"+JSON.stringify(session.snapshot[section],"\t")+"\n")
	file.store_string("\n=== EVENT HISTORY ===\n")
	for event in session.events:file.store_string(JSON.stringify(event)+"\n")
	if session.has("teaching_timeline"):
		file.store_string("\n=== TEACHING AND CONVERSATION TIMELINE ===\n")
		file.store_string("Complete: "+str(session.get("timeline_complete",false))+"; omitted events: "+str(session.get("timeline_lost",0))+"\n")
		for event in session.teaching_timeline:file.store_string(JSON.stringify(event)+"\n")
	file.flush();write_error=file.get_error();file.close()
	if write_error!=OK:return _export_failure(path,"Writing diagnostic report failed.")
	if session.has("teaching_timeline"):
		file=FileAccess.open(path+".jsonl.part",FileAccess.WRITE)
		if file==null:return _export_failure(path,error_string(FileAccess.get_open_error()))
		for event in session.teaching_timeline:file.store_string(JSON.stringify(event)+"\n")
		file.flush();write_error=file.get_error();file.close()
		if write_error!=OK:return _export_failure(path,"Writing diagnostic timeline failed.")
	var published: Array=[]
	for suffix in suffixes:
		var rename_error:=DirAccess.rename_absolute(path+suffix+".part",path+suffix)
		if rename_error!=OK:return _export_failure(path,"Could not publish the closed report: "+error_string(rename_error),published)
		published.append(suffix)
	return {"ok":true,"path":path,"timeline_path":path+".jsonl" if session.has("teaching_timeline") else "","timeline_complete":session.get("timeline_complete",false)}
