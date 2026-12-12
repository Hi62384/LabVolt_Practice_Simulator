extends SceneTree
## Replay the FIRST actual provider source from each of the ten user reports.
## Later attempts are diagnostics only and cannot turn a failed primary green.
## No paid provider calls; structural/local checks are not independent approval.
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const CORPUS:="res://tests/procedural_animation/recorded_director_failures_20261211.json"
var failures: Array[String]=[]
var checks:=0
var cases: Array=[]
var report: Dictionary={"evidence":"Replay of original provider JSON through the current engine; no fresh generation, paid TTS or independent semantic approval.","primary_cases":[],"passed":false}

func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)
func words(value: String) -> int:return value.split(" ",false).size()
func narration(source: Dictionary) -> String:
	return " ".join(source.get("beats",[]).map(func(beat):return str(beat.get("say",""))))
func ordered_tracks(scene: Dictionary) -> Array:
	var invalid: Array=[]
	for object: Dictionary in scene.get("objects",[]):
		for channel in object.get("tracks",{}):
			var previous:=-INF
			for frame in object.tracks[channel]:
				if not frame is Array or frame.is_empty() or not is_finite(float(frame[0])) or float(frame[0])<=previous:
					invalid.append(str(object.id)+"."+str(channel));break
				previous=float(frame[0])
	return invalid

func replay(recording: Dictionary) -> void:
	var authored: Array=recording.get("attempts",[]).filter(func(attempt):return attempt.get("source") is Dictionary and attempt.source.get("beats") is Array)
	check(not authored.is_empty(),str(recording.id)+": report retains a complete authored source")
	if authored.is_empty():return
	var source: Dictionary=authored[0].source
	var original:=JSON.stringify(source)
	var text:=narration(source)
	var started:=Time.get_ticks_usec()
	var built:=Semantic.compile(source,text)
	var row: Dictionary={"id":recording.id,"attempt":authored[0].get("attempt",1),"compiled":built.get("ok",false),"error":str(built.get("error","")),"input_words":words(text),"source_beats":source.beats.size(),"compile_ms":snappedf(float(Time.get_ticks_usec()-started)/1000.,.01),"source_bytes":original.to_utf8_buffer().size(),"alternatives":[]}
	check(JSON.stringify(source)==original,str(recording.id)+": provider source remains immutable")
	check(built.get("ok",false),str(recording.id)+": first source compiles: "+str(built.get("error","")))
	if built.get("ok",false):
		var slide: Dictionary=built.slide
		var scene: Dictionary=slide.elements[0].scene
		row.compiled_beats=slide.beats.size();row.expanded_objects=scene.objects.size();row.expanded_bytes=JSON.stringify(scene).to_utf8_buffer().size()
		row.maximum_words=slide.beats.map(func(beat):return words(beat.narration)).max()
		row.pacing=built.receipt.get("pacing",{})
		row.director_tools=built.receipt.get("director_tools",[])
		row.director_cues=built.receipt.get("director_cues",[])
		row.local_quality=built.receipt.get("director_quality",{})
		row.layout=built.receipt.get("layout_check",{})
		row.sorted_tracks=ordered_tracks(scene)
		row.native_frames=[]
		check(" ".join(slide.beats.map(func(beat):return beat.narration))==text,str(recording.id)+": every original spoken word survives compilation")
		check(int(row.maximum_words)<=18,str(recording.id)+": no unbounded visual narration clause")
		check(slide.beats.size()>=ceili(float(words(text))/18.),str(recording.id)+": visual cue count covers complete narration")
		check(row.sorted_tracks.is_empty(),str(recording.id)+": all engine-generated keyframes remain strictly ordered")
		check(Document.compile(scene).get("ok",false),str(recording.id)+": scene meets production renderer bounds")
		check(row.layout.get("ok",false),str(recording.id)+": no sampled label/geometry collisions: "+JSON.stringify(row.layout.get("issues",[])))
		if not row.local_quality.is_empty():check(row.local_quality.get("ok",false),str(recording.id)+": local motion and state checks: "+JSON.stringify(row.local_quality.get("issues",[])))
		var player:=Player.new()
		check(player.load_scene(scene),str(recording.id)+": production player accepts the expanded scene")
		for at in [0.,float(scene.duration)*.85,float(scene.duration)*.2,float(scene.duration)*.85]:
			player.seek(float(at))
			check(player.numeric_errors.is_empty(),str(recording.id)+": seeking does not introduce numeric errors")
		if OS.get_environment("LABVOLT_REPLAY_CHOREOGRAPHY")=="1":
			var choreography: GDScript=load("res://scripts/campus/academics/animation_choreography.gd")
			if choreography!=null:
				var durations: Dictionary={"23-06-33":42.3,"23-17-09":38.3,"23-21-15":46.65,"23-22-54":46.65}
				var options: Dictionary={}
				for suffix in durations:
					if suffix not in str(recording.id):continue
					var speech: GDScript=load("res://scripts/campus/academics/animation_narration.gd")
					var timing: Dictionary=speech.align(slide.beats.map(func(beat):return beat.narration),float(durations[suffix]))
					options={"beat_durations":timing.durations,"timing_source":"recorded_measured_utterance_estimated_new_cues"}
					row.recorded_audio_seconds=durations[suffix]
				row.choreography=choreography.probe(slide,options)
				check(row.choreography.get("errors",[]).is_empty(),str(recording.id)+": useful explanatory progression: "+JSON.stringify(row.choreography.get("errors",[])))
		cases.append({"id":recording.id,"built":built,"row":row})
	# Any later full response is useful evidence, but never replaces a failed
	# original input in the primary success count or the assertions above.
	for alternative: Dictionary in authored.slice(1):
		var result:=Semantic.compile(alternative.source,narration(alternative.source))
		row.alternatives.append({"attempt":alternative.get("attempt",0),"compiled":result.get("ok",false),"error":str(result.get("error",""))})
	report.primary_cases.append(row)
	print("RECORDED_DIRECTOR_PRIMARY "+JSON.stringify(row))

