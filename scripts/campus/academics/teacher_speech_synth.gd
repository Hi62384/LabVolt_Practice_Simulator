extends Node
## Bounded host speech scheduler. Provider failures never change vocal identity.
## The legacy process path is isolated behind explicit selection/test adapters.
signal completed(room: String,serial: int,key: String,stream: AudioStreamWAV,status: String)
signal pcm_ready(room: String,serial: int,offset: int,pcm: PackedByteArray)
signal timing_ready(room: String,serial: int,offset: int,chars: int,total: int)
signal segment_completed(room: String,serial: int,key: String,stream: AudioStreamWAV,status: String,index: int,total: int,text: String)
signal chunk_outcome(details: Dictionary)
const Profiles=preload("res://scripts/campus/academics/teacher_voice_profiles.gd")
const PersistentCache=preload("res://scripts/campus/academics/persistent_speech_cache.gd")
const Mixer=preload("res://scripts/campus/voice/audio_voice_mixer.gd")
const Delivery=preload("res://scripts/campus/academics/character_voice_delivery.gd")
const SpeechPlayer=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Transcript=preload("res://scripts/campus/ai/speech_transcript.gd")
const Narration=preload("res://scripts/campus/academics/animation_narration.gd")
const Continuity=preload("res://scripts/campus/academics/speech_continuity.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const Models=preload("res://scripts/campus/ai/openai_models.gd")
const MAX_PREFETCH_ACTIVE:=2
const MAX_PREFETCH_ENTRIES:=12
const PART_LOOKAHEAD:=2
const MAX_PART_CACHE:=32
const MAX_PART_CACHE_BYTES:=32000000
const MAX_JOBS:=6
const MAX_LISTENERS:=32
const TIMEOUT_MS:=30000
var pending: Array[Dictionary]=[]
var active: Dictionary={}
var keys: Dictionary={}
var launch_adapter: Callable
var running_adapter: Callable
var kill_adapter: Callable
var load_adapter: Callable
var profile_adapter: Callable
var model_adapter: Callable
var last_synthesis_ms := 0
const MAX_CLOUD_JOBS:=48
const MAX_CONCURRENT:=3
const MAX_ATTEMPTS:=3
const CLOUD_TIMEOUT_MS:=120000
var provider: Node
var legacy_enabled:=false
var cloud_pending: Array[Dictionary]=[]
var cloud_active: Dictionary={}
var cloud_keys: Dictionary={}
var session_epoch:=0
var request_serial:=0
var last_error:=""
var last_failure: Dictionary={}
var instance_id:=Crypto.new().generate_random_bytes(8).hex_encode()
var prefetch_turns: Dictionary={}
var prefetch_running: Dictionary={}
var prefetch_sequence:=0
var part_cache: Dictionary={}
var part_cache_order: Array[String]=[]
var part_cache_bytes:=0
var prefetch_hits:=0
var part_cache_hits:=0
# Enabled explicitly by the production host. Test/mock providers stay isolated.
var persistent_cache: RefCounted

func enable_persistent_cache(path: String="user://speech_cache_v1") -> void:
	persistent_cache=PersistentCache.new(path)

func clear_persistent_cache() -> void:
	part_cache.clear();part_cache_order.clear();part_cache_bytes=0
	if persistent_cache!=null:persistent_cache.clear()
var recent_chunk_outcomes: Array[Dictionary]=[]

func configure_provider(client: Node,mode: String="openai") -> void:
	if provider!=client or legacy_enabled!=(mode=="legacy_offline"):clear_session()
	provider=client;legacy_enabled=mode=="legacy_offline"

## The standalone workbench owns its synth instance. Reset per-run evidence
## without throwing away reusable, correctly keyed speech audio.
func reset_run_diagnostics() -> void:
	last_synthesis_ms=0
	last_error=""
	last_failure.clear()
	recent_chunk_outcomes.clear()
	prefetch_hits=0
	part_cache_hits=0

func diagnostics() -> Dictionary:
	var jobs: Array=[]
	for job in cloud_active.values():jobs.append({"character_id":job.id,"request_id":job.request_id,"age_ms":Time.get_ticks_msec()-int(job.created),"attempt":job.attempts,"state":"generating","parts_started":job.get("started_parts",{}).size(),"parts_ready":job.get("part_streams",{}).size(),"parts_failed":job.get("part_failures",{}).size(),"lookahead_limit":PART_LOOKAHEAD})
	for job in cloud_pending:jobs.append({"character_id":job.id,"request_id":job.request_id,"age_ms":Time.get_ticks_msec()-int(job.created),"attempt":job.attempts,"state":"queued"})
	return {"provider":"legacy_offline" if legacy_enabled else str(provider.provider_name()) if is_instance_valid(provider) and provider.has_method("provider_name") else "openai","local_worker":provider.diagnostics() if is_instance_valid(provider) and provider.has_method("provider_name") else {},"active":cloud_active.size(),"queued":cloud_pending.size(),"jobs":jobs,"last_error":last_error,"last_failure":last_failure.duplicate(true),"last_synthesis_ms":last_synthesis_ms,"prefetch_active":prefetch_running.size(),"prefetch_turns":prefetch_turns.size(),"prefetch_hits":prefetch_hits,"part_cache_hits":part_cache_hits,"persistent_cache":persistent_cache.diagnostics() if persistent_cache!=null else {},"recent_chunks":recent_chunk_outcomes.duplicate(true)}


# Match the actual provider inputs, not transient job IDs, timestamps or
# local mixer gain. A different voice, mood instruction, model, phrase
# transition, or spoken text never reuses the wrong synthesized performance.
static func part_signature(text: String,delivery: Dictionary) -> String:
	var details:=Delivery.for_text(delivery,text)
	var model:=str(details.get("model",""))
	var family:=Models.verified_family(model)
	var speed: float=1.0 if family in Models.LIVE+Models.REALTIME or family=="gpt-audio-1.5" else float(details.get("speed",1.0))
	return JSON.stringify(["speech-v2",text,details.get("provider","openai"),model,details.get("voice","alloy"),details.get("voice_type","preset"),details.get("character_id",""),details.get("profile_version",0),details.get("instructions",""),details.get("mood",""),details.get("projection","normal"),details.get("local_voice",{}),speed]).sha256_text()

func _cache_part(text: String,delivery: Dictionary,stream: AudioStreamWAV) -> void:
	if not SpeechPlayer.valid_stream(stream) or stream.data.size()>MAX_PART_CACHE_BYTES:return
	var key:=part_signature(text,delivery)
	if persistent_cache!=null:persistent_cache.store(key,stream)
	_remember_part(key,stream)

func _remember_part(key: String,stream: AudioStreamWAV) -> void:
	if part_cache.has(key):
		part_cache_bytes-=part_cache[key].data.size();part_cache_order.erase(key)
	part_cache[key]=stream;part_cache_order.append(key);part_cache_bytes+=stream.data.size()
	while part_cache.size()>MAX_PART_CACHE or part_cache_bytes>MAX_PART_CACHE_BYTES:
		var oldest: String=part_cache_order.pop_front()
		part_cache_bytes-=part_cache[oldest].data.size();part_cache.erase(oldest)

func _lookup_part(signature: String) -> AudioStreamWAV:
	if part_cache.has(signature):
		part_cache_order.erase(signature);part_cache_order.append(signature)
		return part_cache[signature]
	if persistent_cache==null:return null
	var stream: AudioStreamWAV=persistent_cache.lookup(signature)
	if stream!=null:_remember_part(signature,stream)
	return stream

func prefetch_sentence(owner: String,index: int,text: String,delivery: Dictionary,guard: Callable) -> void:
	if not is_inside_tree() or not is_instance_valid(provider) or legacy_enabled or owner.is_empty() or index<0 or index>=Speech.MAX_SEGMENTS or text.is_empty() or text.length()>Speech.MAX_PART_TEXT:return
	if not bool(delivery.get("ok",false)) or not guard.is_valid() or not bool(guard.call()):return
	if provider.has_method("allow_prefetch") and not provider.allow_prefetch(delivery):return
	var signature:=part_signature(text,delivery)
	if _lookup_part(signature)!=null:return
	var entries:=0
	for existing_parts in prefetch_turns.values():entries+=existing_parts.size()
	var parts: Dictionary=prefetch_turns.get_or_add(owner,{})
	if parts.has(index) or entries>=MAX_PREFETCH_ENTRIES:return
	# Identical earlier sentences can populate the exact-performance cache;
	# don't speculate a second billable rendering within the same turn.
	for earlier in parts.values():
		if earlier.signature==signature:return
	prefetch_sequence+=1
	var request_id:="voice-%s-%d-prefetch-%d-part-%d"%[instance_id,session_epoch,prefetch_sequence,index]
	parts[index]={"signature":signature,"text":text,"delivery":Delivery.for_text(delivery,text),"owner":owner,"index":index,"request_id":request_id,"guard":guard,"created":Time.get_ticks_msec(),"epoch":session_epoch,"done":false,"canceled":false}
	_pump_prefetch()

func _prefetch_valid(entry: Dictionary) -> bool:
	if bool(entry.get("canceled",false)) or int(entry.epoch)!=session_epoch or Time.get_ticks_msec()-int(entry.created)>CLOUD_TIMEOUT_MS:return false
	var guard: Callable=entry.guard
	return guard.is_valid() and bool(guard.call())

func _cancel_prefetch_entry(entry: Dictionary) -> void:
	entry.canceled=true
	if prefetch_running.has(entry.request_id) and is_instance_valid(provider) and provider.has_method("cancel_speech_request"):
		provider.cancel_speech_request(str(entry.request_id))

func discard_prefetch(owner: String) -> void:
	var parts: Dictionary=prefetch_turns.get(owner,{})
	prefetch_turns.erase(owner)
	for entry: Dictionary in parts.values():_cancel_prefetch_entry(entry)

func _pump_prefetch() -> void:
	if not is_inside_tree() or not is_instance_valid(provider):return
	for owner in prefetch_turns.keys():
		var parts: Dictionary=prefetch_turns[owner]
		for index in parts.keys():
			var entry: Dictionary=parts[index]
			if not _prefetch_valid(entry):
				_cancel_prefetch_entry(entry);parts.erase(index)
		if parts.is_empty():prefetch_turns.erase(owner)
	for owner in prefetch_turns.keys():
		var parts: Dictionary=prefetch_turns[owner]
		for index in parts.keys():
			if prefetch_running.size()>=MAX_PREFETCH_ACTIVE:return
			var entry: Dictionary=parts[index]
			if entry.done or prefetch_running.has(entry.request_id):continue
			var cached:=_lookup_part(str(entry.signature))
			if cached!=null:
				entry.stream=cached;entry.done=true;continue
			prefetch_running[entry.request_id]=entry
			_render_prefetch(entry)

func _render_prefetch(entry: Dictionary) -> void:
	var details: Dictionary=entry.delivery.duplicate(true)
	details.request_id=entry.request_id;details.correlation_id=entry.owner;details.local_priority=0
	details._valid=_prefetch_valid.bind(entry)
	details._audio_ready=_prefetch_audio_ready.bind(entry)
	var result: Dictionary=await provider.speak(str(entry.text),{},details.get("voice","alloy"),details)
	prefetch_running.erase(entry.request_id)
	if _prefetch_valid(entry):
		if not entry.has("stream"):_prefetch_audio_ready(result,entry)
		entry.result=result;entry.done=true
	if is_inside_tree():_pump_prefetch.call_deferred()

func _prefetch_audio_ready(result: Dictionary,entry: Dictionary) -> void:
	if not is_inside_tree() or not _prefetch_valid(entry) or entry.has("stream"):return
	if bool(result.get("ok",false)) and result.get("stream") is AudioStreamWAV and SpeechPlayer.valid_stream(result.stream):
		_retain_speech_evidence(result)
		entry.stream=result.stream

func _claim_prefetch(job: Dictionary) -> void:
	var owner:=str(job.delivery.get("prefetch_turn",""))
	var parts: Dictionary=prefetch_turns.get(owner,{})
	var words: Array=job.get("parts",[job.text])
	for index in parts.keys():
		var entry: Dictionary=parts[index]
		if int(index)>=words.size():
			_cancel_prefetch_entry(entry);parts.erase(index);continue
		var details: Dictionary=_part_details(job,int(index)) if words.size()>1 else job.delivery
		if entry.signature!=part_signature(str(words[index]),details):
			_cancel_prefetch_entry(entry);parts.erase(index)
	if parts.is_empty():prefetch_turns.erase(owner)

func _take_prefetched(job: Dictionary,index: int,text: String,delivery: Dictionary) -> Dictionary:
	var signature:=part_signature(text,delivery)
	if not job.delivery.get("sentence_mode",false) and not job.delivery.get("whole_prefetch",false):
		if persistent_cache!=null:
			var whole_cached:=_lookup_part(signature)
			if whole_cached!=null:
				part_cache_hits+=1
				return {"ok":true,"stream":whole_cached,"cache_hit":true}
		return {}
	var owner:=str(job.delivery.get("prefetch_turn",""))
	var parts: Dictionary=prefetch_turns.get(owner,{})
	var entry: Dictionary=parts.get(index,{})
	if not entry.is_empty() and entry.signature==signature:
		# Join the already dispatched sentence instead of issuing a duplicate
		# paid request. An early verified waveform is enough; accounting drains.
		_pump_prefetch()
		while is_inside_tree() and cloud_active.has(job.request_id) and _prefetch_valid(entry) and not entry.has("stream") and not entry.done:await get_tree().process_frame
		parts.erase(index)
		if parts.is_empty():prefetch_turns.erase(owner)
		if not is_inside_tree() or not cloud_active.has(job.request_id):return {"ok":false,"canceled":true,"error":"Sentence canceled."}
		if not _prefetch_valid(entry):return {} if job.delivery.get("whole_prefetch",false) else {"ok":false,"canceled":true,"error":"Sentence canceled."}
		if entry.has("stream"):
			prefetch_hits+=1
			return {"ok":true,"stream":entry.stream}
		# A completed failed prefetch counts as the first attempt. Recover it
		# through the same bounded policy as an ordinary chunk.
		return entry.get("result",{"ok":false,"error":"Sentence unavailable.","code":"speech_missing_audio"})
	var cached:=_lookup_part(signature)
	if cached!=null:
		part_cache_hits+=1
		return {"ok":true,"stream":cached,"cache_hit":true}
	return {}

func request(room: String,serial: int,id: String,text: String,key: String,priority:=0,delivery: Dictionary={}) -> String:
	if room.is_empty() or room.length()>160 or serial<1 or serial>2147483647 or id.is_empty() or text.is_empty() or text.length()>SpeechPlayer.MAX_TEXT or key.is_empty() or key.length()>128:return "invalid"
	var presentation: Array[String]=[]
	if delivery.has("presentation_parts"):
		if not Speech.valid_presentation_parts(delivery.presentation_parts,text):return "invalid_presentation_parts"
		presentation.assign(delivery.presentation_parts)
	elif bool(delivery.get("lecture_parts",false)):
		presentation=Speech.presentation_parts(text)
		if presentation.is_empty():return "invalid_presentation_parts"
	if legacy_enabled or profile_adapter.is_valid() or launch_adapter.is_valid():
		# The isolated legacy whole-wave adapter has no verified part receipts.
		if presentation.size()>1:return "unsupported_presentation_parts"
		return _request_legacy(room,serial,id,text,key,priority)
	if not is_instance_valid(provider):return "unavailable"
	if provider.has_method("configured") and not provider.configured():return "unavailable"
	if delivery.has("ok") and not bool(delivery.ok):return "incompatible_voice"
	if cloud_keys.has(key):
		# A caller-provided cache key cannot attach a different cue contract to
		# an in-flight waveform. Faculty includes the partition in its key too.
		for existing: Dictionary in cloud_pending+cloud_active.values():
			if str(existing.key)==key and (not presentation.is_empty() or existing.delivery.has("presentation_parts")) and existing.get("visual_parts",existing.get("parts",[]))!=presentation:return "invalid_presentation_parts"
		discard_prefetch(str(delivery.get("prefetch_turn","")))
		var listeners: Array=cloud_keys[key]
		for listener in listeners:
			if str(listener.room)==room and int(listener.serial)==serial:return "duplicate"
		if listeners.size()>=MAX_LISTENERS:return "busy"
		listeners.append({"room":room,"serial":serial})
		for running: Dictionary in cloud_active.values():
			if str(running.key)!=key:continue
			if running.has("visual_parts"):
				for index in running.get("visual_streams",{}):segment_completed.emit.call_deferred(room,serial,key,running.visual_streams[index],"ok",int(index),running.visual_parts.size(),str(running.visual_parts[index]))
				for index in running.get("visual_failures",{}):segment_completed.emit.call_deferred(room,serial,key,null,str(running.visual_failures[index]),int(index),running.visual_parts.size(),str(running.visual_parts[index]))
			elif running.get("parts",[]).size()>1:
				for index in running.get("part_streams",{}):segment_completed.emit.call_deferred(room,serial,key,running.part_streams[index],"ok",int(index),running.parts.size(),str(running.parts[index]))
				for index in running.get("part_failures",{}):segment_completed.emit.call_deferred(room,serial,key,null,str(running.part_failures[index]),int(index),running.parts.size(),str(running.parts[index]))
		for queued_job in cloud_pending:
			if str(queued_job.key)==key:queued_job.priority=maxi(int(queued_job.priority),priority)
		return "duplicate"
	if cloud_pending.size()+cloud_active.size()>=MAX_CLOUD_JOBS:return "busy"
	request_serial+=1
	var now:=Time.get_ticks_msec()
	var details:=Delivery.for_text(delivery,text)
	var request_id:="voice-%s-%d-%d"%[instance_id,session_epoch,request_serial]
	details.request_id=request_id
	details.local_priority=clampi(priority,0,14)
	details.correlation_id=request_id;details.retry_count=0
	var job:={"room":room,"serial":serial,"id":id,"text":text,"key":key,"priority":clampi(priority,0,14),"delivery":details,"request_id":request_id,
		"created":now,"ready_at":now,"attempts":0,"epoch":session_epoch}
	if not presentation.is_empty():
		# Verify complete sentences independently; a failed sentence must not
		# discard verified preceding narration or bypass transcript validation.
		# Prepared cue boundaries also take precedence for long/supplementary
		# narration; total text length must not choose a different partition.
		job.parts=presentation
		job.delivery.presentation_parts=presentation.duplicate()
		job.delivery.lecture_parts=true
		job.delivery.early_stream=false
		job.delivery.sentence_mode=true
		# A speculative lecture request may become stale while its board is
		# being prepared. Regenerate that part instead of cancelling the line.
		job.delivery.whole_prefetch=true
		if bool(delivery.get("continuous_narration",false)) and presentation.size()>1:
			var pauses: Array=delivery.get("part_pause_ms",[])
			if pauses.is_empty():pauses.resize(presentation.size());pauses.fill(0)
			var groups:=Narration.plan(presentation,pauses,text)
			if groups.is_empty():return "invalid_presentation_parts"
			job.visual_parts=presentation.duplicate()
			job.utterance_groups=groups
			job.parts=groups.map(func(value):return value.text)
			job.visual_byte_sizes={};job.continuous_groups=[]
		_claim_prefetch(job)
	elif text.length()>Speech.MAX_PART_TEXT:
		job.parts=Speech.bounded_parts(text)
		job.delivery.erase("sentence_mode");job.delivery.erase("prefetch_turn");job.delivery.early_stream=false
	elif bool(delivery.get("sentence_mode",false)):
		job.parts=Speech.sentence_parts(text,true)
		_claim_prefetch(job)
	elif bool(delivery.get("whole_prefetch",false)):
		job.delivery.early_stream=false
		_claim_prefetch(job)
	elif bool(delivery.get("segmented",false)):
		job.parts=speech_parts(text)
	cloud_keys[key]=[{"room":room,"serial":serial}]
	cloud_pending.append(job)
	_pump_cloud.call_deferred()
	return "queued"

func _pump_cloud() -> void:
	if not is_inside_tree() or not is_instance_valid(provider):return
	var now:=Time.get_ticks_msec()
	for request_id in cloud_active.keys():
		var running: Dictionary=cloud_active[request_id]
		if now-int(running.get("last_progress",running.created))<CLOUD_TIMEOUT_MS and now-int(running.created)<600000:continue
		cloud_active.erase(request_id)
		_cancel_provider_job(running)
		last_error="Speech generation timed out. The written response is preserved."
		_complete_cloud(running,null,"timeout")
	for index in range(cloud_pending.size()-1,-1,-1):
		if now-int(cloud_pending[index].created)>=CLOUD_TIMEOUT_MS:
			var expired: Dictionary=cloud_pending.pop_at(index);_complete_cloud(expired,null,"expired")
	while cloud_active.size()<MAX_CONCURRENT and not cloud_pending.is_empty():
		var next:=-1
		var best:=-INF
		for index in cloud_pending.size():
			var job: Dictionary=cloud_pending[index]
			if int(job.ready_at)>now:continue
			var same_character:=false
			for running in cloud_active.values():
				if str(running.id)==str(job.id):same_character=true;break
			if same_character:continue
			var score:=float(job.priority)+float(now-int(job.created))/5000.
			if score>best:best=score;next=index
		if next<0:break
		var job: Dictionary=cloud_pending.pop_at(next)
		cloud_active[job.request_id]=job
		_run_cloud(job)

func _run_cloud(job: Dictionary) -> void:
	if job.get("parts",[]).size()>1 or job.has("visual_parts"):
		await _run_segmented(job)
		return
	job.attempts=int(job.attempts)+1
	job.delivery.retry_count=int(job.attempts)-1
	job.delivery.request_id=str(job.request_id)+( "-retry-"+str(job.delivery.retry_count) if int(job.attempts)>1 else "")
	_record_chunk(job,0,job.delivery,"requested")
	var voice: Variant=job.delivery.get("voice","alloy")
	job.delivery._audio_ready=_cloud_audio_ready.bind(job)
	if bool(job.delivery.get("early_stream",false)):
		job.delivery._pcm_ready=_cloud_pcm_ready.bind(job)
		job.delivery._timing_ready=_cloud_timing_ready.bind(job)
	var result: Dictionary=await _take_prefetched(job,0,str(job.text),job.delivery)
	if result.is_empty():result=await provider.speak(str(job.text),{},voice,job.delivery)
	if _can_repair_transcript(job,result,str(job.text)) and not job.get("transcript_retried",false):
		_record_chunk(job,0,job.delivery,"transcript_repair",result)
		job.transcript_retried=true
		job.delivery.request_id=str(job.request_id)+"-transcript-repair"
		job.delivery.retry_count=int(job.attempts)
		job.delivery.early_stream=false
		job.delivery.erase("_pcm_ready");job.delivery.erase("_timing_ready")
		result=await provider.speak(Transcript.spoken_form(str(job.text)),{},voice,job.delivery)
	if not is_inside_tree() or int(job.epoch)!=session_epoch or not cloud_active.has(job.request_id):return
	cloud_active.erase(job.request_id)
	if bool(job.get("delivered",false)):
		_pump_cloud.call_deferred()
		return
	if bool(result.get("ok",false)) and result.get("stream") is AudioStreamWAV and SpeechPlayer.valid_stream(result.stream):
		if job.delivery.get("sentence_mode",false) or persistent_cache!=null:_cache_part(str(job.text),job.delivery,result.stream)
		var stream: AudioStreamWAV=Mixer.normalise(result.stream,job.delivery)
		last_synthesis_ms=Time.get_ticks_msec()-int(job.created)
		_complete_cloud(job,stream,"ok")
	else:
		_record_chunk(job,0,job.delivery,"rejected",result)
		var reason:=str(result.get("error","speech unavailable"))
		var retryable:=_safe_to_retry(result) and not bool(job.get("published_pcm",false))
		if retryable and int(job.attempts)<MAX_ATTEMPTS and Time.get_ticks_msec()-int(job.created)<CLOUD_TIMEOUT_MS and cloud_keys.has(job.key):
			var retry_after:=clampi(int(result.get("retry_after_ms",0)),0,15000)
			_record_chunk(job,0,job.delivery,"retry_scheduled",result)
			job.ready_at=Time.get_ticks_msec()+maxi(retry_after,500*(1<<int(job.attempts)))
			cloud_pending.append(job)
		else:
			_record_chunk(job,0,job.delivery,"caption_fallback",result)
			last_error=reason.left(240)
			_complete_cloud(job,null,_failure_status(result,job.delivery))
	_pump_cloud.call_deferred()

# Expose only bounded error identifiers to peers; provider prose stays in
# the local diagnostic record and is redacted by the debug exporter.
func _failure_status(result: Dictionary,delivery: Dictionary) -> String:
	var code:=str(result.get("code",""))
	if not RegEx.create_from_string("^[a-zA-Z0-9_-]{1,64}$").search(code):
		code="http_"+str(int(result.status)) if int(result.get("status",0))>0 else ("invalid_audio" if result.get("ok",false) else "speech_provider_error")
	last_failure={"code":code,"error":str(result.get("error","Speech audio unavailable.")).left(240),"request_id":str(delivery.get("request_id","")),"model":str(result.get("model",delivery.get("model",""))),"voice":str(delivery.get("voice",""))}
	if result.get("transcript_comparison") is Dictionary:last_failure.transcript_comparison=result.transcript_comparison.duplicate(true)
	return code

func _can_repair_transcript(job: Dictionary,result: Dictionary,original: String) -> bool:
	return result.get("code","")=="speech_transcript_mismatch" and not result.get("canceled",false) and is_inside_tree() and int(job.epoch)==session_epoch and cloud_active.has(job.request_id) and cloud_keys.has(job.key) and not job.get("delivered",false) and not job.get("published_pcm",false) and Time.get_ticks_msec()-int(job.get("last_progress",job.created))<CLOUD_TIMEOUT_MS and Time.get_ticks_msec()-int(job.created)<600000 and (Transcript.spoken_form(original)!=original or bool(job.delivery.get("lecture_parts",false)))

static func _safe_to_retry(result: Dictionary) -> bool:
	# Only classified transient failures are recoverable. Retrying may incur
	# provider usage; callers cap attempts and never repeat published audio.
	# Transcript rejection has its own single, accuracy-preserving repair.
	if bool(result.get("canceled",false)) or result.get("ok",false):return false
	return int(result.get("status",0)) in [429,502,503,504] or str(result.get("code","")) in ["429","rate_limit_exceeded","queue_full","server_error","service_unavailable","speech_connection_timeout","speech_transport_closed","speech_transport_connect","speech_generation_timeout","speech_request_timeout","kokoro_worker_exited","kokoro_queue_full","kokoro_restart_cooldown","kokoro_timeout"] or str(result.get("error","")).to_lower()=="busy"

func _job_current(job: Dictionary) -> bool:
	return is_inside_tree() and int(job.epoch)==session_epoch and cloud_active.has(job.request_id) and cloud_keys.has(job.key)

func _record_chunk(job: Dictionary,index: int,details: Dictionary,stage: String,result: Dictionary={}) -> void:
	var event:={"channel":str(job.room),"utterance_serial":int(job.serial),"utterance_key":str(job.key),"request_id":str(details.get("request_id",job.request_id)),"correlation_id":str(job.request_id),"index":index,"total":job.get("parts",[job.text]).size(),"stage":stage,"attempt":int(details.get("retry_count",0))+1,"model":str(details.get("model","")),"voice":details.get("voice",""),"at_ms":Time.get_ticks_msec(),"code":str(result.get("code","")),"simulation_paused":get_tree().paused}
	if str(event.code).is_empty() and stage in ["rejected","caption_fallback"]:
		event.code="cancelled" if result.get("canceled",false) else "invalid_audio" if result.get("ok",false) else "speech_provider_error"
	if result.has("error"):event.error=str(result.error).left(240)
	if result.get("transcript_comparison") is Dictionary:event.transcript_comparison=result.transcript_comparison.duplicate(true)
	if result.get("local_metrics") is Dictionary:event.local_metrics=result.local_metrics.duplicate()
	if result.get("cache_hit",false):event.cache_hit=true
	if result.get("paid_fallback",false):event.paid_fallback=true
	recent_chunk_outcomes.append(event)
	while recent_chunk_outcomes.size()>48:recent_chunk_outcomes.pop_front()
	chunk_outcome.emit(event)

func _cloud_pcm_ready(offset: int,pcm: PackedByteArray,job: Dictionary) -> void:
	if not is_inside_tree() or int(job.epoch)!=session_epoch or not cloud_active.has(job.request_id) or bool(job.get("delivered",false)):return
	job.published_pcm=true
	for listener: Dictionary in cloud_keys.get(job.key,[]):
		if offset==0:listener.live_started=true
		# Duplicates arriving after byte zero receive the complete cached WAV.
		if bool(listener.get("live_started",false)):pcm_ready.emit(str(listener.room),int(listener.serial),offset,pcm)

func _cloud_timing_ready(offset: int,chars: int,total: int,job: Dictionary) -> void:
	if not is_inside_tree() or int(job.epoch)!=session_epoch or not cloud_active.has(job.request_id) or bool(job.get("delivered",false)):return
	for listener: Dictionary in cloud_keys.get(job.key,[]):
		if bool(listener.get("live_started",false)):timing_ready.emit(str(listener.room),int(listener.serial),offset,chars,total)

func _cloud_audio_ready(result: Dictionary,job: Dictionary) -> void:
	if not is_inside_tree() or int(job.epoch)!=session_epoch or not cloud_active.has(job.request_id) or bool(job.get("delivered",false)):return
	if not bool(result.get("ok",false)) or not result.get("stream") is AudioStreamWAV or not SpeechPlayer.valid_stream(result.stream):return
	_retain_speech_evidence(result)
	job.delivered=true
	_record_chunk(job,0,job.delivery,"verified",result)
	if job.delivery.get("sentence_mode",false) or persistent_cache!=null:_cache_part(str(job.text),job.delivery,result.stream)
	last_synthesis_ms=Time.get_ticks_msec()-int(job.created)
	_complete_cloud(job,Mixer.normalise(result.stream,job.delivery),"ok")

static func speech_parts(text: String) -> Array[String]:
	var result: Array[String]=[text]
	if text.length()<=420:return result
	# At most two renders: first complete thought + remainder. No word, number,
	# equation or abbreviation is cut to meet an arbitrary token boundary.
	var phrases:=Delivery.phrase_texts(text)
	var offset:=0
	for index in range(phrases.size()-1):
		var found:=text.find(phrases[index],offset)
		if found<0:return result
		offset=found+phrases[index].length()
		var first:=text.substr(0,offset).strip_edges()
		if first.length()<100 or first[-1] not in ".!?":continue
		if first.length()>360:break
		var tail:=text.substr(offset).strip_edges()
		if tail.length()<100:break
		return [first,tail]
	return result

func _run_segmented(job: Dictionary) -> void:
	job.attempts=int(job.attempts)+1
	job.part_streams={};job.started_parts={};job.finished_parts={};job.part_failures={};job.failure_status="speech_provider_error";job.next_publish_part=0
	_pump_parts(job)
	while is_inside_tree() and int(job.epoch)==session_epoch and cloud_active.has(job.request_id) and job.finished_parts.size()<job.parts.size():await get_tree().process_frame
	if not is_inside_tree() or int(job.epoch)!=session_epoch or not cloud_active.has(job.request_id):return
	cloud_active.erase(job.request_id)
	if job.part_failures.is_empty() and job.part_streams.size()==job.parts.size():
		var combined:=_combine_parts(job)
		# All individual parts have already been delivered. A very long reply
		# need not fit into one cacheable WAV to count as successful playback.
		_complete_cloud(job,combined,"ok" if combined!=null else "segments_ok")
	else:
		# Every failed part was already delivered as an exact caption fallback.
		# A whole-utterance failure would close the route and discard valid parts.
		_complete_cloud(job,null,"segments_partial")
	_pump_cloud.call_deferred()

func _pump_parts(job: Dictionary) -> void:
	if not _job_current(job):return
	# Prepare the following complete sentence while the current one is being
	# synthesized. Previously that request began only after the first result,
	# so a short spoken sentence could empty the buffer on every transition.
	# The window is bounded per utterance and the provider retains its own lane
	# limits; it does not synthesize every future lecture beat speculatively.
	for index in job.parts.size():
		if job.started_parts.size()-job.finished_parts.size()>=PART_LOOKAHEAD:return
		if not job.started_parts.has(index):_start_part(job,index)

func _publish_parts(job: Dictionary) -> void:
	# Results may complete out of order, but both audio and failure receipts
	# keep their original narration indices for playback and multiplayer peers.
	while _job_current(job) and int(job.next_publish_part)<job.parts.size():
		var index:=int(job.next_publish_part)
		if not job.part_streams.has(index) and not job.part_failures.has(index):return
		var stream: AudioStreamWAV=job.part_streams.get(index)
		var status: String="ok" if stream!=null else str(job.part_failures[index])
		job.next_publish_part=index+1
		if job.has("visual_parts"):
			var group: Dictionary=job.utterance_groups[index]
			var texts: Array=[]
			for at in group.parts:texts.append(job.visual_parts[int(at)])
			var pieces: Dictionary=Continuity.split(stream,texts,int(group.parts[0]),job.visual_parts.size()) if stream!=null else {}
			if stream!=null and pieces.is_empty():
				status="invalid_continuous_audio";job.part_failures[index]=status;job.part_streams.erase(index)
			for at in group.parts:
				var piece: AudioStreamWAV=pieces.get(int(at),{}).get("stream")
				if piece!=null:
					job.visual_byte_sizes[int(at)]=piece.data.size()
					job.get_or_add("visual_streams",{})[int(at)]=piece
				else:job.get_or_add("visual_failures",{})[int(at)]=status
				for listener: Dictionary in cloud_keys.get(job.key,[]):segment_completed.emit(str(listener.room),int(listener.serial),str(job.key),piece,status,int(at),job.visual_parts.size(),str(job.visual_parts[int(at)]))
			if not pieces.is_empty():job.continuous_groups.append(pieces[int(group.parts[0])].stream.get_meta(Continuity.META).duplicate(true))
		else:
			for listener: Dictionary in cloud_keys.get(job.key,[]):segment_completed.emit(str(listener.room),int(listener.serial),str(job.key),stream,status,index,job.parts.size(),str(job.parts[index]))

func _start_part(job: Dictionary,index: int) -> void:
	if not _job_current(job) or job.started_parts.has(index):return
	job.started_parts[index]=true
	var details:=_part_details(job,index)
	details._audio_ready=_part_audio_ready.bind(job,index)
	details._valid=_job_current.bind(job)
	var started:=Time.get_ticks_msec()
	var result: Dictionary=await _take_prefetched(job,index,str(job.parts[index]),details)
	var repair_used:=false
	var attempt:=0
	while _job_current(job):
		attempt+=1
		details.retry_count=attempt-1
		if attempt>1:
			details.request_id=str(job.request_id)+"-part-"+str(index)+"-retry-"+str(attempt-1)
			job.get_or_add("part_repair_ids",{})[index]=details.request_id
		_record_chunk(job,index,details,"requested")
		if result.is_empty():
			var spoken:=Transcript.spoken_form(str(job.parts[index])) if job.delivery.get("lecture_parts",false) or repair_used else str(job.parts[index])
			result=await provider.speak(spoken,{},details.get("voice","alloy"),details)
		if not _job_current(job):return
		if not job.part_streams.has(index):_part_audio_ready(result,job,index)
		if job.part_streams.has(index):
			_record_chunk(job,index,details,"verified",result)
			break
		_record_chunk(job,index,details,"rejected",result)
		if attempt>=MAX_ATTEMPTS or Time.get_ticks_msec()-started>=CLOUD_TIMEOUT_MS:break
		var repair:=not repair_used and _can_repair_transcript(job,result,str(job.parts[index]))
		if not repair and not _safe_to_retry(result):break
		if repair:
			repair_used=true
			details.instructions=str(details.get("instructions",""))+" Pronounce the supplied math-friendly words literally. Do not add, omit, or change any number, operator, unit, or qualification."
		_record_chunk(job,index,details,"retry_scheduled",result)
		var backoff:=0 if repair else clampi(int(result.get("retry_after_ms",250*attempt)),0,15000)
		var retry_at:=Time.get_ticks_msec()+backoff
		while _job_current(job) and Time.get_ticks_msec()<retry_at:await get_tree().process_frame
		result={}
	if not _job_current(job):return
	if not job.part_streams.has(index):
		job.failure_status=_failure_status(result,details)
		job.part_failures[index]=job.failure_status
		last_error=str(last_failure.error)
		_record_chunk(job,index,details,"caption_fallback",result)
		_publish_parts(job)
	job.finished_parts[index]=true
	job.last_progress=Time.get_ticks_msec()
	# A failed sentence owns only its caption interval. Later sentences keep
	# their independently validated audio and their original sequence positions.
	_pump_parts(job)

func _part_details(job: Dictionary,index: int) -> Dictionary:
	var details: Dictionary=job.delivery.duplicate(true)
	details.request_id=str(job.request_id)+"-part-"+str(index)
	# Phrase-transition indices belong to the original full response. Apply the
	# last preceding transition at the start of the next render, then reindex.
	var offset:=0
	for preceding in index:offset+=Delivery.phrase_texts(str(job.parts[preceding])).size()
	var transitions: Array=[]
	var inherited: Dictionary={"phrase":0}
	for transition: Dictionary in details.get("phrase_transitions",[]):
		var at:=int(transition.get("phrase",-1))
		if at<offset:
			for field: String in ["mood","intent","emotions"]:
				if transition.has(field):inherited[field]=transition[field]
		elif at-offset<Delivery.phrase_texts(str(job.parts[index])).size():
			var next:=transition.duplicate(true);next.phrase=at-offset;transitions.append(next)
	if inherited.size()>1:transitions.push_front(inherited)
	details.phrase_transitions=transitions
	details=Delivery.for_text(details,str(job.parts[index]))
	return details

func _part_audio_ready(result: Dictionary,job: Dictionary,index: int) -> void:
	if not is_inside_tree() or int(job.epoch)!=session_epoch or not cloud_active.has(job.request_id) or job.part_streams.has(index):return
	if not bool(result.get("ok",false)) or not result.get("stream") is AudioStreamWAV or not SpeechPlayer.valid_stream(result.stream):return
	_retain_speech_evidence(result)
	if job.delivery.get("sentence_mode",false) or persistent_cache!=null:_cache_part(str(job.parts[index]),_part_details(job,index),result.stream)
	var stream:=Mixer.normalise(result.stream,job.delivery)
	job.part_streams[index]=stream
	job.last_progress=Time.get_ticks_msec()
	if index==0:last_synthesis_ms=Time.get_ticks_msec()-int(job.created)
	_publish_parts(job)

static func _retain_speech_evidence(result: Dictionary) -> void:
	# Keep evidence separate from the waveform's existence. A cache may retain
	# verified provenance; ordinary TTS without a transcript stays unavailable.
	if result.has("transcript_verified") or not result.stream.has_meta("speech_transcript_verified"):
		result.stream.set_meta("speech_transcript_verified",bool(result.get("transcript_verified",false)))
	if result.get("speech_alignment") is Dictionary:result.stream.set_meta("speech_alignment",result.speech_alignment.duplicate(true))

func _combine_parts(job: Dictionary) -> AudioStreamWAV:
	var first: AudioStreamWAV=job.part_streams[0]
	var data:=PackedByteArray()
	var sizes: Array[int]=[]
	for index in job.parts.size():
		var part: AudioStreamWAV=job.part_streams[index]
		if part.mix_rate!=first.mix_rate or part.stereo!=first.stereo or data.size()+part.data.size()>SpeechPlayer.MAX_WAV_BYTES:return null
		data.append_array(part.data);sizes.append(part.data.size())
	var result:=first.duplicate() as AudioStreamWAV
	result.data=data
	# Preserve exact audio boundaries when the complete waveform is reused.
	if job.has("visual_parts"):
		var visual_sizes: Array[int]=[]
		for index in job.visual_parts.size():
			if not job.visual_byte_sizes.has(index):return null
			visual_sizes.append(int(job.visual_byte_sizes[index]))
		result.set_meta("speech_parts",{"texts":job.visual_parts.duplicate(),"byte_sizes":visual_sizes,"continuous_groups":job.continuous_groups.duplicate(true)})
	else:result.set_meta("speech_parts",{"texts":job.parts.duplicate(),"byte_sizes":sizes})
	return result

func _cancel_provider_job(job: Dictionary) -> void:
	discard_prefetch(str(job.delivery.get("prefetch_turn","")))
	if not is_instance_valid(provider) or not provider.has_method("cancel_speech_request"):return
	provider.cancel_speech_request(str(job.delivery.get("request_id",job.request_id)))
	for index in job.get("started_parts",{}):provider.cancel_speech_request(str(job.request_id)+"-part-"+str(index))
	for request_id in job.get("part_repair_ids",{}).values():provider.cancel_speech_request(str(request_id))

func _complete_cloud(job: Dictionary,stream: AudioStreamWAV,status: String) -> void:
	discard_prefetch(str(job.delivery.get("prefetch_turn","")))
	var listeners: Array=cloud_keys.get(job.key,[])
	cloud_keys.erase(job.key)
	for listener in listeners:completed.emit(str(listener.room),int(listener.serial),str(job.key),stream,status)

func _cancel_cloud(room: String,serial: int=0) -> void:
	for key in cloud_keys.keys():
		var listeners: Array=cloud_keys[key]
		for index in range(listeners.size()-1,-1,-1):
			if str(listeners[index].room)==room and (serial==0 or int(listeners[index].serial)==serial):
				var listener: Dictionary=listeners.pop_at(index)
				completed.emit(room,int(listener.serial),str(key),null,"cancelled")
		if listeners.is_empty():cloud_keys.erase(key)
	for index in range(cloud_pending.size()-1,-1,-1):
		if not cloud_keys.has(cloud_pending[index].key):
			discard_prefetch(str(cloud_pending[index].delivery.get("prefetch_turn","")))
			cloud_pending.remove_at(index)
	for request_id in cloud_active.keys():
		var job: Dictionary=cloud_active[request_id]
		if bool(job.get("delivered",false)):continue
		if cloud_keys.has(job.key):continue
		cloud_active.erase(request_id)
		_cancel_provider_job(job)
	_pump_cloud.call_deferred()

func _request_legacy(room: String,serial: int,id: String,text: String,key: String,priority := 0) -> String:
	if room.is_empty() or serial<1 or text.is_empty() or text.length()>SpeechPlayer.MAX_TEXT or key.is_empty():return "invalid"
	var profiles: Dictionary=profile_adapter.call() if profile_adapter.is_valid() else Profiles.profiles()
	var profile: Dictionary=profiles.get(id,{})
	var model:=str(profile.get("model",""))
	var model_disk:=Profiles.resolve_model(model)
	var model_valid:=not model_disk.is_empty()
	if model_adapter.is_valid():model_valid=bool(model_adapter.call(model))
	if not model_valid:return "unavailable"
	if keys.has(key):
		if keys[key].size()>=MAX_LISTENERS:return "busy"
		keys[key].append({"room":room,"serial":serial})
		for queued in pending:
			if queued.key==key:queued.priority=maxi(int(queued.priority),priority)
		return "duplicate"
	if pending.size()+(1 if not active.is_empty() else 0)>=MAX_JOBS:return "busy"
	var job:={"room":room,"serial":serial,"id":id,"text":text,"key":key,"model":model,"model_disk":model_disk,"speaker":int(profile.speaker),"rate":float(profile.rate),"gain":float(profile.gain),"pause":int(profile.pause_ms),"priority":priority}
	keys[key]=[{"room":room,"serial":serial}];pending.append(job)
	# Launch failures may finish immediately. Give callers a chance to connect
	# or await completion before the worker can emit a result.
	if active.is_empty():_start_next.call_deferred()
	return "queued"

func cancel(room: String) -> void:
	cancel_utterance(room,0)

func cancel_utterance(room: String,serial: int) -> void:
	_cancel_cloud(room,serial)
	for key in keys.keys():
		var listeners: Array=keys[key]
		for index in range(listeners.size()-1,-1,-1):
			if str(listeners[index].room)==room and (serial==0 or int(listeners[index].serial)==serial):
				completed.emit(str(listeners[index].room),int(listeners[index].serial),str(key),null,"cancelled")
				listeners.remove_at(index)
	for index in range(pending.size()-1,-1,-1):
		if keys[pending[index].key].is_empty():
			keys.erase(pending[index].key);pending.remove_at(index)
	if not active.is_empty() and keys[active.key].is_empty():_finish("cancelled",true)

func clear_session() -> void:
	for owner in prefetch_turns.keys():discard_prefetch(str(owner))
	for entry: Dictionary in prefetch_running.values():_cancel_prefetch_entry(entry)
	prefetch_running.clear();part_cache.clear();part_cache_order.clear();part_cache_bytes=0
	prefetch_hits=0;part_cache_hits=0;recent_chunk_outcomes.clear()
	session_epoch+=1
	for request_id in cloud_active.keys():
		_cancel_provider_job(cloud_active[request_id])
	cloud_pending.clear();cloud_active.clear();cloud_keys.clear()
	pending.clear();keys.clear()
	if not active.is_empty():_finish("cancelled",true)

func _exit_tree() -> void:
	clear_session()

func _start_next() -> void:
	if not active.is_empty() or pending.is_empty():return
	var next := 0
	for index in range(1,pending.size()):
		if int(pending[index].priority)>int(pending[next].priority):next=index
	active=pending.pop_at(next)
	var base:="user://teacher_speech/"+str(Time.get_ticks_usec())+"_"+str(randi())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://teacher_speech"))
	active.input=base+".txt";active.output=base+".wav"
	var input:=FileAccess.open(active.input,FileAccess.WRITE)
	if input==null:_finish("input_error");return
	input.store_string(str(active.text));input.close()
	var executable:=OS.get_environment("LABVOLT_PIPER_PATH")
	var model_path:=str(active.model_disk)
	var input_path:=ProjectSettings.globalize_path(active.input)
	var output_path:=ProjectSettings.globalize_path(active.output)
	var args: PackedStringArray
	var bundled:=OS.get_executable_path().get_base_dir().path_join("piper/piper.exe")
	if executable.is_empty():
		if not FileAccess.file_exists(bundled):
			var development:=ProjectSettings.globalize_path("res://.deps/piper-standalone/piper/piper.exe")
			if FileAccess.file_exists(development):bundled=development
		if not FileAccess.file_exists(bundled) and not launch_adapter.is_valid():
			executable = "piper.exe" if OS.get_name() == "Windows" else "piper"
	if executable.is_empty():
		active.standalone=true
		var runner:=ProjectSettings.globalize_path("res://scripts/campus/academics/piper_runner.ps1")
		if not FileAccess.file_exists(runner):runner=OS.get_executable_path().get_base_dir().path_join("teacher_voices/piper_runner.ps1")
		if not FileAccess.file_exists(runner) and not launch_adapter.is_valid():_finish("engine_unavailable");return
		executable="powershell.exe"
		args=PackedStringArray(["-NoProfile","-NonInteractive","-ExecutionPolicy","Bypass","-File",runner,"-Piper",bundled,"-Model",model_path,"-InputPath",input_path,"-OutputPath",output_path,"-Speaker",str(active.speaker),"-LengthScale",str(1.0/float(active.rate)),"-SentenceSilence",str(float(active.pause)/1000.0)])
	else:
		args=PackedStringArray(["--model",model_path,"--config",model_path+".json","--input-file",input_path,"--output-file",output_path,"--speaker",str(active.speaker),"--length-scale",str(1.0/float(active.rate)),"--sentence-silence",str(float(active.pause)/1000.0),"--volume",str(active.gain)])
	if not launch_adapter.is_valid():
		executable=_resolve_executable(executable)
		if executable.is_empty():_finish("engine_unavailable");return
	var pid: int=launch_adapter.call(executable,args) if launch_adapter.is_valid() else OS.create_process(executable,args,false)
	if pid<=0:_finish("engine_unavailable");return
	active.pid=pid;active.started=Time.get_ticks_msec()

static func _resolve_executable(candidate: String) -> String:
	# An absent optional voice engine is an ordinary unavailable feature, not
	# a failed OS launch that asks Godot/.NET to format a native error stack.
	if candidate.is_empty():return ""
	if candidate.contains("/") or candidate.contains("\\"):
		var path:=ProjectSettings.globalize_path(candidate)
		return path if _executable_file(path) else ""
	var separator:=";" if OS.get_name()=="Windows" else ":"
	for directory in OS.get_environment("PATH").split(separator,false):
		var path:=str(directory).path_join(candidate)
		if _executable_file(path):return path
	return ""

static func _executable_file(path: String) -> bool:
	if not FileAccess.file_exists(path):return false
	return OS.get_name()=="Windows" or (FileAccess.get_unix_permissions(path)&73)!=0

var diagnostic_processing_ms:=0.0
var diagnostic_processing_us:=0

func _process(_delta: float) -> void:
	var started:=Time.get_ticks_usec()
	_process_synthesis()
	diagnostic_processing_us=Time.get_ticks_usec()
	diagnostic_processing_ms=float(diagnostic_processing_us-started)/1000.0

func _process_synthesis() -> void:
	_pump_cloud()
	if not prefetch_turns.is_empty():_pump_prefetch()
	if active.is_empty():return
	if Time.get_ticks_msec()-int(active.started)>TIMEOUT_MS:_finish("timeout",true);return
	var running: bool=running_adapter.call(int(active.pid)) if running_adapter.is_valid() else OS.is_process_running(int(active.pid))
	if running:return
	if not FileAccess.file_exists(active.output):_finish("output_error");return
	var output_file:=FileAccess.open(active.output,FileAccess.READ)
	if output_file==null or output_file.get_length()>SpeechPlayer.MAX_WAV_BYTES+100:
		_finish("output_error");return
	output_file.close()
	var stream: AudioStreamWAV=load_adapter.call(active.output) if load_adapter.is_valid() else AudioStreamWAV.load_from_file(active.output)
	if not SpeechPlayer.valid_stream(stream):_finish("output_error");return
	if active.get("standalone",false) and float(active.gain)!=1.0:
		stream.set_meta(SpeechPlayer.GAIN_META,clampf(float(active.gain),0.,2.))
	_finish("ok",false,stream)

func _finish(status: String,kill: bool=false,stream: AudioStreamWAV=null) -> void:
	if active.is_empty():return
	var job:=active;active={}
	if job.has("started"):last_synthesis_ms=Time.get_ticks_msec()-int(job.started)
	if kill and job.has("pid"):
		if kill_adapter.is_valid():kill_adapter.call(int(job.pid))
		else:OS.kill(int(job.pid))
	for path in [str(job.get("input","")),str(job.get("output",""))]:
		if not path.is_empty():DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var listeners: Array=keys.get(job.key,[])
	keys.erase(job.key)
	for listener in listeners:completed.emit(str(listener.room),int(listener.serial),str(job.key),stream,status)
	if not pending.is_empty():_start_next.call_deferred()
