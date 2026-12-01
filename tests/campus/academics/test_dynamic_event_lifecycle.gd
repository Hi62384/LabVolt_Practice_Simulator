extends SceneTree
## Real event controller/service/rounds with a deterministic clock, two human
## identities and two NPCs. No Main scene, network, OpenAI or real audio. The
## local prose provider only supplies NPC discussion/group contributions.
const Service=preload("res://scripts/campus/academics/classroom_events/service.gd")
const Controller=preload("res://scripts/campus/academics/classroom_events/controller.gd")
const Projector=preload("res://scripts/campus/academics/classroom_events/projector.gd")
const TeachingBoard=preload("res://scripts/campus/academics/teaching_board.gd")
const Registry=preload("res://scripts/campus/academics/classroom_events/event_registry.gd")
const Profiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const Round=preload("res://scripts/campus/academics/classroom_events/practice_round.gd")

class Session:
	var roster:={1:{},2:{},3:{}}
	var online:=false
	func peer_connected_now(_peer: int) -> bool:return false
class School:
	extends Node
	var identities:={1:"alice",2:"bob",3:"observer"}
	var random:=RandomNumberGenerator.new()
	var official_marks:={}
	var papers:={1:{"classroom_board":"room","position":Vector3.ZERO,"board_lines":[],"board_notes":[],"revision":0}}
	func _near(_peer: int,_point: Vector3) -> bool:return true
	func broadcast() -> void:pass
class Students:
	extends Node
	var results: Array=[]
	var rival_results: Array=[]
	func proficiency(_id: String,_course: String,_knowledge: Dictionary) -> float:return 1.
	func record_practice(id: String,_course: String,correct: bool,_week: int,_activity: Dictionary,event: String,_kind: String) -> void:results.append({"id":id,"correct":correct,"event":event})
	func record_quiz_rivals(_activity: Dictionary,scores: Dictionary) -> void:rival_results.append(scores.duplicate(true))
class Classes:
	extends Node
	var classes: Dictionary={}
	var signs: Dictionary={}
	var clock:=100.
	var classroom_students:=Students.new()
	func _inside(_peer: int,_room: String) -> bool:return true
	func _now() -> float:return clock
	func _stage(activity: Dictionary) -> Dictionary:return {"index":int(activity.lecture_segment),"count":activity.teaching.stages.size(),"title":"Current and units"}
class Brain:
	var interactions:=0
	func remember(_speaker: String,_listener: String,_event: String,_time: int) -> void:interactions+=1
class Interaction:
	var accepted:=0
	func record(_result: Dictionary,was_accepted: bool) -> void:
		if was_accepted:accepted+=1
class Provider:
	extends Node
	var busy:=false
	func ready_for_class() -> bool:return true
class Faculty:
	extends Node
	var questioning:=false
	var brain:=Brain.new()
	var character_interaction:=Interaction.new()
	var outcomes: Array=[]
	var spoken: Array=[]
	var generated:=0
	func lesson_question_active(_room: String) -> bool:return questioning
	func record_human_academic_outcome(_activity: Dictionary,id: String,_kind: String,correct: bool,event: String) -> void:outcomes.append({"id":id,"correct":correct,"event":event})
	func generate_character_exchange(_profile: Dictionary,_listener: String,_activity: Dictionary,_incoming: String,_context: Dictionary) -> Dictionary:
		generated+=1
		return {"line":"Identify the requested quantity first, then check its unit against the circuit description.","source":"local event lifecycle fixture"}
	func present_student_speech(_room: String,_class: String,id: String,line: String,_mood: String,_result: Dictionary,_priority: int) -> void:spoken.append({"id":id,"line":line})
class Game:
	extends Node
	var session:=Session.new()
	var school:=School.new()
	var school_world: Node
	var lecture_classes:=Classes.new()
	var host_openai:=Provider.new()
	var faculty:=Faculty.new()

var game: Game
var service: Node
var controller: Node
var activity: Dictionary
var checks:=0
var matrix: Array=[]
var completed: Array=[]
var failed:=false

func _initialize() -> void:call_deferred("run")

func check(value: bool,message: String) -> bool:
	checks+=1
	if value:return true
	failed=true;push_error(message);quit(1);return false

