extends Node
## Host-owned AI requests. Browser pages and clients never receive the API key.
signal reply_received(request_id: int,result: Dictionary)
const Policy=preload("res://scripts/campus/ai/browser_assistant_policy.gd")
const Chats=preload("res://scripts/campus/ai/assistant_chat_store.gd")
const Downloads=preload("res://scripts/campus/computers/browser_download.gd")
signal history_changed
signal history_notice(message: String)
var volatile_chats: Dictionary={}
var pending_usb_chats: Dictionary={}
var usb_chat_timer: Timer
var seen_usb_state:=""
const MAX_PHOTO_BYTES:=262144
var game: Node
var busy: Dictionary={}
var last_request: Dictionary={}

func build(owner: Node) -> void:
	game=owner
	game.session.leaving.connect(_clear)
	game.session.restarted.connect(_clear)
	usb_chat_timer=Timer.new();usb_chat_timer.one_shot=true
	add_child(usb_chat_timer);usb_chat_timer.timeout.connect(_flush_usb_chats)
	_connect_chat_storage.call_deferred()

func _clear() -> void:
	busy.clear();last_request.clear()
	volatile_chats.clear();pending_usb_chats.clear();seen_usb_state=""
	if is_instance_valid(usb_chat_timer):usb_chat_timer.stop()

# Chat storage runs on the owning client, never in a host-wide profile.
func _connect_chat_storage() -> void:
	if is_instance_valid(game.computers) and game.computers.has_signal("desktop_changed"):
		game.computers.desktop_changed.connect(_on_chat_computer)
		game.computers.power_changed.connect(_on_chat_power)

func _owner() -> String:
	var school: Variant=game.get("school")
	if not is_instance_valid(school):return ""
	var owner: String=str(school.local_identity)
	return owner if Chats.valid_id(owner,48) else ""

func _phones(owner: String) -> Array[String]:
	var result: Array[String]=[]
	if owner.is_empty() or not is_instance_valid(game.get("electronics")):return result
	var dorm: Dictionary=game.electronics.profile.data.get("dorm",{})
	if str(dorm.get("owner",""))!=owner:return result
	for id in dorm.get("smartphones",{}):
		if id is String and Chats.valid_id(id,32):result.append(id)
	return result

func _usb_snapshot() -> Dictionary:
	if not is_instance_valid(game.get("computers")):return {}
	var snapshot: Variant=game.computers.get("local_snapshot")
	if not snapshot is Dictionary or not snapshot.has("usb_storage") or str(snapshot.get("app_volume","")).is_empty():return {}
	return snapshot

func _context(kind: String,id: String,lease: String) -> Dictionary:
	var owner:=_owner()
	if owner.is_empty():return {}
	var phones:=_phones(owner)
	if kind=="phone":
		if id not in phones or lease!=id:return {}
	elif kind=="computer":
		var snapshot: Variant=game.computers.get("local_snapshot")
		if not snapshot is Dictionary or str(snapshot.get("station",""))!=id or str(snapshot.get("lease",""))!=lease:return {}
	else:return {}
	var usb:=_usb_snapshot()
	var volume:=str(usb.get("app_volume",""))
	var key:=owner+":"+id+":"+str(game.computers.local_snapshot.get("power_cycle",-1)) if kind=="computer" else owner+":"+id
	return {"owner":owner,"phones":phones,"usb":usb,"volume":volume,"key":key}

func _combined(context: Dictionary) -> Dictionary:
	var owner: String=context.owner
	var state:=Chats.empty(owner)
	for phone: String in context.phones:
		var loaded:=Chats.read_phone(owner,phone)
		if not loaded.is_empty():
			state=Chats.merge(state,loaded,owner)
			if state.is_empty():return {}
	if not context.usb.is_empty():
		state=Chats.merge(state,context.usb.get("usb_chats",{}),owner)
		if state.is_empty():return {}
		var pending: Dictionary=pending_usb_chats.get(context.volume,{})
		if pending.get("owner","")==owner:
			state=Chats.merge(state,pending.state,owner)
	elif context.phones.is_empty():
		state=Chats.merge(state,volatile_chats.get(context.key,{}),owner)
	return state

