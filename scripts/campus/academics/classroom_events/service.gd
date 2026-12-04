extends Node
## Host-owned event service. Caller supplies lifecycle and room ownership.
const Bank=preload("res://scripts/campus/academics/classroom_events/event_question_bank.gd")
const Registry=preload("res://scripts/campus/academics/classroom_events/event_registry.gd")
const Discussion=preload("res://scripts/campus/academics/classroom_events/discussion_round.gd")
const MemoryRound=preload("res://scripts/campus/academics/classroom_events/memory_round.gd")
const LessonPlan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const CurriculumSources=preload("res://scripts/campus/academics/curriculum_sources.gd")
const Round=preload("res://scripts/campus/academics/classroom_events/practice_round.gd")
const LapRound=preload("res://scripts/campus/academics/classroom_events/lap_round.gd")
const Demonstration=preload("res://scripts/campus/academics/classroom_events/demonstration_round.gd")
const MathDemonstration=preload("res://scripts/campus/academics/classroom_events/math_demonstration_round.gd")
const AcDemonstration=preload("res://scripts/campus/academics/classroom_events/ac_demonstration_round.gd")
const Mistake=preload("res://scripts/campus/academics/classroom_events/mistake_round.gd")
const Mystery=preload("res://scripts/campus/academics/classroom_events/mystery_round.gd")
const PassRound=preload("res://scripts/campus/academics/classroom_events/pass_round.gd")
const PhysicalRound=preload("res://scripts/campus/academics/classroom_events/physical_round.gd")
const Hands=preload("res://scripts/campus/academics/classroom_events/hand_queue.gd")
const SharedWork=preload("res://scripts/campus/academics/classroom_events/shared_work.gd")
const Authority=preload("res://scripts/campus/academics/classroom_events/participant_authority.gd")
const MAX_ROOMS:=4
const RESERVED_SECONDS:=45.0
const WRAP_RESERVE_SECONDS:=25.0
const ROUND_SECONDS:=30.0
const QUIZ_ROUNDS:=3
const RESULTS_SECONDS:=8.0
const Dialogue=preload("res://scripts/campus/academics/teacher_dialogue.gd")
const Lifecycle=preload("res://scripts/campus/academics/classroom_events/event_lifecycle.gd")
const REQUEST_LIMIT:=8
const REQUEST_WINDOW:=1.0
var game: Node
var rooms:={}
var request_budget:={}
var returning_lap_students: Dictionary={}
var lifecycle:=Lifecycle.new()
signal view_received(room: String,view: Dictionary)
signal action_status_received(class_id: String,event_id: String,op: String,status: String)
signal round_completed(room: String,teacher: String,comment: String)
signal student_called(room: String,teacher: String,peer: int)
signal board_progress(room: String,teacher: String,comment: String)
signal participation_declined(room: String,teacher: String,comment: String)

func configure(owner: Node) -> void:game=owner

## Move the complete event clock together. Preserving submitted timestamps as
## well as the deadline keeps speed scores fair after an interruption.
func shift_timers(room: String,state: Dictionary,elapsed: float) -> void:
 if not is_finite(elapsed) or elapsed<=0.:return
 for key in ["open_at","next_call","called_until","closed_at","duel_lock_at","notice_until","notice_cooldown","board_feedback_at","board_called_at","last_decline_reaction","npc_group_next","question_paused_at"]:
  if state.has(key) and float(state[key])>0.:state[key]=float(state[key])+elapsed
 var round: RefCounted=state.round
 round.deadline+=elapsed;round.started_at+=elapsed
 for identity in round.submitted_at:round.submitted_at[identity]=float(round.submitted_at[identity])+elapsed
 if round is MemoryRound:round.preview_until+=elapsed
 for collection in ["npc_answer_retry_at","group_notice_at"]:
  var entries: Dictionary=state.get(collection,{})
  for key in entries:entries[key]=float(entries[key])+elapsed
 for navigation in state.get("npc_lap_routes",{}).values():
  if float(navigation.get("retry_at",0.))>0.:navigation.retry_at=float(navigation.retry_at)+elapsed
 var activity:=activity_in_room(room)
 for identity in state.get("npc_lap_routes",{}):
  var actor: Dictionary=activity.get("classmates",{}).get(identity,{})
  var walk: Dictionary=state.get("paused_lap_walks",{}).get(identity,actor.get("walk",{}))
  if walk.has("wait_until") and is_finite(float(walk.wait_until)):walk.wait_until=float(walk.wait_until)+elapsed

func _sync_question_pause(room: String,state: Dictionary,now: float) -> bool:
 var faculty: Node=game.get("faculty") as Node
 var questioning:=is_instance_valid(faculty) and faculty.has_method("lesson_question_active") and bool(faculty.lesson_question_active(room))
 if questioning:
  if not state.has("question_paused_at"):
   state.question_paused_at=now
   if state.round.mode=="laps":
    var activity:=activity_in_room(room)
    var saved: Dictionary=state.get_or_add("paused_lap_walks",{})
    for identity in state.get("npc_lap_routes",{}):
     var actor: Dictionary=activity.get("classmates",{}).get(identity,{})
     if actor.has("walk"):
      saved[identity]=actor.walk
      actor.walk={"room":room,"path":[],"visited":[actor.position],"index":0,"returning":false,"wait_until":INF}
      actor.walking=false
  return true
 if state.has("question_paused_at"):
  var elapsed:=maxf(0.,now-float(state.question_paused_at))
  state.erase("question_paused_at")
  shift_timers(room,state,elapsed)
  var activity:=activity_in_room(room)
  for identity in state.get("paused_lap_walks",{}):
   var actor: Dictionary=activity.get("classmates",{}).get(identity,{})
   if not actor.is_empty() and not actor.get("removed_from_class",false):actor.walk=state.paused_lap_walks[identity];actor.walking=true
  state.erase("paused_lap_walks")
 return false

func can_mark_board(peer: int,room: String,now: float) -> bool:
 if not multiplayer.is_server() or not is_instance_valid(game) or not rooms.has(room):return false
 var state: Dictionary=rooms[room]
 if _sync_question_pause(room,state,now):return false
 if state.round.mode!="board" or state.round.closed or now<float(state.open_at) or now>=state.round.deadline:return false
 var activity: Dictionary=activity_in_room(room)
 if activity.get("phase","")!="lesson" or str(activity.get("id",""))!=state.class_id or (not LessonPlan.coverage_driven(activity,activity.get("teaching",{})) and now>=float(activity.get("deadline",0.0))):return false
 var identity:=Authority.resolve(peer,game.session.roster,game.school.identities,activity,game.lecture_classes._inside(peer,room))
 return not identity.is_empty() and state.hands.selected==identity and state.hands.present.has(identity)

## A firm perceived warning may ask the same student to solve the current
## shared board question. It never creates a graded task or interrupts a round.
func call_disruptive_student(peer: int,room: String,teacher: String,now: float) -> bool:
 if not multiplayer.is_server() or not is_instance_valid(game) or not is_finite(now) or not rooms.has(room):return false
 var state: Dictionary=rooms[room]
 if _sync_question_pause(room,state,now):return false
 var round: RefCounted=state.round
 var activity: Dictionary=activity_in_room(room)
 if round.mode!="board" or round.closed or now<float(state.open_at) or now>=round.deadline:return false
 if activity.get("phase","")!="lesson" or activity.get("id","")!=state.class_id or activity.get("teacher","")!=teacher or (not LessonPlan.coverage_driven(activity,activity.get("teaching",{})) and now>=float(activity.get("deadline",0.0))):return false
 var identity:=Authority.resolve(peer,game.session.roster,game.school.identities,activity,game.lecture_classes._inside(peer,room))
 if identity.is_empty() or not round.present.has(identity) or round.submissions.has(identity) or state.called.has(identity) or not state.hands.selected.is_empty():return false
 if not state.hands.call_student(true,round.event_id,identity):return false
 state.called[identity]=true;state.call_count=int(state.call_count)+1
 state.called_until=now+25.0;state.next_call=0.0
 state.board_called_at=now;state.board_strokes_at_call=int(state.board_strokes);state.board_notes_at_call=state.shared.entries.size();state.board_idle_prompted=false
 student_called.emit(room,teacher,peer)
 publish(room,now)
 return true

func _physical_board(room: String) -> Dictionary:
 var papers: Variant=game.school.get("papers")
 if papers is Dictionary:
  for paper in papers.values():
   if paper.get("classroom_board","")==room:return paper
 return {}

func board_stroke(peer: int,room: String,now: float) -> void:
 if not can_mark_board(peer,room,now):return
 var state: Dictionary=rooms[room]
 state.board_strokes=int(state.board_strokes)+1
 if int(state.board_strokes)==1 or int(state.board_strokes)==12:
  _react_to_board(room,state,now,"The selected student has made the first visible stroke on the board." if int(state.board_strokes)==1 else "The selected student has added several visible strokes to the board.")

func _react_to_board(room: String,state: Dictionary,now: float,comment: String) -> bool:
 if now<float(state.board_feedback_at):return false
 state.board_feedback_at=now+6.0
 var activity: Dictionary=activity_in_room(room)
 board_progress.emit(room,str(activity.get("teacher","")),comment)
 return true

func activity_in_room(room: String) -> Dictionary:
 var activity: Dictionary=game.lecture_classes.classes.get(room,{})
 if not activity.is_empty():return activity
 var school: Node=game.school
 if school.has_method("classroom_event_activity"):return school.classroom_event_activity(room)
 return {}

