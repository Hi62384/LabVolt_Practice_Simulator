extends Node
const PrintedDocuments = preload("res://scripts/campus/items/printed_document_store.gd")
const Whiteboard = preload("res://scripts/ui/paper_workspace/whiteboard_workspace.gd")
signal updated
signal academic_records_changed
## Emitted on the host after a peer's academic identity has been accepted.
signal identity_registered(peer: int,identity: String)
signal activity_started(entrance: Vector3)
signal activity_completed
const Course = preload("res://scripts/course_generator.gd")
const DormSupplies = preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
var game: Node
var papers := {}
var floor_leads := {}
var next_floor_lead := 1
var worn_gear := {}
var identities := {}
var class_students := {}
var mode := "Freeplay"
var difficulty := 0
var phase := "freeplay"
var remaining := 0.0
var round_id := 0
var activity_epoch := 0
var project := {}
var next_id := 1
var teacher_position := Vector3(0,0,5)
var teacher_goal := Vector3(2,0,4)
var teacher_yaw := 0.0
var sync_clock := 0.0
var local_identity := ""
var sent_identity := false
var gradebook := {}
var archive := {}
const SHARED_EDITS := ["answer","notebook_page","notebook_ruling","erase","stroke","annotation","remove_annotation","undo_annotation","redo_annotation","erase_area","undo_stroke","redo_stroke"]
var document_readers := {}
var document_sequences := {}
var document_sequence := 0
var last_requests := {}
const GradePolicy = preload("res://scripts/campus/academics/grade_policy.gd")
const PendingAssessment = preload("res://scripts/campus/academics/pending_assessment.gd")
const ExplanationGrading = preload("res://scripts/campus/academics/explanation_grading.gd")
const AssessmentPlan = preload("res://scripts/campus/academics/ai_assessment_plan.gd")
const LectureRuntime = preload("res://scripts/campus/academics/lecture_runtime.gd")
const LecturePlan = preload("res://scripts/campus/academics/class_lesson_plan.gd")
const LessonBoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const CourseProgression = preload("res://scripts/campus/academics/course_progression_adapter.gd")
const RecordMetadata=preload("res://scripts/campus/academics/record_metadata.gd")
const Attendance = preload("res://scripts/campus/academics/attendance_ledger.gd")
const ClassStartClock = preload("res://scripts/campus/academics/class_start/class_start_clock.gd")
const GradeWeights = preload("res://scripts/campus/academics/grade_weight_policy.gd")
var class_start = ClassStartClock.new()
var attendance_archive := {}
var local_attendance := {}
const Benches = preload("res://scripts/campus/academics/bench_allocator.gd")
var course_bridge = preload("res://scripts/campus/academics/course_bridge.gd").new()
var room_bridge = preload("res://scripts/campus/academics/room_bridge.gd").new()
var equipment_adapter: Object
var activity := {}
var presentation := {}
var presentation_geometry_cache: Dictionary={}
var sent_presentation_revisions: Dictionary={}
var presentation_resync_at: Dictionary={}
var released_teaching_stage := ""
var public_math_projects := {}
var allocation := {}
var assessment_id := ""
var assessment_deadline := 0.0
var formal_assessment_plan := {}
var teaching_seconds := 300.0
var assessment_seconds := 1800.0
var category_weights := {"lecture":1.0,"lab":1.0}
var recovery_clock := 0.0
var explanation_grading_busy := false
var explanation_retry_at := 0
var explanation_retry_cursor := 0
var explanation_retry_jobs: Dictionary={}
var explanation_connection_signature := ""
var explanation_practice_queue: Array[Dictionary]=[]
const AUTHORED_GRADING_ATTEMPTS := 3
var suspended := false
var host_departure_in_progress := false
var random := RandomNumberGenerator.new()
func build(owner_game: Node) -> void:
	game=owner_game
	equipment_adapter=preload("res://scripts/campus/academics/equipment_evidence.gd").new(game)
	random.randomize()
	for entry in [["user://student_grades.json","gradebook"],["user://teacher_records.json","archive"],["user://student_attendance.json","local_attendance"],["user://teacher_attendance.json","attendance_archive"]]:
		var data=JSON.parse_string(FileAccess.get_file_as_string(entry[0])) if FileAccess.file_exists(entry[0]) else {}
		if data is Dictionary:set(entry[1],data)
	game.session.roster_changed.connect(roster_changed)
	game.session.restarted.connect(_reset_session)
	game.session.leaving.connect(_session_leaving)
	game.characters.changed.connect(_identity_changed)
	if PendingAssessment.end_host_session(archive,_persist_archive)!=OK:
		push_warning("Could not reconcile interrupted class records. The archive will be retried on the next launch.")
	_identity_changed()
func _reset_session() -> void:
	for entry in explanation_practice_queue:explanation_retry_jobs.erase(str(entry.get("retry_key","")))
	explanation_practice_queue.clear()
	document_readers.clear()
	document_sequences.clear()
	document_sequence=0
	host_departure_in_progress=false
	class_start.cancel()
	sent_identity=false
	papers.clear()
	floor_leads.clear()
	next_floor_lead=1
	identities.clear()
	class_students.clear()
	mode="Freeplay"
	phase="freeplay"
	remaining=0
	project={}
	activity={}
	presentation={}
	# Release the old class's reviewed candidate, source context and drafts.
	# Replace the dictionary instead of mutating a still-unwinding coroutine.
	formal_assessment_plan={}
	assessment_deadline=0.
	presentation_geometry_cache.clear();sent_presentation_revisions.clear();presentation_resync_at.clear()
	public_math_projects.clear()
	allocation={}
	teaching_seconds=300
	assessment_seconds=1800
	suspended=false
	updated.emit()
func _identity_changed() -> void:
	# An active session retains its identity even if the appearance changes.
	if game.front.in_game:return
	var cfg := ConfigFile.new()
	cfg.load("user://student_identity.cfg")
	var profile: String=game.characters.selected if game.characters.selected!="" else "__default__"
	local_identity=str(cfg.get_value("profiles",profile,""))
	if local_identity=="":
		local_identity=Crypto.new().generate_random_bytes(24).hex_encode()
		cfg.set_value("profiles",profile,local_identity)
		cfg.save("user://student_identity.cfg")
	sent_identity=false
	_deliver_host_departure_grade()
	academic_records_changed.emit()
func start(new_mode: String,level: int) -> void:
	if not multiplayer.is_server():return
	if formal_active():
		_notice(1,"Finish or explicitly abandon the active assessment before changing activities.")
		return
	class_start.cancel()
	activity_epoch+=1
	activity={}
	presentation={}
	allocation={}
	mode=new_mode
	teaching_seconds=300
	assessment_seconds=1800
	difficulty=clampi(level,0,4)
	papers.clear()
	class_students.clear()
	phase="freeplay"
	remaining=0
	if not identities.has(1):_identify(1,local_identity)
	if mode=="Class":_clear_earthing_demo();_new_round()
	broadcast()
func roster_changed() -> void:
	for peer in sent_presentation_revisions.keys():
		if not game.session.roster.has(peer):sent_presentation_revisions.erase(peer)
	for peer in document_readers.keys():
		if not game.session.roster.has(peer):document_readers.erase(peer)
	for peer in document_sequences.keys():
		if not game.session.roster.has(peer):document_sequences.erase(peer)
	if not multiplayer.is_server():
		if game.session.roster.has(multiplayer.get_unique_id()) and not sent_identity:
			sent_identity=true
			register_identity.rpc_id(1,local_identity)
		return
	for peer in identities.keys():
		if not game.session.roster.has(peer):
			var token: String=identities[peer]
			if not host_departure_in_progress:_fail_departing(token,peer)
			for id in papers.keys():
				var paper: Dictionary=papers[id]
				if paper.owner!=peer:continue
				# Preserve the active official sheet and written answers across a
				# temporary network disconnect, just as room-class sheets are kept.
				if str(paper.get("room_class",""))!="" or (mode=="Class" and int(paper.get("class_round",0))==round_id):
					paper.owner=0
					if paper.held:paper.stowed=true
					paper.held=false
					paper.revision+=1
				else:papers.erase(id)
			identities.erase(peer)
	if game.session.online and not identities.has(1):
		_identify(1, local_identity)
		return
	broadcast()
@rpc("any_peer","call_remote","reliable",4)
func register_identity(token: String) -> void:
	if multiplayer.is_server():_identify(multiplayer.get_remote_sender_id(),token)
func _identify(peer: int,token: String) -> void:
	if not game.session.roster.has(peer) or identities.has(peer) or token.length()!=48 or not token.is_valid_hex_number():return
	if identities.values().has(token):
		token=Crypto.new().generate_random_bytes(24).hex_encode()
		_notice(peer,"That profile is already in this session. This instance will use a separate guest grade record.")
	if mode=="Class" and phase in ["travel","lesson"] and not class_students.has(token) and not _is_replay(token, project):
		var enrollment: Array[Dictionary]=[_enrollment_record(token,assessment_id,project,peer==1)]
		if PendingAssessment.enroll(archive,enrollment,_persist_archive)!=OK:
			_notice(peer,"Class enrollment could not be saved. Ask the host to retry admission.")
			return
	identities[peer]=token
	var visible_records: Dictionary=archive.get(token,{}).duplicate(true)
	for key in visible_records:
		if visible_records[key] is Dictionary:visible_records[key]=_public_grade_record(visible_records[key])
	if peer==1:_identity_accepted(token,visible_records)
	elif game.session.online:_identity_accepted.rpc_id(peer,token,visible_records)
	_restore_submitted_papers(peer,token)
	if mode=="Class":
		if class_students.has(token):
			if phase in ["travel","lesson"]:class_start.arrive(token,Time.get_ticks_usec())
			if phase=="lesson":_record_attendance(peer)
			if bool(class_students[token].get("done",false)):
				_notice(peer,"Your previous class assignment is closed.")
			elif phase=="assignment" and not bool(class_students[token].get("done",false)):
				# The authenticated identity, not the transient network peer ID,
				# owns an unfinished sheet. Restore its original answers on reconnect.
				var restored_paper:=false
				for paper in papers.values():
					if paper.get("identity","")==token and int(paper.get("class_round",0))==round_id:
						paper.owner=peer
						# Hidden after disconnect; make the reissued sheet visible
						# on the student desk even if it was previously held.
						paper.held=false
						paper.stowed=false
						paper.position=_desk(peer)
						paper.revision+=1
						restored_paper=true
				if not restored_paper:_give(peer,project,false,true)
		elif phase in ["travel","lesson"]:
			class_students[token]={"done":false,"replay":_is_replay(token, project)}
			activity.erase("lecture_assessment_prepared")
			class_start.arrive(token,Time.get_ticks_usec())
			if phase=="lesson":_record_attendance(peer)
			_individual_project(token)
			if activity.get("kind","")=="lab" and not allocation.has(token):
				var counts := [0,0,0]
				for slot in allocation.values():counts[int(slot.bench)]+=1
				var bench: int=counts.find(counts.min())
				allocation[token]={"bench":bench,"group":bench,"individual":true}
			if not activity.is_empty():_give_slip(peer)
		elif phase=="assignment":
			_give(peer,project,false,false)
			_notice(peer,"You joined during the lab. This copy is ungraded practice; your first graded round starts after the break.")
	identity_registered.emit(peer,token)
	broadcast()

func _restore_submitted_papers(peer: int,token: String) -> void:
	# A submitted sheet can finish grading while its owner is disconnected.
	# Return both pending and already-marked sheets to the authenticated owner.
	for paper in papers.values():
		if int(paper.get("owner",0))!=0 or str(paper.get("identity",""))!=token:continue
		if paper.get("mark",{}).is_empty() and not paper.get("grading_pending",false):continue
		paper.owner=peer
		paper.held=false
		paper.stowed=false
		paper.revision=int(paper.get("revision",0))+1
@rpc("authority","call_remote","reliable",4)
func _identity_accepted(token: String,records: Dictionary) -> void:
	local_identity=token
	var settled: Array = records.values().filter(func(record): return record is Dictionary and not record.has("pending_assessment_version"))
	settled.sort_custom(RecordMetadata.precedes)
	for record in settled:
		_receive_grade(record)
	academic_records_changed.emit()
func _desk(peer: int) -> Vector3:
	if not activity.is_empty():
		var room: Dictionary=activity.get("room",{})
		var desks: Array=room.get("desks",[])
		var peers: Array=identities.keys();peers.sort()
		if not desks.is_empty():return room_bridge.point(desks[posmod(peers.find(peer),desks.size())])
		return room_bridge.point(room.get("teacher_position",Vector3.ZERO))+Vector3((peer%4-1.5)*.7,.895,-2.0-float(peer%2))
	return Vector3(-6.5 if peer%2==0 else 6.5,.895,1.5 if peer%3==0 else 6.0)+Vector3((peer%3-1)*.55,0,-.25)
func held(peer: int) -> int:
	for id in papers:
		if papers[id].owner==peer and papers[id].held:return int(id)
	return 0
func _individual_project(token: String) -> Dictionary:
	if not class_students.has(token):return project
	var metadata := RecordMetadata.from_project(archive.get(token, {}).get(GradePolicy.attempt_id(assessment_id, token), {}))
	if str(activity.get("course_id","")) not in ["MTH147","MTH255"]:
		if metadata.is_empty():return project
		var issued := project.duplicate(true)
		issued.merge(metadata, true)
		return issued
	var record: Dictionary=class_students[token]
	if record.has("project"):
		# The generated questions were preflighted before any enrollment commit;
		# add the durable attempt metadata after enrollment is written.
		record.project.merge(metadata,true)
		return record.project
	# Persist this immutable version before teaching/test time; reconnect never regenerates.
	var seed_value: int=(assessment_id+":"+token).sha256_text().substr(0,7).hex_to_int()
	var generated: Dictionary=course_bridge.generate(str(activity.course_id),int(activity.week),"lecture",difficulty,seed_value)
	if generated.is_empty() or generated.has("error"):return {}
	generated.assessment_id=assessment_id
	generated.merge(metadata, true)
	if project.has("official_assessment_title"):
		generated.title = project.official_assessment_title
	if not generated.has("assessment_policy"):generated.assessment_policy={}
	for permission in ["formula_allowed","calculator_allowed"]:generated.assessment_policy[permission]=bool(project.get("assessment_policy",{}).get(permission,false))
	record.project=generated.duplicate(true)
	return record.project
func _give(peer: int,assignment: Dictionary,lesson: bool,class_copy: bool,supply := false) -> int:
	if str(assignment.get("practice_scope",""))=="ungraded" and (class_copy or not lesson):return 0
	if class_copy:
		assignment=_individual_project(str(identities.get(peer,"")))
		if assignment.is_empty():_notice(peer,"Your assessment could not be prepared. Ask the host to restart the activity.");return 0
	var replay := class_copy and bool(class_students.get(identities.get(peer, ""), {}).get("replay", false))
	if class_copy and not replay:
		var token := str(identities.get(peer,""))
		var obligation := {"id":GradePolicy.attempt_id(assessment_id,token),"assessment_id":assessment_id,"profile":token,"title":str(assignment.get("title","Class assignment")),"course_id":assignment.get("course_id","ELM253"),"kind":assignment.get("kind","lecture"),"week":assignment.get("week",1),"difficulty":difficulty,"lesson":false,"time":Time.get_datetime_string_from_system()}
		obligation.merge(CourseProgression.record_fields(assignment),true)
		obligation.merge(RecordMetadata.from_project(assignment),true)
		obligation["class_authority_role"]="host" if peer==1 else "guest"
		if PendingAssessment.prepare(archive,obligation,_persist_archive)!=OK:return 0
	var count := 0
	for paper in papers.values():
		if paper.owner==peer and DormSupplies.paper_supply(paper).is_empty():count+=1
	if count>=6 and not class_copy and not supply:
		_notice(peer,"Keep up to six sheets. Trash an unwanted sheet first.")
		return 0
	var can_hold := held(peer)==0 and not _holding_cable(peer) and not _holding_kit(peer)
	var id := next_id
	next_id+=1
	var destination := _practice_desk(peer, assignment) if assignment.get("practice_scope") == "ungraded" else _desk(peer)
	papers[id]={"id":id,"document_uid":Crypto.new().generate_random_bytes(16).hex_encode(),"owner":peer,"identity":identities.get(peer,""),"owner_name":game.session.roster.get(peer,{}).get("name","Student"),"project":assignment.duplicate(true),"lesson":lesson,"class_round":round_id if class_copy else 0,"held":can_hold,"position":destination,"course_id":assignment.get("course_id","ELM253"),"kind":assignment.get("kind","lab"),"assessment_id":assessment_id if class_copy else "","procedure":{},"page":0,"answers":{},"strokes":{},"mark":{},"revision":0}
	papers[id].replay = replay
	if str(assignment.get("course_id","")).begins_with("MTH"):
		papers[id].math_policy=course_bridge.paper_policy(assignment,lesson or not class_copy)
	if lesson:
		papers[id].project.questions=papers[id].project.get("questions",[]).slice(0,3)
		if not assignment.has("course_id"):
			papers[id].project.teaching=preload("res://scripts/lesson_content.gd").teaching(int(assignment.get("topic",0)))
	if lesson and assignment.has("course_id"):
		var teaching: Dictionary=course_bridge.lesson_for_assignment(assignment,420)
		papers[id].project.teaching={"equipment":str(teaching.get("equipment_text",assignment.get("procedure",""))),"worked":str(teaching.get("worked",assignment.get("theory","")))}
		if str(assignment.course_id).begins_with("MTH"):papers[id].project.lesson_stages=teaching.get("stages",[]).duplicate(true)
	if lesson and not supply and not str(assignment.get("course_id","")).begins_with("MTH"):
		var project_data: Dictionary=papers[id].project
		var instructions := str(project_data.get("teaching",{}).get("equipment",""))
		if not project_data.has("practice_instruction_pages") and instructions.length()>480:
			project_data.practice_instruction_pages=preload("res://scripts/campus/academics/open_lab/practice/practice_service.gd").instruction_pages(instructions)
	if not can_hold:_notice(peer,"Your new sheet is on a student desk. Look for your name on its cover.")
	return id
