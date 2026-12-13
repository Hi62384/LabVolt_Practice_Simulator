extends SceneTree
## Prepared narration boundaries through the actual compiler, Synth scheduler,
## PCM player and Faculty cue callbacks. Synthetic tones, no provider service.
const Speech = preload("res://scripts/campus/academics/character_speech.gd")
const Slide = preload("res://scripts/campus/academics/educational_slide.gd")
const Runtime = preload("res://scripts/campus/academics/lecture_runtime.gd")
const Visuals = preload("res://scripts/campus/academics/classroom_visuals.gd")
const Synth = preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Player = preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Harness = preload("res://tests/campus/academics/test_prepared_presentation_audio_clock.gd")
const ROOM := "presentation_contract"
const CLIP_SECONDS := .08

class Provider extends Node:
	var release_first := false
	var started: Array = []
	var active := 0
	var peak := 0
	func configured() -> bool:return true
	func speak(text: String,_draft: Dictionary,_voice: Variant,delivery: Dictionary) -> Dictionary:
		var index := int(str(delivery.request_id).get_slice("-part-",1).get_slice("-",0))
		started.append({"index":index,"text":text,"priority":delivery.get("local_priority",-1)})
		active+=1;peak=maxi(peak,active)
		while index==0 and not release_first:await get_tree().process_frame
		await get_tree().process_frame
		active-=1
		var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=24000
		var data:=PackedByteArray();data.resize(3840);data.fill(16);wav.data=data
		return {"ok":true,"stream":wav}
	func cancel_speech_request(_id: String) -> void:pass

var checks := 0
var failures: Array[String] = []
var events: Array = []
var published: Array = []
var combined: AudioStreamWAV
var game: Node
var faculty: Node
var player: Node
var activity: Dictionary = {}
var poll_seconds := 0.0

func _initialize() -> void:run.call_deferred()

func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);printerr(message)

func near(actual: float,expected: float,message: String) -> void:
	check(is_finite(actual) and absf(actual-expected)<.00001,message+": got "+str(actual)+", expected "+str(expected))

func _process(delta: float) -> bool:
	if not is_instance_valid(faculty) or activity.is_empty():return false
	poll_seconds+=delta
	if poll_seconds>=.11:
		faculty.sync_presentation_speech(ROOM,activity)
		Visuals.advance(activity,game.lecture_classes._now(),player.has_suspended(ROOM),true)
		poll_seconds=0
	return false

func make_words(count: int) -> Array[String]:
	var result: Array[String]=[]
	for index in count:
		result.append("At checkpoint %d, follow the declared moving marker while this deliberately extended sentence keeps the narration above the old single-render length limit, preserves its exact wording, and gives this visual cue its own independently delivered audio boundary." % (index+1))
	return result

func spec(words: Array) -> Dictionary:
	var scene:={"version":1,"title":"Prepared speech boundary fixture","duration":4.,"parameters":{"gain":[1.,1.,12.]},"objects":[{"id":"marker","type":"circle","x":120.,"y":230.,"radius":25.,"fill":"46dfc1","bindings":{"x":"120+15*t*gain"}},{"id":"clock","type":"value","x":650.,"y":300.,"unit":"s","bindings":{"value":"elapsed"}}],"measurements":[{"id":"elapsed","type":"elapsed","start":0.,"end":4.,"unit":"s"}]}
	var beats: Array=[]
	for index in words.size():
		beats.append({"id":"cue_"+str(index),"narration":words[index],"stage":0,"focus_ids":["demo.marker","demo.clock"],"reveal_ids":["demo"] if index==0 else [],"animation_commands":[{"target":"demo","command":{"op":"play"}}] if index==0 else [{"target":"demo","command":{"op":"parameter","id":"gain","value":index+1}}],"inspection_ms":0})
	return {"title":"Each prepared cue keeps its own audio","layout":"auto","prepared_direct":true,"elements":[{"id":"demo","kind":"animation","scene":scene}],"beats":beats}