func prefetch_content(activity: Dictionary,_now: float) -> void:
 if not multiplayer.is_server() or not is_instance_valid(game) or activity.get("phase","")!="lesson" or not LessonPlan.coverage_driven(activity,activity.get("teaching",{})):return
 # Planned minisegments already contain their reviewed practice questions.
 # Prepare a separate question bank only for an explicitly requested board
 # challenge; do not author a second activity plan at lecture startup.
 if activity.get("teaching",{}).get("curriculum_source",{}).get("predefined_curriculum",false):
  var controller: Node=game.lecture_classes.classroom_events
  if not is_instance_valid(controller) or not controller.pending_board_challenges.has(str(activity.get("id",""))):return
 var room_value: Variant=activity.get("room","")
 var room:=str(room_value.get("id","") if room_value is Dictionary else room_value)
 var class_id:=str(activity.get("id",""))
 if room.is_empty():return
 var current:=func():return is_instance_valid(game) and str(activity_in_room(room).get("id",""))==class_id and activity_in_room(room).get("phase","")=="lesson"
 Bank.prefetch(game.get("host_openai"),activity,current)

static func taught_text(activity: Dictionary,include_current: bool=false) -> String:
 var taught: Dictionary=activity.get("lecture_taught_facts",{})
 var lines: Array[String]=[]
 var stages: Array=activity.get("teaching",{}).get("stages",[])
 var current_added:=false
 for index in stages.size():
  var stage: Dictionary=stages[index]
  var ids: Array=stage.get("required_fact_ids",[])
  for step in stage.get("steps",[]).size():
   var completed: bool=step<ids.size() and taught.has(str(ids[step]))
   var selected: bool=include_current and not current_added and not completed and index==int(activity.get("lecture_segment",0))
   if completed or selected:
    var value: Variant=stage.steps[step]
    lines.append(str(value.get("text","") if value is Dictionary else value))
    if selected:current_added=true
 return " ".join(lines)

static func demonstration_supported(activity: Dictionary,include_current: bool=false) -> bool:
 var course:=str(activity.get("course",""));var week:=int(activity.get("week",0))
 var text:=taught_text(activity,include_current).to_lower()
 if not LessonPlan.coverage_driven(activity,activity.get("teaching",{})):return course=="ETY155" and week in range(1,7) or course=="ELM253" and week in [3,4,5] or course in ["MTH147","MTH255"]
 var source: Dictionary=activity.get("teaching",{}).get("curriculum_source",{})
 if int(source.get("version",0))==CurriculumSources.VERSION and source.get("course","")==course and int(source.get("week",0))==week:
  # This immutable catalogue is authored by the source builder, not the AI
  # curriculum. Established earlier-course formulas remain legitimate context.
  for prerequisite in source.get("prerequisites",[]):
   if prerequisite is Dictionary and str(prerequisite.get("id","")).begins_with("known:"):text+=" "+str(prerequisite.get("text","")).to_lower()
  # The lesson catalogue keeps only locally relevant formula reminders. A
  # demonstration may reuse another established earlier-week relationship,
  # but must never borrow a formula first introduced later in this course.
  for index in CurriculumSources.FORMULA_FIRST.size():
   var first: Dictionary=CurriculumSources.FORMULA_FIRST[index]
   if first.has(course) and int(first[course])<week:text+=" "+str(CurriculumSources.FORMULA_SUPPORT[index].text).to_lower()
 var compact:=text.replace(" ","").replace("\n","").replace("\t","").replace("×","").replace("*","").replace("_","").replace("−","-").replace("÷","/")
 # A definition mentioning ohms/reactance/slope is insufficient preparation
 # for a numerical prediction. These permanent executors require their actual
 # relationships and combination rules in delivered source facts.
 if course=="ETY155" and week in range(1,7):
  if not _has_relationship(compact,["v=ir","i=v/r","r=v/i","current=voltage/resistance"]):return false
  var series: bool="series" in text and "resistan" in text and (_has_relationship(text,["sum","add"]) or _has_relationship(compact,["rt=r1+r2","rtotal=r1+r2","req=r1+r2"]))
  var parallel: bool="parallel" in text and (_has_relationship(text,["reciprocal","conductance"]) or "1/r" in compact or ("branch" in text and "current" in text and _has_relationship(text,["sum","add"])))
  return week<4 or (week==4 and series) or (week==5 and parallel) or (week==6 and parallel and series)
 if course=="ELM253" and week in [3,4,5]:
  if not _has_relationship(compact,["xl=2πfl","xl=2pifl","xl=ωl","reactance=2πfl"]):return false
  var source_current:=_has_relationship(compact,["i=v/z","i=v/|z","current=voltage/impedance"]) or _has_relationship(text,["complex ratio of ac voltage to current","impedance is voltage divided by current"])
  if week==3:return source_current and "series" in text and "impedance" in text and _has_relationship(compact,["z=r+j","|z|=","sqrt(r"])
  if week==4:return "parallel" in text and _has_relationship(compact,["ir=v/r","ir=vr/r"]) and _has_relationship(compact,["il=-jv/xl","il=v/xl"]) and _has_relationship(text,["vector sum","phasor sum","real and imaginary"])
  return source_current and "series" in text and "parallel" in text and "impedance" in text and "admittance" in text
 return course in ["MTH147","MTH255"] and "slope" in text and "intercept" in text and _has_relationship(compact,["y=mx+b","y=mx+c","y=ax+b","f(x)=mx+b","f(x)=ax+b"])

static func _has_relationship(text: String,forms: Array) -> bool:
 return forms.any(func(form):return str(form) in text)

