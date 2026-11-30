extends SceneTree
const Plan=preload("res://scripts/campus/academics/adaptive_lesson.gd")

func _initialize() -> void:
	create_timer(90.0).timeout.connect(func():
		push_error("ADAPTIVE_CLASSROOM TIMEOUT")
		quit(1))
	call_deferred("_run")

func check(condition: bool,label: String) -> bool:
	if condition:return true
	push_error("ADAPTIVE_CLASSROOM FAILED: "+label)
	quit(1)
	return false

func _run() -> void:
	var duration:=420.0
	var steps:=["introduction","concept","check","example","practice","review"]
	var progress:=0.0
	for step in steps:
		var window:=Plan.window(progress+.01,duration)
		if not check(window.key==step,"Legacy pacing window "+step):return
		progress=float(window.end)
	if not check(is_equal_approx(progress,duration),"Legacy pacing covers its duration"):return
	var feedback:={}
	var present: Array[String]=["one","two","three"]
	if not check(Plan.pacing_signal(feedback,"unknown","ready",150.0,duration,present)==0.0,"Unknown students do not change pacing"):return
	if not check(Plan.pacing_signal(feedback,"one","ready",150.0,duration,present)==0.0,"One ready student does not skip material"):return
	if not check(Plan.pacing_signal(feedback,"two","clarify",150.0,duration,present)==0.0,"Clarification does not skip material"):return
	if not check(Plan.pacing_signal(feedback,"three","ready",150.0,duration,present)==0.0,"A clarification still holds pacing"):return
	if not check(Plan.pacing_signal(feedback,"two","ready",150.0,duration,present)>0.0,"All present students can finish legacy practice"):return
	print("ADAPTIVE_LESSON_PACING PASS")
	var game: Node=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for i in 4:await process_frame
	game.front.entered()
	game.school.start("Freeplay",0)
	var classes: Node=game.lecture_classes
	for room in ["ac_lab","dc_lab"]:
		var course: String="ELM253" if room=="ac_lab" else "ETY155"
		var mount: Node3D=game.school_world.teacher if room=="ac_lab" else game.school_world.dc_instructor
		game.player.global_position=classes.signs[room].desk
		await physics_frame
		# Earlier stepping advances both labs' routes. Start this arrival from
		# an absent model instead of assuming its office-hours route is new.
		game.faculty._hide_lab(room)
		if not check(classes._start(room,{"kind":"lab","course_id":course,"week":1,"difficulty":0})=="","Start "+room):return
		classes.classes[room].ai_teaching=true
		game.faculty._sync_lab_teachers()
		var teacher:=mount.get_node("InstructorModel") as Node3D
		if not check(game.faculty.lab_routes.has(room),"No arrival route for "+room):return
		var entrance:=teacher.global_position
		for i in 110:game.faculty._step_lab_routes(.1)
		if not check(entrance.distance_to(teacher.global_position)>1.0,"No arrival motion for "+room):return
		classes.classes.erase(room)
		game.faculty._sync_lab_teachers()
		# Freeplay deliberately retains this instructor for office hours. End
		# that availability before exercising the genuine departure route.
		var office: Dictionary=game.faculty._lab_visit(room)
		if not check(office.get("phase","")=="office_hours","Office hours remain available in "+room):return
		# The DC office-hours teacher may specialize in digital electronics;
		# an ETY155 lab can temporarily use a different eligible instructor.
		var class_teacher_id:=str(teacher.get_meta("faculty_id",""))
		var office_model:=mount.get_node_or_null("InstructorModel") as Node3D
		if not check(is_instance_valid(office_model) and str(office_model.get_meta("faculty_id",""))==str(office.teacher),"Office hours restore the assigned instructor in "+room):return
		if not check((office_model==teacher)==(class_teacher_id==str(office.teacher)),"Office-hours handoff preserves the correct identity in "+room):return
		teacher=office_model
		if not check(not game.faculty.lab_routes.get(room,{}).get("departing",false),"Office-hours teacher is not departing in "+room):return
		if not check(teacher.get_node("ClassInstructorTarget").collision_layer!=0,"Office-hours instructor remains interactable in "+room):return
		for i in 110:game.faculty._step_lab_routes(.1)
		game.faculty.current.erase(room)
		game.faculty._sync_lab_teachers()
		if not check(game.faculty.lab_routes.get(room,{}).get("departing",false),"No departure route for "+room):return
		if not check(teacher.get_node("ClassInstructorTarget").collision_layer==0,"Departing instructor is not interactable in "+room):return
		var departure:=teacher.global_position
		var moved:=0.0
		for i in 110:
			game.faculty._step_lab_routes(.1)
			if teacher.is_inside_tree():moved=maxf(moved,departure.distance_to(teacher.global_position))
		if not check(moved>1.0,"No departure motion for "+room):return
		if not check(mount.get_node_or_null("InstructorModel")==null,"Instructor did not leave "+room):return
		print("LAB_INSTRUCTOR_TRAVEL ",room," PASS")
	game.queue_free()
	await process_frame
	print("ADAPTIVE_CLASSROOM PASS")
	quit(0)
