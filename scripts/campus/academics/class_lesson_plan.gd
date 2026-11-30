extends RefCounted
## Re-times the trusted curriculum without altering its content or adding answers.
const MIN_SEGMENT:=22.0
const MAX_SEGMENT:=90.0
const TEACHER_ACTIVITIES:={
	"mr_bro":{"lens":"fitness equipment and training","mode":"laps","chance":.35},
	"chad":{"lens":"commercial uses and product decisions","mode":"group","chance":.43},
	"dr_volts":{"lens":"an observable scientific prediction","mode":"demonstration","chance":.55},
	"stanley":{"lens":"the history of equipment and methods","mode":"break","chance":.26},
	"brian":{"lens":"common calculation mistakes and how to catch them","mode":"quiz","chance":.49},
	"mr_stone":{"lens":"professional verification and engineering practice","mode":"quiz","chance":.48},
	"ms_bird_heart":{"lens":"collaborative reasoning and peer explanation","mode":"group","chance":.52}
}
const CORE_PROMPTS:={
	"introduction":"Start from an everyday example. Explain the terms and state the objective.",
	"concept":"Build from material already introduced. Explain the current concept and its units.",
	"example":"Read the given quantities and work through the example in order. Explain the reason for each step.",
	"practice":"Give students time to attempt the supplied practice. Offer a hint without disclosing official answers.",
	"check":"Ask one concrete understanding question about the current objective. Allow time to answer.",
	"review":"Tie the results to the lesson objectives. Summarize without previewing assessment answers."
}
const ACTION_PROMPTS:={
	"explain":"State the idea in plain language, then define the technical terms.",
	"analogy":"Use a short everyday analogy and explain where the analogy stops matching the concept.",
	"work_example":"Walk through an example from the board. If the board supplies no numbers, explain the method symbolically.",
	"write_board":"Speak through the notation or statement as it is written and explain what each part means.",
	"draw_board":"Explain what the traced part represents and how it relates to the current fact.",
	"comparison":"Compare this fact with a related concept already present in the course material. Explain what they share and give one concrete way to tell them apart.",
	"misconception":"State one plausible misconception about this fact, correct it explicitly, and give students a quick way to catch the error.",
	"personal_story":"Connect this fact to a brief experience supported by your character dossier or supplied memories. If neither contains a relevant experience, explain the fact using a clearly hypothetical situation instead.",
	"static_slide":"Refer to the focused slide. Explain how its equation or illustration supports the highlighted fact.",
	"check":"Ask one short understanding question and explain the reasoning without answering it for the class.",
	"prediction":"Explain the relevant principle using the supplied material, then ask students to predict the effect of one concrete change. Leave the outcome open for their response. Use a hypothetical change if the material has no measured example.",
	"teacher_example":"Use an example from your teaching specialty and state how it applies to this fact."
}