func start(room: String,now: float,recent_indices: Array=[],mode: String="practice",existing_series: Dictionary={},staged: bool=false,stage_focus: String="",minisegment: bool=false,instruction: Dictionary={}) -> bool:
 if not multiplayer.is_server() or not is_instance_valid(game) or not is_finite(now) or rooms.has(room) or rooms.size()>=MAX_ROOMS:return false
 var event_kind:=mode
 var configuration:=Registry.get_event(event_kind)
 if mode=="physical":configuration={"executor":"physical","seconds":30.,"title":"Live AC station observation"}
 if configuration.is_empty() or configuration.executor=="break":return false
 mode=str(configuration.executor)
 var activity: Dictionary=activity_in_room(room)
 var dynamic:=LessonPlan.coverage_driven(activity,activity.get("teaching",{}))
 var time_left:=float(activity.get("deadline",0))-now
 var round_seconds:=float(configuration.get("seconds",ROUND_SECONDS))
 if dynamic and minisegment and instruction.has("think_seconds") and mode in ["practice","quiz","group","discussion"]:
  round_seconds=clampf(float(instruction.think_seconds),8.,120.)
 if not dynamic and event_kind in ["practice","quiz","board","group","demonstration","mistake","teacher","mystery","duel","pass","race","physical"]:round_seconds=ROUND_SECONDS
 var required:=round_seconds+RESULTS_SECONDS+WRAP_RESERVE_SECONDS if not existing_series.is_empty() else round_seconds+RESERVED_SECONDS
 if activity.get("phase","")!="lesson" or (not dynamic and time_left<required):return false
 if mode=="physical" and (activity.get("kind","")!="lab" or activity.get("course","")!="ELM253" or room!="ac_lab"):return false
 if mode!="physical" and activity.get("kind","")!="lecture":return false
 if mode in ["demonstration","mistake","mystery","pass"] and not demonstration_supported(activity,minisegment):return false
 var members: Array=[]
 for identity in activity.get("students",{}):
  var peer:=int(activity.students[identity].get("peer",0))
  if Authority.resolve(peer,game.session.roster,game.school.identities,activity,game.lecture_classes._inside(peer,room))==str(identity):members.append(identity)
 if members.is_empty():return false
 if mode!="physical":
  for identity in activity.get("classmates",{}):
   var actor: Dictionary=activity.classmates[identity]
   if actor.get("seated",false) and not actor.get("removed_from_class",false) and not actor.get("leaving_class",false) and members.size()<Round.MAX_STUDENTS:members.append(identity)
 if members.size()<int(configuration.get("minimum",1)):return false
 var bench: int=-1
 var lab: RefCounted=null
 if mode=="physical":
  if game.session.labs.is_empty():return false
  for identity in members:
   var assigned: int=int(activity.students[identity].get("bench",-1))
   if assigned>=0 and assigned<game.session.labs.size():bench=assigned;break
  if bench<0:return false
  lab=game.session.labs[bench]
 var id:=Crypto.new().generate_random_bytes(16).hex_encode()
 var resource:=["ac_station_%d"%bench] if mode=="physical" else (["projector","demo_bench"] if mode=="demonstration" else (["board"] if mode in ["board","mistake","teacher","mystery","duel","pass","race"] else (["projector"] if mode in ["quiz","memory"] else ["worksheet"])))
 if not lifecycle.begin(id,room,resource):return false
 var practice: RefCounted
 match mode:
  "laps":practice=LapRound.new()
  "physical":practice=PhysicalRound.new()
  "demonstration":practice=MathDemonstration.new() if str(activity.course) in ["MTH147","MTH255"] else (AcDemonstration.new() if str(activity.course)=="ELM253" else Demonstration.new())
  "mistake":practice=Mistake.new()
  "mystery":practice=Mystery.new()
  "pass":practice=PassRound.new()
  "discussion":practice=Discussion.new()
  "memory":practice=MemoryRound.new()
  _:practice=Round.new()
 var personality: Dictionary=Dialogue.personalities().get(str(activity.get("teacher","")),{})
 var competency:=clampf(float(personality.get("teaching",.5)),0.0,1.0)
 var focus:=clampf(float(personality.get("focus",.5)),0.0,1.0)
 var teacher_seconds:=clampf(25.0-10.0*competency-7.0*focus+minf(3.0,maxi(0,members.size()-1)*.5),8.0,24.0)
 var introduction_seconds:=3.0 if staged and event_kind!="pop_quiz" else 0.0
 var round_end:=now+introduction_seconds+(teacher_seconds if mode=="teacher" else round_seconds)
 var target:=1 if not instruction.is_empty() else int(configuration.get("rounds",1))
 if not dynamic:target=mini(target,clampi(floori((time_left-10.0)/(round_seconds+RESULTS_SECONDS)),1,QUIZ_ROUNDS))
 var series: Dictionary=existing_series if not existing_series.is_empty() else {"completed":0,"target":target,"scores":{},"streaks":{},"teams":{},"labels":{},"recent":[],"event_kind":event_kind,"generated_quiz_ids":[]}
 var prepared:=false
 if mode=="laps":
  var room_bounds: Dictionary=game.campus.registry.get_room(room)
  var low: Vector3=game.campus.registry.vector(room_bounds.bounds_min)
  var high: Vector3=game.campus.registry.vector(room_bounds.bounds_max)
  prepared=practice.prepare_laps(id,round_end,members,low,high)
  if prepared:
   var perimeter:=2.*((high.x-low.x-2.7)+(high.z-low.z-2.7))
   practice.deadline=now+introduction_seconds+clampf(perimeter*10./.92+20.,150.,600.)
 elif mode=="discussion":
  var topic:=str(instruction.get("practice_task","")) if not instruction.is_empty() else taught_text(activity)
  if not topic.is_empty():prepared=practice.prepare_discussion(id,round_end,members,topic.right(450),bool(configuration.get("turns",false)))
 elif minisegment and not instruction.is_empty() and mode in ["practice","quiz","group"]:
  var planned_question: Dictionary=instruction.get("authored_question",{})
  var taught: Dictionary=activity.get("lecture_taught_facts",{})
  if not planned_question.is_empty() and planned_question.get("source_ids",[]).all(func(source_id):return taught.has(str(source_id))):
   prepared=practice.prepare_authored(id,str(activity.course),planned_question,int(game.school.random.randi()),round_end,members)
 elif dynamic and mode in ["practice","quiz","board","group","teacher","duel","race","memory"]:
  var used: Array=series.get("generated_quiz_ids",[]) if mode=="quiz" else activity.get("private_event_used",[])
  var candidates:=Bank.available(activity,used)
  if mode=="memory":candidates=candidates.filter(func(q):return q.get("answer_type","")=="choice")
  if not candidates.is_empty():
   var question: Dictionary=candidates[int(game.school.random.randi())%candidates.size()]
   var assigned:=Bank.choices(question) if mode=="quiz" else question
   if not assigned.is_empty():prepared=practice.prepare_authored(id,str(activity.course),assigned,int(game.school.random.randi()),round_end,members)
   if prepared:
    used.append(Bank.identity(question))
    if mode=="quiz":series.generated_quiz_ids=used
    else:activity.private_event_used=used.slice(maxi(0,used.size()-4))
    if mode=="memory":practice.set_preview(str(question.get("explanation","")),now+introduction_seconds,float(configuration.get("preview_seconds",7.)))
 else:
  prepared=practice.prepare_live(true,id,lab,bench,round_end,members) if mode=="physical" else practice.prepare(true,id,str(activity.course),int(activity.week),int(activity.difficulty),int(game.school.random.randi()),round_end,members,recent_indices)
 if not prepared:lifecycle.cancel(id);lifecycle.states.erase(id);return false
 practice.started_at=now+introduction_seconds+(float(configuration.get("preview_seconds",7.)) if mode=="memory" else 0.)
 practice.mode=mode
 if mode=="demonstration" and (configuration.get("competitive",false) or activity.get("teacher","")=="dr_volts"):
  practice.public_question.prompt="Prediction challenge · Submit your prediction before the reveal. The first correct prediction wins.\n\n"+str(practice.public_question.get("prompt",""))
 if not dynamic and practice.get_script()==Round and not stage_focus.is_empty():practice.focus_question(stage_focus,recent_indices)
 practice.hint_limit=2 if float(personality.get("difficulty",.5))<.35 and mode in ["practice","board","group","teacher"] else 1
 var hands:=Hands.new()
 if not hands.begin(true,id,members):lifecycle.cancel(id);lifecycle.states.erase(id);return false
 var shared:=SharedWork.new()
 if mode in ["board","group"] and not shared.begin(mode,members,dynamic or bool(configuration.get("require_explanation",false))):lifecycle.cancel(id);lifecycle.states.erase(id);return false
 if mode=="group":
  shared.task_kind="peer_tutoring" if event_kind=="peer_tutoring" else ("entrepreneur" if event_kind=="entrepreneur" else "general")
  practice.public_question.prompt=teacher_group_prompt("ms_bird_heart" if event_kind=="peer_tutoring" else ("chad" if event_kind=="entrepreneur" else str(activity.get("teacher",""))),str(practice.public_question.get("prompt","")))
  if event_kind not in ["peer_tutoring","entrepreneur"]:shared.set_question(str(practice.public_question.get("prompt","")))
 lifecycle.advance(id,"preparing");lifecycle.advance(id,"announcing")
 if introduction_seconds==0.:lifecycle.advance(id,"active")
 if mode=="quiz" and not dynamic:
  var teaching: Dictionary=activity.get("teaching",{})
  var covered: Array=teaching.get("stages",[]).slice(0,int(activity.get("lecture_segment",0))+1)
  var evidence:=preload("res://scripts/campus/academics/ai_assessment_plan.gd").curriculum_evidence({"stages":covered})
  var candidates:=available_generated_quizzes(teaching,evidence,series.get("generated_quiz_ids",[]))
  if not candidates.is_empty():
   var draft: Dictionary=candidates[int(game.school.random.randi())%candidates.size()]
   if practice.use_quiz_question(draft,int(game.school.random.randi())):series.generated_quiz_ids.append(_quiz_identity(draft))
 rooms[room]={"class_id":str(activity.id),"teacher":str(activity.get("teacher","")),"event_kind":event_kind,"configuration":configuration,"minisegment":minisegment,"round":practice,"hands":hands,"shared":shared,"open_at":now+introduction_seconds,"next_call":now+clampf(14.0-6.0*float(personality.get("difficulty",.5)),7.0,14.0),"called_until":0.0,"call_count":0,"called":{},"closed_at":0.0,"series":series,"teacher_seconds":teacher_seconds,"duel_lock_at":now+7.0,"duel_locked":false,"duel_slots":[],"physical_bench":bench,"notice_until":0.0,"notice_cooldown":0.0,"board_strokes":0,"board_feedback_at":0.0,"board_called_at":0.0,"board_strokes_at_call":0,"board_notes_at_call":0,"board_idle_prompted":false}
 rooms[room].decline_reactions=0;rooms[room].last_decline_reaction=-100.0
 if minisegment:rooms[room].delivery_receipt={"resolved":false,"presented":false}
 rooms[room].group_prompts={};rooms[room].group_notice_at={};rooms[room].group_status={}
 if mode in ["discussion","memory","laps"]:rooms[room].next_call=0.
 if mode=="board":
  rooms[room].next_call=now+4.0
  var board:=_physical_board(room)
  if not board.is_empty():
   board.board_lines=[];board.board_notes=[];board.revision=int(board.revision)+1
   game.school.broadcast()
 publish(room,now)
 return true

static func _quiz_identity(question: Dictionary) -> String:
 return JSON.stringify([question.get("prompt",""),question.get("explanation",""),question.get("options",[])]).sha256_text()

static func available_generated_quizzes(teaching: Dictionary,evidence: Array[String],used: Array) -> Array[Dictionary]:
 var drafts: Variant=teaching.get("private_classroom_quizzes",[])
 if not drafts is Array:drafts=[]
 if drafts.is_empty() and teaching.get("private_classroom_quiz") is Dictionary:drafts=[teaching.private_classroom_quiz]
 var result: Array[Dictionary]=[]
 var seen: Dictionary={}
 for draft in drafts:
  if not draft is Dictionary or not draft.get("options") is Array:continue
  var answer: Variant=draft.get("answer")
  if draft.options.size()!=4 or not (answer is int or answer is float) or not is_finite(float(answer)) or float(answer)!=0.:continue
  var id:=_quiz_identity(draft)
  if id in used or seen.has(id) or str(draft.get("explanation","")) not in evidence:continue
  seen[id]=true
  result.append(draft)
 return result

