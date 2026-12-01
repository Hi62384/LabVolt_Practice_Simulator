extends SceneTree
## Native PCM/segmentation plus production router deduplication. Input audio and
## faculty delivery are explicit fixtures; this is not a hardware/provider test.
const Activity=preload("res://scripts/campus/computers/TeacherVoiceActivity.cs")
const Processor=preload("res://scripts/campus/computers/MicrophoneCaptureProcessor.cs")
const Router=preload("res://scripts/campus/voice/npc_voice_router.gd")
class SessionFixture extends RefCounted:
 var roster:={1:{},2:{}}
 var online:=false
class GameFixture extends Node:
 var session:=SessionFixture.new()
class FacultyFixture extends Node:
 var voice_hint:=Label.new()
 var accepted: Array=[]
 var resumed:=0
 var target:={"id":"mr_bro","room":"ac_lab","class_id":"fixture","student":""}
 func voice_context_stamp(_peer: int,_room: String,_ambient: bool) -> Dictionary:return {}
 func voice_context_stamp_current(_peer: int,_stamp: Dictionary,_submitted := false) -> bool:return true
 func voice_target_valid(_peer: int,value: Dictionary) -> bool:return value.get("id","")==target.id
 func voice_candidates(_peer: int) -> Array:return [target]
 func attend_voice_target(_peer: int,_target: Dictionary) -> void:pass
 func resume_voice_target(_target: Dictionary,_peer: int=0,_context: Dictionary={}) -> void:resumed+=1
 func accept_voice_turn(peer: int,_target: Dictionary,_wav: PackedByteArray,context: Dictionary) -> void:accepted.append([peer,context.token])

