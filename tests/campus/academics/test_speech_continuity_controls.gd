extends SceneTree
## Actual spatial PCM clocks with authored tone fixtures. This verifies cue,
## caption and control behavior; it makes no real speech-quality claim.
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Continuity=preload("res://scripts/campus/academics/speech_continuity.gd")
const PARTS:=[
	"The first step introduces the wheel and its attached axle. Follow their shared center as the wheel starts to turn. This deliberately long visual cue contains several readable subtitle pages, so showing a page from a different point in the utterance can be detected.",
	"The next step follows a fixed mark on the rotating wheel. Its distance from the center remains unchanged through the motion. The axle follows the same turn and keeps its attachment, while the explanation continues at the chosen speed without a new voice request.",
	"The final step compares both objects at the end of the turn. The marks return together to their original positions. The final result stays visible while the teacher finishes explaining what the synchronized motion tells us about the attached wheel and axle."
]
var checks:=0
var failures: Array[String]=[]
var player: Node
var actor: Node3D

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)
func until(predicate: Callable,seconds:=5.) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.)
	while not predicate.call() and Time.get_ticks_msec()<deadline:await process_frame
	return bool(predicate.call())

func waveform() -> AudioStreamWAV:
	var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000
	var data:=PackedByteArray();data.resize(57600)
	for index in 28800:data.encode_s16(index*2,roundi(sin(float(index)*TAU*180./16000.)*1000.))
	wav.data=data
	var pieces:=Continuity.split(wav,PARTS,0,3)
	var sizes: Array=[]
	for index in 3:sizes.append(pieces[index].stream.data.size())
	wav.set_meta("speech_parts",{"texts":PARTS.duplicate(),"byte_sizes":sizes,"continuous_groups":[pieces[0].stream.get_meta(Continuity.META)]})
	return wav

