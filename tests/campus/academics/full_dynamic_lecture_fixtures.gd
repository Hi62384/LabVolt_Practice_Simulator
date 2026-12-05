extends RefCounted
## TEST DATA ONLY. Converts reviewed source-specific teaching documents into
## explicit provider responses for whole-class HTTP/ENet verification. Nothing
## in the game loads this exporter or selects these compositions during play.
const Sources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Provider=preload("res://scripts/campus_course_provider.gd")
const Curriculum=preload("res://scripts/campus/academics/predefined_curriculum.gd")
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const SpeechMath=preload("res://scripts/campus/academics/speech_math.gd")
const MathSupport=preload("res://scripts/campus/academics/educational_math_support.gd")

static func build(course: String,week: int,teacher: String) -> Dictionary:
	# Ordinary lectures select seed 147 inside lesson_for_assignment so
	# assessment variation cannot alter their curriculum. Include the actual
	# provider lesson, which contributes its final worked-application objective.
	var lesson:=Provider.new().lesson_for_assignment({"course_id":course,"kind":"lecture","week":week,"difficulty":0,"seed":147})
	var source:=Sources.build(lesson,{"course_id":course,"kind":"lecture","week":week,"difficulty":0})
	var immutable:=JSON.stringify(source)
	var curriculum:=Curriculum.from_source(source)
	var errors: Array=[]
	var items: Dictionary={}
	var repair_items: Dictionary={}
	var activities: Dictionary={}
	var evidence: Array=[]
	var known: Dictionary={}
	for prerequisite: Dictionary in source.get("prerequisites",[]):known[str(prerequisite.id)]=true
	if not curriculum.get("ok",false):errors.append(curriculum)
	for stage: Dictionary in curriculum.get("stages",[]):
		var stage_entries: Array=[]
		stage.has_board=true;stage.classroom_events_available=true;stage.participant_count=2
		for fact: Dictionary in stage.get("trusted_facts",[]):
			var originals: Array=source.facts.filter(func(original):return str(original.id)==str(fact.id))
			var preserved:=originals.size()==1
			if preserved:
				# CurriculumValidator._stage moves resources to stage-level
				# capability data. All other requirement fields remain exact.
				var canonical: Dictionary=originals[0].duplicate(true)
				canonical.erase("resources")
				preserved=canonical==fact
			if not preserved:errors.append({"id":fact.id,"phase":"source_identity","error":"Production stage changed the selected source requirement."})
			var item:={"id":"fixture_"+str(items.size()),"method":"consult_notes" if teacher=="mr_bro" else "detailed_explanation","purpose":"Explain "+str(fact.title)+" from the unchanged course requirement.","concept_ids":[str(fact.id)],"depends_on":[],"narration":str(fact.text),"teacher_id":teacher}
			if fact.get("kind","")=="example" and teacher!="mr_bro":item.method="work_example"
			var legacy:=Slides.build(stage,item,Plans._diagram_for(fact))
			if not legacy.get("ok",false):errors.append({"id":fact.id,"phase":"source_document","errors":legacy.get("errors",[])})
			item.slide=_fixture_spec(_direct_spec(legacy.get("source_spec",{})),fact)
			item.narration=_narration(item.slide)
			var generated:=stage.duplicate(true)
			generated.generated_presentation=true
			generated.presentation_session_id="explicit_full_fixture_export"
			var compiled:=Slides.build(generated,item)
			if not compiled.get("ok",false):
				errors.append({"id":fact.id,"phase":"strict_generated","errors":compiled.get("errors",[])})
				var alternate: Dictionary=_alternate_equations(fact,item)
				if not alternate.is_empty():repair_items[str(fact.id)]=alternate
			items[str(fact.id)]=item
			stage_entries.append(item)
			if teacher=="mr_bro" and fact.get("kind","")=="example":
				var independent:=item.duplicate(true)
				independent.id+="_independent";independent.method="independent_example"
				independent.purpose="Work independently through the just-explained application and check its reasoning."
				independent.material=str(fact.text)
				independent.task="Follow each displayed step and explain why it is allowed before checking the given result."
				independent.slide.beats.back().narration+=" Now follow each displayed step yourself and explain why it is allowed."
				independent.narration=_narration(independent.slide)
				activities[str(fact.id)]=[independent]
				stage_entries.append(independent)
			evidence.append({"fact_id":fact.id,"source_unchanged":preserved,"compiled":compiled.get("ok",false),"beats":compiled.get("beats",[]).size()})
		# Include one explicitly authored practice task per curriculum segment.
		# Real available-method and source-grounding checks still own admission.
		var final_fact: Dictionary=stage.get("trusted_facts",[]).back()
		var practice:=_practice(final_fact,stage_entries.size())
		if not practice.is_empty():
			activities.get_or_add(str(final_fact.id),[]).append(practice)
			stage_entries.append(practice)
		var generated_stage:=stage.duplicate(true)
		generated_stage.generated_presentation=true;generated_stage.presentation_session_id="explicit_full_fixture_export"
		var state:={"lecture_taught_facts":known.duplicate()}
		var checked:=Plans.validate(JSON.stringify({"version":Plans.VERSION,"segment_id":stage.id,"source_version":stage.source_fingerprint,"session_id":generated_stage.presentation_session_id,"minisegments":stage_entries}),generated_stage,state,Plans.MAX_ASSEMBLED_CHARS,true)
		if not checked.get("ok",false):errors.append({"stage":stage.id,"phase":"complete_plan","errors":checked.get("errors",[])})
		for fact: Dictionary in stage.trusted_facts:known[str(fact.id)]=true
	if JSON.stringify(source)!=immutable:errors.append("Fixture generation mutated the trusted course source.")
	return {"name":"whole-"+course.to_lower()+"-week-"+str(week),"course":course,"week":week,"teacher":teacher,"scope":"Complete unchanged selected course/week source through production preparation, speech, classroom and ENet. Reviewed test-authored provider compositions and synthetic PCM; not live AI output or voice quality evidence.","source_version":source.get("source_version",""),"source_ids":source.get("facts",[]).map(func(fact):return str(fact.id)),"source_requirements":source.get("facts",[]),"items":items,"repair_items":repair_items,"activities":activities,"validation":evidence,"errors":errors,"segments":curriculum.get("stages",[]).size()}