func native_frames() -> void:
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1":return
	check(DisplayServer.get_name()!="headless","Native evidence requires a real display, not a headless framebuffer")
	if DisplayServer.get_name()=="headless":return
	var path:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	check(not path.is_empty(),"Native evidence has an explicit output directory")
	if path.is_empty():return
	DirAccess.make_dir_recursive_absolute(path)
	for index in cases.size():
		var built: Dictionary=cases[index].built
		var player:=Player.new()
		if not player.load_scene(built.slide.elements[0].scene):continue
		var viewport:=SubViewport.new();viewport.size=Vector2i(960,520);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var canvas:=Canvas.new();canvas.size=Vector2(960,520);canvas.show_progress=false;viewport.add_child(canvas)
		for beat_index in built.slide.beats.size():
			var window: Array=built.slide.beats[beat_index].animation_windows.visual
			var first:=PackedByteArray();var changed:=false
			for sample_index in 3:
				var at:=lerpf(float(window[0]),float(window[1]),float([.15,.5,.85][sample_index]))
				player.seek(at);player.playing=false
				canvas.show_checkpoint("recorded_director",player.snapshot())
				for _tick in 3:await process_frame
				await RenderingServer.frame_post_draw
				var image:=viewport.get_texture().get_image()
				check(not image.is_empty(),str(cases[index].id)+": actual native frame contains pixels")
				if image.is_empty():continue
				var pixels:=image.get_data()
				if first.is_empty():first=pixels
				elif pixels!=first:changed=true
				var filename:="replay_%02d_beat_%02d_sample_%d.png"%[index+1,beat_index+1,sample_index+1]
				check(image.save_png(path.path_join(filename))==OK,"Saved recorded source frame "+filename)
				cases[index].row.native_frames.append({"beat":beat_index,"sample":sample_index,"time":at,"file":filename})
			if built.slide.beats[beat_index].intent in ["process","continuous","transform"]:check(changed,str(cases[index].id)+": process beat "+str(beat_index+1)+" changes native pixels")
		viewport.queue_free();await process_frame

func run() -> void:
	create_timer(150.).timeout.connect(func():printerr("RECORDED_DIRECTOR_REPLAY timeout");quit(1))
	var corpus: Variant=JSON.parse_string(FileAccess.get_file_as_string(CORPUS))
	check(corpus is Array and corpus.size()==10,"All ten recorded runs participate in the replay")
	if not corpus is Array:quit(1);return
	for recording: Dictionary in corpus:replay(recording)
	await native_frames()
	report.checks=checks;report.failures=failures;report.passed=failures.is_empty()
	report.compiled_primary_count=report.primary_cases.filter(func(row):return row.compiled).size()
	var path:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if not path.is_empty():
		DirAccess.make_dir_recursive_absolute(path)
		var file:=FileAccess.open(path.path_join("recorded-director-replay.json"),FileAccess.WRITE)
		check(file!=null,"Replay evidence report is writable")
		if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	print("RECORDED_DIRECTOR_REPLAY ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," primary_compiled=",report.compiled_primary_count,"/",corpus.size())
	quit(0 if failures.is_empty() else 1)
