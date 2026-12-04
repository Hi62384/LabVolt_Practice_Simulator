extends RefCounted
## Deterministic cloze question for networking regressions, not AI-generation
## evidence. Delivery callbacks and the production validator establish exactly
## which trusted fact the question can assess; the live network path is real.
const Authored=preload("res://scripts/campus/academics/authored_assessment.gd")
const Completed=preload("res://tests/campus/academics/completed_lecture_fixture.gd")

static func prepare(activity: Dictionary) -> bool:
	if not Completed.deliver(activity):return false
	var project: Dictionary=activity.get("students",{}).values()[0].get("project",{}) if not activity.get("students",{}).is_empty() else activity.get("classmate_assessment",{})
	var context:=Authored.context(project,activity.teaching)
	if context.has("error"):return false
	var words:=RegEx.new()
	if words.compile("[A-Za-z][A-Za-z-]{3,}")!=OK:return false
	for source in context.sources.size():
		var fact: String=context.sources[source].text
		for word: RegExMatch in words.search_all(fact):
			var answer:=word.get_string()
			if fact.count(answer)!=1:continue
			var question:=Authored.validate_question({"kind":"choice","prompt":"Complete the taught statement: "+fact.replace(answer,"____"),"sources":[source],"answer":answer,"distractors":["an unrelated device","an unrelated process","an unrelated unit"]},context)
			if question.has("error"):continue
			activity.private_event_bank={"ready":true,"questions":[question],"source":"local_grounded_test_fixture"}
			activity.private_event_used=[]
			# The production event reservation holds the lesson while peers
			# reconnect; no artificial wait flag substitutes for that lifecycle.
			activity.lecture_curriculum=str(activity.teaching.curriculum_provenance)
			activity.ai_waiting=false
			return true
	return false
