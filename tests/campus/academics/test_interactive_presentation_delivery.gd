extends SceneTree
## Compiled staged equations + embedded animation through the production faculty
## and real caption clock. No AI request or synthetic tone substitutes for speech.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Content=preload("res://scripts/campus/academics/educational_presentation_content.gd")
const Visuals=preload("res://scripts/campus/academics/classroom_visuals.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
const ROOM:="elm253_lecture"
class Classes extends Node:
	var classes:={}
	var classroom_events: Node
	func _now() -> float:return Time.get_unix_time_from_system()
	func lecture_paused(_room: String) -> bool:return false
class School extends Node:
	var phase:="lesson"
	var activity:={}
class Game extends Node:
	var lecture_classes:=Classes.new()
	var school:=School.new()
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var owned: Dictionary={}
	var anchor: Node3D
	var events: Array=[]
	var gestures: Array=[]
	func _ready() -> void:set_process(false);set_physics_process(false)
	func _lecture_host_state(_room: String) -> Dictionary:return owned
	func _ai_activity(_room: String) -> Dictionary:return owned
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:pass
	func _debug_event(_room: String,kind: String,data: Dictionary) -> void:events.append({"kind":kind,"data":data.duplicate(true)})
	func _hand_hold_active(_room: String) -> bool:return false
	func _prefetch_lesson_content(_room: String,_state: Dictionary,_board: Dictionary,_action: Dictionary,_teacher: String) -> void:pass
	func _perform_presentation_teacher_action(_room: String,_state: Dictionary,_slide: Dictionary,beat: Dictionary,index: int) -> void:gestures.append({"beat":index,"target":beat.get("teacher_action",{}).get("target","")})
	func _finish_lesson_cue(room: String,_activity: Dictionary,state: Dictionary,_key: String,_board: Dictionary,_formal: bool,text: String,_point: Vector3) -> int:
		var serial:=_next_speech(room)
		var options:=Runtime.presentation_speech_options(state.lecture_presentation_slide,text)
		options.expect_audio=false;options.lecture_caption_fallback=true;options.character_id="mr_bro";options.conversation_id=state.id
		return serial if speech_player.accept(room,"Mr Bro",serial,text,2,anchor,null,1.,options) else 0
var game: Game
var faculty: Faculty
var speech: Node
var checks:=0
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> bool:
	checks+=1
	if not value:push_error(message);quit(1)
	return value
func run() -> void:
	var spec:={"title":"Use the known values","layout":"diagram_focus","elements":[
		{"id":"flow","kind":"animation","scene":Content.flow_scene(),"persistent":true},
		{"id":"given","kind":"equation","text":"V = 12 V","stage":0},
		{"id":"resistance","kind":"equation","text":"R = 6 Ω","stage":1},
		{"id":"result","kind":"equation","text":"I = V / R = 12 / 6 = 2 A","stage":2}],"beats":[
		{"id":"known-v","narration":"The supply gives twelve volts.","stage":0,"focus_ids":["given.V"],"reveal_ids":["flow","given"],"animation_commands":[{"target":"flow","command":{"op":"play"}}],"teacher_action":{"op":"point","target":"given.V"},"inspection_ms":120},
		{"id":"known-r","narration":"The resistor is six ohms.","stage":1,"focus_ids":["resistance.R"],"reveal_ids":["resistance"],"animation_commands":[{"target":"flow","command":{"op":"seek","value":2.}}],"teacher_action":{"op":"point","target":"resistance.R"},"inspection_ms":120},
		{"id":"solve","narration":"Divide twelve by six to get two amps.","stage":2,"focus_ids":["result.I"],"reveal_ids":["result"],"animation_commands":[{"target":"flow","command":{"op":"pause"}}],"teacher_action":{"op":"point","target":"result.I"},"inspection_ms":120}]}
	var slide:=Slide.compile(spec,0)
	if not check(slide.get("ok",false),"Production presentation compiler rejected fixture: "+str(slide.get("errors",[]))):return
	slide.id="known-values";slide.segment=0;slide.duration=0.;slide.finish_at=Time.get_unix_time_from_system()
	game=Game.new();game.add_child(game.school);game.add_child(game.lecture_classes);root.add_child(game)
	faculty=Faculty.new();faculty.game=game;game.add_child(faculty)
	var world:=Node3D.new();root.add_child(world)
	var camera:=Camera3D.new();world.add_child(camera);camera.current=true
	var anchor:=Node3D.new();world.add_child(anchor);anchor.position=Vector3(0,0,-2);faculty.anchor=anchor
	speech=Speech.new();world.add_child(speech);speech.configure(false,true);faculty.speech_player=speech
	speech.utterance_lifecycle.connect(faculty._record_speech_lifecycle)
	var state:={"id":"presentation-runtime","teacher":"mr_bro","phase":"lesson","course":"ELM253","lecture_segment":0,"lecture_taught_facts":{},"presentation_beats_seen":{}}
	faculty.owned=state;game.school.activity=state
	if not check(Visuals.prepare_presentation(state,slide,Time.get_unix_time_from_system()),"Embedded animation failed to initialize"):return
	var action:={"type":"work_example","executor":"work_example","automatic_slide":true,"visual_required":true,"visual_started":true,"fact":"V = IR. I = 12 / 6 = 2 A.","offset":0,"count":1,"curriculum_fact":true,"expected_fact_id":"worked-current","delivery_validated":true,"covered_fact_ids":["worked-current"]}
	faculty._complete_lesson_presentation(ROOM,state,state,"test-cue",{"index":0},true,slide.narration,Vector3.INF,action,{"source":"fixture"},false,"","static_slide",{})
	var serial:=int(state.lecture_delivery_pending.serial)
	if not check(state.lecture_presentation_slide.visible_ids.has("given") and not state.lecture_presentation_slide.visible_ids.has("result"),"Final answer was visible before its explanation"):return
	if not check(Runtime.annotation_overlaps_speech({"op":"circle"}) and Runtime.annotation_overlaps_speech({"op":"write","text":"2 A"}) and not Runtime.annotation_overlaps_speech({"op":"write","target":"result"}),"Annotation classification allows a required formula to be narrated before writing"):return
	speech.set_annotation_boundary(ROOM,serial,0,true)
	var boundary_deadline:=Time.get_ticks_msec()+7000
	while not speech.presentations.get(ROOM,{}).get("annotation_wait",false) and Time.get_ticks_msec()<boundary_deadline:await create_timer(.02).timeout
	if not check(speech.presentations.get(ROOM,{}).get("annotation_wait",false) and state.lecture_presentation_slide.beat_index==0,"Concurrent mark interrupted current speech or permitted premature beat transition"):return
	await create_timer(.12).timeout
	if not check(state.lecture_presentation_slide.beat_index==0,"Annotation boundary did not keep the current slide"):return
	speech.set_annotation_boundary(ROOM,serial,0,false)
	var deadline:=Time.get_ticks_msec()+25000
	var interrupted:=false
	while Time.get_ticks_msec()<deadline and speech.presentation_result(ROOM,serial).is_empty():
		Visuals.advance(state,Time.get_unix_time_from_system(),faculty.lesson_question_active(ROOM),true)
		if not interrupted and int(state.lecture_presentation_slide.get("beat_index",-1))==1:
			interrupted=true
			if not check(speech.pause_for_interruption(ROOM),"Middle caption beat could not pause"):return
			var clock: float=state.presentation_playbacks.flow.clock
			var before: Array=state.lecture_presentation_slide.visible_ids.duplicate()
			await create_timer(.12).timeout
			Visuals.advance(state,Time.get_unix_time_from_system(),true,true)
			if not check(state.presentation_playbacks.flow.clock==clock and state.lecture_presentation_slide.visible_ids==before,"Interrupted visual progression advanced"):return
			if not check(speech.resume_suspended(ROOM),"Middle caption beat failed to resume"):return
		await create_timer(.03).timeout
	var receipt: Dictionary=speech.presentation_result(ROOM,serial)
	if not check(interrupted and receipt.get("presented",false) and receipt.get("caption",false) and not receipt.get("audio",false),"Caption sequence did not complete honestly"):return
	if not check(state.lecture_presentation_slide.beat_index==2 and state.lecture_presentation_slide.visible_ids.has("result") and not state.presentation_playbacks.flow.playing,"Final beat or animation pause never executed"):return
	if not check(state.presentation_beats_seen.size()==3 and faculty.gestures.size()==3,"A delivered narration beat lost its visual/teacher action"):return
	var pending: Dictionary=state.lecture_delivery_pending.duplicate(true)
	faculty.lecture_segment_idle(ROOM,state)
	if not check(not state.lecture_taught_facts.has("worked-current") and state.has("lecture_delivery_pending"),"Coverage advanced before final inspection"):return
	faculty.ai_busy[2]=ROOM
	faculty.lecture_segment_idle(ROOM,state)
	var remaining:=int(state.get("lecture_processing_remaining_ms",0))
	await create_timer(.15).timeout
	faculty.lecture_segment_idle(ROOM,state)
	if not check(remaining>0 and state.get("lecture_processing_remaining_ms",0)==remaining and not state.lecture_taught_facts.has("worked-current"),"A question consumed final inspection or granted early coverage"):return
	faculty.ai_busy.clear()
	var inspection_deadline:=Time.get_ticks_msec()+7000
	while state.has("lecture_delivery_pending") and Time.get_ticks_msec()<inspection_deadline:
		await create_timer(.04).timeout;faculty.lecture_segment_idle(ROOM,state)
	if not check(state.lecture_taught_facts.has("worked-current") and int(state.lecture_action_serial)==1,"Complete interactive teaching did not receive exactly one completion"):return
	if not check(state.lecture_metrics.planned_processing_ms==2500. and not state.has("lecture_processing_until"),"Final inspection was credited or scheduled more than once"):return
	# A completed voice/caption alone must not grant coverage if a visual beat was lost.
	state.lecture_delivery_pending=pending;state.presentation_beats_seen.erase(1)
	state.lecture_delivery_pending.action.expected_fact_id="missing-visual"
	state.lecture_delivery_pending.action.covered_fact_ids=["missing-visual"]
	state.lecture_delivery_pending.action.offset=1;state.lecture_delivery_pending.action.count=2
	faculty.lecture_segment_idle(ROOM,state)
	if not check(not state.lecture_taught_facts.has("missing-visual") and int(state.lecture_action_serial)==1 and state.has("lecture_retry_action"),"Completed narration hid a missing presentation beat"):return
	world.queue_free();game.queue_free();await process_frame
	print("INTERACTIVE_PRESENTATION_DELIVERY PASS checks=",checks," actual caption lifecycle; embedded animation and exact beat resume")
	quit(0)