## Independent test-authored alternative, not an in-game fallback. The
## provider may choose this only in response to real repair feedback.
## Preserve the source's actual sentence order and formula excerpts;
## no invented numerical examples or arbitrary geometry for a pass.
static func _alternate_equations(fact: Dictionary,item: Dictionary) -> Dictionary:
	if Plans.Generation.motion_required(fact):return {}
	var material: String=Speech.presentation_text(SpeechMath.display(str(fact.get("text",""))))
	var parts: Array[String]=Speech.sentence_parts(material,true,7)
	if parts.size()<2 or parts.size()>7:return {}
	var elements: Array=[]
	var beats: Array=[]
	var equations: Dictionary={}
	for index in parts.size():
		var line: String=parts[index]
		if line.length()<8 or line.length()>800:return {}
		var formulas: Array[String]=MathSupport.formulas(line)
		var display: String="\n".join(formulas)
		var kind: String="equation" if not display.is_empty() else "text"
		if kind=="equation":
			if display.length()>180:return {}
			equations[display]=true
		else:
			display=MathSupport.board_cues(line)
			if display.is_empty():return {}
		var id: String="step_"+str(index)
		elements.append({"id":id,"kind":kind,"stage":index,"text":display})
		beats.append({"id":"beat_"+str(index),"stage":index,"narration":line,"reveal_ids":[id],"focus_ids":[id]})
	if equations.size()<2 or " ".join(parts)!=material:return {}
	var alternate: Dictionary=item.duplicate(true)
	alternate.slide={"title":str(fact.get("title","Relationship")),"layout":"stacked","elements":elements,"beats":beats}
	alternate.narration=material
	return alternate

