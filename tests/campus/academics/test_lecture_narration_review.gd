extends SceneTree
const Review=preload("res://scripts/campus/academics/lecture_narration_review.gd")

class Provider extends Node:
	var result:={"ok":true,"text":""}
	var calls:=0
	var purpose:=""
	func respond_lecture_content(_prompt: String,_seconds: float,_limit: int,next_purpose: String,_guard: Callable) -> Dictionary:
		calls+=1;purpose=next_purpose
		await get_tree().process_frame
		return result

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var client:=Provider.new();root.add_child(client)
	var board:={"learning_objective":"Apply Ohm's law","steps":["I = V / R. Current is measured in amperes."],"formulas":"I = V / R"}
	var items:=[{"type":"explain","fact":"I = V / R.","text":"For fixed resistance, current increases with voltage. I = V / R."},
		{"type":"analogy","fact":"I = V / R.","text":"An analogy must preserve the direction of the relationship."}]
	client.result.text=JSON.stringify({"decisions":[{"index":0,"valid":true,"reason":"Supported."},{"index":1,"valid":false,"reason":"The analogy lacks a clear limit."}]})
	assert(await Review.review(client,board,items,func():return true)==[true,false])
	assert(client.calls==1 and client.purpose=="teaching_review")
	assert(await Review.review(client,board,items,func():return false)==[false,false])
	client.result.text=JSON.stringify({"decisions":[{"index":0,"valid":true,"reason":"Valid."},{"index":0,"valid":true,"reason":"Duplicate."}]})
	assert(await Review.review(client,board,items,func():return true,true)==[false,false])
	assert(client.purpose=="prefetch_review")
	client.result.text=JSON.stringify({"decisions":[{"index":0,"valid":"true","reason":"Wrong schema."},{"index":1,"valid":true,"reason":"Valid."}]})
	assert(await Review.review(client,board,items,func():return true)==[false,false])
	client.result={"ok":false,"error":"Fixture timeout"}
	assert(await Review.review(client,board,items,func():return true)==[false,false])
	client.free()
	print("LECTURE_NARRATION_REVIEW LOCAL_FIXTURE PASS: batch decisions, stale rejection, duplicate/schema rejection, failure fallback")
	quit()
