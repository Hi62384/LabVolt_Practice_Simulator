extends RefCounted
## Personality controls whether observed misconduct matters. A repeated observation
## is not proof of defiance; consequences require an executed prior instruction.
const INCIDENTS:=["class_message","voice_noise","phone_use","seat_departure","thrown_object","lab_hazard"]
const VERSION:=2

static func consider(person: Dictionary,evidence: Dictionary,previous: Dictionary={},now_ms: int=0) -> Dictionary:
	if not bool(evidence.get("verified",false)) or not bool(evidence.get("perceived",false)):return {}
	var kind:=str(evidence.get("kind",""))
	var phase:=str(evidence.get("phase",""))
	var event_id:=str(evidence.get("event_id",""))
	var severity:=float(evidence.get("severity",0.))
	if kind not in INCIDENTS or phase not in ["lesson","assignment"] or event_id.is_empty() or not is_finite(severity):return {}
	var record:=previous.duplicate(true)
	record.erase("decision")
	if int(record.get("version",0))!=VERSION:
		record={"version":VERSION,"events":record.get("events",[]).duplicate(),"instructions":{}}
	var recent: Array=record.get("events",[])
	if event_id in recent:return {}
	recent.append(event_id)
	if recent.size()>64:recent.pop_front()
	record.events=recent
	record.count=clampi(int(record.get("count",0))+1,1,100)
	record.last_incident=now_ms
	severity=clampf(severity,0.,1.)
	var traits: Dictionary=person.get("traits",{})
	var strict:=float(traits.get("strictness",person.get("strictness",.5)))
	var effort:=float(traits.get("teaching_effort",.5))
	var patience:=float(traits.get("patience",.5))
	var discipline:=float(traits.get("discipline",strict))
	var professionalism:=float(traits.get("professionalism",.5))
	var concern:=clampf(.32*strict+.23*discipline+.17*professionalism+.13*effort+.15*float(traits.get("interest_in_student_success",.5))-.16*float(traits.get("carelessness",.5)),0.,1.)
	var mood:=str(evidence.get("mood","steady"))
	var frustration:=.12 if mood in ["angry","irritated","frustrated"] else 0.
	var urgency:=severity*(.45+.35*float(traits.get("anger_sensitivity",.5)))+concern*.65+(1.-patience)*.12+frustration
	var action:="ignore"
	var reason:="This teacher does not consider the incident worth interrupting class."
	var safety:=kind=="lab_hazard"
	var serious:=severity>=.78 or (kind=="thrown_object" and severity>=.5)
	var instruction: Dictionary=record.get("instructions",{}).get(kind,{})
	var prior:=int(instruction.get("count",0)) if now_ms-int(instruction.get("at",-1000000))<180000 else 0
	if safety:
		action="stop_activity"
		reason="Verified laboratory hazard requires an immediate intervention."
	elif not serious and now_ms-int(record.get("last_action_at",-30000))<6000:
		reason="The previous instruction is still taking effect."
	elif not serious and concern<.24 and severity<.65:
		pass
	elif kind=="phone_use" and prior>=1 and strict>=.78 and concern>=.60:
		action="confiscate"
		reason="A verified put-away instruction was followed by renewed phone use."
	elif serious and prior>=2 and concern>.65:
		action="move" if phase=="assignment" else "remove"
		reason="Serious disruption continued after executed instructions."
	elif kind=="phone_use" and (urgency>=.62 or serious):
		action="put_away"
		reason="This teacher considers the observed phone use disruptive."
	elif serious or urgency>=.77:
		action="warning"
		reason="The teacher considers this interruption serious."
	elif urgency>=.53:
		action="remark"
		reason="The teacher chooses to address the observed behavior."
	elif urgency>=.40:
		action="look"
		reason="The teacher briefly notices the behavior."
	if action not in ["ignore","look"]:
		record.last_action_at=now_ms
		record.last_action=action
	return {"action":action,"reason":reason,"record":record,"kind":kind,"event_id":event_id,"severity":severity,"concern":concern,
		"safety":safety,"interrupt":action in ["warning","put_away","confiscate","move","remove","stop_activity"]}

## Only the host's actual gameplay result can establish a prior instruction.
static func acknowledge(record: Dictionary,decision: Dictionary,executed: bool,now_ms: int) -> void:
	if not executed or str(decision.get("action","")) not in ["warning","put_away","move"]:return
	var kind:=str(decision.get("kind",""))
	var event_id:=str(decision.get("event_id",""))
	if kind not in INCIDENTS or event_id.is_empty():return
	var instructions: Dictionary=record.get_or_add("instructions",{})
	var prior: Dictionary=instructions.get(kind,{})
	if prior.get("event_id","")==event_id:return
	var count:=int(prior.get("count",0)) if now_ms-int(prior.get("at",-1000000))<180000 else 0
	instructions[kind]={"count":mini(20,count+1),"at":now_ms,"event_id":event_id,"action":str(decision.action)}