static func build(presentation: Dictionary, personality: Dictionary, variation: int, dynamic := false) -> Dictionary:
	var original: Array=presentation.get("stages",[])
	var result:=presentation.duplicate(true)
	if original.is_empty():return result
	var seed_value:=posmod(variation,1619)
	var talk:=clampf(float(personality.get("talkativeness",.5)),0.,1.)
	var teaching:=clampf(float(personality.get("teaching",.5)),0.,1.)
	var stages: Array[Dictionary]=[]
	var cursor:=0.
	for index in original.size():
		var stage: Dictionary=original[index].duplicate(true)
		var key:=_objective(stage,index,original.size())
		if key in ["concept","example","practice"] and stage.get("steps",[]).is_empty():
			var paragraphs: Array[String]=[]
			for paragraph in str(stage.get("text",stage.get("caption",""))).split("\n",false):
				var line:=paragraph.strip_edges()
				if not line.is_empty() and line not in paragraphs:paragraphs.append(line)
			if paragraphs.size()>1:stage.steps=paragraphs
		var diagram: Variant=presentation.get("diagram",{})
		if key=="example" and not stage.has("diagram") and diagram is Dictionary and diagram.get("kind","")=="netlist":
			stage.diagram=diagram.duplicate(true)
		var words:=str(stage.get("text",stage.get("caption",""))).split(" ",false).size()
		var pace:=clampf(24.+words*.28+stage.get("steps",[]).size()*3.+talk*12.+posmod(seed_value+index*19,15),MIN_SEGMENT,MAX_SEGMENT)
		if key=="practice":pace+=12.
		cursor=_append(stages,stage,key,cursor,pace)
		if not dynamic and index+1<original.size() and key in ["concept","example"] and posmod(seed_value+index*37,7)<int(2+teaching*2.):
			var check:=stage.duplicate(true)
			check.title="Understanding check"
			check.text="Explain the main idea in your own words. What would change if one of the quantities changed?"
			check.review_material=stage.get("text",stage.get("caption",""))
			check.erase("steps")
			cursor=_append(stages,check,"check",cursor,24.+talk*6.)
	if not dynamic and not stages.any(func(step: Dictionary):return step.get("class_objective")=="check"):
		var check: Dictionary=original[-1].duplicate(true)
		check.title="Before you finish"
		check.text="Name one idea from this lesson and explain where you would use it."
		check.review_material=original[-1].get("text",original[-1].get("caption",""))
		check.erase("steps")
		cursor=_append(stages,check,"check",cursor,24.+talk*6.)
	result.stages=stages
	result.duration_seconds=cursor
	return result

static func _objective(stage: Dictionary,index: int,count: int) -> String:
	if index==0:return "introduction"
	if index==count-1:return "review"
	var title:=str(stage.get("title","")).to_lower()
	if "practice" in title or "exercise" in title:return "practice"
	if "example" in title or "worked" in title or "demonstration" in title:return "example"
	return "concept"

static func _append(stages: Array[Dictionary],stage: Dictionary,key: String,cursor: float,duration: float) -> float:
	stage.class_objective=key
	stage.start_seconds=cursor
	stage.duration_seconds=duration
	stages.append(stage)
	return cursor+duration

static func coverage_driven(activity: Dictionary, presentation: Dictionary) -> bool:
	return bool(activity.get("ai_teaching",false)) and activity.get("kind","")=="lecture" and not presentation.get("stages",[]).is_empty()

static func curriculum_prompt(activity: Dictionary, presentation: Dictionary, preferences: Dictionary) -> String:
	var material: Array[Dictionary]=[]
	for stage: Dictionary in presentation.stages:
		material.append({"objective":stage.get("title",""),"role":stage.get("class_objective",""),
			"trusted_text":stage.get("text",stage.get("caption","")),"formulas":stage.get("formulas",[]),
			"ordered_facts":stage.get("steps",[])})
	var context:={"course":activity.get("course_id",activity.get("course","")),"week":activity.get("week",0),
		"difficulty":activity.get("difficulty",0),"objectives":presentation.get("objectives",[]),
		"teacher":preferences,"specialty":teacher_activity(str(activity.get("teacher",""))).get("lens",""),"trusted_stages":material}
	if not str(context.course).begins_with("MTH"):
		context.quiz_statements=preload("res://scripts/campus/academics/ai_assessment_plan.gd").curriculum_evidence(presentation)
	return """Plan the learning segments for this lecture. Trust the supplied facts and their prerequisite order.
For every trusted stage, decide at which facts a self-contained teaching segment should end.
Return only {"segment_ends":[[2,4],[1]]}, one row per trusted stage in order. Each row contains strictly
increasing one-based end positions and must end at the number of ordered facts, or 1 if there are no
ordered facts. Use no more than four segments per stage. End segments at meaningful changes of concept,
such as moving from a definition into application. Keep short explanations and understanding checks intact.
If the teacher's specialty clearly fits one of the lesson concepts, include "supplement_after" in the
same object, with the zero-based index of that trusted concept stage. This adds a short illustrative
application after that concept without changing the required material. Omit it otherwise.
When quiz_statements are supplied, optionally include up to six distinct quiz drafts as
"quizzes":[{"source":0,"prompt":"Which unit measures resistance?","blank":"exact phrase","distractors":["wrong phrase","wrong phrase","wrong phrase"]}].
Use a zero-based statement index and a meaningful exact phrase from the statement. Supply three distinct
incorrect options that fit the blank but contradict the course material. Write each question so it is
unambiguously answered by completing its source statement, shares a subject word with it, and does not
contain the correct phrase. The game includes the source statement with its answer blanked out.
Illustrated lesson data: %s""" % JSON.stringify(context)

