extends SceneTree
const Predefined=preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
var failures: Array[String]=[]
var count:=0
var statistics:={"animation":0,"diagram":0,"equation_without_diagram":0,"text_only":0,"invalid":0,"animated_presentations":0,"parameterized_presentations":0,"static_embedded_presentations":0}
var records: Array=[]
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	if not value:failures.append(message);printerr(message)
func run() -> void:
	var provider:=Provider.new()
	var codes: Array=["ELM253","ETY155","MTH147","MTH255"]
	if "--all-weeks" in OS.get_cmdline_user_args():codes.append("DGS266")
	for code in codes:
		for week in (range(1,15) if "--all-weeks" in OS.get_cmdline_user_args() else [1]):
			if not Sources.ObjectiveSource.supports(code,week):continue
			var lesson: Dictionary=provider.lesson(code,week,"lecture",420,2,147)
			var source:=Sources.build(lesson,{"course_id":code,"week":week,"kind":"lecture"})
			check(source.get("valid",source.get("errors",[]).is_empty()),"Source failed: "+str(source.get("errors",[])))
			var curriculum:=Predefined.from_source(source)
			check(curriculum.get("ok",false),"Permanent stage preparation failed: "+str(curriculum.get("errors",[])))
			for teacher in ["mr_bro","dr_volts"]:
				var state:={"lecture_taught_facts":{},"lecture_segment":0}
				for prerequisite in source.get("prerequisites",[]):state.lecture_taught_facts[str(prerequisite.id)]=true
				var index:=0
				for stage: Dictionary in curriculum.get("stages",[]):
					var facts: Array=stage.get("trusted_facts",[])
					stage.has_board=true;stage.participant_count=1;stage.procedural_animation_available=true
					var candidate:=Plans.fallback(stage,Characters.teacher(teacher),state)
					check(candidate.get("ok",false),"Fallback invalid: "+code+" "+teacher+" "+str(stage.title)+" "+str(candidate.get("errors",[])))
					if candidate.get("ok",false):
						Plans.install(state,stage,candidate.plan)
						for item in candidate.plan.minisegments:
							if item.has("prepared_slide"):
								count+=1
								var slide: Dictionary=item.prepared_slide
								var category:="animation" if slide.get("elements",[]).any(func(element):return element.kind=="animation") else "diagram" if slide.get("elements",[]).any(func(element):return element.kind=="diagram") else "equation_without_diagram" if slide.get("elements",[]).any(func(element):return element.kind=="equation") else "text_only"
								statistics[category]+=1
								var scenes: Array=slide.get("elements",[]).filter(func(element):return element.kind=="animation")
								var moving: bool=scenes.any(func(element):return element.scene.objects.any(func(object):return not object.get("bindings",{}).is_empty() or not object.get("tracks",{}).is_empty()))
								var parameterized: bool=scenes.any(func(element):return not element.scene.get("parameters",{}).is_empty())
								if moving:statistics.animated_presentations+=1
								if parameterized:statistics.parameterized_presentations+=1
								if not scenes.is_empty() and not moving and not parameterized:statistics.static_embedded_presentations+=1
								if not slide.get("ok",false):statistics.invalid+=1
								var record:={"course":code,"week":week,"teacher":teacher,"title":slide.get("title",item.purpose),"method":item.method,"category":category,"ok":slide.get("ok",false),"source":slide.get("source_text",""),"errors":slide.get("errors",[]),"beats":slide.get("beats",[]),"elements":slide.get("accepted",[])}
								records.append(record)
								check(item.prepared_slide.get("ok",false),"Unprepared "+code+" "+teacher+" "+str(item.id)+" "+str(item.purpose)+": "+str(item.prepared_slide.get("errors",[])))
								if item.prepared_slide.get("ok",false):check(item.narration==item.prepared_slide.narration,"Narration and presentation diverged")
					for fact in facts:state.lecture_taught_facts[fact.id]=true
					index+=1
	print("PRESENTATION_PREPARATION ","PASS" if failures.is_empty() else "FAIL"," (",count," prepared presentations)")
	print("PRESENTATION_QUALITY_STATISTICS ",JSON.stringify(statistics))
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var file:=FileAccess.open(argument.trim_prefix("--report="),FileAccess.WRITE)
			if file!=null:file.store_string(JSON.stringify({"statistics":statistics,"presentations":records},"\t"));file.close()
	quit(0 if failures.is_empty() else 1)
