extends SceneTree
## Real Main/paper UI and native framebuffer. Authored content and review are
## local fixtures; this does not claim a live OpenAI quality evaluation.
const Assessment=preload("res://scripts/campus/academics/authored_assessment.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
var failures: Array[String]=[]
var evidence: Array[Dictionary]=[]

func _initialize() -> void:call_deferred("run")
func check(ok: bool,message: String) -> void:
	if not ok:failures.append(message);push_error("ASSESSMENT_RENDER: "+message)

func button(parent: Node,label: String) -> Button:
	for child in parent.find_children("*","Button",true,false):
		if child.text==label and child.is_visible_in_tree():return child
	return null

func click(control: Button) -> void:
	check(is_instance_valid(control),"Requested visible menu control")
	if not is_instance_valid(control):return
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var point:=control.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new();motion.position=point;Input.parse_input_event(motion)
	for down in [true,false]:
		var event:=InputEventMouseButton.new();event.position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;Input.parse_input_event(event)
		await process_frame

func capture(name: String,ui: Node) -> void:
	for frame in 4:await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image!=null and not image.is_empty(),"Actual renderer supplied a framebuffer")
	if image==null or image.is_empty():return
	check(is_instance_valid(ui.page_view) and is_instance_valid(ui.page_view.ink),"Page and ink mounted without script errors")
	check(image.save_png(OS.get_environment("LABVOLT_STARTUP_CAPTURE").path_join(name+".png"))==OK,"Saved "+name)
	var entry:={"name":name,"width":image.get_width(),"height":image.get_height(),"page":ui.page_index,"paper_zoom":ui.workspace_view.zoom,"content_scale":ui.page_view.body.get_parent().scale.x,"viewport":str(ui.workspace_view.get_global_rect()),"paper":str(ui.page_view.get_global_rect())}
	if is_instance_valid(ui.page_view.get("workspace")) and ui.page_view.workspace.fields.has("_text"):
		var input: Control=ui.page_view.workspace.fields._text
		entry.input=str(input.get_global_rect())
		check(ui.workspace_view.get_global_rect().encloses(input.get_global_rect()),"The math prose answer field is visible and usable at "+name)
		var status: Label=ui.page_view.workspace.get_node("AnswerStatus")
		check(status.size.y<40.,"Answer-entry status remains a readable horizontal label.")
	check(ui.page_view.get_global_rect().position.y>=ui.workspace_view.get_global_rect().position.y,"The first page heading is not clipped by its initial camera.")
	evidence.append(entry)

func fixture_projects() -> Dictionary:
	var provider:=Provider.new()
	var contexts: Dictionary={};var originals: Dictionary={}
	for code in ["ETY155","MTH147"]:
		var original: Dictionary=provider.generate(code,3,"lecture",2,147)
		original.title="DC circuit relationships" if code=="ETY155" else "Equations and valid operations"
		var lesson: Dictionary=provider.lesson(code,3,"lecture",420,2,147)
		var source:=Sources.build(lesson,{"course_id":code,"week":3,"difficulty":2})
		var accepted:=Validator.validate(JSON.stringify(Validator.local_recipe(source,43)),source)
		check(accepted.get("ok",false),"Trusted fixture curriculum is valid")
		lesson.curriculum_source=source;lesson.stages=accepted.stages
		contexts[code]=Assessment.context(original,lesson);originals[code]=original
	var context_path:=ProjectSettings.globalize_path("user://render_assessment_contexts.json")
	var draft_path:=ProjectSettings.globalize_path("user://render_assessment_drafts.json")
	var file:=FileAccess.open(context_path,FileAccess.WRITE);file.store_string(JSON.stringify(contexts));file.close()
	var output: Array=[]
	check(OS.execute("python",[ProjectSettings.globalize_path("res://tests/campus/ai/lecture_fixture_content.py"),"--contexts",context_path,"--output",draft_path],output,true)==0,"Local provider fixture authored two papers")
	var drafts: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(draft_path))
	var projects: Dictionary={}
	for code in contexts:
		var validated:=Assessment.validate(drafts[code],contexts[code])
		check(not validated.has("error"),"Fixture paper validates: "+str(validated.get("error","")))
		validated.reviewed=true;validated.salt="native-ui-fixture"
		projects[code]=Assessment.compile(originals[code],validated,"owner")
	return projects