func chat_history(kind: String,id: String,lease: String) -> Dictionary:
	var context:=_context(kind,id,lease)
	if context.is_empty():return {}
	return _combined(context)

func save_chat_history(kind: String,id: String,lease: String,state: Dictionary) -> bool:
	var context:=_context(kind,id,lease)
	if context.is_empty():return false
	var safe:=Chats.clean(state,context.owner)
	if safe.is_empty():return false
	var previous:=_combined(context)
	if previous.is_empty():return false
	var merged:=Chats.merge(previous,safe,context.owner)
	if merged.is_empty():return false
	var saved:=_save_phone_copies(context.owner,context.phones,merged)
	if context.usb.is_empty() and context.phones.is_empty():
		volatile_chats[context.key]=merged
	elif not context.usb.is_empty():
		_queue_usb(context.owner,context.usb,merged)
		# Persist offline USB changes immediately; no network acknowledgement is needed.
		if not game.session.online:flush_chat_history()
	if not saved:history_notice.emit("A phone copy could not be saved. Check the phone storage.")
	history_changed.emit()
	return saved or not context.usb.is_empty()

func _save_phone_copies(owner: String,phones: Array[String],state: Dictionary) -> bool:
	var ok:=true
	for phone in phones:
		if Chats.read_phone(owner,phone)!=state and not Chats.save_phone(owner,phone,state):ok=false
	return ok

func _queue_usb(owner: String,snapshot: Dictionary,state: Dictionary) -> void:
	var volume:=str(snapshot.get("app_volume",""))
	if volume.is_empty():return
	if Chats.merge(snapshot.get("usb_chats",{}),state,owner)==snapshot.get("usb_chats",{}):
		pending_usb_chats.erase(volume);return
	var pending: Dictionary=pending_usb_chats.get(volume,{})
	if pending.get("state",{})!=state or pending.get("owner","")!=owner:pending_usb_chats[volume]={"owner":owner,"state":state,"attempts":0}
	elif int(pending.get("attempts",0))>=3:pending.attempts=0
	if usb_chat_timer.is_stopped():usb_chat_timer.start(.1)

func _on_chat_power(power: Dictionary) -> void:
	for key in volatile_chats.keys():
		var parts:=str(key).split(":")
		if power.is_empty() or (parts.size()>=3 and power.has(parts[1]) and not power[parts[1]]):volatile_chats.erase(key)

func _on_chat_computer(snapshot: Dictionary) -> void:
	if not snapshot.has("usb_storage"):
		seen_usb_state="";return
	var signature:=str(snapshot.get("app_volume",""))+":"+JSON.stringify(snapshot.get("usb_chats",{})).sha256_text()
	if signature==seen_usb_state:return
	seen_usb_state=signature
	_sync_current_usb.call_deferred()

func _sync_current_usb() -> void:
	var snapshot:=_usb_snapshot()
	var owner:=_owner()
	if snapshot.is_empty() or owner.is_empty():return
	var context:=_context("computer",str(snapshot.station),str(snapshot.lease))
	if context.is_empty():return
	var state:=_combined(context)
	if state.is_empty():
		history_notice.emit("Chat archives could not be combined within the storage quota.");return
	if state.chats.is_empty():return
	if not _save_phone_copies(owner,context.phones,state):history_notice.emit("A phone copy could not be saved.")
	_queue_usb(owner,snapshot,state)
	history_changed.emit()

func flush_chat_history() -> void:
	if is_instance_valid(usb_chat_timer):
		usb_chat_timer.stop()
		_flush_usb_chats()

func _flush_usb_chats() -> void:
	var snapshot:=_usb_snapshot()
	if snapshot.is_empty():return
	var volume:=str(snapshot.get("app_volume",""))
	var pending: Dictionary=pending_usb_chats.get(volume,{})
	if pending.is_empty() or pending.owner!=_owner():return
	if Chats.merge(snapshot.get("usb_chats",{}),pending.state,pending.owner)==snapshot.get("usb_chats",{}):
		pending_usb_chats.erase(volume);return
	if int(pending.attempts)>=3:
		history_notice.emit("USB chat history has not been saved. Reopen the USB desktop to retry.");return
	if Time.get_ticks_msec()-int(pending.get("last_attempt",-10000))<3000:
		usb_chat_timer.start(3.0);return
	pending.attempts+=1
	pending.last_attempt=Time.get_ticks_msec()
	game.computers.request({"op":"save_chats","lease":snapshot.lease,"revision":snapshot.revision,"chats":pending.state})
	if pending_usb_chats.has(volume):usb_chat_timer.start(4.0)

