extends SceneTree
const Grader=preload("res://scripts/campus/academics/explanation_grading.gd")

func _initialize() -> void:
	var payload:={"items":[{"index":1,"prompt":"Explain","rubric":["A","B"],"answer":"Some reasoning"},{"index":3,"prompt":"Why?","rubric":["C"],"answer":""}]}
	var valid:='{"items":[{"index":3,"criteria":[1],"feedback":"No answer."},{"index":1,"criteria":[1,0.5],"feedback":"Explain B further."}]}'
	var judgments:=Grader.parse(valid,payload)
	assert(judgments.size()==2 and judgments[1].fraction==0.75 and judgments[3].fraction==0.0)
	var objective:={"feedback":[{"correct":true},{"correct":false},{"correct":false},{"correct":false}],"score":25.0}
	var combined:=Grader.combine(objective,payload,judgments)
	assert(combined.score==43.75 and combined.feedback[1].fraction==0.75)
	assert(objective.feedback[1].has("fraction")==false)
	for invalid in [
		'{"items":[]}',
		'{"items":[{"index":1,"criteria":[2,0],"feedback":"No"},{"index":3,"criteria":[0],"feedback":"No"}]}',
		'{"items":[{"index":1,"criteria":[1,0],"feedback":"No"},{"index":1,"criteria":[0],"feedback":"No"}]}',
		'{"items":[{"index":1,"criteria":[1],"feedback":"No"},{"index":3,"criteria":[0],"feedback":"No"}]}',
		'{"items":[{"index":1,"criteria":[1,0],"feedback":""},{"index":3,"criteria":[0],"feedback":"No"}]}'
	]:assert(Grader.parse(invalid,payload).is_empty())
	assert(Grader.combine(objective,payload,{}).is_empty())
	assert(Grader.combine(objective,payload,{1:{"fraction":0.75,"feedback":"ok"},2:{"fraction":1.0,"feedback":"ok"}}).is_empty())
	assert(Grader.combine(objective,payload,{1:{"fraction":2.0,"feedback":"ok"},3:{"fraction":0.0,"feedback":"ok"}}).is_empty())
	print("EXPLANATION_GRADING PASS")
	quit()