func advance(now: float) -> void:
	game.lecture_classes.clock=now
	service.tick(now)

func act(peer: int,op: String,payload: Variant,now: float) -> String:
	game.lecture_classes.clock=now
	return service.perform(peer,"room",str(activity.id),str(service.rooms.room.round.event_id),op,payload,now)

func run() -> void:
	create_timer(50.).timeout.connect(func():check(false,"Event lifecycle fixture timed out"))
	game=Game.new();root.add_child(game)
	for child in [game.school,game.lecture_classes,game.host_openai,game.faculty]:game.add_child(child)
	game.lecture_classes.add_child(game.lecture_classes.classroom_students)
	service=Service.new();game.add_child(service);service.configure(game)
	controller=Controller.new();game.add_child(controller);controller.game=game;controller.service=service;controller.enabled=true
	var board:=TeachingBoard.new();game.lecture_classes.add_child(board)
	game.lecture_classes.signs.room={"board":board}
	controller.projector=Projector.new();game.add_child(controller.projector);controller.projector.configure(game)
	if not check(controller.projector.available("room") and not controller.projector.available("absent"),"Event availability reflects the actual room-owned whiteboard"):return
	if not check(controller.projector.get_child_count()==0,"Classroom event adapter created a duplicate display"):return
	service.round_completed.connect(func(_room,_teacher,comment):completed.append(comment))
	for event in Registry.ids():
		if event in ["break","laps"]:continue
		if not await verify_event(str(event)):return
	if not check(matrix.size()==21,"The registered event set changed without matching verification"):return
	var report:={"provider":"local data/prose fixtures; no OpenAI","scene":"controller/service/round nodes; no Main scene","clock":"deterministic simulated seconds","network":"two human identities; no ENet","checks":checks,"events":matrix}
	var output:=OS.get_environment("LABVOLT_EVENT_MATRIX_OUTPUT")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if not check(file!=null,"Cannot write the per-event evidence matrix"):return
		file.store_string(JSON.stringify(report,"  "));file.close()
	print("DYNAMIC_EVENT_LIFECYCLE LOCAL_FIXTURE PASS ",JSON.stringify(report))
	game.queue_free();await process_frame;quit(0)

func setup(event: String) -> bool:
	var teacher:="chad" if event=="entrepreneur" else ("ms_bird_heart" if event=="peer_tutoring" else "mr_bro")
	var weights: Dictionary={}
	for id in Registry.ids():weights[id]=1. if id==event else 0.
	if not check(Profiles.register(teacher,{"events":weights,"event_chance":[.9,.9,.9,.9,.9]}),"Could not configure isolated event selection"):return false
	var questions: Array=[]
	for index in 8:
		questions.append({"id":"fixture.q"+str(index),"kind":"choice","prompt":"In circuit reading %d, which unit measures current?"%index,"options":["amperes","volts","ohms","watts"],"answer":0,"answer_type":"choice","unit":"","explanation":"Current is measured in amperes.","input":{"kind":"choice","options":[]},"source_ids":["f0"]})
	activity={"id":"","room":{"id":"room"},"phase":"lesson","kind":"lecture","teacher":teacher,"course":"ETY155","week":3,"difficulty":0,"deadline":0.,"ai_teaching":true,"students":{"alice":{"peer":1,"done":false},"bob":{"peer":2,"done":false}},"classmates":{},"lecture_segment":0,"lecture_completed_segment":0,"lecture_taught_facts":{"f0":true},"teaching":{"dynamic_curriculum":true,"stages":[{"title":"Current and units","steps":["Ohm's law is I = V / R; current is measured in amperes."],"required_fact_ids":["f0"]},{"title":"Next concept","steps":["Power is measured in watts."],"required_fact_ids":["f1"]}]},"private_event_bank":{"ready":true,"questions":questions}}
	for id in ["npc_a","npc_b"]:activity.classmates[id]={"seated":true,"next":0.,"profile":{"id":id,"name":id,"knowledge":{},"traits":{"energy":.5}}}
	game.lecture_classes.classes.room=activity
	game.lecture_classes.clock=100.;game.school.random.seed=9217
	game.lecture_classes.classroom_students.results.clear();game.lecture_classes.classroom_students.rival_results.clear()
	game.faculty.outcomes.clear();game.faculty.spoken.clear();game.faculty.generated=0;game.faculty.character_interaction.accepted=0
	controller.attempted.clear();service.request_budget.clear();completed.clear()
	for seed in 100:
		activity.id="event-lifecycle-"+event+"-"+str(seed)
		if controller.teaching_boundary("room",activity,100.):break
	return check(service.rooms.has("room") and service.rooms.room.event_kind==event,event+": actual boundary selection did not start the requested executor")

