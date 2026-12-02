extends Node
## Local process-wide frame timing. No per-frame JSON, sorting, network traffic
## or profiling of every NPC. All times are monotonic and all samples bounded.
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
const MAX_FRAMES:=480
const MAX_SPIKES:=120
const SPIKE_MS:=50.0
var game: Node
var sessions: Array[String]=[]
var mode:="no_active_lecture"
var activity_mode:="idle"
var memory_samples: Dictionary={}
var next_memory_sample_us:=0
var histories: Dictionary={}
var spikes: Array[Dictionary]=[]
var pending_costs: Dictionary={}
var latest_costs: Dictionary={}
var cost_peaks: Dictionary={}
var cost_totals: Dictionary={}
var cost_counts: Dictionary={}
var last_us:=0
var last_spike_log_us:=0
var total_spikes:=0
var was_enabled:=false

func configure(owner: Node) -> void:
	game=owner
	process_mode=Node.PROCESS_MODE_ALWAYS
	process_priority=1000

func set_sessions(ids: Array[String]) -> void:
	sessions.assign(ids)
	var active:=false
	var paused:=false
	var preparing:=false
	var activities: Dictionary={}
	for id in sessions:
		var overview: Dictionary=Log.sessions.get(id,{}).get("snapshot",{}).get("Overview",{})
		if overview.get("phase") in ["arrival","travel"]:preparing=true
		if overview.get("phase")!="lesson":continue
		if overview.get("paused",false):paused=true
		else:active=true
		var phase:=str(overview.get("activity_mode","instruction"))
		activities[phase]=true
	activity_mode="mixed_activity" if activities.size()>1 else str(activities.keys()[0]) if activities.size()==1 else "preparation" if preparing else "idle"
	mode="mixed_lectures" if active and paused else ("active_lecture" if active else ("paused_lecture" if paused else "no_active_lecture"))

func record_cost(label: String,started_us: int) -> void:
	if not was_enabled:return
	pending_costs[label]=float(pending_costs.get(label,0.0))+float(Time.get_ticks_usec()-started_us)/1000.0

func _process(_delta: float) -> void:
	var now:=Time.get_ticks_usec()
	if not is_instance_valid(game) or not game.front.in_game:
		last_us=0;pending_costs.clear()
		if was_enabled:
			histories.clear();spikes.clear();total_spikes=0;last_spike_log_us=0;latest_costs.clear()
			cost_peaks.clear();cost_totals.clear();cost_counts.clear();memory_samples.clear();next_memory_sample_us=0
		was_enabled=false
		return
	was_enabled=true
	# These are measured elapsed times from the actual audio processing
	# callbacks, not network latency or estimates of microphone loudness.
	if is_instance_valid(game.faculty):
		var faculty: Node=game.faculty
		for pair in [["tts_processing",faculty.speech_synth],["speech_playback",faculty.speech_player]]:
			var worker: Node=pair[1]
			if is_instance_valid(worker) and int(worker.diagnostic_processing_us)>last_us:
				pending_costs[pair[0]]=float(worker.diagnostic_processing_ms)
		var mic: Node=faculty.shared_microphone
		if is_instance_valid(mic) and int(mic.diagnostic.get("capture_processing_us",0))>last_us:
			pending_costs["microphone_capture"]=float(mic.diagnostic.get("capture_processing_ms",0.0))
	latest_costs=pending_costs
	pending_costs={}
	var observed_mode: String="tree_paused" if get_tree().paused else mode
	var observed_activity: String="tree_paused" if get_tree().paused else activity_mode
	var activity_key: String="activity:"+observed_activity
	if now>=next_memory_sample_us:
		next_memory_sample_us=now+1000000
		var memory:=float(Performance.get_monitor(Performance.MEMORY_STATIC))
		var memory_range: Dictionary=memory_samples.get_or_add(activity_key,{"first_bytes":memory,"min_bytes":memory,"max_bytes":memory,"last_bytes":memory,"samples":0})
		memory_range.min_bytes=minf(float(memory_range.min_bytes),memory)
		memory_range.max_bytes=maxf(float(memory_range.max_bytes),memory)
		memory_range.last_bytes=memory;memory_range.samples=int(memory_range.samples)+1
	for label in latest_costs:
		var key:=observed_mode+":"+str(label)
		var cost:=float(latest_costs[label])
		cost_peaks[key]=maxf(float(cost_peaks.get(key,0.0)),cost)
		cost_totals[key]=float(cost_totals.get(key,0.0))+cost
		cost_counts[key]=int(cost_counts.get(key,0))+1
	if last_us>0:
		var elapsed_ms:=float(now-last_us)/1000.0
		add_frame(observed_mode,elapsed_ms)
		add_frame(activity_key,elapsed_ms)
		if elapsed_ms>=SPIKE_MS and not sessions.is_empty():
			total_spikes+=1
			var spike:={"monotonic_us":now,"frame_ms":elapsed_ms,"mode":observed_mode,"activity_mode":observed_activity,"session_ids":sessions.duplicate(),"nearby_measured_cost_ms":latest_costs.duplicate(),"engine":_engine_metrics()}
			var nearby: Array=[]
			for id in sessions:
				var events: Array=Log.sessions.get(id,{}).get("events",[])
				for entry: Dictionary in events.slice(maxi(0,events.size()-5)):
					if now-int(entry.get("monotonic_us",0))<=1000000:nearby.append({"session":id,"sequence":entry.sequence,"type":entry.type,"monotonic_us":entry.monotonic_us})
			spike.nearby_events=nearby
			spikes.append(spike)
			if spikes.size()>MAX_SPIKES:spikes.pop_front()
			# The capture retains every recent spike, but avoid flooding the
			# event log with expensive work during sustained low FPS.
			if now-last_spike_log_us>=1000000:
				last_spike_log_us=now
				for id in sessions:
					if Log.sessions.has(id) and Log.sessions[id].active:Log.record(id,"frame_spike",spike)
	last_us=now

