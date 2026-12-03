extends SceneTree
const Cache=preload("res://scripts/campus/academics/persistent_speech_cache.gd")
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")

func _initialize() -> void:
	var path:="user://speech_cache_test_"+Crypto.new().generate_random_bytes(8).hex_encode()
	var first:=Cache.new(path,4096,2)
	var audio:=AudioStreamWAV.new()
	audio.format=AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate=24000
	audio.data=PackedByteArray([0,0,1,0,2,0,3,0])
	var a:="first".sha256_text()
	var b:="second".sha256_text()
	var c:="third".sha256_text()
	assert(first.store(a,audio))
	var restarted:=Cache.new(path,4096,2)
	var restored:=restarted.lookup(a)
	assert(restored!=null and restored.data==audio.data and restored.mix_rate==24000)
	assert(restarted.lookup("../escape")==null)
	assert(restarted.store(b,audio))
	assert(restarted.store(c,audio))
	assert(restarted.diagnostics().entries==2)
	var key: String=restarted.index.keys()[0]
	var f:=FileAccess.open(restarted.directory.path_join(key+".pcm"),FileAccess.READ_WRITE)
	f.seek(48)
	f.store_8(255)
	f.close()
	assert(restarted.lookup(key)==null)
	assert(restarted.diagnostics().corrupt_entries==1)
	var d:={"provider":"openai","model":"gpt-4o-mini-tts","voice":"alloy","speed":1.0}
	assert(Synth.part_signature("hello",d)!=Synth.part_signature("hello",d.merged({"provider":"kokoro"},true)))
	assert(Synth.part_signature("hello",d)!=Synth.part_signature("hello",d.merged({"mood":"sad"},true)))
	restarted.clear()
	assert(restarted.diagnostics().entries==0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("PASS persistent speech cache: restart, validation, bounds and provider isolation")
	quit()
