extends SceneTree
const Mind=preload("res://scripts/campus/academics/character_mind.gd")
const Profiles=preload("res://scripts/campus/academics/class_character_profile.gd")
func _initialize() -> void:
	var mind:=Mind.new()
	var teacher:=Profiles.teacher("mr_phillips")
	var listener:="returning-player"
	var angry:=mind.observe(teacher,{},"That was rude.",Time.get_ticks_msec(),listener,"insult","initial-insult",{"severity":.8,"behavior":{"mode":"disengage"}})
	assert(angry.quiet and mind.disengagement(teacher.id,listener).disengagement=="withdraw")
	var apology:=mind.observe(teacher,{},"I'm sorry.",Time.get_ticks_msec(),listener,"apology","reopen",{"behavior":{"mode":"disengage"},"sincere":true})
	assert(apology.temporary_reopened and not apology.quiet)
	assert(mind.disengagement(teacher.id,listener).disengagement.is_empty())
	# A stale provider silence decision must not overwrite host recovery.
	apology.pending_silence="disengage"
	mind.commit_delivery(teacher,listener,apology,true)
	assert(mind.disengagement(teacher.id,listener).disengagement.is_empty())
	var following:=mind.observe(teacher,{},"What is your opinion on this?",Time.get_ticks_msec(),listener,"chat","neutral-followup",{"behavior":{"mode":"disengage"}})
	assert(not following.quiet and not following.closed)
	var spoken:=mind.observe(teacher,{},"Hi again",Time.get_ticks_msec(),listener,"chat","spoken",{"behavior":{"mode":"disengage"},"spoken_reply":true})
	assert(not spoken.quiet)
	# Previously saved withdrawal records lacked incident chronology.
	var legacy: Dictionary=mind.export_state()
	legacy.disengagements[teacher.id+":"+listener]={"disengagement":"withdraw","quiet":true,"strategy":"ignore","event_id":"old"}
	var restored:=Mind.new()
	assert(restored.import_state(legacy))
	assert(restored.refresh_withdrawal(teacher,listener,"Hi").disengagement.is_empty())
	# Cooldown is bounded even if no apology is given.
	mind.disengagements[teacher.id+":"+listener]={"disengagement":"withdraw","quiet":true,"since":int(Time.get_unix_time_from_system())-1000}
	assert(mind.refresh_withdrawal(teacher,listener,"Hello").disengagement.is_empty())
	print("WITHDRAWAL_RECOVERY PASS (Mr Phillips, stale silence, legacy state, expiry)")
	quit(0)
