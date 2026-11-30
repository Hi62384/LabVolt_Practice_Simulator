extends SceneTree
## Run twice with the same isolated user directory and separate processes:
##   -- write [require-export]
##   -- read [require-export]
## This uses production persistence and trusted local fixtures, never OpenAI.
const Provider=preload("res://scripts/campus_course_provider.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Validator=preload("res://scripts/campus/academics/curriculum_validator.gd")
const Curriculum=preload("res://scripts/campus/academics/curriculum_cache.gd")
const Content=preload("res://scripts/campus/academics/lecture_content_cache.gd")
const MARKER:="user://lecture_content/restart_probe.json"
const TEACHER:="export_cache_fixture"
var checks:=0

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not check(args.size()>=1 and args[0] in ["write","read"],"Choose write or read"):return
	var exported:=not OS.has_feature("editor")
	if "require-export" in args and not check(exported,"Expected the actual exported executable, not the editor runtime"):return
	var lesson:=Provider.new().lesson("ETY155",1,"lecture",420.,0,147)
	var source:=Sources.build(lesson,{"course_id":"ETY155","week":1,"difficulty":0})
	if not check(source.errors.is_empty() and not source.facts.is_empty(),"Packed course source is unavailable"):return
	var board:={"course_id":"ETY155","difficulty":0,"source_fingerprint":source.source_version,"learning_objective":"Voltage reference consistency"}
	var action:={"type":"explain","fact":source.facts[0].text}
	var key:=Content.key_for(TEACHER,board,action,"steady")
	var user_root:=ProjectSettings.globalize_path("user://")
	var resource_root:=ProjectSettings.globalize_path("res://")
	if not check(user_root!=resource_root and Curriculum.DIRECTORY.begins_with("user://") and Content.ROOT.begins_with("user://"),"Runtime content points into packaged resources"):return
	if args[0]=="write":
		if not check(not FileAccess.file_exists(MARKER) and Curriculum.lookup(source,TEACHER,1).is_empty() and Content.variants(key).is_empty(),"Write phase needs an isolated profile"):return
		var recipe:=JSON.stringify(Validator.local_recipe(source,104729))
		if not check(Curriculum.remember(source,TEACHER,recipe)==OK,"Curriculum cache could not persist"):return
		for index in 3:
			if not check(Content.remember(key,{"text":"Validated restart fixture "+str(index)+": "+str(source.facts[0].text),"validated":true})==OK,"Explanation variant could not persist"):return
		var file:=FileAccess.open(MARKER,FileAccess.WRITE)
		if not check(file!=null,"Restart marker could not persist"):return
		file.store_string(JSON.stringify({"source":source.source_version,"key":key,"exported":exported}));file.close()
	else:
		if not check(FileAccess.file_exists(MARKER),"First process did not leave persisted content"):return
		var marker: Variant=JSON.parse_string(FileAccess.get_file_as_string(MARKER))
		if not check(marker is Dictionary and marker.get("source")==source.source_version and marker.get("key")==key and bool(marker.get("exported",false))==exported,"Restart source or runtime changed"):return
		var curriculum:=Curriculum.lookup(source,TEACHER,1)
		if not check(curriculum.get("ok",false) and curriculum.get("provenance")=="validated_cache","Fresh process could not validate persisted curriculum"):return
		var variants:=Content.variants(key)
		if not check(variants.size()==3 and variants[2].text.begins_with("Validated restart fixture 2:"),"Fresh process lost explanation variations"):return
		var changed:=source.duplicate(true);changed.source_version="changed-course-version"
		if not check(Curriculum.lookup(changed,TEACHER,1).is_empty(),"Restart admitted obsolete curriculum"):return
		board.source_fingerprint="changed-course-version"
		if not check(Content.variants(Content.key_for(TEACHER,board,action,"steady")).is_empty(),"Restart admitted obsolete explanation content"):return
	print("DYNAMIC_CACHE_RESTART PASS ",JSON.stringify({"phase":args[0],"exported":exported,"checks":checks,"live_ai":false,"variants":3,"curriculum_facts":source.facts.size()}))
	quit(0)

func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value