static func apply_curriculum(presentation: Dictionary, response: String, teacher: String="") -> bool:
	if response.length()>8192:return false
	var decoded: Variant=JSON.parse_string(response)
	var original: Array=presentation.get("stages",[])
	if not decoded is Dictionary or not decoded.get("segment_ends") is Array:return false
	var rows: Array=decoded.segment_ends
	if rows.size()!=original.size() or original.is_empty():return false
	var segments: Array[Dictionary]=[]
	var specialty:=teacher_activity(teacher)
	var supplement: Variant=decoded.get("supplement_after",-1)
	var supplement_index:=-1
	if not specialty.is_empty() and (supplement is int or supplement is float) and is_finite(float(supplement)):
		if supplement>=0 and supplement<original.size() and supplement==floorf(float(supplement)):
			supplement_index=int(supplement)
	var cursor:=0.
	for index in original.size():
		var stage: Dictionary=original[index]
		var facts: Array=stage.get("steps",[])
		var count:=maxi(1,facts.size())
		var ends: Variant=rows[index]
		if not ends is Array or ends.is_empty() or ends.size()>4:return false
		var previous:=0
		for boundary in ends:
			if not (boundary is int or boundary is float) or not is_finite(float(boundary)):return false
			if boundary<=previous or boundary>count or boundary!=floorf(float(boundary)):return false
			var end:=int(boundary)
			var segment:=stage.duplicate(true)
			segment.segment_id="%d:%d-%d"%[index,previous,end]
			if ends.size()>1:
				segment.title="%s · %d–%d"%[stage.get("title",""),previous+1,end] if end>previous+1 else "%s · %d"%[stage.get("title",""),end]
				segment.steps=facts.slice(previous,end)
			var duration:=float(stage.get("duration_seconds",MIN_SEGMENT))*float(end-previous)/count
			cursor=_append(segments,segment,str(stage.get("class_objective","concept")),cursor,duration)
			previous=end
		if previous!=count:return false
		if index==supplement_index and str(stage.get("class_objective","")) in ["concept","example"]:
			var source: Variant=facts[0] if not facts.is_empty() else stage.get("text",stage.get("caption",""))
			var text_value:=str(source.get("text","") if source is Dictionary else source).strip_edges()
			if not text_value.is_empty():
				var extension:={"title":"Application · "+str(stage.get("title","Lesson")),
					"segment_id":"application:%d"%index,"supplementary":true,"text":text_value,
					"teaching_lens":specialty.lens}
				cursor=_append(segments,extension,"example",cursor,MIN_SEGMENT)
	presentation.stages=segments
	presentation.duration_seconds=cursor
	var quiz:=preload("res://scripts/campus/academics/ai_assessment_plan.gd")
	var quiz_drafts: Variant=decoded.get("quizzes",[])
	if not quiz_drafts is Array:quiz_drafts=[]
	if decoded.get("quiz") is Dictionary:quiz_drafts=quiz_drafts+[decoded.quiz]
	var validated:=quiz.compile_concepts(quiz_drafts,quiz.curriculum_evidence({"stages":original}),6)
	presentation.erase("private_classroom_quiz")
	presentation.erase("private_classroom_quizzes")
	if not validated.is_empty():
		presentation.private_classroom_quiz=validated[0]
		presentation.private_classroom_quizzes=validated
	return true

