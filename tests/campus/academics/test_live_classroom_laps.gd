extends SceneTree
## Actual Main-scene collision/navigation and real wall-clock event timing.
## The initial seated population is a local fixture; positions/checkpoints are
## never injected once the activity begins. No OpenAI connection is used.
var game: Node
var failed:=false
var room:="ety155_lecture"

func _initialize() -> void:call_deferred("run")

func require(value: bool,message: String) -> bool:
	if value:return true
	failed=true;push_error(message);quit(1);return false

func run() -> void:
	var return_only: bool="return-only" in OS.get_cmdline_user_args()
	Engine.max_fps=30
	create_timer(700.).timeout.connect(func():require(false,"Actual classroom lap verification timed out"))
	game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for frame in 4:await process_frame
	game.front.entered();game.ui.graphics_controller.preset("Low")
	game.session.roster[1]={"name":"Lap observer"}
	if not game.school.identities.has(1):game.school._identify(1,game.school.local_identity)
	game.campus.request_room(room)
	var center: Vector3=game.campus.registry.vector(game.campus.registry.get_room(room).center)
	game.player.global_position=center;game.player.enabled=false;game.campus.set_viewer_position(center)
	for frame in 4:await physics_frame
	var classes: Node=game.lecture_classes
	classes.set_process(false);game.school.set_process(false);game.faculty.set_process(false)
	preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd").seed(classes.classroom_students.population,24)
	if not require(classes._start(room,{"kind":"lecture","course_id":"ETY155","week":3,"difficulty":0})=="","Classroom could not start"):return
	if not require(classes._sign(1,room)=="","Observer could not enroll"):return
	var activity: Dictionary=classes.classes[room]
	activity.teacher="mr_bro";activity.phase="lesson";activity.ai_waiting=true
	activity.teaching.dynamic_curriculum=true
	var students: Node=classes.classroom_students
	if activity.classmates.size()<2:
		var human_points: Array[Vector3]=[game.player.global_position]
		students.start(activity,activity.room,human_points,classes._now(),2)
	var active_ids: Array[String]=[]
	for identity in activity.classmates:
		var actor: Dictionary=activity.classmates[identity]
		actor.position=actor.seat;actor.arrival=0.;actor.arrived=true;actor.seated=true;actor.next=INF
		actor.profile=actor.profile.duplicate(true)
		actor.profile.traits.energy=.75 if active_ids.size()<2 else .1
		if active_ids.size()<2:active_ids.append(identity)
	if not require(active_ids.size()==2,"Two NPC participants are required for the lap route test"):return
	if return_only:
		var bounds: Dictionary=game.campus.registry.get_room(room)
		var low: Vector3=game.campus.registry.vector(bounds.bounds_min)
		for index in active_ids.size():
			var actor: Dictionary=activity.classmates[active_ids[index]]
			actor.position=Vector3(low.x+1.7,actor.seat.y,low.z+1.6+float(index)*2.3)
	classes._publish();classes._update_views()
	var service: Node=classes.classroom_events.service
	var start: float=classes._now()
	if not require(service.start(room,start,[],"laps"),"Ten-lap activity did not start"):return
	var state: Dictionary=service.rooms[room]
	var round: RefCounted=state.round
	var allotted: float=round.deadline-start
	if not require(service.perform(1,room,activity.id,round.event_id,"decline",null,start+.01)=="accepted","Human could not decline optional exercise"):return
	if return_only:
		state.npc_lap_routes={}
		for identity in active_ids:state.npc_lap_routes[identity]={}
		activity.phase="assignment"
		service.cancel_for_assessment(room,activity.id,start)
	var previous:=start
	var next_diagnostic:=start+10.
	print("LIVE_LAPS_INITIAL ",JSON.stringify({"player":game.player.global_position,"npcs":activity.classmates.values().map(func(actor):return {"id":actor.profile.id,"position":actor.position,"seat":actor.seat,"seated":actor.seated}),"jobs":service.returning_lap_students}))
	var last_report: Dictionary={}
	var distances: Dictionary={}
	var last_positions: Dictionary={}
	var largest_step:=0.
	var obstruction_injected:=false
	for identity in active_ids:last_positions[identity]=activity.classmates[identity].position;distances[identity]=0.
	print("LIVE_LAPS_START ",JSON.stringify({"allotted_seconds":allotted,"participants":active_ids,"human_declined":true,"timing":"real wall clock","return_only":return_only,"position_source":"classroom_students._step_walk collision-checked navigation"}))
	while classes._now()<start+(90. if return_only else allotted+45.):
		await physics_frame
		var now: float=classes._now()
		var delta:=maxf(.001,now-previous);previous=now
		if return_only and not obstruction_injected and activity.classmates[active_ids[0]].has("walk"):
			# An explicit one-frame fault fixture reproduces a student crossing
			# the return route; the returning NPC itself is never repositioned.
			var blocked: Dictionary=activity.classmates[active_ids[0]]
			activity.classmates.lap_return_obstacle={"profile":{"id":"lap_return_obstacle"},"position":blocked.position,"arrival":0.,"seated":false}
			obstruction_injected=true
		for actor in activity.classmates.values():
			if actor.has("walk"):students._step_walk(activity,actor,now,delta)
		if activity.classmates.has("lap_return_obstacle"):
			if not require(not activity.classmates[active_ids[0]].has("walk"),"Transient obstacle failed to interrupt the real return path"):return
			activity.classmates.erase("lap_return_obstacle")
		var tick_started:=Time.get_ticks_usec()
		service.tick(now)
		var tick_us:=Time.get_ticks_usec()-tick_started
		if tick_us>100000:print("LIVE_LAPS_SLOW_TICK ",JSON.stringify({"elapsed":now-start,"ms":float(tick_us)/1000.,"jobs":service.returning_lap_students}))
		if return_only and now>=next_diagnostic:
			next_diagnostic=now+10.
			print("LIVE_LAPS_RETURN_STATE ",JSON.stringify({"elapsed":now-start,"jobs":service.returning_lap_students,"npcs":active_ids.map(func(identity):return {"id":identity,"position":activity.classmates[identity].position,"seat":activity.classmates[identity].seat,"walk":activity.classmates[identity].get("walk",{}),"action":activity.classmates[identity].action})}))
		for identity in active_ids:
			var position: Vector3=activity.classmates[identity].position
			var distance: float=position.distance_to(last_positions[identity])
			distances[identity]=float(distances[identity])+distance;last_positions[identity]=position
			largest_step=maxf(largest_step,distance)
			var checkpoints:=int(round.checkpoints_passed.get(identity,0))
			if checkpoints!=int(last_report.get(identity,-1)):
				last_report[identity]=checkpoints
				print("LIVE_LAPS_PROGRESS ",JSON.stringify({"npc":identity,"checkpoints":checkpoints,"elapsed":now-start,"position":position}))
		if (round.closed or return_only) and service.returning_lap_students.is_empty() and active_ids.all(func(identity):return not activity.classmates[identity].has("walk")):break
	var result:={"scene":"Main.tscn","display":"headless native physics/navigation","provider":"none; local population setup","timing":"real wall clock","return_only":return_only,"allotted_seconds":allotted,"elapsed_seconds":classes._now()-start,"closed":not service.rooms.has(room) if return_only else round.closed,"human_declined":round.declined.has(str(game.school.identities[1])),"largest_step_m":largest_step,"npc":[]}
	result.transient_obstruction_injected=obstruction_injected
	result.pending_return_jobs=service.returning_lap_students.duplicate(true)
	for identity in active_ids:
		var actor: Dictionary=activity.classmates[identity]
		result.npc.append({"identity":identity,"checkpoints":int(round.checkpoints_passed.get(identity,0)),"completed":round.submissions.get(identity,{}).get("correct",false),"declined":round.declined.has(identity),"distance_walked_m":float(distances[identity]),"seat_distance_m":actor.position.distance_to(actor.seat),"seated":actor.seated,"position":actor.position,"seat":actor.seat,"walk":actor.get("walk",{}),"action":actor.action,"navigation":state.get("npc_lap_routes",{}).get(identity,{})})
	var output:=OS.get_environment("LABVOLT_LAPS_OUTPUT")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(result,"  "));file.close()
	print("LIVE_LAPS_RESULT ",JSON.stringify(result))
	if not require(result.closed and result.human_declined,"Lap activity failed to end after optional participation"):return
	if not return_only and not require(result.npc.all(func(value):return value.completed and value.checkpoints==41),"Both selected active NPCs must complete ten laps through real classroom navigation"):return
	if not require(result.npc.all(func(value):return value.seated and value.seat_distance_m<.2),"Lap participants did not return to their own seats"):return
	game.queue_free();await process_frame
	print("LIVE_CLASSROOM_LAP_RETURN PASS" if return_only else "LIVE_CLASSROOM_LAPS PASS");quit(0)
