extends SceneTree
## Deterministic in-process AI fixture: no OpenAI connection or network access.
const Bank=preload("res://scripts/campus/academics/classroom_events/event_question_bank.gd")
const Authored=preload("res://scripts/campus/academics/authored_assessment.gd")

class Fixture extends Node:
	var busy:=false
	var connected:=true
	var calls: Array[String]=[]
	var reject:=false
	var malformed:=false
	var delay:=0.
	var draft: Dictionary={}
	func ready_for_class() -> bool:return connected
	func respond_lecture_content(_prompt: String,_seconds: float,_tokens: int,purpose: String,_guard: Callable) -> Dictionary:
		calls.append(purpose)
		var invalid:=reject
		if delay>0.:await get_tree().create_timer(delay).timeout
		if purpose=="event_questions":return {"ok":true,"text":"invalid json" if malformed else JSON.stringify(draft)}
		var decisions: Array=[]
		for index in draft.questions.size():decisions.append({"index":index,"valid":not invalid,"reason":"fixture ambiguity" if invalid else "fixture supported"})
		return {"ok":true,"text":JSON.stringify({"decisions":decisions})}

func _initialize() -> void:call_deferred("run")

func _activity() -> Dictionary:
	return {"id":"event-fixture","course":"ETY155","week":3,"difficulty":2,"lecture_taught_facts":{},"teaching":{"presentation_id":"event-bank-fixture-v1","stages":[
		{"id":"units","objective_ids":["units"],"steps":["Current is measured in amperes.","Voltage is measured in volts.","Resistance is measured in ohms."]},
		{"id":"relationship","objective_ids":["relationship"],"steps":["Ohm's law gives current as voltage divided by resistance: I = V / R."]}
	]}}

func _draft() -> Dictionary:
	return {"version":2,"questions":[
		{"kind":"choice","prompt":"Which unit measures electric current?","sources":[0],"answer":"amperes","distractors":["volts","ohms","watts"]},
		{"kind":"choice","prompt":"Which unit measures electrical potential difference?","sources":[1],"answer":"volts","distractors":["amperes","ohms","watts"]},
		{"kind":"choice","prompt":"Which unit measures electrical resistance?","sources":[2],"answer":"ohms","distractors":["amperes","volts","watts"]},
		{"kind":"numeric","prompt":"Find the current in a resistor branch supplied by a DC source.","sources":[3],"task":{"operation":"ohm_current","parameters":{"voltage":12,"resistance":1000}}}
	]}

func run() -> void:
	create_timer(20.).timeout.connect(func():quit(1))
	var activity:=_activity()
	var ctx:=Authored.context({"course_id":activity.course,"week":activity.week,"difficulty":activity.difficulty},activity.teaching)
	assert(not ctx.has("error"))
	var cache_file:=ProjectSettings.globalize_path(Bank.ROOT+"/"+str(ctx.fingerprint)+".json")
	if FileAccess.file_exists(cache_file):assert(DirAccess.remove_absolute(cache_file)==OK)
	var fixture:=Fixture.new();fixture.draft=_draft();root.add_child(fixture)
	Bank.prefetch(fixture,activity,func():return true)
	assert(activity.private_event_bank.get("ready",false),str(activity.private_event_bank))
	assert(fixture.calls==["event_questions","event_review"])
	for index in 20:Bank.prefetch(fixture,activity,func():return true)
	assert(fixture.calls.size()==2,"A ready event bank repeated AI calls")
	assert(Bank.available(activity).is_empty(),"Planned material became assessable before teaching")
	activity.lecture_taught_facts[ctx.sources[0].id]=true
	assert(Bank.available(activity).size()==1)
	for source in ctx.sources:activity.lecture_taught_facts[source.id]=true
	assert(Bank.available(activity).size()==4)
	var saved:=_activity();fixture.connected=false
	Bank.prefetch(fixture,saved,func():return true)
	assert(saved.private_event_bank.get("cache_hit",false) and Bank.available(saved).is_empty())
	assert(fixture.calls.size()==2 and FileAccess.file_exists(cache_file))
	fixture.connected=true;fixture.reject=true
	var failed:=_activity();failed.private_event_bank={"context":ctx}
	for attempt in 3:
		failed.private_event_bank.retry_at=0
		Bank.prefetch(fixture,failed,func():return true)
		assert(not failed.private_event_bank.get("ready",false) and failed.private_event_bank.attempts==attempt+1)
		assert(failed.private_event_bank.retry_at>Time.get_ticks_msec())
	var calls:=fixture.calls.size()
	failed.private_event_bank.retry_at=0
	Bank.prefetch(fixture,failed,func():return true)
	assert(fixture.calls.size()==calls,"Rejected event questions escaped the retry limit")
	fixture.reject=false;fixture.malformed=true
	var malformed:=_activity();malformed.private_event_bank={"context":ctx}
	Bank.prefetch(fixture,malformed,func():return true)
	assert(not malformed.private_event_bank.get("ready",false) and not malformed.private_event_bank.pending)
	fixture.malformed=false;fixture.delay=.02
	var stale:=_activity();stale.private_event_bank={"context":ctx}
	var lifetime:={"current":true}
	Bank.prefetch(fixture,stale,func():return lifetime.current)
	assert(stale.private_event_bank.pending)
	lifetime.current=false
	await create_timer(.05).timeout
	assert(not stale.private_event_bank.get("ready",false) and not stale.private_event_bank.pending)
	var timed:=_activity();timed.private_event_bank={"context":ctx}
	Bank.prefetch(fixture,timed,func():return true)
	timed.private_event_bank.started_at=Time.get_ticks_msec()-71000
	Bank.prefetch(fixture,timed,func():return true)
	assert(not timed.private_event_bank.pending and "timed out" in timed.private_event_bank.error)
	timed.private_event_bank.retry_at=0;fixture.delay=.08
	Bank.prefetch(fixture,timed,func():return true)
	assert(timed.private_event_bank.pending)
	await create_timer(.04).timeout
	assert(timed.private_event_bank.pending,"Stale generation cleared a newer request's pending flag")
	await create_timer(.16).timeout
	assert(timed.private_event_bank.get("ready",false) and timed.private_event_bank.attempts==2)
	assert(DirAccess.remove_absolute(cache_file)==OK)
	print("EVENT_QUESTION_BANK LOCAL_FIXTURE PASS generation_review=2 bounded_retries=3 cache_reused=true stale_nonce=true taught_filter=true")
	fixture.queue_free();await process_frame;quit(0)
