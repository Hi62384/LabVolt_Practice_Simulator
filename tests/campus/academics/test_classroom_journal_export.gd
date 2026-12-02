extends SceneTree
## Exercises the production append-only writer, background export and companion
## JSONL beyond the old 16 MB journal cap, with recording still in progress.
const Log=preload("res://scripts/campus/academics/classroom_debug_log.gd")
var failures: Array[String]=[]
func check(value: bool,message: String) -> void:
	if not value:failures.append(message);printerr(message)
func _initialize() -> void:run.call_deferred()
func run() -> void:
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
	print("CLASSROOM_JOURNAL_EXPORT_DATA "+JSON.stringify({"events":1241,"dispatch_ms":dispatch_ms,"bytes_per_large_event":material.length(),"capture_events":1200}))
	print("CLASSROOM_JOURNAL_EXPORT ","PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