func run() -> void:
	create_timer(30.).timeout.connect(func():push_error("Continuous speech controls timed out");quit(1))
	actor=Node3D.new();root.add_child(actor)
	var camera:=Camera3D.new();actor.add_child(camera);camera.current=true
	player=Player.new();root.add_child(player)
	var wav:=waveform()
	var text:=" ".join(PARTS)
	var options:={"presentation_parts":PARTS.duplicate(),"part_pause_ms":[0,0,0],"authoritative_audio":true,"expect_audio":true}
	check(player.accept("controls","Teacher",1,text,2,actor,wav,.5,options),"Continuous cached speech accepts slow native playback")
	check(await until(func():return int(player.playback_state("controls",1).get("part_index",-1))==2 and float(player.playback_state("controls",1).get("part_seconds",0.))>.06),"Controls exercise a later cue inside the same audio source")
	var before: Dictionary=player.playback_state("controls",1)
	paused=true
	player.set_simulation_paused(true)
	var frozen: Dictionary=player.playback_state("controls",1)
	check(frozen.paused and absf(float(frozen.part_seconds)-float(before.part_seconds))<.05 and float(frozen.part_seconds)<float(frozen.part_duration_seconds)*.2,"Global pause stores cue-local audio time, not the whole utterance cursor")
	await create_timer(.12).timeout
	check(is_equal_approx(float(player.playback_state("controls",1).part_seconds),float(frozen.part_seconds)),"Paused later-cue speech and visuals cannot advance")
	player.configure(true,false);player.configure(true,true)
	check(player.subtitles.has("controls") and player.subtitles.controls.pages.size()>1 and int(player.subtitles.controls.page)==0,"Restoring captions selects the current cue's first page instead of the utterance's last page")
	paused=false
	player.set_simulation_paused(false)
	check(await until(func():return float(player.playback_state("controls",1).get("part_seconds",0.))>float(frozen.part_seconds)+.06),"Global resume continues from the frozen cue without skipping it")
	before=player.playback_state("controls",1)
	player.configure(false,true)
	var muted: Dictionary=player.playback_state("controls",1)
	check(muted.mode=="virtual_audio" and int(muted.part_index)==2 and absf(float(muted.part_seconds)-float(before.part_seconds))<.08,"Authoritative mute keeps the same later-cue local clock")
	await create_timer(.08).timeout
	before=player.playback_state("controls",1)
	player.configure(true,true)
	check(await until(func():return player.active.has("controls") and player.playback_state("controls",1).get("audible",false)),"Unmuting resumes the real shared native source")
	var audible: Dictionary=player.playback_state("controls",1)
	check(int(audible.part_index)==2 and float(audible.part_seconds)>=float(before.part_seconds)-.05 and float(audible.part_seconds)<float(before.part_seconds)+.25,"Unmuting applies the source offset exactly once")
	check(await until(func():return not player.has_utterance("controls",1)),"Pause, captions and mute controls leave no stuck final cue")

	# Annotation ownership may intentionally stop inside an utterance. It must
	# preserve the next cue offset and never credit the observation interval.
	var events: Array=[]
	player.utterance_lifecycle.connect(func(channel,_serial,event,details):
		if channel=="held" and event=="part_completed":events.append(int(details.index)))
	player.set_annotation_boundary("held",1,0,true)
	check(player.accept("held","Teacher",1,text,2,actor,wav,2.,options),"Annotation-owned explanation starts its initial cue")
	check(is_equal_approx(player.active.held.player.stream.get_length(),player.active.held.item.stream.get_length()),"A declared inspection hold bounds native PCM before the held cue, independently of render frames")
	await create_timer(.04).timeout
	OS.delay_msec(1200)
	check(await until(func():return player.presentations.get("held",{}).get("annotation_wait",false)),"A held annotation boundary stops before the next visual cue")
	check(not player.active.has("held") and int(player.playback_state("held",1).part_index)==1,"No hidden source audio runs through the annotation hold")
	await create_timer(.1).timeout
	check(events==[0],"The inspection wait cannot duplicate or complete a pending cue")
	player.set_annotation_boundary("held",1,0,false)
	check(await until(func():return not player.has_utterance("held",1)),"Releasing annotation ownership resumes the remaining continuous audio")
	check(events==[0,1,2] and absf(float(player.presentation_result("held",1).audio_playback_ms)-900.)<.1,"Inspection resumption credits each cue and exact sped-up PCM duration once")

	# A forged final transport member must leave a retryable pending assembly.
	var pieces:=Player._cached_segments(wav,text)
	for piece in pieces.values():
		piece.stream.remove_meta(Continuity.PARENT);piece.stream.remove_meta(Continuity.OFFSET)
	check(player.accept("retry","Teacher",1,text,2,actor,null,2.,options),"A guest-style continuous assembly waits for all valid members")
	check(player.deliver_segment("retry",1,pieces[2].stream,2,3,PARTS[2]) and player.deliver_segment("retry",1,pieces[0].stream,0,3,PARTS[0]),"Out-of-order valid members retain pending state")
	var altered:=pieces[1].stream.duplicate() as AudioStreamWAV
	var corrupted:=altered.data;corrupted[0]^=1;altered.data=corrupted
	check(not player.deliver_segment("retry",1,altered,1,3,PARTS[1]) and not player.active.has("retry") and not player.awaiting.retry.items[1].segments.has(1),"A bad final group digest neither starts audio nor poisons the retry slot")
	check(player.deliver_segment("retry",1,pieces[1].stream,1,3,PARTS[1]),"A correct retransmission can finish the same bounded assembly")
	check(await until(func():return not player.has_utterance("retry",1)),"Recovered grouped audio completes normally")
	var metadata: Dictionary=pieces[0].stream.get_meta(Continuity.META).duplicate(true)
	metadata.unbounded_extra={"unexpected":"payload"}
	check(not Continuity.group_valid(metadata,0,3,pieces[0].stream.data.size(),2),"Unknown continuity metadata cannot expand the reliable transport contract")
	metadata.erase("unbounded_extra");metadata.version="1"
	check(not Continuity.group_valid(metadata,0,3,pieces[0].stream.data.size(),2),"Continuity version requires its exact declared type")

	var fallback_options:=options.duplicate(true);fallback_options.show_subtitles=false
	check(player.accept("missing-member","Teacher",1,text,2,actor,null,2.,fallback_options),"A second guest assembly starts awaiting its continuous audio")
	check(player.deliver_segment("missing-member",1,pieces[0].stream,0,3,PARTS[0]) and player.deliver_segment("missing-member",1,pieces[2].stream,2,3,PARTS[2]),"Partial continuous audio remains staged")
	check(player.fail_segment("missing-member",1,1,3,PARTS[1],"transport_failure"),"A known missing cue closes the failed continuous group")
	check(not player.active.has("missing-member") and player.presentations.get("missing-member",{}).item.stream==null,"Incomplete source PCM becomes explicit text fallback rather than fragmented audio")
	check(await until(func():return not player.has_utterance("missing-member",1)) and player.presentation_result("missing-member",1).audio_failed,"Known missing audio cannot leave a permanent waiting cue")
	check(player.accept("closed-group","Teacher",1,text,2,actor,null,2.,fallback_options) and player.deliver_segment("closed-group",1,pieces[0].stream,0,3,PARTS[0]),"Whole-transfer failure fixture retains an incomplete group")
	check(player.fail_stream("closed-group",1,"transport_closed") and await until(func():return not player.has_utterance("closed-group",1)),"Closing an incomplete transfer preserves ordered fallback without waiting for impossible audio")
	player.clear_session();player.queue_free();actor.queue_free()
	await process_frame;await process_frame
	print("SPEECH_CONTINUITY_CONTROLS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