func verify_event(event: String) -> bool:
	if not setup(event):return false
	var row:={"event":event,"executor":str(service.rooms.room.round.mode),"teacher":activity.teacher,"rounds":0,"human_submissions":0,"npc_submissions":0,"normal_completion":false,"next_segment":false,"private_keys":true,"paused_timer":false,"checks":[]}
	var first:=true
	while service.rooms.has("room"):
		var state: Dictionary=service.rooms.room
		var round: RefCounted=state.round
		row.rounds+=1
		var begin:=float(state.open_at)
		if not check(not service.view(1,"room",begin-.01).get("can_submit",false),event+": announcement allowed an early answer"):return false
		advance(begin)
		if not check(controller.teaching_boundary("room",activity,begin),event+": director did not wait for its active event"):return false
		if not check(not Round.has_private_fields(service.view(3,"room",begin)),event+": observer received private fields"):return false
		if not check(act(3,"submit","0",begin+.1)=="denied",event+": observer could participate"):return false
		if first:
			var original_deadline: float=round.deadline
			game.faculty.questioning=true;advance(begin+.2)
			if not check(act(1,"submit","0",begin+2.)=="paused",event+": interruption did not reject active input"):return false
			var frozen: float=service.view(1,"room",begin+2.).seconds_left
			if not check(service.view(1,"room",begin+5.).seconds_left==frozen,event+": interrupted event timer kept running"):return false
			game.faculty.questioning=false;advance(begin+5.2)
			if not check(is_equal_approx(round.deadline,original_deadline+5.),event+": resume did not restore the full answer window"):return false
			row.paused_timer=true;first=false;begin=float(state.open_at)
		if not await exercise_round(event,state,row,begin):return false
		if not check(not round.closed,event+": round closed before its declared deadline"):return false
		advance(round.deadline)
		if not check(round.closed and service.lifecycle.states[round.event_id].phase=="complete",event+": timer did not resolve the submitted round normally"):return false
		if not check(service.lifecycle.reservations.is_empty(),event+": completed event kept its resources"):return false
		if not check(not service.view(1,"room",round.deadline).get("can_submit",true),event+": closed event still accepted input"):return false
		if not verify_results(event,state,row):return false
		for identity in round.submissions:
			if identity in ["alice","bob"]:row.human_submissions+=1
			else:row.npc_submissions+=1
		if not check(int(activity.lecture_segment)==0 and activity.lecture_taught_facts.size()==1,event+": practice modified curriculum progress"):return false
		if not check(game.school.official_marks.is_empty(),event+": practice changed official marks"):return false
		advance(float(state.closed_at)+(8. if round.mode=="quiz" else 10.)+.01)
		await process_frame
	if not check(row.human_submissions>=1 and row.npc_submissions>=1,event+": human/NPC participation was missing"):return false
	if not check(completed.size()==int(row.rounds),event+": normal completion callback count was wrong"):return false
	if not check(service.lifecycle.states.is_empty() and service.lifecycle.reservations.is_empty(),event+": event lifecycle did not clean up"):return false
	if not check(not controller.teaching_boundary("room",activity,game.lecture_classes.clock),event+": director selected a second consecutive event"):return false
	Plan.advance_coverage(activity,activity.teaching)
	if not check(activity.lecture_segment==1 and not activity.lecture_taught_facts.has("f1"),event+": normal resumption skipped the next curriculum segment"):return false
	row.normal_completion=true;row.next_segment=true
	row.npc_academic_results=game.lecture_classes.classroom_students.results.size()
	row.npc_prose_requests=game.faculty.generated
	row.npc_spoken_contributions=game.faculty.spoken.size()
	matrix.append(row)
	print("EVENT_LIFECYCLE ",JSON.stringify(row))
	return true

