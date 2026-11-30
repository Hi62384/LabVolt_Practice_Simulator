extends RefCounted
## Uses the existing teacher_records archive and its atomic writer.
## Submitted work may be retained until its pending grade is settled.
const VERSION := 1
const MAX_SUBMISSION_BYTES := 1048576

static func explanation_payload(questions: Array, answers: Dictionary) -> Dictionary:
	var items: Array[Dictionary]=[]
	for index in questions.size():
		var question: Variant=questions[index]
		if not question is Dictionary or question.get("answer_type","")!="explanation":continue
		var rubric: Variant=question.get("rubric",[])
		if not rubric is Array or rubric.is_empty() or str(question.get("prompt","")).strip_edges().is_empty():return {}
		for criterion in rubric:
			if not criterion is String or criterion.strip_edges().is_empty():return {}
		items.append({"index":index,"prompt":str(question.get("prompt","")),"rubric":rubric.duplicate(true),"answer":str(answers.get(str(index),answers.get(str(question.get("id","")),""))).left(2000)})
	return {"version":1,"items":items} if not items.is_empty() else {}

static func submitted(archive: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for token in archive:
		if not archive[token] is Dictionary:continue
		for id in archive[token]:
			var record: Variant=archive[token][id]
			if record is Dictionary and record.get("pending_assessment_version")==VERSION and record.get("submitted_work") is Dictionary:
				result.append({"profile":str(token),"id":str(id),"work":record.submitted_work.duplicate(true)})
	return result

static func save_submission(archive: Dictionary, token: String, id: String, submission: Dictionary, persist: Callable) -> Error:
	var record: Dictionary=archive.get(token,{}).get(id,{})
	if record.get("pending_assessment_version")!=VERSION or submission.is_empty() or var_to_bytes(submission).size()>MAX_SUBMISSION_BYTES:return ERR_INVALID_DATA
	if not _json_safe(submission):return ERR_INVALID_DATA
	var encoded:=JSON.stringify(submission)
	var decoded: Variant=JSON.parse_string(encoded)
	if not decoded is Dictionary:return ERR_INVALID_DATA
	if record.has("submitted_work"):
		return OK if JSON.stringify(record.submitted_work)==JSON.stringify(decoded) else ERR_ALREADY_EXISTS
	var next:=archive.duplicate(true)
	next[token][id].submitted_work=decoded
	var error: Error=persist.call(next)
	if error!=OK:return error
	archive.clear()
	archive.merge(next,true)
	return OK

static func _json_safe(value: Variant) -> bool:
	if value==null or value is bool or value is String or value is int:return true
	if value is float:return is_finite(value)
	if value is Array:
		for item in value:
			if not _json_safe(item):return false
		return true
	if value is Dictionary:
		for key in value:
			if not key is String or not _json_safe(value[key]):return false
		return true
	return false

static func enroll(archive: Dictionary, records: Array[Dictionary], persist: Callable) -> Error:
	var next := archive.duplicate(true)
	for record in records:
		var token := str(record.get("profile",""))
		var id := str(record.get("id",""))
		if token.is_empty() or id.is_empty():return ERR_INVALID_DATA
		if next.get(token,{}).has(id):continue
		if not next.has(token):next[token]={}
		var pending := record.duplicate(true)
		pending.erase("score")
		pending["pending_assessment_version"]=VERSION
		next[token][id]=pending
	var error: Error=persist.call(next)
	if error!=OK:return error
	archive.clear();archive.merge(next,true)
	return OK

static func prepare(archive: Dictionary, record: Dictionary, persist: Callable) -> Error:
	var token := str(record.get("profile",""))
	var id := str(record.get("id",""))
	if token.is_empty() or id.is_empty():return ERR_INVALID_DATA
	if archive.get(token,{}).has(id):return OK
	var next := archive.duplicate(true)
	if not next.has(token):next[token]={}
	var pending := record.duplicate(true)
	pending.erase("score")
	pending["pending_assessment_version"]=VERSION
	next[token][id]=pending
	var error: Error=persist.call(next)
	if error!=OK:return error
	archive.clear();archive.merge(next,true)
	return OK

static func settle(archive: Dictionary, result: Dictionary, persist: Callable) -> Error:
	var token := str(result.get("profile",""))
	var id := str(result.get("id",""))
	var old: Dictionary=archive.get(token,{}).get(id,{})
	if not old.is_empty() and not old.has("pending_assessment_version"):return OK
	if token.is_empty() or id.is_empty() or not result.has("score"):return ERR_INVALID_DATA
	var next := archive.duplicate(true)
	if not next.has(token):next[token]={}
	var final := result.duplicate(true)
	final.erase("pending_assessment_version")
	next[token][id]=final
	var error: Error=persist.call(next)
	if error!=OK:return error
	archive.clear();archive.merge(next,true)
	return OK

static func withdraw(archive: Dictionary, token: String, id: String, persist: Callable) -> Error:
	if archive.get(token,{}).get(id,{}).get("pending_assessment_version")!=VERSION:return OK
	var next := archive.duplicate(true)
	next[token].erase(id)
	var error: Error=persist.call(next)
	if error!=OK:return error
	archive.clear();archive.merge(next,true)
	return OK

## Reconcile only the named session on orderly host exit. On process startup,
## every persisted class has ended because class sessions cannot resume.
static func end_host_session(archive: Dictionary, persist: Callable, session_id: String = "") -> Error:
	var next := archive.duplicate(true)
	var changed := false
	for token in next:
		var entries: Variant = next[token]
		if not entries is Dictionary:continue
		for id in entries.keys():
			var record: Variant = entries[id]
			if not record is Dictionary or record.get("pending_assessment_version") != VERSION or record.has("score"):continue
			if record.has("submitted_work"):continue
			if session_id != "" and str(record.get("assessment_id", "")) != session_id:continue
			changed = true
			if record.get("class_authority_role") == "host" and str(record.get("profile", "")) == str(token) and str(record.get("id", "")) == str(id):
				record.erase("pending_assessment_version")
				record["score"] = 0.0
				record["reason"] = "Hosted class ended before the assignment was completed."
			else:
				# Guest work is interrupted. Legacy entries have no reliable role.
				entries.erase(id)
	if not changed:return OK
	var error: Error = persist.call(next)
	if error != OK:return error
	archive.clear()
	archive.merge(next, true)
	return OK
