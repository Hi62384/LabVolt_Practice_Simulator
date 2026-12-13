extends SceneTree
## Exact user-tested meter ZIP, real import/compiler/synth/player, loopback PCM.
## Independent synthetic clip durations deliberately defeat text-length timing.
const Client=preload("res://scripts/campus/ai/host_openai_client.gd")
const Playback=preload("res://scripts/campus/academics/animation_world_playback.gd")
const Diagnostics=preload("res://scripts/campus/academics/animation_world_diagnostics.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Transcript=preload("res://scripts/campus/ai/speech_transcript.gd")
const PACKAGE="res://tests/animation_world/fixtures/manual_meter_v6.zip"
const FAILED_TEXT="This test deliberately fails once."
var checks:=0
var failures: Array[String]=[]
var endpoint:=""
var client: Node
var player: Node

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func until(predicate: Callable,seconds:=12.) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.)
	while not predicate.call() and Time.get_ticks_msec()<deadline:await process_frame
	return bool(predicate.call())

func requests() -> Array:
	var http:=HTTPRequest.new()
	root.add_child(http)
	http.timeout=5.
	if http.request(endpoint+"/fixture/requests",["Authorization: Bearer sk-test-12345678901234567890"])!=OK:
		check(false,"Request log transport starts");http.queue_free();return []
	var response: Array=await http.request_completed
	http.queue_free()
	if response[1]!=200:check(false,"Request log transport succeeds");return []
	return JSON.parse_string(response[3].get_string_from_utf8()).requests

func expected_duration(text: String) -> float:
	if text.begins_with("Think of the voltmeter as a measuring device"):return 1.5
	if text.begins_with("Both branches connect to the same two points"):return .3
	return .6

func scene_clock() -> float:
	var players: Dictionary=player.activity.get("presentation_playbacks",{})
	return float(players.visual.clock) if players.has("visual") else 0.

func finished_parts() -> Array:
	var report: Dictionary=player.report_snapshot()
	return report.outcomes.filter(func(row):return row.event=="part_finished").map(func(row):return int(row.details.part))