func perform(peer: int,room: String,class_id: String,event_id: String,op: String,payload: Variant,now: float) -> String:
 if not multiplayer.is_server() or not is_instance_valid(game) or not game.session.roster.has(peer) or not rooms.has(room) or not is_finite(now):return "denied"
 if room.length()>64 or class_id.length()>64 or event_id.length()>64 or op.length()>16:return "invalid"
 if not allow_request(peer,now):return "rate_limited"
 var state: Dictionary=rooms[room]
 var activity: Dictionary=activity_in_room(room)
 if activity.get("phase","")!="lesson" or str(activity.get("teacher",""))!=str(state.get("teacher","")) or (not LessonPlan.coverage_driven(activity,activity.get("teaching",{})) and now>=float(activity.get("deadline",0.0))):return "denied"
 if str(activity.get("id",""))!=class_id or state.class_id!=class_id:return "denied"
 # Apply the event identity to every action, including shared board notes.
 if state.round.event_id!=event_id:return "not_participating"
 if _sync_question_pause(room,state,now):return "paused"
 if now<float(state.open_at):return "announcing"
 if state.round.closed or now>=state.round.deadline:return "denied"
 var identity:=Authority.resolve(peer,game.session.roster,game.school.identities,activity,game.lecture_classes._inside(peer,room))
 if identity.is_empty():return "denied"
 if not safe_payload(payload,0) or var_to_bytes(payload).size()>4096:return "invalid"
 match op:
  "submit":
   if state.round.mode=="group" and state.configuration.get("require_explanation",false) and not state.shared.explanations.has(identity):return "explanation_required"
   if state.round.mode=="duel" and (not state.duel_locked or identity not in state.duel_slots):return "not_selected"
   var result: String=state.round.submit(true,identity,event_id,payload,now)
   if result=="accepted":
    var outcome_id:=event_id+(":step:%d"%int(state.round.step_index) if state.round.mode=="pass" else "")
    _remember_human_outcome(activity,state.round,identity,outcome_id)
   if result=="accepted" and state.hands.selected==identity:
    state.hands.finish_turn(true,event_id);state.called_until=0.0;state.next_call=now+3.0
   return result
  "hint":
   if payload!=null:return "invalid"
   return state.round.request_hint(true,identity,event_id,now)
  "decline":
   if payload!=null:return "invalid"
   var result: String=state.round.decline(true,identity,event_id,now)
   if result=="accepted":
    if state.hands.selected==identity:
     state.hands.finish_turn(true,event_id);state.called_until=0.0;state.next_call=now+3.0
    else:state.hands.set_hand(true,event_id,identity,false)
    if state.round.mode=="practice" and int(state.decline_reactions)<2 and now-float(state.last_decline_reaction)>=8.0:
     state.decline_reactions=int(state.decline_reactions)+1;state.last_decline_reaction=now
     var teacher:=str(activity.get("teacher",""))
     participation_declined.emit(room,teacher,"A student declined this optional practice round. They may keep following the lesson without participating.")
   return result
  "hand":
   if not payload is bool:return "invalid"
   if state.round.mode=="duel" and state.duel_locked:return "closed"
   if not state.hands.set_hand(true,event_id,identity,payload):return "denied"
   if state.round.mode=="duel":return "accepted"
   if payload and float(state.next_call)<=0.0:
    var personality: Dictionary=Dialogue.personalities().get(str(activity.get("teacher","")),{})
    var talk: float=float(personality.get("talkativeness",.5)) if personality.get("talkativeness")!=null else .5
    state.next_call=now+lerpf(7.0,3.0,clampf(talk,0.0,1.0))
   return "accepted"
  "contribute":
   if state.round.mode not in ["board","group"]:return "denied"
   if state.round.mode=="board":
    if not can_mark_board(peer,room,now):return "not_selected"
    var board:=_physical_board(room)
    if not board.is_empty() and not game.school._near(peer,board.position):return "denied"
   var result: String=state.shared.contribute(identity,payload)
   if result=="accepted" and state.round.mode=="board":
    var board:=_physical_board(room)
    if not board.is_empty():
     board.board_notes=state.shared.view(identity).entries
     board.revision=int(board.revision)+1
     game.school.broadcast()
    _react_to_board(room,state,now,"Good. Explain how that idea helps solve the problem.")
   return result
  "vote":
   if state.round.mode!="group":return "denied"
   return state.shared.vote(identity,payload)
  "explain":
   if state.round.mode!="group":return "denied"
   var explained: String=state.shared.explain(identity,payload)
   if explained=="accepted":
    var team:=str(state.shared.groups.get(identity,""))
    for entry in state.shared.entries:
     if entry.group==team and activity.get("classmates",{}).has(entry.author):
      var collaborations: Dictionary=state.get_or_add("recorded_collaborations",{})
      var pair_key:=str(entry.author)+":"+identity
      if not collaborations.has(pair_key):
       collaborations[pair_key]=true
       game.faculty.brain.remember(entry.author,identity,"study",int(Time.get_unix_time_from_system()))
      break
    if not team.is_empty() and now>=float(state.group_notice_at.get(team,0.0)):
     state.group_notice_at[team]=now+8.0
     state.group_prompts[team]="A teammate added an explanation."
   return explained
 return "invalid"

func _remember_human_outcome(activity: Dictionary,round: RefCounted,identity: String,event_id: String) -> void:
 # The accepted host feedback is the sole source of correctness. In a live
 # prediction round it becomes available only after a valid measurement.
 var outcome: Dictionary=round.submissions.get(identity,{})
 if not outcome.get("correct") is bool:return
 if round.mode=="physical" and (not round.measurement_valid or not round.fault.is_empty()):return
 var faculty: Node=game.get("faculty")
 if is_instance_valid(faculty) and faculty.has_method("record_human_academic_outcome"):
  faculty.record_human_academic_outcome(activity,identity,"quiz",bool(outcome.correct),event_id)

func allow_request(peer: int,now: float) -> bool:
 var bucket: Dictionary=request_budget.get(peer,{"start":now,"count":0})
 if now<float(bucket.start) or now-float(bucket.start)>=REQUEST_WINDOW:bucket={"start":now,"count":0}
 if int(bucket.count)>=REQUEST_LIMIT:return false
 bucket.count=int(bucket.count)+1;request_budget[peer]=bucket
 return true

static func safe_payload(value: Variant,depth: int) -> bool:
 return _safe_payload(value,depth,[512])

static func _safe_payload(value: Variant,depth: int,budget: Array) -> bool:
 budget[0]=int(budget[0])-1
 if depth>12 or int(budget[0])<0:return false
 match typeof(value):
  TYPE_NIL,TYPE_BOOL,TYPE_INT:return true
  TYPE_FLOAT:return is_finite(value)
  TYPE_STRING:return value.length()<=4096
  TYPE_ARRAY:
   if value.size()>128:return false
   for item in value:
    if not _safe_payload(item,depth+1,budget):return false
   return true
  TYPE_DICTIONARY:
   if value.size()>128:return false
   for key in value:
    if not key is String or key.length()>128 or not _safe_payload(value[key],depth+1,budget):return false
   return true
 return false

func view(peer: int,room: String,now: float) -> Dictionary:
 if not multiplayer.is_server() or not rooms.has(room):return {}
 var state: Dictionary=rooms[room];var activity: Dictionary=activity_in_room(room)
 if str(activity.get("id",""))!=state.class_id or str(activity.get("teacher",""))!=str(state.get("teacher","")) or activity.get("phase","")!="lesson" or not game.session.roster.has(peer) or not game.lecture_classes._inside(peer,room):return {}
 if str(game.school.identities.get(peer,"")).is_empty():return {}
 # A matching profile token alone does not make a peer the enrolled student.
 # Observers may see the question, never another student's state or feedback.
 var identity:=Authority.resolve(peer,game.session.roster,game.school.identities,activity,true)
 var paused:=_sync_question_pause(room,state,now)
 if paused:now=float(state.question_paused_at)
 if now<float(state.open_at):
  return {"event_id":state.round.event_id,"class_id":state.class_id,"course":str(activity.get("course","")),"mode":state.round.mode,"stage":"announcing","closed":false,"question":{"prompt":"The teacher is preparing a short activity.","options":[]},"can_submit":false,"paused":paused,"seconds_left":maxf(0.0,float(state.open_at)-now)}
 var snapshot: Dictionary=state.round.snapshot(identity,now)
 snapshot.class_id=state.class_id;snapshot.course=str(activity.get("course",""))
 snapshot.mode=state.round.mode
 snapshot.event_kind=str(state.get("event_kind",state.round.mode))
 snapshot.event_title=str(state.get("configuration",{}).get("title","Class activity"))
 snapshot.closed=state.round.closed
 snapshot.paused=paused
 snapshot.stage="active" if not state.round.closed else "results"
 if now<float(state.notice_until):snapshot.class_notice="The teacher is addressing a classroom interruption."
 if state.round.mode in ["board","group"]:snapshot.shared=state.shared.view(identity)
 if state.round.mode=="group" and not identity.is_empty() and not state.round.closed:
  var team:=str(state.shared.groups.get(identity,""))
  snapshot.team_prompt=str(state.group_prompts.get(team,""))
  if not team.is_empty():
   var team_members:=0;var team_answers:=0;var team_explanations:=0;var team_notes:=0
   for member in state.shared.groups:
    if str(state.shared.groups[member])!=team or not state.round.present.has(member):continue
    team_members+=1
    if state.round.submissions.has(member):team_answers+=1
    if state.shared.explanations.has(member):team_explanations+=1
   for entry in state.shared.entries:
    if str(entry.group)==team and str(entry.get("kind","note"))=="note":team_notes+=1
   snapshot.team_progress={"members":team_members,"notes":team_notes,"explanations":team_explanations,"submitted":team_answers}
 if state.round.mode=="group" and state.round.closed and not identity.is_empty():
  var team:=str(state.shared.groups.get(identity,""))
  if not team.is_empty():
   var members:=0;var answered:=0;var correct:=0
   for member in state.shared.groups:
    if str(state.shared.groups[member])!=team:continue
    members+=1
    if state.round.submissions.has(member):
     answered+=1
     if state.round.submissions[member].get("correct",false):correct+=1
   snapshot.group_result={"team":team,"members":members,"answered":answered,"correct":correct}
   var fastest: Dictionary=_fastest_group(state)
   if not fastest.is_empty():
    snapshot.group_result.fastest_team=str(fastest.team)
    snapshot.group_result.fastest_seconds=float(fastest.seconds)
 snapshot.hands={"count":state.hands.hands.size(),"raised":not identity.is_empty() and identity in state.hands.hands,"selected":not identity.is_empty() and state.hands.selected==identity,"called":not state.hands.selected.is_empty()}
 var raised_peers: Array[int]=[]
 for member in state.hands.hands:
  var hand_peer:=int(activity.get("students",{}).get(member,{}).get("peer",0))
  if hand_peer>0 and game.session.roster.has(hand_peer) and game.lecture_classes._inside(hand_peer,room):raised_peers.append(hand_peer)
 snapshot.raised_peers=raised_peers
 if state.round.mode=="duel":
  snapshot.duel={"locked":bool(state.duel_locked),"volunteers":state.hands.hands.size(),"competitors":state.duel_slots.size(),"selected":identity in state.duel_slots}
  snapshot.can_submit=bool(snapshot.can_submit) and identity in state.duel_slots
  if state.round.closed:
   var winner: String=""
   var best:=INF
   for member in state.duel_slots:
    if state.round.submissions.get(member,{}).get("correct",false) and float(state.round.submitted_at.get(member,INF))<best:
     winner=member;best=float(state.round.submitted_at[member])
   snapshot.duel.winner="Student %d"%(state.duel_slots.find(winner)+1) if not winner.is_empty() else "No correct answer"
   snapshot.duel.won=not identity.is_empty() and identity==winner
   snapshot.duel.points=100 if snapshot.duel.won else 0
 var prediction: bool=state.round.mode=="demonstration" and (activity.get("teacher","")=="dr_volts" or state.configuration.get("competitive",false))
 if prediction:snapshot.prediction_challenge=true
 if (state.round.mode=="race" or prediction) and state.round.closed:
  var winner: String=""
  var best:=INF
  for member in state.round.submissions:
   if state.round.submissions[member].get("correct",false) and float(state.round.submitted_at.get(member,INF))<best:
    winner=member;best=float(state.round.submitted_at[member])
  var ordered: Array=state.round.participants.keys();ordered.sort()
  snapshot.race={"winner":"Student %d"%(ordered.find(winner)+1) if not winner.is_empty() else "No correct answer","won":not identity.is_empty() and winner==identity,"points":100 if not identity.is_empty() and winner==identity else 0}
 if state.round.closed and not identity.is_empty():snapshot.result=state.round.result(identity)
 if state.round.closed and state.round.mode=="quiz":snapshot.totals=state.round.quiz_totals()
 if state.round.closed and state.round.mode in ["quiz","demonstration","mistake","teacher","mystery","duel","pass","race","physical"]:snapshot.reveal=state.round.reveal()
 if state.round.closed:
  var personality: Dictionary=Dialogue.personalities().get(str(activity.get("teacher","")),{})
  var correct_count:=0
  var attempts: int=state.round.submissions.size()
  if state.round.mode=="pass":
   attempts=state.round.step_answers.size()
   for step in state.round.step_answers:
    if step.get("correct",false):correct_count+=1
  else:
   for member in state.round.submissions:
    if state.round.submissions[member].get("correct",false):correct_count+=1
  snapshot.teacher_comment=comment_for_round(state.round,correct_count,attempts,personality)
 if state.round.mode=="teacher" and state.round.closed:
  var beat: Array=[]
  for member in state.round.submissions:
   if state.round.submissions[member].get("correct",false):beat.append(member)
  snapshot.teacher_result={"students_beat_teacher":beat.size(),"teacher_seconds":float(state.teacher_seconds)}
 if state.round.mode=="quiz":
  snapshot.rapid_fire=state.get("event_kind","")=="rapid_fire"
  snapshot.pop_quiz=state.get("event_kind","")=="pop_quiz"
  var series: Dictionary=state.series
  snapshot.round_number=int(series.completed)+1 if not state.round.closed else int(series.completed)
  snapshot.rounds_total=int(series.get("target",1))
  if not identity.is_empty():
   snapshot.personal_points=int(series.scores.get(identity,0))
   snapshot.streak=int(series.streaks.get(identity,0))
  if state.round.closed:
   var leaders: Array=[]
   for member in series.scores:
    leaders.append({"name":str(series.labels.get(member,"Student")),"points":int(series.scores[member])})
   leaders.sort_custom(func(a: Dictionary,b: Dictionary):return int(a.points)>int(b.points))
   snapshot.leaderboard=leaders.slice(0,mini(3,leaders.size()))
   var teams:={"A":0,"B":0}
   for member in series.scores:teams[str(series.teams.get(member,"A"))]+=int(series.scores[member])
   if series.scores.size()>1:snapshot.team_scores=teams
 if paused:
  snapshot.can_submit=false;snapshot.can_hint=false;snapshot.can_decline=false
  snapshot.class_notice="Activity paused while the teacher answers a question."
  if snapshot.has("shared"):snapshot.shared.can_contribute=false;snapshot.shared.can_explain=false
 return snapshot

