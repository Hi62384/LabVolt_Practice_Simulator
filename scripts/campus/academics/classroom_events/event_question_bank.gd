extends RefCounted
## Host-only prefetch. Questions may be prepared for the planned curriculum,
## but selection requires every cited fact to have actually been delivered.
const Authored=preload("res://scripts/campus/academics/authored_assessment.gd")
const VERSION:=1
const ROOT:="user://lecture_content/event_questions_v1"
const MAX_ATTEMPTS:=3

static func prefetch(client: Node,activity: Dictionary,current: Callable) -> void:
	if not current.is_valid() or not current.call():return
	var state: Dictionary=activity.get_or_add("private_event_bank",{})
	if state.get("pending",false) and Time.get_ticks_msec()-int(state.get("started_at",0))>70000:
		state.nonce=int(state.get("nonce",0))+1;_fail(state,"Classroom question preparation timed out.")
	if state.get("ready",false) or state.get("pending",false) or int(state.get("attempts",0))>=MAX_ATTEMPTS:return
	if Time.get_ticks_msec()<int(state.get("retry_at",0)):return
	var project:={"course_id":activity.get("course",""),"week":activity.get("week",1),"difficulty":activity.get("difficulty",2)}
	if not state.has("context"):
		state.context=Authored.context(project,activity.get("teaching",{}))
		if state.context.has("error"):state.error=state.context.error;state.attempts=MAX_ATTEMPTS;return
		var saved:=_cached(state.context)
		if not saved.is_empty():state.questions=saved;state.ready=true;state.cache_hit=true;return
	if not is_instance_valid(client) or not client.ready_for_class() or bool(client.get("busy")):return
	state.pending=true;state.attempts=int(state.get("attempts",0))+1;state.started_at=Time.get_ticks_msec()
	state.nonce=int(state.get("nonce",0))+1
	_request(client,state,current,int(state.nonce))

static func _respond(client: Node,prompt: String,guard: Callable,review: bool=false) -> Dictionary:
	if client.has_method("respond_lecture_content"):return await client.respond_lecture_content(prompt,25.,2400 if review else 5000,"event_review" if review else "event_questions",guard)
	if client.has_method("respond_class_plan"):return await client.respond_class_plan(prompt,25.)
	return await client.respond(prompt,25.)

static func _request(client: Node,state: Dictionary,current: Callable,nonce: int) -> void:
	var guard:=func():return current.is_valid() and current.call() and bool(state.get("pending",false)) and int(state.get("nonce",0))==nonce
	var ctx: Dictionary=state.context
	var prompt:="Author 8 short classroom practice questions covering the supplied curriculum in prerequisite order. Use only choice and numeric kinds. Include at least one question for the first learning objective, and numeric applications when supported. Each question should take 15–50 seconds. Questions must be self-contained, unambiguous, and assess only their cited facts. Numeric calculations use the supplied whitelisted operations; never invent numerical keys. Do not put an answer in its prompt. Choice answers must be exact meaningful phrases occurring once in their cited facts, with three distinct definitely incorrect distractors. Return JSON only {\"version\":2,\"questions\":[{\"kind\":\"choice\",\"prompt\":\"Which ...?\",\"sources\":[0],\"answer\":\"exact phrase\",\"distractors\":[\"wrong A\",\"wrong B\",\"wrong C\"]},{\"kind\":\"numeric\",\"prompt\":\"Practical setting.\",\"sources\":[1],\"task\":{\"operation\":\"listed operation\",\"parameters\":{}}}]}. Previous issue: "+str(state.get("error","")).left(400)+" Curriculum: "+JSON.stringify(ctx)
	var result:=await _respond(client,prompt,guard)
	if not guard.call():
		if int(state.get("nonce",0))==nonce:state.pending=false
		return
	var parser:=JSON.new()
	var raw: Variant=parser.data if result.get("ok",false) and parser.parse(str(result.get("text","")))==OK else null
	var checked:=Authored.validate(raw,ctx,false)
	if checked.has("error") or checked.get("questions",[]).size()<4:
		_fail(state,str(checked.get("error","At least four usable questions are needed.")));return
	var items: Array=[]
	for index in checked.questions.size():
		var q: Dictionary=checked.questions[index]
		if q.kind not in ["choice","numeric"]:_fail(state,"Classroom questions must be short choices or numerical applications.");return
		items.append({"index":index,"question":q.prompt,"options":q.options,"answer":q.answer,"sources":q.source_indices.map(func(i):return ctx.sources[i].text)})
	var review:=await _respond(client,Authored.review_prompt(ctx,checked),guard,true)
	if not guard.call():
		if int(state.get("nonce",0))==nonce:state.pending=false
		return
	var approved:=Authored.review_result(str(review.get("text","")),items.size()) if review.get("ok",false) else {"error":"Question review was unavailable."}
	if approved.has("error"):_fail(state,str(approved.error));return
	state.pending=false;state.ready=true;state.questions=checked.questions;state.erase("error")
	_store(ctx,raw)

