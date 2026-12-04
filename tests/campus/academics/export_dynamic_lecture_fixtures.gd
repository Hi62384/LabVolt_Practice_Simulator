extends SceneTree
## Compile every fixture through the production source and presentation checks
## before the HTTP runner is allowed to serve it to real Main processes.
const Fixtures=preload("res://tests/campus/academics/dynamic_lecture_fixtures.gd")
const Predefined=preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Full=preload("res://tests/campus/academics/full_dynamic_lecture_fixtures.gd")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():printerr("Use -- output.json [--course=CODE --week=N --teacher=ID]");quit(2);return
	if args.size()>1:
		var course:="";var week:=1;var teacher:="mr_stone";var allow_recovery:=false
		for argument in args.slice(1):
			if argument.begins_with("--course="):course=argument.trim_prefix("--course=")
			elif argument.begins_with("--week="):week=argument.trim_prefix("--week=").to_int()
			elif argument.begins_with("--teacher="):teacher=argument.trim_prefix("--teacher=")
			elif argument=="--allow-recovery-input":allow_recovery=true
			else:printerr("Unknown fixture export option: "+argument);quit(2);return
		if course not in ["ELM253","ETY155","MTH147","MTH255"] or week<1 or week>14:printerr("Unsupported fixture course/week");quit(2);return
		var exported:=Full.build(course,week,teacher)
		var output:=FileAccess.open(args[0],FileAccess.WRITE)
		if output==null:exported.errors.append("Could not write fixture export.")
		else:output.store_string(JSON.stringify(exported,"\t"));output.close()
		if not exported.errors.is_empty():printerr(JSON.stringify(exported.errors))
		# Only the new resilience runner may feed a structurally rejected
		# composition into the actual runtime. Never excuse missing/changed
		# source material or a failed report write.
		var recovery_input: bool=allow_recovery and not exported.errors.is_empty() and exported.errors.all(func(error):return error is Dictionary and error.get("phase","") in ["source_document","strict_generated","complete_plan"]) and exported.validation.all(func(item):return item.source_unchanged)
		print("DYNAMIC_LECTURE_FIXTURES ","PASS" if exported.errors.is_empty() else "RECOVERY_INPUT" if recovery_input else "FAIL"," (",exported.items.size()," unchanged requirements, ",exported.segments," main segments; ",course," week ",week,")")
		quit(0 if exported.errors.is_empty() or recovery_input else 1);return
	var full:=Fixtures.original_source()
	var source:=Fixtures.subset(full)
	var curriculum:=Predefined.from_source(source)
	var errors: Array=[]
	if not curriculum.get("ok",false):errors.append(curriculum)
	var items:=Fixtures.items()
	var evidence: Array=[]
	for fact: Dictionary in source.facts:
		var original: Array=full.facts.filter(func(candidate):return str(candidate.id)==str(fact.id))
		if original.size()!=1 or original[0]!=fact:errors.append("Source requirement changed: "+str(fact.id))
		var item: Dictionary=items.get(str(fact.id),{})
		var stage:={"index":0,"generated_presentation":true,"presentation_session_id":"explicit_export_validation_session","trusted_facts":[fact],"title":fact.title}
		var compiled:=Slides.build(stage,item)
		if not compiled.get("ok",false):errors.append({"id":fact.id,"errors":compiled.get("errors",[]),"education":compiled.get("educational_validation",{})})
		evidence.append({"fact_id":fact.id,"source_unchanged":original.size()==1 and original[0]==fact,"compiled":compiled.get("ok",false),"beats":compiled.get("beats",[]).size()})
	if source.facts.size()!=7 or source.objectives.size()!=2 or items.size()!=7:errors.append("Fixture subset has the wrong size.")
	var file:=FileAccess.open(args[0],FileAccess.WRITE)
	if file==null:errors.append("Could not write fixture export.")
	else:file.store_string(JSON.stringify({"name":Fixtures.NAME,"scope":Fixtures.SCOPE,"source_ids":Fixtures.IDS,"source_requirements":source.facts,"items":items,"validation":evidence,"errors":errors},"\t"));file.close()
	if not errors.is_empty():printerr(JSON.stringify(errors))
	print("DYNAMIC_LECTURE_FIXTURES ","PASS" if errors.is_empty() else "FAIL"," (7 unchanged requirements, 2 main segments)")
	quit(0 if errors.is_empty() else 1)