func prepare_route(slide: Dictionary,serial: int) -> Dictionary:
	activity={"id":"speech-contract-"+str(serial),"teacher":"mr_bro","course":"ELM253","phase":"lesson","lecture_segment":0,"presentation_beats_seen":{},"question_visual_transaction":{"mode":"presentation","phase":"narrating","reply_serials":[serial]}}
	faculty.owned=activity;game.school.activity=activity
	var prepared:=slide.duplicate(true);prepared.id="speech-contract-"+str(serial);prepared.segment=0
	check(Visuals.prepare_presentation(activity,prepared,game.lecture_classes._now()),"Real presentation playback prepares for serial "+str(serial))
	var options:=Runtime.presentation_speech_options(prepared,prepared.narration)
	options.expect_audio=true;options.character_id="mr_bro";options.conversation_id=activity.id
	return options

func audible_indices(serial: int) -> Array:
	return events.filter(func(event):return event.channel==ROOM and int(event.serial)==serial and event.stage=="part_audible").map(func(event):return int(event.details.index))

func wait_until_finished(serial: int) -> void:
	var deadline:=Time.get_ticks_msec()+8000
	while player.has_utterance(ROOM,serial) and Time.get_ticks_msec()<deadline:await process_frame
	check(not player.has_utterance(ROOM,serial),"Bounded actual PCM run completes for serial "+str(serial))

