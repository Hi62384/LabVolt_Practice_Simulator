extends SceneTree
const Profiles=preload("res://scripts/campus/academics/kokoro_voice_profiles.gd")
const Delivery=preload("res://scripts/campus/academics/character_voice_delivery.gd")
const Roster=preload("res://scripts/campus/academics/faculty_roster.gd")
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
const Provider=preload("res://scripts/campus/academics/kokoro_speech_provider.gd")

class Cloud:
	extends Node
	var enabled:=true
	var tts_enabled:=true
	var tts_model:="tts-1"
	var calls:=0
	func configured() -> bool:return true
	func speak(_text: String,_draft: Dictionary,_voice: Variant,_delivery: Dictionary) -> Dictionary:
		calls+=1
		return {"ok":true}
	func cancel_speech_request(_id: String) -> void:pass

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
	var local=Provider.new()
	var cloud=Cloud.new()
	local.failed=true
	local.configure_cloud_fallback(cloud,false)
	var fallback_delivery:={"ok":true,"provider":"openai","model":"tts-1","request_id":"fixture","voice":"alloy"}
	assert(local.fallback_model().is_empty())
	var denied: Dictionary=await local.speak("Test.",{},"alloy",fallback_delivery)
	assert(not denied.ok and cloud.calls==0)
	local.configure_cloud_fallback(cloud,true)
	assert(local.fallback_model()=="tts-1" and not local.allow_prefetch(fallback_delivery))
	var delegated: Dictionary=await local.speak("Test.",{},"alloy",fallback_delivery)
	assert(delegated.ok and delegated.paid_fallback and cloud.calls==1)
	assert(Synth.part_signature("Test.",fallback_delivery)!=Synth.part_signature("Test.",calm))
	cloud.tts_enabled=false
	assert(local.fallback_model().is_empty())
	local.free();cloud.free()
	print("PASS Kokoro profile identity, opt-in fallback and provider isolation (no live inference)")
	quit()