func _holding_cable(peer: int) -> bool:
	var dc: Node = game.get("dc_lab")
	if is_instance_valid(dc) and (dc.carried_leads.has(peer) or (peer == multiplayer.get_unique_id() and dc.lead_color >= 0)):return true
	for lab in game.session.labs:
		if not lab.holding(peer).is_empty():return true
	return false
func request(action: Dictionary) -> void:
	var item := str(action.get("op",""))
	if item in SHARED_EDITS:
		document_sequence+=1
		action.sequence=document_sequence
	if DormSupplies.is_notebook(item):
		action.content=preload("res://scripts/notebook_store.gd").read(game.characters.selected,DormSupplies.notebook_uid(item))
	if str(action.get("op","")) in ["new","pickup","place","page","trash","submit"]:game.sfx.play("trash" if action.op=="trash" else "paper")
	if multiplayer.is_server():apply(multiplayer.get_unique_id(),action)
	elif game.session.online:_request.rpc_id(1,action)
@rpc("any_peer","call_remote","reliable",4)
func _request(action: Dictionary) -> void:
	if multiplayer.is_server():apply(multiplayer.get_remote_sender_id(),action)
func _near(peer: int,point: Vector3) -> bool:
	var pos: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
	return pos.distance_to(point)<3.6

func shareable_document(paper: Dictionary) -> bool:
	if paper.get("printed",false):return false
	if paper.is_empty() or paper.get("held",false) or paper.get("stowed",false):return false
	if not multiplayer.is_server():return bool(paper.get("shared_capable",false))
	if not paper.mark.is_empty() or _official(paper) or _class_assessment(paper) or not str(paper.get("room_class","")).is_empty():return false
	return bool(paper.get("notebook",false)) or (not paper.get("guide",false) and DormSupplies.paper_supply(paper).is_empty())

func shared_document_access(peer: int, paper: Dictionary) -> bool:
	if not multiplayer.is_server():return bool(paper.get("shared_access",false))
	return document_readers.get(peer,0)==int(paper.get("id",0)) and game.session.roster.has(peer) and shareable_document(paper) and _near(peer,paper.position)

func is_throw_landing(peer: int,point: Vector3) -> bool:
	return is_instance_valid(game.item_throw) and game.item_throw.is_landing(peer,point)

func ground_drop_position(point: Variant, peer: int) -> Variant:
	if not point is Vector3 or not point.is_finite():return null
	if is_throw_landing(peer,point):return point+Vector3.UP*.005
	var feet: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
	if not feet.is_finite() or feet.distance_to(point)>1.8:return null
	var space: PhysicsDirectSpaceState3D=game.get_world_3d().direct_space_state
	var top := Vector3(point.x,feet.y+.35,point.z)
	var obstruction := PhysicsRayQueryParameters3D.create(feet+Vector3.UP*.35,top,1)
	if not space.intersect_ray(obstruction).is_empty():return null
	var floor_ray := PhysicsRayQueryParameters3D.create(top,top-Vector3.UP*.9,1)
	var floor_hit := space.intersect_ray(floor_ray)
	if floor_hit.is_empty() or floor_hit.normal.y<.75:return null
	return floor_hit.position+Vector3.UP*.005

func _move_floor_lead(peer: int, action: Dictionary) -> void:
	if action.op=="pickup_floor_lead":
		var id := int(action.get("id",0))
		var lead: Dictionary=floor_leads.get(id,{})
		if lead.is_empty() or lead.owner!=peer or not _near(peer,lead.position):return
		if held(peer)!=0 or _holding_cable(peer) or _holding_kit(peer):return
		if lead.dc:
			game.dc_lab.carried_leads[peer]=lead.color
			game.dc_lab.carried_lead_stations[peer]=lead.station
			game.dc_lab._reply_hotbar_lead(peer,true)
		else:
			var lab=game.session.labs[lead.station]
			if lab.cables.size()>=120:return
			lab.cables.append({"id":lab.next_id,"a":"","b":"","owner":peer,"creator":peer,"color":lead.color})
			lab.next_id+=1
			lab.revision+=1
			game.session.broadcast()
		floor_leads.erase(id)
	else:
		var point: Variant=ground_drop_position(action.get("position"),peer)
		if point==null:return
		if floor_leads.size()>=128:
			_notice(peer,"Pick up a dropped lead before dropping another.")
			return
		var dc: Node=game.dc_lab
		var lead: Dictionary={}
		if dc.carried_leads.has(peer):
			if dc.pending_endpoints.has(peer):
				_notice(peer,"Disconnect the lead before dropping it.")
				return
			lead={"dc":true,"station":dc.carried_lead_stations.get(peer,0),"color":dc.carried_leads[peer]}
			dc.carried_leads.erase(peer)
			dc.carried_lead_stations.erase(peer)
			dc._reply_hotbar_lead(peer,true)
		else:
			for index in game.session.labs.size():
				var lab=game.session.labs[index]
				var cable: Dictionary=lab.holding(peer)
				if cable.is_empty():continue
				if cable.a!="" or cable.b!="":
					_notice(peer,"Disconnect the lead before dropping it.")
					return
				lead={"dc":false,"station":index,"color":cable.color}
				lab.cables.erase(cable)
				lab.revision+=1
				game.session.broadcast()
				break
		if lead.is_empty():return
		lead.merge({"owner":peer,"position":point})
		floor_leads[next_floor_lead]=lead
		next_floor_lead+=1
	broadcast()

func _can_mark_whiteboard(peer: int, paper: Dictionary) -> bool:
	var held_id:=held(peer)
	var has_marker:=DormSupplies.paper_supply(papers.get(held_id,{}))=="marker"
	if not paper.has("wall_normal") or not _near(peer,paper.position):return false
	var classroom_room:=str(paper.get("classroom_board",""))
	if not has_marker:
		if held_id!=0 or classroom_room.is_empty():return false
		var class_events=game.lecture_classes.classroom_events
		if not is_instance_valid(class_events) or not class_events.enabled or not is_instance_valid(class_events.service) or not class_events.service.can_mark_board(peer,classroom_room,Time.get_ticks_msec()/1000.0):return false
	if not classroom_room.is_empty():
		var events=game.lecture_classes.classroom_events
		if is_instance_valid(events) and events.enabled and game.lecture_classes.classes.has(classroom_room):
			if not is_instance_valid(events.service) or not events.service.can_mark_board(peer,classroom_room,Time.get_ticks_msec()/1000.0):return false
	return true

func _mark_whiteboard(peer: int, action: Dictionary) -> void:
	var id := int(action.get("id",0))
	var paper: Dictionary=papers.get(id,{})
	if not _can_mark_whiteboard(peer,paper):return
	var classroom_room:=str(paper.get("classroom_board",""))
	var lines: Variant=paper.get("board_lines",[])
	var op := str(action.get("op","board_mark"))
	if op=="board_edit":
		match action.get("edit",""):
			"undo":
				if lines.is_empty() or int(paper.get("board_last_writer",0))!=peer:return
				lines.pop_back()
			"clear":
				if not paper.has("classroom_board") and int(paper.owner)!=peer:return
				lines=[]
			_:return
		paper.board_last_writer=0
	elif op=="board_path":
		var path: Variant=action.get("points")
		if not path is PackedVector2Array or path.size()<2 or path.size()>240:return
		for point in path:
			if not _valid_board_point(point):return
		var color: Variant=action.get("color")
		var width: Variant=action.get("width")
		if not color is String or color.length()!=6 or not Color.html_is_valid(color):return
		if not (width is float or width is int) or not is_finite(float(width)) or float(width)<2 or float(width)>24:return
		if not _board_room_left(peer,paper,lines,path.size()):return
		lines.append({"points":path,"color":color,"width":width})
		paper.board_last_writer=peer
	else:
		lines=_mark_board_segment(peer,action,paper,lines)
		if lines==null:return
	paper.board_lines=lines
	paper.revision=int(paper.revision)+1
	if not classroom_room.is_empty() and op!="board_edit" and not action.get("erase",false):
		var events=game.lecture_classes.classroom_events
		if is_instance_valid(events) and events.enabled and events.service.rooms.has(classroom_room):events.service.board_stroke(peer,classroom_room,Time.get_ticks_msec()/1000.0)
	broadcast()

func _valid_board_point(point: Variant) -> bool:
	return point is Vector2 and point.is_finite() and point.x>=0 and point.y>=0 and point.x<=1 and point.y<=1

func _board_room_left(peer: int, paper: Dictionary, lines: Array, added: int) -> bool:
	var budget := added
	for line in lines:budget+=line.get("points",[]).size() if line is Dictionary else line.size()
	if budget<=16000 and lines.size()<4000:
		paper.erase("board_limit_reported")
		return true
	if not paper.get("board_limit_reported",false):
		paper.board_limit_reported=true
		_notice(peer,"The whiteboard is full. Erase a section to continue.")
	return false

func _mark_board_segment(peer: int, action: Dictionary, paper: Dictionary, lines: Array) -> Variant:
	var from: Variant=action.get("from")
	var to: Variant=action.get("point")
	if not _valid_board_point(from) or not _valid_board_point(to):return null
	if action.get("erase",false):
		var raw_radius: Variant=action.get("radius",.045)
		if not (raw_radius is float or raw_radius is int) or not is_finite(float(raw_radius)):return null
		var radius := clampf(float(raw_radius),.0025,.12)
		var aspect := Whiteboard.aspect_for(paper)
		var normalized: Array=[]
		for line in lines:
			var path := {"points":Array(Whiteboard.points(line))}
			if line is Dictionary:
				path.color=line.color
				path.width=line.width
			normalized.append(path)
		var remaining := preload("res://scripts/paper_ink.gd").erase_area(normalized,to,Vector2(radius,radius*aspect),from)
		if remaining==normalized:return null
		var fragments: Array=[]
		for line in remaining:
			var points := PackedVector2Array(line.points)
			if points.size()==1:points.append(points[0])
			fragments.append(_board_fragment(line,points) if line.has("color") else points)
		paper.erase("board_last_writer")
		return fragments
	if not _board_room_left(peer,paper,lines,2):return null
	var continues: bool = bool(action.get("continue",false)) and not lines.is_empty() and from!=to and paper.get("board_last_writer",0)==peer
	if continues and not lines.back() is Dictionary and lines.back().size()<256 and lines.back()[-1]==from:
		var run := PackedVector2Array(lines.back())
		run.append(to)
		lines[-1]=run
	else:
		lines.append(PackedVector2Array([from,to]))
	paper.board_last_writer=peer
	return lines

func _board_fragment(line: Variant, run: PackedVector2Array) -> Variant:
	if line is Dictionary:return {"points":run,"color":line.color,"width":line.width}
	return run

func _sync_supply_world() -> bool:
	var dorm = game.get("dorm_interactions")
	if not is_instance_valid(dorm):return false
	var gear := {}
	var changed := _ensure_classroom_whiteboards()
	for peer in identities:
		var profile: Dictionary=dorm._profile(dorm.authenticated_identity(peer))
		var state: Dictionary=profile.get("dorm",{})
		var back := DormSupplies.Backpacks.equipped(state)
		var head: bool=state.get("worn_supplies",{}).has("head")
		if head or not back.is_empty():
			var bag: Dictionary=state.get("backpacks",{}).get(back,{})
			gear[peer]={"head":head,"back":bag.get("size",""),"back_configuration":bag.get("configuration",{})}
		var present := {}
		for id in papers.keys():
			var paper: Dictionary=papers[id]
			if paper.owner!=peer:continue
			var item := DormSupplies.paper_supply(paper)
			if item.is_empty():continue
			present[item]=true
			if not paper.get("supply_released",false) and item not in state.get("carry_items",[]):
				papers.erase(id)
				changed=true
		for id in state.get("backpacks",{}):
			var bag: Dictionary=state.backpacks[id]
			var item := "bag:"+str(id)
			if bag.location!="ground" or present.has(item):continue
			var paper_id := _give(peer,{"title":DormSupplies.Backpacks.SIZES[bag.size].name,"questions":[],"guide_pages":[]},true,false,true)
			if paper_id==0:continue
			var point: Array=bag.position
			papers[paper_id].merge({"held":false,"position":Vector3(float(point[0]),float(point[1]),float(point[2])),"supply_id":item,"supply_model":bag.size,"supply_configuration":bag.get("configuration",{}),"supply_released":true},true)
			changed=true
	if worn_gear!=gear:
		worn_gear=gear
		changed=true
	return changed
func _ensure_classroom_whiteboards() -> bool:
	if room_bridge.registry==null:return false
	var changed := false
	for room_id in room_bridge.registry.lecture_rooms()+["study","ac_lab","dc_lab"]:
		var room: Dictionary=room_bridge.registry.get_room(room_id)
		if room.is_empty():continue
		const Layout=preload("res://scripts/campus/academics/classroom_layout.gd")
		var position:=Layout.whiteboard_position(room)
		var normal:=Layout.whiteboard_normal(room)
		var existing: Dictionary={}
		for item: Dictionary in papers.values():
			if item.get("classroom_board","")==room_id:existing=item;break
		if not existing.is_empty():
			# Migrate the fixed lab anchor without replacing the shared board,
			# its dimensions, user ink, object IDs, or revision history.
			if room_id in ["ac_lab","dc_lab"] and (existing.get("position")!=position or existing.get("wall_normal")!=normal):
				existing.position=position;existing.wall_normal=normal
				existing.revision=int(existing.get("revision",0))+1
				changed=true
			continue
		papers[next_id]={
			"id":next_id,"owner":0,"owner_name":"","classroom_board":room_id,
			"project":{"title":"Classroom whiteboard","questions":[],"guide_pages":[]},
			"supply_id":"whiteboard","board_size":Layout.CLASSROOM_BOARD_SIZE,"wall_normal":normal,
			"held":false,"position":position,"lesson":false,"class_round":0,"page":0,
			"answers":{},"strokes":{},"mark":{},"revision":0
		}
		next_id+=1
		changed=true
	return changed

func _table_position(pos: Vector3, peer := 0) -> bool:
	if not pos.is_finite():return false
	if peer>0 and is_instance_valid(game.get("dorm_interactions")) and game.dorm_interactions.valid_desk_surface(peer,pos):
		return true
	if not activity.is_empty() and room_bridge.contains(str(activity.room.id),pos):
		for desk in activity.room.get("desks",[]):
			if pos.distance_to(room_bridge.point(desk))<.5:return true
	for x in [-6.5,6.5]:
		for z in [1.5,6.0]:
			if absf(pos.x-x)<1.3 and absf(pos.z-z)<.42 and absf(pos.y-.895)<.05:return true
	if game.dc_lab.bench_surface_contains(pos):return true
	if game.is_inside_tree():
		var ray := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.025,pos-Vector3.UP*.07,1)
		var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and hit.normal.y>.8 and hit.collider.get_meta("role","")=="table":return true
	for x in [-6.0,0.0,6.0]:
		if absf(pos.x-x)<2.25 and pos.z> -2.65 and pos.z< -2.38 and absf(pos.y-.785)<.05:return true
	return false
