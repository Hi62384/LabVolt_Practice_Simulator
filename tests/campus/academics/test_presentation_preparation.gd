extends SceneTree
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Characters=preload("res://scripts/campus/academics/class_character_profile.gd")
var failures: Array[String]=[]
var count:=0
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	if not value:failures.append(message);printerr(message)
func run() -> void:
	for code in ["ELM253","ETY155","MTH147","MTH255"]:
		for week in (range(1,15) if "--all-weeks" in OS.get_cmdline_user_args() else [1]):
			if not Sources.ObjectiveSource.supports(code,week):continue
			var source:=Sources.build({"title":code,"kind":"lecture"},{"course_id":code,"week":week,"kind":"lecture"})
			check(source.get("valid",source.get("errors",[]).is_empty()),"Source failed: "+str(source.get("errors",[])))
			for teacher in ["mr_bro","dr_volts"]:
				var state:={"lecture_taught_facts":{},"lecture_segment":0}
				for prerequisite in source.get("prerequisites",[]):state.lecture_taught_facts[str(prerequisite.id)]=true
				var index:=0
				for objective: Dictionary in source.get("objectives",[]):
					var facts: Array=source.facts.filter(func(fact):return fact.id in objective.fact_ids)
					var stage:={"id":objective.id,"index":index,"title":objective.title,"source_fingerprint":source.source_version,"predefined_curriculum":true,"has_board":true,"trusted_facts":facts,"required_fact_ids":objective.fact_ids,"participant_count":1,"procedural_animation_available":true}
					var candidate:=Plans.fallback(stage,Characters.teacher(teacher),state)
					check(candidate.get("ok",false),"Fallback invalid: "+code+" "+teacher+" "+str(objective.title)+" "+str(candidate.get("errors",[])))
					if candidate.get("ok",false):
						Plans.install(state,stage,candidate.plan)
						for item in candidate.plan.minisegments:
							if item.has("prepared_slide"):
								count+=1
								check(item.prepared_slide.get("ok",false),"Unprepared "+code+" "+teacher+" "+str(item.id)+" "+str(item.purpose)+": "+str(item.prepared_slide.get("errors",[])))
								if item.prepared_slide.get("ok",false):check(item.narration==item.prepared_slide.narration,"Narration and presentation diverged")
					for fact in facts:state.lecture_taught_facts[fact.id]=true
					index+=1
	print("PRESENTATION_PREPARATION ","PASS" if failures.is_empty() else "FAIL"," (",count," prepared presentations)")
	quit(0 if failures.is_empty() else 1)
