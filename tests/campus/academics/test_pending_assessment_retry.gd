extends SceneTree
const Pending=preload("res://scripts/campus/academics/pending_assessment.gd")

var disk: Dictionary={}
var fail_next:=false
var writes:=0

func _initialize() -> void:call_deferred("run")

func persist(value: Dictionary) -> Error:
	if fail_next:
		fail_next=false
		return ERR_CANT_CREATE
	disk=value.duplicate(true)
	writes+=1
	return OK

func check(condition: bool,message: String) -> bool:
	if condition:return true
	push_error(message)
	quit(1)
	return false

func run() -> void:
	var archive: Dictionary={}
	var enrollment: Dictionary={"id":"class-1-student","assessment_id":"class-1","profile":"student","course_id":"ETY155","kind":"lecture","week":1,"class_authority_role":"host","gradebook_assessment_id":"lecture:1","course_attempt":1}
	fail_next=true
	if not check(Pending.enroll(archive,[enrollment],persist)==ERR_CANT_CREATE and archive.is_empty() and disk.is_empty(),"Failed enrollment mutated official archive"):return
	if not check(Pending.enroll(archive,[enrollment],persist)==OK and archive==disk and archive.student[enrollment.id].has("pending_assessment_version"),"Enrollment retry failed"):return
	var submission:={"answers":{"0":"My explanation"}}
	fail_next=true
	if not check(Pending.save_submission(archive,"student",enrollment.id,submission,persist)==ERR_CANT_CREATE and archive==disk and not archive.student[enrollment.id].has("submitted_work"),"Failed submission changed the archive"):return
	if not check(Pending.save_submission(archive,"student",enrollment.id,submission,persist)==OK and archive==disk,"Submission save failed"):return
	submission.answers["0"]="Changed later"
	if not check(archive.student[enrollment.id].submitted_work.answers["0"]=="My explanation","Saved work changed after submission"):return
	if not check(Pending.end_host_session(archive,persist,"class-1")==OK and archive.student[enrollment.id].has("submitted_work"),"Host exit discarded submitted work"):return
	var result: Dictionary=enrollment.duplicate(true)
	result.score=84.0
	fail_next=true
	if not check(Pending.settle(archive,result,persist)==ERR_CANT_CREATE and archive==disk and not archive.student[enrollment.id].has("score"),"Failed settlement changed pending credit"):return
	if not check(Pending.settle(archive,result,persist)==OK and archive==disk and float(archive.student[enrollment.id].score)==84.0,"Settlement retry lost official credit"):return
	var before: int=writes
	if not check(Pending.settle(archive,result,persist)==OK and writes==before and archive.student.size()==1,"Duplicate settlement wrote or added credit"):return
	var interrupted: Dictionary=enrollment.duplicate(true)
	interrupted.id="class-2-student";interrupted.assessment_id="class-2"
	if not check(Pending.enroll(archive,[interrupted],persist)==OK,"Interrupted class enrollment failed"):return
	fail_next=true
	if not check(Pending.end_host_session(archive,persist,"class-2")==ERR_CANT_CREATE and archive==disk and not archive.student[interrupted.id].has("score"),"Failed host reconciliation changed pending credit"):return
	if not check(Pending.end_host_session(archive,persist,"class-2")==OK and archive==disk and float(archive.student[interrupted.id].score)==0.0 and archive.student.size()==2,"Host reconciliation retry lost or duplicated credit"):return
	before_duplicate_submission()
	print("PENDING_ASSESSMENT_RETRY PASS")
	quit(0)

func before_duplicate_submission() -> void:
	var questions:=[{"answer_type":"course_term"},{"answer_type":"explanation","prompt":"Explain","rubric":["first","second"]}]
	var payload:=Pending.explanation_payload(questions,{"1":"My reasoning"})
	assert(payload.version==1 and payload.items.size()==1 and payload.items[0].index==1 and payload.items[0].answer=="My reasoning")
	questions[1].rubric[0]="changed"
	assert(payload.items[0].rubric[0]=="first")
	assert(Pending.explanation_payload([{"answer_type":"explanation","rubric":[]}],{}).is_empty())
	assert(Pending.explanation_payload([{"answer_type":"explanation","prompt":"Explain","rubric":["valid",""]}],{}).is_empty())
	var multiple:=Pending.explanation_payload([{"answer_type":"explanation","prompt":"First","rubric":["A"]},{"answer_type":"course_term"},{"answer_type":"explanation","prompt":"Second","rubric":["B"]}],{"0":"one","2":"two"})
	assert(multiple.items.size()==2 and multiple.items[0].index==0 and multiple.items[1].index==2 and multiple.items[1].answer=="two")
	var guest:={"id":"guest-paper","assessment_id":"guest-class","profile":"guest","class_authority_role":"guest"}
	var records:={}
	assert(Pending.enroll(records,[guest],persist)==OK)
	var oversized:={"answer":"x".repeat(Pending.MAX_SUBMISSION_BYTES)}
	var before_rejection:=writes
	assert(Pending.save_submission(records,"guest","guest-paper",oversized,persist)==ERR_INVALID_DATA)
	assert(writes==before_rejection and not records.guest["guest-paper"].has("submitted_work"))
	assert(Pending.save_submission(records,"guest","guest-paper",{"answer":Vector3.ONE},persist)==ERR_INVALID_DATA)
	assert(writes==before_rejection and not records.guest["guest-paper"].has("submitted_work"))
	assert(Pending.save_submission(records,"guest","guest-paper",{"answers":{"0":"first"}},persist)==OK)
	var before:=writes
	assert(Pending.save_submission(records,"guest","guest-paper",{"answers":{"0":"second"}},persist)==ERR_ALREADY_EXISTS)
	assert(writes==before and records.guest["guest-paper"].submitted_work.answers["0"]=="first")
	assert(Pending.end_host_session(records,persist,"guest-class")==OK)
	assert(records.guest["guest-paper"].submitted_work.answers["0"]=="first")
	var pending:=Pending.submitted(records)
	assert(pending.size()==1 and pending[0].profile=="guest" and pending[0].id=="guest-paper")
	pending[0].work.answers["0"]="changed"
	assert(records.guest["guest-paper"].submitted_work.answers["0"]=="first")
	var result:=guest.duplicate(true)
	result.score=75.
	fail_next=true
	assert(Pending.settle(records,result,persist)==ERR_CANT_CREATE)
	assert(records.guest["guest-paper"].submitted_work.answers["0"]=="first")
	assert(Pending.settle(records,result,persist)==OK)
	assert(records.guest["guest-paper"].score==75. and not records.guest["guest-paper"].has("submitted_work"))
	assert(Pending.submitted(records).is_empty())
