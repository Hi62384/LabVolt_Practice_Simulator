extends "res://scripts/campus/academics/teacher_speech_player.gd"
## TEST ONLY. Preserve real transfer validation, queues, PCM, mixer, callbacks
## and Faculty wiring; delay the instant a verified guest clip becomes usable.
var delay_ms:=450
var delayed_clips:=0
var released_clips:=0
var measured_delays_ms: Array[int]=[]

func deliver_segment(channel: String,serial: int,stream: AudioStreamWAV,index: int,total: int,text: String) -> bool:
	if not has_pending(channel,serial) or not valid_stream(stream):return false
	delayed_clips+=1
	var started:=Time.get_ticks_msec()
	get_tree().create_timer(float(delay_ms)*.001).timeout.connect(func():_release_segment(channel,serial,stream,index,total,text,started))
	return true

func _release_segment(channel: String,serial: int,stream: AudioStreamWAV,index: int,total: int,text: String,started: int) -> void:
	var remaining:=delay_ms-(Time.get_ticks_msec()-started)
	if remaining>0:
		get_tree().create_timer(float(remaining)*.001).timeout.connect(func():_release_segment(channel,serial,stream,index,total,text,started));return
	if super.deliver_segment(channel,serial,stream,index,total,text):
		released_clips+=1;measured_delays_ms.append(Time.get_ticks_msec()-started)

func deliver_stream(channel: String,serial: int,stream: AudioStreamWAV) -> bool:
	if not has_pending(channel,serial) or not valid_stream(stream):return false
	delayed_clips+=1
	var started:=Time.get_ticks_msec()
	get_tree().create_timer(float(delay_ms)*.001).timeout.connect(func():_release_stream(channel,serial,stream,started))
	return true

func _release_stream(channel: String,serial: int,stream: AudioStreamWAV,started: int) -> void:
	var remaining:=delay_ms-(Time.get_ticks_msec()-started)
	if remaining>0:
		get_tree().create_timer(float(remaining)*.001).timeout.connect(func():_release_stream(channel,serial,stream,started));return
	if super.deliver_stream(channel,serial,stream):
		released_clips+=1;measured_delays_ms.append(Time.get_ticks_msec()-started)
