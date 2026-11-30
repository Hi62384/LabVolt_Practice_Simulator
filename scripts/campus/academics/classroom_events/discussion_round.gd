extends "res://scripts/campus/academics/classroom_events/practice_round.gd"
## Ungraded spoken/written contributions. Participation is never an answer key.
var topic:=""
var turn_order: Array[String]=[]
var presentations:=false

func prepare_discussion(id: String,ends_at: float,members: Array,prompt: String,is_presentation: bool=false) -> bool:
	if id.is_empty() or members.is_empty() or members.size()>MAX_STUDENTS or prompt.is_empty():return false
	event_id=id;deadline=ends_at;started_at=ends_at-60.;mode="discussion"
	topic=prompt.left(500);presentations=is_presentation
	private_assignment={"activity":"discussion"}
	public_question={"prompt":("Explain one step to your classmates, then say why it works.\n\n" if presentations else "Discuss your reasoning and one possible application.\n\n")+topic,"options":[],"discussion":true}
	for identity in members:
		if not identity is String or identity.is_empty():return false
		participants[identity]=true;turn_order.append(identity)
	present=participants.duplicate()
	return true

func current_speaker(now: float) -> String:
	if not presentations:return ""
	var available: Array[String]=[]
	for identity in turn_order:
		if present.has(identity) and not submissions.has(identity) and not declined.has(identity):available.append(identity)
	if available.is_empty():return ""
	# Bounded turns allow a quiet student to pass without freezing the activity.
	var index:=floori(maxf(0.,now-started_at)/12.)%available.size()
	return available[index]

func snapshot(identity: String,now: float) -> Dictionary:
	var data:=super.snapshot(identity,now)
	data.discussion=true;data.presentations=presentations
	data.can_decline=not closed and present.has(identity) and not submissions.has(identity) and not declined.has(identity)
	data.selected=not presentations or current_speaker(now)==identity
	data.can_submit=bool(data.can_submit) and bool(data.selected)
	var responses: Array[Dictionary]=[]
	for author in submissions:
		responses.append({"speaker":"Student %d"%(turn_order.find(author)+1),"text":str(submissions[author].get("response","")).left(500)})
	data.contributions=responses
	return data

func submit(host: bool,identity: String,id: String,response: Variant,now: float) -> String:
	if not host or closed or not is_finite(now) or now>=deadline:return "closed"
	if id!=event_id or not present.has(identity):return "not_participating"
	if presentations and current_speaker(now)!=identity:return "not_selected"
	if submissions.has(identity):return "already_submitted"
	if declined.has(identity):return "declined"
	if not response is String or response.strip_edges().length()<5 or response.length()>600:return "invalid"
	submissions[identity]={"participated":true,"response":response.strip_edges(),"explanation":"Your contribution is part of the class discussion. No academic mark is awarded."}
	submitted_at[identity]=now
	return "accepted"

func decline(host: bool,identity: String,id: String,now: float) -> String:
	if not host or closed or now>=deadline:return "closed"
	if id!=event_id or not present.has(identity):return "not_participating"
	if submissions.has(identity):return "already_submitted"
	declined[identity]=true
	return "accepted"

func reveal() -> Dictionary:return {}
