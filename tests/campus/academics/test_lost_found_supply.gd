extends SceneTree
func _initialize():call_deferred("run")
func run():
 var game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
 for i in 6:await physics_frame
 var profile=game.electronics.profile
 profile.open("lost-found-supply-fixture")
 game.school.local_identity=profile.data.dorm.owner
 game.school.identities[1]=game.school.local_identity
 game.player.global_position=Vector3(13,.05,-9)
 var purchase: String=profile.buy_study_tool("flashlight")
 assert(profile.operation_succeeded and "flashlight" in profile.data.dorm.get("carry_items",[]),purchase)
 var lesson: Dictionary=load("res://scripts/course_generator.gd").generate(0,0,123)
 var paper_id: int=game.school._give(1,lesson,true,false,true)
 game.school.papers[paper_id].supply_id="flashlight"
 var point: Vector3=game.player.global_position+Vector3(.6,0,0)
 game.school.apply(1,{"op":"drop","id":paper_id,"position":point})
 var paper: Dictionary=game.school.papers[paper_id]
 assert(not paper.held and paper.has("lost_token"))
 var token: String=paper.lost_token
 assert(game.discarded_items._local_entries().has(token))
 game.school.apply(1,{"op":"pickup","id":paper_id})
 assert(paper.held and not game.discarded_items._local_entries().has(token))
 game.school.apply(1,{"op":"drop","id":paper_id,"position":point})
 token=paper.lost_token
 game.discarded_items.session_loaded=false # Simulate an interrupted game without a clean leave.
 game.school.papers.clear()
 game.front.in_game=true
 game.discarded_items._process(0)
 assert(game.discarded_items.session_loaded and game.discarded_items.drops.size()==1)
 var drop_id: int=game.discarded_items.drops.keys()[0]
 assert(game.discarded_items.drops[drop_id].label=="Flashlight")
 assert(is_equal_approx(game.discarded_items.drops[drop_id].position.y,.84))
 var item_view: Node=game.discarded_items.views[drop_id]
 assert(item_view.get_child(0).get_child_count()>0)
 assert(item_view.get_child(0).get_child(0) is MeshInstance3D)
 game.player.global_position=game.discarded_items.drops[drop_id].position
 game.discarded_items._pickup(1,drop_id,6)
 assert(not game.discarded_items._local_entries().has(token))
 assert(int(profile.data.dorm.supply_counts.get("flashlight",0))==1)
 var full: Dictionary={}
 for index in game.discarded_items.PERSONAL_LIMIT:
  full[Crypto.new().generate_random_bytes(16).hex_encode()]={"label":"Worksheet","parcel":{"paper":{"lesson":true}},"ground":false}
 assert(game.discarded_items._save_entries(full))
 game.player.global_position=Vector3(13,.05,-9)
 var overflow_id: int=game.school._give(1,lesson,true,false,true)
 game.school.papers[overflow_id].supply_id="flashlight"
 game.school.apply(1,{"op":"drop","id":overflow_id,"position":point})
 var overflow: Dictionary=game.school.papers[overflow_id]
 assert(not overflow.held and overflow.has("lost_token"))
 var overflow_token: String=overflow.lost_token
 assert(not game.discarded_items._local_entries().has(overflow_token))
 game.school.apply(1,{"op":"pickup","id":overflow_id})
 assert(overflow.held and not game.discarded_items.unsaved_ground.has(overflow_token))
 game.discarded_items.discard({"location":"hotbar","item":{"kind":"supply","id":"flashlight"}})
 var discard: Dictionary=game.discarded_items.drops.values().back()
 assert(discard.label=="Flashlight" and game.discarded_items.unsaved_ground.has(discard.token))
 game.discarded_items._leaving()
 assert(game.discarded_items._local_entries()==full and game.discarded_items.unsaved_ground.is_empty())
 await create_timer(.2).timeout
 print("PASS real ground flashlight, pickup, leave, rejoin and recovery")
 quit()

