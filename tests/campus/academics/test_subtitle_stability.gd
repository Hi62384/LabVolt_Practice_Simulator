extends SceneTree
## Deterministic timing fixtures for the production subtitle arbitration path.
## This does not substitute for spatial playback/listening hardware tests.
const SpeechPlayer=preload("res://scripts/campus/academics/teacher_speech_player.gd")
func _initialize() -> void:
	assert(is_equal_approx(SpeechPlayer.buffered_progress(5.,10.,.01,.11),.49))
	assert(SpeechPlayer.buffered_progress(0.,10.,0.,.1)==0.)
	assert(is_equal_approx(SpeechPlayer.buffered_progress(5.,10.,.01,.11,2.),.48))
	var player:=SpeechPlayer.new()
	# No scene/physics needed: only real production selection state is tested.
	assert(player._stable_subtitle({"near":-30.},100).is_empty())
	assert(player._stable_subtitle({"near":-30.},340).is_empty())
	assert(player._stable_subtitle({"near":-30.},350)=="near")
	# Natural waveform pauses and jitter around -42 dB do not flicker.
	for tick in [450,550,650,750]:
		assert(player._stable_subtitle({"near":-44. if tick%200==50 else -47.},tick)=="near")
	assert(player._stable_subtitle({"near":-120.},900)=="near","A zero waveform sample is a timed release, not invalid playback")
	assert(player._stable_subtitle({"near":-48.},1200)=="near")
	assert(player._stable_subtitle({"near":-48.},1300).is_empty())
	# Loud challengers must remain audible and stronger before switching.
	assert(player._stable_subtitle({"student":-24.},1500).is_empty())
	assert(player._stable_subtitle({"student":-24.},1750)=="student")
	assert(player._stable_subtitle({"student":-24.,"teacher":-16.},1800)=="student")
	assert(player._stable_subtitle({"student":-24.,"teacher":-16.},2050)=="student")
	assert(player._stable_subtitle({"student":-24.,"teacher":-16.},2300)=="student")
	assert(player._stable_subtitle({"student":-24.,"teacher":-16.},2350)=="teacher")
	# Muting / stopping or leaving max audible range is immediate, not timed.
	assert(player._stable_subtitle({"student":-24.,"teacher":-INF},2400)=="student")
	assert(player._stable_subtitle({"student":-INF},2450).is_empty())
	player.free()
	print("SUBTITLE_STABILITY PASS (on/off/switch hysteresis and immediate hard cutoff; deterministic timing)")
	quit(0)
