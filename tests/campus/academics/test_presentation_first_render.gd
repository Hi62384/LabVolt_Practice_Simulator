extends SceneTree
## The native branch uses the production board, actual CanvasItem draws,
## frame_post_draw and a texture readback. Headless explicitly tests only the
## logical authority path; it never supplies fabricated rendering evidence.
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
const Slides=preload("res://scripts/campus/academics/educational_slide.gd")
const Runtime=preload("res://scripts/campus/academics/lecture_runtime.gd")
var failures: Array[String]=[]
var checks:=0
var observations: Array=[]
var board: Node3D

func _initialize() -> void:run.call_deferred()

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func slide(id: String,color: String,revision: int=1) -> Dictionary:
	var scene:={"version":1,"title":"A visible prepared scene","duration":2.,"objects":[{"id":"panel","type":"rectangle","x":100.,"y":130.,"width":760.,"height":310.,"fill":color,"color":color}]}
	var result:=Slides.compile({"title":"First render readiness","prepared_direct":true,"elements":[{"id":"demo","kind":"animation","scene":scene}],"beats":[{"id":"observe","narration":"The visible panel is ready for its explanation.","reveal_ids":["demo"],"focus_ids":["demo.panel"]}]},0)
	check(result.get("ok",false),"Fixture must compile through the production slide compiler")
	result.id=id;result.segment=0;result.document_revision=revision
	return result

func observe(label: String,id: String) -> void:
	observations.append({"label":label,"frame":Engine.get_frames_drawn(),"readiness":board.automatic_slide_readiness(id)})

func rendered_frame() -> void:
	await RenderingServer.frame_post_draw
	# Resume after all post-draw observers, including the board's receipt.
	await process_frame