static func _practice(fact: Dictionary,index: int) -> Dictionary:
	var source:=str(fact.text)
	var matches:=RegEx.create_from_string("\\b[A-Za-z]{5,}\\b").search_all(source)
	var narration:="Try the supplied practice question and check your reasoning against the explanation."
	var task:="Complete the statement using the term supported by the material."
	for candidate: RegExMatch in matches:
		var answer:=candidate.get_string()
		var prompt:=RegEx.create_from_string("(?i)\\b"+answer+"\\b").sub(source,"____",true)
		if Plans._reveals_answer(answer,[prompt,narration,task]):continue
		return {"id":"practice_"+str(index),"method":"individual_practice","purpose":"Apply the explained source concept in a short recall and reasoning task.","concept_ids":[str(fact.id)],"depends_on":[],"narration":narration,"task":task,"question":{"prompt":prompt,"answer":answer,"distractors":["fixture alpha","fixture beta","fixture gamma"]},"think_seconds":8}
	return {}

static func _fixture_spec(spec: Dictionary,fact: Dictionary) -> Dictionary:
	if fact.get("kind","")=="example" and not spec.get("beats",[]).is_empty():
		# Keep the complete spoken example while showing its exact unit
		# equivalence separately from the short interpretation cue.
		var equivalent:=RegEx.create_from_string("[0-9.]+ A = [0-9.]+ mA = [0-9.]+ µA").search(str(fact.text))
		if equivalent!=null:
			var last: Dictionary=spec.beats.back()
			var stage:=int(last.stage)
			for element: Dictionary in spec.elements:
				if int(element.get("stage",0))==stage and element.kind=="text":element.text="Prefixes change notation, not current."
			var id:="equivalent_units"
			spec.elements.append({"id":id,"kind":"equation","stage":stage,"text":equivalent.get_string().replace(" = ","\n= ")})
			last.reveal_ids.append(id);last.focus_ids.append(id)
	if "rms meaning" in str(fact.get("title","")).to_lower():
		# Trace this explicitly stated two-level example over its real time axis.
		for element: Dictionary in spec.get("elements",[]):
			if element.get("kind","")!="animation":continue
			for object: Dictionary in element.scene.objects:
				if object.get("type","")=="graph":object.bindings={"progress":"clampf(t / 2, 0, 1)"}
	if "safe measurement sequence" in str(fact.get("title","")).to_lower():
		var diagram:={"id":"isolated_circuit","kind":"diagram","stage":0,"persistent":true,"command":{"circuit":{"terminals":["A","B"],"branches":[{"parts":[{"kind":"battery","label":"Supply"},{"kind":"switch","label":"Power isolated"}]},{"parts":[{"kind":"resistor","label":"Load"}]},{"parts":[{"kind":"voltmeter","label":"V mode"}]}]}}}
		spec.elements.push_front(diagram)
		for index in spec.beats.size():
			spec.beats[index].focus_ids.push_front(diagram.id)
			if index==0:spec.beats[index].reveal_ids.push_front(diagram.id)
	return spec

static func _narration(spec: Dictionary) -> String:
	return " ".join(spec.get("beats",[]).map(func(beat):return Speech.presentation_text(SpeechMath.display(str(beat.narration)))))

static func _direct_spec(original: Dictionary) -> Dictionary:
	var spec:=original.duplicate(true)
	spec.prepared_direct=true
	for beat: Dictionary in spec.get("beats",[]):
		beat.inspection_ms=0
		if beat.get("teacher_action",{}).get("op","")=="write":beat.teacher_action={"op":"point","target":str(beat.get("focus_ids",[""])[0])}
		var commands: Array=beat.get("animation_commands",[])
		for element: Dictionary in spec.get("elements",[]):
			if element.get("kind","")=="animation" and str(element.id) in beat.get("reveal_ids",[]) and not commands.any(func(command):return command.get("target","")==str(element.id) and command.get("command",{}).get("op","")=="play"):
				commands.append({"target":str(element.id),"command":{"op":"play"}})
		if not commands.is_empty():beat.animation_commands=commands
	return spec