func add_frame(label: String,ms: float) -> void:
	if ms<=0.0 or not is_finite(ms):return
	if not histories.has(label):histories[label]={"values":[],"cursor":0}
	var bucket: Dictionary=histories[label]
	var values: Array=bucket.values
	if values.size()<MAX_FRAMES:values.append(ms)
	else:
		values[int(bucket.cursor)]=ms
		bucket.cursor=(int(bucket.cursor)+1)%MAX_FRAMES

func frames(label: String) -> Array:
	var bucket: Dictionary=histories.get(label,{})
	var values: Array=bucket.get("values",[])
	var cursor:=int(bucket.get("cursor",0))
	return values.slice(cursor)+values.slice(0,cursor)

static func summarize(values: Array) -> Dictionary:
	if values.is_empty():return {"sample_count":0}
	var sorted:=values.duplicate()
	sorted.sort()
	var total:=0.0
	for value in sorted:total+=float(value)
	var count:=sorted.size()
	var low_count:=maxi(1,ceili(float(count)*.01))
	var slowest:=0.0
	for index in range(count-low_count,count):slowest+=float(sorted[index])
	var extreme_count:=maxi(1,ceili(float(count)*.001))
	var extreme_slowest:=0.0
	for index in range(count-extreme_count,count):extreme_slowest+=float(sorted[index])
	var spike_count:=0
	for frame in sorted:
		if float(frame)>=SPIKE_MS:spike_count+=1
	var median: float=(float(sorted[floori(float(count-1)*.5)])+float(sorted[floori(float(count)*.5)]))*.5
	return {"sample_count":count,"window_seconds":total/1000.0,"spike_count":spike_count,"spikes_per_second":float(spike_count)*1000./total,"average_fps":1000.0*float(count)/total,"one_percent_low_fps":1000.0*float(low_count)/slowest,"point_one_percent_low_fps":1000.0*float(extreme_count)/extreme_slowest,"point_one_percent_sample_count":extreme_count,"median_frame_ms":median,"p95_frame_ms":sorted[ceili(float(count)*.95)-1],"p99_frame_ms":sorted[ceili(float(count)*.99)-1],"max_frame_ms":sorted.back()}

func _engine_metrics() -> Dictionary:
	return {"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,"physics_process_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,"static_memory_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"object_count":Performance.get_monitor(Performance.OBJECT_COUNT),"node_count":Performance.get_monitor(Performance.OBJECT_NODE_COUNT)}

func snapshot(id: String) -> Dictionary:
	var selected_mode: String="tree_paused" if get_tree().paused else mode
	var comparison: Dictionary={}
	for label in histories:comparison[label]=summarize(frames(label))
	var retained: Array=[]
	var subsystem_costs: Dictionary={}
	for key in cost_counts:
		subsystem_costs[key]={"samples":cost_counts[key],"mean_ms_when_called":float(cost_totals[key])/float(cost_counts[key]),"max_ms":cost_peaks[key]}
	for spike in spikes:
		if id in spike.session_ids:retained.append(spike)
	return {"mode":selected_mode,"current":summarize(frames(selected_mode)),"recent_frame_ms":frames(selected_mode),"comparison":comparison,"activity_mode":activity_mode,"memory_by_activity":memory_samples.duplicate(true),"spike_threshold_ms":SPIKE_MS,"recent_spikes":retained,"total_spikes_all_sessions":total_spikes,"engine":_engine_metrics(),"latest_measured_cost_ms":latest_costs,"subsystem_costs_by_mode":subsystem_costs,"measurement_notes":"Wall-clock intervals between process callbacks, machine-local. Subsystem costs are inclusive CPU elapsed times and may overlap; adjacent events are correlation, not proven causality. Engine monitors may lag a frame. GPU time and allocation counts are unavailable here. Rolling samples are not a controlled before/after benchmark."}
