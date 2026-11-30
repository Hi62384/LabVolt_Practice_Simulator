extends "res://tests/campus/academics/test_dynamic_lecture_network.gd"
## Fast real-Main/ENet preflight for the same pickup helper used by the full
## lecture run. This creates an ordinary practice worksheet, not a completed
## curriculum, and provides no teaching, assessment or course-progress evidence.
const START:=Vector3(31.,0.,-10.)
const SHEET:=Vector3(18.,.895,-10.)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or args[0] not in ["host","guest"]:quit(2);return
	host=args[0]=="host"
	network_port=26373
	started_ms=Time.get_ticks_msec();deadline=started_ms+90000
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for index in 4:await process_frame
	game.front.entered()
	if host:
		if not check(game.session.host_game("Pickup Host",network_port)==OK,"Pickup probe could not start host"):return
		print("LECTURE_PICKUP_HOST_READY")
		if not await until(func():return game.session.roster.size()==2 and game.school.identities.size()==2,"pickup probe identities"):return
		peer=int(game.session.roster.keys().filter(func(id):return int(id)!=1)[0])
		if not await until(func():return game.session.poses.get(peer,{}).get("position",Vector3.INF).distance_to(START)<.7,"host acknowledges distant guest position"):return
		var assignment: Dictionary=game.school.course_bridge.generate("ETY155",1,"lecture",0,147)
		if not check(not assignment.is_empty() and not assignment.has("error"),"Pickup probe course paper unavailable"):return
		# Occupy the ordinary carried-paper slot so the next sheet is actually
		# placed in the world. The guest must stow it through the normal request.
		game.school._give(peer,assignment.duplicate(true),true,false)
		var target: int=game.school._give(peer,assignment,false,false)
		if not check(target>0 and not game.school.papers[target].held,"Probe worksheet was not placed in the world"):return
		game.school.papers[target].position=SHEET
		game.school.broadcast()
		if not await until(func():return game.school.papers[target].held and int(game.school.held(peer))==target,"host accepts ordinary remote pickup"):return
		var distance: float=game.session.poses[peer].position.distance_to(SHEET)
		if not check(distance<3.6,"Pickup bypassed actual host proximity"):return
		print("LECTURE_PICKUP_HOST PASS acknowledged_distance=",distance)
		await create_timer(3.).timeout
	else:
		if not check(game.session.join_game("127.0.0.1","Pickup Guest",network_port)==OK,"Pickup probe could not join"):return
		if not await until(func():
			move_to(START)
			return game.session.roster.size()==2 and not assessment_for(game.multiplayer.get_unique_id()).is_empty()
		,"remote physical sheet arrives"):return
		var owner:=game.multiplayer.get_unique_id()
		var paper:=assessment_for(owner)
		var initial: Vector3=game.session.poses.get(owner,{}).get("position",Vector3.INF)
		if not check(initial.distance_to(paper.position)>10.,"Probe did not exercise a distant acknowledged position"):return
		var held:=int(game.school.held(owner))
		game.school.request({"op":"stow","id":held})
		if not await until(func():return int(game.school.held(owner))==0,"stow previous item through authority"):return
		if not await pickup_assessment(owner):return
		if not check(int(game.school.held(owner))==int(paper.id),"Guest did not receive authoritative ownership confirmation"):return
		print("LECTURE_PICKUP_GUEST PASS initial_distance=",initial.distance_to(paper.position))
		await create_timer(2.).timeout
	game.session.leave();game.queue_free();await process_frame;quit(0)