static func _fastest_group(state: Dictionary) -> Dictionary:
 var fastest:={}
 for member in state.round.submissions:
  if not bool(state.round.submissions[member].get("correct",false)):continue
  var team:=str(state.shared.groups.get(member,""))
  if team.is_empty():continue
  var submitted:=float(state.round.submitted_at.get(member,INF))
  if submitted<float(fastest.get(team,INF)):fastest[team]=submitted
 if fastest.size()<2:return {}
 var ordered:=fastest.keys();ordered.sort_custom(func(a,b):return float(fastest[a])<float(fastest[b]))
 if absf(float(fastest[ordered[0]])-float(fastest[ordered[1]]))<.001:return {}
 return {"team":str(ordered[0]),"seconds":maxf(0.0,float(fastest[ordered[0]])-float(state.open_at))}

## Authoritative result text for the practice UI and the model's observations.
## These are facts, not dialogue attributed to the teacher.
static func outcome_comment(mode: String,correct_count: int,attempts: int,_personality: Dictionary) -> String:
 if attempts==0:return "Practice ended without a submission."
 return "%d of %d %s were correct."%[correct_count,attempts,"submitted steps" if mode=="pass" else "submitted answers"]

static func teacher_group_prompt(teacher: String,course_question: String) -> String:
 match teacher:
  "chad":
   return "Product pitch · Your team is advising a small company on a new product. Solve the course problem below, then post a team note explaining one design decision the result supports.\n\n"+course_question
  "ms_bird_heart":
   return "Peer tutoring · Try the problem on your own and post a team note. Once a teammate posts, use Help teammate to explain one step without giving away the answer. Compare your reasoning before you submit.\n\n"+course_question
  _:
   return course_question

static func comment_for_round(round: RefCounted,correct_count: int,attempts: int,personality: Dictionary) -> String:
 if round.mode=="discussion":return "%d students contributed to the discussion. Summarize their reasoning without awarding correctness points."%attempts
 if round.mode=="laps":return "The optional movement break has ended. Invite students back to their seats and continue teaching."
 if str(round.get("mode"))=="physical":return physical_comment(round,personality)
 if str(round.get("mode"))=="mistake":
  var revealed: Dictionary=round.reveal()
  var answer:=str(revealed.get("answer",""))
  if answer.is_empty():return ""
  return "The deliberately incorrect board current was written incorrectly. The released circuit-solver result after the resistor change is %s. %s"%[answer,outcome_comment("mistake",correct_count,attempts,{})]
 return outcome_comment(str(round.get("mode")),correct_count,attempts,personality)

static func physical_comment(round: RefCounted,_personality: Dictionary={}) -> String:
 if not round.fault.is_empty():return "The station tripped. Switch off power and inspect the circuit before trying again."
 if not round.measurement_valid:return "No valid live station change was recorded; predictions cannot be compared."
 return "The AC station changed from %.2f V to %.2f V RMS."%[round.first_voltage,round.final_voltage]

## A perceived disruption only delays the next optional activity. It never
## changes an active answer window, attendance, or official assessment marks.
func note_disruption(room: String,teacher: String,now: float) -> bool:
 if not multiplayer.is_server() or not is_instance_valid(game) or not is_finite(now) or not rooms.has(room):return false
 var activity: Dictionary=activity_in_room(room)
 var state: Dictionary=rooms[room]
 if str(activity.get("id",""))!=state.class_id or activity.get("phase","")!="lesson" or str(activity.get("teacher",""))!=teacher or state.round.closed or now<float(state.notice_cooldown):return false
 state.notice_until=now+6.0
 state.notice_cooldown=now+20.0
 publish(room,now)
 return true

func _cancel_room(room: String,state: Dictionary,now: float) -> void:
 if state.has("delivery_receipt"):state.delivery_receipt.resolved=true;state.delivery_receipt.presented=false
 if state.round.mode=="laps":_return_lap_students(room,state,activity_in_room(room),now)
 lifecycle.cancel(state.round.event_id)
 lifecycle.states.erase(state.round.event_id)
 if state.round.mode in ["board","group"]:state.shared.finish()
 state.hands.close(true,state.round.event_id)
 if state.round.mode=="board":
  var board:=_physical_board(room)
  if not board.is_empty():
   board.board_lines=[];board.board_notes=[];board.revision=int(board.revision)+1
   game.school.broadcast()
 rooms.erase(room)
 publish(room,now)

func cancel_for_assessment(room: String,class_id: String,now: float) -> void:
 if not multiplayer.is_server() or not rooms.has(room):return
 var state: Dictionary=rooms[room]
 if str(state.class_id)!=class_id:return
 _cancel_room(room,state,now)

