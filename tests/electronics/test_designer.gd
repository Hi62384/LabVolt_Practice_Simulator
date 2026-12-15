extends SceneTree
func _initialize():call_deferred("run")
func run():
	root.size=Vector2i(1440,900)
	var game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for i in 5:await process_frame
	var kit: Dictionary=game.electronics.profile.data.kits.starter
	kit.board.parts=[{"id":"battery","type":"battery","a":"A1","b":"F1"},{"id":"load","type":"r1000","a":"B1","b":"G1"}]
	# The designer now opens a project browser and uses its own circuit draft.
	game.electronics.profile.data.circuit_draft=kit.board.duplicate(true)
	game.electronics.open("design",-1,false)
	game.electronics.workspace.simulation_button.button_pressed=true
	for i in 10:await process_frame
	assert(game.electronics.workspace.simulating)
	assert(abs(float(game.electronics.canvas.currents.get("board/load",0))-.005)<.0001)
	assert(not game.electronics.profile.data.analyzer)
	for station in game.dc_lab.benches:assert(station.board.is_empty())
	var preview: RefCounted=game.electronics.design_preview
	assert(is_instance_valid(preview.solver.linear_kernel),"Live designer must exercise the native solver")
	game.electronics.workspace.simulation_button.button_pressed=false
	for i in 2:await process_frame
	assert(preview.solver.linear_kernel==null,"Stopping simulation must dispose the native preview kernel")
	game.electronics.workspace.simulation_button.button_pressed=true
	for i in 10:await process_frame
	assert(game.electronics.workspace.simulating and abs(float(game.electronics.canvas.currents.get("board/load",0))-.005)<.0001,"Restart must produce the original circuit current")
	preview=game.electronics.design_preview
	assert(is_instance_valid(preview.solver.linear_kernel),"Restart must allocate a working native kernel")
	var before=game.electronics.profile.data.dollars
	game.electronics.open("shop")
	assert(preview.solver.linear_kernel==null,"Leaving the designer must dispose the preview kernel")
	for i in 3:await process_frame
	assert(game.electronics.profile.data.dollars==before)
	game.electronics.open("design")
	for i in 3:await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://designer_review.png")
	game.electronics.close()
	assert(await game.session.leave_gracefully(),"Graceful session teardown")
	preview=null
	game.queue_free()
	await process_frame
	await process_frame
	assert(not is_instance_valid(game),"Main scene freed with Mono alive")
	print("PASS: designer preview measures battery circuit without a purchase or changing deployed benches; native teardown")
	call_deferred("quit",0)