func _print_document(peer: int,action: Dictionary) -> void:
	if not PrintedDocuments.valid_metadata(action) or not game.session.roster.has(peer):return
	var pose: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
	if not PrintedDocuments.near_station(room_bridge.registry,pose):return
	if held(peer)!=0 or _holding_cable(peer) or _holding_kit(peer):
		_notice(peer,"Put down your held item before collecting a printout.");return
	var uid: String=action.uid
	var count: int=action.pages
	for paper in papers.values():
		if paper.owner==peer and paper.get("document_uid","")==uid:
			_notice(peer,"That printout is already in this session.");return
	var content: Variant=action.get("content",{})
	if not content is Dictionary:return
	if not content.is_empty():
		if not PrintedDocuments.Notes.valid(content) or content.get("document_uid")!=uid or content.get("pages")!=count:return
		for key in ["strokes","annotations"]:
			for index in content.get(key,{}):
				if int(index) not in range(count):return
	var project_data := {"title":"Printed document","topic":0,"difficulty":0,"source":"Personal printout","questions":[],"theory":"","procedure":"","data":"","seed":0,"guide_pages":[]}
	for index in range(count):project_data.guide_pages.append({"title":"Page %d"%(index+1),"text":""})
	var id := _give(peer,project_data,true,false)
	if id==0:return
	var paper: Dictionary=papers[id]
	paper.guide=true
	paper.printed=true
	paper.document_uid=uid
	paper.position=pose
	paper.strokes=content.get("strokes",{}).duplicate(true)
	paper.annotations=content.get("annotations",{}).duplicate(true)
	paper.page=clampi(int(content.get("page",0)),0,count-1)
	_notice(peer,"Collected a %d-page printout."%count)
	broadcast()

func apply(peer: int,a: Dictionary) -> void:
	var byte_limit := 2004096 if DormSupplies.is_notebook(str(a.get("op",""))) or a.get("op")=="print_document" else 64000
	if not identities.has(peer) or a.size()>(9 if str(a.get("op","")) in SHARED_EDITS else 8) or var_to_bytes(a).size()>byte_limit:return
	var now := Time.get_ticks_msec()
	var recent: Dictionary=last_requests.get(peer,{"time":now,"count":0})
	if now-int(recent.time)>1000:recent={"time":now,"count":0}
	recent.count+=1
	last_requests[peer]=recent
	if recent.count>80:return
	var op := str(a.get("op",""))
	if op in ["drop_floor_lead","pickup_floor_lead"]:
		_move_floor_lead(peer,a)
		return
	if op=="activity":
		if peer==1 and can_choose_next_activity() and int(a.get("expected_epoch",-1))==activity_epoch:
			var response := request_activity(a.get("config",{}))
			if not response.ok:_notice(peer,str(response.error))
		return
	if op=="begin_lesson":return
	if op=="abandon":
		if bool(a.get("confirmed",false)):abandon(peer)
		return
	if op=="replacement":
		if _near(peer,teacher_position):replacement(peer)
		return
	if op in ["board_mark","board_path","board_edit"]:
		_mark_whiteboard(peer,a)
		return
	if op=="print_document":
		_print_document(peer,a)
		return
	if DormSupplies.PowerBanks.valid_key(op):return
	if DormSupplies.is_supply(op) or op.begins_with("bag:"):
		const Equipment = preload("res://scripts/campus/items/equipment_configuration.gd")
		var dorm = game.get("dorm_interactions")
		var bag: Dictionary={}
		var configuration: Dictionary={}
		if is_instance_valid(dorm):
			var profile: Dictionary = dorm._profile(dorm.authenticated_identity(peer))
			if op not in profile.get("dorm",{}).get("carry_items",[]):return
			bag=profile.get("dorm",{}).get("backpacks",{}).get(op.trim_prefix("bag:"),{})
			configuration=DormSupplies.supply_configuration(profile.get("dorm",{}),op)
		for existing in papers.values():
			if existing.owner==peer and DormSupplies.paper_supply(existing)==op and not existing.get("supply_released",false):
				_notice(peer,"Your item is already in your hotbar.")
				return
		if held(peer)!=0 or _holding_cable(peer) or _holding_kit(peer):return
		if not DormSupplies.is_notebook(op):
			var product: Dictionary=DormSupplies.Backpacks.SIZES.get(bag.get("size",""),{})
			var item_id := _give(peer,{"title":product.get("name","Backpack") if op.begins_with("bag:") else DormSupplies.supply_title(op),"questions":[],"guide_pages":[]},true,false,true)
			if item_id!=0:
				papers[item_id].supply_id=op
				if not bag.is_empty():
					papers[item_id].supply_model=bag.size
					papers[item_id].supply_configuration=bag.get("configuration",{}).duplicate(true)
				papers[item_id].calculator=DormSupplies.is_calculator(op)
				if papers[item_id].calculator:papers[item_id].supply_configuration=configuration.duplicate(true)
				papers[item_id].guide=true
			broadcast()
			return
		var content=a.get("content",{})
		if not preload("res://scripts/notebook_store.gd").valid(content):return
		var note := {"title":"Notebook","topic":0,"difficulty":0,"source":"Personal working notes","questions":[],"theory":"","procedure":"","data":"","seed":0,"guide_pages":[]}
		var capacity := int(Equipment.value(Equipment.NOTEBOOK,configuration,"hardware","pages",100))
		var pages := clampi(int(content.get("pages",2)),1,capacity) if configuration.is_empty() else capacity
		for page in range(pages):note.guide_pages.append({"title":"Notes · %d"%(page+1),"text":""})
		var id := _give(peer,note,true,false,true)
		if id!=0:
			papers[id].guide=true;papers[id].notebook=true
			papers[id].notebook_configuration=configuration.duplicate(true)
			papers[id].notebook_page_limit=capacity
			papers[id].page_rulings={}
			if Equipment.notebook_is_hybrid(papers[id]):
				for key in content.get("page_rulings",{}):
					if int(key)<pages:papers[id].page_rulings[key]=content.page_rulings[key]
			var copy_uid := DormSupplies.notebook_uid(op)
			papers[id].document_uid = str(content.get("document_uid",papers[id].document_uid)) if copy_uid.is_empty() else copy_uid
			papers[id].supply_id=op
			papers[id].strokes=content.get("strokes",{}).duplicate(true);papers[id].annotations=content.get("annotations",{}).duplicate(true);papers[id].page=clampi(int(content.get("page",0)),0,pages-1)
	elif op=="guide":
		if not preload("res://scripts/campus/academics/open_lab/tutorials/formal_guide_policy.gd").allowed(mode,activity):return
		if not _near(peer,teacher_position):return
		var id := _give(peer,preload("res://scripts/equipment_guide.gd").project(),true,false)
		if id!=0:papers[id].guide=true
	elif op=="practice_lesson":
		if mode not in ["Open Lab","Freeplay","Creative Freeplay"]:return
		if not game.session.roster.has(peer) or str(identities.get(peer,""))=="":return
		var pose: Vector3=game.player.global_position if peer==multiplayer.get_unique_id() else game.session.poses.get(peer,{}).get("position",Vector3.INF)
		if not pose.is_finite():return
		if room_bridge.registry==null:return
		var room_id := str(room_bridge.registry.call("locate",pose))
		if not room_bridge.contains(room_id,pose):return
		if game.lecture_classes.classes.has(room_id):
			_notice(peer,"The instructor is teaching a class. Ask for a practice sheet after class.")
			return
		var service=preload("res://scripts/campus/academics/open_lab/practice/practice_service.gd")
		var course := service.course_for_room(room_id)
		if course.is_empty():return
		if mode=="Open Lab" and (activity.is_empty() or str(activity.get("course_id",""))!=course or str(activity.get("room",{}).get("id",""))!=room_id):return
		var week: Variant = a.get("week", 0)
		var level: Variant = a.get("difficulty", 2)
		if not week is int or not level is int:return
		var practice: Dictionary=service.issue_for_room(room_id,course_bridge,random.randi(),week,level)
		if practice.has("error"):_notice(peer,str(practice.error));return
		_give(peer,practice,true,false)
	elif op=="study_practice":
		if mode=="Class" or not game.session.roster.has(peer) or str(identities.get(peer,""))=="":return
		var pose: Variant=game.session.poses.get(peer,{}).get("position")
		if not pose is Vector3:return
		if not room_bridge.contains("library",pose) and not room_bridge.contains("study",pose):return
		var course_id := str(a.get("course_id",""))
		if course_id not in ["ELM253","ETY155","DGS266","MTH147","MTH255"]:return
		var service=preload("res://scripts/campus/academics/open_lab/practice/practice_service.gd")
		var practice: Dictionary=service.issue_for_course(course_id,course_bridge,random.randi())
		if practice.has("error"):_notice(peer,str(practice.error));return
		_give(peer,practice,true,false)
	elif op=="new":
		if mode=="Class":return
		if not _near(peer,teacher_position):return
		var topic := clampi(int(a.get("topic",0)),0,Course.TOPICS.size()-1)
		if bool(a.get("random",false)):topic=random.randi_range(0,Course.TOPICS.size()-1)
		var practice: Dictionary
		if not activity.is_empty() or a.has("course_id"):
			var selected_course := str(a.get("course_id",activity.get("course_id","ELM253")))
			var selected_kind := practice_kind(selected_course)
			var available: Array=course_bridge.weeks(selected_course,selected_kind)
			var selected_week := clampi(int(a.get("week",activity.get("week",1))),1,maxi(1,available.size()))
			if bool(a.get("random",false)):selected_week=random.randi_range(1,maxi(1,available.size()))
			practice=course_bridge.generate(selected_course,selected_week,selected_kind,clampi(int(a.get("difficulty",0)),0,4),random.randi())
		else:practice=Course.generate(topic,clampi(int(a.get("difficulty",0)),0,2),random.randi())
		if practice.is_empty() or practice.has("error"):_notice(peer,"That teaching content is unavailable.");return
		_give(peer,practice,bool(a.get("lesson",false)),false)
	else:
		var id := int(a.get("id",0))
		if not papers.has(id):return
		var paper: Dictionary=papers[id]
		if op=="open_document":
			if paper.owner!=peer and game.session.roster.has(peer) and shareable_document(paper) and _near(peer,paper.position):
				document_readers[peer]=id
				broadcast()
			return
		if op=="close_document":
			if document_readers.get(peer,0)==id:
				document_readers.erase(peer)
				broadcast()
			return
		if paper.owner!=peer and (op not in SHARED_EDITS or not shared_document_access(peer,paper)):return
		if op in SHARED_EDITS and a.has("sequence"):
			var sequence: Variant=a.sequence
			if not sequence is int or sequence<=int(document_sequences.get(peer,0)):return
			document_sequences[peer]=sequence
		var room_class: bool=not str(paper.get("room_class","")).is_empty()
		if room_class and not game.lecture_classes.paper_action_allowed(peer,paper,op):return
		var supply := DormSupplies.paper_supply(paper)
		if not supply.is_empty() and not paper.get("notebook",false) and op not in ["equip_paper","pickup","place","drop","stow","trash"]:return
		if not supply.is_empty() and not paper.get("supply_released",false):
			var dorm = game.get("dorm_interactions")
			if op in ["equip_paper","pickup"] and is_instance_valid(dorm):
				var profile: Dictionary = dorm._profile(dorm.authenticated_identity(peer))
				if supply not in profile.get("dorm",{}).get("carry_items",[]):return
		if not room_class and _class_assessment(paper) and phase=="assignment" and _assessment_remaining()<=0:
			advance(0)
			if op in ["answer","stroke","annotation","remove_annotation","undo_annotation","redo_annotation","erase_stroke","erase_area","undo_stroke","redo_stroke","erase","submit","procedure","measure"]:return
		if not paper.held and not paper.get("stowed",false) and not _near(peer,paper.position):return
		if not paper.lesson and paper.class_round==round_id and activity.get("kind","")=="lecture" and op in ["answer","stroke","annotation","remove_annotation","undo_annotation","redo_annotation","erase_stroke","erase_area","undo_stroke","redo_stroke","erase","submit"] and not _seated(peer):
			_notice(peer,"Sit at your classroom desk to complete or submit the lecture test.")
			return
		match op:
			"procedure":
				if not paper.mark.is_empty() or paper.get("grading_pending",false) or not _in_room(peer):return
				var step := str(a.get("step",""))
				if step.length()>80:return
				paper.procedure[step]={"time":Time.get_unix_time_from_system(),"student_reported":true}
			"stow":
				if not paper.held:return
				paper.held=false;paper.stowed=true
			"equip_paper","pickup":
				if held(peer)!=0 or _holding_cable(peer) or _holding_kit(peer):
					_notice(peer,"Put down the item you are holding first.")
					return
				if not supply.is_empty() and paper.get("supply_released",false):
					var configuration: Dictionary=paper.get("notebook_configuration",paper.get("supply_configuration",{}))
					var reclaimed: Dictionary=game.dorm_interactions.move_world_backpack(peer,supply.trim_prefix("bag:"),true) if supply.begins_with("bag:") else game.dorm_interactions.move_world_supply(peer,supply,true,configuration)
					if not reclaimed.ok:_notice(peer,str(reclaimed.error));return
					paper.supply_released=false
					paper.erase("wall_normal")
				if op=="pickup" and paper.has("lost_token"):
					game.discarded_items.forget_ground(peer,str(paper.lost_token))
					paper.erase("lost_token")
				paper.held=true;paper.stowed=false
			"place","drop":
				var pos=a.get("position")
				var lost_parcel: Dictionary={}
				var lost_label := "Worksheet"
				if not paper.held or not pos is Vector3 or not pos.is_finite() or (not _near(peer,pos) and not is_throw_landing(peer,pos)):return
				if op=="drop":
					pos=ground_drop_position(pos,peer)
					if pos==null:return
					if supply.is_empty() and not _class_assessment(paper):
						var saved_paper: Dictionary=paper.duplicate(true);saved_paper.erase("lost_token")
						lost_parcel={"item":{"kind":"paper","id":id},"paper":saved_paper}
					elif DormSupplies.is_supply(supply):
						var dorm=game.dorm_interactions
						var identity: String=dorm.authenticated_identity(peer)
						var deployment: Dictionary=dorm._ledger().account(peer).get("deployment",{}) if game.session.online else {}
						var result: Dictionary=preload("res://scripts/ui/personal_inventory/discard_transfer.gd").take(dorm._profile(identity),{"location":"hotbar","item":{"kind":"supply","id":supply}},deployment)
						if result.get("ok",false):lost_parcel=result.parcel;lost_label=DormSupplies.supply_title(supply)
				elif supply=="whiteboard":
					var normal: Variant=a.get("normal")
					if not normal is Vector3 or not normal.is_finite() or absf(normal.y)>.15 or not is_equal_approx(normal.length(),1.0):return
					var wall_query := PhysicsRayQueryParameters3D.create(pos+normal*.16,pos-normal*.15,1)
					var wall_hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(wall_query)
					if wall_hit.is_empty() or wall_hit.normal.dot(normal)<.95:return
					pos=wall_hit.position+normal*.035
				elif supply.begins_with("bag:"):
					var floor_query := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.10,pos-Vector3.UP*.15,1)
					var floor_hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(floor_query)
					if floor_hit.is_empty() or floor_hit.normal.y<.75:return
					pos=floor_hit.position+Vector3.UP*.005
				elif not _table_position(pos,peer):return
				for other in papers.values():
					if not other.held and other.id!=id and other.position.distance_to(pos)<.30:
						_notice(peer,"Choose a clear spot to put the item down.")
						return
				if not supply.is_empty():
					var placed: Dictionary=game.dorm_interactions.move_world_backpack(peer,supply.trim_prefix("bag:"),false,pos) if supply.begins_with("bag:") else game.dorm_interactions.move_world_supply(peer,supply,false)
					if not placed.ok:_notice(peer,str(placed.error));return
					paper.supply_released=true
					if supply=="whiteboard" and op=="place":paper.wall_normal=a.normal
				paper.position=pos
				paper.held=false
				if op=="drop" and not lost_parcel.is_empty():paper.lost_token=game.discarded_items.track_ground(peer,lost_parcel,lost_label)
			"page":paper.page=clampi(int(a.get("page",0)),0,page_count(paper)-1)
			"notebook_page":
				if not paper.get("notebook",false) or page_count(paper)>=int(paper.get("notebook_page_limit",100)):return
				var count := page_count(paper)
				paper.project.guide_pages.append({"title":"Notes · %d"%(count+1),"text":""})
				paper.page=count
			"notebook_ruling":
				const NotebookEquipment = preload("res://scripts/campus/items/equipment_configuration.gd")
				if not NotebookEquipment.notebook_is_hybrid(paper) or not paper.mark.is_empty() or paper.get("grading_pending",false):return
				var target: Variant=a.get("page")
				var ruling: Variant=a.get("ruling")
				if not target is int or target<0 or target>=page_count(paper):return
				if not ruling is String or ruling not in NotebookEquipment.NOTEBOOK_PAGE_TYPES:return
				if NotebookEquipment.notebook_page_ruling(paper,target)==ruling:return
				var rulings: Dictionary=paper.get_or_add("page_rulings",{})
				if ruling==NotebookEquipment.HYBRID_DEFAULT_RULING:rulings.erase(str(target))
				else:rulings[str(target)]=ruling
			"answer":
				if not paper.mark.is_empty() or paper.get("grading_pending",false):return
				var key := str(a.get("key",""))
				if not key.is_valid_int() or int(key)<0 or int(key)>=paper.project.questions.size():return
				if paper.project.get("course_id", "") in ["MTH147", "MTH255"]:
					var question: Dictionary=paper.project.questions[int(key)]
					var decoded: Dictionary=preload("res://scripts/math_ui/answer_codec.gd").decode(str(a.get("value", "")),str(question.get("id", "")))
					if not decoded.ok:return
					if not paper.get("math_policy",{}).get("formula_allowed",false) and str(decoded.state.get("reference_section", ""))!="":return
					paper.answers[key]=decoded.answer
					if not paper.has("math_ui"):paper.math_ui={}
					paper.math_ui[key]=decoded.state
				else:
					var question: Dictionary=paper.project.questions[int(key)]
					paper.answers[key]=str(a.get("value","")).left(2000 if question.get("answer_type","")=="explanation" else 160)
			"stroke":
				if not can_mark_paper(paper):return
				var points=a.get("points",[])
				if not points is Array or points.is_empty() or points.size()>1024:return
				for point in points:
					if not point is Vector2 or not point.is_finite() or point.x<0 or point.y<0 or point.x>1 or point.y>1:return
				var key := str(clampi(int(a.get("page",0)),0,page_count(paper)-1))
				if not paper.strokes.has(key):paper.strokes[key]=[]
				var color := str(a.get("color","263743"))
				if not Color.html_is_valid(color):return
				var width := float(a.get("width",2.0))
				if not is_finite(width):return
				var raw_hardness = a.get("hardness",1.0);var raw_opacity = a.get("opacity",1.0)
				if not (raw_hardness is int or raw_hardness is float) or not (raw_opacity is int or raw_opacity is float):return
				var hardness := float(raw_hardness);var opacity := float(raw_opacity)
				if not is_finite(hardness) or not is_finite(opacity):return
				if var_to_bytes(paper.strokes[key]).size() < 480000:
					var stroke := {"points":points,"color":color,"width":clampf(width,1.,32.),"hardness":clampf(hardness,0.,1.),"opacity":clampf(opacity,.05,1.)}
					_remember_paper_edit(paper, "stroke", {"page":key, "index":paper.strokes[key].size(), "stroke":stroke, "added":true})
					paper.strokes[key].append(stroke)
			"annotation":
				if not can_mark_paper(paper):return
				var item=a.get("item",{})
				if not item is Dictionary or item.size()>17:return
				var pos=item.get("position")
				if not preload("res://scripts/notebook_store.gd").valid_annotation_position(pos):return
				if str(item.get("id","")).length()>40 or str(item.get("id",""))=="":return
				if item.get("kind") not in ["text","equation"] or item.get("font") not in ["Sans","Serif","Mono"]:return
				if not Color.html_is_valid(str(item.get("color",""))):return
				var angle: Variant=item.get("angle",0.0)
				var font_size: Variant=item.get("font_size",24)
				if not (angle is int or angle is float) or not (font_size is int or font_size is float):
					return
				if not is_finite(float(angle)) or not is_finite(float(font_size)):
					return
				var alignment := str(item.get("align","left"))
				if alignment not in ["left","center","right"]:return
				var opacity := float(item.get("opacity",1.0));var box_width := float(item.get("box_width",280.0))
				var box_height := float(item.get("box_height",0.0))
				if not is_finite(opacity) or not is_finite(box_width) or not is_finite(box_height):return
				var clean := {"id":str(item.id),"kind":item.kind,"text":str(item.get("text","")).left(256),"position":pos,"font":item.font,"font_size":int(clampf(float(font_size),10,96)),"angle":clampf(float(angle),-PI,PI),"color":item.color,"bold":bool(item.get("bold",false)),"italic":bool(item.get("italic",false)),"align":alignment,"opacity":clampf(opacity,0.05,1.0),"box_width":clampf(box_width,40.0,720.0),"baked":bool(item.get("baked",false))}
				if item.has("box_height"):clean.box_height=clampf(box_height,0.0,720.0)
				if not paper.has("annotations"):paper.annotations={}
				var key := str(clampi(int(a.get("page",0)),0,page_count(paper)-1))
				if not paper.annotations.has(key):paper.annotations[key]=[]
				var found := false
				for i in paper.annotations[key].size():
					if paper.annotations[key][i].id==clean.id:
						if paper.annotations[key][i].baked:return
						_remember_paper_edit(paper, "annotation", {"page":key,"id":clean.id,"before":paper.annotations[key][i].duplicate(true),"after":clean})
						paper.annotations[key][i]=clean;found=true;break
				if not found and paper.annotations[key].size()<40:
					_remember_paper_edit(paper, "annotation", {"page":key,"id":clean.id,"before":{},"after":clean})
					paper.annotations[key].append(clean)
			"remove_annotation":
				if not can_mark_paper(paper):return
				var key := str(clampi(int(a.get("page",0)),0,page_count(paper)-1))
				if paper.get("annotations",{}).has(key):
					for existing in paper.annotations[key]:
						if existing.id==str(a.get("object","")):
							if existing.get("baked",false):return
							_remember_paper_edit(paper, "annotation", {"page":key,"id":existing.id,"before":existing.duplicate(true),"after":{}})
							break
					paper.annotations[key]=paper.annotations[key].filter(func(item):return item.id!=str(a.get("object","")))
			"undo_annotation", "redo_annotation":
				if not can_mark_paper(paper):return
				var redo := op == "redo_annotation"
				var entry := _move_paper_edit(paper, "annotation", str(clampi(int(a.get("page",0)),0,page_count(paper)-1)), redo)
				if entry.is_empty():return
				var key := str(entry.page)
				if not paper.annotations.has(key):paper.annotations[key]=[]
				paper.annotations[key]=paper.annotations[key].filter(func(item):return item.id!=entry.id)
				var value: Dictionary = entry.get("after" if redo else "before", {})
				if not value.is_empty():paper.annotations[key].append(value)
			"erase_area":
				if not can_mark_paper(paper):return
				var center: Variant=a.get("point")
				var radius: Variant=a.get("radius")
				if not center is Vector2 or not center.is_finite() or center!=center.clamp(Vector2.ZERO,Vector2.ONE):return
				if not radius is Vector2 or not radius.is_finite() or minf(radius.x,radius.y)<=0 or maxf(radius.x,radius.y)>.25:return
				var key := str(clampi(int(a.get("page",0)),0,page_count(paper)-1))
				var previous: Array=paper.strokes.get(key,[])
				var from: Variant=a.get("from",center)
				if not _valid_board_point(from):return
				var next := preload("res://scripts/paper_ink.gd").erase_area(previous,center,radius,from)
				if next==previous:return
				if var_to_bytes(next).size()>640000:
					_notice(peer,"This edit would exceed the page ink limit. Erase a larger section.")
					broadcast()
					return
				_remember_paper_edit(paper,"stroke",{"page":key,"before":previous.duplicate(true),"after":next.duplicate(true)})
				paper.strokes[key]=next
			"erase_stroke":
				if not can_mark_paper(paper):return
				var key := str(clampi(int(a.get("page",0)),0,page_count(paper)-1));var index := int(a.get("index",-1))
				if paper.strokes.has(key) and index>=0 and index<paper.strokes[key].size():
					_remember_paper_edit(paper, "stroke", {"page":key,"index":index,"stroke":paper.strokes[key][index],"added":false})
					paper.strokes[key].remove_at(index)
			"undo_stroke", "redo_stroke":
				if not can_mark_paper(paper):return
				var redo := op == "redo_stroke"
				var entry := _move_paper_edit(paper, "stroke", str(clampi(int(a.get("page",0)),0,page_count(paper)-1)), redo)
				if entry.is_empty():return
				var page: Array = paper.strokes.get_or_add(entry.page, [])
				if entry.has("before"):
					paper.strokes[entry.page]=entry["after" if redo else "before"].duplicate(true)
				elif entry.added == redo:
					page.insert(clampi(entry.index, 0, page.size()), entry.stroke)
				elif entry.index in range(page.size()):
					page.remove_at(entry.index)
			"lesson_check":
				if not paper.lesson or paper.get("guide",false):return
				paper.mark=course_bridge.grade(paper.project,paper.answers)
				paper.mark.reason="Practice feedback — excluded from your average."
				_lesson_reward(paper)
			"lesson_retry":
				if paper.lesson:paper.mark={}
			"erase":
				if paper.mark.is_empty() and not paper.get("grading_pending",false):
					var key := str(clampi(int(a.get("page",0)),0,page_count(paper)-1))
					paper.strokes.erase(key)
					paper.get("edit_history", {}).erase("stroke:" + key)
			"trash":
				if not paper.held or not supply.is_empty() or paper.get("notebook",false) or paper.get("calculator",false):return
				if paper.get("grading_pending",false):
					_notice(peer,"Your submitted sheet is awaiting grading; keep it until feedback is returned.")
					return
				if not _trash_near(peer):
					_notice(peer,"Move closer to the paper recycling bin.")
					return
				if _official(paper) and paper.mark.is_empty():
					if not bool(a.get("confirmed",false)):_notice(peer,"Confirm disposal: this active marked assessment will receive 0%.");return
					_mark(paper,false,"Confirmed disposal of active marked assessment.")
				if paper.class_round==round_id and class_students.has(paper.identity):class_students[paper.identity].saved=paper.duplicate(true)
				papers.erase(id)
				_notice(peer,"Sheet recycled." if paper.class_round==0 else "Sheet recycled. Your Class deadline still applies; ask the teacher for a replacement.")
			"measure":
				if (not room_class and not _in_room(peer)) or not paper.mark.is_empty() or paper.get("grading_pending",false):return
				var bench := int(paper.get("room_bench",-1)) if room_class else int(allocation.get(str(paper.identity),{}).get("bench",-1))
				if equipment_adapter!=null and equipment_adapter.has_method("record_measurement"):
					var recorded: bool=equipment_adapter.call("record_measurement",peer,bench,paper.project)
					if str(paper.project.get("lab_validation","")).begins_with("digital_"):
						_notice(peer,"Equipment observation recorded." if recorded else "Check your assigned bench, power, connections and instrument capture.")
					else:_notice(peer,"Instrument observation recorded." if recorded else "Check the assigned bench, circuit, meter mode, range and lead connections.")
			"submit":
				if paper.get("guide",false):return
				if not room_class and activity.get("kind","")!="lecture" and (not paper.held or not _near(peer,teacher_position)):return
				if paper.lesson:
					paper.mark=course_bridge.grade(paper.project,paper.answers)
					paper.mark.reason="Practice feedback — excluded from your average."
					_lesson_reward(paper)
					_notice(peer,"Practice checked. Your average is unchanged.")
				else:
					_mark(paper,false)
					if room_class and not paper.mark.is_empty():game.lecture_classes.paper_submitted(paper)
		paper.revision+=1
	broadcast()


