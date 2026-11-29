extends SceneTree
## Production character request metadata, JSON partial decoder and actual
## streaming callback path. Fixture chunks replace a live provider connection.
const Pipeline=preload("res://scripts/campus/academics/character_interaction.gd")
const Mind=preload("res://scripts/campus/academics/character_mind.gd")
const Brain=preload("res://scripts/campus/academics/teacher_brain.gd")
const Profiles=preload("res://scripts/campus/academics/class_character_profile.gd")
class Provider extends Node:
	var calls:=0
	var thinking: Dictionary
	func ready_for_class() -> bool:return true
	func respond_character(_instructions: String,context: Dictionary,_dialogue: String,_visual:=false) -> Dictionary:
		calls+=1
		assert(thinking.active)
		await get_tree().process_frame
		assert(thinking.active)
		var progress: Callable=context.get("_request_metadata",{}).get("_text_progress",Callable())
		assert(progress.is_valid())
		assert(context.get("_request_metadata",{}).get("_dialogue_schema",false))
		for chunk in ['{"interpretation":{"event":"chat"},"speech":"Hi ', 'there, ', 'student! \\uD83D', '\\uDE00"}']:
			progress.call(chunk)
		var full:='{"interpretation":{"event":"chat"},"speech":"Hi there, student! \\uD83D\\uDE00"}'
		return {"ok":true,"text":full}
func _initialize() -> void:run.call_deferred()
func run() -> void:
	assert(Pipeline.speech_progress('{"speech":"Hi \\uD83D"}').text=="Hi ")
	assert(Pipeline.speech_progress('{"speech":"Hi \\uD83D\\uDE00"}').text=="Hi 😀")
	assert(Pipeline.speech_progress('{"interpretation":{"speech":"private"},"speech":"Public"}').text=="Public")
	assert(Pipeline.speech_progress('Plain spoken response').text=="Plain spoken response")
	assert(Pipeline.speech_progress('```json').is_empty())
	assert(Pipeline.speech_progress('["metadata"]').is_empty())
	assert(Mind.decode_dialogue('{"speech":"Finished words.","delivery":').speech=="Finished words.")
	assert(Mind.decode_dialogue('{"speech":"Finished words.","delivery":BROKEN}').speech=="Finished words.")
	assert(Mind.decode_dialogue('{"speech":"unfinished').is_empty())
	assert(Mind.decode_dialogue('{"metadata":{"speech":"not dialogue"},').is_empty())
	assert(Mind.decode_dialogue('["metadata"]').is_empty())
	assert(Pipeline.speech_progress('```json\n{"interpretation":{"speech":"private"},"speech":"Public"}').text=="Public")
	var mind:=Mind.new()
	var brain:=Brain.new();brain.bind_mind(mind)
	var pipeline:=Pipeline.new();pipeline.bind(mind,brain)
	var client:=Provider.new();root.add_child(client)
	var thinking:={"active":false}
	client.thinking=thinking
	var begin_thinking:=func() -> Callable:
		thinking.active=true
		return func():thinking.active=false
	var updates: Array[String]=[]
	var prepared:=await pipeline.prepare(client,Profiles.teacher("mr_phillips"),"fixture-listener",{"phase":"freeplay"},"Hello",{"_text_progress":func(spoken: String):updates.append(spoken),"_begin_thinking":begin_thinking})
	assert(not thinking.active)
	var result:=await pipeline.generate(client,prepared)
	assert(client.calls==1 and result.source=="ai" and result.line=="Hi there, student! 😀")
	assert(updates.size()>=3 and str(updates[0])=="Hi " and str(updates.back())=="Hi there, student! 😀")
	var protected:=prepared.duplicate(true)
	protected.activity.phase="assignment"
	assert(not pipeline._request_metadata(protected,"character_turn").has("_text_progress"),"Assessed answers must not appear in unvalidated partial output")
	var stale:={"valid":true}
	var guarded:=prepared.duplicate(true)
	guarded.extra._valid=func():return stale.valid
	var guarded_update: Callable=pipeline._request_metadata(guarded,"character_turn").get("_text_progress")
	var count_before:=updates.size()
	stale.valid=false
	guarded_update.call('{"speech":"Late text"}')
	assert(updates.size()==count_before,"Cancelled context cannot stream stale text")
	print("CHARACTER_STREAM_PROGRESS PASS (partial JSON, surrogate pairs, metadata isolation, one request)")
	quit(0)
