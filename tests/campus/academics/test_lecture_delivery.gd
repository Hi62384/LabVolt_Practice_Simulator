extends SceneTree
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Board=preload("res://scripts/campus/academics/teaching_board.gd")

class Player extends Node:
	var active:={}
	var presentations:={}
	var queued:={}
	var awaiting:={}
	var cancelled:={}
	var delivered:={1:{"presented":true,"audio":true},3:{"presented":true,"caption":true}}
	var revision:=0
	func has_suspended(_room: String) -> bool:return false
	func was_cancelled(room: String,serial: int) -> bool:return cancelled.has(room+":"+str(serial))
	func cancellation_revision(_room: String) -> int:return revision
	func presentation_result(_room: String,serial: int) -> Dictionary:return delivered.get(serial,{})

class Classes extends Node:
	var classroom_events: Node
	var classes:={}

class School extends Node:
	var phase:="freeplay"
	var activity:={}

class Game extends Node:
	var lecture_classes:=Classes.new()
	var school:=School.new()

class Faculty extends "res://scripts/campus/academics/faculty.gd":
	var published:=0
	var questioning:=false
	func lesson_question_active(_room: String) -> bool:return questioning
	func _publish_lecture_display(_room: String,_state: Dictionary) -> void:published+=1

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var game:=Game.new()
	var faculty:=Faculty.new()
	var player:=Player.new()
	game.add_child(game.lecture_classes)
	game.add_child(game.school)
	game.add_child(faculty)
	game.add_child(player)
	faculty.game=game
	faculty.speech_player=player
	var state:={"lecture_segment":0,"lecture_delivery_pending":{"serial":1,"segment":0,"key":"cue","cancel_revision":0,"action":{"type":"explain","offset":0,"count":2}}}
	player.presentations.room={"serial":1}
	assert(not faculty.lecture_segment_idle("room",state))
	assert(not state.has("lecture_covered_facts"))
	player.presentations.clear()
	assert(faculty.lecture_segment_idle("room",state))
	assert(state.lecture_covered_facts==1 and not state.has("lecture_delivery_pending"))
	state.lecture_delivery_pending={"serial":2,"segment":0,"key":"cancelled","cancel_revision":0,"action":{"type":"explain","offset":1,"count":2}}
	faculty.ai_stage.room="cancelled"
	player.cancelled["room:2"]=true
	assert(faculty.lecture_segment_idle("room",state))
	assert(state.lecture_covered_facts==1 and not state.has("lecture_completed_segment") and not faculty.ai_stage.has("room"))
	assert(state.lecture_retry_action.segment==0 and state.lecture_retry_action.action.offset==1)
	state.lecture_delivery_pending={"serial":3,"segment":0,"key":"question","cancel_revision":0,"action":{"type":"prediction","offset":1,"count":2},"line":"What happens next?"}
	assert(not faculty.lecture_segment_idle("room",state))
	assert(state.lecture_covered_facts==1 and state.lecture_check_prompt.line=="What happens next?")
	assert(int(state.lecture_answer_until)>Time.get_ticks_msec())
	state.erase("lecture_answer_until")
	state.erase("lecture_check_prompt")
	state.lecture_delivery_pending={"serial":4,"segment":0,"key":"unseen","cancel_revision":0,"action":{"type":"explain","offset":1,"count":2},"line":"The complete trusted explanation."}
	assert(faculty.lecture_segment_idle("room",state))
	assert(state.lecture_covered_facts==1 and not state.has("lecture_completed_segment"))
	assert(state.lecture_delivery_attempts==1 and state.lecture_retry_line=="The complete trusted explanation.")
	var timing:={"lecture_board_note":{"id":"stroke","finish_at":110.,"duration":10.}}
	assert(BoardState.set_pause(timing,"question",true,103.))
	assert(BoardState.set_pause(timing,"unattended",true,105.))
	assert(BoardState.set_pause(timing,"question",false,107.))
	assert(timing.lecture_board_note.paused_at==103. and timing.lecture_board_note.finish_at==110.)
	assert(BoardState.set_pause(timing,"unattended",false,113.))
	assert(not timing.lecture_board_note.has("paused_at") and timing.lecture_board_note.finish_at==120.)
	var live:={"lecture_board_note":{"id":"live","finish_at":Time.get_unix_time_from_system()+10.,"duration":10.}}
	game.lecture_classes.classes.ety155_lecture=live
	faculty.questioning=true
	faculty._sync_board_interruptions()
	assert(live.lecture_board_note.has("paused_at"))
	faculty.questioning=false
	faculty._sync_board_interruptions()
	assert(not live.lecture_board_note.has("paused_at"))
	var board:=Board.new()
	root.add_child(board)
	board.set_room_active(true)
	var now:=Time.get_unix_time_from_system()
	var note:={"id":"visible-stroke","text":"V = IR","duration":10.,"finish_at":now+5.,"paused_at":now}
	board.show_board_note(note)
	assert(is_equal_approx(board.written_note.visible_ratio,.5))
	assert(not is_instance_valid(board.note_tween) or not board.note_tween.is_running())
	note.erase("paused_at");note.finish_at=Time.get_unix_time_from_system()+5.
	board.show_board_note(note)
	assert(is_instance_valid(board.note_tween) and board.note_tween.is_running())
	board.queue_free()
	game.free()
	print("LECTURE_DELIVERY PASS")
	quit()