func run() -> void:
	create_timer(25).timeout.connect(func():printerr("PRESENTATION_SPEECH_CONTRACT timeout");quit(1))
	var words:=make_words(8)
	var text:=" ".join(words)
	check(text.length()>Speech.MAX_PART_TEXT,"Regression exceeds the old total-text split threshold")
	check(Speech.sentence_parts(text,true).size()==6,"Ordinary dialogue retains its existing six-part cap")
	check(" ".join(Speech.sentence_parts(text,true))==text,"Dialogue cap still preserves all original text")
	var prepared_parts:=Speech.presentation_parts(text,words)
	check(prepared_parts==words,"Eight prepared beat boundaries survive the independent contract")
	check(Speech.valid_presentation_parts(prepared_parts,text),"Exact prepared parts are valid")
	check(not Speech.valid_presentation_parts([],text),"Empty explicit parts are rejected")
	check(not Speech.valid_presentation_parts(prepared_parts,text+" Changed."),"Mismatched prepared text is rejected")
	var seventeen:=make_words(17)
	check(Speech.valid_presentation_parts(seventeen," ".join(seventeen)),"Engine-expanded presentations can retain more than sixteen exact cues")
	check(Speech.presentation_parts(" ".join(seventeen),seventeen)==seventeen,"Prepared segmentation retains the seventeenth visual cue exactly")
	check(not Speech.valid_presentation_parts(["x".repeat(1601)],"x".repeat(1601)),"A provider part cannot exceed 1600 characters")
	var compiled:=Slide.compile(spec(words),0)
	check(compiled.get("ok",false),"Eight-beat production compiler accepts the complete narration: "+str(compiled.get("errors",[])))
	if not compiled.get("ok",false):quit(1);return
	check(compiled.get("presentation_parts",[])==prepared_parts,"Compiler stores the exact accepted provider parts")
	check(compiled.part_beats==[0,1,2,3,4,5,6,7],"Every prepared part retains its owning visual beat")
	var options:=Runtime.presentation_speech_options(compiled,text)
	check(options.get("presentation_parts",[])==prepared_parts,"Runtime uses stored compiler boundaries without repartitioning")
	check(options.get("part_pause_ms",[])==[0,0,0,0,0,0,0,0],"Prepared cues add no arbitrary observation delays")
	check(Runtime.presentation_speech_options(compiled,text+" Changed.").is_empty(),"Runtime refuses a changed narration rather than reusing stale boundaries")
	var long_beat:="A long bounded beat "+"keeps this declared marker visible ".repeat(49)+"until the next cue."
	check(long_beat.length()>1600 and long_beat.length()<=1800,"Long single-beat test stays within the authored beat bound")
	var mixed:=words.duplicate();mixed[0]=long_beat
	var mixed_line:=" ".join(mixed)
	var mixed_compiled:=Slide.compile(spec(mixed),0)
	check(mixed_compiled.get("ok",false),"A long beat can use multiple bounded provider parts without crossing its next cue")
	if mixed_compiled.get("ok",false):
		check(mixed_compiled.presentation_parts.size()==9,"One oversized beat splits into two within a nine-part document")
		check(mixed_compiled.part_beats==[0,0,1,2,3,4,5,6,7],"Both subdivisions retain the same original beat")
		check(Speech.valid_presentation_parts(mixed_compiled.presentation_parts,mixed_line),"Long-beat subdivisions preserve all wording and size bounds")
	var too_many: Array=[]
	for index in 49:too_many.append("A bounded cue keeps the declared marker visible.")
	check(Speech.presentation_parts(" ".join(too_many),too_many).is_empty(),"Forty-nine explicit cues exceed the bounded speech contract")
	var rejected:=Slide.compile(spec(too_many),0)
	check(not rejected.get("ok",false),"Compiler refuses a document beyond the bounded visual-cue count")

	game=Harness.Game.new();game.add_child(game.school);game.add_child(game.lecture_classes);root.add_child(game)
	faculty=Harness.Faculty.new();faculty.game=game;game.add_child(faculty)
	var actor:=Node3D.new();root.add_child(actor);faculty.anchor=actor
	player=Player.new();root.add_child(player);faculty.speech_player=player
	player.utterance_lifecycle.connect(faculty._record_speech_lifecycle)
	player.utterance_lifecycle.connect(func(channel,serial,stage,details):events.append({"channel":channel,"serial":serial,"stage":stage,"details":details.duplicate(true)}))
	var provider:=Provider.new();root.add_child(provider)
	var synth:=Synth.new();root.add_child(synth);synth.configure_provider(provider)
	synth.segment_completed.connect(func(channel,serial,_key,stream,status,index,total,part):
		published.append({"index":index,"total":total,"text":part,"status":status,"seconds":stream.get_length() if stream!=null else 0.})
		check(status=="ok" and player.deliver_segment(channel,serial,stream,index,total,part),"Actual Synth segment reaches its exact pending PCM slot "+str(index)))
	synth.completed.connect(func(_channel,_serial,_key,stream,status):
		check(status=="ok" and stream!=null,"Scheduler retains a complete verified cached waveform")
		combined=stream)
	options=prepare_route(compiled,1)
	check(player.accept(ROOM,"Teacher",1,text,3,actor,null,1.,options),"Priority-three supplementary narration accepts all prepared parts")
	var delivery: Dictionary={"voice":"ash","presentation_parts":prepared_parts}
	check(synth.request(ROOM,1,"teacher",text,"prepared-contract",3,delivery)=="queued","Priority-three explicit parts override total-length splitting without lecture_parts")
	var until:=Time.get_ticks_msec()+2000
	while provider.started.size()<2 and Time.get_ticks_msec()<until:await process_frame
	check(provider.started.size()>=2 and provider.peak<=Synth.PART_LOOKAHEAD,"Provider work starts through bounded real lookahead")
	check(published.is_empty() and audible_indices(1).is_empty(),"A queued later result cannot start speech before the held first part")
	check(activity.presentation_beats_seen.is_empty(),"Queued synthesis cannot grant any visual beat credit")
	near(activity.presentation_playbacks.demo.clock,0,"Presentation clock stays frozen until actual consumed PCM")
	provider.release_first=true
	await wait_until_finished(1)
	check(published.map(func(part):return part.index)==[0,1,2,3,4,5,6,7],"Scheduler publishes all eight original indices in order")
	check(published.map(func(part):return part.text)==words,"Provider callbacks preserve exact prepared text")
	check(provider.started.size()==8 and provider.started.all(func(entry):return entry.priority==3),"No extra generation or priority-two workaround was used")
	check(audible_indices(1)==[0,1,2,3,4,5,6,7],"All eight parts produce actual audible lifecycle events once")
	check(activity.presentation_beats_seen.size()==8,"Production Faculty reaches all eight visual cues")
	near(activity.presentation_playbacks.demo.clock,8*CLIP_SECONDS,"Real final audio samples drive the entire prepared animation")
	var first_result: Dictionary=player.presentation_result(ROOM,1)
	check(first_result.get("audio",false),"Synthetic PCM receives actual audio delivery evidence")
	near(float(first_result.get("audio_playback_ms",0))/1000,8*CLIP_SECONDS,"Audio receipt retains exact complete sample duration")
	check(combined!=null and Player.stream_matches_parts(combined,prepared_parts,text),"Combined cache retains compatible boundaries")
	if combined==null:quit(1);return

	# A whole-line or differently split cache can have identical full text but
	# must not erase prepared cues. Rejection preserves the exact pending route.
	var guard:=Player.new();root.add_child(guard)
	var guard_events: Array=[]
	guard.utterance_lifecycle.connect(func(channel,serial,stage,details):guard_events.append({"channel":channel,"serial":serial,"stage":stage,"details":details.duplicate(true)}))
	var whole:=combined.duplicate() as AudioStreamWAV;whole.remove_meta("speech_parts")
	var incompatible:=combined.duplicate() as AudioStreamWAV
	var wrong_texts: Array=[words[0]+" "+words[1]];wrong_texts.append_array(words.slice(2))
	var sizes: Array=[7680]
	for index in 6:sizes.append(3840)
	incompatible.set_meta("speech_parts",{"texts":wrong_texts,"byte_sizes":sizes})
	for pair: Array in [["whole",whole],["different_split",incompatible]]:
		var channel: String="guard_"+str(pair[0])
		var stream: AudioStreamWAV=pair[1]
		check(not Player.stream_matches_parts(stream,prepared_parts,text),channel+" cached boundaries are incompatible")
		check(guard.accept(channel,"Teacher",1,text,3,actor,stream,1.,options),channel+" preserves a waiting utterance instead of discarding narration")
		check(guard.has_pending(channel,1),channel+" still awaits exact prepared chunks")
		check(guard.playback_state(channel,1).get("mode","")=="waiting",channel+" cannot start a whole-line cached waveform")
		check(not guard.deliver_stream(channel,1,stream),channel+" asynchronous incompatible waveform is rejected")
		check(guard.has_pending(channel,1),channel+" rejected delivery does not remove pending parts")
	await create_timer(.1).timeout
	check(not guard_events.any(func(event):return event.stage=="part_audible"),"Rejected caches never emit audible cue receipts")
	guard.clear_session();guard.queue_free()
	check(synth.request("invalid_contract",1,"teacher"," ".join(too_many),"too-many-parts",3,{"voice":"ash","presentation_parts":too_many})=="invalid_presentation_parts","Scheduler rejects oversized explicit contracts before provider work")
	options=prepare_route(compiled,2)
	check(player.accept(ROOM,"Teacher",2,text,3,actor,combined,1.,options),"Matching prepared cache remains reusable")
	await wait_until_finished(2)
	check(audible_indices(2)==[0,1,2,3,4,5,6,7],"Compatible cached audio preserves every actual audible cue")
	check(activity.presentation_beats_seen.size()==8,"Cached route reaches every original Faculty beat")
	near(activity.presentation_playbacks.demo.clock,8*CLIP_SECONDS,"Cached route keeps exact measured animation duration")
	check(player.presentation_result(ROOM,2).get("audio",false),"Compatible cached route completes as audio")
	var report:={"scope":"Controlled provider, real Synth segment callbacks, Godot PCM mixer/player and production Faculty cue lifecycle; Dummy audio, no physical output or live AI/TTS","checks":checks,"failures":failures,"text_characters":text.length(),"prepared_parts":prepared_parts,"part_beats":compiled.part_beats,"long_beat_characters":long_beat.length(),"provider_calls":provider.started,"provider_peak":provider.peak,"published":published,"events":events,"cache_guard_events":guard_events,"faculty_events":faculty.events,"actual_audio_seconds_per_route":8*CLIP_SECONDS,"actual_final_animation_seconds":activity.presentation_playbacks.demo.clock,"result":"PASS" if failures.is_empty() else "FAIL"}
	var output:=OS.get_environment("LABVOLT_PRESENTATION_SPEECH_CONTRACT_OUTPUT")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output.get_base_dir())
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file==null:check(false,"Cannot write speech contract evidence")
		else:file.store_string(JSON.stringify(report,"\t"));file.close()
	player.clear_session();synth.clear_session();activity={}
	player.queue_free();synth.queue_free();provider.queue_free();actor.queue_free();game.queue_free()
	await process_frame;await create_timer(.12).timeout
	print("PRESENTATION_SPEECH_CONTRACT ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," parts=",prepared_parts.size()," chars=",text.length()," audio=",8*CLIP_SECONDS)
	quit(0 if failures.is_empty() else 1)
