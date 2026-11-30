extends RefCounted
## Host-released, cumulative board state for ordinary offline lectures.
const MAX_HISTORY:=4
const MAX_TITLE:=54
const MAX_FORMULA:=100
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
const MAX_OBJECTS:=2
const SLOTS:=[Vector2(420,600),Vector2(1180,600)]
const OBJECT_SIZE:=Vector2(700,150)
const TRACE_ORIGIN:=Vector2(800,565)
const SLIDE_TEMPLATES:=["concept_intro","diagram_explanation","comparison","formula_definitions","worked_example","graph_interpretation","practical_application","misconception"]

static func project_note(note: Dictionary,host_now: float) -> Dictionary:
	if note.is_empty() or not is_finite(host_now):return {}
	var result:=note.duplicate(true)
	# Modern documents render and track the marker from objects[].paths. Keep
	# legacy aliases on the host, but do not send those same paths twice.
	if int(result.get("object_version",0))==1:
		result.erase("trace");result.erase("extra_traces")
	result.clock_at=host_now;result.erase("_received_at")
	return result

static func receive_note(note: Dictionary,local_now: float) -> Dictionary:
	if note.is_empty() or not is_finite(local_now):return {}
	var result:=note.duplicate(true)
	if result.has("clock_at"):result._received_at=local_now
	return result

static func remaining(note: Dictionary,local_now: float) -> float:
	var reference:=float(note.get("paused_at",local_now))
	if not note.has("paused_at") and note.has("clock_at") and note.has("_received_at"):
		reference=float(note.clock_at)+maxf(0.,local_now-float(note._received_at))
	return clampf(float(note.get("finish_at",0.))-reference,0.,float(note.get("duration",0.)))

## A board revision contains settled objects plus one bounded in-progress action.
## The host creates this before approaching the board and starts its clock only
## when the teacher reaches focus_offset(). Clients only render this document.
static func prepare_note(previous: Dictionary,key: String,segment: int,action: Dictionary,now: float) -> Dictionary:
	if key.is_empty() or not is_finite(now):return {}
	var objects:=settled_objects(previous)
	var erasing:=str(action.get("type",""))=="erase_board"
	var targets: Array[String]=[]
	if erasing:targets=erase_targets(previous,action)
	if erasing and targets.is_empty():return {}
	var note:={"id":key,"segment":segment,"objects":objects,"target_ids":targets,"erasing":erasing,
		"duration":1.6,"text":"","trace":PackedVector2Array(),"extra_traces":[],"object_version":1}
	if not erasing:
		var content:=Primitives.for_action(action)
		if str(content.text).is_empty() and content.paths.is_empty():return {}
		var occupied:={}
		for item in objects:occupied[int(item.get("slot",0))]=true
		var slot:=-1
		for candidate in MAX_OBJECTS:
			if not occupied.has(candidate):slot=candidate;break
		if slot<0:
			# A full board needs an actual erase pass before new strokes are drawn.
			var oldest: Dictionary=objects[0]
			slot=int(oldest.slot)
			note.replaced_id=str(oldest.id)
			note.erase_seconds=_stroke_seconds(oldest)
		var object_id:="board:"+key
		var item:={"id":object_id,"segment":segment,"slot":slot,"position":SLOTS[slot],"size":OBJECT_SIZE,
			"text":content.text,"kind":content.kind,"paths":content.paths}
		objects.append(item)
		note.active_id=object_id
		note.text=content.text
		note.duration=_stroke_seconds(item)+float(note.get("erase_seconds",0.))
		if not content.paths.is_empty():
			note.trace=content.paths[0]
			note.extra_traces=content.paths.slice(1)
		note.focus=item.position
	else:
		var erase_seconds:=3.
		for item in objects:
			if item.id not in targets:continue
			if not note.has("focus"):note.focus=item.position
			erase_seconds=maxf(erase_seconds,_stroke_seconds(item))
		note.duration=erase_seconds*maxi(1,targets.size())
		note.kind="erase"
	if previous.has("paused_at"):note.paused_at=now
	# Reset this after walking. Route time must not consume writing time.
	note.finish_at=now+float(note.duration)
	return note

static func _stroke_seconds(item: Dictionary) -> float:
	var distance:=0.
	var previous:=Vector2.INF
	for path: PackedVector2Array in item.get("paths",[]):
		if path.size()<2:continue
		if previous.is_finite():
			var gap:=previous.distance_to(path[0])
			distance+=gap*(3. if gap>80. else 1.)
		for index in range(1,path.size()):distance+=path[index-1].distance_to(path[index])
		previous=path[-1]
	# 200 board pixels/s is about 0.69 m/s, below ordinary teacher movement.
	# Long diagrams therefore create time to reposition instead of outrunning
	# the authored arm's reach. Duration follows the real strokes, not a slide slot.
	return clampf(maxf(3.,maxf(2.+float(str(item.get("text","")).length())*.08,distance/200.)),3.,90.)

