extends Node
## Host-authorized, bounded study requests. Never exposes the host API key.
signal reply(text: String)
signal transcript(text: String)
signal availability_changed(enabled: bool)
signal progress(text: String)
const Context=preload("res://scripts/campus/study/study_context.gd")
var scan_all:=true
var local_snapshot: Dictionary={}
var batches: Dictionary={}
var batch_sequence:=0
const WAV=preload("res://scripts/campus/academics/teacher_ai.gd")
var game: Node
var workspace: WeakRef
var available:=false
var opt_in:=false
var active_request:=0
var sequence:=0
var epoch:=0
var pending: Dictionary={}
var last_request: Dictionary={}
var recent: Array[String]=[]
var recording:=PackedByteArray()
var recording_held:=false
var playback: AudioStreamPlayer
var clock:=0.0
var announced: Dictionary={}

func build(owner: Node) -> void:
	game=owner
	playback=AudioStreamPlayer.new();add_child(playback)
	game.session.leaving.connect(close)
	game.session.restarted.connect(close)
	game.session.roster_changed.connect(_prune_requests)

func local_open() -> bool:
	return workspace!=null and is_instance_valid(workspace.get_ref()) and workspace.get_ref().opened

func open(desk: Control) -> void:
	workspace=weakref(desk);opt_in=false;recent.clear()
	if multiplayer.is_server():_set_available(game.host_openai.ready_for_class())
	elif game.session.online:_request_availability.rpc_id(1)

func close() -> void:
	_cancel_local_request()
	epoch+=1
	workspace=null;opt_in=false;active_request=0
	recording.clear();recording_held=false;recent.clear()
	if is_instance_valid(playback):playback.stop()

func set_opt_in(on: bool) -> void:
	opt_in=on and available and local_open()
	if not opt_in:
		_cancel_local_request()
		epoch+=1;active_request=0;recording.clear();recording_held=false;recent.clear();playback.stop()

func remember_message(message: String) -> void:
	if not opt_in:return
	recent.append(message.left(100))
	while recent.size()>12:recent.pop_front()

func _set_available(on: bool) -> void:
	if available==on:return
	available=on
	if not available:set_opt_in(false)
	availability_changed.emit(on)

func _process(delta: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.session):return
	clock+=delta
	if clock>=1.0:
		clock=0.0
		if multiplayer.is_server():
			var on: bool=game.host_openai.ready_for_class()
			_set_available(on)
			for peer in game.session.roster:
				if int(peer)!=1 and game.session.peer_connected_now(int(peer)) and announced.get(peer)!=on:
					announced[peer]=on
					_availability.rpc_id(int(peer),on)
func can_record() -> bool:
	return local_open() and opt_in and available and active_request == 0 and not playback.playing

func begin_recording() -> void:
	if recording_held or not can_record():
		return
	recording.clear()
	recording_held = true
	progress.emit("Listening…")

func finish_recording(submit: bool) -> void:
	if not recording_held:
		return
	recording_held = false
	var pcm := recording
	recording = PackedByteArray()
	if submit and can_record() and pcm.size() >= 3200:
		ask("",WAV.wav_16k(pcm))
	else:
		progress.emit("")

func accept_local_pcm(packet: PackedByteArray) -> void:
	if recording_held and can_record() and recording.size() + packet.size() <= 320000:
		recording.append_array(packet)

func ask(question: String,wav: PackedByteArray=PackedByteArray()) -> void:
	if not local_open() or not opt_in or not available:return
	if active_request!=0:reply.emit("The tutor is still answering.");return
	if question.strip_edges().is_empty() and wav.is_empty():return
	var desk: Control=workspace.get_ref()
	var snapshot: Dictionary=desk.assistant_context(question)
	sequence+=1;active_request=sequence
	local_snapshot=snapshot
	progress.emit("Preparing study context…" if wav.is_empty() else "Transcribing…")
	var data: Dictionary={"id":sequence,"question":question.left(500),"context":str(snapshot.context).left(24000),"manifest":snapshot.manifest,"scan_all":scan_all,"focused_id":str(snapshot.get("focused_id","")),"history":recent.duplicate(),"wav":wav}
	if multiplayer.is_server():_accept(multiplayer.get_unique_id(),data)
	elif game.session.online:_request.rpc_id(1,data)
	else:active_request=0;local_snapshot.clear();progress.emit("");reply.emit("The host AI is unavailable.")

@rpc("any_peer","call_remote","reliable",6)
func _request_availability() -> void:
	if multiplayer.is_server():_availability.rpc_id(multiplayer.get_remote_sender_id(),game.host_openai.ready_for_class())

@rpc("authority","call_remote","reliable",6)
func _availability(on: bool) -> void:
	_set_available(on)

