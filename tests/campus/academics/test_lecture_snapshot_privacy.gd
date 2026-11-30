extends SceneTree
const School=preload("res://scripts/school_session.gd")
const Authored=preload("res://scripts/campus/academics/authored_assessment.gd")

class Rooms extends Node:
	var classes:={}
class Game extends Node:
	var lecture_classes:=Rooms.new()
	func _init() -> void:add_child(lecture_classes)

func _initialize() -> void:
	var school:=School.new()
	var game:=Game.new()
	school.game=game
	school.mode="Class";school.phase="assignment";school.assessment_id="active"
	var mark:={"engine":Authored.ENGINE,"score":50.,"feedback":[{"id":"q1","prompt":"Solve the given problem.","correct":false,"fraction":.5,"expected":"private numerical key","explanation":"private reasoning","reason":"private criterion","detail":{"rubric":"private rubric"}}]}
	var record:={"id":"grade","assessment_id":"active","written_result":mark,"submitted_work":{"private":"private source"}}
	var public:=school._public_grade_record(record)
	assert(public.written_result.score==50. and public.written_result.feedback[0].fraction==.5)
	assert("private" not in JSON.stringify(public) and not public.has("submitted_work"))
	assert(record.written_result.feedback[0].expected=="private numerical key")
	# The owner may review an individual worked correction after every student's
	# attempt has closed; the project itself never contains the full answer key.
	school.phase="complete"
	assert(school._public_grade_record(record).written_result.feedback[0].expected=="private numerical key")
	school.mode="Freeplay";school.phase="freeplay"
	game.lecture_classes.classes.room={"id":"active","phase":"assignment"}
	assert("private" not in JSON.stringify(school._public_grade_record(record)))
	game.lecture_classes.classes.clear()
	assert(school._assessment_closed("active"))
	var assignment:={"engine":Authored.ENGINE,"course_id":"MTH147","kind":"lecture","title":"Fixture","questions":[{"id":"q1","kind":"numeric","prompt":"Solve the supplied problem.","answer":42.,"rubric":["secret"],"task":{"operation":"secret"},"source_ids":["secret"],"answer_type":"lecture_numeric","input":{"kind":"number"}}],"curriculum_source":{"private":true},"draft":{"private":true}}
	for marked in [true,false]:
		var safe:=Authored.public_copy(assignment,marked)
		assert(safe.questions.size()==1)
		for key in ["answer","rubric","task","source_ids"]:assert(not safe.questions[0].has(key))
		assert(not safe.has("draft") and not safe.has("curriculum_source"))
	school.free();game.free()
	print("LECTURE_SNAPSHOT_PRIVACY PASS: early marks, reconnect records, room and formal closure, full keys withheld")
	quit()