func _practice_desk(peer: int, project_data: Dictionary) -> Vector3:
	if project_data.get("course_id") == "ETY155":
		return Vector3(-6.0 + 6.0 * posmod(peer, 3), .895, 21.55)
	return _desk(peer)

func _remember_paper_edit(paper: Dictionary, kind: String, change: Dictionary) -> void:
	var all: Dictionary = paper.get_or_add("edit_history", {})
	var history: Dictionary = all.get_or_add(kind + ":" + str(change.page), {"past": [], "future": []})
	history.past.append(change)
	history.future.clear()
	if history.past.size() > 24:history.past.pop_front()

func _move_paper_edit(paper: Dictionary, kind: String, page: String, redo: bool) -> Dictionary:
	var history: Dictionary = paper.get("edit_history", {}).get(kind + ":" + page, {})
	if history.is_empty():return {}
	var source: Array = history.future if redo else history.past
	var target: Array = history.past if redo else history.future
	if source.is_empty():return {}
	var entry: Dictionary = source.pop_back()
	target.append(entry)
	return entry

func replacement(peer: int) -> void:
	var token: String=identities.get(peer,"")
	if mode=="Class" and phase=="assignment" and class_students.has(token) and not class_students[token].done:
		for paper in papers.values():
			if paper.identity==token and paper.class_round==round_id:return
		_give(peer,project,false,true)
		broadcast()
func _mark(paper: Dictionary,expired: bool,zero_reason: String="") -> void:
	if not paper.mark.is_empty():return
	if paper.get("grading_pending",false):return
	var explanation:=PendingAssessment.explanation_payload(paper.project.get("questions",[]),paper.answers)
	if not explanation.is_empty() and zero_reason.is_empty():
		_queue_explanation_grading(paper,explanation,expired)
		return
	var result := _objective_grade(paper.project,paper.answers) if not explanation.is_empty() else course_bridge.grade(paper.project,paper.answers)
	if result.has("error"):_notice(int(paper.get("owner",1)),str(result.error));return
	if not explanation.is_empty():
		for item in explanation.items:
			var feedback: Dictionary=result.feedback[int(item.index)]
			feedback.correct=false
			feedback.expected=" ".join(item.rubric)
			feedback.reason="The assessment was not completed."
			feedback.explanation=feedback.reason
	if _class_assessment(paper) and paper.project.get("kind","lab")=="lab" and not paper.project.get("practical",{}).is_empty():
		var practical := _practical_mark(paper)
		result.written_score=result.score
		result.practical=practical
		result.score=float(result.score)*.5+float(practical.get("score",0))*.5
	if expired:result.reason="Deadline reached; completed answers marked, unanswered parts receive no credit."
	if zero_reason!="":
		result.score=0.0
		result.reason=zero_reason
	paper.mark=result
	paper.revision+=1
	if _class_assessment(paper) and _replay_paper(paper):
		result.reason = "Replay feedback. Your original grade is preserved."
		if zero_reason.is_empty() and (not expired or not paper.answers.is_empty()):_remember_human_assessment(paper)
		_finish_class_paper(paper)
		if int(paper.owner) > 0:
			_notice(int(paper.owner), "Replay feedback: %.1f%%. Your original grade is preserved." % result.score)
		return
	if not _official(paper):return
	var token: String=paper.identity
	var grade_id := GradePolicy.attempt_id(str(paper.get("assessment_id",assessment_id)),token)
	if archive.get(token,{}).has(grade_id) and not archive[token][grade_id].has("pending_assessment_version"):
		_finish_class_paper(paper)
		return
	var record := {"id":grade_id,"profile":token,"title":paper.project.title,"score":result.score,"difficulty":paper.project.get("difficulty",0),"lesson":false,"course_id":paper.project.get("course_id","ELM253"),"kind":paper.project.get("kind","lab"),"week":paper.project.get("week",1),"assessment_id":paper.get("assessment_id",assessment_id),"time":Time.get_datetime_string_from_system(),"reason":result.get("reason","Submitted")}
	record.merge(CourseProgression.record_fields(paper.project),true)
	record.merge(RecordMetadata.from_project(paper.project),true)
	if not archive.has(token):archive[token]={}
	if PendingAssessment.settle(archive,record,_persist_archive)!=OK:
		paper.mark={}
		return
	if zero_reason.is_empty() and (not expired or not paper.answers.is_empty()):_remember_human_assessment(paper)
	var owner := int(paper.owner)
	if owner==1:_receive_grade(record)
	elif game.session.online and game.session.roster.has(owner):_receive_grade.rpc_id(owner,_public_grade_record(record))
	_finish_class_paper(paper)
	_notice(owner,"Marked: %.1f%%. Your sheet has been returned."%result.score)

func _objective_grade(assignment: Dictionary,answers: Dictionary) -> Dictionary:
	var objective:=assignment.duplicate(true)
	for question in objective.get("questions",[]):
		if question.get("answer_type","")=="explanation":
			question.answer_type="course_term"
			question.answer="\u0001ungradable explanation\u0001"
			question.options=[]
			question.unit=""
			question.explanation="Awaiting rubric grading."
	return course_bridge.grade(objective,answers)

func _queue_explanation_grading(paper: Dictionary,payload: Dictionary,expired: bool) -> void:
	var token:=str(paper.get("identity",""))
	var attempt:=GradePolicy.attempt_id(str(paper.get("assessment_id",assessment_id)),token)
	var objective:=_objective_grade(paper.project,paper.answers)
	if objective.has("error"):
		_notice(int(paper.get("owner",1)),str(objective.error))
		return
	var submission:={"version":1,"payload":payload,"objective":objective,"expired":expired}
	if not _official(paper):
		explanation_practice_queue.append({"paper":paper,"work":submission,"retry_key":"practice:"+str(paper.get("document_uid",paper.get("id",attempt)))})
		explanation_retry_at=0
		paper.grading_pending=true
		paper.revision+=1
		_finish_class_paper(paper)
		if not str(paper.get("room_class","")).is_empty() and is_instance_valid(game.get("lecture_classes")):
			game.lecture_classes.paper_submitted(paper)
		_notice(int(paper.get("owner",1)),"Your replay is awaiting feedback; your original grade is unchanged.")
		broadcast()
		return
	if PendingAssessment.save_submission(archive,token,attempt,submission,_persist_archive)!=OK:
		_notice(int(paper.get("owner",1)),"Could not save your submission. Please submit again.")
		return
	explanation_retry_at=0
	paper.grading_pending=true
	paper.revision+=1
	_finish_class_paper(paper)
	if not str(paper.get("room_class","")).is_empty() and is_instance_valid(game.get("lecture_classes")):
		game.lecture_classes.paper_submitted(paper)
	_notice(int(paper.get("owner",1)),"Your answers are saved and awaiting grading.")
	broadcast()