func _allowed(peer: int) -> bool:
	if not multiplayer.is_server() or not game.session.roster.has(peer) or not game.host_openai.ready_for_class():return false
	if not is_instance_valid(game.campus):return false
	var position: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
	return position.is_finite() and game.campus.registry.locate(position)=="study"

@rpc("any_peer","call_remote","reliable",6)
func _request(data: Dictionary) -> void:
	if multiplayer.is_server():_accept(multiplayer.get_remote_sender_id(),data)

func _accept(peer: int,data: Dictionary) -> void:
	var id:=int(data.get("id",0))
	if id<=0 or not _allowed(peer) or pending.has(peer) or var_to_bytes(data).size()>700000:
		_send(peer,id,"Study AI unavailable.",{});return
	var now:=Time.get_ticks_msec()
	if now-int(last_request.get(peer,-10000))<1500:_send(peer,id,"Please wait before asking again.",{});return
	var question:=str(data.get("question","")).left(500)
	var context:=str(data.get("context","")).left(24000)
	var manifest: Variant=data.get("manifest",[])
	var wav: Variant=data.get("wav",PackedByteArray())
	var history: Variant=data.get("history",[])
	if not Context.valid_manifest(manifest) or not wav is PackedByteArray or wav.size()>320044 or not history is Array or not data.get("scan_all",true) is bool:
		_send(peer,id,"Invalid study context.",{});return
	last_request[peer]=now;pending[peer]=id
	_answer(peer,id,question,context,manifest,bool(data.get("scan_all",true)),wav,JSON.stringify(history).left(1600),str(data.get("focused_id","")).left(32))

func _active(peer: int,id: int) -> bool:
	return pending.get(peer)!=null and int(pending[peer])==id and _allowed(peer)

