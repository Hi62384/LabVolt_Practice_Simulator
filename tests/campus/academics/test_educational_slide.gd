extends SceneTree
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Renderer=preload("res://scripts/campus/academics/educational_slide_renderer.gd")
var errors: Array[String]=[]

func check(condition: bool,message: String) -> void:
	if not condition:errors.append(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var spec:={"title":"Current through a conductor","layout":"diagram_focus","elements":[{"id":"flow","kind":"diagram","command":{"lesson_diagram":"charge_flow"}},{"id":"equation","kind":"equation","text":"I = ΔQ / Δt"},{"id":"meaning","kind":"text","text":"Current measures charge passing a point per second."}]}
	var slide:=Slides.compile(spec,0)
	check(slide.get("ok",false),"Valid slide was rejected")
	if slide.get("ok",false):
		check(slide.elements.size()==3,"Missing elements")
		for i in slide.elements.size():
			var block: Dictionary=slide.elements[i]
			check(Slides.CONTENT.encloses(block.rect),"Element outside content region")
			for j in range(i+1,slide.elements.size()):check(not block.rect.intersects(slide.elements[j].rect),"Overlapping content")
			if block.kind=="diagram":
				for path: PackedVector2Array in block.paths:
					for point in path:check(block.rect.has_point(point),"Diagram outside allocated area")
		var view:=Renderer.new();root.add_child(view);view.configure(slide)
		await process_frame
		check(view.document.elements.size()==3,"Renderer lost slide content")
		view.queue_free()
	var damaged:=spec.duplicate(true)
	damaged.elements[0].command={"lesson_diagram":"not-a-real-diagram"}
	var repaired:=Slides.repair(damaged,0)
	check(repaired.get("ok",false) and repaired.get("elements",[]).size()==2 and repaired.has("repair_errors"),"Invalid diagram not repaired individually")
	var oversized:={"title":"Overflow","layout":"stacked","elements":[{"id":"long","kind":"text","text":"A long sentence that must not be clipped. ".repeat(150)}]}
	check(not Slides.compile(oversized,0).get("ok",false),"Oversized text accepted")
	var fallback:=Slides.build({"index":0,"title":"Current","trusted_facts":[{"id":"current","title":"Current","text":"Current measures charge flow in amperes."}]},{"concept_ids":["current"],"narration":"Current measures charge flow."},"conductor")
	check(fallback.get("ok",false) and fallback.get("elements",[]).size()==2,"Trusted visual fallback failed")
	for error in errors:push_error(error)
	print("EDUCATIONAL_SLIDE ","PASS" if errors.is_empty() else "FAIL")
	quit(0 if errors.is_empty() else 1)
