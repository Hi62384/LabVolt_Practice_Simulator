extends RefCounted
## Host-released, cumulative board state for ordinary offline lectures.
const MAX_HISTORY:=4
const MAX_TITLE:=54
const MAX_FORMULA:=100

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
