extends Node
## Test-only provider bridge for the packaged Piper classroom smoke test.
## Production Faculty still uses its normal provider, scheduler, routes and WAV
## player. This fixture selects the real bundled legacy renderer explicitly;
## it never enables gameplay fallback, authenticates, or sends network requests.
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const MAX_REQUESTS:=Synth.MAX_JOBS
const REQUEST_TIMEOUT_MS:=Synth.TIMEOUT_MS+5000

class Result extends RefCounted:
	signal finished
	var done:=false
	var value: Dictionary={}

signal usage_changed
var enabled:=true
var tts_enabled:=true
var stt_enabled:=false
var live_enabled:=false
var busy:=false
var background_busy:=false
var speech_busy:=false
var model:="local-piper-fixture"
# Compatibility metadata for the unchanged character-delivery builder. The
# actual waveform always comes from Piper's authored character/speaker mapping.
# The installing test retains the original client's selected value.
var tts_model:="gpt-realtime-2.1-mini"
var stt_model:=""
var renderer: Node
var requests: Dictionary={}
var sequence:=0
var closed:=false
var counters:={"requested":0,"completed":0,"failed":0,"cancelled":0,"peak_pending":0}

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	renderer=_make_renderer()
	renderer.name="RealPiperFixtureRenderer"
	renderer.process_mode=Node.PROCESS_MODE_ALWAYS
	add_child(renderer)
	renderer.configure_provider(null,"legacy_offline")
	renderer.completed.connect(_rendered)

func _make_renderer() -> Node:
	return Synth.new()

func configured() -> bool:return not closed
func ready_for_class() -> bool:return false
func verified_for_class() -> bool:return false
func host_allowed() -> bool:return multiplayer.is_server()
func class_connection_status() -> String:return "Local Piper speech fixture; AI classroom services are disabled."
func credential_source() -> String:return "Local Piper fixture; no credentials."

func _fixture_kind() -> String:return "local_real_piper_fixture"

func request_diagnostics() -> Dictionary:
	return {"provider":_fixture_kind(),"live_api":false,"network_requests":0,
		"pending":requests.size(),"totals":counters.duplicate(true)}

func speak(text: String,_draft: Dictionary={},_voice: Variant="alloy",delivery: Dictionary={}) -> Dictionary:
	if closed or not is_inside_tree() or not is_instance_valid(renderer):return _failure("Fixture renderer is closed.")
	var request_id:=str(delivery.get("request_id",""))
	var character_id:=str(delivery.get("character_id",""))
	if request_id.is_empty() or request_id.length()>256 or character_id.is_empty() or character_id.length()>128 or text.is_empty() or text.length()>Player.MAX_TEXT:
		return _failure("Invalid local Piper fixture request.")
	if not bool(delivery.get("ok",true)):return _failure("Character delivery was rejected.")
	if not _guard_valid(delivery):return _failure("Local Piper fixture request was cancelled.",true)
	if requests.has(request_id):return _failure("Duplicate local Piper fixture request ID.")
	if requests.size()>=MAX_REQUESTS:return {"ok":false,"error":"Local Piper fixture queue is full.","code":"queue_full"}
	sequence+=1
	var channel:="local-piper-fixture-%d"%sequence
	var key:="local-piper-fixture-%d"%sequence
	var ticket:=Result.new()
	requests[request_id]={"ticket":ticket,"channel":channel,"serial":sequence,"key":key,
		"started":Time.get_ticks_msec(),"delivery":delivery}
	counters.requested+=1
	counters.peak_pending=maxi(int(counters.peak_pending),requests.size())
	speech_busy=true
	# No tone, prerecorded audio or loader/process adapter is used here. A
	# missing Piper executable/model is a failure, not simulated success.
	var status: String=renderer.request(channel,sequence,character_id,text,key,3 if delivery.get("projection","")=="lecture" else 1)
	if status not in ["queued","duplicate"]:
		_finish(request_id,_failure("Piper renderer: "+status))
	if not ticket.done:await ticket.finished
	return ticket.value

static func _failure(message: String,cancelled:=false) -> Dictionary:
	return {"ok":false,"error":message,"canceled":cancelled,"retryable":false}

static func _guard_valid(delivery: Dictionary) -> bool:
	var guard: Variant=delivery.get("_valid")
	return not guard is Callable or (guard.is_valid() and bool(guard.call()))

func _rendered(channel: String,serial: int,key: String,stream: AudioStreamWAV,status: String) -> void:
	for request_id: String in requests.keys():
		var item: Dictionary=requests[request_id]
		if item.channel!=channel or int(item.serial)!=serial or item.key!=key:continue
		if not _guard_valid(item.delivery):
			_finish(request_id,_failure("Local Piper fixture request was cancelled.",true))
		elif status=="ok" and Player.valid_stream(stream):
			_finish(request_id,{"ok":true,"stream":stream,"fixture":_fixture_kind()})
		else:
			_finish(request_id,_failure("Piper renderer: "+("invalid waveform" if status=="ok" else status),status=="cancelled"))
		return

func _finish(request_id: String,value: Dictionary,cancel_renderer:=false) -> void:
	var item: Dictionary=requests.get(request_id,{})
	if item.is_empty():return
	requests.erase(request_id)
	speech_busy=not requests.is_empty()
	if cancel_renderer and is_instance_valid(renderer):renderer.cancel(str(item.channel))
	var ticket: Result=item.ticket
	ticket.value=value
	ticket.done=true
	var outcome:="completed" if value.get("ok",false) else "cancelled" if value.get("canceled",false) else "failed"
	counters[outcome]=int(counters[outcome])+1
	# Resolve callers before teardown; no coroutine is left awaiting a frame on
	# a freed provider, and late renderer callbacks cannot resurrect a request.
	ticket.finished.emit()

func cancel_speech_request(request_id: String) -> void:
	_finish(request_id,_failure("Local Piper fixture request was cancelled.",true),true)

func _process(_delta: float) -> void:
	for request_id: String in requests.keys():
		var item: Dictionary=requests[request_id]
		if not _guard_valid(item.delivery):cancel_speech_request(request_id)
		elif Time.get_ticks_msec()-int(item.started)>REQUEST_TIMEOUT_MS:
			_finish(request_id,_failure("Local Piper fixture rendering timed out."),true)

func shutdown() -> void:
	closed=true
	for request_id: String in requests.keys():cancel_speech_request(request_id)
	if is_instance_valid(renderer):renderer.clear_session()
	set_process(false)

func _exit_tree() -> void:
	shutdown()
