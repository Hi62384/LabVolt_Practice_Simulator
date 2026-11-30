extends SceneTree
const Pending=preload("res://scripts/campus/academics/pending_assessment.gd")
const GradePolicy=preload("res://scripts/campus/academics/grade_policy.gd")

class Client extends Node:
	var busy:=false
	var fail:=true
	func ready_for_class() -> bool:return true
	func respond_class_plan(_prompt: String,_timeout: float) -> Dictionary:
		if fail:return {"ok":false,"error":"Unavailable"}
		return {"ok":true,"text":'{"items":[{"index":1,"criteria":[1,0.5],"feedback":"Include the unit."}]}'}

class Game extends Node:
	var host_openai: Node
	var lecture_classes: Node
	var faculty: Node

class School extends "res://scripts/school_session.gd":
	var saved: Dictionary={}
	func _persist_archive(value: Dictionary) -> Error:
		saved=value.duplicate(true)
		return OK
	func _notice(_peer: int,message: String) -> void:print(message)
	func broadcast() -> void:pass
	func _remember_human_assessment(_paper: Dictionary) -> void:pass

func _initialize() -> void:call_deferred("run")
func run() -> void:
	var client:=Client.new()
	var game:=Game.new()
	game.host_openai=client
	root.add_child(game)
	game.add_child(client)
	var school:=School.new()
	root.add_child(school)
	school.set_process(false)
	school.game=game
	var id:=GradePolicy.attempt_id("class-1","student")
	var enrollment:={"id":id,"profile":"student","assessment_id":"class-1","class_authority_role":"host"}
	assert(Pending.enroll(school.archive,[enrollment],school._persist_archive)==OK)
	var paper:={"identity":"student","owner":1,"assessment_id":"class-1","class_round":1,"lesson":false,"answers":{"0":"0","1":"Because of the circuit."},"mark":{},"revision":0,"project":{"course_id":"ETY155","questions":[{"options":["yes","no"],"answer":0,"unit":"","explanation":"Yes."},{"options":[],"answer_type":"explanation","prompt":"Why?","rubric":["Circuit reason","Correct unit"],"unit":"","answer":"","explanation":""}]}}
	school.papers[1]=paper
	school._mark(paper,false)
	assert(paper.grading_pending and school.saved.student[id].has("submitted_work"))
	paper.owner=0;paper.stowed=true
	school._restore_submitted_papers(7,"someone-else")
	assert(paper.owner==0 and paper.stowed)
	school._restore_submitted_papers(7,"student")
	assert(paper.owner==7 and not paper.stowed and paper.grading_pending)
	school._retry_explanation_grading()
	await process_frame
	assert(school.archive.student[id].has("submitted_work") and paper.mark.is_empty())
	# Restart with the durable archive: no live paper is required to settle it.
	var restart:=School.new()
	root.add_child(restart)
	restart.set_process(false)
	restart.game=game
	restart.archive=school.saved.duplicate(true)
	client.fail=false
	restart._retry_explanation_grading()
	await process_frame
	assert(not restart.archive.student[id].has("submitted_work"))
	assert(is_equal_approx(float(restart.archive.student[id].score),87.5))
	assert(restart.archive.student[id].written_result.feedback[1].fraction==0.75)
	var returned:={"owner":0,"identity":"student","mark":{"score":87.5},"stowed":true,"revision":0}
	restart.papers[4]=returned
	restart._restore_submitted_papers(8,"student")
	assert(returned.owner==8 and not returned.stowed and returned.mark.score==87.5)
	var replay: Dictionary=paper.duplicate(true)
	replay.mark={};replay.erase("grading_pending");replay.replay=true
	restart.papers[2]=replay
	restart._mark(replay,false)
	assert(replay.grading_pending and restart.explanation_practice_queue.size()==1)
	restart.explanation_retry_at=0
	restart._retry_explanation_grading()
	await process_frame
	assert(is_equal_approx(float(replay.mark.score),87.5) and not replay.has("grading_pending"))
	assert(is_equal_approx(float(restart.archive.student[id].score),87.5))
	var blank_id:=GradePolicy.attempt_id("class-2","student")
	assert(Pending.enroll(restart.archive,[{"id":blank_id,"profile":"student","assessment_id":"class-2"}],restart._persist_archive)==OK)
	var blank: Dictionary=paper.duplicate(true)
	blank.assessment_id="class-2";blank.mark={};blank.erase("grading_pending");blank.answers["1"]="  "
	restart.papers[3]=blank
	restart._mark(blank,true)
	assert(blank.grading_pending)
	client.busy=true
	restart.explanation_retry_at=0
	restart._retry_explanation_grading()
	assert(is_equal_approx(float(blank.mark.score),50.0) and not blank.has("grading_pending"))
	assert(not restart.archive.student[blank_id].has("submitted_work"))
	print("EXPLANATION_SUBMISSION PASS")
	quit()
