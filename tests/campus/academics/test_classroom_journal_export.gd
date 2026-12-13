extends SceneTree
## Exercises the production append-only writer, background export and companion
## JSONL beyond the old 16 MB journal cap, with recording still in progress.
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
class DelayedJournal extends "res://scripts/campus/academics/classroom_event_journal.gd":
	var release:=Semaphore.new()
	func _run() -> void:
		release.wait()
		super._run()
var failures: Array[String]=[]
func check(value: bool,message: String) -> void:
	if not value:failures.append(message);printerr(message)
func _initialize() -> void:run.call_deferred()
func run() -> void:
	# Reproduce a worker briefly starved by native rendering without relying
	# on the host scheduler's timing. Small receipts have a bounded byte budget.
	var burst:=Log.ensure("small-receipt-burst")
	check(str(burst.timeline_path).begins_with(Log.JOURNAL_FOLDER+"/"),"Internal timeline shares the report directory")
	var delayed:=DelayedJournal.new()
	check(delayed.start(burst.timeline_path)==OK,"Delayed journal failed to start")
	burst._journal=delayed
	for i in 1200:Log.record("small-receipt-burst","speech_delivery_result",{"completed":true,"segment":0,"index":i})
	var backlog:=delayed.state()
	check(int(backlog.pending)==1200 and int(backlog.pending_bytes)<delayed.MAX_PENDING_BYTES,"A brief worker stall discarded small receipts")
	delayed.release.post()
	var burst_export:=Log.prepare_export("small-receipt-burst","full")
	check(burst_export.ok and burst_export.session.timeline_complete and burst_export.session.teaching_timeline.size()==1200,"Burst receipts were not written completely")
	# The writer is still alive, but both Windows file handles must be idle.
	var journal_path:=ProjectSettings.globalize_path(str(burst.timeline_path))
	var move_data:=DirAccess.rename_absolute(journal_path,journal_path+".probe")
	check(move_data==OK,"Idle live timeline retained a file lock")
	if move_data==OK:check(DirAccess.rename_absolute(journal_path+".probe",journal_path)==OK,"Could not restore timeline probe")
	var move_index:=DirAccess.rename_absolute(journal_path+".index",journal_path+".index.probe")
	check(move_index==OK,"Idle live index retained a file lock")
	if move_index==OK:check(DirAccess.rename_absolute(journal_path+".index.probe",journal_path+".index")==OK,"Could not restore index probe")
	Log.finish_conversation_session("small-receipt-burst")
	check(not burst.active and not burst.has("_journal"),"Ended diagnostic session kept its writer")
	var finished_count:=int(burst.timeline_count)
	Log.record("small-receipt-burst","late_callback",{})
	check(int(burst.timeline_count)==finished_count and not burst.has("_journal"),"Late callback reopened an ended diagnostic session")
	var bounded:=DelayedJournal.new()
	check(bounded.start(ProjectSettings.globalize_path("user://journal-test/budget.jsonl"))==OK,"Budget journal failed to start")
	check(not bounded.append({"data":"too large"},bounded.MAX_PENDING_BYTES+1),"Pending memory budget must remain bounded")
	bounded.release.post();bounded.close()
	# Oversized detailed geometry is removed by the archive's compact policy.
	# Its original size must not reject the small payload that is actually queued.
	var compacted:=Log.ensure("compacted-heavy-event")
	compacted.detailed_recording=true
	var compact_writer:=DelayedJournal.new()
	check(compact_writer.start(compacted.timeline_path)==OK,"Compact journal failed to start")
	compacted._journal=compact_writer
	var geometry: Array=[];geometry.resize(512);geometry.fill("geometry".repeat(1250))
	var source:={"meaning":"Keep this instructional evidence.","values":[1,2],"paths":geometry}
	Log.record("compacted-heavy-event","presentation_checkpoint",source)
	var compact_backlog:=compact_writer.state()
	check(int(compact_backlog.pending)==1 and int(compact_backlog.pending_bytes)<16000 and int(compacted.timeline_lost)==0,"Discarded geometry exhausted the compact archive budget")
	source.meaning="Changed after recording";source.values[0]=999;geometry.clear()
	compact_writer.release.post()
	var compact_export:=Log.prepare_export("compacted-heavy-event","full")
	check(compact_export.ok and compact_export.session.timeline_complete and compact_export.session.teaching_timeline.size()==1,"Compacted detailed event was lost")
	if compact_export.ok and compact_export.session.teaching_timeline.size()==1:
		var saved: Dictionary=compact_export.session.teaching_timeline[0].data
		check(saved.meaning=="Keep this instructional evidence." and saved.values==[1.,2.] and not saved.has("paths"),"Queued archive payload changed when its source was edited: "+JSON.stringify(saved))
	Log.snapshot("long-class",{"Overview":{"course":"ELM253","teacher":"mr_bro","room":"fixture"}})
	var material:="A labeled diagram supports this narrated idea. ".repeat(420)
	var started:=Time.get_ticks_usec()
	for i in 1200:
		Log.record("long-class","presentation_checkpoint",{"segment":i%6,"minisegment":"mini-"+str(i),"presentation_id":"slide-"+str(i),"narration":material,"api_key":"sk-test-private-not-for-export","paths":[Vector2(2,4)]})
	var dispatch_ms:=float(Time.get_ticks_usec()-started)/1000.
	var prepared:=Log.prepare_export("long-class","full",true)
	check(prepared.ok,"Deferred export rejected")
	check(not prepared.session.has("teaching_timeline"),"Main thread loaded the complete journal")
	var worker:=Thread.new()
	worker.start(func():return Log.write_export(prepared.session,ProjectSettings.globalize_path("user://journal-test")))
	for i in 40:Log.record("long-class","speech_chunk_retry",{"index":i,"request_id":"later-"+str(i)})
	while worker.is_alive():await process_frame
	var result: Dictionary=worker.wait_to_finish()
	check(result.get("ok",false),"Background export failed: "+str(result))
	if result.get("ok",false):
		var report: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(str(result.path)+".json"))
		check(report.timeline_complete,"Long class archive was incomplete")
		check(report.teaching_timeline.size()==1200 and report.events.size()==1200,"Export did not retain its exact capture boundary")
		check(int(report.get("dropped_events",-1))==0 and int(report.inspector_evicted_events)>0,"Inspector eviction was confused with archive loss")
		var file:=FileAccess.open(str(result.path)+".jsonl",FileAccess.READ)
		check(file!=null,"Matching JSONL companion missing")
		if file!=null:
			var index:=0
			while not file.eof_reached():
				var line:=file.get_line()
				if line.is_empty():continue
				var event: Dictionary=JSON.parse_string(line)
				check(event==report.teaching_timeline[index],"JSONL event differs from JSON event "+str(index))
				check(int(event.sequence)==index+1 and event.class_id=="long-class","Event sequence or class identity lost")
				check(not event.data.has("api_key") and not event.data.has("paths"),"Private data or redundant geometry leaked")
				index+=1
			file.close()
			check(index==1200,"Companion timeline lost events")
		for suffix in [".json",".txt",".jsonl"]:
			check(not FileAccess.file_exists(str(result.path)+suffix+".part"),"Export left an incomplete temporary report")
			var output_path: String=str(result.path)+str(suffix)
			var moved:=DirAccess.rename_absolute(output_path,output_path+".probe")
			check(moved==OK,"Published report still has an open handle")
			if moved==OK:check(DirAccess.rename_absolute(output_path+".probe",output_path)==OK,"Could not restore report probe")
		var unrelated:=FileAccess.open("user://journal-test/do-not-delete.txt",FileAccess.WRITE)
		if unrelated!=null:unrelated.store_string("unrelated");unrelated.close()
		for legacy_name in ["timeline_0123456789abcdef_123.jsonl","timeline_0123456789abcdef_123.jsonl.index"]:
			var legacy:=FileAccess.open("user://journal-test/"+legacy_name,FileAccess.WRITE)
			if legacy!=null:legacy.store_string("legacy");legacy.close()
		var cleared:=Log.clear_exported_reports("user://journal-test")
		check(int(cleared.removed)==5 and int(cleared.failed)==0 and FileAccess.file_exists("user://journal-test/do-not-delete.txt"),"Report cleanup removed unrelated data or missed exported files or old journals")
	var earliest:=Log.timeline_page(Log.sessions["long-class"],30,40)
	check(earliest.events.size()==40 and earliest.events[0].sequence==1,"Disk index could not retrieve earliest page")
	Log.close_all()
	# Reopen an idle writer without truncating previously committed events.
	Log.record("long-class","session_ended",{})
	var all:=Log.prepare_export("long-class","conversation")
	check(all.session.timeline_complete and all.session.teaching_timeline.size()==1241,"Writer reopen truncated prior history")
	var blocker:=FileAccess.open("user://journal-blocker",FileAccess.WRITE)
	blocker.store_string("not a directory");blocker.close()
	var broken:=Log.ensure("storage-error")
	broken.timeline_path="user://journal-blocker/events.jsonl"
	Log.record("storage-error","presentation_checkpoint",{"meaning":"Must report failure"})
	var failed:=Log.prepare_export("storage-error","full")
	check(not failed.session.timeline_complete and int(failed.session.timeline_lost)==1,"Storage error falsely reported complete archive")
	Log.close_all()
	print("CLASSROOM_JOURNAL_EXPORT_DATA "+JSON.stringify({"events":1241,"dispatch_ms":dispatch_ms,"bytes_per_large_event":material.length(),"capture_events":1200,"worker_stall_receipts":1200,"pending_budget_bytes":delayed.MAX_PENDING_BYTES,"budget_scope":"Waiting queue serialized-size estimate; one additional detached writer batch and container overhead may coexist.","oversized_geometry_compacted":true,"queued_source_mutation_isolated":true}))
	print("CLASSROOM_JOURNAL_EXPORT ","PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