func correct_answer(round: RefCounted) -> String:
	if round.mode in ["demonstration","mistake","mystery"]:return str(round.correct_option)
	return str(round.private_assignment.questions[round.question_index].answer)

func exercise_round(event: String,state: Dictionary,row: Dictionary,begin: float) -> bool:
	var round: RefCounted=state.round
	var mode:=str(round.mode)
	var done: Dictionary={}
	if mode=="board":
		if not check(service.call_disruptive_student(1,"room",str(activity.teacher),begin+.3),event+": enrolled student could not take the board"):return false
		if not check(act(2,"contribute","An unauthorized board note.",begin+.4)=="not_selected",event+": another student took the writer's board"):return false
		if not check(act(1,"contribute","Match current with amperes before doing the calculation.",begin+.5)=="accepted",event+": selected writer could not contribute"):return false
		service.board_stroke(1,"room",begin+.6)
		if not check(state.board_strokes==1 and game.school.papers[1].board_notes.size()==1,event+": physical board contribution was not recorded"):return false
		row.checks.append("selected writer and recorded board stroke")
	if mode=="duel":
		if not check(act(1,"hand",true,begin+.4)=="accepted" and state.hands.set_hand(true,round.event_id,"npc_a",true),event+": volunteers could not register"):return false
		if not check(act(2,"submit","0",begin+.5)=="not_selected",event+": answer accepted before competitors were selected"):return false
		row.checks.append("human/NPC volunteers and locked competitors")
	if mode=="group":
		for peer in [1,2]:
			if not check(act(peer,"contribute","Match the stated quantity to a named unit before choosing.",begin+1.+float(peer)*.1)=="accepted",event+": human group note rejected"):return false
			if not check(act(peer,"vote",true,begin+1.4+float(peer)*.1)=="accepted",event+": proposal vote rejected"):return false
			if state.configuration.get("require_explanation",false) and not check(act(peer,"submit",correct_answer(round),begin+1.7+float(peer)*.1)=="explanation_required",event+": required explanation was bypassed"):return false
		row.checks.append("team notes, votes and NPC collaboration")
	if mode=="memory":
		if not check(act(1,"submit",correct_answer(round),begin+.4)=="previewing" and service.view(1,"room",begin+.5).get("preview",false),event+": study phase failed to protect the question"):return false
		row.checks.append("preview hidden then answer window")
	var now:=begin+2.
	while now<round.deadline-.15:
		advance(now)
		await process_frame
		if mode=="pass":
			var current:=str(round.current_student())
			if current in ["alice","bob"]:
				var parameters: Dictionary=round.private_assignment.demonstration
				var response:=str(parameters.volts if int(round.step_index)==0 else parameters.changed_ohms)
				if not check(act(1 if current=="alice" else 2,"submit",response,now+.01)=="accepted",event+": sequential human step was rejected"):return false
		elif mode=="discussion":
			for peer in [1,2]:
				var identity: String=game.school.identities[peer]
				if not round.submissions.has(identity) and (not round.presentations or round.current_speaker(now+.01)==identity):
					if not check(act(peer,"submit","Current has units of amperes; selecting the quantity first prevents a unit mix-up.",now+.01)=="accepted",event+": discussion contribution was rejected"):return false
		else:
			for peer in [1,2]:
				var identity: String=game.school.identities[peer]
				if round.submissions.has(identity) or (mode=="duel" and (not state.duel_locked or identity not in state.duel_slots)):continue
				if mode=="memory" and now<round.preview_until:continue
				if mode=="group" and state.configuration.get("require_explanation",false) and not state.shared.explanations.has(identity):
					if not state.shared.view(identity).can_explain:continue
					if not check(act(peer,"explain","The note identifies the quantity first, which lets us check the matching unit.",now+.01)=="accepted",event+": human explanation rejected"):return false
				var response:=correct_answer(round)
				if peer==2:response=str((int(response)+1)%round.public_question.options.size())
				var status:=act(peer,"submit",response,now+.02+float(peer)*.01)
				if not check(status in ["accepted","retry"],event+": ordinary answer failed: "+status):return false
				if status=="retry":done[identity]=true
		if mode=="mystery" and now>=begin+20. and "progressive clues" not in row.checks:
			if not check(service.view(1,"room",now).clues.size()==2,event+": progressive clues missing"):return false
			row.checks.append("progressive clues")
		var sufficient: bool=round.step_index==3 if mode=="pass" else (round.submissions.size()>=2 if mode=="duel" else round.submissions.size()==round.participants.size())
		# Answer delays can finish before the first group-contribution tick.
		# Keep the real round open until the collaboration being tested occurs.
		if mode=="group":
			sufficient=sufficient and state.shared.entries.any(func(entry):return str(entry.author).begins_with("npc_"))
			if state.configuration.get("require_explanation",false):sufficient=sufficient and state.shared.explanations.size()==round.participants.size()
		if sufficient and (mode!="mystery" or now>=begin+20.):break
		now+=1.
	if mode in ["practice","board","group","teacher"]:
		if not check(done.has("bob") and round.submissions.has("bob") and not round.submissions.bob.correct,event+": wrong answer retry/final marking was not exercised"):return false
		row.checks.append("wrong answer retry and final incorrect mark")
	if mode=="pass":
		if not check(round.step_index==3 and round.step_answers.size()==3 and round.submissions.has("npc_a"),event+": problem never passed to the NPC's last step"):return false
		row.checks.append("three sequential host-checked steps")
	if mode=="group":
		if not check(state.shared.entries.any(func(entry):return str(entry.author).begins_with("npc_")),event+": NPC did not contribute a team note"):return false
		if state.configuration.get("require_explanation",false) and not check(state.shared.explanations.size()==4,event+": required human/NPC explanations did not complete"):return false
	if mode=="discussion":
		if not check(game.faculty.spoken.size()==2,event+": NPC discussion was not routed to student speech"):return false
		row.checks.append("ungraded human/NPC explanations with speech dispatch")
	return check(round.submissions.has("alice") and round.submissions.has("npc_a"),event+": expected participants did not submit")