func _retry_explanation_grading() -> void:
	var now:=Time.get_ticks_msec()
	if explanation_grading_busy or now<explanation_retry_at:return
	# Avoid copying the durable submission archive on every rendered frame.
	explanation_retry_at=now+500
	var pending:=PendingAssessment.submitted(archive)
	var client: Node=game.get("host_openai")
	if is_instance_valid(client) and client.has_method("_connection_signature"):
		var signature:=str(client._connection_signature())
		if signature!=explanation_connection_signature:
			explanation_connection_signature=signature
			_clear_grading_retry_pauses()
	var can_request: bool=is_instance_valid(client) and client.ready_for_class() and not client.busy and not _student_question_waiting()
	for offset in pending.size():
		var entry: Dictionary=pending[posmod(explanation_retry_cursor+offset,pending.size())]
		var retry_key:=str(entry.profile)+":"+str(entry.id)
		if explanation_retry_jobs.get(retry_key,{}).get("paused",false) or now<int(explanation_retry_jobs.get(retry_key,{}).get("next",0)):continue
		var work: Dictionary=entry.work
		if work.get("version")!=1 or not work.get("payload") is Dictionary or not work.get("objective") is Dictionary:
			_schedule_explanation_retry(retry_key,0,_authored_grading(work))
			continue
		var blank:=ExplanationGrading.blank_answers(work.payload)
		if not blank.is_empty():
			if _complete_explanation_grade(entry,blank):explanation_retry_jobs.erase(retry_key)
			else:_schedule_explanation_retry(retry_key,0,_authored_grading(work))
			explanation_retry_cursor+=offset+1
			return
		if not can_request:continue
		explanation_retry_cursor+=offset+1
		explanation_grading_busy=true
		_request_explanation_grade(client,entry,retry_key)
		return
	for entry in explanation_practice_queue:
		var retry_key:=str(entry.get("retry_key",""))
		if explanation_retry_jobs.get(retry_key,{}).get("paused",false) or now<int(explanation_retry_jobs.get(retry_key,{}).get("next",0)):continue
		var work: Dictionary=entry.get("work",{})
		var blank:=ExplanationGrading.blank_answers(work.get("payload",{}))
		if not blank.is_empty():
			if _complete_practice_explanation_grade(entry,blank):explanation_retry_jobs.erase(retry_key)
			else:_schedule_explanation_retry(retry_key,0,_authored_grading(work))
			return
		if not can_request:continue
		explanation_grading_busy=true
		_request_practice_explanation_grade(client,entry,retry_key)
		return

func _student_question_waiting() -> bool:
	var faculty: Node=game.get("faculty")
	if not is_instance_valid(faculty):return false
	var queue: Variant=faculty.get("questions")
	var active: Variant=faculty.get("ai_busy")
	return (queue is Array and not queue.is_empty()) or (active is Dictionary and not active.is_empty())

static func _authored_grading(work: Dictionary) -> bool:
	return work.get("objective") is Dictionary and work.objective.get("engine","")=="lecture.authored.v2"

func grading_retry_available() -> bool:
	return explanation_retry_jobs.values().any(func(job):return job.get("paused",false))

func _clear_grading_retry_pauses() -> void:
	explanation_retry_jobs.clear()
	for paper: Dictionary in papers.values():paper.erase("grading_retry_paused")

func retry_pending_grading() -> bool:
	# This is a local host control, deliberately not a guest-callable RPC.
	if not multiplayer.is_server():return false
	_clear_grading_retry_pauses()
	explanation_retry_at=0
	broadcast()
	return true

func _schedule_explanation_retry(key: String,server_delay_ms: int=0,authored: bool=false) -> void:
	var previous: Dictionary=explanation_retry_jobs.get(key,{})
	var failures:=mini(8,int(previous.get("failures",0))+1)
	var delay:=mini(300000,maxi(clampi(server_delay_ms,0,300000),2500*(1 << (failures-1))))
	var paused:=authored and failures>=AUTHORED_GRADING_ATTEMPTS
	explanation_retry_jobs[key]={"failures":failures,"next":Time.get_ticks_msec()+delay,"paused":paused}
	if paused and not previous.get("paused",false):
		for paper: Dictionary in papers.values():
			var attempt:=str(paper.get("identity",""))+":"+GradePolicy.attempt_id(str(paper.get("assessment_id","")),str(paper.get("identity","")))
			var practice:="practice:"+str(paper.get("document_uid",paper.get("id","")))
			if key in [attempt,practice] and paper.get("grading_pending",false):
				paper.grading_retry_paused=true;paper.revision+=1
		_notice(1,"Assessment marking paused after three failed attempts. Submitted work is saved; use Retry grading on the paper or instructor panel.")
		broadcast()

func _respond_explanation_grade(client: Node,work: Dictionary,guard: Callable) -> Dictionary:
	if _authored_grading(work) and client.has_method("respond_lecture_content"):
		return await client.respond_lecture_content(ExplanationGrading.prompt(work.payload),45.,4000,"assessment_grade",guard)
	return await client.respond_class_plan(ExplanationGrading.prompt(work.payload),45.0)

func _request_practice_explanation_grade(client: Node,entry: Dictionary,retry_key: String) -> void:
	var work: Dictionary=entry.work
	var guard:=func():return is_inside_tree() and multiplayer.is_server() and entry in explanation_practice_queue
	var response: Dictionary=await _respond_explanation_grade(client,work,guard)
	explanation_grading_busy=false
	if not is_inside_tree() or not multiplayer.is_server() or entry not in explanation_practice_queue:return
	var judgments:=ExplanationGrading.parse(str(response.get("text","")),work.payload) if response.get("ok",false) else {}
	if judgments.is_empty():_schedule_explanation_retry(retry_key,int(response.get("retry_after_ms",0)),_authored_grading(work));return
	if _complete_practice_explanation_grade(entry,judgments):explanation_retry_jobs.erase(retry_key)
	else:_schedule_explanation_retry(retry_key,0,_authored_grading(work))

func _complete_practice_explanation_grade(entry: Dictionary,judgments: Dictionary) -> bool:
	if entry not in explanation_practice_queue:return false
	var work: Dictionary=entry.work
	var result:=ExplanationGrading.combine(work.objective,work.payload,judgments)
	if result.is_empty():return false
	var paper: Dictionary=entry.paper
	if not paper.get("grading_pending",false):return false
	explanation_practice_queue.erase(entry)
	result.reason="Replay feedback. Your original grade is preserved."
	paper.mark=result
	paper.erase("grading_pending")
	paper.erase("grading_retry_paused")
	paper.revision+=1
	_remember_human_assessment(paper)
	_notice(int(paper.get("owner",1)),"Replay feedback: %.1f%%. Your original grade is preserved."%result.score)
	broadcast()
	return true

func _request_explanation_grade(client: Node,entry: Dictionary,retry_key: String) -> void:
	var work: Dictionary=entry.work
	var guard:=func():return is_inside_tree() and multiplayer.is_server() and archive.get(entry.profile,{}).get(entry.id,{}).get("submitted_work",{})==work
	var response: Dictionary=await _respond_explanation_grade(client,work,guard)
	explanation_grading_busy=false
	if not is_inside_tree() or not multiplayer.is_server():return
	var existing: Dictionary=archive.get(entry.profile,{}).get(entry.id,{})
	if existing.get("submitted_work",{})!=work:return
	var judgments:=ExplanationGrading.parse(str(response.get("text","")),work.payload) if response.get("ok",false) else {}
	if judgments.is_empty():_schedule_explanation_retry(retry_key,int(response.get("retry_after_ms",0)),_authored_grading(work));return
	if _complete_explanation_grade(entry,judgments):explanation_retry_jobs.erase(retry_key)
	else:_schedule_explanation_retry(retry_key,0,_authored_grading(work))

func _complete_explanation_grade(entry: Dictionary,judgments: Dictionary) -> bool:
	var work: Dictionary=entry.work
	var existing: Dictionary=archive.get(entry.profile,{}).get(entry.id,{})
	if existing.get("submitted_work",{})!=work:return false
	var result:=ExplanationGrading.combine(work.objective,work.payload,judgments)
	if result.is_empty():return false
	if work.get("expired",false):result.reason="Deadline reached; completed answers marked, unanswered parts receive no credit."
	var record:=existing.duplicate(true)
	record.erase("submitted_work")
	record.score=result.score
	record.reason=result.get("reason","Submitted")
	record.written_result=result
	if PendingAssessment.settle(archive,record,_persist_archive)!=OK:return false
	for paper in papers.values():
		if str(paper.get("identity",""))==str(entry.profile) and GradePolicy.attempt_id(str(paper.get("assessment_id","")),str(entry.profile))==str(entry.id):
			paper.mark=result.duplicate(true)
			paper.erase("grading_pending")
			paper.erase("grading_retry_paused")
			paper.revision+=1
			_remember_human_assessment(paper)
	for peer in identities:
		if identities[peer]!=entry.profile:continue
		if int(peer)==1:_receive_grade(record)
		elif game.session.online and game.session.roster.has(peer):_receive_grade.rpc_id(int(peer),_public_grade_record(record))
		_notice(int(peer),"Marked: %.1f%%. Your sheet has been returned."%result.score)
	broadcast()
	return true

func _remember_human_assessment(paper: Dictionary) -> void:
	# Marking remains authoritative. This callback only projects an outcome once
	# it has settled (or a replay has been checked), without copying its contents.
	if not multiplayer.is_server() or not is_instance_valid(game):return
	var faculty: Node=game.get("faculty")
	if not is_instance_valid(faculty) or not faculty.has_method("record_human_academic_outcome"):return
	var id:=str(paper.get("assessment_id",""))
	var identity:=str(paper.get("identity",""))
	if id.is_empty() or identity.is_empty():return
	var observed: Dictionary={}
	var rooms: Node=game.get("lecture_classes")
	if is_instance_valid(rooms):
		for candidate in rooms.classes.values():
			if str(candidate.get("id",""))==id and candidate.get("students",{}).has(identity):
				observed=candidate
				break
	if observed.is_empty() and id==assessment_id and class_students.has(identity):
		observed={"id":id,"teacher":activity.get("teacher",""),"course":activity.get("course_id",""),"week":activity.get("week",0),"students":class_students}
	if observed.is_empty() or str(observed.get("course",""))!=str(paper.project.get("course_id","")):return
	if int(observed.get("week",0))!=int(paper.project.get("week",0)):return
	var score: Variant=paper.get("mark",{}).get("score")
	if not (score is int or score is float) or not is_finite(float(score)):return
	faculty.record_human_academic_outcome(observed,identity,"assessment",float(score)>=60.,"assessment_submission")

func _finish_class_paper(paper: Dictionary) -> void:
	var token: String = paper.identity
	if paper.class_round == round_id and class_students.has(token):
		class_students[token].done = true
		class_students[token].saved = paper.duplicate(true)

@rpc("authority","call_remote","reliable",4)
func _receive_grade(record: Dictionary) -> void:
	if record.get("profile", "") != local_identity or gradebook.has(str(record.id)):
		return
	var curriculum_id := str(record.get("gradebook_assessment_id", ""))
	if not curriculum_id.is_empty() and RecordMetadata.is_official_result(record):
		for prior in gradebook.values():
			if not prior is Dictionary or not RecordMetadata.is_official_result(prior):continue
			if str(prior.get("profile",""))!=local_identity or str(prior.get("course_id",""))!=str(record.course_id) or str(prior.get("kind",""))!=str(record.kind):continue
			var prior_curriculum:=str(prior.get("gradebook_assessment_id","%s:%d"%[str(prior.get("kind","lecture")),int(prior.get("week",0))]))
			if prior_curriculum==curriculum_id and int(prior.get("course_attempt",1))==int(record.get("course_attempt",1)):return
	game.sfx.play("mark")
	gradebook[str(record.id)]=record
	_apply_reward(record)
	_save("user://student_grades.json",gradebook)
	academic_records_changed.emit()
	updated.emit()
func course_summary(course_id: String,profile: String="") -> Dictionary:
	return CourseProgression.summary(gradebook,local_identity if profile=="" else profile,course_id,course_bridge)
func menu_catalog(attendance_events: Dictionary={}) -> Dictionary:
	var events := Attendance.private_for_profile(local_attendance,local_identity) if attendance_events.is_empty() else attendance_events
	return CourseProgression.menu_catalog(gradebook,local_identity,course_bridge,events)

func _record_attendance(peer: int) -> void:
	if not multiplayer.is_server() or mode!="Class" or activity.is_empty():return
	var token := str(identities.get(peer,""))
	record_room_attendance(peer,assessment_id,activity,bool(class_start.arrivals.get(token,false)))

func record_room_attendance(peer: int,id: String,assignment: Dictionary,late := false) -> void:
	var token := str(identities.get(peer,""))
	var result := Attendance.record_authoritative(attendance_archive,true,id,token,str(assignment.get("course_id","")),str(assignment.get("kind","")),int(assignment.get("week",0)),Time.get_datetime_string_from_system(),course_ids())
	if not result.get("ok",false):return
	if result.get("created",false):
		result.event["late"]=late
		attendance_archive[result.id]=result.event.duplicate(true)
		_save("user://teacher_attendance.json",attendance_archive)
	if peer==1:_receive_attendance(result.event)
	elif game.session.peer_connected_now(peer):_receive_attendance.rpc_id(peer,result.event)

@rpc("authority","call_remote","reliable",4)
func _receive_attendance(event: Dictionary) -> void:
	if str(event.get("profile",""))!=local_identity or not event.get("id") is String:return
	var id: String=event.id
	if local_attendance.has(id):return
	local_attendance[id]=event.duplicate(true)
	_save("user://student_attendance.json",local_attendance)
	academic_records_changed.emit()
	updated.emit()

func pending_gradebook_records() -> Dictionary:
	var pending := {}
	if mode != "Class" or phase != "assignment" or suspended:
		return pending
	var grade_id := GradePolicy.attempt_id(assessment_id, local_identity)
	if gradebook.has(grade_id):
		return pending
	var archived: Dictionary = archive.get(local_identity, {}).get(grade_id, {})
	if archived.has("pending_assessment_version"):
		pending[grade_id] = archived
		return pending
	for paper in papers.values():
		if paper.owner != multiplayer.get_unique_id() or not _official(paper) or paper.assessment_id != assessment_id or not paper.mark.is_empty():
			continue
		var assignment: Dictionary = paper.project
		var row := {"pending_assessment_version": PendingAssessment.VERSION, "profile": local_identity,
			"course_id": paper.course_id, "kind": paper.kind, "week": assignment.get("week", 1)}
		row.merge(RecordMetadata.from_project(assignment))
		pending[grade_id] = row
		break
	return pending
func course_ids() -> Array[String]:
	var ids: Array[String]=[]
	for course in course_bridge.catalog():
		var id := str(course.get("id",course.get("course_id","")))
		if id!="" and id not in ids:ids.append(id)
	return ids
func practice_kind(course: String) -> String:
	var preferred := str(activity.get("kind","lab"))
	if not course_bridge.weeks(course,preferred).is_empty():return preferred
	return "lecture" if not course_bridge.weeks(course,"lecture").is_empty() else preferred
func average() -> String:
	var parts: Array[String]=[]
	for id in course_ids():
		var value := course_summary(id)
		if value.final_mark!=null:parts.append("%s %.1f%% • %s"%[id,float(value.final_mark),"PASS" if value.passed else "FAIL"])
	return "No marked work yet" if parts.is_empty() else " | ".join(parts)
func _save(path: String,data: Dictionary) -> void:
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data))
		file.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))
func _enrollment_record(token: String, session_id: String, assignment: Dictionary, is_host: bool) -> Dictionary:
	var record := {"id":GradePolicy.attempt_id(session_id,token),"assessment_id":session_id,"profile":token,"title":str(assignment.get("title","Class assignment")),"course_id":assignment.get("course_id","ELM253"),"kind":assignment.get("kind","lecture"),"week":assignment.get("week",1),"difficulty":assignment.get("difficulty",difficulty),"lesson":false,"time":Time.get_datetime_string_from_system()}
	record["class_authority_role"]="host" if is_host else "guest"
	record.merge(CourseProgression.record_fields(assignment),true)
	var assessment := str(assignment.get("official_curriculum_id", ""))
	if not assessment.is_empty():
		var existing: Dictionary = archive.get(token, {}).get(record.id, {})
		var metadata := RecordMetadata.from_project(existing)
		if metadata.is_empty():
			metadata = RecordMetadata.from_project({
				"course_attempt": RecordMetadata.next_attempt(archive.get(token, {}), token, record.course_id, assessment),
				"gradebook_assessment_id": assessment,
			})
		record.merge(metadata, true)
	return record