func run() -> void:
	create_timer(15.,true).timeout.connect(func():push_error("PRESENTATION_FIRST_RENDER timeout");quit(1))
	root.size=Vector2i(960,540)
	var world:=Node3D.new();root.add_child(world)
	board=Board.new();world.add_child(board)
	board.mount_on_whiteboard(Vector3(0,1.8,0),Vector3.BACK,Vector2(5.7,2.55));board.set_room_active(true)
	var camera:=Camera3D.new();world.add_child(camera);camera.current=true
	camera.position=Vector3(0,1.8,6.);camera.look_at(Vector3(0,1.8,0))
	var first:=slide("first","ff4444")
	board.show_presentation_slide(first)
	observe("configured",str(first.id))
	if DisplayServer.get_name()=="headless":
		var info: Dictionary=board.automatic_slide_readiness("first")
		check(info.ready and not info.rendered and info.mode=="logical_headless","Headless authority must progress without claiming a rendered frame")
		for revision in range(2,6):
			var updated:=first.duplicate(true);updated.document_revision=revision
			board.show_presentation_slide(updated)
			# Main can submit CanvasItem commands on its headless authority;
			# no frame_post_draw signal follows those submissions.
			board._automatic_slide_drawn();board._automatic_slide_drawn()
			await process_frame
			check(board.automatic_render_pending==-1 and not board.automatic_render_callback.is_valid(),"Headless revisions must never retain a pending native frame observer")
		var hidden:=first.duplicate(true);hidden.hidden=true;board.show_presentation_slide(hidden)
		check(not board.automatic_slide_ready("first"),"Headless logical readiness must still respect hidden content")
		board.show_presentation_slide({})
		check(not board.automatic_slide_ready("first"),"Clearing removes headless readiness")
		await finish(world,false)
		return
	check(not board.automatic_slide_ready("first"),"Renderer identity alone cannot release native narration")
	var inspection:={"sample_ms":0,"remaining_ms":0,"unready_ms":0}
	check(Runtime.advance_slide_inspection(inspection,1,board.automatic_slide_ready("first"),false)=="waiting","Zero-inspection narration must wait for the first visible frame")
	var draw_observation:={"seen":false,"ready_in_draw":true}
	board.automatic_slide_view.draw.connect(func():draw_observation.seen=true;draw_observation.ready_in_draw=board.automatic_slide_ready("first"),CONNECT_ONE_SHOT)
	await rendered_frame()
	observe("rendered","first")
	check(draw_observation.seen and not draw_observation.ready_in_draw,"CanvasItem command submission must precede native readiness")
	check(board.automatic_slide_ready("first") and board.automatic_slide_readiness("first").mode=="rendered_frame","A completed native draw must release readiness without a fixed delay")
	check(Runtime.advance_slide_inspection(inspection,2,board.automatic_slide_ready("first"),false)=="ready","A zero-inspection prepared slide proceeds after its frame receipt")
	var first_pixel: Color=board.viewport.get_texture().get_image().get_pixel(800,350)
	check(first_pixel.a>.5 and first_pixel.r>first_pixel.g,"The acknowledged viewport must contain the actual first red panel")
	var original: Control=board.automatic_slide_view
	board.show_presentation_slide(first)
	check(board.automatic_slide_ready("first") and is_same(original,board.automatic_slide_view),"Unchanged refresh must retain its valid rendered receipt")
	var old_generation: int=board.automatic_render_generation
	var replacement:=slide("first","44ff44",2)
	board.show_presentation_slide(replacement)
	check(not board.automatic_slide_ready("first"),"Replacing a document with the same ID invalidates its receipt")
	board._automatic_slide_presented(old_generation,"first")
	check(not board.automatic_slide_ready("first"),"An obsolete generation cannot acknowledge a replacement")
	await rendered_frame()
	check(board.automatic_slide_ready("first"),"Replacement becomes ready after its own frame")
	var next_pixel: Color=board.viewport.get_texture().get_image().get_pixel(800,350)
	check(next_pixel.g>next_pixel.r,"Replacement receipt corresponds to the new green pixels")
	var hidden:=replacement.duplicate(true);hidden.hidden=true
	board.show_presentation_slide(hidden)
	check(not board.automatic_slide_ready("first"),"Hiding invalidates readiness immediately")
	board.show_presentation_slide(replacement)
	check(not board.automatic_slide_ready("first"),"Showing hidden content needs a new frame even when geometry is unchanged")
	await rendered_frame()
	check(board.automatic_slide_ready("first"),"Restored content renders and becomes ready")
	var pending:=slide("pending","4488ff")
	board.show_presentation_slide(pending)
	var hidden_in_draw:={"seen":false,"pending":false,"cancelled":false}
	board.automatic_slide_view.draw.connect(func():
		hidden_in_draw.seen=true
		var pending_callback: Callable=board.automatic_render_callback
		hidden_in_draw.pending=pending_callback.is_valid() and RenderingServer.frame_post_draw.is_connected(pending_callback)
		var cancelled:=pending.duplicate(true);cancelled.hidden=true
		board.show_presentation_slide(cancelled)
		hidden_in_draw.cancelled=not RenderingServer.frame_post_draw.is_connected(pending_callback),CONNECT_ONE_SHOT)
	await rendered_frame()
	check(hidden_in_draw.seen and not board.automatic_slide_ready("pending"),"Hiding between draw submission and frame completion rejects the pending receipt")
	check(hidden_in_draw.pending and hidden_in_draw.cancelled,"Invalidation disconnects the obsolete native observer before the next presentation")
	board.show_presentation_slide({})
	check(not board.automatic_slide_ready("pending"),"Clearing rejects the prior presentation receipt")
	var disabled:=slide("disabled","ffcc44")
	board.show_presentation_slide(disabled)
	board.viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	await rendered_frame()
	check(not board.automatic_slide_ready("disabled"),"An unrelated root frame cannot acknowledge a disabled board viewport")
	board.viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	board.automatic_slide_view.queue_redraw()
	await rendered_frame()
	check(board.automatic_slide_ready("disabled"),"The requested viewport draw completes the pending presentation")
	board.set_room_active(false)
	check(not board.automatic_slide_ready("disabled"),"Room deactivation invalidates its frame receipt")
	board.set_room_active(true);board.show_presentation_slide(disabled)
	check(not board.automatic_slide_ready("disabled"),"Reactivation cannot reuse the previous room frame")
	await rendered_frame()
	check(board.automatic_slide_ready("disabled"),"Reactivated board becomes ready on its new frame")
	observe("reactivated","disabled")
	await finish(world,true)

func finish(world: Node,native: bool) -> void:
	var report:={"passed":failures.is_empty(),"checks":checks,"native":native,"backend":DisplayServer.get_name(),"observations":observations,"failures":failures,"scope":"Actual production board draw and viewport readback; narration readiness uses the production inspection gate. No live AI, TTS or audible speech." if native else "Headless logical-authority readiness only; no rendered-frame claim."}
	var output:=OS.get_environment("LABVOLT_FIRST_RENDER_OUTPUT")
	if not output.is_empty():
		var file:=FileAccess.open(output,FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	world.queue_free();await process_frame
	print("PRESENTATION_FIRST_RENDER ","PASS" if failures.is_empty() else "FAIL"," ",JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
