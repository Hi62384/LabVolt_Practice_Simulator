extends Node
## A detached snapshot owns export; closing its view cancels rendering and
## unwinds safely without changing the running animation or generation state.
signal progress(message: String, fraction: float)
signal completed(result: Dictionary)
const Diagnostics = preload("res://scripts/campus/academics/animation_world_diagnostics.gd")
var view: WeakRef
var canceled := false
var snapshot: Dictionary
var items: Array
var timeline: Dictionary
var review_images: Array
var folder: String

func start(request_view: Node, report: Dictionary, actual_items: Array, actual_timeline: Dictionary, images: Array, destination: String) -> void:
	view = weakref(request_view)
	snapshot = report.duplicate(true)
	items = actual_items.duplicate(true)
	timeline = actual_timeline.duplicate(true)
	review_images = images.duplicate(true)
	folder = destination
	_run.call_deferred()

func cancel() -> void: canceled = true

func _valid() -> bool:
	var owner_view: Node = view.get_ref() if view != null else null
	return not canceled and is_inside_tree() and is_instance_valid(owner_view) and owner_view.is_inside_tree()

func _progress(message: String, fraction: float) -> void:
	if _valid(): progress.emit(message, fraction)

func _run() -> void:
	var result: Dictionary = await Diagnostics.export_package(self, snapshot, items, timeline, review_images, folder, _valid, _progress)
	result.source_run_serial = snapshot.get("ui_run_serial", -1)
	completed.emit(result)
	queue_free()