func verify_results(event: String,state: Dictionary,row: Dictionary) -> bool:
	var round: RefCounted=state.round
	var view: Dictionary=service.view(1,"room",round.deadline)
	if round.mode=="discussion":
		if not check(view.contributions.size()==4 and not view.result.has("correct") and round.reveal().is_empty(),event+": discussion assigned an academic correctness result"):return false
	else:
		if not check(view.result.get("correct",false),event+": correct human answer was not marked correct"):return false
		if not check(round.result("npc_a").get("correct",false),event+": proficient NPC answer was not marked correct"):return false
	if round.mode=="quiz":
		if not check(view.personal_points>0 and service.view(2,"room",round.deadline).personal_points==0 and view.leaderboard.size()==3,event+": quiz score or leaderboard was wrong"):return false
		if not check(view.rounds_total==int(Registry.get_event(event).get("rounds",1)),event+": configured number of questions was lost"):return false
		if not check(view.team_scores.A>view.team_scores.B and view.team_scores.B>0,event+": team competition did not include the correct human/NPC outcomes"):return false
		var all_points:=0
		for points in state.series.scores.values():all_points+=int(points)
		if not check(int(view.team_scores.A)+int(view.team_scores.B)==all_points,event+": team totals lost or duplicated individual points"):return false
		row.checks.append("speed points, streaks, leaderboard and human/NPC team totals")
	if round.mode in ["race","duel"] or event=="prediction":
		var winner: Dictionary=view.duel if round.mode=="duel" else view.race
		if not check(winner.won and winner.points==100,event+": earliest correct human answer did not win"):return false
		row.checks.append("earliest correct winner and points")
	if round.mode=="teacher" and not check(view.teacher_result.students_beat_teacher>=2,event+": beating the teacher deadline was not counted"):return false
	if round.mode=="group" and not check(view.group_result.answered==2 and view.group_result.correct==2,event+": same-team NPC and human results were not reported"):return false
	if not check(not str(view.get("teacher_comment","")).is_empty(),event+": normal completion feedback was absent"):return false
	row.checks.append("timer resolution, feedback and resource release")
	return true
