extends Node
## Local CPU speech provider. One worker per host; paid fallback is opt-in.
## Request files live in a private per-process spool, not in the repository.
const Profiles=preload("res://scripts/campus/academics/kokoro_voice_profiles.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Transcript=preload("res://scripts/campus/ai/speech_transcript.gd")
const MAX_PENDING:=8
const WAIT_MS:=110000
const MAX_ATTEMPTS:=2
const BUNDLED_WORKER:="res://tools/kokoro/worker.py"
var directory:=""
var worker_pid:=-1
var worker_generation:=0
var worker_started_at:=0
var worker_launches:=0
var worker_failures:=0
var consecutive_failures:=0
var next_start_at:=0
var heartbeat_errors:=0
var last_worker_error:=""
var retired_workers: Array[Dictionary]=[]
var failed:=false
var last_error:=""
var jobs: Dictionary={}
var heartbeat_at:=0
var completed_count:=0
var cancelled_count:=0
var last_metrics: Dictionary={}
var cloud_fallback: Node
var paid_fallback_enabled:=false
var paid_fallback_requests:=0
var fallback_pending: Dictionary={}

const SETTINGS_PATH:="user://local_speech.cfg"
const MODES:=["Launcher default","Kokoro (local only)","OpenAI (cloud)"]

static func preferences() -> Dictionary:
	var config:=ConfigFile.new()
	config.load(SETTINGS_PATH)
	var mode:=str(config.get_value("speech","mode",MODES[0]))
	var default_threads:=clampi(int(OS.get_environment("LABVOLT_KOKORO_THREADS")),1,4) if OS.has_environment("LABVOLT_KOKORO_THREADS") else 2
	return {"mode":mode if mode in MODES else MODES[0],"threads":clampi(int(config.get_value("speech","threads",default_threads)),1,4),"paid_fallback":bool(config.get_value("speech","paid_fallback",false))}

static func save_preferences(mode: String,threads: int,paid_fallback: bool=false) -> Error:
	if mode not in MODES:return ERR_INVALID_PARAMETER
	var config:=ConfigFile.new()
	config.set_value("speech","mode",mode)
	config.set_value("speech","threads",clampi(threads,1,4))
	config.set_value("speech","paid_fallback",paid_fallback)
	return config.save(SETTINGS_PATH)

static func selected() -> bool:
	var mode:=str(preferences().mode)
	if mode==MODES[1]:return true
	if mode==MODES[2]:return false
	return OS.get_environment("LABVOLT_SPEECH_PROVIDER").strip_edges().to_lower()=="kokoro"

const RUNTIME_VERSION:="kokoro-0.6.1-cpu-win64-v2"
const RUNTIME_FILES:={"python":"python.exe","model":"kokoro-v1.0.onnx","voices":"voices-v1.0.bin","worker":"worker.py"}
const RUNTIME_ENV:={"python":"LABVOLT_KOKORO_PYTHON","model":"LABVOLT_KOKORO_MODEL","voices":"LABVOLT_KOKORO_VOICES","worker":"LABVOLT_KOKORO_WORKER"}

static func managed_runtime_directory() -> String:
	if OS.get_name()!="Windows":return ""
	var local_app_data:=OS.get_environment("LOCALAPPDATA").strip_edges()
	if local_app_data.is_empty():return ""
	return local_app_data.path_join("LabVolt Launcher").path_join("optional-voices").path_join(RUNTIME_VERSION)

static func _complete_paths(paths: Dictionary) -> bool:
	for key: String in RUNTIME_FILES:
		var path:=str(paths.get(key,""))
		if path.is_empty() or not FileAccess.file_exists(path):return false
		var file:=FileAccess.open(path,FileAccess.READ)
		if file==null:return false
		var nonempty:=file.get_length()>0
		file.close()
		if not nonempty:return false
	return true

static func managed_runtime_paths(runtime: String) -> Dictionary:
	if runtime.is_empty():return {}
	var marker:=runtime.path_join("ready")
	if not FileAccess.file_exists(marker) or FileAccess.get_file_as_string(marker).strip_edges()!=RUNTIME_VERSION:return {}
	var package:=FileAccess.open(runtime.path_join("Lib/site-packages/kokoro_onnx/__init__.py"),FileAccess.READ)
	if package==null:return {}
	var package_ok:=package.get_length()>0
	package.close()
	if not package_ok:return {}
	var paths: Dictionary={}
	for key: String in RUNTIME_FILES:paths[key]=runtime.path_join(str(RUNTIME_FILES[key]))
	return paths if _complete_paths(paths) else {}

static func runtime_paths() -> Dictionary:
	var runtime:=managed_runtime_directory()
	var explicit_paths: Dictionary={}
	var managed_environment:=false
	for key: String in RUNTIME_ENV:
		var path:=OS.get_environment(str(RUNTIME_ENV[key])).strip_edges()
		if key=="worker" and path.is_empty():
			path=ProjectSettings.globalize_path("res://tools/kokoro/worker.py")
		explicit_paths[key]=path
		if not runtime.is_empty() and path.replace("\\","/").simplify_path().to_lower()==runtime.path_join(str(RUNTIME_FILES[key])).replace("\\","/").simplify_path().to_lower():
			managed_environment=true
	# Developer overrides remain supported. Launcher paths are accepted only
	# through the verified installation marker, not a partially extracted runtime.
	if not managed_environment and _complete_paths(explicit_paths):return explicit_paths
	return managed_runtime_paths(runtime)

static func assets_available() -> bool:
	return not runtime_paths().is_empty()

# A fallback is selected only for a NEW utterance after an engine-level
# failure. In-progress local sentences never silently change voice identity.
# The actual cloud model is resolved upstream before the cache key is built.
func configure_cloud_fallback(client: Node,allowed: bool=false) -> void:
	cloud_fallback=client
	paid_fallback_enabled=allowed

func fallback_model() -> String:
	if not paid_fallback_enabled or not is_instance_valid(cloud_fallback):return ""
	# A dead worker is recoverable. Prefer another local attempt once the
	# bounded restart cooldown elapses; never delegate speculative work.
	if assets_available() and (not failed or Time.get_ticks_msec()>=next_start_at):return ""
	if not bool(cloud_fallback.get("enabled")) or not bool(cloud_fallback.get("tts_enabled")) or not cloud_fallback.configured():return ""
	return str(cloud_fallback.get("tts_model"))

func allow_prefetch(delivery: Dictionary) -> bool:
	# A failure must never turn speculative local work into paid requests.
	return str(delivery.get("provider",""))=="kokoro"

func provider_name() -> String:return "kokoro"
# Selection and readiness are different. Missing assets produce a visible
# local failure instead of switching to a paid provider.
func configured() -> bool:return true

func _write(path: String,value: String) -> bool:
	var f:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if f==null:return false
	f.store_string(value)
	f.flush()
	var error:=f.get_error()
	f.close()
	if error!=OK:
		DirAccess.remove_absolute(path+".tmp")
		return false
	return DirAccess.rename_absolute(path+".tmp",path)==OK

func _write_heartbeat() -> bool:
	# The Python process only checks existence/mtime. Never rename or remove
	# this file while it is running: Windows replacement can briefly hide it.
	var file:=FileAccess.open(directory.path_join("heartbeat"),FileAccess.WRITE)
	if file==null:
		heartbeat_errors+=1
		return false
	file.store_64(Time.get_ticks_msec())
	file.flush()
	var error:=file.get_error()
	file.close()
	if error!=OK:heartbeat_errors+=1
	return error==OK

func _clean_spool(path: String) -> void:
	if path.is_empty():return
	for filename: String in DirAccess.get_files_at(path):DirAccess.remove_absolute(path.path_join(filename))
	DirAccess.remove_absolute(path)

func _reap_workers() -> void:
	for index in range(retired_workers.size()-1,-1,-1):
		var old: Dictionary=retired_workers[index]
		if int(old.pid)>0 and OS.is_process_running(int(old.pid)):
			if Time.get_ticks_msec()>=int(old.get("retry_kill_at",0)):
				old.retry_kill_at=Time.get_ticks_msec()+1000
				OS.kill(int(old.pid))
			continue
		_clean_spool(str(old.path))
		retired_workers.remove_at(index)

func _worker_failure(reason: String) -> void:
	last_error=reason
	last_worker_error=reason
	failed=true
	worker_failures+=1
	consecutive_failures+=1
	next_start_at=Time.get_ticks_msec()+mini(8000,500*(1<<mini(4,consecutive_failures-1)))

func _retire_worker(reason: String) -> void:
	if worker_pid<=0 and directory.is_empty():return
	var old_pid:=worker_pid
	var old_path:=directory
	worker_pid=-1
	directory=""
	worker_generation+=1
	_worker_failure(reason)
	if old_pid>0 and OS.is_process_running(old_pid):OS.kill(old_pid)
	retired_workers.append({"pid":old_pid,"path":old_path,"retry_kill_at":Time.get_ticks_msec()+1000})
	_reap_workers()

func _exit_reason(default: String) -> String:
	if not directory.is_empty() and FileAccess.file_exists(directory.path_join("fatal.json")):
		var info: Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("fatal.json")))
		if info is Dictionary:return "Kokoro worker failed: "+str(info.get("error_type","engine_error")).left(100)
	return default