func _persist_archive(value: Dictionary) -> Error:
	var path := "user://teacher_records.json"
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null:return FileAccess.get_open_error()
	file.store_string(JSON.stringify(value))
	file.flush()
	var error := file.get_error()
	file.close()
	if error!=OK:return error
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))

func _notice(peer: int,message: String) -> void:
	if peer==multiplayer.get_unique_id():game.ui.log_message(message)
	elif game.session.online and game.session.roster.has(peer):game.session._notice.rpc_id(peer,message)
func _new_round() -> void:
	round_id+=1
	assessment_id=Crypto.new().generate_random_bytes(16).hex_encode()
	project=Course.generate(random.randi_range(0,Course.TOPICS.size()-1),difficulty,random.randi())
	class_students.clear()
	for token in identities.values():class_students[token]={"done":false}
	phase="lesson"
	remaining=teaching_seconds
	teacher_position=Vector3(-2,0,8.3)
	teacher_yaw=0
var simulation_pause_started_usec:=-1
func set_simulation_paused(value: bool) -> void:
	if not multiplayer.is_server():return
	if value:
		if simulation_pause_started_usec<0:simulation_pause_started_usec=Time.get_ticks_usec()
		return
	if simulation_pause_started_usec<0:return
	var elapsed_usec:=maxi(0,Time.get_ticks_usec()-simulation_pause_started_usec)
	var elapsed:=float(elapsed_usec)/1000000.
	if phase=="travel" and not class_start.started and class_start.deadline_usec>=0:class_start.deadline_usec+=elapsed_usec
	if phase=="assignment" and assessment_deadline>0.:assessment_deadline+=elapsed
	LectureRuntime.shift_class_timers(activity,elapsed,float(simulation_pause_started_usec)/1000000.)
	simulation_pause_started_usec=-1

func _academic_now() -> float:
	return Time.get_unix_time_from_system()

func _assessment_remaining() -> float:
	# Keep the original wall-clock deadline authoritative, including between frames.
	return minf(remaining,maxf(0,assessment_deadline-_academic_now())) if assessment_deadline>0 else remaining

func assessment_grading_pending(session_id: String,participants: Array) -> bool:
	# Submission closes editing; an authored class completes only after its
	# saved human work has actually been graded and returned. Direct attempt
	# lookups also cover an expired/lost sheet that has no live paper node.
	for token in participants:
		var record: Dictionary=archive.get(str(token),{}).get(GradePolicy.attempt_id(session_id,str(token)),{})
		if record.get("submitted_work") is Dictionary and _authored_grading(record.submitted_work):return true
	for paper: Dictionary in papers.values():
		if str(paper.get("assessment_id",""))==session_id and paper.get("grading_pending",false) and paper.get("project",{}).get("engine","")=="lecture.authored.v2":return true
	return false

func compile_ai_assessment(original: Dictionary, plan: Dictionary, salt: String) -> Dictionary:
	var generated:=AssessmentPlan.compile(course_bridge,original,plan,salt)
	if not generated.get("practical",{}).is_empty() and is_instance_valid(equipment_adapter) and equipment_adapter.has_method("supports"):
		var capability: Dictionary=equipment_adapter.supports(generated)
		if not capability.get("ok",false):return {}
	return generated

func _prepare_formal_ai_assessments() -> bool:
	if activity.get("lecture_assessment_prepared",false):return true
	if formal_assessment_plan.get("id","")!=assessment_id:formal_assessment_plan={"id":assessment_id}
	formal_assessment_plan.allow_offline=not bool(activity.get("ai_teaching",false))
	var expected_id:=assessment_id
	var plan:=AssessmentPlan.plan(game.host_openai,formal_assessment_plan,project,teaching_stage(),
		func():return assessment_id==expected_id and phase=="lesson",LecturePlan.completed_presentation(presentation,activity) if LecturePlan.coverage_driven(activity,presentation) else presentation)
	activity.preparation_failed=bool(formal_assessment_plan.get("failed",false))
	var status: String=formal_assessment_plan.get("status","")
	if str(activity.get("assessment_status",""))!=status:
		activity.assessment_status=status
		if plan.is_empty():broadcast()
	if plan.is_empty():return false
	var generated:=compile_ai_assessment(project,plan,expected_id)
	if generated.is_empty():
		activity.assessment_status="The assessment did not pass validation. The host can retry preparation."
		activity.preparation_failed=true
		return false
	var prepared := {}
	if not generated.is_empty() and str(activity.get("course_id","")) in ["MTH147","MTH255"]:
		for token in class_students:
			var individual:=compile_ai_assessment(_individual_project(token),plan,token)
			if individual.is_empty():
				activity.assessment_status="A student assessment did not pass validation. The host can retry preparation."
				activity.preparation_failed=true
				return false
			prepared[token]=individual
	for token in prepared:class_students[token].project=prepared[token]
	project=generated
	activity.lecture_assessment_prepared=true
	activity.erase("assessment_status")
	return true

func _formal_paper_exists(identity: String) -> bool:
	return papers.values().any(func(paper):return str(paper.get("identity",""))==identity and str(paper.get("assessment_id",""))==assessment_id and not paper.get("lesson",true))

func _distribute_formal_assessment() -> bool:
	var participants: Array=[]
	for peer in identities:
		var token:=str(identities[peer])
		if class_students.has(token) and not class_students[token].get("done",false) and game.session.roster.has(peer):
			participants.append({"identity":token,"peer":int(peer)})
	var issue:=func(peer: int,token: String) -> int:
		for paper: Dictionary in papers.values():
			if str(paper.get("identity",""))==token and str(paper.get("assessment_id",""))==assessment_id and not paper.get("lesson",true):return int(paper.id)
		return _give(peer,project,false,true)
	var ready:=LectureRuntime.distribute(activity,participants,issue,func(id: int):return papers.has(id),_academic_now())
	if not ready:broadcast()
	else:
		activity.erase("assessment_status")
		activity.erase("ai_status")
	return ready

func advance(delta: float) -> void:
	if mode!="Class" or suspended or simulation_pause_started_usec>=0 or phase in ["travel","complete"]:return
	const LessonPlan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
	if phase=="lesson" and LessonPlan.coverage_driven(activity,presentation):
		if not activity.has("lecture_curriculum"):return
		var previous_segment:=int(activity.get("lecture_segment",0))
		if not LessonPlan.advance_coverage(activity,presentation):
			if int(activity.get("lecture_segment",0))!=previous_segment:
				broadcast()
				checkpoint()
			return
		remaining=0.
	remaining=maxf(0,remaining-maxf(0,delta))
	if phase=="assignment":remaining=_assessment_remaining()
	if phase=="assignment" and not class_students.is_empty() and class_students.values().all(func(student):return student.done):
		var rooms: Node=game.get("lecture_classes")
		var npc_done:=true
		if is_instance_valid(rooms) and "formal_class" in rooms and str(rooms.formal_class.get("id",""))==assessment_id:
			npc_done=rooms.classroom_students.assessment_finished(rooms.formal_class)
		if npc_done:remaining=0
	if remaining>0:return
	if phase=="break":
		_new_round()
	elif phase=="lesson":
		if (activity.get("ai_teaching",false) or (activity.get("kind","")=="lecture" and LecturePlan.coverage_driven(activity,presentation))) and not _prepare_formal_ai_assessments():return
		if activity.get("kind","")=="lecture" and LecturePlan.coverage_driven(activity,presentation) and not _distribute_formal_assessment():return
		# Only a successfully prepared/distributed paper reaches this transition.
		# Clear both status channels for timed/native assessments as well as
		# coverage-driven lectures, before broadcasting the new clock.
		activity.erase("assessment_status")
		activity.erase("ai_status")
		phase="assignment"
		remaining=assessment_seconds
		assessment_deadline=_academic_now()+remaining
		for peer in identities:
			if class_students.has(identities[peer]) and not _formal_paper_exists(str(identities[peer])):_give(peer,project,false,true)
		var faculty: Node=game.get("faculty")
		if is_instance_valid(faculty) and faculty.has_method("present_assessment_intro"):
			faculty.present_assessment_intro(str(activity.get("room",{}).get("id","")),str(activity.get("teacher","")),str(activity.get("course_id","")))
	elif phase=="assignment":
		for token in class_students:
			if class_students[token].done:continue
			var found := false
			for paper in papers.values():
				if paper.identity==token and paper.class_round==round_id:
					_mark(paper,true)
					found=true
			if not found:
				var lost: Dictionary=class_students[token].get("saved",{"id":-round_id,"identity":token,"owner":0,"project":_individual_project(token),"answers":{},"mark":{},"revision":0,"class_round":round_id,"assessment_id":assessment_id,"lesson":false})
				_mark(lost,true)
		# Do not close the class while a submission or its grade failed to save.
		# The next update retries instead of silently abandoning the student's work.
		if class_students.values().any(func(student):return not student.done):return
		if assessment_grading_pending(assessment_id,class_students.keys()):return
		phase="complete" if not activity.is_empty() else "break"
		remaining=0 if not activity.is_empty() else 60
		activity_completed.emit()
	broadcast()
	checkpoint()
func _process(delta: float) -> void:
	if not document_readers.is_empty() and multiplayer.is_server():
		var revoked := false
		for peer in document_readers.keys():
			var paper: Dictionary=papers.get(document_readers[peer],{})
			if not shared_document_access(peer,paper):
				document_readers.erase(peer)
				revoked=true
		if revoked:broadcast()
	if game==null or not multiplayer.has_multiplayer_peer():return
	if multiplayer.multiplayer_peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED or not multiplayer.is_server():return
	_retry_explanation_grading()
	if phase=="travel" and not suspended:
		var now_usec := Time.get_ticks_usec()
		remaining=class_start.remaining(now_usec)
		var preparation_ready:=true
		if activity.get("kind","")=="lecture" and LecturePlan.coverage_driven(activity,presentation):
			preparation_ready=is_instance_valid(game.faculty) and game.faculty.prepare_lecture(str(activity.get("room",{}).get("id","")),activity,presentation,true)
			if presentation.get("curriculum_provenance","")=="predefined":
				if formal_assessment_plan.get("id","")!=assessment_id:formal_assessment_plan={"id":assessment_id}
				var expected_id:=assessment_id
				var authored=preload("res://scripts/campus/academics/authored_assessment.gd")
				var candidate: Dictionary=authored.prepare_candidate(game.host_openai,formal_assessment_plan,project,presentation,func():return assessment_id==expected_id and phase in ["travel","lesson"])
				if formal_assessment_plan.get("failed",false):
					activity.preparation_failed=true;activity.ai_status=formal_assessment_plan.get("status","Assessment recovery failed.")
				elif preparation_ready and candidate.is_empty():activity.ai_status=str(formal_assessment_plan.get("status","Preparing assessment…"))
				elif preparation_ready and not activity.get("preparation_failed",false):activity.erase("ai_status")
				preparation_ready=preparation_ready and not candidate.is_empty()
		if preparation_ready and class_start.begin_if_due(now_usec):
			phase="lesson"
			remaining=teaching_seconds
			for peer in identities:_record_attendance(int(peer))
			broadcast()
			checkpoint()
	if not game.front.in_game:return
	if is_instance_valid(game.get("lecture_classes")):game.lecture_classes.update_unattended()
	var class_room:=str(activity.get("room",{}).get("id",""))
	if not (mode=="Class" and phase=="lesson" and is_instance_valid(game.get("lecture_classes")) and game.lecture_classes.lecture_paused(class_room)):
		if not is_instance_valid(game.faculty) or game.faculty.formal_lesson_ready():advance(delta)
	if phase=="lesson" and str(activity.get("course_id","")).begins_with("MTH"):
		var stage_key: String=assessment_id+":"+str(teaching_stage().get("index",0))
		if stage_key!=released_teaching_stage:released_teaching_stage=stage_key;broadcast()
	recovery_clock+=delta
	if recovery_clock>=1.0:
		recovery_clock=0
		checkpoint()
	sync_clock+=delta
	if sync_clock>=.25:
		sync_clock=0
		if _sync_supply_world():broadcast()
		else:updated.emit()
		if game.session.online:
			for peer in game.session.connected_peers():_motion.rpc_id(peer,teacher_position,teacher_yaw,remaining)
@rpc("authority","call_remote","unreliable_ordered",5)
func _motion(pos: Vector3,yaw: float,time_left: float) -> void:
	teacher_position=pos
	teacher_yaw=yaw
	remaining=time_left
	updated.emit()
func _public_presentation(recipient: int=0,delta: bool=false) -> Dictionary:
	const LessonPlan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
	if not str(activity.get("course_id","")).begins_with("MTH") and not LessonPlan.coverage_driven(activity,presentation):
		return presentation.duplicate(true)
	# Never transmit future worked solutions or the host's private practice key.
	var safe := {"title":presentation.get("title",""),"course_id":activity.get("course_id",""),"duration_seconds":teaching_seconds,"dynamic_curriculum":bool(presentation.get("dynamic_curriculum",false)),"current_only":true,"stages":[]}
	if phase=="lesson":
		var stage:=teaching_stage().duplicate(false)
		var known: Dictionary=sent_presentation_revisions.get(recipient,{}) if delta else {}
		var context:="%s:%d:%d"%[assessment_id,int(activity.get("_lecture_generation",0)),int(stage.get("index",0))]
		if known.get("context","")!=context:known={}
		if stage.has("board_note"):stage.board_note=LessonBoardState.project_note(stage.board_note,Time.get_unix_time_from_system())
		if stage.has("presentation_slide"):
			var slide: Dictionary=stage.presentation_slide
			if slide.get("automatic",false):presentation_geometry_cache=LessonBoardState.prepare_slide_transport(slide,context,presentation_geometry_cache)
			else:presentation_geometry_cache.clear()
			var geometry: Dictionary=presentation_geometry_cache
			var full: bool=geometry.is_empty() or known.get("geometry_key","")!=geometry.get("key","")
			stage.presentation_slide=LessonBoardState.project_slide(slide,Time.get_unix_time_from_system(),full,known.get("scenes",{}),geometry.get("geometry",{}))
		if stage.has("animation"):
			stage.animation=stage.animation.duplicate(false)
			if int(known.get("animation_revision",-1))==int(stage.animation.get("revision",0)):stage.animation.erase("scene")
		safe.stages=[stage]
	return safe
func _public_project(assignment: Dictionary,marked: bool=false) -> Dictionary:
	var cache_key := ""
	if str(assignment.get("course_id","")).begins_with("MTH"):
		var ids: Array=[]
		for question in assignment.get("questions",[]):ids.append(str(question.get("id","")))
		cache_key=JSON.stringify([assignment.get("course_id"),assignment.get("version",0),assignment.get("seed",""),assignment.get("questions",[]),assignment.get("lesson_stages",[]).size(),marked]).sha256_text()
		if public_math_projects.has(cache_key):return public_math_projects[cache_key].duplicate(true)
	var copy := assignment.duplicate(true)
	if not copy.has("questions"):copy.questions=[]
	copy=course_bridge.public_copy(copy,marked)
	if not marked:
		for key in ["practical","reference_parts","reference_result","reference_ac","answer_key","solution","rubric","netlist","expected","validation"]:copy.erase(key)
	if cache_key!="":
		if public_math_projects.size()>=128:public_math_projects.erase(public_math_projects.keys()[0])
		public_math_projects[cache_key]=copy.duplicate(true)
	return copy
func _assessment_closed(id: String) -> bool:
	if id==assessment_id and formal_active():return false
	var rooms: Node=game.get("lecture_classes") if is_instance_valid(game) else null
	if is_instance_valid(rooms):
		for value: Dictionary in rooms.classes.values():
			if str(value.get("id",""))==id:return false
	return true

func _public_grade_record(record: Dictionary) -> Dictionary:
	var safe:=record.duplicate(true)
	safe.erase("submitted_work")
	var written: Dictionary=safe.get("written_result",{})
	var authored=preload("res://scripts/campus/academics/authored_assessment.gd")
	if str(written.get("engine",""))==authored.ENGINE:
		safe.written_result=authored.public_feedback(written,_assessment_closed(str(record.get("assessment_id",""))))
	return safe

