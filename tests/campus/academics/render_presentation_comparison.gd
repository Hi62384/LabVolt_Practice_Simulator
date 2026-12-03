extends SceneTree
## Reproducible baseline/current native board comparison from identical source
## material and fallback inputs. This is an isolated production renderer scene,
## not Main gameplay, provider output, or a recreation of a historical report.
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const SOURCE_PATH:="res://assets/campus/curricula/lecture_requirements.json"
const SOURCE_SEGMENT:="ELM253:1:quantities"
const SOURCE_SLUG:="current-and-charge-flow"
var output:=""

func _initialize() -> void:run.call_deferred()

func require(condition: bool,message: String) -> bool:
	if not condition:printerr("PRESENTATION_COMPARISON FAIL "+message);quit(1)
	return condition

func box(parent: Node,position: Vector3,size: Vector3,color: Color) -> void:
	var mesh:=MeshInstance3D.new();var shape:=BoxMesh.new();shape.size=size;mesh.mesh=shape
	var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=.95
	mesh.material_override=material;mesh.position=position;parent.add_child(mesh)

func json_value(value: Variant) -> Variant:
	if value is Dictionary:
		var result:={}
		for key in value:result[str(key)]=json_value(value[key])
		return result
	if value is Array or value is PackedStringArray or value is PackedVector2Array or value is PackedVector3Array:
		var result: Array=[]
		for item in value:result.append(json_value(item))
		return result
	if value is Vector2:return [value.x,value.y]
	if value is Vector3:return [value.x,value.y,value.z]
	if value is Rect2:return {"position":json_value(value.position),"size":json_value(value.size)}
	if value is Color:return value.to_html()
	return value