static func current_stage(activity: Dictionary, presentation: Dictionary) -> Dictionary:
	var board:=preload("res://scripts/campus/academics/lesson_board_state.gd").at_index(presentation,int(activity.get("lecture_segment",0)))
	board["teaching_step"]=step(board,0.,0.)
	var note: Dictionary=activity.get("lecture_board_note",{})
	if int(note.get("segment",-1))==int(board.get("index",0)):board["board_note"]=note
	var slide: Dictionary=activity.get("lecture_focus_slide",{})
	if int(slide.get("segment",-1))==int(board.get("index",0)):board["focus_slide"]=slide.text
	if int(activity.get("lecture_answer_until",0))>0:board["awaiting_answer"]=true
	return board

# Called by the host after the segment's narration and interruptions have finished.
static func advance_coverage(activity: Dictionary, presentation: Dictionary) -> bool:
	var index:=int(activity.get("lecture_segment",0))
	if int(activity.get("lecture_completed_segment",-1))!=index:return false
	if index+1>=presentation.get("stages",[]).size():return true
	activity.lecture_segment=index+1
	return false

static func next_action(board: Dictionary, state: Dictionary, character: Dictionary, mood: String) -> Dictionary:
	var segment:=int(board.get("index",0))
	var covered:=int(state.get("lecture_covered_facts",0)) if int(state.get("lecture_action_segment",-1))==segment else 0
	var previous:=str(state.get("lecture_previous_action",""))
	var facts: Array=board.get("steps",[])
	var traits: Dictionary=character.get("traits",{})
	var demonstrations:=float(traits.get("demonstrations",.5))
	var creativity:=float(traits.get("creativity",.5))
	var actions:={"explain":1.4,"analogy":.4+creativity,"work_example":.4+demonstrations}
	if board.get("class_objective","")=="check":
		return {"type":"check","fact":board.get("text",""),"offset":0,"count":1,"trace":PackedVector2Array(),"teaching_lens":"","question_stage":true}
	if board.get("class_objective","")=="introduction":actions.erase("work_example")
	if board.get("class_objective","") in ["concept","example","review"]:
		actions.comparison=.45+demonstrations*.3
		actions.misconception=.4+float(character.get("traits",{}).get("teaching_effort",.5))*.45
		if not str(character.get("id","")).is_empty():actions.personal_story=.25+creativity*.5
		if not str(board.get("formulas","")).is_empty() or not board.get("diagram",{}).is_empty() or not board.get("problem",{}).is_empty():
			actions.static_slide=.3+demonstrations*.8
			if board.get("class_objective","")!="review":actions.prediction=.25+demonstrations*.85
	if character.get("activities",{}).has("board"):
		actions.write_board=.35+float(character.activities.board)*1.2
	var trace:=diagram_trace(board)
	var extra_traces:=additional_graph_traces(board)
	if not trace.is_empty():actions.draw_board=.35+demonstrations
	# The instructor may ask what students already know before explaining.
	actions["check"]=(.3 if covered==0 else .65) * (.5 if mood=="frustrated" else 1.)
	# Questions can precede teaching, but repeated questions must not indefinitely
	# postpone the explanation that actually covers the required fact.
	if int(state.get("lecture_question_streak",0))>=2:
		actions.erase("check")
		actions.erase("prediction")
	var specialty:=teacher_activity(str(character.get("id","")))
	if not specialty.is_empty():actions.teacher_example=.5+creativity
	if previous in actions:actions[previous]=float(actions[previous])*.2
	var rng:=RandomNumberGenerator.new()
	if state.has("_lecture_rng_state"):
		rng.state=int(state._lecture_rng_state)
	elif state.has("_lecture_rng_seed"):
		rng.seed=int(state._lecture_rng_seed)
	else:
		rng.randomize()
	var total:=0.
	for weight in actions.values():total+=float(weight)
	var draw:=rng.randf()*total
	state._lecture_rng_state=rng.state
	var action:="explain"
	for option in actions:
		draw-=float(actions[option])
		if draw<=0.:
			action=option
			break
	return {"type":action,"fact":facts[covered] if covered<facts.size() else board.get("text",board.get("caption","")),
		"offset":covered,"count":maxi(1,facts.size()),"trace":trace if action=="draw_board" else PackedVector2Array(),"extra_traces":extra_traces if action=="draw_board" else [],
		"teaching_lens":board.get("teaching_lens",specialty.get("lens","") if action=="teacher_example" else "")}