func _answer(peer: int,id: int,question: String,context: String,manifest: Array,all_pages: bool,wav: PackedByteArray,history: String,focused_id: String) -> void:
	var client: Node=game.host_openai
	var guard:=func():return _active(peer,id)
	if not wav.is_empty():
		if not client.stt_enabled:_finish(peer,id,"Speech recognition is disabled.",{});return
		var transcription: Dictionary=await client.transcribe_wav(wav)
		if not transcription.get("ok",false):_finish(peer,id,str(transcription.get("error","Speech not recognized.")),{});return
		question=str(transcription.get("text","")).strip_edges().left(500)
	if not guard.call():_finish(peer,id,"Study session ended.",{});return
	if question.strip_edges().is_empty():_finish(peer,id,"No question received.",{});return
	if not wav.is_empty():
		_send_transcript(peer,id,question)
	_send_progress(peer,id,"Study AI is typing…")
	var refs:=Context.plan(manifest,question,all_pages,focused_id)
	var fallback_refs := Context.next_target_page(manifest,question,refs,all_pages)
	if not Context.page_numbers(question).is_empty() and refs.is_empty():_finish(peer,id,"The requested page is not in an open document.",{});return
	var names: Dictionary={}
	for item in manifest:names[item.id]=item.name
	var base: String="Question: "+question+"\nRecent opted-in player messages: "+history+"\nDesk objects: "+context+"\nOpen page inventory: "+JSON.stringify(manifest)
	var evidence: Array[String]=[]
	var missing: Array[String]=[]
	var examined:=0
	var response: Dictionary={}
	var count:=refs.size()
	var page_check := ""
	if not fallback_refs.is_empty():
		page_check = "\nIf and only if the requested question is absent from this page, reply with exactly [[NEXT_PAGE]]. Otherwise, answer it now."
	var use_evidence:=count>Context.BATCH or base.length()+count*Context.MAX_TEXT+2048>64000
	if count==0:
		response=await client.respond_study_context(base,[],2048,guard)
	else:
		for offset in range(0,count,Context.BATCH):
			if not guard.call():_finish(peer,id,"Study session ended.",{});return
			_send_progress(peer,id,"Reading pages %d–%d of %d…"%[offset+1,mini(offset+Context.BATCH,count),count])
			var requested: Array=refs.slice(offset,offset+Context.BATCH)
			var rows: Array=await _fetch_pages(peer,id,requested)
			if not guard.call():_finish(peer,id,"Study session ended.",{});return
			if rows.is_empty():
				for ref in requested:missing.append(str(names.get(ref.id,"Document"))+" page "+str(ref.page))
				continue
			var parts: Array=[]
			var images: Array=[]
			for row in rows:
				var label:=str(names.get(row.id,"Document"))+" page "+str(row.page)
				if row.missing:missing.append(label)
				else:examined+=1
				var entry: Dictionary={"source":label,"text":row.text,"missing":row.missing}
				if not row.image.is_empty():images.append(row.image);entry.image_number=images.size()
				parts.append(entry)
			var material:=JSON.stringify(parts)
			var prompt: String="Question: "+question+"\nSources (image numbers refer to separately supplied full-page images in order): "+material
			if not use_evidence and base.length()+material.length()+2048<=64000:
				_send_progress(peer,id,"Study AI is typing…")
				response=await client.respond_study_context(base+"\n"+material+"\nAnswer the question using these sources, including their page labels."+page_check,images,2048,guard)
				if not response.get("ok",false):_finish(peer,id,str(response.get("error","Study page analysis failed.")),{});return
			else:
				use_evidence=true
				var notes: Dictionary=await client.respond_study_context(prompt+"\nExtract question-relevant evidence with exact page references, figures, equations and quotes as appropriate. State if no relevant evidence. Do not answer from unstated facts. Keep it compact.",images,1200,guard)
				if not notes.get("ok",false):
					_finish(peer,id,"Document reading stopped after %d of %d pages: %s"%[offset,count,str(notes.get("error","Study page analysis failed."))],{});return
				evidence.append(str(notes.get("text","")))
		if examined==0:_finish(peer,id,"None of the requested pages could be read. Reopen the source document and try again.",{});return
		if use_evidence:
			# Reduce large source sets hierarchically. No raw page is silently
			# skipped because of a prompt length or image-count limit.
			while "\n".join(evidence).length()>24000:
				var reduced: Array[String]=[]
				for offset in range(0,evidence.size(),6):
					if not guard.call():_finish(peer,id,"Study session ended.",{});return
					var combined: String="\n".join(evidence.slice(offset,offset+6))
					var reduction: Dictionary=await client.respond_study_context("Question: "+question+"\nCondense the following evidence, retaining page references, relevant values and disagreements:\n"+combined,[],1400,guard)
					if not reduction.get("ok",false):_finish(peer,id,str(reduction.get("error","Could not combine document evidence.")),{});return
					reduced.append(str(reduction.get("text","")))
				if reduced.size()>=evidence.size():_finish(peer,id,"Document evidence exceeds the final response budget; ask about a narrower page range.",{});return
				evidence=reduced
			if not guard.call():_finish(peer,id,"Study session ended.",{});return
			_send_progress(peer,id,"Combining evidence from %d of %d pages…"%[examined,count])
			_send_progress(peer,id,"Study AI is typing…")
			response=await client.respond_study_context(base+"\nPage evidence:\n"+"\n".join(evidence)+"\nUnavailable sources: "+", ".join(missing).left(3000)+"\nAnswer the question and cite the relevant pages. Do not invent unavailable information.",[],2048,guard)
	if not fallback_refs.is_empty() and str(response.get("text","")).strip_edges() == "[[NEXT_PAGE]]":
		_send_progress(peer,id,"Checking the next page…")
		var extra := await _fetch_pages(peer,id,fallback_refs)
		if not guard.call():_finish(peer,id,"Study session ended.",{});return
		var next_ref: Dictionary = fallback_refs[0]
		if not extra.is_empty() and not extra[0].missing:
			var row: Dictionary = extra[0]
			var label := str(names.get(next_ref.id,"Document"))+" page "+str(next_ref.page)
			_send_progress(peer,id,"Study AI is typing…")
			response = await client.respond_study_context(base+"\nThe first checked page did not contain this question. Next source: "+label+"\n"+row.text+"\nIf this page also lacks the question, ask for its page number.",[] if row.image.is_empty() else [row.image],2048,guard)
		else:
			response = {"ok":true,"text":"I couldn't find the question on the first checked page, and couldn't read the next one. What page is it on?"}
	if not guard.call():_finish(peer,id,"Study session ended.",{});return
	if not response.get("ok",false):_finish(peer,id,str(response.get("error","No response.")),{});return
	var answer:=str(response.get("text","")).strip_edges().left(5600)
	if not missing.is_empty():answer+="\nRead %d/%d requested pages; some sources were unavailable."%[examined,count]
	var audio: Dictionary={}
	if not guard.call():_finish(peer,id,"Study session ended.",{});return
	if client.tts_enabled and not answer.is_empty():
		var speech: Dictionary=await client.speak(answer.left(1600),{},"alloy",{"_valid":guard})
		if speech.get("ok",false) and speech.get("stream") is AudioStreamWAV:
			var stream: AudioStreamWAV=speech.stream
			if stream.data.size()<=2000000:audio={"pcm":stream.data,"rate":stream.mix_rate,"stereo":stream.stereo,"format":stream.format}
	_finish(peer,id,answer,audio)

func _fetch_pages(peer: int,id: int,refs: Array) -> Array:
	if not _active(peer,id):return []
	batch_sequence+=1
	var token:=batch_sequence
	batches[peer]={"id":id,"token":token,"expected":refs,"rows":null}
	if peer==multiplayer.get_unique_id():_page_request(id,token,refs)
	elif game.session.peer_connected_now(peer):_page_request.rpc_id(peer,id,token,refs)
	var until:=Time.get_ticks_msec()+20000
	while _active(peer,id) and batches.get(peer,{}).get("token",-1)==token and batches[peer].rows==null and Time.get_ticks_msec()<until:
		await get_tree().create_timer(.05).timeout
	if batches.get(peer,{}).get("token",-1)!=token:return []
	var rows: Variant=batches[peer].rows
	batches.erase(peer)
	return rows if rows is Array else []