static func _fail(state: Dictionary,error: String) -> void:
	state.pending=false;state.error=error;state.retry_at=Time.get_ticks_msec()+int(pow(2.,int(state.get("attempts",1)))*1000.)

static func available(activity: Dictionary,used: Array=[]) -> Array[Dictionary]:
	var state: Dictionary=activity.get("private_event_bank",{})
	if not state.get("ready",false):return []
	var taught: Dictionary=activity.get("lecture_taught_facts",{})
	var result: Array[Dictionary]=[]
	for q in state.get("questions",[]):
		if not q is Dictionary or q.get("source_ids",[]).is_empty():continue
		if q.source_ids.all(func(id):return taught.has(str(id))) and identity(q) not in used:result.append(q)
	return result

static func identity(question: Dictionary) -> String:
	return JSON.stringify([question.get("prompt",""),question.get("answer"),question.get("source_ids",[])]).sha256_text()

static func choices(question: Dictionary) -> Dictionary:
	var q:=question.duplicate(true)
	if not q.get("options",[]).is_empty():return q
	if q.get("answer_type","")!="lecture_numeric":return {}
	var answer:=float(q.get("answer",NAN))
	if not is_finite(answer):return {}
	var suffix:=" "+str(q.unit) if not str(q.get("unit","")).is_empty() else ""
	q.options=[_number(answer)+suffix]
	if not Authored.Quantity.check(q,q.options[0]).correct:return {}
	for candidate in [answer*.5,answer*1.5,-answer,answer+1.,answer-1.,answer+2.,answer+10.]:
		var label:=_number(candidate)+suffix
		if label not in q.options and not Authored.Quantity.check(q,label).correct:q.options.append(label)
		if q.options.size()==4:break
	if q.options.size()!=4:return {}
	q.answer=0;q.answer_type="choice";q.kind="choice";q.input={"kind":"choice","options":[]}
	return q

static func _number(value: float) -> String:
	if value!=0. and (absf(value)<.0001 or absf(value)>1e9):
		var exponent:=floori(log(absf(value))/log(10.))
		return String.num(value/pow(10.,exponent),9)+"e"+str(exponent)
	return String.num(value,9)

static func _cached(ctx: Dictionary) -> Array:
	var path:=ROOT+"/"+str(ctx.fingerprint)+".json"
	if not FileAccess.file_exists(path):return []
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>60000:return []
	var saved: Variant=JSON.parse_string(file.get_as_text())
	if not saved is Dictionary or saved.get("version")!=VERSION or not saved.get("reviewed",false):return []
	var checked:=Authored.validate(saved.get("draft"),ctx,false)
	return checked.get("questions",[]) if not checked.has("error") else []

static func _store(ctx: Dictionary,draft: Dictionary) -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))!=OK:return
	var path:=ROOT+"/"+str(ctx.fingerprint)+".json"
	var file:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null:return
	file.store_string(JSON.stringify({"version":VERSION,"reviewed":true,"draft":draft}));file.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))
	var files:=DirAccess.get_files_at(ROOT)
	if files.size()<=64:return
	var ordered: Array=[]
	for name in files:
		if name.ends_with(".json"):ordered.append({"path":ROOT+"/"+name,"time":FileAccess.get_modified_time(ROOT+"/"+name)})
	ordered.sort_custom(func(a,b):return a.time<b.time)
	for index in maxi(0,ordered.size()-64):DirAccess.remove_absolute(ProjectSettings.globalize_path(ordered[index].path))
