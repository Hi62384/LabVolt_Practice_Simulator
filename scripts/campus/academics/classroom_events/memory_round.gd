extends "res://scripts/campus/academics/classroom_events/practice_round.gd"
var preview_until:=0.
var study_text:=""

func set_preview(text: String,now: float,seconds: float=7.) -> void:
	study_text=text.left(500)
	preview_until=now+seconds
	started_at=preview_until

func snapshot(identity: String,now: float) -> Dictionary:
	var data:=super.snapshot(identity,now)
	if now<preview_until:
		data.preview=true
		data.study_text=study_text
		data.preview_left=preview_until-now
		data.question={"prompt":"Memorize the concept. The question follows shortly.","options":[]}
		data.can_submit=false
	return data

func submit(host: bool,identity: String,id: String,response: Variant,now: float) -> String:
	if now<preview_until:return "previewing"
	return super.submit(host,identity,id,response,now)