func ask(payload: Dictionary) -> void:
	if multiplayer.is_server():_accept(multiplayer.get_unique_id(),payload)
	elif game.session.online:_request.rpc_id(1,payload)

@rpc("any_peer","call_remote","reliable",6)
func _request(payload: Dictionary) -> void:
	if multiplayer.is_server():_accept(multiplayer.get_remote_sender_id(),payload)

func _accept(peer: int,payload: Dictionary) -> void:
	if not multiplayer.is_server() or not game.session.roster.has(peer) or payload.size()>10 or var_to_bytes(payload).size()>512*1024:return
	var request_id:=int(payload.get("request_id",0))
	var kind:=str(payload.get("kind",""))
	var device_id:=str(payload.get("device_id",""))
	var lease:=str(payload.get("lease",""))
	if request_id<=0 or not _device_allowed(peer,kind,device_id,lease):return
	if busy.has(peer):_send(peer,request_id,{"error":"The assistant is still responding to another chat."});return
	var now:=Time.get_ticks_msec()
	if now-int(last_request.get(peer,-10000))<1000:_send(peer,request_id,{"error":"Wait a moment before sending another message."});return
	last_request[peer]=now
	var question:=str(payload.get("question","")).strip_edges()
	var wav: Variant=payload.get("wav",PackedByteArray())
	var raw_page: Variant=payload.get("page",{})
	if not wav is PackedByteArray or wav.size()>192044 or (question.is_empty() and wav.is_empty()) or question.length()>Policy.MAX_QUESTION or not raw_page is Dictionary:_send(peer,request_id,{"error":"Enter a shorter question or record speech."});return
	var view: Dictionary=Policy.page(raw_page) if not raw_page.is_empty() else {"url":"","title":"","text":"","targets":[]}
	if view.is_empty():_send(peer,request_id,{"error":"This page cannot be shared with the assistant."});return
	var history:=Policy.history(payload.get("history",[]))
	var attachment: Variant=payload.get("attachment",{})
	if not attachment is Dictionary:_send(peer,request_id,{"error":"Invalid attachment."});return
	var file_text: String=""
	var photo:=PackedByteArray()
	if not attachment.is_empty():
		if kind=="computer" and attachment.get("kind","") in ["virtual_file","virtual_files"]:
			var paths: Variant=attachment.get("names",[]) if attachment.get("kind")=="virtual_files" else [str(attachment.get("name",""))]
			if not paths is Array or paths.is_empty() or paths.size()>4:_send(peer,request_id,{"error":"Choose up to four virtual files."});return
			var session: Dictionary=game.computers.sessions.get(peer,{})
			var files: Dictionary=game.computers.workspaces.get(peer,{}).get("files",{})
			for path in paths:
				if not path is String or not Downloads.is_text(path.get_extension()) or not Chats.Export.allowed(path) or session.is_empty():_send(peer,request_id,{"error":"Choose an available text or code file."});return
				var document: String=""
				if files.has(path):document=str(files[path].get("text",""))
				elif session.get("public_device",false):
					var entry: Dictionary=game.computers.stations[device_id].power.drive.entries.get(path,{})
					if entry.get("type","")!="file" or entry.data.size()>32768 or not Downloads.valid(entry.data,path.get_extension()):_send(peer,request_id,{"error":"That virtual file is unavailable or is too large."});return
					document=entry.data.get_string_from_utf8()
				else:_send(peer,request_id,{"error":"That virtual file is unavailable."});return
				file_text+="\n--- "+path+" ---\n"+document.left(4000)
				if file_text.length()>8000:_send(peer,request_id,{"error":"Attachments exceed the 8,000 character context limit. Choose fewer or smaller files."});return
		elif kind=="phone" and attachment.get("kind","")=="photo":
			var supplied: Variant=payload.get("photo",PackedByteArray())
			if not supplied is PackedByteArray or supplied.size()<4 or supplied.size()>MAX_PHOTO_BYTES or supplied[0]!=255 or supplied[1]!=216:_send(peer,request_id,{"error":"Choose a smaller phone photo."});return
			photo=supplied
		else:_send(peer,request_id,{"error":"This device cannot attach that item."});return
	busy[peer]=request_id
	_answer(peer,request_id,kind,device_id,lease,question,view,file_text,photo,wav,history)

