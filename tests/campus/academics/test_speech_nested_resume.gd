extends SceneTree
## Native PCM regression for two human questions interrupting the same lesson.
## A single final owner release must survive both answer playback completions.
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
var failures: Array[String]=[]
var events: Array=[]
var speech: Node
var actor: Node3D

func _initialize() -> void:run.call_deferred()
func check(ok: bool,message: String) -> void:
	if not ok:failures.append(message);push_error(message)
func wait_ms(milliseconds: int) -> void:
	var end:=Time.get_ticks_msec()+milliseconds
	while Time.get_ticks_msec()<end:await process_frame
func pcm(seconds: float) -> AudioStreamWAV:
	var clip:=AudioStreamWAV.new();clip.format=AudioStreamWAV.FORMAT_16_BITS;clip.mix_rate=24000
	var bytes:=PackedByteArray();bytes.resize(roundi(seconds*48000));bytes.fill(16);clip.data=bytes
	return clip
func await_serial(serial: int,limit_ms: int=2000) -> bool:
	var end:=Time.get_ticks_msec()+limit_ms
	while Time.get_ticks_msec()<end:
		if speech.playback_state("lesson",serial).get("audible",false) and not speech.playback_state("lesson",serial).get("paused",false):return true
		await process_frame
	return false

func run() -> void:
	create_timer(12).timeout.connect(func():push_error("SPEECH_NESTED_RESUME timeout");quit(1))
	speech=Player.new();root.add_child(speech)
	actor=Node3D.new();root.add_child(actor)
	speech.utterance_lifecycle.connect(func(_room,serial,event,details):
		if event in ["paused","resumed","completed"]:events.append({"serial":serial,"event":event,"details":details.duplicate(true)}))
	check(speech.accept("lesson","Teacher",1,"The original lesson must resume after both answers.",2,actor,pcm(.6)),"Accept original lesson")
	check(await await_serial(1),"Original native PCM becomes audible")
	await wait_ms(70)
	check(speech.pause_for_interruption("lesson"),"First human reserves the lesson channel")
	var frozen:=float(speech.playback_state("lesson",1).part_seconds)
	check(speech.accept("lesson","Teacher",2,"The first answer is waiting for its audio.",3,actor,null,1.,{"expect_audio":true}),"Accept first answer")
	check(speech.pause_for_interruption("lesson"),"Second human reserves the current answer")
	check(speech.accept("lesson","Teacher",3,"The second answer finishes first.",3,actor,pcm(.25)),"Accept second answer")
	check(speech.deliver_stream("lesson",2,pcm(.25)),"First answer receives audio while suspended")
	check(not speech.resume_suspended("lesson"),"Final owner release waits until the current answer finishes")
	check(speech.suspended.lesson.all(func(snapshot):return snapshot.resume_requested),"Final release marks the original lesson as well as the nested answer")
	check(await await_serial(1),"Original lesson automatically resumes after both completed answers")
	check(float(speech.playback_state("lesson",1).part_seconds)>=frozen,"Original audible position is preserved")
	var end:=Time.get_ticks_msec()+2000
	while speech.has_utterance("lesson",1) and Time.get_ticks_msec()<end:await process_frame
	check(not speech.has_suspended("lesson") and speech.presentation_result("lesson",1).get("audio",false),"The nested stack drains and the original completes as actual audio")
	var restored: Array=events.filter(func(event):return event.event=="resumed").map(func(event):return int(event.serial))
	check(restored==[2,1],"Answers and original resume in exact stack order")

	# Higher-priority automatic interruption is a different ownership boundary:
	# popping it must not implicitly release an older manually paused lesson.
	speech.accept("lesson","Teacher",4,"Another independently paused lesson.",2,actor,pcm(.4))
	check(await await_serial(4),"Second original becomes audible")
	speech.pause_for_interruption("lesson")
	speech.accept("lesson","Teacher",5,"A normal response to the current question.",3,actor,pcm(.15))
	speech.accept("lesson","Teacher",6,"A priority interruption of that response.",4,actor,pcm(.15))
	await wait_ms(450)
	check(speech.has_suspended("lesson") and speech.playback_state("lesson",4).get("paused",false),"Automatic priority pop preserves the outer manual pause")
	check(not speech.suspended.lesson.back().resume_requested,"Automatic pop does not create an unauthorized outer resume request")
	check(speech.resume_suspended("lesson"),"Explicit outer owner release still resumes the lesson")
	speech.clear_session();speech.queue_free();actor.queue_free();await process_frame
	print("SPEECH_NESTED_RESUME ","PASS" if failures.is_empty() else "FAIL"," concurrent answers, native PCM, exact original resume and independent manual hold")
	quit(0 if failures.is_empty() else 1)
