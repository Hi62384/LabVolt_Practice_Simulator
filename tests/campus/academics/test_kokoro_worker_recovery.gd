extends SceneTree
## Real process/spool lifecycle with deterministic PCM; no speech model or API.
const Provider=preload("res://scripts/campus/academics/kokoro_speech_provider.gd")
const Profiles=preload("res://scripts/campus/academics/kokoro_voice_profiles.gd")

class FixtureProvider extends Provider:
	var fixture_paths: Dictionary={}
	func _paths_for_worker() -> Dictionary:return fixture_paths

var failures: Array[String]=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,message: String) -> void:
	if not ok:failures.append(message);push_error(message)

func run() -> void:
	create_timer(15.,true,false,true).timeout.connect(func():push_error("KOKORO_WORKER_RECOVERY timeout");quit(1))
	var python:=OS.get_environment("LABVOLT_TEST_PYTHON")
	if python.is_empty() and OS.get_name()=="Linux":python="/usr/bin/python3"
	if python.is_empty() or not FileAccess.file_exists(python):
		print("KOKORO_WORKER_RECOVERY SKIP: set LABVOLT_TEST_PYTHON to an installed Python executable")
		quit(2);return
	var provider:=FixtureProvider.new();root.add_child(provider)
	var delivery:={"ok":true,"provider":"kokoro","model":Profiles.MODEL,"request_id":"","local_voice":{"base":"am_onyx","secondary":"am_michael","mix":.2,"lang":"en-us"}}
	delivery.request_id="before-install"
	var missing: Dictionary=await provider.speak("Before installation.",{},"am_onyx",delivery)
	check(missing.get("code","")=="kokoro_unavailable","Missing optional runtime is reported without cloud fallback.")
	provider.fixture_paths={"python":python,"worker":ProjectSettings.globalize_path("res://tests/campus/academics/kokoro_worker_fixture.py"),"model":"fixture-model","voices":"fixture-voices"}
	while Time.get_ticks_msec()<=provider.restart_after_ms:await process_frame
	for index in 5:
		delivery.request_id="healthy-%d"%index
		var result: Dictionary=await provider.speak("A complete spoken sentence.",{},"am_onyx",delivery)
		check(result.get("ok",false),"Repeated local interactions must leave a reusable healthy worker.")
	check(provider.completed_count==5 and provider.worker_starts==1,"Five interactions reuse one worker without filling the pending queue.")
	delivery.request_id="crash"
	var crashed: Dictionary=await provider.speak("Fixture crash.",{},"am_onyx",delivery)
	check(crashed.get("code","")=="kokoro_worker_exited" and crashed.get("retryable",false),"Unexpected child-process exit is a classified recoverable failure.")
	check(provider.jobs.is_empty(),"An exited worker releases every pending request ownership slot.")
	while Time.get_ticks_msec()<=provider.restart_after_ms:await process_frame
	delivery.request_id="recovered"
	var recovered: Dictionary=await provider.speak("The next answer still speaks.",{},"am_onyx",delivery)
	check(recovered.get("ok",false) and provider.worker_restarts==1,"The next answer restarts the dead worker without restarting the game.")
	check(provider.diagnostics().paid_fallback_requests==0,"Local recovery never invokes paid cloud speech.")
	var heartbeat:=provider.heartbeat_at
	paused=true
	await create_timer(1.15,true,false,true).timeout
	paused=false
	check(provider.heartbeat_at>heartbeat and provider.process_mode==Node.PROCESS_MODE_ALWAYS,"Opening a paused inspector must not stop the child-process heartbeat.")
	var diagnostics: Dictionary=provider.diagnostics()
	provider.queue_free();await process_frame
	print("KOKORO_WORKER_RECOVERY ","PASS" if failures.is_empty() else "FAIL"," ",JSON.stringify(diagnostics))
	quit(0 if failures.is_empty() else 1)