@rpc("authority","call_remote","reliable",6)
func _page_request(id: int,token: int,refs: Array) -> void:
	if not local_open() or not opt_in or id!=active_request or not Context.valid_refs(refs,local_snapshot.get("manifest",[])):return
	var rows: Array=[]
	for ref in refs:
		if not local_open() or not opt_in or id!=active_request:return
		rows.append(Context.read_page(local_snapshot.sources.get(ref.id,{}),ref,str(local_snapshot.identity)))
		# Give the render/input thread a turn between full-size page decodes.
		await get_tree().process_frame
	if not local_open() or not opt_in or id!=active_request:return
	if multiplayer.is_server():_accept_pages(multiplayer.get_unique_id(),id,token,rows)
	elif game.session.online:_page_reply.rpc_id(1,id,token,rows)

@rpc("any_peer","call_remote","reliable",6)
func _page_reply(id: int,token: int,rows: Array) -> void:
	if multiplayer.is_server():_accept_pages(multiplayer.get_remote_sender_id(),id,token,rows)

func _accept_pages(peer: int,id: int,token: int,rows: Array) -> void:
	var state: Dictionary=batches.get(peer,{})
	if not _active(peer,id) or state.get("id")!=id or state.get("token")!=token or state.get("rows")!=null:return
	if var_to_bytes(rows).size()>900000 or not Context.valid_batch(rows,state.expected):return
	state.rows=rows

func _send_transcript(peer: int,id: int,text: String) -> void:
	if peer == multiplayer.get_unique_id():
		_receive_transcript(id,text)
	elif game.session.online and game.session.peer_connected_now(peer):
		_receive_transcript.rpc_id(peer,id,text)

@rpc("authority","call_remote","reliable",6)
func _receive_transcript(id: int,text: String) -> void:
	if id == active_request and opt_in and local_open():
		transcript.emit(text.left(500))

func _send_progress(peer: int,id: int,value: String) -> void:
	if peer==multiplayer.get_unique_id():_receive_progress(id,value)
	elif game.session.online and game.session.peer_connected_now(peer):_receive_progress.rpc_id(peer,id,value)

@rpc("authority","call_remote","reliable",6)
func _receive_progress(id: int,value: String) -> void:
	if id==active_request and opt_in and local_open():progress.emit(value.left(160))

func _finish(peer: int,id: int,text: String,audio: Dictionary) -> void:
	if pending.get(peer)!=id:return
	pending.erase(peer)
	batches.erase(peer)
	_send(peer,id,text,audio)

func _send(peer: int,id: int,text: String,audio: Dictionary) -> void:
	if peer==multiplayer.get_unique_id():_receive(id,text,audio)
	elif game.session.online and game.session.peer_connected_now(peer):_receive.rpc_id(peer,id,text,audio)

@rpc("authority","call_remote","reliable",6)
func _receive(id: int,text: String,audio: Dictionary) -> void:
	if id!=active_request:return
	active_request=0
	local_snapshot.clear();progress.emit("")
	if not local_open() or not opt_in:return
	reply.emit(text)
	if not audio.is_empty() and audio.get("pcm") is PackedByteArray and audio.pcm.size()<=2000000 and int(audio.get("rate",0)) in range(8000,48001):
		var stream:=AudioStreamWAV.new()
		stream.format=int(audio.format);stream.mix_rate=int(audio.rate);stream.stereo=bool(audio.stereo);stream.data=audio.pcm
		playback.stream=stream;playback.play()

func cancel_request() -> void:
	_cancel_local_request()
	reply.emit("Study request cancelled.")

func _cancel_local_request() -> void:
	if active_request!=0:
		if multiplayer.is_server():
			pending.erase(multiplayer.get_unique_id());batches.erase(multiplayer.get_unique_id())
		elif game.session.online:_cancel_request.rpc_id(1,active_request)
	active_request=0;local_snapshot.clear();progress.emit("")

@rpc("any_peer","call_remote","reliable",6)
func _cancel_request(id: int) -> void:
	if not multiplayer.is_server():return
	var peer:=multiplayer.get_remote_sender_id()
	if pending.get(peer)==id:pending.erase(peer);batches.erase(peer)

func _prune_requests() -> void:
	if not multiplayer.is_server():return
	for peer in pending.keys():
		if not game.session.roster.has(peer):pending.erase(peer);batches.erase(peer);last_request.erase(peer);announced.erase(peer)
