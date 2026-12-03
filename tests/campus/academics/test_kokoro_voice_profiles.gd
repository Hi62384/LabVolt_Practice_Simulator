extends SceneTree
const Profiles=preload("res://scripts/campus/academics/kokoro_voice_profiles.gd")
const Delivery=preload("res://scripts/campus/academics/character_voice_delivery.gd")
const Roster=preload("res://scripts/campus/academics/faculty_roster.gd")
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")

func _initialize() -> void:
	assert(Profiles.AUTHORED.size()==Roster.PEOPLE.size())
	var seen: Dictionary={}
	for id: String in Roster.PEOPLE:
		var person:={"id":id}
		var profile:=Profiles.resolve(person)
		assert(profile.ok and profile.provider=="kokoro")
		assert(profile.local_voice==Profiles.resolve(person).local_voice)
		var key:=JSON.stringify(profile.local_voice)
		assert(not seen.has(key))
		seen[key]=true
	var student:={"id":"student_test","voice_scope":"test-campus","vocal_presentation":"feminine"}
	assert(Profiles.resolve(student).local_voice==Profiles.resolve(student.duplicate(true)).local_voice)
	var calm:=Delivery.build({"id":"mr_bro"},Profiles.MODEL,2,"steady")
	var sad:=Delivery.build({"id":"mr_bro"},Profiles.MODEL,2,"sad")
	assert(calm.ok and sad.ok and calm.local_voice==sad.local_voice)
	assert(not calm.expressive_supported)
	assert(calm.local_voice.pitch_semitones<0. and calm.local_voice.has_all(["brightness_db","volume_db","dynamic_range"]))
	assert(Synth.part_signature("Hello.",calm)!=Synth.part_signature("Hello.",sad))
	print("PASS Kokoro profile identity and provider isolation (no live inference)")
	quit()
