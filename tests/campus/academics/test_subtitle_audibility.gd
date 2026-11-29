extends SceneTree
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const Mixer=preload("res://scripts/campus/voice/audio_voice_mixer.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	# A presentation without a playing audio source is never a world subtitle.
	var speech:=Speech.new()
	var anchor:=Node3D.new()
	root.add_child(anchor)
	var camera:=Camera3D.new()
	root.add_child(camera)
	speech.subtitles.fixture={"item":{"anchor":anchor,"serial":1}}
	assert(speech._subtitle_score("fixture",camera)==-INF,"Text-only playback is inaudible even next to the NPC")
	speech.subtitles.clear()
	speech.free();anchor.free();camera.free()
	assert(Mixer.distance_db(40.,4.,18.,0.)==-INF)
	assert(Mixer.distance_db(2.,4.,18.,0.)>Mixer.distance_db(12.,4.,18.,0.))
	assert(Mixer.distance_db(12.,8.,40.,0.)>Mixer.distance_db(12.,4.,18.,0.))
	assert(Speech.choose_subtitle({"teacher":-80.,"student":-23.},"")=="student")
	assert(Speech.choose_subtitle({"teacher":-20.,"student":-21.},"student")=="student")
	assert(Speech.choose_subtitle({"teacher":-12.,"student":-21.},"student")=="teacher")
	assert(Speech.choose_subtitle({"teacher":-70.,"student":-23.},"teacher")=="student")
	assert(Speech.choose_subtitle({"teacher":-70.,"student":-80.},"teacher")=="")
	assert(Speech.choose_subtitle({"teacher":-43.},"teacher")=="","A previously loud speaker must disappear below the audible threshold")
	assert(Speech.choose_subtitle({"teacher":-41.},"")=="teacher")
	# Real physics: a tabletop must not hide a speaker, but a wall beyond
	# that same table must still block the acoustic ray.
	var desk:=StaticBody3D.new();desk.set_meta("role","desk")
	var desk_shape:=CollisionShape3D.new();desk_shape.shape=BoxShape3D.new()
	desk.add_child(desk_shape);desk.position=Vector3(2,0,0);root.add_child(desk)
	await physics_frame
	await physics_frame
	var space:=desk.get_world_3d().direct_space_state
	assert(not Mixer.speech_obstructed(space,Vector3.ZERO,Vector3(6,0,0)))
	var wall:=StaticBody3D.new()
	var wall_shape:=CollisionShape3D.new();wall_shape.shape=BoxShape3D.new()
	wall.add_child(wall_shape);wall.position=Vector3(4,0,0);root.add_child(wall)
	await physics_frame
	await physics_frame
	assert(Mixer.speech_obstructed(space,Vector3.ZERO,Vector3(6,0,0)),"A desk must not mask structural occlusion behind it")
	desk.queue_free();wall.queue_free()
	print("SUBTITLE_AUDIBILITY PASS")
	quit(0)