func run() -> void:
	create_timer(95.).timeout.connect(func():push_error("Imported speech synchronization timed out");quit(1))
	endpoint="http://127.0.0.1:%s/v1"%OS.get_environment("LABVOLT_OPENAI_FIXTURE_PORT")
	client=Client.new();root.add_child(client)
	check(client.set_local_test_endpoint(endpoint) and client.set_session_key("sk-test-12345678901234567890"),"Isolated HTTP provider configured")
	client.configure("gpt-5.4-mini",64,"low",true)
	client.tts_model="gpt-4o-mini-tts";client.tts_enabled=true
	player=Playback.new();root.add_child(player);player.configure(client)
	var imported:=Diagnostics.import_package(ProjectSettings.globalize_path(PACKAGE))
	check(imported.get("ok",false) and imported.get("items",[]).size()==1,"Exact user-tested meter ZIP imports and compiles: "+str(imported.get("errors",[])))
	if imported.get("items",[]).size()!=1:await finish();return
	var items: Array=imported.items
	var document: Dictionary=items[0].slide_document
	var parts: Array=document.presentation_parts
	check(document.beats.size()==11 and parts.size()>=11 and " ".join(parts)==items[0].narration,"All eleven teaching beats retain exact original narration")
	var before: int=(await requests()).size()
	check(player.start(items,1.25,true),"Explicit imported speech starts preparing")
	await create_timer(.10).timeout
	check(player.speech_preparation_pending() and not player.audio.playing and is_zero_approx(scene_clock()),"Delayed preparation cannot move the visuals or play partial audio")
	check(await until(func():return player.state=="playing" or player.state=="failed",20.),"All independent speech receipts resolve")
	if player.state!="playing":check(false,"Narrated meter lesson is playable: "+str(player.report_snapshot()));await finish();return
	var expected_total:=0.
	var manifest: Dictionary=player._manifest[0]
	var joined: AudioStreamWAV=manifest.receipts[0].stream
	for index in parts.size():
		var receipt: Dictionary=manifest.receipts[index]
		var duration:=expected_duration(str(parts[index]))
		check(absf(float(receipt.duration)-duration)<.002,"Actual measured duration for cue "+str(index))
		check(absf(float(receipt.stream_offset)-expected_total)<.002,"Exact PCM offset for cue "+str(index))
		check(receipt.stream==joined and int(receipt.utterance)==0,"Compatible cues share a single continuous PCM stream")
		expected_total+=duration
	check(absf(joined.get_length()-expected_total)<.002 and absf(player.timeline_duration()-expected_total)<.002,"Timeline length equals actual joined PCM, not the authored visual duration")
	var prepared_requests: Array=(await requests()).slice(before)
	var actual_inputs: Array=prepared_requests.map(func(row):return str(row.body.get("input","")))
	var expected_inputs: Array=parts.map(func(value):return Transcript.spoken_form(str(value)))
	actual_inputs.sort();expected_inputs.sort()
	check(prepared_requests.size()==parts.size() and prepared_requests.all(func(row):return row.path=="/v1/audio/speech") and actual_inputs==expected_inputs,"Every original cue renders once, with no text or review requests")
	check(await until(func():return player.part_index>=1,4.),"Native audio reaches the second cue")
	player.pause()
	var frozen_position: float=player.timeline_position()
	var frozen_scene:=scene_clock()
	await create_timer(.15).timeout
	check(is_equal_approx(player.timeline_position(),frozen_position) and is_equal_approx(scene_clock(),frozen_scene),"Pause freezes both actual PCM clock and animation")
	player.resume()
	check(await until(func():return player.state=="completed" or player.state=="failed",20.),"All meter narration resolves")
	var report: Dictionary=player.report_snapshot()
	check(player.state=="completed" and report.caption_parts==0 and report.audio_stream_starts==1 and absf(float(report.completed_audio_seconds)-expected_total)<.01,"All measured cues play in one continuous stream without silent fallback")
	check(finished_parts()==range(parts.size()),"Every narration part finishes in exact order once")
	check(absf(scene_clock()-55.)<.02 and report.validation.evidence.cue_alignment=="independent_pcm_boundaries","Meter storyboard reaches its authored final time with measured cue boundaries")
	var count_before: int=(await requests()).size()
	# Replaying and navigating the prepared waveform must not re-synthesize.
	check(player.seek(float(manifest.durations[0])*.5) and player.state=="paused","Prepared speech can seek back into a cue")
	check(player.replay_prepared(),"Prepared waveform can replay")
	check(await until(func():return player.state=="playing",2.),"Prepared playback starts")
	check((await requests()).size()==count_before,"Seeking and replay make no provider calls")
	player.stop()
	# A missing middle sentence is a preparation failure, not a caption
	# interval that allows the lesson to advance silently.
	var source: Dictionary=imported.animation.scenes[0].source.duplicate(true)
	source.beats[5].narration=FAILED_TEXT
	var altered:=Slide.compile(source,0)
	check(altered.get("ok",false),"Failure-injection variant compiles: "+str(altered.get("errors",[])))
	if not altered.get("ok",false):await finish();return
	var changed: Array=[{"slide_document":altered,"narration":altered.narration}]
	check(player.start(changed,1.25,true),"Missing-cue test starts preparation")
	check(await until(func():return player.state=="failed" or player.state=="completed",20.),"Failed cue produces a terminal result")
	report=player.report_snapshot()
	check(player.state=="failed" and report.audio_stream_starts==0 and report.caption_parts==0 and is_zero_approx(player.timeline_duration()),"Missing speech blocks all narrated playback without advancing through captions")
	check(report.outcomes.any(func(row):return row.event=="speech_preparation_blocked") and report.validation.status=="failed","Debug report identifies the blocked audio preparation")
	var retry_before: int=(await requests()).size()
	check(player.start(changed,1.25,true),"Explicit retry starts")
	check(await until(func():return player.state=="playing" or player.state=="failed",20.),"Retry resolves")
	var retry_requests: Array=(await requests()).slice(retry_before)
	check(player.state=="playing" and retry_requests.size()==1 and retry_requests[0].body.input==FAILED_TEXT,"Retry renders only the missing cue; successful cues are cached")
	if player.state=="playing":
		# stop() on the AudioStreamPlayer does not emit native finished.
		# Unexpected interruption must not be mistaken for a completed cue.
		var interrupted_part: int=player.part_index
		var interrupted_clock:=scene_clock()
		player.audio.stop()
		await create_timer(.15).timeout
		check(player.part_index==interrupted_part and is_equal_approx(scene_clock(),interrupted_clock),"A stopped audio device holds the current visual cue")
		check(await until(func():return player.state=="failed",4.),"Unexpected native audio interruption surfaces a recoverable error")
		check(player.part_index==interrupted_part and player.report_snapshot().caption_parts==0,"Interrupted audio never silently advances to a later cue")
	await finish()

func finish() -> void:
	if is_instance_valid(player):player.queue_free()
	if is_instance_valid(client):client.queue_free()
	await process_frame;await process_frame
	print("ANIMATION_WORLD_IMPORTED_SPEECH_SYNC ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