static func settled_objects(note: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var targets: Array=note.get("target_ids",[])
	var replaced:=str(note.get("replaced_id",""))
	for source in note.get("objects",[]):
		if not source is Dictionary or str(source.get("id","")).is_empty():continue
		if source.id==replaced or (note.get("erasing",false) and source.id in targets):continue
		result.append(source.duplicate(true))
	return result.slice(maxi(0,result.size()-MAX_OBJECTS))

static func erase_targets(note: Dictionary,action: Dictionary) -> Array[String]:
	var result: Array[String]=[]
	var explicit: Variant=action.get("object_ids",[])
	var region: Variant=action.get("region")
	var erase_all: bool=action.get("erase_all",false)
	var candidates:=settled_objects(note)
	for item in candidates:
		if erase_all or (explicit is Array and item.id in explicit):result.append(item.id)
		elif region is Rect2 and region.intersects(Rect2(item.position-item.size*.5,item.size)):result.append(item.id)
	if result.is_empty() and explicit is Array and explicit.is_empty() and region==null and not candidates.is_empty():
		result.append(str(candidates[0].id))
	return result

static func focus_offset(note: Dictionary) -> Vector2:
	var point: Variant=note.get("focus",TRACE_ORIGIN)
	return point-TRACE_ORIGIN if point is Vector2 and point.is_finite() else Vector2.ZERO

static func slide_for(stage: Dictionary,action: Dictionary) -> Dictionary:
	var fact: Variant=action.get("fact","")
	var text:=str(fact.get("text","") if fact is Dictionary else fact).strip_edges()
	if text.is_empty():return {}
	var template:=str(action.get("slide_template","concept_intro"))
	if template not in SLIDE_TEMPLATES:template="concept_intro"
	var slide:={"id":str(action.get("id",action.get("key",text.sha256_text().left(16)))),"title":str(stage.get("title","Key idea")).left(100),"text":text.left(1400),"layout":"text","template":template}
	var visual: Variant=stage.get("diagram",{})
	if visual is Dictionary and not visual.is_empty():
		slide.diagram=visual.duplicate(true);slide.layout="split"
		if template=="concept_intro":slide.template="graph_interpretation" if visual.get("kind","")=="graph" else "diagram_explanation"
	var notation: Variant=stage.get("math",{})
	if (notation is Dictionary and not notation.is_empty()) or (notation is String and not notation.is_empty()):
		slide.math=notation
		if slide.template=="concept_intro":slide.template="formula_definitions"
	# Leave room for two header lines, the template heading, and math notation.
	# Paging retains every word instead of clipping it below the physical board.
	slide.pages=_slide_pages(slide.text,(110 if slide.has("math") else 140) if slide.layout=="split" else (240 if slide.has("math") else 320))
	return slide

static func _slide_pages(text: String,limit: int) -> Array[String]:
	var pages: Array[String]=[];var page:=""
	for word in text.replace("\n"," ").split(" ",false):
		if not page.is_empty() and page.length()+word.length()+1>limit:pages.append(page);page=""
		page+=(" " if not page.is_empty() else "")+word
	if not page.is_empty():pages.append(page)
	return pages

## Multiple independent interruptions may overlap. Keep a single wall-clock
## pause point and resume only after the last reason is cleared.
static func set_pause(state: Dictionary, reason: String, paused: bool, now: float) -> bool:
	if reason.is_empty() or not is_finite(now):return false
	var note: Variant=state.get("lecture_board_note",{})
	if not note is Dictionary or note.is_empty():
		state.erase("_board_pause_reasons")
		return false
	var reasons: Dictionary=state.get("_board_pause_reasons",{})
	if paused:
		if reasons.has(reason):return false
		if reasons.is_empty():
			if now>=float(note.get("finish_at",0.)):return false
			note.paused_at=now
		reasons[reason]=true
		state._board_pause_reasons=reasons
		return true
	if not reasons.has(reason):return false
	reasons.erase(reason)
	if reasons.is_empty():
		if note.has("paused_at"):
			note.finish_at=float(note.get("finish_at",now))+maxf(0.,now-float(note.paused_at))
			note.erase("paused_at")
		state.erase("_board_pause_reasons")
	else:state._board_pause_reasons=reasons
	return true

static func at(teaching: Dictionary,title: String,elapsed: float,duration: float) -> Dictionary:
	var stages: Array=teaching.get("stages",[])
	if stages.is_empty():return {"title":title,"text":str(teaching.get("worked",teaching.get("equipment_text",""))).left(900),"index":0,"count":1,"board_history":[]}
	var remaining:=maxf(0.0,elapsed)
	var index:=0
	for i in stages.size():
		var stage: Dictionary=stages[i]
		remaining-=maxf(.01,float(stage.get("duration_seconds",stage.get("duration",duration/stages.size()))))
		if remaining<0.0 or i==stages.size()-1:index=i;break
	return at_index(teaching, index)

static func at_index(teaching: Dictionary, index: int) -> Dictionary:
	var stages: Array=teaching.get("stages",[])
	if stages.is_empty():return {}
	index=clampi(index,0,stages.size()-1)
	var current: Dictionary=stages[index].duplicate(true)
	current.index=index;current.count=stages.size()
	var history: Array[Dictionary]=[]
	for i in range(maxi(0,index-MAX_HISTORY),index):
		var source: Dictionary=stages[i]
		var entry:={"title":str(source.get("title","Step %d"%(i+1))).left(MAX_TITLE)}
		var formula:=str(source.get("formulas",""))
		if not formula.is_empty():entry.formula=formula.left(MAX_FORMULA)
		history.append(entry)
	current.board_history=history
	return current