func _public_state(recipient: int,delta: bool=false) -> Dictionary:
	var visible_papers := {}
	for id in papers:
		var source: Dictionary=papers[id]
		var paper: Dictionary=source.duplicate(false)
		paper.erase("identity");paper.erase("project")
		if paper.owner!=recipient:
			paper.shared_capable=shareable_document(source)
			paper.shared_access=shared_document_access(recipient,source)
			if not paper.shared_access:
				paper.answers={};paper.strokes={};paper.annotations={};paper.erase("math_ui");paper.erase("page_rulings")
			paper.mark={};paper.erase("procedure");paper.erase("annotation_history")
		paper=paper.duplicate(true)
		paper.project=_public_project(source.project,(not source.mark.is_empty() or source.lesson) and source.owner==recipient)
		if str(source.project.get("engine",""))==preload("res://scripts/campus/academics/authored_assessment.gd").ENGINE:
			paper.mark=preload("res://scripts/campus/academics/authored_assessment.gd").public_feedback(paper.get("mark",{}),_assessment_closed(str(source.get("assessment_id",""))))
		if source.owner != recipient:
			paper.erase("replay")
		if source.owner == recipient and _official(source):
			paper.project = paper.project.duplicate()
			paper.project.merge(RecordMetadata.from_project(source.project), true)
		paper.erase("edit_history")
		paper.erase("board_last_writer");paper.erase("board_limit_reported")
		visible_papers[id]=paper
	return {"papers":visible_papers,"floor_leads":floor_leads,"worn_gear":worn_gear,"mode":mode,"phase":phase,"remaining":remaining,"round":round_id,"teacher_position":teacher_position,"teacher_yaw":teacher_yaw,"project":_public_project(project),"activity":LectureRuntime.public_activity(activity),"presentation":_public_presentation(recipient,delta),"assessment_id":assessment_id,"deadline":assessment_deadline,"suspended":suspended,"allocation":{}}
func broadcast() -> void:
	if not multiplayer.is_server():return
	updated.emit()
	if game.session.online:
		var next_sent: Dictionary={}
		for peer in game.session.roster:
			if int(peer)==1 or (game.session.has_method("peer_connected_now") and not game.session.peer_connected_now(int(peer))):continue
			var packet:=_public_state(int(peer),true)
			_snapshot.rpc_id(int(peer),packet)
			var stages: Array=packet.get("presentation",{}).get("stages",[])
			if phase!="lesson" or stages.is_empty():continue
			var stage: Dictionary=stages[0]
			var receipt:=LessonBoardState.slide_transport_receipt(stage.get("presentation_slide",{}))
			receipt.context="%s:%d:%d"%[assessment_id,int(activity.get("_lecture_generation",0)),int(stage.get("index",0))]
			if stage.has("animation"):receipt.animation_revision=stage.animation.get("revision",0)
			next_sent[peer]=receipt
		sent_presentation_revisions=next_sent
@rpc("authority","call_remote","reliable",4)
func _snapshot(data: Dictionary) -> void:
	var previous_stages: Array=presentation.get("stages",[])
	var previous: Dictionary=previous_stages[0] if not previous_stages.is_empty() and assessment_id==str(data.get("assessment_id","")) else {}
	papers=data.papers
	floor_leads=data.get("floor_leads",{})
	worn_gear=data.get("worn_gear",{})
	mode=data.mode
	phase=data.phase
	remaining=data.remaining
	round_id=data.round
	teacher_position=data.teacher_position
	teacher_yaw=data.teacher_yaw
	project=data.project
	activity=data.get("activity",{})
	presentation=data.get("presentation",{})
	var missing_baseline:=false
	for stage: Dictionary in presentation.get("stages",[]):
		if stage.has("board_note"):stage.board_note=LessonBoardState.receive_note(stage.board_note,Time.get_unix_time_from_system())
		if stage.has("presentation_slide"):
			var packet: Dictionary=stage.presentation_slide
			stage.presentation_slide=LessonBoardState.receive_slide(packet,Time.get_unix_time_from_system(),previous.get("presentation_slide",{}))
			var faculty: Node=game.get("faculty")
			if not multiplayer.is_server() and is_instance_valid(faculty) and faculty.has_method("receive_presentation_audio_cue"):faculty.receive_presentation_audio_cue(str(activity.get("room",{}).get("id","")),str(activity.get("id",data.get("assessment_id",""))),stage.presentation_slide)
			if stage.presentation_slide.is_empty() and not packet.is_empty():missing_baseline=true
		if stage.has("animation") and not stage.animation.has("scene"):
			var old: Dictionary=previous.get("animation",{})
			if old.has("scene") and int(old.get("revision",-1))==int(stage.animation.get("revision",0)):
				stage.animation=stage.animation.duplicate(false);stage.animation.scene=old.scene
			else:stage.erase("animation");missing_baseline=true
	assessment_id=data.get("assessment_id","")
	assessment_deadline=float(data.get("deadline",0))
	suspended=bool(data.get("suspended",false))
	updated.emit()
	if missing_baseline and not multiplayer.is_server() and game.session.online:
		var now:=Time.get_ticks_msec()
		if now-int(presentation_resync_at.get("receive",-1000))>=1000:
			presentation_resync_at.receive=now
			_presentation_resync.rpc_id(1,assessment_id)

@rpc("any_peer","call_remote","reliable",4)
func _presentation_resync(class_id: String) -> void:
	if not multiplayer.is_server() or phase!="lesson" or assessment_id!=class_id:return
	var peer:=multiplayer.get_remote_sender_id()
	if not game.session.roster.has(peer):return
	var now:=Time.get_ticks_msec()
	if now-int(presentation_resync_at.get(peer,-1000))<500:return
	presentation_resync_at[peer]=now
	sent_presentation_revisions.erase(peer)
	broadcast.call_deferred()

func _lesson_reward(paper: Dictionary) -> void:
	if str(paper.get("project",{}).get("practice_scope",""))=="ungraded":return
	if mode=="Creative Freeplay":return
	var token := str(paper.identity)
	var key := "lesson:"+token+":"+str(paper.project.get("course_id","ELM253"))+":"+str(paper.project.get("week",paper.project.get("topic",0)))+":"+str(paper.project.get("difficulty",0))
	if archive.get(token,{}).has(key):return
	var record := {"id":key,"profile":token,"title":paper.project.title,"score":paper.mark.score,"difficulty":paper.project.get("difficulty",0),"lesson":true,"time":Time.get_datetime_string_from_system()}
	if not archive.has(token):archive[token]={}
	archive[token][key]=record;_save("user://teacher_records.json",archive)
	if int(paper.owner)==1:_receive_grade(record)
	elif game.session.online and game.session.roster.has(paper.owner):_receive_grade.rpc_id(paper.owner,_public_grade_record(record))
func _apply_reward(record: Dictionary) -> void:
	if not is_instance_valid(game.electronics) or record.profile!=local_identity:return
	var difficulty := int(record.get("difficulty",0));var lesson := bool(record.get("lesson",false))
	var Rewards=preload("res://scripts/economy/lecture_rewards.gd")
	if not Rewards.eligible(record):return
	var factor: float=Rewards.topic_factor(str(record.get("course_id","")),int(record.get("week",0)))
	var maximum: int=Rewards.amount(100.0,difficulty,factor,false)
	var earned: int=game.electronics.profile.reward(str(record.id),float(record.score),difficulty,lesson,factor)
	if earned>0:game.ui.log_message("%.1f%% · earned $%d of $%d · topic ×%.2f · difficulty ×%d"%[record.score,earned,maximum,factor,clampi(difficulty,0,4)+1])

func _holding_kit(peer: int) -> bool:
	if is_instance_valid(game.dc_lab) and game.dc_lab.held_board(peer)>=0:return true
	return is_instance_valid(game.kit_world) and game.kit_world.kits.get(peer,{}).get("held",false)

func configure_campus(registry: Object=null,provider: Object=null,equipment: Object=null) -> void:
	room_bridge=preload("res://scripts/campus/academics/room_bridge.gd").new(registry)
	course_bridge=preload("res://scripts/campus/academics/course_bridge.gd").new(provider)
	if equipment!=null:equipment_adapter=equipment

func end_unattended_lecture(expected_id: String) -> void:
	if not multiplayer.is_server() or mode!="Class" or phase!="lesson" or assessment_id!=expected_id:return
	# Use the established host-exit settlement policy (host absence is a
	# recorded unsuccessful attendance, guest pending work is withdrawn).
	# This never assigns a passing grade or marks an unissued paper complete.
	if PendingAssessment.end_host_session(archive,_persist_archive,assessment_id)!=OK:
		push_warning("Unattended class records will be reconciled when the host next starts.")
	else:_deliver_host_departure_grade()
	class_start.cancel()
	phase="complete"
	remaining=0.
	assessment_deadline=0.
	formal_assessment_plan.clear()
	activity_completed.emit()
	broadcast()
	checkpoint()

func classroom_event_activity(room: String) -> Dictionary:
	const LessonPlan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
	if phase!="lesson" or not formal_active() or str(activity.get("room",{}).get("id",""))!=room or not LessonPlan.coverage_driven(activity,presentation):return {}
	var participants: Dictionary={}
	for peer in identities:
		var identity: String=identities[peer]
		var student: Dictionary=class_students.get(identity,{})
		if not student.is_empty() and not student.get("done",false):
			participants[identity]={"peer":peer,"done":false}
	# This adapter is persistent: event preparation, use history, and stale-result
	# guards must address the same host-owned object on every tick.
	var event_activity: Dictionary=activity.get_or_add("_classroom_event_context",{})
	event_activity.merge({"id":assessment_id,"phase":phase,"room":room,"course":activity.course_id,"teacher":activity.get("teacher",""),
		"kind":activity.kind,"ordinary_lab":activity.get("ordinary_lab",false),"ordinary_lecture":activity.get("ordinary_lecture",true),"week":activity.week,"difficulty":activity.difficulty,"students":participants,
		"deadline":game.lecture_classes._now()+600.,"ai_teaching":activity.get("ai_teaching",false),"teaching":presentation,
		"lecture_segment":activity.get("lecture_segment",0),"lecture_taught_facts":activity.get_or_add("lecture_taught_facts",{}),
		"lecture_board_note":activity.get("lecture_board_note",{}),"lecture_completed_segment":activity.get("lecture_completed_segment",-1)},true)
	# The event director consumes the same accepted curriculum as teaching.
	# Preserve its release gate: a pending or withdrawn curriculum has no stage.
	if activity.has("lecture_curriculum"):event_activity.lecture_curriculum=activity.lecture_curriculum
	else:event_activity.erase("lecture_curriculum")
	if "formal_class" in game.lecture_classes and str(game.lecture_classes.formal_class.get("id",""))==assessment_id:
		event_activity.classmates=game.lecture_classes.formal_class.get("classmates",{})
	return event_activity

func formal_active() -> bool:
	return mode=="Class" and phase in ["travel","lesson","assignment"]

func can_choose_next_activity() -> bool:
	return multiplayer.is_server() and ((mode in ["Freeplay","Creative Freeplay"] and phase=="freeplay") or (mode=="Class" and phase=="complete"))

func official_extra_assessments(course: String) -> Array[Dictionary]:
	return RecordMetadata.extra_options(GradeWeights.course(course), course_bridge, course)

func request_activity(config: Dictionary) -> Dictionary:
	if not multiplayer.is_server():return {"ok":false,"error":"Only the host chooses the activity."}
	if config.get("mode","Freeplay")=="Course" and not game.host_openai.ready_for_class():
		return {"ok":false,"error":game.host_openai.class_connection_status()}
	var request:=config.duplicate()
	request["ai_teaching"]=request.get("mode")=="Course"
	return start_activity(request)

func start_activity(config: Dictionary) -> Dictionary:
	if not multiplayer.is_server():return {"ok":false,"error":"Only the host chooses the activity."}
	if game.front.in_game and not can_choose_next_activity():return {"ok":false,"error":"The next activity is available to the host in Freeplay or after class ends."}
	var selected := str(config.get("mode","Freeplay"))
	if selected=="Course" and is_instance_valid(game.lecture_classes):
		for peer in identities:
			if game.lecture_classes.student_has_class(int(peer)):
				return {"ok":false,"error":"Finish the active classroom session before starting another class."}
		if game.lecture_classes.classes.values().any(func(value):return value.get("host",0)==1):
			return {"ok":false,"error":"Finish your current class before starting another."}
	var course := str(config.get("course_id","ELM253"))
	var kind := str(config.get("kind","lecture"))
	if selected=="Open Lab":kind="lab"
	var week := int(config.get("week",1))
	var level := int(config.get("difficulty",2))
	var attendance: Variant=config.get("npc_student_count",-1)
	if not preload("res://scripts/campus/academics/classroom_students.gd").valid_attendance(attendance):return {"ok":false,"error":"Choose Automatic or zero to six NPC students."}
	if selected not in ["Freeplay","Open Lab","Course"] or course not in course_ids() or kind not in ["lecture","lab"] or level<0 or level>4:
		return {"ok":false,"error":"Invalid activity selection."}
	if selected=="Freeplay":
		start("Creative Freeplay" if bool(config.get("creative",false)) else "Freeplay",level)
		teacher_position=Vector3(0,0,5);teacher_goal=Vector3(2,0,4)
		activity_started.emit(room_bridge.point(room_bridge.registry.data.entrance) if room_bridge.registry!=null else Vector3(13,0,-18))
		return {"ok":true,"error":""}
	var options := official_extra_assessments(course) if selected == "Course" else []
	var requested_id := str(config.get("gradebook_assessment_id", ""))
	var extra: Dictionary = {}
	if not requested_id.is_empty():
		for option in options:
			if option.id == requested_id:
				extra = option
				break
		if extra.is_empty():return {"ok":false,"error":"That assessment is not configured."}
		kind = extra.kind
		week = extra.content_week
	var weeks: Array=course_bridge.weeks(course,kind)
	if week<1 or week>weeks.size():return {"ok":false,"error":"That week is not implemented."}
	var lecture_room := str(config.get("lecture_room","")) if kind=="lecture" and selected!="Open Lab" else ""
	var room: Dictionary=room_bridge.room(course,"lab" if selected=="Open Lab" else kind,lecture_room)
	if room.is_empty():return {"ok":false,"error":"The campus room registry is required for this activity."}
	var lesson_time := float(config.get("teaching_seconds",420))
	var assignment: Dictionary=course_bridge.generate(course,week,kind,level,random.randi())
	if assignment.is_empty() or assignment.has("error"):return {"ok":false,"error":str(assignment.get("error","Course content is unavailable."))}
	var ordinary_lecture := selected=="Course" and extra.is_empty() and preload("res://scripts/campus/academics/authored_assessment.gd").ordinary_lecture(assignment)
	var ordinary_lab:=selected=="Course" and extra.is_empty() and LecturePlan.ordinary_lab(assignment)
	var default_seconds: float=1200.0 if ordinary_lecture else float(assignment.get("assessment_policy",{}).get("default_seconds",1800.0))
	var test_time := float(config.get("assessment_seconds",default_seconds))
	if not is_finite(lesson_time) or not is_finite(test_time):return {"ok":false,"error":"Invalid class duration."}
	if selected == "Course":
		assignment.official_curriculum_id = requested_id if not extra.is_empty() else "%s:%d" % [kind, week]
		if not extra.is_empty():
			assignment.title = extra.title
			assignment.official_assessment_title = extra.title
	# A practical capability gate must not silently become a written-only official lab.
	if selected=="Course" and kind=="lab" and assignment.get("practical",{}).get("blocked",false):
		return {"ok":false,"error":str(assignment.practical.get("reason","Required practical equipment is unavailable."))}
	if selected=="Course" and kind=="lab" and not assignment.get("practical",{}).is_empty() and equipment_adapter!=null and equipment_adapter.has_method("supports"):
		var capability: Dictionary=equipment_adapter.call("supports",assignment)
		if not capability.get("ok",false):return capability
	var next_assessment_id := Crypto.new().generate_random_bytes(16).hex_encode()
	# Generate every individually-seeded math paper BEFORE committing enrollment
	# or clearing an existing session. Failed generation must leave the old
	# activity, papers and grade records completely untouched.
	var preflight_math_projects: Dictionary={}
	if selected=="Course" and course.begins_with("MTH"):
		var student_profiles: Array=identities.values().duplicate()
		if local_identity not in student_profiles:student_profiles.append(local_identity)
		for token in student_profiles:
			var seed_value: int=(next_assessment_id+":"+str(token)).sha256_text().substr(0,7).hex_to_int()
			var generated: Dictionary=course_bridge.generate(course,week,"lecture",level,seed_value)
			if generated.is_empty() or generated.has("error"):return {"ok":false,"error":"Individual assessment generation failed."}
			generated.assessment_id=next_assessment_id
			if not extra.is_empty():generated.title=extra.title
			if not generated.has("assessment_policy"):generated.assessment_policy={}
			for permission in ["formula_allowed","calculator_allowed"]:
				generated.assessment_policy[permission]=config.get(permission,false) is bool and bool(config.get(permission,false))
			preflight_math_projects[str(token)]=generated
	if selected=="Course":
		var enrollment: Array[Dictionary]=[]
		var profiles: Array=identities.values().duplicate()
		if local_identity not in profiles:profiles.append(local_identity)
		for profile in profiles:
			if str(profile).is_empty():return {"ok":false,"error":"A validated student identity is required."}
			if not _is_replay(str(profile), assignment):
				enrollment.append(_enrollment_record(str(profile),next_assessment_id,assignment,str(profile)==str(identities.get(1,local_identity))))
		if not enrollment.is_empty() and PendingAssessment.enroll(archive,enrollment,_persist_archive)!=OK:return {"ok":false,"error":"Class enrollment could not be saved. Class has not started."}
	_clear_earthing_demo()
	class_start.cancel()
	activity_epoch+=1
	papers.clear()
	class_students.clear()
	round_id+=1
	assessment_id=next_assessment_id
	assessment_deadline=0
	teaching_seconds=clampf(lesson_time,300,600)
	assessment_seconds=clampf(test_time,1,7200)
	difficulty=level
	mode="Class" if selected=="Course" else selected
	phase="travel" if selected=="Course" else "practice" if selected=="Open Lab" else "freeplay"
	remaining=0
	suspended=false
	project=assignment
	if course.begins_with("MTH"):
		if not project.has("assessment_policy"):project.assessment_policy={}
		for permission in ["formula_allowed","calculator_allowed"]:
			project.assessment_policy[permission]=config.get(permission,false) is bool and bool(config.get(permission,false))
	project.assessment_id=assessment_id
	activity={"mode":selected,"course_id":course,"kind":kind,"week":week,"difficulty":level,"room":room,"creative":bool(config.get("creative",false)),"teaching_seconds":teaching_seconds,"assessment_seconds":assessment_seconds}
	activity.npc_student_count=int(attendance)
	activity.ordinary_lecture=ordinary_lecture
	activity.ordinary_lab=ordinary_lab
	activity._lecture_rng_seed=assessment_id.hash()
	if selected=="Course" and is_instance_valid(game.faculty):
		activity.ai_teaching=bool(config.get("ai_teaching",false))
		activity.teacher=game.faculty.pick_lecture(course)
	presentation=course_bridge.lesson_for_assignment(assignment,teaching_seconds)
	if selected=="Course" and (ordinary_lecture or ordinary_lab or not config.has("teaching_seconds")):
		const LessonPlan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
		const Teachers=preload("res://scripts/campus/academics/teacher_dialogue.gd")
		presentation=LessonPlan.build(presentation,Teachers.personalities().get(activity.get("teacher",""),{}),assessment_id.hash(),ordinary_lecture or ordinary_lab)
		teaching_seconds=float(presentation.get("duration_seconds",teaching_seconds))
		activity.teaching_seconds=teaching_seconds
	teacher_position=room_bridge.point(room.get("teacher_position",Vector3.ZERO))
	if not identities.has(1):_identify(1,local_identity)
	if selected=="Course":
		for token in identities.values():
			class_students[token]={"done":false,"replay":_is_replay(token, project)}
			if preflight_math_projects.has(str(token)):
				class_students[token].project=preflight_math_projects[str(token)].duplicate(true)
			_individual_project(token)
	allocation=Benches.allocate(class_students.keys()) if kind=="lab" else {}
	if selected=="Course":
		class_start.arm(assessment_id,Time.get_ticks_usec())
		for token in class_students:class_start.arrive(str(token),Time.get_ticks_usec())
		remaining=class_start.remaining(Time.get_ticks_usec())
	for peer in identities:_give_slip(int(peer))
	activity_started.emit(room_bridge.point(room.get("entrance",Vector3.ZERO)))
	broadcast()
	checkpoint()
	return {"ok":true,"error":"","activity":activity.duplicate(true)}

