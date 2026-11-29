extends SceneTree
## Production character request metadata, JSON partial decoder and actual
## streaming callback path. Fixture chunks replace a live provider connection.
const Pipeline=preload("res://scripts/campus/academics/character_interaction.gd")
const Mind=preload("res://scripts/campus/academics/character_mind.gd")
const Brain=preload("res://scripts/campus/academics/teacher_brain.gd")
const Profiles=preload("res://scripts/campus/academics/class_character_profile.gd")
class Provider extends Node:
	var calls:=0
	func ready_for_class() -> bool:return true
	func respond_character(_instructions: String,context: Dictionary,_dialogue: String,_visual:=false) -> Dictionary:
		calls+=1
		var progress: Callable=context.get("_request_metadata",{}).get("_text_progress",Callable())
		assert(progress.is_valid())
		for chunk in ['{"interpretation":{"event":"chat"},"speech":"Hi ', 'there, ', 'student! \\uD83D', '\\uDE00"}']:
			progress.call(chunk)
		var full:='{"interpretation":{"event":"chat"},"speech":"Hi there, student! \\uD83D\\uDE00"}'
		return {"ok":true,"text":full}
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var decode:=Pipeline.speech_progress
	assert(Pipeline.speech_progress('{"speech":"Hi \\uD83D"}').is_empty())
	assert(Pipeline.speech_progress('{"speech":"Hi \\uD83D\\uDE00"}').text=="Hi 😀")
	assert(Pipeline.speech_progress('{"interpretation":{"speech":"private"},"speech":"Public"}').text=="Public")
	assert(Pipeline.speech_progress('Plain spoken response').text=="Plain spoken response")
	var mind:=Mind.new()
	var brain:=Brain.new();brain.bind_mind(mind)
	var pipeline:=Pipeline.new();pipeline.bind(mind,brain)
	var client:=Provider.new();root.add_child(client)
	var updates: Array[String]=[]
	var prepared:=await pipeline.prepare(client,Profiles.teacher("mr_phillips"),"fixture-listener",{"phase":"freeplay"},"Hello",{"_text_progress":func(spoken: String):updates.append(spoken)})
	var result:=await pipeline.generate(client,prepared)
	assert(client.calls==1 and result.source=="ai" and result.line=="Hi there, student! 😀")
	assert(updates.size()>=2 and str(updates[0])=="Hi " and str(updates.back())=="Hi there, ")
	print("CHARACTER_STREAM_PROGRESS PASS (partial JSON, surrogate pairs, metadata isolation, one request)")
	quit(0)
