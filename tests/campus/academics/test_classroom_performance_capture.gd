extends SceneTree
const Capture=preload("res://scripts/campus/academics/classroom_performance_capture.gd")
func _initialize() -> void:
	var capture:=Capture.new()
	for index in 500:capture.add_frame("active_lecture",float(index+1))
	var values:=capture.frames("active_lecture")
	assert(values.size()==Capture.MAX_FRAMES)
	assert(values.front()==21.0 and values.back()==500.0)
	assert(capture.frames("paused_lecture").is_empty())
	var stats:=Capture.summarize([10.0,10.0,10.0,50.0])
	assert(is_equal_approx(stats.average_fps,50.0))
	assert(is_equal_approx(stats.one_percent_low_fps,20.0))
	assert(is_equal_approx(stats.point_one_percent_low_fps,20.0) and stats.point_one_percent_sample_count==1)
	assert(is_equal_approx(stats.median_frame_ms,10.0))
	assert(stats.p95_frame_ms==50.0 and stats.p99_frame_ms==50.0 and stats.max_frame_ms==50.0)
	assert(stats.spike_count==1 and is_equal_approx(stats.spikes_per_second,12.5))
	assert(Capture.summarize([]).sample_count==0)
	var log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
	var id:="performance-fixture"
	log.snapshot(id,{"Overview":{"phase":"lesson","activity_mode":"drawing"},"Performance":{"test":1},"Curriculum":{"test":2}})
	capture.set_sessions([id])
	assert(capture.mode=="active_lecture" and capture.activity_mode=="drawing")
	log.snapshot_overview(id,{"phase":"arrival"})
	capture.set_sessions([id])
	assert(capture.mode=="no_active_lecture" and capture.activity_mode=="preparation")
	var source:={"source_version":"v1","facts":[{"text":"Current is charge per second.","api_key":"must be omitted"}]}
	log.snapshot("cache-fixture",{"Overview":{},"Curriculum":{"source":source,"taught_facts":{}}},true)
	var sanitized: Dictionary=log.sessions["cache-fixture"].snapshot.Curriculum.source
	assert(not sanitized.facts[0].has("api_key"))
	log.snapshot("cache-fixture",{"Overview":{},"Curriculum":{"source":source,"taught_facts":{"one":true}}},true)
	assert(is_same(sanitized,log.sessions["cache-fixture"].snapshot.Curriculum.source))
	assert(log.sessions["cache-fixture"].snapshot.Curriculum.taught_facts.has("one"))
	source={"source_version":"v2","facts":[{"text":"Voltage is energy per charge."}]}
	log.snapshot("cache-fixture",{"Overview":{},"Curriculum":{"source":source,"taught_facts":{}}},true)
	assert(not is_same(sanitized,log.sessions["cache-fixture"].snapshot.Curriculum.source))
	assert(log.sessions["cache-fixture"].snapshot.Curriculum.source.facts[0].text=="Voltage is energy per charge.")
	var authored: Dictionary={"source":source,"stages":[{"title":"Voltage","text":"A unit of potential difference.","secret":"test-secret"}],"recipe":{"first":"voltage"},"provenance":"predefined","taught_facts":{}}
	log.snapshot("cache-fixture",{"Overview":{},"Curriculum":authored},true)
	var fixed: Array=log.sessions["cache-fixture"].snapshot.Curriculum.stages
	authored.taught_facts={"voltage":true}
	log.snapshot("cache-fixture",{"Overview":{},"Curriculum":authored},true)
	assert(is_same(fixed,log.sessions["cache-fixture"].snapshot.Curriculum.stages))
	assert(not fixed[0].has("secret"))
	assert(log.sessions["cache-fixture"].snapshot.Curriculum.taught_facts.voltage)
	assert(log.safe("Current is measured in A.")=="Current is measured in A.")
	assert(log.safe("Password: confidential-test")=="[redacted]")
	log.record(id,"test_event",{"password":"secret-fixture"})
	log.mark_problem(id)
	var exported: Dictionary=log.export_session(id,"marked")
	assert(exported.ok)
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(str(exported.path)+".json"))
	assert(parsed is Dictionary and parsed.export_scope=="marked" and parsed.events.size()>=2)
	assert(not FileAccess.get_file_as_string(str(exported.path)+".json").contains("secret-fixture"))
	var focused: Dictionary=log.export_session(id,"performance")
	assert(focused.ok)
	var report: Variant=JSON.parse_string(FileAccess.get_file_as_string(str(focused.path)+".json"))
	assert(report.snapshot.has("Performance") and not report.snapshot.has("Curriculum"))
	# Opt-in audio is separate from JSON and cannot be retained by default.
	var wav:=PackedByteArray();wav.resize(4844)
	for index in 4:
		wav[index]="RIFF".to_ascii_buffer()[index]
		wav[8+index]="WAVE".to_ascii_buffer()[index]
		wav[12+index]="fmt ".to_ascii_buffer()[index]
		wav[36+index]="data".to_ascii_buffer()[index]
	wav.encode_u32(4,wav.size()-8);wav.encode_u32(16,16);wav.encode_u16(20,1);wav.encode_u16(22,1)
	wav.encode_u32(24,16000);wav.encode_u32(28,32000);wav.encode_u16(32,2);wav.encode_u16(34,16);wav.encode_u32(40,wav.size()-44)
	log.remember_local_audio(id,wav)
	assert(log.local_audio_stream(id)==null)
	log.set_audio_capture(id,true);log.remember_local_audio(id,wav)
	assert(log.local_audio_stream(id)!=null and not log.audio_armed)
	var second:=wav.duplicate();second[44]=1
	log.remember_local_audio(id,second)
	assert(log.local_audio_stream(id).data[0]==wav[44],"Opt-in sample must retain only the next submitted recording")
	var audio_export: Dictionary=log.export_local_audio(id)
	assert(audio_export.ok and FileAccess.get_file_as_bytes(str(audio_export.path))==wav)
	DirAccess.remove_absolute(str(audio_export.path))
	log.clear_history(id)
	assert(log.sessions[id].events.is_empty() and not log.sessions[id].has("last_mark_us") and log.local_audio_stream(id)==null)
	var replay=preload("res://scripts/campus/academics/classroom_report_replay.gd")
	var action:={"type":"explain","executor":"explain","curriculum_fact":true,"fact_span":2,"offset":0,"count":2,"expected_fact_id":"a","expected_fact_ids":["a","b"],"covered_fact_ids":["a","b"],"delivery_validated":true}
	var fixture:={"snapshot":{"Curriculum":{"stages":[{"required_fact_ids":["a","b"]}],"taught_facts":{"a":true,"b":true}},"Runtime":{"_lecture_rng_seed":123}},"events":[{"sequence":1,"type":"speech_delivery_result","data":{"segment":0,"completed":false,"cancelled":true,"action":action}},{"sequence":2,"type":"speech_delivery_result","data":{"segment":0,"completed":true,"coverage_before":0,"coverage_after":2,"action":action}}]}
	var reproduced: Dictionary=replay.verify(fixture)
	assert(reproduced.ok and reproduced.complete and reproduced.replayed_fact_count==2 and reproduced.session_seed==123)
	fixture.events[1].data.action.expected_fact_ids=["a","wrong"]
	assert(not replay.verify(fixture).ok)
	var students=preload("res://scripts/campus/academics/classroom_students.gd")
	var pose_clock: Dictionary={}
	assert(is_equal_approx(students.advance_visual_phase(pose_clock,"wave",1.,.2,.016),.2))
	assert(is_equal_approx(students.advance_visual_phase(pose_clock,"wave",1.,.2,.016),.216))
	assert(is_equal_approx(students.advance_visual_phase(pose_clock,"wave",1.,.5,.016),.5))
	assert(is_equal_approx(students.advance_visual_phase(pose_clock,"wave",1.,.4,.016),.516))
	assert(is_equal_approx(students.advance_visual_phase(pose_clock,"wave",2.,.01,.016),.01))
	# The production revisions are Unix timestamps. Relative epsilon tests
	# would mistake distinct gestures hours apart for the same revision.
	assert(is_equal_approx(students.advance_visual_phase(pose_clock,"wave",1700000000.,.6,.016),.6))
	assert(is_equal_approx(students.advance_visual_phase(pose_clock,"wave",1700000001.,.02,.016),.02))
	capture.free()
	print("CLASSROOM_PERFORMANCE_CAPTURE PASS")
	quit(0)