func _ensure_worker() -> bool:
	if worker_pid>0:
		if OS.is_process_running(worker_pid):return true
		_retire_worker(_exit_reason("Kokoro worker exited unexpectedly."))
	_reap_workers()
	if not retired_workers.is_empty() or Time.get_ticks_msec()<next_start_at:return false
	var paths:=runtime_paths()
	if paths.is_empty():
		_worker_failure("Local Kokoro is not installed. Open AI Settings, select Kokoro, and finish the local voice installation.")
		return false
	var python:=str(paths.python)
	var model:=str(paths.model)
	var voices:=str(paths.voices)
	var script:=str(paths.worker)
	directory=ProjectSettings.globalize_path("user://kokoro_jobs/"+Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_recursive_absolute(directory)!=OK:
		_retire_worker("Could not create the local Kokoro request directory.")
		return false
	# A managed installation may predate the current game version. Use the
	# game's current, packaged worker with the already-installed Python and
	# model. Explicit developer overrides keep their own script.
	var managed:=managed_runtime_directory()
	if not managed.is_empty() and script.replace("\\","/").simplify_path().to_lower()==managed.path_join("worker.py").replace("\\","/").simplify_path().to_lower():
		var source:=FileAccess.get_file_as_string(BUNDLED_WORKER)
		script=directory.path_join("worker.py")
		if source.is_empty() or not _write(script,source):
			_retire_worker("The game could not prepare its bundled Kokoro worker.")
			return false
	if not _write_heartbeat():
		_retire_worker("Could not initialize the local speech heartbeat.")
		return false
	var threads:=int(preferences().threads)
	worker_pid=OS.create_process(python,PackedStringArray(["-I",script,"--spool",directory,"--model",model,"--voices",voices,"--threads",str(threads)]),false)
	if worker_pid<=0:
		_retire_worker("Could not start the local Kokoro worker.")
		return false
	worker_generation+=1
	worker_started_at=Time.get_ticks_msec()
	heartbeat_at=worker_started_at
	worker_launches+=1
	failed=false
	return true

func _process(_delta: float) -> void:
	_reap_workers()
	if worker_pid<=0 or directory.is_empty():return
	var now:=Time.get_ticks_msec()
	if now-heartbeat_at<1000:return
	heartbeat_at=now
	if not OS.is_process_running(worker_pid):
		_retire_worker(_exit_reason("Kokoro worker exited unexpectedly."))
		return
	if FileAccess.file_exists(directory.path_join("fatal.json")):
		_retire_worker(_exit_reason("Kokoro engine failed."))
		return
	_write_heartbeat()

func _request_current(delivery: Dictionary) -> bool:
	var guard: Variant=delivery.get("_valid")
	return not guard is Callable or (guard.is_valid() and bool(guard.call()))

func _cancelled_result() -> Dictionary:
	return {"ok":false,"canceled":true,"code":"kokoro_cancelled","provider":"kokoro"}

func _result(code: String,error: String) -> Dictionary:
	last_error=error
	return {"ok":false,"code":code,"error":error,"provider":"kokoro","retryable":false}

func speak(text: String,_draft: Dictionary={},_voice: Variant="alloy",delivery: Dictionary={}) -> Dictionary:
	if str(delivery.get("provider","openai"))!="kokoro":
		var selected_model:=fallback_model()
		if selected_model.is_empty() or str(delivery.get("model",""))!=selected_model or not delivery.get("ok",false):return _result("paid_fallback_disabled","Cloud fallback is not enabled or the selected cloud voice is unavailable.")
		var id:=str(delivery.get("request_id",""))
		if id.is_empty() or fallback_pending.has(id):return _result("kokoro_request_invalid","Duplicate or missing fallback request ID.")
		var guard: Variant=delivery.get("_valid")
		if guard is Callable and (not guard.is_valid() or not bool(guard.call())):return {"ok":false,"canceled":true}
		fallback_pending[id]=true
		paid_fallback_requests+=1
		# Retain the actual cloud delivery/model in both the request and cache.
		var result: Dictionary=await cloud_fallback.speak(text,_draft,_voice,delivery)
		fallback_pending.erase(id)
		result.paid_fallback=true
		return result
	if str(delivery.get("model",""))!=Profiles.MODEL:return _result("kokoro_profile_invalid","Invalid local voice identity.")
	if text.strip_edges().is_empty() or text.length()>1600:return _result("kokoro_text_invalid","Local speech exceeds its text budget.")
	var request_id:=str(delivery.get("request_id",""))
	if request_id.is_empty() or jobs.has(request_id):return _result("kokoro_request_invalid","Duplicate or missing local request ID.")
	if not _request_current(delivery):return _cancelled_result()
	if jobs.size()>=MAX_PENDING:return _result("kokoro_queue_full","Local speech queue is full.")
	# Reserve the request across restart backoff as well as synthesis. A
	# cancellation during that backoff must not accidentally replay a turn.
	var job: Dictionary={"stem":"","generation":-1}
	jobs[request_id]=job
	var deadline:=Time.get_ticks_msec()+WAIT_MS
	var result: Dictionary={}
	for attempt in MAX_ATTEMPTS:
		while is_inside_tree() and is_same(jobs.get(request_id,{}),job) and _request_current(delivery) and Time.get_ticks_msec()<deadline and (Time.get_ticks_msec()<next_start_at or not retired_workers.is_empty()):
			await get_tree().create_timer(.1,true,false,true).timeout
		if not is_inside_tree() or not is_same(jobs.get(request_id,{}),job) or not _request_current(delivery):
			if is_same(jobs.get(request_id,{}),job):cancel_speech_request(request_id)
			return _cancelled_result()
		if Time.get_ticks_msec()>=deadline:break
		if not _ensure_worker():
			result=_result("kokoro_worker_lost",last_error if not last_error.is_empty() else "Local Kokoro is restarting.")
			if not assets_available():break
			continue
		result=await _speak_attempt(text,delivery,request_id,job,deadline)
		if result.get("ok",false) or result.get("canceled",false) or str(result.get("code","")) not in ["kokoro_worker_lost","kokoro_worker_timeout"]:break
		if deadline-Time.get_ticks_msec()<10000:break
	if is_same(jobs.get(request_id,{}),job):jobs.erase(request_id)
	return result if not result.is_empty() else _result("kokoro_worker_timeout","Local synthesis did not finish before its deadline.")

func _speak_attempt(text: String,delivery: Dictionary,request_id: String,job: Dictionary,deadline: int) -> Dictionary:
	var token:=Crypto.new().generate_random_bytes(16).hex_encode()
	var stem:=directory.path_join(token)
	var generation:=worker_generation
	job.stem=stem;job.generation=generation
	var now:=Time.get_ticks_msec()
	var voice: Dictionary=delivery.get("local_voice",{})
	var mood:=str(delivery.get("mood","steady"))
	var pause:=.37 if delivery.get("projection","")=="lecture" else .22
	if mood in ["sad","tired","disappointed","confused","bored"]:pause+=.13
	elif mood in ["excited","angry","irritated"]:pause=maxf(.12,pause-.08)
	var pitch_delta:=0.
	var brightness_delta:=0.
	var intensity:=clampf(float(delivery.get("intensity",.5)),0.,1.)
	if mood in ["happy","excited","amused","interested","confident"]:pitch_delta=.45*intensity;brightness_delta=.55*intensity
	elif mood in ["sad","tired","bored","disappointed"]:pitch_delta=-.55*intensity;brightness_delta=-.65*intensity
	elif mood in ["angry","extremely angry","irritated","stressed"]:pitch_delta=.3*intensity;brightness_delta=.8*intensity
	elif mood in ["anxious","confused","embarrassed"]:pitch_delta=.35*intensity
	var payload:={"pitch_semitones":clampf(float(voice.get("pitch_semitones",0.))+pitch_delta,-2.,2.),"brightness_db":clampf(float(voice.get("brightness_db",0.))+brightness_delta,-2.5,2.5),"dynamic_range":clampf(float(voice.get("dynamic_range",1.)),.85,1.15),"lecture":delivery.get("projection","")=="lecture","text":Transcript.spoken_form(text),"base":voice.get("base",""),"secondary":voice.get("secondary",""),"mix":voice.get("mix",0.),
		"lang":voice.get("lang","en-us"),"speed":clampf(float(delivery.get("speed",1.)),.65,1.25),"sentence_pause":pause,
		"priority":clampi(int(delivery.get("local_priority",0)),0,14),"created_ms":now}
	if not _write(stem+".request.json",JSON.stringify(payload)):
		job.stem=""
		return _result("kokoro_input_error","Could not queue local speech.")
	# Allow a slower/queued long request its existing full deadline. Short
	# replies get a bounded watchdog for a stuck worker, leaving time to retry.
	var attempt_deadline:=mini(deadline,now+clampi(40000+text.length()*90,45000,95000))
	job.attempt_deadline=attempt_deadline
	while is_inside_tree() and is_same(jobs.get(request_id,{}),job) and Time.get_ticks_msec()<attempt_deadline:
		if not _request_current(delivery):
			cancel_speech_request(request_id)
			return _cancelled_result()
		if generation!=worker_generation:
			job.stem=""
			return _result("kokoro_worker_lost",last_worker_error)
		if FileAccess.file_exists(stem+".result.json"):
			var file:=FileAccess.open(stem+".result.json",FileAccess.READ)
			if file!=null:
				var response: Variant=JSON.parse_string(file.get_as_text())
				file.close()
				var stream: AudioStreamWAV=null
				if response is Dictionary and response.get("ok",false):
					var audio:=FileAccess.open(stem+".wav",FileAccess.READ)
					if audio!=null:
						var size:=audio.get_length()
						audio.close()
						if size<=Player.MAX_WAV_BYTES+128:stream=AudioStreamWAV.load_from_file(stem+".wav")
				_cleanup(stem)
				job.stem=""
				if not Player.valid_stream(stream):
					var detail:=str(response.get("code","invalid_audio"))+":"+str(response.get("stage","render"))+":"+str(response.get("error_type","")) if response is Dictionary else "invalid_result"
					return _result("kokoro_audio_unavailable","Local synthesis did not return valid audio ("+detail.left(120)+").")
				completed_count+=1
				consecutive_failures=0;next_start_at=0;failed=false
				last_error=""
				last_metrics={"synthesis_ms":response.get("synthesis_ms",0),"audio_ms":response.get("audio_ms",0),"real_time_factor":response.get("real_time_factor",0.),"cpu_ms":response.get("cpu_ms",0),"peak_memory_bytes":response.get("peak_memory_bytes"),"queue_and_render_ms":Time.get_ticks_msec()-now,"worker_generation":generation}
				return {"ok":true,"provider":"kokoro","stream":stream,"local_metrics":last_metrics.duplicate()}
		if worker_pid<=0 or not OS.is_process_running(worker_pid):
			_retire_worker(_exit_reason("Local Kokoro worker exited before producing speech."))
			job.stem=""
			return _result("kokoro_worker_lost",last_worker_error)
		await get_tree().create_timer(.06,true,false,true).timeout
	if not is_same(jobs.get(request_id,{}),job):return _cancelled_result()
	if not _request_current(delivery):
		cancel_speech_request(request_id)
		return _cancelled_result()
	# Don't kill a healthy engine merely because this low-priority job is
	# queued behind another active render. A running or unresponsive worker
	# can be retired, and all affected requests can requeue independently.
	var another_running:=false
	if generation==worker_generation:
		for other: Dictionary in jobs.values():
			if is_same(other,job) or int(other.generation)!=generation or int(other.get("attempt_deadline",0))<=Time.get_ticks_msec():continue
			var other_stem:=str(other.stem)
			if not other_stem.is_empty() and FileAccess.file_exists(other_stem+".running.json"):another_running=true;break
	if generation==worker_generation and not another_running:_retire_worker("Local Kokoro synthesis watchdog expired.")
	else:_cancel_stem(stem)
	job.stem=""
	return _result("kokoro_worker_timeout","Local synthesis timed out; the worker will recover for a subsequent request.")

func _cleanup(stem: String) -> void:
	for suffix: String in [".request.json",".request.json.tmp",".result.json",".wav",".cancel"]:
		DirAccess.remove_absolute(stem+suffix)

func _cancel_stem(stem: String) -> void:
	if stem.is_empty() or not DirAccess.dir_exists_absolute(stem.get_base_dir()):return
	_write(stem+".cancel","1")
	DirAccess.remove_absolute(stem+".request.json")
	DirAccess.remove_absolute(stem+".result.json")
	DirAccess.remove_absolute(stem+".wav")

func cancel_speech_request(request_id: String) -> void:
	if fallback_pending.has(request_id) and is_instance_valid(cloud_fallback):cloud_fallback.cancel_speech_request(request_id)
	var job: Dictionary=jobs.get(request_id,{})
	if job.is_empty():return
	jobs.erase(request_id)
	cancelled_count+=1
	_cancel_stem(str(job.stem))

func diagnostics() -> Dictionary:
	return {"provider":"kokoro","worker_running":worker_pid>0 and OS.is_process_running(worker_pid),"worker_ready":not directory.is_empty() and FileAccess.file_exists(directory.path_join("ready.json")),"worker_generation":worker_generation,"worker_launches":worker_launches,"worker_failures":worker_failures,"restart_backoff_ms":maxi(0,next_start_at-Time.get_ticks_msec()),"heartbeat_errors":heartbeat_errors,"queued":jobs.size(),"completed":completed_count,"cancelled":cancelled_count,"last_error":last_error,"last_worker_error":last_worker_error,"last_metrics":last_metrics,"paid_fallback_enabled":paid_fallback_enabled,"paid_fallback_model":fallback_model(),"paid_fallback_requests":paid_fallback_requests}

func _exit_tree() -> void:
	if is_instance_valid(cloud_fallback):
		for id: String in fallback_pending.keys():cloud_fallback.cancel_speech_request(id)
	fallback_pending.clear()
	jobs.clear()
	if worker_pid>0 and OS.is_process_running(worker_pid):OS.kill(worker_pid)
	_clean_spool(directory)
	for old: Dictionary in retired_workers:
		if int(old.pid)>0 and OS.is_process_running(int(old.pid)):OS.kill(int(old.pid))
		_clean_spool(str(old.path))
	retired_workers.clear()
