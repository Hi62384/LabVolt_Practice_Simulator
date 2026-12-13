extends Node
## Local CPU speech provider. One worker per host; paid fallback is opt-in.
## Request files live in a private per-process spool, not in the repository.
const Profiles=preload("res://scripts/campus/academics/kokoro_voice_profiles.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Transcript=preload("res://scripts/campus/ai/speech_transcript.gd")
const MAX_PENDING:=8
const WAIT_MS:=110000
const BUNDLED_WORKER:="res://tools/kokoro/worker.py"
var heartbeat_errors:=0
var directory:=""
var worker_pid:=-1
var failed:=false
var last_error:=""
var last_failure_code:=""
var restart_after_ms:=0
var consecutive_worker_failures:=0
var worker_starts:=0
var worker_restarts:=0
var worker_epoch:=0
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
	if assets_available() and (not failed or Time.get_ticks_msec()>=restart_after_ms):return ""
	if not bool(cloud_fallback.get("enabled")) or not bool(cloud_fallback.get("tts_enabled")) or not cloud_fallback.configured():return ""
	return str(cloud_fallback.get("tts_model"))

func allow_prefetch(delivery: Dictionary) -> bool:
	# A failure must never turn speculative local work into paid requests.
	return str(delivery.get("provider",""))=="kokoro"

func provider_name() -> String:return "kokoro"
# Selection and readiness are different. Missing assets produce a visible
# local failure instead of switching to a paid provider.
func configured() -> bool:return true

func _ready() -> void:
	# The worker lease must remain alive while the game is paused in a menu or
	# diagnostic inspector. A scene pause is not the end of the host process.
	process_mode=Node.PROCESS_MODE_ALWAYS

func _paths_for_worker() -> Dictionary:
	return runtime_paths()

func _mark_worker_failed(code: String,message: String,stop: bool=false) -> void:
	if not failed:
		consecutive_worker_failures+=1
		restart_after_ms=Time.get_ticks_msec()+mini(15000,250*(1<<mini(consecutive_worker_failures-1,6)))
	failed=true;last_failure_code=code;last_error=message
	if stop and worker_pid>0 and OS.is_process_running(worker_pid):OS.kill(worker_pid)

func _clear_worker_directory() -> void:
	if directory.is_empty():return
	for filename: String in DirAccess.get_files_at(directory):DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	directory=""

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
	# Do not atomically replace the live heartbeat: Windows file sharing can
	# briefly hide the pathname from the Python watchdog.
	var file:=FileAccess.open(directory.path_join("heartbeat"),FileAccess.WRITE)
	if file==null:heartbeat_errors+=1;return false
	file.store_64(Time.get_ticks_msec());file.flush()
	var error:=file.get_error();file.close()
	if error!=OK:heartbeat_errors+=1
	return error==OK

func _ensure_worker() -> bool:
	if worker_pid>0:
		if OS.is_process_running(worker_pid) and not failed:return true
		if not failed:_mark_worker_failed("kokoro_worker_exited","Kokoro worker exited. The next bounded retry will restart it.")
	# Finish all old waiters before changing the spool directory. Otherwise a
	# late result from the dead worker could attach to a new utterance/worker.
	if not jobs.is_empty() or Time.get_ticks_msec()<restart_after_ms or (worker_pid>0 and OS.is_process_running(worker_pid)):
		last_failure_code="kokoro_restart_cooldown"
		return false
	var paths:=_paths_for_worker()
	if paths.is_empty():
		_mark_worker_failed("kokoro_unavailable","Local Kokoro is not installed. Open AI Settings, select Kokoro, and finish the local voice installation.")
		return false
	_clear_worker_directory()
	var python:=str(paths.python)
	var model:=str(paths.model)
	var voices:=str(paths.voices)
	var script:=str(paths.worker)
	directory=ProjectSettings.globalize_path("user://kokoro_jobs/"+Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_recursive_absolute(directory)!=OK:
		_mark_worker_failed("kokoro_input_error","Could not create the local speech queue.")
		return false
	# Managed installs reuse the pinned Python/model with the current bundled
	# game worker. Explicit developer overrides retain their own script.
	var managed:=managed_runtime_directory()
	if not managed.is_empty() and script.replace("\\","/").simplify_path().to_lower()==managed.path_join("worker.py").replace("\\","/").simplify_path().to_lower():
		var source:=FileAccess.get_file_as_string(BUNDLED_WORKER)
		script=directory.path_join("worker.py")
		if source.is_empty() or not _write(script,source):
			_mark_worker_failed("kokoro_input_error","Could not prepare the bundled local speech worker.")
			return false
	# The worker verifies the model and voices and restricts CPU inference.
	var threads:=int(preferences().threads)
	if not _write_heartbeat():
		_mark_worker_failed("kokoro_input_error","Could not initialize the local speech worker lease.")
		return false
	worker_pid=OS.create_process(python,PackedStringArray(["-I",script,"--spool",directory,"--model",model,"--voices",voices,"--threads",str(threads)]),false)
	if worker_pid<=0:
		_mark_worker_failed("kokoro_unavailable","Could not start the local Kokoro worker.")
		return false
	if worker_starts>0:worker_restarts+=1
	worker_starts+=1;worker_epoch+=1;failed=false;heartbeat_at=Time.get_ticks_msec()
	return true

func _process(_delta: float) -> void:
	if worker_pid<=0 or directory.is_empty():return
	var now:=Time.get_ticks_msec()
	if now-heartbeat_at<1000:return
	heartbeat_at=now
	if not OS.is_process_running(worker_pid):
		if not failed:_mark_worker_failed("kokoro_worker_exited","Kokoro worker exited. The next bounded retry will restart it.")
		return
	if FileAccess.file_exists(directory.path_join("fatal.json")):
		if not failed:_mark_worker_failed("kokoro_worker_exited","Kokoro worker reported an engine failure.",true)
		return
	_write_heartbeat()

func _result(code: String,error: String) -> Dictionary:
	last_error=error
	last_failure_code=code
	var retryable:=code in ["kokoro_worker_exited","kokoro_queue_full","kokoro_restart_cooldown","kokoro_timeout"]
	return {"ok":false,"code":code,"error":error,"provider":"kokoro","retryable":retryable,"retry_after_ms":maxi(250,restart_after_ms-Time.get_ticks_msec()) if retryable else 0}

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
	var initial_guard: Variant=delivery.get("_valid")
	if initial_guard is Callable and (not initial_guard.is_valid() or not bool(initial_guard.call())):return {"ok":false,"canceled":true,"code":"kokoro_cancelled","provider":"kokoro"}
	if text.strip_edges().is_empty() or text.length()>1600:return _result("kokoro_text_invalid","Local speech exceeds its text budget.")
	if jobs.size()>=MAX_PENDING:return _result("kokoro_queue_full","Local speech queue is full.")
	if not _ensure_worker():return _result(last_failure_code if not last_failure_code.is_empty() else "kokoro_unavailable",last_error)
	var request_id:=str(delivery.get("request_id",""))
	if request_id.is_empty() or jobs.has(request_id):return _result("kokoro_request_invalid","Duplicate or missing local request ID.")
	var token:=Crypto.new().generate_random_bytes(16).hex_encode()
	var stem:=directory.path_join(token)
	var request_epoch:=worker_epoch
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
	jobs[request_id]=token
	if not _write(stem+".request.json",JSON.stringify(payload)):
		jobs.erase(request_id)
		return _result("kokoro_input_error","Could not queue local speech.")
	while is_inside_tree() and jobs.get(request_id,"")==token and Time.get_ticks_msec()-now<WAIT_MS:
		var guard: Variant=delivery.get("_valid")
		if guard is Callable and (not guard.is_valid() or not bool(guard.call())):
			cancel_speech_request(request_id)
			break
		if FileAccess.file_exists(stem+".result.json"):
			var response: Variant=JSON.parse_string(FileAccess.get_file_as_string(stem+".result.json"))
			var stream: AudioStreamWAV=null
			if response is Dictionary and response.get("ok",false):
				var f:=FileAccess.open(stem+".wav",FileAccess.READ)
				if f!=null:
					var size:=f.get_length()
					f.close()
					if size<=Player.MAX_WAV_BYTES+128:stream=AudioStreamWAV.load_from_file(stem+".wav")
			jobs.erase(request_id)
			_cleanup(stem)
			if response is Dictionary and not response.get("ok",false):return _result("kokoro_render_failed","Local synthesis could not render this sentence.")
			if not Player.valid_stream(stream):return _result("kokoro_audio_unavailable","Local synthesis did not return valid audio.")
			completed_count+=1
			consecutive_worker_failures=0;last_failure_code="";last_error=""
			last_metrics={"synthesis_ms":response.get("synthesis_ms",0),"audio_ms":response.get("audio_ms",0),"real_time_factor":response.get("real_time_factor",0.),"cpu_ms":response.get("cpu_ms",0),"peak_memory_bytes":response.get("peak_memory_bytes"),"queue_and_render_ms":Time.get_ticks_msec()-now}
			return {"ok":true,"provider":"kokoro","stream":stream,"local_metrics":last_metrics.duplicate()}
		if request_epoch!=worker_epoch or failed or not OS.is_process_running(worker_pid):
			_mark_worker_failed("kokoro_worker_exited","Local Kokoro worker exited before producing speech. A bounded retry can restart it.")
			break
		await get_tree().create_timer(.06,true,false,true).timeout
	if jobs.get(request_id,"")==token:
		cancel_speech_request(request_id)
		if not failed:_mark_worker_failed("kokoro_timeout","Local synthesis timed out; the stalled worker was stopped for recovery.",true)
		return _result(last_failure_code,last_error)
	return {"ok":false,"canceled":true,"code":"kokoro_cancelled","provider":"kokoro"}

func _cleanup(stem: String) -> void:
	for suffix: String in [".request.json",".request.json.tmp",".result.json",".wav",".cancel"]:
		DirAccess.remove_absolute(stem+suffix)

func cancel_speech_request(request_id: String) -> void:
	if fallback_pending.has(request_id) and is_instance_valid(cloud_fallback):cloud_fallback.cancel_speech_request(request_id)
	var token:=str(jobs.get(request_id,""))
	if token.is_empty():return
	jobs.erase(request_id)
	cancelled_count+=1
	var stem:=directory.path_join(token)
	_write(stem+".cancel","1")
	DirAccess.remove_absolute(stem+".request.json")
	DirAccess.remove_absolute(stem+".result.json")
	DirAccess.remove_absolute(stem+".wav")

func diagnostics() -> Dictionary:
	return {"provider":"kokoro","worker_running":worker_pid>0 and OS.is_process_running(worker_pid),"worker_starts":worker_starts,"worker_restarts":worker_restarts,"worker_epoch":worker_epoch,"worker_ready":not directory.is_empty() and FileAccess.file_exists(directory.path_join("ready.json")),"heartbeat_errors":heartbeat_errors,"restart_in_ms":maxi(0,restart_after_ms-Time.get_ticks_msec()),"consecutive_worker_failures":consecutive_worker_failures,"queued":jobs.size(),"completed":completed_count,"cancelled":cancelled_count,"last_error":last_error,"last_failure_code":last_failure_code,"last_metrics":last_metrics,"paid_fallback_enabled":paid_fallback_enabled,"paid_fallback_model":fallback_model(),"paid_fallback_requests":paid_fallback_requests}

func _exit_tree() -> void:
	if is_instance_valid(cloud_fallback):
		for id: String in fallback_pending.keys():cloud_fallback.cancel_speech_request(id)
	fallback_pending.clear()
	if worker_pid>0 and OS.is_process_running(worker_pid):OS.kill(worker_pid)
	_clear_worker_directory()