func _device_allowed(peer: int,kind: String,device_id: String,lease: String) -> bool:
	if kind=="computer":
		var session: Dictionary=game.computers.sessions.get(peer,{})
		if session.is_empty() or str(session.get("station",""))!=device_id or str(session.get("lease",""))!=lease:return false
		var station: Dictionary=game.computers.stations.get(device_id,{})
		return not station.is_empty() and game.computers._private_allowed(peer,station) and game.computers._has_access(peer,station)
	if kind=="phone" and lease==device_id:
		var identity: String=game.dorm_interactions.authenticated_identity(peer)
		return not identity.is_empty() and game.smartphones._valid_classroom_phone(peer,device_id,identity)
	return false

func _answer(peer: int,request_id: int,kind: String,device_id: String,lease: String,question: String,view: Dictionary,file_text: String,photo: PackedByteArray,wav: PackedByteArray,history: Array) -> void:
	var output: Dictionary={"error":"The host AI connection is unavailable."}
	var client: Node=game.host_openai
	if is_instance_valid(client) and client.enabled and client.configured():
		if not wav.is_empty():
			var transcript: Dictionary=await client.transcribe_wav(wav)
			if not transcript.get("ok",false):
				if busy.get(peer)==request_id:
					busy.erase(peer)
					_send(peer,request_id,{"error":str(transcript.get("error","Speech was not recognized."))})
				return
			question=str(transcript.get("text",""))
		if busy.get(peer)!=request_id or not _device_allowed(peer,kind,device_id,lease):
			if busy.get(peer)==request_id:busy.erase(peer)
			return
		var check: Dictionary=await client.moderate(question)
		if check.get("flagged",false):output={"error":"That question cannot be sent to the assistant."}
		elif not check.get("ok",false):output={"error":str(check.get("error","Moderation is unavailable."))}
		else:
			if busy.get(peer)!=request_id or not _device_allowed(peer,kind,device_id,lease):
				if busy.get(peer)==request_id:busy.erase(peer)
				return
			var prompt:=Policy.prompt(question,view,file_text,history)
			var result: Dictionary
			if client.has_method("respond_browser_chat"):result=await client.respond_browser_chat(prompt,photo)
			elif not photo.is_empty():result=await client.respond_with_image(prompt,photo)
			else:result=await client.respond(prompt)
			if not result.get("ok",false):output={"error":str(result.get("error","The assistant could not answer."))}
			else:
				var parsed: Dictionary=Policy.result(str(result.get("text","")),view.targets)
				var answer:=str(parsed.get("answer",""))
				var moderation_text:=answer
				for artifact: Dictionary in parsed.get("files",[]):moderation_text+="\n"+str(artifact.text)
				var safe_output:=not moderation_text.strip_edges().is_empty()
				for offset in range(0,moderation_text.length(),8000):
					if busy.get(peer)!=request_id:return
					var outgoing: Dictionary=await client.moderate(moderation_text.substr(offset,8000))
					if not outgoing.get("ok",false) or outgoing.get("flagged",false):safe_output=false;break
				if safe_output:output={"answer":answer,"action":parsed.get("action",{}),"url":view.url,"files":parsed.get("files",[]),"question":question,"attachment_context":file_text}
				else:output={"error":"The assistant response could not be shown."}
	if busy.get(peer)!=request_id:return
	busy.erase(peer)
	if _device_allowed(peer,kind,device_id,lease):_send(peer,request_id,output)

func _send(peer: int,request_id: int,result: Dictionary) -> void:
	if peer==multiplayer.get_unique_id():reply_received.emit(request_id,result)
	elif game.session.online and game.session.peer_connected_now(peer):_receive.rpc_id(peer,request_id,result)

@rpc("authority","call_remote","reliable",6)
func _receive(request_id: int,result: Dictionary) -> void:
	if multiplayer.get_remote_sender_id()==1:reply_received.emit(request_id,result)