func _initialize() -> void:run.call_deferred()
func run() -> void:
 var pcm:=PackedByteArray();pcm.resize(640)
 for index in 320:pcm.encode_s16(index*2,roundi(sin(float(index)*TAU*220./16000.)*16.))
 var quiet_stats: Dictionary=Processor.new().InspectPcm16(pcm+pcm+pcm+pcm+pcm+pcm+pcm+pcm)
 assert(quiet_stats.has_signal and float(quiet_stats.peak)<.001,"Quiet samples must not need to pass automatic VAD")
 var activity=Activity.new()
 var onset: Dictionary=activity.BeginExplicitTurn()
 assert(onset.onset)
 for index in 25:assert(not activity.PushPcm(pcm,false).has("audio"))
 var silence:=PackedByteArray();silence.resize(640)
 for index in 120:assert(not activity.PushPcm(silence,false).has("audio"),"Legacy explicit capture remains available to other consumers")
 for index in 25:assert(not activity.PushPcm(pcm,false).has("audio"))
 var completed: Dictionary=activity.Flush()
 assert(completed.has("audio") and not completed.get("discarded",false) and completed.audio.size()==170*640 and completed.turn_id==onset.turn_id)
 activity.BeginExplicitTurn()
 for index in 30:activity.PushPcm(silence,false)
 assert(activity.Flush().get("discarded",false),"Silent PTT must not spend a transcription request")
 activity.BeginExplicitTurn()
 activity.PushPcm(pcm,false);activity.Reset()
 assert(activity.Flush().is_empty(),"Cancellation clears the explicit recording")
 var natural=Activity.new()
 natural.ConfigureNatural()
 for index in 25:natural.PushPcm(pcm,true)
 for index in 74:assert(not natural.PushPcm(silence,false).has("audio"))
 assert(natural.PushPcm(silence,false).has("audio") and natural.Flush().is_empty())
 var limit_result: Dictionary={}
 for index in 1500:
  limit_result=natural.PushPcm(pcm,true)
 assert(limit_result.audio.size()==960000 and not limit_result.continued)
 for index in 1500:assert(not natural.PushPcm(pcm,true).has("audio"))
 for index in 75:natural.PushPcm(silence,false)
 for index in 25:natural.PushPcm(pcm,true)
 assert(natural.Flush().has("audio"))
 # Low-energy final syllables classified as silence must still reach STT.
 var trailing=Activity.new()
 trailing.ConfigureNatural()
 for index in 25:trailing.PushPcm(pcm,true)
 for index in 12:trailing.PushPcm(pcm,false)
 var released: Dictionary=trailing.FlushAuthorized()
 assert(released.audio.size()==37*640 and released.trimmed_samples==0)
 assert(released.audio.slice(25*640)==pcm+pcm+pcm+pcm+pcm+pcm+pcm+pcm+pcm+pcm+pcm+pcm)
 assert(trailing.FlushAuthorized().is_empty())
 var auto=Activity.new();auto.ConfigureNatural()
 for index in 25:auto.PushPcm(pcm,true)
 for index in 20:auto.PushPcm(pcm,false)
 for index in 54:auto.PushPcm(silence,false)
 var ended: Dictionary=auto.PushPcm(silence,false)
 assert(ended.audio.size()==50*640 and ended.trimmed_samples==50*320)
 assert(ended.audio.slice(25*640,45*640)==released.audio.slice(25*640)+pcm+pcm+pcm+pcm+pcm+pcm+pcm+pcm)
 var frames:=Processor.new().ToFrames(pcm)
 var gated: Dictionary=Processor.new().Process(frames,16000.,1.,true)
 var raw: Dictionary=Processor.new().Process(frames,16000.,1.,false)
 assert(gated.pcm==raw.pcm and not gated.pcm_noise_gate_applied)
 var processor=Processor.new()
 processor.BeginResample16kTo24k(completed.audio)
 while not processor.IsResampleReady():await process_frame
 var converted: PackedByteArray=processor.TakeResampledPcm()
 assert(converted==processor.Resample16kTo24k(completed.audio),"Worker conversion must match synchronous native conversion exactly")
 assert(processor.TakeResampledPcm().is_empty(),"Worker output is consumed once")
 var game:=GameFixture.new();root.add_child(game)
 var faculty:=FacultyFixture.new();root.add_child(faculty)
 faculty.add_child(faculty.voice_hint)
 var router:=Router.new();root.add_child(router);router.set_process(false);router.game=game;router.faculty=faculty
 router._error("Test warning")
 var expiry:=router.hint_until
 router._error("Test warning")
 assert(router.hint_until==expiry and faculty.voice_hint.visible)
 router.hint_until=Time.get_ticks_msec()-1
 router._process(0.)
 assert(not faculty.voice_hint.visible)
 assert(router._begin_host(1,"turn_a",faculty.target))
 router._deliver(1,"turn_a",PackedByteArray([1,2]))
 router._deliver(1,"turn_a",PackedByteArray([1,2]))
 assert(faculty.accepted.size()==1,"Replayed delivery must not re-enter STT/dialogue")
 router.last_requests[1]=-1000
 assert(not router._begin_host(1,"turn_a",faculty.target),"Replayed begin cannot reset input_finished")
 assert(router._begin_host(1,"turn_b",faculty.target))
 assert(router.is_current(1,"turn_a"),"Starting a later recording preserves an accepted request")
 router._deliver(1,"turn_a",PackedByteArray([1,2]))
 router._deliver(1,"turn_b",PackedByteArray([1,2]))
 assert(faculty.accepted.size()==2 and faculty.accepted.back()[1]=="turn_b")
 assert(router._begin_host(2,"turn_a",faculty.target),"Tokens are scoped to the speaking peer")
 router._deliver(2,"turn_a",PackedByteArray([1,2]))
 assert(faculty.accepted.size()==3 and faculty.accepted.back()[0]==2)
 router._cancel_host(1,"turn_b");router.last_requests[1]=-1000
 assert(not router._begin_host(1,"turn_b",faculty.target),"Canceled tokens cannot be replayed into a new billable recording")
 router.queue_free();faculty.queue_free();game.queue_free();await process_frame
 print("MICROPHONE_TURN_RELIABILITY PASS (quiet PTT, long pause, silence, worker PCM, cancellation and per-peer duplicate protection)")
 quit(0)
