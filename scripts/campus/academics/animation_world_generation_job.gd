extends Node
## The request outlives its view just long enough to unwind cancellation.
## Keeping the awaiting function on the host avoids orphaned coroutine states
## when the user closes the workbench during an HTTP request.
signal progress(message: String, details: Dictionary)
signal completed(result: Dictionary)

const Generation = preload("res://scripts/campus/academics/animation_world_generation.gd")
var client: Node
var input_text := ""
var mode := "segment"
var options: Dictionary = {}
var view: WeakRef
var canceled := false
var retry_result: Dictionary = {}
var retry_scene_id := ""

func start(service: Node, text: String, input_mode: String, request_view: Node, generation_options: Dictionary = {}) -> void:
	client = service
	input_text = text
	mode = input_mode
	options = generation_options.duplicate(true)
	view = weakref(request_view)
	_run.call_deferred()

func start_retry(service: Node, previous_result: Dictionary, scene_id: String, request_view: Node) -> void:
	client = service
	retry_result = previous_result
	retry_scene_id = scene_id
	mode = "retry_scene"
	view = weakref(request_view)
	_run.call_deferred()

func cancel() -> void:
	canceled = true

func _valid() -> bool:
	var owner_view: Node = view.get_ref() if view != null else null
	return not canceled and is_inside_tree() and is_instance_valid(client) and is_instance_valid(owner_view) and owner_view.is_inside_tree()

func _progress(message: String, details: Dictionary) -> void:
	if _valid(): progress.emit(message, details)

func _run() -> void:
	var result: Dictionary
	if mode == "retry_scene":
		result = await Generation.retry_scene(client, retry_result, retry_scene_id, _valid, _progress)
	elif mode == "example":
		result = await Generation.random_example(client, input_text, _valid)
	else:
		result = await Generation.generate(client, input_text, mode, _valid, _progress, options)
	completed.emit(result)
	queue_free()

func _exit_tree() -> void:
	canceled = true
