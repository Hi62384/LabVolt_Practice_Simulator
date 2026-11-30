extends "res://scripts/campus/academics/classroom_events/practice_round.gd"

const TARGET_LAPS:=10
const CHECKPOINT_NAMES:=["northwest","northeast","southeast","southwest"]
var checkpoints:=PackedVector3Array()
var checkpoints_passed: Dictionary={}

func prepare_laps(id: String,ends_at: float,members: Array,low: Vector3,high: Vector3) -> bool:
	if members.is_empty() or members.size()>MAX_STUDENTS or high.x-low.x<8. or high.z-low.z<8.:return false
	var inset:=1.35
	checkpoints=PackedVector3Array([
		Vector3(low.x+inset,low.y,low.z+inset),Vector3(high.x-inset,low.y,low.z+inset),
		Vector3(high.x-inset,low.y,high.z-inset),Vector3(low.x+inset,low.y,high.z-inset)])
	event_id=id
	deadline=ends_at
	started_at=ends_at-150.
	mode="laps"
	private_assignment={"activity":"laps"}
	public_question={"prompt":"Walk the room perimeter. Participation is optional.","options":[]}
	for identity in members:participants[identity]=true
	present=participants.duplicate()
	return true

func observe_position(identity: String,position: Vector3,now: float,radius: float=1.2) -> void:
	if closed or now>=deadline or not present.has(identity) or declined.has(identity) or submissions.has(identity) or not position.is_finite():return
	var passed:=int(checkpoints_passed.get(identity,0))
	var target:=checkpoints[passed%checkpoints.size()]
	if Vector2(position.x-target.x,position.z-target.z).length_squared()>clampf(radius,1.2,2.35)*clampf(radius,1.2,2.35):return
	passed+=1
	checkpoints_passed[identity]=passed
	# The first checkpoint is the start line, rather than a completed lap.
	if passed>=TARGET_LAPS*checkpoints.size()+1:
		submissions[identity]={"correct":true,"explanation":"Completed all ten laps."}
		submitted_at[identity]=now

func snapshot(identity: String,now: float) -> Dictionary:
	var data:=super.snapshot(identity,now)
	if data.is_empty():return data
	var passed:=int(checkpoints_passed.get(identity,0))
	data.laps=clampi((passed-1)/checkpoints.size(),0,TARGET_LAPS)
	data.lap_target=TARGET_LAPS
	data.can_submit=false
	if not closed and present.has(identity) and not submissions.has(identity) and not declined.has(identity):
		data.next_checkpoint=CHECKPOINT_NAMES[passed%checkpoints.size()]
		data.checkpoint_point=checkpoints[passed%checkpoints.size()]
	return data

func submit(_host: bool,_identity: String,_id: String,_response: Variant,_now: float) -> String:
	return "unsupported"
