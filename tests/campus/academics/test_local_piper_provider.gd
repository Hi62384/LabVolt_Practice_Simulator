extends SceneTree
## Component contract only: the controlled renderer below is not real speech.
## Windows test_live_classroom_teachers uses the default real Piper renderer.
const LocalProvider=preload("res://tests/campus/academics/local_piper_provider.gd")
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Faculty=preload("res://scripts/campus/academics/faculty.gd")
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")

class ControlledRenderer extends Node:
	signal completed(channel: String,serial: int,key: String,stream: AudioStreamWAV,status: String)
	var selected_mode:=""
	var selected_provider: Node
	var accepted: Array[Dictionary]=[]
	var pending: Dictionary={}
	var cancellations: Array[String]=[]
	var immediate_status:="queued"
	var clears:=0
	func configure_provider(client: Node,mode: String) -> void:
		selected_provider=client;selected_mode=mode
	func request(channel: String,serial: int,id: String,text: String,key: String,priority: int) -> String:
		accepted.append({"channel":channel,"serial":serial,"id":id,"text":text,"key":key,"priority":priority})
		if immediate_status=="queued":pending[channel]=accepted[-1]
		return immediate_status
	func finish(item: Dictionary,stream: AudioStreamWAV,status: String="ok") -> void:
		pending.erase(item.channel)
		completed.emit(str(item.channel),int(item.serial),str(item.key),stream,status)
	func cancel(channel: String) -> void:
		cancellations.append(channel)
		var item: Dictionary=pending.get(channel,{})
		if not item.is_empty():finish(item,null,"cancelled")
	func clear_session() -> void:
		clears+=1
		for channel: String in pending.keys():cancel(channel)

class ControlledProvider extends LocalProvider:
	func _make_renderer() -> Node:return ControlledRenderer.new()
	func _fixture_kind() -> String:return "controlled_component_waveform"

class TestGame extends Node:
	var host_openai: Node

var checks:=0
var results: Dictionary={}
var events: Array[Dictionary]=[]

func _initialize() -> void:
	create_timer(20.).timeout.connect(func():push_error("LOCAL_PIPER_PROVIDER TIMEOUT");quit(1))
	call_deferred("run")

func check(value: bool,message: String) -> void:
	checks+=1
	assert(value,message)

func delivery(request_id: String,character_id:="mr_bro") -> Dictionary:
	var value:=Characters.speech(Characters.teacher(character_id),"gpt-realtime-2.1-mini",3)
	value.request_id=request_id
	return value

func collect(provider: Node,text: String,details: Dictionary,tag: String) -> void:
	results[tag]=await provider.speak(text,{},details.get("voice","alloy"),details)

func wave() -> AudioStreamWAV:
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000
	var bytes:=PackedByteArray();bytes.resize(3200)
	for index in 1600:bytes.encode_s16(index*2,1200 if index%2 else -1200)
	wav.data=bytes
	return wav

func frames(count:=3) -> void:
	for frame in count:await process_frame

