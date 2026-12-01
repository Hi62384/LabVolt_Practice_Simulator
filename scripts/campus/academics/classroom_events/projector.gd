extends Node3D
## Local room display driven only by the recipient-safe host snapshot.
const TeachingBoard=preload("res://scripts/campus/academics/teaching_board.gd")
const Layout=preload("res://scripts/campus/academics/classroom_layout.gd")
var game: Node
var board: Node3D
var active_room: String=""

func configure(owner: Node) -> void:
 game=owner

## Activity controls remain separate. Use the existing physical board.
func _room_board(room: String) -> Node3D:
 if not is_instance_valid(game):return null
 var school: Variant=game.get("school")
 var world: Variant=game.get("school_world")
 if is_instance_valid(school) and is_instance_valid(world) and school.phase=="lesson" and str(school.activity.get("room",{}).get("id",""))==room:
  return world.get("teaching_board") as Node3D
 var classes: Variant=game.get("lecture_classes")
 if not is_instance_valid(classes):return null
 return classes.signs.get(room,{}).get("board") as Node3D

func available(room: String) -> bool:
 return is_instance_valid(_room_board(room))

func apply(room: String,snapshot: Dictionary) -> void:
 if snapshot.is_empty() or snapshot.get("mode","") not in ["quiz","demonstration","mistake","teacher","mystery","duel","pass","race","memory","discussion"]:
  clear();return
 var target:=_room_board(room)
 if not is_instance_valid(target):clear();return
 if target!=board or active_room!=room:
  clear()
  board=target;active_room=room
 board.set_room_active(true)
 var question: Dictionary=snapshot.get("question",{})
 var closed:=bool(snapshot.get("closed",snapshot.has("reveal")))
 # The physical surface contains educational material. Answer buttons,
 # countdowns, leaderboard names and interaction state stay in the event UI.
 var prompt: String=str(question.get("prompt","Class question"))
 if snapshot.get("mode","")=="demonstration" and not str(question.get("summary","")).is_empty():prompt=str(question.summary)
 var lines: Array[String]=[prompt]
 if snapshot.get("preview",false):lines=[str(snapshot.get("study_text",""))]
 if closed:
  var reveal: Dictionary=snapshot.get("reveal",{})
  if reveal.has("answer"):lines.append("Answer: "+str(reveal.answer))
  if reveal.has("explanation"):lines.append(str(reveal.explanation))
  if snapshot.get("mode","") in ["demonstration","mistake","mystery"] and reveal.has("initial_ma"):
   lines.append("Current: %.2f mA → %.2f mA"%[float(reveal.get("initial_ma",0.0)),float(reveal.get("changed_ma",0.0))])
 var status: String="Starting · %d s"%ceili(float(snapshot.get("seconds_left",0.0))) if snapshot.get("stage","")=="announcing" else ("Results" if closed else "%d s remaining"%ceili(float(snapshot.get("seconds_left",0.0))))
 if snapshot.get("paused",false):status="Activity paused · "+status
 var mode: String=str(snapshot.get("mode","quiz"))
 var heading: String="Class quiz" if mode=="quiz" else ("Teacher demonstration" if mode=="demonstration" else ("Find the mistake" if mode=="mistake" else ("Beat the teacher" if mode=="teacher" else ("Classroom mystery" if mode=="mystery" else ("Student challenge" if mode=="duel" else ("Pass the problem" if mode=="pass" else ("Fastest answer" if mode=="race" else "Shared board")))))))
 if snapshot.has("event_title"):heading=str(snapshot.event_title)
 var stage_title: String="Round %d of %d"%[int(snapshot.get("round_number",1)),int(snapshot.get("rounds_total",1))] if mode=="quiz" else heading
 var stage: Dictionary={"title":stage_title,"text":"\n".join(lines),"paused":bool(snapshot.get("paused",false))}
 if closed and snapshot.get("reveal",{}).get("diagram",{}) is Dictionary:stage.diagram=snapshot.get("reveal",{}).get("diagram",{})
 board.show_event_content(str(snapshot.get("course","")),heading,stage,status)

func clear() -> void:
 if is_instance_valid(board):board.clear_event_content()
 board=null
 active_room=""