static func teacher_activity(teacher: String) -> Dictionary:
	return TEACHER_ACTIVITIES.get(teacher,{})

static func diagram_trace(board: Dictionary) -> PackedVector2Array:
	var problem: Dictionary=board.get("problem",{})
	var diagram: Variant=board.get("diagram",problem.get("diagram",{}))
	if not diagram is Dictionary:return PackedVector2Array()
	var kind:=str(diagram.get("kind",diagram.get("type","")))
	if kind=="netlist":
		return resistor_trace(diagram)
	if kind=="graph":
		return graph_trace(diagram)
	if kind!="triangle":return PackedVector2Array()
	var vertices: Variant=diagram.get("vertices",[])
	if not vertices is Array or vertices.size()!=3:return PackedVector2Array()
	var points:=PackedVector2Array()
	var bounds:=Rect2()
	for vertex in vertices:
		if not vertex is Dictionary or not (vertex.get("x") is float or vertex.get("x") is int) or not (vertex.get("y") is float or vertex.get("y") is int):return PackedVector2Array()
		var p:=Vector2(float(vertex.x),-float(vertex.y))
		if not p.is_finite():return PackedVector2Array()
		bounds=Rect2(p,Vector2.ZERO) if points.is_empty() else bounds.expand(p)
		points.append(p)
	if bounds.size.x<=0. or bounds.size.y<=0.:return PackedVector2Array()
	var scale_value:=minf(300./bounds.size.x,132./bounds.size.y)
	for i in points.size():points[i]=(points[i]-bounds.get_center())*scale_value
	points.append(points[0])
	return points

static func graph_trace(diagram: Dictionary) -> PackedVector2Array:
	var points:=PackedVector2Array()
	var domain: Variant=diagram.get("domain",[-10.,10.])
	var bounds: Variant=diagram.get("range",[-5.,5.])
	if not domain is Array or domain.size()!=2 or not bounds is Array or bounds.size()!=2:return points
	for value in domain+bounds:
		if not (value is float or value is int) or not is_finite(float(value)):return points
	var low:=Vector2(float(domain[0]),float(bounds[0]))
	var span:=Vector2(float(domain[1]),float(bounds[1]))-low
	if not span.is_finite() or span.x<=0. or span.y<=0.:return points
	var curve: Variant=diagram.get("function",{})
	var curves: Variant=diagram.get("curves",[])
	if curve is Dictionary and curve.is_empty() and curves is Array and not curves.is_empty():curve=curves[0]
	if not curve is Dictionary or curve.is_empty():return points
	var model:=preload("res://scripts/math_ui/plot_model.gd")
	var samples: Variant=curve.get("points",[])
	var sampled: bool=curve.get("kind","")=="samples"
	if sampled and not samples is Array:return points
	if not sampled:
		for field in ["offset","amplitude","period","phase","base","rate","a","b","c","slope"]:
			var value: Variant=curve.get(field,0.)
			if not (value is float or value is int) or not is_finite(float(value)):return points
	var count:=mini(128,samples.size()) if sampled else 65
	for i in count:
		var position: Vector2
		if sampled:
			var sample: Variant=samples[i]
			if not sample is Dictionary or not (sample.get("x") is float or sample.get("x") is int) or not (sample.get("y") is float or sample.get("y") is int):break
			position=Vector2(float(sample.x),float(sample.y))
		else:
			var x:=low.x+span.x*float(i)/float(count-1)
			position=Vector2(x,model.evaluate(curve,x))
		var uv:=(position-low)/span
		if not uv.is_finite() or uv.x<0. or uv.x>1. or uv.y<0. or uv.y>1.:
			if points.size()>=2:break
			points.clear()
			continue
		points.append((uv-Vector2(.5,.5))*Vector2(300.,-132.))
	return points if points.size()>=2 else PackedVector2Array()