func run() -> void:
	output=OS.get_environment("LABVOLT_PRESENTATION_COMPARISON_OUTPUT")
	if not require(not output.is_empty() and DirAccess.make_dir_recursive_absolute(output)==OK,"Output directory unavailable"):return
	if not require(DisplayServer.get_name()!="headless","Native renderer required for captures"):return
	var source: Variant=JSON.parse_string(FileAccess.get_file_as_string(SOURCE_PATH))
	if not require(source is Dictionary,"Curriculum source is unavailable"):return
	var fact: Dictionary={}
	for candidate: Dictionary in source.get("segments",{}).get(SOURCE_SEGMENT,{}).get("concepts",[]):
		if candidate.get("slug","")==SOURCE_SLUG:fact=candidate.duplicate(true);break
	if not require(not fact.is_empty(),"The authoritative current/charge-flow fact was not found"):return
	fact.id=SOURCE_SLUG
	var stage:={"index":0,"id":SOURCE_SEGMENT,"title":"Electrical quantities","course":"ELM253","prerequisites":["charge"],"trusted_facts":[fact]}
	# Both revisions' production SegmentPlan._diagram_for selects conductor
	# for this title. Give the baseline its existing static diagram as well.
	var item:={"id":"current-comparison","concept_ids":[SOURCE_SLUG],"method":"explain","diagram":"conductor","narration":fact.text,"teacher_id":"mr_bro","completion_requirements":[SOURCE_SLUG]}
	var slide:=Slides.build(stage,item)
	if not require(slide.get("ok",false),"Production fallback rejected the source: "+str(slide.get("errors",[]))):return
	slide.id="current-charge-flow-comparison";slide.segment=0
	var accepted:=slide.duplicate(true)
	var activity: Dictionary={"phase":"lesson","lecture_presentation_slide":slide}
	var beat_index:=-1
	var beat_id:="static"
	var selected_narration:=str(item.narration)
	var animation_time:=0.
	if int(slide.get("presentation_version",1))>=2:
		# Keep this fixture parsable on e7, where these v2 helpers do not exist.
		var visuals: RefCounted=load("res://scripts/campus/academics/classroom_visuals.gd").new()
		for method in ["prepare_presentation","apply_presentation_beat","presentation_command"]:
			if not require(visuals.has_method(method),"Missing v2 helper: "+method):return
		if not require(bool(visuals.call("prepare_presentation",activity,slide,100.)),"Presentation preparation failed"):return
		for index in slide.get("beats",[]).size():
			if str(slide.beats[index].get("id",""))=="direction":beat_index=index;break
		if not require(beat_index>=0,"Updated current presentation has no direction teaching beat"):return
		for index in range(beat_index+1):
			if not require(bool(visuals.call("apply_presentation_beat",activity,index,100.)),"Applying teaching beat failed"):return
		animation_time=3.
		for id: String in activity.get("presentation_playbacks",{}):
			if not require(bool(visuals.call("presentation_command",activity,id,{"op":"seek","value":animation_time},100.)),"Animation seek failed"):return
			if not require(bool(visuals.call("presentation_command",activity,id,{"op":"pause"},100.)),"Animation pause failed"):return
		beat_id=str(slide.beats[beat_index].id);selected_narration=str(slide.beats[beat_index].narration)
	root.size=Vector2i(1280,720)
	DisplayServer.window_set_size(Vector2i(1280,720));DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var world:=Node3D.new();root.add_child(world)
	var environment:=WorldEnvironment.new();var settings:=Environment.new()
	settings.background_mode=Environment.BG_COLOR;settings.background_color=Color("c5d2dc")
	settings.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;settings.ambient_light_color=Color.WHITE;settings.ambient_light_energy=.8
	environment.environment=settings;world.add_child(environment)
	var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-35,-30,0);light.light_energy=.7;world.add_child(light)
	box(world,Vector3(0,1.9,-.14),Vector3(12,4,.16),Color("d8e0e4"))
	box(world,Vector3(0,0,3),Vector3(12,.06,10),Color("76818c"))
	box(world,Vector3(0,2.18,-.025),Vector3(5.83,2.68,.10),Color("243b4b"))
	box(world,Vector3(0,2.18,.035),Vector3(5.7,2.55,.04),Color("f5f6f1"))
	var board:=Board.new();world.add_child(board)
	board.mount_on_whiteboard(Vector3(0,2.18,.06),Vector3.BACK,Vector2(5.7,2.55));board.set_room_active(true)
	var camera:=Camera3D.new();camera.fov=60.;world.add_child(camera);camera.current=true
	camera.position=Vector3(.7,1.35,6.5);camera.look_at(Vector3(0,2.05,0))
	var visible:=State.visible_slide(activity,0)
	board.show_presentation_slide(visible)
	for index in 10:await process_frame
	await RenderingServer.frame_post_draw
	if not require(root.get_texture().get_image().save_png(output+"/current-flow-seated.png")==OK,"Seated capture failed"):return
	if not require(board.viewport.get_texture().get_image().save_png(output+"/current-flow-board.png")==OK,"Board capture failed"):return
	var report:={"scope":"Same authoritative source and production Slides.build fallback rendered on the production physical board in an isolated native scene. No Main gameplay or AI provider.","source_revision":OS.get_environment("LABVOLT_PRESENTATION_COMPARISON_REVISION"),"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"window":[1280,720],"camera_distance_m":6.5,"source_path":SOURCE_PATH,"source_segment":SOURCE_SEGMENT,"source_fact":fact,"source_text_sha256":str(fact.text).sha256_text(),"input_stage":stage,"input_item":item,"presentation_id":slide.id,"presentation_version":int(slide.get("presentation_version",1)),"origin":slide.get("origin",""),"reviewed_template":slide.get("reviewed_template",false),"concept_family":slide.get("concept_family",""),"selected_beat_index":beat_index,"selected_beat_id":beat_id,"selected_narration":selected_narration,"complete_narration":slide.get("narration",item.narration),"animation_time":animation_time,"accepted_document":accepted,"rendered_document":visible}
	var file:=FileAccess.open(output+"/comparison.json",FileAccess.WRITE)
	if not require(file!=null,"Comparison metadata could not be written"):return
	file.store_string(JSON.stringify(json_value(report),"\t"));file.close()
	print("PRESENTATION_COMPARISON PASS "+str(slide.get("origin",""))+" beat="+beat_id)
	world.queue_free();await process_frame;quit(0)