func run() -> void:
	# Default construction must use the real production legacy renderer with
	# every process/profile/audio adapter disabled. Do not synthesize on Linux.
	var real:=LocalProvider.new();root.add_child(real)
	check(real.renderer.get_script()==Synth,"Default fixture uses the production Piper renderer.")
	check(real.renderer.legacy_enabled and real.renderer.provider==null,"Piper is explicitly selected without a cloud provider.")
	for field in ["launch_adapter","running_adapter","kill_adapter","load_adapter","profile_adapter","model_adapter"]:
		check(not (real.renderer.get(field) as Callable).is_valid(),"Default renderer cannot synthesize a fake success: "+field)
	check(real.configured() and real.tts_enabled and real.enabled,"Only speech availability is enabled.")
	check(not real.ready_for_class() and not real.verified_for_class(),"The bridge must never claim real AI class readiness.")
	check(not real.stt_enabled and not real.live_enabled,"Microphone and live API services remain disabled.")
	for method in ["respond_character","respond_class_plan","respond_lecture_content","transcribe_wav","generate_character_dossier","configure"]:
		check(not real.has_method(method),"The local fixture has no text/auth/network service: "+method)
	check(real.get_child_count()==1 and not real.renderer is HTTPRequest,"Only the local renderer is installed.")
	check(real.request_diagnostics().network_requests==0,"The fixture cannot report live API usage.")
	real.shutdown();check(not real.configured() and real.requests.is_empty(),"Empty shutdown closes speech availability.")
	real.queue_free();await frames()

	var provider:=ControlledProvider.new();root.add_child(provider)
	var renderer: ControlledRenderer=provider.renderer
	check(renderer.selected_mode=="legacy_offline" and renderer.selected_provider==null,"Controlled component uses the same explicit local selection contract.")
	var game:=TestGame.new();var faculty:=Faculty.new();var ordinary:=Client.new()
	faculty.game=game;game.host_openai=ordinary
	check(not faculty._uses_class_voice(),"Default unconfigured gameplay still has no automatic Piper fallback.")
	game.host_openai=provider
	check(faculty._uses_class_voice() and not provider.ready_for_class(),"The fixture opens the existing Faculty speech gate without enabling AI lessons.")

	var first:=delivery("first");var second:=delivery("second","ms_clocks")
	check(first.ok and second.ok,"Existing character deliveries remain compatible.")
	collect(provider,"Current is measured in amperes.",first,"first")
	collect(provider,"Voltage is measured in volts.",second,"second")
	check(provider.requests.size()==2 and provider.speech_busy,"Concurrent requests remain separately pending.")
	check(renderer.accepted[0].id=="mr_bro" and renderer.accepted[1].id=="ms_clocks","Real Piper selection receives the original character IDs.")
	check(renderer.accepted[0].text=="Current is measured in amperes." and renderer.accepted[1].text=="Voltage is measured in volts.","Authoritative spoken words are unchanged.")
	check(renderer.accepted[0].priority==3 and renderer.accepted[0].channel!=renderer.accepted[1].channel,"Projection and unique cancellation channels are preserved.")
	var wav:=wave();var item: Dictionary=renderer.accepted[0]
	renderer.completed.emit(item.channel,item.serial+1,item.key,wav,"ok")
	renderer.completed.emit(item.channel,item.serial,item.key+"-stale",wav,"ok")
	check(results.is_empty(),"Wrong serials/keys cannot satisfy another pending request.")
	renderer.finish(renderer.accepted[1],wav)
	check(results.has("second") and not results.has("first") and results.second.stream==wav,"Out-of-order callbacks return the exact requested waveform only.")
	renderer.finish(item,wav)
	check(results.first.ok and results.first.stream==wav and provider.requests.is_empty() and not provider.speech_busy,"Valid completion drains both requests.")
	check(provider.request_diagnostics().totals.completed==2,"Diagnostics count genuine backend completions only.")

	var before:=renderer.accepted.size()
	for details in [{},delivery(""),delivery("missing-character","")]:
		var rejected: Dictionary=await provider.speak("Text",{},"alloy",details)
		check(not rejected.ok,"Missing request/character identity is rejected.")
	check(renderer.accepted.size()==before,"Invalid requests never enter a renderer.")
	var rejected_delivery:=delivery("bad-delivery");rejected_delivery.ok=false
	check(not (await provider.speak("Text",{},"alloy",rejected_delivery)).ok,"Rejected character delivery cannot render.")
	var guarded:=delivery("guard-before");guarded._valid=func():return false
	check((await provider.speak("Text",{},"alloy",guarded)).canceled,"Already-invalid request guards cancel without rendering.")

	collect(provider,"Await explicit cancellation.",delivery("cancel"),"cancel")
	var cancelled_item: Dictionary=renderer.accepted[-1]
	provider.cancel_speech_request("cancel")
	check(results.cancel.canceled and renderer.pending.is_empty(),"Explicit cancellation wakes the caller and cancels its exact renderer job.")
	var completed_before: int=provider.counters.completed
	renderer.completed.emit(cancelled_item.channel,cancelled_item.serial,cancelled_item.key,wav,"ok")
	check(results.cancel.canceled and int(provider.counters.completed)==completed_before,"Late audio cannot replace a cancellation.")
	var allowed:={"value":true};guarded=delivery("guard-running");guarded._valid=func():return allowed.value
	collect(provider,"Cancel after admission.",guarded,"guard-running")
	allowed.value=false;provider._process(0.)
	check(results["guard-running"].canceled and renderer.pending.is_empty(),"Guards remain authoritative during rendering.")
	collect(provider,"Timeout cleanup.",delivery("timeout"),"timeout")
	provider.requests.timeout.started=Time.get_ticks_msec()-LocalProvider.REQUEST_TIMEOUT_MS-1
	provider._process(0.)
	check(not results.timeout.ok and "timed out" in results.timeout.error and renderer.pending.is_empty(),"Timeout cancels the local process without manufacturing audio.")

	renderer.immediate_status="unavailable"
	check(not (await provider.speak("Missing model.",{},"alloy",delivery("missing-model"))).ok,"Immediate renderer failure returns failure.")
	renderer.immediate_status="queued"
	collect(provider,"Bad output.",delivery("bad-wave"),"bad-wave")
	renderer.finish(renderer.accepted[-1],AudioStreamWAV.new())
	check(not results["bad-wave"].ok and not results["bad-wave"].has("stream"),"A success status with an invalid WAV is rejected.")
	collect(provider,"Missing executable.",delivery("missing-engine"),"missing-engine")
	renderer.finish(renderer.accepted[-1],null,"engine_unavailable")
	check(not results["missing-engine"].ok,"Unavailable Piper never falls back to a tone.")

	for index in LocalProvider.MAX_REQUESTS:
		collect(provider,"Bounded pending work.",delivery("pending-%d"%index),"pending-%d"%index)
	check(provider.requests.size()==LocalProvider.MAX_REQUESTS,"The local queue is bounded by the actual legacy renderer capacity.")
	check(not (await provider.speak("Duplicate",{},"alloy",delivery("pending-0"))).ok,"Duplicate provider IDs do not steal pending results.")
	check((await provider.speak("Overflow",{},"alloy",delivery("overflow"))).code=="queue_full","Queue saturation is explicit and retryable by the existing scheduler.")
	provider.shutdown()
	for index in LocalProvider.MAX_REQUESTS:check(results["pending-%d"%index].canceled,"Shutdown resolves every pending caller.")
	check(renderer.pending.is_empty() and provider.requests.is_empty() and not provider.speech_busy,"Shutdown drains jobs before fixture teardown.")
	check(not faculty._uses_class_voice(),"Closing the fixture closes the unchanged Faculty speech gate.")
	check(not (await provider.speak("Closed",{},"alloy",delivery("closed"))).ok,"Closed fixtures reject later synthesis.")
	provider.queue_free();ordinary.free();faculty.free();game.free();await frames()

	# Exercise the real outer provider scheduler around the controlled legacy
	# renderer. It must still validate/mix/deliver and cancel via ordinary APIs.
	provider=ControlledProvider.new();root.add_child(provider);renderer=provider.renderer
	var scheduler:=Synth.new();root.add_child(scheduler);scheduler.configure_provider(provider)
	scheduler.completed.connect(func(channel,serial,key,stream,status):events.append({"channel":channel,"serial":serial,"key":key,"stream":stream,"status":status}))
	check(scheduler.request("room",1,"mr_bro","One authoritative statement.","outer-ok",3,delivery("unused"))=="queued","Ordinary provider request is accepted.")
	await frames()
	check(renderer.accepted.size()==1 and renderer.accepted[0].id=="mr_bro","The normal outer scheduler dispatches through the local provider.")
	renderer.finish(renderer.accepted[0],wav);await frames()
	check(events.size()==1 and events[0].status=="ok" and Player.valid_stream(events[0].stream),"The unchanged outer scheduler validates and delivers the backend waveform.")
	check(not scheduler.legacy_enabled and scheduler.active.is_empty(),"Faculty's outer scheduler never switches itself into legacy fallback mode.")
	check(scheduler.request("room",2,"mr_bro","A cancelled statement.","outer-cancel",3,delivery("unused"))=="queued","A later outer request is admitted normally.")
	await frames();scheduler.cancel_utterance("room",2);await frames()
	check(events.size()==2 and events[-1].status=="cancelled" and renderer.pending.is_empty() and provider.requests.is_empty(),"Production scheduler cancellation propagates through both layers without late playback.")
	scheduler.clear_session();provider.shutdown();scheduler.queue_free();provider.queue_free();await frames()
	# Freeing the fixture with pending work must synchronously wake callers;
	# no await resumes on a deleted provider and no child job remains alive.
	provider=ControlledProvider.new();root.add_child(provider)
	collect(provider,"Exit cleanup.",delivery("exit"),"exit")
	provider.queue_free();await frames()
	check(results.exit.canceled,"Tree teardown resolves unfinished calls.")
	print("LOCAL_PIPER_PROVIDER PASS (",checks," checks; controlled component waveform only, no real speech/API/Main)")
	quit()
