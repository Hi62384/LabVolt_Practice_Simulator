extends SceneTree
## Replay actual archived selected provider candidates. Rendering success does
## not reapprove their science, completeness or the original narration.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Review=preload("res://scripts/campus/academics/rendered_presentation_review.gd")
const Evidence=preload("res://scripts/campus/academics/presentation_evidence.gd")
var checks:=0
var failures: Array[String]=[]
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)
func run() -> void:
	create_timer(120.).timeout.connect(func():quit(1))
	var results: Array=[]
	var candidate_count:=0
	for name in ["series_rlc","rolling_cycloid","tennis_topspin"]:
		var fixture: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/recorded_failures/"+name+".json"))
		# The historical pretty-printed selected candidates truncate nested
		# keyframes. The fixture also retains each complete provider/effective
		# JSON string; reconstruction points to that exact immutable source.
		for index in fixture.reconstructed_candidates.size():
			var selected: Dictionary=fixture.reconstructed_candidates[index]
			check(fixture.payloads.has(selected.reconstruction.source_ref),name+" replay provenance points to the preserved provider payload")
			var source: Dictionary=selected.slide.duplicate(true)
			var document:=Slide.compile(source,0)
			candidate_count+=1
			check(document.get("ok",false),name+" selected original scene "+str(index+1)+" remains structurally renderable: "+str(document.get("errors",[])))
			if not document.get("ok",false):continue
			var parts: Array=fixture.playback_timeline.filter(func(part):return int(part.segment)==index)
			var options: Dictionary={"document":document,"include_frames":true,"max_frames":18,"frame_size":Vector2i(1600,700),"scene_id":name+"_"+str(index+1),"validation_status":"recorded_replay_not_reapproved","playback_rate":float(fixture.settings.get("voice_speed",.85)),"timing_source":"representative_estimate"}
			if parts.size()==document.part_beats.size():
				options.part_durations=parts.map(func(part):return float(part.duration))
				options.part_pauses_ms=parts.map(func(part):return float(part.hold)*1000.)
				options.part_beats=document.part_beats.duplicate()
				options.presentation_start=float(parts[0].start)
				options.timing_source="recorded_audio_and_caption_timeline"
			check(options.has("part_durations"),name+" original measured timeline still matches exact speech boundaries")
			var plan:=Evidence.sample_plan(document,options)
			check(plan.frames.size()>6,name+" evidence covers more than six original states")
			if DisplayServer.get_name()=="headless":continue
			var captured:=await Review.capture(root,source,func():return true,options)
			check(captured.status=="captured",name+" real provider candidate captured through native renderer: "+str(captured.status))
			if captured.status!="captured":continue
			check(captured.frames.size()>6,name+" individual original frames preserved")
			var output:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
			var result: Dictionary={"fixture":name,"scene":index+1,"frames":captured.frames.size(),"original_preview":selected.preview_only,"reconstruction":selected.reconstruction,"timing_source":options.timing_source,"status":"rendered_not_reapproved","motion":captured.motion_analysis,"frame_metadata":captured.samples}
			results.append(result)
			if not output.is_empty():
				var folder:=output.path_join(name+"_"+str(index+1));DirAccess.make_dir_recursive_absolute(folder)
				for sheet: Dictionary in captured.contact_sheets:
					var file:=FileAccess.open(folder.path_join(sheet.name),FileAccess.WRITE);file.store_buffer(sheet.jpeg)
				for frame: Dictionary in captured.frames:
					var file:=FileAccess.open(folder.path_join(frame.name),FileAccess.WRITE);file.store_buffer(frame.jpeg)
				var file:=FileAccess.open(folder.path_join("motion-and-frames.json"),FileAccess.WRITE);file.store_string(JSON.stringify(result,"  "))
	check(candidate_count==5,"All five archived selected scenes were replayed; failed motor has no safe selected preview")
	var output:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if not output.is_empty():
		var file:=FileAccess.open(output.path_join("recorded-rendering-results.json"),FileAccess.WRITE);file.store_string(JSON.stringify({"candidate_count":candidate_count,"checks":checks,"failures":failures,"native":DisplayServer.get_name()!="headless","subjects":results.map(func(result):return {"fixture":result.fixture,"scene":result.scene,"frames":result.frames,"timing_source":result.timing_source,"status":result.status})},"  "))
	print("RECORDED_RENDERING ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," native=",DisplayServer.get_name()!="headless"," failures=",failures)
	quit(0 if failures.is_empty() else 1)
