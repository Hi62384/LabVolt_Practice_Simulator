extends SceneTree
## Real speech-player lifecycle; silence and captions are distinct from audio.
const Speech=preload("res://scripts/campus/academics/teacher_speech_player.gd")
class Classes extends Node:
	var classroom_events: Node
	var classes:={}
class School extends Node:
	var phase:="freeplay"
	var activity:={}
	var formal_assessment_plan:={}
class Game extends Node:
	var lecture_classes:=Classes.new()
	var school:=School.new()
class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var owned: Dictionary={}
	func _ready() -> void:set_process(false);set_physics_process(false)
	func lesson_question_active(_room: String) -> bool:return false
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:pass
	func _ai_activity(_room: String) -> Dictionary:return {"id":"presentation-fixture","kind":"lecture","phase":"lesson"}
	func _lecture_host_state(_room: String) -> Dictionary:return owned
var speech: Node
var faculty: Node
var starts:=0
var audio_finishes:=0

func _initialize() -> void:call_deferred("run")
func run() -> void:
	var game:=Game.new()
	game.add_child(game.lecture_classes);game.add_child(game.school)
	faculty=Faculty.new();game.add_child(faculty);faculty.game=game
	root.add_child(game)
	var world:=Node3D.new();root.add_child(world)
	var camera:=Camera3D.new();world.add_child(camera);camera.current=true
	var anchor:=Node3D.new();world.add_child(anchor);anchor.position=Vector3(0,0,-2)
	speech=Speech.new();world.add_child(speech);faculty.speech_player=speech
	speech.utterance_started.connect(func(_channel,_serial):starts+=1)
	speech.utterance_finished.connect(func(_channel,_serial,delivered):
		if delivered:audio_finishes+=1)
	var state:={"lecture_segment":0,"lecture_curriculum":"generated","lecture_taught_facts":{}}
	faculty.owned=state
	speech.configure(false,false)
	if not check(speech.accept("room","Teacher",1,"A fact.",2,anchor,null,1.,{"expect_audio":false,"lecture_caption_fallback":true}),"Silent cue was not accepted for the negative test"):return
	if not await ended(1):return
	if not check(not speech.presentation_result("room",1).presented,"A silent, unseen cue counted as presentation"):return
	state.lecture_delivery_pending=pending(1)
	if not check(faculty.lecture_segment_idle("room",state) and state.lecture_taught_facts.is_empty(),"Silent delivery credited curriculum coverage"):return
	# Three real absent-output terminal results pause preparation. A retry
	# keeps the validated curriculum and every already-taught fact intact.
	for serial in [2,3]:
		speech.accept("room","Teacher",serial,"A fact.",2,anchor,null,1.,{"expect_audio":false,"lecture_caption_fallback":true})
		if not await ended(serial):return
		state.lecture_delivery_pending=pending(serial)
		faculty.lecture_segment_idle("room",state)
	if not check(state.get("lecture_delivery_failed",false) and state.get("preparation_failed",false),"Repeated unavailable output did not pause"):return
	if not check(faculty.retry_lecture_preparation("room","presentation-fixture") and not state.has("lecture_delivery_failed") and state.lecture_curriculum=="generated" and state.lecture_taught_facts.is_empty(),"Retry rewound or regenerated the curriculum"):return
	speech.configure(false,true)
	speech.accept("room","Teacher",4,"A fact.",2,anchor,null,1.,{"expect_audio":false,"lecture_caption_fallback":true})
	await process_frame
	if not check(speech.subtitles.has("room") and speech.subtitles.room.label.visible,"Explicit lecture fallback caption is hidden"):return
	if not await ended(4):return
	var caption: Dictionary=speech.presentation_result("room",4)
	if not check(caption.presented and caption.caption and not caption.audio and starts==0 and audio_finishes==0,"Caption completion was confused with audio playback"):return
	state.lecture_delivery_pending=pending(4)
	faculty.lecture_segment_idle("room",state)
	if not check(state.lecture_taught_facts.has("fact:delivery"),"A fully shown caption could not complete its actual fact"):return
	speech.configure(true,true)
	var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000
	var pcm:=PackedByteArray();pcm.resize(8000);wav.data=pcm
	speech.accept("room","Teacher",5,"A fact.",2,anchor,wav)
	if not await ended(5):return
	var audio: Dictionary=speech.presentation_result("room",5)
	if not check(audio.presented and audio.audio and not audio.caption and starts==1 and audio_finishes==1,"Audio completion was not recorded independently"):return
	speech.accept("room","Teacher",6,"Cancelled.",2,anchor,wav)
	speech.cancel_utterance("room",6)
	if not check(speech.presentation_result("room",6).cancelled and not speech.presentation_result("room",6).presented,"Cancelled audio counted as presented"):return
	world.queue_free();game.free();await process_frame
	print("LECTURE_PRESENTATION_DELIVERY PASS audio=1 caption=1 unseen=3 cancelled=1");quit(0)

func pending(serial: int) -> Dictionary:
	return {"serial":serial,"segment":0,"key":"cue:"+str(serial),"cancel_revision":speech.cancellation_revision("room"),"line":"A fact.","action":{"type":"explain","offset":0,"count":1,"curriculum_fact":true,"expected_fact_id":"fact:delivery","delivery_validated":true,"covered_fact_ids":["fact:delivery"]}}

func ended(serial: int) -> bool:
	var limit:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<limit:
		if not speech.presentation_result("room",serial).is_empty():return true
		await create_timer(.03).timeout
	return check(false,"Presentation did not finish: "+str(serial))

func check(condition: bool,message: String) -> bool:
	if not condition:push_error(message);quit(1)
	return condition
