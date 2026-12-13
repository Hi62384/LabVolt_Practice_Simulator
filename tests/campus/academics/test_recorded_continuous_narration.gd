extends SceneTree
## Production scheduling and spatial playback using a reproducible spoken
## waveform. This is recorded local synthetic speech, not live-provider audio.
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Continuity=preload("res://scripts/campus/academics/speech_continuity.gd")
const FIXTURES:="res://tests/campus/academics/continuous_narration_fixtures/"

class Provider extends Node:
	var stream: AudioStreamWAV
	var inputs: Array=[]
	func configured() -> bool:return true
	func speak(text: String,_draft: Dictionary,_voice: Variant,delivery: Dictionary) -> Dictionary:
		inputs.append({"text":text,"speed":delivery.get("speed",1.)})
		await get_tree().process_frame
		return {"ok":true,"stream":stream.duplicate()}
	func cancel_speech_request(_id: String) -> void:pass

var checks:=0
var failures: Array[String]=[]
var parts: Dictionary={}
var combined: AudioStreamWAV
var events: Array=[]
var native_ids: Array=[]

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)
func until(predicate: Callable,seconds:=12.) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.)
	while not predicate.call() and Time.get_ticks_msec()<deadline:await process_frame
	return bool(predicate.call())

func run() -> void:
	create_timer(25.).timeout.connect(func():push_error("Recorded narration timed out");quit(1))
	var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(FIXTURES+"manifest.json"))
	var path:=FIXTURES+str(manifest.file)
	var bytes:=FileAccess.get_file_as_bytes(path)
	check(FileAccess.get_sha256(path)==str(manifest.sha256),"Recorded spoken fixture matches its reproducible source manifest")
	check(bytes.size()==44+int(manifest.frame_count)*2 and bytes.slice(0,4).get_string_from_ascii()=="RIFF" and bytes.slice(36,40).get_string_from_ascii()=="data","Spoken fixture has the declared complete PCM waveform")
	var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000;wav.data=bytes.slice(44)
	check(absf(wav.get_length()-float(manifest.duration_seconds))<.00001 and wav.get_length()>5.,"Spoken fixture has realistic measured sentence duration")
	var provider:=Provider.new();provider.stream=wav;root.add_child(provider)
	var synth:=Synth.new();root.add_child(synth);synth.configure_provider(provider)
	var player:=Player.new();root.add_child(player)
	var actor:=Node3D.new();root.add_child(actor)
	var camera:=Camera3D.new();actor.add_child(camera);camera.current=true
	player.utterance_lifecycle.connect(func(channel,_serial,event,details):
		if channel!="recorded":return
		events.append({"event":event,"details":details.duplicate(true)})
		if event=="part_started" and player.active.has(channel):native_ids.append(player.active[channel].player.get_instance_id()))
	synth.segment_completed.connect(func(channel,serial,_key,stream,status,index,total,text):
		check(status=="ok" and stream!=null,"Recorded speech supplies every existing visual cue slot")
		if stream==null:return
		parts[index]={"stream":stream,"text":text}
		check(player.deliver_segment(channel,serial,stream,index,total,text),"Recorded cue receipts reach production native playback"))
	synth.completed.connect(func(_channel,_serial,_key,stream,status):
		check(status=="ok" and stream!=null,"Recorded synthesis retains a reusable complete waveform")
		combined=stream)
	var text:=str(manifest.text)
	var expected: Array=manifest.visual_parts
	var options:={"presentation_parts":expected,"part_pause_ms":[0,0,0],"continuous_narration":true,"expect_audio":true,"speed":1.}
	check(player.accept("recorded","Teacher",1,text,2,actor,null,2.,options),"Realistic spoken narration enters the production cue lifecycle")
	check(synth.request("recorded",1,"teacher",text,"recorded-continuity",2,options)=="queued","One continuous spoken request is scheduled")
	check(await until(func():return player.active.has("recorded")),"Realistic speech starts after the complete continuous group is prepared")
	check(provider.inputs==[{"text":text,"speed":1.}],"Every narration word is supplied once at neutral synthesis speed")
	check(await until(func():return not player.has_utterance("recorded",1)),"The entire recorded utterance reaches native completion")
	var result: Dictionary=player.presentation_result("recorded",1)
	check(result.get("audio",false) and absf(float(result.get("audio_playback_ms",0.))-wav.get_length()*500.)<.1,"Playback credits measured PCM duration with rate applied once")
	check(combined!=null and combined.data.size()==wav.data.size() and is_equal_approx(combined.get_length(),wav.get_length()),"Synthesis normalization and cue transport preserve every frame and natural sentence pause")
	check(native_ids.size()==3 and native_ids.all(func(id):return id==native_ids[0]),"Three visual cues play through one uninterrupted native speech source")
	check(events.filter(func(row):return row.event=="part_completed").map(func(row):return int(row.details.index))==[0,1,2],"Realistic speech finishes each visual cue exactly once in order")
	var metadata: Dictionary=parts[0].stream.get_meta(Continuity.META)
	check(metadata.alignment_source=="measured_utterance_estimated_cues" and metadata.transcript_verification=="unavailable","Recorded speech does not fabricate provider timing or transcript verification")
	var reconstructed:=PackedByteArray()
	for index in 3:reconstructed.append_array(parts[index].stream.data)
	check(reconstructed==combined.data,"Cue partitions reconstruct the exact complete normalized recording without loss or repetition")
	player.clear_session();synth.clear_session();player.queue_free();synth.queue_free();provider.queue_free();actor.queue_free()
	await process_frame;await process_frame
	print("RECORDED_CONTINUOUS_NARRATION ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," local recorded synthetic speech; live provider and transcript accuracy unverified")
	quit(0 if failures.is_empty() else 1)