func tick(now: float) -> void:
 if not multiplayer.is_server() or not is_instance_valid(game):return
 _step_lap_returns(now)
 for peer in request_budget.keys():
  if not game.session.roster.has(peer):request_budget.erase(peer)
 for room in rooms.keys():
  if game.lecture_classes.has_method("lecture_paused") and game.lecture_classes.lecture_paused(room):continue
  var state: Dictionary=rooms[room];var activity: Dictionary=activity_in_room(room)
  if activity.get("phase","")!="lesson" or str(activity.get("id",""))!=state.class_id or str(activity.get("teacher",""))!=str(state.get("teacher","")) or (not LessonPlan.coverage_driven(activity,activity.get("teaching",{})) and now>=float(activity.get("deadline",0))):
   _cancel_room(room,state,now);continue
  if _sync_question_pause(room,state,now):continue
  sync_roster(room,now)
  if state.round.mode=="physical" and not state.round.closed:
   var bench: int=int(state.physical_bench)
   if bench<0 or bench>=game.session.labs.size():
    _cancel_room(room,state,now);continue
   state.round.observe_live(true,game.session.labs[bench])
  if state.round.mode=="laps" and not state.round.closed and now>=float(state.open_at):
   _classmate_laps(room,state,activity,now)
   for identity in state.round.present:
    var peer:=int(activity.students.get(identity,{}).get("peer",0))
    if peer>0 and game.lecture_classes._inside(peer,room):state.round.observe_position(identity,game.lecture_classes._position(peer),now)
   if state.round.submissions.size()+state.round.declined.size()>=state.round.participants.size():state.round.deadline=now
  if now>=float(state.open_at) and lifecycle.states.get(state.round.event_id,{}).get("phase","")=="announcing":
   lifecycle.advance(state.round.event_id,"active");publish(room,now)
  if state.round.mode in ["quiz","practice","board","group","teacher","race","duel","memory","demonstration","mistake","mystery","pass"] and not state.round.closed and now>=float(state.open_at):
   _classmate_quiz(room,state,activity,now)
  if state.round.mode=="discussion" and not state.round.closed and now>=float(state.open_at)+4.:
   _classmate_discussion(room,state,activity,now)
  if state.round.mode=="group" and now>=float(state.open_at)+7.0 and now<state.round.deadline and not state.round.closed:
   if _classmate_group(room,state,activity,now):publish(room,now)
  if now>=state.round.deadline and not state.round.closed:
   if state.round.submissions.is_empty():
    lifecycle.advance(state.round.event_id,"timed_out")
   else:
    if lifecycle.states.get(state.round.event_id,{}).get("phase","")=="interrupted":lifecycle.advance(state.round.event_id,"active")
    lifecycle.advance(state.round.event_id,"resolving")
    lifecycle.advance(state.round.event_id,"complete")
   state.round.finish(true)
   if state.round.mode=="laps":_return_lap_students(room,state,activity,now)
   if state.round.mode=="physical":
    for identity in state.round.submissions:_remember_human_outcome(activity,state.round,str(identity),str(state.round.event_id))
   if state.round.mode in ["board","group"]:state.shared.finish()
   if state.round.mode=="quiz":_award_quiz(state,activity)
   var correct_count:=0
   var attempts: int=state.round.submissions.size()
   if state.round.mode=="pass":
    attempts=state.round.step_answers.size()
    for step in state.round.step_answers:
     if step.get("correct",false):correct_count+=1
   else:
    for member in state.round.submissions:
     if state.round.submissions[member].get("correct",false):correct_count+=1
   var personality: Dictionary=Dialogue.personalities().get(str(activity.get("teacher","")),{})
   var comment: String=comment_for_round(state.round,correct_count,attempts,personality)
   if state.round.mode=="group" and (float(personality.get("talkativeness",.5))>=.65 or float(personality.get("difficulty",.5))>=.75):
    var fastest: Dictionary=_fastest_group(state)
    if not fastest.is_empty():comment+=" Team %s had the fastest correct submission; at least two teams found a valid answer."%str(fastest.team)
   round_completed.emit(room,str(activity.get("teacher","")),comment)
   state.closed_at=now
   state.hands.close(true,state.round.event_id)
   publish(room,now)
  elif state.round.closed and now>=float(state.closed_at)+(RESULTS_SECONDS if state.round.mode=="quiz" else 10.0):
   if state.round.mode=="quiz" and int(state.series.completed)<int(state.series.get("target",1)):
    var series: Dictionary=state.series
    var previous_id: String=state.round.event_id
    var recent: Array=series.recent.duplicate()
    recent.append(state.round.question_index)
    lifecycle.states.erase(previous_id)
    rooms.erase(room)
    series.recent=recent
    if not start(room,now,recent,str(series.get("event_kind","quiz")),series):publish(room,now)
    continue
   if state.has("delivery_receipt"):
    state.delivery_receipt.resolved=true;state.delivery_receipt.presented=true
    state.delivery_receipt.attempts=state.round.submissions.size()
    state.delivery_receipt.correct=state.round.submissions.values().filter(func(answer):return answer.get("correct",false)).size()
    state.delivery_receipt.declined=state.round.declined.size()
   lifecycle.states.erase(state.round.event_id)
   rooms.erase(room);publish(room,now)
  elif not state.round.closed:
   var changed:=false
   if state.round.mode=="group" and now>=float(state.open_at)+12.0:
    for team in state.shared.group_labels:
     var members:=0;var notes:=0;var answers:=0;var hints:=0;var retries:=0;var revisions:=0
     for member in state.shared.groups:
      if str(state.shared.groups[member])!=team or not state.round.present.has(member):continue
      members+=1
      if state.round.submissions.has(member):answers+=1
      if state.round.hints_used.has(member):hints+=1
      if int(state.round.attempts.get(member,0))>1:retries+=1
      if state.shared.votes.has(member) and not bool(state.shared.votes[member]):revisions+=1
     if members==0:continue
     for entry in state.shared.entries:
      if str(entry.group)==team:notes+=1
     var fingerprint: String="%d:%d:%d:%d:%d"%[notes,answers,hints,retries,revisions]
     if str(state.group_status.get(team,""))==fingerprint or now<float(state.group_notice_at.get(team,0.0)):continue
     state.group_status[team]=fingerprint;state.group_notice_at[team]=now+6.0
     if notes==0 and answers==0:state.group_prompts[team]="No team notes or submissions yet."
     elif revisions>0:state.group_prompts[team]="A teammate marked the proposal for revision."
     elif retries>0 or hints>0:state.group_prompts[team]="A hint or retry has been used during this round."
     elif notes>0 and answers==0:state.group_prompts[team]="Team notes have been started; no answers submitted yet."
     else:state.group_prompts[team]="One or more team members have submitted an answer."
   if state.round.mode=="board" and not state.hands.selected.is_empty() and not state.board_idle_prompted and now>=float(state.board_called_at)+10.0 and int(state.board_strokes)==int(state.board_strokes_at_call) and state.shared.entries.size()==int(state.board_notes_at_call):
    var comment: String="The selected student has been at the board for ten seconds without adding a visible stroke or a shared note."
    if _react_to_board(room,state,now,comment):state.board_idle_prompted=true
   if state.round.mode=="duel" and not state.duel_locked and now>=float(state.duel_lock_at):
    for member in state.hands.hands:
     if state.round.present.has(member):state.duel_slots.append(member)
     if state.duel_slots.size()==2:break
    if state.duel_slots.size()<2 and LessonPlan.coverage_driven(activity,activity.get("teaching",{})):
     for member in state.round.present:
      if member not in state.duel_slots:state.duel_slots.append(member)
      if state.duel_slots.size()==2:break
    if state.duel_slots.is_empty():
     _cancel_room(room,state,now);continue
    state.duel_locked=true
    changed=true
   if state.round.mode in ["duel","pass","physical","discussion","memory","laps"]:
    if changed:publish(room,now)
    continue
   if not state.hands.selected.is_empty() and float(state.called_until)>0.0 and now>=float(state.called_until):
    state.hands.finish_turn(true,state.round.event_id);state.called_until=0.0;state.next_call=now+3.0;changed=true
   if state.hands.selected.is_empty() and int(state.call_count)<2 and float(state.next_call)>0.0 and now>=float(state.next_call):
    if _call_student(room,state,activity,now):
     state.next_call=0.0;changed=true
    else:state.next_call=0.0
   if changed:publish(room,now)

func _call_student(room: String,state: Dictionary,activity: Dictionary,now: float) -> bool:
 var personality: Dictionary=Dialogue.personalities().get(str(activity.get("teacher","")),{})
 var difficulty:=clampf(float(personality.get("difficulty",.5)),0.0,1.0)
 var focus:=clampf(float(personality.get("focus",.5)),0.0,1.0)
 var candidates: Array=[]
 for identity in state.round.present:
  if not state.round.submissions.has(identity) and not state.round.declined.has(identity) and not state.called.has(identity):candidates.append(identity)
 candidates.sort()
 var sampled: String=str(candidates[posmod(state.round.event_id.hash(),candidates.size())]) if not candidates.is_empty() else ""
 var strict_call:=difficulty>=.75 and focus>=.65 and int(state.call_count)==0
 var picked: String=""
 if strict_call:
  var faculty: Node=game.get("faculty") as Node
  if is_instance_valid(faculty) and faculty.has_method("classroom_distracted"):
   for candidate in candidates:
    if bool(faculty.call("classroom_distracted",room,str(activity.get("id","")),str(candidate),now)):picked=str(candidate);break
  if picked.is_empty():picked=sampled
 elif not state.hands.hands.is_empty():
  for identity in state.hands.hands:
   if identity in candidates:picked=str(identity);break
 elif focus>=.55:picked=sampled
 if picked.is_empty() and state.round.mode=="board":picked=sampled
 if picked.is_empty() or not state.hands.call_student(true,state.round.event_id,picked):return false
 state.called[picked]=true;state.call_count=int(state.call_count)+1
 state.called_until=now+(25.0 if state.round.mode=="board" else 8.0)
 if state.round.mode=="board":
  state.board_called_at=now
  state.board_strokes_at_call=int(state.board_strokes)
  state.board_notes_at_call=state.shared.entries.size()
  state.board_idle_prompted=false
 var peer:=int(activity.get("students",{}).get(picked,{}).get("peer",0))
 if peer>0:student_called.emit(room,str(activity.get("teacher","")),peer)
 return true

func _award_quiz(state: Dictionary,activity: Dictionary) -> void:
 var series: Dictionary=state.series
 if int(series.completed)>=int(series.get("target",1)):return
 var members: Array=state.round.participants.keys()
 members.sort()
 for member in members:
  if not series.labels.has(member):
   var slot: int=series.labels.size()+1
   series.labels[member]="Student %d"%slot
   series.teams[member]="A" if slot%2==1 else "B"
  var correct: bool=bool(state.round.submissions.get(member,{}).get("correct",false))
  var streak:=int(series.streaks.get(member,0))+1 if correct else 0
  series.streaks[member]=streak
  series.scores[member]=int(series.scores.get(member,0))+state.round.quiz_points(member)+(10*maxi(0,streak-1) if correct else 0)
 series.completed=int(series.completed)+1
 if int(series.completed)>=int(series.get("target",1)):
  game.lecture_classes.classroom_students.record_quiz_rivals(activity,series.scores)