func _give_slip(peer: int) -> void:
	if activity.is_empty():return
	var room: Dictionary=activity.room
	var title := "Open Lab room slip" if mode=="Open Lab" else "Classroom assignment"
	var lines := "%s · %s\nBuilding %s · Floor %s\n%s\n%s · Week %d\nPractice only — no official marks."%[str(room.get("number",room.get("room_number",""))),str(room.get("name","")),str(room.get("building","")),str(room.get("floor","")),str(room.get("directions","Follow the hallway signs.")),str(activity.course_id),int(activity.week)]
	if mode=="Class":lines=lines.replace("Practice only — no official marks.","Walk to the assigned room. Teaching begins automatically two minutes after Class starts.")
	var token := str(identities.get(peer,""))
	if allocation.has(token):lines+="\nAssigned laboratory bench %d. Share this group's real circuit; record and submit your own answers."%(int(allocation[token].bench)+1)
	var pages: Array=[]
	for i in range(4):pages.append({"title":title,"text":lines})
	var slip := {"title":title,"topic":0,"difficulty":0,"source":"Campus room registry","questions":[],"theory":"","procedure":"","data":"","seed":0,"guide_pages":pages}
	var id := _give(peer,slip,true,false)
	if id!=0:papers[id].guide=true;papers[id].room_slip=true

func _in_room(peer: int) -> bool:
	if activity.is_empty():return true
	return room_bridge.contains(str(activity.room.id),game.session.poses.get(peer,{}).get("position",Vector3.INF))

func _trash_near(peer: int) -> bool:
	for bin in get_tree().get_nodes_in_group("paper_recycling"):
		if _near(peer,bin.global_position):return true
	return false

func _seated(peer: int) -> bool:
	if not _in_room(peer):return false
	# Chair occupancy is host-owned; the client's pose.seated flag is insufficient.
	for chair in game.chairs:
		if int(chair.occupant)==peer:
			if activity.is_empty():return true
			return room_bridge.contains(str(activity.room.id),chair.position)
	return false

func begin_lesson() -> bool:
	# Legacy callers cannot start scheduled teaching early.
	return false

func class_progress_label() -> String:
	var coverage:=phase=="lesson" and LecturePlan.coverage_driven(activity,presentation)
	var stage: Dictionary={}
	if coverage and not activity.get("lecture_break",false) and str(activity.get("assessment_status","")).strip_edges().is_empty() and str(activity.get("ai_status","")).strip_edges().is_empty():
		stage=teaching_stage()
	return LectureRuntime.progress_label(phase,remaining,activity,coverage,stage)

func teaching_stage() -> Dictionary:
	if presentation.get("current_only",false):return presentation.get("stages",[{}])[0] if not presentation.get("stages",[]).is_empty() else {}
	const LessonPlan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
	if LessonPlan.coverage_driven(activity,presentation):
		if not activity.has("lecture_curriculum"):return {}
		var stage:=LessonPlan.current_stage(activity,presentation)
		if activity.has("visual_playback") and is_instance_valid(game) and is_instance_valid(game.get("lecture_classes")) and is_instance_valid(game.get("faculty")):
			var room:=str(activity.get("room",{}).get("id",""))
			var suspended: bool=game.lecture_classes.lecture_paused(room) or game.faculty.lesson_question_active(room)
			stage.animation=preload("res://scripts/campus/academics/classroom_visuals.gd").view(activity,suspended,true)
		return stage
	var stages: Array=presentation.get("stages",[])
	if stages.is_empty():
		stages=[{"title":"Theory","text":project.get("theory",""),"duration":teaching_seconds/3},{"title":"Worked quantities","text":project.get("data",""),"duration":teaching_seconds/3},{"title":"Procedure","text":project.get("procedure",""),"duration":teaching_seconds/3}]
	var elapsed := maxf(0,teaching_seconds-remaining)
	var cursor := 0.0
	for i in stages.size():
		var stage: Dictionary=stages[i]
		cursor+=float(stage.get("duration_seconds",stage.get("duration",teaching_seconds/maxi(1,stages.size()))))
		if elapsed<cursor or i==stages.size()-1:
			var result := stage.duplicate(true)
			result.index=i;result.count=stages.size()
			if activity.get("ai_teaching",false):
				result["teaching_step"]=preload("res://scripts/campus/academics/class_lesson_plan.gd").step(result,elapsed,teaching_seconds)
			return result
	return {}

static func can_mark_paper(paper: Dictionary) -> bool:
	return not paper.get("grading_pending",false) and (paper.get("mark",{}).is_empty() or bool(paper.get("lesson",false)) and int(paper.get("class_round",0))==0)

func _class_assessment(paper: Dictionary) -> bool:
	return not bool(paper.get("lesson",true)) and int(paper.get("class_round",0))!=0 and str(paper.get("project",{}).get("practice_scope",""))!="ungraded"

func _replay_paper(paper: Dictionary) -> bool:
	if paper.has("replay"):return bool(paper.replay)
	# Older formal papers can inherit their matching roster flag. A finished
	# formal replay must never turn a later room-started assessment into replay.
	return str(paper.get("room_class","")).is_empty() and str(paper.get("assessment_id",""))==assessment_id and int(paper.get("class_round",-1))==round_id and bool(class_students.get(paper.get("identity",""),{}).get("replay",false))

func _official(paper: Dictionary) -> bool:
	return _class_assessment(paper) and not _replay_paper(paper)

func _is_replay(token: String, assignment: Dictionary) -> bool:
	var id := str(assignment.get("official_curriculum_id", ""))
	if id.is_empty():
		return false
	var course := str(assignment.get("course_id", ""))
	var kind := str(assignment.get("kind", ""))
	var records: Dictionary=archive.get(token,{}).duplicate(true)
	if token==local_identity:
		for key in gradebook:
			if not records.has(key):records[key]=gradebook[key]
	if RecordMetadata.first_result(records,token,course,kind,id).is_empty():return false
	if id!="%s:%d"%[kind,int(assignment.get("week",0))]:return true
	# A repeated slot in the current attempt is feedback only. Once a whole
	# course attempt has failed, that slot belongs to the next graded retake.
	var projection: Dictionary=CourseProgression.summary(records,token,course,course_bridge)
	var open_attempts: Array=projection.get("open_attempts",[])
	if not open_attempts.is_empty():
		return open_attempts[-1].get("records",{}).has(id)
	if projection.get("status","")=="failed":return false
	return true

static func page_count(paper: Dictionary) -> int:
	if paper.get("project",{}).get("course_id", "") in ["MTH147", "MTH255"]:
		var lessons: int=paper.project.get("lesson_stages",[]).size() if paper.get("lesson",false) else 0
		return paper.project.get("questions",[]).size()+(lessons+1 if lessons>0 else 2)
	if paper.get("project",{}).get("engine","")==preload("res://scripts/campus/academics/authored_assessment.gd").ENGINE:
		return paper.project.get("questions",[]).size()+3
	if paper.get("guide",false):return maxi(1,int(paper.get("project",{}).get("guide_pages",[]).size()))
	return 4+paper.get("project",{}).get("practice_instruction_pages",[]).size()

func equipment_access(peer: int,bench: int,domain: String="") -> bool:
	if not multiplayer.is_server():return false
	if is_instance_valid(game.lecture_classes):
		var assigned: Dictionary=game.lecture_classes.assigned_lab(peer)
		if not assigned.is_empty():
			var course := str(assigned.course)
			var matching_domain := domain=="" or domain==course or (course=="DGS266" and domain=="ETY155")
			return matching_domain and bench==int(assigned.bench)
	if not formal_active():return true
	if domain!="" and activity.get("kind","")=="lab" and domain!=activity.get("course_id",""):
		if not (domain=="ETY155" and activity.get("course_id","")=="DGS266"):return false
	if allocation.is_empty():return true
	return Benches.permits(allocation,str(identities.get(peer,"")),bench)

func observe_equipment_action(peer: int,bench: int,op: String,before_parts: Array) -> void:
	if not multiplayer.is_server() or not equipment_access(peer,bench):return
	if equipment_adapter==null or not equipment_adapter.has_method("observe_action"):return
	for paper in papers.values():
		if paper.owner==peer and _class_assessment(paper) and paper.mark.is_empty() and (formal_active() or (str(paper.get("room_class",""))!="" and int(paper.get("room_bench",-1))==bench)):
			equipment_adapter.call("observe_action",peer,bench,paper.project,op,before_parts)
			return

func _practical_mark(paper: Dictionary) -> Dictionary:
	var token := str(paper.identity)
	var bench := int(paper.get("room_bench",-1)) if not str(paper.get("room_class","")).is_empty() else int(allocation.get(token,{}).get("bench",-1))
	if equipment_adapter!=null and equipment_adapter.has_method("capture") and equipment_adapter.has_method("grade"):
		var evidence: Dictionary=equipment_adapter.call("capture",int(paper.owner),bench,paper.project)
		return equipment_adapter.call("grade",paper.project,evidence,paper.get("procedure",{}))
	return {"score":0.0,"verified":false,"reason":"Host equipment evidence adapter is unavailable; no practical credit fabricated."}

func abandon(peer: int) -> void:
	if not multiplayer.is_server():return
	var token := str(identities.get(peer,""))
	if not formal_active() or not class_students.has(token):return
	# At the deadline, timeout credit wins over a later abandonment request.
	if phase=="assignment" and _assessment_remaining()<=0:
		advance(0)
		return
	if bool(class_students[token].done):return
	for paper in papers.values():
		if _class_assessment(paper) and paper.identity==token and paper.class_round==round_id:
			_mark(paper,false,"Intentional abandonment of active marked assessment.")
			broadcast();checkpoint();return
	# Only an issued assessment carries an abandonment penalty. Travel and teaching do not.
	if phase!="assignment":return
	var missing: Dictionary=class_students[token].get("saved",{"id":-round_id,"identity":token,"owner":peer,"project":_individual_project(token),"answers":{},"mark":{},"revision":0,"class_round":round_id,"assessment_id":assessment_id,"lesson":false})
	_mark(missing,false,"Intentional abandonment of active marked assessment.")
	broadcast();checkpoint()

func _fail_departing(token: String, peer: int) -> void:
	# Only intentional host departure is scored by the host-ending policy.
	# A guest network disconnect must not become an irreversible official zero.
	if peer!=1 or not multiplayer.is_server() or mode!="Class" or phase not in ["travel","lesson","assignment"]:return
	if token.is_empty() or not class_students.has(token) or bool(class_students[token].get("done",false)):return
	if bool(class_students[token].get("replay", false)):
		class_students[token].done = true
		return
	var id := GradePolicy.attempt_id(assessment_id,token)
	if archive.get(token,{}).has(id) and not archive[token][id].has("pending_assessment_version"):
		class_students[token].done=true
		return
	var assigned: Dictionary=_individual_project(token)
	if assigned.is_empty():assigned=project
	if assigned.is_empty():return
	var record := {"id":id,"profile":token,"title":str(assigned.get("title","Class assignment")),"score":0.0,"difficulty":assigned.get("difficulty",difficulty),"lesson":false,"course_id":assigned.get("course_id",activity.get("course_id","ELM253")),"kind":assigned.get("kind",activity.get("kind","lecture")),"week":assigned.get("week",activity.get("week",1)),"assessment_id":assessment_id,"time":Time.get_datetime_string_from_system(),"reason":"Left class before completing the assigned assessment."}
	record.merge(CourseProgression.record_fields(assigned),true)
	record.merge(RecordMetadata.from_project(assigned),true)
	if not archive.has(token):archive[token]={}
	if PendingAssessment.settle(archive,record,_persist_archive)!=OK:return
	class_students[token].done=true
	class_students[token].erase("saved")
	if peer==1:_receive_grade(record)
	elif game.session.online and game.session.roster.has(peer):_receive_grade.rpc_id(peer,_public_grade_record(record))

func checkpoint() -> void:
	# Class sessions are not resumable. Official marks are stored separately.
	return

func recover_activity() -> Dictionary:
	return {"ok":false,"error":"Saved class sessions cannot be resumed."}

func suspend_for_host_loss() -> void:
	# No peer is promoted to authoritative host. Client copy remains read-only evidence.
	suspended=true
	updated.emit()

func _deliver_host_departure_grade() -> void:
	for record in archive.get(local_identity,{}).values():
		if not record is Dictionary or record.get("class_authority_role")!="host" or record.get("profile")!=local_identity:continue
		if record.get("reason")!="Hosted class ended before the assignment was completed." or not record.has("score"):continue
		if not gradebook.has(str(record.get("id",""))):_receive_grade(record)

func prepare_host_exit(intentional: bool) -> void:
	if multiplayer.is_server():
		if intentional:
			host_departure_in_progress=true
			if formal_active() and not assessment_id.is_empty():
				if PendingAssessment.end_host_session(archive,_persist_archive,assessment_id)==OK:
					_deliver_host_departure_grade()
				else:push_warning("Could not close class records. The archive will be retried on the next launch.")
	else:suspend_for_host_loss()

func _session_leaving() -> void:
	if not game.front.in_game:return
	if game.session.get_meta("lost_authority",false):suspend_for_host_loss()
	else:prepare_host_exit(multiplayer.is_server())

func _clear_earthing_demo() -> void:
	for lab in game.session.labs:
		if not lab.protective_earth_profile.is_empty():
			lab.powered=false;lab.configure_protective_earth({})
