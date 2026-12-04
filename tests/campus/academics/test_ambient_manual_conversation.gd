extends SceneTree
## Real Main model, raycast collider and multiplayer host manual authorization.
## No live OpenAI/STT/TTS or second physical peer is used.
const Inspector=preload("res://scripts/campus/ui/character_inspector_snapshot.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var game: Node=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for i in 4:await process_frame
	game.front.entered()
	game.player.set_physics_process(false)
	for i in 3:await process_frame
	var faculty: Node=game.faculty
	var lunch: Node3D=faculty.lunch
	assert(is_instance_valid(lunch) and lunch.get_meta("faculty_id","")=="ms_lunch")
	var collider:=lunch.get_node_or_null("AmbientInteraction") as StaticBody3D
	assert(collider!=null and collider.collision_layer==4 and collider.get_meta("role","")=="ambient_npc")
	var room:=str(game.campus.registry.locate(lunch.global_position))
	game.session.roster[1]={"name":"Test player"}
	game.school.identities[1]=game.school.local_identity
	game.player.global_position=lunch.global_position+Vector3(.6,0,.5)
	assert(faculty._ambient_target_current(1,room),"Actual host must validate a nearby cafeteria player")
	assert(faculty.interact(collider) and faculty.conversation.visible)
	assert(faculty.conversation_room==room and str(faculty.conversation.get_meta("selected_character_id",""))=="ms_lunch")
	assert(faculty._manual_target_current(1,room,"","","ms_lunch"))
	assert(faculty.manual_conversations.has(1))
	assert(Inspector._capture_selected(faculty,room,"","","ms_lunch").get("selected_id","")=="ms_lunch")
	var voice: Node=faculty.natural_voice
	var icons: Node3D=voice.activity_icons
	var target: Dictionary=faculty._manual_debug_target()
	voice.show_listening(target,true)
	await process_frame
	await process_frame
	assert(icons.badges.has(lunch) and icons.badges[lunch].get_meta("activity")=="listening")
	assert(icons.badges[lunch].texture.get_image().get_pixel(32,32).a>0.9)
	var thinking: Callable=icons.begin(target,"thinking")
	voice.clear_hearing()
	await process_frame
	await process_frame
	assert(icons.badges.has(lunch) and icons.badges[lunch].hframes==3)
	assert(icons.badges[lunch].texture.get_size()==Vector2(192,64))
	game.client_preferences.set_option("npc_activity_icons",false)
	await process_frame
	await process_frame
	assert(icons.badges.is_empty() and not icons.states.is_empty())
	game.client_preferences.set_option("npc_activity_icons",true)
	await process_frame
	await process_frame
	assert(icons.badges.has(lunch))
	thinking.call()
	await process_frame
	await process_frame
	assert(icons.badges.is_empty() and icons.states.is_empty())
	if Inspector.can_inspect_private(faculty):
		var remote: Dictionary=Inspector.for_peer(faculty,1,room,"","","ms_lunch")
		assert(remote.get("selected_id","")=="ms_lunch","Ambient inspectors must not fall into classroom student validation")
	game.player.global_position=lunch.global_position+Vector3(30,0,0)
	assert(not faculty._manual_target_current(1,room,"","","ms_lunch"),"Leaving range immediately revokes the session")
	assert(not faculty._manual_question_request(1,faculty.manual_conversation_nonce,1,faculty.manual_conversation_nonce+":1","Hello from outside"))
	assert(is_instance_valid(game.ac_laptops.keyboard_mesh) and game.ac_laptops.keyboard_mesh.get_surface_count()==1,"Real startup lost the shared keyboard mesh.")
	var recognizer_ref: WeakRef=weakref(faculty.voice_recognizer)
	var segmenter_ref: WeakRef=weakref(voice.segmenter)
	game.queue_free();await process_frame
	assert(recognizer_ref.get_ref()==null and segmenter_ref.get_ref()==null,"The real game leaked faculty/router native voice helpers at destruction.")
	print("AMBIENT_MANUAL_CONVERSATION PASS (real model/collider/inspector, host range guard and native ownership)")
	quit(0)
