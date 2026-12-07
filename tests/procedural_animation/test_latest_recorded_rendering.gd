extends SceneTree
## Replay the exact actual_playback selections from the seven user exports.
## Passing proves reproducible native capture, never scientific approval.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Review=preload("res://scripts/campus/academics/rendered_presentation_review.gd")
const SafeEvidence=preload("res://scripts/campus/academics/animation_world_evidence.gd")
const FIXTURES:=["ac_current","derailleur","derivative","flytrap","fourier","linocut","relativity"]
const DIRECTORY:="res://tests/animation_world/recorded_failures/2026_12_06/"
var checks:=0
var failures: Array[String]=[]
var report: Dictionary={"native_renderer":false,"ai_calls":false,"semantic_approval":false,"validation_status":"unvalidated","selection":"animation.json actual_playback, not the final generation candidate","fixtures":[],"scene_count":0,"frame_count":0}

func _initialize() -> void:call_deferred("run")

func check(value: bool,label: String) -> void:
	checks+=1
	if not value:failures.append(label);push_error(label)

func write_json(path: String,value: Variant) -> void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	check(file!=null,"Diagnostic artifact can be written: "+path.get_file())
	if file!=null:file.store_string(JSON.stringify(value,"\t"));file.close()

func run() -> void:
	create_timer(150.).timeout.connect(func():quit(1))
	var native:=DisplayServer.get_name()!="headless"
	report.native_renderer=native
	var output:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	for name in FIXTURES:
		var encoded:=FileAccess.get_file_as_string(DIRECTORY+name+".json")
		var fixture: Dictionary=JSON.parse_string(encoded)
		var replay: Dictionary=fixture.get("replay",{})
		var untouched:=JSON.stringify(replay)
		check(replay.get("selected")=="actual_playback",name+": uses the exported playback selection")
		check(SafeEvidence.redact(untouched)==untouched and not untouched.contains('"session_id"'),name+": replay contains no credential-shaped strings or session identifier")
		var timeline: Dictionary=replay.timeline
		var row: Dictionary={"fixture":name,"original_approval":replay.approval_at_export,"validation_status":"unvalidated","scene_count":replay.scenes.size(),"scenes":[]}
		var elapsed:=0.
		for recorded: Dictionary in replay.scenes:
			report.scene_count+=1
			var source: Dictionary=recorded.source
			var original:=JSON.stringify(source)
			var label: String=name+"/"+str(recorded.id)
			var segment: Dictionary={}
			for entry: Dictionary in timeline.segments:
				if entry.scene_id==recorded.id:segment=entry;break
			check(not segment.is_empty(),label+": exact recorded narration timing is available")
			var document:=Slide.compile(source,0)
			check(document.get("ok",false),label+": original selected source compiles: "+str(document.get("errors",[])))
			var result: Dictionary={"scene":recorded.id,"original_status":recorded.status,"validation_status":"unvalidated","source_sha256":recorded.sanitized_source_sha256,"structurally_renderable":document.get("ok",false),"numerical":{},"compiler_normalization":{},"timing":segment,"frames":0}
			for element: Dictionary in source.elements:
				if element.get("kind")!="animation":continue
				var compiled:=Document.compile(element.scene)
				result.compiler_normalization[element.id]=compiled.get("normalization_repairs",[])
				result.numerical[element.id]=Document.numerical_report(element.scene)
			if name=="ac_current":check(result.numerical.values().any(func(value):return not value.ok and value.issues.any(func(issue):return issue.get("code")=="synchronization_mismatch")),"Actual selected AC export remains an explicit synchronization counterexample")
			if document.get("ok",false) and not segment.is_empty() and native:
				var options:=segment.duplicate(true)
				options.document=document;options.include_frames=true;options.frame_size=Vector2i(1600,700)
				options.max_frames=maxi(8,document.beats.size()*3);options.max_motion_samples=120
				options.scene_id=label;options.validation_status="unvalidated";options.playback_rate=timeline.playback_rate;options.presentation_start=elapsed
				var capture:=await Review.capture(root,source,func():return true,options)
				check(capture.get("status")=="captured",label+": isolated production renderer captures the exact selected source: "+str(capture.get("status")))
				if capture.get("status")=="captured":
					result.frames=capture.frames.size();report.frame_count+=capture.frames.size()
					result.frame_selection=capture.frame_selection
					result.samples=capture.samples
					result.motion=Review.provider_evidence(capture).motion
					check(capture.frames.size()==mini(int(options.max_frames),int(capture.frame_selection.candidate_count)) and capture.frames.size()==capture.samples.size(),label+": every selected candidate has exactly one native image; static scenes need no invented events")
					check(capture.frame_selection.uncovered_beats.is_empty(),label+": all recorded narration stages are represented")
					check(int(capture.samples[0].beat_index)==0 and is_zero_approx(float(capture.samples[0].fraction)),label+": actual initial state is captured")
					check(int(capture.samples[-1].beat_index)==document.beats.size()-1 and is_equal_approx(float(capture.samples[-1].fraction),1.),label+": actual final state is captured")
					check(capture.samples.all(func(sample):return sample.validation_status=="unvalidated" and sample.capture_source=="isolated_production_renderer"),label+": captured images cannot inherit the old semantic approval")
					check(absf(float(capture.samples[-1].presentation_seconds)-(elapsed+float(segment.duration))/float(timeline.playback_rate))<.0001,label+": frame clock retains the recorded voice rate and measured narration duration")
					if name=="ac_current":check("positive_extremum" in capture.frame_selection.selected_event_kinds and "negative_extremum" in capture.frame_selection.selected_event_kinds,"Actual AC native frames include opposite signed peaks")
					var changed:=false
					for frame: Dictionary in capture.frames:
						var image:=Image.new()
						check(image.load_jpg_from_buffer(frame.jpeg)==OK and image.get_size()==Vector2i(1600,700),label+": native frame decodes at the full replay resolution")
						if frame.jpeg!=capture.frames[0].jpeg:changed=true
					result.native_image_changes=changed
					if not output.is_empty():
						var directory:=output.path_join(name+"_"+str(recorded.id))
						check(DirAccess.make_dir_recursive_absolute(directory)==OK,label+": replay artifact directory is writable")
						write_json(directory.path_join("source.json"),source)
						write_json(directory.path_join("evidence.json"),result)
						for frame: Dictionary in capture.frames:
							var file:=FileAccess.open(directory.path_join(frame.name),FileAccess.WRITE)
							check(file!=null,label+": native frame artifact is writable")
							if file!=null:file.store_buffer(frame.jpeg);file.close()
						for sheet: Dictionary in capture.contact_sheets:
							var file:=FileAccess.open(directory.path_join(sheet.name),FileAccess.WRITE)
							if file!=null:file.store_buffer(sheet.jpeg);file.close()
			check(JSON.stringify(source)==original,label+": replay did not mutate the original selected source")
			row.scenes.append(result)
			elapsed+=float(segment.get("duration",0.))
		check(absf(elapsed-float(timeline.duration))<.0001,name+": selected scene timing spans the exact exported duration")
		check(JSON.stringify(replay)==untouched,name+": saved replay source and timeline remain immutable")
		report.fixtures.append(row)
		print("LATEST_RECORDED fixture=",name," scenes=",row.scene_count," native_frames=",row.scenes.reduce(func(total,item):return total+int(item.frames),0)," semantic_status=unvalidated")
	check(report.scene_count==11,"All eleven selected scenes in all seven exports are covered")
	if native:check(report.frame_count>=88,"All selected scenes have beginning, stages, end and event-focused native frames")
	report.checks=checks;report.failures=failures
	if not output.is_empty():write_json(output.path_join("latest-recorded-rendering.json"),report)
	print("LATEST_RECORDED_RENDERING ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," native=",native," fixtures=",report.fixtures.size()," scenes=",report.scene_count," frames=",report.frame_count," semantic_status=unvalidated failures=",JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
