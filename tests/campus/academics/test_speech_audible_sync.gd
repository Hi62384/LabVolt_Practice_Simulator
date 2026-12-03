extends SceneTree
## Actual native playback and delayed provider readiness; no live API calls.
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")

class Provider extends Node:
	var started: Array[int]=[]
	var active:=0
	var peak:=0
	func configured() -> bool:return true
	func speak(_text: String,_draft: Dictionary,_voice: Variant,delivery: Dictionary) -> Dictionary:
		var index:=int(str(delivery.request_id).get_slice("-part-",1).get_slice("-",0))
		started.append(index);active+=1;peak=maxi(peak,active)
		var ready_at:=Time.get_ticks_msec()+(180 if index==0 else 20)
		while Time.get_ticks_msec()<ready_at:await get_tree().process_frame
		active-=1
		var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=24000
		var pcm:=PackedByteArray();pcm.resize(12000);pcm.fill(16);wav.data=pcm
		return {"ok":true,"stream":wav}
	func cancel_speech_request(_id: String) -> void:pass

var failures: Array[String]=[]
var trace: Array[Dictionary]=[]
var audible_starts: Array[Dictionary]=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,message: String) -> void:
	if not ok:failures.append(message);push_error(message)

func run() -> void:
	create_timer(15.).timeout.connect(func():push_error("SPEECH_AUDIBLE_SYNC timeout");quit(1))
	var provider:=Provider.new();root.add_child(provider)
	var synth:=Synth.new();root.add_child(synth);synth.configure_provider(provider)
	var player:=Player.new();root.add_child(player)
	var actor:=Node3D.new();root.add_child(actor)
	var published: Array[int]=[]
	synth.segment_completed.connect(func(channel,serial,_key,stream,status,index,total,text):
		published.append(index)
		check(status=="ok" and player.deliver_segment(channel,serial,stream,index,total,text),"Verified complete sentences must arrive in their original sequence."))
	player.playback_started.connect(func(channel,serial,at_ms):audible_starts.append({"channel":channel,"serial":serial,"at_ms":at_ms}))
	player.utterance_lifecycle.connect(func(channel,serial,stage,details):
		if stage in ["part_started","part_audible","speech_gap","paused","resumed"]:trace.append({"channel":channel,"serial":serial,"stage":stage,"details":details.duplicate(true),"at_ms":Time.get_ticks_msec()}))
	var parts:=["Show the charge passing a point.","Count it for the same time.","Compare the two measured currents."]
	var line:=" ".join(parts)
	var request_at:=Time.get_ticks_msec()
	check(player.accept("lookahead","Teacher",1,line,2,actor,null,1.,{"expect_audio":true,"presentation_parts":parts}),"Pending narration is accepted.")
	check(synth.request("lookahead",1,"teacher",line,"lookahead",2,{"voice":"ash","lecture_parts":true})=="queued","Delayed speech enters the real scheduler.")
	await create_timer(.05).timeout
	check(provider.started.size()>=2 and provider.peak==2,"The next full sentence is prepared before the first finishes, within the two-render window.")
	check(published.is_empty() and audible_starts.is_empty(),"A fast later result must neither reorder narration nor start cues before the first audible sentence.")
	check(player.playback_state("lookahead",1).mode=="waiting" and player.playback_state("lookahead",1).audible_seconds==0.,"Speech requests and waiting time do not advance the audible clock.")
	while audible_starts.is_empty():await process_frame
	check(audible_starts[0].at_ms-request_at>=150,"Playback timing includes real synthesis readiness and starts only after mixed samples advance.")
	check(published==[0,1,2] and provider.peak<=Synth.PART_LOOKAHEAD,"Out-of-order synthesis is published in order and remains bounded.")
	var initial: Dictionary=player.playback_state("lookahead",1)
	check(initial.audible and initial.part_index==0 and initial.part_seconds>0.,"The synchronized presentation can read a real audible part cursor.")
	check(player.pause_for_interruption("lookahead"),"A question pauses the current sentence.")
	var frozen: Dictionary=player.playback_state("lookahead",1)
	await create_timer(.09).timeout
	var paused_state: Dictionary=player.playback_state("lookahead",1)
	check(paused_state.paused and is_equal_approx(paused_state.audible_seconds,frozen.audible_seconds),"Question time must not advance the frozen audible cursor.")
	check(player.resume_suspended("lookahead"),"The exact sentence resumes after a question.")
	while player.has_utterance("lookahead",1):await process_frame
	var rendered: Array=trace.filter(func(event):return event.channel=="lookahead" and event.stage=="part_audible")
	check(rendered.map(func(event):return event.details.index)==[0,1,2],"Each sentence produces exactly one audible cue despite interruption and resumption.")
	check(player.presentation_result("lookahead",1).audio,"Complete native playback earns delivery credit.")
	check(not player.recent_speech_gaps.any(func(gap):return gap.channel=="lookahead" and gap.reason=="audio_starvation"),"Ready lookahead audio eliminates technical gaps between these sentences.")

	# Reproduce a true empty audio queue independently of synthesis speed.
	var clip:=AudioStreamWAV.new();clip.format=AudioStreamWAV.FORMAT_16_BITS;clip.mix_rate=24000
	var samples:=PackedByteArray();samples.resize(4800);samples.fill(20);clip.data=samples
	var pair:=["The first measurement.","The second measurement."]
	check(player.accept("starved","Teacher",1," ".join(pair),2,actor,null,1.,{"expect_audio":true,"presentation_parts":pair}),"Starvation scenario is accepted.")
	check(player.deliver_segment("starved",1,clip,0,2,pair[0]),"The first real chunk starts.")
	while int(player.playback_state("starved",1).get("part_index",-1))!=1:await process_frame
	await create_timer(.12).timeout
	check(player.playback_state("starved",1).wait_reason=="audio_starvation","A missing next clip has an explicit technical cause.")
	check(player.deliver_segment("starved",1,clip,1,2,pair[1]),"Arriving audio recovers the same pending sentence.")
	while player.has_utterance("starved",1):await process_frame
	check(player.recent_speech_gaps.any(func(gap):return gap.channel=="starved" and gap.reason=="audio_starvation" and gap.duration_ms>=100 and not gap.intentional),"The export captures the actual starvation duration and does not call it an observation pause.")

	check(player.accept("observe","Teacher",1," ".join(pair),2,actor,null,1.,{"expect_audio":true,"presentation_parts":pair,"part_pause_ms":[120]}),"Explicit observation scenario is accepted.")
	player.deliver_segment("observe",1,clip,0,2,pair[0]);player.deliver_segment("observe",1,clip,1,2,pair[1])
	while player.has_utterance("observe",1):await process_frame
	check(player.recent_speech_gaps.any(func(gap):return gap.channel=="observe" and gap.reason=="intentional_observation" and gap.duration_ms>=100 and gap.intentional),"Intentional observation intervals are separately classified.")
	check(player.accept("muted","Teacher",1,pair[0],2,actor,clip,1.,{"muted":true,"authoritative_audio":true}),"An authoritative muted host can track its real clip duration for remote listeners.")
	await create_timer(.03).timeout
	var virtual_state: Dictionary=player.playback_state("muted",1)
	check(virtual_state.mode=="virtual_audio" and virtual_state.clock_source=="authoritative_muted_audio" and virtual_state.part_seconds>0. and not virtual_state.audible and virtual_state.audible_seconds==0.,"Muted authority timing is useful without pretending local playback was audible.")
	check(player.pause_for_interruption("muted"),"Muted authority timing can pause.")
	var virtual_frozen: float=player.playback_state("muted",1).part_seconds
	await create_timer(.03).timeout
	check(is_equal_approx(player.playback_state("muted",1).part_seconds,virtual_frozen),"Muted authority timing also freezes exactly during an interruption.")
	player.resume_suspended("muted")
	while player.has_utterance("muted",1):await process_frame
	var report:={"source":"deterministic provider and real Godot audio playback; no speech quality or physical output-device claim","events":trace,"playback":player.diagnostics(),"provider_peak":provider.peak,"published_parts":published,"result":"PASS" if failures.is_empty() else "FAIL"}
	var output:=OS.get_environment("LABVOLT_SPEECH_TRACE_PATH")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	player.clear_session();synth.clear_session();player.queue_free();synth.queue_free();actor.queue_free();provider.queue_free()
	await process_frame;await create_timer(.12).timeout
	print("SPEECH_AUDIBLE_SYNC ",report.result," (real playback clock, bounded lookahead, ordered cues, interruption freeze, starvation and observation diagnostics)")
	quit(0 if failures.is_empty() else 1)