func run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Native display required");quit(2);return
	create_timer(150.).timeout.connect(func():push_error("ASSESSMENT_RENDER deadline");quit(3))
	var projects:=fixture_projects()
	var game: Node=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for frame in 5:await process_frame
	await click(button(game.front.body,"Singleplayer"));await click(button(game.front.body,"Play"))
	var deadline:=Time.get_ticks_msec()+15000
	while not game.front.in_game and Time.get_ticks_msec()<deadline:await process_frame
	check(game.front.in_game and game.player.enabled,"Entered the actual playable game")
	var ui: Node=game.paper_ui
	var dc_id: int=game.school._give(1,projects.ETY155,false,false)
	check(dc_id>0,"Host issued an ordinary lecture paper")
	game.school.papers[dc_id].held=true
	ui.open_sheet(dc_id)
	check(game.school.page_count(game.school.papers[dc_id])==projects.ETY155.questions.size()+3,"Authored worksheet has readable individual question pages")
	var diagram_page:=2
	var numeric_page:=2
	for index in projects.ETY155.questions.size():
		if projects.ETY155.questions[index].get("kind")=="diagram":diagram_page=index+2
		if projects.ETY155.questions[index].get("kind")=="numeric":numeric_page=index+2
	for page in [0,1,2,numeric_page,diagram_page]:
		ui.turn_page(page-int(ui.page_index))
		await capture("dc-page-"+str(page+1),ui)
		if page>=2:check(ui.page_view.answer_controls.size()==1,"Exactly one readable question occupies a worksheet page")
	var feedback: Array=[]
	for q in projects.ETY155.questions:feedback.append({"prompt":q.prompt,"correct":false,"fraction":.5,"expected":"PRIVATE SOLUTION","explanation":"PRIVATE RUBRIC","reason":"Private model comment"})
	game.school.papers[dc_id].mark=Assessment.public_feedback({"score":50.,"engine":Assessment.ENGINE,"feedback":feedback},false)
	game.school.papers[dc_id].revision+=1
	ui.turn_page(game.school.page_count(game.school.papers[dc_id])-1-int(ui.page_index))
	await capture("dc-early-marked",ui)
	check("PRIVATE" not in JSON.stringify(ui.page_view.paper.mark),"Early marked page contains no solutions")
	ui.close();game.school.papers[dc_id].held=false
	var math_id: int=game.school._give(1,projects.MTH147,false,false)
	game.school.papers[math_id].held=true
	ui.open_sheet(math_id)
	var explanation_page:=1
	for index in projects.MTH147.questions.size():
		if projects.MTH147.questions[index].get("answer_type")=="explanation":explanation_page=index+1;break
	ui.turn_page(explanation_page-int(ui.page_index))
	for frame in 3:await process_frame
	var prose: TextEdit=ui.page_view.workspace.fields._text
	prose.grab_focus()
	var student_text:="The same allowed operation must be applied to both sides. I check restrictions and substitute the result into the original equation."
	for index in student_text.length():
		var key:=InputEventKey.new();key.unicode=student_text.unicode_at(index);key.pressed=true;Input.parse_input_event(key)
	await process_frame
	ui.flush()
	for frame in 3:await process_frame
	check(str(game.school.papers[math_id].answers.get(str(explanation_page-1),""))==student_text,"Real math workspace saves typed prose through the authoritative answer codec")
	await capture("math-explanation-1280",ui)
	DisplayServer.window_set_size(Vector2i(1920,1080));root.size=Vector2i(1920,1080)
	await capture("math-explanation-1920",ui)
	ui.close();ui.open_sheet(dc_id);ui.turn_page(diagram_page-int(ui.page_index))
	await capture("dc-diagram-1920",ui)
	var file:=FileAccess.open(OS.get_environment("LABVOLT_STARTUP_CAPTURE").path_join("assessment-ui.json"),FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify({"display":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name(),"captures":evidence,"live_ai":false,"failures":failures},"  "));file.close()
	game.queue_free();await process_frame
	print("ASSESSMENT_RENDER ","PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
