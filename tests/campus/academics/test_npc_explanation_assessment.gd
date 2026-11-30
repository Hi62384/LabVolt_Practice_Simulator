extends SceneTree

class Mind extends RefCounted:
	func feel(_profile: Dictionary,_event: String,_intensity: float,_at: int) -> String:return "steady"

class Faculty extends Node:
	var character_mind:=Mind.new()

class Game extends Node:
	var school:=preload("res://scripts/school_session.gd").new()
	var faculty:=Faculty.new()

class Students extends "res://scripts/campus/academics/classroom_students.gd":
	var outcomes:=0
	func proficiency(_id: String,_course: String,_base: float) -> float:return .6
	func record_practice(_id: String,_course: String,_correct: bool,_week:=0,_activity: Dictionary={},_event_id: String="",_kind: String="quiz",_safe_lab: bool=false) -> void:outcomes+=1

func _initialize() -> void:
	var game:=Game.new()
	var students:=Students.new()
	students.game=game
	var project:={"course_id":"ETY155","questions":[{"prompt":"Select","options":["yes","no"],"answer":0,"unit":"","explanation":"Yes."},{"prompt":"Explain","options":[],"answer_type":"explanation","rubric":["First idea.","Second idea."],"answer":"","unit":"","explanation":""}]}
	var activity:={"id":"class-1","course":"ETY155","week":1,"classmate_assessment":project}
	var member:={"profile":{"id":"npc-a","knowledge":.5}}
	students._assessment_step(activity,member,10.)
	assert(member.get("submitted",false) and students.outcomes==1)
	var score: float=students.records.get_value("npc-a","ETY155.last_score",-1.)
	assert(score>=0. and score<=100.)
	students._assessment_step(activity,member,11.)
	assert(students.outcomes==1)
	var malformed: Dictionary=project.duplicate(true)
	malformed.questions[1].rubric=[]
	activity.classmate_assessment=malformed
	var second:={"profile":{"id":"npc-b","knowledge":.5}}
	students._assessment_step(activity,second,12.)
	assert(not second.get("submitted",false) and students.outcomes==1)
	students.free()
	game.school.free()
	game.faculty.free()
	game.free()
	print("NPC_EXPLANATION_ASSESSMENT PASS")
	quit()
