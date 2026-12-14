extends SceneTree
func _initialize():call_deferred("run")
func run():
	root.size=Vector2i(1440,900)
	var B=load("res://scripts/breadboard_model.gd")
	var source=B.empty();source.parts=[{"id":"load","type":"r1000","a":"A1","b":"F1"}]
	var bp=B.blueprint(source,"1 kΩ load PCB");bp.pins=[{"name":"Supply +","node":"L1"},{"name":"Return","node":"R1"}];bp.package="PCB";bp.footprint={"width":8,"height":6,"color":"24775b"};bp.layout={"rows":30,"parts":source.parts.duplicate(true),"wires":[]}
	var defs={"ic:standalone_test":bp};var board=B.standalone("ic:standalone_test",defs)
	assert(B.validate(board,{"ic:standalone_test":1})=="")
	var game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for i in 4:await process_frame
	game.player.position=Vector3(0,0,7.5)
	# A menu-only SceneTree has no authenticated host player to authorize an
	# in-world bench request. Install the validated standalone board on the
	# real station directly; actual host placement has separate acceptance tests.
	var station=game.dc_lab.benches[1]
	assert(station.apply({"op":"board","design":board})=="")
	station.board_owner=1
	station.master=true;station.channels[0].enabled=true
	assert(station.apply({"op":"wire","a":"CH1+","b":"X1"})=="")
	assert(station.apply({"op":"wire","a":"CH1-","b":"X2"})=="")
	station.step(.0005);assert(abs(float(station.result.i["board/pcb/load"])-.005)<.0001)
	# Live board leads remain connected while the player carries the board;
	# stowing the board with leads connected is still forbidden.
	assert(station.apply({"op":"carry_board"})=="")
	assert(station.board_held and station.wires.size()==2)
	assert(station.apply({"op":"stow_board"})!="")
	game.dc_lab.broadcast()
	for i in 3:await process_frame
	# The menu does not guarantee a live-world presentation frame. Force one
	# from the same host snapshot before testing the real PCB connector meshes.
	var displayed: Dictionary=game.dc_lab.states[1]
	assert(displayed.get("board",{}).get("standalone",false) and displayed.get("board_held",false),
		"The host snapshot must preserve the carried standalone PCB")
	game.dc_lab.physical_boards[1].update_state(displayed)
	assert(game.dc_lab.physical_boards[1].external_ports.size()==2,
		"The physical PCB view must expose both named external terminals")
	station.wires=[];assert(station.apply({"op":"carry_board"})=="")
	assert(station.apply({"op":"stow_board"})=="");assert(station.board_stowed)
	var profile=game.electronics.profile;profile.data.blueprints=defs;profile.data.inventory["ic:standalone_test"]=1
	game.electronics.prepare_standalone("ic:standalone_test")
	for i in 4:await process_frame
	assert(game.electronics.canvas.board.standalone)
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://standalone_review.png")
	game.electronics.close()
	assert(await game.session.leave_gracefully(),"Graceful session teardown")
	game.queue_free()
	await process_frame
	await process_frame
	assert(not is_instance_valid(game) and station.solver.linear_kernel==null,"Standalone game teardown releases station kernel")
	station=null
	profile=null
	print("PASS: owned standalone PCB, named physical pins, actual external supply current, wired movement lock, stow and inspector; native teardown")
	call_deferred("quit",0)
