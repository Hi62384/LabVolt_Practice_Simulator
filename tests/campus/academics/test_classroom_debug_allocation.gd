extends SceneTree
## Production inspector/log controls with a large synthetic long-session report.
## Measures UI costs independently from GPU, provider and microphone behavior.
const Inspector=preload("res://scripts/campus/academics/classroom_debug_inspector.gd")
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")

func _initialize() -> void:run.call_deferred()

func run() -> void:
	create_timer(25.).timeout.connect(func():printerr("CLASSROOM_DEBUG_ALLOCATION TIMEOUT");quit(1))
	# Prepared geometry, source specs and beats are immutable after install;
	# repeated inspector captures must reuse their redacted views while keeping
	# completion evidence current. A new plan revision invalidates that cache.
	var authored:={"instance":1,"revision":1,"prepared_ms":5,"segment_id":"first","source_version":"source-v1","cursor":0,"minisegments":[{"id":"current","status":"planned","narration":"Charge crosses the marked wire.","prepared_slide":{"source_spec":{"text":"Charge and time.","api_key":"sk-proj-private-test-key-123456789"},"elements":[{"id":"wire","paths":[range(1000)],"command":{"diagram":"wire"}}],"beats":[{"id":"count","focus_ids":["wire"],"narration":"Count the charge."}]}}]}
	var authored_sections:={"Overview":{"course":"ELM253"},"Segments":{"segment_plans":{"0":authored}}}
	Log.snapshot("cached-plans",authored_sections,true)
	var cached: Dictionary=Log.sessions["cached-plans"]
	var builds: int=cached.plan_snapshot_cache_builds
	var first_plan: Dictionary=cached.snapshot.Segments.segment_plans["0"]
	for i in 25:
		authored.cursor=i
		authored.minisegments[0].status="executing"
		authored.minisegments[0].instructional_evidence={"caption_presented":true,"spoken_words":i+1}
		Log.snapshot("cached-plans",authored_sections,true)
	assert(cached.plan_snapshot_cache_builds==builds,"Unchanged authored presentations must not be sanitized repeatedly")
	assert(cached.snapshot.Segments.segment_plans["0"].cursor==24)
	assert(cached.snapshot.Segments.segment_plans["0"].minisegments[0].instructional_evidence.spoken_words==25)
	assert(first_plan.cursor==0 and first_plan.minisegments[0].status=="planned","Old diagnostic snapshots retain exact evidence")
	var cached_json:=JSON.stringify(cached.snapshot)
	assert(not "private-test" in cached_json and not '"paths"' in cached_json)
	assert("source_spec" in cached_json and "Count the charge." in cached_json,"Immutable authored evidence survives compact geometry")
	authored.revision=2
	authored.minisegments[0].narration="Use the repaired marked wire."
	Log.snapshot("cached-plans",authored_sections,true)
	assert(cached.plan_snapshot_cache_builds>builds and cached.snapshot.Segments.segment_plans["0"].minisegments[0].narration==authored.minisegments[0].narration)
	assert(not Log.prepare_export("cached-plans","performance").session.has("_plan_snapshot_cache"))
	var snapshot: Dictionary={}
	var entries: Array=[]
	for i in 100:entries.append({"id":i,"content":"Educational explanation with units, relationship and worked example. ".repeat(10),"trace":range(100)})
	for tab in Inspector.TABS:snapshot[tab]={"entries":entries}
	snapshot.Overview={"course":"ELM253","room":"fixture","teacher":"mr_bro"}
	var concepts: Array=[]
	for i in 20:concepts.append({"id":"quantity_"+str(i),"description":"Required explanation, relationship, symbol definitions and units.","examples":entries})
	var stages: Array=[]
	for i in 12:stages.append({"title":"Electrical quantities "+str(i+1),"concepts":concepts})
	snapshot.Curriculum.stages=stages
	Log.snapshot("fixture",snapshot)
	for i in 650:Log.record("fixture","character_ai_request",{"segment":0,"text":"Classroom narration and timing. ".repeat(12),"prior_turns":["Private conversation"],"paths":[range(500)]})
	assert(Log.sessions.fixture.events.size()==Log.MAX_EVENTS)
	assert(not "Private conversation" in JSON.stringify(Log.sessions.fixture.events))
	assert(not "paths" in JSON.stringify(Log.sessions.fixture.events))
	var objects:=int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var memory:=int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var inspector:=Inspector.new();root.add_child(inspector)
	var started:=Time.get_ticks_usec();inspector.build();inspector.show();inspector.refresh()
	var first:=float(Time.get_ticks_usec()-started)/1000.
	assert(inspector.views.is_empty() and inspector.summaries.size()==1)
	assert(inspector.view_statistics.raw_serializations==0)
	var renders: int=inspector.view_statistics.rendered_sections
	var refresh_times: Array=[]
	for i in 10:
		started=Time.get_ticks_usec();inspector.refresh();refresh_times.append(float(Time.get_ticks_usec()-started)/1000.)
	assert(inspector.view_statistics.rendered_sections==renders,"Unchanged visible data must not rebuild controls")
	var initial_delta:=int(Performance.get_monitor(Performance.OBJECT_COUNT))-objects
	assert(initial_delta<3000,"Summary inspector must not eagerly allocate hidden raw editors")
	var measurements:={"first_ms":first,"refresh_ms":refresh_times,"object_delta":initial_delta,"memory_delta":int(Performance.get_monitor(Performance.MEMORY_STATIC))-memory,"raw_controls":inspector.views.size()}
	inspector.tab_view.current_tab=Inspector.TABS.find("History");inspector.refresh(false)
	assert(inspector.rendered_value.events.size()==Inspector.PAGE_SIZE and inspector.rendered_value.matching_events==Log.MAX_EVENTS)
	var newest: int=inspector.rendered_value.events[-1].sequence
	inspector.next_page.pressed.emit()
	assert(inspector.rendered_value.events[-1].sequence==newest-Inspector.PAGE_SIZE)
	inspector.set_raw_json(true)
	assert(inspector.views.size()==1 and inspector.summaries.is_empty())
	assert(inspector.views.History.text.length()<=Inspector.RAW_CHAR_LIMIT)
	var raw: Variant=JSON.parse_string(inspector.views.History.text)
	assert(raw is Dictionary and raw.events.size()==Inspector.PAGE_SIZE)
	inspector.tab_view.current_tab=Inspector.TABS.find("Curriculum");inspector.refresh(false)
	assert(inspector.views.size()==1 and not inspector.views.has("History"))
	inspector.set_raw_json(false)
	assert(inspector.views.is_empty() and inspector.summaries.size()==1)
	var tree: Tree=inspector.summaries.Curriculum
	assert(_rows(tree.get_root())<300,"Collapsed authored curriculum descendants must be created on demand")
	var stages_row: TreeItem
	for row in tree.get_root().get_children():
		if row.get_text(0)=="Stages":stages_row=row
	assert(stages_row!=null and stages_row.get_child_count()==12)
	var first_stage:=stages_row.get_first_child()
	assert(first_stage.collapsed and first_stage.get_child_count()==1)
	first_stage.collapsed=false
	await process_frame
	assert(first_stage.get_child_count()==2 and first_stage.get_metadata(0).loaded,"Expanding a row exposes the real authored fields")
	inspector.rendered_signature="";inspector.refresh(false)
	tree=inspector.summaries.Curriculum
	for row in tree.get_root().get_children():
		if row.get_text(0)=="Stages":stages_row=row
	assert(not stages_row.get_first_child().collapsed and stages_row.get_first_child().get_child_count()==2,"Visible expansions survive a refreshed snapshot")
	inspector._start_export("performance")
	var deadline:=Time.get_ticks_msec()+10000
	while inspector.export_thread!=null and Time.get_ticks_msec()<deadline:await process_frame
	assert(inspector.export_thread==null and inspector.status_label.text.begins_with("Saved to "))
	var path:=inspector.status_label.text.trim_prefix("Saved to ")
	var exported: Variant=JSON.parse_string(FileAccess.get_file_as_string(path+".json"))
	assert(exported is Dictionary and exported.snapshot.has("Performance") and not exported.snapshot.has("Curriculum"))
	inspector.close_requested.emit();await process_frame
	assert(inspector.views.is_empty() and inspector.summaries.is_empty() and not inspector.visible)
	var retained: Array=[]
	for cycle in 8:
		inspector.show();inspector.refresh();inspector.close_requested.emit();await process_frame
		retained.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	assert(retained[-1]-retained[0]<50,"Repeated opening/closing must release temporary views")
	measurements.reopen_object_counts=retained
	print("CLASSROOM_DEBUG_ALLOCATION_DATA "+JSON.stringify(measurements))
	inspector.queue_free();await process_frame
	# Retention of instructional receipts is independent of the 600-event ring.
	for i in 1200:Log.record("timeline-fixture","speech_delivery_result",{"completed":true,"dialogue":"Teaching turn "+str(i),"segment":0})
	var timeline:=Log.prepare_export("timeline-fixture","conversation")
	assert(timeline.ok and timeline.session.timeline_complete and timeline.session.teaching_timeline.size()==1200,"Journal burst: "+JSON.stringify({"count":timeline.get("session",{}).get("timeline_count",0),"retained":timeline.get("session",{}).get("teaching_timeline",[]).size(),"lost":timeline.get("session",{}).get("timeline_lost",0),"error":timeline.get("session",{}).get("timeline_error","")}))
	assert(timeline.session.teaching_timeline[0].sequence==1 and timeline.session.teaching_timeline[-1].sequence==1200)
	assert(Log.sessions["timeline-fixture"].events.size()==Log.MAX_EVENTS and not timeline.session.has("timeline_path"))
	var oldest_page:=Log.timeline_page(Log.sessions["timeline-fixture"],29,40)
	assert(oldest_page.events.size()==40 and oldest_page.events[0].sequence==1)
	var filtered:=Log.timeline_page(Log.sessions["timeline-fixture"],0,40,func(event):return int(event.sequence)%100==0)
	assert(filtered.matching_events==12 and filtered.events[-1].sequence==1200)
	Log.clear_history("timeline-fixture")
	print("CLASSROOM_DEBUG_ALLOCATION PASS")
	quit(0)

func _rows(row: TreeItem) -> int:
	if row==null:return 0
	var count:=1
	for child in row.get_children():count+=_rows(child)
	return count