static func additional_graph_traces(board: Dictionary) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array]=[]
	var problem: Dictionary=board.get("problem",{})
	var diagram: Variant=board.get("diagram",problem.get("diagram",{}))
	if not diagram is Dictionary or diagram.get("kind",diagram.get("type",""))!="graph":return result
	var curves: Variant=diagram.get("curves",[])
	if not curves is Array:return result
	var first: Variant=diagram.get("function",{})
	var start:=0 if first is Dictionary and not first.is_empty() else 1
	for curve in curves.slice(start,start+3):
		if not curve is Dictionary:continue
		var descriptor: Dictionary=diagram.duplicate()
		descriptor.function=curve
		var trace:=graph_trace(descriptor)
		if not trace.is_empty():result.append(trace)
	return result

static func resistor_trace(diagram: Dictionary) -> PackedVector2Array:
	var parts: Variant=diagram.get("parts",[])
	if not parts is Array:return PackedVector2Array()
	for part in parts:
		if not part is Dictionary or part.get("kind","")!="R":continue
		var points:=PackedVector2Array([Vector2(-144,0),Vector2(-88,0)])
		for i in 8:points.append(Vector2(-77+22*i,22 if i%2==0 else -22))
		points.append(Vector2(88,0))
		points.append(Vector2(144,0))
		if parts.size()==2:
			var source: Variant=parts[0] if parts[1]==part else parts[1]
			var a:=str(part.get("a",""))
			var b:=str(part.get("b",""))
			if source is Dictionary and source.get("kind","")=="V" and not a.is_empty() and not b.is_empty() and a!=b:
				if [source.get("a"),source.get("b")] in [[a,b],[b,a]]:
					return source_resistor_loop(points)
		return points
	return PackedVector2Array()

static func source_resistor_loop(resistor: PackedVector2Array) -> PackedVector2Array:
	var trace:=PackedVector2Array()
	for point in resistor:trace.append(point+Vector2(0,-50))
	trace.append(Vector2(144,47))
	# Trace the source outline with the two wires meeting opposite terminals.
	for i in range(25):
		var angle:=TAU*float(i)/24.
		trace.append(Vector2(0,47)+Vector2.from_angle(angle)*19.)
	for i in range(1,13):
		trace.append(Vector2(0,47)+Vector2.from_angle(TAU*float(i)/24.)*19.)
	trace.append(Vector2(-144,47))
	trace.append(trace[0])
	return trace

static func complete_action(state: Dictionary, segment: int, action: Dictionary) -> void:
	state.lecture_action_segment=segment
	state.lecture_previous_action=action.type
	state.lecture_action_serial=int(state.get("lecture_action_serial",0))+1
	if action.type in ["check","prediction"] and not action.get("question_stage",false):
		state.lecture_covered_facts=int(action.offset)
		state.lecture_question_streak=int(state.get("lecture_question_streak",0))+1
		return
	state.lecture_question_streak=0
	state.lecture_covered_facts=int(action.offset)+1
	if int(state.lecture_covered_facts)>=int(action.count):state.lecture_completed_segment=segment

## Commit coverage only for the current cue after its presentation finishes.
## A cancelled or superseded cue must be retried against the same fact.
static func finish_delivery(state: Dictionary, serial: int, cancelled: bool) -> bool:
	var pending: Variant=state.get("lecture_delivery_pending",{})
	if not pending is Dictionary or pending.is_empty() or int(pending.get("serial",-1))!=serial:return false
	state.erase("lecture_delivery_pending")
	if cancelled:return false
	var action: Variant=pending.get("action")
	if not action is Dictionary or action.is_empty():return false
	complete_action(state,int(pending.get("segment",-1)),action)
	return true

static func step(board: Dictionary,elapsed: float,duration: float) -> Dictionary:
	var key:=str(board.get("class_objective",""))
	if not CORE_PROMPTS.has(key):
		return preload("res://scripts/campus/academics/adaptive_lesson.gd").window(elapsed,duration)
	var start:=float(board.get("start_seconds",0.))
	return {"index":int(board.get("index",0)),"key":key,"title":str(board.get("title","")),
		"prompt":CORE_PROMPTS[key],"start":start,"end":start+float(board.duration_seconds)}
