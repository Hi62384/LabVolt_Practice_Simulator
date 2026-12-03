extends SceneTree
const Player=preload("res://scripts/campus/academics/teacher_speech_player.gd")

func _initialize() -> void:run.call_deferred()

func run() -> void:
 root.size=Vector2i(1280,720)
 var camera:=Camera3D.new();root.add_child(camera);camera.make_current()
 var anchor:=Node3D.new();root.add_child(anchor);anchor.position=Vector3(0,0,-2)
 var speech:=Player.new();root.add_child(speech);speech.set_process(false)
 var reply:={"expect_audio":true,"reply_caption_fallback":true,"reply_caption_range":7.2}
 var line:="Here is your answer, even when the voice fails."
 assert(speech.accept("reply","Student",1,line,3,anchor,null,1.,reply))
 assert(not speech.subtitles.has("reply"),"Pending audio must not reveal the reply prematurely.")
 assert(speech.fail_stream("reply",1,"provider_failed"))
 speech._layout_subtitles()
 assert(speech.subtitles.reply.label.visible,"A failed direct reply must be readable.")
 assert(line in speech.subtitles.reply.label.text and "audio unavailable" in speech.subtitles.reply.label.text)
 assert(not speech.active.has("reply"))
 anchor.position=Vector3(0,0,-20);speech._layout_subtitles()
 assert(not speech.subtitles.reply.label.visible,"Failed reply must not appear outside the local hearing range.")
 speech.cancel("reply")
 anchor.position=Vector3(0,0,-2)
 assert(speech.accept("ambient","Student",1,line,1,anchor,null,1.,{"expect_audio":true}))
 assert(speech.fail_stream("ambient",1,"provider_failed"))
 speech._layout_subtitles()
 assert(not speech.subtitles.ambient.label.visible,"Unrelated silent background speech must remain hidden.")
 speech.cancel("ambient")
 var private_options:=reply.duplicate()
 private_options.muted=true;private_options.show_subtitles=false
 assert(speech.accept("private","Student",1,line,3,anchor,null,1.,private_options))
 assert(speech.fail_stream("private",1,"provider_failed"))
 assert(not speech.subtitles.has("private"),"Tracking-only private speech cannot leak captions.")
 speech.cancel("private")
 assert(speech.accept("cancelled","Student",1,line,3,anchor,null,1.,reply))
 speech.cancel_utterance("cancelled",1)
 assert(not speech.fail_stream("cancelled",1,"late_failure") and not speech.subtitles.has("cancelled"))
 var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000
 var pcm:=PackedByteArray();pcm.resize(32000);wav.data=pcm
 assert(speech.accept("device","Student",1,line,3,anchor,wav,1.,reply))
 assert(speech.active.has("device"))
 speech._finished("device",1,false)
 speech._layout_subtitles()
 assert(speech.subtitles.has("device") and speech.subtitles.device.label.visible,"Playback failure also preserves the addressed reply.")
 assert(not speech.active.has("device"))
 assert(speech.recent_outcomes.any(func(entry: Dictionary):return entry.channel=="device" and entry.stage=="playback_failed"))
 speech.cancel("device")
 speech.configure(true,false)
 assert(speech.accept("disabled","Student",1,line,3,anchor,null,1.,reply))
 assert(speech.fail_stream("disabled",1,"provider_failed") and not speech.subtitles.has("disabled"))
 speech.clear_session();speech.queue_free();anchor.queue_free();camera.queue_free()
 await process_frame
 print("VOICE_REPLY_RECOVERY PASS")
 quit()