func _classmate_quiz(room: String,state: Dictionary,activity: Dictionary,now: float) -> void:
 var classmates: Dictionary=activity.get("classmates",{})
 var round: RefCounted=state.round
 var turn:=int(round.step_index) if round.mode=="pass" else 0
 var attempted: Dictionary=state.get_or_add("npc_answer_attempted",{})
 var retry_at: Dictionary=state.get_or_add("npc_answer_retry_at",{})
 for identity in round.participants:
  if not classmates.has(identity) or not round.present.has(identity):continue
  var key:=str(identity)+":"+str(turn)
  if attempted.has(key) or (round.mode!="pass" and round.submissions.has(identity)):continue
  if now<float(retry_at.get(key,0.)):continue
  var actor: Dictionary=classmates[identity]
  var profile: Dictionary=actor.profile
  var delay:=4.+float(posmod(hash([identity,round.event_id]),700))/100.+float(turn)*5.
  if now<float(state.open_at)+delay or now>=round.deadline:continue
  if round.mode=="duel" and (not state.duel_locked or identity not in state.duel_slots):continue
  if round.mode=="pass" and round.current_student()!=identity:continue
  if round.mode=="memory" and now<round.preview_until+3.:continue
  if round.mode=="group" and state.configuration.get("require_explanation",false) and not state.shared.explanations.has(identity):continue
  var proficiency: float=game.lecture_classes.classroom_students.proficiency(identity,activity.course,profile.knowledge)
  var outcome: String
  if round.mode in ["demonstration","mistake","mystery","pass"]:
   var accurate:=float(posmod(hash([identity,round.event_id,turn]),1000))/1000.<proficiency
   var response: String
   if round.mode=="pass":
    var circuit: Dictionary=round.private_assignment.demonstration
    var expected: float=[float(circuit.volts),float(circuit.changed_ohms),round.changed_ma][turn]
    response=str(expected if accurate else expected*1.25+1.)
   else:response=str(round.correct_option if accurate else (int(round.correct_option)+1)%round.public_question.options.size())
   outcome=round.submit(true,identity,round.event_id,response,now)
  else:outcome=round.simulate_quiz_answer(identity,proficiency,now)
  if outcome in ["accepted","retry"]:attempted[key]=true
  if outcome=="retry":
   # Retry is a distinct, later attempt; NPCs do not spin against the grader.
   attempted.erase(key);retry_at[key]=now+4.
  if outcome=="accepted":
   if round.mode=="quiz":
    state.series.labels[identity]=profile.name
    state.series.teams[identity]="A" if posmod(hash(identity),2)==0 else "B"
   game.lecture_classes.classroom_students.record_practice(identity,activity.course,round.submissions[identity].get("correct",false),activity.week,activity,str(round.event_id)+":"+str(turn),"quiz")
   publish(room,now)

func _classmate_discussion(room: String,state: Dictionary,activity: Dictionary,now: float) -> void:
 var client: Node=game.get("host_openai")
 if not is_instance_valid(client) or not client.ready_for_class() or client.busy or state.get("npc_discussion_pending",false):return
 var attempted: Dictionary=state.get_or_add("npc_discussion_attempted",{})
 if attempted.size()>=3:return
 for identity in state.round.present:
  var actor: Dictionary=activity.get("classmates",{}).get(identity,{})
  if actor.is_empty() or attempted.has(identity) or state.round.submissions.has(identity):continue
  if state.round.presentations and state.round.current_speaker(now)!=identity:continue
  attempted[identity]=true;state.npc_discussion_pending=true
  _generate_discussion(room,state,activity,actor,str(identity))
  return

func _generate_discussion(room: String,state: Dictionary,activity: Dictionary,actor: Dictionary,identity: String) -> void:
 var event_id:=str(state.round.event_id)
 var guard:=func():return rooms.get(room,{})==state and not state.round.closed and not state.has("question_paused_at") and activity_in_room(room).get("id","")==state.class_id and state.round.present.has(identity)
 var result: Dictionary=await game.faculty.generate_character_exchange(actor.profile,"discussion:"+event_id.sha256_text().left(24),activity,"",{"initiate":true,"defer_record":true,"intention":"You are participating in this class discussion. Give a concise explanation in your own words based on your knowledge and interest, or remain silent. Do not invent measurements or pretend to know a hidden answer.","teaching_step":{"topic":state.round.topic},"observations":{"current_activity":"student presentation" if state.round.presentations else "class discussion"},"_valid":guard})
 state.npc_discussion_pending=false
 var accepted:=false
 if guard.call() and not result.get("cancelled",false):
  var line:=str(result.get("line","")).strip_edges()
  if line.length()>=5 and line.length()<=600:accepted=state.round.submit(true,identity,event_id,line,game.lecture_classes._now())=="accepted"
  if accepted:
   actor.line=line;actor.action="explaining to classmates";actor.next=maxf(float(actor.get("next",0.)),game.lecture_classes._now()+6.)
   if game.faculty.has_method("present_student_speech"):game.faculty.present_student_speech(room,str(activity.id),identity,line,str(actor.get("mood","steady")),{},1)
   publish(room,game.lecture_classes._now())
 game.faculty.character_interaction.record(result,accepted)

func _classmate_group(room: String,state: Dictionary,activity: Dictionary,now: float) -> bool:
 var client: Node=game.get("host_openai")
 var faculty: Node=game.get("faculty")
 if not is_instance_valid(client) or not is_instance_valid(faculty) or not faculty.has_method("generate_character_exchange"):return false
 if client.busy or not client.ready_for_class() or state.get("npc_group_pending",false) or now<float(state.get("npc_group_next",0.)):return false
 var shared: RefCounted=state.shared
 var attempted: Dictionary=state.get_or_add("npc_group_attempted",{})
 for identity in shared.members:
  var explaining: bool=bool(state.configuration.get("require_explanation",false)) and shared.entries.any(func(entry):return entry.author==identity) and not shared.explanations.has(identity)
  var attempt_key:=str(identity)+(":explain" if explaining else ":note")
  if attempted.has(attempt_key) or (not explaining and shared.entries.any(func(entry):return entry.author==identity)):continue
  var actor: Dictionary=activity.get("classmates",{}).get(identity,{})
  if actor.is_empty() or not actor.seated or actor.get("removed_from_class",false) or actor.get("leaving_class",false):continue
  # NPC helpers belong to shared work, not the graded human participant list.
  if not shared.present.has(identity):continue
  var team: String=shared.groups[identity]
  if not state.round.present.keys().any(func(member):return member!=identity and shared.groups.get(member)==team):continue
  if explaining and not shared.view(identity).can_explain:continue
  attempted[attempt_key]=true
  state.npc_group_pending=true;state.npc_group_next=now+5.0
  _generate_group_contribution(room,state,activity,actor,str(identity),explaining)
  return true
 return false

func _classmate_laps(room: String,state: Dictionary,activity: Dictionary,now: float) -> void:
 var students: Node=game.lecture_classes.classroom_students
 var routes: Dictionary=state.get_or_add("npc_lap_routes",{})
 var active_count:=0
 for identity in state.round.present:
  var actor: Dictionary=activity.get("classmates",{}).get(identity,{})
  if actor.is_empty() or state.round.declined.has(identity) or state.round.submissions.has(identity):continue
  if float(actor.profile.get("traits",{}).get("energy",.5))<.3 or active_count>=4:
   state.round.decline(true,identity,state.round.event_id,now);continue
  active_count+=1
  var navigation: Dictionary=routes.get_or_add(identity,{"paths":{},"failures":0,"retry_at":0.})
  if now<float(navigation.retry_at):continue
  if navigation.get("moving",false) and not actor.has("walk"):
   navigation.paths.erase(int(navigation.get("checkpoint",0)))
   navigation.moving=false;navigation.failures=int(navigation.failures)+1;navigation.retry_at=now+3.
   if int(navigation.failures)>=3:state.round.decline(true,identity,state.round.event_id,now)
   continue
  if actor.has("walk"):
   if int(actor.walk.index)<actor.walk.path.size():continue
   actor.walk.wait_until=state.round.deadline+10.
   var passed:=int(state.round.checkpoints_passed.get(identity,0))
   state.round.observe_position(identity,actor.position,now,2.35)
   if int(state.round.checkpoints_passed.get(identity,0))==passed:continue
   actor.erase("walk");actor.walking=false;navigation.moving=false;navigation.failures=0
   if state.round.submissions.has(identity):continue
  var checkpoint:=int(state.round.checkpoints_passed.get(identity,0))%4
  var target: Vector3=state.round.checkpoints[checkpoint]
  if navigation.paths.has(checkpoint):
   actor.walk={"room":room,"path":navigation.paths[checkpoint].duplicate(),"visited":[actor.position],"index":0,"returning":false,"ignore_own_seat":true,"wait_until":state.round.deadline+10.}
   actor.seated=false;actor.walking=true;actor.action="walking classroom laps"
   navigation.moving=true;navigation.checkpoint=checkpoint
  elif students.act(room,activity,actor,"approach",target,now):
   actor.walk.wait_until=state.round.deadline+10.
   navigation.moving=true;navigation.checkpoint=checkpoint
   if int(state.round.checkpoints_passed.get(identity,0))>0:navigation.paths[checkpoint]=actor.walk.path.duplicate()
  else:
   navigation.failures=int(navigation.failures)+1;navigation.retry_at=now+5.
   if int(navigation.failures)>=3:state.round.decline(true,identity,state.round.event_id,now)

func _return_lap_students(room: String,state: Dictionary,activity: Dictionary,now: float) -> void:
 for identity in state.get("npc_lap_routes",{}):
  var actor: Dictionary=activity.get("classmates",{}).get(identity,{})
  if actor.is_empty():continue
  actor.erase("walk");actor.walking=false
  var key:=str(activity.get("id",""))+":"+str(identity)
  returning_lap_students[key]={"room":room,"class_id":str(activity.get("id","")),"identity":identity,"started":now,"retry_at":now,"tries":0}
 _step_lap_returns(now)

func _step_lap_returns(now: float) -> void:
 if returning_lap_students.is_empty():return
 var students: Node=game.lecture_classes.classroom_students
 for key in returning_lap_students.keys():
  var job: Dictionary=returning_lap_students[key]
  var room:=str(job.room)
  var activity:=activity_in_room(room)
  var actor: Dictionary=activity.get("classmates",{}).get(job.identity,{})
  if str(activity.get("id",""))!=str(job.class_id) or actor.is_empty() or actor.get("removed_from_class",false) or actor.get("leaving_class",false):returning_lap_students.erase(key);continue
  if game.lecture_classes.has_method("lecture_paused") and game.lecture_classes.lecture_paused(room):
   if not job.has("paused_at"):job.paused_at=now
   continue
  if job.has("paused_at"):
   var elapsed:=maxf(0.,now-float(job.paused_at))
   job.started=float(job.started)+elapsed;job.retry_at=float(job.retry_at)+elapsed;job.erase("paused_at")
  if actor.get("seated",false) and actor.position.distance_to(actor.seat)<.2:returning_lap_students.erase(key);continue
  if actor.has("walk") or now<float(job.retry_at):continue
  if int(job.tries)>=12 or now-float(job.started)>60.:
   actor.action="waiting for a clear route to the seat";returning_lap_students.erase(key);continue
  # Another student may temporarily cross the return route. Replan from the
  # actual stopped position without teleporting or abandoning the seat.
  job.tries=int(job.tries)+1;job.retry_at=now+minf(4.,.5+float(job.tries)*.5)
  students.return_to_seat(room,actor)

func _generate_group_contribution(room: String,state: Dictionary,activity: Dictionary,actor: Dictionary,identity: String,explaining: bool=false) -> void:
 var event_id:=str(state.round.event_id)
 var class_id:=str(activity.id)
 var now: float=game.lecture_classes._now()
 var shared: RefCounted=state.shared
 var released: Dictionary=state.round.snapshot(identity,now)
 var result: Dictionary=await game.faculty.generate_character_exchange(actor.profile,"group:"+event_id.sha256_text().left(24)+":"+str(shared.groups[identity]),activity,"",{
  "initiate":true,"defer_record":true,"intention":("Explain one teammate's visible note in your own words and suggest a check without giving away the final answer." if explaining else "Contribute a short note to this practice group based on your knowledge, interest, and the team's visible work.")+" Use a complete thought of at most 160 characters. You may stay silent. Do not claim a correct result or a performed measurement without evidence.",
  "teaching_step":{"task":shared.task(identity),"question":released.get("question",{}),"team_notes":shared.view(identity)},
  "observations":{"current_activity":"group practice"},
  "_valid":func():return _group_contribution_current(room,state,activity,actor,identity,event_id,class_id)})
 state.npc_group_pending=false
 if result.is_empty() or result.get("cancelled",false):return
 var line:=str(result.get("line",""))
 var accepted:=false
 if _group_contribution_current(room,state,activity,actor,identity,event_id,class_id) and line.length()<=SharedWork.MAX_TEXT and not line.is_empty():
  accepted=(shared.explain(identity,line) if explaining else shared.contribute(identity,line,str(actor.profile.name)))=="accepted"
  if accepted and explaining:shared.entries.back().name=str(actor.profile.name)
 if accepted:
  actor.action="discussing group work";actor.next=maxf(float(actor.get("next",0.)),game.lecture_classes._now()+5.0)
  publish(room,game.lecture_classes._now())
 game.faculty.character_interaction.record(result,accepted)

func _group_contribution_current(room: String,state: Dictionary,activity: Dictionary,actor: Dictionary,identity: String,event_id: String,class_id: String) -> bool:
 return rooms.has(room) and rooms[room]==state and str(state.round.event_id)==event_id and not state.round.closed and not state.has("question_paused_at") and str(activity.id)==class_id and activity.phase=="lesson" and activity.get("classmates",{}).get(identity,{})==actor and state.shared.present.has(identity) and actor.get("seated",false) and not actor.get("removed_from_class",false) and not actor.get("leaving_class",false)

func sync_roster(room: String,now: float) -> void:
 if not multiplayer.is_server() or not rooms.has(room):return
 for old_peer in request_budget.keys():
  if not game.session.roster.has(old_peer):request_budget.erase(old_peer)
 var state: Dictionary=rooms[room];var activity: Dictionary=activity_in_room(room)
 if activity.get("phase","")!="lesson" or str(activity.get("id",""))!=state.class_id or str(activity.get("teacher",""))!=str(state.get("teacher","")) or state.round.closed:return
 var room_paused: bool=game.lecture_classes.has_method("lecture_paused") and game.lecture_classes.lecture_paused(room)
 var occupied: bool=not game.lecture_classes.has_method("human_present") or game.lecture_classes.human_present(room)
 # The room's unattended clock is shifted by resume_room, not by roster
 # polling. Continue removing departed participants while it is paused.
 if not room_paused and _sync_question_pause(room,state,now):now=float(state.question_paused_at)
 # Students signing in during a round may participate when there is time to read it.
 if not room_paused and occupied and now<float(state.round.deadline)-8.0:
  for identity in activity.students:
   if state.round.participants.has(identity):continue
   var peer:=int(activity.students[identity].get("peer",0))
   if Authority.resolve(peer,game.session.roster,game.school.identities,activity,game.lecture_classes._inside(peer,room))!=str(identity):continue
   if state.round.participants.size()>=Round.MAX_STUDENTS or state.hands.eligible.size()>=Hands.MAX_STUDENTS:break
   if state.round.add_participant(true,str(identity),now):
    state.hands.add_participant(true,state.round.event_id,str(identity))
    if state.round.mode in ["board","group"]:state.shared.add_member(str(identity))
 for identity in state.round.participants:
  if activity.get("classmates",{}).has(identity):
   var actor: Dictionary=activity.classmates[identity]
   var valid_npc: bool=not actor.get("removed_from_class",false) and not actor.get("leaving_class",false) and (actor.get("seated",false) or state.round.mode=="laps")
   if not valid_npc and state.round.present.has(identity):
    state.round.disconnected(true,identity);state.hands.disconnected(true,identity)
    if state.round.mode in ["board","group"]:state.shared.set_present(str(identity),false)
   continue
  var student: Dictionary=activity.students.get(identity,{})
  var previous:=int(student.get("peer",0))
  # Keep a connected enrollment stable even if another peer presents the same
  # profile token. Rebind a departed peer only when the mapping is unambiguous.
  var peer:=0
  if game.session.roster.has(previous) and str(game.school.identities.get(previous,""))==str(identity):
   peer=previous
  elif not game.session.roster.has(previous):
   var candidates: Array=[]
   for mapped_peer in game.school.identities:
    if game.session.roster.has(mapped_peer) and str(game.school.identities[mapped_peer])==str(identity):candidates.append(int(mapped_peer))
   if candidates.size()==1 and not student.get("done",false):
    peer=candidates[0];student.peer=peer
  var valid:=not Authority.resolve(peer,game.session.roster,game.school.identities,activity,peer>0 and game.lecture_classes._inside(peer,room)).is_empty()
  if valid and not state.round.present.has(identity) and not room_paused:
   if state.round.rejoin(true,identity,now):
    state.hands.rejoined(true,state.round.event_id,identity)
    if state.round.mode in ["board","group"]:state.shared.set_present(str(identity),true)
  elif not valid and state.round.present.has(identity):
   var was_selected: bool=state.hands.selected==identity
   state.round.disconnected(true,identity);state.hands.disconnected(true,identity)
   if state.round.mode in ["board","group"]:state.shared.set_present(str(identity),false)
   if was_selected:
    state.called_until=0.0
    state.next_call=now+3.0 if not state.hands.hands.is_empty() else 0.0
 var phase:=str(lifecycle.states.get(state.round.event_id,{}).get("phase",""))
 # NPCs can remain seated in an unattended room. Their presence must not
 # resume the event, and repeated roster checks must be idempotent.
 if state.round.present.is_empty() or not occupied:
  if phase in ["active","announcing"]:lifecycle.advance(state.round.event_id,"interrupted")
 elif phase=="interrupted" and not room_paused:
  lifecycle.advance(state.round.event_id,"announcing" if now<float(state.open_at) else "active")

@rpc("any_peer","call_remote","reliable")
func request(room: String,class_id: String,event_id: String,op: String,payload: Variant) -> void:
 if not multiplayer.is_server():return
 var peer:=multiplayer.get_remote_sender_id()
 var now:=Time.get_ticks_msec()/1000.0
 var status:=perform(peer,room,class_id,event_id,op,payload,now)
 action_status.rpc_id(peer,class_id,event_id,op,status)
 if status in ["accepted","retry"]:publish(room,now)
 else:receive.rpc_id(peer,room,view(peer,room,now))

@rpc("authority","call_remote","reliable")
func action_status(class_id: String,event_id: String,op: String,status: String) -> void:
 action_status_received.emit(class_id,event_id,op,status)

func publish(room: String,now: float) -> void:
 if not multiplayer.is_server():return
 for recipient in game.session.roster:
  var peer:=int(recipient);var snapshot:=view(peer,room,now)
  if peer==multiplayer.get_unique_id():view_received.emit(room,snapshot)
  elif game.session.online and game.session.peer_connected_now(peer):receive.rpc_id(peer,room,snapshot)

@rpc("authority","call_remote","reliable")
func receive(room: String,snapshot: Dictionary) -> void:
 view_received.emit(room,snapshot)
